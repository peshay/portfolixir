defmodule Portfolixir.Imports.PortfolioPerformance.JsonParserTest do
  # What one row of a Portfolio Performance JSON export becomes on the
  # preview: an entry, or the row's error in the reader's language. A table
  # holds one field or one rule, and names every row of it that does not hold.
  # What a whole file is refused for is in parser_robustness_test.exs, what a
  # refused row leaves in the ledger in negative_tax_booking_test.exs.
  use ExUnit.Case, async: true

  import Portfolixir.PPExport

  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.ImportHash
  alias Portfolixir.Imports.PortfolioPerformance.JsonParser
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Input.BoundedDate

  # What a row says unless the table changes it: every name and figure a row
  # can carry, so that a table takes out the one it is about.
  @complete %{
    account: "Giro",
    portfolio: "Depot-A",
    otherAccount: "Tagesgeld",
    otherPortfolio: "Depot-B",
    date: "2026-03-07",
    currency: "EUR",
    amount: "100.00",
    shares: "10",
    security: %{name: "Example Fund", currency: "EUR"}
  }

  # User story:
  # As a local portfolio maintainer importing the JSON variant of my
  # Portfolio Performance "All Transactions" export,
  # I want each transaction type to become the matching ledger kind on the
  # accounts, depots and security my export names,
  # so that the preview tells me exactly what the importer would create.
  test "each kind of the sample export becomes an entry on its accounts" do
    body = fixture!("sample.json")

    assert {:ok, %Preview{format: :json, source_filename: "sample.json"} = preview} =
             JsonParser.parse(body, filename: "sample.json")

    assert preview.errors == []
    assert Enum.map(preview.entries, & &1.source_row) == Enum.to_list(1..13)

    share = %{isin: "USEXMPL10014", wkn: "ARBOL1", ticker: "ARBL"}
    fund = %{isin: "IEEXMPL20018", wkn: "WORLD1", ticker: "XWLD"}

    # {kind, depot, account, counter depot, counter account, security}
    assert Enum.map(preview.entries, &places/1) == [
             {"buy", "Test-Depot", "Test-Cash", nil, nil, share},
             {"sell", "Test-Depot", "Test-Cash", nil, nil, share},
             {"dividend", nil, "Test-Cash", nil, nil, share},
             {"interest", nil, "Test-Cash", nil, nil, nil},
             {"deposit", nil, "Test-Cash", nil, nil, nil},
             {"removal", nil, "Test-Cash", nil, nil, nil},
             {"fee", nil, "Test-Cash", nil, nil, nil},
             {"tax", nil, "Test-Cash", nil, nil, nil},
             {"tax_refund", nil, "Test-Cash", nil, nil, nil},
             {"cash_transfer", nil, "Test-Cash", nil, "Test-Cash-2", nil},
             {"inbound_delivery", "Test-Depot", nil, nil, nil, fund},
             {"outbound_delivery", "Test-Depot", nil, nil, nil, fund},
             {"security_transfer", "Test-Depot", nil, "Test-Depot-2", nil, fund}
           ]
  end

  # User story (ADR-0053 §3 and A1 to A3, K10, #482; risk-tier: money,
  # idempotency):
  # As the operator importing a Portfolio Performance JSON export,
  # I want each row to move the cash its `amount` states, a trade priced as
  # Portfolio Performance prices it, and the row recognised by what it read
  # when it was first imported,
  # so that my balances and trade results match Portfolio Performance's, and
  # an export dropped again books nothing twice.
  #
  # Acceptance criteria:
  # - The content hash reads the `amount`, whatever the row books. A kind that
  #   settles no cash (a delivery, a security transfer) books and hashes none.
  # - Only a trade has a price: its gross value over its shares, which is the
  #   `amount` less fees and taxes on a purchase and plus them on a sale.
  # - A negative TAX unit is a refund booked beside the row: a credit books
  #   its `amount` less the refund, a debit its `amount` plus it, so the two
  #   together move the `amount`. The price reads the refund with its sign;
  #   the hash keeps the price read before the refund counted.
  # - A figure the ledger's six decimals round to 0, the residue a converter's
  #   binary floats leave, is no refund.
  # - An amount is read to its last digit, written as a number or as a text.
  test "a row books its amount, a trade at its gross price, and its hash reads the amount" do
    books!([
      {"PURCHASE", [amount: num("1502.5"), units: units(FEE: "2.5")],
       kind: "buy",
       gross_amount: "1502.5",
       hash_amount: "1502.5",
       quantity: "10",
       price: "150.0",
       hash_price: nil,
       fees: "2.5",
       taxes: "0"},
      {"SALE", [amount: num("1800.0"), units: units(FEE: "2.5", TAX: "12.0")],
       gross_amount: "1800.0",
       hash_amount: "1800.0",
       price: "181.45",
       hash_price: nil,
       fees: "2.5",
       taxes: "12.0"},
      # Without an amount a trade has no price; the apply skips it by name.
      {"PURCHASE", [amount: nil], gross_amount: nil, hash_amount: nil, price: nil},
      {"SALE", [amount: nil], gross_amount: nil, hash_amount: nil, price: nil},
      {"DIVIDEND", [amount: num("9.13"), units: units(TAX: "2.41")],
       gross_amount: "9.13", hash_amount: "9.13", price: nil, fees: "0", taxes: "2.41"},
      {"INTEREST", [units: units(TAX: "1.2", TAX: "0.3")],
       gross_amount: "100.00", price: nil, taxes: "1.5"},
      {"DEPOSIT", [], gross_amount: "100.00", hash_amount: "100.00", price: nil},
      {"REMOVAL", [], gross_amount: "100.00", hash_amount: "100.00", price: nil},
      {"FEE", [], gross_amount: "100.00", hash_amount: "100.00", price: nil},
      {"TAX", [], gross_amount: "100.00", hash_amount: "100.00", price: nil},
      {"TAX_REFUND", [], gross_amount: "100.00", hash_amount: "100.00", price: nil},
      {"CASH_TRANSFER", [], gross_amount: "100.00", hash_amount: "100.00", price: nil},
      {"INBOUND_DELIVERY", [], gross_amount: nil, hash_amount: nil, price: nil, quantity: "10"},
      {"OUTBOUND_DELIVERY", [], gross_amount: nil, hash_amount: nil, price: nil, quantity: "10"},
      {"SECURITY_TRANSFER", [], gross_amount: nil, hash_amount: nil, price: nil, quantity: "10"},
      # A refund inside a credit, inside a sale and inside a debit.
      {"DIVIDEND", [amount: num("181.49"), units: units(TAX: "27.00", TAX: "-0.01")],
       gross_amount: "181.48",
       hash_amount: "181.49",
       hash_price: nil,
       taxes: "27.00",
       refund: "0.01"},
      {"SALE", [amount: num("120.0"), units: units(FEE: "5.0", TAX: "-25.0")],
       gross_amount: "95.0",
       hash_amount: "120.0",
       price: "10.0",
       hash_price: "12.5",
       refund: "25.0"},
      {"PURCHASE", [amount: num("1001.5"), units: units(FEE: "2.5", TAX: "-1.0")],
       gross_amount: "1002.5",
       hash_amount: "1001.5",
       price: "100.0",
       hash_price: "99.9",
       refund: "1.0"},
      {"TAX", [amount: num("1.0"), units: units(TAX: "-1.0")],
       gross_amount: "2.0", refund: "1.0"},
      {"DIVIDEND", [units: units(TAX: "-1.50", TAX: "-0.25")],
       gross_amount: "98.25", refund: ["1.50", "0.25"]},
      # Residues that round to 0, and one that does not.
      {"PURCHASE", [units: units(TAX: "-2.2e-16", FEE: "-2.2e-16")], taxes: "0", refund: nil},
      {"INBOUND_DELIVERY", [units: units(TAX: "-0.0000004")], refund: nil},
      {"PURCHASE", [units: units(TAX: "-0.0000005")], refund: "0.0000005"},
      {"FEE", [amount: "0.0000004"], gross_amount: "0.0000004"},
      # Every digit of an amount.
      {"DEPOSIT", [amount: num("12345678901234.123456")], gross_amount: "12345678901234.123456"},
      {"DEPOSIT", [amount: "0.10"], gross_amount: "0.10"},
      {"DEPOSIT", [amount: 1500], gross_amount: "1500"}
    ])
  end

  # The refund reads as the row it was split off: its day, its accounts, its
  # security, and the row it came from.
  test "a refund split off a row carries the row's day, accounts and security" do
    entry = outcome(json([row("SALE", time: "15:30", units: units(TAX: "-25.0"))]))

    assert [%Entry{kind: "tax_refund", source_row: "1.tax_refund.1"} = refund] =
             entry.companion_entries

    same = ~w(date time currency_code security written_name pp_portfolio_name pp_account_name)a
    assert Map.take(refund, same) == Map.take(entry, same)
    assert {refund.quantity, refund.price} == {nil, nil}
    assert facts(refund, fees: "0", taxes: "0") == [fees: "0", taxes: "0"]
    assert refund.note == "Auto-split tax refund from entry 1"
  end

  # User story (E25 S4, F70):
  # As a local portfolio maintainer with a date typo in my export
  # ("0219-03-07" instead of 2019-03-07),
  # I want the row refused with the form its date takes,
  # so that one bad booking cannot poison every derived metric and I can fix
  # the source and re-import.
  #
  # Acceptance criteria:
  # - A date before 1900 or past the ledger's last is implausible.
  test "a date that cannot be read, or cannot be, is the row's error" do
    latest = Date.to_iso8601(BoundedDate.latest())

    refused!([
      {"DEPOSIT", [date: nil], "no date — row not imported",
       "kein Datum — Zeile nicht übernommen"},
      {"DEPOSIT", [date: "31.12.2024"],
       "unreadable date “31.12.2024”: use YYYY-MM-DD — row not imported",
       "Datum „31.12.2024“ nicht lesbar: JJJJ-MM-TT angeben — Zeile nicht übernommen"},
      {"DEPOSIT", [date: "0219-03-07"],
       "implausible date 0219-03-07 (before 1900) — fix the booking in the source and re-import",
       "Unplausibles Datum 0219-03-07 (vor 1900) — die Buchung in der Quelle korrigieren und " <>
         "erneut importieren"},
      {"DEPOSIT", [date: "1899-12-31"],
       "implausible date 1899-12-31 (before 1900) — fix the booking in the source and re-import",
       "Unplausibles Datum 1899-12-31 (vor 1900) — die Buchung in der Quelle korrigieren und " <>
         "erneut importieren"},
      {"DEPOSIT", [date: "3019-03-07"],
       "implausible date 3019-03-07 (after #{latest}) — fix the booking in the source and re-import",
       "Unplausibles Datum 3019-03-07 (nach #{latest}) — die Buchung in der Quelle korrigieren " <>
         "und erneut importieren"}
    ])

    books!([{"DEPOSIT", [date: "1900-01-01"], date: ~D[1900-01-01]}])
  end

  # User story (#1306; risk-tier: idempotency):
  # As the operator dropping a Portfolio Performance JSON export,
  # I want a time of day the parser cannot read named with the forms it reads,
  # so that two same-day rows whose times were both dropped never fold into
  # one booking, the second counted as already imported.
  #
  # Acceptance criteria:
  # - A blank time is no time, as an absent one is; a time that is not a text
  #   is unreadable too.
  test "a time that cannot be read is the row's error, and two times are two bookings" do
    refused!(
      for {time, shown} <- [
            {"9:15 AM", "9:15 AM"},
            {"2025-03-03T09:45", "2025-03-03T09:45"},
            {915, "915"}
          ] do
        {"REMOVAL", [time: time],
         "unreadable time “#{shown}”: use HH:MM or HH:MM:SS — row not imported",
         "Uhrzeit „#{shown}“ nicht lesbar: HH:MM oder HH:MM:SS angeben — Zeile nicht übernommen"}
      end
    )

    books!([
      {"REMOVAL", [time: "09:15"], time: ~T[09:15:00]},
      {"REMOVAL", [time: "09:45:30"], time: ~T[09:45:30]},
      {"REMOVAL", [time: "  "], time: nil},
      {"REMOVAL", [], time: nil}
    ])

    hashes =
      for time <- [nil, "09:15", "09:45:30"],
          do: json([row("REMOVAL", time: time)]) |> outcome() |> ImportHash.compute(42)

    assert Enum.uniq(hashes) == hashes
  end

  # User story (#948):
  # As an operator importing a Portfolio Performance JSON export whose
  # currency codes are not all ones Portfolixir knows,
  # I want each such row named in the preview and left out,
  # so that a stray code neither fails the whole file after I confirm nor
  # creates an account in a currency nobody can value.
  #
  # Acceptance criteria (board ux-design-2026-10-04/09-import-correction):
  # - The booking's currency and the security's are each named as such, the
  #   value quoted as the file wrote it, a code upper-cased.
  # - The value stands on one line, at most 40 characters of it, a cut marked:
  #   a character the operator cannot see, or that would break the line, is
  #   spelled out, a number keeps its digits (in scientific notation when its
  #   exponent alone would outrun the cap), a nested value reads as compact
  #   JSON.
  # - A lower-case code is accepted; an absent, blank or null one is none, and
  #   the apply books the row in its default.
  test "a currency the catalog does not list is the row's error, quoted as the file wrote it" do
    refused!(
      for {currency, shown} <- [
            {"EURO", "EURO"},
            {" xeu ", "XEU"},
            {42, "42"},
            {true, "true"},
            {"1.50", "1.50"},
            {num("1.50"), "1.50"},
            {num("1.5e100"), "1.5E+100"},
            {num("[1.50]"), "[1.50]"},
            {num(~s({"code": [1, "EUR"]})), ~s({"code":[1,"EUR"]})},
            {num(String.duplicate("9", 1000)), String.duplicate("9", 40) <> "…"},
            {String.duplicate("X", 40), String.duplicate("X", 40)},
            {String.duplicate("X", 45), String.duplicate("X", 40) <> "…"},
            {"EU\nR", "EU[U+000A]R"},
            {"EU\u200bR", "EU[U+200B]R"}
          ] do
        {"DEPOSIT", [currency: currency],
         "currency “#{shown}” is not supported — row not imported",
         "Währung „#{shown}“ wird nicht unterstützt — Zeile nicht übernommen"}
      end ++
        for {currency, shown} <- [{"XEU", "XEU"}, {7, "7"}] do
          {"PURCHASE", [security: %{name: "Example Fund", currency: currency}],
           "security currency “#{shown}” is not supported — row not imported",
           "Wertpapierwährung „#{shown}“ wird nicht unterstützt — Zeile nicht übernommen"}
        end
    )

    books!(
      for {written, read} <- [{"usd", "USD"}, {nil, nil}, {num("null"), nil}, {"  ", nil}] do
        {"PURCHASE", [currency: written, security: %{name: "Example Fund", currency: written}],
         currency_code: read, security: %{currency: read}}
      end
    )
  end

  # User story (#1044):
  # As an operator importing a JSON v1 file a converter wrote, or I edited by
  # hand,
  # I want every row that names no account or no depot the ledger could book
  # it on named in the preview and left out,
  # so that one incomplete row never fails the whole file after I confirm.
  #
  # Acceptance criteria:
  # - A name of spaces is none.
  # - A transfer without its other side, of cash or of shares, has no counter
  #   account.
  # - A row that leaves out only a name its kind does not book on previews.
  test "a row without the account or depot it books on is its error" do
    refused!(
      for {type, field, english, german} <- [
            {"PURCHASE", :account, "buy without an account", "Kauf ohne Konto"},
            {"SALE", :account, "sell without an account", "Verkauf ohne Konto"},
            {"DIVIDEND", :account, "dividend without an account", "Dividende ohne Konto"},
            {"INTEREST", :account, "interest without an account", "Zinsen ohne Konto"},
            {"DEPOSIT", :account, "deposit without an account", "Einlage ohne Konto"},
            {"REMOVAL", :account, "removal without an account", "Entnahme ohne Konto"},
            {"FEE", :account, "fee without an account", "Gebühren ohne Konto"},
            {"TAX", :account, "tax without an account", "Steuern ohne Konto"},
            {"TAX_REFUND", :account, "tax refund without an account",
             "Steuererstattung ohne Konto"},
            {"CASH_TRANSFER", :account, "transfer without an account", "Umbuchung ohne Konto"},
            {"CASH_TRANSFER", :otherAccount, "transfer without a counter account",
             "Umbuchung ohne Gegenkonto"},
            {"PURCHASE", :portfolio, "buy without a depot", "Kauf ohne Depot"},
            {"SALE", :portfolio, "sell without a depot", "Verkauf ohne Depot"},
            {"INBOUND_DELIVERY", :portfolio, "inbound delivery without a depot",
             "Einlieferung ohne Depot"},
            {"OUTBOUND_DELIVERY", :portfolio, "outbound delivery without a depot",
             "Auslieferung ohne Depot"},
            {"SECURITY_TRANSFER", :portfolio, "transfer without an account",
             "Umbuchung ohne Konto"},
            {"SECURITY_TRANSFER", :otherPortfolio, "transfer without a counter account",
             "Umbuchung ohne Gegenkonto"}
          ],
          name <- [nil, "  "] do
        {type, [{field, name}], "#{english} — row not imported",
         "#{german} — Zeile nicht übernommen"}
      end
    )

    books!([
      {"DIVIDEND", [portfolio: nil], kind: "dividend"},
      {"INTEREST", [portfolio: nil], kind: "interest"},
      {"DEPOSIT", [portfolio: nil], kind: "deposit"},
      {"REMOVAL", [portfolio: nil], kind: "removal"},
      {"FEE", [portfolio: nil], kind: "fee"},
      {"TAX", [portfolio: nil], kind: "tax"},
      {"TAX_REFUND", [portfolio: nil], kind: "tax_refund"},
      {"INBOUND_DELIVERY", [account: nil], kind: "inbound_delivery"},
      {"OUTBOUND_DELIVERY", [account: nil], kind: "outbound_delivery"}
    ])
  end

  # User story (#1305):
  # As the operator dropping a Portfolio Performance JSON export,
  # I want a row of a kind that books on a security, but names none, named as
  # that row's error,
  # so that the preview never looks clean while the confirm then refuses the
  # whole file on "Security can't be blank".
  #
  # Acceptance criteria:
  # - A row that has no account either is named for the account.
  # - An interest payment, a fee or a tax without a security previews.
  test "a row of a kind that books on a security, but names none, is its error" do
    refused!(
      for {type, changes, english, german} <- [
            {"DIVIDEND", [], "dividend without a security", "Dividende ohne Wertpapier"},
            {"PURCHASE", [], "purchase without a security", "Kauf ohne Wertpapier"},
            {"SALE", [], "sale without a security", "Verkauf ohne Wertpapier"},
            {"INBOUND_DELIVERY", [], "inbound delivery without a security",
             "Einlieferung ohne Wertpapier"},
            {"OUTBOUND_DELIVERY", [], "outbound delivery without a security",
             "Auslieferung ohne Wertpapier"},
            {"SECURITY_TRANSFER", [], "security transfer without a security",
             "Wertpapierumbuchung ohne Wertpapier"},
            {"PURCHASE", [account: nil], "buy without an account", "Kauf ohne Konto"}
          ] do
        {type, [{:security, nil} | changes], "#{english} — row not imported",
         "#{german} — Zeile nicht übernommen"}
      end
    )

    books!(
      for {type, kind} <- [{"INTEREST", "interest"}, {"FEE", "fee"}, {"TAX", "tax"}],
          do: {type, [security: nil], kind: kind, security: nil}
    )
  end

  # User story (a row's share count):
  # As the operator dropping a JSON v1 file a converter wrote,
  # I want a row that moves shares without a positive number of them named as
  # that row's error,
  # so that the confirm books the rest of the file instead of refusing all of
  # it on "quantity must be greater than 0".
  #
  # Acceptance criteria:
  # - None, 0, below 0, and what the twelve decimals the ledger keeps round to
  #   0, are each no quantity.
  # - A dividend, which moves no shares, previews without them.
  test "a row that moves shares without a number of them above 0 is its error" do
    refused!(
      for {type, english, german} <- [
            {"PURCHASE", "buy", "Kauf"},
            {"SALE", "sell", "Verkauf"},
            {"INBOUND_DELIVERY", "inbound delivery", "Einlieferung"},
            {"OUTBOUND_DELIVERY", "outbound delivery", "Auslieferung"},
            {"SECURITY_TRANSFER", "transfer", "Umbuchung"}
          ],
          shares <- [nil, "0", "-5", "0.0000000000004"] do
        {type, [shares: shares], "#{english} without a quantity above 0 — row not imported",
         "#{german} ohne Stückzahl über 0 — Zeile nicht übernommen"}
      end
    )

    books!([
      {"INBOUND_DELIVERY", [shares: "0.0000000000005"], quantity: "0.0000000000005"},
      {"DIVIDEND", [shares: nil], quantity: nil}
    ])
  end

  # User story (a row's price):
  # As the operator dropping a JSON v1 file a converter wrote,
  # I want a purchase whose `amount` is below its own fees and taxes named as
  # that row's error, with both figures,
  # so that the confirm books the rest of the file instead of refusing all of
  # it on "price must be greater than or equal to 0".
  #
  # Acceptance criteria:
  # - A tax refund inside the row counts against its fees and taxes.
  # - A purchase whose `amount` is its fee alone books at a price of 0.
  # - A view that hides amounts hides both figures.
  test "a purchase of less than its own fees and taxes is its error" do
    rows =
      for {amount, units, {paid, costs}, {bezahlt, kosten}} <- [
            {"5.00", [FEE: "9.90"], {"5.00", "9.90"}, {"5,00", "9,90"}},
            {"1005", [FEE: "1000", TAX: "7.5"], {"1,005.00", "1,007.50"},
             {"1.005,00", "1.007,50"}},
            {"5.00", [FEE: "9.90", TAX: "-4.00"], {"5.00", "5.90"}, {"5,00", "5,90"}}
          ] do
        {"PURCHASE", [amount: amount, units: units(units)],
         "purchase with an amount of #{paid}, less than its fees and taxes of #{costs}: the " <>
           "amount is the cash paid, fees and taxes included — row not imported",
         "Kauf mit einem Betrag von #{bezahlt}, weniger als seine Gebühren und Steuern von " <>
           "#{kosten}: Der Betrag ist das gezahlte Geld einschließlich Gebühren und Steuern — " <>
           "Zeile nicht übernommen"}
      end

    refused!(rows)

    file = json(for {type, changes, _english, _german} <- rows, do: row(type, changes))

    assert preview!(file).figures == %{
             1 => ["5.00", "9.90"],
             2 => ["1,005.00", "1,007.50"],
             3 => ["5.00", "5.90"]
           }

    books!([
      {"PURCHASE", [amount: "3.00", units: units(FEE: "3.00")], price: "0.00", fees: "3.00"}
    ])
  end

  # User story (#1307):
  # As the operator dropping a Portfolio Performance JSON export,
  # I want a cash row with a negative `amount` named at the preview with its
  # real reason,
  # so that I learn to give the magnitude, instead of a silent preview and an
  # apply that skips the row as having no amount.
  #
  # Acceptance criteria:
  # - Every kind that moves cash says it in its own word.
  # - It is named for its sign, never as a credit that nets to nothing, so
  #   the preview keeps no booking to match it with; so is a row that also
  #   holds a fee refund, or a tax refund it cannot carry (ADR-0053's note of
  #   2026-11-01).
  # - A kind that moves no cash ignores its amount, a negative one too.
  test "a negative amount is the row's error" do
    rows =
      for {type, units, english, german} <- [
            {"PURCHASE", [], "purchase", "Kauf"},
            {"SALE", [], "sale", "Verkauf"},
            {"DIVIDEND", [], "dividend", "Dividende"},
            {"INTEREST", [], "interest", "Zinsen"},
            {"DEPOSIT", [], "deposit", "Einlage"},
            {"REMOVAL", [], "removal", "Entnahme"},
            {"FEE", [], "fee", "Gebühren"},
            {"TAX", [], "tax", "Steuern"},
            {"TAX_REFUND", [], "tax refund", "Steuererstattung"},
            {"CASH_TRANSFER", [], "transfer", "Umbuchung"},
            {"SALE", [FEE: "-2.00"], "sale", "Verkauf"},
            {"CASH_TRANSFER", [TAX: "-5.00"], "transfer", "Umbuchung"}
          ] do
        {type, [amount: num("-1234.5"), units: units(units)],
         "#{english} with a negative amount (-1,234.50): give the magnitude; the kind carries " <>
           "the sign — row not imported",
         "#{german} mit negativem Betrag (-1.234,50): den Betrag ohne Vorzeichen angeben, die " <>
           "Art trägt es — Zeile nicht übernommen"}
      end

    refused!(rows)

    file = json(for {type, changes, _english, _german} <- rows, do: row(type, changes))
    assert preview!(file).refused_credits == []

    books!(
      for type <- ["INBOUND_DELIVERY", "OUTBOUND_DELIVERY", "SECURITY_TRANSFER"],
          do: {type, [amount: num("-999.60")], gross_amount: nil, quantity: "10"}
    )
  end

  # User story (ADR-0053 A5, K14, #1118; risk-tier: money):
  # As the operator dropping a JSON export whose sale's own booking would
  # credit nothing or less, because the tax refund split off it is larger than
  # the cash it moved, or because the cash itself is nothing,
  # I want that row named in the preview with what to do instead, in the
  # page's notation,
  # so that the sale is never silently skipped at apply.
  #
  # Acceptance criteria (board ux-design-2026-10-07/01-import-preview ③):
  # - A sale is called a sale, every other credit a booking, its `amount` the
  #   Gesamtpreis, as the board names the cash.
  # - A cash the ledger's six decimals round to 0 is nothing.
  test "a credit that would book nothing or less is the row's error" do
    refused!([
      {"SALE", [amount: num("20.1"), units: units(FEE: "5.9", TAX: "-25.0")],
       "sell with Gesamtpreis 20.10 and a tax refund of 25.00: -4.90 would remain for the sale — " <>
         "row not imported. Book the sale by hand, and the refund as a tax refund of its own.",
       "Verkauf mit Gesamtpreis 20,10 und Steuererstattung 25,00: Dem Verkauf blieben -4,90 — " <>
         "Zeile nicht übernommen. Den Verkauf von Hand buchen, die Erstattung als eigene " <>
         "Steuererstattung."},
      {"SALE", [amount: num("25.0"), units: units(TAX: "-25.0")],
       "sell with Gesamtpreis 25.00 and a tax refund of 25.00: 0.00 would remain for the sale — " <>
         "row not imported. Book the sale by hand, and the refund as a tax refund of its own.",
       "Verkauf mit Gesamtpreis 25,00 und Steuererstattung 25,00: Dem Verkauf blieben 0,00 — " <>
         "Zeile nicht übernommen. Den Verkauf von Hand buchen, die Erstattung als eigene " <>
         "Steuererstattung."},
      {"INTEREST", [amount: num("1.5"), units: units(TAX: "-2")],
       "booking with Gesamtpreis 1.50 and a tax refund of 2.00: -0.50 would remain for the " <>
         "booking — row not imported. Enter the booking by hand, and the refund as a tax refund " <>
         "of its own.",
       "Buchung mit Gesamtpreis 1,50 und Steuererstattung 2,00: Der Buchung blieben -0,50 — " <>
         "Zeile nicht übernommen. Die Buchung von Hand erfassen, die Erstattung als eigene " <>
         "Steuererstattung."},
      {"DIVIDEND", [amount: num("0.00")],
       "booking with Gesamtpreis 0.00: nothing would remain for the booking — row not imported. " <>
         "Enter the booking by hand.",
       "Buchung mit Gesamtpreis 0,00: Der Buchung bliebe nichts — Zeile nicht übernommen. Die " <>
         "Buchung von Hand erfassen."},
      {"INTEREST", [amount: "0.0000004"],
       "booking with Gesamtpreis 0.00: nothing would remain for the booking — row not imported. " <>
         "Enter the booking by hand.",
       "Buchung mit Gesamtpreis 0,00: Der Buchung bliebe nichts — Zeile nicht übernommen. Die " <>
         "Buchung von Hand erfassen."}
    ])
  end

  # User story (#1188; ADR-0053 A8, K16, K17 and K25):
  # As the operator dropping a Portfolio Performance JSON export whose
  # delivery or transfer carries a tax refund,
  # I want that row named in the preview with its remedy,
  # so that one row the ledger cannot carry never rolls back the whole file,
  # or books a refund on an account Portfolio Performance never moved.
  #
  # Acceptance criteria (board ux-design-2026-10-09/07-imports ③):
  # - Each kind says it in its own words, the refund in the reader's notation.
  # - The preview keeps the row's would-be entry, its split-off refund
  #   included, so its content hash does not move.
  test "a refund the row's own booking cannot carry is its error" do
    refund = [units: units(TAX: "-12.40")]
    transfer = [amount: num("100.00"), units: units(TAX: "-5.00")]

    refused!([
      {"INBOUND_DELIVERY", refund,
       "inbound delivery with a tax refund of 12.40: an inbound delivery moves no cash, so the " <>
         "refund would have no account — row not imported. Book the inbound delivery by hand " <>
         "without it; if money did move, book that as a tax refund of its own.",
       "Einlieferung mit Steuererstattung 12,40: Eine Einlieferung bewegt kein Geld, die " <>
         "Erstattung hätte kein Konto — Zeile nicht übernommen. Die Einlieferung ohne sie von " <>
         "Hand buchen; ist Geld geflossen, das als eigene Steuererstattung."},
      {"OUTBOUND_DELIVERY", refund,
       "outbound delivery with a tax refund of 12.40: an outbound delivery moves no cash, so the " <>
         "refund would have no account — row not imported. Book the outbound delivery by hand " <>
         "without it; if money did move, book that as a tax refund of its own.",
       "Auslieferung mit Steuererstattung 12,40: Eine Auslieferung bewegt kein Geld, die " <>
         "Erstattung hätte kein Konto — Zeile nicht übernommen. Die Auslieferung ohne sie von " <>
         "Hand buchen; ist Geld geflossen, das als eigene Steuererstattung."},
      {"SECURITY_TRANSFER", refund,
       "security transfer with a tax refund of 12.40: a security transfer moves no cash, so the " <>
         "refund would have no account — row not imported. Book the security transfer by hand " <>
         "without it; if money did move, book that as a tax refund of its own.",
       "Wertpapierumbuchung mit Steuererstattung 12,40: Eine Wertpapierumbuchung bewegt kein " <>
         "Geld, die Erstattung hätte kein Konto — Zeile nicht übernommen. Die " <>
         "Wertpapierumbuchung ohne sie von Hand buchen; ist Geld geflossen, das als eigene " <>
         "Steuererstattung."},
      {"CASH_TRANSFER", transfer,
       "transfer with a tax refund of 5.00: a transfer moves cash between two accounts, and a " <>
         "refund split off it would land on one side only — row not imported. Book the transfer " <>
         "by hand without it; if money did move, book that as a tax refund of its own.",
       "Umbuchung mit Steuererstattung 5,00: Eine Umbuchung bewegt Geld zwischen zwei Konten, " <>
         "eine abgespaltene Erstattung landete nur auf einer Seite — Zeile nicht übernommen. Die " <>
         "Umbuchung ohne sie von Hand buchen; ist Geld geflossen, das als eigene Steuererstattung."}
    ])

    would_book!([
      {"INBOUND_DELIVERY", refund, kind: "inbound_delivery", gross_amount: nil, refund: "12.40"},
      {"CASH_TRANSFER", transfer, kind: "cash_transfer", gross_amount: "105.00", refund: "5.00"}
    ])
  end

  # User story (#1177, #1188; ADR-0053 A9, K18 and K25):
  # As the operator dropping a Portfolio Performance JSON export whose booking
  # carries a negative fee unit,
  # I want that row named in the preview, and its remedy to name what to enter
  # in the booking drawer,
  # so that a fee refund is never stored as a fee, I never try to book a
  # negative fee, which the ledger refuses, and the booking I enter moves the
  # cash Portfolio Performance shows.
  #
  # Acceptance criteria (board ux-design-2026-10-09/07-imports ③):
  # - Fees that net to zero or above are entered as they net.
  # - Below zero, a trade is entered without a fee at the price that books the
  #   Gesamtpreis, one across currencies with the settlement amount, any other
  #   booking at its cash; a row that moves no cash just without a fee.
  # - A row without a currency books in EUR, and is compared there.
  # - It is named before a refund the row cannot carry, before a credit that
  #   nets to nothing, and before a purchase of less than its own fees (the
  #   note of 2026-12-22): only this message can say that the row is already
  #   imported.
  # - The preview keeps the would-be entry with the fees its hash reads, the
  #   magnitudes summed.
  test "a negative fee is the row's error, naming what to enter instead" do
    usd = %{name: "Synthetic Corp", currency: "USD"}
    over = units(FEE: "1.00", FEE: "-2.00")

    # {type, changes, the fee refunded, what to enter, the same in German}
    refused!(
      for {type, changes, fee, english, german} <- [
            # The fees less the refund, where they net to zero or above.
            {"PURCHASE", [units: units(FEE: "5", FEE: "-2")], "2.00",
             "Enter the booking by hand, with its fees less the refund (3.00).",
             "Die Buchung von Hand erfassen, mit den Gebühren abzüglich der Erstattung (3,00)."},
            {"SALE", [units: units(FEE: "4.90", FEE: "-1.90")], "1.90",
             "Book the sale by hand, with its fees less the refund (3.00).",
             "Den Verkauf von Hand buchen, mit den Gebühren abzüglich der Erstattung (3,00)."},
            {"SALE", [units: units(FEE: "2", FEE: "-2")], "2.00",
             "Book the sale by hand, with its fees less the refund (0.00).",
             "Den Verkauf von Hand buchen, mit den Gebühren abzüglich der Erstattung (0,00)."},
            # Below zero: the price, the settlement amount or the cash.
            {"PURCHASE", [amount: num("1235117.25"), shares: num("1000.5"), units: over], "2.00",
             "Enter the booking by hand without a fee, at the price 1,234.50 " <>
               "(Gesamtpreis 1,235,117.25 ÷ 1,000.5).",
             "Die Buchung von Hand ohne Gebühr erfassen, zum Kurs 1.234,50 " <>
               "(Gesamtpreis 1.235.117,25 ÷ 1.000,5)."},
            {"SALE", [amount: num("20.10"), shares: num("100"), units: over], "2.00",
             "Book the sale by hand without a fee, at the price 0.201 (Gesamtpreis 20.10 ÷ 100).",
             "Den Verkauf von Hand ohne Gebühr buchen, zum Kurs 0,201 (Gesamtpreis 20,10 ÷ 100)."},
            {"PURCHASE", [amount: num("50.00"), security: usd, units: over], "2.00",
             "Enter the booking by hand without a fee, with the settlement amount 50.00 " <>
               "(the Gesamtpreis Portfolio Performance shows).",
             "Die Buchung von Hand ohne Gebühr erfassen, mit dem Abrechnungsbetrag 50,00 " <>
               "(der Gesamtpreis, den Portfolio Performance zeigt)."},
            {"SALE", [amount: num("20.10"), security: usd, units: over], "2.00",
             "Book the sale by hand without a fee, with the settlement amount 20.10 " <>
               "(the Gesamtpreis Portfolio Performance shows).",
             "Den Verkauf von Hand ohne Gebühr buchen, mit dem Abrechnungsbetrag 20,10 " <>
               "(der Gesamtpreis, den Portfolio Performance zeigt)."},
            {"DIVIDEND", [amount: num("20.10"), units: over], "2.00",
             "Enter the booking by hand at the cash Portfolio Performance shows, " <>
               "Gesamtpreis 20.10, without a fee.",
             "Die Buchung von Hand mit dem Geld erfassen, das Portfolio Performance zeigt, " <>
               "Gesamtpreis 20,10, ohne Gebühr."},
            {"OUTBOUND_DELIVERY", [units: over], "2.00",
             "Enter the booking by hand without a fee.",
             "Die Buchung ohne Gebühr von Hand erfassen."},
            # Without a currency the booking is in EUR.
            {"PURCHASE", [currency: nil, amount: num("50.00"), units: over], "2.00",
             "Enter the booking by hand without a fee, at the price 5.00 (Gesamtpreis 50.00 ÷ 10).",
             "Die Buchung von Hand ohne Gebühr erfassen, zum Kurs 5,00 (Gesamtpreis 50,00 ÷ 10)."},
            {"PURCHASE", [currency: " ", amount: num("50.00"), units: over], "2.00",
             "Enter the booking by hand without a fee, at the price 5.00 (Gesamtpreis 50.00 ÷ 10).",
             "Die Buchung von Hand ohne Gebühr erfassen, zum Kurs 5,00 (Gesamtpreis 50,00 ÷ 10)."},
            {"SALE", [currency: nil, amount: num("20.10"), security: usd, units: over], "2.00",
             "Book the sale by hand without a fee, with the settlement amount 20.10 " <>
               "(the Gesamtpreis Portfolio Performance shows).",
             "Den Verkauf von Hand ohne Gebühr buchen, mit dem Abrechnungsbetrag 20,10 " <>
               "(der Gesamtpreis, den Portfolio Performance zeigt)."},
            # The fee is named before the refund.
            {"INBOUND_DELIVERY", [units: units(FEE: "-1.90", TAX: "-0.40")], "1.90",
             "Enter the booking by hand without a fee.",
             "Die Buchung ohne Gebühr von Hand erfassen."},
            {"SALE", [amount: num("20.1"), units: units(FEE: "4.90", FEE: "-1.90", TAX: "-25.0")],
             "1.90", "Book the sale by hand, with its fees less the refund (3.00).",
             "Den Verkauf von Hand buchen, mit den Gebühren abzüglich der Erstattung (3,00)."},
            # And before the purchase's price below 0.
            {"PURCHASE", [amount: num("5.00"), units: units(FEE: "9.90", FEE: "-2.00")], "2.00",
             "Enter the booking by hand, with its fees less the refund (7.90).",
             "Die Buchung von Hand erfassen, mit den Gebühren abzüglich der Erstattung (7,90)."}
          ] do
        {called, genannt} =
          if type == "SALE", do: {"sell", "Verkauf"}, else: {"booking", "Buchung"}

        {type, changes,
         "#{called} with a negative fee (-#{fee}): the import does not book a fee refund yet — " <>
           "row not imported. #{english}",
         "#{genannt} mit einer negativen Gebühr (-#{String.replace(fee, ".", ",")}): Eine " <>
           "Gebührenerstattung bucht der Import noch nicht — Zeile nicht übernommen. #{german}"}
      end
    )

    would_book!([
      {"PURCHASE", [amount: num("1003.00"), units: units(FEE: "5.00", FEE: "-2.00")],
       kind: "buy", gross_amount: "1003.00", price: "99.60", fees: "7.00"}
    ])
  end

  # User story (ADR-0012; the handbook's "Letter-spaced names from Portfolio
  # Performance"):
  # As the operator importing securities whose names hold initials, a "+" or
  # an "&" set between spaces,
  # I want each name kept as my export writes it,
  # so that the security reads as I know it and its legal form still tells
  # its asset class.
  #
  # Acceptance criteria:
  # - A name with a word longer than one character keeps every space, however
  #   many of its other words are one character long.
  # - A name with a space between every character is joined; one of fewer than
  #   four characters is not. A security without a name has none.
  # - The row and the refund split off it are identified by the hashes of the
  #   name as the file writes it too, behind their own, which stays the first.
  test "a name spaced letter by letter is joined, and any other kept as written" do
    refund = [units: units(TAX: "-20.00")]

    for {written, read} <- [
          {"V + S AG", "V + S AG"},
          {"B & L Brandt & Lund AB", "B & L Brandt & Lund AB"},
          {"B & L Brandt Lund AB", "B & L Brandt Lund AB"},
          {"V e n t i s c a S . A . A c c i o n e s", "VentiscaS.A.Acciones"},
          {"N O V A", "NOVA"},
          {"A G X", "A G X"},
          {"Arbolia Inc.", "Arbolia Inc."}
        ] do
      # Without an ISIN, so that the hash reads the name.
      security = %{name: written, currency: "EUR"}
      sale = outcome(json([row("SALE", [security: security] ++ refund)]))
      assert [%Entry{} = split] = sale.companion_entries
      assert {sale.security.name, split.security.name} == {read, read}

      as_written = &put_in(&1.security.name, written)
      hash = &ImportHash.compute(&1, 42)
      [own | _] = hashes = ImportHash.identifying(sale, 42)
      assert own == hash.(sale)
      assert hash.(as_written.(sale)) in hashes

      companion = &ImportHash.companion(hash.(&1), 1, &2, 42)
      [own | _] = hashes = ImportHash.identifying_companion(sale, 1, split, 42)
      assert own == companion.(sale, split)
      assert companion.(as_written.(sale), as_written.(split)) in hashes
    end

    unnamed = %{isin: "USEXMPL10014", currency: "EUR"}
    assert outcome(json([row("SALE", security: unnamed)])).security.name == nil
  end

  # User story (security review 2026-10-12, H57):
  # As the operator importing a JSON export whose security carries a ticker
  # the catalog refuses,
  # I want the ticker left out with one warning that names the security and
  # the remedy, and every booking of the file previewed,
  # so that one unusable ticker never refuses the whole file.
  #
  # Acceptance criteria:
  # - The warning stands on the security's first row only.
  # - A ticker the catalog accepts is kept, without a warning.
  test "a ticker the catalog refuses is left out with one warning, and its rows preview" do
    file = fn ticker ->
      security = %{name: "Sorrel Bay Foods AG", currency: "EUR", ticker: ticker}
      buy = &row("PURCHASE", date: &1, security: security)
      json([row("DEPOSIT"), buy.("2026-04-01"), buy.("2026-05-02")])
    end

    english =
      "Sorrel Bay Foods AG: the ticker in the file is not a valid ticker symbol and is not " <>
        "adopted; the security is created without a ticker. Record the ticker on the security " <>
        "afterwards."

    german =
      "Sorrel Bay Foods AG: Der Ticker aus der Datei ist kein gültiges Ticker-Symbol und wird " <>
        "nicht übernommen; das Wertpapier wird ohne Ticker angelegt. Den Ticker danach am " <>
        "Wertpapier erfassen."

    for ticker <- ["VWCE DE", "A/B", "A?B", "A#B", "A%B", ".", "..", String.duplicate("A", 65)],
        {locale, message} <- [{"en", english}, {"de", german}] do
      preview = preview!(file.(ticker), locale)
      assert {ticker, preview.errors} == {ticker, [%{row: 2, message: message}]}
      assert [%Entry{security: _}, %Entry{} = first, %Entry{} = second] = preview.entries
      assert {ticker, first.security.ticker, second.security.ticker} == {ticker, nil, nil}
    end

    assert %Preview{errors: [], entries: [_deposit, buy, _second]} = preview!(file.("VWCE.DE"))
    assert buy.security.ticker == "VWCE.DE"

    # The form that takes the ticker afterwards refuses one in German too.
    assert Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
             Gettext.dgettext(PortfolixirWeb.Gettext, "errors", "is not a ticker symbol")
           end) == "ist kein Ticker-Symbol"
  end

  # User story (E25 S4, G24):
  # As an operator importing a file whose text the ledger cannot store,
  # I want the preview to name the row and the field,
  # so that I fix the source instead of meeting a failed apply. Every rule of
  # a text is a row of the CSV parser's table; both ask the same check.
  test "a text the ledger cannot store is the row's error" do
    long = %{name: String.duplicate("a", 256), currency: "EUR"}

    refused!([
      {"PURCHASE", [security: long], "security name is longer than 255 characters",
       "Wertpapiername ist länger als 255 Zeichen"},
      {"DEPOSIT", [account: "Giro\u0000"], "account contains a control character",
       "Konto enthält ein Steuerzeichen"},
      {"DEPOSIT", [portfolio: "Depot\u0000A"], "portfolio contains a control character",
       "Depot enthält ein Steuerzeichen"},
      {"DEPOSIT", [note: "broken\u0000note"], "note contains a control character",
       "Notiz enthält ein Steuerzeichen"}
    ])

    books!([{"DEPOSIT", [note: " Saldokorrektur "], note: "Saldokorrektur"}])
  end

  # User story:
  # As an operator who dropped a file of another export version, a file that
  # is no JSON, or one with a booking type this version does not know,
  # I want the version or the type named,
  # so that I know what to export instead.
  test "another version or no JSON is refused, and a type it does not know is a row's error" do
    assert JsonParser.parse(~s({"version": 99, "transactions": []})) ==
             {:error, {:unsupported_version, 99}}

    assert {:error, {:invalid_json, _where}} = JsonParser.parse("{not-json")

    refused!([
      {"MYSTERY_KIND", [], ~s(unknown PP transaction type "MYSTERY_KIND"),
       ~s(Unbekannter PP-Transaktionstyp "MYSTERY_KIND")}
    ])
  end

  # --- helpers ---------------------------------------------------------------

  # A row of `type`: the complete one with `changes`; `nil` takes a field out.
  defp row(type, changes \\ []) do
    @complete
    |> Map.merge(Map.new(changes))
    |> Map.put(:type, type)
    |> Map.reject(fn {_field, value} -> is_nil(value) end)
  end

  defp units(units), do: for({type, amount} <- units, do: %{type: type, amount: num(amount)})

  # Rows `{type, changes, message, German message}`, each beside a deposit.
  defp refused!(rows) do
    rows
    |> Enum.map(fn {type, changes, english, german} -> {row(type, changes), english, german} end)
    |> refused!(deposit("Giro", "250.00", "2026-03-06"), &json/1)
  end

  # Rows that book, `{type, changes, fields of the entry}`.
  defp books!(rows) do
    rows
    |> Enum.map(fn {type, changes, fields} -> {row(type, changes), fields} end)
    |> books!(&json/1)
  end

  # The entries refused rows would have been, which the preview keeps so that
  # a row imported before is still recognised: `{type, changes, fields}`.
  defp would_book!(rows) do
    for {type, changes, fields} <- rows do
      %Preview{entries: [], refused_credits: [refused]} = preview!(json([row(type, changes)]))
      assert {refused.row, facts(refused.entry, fields)} == {1, fields}
    end
  end

  # Where an entry books: {kind, depot, account, counter depot, counter
  # account, the security's identifiers}.
  defp places(%Entry{security: security} = entry) do
    {entry.kind, entry.pp_portfolio_name, entry.pp_account_name, entry.pp_counter_portfolio_name,
     entry.pp_counter_account_name, security && Map.take(security, [:isin, :wkn, :ticker])}
  end
end
