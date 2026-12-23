defmodule Portfolixir.Engines.PortfolioMetricsTest do
  use ExUnit.Case, async: true

  import Portfolixir.Assertions,
    only: [assert_decimal: 2, assert_decimal_text: 2, assert_decimal_text: 3]

  alias Portfolixir.Engines.PortfolioMetrics
  alias Portfolixir.Portfolios.Performance.Benchmark

  @as_of ~D[2026-09-19]

  # Return observations `%{date, factor}` on consecutive days ending on `last`,
  # oldest first. A factor is `1 + r_d` of the TTWROR chain (ADR-0047 §2).
  defp observations(factors, last \\ @as_of) do
    first = Date.add(last, -(length(factors) - 1))

    factors
    |> Enum.with_index()
    |> Enum.map(fn {factor, index} ->
      %{date: Date.add(first, index), factor: Decimal.new(factor)}
    end)
  end

  # Consecutive daily closes ending on `last`, oldest first.
  defp closes(values, last \\ @as_of) do
    first = Date.add(last, -(length(values) - 1))

    values
    |> Enum.with_index()
    |> Enum.map(fn {close, index} ->
      %{date: Date.add(first, index), close: Decimal.new(close)}
    end)
  end

  defp days_ago(nil), do: nil
  defp days_ago(days), do: Date.add(@as_of, -days)

  # A series whose simple daily returns alternate +1 % / -1 % around a level.
  defp alternating(count) do
    Enum.map(1..count, fn index -> if rem(index, 2) == 0, do: "0.99", else: "1.01" end)
  end

  # User story (FR-40, ADR-0047 §2 and §11, identity I1):
  # As the operator who saves into the portfolio every month,
  # I want the portfolio's volatility and drawdown measured over the TTWROR
  # chain's flow-adjusted return factors,
  # so that a deposit or a withdrawal is never reported as movement.
  #
  # Acceptance criteria:
  # - A chain whose every factor is exactly 1 has volatility exactly 0 and a
  #   maximum drawdown exactly 0, at scale 6, in every window.
  # - The risk-adjusted return of such a chain is undefined (volatility 0) and
  #   renders null rather than a division by zero.
  test "I1: a chain of unit factors has volatility exactly 0 and drawdown exactly 0" do
    metrics = PortfolioMetrics.compute(observations(List.duplicate("1", 400)), @as_of)

    for window <- ~w(30d 90d 365d) do
      assert_decimal_text(metrics.volatility[window].value, "0.000000")
      refute metrics.volatility[window].insufficient_data
      assert_decimal_text(metrics.max_drawdown[window].value, "0.000000")
      refute metrics.max_drawdown[window].insufficient_data
      assert metrics.risk_adjusted_return[window].value == nil
      refute metrics.risk_adjusted_return[window].insufficient_data
    end

    assert metrics.volatility["30d"].observations == 30
    assert metrics.volatility["365d"].observations == 365
    assert metrics.volatility["30d"].window == %{start_date: ~D[2026-08-20], end_date: @as_of}
  end

  # Acceptance criteria (ADR-0047 §4, identity I4):
  # - The calendar walk annualizes by √365, and the engine says so.
  # - Alternating +1 % / -1 % daily returns have a population standard
  #   deviation of exactly 0.01 per day, so the annualized figure is
  #   0.01 × √365 = 0.191050 at scale 6.
  test "I4: the calendar walk annualizes by √365" do
    assert PortfolioMetrics.days_per_year() == 365

    metrics = PortfolioMetrics.compute(observations(alternating(30)), @as_of)

    assert_decimal_text(metrics.volatility["30d"].value, "0.191050")
    assert metrics.volatility["30d"].observations == 30
  end

  # Acceptance criteria (ADR-0047 §3, §4):
  # - risk_adjusted_return = (annualized mean daily return − risk-free) /
  #   annualized volatility, the risk-free rate compounded daily as ADR-0046's
  #   fixed rate is.
  # - At the default rate 0 the figure is return per unit of risk.
  test "risk_adjusted_return divides the annualized excess return by the volatility" do
    # Mean daily return 0.001, deviation 0.01: 0.001 × 365 / (0.01 × √365)
    # = 0.1 × √365 / 1 = 1.910497…
    factors = Enum.map(1..30, fn i -> if rem(i, 2) == 0, do: "0.991", else: "1.011" end)

    metrics = PortfolioMetrics.compute(observations(factors), @as_of)
    assert_decimal_text(metrics.risk_adjusted_return["30d"].value, "1.910497")
    assert_decimal(metrics.risk_adjusted_return["30d"].risk_free_rate, 0)

    with_rate =
      PortfolioMetrics.compute(observations(factors), @as_of,
        risk_free_rate: Decimal.new("0.05"),
        daily_rate_factor: &Benchmark.daily_rate_factor/1
      )

    # The daily risk-free return 1.05^(1/365) − 1 = 0.000134 leaves an excess
    # of 0.000866 a day: 0.0866319 × √365 = 1.655101 at scale 6.
    assert_decimal_text(with_rate.risk_adjusted_return["30d"].value, "1.655101")
    assert_decimal(with_rate.risk_adjusted_return["30d"].risk_free_rate, "0.05")
  end

  # User story (ADR-0047 §3; #1343, Sprint 22 U4, board 02 ④):
  # As the operator's agent reading how far a view fell,
  # I want the drawdown over the chained return index with the days it fell
  # from, fell to and recovered on,
  # so that I can name the episode, and am handed none that never happened.
  #
  # Acceptance criteria:
  # - A chain that halves and recovers has exactly -0.5 at scale 6.
  # - The index starts at 1 on the day before the first observation, so a
  #   first-day fall is a drawdown rather than the peak, and the index has one
  #   point more than the chain has observations.
  # - A real drawdown, however small, keeps its dates; exactly 0 names none.
  # - One not recovered from has no recovery day.
  test "max_drawdown runs over the chained return index with its three dates" do
    ones = &List.duplicate("1", &1)

    for {name, factors, value, peak, trough, recovery} <- [
          # {name, factors, value, days before as_of of peak, trough, recovery}
          {"halves and recovers", ones.(20) ++ ["0.5"] ++ ones.(3) ++ ["2", "1"], "-0.500000", 6,
           5, 1},
          {"falls on its first day", ["0.9", "1"], "-0.100000", 2, 1, nil},
          {"falls by 0.04 %", ["1", "0.9996", "1"], "-0.000400", 2, 1, nil},
          {"never falls", ones.(26), "0.000000", nil, nil, nil}
        ] do
      drawdown = PortfolioMetrics.compute(observations(factors), @as_of).max_drawdown["30d"]

      assert_decimal_text(drawdown.value, value, name)

      assert {drawdown.peak_date, drawdown.trough_date, drawdown.recovery_date} ==
               {days_ago(peak), days_ago(trough), days_ago(recovery)},
             name

      assert drawdown.observations == length(factors) + 1, name

      assert drawdown.window == %{start_date: days_ago(length(factors)), end_date: @as_of},
             name
    end
  end

  # Acceptance criteria (ADR-0047 §5, identity I5, and the #838 amendment):
  # - Below its minimum a metric is null with insufficient_data, its
  #   observation count, and `required`; the window is the span it asked for.
  # - `required` rides every metric in both states.
  test "I5: below the minimum a metric refuses and carries what it needed" do
    metrics = PortfolioMetrics.compute(observations(List.duplicate("1.01", 14)), @as_of)
    volatility = metrics.volatility["30d"]

    assert volatility.value == nil
    assert volatility.insufficient_data
    assert volatility.observations == 14
    assert volatility.required == 20
    assert volatility.window == %{start_date: Date.add(@as_of, -30), end_date: @as_of}

    assert metrics.risk_adjusted_return["30d"].value == nil
    assert metrics.risk_adjusted_return["30d"].insufficient_data
    assert metrics.risk_adjusted_return["30d"].required == 20

    # Computed metrics carry `required` too.
    refute metrics.max_drawdown["30d"].insufficient_data
    assert metrics.max_drawdown["30d"].required == 2

    # Nothing at all still answers every metric in every declared window.
    empty = PortfolioMetrics.compute([], @as_of)
    labels = PortfolioMetrics.day_windows() |> Enum.map(&elem(&1, 0)) |> Enum.sort()

    for {metric, required} <- [volatility: 20, max_drawdown: 2, risk_adjusted_return: 20] do
      assert empty[metric] |> Map.keys() |> Enum.sort() == labels, "#{metric}"

      for {window, figure} <- empty[metric] do
        assert %{value: nil, insufficient_data: true, observations: 0, required: ^required} =
                 figure,
               "#{metric} #{window}"
      end
    end
  end

  # Acceptance criteria (ADR-0047 §5):
  # - A day with no return base is not an observation: the engine is handed
  #   only observed days, and a missing day shrinks the count rather than
  #   entering as a zero return.
  test "a skipped day is absent, never a zero return" do
    full = observations(alternating(30))
    gapped = Enum.reject(full, &(&1.date == Date.add(@as_of, -3)))

    metrics = PortfolioMetrics.compute(gapped, @as_of)
    assert metrics.volatility["30d"].observations == 29
  end

  # User story (FR-40, ADR-0047 §3 and §11, identity I3):
  # As the operator's agent asking whether the largest positions move together,
  # I want the pairwise correlation of their daily returns,
  # so that concentration that hides behind several names becomes visible.
  #
  # Acceptance criteria:
  # - A series correlated with itself is 1 at scale 6; with its negation, -1.
  # - Each pair carries its overlap count and `required` (60).
  test "I3: a series correlates 1 with itself and -1 with its negation, at scale 6" do
    up_down = Enum.map(0..70, fn i -> if rem(i, 3) == 0, do: "100", else: "#{100 + i}" end)

    # The negation of a return series: a close series whose simple returns
    # are exactly the negative of the first one's.
    returns =
      up_down
      |> Enum.map(&Decimal.new/1)
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.map(fn [a, b] -> b |> Decimal.sub(a) |> Decimal.div(a) end)

    negated =
      Enum.scan(returns, Decimal.new(1000), fn r, prev ->
        Decimal.mult(prev, Decimal.sub(Decimal.new(1), r))
      end)

    negated_closes =
      [%{date: Date.add(@as_of, -70), close: Decimal.new(1000)}] ++
        closes(Enum.map(negated, &Decimal.to_string/1))

    result =
      PortfolioMetrics.correlations(
        [{1, closes(up_down)}, {2, closes(up_down)}, {3, negated_closes}],
        @as_of
      )

    [pair_12, pair_13, pair_23] = result.pairs

    assert {pair_12.security_id_a, pair_12.security_id_b} == {1, 2}
    assert_decimal_text(pair_12.value, "1.000000")
    assert pair_12.observations == 70
    assert pair_12.required == 60
    refute pair_12.insufficient_data

    assert {pair_13.security_id_a, pair_13.security_id_b} == {1, 3}
    assert_decimal_text(pair_13.value, "-1.000000")
    assert_decimal_text(pair_23.value, "-1.000000")

    assert result.window == %{start_date: Date.add(@as_of, -365), end_date: @as_of}
  end

  # Acceptance criteria (ADR-0047 §3, §5):
  # - A pair is computed over the days on which BOTH securities have a close:
  #   a return runs from one shared day to the next, whatever one side did
  #   between them.
  # - Below 60 overlapping observations the pair refuses with its count.
  # - A pair where either side never moves has no defined correlation: null,
  #   not a guess.
  test "a pair reads only the days both securities closed on, and refuses below 60" do
    # b closes every other day, always at twice a's close; between those days
    # a alone stands at 500.
    a = closes(Enum.map(0..160, &if(rem(&1, 2) == 0, do: "#{100 + rem(&1, 7)}", else: "500")))
    b = a |> Enum.take_every(2) |> Enum.map(&%{&1 | close: Decimal.mult(&1.close, 2)})

    [pair] = PortfolioMetrics.correlations([{1, a}, {2, b}], @as_of).pairs
    assert pair.observations == 80
    refute pair.insufficient_data
    assert_decimal_text(pair.value, "1.000000")

    for {shared_days, observations, refused?} <- [{61, 60, false}, {60, 59, true}] do
      short = Enum.take(b, -shared_days)
      [pair] = PortfolioMetrics.correlations([{1, a}, {2, short}], @as_of).pairs

      assert {pair.observations, pair.insufficient_data, pair.value == nil} ==
               {observations, refused?, refused?}
    end

    flat = closes(List.duplicate("50", 81))
    [flat_pair] = PortfolioMetrics.correlations([{1, a}, {2, flat}], @as_of).pairs
    assert flat_pair.observations == 80
    refute flat_pair.insufficient_data
    assert flat_pair.value == nil
  end

  # Acceptance criteria (closing-act finding F2): the ratio follows the
  # volatility the reader sees beside it — when that rounds to 0 at scale 6
  # the ratio is undefined (null), not a quotient of rounding residue.
  test "risk_adjusted_return is null when the volatility rounds to zero" do
    factors =
      Enum.map(1..30, fn i ->
        if rem(i, 7) == 0, do: "0.9999999999999999999999999999999999", else: "1"
      end)

    metrics = PortfolioMetrics.compute(observations(factors), @as_of)

    assert_decimal_text(metrics.volatility["30d"].value, "0.000000")
    assert metrics.risk_adjusted_return["30d"].value == nil
    refute metrics.risk_adjusted_return["30d"].insufficient_data
  end
end
