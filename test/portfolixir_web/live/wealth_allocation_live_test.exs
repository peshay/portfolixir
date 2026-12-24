defmodule PortfolixirWeb.WealthAllocationLiveTest do
  # Wealth's tab „Allocation & targets“ (/portfolio?tab=allocation, ADR-0022):
  # what the page owns, which is the tree, the mode, the threshold and the view
  # on its address, the clicks on the section and the answers that land late.
  # What the section draws for an allocation is
  # test/portfolixir_web/dashboard/widgets/allocation_test.exs, a plan's
  # findings are wealth_allocation_explanations_live_test.exs, the figures
  # test/portfolixir/portfolios/allocation_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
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
      settle: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Targets
  alias PortfolixirWeb.PortfolioLive

  # The instance on loopback, where the browser labels every request it
  # sends, so a view picked by an address is remembered and the page's links
  # carry it (H41).
  setup %{conn: conn}, do: %{conn: %{conn | host: "localhost"}}

  # 1,000 EUR, a plan of 100 % on the tree the page opens on:
  #
  #              value   actual  target  drift
  #   Core         500    50 %    49 %   +10 EUR,  +1 pp
  #   Satellite    400    40 %    30 %  +100 EUR, +10 pp
  #   Cash         100    10 %    21 %  −110 EUR
  defp strategy_world do
    world = base_world(name: "Strategy World", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", days_ago(10))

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
    buy!(world, security, quantity: quantity, price: "100", date: days_ago(9))
    put_quote!(security, Clock.today(), "100")
    assign!(security, category)
    security
  end

  defp days_ago(days), do: Date.add(Clock.today(), -days)

  # -- reading and using the page ---------------------------------------------------

  @page "/portfolio?tab=allocation"

  # The page's address with `tree` and `mode`.
  defp address(tree, mode, view \\ nil),
    do: "#{@page}#{view && "&view=#{view.id}"}&classification=#{tree.id}&alloc=#{mode}"

  # The drift table's rows, each cell as it reads.
  defp rows(page) do
    for row <- page |> document() |> Floki.find(".drift-table tbody tr"), do: texts(row, "td")
  end

  defp names(page), do: Enum.map(rows(page), &hd/1)

  defp toggle(category),
    do: "button[data-role='toggle-positions'][phx-value-category-id='#{category.id}']"

  defp chip(pp), do: "[data-role='drift-chip'][phx-value-pp='#{pp}']"

  defp click(page, selector), do: page |> element(selector) |> render_click()

  defp pick_tree(page, id) do
    page
    |> element("form[phx-change='select_classification']")
    |> render_change(%{"classification_id" => id})
  end

  # The tree the selector shows, and the mode pressed.
  defp selected(page) do
    {text(page, "#allocation-classification option[selected]"),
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
  # - The tab opens on my own tree: value, actual weight, target and drift of
  #   every category and of the cash, the categories in their own colours.
  # - A category opens onto its securities, each with its share of the drift
  #   and an indicative trade, and closes again.
  test "the tab shows the plan's rows, and a category opens onto its securities", %{conn: conn} do
    world = strategy_world()
    page = open(conn, @page)

    core = ["Core", "500.00", "50.0%", "49.0%", "10.00 EUR"]
    satellite = ["Satellite", "400.00", "40.0%", "30.0%", "100.00 EUR"]
    cash = ["Cash", "100.00", "10.0%", "21.0%", "-110.00 EUR"]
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

    page = open(conn, @page)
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
  # - The threshold rides the address, so a reconnect or a shared link opens
  #   the filtered table.
  test "a drift threshold filters the table and rides the address", %{conn: conn} do
    world = strategy_world()
    page = open(conn, @page)
    click(page, "[data-role='toggle-all-categories']")

    everything = ["▾ Core", "Core ETF", "▾ Satellite", "Satellite ETF", "Cash"]
    assert names(page) == everything
    assert text(page, "[data-role='drift-filter-summary']") == "Showing all 2 categories."

    click(page, chip("1"))
    assert assert_patch(page) == address(world.tree, "tree") <> "&drift=1"
    assert names(page) == everything

    click(page, chip("5"))
    filtered = address(world.tree, "tree") <> "&drift=5"
    assert assert_patch(page) == filtered

    assert names(page) == ["▾ Satellite", "Satellite ETF", "Cash"]

    summary =
      "Showing 1 of 2 categories, those deviating by at least 5 pp. " <>
        "Cash and unassigned always show."

    assert text(page, "[data-role='drift-filter-summary']") == summary

    pressed = fn page ->
      texts(page, "[data-role='drift-chip'].is-active[aria-pressed='true']")
    end

    assert pressed.(page) == ["≥ 5 pp"]
    assert length(texts(page, "[data-role='drift-chip'][aria-pressed='false']")) == 2

    reopened = open(conn, filtered)
    assert names(reopened) == ["▸ Satellite", "Cash"]
    assert text(reopened, "[data-role='drift-filter-summary']") == summary
    assert pressed.(reopened) == ["≥ 5 pp"]

    click(page, chip("5"))
    assert assert_patch(page) == address(world.tree, "tree")
    assert names(page) == everything
    assert pressed.(page) == []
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
    page = open(conn, @page)

    slice = fn name -> element(page, "path.sunburst-seg[data-label='#{name}']") end
    figure = "[data-role='sunburst-figure']"
    centre = fn -> text(page, "[data-role='sunburst-centre']") end

    listens = fn ->
      for name <- ~w(phx-click-away phx-window-keydown phx-key), do: attribute(page, figure, name)
    end

    total = "Allocated 1,000.00 EUR 100.0 %"
    assert centre.() == total
    assert listens.() == [nil, nil, nil]

    for let_go <- [
          fn -> render_click(slice.("Core")) end,
          fn -> page |> element(figure) |> render_click() end,
          # Outside the chart: the figure's click-away.
          fn -> render_click(page, "clear_segment", %{}) end,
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

    tree = open(conn, @page)
    click(tree, "[data-role='toggle-all-categories']")
    flat = open(conn, @page <> "&alloc=positions")

    shown = [
      {"button", ["click:set_allocation_mode", "button"]},
      {"form", ["change:select_classification"]},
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
      section = node!(page, "#portfolio-allocation")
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
  # - The row of views marks the views that have a plan for this tree, on
  #   every tab of the page.
  test "targets and drifts are the plan of the view, or none", %{conn: conn} do
    world = strategy_world()
    [planned, unplanned] = [view!("Planned", :all), view!("Unplanned", :all)]
    plan = [view: planned.id]
    put_targets!(world, [{world.core, "0.6"}, {world.satellite, "0.2"}], plan)
    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, "0.2", plan)

    for {view, sum, targets, drifts, way_to_a_plan} <- [
          {"total", ["Σ target top level: 100.0%"], ["49.0%", "30.0%", "21.0%"],
           ["10.00 EUR", "100.00 EUR", "-110.00 EUR"], []},
          {planned.id, ["Σ target top level: 100.0%"], ["60.0%", "20.0%", "20.0%"],
           ["-100.00 EUR", "200.00 EUR", "-100.00 EUR"], []},
          {unplanned.id, [], [], [], ["/classifications/#{world.tree.id}?view=#{unplanned.id}"]}
        ] do
      path = "#{@page}&view=#{view}"
      page = conn |> get(path) |> open(path)

      assert Enum.map(rows(page), &Enum.at(&1, 2)) == ["50.0%", "40.0%", "10.0%"]
      assert texts(page, "[data-role='target-sum-top-level']") == sum
      assert Enum.flat_map(rows(page), &Enum.slice(&1, 3, 1)) == targets
      assert Enum.flat_map(rows(page), &Enum.slice(&1, 4, 1)) == drifts

      hint = page |> document() |> Floki.find("[data-role='no-plan-hint'] a")
      assert Floki.attribute(hint, "href") == way_to_a_plan

      assert marked_views(page) == ["view-switch-total", "view-switch-#{planned.id}"]
    end

    assert conn |> open("/portfolio") |> marked_views() ==
             ["view-switch-total", "view-switch-#{planned.id}"]
  end

  # The views the row of views marks as having a plan.
  defp marked_views(page) do
    page
    |> document()
    |> Floki.find(".view-switcher__options a[data-has-plan]")
    |> Floki.attribute("id")
  end

  # User story (mobile-reconnect fix; ADR-0024):
  # As a local portfolio maintainer checking my allocation on mobile Safari,
  # I want the tree and the mode I picked to ride in the address beside the
  # tab and the view,
  # so that when Safari backgrounds the tab and the page reconnects at its
  # address, it comes back exactly as I left it, and a link to another view
  # keeps the rest.
  #
  # Acceptance criteria:
  # - Picking a tree, then "Positions", patches the address with each.
  # - A fresh mount at that address opens on that tree, its data loaded, in
  #   that mode, under that view.
  # - A view's link carries the tab, the tree and the mode.
  test "tree, mode and view come back from the address", %{conn: conn} do
    world = strategy_world()
    view = view!("Scoped", :all)
    other = tree!("Alternative")
    hold!(world, category!(other, "Alt Satellites"), "Alt ETF", "1")

    path = "#{@page}&view=#{view.id}"
    page = conn |> get(path) |> open(path)
    assert selected(page) == {"Strategy", "Tree"}

    pick_tree(page, other.id)
    assert assert_patch(page) == address(other, "tree", view)

    click(page, "[data-role='allocation-mode-flat']")
    assert assert_patch(page) == address(other, "positions", view)
    settle(page)

    for page <- [page, open(conn, address(other, "positions", view))] do
      assert selected(page) == {"Alternative", "Positions"}
      assert text(page, "[data-role='flat-positions']") =~ "Alt Satellites"
      refute has_element?(page, "#allocation-sunburst")
      assert text(page, "[data-role='active-view']") =~ view.name

      assert page |> attribute("#view-switch-total", "href") |> URI.parse() |> query() == %{
               "tab" => "allocation",
               "classification" => "#{other.id}",
               "alloc" => "positions",
               "view" => "total"
             }
    end
  end

  defp query(uri), do: URI.decode_query(uri.query)

  # User story (async-hardening round):
  # As a maintainer whose address names a tree since deleted, or was garbled
  # on its way,
  # I want the tab to open on what it shows without it, and the address
  # rewritten to that,
  # so that a stale link degrades gracefully and the address bar and the page
  # never disagree.
  #
  # Acceptance criteria:
  # - An unknown tree opens the default one, an unknown mode the tree, an
  #   unknown threshold every category.
  # - The address is replaced once by the page's own.
  test "an address that names nothing shows the default and is rewritten once", %{conn: conn} do
    world = strategy_world()
    other = tree!("Alternative")
    hold!(world, category!(other, "Alt Satellites"), "Alt ETF", "1")

    default = address(world.tree, "tree")
    shown = {{"Strategy", "Tree"}, ["▸ Core", "▸ Satellite", "Cash", "▸ Unassigned"]}
    missing = "&classification=#{other.id + 99_999}"

    page = open(conn, @page <> missing <> "&alloc=bogus&drift=lots")
    assert {selected(page), names(page)} == shown

    for garbled <- [missing, "&classification=x", "&alloc=bogus", "&drift=lots"] do
      # The browser's way back to such an address from another tree's list.
      page = open(conn, address(other, "positions") <> "&drift=5")
      render_patch(page, @page <> garbled)
      settle(page)
      assert {garbled, {selected(page), names(page)}} == {garbled, shown}

      # That address, the page's own in its place, and then the next pick's.
      click(page, "[data-role='allocation-mode-flat']")

      assert {garbled, for(_ <- 1..3, do: assert_patch(page))} ==
               {garbled, [@page <> garbled, default, address(world.tree, "positions")]}
    end
  end

  # User story (async-hardening round):
  # As a maintainer clicking the tree or the mode the page already shows, or
  # whose selector sends an id that is no loaded tree,
  # I want nothing to happen,
  # so that no duplicate entries pile up in the history, and the address never
  # names a tree the page does not show.
  #
  # Acceptance criteria:
  # - None of them patches the address; the next real pick is the first patch.
  test "picking what is shown, or nothing, leaves the address alone", %{conn: conn} do
    world = strategy_world()
    page = open(conn, @page)

    pick_tree(page, 999_999)
    pick_tree(page, world.tree.id)
    click(page, "[data-role='allocation-mode-tree']")
    click(page, "[data-role='allocation-mode-flat']")

    assert assert_patch(page) == address(world.tree, "positions")
  end

  # User story (async-hardening round):
  # As a maintainer who deleted a classification tree in another tab,
  # I want selecting that tree here to degrade to the default tree with a
  # small notice,
  # so that a cross-tab deletion never crashes the read or ends on the generic
  # error.
  #
  # Acceptance criteria:
  # - The default tree is selected and loaded, the deleted one no longer
  #   offered, and a notice says why; no "Couldn't load" shows.
  test "picking a tree deleted elsewhere opens the default one with a notice", %{conn: conn} do
    strategy_world()
    doomed = tree!("Doomed")
    page = open(conn, @page)
    {:ok, _tree} = Classifications.delete_classification(Actor.owner_ui(), doomed)

    pick_tree(page, doomed.id)
    settle(page)

    assert has_element?(page, "[data-role='classification-gone-notice']")
    assert texts(page, "#allocation-classification option") == ["Strategy"]
    assert selected(page) == {"Strategy", "Tree"}
    assert names(page) == ["▸ Core", "▸ Satellite", "Cash"]
    refute render(page) =~ "load the wealth figures"
  end

  # User story (async-hardening round; S40 closing act, G1's surface, #1530,
  # R-026):
  # As a maintainer who picks another tree, or loses the view to a second
  # session, while the page is still reading,
  # I want an answer that comes too late to leave the allocation alone,
  # so that the page never shows one tree's or one view's allocation while its
  # address and its selector name another.
  #
  # Acceptance criteria:
  # - The overview's allocation lands only for the tree the page shows; its
  #   valuation, which no tree changes, always does.
  # - An allocation read lands only for the view the page shows, Everything
  #   among them.
  test "an answer for another tree or view does not land" do
    valuation = %{total_with_cash: Decimal.new(1)}
    tags = %{cash: %{}, depot: %{}}
    late = %{categories: []}

    overview = fn tree -> {:overview, {valuation, tree, late, nil, [], [], tags}} end

    for {case, view, {read, answer}, valued, allocation} <- [
          {"the overview of the tree shown", 3, overview.(1), valuation, late},
          {"the overview of another tree", 3, overview.(2), valuation, :shown},
          {"the view shown", 3, {:allocation, {3, late}}, nil, late},
          {"a view left for another", 3, {:allocation, {4, late}}, nil, :shown},
          {"a view deleted, on Everything", nil, {:allocation, {3, late}}, nil, :shown},
          {"Everything, left for a view", 3, {:allocation, {nil, late}}, nil, :shown}
        ] do
      socket = %Phoenix.LiveView.Socket{
        assigns: %{
          __changed__: %{},
          classification_id: 1,
          active_view_id: view,
          allocation: :shown,
          valuation: nil
        }
      }

      {:noreply, socket} = PortfolioLive.handle_async(read, {:ok, answer}, socket)

      assert {case, socket.assigns.valuation, socket.assigns.allocation} ==
               {case, valued, allocation}
    end
  end
end
