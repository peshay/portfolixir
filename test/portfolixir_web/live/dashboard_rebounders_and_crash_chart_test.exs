defmodule PortfolixirWeb.DashboardReboundersAndCrashChartTest do
  # The widgets „Erholer nach Crashes“ and „Crash-Chart“ on a page: the
  # rebounders' columns are the rankings route's and their switch rereads
  # them, the chart follows the page's period or its pin, and both say so when
  # no crash benchmark is chosen. What each draws from its read is
  # test/portfolixir_web/dashboard/widgets/rebounders_test.exs and
  # crash_chart_test.exs, the arrangement of the rebounders' columns
  # test/browser/dashboard_lists.js. „Crashes im Vergleich“ stands on the
  # template and stores no dashboard: dashboard_crashes_widget_test.exs.
  #
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest
  import Portfolixir.CrashFixtures, only: [manual_window!: 3]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, day: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, open: 2, settle: 1, signed_percent: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Settings

  @tiles ["#dashboard-rebounders", "#dashboard-rebounders-2"]

  # The page is read in German, so the figures are written so.
  defp percent(value),
    do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn -> signed_percent(value) end)

  # A crash benchmark that only rises, so no window but those stored by hand,
  # and nine held funds, so a column of seven leaves two out: fund `i` closes
  # every five days at 100 + i, but on day -410 at 70 + i and on day -190 at
  # 60 + 2i, so each window ranks them apart. From day -300 to -280 no fund
  # has a close.
  defp world! do
    days = Enum.reject(-430..-1//5, &(&1 in -300..-280//1))
    world = base_world()
    index = create_security!(name: "Synthetic Rising Index", ticker: "SRI")
    put_quotes!(index, for(d <- days, do: {day(d), "#{600 + d}"}))
    deposit!(world, "100000", day(-430))

    for i <- 0..8 do
      fund = create_security!(name: "Synthetic Rebound Fund #{i + 1}", ticker: "SRF#{i}")
      lows = %{-410 => 70 + i, -190 => 60 + 2 * i}
      put_quotes!(fund, for(d <- days, do: {day(d), "#{Map.get(lows, d, 100 + i)}"}))
      buy!(world, fund, quantity: "10", price: "100", date: day(-425))
    end

    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)
  end

  defp ranking(key, universe) do
    api_data(
      "/api/v1/crashes/#{URI.encode_www_form(key)}/rankings" <>
        "?list=rebounders&universe=#{universe}&limit=7"
    )
  end

  # User story (Sprint 39 R2; ADR-0062's amendment of 2026-12-08, points 2
  # and 5; board 03 „Nur Fenster mit Antwort bekommen eine Spalte“):
  # As the operator who placed „Erholer nach Crashes“ at L and XL,
  # I want a column for each window that a security of the scope answers, with
  # its first seven rebounders,
  # so that every rise is the ranking's and no empty column stands for a list
  # it does not have.
  #
  # Acceptance criteria:
  # - Of three windows one has no answer: both sizes draw the other two,
  #   newest first, each row GET
  #   /api/v1/crashes/:key/rankings?list=rebounders&universe=held&limit=7's at
  #   its place. The widget catalogue names the same limit.
  # - A column says its span as the ranking's basis does.
  # - „Katalog“ in one tile chooses one body in every tile, read over
  #   universe=catalogue.
  test "each column is a window's ranking, over the depot and over the catalogue", %{conn: conn} do
    world!()

    [older, unanswered, newer] =
      for {name, start, trough} <- [{"C", -420, -400}, {"B", -300, -280}, {"A", -200, -180}],
          do: manual_window!("Synthetic #{name}", start, trough)

    outsider = create_security!(name: "Synthetic Outsider", ticker: "SOU")
    put_quotes!(outsider, [{day(-200), "100"}, {day(-190), "20"}, {day(-95), "100"}])

    assert ranking(unanswered, "held")["entries"] == []

    dashboard = dashboard!("Erholer", stacked([{"rebounders", "L"}, {"rebounders", "XL"}]))
    view = conn |> german() |> open("/dashboards/#{dashboard.id}")

    for {universe, first} <- [
          {"held", "Synthetic Rebound Fund 1"},
          {"catalogue", "Synthetic Outsider"}
        ] do
      view |> element("#{hd(@tiles)} [data-universe='#{universe}']") |> render_click()
      drawn = view |> settle() |> document()

      expected =
        for key <- [newer, older] do
          entries = ranking(key, universe)["entries"]
          assert length(entries) == 7

          {key,
           for(
             %{"security" => security} = entry <- entries,
             do: {"#{security["id"]}", security["name"], percent(entry["return"])}
           )}
        end

      for tile <- @tiles do
        columns =
          for column <- Floki.find(drawn, tile <> " [data-role='rebounders-list']") do
            {column |> Floki.attribute("data-key") |> hd(),
             for row <- Floki.find(column, "[data-role='rebounder']") do
               {row |> Floki.attribute("data-security-id") |> hd(), text(row, "bdi"),
                text(row, "[data-role='rebounder-return']")}
             end}
          end

        assert {universe, tile, columns} == {universe, tile, expected}
        assert [{_newer, [{_id, ^first, _rise} | _]} | _] = columns
      end
    end

    spans = texts(view, "#{hd(@tiles)} [data-role='rebounders-span']")
    assert spans == List.duplicate("bis 3 Monate nach dem Tief des Fensters", 2)

    assert ranking(newer, "held")["computation_basis"]["recovery_span"] =~
             "trough plus 3 calendar months"

    catalogued = Enum.find(api_data("/api/v1/widgets")["widgets"], &(&1["key"] == "rebounders"))
    assert catalogued["source"]["note"] =~ "limit=7"
  end

  # User story (board ux-design-2026-11-25-sprint32/11 ①, ②, ⑤):
  # As the operator who placed the rebounders and the crash chart, once
  # pinned to 1M, before choosing a crash benchmark,
  # I want each drawn in its frame with its switch or its period and told why
  # it is empty,
  # so that I know where they read from, and nothing reads as a fall that is
  # not there.
  #
  # Acceptance criteria:
  # - Both say „Kein Crash-Benchmark gewählt“ and draw no list and no chart.
  # - The rebounders keep „Im Depot · Katalog“, „Im Depot“ pressed until the
  #   other is chosen.
  # - The crash chart follows the dashboard's period, its pinned copy its own;
  #   „Ab 5 %“ is pressed until „Ab 10 %“ is chosen, on both.
  test "with no crash benchmark the crash widgets say so in their frames", %{conn: conn} do
    deposit!(base_world(), "100", day(0))

    dashboard =
      dashboard!("Rücksetzer", [
        item("crash_chart", "XL", 1, 1, %{}),
        item("crash_chart", "L", 1, 5, %{"period" => "1m"}),
        item("rebounders", "XL", 1, 9, %{})
      ])

    view = conn |> german() |> open("/dashboards/#{dashboard.id}")

    for {tile, title, role} <- [
          {"#dashboard-crash-chart", "Dips und Crashes", "crash-chart"},
          {"#dashboard-crash-chart-2", "Dips und Crashes", "crash-chart"},
          {"#dashboard-rebounders", "Erholer nach Crashes", "rebounders"}
        ] do
      assert {tile, text(view, tile <> " h2")} == {tile, title}

      assert {tile, text(view, tile <> " [data-role='#{role}-empty']")} ==
               {tile,
                "Kein Crash-Benchmark gewählt: die Fenster werden an seinen Schlusskursen erkannt."}
    end

    refute has_element?(view, "[data-role='crash-chart']")
    refute has_element?(view, "[data-role='rebounders-list']")

    period = "[data-role='widget-period']"
    assert text(view, "#dashboard-crash-chart #{period}") == "folgt · 1J"
    assert text(view, "#dashboard-crash-chart-2 #{period}") == "eigener: 1M"

    depth = "[data-depth][aria-pressed='true']"
    assert text(view, "#dashboard-crash-chart #{depth}") == "Ab 5 %"
    view |> element("#dashboard-crash-chart [data-depth='crash']") |> render_click()
    assert text(view, "#dashboard-crash-chart #{depth}") == "Ab 10 %"
    assert text(view, "#dashboard-crash-chart-2 #{depth}") == "Ab 10 %"

    pressed = "#dashboard-rebounders [data-universe][aria-pressed='true']"
    assert text(view, pressed) == "Im Depot"
    view |> element("#dashboard-rebounders [data-universe='catalogue']") |> render_click()
    assert view |> settle() |> text(pressed) == "Katalog"
  end
end
