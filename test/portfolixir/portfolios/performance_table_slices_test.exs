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
end
