defmodule PortfolixirWeb.Components.SecurityChartGutterTest do
  # The shared chart with its axis in the gutter (`axis: :gutter`; Sprint 39
  # A1, #1594): the chart language's type for the page sections a dashboard
  # draws (ADR-0062's amendment of 2026-12-08, point 1, rules 4 and 5). The
  # layout is measured in a real browser (test/browser/chart_language.js);
  # here the markup: the values and dates are HTML beside the plot, the SVG
  # draws none, and the gutter prints the very ticks the SVG axis prints.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias PortfolixirWeb.Components.SecurityChart

  defp quotes do
    for {day, close} <-
          Enum.with_index(~w(-0.4 1.2 2.5 4.1 9.2)) |> Enum.map(fn {c, i} -> {i * 30, c} end) do
      %{date: Date.add(~D[2026-01-05], day), close: Decimal.new(close)}
    end
  end

  defp render_chart(overrides) do
    render_component(
      &SecurityChart.chart/1,
      Map.merge(
        %{
          quotes: quotes(),
          value_mode: :percent_values,
          zero_line?: true,
          show_transactions?: false
        },
        Map.new(overrides)
      )
    )
  end

  # User story: as the operator reading a page section on a phone, I want
  # its axis in the interface's type beside the plot, so that no value
  # lies on the course or over a date.
  test "the gutter prints the SVG axis' values and dates as HTML beside the plot" do
    svg = render_chart(axis: :svg) |> LazyHTML.from_fragment()
    gutter = render_chart(axis: :gutter) |> LazyHTML.from_fragment()

    texts = fn doc, selector ->
      doc |> LazyHTML.query(selector) |> Enum.map(&String.trim(LazyHTML.text(&1)))
    end

    assert texts.(gutter, "[data-role='plot-value']") == texts.(svg, "text.chart-axis-y")
    assert texts.(gutter, "[data-role='plot-date']") == texts.(svg, "text.chart-axis-x")
    assert length(texts.(gutter, "[data-role='plot-value']")) == 5

    # The SVG draws no text and is stretched to its area.
    assert gutter |> LazyHTML.query("svg.security-chart text") |> Enum.count() == 0

    assert gutter
           |> LazyHTML.query(
             ".chart-frame.is-gutter svg.security-chart[preserveAspectRatio='none']"
           )
           |> Enum.count() == 1

    # The axis in the SVG stays the default, the security page's.
    assert svg |> LazyHTML.query(".chart-frame.is-gutter") |> Enum.count() == 0
  end

  test "each value stands at its hairline's height, the dates at the plot's ends" do
    html = render_chart(axis: :gutter)
    doc = LazyHTML.from_fragment(html)

    rules =
      doc
      |> LazyHTML.query(".chart-axes line")
      |> Enum.map(&(&1 |> LazyHTML.attribute("y1") |> hd() |> Float.parse() |> elem(0)))

    tops =
      doc
      |> LazyHTML.query("[data-role='plot-value']")
      |> Enum.map(fn value ->
        [_, at] = Regex.run(~r/top: ([\d.]+)%/, value |> LazyHTML.attribute("style") |> hd())
        String.to_float(at)
      end)

    assert length(rules) == length(tops)

    for {y, top} <- Enum.zip(rules, tops) do
      assert_in_delta y / 320 * 100, top, 0.01
    end

    assert html =~ ~s(class="chart-plot__date is-start")
    assert html =~ ~s(class="chart-plot__date is-end")
  end

  test "the axis-break mark is HTML at the plot's foot, never in the stretched SVG" do
    amounts =
      for {close, i} <- Enum.with_index(~w(76033 78000 81000 79500 84000)) do
        %{date: Date.add(~D[2026-01-05], i * 30), close: Decimal.new(close)}
      end

    doc =
      render_chart(axis: :gutter, quotes: amounts, value_mode: :absolute, zero_line?: false)
      |> LazyHTML.from_fragment()

    assert doc |> LazyHTML.query(".chart-frame__break.chart-axis-break") |> Enum.count() == 1
    assert doc |> LazyHTML.query("svg.security-chart .chart-axis-break") |> Enum.count() == 0
  end
end
