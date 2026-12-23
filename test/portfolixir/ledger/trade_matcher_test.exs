defmodule Portfolixir.Ledger.TradeMatcherTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Ledger.TradeMatcher

  defp buy(date, qty, price, opts \\ []) do
    %{
      type: "buy",
      date: date,
      quantity: Decimal.new(qty),
      price: Decimal.new(price),
      fees: Decimal.new(Keyword.get(opts, :fees, "0")),
      taxes: Decimal.new(Keyword.get(opts, :taxes, "0")),
      currency_code: Keyword.get(opts, :currency_code, "USD")
    }
  end

  defp sell(date, qty, price, opts \\ []) do
    %{
      type: "sell",
      date: date,
      quantity: Decimal.new(qty),
      price: Decimal.new(price),
      fees: Decimal.new(Keyword.get(opts, :fees, "0")),
      taxes: Decimal.new(Keyword.get(opts, :taxes, "0")),
      currency_code: Keyword.get(opts, :currency_code, "USD")
    }
  end

  describe "match/1" do
    test "returns no trades and no lots for an empty list" do
      assert TradeMatcher.match([]) == %{open_lots: [], closed_trades: [], orphan_sells: []}
    end

    test "a single buy produces one open lot and no closed trades" do
      result = TradeMatcher.match([buy(~D[2026-01-10], "10", "100.00")])

      assert [lot] = result.open_lots
      assert Decimal.equal?(lot.quantity, Decimal.new("10"))
      assert Decimal.equal?(lot.buy_price, Decimal.new("100.00"))
      assert lot.open_date == ~D[2026-01-10]
      assert result.closed_trades == []
      assert result.orphan_sells == []
    end

    test "a buy then a fully-matching sell closes the lot and records the trade" do
      transactions = [
        buy(~D[2026-01-10], "10", "100.00", fees: "5", taxes: "0"),
        sell(~D[2026-04-10], "10", "150.00", fees: "5", taxes: "0")
      ]

      result = TradeMatcher.match(transactions)

      assert result.open_lots == []
      assert [trade] = result.closed_trades

      assert Decimal.equal?(trade.quantity, Decimal.new("10"))
      assert Decimal.equal?(trade.avg_buy_price, Decimal.new("100.00"))
      assert Decimal.equal?(trade.avg_sell_price, Decimal.new("150.00"))
      # proceeds = 10 * 150 - 5 = 1495; basis = 10 * 100 + 5 = 1005
      assert Decimal.equal?(trade.realized_pnl_abs, Decimal.new("490"))
      assert trade.open_date == ~D[2026-01-10]
      assert trade.close_date == ~D[2026-04-10]
      assert trade.holding_period_days == 90
    end

    test "a buy followed by a partial sell leaves a residual open lot" do
      transactions = [
        buy(~D[2026-01-10], "10", "100.00"),
        sell(~D[2026-02-10], "4", "120.00")
      ]

      result = TradeMatcher.match(transactions)

      assert [lot] = result.open_lots
      assert Decimal.equal?(lot.quantity, Decimal.new("6"))
      assert Decimal.equal?(lot.buy_price, Decimal.new("100.00"))

      assert [trade] = result.closed_trades
      assert Decimal.equal?(trade.quantity, Decimal.new("4"))
      assert Decimal.equal?(trade.avg_buy_price, Decimal.new("100.00"))
      assert Decimal.equal?(trade.avg_sell_price, Decimal.new("120.00"))
      # proceeds = 4 * 120 = 480; basis = 4 * 100 = 400 → +80
      assert Decimal.equal?(trade.realized_pnl_abs, Decimal.new("80"))
    end

    test "a sale that spans multiple buy lots produces one trade with weighted avg basis" do
      # 5 @ 100 and 5 @ 200, then sell 7 at 250
      transactions = [
        buy(~D[2026-01-01], "5", "100.00"),
        buy(~D[2026-02-01], "5", "200.00"),
        sell(~D[2026-03-01], "7", "250.00")
      ]

      result = TradeMatcher.match(transactions)

      # 3 units remain from the second lot
      assert [lot] = result.open_lots
      assert Decimal.equal?(lot.quantity, Decimal.new("3"))
      assert Decimal.equal?(lot.buy_price, Decimal.new("200.00"))

      assert [trade] = result.closed_trades
      assert Decimal.equal?(trade.quantity, Decimal.new("7"))
      # 5 @ 100 + 2 @ 200 → 900 / 7 ≈ 128.571428…
      assert Decimal.compare(trade.avg_buy_price, Decimal.new("128.57")) == :gt
      assert Decimal.compare(trade.avg_buy_price, Decimal.new("128.58")) == :lt
      # proceeds = 7 * 250 = 1750; basis = 5*100 + 2*200 = 900 → +850
      assert Decimal.equal?(trade.realized_pnl_abs, Decimal.new("850"))
    end

    test "orphan sells (no preceding buys) are surfaced separately and skipped" do
      transactions = [
        sell(~D[2026-01-01], "5", "100.00"),
        buy(~D[2026-02-01], "3", "120.00")
      ]

      result = TradeMatcher.match(transactions)

      assert [orphan] = result.orphan_sells
      assert Decimal.equal?(orphan.quantity, Decimal.new("5"))

      assert [lot] = result.open_lots
      assert Decimal.equal?(lot.quantity, Decimal.new("3"))
      assert result.closed_trades == []
    end

    test "a sale larger than available buys produces a closed trade plus an orphan remainder" do
      transactions = [
        buy(~D[2026-01-01], "2", "100.00"),
        sell(~D[2026-02-01], "5", "120.00")
      ]

      result = TradeMatcher.match(transactions)

      assert result.open_lots == []
      assert [trade] = result.closed_trades
      assert Decimal.equal?(trade.quantity, Decimal.new("2"))

      assert [orphan] = result.orphan_sells
      assert Decimal.equal?(orphan.quantity, Decimal.new("3"))
    end

    # User story:
    # As the operator with an imported history, where part of what I sold
    # was delivered in and part was bought,
    # I want the closed trade to carry the sale's fees and taxes for the
    # shares it closes only,
    # so that its result is not lowered by the costs of shares that are in
    # none of the figures.
    #
    # Acceptance criteria:
    # - 20 sold at 110 with fees 8 and taxes 32, 5 of them bought at 100:
    #   the trade of 5 carries a quarter of each, 2 and 8, so its proceeds
    #   are 540 and its result is 40, 8 % of the 500 paid.
    # - A trade a lot of which has no leg in the sale's currency keeps its
    #   sale's own figures for the shares it closes: the same 2, 8 and 540.
    # - A trade read in the cash its bookings moved takes the same share of
    #   the settlement leg's fees and taxes: 5 of 20 at 88 EUR less 1.60 and
    #   6.40, less the 400 the lot settled, is 32.
    # - The rest of the sale stays named as the quantity no lot covered.
    test "a sale larger than the shares bought charges its trade the matched share of its costs" do
      sale = sell(~D[2026-02-01], "20", "110.00", fees: "8.00", taxes: "32.00")

      assert %{closed_trades: [trade], orphan_sells: [orphan]} =
               TradeMatcher.match([buy(~D[2026-01-01], "5", "100.00"), sale])

      assert Decimal.equal?(trade.quantity, Decimal.new("5"))
      assert Decimal.equal?(trade.sell_fees, Decimal.new("2"))
      assert Decimal.equal?(trade.sell_taxes, Decimal.new("8"))
      assert Decimal.equal?(trade.basis, Decimal.new("500"))
      assert Decimal.equal?(trade.proceeds, Decimal.new("540"))
      assert Decimal.equal?(trade.realized_pnl_abs, Decimal.new("40"))
      assert Decimal.equal?(trade.realized_pnl_pct, Decimal.new("0.08"))
      assert Decimal.equal?(orphan.quantity, Decimal.new("15"))

      legless = buy(~D[2026-01-01], "5", "80.00", currency_code: "EUR")

      assert %{closed_trades: [unavailable]} = TradeMatcher.match([legless, sale])
      assert unavailable.unavailable_reason == :missing_settlement_leg
      assert Decimal.equal?(unavailable.sell_fees, Decimal.new("2"))
      assert Decimal.equal?(unavailable.sell_taxes, Decimal.new("8"))
      assert Decimal.equal?(unavailable.proceeds, Decimal.new("540"))

      leg = fn price, fees, taxes ->
        %{
          unit_price: Decimal.new(price),
          fees: Decimal.new(fees),
          taxes: Decimal.new(taxes)
        }
      end

      settled_lot =
        Map.merge(legless, %{cash_currency: "EUR", legs: %{"USD" => leg.("100.00", "0", "0")}})

      settled_sale =
        Map.merge(sale, %{cash_currency: "EUR", legs: %{"EUR" => leg.("88.00", "6.40", "25.60")}})

      assert %{closed_trades: [settled]} = TradeMatcher.match([settled_lot, settled_sale])
      assert Decimal.equal?(settled.realized_pnl_abs, Decimal.new("40"))
      assert %{currency_code: "EUR", realized: realized} = settled.cash_result
      assert Decimal.equal?(realized, Decimal.new("32"))
    end

    # User story (#984 rescoped, Sprint 17 T1):
    # As the operator asking whether a trade was worth it,
    # I want each closed round-trip to name the lots it consumed,
    # so that its annualized return can run over the trade's own flows —
    # each lot's buy at its own date — instead of one averaged date.
    #
    # Acceptance criteria:
    # - Every closed trade carries `lots`, oldest first: each consumed lot's
    #   open date, the quantity taken from it, and its prorated cost
    #   (quantity × buy price + the lot's buy fees and taxes prorated by that
    #   quantity, exactly as the trade's basis prorates them).
    # - The lots' costs sum to the trade's basis (exactly here, where every
    #   prorated share terminates; see `consumed_lot/1` for the last digit
    #   where one does not).
    # - Every field the trade carried before is unchanged.
    test "a closed trade names its consumed lots with their prorated cost" do
      transactions = [
        buy(~D[2025-01-01], "10", "100.00", fees: "10", taxes: "2"),
        buy(~D[2025-07-01], "10", "200.00", fees: "4"),
        sell(~D[2026-03-01], "15", "250.00", fees: "6", taxes: "1.50")
      ]

      assert %{closed_trades: [trade]} = TradeMatcher.match(transactions)

      assert [first, second] = trade.lots

      assert first.open_date == ~D[2025-01-01]
      assert Decimal.equal?(first.quantity, Decimal.new("10"))
      # 10 × 100 + 10 fees + 2 taxes, the whole lot consumed.
      assert Decimal.equal?(first.cost, Decimal.new("1012"))

      assert second.open_date == ~D[2025-07-01]
      assert Decimal.equal?(second.quantity, Decimal.new("5"))
      # 5 × 200 + 4 × (5 / 10) fees: half the lot consumed, half its fees.
      assert Decimal.equal?(second.cost, Decimal.new("1002"))

      lot_costs = Enum.reduce(trade.lots, Decimal.new(0), &Decimal.add(&1.cost, &2))
      assert Decimal.equal?(lot_costs, trade.basis)

      # The fields the trade carried before the lots, value for value.
      assert Map.delete(trade, :lots) == %{
               open_date: ~D[2025-01-01],
               close_date: ~D[2026-03-01],
               quantity: Decimal.new("15"),
               avg_buy_price: Decimal.div(Decimal.new("2000.00"), Decimal.new("15")),
               avg_sell_price: Decimal.new("250.00"),
               buy_fees:
                 Decimal.add(
                   Decimal.new("10"),
                   Decimal.mult(Decimal.new("4"), Decimal.new("0.5"))
                 ),
               buy_taxes: Decimal.add(Decimal.new("0"), Decimal.new("2")),
               sell_fees: Decimal.new("6"),
               sell_taxes: Decimal.new("1.50"),
               basis: trade.basis,
               proceeds: Decimal.new("3742.50"),
               realized_pnl_abs: trade.realized_pnl_abs,
               realized_pnl_pct: trade.realized_pnl_pct,
               holding_period_days: 364,
               currency_code: "USD",
               # #1198: every available trade says so.
               unavailable_reason: nil,
               lots_missing_leg: [],
               # The ADR-0015 amendment's note of 2026-10-31: plain rows carry
               # no cash account, and the sell and its lots share USD, so no
               # cash result is read beside the trade.
               cash_result: nil
             }

      assert Decimal.equal?(trade.basis, Decimal.new("2014"))
      assert Decimal.equal?(trade.realized_pnl_abs, Decimal.new("1728.50"))
    end

    test "fees and taxes are allocated proportionally on partial closes" do
      transactions = [
        buy(~D[2026-01-01], "10", "100.00", fees: "10", taxes: "0"),
        sell(~D[2026-02-01], "4", "120.00", fees: "2", taxes: "0")
      ]

      result = TradeMatcher.match(transactions)

      assert [trade] = result.closed_trades
      # Buy fees allocated: 10 * (4/10) = 4
      # basis = 4 * 100 + 4 = 404; proceeds = 4 * 120 - 2 = 478 → +74
      assert Decimal.equal?(trade.realized_pnl_abs, Decimal.new("74"))
    end
  end

  # The queue is the security's across portfolios (the ADR-0015 amendment of
  # 2026-10-09); a split is booked one row per positioned portfolio
  # (ADR-0028 §1). Exact Decimal identities, one at a time.
  defp in_portfolio(tx, portfolio_id, id),
    do: Map.merge(tx, %{portfolio_id: portfolio_id, id: id})

  defp split(date, numerator, denominator, portfolio_id, id) do
    %{
      type: "split",
      date: date,
      quantity: nil,
      price: nil,
      split_ratio_numerator: numerator,
      split_ratio_denominator: denominator,
      portfolio_id: portfolio_id,
      id: id
    }
  end

  # User story (ADR-0028 §3: a split rounds each lot once and the position
  # once, so the lots can sum to a hair less than the shares held):
  # As the operator who sells a whole position after a split,
  # I want the closed trade to carry the sale's fees and taxes as I booked
  # them,
  # so that the last digits of a rounding never restate my booking.
  #
  # Acceptance criteria:
  # - Three buys of 10 and a 1:7 split leave lots of 1.428571 and a position
  #   of 4.285714. Selling it with fees 8 and taxes 32 reads 8.00 and 32.00,
  #   on an available trade and on one whose lots lack a leg.
  # - Ten such buys, 13 of the 14.285714 sold first: the 1.285714 left meet
  #   one lot of 1.28571. The rounding of the nine lots sold before is in
  #   that gap, and the costs stay as booked too.
  # - A sale of more than the split left is still an over-sell: of 5 sold,
  #   4.285713 are closed, and the trade carries their share.
  test "a sale of all a split left carries the costs as booked" do
    history = fn count, opts ->
      buys = for n <- 1..count, do: buy(Date.new!(2026, 1, n), "10", "100.00", opts)

      Enum.map(Enum.with_index(buys, 1), fn {buy, id} -> in_portfolio(buy, :a, id) end) ++
        [split(~D[2026-02-02], 1, 7, :a, 100)]
    end

    sale = fn date, quantity, id ->
      date |> sell(quantity, "710.00", fees: "8.00", taxes: "32.00") |> in_portfolio(:a, id)
    end

    whole = sale.(~D[2026-03-02], "4.285714", 101)

    assert %{closed_trades: [trade]} = TradeMatcher.match(history.(3, []) ++ [whole])
    assert Decimal.equal?(trade.quantity, Decimal.new("4.285713"))
    assert {trade.sell_fees, trade.sell_taxes} == {Decimal.new("8.00"), Decimal.new("32.00")}

    assert %{closed_trades: [unavailable]} =
             TradeMatcher.match(history.(3, currency_code: "EUR") ++ [whole])

    assert unavailable.unavailable_reason == :missing_settlement_leg

    assert {unavailable.sell_fees, unavailable.sell_taxes} ==
             {Decimal.new("8.00"), Decimal.new("32.00")}

    in_two = [
      sale.(~D[2026-03-02], "13", 101),
      sale.(~D[2026-03-03], "1.285714", 102)
    ]

    assert %{closed_trades: [_first, last]} = TradeMatcher.match(history.(10, []) ++ in_two)
    assert Decimal.equal?(last.quantity, Decimal.new("1.28571"))
    assert {last.sell_fees, last.sell_taxes} == {Decimal.new("8.00"), Decimal.new("32.00")}

    over = sale.(~D[2026-03-02], "5", 101)
    assert %{closed_trades: [part]} = TradeMatcher.match(history.(3, []) ++ [over])
    # 8 x 4.285713 / 5 and 32 x 4.285713 / 5.
    assert Decimal.equal?(part.sell_fees, Decimal.new("6.8571408"))
    assert Decimal.equal?(part.sell_taxes, Decimal.new("27.4285632"))
  end

  # User story (security review 2026-10-12, K09):
  # As the operator holding one security in two portfolios,
  # I want a split to scale every open lot of the security's FIFO queue once,
  # whatever portfolio label the lot carries,
  # so that the pooled queue and the split's scaling agree and the closed
  # trades follow the shares actually held.
  #
  # Acceptance criteria:
  # - A split booked for portfolio A only scales a lot labelled B that a
  #   sale in B left open: 10 at 100 becomes 20 at 50, and A's sale of 20
  #   at 55 closes it for exactly +100 with no orphan sell.
  # - The rows of one split event, one per portfolio on the same date with
  #   the same ratio, scale each lot once, never once per row.
  # - After the split, a sale in one portfolio consumes another portfolio's
  #   scaled lot at its post-split cost.
  describe "a split over the security's pooled queue (K09)" do
    test "a split booked for one portfolio scales the lot another portfolio's label carries" do
      result =
        TradeMatcher.match([
          in_portfolio(buy(~D[2026-02-02], "10", "100"), :a, 1),
          in_portfolio(buy(~D[2026-02-03], "10", "100"), :b, 2),
          in_portfolio(sell(~D[2026-02-04], "10", "110"), :b, 3),
          split(~D[2026-03-02], 2, 1, :a, 4),
          in_portfolio(sell(~D[2026-03-05], "20", "55"), :a, 5)
        ])

      assert result.open_lots == []
      assert result.orphan_sells == []
      assert [b_trade, a_trade] = result.closed_trades

      assert Decimal.equal?(b_trade.quantity, Decimal.new("10"))
      assert Decimal.equal?(b_trade.realized_pnl_abs, Decimal.new("100"))

      assert Decimal.equal?(a_trade.quantity, Decimal.new("20"))
      assert Decimal.equal?(a_trade.avg_buy_price, Decimal.new("50"))
      assert Decimal.equal?(a_trade.basis, Decimal.new("1000"))
      assert Decimal.equal?(a_trade.proceeds, Decimal.new("1100"))
      assert Decimal.equal?(a_trade.realized_pnl_abs, Decimal.new("100"))
    end

    test "the rows of one split event scale each lot once" do
      result =
        TradeMatcher.match([
          in_portfolio(buy(~D[2026-02-02], "10", "100"), :a, 1),
          in_portfolio(buy(~D[2026-02-03], "10", "100"), :b, 2),
          split(~D[2026-03-02], 2, 1, :a, 3),
          split(~D[2026-03-02], 2, 1, :b, 4)
        ])

      assert [lot_a, lot_b] = result.open_lots

      for lot <- [lot_a, lot_b] do
        assert Decimal.equal?(lot.quantity, Decimal.new("20"))
        assert Decimal.equal?(lot.original_quantity, Decimal.new("20"))
        assert Decimal.equal?(lot.buy_price, Decimal.new("50"))
      end
    end

    test "after the split a sale in one portfolio consumes another's scaled lot at its cost" do
      result =
        TradeMatcher.match([
          in_portfolio(buy(~D[2026-02-02], "10", "100"), :a, 1),
          in_portfolio(buy(~D[2026-02-03], "10", "80"), :b, 2),
          split(~D[2026-03-02], 2, 1, :a, 3),
          split(~D[2026-03-02], 2, 1, :b, 4),
          in_portfolio(sell(~D[2026-03-05], "20", "55"), :b, 5),
          in_portfolio(sell(~D[2026-03-06], "20", "60"), :a, 6)
        ])

      assert result.open_lots == []
      assert result.orphan_sells == []
      assert [b_trade, a_trade] = result.closed_trades

      # B's sale takes A's older lot: 20 at 50, basis 1000, proceeds 1100.
      assert Decimal.equal?(b_trade.avg_buy_price, Decimal.new("50"))
      assert Decimal.equal?(b_trade.realized_pnl_abs, Decimal.new("100"))

      # A's sale takes B's lot: 20 at 40, basis 800, proceeds 1200.
      assert Decimal.equal?(a_trade.avg_buy_price, Decimal.new("40"))
      assert Decimal.equal?(a_trade.basis, Decimal.new("800"))
      assert Decimal.equal?(a_trade.realized_pnl_abs, Decimal.new("400"))
    end
  end
end
