defmodule Portfolixir.Invariants.CssNumberColoursTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Stylesheet

  # The number colours, Sprint 23 C2 (the owner's report of 2026-11-02;
  # plan D-11; board ux-design-2026-11-02-sprint23/04-number-colours,
  # pick Q7 C; DESIGN.md → Colors and the stat card's `value-color`).

  # The four token blocks the theme is decided in, each with the brand it takes.
  @blocks [root: :light, system_dark: :dark, light: :light, dark: :dark]

  @brand %{
    light: %{"color-positive" => "#0f766e", "color-danger" => "#ce1b42"},
    dark: %{"color-positive" => "#2dd4bf", "color-danger" => "#fb7185"}
  }

  # User story (Sprint 23 C2; the owner's report of 2026-11-02):
  # As the operator who picked the teal accent,
  # I want a gain to be the one green the app has and a loss the one red,
  # so that a teal figure and an emerald gain no longer sit side by side as
  # two greens, and a loss is the same red as a problem note.
  #
  # Acceptance criteria:
  # - In all four token blocks `--color-positive` is an alias of the brand
  #   teal (`var(--color-accent-teal)`) and `--color-danger` of the brand
  #   coral (`var(--color-accent-coral)`), whatever accent `[data-accent]`
  #   sets: no literal of its own, so the app has one green and one red.
  # - They resolve to light #0f766e / #ce1b42 and dark #2dd4bf / #fb7185.
  # - No `[data-accent]` block re-keys either of them.
  test "a gain is the brand teal and a loss the brand coral in every theme block" do
    for {name, mode} <- @blocks do
      tokens = Stylesheet.tokens(name)

      assert tokens["color-positive"] == "var(--color-accent-teal)",
             "#{name}: --color-positive is #{inspect(tokens["color-positive"])}, not the brand teal"

      assert tokens["color-danger"] == "var(--color-accent-coral)",
             "#{name}: --color-danger is #{inspect(tokens["color-danger"])}, not the brand coral"

      for {token, hex} <- @brand[mode] do
        assert Stylesheet.token!(name, token) == hex,
               "#{name}: --#{token} resolves to another colour"
      end
    end

    for accent <- ~w(violet teal coral) do
      refute Stylesheet.block!(~s([data-accent="#{accent}"])) =~ ~r/--color-(positive|danger)\s*:/,
             ~s([data-accent="#{accent}"] re-keys a gain or loss colour)
    end
  end

  # User story (Sprint 23 C2; the owner's report of 2026-11-02; board 04
  # pick Q7 C):
  # As the operator reading Wealth's KPI cards under any accent,
  # I want an unsigned figure in the text colour and the accent kept for
  # controls,
  # so that a total never reads as a gain under the teal accent or as a loss
  # under coral, and a figure never looks like a link.
  #
  # Acceptance criteria:
  # - The stat card's value (`.stat strong`) takes `--color-text`, as the
  #   Overview's KPI strip and the summary line already do; signed figures
  #   keep `.stat .is-positive` / `.is-negative` (gain and loss colour).
  # - No rule that paints a figure — a selector naming `strong`, `dd`, a
  #   value or a numeric cell — sets `color: var(--color-accent)`; the
  #   accent's controls (links, tabs, chips, focus rings) keep it.
  test "an unsigned figure takes the text colour and the accent marks controls only" do
    stat_value = Stylesheet.block!(".stat strong")

    assert stat_value =~ ~r/\n  color: var\(--color-text\);/,
           ".stat strong does not take --color-text: #{stat_value}"

    assert Stylesheet.block!(".stat .is-positive") =~ ~r/\A\s*color: var\(--color-positive\);/
    assert Stylesheet.block!(".stat .is-negative") =~ ~r/\A\s*color: var\(--color-danger\);/

    figure = ~r/\bstrong\b|\bdd\b|value|\.num\b|figure|amount/

    offenders =
      for {selector, body} <- Stylesheet.rules(),
          selector =~ figure,
          body =~ ~r/(?:^|[\n;{])\s*color: var\(--color-accent\)/,
          do: selector

    assert offenders == [], "figures painted in the accent: #{inspect(offenders)}"
  end
end
