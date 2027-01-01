defmodule Portfolixir.Portfolios.ExternalFlows do
  @moduledoc """
  Read-time deposits-and-withdrawals report (issue #725): the booked external
  **cash** flows — `deposit` and `removal` transactions — aggregated per
  period. The owner's "Ersparnis": what was put in and taken out, separate
  from what the portfolio earned.

  ## Relation to invested capital (#568)

  The performance walk's `invested_capital` counts every external flow the
  projection marks (`Ledger.Projection.effects/1`): the booked cash flows
  **plus** securities delivered in or out at market value and the residual
  jump of a balance snapshot. This facet deliberately counts only the booked
  cash flows — a delivery is not money the operator paid in that period, and
  a snapshot residual has no booking the operator chose. The difference is
  stated in the payload (`computation_basis.excludes`) so the two figures can
  disagree without either lying.

  ## FX basis

  Each flow is read in its **cash account's currency**, the currency the
  projection credits or debits it in (the ADR-0015 amendment of 2026-10-07,
  point 1, #1107): a deposit booked in another currency with a stored
  settlement rate is never read in the booking's. It converts into the base
  currency through the **EUR hub** at the
  rate stored on its own booking date; a flow with no
  stored rate at that date is **excluded from the totals and named** by its
  cash account — the same excluded-and-named rule as the Realized-gains
  facet (D-1's shape, applied uniformly across the Cash-flow facets).

  ## Bookings dated ahead

  A flow counts from its date: one dated after today is in no figure until
  its day (`Portfolixir.Ledger.counts_as_of/2`; ADR-0004, amendment of
  2026-12-24).
  """

  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount

  @zero Decimal.new("0")
  @months 1..12

  @doc """
  Builds the deposits-and-withdrawals report across all portfolios.

  Options: `:base_currency`; `:limit` keeps the newest `limit` years of the
  annual matrix (#776), `computation_basis.window` naming the cut; `:as_of`,
  the day the bookings count up to, today by default.
  """
  def report(opts \\ []) do
    base = Keyword.get_lazy(opts, :base_currency, &default_base/0)
    limit = Keyword.get(opts, :limit)
    accounts = Map.new(Portfolios.list_cash_accounts(), &{&1.id, &1.name})

    bookings =
      Ledger.list_transactions()
      |> Ledger.counts_as_of(opts[:as_of])
      |> Enum.filter(&(&1.type in ["deposit", "removal"]))

    rates =
      bookings
      |> Enum.flat_map(&[{cash_currency(&1), &1.date}, {base, &1.date}])
      |> Fx.dated_rates(:on)

    {converted, excluded} =
      bookings
      |> Enum.map(&convert_flow(&1, base, accounts, rates))
      |> Enum.split_with(&match?({:ok, _}, &1))

    converted = Enum.map(converted, fn {:ok, flow} -> flow end)
    excluded = Enum.map(excluded, fn {:excluded, flow} -> flow end)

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
        accounts: excluded |> Enum.map(& &1.account_name) |> Enum.uniq() |> Enum.sort()
      },
      conversion_note:
        "Each flow read in its cash account's currency and converted to #{base} via " <>
          "the EUR hub at the rate stored on its own booking date; a flow with no stored " <>
          "rate for that date is excluded from the totals and named by its cash account.",
      computation_basis: %{
        series: "gross_amount of booked deposit and removal transactions",
        # The ADR-0015 amendment of 2026-10-07, point 1 (#1107).
        currency:
          "each flow is read in its cash account's currency, the currency the account was " <>
            "credited or debited in, and converted from it: a flow booked in another " <>
            "currency with a stored settlement rate (ADR-0015) is never read in the " <>
            "booking's; a flow without a cash account is read in its own currency",
        totals:
          "each month's net is its deposits less its withdrawals, both after the " <>
            "conversion above; a year's deposits_total, withdrawals_total and net_total " <>
            "sum its twelve months; an excluded flow is in no total",
        window:
          window(
            full,
            annual,
            "grouped by booking date; a booking dated after today counts from its day"
          ),
        reference: "EUR hub rates on each booking date itself",
        gaps: "a flow with no stored booking-date rate is excluded from the totals and named",
        excludes:
          "securities delivered in or out and balance-snapshot residuals — the " <>
            "performance's invested-capital figure counts them, which is why the " <>
            "two can differ"
      }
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

  defp convert_flow(tx, base, accounts, rates) do
    flow = %{
      date: tx.date,
      kind: tx.type,
      account_name: Map.get(accounts, tx.cash_account_id, "?"),
      amount: tx.gross_amount
    }

    case Fx.convert_dated(tx.gross_amount, cash_currency(tx), base, tx.date, rates) do
      {:ok, converted} -> {:ok, Map.put(flow, :amount_base, converted)}
      {:error, :no_rate} -> {:excluded, flow}
    end
  end

  # The ADR-0015 amendment of 2026-10-07, point 1 (#1107): a deposit's or
  # removal's cash is in its CASH ACCOUNT's currency, the currency the
  # projection credits or debits it in. One booked in another currency
  # (ADR-0015, with its stored settlement rate) is therefore read in the
  # account's, as the income report and the performance walk read cash. A
  # flow without a cash account is read in its own currency.
  defp cash_currency(%{cash_account: %CashAccount{currency_code: currency}})
       when is_binary(currency),
       do: currency

  defp cash_currency(tx), do: tx.currency_code

  defp annual_matrix(flows) do
    flows
    |> Enum.group_by(& &1.date.year)
    |> Enum.sort_by(fn {year, _} -> year end, :desc)
    |> Enum.map(fn {year, year_flows} ->
      months =
        Map.new(@months, fn month ->
          in_month = Enum.filter(year_flows, &(&1.date.month == month))

          deposits = sum_kind(in_month, "deposit")
          withdrawals = sum_kind(in_month, "removal")

          {month,
           %{
             deposits: deposits,
             withdrawals: withdrawals,
             net: Decimal.sub(deposits, withdrawals)
           }}
        end)

      deposits_total = months |> Map.values() |> Enum.reduce(@zero, &Decimal.add(&2, &1.deposits))

      withdrawals_total =
        months |> Map.values() |> Enum.reduce(@zero, &Decimal.add(&2, &1.withdrawals))

      %{
        year: year,
        months: months,
        deposits_total: deposits_total,
        withdrawals_total: withdrawals_total,
        net_total: Decimal.sub(deposits_total, withdrawals_total)
      }
    end)
  end

  defp sum_kind(flows, kind) do
    flows
    |> Enum.filter(&(&1.kind == kind))
    |> Enum.reduce(@zero, &Decimal.add(&2, &1.amount_base))
  end
end
