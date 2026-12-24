defmodule Portfolixir.Invariants.CssMotionGateTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Stylesheet

  # The indicators that must survive `reduce` as a still shape (DESIGN.md →
  # Motion, sanctioned exception): the opt-in form would take the shape away
  # with the motion, so they animate by default and stand still under `reduce`.
  @must_survive ~w(.spinner .import-spinner)

  @opted_in ~r/(?<!not )\(prefers-reduced-motion: no-preference\)/
  @reduced ["@media (prefers-reduced-motion: reduce)"]

  # User story (UX-DR5; issues 638 and 647):
  # As the operator who asked the system for less motion,
  # I want every animation behind `prefers-reduced-motion: no-preference`, and a
  # spinner held still under `reduce`,
  # so that a forgotten gate degrades to no motion, and no ring keeps turning.
  test "an animation waits for no-preference, a spinner stands still under reduce" do
    turning = turning(Stylesheet.css())

    assert turning == [], """
    Animations that run for an operator who asked for no motion:
    #{Enum.join(turning, "\n")}
    Move the declaration into `@media (prefers-reduced-motion: no-preference)`. Only an
    indicator that must survive as a still shape animates by default: it stands in
    @must_survive, and a later rule for the same selector in
    `@media (prefers-reduced-motion: reduce)` sets `animation: none`.
    """
  end

  test "the check names an animation that runs under reduce" do
    spinner = ".spinner { animation: turn 1s infinite; }"
    still = "@media (prefers-reduced-motion: reduce) { .spinner { animation: none; } }"

    for {what, css, named} <- [
          {"behind the gate",
           "@media (prefers-reduced-motion: no-preference) { .a { animation: turn 1s; } }", []},
          {"no gate, on one line", ".a, .b { animation: turn 1s; }", [".a", ".b"]},
          {"no gate, in longhands", ".a { animation-name: turn; animation-duration: 1s; }",
           [".a"]},
          {"behind another condition", "@media (max-width: 560px) { .a { animation: turn 1s; } }",
           [".a"]},
          {"behind the gate or another condition",
           "@media (prefers-reduced-motion: no-preference), print { .a { animation: turn 1s; } }",
           [".a"]},
          {"a spinner held still", spinner <> still, []},
          {"a spinner never held still", spinner, [".spinner"]},
          {"held still by a rule without `animation: none`",
           spinner <> String.replace(still, "animation: none", "opacity: 0.5"), [".spinner"]},
          {"held still before it starts", still <> spinner, [".spinner"]},
          {"held still on a phone alone",
           spinner <> String.replace(still, "reduce)", "reduce) and (max-width: 560px)"),
           [".spinner"]},
          {"a second spinner nobody holds still", spinner <> still <> ".x " <> spinner,
           [".x .spinner"]}
        ] do
      assert turning(css) == named, "#{what}: #{inspect(turning(css))}"
    end
  end

  # The selectors whose animation runs under `reduce`.
  defp turning(css) do
    animations =
      for {{around, selectors, body}, at} <- css |> Stylesheet.placed_rules() |> Enum.with_index(),
          {_selector, property, value} <- Stylesheet.declarations("x { #{body} }"),
          property =~ ~r/^(-webkit-)?animation(-name)?$/,
          selector <- String.split(selectors, ~r/\s*,\s*/),
          do: {at, around, selector, value}

    {still, moving} = Enum.split_with(animations, fn {_, _, _, value} -> value =~ ~r/^none\b/ end)

    for {at, around, selector, _value} <- moving,
        not Enum.any?(around, &opted_in?/1),
        selector not in @must_survive or
          not Enum.any?(still, fn {later, where, same, _} ->
            later > at and where == @reduced and same == selector
          end),
        do: selector
  end

  # Every query of the list asks for it: a comma reads "or".
  defp opted_in?("@media " <> queries),
    do: queries |> String.split(",") |> Enum.all?(&(&1 =~ @opted_in))

  defp opted_in?(_at_rule), do: false
end
