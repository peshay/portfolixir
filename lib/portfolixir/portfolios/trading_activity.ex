defmodule Portfolixir.Portfolios.TradingActivity do
  @moduledoc """
  What was bought and sold in each calendar month of a period (ADR-0063 §2).

  A buy and a sell count at their booking value, quantity times price, in the
  currency the price is in, converted at the rate stored for the booking's own
  day (`Portfolixir.Fx.rate_on/3`'s rule: no day beside it stands in). The fees
  and taxes of the same bookings stand beside the sums and are in neither; they
  are read in the cash account's currency, the cash leg they are part of
  (`Portfolixir.Portfolios.Costs`). Deliveries are counted apart, because
  nothing was traded in them. A split and a transfer between two depots do not
  appear.

  A trade without a rate for its day is a trade: the counts hold it, no sum
  does, and `excluded` names how many there are and in which currencies. A
  booking dated before 1970 is an import's typo (ADR-0010); it is in no figure,
  and `suspect_dates` names its day.

  A trade belongs to a view when the traded position does, as in the
  performance's costs: where its cash account sits decides nothing. Without a
  view and for a view the figures are in EUR, for one portfolio in its base
  currency, as the performance reads answer them.

  The months are a sum of bookings. Whether that is much or little is not said
  (ADR-0063, „What stays out“).
  """

  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.Performance

  @hub "EUR"
  @zero Decimal.new("0")
  @kinds ~w(buy sell inbound_delivery outbound_delivery)

  @nothing %{
    buys: @zero,
    sells: @zero,
    buy_count: 0,
    sell_count: 0,
    fees: @zero,
    taxes: @zero,
    deliveries_in: 0,
    deliveries_out: 0,
    excluded_count: 0
  }

  @type figures :: %{
          buys: Decimal.t(),
          sells: Decimal.t(),
          buy_count: non_neg_integer(),
          sell_count: non_neg_integer(),
          fees: Decimal.t(),
          taxes: Decimal.t(),
          deliveries_in: non_neg_integer(),
          deliveries_out: non_neg_integer(),
          excluded_count: non_neg_integer()
        }

  @doc """
  The trading activity of one portfolio, in its base currency.

  Options: `:period`, a term `Performance.summarise/2` takes (default
  `"max"`); `:view`, a view id; `:today`, for tests.

  Answers `{:ok, activity}`, `{:error, :invalid_period}` or
  `{:error, :view_not_found}`. An activity holds `months`, one entry for each
  calendar month of the window, the oldest first, with `month` (its first day),
  the figures and `partial` (the days of it the period holds, `nil` for a whole
  one), and `totals`, their sums. The window starts with the scope's first trade
  or delivery where the period starts before it; `start_date` is `nil` and no
  month is there when the period holds no such day.
  """
  @spec for_portfolio(integer(), keyword()) ::
          {:ok, map()} | {:error, :invalid_period | :view_not_found}
  def for_portfolio(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    view_id = Keyword.get(opts, :view)

    with {:ok, period} <- period(opts),
         {:ok, scope} <- scope(Buckets.load_scope(portfolio_id, view_id)) do
      base = Portfolios.get_portfolio(portfolio_id).base_currency_code
      who = %{portfolio_id: portfolio_id, view_id: view_id}
      {:ok, activity([portfolio_id: portfolio_id], scope, period, base, who, opts)}
    end
  end

  @doc """
  The trading activity of a view across all portfolios, `nil` for every depot,
  in `:base_currency` (EUR by default). Otherwise as `for_portfolio/2`.
  """
  @spec for_view(integer() | nil, keyword()) ::
          {:ok, map()} | {:error, :invalid_period | :view_not_found}
  def for_view(view_id, opts \\ []) when is_integer(view_id) or is_nil(view_id) do
    with {:ok, period} <- period(opts),
         {:ok, scope} <- scope(Buckets.load_global_scope(view_id)) do
      base = Keyword.get(opts, :base_currency, @hub)
      {:ok, activity([], scope, period, base, %{portfolio_id: nil, view_id: view_id}, opts)}
    end
  end

  defp period(opts) do
    period = Keyword.get(opts, :period, "max")
    with :ok <- Performance.validate_period(period), do: {:ok, period}
  end

  defp scope({:error, :view_not_found} = error), do: error
  defp scope(scope), do: {:ok, scope}

  defp activity(filter, scope, period, base, who, opts) do
    today = Keyword.get(opts, :today, Clock.today())

    {suspect, bookings} =
      ([kinds: @kinds, to: today] ++ filter)
      |> Ledger.list_transactions()
      |> Enum.filter(&Buckets.position_in_scope?(scope, &1.securities_account_id, &1.security_id))
      |> Enum.split_with(&Date.before?(&1.date, Performance.earliest_plausible()))

    first = bookings |> Enum.map(& &1.date) |> Enum.min(Date, fn -> nil end)
    window = Performance.period_window(period, today, first)
    counted = bookings |> in_window(window) |> valued(base)
    months = months(window, asked_start(period, today), counted)
    excluded = for %{excluded: [_ | _] = currencies} <- counted, do: currencies

    Map.merge(who, %{
      period: period,
      base_currency: base,
      start_date: window && window.start,
      end_date: if(window, do: window.end, else: today),
      months: months,
      totals: sum(counted),
      excluded: %{
        count: length(excluded),
        currencies: excluded |> List.flatten() |> Enum.uniq() |> Enum.sort()
      },
      suspect_dates: suspect |> Enum.map(& &1.date) |> Enum.uniq() |> Enum.sort(Date),
      computation_basis: computation_basis(window, base)
    })
  end

  # The day the period itself starts on, which cuts a month; the scope's first
  # booking, where the window starts later, cuts none.
  defp asked_start(period, today), do: Performance.period_window(period, today, ~D[0001-01-01])

  defp in_window(_bookings, nil), do: []

  defp in_window(bookings, window) do
    Enum.filter(
      bookings,
      &(Date.compare(&1.date, window.start) != :lt and Date.compare(&1.date, window.end) != :gt)
    )
  end

  # -- a booking's figures ------------------------------------------------------

  defp valued([], _base), do: []

  defp valued(bookings, base) do
    rates =
      bookings
      |> Enum.flat_map(
        &[{&1.currency_code, &1.date}, {cost_currency(&1), &1.date}, {base, &1.date}]
      )
      |> Fx.dated_rates(:on)

    Enum.map(bookings, &figures(&1, base, rates))
  end

  # A trade whose value, fees or taxes have no rate is in none of the sums: a
  # fee beside a value that is not there would read as a cost of the others.
  defp figures(tx, base, rates) do
    amounts =
      for {key, amount, currency} <- amounts(tx),
          do: {key, currency, convert(amount, currency, base, tx.date, rates)}

    counted = @nothing |> Map.put(count(tx.type), 1) |> Map.merge(%{date: tx.date, excluded: []})

    case for({_key, currency, :no_rate} <- amounts, uniq: true, do: currency) do
      [] -> Enum.reduce(amounts, counted, fn {key, _, amount}, acc -> %{acc | key => amount} end)
      unrated -> %{counted | excluded_count: 1, excluded: unrated}
    end
  end

  defp count("buy"), do: :buy_count
  defp count("sell"), do: :sell_count
  defp count("inbound_delivery"), do: :deliveries_in
  defp count("outbound_delivery"), do: :deliveries_out

  defp amounts(%{type: type} = tx) when type in ["buy", "sell"] do
    [
      {if(type == "buy", do: :buys, else: :sells), Decimal.mult(tx.quantity, tx.price),
       tx.currency_code},
      {:fees, tx.fees || @zero, cost_currency(tx)},
      {:taxes, tx.taxes || @zero, cost_currency(tx)}
    ]
  end

  defp amounts(_delivery), do: []

  defp cost_currency(%{cash_account: %CashAccount{currency_code: currency}})
       when is_binary(currency),
       do: currency

  defp cost_currency(tx), do: tx.currency_code

  # Nothing paid needs no rate.
  defp convert(amount, from, base, day, rates) do
    if Decimal.equal?(amount, @zero) do
      @zero
    else
      case Fx.convert_dated(amount, from, base, day, rates) do
        {:ok, converted} -> converted
        {:error, :no_rate} -> :no_rate
      end
    end
  end

  # -- the months ---------------------------------------------------------------

  defp months(nil, _asked, _counted), do: []

  defp months(window, asked, counted) do
    by_month = Enum.group_by(counted, &Date.beginning_of_month(&1.date))

    window.start
    |> Date.beginning_of_month()
    |> Stream.iterate(&Date.shift(&1, month: 1))
    |> Stream.take_while(&(Date.compare(&1, window.end) != :gt))
    |> Enum.map(fn month ->
      by_month
      |> Map.get(month, [])
      |> sum()
      |> Map.merge(%{month: month, partial: partial(month, asked.start, window.end)})
    end)
  end

  defp partial(month, from, to) do
    first = Enum.max([month, from], Date)
    last = Enum.min([Date.end_of_month(month), to], Date)
    days = Date.diff(last, first) + 1
    days_in_month = Date.days_in_month(month)
    if days < days_in_month, do: %{days: days, days_in_month: days_in_month}
  end

  defp sum(counted) do
    Enum.reduce(counted, @nothing, fn booking, acc ->
      Map.new(acc, fn
        {key, %Decimal{} = total} -> {key, Decimal.add(total, Map.fetch!(booking, key))}
        {key, count} -> {key, count + Map.fetch!(booking, key)}
      end)
    end)
  end

  # AGENTS.md's analytics rule: the basis stands in the payload.
  defp computation_basis(window, base) do
    %{
      input_series:
        "the booked buys and sells of the scope, each at quantity times price, by the month " <>
          "of its booking date; deliveries in and out are counted apart; splits, transfers " <>
          "between two depots and cash bookings do not appear",
      window: %{start_date: window && window.start, end_date: window && window.end},
      window_rule:
        "the period asked for, up to today, from the scope's first trade or delivery where " <>
          "the period starts earlier; partial names the days of a month the period or today " <>
          "cuts",
      time_zone: Clock.zone(),
      reference: "EUR-hub rates stored on each booking date itself",
      gaps:
        "a trade with no stored rate for its own day is in the counts and in no sum, its " <>
          "fees and taxes included: excluded_count per month, excluded with the currencies " <>
          "for the period; a month without a trade reads 0; a booking dated before 1970 is " <>
          "in no figure and its day is in suspect_dates",
      assumptions:
        "a value converts to #{base} from the currency the price is in, fees and taxes from " <>
          "the cash account's; fees and taxes are those of the same trades and are in " <>
          "neither sum; a trade belongs to a view when the traded position does, wherever " <>
          "its cash account is; a booking counts from its date, the calendar day where the " <>
          "instance runs (time_zone)"
    }
  end
end
