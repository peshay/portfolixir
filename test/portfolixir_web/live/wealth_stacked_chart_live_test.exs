defmodule PortfolixirWeb.WealthStackedChartLiveTest do
  # The value chart on Wealth → Holdings → Performance, stacked by category or
  # by security, and its TTWROR lines (I23, FR-53, FR-56, FR-57): what the page
  # owns, which is the bands read it asks, the address that holds every choice
  # and the clicks. What the chart draws for a given answer is
  # test/portfolixir_web/components/stacked_chart_test.exs.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest).
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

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
      put_quotes!: 2,
      put_rate!: 3,
      rate_day: 0,
      tree!: 1
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      document: 1,
      money: 1,
      node!: 2,
      open: 2,
      settle: 1,
      signed_percent: 1,
      text: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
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
    d0 = days_ago(500)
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
        put_quotes!(security, [{date, price}, {today(), close}])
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

  defp today, do: Clock.today()
  defp days_ago(days), do: Date.add(today(), -days)

  # -- reading the page and the API --------------------------------------------------

  # The bands read for the page's default period.
  defp bands(query \\ %{}),
    do: api_data("/api/v1/performance/bands", Map.merge(%{"period" => "1y"}, query))

  defp lines(query), do: bands(Map.put(query, "scale", "ttwror"))

  defp keys(source, selector \\ "#stack-legend tbody tr"),
    do: source |> document() |> Floki.find(selector) |> Floki.attribute("data-band")

  defp area(key), do: "#performance-figure-stack path.stack-band[data-band='#{key}']"
  defp row(key), do: "#stack-legend tr[data-band='#{key}']"
  defp level(name), do: "[data-role='stack-level'] a[data-level='#{name}']"
  defp series(name), do: "[data-role='chart-series'] button[phx-value-mode='#{name}']"

  defp click(view, selector, text \\ nil) do
    view |> element(selector, text) |> render_click()
    view
  end

  # The view patched to `path`, once the reads of that address have landed.
  defp patched(view, path) do
    assert_patch(view, path)
    settle(view)
  end

  defp assert_at(view, level, crumbs) do
    assert has_element?(view, level(level) <> ".is-active")
    assert text(view, "[data-role='stack-crumbs']") == crumbs
  end

  defp change(nil), do: "—"
  defp change(fraction), do: signed_percent(fraction)

  # The stack on the screen and in the API's answer to the same request: the
  # legend's rows, the top band first, each with the window's last day's
  # value, its share and its change.
  defp assert_same_bands(view, data) do
    assert keys(view) == data["bands"] |> Enum.map(& &1["key"]) |> Enum.reverse()
    assert attribute(view, "#stack-legend", "data-date") == data["end_date"]

    for band <- data["bands"] do
      cells = node!(view, row(band["key"]))
      assert Floki.attribute(cells, "data-end-value") == [band["end_value"]]

      assert {band["key"], text(cells, "[data-role='stack-value']"),
              text(cells, "[data-role='stack-share']"), text(cells, "[data-role='stack-change']")} ==
               {band["key"], money(band["end_value"]),
                Format.percent(Decimal.new(band["share"])) <> "%", change(band["change"])}
    end
  end

  # The lines on the screen and in the API's answer to the same request: the
  # bold line (the API's parent) first, then the lines in the API's order,
  # each drawn and with its last return.
  defp assert_same_lines(view, data) do
    parent = data["parent"]
    lines = [parent | Enum.reject(data["bands"], &(&1["key"] == parent["key"]))]
    assert keys(view, "#lines-legend tbody tr") == Enum.map(lines, & &1["key"])
    assert attribute(view, "#lines-legend", "data-date") == data["end_date"]

    for line <- lines do
      assert text(view, "#lines-legend tr[data-band='#{line["key"]}'] [data-role='line-ttwror']") ==
               change(line["ttwror"])

      assert has_element?(view, "g.stack-line[data-band='#{line["key"]}']")
    end

    assert keys(view, "g.stack-line--bold") == [parent["key"]]
  end

  # The value chart of the level Total, its drawn ids left out.
  defp value_chart(view) do
    view
    |> element("#performance-figure")
    |> render()
    |> String.replace(~r/chart-[0-9a-f]{12}/, "chart-ID")
  end

  # -- the figures against the API ---------------------------------------------------

  # User story (I23, FR-53; board 01 A):
  # As a local portfolio maintainer reading my wealth on Wealth,
  # I want the value chart stacked by the categories of my classification,
  # with a legend that says each band's value, share and change,
  # so that I see what my wealth is made of, not only how much it is.
  #
  # Acceptance criteria:
  # - `/portfolio?level=category` opens the value chart stacked by category,
  #   for the period 1Y (the page's default), with the bar's level on
  #   "Categories" and the sort on "Size".
  # - The legend reads like the stack, the top band first: the API's bands
  #   for the same request and period in reverse, the largest at the bottom,
  #   each with the API's value, share and change on the window's last day.
  # - The basis line names the classification the stack uses; the section's
  #   own window line is not repeated.
  test "the category stack shows the API's bands for the same period, the largest at the bottom",
       %{conn: conn} do
    w = stack_world()
    view = open(conn, "/portfolio?level=category")

    assert has_element?(view, "#performance-figure-stack[data-level='category']")
    assert has_element?(view, level("category") <> ".is-active")
    assert has_element?(view, "[data-role='stack-sort'] a.is-active[data-sort='size']")

    assert_same_bands(view, bands(%{"level" => "category"}))
    assert keys(view) == ["unclassified", w.growth, w.income, "cash"]
    assert text(view, row("cash") <> " [data-role='stack-value']") == "6,600.00"
    assert text(view, row(w.growth) <> " [data-role='stack-change']") == "+20.0%"

    assert text(view, "[data-role='stack-basis-line']") =~
             "Market value per category of “Strategy”"

    refute has_element?(view, "[data-role='performance-basis']")
  end

  # User story (I23, FR-53; the closing act's money lens, M1):
  # As a local portfolio maintainer whose portfolio is kept in US dollars,
  # I want the stack and the bands read to answer the same figures for the
  # same request,
  # so that my agent and I talk about the same numbers.
  #
  # Acceptance criteria:
  # - With a USD base portfolio, the stack's basis names USD, and each legend
  #   row is the view-less bands read's asked with `base_currency=USD`, the
  #   screen's currency.
  # - The same read without it answers in EUR, so the figures differ: the
  #   screen's currency is the one to ask for.
  test "a USD base portfolio's stack shows the API's bands asked in USD", %{conn: conn} do
    world =
      base_world(name: "Dollar World", currency: "USD", cash_currency: "EUR", depot_name: "Depot")

    d0 = days_ago(500)
    put_rate!("USD", rate_day(), "1.0832")
    deposit!(world, "10000", d0)
    security = create_security!(name: "Alpha Synthetic AG")
    buy!(world, security, quantity: "10", price: "100", date: d0)
    put_quotes!(security, [{d0, "100"}, {today(), "120"}])

    view = open(conn, "/portfolio?level=category")

    usd = bands(%{"level" => "category", "base_currency" => "USD"})
    assert usd["base_currency"] == "USD"
    assert_same_bands(view, usd)
    assert text(view, "[data-role='stack-basis']") =~ "in USD"

    eur = bands(%{"level" => "category"})
    refute Enum.map(eur["bands"], & &1["end_value"]) == Enum.map(usd["bands"], & &1["end_value"])
  end

  # User story (I23, FR-53, FR-56; board 01; the owner's colours of
  # 2026-11-07; plan D-6, board 02 ②):
  # As a local portfolio maintainer,
  # I want a category to wear the same colour on the stack as on the
  # allocation sunburst, and the parts of a filter the palette's,
  # so that I recognise it on both tabs and tell its parts apart.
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
    buy!(w.world, epsilon, quantity: "10", price: "100", date: days_ago(500))
    put_quotes!(epsilon, [{days_ago(500), "100"}, {today(), "150"}])
    assign!(epsilon, w.income_category)

    sunburst = open(conn, "/portfolio?tab=allocation&classification=#{w.tree.id}")

    for {name, color} <- [{"Growth", hd(@palette)}, {"Income", "#112233"}] do
      assert sunburst
             |> document()
             |> Floki.find("path.sunburst-seg[data-label='#{name}']")
             |> Floki.attribute("fill")
             |> hd() == color,
             name
    end

    [first, second, third | _] = @palette
    income = w.income_category.id

    for {address, colors} <- [
          {"level=category&tree=#{w.tree.id}",
           %{
             w.growth => first,
             w.income => "#112233",
             "cash" => @cash,
             "unclassified" => @unclassified
           }},
          # Epsilon 1500, Gamma 1050, Beta 900.
          {"level=security&category=#{income}",
           %{
             "security:#{epsilon.id}" => first,
             "security:#{w.gamma.id}" => second,
             "security:#{w.beta.id}" => third
           }},
          # Dividends 1050, Income's own securities 2400.
          {"level=category&category=#{income}", %{w.dividends => first, w.direct => second}}
        ] do
      view = open(conn, "/portfolio?" <> address)
      assert Enum.sort(keys(view)) == Enum.sort(Map.keys(colors)), address

      for {key, color} <- colors do
        assert {key, attribute(view, area(key), "fill")} == {key, color}, address

        assert attribute(view, row(key) <> " .stack-swatch", "style") == "background: #{color}",
               address
      end
    end
  end

  # -- the address and the clicks ----------------------------------------------------

  # User story (I23, FR-53; story workflow: a link handed over):
  # As a local portfolio maintainer who sends a colleague the address,
  # I want every choice of the bar on the address,
  # so that the link reopens the same stack.
  #
  # Acceptance criteria:
  # - Each choice is a link that patches: the sort "Change" adds
  #   `sort=change`, another classification `tree=…`; the TTWROR series
  #   chosen first does not stop a link from opening the value chart.
  # - The address after a filter's click, opened fresh, shows the same
  #   level, sort, filter and legend order; no choice lives only in the page
  #   process.
  # - "Total" drops the sort, keeps the filter (FR-56, board 02 ③) and names
  #   its level („Kategorien“ is the default, so the address names it).
  test "the stack's state is on the address, and a link handed over reopens it", %{conn: conn} do
    w = stack_world()
    tree = "tree=#{w.tree.id}"

    view = conn |> open("/portfolio") |> click(series("value"))
    view |> click(level("category")) |> patched("/portfolio?level=category")

    view
    |> click("[data-role='stack-sort'] a[data-sort='change']")
    |> patched("/portfolio?level=category&sort=change")

    # By change: Growth +20 %, Unclassified +10 %, Cash ±0, Income −2.5 %;
    # the largest at the bottom, so the legend reads from the smallest.
    assert keys(view) == [w.income, "cash", "unclassified", w.growth]

    view
    |> form("#stack-classification-form", %{"tree" => Integer.to_string(w.tree.id)})
    |> render_change()

    patched(view, "/portfolio?level=category&#{tree}&sort=change")

    handed_over = "/portfolio?level=category&#{tree}&category=#{w.income_category.id}&sort=change"
    view |> click(area(w.income)) |> patched(handed_over)
    # Dividends (Gamma) +5 %, Income (direct) (Beta) −10 %: the larger
    # change at the bottom.
    assert keys(view) == [w.direct, w.dividends]

    fresh = open(build_conn(), handed_over)
    assert has_element?(fresh, series("value") <> ".is-active")
    assert has_element?(fresh, "[data-role='stack-sort'] a.is-active[data-sort='change']")
    assert_at(fresh, "category", "All categories › Income")
    assert keys(fresh) == [w.direct, w.dividends]

    assert attribute(fresh, "[data-role='stack-crumbs'] a", "href") ==
             "/portfolio?level=category&#{tree}&sort=change"

    fresh
    |> click(level("total"))
    |> patched("/portfolio?level=total&#{tree}&category=#{w.income_category.id}")
  end

  # User story (I23, FR-53; plan D-4: "Gesamt is today's chart"):
  # As a local portfolio maintainer,
  # I want the level "Total" to be the value chart I know, unchanged,
  # so that the bar adds a choice and takes nothing away.
  #
  # Acceptance criteria:
  # - In the value series at "Total" the bar stands above the chart with no
  #   classification or sort control, and no stack is drawn.
  # - The chart under it is byte for byte the same after a trip through the
  #   category stack and back.
  # - The TTWROR series keeps the bar and its level (FR-57): at „Gesamt“ it
  #   is today's TTWROR line.
  test "Total is today's value chart, unchanged", %{conn: conn} do
    stack_world()
    view = open(conn, "/portfolio?level=total")
    before = value_chart(view)

    assert before =~ ~s(class="security-chart)
    refute has_element?(view, "#performance-figure-stack")
    refute has_element?(view, "#stack-classification-form")
    refute has_element?(view, "[data-role='stack-sort']")

    view |> click(level("category")) |> settle()
    refute has_element?(view, "#performance-figure")

    view |> click(level("total")) |> settle()
    assert value_chart(view) == before

    view |> click(series("ttwror")) |> patched("/portfolio?level=total&scale=ttwror")
    assert has_element?(view, level("total") <> ".is-active")
    assert has_element?(view, "#performance-figure[data-chart-mode='ttwror']")
  end

  # User story (FR-56, FR-57, I28, I29: „Gesamt“ should not be the value
  # series' default; plan D-6):
  # As a local portfolio maintainer opening Wealth and switching its chart to
  # the value,
  # I want the TTWROR line I know first and then the stack by categories, not
  # the single line,
  # so that I see what my wealth is made of without a further click, while
  # my agent's read without a level answers as it always has.
  #
  # Acceptance criteria:
  # - `/portfolio` opens the TTWROR series with its bar at „Gesamt“, the same
  #   figure as at `level=total&scale=ttwror`; a locale or privacy switch
  #   there keeps the plain address, so it reopens the TTWROR series.
  # - „Wert“ opens the value series at „Kategorien“: the API's bands of a
  #   read without `level`. „Gesamt“ is a link to `level=total`, which opens
  #   the single value line, fresh too.
  # - A period on the address is kept by the switch of the series.
  test "Wealth opens on the TTWROR line at Gesamt, the value series at Kategorien",
       %{conn: conn} do
    w = stack_world()
    view = open(conn, "/portfolio")

    assert has_element?(view, "#performance-figure[data-chart-mode='ttwror']")
    assert has_element?(view, level("total") <> ".is-active")

    assert value_chart(open(conn, "/portfolio?level=total&scale=ttwror")) == value_chart(view)

    switches = view |> document() |> Floki.find("a[href*='locale=']") |> Floki.attribute("href")
    assert switches != []
    refute Enum.any?(switches, &(&1 =~ "level"))

    assert attribute(view, level("category"), "href") ==
             "/portfolio?level=category&scale=ttwror"

    view |> click(series("value")) |> patched("/portfolio?level=category")
    assert has_element?(view, level("category") <> ".is-active")
    data = bands()
    assert data["level"] == "category"
    assert_same_bands(view, data)
    assert w.income in keys(view)
    assert attribute(view, level("category"), "href") == "/portfolio?level=category"

    view |> click(level("total")) |> patched("/portfolio?level=total")
    assert has_element?(view, "#performance-figure[data-chart-mode='value']")

    fresh = open(conn, "/portfolio?level=total")
    assert has_element?(fresh, "#performance-figure[data-chart-mode='value']")
    assert has_element?(fresh, level("total") <> ".is-active")

    three_years = open(conn, "/portfolio?level=category&period=3y")

    three_years
    |> click(series("ttwror"))
    |> patched("/portfolio?level=category&scale=ttwror&period=3y")

    assert_same_lines(three_years, lines(%{"level" => "category", "period" => "3y"}))
  end

  # User story (FR-56, I29; board 02 ① to ③; the closing act's design critic,
  # D5):
  # As the operator looking into one category of my wealth, by pointer or by
  # keyboard,
  # I want a click on its band or its legend row to filter the stack to it
  # while the level stays, a breadcrumb that leads up one level at a time, and
  # the focus on the breadcrumb's current item after each step,
  # so that I walk down my tree and back without losing the level I read or
  # my place on the page.
  #
  # Acceptance criteria:
  # - At „Kategorien“ a click on the band „Income“ patches to
  #   `level=category&category=<Income>`: the stack holds Income's
  #   sub-category „Dividends“ and „Income (direct)“, as the API answers
  #   `category_id=<Income>`. „Dividends“ is a filter link again, „Income
  #   (direct)“ is not. Its click shows one band, its own, which opens
  #   nothing more.
  # - The breadcrumb's „Income“ leads one level up, „All categories“ to the
  #   unfiltered stack, each at the level shown.
  # - A level chosen with a filter keeps it: „Wertpapiere“ shows Income's
  #   securities, none of them a filter; „Gesamt“ Income's own line.
  # - The address after a step, opened fresh, shows the same filter, level
  #   and legend.
  # - Each step moves the focus to `#stack-crumbs-current`; a change of sort
  #   on a filtered address moves none.
  test "a click filters and keeps the level, the breadcrumb leads up one level at a time",
       %{conn: conn} do
    w = stack_world()
    income = w.income_category.id
    dividends = w.dividends_category.id
    focus = %{id: "stack-crumbs-current"}

    view = open(conn, "/portfolio?level=category")
    assert text(view, "#stack-crumbs-current") == "All categories"

    view |> click(area(w.income)) |> patched("/portfolio?level=category&category=#{income}")
    assert_push_event(view, "focus-into-view", ^focus)
    assert_at(view, "category", "All categories › Income")
    assert_same_bands(view, bands(%{"level" => "category", "category_id" => income}))
    assert keys(view) == [w.direct, w.dividends]
    assert text(view, "#stack-legend th:first-child") == "Subcategory"
    assert text(view, row(w.direct)) =~ "Income (direct)"
    refute has_element?(view, row(w.direct) <> " a")
    refute has_element?(view, area(w.direct) <> "[phx-click]")

    view
    |> click(row(w.dividends) <> " a", "Dividends")
    |> patched("/portfolio?level=category&category=#{dividends}")

    assert_push_event(view, "focus-into-view", ^focus)
    assert_at(view, "category", "All categories › Income › Dividends")
    assert_same_bands(view, bands(%{"level" => "category", "category_id" => dividends}))
    assert keys(view) == [w.dividends]
    refute has_element?(view, "#stack-legend a")
    refute has_element?(view, "#performance-figure-stack path[phx-click]")

    fresh = open(build_conn(), "/portfolio?level=category&category=#{dividends}")
    assert_at(fresh, "category", "All categories › Income › Dividends")
    assert keys(fresh) == [w.dividends]

    view
    |> click("[data-role='stack-crumbs'] a", "Income")
    |> patched("/portfolio?level=category&category=#{income}")

    assert_push_event(view, "focus-into-view", ^focus)
    assert_at(view, "category", "All categories › Income")

    view
    |> click(level("security"))
    |> patched("/portfolio?level=security&category=#{income}")

    assert_at(view, "security", "All categories › Income")
    assert_same_bands(view, bands(%{"level" => "security", "category_id" => income}))
    refute has_element?(view, "#stack-legend a")
    refute has_element?(view, "#performance-figure-stack path[phx-click]")

    view |> click(level("total")) |> patched("/portfolio?level=total&category=#{income}")
    assert_at(view, "total", "All categories › Income")
    assert_same_bands(view, bands(%{"level" => "total", "category_id" => income}))
    assert keys(view) == [w.income]

    view |> click(level("security")) |> settle()

    view
    |> click("[data-role='stack-crumbs'] a", "All categories")
    |> patched("/portfolio?level=security")

    assert_at(view, "security", "All categories")
    assert "cash" in keys(view)

    fresh = open(build_conn(), "/portfolio?level=security&category=#{income}")
    assert_at(fresh, "security", "All categories › Income")
    assert keys(fresh) == ["security:#{w.beta.id}", "security:#{w.gamma.id}"]
    fresh |> click("[data-role='stack-sort'] a[data-sort='change']") |> settle()
    refute_push_event(fresh, "focus-into-view", ^focus)
  end

  # User story (FR-56, I29; board 02 ① and ④):
  # As the operator who wants to see what my tree files nowhere,
  # I want „Nicht zugeordnet“ to filter like a category, and cash and
  # „Sonstige“ to stay what they are,
  # so that I find the securities still missing a category.
  #
  # Acceptance criteria:
  # - At „Kategorien“ the unassigned band and its legend row are a filter:
  #   `category=unclassified`, the level kept, one band „Unassigned“ as the
  #   API answers `category_id=unclassified`; at „Wertpapiere“ its
  #   securities (Delta). The breadcrumb reads „All categories › Unassigned“.
  # - Cash is no filter, nor is „Other“ when more than eight bands merge,
  #   which takes no palette colour either.
  test "Unassigned is a filter; cash and Other are not", %{conn: conn} do
    w = stack_world()
    view = open(conn, "/portfolio?level=category")

    refute has_element?(view, area("cash") <> "[phx-click]")
    refute has_element?(view, row("cash") <> " a")
    assert has_element?(view, row("unclassified") <> " a")

    view
    |> click(area("unclassified"))
    |> patched("/portfolio?level=category&category=unclassified")

    assert_at(view, "category", "All categories › Unassigned")

    assert_same_bands(
      view,
      bands(%{"level" => "category", "category_id" => "unclassified"})
    )

    assert keys(view) == ["unclassified"]
    refute has_element?(view, "#stack-legend a")

    view
    |> click(level("security"))
    |> patched("/portfolio?level=security&category=unclassified")

    assert_at(view, "security", "All categories › Unassigned")
    assert keys(view) == ["security:#{w.delta.id}"]

    # Nine more categories of one position each.
    tree = tree!("Nine Tree")

    for k <- 1..9 do
      security = create_security!(name: "Position #{k}")
      price = Integer.to_string(100 * k)
      buy!(w.world, security, quantity: "1", price: price, date: days_ago(30))
      assign!(security, category!(tree, "Bucket #{k}"))
    end

    nine = open(conn, "/portfolio?level=category&tree=#{tree.id}")
    assert hd(keys(nine)) == "other"
    refute has_element?(nine, row("other") <> " a")
    refute has_element?(nine, area("other") <> "[phx-click]")
    assert has_element?(nine, area("other") <> ".stack-band--other:not([fill])")
  end

  # User story (FR-56; a stale link):
  # As the operator following a link to a filter whose category was
  # deleted since,
  # I want the same level without the filter,
  # so that the page never shows a stack its address does not name.
  #
  # Acceptance criteria:
  # - `/portfolio?level=security&category=<a deleted id>` replaces the
  #   address once with `/portfolio?level=security` and shows all
  #   securities; a `category` that is no id filters nothing.
  test "a link to a filter that is gone keeps its level without the filter", %{conn: conn} do
    w = stack_world()
    gone = category!(w.tree, "Gone")
    {:ok, _} = Classifications.delete_category(Actor.owner_ui(), gone)

    view = open(conn, "/portfolio?level=security&category=#{gone.id}")
    patched(view, "/portfolio?level=security")
    assert_at(view, "security", "All categories")
    assert "cash" in keys(view)

    view = open(conn, "/portfolio?level=security&category=abc")
    assert_at(view, "security", "All categories")
    assert "cash" in keys(view)
  end

  # User story (#1366, the line of 2026-11-06):
  # As a local portfolio maintainer on a fresh database without any
  # classification,
  # I want Wealth to open on both tabs and its stack to draw,
  # so that a missing tree is an empty allocation, not a crash.
  #
  # Acceptance criteria:
  # - With no classification at all, `/portfolio`, `/portfolio?tab=allocation`
  #   and `/portfolio?level=category` render; the category stack holds only
  #   cash and the unclassified rest.
  @tag :bare
  test "Wealth opens without any classification", %{conn: conn} do
    assert Classifications.list_classifications() == []
    world = base_world(name: "Bare World", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", days_ago(30))
    security = create_security!(name: "Lone Synthetic Fund")
    buy!(world, security, quantity: "1", price: "100", date: days_ago(30))
    put_quotes!(security, [{days_ago(30), "100"}])

    for address <- ["/portfolio", "/portfolio?tab=allocation"] do
      assert conn |> open(address) |> has_element?("#portfolio-overview"), address
    end

    assert conn |> open("/portfolio?level=category") |> keys() == ["unclassified", "cash"]
  end

  # -- the TTWROR lines ----------------------------------------------------------------

  # User story (FR-57, I28; board 03 ① and ②):
  # As the operator comparing the parts of my wealth by their return,
  # I want the „% (TTWROR)“ series to keep the level and the filter I chose
  # and to draw one line per band, the view's line bold among them,
  # so that I see which part earned what, not only how the whole did.
  #
  # Acceptance criteria:
  # - From the value stack at „Kategorien“, „% (TTWROR)“ keeps the level
  #   and patches `scale=ttwror`: one line per category (no cash, no
  #   unassigned rest) and the view's own line, bold and first in the legend,
  #   as the API's `scale=ttwror` answers the same request.
  # - A click on a line filters as in the value mode and keeps the level:
  #   Income's sub-category and „Income (direct)“ as lines, „Income“ bold;
  #   Dividends, bought inside the window, starts at a dot, the others do
  #   not. A legend row's link filters too.
  # - „Wertpapiere“ keeps the filter; „Gesamt“ with the filter draws the
  #   filter's line alone, bold. „Wert“ keeps the level and the filter
  #   (`scale` leaves the address).
  # - An address opened fresh shows the same lines.
  test "the TTWROR series keeps the level and the filter and draws one line per band, the view's bold",
       %{conn: conn} do
    w = stack_world(gamma_since: days_ago(100))
    income = w.income_category.id
    filtered = "/portfolio?level=category&category=#{income}&scale=ttwror"
    dots = "circle.stack-line-start"

    view = open(conn, "/portfolio?level=category")
    view |> click(series("ttwror")) |> patched("/portfolio?level=category&scale=ttwror")

    assert has_element?(view, series("ttwror") <> ".is-active")
    assert_at(view, "category", "All categories")
    assert has_element?(view, "#performance-figure-lines[data-level='category']")
    refute has_element?(view, "#performance-figure-stack")
    refute has_element?(view, "#performance-figure")

    assert_same_lines(view, lines(%{"level" => "category"}))
    assert keys(view, "#lines-legend tbody tr") == ["total", w.income, w.growth]
    assert text(view, "#lines-legend tr[data-band='total'] .lines-legend__name") == "View (bold)"
    assert keys(view, dots) == []
    assert text(view, "[data-role='stack-basis-line']") =~ "TTWROR per category of “Strategy”"
    refute has_element?(view, "[data-role='performance-basis']")

    view |> click("g.stack-line[data-band='#{w.income}']") |> patched(filtered)
    assert_at(view, "category", "All categories › Income")
    data = lines(%{"level" => "category", "category_id" => income})
    assert_same_lines(view, data)
    assert keys(view, "#lines-legend tbody tr") == [w.income, w.dividends, w.direct]
    assert keys(view, dots) == [w.dividends]

    fresh = open(build_conn(), filtered)
    assert_same_lines(fresh, data)
    assert_at(fresh, "category", "All categories › Income")

    view
    |> click("#lines-legend tr[data-band='#{w.dividends}'] a", "Dividends")
    |> patched("/portfolio?level=category&category=#{w.dividends_category.id}&scale=ttwror")

    assert_at(view, "category", "All categories › Income › Dividends")

    assert_same_lines(
      view,
      lines(%{"level" => "category", "category_id" => w.dividends_category.id})
    )

    view |> click("[data-role='stack-crumbs'] a", "Income") |> patched(filtered)

    view
    |> click(level("security"))
    |> patched("/portfolio?level=security&category=#{income}&scale=ttwror")

    assert_same_lines(view, lines(%{"level" => "security", "category_id" => income}))
    assert keys(view, dots) == ["security:#{w.gamma.id}"]
    refute has_element?(view, "g.stack-line[phx-click]")

    view
    |> click(level("total"))
    |> patched("/portfolio?level=total&category=#{income}&scale=ttwror")

    assert_same_lines(view, lines(%{"level" => "total", "category_id" => income}))
    assert keys(view, "#lines-legend tbody tr") == [w.income]

    view |> click(series("value")) |> patched("/portfolio?level=total&category=#{income}")
    assert has_element?(view, "#performance-figure-stack[data-level='total']")
    assert_at(view, "total", "All categories › Income")

    view
    |> click("[data-role='stack-crumbs'] a", "All categories")
    |> patched("/portfolio?level=total")

    view |> click(series("ttwror")) |> patched("/portfolio?level=total&scale=ttwror")
    assert has_element?(view, "#performance-figure[data-chart-mode='ttwror']")
    assert has_element?(view, level("total") <> ".is-active")
    refute has_element?(view, "#performance-figure-lines")
  end
end
