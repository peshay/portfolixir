defmodule Portfolixir.Portfolios.PerformanceTableSlicesTest do
  # The rows of the chart's data table: the period's series cut in months or
  # years, and a benchmark's return over the same rows.
  use ExUnit.Case, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Portfolios.Performance

  # `{day, value, flow, cumulative return}` as `summarise/2` answers a day.
  defp series(days) do
    for {date, value, flow, cumulative} <- days do
      %{
        date: date,
        value: Decimal.new(value),
        flow: Decimal.new(flow),
        cumulative_ttwror: Decimal.new(cumulative)
      }
    end
  end

  # What the table reads of a `Benchmark.compare/3` answer: the first day asked
  # for, the first day covered, the day whose close is the base, and the
  # cumulative returns against that close.
  defp comparison(requested_start, covered_start, rebase_day, returns) do
    %{
      requested_window: %{start_date: requested_start},
      window: %{start_date: covered_start, rebase_day: rebase_day},
      bought_once: %{
        series:
          for {date, cumulative} <- returns do
            %{date: date, cumulative_return: Decimal.new(cumulative)}
          end
      }
    }
  end

  defp six(nil), do: nil
  defp six(decimal), do: decimal |> Decimal.round(6) |> digits()

  # User story (#1516, ADR-0051's baseline):
  # As the operator reading the performance table as a bridge,
  # I want each slice to open at the close before it, the first at the
  # period's start value,
  # so that start plus net flows plus the result is the slice's end.
  #
  # Acceptance criteria:
  # - The first slice opens at the start value, not at its first day's close,
  #   and holds that day's deposit once in its flows.
  # - A later slice opens at the last close of the one before it; its return
  #   chains out of the cumulative series.
  # - A series beyond a year is cut in years; an empty one has no slices.
  test "a slice opens at the close before it" do
    table = [
      {"months", "10000",
       [
         {~D[2026-02-02], "15000", "5000", "0"},
         {~D[2026-02-27], "15300", "0", "0.02"},
         {~D[2026-03-02], "15606", "0", "0.0404"}
       ], :month,
       [
         {~D[2026-02-02], ~D[2026-02-27], "10000", "5000", "15300", "0.02"},
         {~D[2026-03-02], ~D[2026-03-02], "15300", "0", "15606", "0.02"}
       ]},
      {"years", "0", [{~D[2025-01-02], "100", "100", "0"}, {~D[2026-03-02], "110", "0", "0.1"}],
       :year,
       [
         {~D[2025-01-02], ~D[2025-01-02], "0", "100", "100", "0"},
         {~D[2026-03-02], ~D[2026-03-02], "100", "0", "110", "0.1"}
       ]},
      {"an empty series", "0", [], :month, []}
    ]

    read =
      for {name, start_value, days, _unit, _slices} <- table do
        cut = Performance.table_slices(series(days), Decimal.new(start_value))

        {name, cut.unit,
         for s <- cut.slices do
           {s.first_date, s.end_date, digits(s.start_value), digits(s.net_flows),
            digits(s.end_value), six(s.ttwror)}
         end}
      end

    assert read == for({name, _, _, unit, slices} <- table, do: {name, unit, slices})

    # After a total loss nothing is left to grow.
    assert Performance.slice_return(Decimal.new("-1"), Decimal.new("0.21")) == nil
  end

  # User story (#1527; ADR-0046's amendment of 2026-12-12, point 3):
  # As the operator reading the performance table beside a benchmark,
  # I want the benchmark's column to print its return over the row's own
  # slice, chained by the rule the row's TTWROR uses,
  # so that both columns of one row measure the same days.
  #
  # Acceptance criteria:
  # - A benchmark that is the portfolio's only holding reads the row's own
  #   return in every row, not the cumulative one.
  # - A late benchmark has no figure before its first close; the row that holds
  #   that close counts from it and names its day.
  # - A benchmark that covers the period names no day; one without a covered
  #   window has no figure.
  # - In a window that opens with a value the first row holds the first day's
  #   move on both sides: it opens at the close before the window.
  test "a benchmark's return is read over the row's own slice" do
    three_years = [
      {~D[2023-06-01], "1000", "1000", "0"},
      {~D[2023-12-31], "1100", "0", "0.1"},
      {~D[2024-05-15], "1150", "0", "0.15"},
      {~D[2024-12-31], "1300", "0", "0.3"},
      {~D[2025-03-31], "1400", "0", "0.4"}
    ]

    # The portfolio's series, the benchmark; then for each row the portfolio's
    # return, the benchmark's and the day the benchmark is counted from.
    table = [
      {"the only holding",
       [
         {~D[2025-10-01], "1000", "1000", "0"},
         {~D[2025-10-31], "1000", "0", "0"},
         {~D[2025-11-30], "1100", "0", "0.1"},
         {~D[2025-12-31], "1210", "0", "0.21"}
       ],
       comparison(~D[2025-10-01], ~D[2025-10-01], ~D[2025-10-01], [
         {~D[2025-10-01], "0"},
         {~D[2025-10-31], "0"},
         {~D[2025-11-30], "0.1"},
         {~D[2025-12-31], "0.21"}
       ]), [{"0", "0", nil}, {"0.1", "0.1", nil}, {"0.1", "0.1", nil}]},
      {"the only holding, a window that opens with a value",
       [
         {~D[2026-03-02], "1100", "0", "0.1"},
         {~D[2026-03-31], "1100", "0", "0.1"},
         {~D[2026-04-30], "1210", "0", "0.21"}
       ],
       comparison(~D[2026-03-02], ~D[2026-03-02], ~D[2026-03-01], [
         {~D[2026-03-02], "0.1"},
         {~D[2026-03-31], "0.1"},
         {~D[2026-04-30], "0.21"}
       ]), [{"0.1", "0.1", nil}, {"0.1", "0.1", nil}]},
      # December is 1.1 / 1, not the 0.155 the chart draws.
      {"a first close in November",
       [
         {~D[2025-10-01], "1000", "1000", "0"},
         {~D[2025-10-31], "1000", "0", "0"},
         {~D[2025-11-28], "1050", "0", "0.05"},
         {~D[2025-11-30], "1050", "0", "0.05"},
         {~D[2025-12-31], "1155", "0", "0.155"}
       ],
       comparison(~D[2025-10-01], ~D[2025-11-29], ~D[2025-11-28], [
         {~D[2025-11-30], "0"},
         {~D[2025-12-31], "0.1"}
       ]), [{"0", nil}, {"0.05", "0", ~D[2025-11-28]}, {"0.1", "0.1", nil}]},
      # 1.32 / 1.2 in the last year.
      {"a first close in the second year", three_years,
       comparison(~D[2023-06-01], ~D[2024-05-16], ~D[2024-05-15], [
         {~D[2024-12-31], "0.2"},
         {~D[2025-03-31], "0.32"}
       ]), [{"0.1", nil}, {"0.181818", "0.2", ~D[2024-05-15]}, {"0.076923", "0.1", nil}]},
      {"three covered years", three_years,
       comparison(~D[2023-06-01], ~D[2023-06-01], ~D[2023-06-01], [
         {~D[2023-06-01], "0"},
         {~D[2023-12-31], "0.1"},
         {~D[2024-12-31], "0.3"},
         {~D[2025-03-31], "0.43"}
       ]), [{"0.1", "0.1", nil}, {"0.181818", "0.181818", nil}, {"0.076923", "0.1", nil}]},
      {"no covered window", three_years, comparison(~D[2023-06-01], nil, nil, []),
       [{"0.1", nil}, {"0.181818", nil}, {"0.076923", nil}]}
    ]

    read =
      for {name, days, benchmark, _rows} <- table do
        %{slices: slices} = Performance.table_slices(series(days), Decimal.new("0"))

        {name,
         for {slice, cell} <- Enum.zip(slices, Performance.benchmark_slices(slices, benchmark)) do
           case cell do
             nil -> {six(slice.ttwror), nil}
             cell -> {six(slice.ttwror), six(cell.return), cell.since}
           end
         end}
      end

    assert read == for({name, _days, _benchmark, rows} <- table, do: {name, rows})
  end
end
