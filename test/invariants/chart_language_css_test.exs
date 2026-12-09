defmodule Portfolixir.Invariants.ChartLanguageCssTest do
  # Rule 7 of the chart language (ADR-0062's amendment of 2026-12-08,
  # point 1; board 02 A of
  # `design-language/mockups/ux-design-2026-12-08-sprint38/`; Sprint 38
  # K1; the plan's D-1, exit criterion 2): one role, one token. The course,
  # its area, a part's wash, a span's wash and the track each have a named
  # colour token, and a rule that draws a plot names a token, never a
  # literal colour or opacity.
  #
  # The tokens and every plot rule stand in `priv/static/app.css` between
  # the markers `/* --- chart language: begin` and `/* --- chart language:
  # end --- */`. A family the language draws (`@families`) has its paint in
  # that region only: a rule elsewhere that names the family may lay it
  # out, never colour it. Each story of the sprint that moves a chart onto
  # the language adds its family here.
  use ExUnit.Case, async: true

  @css_path "priv/static/app.css"
  @begin "/* --- chart language: begin"
  @finish "/* --- chart language: end --- */"

  # The tokens of board 02, rule 7.
  @tokens ~w(--chart-series --chart-area-top --chart-area-foot --chart-part-wash
             --chart-span --chart-span-wash --chart-span-running-wash --chart-track
             --chart-rule --chart-text --chart-surface --chart-line --chart-line-mini
             --chart-edge --chart-type --chart-band --chart-mark)

  # The classes of the plots the language draws.
  @families ~w(chart-plot crash-chart widget-spark stack-band sunburst-seg cycle-plot drift-share widget-bar)

  # The properties that paint: a colour or an opacity.
  @paint ~w(fill stroke color background background-color stop-color border-color
            outline-color fill-opacity stroke-opacity stop-opacity opacity box-shadow
            text-decoration-color caret-color column-rule-color)

  # A value that paints with nothing of its own.
  @neutral ~w(none transparent currentcolor inherit initial unset)

  setup_all do
    css = File.read!(@css_path)
    [_before, rest] = String.split(css, @begin, parts: 2)
    [region, _after] = String.split(rest, @finish, parts: 2)
    outside = String.replace(css, @begin <> region <> @finish, "")
    %{region: region, outside: outside}
  end

  test "the language's tokens are defined in its region", %{region: region} do
    for token <- @tokens do
      assert region =~ ~r/#{Regex.escape(token)}\s*:/,
             "app.css's chart language defines no #{token}"
    end
  end

  # Rule 7, one role one token (the closing act's D1 lens): a token is
  # defined once in the region, so a later story cannot repaint an
  # earlier one's role by defining its token again (`--chart-zero` was
  # the stack's zero line and the signed bar's zero mark at two values,
  # the later winning for both).
  test "each of the language's tokens is defined once in its region", %{region: region} do
    assert twice(region) == []
  end

  test "the check names a token defined twice" do
    css = """
    :root { --chart-zero: var(--color-border-strong); --chart-series: var(--color-accent); }
    [data-theme] { --chart-zero: color-mix(in oklab, var(--color-text-muted) 60%, transparent); }
    """

    assert twice(css) == ["--chart-zero"]
  end

  test "every plot rule in the region names a token, never a literal colour or opacity", %{
    region: region
  } do
    assert literals(region) == []
  end

  test "a family the language draws is painted in the region only", %{outside: outside} do
    painted =
      for {selector, declarations} <- rules(outside),
          family <- @families,
          selector =~ ~r/\.#{family}(?![\w-])|\.#{family}__/,
          {property, value} <- declarations,
          property in @paint,
          not neutral?(value),
          do: "#{selector} { #{property}: #{value} }"

    assert painted == [], "a plot family painted outside the chart language: #{inspect(painted)}"
  end

  # The check's own check (the story workflow's attack case): a literal
  # colour, a literal opacity and a theme's hex in a plot rule are refused;
  # a token, `none` and `currentColor` pass; a token's own definition is
  # no plot rule.
  test "the check refuses a literal colour and a literal opacity" do
    css = """
    :root, [data-theme] { --chart-series: var(--color-accent); --chart-area-top: 0.24; }
    .chart-plot__course { stroke: var(--chart-series); fill: none; }
    .chart-plot__dot { color: currentColor; }
    .chart-plot__span-wash { fill-opacity: 0.32; }
    .chart-plot__rule { stroke: #e4e8ef; }
    .chart-plot__value { color: rgb(90 101 119 / 0.8); }
    """

    assert literals(css) == [
             ".chart-plot__span-wash { fill-opacity: 0.32 }",
             ".chart-plot__rule { stroke: #e4e8ef }",
             ".chart-plot__value { color: rgb(90 101 119 / 0.8) }"
           ]
  end

  # The day's mark is named in the cycle's legend, so it stands at 3:1
  # against the surface like the words naming it (WCAG 1.4.11; the A11y
  # lens of the Sprint 38 closing act): the hairline's token, about 1.2:1,
  # is for the rules nothing names. A box's name is a word: tabular
  # figures set its hyphen as wide as a digit („Top - Band“).
  test "the day's mark at the text's contrast, a box's name in proportional figures",
       %{region: region} do
    declared = fn selector ->
      region |> rules() |> Enum.filter(&(elem(&1, 0) == selector)) |> Enum.flat_map(&elem(&1, 1))
    end

    assert {"stroke", "var(--chart-text)"} in declared.(".chart-plot__mark.is-today")
    assert {"background", "var(--chart-text)"} in declared.(".cycle-plot__swatch--today")
    assert {"font-variant-numeric", "normal"} in declared.(".chart-plot__note")
  end

  # Where the system forces its own colours (a contrast theme), a mark
  # painted by a background or a box-shadow vanishes unless its rule opts
  # out; each of the language's is data — a dot, a legend's swatch, a
  # share — that nothing else draws (the A11y lens of the Sprint 38
  # closing act). A share bar's part takes its colour inline and is named
  # here.
  @inline_marks ~w(.drift-share__part)

  test "a mark painted by a background keeps it under forced colours", %{region: region} do
    assert unforced(region, @inline_marks) == []
  end

  test "the check names a mark forced colours would erase" do
    css = """
    .attack-swatch { background: var(--chart-series); }
    .chart-plot__dot { background: var(--chart-series); }
    @media (forced-colors: active) {
      .chart-plot__dot { forced-color-adjust: none; }
    }
    """

    assert unforced(css, [".attack-inline"]) == [".attack-inline", ".attack-swatch"]
  end

  # The marks of `css` (each painting rule's first class, and `inline`)
  # that no `forced-color-adjust: none` under `forced-colors: active` keeps.
  defp unforced(css, inline) do
    marks =
      for {selector, declarations} <- rules(css),
          Enum.any?(declarations, &(elem(&1, 0) in ~w(background background-color box-shadow))),
          part <- String.split(selector, ","),
          [mark] <- [Regex.run(~r/\.[\w-]+/, String.trim(part))],
          do: mark

    kept =
      for [block] <-
            Regex.scan(
              ~r/@media\s*\(forced-colors:\s*active\)\s*\{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}/,
              String.replace(css, ~r{/\*.*?\*/}s, ""),
              capture: :all_but_first
            ),
          {selector, declarations} <- rules(block),
          {"forced-color-adjust", "none"} in declarations,
          part <- String.split(selector, ","),
          do: String.trim(part)

    (marks ++ inline) |> Enum.uniq() |> Enum.reject(&(&1 in kept)) |> Enum.sort()
  end

  # Every painting declaration of a plot rule that is neither a token nor
  # neutral; the token blocks (`:root`, a theme, an accent) define values
  # and are skipped.
  defp literals(css) do
    for {selector, declarations} <- rules(css),
        not token_block?(selector),
        {property, value} <- declarations,
        property in @paint,
        not neutral?(value),
        not String.contains?(value, "var(--chart-"),
        do: "#{selector} { #{property}: #{value} }"
  end

  # The `--chart-*` tokens the css defines more than once, comments aside.
  defp twice(css) do
    css
    |> String.replace(~r{/\*.*?\*/}s, "")
    |> then(&Regex.scan(~r/(--chart-[\w-]+)\s*:/, &1, capture: :all_but_first))
    |> List.flatten()
    |> Enum.frequencies()
    |> Enum.filter(fn {_token, n} -> n > 1 end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  defp token_block?(selector),
    do: selector =~ ~r/^(:root|\[data-theme|\[data-accent)/

  defp neutral?(value), do: String.downcase(value) in @neutral or value =~ ~r/^url\(/

  # The rules of `css` as {selector, [{property, value}]}, comments
  # removed, the rules inside an at-rule (`@media`, `@container`) read as
  # rules of their own.
  defp rules(css) do
    css
    |> String.replace(~r{/\*.*?\*/}s, "")
    |> then(&Regex.scan(~r/([^{}@;]+)\{([^{}]*)\}/, &1))
    |> Enum.map(fn [_all, selector, body] ->
      declarations =
        for declaration <- String.split(body, ";"),
            [property, value] <- [String.split(declaration, ":", parts: 2)],
            do: {property |> String.trim() |> String.downcase(), String.trim(value)}

      {selector |> String.trim() |> String.replace(~r/\s+/, " "), declarations}
    end)
  end
end
