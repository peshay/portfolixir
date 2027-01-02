defmodule PortfolixirWeb.DashboardCrashChartTest do
  # „Dips und Crashes“ on a page: it follows the page's period or its pin, its
  # switch is the page's, the fall chosen is the tile's, and it says so when no
  # crash benchmark is chosen.
  # What it draws from its read is
  # test/portfolixir_web/dashboard/widgets/crash_chart_test.exs, its lines
  # test/browser/dashboard_crash_chart.js.
  #
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest
  import Portfolixir.CrashFixtures, only: [falls_world!: 0]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]
  import Portfolixir.WorldFixtures, only: [base_world: 0, day: 1, deposit!: 3]
  import PortfolixirWeb.DashboardEditHelpers, only: [press: 2, stored: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, settle: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias PortfolixirWeb.Dashboard.PreviewLive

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

  # User story (Sprint 46 C2; ADR-0062's third amendment of 2027-01-01, point 6;
  # board ux-design-2027-01-01-sprint46/01 ⑥):
  # As the operator reading the falls on my dashboard,
  # I want to press one and see it on the chart above,
  # so that I place it in the years around it.
  #
  # Acceptance criteria:
  # - The newest fall is chosen first; a press chooses another in that tile
  #   alone, and its name stands over the plot.
  # - The choice outlives a switch that keeps the fall; where the switch leaves
  #   it out, the newest left is chosen.
  # - A key no fall has, and an item that is no such tile, change nothing.
  test "a press on a fall marks it on its tile's chart", %{conn: conn} do
    %{keys: keys} = falls_world!()

    dashboard =
      dashboard!("Rückgänge", [
        item("crash_chart", "row", 1, 1, %{"period" => "max"}),
        item("crash_chart", "row", 1, 2, %{"period" => "max"})
      ])

    view = conn |> german() |> open("/dashboards/#{dashboard.id}")
    chosen = &attribute(view, "##{&1} [data-role='plot-span'].is-chosen", "data-key")
    [first, second] = ~w(dashboard-crash-chart dashboard-crash-chart-2)

    assert {chosen.(first), chosen.(second)} == {keys.last, keys.last}

    press = fn key ->
      view |> element("##{first} [data-role='fall'][data-key='#{key}'] button") |> render_click()
    end

    press.(keys.sixth)
    assert {chosen.(first), chosen.(second)} == {keys.sixth, keys.last}
    assert text(view, "##{first} [data-role='plot-span-label']") =~ "Autumn"

    depth = fn depth ->
      view
      |> element("##{first} [data-role='crash-depth'] [data-depth='#{depth}']")
      |> render_click()
    end

    depth.("crash")
    assert {chosen.(first), chosen.(second)} == {keys.sixth, keys.sixth}
    depth.("dip")
    press.(keys.fifth)
    depth.("crash")
    assert chosen.(first) == keys.sixth

    for params <- [
          %{"item" => "crash_chart", "fall" => "d:0:2020-01-01"},
          %{"item" => "crash_chart-9", "fall" => keys.fourth},
          %{"item" => "crash_chart", "fall" => %{"key" => keys.fourth}},
          %{}
        ] do
      render_click(view, "crash_fall", params)
      assert {params, chosen.(first)} == {params, keys.sixth}
    end
  end

  # User story (Sprint 46, the design critic's finding on the dialog; board
  # ux-design-2027-01-01-sprint46/01 ⑥, whose mark says „Max“):
  # As the operator choosing „Dips und Crashes“ for the list of falls it
  # promises,
  # I want to see every stored fall before I add it and to get the same,
  # so that a dashboard of one year does not show me a list of one.
  #
  # Acceptance criteria:
  # - On a dashboard of 1J the preview at „Zeile“ and at XL begins with the
  #   period pinned to Max: it counts every fall, its mark says „own: Max“,
  #   and the dialog says so beside the size. At L it follows the dashboard.
  # - „Hinzufügen“ places it with that pin, as the preview drew it, „Fertig“
  #   stores it; „Rückgängig“ takes it back.
  # - A widget already on the dashboard keeps what it has.
  test "chosen in the dialog it begins with every fall, and is added so", %{conn: conn} do
    %{keys: keys} = falls_world!()
    dashboard = dashboard!("Rückgänge", [item("crash_chart", "XL", 1, 1, %{})])
    view = open(conn, "/dashboards/#{dashboard.id}")
    press(view, "edit-start")
    press(view, "add-open")
    view |> element("#widget-add-kind-crash_chart") |> render_click()

    look = fn size ->
      view |> element("[data-role='add-size'][data-size='#{size}']") |> render_click()
      preview = find_live_child(view, PreviewLive.dom_id("crash_chart", size))
      settle(preview)

      {text(preview, "[data-role='widget-period']"),
       preview |> texts("[data-role='plot-span']") |> length(),
       texts(view, "#widget-add [data-role='add-period']")}
    end

    every = map_size(keys)
    assert look.("L") == {"follows · 1Y", 2, []}
    assert look.("XL") == {"own: Max", every, ["own period: Max"]}
    assert look.("row") == {"own: Max", every, ["own period: Max"]}

    row = find_live_child(view, PreviewLive.dom_id("crash_chart", "row"))

    listed =
      row |> document() |> Floki.find("[data-role='fall']") |> Floki.attribute("data-key")

    assert listed ==
             for(name <- ~w(last sixth fifth fourth third second first)a, do: keys[name])

    press(view, "add-widget")
    added = "#dashboard-grid [data-widget-kind='crash_chart'][data-size='row']"
    assert text(view, "#{added} [data-role='widget-period']") == "own: Max"
    press(view, "add-undo")
    refute has_element?(view, added)

    press(view, "add-widget")
    press(view, "add-close")
    press(view, "edit-done")

    assert for(item <- stored(dashboard).layout, do: {item["size"], item["settings"]}) ==
             [{"XL", %{}}, {"row", %{"period" => "max"}}]
  end
end
