defmodule PortfolixirWeb.PerformanceTableSummaryTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.WorldFixtures

  # User story (#564):
  # As a local portfolio maintainer opening the chart's data table,
  # I want insight-level summary rows — per year, or per month for short
  # periods — with start/end value, the slice's TTWROR and net flows,
  # so that the table is an information display instead of a downsampled
  # daily dump of hundreds of rows nobody reads.
  #
  # Acceptance criteria:
  # - The disclosure keeps the accessible table (UX-DR10) under the "Data as
  #   table" wording of record, with a stated purpose line.
  # - Rows are one per month for short periods (per year beyond a year),
  #   carrying start value, end value, slice TTWROR and net external flows.
  # - No daily dump: the table has no per-day rows.
  test "the chart data table shows per-slice summaries, not a daily dump", %{conn: conn} do
    Portfolixir.Classifications.ensure_builtins()
    world = WorldFixtures.base_world(name: "Perf", currency: "EUR")
    sec = WorldFixtures.create_security!(name: "EUR Stock", ticker: "EURS", currency: "EUR")

    WorldFixtures.deposit!(world, "10000", ~D[2026-01-02], [])
    WorldFixtures.buy!(world, sec, quantity: "5", price: "100", date: ~D[2026-01-05])
    WorldFixtures.put_quote!(sec, ~D[2026-02-14], "110")
    WorldFixtures.put_quote!(sec, ~D[2026-03-10], "120")

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    disclosure = view |> element(".perf-table-disclosure") |> render()

    # The one uniform disclosure (UX-DR10): quiet summary, wording of record,
    # stated purpose.
    assert disclosure =~ "Data as table"
    assert disclosure =~ "disclosure-summary"
    assert disclosure =~ ~s(data-role="perf-table-purpose")

    table = view |> element(~s([data-role="perf-summary-table"])) |> render()

    # Monthly slices for a sub-year period, with the summary columns.
    assert table =~ "2026-01"
    assert table =~ "Start value"
    assert table =~ "End value"
    assert table =~ "TTWROR"
    assert table =~ "Net flows"

    # The deposit is January's net external flow, and January's start value
    # is the window's opening value (S35 F2), not the first day's close.
    assert [["2026-01", "0.00", _end, _ttwror, "10,000.00"] | _rest] = summary_rows(table)

    # No per-day rows: a daily dump would carry full ISO dates in the body.
    refute table =~ "2026-01-05"
  end

  # The body rows of the summary table, each as its trimmed cell texts.
  defp summary_rows(table) do
    table
    |> Floki.parse_fragment!()
    |> Floki.find("tbody tr")
    |> Enum.map(fn row ->
      row |> Floki.find("td") |> Enum.map(&(&1 |> Floki.text() |> String.trim()))
    end)
  end

  # The "Opening value" card's figure, as the Decimal it prints: the whole
  # text must be one amount and its currency, so "10,000.00 EUR" can never
  # pass for "0.00".
  defp opening_value(view) do
    text =
      view
      |> element("#kpi-invested strong")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()
      |> String.trim()

    assert [_, figure] = Regex.run(~r/\A(-?[\d,]+\.\d{2})\s*EUR\z/u, text),
           "opening value card reads #{inspect(text)}"

    figure |> String.replace(",", "") |> Decimal.new()
  end

  # User story (S35 F2, #1516, R-010):
  # As the operator reading Wealth's performance table beside its cards,
  # I want the table's first row to start where the period starts, at the
  # "Opening value" card's figure,
  # so that each row reads as a bridge — start, plus net flows, plus the
  # result, is the end — and the table never counts a first-day deposit
  # twice.
  #
  # Acceptance criteria:
  # - A window that opens on a deposit of 10,000: the first row starts at
  #   0.00 with 10,000.00 of net flows, the card's opening value, where it
  #   started at 10,000.00 (the first day's close) before.
  # - A custom range that opens on a later deposit of 5,000: the first row
  #   starts at the card's 10,000.00, not at the first day's 15,000.00.
  test "the table's first row starts at the opening value card's figure", %{conn: conn} do
    Portfolixir.Classifications.ensure_builtins()
    world = WorldFixtures.base_world(name: "Perf F2", currency: "EUR")

    WorldFixtures.deposit!(world, "10000", ~D[2026-01-02], [])
    WorldFixtures.deposit!(world, "5000", ~D[2026-02-02], [])

    {:ok, view, _html} = live(conn, "/portfolio?period=max")
    render_async(view)

    table = view |> element(~s([data-role="perf-summary-table"])) |> render()
    assert Decimal.equal?(opening_value(view), Decimal.new("0.00"))
    assert [["2026-01", "0.00", "10,000.00", _ttwror, "10,000.00"] | _rest] = summary_rows(table)

    {:ok, view, _html} = live(conn, "/portfolio?from=2026-02-02&to=2026-03-10")
    render_async(view)

    table = view |> element(~s([data-role="perf-summary-table"])) |> render()
    assert Decimal.equal?(opening_value(view), Decimal.new("10000.00"))

    assert [["2026-02", "10,000.00", "15,000.00", _ttwror, "5,000.00"] | _rest] =
             summary_rows(table)
  end

  # Acceptance criteria (S35 F2, the dashboard's callers): the performance
  # widget on a dashboard draws the same table, so its first row starts at
  # the period's opening value too (0.00 before the first deposit).
  test "the dashboard's performance widget opens its first row at the opening value", %{
    conn: conn
  } do
    Portfolixir.Classifications.ensure_builtins()
    world = WorldFixtures.base_world(name: "Perf F2 Dash", currency: "EUR")
    WorldFixtures.deposit!(world, "10000", ~D[2026-01-02], [])

    {:ok, _dashboard} =
      Portfolixir.Dashboards.create_dashboard(Portfolixir.Actor.owner_ui(), %{
        "name" => "F2",
        "layout" => [%{"kind" => "performance", "size" => "row", "col" => 1, "row" => 1}]
      })

    {:ok, view, _html} = live(conn, "/?period=max")
    render_async(view)

    tables =
      view
      |> render()
      |> Floki.parse_document!()
      |> Floki.find(~s(#dashboard-performance-section [data-role="perf-summary-table"]))

    assert tables != []

    for table <- tables do
      assert [["2026-01", "0.00", "10,000.00", _ttwror, "10,000.00"] | _rest] =
               table |> Floki.raw_html() |> summary_rows()
    end
  end

  # -- S40 V1 (#1527, R-023; #1526, R-022 the table) ---------------------------

  # Board 01's two worlds, synthetic, in the last quarter of 2025, read
  # over the year 2025 on both surfaces.
  defp flagged_security!(name, ticker) do
    security = WorldFixtures.create_security!(name: name, ticker: ticker, currency: "EUR")

    {:ok, security} =
      Portfolixir.Catalog.update_security(Portfolixir.Actor.owner_ui(), security, %{
        is_benchmark: true
      })

    security
  end

  # ① The portfolio holds only the benchmark: 1,000 in October, +10 % in
  # November and in December.
  defp only_holding_world do
    Portfolixir.Classifications.ensure_builtins()
    world = WorldFixtures.base_world(name: "Nordlicht only", currency: "EUR")
    bench = flagged_security!("Nordlicht Welt ETF", "NLWE")

    WorldFixtures.put_quotes!(bench, [
      {~D[2025-10-01], "100"},
      {~D[2025-11-28], "110"},
      {~D[2025-12-31], "121"}
    ])

    WorldFixtures.deposit!(world, "1000", ~D[2025-10-01], [])
    WorldFixtures.buy!(world, bench, quantity: "10", price: "100", date: ~D[2025-10-01])
    bench
  end

  # ② A benchmark first quoted on 28 November, when the portfolio stands
  # at +5 %; both make +10 % after it.
  defp late_benchmark_world do
    Portfolixir.Classifications.ensure_builtins()
    world = WorldFixtures.base_world(name: "Nordlicht late", currency: "EUR")
    held = WorldFixtures.create_security!(name: "Fjord Fonds", ticker: "FJRD", currency: "EUR")
    bench = flagged_security!("Nordlicht Welt ETF", "NLWE")

    WorldFixtures.put_quotes!(held, [
      {~D[2025-10-01], "100"},
      {~D[2025-11-28], "105"},
      {~D[2025-12-31], "115.5"}
    ])

    WorldFixtures.put_quotes!(bench, [{~D[2025-11-28], "50"}, {~D[2025-12-31], "55"}])
    WorldFixtures.deposit!(world, "1000", ~D[2025-10-01], [])
    WorldFixtures.buy!(world, held, quantity: "10", price: "100", date: ~D[2025-10-01])
    bench
  end

  # Each surface's table, as the operator opens it: Wealth over the year
  # 2025, and the section on a dashboard over the same year.
  defp both_tables(conn, bench) do
    choice = "benchmark[]=security:#{bench.id}"

    {:ok, _dashboard} =
      Portfolixir.Dashboards.create_dashboard(Portfolixir.Actor.owner_ui(), %{
        "name" => "V1",
        "layout" => [%{"kind" => "performance", "size" => "row", "col" => 1, "row" => 1}]
      })

    conn = get(conn, "/portfolio?" <> choice)
    {:ok, wealth, _html} = live(conn, "/portfolio?year=2025&" <> choice)
    render_async(wealth)
    {:ok, dashboard, _html} = live(conn, "/?period=year:2025&" <> choice)
    render_async(dashboard)

    [
      wealth |> element("#portfolio-performance [data-role='perf-summary-table']") |> render(),
      dashboard
      |> element(
        "#dashboard-performance-section [data-form='wide'] [data-role='perf-summary-table']"
      )
      |> render()
    ]
  end

  # The rows as {label, TTWROR, the benchmark's figure, its „from“ line}.
  defp benchmark_rows(table) do
    table
    |> Floki.parse_fragment!()
    |> Floki.find("tbody tr")
    |> Enum.map(fn row ->
      cells = Floki.find(row, "td")
      bench = Enum.at(cells, 5)
      since = bench |> Floki.find("[data-role='bench-since']") |> Floki.text() |> String.trim()
      figure = bench |> Floki.find("[data-role='bench-return']") |> Floki.text() |> String.trim()
      figure = if figure == "", do: bench |> Floki.text() |> String.trim(), else: figure

      {cells |> hd() |> Floki.text() |> String.trim(),
       cells |> Enum.at(3) |> Floki.text() |> String.trim(), figure, since}
    end)
  end

  # User story (S40 V1; ADR-0046's amendment of 2026-12-12, point 3;
  # board 01 ① A):
  # As the operator reading „Daten als Tabelle“ beside a benchmark,
  # I want the benchmark's column to print its return over the row,
  # so that the row does not set a month beside a quarter.
  #
  # Acceptance criteria:
  # - With the benchmark as the only holding, every row prints the same
  #   figure in both columns, on Wealth and on the dashboard's section:
  #   December reads +10.0% beside +10.0%, where it read +21.0%.
  test "the benchmark as the only holding reads the row's TTWROR on both surfaces", %{
    conn: conn
  } do
    bench = only_holding_world()

    for table <- both_tables(conn, bench) do
      assert [
               {"2025-10", "0.0%", "0.0%", ""},
               {"2025-11", "+10.0%", "+10.0%", ""},
               {"2025-12", "+10.0%", "+10.0%", ""}
             ] = Enum.take(benchmark_rows(table), -3)
    end
  end

  # Acceptance criteria (S40 V1; board 01 ② A):
  # - A benchmark first quoted on 28 November: October prints „—“;
  #   November counts from that close, 0.0%, and says „from 2025-11-28“
  #   under the figure (it printed the portfolio's +5.0%); December prints
  #   its own slice, +10.0% (it printed the drawn +15.5%); on both
  #   surfaces, and in German „ab 28.11.2025“.
  test "a late benchmark prints no figure before its first close and names it after", %{
    conn: conn
  } do
    bench = late_benchmark_world()

    for table <- both_tables(conn, bench) do
      assert [
               {"2025-10", "0.0%", "—", ""},
               {"2025-11", "+5.0%", "0.0%", "from 2025-11-28"},
               {"2025-12", "+10.0%", "+10.0%", ""}
             ] = Enum.take(benchmark_rows(table), -3)
    end

    german =
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        build_conn(),
        "portfolixir_locale",
        "de"
      )

    [wealth, _dashboard] = both_tables(german, bench)
    assert {"11.2025", _ttwror, "0,0%", "ab 28.11.2025"} = Enum.at(benchmark_rows(wealth), -2)
  end

  # User story (the S41 closing act, gate lens, design case 7):
  # As the operator who reads „Daten als Tabelle“ beside a late benchmark
  # on a phone,
  # I want a row before the benchmark's first close to draw no pair with
  # a lone „—“,
  # so that a pair always says something, as the drift table's rows do.
  #
  # Acceptance criteria:
  # - On the dashboard's section, every pair or lead of the table that
  #   reads nothing or a dash alone (October's benchmark, before its
  #   first close) is marked `data-none`, which the row form does not
  #   draw, and every one marked reads nothing.
  test "a late benchmark's pair before its first close is marked data-none", %{conn: conn} do
    bench = late_benchmark_world()
    [_wealth, dashboard] = both_tables(conn, bench)

    # Two finds: Floki's `:is()` matches its last selector only.
    doc = Floki.parse_fragment!(dashboard)
    cells = Floki.find(doc, "tbody td[data-label]") ++ Floki.find(doc, "tbody td[data-lead]")

    assert cells != []

    for cell <- cells do
      empty = String.trim(Floki.text(cell)) in ["", "—"]
      marked = Floki.attribute(cell, "data-none") != []
      assert empty == marked, "a cell reading #{inspect(Floki.text(cell))}, data-none: #{marked}"
    end

    assert Enum.count(cells, &(Floki.attribute(&1, "data-none") != [])) == 1
  end
end
