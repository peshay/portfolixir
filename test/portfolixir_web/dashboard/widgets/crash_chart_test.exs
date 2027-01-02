defmodule PortfolixirWeb.Dashboard.Widgets.CrashChartTest do
  # The module of the widget „Dips und Crashes“, drawn without a page: the
  # falls of the crash benchmark by name, with their depth, their durations and
  # their dates, under its closes over the period, each figure compared with the
  # crash routes and the quotes route.
  # The widget on a page, with its period, its pin, the fall chosen and no
  # benchmark chosen, is test/portfolixir_web/live/dashboard_crash_chart_test.exs;
  # how many falls fit a tile test/browser/dashboard_crash_chart_test.exs.
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (`Portfolixir.LockTable` row 27), and a module
  # that stores a dashboard is in another group.
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import Portfolixir.CrashFixtures,
    only: [
      choose_crash_benchmark!: 1,
      crash_world!: 0,
      falls_world!: 0,
      manual_window!: 3
    ]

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
  defp month(offset), do: Format.month(day(offset))
  defp fall_of(share), do: share |> Decimal.new() |> Format.signed_percentage()

  # The widget at `size` over `card`, as the page draws it; `opts` name the
  # switch's depth and the fall chosen.
  defp draw(card, size \\ "row", period \\ "max", opts \\ []) do
    [item] = Widget.items([item("crash_chart", size, 1, 1)], nil, [])
    item = item |> Widget.with_period(period, true) |> Map.put(:full_href, "/dashboards/1?full=x")

    document(
      render_component(&CrashChart.widget/1,
        item: item,
        card: card,
        depth: Keyword.get(opts, :depth, "dip"),
        fall: Keyword.get(opts, :fall)
      )
    )
  end

  @chart "[data-role='crash-chart'] "
  @row "[data-role='fall']"

  defp keys(drawn, selector),
    do: drawn |> Floki.find(selector) |> Enum.flat_map(&Floki.attribute(&1, "data-key"))

  # Each fall as it is read: its name, its depth, how long it took, and the
  # three dates with their distances.
  defp falls(drawn) do
    for fall <- Floki.find(drawn, @row) do
      dates = texts(fall, "[data-role='fall-dates'] > div")

      {text(fall, "[data-role='fall-name']"), text(fall, "[data-role='fall-depth']"),
       text(fall, "[data-role='fall-total']"), dates}
    end
  end

  # Whether each node of `selector` carries `class`.
  defp marked(drawn, selector, class) do
    for node <- Floki.find(drawn, selector),
        do: class in (node |> Floki.attribute("class") |> hd() |> String.split())
  end

  # The parts of each fall's bar, in per cent of the longest.
  defp bars(drawn) do
    for bar <- Floki.find(drawn, "[data-role='fall-bar']") do
      for part <- Floki.find(bar, "i") do
        [style] = Floki.attribute(part, "style")
        [_, width] = Regex.run(~r/\Awidth: ([\d.]+)%\z/, style)
        {part |> Floki.attribute("data-part") |> hd(), String.to_float(width)}
      end
    end
  end

  # User story (Sprint 46 C2; the owner on 2027-01-01: „will lieber sehen wie
  # die dips heißen und wie lange die dauerten und wie tief und wann wieder
  # erholt“; ADR-0062's third amendment of 2027-01-01, point 6; board 01 ⑥):
  # As the operator who looks at the falls of the market,
  # I want each fall by its name, with how deep it went, how long it took down
  # and back up, and when,
  # so that I compare them without reading a chart.
  #
  # Acceptance criteria:
  # - The falls of GET /api/v1/crashes?min_depth=dip stand newest first, each
  #   with its name, its depth, its total duration, and the high, the low and
  #   the recovery with their dates and their distances.
  # - One without a name reads „Dip ab ‹Monat›“ or „Crash ab ‹Monat›“ and links
  #   to the form that names exactly this window; a named one does not.
  # - One still running says so, lasts until today and has no recovery.
  # - A window drawn by hand says „manuell“ in place of a depth, and has neither
  #   a recovery nor a link.
  # - A duration is the days between two stored dates; from 60 days it is
  #   rounded to months.
  test "the falls are listed newest first, each with its depth, its durations and its dates" do
    %{keys: keys} = falls_world!()
    by_hand = manual_window!("Synthetic drawn fall", -600, -520)
    drawn = draw(CrashChart.read("max"))
    listed = api_data("/api/v1/crashes?min_depth=dip")

    newest_first =
      (listed["detected"] ++ listed["manual"])
      |> Enum.sort_by(& &1["start"], :desc)
      |> Enum.map(& &1["key"])

    assert keys(drawn, @row) == newest_first

    assert falls(drawn) == [
             {"Dip ab #{month(-30)}", fall_of("-0.08"), "30 Tage",
              ["Hoch #{date(-30)}", "Tief #{date(-10)} nach 20 Tagen", "Erholt läuft noch"]},
             {"Autumn", fall_of("-0.15"), "2 Monate",
              [
                "Hoch #{date(-400)}",
                "Tief #{date(-380)} nach 20 Tagen",
                "Erholt #{date(-340)} nach 40 Tagen"
              ]},
             {"Synthetic drawn fall", "manuell", "3 Monate",
              ["Beginn #{date(-600)}", "Tief #{date(-520)} nach 3 Mon."]},
             {"Dip ab #{month(-700)}", fall_of("-0.06"), "50 Tage",
              [
                "Hoch #{date(-700)}",
                "Tief #{date(-685)} nach 15 Tagen",
                "Erholt #{date(-650)} nach 35 Tagen"
              ]},
             {"Spring", fall_of("-0.12"), "2 Monate",
              [
                "Hoch #{date(-900)}",
                "Tief #{date(-870)} nach 30 Tagen",
                "Erholt #{date(-830)} nach 40 Tagen"
              ]},
             {"Dip ab #{month(-1100)}", fall_of("-0.07"), "50 Tage",
              [
                "Hoch #{date(-1100)}",
                "Tief #{date(-1085)} nach 15 Tagen",
                "Erholt #{date(-1050)} nach 35 Tagen"
              ]},
             {"Crash ab #{month(-1300)}", fall_of("-0.21"), "3 Monate",
              [
                "Hoch #{date(-1300)}",
                "Tief #{date(-1270)} nach 30 Tagen",
                "Erholt #{date(-1200)} nach 2 Mon."
              ]},
             {"Dip ab #{month(-1500)}", fall_of("-0.06"), "50 Tage",
              [
                "Hoch #{date(-1500)}",
                "Tief #{date(-1480)} nach 20 Tagen",
                "Erholt #{date(-1450)} nach 30 Tagen"
              ]}
           ]

    unnamed = for name <- [:last, :fifth, :third, :second, :first], do: keys[name]
    named = [keys.sixth, by_hand, keys.fourth]

    for fall <- Floki.find(drawn, @row), [key] = Floki.attribute(fall, "data-key") do
      links =
        for link <- Floki.find(fall, "a"),
            do: {Floki.text(link), hd(Floki.attribute(link, "href"))}

      address =
        "/risk?" <> URI.encode_query(form: "name", crash: key) <> "#crash-window-edit-form"

      assert {key, links} ==
               {key, if(key in unnamed, do: [{"Namen geben", address}], else: [])}

      assert key in (unnamed ++ named)
    end
  end

  # User story (Sprint 46 C2; board 01 ⑥):
  # As the operator who compares how long the falls took,
  # I want every fall's bar on one scale, its way down apart from its way back,
  # so that the longest is the longest bar, and I see where the time went.
  #
  # Acceptance criteria:
  # - Each bar is the days from the high to the low and from there to the
  #   recovery, as a share of the longest fall listed, which fills the track.
  # - A running fall's second part says that it is not made up; a window drawn
  #   by hand has its way down alone.
  # - A legend names the parts, the third only where a fall runs.
  test "every bar is on the scale of the longest fall, in two parts" do
    falls_world!()
    manual_window!("Synthetic drawn fall", -600, -550)
    drawn = draw(CrashChart.read("max"))

    assert bars(drawn) == [
             [{"down", 20.0}, {"open", 10.0}],
             [{"down", 20.0}, {"back", 40.0}],
             [{"down", 50.0}],
             [{"down", 15.0}, {"back", 35.0}],
             [{"down", 30.0}, {"back", 40.0}],
             [{"down", 15.0}, {"back", 35.0}],
             [{"down", 30.0}, {"back", 70.0}],
             [{"down", 20.0}, {"back", 30.0}]
           ]

    legend = ["vom Hoch zum Tief", "zurück zum alten Hoch", "noch unter dem alten Hoch"]
    length = "Balkenlänge ist die Dauer"
    assert texts(drawn, "[data-role='falls-legend'] > li") == legend ++ [length]

    ended = draw(CrashChart.read("max"), "row", "max", depth: "crash")
    assert texts(ended, "[data-role='falls-legend'] > li") == Enum.take(legend, 2) ++ [length]
  end

  # User story (Sprint 46 C2; board 01 ⑥):
  # As the operator who opens the widget,
  # I want how far the market is below its high today, how many falls there
  # were, and the deepest and the longest of them, before I read the list,
  # so that one look says where it stands.
  #
  # Acceptance criteria:
  # - The distance is the running fall's `last_decline` of GET /api/v1/crashes,
  #   and where none runs the last close of the quotes route against the highest
  #   before it; the line under it says whether a fall runs.
  # - The count, the deepest and the longest are over the detected falls the list
  #   holds, each of the two with its fall's name; a window drawn by hand is
  #   none of them, and the line under the count names how many the list has, as
  #   the page Risk does (Sprint 46's operator's walk: „Ab 10 %“ said 2 where one
  #   fall was that deep).
  test "the key figures are today's distance to the high, the count, the deepest, the longest" do
    %{index: index} = falls_world!()
    manual_window!("Synthetic drawn fall", -1000, -400)

    figures = fn drawn -> texts(drawn, "[data-role='crash-chart-figures'] dl > div") end
    since = "seit #{month(-1500)}"

    running =
      "/api/v1/crashes?min_depth=dip"
      |> api_data()
      |> Map.fetch!("detected")
      |> Enum.find_value(& &1["last_decline"])

    assert fall_of(running) == fall_of("-0.0625")

    assert figures.(draw(CrashChart.read("max"))) == [
             "Heute unter dem Hoch #{fall_of(running)} Dip läuft",
             "Anzahl 7 #{since} · 1 manuell",
             "Tiefster #{fall_of("-0.21")} Crash ab #{month(-1300)}",
             "Längster 3 Monate Crash ab #{month(-1300)}"
           ]

    # „Ab 10 %“: the dip that runs is none of the crashes.
    assert figures.(draw(CrashChart.read("max"), "row", "max", depth: "crash")) == [
             "Heute unter dem Hoch #{fall_of(running)} kein Crash läuft",
             "Anzahl 3 #{since} · 1 manuell",
             "Tiefster #{fall_of("-0.21")} Crash ab #{month(-1300)}",
             "Längster 3 Monate Crash ab #{month(-1300)}"
           ]

    # A new high, and a close 2 % below it.
    put_quotes!(index, [{day(-1), "200"}, {day(0), "196"}])

    assert ["Heute unter dem Hoch " <> today | _] = figures.(draw(CrashChart.read("max")))
    assert today == "#{fall_of("-0.02")} kein Rückgang läuft"

    # A period that has ended says from when to when it counts.
    year = day(-800).year
    assert ["Heute" <> _, counted | _] = figures.(draw(CrashChart.read("year:#{year}")))
    assert counted =~ ~r/\AAnzahl \d+ 01\.#{year} bis 12\.#{year}( · 1 manuell)?\z/
  end

  # User story (Sprint 46's correctness lens):
  # As the operator who reads how many falls there were since a month,
  # I want no fall counted that began before that month,
  # so that the count and its „seit“ say the same.
  #
  # Acceptance criteria:
  # - „seit“ names the first close's month, or the month of the oldest fall
  #   counted where that one is earlier: a fall under way as the period begins.
  #   A window drawn by hand is not counted and does not move it.
  # - It follows the switch: a fall the list leaves out does not move it.
  test "the count's „seit“ is no later than the oldest fall it counts" do
    index = create_security!(name: "Synthetic Since", ticker: "SYS")

    put_quotes!(index, [
      {day(-900), "100"},
      {day(-420), "104"},
      {day(-400), "98"},
      {day(-300), "105"},
      {day(-60), "80"},
      {day(-10), "106"},
      {day(-1), "107"}
    ])

    choose_crash_benchmark!(index)

    counted = fn period, depth ->
      drawn = draw(CrashChart.read(period), "row", period, depth: depth)
      drawn |> texts("[data-role='crash-chart-figures'] dl > div") |> Enum.at(1)
    end

    from = CrashChart.read("1y").from
    assert counted.("max", "dip") == "Anzahl 2 seit #{month(-900)}"
    assert counted.("1y", "dip") == "Anzahl 2 seit #{month(-420)}"
    assert counted.("1y", "crash") == "Anzahl 1 seit #{Format.month(from)}"

    manual_window!("Synthetic fall before the index", -2000, -1900)
    assert counted.("max", "dip") == "Anzahl 2 seit #{month(-900)} · 1 manuell"
    assert counted.("max", "crash") == "Anzahl 1 seit #{month(-900)} · 1 manuell"
    assert counted.("1y", "dip") == "Anzahl 2 seit #{month(-420)}"
  end

  # User story (Sprint 46's correctness lens; ADR-0058 §2 compares exactly):
  # As the operator who reads a fall's depth beside „Ab 10 %“,
  # I want a fall that stayed just short of a threshold to read short of it,
  # so that the figure never contradicts the switch or the words under it.
  #
  # Acceptance criteria:
  # - A fall of 9.96 % is a dip and reads „−9,96 %“, not „−10,0 %“, in the list,
  #   in „Tiefster“ and over the plot; one of exactly 10 % reads „−10,0 %“.
  # - A last close 4.96 % under the high reads „−4,96 %“ over „kein Rückgang
  #   läuft“.
  # - Any other depth keeps its one decimal.
  test "a depth short of a threshold never reads as if it had reached it" do
    index = create_security!(name: "Synthetic Threshold", ticker: "SYT")
    put_quotes!(index, [{day(-90), "100"}])
    choose_crash_benchmark!(index)

    figures = fn drawn -> texts(drawn, "[data-role='crash-chart-figures'] dl > div") end
    label = @chart <> "[data-role='plot-span-label']"

    for {low, last, depth, today, crash?} <- [
          {"90.04", "95.04", "−9,96\u00A0%", "−4,96\u00A0%", false},
          {"90.004", "95.004", "−9,99\u00A0%", "−4,99\u00A0%", false},
          {"90", "95.06", "−10,0\u00A0%", "−4,9\u00A0%", true},
          {"92.34", "98", "−7,7\u00A0%", "−2,0\u00A0%", false}
        ] do
      put_quotes!(index, [
        {day(-90), "100"},
        {day(-60), low},
        {day(-10), "100"},
        {day(-1), last}
      ])

      drawn = draw(CrashChart.read("max"))
      kind = if crash?, do: "Crash", else: "Dip"
      name = "#{kind} ab #{month(-90)}"

      assert {low, texts(drawn, "[data-role='fall-depth']")} == {low, [depth]}
      assert {low, texts(drawn, label)} == {low, ["#{name} #{depth}"]}
      assert [now, _count, deepest | _] = figures.(drawn)
      assert now == "Heute unter dem Hoch #{today} kein Rückgang läuft"
      assert deepest == "Tiefster #{depth} #{name}"

      listed = if crash?, do: [depth], else: []
      crashes = draw(CrashChart.read("max"), "row", "max", depth: "crash")
      assert {low, texts(crashes, "[data-role='fall-depth']")} == {low, listed}
    end
  end

  # User story (Sprint 46 C2; board 01 ⑥):
  # As the operator whose period holds more falls than a screen,
  # I want the newest five and a button for the others, and in a tile of a
  # fixed height a link that says how many more there are,
  # so that nothing is cut and nothing is missing.
  #
  # Acceptance criteria:
  # - „Zeile“ holds every fall, the sixth and older ones behind „N ältere
  #   zeigen“, a button that names the list it opens; five falls have none.
  # - L and XL hold at most four; a link to the full size counts the rest for
  #   each number of falls the tile may have room for. Where there is no full
  #   size to go to (the edit mode, a preview) the count is text.
  test "„Zeile“ lists every fall, a tile the newest and how many more there are" do
    falls_world!()
    card = CrashChart.read("max")
    drawn = draw(card)

    assert length(Floki.find(drawn, @row)) == 7
    older = "button[data-role='falls-older']"
    assert text(drawn, older) == "2 ältere zeigen 2 ältere ausblenden"
    assert attribute(drawn, older, "aria-expanded") == "false"
    list = attribute(drawn, older, "aria-controls")
    assert Floki.find(drawn, "ol##{list} > li#{@row}") |> length() == 7

    few = draw(CrashChart.read("max"), "row", "max", depth: "crash")
    assert length(Floki.find(few, @row)) == 3
    assert Floki.find(few, older) == []

    for size <- ~w(L XL) do
      tile = draw(card, size)
      assert {size, length(Floki.find(tile, @row))} == {size, 4}
      more = "a[data-role='falls-more']"

      assert {size, texts(tile, more)} ==
               {size, for(rest <- 6..3//-1, do: "#{rest} ältere")}

      assert tile |> Floki.find(more) |> Floki.attribute("href") |> Enum.uniq() ==
               ["/dashboards/1?full=x"]

      assert Floki.find(tile, older) == []
    end

    [item] = Widget.items([item("crash_chart", "XL", 1, 1)], nil, [])
    item = Widget.with_period(item, "max", true)
    still = render_component(&CrashChart.widget/1, item: item, card: card, depth: "dip")
    assert texts(still, "[data-role='falls-more']") == ~w(6 5 4 3) |> Enum.map(&"#{&1} ältere")
    assert still |> document() |> Floki.find("a[data-role='falls-more']") == []
  end

  # User story (board ux-design-2026-11-25-sprint32/11 ①, ②; Sprint 46 C2):
  # As the operator who looks at the last falls in their year,
  # I want the closes as the one course every tile draws, each fall a wash on
  # it, and the fall I chose stronger and named,
  # so that I see the fall I read about in its context.
  #
  # Acceptance criteria:
  # - Over 1J and 1M, at every size, the course holds the closes GET
  #   /api/v1/securities/:id/quotes answers over the period (adjusted_close);
  #   their first, lowest, highest and last, and the benchmark, stand in the
  #   widget too, the last with its date.
  # - The windows that overlap the period are washes, oldest first, one begun
  #   before it too, a dip's paler.
  # - The newest fall is chosen until another is: its entry says so, its wash
  #   is the strong one, and its name and its depth stand over the plot. A
  #   choice the period does not hold is the newest again.
  test "the course is the quotes route's, and the chosen fall is marked on it" do
    %{index: index, keys: keys} = crash_world!()
    inner = manual_window!("Synthetic inner fall", -20, -8)

    for {period, expected} <- [
          {"1y", [keys.dip, keys.running, inner]},
          {"1m", [keys.running, inner]}
        ],
        size <- ~w(L XL row) do
      card = CrashChart.read(period)
      drawn = draw(card, size, period)
      at = {period, size}
      quotes = api_data("/api/v1/securities/#{index.id}/quotes?from=#{card.from}&to=#{card.to}")
      closes = Enum.map(quotes, &Decimal.new(&1["adjusted_close"]))
      last = quotes |> List.last() |> Map.fetch!("date") |> Date.from_iso8601!() |> Format.date()

      assert {at, attribute(drawn, @chart <> "figure[data-chart='course']", "data-points")} ==
               {at, "#{length(closes)}"}

      assert {at, text(drawn, "[data-role='crash-chart-benchmark']")} ==
               {at, "Synthetic Crash Index Stand #{last}"}

      if size == "row" do
        assert {at, texts(drawn, "[data-role='crash-chart-closes'] dd[data-figure]")} ==
                 {at,
                  for(
                    close <- [
                      hd(closes),
                      Enum.min(closes, Decimal),
                      Enum.max(closes, Decimal),
                      List.last(closes)
                    ],
                    do: money(close)
                  )}
      end

      span = @chart <> "[data-role='plot-span']"
      assert {at, keys(drawn, span)} == {at, expected}
      assert {at, marked(drawn, span, "is-chosen")} == {at, Enum.map(expected, &(&1 == inner))}
      assert {at, marked(drawn, span, "is-pale")} == {at, Enum.map(expected, fn _ -> false end)}

      label = @chart <> "[data-role='plot-span-label']"
      assert {at, texts(drawn, label)} == {at, ["Synthetic inner fall"]}
      pressed = @row <> ":has([aria-pressed='true'])"
      assert {at, pressed(drawn)} == {at, [inner]}, pressed

      chosen = draw(card, size, period, fall: keys.running)
      assert {at, pressed(chosen)} == {at, [keys.running]}

      assert {at, texts(chosen, label)} ==
               {at, ["Crash ab #{month(-35)} #{fall_of("-0.122137404580152")}"]}

      assert pressed(draw(card, size, period, fall: "d:0:2020-01-01")) == [inner]
    end

    assert Date.diff(CrashChart.read("1m").from, day(0)) in -31..-28
  end

  defp pressed(drawn) do
    for fall <- Floki.find(drawn, @row),
        Floki.find(fall, "button[aria-pressed='true']") != [],
        do: fall |> Floki.attribute("data-key") |> hd()
  end

  # User story (Sprint 44 C1; ADR-0058's amendment of 2027-01-01, J1, J2):
  # As the operator who looks for more moments than the crashes,
  # I want the falls from 5 % beside those from 10 %, called „Dip“, and a
  # switch that leaves them out,
  # so that I see every fall of the market and never take a dip for a crash.
  #
  # Acceptance criteria:
  # - „Ab 5 %“ draws the windows of GET /api/v1/crashes?min_depth=dip, each
  #   dip's wash paler; „Ab 10 %“ those of GET /api/v1/crashes, on the plot and
  #   in the list.
  test "the switch leaves the dips out of the plot and the list" do
    %{keys: keys} = falls_world!()
    card = CrashChart.read("max")

    for {depth, pale} <- [
          {"dip", [true, false, true, false, true, false, true]},
          {"crash", [false, false, false]}
        ] do
      listed = api_data("/api/v1/crashes?min_depth=#{depth}")["detected"]
      listed = Enum.map(listed, & &1["key"])
      drawn = draw(card, "row", "max", depth: depth, fall: keys.last)
      span = @chart <> "[data-role='plot-span']"

      assert {depth, keys(drawn, span)} == {depth, listed}
      assert {depth, marked(drawn, span, "is-pale")} == {depth, pale}
      assert {depth, keys(drawn, @row)} == {depth, Enum.reverse(listed)}
      assert {depth, pressed(drawn)} == {depth, [List.last(listed)]}

      assert attribute(drawn, "[data-role='crash-depth'] [aria-pressed='true']", "data-depth") ==
               depth
    end

    assert texts(draw(card), "[data-role='crash-depth'] button") == [
             "Ab 5\u00A0%",
             "Ab 10\u00A0%"
           ]
  end

  # Acceptance criteria (Sprint 46 C2):
  # - A period without a fall says so in place of the list, and has no deepest
  #   and no longest.
  test "a period without a fall says so" do
    index = create_security!(name: "Synthetic Calm Index", ticker: "SCX")
    put_quotes!(index, [{day(-20), "100"}, {day(-10), "98"}, {day(-1), "101"}])
    choose_crash_benchmark!(index)

    for {depth, sentence} <- [
          {"dip", "Kein Rückgang ab 5\u00A0% in diesem Zeitraum."},
          {"crash", "Kein Rückgang ab 10\u00A0% in diesem Zeitraum."}
        ] do
      drawn = draw(CrashChart.read("1m"), "row", "1m", depth: depth)
      assert text(drawn, "[data-role='falls-none']") == sentence
      assert Floki.find(drawn, @row) == []
      assert Floki.find(drawn, "[data-role='plot-span-label']") == []

      assert ["Heute unter dem Hoch" <> _, "Anzahl 0" <> _, "Tiefster —", "Längster —"] =
               texts(drawn, "[data-role='crash-chart-figures'] dl > div")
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

    for size <- ~w(L XL row) do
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
      drawn = draw(CrashChart.read(period), "L", period)
      assert {period, texts(drawn, "[data-role='crash-chart-#{role}']")} == {period, [sentence]}
      assert {period, Floki.find(drawn, "[data-role='crash-chart']")} == {period, []}
    end
  end

  # User story (board 11 ①; Sprint 38 K4):
  # As the operator looking at a year of daily closes on the crash chart,
  # I want the line thinned to what the tile can show, never losing the
  # period's lowest and highest close,
  # so that the chart stays light and still shows the extremes named under it.
  #
  # Acceptance criteria:
  # - With 360 daily closes in 1J, the course holds at most 300 points (the
  #   read keeps all 360).
  # - The highest close is drawn at its round value's height on the axis and
  #   the lowest at its own, though each falls between the points kept by the
  #   step; the closes under the list name both.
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

    drawn = draw(card, "row", "1y")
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

    closes = texts(drawn, "[data-role='crash-chart-closes'] dl > div")
    assert "Hoch #{money("150")} #{date(-100)}" in closes
    assert "Tief #{money("50")} #{date(-200)}" in closes
  end
end
