defmodule Portfolixir.Invariants.CssFocusRingTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.Stylesheet

  # Rules that take an element's outline away, each with what shows the focus
  # in its place. `test/browser/touch_and_focus_test.exs` measures that a
  # control of the pages it opens looks different with the focus on it; this
  # gate reads every rule, so a dialog, a menu or a page no walk opens is held
  # as well. That walk also lists the two controls whose own state covers the
  # ground: the menu's entry of the page shown and the language chosen.
  @ground "the control's ground or colour changes with the focus, as under the mouse"
  @without_outline %{
    ".nav-link:hover, .nav-link:focus-visible" => @ground,
    (".theme-menu-trigger:hover, .theme-menu-trigger:focus-visible, " <>
       ".theme-menu[open] .theme-menu-trigger, .accent-menu-trigger:hover, " <>
       ".accent-menu-trigger:focus-visible, .accent-menu[open] .accent-menu-trigger") => @ground,
    (".theme-choice:hover, .theme-choice:focus-visible, .accent-choice:hover, " <>
       ".accent-choice:focus-visible") => @ground,
    ".privacy-toggle:hover, .privacy-toggle:focus-visible" => @ground,
    ".locale-link:hover, .locale-link:focus-visible" => @ground,
    ".measured__link:focus-visible" => "its row, which takes the press, draws the ring",
    ".search-field input" => "the field's frame draws the ring around its glyph and its input",
    ".fall__name > button:focus-visible" =>
      "the ring is drawn around the whole entry the button chooses, by its ::after",
    ".securities-detail-splitter" => "the grip in its middle takes the accent"
  }

  # User story (WCAG 2.4.7; DESIGN.md, "Focus indicator"):
  # As the operator moving by keyboard,
  # I want no rule to take a control's ring away for one place,
  # so that I never lose sight of where I am.
  #
  # Acceptance criteria:
  # - A rule that sets no outline, one without a width or a clear one, or that
  #   resets every property, is listed with what shows the focus instead.
  test "no rule takes an outline away unless it shows the focus otherwise" do
    assert_registry(
      without_outline(Stylesheet.css()),
      @without_outline,
      "rules without an outline"
    )
  end

  test "each way to take the outline away is found, and a ring is none" do
    for {declaration, found?} <- [
          {"outline: none", true},
          {"outline: 0", true},
          {"outline: 0 solid var(--color-accent)", true},
          {"outline: 2px solid transparent", true},
          {"outline-style: none", true},
          {"outline-width: 0px", true},
          {"outline-color: transparent", true},
          {"all: unset", true},
          {"OUTLINE: NONE !important", true},
          {"outline: 2px solid var(--color-accent)", false},
          {"outline: 3px solid color-mix(in srgb, var(--color-accent) 18%, transparent)", false},
          {"outline-offset: 0", false},
          {"border: 0", false}
        ] do
      css =
        "@media (pointer: coarse) {\n  .panel .link-button:focus-visible { #{declaration}; }\n}"

      expected = if found?, do: [".panel .link-button:focus-visible"], else: []
      assert without_outline(css) == expected, declaration
    end
  end

  defp without_outline(css) do
    for {selector, property, value} <- Stylesheet.declarations(css),
        property = String.downcase(property),
        # A clear part inside a mixed colour takes nothing away.
        words = value |> String.replace(~r/\((?:[^()]++|(?R))*\)/, "") |> String.downcase(),
        property == "all" or
          (property =~ ~r/\Aoutline(-style|-width|-color)?\z/ and
             words =~ ~r/(?<![\w.-])(none|hidden|transparent|0(px)?)(?![\w.%-])/),
        do: selector
  end
end
