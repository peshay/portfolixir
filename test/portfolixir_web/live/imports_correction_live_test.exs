defmodule PortfolixirWeb.ImportsCorrectionLiveTest do
  # The import page's section "Already imported, with a different amount"
  # (ADR-0053 §6, A6 and A10 to A12; risk tier, money): the bookings that an
  # import stored under an older reading of their rows, and what the section
  # says of each. Its dialog and what the confirm answers is
  # `PortfolixirWeb.ImportsCorrectionConfirmLiveTest`; which bookings a file
  # corrects and what the confirm writes `Portfolixir.Imports.CashCorrectionTest`.
  # async: false, since the preview store belongs to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.PPExport,
    only: [
      apply!: 2,
      csv: 1,
      deposit: 3,
      deposit: 4,
      fixture!: 1,
      json: 1,
      old_reading: 1,
      parse!: 2,
      preview!: 1,
      purchase: 5
    ]

  import Portfolixir.WorldFixtures, only: [portfolio!: 1, put_rate!: 3]

  import PortfolixirWeb.ImportCorrection,
    only: [
      arbolia: 0,
      balance: 1,
      booked: 2,
      booked: 3,
      correct: 1,
      drifted: 1,
      drop!: 3,
      edit!: 2,
      edit!: 3,
      figures: 2,
      gross_csv: 0,
      import_earlier!: 2,
      open_dialog: 1,
      refund_csv: 0,
      said: 2,
      sales: 1,
      state: 2,
      subject: 1,
      trade: 5,
      units: 1,
      with_refused: 1
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  @section "#import-correction"
  @finding "[data-role='import-correction-finding']"
  @lines "#import-correction-table tbody tr"
  @phone_rows "#import-correction-phone-rows li"
  @total ".import-correction__total"
  @open "#import-correction-open"
  @dialog "#import-correction-dialog"
  @consequence "[data-role='import-correction-consequence']"
  @result "#import-correction-result [role='status']"
  @recalculated "Balances, valuation, return and income are recalculated."

  # A trade's units with a tax refund among them.
  @refunded [{"FEE", "5.00"}, {"TAX", "-25.00"}]

  @june {"2026-06-15", "15:30"}
  @august {"2026-08-17", "15:30"}

  setup do
    %{portfolio: portfolio!("Correction target")}
  end

  # The signs whose colours the matched elements carry.
  defp signs(view, selector) do
    for class <- view |> document() |> Floki.attribute(selector, "class"),
        [_class, sign] = Regex.run(~r/is-(negative|positive)/, class),
        do: sign
  end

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
      import_earlier!(gross_csv(), portfolio)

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
        view = drop!(conn, "export.csv", gross_csv())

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

      import_earlier!(refund_csv(), portfolio)
      view = drop!(german(conn), "one.csv", refund_csv())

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
      apply!(parse!(refund_csv(), "refund.csv"), portfolio)
      [refund] = booked(portfolio, "tax_refund")

      for {stored, figures, colours, consequence} <- [
            {"26.00", "+26.00 +25.00 -1.00", ["negative"], "1.00 EUR less"},
            {"24.00", "+24.00 +25.00 +1.00", ["positive"], "1.00 EUR more"},
            {"25.004", "+25.00 +25.00 0.00", [], "0.00 EUR less"}
          ] do
        # The importer's own edit: a hand edit would be kept (A11).
        edit!(refund, stored, Actor.import_session())
        view = drop!(conn, "refund.csv", refund_csv())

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
      dividend = fn account, amount, refund, currency ->
        deposit(account, amount, "2026-03-16", %{
          "type" => "DIVIDEND",
          "currency" => currency,
          "security" => %{"name" => "Arbolia Inc.", "currency" => currency},
          "units" => units([{"TAX", refund}])
        })
      end

      file =
        json([
          dividend.("EUR-Cash", "50.00", "-5.00", "EUR"),
          dividend.("USD-Cash", "40.00", "-4.00", "USD")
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
      apply!(parse!(gross_csv(), "export.csv"), portfolio)
      view = drop!(conn, "export.csv", gross_csv())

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
            "security" => arbolia()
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

      [_kept, twin] = in_june = booked(portfolio, "sell", ~D[2026-06-15])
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
end
