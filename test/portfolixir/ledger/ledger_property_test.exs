defmodule Portfolixir.Ledger.LedgerPropertyTest do
  @moduledoc """
  StreamData property tests for the ledger's money invariants.

  These assert behaviour that must hold for *every* valid combination of
  bookings, not just the hand-picked rows of the example-based suites:

    * cash legs fold to a balance that exactly reconciles with an independent
      Decimal sum of the signed gross amounts (no projection-vs-fold drift);
    * the Ledger's twin rules agree (S35 F3, R-035): the cash a trade books
      as `SettlementGuard.booked_cash/2` states it and as the projection
      books it, and the FIFO tranches `Ledger.sell_consumption_preview/3`
      names and the lots `TradeMatcher` closes once the sale is booked.

  Generators are small and bounded (a handful of bookings, 2-decimal amounts)
  so the suite stays fast, and every assertion is exact — `Decimal.equal?` or
  exact equality, never a tolerance.
  """
  use Portfolixir.DataCase, async: true
  use ExUnitProperties

  import Portfolixir.WorldFixtures, only: [base_world: 1, buy!: 3, create_security!: 1, sell!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Ledger.Splits
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios

  @runs 25
  @zero Decimal.new("0")

  # Cash-only inflow/outflow kinds whose single cash leg is +/- gross_amount.
  # Excludes balance_adjustment (an absolute {:set} anchor, not a delta).
  @inflow_kinds ["deposit", "interest", "tax_refund"]
  @outflow_kinds ["removal", "fee", "tax"]

  # A positive 2-decimal money magnitude in a bounded range, as a Decimal.
  defp money do
    gen all(cents <- integer(1..1_000_000)) do
      cents |> Decimal.new() |> Decimal.div(100) |> Decimal.round(2)
    end
  end

  defp booking_date do
    gen all(offset <- integer(0..400)) do
      Date.add(~D[2024-01-01], offset)
    end
  end

  defp cash_booking do
    gen all(
          kind <- member_of(@inflow_kinds ++ @outflow_kinds),
          amount <- money(),
          date <- booking_date()
        ) do
      %{kind: kind, amount: amount, date: date}
    end
  end

  defp signed_delta(%{kind: kind, amount: amount}) when kind in @inflow_kinds, do: amount

  defp signed_delta(%{kind: kind, amount: amount}) when kind in @outflow_kinds,
    do: Decimal.negate(amount)

  defp setup_account do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Prop",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Cash",
        currency_code: "EUR"
      })

    {portfolio, cash}
  end

  defp insert_booking(portfolio, cash, %{kind: kind, amount: amount, date: date}) do
    {:ok, _tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        type: kind,
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        currency_code: "EUR",
        date: date,
        gross_amount: amount
      })
  end

  # User story:
  # As a maintainer relying on derived cash balances,
  # I want every valid sequence of cash bookings to fold to a balance that
  # exactly matches an independent Decimal sum of the signed amounts,
  # so that the projection can never drift from the source bookings or lose a
  # cent to rounding.
  #
  # Acceptance criteria:
  # - For any generated booking sequence, `Ledger.cash_balances/1` for the
  #   account equals the exact Decimal fold of the signed gross amounts.
  # - The reconciliation is exact (`Decimal.equal?`), never tolerance-based.
  property "cash legs fold to a balance that reconciles exactly with the signed amounts" do
    check all(
            bookings <- list_of(cash_booking(), min_length: 1, max_length: 8),
            max_runs: @runs
          ) do
      Repo.transaction(fn ->
        {portfolio, cash} = setup_account()

        Enum.each(bookings, &insert_booking(portfolio, cash, &1))

        derived =
          Ledger.cash_balances(portfolio_id: portfolio.id)
          |> Map.get(cash.id, @zero)

        expected =
          Enum.reduce(bookings, @zero, fn booking, acc ->
            Decimal.add(acc, signed_delta(booking))
          end)

        assert Decimal.equal?(derived, expected)

        Repo.rollback(:done)
      end)
    end
  end

  # --- S35 F3 (R-035): the Ledger's twin rules held together -------------

  # A fee or a tax as a row may carry it: absent, zero or an amount.
  defp maybe_money do
    one_of([constant(nil), constant(Decimal.new("0")), money()])
  end

  # A quantity with up to six places, as an import may book one.
  defp trade_quantity do
    gen all(units <- integer(1..50_000_000)) do
      units |> Decimal.new() |> Decimal.div(1_000_000)
    end
  end

  defp trade_row do
    gen all(
          type <- member_of(SettlementGuard.guarded_types()),
          quantity <- trade_quantity(),
          price <- money(),
          fees <- maybe_money(),
          taxes <- maybe_money(),
          gross_amount <- one_of([constant(nil), money()]),
          settlement_amount <- one_of([constant(nil), money()])
        ) do
      %{
        type: type,
        quantity: quantity,
        price: price,
        fees: fees,
        taxes: taxes,
        gross_amount: gross_amount,
        settlement_amount: settlement_amount,
        cash_account_id: :cash,
        securities_account_id: :depot,
        security_id: :security
      }
    end
  end

  # User story (S35 F3, R-035 (a)):
  # As a maintainer of the stated-cash rule (F71) and the projection,
  # I want the cash the guard says a trade books to be the cash the
  # projection books for it,
  # so that the two written copies of the rule cannot part silently.
  #
  # Acceptance criteria:
  # - For every buy and sell, with or without a recorded cash amount, fees,
  #   taxes and a settlement amount: a buy's cash leg is the negated
  #   `booked_cash/2`, a sell's is `booked_cash/2`, exactly.
  # - Every other kind has no booked cash under the guard.
  property "the guard's booked cash is the cash the projection books for a trade" do
    check all(row <- trade_row(), max_runs: 200) do
      booked = SettlementGuard.booked_cash(row.type, row)
      moved = Projection.cash_amount(row)

      expected = if row.type == "buy", do: Decimal.negate(booked), else: booked
      assert Decimal.equal?(moved, expected)
    end

    for kind <- Transaction.kinds() -- SettlementGuard.guarded_types() do
      assert SettlementGuard.booked_cash(kind, %{quantity: Decimal.new("1"), price: @zero}) == nil
    end
  end

  # Split ratios whose per-share price and quantity terminate, so the two
  # walks compare exactly (`Decimal.equal?`).
  @split_ratios [{2, 1}, {4, 1}, {5, 1}, {1, 2}, {5, 2}, {4, 5}]

  # What rounding a quotient that does not terminate may leave between two
  # sums of these figures, far below any digit money is stored in.
  @last_digits Decimal.new("1E-24")

  defp sale_history do
    gen all(
          buys <-
            list_of(tuple({integer(1..20), money(), maybe_money()}), min_length: 1, max_length: 4),
          split <- one_of([constant(nil), member_of(@split_ratios)]),
          later_buy <- one_of([constant(nil), tuple({integer(1..20), money()})]),
          earlier_sell <- integer(0..15),
          sale_extra <- integer(-15..10),
          sale_price <- money(),
          sale_fees <- maybe_money(),
          sale_taxes <- maybe_money()
        ) do
      %{
        buys: buys,
        split: split,
        later_buy: later_buy,
        earlier_sell: earlier_sell,
        sale_extra: sale_extra,
        sale_price: sale_price,
        sale_fees: sale_fees,
        sale_taxes: sale_taxes
      }
    end
  end

  defp book_history!(world, security, history, today) do
    history.buys
    |> Enum.with_index()
    |> Enum.each(fn {{quantity, price, fees}, index} ->
      buy!(world, security,
        quantity: Integer.to_string(quantity),
        price: price,
        fees: fees || "0",
        date: Date.add(today, -300 + index * 10)
      )
    end)

    with {numerator, denominator} <- history.split do
      {:ok, _} =
        Splits.book_split(Actor.owner_ui(), %{
          security_id: security.id,
          date: Date.add(today, -150),
          ratio_numerator: numerator,
          ratio_denominator: denominator
        })
    end

    with {quantity, price} <- history.later_buy do
      buy!(world, security,
        quantity: Integer.to_string(quantity),
        price: price,
        date: Date.add(today, -100)
      )
    end

    held = held_quantity(security)
    earlier = Decimal.min(Decimal.new(history.earlier_sell), held)

    if Decimal.compare(earlier, @zero) == :gt do
      sell!(world, security, quantity: earlier, price: "1", date: Date.add(today, -50))
    end

    held_quantity(security)
  end

  defp held_quantity(security) do
    security.id
    |> Ledger.holdings_for_security(latest_price: Decimal.new("1"))
    |> Enum.reduce(@zero, &Decimal.add(&1.quantity, &2))
  end

  defp trade_of(security, date) do
    trades = Ledger.list_trades_for_security(security.id, latest_price: Decimal.new("1"))

    {Enum.find(trades.closed_trades, &(&1.close_date == date)),
     trades.orphan_sells |> Enum.filter(&(&1.date == date)) |> Enum.map(& &1.quantity)}
  end

  defp tranches(lots), do: Enum.map(lots, &{&1.open_date, Decimal.normalize(&1.quantity)})

  # User story (S35 F3, R-035 (b)):
  # As the operator who previews a sale before booking it,
  # I want the preview to name the lots the booked sale then closes,
  # so that the FIFO walk written twice (the preview and the matcher) never
  # tells two stories about one sale.
  #
  # Acceptance criteria:
  # - After buys with fees, an optional split and an optional earlier sale,
  #   the preview's tranches (open date, quantity) are the closed trade's
  #   lots once the sale is booked at the preview's price.
  # - On an over-sell the preview's shortfall is the matcher's orphan
  #   quantity; a sale of nothing held closes no trade.
  # - Where the closed lots carry no buy fee, the booked trade's realized
  #   result is the preview's gross gain less the sale's fees and taxes,
  #   which the preview leaves out by design (ADR-0031 correction 1): all of
  #   them where lots cover the whole sale, their share by quantity on an
  #   over-sell.
  property "the sale preview names the lots the booked sale closes" do
    check all(history <- sale_history(), max_runs: @runs) do
      Repo.transaction(fn ->
        today = Date.utc_today()
        world = base_world(name: "F3 World", cash_name: "F3 Cash", depot_name: "F3 Depot")
        security = create_security!(name: "F3 Co", ticker: "FTC", asset_class: "equity")
        held = book_history!(world, security, history, today)

        quantity =
          held |> Decimal.add(history.sale_extra) |> Decimal.round(0, :ceiling) |> Decimal.max(1)

        preview =
          Ledger.sell_consumption_preview(security.id, quantity, price: history.sale_price)

        sell!(world, security,
          quantity: quantity,
          price: history.sale_price,
          fees: history.sale_fees || "0",
          taxes: history.sale_taxes || "0",
          date: today
        )

        {trade, orphans} = trade_of(security, today)

        assert tranches(preview.lots) == tranches((trade && trade.lots) || [])

        assert Decimal.equal?(
                 preview.shortfall,
                 Enum.reduce(orphans, @zero, &Decimal.add/2)
               )

        # A lot's buy fees are prorated by `consumed / original`, which need
        # not terminate, so with them the two sums may part in the last of
        # Decimal's 28 digits (TradeMatcher's `consumed_lot/1` note); the
        # result is compared exactly where no buy fee is prorated and no
        # share of the sale's own fees and taxes is taken (an over-sell),
        # which need not terminate either.
        if trade && Decimal.equal?(trade.buy_fees, 0) do
          sale_costs = Decimal.add(history.sale_fees || @zero, history.sale_taxes || @zero)

          {costs, allowance} =
            if orphans == [],
              do: {sale_costs, @zero},
              else:
                {sale_costs |> Decimal.mult(trade.quantity) |> Decimal.div(quantity),
                 @last_digits}

          expected =
            preview.total_gross_gain |> Decimal.sub(costs) |> Decimal.sub(trade.buy_taxes)

          difference = Decimal.abs(Decimal.sub(trade.realized_pnl_abs, expected))

          assert Decimal.compare(difference, allowance) != :gt,
                 "realized #{trade.realized_pnl_abs}, expected #{expected}"
        end

        Repo.rollback(:done)
      end)
    end
  end
end
