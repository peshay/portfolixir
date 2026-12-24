defmodule Portfolixir.Engines.PriceMetricsTest do
  use ExUnit.Case, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, assert_decimal_text: 3]

  alias Portfolixir.Engines.PriceMetrics

  @as_of ~D[2026-09-19]

  # A series of consecutive daily closes ending on `last`, oldest first.
  defp series(closes, last \\ @as_of) do
    first = Date.add(last, -(length(closes) - 1))

    closes
    |> Enum.with_index()
    |> Enum.map(fn {close, index} ->
      %{date: Date.add(first, index), close: Decimal.new(close)}
    end)
  end

  defp flat(count, close \\ "100"), do: series(List.duplicate(close, count))

  # A metric's answer beside its row's name, so that a failing comparison
  # shows both: {name, value, observations, insufficient_data}.
  defp answer(name, metric),
    do: {name, metric.value, metric.observations, metric.insufficient_data}

  defp days_ago(nil), do: nil
  defp days_ago(days), do: Date.add(@as_of, -days)

  # User story (FR-39, ADR-0047 §3):
  # As the operator's agent researching one security,
  # I want its moving averages, volatility, drawdown, momentum and distance to
  # the 52-week extremes over its own stored close series,
  # so that I can describe the instrument without recomputing it from the
  # quote history on every run.
  #
  # Acceptance criteria:
  # - Every metric of §3 is present, each with its own window and observation
  #   count (§6).
  # - A flat series has volatility exactly 0 and maximum drawdown exactly 0 —
  #   nothing moved, so nothing is reported as movement.
  # - The moving averages equal the flat level and the distance to each is 0.
  # - The declared window sets ARE the keys every windowed metric carries, so
  #   a window added to the engine cannot be one the payload omits — or, as
  #   the human view showed, one that has no label and prints its slug.
  test "computes every §3 metric over the close series, with a window and an observation count each" do
    metrics = PriceMetrics.compute(flat(400), @as_of)

    assert Enum.map(PriceMetrics.day_windows(), &elem(&1, 0)) == ~w(30d 90d 365d)
    assert Enum.map(PriceMetrics.month_windows(), &elem(&1, 0)) == ~w(3m 6m 12m)
    assert metrics.volatility |> Map.keys() |> Enum.sort() == ~w(30d 365d 90d)
    assert metrics.max_drawdown |> Map.keys() |> Enum.sort() == ~w(30d 365d 90d)
    assert metrics.momentum |> Map.keys() |> Enum.sort() == ~w(12m 3m 6m)

    assert_decimal(metrics.sma_50.value, "100")
    assert_decimal(metrics.sma_50.distance_pct, "0")
    assert metrics.sma_50.observations == 50
    refute metrics.sma_50.insufficient_data
    assert metrics.sma_50.window.end_date == @as_of
    assert metrics.sma_50.window.start_date == Date.add(@as_of, -49)

    assert_decimal(metrics.sma_200.value, "100")
    assert metrics.sma_200.observations == 200

    for period <- ~w(30d 90d 365d) do
      assert_decimal(metrics.volatility[period].value, "0")
      refute metrics.volatility[period].insufficient_data
      assert metrics.volatility[period].window.end_date == @as_of

      assert_decimal(metrics.max_drawdown[period].value, "0")
      refute metrics.max_drawdown[period].insufficient_data
    end

    assert metrics.volatility["30d"].observations == 30
    assert metrics.volatility["90d"].observations == 90
    assert metrics.volatility["365d"].observations == 365

    for period <- ~w(3m 6m 12m) do
      assert_decimal(metrics.momentum[period].value, "0")
      assert metrics.momentum[period].observations == 2
      refute metrics.momentum[period].insufficient_data
    end

    assert metrics.momentum["3m"].window.start_date == Date.shift(@as_of, month: -3)

    extremes = metrics.distance_to_extremes
    assert_decimal(extremes.high.close, "100")
    assert_decimal(extremes.low.close, "100")
    assert_decimal(extremes.distance_to_high_pct, "0")
    assert_decimal(extremes.distance_to_low_pct, "0")
    assert extremes.observations == 365
    refute extremes.insufficient_data
  end

  # User story (ADR-0047 section 3):
  # As the operator's agent reading where a security stands against its
  # average,
  # I want the latest close's distance to it as a share of the average,
  # so that I read by how much the close stands above or below it.
  #
  # Acceptance criteria:
  # - A close above the average is a positive distance, one below it a
  #   negative one, and the average is what it is a share of.
  test "a moving average's distance is the latest close's, as a share of the average" do
    for {name, others, latest, distance} <- [
          # (49 x 99 + 149) / 50 = 100; (149 - 100) / 100.
          {"the close above", "99", "149", "0.490000"},
          # (49 x 101 + 51) / 50 = 100; (51 - 100) / 100.
          {"the close below", "101", "51", "-0.490000"}
        ] do
      closes = List.duplicate(others, 49) ++ [latest]
      average = PriceMetrics.compute(series(closes), @as_of).sma_50

      assert_decimal_text(average.value, "100.000000", name)
      assert_decimal_text(average.distance_pct, distance, name)
    end
  end

  # User story (ADR-0047 §3 and §11, identity I2; #1343, Sprint 22 U4 and
  # closing act):
  # As the operator's agent researching how far a security fell,
  # I want the maximum drawdown at scale 6 with the days it fell from, fell
  # to and recovered on,
  # so that I can name the episode, and am handed none that never happened.
  #
  # Acceptance criteria:
  # - A series that rises or never moves has exactly 0 and names no day.
  # - One that halves and recovers has exactly -0.5: the peak is last touched
  #   on the day before the fall, the recovery is the first close back at it.
  # - A real decline, however small, keeps its days, also when its value
  #   rounds to 0 at scale 6: "0" with days is not "no decline".
  # - A quotient that does not terminate is rounded, not rendered raw. Real
  #   peak/trough pairs rarely divide evenly.
  # - One not recovered from has no recovery day, rather than the window's
  #   last.
  test "I2: the maximum drawdown at scale 6, with the days of its episode" do
    of = &List.duplicate/2

    for {name, closes, value, peak, trough, recovery} <- [
          # {name, closes, value, days before as_of of peak, trough, recovery}
          {"rises", Enum.map(101..131, &to_string/1), "0.000000", nil, nil, nil},
          {"never moves", of.("100", 31), "0.000000", nil, nil, nil},
          {"halves and recovers", of.("100", 10) ++ ["50"] ++ of.("100", 20), "-0.500000", 21, 20,
           19},
          {"falls by 0.04 % and recovers", ["100", "99.96", "100"], "-0.000400", 2, 1, 0},
          {"falls by less than the scale", ["1000000", "999999.6", "999999.7"], "-0.000000", 2, 1,
           nil},
          {"falls by two thirds", of.("3", 10) ++ of.("1", 21), "-0.666667", 21, 20, nil},
          {"falls and stays", of.("100", 10) ++ of.("60", 21), "-0.400000", 21, 20, nil}
        ] do
      drawdown = PriceMetrics.compute(series(closes), @as_of).max_drawdown["30d"]

      assert_decimal_text(drawdown.value, value, name)

      assert {drawdown.peak_date, drawdown.trough_date, drawdown.recovery_date} ==
               {days_ago(peak), days_ago(trough), days_ago(recovery)},
             name
    end
  end

  # User story (ADR-0047 §5; found by the edge-case hunter in the Sprint 13
  # closing act):
  # As the agent reading a security whose quote sync broke two years ago,
  # I want the trailing-return figures to refuse rather than answer 0 %,
  # so that "nothing moved" and "nothing was recorded" are not the same
  # answer.
  #
  # Acceptance criteria:
  # - When the newest close predates the period's start, momentum refuses
  #   with `insufficient_data: true` instead of comparing a close with
  #   itself over a zero-day window.
  # - The windows anchored on `as_of` already refuse, and keep refusing.
  test "momentum refuses when the series does not reach forward into the period" do
    stale = series(List.duplicate("100", 400))
    two_years_on = Date.add(@as_of, 730)

    metrics = PriceMetrics.compute(stale, two_years_on)

    for label <- ~w(3m 6m 12m) do
      assert metrics.momentum[label].value == nil, label
      assert metrics.momentum[label].insufficient_data, label
    end

    assert metrics.distance_to_extremes.insufficient_data
    assert metrics.volatility["365d"].insufficient_data

    # The same series read at its own last day still answers.
    fresh = PriceMetrics.compute(stale, @as_of)
    refute fresh.momentum["3m"].insufficient_data
    refute fresh.momentum["12m"].insufficient_data
  end

  # User story (ADR-0047 §5, the engine's own "a stored close of 0 is not a
  # price"; found by the edge-case hunter):
  # As the agent reading a security whose history carries a bad row,
  # I want a close of zero or below to be skipped by EVERY metric,
  # so that one non-price cannot be the 52-week low in one figure and be
  # ignored in the next.
  #
  # Acceptance criteria:
  # - A zero close is not the extremes' low and does not produce a -100 %
  #   drawdown.
  # - Its absence is visible in the observation counts, not hidden.
  # - A series made entirely of non-prices refuses everything rather than
  #   answering a number with a null beside it.
  test "a close of zero or below is not a price and no metric reads one" do
    with_zero =
      series(List.duplicate("100", 200) ++ ["0"] ++ List.duplicate("100", 200))

    metrics = PriceMetrics.compute(with_zero, @as_of)

    assert_decimal(metrics.distance_to_extremes.low.close, "100")
    assert_decimal(metrics.distance_to_extremes.high.close, "100")
    assert_decimal(metrics.distance_to_extremes.distance_to_low_pct, "0")
    assert_decimal(metrics.max_drawdown["90d"].value, "0")
    # The 90-day slice is inclusive of both ends, and the non-price is far
    # outside it — 91 prices, none of them the zero.
    assert metrics.max_drawdown["90d"].observations == 91

    all_bad = PriceMetrics.compute(series(["0", "-5", "0"]), @as_of)

    assert all_bad.latest == nil
    assert all_bad.distance_to_extremes.insufficient_data
    assert all_bad.distance_to_extremes.distance_to_low_pct == nil
    assert all_bad.sma_50.value == nil
    assert all_bad.sma_50.insufficient_data
    assert all_bad.max_drawdown["30d"].insufficient_data
  end

  # User story (ADR-0047 §5 and §6, identity I5):
  # As the operator's agent,
  # I want a metric with too little history to say so instead of answering,
  # so that a thin series never produces a confident wrong number.
  #
  # Acceptance criteria:
  # - Below its stated minimum a metric is null, carries insufficient_data and
  #   still reports the observations it had, none at all included.
  # - The refusal names the window that was asked for: 30, 90 and 365 days
  #   back from the read day, and 364 for the 52-week range.
  test "I5: below its minimum a metric refuses with a gap marker and its observation count" do
    for {name, closes, count, returns} <- [
          {"ten closes", flat(10), 10, 9},
          {"no close", [], 0, 0}
        ] do
      metrics = PriceMetrics.compute(closes, @as_of)

      assert answer(name, metrics.sma_50) == {name, nil, count, true}
      assert answer(name, metrics.volatility["30d"]) == {name, nil, returns, true}
      # Of momentum's two closes only the latest can be there.
      assert answer(name, metrics.momentum["12m"]) == {name, nil, min(count, 1), true}
      assert metrics.momentum["12m"].window.start_date == Date.shift(@as_of, month: -12), name

      extremes = metrics.distance_to_extremes
      assert {name, extremes.high, extremes.observations} == {name, nil, count}
      assert extremes.insufficient_data, name
    end

    assert PriceMetrics.compute([], @as_of).latest == nil

    for {name, closes, count} <- [{"one close", flat(1), 1}, {"no close", [], 0}] do
      metrics = PriceMetrics.compute(closes, @as_of)

      for {period, asked_from} <- [
            {"30d", ~D[2026-08-20]},
            {"90d", ~D[2026-06-21]},
            {"365d", ~D[2025-09-19]}
          ] do
        asked = %{start_date: asked_from, end_date: @as_of}
        row = "#{name}, #{period}"

        assert answer(row, metrics.volatility[period]) == {row, nil, 0, true}
        assert {row, metrics.volatility[period].window} == {row, asked}

        assert answer(row, metrics.max_drawdown[period]) == {row, nil, count, true}
        assert {row, metrics.max_drawdown[period].window} == {row, asked}
      end

      assert {name, metrics.distance_to_extremes.window} ==
               {name, %{start_date: ~D[2025-09-20], end_date: @as_of}}
    end
  end

  # User story (ADR-0047 §5):
  # As the operator holding a thinly quoted security,
  # I want a day without a stored close to produce no return observation,
  # so that carrying a price forward never manufactures a calm 0 % day.
  #
  # Acceptance criteria:
  # - The return count is the number of consecutive stored closes minus one,
  #   not the number of calendar days in the window.
  test "a day with no stored close produces no return observation, never a zero" do
    dated =
      for offset <- Enum.to_list(30..10//-1) ++ Enum.to_list(4..0//-1) do
        %{date: Date.add(@as_of, -offset), close: Decimal.new("100")}
      end

    metrics = PriceMetrics.compute(dated, @as_of)

    # 26 stored closes in the window, so 25 returns — not the 30 a
    # carried-forward series would have produced.
    assert metrics.volatility["30d"].observations == 25
    assert metrics.max_drawdown["30d"].observations == 26
  end

  # User story (ADR-0047 §3, §4):
  # As the reviewer,
  # I want the annualized volatility of a series with known daily returns to
  # equal the population standard deviation times the square root of 252,
  # so that the annualization factor and the estimator are both pinned.
  #
  # Acceptance criteria:
  # - Returns alternating +0.25 and -0.2 (a series oscillating between 80 and
  #   100) give the stated figure at scale 6.
  test "volatility is the population standard deviation of simple daily returns, annualized by √252" do
    closes = for i <- 0..30, do: if(rem(i, 2) == 0, do: "80", else: "100")
    metrics = PriceMetrics.compute(series(closes), @as_of)

    # 30 returns alternating +0.25 and -0.2 (15 each). mean = 0.025; every
    # deviation is ±0.225, so the population variance is exactly 0.050625 and
    # σ exactly 0.225. Annualized: √(0.050625 × 252) = 3.571764 at scale 6.
    assert_decimal(metrics.volatility["30d"].value, "3.571764")
    assert metrics.volatility["30d"].observations == 30
  end

  # User story (ADR-0047 §3):
  # As the operator,
  # I want the momentum figures to differ the two closes that bound the period
  # and to name both dates,
  # so that a trailing return can be checked against the series it came from.
  #
  # Acceptance criteria:
  # - A series that rises from 100 to 125 over the period reports 0.25.
  # - The window names the two closes that were differenced.
  test "momentum is the trailing return between the two closes that bound the period" do
    start_date = Date.shift(@as_of, month: -3)
    days = Date.diff(@as_of, start_date)

    closes =
      for i <- 0..days do
        if i == 0, do: "100", else: "125"
      end

    metrics = PriceMetrics.compute(series(closes), @as_of)

    assert_decimal(metrics.momentum["3m"].value, "0.25")
    assert metrics.momentum["3m"].window.start_date == start_date
    assert metrics.momentum["3m"].window.end_date == @as_of
  end

  # User story (ADR-0047 §3):
  # As the operator,
  # I want the 52-week high and low with their dates and the latest close's
  # distance to each,
  # so that I can see where the price stands inside its own year.
  #
  # Acceptance criteria:
  # - High, low and both distances are reported with the dates they fell on.
  # - The closes must reach back the whole 52 weeks: 365 daily closes do, and
  #   without the oldest of them the range is refused.
  test "distance_to_extremes reports the 52-week high and low with their dates" do
    points = series(List.duplicate("100", 363) ++ ["200"] ++ ["150"])

    extremes = PriceMetrics.compute(points, @as_of).distance_to_extremes
    assert_decimal(extremes.high.close, "200")
    assert extremes.high.date == Date.add(@as_of, -1)
    assert_decimal(extremes.low.close, "100")
    assert extremes.low.date == Date.add(@as_of, -364)
    assert_decimal(extremes.distance_to_high_pct, "-0.25")
    assert_decimal(extremes.distance_to_low_pct, "0.5")

    assert %{high: nil, low: nil, insufficient_data: true, observations: 364} =
             PriceMetrics.compute(tl(points), @as_of).distance_to_extremes
  end

  # Acceptance criteria (ADR-0047 §3):
  # - The latest close is the newest one on or before as_of; a close dated
  #   after as_of is not read.
  test "the latest close is the newest one on or before as_of" do
    metrics = PriceMetrics.compute(series(["100", "110", "120"], Date.add(@as_of, 5)), @as_of)

    assert metrics.latest == nil

    metrics = PriceMetrics.compute(series(["100", "110", "120"], @as_of), @as_of)
    assert_decimal(metrics.latest.close, "120")
    assert metrics.latest.date == @as_of
  end

  # User story (#838, ADR-0047 §6 as amended 2026-09-19):
  # As the operator's agent comparing two metric payloads,
  # I want every metric to say what it needed as well as what it had,
  # so that I can find the threshold without knowing whether it computed.
  #
  # Acceptance criteria:
  # - `required` rides every metric in both states and carries §5's minimum:
  #   n for sma_n, 20 for volatility, 2 for max_drawdown and momentum, 1 for
  #   distance_to_extremes.
  # - A refused sma_n renders `window: nil` — its span is an output.
  test "#838: every metric carries `required` whether it computed or refused" do
    rich = PriceMetrics.compute(flat(400), @as_of)
    thin = PriceMetrics.compute(flat(3), @as_of)

    for metrics <- [rich, thin] do
      assert metrics.sma_50.required == 50
      assert metrics.sma_200.required == 200

      for window <- ~w(30d 90d 365d) do
        assert metrics.volatility[window].required == 20
        assert metrics.max_drawdown[window].required == 2
      end

      for period <- ~w(3m 6m 12m), do: assert(metrics.momentum[period].required == 2)
      assert metrics.distance_to_extremes.required == 1
    end

    assert thin.sma_50.insufficient_data
    assert thin.sma_50.window == nil
    refute rich.volatility["30d"].insufficient_data
    assert thin.volatility["30d"].insufficient_data
  end

  # User story (ADR-0047 §5):
  # As the operator watching a new security's history grow,
  # I want each metric from the very day it has its stated minimum, and no
  # day earlier,
  # so that a figure never stands beside too few closes, nor a refusal beside
  # enough of them.
  #
  # Acceptance criteria:
  # - n closes compute sma_n, 21 closes (20 returns) a volatility, 2 closes a
  #   maximum drawdown.
  # - One close fewer refuses.
  test "a metric computes from exactly its minimum of observations on" do
    for {name, closes, observations, metric} <- [
          {"sma_50", 50, 50, & &1.sma_50},
          {"sma_200", 200, 200, & &1.sma_200},
          {"volatility", 21, 20, & &1.volatility["30d"]},
          {"max_drawdown", 2, 2, & &1.max_drawdown["30d"]}
        ] do
      enough = metric.(PriceMetrics.compute(flat(closes), @as_of))
      assert {name, enough.observations, enough.required} == {name, observations, observations}
      refute enough.insufficient_data, name
      assert is_struct(enough.value, Decimal), name

      one_fewer = metric.(PriceMetrics.compute(flat(closes - 1), @as_of))
      assert answer(name, one_fewer) == {name, nil, observations - 1, true}
    end
  end

  # User story (S40 S2, #1529, R-025; ADR-0047, amendment of 2026-12-12,
  # point 2):
  # As the operator reading a security's chart on any range,
  # I want its moving averages computed over the stored history by the rule
  # of the `sma_n` figure,
  # so that a 6M chart draws its 200-day average and the line ends at the
  # figure the grid under it states.
  #
  # Acceptance criteria:
  # - The SMA of window n on day D is the mean of the n newest closes up to
  #   D, in decimals at scale 6; a day with fewer than n closes before it
  #   has no point, so the series starts on the n-th close.
  # - The series' last point is the `sma_n` value `compute/2` answers.
  # - The series reads what `compute/2` reads: closes after `as_of` and
  #   closes of zero or below are not read, and the input's order is not
  #   assumed.
  # - Fewer than n closes answer no point at all.
  test "S2: the SMA series of a window follows the rule of its sma_n figure" do
    closes = for i <- 0..259, do: Integer.to_string(100 + rem(i * 37, 53))
    points = series(closes)

    for n <- [3, 50, 200] do
      sma_series = PriceMetrics.sma_series(Enum.shuffle(points), n, @as_of)

      assert length(sma_series) == length(points) - n + 1
      assert hd(sma_series).date == Enum.at(points, n - 1).date
      assert List.last(sma_series).date == @as_of

      for {point, offset} <- Enum.with_index(sma_series) do
        window = Enum.slice(points, offset, n)
        sum = window |> Enum.map(& &1.close) |> Enum.reduce(&Decimal.add/2)
        expected = sum |> Decimal.div(Decimal.new(n)) |> Decimal.round(6)

        assert point.date == List.last(window).date
        assert Decimal.equal?(point.value, expected)
      end
    end

    metrics = PriceMetrics.compute(points, @as_of)

    for {n, figure} <- [{50, metrics.sma_50}, {200, metrics.sma_200}] do
      last = points |> PriceMetrics.sma_series(n, @as_of) |> List.last()
      assert Decimal.to_string(last.value, :normal) == Decimal.to_string(figure.value, :normal)
    end
  end

  test "S2: the SMA series reads only what compute/2 reads, and nothing below n closes" do
    later = %{date: Date.add(@as_of, 1), close: Decimal.new("999")}
    zero = %{date: Date.add(@as_of, -1), close: Decimal.new("0")}
    points = series(["10", "20", "30", "40"]) |> List.replace_at(2, zero)

    assert [first, last] = PriceMetrics.sma_series([later | points], 2, @as_of)

    # The zero close is not a price: 10 and 20, then 20 and 40.
    assert first.date == Date.add(@as_of, -2)
    assert_decimal(first.value, "15")
    assert last.date == @as_of
    assert_decimal(last.value, "30")
    assert PriceMetrics.closes_read([later | points], @as_of) == 3

    assert PriceMetrics.sma_series(flat(49), 50, @as_of) == []
    assert PriceMetrics.sma_series([], 50, @as_of) == []
  end
end
