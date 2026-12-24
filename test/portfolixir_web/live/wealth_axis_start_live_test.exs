defmodule PortfolixirWeb.WealthAxisStartLiveTest do
  # I43 (Sprint 30 W1; board `ux-design-2026-11-15-sprint30/01-axis-start`,
  # answer C; plan D-6, D-1 criterion 2): Wealth's Total says where its axis
  # starts. In „Wert“ at „Gesamt“ without a filter the bar carries „Achse:
  # Ausschnitt · ab 0“, default „Ausschnitt“ (today's chart plus the
  # axis-break mark), „ab 0“ on the address as `axis=zero`; at „ab 0“ the
  # line meets the stack's top edge at „Kategorien“ day by day. The API is
  # not touched: an axis is not a figure. What the chart draws for either
  # start is components/security_chart_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, open: 2, settle: 1, text: 1, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      book_cash!: 4,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      tree!: 1
    ]

  alias Portfolixir.Clock

  # -- the synthetic world ------------------------------------------------------
  #
  # Invented names and figures only. Deposit 10,000 and buy Alpha 10 @ 100
  # and Beta 20 @ 50, 400 days back; each closes every 30 days inside the
  # 1Y window at its own invented price, so the total moves inside the
  # window and its axis does not start at 0. The tree "Strategy" files
  # Alpha under Growth and Beta under Income.
  defp today, do: Clock.today()
  defp days_ago(days), do: Date.add(today(), -days)

  defp axis_world do
    world = base_world(name: "Axis World", cash_name: "Giro", depot_name: "Depot")
    d0 = days_ago(400)
    deposit!(world, "10000", d0)

    alpha = create_security!(name: "Alpha Synthetic AG")
    beta = create_security!(name: "Beta Synthetic SE")
    buy!(world, alpha, quantity: "10", price: "100", date: d0)
    buy!(world, beta, quantity: "20", price: "50", date: d0)

    alphas =
      for i <- 0..11, do: {days_ago(360 - 30 * i), Integer.to_string(100 + rem(i * 37, 61))}

    betas = for i <- 0..11, do: {days_ago(355 - 30 * i), Integer.to_string(40 + rem(i * 23, 29))}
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
    book_cash!(world, "removal", "9000", days_ago(45))
    deposit!(world, "9000", days_ago(43))
  end

  # -- reading the page ----------------------------------------------------------------

  @axis "[data-role='stack-axis']"
  @zero "/portfolio?level=total&axis=zero"

  defp switch?(view), do: has_element?(view, @axis)
  defp mark?(view), do: has_element?(view, "g.chart-axis-break")

  # The chosen option of the axis switch.
  defp chosen(view), do: attribute(view, "#{@axis} a.is-active", "data-axis")

  defp level_link(view, level),
    do: attribute(view, "[data-role='stack-level'] a[data-level='#{level}']", "href")

  defp press(view, selector), do: view |> element(selector) |> render_click()

  # The chart's name without the unit it stands in.
  defp name(view), do: attribute(view, "#performance-figure svg.security-chart", "aria-label")

  # What the figure draws, without the ids each mount makes.
  defp figure(view) do
    view
    |> element("#performance-figure")
    |> render()
    |> String.replace(~r/chart-[0-9a-f]{12}/, "chart-ID")
  end

  # The value axis: `{label, y}` per tick, from the plot's foot up. The line
  # chart writes the height as `y`, the stack as `data-y`.
  defp line_ticks(view), do: ticks(view, "#performance-figure .chart-axis-y", "y")

  defp stack_ticks(view),
    do: ticks(view, "#performance-figure-stack [data-role='plot-value']", "data-y")

  defp ticks(view, selector, height) do
    for tick <- view |> document() |> Floki.find(selector),
        do: {text(tick), tick |> attribute_of(height) |> number()}
  end

  defp attribute_of(node, name), do: node |> Floki.attribute(name) |> hd()
  defp number(text), do: text |> Float.parse() |> elem(0)

  # The line's y per drawn day, from the chart's own payload: `[iso date,
  # display, x, y, date]` per point.
  defp line_ys(view) do
    {_tag, _attributes, [json]} = node!(view, "#performance-figure script[data-chart-payload]")

    for [date, _display, _x, y | _rest] <- json |> Jason.decode!() |> Map.fetch!("points"),
        into: %{},
        do: {date, y}
  end

  # The y of every vertex of the stack's areas above zero, or below it, one
  # list per area: the first half its upper edge from left to right, the
  # second its lower edge from right to left.
  defp areas(view, selector) do
    for path <- view |> document() |> Floki.find("#performance-figure-stack " <> selector) do
      for [_vertex, y] <- Regex.scan(~r/[ML]\s*-?[\d.]+,(-?[\d.]+)/, attribute_of(path, "d")),
          do: number(y)
    end
  end

  # The stack per drawn day: the y of its top edge, the highest upper edge of
  # its areas above zero, and how deep its areas below zero reach.
  defp stack_days(view) do
    days =
      view |> attribute("#performance-figure-stack svg", "data-points") |> String.to_integer()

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
  # - At „Gesamt“ without a filter in „Wert“ the bar offers the switch,
  #   „Window“ chosen, and the chart carries the axis-break mark, its lowest
  #   tick above 0; the chart's name says so.
  # - The switch is absent in „% (TTWROR)“, at a stacked level, under a
  #   filter at „Gesamt“ and in the privacy mode, whose percent axis keeps
  #   the mark at either start.
  # - Neither the stack, which starts at 0, nor the TTWROR carries a mark.
  test "the switch stands at Total in Value only; the mark wherever the axis is cut",
       %{conn: conn} do
    %{growth: growth} = axis_world()
    masked = put_preference_cookie(conn, "portfolixir_privacy", "on")

    table = [
      {conn, "level=total", switch: true, mark: true},
      {conn, "level=total&scale=ttwror&axis=zero", switch: false, mark: false},
      {conn, "level=category&axis=zero", switch: false, mark: false},
      {conn, "level=total&category=#{growth.id}", switch: false, mark: false},
      {masked, "level=total&axis=zero", switch: false, mark: true}
    ]

    [total, _ttwror, _stack, _filtered, private] =
      for {conn, query, expected} <- table do
        view = open(conn, "/portfolio?" <> query)
        assert {query, switch: switch?(view), mark: mark?(view)} == {query, expected}
        view
      end

    assert chosen(total) == "window"
    assert [{lowest, _y} | _] = line_ticks(total)
    assert name(total) == "Value over time · axis from #{lowest}, not from 0"

    assert [_ | _] = labels = texts(private, "#performance-figure .chart-axis-y")
    assert Enum.reject(labels, &String.ends_with?(&1, "%")) == []
    assert name(private) =~ ~r/^Value over time · axis from -?[\d.]+%, not from 0$/
  end

  # User story (I43; board 01 ④, „ab 0“; story workflow: a link handed over):
  # As the operator who switches the axis to „ab 0“ and sends the link,
  # I want the choice on the address,
  # so that the link, a reload and a period switch keep it.
  #
  # Acceptance criteria:
  # - A click on „From 0“ patches `axis=zero` after the level; the axis
  #   starts at „0“ and the mark is gone.
  # - The address opened fresh draws the same chart.
  # - A period chip and the bar's level links keep `axis=zero`; back at
  #   „Gesamt“ the choice is there.
  # - „Window“ drops the parameter: the default is never on the address.
  # - An unknown value falls back to „Window“, and no link carries it.
  test "From 0 rides the address, a link handed over reopens it", %{conn: conn} do
    axis_world()
    view = open(conn, "/portfolio?level=total")
    window = figure(view)

    press(view, "#{@axis} a[data-axis='zero']")
    assert_patch(view, @zero)
    settle(view)

    assert chosen(view) == "zero"
    assert [{"0", _foot} | _] = line_ticks(view)
    refute mark?(view)

    fresh = open(conn, @zero)
    assert figure(fresh) == figure(view)

    press(fresh, "button[phx-value-period='ytd']")
    assert_patch(fresh, @zero <> "&period=ytd")

    press(fresh, "[data-role='stack-level'] a[data-level='category']")
    assert_patch(fresh, "/portfolio?level=category&axis=zero&period=ytd")
    settle(fresh)
    refute switch?(fresh)

    press(fresh, "[data-role='stack-level'] a[data-level='total']")
    assert_patch(fresh, @zero <> "&period=ytd")
    settle(fresh)
    assert chosen(fresh) == "zero"

    press(fresh, "#{@axis} a[data-axis='window']")
    assert_patch(fresh, "/portfolio?level=total&period=ytd")

    odd = open(conn, "/portfolio?level=total&axis=ZERO")
    assert chosen(odd) == "window"
    assert figure(odd) == window
    assert level_link(odd, "category") == "/portfolio?level=category"
  end

  # User story (I43; D-1 criterion 2; board 01 ③; Sprint 30 closing act,
  # design critic, finding 1):
  # As the operator comparing „Gesamt“ at „ab 0“ with the stack at
  # „Kategorien“, also in a window with an overdrawn day,
  # I want the line on the stack's own axis, its floor included,
  # so that the two charts of one window read the same.
  #
  # Acceptance criteria (1Y, on each day the bands read answers):
  # - The axis is the stack's: the same round ticks at the same heights, one
  #   step below 0 included where a band reaches below it.
  # - The line's height is the stack's top edge, to a hundredth of a viewBox
  #   unit (each chart prints two places); on a day with a band below 0 it
  #   runs that band's depth below the edge (the total is the bands above 0
  #   less the one below).
  test "at From 0 the Total line meets the stack's top edge day by day", %{conn: conn} do
    %{world: world} = axis_world()

    table = [
      {"plain", fn -> :ok end, 0, "0"},
      {"overdrawn on two days", fn -> overdraw!(world) end, 2, "-2,500"}
    ]

    for {row, book, below, lowest} <- table do
      book.()
      total = open(conn, @zero)
      stack = open(conn, "/portfolio?level=category")
      line = line_ys(total)

      dates =
        api_data("/api/v1/performance/bands", level: "category", period: "1y")["dates"]

      days = stack_days(stack)
      assert {row, length(days)} == {row, length(dates)}

      # Enough days, and no flat line: the window moves.
      assert length(dates) > 300
      assert dates |> Enum.map(&line[&1]) |> Enum.uniq() |> length() > 10

      off =
        for {date, {top, depth}} <- Enum.zip(dates, days),
            abs(line[date] - (top + depth)) > if(depth > 0, do: 0.02, else: 0.01),
            do: {date, line[date], top, depth}

      assert {row, off} == {row, []}
      assert {row, Enum.count(days, fn {_top, depth} -> depth > 0.005 end)} == {row, below}

      assert {row, [{^lowest, _foot} | _] = line_ticks} = {row, line_ticks(total)}
      assert Enum.map(line_ticks, &elem(&1, 0)) == Enum.map(stack_ticks(stack), &elem(&1, 0))

      for {{label, a}, {label, b}} <- Enum.zip(line_ticks, stack_ticks(stack)),
          do: assert_in_delta(a, b, 0.01, "#{row}: the tick #{label}")
    end
  end

  # User story (I43; board 01 ④, the price chart):
  # As the operator reading a security's price chart,
  # I want the mark where its axis does not start at 0, without a switch,
  # so that the price chart says the same as Wealth's Total.
  #
  # Acceptance criteria:
  # - A security closing between 100 and 160 draws the mark on its chart,
  #   and no axis switch.
  test "a security's price chart carries the mark and no switch", %{conn: conn} do
    security = create_security!(name: "Gamma Synthetic NV")
    put_quotes!(security, [{days_ago(60), "100"}, {days_ago(30), "160"}, {today(), "130"}])

    view = open(conn, "/securities/#{security.id}?tab=chart")
    assert mark?(view)
    refute switch?(view)

    assert attribute(view, "svg.security-chart", "aria-label") =~
             ~r/ · axis from [\d.,]+, not from 0$/
  end
end
