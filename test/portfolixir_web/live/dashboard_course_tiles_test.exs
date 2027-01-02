defmodule PortfolixirWeb.DashboardCourseTilesTest do
  # „Gesamtwert“ and „Wertentwicklung“ at every size: each figure, line,
  # companion and course against the routes' answer for the same scope
  # (Everything) and period. The figures themselves are the performance
  # family's tests; what the total leaves out is
  # dashboard_total_excluded_test.exs, how a course is thinned
  # dashboard_line_test.exs, the tile enlarged dashboard_full_size_test.exs,
  # and where a period's link leads
  # test/portfolixir_web/dashboard/widgets/performance_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [has_element?: 2, render_component: 2]

  import Portfolixir.DashboardFixtures,
    only: [dashboard!: 2, item: 5, stacked: 1, starter_path!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      book_cash!: 4,
      buy!: 3,
      cash!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      put_quotes!: 2,
      sell!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      document: 1,
      heard: 2,
      lines: 2,
      node!: 2,
      open: 2,
      signed_percent: 1,
      text: 2,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias PortfolixirWeb.Dashboard.Widgets.Line
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # A year and more of history in EUR, two positions, a sale and cash: every
  # balance and position valued, so the total leaves nothing out. The second
  # deposit lies in every period read here: it raises the value, and neither
  # the return nor the result.
  defp seed do
    world = base_world()
    alpha = create_security!(name: "Alpha Works", ticker: nil)
    beta = create_security!(name: "Beta Lines", ticker: nil)
    deposit!(world, "5000", day(-420))
    buy!(world, alpha, quantity: "10", price: "100", date: day(-400))
    buy!(world, beta, quantity: "20", price: "50", date: day(-390))
    sell!(world, alpha, quantity: "2", price: "130", date: day(-30))
    deposit!(world, "3000", day(-50))

    put_quotes!(
      alpha,
      for(
        {days, close} <- [{400, "100"}, {200, "112"}, {90, "125"}, {1, "120"}, {0, "126"}],
        do: {day(-days), close}
      )
    )

    put_quotes!(
      beta,
      for(
        {days, close} <- [{390, "50"}, {180, "44"}, {60, "47"}, {0, "52"}],
        do: {day(-days), close}
      )
    )

    Map.merge(world, %{alpha: alpha, beta: beta})
  end

  # What stands in a course's place where the period holds one day.
  @one_day "One day: no line. A longer period, such as 1Y, draws one."

  # The address of a stored dashboard of `items` ({kind, size}).
  defp board!(items), do: "/dashboards/#{dashboard!("Courses", stacked(items)).id}"

  defp money(value), do: Format.money(Decimal.new(value)) <> " EUR"
  defp signed(value), do: Format.signed_decimal(Decimal.new(value), 2) <> " EUR"

  defp slot(view, tile, name),
    do: view |> heard(tile <> " [data-slot='#{name}']") |> Enum.join(" ")

  # The colour of the return.
  defp sign(view, tile), do: classes(view, tile <> " [data-role='performance-ttwror']")

  # A tile's companions, {label, figure} in their order.
  defp companions(view, tile) do
    cells = tile <> " [data-slot='companions'] .widget-companions__cell"
    for cell <- view |> document() |> Floki.find(cells), do: {text(cell, "dt"), text(cell, "dd")}
  end

  # The same of „Wertentwicklung“, whose companions are the shared key figures:
  # each with the line under it, its unit, its period or why there is none.
  defp key_figures(view, tile) do
    for cell <- view |> document() |> Floki.find(tile <> " .figure-grid__cell"),
        do: {text(cell, "dt"), Enum.join(heard(cell, "dd"), " ")}
  end

  # The companion of `tile` that is the money-weighted return, with the words
  # beside its figure.
  defp money_weighted(view, tile) do
    (companions(view, tile) ++ key_figures(view, tile))
    |> Enum.find(fn {label, _shown} -> label =~ ~r/^(MWR|IRR)\b/ end)
  end

  # The line an S draws, and the one its values give: a figure per day of the
  # performance read, under `key`.
  defp spark(view, tile),
    do: attribute(view, tile <> " [data-slot='companions'] .widget-spark__course", "d")

  defp spark_of(read, key) do
    values = for day <- read["series"], do: Decimal.new(day[key])

    render_component(&Line.sparkline/1, id: "expected", values: values)
    |> attribute(".widget-spark__course", "d")
  end

  # The value the course in an L's body ends on.
  defp last_point(view, tile) do
    view
    |> attribute(
      tile <> " [data-slot='body'] [data-chart='course'] [data-role='plot-last']",
      "data-value"
    )
    |> Decimal.new()
  end

  # User story (ADR-0062 §1 and its amendments of 2026-12-03, point 1, and
  # 2026-12-08, points 1 and 2):
  # As the operator reading „Gesamtwert“ at any size,
  # I want the total and its period's return, a larger tile more of the same,
  # so that each size says what the agent reads for that scope and period.
  #
  # Acceptance criteria:
  # - Every size: the total and its currency of GET /api/v1/valuation, a link
  #   to „Bestände“ on the same scope and period named with the scope, and the TTWROR of GET
  #   /api/v1/performance under it; no card in the tile. The ⓘ says of the
  #   money-weighted return that it is the base currency's,
  #   exchange rates included (ADR-0034 §3).
  # - S: the value's course in miniature. M: the period's result without what
  #   was paid in, its money-weighted return, under a year the period's MWR,
  #   and the cash quote; no chart. L: M's companions and the value's course on
  #   an axis, ending on the read's end value, which is the total here.
  # - 3M is the span from the day after the date three months back to today.
  test "the total at each size and period, as the routes answer them", %{conn: conn} do
    seed()
    path = board!([{"total_value", "S"}, {"total_value", "M"}, {"total_value", "L"}])
    [small, medium, large] = tiles = for uid <- ["", "-2", "-3"], do: "#dashboard-wealth" <> uid
    valuation = api_data("/api/v1/valuation?include_positions=false")
    total = money(valuation["total_with_cash"])

    from = Clock.today() |> Date.shift(month: -3) |> Date.add(1)
    quarter = "?from=#{from}&to=#{Clock.today()}"

    holdings = starter_path!("holdings")

    for {label, picked, asked, weighted, period} <- [
          {"1Y", "", "?period=1y", {"IRR · 1Y", "irr"}, "1y"},
          {"3M", "?period=3m", quarter, {"MWR · 3M", "mwr"}, "3m"}
        ] do
      read = api_data("/api/v1/performance#{asked}&series=true")
      view = open(conn, path <> picked)

      for tile <- tiles do
        assert {label, tile, slot(view, tile, "figure"), slot(view, tile, "line")} ==
                 {label, tile, "Everything " <> total,
                  signed_percent(read["ttwror"]) <> " TTWROR · " <> label}

        assert {label, tile, attribute(view, tile <> " [data-slot='figure'] a", "href")} ==
                 {label, tile, "#{holdings}?scope=total&period=#{period}"}

        refute has_element?(view, tile <> " .stat"), tile

        assert Enum.any?(
                 lines(view, tile <> " .section-title p[role='tooltip']"),
                 &(&1 =~ ~r/^IRR — .* return in the base currency, exchange-rate changes included/)
               ),
               tile
      end

      assert spark(view, small) == spark_of(read, "value"), label

      {money_weighted, key} = weighted

      expected = [
        {"Result · " <> label, Format.signed_decimal(Decimal.new(read["result"]), 2)},
        {money_weighted, signed_percent(read[key])},
        {"Cash quote", Format.percentage(Decimal.new(valuation["cash_quote"]))}
      ]

      assert {label, key_figures(view, medium)} == {label, expected}
      assert {label, key_figures(view, large)} == {label, expected}

      drawn = view |> node!(medium) |> Floki.filter_out(".widget__head")
      assert Floki.find(drawn, "svg") == [], label

      last = last_point(view, large)
      assert Decimal.equal?(last, Decimal.new(read["end_value"])), label
      assert Decimal.equal?(last, Decimal.new(valuation["total_with_cash"])), label
      body = large <> " [data-slot='body']"
      assert texts(view, body <> " [data-role='plot-value']") != [], label
      assert texts(view, body <> " [data-role='plot-date']") != [], label
    end
  end

  # User story (ADR-0062's amendments of 2026-12-03, point 1, and 2026-12-08,
  # points 1 and 2; Sprint 38's closing act):
  # As the operator reading „Wertentwicklung“ at S or L beside „Gesamtwert“,
  # I want the return, and its own course from zero,
  # so that no line climbs under a negative return because a deposit raised
  # the value.
  #
  # Acceptance criteria:
  # - Both sizes: the TTWROR of GET /api/v1/performance for 1J, S with the
  #   period's label and the view, L with the period's first and last day.
  # - L's companions are the read's IRR, net external flows and end value.
  # - Both courses are the cumulative TTWROR: with a deposit in the period
  #   S's is not the value's, and L's ends on the TTWROR, on an axis in
  #   percent that reaches zero.
  test "the return at S and L, its course not the value's", %{conn: conn} do
    seed()
    view = open(conn, board!([{"performance", "S"}, {"performance", "L"}]))
    read = api_data("/api/v1/performance?period=1y&series=true")
    [small, large] = ["#dashboard-performance", "#dashboard-performance-2"]

    [from, to] =
      for day <- ~w(start_date end_date), do: Format.date(Date.from_iso8601!(read[day]))

    for {tile, line} <- [
          {small, "TTWROR · 1Y · View Everything"},
          {large, "TTWROR · #{from} – #{to}"}
        ] do
      assert {tile, slot(view, tile, "figure"), slot(view, tile, "line"), sign(view, tile)} ==
               {tile, signed_percent(read["ttwror"]), line, ["is-positive"]}
    end

    assert spark(view, small) == spark_of(read, "cumulative_ttwror")
    refute spark(view, small) == spark_of(read, "value")

    assert key_figures(view, large) == [
             {"IRR", signed_percent(read["irr"]) <> " 1Y"},
             {"Net inflows", signed(read["net_external_flows"])},
             {"End value", money(read["end_value"])}
           ]

    assert Decimal.equal?(last_point(view, large), Decimal.new(read["ttwror"]))
    ticks = texts(view, large <> " [data-slot='body'] [data-role='plot-value']")
    assert Enum.all?(ticks, &String.ends_with?(&1, "%"))
    assert Enum.any?(ticks, &(&1 =~ ~r/^0(\.0+)?%$/))
  end

  # User story (#1670, ADR-0034, amendment of 2026-12-24):
  # As the operator whose money was in the period for three days,
  # I want the tiles that show a money-weighted return to say why there is
  # none,
  # so that the dash beside a result is no riddle.
  #
  # Acceptance criteria:
  # - „Gesamtwert“ M and L and „Wertentwicklung“ L draw „—“ where GET
  #   /api/v1/performance answers mwr null with mwr_reason
  #   days_without_money, say why beside it and the rule behind their ⓘ.
  test "a money-weighted return missing for days without money says so", %{conn: conn} do
    world = base_world()
    alpha = create_security!(name: "Alpha Works", ticker: nil)
    deposit!(world, "1000", day(-200))
    book_cash!(world, "removal", "1000", day(-190))
    deposit!(world, "1000", day(-3))
    buy!(world, alpha, quantity: "10", price: "100", date: day(-3))
    put_quotes!(alpha, [{day(-3), "100"}, {day(0), "101"}])

    assert %{"mwr" => nil, "mwr_reason" => "days_without_money", "ttwror" => "0.01"} =
             api_data("/api/v1/performance?period=1y")

    view = open(conn, board!([{"total_value", "M"}, {"total_value", "L"}, {"performance", "L"}]))

    for {tile, label} <- [
          {"#dashboard-wealth", "MWR · 1Y"},
          {"#dashboard-wealth-2", "MWR · 1Y"},
          {"#dashboard-performance", "MWR"}
        ] do
      assert {tile, money_weighted(view, tile)} ==
               {tile, {label, "— no figure, days without money"}}

      assert text(view, tile <> " [data-role='section-info']") =~
               "held no money on more than one in twenty of its days",
             tile
    end
  end

  # User story (the owner's report of 2027-01-01):
  # As the operator who opens a dashboard on 1 January with the period YTD,
  # I want each tile that shows a money-weighted return to say why there is
  # none, in the words of the section „Kennzahlen“,
  # so that the same dash is not explained in one tile and left open in the
  # next.
  #
  # Acceptance criteria:
  # - Over one day „Gesamtwert“ M and L, „Kennzahlen“ M and „Wertentwicklung“
  #   L say it beside the dash, in English and in German.
  # - Over a year each shows its figure and no word.
  test "a money-weighted return missing for a single day says so in every tile", %{conn: conn} do
    seed()

    path =
      board!([
        {"total_value", "M"},
        {"total_value", "L"},
        {"wealth_key_figures", "M"},
        {"performance", "L"}
      ])

    tiles =
      ["#dashboard-wealth", "#dashboard-wealth-2", "#dashboard-wealth-key-figures"] ++
        ["#dashboard-performance"]

    figure = signed_percent(api_data("/api/v1/performance?period=1y")["irr"])
    view = open(conn, path <> "?period=1y")

    # „Kennzahlen“ leaves the period to its head (Sprint 46 W1),
    # „Wertentwicklung“ writes it under the figure, where the reason stands too.
    named = fn
      "#dashboard-wealth" <> uid, name, period when uid in ["", "-2"] -> "#{name} · #{period}"
      _tile, name, _period -> name
    end

    for tile <- tiles do
      shown = if tile == "#dashboard-performance", do: figure <> " 1Y", else: figure
      assert {tile, money_weighted(view, tile)} == {tile, {named.(tile, "IRR", "1Y"), shown}}
    end

    for {reader, day, words} <- [
          {conn, "1D", "no figure, one day only"},
          {german(conn), "1T", "keine Angabe, nur ein Tag"}
        ] do
      view = open(reader, path <> "?period=1d")

      for tile <- tiles do
        assert {tile, money_weighted(view, tile)} ==
                 {tile, {named.(tile, "MWR", day), "— " <> words}}
      end
    end
  end

  # User story (ADR-0062 §1, §12; Sprint 38 K3; Sprint 41 F4):
  # As the operator reading „Wertentwicklung“ at XL,
  # I want its chart by category to be the bands the agent reads,
  # so that the widget and the API never disagree.
  #
  # Acceptance criteria:
  # - The line says what the bands show, in which unit, and the period's TTWROR
  #   of GET /api/v1/performance; the legend holds every band of GET
  #   /api/v1/performance/bands?level=category with its end value.
  # - The footer leads nowhere.
  test "the return by category at XL, each band the route's", %{conn: conn} do
    world = seed()
    tree = tree!("Steering")
    assign!(world.alpha, category!(tree, "Core"))
    assign!(world.beta, category!(tree, "Satellite"))
    view = open(conn, board!([{"performance", "XL"}]))
    tile = "#dashboard-performance"
    read = api_data("/api/v1/performance?period=1y")
    bands = api_data("/api/v1/performance/bands?period=1y&level=category")["bands"]
    assert length(bands) == 3

    assert slot(view, tile, "line") ==
             "Market value per category of “Steering”, EUR TTWROR #{signed_percent(read["ttwror"])}"

    legend = view |> document() |> Floki.find(tile <> " tr[data-role='entry']")

    drawn =
      for row <- legend do
        [key] = Floki.attribute(row, "data-band")
        [end_value] = Floki.attribute(row, "data-end-value")
        {key, end_value, heard(row, "[data-role='stack-value']")}
      end

    assert Enum.sort(drawn) ==
             Enum.sort(
               for band <- bands, value = Decimal.new(band["end_value"]) do
                 {band["key"], value |> Decimal.normalize() |> Format.amount_attribute(),
                  [Format.money(value)]}
               end
             )

    refute has_element?(view, tile <> " .widget__foot a")
  end

  # User story (Sprint 31 UAT, finding 5, and its closing act; Sprint 38's
  # plan, D-4, and closing act):
  # As the operator whose period holds one day, or none,
  # I want a quiet line instead of a plot, the period still named,
  # so that no axis stands around nothing and one day reads as one day.
  #
  # Acceptance criteria:
  # - 1T is today's close against the one before: closes of 100, 110 and 99
  #   on three days read −10 %, a loss, not the −1 % of two; the return's line names
  #   today.
  # - A year before the first booking has no day: the line names that year.
  # - In both no plot is drawn, a line says why, and the figures stay.
  test "a period of one day or none draws no plot and says so", %{conn: conn} do
    fund = create_security!(name: "Day Fund", ticker: nil)
    deliver_untraded!(base_world(), fund, "1", date: day(-30))

    put_quotes!(
      fund,
      for(
        {days, close} <- [{30, "100"}, {2, "100"}, {1, "110"}, {0, "99"}],
        do: {day(-days), close}
      )
    )

    path = board!([{"total_value", "L"}, {"performance", "L"}, {"performance", "XL"}])
    today = Format.date(Clock.today())
    year = Clock.today().year - 4

    for {period, body, change, sign, line} <- [
          {"1d", @one_day, "−10.0% TTWROR · 1D", "is-negative", "TTWROR · #{today} – #{today}"},
          {"year:#{year}", "No day in this period: no line", "0.0% TTWROR · #{year}", "is-flat",
           "TTWROR · #{year}"}
        ] do
      view = open(conn, path <> "?period=" <> period)
      total = "#dashboard-wealth"
      return = "#dashboard-performance"

      assert {period, slot(view, total, "figure"), slot(view, total, "line")} ==
               {period, "Everything 99.00 EUR", change}

      assert {period, slot(view, return, "line"), sign(view, return)} == {period, line, [sign]}
      assert change =~ slot(view, return, "figure")

      for tile <- [total, return] do
        assert {period, tile, slot(view, tile, "body")} == {period, tile, body}
      end

      by_category = return <> "-2"
      assert slot(view, by_category, "line") =~ slot(view, return, "figure")
      assert slot(view, by_category, "body") =~ "no line"

      for tile <- [total, return, by_category],
          do: refute(has_element?(view, tile <> " figure"), "#{period}: #{tile}")
    end
  end

  # User story (the owner's report of 2027-01-01):
  # As the operator who opens a dashboard on 1 January with the period YTD,
  # I want the section „Performance“ to say that the year holds one day,
  # so that an empty pair of axes does not read as a broken chart.
  #
  # Acceptance criteria:
  # - At each level and in both series no plot is drawn and the line says why
  #   and what draws one.
  # - The table under it stays: the values of that day, or the returns.
  # - Over a longer period the plot is drawn and the line is gone.
  test "the section draws no axes around one day", %{conn: conn} do
    seed()
    figure = "#dashboard-performance-section .perf-figure"
    plot = figure <> " :is(.chart-frame, .stack-figure__chart)"
    said = figure <> " [data-role='course-one-day']"

    for level <- ~w(total category security), mode <- ~w(ttwror value) do
      settings = %{"level" => level, "mode" => mode}
      board = dashboard!("#{level} #{mode}", [item("performance", "row", 1, 1, settings)])
      name = "#{level} #{mode}"

      view = open(conn, "/dashboards/#{board.id}?period=1d")
      assert {name, text(view, said)} == {name, @one_day}
      refute has_element?(view, plot), name
      assert has_element?(view, figure <> " table"), name

      view = open(conn, "/dashboards/#{board.id}?period=1y")
      refute has_element?(view, said), name
      assert has_element?(view, plot), name
    end
  end

  # User story (Sprint 38's plan, D-1, exit criterion 7; DESIGN.md → the
  # privacy mode):
  # As the operator who turned the privacy mode on,
  # I want neither tile to show an amount, in its text, on its axis or in a
  # tooltip,
  # so that the large tiles keep the money off a screen others see.
  #
  # Acceptance criteria:
  # - The total, its result, the note's balance, the return's inflows and end
  #   value: masked everywhere in the tile's markup.
  # - The value's axis names nothing and its last point has no value; the
  #   percentages stay, the return's axis too.
  test "in the privacy mode neither tile shows an amount", %{conn: conn} do
    world = seed()

    {:ok, _} =
      Ledger.set_cash_balance(
        Actor.owner_ui(),
        cash!(world.portfolio, "USD Settlement", "USD"),
        %{
          date: day(-5),
          amount: "1850"
        }
      )

    path = board!([{"total_value", "L"}, {"performance", "L"}])
    view = conn |> put_preference_cookie("portfolixir_privacy", "on") |> open(path)
    [total, return] = ["#dashboard-wealth", "#dashboard-performance"]

    # The page was first drawn in this process, with the mode on.
    PrivacyMode.put(false)
    read = api_data("/api/v1/performance?period=1y")
    markup = view |> document() |> Floki.find("#{total}, #{return}") |> Floki.raw_html()

    for amount <- ["1850" | for(key <- ~w(end_value result net_external_flows), do: read[key])] do
      refute markup =~ Format.money(Decimal.abs(Decimal.new(amount))), amount
    end

    assert Enum.uniq(texts(view, total <> " [data-role='plot-value']")) == [""]
    assert attribute(view, total <> " [data-role='plot-last']", "data-value") == nil
    assert slot(view, total, "line") == signed_percent(read["ttwror"]) <> " TTWROR · 1Y"

    assert slot(view, return, "figure") == signed_percent(read["ttwror"])
    ticks = texts(view, return <> " [data-role='plot-value']")
    assert ticks != [] and Enum.all?(ticks, &(&1 =~ ~r/\d%$/))
  end
end
