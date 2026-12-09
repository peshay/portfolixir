defmodule Portfolixir.Invariants.CssTranslucentBandsTest do
  use ExUnit.Case, async: true

  # Sprint 29 P2 (idea I33; board ux-design-2026-11-12-sprint29/05): the
  # stacked chart's bands slightly translucent; since Sprint 38 K3 (board
  # ux-design-2026-12-08-sprint38/02 ②) a wash at the chart language's one
  # strength for a part with a full-colour edge. The rules are CSS only, so
  # the stylesheet is what these tests read; the board draws them in both
  # themes. test/browser/stacked_parts_test.exs measures them drawn.

  @css File.read!("priv/static/app.css")

  # Every rule of the stylesheet as {selector, body}, comments removed.
  defp rules do
    css = Regex.replace(~r{/\*.*?\*/}s, @css, "")

    ~r/([^{}]+)\{([^{}]*)\}/
    |> Regex.scan(css)
    |> Enum.map(fn [_, selector, body] -> {String.trim(selector), body} end)
  end

  defp rule!(selector) do
    case Enum.filter(rules(), fn {sel, _body} -> sel == selector end) do
      [] -> flunk("no rule for #{selector}")
      found -> Enum.map_join(found, "\n", fn {_sel, body} -> body end)
    end
  end

  # User story (I33, board 05; replaced by Sprint 38 K3, board
  # ux-design-2026-12-08-sprint38/02 ②, variant A „45 % mit voller
  # Oberkante“, the chart language's rule 2):
  # As the operator reading the stacked value chart,
  # I want each band a wash of its colour with its edge in the full
  # colour, and the legend's swatches in the full colour,
  # so that the grid shows through, neighbouring bands stay apart by their
  # edges, and a swatch is the colour a band's edge is drawn in.
  #
  # Acceptance criteria:
  # - `.stack-band` fills at `fill-opacity: var(--chart-part-wash)`, the
  #   language's one strength for a part (45 %), with no stroke; its part
  #   below zero (issue 1426) takes the same wash, no rule of its own.
  # - Its edge `.stack-band__edge` carries no fill and a non-scaling
  #   stroke of `--chart-part-edge`; its colour is the band's, inline.
  # - The hover on a clickable band strengthens the wash to
  #   `--chart-part-hover`.
  # - No other rule (a theme, the privacy mode, the legend) sets a band's,
  #   an edge's or a stack swatch's opacity, so the swatches carry the full
  #   colour and both themes and the privacy mode draw the same.
  test "the bands are washes with full-colour edges, their swatches the full colour" do
    assert rule!(".stack-band") =~ ~r/fill-opacity:\s*var\(--chart-part-wash\);/
    assert rule!(".stack-band") =~ ~r/stroke:\s*none;/
    assert rule!(".stack-band__edge") =~ ~r/fill:\s*none;/

    assert rule!(".stack-band__edge") =~
             ~r/stroke-width:\s*var\(--chart-part-edge\);/

    assert rule!(".stack-band__edge") =~
             ~r/vector-effect:\s*non-scaling-stroke;/

    assert rule!(".stack-band[phx-click]:hover") =~
             ~r/fill-opacity:\s*var\(--chart-part-hover\);/

    setters =
      for {selector, body} <- rules(),
          String.contains?(selector, ".stack-band") or String.contains?(selector, "-swatch"),
          String.contains?(selector, "stack"),
          body =~ ~r/(^|[;\s])(fill-)?opacity\s*:/,
          do: selector

    assert Enum.sort(setters) ==
             Enum.sort([".stack-band", ".stack-band[phx-click]:hover"])

    # The markup leaves the strength to the stylesheet: no band, edge or
    # swatch carries an opacity of its own.
    [_before, figure] =
      "lib/portfolixir_web/live/portfolio/stacked_chart.ex"
      |> File.read!()
      |> String.split("def figure(assigns)", parts: 2)

    [figure, _lines] = String.split(figure, "# --- Sprint 28 S4 begin ---", parts: 2)
    refute figure =~ ~r/fill-opacity=|stroke-opacity=|\bopacity=/
  end
end
