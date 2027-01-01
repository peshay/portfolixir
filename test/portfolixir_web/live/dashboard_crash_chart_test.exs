defmodule PortfolixirWeb.DashboardCrashChartTest do
  # „Dips und Crashes“ on a page: it follows the page's period or its pin, its
  # switch is the page's, and it says so when no crash benchmark is chosen.
  # What it draws from its read is
  # test/portfolixir_web/dashboard/widgets/crash_chart_test.exs, its lines
  # test/browser/dashboard_crash_chart.js.
  #
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]
  import Portfolixir.WorldFixtures, only: [base_world: 0, day: 1, deposit!: 3]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  # User story (board ux-design-2026-11-25-sprint32/11 ①, ②):
  # As the operator who placed the crash chart, once pinned to 1M, before
  # choosing a crash benchmark,
  # I want each drawn in its frame with its period and told why it is empty,
  # so that I know where it reads from, and nothing reads as a fall that is not
  # there.
  #
  # Acceptance criteria:
  # - Both say „Kein Crash-Benchmark gewählt“ and draw no chart.
  # - The one follows the dashboard's period, its pinned copy its own; „Ab 5 %“
  #   is pressed until „Ab 10 %“ is chosen, on both.
  test "with no crash benchmark the crash chart says so in its frame", %{conn: conn} do
    deposit!(base_world(), "100", day(0))

    dashboard =
      dashboard!("Rücksetzer", [
        item("crash_chart", "XL", 1, 1, %{}),
        item("crash_chart", "L", 1, 5, %{"period" => "1m"})
      ])

    view = conn |> german() |> open("/dashboards/#{dashboard.id}")

    for tile <- ["#dashboard-crash-chart", "#dashboard-crash-chart-2"] do
      assert {tile, text(view, tile <> " h2")} == {tile, "Dips und Crashes"}

      assert {tile, text(view, tile <> " [data-role='crash-chart-empty']")} ==
               {tile,
                "Kein Crash-Benchmark gewählt: die Fenster werden an seinen Schlusskursen erkannt."}
    end

    refute has_element?(view, "[data-role='crash-chart']")

    period = "[data-role='widget-period']"
    assert text(view, "#dashboard-crash-chart #{period}") == "folgt · 1J"
    assert text(view, "#dashboard-crash-chart-2 #{period}") == "eigener: 1M"

    depth = "[data-depth][aria-pressed='true']"
    assert text(view, "#dashboard-crash-chart #{depth}") == "Ab 5\u00A0%"
    view |> element("#dashboard-crash-chart [data-depth='crash']") |> render_click()
    assert text(view, "#dashboard-crash-chart #{depth}") == "Ab 10\u00A0%"
    assert text(view, "#dashboard-crash-chart-2 #{depth}") == "Ab 10\u00A0%"
  end
end
