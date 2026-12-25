defmodule PortfolixirWeb.ImportsPolishLiveTest do
  # Two lines of the Imports polish list (#1355) that Sprint 23's Lane I
  # page story fixes: #1327 (a hand-made plural on the done page) and #1267
  # (an unsupported version string printed at any length). The preview store
  # is shared state, so this module runs alone. Every name, amount and
  # identifier is synthetic.
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.PPExport, only: [deposit: 3, json: 1, purchase: 4]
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
end
