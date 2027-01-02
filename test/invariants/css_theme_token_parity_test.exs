defmodule Portfolixir.Invariants.CssThemeTokenParityTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.Stylesheet

  # The design tokens of app.css against DESIGN.md: where each is set, what it
  # holds, and who may use it. The contrast of the colours is computed in
  # css_accent_contrast_test.exs, the chart language's tokens are held in
  # chart_language_css_test.exs.

  @css_path "priv/static/app.css"

  # The theme's block and the selector it stands under.
  @blocks [
    root: ":root",
    system_dark: ":root",
    light: ~s([data-theme="light"]),
    dark: ~s([data-theme="dark"])
  ]
  @modes [root: :light, light: :light, system_dark: :dark, dark: :dark]

  # Colours that are one value in every theme, set in `:root` alone.
  @one_for_every_theme ~w(brand-violet-1 brand-violet-2 brand-teal-1 brand-teal-2
                          brand-coral-1 brand-coral-2 color-logo-plate)

  # User story (issues 643, 650):
  # As the operator who forces a theme against the system's,
  # I want every token a theme changes set in each theme's block,
  # so that no tint and no shadow of the other theme is left on the page.
  test "every theme block sets the same tokens, and no colour stands in :root alone" do
    root = Stylesheet.tokens(:root)
    dark = names(:dark)

    for theme <- [:system_dark, :light] do
      assert names(theme) == dark,
             "#{theme} and dark set different tokens: " <>
               "only #{theme}: #{inspect(names(theme) -- dark)}, only dark: #{inspect(dark -- names(theme))}"
    end

    assert dark -- Map.keys(root) == [],
           "set by the themes and not by :root, so undefined under a light system"

    one_value =
      for {name, value} <- root,
          Stylesheet.literal_colours(value) != [],
          name not in dark,
          do: name

    assert Enum.sort(one_value) == Enum.sort(@one_for_every_theme),
           "a colour of :root the dark theme does not change, or a listed one that is gone"
  end

  # What a system's scheme repaints beside the tokens and a chosen theme does
  # not: known defects of 2026-12-24, one that is repaired leaves the list.
  @follows_the_system "a known defect: under a chosen theme the ground follows the system's"
  @never_dark "a known defect: the light ground written later wins, on a dark system too"
  @system_alone %{
    {".search-field", "background"} => @follows_the_system,
    {".alert-warning", "background"} => @follows_the_system,
    {"dialog.filter-sheet::backdrop", "background"} => @never_dark,
    {"dialog.booking-drawer::backdrop", "background"} => @never_dark
  }

  # User story (issue 643):
  # As the operator who forces a theme against the system's,
  # I want what a dark system repaints by itself set for each chosen theme too,
  # so that no part of the page stays dark on a light one.
  test "what a rule for the system's scheme sets, both chosen themes set" do
    rules = Stylesheet.placed_rules()

    for_the_system =
      for {around, selectors, body} <- rules,
          Enum.any?(around, &(&1 =~ "prefers-color-scheme")),
          selector <- String.split(selectors, ", "),
          property <- properties(body),
          do: {selector, property}

    assert {".brand-mark-dark", "display"} in for_the_system, "the scan reads no such rule"

    missing =
      for {selector, property} <- for_the_system,
          Enum.any?(~w(light dark), fn theme ->
            # The page itself is `:root` for the system and the theme's own element.
            chosen =
              String.trim(
                ~s([data-theme="#{theme}"] #{String.replace(selector, ~r"^:root ?", "")})
              )

            not Enum.any?(rules, fn {around, selectors, body} ->
              around == [] and chosen in String.split(selectors, ", ") and
                property in properties(body)
            end)
          end),
          do: {selector, property}

    assert_registry(
      missing,
      @system_alone,
      "rules for the system's scheme that no chosen theme has"
    )
  end

  # Where a token stands beside the theme blocks, each with its reason.
  @accent_block "the accent the operator chose takes the place of the default one"
  @narrow_figure "a widget's figure is smaller in a narrower dashboard, by its container"
  @scoped (for accent <- ~w(violet teal coral),
               token <- ~w(color-accent color-accent-soft),
               into: %{} do
             {{~s([data-accent="#{accent}"]), token}, @accent_block}
           end)
          |> Map.merge(
            Map.new(~w(widget-figure-s widget-figure-m widget-figure-secondary), fn token ->
              {{".dashboard-grid > .dashboard-widget:not(.widget--row, .widget--full)", token},
               @narrow_figure}
            end)
          )
          |> Map.put({".dashboard-grid > .widget--s", "widget-figure-s"}, @narrow_figure)

  # User story:
  # As a maintainer holding the stylesheet against DESIGN.md,
  # I want a design token set in its theme blocks and nowhere else,
  # so that no later rule, media block or accent gives a colour, a step of the
  # spacing scale or the gain and the loss a second value.
  test "a design token is set in its theme blocks only" do
    root = Stylesheet.tokens(:root)

    own = for {theme, selector} <- @blocks, name <- names(theme), do: {selector, name}

    set =
      for {selector, "--" <> name, _value} <- Stylesheet.declarations(),
          Map.has_key?(root, name),
          do: {selector, name}

    assert_registry(set -- own, @scoped, "token set outside its theme blocks")
  end

  # {token, light, dark}: the values decided with the owner or stated in
  # DESIGN.md (issues 449, 450, 642, 643, 644, 650, 908; board
  # 04-number-colours of ux-design-2026-11-02-sprint23, pick Q7 C).
  @decided [
             # One green and one red, whatever the accent.
             {"color-positive", "var(--color-accent-teal)", "var(--color-accent-teal)"},
             {"color-danger", "var(--color-accent-coral)", "var(--color-accent-coral)"},
             {"color-accent-teal", "#0f766e", "#2dd4bf"},
             {"color-accent-coral", "#ce1b42", "#fb7185"},
             # The logo keeps the brand's coral.
             {"brand-coral-2", "#e11d48", "#e11d48"},
             # Ink on the bright accent fills of the dark theme.
             {"color-on-accent", "#ffffff", "#0b0f14"},
             {"color-warning-soft", "#fffbeb", "rgb(251 191 36 / 0.16)"},
             {"shadow-sm", "0 1px 2px rgb(15 23 42 / 0.05)", "0 1px 3px rgb(0 0 0 / 0.5)"},
             # A selection follows the accent and the theme.
             {"color-selected", "var(--color-accent-soft)", "var(--color-accent-soft)"}
           ] ++
             for(
               {px, n} <- Enum.with_index(~w(4px 8px 12px 16px 20px 24px 32px 48px), 1),
               do: {"space-#{n}", px, px}
             )

  # User story:
  # As the operator who compares two screens in the theme and accent I chose,
  # I want the decided colours, the small shadow and the 4 px spacing scale to
  # hold their value in every theme,
  # so that a drifted token does not change the look unseen.
  test "each decided token holds its value in every theme" do
    drifted =
      for {token, light, dark} <- @decided,
          {theme, mode} <- @modes,
          expected = if(mode == :light, do: light, else: dark),
          set = Map.get(Stylesheet.tokens(theme), token, Stylesheet.tokens(:root)[token]),
          set != expected,
          do: "#{token} in #{theme} is #{inspect(set)}, decided #{expected}"

    assert drifted == [], Enum.join(drifted, "\n")
  end

  # User story (issue 644):
  # As a maintainer renaming a token,
  # I want every reference in app.css to name a token app.css defines or a
  # template sets inline,
  # so that no fallback value hides behind a name that is gone.
  test "every var(--x) reference in app.css resolves to a defined token" do
    css = Stylesheet.css()

    defined =
      for source <- [
            css | "lib/portfolixir_web/**/*.ex" |> Path.wildcard() |> Enum.map(&File.read!/1)
          ],
          [name] <- Regex.scan(~r/--([\w-]+)\s*:/, source, capture: :all_but_first),
          into: MapSet.new(),
          do: name

    undefined =
      for {line, number} <- css |> String.split("\n") |> Enum.with_index(1),
          [name] <- Regex.scan(~r/var\(\s*--([\w-]+)/, line, capture: :all_but_first),
          name not in defined,
          do: "#{@css_path}:#{number}: --#{name}"

    assert undefined == [], "references to undefined tokens:\n" <> Enum.join(undefined, "\n")
  end

  # The rules that name one fixed accent, each with its reason.
  @swatch "a swatch of the accent picker shows its own colour"
  @series "a moving average, told from its neighbour by its dash as well"
  @fixed_accents %{
    {".accent-dot-violet, .accent-current-dot-violet", "color-accent-violet"} => @swatch,
    {".accent-dot-teal, .accent-current-dot-teal", "color-accent-teal"} => @swatch,
    {".accent-dot-coral, .accent-current-dot-coral", "color-accent-coral"} => @swatch,
    {".chart-ma-50", "color-accent-teal"} => @series,
    {".chart-ma-200", "color-accent-coral"} => @series,
    {":root, [data-theme], [data-accent]", "color-accent-violet"} =>
      "--chart-buy of the chart language: teal and coral are the gain's and the loss's colour, " <>
        "and a buy is neither, whichever accent is picked (ADR-0063 §2)",
    {".alert-error", "color-accent-coral-soft"} =>
      "the problem tint, written before --color-danger-soft named the role"
  }

  # User story (issue 644):
  # As the operator who picked another accent than violet,
  # I want only the picker's swatches and the moving averages to name a fixed
  # accent,
  # so that every other surface follows my choice.
  test "a rule names a fixed accent only where it is registered" do
    names = Enum.join(Stylesheet.accents(), "|")
    fixed_accent = ~r/--(color-accent-(?:#{names})[\w-]*)/

    fixed =
      for {selector, _property, value} <- Stylesheet.declarations(),
          not (selector =~ ~r/^(:root|\[data-(theme|accent)=\S+\])$/),
          [name] <- Regex.scan(fixed_accent, value, capture: :all_but_first),
          do: {selector, name}

    assert_registry(fixed, @fixed_accents, "rules that name a fixed accent")
  end

  # User story (board 04-number-colours of ux-design-2026-11-02-sprint23):
  # As the operator reading a dashboard's cards under any accent,
  # I want an unsigned figure in the text colour, a gain and a loss in their
  # own, and the accent kept for controls,
  # so that a total never reads as a gain or a loss, or as a link.
  test "a figure is never painted in the accent, a signed one in the gain or the loss colour" do
    declarations = Stylesheet.declarations()

    for {selector, colour} <- [
          {".stat strong", "var(--color-text)"},
          {".stat .is-positive", "var(--color-positive)"},
          {".stat .is-negative", "var(--color-danger)"}
        ] do
      assert for({^selector, "color", set} <- declarations, do: set) == [colour], selector
    end

    accented =
      for {selector, property, value} <- declarations,
          property in ~w(color fill),
          selector =~ ~r/\bstrong\b|\bdd\b|value|\.num\b|figure|amount/,
          value =~ ~r/var\(--color-accent\s*[,)]/,
          do: selector

    assert accented == [], "figures painted in the accent: #{inspect(accented)}"

    signed =
      for {selector, property, value} <- declarations,
          property in ~w(color fill),
          {sign, token} <- [{"is-positive", "positive"}, {"is-negative", "danger"}],
          selector =~ sign,
          value != "var(--color-#{token})",
          do: {selector, value}

    assert signed == [], "signed figures in a colour of their own: #{inspect(signed)}"
  end

  # Spacings written in px off the 4 px scale, as counted on 2027-01-01. Only
  # ever lowered: DESIGN.md → Layout & Spacing calls them drift.
  @off_scale 328

  # User story (issue 450, UX-DR14):
  # As a maintainer keeping spacing on one 4 px scale,
  # I want the margins, paddings and gaps off the scale counted,
  # so that a new rule takes a step of the scale and the old drift only shrinks.
  test "no margin, padding or gap off the spacing scale is added" do
    steps = for n <- 1..8, do: Stylesheet.token!(:root, "space-#{n}")

    off =
      for {selector, property, value} <- Stylesheet.declarations(),
          property =~ ~r/^(margin|padding|(row-|column-)?gap)/,
          [px] <- Regex.scan(~r/(?<![\w.-])-?([\d.]+px)/, value, capture: :all_but_first),
          px not in ["0px" | steps],
          do: "#{selector} { #{property}: #{value} }"

    assert length(off) <= @off_scale, """
    #{length(off)} spacings off the scale, #{@off_scale} allowed. Use var(--space-1) to
    var(--space-8); the newest are among:
    #{Enum.join(off, "\n")}
    """

    assert length(off) == @off_scale, "the drift shrank: lower @off_scale to #{length(off)}"
  end

  # User story (issue 450, UX-DR14):
  # As the operator moving between pages,
  # I want a page's, a panel's and a section's headings to take their size and
  # weight from one ramp,
  # so that a heading of one level looks the same on every page.
  test "page, panel and section headings take the heading ramp" do
    for {heading, level} <- [
          {".page-header h1", "h1"},
          {".panel h2", "h2"},
          {".workspace-section h2", "h2"},
          {".login-card h1", "h2"},
          {".panel h3", "h3"},
          {".workspace-section h3", "h3"}
        ],
        part <- ~w(size weight) do
      set =
        for {selector, property, value} <- Stylesheet.declarations(),
            property in ["font", "font-#{part}"],
            heading in String.split(selector, ", "),
            do: value

      assert set == ["var(--text-#{level}-#{part})"],
             "#{heading} takes font-#{part} #{inspect(set)}"
    end
  end

  # Sizes and weights a heading's rule writes out, as counted on 2026-12-25: the
  # top bar's title, the heads of dialogs, sheets and cards. Only ever lowered.
  @off_ramp 22

  # As above: DESIGN.md knows no fourth step and no heading of its own, so a rule
  # nobody listed, a more specific one of a panel too, is one too many.
  test "no heading off the heading ramp is added" do
    off =
      for {selector, property, value} <- Stylesheet.declarations(),
          property in ["font", "font-size", "font-weight"],
          selector =~ ~r/\bh[1-6](,|$)/,
          value not in for(
            level <- 1..3,
            part <- ~w(size weight),
            do: "var(--text-h#{level}-#{part})"
          ),
          do: "#{selector} { #{property}: #{value} }"

    assert length(off) <= @off_ramp, """
    #{length(off)} sizes and weights of a heading off the ramp, #{@off_ramp} allowed. Use
    var(--text-h1-size) to var(--text-h3-weight); the new one is among:
    #{Enum.join(off, "\n")}
    """

    assert length(off) == @off_ramp, "the drift shrank: lower @off_ramp to #{length(off)}"
  end

  # The properties a rule sets, its tokens aside.
  defp properties(body) do
    for [_, property] <- Regex.scan(~r/(?:^|;)\s*([a-z][a-z-]*)\s*:/, body), do: property
  end

  defp names(theme), do: theme |> Stylesheet.tokens() |> Map.keys() |> Enum.sort()
end
