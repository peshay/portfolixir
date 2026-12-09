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
        %{id: "p", label: "Verlauf", unit: {:money, "EUR"}, spans: [], from_zero: false},
        attrs
      )

    ~H"""
    <ChartPlot.course id={@id} label={@label} points={@points} unit={@unit} spans={@spans} from_zero={@from_zero} />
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
    assert "+2,0 %" in texts(percent, ".chart-plot__value")
  end

  # Acceptance criteria (the return's course, K2):
  # - A percent course from zero has a hairline at 0,0 % and signs its
  #   values, each with one decimal: −2,0 % below, +2,0 % above.
  test "a percent course from zero signs its values and has its zero" do
    doc =
      render_course(%{points: points(~w(0 0.01 -0.032 0.004)), unit: :percent, from_zero: true})

    values = texts(doc, ".chart-plot__value")
    assert "0,0 %" in values
    assert "−2,0 %" in values
    assert "+2,0 %" in values
  end

  # Acceptance criteria (the empty state):
  # - Fewer than two numbers draw nothing: the caller says so in words.
  test "one point and none draw no plot" do
    assert Floki.find(render_course(%{points: points(~w(88307.02))}), "figure") == []
    assert Floki.find(render_course(%{points: []}), "figure") == []
  end

  # Acceptance criteria (rule 3):
  # - A span is a wash with two edges; a running one says so; one outside
  #   the period is left out.
  test "a span is a wash with its two edges, a running one marked" do
    doc =
      render_course(%{
        points: points(~w(100 90 95 99), ~D[2026-01-01], 30),
        spans: [
          %{from: ~D[2026-01-20], to: ~D[2026-02-10]},
          %{from: ~D[2026-03-01], to: ~D[2026-04-30], running: true},
          %{from: ~D[2020-01-01], to: ~D[2020-02-01]}
        ]
      })

    assert length(Floki.find(doc, "g.chart-plot__span")) == 2
    assert length(Floki.find(doc, "g.chart-plot__span.is-running")) == 1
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

  # Acceptance criteria (Sprint 38 K4; board 02 ③, rule 3: „Its name
  # stands on the plot only where it fits whole and crosses no rule“):
  # - A span with a `label` gets its name in a row above the plot, in the
  #   interface's type outside the SVG, from its start to the next named
  #   span's start or its own end, whichever comes first, so two names
  #   never share room; a span without one gets none, and with none the
  #   plot draws no row.
  # - The row is measured in the browser (`phx-hook="PlotSpanLabels"`):
  #   a name drawn only where it fits its room whole.
  test "a named span gets its name above the plot, in its own room" do
    spans = [
      %{from: ~D[2026-01-11], to: ~D[2026-03-01], key: "a", label: "Erster Fall"},
      %{from: ~D[2026-02-10], to: ~D[2026-02-20], key: "b", label: "Zweiter Fall"},
      %{from: ~D[2026-03-02], to: ~D[2026-03-12], key: "c"},
      %{from: ~D[2026-03-22], to: ~D[2026-04-11], key: "d", label: "läuft −11,5%", running: true}
    ]

    doc =
      render_course(%{points: points(~w(100 90 95 99), ~D[2026-01-01], 50), spans: spans})

    assert [row] = Floki.find(doc, "figure.chart-plot.has-labels .chart-plot__labels")
    assert Floki.attribute(row, "phx-hook") == ["PlotSpanLabels"]
    assert Floki.attribute(row, "aria-hidden") == ["true"]

    labels = Floki.find(row, "[data-role='plot-span-label']")
    assert Enum.map(labels, &hd(Floki.attribute(&1, "data-key"))) == ~w(a b d)
    assert Enum.map(labels, &Floki.text/1) == ["Erster Fall", "Zweiter Fall", "läuft −11,5%"]

    # 150 days: „a“ from day 10 to „b“'s start on day 40, „b“ its own ten
    # days, „d“ its own twenty from day 80.
    assert Enum.map(labels, &hd(Floki.attribute(&1, "style"))) == [
             "left: 6.67%; width: 20.00%",
             "left: 26.67%; width: 6.67%",
             "left: 53.33%; width: 13.33%"
           ]

    assert Floki.find(doc, "[data-role='plot-span-label'].is-running[data-key='d']") != []

    plain =
      render_course(%{
        points: points(~w(100 90 95 99)),
        spans: [%{from: ~D[2026-01-11], to: ~D[2026-02-01]}]
      })

    assert Floki.find(plain, ".chart-plot__labels") == []
    assert Floki.find(plain, "figure.has-labels") == []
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
end
