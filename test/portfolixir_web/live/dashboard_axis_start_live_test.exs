defmodule PortfolixirWeb.DashboardAxisStartLiveTest do
  # I43 (Sprint 30 W1; board `ux-design-2026-11-15-sprint30/01-axis-start`,
  # answer C; plan D-6, D-1 criterion 2): the section „Performance“ says where
  # its value axis starts. In „Wert“ at „Gesamt“ without a filter it offers
  # „Achse: Ausschnitt · ab 0“, default „Ausschnitt“ (the chart plus the
  # axis-break mark); at „ab 0“ the line meets the stack's top edge at
  # „Kategorien“ day by day. The API is not touched: an axis is not a figure.
  # What the chart draws for either start is
  # components/security_chart_test.exs.
  #
  # group: :dashboards -- it stores the dashboards it opens.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]
  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      chart_payload: 2,
      document: 1,
      open: 2,
      path_points: 1,
      settle: 1,
      text: 1,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      book_cash!: 4,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quotes!: 2,
      tree!: 1
    ]

  # -- the synthetic world ------------------------------------------------------
  #
  # Invented names and figures only. Deposit 10,000 and buy Alpha 10 @ 100
  # and Beta 20 @ 50, 400 days back; each closes every 30 days inside the
  # 1Y window at its own invented price, so the total moves inside the
  # window and its axis does not start at 0. The tree "Strategy" files
  # Alpha under Growth and Beta under Income.

  defp axis_world do
    world = base_world(name: "Axis World", cash_name: "Giro", depot_name: "Depot")
    d0 = day(-400)
    deposit!(world, "10000", d0)

    alpha = create_security!(name: "Alpha Synthetic AG")
    beta = create_security!(name: "Beta Synthetic SE")
    buy!(world, alpha, quantity: "10", price: "100", date: d0)
    buy!(world, beta, quantity: "20", price: "50", date: d0)

    alphas =
      for i <- 0..11, do: {day(30 * i - 360), Integer.to_string(100 + rem(i * 37, 61))}

    betas = for i <- 0..11, do: {day(30 * i - 355), Integer.to_string(40 + rem(i * 23, 29))}
    put_quotes!(alpha, [{d0, "100"} | alphas])
    put_quotes!(beta, [{d0, "50"} | betas])

    tree = tree!("Strategy")
    growth = category!(tree, "Growth")
    assign!(alpha, growth)
    assign!(beta, category!(tree, "Income"))

    %{world: world, growth: growth}
  end

  # The same world with an overdraft (Sprint 30 closing act, design critic,
  # finding 1; the review seed's step 25 has one): 9,000 removed 45 days
  # back puts the cash 1,000 below 0 until 9,000 come back 43 days back, so
  # the stack draws a cash band below 0 on those two days.
  defp overdraw!(world) do
    book_cash!(world, "removal", "9000", day(-45))
    deposit!(world, "9000", day(-43))
  end

  # -- reading the page ----------------------------------------------------------------

  @axis "[data-role='stack-axis']"
  @figure "#dashboard-performance-figure"
  @stack "#performance-figure-stack-section"

  # The address of a dashboard of the section alone, opening at `level` in the
  # series `mode`.
  defp section!(level, mode \\ "value") do
    settings = %{"level" => level, "mode" => mode}
    "/dashboards/#{dashboard!("Axis", [item("performance", "row", 1, 1, settings)]).id}"
  end

  defp switch?(view), do: has_element?(view, @axis)
  defp mark?(view), do: has_element?(view, ".chart-axis-break")

  # The chosen option of the axis switch.
  defp chosen(view),
    do: attribute(view, "#{@axis} button[aria-pressed='true']", "phx-value-axis")

  defp axis(view, start), do: press(view, "#{@axis} button[phx-value-axis='#{start}']")

  defp level(view, level),
    do: press(view, "[data-role='performance-level'] button[phx-value-to='#{level}']")

  # The page after a press, with what it asked for landed.
  defp press(view, selector) do
    view |> element(selector) |> render_click()
    settle(view)
  end

  # The chart's name without the unit it stands in.
  defp name(view), do: attribute(view, @figure <> " svg.security-chart", "aria-label")

  # What the figure draws, without the ids each mount makes.
  defp figure(view) do
    view
    |> element(@figure)
    |> render()
    |> String.replace(~r/chart-[0-9a-f]{12}/, "chart-ID")
  end

  # The value axis: `{label, y}` per tick, from the plot's foot up, `y` in the
  # units its chart is drawn in: the line's gutter writes it in per cent of the
  # drawing's height, the stack's as `data-y`.
  defp line_ticks(view) do
    [_x, _y, _width, height] =
      view |> attribute(@figure <> " svg.security-chart", "viewbox") |> String.split()

    for tick <- view |> document() |> Floki.find(@figure <> " [data-role='plot-value']") do
      "top: " <> percent = attribute_of(tick, "style")
      {text(tick), number(percent) / 100 * number(height)}
    end
  end

  defp stack_ticks(view) do
    for tick <- view |> document() |> Floki.find(@stack <> " [data-role='plot-value']"),
        do: {text(tick), tick |> attribute_of("data-y") |> number()}
  end

  # The amount the height `y` stands for on the axis of `ticks`.
  defp amount([{low, foot} | _] = ticks, y) do
    {high, top} = List.last(ticks)
    low = low |> String.replace(",", "") |> number()
    high = high |> String.replace(",", "") |> number()
    low + (foot - y) / (foot - top) * (high - low)
  end

  defp attribute_of(node, name), do: node |> Floki.attribute(name) |> hd()
  defp number(text), do: text |> String.replace("−", "-") |> Float.parse() |> elem(0)

  # The line's y per drawn day, from the chart's own payload: `[iso date,
  # display, x, y, date]` per point.
  defp line_ys(view) do
    for [date, _display, _x, y | _rest] <- chart_payload(view, @figure)["points"],
        into: %{},
        do: {date, y}
  end

  # The y of every vertex of the stack's areas above zero, or below it, one
  # list per area: the first half its upper edge from left to right, the
  # second its lower edge from right to left.
  defp areas(view, selector) do
    for path <- view |> document() |> Floki.find(@stack <> " " <> selector),
        do: path |> attribute_of("d") |> path_points() |> Enum.map(&elem(&1, 1))
  end

  # The stack per drawn day: the y of its top edge, the highest upper edge of
  # its areas above zero, and how deep its areas below zero reach.
  defp stack_days(view) do
    days =
      view |> attribute(@stack <> " svg[data-points]", "data-points") |> String.to_integer()

    tops =
      view
      |> areas("path.stack-band:not([data-part='negative'])")
      |> Enum.map(&Enum.take(&1, days))
      |> Enum.zip_with(&Enum.min/1)

    depths =
      view
      |> areas("path.stack-band[data-part='negative']")
      |> Enum.map(fn ys ->
        {upper, lower} = Enum.split(ys, days)
        Enum.zip_with(upper, Enum.reverse(lower), &(&2 - &1))
      end)
      |> Enum.zip_with(&Enum.sum/1)

    Enum.zip(tops, if(depths == [], do: List.duplicate(0.0, days), else: depths))
  end

  # User story (I43; board 01 ④, answer C):
  # As the operator reading my wealth at „Gesamt“,
  # I want the value chart to say that its axis does not start at 0, and
  # a switch that draws it from 0,
  # so that a dent does not read as a crash and I need not open the
  # categories to compare.
  #
  # Acceptance criteria:
  # - At „Gesamt“ without a filter in „Wert“ the section offers the switch,
  #   „Window“ chosen, and the chart carries the axis-break mark, its lowest
  #   tick above 0; the chart's name says so.
  # - The switch is absent in „% (TTWROR)“, at a stacked level, under a
  #   filter at „Gesamt“ and in the privacy mode, whose percent axis keeps
  #   the mark.
  # - Neither the stack, which starts at 0, nor the TTWROR carries a mark.
  test "the switch stands at Total in Value only; the mark wherever the axis is cut",
       %{conn: conn} do
    %{growth: growth} = axis_world()
    total = section!("total")
    masked = put_preference_cookie(conn, "portfolixir_privacy", "on")

    table = [
      {conn, total, switch: true, mark: true},
      {conn, section!("total", "ttwror"), switch: false, mark: false},
      {conn, section!("category"), switch: false, mark: false},
      {masked, total, switch: false, mark: true}
    ]

    [total, _ttwror, stack, private] =
      for {conn, path, expected} <- table do
        view = open(conn, path)
        assert {path, switch: switch?(view), mark: mark?(view)} == {path, expected}
        view
      end

    press(stack, "#{@stack} path.stack-band[data-band='category:#{growth.id}']")
    level(stack, "total")
    assert {switch?(stack), mark?(stack)} == {false, false}

    assert chosen(total) == "window"
    assert [{lowest, _y} | _] = line_ticks(total)
    assert name(total) == "Value over time · axis from #{lowest}, not from 0"

    assert [_ | _] = labels = texts(private, @figure <> " [data-role='plot-value']")
    assert Enum.reject(labels, &String.ends_with?(&1, "%")) == []
    assert name(private) =~ ~r/^Value over time · axis from −?[\d.]+%, not from 0$/u
  end

  # User story (I43; board 01 ④, „ab 0“; ADR-0062's amendment of 2027-01-01,
  # point 6):
  # As the operator who switches the axis to „ab 0“,
  # I want the choice kept while I look at the other levels,
  # so that I compare the line with the categories without choosing twice.
  #
  # Acceptance criteria:
  # - „From 0“ starts the axis at „0“ and takes the mark away; the switch is
  #   gone at „Kategorien“ and back at „From 0“ at „Gesamt“.
  # - „Window“ draws the chart as it was; the page opened anew starts there,
  #   and nothing offers to keep the axis.
  test "From 0 stays chosen through the levels, for this look", %{conn: conn} do
    axis_world()
    path = section!("total")
    view = open(conn, path)
    window = figure(view)

    axis(view, "zero")
    assert chosen(view) == "zero"
    assert [{"0", _foot} | _] = line_ticks(view)
    refute mark?(view)
    refute has_element?(view, "[data-role='keep-view']")

    level(view, "category")
    refute switch?(view)
    level(view, "total")
    assert chosen(view) == "zero"

    axis(view, "window")
    assert figure(view) == window

    assert conn |> open(path) |> chosen() == "window"
  end

  # User story (I43; D-1 criterion 2; board 01 ③; Sprint 30 closing act,
  # design critic, finding 1):
  # As the operator comparing „Gesamt“ at „ab 0“ with the stack at
  # „Kategorien“, also in a window with an overdrawn day,
  # I want the line on the stack's own axis, its floor included,
  # so that the two charts of one window read the same.
  #
  # Acceptance criteria (1Y, on each day the bands read answers):
  # - The axis is the stack's: the same round ticks, one step below 0 included
  #   where a band reaches below it.
  # - The line stands at the amount of the stack's top edge, to two of its
  #   currency (each chart prints its heights to two places); on a day with a
  #   band below 0 it runs that band's depth below the edge (the total is the
  #   bands above 0 less the one below).
  test "at From 0 the Total line meets the stack's top edge day by day", %{conn: conn} do
    %{world: world} = axis_world()

    table = [
      {"plain", fn -> :ok end, 0, "0"},
      {"overdrawn on two days", fn -> overdraw!(world) end, 2, "−2,500"}
    ]

    for {row, book, below, lowest} <- table do
      book.()
      total = conn |> open(section!("total")) |> axis("zero")
      stack = open(conn, section!("category"))
      line = line_ys(total)

      dates =
        api_data("/api/v1/performance/bands", level: "category", period: "1y")["dates"]

      days = stack_days(stack)
      assert {row, length(days)} == {row, length(dates)}

      # Enough days, and no flat line: the window moves.
      assert length(dates) > 300
      assert dates |> Enum.map(&line[&1]) |> Enum.uniq() |> length() > 10

      {line_axis, stack_axis} = {line_ticks(total), stack_ticks(stack)}
      assert {row, [{^lowest, _foot} | _]} = {row, line_axis}
      assert Enum.map(line_axis, &elem(&1, 0)) == Enum.map(stack_axis, &elem(&1, 0))

      off =
        for {date, {top, depth}} <- Enum.zip(dates, days),
            drawn = amount(line_axis, line[date]),
            edge = amount(stack_axis, top + depth),
            abs(drawn - edge) > 2,
            do: {date, drawn, edge}

      assert {row, off} == {row, []}
      assert {row, Enum.count(days, fn {_top, depth} -> depth > 0.005 end)} == {row, below}
    end
  end

  # User story (I43; board 01 ④, the price chart):
  # As the operator reading a security's price chart,
  # I want the mark where its axis does not start at 0, without a switch,
  # so that the price chart says the same as the section's Total.
  #
  # Acceptance criteria:
  # - A security closing between 100 and 160 draws the mark on its chart,
  #   and no axis switch.
  test "a security's price chart carries the mark and no switch", %{conn: conn} do
    security = create_security!(name: "Gamma Synthetic NV")
    put_quotes!(security, [{day(-60), "100"}, {day(-30), "160"}, {day(0), "130"}])

    view = open(conn, "/securities/#{security.id}?tab=chart")
    assert mark?(view)
    refute switch?(view)

    assert attribute(view, "svg.security-chart", "aria-label") =~
             ~r/ · axis from [\d.,]+, not from 0$/
  end
end
