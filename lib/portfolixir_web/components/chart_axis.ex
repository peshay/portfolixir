defmodule PortfolixirWeb.Components.ChartAxis do
  @moduledoc """
  The axis that starts at 0: the stacked chart's range and its round steps
  (Sprint 28 D2), shared with the line chart's „ab 0“ (I43, Sprint 30 W1;
  board `ux-design-2026-11-15-sprint30/01-axis-start` ③ and ④), so the
  Total line at „ab 0“ is drawn on the very axis the stack at „Kategorien“
  is drawn on and meets its top edge day by day.

  Floats here are coordinates only, never stored.
  """

  @doc """
  The range of an axis that starts at 0: from 0, or the lowest value where
  it lies below 0, to the highest value, or 0, plus a twentieth of the
  span; a flat range at its floor spans one unit. `{lo, hi}`.
  """
  @spec zero_range(float(), float()) :: {float(), float()}
  def zero_range(lowest, highest) do
    lo = min(lowest, 0.0)
    top = max(highest, 0.0)
    hi = if top == lo, do: lo + 1.0, else: top + (top - lo) * 0.05
    {lo, hi}
  end

  @doc """
  The ticks in round steps (D2): the multiples of a round step in the
  axis's own unit that lie between `lo` and `hi`, 0 among them whenever
  the range reaches below zero, about five of them. `unit` is one unit of
  the axis (`{unit, min_step}`: the size of one unit and the smallest step
  in units). `{tick values, step in the unit}`.
  """
  @spec round_ticks(float(), float(), {float(), float()}) :: {[float()], float()}
  def round_ticks(lo, hi, {unit, min_step}) do
    step = max(round_step((hi - lo) / unit / 5), min_step)
    first = Float.ceil(lo / unit / step - 1.0e-9)
    last = Float.floor(hi / unit / step + 1.0e-9)
    ticks = for k <- trunc(first)..trunc(last)//1, do: k * step * unit
    {ticks, step}
  end

  @doc """
  The floor of an axis whose range reaches below zero (#1366, board
  `ux-design-2026-11-15-sprint30/02-wealth-polish` ③): the next multiple at
  or below `lo` of the step `round_ticks/3` takes for the data's range, in
  each of `units` (the money's and the privacy mode's percent), the lowest
  of them, so the lowest value sits on a labelled tick or above one in
  either unit, however shallow the dip, and the range, so the picture, is
  the same in both. A range from 0 up keeps its floor.
  """
  @spec floor_below_zero(float(), float(), [{float(), float()}]) :: float()
  def floor_below_zero(lo, _hi, _units) when lo >= 0, do: lo

  def floor_below_zero(lo, hi, units) do
    units
    |> Enum.map(fn {unit, _min_step} = one ->
      {_ticks, step} = round_ticks(lo, hi, one)
      Float.floor(lo / unit / step + 1.0e-9) * step * unit
    end)
    |> Enum.min()
  end

  @doc """
  The ticks at a given `step` (in the unit) between `lo` and `hi`: the
  step the data's range asked for, on a range `floor_below_zero/3` widened.
  """
  @spec ticks(float(), float(), {float(), float()}, float()) :: [float()]
  def ticks(lo, hi, {unit, _min_step}, step) do
    first = Float.ceil(lo / unit / step - 1.0e-9)
    last = Float.floor(hi / unit / step + 1.0e-9)
    for k <- trunc(first)..trunc(last)//1, do: k * step * unit
  end

  @doc """
  A plot's value axis in round steps (the chart language's rule 4; Sprint
  38 K1): `{lo, hi, {ticks, step}}`, the range widened to the multiples of
  the step at or around `lowest` and `highest`, so the lowest and the
  highest hairline are the plot's foot and top, and about `count` steps
  between them. With `from_zero: true` the range reaches 0. `min_step`
  (default 0.01) is the finest step the axis prints in its unit (a cent;
  for a fraction shown in percent, 0.0001), so no two hairlines read
  alike. A flat range spans one step around its value: a twentieth of the
  value, or a hundred `min_step` at 0 (1 for money, 1 % for percent).
  Floats here are coordinates only, never stored.
  """
  @spec plot_ticks(number(), number(), keyword()) :: {float(), float(), {[float()], float()}}
  def plot_ticks(lowest, highest, opts \\ []) do
    count = Keyword.get(opts, :count, 4)
    min_step = Keyword.get(opts, :min_step, 0.01)
    {lowest, highest} = {lowest / 1, highest / 1}

    {lowest, highest} =
      if Keyword.get(opts, :from_zero, false),
        do: {min(lowest, 0.0), max(highest, 0.0)},
        else: {lowest, highest}

    {lowest, highest} =
      if highest == lowest do
        half = if lowest == 0.0, do: 100 * min_step, else: abs(lowest) / 20
        {lowest - half, highest + half}
      else
        {lowest, highest}
      end

    step = max(round_step((highest - lowest) / count), min_step)
    lo = Float.floor(lowest / step + 1.0e-9) * step
    hi = Float.ceil(highest / step - 1.0e-9) * step
    ticks = for k <- round(lo / step)..round(hi / step)//1, do: k * step
    {lo, hi, {ticks, step}}
  end

  @doc """
  A plot's value axis on a logarithmic scale (rule 4 on a log axis; Sprint
  38 K5, „Bitcoin-Zyklus“): `{lo, hi, {ticks, step}}`. The range is the
  values' own, widened by a twentieth of its span in logarithms on each
  side, so the lowest and the highest value stand inside the plot. The
  ticks are round values inside it: the powers of ten, or with them three
  times each, or two and five times each, whichever set gives the number
  closest to `count` with at least two (the sparser on a tie); every other
  power of ten where they alone are more than two past `count`. A range
  narrower than that takes round linear steps (`round_step/1`), as a
  linear axis would. `step` is the place of the smallest tick, or the
  linear step, for the ticks' decimal places (`places/1`). A flat range
  spans a factor of 1.5 around its value. `foot` widens it below its lowest
  value to that share of the axis, for a name that stands there. Positive
  values only; floats here are coordinates only, never stored.
  """
  @spec plot_log_ticks(number(), number(), keyword()) ::
          {float(), float(), {[float()], float()}}
  def plot_log_ticks(lowest, highest, opts \\ []) do
    count = Keyword.get(opts, :count, 4)
    {lowest, highest} = {lowest / 1, highest / 1}

    {lowest, highest} =
      if highest == lowest, do: {lowest / 1.5, highest * 1.5}, else: {lowest, highest}

    {l0, l1} = {:math.log10(lowest), :math.log10(highest)}
    pad = (l1 - l0) / 20

    # Of an axis of 1, `foot` under the lowest value leaves the rest to the
    # values and the room over them.
    under =
      case opts[:foot] do
        nil -> pad
        foot -> max(pad, (l1 - l0 + pad) * foot / (1 - foot))
      end

    {lo, hi} = {:math.pow(10, l0 - under), :math.pow(10, l1 + pad)}
    {lo, hi, log_ticks(lo, hi, count)}
  end

  # The round values of a log axis between `lo` and `hi`, as
  # `plot_log_ticks/3` says.
  defp log_ticks(lo, hi, count) do
    decades = trunc(Float.floor(:math.log10(lo)))..trunc(Float.ceil(:math.log10(hi)))//1

    sets =
      for mantissas <- [[1], [1, 3], [1, 2, 5]],
          ticks = in_range(decades, mantissas, lo, hi),
          length(ticks) >= 2,
          do: {mantissas, ticks}

    case Enum.min_by(sets, fn {_m, ticks} -> abs(length(ticks) - count) end, fn -> nil end) do
      nil ->
        step = round_step((hi - lo) / count)
        {ticks(lo, hi, {1.0, step}, step), step}

      {[1], ticks} ->
        ticks = thin_decades(ticks, count)
        {ticks, place(hd(ticks))}

      {_mantissas, ticks} ->
        {ticks, place(hd(ticks))}
    end
  end

  defp in_range(decades, mantissas, lo, hi) do
    for decade <- decades,
        mantissa <- mantissas,
        value = mantissa * :math.pow(10, decade),
        value >= lo * (1 - 1.0e-9) and value <= hi * (1 + 1.0e-9),
        do: value
  end

  # Powers of ten alone, more than two past `count`: every other one, from
  # the first.
  defp thin_decades(ticks, count) when length(ticks) > count + 2,
    do: ticks |> Enum.take_every(2) |> thin_decades(count)

  defp thin_decades(ticks, _count), do: ticks

  # The power of ten a tick's leading digit stands at.
  defp place(value), do: :math.pow(10, Float.floor(:math.log10(value) + 1.0e-9))

  @doc """
  The smallest round step, 1, 2, 2.5 or 5 times a power of ten, at least
  `raw`.
  """
  @spec round_step(float()) :: float()
  def round_step(raw) do
    magnitude = :math.pow(10, Float.floor(:math.log10(raw)))
    Enum.find([1, 2, 2.5, 5, 10], &(&1 * magnitude >= raw)) * magnitude
  end

  @doc "The decimal places a tick of `step` prints: none for whole steps."
  @spec places(number()) :: 0 | 1 | 2
  def places(step) do
    cond do
      step >= 1 and Float.round(step * 1.0) == step -> 0
      Float.round(step * 10.0) == step * 10 -> 1
      true -> 2
    end
  end
end
