defmodule PortfolixirWeb.StartersMenuTest do
  # The starters in the menu and the way between them and the pages of forms
  # (ADR-0062's amendment of 2026-11-25, points 5 and 7, and its second of
  # 2027-01-01, points 4 and 7; #1620): „Bestände“, „Allokation & Ziele“ and
  # the others stand after „Überblick“, and each page of forms links back to
  # the dashboard whose widgets lead to it.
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
  # As the operator updating to the release that brings my screens as
  # dashboards,
  # I want them in the menu right after „Überblick“, before the dashboards
  # I made myself,
  # so that the menu reads like the screens I know, as board 02 ① draws it.
  #
  # Acceptance criteria:
  # - After the boot's run on an instance that holds „Überblick“ and
  #   „Mein Krypto“, the menu lists Überblick, Bestände, Allokation & Ziele,
  #   Snapshots, Risiko, Steuern, Prognosen, Cashflow, Mein Krypto, then
  #   „Neues Dashboard“; the API's list is in the same order.
  # - „Entdecken“ holds no entry „Vermögen“: the page is gone.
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

    assert ["Wertpapiere" | _others] = discover = texts(doc, ".nav-group--discover .nav-label")
    refute "Vermögen" in discover
  end

  # User story (#1620):
  # As the operator on a page of forms,
  # I want a link back to the dashboard whose widgets led me there,
  # so that a correction is one click away from the figures it changes.
  #
  # Acceptance criteria:
  # - With the starters stored, /snapshots, /risk, /tax and /predictions each
  #   link the dashboard that came from its template, by the name it carries
  #   now, and the menu marks that dashboard.
  # - Risk's link keeps the view Risk shows; the other pages read no view.
  # - Without one, no page shows the link, and the menu marks „Alle Widgets“.
  # - No page draws the tab bar of the area that is gone.
  test "a page of forms leads back to its dashboard", %{conn: conn} do
    base_world() |> deposit!("100.00", Date.utc_today())

    pages = %{
      "/snapshots" => "snapshots",
      "/risk" => "risk",
      "/tax" => "taxes",
      "/predictions" => "predictions"
    }

    for {path, _template} <- pages do
      doc = conn |> page(path) |> Floki.parse_document!()
      assert {path, Floki.find(doc, "[data-role='dashboard-back'], #area-tabs")} == {path, []}
      assert {path, current(doc)} == {path, ["/widgets"]}
    end

    {:ok, _report} = Starters.seed()
    stored = Map.new(Dashboards.list_dashboards(), &{&1.template_key, &1})

    {:ok, _named} =
      Dashboards.rename_dashboard(Actor.owner_ui(), stored["risk"].id, "Mein Risiko")

    names = %{
      "snapshots" => "Snapshots",
      "risk" => "Mein Risiko",
      "taxes" => "Steuern",
      "predictions" => "Prognosen"
    }

    for {path, template} <- pages do
      doc = conn |> page(path) |> Floki.parse_document!()
      address = "/dashboards/#{stored[template].id}"
      link = Floki.find(doc, "a[data-role='dashboard-back']")

      back = if path == "/risk", do: address <> "?scope=total", else: address
      assert {path, Enum.map(link, &href/1)} == {path, [back]}

      assert {path, Floki.text(link)} == {path, "←Dashboard #{names[template]}"}

      assert {path, current(doc)} == {path, [address]}
      assert Floki.find(doc, "#area-tabs") == []
    end

    view = view!("Kern", :all)
    doc = conn |> page("/risk?view=#{view.id}") |> Floki.parse_document!()

    assert doc |> Floki.find("a[data-role='dashboard-back']") |> Enum.map(&href/1) ==
             ["/dashboards/#{stored["risk"].id}?scope=#{view.id}"]
  end

  defp current(doc),
    do: doc |> Floki.find(".nav-group a[aria-current='page']") |> Enum.map(&href/1) |> Enum.uniq()

  # User story (Sprint 42 closing act, lens 2 F2; #1620):
  # As the operator who records tax statements, predictions and rules before
  # any booking,
  # I want the dashboards, which show the first steps alone until then, to
  # say where they are,
  # so that what I recorded is not out of reach.
  #
  # Acceptance criteria:
  # - With no booking, a dashboard links /tax, /predictions and /risk, and
  #   the first two show what is recorded there.
  # - Once a booking is recorded, the dashboard shows its widgets and the
  #   line is gone.
  test "with no booking, a dashboard leads to what needs none", %{conn: conn} do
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
    taxes = Enum.find(Dashboards.list_dashboards(), &(&1.template_key == "taxes"))

    links = fn ->
      conn
      |> page("/dashboards/#{taxes.id}")
      |> Floki.parse_document!()
      |> Floki.find("[data-role='without-bookings'] a")
      |> Enum.map(&{href(&1), &1 |> Floki.text() |> String.trim()})
    end

    assert links.() == [
             {"/tax", "Steuerabrechnungen"},
             {"/predictions", "Prognosen"},
             {"/risk", "Eigene Regeln"}
           ]

    assert page(conn, "/tax") =~ "Starter Bank"

    assert conn
           |> page("/predictions")
           |> Floki.parse_document!()
           |> Floki.find("[data-role='prediction-row'][data-prediction-id='#{prediction.id}']") !=
             []

    base_world(name: "Booked") |> deposit!("100.00", Date.utc_today())
    assert links.() == []
  end

  # User story (#337, #1620):
  # As a new operator, whose instance stored the starter dashboards when it
  # started,
  # I want each of them to say what to create first,
  # so that I am not met by four zeros now that „Vermögen“, which said so, is
  # gone.
  #
  # Acceptance criteria:
  # - Without a depot the first steps stand on „/“ and on every starter, the
  #   first one leading to the accounts.
  # - Once a depot and its cash account exist, they are gone, before anything
  #   is booked.
  test "without a depot every starter says what to create first", %{conn: conn} do
    {:ok, _report} = Starters.seed()
    pages = ["/" | Enum.map(Dashboards.list_dashboards(), &"/dashboards/#{&1.id}")]

    first_step = fn path ->
      conn
      |> page(path)
      |> Floki.parse_document!()
      |> Floki.find("#workflow-path li:first-child a")
      |> Enum.map(&href/1)
    end

    assert Enum.map(pages, first_step) == Enum.map(pages, fn _path -> ["/portfolios"] end)

    base_world(name: "Opened")
    assert Enum.flat_map(pages, first_step) == []
  end

  defp href(link), do: link |> Floki.attribute("href") |> hd()
end
