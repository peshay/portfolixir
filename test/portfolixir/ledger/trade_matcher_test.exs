defmodule Portfolixir.Ledger.TradeMatcherTest do
  # The first-in, first-out matching of a security's buys and sales, on plain
  # rows. Which currency a closed trade is in is closed_trade_currency_test;
  # what holds of any history is ledger_property_test.
  use ExUnit.Case, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, assert_decimal: 3]

  alias Portfolixir.Ledger.TradeMatcher

  defp trade(type, date, quantity, price, opts) do
    %{
      type: type,
      date: date,
      quantity: Decimal.new(quantity),
      price: Decimal.new(price),
      fees: Decimal.new(Keyword.get(opts, :fees, "0")),
      taxes: Decimal.new(Keyword.get(opts, :taxes, "0")),
      currency_code: Keyword.get(opts, :currency_code, "USD")
    }
  end

  defp buy(date, quantity, price, opts \\ []), do: trade("buy", date, quantity, price, opts)
  defp sell(date, quantity, price, opts \\ []), do: trade("sell", date, quantity, price, opts)

  # A booking's figures in another currency its stored legs reach.
  defp leg(price, fees, taxes) do
    %{unit_price: Decimal.new(price), fees: Decimal.new(fees), taxes: Decimal.new(taxes)}
  end

  defp in_portfolio(tx, portfolio, id), do: Map.merge(tx, %{portfolio_id: portfolio, id: id})

  defp split(date, numerator, denominator, portfolio, id) do
    %{
      type: "split",
      date: date,
      quantity: nil,
      price: nil,
      split_ratio_numerator: numerator,
      split_ratio_denominator: denominator,
      portfolio_id: portfolio,
      id: id
    }
  end

  # A figure's plain digits.
  defp plain(figure), do: figure |> Decimal.normalize() |> Decimal.to_string(:normal)

  # User story:
  # As a local portfolio maintainer,
  # I want my buys and sales of a security matched into trades, oldest lot
  # first,
  # so that I see what each round trip brought and what is still open without
  # doing the maths by hand.
  #
  # Acceptance criteria:
  # - A buy alone is an open lot; a sale of all of it closes it, net of the
  #   fees; of part of it, leaves the rest open at its price.
  # - A sale across two lots is one trade at the weighted buy price; a lot
  #   sold in part is the first the next sale takes.
  # - A sale without an earlier buy, or the part of one beyond what was held,
  #   closes nothing and is named.
  test "a sale closes the oldest lots it covers and the rest is named" do
    [jan, feb, mar, apr] = [~D[2026-01-10], ~D[2026-02-10], ~D[2026-03-10], ~D[2026-04-10]]

    # The bookings; the open lots (day, quantity, price), the closed trades
    # (days, holding days, quantity, prices, result) and the quantities no lot
    # covered.
    rows = [
      {"nothing booked", [], [], [], []},
      {"a buy", [buy(jan, "10", "100")], [{jan, "10", "100"}], [], []},
      {"all of it sold", [buy(jan, "10", "100", fees: "5"), sell(apr, "10", "150", fees: "5")],
       [], [{jan, apr, 90, "10", "100", "150", "490"}], []},
      {"part of it sold", [buy(jan, "10", "100"), sell(feb, "4", "120")], [{jan, "6", "100"}],
       [{jan, feb, 31, "4", "100", "120", "80"}], []},
      # 5 at 100 and 3 at 200: 1,100 / 8; 5 days x 59 and 3 x 28 are 47.375.
      {"a sale across two lots",
       [buy(jan, "5", "100"), buy(feb, "5", "200"), sell(mar, "8", "250")], [{feb, "2", "200"}],
       [{jan, mar, 47, "8", "137.5", "250", "900"}], []},
      # 6 at 100 and 2 at 200: 1,000 / 8; 6 days x 90 and 2 x 59 are 82.25.
      {"a lot sold in part goes first again",
       [
         buy(jan, "10", "100"),
         buy(feb, "10", "200"),
         sell(mar, "4", "250"),
         sell(apr, "8", "150")
       ], [{feb, "8", "200"}],
       [
         {jan, mar, 59, "4", "100", "250", "600"},
         {jan, apr, 82, "8", "125", "150", "200"}
       ], []},
      {"a sale before any buy", [sell(jan, "5", "100"), buy(feb, "3", "120")],
       [{feb, "3", "120"}], [], ["5"]},
      {"more sold than bought", [buy(jan, "2", "100"), sell(feb, "5", "120")], [],
       [{jan, feb, 31, "2", "100", "120", "40"}], ["3"]}
    ]

    matched =
      for {name, bookings, _lots, _trades, _orphans} <- rows do
        result = TradeMatcher.match(bookings)

        {name, bookings,
         for(
           lot <- result.open_lots,
           do: {lot.open_date, plain(lot.quantity), plain(lot.buy_price)}
         ),
         for(
           trade <- result.closed_trades,
           do:
             {trade.open_date, trade.close_date, trade.holding_period_days, plain(trade.quantity),
              plain(trade.avg_buy_price), plain(trade.avg_sell_price),
              plain(trade.realized_pnl_abs)}
         ), for(orphan <- result.orphan_sells, do: plain(orphan.quantity))}
      end

    assert matched == rows
  end

  # User story:
  # As the operator with an imported history, where part of what I sold was
  # delivered in and part was bought,
  # I want the closed trade to carry the sale's fees and taxes for the shares
  # it closes only,
  # so that its result is not lowered by the costs of shares that are in none
  # of the figures.
  #
  # Acceptance criteria:
  # - 20 sold at 110 with fees 8 and taxes 32, 5 of them bought at 100: the
  #   trade of 5 carries a quarter of each, 2 and 8, so its proceeds are 540
  #   and its result is 40, 8 % of the 500 paid; 15 are named as not covered.
  # - A trade a lot of which has no leg in the sale's currency keeps its
  #   sale's own figures for the shares it closes: the same 2, 8 and 540.
  # - A trade read in the cash its bookings moved takes the same share of the
  #   settlement leg's fees and taxes: 5 of 20 at 88 EUR less 1.60 and 6.40,
  #   less the 400 the lot settled, is 32. Where the lot's buy moved other
  #   cash than the sale, no such result is read.
  test "a sale larger than the shares bought charges its trade the matched share of its costs" do
    sale = sell(~D[2026-02-01], "20", "110.00", fees: "8.00", taxes: "32.00")

    assert %{closed_trades: [trade], orphan_sells: [orphan]} =
             TradeMatcher.match([buy(~D[2026-01-01], "5", "100.00"), sale])

    assert_decimal(trade.quantity, "5")
    assert_decimal(trade.basis, "500")
    assert_decimal(trade.realized_pnl_abs, "40")
    assert_decimal(trade.realized_pnl_pct, "0.08")
    assert_decimal(orphan.quantity, "15")

    legless = buy(~D[2026-01-01], "5", "80.00", currency_code: "EUR")
    assert %{closed_trades: [unavailable]} = TradeMatcher.match([legless, sale])
    assert unavailable.unavailable_reason == :missing_settlement_leg

    for {name, trade} <- [available: trade, unavailable: unavailable] do
      assert_decimal(trade.sell_fees, "2", name)
      assert_decimal(trade.sell_taxes, "8", name)
      assert_decimal(trade.proceeds, "540", name)
    end

    settled = &Map.merge(&1, %{cash_currency: "EUR", legs: &2})
    lot = settled.(legless, %{"USD" => leg("100.00", "0", "0")})
    sale = settled.(sale, %{"EUR" => leg("88.00", "6.40", "25.60")})

    assert %{closed_trades: [trade]} = TradeMatcher.match([lot, sale])
    assert_decimal(trade.realized_pnl_abs, "40")
    assert %{currency_code: "EUR", realized: realized} = trade.cash_result
    assert_decimal(realized, "32")

    assert %{closed_trades: [trade]} = TradeMatcher.match([%{lot | cash_currency: "CHF"}, sale])
    assert trade.cash_result == nil
  end

  # User story (#984):
  # As the operator asking whether a trade was worth it,
  # I want each closed round trip to name the lots it consumed,
  # so that its annualized return can run over the trade's own flows, each
  # lot's buy at its own day, instead of one averaged day.
  #
  # Acceptance criteria:
  # - `lots` are oldest first, each with its day, the quantity taken and its
  #   cost: quantity x price and that part of the lot's fees and taxes. Half
  #   the second lot carries half its fees.
  # - The costs add up to the trade's basis (exactly here, where every share
  #   terminates; see `consumed_lot/1`).
  # - The trade's other fields, value for value.
  test "a closed trade names its consumed lots with their prorated cost" do
    transactions = [
      buy(~D[2025-01-01], "10", "100.00", fees: "10", taxes: "2"),
      buy(~D[2025-07-01], "10", "200.00", fees: "4"),
      sell(~D[2026-03-01], "15", "250.00", fees: "6", taxes: "1.50")
    ]

    assert %{closed_trades: [trade]} = TradeMatcher.match(transactions)

    # 10 x 100 + 10 + 2, and 5 x 200 + 4 / 2.
    assert Enum.map(trade.lots, &{&1.open_date, plain(&1.quantity), plain(&1.cost)}) == [
             {~D[2025-01-01], "10", "1012"},
             {~D[2025-07-01], "5", "1002"}
           ]

    {figures, others} =
      trade |> Map.delete(:lots) |> Enum.split_with(&is_struct(elem(&1, 1), Decimal))

    assert Map.new(others) == %{
             open_date: ~D[2025-01-01],
             close_date: ~D[2026-03-01],
             holding_period_days: 364,
             currency_code: "USD",
             unavailable_reason: nil,
             lots_missing_leg: [],
             # Plain rows name no cash account, so no cash result is read.
             cash_result: nil
           }

    figures = Map.new(figures)
    average = Decimal.div(Decimal.new("2000"), Decimal.new("15"))
    assert_decimal(figures.avg_buy_price, average)
    assert_decimal(figures.realized_pnl_pct, Decimal.div(Decimal.new("1728.5"), 2014))

    assert Map.new(Map.drop(figures, [:avg_buy_price, :realized_pnl_pct]), fn {field, figure} ->
             {field, plain(figure)}
           end) == %{
             quantity: "15",
             avg_sell_price: "250",
             buy_fees: "12",
             buy_taxes: "2",
             sell_fees: "6",
             sell_taxes: "1.5",
             basis: "2014",
             proceeds: "3742.5",
             realized_pnl_abs: "1728.5"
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
    booked = {Decimal.new("8.00"), Decimal.new("32.00")}

    assert %{closed_trades: [trade]} = TradeMatcher.match(history.(3, []) ++ [whole])
    assert_decimal(trade.quantity, "4.285713")
    assert {trade.sell_fees, trade.sell_taxes} == booked

    assert %{closed_trades: [unavailable]} =
             TradeMatcher.match(history.(3, currency_code: "EUR") ++ [whole])

    assert unavailable.unavailable_reason == :missing_settlement_leg
    assert {unavailable.sell_fees, unavailable.sell_taxes} == booked

    in_two = [sale.(~D[2026-03-02], "13", 101), sale.(~D[2026-03-03], "1.285714", 102)]
    assert %{closed_trades: [_first, last]} = TradeMatcher.match(history.(10, []) ++ in_two)
    assert_decimal(last.quantity, "1.28571")
    assert {last.sell_fees, last.sell_taxes} == booked

    over = sale.(~D[2026-03-02], "5", 101)
    assert %{closed_trades: [part]} = TradeMatcher.match(history.(3, []) ++ [over])
    # 8 x 4.285713 / 5 and 32 x 4.285713 / 5.
    assert_decimal(part.sell_fees, "6.8571408")
    assert_decimal(part.sell_taxes, "27.4285632")
  end

  # User story (security review 2026-10-12, K09; the queue is the security's
  # across portfolios, ADR-0015's amendment of 2026-10-09):
  # As the operator holding one security in two portfolios,
  # I want a split to scale every open lot of the security, whatever portfolio
  # it was bought for,
  # so that the closed trades follow the shares actually held.
  #
  # Acceptance criteria (each split 2:1, booked for A):
  # - A lot of B's that B's own sale left open is scaled too: A's sale of 20
  #   at 55 closes it at 50, +100, and no sale is left uncovered.
  # - Booked for both, a sale in one portfolio takes the other's scaled lot at
  #   its price: B sells A's older one at 50, A sells B's at 40.
  # - A lot booked at 80 EUR, 100 USD by its leg, and sold in dollars costs
  #   50 USD a share: the leg's price is split too.
  test "a split scales the lots of every portfolio, and any sale takes them" do
    [bought, sold, day] = [~D[2026-02-02], ~D[2026-02-04], ~D[2026-03-02]]
    older = in_portfolio(buy(bought, "10", "100"), :a, 1)

    rows = [
      {"booked for one portfolio",
       [
         older,
         in_portfolio(buy(~D[2026-02-03], "10", "100"), :b, 2),
         in_portfolio(sell(sold, "10", "110"), :b, 3),
         split(day, 2, 1, :a, 4),
         in_portfolio(sell(~D[2026-03-05], "20", "55"), :a, 5)
       ], [~w(10 100 1000 1100 100), ~w(20 50 1000 1100 100)]},
      {"booked for both",
       [
         older,
         in_portfolio(buy(~D[2026-02-03], "10", "80"), :b, 2),
         split(day, 2, 1, :a, 3),
         split(day, 2, 1, :b, 4),
         in_portfolio(sell(~D[2026-03-05], "20", "55"), :b, 5),
         in_portfolio(sell(~D[2026-03-06], "20", "60"), :a, 6)
       ], [~w(20 50 1000 1100 100), ~w(20 40 800 1200 400)]},
      {"booked in euros, sold in dollars",
       [
         bought
         |> buy("10", "80", currency_code: "EUR")
         |> Map.put(:legs, %{"USD" => leg("100", "0", "0")})
         |> in_portfolio(:a, 1),
         split(day, 2, 1, :a, 2),
         in_portfolio(sell(~D[2026-03-05], "20", "60"), :a, 3)
       ], [~w(20 50 1000 1200 200)]}
    ]

    for {name, bookings, expected} <- rows do
      assert %{open_lots: [], orphan_sells: [], closed_trades: trades} =
               TradeMatcher.match(bookings)

      shown =
        for t <- trades,
            do:
              Enum.map(
                [t.quantity, t.avg_buy_price, t.basis, t.proceeds, t.realized_pnl_abs],
                &plain/1
              )

      assert shown == expected, name
    end
  end

  # Acceptance criteria (K09; ADR-0028 §1: a split is one row per portfolio):
  # the rows of one split event scale each lot once, its original quantity
  # included, never once per row.
  test "the rows of one split event scale each lot once" do
    result =
      TradeMatcher.match([
        in_portfolio(buy(~D[2026-02-02], "10", "100"), :a, 1),
        in_portfolio(buy(~D[2026-02-03], "10", "100"), :b, 2),
        split(~D[2026-03-02], 2, 1, :a, 3),
        split(~D[2026-03-02], 2, 1, :b, 4)
      ])

    scaled = {"20", "20", "50"}

    assert Enum.map(
             result.open_lots,
             &{plain(&1.quantity), plain(&1.original_quantity), plain(&1.buy_price)}
           ) == [scaled, scaled]
  end
end
