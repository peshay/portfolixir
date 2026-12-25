defmodule PortfolixirWeb.PerformanceTableSummaryTest do
  # The table under the performance chart, „Data as table“, where the operator
  # reads it: Wealth, and the section on a dashboard. How the series is cut
  # into rows stands in
  # test/portfolixir/portfolios/performance_table_slices_test.exs.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog

  @wealth "#portfolio-performance [data-role='perf-summary-table']"
  @dashboard "#dashboard-performance-section [data-role='perf-summary-table']"

  # Every row of the one table `selector` names, as the texts of its cells.
  defp rows(page, selector),
    do: for(row <- rows_of(page, selector), do: texts(row, "td"))

  defp rows_of(page, selector) do
    assert [table] = page |> document() |> Floki.find(selector)
    Floki.find(table, "tbody tr")
  end

  # Ten thousand paid in on the period's first day, shares bought from it, and
  # five thousand more in February.
  defp paid_in_world! do
    world = base_world()
    security = create_security!(name: "Nordic Timber Holdings AB")

    deposit!(world, "10000", ~D[2026-01-02])
    buy!(world, security, quantity: "5", price: "100", date: ~D[2026-01-05])
    deposit!(world, "5000", ~D[2026-02-02])

    put_quotes!(security, [
      {~D[2026-01-05], "100"},
      {~D[2026-02-13], "110"},
      {~D[2026-03-10], "120"}
    ])
  end

  # User story (#564; Sprint 35 F2, #1516, R-010):
  # As the operator opening the performance chart's table beside the cards,
  # I want one row per month with its start and end value, its return and its
  # net flows, the first one starting at the "Opening value" card's figure,
  # so that each row reads as a bridge from start to end, no day is dumped and
  # a deposit on the first day is not counted twice.
  test "Wealth's table has a row per month, from the opening value card's figure", %{conn: conn} do
    paid_in_world!()

    # The period; the card's opening value; every row of the table.
    february = ["2026-02", "10,000.00", "15,050.00", "+0.3%", "5,000.00"]
    march = ["2026-03", "15,050.00", "15,100.00", "+0.3%", "0.00"]

    for {period, opening, rows} <- [
          # It opens on the first deposit: 0, not the 10,000 of the day's close.
          {"from=2026-01-02&to=2026-03-10", "0.00 EUR",
           [["2026-01", "0.00", "10,000.00", "0.0%", "10,000.00"], february, march]},
          # It opens on the second one: 10,000, not 15,000.
          {"from=2026-02-02&to=2026-03-10", "10,000.00 EUR", [february, march]}
        ] do
      page = open(conn, "/portfolio?" <> period)

      assert {period, text(page, "#kpi-invested strong"), rows(page, @wealth)} ==
               {period, opening, rows}

      # The one disclosure of the app (UX-DR10): its name and its purpose.
      disclosure = "details.perf-table-disclosure"
      assert text(page, disclosure <> " > summary.disclosure-summary") == "Data as table"

      assert text(page, disclosure <> " [data-role='perf-table-purpose']") ==
               "Start/end value, return and flows per period — the chart, summarised."

      assert texts(page, @wealth <> " thead th") ==
               ["Month", "Start value (EUR)", "End value (EUR)", "TTWROR", "Net flows (EUR)"]
    end
  end

  # User story (Sprint 35 F2, #1516):
  # As the operator reading the performance section on a dashboard,
  # I want its table to start at the period's opening value too,
  # so that it says what Wealth's says.
  test "a dashboard's table starts at the period's opening value too", %{conn: conn} do
    paid_in_world!()
    dashboard!("Course", [item("performance", "row", 1, 1)])

    page = open(conn, "/?period=year:2026")

    assert ["2026-01", "0.00", "10,000.00", "0.0%", "10,000.00"] = hd(rows(page, @dashboard))
  end

  # A benchmark first quoted on 28 November, when the portfolio stands at +5 %;
  # both make +10 % after it.
  defp late_benchmark! do
    world = base_world()
    held = create_security!(name: "Fjord Fonds", ticker: "FJRD")
    benchmark = create_security!(name: "Nordlicht Welt ETF", ticker: "NLWE")

    {:ok, benchmark} =
      Catalog.update_security(Actor.owner_ui(), benchmark, %{is_benchmark: true})

    put_quotes!(held, [
      {~D[2025-10-01], "100"},
      {~D[2025-11-28], "105"},
      {~D[2025-12-31], "115.5"}
    ])

    put_quotes!(benchmark, [{~D[2025-11-28], "50"}, {~D[2025-12-31], "55"}])
    deposit!(world, "1000", ~D[2025-10-01])
    buy!(world, held, quantity: "10", price: "100", date: ~D[2025-10-01])
    benchmark
  end

  # The last three rows' month, return and benchmark cell.
  defp beside_benchmark(page, selector) do
    for [month, _start, _end, return, _flows, benchmark] <- Enum.take(rows(page, selector), -3),
        do: {month, return, benchmark}
  end

  # User story (Sprint 40 V1, #1527; ADR-0046's amendment of 2026-12-12, point
  # 3; the Sprint 41 closing act, design case 7):
  # As the operator reading the table beside a benchmark that starts late,
  # I want no figure before its first close, the row that holds that close to
  # name the day it counts from, and each row to print the row's own return,
  # so that the row does not set a month beside a quarter, nor a phone draw a
  # pair that says nothing.
  test "a late benchmark: a dash before its first close, then the row's own return", %{
    conn: conn
  } do
    benchmark = late_benchmark!()
    dashboard!("Course", [item("performance", "row", 1, 1)])
    choice = "benchmark[]=security:#{benchmark.id}"

    wealth = open(conn, "/portfolio?year=2025&" <> choice)
    dashboard = open(conn, "/?period=year:2025&" <> choice)

    for {page, selector} <- [{wealth, @wealth}, {dashboard, @dashboard}] do
      # December is 55 over 50, not the +15.5% the chart draws from October.
      assert {selector, beside_benchmark(page, selector)} ==
               {selector,
                [
                  {"2025-10", "0.0%", "—"},
                  {"2025-11", "+5.0%", "0.0% from 2025-11-28"},
                  {"2025-12", "+10.0%", "+10.0%"}
                ]}

      # The row form of a phone does not draw a pair marked empty: the dash's,
      # and no other.
      unmarked = for row <- rows_of(page, selector), do: texts(row, "td:not([data-none])")
      marked = for row <- rows_of(page, selector), do: texts(row, "td[data-none]")
      assert Enum.take(marked, -3) == [["—"], [], []]
      refute unmarked |> List.flatten() |> Enum.any?(&(&1 in ["", "—"]))
    end

    page = open(german(conn), "/portfolio?year=2025&" <> choice)

    assert {"11.2025", "+5,0%", "0,0% ab 28.11.2025"} =
             Enum.at(beside_benchmark(page, @wealth), 1)
  end
end
