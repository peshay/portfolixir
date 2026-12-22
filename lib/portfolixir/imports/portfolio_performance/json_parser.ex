defmodule Portfolixir.Imports.PortfolioPerformance.JsonParser do
  @moduledoc """
  Parses Portfolio Performance JSON export v1 (the JSON variant of the
  desktop app's "Export → All Transactions" output) into a
  `Portfolixir.Imports.Preview`.

  Input schema (top-level):

      {
        "version": 1,
        "transactions": [
          {"type": "PURCHASE"|"SALE"|...,
           "account": "<cash account name>",
           "portfolio": "<depot name>",
           "otherAccount": "<for CASH_TRANSFER>",
           "otherPortfolio": "<for SECURITY_TRANSFER>",
           "date": "2023-05-17",
           "time": "10:01",
           "currency": "EUR",
           "amount": <number>,
           "shares": <number>,
           "security": {
             "name": ..., "isin": ..., "wkn": ..., "ticker": ...,
             "currency": ...
           },
           "units": [
             {"type": "FEE"|"TAX", "amount": <number>}
           ]}
        ]
      }

  Numbers are decoded via `Jason.decode/2` with `floats: :decimals` so
  no float passes through. Unknown PP types end up in `preview.errors`
  rather than as silent `Entry` skips, and so does a row whose booking or
  security currency the catalog does not list (#948), a row with a FEE unit
  below zero (ADR-0053 A9, #1177), a delivery or a transfer with a negative
  TAX unit (A8, #1188), a credit whose own booking would move 0 or less
  (A5, #1118), a `time` the parser cannot read (#1306), a kind that
  books on an account or a depot (#1044) or on a security (#1305) without
  one, a negative `amount` on a row that moves cash (#1307), a kind that
  moves shares without `shares` above 0, and a purchase whose `amount` is
  below its own fees and taxes, which would price it below 0.

  A negative TAX unit is split off into a `tax_refund` companion, and the
  row's own booking leaves it out of its `amount`, which already holds it
  (ADR-0053 A1); a purchase or sale is priced from its gross value, the
  taxes read with their sign (A2), while its content hash keeps reading the
  `amount` and the price derived before (§3, A3).
  """

  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Imports.Decimals
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Imports.SecurityName
  alias Portfolixir.Input.BoundedDate

  @kind_map %{
    "PURCHASE" => "buy",
    "SALE" => "sell",
    "DIVIDEND" => "dividend",
    "INTEREST" => "interest",
    "DEPOSIT" => "deposit",
    "REMOVAL" => "removal",
    "FEE" => "fee",
    "TAX" => "tax",
    "TAX_REFUND" => "tax_refund",
    "CASH_TRANSFER" => "cash_transfer",
    "INBOUND_DELIVERY" => "inbound_delivery",
    "OUTBOUND_DELIVERY" => "outbound_delivery",
    "SECURITY_TRANSFER" => "security_transfer"
  }

  # Deliveries and security transfers move shares but settle no cash. PP often
  # records them with amount 0; persisting that as gross_amount 0 trips the
  # ledger's "gross_amount must be greater than 0" check (#482), so these kinds
  # carry no gross_amount.
  @no_cash_kinds ~w(inbound_delivery outbound_delivery security_transfer)

  # The currency a row without one books in: the apply's default, which the
  # Imports page never overrides, and the one every CSV row books in.
  @default_currency "EUR"

  # H57: the entry warning of a row whose security's ticker was not adopted.
  @ticker_refused "ticker-not-adopted"

  @spec parse(binary(), keyword()) :: {:ok, Preview.t()} | {:error, term()}
  def parse(body, opts \\ []) when is_binary(body) do
    max_rows = PortfolioPerformance.max_rows()

    with :ok <- within_shape(body, max_rows), do: decode(body, max_rows, opts)
  end

  defp decode(body, max_rows, opts) do
    case Jason.decode(body, floats: :decimals) do
      {:ok, %{"version" => 1, "transactions" => txs}} when is_list(txs) ->
        rows = length(txs)

        # E25 S5 (F38): the cap counts the entries the file expands into —
        # each row plus the tax refunds it splits off — before any is built.
        cond do
          rows > max_rows -> {:error, {:too_many_rows, rows}}
          (entries = expanded_count(txs)) > max_rows -> {:error, {:too_many_entries, entries}}
          true -> {:ok, preview(txs, opts)}
        end

      # Version 1 with a transactions value that is not a list (#768).
      {:ok, %{"version" => 1}} ->
        {:error, :malformed_payload}

      {:ok, %{"version" => other}} ->
        {:error, {:unsupported_version, other}}

      {:ok, _} ->
        {:error, :malformed_payload}

      {:error, %Jason.DecodeError{} = e} ->
        {:error, {:invalid_json, Exception.message(e)}}
    end
  end

  # Security review 2026-10-12, H59: the shape of the body is judged before
  # it is decoded, by one pass over its bytes that builds nothing. An export
  # nests five levels (the document, its transactions, a transaction, its
  # units, a unit), so a body nested deeper than this is no export.
  @max_depth 32

  # The most elements an object, or an array below the document's own keys
  # (a transaction's units), may hold before the body is decoded: far more
  # than an export writes (a transaction has some fifteen keys and at most
  # `PortfolioPerformance.max_units/0` units, a units list past that being a
  # row error), so no export is refused by it. It holds whatever the row cap
  # is configured to.
  @max_nested_elements 1_000

  # The document's own arrays (its transactions) hold at most `max_rows`
  # elements: past it, the row cap's refusal, naming the longest one's
  # length. An object or a nested array past its bound, or a body nested past
  # `@max_depth`, is no export. A body the pass cannot judge (unbalanced
  # brackets) is left to the decoder, which names it.
  defp within_shape(body, max_rows),
    do: scan(body, [], {max_rows, @max_nested_elements}, 0)

  defp scan(<<?", rest::binary>>, stack, limits, over),
    do: scan_string(rest, stack, limits, over)

  defp scan(<<?[, rest::binary>>, stack, limits, over),
    do: open(rest, :array, stack, limits, over)

  defp scan(<<?{, rest::binary>>, stack, limits, over),
    do: open(rest, :object, stack, limits, over)

  defp scan(<<c, rest::binary>>, [container | stack], {max_rows, _} = limits, over)
       when c in [?], ?}],
       do: scan(rest, stack, limits, past_cap(container, max_rows, over))

  defp scan(<<?,, rest::binary>>, [{:array, commas, depth} | stack], limits, over)
       when depth <= 2,
       do: scan(rest, [{:array, commas + 1, depth} | stack], limits, over)

  defp scan(<<?,, _rest::binary>>, [{_type, commas, _depth} | _stack], {_, nested}, _over)
       when commas + 1 >= nested,
       do: {:error, :malformed_payload}

  defp scan(<<?,, rest::binary>>, [{type, commas, depth} | stack], limits, over),
    do: scan(rest, [{type, commas + 1, depth} | stack], limits, over)

  defp scan(<<_byte, rest::binary>>, stack, limits, over),
    do: scan(rest, stack, limits, over)

  defp scan(<<>>, stack, {max_rows, _}, over) do
    case Enum.reduce(stack, over, &past_cap(&1, max_rows, &2)) do
      0 -> :ok
      elements -> {:error, {:too_many_rows, elements}}
    end
  end

  defp scan_string(<<?\\, _escaped, rest::binary>>, stack, limits, over),
    do: scan_string(rest, stack, limits, over)

  defp scan_string(<<?", rest::binary>>, stack, limits, over),
    do: scan(rest, stack, limits, over)

  defp scan_string(<<_byte, rest::binary>>, stack, limits, over),
    do: scan_string(rest, stack, limits, over)

  defp scan_string(<<>>, stack, limits, over), do: scan(<<>>, stack, limits, over)

  defp open(_rest, _type, stack, _limits, _over) when length(stack) >= @max_depth,
    do: {:error, :malformed_payload}

  defp open(rest, type, stack, limits, over),
    do: scan(rest, [{type, 0, length(stack) + 1} | stack], limits, over)

  # The longest of the document's own arrays past the cap so far: an array
  # of n commas holds n + 1 elements.
  defp past_cap({:array, commas, depth}, max_rows, over)
       when depth <= 2 and commas + 1 > max_rows,
       do: max(over, commas + 1)

  defp past_cap(_container, _max_rows, over), do: over

  defp expanded_count(txs) do
    Enum.reduce(txs, 0, fn tx, count -> count + 1 + refund_units(tx) end)
  end

  # The companions `sum_units/1` would split off: negative TAX units of a
  # units list within the per-row cap (a longer one is a row error).
  defp refund_units(%{"units" => units}) when is_list(units) do
    if length(units) > PortfolioPerformance.max_units(),
      do: 0,
      else: Enum.count(units, &refund_unit?/1)
  end

  defp refund_units(_tx), do: 0

  defp refund_unit?(%{"type" => "TAX"} = unit) do
    case Decimals.parse(Map.get(unit, "amount", 0)) do
      {:ok, %Decimal{} = amount} -> Decimal.negative?(amount)
      _other -> false
    end
  end

  defp refund_unit?(_unit), do: false

  defp preview(txs, opts) do
    {entries, errors, refused, figures} =
      txs
      |> Enum.with_index(1)
      |> Enum.reduce({[], [], [], %{}}, fn {raw, row},
                                           {acc_entries, acc_errors, acc_refused, acc_figures} ->
        case to_entry(raw, row) do
          {:ok, entry} ->
            {[entry | acc_entries], acc_errors, acc_refused, acc_figures}

          {:error, message} ->
            {acc_entries, [%{row: row, message: message} | acc_errors], acc_refused, acc_figures}

          # The privacy mode (Sprint 26 I22): a message that quotes figures
          # names them, so a view that hides amounts hides them (`Preview`'s
          # `figures`).
          {:error, message, quoted} ->
            {acc_entries, [%{row: row, message: message} | acc_errors], acc_refused,
             PortfolioPerformance.put_figures(acc_figures, row, quoted)}

          # ADR-0053 A5: a refused credit keeps its would-be entry (#1118).
          {:refused, message, credit} ->
            {quoted, credit} = Map.pop(credit, :figures, [])

            {acc_entries, [%{row: row, message: message} | acc_errors],
             [Map.put(credit, :row, row) | acc_refused],
             PortfolioPerformance.put_figures(acc_figures, row, quoted)}
        end
      end)

    entries = Enum.reverse(entries)

    %Preview{
      format: :json,
      source_filename: Keyword.get(opts, :filename),
      entries: entries,
      errors: Enum.sort_by(Enum.reverse(errors) ++ ticker_warnings(entries), & &1.row),
      refused_credits: Enum.reverse(refused),
      figures: figures
    }
  end

  defp to_entry(%{"type" => pp_type} = raw, row) do
    case Map.fetch(@kind_map, pp_type) do
      {:ok, kind} ->
        build_entry(kind, raw, row)

      :error ->
        {:error, gettext("unknown PP transaction type %{type}", type: inspect(pp_type))}
    end
  end

  defp to_entry(_other, _row), do: {:error, gettext("missing transaction type")}

  defp build_entry(kind, raw, row) do
    with {:ok, date} <- parse_date(Map.get(raw, "date")),
         {:ok, time} <- parse_time(Map.get(raw, "time")),
         {:ok, amount} <- Decimals.parse(Map.get(raw, "amount")),
         {:ok, shares} <- Decimals.parse(Map.get(raw, "shares")),
         {:ok, {fees, taxes, refund_amounts}} <- sum_units(Map.get(raw, "units", [])),
         {:ok, currency} <- parse_currency(:booking, Map.get(raw, "currency")),
         {:ok, security, ticker_refused?} <- parse_security(Map.get(raw, "security")) do
      pp_portfolio = present_string(Map.get(raw, "portfolio"))
      pp_account = present_string(Map.get(raw, "account"))

      companions =
        refund_amounts
        |> Enum.with_index(1)
        |> Enum.map(fn {refund, idx} ->
          %Entry{
            source_row: "#{row}.tax_refund.#{idx}",
            kind: "tax_refund",
            date: date,
            time: time,
            currency_code: currency,
            gross_amount: refund,
            hash_amount: refund,
            fees: Decimal.new(0),
            taxes: Decimal.new(0),
            quantity: nil,
            price: nil,
            security: security,
            pp_portfolio_name: pp_portfolio,
            pp_account_name: pp_account,
            note: "Auto-split tax refund from entry #{row}"
          }
        end)

      # ADR-0053 A2: the price comes from the gross value, the taxes read with
      # their sign, as Portfolio Performance derives it; A3: the hash keeps
      # the price derived from the positive taxes alone.
      price = derive_price(kind, amount, shares, fees, signed_taxes(taxes, refund_amounts))
      old_price = derive_price(kind, amount, shares, fees, taxes)

      entry = %Entry{
        source_row: row,
        kind: kind,
        date: date,
        time: time,
        currency_code: currency,
        # ADR-0053 A1 (the amendment of 2026-10-07): PP's `amount` is the cash
        # the row moves, a negative tax unit inside it, so the row's own
        # booking leaves out the refunds split off beside it: a credit books
        # `amount` less them, a debit `amount` plus them.
        gross_amount:
          if(kind in @no_cash_kinds,
            do: nil,
            else:
              PortfolioPerformance.parent_cash(
                PortfolioPerformance.direction(kind, nil),
                amount,
                refund_total(refund_amounts)
              )
          ),
        # ADR-0053 §3 and A3: a JSON row's hash amount is its `amount`, which
        # it books too unless a refund is split off.
        hash_amount: if(kind in @no_cash_kinds, do: nil, else: amount),
        fees: fees,
        taxes: taxes,
        quantity: shares,
        price: price,
        # ADR-0053 A3: a trade with a negative tax unit keeps the price its
        # hash read before the amendment of 2026-10-07 as the hash's price
        # input. `derive_price/5` gives nil for a kind without a price.
        hash_price: if(refund_amounts != [], do: old_price),
        security: security,
        pp_portfolio_name: pp_portfolio,
        pp_account_name: pp_account,
        pp_counter_portfolio_name: present_string(Map.get(raw, "otherPortfolio")),
        pp_counter_account_name: present_string(Map.get(raw, "otherAccount")),
        note: present_string(Map.get(raw, "note")),
        warnings: if(ticker_refused?, do: [@ticker_refused], else: []),
        companion_entries: companions
      }

      check_entry(entry, amount, refund_amounts, Map.get(raw, "units"))
    else
      {:error, reason} when is_binary(reason) ->
        {:error, reason}

      {:error, {:invalid_decimal, value}} ->
        PortfolioPerformance.decimal_error(value)

      {:error, {:invalid_unit, unit}} ->
        # The unit as the file wrote it may hold an amount: it is quoted as
        # a figure.
        {:error, gettext("invalid unit %{unit}", unit: unit),
         PortfolioPerformance.figures([unit])}

      {:error, {:invalid_currency, which, value}} ->
        {:error, PortfolioPerformance.currency_message(which, value)}

      {:error, reason} ->
        {:error, inspect(reason)}
    end
  end

  # The row's checks, the first that refuses it naming it. #1044: a row
  # without an account or a depot to book on first; then a kind that books on
  # a security without one (#1305); then E25 S4 (G24)
  # and S5 (F33): a security that names nothing, and text the ledger would
  # refuse, are this row's error; so is a row that moves shares without a
  # quantity above 0, and a currency the catalog does not list (#948);
  # then a negative `amount` on a row that moves cash (#1307); then a fee
  # refund (ADR-0053 A9, #1177); then a refund the row's own cash leg
  # cannot carry (A8, #1188); then a purchase its own fees and taxes would
  # price below 0; then a credit that would book 0 or less (A5, #1118).
  defp check_entry(%Entry{kind: kind} = entry, amount, refund_amounts, units) do
    case account_error(entry) || security_error(entry) || PortfolioPerformance.row_error(entry) do
      nil ->
        negative_amount_error(kind, amount) ||
          fee_refusal(entry, amount, units) ||
          refund_refusal(entry, refund_amounts) ||
          price_error(entry, amount, refund_amounts) ||
          credit_refusal(kind, amount, refund_amounts, entry)

      message ->
        {:error, message}
    end
  end

  defp parse_date(nil), do: {:error, PortfolioPerformance.missing_date_message()}

  defp parse_date(value) when is_binary(value) do
    case Date.from_iso8601(value) do
      {:ok, %Date{year: year}} when year < 1900 ->
        {:error,
         gettext(
           "implausible date %{date} (before 1900) — fix the booking in the source and re-import",
           date: value
         )}

      # The ledger's bounded date (E25 S4, F70), named here as the row's error
      # rather than failing the apply.
      {:ok, date} = ok ->
        if BoundedDate.within?(date) do
          ok
        else
          {:error,
           gettext(
             "implausible date %{date} (after %{latest}) — fix the booking in the source and re-import",
             date: value,
             latest: Date.to_iso8601(BoundedDate.latest())
           )}
        end

      # #1355's parse_date line: the row's error in words, never the atom.
      {:error, _reason} ->
        {:error, PortfolioPerformance.date_message(value)}
    end
  end

  # A date that is not even a string (#768).
  defp parse_date(other), do: {:error, gettext("invalid date %{date}", date: inspect(other))}

  # #1306: a time is a hash input, so a value the parser cannot read is the
  # row's error, never "no time": two same-day rows whose times were both
  # dropped would share one content hash, and the second would count as
  # already imported. An absent or blank time is no time; every value read
  # before reads as it did, so no stored hash moves.
  defp parse_time(nil), do: {:ok, nil}

  defp parse_time(value) when is_binary(value) do
    # PP exports HH:MM; pad to HH:MM:SS for Time.from_iso8601/1.
    padded =
      case String.length(value) do
        5 -> value <> ":00"
        _ -> value
      end

    cond do
      String.trim(value) == "" ->
        {:ok, nil}

      match?({:ok, _time}, Time.from_iso8601(padded)) ->
        Time.from_iso8601(padded)

      true ->
        {:error, PortfolioPerformance.time_message(value)}
    end
  end

  defp parse_time(other), do: {:error, PortfolioPerformance.time_message(other)}

  # Folds the `units` array. Negative TAX units are extracted into a
  # `refunds` list — the parent entry takes `Decimal.abs/1` of every
  # value, and each negative TAX becomes a companion `tax_refund`
  # entry created in `build_entry/3`, which the parent's cash leaves out
  # (ADR-0053 A1). FEE units are always summed by absolute value (PP has no
  # "fee refund" kind).
  # A unit that is not a map, or whose amount is not a finite decimal, fails
  # the row instead of the process (#768).
  # E25 S5 (F38): a units list past the per-row cap is a row error.
  defp sum_units(units) when is_list(units) do
    if length(units) > PortfolioPerformance.max_units(),
      do: {:error, gettext("more units (fees and taxes) than one booking carries")},
      else: sum_bounded_units(units)
  end

  defp sum_units(_), do: {:ok, {Decimal.new(0), Decimal.new(0), []}}

  defp sum_bounded_units(units) do
    Enum.reduce_while(units, {:ok, {Decimal.new(0), Decimal.new(0), []}}, fn
      %{} = unit, {:ok, {fees, taxes, refunds}} ->
        case Decimals.parse(Map.get(unit, "amount", 0)) do
          {:ok, nil} ->
            {:cont, {:ok, {fees, taxes, refunds}}}

          {:ok, amount} ->
            {:cont, {:ok, fold_unit(Map.get(unit, "type"), amount, fees, taxes, refunds)}}

          {:error, _} ->
            {:halt, {:error, {:invalid_decimal, unit["amount"]}}}
        end

      other, _acc ->
        {:halt, {:error, {:invalid_unit, inspect(other)}}}
    end)
    |> case do
      {:ok, {fees, taxes, refunds}} -> {:ok, {fees, taxes, Enum.reverse(refunds)}}
      {:error, _} = error -> error
    end
  end

  # ADR-0053 A5: a credit that would book 0 or less, named with its figures;
  # the refusal keeps the row's would-be entry, so the preview can tell a row
  # already imported (#1118). A JSON number has no notation of its own, so
  # its figures are written to the cent in the reader's, the gettext locale
  # the sentence around them is translated in, and its `amount` is named as
  # board ux-design-2026-10-07/01-import-preview ③ names the cash a row
  # moves, "Gesamtpreis" (the α closing act, UAT persona).
  defp credit_refusal(kind, amount, refunds, %Entry{gross_amount: booked} = entry) do
    refund = refund_total(refunds)
    locale = Gettext.get_locale(PortfolixirWeb.Gettext)

    written = %{
      cell: "Gesamtpreis",
      cash: amount && Decimals.format_locale(amount, locale),
      refund: refund && Decimals.format_locale(refund, locale),
      rest: booked && Decimals.format_locale(booked, locale)
    }

    case PortfolioPerformance.credit_refusal(
           PortfolioPerformance.direction(kind, nil),
           entry,
           written
         ) do
      nil -> {:ok, entry}
      {message, refused} -> {:refused, message, refused}
    end
  end

  # ADR-0053 A9 (the amendment of 2026-10-09, #1177): a FEE unit below zero
  # is a fee refund, which no ledger kind books yet, so the row is an error
  # named with its remedy until a fee-refund kind exists. The units fold
  # does not change: the would-be entry keeps the fee every stored row was
  # hashed with, the magnitudes summed (7.00 for FEE 5.00 and FEE -2.00),
  # and the preview keeps it beside the row error as A8 keeps its rows. The
  # message names the refunded fee and the fees less it, as Portfolio
  # Performance nets them, in the reader's notation. A sale is "the sale",
  # every other kind "the booking" (board ux-design-2026-10-09/07-imports ③).
  #
  # A refund larger than the fees nets below zero, a fee the ledger refuses
  # (`Ledger.Transaction`), so that remedy names what the booking drawer
  # takes to book the cash Portfolio Performance shows, the row's `amount`
  # as "Gesamtpreis", without a fee (#1188): a buy or sell in its security's
  # currency books quantity × price, so its remedy names the price,
  # Gesamtpreis ÷ quantity; a cross-currency one asks its settlement amount,
  # the Gesamtpreis; any other kind takes the cash itself. A row that moves
  # no cash (a delivery, a security transfer) or has no `amount` is booked
  # without a fee.
  defp fee_refusal(%Entry{} = entry, amount, units) do
    fees = fee_units(units)

    case Enum.filter(fees, &Decimal.negative?/1) do
      [] ->
        nil

      refunds ->
        locale = Gettext.get_locale(PortfolixirWeb.Gettext)
        net = Enum.reduce(fees, &Decimal.add/2)

        written = %{
          fee: refunds |> Enum.reduce(&Decimal.add/2) |> Decimals.format_locale(locale),
          net: Decimals.format_locale(net, locale),
          cash: fee_cash(entry, amount, locale),
          stored: Decimals.format_locale(entry.fees, locale)
        }

        written = Map.merge(written, drawer_figures(entry, amount, locale))

        {:refused, fee_message(entry.kind, Decimal.negative?(net), written),
         %{
           rule: :a9,
           entry: entry,
           message: stored_fee_message(entry.kind, written),
           listed_message: listed_fee_message(entry.kind, written),
           head: fee_head(entry.kind, written),
           again: fee_again(entry.kind),
           figures: PortfolioPerformance.figures(Map.values(written))
         }}
    end
  end

  # What the drawer takes for a buy or sell booked without a fee: in its
  # security's currency the price that books the Gesamtpreis (`:price`, with
  # the `:quantity` it divides by), across currencies the settlement amount
  # (`:settlement`). Any other row takes its cash, and names neither.
  # `PortfolioPerformance.row_error/1` has refused a trade without a quantity
  # above 0 by then.
  defp drawer_figures(%Entry{kind: kind} = entry, %Decimal{} = amount, locale)
       when kind in ~w(buy sell) do
    if cross_currency?(entry) do
      %{settlement: Decimals.format_locale(amount, locale)}
    else
      %{
        price: amount |> Decimal.div(entry.quantity) |> Decimals.format_price_locale(locale),
        quantity: Decimals.format_quantity_locale(entry.quantity, locale)
      }
    end
  end

  defp drawer_figures(_entry, _amount, _locale), do: %{}

  # A row without a currency books in the default, so it is compared there.
  defp cross_currency?(%Entry{currency_code: currency, security: %{currency: security}})
       when is_binary(security),
       do: security != (currency || @default_currency)

  defp cross_currency?(_entry), do: false

  defp fee_cash(%Entry{kind: kind}, _amount, _locale) when kind in @no_cash_kinds, do: nil
  defp fee_cash(_entry, %Decimal{} = amount, locale), do: Decimals.format_locale(amount, locale)
  defp fee_cash(_entry, _amount, _locale), do: nil

  # The FEE units of a row whose units `sum_units/1` read, each with its
  # sign; a unit without an amount reads as none.
  defp fee_units(units) when is_list(units) do
    Enum.flat_map(units, fn
      %{"type" => "FEE"} = unit ->
        case Decimals.parse(Map.get(unit, "amount", 0)) do
          {:ok, %Decimal{} = amount} -> [amount]
          _none -> []
        end

      _other ->
        []
    end)
  end

  defp fee_units(_units), do: []

  defp fee_message("sell", true, %{cash: nil} = written),
    do:
      gettext(
        "sell with a negative fee (%{fee}): the import does not book a fee refund yet — row not imported. Book the sale by hand without a fee.",
        fee: written.fee
      )

  defp fee_message("sell", true, %{price: price} = written),
    do:
      gettext(
        "sell with a negative fee (%{fee}): the import does not book a fee refund yet — row not imported. Book the sale by hand without a fee, at the price %{price} (Gesamtpreis %{cash} ÷ %{quantity}).",
        fee: written.fee,
        price: price,
        cash: written.cash,
        quantity: written.quantity
      )

  defp fee_message("sell", true, %{settlement: settlement} = written),
    do:
      gettext(
        "sell with a negative fee (%{fee}): the import does not book a fee refund yet — row not imported. Book the sale by hand without a fee, with the settlement amount %{settlement} (the Gesamtpreis Portfolio Performance shows).",
        fee: written.fee,
        settlement: settlement
      )

  defp fee_message(_kind, true, %{cash: nil} = written),
    do:
      gettext(
        "booking with a negative fee (%{fee}): the import does not book a fee refund yet — row not imported. Enter the booking by hand without a fee.",
        fee: written.fee
      )

  defp fee_message(_kind, true, %{price: price} = written),
    do:
      gettext(
        "booking with a negative fee (%{fee}): the import does not book a fee refund yet — row not imported. Enter the booking by hand without a fee, at the price %{price} (Gesamtpreis %{cash} ÷ %{quantity}).",
        fee: written.fee,
        price: price,
        cash: written.cash,
        quantity: written.quantity
      )

  defp fee_message(_kind, true, %{settlement: settlement} = written),
    do:
      gettext(
        "booking with a negative fee (%{fee}): the import does not book a fee refund yet — row not imported. Enter the booking by hand without a fee, with the settlement amount %{settlement} (the Gesamtpreis Portfolio Performance shows).",
        fee: written.fee,
        settlement: settlement
      )

  defp fee_message(_kind, true, written),
    do:
      gettext(
        "booking with a negative fee (%{fee}): the import does not book a fee refund yet — row not imported. Enter the booking by hand at the cash Portfolio Performance shows, Gesamtpreis %{cash}, without a fee.",
        fee: written.fee,
        cash: written.cash
      )

  defp fee_message("sell", false, written),
    do:
      gettext(
        "sell with a negative fee (%{fee}): the import does not book a fee refund yet — row not imported. Book the sale by hand, with its fees less the refund (%{net}).",
        fee: written.fee,
        net: written.net
      )

  defp fee_message(_kind, false, written),
    do:
      gettext(
        "booking with a negative fee (%{fee}): the import does not book a fee refund yet — row not imported. Enter the booking by hand, with its fees less the refund (%{net}).",
        fee: written.fee,
        net: written.net
      )

  # #1219: the message up to its reason, and the sentence that ends it when
  # the booking the remedy asks for is already stored (board
  # ux-design-2026-11-01-sprint22/03 ③).
  defp fee_head("sell", written),
    do:
      gettext("sell with a negative fee (%{fee}): the import does not book a fee refund yet",
        fee: written.fee
      )

  defp fee_head(_kind, written),
    do:
      gettext("booking with a negative fee (%{fee}): the import does not book a fee refund yet",
        fee: written.fee
      )

  defp fee_again("sell"), do: gettext("Do not book the sale again.")
  defp fee_again(_kind), do: gettext("Do not enter the booking again.")

  # A row imported before A9 refused it holds the cash the file states (its
  # `amount`) and the fees summed by magnitude, which stay as stored until
  # the fee-refund record (#1177); the remedy would book it twice.
  defp stored_fee_message("sell", written),
    do:
      gettext(
        "sell with a negative fee (%{fee}): the import does not book a fee refund yet — already imported with fees of %{stored}, and it cannot be corrected here. Do not book the sale again; see “A negative tax inside a row” in the product documentation.",
        fee: written.fee,
        stored: written.stored
      )

  defp stored_fee_message(_kind, written),
    do:
      gettext(
        "booking with a negative fee (%{fee}): the import does not book a fee refund yet — already imported with fees of %{stored}, and it cannot be corrected here. Do not enter the booking again; see “A negative tax inside a row” in the product documentation.",
        fee: written.fee,
        stored: written.stored
      )

  # The stored row's message when the correction lists its booking (a
  # negative tax unit on the same row moves a cash account's figure, A10):
  # the line carries its figures and its remedy, so the message points there.
  defp listed_fee_message("sell", written),
    do:
      gettext(
        "sell with a negative fee (%{fee}): the import does not book a fee refund yet — already imported with fees of %{stored}; listed under “Already imported, with a different amount”.",
        fee: written.fee,
        stored: written.stored
      )

  defp listed_fee_message(_kind, written),
    do:
      gettext(
        "booking with a negative fee (%{fee}): the import does not book a fee refund yet — already imported with fees of %{stored}; listed under “Already imported, with a different amount”.",
        fee: written.fee,
        stored: written.stored
      )

  # ADR-0053 A8: a refund split off a delivery, a security transfer or a
  # cash transfer, named in the reader's notation as A5's figures are.
  defp refund_refusal(entry, refunds) do
    written =
      refunds
      |> refund_total()
      |> then(&(&1 && Decimals.format_locale(&1, Gettext.get_locale(PortfolixirWeb.Gettext))))

    case PortfolioPerformance.refund_refusal(entry, written) do
      nil -> nil
      {message, refused} -> {:refused, message, refused}
    end
  end

  # A purchase's price is its `amount` less its fees and taxes, divided by
  # its shares (`derive_price/5`), so an `amount` below them prices it below
  # 0, which the ledger refuses with the whole file; it is the row's error
  # instead. The taxes read with their sign, as the price reads them. The
  # figures are written with the places the ledger keeps, so two amounts that
  # differ below the cent never read alike. A sale's price cannot fall below
  # 0 without its cash doing so, which A5 names.
  defp price_error(%Entry{kind: "buy", price: price} = entry, %Decimal{} = amount, refunds) do
    if PortfolioPerformance.negative_price?(price) do
      locale = Gettext.get_locale(PortfolixirWeb.Gettext)
      paid = Decimals.format_price_locale(amount, locale)

      costs =
        entry.taxes
        |> signed_taxes(refunds)
        |> Decimal.add(entry.fees)
        |> Decimals.format_price_locale(locale)

      {:error,
       gettext(
         "purchase with an amount of %{amount}, less than its fees and taxes of %{costs}: the amount is the cash paid, fees and taxes included — row not imported",
         amount: paid,
         costs: costs
       ), PortfolioPerformance.figures([paid, costs])}
    end
  end

  defp price_error(%Entry{}, _amount, _refunds), do: nil

  # The row's taxes with their sign: the positive TAX units less the
  # negative ones split off as refunds. Without a refund, the taxes as they
  # are.
  defp signed_taxes(taxes, refunds), do: Enum.reduce(refunds, taxes, &Decimal.sub(&2, &1))

  # The refunds split off one row, together; `nil` when none is.
  defp refund_total([]), do: nil
  defp refund_total(refunds), do: Enum.reduce(refunds, &Decimal.add/2)

  defp fold_unit(type, amount, fees, taxes, refunds) do
    abs_amount = Decimal.abs(amount)
    negative? = Decimal.compare(amount, 0) == :lt

    case type do
      "FEE" -> {Decimal.add(fees, abs_amount), taxes, refunds}
      "TAX" when negative? -> {fees, taxes, [abs_amount | refunds]}
      "TAX" -> {fees, Decimal.add(taxes, abs_amount), refunds}
      _ -> {fees, taxes, refunds}
    end
  end

  # Security review 2026-10-12, H57: a ticker the catalog would refuse on
  # the security it creates is not adopted, and the security is matched and
  # created by what else the file names; the flag becomes one row warning
  # per security (`ticker_warnings/1`).
  defp parse_security(%{} = sec) do
    with {:ok, currency} <- parse_currency(:security, Map.get(sec, "currency")) do
      ticker = present_string(Map.get(sec, "ticker"))
      refused? = is_binary(ticker) and not Security.ticker_valid?(ticker)

      {:ok,
       %{
         name: present_string(Map.get(sec, "name")) |> SecurityName.read(),
         isin: present_string(Map.get(sec, "isin")) |> normalize_isin(),
         wkn: present_string(Map.get(sec, "wkn")),
         ticker: if(refused?, do: nil, else: ticker),
         currency: currency
       }, refused?}
    end
  end

  # Absent, or not a map at all (#768): no security on the row.
  defp parse_security(_other), do: {:ok, nil, false}

  # H57: one warning per security whose ticker was not adopted, on its first
  # row that imports, naming the security and the remedy.
  defp ticker_warnings(entries) do
    {warnings, _warned} =
      Enum.reduce(entries, {[], MapSet.new()}, fn %Entry{security: security} = entry,
                                                  {warnings, warned} ->
        if @ticker_refused in entry.warnings and not MapSet.member?(warned, security) do
          message =
            gettext(
              "%{name}: the ticker in the file is not a valid ticker symbol and is not adopted; the security is created without a ticker. Record the ticker on the security afterwards.",
              name: security.name || security.isin || security.wkn
            )

          {[%{row: entry.source_row, message: message} | warnings], MapSet.put(warned, security)}
        else
          {warnings, warned}
        end
      end)

    Enum.reverse(warnings)
  end

  # #1044: a row that names no account or depot its kind books on
  # (`Ledger.Transaction`'s per-kind required fields) is the row's error, so
  # the apply never refuses the whole file on it. A transfer needs both its
  # sides, and its other side is named first, as in a CSV. A kind that moves
  # cash books on its `account`; a trade, a delivery and a security transfer
  # book on their `portfolio`. Any other name a row leaves out, a dividend's
  # depot or a delivery's account, is none the ledger asks for.
  @depot_kinds ~w(buy sell inbound_delivery outbound_delivery)

  defp account_error(%Entry{kind: "cash_transfer", pp_counter_account_name: nil}),
    do: gettext("transfer without a counter account — row not imported")

  defp account_error(%Entry{kind: "security_transfer", pp_counter_portfolio_name: nil}),
    do: gettext("transfer without a counter account — row not imported")

  defp account_error(%Entry{kind: "security_transfer" = kind, pp_portfolio_name: nil}),
    do: PortfolioPerformance.no_account_message(kind)

  defp account_error(%Entry{kind: kind, pp_account_name: nil}) when kind not in @no_cash_kinds,
    do: PortfolioPerformance.no_account_message(kind)

  defp account_error(%Entry{kind: kind, pp_portfolio_name: nil}) when kind in @depot_kinds,
    do: no_depot_message(kind)

  defp account_error(%Entry{}), do: nil

  defp no_depot_message("buy"), do: gettext("buy without a depot — row not imported")
  defp no_depot_message("sell"), do: gettext("sell without a depot — row not imported")

  defp no_depot_message("inbound_delivery"),
    do: gettext("inbound delivery without a depot — row not imported")

  defp no_depot_message("outbound_delivery"),
    do: gettext("outbound delivery without a depot — row not imported")

  # #1307: Portfolio Performance writes a row's `amount` as a magnitude and
  # its kind carries the sign. A negative one on a row that moves cash
  # previewed without a word, and the apply then skipped it as "without an
  # amount", the wrong reason; on a credit A5 called it a booking that nets
  # to nothing. It is the row's error, named first among the money checks,
  # its figure in the reader's notation. A ledger booking's cash is above
  # zero, so no such row was ever stored and no hash is affected.
  defp negative_amount_error(kind, %Decimal{} = amount) when kind not in @no_cash_kinds do
    if Decimal.negative?(amount) do
      written = Decimals.format_locale(amount, Gettext.get_locale(PortfolixirWeb.Gettext))
      {:error, negative_amount_message(kind, written), PortfolioPerformance.figures([written])}
    end
  end

  defp negative_amount_error(_kind, _amount), do: nil

  defp negative_amount_message("buy", amount),
    do:
      gettext(
        "purchase with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

  defp negative_amount_message("sell", amount),
    do:
      gettext(
        "sale with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

  defp negative_amount_message("dividend", amount),
    do:
      gettext(
        "dividend with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

  defp negative_amount_message("interest", amount),
    do:
      gettext(
        "interest with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

  defp negative_amount_message("deposit", amount),
    do:
      gettext(
        "deposit with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

  defp negative_amount_message("removal", amount),
    do:
      gettext(
        "removal with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

  defp negative_amount_message("fee", amount),
    do:
      gettext(
        "fee with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

  defp negative_amount_message("tax", amount),
    do:
      gettext(
        "tax with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

  defp negative_amount_message("tax_refund", amount),
    do:
      gettext(
        "tax refund with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

  defp negative_amount_message("cash_transfer", amount),
    do:
      gettext(
        "transfer with a negative amount (%{amount}): give the magnitude; the kind carries the sign — row not imported",
        amount: amount
      )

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

  # #948: a code is trimmed and upper-cased, and judged against the catalog's
  # list by `PortfolioPerformance.row_error/1`. An absent currency (no key,
  # `null`, or blank) is `nil`, which the apply reads as its default. A value
  # that is present but not a string is the row's error here, named as the
  # file wrote it, as a number the parser cannot read is.
  defp parse_currency(_which, value) when is_binary(value) do
    case value |> String.trim() |> String.upcase() do
      "" -> {:ok, nil}
      # H58: detached from the upload body, as `present_string/1` is.
      code -> {:ok, :binary.copy(code)}
    end
  end

  defp parse_currency(_which, nil), do: {:ok, nil}
  defp parse_currency(which, other), do: {:error, {:invalid_currency, which, other}}

  defp normalize_isin(nil), do: nil

  defp normalize_isin(value) when is_binary(value) do
    value |> String.trim() |> String.upcase()
  end

  defp present_string(nil), do: nil

  # Security review 2026-10-12, H58: a cell the entry keeps is copied out of
  # the upload body. Trimmed, it is a slice of the body; a slice longer than
  # 64 bytes that crosses into another process (a page task, the preview
  # store) references the whole body there, and the heap cap counts the body
  # once per such slice.
  defp present_string(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> :binary.copy(trimmed)
    end
  end

  defp present_string(_), do: nil

  # For buy/sell PP gives both `amount` (the cash paid or received,
  # fees and taxes included) and `shares`. The per-share `price` is
  # derived from the gross value, as PP derives it
  # (`PortfolioTransaction.getGrossValueAmount`): the amount net of fees
  # and taxes for buys, with them added back for sells, the taxes read
  # with their sign (ADR-0053 A2), so the ledger keeps a normalised
  # per-unit cost basis matching what PP shows in its trade table, and a
  # sale's proceeds equal the cash its own booking moves.
  defp derive_price("buy", amount, %Decimal{} = shares, fees, taxes)
       when not is_nil(amount) do
    if Decimal.equal?(shares, 0) do
      nil
    else
      amount
      |> Decimal.sub(fees || Decimal.new(0))
      |> Decimal.sub(taxes || Decimal.new(0))
      |> Decimal.div(shares)
    end
  end

  defp derive_price("sell", amount, %Decimal{} = shares, fees, taxes)
       when not is_nil(amount) do
    if Decimal.equal?(shares, 0) do
      nil
    else
      amount
      |> Decimal.add(fees || Decimal.new(0))
      |> Decimal.add(taxes || Decimal.new(0))
      |> Decimal.div(shares)
    end
  end

  defp derive_price(_kind, _amount, _shares, _fees, _taxes), do: nil
end
