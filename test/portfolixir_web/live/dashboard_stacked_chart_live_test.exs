defmodule PortfolixirWeb.DashboardStackedChartLiveTest do
  # The value chart of the section „Performance“ on a dashboard, stacked by
  # category or by security, and its TTWROR lines (I23, FR-53, FR-56, FR-57):
  # what the page owns, which is the bands read it asks, the switches it holds
  # and the clicks. What the chart draws for a given answer is
  # test/portfolixir_web/components/stacked_chart_test.exs; the view the
  # section opens with, dashboard_holdings_widgets_test.exs.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest).
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, dashboard!: 3, item: 4, item: 5]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 1,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quotes!: 2,
      put_rate!: 3,
      rate_day: 0,
      tree!: 1,
      view!: 2,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      document: 1,
      heard: 2,
      money: 1,
      node!: 2,
      open: 2,
      settle: 1,
      text: 2,
      texts: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.Format

  # The app's category palette and its cash and unclassified colours, as the
  # allocation sunburst draws them.
  @palette ["#2563eb", "#0d9488", "#d97706", "#db2777", "#65a30d", "#7c3aed"]
  @cash "#0ea5e9"
  @unclassified "#9ca3af"

  # A test tagged `:bare` runs on a database without any classification,
  # the built-in trees included.
  setup context do
    unless context[:bare], do: Classifications.ensure_builtins()
    :ok
  end

  # -- the synthetic world ------------------------------------------------------
  #
  # Invented names and figures only. Every booking lies 500 days back, before
  # the default 1Y window, so each band has a start value and a change:
  #
  #   deposit 10000; buy Alpha 10 @ 100, Beta 20 @ 50, Gamma 5 @ 200,
  #   Delta 4 @ 100. Closes today: Alpha 120, Beta 45, Gamma 210, Delta 110.
  #
  # The tree "Strategy": Dormant (no holding, no target, first in tree
  # order), Growth (Alpha), Income (Beta) with its child Dividends (Gamma).
  # Delta is filed nowhere. On the window's last day:
  #
  #   Cash 6600 (±0), Income 900 + 1050 = 1950 (−2.5 %), Growth 1200
  #   (+20 %), Unclassified 440 (+10 %); the total 10190.
  #
  # Where a test needs a band that starts inside the window, Gamma is bought
  # later (`gamma_since`).
  defp stack_world(opts \\ []) do
    world = base_world(name: "Stack World", cash_name: "Giro", depot_name: "Depot")
    d0 = day(-500)
    deposit!(world, "10000", d0)

    [alpha, beta, gamma, delta] =
      for {name, quantity, price, close, date} <- [
            {"Alpha Synthetic AG", "10", "100", "120", d0},
            {"Beta Synthetic SE", "20", "50", "45", d0},
            {"Gamma Synthetic NV", "5", "200", "210", Keyword.get(opts, :gamma_since, d0)},
            {"Delta Synthetic plc", "4", "100", "110", d0}
          ] do
        security = create_security!(name: name)
        buy!(world, security, quantity: quantity, price: price, date: date)
        put_quotes!(security, [{date, price}, {day(0), close}])
        security
      end

    tree = tree!("Strategy")
    category!(tree, "Dormant")
    growth = category!(tree, "Growth")
    income = category!(tree, "Income", color: "#112233")
    dividends = category!(tree, "Dividends", parent_id: income.id)
    assign!(alpha, growth)
    assign!(beta, income)
    assign!(gamma, dividends)

    %{
      world: world,
      tree: tree,
      beta: beta,
      gamma: gamma,
      delta: delta,
      growth: "category:#{growth.id}",
      income: "category:#{income.id}",
      direct: "direct:#{income.id}",
      dividends: "category:#{dividends.id}",
      income_category: income,
      dividends_category: dividends
    }
  end

  # -- reading the page and the API --------------------------------------------------

  # The address of a dashboard of the section alone, opening as `settings` keep
  # it.
  defp section!(settings),
    do: address(dashboard!("Stacked", [item("performance", "row", 1, 1, settings)]))

  defp address(%{id: id}), do: "/dashboards/#{id}"

  defp values(level \\ "category"), do: section!(%{"mode" => "value", "level" => level})

  # The bands read for the page's default period.
  defp bands(query),
    do: api_data("/api/v1/performance/bands", Map.merge(%{"period" => "1y"}, query))

  defp lines(query), do: bands(Map.put(query, "scale", "ttwror"))

  @stack "#performance-figure-stack-section"
  @legend "#stack-legend-section"
  @lines "#performance-figure-lines-section"
  @lines_legend "#lines-legend-section"
  @crumb "#stack-crumbs-current-section"
  @crumbs "[data-role='stack-crumbs']"
  @shows "[data-role='chart-shows']"
  @total "#dashboard-performance-figure"
  @tree_form "#stack-classification-form-section"

  defp keys(source, selector \\ @legend <> " tbody tr"),
    do: source |> document() |> Floki.find(selector) |> Floki.attribute("data-band")

  defp area(key), do: "#{@stack} path.stack-band[data-band='#{key}']"
  defp row(key), do: "#{@legend} tr[data-band='#{key}']"
  defp level(name), do: "[data-role='performance-level'] button[phx-value-to='#{name}']"
  defp series(name), do: "[data-role='chart-series'] button[phx-value-mode='#{name}']"
  defp sort(name), do: "[data-role='stack-sort'] button[data-sort='#{name}']"

  # The page after a click, with what the click asked for landed.
  defp click(view, selector, text \\ nil) do
    view |> element(selector, text) |> render_click()
    settle(view)
  end

  # The place the section shows: its level, and its path, nil where no filter
  # is chosen and none is drawn.
  defp assert_at(view, level, crumbs) do
    assert has_element?(view, level(level) <> "[aria-pressed='true']")
    assert texts(view, @crumbs) == List.wrap(crumbs)
  end

  # A return as a column of percents shows it, its unit in the head.
  defp change(nil), do: "—"
  defp change(fraction), do: Format.signed_percent(Decimal.new(fraction))

  # The stack on the screen and in the API's answer to the same request: the
  # legend's rows, the top band first, each with the window's last day's
  # value, its share and its change.
  defp assert_same_bands(view, data) do
    assert keys(view) == data["bands"] |> Enum.map(& &1["key"]) |> Enum.reverse()
    assert attribute(view, @legend, "data-date") == data["end_date"]

    for band <- data["bands"] do
      cells = node!(view, row(band["key"]))
      assert Floki.attribute(cells, "data-end-value") == [band["end_value"]]

      assert {band["key"], heard(cells, "[data-role='stack-value']"),
              text(cells, "[data-role='stack-share']"), text(cells, "[data-role='stack-change']")} ==
               {band["key"], [money(band["end_value"])],
                Format.percent(Decimal.new(band["share"])), change(band["change"])}
    end
  end

  # The lines on the screen and in the API's answer to the same request: the
  # bold line (the API's parent) first, then the lines in the API's order,
  # each drawn and with its last return.
  defp assert_same_lines(view, data) do
    parent = data["parent"]
    lines = [parent | Enum.reject(data["bands"], &(&1["key"] == parent["key"]))]
    assert keys(view, @lines_legend <> " tbody tr") == Enum.map(lines, & &1["key"])
    assert attribute(view, @lines_legend, "data-date") == data["end_date"]

    for line <- lines do
      assert text(
               view,
               "#{@lines_legend} tr[data-band='#{line["key"]}'] [data-role='line-ttwror']"
             ) == change(line["ttwror"])

      assert has_element?(view, "g.stack-line[data-band='#{line["key"]}']")
    end

    assert keys(view, "g.stack-line--bold") == [parent["key"]]
  end

  # The value chart of the level Total, its drawn ids left out.
  defp value_chart(view) do
    view
    |> element(@total)
    |> render()
    |> String.replace(~r/chart-[0-9a-f]{12}/, "chart-ID")
  end

  # -- the figures against the API ---------------------------------------------------

  # User story (I23, FR-53; board 01 A):
  # As a local portfolio maintainer reading my wealth on a dashboard,
  # I want the value chart stacked by the categories of my classification,
  # with a legend that says each band's value, share and change,
  # so that I see what my wealth is made of, not only how much it is.
  #
  # Acceptance criteria:
  # - A section that keeps the value series at "Categories" opens stacked by
  #   category, for the period 1Y (the page's default), sorted by "Size".
  # - The legend reads like the stack, the top band first: the API's bands
  #   for the same request and period in reverse, the largest at the bottom,
  #   each with the API's value, share and change on the window's last day.
  # - The line over the stack names the classification it uses and the unit;
  #   the section's own window line is not repeated.
  test "the category stack shows the API's bands for the same period, the largest at the bottom",
       %{conn: conn} do
    w = stack_world()
    view = open(conn, values())

    assert has_element?(view, @stack <> "[data-level='category']")
    assert has_element?(view, sort("size") <> "[aria-pressed='true']")

    assert_same_bands(view, bands(%{"level" => "category"}))
    assert keys(view) == ["unclassified", w.growth, w.income, "cash"]
    assert heard(view, row("cash") <> " [data-role='stack-value']") == ["6,600.00"]
    assert text(view, row(w.growth) <> " [data-role='stack-change']") == "+20.0"
    assert text(view, @shows) == "Market value per category of “Strategy”, EUR"

    refute has_element?(view, "[data-role='performance-basis']")
  end

  # User story (I23, FR-53; the closing act's money lens, M1):
  # As a local portfolio maintainer whose portfolio is kept in US dollars,
  # I want the stack and the bands read to answer the same figures for the
  # same request,
  # so that my agent and I talk about the same numbers.
  #
  # Acceptance criteria:
  # - With a USD base portfolio, the line over the stack names USD, and each legend
  #   row is the view-less bands read's asked with `base_currency=USD`, the
  #   screen's currency.
  # - The same read without it answers in EUR, so the figures differ: the
  #   screen's currency is the one to ask for.
  test "a USD base portfolio's stack shows the API's bands asked in USD", %{conn: conn} do
    world =
      base_world(name: "Dollar World", currency: "USD", cash_currency: "EUR", depot_name: "Depot")

    d0 = day(-500)
    put_rate!("USD", rate_day(), "1.0832")
    deposit!(world, "10000", d0)
    security = create_security!(name: "Alpha Synthetic AG")
    buy!(world, security, quantity: "10", price: "100", date: d0)
    put_quotes!(security, [{d0, "100"}, {day(0), "120"}])

    view = open(conn, values())

    usd = bands(%{"level" => "category", "base_currency" => "USD"})
    assert usd["base_currency"] == "USD"
    assert_same_bands(view, usd)
    assert text(view, @shows) =~ ", USD"

    eur = bands(%{"level" => "category"})
    refute Enum.map(eur["bands"], & &1["end_value"]) == Enum.map(usd["bands"], & &1["end_value"])
  end

  # User story (I23, FR-53, FR-56; board 01; the owner's colours of
  # 2026-11-07; plan D-6, board 02 ②):
  # As a local portfolio maintainer,
  # I want a category to wear the same colour on the stack as on the
  # allocation sunburst, and the parts of a filter the palette's,
  # so that I recognise it in both widgets and tell its parts apart.
  #
  # Acceptance criteria:
  # - Each category band and its legend swatch take the colour the sunburst
  #   draws the category in for the same tree: the operator's colour, else
  #   the palette in the sunburst's order (Growth is the first category the
  #   sunburst draws, though Dormant comes first in the tree). Cash is the
  #   cash colour, the unclassified band grey.
  # - A filtered category's securities and its sub-categories take the
  #   palette's hues in order of size, not shades of the category's colour;
  #   „Income (direct)“ takes the last one in use, also where it is worth
  #   more than the sub-category beside it.
  test "a category is drawn in the sunburst's colour, a filter's parts in the palette's hues",
       %{conn: conn} do
    w = stack_world()
    epsilon = create_security!(name: "Epsilon Synthetic AB")
    buy!(w.world, epsilon, quantity: "10", price: "100", date: day(-500))
    put_quotes!(epsilon, [{day(-500), "100"}, {day(0), "150"}])
    assign!(epsilon, w.income_category)

    board =
      dashboard!("Both", [
        item("allocation", "row", 1, 1),
        item("performance", "row", 1, 9, %{"mode" => "value", "level" => "category"})
      ])

    view = open(conn, address(board))

    for {name, color} <- [{"Growth", hd(@palette)}, {"Income", "#112233"}] do
      assert view
             |> document()
             |> Floki.find("path.sunburst-seg[data-label='#{name}']")
             |> Floki.attribute("fill")
             |> hd() == color,
             name
    end

    [first, second, third | _] = @palette

    assert_colors(view, %{
      w.growth => first,
      w.income => "#112233",
      "cash" => @cash,
      "unclassified" => @unclassified
    })

    # Dividends 1050, Income's own securities 2400.
    click(view, area(w.income))
    assert_colors(view, %{w.dividends => first, w.direct => second})

    # Epsilon 1500, Gamma 1050, Beta 900.
    click(view, level("security"))

    assert_colors(view, %{
      "security:#{epsilon.id}" => first,
      "security:#{w.gamma.id}" => second,
      "security:#{w.beta.id}" => third
    })
  end

  defp assert_colors(view, colors) do
    assert Enum.sort(keys(view)) == Enum.sort(Map.keys(colors))

    for {key, color} <- colors do
      assert {key, attribute(view, area(key), "fill")} == {key, color}
      assert attribute(view, row(key) <> " .entries__swatch", "style") == "background: #{color}"
    end
  end

  defp choose_tree(view, id) do
    view |> form(@tree_form, %{"tree" => Integer.to_string(id)}) |> render_change()
    settle(view)
  end

  # -- the switches ------------------------------------------------------------------

  # User story (I23, FR-53; ADR-0062's amendment of 2027-01-01, point 6):
  # As a local portfolio maintainer looking at one stack from several sides,
  # I want its order and its classification switched in the section, for this
  # look,
  # so that a question is answered where the chart stands and my dashboard
  # opens tomorrow as I keep it.
  #
  # Acceptance criteria:
  # - The sort "Change" and another classification read the API's bands for
  #   them; a built-in tree reads in the page's language. Another
  #   classification drops the filter, which is a category of the old one.
  # - No switch of them is stored, nor offered by „Keep view“: the layout is
  #   the one before, and the page opened anew shows the section as kept.
  # - A stack seen before is drawn in the render that answers the click.
  # - Two sections each hold their own switches.
  test "the order and the classification are switched for this look alone", %{conn: conn} do
    w = stack_world()
    kept = %{"mode" => "value", "level" => "category"}

    board =
      dashboard!("Two", [
        item("performance", "row", 1, 1, kept),
        item("performance", "row", 1, 9, kept)
      ])

    view = open(conn, address(board))
    by_size = keys(view)
    first = "#dashboard-performance-section "

    click(view, first <> sort("change"))

    # By change: Growth +20 %, Unclassified +10 %, Cash ±0, Income −2.5 %;
    # the largest at the bottom, so the legend reads from the smallest.
    assert keys(view) == [w.income, "cash", "unclassified", w.growth]
    assert_same_bands(view, bands(%{"level" => "category", "sort" => "change"}))
    assert keys(view, "#stack-legend-section-2 tbody tr") == by_size

    click(view, area(w.income))
    # Dividends (Gamma) +5 %, Income (direct) (Beta) −10 %: the larger
    # change at the bottom.
    assert keys(view) == [w.direct, w.dividends]

    classes = Enum.find(Classifications.list_classifications(), &(&1.key == "asset_class"))
    choose_tree(view, classes.id)
    refute has_element?(view, first <> @crumbs)

    assert_same_bands(
      view,
      bands(%{"level" => "category", "sort" => "change", "classification_id" => classes.id})
    )

    assert text(view, first <> @tree_form <> " option[selected]") == "Asset class"

    choose_tree(view, w.tree.id)
    by_change = keys(view)
    click(view, first <> sort("size"))
    assert keys(view) == by_size
    assert view |> element(first <> sort("change")) |> render_click() |> keys() == by_change

    refute has_element?(view, "[data-role='keep-view']")
    assert Dashboards.get_dashboard(board.id).layout == board.layout
    assert conn |> open(address(board)) |> keys() == by_size
  end

  # User story (I23, FR-53; plan D-4: "Gesamt is today's chart"):
  # As a local portfolio maintainer,
  # I want the level "Total" to be the chart I know, unchanged,
  # so that the switches add a choice and take nothing away.
  #
  # Acceptance criteria:
  # - At "Total" there is no classification, no sort and no path, and no stack
  #   is drawn.
  # - The chart is byte for byte the same after a trip through the category
  #   stack and back.
  test "Total is the one line, unchanged by a trip through the categories", %{conn: conn} do
    stack_world()
    view = open(conn, values("total"))
    before = value_chart(view)

    assert before =~ ~s(class="security-chart)
    refute has_element?(view, @stack)
    refute has_element?(view, @tree_form)
    refute has_element?(view, "[data-role='stack-sort'], #{@crumbs}")

    click(view, level("category"))
    refute has_element?(view, @total)

    click(view, level("total"))
    assert value_chart(view) == before
  end

  # User story (FR-56, I29; board 02 ① to ③; the closing act's design critic,
  # D5):
  # As the operator looking into one category of my wealth, by pointer or by
  # keyboard,
  # I want a click on its band or its legend row to filter the stack to it
  # while the level stays, a breadcrumb that leads up one level at a time, and
  # the focus on the place shown after each step,
  # so that I walk down my tree and back without losing the level I read or
  # my place on the page.
  #
  # Acceptance criteria:
  # - At „Kategorien“ a click on the band „Income“ filters: the stack holds
  #   Income's sub-category „Dividends“ and „Income (direct)“, as the API
  #   answers `category_id=<Income>`. „Dividends“ is a filter again, „Income
  #   (direct)“ is not. Its click shows one band, its own, which opens
  #   nothing more.
  # - The breadcrumb's „Income“ leads one level up, „All categories“ to the
  #   unfiltered stack, each at the level shown.
  # - A level chosen with a filter keeps it: „Wertpapiere“ shows Income's
  #   securities, none of them a filter; „Gesamt“ Income's own line.
  # - Without a filter there is no breadcrumb: a path of one step says nothing
  #   the line over the chart does not.
  # - Each step moves the focus to the place shown, the breadcrumb's current
  #   item or, without a filter, the line over the chart; a change of sort under
  #   a filter moves none.
  test "a click filters and keeps the level, the breadcrumb leads up one level at a time",
       %{conn: conn} do
    w = stack_world()
    income = w.income_category.id
    dividends = w.dividends_category.id
    focus = %{id: String.trim_leading(@crumb, "#")}

    view = open(conn, values())
    assert_at(view, "category", nil)
    assert has_element?(view, @shows <> @crumb)

    click(view, area(w.income))
    assert_push_event(view, "focus-into-view", ^focus)
    assert_at(view, "category", "All categories › Income")
    assert_same_bands(view, bands(%{"level" => "category", "category_id" => income}))
    assert keys(view) == [w.direct, w.dividends]
    assert text(view, @legend <> " thead th:first-child") == "Subcategory"
    assert text(view, row(w.direct)) =~ "Income (direct)"
    refute has_element?(view, row(w.direct) <> " button")
    refute has_element?(view, area(w.direct) <> "[phx-click]")

    click(view, sort("change"))
    refute_push_event(view, "focus-into-view", ^focus)
    click(view, sort("size"))

    click(view, row(w.dividends) <> " button", "Dividends")
    assert_push_event(view, "focus-into-view", ^focus)
    assert_at(view, "category", "All categories › Income › Dividends")
    assert_same_bands(view, bands(%{"level" => "category", "category_id" => dividends}))
    assert keys(view) == [w.dividends]
    refute has_element?(view, @legend <> " button")
    refute has_element?(view, @stack <> " path[phx-click]")

    click(view, @crumbs <> " button", "Income")
    assert_push_event(view, "focus-into-view", ^focus)
    assert_at(view, "category", "All categories › Income")

    click(view, level("security"))
    assert_at(view, "security", "All categories › Income")
    assert_same_bands(view, bands(%{"level" => "security", "category_id" => income}))
    refute has_element?(view, @legend <> " button")
    refute has_element?(view, @stack <> " path[phx-click]")

    click(view, level("total"))
    assert_at(view, "total", "All categories › Income")
    assert_same_bands(view, bands(%{"level" => "total", "category_id" => income}))
    assert keys(view) == [w.income]

    click(view, level("security"))
    click(view, @crumbs <> " button", "All categories")
    assert_push_event(view, "focus-into-view", ^focus)
    assert_at(view, "security", nil)
    assert has_element?(view, @shows <> @crumb, "Market value per security and the cash, EUR")
    assert "cash" in keys(view)
  end

  # User story (#1620):
  # As the operator looking into one category,
  # I want the return and the result over the chart to say that they are the
  # whole view's,
  # so that I do not read them as the category's, whose own return stands in
  # the legend.
  #
  # Acceptance criteria:
  # - With a filter a line names the view over its figures, in the value
  #   and in the TTWROR series, „Everything“ where the section reads all.
  # - The comparison with a benchmark is the whole view's too, and its head
  #   names it as the line does (the closing act's design critic).
  # - The figures stay the view's; without a filter nothing is named.
  test "with a filter the line over the chart names the view its figures are of",
       %{conn: conn} do
    w = stack_world()
    view = open(conn, values() <> "?benchmark_rate=4")
    compared = &text(&1, "#kpi-benchmark > span")
    figures = &(&1 |> heard("[data-role='period-badge']") |> hd())
    of = &texts(&1, "[data-role='period-badge-of']")
    whole = figures.(view)
    assert whole =~ ~r/^TTWROR [+−][\d.]+% Result [+−][\d,.]+ EUR$/u
    assert of.(view) == []
    assert compared.(view) == "Benchmark comparison (1Y)"

    click(view, area(w.income))
    assert {of.(view), figures.(view)} == {["View Everything"], whole}
    assert compared.(view) == "Benchmark comparison (1Y) · View Everything"

    click(view, series("ttwror"))
    assert {of.(view), figures.(view)} == {["View Everything"], whole}

    click(view, @crumbs <> " button", "All categories")
    assert {of.(view), figures.(view)} == {[], whole}
    assert compared.(view) == "Benchmark comparison (1Y)"

    scope = view!("All depots", :all)
    scoped = open(conn, values() <> "?scope=#{scope.id}")
    click(scoped, area(w.income))
    assert of.(scoped) == ["View #{scope.name}"]
  end

  # User story (FR-56, I29; board 02 ① and ④):
  # As the operator who wants to see what my tree files nowhere,
  # I want „Nicht zugeordnet“ to filter like a category, and cash and
  # „Sonstige“ to stay what they are,
  # so that I find the securities still missing a category.
  #
  # Acceptance criteria:
  # - At „Kategorien“ the unassigned band and its legend row are a filter,
  #   the level kept, one band „Unassigned“ as the
  #   API answers `category_id=unclassified`; at „Wertpapiere“ its
  #   securities (Delta). The breadcrumb reads „All categories › Unassigned“.
  # - Cash is no filter, nor is „Other“ when more than eight bands merge,
  #   which takes no palette colour either.
  test "Unassigned is a filter; cash and Other are not", %{conn: conn} do
    w = stack_world()
    view = open(conn, values())

    refute has_element?(view, area("cash") <> "[phx-click]")
    refute has_element?(view, row("cash") <> " button")
    assert has_element?(view, row("unclassified") <> " button")

    click(view, area("unclassified"))
    assert_at(view, "category", "All categories › Unassigned")

    assert_same_bands(
      view,
      bands(%{"level" => "category", "category_id" => "unclassified"})
    )

    assert keys(view) == ["unclassified"]
    refute has_element?(view, @legend <> " button")

    click(view, level("security"))
    assert_at(view, "security", "All categories › Unassigned")
    assert keys(view) == ["security:#{w.delta.id}"]

    # Nine more categories of one position each.
    tree = tree!("Nine Tree")

    for k <- 1..9 do
      security = create_security!(name: "Position #{k}")
      price = Integer.to_string(100 * k)
      buy!(w.world, security, quantity: "1", price: price, date: day(-30))
      assign!(security, category!(tree, "Bucket #{k}"))
    end

    nine = open(conn, values())
    choose_tree(nine, tree.id)
    assert hd(keys(nine)) == "other"
    refute has_element?(nine, row("other") <> " button")
    refute has_element?(nine, area("other") <> "[phx-click]")
    assert has_element?(nine, area("other") <> ".stack-band--other:not([fill])")
  end

  # User story (FR-56):
  # As the operator whose filter's category was deleted in another tab,
  # I want the same level without the filter at the next switch,
  # so that the section never stays on a failed read nor names a category that
  # is gone.
  #
  # Acceptance criteria:
  # - The next switch shows all securities and the path without the filter;
  #   where the classification is gone too, the default one.
  # - A press that names no band of the stack, or no tree, changes nothing.
  test "a filter that is gone keeps its level without the filter", %{conn: conn} do
    w = stack_world()
    gone = tree!("Gone")
    category = category!(gone, "Left")
    assign!(w.delta, category)

    view = open(conn, values())
    choose_tree(view, gone.id)
    click(view, area("category:#{category.id}"))
    assert_at(view, "category", "All categories › Left")

    for params <- [%{"filter" => "abc"}, %{"filter" => "0"}, %{"tree" => "0"}, %{"sort" => "x"}] do
      render_click(view, "stack_view", Map.put(params, "item", ""))
      assert_at(view, "category", "All categories › Left")
    end

    {:ok, _} = Classifications.delete_category(Actor.owner_ui(), category)
    click(view, level("security"))
    assert_at(view, "security", nil)
    assert "cash" in keys(view)

    {:ok, _} = Classifications.delete_classification(Actor.owner_ui(), gone)
    click(view, sort("change"))
    click(view, level("category"))
    assert text(view, @shows) =~ "“Strategy”"
  end

  # User story (#1366, the line of 2026-11-06):
  # As a local portfolio maintainer on a fresh database without any
  # classification,
  # I want the section's stack to draw,
  # so that a missing tree is an empty allocation, not a crash.
  #
  # Acceptance criteria:
  # - With no classification at all, the category stack holds only cash and
  #   the unclassified rest.
  @tag :bare
  test "the stack draws without any classification", %{conn: conn} do
    assert Classifications.list_classifications() == []
    world = base_world(name: "Bare World", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", day(-30))
    security = create_security!(name: "Lone Synthetic Fund")
    buy!(world, security, quantity: "1", price: "100", date: day(-30))
    put_quotes!(security, [{day(-30), "100"}])

    assert conn |> open(values()) |> keys() == ["unclassified", "cash"]
  end

  # User story (#1620):
  # As the operator with a view over a depot nothing is booked in yet,
  # I want „Performance“ in per cent to stand at every level,
  # so that an empty view reads as empty, not as a page that is gone.
  #
  # Acceptance criteria:
  # - At Gesamt, Kategorien and Wertpapiere the section draws, without a line
  #   and without a legend.
  # - At the two levels of lines it says "No values in this period.".
  test "the section stands at every level where nothing is booked", %{conn: conn} do
    world = base_world(name: "Booked World", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", day(-30))
    empty = add_depot(world.portfolio, cash_name: "Giro B", depot_name: "Depot B")
    view = view_over!([empty.depot], [empty.cash])

    for {level, sentence} <- [
          {"total", nil},
          {"category", "No values in this period."},
          {"security", "No values in this period."}
        ] do
      section = item("performance", "row", 1, 1, %{"mode" => "ttwror", "level" => level})
      page = open(conn, address(dashboard!("Empty #{level}", [section], view.id)))

      assert has_element?(page, "#dashboard-performance-section"), level
      refute has_element?(page, "#dashboard-performance-section path.chart-line"), level
      refute has_element?(page, "[data-role='lines-legend']"), level

      if sentence, do: assert(text(page, "[data-role='stack-empty']") == sentence)
    end
  end

  # -- the TTWROR lines ----------------------------------------------------------------

  # User story (I34 step 2, Sprint 31 P2; M6's finding that every warm switch
  # rendered the skeleton first and the chart second):
  # As the operator switching the stacked chart between periods,
  # I want a period whose chart I have seen drawn at once,
  # so that the chart does not flash "computing" for a figure already known.
  #
  # Acceptance criteria:
  # - A switch to a period not yet read holds the chart's place until its walk
  #   lands.
  # - A switch back draws the chart in the render the click answers.
  test "a switch back to a period draws its chart without the placeholder", %{conn: conn} do
    stack_world(gamma_since: day(-380))
    view = open(conn, values())

    switch = &render_hook(view, "set_period", %{"period" => &1})

    waits? = fn html ->
      html |> document() |> Floki.find("#dashboard-performance-section [aria-busy='true']") != []
    end

    legend =
      &(&1
        |> document()
        |> Floki.find("tr[data-band]")
        |> Enum.map(fn row -> text(row, "tr") end))

    one_year = legend.(render(view))
    assert one_year != []

    assert waits?.(switch.("3y"))
    settle(view)
    three_years = legend.(render(view))
    assert three_years != one_year

    for {period, drawn} <- [{"1y", one_year}, {"3y", three_years}] do
      html = switch.(period)
      assert {period, waits?.(html), legend.(html)} == {period, false, drawn}
    end
  end

  # User story (FR-57, I28; board 03 ① and ②):
  # As the operator comparing the parts of my wealth by their return,
  # I want the „% (TTWROR)“ series to keep the level and the filter I chose
  # and to draw one line per band, the view's line bold among them,
  # so that I see which part earned what, not only how the whole did.
  #
  # Acceptance criteria:
  # - From the value stack at „Kategorien“, „% (TTWROR)“ keeps the level: one
  #   line per category (no cash, no unassigned rest) and the view's own line,
  #   bold and first in the legend, as the API's `scale=ttwror` answers the
  #   same request.
  # - A click on a line filters as in the value mode and keeps the level:
  #   Income's sub-category and „Income (direct)“ as lines, „Income“ bold;
  #   Dividends, bought inside the window, starts at a dot, the others do
  #   not. A legend row's link filters too.
  # - „Wertpapiere“ keeps the filter; „Gesamt“ with the filter draws the
  #   filter's line alone, bold. „Wert“ keeps the level and the filter.
  test "the TTWROR series keeps the level and the filter and draws one line per band, the view's bold",
       %{conn: conn} do
    w = stack_world(gamma_since: day(-100))
    income = w.income_category.id
    dividends = w.dividends_category.id
    rows = @lines_legend <> " tbody tr"
    dots = ".stack-line-start"

    view = conn |> open(values()) |> click(series("ttwror"))

    assert has_element?(view, series("ttwror") <> ".is-active")
    assert_at(view, "category", nil)
    assert has_element?(view, @lines <> "[data-level='category']")
    refute has_element?(view, @stack)
    refute has_element?(view, @total)

    assert_same_lines(view, lines(%{"level" => "category"}))
    assert keys(view, rows) == ["total", w.income, w.growth]

    assert text(view, @lines_legend <> " tr[data-band='total'] th") == "View (bold)"

    assert keys(view, dots) == []
    assert text(view, @shows) == "TTWROR per category of “Strategy”, %"

    click(view, "g.stack-line[data-band='#{w.income}']")
    assert_at(view, "category", "All categories › Income")
    assert_same_lines(view, lines(%{"level" => "category", "category_id" => income}))
    assert keys(view, rows) == [w.income, w.dividends, w.direct]
    assert keys(view, dots) == [w.dividends]

    click(view, "#{@lines_legend} tr[data-band='#{w.dividends}'] button", "Dividends")
    assert_at(view, "category", "All categories › Income › Dividends")
    assert_same_lines(view, lines(%{"level" => "category", "category_id" => dividends}))

    click(view, @crumbs <> " button", "Income")
    click(view, level("security"))
    assert_same_lines(view, lines(%{"level" => "security", "category_id" => income}))
    assert keys(view, dots) == ["security:#{w.gamma.id}"]
    refute has_element?(view, "g.stack-line[phx-click]")

    click(view, level("total"))
    assert_same_lines(view, lines(%{"level" => "total", "category_id" => income}))
    assert keys(view, rows) == [w.income]

    click(view, series("value"))
    assert has_element?(view, @stack <> "[data-level='total']")
    assert_at(view, "total", "All categories › Income")

    click(view, @crumbs <> " button", "All categories")
    click(view, series("ttwror"))
    assert has_element?(view, @total <> "[data-chart-mode='ttwror']")
    refute has_element?(view, @lines)
  end
end
