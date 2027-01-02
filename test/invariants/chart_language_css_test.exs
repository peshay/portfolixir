defmodule Portfolixir.Invariants.ChartLanguageCssTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.Stylesheet

  # Rule 7 of the chart language (ADR-0062's amendment of 2026-12-08, point 1;
  # board 02 A of `design-language/mockups/ux-design-2026-12-08-sprint38/`):
  # one role, one token. A rule that draws a plot names a token, never a
  # literal colour or opacity.
  #
  # The tokens and every plot rule stand in `priv/static/app.css` between the
  # markers `/* --- chart language: begin` and `/* --- chart language: end
  # --- */`. A family of classes the region paints is painted there only: a
  # rule elsewhere may lay it out, never colour it.

  @begin "/* --- chart language: begin"
  @finish "/* --- chart language: end --- */"

  # The tokens of board 02, rule 7.
  @tokens ~w(--chart-series --chart-area-top --chart-area-foot --chart-part-wash
             --chart-span --chart-span-wash --chart-band-wash
             --chart-span-pale-wash --chart-span-chosen-wash --chart-span-edge --chart-track
             --chart-rule --chart-text --chart-surface --chart-line --chart-line-mini
             --chart-edge --chart-type --chart-band --chart-mark --chart-text-strong)

  # A property paints when its name speaks of a colour, an opacity or a thing
  # drawn in one, unless it ends on that thing's shape. A name this does not
  # know as a shape is read as paint; a custom property paints nothing itself.
  @paint ~r/\A(?!--).*(?:color|opacity|background|border|outline|shadow|fill|stroke|filter|mask|column-rule|text-decoration|text-emphasis)/
  @shape ~r/-(?:width|style|radius|collapse|spacing|offset|linecap|linejoin|miterlimit|dasharray|dashoffset|size|position|repeat|clip|origin|adjust)\z|\Afill-rule\z/

  # A value that paints with nothing of its own.
  @neutral ~w(none transparent currentcolor inherit initial unset 0)

  # What may stand beside a token in a colour: a mix with nothing at a token's
  # strength, a shadow's or a line's place and style.
  @beside ~r/\A(?:color-mix|calc|in (?:srgb|oklab)|transparent|inset|solid|dashed|-?\d+px|0|-?\d+ \*|\* 100%|[\s(),])*\z/
  @token ~r/var\(--chart-[\w-]+\)/

  # What a painted family draws outside the region, each with its reason.
  @drift_bar "the drift bar of the off-target rows keeps the general tokens it had before the language"
  @painted_elsewhere %{
    ".drift-bar { background }" => @drift_bar,
    ".drift-bar::before { background }" => @drift_bar,
    ".drift-bar__fill.is-over { background }" => @drift_bar,
    ".drift-bar__fill.is-under { background }" => @drift_bar
  }

  setup_all do
    css = Stylesheet.css()
    [before, rest] = String.split(css, @begin, parts: 2)
    [region, later] = String.split(rest, @finish, parts: 2)
    %{region: "/*" <> region, outside: before <> later}
  end

  # User story (ADR-0062's amendment of 2026-12-08, rule 7):
  # As a maintainer changing what a plot's course, wash or rule looks like,
  # I want each role's token defined once, in the language's region,
  # so that a later story cannot repaint an earlier one's role by defining its
  # token again.
  test "each of the language's tokens is defined once, in its region", %{
    region: region,
    outside: outside
  } do
    defined =
      for {_selector, "--chart-" <> _ = token, _value} <- Stylesheet.declarations(region),
          do: token

    assert @tokens -- defined == [], "the chart language defines no such token"
    assert twice(region) == [], "a token of the chart language is defined twice"

    assert redefined(region, outside) == [],
           "a token of the chart language is defined again outside its region"
  end

  test "the check names a token defined twice, in the region or outside it" do
    css = """
    :root { --chart-zero: var(--color-border-strong); --chart-series: var(--color-accent); }
    [data-theme] { --chart-zero: color-mix(in oklab, var(--color-text-muted) 60%, transparent); }
    """

    assert twice(css) == ["--chart-zero"]

    outside = ".dash-tile { --chart-series: var(--color-text); --chart-own: 1px; }"
    assert redefined(css, outside) == ["--chart-series"]
  end

  # User story (ADR-0062's amendment of 2026-12-08, rule 7):
  # As the operator who reads a dashboard's tiles as one product,
  # I want every plot painted with the language's tokens, in one place of the
  # stylesheet,
  # so that no tile draws a chart in colours of its own.
  test "every plot rule in the region names a token, never a literal colour or opacity", %{
    region: region
  } do
    assert literals(region) == []
  end

  test "a family the region paints is painted there only", %{region: region, outside: outside} do
    assert_registry(
      painted_outside(region, outside),
      @painted_elsewhere,
      "rules that paint a plot family outside the chart language"
    )
  end

  test "the checks refuse a literal and a family's paint outside the region" do
    region = """
    :root, [data-theme] { --chart-series: var(--color-accent); --chart-area-top: 0.24; }
    .chart-plot__course { stroke: var(--chart-series); fill: none; }
    .chart-plot__dot { color: currentColor; box-shadow: inset 0 0 0 2px var(--chart-surface); }
    .years-plot__swatch {
      background: color-mix(in srgb, var(--chart-band) calc(var(--chart-wash) * 100%), transparent);
    }
    .chart-plot__span-wash { fill-opacity: 0.32; }
    .chart-plot__rule { stroke: #e4e8ef; }
    .chart-plot__value { color: rgb(90 101 119 / 0.8); }
    .chart-plot__wash { background: color-mix(in srgb, var(--chart-band) 12%, transparent); }
    .chart-plot__mix { background: color-mix(in srgb, var(--chart-band), teal); }
    .chart-plot__edge { border-bottom: 1px solid rgb(90 101 119); }
    .chart-plot__side { border-inline-start: 1px solid teal; border-radius: 2px; stroke-width: 2px; }
    [data-theme="dark"] .chart-plot__course { stroke: #fff; }
    """

    assert literals(region) == [
             ".chart-plot__span-wash { fill-opacity: 0.32 }",
             ".chart-plot__rule { stroke: #e4e8ef }",
             ".chart-plot__value { color: rgb(90 101 119 / 0.8) }",
             ".chart-plot__wash { background: color-mix(in srgb, var(--chart-band) 12%, transparent) }",
             ".chart-plot__mix { background: color-mix(in srgb, var(--chart-band), teal) }",
             ".chart-plot__edge { border-bottom: 1px solid rgb(90 101 119) }",
             ".chart-plot__side { border-inline-start: 1px solid teal }",
             "[data-theme=\"dark\"] .chart-plot__course { stroke: #fff }"
           ]

    outside = """
    .chart-plot { height: 240px; fill: none; }
    .chart-plots { color: var(--color-text); }
    .tile .chart-plot { color: var(--color-text); }
    .chart-plot__value { opacity: 0.8; }
    .years-plot--narrow::before { background: var(--color-accent); }
    [data-theme="dark"] .chart-plot__edge { border-top-color: var(--color-border); }
    """

    assert painted_outside(region, outside) == [
             ".tile .chart-plot { color }",
             ".chart-plot__value { opacity }",
             ".years-plot--narrow::before { background }",
             "[data-theme=\"dark\"] .chart-plot__edge { border-top-color }"
           ]
  end

  # A share bar's part takes its colour inline and is named here.
  @inline_marks ~w(.drift-share__part)

  # User story (WCAG 1.4.11; the chart language's rule for contrast themes):
  # As the operator whose system forces its own colours,
  # I want each dot, legend swatch and share that only a background draws to
  # keep its colour,
  # so that no data vanishes from a plot.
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

  # The tokens `outside` defines although `region` does.
  defp redefined(region, outside) do
    defined =
      for {_selector, "--chart-" <> _ = token, _} <- Stylesheet.declarations(region), do: token

    for {_selector, token, _value} <- Stylesheet.declarations(outside),
        token in defined,
        do: token
  end

  # The `--chart-*` tokens the css defines more than once.
  defp twice(css) do
    tokens =
      for {_selector, "--chart-" <> _ = token, _value} <- Stylesheet.declarations(css), do: token

    Enum.uniq(tokens -- Enum.uniq(tokens))
  end

  # Every painting declaration of a plot rule that is neither a token nor
  # neutral.
  defp literals(css) do
    for {selector, property, value} <- paints(css),
        not token_only?(property, value),
        do: "#{selector} { #{property}: #{value} }"
  end

  # Every painting declaration of `outside` whose selector names a family of
  # classes `region` paints: the class itself, a part (`__`) or a form (`--`).
  defp painted_outside(region, outside) do
    families = families(region)

    for {selector, property, _value} <- paints(outside),
        Enum.any?(families, &(selector =~ ~r/\.#{&1}(?:__|--|(?![\w-]))/)),
        do: "#{selector} { #{property} }"
  end

  # The families the region paints or keeps under forced colours, read from
  # the class a rule ends on: `.chart-plot .stack-band--other` is of
  # `stack-band`. A rule for a class in one state (`.chart-frame.is-gutter`)
  # names no family: the class itself is another chart's.
  defp families(region) do
    kept =
      for {selector, "forced-color-adjust", _none} <- Stylesheet.declarations(region),
          do: selector

    painted = for {selector, _property, _value} <- paints(region), do: selector

    for selector <- painted ++ kept,
        part <- String.split(selector, ","),
        [_, class] <- [Regex.run(~r/(?:^|\s)\.([\w-]+)(?:::[\w-]+)?\z/, part)],
        uniq: true,
        do: class |> String.split(~r/__|--/) |> hd()
  end

  # The painting declarations of `css` that are not neutral.
  defp paints(css) do
    for {selector, property, value} <- Stylesheet.declarations(css),
        property =~ @paint and not (property =~ @shape),
        property =~ "opacity" or not neutral?(value),
        do: {selector, property, value}
  end

  defp neutral?(value), do: String.downcase(value) in @neutral or value =~ ~r/^url\(/

  defp token_only?(property, value) do
    if property =~ "opacity",
      do: value =~ ~r/\A#{@token.source}\z/,
      else: value =~ @token and Regex.replace(@token, value, "") =~ @beside
  end

  # The marks of `css` (each rule painting a background or a shadow, by its
  # first class, and `inline`) that no `forced-color-adjust: none` under
  # `forced-colors: active` keeps.
  defp unforced(css, inline) do
    marks =
      for {selector, property, _value} <- Stylesheet.declarations(css),
          property in ~w(background background-color box-shadow),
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
          {selector, "forced-color-adjust", "none"} <- Stylesheet.declarations(block),
          part <- String.split(selector, ","),
          do: String.trim(part)

    (marks ++ inline) |> Enum.uniq() |> Enum.reject(&(&1 in kept)) |> Enum.sort()
  end
end
