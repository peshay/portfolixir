defmodule PortfolixirWeb.DashboardAllocationStepsTest do
  # „Allokation“ on the starter „Allokation & Ziele“ (ADR-0022), step by step:
  # a category opened, the threshold, a slice tapped, the plan of the view, and
  # that no control acts on a hint. Each figure against its route, the switch
  # to „Positionen“, the sort and a tree deleted elsewhere are
  # dashboard_allocation_widgets_test.exs; what the section draws for an
  # allocation is test/portfolixir_web/dashboard/widgets/allocation_test.exs, a
  # plan's findings are dashboard_allocation_plan_test.exs, the figures
  # test/portfolixir/portfolios/allocation_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      buy!: 3,
      category!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      put_targets!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      controls: 1,
      document: 1,
      node!: 2,
      open: 2,
      text: 1,
      text: 2,
      texts: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Targets

  # 1,000 EUR, a plan of 100 % on the tree the page opens on:
  #
  #              value   actual  target  drift
  #   Core         500    50 %    49 %   +10 EUR,  +1 pp
  #   Satellite    400    40 %    30 %  +100 EUR, +10 pp
  #   Cash         100    10 %    21 %  −110 EUR
  defp strategy_world do
    world = base_world(name: "Strategy World", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", day(-10))

    tree = tree!("Strategy")
    core = category!(tree, "Core", color: "#2563eb")
    satellite = category!(tree, "Satellite", color: "#f97316")
    hold!(world, core, "Core ETF", "5")
    hold!(world, satellite, "Satellite ETF", "4")

    put_targets!(world, [{core, "0.49"}, {satellite, "0.30"}])
    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, "0.21")

    Map.merge(world, %{tree: tree, core: core, satellite: satellite})
  end

  defp hold!(world, category, name, quantity) do
    security = create_security!(name: name, ticker: nil)
    buy!(world, security, quantity: quantity, price: "100", date: day(-9))
    put_quote!(security, Clock.today(), "100")
    assign!(security, category)
    security
  end

  # -- reading and using the page ---------------------------------------------------

  defp starter(conn, query \\ ""),
    do: open(conn, starter_path!("allocation_targets") <> query)

  # The drift table's rows, each cell as it reads.
  defp rows(page) do
    for row <- page |> document() |> Floki.find(".drift-table tbody tr"), do: texts(row, "td")
  end

  defp names(page), do: Enum.map(rows(page), &hd/1)

  defp toggle(category),
    do: "button[data-role='toggle-positions'][phx-value-category-id='#{category.id}']"

  defp chip(pp), do: "[data-role='drift-chip'][phx-value-pp='#{pp}']"

  defp click(page, selector), do: page |> element(selector) |> render_click()

  # The tree the selector shows, and the mode pressed.
  defp selected(page) do
    {text(page, "#dashboard-allocation-allocation-classification option[selected]"),
     text(page, "[data-role^='allocation-mode-'][aria-pressed='true']")}
  end

  # User story (ADR-0022; issue #335; ADR-0023; UAT fix round):
  # As a local portfolio maintainer checking my plan once a week,
  # I want each category beside its target, the cash quote among them, and a
  # category's securities one click away, on its arrow or its name,
  # so that I read what is off and what a corrective trade would look like
  # without leaving the page.
  #
  # Acceptance criteria:
  # - The section opens on my own tree: value, actual weight, target and drift of
  #   every category and of the cash, the categories in their own colours.
  # - A category opens onto its securities, each with its share of the drift
  #   and an indicative trade, and closes again.
  test "the section shows the plan's rows, and a category opens onto its securities", %{
    conn: conn
  } do
    world = strategy_world()
    page = starter(conn)

    core = ["Core", "500.00", "50.0%", "49.0%", "10.00 EUR"]
    satellite = ["Satellite", "400.00", "40.0%", "30.0%", "100.00 EUR"]
    cash = ["Cash", "100.00", "10.0%", "21.0%", "−110.00 EUR"]
    closed = [["▸ " <> hd(core) | tl(core)], ["▸ " <> hd(satellite) | tl(satellite)], cash]

    assert selected(page) == {"Strategy", "Tree"}
    assert rows(page) == closed

    for {name, color} <- [{"Core", "#2563eb"}, {"Satellite", "#f97316"}, {"Cash", "#0ea5e9"}],
        do: assert(attribute(page, "path.sunburst-seg[data-label='#{name}']", "fill") == color)

    for opener <- [
          toggle(world.core),
          "td[phx-click='toggle_category_positions'][phx-value-category-id='#{world.core.id}']"
        ] do
      click(page, opener)

      assert rows(page) == [
               ["▾ " <> hd(core) | tl(core)],
               ["Core ETF", "500.00", "50.0%", "", "10.00 EUR Sell ≈ 0.10 units"]
               | tl(closed)
             ]

      click(page, opener)
      assert rows(page) == closed
    end
  end

  # User story (owner request, reconsolidation follow-up and UAT fix round):
  # As a local portfolio maintainer reading the allocation tree,
  # I want every category row to open and close its direct children, and one
  # toggle above the table for all of them,
  # so that the first look is the top-level bird's view and I can drill down
  # to any single position without scrolling through the whole tree.
  #
  # Acceptance criteria:
  # - At first only the top-level categories show. Opening one shows its
  #   subcategories, indented, and its own positions, no level more; its
  #   figures count theirs, and the chart gives them a ring of their own.
  # - The toggle reads "Expand all" while anything is closed and shows every
  #   level; then it reads "Collapse all" and leads back to the first look.
  test "the tree opens level by level, or all at once", %{conn: conn} do
    world = strategy_world()
    tech = category!(world.tree, "Core Tech", parent_id: world.core.id, color: "#10b981")
    hold!(world, tech, "Tech ETF", "1")

    page = starter(conn)
    all = "[data-role='toggle-all-categories']"

    # A parent's row carries its hint beside its name; the name is enough here.
    shown = fn -> page |> names() |> Enum.map(&String.replace(&1, ~r/ subcategories.*/, "")) end
    first_look = ["▸ Core", "▸ Satellite", "Cash"]

    assert shown.() == first_look
    assert page |> rows() |> hd() |> Enum.slice(1, 2) == ["600.00", "60.0%"]
    assert attribute(page, "path.sunburst-seg[data-label='Core Tech']", "fill") == "#10b981"
    assert text(page, all) == "Expand all"

    click(page, toggle(world.core))
    assert shown.() == ["▾ Core", "Core ETF", "▸ Core Tech", "▸ Satellite", "Cash"]

    assert attribute(page, "tr.is-child[data-role='allocation-category']", "data-name") ==
             "Core Tech"

    assert text(page, all) == "Expand all"

    click(page, all)

    assert shown.() ==
             ["▾ Core", "Core ETF", "▾ Core Tech", "Tech ETF", "▾ Satellite", "Satellite ETF"] ++
               ["Cash"]

    assert text(page, all) == "Collapse all"

    click(page, all)
    assert shown.() == first_look
    assert text(page, all) == "Expand all"
  end

  # User story (Sprint 7 closing act, two-way coverage for FR-37 #665):
  # As a local portfolio maintainer with a many-category plan,
  # I want the drift threshold my agent already has as `min_drift=` available
  # on the allocation table itself,
  # so that "what actually needs attention" is one click on the page rather
  # than a read I have to ask the agent for.
  #
  # Acceptance criteria:
  # - Picking a threshold keeps only the categories whose drift meets it,
  #   exactly reaching it included, and hides the rest along with their
  #   positions; picking it again lifts it.
  # - The active chip is marked by more than colour (UX-DR7) and by
  #   aria-pressed, and the table says how many of how many categories it is
  #   showing (UX-DR21), so a filtered read is never mistaken for the whole
  #   tree.
  test "a drift threshold filters the table and says so", %{conn: conn} do
    strategy_world()
    page = starter(conn)
    click(page, "[data-role='toggle-all-categories']")

    everything = ["▾ Core", "Core ETF", "▾ Satellite", "Satellite ETF", "Cash"]
    assert names(page) == everything
    assert text(page, "[data-role='drift-filter-summary']") == "Showing all 2 categories."

    click(page, chip("1"))
    assert names(page) == everything

    click(page, chip("5"))
    assert names(page) == ["▾ Satellite", "Satellite ETF", "Cash"]

    summary =
      "Showing 1 of 2 categories, those deviating by at least 5\u00A0pp. " <>
        "Cash and unassigned always show."

    assert text(page, "[data-role='drift-filter-summary']") == summary

    pressed = fn -> texts(page, "[data-role='drift-chip'].is-active[aria-pressed='true']") end
    assert pressed.() == ["≥ 5\u00A0pp"]
    assert length(texts(page, "[data-role='drift-chip'][aria-pressed='false']")) == 2

    click(page, chip("5"))
    assert names(page) == everything
    assert pressed.() == []
  end

  # User story (#1366, line 1; the owner's report of 2026-11-04; issue 793):
  # As the operator tapping the allocation sunburst on a phone,
  # I want a tapped slice named in the centre, and a tap on the centre,
  # outside the chart or on that slice again, and Escape, to bring the total
  # back,
  # so that I can read a slice without a pointer to hover, and one tapped
  # slice does not hold the centre until a reload.
  #
  # Acceptance criteria:
  # - A tapped slice stands in the centre with its amount and its target; a
  #   tap on another one moves the selection there.
  # - The slice again, the figure (the centre lets a tap through to it), a tap
  #   outside it and Escape each restore the total; another key does not.
  # - With nothing selected the figure listens for neither, so a tap elsewhere
  #   on the page sends no event.
  # The client's half is test/browser/sunburst_centre_return_test.exs.
  test "a tapped slice stands in the centre until it is let go", %{conn: conn} do
    strategy_world()
    page = starter(conn)

    slice = fn name -> element(page, "path.sunburst-seg[data-label='#{name}']") end
    figure = "[data-role='sunburst-figure']"
    centre = fn -> text(page, "[data-role='sunburst-centre']") end

    listens = fn ->
      for name <- ~w(phx-click-away phx-window-keydown phx-key), do: attribute(page, figure, name)
    end

    total = "Allocated 1,000.00 EUR 100.0%"
    assert centre.() == total
    assert listens.() == [nil, nil, nil]

    for let_go <- [
          fn -> render_click(slice.("Core")) end,
          fn -> page |> element(figure) |> render_click() end,
          # Outside the chart: the figure's click-away.
          fn -> render_click(page, "clear_segment", %{"item" => ""}) end,
          fn -> page |> element(figure) |> render_keydown(%{"key" => "Escape"}) end
        ] do
      render_click(slice.("Satellite"))
      assert centre.() =~ ~r/^Satellite 400\.00 EUR .*30\.0/
      render_click(slice.("Core"))
      assert centre.() =~ ~r/^Core 500\.00 EUR .*49\.0/

      assert listens.() == ["clear_segment", "clear_segment", "Escape"]
      page |> element(figure) |> render_keydown(%{"key" => "a"})
      assert centre.() =~ ~r/^Core/

      let_go.()
      assert centre.() == total
    end
  end

  # User story (ADR-0023, point 3):
  # As the operator reading what a corrective trade would look like,
  # I want nothing beside the hint that could carry it out,
  # so that a quantity I read never becomes a booking or an order.
  #
  # Acceptance criteria:
  # - With every row shown, a held position's hint, one not yet held and an
  #   unassigned position among them, the section's controls are those that
  #   choose what is shown: the tree, the mode, the threshold, the rows, their
  #   order and a note's length, and the way to the Classifications page. No
  #   other button, link, field or event stands in it, in the tree and in the
  #   flat list.
  test "no control of the allocation section acts on a rebalancing hint", %{conn: conn} do
    world = strategy_world()
    moon = create_security!(name: "Moon ETF", ticker: "MOON")
    put_quote!(moon, Clock.today(), "50")
    assign!(moon, world.core)
    put_targets!(world, [{world.core, moon, "0.2"}])
    loose = create_security!(name: "Loose ETF", ticker: "LOOSE")
    buy!(world, loose, quantity: "1", price: "50", date: Clock.today())

    tree = starter(conn)
    click(tree, "[data-role='toggle-all-categories']")
    flat = starter(conn)
    click(flat, "[data-role='allocation-mode-flat']")

    shown = [
      {"button", ["click:set_allocation_mode", "button"]},
      {"form", ["change:select_classification"]},
      # The widget the form's event names.
      {"input", ["hidden"]},
      {"select", []},
      {"option", []},
      {"a", ["/classifications"]},
      {"a", ["/classifications/#{world.tree.id}"]},
      # A clamped note and the button that opens it, in the browser alone.
      {"div", ["hook:NoteClamp"]},
      {"button", ["button"]}
    ]

    rows = [
      {"svg", ["hook:SunburstTooltip"]},
      {"path", ["click:select_segment"]},
      {"details", ["hook:DisclosureState"]},
      {"button", ["click:toggle_all_categories", "button"]},
      {"button", ["click:set_drift_threshold", "button"]},
      {"button", ["click:toggle_category_positions", "button"]},
      {"td", ["click:toggle_category_positions"]}
    ]

    order = [{"button", ["click:sort_flat_positions", "button"]}]

    for {page, allowed} <- [{tree, shown ++ rows}, {flat, shown ++ order}] do
      # Without the frame's menu, every widget's: its period and its size.
      section = page |> node!("#dashboard-allocation") |> Floki.filter_out(".widget__menu")
      assert text(section) =~ "Loose ETF"

      hinted = Floki.find(section, "tr:has([data-role='rebalance-hint'])")

      assert hinted |> Enum.map(&(&1 |> texts("td") |> hd())) |> Enum.sort() ==
               ["Core ETF", "Moon ETF not held", "Satellite ETF"]

      assert controls(section) -- allowed == []
    end
  end

  # User story (#468; ADR-0020; #1091, pick J10 A):
  # As a local portfolio maintainer steering a named view,
  # I want target, drift and cash target to be that view's plan, and a view
  # without one to say so and lead me to where I make it,
  # so that actual and target move together with the view I am looking at,
  # and I never read one view's plan beside another's holdings.
  #
  # Acceptance criteria:
  # - Under each view the targets and the drifts are that view's plan's, the
  #   cash row's too, and Everything's its own.
  # - A view without a plan shows the actual weights alone, no target, no sum
  #   of targets, and links into the tree's page on that view.
  test "targets and drifts are the plan of the view, or none", %{conn: conn} do
    world = strategy_world()
    [planned, unplanned] = [view!("Planned", :all), view!("Unplanned", :all)]
    plan = [view: planned.id]
    put_targets!(world, [{world.core, "0.6"}, {world.satellite, "0.2"}], plan)
    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, "0.2", plan)

    for {view, sum, targets, drifts, way_to_a_plan} <- [
          {"total", ["Σ target top level: 100.0%"], ["49.0%", "30.0%", "21.0%"],
           ["10.00 EUR", "100.00 EUR", "−110.00 EUR"], []},
          {planned.id, ["Σ target top level: 100.0%"], ["60.0%", "20.0%", "20.0%"],
           ["−100.00 EUR", "200.00 EUR", "−100.00 EUR"], []},
          {unplanned.id, [], [], [], ["/classifications/#{world.tree.id}?view=#{unplanned.id}"]}
        ] do
      page = starter(conn, "?scope=#{view}")

      assert Enum.map(rows(page), &Enum.at(&1, 2)) == ["50.0%", "40.0%", "10.0%"]
      assert texts(page, "[data-role='target-sum-top-level']") == sum
      assert Enum.flat_map(rows(page), &Enum.slice(&1, 3, 1)) == targets
      assert Enum.flat_map(rows(page), &Enum.slice(&1, 4, 1)) == drifts

      hint = page |> document() |> Floki.find("[data-role='no-plan-hint'] a")
      assert Floki.attribute(hint, "href") == way_to_a_plan
    end
  end
end
