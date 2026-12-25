defmodule PortfolixirWeb.ImportsFileErrorsTest do
  # What the import page says about a file it refuses, and about the rows of a
  # file it leaves out. Which files and rows the parser refuses is
  # `Portfolixir.Imports.ParserRobustnessTest` and the parsers' own tests; the
  # caps on a file's size `PortfolixirWeb.ImportsUploadSizeBoundsTest`; which
  # stored booking a refused row is `Portfolixir.Imports.RefusedRowBookedTest`.
  # async: false, since the preview store belongs to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.PPExport,
    only: [csv: 1, deposit: 3, fixture!: 1, json: 1, num: 1, purchase: 4, purchase: 5]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, portfolio!: 1]

  import PortfolixirWeb.ImportsPage, only: [confirm: 1, upload: 3]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.PreviewStore
  alias Portfolixir.Ledger

  @warnings "#parser-warnings-box"

  # User story (E25 S5, F34; the closing act, UAT-14; security review
  # 2026-10-12, H56; #1267):
  # As the operator dropping a file the import cannot read,
  # I want the page to name what is wrong with it, and the remedy where there
  # is one, in my language,
  # so that I know what to export instead and can drop it at once.
  #
  # Acceptance criteria:
  # - The error band holds the one sentence, never a library's own message; a
  #   version is named, a long one cut at 40 characters, and a version that is
  #   none takes no page down.
  # - No preview opens and nothing is parked; the drop zone takes the next
  #   file, and a sound one previews without the error.
  test "a file the import cannot read is named in the error band and parks nothing", %{conn: conn} do
    {conn, key} = session(conn)
    max = PortfolioPerformance.max_rows()
    latin1 = <<"2024-01-16 10:01:00;Kauf;M", 0xFC, "nchen AG;1;1;1;;;1;Depot;Giro;;">>
    version = &~s({"version": #{&1}, "transactions": []})

    unreadable =
      {"The file could not be read as a Portfolio Performance export.",
       "Die Datei ist nicht als Portfolio-Performance-Export lesbar."}

    files = [
      {"a CSV in Latin-1", "a.csv", csv([latin1]),
       {"The file is not UTF-8 encoded. Remedy: export it again from Portfolio Performance " <>
          "and drop the file without saving it in a spreadsheet first.",
        "Die Datei ist nicht in UTF-8 kodiert. Abhilfe: in Portfolio Performance neu exportieren " <>
          "und die Datei ablegen, ohne sie vorher in einer Tabellenkalkulation zu speichern."}},
      {"a JSON file cut off", "a.json",
       ~s({"version": 1, "transactions": [{"type": "DEPOSIT", "amo),
       {"The file is not valid JSON (at character 56). Remedy: export it again from " <>
          "Portfolio Performance.",
        "Die Datei ist kein gültiges JSON (bei Zeichen 56). Abhilfe: sie erneut aus " <>
          "Portfolio Performance exportieren."}},
      {"version 99", "a.json", version.("99"),
       {"Unsupported PP JSON version: 99", "Nicht unterstützte PP-JSON-Version: 99"}},
      {"a version as text", "a.json", version.(~s("two")),
       {"Unsupported PP JSON version: two", "Nicht unterstützte PP-JSON-Version: two"}},
      {"a long version", "a.json", version.(~s("#{String.duplicate("v", 41)}")),
       {"Unsupported PP JSON version: #{String.duplicate("v", 40)}…",
        "Nicht unterstützte PP-JSON-Version: #{String.duplicate("v", 40)}…"}},
      {"a version that is a map", "a.json", version.(~s({"a": 1})), unreadable},
      {"a version that is an empty map", "a.json", version.("{}"), unreadable},
      {"a version that is a list of numbers", "a.json", version.("[1114112]"), unreadable},
      {"a version that is a list of maps", "a.json", version.("[{}]"), unreadable},
      {"a CSV without a column it needs", "a.csv", String.replace(csv([]), ";Typ;", ";"),
       {"CSV missing columns: Typ", "CSV-Spalten fehlen: Typ"}},
      {"a CSV with a row too many", "a.csv", csv([]) <> String.duplicate("\n", max + 1),
       {"The file has #{max + 1} rows; the import is sized for at most #{max}.",
        "Die Datei hat #{max + 1} Zeilen; der Import ist auf höchstens #{max} ausgelegt."}}
    ]

    for {conn, locale} <- [{conn, 0}, {german(conn), 1}] do
      view = open(conn, "/imports")

      for {name, file, body, sentences} <- files do
        upload(view, file, body)
        assert {name, text(view, ".alert-error[role=alert]")} == {name, elem(sentences, locale)}
        assert has_element?(view, "form#pp-import-form.import-drop-zone"), name
        assert {name, PreviewStore.get(key)} == {name, nil}
      end

      upload(view, "sound.json", json([deposit("Giro", "1.00", "2024-01-15")]))
      assert has_element?(view, "form#pp-import-apply")
      refute has_element?(view, ".alert-error")
      view |> element("#pp-import-discard") |> render_click()
    end
  end

  # User story (E25 S5, F33):
  # As the operator importing an export whose security entries are incomplete,
  # I want the preview to show them, survive a reload and be discardable,
  # so that one odd entry never locks me out of the Imports page.
  #
  # Acceptance criteria:
  # - A security with only a WKN or a ticker previews, counted once; one that
  #   names nothing is a parser warning and no entry.
  # - The parked preview remounts, and "Discard" returns to the drop zone and
  #   removes it.
  test "partial security references preview, remount and discard", %{conn: conn} do
    {conn, key} = session(conn)

    bought =
      &purchase({"Test-Depot", "Test-Cash"}, Map.put(&1, "currency", "EUR"), {"5", "500.00"}, &2)

    export =
      json([
        bought.(%{"wkn" => "WORLD1"}, "2024-04-01"),
        bought.(%{"ticker" => "SYN"}, "2024-04-01"),
        bought.(%{}, "2024-04-01")
      ])

    upload(open(conn, "/imports"), "partial.json", export)
    assert PreviewStore.get(key) != nil
    view = open(conn, "/imports")

    assert text(view, @warnings <> " pre") ==
             "Entry 3: security without a name and without an ISIN — entry not imported"

    assert texts(view, ".import-stat-card") ==
             ["Entries 2", "Securities 2", "Cash accounts 1", "Depots 1", "Warnings 1"]

    view |> element("#pp-import-discard") |> render_click()
    assert has_element?(view, "form#pp-import-form.import-drop-zone")
    assert PreviewStore.get(key) == nil
  end

  # User story (#1140; board ux-design-2026-11-03-sprint23-i1 ③):
  # As the operator reviewing an imperfect import,
  # I want the rows it leaves out in one note I can scroll and copy, cut to
  # two lines with the copy button in view,
  # so that the mapping stays near the top and I can keep the rows beside my
  # source file.
  #
  # Acceptance criteria:
  # - One `attention` note, clamped: the heading and the rows in its text, the
  #   copy button in its actions. A labelled region, never a live one, whose
  #   rows a keyboard can scroll; a card counts them.
  # - The button copies the rows as they read.
  test "the rows a file leaves out stand in one note to copy", %{conn: conn} do
    row = ~s|Entry 1: unknown PP transaction type "MYSTERY_KIND"|
    view = open(conn, "/imports")
    upload(view, "unknown_kind.json", fixture!("unknown_kind.json"))

    note =
      @warnings <>
        ".data-note--attention.data-note--clamped[role='region']" <>
        "[aria-labelledby='parser-warnings-title']:not([aria-live])"

    assert text(view, note <> " .data-note__word") == "Attention"
    assert has_element?(view, note <> " .data-note__icon[aria-hidden='true'] svg")
    assert text(view, note <> " .data-note__text h3#parser-warnings-title") == "Parser warnings"
    assert text(view, note <> " .data-note__text pre[tabindex='0']") == row
    assert text(view, ".import-stat-card.warning") == "Warnings 1"

    view |> element(note <> " .data-note__actions #copy-parser-warnings") |> render_click()
    assert_push_event(view, "copy-to-clipboard", %{text: ^row})
  end

  # User story (#1044, #1128):
  # As a German-speaking operator importing a CSV with one transfer whose
  # Gegenkonto is blank,
  # I want the preview to name that row as my spreadsheet numbers it, and the
  # rest of the file to import,
  # so that one incomplete row neither blocks nor fails the whole file.
  test "a CSV transfer without a counter account is named in German, the rest imports", %{
    conn: conn
  } do
    portfolio!("PP Import Target")
    view = open(german(conn), "/imports")

    upload(
      view,
      "export.csv",
      csv([
        "2025-01-02 00:00:00;Einlage;;;;100,00;;;100,00;Giro;;;",
        "2025-01-06 00:00:00;Zinsen;;;;1,50;;;1,50;Tagesgeld;;;",
        "2025-01-07 10:00:00;Umbuchung (Ausgang);;;;50,00;;;50,00;Giro;Tagesgeld;;",
        "2025-01-08 10:00:00;Umbuchung (Ausgang);;;;75,00;;;75,00;Giro;;;"
      ])
    )

    # The page's "Vorschau", not the Overview's "Übersicht".
    assert text(view, ".workspace-section > h2") == "Vorschau"
    assert text(view, @warnings <> " .data-note__word") == "Achtung"
    assert text(view, @warnings <> " h3") == "Parser-Warnungen"

    assert text(view, @warnings <> " pre") ==
             "Zeile 5: Umbuchung ohne Gegenkonto — Zeile nicht übernommen"

    assert text(view, ".import-stat-card.warning") == "Warnungen 1"

    assert confirm(view) =~ "Import abgeschlossen"

    assert Enum.sort(Enum.map(Ledger.list_transactions(), &Date.to_iso8601(&1.date))) ==
             ["2025-01-02", "2025-01-06", "2025-01-07"]
  end

  # User story (#1219):
  # As the operator dropping an export again after I booked its refused
  # purchase by hand, as its warning told me,
  # I want the warning to say that it is booked and to name that booking,
  # so that I do not book the purchase a second time.
  #
  # Acceptance criteria:
  # - The refused purchase names the booking by hand instead of its remedy, in
  #   German and in English; the refused delivery nobody booked keeps its own.
  # - A second equal booking by hand: both are named and neither is chosen.
  test "a refused row that is booked names the booking instead of its remedy", %{conn: conn} do
    world = base_world(cash_name: "Test-Cash", depot_name: "Test-Depot")
    arbolia = %{"name" => "Arbolia Inc.", "isin" => "DE000ACME016", "currency" => "EUR"}
    security = create_security!(name: "Arbolia Inc.", isin: "DE000ACME016", ticker: nil)
    unit = &%{"type" => &1, "amount" => num(&2)}

    export =
      json([
        deposit("Test-Cash", "2000.00", "2026-02-02"),
        purchase({"Test-Depot", "Test-Cash"}, arbolia, {"10", "1003.00"}, "2026-03-03", %{
          "units" => [unit.("FEE", "5.00"), unit.("FEE", "-2.00")]
        }),
        purchase({"Test-Depot", nil}, arbolia, {"4", "999.60"}, "2026-03-04", %{
          "type" => "INBOUND_DELIVERY",
          "units" => [unit.("TAX", "-0.40")]
        })
      ])

    by_hand! = fn ->
      buy!(world, security, date: ~D[2026-03-03], quantity: "10", price: "100.00", fees: "3.00")
    end

    warnings = fn conn ->
      view = open(conn, "/imports")
      upload(view, "again.json", export)
      text(view, @warnings <> " pre")
    end

    booked =
      "Kauf vom 03.03.2026, Arbolia Inc., 10 Stück, -1.003,00 EUR auf Test-Cash, von Hand erfasst"

    refused =
      "Eintrag 2: Buchung mit einer negativen Gebühr (-2,00): Eine Gebührenerstattung bucht " <>
        "der Import noch nicht — "

    unbooked =
      " Eintrag 3: Einlieferung mit Steuererstattung 0,40: Eine Einlieferung bewegt kein Geld, " <>
        "die Erstattung hätte kein Konto — Eintrag nicht übernommen. Die Einlieferung ohne sie " <>
        "von Hand buchen; ist Geld geflossen, das als eigene Steuererstattung."

    by_hand!.()

    assert warnings.(german(conn)) ==
             refused <>
               "bereits gebucht: #{booked}. Die Buchung nicht noch einmal erfassen." <> unbooked

    assert warnings.(conn) =~
             "Entry 2: booking with a negative fee (-2.00): the import does not book a fee " <>
               "refund yet — already booked: Buy of 2026-03-03, Arbolia Inc., 10 shares, " <>
               "-1,003.00 EUR on Test-Cash, entered by hand. Do not enter the booking again. " <>
               "Entry 3:"

    by_hand!.()

    assert warnings.(german(conn)) ==
             refused <>
               "2 gespeicherte Buchungen passen: #{booked}; #{booked}. " <>
               "Die Buchung nicht noch einmal erfassen." <> unbooked
  end

  # One browser session, and the key its preview is parked under for its later
  # visits.
  defp session(conn) do
    token = "CCCCCCCCCCCCCCCCCCCCCCCC"
    key = PreviewStore.key_for(token)
    on_exit(fn -> PreviewStore.delete(key) end)
    {init_test_session(conn, %{"_csrf_token" => token}), key}
  end
end
