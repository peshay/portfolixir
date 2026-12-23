defmodule Portfolixir.Invariants.CssSpacingScaleTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Stylesheet

  # The scale and the heading ramp are held in css_theme_token_parity_test.exs.

  # User story (UX-DR14):
  # As the operator choosing the language in the top bar,
  # I want the pill's text at 11 px or more,
  # so that it stays readable.
  test "the locale-switcher pill text is at least 11px" do
    [_, size] = Regex.run(~r/font-size:\s*(\d+)px/, Stylesheet.block!(".locale-link"))
    assert String.to_integer(size) >= 11
  end
end
