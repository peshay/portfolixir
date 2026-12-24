defmodule Portfolixir.Imports.PortfolioPerformance.CsvParser do
  @moduledoc """
  Parses Portfolio Performance CSV export (semicolon-separated, German
  locale) into a `Portfolixir.Imports.Preview`.

  Expected columns (PP "All transactions" export, German):

      Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;
      Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle

  Important caveats relative to the JSON variant:

  - The CSV only exposes a free-form security `name`. No ISIN, WKN or
    ticker is exported, so security matching downstream falls back to
    name+currency comparison. The parser emits a per-entry warning for
    every row carrying a security.
  - Numbers use German formatting (`23.685,40`). Parsing goes through
    `Portfolixir.Imports.Decimals.parse_de/1` to keep the digits
    exact — no float round-trip. A number cell in any other notation
    (`1,234.56`, `1.5`, `12.34`) is the row's error naming the cell, never
    a guess (#1491, D-3 of the security triage of 2026-11-11).
  - **Betrag is PP's gross value, Gesamtpreis the cash** (ADR-0053).
    Portfolio Performance writes Kurs as the gross price per share, Betrag
    as the gross value before fees and taxes, Gebühren and Steuern as the
    row's fee and tax units, and Gesamtpreis as the cash that moved, always.
    A row with a Gesamtpreis books it as its `gross_amount` (§1); a row
    without one, as a converter writes it, books its Betrag. A negative
    Steuern split off as a refund is taken out of the parent's cash cell,
    the Gesamtpreis or a converter row's Betrag, so the row's bookings still
    move that cell (§5, and A1 of the amendment of 2026-10-07); a credit
    row that would then book 0 or less is a row error (A5). The content
    hash keeps reading the Betrag (`hash_amount`, §3). The kinds without
    cash ignore every money cell.
  - The CSV uses `Konto`/`Gegenkonto` to disambiguate cash-source vs.
    cash-target accounts. For trades, `Konto` is the depot (PP
    "portfolio") and `Gegenkonto` is the cash account. For cash-only
    entries, `Konto` is the cash account. The parser maps fields based
    on the German type label.
  - Transfers (#1023), as Portfolio Performance writes them: `Konto` is the
    row's own account or depot and `Gegenkonto` the other side. "Umbuchung
    (Ausgang)" is the sending side and "Umbuchung (Eingang)" the receiving
    side, for a cash account and a depot alike; a row naming a security is a
    depot's. PP's "All transactions" export writes the sending side only; an
    account's or a security's own list writes the receiving side too, so a
    file assembled from such lists can carry both. Each transfer is booked
    once, from the sending row, and the receiving row it pairs with is a row
    warning naming that row. A row of any kind with a blank `Konto`, and a
    transfer, a Kauf or a Verkauf with a blank `Gegenkonto`, is a row error
    (#1044): the ledger has no account or depot to book it on. A transfer
    row with the same name in both is no error here: its two legs are one
    account, and the apply skips it and lists it under the internal
    transfers (ADR-0050 §5).
  - A trade, a dividend and a share movement need their `Wertpapier`, a row
    that moves shares a `Stück` above 0, and a Kauf or a Verkauf a `Kurs` of
    at least 0; a row without them, and a delivery whose `Kurs` is below 0,
    is a row error: the ledger books none of them.
  - **A row is numbered as a spreadsheet shows the file** (#1128): the
    header is row 1 and the first booking row 2. The number names the row in
    a row error, the receiving side's warning, a split-off refund's id and
    note, and the apply's result; no content hash reads it.
  """

  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Imports.Decimals
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Input.BoundedDate

  NimbleCSV.define(__MODULE__.Parser, separator: ";", escape: "\"")

  @kind_map %{
    "Kauf" => "buy",
    "Verkauf" => "sell",
    "Dividende" => "dividend",
    "Zinsen" => "interest",
    "Einlage" => "deposit",
    "Entnahme" => "removal",
    "Gebühren" => "fee",
    "Steuern" => "tax",
    "Steuerrückerstattung" => "tax_refund",
    "Einlieferung" => "inbound_delivery",
    "Auslieferung" => "outbound_delivery",
    "Umbuchung (Wertpapier)" => "security_transfer"
  }

  # #1023: Portfolio Performance labels a cash account's and a depot's
  # transfer alike (`labels_de.properties`: account.TRANSFER_OUT and
  # portfolio.TRANSFER_OUT are both "Umbuchung (Ausgang)"), so the side comes
  # from the label and the kind from whether the row names a security.
  @transfer_sides %{
    "Umbuchung (Ausgang)" => :sending,
    "Umbuchung (Eingang)" => :receiving
  }

  # "Umbuchung (Wertpapier)" above is not a PP label: it is the one
  # Portfolixir's converter prompt writes, always a security transfer read
  # like PP's sending row (Konto the sender), so a PP receiving row of the
  # same transfer pairs with it as with PP's own.
  @sending_kind_labels ["Umbuchung (Wertpapier)"]

  # Deliveries and security transfers move shares but settle no cash; they carry
  # no gross_amount so a 0/blank amount does not trip the ledger's
  # "gross_amount must be greater than 0" check (#482).
  @no_cash_kinds ~w(inbound_delivery outbound_delivery security_transfer)

  @spec parse(binary(), keyword()) :: {:ok, Preview.t()} | {:error, term()}
  def parse(body, opts \\ []) when is_binary(body) do
    # A UTF-8 byte-order mark ahead of "Datum" is not part of the header.
    body = String.replace_prefix(body, "\uFEFF", "")

    case read_rows(body, opts) do
      {:error, _reason} = error ->
        error

      [] ->
        {:error, :empty_csv}

      [header_row | data_rows] ->
        with :ok <- validate_header(header_row),
             :ok <- validate_entry_count(header_row, data_rows, opts) do
          # #1128: a row is numbered as a spreadsheet shows the file, the
          # header being row 1, so the first booking row is row 2. No content
          # hash reads the number (`ImportHash.parts/2`).
          {tagged, errors, refused, figures} =
            data_rows
            |> Enum.with_index(2)
            |> Enum.reduce({[], [], [], %{}}, fn {raw, row},
                                                 {acc_entries, acc_errors, acc_refused,
                                                  acc_figures} ->
              case to_entry(header_row, raw, row) do
                {:ok, entry, side} ->
                  {[{entry, side} | acc_entries], acc_errors, acc_refused, acc_figures}

                {:error, message} ->
                  {acc_entries, [%{row: row, message: message} | acc_errors], acc_refused,
                   acc_figures}

                # The privacy mode (Sprint 26 I22): a message that quotes
                # figures names them, so a view that hides amounts hides
                # them (`Preview`'s `figures`).
                {:error, message, quoted} ->
                  {acc_entries, [%{row: row, message: message} | acc_errors], acc_refused,
                   PortfolioPerformance.put_figures(acc_figures, row, quoted)}

                # ADR-0053 A5: a refused credit keeps its would-be entry
                # (#1118).
                {:refused, message, credit} ->
                  {quoted, credit} = Map.pop(credit, :figures, [])

                  {acc_entries, [%{row: row, message: message} | acc_errors],
                   [Map.put(credit, :row, row) | acc_refused],
                   PortfolioPerformance.put_figures(acc_figures, row, quoted)}
              end
            end)

          {entries, paired} = pair_transfer_sides(Enum.reverse(tagged))

          {:ok,
           %Preview{
             format: :csv,
             source_filename: Keyword.get(opts, :filename),
             entries: entries,
             errors: Enum.sort_by(Enum.reverse(errors) ++ paired, & &1.row),
             refused_credits: Enum.reverse(refused),
             figures: figures
           }}
        end
    end
  rescue
    e in NimbleCSV.ParseError -> {:error, {:invalid_csv, Exception.message(e)}}
  end

  @required_columns ~w(Datum Typ Wertpapier Stück Kurs Betrag Gebühren Steuern Konto)

  # Security review 2026-10-12, H59: the longest line a booking row can be.
  # A note is at most `Text.free_text_max/0` (10,000) code points, at most
  # 40,000 bytes and twice that with every character a quote the file
  # escapes; the other cells are names of at most 255 code points and
  # numbers. A longer line is no export's row, and it is refused before it
  # is split into cells.
  @max_line_bytes 262_144

  # #768: a bound on how much of one file the preview holds in memory, and
  # (H59) applied before the rows are built: the body's lines are counted
  # and measured without building anything, and the parser builds at most
  # one row past the cap. A line holds at most one row (a quoted cell can
  # spread one row over several lines), so the line count is what the
  # refusal names.
  defp read_rows(body, opts) do
    max = PortfolioPerformance.max_rows(opts)

    case count_lines(body, 0, 0) do
      :too_long ->
        {:error, :malformed_payload}

      {:ok, lines} ->
        rows =
          body
          |> line_stream()
          |> __MODULE__.Parser.parse_stream(skip_headers: false)
          |> Enum.take(max + 2)

        if length(rows) > max + 1,
          do: {:error, {:too_many_rows, max(lines - 1, max + 1)}},
          else: rows
    end
  end

  # One pass over the bytes, `length` the bytes of the line read so far.
  # The bound is judged before a line break and at the end of the body, so a
  # line one byte over it is refused whether a break or the file ends it.
  defp count_lines(_rest, _lines, length) when length > @max_line_bytes, do: :too_long
  defp count_lines(<<?\n, rest::binary>>, lines, _length), do: count_lines(rest, lines + 1, 0)

  defp count_lines(<<_byte, rest::binary>>, lines, length),
    do: count_lines(rest, lines, length + 1)

  defp count_lines(<<>>, lines, 0), do: {:ok, lines}

  defp count_lines(<<>>, lines, length) when length <= @max_line_bytes,
    do: {:ok, lines + 1}

  # The body's lines, each with its line break, as the stream parser reads a
  # file.
  defp line_stream(body) do
    size = byte_size(body)

    Stream.unfold(0, fn
      from when from >= size ->
        nil

      from ->
        case :binary.match(body, "\n", scope: {from, size - from}) do
          {at, 1} -> {binary_part(body, from, at - from + 1), at + 1}
          :nomatch -> {binary_part(body, from, size - from), size}
        end
    end)
  end

  # E25 S5 (F38): the cap counts the entries the file expands into — each
  # row plus the tax refund a negative `Steuern` cell splits off — before any
  # is built. A header naming a column twice is read as `to_entry/3` reads it,
  # the last cell winning, so the count and the rows agree.
  defp validate_entry_count(header_row, rows, opts) do
    max = PortfolioPerformance.max_rows(opts)

    taxes_at =
      length(header_row) - 1 - Enum.find_index(Enum.reverse(header_row), &(&1 == "Steuern"))

    count =
      Enum.reduce(rows, 0, fn row, count ->
        count + 1 + refund_cell(Enum.at(row, taxes_at))
      end)

    if count > max, do: {:error, {:too_many_entries, count}}, else: :ok
  end

  defp refund_cell(cell) do
    case Decimals.parse_de(cell) do
      {:ok, taxes} -> if PortfolioPerformance.negative?(:taxes, taxes), do: 1, else: 0
      _other -> 0
    end
  end

  defp validate_header(header_row) do
    missing = @required_columns -- header_row

    if missing == [] do
      :ok
    else
      {:error, {:missing_columns, missing}}
    end
  end

  defp to_entry(header, row, source_row) do
    cells = Enum.zip(header, row) |> Map.new()
    pp_type = Map.get(cells, "Typ", "") |> String.trim()

    case kind(pp_type, cells) do
      {:ok, kind, side} ->
        with {:ok, entry} <- build_entry(kind, side, cells, source_row), do: {:ok, entry, side}

      :error ->
        {:error, gettext("unknown PP CSV type %{type}", type: inspect(pp_type))}
    end
  end

  defp kind(pp_type, cells) do
    case Map.fetch(@transfer_sides, pp_type) do
      {:ok, side} ->
        if present_string(Map.get(cells, "Wertpapier")),
          do: {:ok, "security_transfer", side},
          else: {:ok, "cash_transfer", side}

      :error ->
        side = if pp_type in @sending_kind_labels, do: :sending

        with {:ok, kind} <- Map.fetch(@kind_map, pp_type), do: {:ok, kind, side}
    end
  end

  # #1023: both sides of one transfer in one file. A receiving row, its
  # direction turned, equals the sending row in every field the ledger books,
  # so it pairs one to one with such a row and is left out, named as a row
  # warning with the row it was booked from. Different transfers between the
  # same accounts differ in a booked field and never pair.
  defp pair_transfer_sides(tagged) do
    sending =
      tagged
      |> Enum.filter(fn {_entry, side} -> side == :sending end)
      |> Enum.group_by(fn {entry, _} -> transfer_key(entry) end, fn {entry, _} ->
        entry.source_row
      end)

    {kept, paired, _sending} =
      Enum.reduce(tagged, {[], [], sending}, fn
        {entry, :receiving}, {kept, paired, sending} ->
          key = transfer_key(entry)

          case Map.get(sending, key, []) do
            [booked_row | rest] ->
              message =
                gettext(
                  "receiving side of the transfer in row %{row} — booked once, from that row",
                  row: booked_row
                )

              {kept, [%{row: entry.source_row, message: message} | paired],
               Map.put(sending, key, rest)}

            [] ->
              {[entry | kept], paired, sending}
          end

        {entry, _side}, {kept, paired, sending} ->
          {[entry | kept], paired, sending}
      end)

    {Enum.reverse(kept), Enum.reverse(paired)}
  end

  # ADR-0053: the two sides compare on the file's Betrag, as the content hash
  # does. Each books its own Gesamtpreis, Betrag + U on the sending row and
  # Betrag − U on the receiving one, so the booked cash of one transfer's
  # two sides differs whenever it carries units.
  defp transfer_key(%Entry{} = entry) do
    entry
    |> Map.put(:gross_amount, entry.hash_amount || entry.gross_amount)
    |> Map.take([
      :kind,
      :date,
      :time,
      :security,
      :quantity,
      :price,
      :gross_amount,
      :fees,
      :taxes,
      :pp_portfolio_name,
      :pp_account_name,
      :pp_counter_portfolio_name,
      :pp_counter_account_name
    ])
    |> Map.new(fn
      {field, %Decimal{} = value} -> {field, Decimal.normalize(value)}
      pair -> pair
    end)
  end

  defp build_entry(kind, side, cells, source_row) do
    with {:ok, date_time} <- parse_datetime(Map.get(cells, "Datum")),
         {:ok, quantity} <- Decimals.parse_de(Map.get(cells, "Stück")),
         {:ok, price} <- Decimals.parse_de(Map.get(cells, "Kurs")),
         {:ok, gross} <- Decimals.parse_de(Map.get(cells, "Betrag")),
         {:ok, total} <- gesamtpreis(kind, cells),
         {:ok, raw_fees} <- Decimals.parse_de(Map.get(cells, "Gebühren")),
         {:ok, raw_taxes} <- Decimals.parse_de(Map.get(cells, "Steuern")) do
      {date, time} = date_time
      security_name = present_string(Map.get(cells, "Wertpapier"))

      {konto, gegenkonto} =
        own_and_other(
          side,
          present_string(Map.get(cells, "Konto")),
          present_string(Map.get(cells, "Gegenkonto"))
        )

      {pp_portfolio, pp_account, pp_counter_portfolio, pp_counter_account} =
        map_accounts(kind, konto, gegenkonto)

      security =
        if security_name do
          %{name: security_name, isin: nil, wkn: nil, ticker: nil, currency: nil}
        end

      warnings = if security_name, do: ["csv-without-isin"], else: []

      {fees, taxes, tax_refund} = normalize_fees_taxes(raw_fees, raw_taxes)

      companions =
        case tax_refund do
          nil ->
            []

          refund_amount ->
            [
              %Entry{
                source_row: "#{source_row}.tax_refund.1",
                kind: "tax_refund",
                date: date,
                time: time,
                currency_code: "EUR",
                gross_amount: refund_amount,
                hash_amount: refund_amount,
                fees: Decimal.new(0),
                taxes: Decimal.new(0),
                quantity: nil,
                price: nil,
                security: security,
                pp_portfolio_name: pp_portfolio,
                pp_account_name: pp_account,
                note: "Auto-split tax refund from row #{source_row}"
              }
            ]
        end

      entry = %Entry{
        source_row: source_row,
        kind: kind,
        date: date,
        time: time,
        currency_code: "EUR",
        # ADR-0053 §1, §5 and A1: the row's cash cell is its Gesamtpreis, the
        # cash Portfolio Performance writes, or its Betrag when it has none,
        # as a converter writes it; a refund split off books beside it.
        gross_amount:
          PortfolioPerformance.parent_cash(
            PortfolioPerformance.direction(kind, side),
            total || gross,
            tax_refund
          ),
        # ADR-0053 §3: the content hash reads the file's Betrag.
        hash_amount: if(kind in @no_cash_kinds, do: nil, else: gross),
        fees: fees,
        taxes: taxes,
        quantity: quantity,
        price: price,
        security: security,
        pp_portfolio_name: pp_portfolio,
        pp_account_name: pp_account,
        pp_counter_portfolio_name: pp_counter_portfolio,
        pp_counter_account_name: pp_counter_account,
        note: present_string(Map.get(cells, "Notiz")),
        warnings: warnings,
        companion_entries: companions
      }

      # #1044: a row without an account to book on first; then what
      # `PortfolioPerformance.row_error/1` names in both formats, a kind that
      # books on a security without one first; then a Kurs the ledger could
      # not book; then a Gesamtpreis that contradicts the Betrag (ADR-0053
      # §2), so a value no column holds is named first; then a refund the
      # row's own cash leg cannot carry (A8, #1188); then a credit that would
      # book 0 or less (A5, #1118).
      readings = %{betrag: gross, total: total, fees: raw_fees, taxes: raw_taxes}
      direction = PortfolioPerformance.direction(kind, side)

      with nil <-
             account_error(kind, cells) || PortfolioPerformance.row_error(entry) ||
               kurs_error(entry) || reading_error(direction, readings, cells),
           nil <-
             PortfolioPerformance.refund_refusal(
               entry,
               tax_refund && Decimals.format_de(tax_refund)
             ),
           written = credit_written(cells, total, tax_refund, entry.gross_amount),
           nil <- PortfolioPerformance.credit_refusal(direction, entry, written) do
        {:ok, entry}
      else
        {:figures, message, figures} -> {:error, message, figures}
        {message, refused} -> {:refused, message, refused}
        message -> {:error, message}
      end
    else
      {:error, reason} when is_binary(reason) -> {:error, reason}
      {:error, {:invalid_decimal, value}} -> PortfolioPerformance.decimal_error(value)
    end
  end

  # #1044: a row that names no account the ledger could book it on is the
  # row's error, so the apply never refuses the whole file on it. Every kind
  # books on its `Konto`: the depot of a buy, a sell or a delivery, the cash
  # account of a dividend, a deposit and every other cash row. A transfer
  # moves money or shares between two accounts or depots, so it needs both
  # `Konto` and `Gegenkonto`, whichever side the row is (`own_and_other/3`
  # turns a receiving row's sides, so the apply would otherwise name the
  # opposite field). One name in both is not refused here: ADR-0050 §5 has
  # the apply skip such a transfer and report it in `internal_transfers`, as
  # it does one whose two names map onto one account. A buy or a sell books
  # its cash on the `Gegenkonto`. The message names the file's column, which
  # the operator finds in Portfolio Performance, never a ledger field.
  @transfer_kinds ~w(cash_transfer security_transfer)

  defp account_error(kind, cells) do
    konto = present_string(Map.get(cells, "Konto"))
    gegenkonto = present_string(Map.get(cells, "Gegenkonto"))
    account_error(kind, konto, gegenkonto)
  end

  defp account_error(kind, _konto, nil) when kind in @transfer_kinds,
    do: gettext("transfer without a counter account — row not imported")

  defp account_error("buy", _konto, nil),
    do: gettext("buy without a counter account — row not imported")

  defp account_error("sell", _konto, nil),
    do: gettext("sell without a counter account — row not imported")

  defp account_error(kind, nil, _gegenkonto), do: PortfolioPerformance.no_account_message(kind)
  defp account_error(_kind, _konto, _gegenkonto), do: nil

  # The ledger books a trade at a price of 0 or more and needs one, and
  # refuses a delivery priced below 0, which may have none. A row whose Kurs
  # breaks that is the row's error, so the apply never refuses the whole file
  # on it. A security transfer's Kurs is never read.
  defp kurs_error(%Entry{kind: kind, price: price}) when kind in ~w(buy sell) do
    if is_nil(price) or PortfolioPerformance.negative?(:price, price), do: kurs_message(kind)
  end

  defp kurs_error(%Entry{kind: kind, price: price})
       when kind in ~w(inbound_delivery outbound_delivery) do
    if PortfolioPerformance.negative?(:price, price), do: kurs_message(kind)
  end

  defp kurs_error(%Entry{}), do: nil

  defp kurs_message("buy"), do: gettext("buy without a Kurs of at least 0 — row not imported")
  defp kurs_message("sell"), do: gettext("sell without a Kurs of at least 0 — row not imported")

  defp kurs_message("inbound_delivery"),
    do: gettext("inbound delivery with a Kurs below 0 — row not imported")

  defp kurs_message("outbound_delivery"),
    do: gettext("outbound delivery with a Kurs below 0 — row not imported")

  # ADR-0053 §1: the kinds without cash ignore every money cell, the
  # Gesamtpreis included, as they did before it was read.
  defp gesamtpreis(kind, _cells) when kind in @no_cash_kinds, do: {:ok, nil}
  defp gesamtpreis(_kind, cells), do: Decimals.parse_de(Map.get(cells, "Gesamtpreis"))

  # ADR-0053 §2: a row carrying both readings books only when they agree to
  # the cent, both sides rounded to two places. U is Gebühren as booked (its
  # magnitude) plus Steuern as written, a negative Steuern with its sign: a
  # debit's Gesamtpreis is Betrag + U, a credit's Betrag − U, as Portfolio
  # Performance computes its gross value. A row that disagrees is
  # refused with the cells as the file wrote them; the import does not guess
  # which one is wrong. A row missing either reading, and a kind without
  # cash, is not checked.
  defp reading_error(nil, _readings, _cells), do: nil
  defp reading_error(_direction, %{betrag: nil}, _cells), do: nil
  defp reading_error(_direction, %{total: nil}, _cells), do: nil

  defp reading_error(direction, %{betrag: betrag, total: total} = readings, cells) do
    units = Decimal.add(Decimal.abs(readings.fees || Decimal.new(0)), readings.taxes || 0)

    expected =
      case direction do
        :debit -> Decimal.add(betrag, units)
        :credit -> Decimal.sub(betrag, units)
      end

    unless Decimal.equal?(Decimal.round(expected, 2), Decimal.round(total, 2)),
      do: reading_message(readings, cells, expected)
  end

  # The cells as the file wrote them, and the Gesamtpreis they give (closing
  # act, UAT: the operator could not see what the cell should have held),
  # to the cent and in the file's own notation, as the cells beside it;
  # with the figures it quotes (`PortfolioPerformance.figures/1`).
  defp reading_message(readings, cells, expected) do
    written = fn column -> cells |> Map.get(column, "") |> String.trim() end
    expected = Decimals.format_de(expected)
    quoted = [written.("Gesamtpreis"), written.("Betrag")]

    quoted =
      quoted ++
        if(readings.fees, do: [written.("Gebühren")], else: []) ++
        if(readings.taxes, do: [written.("Steuern")], else: []) ++ [expected]

    {:figures, reading_text(readings, written, expected), PortfolioPerformance.figures(quoted)}
  end

  defp reading_text(readings, written, expected) do
    total = written.("Gesamtpreis")
    amount = written.("Betrag")

    case {readings.fees, readings.taxes} do
      {nil, nil} ->
        gettext(
          "Gesamtpreis %{total} does not match Betrag %{amount} (expected %{expected}) — row not imported",
          total: total,
          amount: amount,
          expected: expected
        )

      {_fees, nil} ->
        gettext(
          "Gesamtpreis %{total} does not match Betrag %{amount} and Gebühren %{fees} (expected %{expected}) — row not imported",
          total: total,
          amount: amount,
          fees: written.("Gebühren"),
          expected: expected
        )

      {nil, _taxes} ->
        gettext(
          "Gesamtpreis %{total} does not match Betrag %{amount} and Steuern %{taxes} (expected %{expected}) — row not imported",
          total: total,
          amount: amount,
          taxes: written.("Steuern"),
          expected: expected
        )

      {_fees, _taxes} ->
        gettext(
          "Gesamtpreis %{total} does not match Betrag %{amount}, Gebühren %{fees} and Steuern %{taxes} (expected %{expected}) — row not imported",
          total: total,
          amount: amount,
          fees: written.("Gebühren"),
          taxes: written.("Steuern"),
          expected: expected
        )
    end
  end

  # ADR-0053 A5: the figures of a credit that would book 0 or less, in the
  # file's own notation: the cash cell as written (the Gesamtpreis, or the
  # Betrag of a row without one), the refund split off and what is left.
  defp credit_written(cells, total, refund, booked) do
    cell = if total, do: "Gesamtpreis", else: "Betrag"

    %{
      cell: cell,
      cash: cells |> Map.get(cell, "") |> String.trim(),
      refund: refund && Decimals.format_de(refund),
      rest: booked && Decimals.format_de(booked)
    }
  end

  # PP CSV exports a single signed value per fee/tax column. Mirror the
  # JSON-parser semantics: abs() the magnitude into the parent entry,
  # emit a companion `tax_refund` for any negative tax amount, which the
  # parent's cash leaves out (ADR-0053 §5, A1). One the ledger rounds to 0
  # is a tax of 0.
  defp normalize_fees_taxes(raw_fees, raw_taxes) do
    fees = raw_fees |> normalize_decimal() |> Decimal.abs()
    taxes_raw = normalize_decimal(raw_taxes)

    cond do
      PortfolioPerformance.negative?(:taxes, taxes_raw) ->
        {fees, Decimal.new(0), Decimal.abs(taxes_raw)}

      Decimal.lt?(taxes_raw, 0) ->
        {fees, Decimal.new(0), nil}

      true ->
        {fees, taxes_raw, nil}
    end
  end

  defp normalize_decimal(nil), do: Decimal.new(0)
  defp normalize_decimal(%Decimal{} = d), do: d

  # PP CSV writes "2026-04-29 13:00:00". For purely cash-only rows the
  # time is "00:00:00"; we keep it nil there.
  defp parse_datetime(nil), do: {:error, PortfolioPerformance.missing_date_message()}

  # #1355's parse_date line: a blank Datum, empty or only spaces, is a row
  # without a date (closing act: spaces used to read as an unreadable "").
  defp parse_datetime(value) when is_binary(value) do
    if String.trim(value) == "",
      do: {:error, PortfolioPerformance.missing_date_message()},
      else: parse_present_datetime(value)
  end

  defp parse_present_datetime(value) do
    case String.split(value, " ", parts: 2) do
      [date_part] ->
        with {:ok, date} <- parse_plausible_date(date_part) do
          {:ok, {date, nil}}
        end

      [date_part, time_part] ->
        with {:ok, date} <- parse_plausible_date(date_part),
             {:ok, time} <- parse_time(String.trim(time_part)) do
          {:ok, {date, time}}
        end
    end
  end

  # #1370, as #1306 for JSON v1: a time is a hash input, so a value the
  # parser cannot read is the row's error, never "no time": two same-day
  # rows whose times were both dropped would share one content hash, and the
  # second would count as already imported. Its check follows the date's,
  # before anything else of the row is read. A blank time is no time, and
  # every value read before reads as it did (HH:MM:SS, a fraction, a `T`
  # before it or a zone after it; midnight as no time), so no stored hash
  # moves. HH:MM was read as no time, and stays unread for that reason,
  # except midnight: "00:00" reads as no time, as "00:00:00" does, so its
  # hash is the date-only row's either way.
  defp parse_time(""), do: {:ok, nil}
  defp parse_time("00:00"), do: {:ok, nil}

  defp parse_time(text) do
    case Time.from_iso8601(text) do
      {:ok, %Time{hour: 0, minute: 0, second: 0}} -> {:ok, nil}
      {:ok, time} -> {:ok, time}
      {:error, _reason} -> {:error, PortfolioPerformance.csv_time_message(text)}
    end
  end

  defp parse_plausible_date(value) do
    case Date.from_iso8601(String.trim(value)) do
      {:ok, %Date{year: year}} when year < 1900 ->
        {:error,
         gettext(
           "implausible date %{date} (before 1900) — fix the booking in the source and re-import",
           date: String.trim(value)
         )}

      # The ledger's bounded date (E25 S4, F70), named here as the row's error
      # rather than failing the apply.
      {:ok, date} ->
        if BoundedDate.within?(date),
          do: {:ok, date},
          else: {:error, too_late(String.trim(value))}

      # #1355's parse_date line: the row's error in words, never the atom.
      {:error, _reason} ->
        {:error, PortfolioPerformance.date_message(String.trim(value))}
    end
  end

  defp too_late(value) do
    gettext(
      "implausible date %{date} (after %{latest}) — fix the booking in the source and re-import",
      date: value,
      latest: Date.to_iso8601(BoundedDate.latest())
    )
  end

  # A receiving row names itself in `Konto` and the sender in `Gegenkonto`:
  # turned, it reads as the sending row does (#1023).
  defp own_and_other(:receiving, konto, gegenkonto), do: {gegenkonto, konto}
  defp own_and_other(_side, konto, gegenkonto), do: {konto, gegenkonto}

  # For trades (Kauf/Verkauf) the PP CSV uses Konto=depot,
  # Gegenkonto=cash. For cash-only entries Konto=cash. For
  # cash_transfer Konto=source-cash, Gegenkonto=target-cash. For
  # security_transfer Konto=source-depot, Gegenkonto=target-depot.
  defp map_accounts(kind, konto, gegenkonto) when kind in ["buy", "sell"] do
    {konto, gegenkonto, nil, nil}
  end

  defp map_accounts("cash_transfer", konto, gegenkonto) do
    {nil, konto, nil, gegenkonto}
  end

  defp map_accounts("security_transfer", konto, gegenkonto) do
    {konto, nil, gegenkonto, nil}
  end

  defp map_accounts(kind, konto, _gegenkonto)
       when kind in [
              "dividend",
              "interest",
              "deposit",
              "removal",
              "fee",
              "tax",
              "tax_refund"
            ] do
    {nil, konto, nil, nil}
  end

  defp map_accounts(kind, konto, _gegenkonto)
       when kind in ["inbound_delivery", "outbound_delivery"] do
    {konto, nil, nil, nil}
  end

  defp map_accounts(_kind, konto, gegenkonto), do: {konto, gegenkonto, nil, nil}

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
end
