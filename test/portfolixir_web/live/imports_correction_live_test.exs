defmodule PortfolixirWeb.ImportsCorrectionLiveTest do
  # The import page's section "Already imported, with a different amount"
  # (ADR-0053 §6, A6 and A10 to A12; risk tier, money): the bookings that an
  # import stored under an older reading of their rows, with a dialog and a
  # confirm of their own beside "Confirm import". Which bookings a file
  # corrects and what the confirm writes is pinned in
  # `Portfolixir.Imports.CashCorrectionTest`. async: false, since a case puts
  # a trigger on the bookings' table and the gate that holds a dry run
  # belongs to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog, only: [capture_log: 1]
  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.PPExport,
    only: [
      apply!: 2,
      csv: 1,
      deposit: 3,
      deposit: 4,
      fixture!: 1,
      isin: 2,
      json: 1,
      num: 1,
      old_reading: 1,
      parse!: 1,
      parse!: 2,
      preview!: 1,
      purchase: 5
    ]

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]
  import Portfolixir.WorldFixtures, only: [portfolio!: 1, put_rate!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.ImportsPage,
    only: [
      choose_file: 3,
      confirm: 1,
      hold_refine!: 0,
      release_refine!: 0,
      upload: 3
    ]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, open: 2, settle: 1, text: 2, text: 3, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  @section "#import-correction"
  @finding "[data-role='import-correction-finding']"
  @lines "#import-correction-table tbody tr"
  @phone_rows "#import-correction-phone-rows li"
  @total ".import-correction__total"
  @open "#import-correction-open"
  @dialog "#import-correction-dialog"
  @subject "#import-correction-subject"
  @consequence "[data-role='import-correction-consequence']"
  @result "#import-correction-result [role='status']"
  @refusal "#import-correction-result [role='alert']"
  @pending "[data-role='import-correction-pending']"
  @recalculated "Balances, valuation, return and income are recalculated."

  setup do
    %{portfolio: portfolio!("Correction target")}
  end

  # --- the files ---------------------------------------------------------------

  # Four rows whose Gesamtpreis differs from their Betrag, on two accounts.
  defp export do
    csv([
      "2024-01-02;Einlage;;;;10.000,00;;;10.000,00;Girokonto;;;",
      "2024-01-15;Kauf;Nordwind Industrie AG;10;150,00;1.500,00;2,50;;1.502,50;Depot;Girokonto;;",
      "2024-03-16;Dividende;Nordwind Industrie AG;10;;11,54;;2,41;9,13;Girokonto;;;",
      "2024-04-28;Verkauf;Nordwind Industrie AG;10;181,45;1.814,50;2,50;12,00;1.800,00;Depot;Girokonto;;",
      "2024-06-30;Zinsen;;;;5,75;;1,20;4,55;Tagesgeld;;;"
    ])
  end

  # A sale whose refund of 25.00 rides it as a negative Steuern.
  defp refund_export do
    csv([
      "2024-03-01;Einlage;;;;1.100,00;;;;Test-Cash;;;",
      "2024-03-04;Kauf;Arbolia Inc.;10;10,00;100,00;;;;Test-Depot;Test-Cash;;",
      "2024-06-14;Verkauf;Arbolia Inc.;10;10,00;120,00;5,00;-25,00;;Test-Depot;Test-Cash;;"
    ])
  end

  @arbolia %{"name" => "Arbolia Inc.", "currency" => "EUR"}

  defp trade(type, date, time, {shares, amount}, units) do
    security = Map.put(@arbolia, "isin", isin("XC", 1))

    purchase({"Test-Depot", "Test-Cash"}, security, {shares, amount}, date, %{
      "type" => type,
      "time" => time,
      "units" => units(units)
    })
  end

  defp units(units),
    do: for({type, amount} <- units, do: %{"type" => type, "amount" => num(amount)})

  @refunded [{"FEE", "5.00"}, {"TAX", "-25.00"}]

  # A purchase of 30 shares and a sale of 10 per {date, time}. The older
  # reading books each at 120.00 with its refund of 25.00 beside it, today's
  # at 95.00.
  defp sales(sales) do
    json([
      deposit("Test-Cash", "1100.00", "2026-03-02"),
      trade("PURCHASE", "2026-03-03", "10:00", {"30", "300.00"}, [])
      | for({date, time} <- sales, do: trade("SALE", date, time, {"10", "120.00"}, @refunded))
    ])
  end

  @june {"2026-06-15", "15:30"}
  @august {"2026-08-17", "15:30"}

  # The same sale, written a minute later: its content hash is another.
  defp drifted({date, "15:30"}), do: {date, "15:31"}

  # --- the world and the page ----------------------------------------------------

  # `body` as an importer before ADR-0053 and its amendment booked it.
  defp import_earlier!(body, portfolio),
    do: body |> preview!() |> with_refused() |> old_reading() |> apply!(portfolio)

  # `preview` with the rows it refuses among its entries, as an importer that
  # did not refuse them yet read the file.
  defp with_refused(%Preview{entries: entries, refused_credits: refused} = preview) do
    all = Enum.sort_by(entries ++ Enum.map(refused, & &1.entry), & &1.source_row)
    %{preview | entries: all, refused_credits: [], errors: []}
  end

  defp drop!(conn, name, body) do
    view = open(conn, "/imports")
    upload(view, name, body)
    view
  end

  defp open_dialog(view), do: view |> element(@open) |> render_click()

  defp correct(view) do
    view |> element("#import-correction-confirm") |> render_click()
    settle(view)
  end

  # A sentence as it reads, its inline elements joined.
  defp said(view, selector), do: text(view, selector, sep: "")

  # The dialog's subject box; a name stands in an element of its own before
  # its comma.
  defp subject(view), do: view |> text(@subject) |> String.replace(" ,", ",")

  defp balance(name) do
    [%{id: id}] = Enum.filter(Portfolios.list_cash_accounts(), &(&1.name == name))
    digits(Ledger.cash_balances()[id])
  end

  defp booked(portfolio, type) do
    for %{type: ^type} = row <- Ledger.list_transactions_for_portfolio(portfolio.id), do: row
  end

  defp on(bookings, date),
    do: bookings |> Enum.filter(&(&1.date == date)) |> Enum.sort_by(& &1.id)

  defp edit!(booking, amount, actor \\ Actor.owner_ui()) do
    {:ok, edited} = Ledger.update_transaction(actor, booking, %{gross_amount: amount})
    edited
  end

  # The signs whose colours the matched elements carry.
  defp signs(view, selector) do
    for class <- view |> document() |> Floki.attribute(selector, "class"),
        [_class, sign] = Regex.run(~r/is-(negative|positive)/, class),
        do: sign
  end

  # A line's row, its cash as booked and as corrected, and the difference.
  defp figures(view, line), do: texts(view, "#{@lines}:nth-child(#{line}) td.num")

  defp state(view, line),
    do: said(view, "#{@lines}:nth-child(#{line}) .import-correction__state")

  defp corrections, do: Journal.list_entries(resource_type: "transaction", operation: :update)

  describe "the section" do
    # User story (ADR-0053 §6, A6; board ux-design-2026-10-04/09 A; board
    # ux-design-2026-10-07/03):
    # As the operator re-dropping a Portfolio Performance export imported
    # before its cash was read as Portfolio Performance writes it,
    # I want the preview to list, in a section of its own, each booking whose
    # stored cash differs from the file, with what is booked, what the
    # correction writes and the difference, in my language,
    # so that I see what is off before I decide anything.
    #
    # Acceptance criteria:
    # - The section stands before the apply form, not in it: one attention
    #   note with a sentence true for a CSV and a JSON file, the table in the
    #   sign colours, the same rows for a phone, the total per account and the
    #   button.
    # - One booking reads in the singular.
    test "lists each booking with its stored cash, the file's cash and the difference", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(export(), portfolio)

      sections = [
        {conn,
         [
           {"#import-correction-table thead", "Row Date Booking Booked Corrected Difference"},
           {"#{@lines}:nth-child(1)",
            "3 2024-01-15 Buy · Nordwind Industrie AG · Girokonto -1,500.00 -1,502.50 -2.50"},
           {"#{@lines}:nth-child(2)",
            "4 2024-03-16 Dividend · Nordwind Industrie AG · Girokonto +11.54 +9.13 -2.41"},
           {"#{@lines}:nth-child(3)",
            "5 2024-04-28 Sell · Nordwind Industrie AG · Girokonto +1,814.50 +1,800.00 -14.50"},
           {"#{@lines}:nth-child(4)", "6 2024-06-30 Interest · Tagesgeld +5.75 +4.55 -1.20"},
           {"#{@phone_rows}:nth-child(1)",
            "Nordwind Industrie AG Row 3 · 2024-01-15 · Buy · Girokonto -2.50 -1,500.00 → -1,502.50"},
           {"#{@phone_rows}:nth-child(4)",
            "Tagesgeld Row 6 · 2024-06-30 · Interest -1.20 +5.75 → +4.55"}
         ],
         [
           {"#import-correction-head", "Already imported, with a different amount"},
           {@finding,
            "4 bookings already imported differ from this file: they were booked as an earlier " <>
              "version of the import read their rows — a CSV row's gross value, or a cash " <>
              "amount that also held the tax refund booked beside it. The Portfolio " <>
              "Performance file states what the account moved; the difference is the row's " <>
              "fees and taxes, or that refund."},
           {@total, "Together -20.61 EUR: Girokonto -19.41 EUR, Tagesgeld -1.20 EUR."},
           {@open, "Correct 4 bookings…"},
           {"#{@section} .summary-basis", "a step of its own, apart from “Confirm import”"}
         ]},
        {german(conn),
         [
           {"#import-correction-table thead", "Zeile Datum Buchung Gebucht Korrigiert Differenz"},
           {"#{@lines}:nth-child(1)",
            "3 15.01.2024 Kauf · Nordwind Industrie AG · Girokonto -1.500,00 -1.502,50 -2,50"},
           {"#{@phone_rows}:nth-child(4)",
            "Tagesgeld Zeile 6 · 30.06.2024 · Zinsen -1,20 +5,75 → +4,55"}
         ],
         [
           {"#import-correction-head", "Bereits importiert, mit anderem Betrag"},
           {@finding,
            "4 bereits importierte Buchungen weichen von dieser Datei ab: Gebucht ist, wie " <>
              "eine frühere Version des Imports ihre Zeilen las — der Bruttowert einer " <>
              "CSV-Zeile oder ein Geldbetrag, der auch die daneben gebuchte Steuererstattung " <>
              "enthielt. Was das Konto bewegt, nennt die Portfolio-Performance-Datei; die " <>
              "Differenz sind die Gebühren und Steuern der Zeile oder diese Erstattung."},
           {@total, "Zusammen -20,61 EUR: Girokonto -19,41 EUR, Tagesgeld -1,20 EUR."},
           {@open, "4 Buchungen korrigieren…"},
           {"#{@section} .summary-basis",
            "ein eigener Schritt, unabhängig von „Import bestätigen“"}
         ]}
      ]

      for {conn, rows, sentences} <- sections do
        view = drop!(conn, "export.csv", export())

        for {selector, words} <- rows,
            do: assert({selector, text(view, selector)} == {selector, words})

        for {selector, words} <- sentences,
            do: assert({selector, said(view, selector)} == {selector, words})

        assert has_element?(view, "#{@section} ~ form#pp-import-apply")

        assert has_element?(
                 view,
                 "#{@section} [data-role='import-correction'].data-note--attention"
               )

        assert signs(view, "#{@lines}:nth-child(-n+2) td.num[class*='is-']") ==
                 ~w(negative negative negative positive positive negative)

        assert signs(view, "#{@total} b") == ["negative"]
      end

      import_earlier!(refund_export(), portfolio)
      view = drop!(german(conn), "one.csv", refund_export())

      assert said(view, @finding) ==
               "Eine bereits importierte Buchung weicht von dieser Datei ab: Gebucht ist, wie " <>
                 "eine frühere Version des Imports ihre Zeile las — der Bruttowert einer " <>
                 "CSV-Zeile oder ein Geldbetrag, der auch die daneben gebuchte Steuererstattung " <>
                 "enthielt. Was das Konto bewegt, nennt die Portfolio-Performance-Datei; die " <>
                 "Differenz sind die Gebühren und Steuern der Zeile oder diese Erstattung."

      assert said(view, @open) == "Eine Buchung korrigieren…"
      open_dialog(view)
      assert subject(view) == "1 Buchung Zeile 4 · Test-Cash -25,00 EUR Differenz"
      assert said(view, "#import-correction-confirm") == "Eine Buchung korrigieren"
    end

    # User story (ADR-0053 §6, A2; ADR-0015; #1179):
    # As the operator correcting a JSON file's trades in a USD security,
    # I want each line and the dialog to say which settlement and price change
    # with the cash, and every row called an entry, which a JSON file counts,
    # so that nothing the confirm writes is left unsaid, and no "Row 3" sends
    # me to a line the file does not have.
    test "a JSON file's trades name their entry, their settlement and their price", %{
      conn: conn,
      portfolio: portfolio
    } do
      put_rate!("USD", ~D[2026-01-01], "1.25")
      security = %{"name" => "Harborline Freight Inc", "currency" => "USD"}

      trade = fn type, date, amount, units ->
        fields = %{"type" => type, "time" => "10:00", "units" => units(units)}
        purchase({"FX-Depot", "FX-Cash"}, security, {"10", amount}, date, fields)
      end

      trades = [
        deposit("FX-Cash", "1000.00", "2026-01-02"),
        trade.("PURCHASE", "2026-01-15", "100.00", [{"TAX", "-5.00"}]),
        trade.("SALE", "2026-03-16", "120.00", @refunded)
      ]

      import_earlier!(json(trades), portfolio)

      refused = [
        deposit("FX-Cash", "1000.00", "2026-01-02", %{"currency" => "EURO"}),
        deposit("FX-Cash", "100.00", "2026-01-05", %{"type" => "CASH_TRANSFER"})
      ]

      for {conn, warnings, heading, purchase, sale, phone, subject, consequence} <- [
            {conn,
             "Entry 4: currency “EURO” is not supported — entry not imported " <>
               "Entry 5: transfer without a counter account — entry not imported", "Entry",
             "2 2026-01-15 Buy · Harborline Freight Inc · FX-Cash " <>
               "Settlement booked: 100.00 EUR = 125.00 USD " <>
               "Settlement per the file: 105.00 EUR = 131.25 USD " <>
               "Price booked: 10.00 EUR Price per the file: 10.50 EUR -100.00 -105.00 -5.00",
             "3 2026-03-16 Sell · Harborline Freight Inc · FX-Cash " <>
               "Settlement booked: 125.00 EUR = 156.25 USD " <>
               "Settlement per the file: 100.00 EUR = 125.00 USD " <>
               "Price booked: 12.50 EUR Price per the file: 10.00 EUR +120.00 +95.00 -25.00",
             "Entry 3 · 2026-03-16 · Sell · FX-Cash",
             "2 bookings Entries 2, 3 · FX-Cash -30.00 EUR Difference",
             "Afterwards FX-Cash has 30.00 EUR less. " <>
               "On the purchase of Harborline Freight Inc on 2026-01-15, the settlement " <>
               "changes with it: 105.00 EUR = 131.25 USD. " <>
               "On the purchase of Harborline Freight Inc on 2026-01-15, the price changes " <>
               "with it: 10.50 EUR. " <>
               "On the sale of Harborline Freight Inc on 2026-03-16, the settlement changes " <>
               "with it: 100.00 EUR = 125.00 USD. " <>
               "On the sale of Harborline Freight Inc on 2026-03-16, the price changes with " <>
               "it: 10.00 EUR. " <> @recalculated},
            {german(conn),
             "Eintrag 4: Währung „EURO“ wird nicht unterstützt — Eintrag nicht übernommen " <>
               "Eintrag 5: Umbuchung ohne Gegenkonto — Eintrag nicht übernommen", "Eintrag",
             "2 15.01.2026 Kauf · Harborline Freight Inc · FX-Cash " <>
               "Abrechnung gebucht: 100,00 EUR = 125,00 USD " <>
               "Abrechnung laut Datei: 105,00 EUR = 131,25 USD " <>
               "Kurs gebucht: 10,00 EUR Kurs laut Datei: 10,50 EUR -100,00 -105,00 -5,00",
             "3 16.03.2026 Verkauf · Harborline Freight Inc · FX-Cash " <>
               "Abrechnung gebucht: 125,00 EUR = 156,25 USD " <>
               "Abrechnung laut Datei: 100,00 EUR = 125,00 USD " <>
               "Kurs gebucht: 12,50 EUR Kurs laut Datei: 10,00 EUR +120,00 +95,00 -25,00",
             "Eintrag 3 · 16.03.2026 · Verkauf · FX-Cash",
             "2 Buchungen Einträge 2, 3 · FX-Cash -30,00 EUR Differenz",
             "Danach hat FX-Cash 30,00 EUR weniger. " <>
               "Beim Kauf von Harborline Freight Inc am 15.01.2026 ändert sich die " <>
               "Abrechnung mit: 105,00 EUR = 131,25 USD. " <>
               "Beim Kauf von Harborline Freight Inc am 15.01.2026 ändert sich der Kurs mit: " <>
               "10,50 EUR. " <>
               "Beim Verkauf von Harborline Freight Inc am 16.03.2026 ändert sich die " <>
               "Abrechnung mit: 100,00 EUR = 125,00 USD. " <>
               "Beim Verkauf von Harborline Freight Inc am 16.03.2026 ändert sich der Kurs " <>
               "mit: 10,00 EUR. " <>
               "Kontostände, Bewertung, Rendite und Erträge werden neu berechnet."}
          ] do
        view = drop!(conn, "trades.json", json(trades ++ refused))

        assert text(view, "[data-role='parser-warnings'] pre") == warnings
        assert text(view, "#import-correction-table thead th:first-child") == heading
        assert texts(view, @lines) == [purchase, sale]
        assert text(view, "#{@phone_rows}:nth-child(2) .phone-row__ids") == phone

        open_dialog(view)
        assert subject(view) == subject
        assert said(view, "#{@dialog} #{@consequence}") == consequence
      end
    end

    # User story (found by the closing act of Sprint 20, EC-F7; UX-DR27):
    # As the operator whose stored refund differs from the file,
    # I want it named by its row and kind, and each difference in the colour
    # and the words of its direction,
    # so that I find it in the file and never read a direction the digits do
    # not show.
    #
    # Acceptance criteria:
    # - The refund split off row 4 is "4 (Tax refund)", never by its internal
    #   id.
    # - More on the account reads "more"; a difference that displays as zero
    #   carries no sign colour.
    test "a split-off refund is named by its row, its difference by its direction", %{
      conn: conn,
      portfolio: portfolio
    } do
      apply!(parse!(refund_export(), "refund.csv"), portfolio)
      [refund] = booked(portfolio, "tax_refund")

      for {stored, figures, colours, consequence} <- [
            {"26.00", "+26.00 +25.00 -1.00", ["negative"], "1.00 EUR less"},
            {"24.00", "+24.00 +25.00 +1.00", ["positive"], "1.00 EUR more"},
            {"25.004", "+25.00 +25.00 0.00", [], "0.00 EUR less"}
          ] do
        # The importer's own edit: a hand edit would be kept (A11).
        edit!(refund, stored, Actor.import_session())
        view = drop!(conn, "refund.csv", refund_export())

        assert text(view, @lines) ==
                 "4 (Tax refund) 2024-06-14 Tax refund · Arbolia Inc. · Test-Cash " <> figures

        assert {stored, signs(view, "#{@lines} td:nth-child(6)[class*='is-']")} ==
                 {stored, colours}

        assert text(view, "#{@phone_rows} .phone-row__ids") ==
                 "Row 4 (Tax refund) · 2024-06-14 · Tax refund · Test-Cash"

        open_dialog(view)
        assert subject(view) =~ "1 booking Row 4 (Tax refund) · Test-Cash"

        assert said(view, "#{@dialog} #{@consequence}") ==
                 "Afterwards Test-Cash has #{consequence}. #{@recalculated}"

        refute render(view) =~ "tax_refund.1"
      end
    end

    # User story (found by the closing act of Sprint 20, EC-F8; board
    # ux-design-2026-10-07/03 ③):
    # As the operator correcting bookings on accounts of two currencies,
    # I want no common total and no caption without a figure,
    # so that no sum adds two currencies.
    test "two currencies have a total per account and none in the dialog's subject", %{
      conn: conn,
      portfolio: portfolio
    } do
      dividend = fn account, amount, refund, fields ->
        units = units([{"TAX", refund}])

        fields =
          Map.merge(%{"type" => "DIVIDEND", "security" => @arbolia, "units" => units}, fields)

        deposit(account, amount, "2026-03-16", fields)
      end

      usd = %{"currency" => "USD"}

      file =
        json([
          dividend.("EUR-Cash", "50.00", "-5.00", %{}),
          dividend.(
            "USD-Cash",
            "40.00",
            "-4.00",
            Map.put(usd, "security", Map.merge(@arbolia, usd))
          )
        ])

      import_earlier!(file, portfolio)
      view = drop!(conn, "two.json", file)
      assert said(view, @total) == "Per account: EUR-Cash -5.00 EUR, USD-Cash -4.00 USD."

      open_dialog(view)
      assert subject(view) == "2 bookings Entries 1, 2 · EUR-Cash, USD-Cash"
    end

    # User story (ADR-0053 §6, UX-DR2):
    # As the operator re-dropping a file whose bookings all agree with it,
    # I want no correction section and no all-clear,
    # so that the preview shows only what needs me.
    test "a file whose bookings agree shows no section and no all-clear", %{
      conn: conn,
      portfolio: portfolio
    } do
      apply!(parse!(export(), "export.csv"), portfolio)
      view = drop!(conn, "export.csv", export())

      assert has_element?(view, "#pp-import-confirm")
      refute has_element?(view, @section)
      refute render(view) =~ ~r/different amount|agree/
    end

    # User story (#1207; board ux-design-2026-10-09/07 ⑦):
    # As the operator who drops a file again that books nothing new but
    # corrects a booking,
    # I want the lead note to say that work remains below and where,
    # so that "the import creates nothing" does not read as "nothing to do".
    #
    # Acceptance criteria:
    # - The note stays a note, its pointer a link to the section; with only a
    #   line the confirm leaves, it points to the reasons.
    test "the note that nothing is new points to the section below", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june]), portfolio)
      note = "[data-role='nothing-to-import'].data-note--note"

      for {conn, pointer} <- [
            {conn,
             "One booking already imported differs from the file, though: correct it under " <>
               "“Already imported, with a different amount” below."},
            {german(conn),
             "Eine bereits importierte Buchung weicht aber von der Datei ab: unten unter " <>
               "„Bereits importiert, mit anderem Betrag“ korrigieren."}
          ] do
        view = drop!(conn, "history.json", sales([@june]))
        assert String.ends_with?(said(view, note <> " .data-note__body"), ". " <> pointer)
        assert pointer =~ said(view, "#{note} a[href='#{@section}']")
      end

      [sale] = booked(portfolio, "sell")
      edit!(sale, "119.95")

      assert conn |> drop!("history.json", sales([@june])) |> said(note <> " .data-note__body") =~
               "One booking already imported differs from the file, though: see why under " <>
                 "“Already imported, with a different amount” below."
    end
  end

  describe "the dialog and its confirm" do
    # User story (ADR-0053 §6; board ux-design-2026-10-04/09 A, the anatomy of
    # the booking's delete dialog):
    # As the operator who wants the listed bookings corrected,
    # I want a confirm that says what changes, how the old amounts are kept
    # and that a re-import books nothing,
    # so that I can correct them knowing nothing is lost.
    #
    # Acceptance criteria:
    # - Cancel takes the focus, the confirm is primary, not danger, and names
    #   the act.
    # - Cancel closes the dialog and writes nothing.
    test "says what changes and keeps the old amounts in the journal", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(export(), portfolio)

      for {conn, title, subject, sentences, act} <- [
            {conn, "Correct booked amounts",
             "4 bookings Rows 3, 4, 5, 6 · Girokonto, Tagesgeld -20.61 EUR Difference",
             [
               {@consequence,
                "Afterwards Girokonto has 19.41 EUR less and Tagesgeld has 1.20 EUR less. " <>
                  @recalculated},
               {"[data-role='import-correction-journal']",
                "Each change is kept in the journal with the previous amount; the import " <>
                  "hashes stay as they are, so importing the same file again books nothing."}
             ], "Correct 4 bookings"},
            {german(conn), "Gebuchte Beträge korrigieren",
             "4 Buchungen Zeilen 3, 4, 5, 6 · Girokonto, Tagesgeld -20,61 EUR Differenz",
             [
               {@consequence,
                "Danach hat Girokonto 19,41 EUR weniger und Tagesgeld 1,20 EUR weniger. " <>
                  "Kontostände, Bewertung, Rendite und Erträge werden neu berechnet."},
               {"[data-role='import-correction-journal']",
                "Jede Änderung wird mit dem bisherigen Betrag im Journal festgehalten; die " <>
                  "Import-Hashes bleiben, wie sie sind, also bucht ein erneuter Import " <>
                  "derselben Datei nichts."}
             ], "4 Buchungen korrigieren"}
          ] do
        view = drop!(conn, "export.csv", export())
        refute has_element?(view, @dialog)
        open_dialog(view)

        assert text(view, "dialog#{@dialog}.modal.import-correction-dialog h2") == title
        assert subject(view) == subject

        for {selector, words} <- sentences,
            do: assert(said(view, "#{@dialog} #{selector}") == words)

        assert text(view, "#import-correction-confirm.button-primary") == act
        refute has_element?(view, "#{@dialog} .button-danger")

        view |> element("#{@dialog} .button-ghost[autofocus]") |> render_click()
        refute has_element?(view, @dialog)
        assert has_element?(view, @section)
      end

      assert {balance("Girokonto"), balance("Tagesgeld")} == {"10326.04", "5.75"}
      assert corrections() == []
    end

    # User story (ADR-0053 §6, K7; Sprint 40 P3, #1603, the registry row of
    # `imports_live.ex correction_totals/1`):
    # As the operator who confirms the correction,
    # I want each account's balance, as my agent reads it, to change by what
    # the section said, and one line to say so where the finding stood,
    # so that the page's sum and the balances cannot drift apart, while
    # "Confirm import" still writes nothing.
    #
    # Acceptance criteria:
    # - GET /api/v1/cash_accounts, after less before, is the section's total
    #   per account.
    # - Each change is journaled as the import correction's.
    # - Importing the file afterwards books nothing and names nothing
    #   uncorrected; dropping it again lists nothing.
    test "the total per account is each account's balance change across the confirm", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(export(), portfolio)
      view = drop!(conn, "export.csv", export())
      [_together, per_account] = view |> said(@total) |> String.split(": ")

      balances = fn ->
        Map.new(api_data("/api/v1/cash_accounts"), &{&1["name"], Decimal.new(&1["balance"])})
      end

      before = balances.()
      open_dialog(view)
      correct(view)

      changes =
        for {name, now} <- Enum.sort(balances.()),
            do: "#{name} #{now |> Decimal.sub(before[name]) |> Decimal.round(2)} EUR"

      assert per_account == Enum.join(changes, ", ") <> "."
      assert changes == ["Girokonto -19.41 EUR", "Tagesgeld -1.20 EUR"]

      refute has_element?(view, "#{@dialog}, #{@section}")

      assert said(view, @result) =~
               "4 bookings corrected: Girokonto -19.41 EUR, Tagesgeld -1.20 EUR. " <>
                 "The journal keeps the previous amounts."

      assert Enum.map(corrections(), &{&1.actor_type, &1.actor_label}) ==
               List.duplicate({:owner_ui, "import correction"}, 4)

      confirm(view)
      assert text(view, ".import-done") =~ "Created transactions: 0 · Skipped duplicates: 5"
      refute has_element?(view, "[data-role='correction-not-applied']")
      refute conn |> drop!("export.csv", export()) |> has_element?(@section)
    end

    # User story (#1194; ADR-0053 A11, K22):
    # As the operator confirming the correction of a sale whose cash agrees
    # with the file and whose price does not,
    # I want the result to say that the price was corrected and the cash kept,
    # so that it never reads "One booking corrected" with nothing named.
    test "a confirm that changes only a price says so", %{conn: conn, portfolio: portfolio} do
      apply!(parse!(sales([@june])), portfolio)
      [sale] = booked(portfolio, "sell")

      for {conn, words} <- [
            {conn,
             "One booking corrected: the price, the cash kept. The journal keeps the previous price."},
            {german(conn),
             "Eine Buchung korrigiert: der Kurs, der Betrag bleibt. Das Journal hält den " <>
               "bisherigen Kurs."}
          ] do
        # As an import before A2 stored it; no edit is journaled.
        overwrite!(sale, price: Decimal.new("12.50"))
        view = drop!(conn, "history.json", sales([@june]))
        open_dialog(view)
        correct(view)

        assert said(view, @result) =~ words
        assert digits(Repo.get!(Transaction, sale.id).price) == "10"
      end
    end

    # User story (#1197; board ux-design-2026-10-09/07 ⑧):
    # As the operator correcting bookings on an account whose balance I set by
    # hand,
    # I want the dialog and the result to name the set balance that absorbs
    # the change, and how much of it,
    # so that I am not told the balance moves when it does not.
    #
    # Acceptance criteria:
    # - A balance set after the bookings absorbs all of it, one set between
    #   them the part before it, one set before them nothing, and is not
    #   named.
    test "a set balance that absorbs the change is named in the dialog and the result", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june, @august]), portfolio)
      [test_cash] = Portfolios.list_cash_accounts()

      prices =
        "On the sale of Arbolia Inc. on 2026-06-15, the price changes with it: 10.00 EUR. " <>
          "On the sale of Arbolia Inc. on 2026-08-17, the price changes with it: 10.00 EUR. "

      for {set_on, dialog, result, left} <- [
            {~D[2026-09-01],
             "On Test-Cash, the set balance of 2026-09-01 absorbs the 50.00 EUR: its balance " <>
               "stays as it is. ",
             "Test-Cash -50.00 EUR — the set balance of 2026-09-01 holds Test-Cash's balance. ",
             "0"},
            {~D[2026-07-01],
             "Afterwards Test-Cash has 25.00 EUR less. On Test-Cash, the set balance of " <>
               "2026-07-01 absorbs 25.00 EUR of the 50.00 EUR: its balance changes by " <>
               "-25.00 EUR. ",
             "Test-Cash -50.00 EUR — the set balance of 2026-07-01 holds 25.00 EUR of " <>
               "Test-Cash's change. ", "-25"},
            {~D[2026-04-01], "Afterwards Test-Cash has 50.00 EUR less. ",
             "Test-Cash -50.00 EUR. ", "-50"}
          ] do
        anchor = stated_balance!(test_cash, "1000.00", set_on)
        view = drop!(conn, "history.json", sales([@june, @august]))
        open_dialog(view)
        assert said(view, "#{@dialog} #{@consequence}") == dialog <> prices <> @recalculated

        before = balance("Test-Cash")
        correct(view)
        assert said(view, @result) =~ "2 bookings corrected: " <> result <> "The journal"
        moved = Decimal.sub(balance("Test-Cash"), before)
        assert {set_on, digits(moved)} == {set_on, left}

        # As the older reading stored them, for the next row.
        {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), anchor)

        for sale <- booked(portfolio, "sell"),
            do: overwrite!(sale, gross_amount: Decimal.new("120.00"), price: Decimal.new("12.50"))
      end
    end
  end

  describe "the lines the confirm leaves" do
    # User story (#1193, #1194, #1205; ADR-0053 A10 to A12; board
    # ux-design-2026-10-09/07-imports, N21 A):
    # As the operator re-dropping a JSON history imported under the older
    # reading, with a stored sale the preview now refuses, a dividend I
    # changed by hand, and a sale whose time drifted,
    # I want all three in the one table, each kept line saying why, and a
    # confirm that counts the one it corrects,
    # so that I see what the step writes and what I put right myself.
    test "are listed with their reason, beside the one the confirm corrects", %{
      conn: conn,
      portfolio: portfolio
    } do
      history = fn drifting ->
        json([
          deposit("Test-Cash", "1100.00", "2026-03-02"),
          trade("PURCHASE", "2026-03-03", "10:00", {"20", "200.00"}, []),
          trade("SALE", "2026-04-15", "11:00", {"10", "20.10"}, @refunded),
          deposit("Test-Cash", "9.13", "2026-05-15", %{
            "type" => "DIVIDEND",
            "security" => Map.put(@arbolia, "isin", isin("XC", 1))
          }),
          trade("SALE", "2026-06-15", drifting, {"10", "120.00"}, @refunded)
        ])
      end

      import_earlier!(history.("15:30"), portfolio)
      [dividend] = booked(portfolio, "dividend")
      edit!(dividend, "9.20")
      assert balance("Test-Cash") == "1099.3"

      view = drop!(conn, "history.json", history.("15:31"))

      assert said(view, @finding) ==
               "3 bookings already imported differ from this file. The step below corrects one " <>
                 "of them: It was booked as an earlier version of the import read its row — a " <>
                 "CSV row's gross value, or a cash amount that also held the tax refund booked " <>
                 "beside it. The Portfolio Performance file states what the account moved; the " <>
                 "difference is the row's fees and taxes, or that refund. 2 stay as they are; " <>
                 "each line says why."

      for {line, figures, state} <- [
            {1, ["3", "+45.10", "kept", "-25.00"],
             "Not corrected automatically — stays as it is: once the tax refund of 25.00 is " <>
               "split off, -4.90 would remain for the sale per the file, and a sale books more " <>
               "than zero. Put it right by hand in the history: change the sale to 0.10 without " <>
               "fees, enter the fees of 5.00 as a booking of their own; the tax refund is " <>
               "already booked."},
            {2, ["4", "+9.20", "kept", "-0.07"],
             "Changed by hand since its import (#{Format.date(Clock.today())}) — stays as it " <>
               "is. Per the file: +9.13."},
            {3, ["5", "+120.00", "+95.00", "-25.00"],
             "Found by its date and figures: Portfolio Performance has written this entry " <>
               "differently since the import."}
          ] do
        assert figures(view, line) == figures
        assert {line, state(view, line)} == {line, state}

        assert said(view, "#{@phone_rows}:nth-child(#{line}) > .import-correction__state") ==
                 state
      end

      assert has_element?(view, "#{@lines} .import-correction__state a[href='/transactions']")

      assert said(view, @total) ==
               "The one booking the step corrects, together -25.00 EUR: Test-Cash -25.00 EUR."

      assert text(view, @open) == "Correct one booking…"
      open_dialog(view)
      assert subject(view) == "1 booking Entry 5 · Test-Cash -25.00 EUR Difference"

      assert text(view, "[data-role='import-correction-kept']") ==
               "The other 2 lines of the list stay as they are."

      correct(view)
      assert balance("Test-Cash") == "1074.3"

      assert said(view, @finding) ==
               "2 bookings already imported differ from this file and stay as they are; each " <>
                 "line says why."

      refute has_element?(view, "#{@open}, #{@total}")
    end

    # User story (#1193, #1177; ADR-0053 A8 to A10, K20):
    # As the operator re-dropping a file with a row that was imported before
    # the preview refused it,
    # I want its line to show each cash account the booking moves, and the
    # remedy of the rule that refuses it,
    # so that I see which account holds the refund, and set right by hand
    # what is wrong and nothing else.
    test "a row the preview now refuses shows its accounts and its rule's remedy", %{
      conn: conn,
      portfolio: portfolio
    } do
      refunded_fee =
        json([
          deposit("Test-Cash", "1000.00", "2026-04-01"),
          trade("PURCHASE", "2026-04-02", "10:00", {"10", "100.00"}, []),
          trade("SALE", "2026-04-15", "15:30", {"10", "120.00"}, [{"FEE", "-2.00"} | @refunded])
        ])

      transfer = fixture!("k17_transfer_negative_tax.json")

      for {rule, preview, body, lines, remedy} <- [
            {"A9", refunded_fee |> preview!() |> with_refused() |> old_reading(), refunded_fee,
             [["3", "+145.00", "kept", "-25.00"]],
             "the import does not book a fee refund yet, so the sale's fees stay as stored, " <>
               "7.00. Put it right by hand in the history: change the sale to 95.00; the tax " <>
               "refund is already booked."},
            {"A8", transfer |> preview!() |> with_refused(), transfer,
             [["2", "-100.00", "kept", "0.00"], ["", "+105.00", "kept", "-5.00"]],
             "a tax refund of 5.00 beside a transfer books on one of its accounts only. Put it " <>
               "right by hand in the history: set the transfer to 100.00, and delete the tax " <>
               "refund beside it unless money moved."}
          ] do
        apply!(preview, portfolio)
        view = drop!(conn, "history.json", body)

        assert {rule, for({_line, n} <- Enum.with_index(lines, 1), do: figures(view, n))} ==
                 {rule, lines}

        assert length(texts(view, @lines)) == length(lines)

        assert state(view, 1) ==
                 "Not corrected automatically — stays as it is: " <> remedy

        refute has_element?(view, @open)
      end

      view = drop!(conn, "history.json", transfer)
      assert text(view, "#{@lines}:nth-child(2)") == "Test-Savings +105.00 kept -5.00"

      assert text(view, "#{@phone_rows}:nth-child(2)") ==
               "Test-Savings Entry 2 · 2026-02-10 · Cash transfer -5.00 +105.00 → kept"
    end

    # User story (#1118, #1193):
    # As the operator re-dropping an export whose nominal sale was imported
    # before the preview refused such a row,
    # I want its parser warning to say that it is already imported and where
    # the page lists it, on the page and in the copied text,
    # so that I do not enter the sale by hand a second time.
    #
    # Acceptance criteria:
    # - A file never imported keeps the remedy.
    # - The figures read as the file writes them.
    test "a stored row's parser warning points to its line, not to a booking by hand", %{
      conn: conn,
      portfolio: portfolio
    } do
      body =
        csv([
          "2024-01-02;Einlage;;;;1.000,00;;;1.000,00;Girokonto;;;",
          "2024-01-15;Kauf;Nordwind Industrie AG;100;2,00;200,00;;;200,00;Depot;Girokonto;;",
          "2024-06-14;Verkauf;Nordwind Industrie AG;100;0,01;1,00;5,90;-25,00;20,10;Depot;" <>
            "Girokonto;;"
        ])

      refusal =
        "Row 4: sell with Gesamtpreis 20,10 and a tax refund of 25,00: -4,90 would remain for " <>
          "the sale — "

      warnings = "#parser-warnings-box pre"

      assert conn |> drop!("nominal.csv", body) |> said(warnings) ==
               refusal <>
                 "row not imported. Book the sale by hand, and the refund as a tax refund of " <>
                 "its own."

      import_earlier!(body, portfolio)
      view = drop!(conn, "nominal.csv", body)

      listed =
        refusal <>
          "already imported; listed under “Already imported, with a different amount”."

      assert said(view, warnings) == listed
      assert has_element?(view, "#{@lines}[data-state='kept']")
      refute has_element?(view, @open)

      view |> element("#copy-parser-warnings") |> render_click()
      assert_push_event(view, "copy-to-clipboard", %{text: ^listed})
    end

    # User story (#1205; ADR-0053 A12's twin rule and its note of 2026-10-31
    # "the confirm writes what its dialog offered"):
    # As the operator whose dialog says a twin stays as it is,
    # I want the confirm to leave it when the other twin is deleted before I
    # confirm,
    # so that the confirm writes exactly the lines the dialog offered.
    test "a twin whose other twin is deleted before the confirm stays as listed", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june, {"2026-06-15", "16:10"}, @august]), portfolio)
      view = drop!(conn, "history.json", sales([drifted(@june), @august]))

      assert state(view, 1) ==
               "2 stored bookings match its date and figures — stays as it is. Correct the " <>
                 "right one by hand in the history."

      assert text(view, @open) == "Correct one booking…"
      open_dialog(view)

      [_kept, twin] = in_june = on(booked(portfolio, "sell"), ~D[2026-06-15])
      {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), twin)
      assert balance("Test-Cash") == "1115"

      correct(view)

      assert said(view, @result) =~
               "One more booking with a different amount from the file was found since the " <>
                 "list was shown and is not corrected."

      assert balance("Test-Cash") == "1090"
      assert digits(Repo.get!(Transaction, hd(in_june).id).gross_amount) == "120"
    end
  end

  describe "while the dry run compares by date and figures" do
    # User story (#1205; ADR-0053 A12 and its consequences):
    # As the operator dropping a drifted re-export of a large history,
    # I want the page to answer at once and the section to say that it is
    # still comparing, without a confirm, until the dry run answers,
    # so that the page never freezes on the upload and I never confirm a
    # list that is still growing.
    #
    # Acceptance criteria:
    # - What the import hash found is listed at once.
    test "the section lists what the hash found and offers no confirm", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june, @august]), portfolio)

      for {june, cue, at_once} <- [
            {drifted(@june), "comparing by date and figures", 0},
            {@june, "found by import hash · comparing by date and figures", 1}
          ] do
        hold_refine!()
        view = open(conn, "/imports")
        choose_file(view, "history.json", sales([june, drifted(@august)]))

        assert text(view, "#{@section} [aria-busy='true'] #{@pending}") == cue
        assert length(texts(view, @lines)) == at_once
        refute has_element?(view, "#{@open}, #{@total}")

        release_refine!()
        settle(view)

        refute has_element?(view, @pending)
        assert figures(view, 2) == ["4", "+120.00", "+95.00", "-25.00"]
        assert state(view, 2) =~ "Found by its date and figures"
        assert text(view, @open) == "Correct 2 bookings…"
      end
    end

    # User story (#1205; ADR-0053 A12 and its note of 2026-10-31):
    # As the operator whose page could not compare by date and figures (its
    # dry run stopped), who confirms the one booking the section lists,
    # I want the confirm to write that booking alone, and to name one it
    # finds that the list did not show,
    # so that a confirm never writes a booking its dialog did not offer.
    test "a stopped dry run's confirm writes only the line it listed", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june, @august]), portfolio)
      assert balance("Test-Cash") == "1090"

      hold_refine!()
      view = open(conn, "/imports")
      choose_file(view, "history.json", sales([@june, drifted(@august)]))
      assert_receive {:imports_refine_gate, held}, 5_000
      Application.delete_env(:portfolixir, :imports_refine_gate)

      capture_log(fn ->
        Process.exit(held, :kill)
        settle(view)
      end)

      refute has_element?(view, @pending)
      assert text(view, @open) == "Correct one booking…"
      open_dialog(view)
      correct(view)

      assert said(view, @result) =~
               "One booking corrected: Test-Cash -25.00 EUR. The journal keeps the previous " <>
                 "amount. One more booking with a different amount from the file was found " <>
                 "since the list was shown and is not corrected. Drop the same file again to " <>
                 "correct it."

      assert balance("Test-Cash") == "1065"
      [august] = on(booked(portfolio, "sell"), ~D[2026-08-17])
      assert digits(august.gross_amount) == "120"
    end
  end

  describe "a confirm that writes nothing" do
    # User story (ADR-0053 §6, idempotent):
    # As the operator who confirms a correction another tab already made,
    # I want the result to say nothing was corrected,
    # so that a second confirm never claims a change.
    test "says so when the bookings were corrected meanwhile", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(refund_export(), portfolio)
      view = drop!(conn, "refund.csv", refund_export())
      open_dialog(view)

      assert {:ok, [_one]} =
               Imports.correct_cash(
                 Imports.correction_actor(),
                 parse!(refund_export(), "refund.csv")
               )

      correct(view)

      assert said(view, @result) =~
               "No booking was corrected: each already agrees with this file."

      assert [_one] = corrections()
    end

    # User story (ADR-0053 §6):
    # As the operator whose correction the ledger refuses,
    # I want the result to name the row as the page names it, the reason,
    # and that nothing was corrected,
    # so that one refused booking never leaves the others half-corrected.
    #
    # Acceptance criteria:
    # - The refund's account holds another currency than the booking, a state
    #   no public write reaches: the ledger refuses the update.
    test "names the row the ledger refused, and the reason", %{conn: conn, portfolio: portfolio} do
      apply!(parse!(refund_export(), "refund.csv"), portfolio)
      [refund] = booked(portfolio, "tax_refund")
      # The importer's own edit: a hand edit would be kept (A11).
      edit!(refund, "26.00", Actor.import_session())
      [test_cash] = Portfolios.list_cash_accounts()
      overwrite!(test_cash, currency_code: "USD")

      view = drop!(conn, "refund.csv", refund_export())
      open_dialog(view)
      correct(view)

      assert said(view, @refusal) =~
               "Row 4 (Tax refund): the correction was refused: Exchange rate is required for " <>
                 "a cross-currency settlement. Nothing was corrected."

      assert digits(Repo.get!(Transaction, refund.id).gross_amount) == "26"
      assert [_the_edit] = corrections()
    end

    # User story (ADR-0053 §6):
    # As the operator whose correction fails for a reason no rule names,
    # I want the page to say it failed and that nothing was corrected,
    # so that I never read a half-done write as done.
    #
    # Acceptance criteria:
    # - The database raises on the write: the section is read again and still
    #   lists the booking.
    test "says so when the write fails unexpectedly", %{conn: conn, portfolio: portfolio} do
      import_earlier!(refund_export(), portfolio)
      view = drop!(conn, "refund.csv", refund_export())
      open_dialog(view)

      Repo.query!("""
      CREATE FUNCTION synthetic_failing_write() RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN
        RAISE EXCEPTION 'synthetic failure';
      END
      $$
      """)

      Repo.query!("""
      CREATE TRIGGER synthetic_failing_write BEFORE UPDATE ON transactions
      FOR EACH ROW EXECUTE FUNCTION synthetic_failing_write()
      """)

      capture_log(fn -> correct(view) end)

      assert said(view, @refusal) =~ "The correction failed unexpectedly. Nothing was corrected."
      assert figures(view, 1) == ["4", "+120.00", "+95.00", "-25.00"]
    end
  end

  describe "the import confirmed without the correction" do
    # User story (ADR-0053 §6, K8):
    # As the operator who confirms the import and leaves the correction,
    # I want the result to say which bookings stayed uncorrected and how to
    # correct them,
    # so that nothing is dropped silently.
    test "names the bookings left uncorrected and the way to correct them", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(export(), portfolio)

      for {conn, sentence} <- [
            {conn,
             "4 bookings already imported with a different amount from the file are not " <>
               "corrected. Drop the same file again to correct them."},
            {german(conn),
             "4 bereits importierte Buchungen mit anderem Betrag als in der Datei sind nicht " <>
               "korrigiert. Dieselbe Datei erneut ablegen, um sie zu korrigieren."}
          ] do
        view = drop!(conn, "export.csv", export())
        confirm(view)
        assert text(view, "[data-role='correction-not-applied']") == sentence
        assert balance("Girokonto") == "10326.04"
      end
    end

    # User story (#1205; ADR-0053 A12):
    # As the operator who confirms the import while a row found by its date
    # and figures is left uncorrected,
    # I want the skip list to say that the row is already imported with a
    # different amount, and the amount stored,
    # so that two lines under "is not corrected" no list says it has the
    # same amount.
    #
    # Acceptance criteria:
    # - The refund stored beside the sale keeps the group of the same figures
    #   to itself.
    test "lists a row found by its figures as differing, with the amount stored", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june]), portfolio)

      for {conn, head, line, economics} <- [
            {conn, "1 · already imported, with a different amount — not corrected by this import",
             "Entry 3: Sell 2026-06-15 · Arbolia Inc. · 95.00 EUR · Test-Cash — 120.00 EUR stored",
             "Entry 3 (Tax refund): "},
            {german(conn),
             "1 · bereits importiert, mit anderem Betrag — von diesem Import nicht korrigiert",
             "Eintrag 3: Verkauf 15.06.2026 · Arbolia Inc. · 95,00 EUR · Test-Cash — 120,00 EUR " <>
               "gespeichert", "Eintrag 3 (Steuererstattung): "}
          ] do
        view = drop!(conn, "history.json", sales([drifted(@june)]))
        confirm(view)

        assert has_element?(view, "[data-role='correction-not-applied']")
        differs = "[data-role='duplicate-group'][data-layer='differs'][open]"
        assert said(view, differs <> " summary") == head
        assert texts(view, differs <> " li") == [line]

        assert [refund] =
                 texts(view, "[data-role='duplicate-group'][data-layer='economics'] li")

        assert String.starts_with?(refund, economics)
      end
    end
  end

  describe "the section's look" do
    # User story (UX-DR27; board 09 A):
    # As the operator on a phone,
    # I want the list as two-line rows and the confirm as the narrow
    # modal's bottom sheet, its primary button first,
    # so that the correction reads and confirms at 390 px as the booking
    # delete does.
    #
    # Acceptance criteria:
    # - Under 560 px the table is hidden (the phone rows show), and the
    #   note's body takes the full width.
    # - The dialog joins the narrow modal's selector lists (460 px; the
    #   bottom sheet under 720 px), its primary confirm on the first line,
    #   Cancel on the next.
    test "the phone rows, the narrow modal and its primary confirm" do
      css = File.read!(Path.expand("../../../priv/static/app.css", __DIR__))

      assert css =~
               ~r/@media \(max-width: 560px\) \{\s*#import-correction-table-wrapper \{\s*display: none;/

      assert css =~
               ~r/\.booking-delete-dialog,\s*\.import-correction-dialog \{\s*max-width: 460px;/

      assert css =~ ~r/dialog\.modal\.import-correction-dialog \{\s*position: fixed;/

      assert css =~
               ~r/\.import-correction-dialog \.modal-footer--band > \.button-primary \{\s*order: 2;/

      assert css =~
               ~r/\.import-correction-dialog \.modal-footer--band > \.button-ghost \{\s*order: 3;/
    end

    # User story (board 07, N21 A and found while drawing 1):
    # As the operator reading a state sentence beside the figures,
    # I want the table to fill the note and wrap, not to widen past it,
    # so that no figure column is pushed out of view.
    #
    # Acceptance criteria:
    # - The correction table takes its min-content as its floor; the state
    #   is a 12 px muted line, a kept line's in the text colour; on a phone
    #   row it spans the row.
    test "the table fills its note and wraps; the state line's rules" do
      css = File.read!(Path.expand("../../../priv/static/app.css", __DIR__))

      assert css =~
               ~r/\.data-table-wrapper > #import-correction-table \{\s*min-width: min-content;/

      assert css =~ ~r/\.import-correction__state \{[^}]*font-size: 12px;/
      assert css =~ ~r/\.phone-row > \.import-correction__state \{\s*grid-column: 1 \/ -1;/
      assert css =~ ~r/\.import-correction__state--kept \{\s*color: var\(--color-text\);/
    end
  end
end
