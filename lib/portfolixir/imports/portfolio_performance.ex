defmodule Portfolixir.Imports.PortfolioPerformance do
  @moduledoc """
  Format dispatch for Portfolio Performance exports.

  Routes a raw upload to either the JSON v1 parser or the CSV parser
  based on content sniffing (with the original filename as a tie-
  breaker) and returns a `Portfolixir.Imports.Preview`.

  Out of scope for this story: PP XML (`*.xml`) and the
  binary `*.portfolio` workspace file — both are tracked as follow-up
  formats.
  """

  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Catalog.Currencies
  alias Portfolixir.Catalog.IdentifierAlias
  alias Portfolixir.Catalog.Isin
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.PortfolioPerformance.CsvParser
  alias Portfolixir.Imports.PortfolioPerformance.JsonParser
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Imports.SecurityResolver
  alias Portfolixir.Input.BoundedDecimal
  alias Portfolixir.Input.Text
  alias Portfolixir.Ledger.Transaction

  @default_max_rows 100_000
  @doc """
  The most rows one export may carry (#768): a bound on how much of one file
  the preview holds in memory. `opts[:max_rows]`, else the setting `:import_max_rows`.
  """
  @spec max_rows(keyword()) :: pos_integer()
  def max_rows(opts \\ []),
    do: opts[:max_rows] || Application.get_env(:portfolixir, :import_max_rows, @default_max_rows)

  # E25 S5 (F38): the most units (fees and taxes) one transaction of a JSON
  # export may carry; each negative tax unit becomes an entry of its own.
  @max_units 64

  @doc """
  The most units one JSON transaction may carry (E25 S5, F38); a row with
  more is a row error.
  """
  @spec max_units() :: pos_integer()
  def max_units, do: @max_units

  # E25 S5 (F35): how many distinct names one preview renders a mapping row
  # for. Account and depot names are counted together, because the preview
  # offers every cash account of the file on every depot row; securities are
  # counted by their unique reference, one mapping row each.
  @default_max_names %{accounts: 100, securities: 1_000}

  @doc """
  The most distinct names one export may carry (E25 S5, F35): `accounts`
  bounds the cash-account and depot names of the file together, `securities`
  its unique security references. Past either, the file is refused as
  `{:error, :too_many_names}`: the preview renders one mapping row per name,
  and a depot row offers every cash account of the file. Configurable as
  `:import_max_names`.
  """
  @spec max_names() :: %{accounts: pos_integer(), securities: pos_integer()}
  def max_names do
    Map.merge(
      @default_max_names,
      Map.new(Application.get_env(:portfolixir, :import_max_names, []))
    )
  end

  @spec parse(binary(), keyword()) :: {:ok, Preview.t()} | {:error, term()}
  def parse(body, opts \\ []) when is_binary(body) do
    # E25 S5 (F34): a body that is not UTF-8 is a named file error before any
    # row is read, so no cell of it can reach the preview the page parks.
    if String.valid?(body) do
      parse_valid(body, opts)
    else
      {:error, :invalid_encoding}
    end
  rescue
    # The parsers run in the operator's LiveView process; untrusted input
    # must never reach that process boundary as an exception (#768).
    _exception -> {:error, :malformed_payload}
  end

  defp parse_valid(body, opts) do
    parsed =
      case detect_format(body, Keyword.get(opts, :filename)) do
        :json -> JsonParser.parse(body, opts)
        :csv -> CsvParser.parse(body, opts)
        :unknown -> {:error, :unknown_format}
      end

    with {:ok, preview} <- parsed,
         :ok <- within_name_caps(preview) do
      {:ok, preview}
    end
  end

  # One pass over every entry and its companions (E25 S5, F35).
  defp within_name_caps(%Preview{entries: entries}) do
    %{accounts: max_accounts, securities: max_securities} = max_names()

    {cash, depots, securities} =
      entries
      |> Entry.flatten()
      |> Enum.reduce({MapSet.new(), MapSet.new(), MapSet.new()}, fn entry, {cash, depots, refs} ->
        {
          put_names(cash, [entry.pp_account_name, entry.pp_counter_account_name]),
          put_names(depots, [entry.pp_portfolio_name, entry.pp_counter_portfolio_name]),
          put_ref(refs, entry)
        }
      end)

    if MapSet.size(cash) + MapSet.size(depots) > max_accounts or
         MapSet.size(securities) > max_securities,
       do: {:error, :too_many_names},
       else: :ok
  end

  defp put_names(set, names) do
    Enum.reduce(names, set, fn
      nil, set -> set
      name, set -> MapSet.put(set, name)
    end)
  end

  defp put_ref(refs, %Entry{security: nil}), do: refs

  defp put_ref(refs, %Entry{} = entry),
    do: MapSet.put(refs, SecurityResolver.effective_ref(entry))

  # ADR-0053 §2: the kinds by the way they move money on the row's cash
  # account. A cash transfer's direction comes from its side; the kinds
  # without cash have none.
  @debit_kinds ~w(buy removal fee tax)
  @credit_kinds ~w(sell dividend interest deposit tax_refund)

  @doc """
  The way a row of `kind` moves money on its own cash account (ADR-0053 §2):
  `:debit`, `:credit`, or `nil` for a kind without cash. A cash transfer
  debits on its sending side (`:sending`, and a JSON row, which always names
  the sender in `account`) and credits on its receiving side (`:receiving`,
  #1023).
  """
  @spec direction(String.t(), :sending | :receiving | nil) :: :debit | :credit | nil
  def direction("cash_transfer", :receiving), do: :credit
  def direction("cash_transfer", _sending), do: :debit
  def direction(kind, _side) when kind in @debit_kinds, do: :debit
  def direction(kind, _side) when kind in @credit_kinds, do: :credit
  def direction(_kind, _side), do: nil

  @doc """
  The cash a row's own booking moves (ADR-0053 §5 and the amendment of
  2026-10-07, A1), given the way it moves money, the row's **cash cell** and
  the tax refund split off it into a companion (`nil` when none):

    * the cash cell is a Portfolio Performance CSV row's Gesamtpreis, a
      converter-written row's Betrag, or a JSON row's `amount`, each the
      cash the row moves, the refund inside it;
    * the refund books beside the row, so the row's own booking is credited
      the cash cell less the refund, or debited the cash cell plus it, and
      the two together move the cash cell.

  Without a refund the cash cell books as it is; without a direction or a
  cash cell there is nothing to book (`nil`).
  """
  @spec parent_cash(:debit | :credit | nil, Decimal.t() | nil, Decimal.t() | nil) ::
          Decimal.t() | nil
  def parent_cash(nil, _cash, _refund), do: nil
  def parent_cash(_direction, nil, _refund), do: nil
  def parent_cash(_direction, %Decimal{} = cash, nil), do: cash
  def parent_cash(:credit, %Decimal{} = cash, %Decimal{} = refund), do: Decimal.sub(cash, refund)
  def parent_cash(:debit, %Decimal{} = cash, %Decimal{} = refund), do: Decimal.add(cash, refund)

  @doc """
  The row message for a credit whose own booking would move 0 or less
  (ADR-0053 A5, #1118), judged on the amount the ledger's column keeps, or
  `nil`. Only a positive amount is importable, so
  the apply would skip such a row, its split-off refund with it, and leave a
  sale's position held; the preview names it instead, with the remedy, and
  the rest of the file previews. It fails closed, as §2 does, whether or not
  a refund was split off, and no hash changes.

  The sentence is board ux-design-2026-10-07/01-import-preview ③'s, "sell
  with Gesamtpreis 10,00 and a tax refund of 12,40: -2,40 would remain for
  the sale — row not imported. Book the sale by hand, and the refund as a
  tax refund of its own."; every other credit kind takes it for "the
  booking", so no dividend or deposit is called a sale.

  `written` names the row: `kind`, its ledger kind; `cell`, the name of its
  cash cell (a CSV row's Gesamtpreis or a converter row's Betrag, a JSON
  row's `amount` named as the board names it, "Gesamtpreis"); `cash`, that
  cell's figure; `refund`, the refund split off (`nil` when none); and
  `rest`, what the booking would credit. The figures come written as the
  message quotes them: a CSV row's in the file's notation, a JSON row's in
  the reader's.
  """
  @spec credit_error(:debit | :credit | nil, Decimal.t() | nil, map()) :: String.t() | nil
  def credit_error(:credit, %Decimal{} = booked, written) do
    unless Decimal.gt?(Transaction.column_value(:gross_amount, booked), 0),
      do: credit_message(written)
  end

  def credit_error(_direction, _booked, _written), do: nil

  @doc """
  The row message for a credit `credit_error/3` refuses when the stored
  history already holds the row's content hash (a live booking, or a hash a
  merge retired): the row was imported under
  an older reading, before A5 refused it (#1118). Its cash would be 0 or
  less, so the correction cannot rewrite it (how it is corrected is #1193),
  and following the refusal's remedy would book it twice; the message keeps
  the refusal's figures, says so and points to the handbook. `written` as
  for `credit_error/3`.
  """
  @spec stored_credit_message(map()) :: String.t()
  def stored_credit_message(%{kind: "sell", refund: nil} = written),
    do:
      gettext(
        "sell with %{cell} %{total}: nothing would remain for the sale — already imported, and it cannot be corrected here. Do not book the sale again; see “A negative tax inside a row” in the product documentation.",
        cell: written.cell,
        total: written.cash
      )

  def stored_credit_message(%{kind: "sell"} = written),
    do:
      gettext(
        "sell with %{cell} %{total} and a tax refund of %{refund}: %{rest} would remain for the sale — already imported, and it cannot be corrected here. Do not book the sale again; see “A negative tax inside a row” in the product documentation.",
        cell: written.cell,
        total: written.cash,
        refund: written.refund,
        rest: written.rest
      )

  def stored_credit_message(%{refund: nil} = written),
    do:
      gettext(
        "booking with %{cell} %{total}: nothing would remain for the booking — already imported, and it cannot be corrected here. Do not enter the booking again; see “A negative tax inside a row” in the product documentation.",
        cell: written.cell,
        total: written.cash
      )

  def stored_credit_message(written),
    do:
      gettext(
        "booking with %{cell} %{total} and a tax refund of %{refund}: %{rest} would remain for the booking — already imported, and it cannot be corrected here. Do not enter the booking again; see “A negative tax inside a row” in the product documentation.",
        cell: written.cell,
        total: written.cash,
        refund: written.refund,
        rest: written.rest
      )

  # The stored row's message when the correction lists its booking
  # (`Correction.detect/3`: a live booking holds its hash, and a cash
  # account's figure differs): the line under "Already imported, with a
  # different amount" carries its figures and its remedy, so the message
  # points there (board ux-design-2026-10-09/07-imports ①).
  defp listed_credit_message(%{kind: "sell", refund: nil} = written),
    do:
      gettext(
        "sell with %{cell} %{total}: nothing would remain for the sale — already imported; listed under “Already imported, with a different amount”.",
        cell: written.cell,
        total: written.cash
      )

  defp listed_credit_message(%{kind: "sell"} = written),
    do:
      gettext(
        "sell with %{cell} %{total} and a tax refund of %{refund}: %{rest} would remain for the sale — already imported; listed under “Already imported, with a different amount”.",
        cell: written.cell,
        total: written.cash,
        refund: written.refund,
        rest: written.rest
      )

  defp listed_credit_message(%{refund: nil} = written),
    do:
      gettext(
        "booking with %{cell} %{total}: nothing would remain for the booking — already imported; listed under “Already imported, with a different amount”.",
        cell: written.cell,
        total: written.cash
      )

  defp listed_credit_message(written),
    do:
      gettext(
        "booking with %{cell} %{total} and a tax refund of %{refund}: %{rest} would remain for the booking — already imported; listed under “Already imported, with a different amount”.",
        cell: written.cell,
        total: written.cash,
        refund: written.refund,
        rest: written.rest
      )

  @doc """
  `credit_error/3`, with what the preview keeps of a refused row: `nil`
  when the credit is booked, otherwise `{message, refused}`, where
  `refused` holds the row's would-be `entry` and the message it shows
  instead when the stored history holds that entry's content hash
  (`stored_credit_message/1`), and the `figures` its messages quote
  (`figures/1`). The row's kind comes from `entry`.
  """
  @spec credit_refusal(:debit | :credit | nil, Entry.t(), map()) ::
          nil
          | {String.t(),
             %{
               rule: :a5,
               entry: Entry.t(),
               message: String.t(),
               listed_message: String.t(),
               figures: [String.t()]
             }}
  def credit_refusal(direction, %Entry{} = entry, written) do
    written = Map.put(written, :kind, entry.kind)

    case credit_error(direction, entry.gross_amount, written) do
      nil ->
        nil

      message ->
        {message,
         %{
           rule: :a5,
           entry: entry,
           message: stored_credit_message(written),
           listed_message: listed_credit_message(written),
           figures: figures([written.cash, written[:refund], written[:rest]])
         }}
    end
  end

  @doc """
  The figures a row message quotes, each as the message writes it: the
  texts a view that hides amounts and quantities hides wherever the message
  holds them (`Portfolixir.Imports.Preview`'s `figures`; the privacy mode,
  Sprint 26 I22). Blank and missing ones are left out, and each is listed
  once.
  """
  @spec figures([String.t() | nil]) :: [String.t()]
  def figures(texts) do
    texts
    |> Enum.filter(&(is_binary(&1) and String.trim(&1) != ""))
    |> Enum.uniq()
  end

  # ADR-0053 A8 (the amendment of 2026-10-09, #1188): the kinds whose own
  # booking moves no cash on one account, so no tax refund split off them
  # has an account Portfolio Performance moved. A delivery and a security
  # transfer name none; a cash transfer moves its cash between two.
  @refund_uncarried_kinds ~w(inbound_delivery outbound_delivery security_transfer cash_transfer)

  @doc """
  The row message for a negative tax unit (a JSON TAX unit or a CSV Steuern
  below zero) on a row whose own cash leg cannot carry the refund split off
  it (ADR-0053 A8, #1188), with what the preview keeps of the row, or
  `nil`: `{message, refused}`, shaped as `credit_refusal/3` answers.

  A delivery or a security transfer moves no cash, so the refund would
  have no account and the apply would refuse the whole file on it; a cash
  transfer moves its cash between two accounts, and the refund would land on
  one side only, the receiver ending that much too high. Each is a row
  error with its remedy, and the rest of the file previews. Both parsers
  run it after `row_error/1` (and a CSV row after §2's check), before A5's
  `credit_refusal/3`, so a receiving transfer row is not called a credit
  that nets to nothing.

  `refused` keeps the row's would-be `entry` exactly as the parser built
  it, its split-off refund included, so its content hash does not move
  (K25), and the message the row shows instead when the stored history
  already holds that hash; `head` and `again` frame the booking a preview
  names when the remedy's booking is already stored (#1219). `refund` is the refund split off, written as the
  message quotes it: a CSV row's in the file's notation, a JSON row's in
  the reader's (`nil` when none is split off, and then nothing is refused).
  The sentences are board ux-design-2026-10-09/07-imports ③'s, one per
  kind.
  """
  @spec refund_refusal(Entry.t(), String.t() | nil) ::
          nil
          | {String.t(),
             %{
               rule: :a8,
               entry: Entry.t(),
               message: String.t(),
               listed_message: String.t(),
               head: String.t(),
               again: String.t(),
               figures: [String.t()]
             }}
  def refund_refusal(%Entry{kind: kind, companion_entries: [_ | _]} = entry, refund)
      when kind in @refund_uncarried_kinds do
    {refund_message(kind, refund),
     %{
       rule: :a8,
       entry: entry,
       message: stored_refund_message(kind, refund),
       listed_message: listed_refund_message(kind, refund),
       head: refund_head(kind, refund),
       again: refund_again(kind),
       figures: figures([refund])
     }}
  end

  def refund_refusal(%Entry{}, _refund), do: nil

  # #1219: the refusal's message up to its reason, and the sentence that
  # ends it when the booking its remedy asks for is already stored (board
  # ux-design-2026-11-01-sprint22/03 ③): "… — already booked: <booking>.
  # Do not book the inbound delivery again."
  defp refund_head("inbound_delivery", refund),
    do:
      gettext(
        "inbound delivery with a tax refund of %{refund}: an inbound delivery moves no cash, so the refund would have no account",
        refund: refund
      )

  defp refund_head("outbound_delivery", refund),
    do:
      gettext(
        "outbound delivery with a tax refund of %{refund}: an outbound delivery moves no cash, so the refund would have no account",
        refund: refund
      )

  defp refund_head("security_transfer", refund),
    do:
      gettext(
        "security transfer with a tax refund of %{refund}: a security transfer moves no cash, so the refund would have no account",
        refund: refund
      )

  defp refund_head("cash_transfer", refund),
    do:
      gettext(
        "transfer with a tax refund of %{refund}: a transfer moves cash between two accounts, and a refund split off it would land on one side only",
        refund: refund
      )

  defp refund_again("inbound_delivery"), do: gettext("Do not book the inbound delivery again.")
  defp refund_again("outbound_delivery"), do: gettext("Do not book the outbound delivery again.")
  defp refund_again("security_transfer"), do: gettext("Do not book the security transfer again.")
  defp refund_again("cash_transfer"), do: gettext("Do not book the transfer again.")

  defp refund_message("inbound_delivery", refund),
    do:
      gettext(
        "inbound delivery with a tax refund of %{refund}: an inbound delivery moves no cash, so the refund would have no account — row not imported. Book the inbound delivery by hand without it; if money did move, book that as a tax refund of its own.",
        refund: refund
      )

  defp refund_message("outbound_delivery", refund),
    do:
      gettext(
        "outbound delivery with a tax refund of %{refund}: an outbound delivery moves no cash, so the refund would have no account — row not imported. Book the outbound delivery by hand without it; if money did move, book that as a tax refund of its own.",
        refund: refund
      )

  defp refund_message("security_transfer", refund),
    do:
      gettext(
        "security transfer with a tax refund of %{refund}: a security transfer moves no cash, so the refund would have no account — row not imported. Book the security transfer by hand without it; if money did move, book that as a tax refund of its own.",
        refund: refund
      )

  defp refund_message("cash_transfer", refund),
    do:
      gettext(
        "transfer with a tax refund of %{refund}: a transfer moves cash between two accounts, and a refund split off it would land on one side only — row not imported. Book the transfer by hand without it; if money did move, book that as a tax refund of its own.",
        refund: refund
      )

  # The row was imported under an older reading (a JSON cash transfer under
  # Sprint 20's, ADR-0053 K20), so the remedy would book it twice; as A5's
  # stored message says it (#1118), with the handbook's section.
  defp stored_refund_message("inbound_delivery", refund),
    do:
      gettext(
        "inbound delivery with a tax refund of %{refund}: an inbound delivery moves no cash, so the refund would have no account — already imported, and it cannot be corrected here. Do not book the inbound delivery again; see “A negative tax inside a row” in the product documentation.",
        refund: refund
      )

  defp stored_refund_message("outbound_delivery", refund),
    do:
      gettext(
        "outbound delivery with a tax refund of %{refund}: an outbound delivery moves no cash, so the refund would have no account — already imported, and it cannot be corrected here. Do not book the outbound delivery again; see “A negative tax inside a row” in the product documentation.",
        refund: refund
      )

  defp stored_refund_message("security_transfer", refund),
    do:
      gettext(
        "security transfer with a tax refund of %{refund}: a security transfer moves no cash, so the refund would have no account — already imported, and it cannot be corrected here. Do not book the security transfer again; see “A negative tax inside a row” in the product documentation.",
        refund: refund
      )

  defp stored_refund_message("cash_transfer", refund),
    do:
      gettext(
        "transfer with a tax refund of %{refund}: a transfer moves cash between two accounts, and a refund split off it would land on one side only — already imported, and it cannot be corrected here. Do not book the transfer again; see “A negative tax inside a row” in the product documentation.",
        refund: refund
      )

  # The stored row's message when the correction lists its booking, as
  # `listed_credit_message/1` says it for A5's rows.
  defp listed_refund_message("inbound_delivery", refund),
    do:
      gettext(
        "inbound delivery with a tax refund of %{refund}: an inbound delivery moves no cash, so the refund would have no account — already imported; listed under “Already imported, with a different amount”.",
        refund: refund
      )

  defp listed_refund_message("outbound_delivery", refund),
    do:
      gettext(
        "outbound delivery with a tax refund of %{refund}: an outbound delivery moves no cash, so the refund would have no account — already imported; listed under “Already imported, with a different amount”.",
        refund: refund
      )

  defp listed_refund_message("security_transfer", refund),
    do:
      gettext(
        "security transfer with a tax refund of %{refund}: a security transfer moves no cash, so the refund would have no account — already imported; listed under “Already imported, with a different amount”.",
        refund: refund
      )

  defp listed_refund_message("cash_transfer", refund),
    do:
      gettext(
        "transfer with a tax refund of %{refund}: a transfer moves cash between two accounts, and a refund split off it would land on one side only — already imported; listed under “Already imported, with a different amount”.",
        refund: refund
      )

  defp credit_message(%{kind: "sell", refund: nil} = written),
    do:
      gettext(
        "sell with %{cell} %{total}: nothing would remain for the sale — row not imported. Book the sale by hand.",
        cell: written.cell,
        total: written.cash
      )

  defp credit_message(%{kind: "sell"} = written),
    do:
      gettext(
        "sell with %{cell} %{total} and a tax refund of %{refund}: %{rest} would remain for the sale — row not imported. Book the sale by hand, and the refund as a tax refund of its own.",
        cell: written.cell,
        total: written.cash,
        refund: written.refund,
        rest: written.rest
      )

  defp credit_message(%{refund: nil} = written),
    do:
      gettext(
        "booking with %{cell} %{total}: nothing would remain for the booking — row not imported. Enter the booking by hand.",
        cell: written.cell,
        total: written.cash
      )

  defp credit_message(written),
    do:
      gettext(
        "booking with %{cell} %{total} and a tax refund of %{refund}: %{rest} would remain for the booking — row not imported. Enter the booking by hand, and the refund as a tax refund of its own.",
        cell: written.cell,
        total: written.cash,
        refund: written.refund,
        rest: written.rest
      )

  # The text of an entry the ledger stores, each with the rule its column
  # applies (E25 S4, G24): a name is one line within its column's width, a
  # note keeps its line breaks.
  @name_rule [max: 255]
  @note_rule [multiline: true, max: Text.free_text_max()]

  @doc """
  Why a parsed entry cannot be a row of the preview, as the row's message, or
  `nil`. Both parsers run it on every entry they build, so a row the apply
  could never book is named in the preview instead:

    * a kind the ledger books on a security, without one (#1305): a CSV row
      with a blank `Wertpapier`, a JSON v1 row without its `security`;
    * a security reference that names nothing — no name, ISIN, WKN or ticker
      in catalog normal form — is not a security (E25 S5, F33);
    * an ISIN that fails the catalog's predicate (`Portfolixir.Catalog.Isin`,
      check digit included) is no ISIN (E25 S5, G23);
    * text the ledger would refuse (`text_error/1`, E25 S4, G24);
    * a booking currency or a security currency the catalog does not list
      (`Portfolixir.Catalog.Currencies.supported?/1`, #948), each with its
      own message (`currency_message/2`). An absent currency passes: the
      apply reads it as its default. The CSV parser books every row in EUR
      and writes no security currency, so it never trips this check;
    * a kind that moves shares without a quantity above 0
      (`Ledger.Transaction`'s per-kind rule), which the apply would refuse
      with the whole file. The price has the same rule, and each parser
      judges it in the terms of its own file (`negative?/2`).
  """
  @spec row_error(Entry.t()) :: String.t() | nil
  def row_error(%Entry{} = entry) do
    security_error(entry) || blank_security_error(entry) || isin_error(entry) ||
      text_error(entry) || quantity_error(entry) || bounds_error(entry) || currency_error(entry)
  end

  # #1305: the ledger books these kinds on a security
  # (`Ledger.Transaction`'s per-kind required fields), so a row naming none
  # would preview clean and then fail the whole file at the apply on
  # "Security can't be blank"; it is the row's error instead. An interest
  # payment, a fee or a tax books with or without one.
  defp security_error(%Entry{security: nil, kind: kind}) do
    case kind do
      "dividend" -> gettext("dividend without a security — row not imported")
      "buy" -> gettext("purchase without a security — row not imported")
      "sell" -> gettext("sale without a security — row not imported")
      "inbound_delivery" -> gettext("inbound delivery without a security — row not imported")
      "outbound_delivery" -> gettext("outbound delivery without a security — row not imported")
      "security_transfer" -> gettext("security transfer without a security — row not imported")
      _books_without_one -> nil
    end
  end

  defp security_error(%Entry{}), do: nil

  # The kinds the ledger books on a quantity above 0. A dividend may name the
  # shares it was paid on, and books without them. The check comes before
  # `bounds_error/1`, so a quantity the ledger rounds to 0 is named for
  # itself, not for the price past its column that the JSON parser derives
  # from it.
  @share_kinds ~w(buy sell inbound_delivery outbound_delivery security_transfer)

  defp quantity_error(%Entry{kind: kind, quantity: quantity}) when kind in @share_kinds do
    unless quantity && Decimal.gt?(Transaction.column_value(:quantity, quantity), 0),
      do: quantity_message(kind)
  end

  defp quantity_error(%Entry{}), do: nil

  defp quantity_message("buy"),
    do: gettext("buy without a quantity above 0 — row not imported")

  defp quantity_message("sell"),
    do: gettext("sell without a quantity above 0 — row not imported")

  defp quantity_message("inbound_delivery"),
    do: gettext("inbound delivery without a quantity above 0 — row not imported")

  defp quantity_message("outbound_delivery"),
    do: gettext("outbound delivery without a quantity above 0 — row not imported")

  defp quantity_message("security_transfer"),
    do: gettext("transfer without a quantity above 0 — row not imported")

  @doc """
  Whether the ledger would keep `value` below 0 in the column of `field`,
  rounded first, as the changeset rounds it before its sign checks (ADR-0016
  §2):

    * a `:price` below 0 it refuses on a trade and on a delivery (0 is a free
      allotment or a worthless write-off). A CSV row's price is its `Kurs`; a
      JSON v1 purchase's is derived from its `amount`, so each parser names
      the row in its file's terms;
    * `:taxes` below 0 are a tax refund to split off (ADR-0053 A1), and
      `:fees` below 0 a fee refund (A9). A unit the column rounds to 0, the
      residue a converter's binary floats leave (-2.2e-16), is neither.
  """
  @spec negative?(:price | :taxes | :fees, Decimal.t() | nil) :: boolean()
  def negative?(_field, nil), do: false

  def negative?(field, %Decimal{} = value),
    do: Decimal.lt?(Transaction.column_value(field, value), 0)

  # #948: both currencies are judged by the catalog's one list, the rule the
  # security and exchange-rate changesets apply, so a code the instance could
  # never value — "EURO", or a three-letter "XEU" — never books an account or
  # a booking in it. An absent currency is `nil`; a value that is not a string
  # never reaches an entry (the JSON parser names it as its row's error).
  defp currency_error(%Entry{} = entry) do
    booking_currency_error(entry.currency_code) || security_currency_error(entry.security)
  end

  defp booking_currency_error(currency) when is_binary(currency) do
    unless Currencies.supported?(currency), do: currency_message(:booking, currency)
  end

  defp booking_currency_error(_absent), do: nil

  defp security_currency_error(%{currency: currency}) when is_binary(currency) do
    unless Currencies.supported?(currency), do: currency_message(:security, currency)
  end

  defp security_currency_error(_security), do: nil

  @doc """
  The row message for a currency the catalog does not list (#948), the
  booking's (`:booking`) or its security's (`:security`), naming the value as
  the file wrote it: a string as the parser normalised it (trimmed and
  upper-cased), a number with its digits, anything else as compact JSON. The
  value is cut at 40 characters, the cut marked "…", and then every character
  the operator could not see, or that would break the warning's one line, is
  spelled `[U+XXXX]`.
  """
  @spec currency_message(:booking | :security, term()) :: String.t()
  def currency_message(:booking, value),
    do:
      gettext("currency “%{currency}” is not supported — row not imported",
        currency: shown_value(value)
      )

  def currency_message(:security, value),
    do:
      gettext("security currency “%{currency}” is not supported — row not imported",
        currency: shown_value(value)
      )

  @doc """
  The row message for a JSON v1 `time` the parser cannot read (#1306),
  naming the value as the file wrote it, shown as `currency_message/2`
  shows a value, and the two forms it reads. The row is refused: a time is
  a content-hash input, and reading it as no time would fold two same-day
  rows into one hash (ADR-0053's note of 2026-11-01).
  """
  @spec time_message(term()) :: String.t()
  def time_message(value),
    do:
      gettext("unreadable time “%{time}”: use HH:MM or HH:MM:SS — row not imported",
        time: shown_value(value)
      )

  @doc """
  The row message for the time of a CSV `Datum` the parser cannot read
  (#1370), as `time_message/1` names a JSON v1 one (#1306), with the one
  form the CSV reads. HH:MM is not among them: the CSV read it as no time
  before, so a row stored from it hashes without one, and reading it now
  would book that row a second time (ADR-0053's note of 2026-11-02).
  """
  @spec csv_time_message(String.t()) :: String.t()
  def csv_time_message(value),
    do:
      gettext("unreadable time “%{time}”: use HH:MM:SS — row not imported",
        time: shown_value(value)
      )

  @doc """
  The row message for a date the parser cannot read as YYYY-MM-DD (a JSON v1
  `date`, the date part of a CSV `Datum`), naming the value as the file
  wrote it, shown as `currency_message/2` shows a value (#1355's
  `parse_date` line: the row error was the bare atom `:invalid_format`).
  """
  @spec date_message(String.t()) :: String.t()
  def date_message(value),
    do:
      gettext("unreadable date “%{date}”: use YYYY-MM-DD — row not imported",
        date: shown_value(value)
      )

  @doc """
  The row message for a row without a date (#1355's `parse_date` line: the
  row error was the bare atom `:missing_date`).
  """
  @spec missing_date_message() :: String.t()
  def missing_date_message, do: gettext("no date — row not imported")

  @doc """
  The row message for a booking of `kind` whose row names no account to book
  it on (#1044): a CSV row with a blank `Konto`, a JSON row without its
  `account`. A transfer reads "transfer" whether it moves cash or shares, as
  the message for its missing counter account does.
  """
  @spec no_account_message(String.t()) :: String.t()
  def no_account_message("buy"),
    do: gettext("buy without an account — row not imported")

  def no_account_message("sell"),
    do: gettext("sell without an account — row not imported")

  def no_account_message("dividend"),
    do: gettext("dividend without an account — row not imported")

  def no_account_message("interest"),
    do: gettext("interest without an account — row not imported")

  def no_account_message("deposit"),
    do: gettext("deposit without an account — row not imported")

  def no_account_message("removal"),
    do: gettext("removal without an account — row not imported")

  def no_account_message("fee"),
    do: gettext("fee without an account — row not imported")

  def no_account_message("tax"),
    do: gettext("tax without an account — row not imported")

  def no_account_message("tax_refund"),
    do: gettext("tax refund without an account — row not imported")

  def no_account_message("inbound_delivery"),
    do: gettext("inbound delivery without an account — row not imported")

  def no_account_message("outbound_delivery"),
    do: gettext("outbound delivery without an account — row not imported")

  def no_account_message(kind) when kind in ~w(cash_transfer security_transfer),
    do: gettext("transfer without an account — row not imported")

  @doc """
  A value from the file as a message names it: cut at 40 characters, the cut
  marked "…", every character the operator could not see spelled
  `[U+XXXX]` — the form `currency_message/2` uses. The Imports page names an
  unsupported JSON version with it (#1267).
  """
  @spec shown(term()) :: String.t()
  def shown(value), do: shown_value(value)

  @shown_max 40
  @controls ~r/[\x{0}-\x{1F}\x{7F}-\x{9F}]/u

  defp shown_value(value) do
    written = written(value)

    if String.length(written) > @shown_max,
      do: escape_shown(String.slice(written, 0, @shown_max)) <> "…",
      else: escape_shown(written)
  end

  defp written(value) when is_binary(value), do: value
  defp written(value) when is_integer(value), do: Integer.to_string(value)
  defp written(%Decimal{} = value), do: decimal_text(value)

  defp written(value) do
    case Jason.encode(json_term(value)) do
      {:ok, json} -> json
      {:error, _} -> inspect(value, limit: 5, printable_limit: @shown_max)
    end
  end

  # A JSON number decodes to a `Decimal`; it is shown with its digits, as the
  # file wrote them ("1.50"), unless its exponent alone would outrun the cap.
  defp decimal_text(%Decimal{exp: exp} = value) when abs(exp) <= @shown_max,
    do: Decimal.to_string(value, :normal)

  defp decimal_text(value), do: Decimal.to_string(value, :scientific)

  defp json_term(%Decimal{} = value), do: Jason.Fragment.new(decimal_text(value))
  defp json_term(%{} = map), do: Map.new(map, fn {key, value} -> {key, json_term(value)} end)
  defp json_term(list) when is_list(list), do: Enum.map(list, &json_term/1)
  defp json_term(other), do: other

  defp escape_shown(text) do
    text
    |> Text.escape_invisible()
    |> then(&Regex.replace(@controls, &1, fn control -> spell(control) end))
  end

  defp spell(<<code_point::utf8>>),
    do: "[U+" <> (code_point |> Integer.to_string(16) |> String.pad_leading(4, "0")) <> "]"

  # E25 S5 (G23): an ISIN is checked with the catalog's one predicate, check
  # digit included; a lookalike never reaches the matching or a creation.
  defp isin_error(%Entry{security: %{} = security}) do
    case IdentifierAlias.normalize_isin(Map.get(security, :isin)) do
      nil ->
        nil

      isin ->
        unless Isin.valid?(isin),
          do:
            gettext("ISIN %{isin} is not a valid ISIN (shape or check digit) — row not imported",
              isin: inspect(isin)
            )
    end
  end

  defp isin_error(%Entry{}), do: nil

  # E25 S5 (F39): every amount of the entry and of its split-off refunds,
  # rounded to its column's scale as the ledger rounds it, fits its column.
  #
  # The values the file wrote are named before the price the JSON parser
  # derives from them.
  @bounds_order [:quantity, :gross_amount, :fees, :taxes, :price]

  defp bounds_error(%Entry{} = entry) do
    columns =
      Transaction.amount_columns()
      |> Enum.filter(fn {field, _column} -> field in @bounds_order end)
      |> Enum.sort_by(fn {field, _column} -> Enum.find_index(@bounds_order, &(&1 == field)) end)

    [entry | entry.companion_entries]
    |> Enum.flat_map(fn row ->
      for {field, column} <- columns,
          value = Map.fetch!(row, field),
          match?(%Decimal{}, value),
          do: {amount_label(row, field), value, column}
    end)
    |> Enum.find_value(fn {label, value, {precision, scale} = column} ->
      unless BoundedDecimal.fits_column?(BoundedDecimal.round_to_scale(value, scale), column) do
        gettext("%{field} has more than %{digits} digits before the decimal point",
          field: label,
          digits: precision - scale
        )
      end
    end)
  end

  # A split-off refund's source row is "<row>.tax_refund.<n>".
  defp amount_label(%Entry{source_row: row}, :gross_amount) when is_binary(row),
    do: gettext("tax refund")

  defp amount_label(_row, :gross_amount), do: gettext("gross amount")
  defp amount_label(_row, :quantity), do: gettext("quantity")
  defp amount_label(_row, :price), do: gettext("price")
  defp amount_label(_row, :fees), do: gettext("fees")
  defp amount_label(_row, :taxes), do: gettext("taxes")
  defp amount_label(_row, field), do: to_string(field)

  @doc """
  The row message for a number the parser could not read or that is past
  its bound (`Portfolixir.Imports.Decimals`), naming the value as the file
  wrote it, shortened (E25 S5, F39).
  """
  @spec decimal_message(term()) :: String.t()
  def decimal_message(value) do
    gettext("number %{value} cannot be read or is out of range", value: decimal_shown(value))
  end

  @doc """
  `figures` with the figures row `row`'s message quotes put in
  (`Portfolixir.Imports.Preview`'s `figures`); none, `figures` as it is.
  """
  @spec put_figures(%{pos_integer() => [String.t()]}, pos_integer(), [String.t()]) ::
          %{pos_integer() => [String.t()]}
  def put_figures(figures, _row, []), do: figures
  def put_figures(figures, row, quoted), do: Map.put(figures, row, quoted)

  @doc """
  `decimal_message/1` as a row error with the figure it quotes (`figures/1`):
  the value stands in a column of amounts or quantities, so a view that
  hides them hides it too.
  """
  @spec decimal_error(term()) :: {:error, String.t(), [String.t()]}
  def decimal_error(value),
    do: {:error, decimal_message(value), figures([decimal_shown(value)])}

  defp decimal_shown(value) do
    shown =
      case value do
        %Decimal{} = decimal -> Decimal.to_string(decimal)
        value when is_binary(value) or is_integer(value) -> to_string(value)
        other -> inspect(other, limit: 5)
      end

    String.slice(shown, 0, 40)
  end

  defp blank_security_error(%Entry{security: %{} = security}) do
    if SecurityResolver.blank_ref?(SecurityResolver.normalize_ref(security)),
      do: gettext("security without a name and without an ISIN — row not imported")
  end

  defp blank_security_error(%Entry{}), do: nil

  @doc """
  The first piece of an entry's text the ledger would refuse, as the row's
  error message, or `nil` (E25 S4, G24). Both parsers run it on every entry
  they build, so the preview names the row instead of the apply failing on
  it; the changesets apply the same rule (`Portfolixir.Input.Text`).
  """
  @spec text_error(Entry.t()) :: String.t() | nil
  def text_error(%Entry{} = entry) do
    security = entry.security || %{}

    [
      # A security's name is stored without its format characters (E25 S5,
      # G23), so it is judged as stored; what that keeps, a run of variation
      # selectors, is still refused (E25 S7, G20).
      {gettext("security name"), stored_security_name(Map.get(security, :name)), @name_rule},
      {gettext("security ISIN"), Map.get(security, :isin), @name_rule},
      {gettext("security WKN"), Map.get(security, :wkn), @name_rule},
      {gettext("security ticker"), Map.get(security, :ticker), @name_rule},
      {gettext("portfolio"), entry.pp_portfolio_name, @name_rule},
      {gettext("account"), entry.pp_account_name, @name_rule},
      {gettext("counter portfolio"), entry.pp_counter_portfolio_name, @name_rule},
      {gettext("counter account"), entry.pp_counter_account_name, @name_rule},
      {gettext("note"), entry.note, @note_rule}
    ]
    |> Enum.find_value(fn {label, value, rule} ->
      case Text.check(value, rule) do
        :ok -> nil
        {:error, :invisible_characters} -> invisible_message(label, value)
        {:error, refusal} -> refusal_message(label, refusal, rule)
      end
    end)
  end

  defp stored_security_name(name) when is_binary(name), do: Text.strip_format_characters(name)
  defp stored_security_name(name), do: name

  # E25 S7, G20: the row names the characters, which the operator cannot see
  # in the file either.
  defp invisible_message(label, value),
    do:
      gettext("%{field} contains invisible characters (%{characters})",
        field: label,
        characters: value |> Text.invisible_characters() |> Enum.join(", ")
      )

  defp refusal_message(label, :too_long, rule),
    do: gettext("%{field} is longer than %{count} characters", field: label, count: rule[:max])

  defp refusal_message(label, :control_characters, _rule),
    do: gettext("%{field} contains a control character", field: label)

  defp refusal_message(label, :invalid_encoding, _rule),
    do: gettext("%{field} is not valid UTF-8 text", field: label)

  defp detect_format(body, filename) do
    cond do
      filename && String.ends_with?(String.downcase(filename), ".json") -> :json
      filename && String.ends_with?(String.downcase(filename), ".csv") -> :csv
      starts_with_brace?(body) -> :json
      looks_like_pp_csv_header?(body) -> :csv
      true -> :unknown
    end
  end

  defp starts_with_brace?(body) do
    body
    |> String.trim_leading()
    |> String.starts_with?("{")
  end

  defp looks_like_pp_csv_header?(body) do
    body
    |> String.split("\n", parts: 2)
    |> List.first()
    |> Kernel.||("")
    |> String.contains?("Datum;Typ;Wertpapier")
  end
end
