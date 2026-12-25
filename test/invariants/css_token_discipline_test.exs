defmodule Portfolixir.Invariants.CssTokenDisciplineTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Stylesheet

  # The colours written out in a rule, as counted on 2026-12-25: grounds behind
  # a dialog, shadows, the booking kinds' badges and fallbacks of tokens that
  # are always set. Only ever lowered.
  @written_out 32

  # The blocks where the tokens live.
  @token_blocks ~r/^(:root|\[data-(theme|accent)=\S+\])$/

  # User story (issue 449):
  # As a maintainer fighting CSS drift,
  # I want a colour written out in a rule counted, in whatever notation,
  # so that a new rule takes a `--color-*` token, which follows the theme and
  # the accent, and the old ones only become fewer.
  test "no colour is written out in a rule instead of a token" do
    found = written_out(Stylesheet.css())
    places = Enum.map(found, &elem(&1, 0))

    # The last one in hex went on 2026-06-23.
    assert for({place, "#" <> _hex} <- found, do: place) == []

    assert length(found) <= @written_out, """
    #{length(found)} colours written out in a rule, #{@written_out} allowed. Use a token,
    `var(--color-...)`; the new one is among:
    #{Enum.join(places, "\n")}
    """

    assert length(found) == @written_out,
           "there are fewer: lower @written_out to #{length(found)}"
  end

  test "the count reads every notation, and only a colour of a rule" do
    for {css, count} <- [
          {".a { color: #059669; }", 1},
          {".a { color: rgb(4 120 87); }", 1},
          {".a { border-left: 2px solid RGBA(4, 120, 87, 0.35); }", 1},
          {".a { fill: hsl(160 84% 39%); }", 1},
          {".a { stop-color: oklch(0.6 0.1 160); }", 1},
          {".a { background: linear-gradient(white, teal); }", 2},
          {".a { color: var(--color-positive, #059669); }", 1},
          {".a { background: color-mix(in srgb, var(--color-accent) 88%, black); }", 1},
          {".a { --tone: #059669; color: var(--tone); }", 1},
          {"@media print { .a { color: black; } }", 1},
          {":root { color: #0f172a; }", 1},
          {":root { --color-text: #0f172a; }", 0},
          {~s([data-theme="dark"] { --color-text: rgb(255 255 255 / 0.9\); }), 0},
          {".a { color: var(--color-text); outline-color: currentColor; }", 0},
          {".a { background: color-mix(in srgb, var(--color-accent) 12%, transparent); }", 0},
          {".a { forced-color-adjust: none; border-color: CanvasText; }", 0},
          {~s(.a::before { content: "red"; white-space: nowrap; }), 0},
          {".a { mask-image: linear-gradient(to right, black 40px, transparent); }", 0}
        ] do
      assert length(written_out(css)) == count, css
    end
  end

  # Each as the declaration it stands in and the colour. A mask reads how
  # opaque a colour is, never the colour.
  defp written_out(css) do
    for {selector, property, value} <- Stylesheet.declarations(css),
        not (property =~ ~r/^--/ and selector =~ @token_blocks),
        not (property =~ ~r/^(-webkit-)?mask/),
        colour <- Stylesheet.literal_colours(value),
        do: {"#{selector} { #{property}: #{value} }", colour}
  end
end
