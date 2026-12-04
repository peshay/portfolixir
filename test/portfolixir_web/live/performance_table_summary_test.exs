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
end
