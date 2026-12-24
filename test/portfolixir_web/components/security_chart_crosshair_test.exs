defmodule PortfolixirWeb.Components.SecurityChartCrosshairTest do
  # What the crosshair hook does with the chart's payload, read from its
  # source; what the payload holds is security_chart_test.exs.
  use ExUnit.Case, async: true

  @layout File.read!("lib/portfolixir_web/layout_view.ex")

  defp hook_function(name) do
    [_, hook] = Regex.run(~r/Hooks\.ChartCrosshair = \{(.*?)\n            \};/s, @layout)

    [_, body] =
      Regex.run(~r/\n              #{name}: function \((.*?)\n              \},?\n/s, hook)

    body
  end

  # User story (#1163, Sprint 21 γ2; board 02, ⑥): As the operator hovering
  # the chart, I want the hook to print the display strings the server sent,
  # so that the tooltip reads the page's language without the hook knowing
  # any locale.
  #
  # Acceptance criteria:
  # - `renderTooltip` prints the display date (`point[4]`) and the trade's
  #   `label`; the English "type quantity @ price" line is gone.
  # - The hook appends nothing to the display value: the server's string
  #   carries the currency where one belongs, so a label that already names
  #   it ("… 83.281,47 EUR") never reads "EUR EUR" (the review of γ2, S2).
  # - Every value still goes in through `textContent` (#770); that no script of
  #   the client parses one as HTML is client_parses_no_html_test.exs's rule.
  test "the crosshair hook prints the server's display strings through textContent" do
    move = hook_function("handleMove")
    assert move =~ "point[4]"

    tooltip = hook_function("renderTooltip")
    assert tooltip =~ "tx.label"
    refute tooltip =~ ~s(" @ ")
    refute tooltip =~ "currency"
    refute tooltip =~ "mode"
    assert tooltip =~ "String(close)"
    assert tooltip =~ "textContent"
  end
end
