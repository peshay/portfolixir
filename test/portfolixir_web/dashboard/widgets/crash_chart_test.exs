defmodule PortfolixirWeb.Dashboard.Widgets.CrashChartTest do
  # The module of the widget „Crash-Chart“, drawn without a page: the crash
  # benchmark's closes over the period with every crash window shaded and
  # named, each figure compared with the crash routes and the quotes route.
  # The widget on a page, with its period, its pin and no benchmark chosen, is
  # test/portfolixir_web/live/dashboard_crash_chart_test.exs;
  # whether a name fits its window test/browser/dashboard_crash_chart_test.exs.
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (`Portfolixir.LockTable` row 27), and a module
  # that stores a dashboard is in another group.
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import Portfolixir.CrashFixtures,
    only: [choose_crash_benchmark!: 1, crash_world!: 0, manual_window!: 3]

  import Portfolixir.DashboardFixtures, only: [item: 4]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, day: 1, put_quotes!: 2]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, money: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Settings
  alias PortfolixirWeb.Components.ChartAxis
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CrashChart
  alias PortfolixirWeb.Format

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    :ok
  end

  defp date(offset), do: Format.date(day(offset))

  # The widget at `size` over `card`, as the page draws it.
  defp draw(card, size \\ "L", period \\ "1y", depth \\ "dip") do
    [item] = Widget.items([item("crash_chart", size, 1, 1)], nil, [])

    document(
      render_component(&CrashChart.widget/1,
        item: Widget.with_period(item, period, true),
        card: card,
        depth: depth
      )
    )
  end

  @chart "[data-role='crash-chart'] "

  defp keys(drawn, selector),
    do: drawn |> Floki.find(selector) |> Enum.flat_map(&Floki.attribute(&1, "data-key"))

  # Whether each node of `selector` is drawn as the running window.
  defp running(drawn, selector), do: marked(drawn, selector, "is-running")

  # Whether each node of `selector` carries `class`.
  defp marked(drawn, selector, class) do
    for node <- Floki.find(drawn, selector),
        do: class in (node |> Floki.attribute("class") |> hd() |> String.split())
  end

  # Each window's wash as drawn in the plot's 1000 box: its left and right.
  defp washes(drawn) do
    for rect <- Floki.find(drawn, @chart <> "[data-role='plot-span'] rect") do
      [x, width] = for name <- ~w(x width), do: rect |> Floki.attribute(name) |> hd()
      {String.to_float(x), String.to_float(x) + String.to_float(width)}
    end
  end

  # User story (board ux-design-2026-11-25-sprint32/11 ①, ②; Sprint 38 K4:
  # board 02 ③, board 03 „Crash-Chart L · XL“):
  # As the operator who looks at the last falls in their year,
  # I want the crash benchmark's last close as the tile's figure, its first,
  # lowest and highest close beside it, and the closes as the one course every
  # tile draws,
  # so that I see the falls in their context, and no figure of the tile's own.
  #
  # Acceptance criteria:
  # - At L and XL, over 1J and 1M, the figure, its line and its companions are
  #   the closes GET /api/v1/securities/:id/quotes answers over the period
  #   (adjusted_close); XL adds the number of windows drawn.
  # - The course holds those closes, in one form at every width.
  test "the figure, its companions and the course are the quotes route's" do
    %{index: index} = crash_world!()

    for {period, windows} <- [{"1y", 2}, {"1m", 1}], size <- ~w(L XL) do
      read = CrashChart.read(period)
      drawn = draw(read, size, period)
      quotes = api_data("/api/v1/securities/#{index.id}/quotes?from=#{read.from}&to=#{read.to}")
      closes = Enum.map(quotes, &Decimal.new(&1["adjusted_close"]))
      dates = Enum.map(quotes, &Format.date(Date.from_iso8601!(&1["date"])))

      shown =
        for selector <- ["[data-slot='figure']", "[data-slot='line']"] do
          text(drawn, selector)
        end

      assert {period, size, shown} ==
               {period, size,
                [
                  money(List.last(closes)) <> " EUR",
                  "Synthetic Crash Index · Schlusskurs " <> List.last(dates)
                ]}

      companions = [
        "Erster · #{hd(dates)} #{money(hd(closes))}",
        "Tief #{money(Enum.min(closes, Decimal))}",
        "Hoch #{money(Enum.max(closes, Decimal))}"
      ]

      counted = if size == "XL", do: ["Fenster im Zeitraum #{windows}"], else: []

      assert {period, size, texts(drawn, "[data-slot='companions'] [data-role^='crash-chart-']")} ==
               {period, size, companions ++ counted}

      assert attribute(drawn, @chart <> "figure[data-chart='course']", "data-points") ==
               "#{length(closes)}"

      assert Floki.find(drawn, "[data-form='compact']") == []
    end

    assert Date.diff(CrashChart.read("1m").from, day(0)) in -31..-28
  end

  # User story (Sprint 38 K4; board 02 ③, board 03 „Crash-Chart“):
  # As the operator whose own falls lie across the crash benchmark's,
  # I want every window that touches the period drawn as a wash of its own,
  # the running one stronger, and named whole under the plot,
  # so that no window hides another or is named by colour alone.
  #
  # Acceptance criteria:
  # - The windows of GET /api/v1/crashes that overlap the period, oldest
  #   first, one begun before it too; a window inside another keeps its wash
  #   inside the other's.
  # - The legend names each with its depth in a word, its dates and its fall,
  #   the running one „seit <Start>, läuft“ and how far the last close is below
  #   its high; one stored by hand has no depth and no fall, and says
  #   „manuell“ there, or its wash would read as a crash's.
  # - On the plot a window's name stands at its start, so one begun before
  #   the period has none there: a named window by its name, the running one
  #   by its fall.
  test "every window is a wash, a legend row, and a name where its start is drawn" do
    %{keys: keys} = crash_world!()
    early = manual_window!("Synthetic early fall", -40, -20)
    inner = manual_window!("Synthetic inner fall", -20, -8)

    listed = api_data("/api/v1/crashes")

    assert Enum.sort(Enum.map(listed["detected"] ++ listed["manual"], & &1["key"])) ==
             Enum.sort([early, inner | Map.values(keys)])

    windows = [
      {keys.dip, "Synthetic dip · Crash · #{date(-60)} – #{date(-35)} · −15,4\u00A0%",
       "Synthetic dip"},
      {early, "Synthetic early fall · manuell · #{date(-40)} – #{date(-20)}",
       "Synthetic early fall"},
      {keys.running,
       "Crash · seit #{date(-35)}, läuft · −12,2\u00A0%, zuletzt 9,9\u00A0% unter dem Hoch",
       "läuft −12,2\u00A0%"},
      {inner, "Synthetic inner fall · manuell · #{date(-20)} – #{date(-8)}",
       "Synthetic inner fall"}
    ]

    for {period, begun_before} <- [{"1y", []}, {"1m", [early, keys.running]}], size <- ~w(L XL) do
      drawn = period |> CrashChart.read() |> draw(size, period)
      expected = if period == "1m", do: tl(windows), else: windows
      expected_keys = for {key, _legend, _name} <- expected, do: key
      row = "[data-role='crash-chart-legend-row']"

      assert {period, size, keys(drawn, @chart <> "[data-role='plot-span']")} ==
               {period, size, expected_keys}

      assert {period, size, Enum.zip(keys(drawn, row), texts(drawn, row))} ==
               {period, size, for({key, legend, _name} <- expected, do: {key, legend})}

      label = @chart <> "[data-role='plot-span-label']"

      assert {period, size, Enum.zip(keys(drawn, label), texts(drawn, label))} ==
               {period, size,
                for({key, _legend, name} <- expected, key not in begun_before, do: {key, name})}

      # Four windows are named whole; more are counted, in the next case.
      assert texts(drawn, "[data-role='crash-chart-legend-rest']") == []

      stronger = Enum.map(expected_keys, &(&1 == keys.running))
      assert running(drawn, @chart <> "[data-role='plot-span']") == stronger
      assert running(drawn, "[data-role='crash-chart-swatch']") == stronger

      [{outer_left, outer_right}, {left, right}] = drawn |> washes() |> Enum.take(-2)
      assert outer_left <= left and left < right and right <= outer_right
    end
  end

  # User story (Sprint 44 C1; ADR-0058's amendment of 2027-01-01, J1; board
  # ux-design-2027-01-01-sprint44/01 ②):
  # As the operator who looks for more moments than the crashes,
  # I want the falls from 5 % drawn beside those from 10 %, paler and named
  # „Dip“, and a switch that leaves them out,
  # so that I see every fall of the market and never take a dip for a crash.
  #
  # Acceptance criteria:
  # - „Ab 5 %“ draws the windows of GET /api/v1/crashes?min_depth=dip, each
  #   dip's wash and swatch paler; the legend says „Dip“ or „Crash“, so the
  #   two are told apart without the shade.
  # - „Ab 10 %“ draws the windows of GET /api/v1/crashes and counts them.
  # - The running dip says how far the last close is below its high: 100 at
  #   the high, 97 today, so 3 %; a period that ends before today cannot say.
  test "the dips stand beside the crashes, paler and by name, and the switch leaves them out" do
    index = create_security!(name: "Synthetic Dip Index", ticker: "SDX")

    closes = [
      {-300, "90"},
      {-280, "84"},
      {-260, "91"},
      {-200, "78"},
      {-150, "92"},
      {-30, "100"},
      {-10, "94"},
      {-1, "97"}
    ]

    put_quotes!(index, for({offset, close} <- closes, do: {day(offset), close}))

    choose_crash_benchmark!(index)
    [dip, crash, running] = for start <- [-300, -260, -30], do: "d:#{index.id}:#{day(start)}"
    card = CrashChart.read("1y")

    for {depth, keys, pale, legend} <- [
          {"dip", [dip, crash, running], [true, false, true],
           [
             "Dip · #{date(-300)} – #{date(-260)} · −6,7\u00A0%",
             "Crash · #{date(-260)} – #{date(-150)} · −14,3\u00A0%",
             "Dip · seit #{date(-30)}, läuft · −6,0\u00A0%, zuletzt 3,0\u00A0% unter dem Hoch"
           ]},
          {"crash", [crash], [false], ["Crash · #{date(-260)} – #{date(-150)} · −14,3\u00A0%"]}
        ] do
      listed = api_data("/api/v1/crashes?min_depth=#{depth}")["detected"]
      drawn = draw(card, "XL", "1y", depth)
      row = "[data-role='crash-chart-legend-row']"

      assert {depth, keys} == {depth, Enum.map(listed, & &1["key"])}
      assert {depth, keys(drawn, @chart <> "[data-role='plot-span']")} == {depth, keys}

      assert {depth, Enum.zip(keys(drawn, row), texts(drawn, row))} ==
               {depth, Enum.zip(keys, legend)}

      for selector <- [@chart <> "[data-role='plot-span']", "[data-role='crash-chart-swatch']"],
          do:
            assert(
              {depth, selector, marked(drawn, selector, "is-pale")} == {depth, selector, pale}
            )

      assert text(drawn, "[data-role='crash-chart-count']") ==
               "Fenster im Zeitraum #{length(keys)}"

      assert attribute(drawn, "[data-role='crash-depth'] [aria-pressed='true']", "data-depth") ==
               depth
    end

    assert texts(draw(card), "[data-role='crash-depth'] button") == [
             "Ab 5\u00A0%",
             "Ab 10\u00A0%"
           ]

    ended = CrashChart.read("year:#{day(-30).year}")

    if Date.compare(ended.to, day(0)) == :lt,
      do: refute(ended |> draw() |> text("[data-role='crash-chart-legend']") =~ "zuletzt")
  end

  # User story (the S38 closing act):
  # As the operator whose crash chart reads a long period with many windows,
  # I want the legend to name the newest ones whole and count the rest,
  # so that the legend never squeezes the plot out of its tile.
  #
  # Acceptance criteria:
  # - With six windows in the period the legend names the newest four, oldest
  #   first, and one line under them counts the other two.
  # - Every window keeps its wash on the plot.
  test "the legend names the newest four windows and counts the rest" do
    %{keys: keys} = crash_world!()

    [one, two, three, four] =
      for {name, start, trough} <- [
            {"one", -58, -55},
            {"two", -50, -47},
            {"three", -30, -27},
            {"four", -20, -17}
          ],
          do: manual_window!("Synthetic fall #{name}", start, trough)

    card = CrashChart.read("3m")
    named = [two, keys.running, three, four]

    for size <- ~w(L XL) do
      drawn = draw(card, size, "3m")
      assert keys(drawn, @chart <> "[data-role='plot-span']") == [keys.dip, one | named]
      assert keys(drawn, "[data-role='crash-chart-legend-row']") == named

      assert text(drawn, "[data-role='crash-chart-legend-rest']") ==
               "2 ältere Fenster, alle unter Risiko"
    end
  end

  # User story (the closing act; the design critic):
  # As the operator who reads the crash chart at „Max“,
  # I want the course to start at the benchmark's first close and at most
  # five dates under it,
  # so that the closes are not squeezed against the plot's right edge under
  # a row of decades that run into one another.
  #
  # Acceptance criteria:
  # - At „Max“ (a period from 1900) the plot's first date is the first
  #   close's: no date under the plot lies before its year.
  # - At most five dates stand under the plot.
  test "„Max“ starts at the first close, with at most five dates" do
    crash_world!()
    card = CrashChart.read("max")
    first = hd(card.points).date

    for size <- ~w(L XL) do
      dates = card |> draw(size, "max") |> texts(@chart <> ".chart-plot__date")
      assert length(dates) in 1..5, inspect(dates)

      # „Jul“, „2026“, „Jul“: a month inside a year stands without it.
      years = Regex.scan(~r/\d{4}/, Enum.join(dates, " ")) |> List.flatten()
      assert years != [], inspect(dates)
      assert Enum.all?(years, &(String.to_integer(&1) >= first.year)), inspect(dates)
    end
  end

  # User story (board 11 ①):
  # As the operator whose crash chart reads a period with too few closes, or
  # one the page cannot resolve,
  # I want the chart to say so instead of drawing a line,
  # so that an empty or failed read never looks like a flat price.
  #
  # Acceptance criteria:
  # - Pinned to 1T on a day without a close, the read holds no two closes.
  # - A period that does not resolve today (a year not yet begun) is a failed
  #   read.
  test "too few closes and a period that does not resolve are said, not drawn" do
    crash_world!()

    for {period, role, sentence} <- [
          {"1d", "empty",
           "Zu wenige Schlusskurse der Crash-Benchmark in diesem Zeitraum für eine Linie."},
          {"year:#{day(0).year + 1}", "failed", "Die Crash-Fenster konnten nicht geladen werden."}
        ] do
      drawn = draw(CrashChart.read(period))
      assert {period, texts(drawn, "[data-role='crash-chart-#{role}']")} == {period, [sentence]}
      assert {period, Floki.find(drawn, "[data-role='crash-chart']")} == {period, []}
    end
  end

  # User story (board 11 ①; Sprint 38 K4):
  # As the operator looking at a year of daily closes on the crash chart,
  # I want the line thinned to what the tile can show, never losing the
  # period's lowest and highest close,
  # so that the chart stays light and still shows the extremes its companions
  # name.
  #
  # Acceptance criteria:
  # - With 360 daily closes in 1J, the course holds at most 300 points (the
  #   read keeps all 360).
  # - The highest close is drawn at its round value's height on the axis and
  #   the lowest at its own, though each falls between the points kept by the
  #   step; the companions name both.
  test "a long line is thinned and keeps its lowest and highest close" do
    index = create_security!(name: "Synthetic Daily Index", ticker: "SDI")

    # The highest and the lowest close at odd places of the series, which
    # thinning by every second point would skip.
    put_quotes!(
      index,
      for offset <- -359..0 do
        {day(offset), Map.get(%{-100 => "150", -200 => "50"}, offset, "#{100 + rem(offset, 7)}")}
      end
    )

    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)
    card = CrashChart.read("1y")
    assert length(card.points) == 360

    drawn = draw(card, "XL")
    points = String.to_integer(attribute(drawn, @chart <> "[data-chart='course']", "data-points"))
    assert points <= 300

    path = attribute(drawn, @chart <> "[data-role='plot-course']", "d")
    ys = for [_, y] <- Regex.scan(~r/[ML][-\d.]+ ([-\d.]+)/, path), do: String.to_float(y)
    assert length(ys) == points

    # The plot's box is 1000 high, its foot and top the axis' round ends.
    {lo, hi, _ticks} = ChartAxis.plot_ticks(50.0, 150.0, count: 4)
    at = fn value -> Float.round(1000 - (value - lo) / (hi - lo) * 1000, 1) end
    assert Enum.min(ys) == at.(150.0)
    assert Enum.max(ys) == at.(50.0)

    assert text(drawn, "[data-role='crash-chart-high']") == "Hoch #{money("150")}"
    assert text(drawn, "[data-role='crash-chart-low']") == "Tief #{money("50")}"
  end
end
