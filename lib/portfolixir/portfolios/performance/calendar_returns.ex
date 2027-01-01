defmodule Portfolixir.Portfolios.Performance.CalendarReturns do
  @moduledoc """
  The return and the money result of each calendar month and year (ADR-0063
  §1), cut out of the daily walk `Portfolixir.Portfolios.Performance` already
  made: no walk and no query of its own, so the grid of months and the chart
  cannot disagree.

  A month is measured from the close before its first day to the close of its
  last one. Its `return` chains `Performance.return_factor/2` over its days;
  its `result` is the value at its end less the value at its start less the net
  of what was paid in and out. A year chains the same days, which makes its
  return the product of its months and the return `Performance.summarise/2`
  answers for `{:year, year}`, and sums their results.

  What the walk cannot answer stays `nil`, never 0:

    * a month in which the scope held nothing is a gap, and so is one outside
      the walk; the year's product passes over it;
    * a month in which no day had a return base although something stood in the
      books (an overdraft) has a result and no return.

  The grid starts on the first day on which the scope held anything. A view's
  walk starts with its portfolio's first booking, which may lie years before
  the view's first one. A month of which the walk has fewer days than the
  calendar, the first and the running one, carries them as `partial`.
  """

  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Performance

  @zero Decimal.new("0")
  @one Decimal.new("1")
  @gap %{return: nil, result: nil, partial: nil}

  @type month :: %{
          return: Decimal.t() | nil,
          result: Decimal.t() | nil,
          partial: %{days: pos_integer(), days_in_month: 28..31} | nil
        }
  @type year :: %{
          year: integer(),
          return: Decimal.t() | nil,
          result: Decimal.t() | nil,
          months: %{(1..12) => month()}
        }
  @type t :: %{
          start_date: Date.t() | nil,
          end_date: Date.t(),
          years: [year()],
          computation_basis: map()
        }

  @doc """
  The years of an `analysis/2` or `view_analysis/2` result, the newest first,
  each with its twelve months: the whole history, whatever period is read
  beside it. Pure.
  """
  @spec of(map()) :: t()
  def of(%{daily: daily, today: today}) do
    days = daily |> measured() |> Enum.drop_while(&(not &1.held?))
    start = if day = List.first(days), do: day.date

    %{
      start_date: start,
      end_date: today,
      years: days |> Enum.chunk_by(& &1.date.year) |> Enum.map(&year/1) |> Enum.reverse(),
      computation_basis: computation_basis(start, today)
    }
  end

  # Each day with what the months and the year are chained from: its return
  # factor, `:no_return` where it has no base, and its result.
  defp measured(daily) do
    {days, _close} =
      Enum.map_reduce(daily, @zero, fn point, open ->
        factor = Performance.return_factor(point, open)
        nothing? = Enum.all?([open, point.value, point.flow], &Decimal.equal?(&1, @zero))

        day = %{
          date: point.date,
          factor: factor,
          result: point.value |> Decimal.sub(open) |> Decimal.sub(point.flow),
          held?: factor != :no_return or not nothing?
        }

        {day, point.value}
      end)

    days
  end

  defp year([first | _] = days) do
    months =
      days
      |> Enum.chunk_by(& &1.date.month)
      |> Map.new(fn [day | _] = of_month -> {day.date.month, month(of_month)} end)

    %{
      year: first.date.year,
      return: chained(days),
      result: result(days),
      months: Map.new(1..12, &{&1, Map.get(months, &1, @gap)})
    }
  end

  defp month([first | _] = days) do
    days_in_month = Date.days_in_month(first.date)
    walked = length(days)

    if Enum.any?(days, & &1.held?) do
      %{
        return: chained(days),
        result: result(days),
        partial: if(walked < days_in_month, do: %{days: walked, days_in_month: days_in_month})
      }
    else
      @gap
    end
  end

  defp chained(days) do
    case for(%{factor: {:ok, factor}} <- days, do: factor) do
      [] -> nil
      factors -> factors |> Enum.reduce(@one, &Decimal.mult(&2, &1)) |> Decimal.sub(@one)
    end
  end

  defp result(days) do
    if Enum.any?(days, & &1.held?),
      do: Enum.reduce(days, @zero, &Decimal.add(&2, &1.result))
  end

  # AGENTS.md's analytics rule: the basis stands in the payload.
  defp computation_basis(start, today) do
    %{
      input_series:
        "the daily walk of the performance beside it: the same values, flows, prices and " <>
          "EUR-hub rates, converted on each day at that day's rate (ADR-0010)",
      window: %{start_date: start, end_date: today},
      window_rule:
        "the whole history, whatever period the performance was asked for: from the first " <>
          "day on which the scope held anything to today",
      time_zone: Clock.zone(),
      reference: nil,
      gaps:
        "return and result are null for a month in which the scope held nothing and for a " <>
          "month before start_date or after end_date; the year's product and sum pass over " <>
          "them. A month in which no day had anything invested to measure against (an " <>
          "overdraft) has a result and a null return. What is held in a currency without " <>
          "an exchange rate counts zero until its first rate, which enters the result and " <>
          "no return",
      assumptions:
        "a month runs from the close before its first day to the close of its last; its " <>
          "return chains the daily time-weighted returns, its result is end value less " <>
          "start value less net external flows, so money paid in or out moves neither; a " <>
          "year's return is the product of its months, never their sum, and equals the " <>
          "ttwror of the same year; a year's result is the sum of its months; partial " <>
          "names the days the walk has of a month it covers in part, the first and the " <>
          "running one; a day is the calendar day where the instance runs (time_zone), " <>
          "not the day in UTC"
    }
  end
end
