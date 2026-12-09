defmodule PortfolixirWeb.Components.StackedChartPartsTest do
  # The stacked chart's bands as parts of a whole (Sprint 38 K3; board 02
  # ② „Teile eines Ganzen“, variant A, 45 % with its edge; ADR-0062's
  # amendment of 2026-12-08, point 1, rule 2; polish list #1358's open
  # line „the stacked chart's values on its bands“). The markup the
  # component draws for a synthetic `Bands` answer; what the browser makes
  # of it is measured by test/browser/stacked_parts_test.exs and
  # test/browser/chart_language_test.exs. Synthetic data only.
  use ExUnit.Case, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.Portfolio.StackedChart
  alias PortfolixirWeb.PrivacyMode

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    on_exit(fn -> PrivacyMode.put(false) end)
    :ok
  end

  @colors %{"category:1" => "#2563eb", "category:2" => "#0d9488", "cash" => "#0ea5e9"}

  # Five days of three bands, the cash below zero on two of them.
  defp result do
    dates = for day <- 0..4, do: Date.add(~D[2026-06-01], day)

    band = fn key, kind, name, values ->
      %{
        key: key,
        kind: kind,
        name: name,
        id: key,
        values: Enum.map(values, &Decimal.new/1),
        end_value: Decimal.new(List.last(values)),
        share: Decimal.new("0.3"),
        change: Decimal.new("0.05")
      }
    end

    %{
      level: :category,
      sort: :size,
      category_id: nil,
      category: nil,
      classification: %{name: "Strategie"},
      base_currency: "EUR",
      as_of: nil,
      dates: dates,
      start_date: hd(dates),
      end_date: List.last(dates),
      bands: [
        band.("cash", :cash, nil, ~w(2000 -500 -250 1000 1500)),
        band.("category:1", :category, "Wachstum", ~w(30000 31000 30500 32000 33000)),
        band.("category:2", :category, "Stabilität", ~w(12000 12100 12200 12150 12300))
      ]
    }
  end

  defp render_figure do
    assigns = %{result: result(), colors: @colors}

    ~H"""
    <StackedChart.figure result={@result} colors={@colors} drill_paths={%{}} />
    """
    |> rendered_to_string()
    |> Floki.parse_fragment!()
  end

  # The vertices of a path's `d` as {x, y}.
  defp vertices(d) do
    ~r/[ML]\s*(-?[\d.]+),(-?[\d.]+)/
    |> Regex.scan(d)
    |> Enum.map(fn [_, x, y] -> {String.to_float(x), String.to_float(y)} end)
  end

  defp attr!(node, name), do: node |> Floki.attribute(name) |> List.first()

  # User story (board 02 ②, variant A; rule 2):
  # As the operator reading what my wealth is made of,
  # I want each band a wash of its category's colour with its outer edge
  # in the full colour, and the legend's swatch in the full colour,
  # so that neighbouring bands stay apart while the areas read light.
  #
  # Acceptance criteria:
  # - Every band's area (`path.stack-band`) is filled in its colour; its
  #   strength is the stylesheet's token, so the path carries no opacity
  #   of its own.
  # - Each area has one edge (`path.stack-band__edge`, `data-edge` its
  #   band's key) in its colour, with
  #   no fill: along its upper edge for a part above zero, along its lower
  #   edge for a part below it (the edge away from the zero line).
  # - The legend's swatch is the band's colour, unweakened.
  test "each band is a wash in its colour with a full-colour edge, its swatch the full colour" do
    doc = render_figure()
    [points] = doc |> Floki.find("svg[data-points]") |> Enum.map(&attr!(&1, "data-points"))
    points = String.to_integer(points)

    bands = Floki.find(doc, "path.stack-band")
    assert length(bands) == 4

    for band <- bands do
      key = attr!(band, "data-band")
      part = attr!(band, "data-part") || "positive"
      color = Map.fetch!(@colors, key)

      assert attr!(band, "fill") == color
      assert attr!(band, "fill-opacity") == nil
      assert attr!(band, "opacity") == nil

      selector =
        "path.stack-band__edge[data-edge='#{key}']" <>
          if(part == "negative", do: "[data-part='negative']", else: ":not([data-part])")

      assert [edge] = Floki.find(doc, selector), "#{key} #{part} has no edge"
      assert attr!(edge, "stroke") == color
      assert attr!(edge, "fill") == "none"

      {upper, lower} = band |> attr!("d") |> vertices() |> Enum.split(points)
      expected = if part == "negative", do: Enum.reverse(lower), else: upper
      assert edge |> attr!("d") |> vertices() == expected
      refute attr!(edge, "d") =~ "Z"
    end

    for {key, color} <- @colors do
      [swatch] = Floki.find(doc, "#stack-legend tr[data-band='#{key}'] .stack-swatch")
      assert attr!(swatch, "style") == "background: #{color}"
    end
  end

  # User story (#1358's open line; board 02 ② and rule 4, rule 5):
  # As the operator reading the stack on any screen,
  # I want its values beside the plot in the interface's type and its
  # dates under it,
  # so that no value's box ever stands on a band.
  #
  # Acceptance criteria:
  # - The plot is the chart language's (`figure[data-chart='parts']`),
  #   named for a screen reader; the stack draws no SVG text at all.
  # - The values are text in the plot's gutter at round steps, 0 among
  #   them since the cash dips below zero, and the zero line is drawn as
  #   its own rule; the dates stand under the plot.
  test "its values stand in a gutter beside the plot, its dates under it, no text on a band" do
    doc = render_figure()

    assert [plot] = Floki.find(doc, "figure[data-chart='parts']")
    assert attr!(plot, "role") == "img"
    assert attr!(plot, "aria-label") == "Wert je Kategorie im Zeitverlauf"
    assert Floki.find(doc, "svg text") == []

    values =
      doc |> Floki.find(".chart-plot__y [data-role='plot-value']") |> Enum.map(&Floki.text/1)

    assert "0" in values
    assert Enum.any?(values, &String.starts_with?(&1, "-"))
    assert [_zero] = Floki.find(doc, "svg line.chart-plot__rule.is-zero")
    assert Floki.find(doc, ".chart-plot__x [data-role='plot-date']") != []
  end
end
