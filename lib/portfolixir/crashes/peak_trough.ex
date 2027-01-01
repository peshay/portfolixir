defmodule Portfolixir.Crashes.PeakTrough do
  @moduledoc """
  The crash detection rule `peak_trough_v1` (ADR-0058 §2): a pure function
  of one close series, no Repo, no clock, no config. The caller hands it the
  crash benchmark's closes in its own currency and the current display basis
  (`Portfolixir.Catalog.Quotes.adjust_rows/2`, so a split is not a fall).

  The walk, over the positive closes in date order (a close of zero or below
  is no price and is skipped; a day without a close is skipped, never
  interpolated):

    1. Keep the **running peak**, the highest close so far; among equal
       highs the **latest**, so the decline starts on the last day at the
       high.
    2. A window **opens** on the first close for which
       `(peak − close) / peak ≥ 0.05`, compared exactly: as
       `(peak − close) × 20 ≥ peak`, a `Decimal` product with no division
       and no rounding before the comparison. Its `start` is the peak's date.
       A close read across a split is the fraction `stored × q / p`
       (`Portfolixir.Catalog.QuoteAdjustment.exact_close/1`), and every
       comparison cross-multiplies the fractions, so a ratio that does not
       terminate (3:1) is never rounded before it is compared.
    3. Its **trough** is the lowest close after `start` and before the
       series first closes at or above the peak again; among equal lows the
       **earliest**.
    4. It **closes** on the first close at or above the peak
       (`recovered_on`), and the walk continues with that close as the new
       running peak, so windows never overlap.
    5. A window not recovered by the last close is **ongoing**:
       `provisional: true`, its trough the lowest close so far.
    6. Its **depth** (the amendment of 2027-01-01, J1) is `:crash` when its
       trough lies at least 10 % below the peak, compared as exactly
       (`× 10`), else `:dip`. `detect/2` answers the windows from the depth
       the caller names, the crashes alone unless it names the dips.

  A window's start is the peak and its end the recovery, so neither depends
  on a threshold: the crashes are the same windows whether the dips are
  answered beside them or not, and a dip that falls on becomes a crash under
  the same start.

  A decline in several legs with no recovery in between is one window.
  Each window names `max_gap_days`, the longest span in calendar days
  between two consecutive closes the walk read from `start` to its recovery
  (or to the last close while it is ongoing), so a window drawn over a stale
  stretch reads as such (§7.8). Its `decline` is `trough / peak − 1`, the
  one division of the two exact fractions, at `Decimal`'s working
  precision; `peak_close` and `trough_close` are the display closes. An
  ongoing window also names `last_decline`, the same of the series' last
  close (Sprint 44 C1), so a fall almost made up does not read as if it
  stood at its low; a recovered one has none.

  Order: the series is sorted by date before the walk, so any read order of
  the same closes gives the same windows (§7.1); a series holds one close
  per date, as the quote table stores them.
  """

  alias Portfolixir.Catalog.QuoteAdjustment

  @rule "peak_trough_v1"
  @thresholds %{crash: "0.10", dip: "0.05"}
  # (peak − close) / peak ≥ 1/n  ⇔  (peak − close) × n ≥ peak, for peak > 0.
  @inverses %{crash: Decimal.new(10), dip: Decimal.new(20)}

  @typedoc "How deep a window's fall is: a crash from 10 %, a dip from 5 % to under 10 %."
  @type depth :: :crash | :dip

  @typedoc """
  One close: its date and display close; an adjusted row's `stored_close`
  and `display_ratio` (`Portfolixir.Catalog.Quotes.adjust_rows/2`) make it
  exact across a split, and a point without them is exact as given.
  """
  @type point :: %{required(:date) => Date.t(), required(:close) => Decimal.t()}

  @type window :: %{
          start: Date.t(),
          peak_close: Decimal.t(),
          trough: Date.t(),
          trough_close: Decimal.t(),
          decline: Decimal.t(),
          last_decline: Decimal.t() | nil,
          depth: depth(),
          recovered_on: Date.t() | nil,
          provisional: boolean(),
          max_gap_days: pos_integer()
        }

  @doc "The rule's name, as the computation basis states it."
  @spec rule() :: String.t()
  def rule, do: @rule

  @doc """
  The fixed threshold of a depth (ADR-0058 §2; the amendment of 2027-01-01,
  J1), as the computation basis states it.
  """
  @spec threshold(depth()) :: String.t()
  def threshold(depth \\ :crash), do: Map.fetch!(@thresholds, depth)

  @doc "A detected window's key: `d:<benchmark_security_id>:<start>` (ADR-0058 §2)."
  @spec key(pos_integer(), Date.t()) :: String.t()
  def key(benchmark_security_id, %Date{} = start) when is_integer(benchmark_security_id),
    do: "d:#{benchmark_security_id}:#{Date.to_iso8601(start)}"

  @doc """
  The windows `points` hold, oldest first. `points` is a list of
  `%{date, close}` in any order, with `stored_close` and `display_ratio`
  when read across a split; other keys are ignored. `min_depth` is the least
  depth answered: `:crash`, the default, or `:dip` for the dips too.
  """
  @spec detect([point()], depth()) :: [window()]
  def detect(points, min_depth \\ :crash) when is_list(points) and min_depth in [:crash, :dip] do
    windows = falls(points)

    if min_depth == :crash, do: Enum.filter(windows, &(&1.depth == :crash)), else: windows
  end

  @doc """
  How far the last of `points` is below the highest of them, `close / high − 1`
  over the exact fractions as `last_decline` is, whether a window runs or not:
  zero on the day of a high, `nil` without a close. `points` is as for
  `detect/2`.
  """
  @spec below_high([point()]) :: Decimal.t() | nil
  def below_high(points) when is_list(points) do
    case closes(points) do
      [] ->
        nil

      closes ->
        high = Enum.reduce(closes, &if(at_or_above?(&1, &2), do: &1, else: &2))
        closes |> List.last() |> decline(high)
    end
  end

  defp falls(points), do: points |> closes() |> walk()

  # The closes that are prices, in date order, each with its exact fraction.
  defp closes(points) do
    points
    |> Enum.filter(&positive?(&1.close))
    |> Enum.map(&%{date: &1.date, close: &1.close, exact: QuoteAdjustment.exact_close(&1)})
    |> Enum.sort_by(& &1.date, Date)
  end

  defp walk([]), do: []
  defp walk([first | rest]), do: watch(rest, %{peak: first, last: first, gap: 0}, [])

  # No window open: the running peak moves up, or on an equal close to the
  # later day; a close 5 % or more below it opens a window. The longest gap
  # since the peak is kept, because a window's span starts at its peak.
  defp watch([], _state, windows), do: Enum.reverse(windows)

  defp watch([close | rest], %{peak: peak} = state, windows) do
    cond do
      at_or_above?(close, peak) ->
        watch(rest, %{peak: close, last: close, gap: 0}, windows)

      at_least?(:dip, peak, close) ->
        fall(rest, Map.put(step(state, close), :trough, close), windows)

      true ->
        watch(rest, step(state, close), windows)
    end
  end

  # A window open: a close at or above the peak recovers it and becomes the
  # running peak; a strictly lower close is the new trough, so the earliest
  # of equal lows stays.
  defp fall([], open, windows), do: Enum.reverse([window(open, nil) | windows])

  defp fall([close | rest], open, windows) do
    open = step(open, close)

    cond do
      at_or_above?(close, open.peak) ->
        watch(rest, %{peak: close, last: close, gap: 0}, [window(open, close.date) | windows])

      compare(close, open.trough) == :lt ->
        fall(rest, %{open | trough: close}, windows)

      true ->
        fall(rest, open, windows)
    end
  end

  defp step(state, close),
    do: %{state | last: close, gap: max(state.gap, Date.diff(close.date, state.last.date))}

  defp window(open, recovered_on) do
    %{peak: peak, trough: trough} = open

    %{
      start: peak.date,
      peak_close: peak.close,
      trough: trough.date,
      trough_close: trough.close,
      decline: decline(trough, peak),
      last_decline: if(is_nil(recovered_on), do: decline(open.last, peak)),
      depth: if(at_least?(:crash, peak, trough), do: :crash, else: :dip),
      recovered_on: recovered_on,
      provisional: is_nil(recovered_on),
      max_gap_days: open.gap
    }
  end

  defp at_or_above?(close, peak), do: compare(close, peak) != :lt

  # a/b against c/d, b and d positive integers: a·d against c·b, exact.
  defp compare(%{exact: {a, b}}, %{exact: {c, d}}),
    do: Decimal.compare(Decimal.mult(a, d), Decimal.mult(c, b))

  # (peak − close) × n ≥ peak over the fractions a/b (peak) and c/d
  # (close), both sides multiplied by b·d: (a·d − c·b) × n ≥ a·d.
  defp at_least?(depth, %{exact: {a, b}}, %{exact: {c, d}}) do
    peak = Decimal.mult(a, d)

    peak
    |> Decimal.sub(Decimal.mult(c, b))
    |> Decimal.mult(Map.fetch!(@inverses, depth))
    |> Decimal.compare(peak) != :lt
  end

  # trough / peak − 1 = (c·b) / (a·d) − 1, for the last close too: the one
  # division.
  defp decline(%{exact: {c, d}}, %{exact: {a, b}}) do
    Decimal.mult(c, b)
    |> Decimal.div(Decimal.mult(a, d))
    |> Decimal.sub(1)
  end

  defp positive?(%Decimal{} = close), do: Decimal.compare(close, 0) == :gt
  defp positive?(_not_a_decimal), do: false
end
