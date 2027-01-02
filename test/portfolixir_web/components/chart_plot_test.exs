defmodule PortfolixirWeb.Components.ChartPlotTest do
  # The shared plot of the chart language (ADR-0062's amendment of
  # 2026-12-08, point 1; board 02 A; Sprint 38 K1). The markup the
  # component draws; what the browser makes of it is measured by
  # test/browser/chart_language_test.exs. Synthetic data only.
  use ExUnit.Case, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.Components.ChartAxis
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.PrivacyMode

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    on_exit(fn -> PrivacyMode.put(false) end)
    :ok
  end

  defp points(values, from \\ ~D[2025-12-04], every \\ 30) do
    values
    |> Enum.with_index()
    |> Enum.map(fn {value, i} ->
      %{date: Date.add(from, i * every), value: Decimal.new(value)}
    end)
  end

  defp render_course(attrs) do
    assigns =
      Map.merge(
        %{
          id: "p",
          label: "Verlauf",
          unit: {:money, "EUR"},
          spans: [],
          from_zero: false,
          steps: 4
        },
        attrs
      )

    ~H"""
    <ChartPlot.course id={@id} label={@label} points={@points} unit={@unit} spans={@spans} from_zero={@from_zero} steps={@steps} />
    """
    |> rendered_to_string()
    |> Floki.parse_fragment!()
  end

  defp texts(doc, selector), do: doc |> Floki.find(selector) |> Enum.map(&Floki.text/1)

  # User story (board 02 A, rules 1, 4, 5 and 8):
  # As the operator reading a tile's course,
  # I want the course with its values beside the plot and its dates under
  # it, at round values, and a dot on its last value,
  # so that the picture reads the same on every tile and never under its
  # own type.
  #
  # Acceptance criteria:
  # - A figure `role="img"` with the caller's name; the values and dates
  #   are text outside the SVG, hidden from a screen reader.
  # - The hairlines stand at round values: 82.000 to 90.000 in steps of
  #   2.000 for values from 82.400 to 88.307.
  # - The dot stands on the last value, and names it.
  # - One date per month start, a year by its number.
  test "a course draws its values in a gutter, its dates under it and a dot on its last value" do
    doc = render_course(%{points: points(~w(82400 84000 86100 85500 88307.02))})

    assert [figure] = Floki.find(doc, "figure.chart-plot[role='img'][data-chart='course']")
    assert Floki.attribute(figure, "aria-label") == ["Verlauf"]
    assert texts(doc, ".chart-plot__value") == ["82.000", "84.000", "86.000", "88.000", "90.000"]
    assert Floki.find(doc, "svg text") == []
    assert length(Floki.find(doc, "line.chart-plot__rule")) == 5
    assert Floki.attribute(doc, "[data-role='plot-last']", "data-value") == ["88307.02"]
    assert texts(doc, ".chart-plot__date") == ["Jan", "Feb", "Mär"]
    assert Floki.attribute(doc, ".chart-plot__y", "aria-hidden") == ["true"]
    assert Floki.attribute(doc, ".chart-plot__x", "aria-hidden") == ["true"]
  end

  # Acceptance criteria (the privacy mode, the plan's D-1, criterion 7):
  # - An axis of amounts draws its hairlines and no value, and the dot
  #   names none; a percent axis keeps its values.
  test "in the privacy mode an axis of amounts shows no value" do
    PrivacyMode.put(true)
    money = render_course(%{points: points(~w(82400 84000 88307.02))})
    assert Enum.all?(texts(money, ".chart-plot__value"), &(&1 == ""))
    assert length(Floki.find(money, "line.chart-plot__rule")) > 1
    assert Floki.attribute(money, "[data-role='plot-last']", "data-value") == []
    refute Floki.raw_html(money) =~ "88307"

    percent = render_course(%{points: points(~w(0 0.03 0.08)), unit: :percent, from_zero: true})
    assert "+2,0\u00A0%" in texts(percent, ".chart-plot__value")
  end

  # Acceptance criteria (the return's course, K2):
  # - A percent course from zero has a hairline at 0,0 % and signs its
  #   values, each with one decimal: −2,0 % below, +2,0 % above.
  test "a percent course from zero signs its values and has its zero" do
    doc =
      render_course(%{points: points(~w(0 0.01 -0.032 0.004)), unit: :percent, from_zero: true})

    values = texts(doc, ".chart-plot__value")
    assert "0,0\u00A0%" in values
    assert "−2,0\u00A0%" in values
    assert "+2,0\u00A0%" in values
  end

  # Acceptance criteria (the empty state):
  # - Fewer than two numbers draw nothing: the caller says so in words.
  test "one point and none draw no plot" do
    assert Floki.find(render_course(%{points: points(~w(88307.02))}), "figure") == []
    assert Floki.find(render_course(%{points: []}), "figure") == []
  end

  # Acceptance criteria (rule 3):
  # - A span is a wash with two edges, one of the lesser kind pale; one
  #   outside the period is left out.
  test "a span is a wash with its two edges, one of the lesser kind pale" do
    doc =
      render_course(%{
        points: points(~w(100 90 95 99), ~D[2026-01-01], 30),
        spans: [
          %{from: ~D[2026-01-20], to: ~D[2026-02-10]},
          %{from: ~D[2026-03-01], to: ~D[2026-04-30], pale: true},
          %{from: ~D[2020-01-01], to: ~D[2020-02-01]}
        ]
      })

    assert length(Floki.find(doc, "g.chart-plot__span")) == 2
    assert length(Floki.find(doc, "g.chart-plot__span.is-pale")) == 1
    assert length(Floki.find(doc, ".chart-plot__span-edge")) == 4
  end

  # Acceptance criteria (Sprint 38 K4, the crash chart's period):
  # - With a `domain` wider than the points, the time axis spans the
  #   domain: the course starts where its first point stands, and a span
  #   between the domain's first day and the first point is drawn there.
  # - A domain narrower than the points never cuts one off.
  test "a domain wider than the points spans the time axis" do
    assigns = %{
      points: points(~w(100 90 95), ~D[2026-02-01], 30),
      spans: [%{from: ~D[2026-01-05], to: ~D[2026-01-20], key: "early"}]
    }

    doc =
      ~H"""
      <ChartPlot.course id="d" label="Verlauf" points={@points} unit={{:money, "EUR"}} spans={@spans} domain={{~D[2026-01-01], ~D[2026-04-11]}} />
      """
      |> rendered_to_string()
      |> Floki.parse_fragment!()

    assert [span] = Floki.find(doc, "[data-role='plot-span'][data-key='early']")
    [rect] = Floki.find(span, "rect")
    assert Floki.attribute(rect, "x") == ["40.0"]
    path = doc |> Floki.find("[data-role='plot-course']") |> Floki.attribute("d") |> hd()
    assert path =~ ~r/^M310\.0 /

    narrow =
      ~H"""
      <ChartPlot.course id="n" label="Verlauf" points={@points} unit={{:money, "EUR"}} domain={{~D[2026-02-15], ~D[2026-03-01]}} />
      """
      |> rendered_to_string()
      |> Floki.parse_fragment!()

    path = narrow |> Floki.find("[data-role='plot-course']") |> Floki.attribute("d") |> hd()
    assert path =~ ~r/^M0\.0 / and path =~ ~r/L1000\.0 [\d.]+$/
  end

  # Acceptance criteria (Sprint 46 C2; board 01 ⑥ of
  # ux-design-2027-01-01-sprint46; before it, Sprint 38 K4 named every span its
  # name fitted):
  # - The one span the caller chose is drawn apart (`is-chosen`) and has its
  #   name and its figure in a row above the plot, outside the SVG; the others
  #   have none, and with none chosen the plot draws no row.
  # - The row sets the words over the span's middle without a script: the free
  #   room before and after them is shared as the middle divides the plot, so
  #   they cover it and never leave the plot. A span clipped to the period is
  #   measured as it is drawn.
  test "the chosen span has its name over its middle, above the plot" do
    spans = [
      %{from: ~D[2026-01-11], to: ~D[2026-03-01], key: "a", label: "Erster Fall"},
      %{
        from: ~D[2026-02-10],
        to: ~D[2026-02-20],
        key: "b",
        label: "Zweiter Fall",
        figure: "−11,5\u00A0%",
        chosen: true
      },
      %{from: ~D[2026-03-02], to: ~D[2026-03-12], key: "c"}
    ]

    doc = render_course(%{points: points(~w(100 90 95 99), ~D[2026-01-01], 50), spans: spans})

    assert [row] = Floki.find(doc, "figure.chart-plot.has-labels .chart-plot__labels")
    assert Floki.attribute(row, "aria-hidden") == ["true"]
    assert Floki.attribute(row, "phx-hook") == []
    # 150 days: „b“ from day 40 to day 50.
    assert Floki.attribute(row, "style") == ["--at: 0.3"]

    assert [label] = Floki.find(row, "[data-role='plot-span-label']")
    assert Floki.attribute(label, "data-key") == ["b"]

    assert for(part <- Floki.children(label), do: Floki.text(part)) == [
             "Zweiter Fall",
             "−11,5\u00A0%"
           ]

    chosen = Floki.find(doc, "[data-role='plot-span'].is-chosen")
    assert Enum.flat_map(chosen, &Floki.attribute(&1, "data-key")) == ["b"]

    early = %{from: ~D[2025-06-01], to: ~D[2026-01-31], label: "Davor", chosen: true}

    clipped =
      render_course(%{points: points(~w(100 90 95 99), ~D[2026-01-01], 50), spans: [early]})

    assert clipped |> Floki.find(".chart-plot__labels") |> Floki.attribute("style") == [
             "--at: 0.1"
           ]

    for plain <- [Enum.map(spans, &Map.delete(&1, :chosen)), []] do
      doc = render_course(%{points: points(~w(100 90 95 99)), spans: plain})
      assert Floki.find(doc, ".chart-plot__labels") == []
      assert Floki.find(doc, "figure.has-labels") == []
    end
  end

  # The one pure function the round ticks come from (K1).
  test "the value axis takes round steps and reaches its foot and top" do
    assert {82_000.0, 90_000.0, {ticks, 2000.0}} = ChartAxis.plot_ticks(82_400, 88_307.02)
    assert ticks == [82_000.0, 84_000.0, 86_000.0, 88_000.0, 90_000.0]

    assert {lo, hi, {_ticks, _step}} = ChartAxis.plot_ticks(0.01, 0.08, from_zero: true)
    assert lo == 0.0 and hi >= 0.08

    # A flat course spans a step around its value.
    assert {lo, hi, _ticks} = ChartAxis.plot_ticks(100, 100)
    assert lo < 100 and hi > 100
    assert {lo, hi, _ticks} = ChartAxis.plot_ticks(0, 0)
    assert lo < 0 and hi > 0
  end

  # User story (Sprint 46 C2):
  # As the operator with „Dips und Crashes“ at L, whose plot is about 100 px
  # high,
  # I want its values a whole line apart,
  # so that none stands on the next.
  #
  # Acceptance criteria:
  # - A caller that asks for two steps gets three values where the usual four
  #   steps give five, over the same course.
  test "a low plot takes fewer values" do
    course = points(~w(82 99 85 97))
    values = &texts(render_course(&1), ".chart-plot__value")
    assert values.(%{points: course}) == ~w(80 85 90 95 100)
    assert values.(%{points: course, steps: 2}) == ~w(80 90 100)
  end

  # The K lens of the closing act: a flat 0 % course read −100 % … +100 %,
  # and a range narrower than a printable step printed one text on every
  # hairline („0,00 %“ five times; „100,00“ five times).
  test "a flat or narrow course's axis prints distinct values in its unit" do
    # A flat 0 % from zero spans ±1 %, not ±100 %.
    assert {lo, hi, _ticks} = ChartAxis.plot_ticks(0, 0, from_zero: true, min_step: 0.0001)
    assert lo >= -0.01 and hi <= 0.01 and lo < 0 and hi > 0

    # No step finer than the unit prints.
    assert {_lo, _hi, {_ticks, step}} = ChartAxis.plot_ticks(100.001, 100.002, min_step: 0.01)
    assert step >= 0.01

    for {values, unit} <- [
          {~w(0.00001 0.00002 0.00004), :percent},
          {~w(100.001 100.0015 100.002), {:money, "EUR"}},
          {~w(0 0 0), :percent}
        ] do
      doc = render_course(%{points: points(values), unit: unit, from_zero: unit == :percent})
      texts = doc |> Floki.find(".chart-plot__value") |> Enum.map(&Floki.text/1)
      assert texts != []
      assert texts == Enum.uniq(texts), inspect(texts)
      refute Enum.any?(texts, &(&1 =~ "100,0\u00A0%")), inspect(texts)
    end
  end

  # -- Sprint 38 K5: a log axis, marks and boxes ---------------------------------

  # The cycle's picture as „Bitcoin-Zyklus“ hands it over: closes since a
  # halving on a log axis, the halvings as marks, two analog bands as boxes.
  defp render_cycle(attrs) do
    assigns =
      Map.merge(
        %{
          points: points(~w(470 1500 1000), ~D[2025-07-15], 240),
          marks: [],
          boxes: [],
          dates: nil,
          unit: {:money, "USD"},
          last_name: [],
          domain: {~D[2025-07-15], ~D[2029-05-15]}
        },
        attrs
      )

    ~H"""
    <ChartPlot.course
      id="c"
      label="Zyklus"
      points={@points}
      unit={@unit}
      scale={:log}
      domain={@domain}
      marks={@marks}
      boxes={@boxes}
      last_name={@last_name}
      dates={@dates}
    />
    """
    |> rendered_to_string()
    |> Floki.parse_fragment!()
  end

  defp bands do
    [
      %{
        from: ~D[2026-07-03],
        to: ~D[2027-07-06],
        low: Decimal.new("300"),
        high: Decimal.new("382.93"),
        key: "next_low",
        names: ["Tief 300 bis 383", "Tief"]
      },
      %{
        from: ~D[2027-09-05],
        to: ~D[2029-01-03],
        low: Decimal.new("4500"),
        high: Decimal.new("5599.5"),
        key: "next_top"
      }
    ]
  end

  # User story (board 03 „Bitcoin-Zyklus“; ADR-0062's amendment of
  # 2026-12-08, point 2; Sprint 38 K5):
  # As the operator reading the cycle's picture,
  # I want its closes on a logarithmic axis whose hairlines stand at round
  # values, a halving as a rule — the estimated one dashed — and each
  # analog band as a window in time by a range in price,
  # so that a course over many multiples reads as evenly as the bands far
  # above and below it, on the one plot every tile draws.
  #
  # Acceptance criteria:
  # - `scale: :log` puts the hairlines at round values on a log axis: 500,
  #   1.000, 2.000 and 5.000 for closes from 470 to 1.500 and bands from
  #   300 to 5.599,50, so the bands widen the value range; a close's height
  #   is its logarithm's share of the range.
  # - Each mark is a rule across the plot's height at its date, the
  #   estimated one `is-estimated` (dashed); one outside the domain is left
  #   out.
  # - Each box is one wash from its start to its end and from its low to its
  #   high, without an edge (Sprint 46 C5).
  test "a log axis, the marks as rules and the boxes as windows by price ranges" do
    doc =
      render_cycle(%{
        marks: [
          %{date: ~D[2025-07-15], key: "halving-4"},
          %{date: ~D[2027-07-20], key: "halving-5", estimated: true},
          %{date: ~D[2031-01-01], key: "later"}
        ],
        boxes: Enum.map(bands(), &Map.delete(&1, :names))
      })

    assert texts(doc, ".chart-plot__value") == ["500", "1.000", "2.000", "5.000"]
    assert [_figure] = Floki.find(doc, "figure.chart-plot.is-log[data-chart='course']")

    marks = Floki.find(doc, "line.chart-plot__mark[data-role='plot-mark']")
    assert Enum.map(marks, &hd(Floki.attribute(&1, "data-key"))) == ~w(halving-4 halving-5)
    assert Floki.attribute(doc, "line.chart-plot__mark.is-estimated", "data-key") == ["halving-5"]
    assert Floki.attribute(doc, "line.chart-plot__mark[data-key='halving-4']", "x1") == ["0.0"]

    assert [_low, top] = Floki.find(doc, "rect.chart-plot__box[data-role='plot-box']")
    assert Floki.attribute(doc, ".chart-plot__box", "data-key") == ["next_low", "next_top"]

    # The log axis: a close's height is its logarithm's share of the range,
    # and the top band's wash spans its own prices on it.
    {lo, hi, _ticks} = ChartAxis.plot_log_ticks(300, 5599.5)
    y = fn v -> 1000 - (:math.log(v) - :math.log(lo)) / (:math.log(hi) - :math.log(lo)) * 1000 end
    assert_close(top, "y", y.(5599.5))
    assert_close(top, "height", y.(4500) - y.(5599.5))

    path = doc |> Floki.find("[data-role='plot-course']") |> Floki.attribute("d") |> hd()
    assert path =~ ~r/^M0\.0 #{:erlang.float_to_binary(y.(470), decimals: 1)} /
  end

  # User story (Sprint 46 C5; board ux-design-2027-01-01-sprint46/01 ⑨):
  # As the operator reading the cycle's picture,
  # I want the next halving, both bands and the last value named where they
  # stand,
  # so that I read the picture without a legend beside it.
  #
  # Acceptance criteria:
  # - A mark and a box with `names`, and the last value with `last_name`, have
  #   a name in a layer over the plot that the browser places
  #   (`phx-hook="PlotNames"`): each carries its forms, the longest first, the
  #   place it names, in per cent of the plot, and the sides it may stand at,
  #   the first that is free being taken. A box's name stands under it where it
  #   can, a mark's beside it at its top, the last value's at its right. A name
  #   says what kind it belongs to, because the boxes' take one form together.
  # - Under the lowest value the plot keeps 14 % of its height for a box's name.
  # - Without a name the plot draws no layer and keeps no room for one.
  test "a mark, a box and the last value have their names, to be placed by the browser" do
    doc =
      render_cycle(%{
        marks: [
          %{date: ~D[2025-07-15], key: "halving-4"},
          %{date: ~D[2027-07-20], key: "halving-5", estimated: true, names: ["Halving"]}
        ],
        boxes: bands(),
        last_name: ["heute"]
      })

    assert [_named] = Floki.find(doc, "figure.chart-plot.has-names")
    assert [layer] = Floki.find(doc, ".chart-plot__area > .chart-plot__names")
    assert Floki.attribute(layer, "phx-hook") == ["PlotNames"]
    assert Floki.attribute(layer, "aria-hidden") == ["true"]

    names = Floki.find(layer, "[data-role='plot-name']")

    assert for(
             name <- names,
             do: {hd(Floki.attribute(name, "data-of")), texts(name, "[data-form]")}
           ) ==
             [
               {"halving-5", ["Halving"]},
               {"next_low", ["Tief 300 bis 383", "Tief"]},
               {"last", ["heute"]}
             ]

    assert Enum.flat_map(names, &Floki.attribute(&1, "data-kind")) == ~w(mark box last)
    sides = for name <- names, do: name |> Floki.attribute("data-sides") |> hd() |> String.split()
    assert Enum.map(sides, &hd/1) == ~w(left-top below right)
    assert Enum.all?(sides, &(length(&1) > 1))

    [rule, box, last] =
      for name <- names do
        name
        |> Floki.attribute("data-box")
        |> hd()
        |> String.split()
        |> Enum.map(&String.to_float/1)
      end

    [mark] = Floki.find(doc, "line.chart-plot__mark.is-estimated")
    x = mark |> Floki.attribute("x1") |> hd() |> String.to_float()
    assert rule == [Float.round(x / 10, 2), 0.0, Float.round(x / 10, 2), 100.0]

    [wash] = Floki.find(doc, "rect.chart-plot__box[data-key='next_low']")

    [left, top, width, height] =
      for name <- ~w(x y width height),
          do: wash |> Floki.attribute(name) |> hd() |> String.to_float()

    for {at, of_wash} <- Enum.zip(box, [left, top, left + width, top + height]),
        do: assert_in_delta(at, of_wash / 10, 0.02)

    assert_in_delta 100 - Enum.at(box, 3), 14, 0.1

    assert [x0, y0, x0, y0] = last

    assert Floki.attribute(doc, "[data-role='plot-last']", "style") == [
             "left: #{:erlang.float_to_binary(x0, decimals: 2)}%; top: #{:erlang.float_to_binary(y0, decimals: 2)}%"
           ]

    plain = render_cycle(%{boxes: Enum.map(bands(), &Map.delete(&1, :names))})
    assert Floki.find(plain, ".chart-plot__names, .has-names") == []
  end

  # Acceptance criteria (Sprint 46 C5):
  # - `dates: :years` names each year under its first day in place of the month
  #   starts; every second one is `is-spare`, for a plot too narrow for all,
  #   where there are more than three, and the middle one of three
  #   `is-spare-of-three`, for a narrower one.
  # - A time axis with fewer than two years' first days keeps the month starts.
  # - `unit: {:thousands, currency}` writes an amount in thousands, and its
  #   values are hidden in the privacy mode as any amount.
  test "years under the plot, and an amount in thousands beside it" do
    years = render_cycle(%{dates: :years})
    assert texts(years, ".chart-plot__date") == ~w(2026 2027 2028 2029)
    assert texts(years, ".chart-plot__date.is-spare") == ~w(2027 2029)

    [first | _] = Floki.attribute(years, ".chart-plot__date", "style")
    days = Date.diff(~D[2026-01-01], ~D[2025-07-15]) / Date.diff(~D[2029-05-15], ~D[2025-07-15])
    assert first == "left: #{:erlang.float_to_binary(days * 100, decimals: 2)}%"

    three = render_cycle(%{dates: :years, domain: {~D[2025-07-15], ~D[2028-06-15]}})
    assert texts(three, ".chart-plot__date.is-spare-of-three") == ["2027"]
    assert Floki.find(three, ".is-spare") == []

    short = render_cycle(%{dates: :years, domain: {~D[2025-07-15], ~D[2027-06-15]}})
    assert texts(short, ".chart-plot__date") == ~w(2026 2027)
    assert Floki.find(short, ".is-spare, .is-spare-of-three") == []

    months = render_cycle(%{dates: :years, domain: {~D[2025-07-15], ~D[2026-12-15]}})
    assert length(Floki.find(months, ".chart-plot__date")) > 2

    thousands = %{
      points: points(~w(63000 126000 51900), ~D[2025-07-15], 240),
      unit: {:thousands, "EUR"}
    }

    doc = render_cycle(thousands)
    assert texts(doc, ".chart-plot__value") == ~w(50 100)

    PrivacyMode.put(true)
    hidden = render_cycle(thousands)
    PrivacyMode.put(false)
    assert Enum.all?(texts(hidden, ".chart-plot__value"), &(&1 == ""))
    assert Floki.attribute(hidden, "[data-role='plot-last']", "data-value") == []
  end

  # The log variant of the one pure function the round ticks come from.
  test "the log axis takes round values: decades, thinned decades, or linear steps" do
    assert {lo, hi, {[500.0, 1000.0, 2000.0, 5000.0], 100.0}} =
             ChartAxis.plot_log_ticks(300, 5599.5)

    assert lo < 300 and hi > 5599.5

    # Seven decades: every other one.
    assert {_lo, _hi, {[1.0, 100.0, 10_000.0, 1_000_000.0], 1.0}} =
             ChartAxis.plot_log_ticks(1, 1_000_000)

    # Under a step of 1-2-5: round linear steps on the log axis.
    assert {_lo, _hi, {[300.0, 325.0, 350.0, 375.0], 25.0}} = ChartAxis.plot_log_ticks(300, 383)

    # A flat course spans a factor around its value.
    assert {lo, hi, {ticks, _step}} = ChartAxis.plot_log_ticks(1000, 1000)
    assert lo < 1000 and hi > 1000 and length(ticks) >= 2
  end

  defp assert_close(node, attribute, expected) do
    [value] = Floki.attribute(node, attribute)
    {number, ""} = Float.parse(value)
    assert_in_delta number, expected, 0.06
  end

  # User story (ADR-0063 §2; board ux-design-2027-01-01-sprint45/01 ②):
  # As the operator comparing what went in and what came out of my depots,
  # I want a month's two amounts over and under one line, on one scale,
  # so that a tall bar is a large amount whichever side it stands on.
  #
  # Acceptance criteria:
  # - Each month has its slot; a bar starts at the zero line and is as high as its
  #   amount on the one scale; a month without an amount has none and still says
  #   its title, and a small one beside a large one is still to be seen.
  # - The hairlines stand at round values, both ways without a sign; a count's
  #   are whole. The dates stand under the middle of their months.
  # - An axis in thousands or millions shows its values divided, and no bar
  #   changes: the words over the chart name the unit.
  # - In the privacy mode an axis of amounts shows no value, one of counts does.
  test "months draw their amounts over and under one zero line" do
    draw = fn unit, months, per ->
      assigns = %{unit: unit, months: months, per: per}

      ~H"""
      <ChartPlot.month_bars id="b" label="Je Monat" unit={@unit} months={@months} per={@per} />
      """
      |> rendered_to_string()
      |> Floki.parse_fragment!()
    end

    month = fn first, up, down ->
      %{month: first, up: Decimal.new(up), down: Decimal.new(down), title: "#{first}"}
    end

    months = [
      month.(~D[2026-01-01], "3000", "0"),
      month.(~D[2026-02-01], "0", "0"),
      month.(~D[2026-03-01], "1500", "1000")
    ]

    doc = draw.(:money, months, 1)
    assert texts(doc, ".chart-plot__value") == ["1.000", "0", "1.000", "2.000", "3.000"]
    assert length(Floki.find(doc, "line.chart-plot__rule.is-zero")) == 1

    bars = fn doc ->
      for bar <- Floki.find(doc, "[data-role='plot-bar']") do
        [side, x, y, width, height] =
          Enum.map(~w(data-side x y width height), &(bar |> Floki.attribute(&1) |> hd()))

        {side, x, y, width, height}
      end
    end

    # Four steps of 1.000: the zero line stands at three quarters.
    assert bars.(doc) == [
             {"up", "136.67", "0.00", "60.00", "750.00"},
             {"up", "803.33", "375.00", "60.00", "375.00"},
             {"down", "803.33", "750.00", "60.00", "250.00"}
           ]

    for {per, values} <- [
          {1_000, ["1", "0", "1", "2", "3"]},
          {2_000, ["0,5", "0,0", "0,5", "1,0", "1,5"]}
        ] do
      divided = draw.(:money, months, per)
      assert {per, texts(divided, ".chart-plot__value")} == {per, values}
      assert bars.(divided) == bars.(doc)
    end

    assert texts(doc, "[data-role='plot-month'] title") ==
             ["2026-01-01", "2026-02-01", "2026-03-01"]

    assert texts(doc, ".chart-plot__date") == ["Jan", "Feb", "Mär"]

    assert doc |> Floki.find(".chart-plot__date") |> Floki.attribute("style") |> hd() ==
             "left: 16.67%"

    small = draw.(:money, [month.(~D[2026-01-01], "90000", "1")], 1)
    assert [{"up", _, _, _, _}, {"down", _, _, _, "0.01"}] = bars.(small)
    assert small |> Floki.find(".is-least") |> Floki.attribute("data-side") == ["down"]
    assert Floki.find(doc, ".is-least") == []

    # A year's name stands under its January, and none over the tile's edge.
    years = for n <- 0..36, do: month.(Date.shift(~D[2024-01-01], month: n), "1", "0")

    assert texts(draw.(:money, years, 1), ".chart-plot__date") == ["2024", "2025", "2026"]

    counts = [month.(~D[2026-01-01], "7", "3")]
    assert texts(draw.(:count, counts, 1), ".chart-plot__value") == ["5", "0", "5", "10"]

    PrivacyMode.put(true)
    assert texts(draw.(:money, months, 1), ".chart-plot__value") == []
    assert texts(draw.(:count, counts, 1), ".chart-plot__value") == ["5", "0", "5", "10"]
  end
end
