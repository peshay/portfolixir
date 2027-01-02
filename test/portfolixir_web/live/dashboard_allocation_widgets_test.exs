defmodule PortfolixirWeb.DashboardAllocationWidgetsTest do
  # „Kennzahlen“ in one line and „Allokation“ on a dashboard: each figure is its
  # route's for the same scope and period; the controls act on the widget
  # alone and store nothing. The hint of a tree without a plan is
  # test/portfolixir_web/dashboard/widgets/allocation_test.exs; how the
  # table is rows on a phone dashboard_section_one_form_test.exs.
  #
  # group: :builtin_classifications -- a test seeds the built-in trees, whose
  # keys are unique (see test/portfolixir/classifications_test.exs).
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest

  import Portfolixir.DashboardFixtures,
    only: [dashboard!: 2, dashboard!: 3, item: 4, item: 5, stacked: 1, starter_path!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      base_world: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      delivery!: 6,
      deposit!: 3,
      put_quotes!: 2,
      put_targets!: 2,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      document: 1,
      heard: 2,
      money: 1,
      open: 2,
      settle: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  @widget "#dashboard-allocation "
  @figures "#dashboard-wealth-key-figures "
  @trees "#dashboard-allocation-allocation-classification-form"

  defp percent(value), do: Format.percentage(Decimal.new(value))

  # A depot with cash, two securities filed into two categories of an own
  # tree and one filed nowhere; a plan putting 40 % on each category, so
  # the plan allocates 80 % and the drift measures against that portion
  # (ADR-0040 §2). A second tree exists, unplanned.
  defp world! do
    world = base_world(name: "Allokation")
    deposit!(world, "10000", day(-200))

    [gold, kestrel, _loose] =
      for {name, quantity, price, close} <- [
            {"Corvid Physical Test ETC", "5", "1000", "1100"},
            {"Kestrel Industrial Test NV", "30", "100", "90"},
            {"Loose Test Fund", "2", "50", "55"}
          ] do
        security = create_security!(name: name)
        buy!(world, security, quantity: quantity, price: price, date: day(-190))
        put_quotes!(security, [{day(-190), price}, {day(0), close}])
        security
      end

    tree = tree!("Strategy")
    [commodities, growth] = for name <- ~w(Commodities Growth), do: category!(tree, name)
    assign!(gold, commodities)
    assign!(kestrel, growth)
    put_targets!(world, [{commodities, "0.4"}, {growth, "0.4"}])

    regions = tree!("Regions")
    assign!(kestrel, category!(regions, "Europe"))

    Map.merge(world, %{tree: tree, regions: regions, growth: growth, kestrel: kestrel})
  end

  # The allocation the route answers for the tree, and a dashboard that
  # draws it.
  defp allocation(world, tree, query \\ ""),
    do:
      api_data(
        "/api/v1/portfolios/#{world.portfolio.id}/allocation?classification_id=#{tree.id}#{query}"
      )

  defp allocation_dashboard!, do: dashboard!("Allokation", stacked([{"allocation", "row"}]))

  defp press(view, selector), do: view |> element(@widget <> selector) |> render_click()

  defp pick(view, tree) do
    view |> form(@trees, %{"classification_id" => tree.id}) |> render_change()
    settle(view)
  end

  # User story (ADR-0062's third amendment of 2027-01-01, point 8; Sprint 46
  # W2):
  # As the operator who keeps „Allokation & Ziele“ as a dashboard,
  # I want „Kennzahlen“ in one line over my allocation,
  # so that the total, the cash quote and the period's TTWROR head it, each
  # figure the API's, without the classes the allocation shows anyway.
  #
  # Acceptance criteria:
  # - The total incl. cash and the cash quote equal GET
  #   /api/v1/valuation's; the TTWROR equals GET
  #   /api/v1/performance?period=1y's, under the dashboard's 1J.
  # - None of the full form's other figures, its bar or its table is there.
  # - The line links to all key figures on Holdings.
  # - A total that leaves out what nothing values says so, as in full.
  test "the key figures in one line are the total, the cash quote and the TTWROR", %{conn: conn} do
    world = world!()
    dashboard!("Allokation", [item("wealth_key_figures", "row", 1, 1, %{"form" => "line"})])
    valuation = api_data("/api/v1/valuation")
    performance = api_data("/api/v1/performance?period=1y")
    view = open(conn, "/")

    assert heard(view, @figures <> "[data-figure]") == [
             money(valuation["total_with_cash"]) <> " " <> valuation["base_currency"],
             Format.percentage(Decimal.new(valuation["cash_quote"])),
             Format.signed_percentage(Decimal.new(performance["ttwror"]))
           ]

    assert texts(view, @figures <> "dt") == ["Total value", "Cash quote", "TTWROR"]
    assert text(view, @figures <> "[data-role='widget-period']") =~ "1Y"

    for absent <- ~w([data-role='kf-irr'] [data-role='kf-part'] .waterfall .key-figures__bar),
        do: refute(has_element?(view, @figures <> absent), absent)

    href = "/dashboards/new?template=holdings"
    assert attribute(view, @figures <> "a[data-role='key-figures-all']", "href") == href

    refute has_element?(view, @figures <> "[data-role='kf-unvalued']")
    unpriced = create_security!(name: "Unpriced Test Fund")
    delivery!(world, "inbound_delivery", unpriced, "3", day(-5), [])
    assert conn |> open("/") |> text(@figures <> "[data-role='kf-unvalued']") =~ "1 position"
  end

  # User story (ADR-0062's third amendment of 2027-01-01, point 8):
  # As the operator whose „Kennzahlen“ stand at full width,
  # I want to choose in the widget's menu whether they stand in full or in one
  # line, and to keep it,
  # so that the line is mine to have wherever I want it, and to undo.
  #
  # Acceptance criteria:
  # - The ⋯ menu of „Zeile“ offers both forms, the drawn one pressed; an M
  #   offers none.
  # - A press draws the other form, puts the focus back on ⋯, stores nothing
  #   and offers „Ansicht merken“ in the menu; that press stores the form
  #   beside the item's other settings, says so, and a new page opens with it.
  # - Back in full and kept, the item holds no form.
  # - A value the widget does not offer changes nothing.
  test "the menu turns „Kennzahlen“ into one line and keeps it", %{conn: conn} do
    world!()
    scope = view!("Alles drin", :all)

    [row, medium] = stacked([{"wealth_key_figures", "row"}, {"wealth_key_figures", "M"}])
    dashboard = dashboard!("Form", [Map.put(row, "settings", %{"view_id" => scope.id}), medium])
    path = "/dashboards/#{dashboard.id}"
    stored = fn -> Enum.map(Repo.reload!(dashboard).layout, & &1["settings"]) end
    view = open(conn, path)

    menu = @figures <> ".widget__menu "
    form = &(menu <> "[data-role='key-figures-form'] [phx-value-to='#{&1}']")
    keep = menu <> "[data-role='keep-view']"
    bar = @figures <> ".key-figures__bar"

    assert texts(view, menu <> "[data-role='key-figures-form'] button") == ["In full", "One line"]
    assert attribute(view, form.("full"), "aria-pressed") == "true"
    assert has_element?(view, bar)
    refute has_element?(view, "#dashboard-wealth-key-figures-2 [data-role='key-figures-form']")
    refute has_element?(view, keep)

    view |> element(form.("line")) |> render_click()
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["widget-menu-wealth_key_figures"]})
    assert has_element?(view, "summary#widget-menu-wealth_key_figures")
    assert attribute(view, form.("line"), "aria-pressed") == "true"
    refute has_element?(view, bar)
    assert stored.() == [%{"view_id" => scope.id}, %{}]

    view |> element(keep, "Keep view") |> render_click()
    assert stored.() == [%{"view_id" => scope.id, "form" => "line"}, %{}]
    refute has_element?(view, keep)

    assert text(view, @figures <> "[data-role='keep-view-status'][role='status']") ==
             "View kept: the widget opens in the form “One line”."

    fresh = open(conn, path)
    refute has_element?(fresh, bar)
    fresh |> element(form.("full")) |> render_click()
    assert has_element?(fresh, bar)
    fresh |> element(keep) |> render_click()
    assert stored.() == [%{"view_id" => scope.id}, %{}]

    for params <- [
          %{"item" => "wealth_key_figures", "field" => "form", "to" => "short"},
          %{"item" => "wealth_key_figures", "field" => "depth", "to" => "dip"},
          %{"item" => "wealth_key_figures-2", "field" => "form", "to" => "line"},
          %{"item" => "due", "field" => "form", "to" => "line"},
          %{"item" => "wealth_key_figures", "field" => ["form"], "to" => %{}}
        ] do
      render_click(fresh, "widget_view", params)
      assert has_element?(fresh, bar)
      refute has_element?(fresh, keep)
    end
  end

  # User story (Sprint 38 K3; board ux-design-2026-12-08-sprint38/02 ②):
  # As the operator who steers the allocation from a dashboard,
  # I want the section „Allokation“ as a widget — tree or positions,
  # the ring, the drift table with the display-only hints, the
  # classification choice —
  # so that each figure is the API's, and two neighbours of one colour stay
  # apart in the ring.
  #
  # Acceptance criteria:
  # - On the default tree (the own one), each category row of the drift
  #   table shows the name, value, actual and target weight and the drift
  #   value GET /api/v1/portfolios/:id/allocation?classification_id=
  #   answers.
  # - Every piece of the ring is filled in its colour with no opacity of
  #   its own, its strength the stylesheet's, and has one edge, an open arc
  #   in the piece's colour drawn after every piece, so no wash covers it;
  #   each swatch of the legend is a piece's colour, unweakened.
  # - The basis line names the tree; the foot leads nowhere (Sprint 41 F4).
  # - „Positionen“ switches to the flat worklist; the toggle opens every
  #   category with the display-only hint („≈“); the drift chip filters as
  #   the API's min_drift= does; picking the second tree reads its
  #   allocation. Nothing is stored after every click.
  test "the drift table and the ring are the route's, the controls the widget's own", %{
    conn: conn
  } do
    world = world!()
    stored = allocation_dashboard!()
    route = allocation(world, world.tree)
    view = open(conn, "/")
    page = document(view)
    rows = Floki.find(page, @widget <> "table.drift-table tbody tr")

    for category <- route["categories"] do
      row = Enum.find(rows, &(text(&1) =~ category["name"]))
      assert row, category["name"]

      assert row |> texts("td") |> tl() == [
               money(category["market_value"]),
               percent(category["actual_weight"]),
               percent(category["target_weight"]),
               money(category["drift_value"]) <> " " <> route["base_currency"]
             ]
    end

    pieces = Floki.find(page, @widget <> "svg.sunburst path.sunburst-seg")
    edges = Floki.find(page, @widget <> "svg.sunburst path.sunburst-seg__edge")
    assert length(pieces) >= 4
    fills = Enum.map(pieces, &attribute(&1, "path", "fill"))
    assert Enum.map(edges, &attribute(&1, "path", "stroke")) == fills

    for piece <- pieces,
        name <- ~w(fill-opacity opacity),
        do: assert(Floki.attribute(piece, name) == [])

    for edge <- edges do
      assert attribute(edge, "path", "fill") == "none"

      assert attribute(edge, "path", "d") =~
               ~r/^M [\d.]+ [\d.]+ A [\d.]+ [\d.]+ 0 [01] 1 [\d.]+ [\d.]+$/
    end

    drawn = page |> Floki.find(@widget <> "svg.sunburst path") |> Floki.attribute("class")
    assert Enum.drop(drawn, length(pieces)) == Floki.attribute(edges, "class")

    swatches =
      page
      |> Floki.find(@widget <> ".allocation-legend .entries__swatch")
      |> Floki.attribute("style")

    assert swatches != []
    assert Enum.reject(swatches, &(String.replace(&1, "background:", "") in fills)) == []

    assert text(page, @widget <> "[data-role='allocation-basis']") =~ "Strategy"
    assert Floki.find(page, @widget <> ".widget__foot a") == []

    press(view, "[data-role='toggle-all-categories']")
    assert has_element?(view, @widget <> "[data-role='allocation-position']")
    hints = texts(view, @widget <> "[data-role='rebalance-hint']")
    assert hints != [] and Enum.all?(hints, &(&1 =~ "≈"))

    press(view, "[data-role='allocation-mode-flat']")
    assert text(view, @widget <> "[data-role='flat-positions']") =~ "Kestrel Industrial Test NV"

    press(view, "[data-role='allocation-mode-tree']")
    view |> element(@widget <> "[data-role='drift-chip']", "5") |> render_click()
    filtered = allocation(world, world.tree, "&min_drift=0.05")

    assert text(view, @widget <> "[data-role='drift-filter-summary']") =~
             "Showing #{length(filtered["categories"])} of #{filtered["categories_total"]}"

    table = view |> pick(world.regions) |> text(@widget <> "table.drift-table")
    assert table =~ "Europe"
    refute table =~ "Commodities"

    read = Dashboards.get_dashboard(stored.id)
    assert {read.layout, read.lock_version} == {stored.layout, stored.lock_version}
  end

  # User story (Sprint 32 closing act, PR 2, coverage):
  # As the operator who works through the allocation on a dashboard,
  # I want a category's toggle, a slice of the sunburst and the
  # worklist's column heads to act on this widget,
  # so that I can open a category, read a slice and rank the positions
  # without leaving the dashboard.
  #
  # Acceptance criteria:
  # - The toggle of „Growth“ opens its securities alone, each with the
  #   drift GET /api/v1/portfolios/:id/allocation answers for it; a
  #   second toggle closes it again.
  # - A tap on a slice names it in the sunburst's centre; a tap on the
  #   centre brings the total back, the allocation's total_value.
  # - In „Positionen“ a column head sorts by it, a second tap the other
  #   way: „Wert“ starts with the largest market value, then the
  #   smallest; „Kategorie“ starts alphabetical, what is filed nowhere
  #   last.
  # - Nothing is stored.
  test "a category's toggle, a slice and the worklist's sort act on the widget", %{conn: conn} do
    world = world!()
    stored = allocation_dashboard!()
    route = allocation(world, world.tree)
    growth = Enum.find(route["categories"], &(&1["name"] == "Growth"))
    view = open(conn, "/")

    toggle = "button[data-role='toggle-positions'][phx-value-category-id='#{world.growth.id}']"
    press(view, toggle)
    opened = view |> document() |> Floki.find(@widget <> "[data-role='allocation-position']")

    assert Enum.map(opened, &text(&1, "[data-role='position-name']")) ==
             Enum.map(growth["positions"], & &1["security_name"])

    for {row, position} <- Enum.zip(opened, growth["positions"]) do
      assert text(row) =~ money(position["drift_value"]) <> " " <> route["base_currency"]
    end

    press(view, toggle)
    refute has_element?(view, @widget <> "[data-role='allocation-position']")

    centre = @widget <> "[data-role='sunburst-centre'] .sunburst-centre__"
    press(view, "path.sunburst-seg[phx-value-name='Growth']")
    assert text(view, centre <> "label") == "Growth"
    press(view, "[data-role='sunburst-figure']")

    assert text(view, centre <> "value") ==
             Format.short_money(Decimal.new(route["total_value"])) <>
               " " <> route["base_currency"]

    press(view, "[data-role='allocation-mode-flat']")

    by_value =
      (route["categories"] ++ [route["unassigned"]])
      |> Enum.flat_map(& &1["positions"])
      |> Enum.sort_by(&Decimal.new(&1["market_value"]), {:desc, Decimal})
      |> Enum.map(& &1["security_name"])

    for {column, arrow, names} <- [
          {"value", "↓", by_value},
          {"value", "↑", Enum.reverse(by_value)},
          {"category", "↑",
           ["Corvid Physical Test ETC", "Kestrel Industrial Test NV", "Loose Test Fund"]}
        ] do
      press(view, "[data-role='flat-sort-#{column}']")

      listed =
        texts(view, @widget <> "[data-role='flat-position'] [data-role='position-name']")

      assert {column, arrow, listed} == {column, arrow, names}
      assert text(view, @widget <> "[data-role='flat-sort-#{column}']") =~ arrow
    end

    assert Dashboards.get_dashboard(stored.id).lock_version == stored.lock_version
  end

  # User story (Sprint 32 closing act, PR 2, coverage):
  # As the operator whose position target outlived its filing,
  # I want the widget's unassigned row to open onto that position with
  # its stale target and drift, as the API answers them,
  # so that the target still counting there is never hidden.
  #
  # Acceptance criteria:
  # - Kestrel carries a position target in Growth and is then unassigned:
  #   the stale-target note names Growth; the unassigned row opens onto
  #   Kestrel with the target weight and the drift value of GET
  #   /api/v1/portfolios/:id/allocation's unassigned position, and its
  #   display-only hint.
  test "the unassigned row opens onto a stale position target as the API answers it", %{
    conn: conn
  } do
    world = world!()
    put_targets!(world, [{world.growth, world.kestrel, "0.2"}])

    {:ok, _} =
      Classifications.unassign_security(Actor.owner_ui(), world.kestrel.id, world.tree.id)

    allocation_dashboard!()
    route = allocation(world, world.tree)
    unassigned = route["unassigned"]["positions"]
    position = Enum.find(unassigned, &(&1["security_id"] == world.kestrel.id))
    assert position["stale"]

    view = open(conn, "/")
    assert text(view, @widget <> "[data-role='stale-target-note']") =~ "Growth"
    press(view, "button[data-role='toggle-positions'][phx-value-category-id='unassigned']")

    row =
      view
      |> document()
      |> Floki.find(@widget <> "[data-role='allocation-position']")
      |> Enum.find(&(text(&1) =~ "Kestrel Industrial Test NV"))

    [_name, _value, _actual, target, drift] = texts(row, "td")
    assert target == percent(position["target_weight"])
    assert drift =~ money(position["drift_value"]) <> " " <> route["base_currency"]
    assert text(row, "[data-role='rebalance-hint']") =~ "≈"
  end

  # User story (Sprint 32 closing act, PR 2, coverage):
  # As the operator who reads the worklist on the currency tree,
  # I want the cash counted inside its currency's bucket and not twice,
  # so that the worklist's rows sum to the allocation the API answers.
  #
  # Acceptance criteria:
  # - On the built-in tree „Currency“ GET
  #   /api/v1/portfolios/:id/allocation answers the cash distributed; the
  #   widget's „Positionen“ then lists the securities without a cash row,
  #   while on „Strategy“ it lists one.
  test "on the currency tree the worklist draws no separate cash row", %{conn: conn} do
    world = world!()
    :ok = Classifications.ensure_builtins()
    currency = Enum.find(Classifications.list_classifications(), &(&1.key == "currency"))
    assert allocation(world, currency)["cash"]["distributed"]

    allocation_dashboard!()
    view = open(conn, "/")
    press(view, "[data-role='allocation-mode-flat']")
    cash = @widget <> "[data-role='flat-positions'] [data-role='flat-cash']"
    assert has_element?(view, cash)

    pick(view, currency)
    refute has_element?(view, cash)
    assert has_element?(view, @widget <> "[data-role='flat-position']")
  end

  # User story (Sprint 32 closing act, PR 2, coverage):
  # As the operator who picked a tree that was deleted since,
  # I want the widget to read the default tree rather than fail,
  # so that the allocation stays on the dashboard.
  #
  # Acceptance criteria:
  # - The page still offers „Regions“ after it was deleted; picking it
  #   reads the default tree „Strategy“, its categories the API's.
  test "a tree deleted since the page read it reads the default tree", %{conn: conn} do
    world = world!()
    allocation_dashboard!()
    view = open(conn, "/")
    {:ok, _} = Classifications.delete_classification(Actor.owner_ui(), world.regions)

    table = view |> pick(world.regions) |> text(@widget <> "table.drift-table")

    for category <- allocation(world, world.tree)["categories"],
        do: assert(table =~ category["name"])

    refute table =~ "Europe"
  end

  # User story (Sprint 32 closing act, PR 2, coverage):
  # As the operator whose dashboard reads one view,
  # I want the allocation's basis to name it and the way out of the key
  # figures' line to keep it,
  # so that „Bestände“ opens on the view and the period the widget showed.
  #
  # Acceptance criteria:
  # - On a dashboard scoped to a view, the line's link opens the
  #   dashboard stored from „Bestände“ with the view as its scope and the
  #   period; the allocation's basis line names the view. Over every account
  #   the link says so, else „Bestände“ would open on its own scope.
  # - In German the link reads „Alle Kennzahlen → Bestände“.
  test "on a view, the way to „Bestände“ keeps the view", %{conn: conn} do
    world!()
    scope = view!("Alles drin", :all)

    line = item("wealth_key_figures", "row", 1, 1, %{"form" => "line"})
    layout = [line, item("allocation", "row", 1, 2)]
    dashboard!("Ansicht", layout, scope.id)
    unscoped = dashboard!("Alles", layout)

    holdings = starter_path!("holdings")
    link = @figures <> "a[data-role='key-figures-all']"

    for {asked, pairs} <- [
          {"/", "scope=#{scope.id}&period=1y"},
          {"/dashboards/#{unscoped.id}?period=3m", "scope=total&period=3m"}
        ],
        do:
          assert(
            {asked, conn |> open(asked) |> attribute(link, "href")} ==
              {asked, "#{holdings}?#{pairs}"}
          )

    assert conn |> german() |> open("/") |> text(link) == "Alle Kennzahlen → Bestände"

    view = open(conn, "/")
    assert text(view, @widget <> "[data-role='allocation-basis']") =~ "Alles drin"
  end

  # User story:
  # As the operator whose instance holds no classification yet,
  # I want the widget to say so and lead to where a tree is made,
  # so that it never waits for an allocation that cannot come.
  test "without a classification it says so and links to the Classifications page", %{conn: conn} do
    deposit!(base_world(), "100", day(-10))
    allocation_dashboard!()
    view = open(conn, "/")

    assert text(view, @widget <> "[data-role='allocation-no-tree']") =~ "No classification yet"
    assert has_element?(view, @widget <> "a[href='/classifications']")
  end
end
