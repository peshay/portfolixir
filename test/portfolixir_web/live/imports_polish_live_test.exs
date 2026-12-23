defmodule PortfolixirWeb.ImportsPolishLiveTest do
  # Three lines of the Imports polish list (#1355) that Sprint 23's Lane I
  # page story fixes: #1327 (a hand-made plural on the done page), #1267 (an
  # unsupported version string printed at any length) and the parsers' bare
  # date atoms shown as a row error. The preview store is shared state, so
  # this module runs alone. Every name, amount and identifier is synthetic.
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.PPExport, only: [csv: 1, deposit: 3, json: 1, purchase: 4]
  import PortfolixirWeb.ImportsPage, only: [confirm: 2, upload: 3]
  import PortfolixirWeb.PageHelpers, only: [text: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Imports.PreviewStore
  alias Portfolixir.Portfolios

  @session_token "DDDDDDDDDDDDDDDDDDDDDDDD"

  setup %{conn: conn} do
    {:ok, _portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "PP Import Target",
        base_currency_code: "EUR"
      })

    on_exit(fn -> PreviewStore.delete(PreviewStore.key_for(@session_token)) end)

    %{
      conn:
        conn
        |> init_test_session(%{"_csrf_token" => @session_token})
        |> put_req_header("accept-language", "de-DE,de;q=0.9")
    }
  end

  # A second drop in the same session starts from a fresh page: the first
  # preview is parked for the session, and a remount would restore it.
  defp fresh(conn) do
    PreviewStore.delete(PreviewStore.key_for(@session_token))
    {:ok, view, _html} = live(conn, "/imports")
    view
  end

  # User story (#1327):
  # As the operator who mapped one security by hand,
  # I want the done page to say so in its grammatical number,
  # so that "1 Wertpapiere wurden" does not read as a slip.
  #
  # Acceptance criteria:
  # - One security mapped by hand reads „1 Wertpapier wurde manuell
  #   zugeordnet.“ (English "1 security was mapped manually.").
  test "the done page counts one hand-mapped security in the singular (#1327)",
       %{conn: conn} do
    {:ok, target} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Harborline Freight Inc",
        isin: "US0000HRB017",
        currency_code: "EUR"
      })

    freight = %{"name" => "Harborline Freight", "currency" => "EUR"}

    export =
      json([
        deposit("Test-Cash", "2000.00", "2026-01-02"),
        purchase({"Depot Muster", "Test-Cash"}, freight, {"10", "100.00"}, "2026-01-15")
      ])

    {:ok, preview} = Imports.parse_portfolio_performance(export, filename: "one.json")
    [res] = Imports.resolve_securities(preview).resolutions

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "one.json", export)

    choice = %{"security" => %{res.key => %{"choice" => "existing:#{target.id}"}}}
    view |> element("form#pp-import-apply") |> render_change(choice)
    confirm(view, choice)

    assert text(view, "[data-role='security-overrides']") ==
             "1 Wertpapier wurde manuell zugeordnet."
  end

  # User story (#1267):
  # As the operator dropping a JSON file whose version is a long string,
  # I want the file error to name it shortened, as the row messages do,
  # so that the error band does not fill with the file's text.
  #
  # Acceptance criteria:
  # - A version string past 40 characters is cut at 40 and the cut marked
  #   "…"; a short one is named whole.
  test "an unsupported version string is named shortened (#1267)", %{conn: conn} do
    long = String.duplicate("v", 41) <> String.duplicate("x", 500)

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "long.json", ~s({"version": "#{long}", "transactions": []}))

    assert text(view, ".alert-error[role=alert]") =~
             "Nicht unterstützte PP-JSON-Version: " <> String.duplicate("v", 40) <> "…"

    # The 41st "v" and the run of "x" after it: long enough that the page's
    # random session tokens cannot contain it by chance, as "vx" could.
    refute render(view) =~ "v" <> String.duplicate("x", 9)
  end

  # User story (#1355's parse_date line, found on #1367):
  # As the operator whose export holds a row without a readable date,
  # I want the row's warning to say what is wrong in words,
  # so that I can fix the row, rather than read ":invalid_format".
  #
  # Acceptance criteria:
  # - JSON v1: a date that is not YYYY-MM-DD reads „Datum „15.01.2026“ nicht
  #   lesbar: JJJJ-MM-TT angeben — Eintrag nicht übernommen“; a missing date
  #   reads „kein Datum — Eintrag nicht übernommen“ (a JSON row is an entry).
  # - CSV: a `Datum` whose date is not YYYY-MM-DD reads the same; a blank one
  #   reads „kein Datum — Zeile nicht übernommen“.
  # - No warning carries an inspected atom.
  test "a row's unreadable or missing date is a sentence, not an atom", %{conn: conn} do
    rows = [
      deposit("Test-Cash", "100.00", "2026-01-02"),
      deposit("Test-Cash", "100.00", "15.01.2026"),
      Map.delete(deposit("Test-Cash", "100.00", "2026-01-03"), "date")
    ]

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "dates.json", json(rows))

    # A JSON file's rows are entries, so the page says "Eintrag" (#1179).
    assert text(view, "#parser-warnings-box pre") ==
             "Eintrag 2: Datum „15.01.2026“ nicht lesbar: JJJJ-MM-TT angeben — " <>
               "Eintrag nicht übernommen Eintrag 3: kein Datum — Eintrag nicht übernommen"

    export =
      csv([
        "2026-01-02 00:00:00;Einlage;;;;100,00;;;100,00;Test-Cash;;;",
        "15.01.2026 00:00:00;Einlage;;;;100,00;;;100,00;Test-Cash;;;",
        ";Einlage;;;;100,00;;;100,00;Test-Cash;;;"
      ])

    view = fresh(conn)
    upload(view, "dates.csv", export)

    warnings = text(view, "#parser-warnings-box pre")

    assert warnings =~
             "Datum „15.01.2026“ nicht lesbar: JJJJ-MM-TT angeben — Zeile nicht übernommen"

    assert warnings =~ "kein Datum — Zeile nicht übernommen"
    refute warnings =~ ~r/:\w+_\w+/
  end
end
