defmodule PortfolixirWeb.DashboardCrashChartWidgetTest do
  # Sprint 32 S5 (I61; board ux-design-2026-11-25-sprint32/11 ①, ②, ③; the
  # owner's description of 2026-11-25): the widget „Crash-Chart“ — the
  # crash benchmark's closes over the period with every crash window
  # shaded and named, the running one stronger — and „Crashes im
  # Vergleich“ with the running fall first and „erholt nach“, and
  # „Erholer nach Crashes“, the rebounders of the last ended windows side
  # by side, each figure
  # compared with the crash routes and the quotes route for the same
  # period. Every name and figure is synthetic.
  #
  # The widgets are drawn from their reads as the page draws them
  # (`render_component/2`): this module chooses the crash benchmark and
  # so runs in group :crash_benchmark, which a module storing a dashboard
  # cannot join; dashboard_theme_kinds_test.exs drives the page itself.
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Settings
  alias PortfolixirWeb.Components.ChartAxis
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CrashChart
  alias PortfolixirWeb.Dashboard.Widgets.Crashes, as: CrashesWidget
  alias PortfolixirWeb.Dashboard.Widgets.Rebounders
  alias PortfolixirWeb.Format

  defp day(offset), do: Date.add(Portfolixir.Clock.today(), offset)

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

  # The widgets are drawn in German here, so the figures are written so.
  defp de(fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", fun)

  defp percent(nil), do: "—"
  defp percent(value), do: de(fn -> Format.signed_percent(Decimal.new(value)) <> "%" end)

  defp money(%Decimal{} = value), do: de(fn -> Format.money(value) end)
  defp money(value), do: money(Decimal.new(value))

  defp item(kind, size, period) do
    [item] =
      [%{"kind" => kind, "size" => size, "col" => 1, "row" => 1}]
      |> Widget.items(nil, [])
      |> Enum.map(&Widget.with_period(&1, period, true))

    item
  end

  defp classes(node), do: node |> Floki.attribute("class") |> Enum.join(" ") |> String.split()

  defp dates(from, to), do: de(fn -> Format.date(from) <> " – " <> Format.date(to) end)

  # A span's wash as drawn in the plot's 1000 box: its left and right.
  defp wash(span) do
    [rect] = Floki.find(span, "rect")
    x0 = rect |> Floki.attribute("x") |> hd() |> String.to_float()
    width = rect |> Floki.attribute("width") |> hd() |> String.to_float()
    %{x0: x0, x1: x0 + width}
  end

  defp draw(fun, assigns) do
    Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn -> render_component(fun, assigns) end)
    |> Floki.parse_document!()
  end

  # The index falls three times — two windows recovered, the third
  # running —, a held security falls with it through both, and one only in
  # the catalogue through the second.
  defp crash_world! do
    world = base_world()
    index = create_security!(name: "Synthetic Crash Index", ticker: "SCI")

    put_quotes!(index, [
      {day(-700), "120"},
      {day(-600), "90"},
      {day(-500), "125"},
      {day(-60), "130"},
      {day(-45), "110"},
      {day(-35), "131"},
      {day(-5), "115"},
      {day(-1), "118"}
    ])

    held = create_security!(name: "Synthetic Holding", ticker: "SHD")

    put_quotes!(held, [
      {day(-700), "50"},
      {day(-650), "30"},
      {day(-600), "35"},
      {day(-560), "45"},
      {day(-512), "48"},
      {day(-60), "60"},
      {day(-50), "52"},
      {day(-5), "58"}
    ])

    # Only in the catalogue, and only through the second window.
    outsider = create_security!(name: "Synthetic Outsider", ticker: "SOU")
    put_quotes!(outsider, [{day(-60), "12"}, {day(-50), "9"}, {day(-5), "11"}])

    deposit!(world, "10000", day(-720))
    buy!(world, held, quantity: "10", price: "45", date: day(-720))
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    {:ok, _} =
      Portfolixir.Crashes.name_window(Actor.owner_ui(), "d:#{index.id}:#{day(-60)}", %{
        "name" => "Synthetic dip"
      })

    index
  end

  # The legend row a window gets under the plot (S38 K4; board 02 ③,
  # board 03 „Crash-Chart“): its name, its dates and its fall, a running
  # one „seit <Start>, läuft“, as GET /api/v1/crashes answers them.
  defp legend_words(window) do
    name = window["name"] || "ohne Namen"
    start = de(fn -> Format.date(Date.from_iso8601!(window["start"])) end)

    dates =
      cond do
        window["provisional"] ->
          "seit #{start}, läuft"

        window["recovered_on"] ->
          "#{start} – " <> de(fn -> Format.date(Date.from_iso8601!(window["recovered_on"])) end)

        true ->
          "#{start} – " <> de(fn -> Format.date(Date.from_iso8601!(window["trough"])) end)
      end

    case window["decline"] do
      nil -> "#{name} · #{dates}"
      decline -> "#{name} · #{dates} · #{percent(decline)}"
    end
  end

  # User story (board 11 ①, ②; Sprint 38 K4: board 02 ③, board 03
  # „Crash-Chart L · XL“):
  # As the operator who looks at the last falls in their year,
  # I want the crash benchmark's last close as the tile's figure, its
  # first, lowest and highest close beside it, the closes as the one
  # course every tile draws with each crash window a wash and an edge, and
  # a line under the plot that names every window whole,
  # so that I see the falls in their context, no window named by colour
  # alone, and no figure of the tile's own.
  #
  # Acceptance criteria:
  # - At L and XL, over 1J and pinned to 1M: the figure is the period's
  #   last close with the benchmark's currency; the line under it names
  #   the benchmark and „Schlusskurs <Datum>“ of that close; the
  #   companions are the first close („Erster · <Datum>“), the lowest
  #   („Tief“) and the highest („Hoch“); XL adds „Fenster im Zeitraum“,
  #   the number of windows drawn. Each equals GET
  #   /api/v1/securities/:id/quotes over the period's from and to
  #   (adjusted_close).
  # - The course is K1's plot (`data-chart='course'`) over those closes;
  #   each window of GET /api/v1/crashes that overlaps the period is one
  #   span, oldest first, the running one `is-running`.
  # - The legend names every one of them whole, with a swatch, in the
  #   spans' order: „<Name> · <Start> – <Ende> · <Fall>“, the running one
  #   „ohne Namen · seit <Start>, läuft · <Fall>“, one that began before
  #   the period too.
  # - Since Sprint 39 W1 the size is one content at every width: the tile
  #   draws no compact form; its legend names the windows at every width.
  test "„Crash-Chart“ L and XL: the last close as the figure, its companions, the windows as washes and a legend" do
    index = crash_world!()
    windows = api("/api/v1/crashes")
    listed = windows["detected"] ++ windows["manual"]

    for {period, expected_keys} <- [
          {"1y", Enum.map([day(-60), day(-35)], &"d:#{index.id}:#{&1}")},
          {"1m", ["d:#{index.id}:#{day(-35)}"]}
        ],
        size <- ~w(L XL) do
      read = CrashChart.read(period)
      doc = draw(&CrashChart.widget/1, item: item("crash_chart", size, period), card: read)

      quotes =
        api("/api/v1/securities/#{index.id}/quotes?from=#{read.from}&to=#{read.to}")

      closes = Enum.map(quotes, &Decimal.new(&1["adjusted_close"]))
      assert length(read.points) == length(closes)

      [first | _] = quotes
      last = List.last(quotes)
      date = fn quote -> de(fn -> Format.date(Date.from_iso8601!(quote["date"])) end) end

      figure = text(Floki.find(doc, "[data-slot='figure'][data-role='crash-chart-last']"))
      assert figure == money(last["adjusted_close"]) <> " " <> read.benchmark.currency

      line = text(Floki.find(doc, "[data-slot='line']"))
      assert line =~ "Synthetic Crash Index"
      assert line =~ "Schlusskurs " <> date.(last)

      assert text(Floki.find(doc, "[data-slot='companions'] [data-role='crash-chart-first']")) ==
               "Erster · #{date.(first)} #{money(first["adjusted_close"])}"

      assert text(Floki.find(doc, "[data-slot='companions'] [data-role='crash-chart-low']")) ==
               "Tief #{money(Enum.min(closes, Decimal))}"

      assert text(Floki.find(doc, "[data-slot='companions'] [data-role='crash-chart-high']")) ==
               "Hoch #{money(Enum.max(closes, Decimal))}"

      count = text(Floki.find(doc, "[data-role='crash-chart-count']"))

      if size == "XL",
        do: assert(count == "Fenster im Zeitraum #{length(expected_keys)}"),
        else: assert(count == "")

      assert [plot] = Floki.find(doc, "[data-role='crash-chart'] figure[data-chart='course']")
      assert hd(Floki.attribute(plot, "data-points")) == to_string(length(closes))

      spans = Floki.find(plot, "[data-role='plot-span']")
      assert Enum.map(spans, &hd(Floki.attribute(&1, "data-key"))) == expected_keys

      rows =
        Floki.find(doc, "[data-role='crash-chart-legend'] [data-role='crash-chart-legend-row']")

      assert Enum.map(rows, &hd(Floki.attribute(&1, "data-key"))) == expected_keys

      for {span, row} <- Enum.zip(spans, rows) do
        key = hd(Floki.attribute(span, "data-key"))
        window = Enum.find(listed, &(&1["key"] == key))
        running? = window["provisional"] == true
        assert running? == "is-running" in classes(span)
        assert text(row) == legend_words(window)
        assert [swatch] = Floki.find(row, "[data-role='crash-chart-swatch']")
        assert running? == "is-running" in classes(swatch)
      end

      # The old drawing is gone: no block of its own, no line of figures
      # under the plot.
      assert Floki.find(doc, ".crash-chart__window, [data-role='crash-chart-summary']") == []

      assert Floki.find(doc, "[data-form='compact']") == []
    end

    assert Date.diff(CrashChart.read("1m").from, day(0)) in -31..-28
  end

  # User story (Sprint 38 K4; board 02 ③: „wo sich zwei überlagern,
  # addiert sich die Tönung“):
  # As the operator whose own fall lies inside the running crash window,
  # I want both drawn as washes over each other, the running one stronger,
  # and both named under the plot,
  # so that two windows that overlap stay two, and neither hides the
  # other.
  #
  # Acceptance criteria:
  # - Pinned to 1M, with a manual window from 20 to 8 days back inside the
  #   running window (which began 35 days back, before the period): two
  #   spans, the running one first and `is-running`, the manual one not;
  #   the manual span lies inside the running one's.
  # - The legend names both whole: „ohne Namen · seit <Start>, läuft ·
  #   <Fall>“ and „<Name> · <Start> – <Tief>“ (a manual window has no
  #   fall).
  test "„Crash-Chart“ draws two overlapping windows, one running, as two washes" do
    index = crash_world!()

    {:ok, _} =
      Portfolixir.Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic inner fall",
        "start" => day(-20),
        "trough" => day(-8)
      })

    windows = api("/api/v1/crashes")
    [manual] = windows["manual"]
    running = Enum.find(windows["detected"], & &1["provisional"])
    assert running["key"] == "d:#{index.id}:#{day(-35)}"

    read = CrashChart.read("1m")

    for size <- ~w(L XL) do
      doc = draw(&CrashChart.widget/1, item: item("crash_chart", size, "1m"), card: read)
      spans = Floki.find(doc, "[data-role='crash-chart'] [data-role='plot-span']")

      assert Enum.map(spans, &hd(Floki.attribute(&1, "data-key"))) ==
               [running["key"], manual["key"]]

      assert Enum.map(spans, &("is-running" in classes(&1))) == [true, false]

      [outer, inner] = Enum.map(spans, &wash/1)
      assert outer.x0 <= inner.x0 and inner.x1 <= outer.x1

      rows = Floki.find(doc, "[data-role='crash-chart-legend-row']")
      assert Enum.map(rows, &text/1) == [legend_words(running), legend_words(manual)]
      assert text(List.last(rows)) == "Synthetic inner fall · " <> dates(day(-20), day(-8))
    end
  end

  # User story (Sprint 38 K4; board 02 ③: „Its name stands on the plot
  # only where it fits whole and crosses no rule; the line under the plot
  # names every span“):
  # As the operator reading the crash chart,
  # I want a window's name on the plot at its start, where it fits inside
  # its window, and every window named whole in the legend in any case,
  # so that a short name reads in place and a long one is never cut.
  #
  # Acceptance criteria:
  # - Over 1J every window begins inside the period, and each has its
  #   name above the plot with its key: a named one its name, the running
  #   one „läuft <Fall>“, a manual one its name.
  # - Pinned to 1M the running window began before the period: its start
  #   is not drawn, so it has no name on the plot; the manual window
  #   inside it has its own.
  # - Every window keeps its legend row, named or not on the plot.
  # - Whether a name fits its room is the browser's to measure
  #   (test/browser/dashboard_crash_chart_test.exs).
  test "„Crash-Chart“ names a window on the plot where its start is drawn" do
    index = crash_world!()

    {:ok, _} =
      Portfolixir.Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic inner fall",
        "start" => day(-20),
        "trough" => day(-8)
      })

    windows = api("/api/v1/crashes")
    [manual] = windows["manual"]
    running = Enum.find(windows["detected"], & &1["provisional"])
    dip = "d:#{index.id}:#{day(-60)}"

    for {period, expected} <- [
          {"1y",
           [
             {dip, "Synthetic dip"},
             {running["key"], "läuft " <> percent(running["decline"])},
             {manual["key"], "Synthetic inner fall"}
           ]},
          {"1m", [{manual["key"], "Synthetic inner fall"}]}
        ],
        size <- ~w(L XL) do
      read = CrashChart.read(period)
      doc = draw(&CrashChart.widget/1, item: item("crash_chart", size, period), card: read)
      labels = Floki.find(doc, "[data-role='crash-chart'] [data-role='plot-span-label']")

      assert Enum.map(labels, &{hd(Floki.attribute(&1, "data-key")), text(&1)}) == expected

      assert length(Floki.find(doc, "[data-role='crash-chart-legend-row']")) ==
               length(Floki.find(doc, "[data-role='crash-chart'] [data-role='plot-span']"))
    end
  end

  # User story (board 11 ①, ②; Sprint 38 K4):
  # As the operator who marked falls of my own as manual windows,
  # I want them on the crash chart too, washed from their start to their
  # low and named under the plot, one that began before the period too,
  # so that the chart shows every window the crash routes hold.
  #
  # Acceptance criteria:
  # - At 1M the chart's spans are the windows of GET /api/v1/crashes
  #   (detected and manual) that overlap the period, oldest first, and the
  #   legend names each in that order; a manual window by its name and its
  #   dates from its start to its trough, with no fall (it has none), one
  #   that began before the period by its own start.
  # - Every width draws the legend (Sprint 39 W1): a manual window is
  #   named there by its dates alone, with no fall it does not have.
  test "„Crash-Chart“ washes the manual windows and names one begun before the period" do
    index = crash_world!()

    {:ok, _} =
      Portfolixir.Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic early fall",
        "start" => day(-40),
        "trough" => day(-20)
      })

    {:ok, _} =
      Portfolixir.Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic late fall",
        "start" => day(-12),
        "trough" => day(-8)
      })

    windows = api("/api/v1/crashes")
    [early, late] = Enum.sort_by(windows["manual"], & &1["start"])
    assert early["name"] == "Synthetic early fall"

    read = CrashChart.read("1m")
    doc = draw(&CrashChart.widget/1, item: item("crash_chart", "XL", "1m"), card: read)

    overlapping =
      (windows["detected"] ++ windows["manual"])
      |> Enum.filter(fn window ->
        # A detected window runs to its recovery (to today while it runs),
        # a manual one to its trough.
        finish =
          cond do
            window["provisional"] -> day(0)
            window["recovered_on"] -> Date.from_iso8601!(window["recovered_on"])
            true -> Date.from_iso8601!(window["trough"])
          end

        Date.compare(Date.from_iso8601!(window["start"]), read.to) != :gt and
          Date.compare(finish, read.from) != :lt
      end)
      |> Enum.sort_by(&Date.from_iso8601!(&1["start"]), Date)

    keys = Enum.map(overlapping, & &1["key"])
    spans = Floki.find(doc, "[data-role='crash-chart'] [data-role='plot-span']")
    assert Enum.map(spans, &hd(Floki.attribute(&1, "data-key"))) == keys
    assert early["key"] in keys and late["key"] in keys
    assert "d:#{index.id}:#{day(-35)}" in keys

    rows = Floki.find(doc, "[data-role='crash-chart-legend-row']")
    assert Enum.map(rows, &text/1) == Enum.map(overlapping, &legend_words/1)

    row = fn key ->
      text(Floki.find(doc, "[data-role='crash-chart-legend-row'][data-key='#{key}']"))
    end

    assert row.(early["key"]) == "Synthetic early fall · " <> dates(day(-40), day(-20))
    assert row.(late["key"]) == "Synthetic late fall · " <> dates(day(-12), day(-8))

    for window <- [early, late] do
      refute row.(window["key"]) =~ "%"
    end

    assert Floki.find(doc, "[data-form='compact']") == []
  end

  # User story (the S38 closing act):
  # As the operator whose crash chart reads a long period with many
  # windows,
  # I want the legend to name the newest ones whole and count the rest,
  # so that the legend never squeezes the plot out of its tile.
  #
  # Acceptance criteria:
  # - With six windows in the period, L and XL name the newest four, in
  #   the legend's order (oldest first), and one line under them counts
  #   the other two: „2 ältere Fenster, alle unter Risiko“.
  # - Every window keeps its wash on the plot.
  # - With four windows or fewer, no such line.
  test "„Crash-Chart“ names the newest four windows and counts the rest" do
    crash_world!()

    for {name, start, trough} <- [
          {"Synthetic fall one", -58, -55},
          {"Synthetic fall two", -50, -47},
          {"Synthetic fall three", -30, -27},
          {"Synthetic fall four", -20, -17}
        ] do
      {:ok, _} =
        Portfolixir.Crashes.create_manual_window(Actor.owner_ui(), %{
          "name" => name,
          "start" => day(start),
          "trough" => day(trough)
        })
    end

    read = CrashChart.read("3m")
    assert length(read.windows) == 6

    for size <- ~w(L XL) do
      doc = draw(&CrashChart.widget/1, item: item("crash_chart", size, "3m"), card: read)

      assert length(Floki.find(doc, "[data-role='crash-chart'] [data-role='plot-span']")) == 6

      rows = Floki.find(doc, "[data-role='crash-chart-legend-row']")

      assert Enum.map(rows, &hd(Floki.attribute(&1, "data-key"))) ==
               read.windows |> Enum.take(-4) |> Enum.map(& &1.key)

      assert text(Floki.find(doc, "[data-role='crash-chart-legend-rest']")) ==
               "2 ältere Fenster, alle unter Risiko"
    end

    {:ok, _} =
      Portfolixir.Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic fall five",
        "start" => day(-10),
        "trough" => day(-9)
      })

    few = CrashChart.read("1m")
    assert length(few.windows) <= 4
    doc = draw(&CrashChart.widget/1, item: item("crash_chart", "L", "1m"), card: few)
    assert Floki.find(doc, "[data-role='crash-chart-legend-rest']") == []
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
  test "„Crash-Chart“ at „Max“ starts at the first close, with at most five dates" do
    crash_world!()
    read = CrashChart.read("max")
    first = hd(read.points).date

    for size <- ~w(L XL) do
      doc = draw(&CrashChart.widget/1, item: item("crash_chart", size, "max"), card: read)

      dates =
        doc |> Floki.find("[data-role='crash-chart'] .chart-plot__date") |> Enum.map(&text([&1]))

      assert length(dates) in 1..5, inspect(dates)

      for date <- dates, year = Regex.run(~r/\d{4}/, date) do
        assert String.to_integer(hd(year)) >= first.year, inspect(dates)
      end
    end
  end

  # User story (board 11 ①):
  # As the operator whose crash chart reads a period with too few closes,
  # or one the page cannot resolve,
  # I want the chart to say so instead of drawing a line,
  # so that an empty or failed read never looks like a flat price.
  #
  # Acceptance criteria:
  # - Pinned to 1T on a day without a close, the read holds no two closes:
  #   „Zu wenige Schlusskurse der Crash-Benchmark …“, no chart drawn.
  # - A period that does not resolve today (a year not yet begun) reads
  #   :error: „Die Crash-Fenster konnten nicht geladen werden.“, no chart.
  test "„Crash-Chart“ says too few closes, and a period that does not resolve" do
    crash_world!()

    read = CrashChart.read("1d")
    assert %{state: :ok, points: points} = read
    assert length(points) < 2

    doc = draw(&CrashChart.widget/1, item: item("crash_chart", "L", "1d"), card: read)

    assert text(Floki.find(doc, "[data-role='crash-chart-empty']")) =~
             "Zu wenige Schlusskurse der Crash-Benchmark"

    assert Floki.find(doc, "[data-role='crash-chart']") == []

    assert CrashChart.read("year:#{day(0).year + 1}") == :error

    doc = draw(&CrashChart.widget/1, item: item("crash_chart", "L", "1y"), card: :error)

    assert text(Floki.find(doc, "[data-role='crash-chart-failed']")) ==
             "Die Crash-Fenster konnten nicht geladen werden."

    assert Floki.find(doc, "[data-role='crash-chart']") == []
  end

  # User story (board 11 ①; Sprint 38 K4):
  # As the operator looking at a year of daily closes on the crash chart,
  # I want the line thinned to what the tile can show, never losing the
  # period's lowest and highest close,
  # so that the chart stays light and still shows the extremes its
  # companions name.
  #
  # Acceptance criteria:
  # - With 360 daily closes in 1J, the course holds at most 300 points (the
  #   read keeps all 360, the quotes route's).
  # - The highest close is drawn at its round value's height on the axis
  #   and the lowest at its own, though each falls between the points kept
  #   by the step; the companions name both as the route answers them.
  test "„Crash-Chart“ thins a long line and keeps its lowest and highest close" do
    world = base_world()
    index = create_security!(name: "Synthetic Daily Index", ticker: "SDI")

    # The highest and the lowest close at odd places of the series, which
    # thinning by every second point would skip.
    closes =
      for offset <- -359..0 do
        close =
          cond do
            offset == -100 -> "150"
            offset == -200 -> "50"
            true -> to_string(100 + rem(offset, 7))
          end

        {day(offset), close}
      end

    put_quotes!(index, closes)
    deposit!(world, "100", day(-360))
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    read = CrashChart.read("1y")

    quotes =
      api("/api/v1/securities/#{index.id}/quotes?from=#{read.from}&to=#{read.to}")

    assert length(read.points) == length(quotes)
    assert length(quotes) == 360

    doc = draw(&CrashChart.widget/1, item: item("crash_chart", "XL", "1y"), card: read)
    [plot] = Floki.find(doc, "[data-role='crash-chart'] figure[data-chart='course']")
    drawn = plot |> Floki.attribute("data-points") |> hd() |> String.to_integer()
    assert drawn <= 300

    path = plot |> Floki.find("[data-role='plot-course']") |> Floki.attribute("d") |> hd()
    ys = for [_, y] <- Regex.scan(~r/[ML][-\d.]+ ([-\d.]+)/, path), do: String.to_float(y)
    assert length(ys) == drawn

    # The plot's box is 1000 high, its foot and top the axis' round ends.
    {lo, hi, _ticks} = ChartAxis.plot_ticks(50.0, 150.0, count: 4)
    at = fn value -> Float.round(1000 - (value - lo) / (hi - lo) * 1000, 1) end
    assert Enum.min(ys) == at.(150.0)
    assert Enum.max(ys) == at.(50.0)

    assert text(Floki.find(doc, "[data-role='crash-chart-high']")) =~ money("150")
    assert text(Floki.find(doc, "[data-role='crash-chart-low']")) =~ money("50")
  end

  # User story (board 11 ③):
  # As the operator comparing the falls,
  # I want the running one first and, for each fall that recovered, after
  # how many days from its low,
  # so that I see how long the last ones took, from the windows' own
  # dates.
  #
  # Acceptance criteria:
  # - The running window is the first row, its dates ending „läuft“ as
  #   the crash chart says it; „erholt nach“ is „—“ for it and,
  #   for each recovered window, the calendar days from its trough to its
  #   recovered_on as GET /api/v1/crashes answers them, „N Tage“ under
  #   „Erholt“ (Sprint 38 C2, as board 03 writes it; „nach N Tagen“
  #   before).
  test "„Crashes im Vergleich“ shows the running fall first and „erholt nach“" do
    crash_world!()
    windows = api("/api/v1/crashes")
    read = CrashesWidget.read("held")

    doc =
      draw(&CrashesWidget.widget/1,
        item: item("crashes", "L", "1y"),
        universe: "held",
        card: read
      )

    rows = Floki.find(doc, "[data-form='wide'] [data-role='crash-window']")
    [first | rest] = rows
    running = Enum.find(windows["detected"], & &1["provisional"])
    assert hd(Floki.attribute(first, "data-key")) == running["key"]
    assert text(Floki.find(first, "[data-role='crash-recovered']")) == "—"

    # The running fall „läuft“, as the crash chart and board 11 ③ say it,
    # not „andauernd“ (the S32 closing act).
    assert text(first) =~ "läuft"
    refute text(doc) =~ "andauernd"

    for row <- rest do
      key = hd(Floki.attribute(row, "data-key"))
      window = Enum.find(windows["detected"] ++ windows["manual"], &(&1["key"] == key))

      expected =
        case window do
          %{"recovered_on" => recovered, "trough" => trough} when is_binary(recovered) ->
            "#{Date.diff(Date.from_iso8601!(recovered), Date.from_iso8601!(trough))} Tage"

          _manual ->
            "—"
        end

      assert text(Floki.find(row, "[data-role='crash-recovered']")) == expected
    end
  end

  # User story (board 11 ③):
  # As the operator who marked a fall by hand on the day a detected one
  # began,
  # I want „Crashes im Vergleich“ to order the windows as the Risk tab
  # does,
  # so that the two lists read the same.
  #
  # Acceptance criteria:
  # - The running window first; then newest first by start; on one start,
  #   the detected window before the manual one. The keys are those of
  #   GET /api/v1/crashes; the table at L draws the first four.
  test "„Crashes im Vergleich“ orders a manual window after the detected one of its day" do
    index = crash_world!()

    {:ok, _} =
      Portfolixir.Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic same-day fall",
        "start" => day(-60),
        "trough" => day(-45)
      })

    {:ok, _} =
      Portfolixir.Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic recent fall",
        "start" => day(-20),
        "trough" => day(-10)
      })

    windows = api("/api/v1/crashes")
    [manual, recent] = Enum.sort_by(windows["manual"], & &1["start"])
    running = Enum.find(windows["detected"], & &1["provisional"])

    doc =
      draw(&CrashesWidget.widget/1,
        item: item("crashes", "L", "1y"),
        universe: "held",
        card: CrashesWidget.read("held")
      )

    keys = fn selector ->
      doc |> Floki.find(selector) |> Enum.map(&hd(Floki.attribute(&1, "data-key")))
    end

    ordered = [
      running["key"],
      recent["key"],
      "d:#{index.id}:#{day(-60)}",
      manual["key"],
      "d:#{index.id}:#{day(-700)}"
    ]

    # The read orders them all; the table at L draws its four rows
    # (Sprint 38 C2, board 03) in that order, at every width since Sprint
    # 39 W1, which drew a compact list of all five in its place under
    # 720 px.
    assert Enum.map(CrashesWidget.read("held").windows, & &1.key) == ordered
    assert keys.("[data-form='wide'] [data-role='crash-window']") == Enum.take(ordered, 4)
    assert keys.("[data-form='compact'] [data-role='crash-window']") == []
  end

  # User story (board 11 ⑤; D-15):
  # As the operator who wants to see what came back after the last
  # crashes,
  # I want the rebounders' lists of the last ended windows side by side,
  # over my holdings or the catalogue, a name in more than one list marked
  # by its name,
  # so that I see the repetition myself, with no score across crashes.
  #
  # Acceptance criteria:
  # - The lists are the ended windows (the running one left out), newest
  #   first, at most three; each list's names and rises equal GET
  #   /api/v1/crashes/:key/rankings?list=rebounders&universe=held&limit=7
  #   (up to seven a column at L and XL, three where an L holds three
  #   windows, Sprint 39 R2; the two ended windows here draw seven).
  # - „Katalog“ reads universe=catalogue.
  # - A name in more than one list carries „mehrfach“, the word also its
  #   tooltip (a narrow column draws a dot); one in one list does not; no
  #   figure is drawn that no list holds.
  # - Its ⓘ names the span (three months from the trough) and
  #   survivorship.
  test "„Erholer nach Crashes“ shows the last ended windows' rebounders side by side" do
    crash_world!()
    windows = api("/api/v1/crashes")

    ended =
      (windows["detected"] ++ windows["manual"])
      |> Enum.reject(& &1["provisional"])
      |> Enum.sort_by(& &1["start"], :desc)
      |> Enum.take(3)
      |> Enum.map(& &1["key"])

    for {universe, size, shown} <- [{"held", "XL", 7}, {"catalogue", "L", 7}] do
      read = Rebounders.read(universe)

      doc =
        draw(&Rebounders.widget/1,
          item: item("rebounders", size, "1y"),
          universe: universe,
          card: read
        )

      lists = Floki.find(doc, "[data-role='rebounders-list']")
      assert Enum.map(lists, &hd(Floki.attribute(&1, "data-key"))) == ended

      names_per_list =
        for list <- lists do
          key = hd(Floki.attribute(list, "data-key"))

          ranking =
            api(
              "/api/v1/crashes/#{URI.encode_www_form(key)}/rankings?list=rebounders" <>
                "&universe=#{universe}&limit=7"
            )

          expected = Enum.take(ranking["entries"], shown)
          rows = Floki.find(list, "[data-role='rebounder']")
          assert length(rows) == length(expected)

          for {row, entry} <- Enum.zip(rows, expected) do
            assert text(Floki.find(row, "bdi")) == entry["security"]["name"]

            assert text(Floki.find(row, "[data-role='rebounder-return']")) ==
                     percent(entry["return"])
          end

          Enum.map(expected, & &1["security"]["name"])
        end

      counts = names_per_list |> List.flatten() |> Enum.frequencies()

      for row <- Floki.find(doc, "[data-role='rebounder']") do
        name = text(Floki.find(row, "bdi"))
        marked? = Floki.find(row, "[data-role='rebounder-repeated']") != []
        assert marked? == counts[name] > 1, name

        if marked? do
          mark = Floki.find(row, "[data-role='rebounder-repeated']")
          assert text(mark) == "mehrfach"
          # A narrow column draws the mark as a dot; its word stays its
          # tooltip (the closing act of Sprint 39).
          assert Floki.attribute(mark, "title") == ["mehrfach"]
        end
      end

      assert Enum.any?(counts, fn {_name, count} -> count > 1 end)

      info = doc |> Floki.find("[data-role='section-info']") |> text()
      assert info =~ "drei Kalendermonate"
      assert info =~ "Survivorship"
    end
  end

  # User story (board 11 ⑤):
  # As the operator reading the rebounders over the catalogue,
  # I want a security that fell further after its low, or did not move,
  # drawn so, with the rise the route answers,
  # so that a list of „Erholer“ never colours a loss as a rebound.
  #
  # Acceptance criteria:
  # - In the list of the window that began 60 days ago, a security whose
  #   last close stands below its low in the window shows the route's
  #   negative rise, drawn negative; one whose close is back at its low
  #   shows 0,0 %, drawn flat; each is
  #   GET /api/v1/crashes/:key/rankings?list=rebounders&universe=catalogue's.
  test "„Erholer nach Crashes“ draws a further fall negative and no move flat" do
    index = crash_world!()
    sinker = create_security!(name: "Synthetic Sinker", ticker: "SSK")
    put_quotes!(sinker, [{day(-60), "20"}, {day(-50), "10"}, {day(-5), "8"}])
    flat = create_security!(name: "Synthetic Flat", ticker: "SFL")
    put_quotes!(flat, [{day(-60), "20"}, {day(-50), "10"}, {day(-5), "10"}])

    key = "d:#{index.id}:#{day(-60)}"

    ranking =
      api(
        "/api/v1/crashes/#{URI.encode_www_form(key)}/rankings?list=rebounders" <>
          "&universe=catalogue&limit=5"
      )

    rise = fn security ->
      Enum.find(ranking["entries"], &(&1["security"]["id"] == security.id))["return"]
    end

    assert Decimal.lt?(Decimal.new(rise.(sinker)), 0)
    assert Decimal.eq?(Decimal.new(rise.(flat)), 0)

    doc =
      draw(&Rebounders.widget/1,
        item: item("rebounders", "XL", "1y"),
        universe: "catalogue",
        card: Rebounders.read("catalogue")
      )

    [list] = Floki.find(doc, "[data-role='rebounders-list'][data-key='#{key}']")

    for {security, class} <- [{sinker, "is-negative"}, {flat, "is-flat"}] do
      [row] = Floki.find(list, "[data-role='rebounder'][data-security-id='#{security.id}']")
      [figure] = Floki.find(row, "[data-role='rebounder-return']")
      assert text(figure) == percent(rise.(security))
      assert class in String.split(hd(Floki.attribute(figure, "class")))
    end
  end

  # User story (board 11 ⑤):
  # As the operator whose agent scopes a dashboard to a view, or whose
  # crash benchmark has not ended a fall yet, or whose read failed,
  # I want the rebounders read over the view's holdings, and an empty or
  # failed read said for what it is,
  # so that no list stands for one the routes do not answer.
  #
  # Acceptance criteria:
  # - „Im Depot“ on a dashboard scoped to a view reads universe
  #   `view:<id>`; its lists equal the rankings route's for that universe.
  # - A benchmark with no ended window: „Kein beendetes Crash-Fenster in
  #   den Schlusskursen der Benchmark.“, no list.
  # - A failed read: „Die Crash-Fenster konnten nicht geladen werden.“
  test "„Erholer nach Crashes“ reads a view's holdings, and says no ended window or a failed read" do
    crash_world!()

    {:ok, view} =
      Portfolixir.Buckets.create_view(Actor.owner_ui(), %{name: "Alles", include_all: true})

    universe = Rebounders.universe("held", view.id)
    assert universe == "view:#{view.id}"
    assert Rebounders.universe("held", nil) == "held"

    read = Rebounders.read(universe)
    assert %{state: :ok, universe: ^universe, lists: [_ | _] = lists} = read
    assert Enum.any?(lists, &(&1.entries != []))

    for list <- lists do
      ranking =
        api(
          "/api/v1/crashes/#{URI.encode_www_form(list.key)}/rankings?list=rebounders" <>
            "&universe=#{universe}&limit=7"
        )

      assert Enum.map(list.entries, & &1.security_id) ==
               Enum.map(ranking["entries"], & &1["security"]["id"])
    end

    # A benchmark whose closes only rise has no window, ended or running.
    rising = create_security!(name: "Synthetic Riser", ticker: "SRS")
    put_quotes!(rising, [{day(-300), "10"}, {day(-100), "20"}, {day(-1), "30"}])
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), rising.id)
    assert %{state: :ok, lists: []} = empty = Rebounders.read("held")

    doc =
      draw(&Rebounders.widget/1,
        item: item("rebounders", "L", "1y"),
        universe: "held",
        card: empty
      )

    assert text(Floki.find(doc, "[data-role='rebounders-empty']")) ==
             "Kein beendetes Crash-Fenster in den Schlusskursen der Benchmark."

    assert Floki.find(doc, "[data-role='rebounders-list']") == []

    failed =
      draw(&Rebounders.widget/1,
        item: item("rebounders", "L", "1y"),
        universe: "held",
        card: :error
      )

    assert text(Floki.find(failed, "[data-role='rebounders-failed']")) ==
             "Die Crash-Fenster konnten nicht geladen werden."
  end
end
