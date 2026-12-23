defmodule PortfolixirWeb.Dashboard.Widgets.PerformanceTest do
  # Where „Wertentwicklung“ and „Gesamtwert“ open Wealth. The widget's figures
  # are test/portfolixir_web/live/dashboard_course_tiles_test.exs, the spans of
  # the periods test/portfolixir/dashboards/widgets_test.exs.
  use ExUnit.Case, async: true

  alias Portfolixir.Clock
  alias PortfolixirWeb.Dashboard.Widgets.Performance

  # User story (ADR-0061 §3; ADR-0062 §5; Sprint 31's closing act, C2 and MO1):
  # As the operator following the total or the return to Wealth,
  # I want Wealth on the tile's own period, an XL's at the level it draws,
  # so that the page I land on says the figure I came from.
  #
  # Acceptance criteria:
  # - A period Wealth knows by name is named, 1J, its default, is not.
  # - A short period is its span: the days after the date it goes back to, up
  #   to today, one day being today alone.
  test "Wealth opens on the tile's period, an XL's by category" do
    today = Clock.today()
    quarter = today |> Date.shift(month: -3) |> Date.add(1)

    for {period, size, href} <- [
          {"1y", "S", "/portfolio"},
          {"1y", "XL", "/portfolio?level=category"},
          {"ytd", "L", "/portfolio?period=ytd"},
          {"ytd", "XL", "/portfolio?level=category&period=ytd"},
          {"3m", "L", "/portfolio?from=#{quarter}&to=#{today}"},
          {"1d", "S", "/portfolio?from=#{today}&to=#{today}"}
        ] do
      assert {period, size, Performance.wealth_href(period, size)} == {period, size, href}
    end
  end
end
