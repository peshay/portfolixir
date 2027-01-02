defmodule PortfolixirWeb.Components.CycleChartTest do
  # What the halving cycles draw and say for a given read (ADR-0060 §11,
  # ADR-0059 §8): the layers on the security chart's time axis, „Aligned“,
  # the two tables, the health line and the dashboard's card. What the
  # operator presses, the address and the figures against the API stand in
  # live/security_cycle_chart_test.exs, the look in
  # test/browser/cycle_chart_test.exs.
  #
  # The coin is `Portfolixir.CycleFixtures`' synthetic one, read as the
  # security page reads it: closes from 2013-01-10 to 2020-05-01, four
  # confirmed halvings and the next one on 2021-01-05. Its bands, worked out
  # by hand: the next low between 1500 × 0.2 and one log step further from
  # 0.15 (382.93), the ways agreeing between 100 × 10/3 and one step further
  # from 3 (374.13); the next top between 1500 × 3 and one step further from
  # 2.5 (5,599.50).
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.CycleFixtures, only: [synthetic_cycle_coin!: 0, synthetic_cycle_coin!: 1]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, in_german: 1, node!: 2, text: 1, text: 2, texts: 2]

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.SecurityCycles
  alias PortfolixirWeb.Components.CycleChart
  alias PortfolixirWeb.Components.SecurityChart
  alias PortfolixirWeb.PrivacyMode

  defp read(coin) do
    {:ok, payload} = SecurityCycles.for_security(coin.id, include: :aligned)
    payload
  end

  # The security chart over the read's closes from `opts[:axis_from]` on, or
  # over all of them, with the line switches `on`.
  defp chart(payload, on, opts \\ []) do
    from = opts[:axis_from] || ~D[2013-01-10]

    closes =
      for %{date: date, close: close} <-
            Quotes.adjusted_range(payload.security_id, from, List.last(payload.cycles).last_close),
          do: %{date: date, close: close}

    [
      quotes: closes,
      cycles: %{payload: payload, lines: Map.new(CycleChart.lines(), &{&1, &1 in on})},
      currency_code: payload.currency_code,
      price_axis?: true
    ]
    |> Keyword.merge(opts)
    |> render_chart()
  end

  defp render_chart(assigns),
    do: (&SecurityChart.chart/1) |> render_component(assigns) |> document()

  defp aligned(payload),
    do: (&CycleChart.aligned/1) |> render_component(payload: payload) |> document()

  defp table_rows(html) do
    for row <- html |> document() |> Floki.find("table tbody tr"),
        do: row |> Floki.find("th, td") |> Enum.map(&text/1)
  end

  defp number(node, name) do
    [value] = Floki.attribute(node, name)
    value |> Float.parse() |> elem(0)
  end

  # User story (ADR-0060 §5, §6, §11 „Zeitachse“):
  # As the operator with cycles on,
  # I want the halvings as vertical lines, each window's top and low marked
  # with its close and month, the next low's band with „both ways“ shaded,
  # and per line switch the segments between tops and lows and the cone into
  # the band,
  # so that I see the cycles and where the stored ones point, never a line.
  #
  # Acceptance criteria:
  # - One line per confirmed halving; the next one lies right of the axis.
  # - A top per window, the open one's provisional; a low per closed window
  #   and the open window's low so far.
  # - The next low's band at its dates, its label with the price range, the
  #   dates, where the ways agree and the state; the next top's band lies
  #   right of the axis.
  # - Each switch draws its segments, each with its days and its change or
  #   factor, and one cone; a band a cone goes into is an outline.
  test "the time axis draws the halvings, the extremes and the band, and each switch its lines" do
    payload = read(synthetic_cycle_coin!())
    drawn = chart(payload, [])
    dates = &Floki.attribute(drawn, &1, "data-date")

    assert dates.("line.cycle-halving") == ~w(2013-01-10 2015-01-10 2017-01-10 2019-01-10)

    assert dates.("path.cycle-top:not(.is-provisional)") == ~w(2013-06-01 2016-03-01 2017-08-01)
    assert dates.("path.cycle-top.is-provisional") == ["2019-10-01"]
    assert dates.("path.cycle-low:not(.is-so-far)") == ~w(2014-09-01 2016-09-01 2018-05-01)
    assert dates.("path.cycle-low.is-so-far") == ["2020-05-01"]

    assert texts(drawn, "text.cycle-label[data-date]") == [
             "80.00 USD · 2013-06",
             "10.00 USD · 2014-09",
             "200 USD · 2016-03",
             "30.00 USD · 2016-09",
             "500 USD · 2017-08",
             "100 USD · 2018-05",
             "1,500 USD · 2019-10 anchored · provisional",
             "so far 1,000 USD · 2020-05 provisional"
           ]

    assert drawn |> Floki.find("path.cycle-top title") |> texts("title") |> hd() ==
             "Top · 2013-06-01 · 80.00 USD"

    band = node!(drawn, "rect.cycle-band")
    assert Floki.attribute(band, "data-event") == ["next_low"]
    assert Floki.attribute(band, "data-from") == ["2019-12-29"]
    assert Floki.attribute(band, "data-to") == ["2020-12-31"]
    assert Floki.attribute(drawn, "rect.cycle-band__agree", "data-event") == ["next_low"]

    assert texts(drawn, "text.cycle-label--band") == [
             "Low band 300–383 USD 2019-12-29 – 2020-12-31 both ways 333–374 USD running"
           ]

    for {line, segments, cones, outlines} <- [
          {"top_low",
           [
             "457 d · −87.5%",
             "184 d · −85.0%",
             "273 d · −80.0%",
             "547 d · ×20",
             "334 d · ×17",
             "518 d · ×15"
           ], ["top_to_low"], ["next_low"]},
          {"low_low", ["731 d · ×3.0", "607 d · ×3.3"], ["low_to_low"], ["next_low"]},
          {"top_top", ["1004 d · ×2.5", "518 d · ×2.5", "791 d · ×3.0"], ["top_to_top"], []}
        ] do
      with_line = chart(payload, [line])

      assert texts(with_line, "text.cycle-label--segment") == segments, line
      assert length(Floki.find(with_line, "line.cycle-segment")) == length(segments), line
      assert Floki.attribute(with_line, "g.cycle-cone", "data-relation") == cones, line
      assert Floki.attribute(with_line, "rect.is-outline", "data-event") == outlines, line
    end

    assert Floki.find(drawn, "line.cycle-segment, g.cycle-cone, rect.is-outline") == []
  end

  # The coin after its next low's band (2019-12-29 to 2020-12-31) has ended:
  # its low so far, 250 on 2020-08-15, lies below that band's prices.
  @fallen [{~D[2020-08-15], "250"}, {~D[2021-01-01], "320"}]

  # User story (ADR-0060, amendment of 2026-12-31, points 1 to 3):
  # As the operator whose coin closed lower after the next low's band had
  # ended,
  # I want the line between tops and lows to go on from that low into the next
  # top, and the next top's band marked as provisional wherever it stands,
  # so that I see what the band rests on and that a lower close moves it.
  #
  # Acceptance criteria:
  # - The band's label says „provisional“ on its first line, the one line a
  #   phone shows; the next low's band, its label and its state are as before.
  # - „Top ↔ Low“ draws its cone from the low so far, whose mark stays hollow,
  #   and no segment runs to it: it is no observation.
  # - The dashboard's card marks the state; in German „vorläufig“.
  # - On the band's last day nothing is marked, and the cone leads from the
  #   top into the next low's band, as before.
  test "past the next low's band the next top is marked, its cone from the low so far" do
    payload = read(synthetic_cycle_coin!(closes_after: @fallen))
    axis = [axis_to: ~D[2022-12-31]]
    drawn = chart(payload, ["top_low"], axis)

    assert texts(drawn, "text.cycle-label--band") == [
             "Low band 300–383 USD 2019-12-29 – 2020-12-31 both ways 333–374 USD " <>
               "missed · window over",
             "Top band 3,388–5,599 USD · provisional 2021-03-02 – 2022-07-01 " <>
               "the ways disagree: no way leads in between open"
           ]

    [first | _more] = Floki.find(drawn, "text.cycle-label--band[data-event='next_top'] tspan")
    assert text(first) == "Top band 3,388–5,599 USD · provisional"

    # The low band's label leaves the low so far its place beside the band.
    for page <- [drawn, in_german(fn -> chart(payload, ["top_low"], axis) end)] do
      low = page |> node!("text.cycle-label[data-date='2020-08-15']") |> box()

      for label <- Floki.find(page, "text.cycle-label--band"),
          do: refute(covers?(box(label), low), text(label))
    end

    [cone] = Floki.find(drawn, "g.cycle-cone")
    assert Floki.attribute(cone, "data-relation") == ["low_to_top"]
    assert Floki.attribute(cone, "data-apex") == ["2020-08-15"]
    assert Floki.attribute(drawn, "path.cycle-low.is-so-far", "data-date") == ["2020-08-15"]
    refute "2020-08-15" in Floki.attribute(drawn, "line.cycle-segment", "data-to")

    card = fn payload ->
      render_component(&CycleChart.card/1, payload: payload, href: "/chart")
    end

    state = &(&1 |> document() |> texts("[data-role='state']"))
    assert state.(card.(payload)) == ["missed · window over", "open · provisional"]

    assert in_german(fn -> state.(card.(payload)) end) ==
             ["verfehlt · Fenster vorbei", "offen · vorläufig"]

    last_day = [{~D[2020-08-15], "250"}, {~D[2020-12-31], "320"}]

    waiting =
      read(synthetic_cycle_coin!(name: "Coin on the band's last day", closes_after: last_day))

    drawn = chart(waiting, ["top_low"], axis)
    refute text(drawn) =~ "3,388"
    assert Floki.attribute(drawn, "g.cycle-cone", "data-relation") == ["top_to_low"]
    assert state.(card.(waiting)) == ["reached · window over", "open"]
  end

  # User story (ADR-0060, amendment of 2026-12-31, point 5):
  # As the operator whose coin closed above its cycle's top,
  # I want that close marked as the high so far with its day,
  # so that a new high is on the chart and is not taken for the top before a
  # fall has made it one.
  #
  # Acceptance criteria:
  # - Above an anchored top a hollow mark beside the top's own: its close, its
  #   month and its day since the halving.
  # - Before the window's top has anchored, the high so far stands alone:
  #   nothing reads „anchored“.
  # - „Aligned“ names its day; the disclosure's row its date, its close and
  #   when it becomes the top.
  test "a new high is marked as the high so far until a fall makes it the top" do
    risen = read(synthetic_cycle_coin!(closes_after: @fallen ++ [{~D[2021-01-02], "1600"}]))

    # 1300 is 13 % below 1500: no anchor yet.
    early =
      read(synthetic_cycle_coin!(name: "Early Coin", closes_after: [{~D[2020-05-01], "1300"}]))

    for {payload, high, days, label, tops} <- [
          {risen, "2021-01-02", 723, "1,600 USD · 2021-01 High so far, day 723", ["2019-10-01"]},
          {early, "2019-10-01", 264, "1,500 USD · 2019-10 High so far, day 264", []}
        ] do
      drawn = chart(payload, [])
      assert Floki.attribute(drawn, "path.cycle-top.is-so-far", "data-date") == [high]
      assert Floki.attribute(drawn, "path.cycle-top.is-provisional", "data-date") == tops

      assert texts(drawn, "text.cycle-label--top[data-date='#{high}']") == [label]
      assert text(drawn) =~ "anchored · provisional" == (tops != [])

      assert drawn |> texts("path.cycle-top.is-so-far title") |> hd() =~ "High so far · #{high}"

      assert payload |> aligned() |> texts("text.cycle-label--top") |> List.last() ==
               "High so far, day #{days}"
    end

    assert ["High so far", "day 723 · becomes the top after a fall of 20%, the window's deepest"] ++
             ["2021-01-02", "1,600.00 USD", "", ""] ==
             (&CycleChart.bands/1)
             |> render_component(payload: risen)
             |> table_rows()
             |> List.last()
  end

  # User story (ADR-0060 §11):
  # As the operator reading the bands on a linear scale,
  # I want the price axis to end at 0,
  # so that a low band a tenth of the top's price does not stand over an
  # axis of negative prices.
  test "a price axis under the cycles ends at 0, where the pad would leave it" do
    payload = read(synthetic_cycle_coin!())
    lowest = &(payload |> chart(["top_low"], &1) |> texts("text.chart-axis-y") |> hd())

    assert lowest.(price_axis?: true) == "0.0000"
    assert lowest.(price_axis?: false) =~ "−"
  end

  # User story (board ux-design-2026-11-12-sprint29/07 ⑨ item 3):
  # As the operator reading a top or a low,
  # I want its label whole and off its marker,
  # so that a label at the plot's edge or floor can be read.
  #
  # Acceptance criteria:
  # - The label on the right edge ends there, the one near the left edge
  #   starts there, one in the middle is centred.
  # - The lowest low, on the floor, has its label above its marker.
  test "labels at the plot's edges stay whole and off their markers" do
    drawn = synthetic_cycle_coin!() |> read() |> chart(["top_low"])
    label = &node!(drawn, "text.cycle-label[data-date='#{&1}']")

    for {place, date, anchor} <- [
          {"left edge", "2013-06-01", "start"},
          {"middle", "2017-08-01", "middle"},
          {"right edge", "2020-05-01", "end"}
        ] do
      assert Floki.attribute(label.(date), "text-anchor") == [anchor], place
    end

    [path] = drawn |> node!("path.cycle-low[data-date='2014-09-01']") |> Floki.attribute("d")
    [_all, tip] = Regex.run(~r/^M[\d.]+,([\d.]+) /, path)
    assert number(label.("2014-09-01"), "y") < String.to_float(tip) - 8
  end

  # A label's box in the chart's units at 1200 px, where a unit is a CSS
  # pixel: 9 px monospace, 0.6 em a character, 1.2 em a line, the ascent 7
  # units above the baseline.
  defp box(label) do
    lines =
      case for({"tspan", _attributes, _words} = line <- Floki.children(label), do: text(line)) do
        [] -> [text(label)]
        lines -> lines
      end

    width = (lines |> Enum.map(&String.length/1) |> Enum.max()) * 5.4
    {x, y} = {number(label, "x"), number(label, "y")}

    left =
      case Floki.attribute(label, "text-anchor") do
        ["end"] -> x - width
        ["middle"] -> x - width / 2
        ["start"] -> x
      end

    {left, left + width, y - 7, y + (length(lines) - 1) * 10.8 + 2}
  end

  defp covers?({left, right, top, bottom}, {other_left, other_right, other_top, other_bottom}),
    do:
      left < other_right and other_left < right and top < other_bottom and
        other_top < bottom

  # User story (ADR-0059 §6; ADR-0060 §11):
  # As the operator reading the next halving's estimate on the chart,
  # I want its label whole, clear of the other labels, and with one day
  # where the window's two ends fall on one,
  # so that „(estimate)“ is never cut and no label reads „21.12.2028 –
  # 21.12.2028“.
  #
  # Acceptance criteria (1200 px):
  # - On „Zyklus“, where the Top band's label stands on the halvings' row,
  #   and with the estimate at the plot's right edge, the label stays inside
  #   the plot and covers no other cycle label; so too where the next top
  #   rests on the low so far and the halving stands between the two bands.
  # - A day and a window of one day name the day, a window both ends.
  test "the estimated halving's label names its day or window, whole and clear of the others" do
    for {name, days, closes, estimate} <- [
          {"a day", nil, [], "Halving ≈ 2021-01-05 (estimate)"},
          {"a window of one day", 0, [], "Halving ≈ 2021-01-05 (estimate)"},
          {"a window", 25, [], "Halving ≈ 2021-01-05 – 2021-01-30 (estimate)"},
          {"a provisional top", 25, @fallen, "Halving ≈ 2021-01-05 – 2021-01-30 (estimate)"}
        ] do
      payload =
        read(
          synthetic_cycle_coin!(
            name: "Coin with #{name}",
            next_window_days: days,
            closes_after: closes
          )
        )

      {from, to} = CycleChart.cycle_range(payload)

      for {range, axis} <- [
            {"Zyklus", [axis_from: from, axis_to: to, log_scale?: true]},
            {"estimate at the right edge", [axis_to: ~D[2021-01-19]]}
          ] do
        drawn = chart(payload, ["top_low"], axis)
        [plot] = Floki.find(drawn, "defs rect")
        plot_left = number(plot, "x")
        [label] = Floki.find(drawn, "text.cycle-label--halving.is-estimate")
        {left, right, _top, _bottom} = estimate_box = box(label)

        assert text(label) == estimate, "#{name}, #{range}"
        assert left >= plot_left, "#{name}, #{range}: starts at #{left}"
        assert right <= plot_left + number(plot, "width"), "#{name}, #{range}: ends at #{right}"

        others = drawn |> Floki.find("text.cycle-label") |> List.delete(label)
        assert length(others) > 5

        assert for(other <- others, covers?(estimate_box, box(other)), do: text(other)) == [],
               "#{name}, #{range}"
      end
    end
  end

  # User story (ADR-0060 §11 „Ausgerichtet“):
  # As the operator with cycles on,
  # I want the windows laid over each other from their halving, indexed to
  # the halving day's close on a log scale, with the next low's band in
  # cycle days,
  # so that I see that the timing repeats and the size shrinks.
  #
  # Acceptance criteria:
  # - One line per window, the open one marked, each starting on day 0 at
  #   ×1.
  # - A marker and a label for each top and low at its cycle day, the open
  #   window's low marked as the low so far; no label over another.
  # - The next low's band from day 353 to day 721 of the open window.
  # - A window without a close on its halving day is left out and named.
  test "„Aligned“ lays the windows over each other from their halving" do
    drawn = synthetic_cycle_coin!() |> read() |> aligned()
    lines = Floki.find(drawn, "polyline.cycle-aligned__line")

    assert Floki.attribute(lines, "data-start") ==
             ~w(2013-01-10 2015-01-10 2017-01-10 2019-01-10)

    assert Floki.attribute(drawn, "polyline.is-open", "data-start") == ["2019-01-10"]

    base = node!(drawn, "line.cycle-aligned__base")
    day_zero = {number(base, "x1"), number(base, "y1")}

    for {line, start} <- Enum.zip(lines, Floki.attribute(lines, "data-start")) do
      [points] = Floki.attribute(line, "points")
      [x, y] = points |> String.split(" ") |> hd() |> String.split(",")
      assert {String.to_float(x), String.to_float(y)} == day_zero, start
    end

    assert "×1" in texts(drawn, ".chart-axis-y")

    band = node!(drawn, "rect.cycle-band")
    assert Floki.attribute(band, "data-from-day") == ["353"]
    assert Floki.attribute(band, "data-to-day") == ["721"]

    for {kind, days} <- [{"top", ~w(142 416 203 264)}, {"low", ~w(599 600 476 477)}] do
      assert {kind, Floki.attribute(drawn, "path.cycle-#{kind}", "data-days")} == {kind, days}
    end

    assert Floki.attribute(drawn, "path.is-so-far", "data-days") == ["477"]

    labels = Floki.find(drawn, "text.cycle-label")

    assert Enum.map(labels, &text/1) == [
             "Top day 142",
             "Low day 599",
             "Top day 416",
             "Low day 600",
             "Top day 203",
             "Low day 476",
             "Top day 264",
             "Low so far, day 477 (provisional)",
             "Low band, days 353–721"
           ]

    assert for(
             {one, index} <- Enum.with_index(labels),
             other <- Enum.drop(labels, index + 1),
             covers?(box(one), box(other)),
             do: {text(one), text(other)}
           ) == []

    late = synthetic_cycle_coin!(name: "Late Close Coin", closes_from: ~D[2013-03-01])

    assert late |> read() |> aligned() |> texts("[data-role='cycle-aligned-legend'] li") ==
             ["2013: no close on its halving day", "2015", "2017", "2019 (running)"]
  end

  # User story (ADR-0060 §3, §12):
  # As the operator with cycles on,
  # I want the intervals under the chart, each with its n, and the count of
  # complete, partial and open cycles,
  # so that every figure says how few cycles stand behind it.
  #
  # Acceptance criteria:
  # - The count line names the cycles by kind and the first stored close's
  #   month.
  # - A cell carries its days and its change or factor; „provisional“ marks
  #   an observation with an end that is not final, „Part“ one from the
  #   window whose halving has no close, as its column's head does.
  test "the interval table marks the partial and the running cycle" do
    late = synthetic_cycle_coin!(closes_from: ~D[2013-03-01])
    html = render_component(&CycleChart.intervals/1, payload: read(late))

    assert text(html, "[data-role='cycle-count']") ==
             "Cycles: 2 complete, 1 partial, 1 open · closes from 2013-03"

    assert texts(html, "thead th") ==
             ["Segment · from cycle", "2013 Part", "2015", "2017", "2019 open", "n", "Marks"]

    assert table_rows(html) == [
             ["Halving → top", "—", "416 d", "203 d", "264 d provisional", "n = 3"] ++
               ["1 provisional"],
             ["Top → low", "—", "184 d · −85.0%", "273 d · −80.0%", "—", "n = 2", ""],
             ["Low → top", "547 d · ×20 Part", "334 d · ×17", "518 d · ×15 provisional", "—"] ++
               ["n = 3", "1 provisional · 1 from the partial cycle"],
             ["Top → top", "—", "518 d · ×2.5", "791 d · ×3.0 provisional", "—", "n = 2"] ++
               ["1 provisional"],
             ["Low → low", "731 d · ×3.0 Part", "607 d · ×3.3", "—", "—", "n = 2"] ++
               ["1 from the partial cycle"],
             ["Low → next halving", "131 d Part", "131 d", "254 d", "—", "n = 3"] ++
               ["1 from the partial cycle"]
           ]
  end

  # User story (ADR-0060 §4, §5, §7):
  # As the operator with cycles on,
  # I want a disclosure „Bands and their parts“ listing each band and each
  # part with where it is read from, its n, its window, its price range,
  # where the ways agree and its state,
  # so that the band can be traced to what made it.
  #
  # Acceptance criteria:
  # - The columns of a row: the band or part, where it is read from, the
  #   window, the price, where the ways agree, the state.
  # - A part names its anchor, its time n and price n, or the relation it
  #   borrows the price side from; an absent one says why and carries no
  #   badge.
  # - Under the next low's parts the open window's low so far: its fall from
  #   the top, its days after the top and after the band, its date and close.
  #   Once the next low's band is past, low → top starts from it, and that
  #   part and the next top's band carry „provisional“ (the amendment of
  #   2026-12-31). Without a band for the next low the part waits for the
  #   halving.
  # - The disclosure says that a band is not a forecast.
  test "the disclosure traces each band to its parts" do
    payload = read(synthetic_cycle_coin!())
    html = render_component(&CycleChart.bands/1, payload: payload)

    assert text(html, "summary.disclosure-summary") == "Bands and their parts"

    assert text(html, "[data-role='cycle-bands-basis']") =~
             "with n and both ends: not a forecast."

    top_price = "4,500.00 – 5,599.50 USD"

    assert table_rows(html) == [
             ["Next low", "hull of the parts", "2019-12-29 – 2020-12-31", "300.00 – 382.93 USD"] ++
               ["both ways 333.33 – 374.13 USD", "running"],
             ["Top → low", "from the top of 2019-10 · time n = 3, price n = 3 provisional"] ++
               ["2020-04-02 – 2020-12-31", "300.00 – 382.93 USD", "", "running"],
             ["Low → low", "from the low of 2018-05 · time n = 2, price n = 2"] ++
               ["2019-12-29 – 2020-05-01", "333.33 – 374.13 USD", "", "missed · window over"],
             ["Low so far", "−33.3% from the top · 213 days after the top provisional"] ++
               ["2020-05-01", "1,000.00 USD", "", ""],
             ["Next top", "hull of the parts", "2021-03-02 – 2022-07-01", top_price] ++
               ["one price way, no „both ways“ one_price_relation", "open"],
             [
               "Halving → top",
               "from the halving window · time n = 4, price from Top → top provisional"
             ] ++ ["2021-05-27 – 2022-02-25", top_price, "", "open"],
             ["Top → top", "from the top of 2019-10 · time n = 3, price n = 3 provisional"] ++
               ["2021-03-02 – 2022-07-01", top_price, "", "open"],
             [
               "Low → top",
               "waits for the end of the next low's band, then starts from the low so far"
             ] ++ ["", "", "", "—"]
           ]

    rows = fn opts ->
      coin = synthetic_cycle_coin!(opts)
      (&CycleChart.bands/1) |> render_component(payload: read(coin)) |> table_rows()
    end

    past = rows.(name: "Fallen Coin", closes_after: @fallen)

    assert Enum.filter(past, &(hd(&1) in ["Low so far", "Next top", "Low → top"])) == [
             ["Low so far", "−83.3% from the top · 319 days after the top provisional"] ++
               ["2020-08-15", "250.00 USD", "", ""],
             ["Next top", "hull of the parts provisional", "2021-03-02 – 2022-07-01"] ++
               ["3,388.34 – 5,599.50 USD"] ++
               ["the ways disagree: no way leads in between parts_disjoint", "open"],
             ["Low → top", "from the low so far of 2020-08 · time n = 3, price n = 3 provisional"] ++
               ["2021-07-15 – 2022-02-13", "3,388.34 – 3,750.00 USD", "", "open"]
           ]

    later = rows.(name: "Later Coin", closes_after: [{~D[2021-01-15], "250"}])

    assert Enum.find(later, &(hd(&1) == "Low so far")) |> Enum.at(1) ==
             "−83.3% from the top · 472 days after the top · 15 days after the band's end " <>
               "provisional"

    # Two past windows: too few low → low factors, and top → low has one.
    bandless = rows.(name: "Bandless Coin", halvings: 2)

    assert Enum.find(bandless, &(hd(&1) == "Low → top")) |> Enum.at(1) ==
             "waits until the running cycle's low is final (at the next halving)"
  end

  # User story (board ux-design-2026-11-12-sprint29/07 ⑩; DESIGN.md I1):
  # As the operator reading the bands on the chart,
  # I want the basis under it in one sentence ending „not a forecast“ with
  # the method behind its ⓘ,
  # so that the screen shows its basis, not a paragraph of method.
  #
  # Acceptance criteria:
  # - One visible sentence of at most 25 words, in both languages.
  # - The ⓘ holds the gaps, the extremes and the band's rule, on „Zyklus“
  #   the range's own sentence first.
  test "the basis is one sentence, its method behind the ⓘ" do
    payload = read(synthetic_cycle_coin!())

    basis = fn cycle_range? ->
      html = render_component(&CycleChart.basis/1, payload: payload, cycle_range?: cycle_range?)
      {[{"div", _attributes, [sentence | _tip]}], _html} = {document(html), html}
      tip = html |> node!("p[role=tooltip]") |> Floki.children()
      {String.trim(sentence), for(line when is_binary(line) <- tip, do: String.trim(line))}
    end

    method = [
      "Gaps in the closes are skipped, never filled; the close on a halving day belongs to " <>
        "the new window.",
      "Top and low: the peak and the trough of the largest decline in the window; an open " <>
        "top is an anchor from 20% below it. A low is one once the window closes; the low " <>
        "so far is a provisional one for the next top once the next low's band is past.",
      "Band: time from the minimum to the maximum, price from the last factor to one log " <>
        "step further; the hull of the parts, no average."
    ]

    range =
      "Range „Cycle“: three months before the last confirmed halving to four months after " <>
        "the end of the later band; right of „today“ only the halving window and the bands."

    sentence =
      "Basis: stored daily closes in USD, windows from halving to halving, bands from the " <>
        "stored cycles' intervals and factors: not a forecast."

    satz =
      "Rechenbasis: gespeicherte Tagesschlusskurse in USD, Fenster von Halving zu Halving, " <>
        "Bänder aus den Abständen und Faktoren der gespeicherten Zyklen: keine Prognose."

    assert basis.(false) == {sentence, method}
    assert basis.(true) == {sentence, [range | method]}

    assert {^satz, ["Bereich „Zyklus“: " <> _range | [_gaps, _extremes, _band]]} =
             in_german(fn -> basis.(true) end)

    for words <- [sentence, satz],
        do: assert(length(Regex.scan(~r/\S*[\p{L}\p{N}]\S*/u, words)) <= 25, words)
  end

  @now ~U[2026-03-01 12:00:00Z]
  @public %{own?: false, hosts: ["mempool.space", "blockstream.info"]}
  @own %{own?: true, hosts: ["node.example.invalid"]}

  # The health line's state and sentence for a source as
  # `Chains.source_health/2` answers it, on 1 March 2026 at noon.
  defp health(chain, source, hosts) do
    line =
      (&CycleChart.health/1)
      |> render_component(chain: chain, source: source, hosts: hosts, now: @now)
      |> node!("[data-role='cycle-health']")

    [status] = Floki.attribute(line, "data-status")
    {status, text(line)}
  end

  # User story (ADR-0059 §8):
  # As the operator with cycles on,
  # I want the chain source's health in the cycle bar,
  # so that a quiet chain and a dead or refused source look different.
  #
  # Acceptance criteria:
  # - A chain without a source says its halvings are entered by hand.
  # - A source: the host and the age of its last read, the fallback named as
  #   such, a failed attempt since; stale with the last host and time; never
  #   read, or never answered.
  # - A refused URL: its host and why, also where the host is an IPv6
  #   literal with colons of its own or the second of two, and whether the
  #   URL is the operator's own.
  test "the health line names the source, its last read and what is wrong with it" do
    two_hours_ago = DateTime.add(@now, -2, :hour)
    answered = %{source_host: "mempool.space", last_tried_at: two_hours_ago}
    current = Map.put(answered, :last_ok_at, two_hours_ago)
    tried = %{last_tried_at: DateTime.add(@now, -10, :minute)}
    refused = &Map.put(tried, :last_error, "#{&1}: url_not_allowed:private_address")

    for {name, source, hosts, expected} <- [
          {"never read", %{}, @public, {"never_read", "Chain source: not read yet"}},
          {"read two hours ago", current, @public,
           {"current", "Chain source: mempool.space · read 2 h ago"}},
          {"read ten minutes ago", %{current | last_ok_at: tried.last_tried_at}, @public,
           {"current", "Chain source: mempool.space · read 10 min ago"}},
          {"the fallback answered", %{current | source_host: "blockstream.info"}, @public,
           {"current", "Chain source: blockstream.info (fallback) · read 2 h ago"}},
          {"the own source answered", %{current | source_host: "node.example.invalid"}, @own,
           {"current", "Chain source: node.example.invalid · read 2 h ago"}},
          {"failed since",
           current
           |> Map.merge(tried)
           |> Map.put(:last_error, "mempool.space: timeout; blockstream.info: http_503"), @public,
           {"failed",
            "Chain source: mempool.space · read 2 h ago · last attempt failed: " <>
              "mempool.space: no answer in time; blockstream.info: http_503"}},
          {"no answer yet",
           Map.put(
             tried,
             :last_error,
             "mempool.space: wrong_chain; blockstream.info: tip_behind"
           ), @public,
           {"failed",
            "Chain source: no answer yet · last attempt: mempool.space: wrong chain: the " <>
              "genesis block does not match; blockstream.info: the source lags behind"}},
          {"stale", %{current | last_ok_at: ~U[2026-02-28 05:00:00Z]} |> Map.put(:stale, true),
           @public,
           {"stale",
            "Chain source without an answer for 31 h · last mempool.space, " <>
              "2026-02-28 05:00 UTC · halving estimate from then"}},
          {"stale without an answer",
           Map.merge(tried, %{stale: true, last_error: "mempool.space: timeout"}), @public,
           {"stale",
            "Chain source has never answered · last attempt: mempool.space: no answer in time"}},
          {"refused", refused.("node.example.invalid"), @public,
           {"refused",
            "Chain source refused: node.example.invalid resolves to a private address · " <>
              "nothing read yet"}},
          {"refused, read before", Map.merge(current, refused.("node.example.invalid")), @own,
           {"refused",
            "Own chain source refused: node.example.invalid resolves to a private address · " <>
              "nothing read since 2026-03-01"}},
          {"refused, the loopback", refused.("::1"), @own,
           {"refused",
            "Own chain source refused: ::1 resolves to a private address · nothing read yet"}},
          {"refused, a private IPv6", refused.("fd00::5"), @own,
           {"refused",
            "Own chain source refused: fd00::5 resolves to a private address · nothing read yet"}},
          {"refused, the second host", refused.("mempool.space: timeout; blockstream.info"),
           @public,
           {"refused",
            "Chain source refused: blockstream.info resolves to a private address · " <>
              "nothing read yet"}}
        ] do
      assert health("bitcoin", Map.merge(%{has_source: true, stale: false}, source), hosts) ==
               expected,
             name
    end

    assert health("litecoin", %{has_source: false}, nil) ==
             {"by_hand", "Halvings entered by hand · no chain source for Litecoin"}

    for {reason, words} <- [
          {"scheme", "is not an https address"},
          {"userinfo", "carries a user name or a password"},
          {"query", "carries a query or a fragment"},
          {"host", "names no valid host"},
          {"host_not_allowed", "is not an allowed host"},
          {"unresolvable", "cannot be resolved"}
        ] do
      source = %{has_source: true, last_error: "node.example.invalid: url_not_allowed:#{reason}"}

      assert health("bitcoin", source, @own) ==
               {"refused",
                "Own chain source refused: node.example.invalid #{words} · nothing read yet"},
             reason
    end
  end

  # User story (ADR-0060 §11; the idea board's shortcut):
  # As the operator landing on the dashboard,
  # I want a card per security with the cycle view,
  # so that the next low's and the next top's windows, price ranges and
  # states are one look away, and the chart one click.
  #
  # Acceptance criteria:
  # - Each event: its window, its price range, its state and the parts it is
  #   the hull of, each with its n; the card says it is no forecast.
  # - By the next low, the open window's low so far with its price, its date,
  #   its fall from the top and its days (the amendment of 2026-12-31).
  # - The privacy mode hides the prices alone; the same in German.
  test "the card shows both events with window, price, state and n" do
    payload = read(synthetic_cycle_coin!())
    card = fn -> render_component(&CycleChart.card/1, payload: payload, href: "/chart") end

    assert text(card.()) ==
             "Synthetic Cycle Coin cycle Open in chart → " <>
               "Next low 2019-12-29 – 2020-12-31 300.00 – 382.93 USD running " <>
               "Top → low n = 3 · Low → low n = 2 " <>
               "Low so far 1,000.00 USD on 2020-05-01 · −33.3% from the top · " <>
               "213 days after the top " <>
               "Next top 2021-03-02 – 2022-07-01 4,500.00 – 5,599.50 USD open " <>
               "Halving → top n = 4 · Top → top n = 3 " <>
               "The range the stored cycles give from the current anchors, with its n and " <>
               "both ends: not a forecast."

    PrivacyMode.put(true)
    hidden = in_german(card)

    assert hidden |> document() |> Floki.find("[data-role='price'] .pf-mask") |> length() == 2

    assert text(hidden) ==
             "Synthetic Cycle Coin-Zyklus Im Chart öffnen → " <>
               "Nächstes Tief 29.12.2019 – 31.12.2020 läuft " <>
               "Top → Tief n = 3 · Tief → Tief n = 2 " <>
               "Tief bisher USD am 01.05.2020 · −33,3\u00A0% vom Top · 213 Tage nach dem Top " <>
               "Nächstes Top 02.03.2021 – 01.07.2022 offen " <>
               "Halving → Top n = 4 · Top → Top n = 3 " <>
               "Der Bereich, den die gespeicherten Zyklen von den heutigen Ankern aus " <>
               "ergeben, mit seinem n und beiden Enden: keine Prognose."
  end
end
