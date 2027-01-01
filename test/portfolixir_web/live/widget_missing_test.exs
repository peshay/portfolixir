defmodule PortfolixirWeb.WidgetMissingTest do
  # A widget with nothing to show says what is missing and leads to where it is
  # entered (`PortfolixirWeb.Dashboard.Missing`; ADR-0062's third amendment of
  # 2027-01-01, point 5; board 02 ③; Sprint 46 V7), in the preview and on a
  # dashboard alike.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable`); every module that creates one
  # joins this group.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.DashboardEditHelpers, only: [press: 2, stored: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, settle: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Dashboard.PreviewLive

  # The kinds that read a dividend, a sale, a holding …, on a ledger of one
  # deposit: what each says, and where it leads (nil: nowhere on a screen).
  @missing %{
    # The list where a tree is made, while there is none to plan on.
    "off_target" => {"No target weights set yet.", "/classifications"},
    "movers" => {"No holdings in this view.", "/transactions"},
    "bitcoin_cycle" => {"No security shows the cycle view yet.", "/securities"},
    "sale_review" => {"No closed sales booked yet.", "/transactions"},
    "distance_to_high" => {"No security held in this view.", "/transactions"},
    "crash_chart" =>
      {"No crash benchmark chosen: the windows are detected on its closes.", "/risk#risk-crashes"},
    "dips" =>
      {"No crash benchmark chosen: the windows are detected on its closes.", "/risk#risk-crashes"},
    "snapshot_comparison" => {"No snapshots yet.", "/snapshots?form=new"},
    "top_holdings" => {"No valued position in this view.", "/transactions"},
    "concentration" => {"No valued position in this view.", "/transactions"},
    "asset_class_limits" =>
      {"No cap configured — there is nothing to exceed.", "/risk?view=total"},
    "data_notes" =>
      {"There is no note right now. The widget stands on the dashboard only while there is one.",
       nil},
    "positions" => {"No holdings yet", "/transactions"},
    "income" => {"No dividends or interest booked yet.", "/transactions"},
    "costs" => {"No fees or taxes booked yet.", "/transactions"},
    "realized_gains" => {"No closed sales booked yet.", "/transactions"},
    "sale_hindsight" => {"No sale booked yet.", "/transactions"}
  }

  @note "[data-role='widget-missing']"

  defp preview(conn, kind, size) do
    look = %{kind: kind, size: size, scope: nil, period: Widgets.default_period()}
    session = PreviewLive.session(look, %{locale: "en"})
    {:ok, view, _html} = live_isolated(conn, PreviewLive, session: session)
    view |> settle() |> document()
  end

  defp every_size,
    do: for(kind <- Widgets.kinds(), size <- kind.sizes -- ["full"], do: {kind, size})

  # User story (Sprint 46 V7):
  # As the operator looking at a widget my instance has nothing for yet,
  # I want it to say what is missing and take me to where I enter it,
  # so that an empty picture is a next step and not a riddle.
  #
  # Acceptance criteria:
  # - Each kind that finds nothing says so in its own words, in every size,
  #   with a link to the screen that holds what is missing.
  # - No widget is left without a word: each says more than its title and its
  #   ⓘ, even „Data notes“, which a dashboard leaves out while it has none.
  # - The same widget on a dashboard says the same.
  test "a widget that finds nothing says what is missing, with the way there", %{conn: conn} do
    world = base_world()
    deposit!(world, "1000", ~D[2026-01-02])

    for {kind, size} <- every_size() do
      shown = preview(conn, kind.key, size)
      assert Floki.find(shown, "section[data-widget-kind='#{kind.key}']") != [], kind.key

      said =
        for note <- Floki.find(shown, @note) do
          {text(note, "span"), note |> Floki.find("a") |> Floki.attribute("href")}
        end

      expected =
        case @missing[kind.key] do
          nil -> []
          {what, nil} -> [{what, []}]
          {what, path} -> [{what, [path]}]
        end

      assert {kind.key, size, said} == {kind.key, size, expected}
    end

    # A statement is missing for the year, and the budget is drawn all the same.
    budget = Floki.find(preview(conn, "tax_budget", "row"), "[data-role='budget-basis']")
    assert text(budget) =~ "No statement recorded for this year."
    assert [path] = budget |> Floki.find("a") |> Floki.attribute("href")
    assert path =~ ~r"^/tax\?form=statement&"

    board = dashboard!("Empty", stacked([{"income", "row"}, {"off_target", "L"}]))
    page = conn |> open("/dashboards/#{board.id}") |> document()

    assert texts(page, "#{@note} span") ==
             ["No dividends or interest booked yet.", "No target weights set yet."]
  end

  # Acceptance criteria:
  # - What no screen takes in is said with where it does come from.
  test "what only the API takes in is said so", %{conn: conn} do
    deposit!(base_world(), "1000", ~D[2026-01-02])
    over_the_api = "recorded over the API or MCP."

    for {kind, size} <- [{"due", "S"}, {"due", "M"}, {"prediction_list", "row"}],
        do: assert(conn |> preview(kind, size) |> text() =~ over_the_api, kind)
  end

  # Acceptance criteria:
  # - A section says the same on its own screen, letter for letter; there the
  #   own rules stand on the page itself, so the link leads to them.
  test "the risk page says the same of its caps as the widget", %{conn: conn} do
    world = base_world()
    deposit!(world, "1000", ~D[2026-01-02])
    security = create_security!(name: "First fund")
    put_quotes!(security, [{~D[2026-01-02], "10"}])
    buy!(world, security, quantity: "10", price: "10", date: ~D[2026-01-03])

    page = conn |> open("/risk") |> document()
    here = Floki.find(page, "[data-role='risk-caps'] #{@note}")
    assert text(here) =~ "A line that stays is an own rule."
    assert text(here) == conn |> preview("asset_class_limits", "row") |> text(@note)
    assert [link] = here |> Floki.find("a") |> Floki.attribute("href")
    assert Floki.find(page, link) != []
  end

  # User story:
  # As the operator who has booked nothing yet,
  # I want to see what the widgets are and hear why none has a figure,
  # so that I can put a dashboard together before the first import.
  #
  # Acceptance criteria:
  # - Without a booking a dashboard draws its first steps and no widget; the
  #   preview of every kind says so, and links the import and the bookings.
  # - Adding still works, and is stored with „Done“.
  # - With the first booking the widget is drawn.
  test "without a booking the preview says so, and adding still works", %{conn: conn} do
    for {kind, size} <- every_size() do
      shown = preview(conn, kind.key, size)
      assert text(shown, "#{@note} span") =~ "There is no booking yet.", kind.key

      assert shown |> Floki.find("#{@note} a") |> Floki.attribute("href") ==
               ["/imports", "/transactions"]

      assert Floki.find(shown, ".section-skeleton, [aria-busy='true']") == [], kind.key
    end

    board = dashboard!("Early", [])
    view = open(conn, "/dashboards/#{board.id}?edit=catalogue")
    view |> element("#widget-add-kind-total_value") |> render_click()
    press(view, "add-widget")
    assert text(view, "#widget-add-status") =~ "Total value added at column 1, row 1"
    press(view, "add-close")
    press(view, "edit-done")
    assert [%{"kind" => "total_value"}] = stored(board).layout

    world = base_world()
    deposit!(world, "1000", ~D[2026-01-02])
    security = create_security!(name: "First fund")
    put_quotes!(security, [{~D[2026-01-02], "10"}])
    buy!(world, security, quantity: "10", price: "10", date: ~D[2026-01-03])
    shown = preview(conn, "positions", "row")
    assert Floki.find(shown, @note) == []
    assert attribute(shown, "section", "data-widget-kind") == "positions"
  end
end
