defmodule Portfolixir.Portfolios.PerformanceTableSlicesTest do
  # S35 F2 (#1516, R-010; ADR-0051's baseline): the chart's data table is
  # cut by the context, and its first slice opens at the period's start
  # value. Synthetic points only.
  use ExUnit.Case, async: true

  alias Portfolixir.Portfolios.Performance

  defp point(date, value, flow, cumulative) do
    %{
      date: date,
      value: Decimal.new(value),
      flow: Decimal.new(flow),
      cumulative_ttwror: Decimal.new(cumulative)
    }
  end

  # User story (S35 F2):
  # As the operator reading the performance table as a bridge,
  # I want each slice to open at the close before it, the first at the
  # period's start value,
  # so that start plus net flows plus the result is the slice's end.
  #
  # Acceptance criteria:
  # - The first slice opens at `start_value` (10,000), not at its first
  #   day's close (15,000, after a deposit of 5,000 that day); its flows
  #   are that deposit, once.
  # - A later slice opens at the previous slice's last close; its TTWROR
  #   chains out of the cumulative series.
  test "the first slice opens at the period's start value" do
    series = [
      point(~D[2026-02-02], "15000", "5000", "0"),
      point(~D[2026-02-27], "15300", "0", "0.02"),
      point(~D[2026-03-02], "15606", "0", "0.0404")
    ]

    assert %{unit: :month, slices: [february, march]} =
             Performance.table_slices(series, Decimal.new("10000"))

    assert february.first_date == ~D[2026-02-02]
    assert Decimal.equal?(february.start_value, Decimal.new("10000"))
    assert Decimal.equal?(february.net_flows, Decimal.new("5000"))
    assert Decimal.equal?(february.end_value, Decimal.new("15300"))
    assert Decimal.equal?(february.ttwror, Decimal.new("0.02"))

    assert Decimal.equal?(march.start_value, Decimal.new("15300"))
    assert Decimal.equal?(march.ttwror, Decimal.new("0.02"))
    assert Decimal.equal?(march.net_flows, Decimal.new("0"))
  end

  test "a series beyond a year is cut in years, and an empty one has no slices" do
    series = [
      point(~D[2025-01-02], "100", "100", "0"),
      point(~D[2026-03-02], "110", "0", "0.1")
    ]

    assert %{unit: :year, slices: [first, second]} =
             Performance.table_slices(series, Decimal.new("0"))

    assert Decimal.equal?(first.start_value, Decimal.new("0"))
    assert Decimal.equal?(second.start_value, Decimal.new("100"))
    assert Performance.table_slices([], Decimal.new("0")) == %{unit: :month, slices: []}
  end

  # -- S40 V1 (#1527, R-023; #1526, R-022 the table) ---------------------------

  # The comparison's shape as `Benchmark.compare/3` answers it, reduced to
  # what the table reads: the requested window's first day, the covered
  # window's first day and its rebase day, and the bought-once series of
  # `cumulative_return` against the rebase day's close.
  defp comparison(requested_start, covered_start, rebase_day, returns) do
    %{
      requested_window: %{start_date: requested_start},
      window: %{start_date: covered_start, rebase_day: rebase_day},
      bought_once: %{
        series:
          Enum.map(returns, fn {date, cumulative} ->
            %{date: date, cumulative_return: Decimal.new(cumulative)}
          end)
      }
    }
  end

  defp returns_of(cells), do: Enum.map(cells, &(&1 && &1.return))
  defp since_of(cells), do: Enum.map(cells, &(&1 && &1.since))

  # User story (S40 V1; ADR-0046's amendment of 2026-12-12, point 3):
  # As the operator reading the performance table beside a benchmark,
  # I want the benchmark's column to print its return over the row's own
  # slice, chained by the rule the row's TTWROR uses,
  # so that both columns of one row measure the same days.
  #
  # Acceptance criteria:
  # - With the benchmark as the portfolio's only holding (board 01 ①: a
  #   deposit of 1,000 in October, +10 % in November and in December) every
  #   row prints the same figure in both columns: 0, 0.1 and 0.1, where the
  #   December cell read the cumulative 0.21.
  # - Both columns call one rule, `Performance.slice_return/2`.
  test "the benchmark as the only holding reads the row's TTWROR in every row" do
    series = [
      point(~D[2025-10-01], "1000", "1000", "0"),
      point(~D[2025-10-31], "1000", "0", "0"),
      point(~D[2025-11-30], "1100", "0", "0.1"),
      point(~D[2025-12-31], "1210", "0", "0.21")
    ]

    %{unit: :month, slices: slices} = Performance.table_slices(series, Decimal.new("0"))

    bench =
      comparison(~D[2025-10-01], ~D[2025-10-01], ~D[2025-10-01], [
        {~D[2025-10-01], "0"},
        {~D[2025-10-31], "0"},
        {~D[2025-11-30], "0.1"},
        {~D[2025-12-31], "0.21"}
      ])

    cells = Performance.benchmark_slices(slices, bench)

    assert returns_of(cells) == Enum.map(slices, & &1.ttwror)
    assert returns_of(cells) == [Decimal.new("0"), Decimal.new("0.1"), Decimal.new("0.1")]
    assert since_of(cells) == [nil, nil, nil]

    assert Performance.slice_return(Decimal.new("0.1"), Decimal.new("0.21")) ==
             Decimal.new("0.1")

    assert Performance.slice_return(Decimal.new("-1"), Decimal.new("0.21")) == nil
  end

  # Acceptance criteria (S40 V1, board 01 ②'s world):
  # - A benchmark first closing on 28 November: October, which ends before
  #   that close, has no figure; November counts from the close, 0.0, and
  #   names its day; December is its own slice, (1.1 / 1) - 1 = 0.1, not
  #   the drawn level 0.155.
  test "a late benchmark: no figure before its first close, its day named in the first row" do
    series = [
      point(~D[2025-10-01], "1000", "1000", "0"),
      point(~D[2025-10-31], "1000", "0", "0"),
      point(~D[2025-11-28], "1050", "0", "0.05"),
      point(~D[2025-11-30], "1050", "0", "0.05"),
      point(~D[2025-12-31], "1155", "0", "0.155")
    ]

    %{slices: slices} = Performance.table_slices(series, Decimal.new("0"))

    bench =
      comparison(~D[2025-10-01], ~D[2025-11-29], ~D[2025-11-28], [
        {~D[2025-11-30], "0"},
        {~D[2025-12-31], "0.1"}
      ])

    cells = Performance.benchmark_slices(slices, bench)

    assert [nil, %{}, %{}] = cells
    assert returns_of(cells) == [nil, Decimal.new("0"), Decimal.new("0.1")]
    assert since_of(cells) == [nil, ~D[2025-11-28], nil]
  end

  # Acceptance criteria (S40 V1): above 366 days the rows are years, by the
  # same rule: a benchmark first closing on 15 May 2024 has no 2023 figure,
  # counts 2024 from that close and names it, and chains 2025 out of the
  # year-end returns, (1.32 / 1.2) - 1 = 0.1.
  test "yearly rows chain the benchmark's return by the same rule" do
    series = [
      point(~D[2023-06-01], "1000", "1000", "0"),
      point(~D[2023-12-31], "1100", "0", "0.1"),
      point(~D[2024-05-15], "1150", "0", "0.15"),
      point(~D[2024-12-31], "1300", "0", "0.3"),
      point(~D[2025-03-31], "1400", "0", "0.4")
    ]

    %{unit: :year, slices: slices} = Performance.table_slices(series, Decimal.new("0"))

    bench =
      comparison(~D[2023-06-01], ~D[2024-05-16], ~D[2024-05-15], [
        {~D[2024-12-31], "0.2"},
        {~D[2025-03-31], "0.32"}
      ])

    cells = Performance.benchmark_slices(slices, bench)

    assert returns_of(cells) == [nil, Decimal.new("0.2"), Decimal.new("0.1")]
    assert since_of(cells) == [nil, ~D[2024-05-15], nil]

    # A benchmark that covers the period names no day, even where the
    # window opened with no value and is rebased to its own first day.
    covering =
      comparison(~D[2023-06-01], ~D[2023-06-01], ~D[2023-06-01], [
        {~D[2023-06-01], "0"},
        {~D[2023-12-31], "0.1"},
        {~D[2024-12-31], "0.3"},
        {~D[2025-03-31], "0.43"}
      ])

    cells = Performance.benchmark_slices(slices, covering)

    assert returns_of(cells) == [
             Decimal.new("0.1"),
             Performance.slice_return(Decimal.new("0.1"), Decimal.new("0.3")),
             Decimal.new("0.1")
           ]

    assert since_of(cells) == [nil, nil, nil]

    # A comparison without a covered window has no figure in any row.
    empty = %{
      requested_window: %{start_date: ~D[2023-06-01]},
      window: %{start_date: nil, rebase_day: nil},
      bought_once: %{series: []}
    }

    assert Performance.benchmark_slices(slices, empty) == [nil, nil, nil]
  end
end
