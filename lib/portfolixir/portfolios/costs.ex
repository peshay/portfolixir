defmodule Portfolixir.Portfolios.Costs do
  @moduledoc """
  Read-time costs report at **overview level only** (issue #726): what the
  portfolio cost to run — fees and taxes per period. The "only" is the
  requirement: no per-instrument or per-transaction cost table without a new
  decision.

  ## The series

  The facet sums the **fee and tax legs** riding any transaction (`fees`,
  `taxes`) plus the **standalone** `fee` and `tax` bookings
  (`gross_amount`), and nets `tax_refund` bookings against taxes. It never
  touches gross amounts: a `buy`'s gross is **inclusive** of its legs while
  a `sell`'s is **net** of them (`Ledger.Projection`), so a sum over gross
  amounts would describe something else entirely — summing the legs is the
  one series that means "costs" for every kind.

  ## FX basis

  Each cost is read in its **cash account's currency**, the currency of the
  cash leg it is part of (the ADR-0015 amendment of 2026-10-07, #1107): on a
  cross-currency trade that is not the booking's currency, which is the
  security's. It converts into the base currency through the **EUR hub** at
  the rate stored on its own booking date; a cost with no
  stored rate for that day is **excluded from the totals and named** by that
  currency — the same excluded-and-named rule as the sibling facets.

  A cost counts from its date: one dated after today is in no figure until
  its day (`Portfolixir.Ledger.counts_as_of/2`; ADR-0004, amendment of
  2026-12-24).
  """

  alias Portfolixir.Buckets
  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount

  @zero Decimal.new("0")
  @months 1..12

  @doc """
  Builds the costs report across all portfolios.

  Options: `:base_currency`; `:limit` keeps the newest `limit` years of the
  annual matrix (#776), `computation_basis.window` naming the cut; `:as_of`,
  the day the bookings count up to, today by default.
  """
  def report(opts \\ []) do
    base = Keyword.get_lazy(opts, :base_currency, &default_base/0)
    limit = Keyword.get(opts, :limit)

    {converted, excluded} =
      Ledger.list_transactions()
      |> Ledger.counts_as_of(opts[:as_of])
      |> series(base)

    full = annual_matrix(converted)
    annual = newest_years(full, limit)

    %{
      base_currency: base,
      annual: annual,
      limit: limit,
      # #1254: whether the limit left years of the matrix out.
      truncated: length(annual) < length(full),
      excluded: %{
        count: length(excluded),
        currencies: excluded |> Enum.map(& &1.currency_code) |> Enum.uniq() |> Enum.sort()
      },
      conversion_note:
        "Each cost converted to #{base} via the EUR hub at the rate stored on its " <>
          "own booking date; a cost with no stored rate for " <>
          "that date is excluded from the totals and named by its currency.",
      computation_basis: %{
        series:
          "fee and tax legs riding any transaction plus standalone fee/tax bookings, " <>
            "with tax_refund netted against taxes; gross amounts are never summed " <>
            "(a buy's gross includes its legs, a sell's is net of them)",
        # The ADR-0015 amendment of 2026-10-07 (#1107).
        currency:
          "each cost is read in its cash account's currency, the currency of the cash leg " <>
            "it is part of, and converted from that currency at the EUR hub rate stored on " <>
            "its booking date: a cross-currency trade's fees and taxes (ADR-0015) are never " <>
            "read in the security's currency; a booking without a cash account is read in " <>
            "its own currency; an excluded cost is named by the currency it was read in",
        # #1210 (ADR-0015's amendment of 2026-10-07, identity 2).
        totals:
          "each month's total is that month's fees plus its taxes, both after the " <>
            "conversion above; a year's fees_total, taxes_total and total sum its " <>
            "twelve months; an excluded cost is in no total",
        window:
          window(
            full,
            annual,
            "grouped by booking date; a booking dated after today counts from its day"
          ),
        reference: "EUR hub rates on each booking date itself",
        gaps: "a cost with no stored booking-date rate is excluded from the totals and named"
      }
    }
  end

  @typedoc """
  Whose costs `paid/4` sums (ADR-0046, amended 2026-11-04, point 3): one
  portfolio under an optional view (`Buckets.load_scope/2`'s scope), or the
  instance-wide scope of a view, `:unscoped` for the total
  (`Buckets.load_global_scope/1`'s).
  """
  @type paid_scope ::
          {:portfolio, integer(), :unscoped | map()} | {:global, :unscoped | map()}

  @doc """
  The fees and the taxes booked from `from` to `to` (both inclusive, by
  booking date) in `scope`, converted to `base`: the benchmark comparison's
  `costs_paid` (ADR-0046, amended 2026-11-04). It reads `series/2`, the
  facet's own rule, over the window's bookings, so it computes no cost the
  facet would compute otherwise; it is a per-scope sum, never a per-scope
  cost table (#726).

  **The scope follows the money** (point 3): a cost counts where the cash
  account that paid it counts — in a portfolio when the account belongs to
  it, in a view when the account is in the view's buckets. A booking with no
  cash account (a delivery's fee) counts in its own portfolio unscoped and
  in the total, never in a view, which cannot see the money it moved.

  `from` nil is a window with no walked day: both sums are 0 and nothing is
  read. Returns `%{fees, taxes, window, excluded, computation_basis}`, the
  excluded costs named as the facet names them, by count and currency.
  """
  @spec paid(paid_scope(), Date.t() | nil, Date.t() | nil, String.t()) :: map()
  def paid(scope, from, to, base) do
    {costs, excluded} =
      case {from, to} do
        {%Date{}, %Date{}} ->
          [from: from, to: to]
          |> Ledger.list_transactions()
          |> series(base)

        _no_window ->
          {[], []}
      end

    costs = Enum.filter(costs, &paid_in?(&1, scope))
    excluded = Enum.filter(excluded, &paid_in?(&1, scope))
    window = %{start_date: from, end_date: to}

    %{
      fees: sum_series(costs, :fees),
      taxes: sum_series(costs, :taxes),
      window: window,
      excluded: excluded_named(excluded),
      computation_basis: paid_basis(base, window)
    }
  end

  defp paid_in?(%{cash_account_id: nil} = cost, {:portfolio, portfolio_id, bucket_scope}),
    do: cost.portfolio_id == portfolio_id and bucket_scope == :unscoped

  defp paid_in?(cost, {:portfolio, portfolio_id, bucket_scope}),
    do:
      cost.cash_portfolio_id == portfolio_id and
        Buckets.cash_in_scope?(bucket_scope, cost.cash_account_id)

  defp paid_in?(%{cash_account_id: nil}, {:global, bucket_scope}), do: bucket_scope == :unscoped

  defp paid_in?(cost, {:global, bucket_scope}),
    do: Buckets.cash_in_scope?(bucket_scope, cost.cash_account_id)

  defp excluded_named(excluded) do
    %{
      count: length(excluded),
      currencies: excluded |> Enum.map(& &1.currency_code) |> Enum.uniq() |> Enum.sort()
    }
  end

  # AGENTS.md analytics rule: the basis in the payload, and the amendment's
  # point 4 in one sentence: what the booked figure is not.
  defp paid_basis(base, window) do
    %{
      input_series:
        "the cost facet's series (GET /api/v1/costs): the fee and tax legs riding any " <>
          "booking plus the standalone fee and tax bookings, with tax_refund netted " <>
          "against taxes; taxes are the recorded ones only (ADR-0031), none is derived, " <>
          "and gross amounts are never summed",
      currency:
        "each cost is read in its cash account's currency (a booking without one in its " <>
          "own) and converted to #{base} at the EUR-hub rate stored on its booking date",
      scope:
        "a cost counts where the cash account that paid it counts: in a portfolio when " <>
          "the account belongs to it, in a view when the account is in the view's " <>
          "buckets, in the total always; a fee on a buy whose depot is in the view and " <>
          "whose cash account is not is outside the view, as the cash it moved is; a " <>
          "booking without a cash account counts in its portfolio without a view and in " <>
          "the total, in no view",
      window: window,
      window_rule:
        "every booking dated from window.start_date to window.end_date, both included: " <>
          "the requested window of the comparison, the same for every benchmark of one " <>
          "request, also where a benchmark's covered window is shorter",
      reference: "EUR-hub rates stored on each booking date itself",
      gaps:
        "a cost with no stored rate on its booking date is excluded from both sums and " <>
          "named in excluded by count and the currency it was read in; a window with no " <>
          "walked day reads 0 for both",
      not_included:
        "the sums are not subtracted from end_value_delta and no residual is named: a " <>
          "cost paid early would have compounded until the window's end, which the booked " <>
          "figure leaves out, and flows the comparison excludes and taxes settled at the " <>
          "year's end move the gap too; the benchmark itself pays none"
    }
  end

  # #776: a limit keeps the newest years of the matrix (sorted newest first);
  # the window names the cut when one happened, so a shorter answer never
  # reads as a shorter history.
  defp newest_years(annual, nil), do: annual
  defp newest_years(annual, n) when is_integer(n) and n > 0, do: Enum.take(annual, n)

  defp window(full, kept, grouping) when length(kept) < length(full),
    do: "the newest #{length(kept)} years of the full ledger history, #{grouping}"

  defp window(_full, _kept, grouping), do: "full ledger history, #{grouping}"

  defp default_base do
    case Portfolios.first_portfolio() do
      %{base_currency_code: base} when is_binary(base) -> base
      _none -> "EUR"
    end
  end

  @doc """
  The facet's **series rule**, the one function that turns bookings into
  costs: this report reads it over the whole ledger, and the benchmark
  comparison's `costs_paid` (ADR-0046, amended 2026-11-04, point 2) over its
  own window and scope, so the two never compute a cost twice.

  Returns `{costs, excluded}`. Each cost is one non-zero fee or tax leg
  (`series: :fees | :taxes`; a `tax_refund` is a negative tax) read in its
  cash account's currency and converted to `base` at the EUR-hub rate stored
  on its booking date (`amount_base`); a leg with no stored rate for that day
  is in `excluded` instead, carrying no `amount_base`. Every entry carries
  `date`, `series`, `currency_code`, `amount`, the booking's `portfolio_id`,
  and the paying `cash_account_id` with that account's `cash_portfolio_id`
  (both `nil` for a booking without a cash account), the fields a scope rule
  reads. The bookings come with their `:cash_account` preloaded, as
  `Ledger.list_transactions/1` reads them: without it a cost would be read
  in the booking's currency.
  """
  @spec series([Transaction.t()], String.t()) :: {[map()], [map()]}
  def series(transactions, base) when is_list(transactions) and is_binary(base) do
    legs = Enum.flat_map(transactions, &cost_legs/1)

    rates =
      legs
      |> Enum.flat_map(&[{&1.currency_code, &1.date}, {base, &1.date}])
      |> Fx.dated_rates(:on)

    {converted, excluded} =
      legs
      |> Enum.map(&convert_cost(&1, base, rates))
      |> Enum.split_with(&match?({:ok, _}, &1))

    {for({:ok, %{} = cost} <- converted, do: cost),
     Enum.map(excluded, fn {:excluded, cost} -> cost end)}
  end

  @doc """
  What `series/2` reads out of one booking, before any conversion: its fees,
  its taxes (a `tax_refund` negative) and the one currency it reads both in,
  the cash account's, or the booking's own without one. An account merge
  states it for each transfer it drops (ADR-0050 §5, amended 2027-01-01), so
  the cost it names is the one this report loses. The booking comes with its
  `:cash_account` preloaded, as for `series/2`.
  """
  @spec booked(Transaction.t()) :: %{
          fees: Decimal.t(),
          taxes: Decimal.t(),
          currency_code: String.t()
        }
  def booked(%Transaction{} = tx) do
    legs = cost_legs(tx)

    %{
      fees: booked_sum(legs, :fees),
      taxes: booked_sum(legs, :taxes),
      currency_code: cost_currency(tx)
    }
  end

  defp booked_sum(legs, series) do
    for %{series: ^series, amount: %Decimal{} = amount} <- legs, reduce: @zero do
      sum -> Decimal.add(sum, amount)
    end
  end

  # One cost entry per non-zero leg. Standalone kinds carry their amount in
  # gross_amount; every other kind contributes its fee/tax legs.
  defp cost_legs(%{type: "fee"} = tx), do: [cost(tx, :fees, tx.gross_amount)]
  defp cost_legs(%{type: "tax"} = tx), do: [cost(tx, :taxes, tx.gross_amount)]

  defp cost_legs(%{type: "tax_refund"} = tx),
    do: [cost(tx, :taxes, tx.gross_amount && Decimal.negate(tx.gross_amount))]

  defp cost_legs(tx) do
    [cost(tx, :fees, tx.fees), cost(tx, :taxes, tx.taxes)]
  end

  defp cost(tx, series, amount) do
    %{
      date: tx.date,
      series: series,
      currency_code: cost_currency(tx),
      amount: amount,
      portfolio_id: tx.portfolio_id,
      cash_account_id: tx.cash_account_id,
      cash_portfolio_id: cash_portfolio_id(tx)
    }
  end

  defp cash_portfolio_id(%{cash_account: %CashAccount{portfolio_id: portfolio_id}}),
    do: portfolio_id

  defp cash_portfolio_id(_tx), do: nil

  # The ADR-0015 amendment of 2026-10-07 (#1107): a booking's fees and taxes,
  # and a standalone cost's cash, are in its CASH ACCOUNT's currency, the
  # currency of the cash leg they are part of (`Ledger.SettlementGuard`). On a
  # cross-currency trade that is not the booking's currency, which is the
  # security's. This is the walk's reading since #1051
  # (`Performance.trade_cost/2`), and like the walk it falls back to the
  # booking's currency only where the booking has no cash account.
  defp cost_currency(%{cash_account: %CashAccount{currency_code: currency}})
       when is_binary(currency),
       do: currency

  defp cost_currency(tx), do: tx.currency_code

  defp convert_cost(%{amount: nil}, _base, _rates), do: {:ok, nil}

  defp convert_cost(cost, base, rates) do
    if Decimal.equal?(cost.amount, @zero) do
      {:ok, nil}
    else
      case Fx.convert_dated(cost.amount, cost.currency_code, base, cost.date, rates) do
        {:ok, converted} -> {:ok, Map.put(cost, :amount_base, converted)}
        {:error, :no_rate} -> {:excluded, cost}
      end
    end
  end

  defp annual_matrix(costs) do
    costs
    |> Enum.group_by(& &1.date.year)
    |> Enum.sort_by(fn {year, _} -> year end, :desc)
    |> Enum.map(fn {year, year_costs} ->
      months =
        Map.new(@months, fn month ->
          in_month = Enum.filter(year_costs, &(&1.date.month == month))
          fees = sum_series(in_month, :fees)
          taxes = sum_series(in_month, :taxes)

          # #1210: the month's own total, the figure identity 2 names.
          {month, %{fees: fees, taxes: taxes, total: Decimal.add(fees, taxes)}}
        end)

      fees_total = months |> Map.values() |> Enum.reduce(@zero, &Decimal.add(&2, &1.fees))
      taxes_total = months |> Map.values() |> Enum.reduce(@zero, &Decimal.add(&2, &1.taxes))

      %{
        year: year,
        months: months,
        fees_total: fees_total,
        taxes_total: taxes_total,
        total: Decimal.add(fees_total, taxes_total)
      }
    end)
  end

  defp sum_series(costs, series) do
    costs
    |> Enum.filter(&(&1.series == series))
    |> Enum.reduce(@zero, &Decimal.add(&2, &1.amount_base))
  end
end
