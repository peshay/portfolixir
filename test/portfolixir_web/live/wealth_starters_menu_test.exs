defmodule PortfolixirWeb.WealthStartersMenuTest do
  # Sprint 32 W5 (plan W5; ADR-0062's amendment of 2026-11-25, points 5 and
  # 7; board ux-design-2026-11-25-sprint32/02 ①): the starters of Wealth's
  # tabs stand in the menu after „Überblick“, and Wealth's tab bar leads
  # each tab that became a starter to its dashboard; the page itself stays
  # under „Entdecken“, the full view and the home of the tabs not passed.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import PortfolixirWeb.PageHelpers, only: [open: 2]
  import PortfolixirWeb.PreferenceCookieHelpers
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.Predictions
  alias Portfolixir.Tax

  # The page at `path` once its loads have landed: a test's pages share its
  # one database connection, and the next page's queries would wait for it
  # behind this one's until the pool drops them.
  defp page(conn, path), do: conn |> german() |> open(path) |> render()

  defp texts(doc, selector),
    do: doc |> Floki.find(selector) |> Enum.map(&(&1 |> Floki.text() |> String.trim()))

  defp menu(doc), do: texts(doc, ".nav-group--dashboards .nav-label")

  # An instance from before this release: its copy of „Überblick“, then a
  # dashboard of the operator's own; the boot counts „Überblick“.
  defp upgraded! do
    {:ok, overview} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})
    {:ok, mine} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Mein Krypto"})
    {overview, mine}
  end

  # User story:
  # As the operator updating to the release that brings Wealth's tabs as
  # dashboards,
  # I want them in the menu right after „Überblick“, before the dashboards
  # I made myself,
  # so that the menu reads like the tabs I know, as board 02 ① draws it.
  #
  # Acceptance criteria:
  # - After the boot's run on an instance that holds „Überblick“ and
  #   „Mein Krypto“, the menu lists Überblick, Bestände, Allokation & Ziele,
  #   Snapshots, Risiko, Steuern, Prognosen, Cashflow, Mein Krypto, then
  #   „Neues Dashboard“; the API's list is in the same order.
  # - „Vermögen“ stays under „Entdecken“.
  test "the starters follow „Überblick“ in the menu, before the operator's own", %{conn: conn} do
    base_world()
    upgraded!()

    assert {:ok,
            %{
              stored: ~w(holdings allocation_targets snapshots risk taxes predictions cashflow),
              counted: ["overview"]
            }} =
             Starters.seed()

    html = page(conn, "/")
    doc = Floki.parse_document!(html)

    assert menu(doc) ==
             [
               "Überblick",
               "Bestände",
               "Allokation & Ziele",
               "Snapshots",
               "Risiko",
               "Steuern",
               "Prognosen",
               "Cashflow",
               "Mein Krypto",
               "Neues Dashboard"
             ]

    assert Enum.map(Dashboards.list_dashboards(), & &1.template_key) ==
             [
               "overview",
               "holdings",
               "allocation_targets",
               "snapshots",
               "risk",
               "taxes",
               "predictions",
               "cashflow",
               nil
             ]

    assert texts(doc, ".nav-group--discover #nav-portfolio .nav-label") == ["Vermögen"]
  end

  # User story:
  # As the operator on Wealth's page,
  # I want the tabs that became dashboards to open those dashboards, and
  # the others their pages,
  # so that one click leads to the screen I keep and change.
  #
  # Acceptance criteria:
  # - With the starters stored, Bestände, Allokation & Ziele, Snapshots,
  #   Risiko, Steuer and Prognosen (Sprint 42 T3, P2) lead to their
  #   dashboards, on Wealth and on the tabs' pages; Cashflow to its page,
  #   which still holds the form for the exchange rates.
  # - Without a stored starter (a fresh instance shows the template), every
  #   tab leads to its page, as before.
  test "Wealth's tab bar leads each passed tab to its dashboard", %{conn: conn} do
    # A booking: with none, „Steuern“ and „Prognosen“ lead to their pages
    # (the test below).
    base_world() |> deposit!("100.00", Date.utc_today())

    fresh = page(conn, "/portfolio")

    assert fresh |> Floki.parse_document!() |> Floki.find("#area-tabs a") |> Enum.map(&href/1) ==
             ~w(/portfolio /portfolio?tab=allocation /cashflow /snapshots /tax /risk /predictions)

    {:ok, _report} = Starters.seed()
    ids = Map.new(Dashboards.list_dashboards(), &{&1.template_key, &1.id})

    for path <- ["/portfolio", "/snapshots", "/risk", "/tax", "/predictions"] do
      html = page(conn, path)

      assert html |> Floki.parse_document!() |> Floki.find("#area-tabs a") |> Enum.map(&href/1) ==
               [
                 "/dashboards/#{ids["holdings"]}",
                 "/dashboards/#{ids["allocation_targets"]}",
                 "/cashflow",
                 "/dashboards/#{ids["snapshots"]}",
                 "/dashboards/#{ids["taxes"]}",
                 "/dashboards/#{ids["risk"]}",
                 "/dashboards/#{ids["predictions"]}"
               ],
             path
    end
  end

  # User story (Sprint 42 closing act, lens 2 F2):
  # As the operator who records tax statements and predictions before any
  # booking,
  # I want Wealth's tabs „Steuern“ and „Prognosen“ to show them,
  # so that a tab does not open a dashboard that hides what its page shows.
  #
  # Acceptance criteria:
  # - With the starters stored, a tax statement and a prediction on a
  #   catalogue security, and no booking, the tab „Steuern“ leads to a
  #   screen that names the statement's institution, and „Prognosen“ to
  #   one that lists the prediction; neither shows the dashboard's wizard
  #   (its count cards).
  # - Every other tab leads to its page as well: a dashboard draws only
  #   the wizard while the ledger holds no booking, and „Risiko“'s page
  #   shows rules that need none.
  # - Once a booking is recorded, a new visit leads the tabs to the
  #   dashboards again.
  test "with no booking, „Steuern“ and „Prognosen“ show what their pages hold", %{conn: conn} do
    base_world()

    {:ok, _statement} =
      Tax.create_snapshot(
        Actor.owner_ui(),
        %{
          institution: "Starter Bank",
          holder: "Owner",
          # The year the page opens on, the last.
          tax_year: Date.utc_today().year - 1,
          as_of: Date.new!(Date.utc_today().year - 1, 12, 31),
          taxable_income: Decimal.new("1200.00"),
          allowance_granted: Decimal.new("1000.00"),
          allowance_used: Decimal.new("1000.00")
        }
      )

    security = create_security!(name: "Synthetic Gearworks AG", ticker: nil, currency: "EUR")

    {:ok, prediction} =
      Predictions.create_prediction(Actor.owner_ui(), %{
        "security_id" => security.id,
        "direction" => "outperform",
        "probability" => "0.70",
        "benchmark" => "rate:0",
        "resolves_on" => Date.to_iso8601(Date.add(Date.utc_today(), 30))
      })

    {:ok, _report} = Starters.seed()
    ids = Map.new(Dashboards.list_dashboards(), &{&1.template_key, &1.id})

    html = page(conn, "/portfolio")
    tabs = html |> Floki.parse_document!() |> Floki.find("#area-tabs a")
    tab = fn label -> Enum.find(tabs, &(Floki.text(&1) =~ label)) |> href() end

    assert Enum.map(tabs, &href/1) ==
             ~w(/portfolio /portfolio?tab=allocation /cashflow /snapshots /tax /risk /predictions)

    taxes = page(conn, tab.("Steuern"))
    refute taxes =~ "dashboard-transactions-count"
    assert taxes =~ "Starter Bank"

    predictions = page(conn, tab.("Prognosen"))
    refute predictions =~ "dashboard-transactions-count"

    assert predictions
           |> Floki.parse_document!()
           |> Floki.find("[data-role='prediction-row'][data-prediction-id='#{prediction.id}']") !=
             []

    base_world(name: "Booked") |> deposit!("100.00", Date.utc_today())
    html = page(conn, "/tax")
    hrefs = html |> Floki.parse_document!() |> Floki.find("#area-tabs a") |> Enum.map(&href/1)
    assert "/dashboards/#{ids["taxes"]}" in hrefs
    assert "/dashboards/#{ids["predictions"]}" in hrefs
  end

  defp href(link), do: link |> Floki.attribute("href") |> hd()
end
