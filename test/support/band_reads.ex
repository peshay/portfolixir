defmodule Portfolixir.BandReads do
  @moduledoc """
  What the tests of the stacked chart's bands read off an answer of
  `Portfolixir.Portfolios.Performance.Bands`.
  """

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Portfolios.Performance.Bands

  @zero Decimal.new("0")

  @doc "The bands of `world`'s portfolio: the year to 2026-06-30 unless `opts` say otherwise."
  def bands!(world, opts) do
    year_to_date = [period: "ytd", today: ~D[2026-06-30]]
    {:ok, result} = Bands.for_portfolio(world.portfolio.id, Keyword.merge(year_to_date, opts))
    result
  end

  @doc "The band called `name`, or `nil`."
  def band(result, name), do: Enum.find(result.bands, &(&1.name == name))

  @doc ~S'What each band is worth on `date`, by name and exact: `%{"Alpha" => "1000"}`.'
  def worth_on(result, date) do
    index = Enum.find_index(result.dates, &(&1 == date))
    Map.new(result.bands, &{&1.name, digits(Enum.at(&1.values, index))})
  end

  @doc """
  The days on which the bands do not add up to `values`, one value a day,
  as `{date, units}`: `units` says how far off they are, counted in the
  34th significant digit of the day's value. `[]` when every day is exact.
  """
  def gaps(result, values) do
    sums = result.bands |> Enum.map(& &1.values) |> Enum.zip_with(&sum/1)

    for {date, sum, value} <- Enum.zip([result.dates, sums, values]),
        gap = sum |> Decimal.sub(value) |> Decimal.abs(),
        Decimal.gt?(gap, @zero),
        do: {date, gap |> Decimal.div(last_unit(value)) |> digits()}
  end

  defp sum(terms), do: Enum.reduce(terms, @zero, &Decimal.add/2)

  # One unit in the 34th significant digit of `value`.
  defp last_unit(value) do
    value = Decimal.normalize(value)
    digits = value.coef |> Integer.digits() |> length()
    Decimal.new(1, 1, value.exp + digits - 1 - 33)
  end
end
