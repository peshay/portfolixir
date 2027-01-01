defmodule Portfolixir.Portfolios.Performance.WindowSeries do
  @moduledoc """
  The stored closes, splits and rates several securities need over a span,
  read once, so that `Portfolixir.Portfolios.Performance.WindowReturn`
  measures many windows of many securities without a query for each (ADR-0058,
  amendment of 2027-01-01, J3).

  `map/4` walks the securities one after the other, each with its closes in the
  current display basis (ADR-0028 §2). The split events and the EUR-hub rates
  are read once, the closes for twenty securities at a time: years of closes of
  every security in the memory of one process would pass its cap
  (`Portfolixir.HeapCap`) in a large depot. `WindowReturn`'s functions take the result as their source and look closes
  and rates up in it by the same rules they query by: the last positive close
  on or before a date within its staleness bound, and the most recent rate on
  or before a close's own date.

  The span is the caller's promise: a window measured from it lies inside it,
  its start at least `WindowReturn.staleness_days/0` after the span's first
  day. A close before the span is not in the series, and would read as none.
  """

  alias Portfolixir.Catalog.QuoteAdjustment
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Fx

  # How many securities' closes are in memory at once.
  @at_a_time 20

  @enforce_keys [:security_id, :closes, :by_date, :rates]
  defstruct [:security_id, :closes, :by_date, :rates]

  @typedoc """
  One security's series: its positive closes in the display basis, oldest
  first and by their date, and the hub rates of its currency, oldest first.
  """
  @type t :: %__MODULE__{
          security_id: integer(),
          closes: [map()],
          by_date: %{Date.t() => map()},
          rates: tuple()
        }

  @doc """
  What `fun` answers for each of `securities` with its series from `from` to
  `to`, in their order.
  """
  @spec map([Security.t()], Date.t(), Date.t(), (Security.t(), t() -> answer)) :: [answer]
        when answer: term()
  def map(securities, %Date{} = from, %Date{} = to, fun)
      when is_list(securities) and is_function(fun, 2) do
    splits = securities |> Enum.map(& &1.id) |> Quotes.split_events_by_security()
    rates = securities |> Enum.map(& &1.currency_code) |> Fx.hub_series(from, to)

    securities
    |> Enum.chunk_every(@at_a_time)
    |> Enum.flat_map(fn some ->
      closes = some |> Enum.map(& &1.id) |> Quotes.positive_ranges(from, to)

      Enum.map(some, fn %Security{id: id} = security ->
        adjusted =
          closes
          |> Map.get(id, [])
          |> QuoteAdjustment.adjust_series(Map.get(splits, id, []), security)

        fun.(security, %__MODULE__{
          security_id: id,
          closes: adjusted,
          by_date: Map.new(adjusted, &{&1.date, &1}),
          rates: rates |> Map.get(security.currency_code, []) |> List.to_tuple()
        })
      end)
    end)
  end

  @doc """
  The last close on or before `on` and at most `staleness` calendar days
  before it, or nil.
  """
  @spec standing(t(), Date.t(), non_neg_integer()) :: map() | nil
  def standing(%__MODULE__{by_date: by_date}, %Date{} = on, staleness),
    do: Enum.find_value(0..staleness, &Map.get(by_date, Date.add(on, -&1)))

  @doc "The closes from `from` to `to`, oldest first."
  @spec closes(t(), Date.t(), Date.t()) :: [map()]
  def closes(%__MODULE__{closes: closes}, %Date{} = from, %Date{} = to) do
    closes
    |> Enum.drop_while(&(Date.compare(&1.date, from) == :lt))
    |> Enum.take_while(&(Date.compare(&1.date, to) != :gt))
  end

  @doc """
  The EUR-hub rate standing for `on`, as `Fx.hub_rate/2` answers it: the most
  recent one on or before it, `{:error, :no_rate}` without one.
  """
  @spec hub_rate(t(), Date.t()) :: {:ok, Decimal.t()} | {:error, :no_rate}
  def hub_rate(%__MODULE__{rates: rates}, %Date{} = on) do
    case last_on_or_before(rates, on, 0, tuple_size(rates) - 1, nil) do
      nil -> {:error, :no_rate}
      rate -> {:ok, rate}
    end
  end

  defp last_on_or_before(_rates, _on, low, high, found) when low > high, do: found

  defp last_on_or_before(rates, on, low, high, found) do
    middle = div(low + high, 2)
    {date, rate} = elem(rates, middle)

    if Date.compare(date, on) == :gt,
      do: last_on_or_before(rates, on, low, middle - 1, found),
      else: last_on_or_before(rates, on, middle + 1, high, rate)
  end
end
