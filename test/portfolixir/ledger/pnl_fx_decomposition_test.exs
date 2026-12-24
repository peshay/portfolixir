defmodule Portfolixir.Ledger.PnlFxDecompositionTest do
  # What a holding and an open lot of a security in another currency cost, and
  # the split of their result into price and currency return (ADR-0033, #569;
  # ADR-0036, risk tier). Every figure is synthetic: a euro portfolio, a
  # dollar share bought at 100 USD while a dollar was 0.80 EUR.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3]

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      add_depot: 2,
      base_world: 0,
      book!: 3,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      delivery!: 6,
      put_quote!: 3,
      put_rate!: 3,
      security_transfer!: 6,
      split!: 3
    ]

  alias Portfolixir.Ledger

  setup do
    %{
      world: base_world(),
      dollar: create_security!(name: "Synthetic US Equity", ticker: "SUS", currency: "USD")
    }
  end

  @bought ~D[2026-01-15]
  @quoted ~D[2026-07-31]

  defp at(rate), do: [fx_rates: %{"USD" => Decimal.new(rate)}]

  # 10 at 100 USD, settled 800 EUR, or `trade`'s figures.
  defp buy_in_dollars!(world, security, trade \\ []) do
    figures = [quantity: "10", price: "100", settled: "800", gross: "800", date: @bought]
    cross_trade!(world, security, Keyword.merge(figures, trade))
  end

  # 10 bought at 80 EUR, as an import states it; the legs where it had a rate.
  @in_euros %{quantity: "10", price: "80"}
  @legs %{security_amount: "1000", settlement_amount: "800", settlement_fx_rate: "0.80"}

  # Two more shares, booked `attrs` say how.
  defp two_more!(world, security, %{type: type} = attrs) do
    ids = %{securities_account_id: world.depot.id, security_id: security.id}
    ids = if type == "buy", do: Map.put(ids, :cash_account_id, world.cash.id), else: ids
    figures = %{date: ~D[2026-02-02], quantity: "2"}
    book!(world, type, ids |> Map.merge(figures) |> Map.merge(Map.delete(attrs, :type)))
  end

  # The figures `expected` names, compared by value; a reason, a code or an
  # absent figure as it is.
  defp assert_figures(row, expected, label) do
    for {field, figure} <- expected do
      if is_binary(figure) and field not in [:base_currency, :currency_code],
        do: assert_decimal(Map.fetch!(row, field), figure, "#{label}, #{field}"),
        else: assert(Map.fetch!(row, field) == figure, "#{label}, #{field}")
    end
  end

  # User story (ADR-0033, #569):
  # As a local portfolio maintainer holding a dollar share bought through a
  # euro account,
  # I want its result split into a price return and a currency return that add
  # up to the euro total,
  # so that a move of the price and a move of the rate are never one
  # misleading number, and a position that lost me euros is not shown as a
  # gain without the reason.
  #
  # Acceptance criteria (10 at 100 USD for 800 EUR, quoted at 110):
  # - The cost is in dollars, the base cost the euros paid; the result in
  #   dollars is +100 whatever the rate.
  # - At 0.90: price (1,100 - 1,000) x 0.90 = 90, currency 1,000 x 0.90 - 800
  #   = 100, total 190; as percentages of the 800 paid 11.25, 12.5 and 23.75.
  # - At 0.70 the price return is up, the currency return down, the total -30.
  # - Without a rate there is no split, with its reason; the dollars stay.
  # - A euro share in the same portfolio has a currency return of zero, and
  #   needs no rate.
  # - The two positions' totals are the market value less the cost in euros.
  # - The security's own rows carry the portfolio's figures, and so does its
  #   open lot, whose cost is in the euros of the account that paid it.
  test "a holding's result splits into price and currency return",
       %{world: world, dollar: dollar} do
    euro = create_security!(name: "Synthetic EU Equity", ticker: "SEU")
    buy_in_dollars!(world, dollar)
    buy!(world, euro, quantity: "10", price: "100")
    put_quote!(dollar, @quoted, "110")
    put_quote!(euro, @quoted, "120")

    in_dollars = %{
      cost_basis: "1000",
      avg_cost: "100",
      market_value: "1100",
      unrealized_pnl_abs: "100",
      base_cost: "800",
      base_currency: "EUR"
    }

    split = %{decomposed: true, undecomposed_reason: nil}

    in_euros =
      Map.merge(split, %{
        base_currency: "EUR",
        base_cost: "1000",
        unrealized_pnl_abs: "200",
        price_return_abs: "200",
        currency_return_abs: "0",
        total_return_base_abs: "200"
      })

    rows = [
      {"0.90", at("0.90"),
       Map.merge(split, %{
         price_return_abs: "90",
         currency_return_abs: "100",
         total_return_base_abs: "190",
         price_return_pct: "0.1125",
         currency_return_pct: "0.125",
         total_return_base_pct: "0.2375"
       }), "390"},
      {"0.70", at("0.70"),
       Map.merge(split, %{
         price_return_abs: "70",
         currency_return_abs: "-100",
         total_return_base_abs: "-30"
       }), "170"},
      {"no rate", [],
       %{
         decomposed: false,
         undecomposed_reason: :missing_fx,
         price_return_abs: nil,
         currency_return_abs: nil,
         total_return_base_abs: nil
       }, nil}
    ]

    for {name, opts, expected, total} <- rows do
      holdings = Ledger.holdings_for_portfolio(world.portfolio.id, opts)
      [of_dollar, of_euro] = for s <- [dollar, euro], do: row_of(holdings, s)
      assert_figures(of_dollar, Map.merge(in_dollars, expected), name)
      assert_figures(of_euro, in_euros, name)

      own = [latest_price: Decimal.new("110")] ++ opts
      assert [row] = Ledger.holdings_for_security(dollar.id, own)
      assert_figures(row, Map.merge(in_dollars, expected) |> Map.delete(:market_value), name)

      assert [lot] = Ledger.list_trades_for_security(dollar.id, opts).open_lots
      of_lot = Map.drop(in_dollars, [:cost_basis, :avg_cost, :market_value])
      assert_figures(lot, Map.merge(of_lot, expected), "#{name}, its open lot")

      if total do
        rate = opts[:fx_rates]["USD"]
        value = Decimal.add(Decimal.mult(of_dollar.market_value, rate), of_euro.market_value)
        cost = Decimal.add(of_dollar.base_cost, of_euro.base_cost)
        both = Decimal.add(of_dollar.total_return_base_abs, of_euro.total_return_base_abs)
        assert_decimal(both, Decimal.sub(value, cost), name)
        assert_decimal(both, total, name)
      end
    end
  end

  # User story (ADR-0033, the first day's phantom gain):
  # As a maintainer who imported a purchase of a dollar share booked in euros,
  # I want a price and a rate that did not move to read as no return at all,
  # so that the gain a comparison of euros with dollars invents never comes
  # back.
  #
  # Acceptance criteria: with the stored rate of the day bought the cost is
  # 1,000 USD, not 800, and every part of the result is zero.
  test "a purchase without any movement since reads zero in every part",
       %{world: world, dollar: dollar} do
    # A rate day of this module's own: a rate is one row per currency and day.
    put_rate!("USD", ~D[2023-08-17], "1.25")
    account_trade!(world, "buy", dollar, @bought, Map.merge(@in_euros, @legs))
    put_quote!(dollar, @bought, "100")

    assert [row] = Ledger.holdings_for_portfolio(world.portfolio.id)

    zero = ~w(price_return_abs currency_return_abs total_return_base_abs unrealized_pnl_abs
              unrealized_pnl_pct)a

    expected = %{cost_basis: "1000", avg_cost: "100", decomposed: true}
    assert_figures(row, Map.merge(expected, Map.new(zero, &{&1, "0"})), "day one")
  end

  # User story (a delivery without a price moves its shares at zero cost,
  # docs/handbook/transactions.md, "Holdings Calculation"; #1142):
  # As a maintainer whose dollar position receives shares that cost nothing,
  # I want them at a cost of 0 whatever currency the booking is in,
  # so that two free shares booked in euros do not take away the cost and the
  # gain of the eight I paid for.
  #
  # Acceptance criteria (8 at 50 USD for 320 EUR, 2 more at no cost, quoted at
  # 60, a dollar 0.90 EUR): 10 shares at 400 USD, 40 each, +200 USD; price
  # return 180, currency return 40, total 220 EUR; on the portfolio's and the
  # security's rows.
  test "shares that cost nothing join a position at a cost of zero", %{world: world} do
    free = [
      {"a delivery without a price, in dollars",
       %{type: "inbound_delivery", currency_code: "USD"}},
      {"a delivery without a price, in euros", %{type: "inbound_delivery"}},
      {"a delivery at a price of 0, in euros", %{type: "inbound_delivery", price: "0"}},
      {"a buy at a price of 0, in euros", %{type: "buy", price: "0"}},
      {"a buy whose cash is its fee, in euros",
       %{type: "buy", price: "0", fees: "4.95", gross_amount: "4.95"}}
    ]

    for {name, booking} <- free do
      security = create_security!(name: name, ticker: nil, currency: "USD")
      buy_in_dollars!(world, security, quantity: "8", price: "50", settled: "320", gross: "320")
      two_more!(world, security, booking)
      put_quote!(security, @quoted, "60")

      own = [latest_price: Decimal.new("60")] ++ at("0.90")
      holdings = Ledger.holdings_for_portfolio(world.portfolio.id, at("0.90"))
      assert [of_security] = Ledger.holdings_for_security(security.id, own)

      for row <- [row_of(holdings, security), of_security] do
        assert_figures(
          row,
          %{
            quantity: "10",
            cost_basis: "400",
            avg_cost: "40",
            unrealized_pnl_abs: "200",
            undecomposed_reason: nil,
            base_cost: "320",
            price_return_abs: "180",
            currency_return_abs: "40",
            total_return_base_abs: "220"
          },
          name
        )
      end
    end
  end

  # User story (ADR-0033, hard requirement 4: honesty over availability):
  # As a maintainer with a booking whose cost in the security's currency
  # cannot be known,
  # I want the cost and the result left unavailable with the reason,
  # so that neither a comparison of euros with dollars nor a price rounded to
  # 0.00 passes for a figure.
  #
  # Acceptance criteria:
  # - An import in euros without its legs: no cost, average or result in
  #   dollars; the euros paid and the market value stay.
  # - Beside a known purchase, a buy at 0.00 with a cash of 4.00 EUR and a
  #   delivery without a price that settled 80.00 EUR take the cost away.
  test "a holding without a cost in its own currency says so", %{world: world} do
    unknown = %{
      cost_basis: nil,
      avg_cost: nil,
      unrealized_pnl_abs: nil,
      unrealized_pnl_pct: nil,
      decomposed: false,
      undecomposed_reason: :missing_native_cost
    }

    rows = [
      {"an import without its legs", &account_trade!(world, "buy", &1, @bought, @in_euros),
       %{base_cost: "800", base_currency: "EUR", market_value: "1100"}},
      {"a buy at 0.00 with a cash of 4.00",
       fn security ->
         buy_in_dollars!(world, security)
         rounded = %{quantity: "1000", price: "0.00", gross_amount: "4.00"}
         two_more!(world, security, Map.put(rounded, :type, "buy"))
       end, %{quantity: "1010"}},
      {"a delivery that settled 80.00",
       fn security ->
         buy_in_dollars!(world, security)
         two_more!(world, security, %{type: "inbound_delivery", settlement_amount: "80.00"})
       end, %{quantity: "12"}}
    ]

    for {name, book, known} <- rows do
      security = create_security!(name: name, ticker: nil, currency: "USD")
      book.(security)
      put_quote!(security, @quoted, "110")

      holdings = Ledger.holdings_for_portfolio(world.portfolio.id, at("0.90"))
      assert_figures(row_of(holdings, security), Map.merge(unknown, known), name)
    end
  end

  # User story (ADR-0033, requirement 5: no figure of two currencies):
  # As a maintainer who paid for a dollar share from a dollar account of a
  # euro portfolio, for all of it or for a part,
  # I want the split reported unavailable, because not all of it was paid in
  # euros,
  # so that dollars never pass for euros, nor a sum of both for either.
  #
  # Acceptance criteria (quoted at 110, a dollar 0.90 EUR):
  # - The cost and the result in dollars stay. The base cost is the dollars
  #   paid where all of it was paid in dollars, and none where the shares were
  #   paid in both, by a transfer between depots or a delivery; a later buy in
  #   euros does not bring it back.
  # - A bought lot stands by itself: one paid in euros has its split, one paid
  #   in dollars none. Shares delivered in are no lot.
  test "a position not paid in the base currency alone has no split", %{world: world} do
    names = [cash_name: "Dollar Cash", depot_name: "Dollar Depot"]
    in_dollars = Map.merge(world, add_depot(world.portfolio, [cash_currency: "USD"] ++ names))
    dollars = [quantity: "10", price: "100", currency: "USD", date: @bought]
    pay_dollars! = &buy!(in_dollars, &1, dollars)

    # The bookings; the holding's cost and result in dollars and its base cost;
    # each lot's base cost, its currency, result in dollars and total return.
    rows = [
      {"all in dollars", pay_dollars!, {"1000", "100", "1000", "USD"},
       [{"1000", "USD", "100", nil}]},
      {"in euros, and in dollars in another depot",
       fn security ->
         buy_in_dollars!(world, security)
         pay_dollars!.(security)
         into = world.depot
         security_transfer!(world, in_dollars.depot, into, security, "10", ~D[2026-02-02])
       end, {"2000", "200", nil, nil},
       [{"800", "EUR", "100", "190"}, {"1000", "USD", "100", nil}]},
      {"in euros, delivered in dollars, in euros again",
       fn security ->
         buy_in_dollars!(world, security)
         at_100 = [price: "100", currency_code: "USD"]
         delivery!(world, "inbound_delivery", security, "5", ~D[2026-02-02], at_100)
         buy_in_dollars!(world, security, date: ~D[2026-02-03])
       end, {"2500", "250", nil, nil},
       [{"800", "EUR", "100", "190"}, {"800", "EUR", "100", "190"}]}
    ]

    no_split = %{
      decomposed: false,
      undecomposed_reason: :missing_base_cost,
      price_return_abs: nil,
      currency_return_abs: nil,
      total_return_base_abs: nil
    }

    for {name, book, {cost, gain, base_cost, base_currency}, lots} <- rows do
      security = create_security!(name: name, ticker: nil, currency: "USD")
      book.(security)
      put_quote!(security, @quoted, "110")

      holdings = Ledger.holdings_for_portfolio(world.portfolio.id, at("0.90"))
      paid = %{cost_basis: cost, base_cost: base_cost, base_currency: base_currency}
      expected = Map.merge(no_split, Map.put(paid, :unrealized_pnl_abs, gain))
      assert_figures(row_of(holdings, security), expected, name)

      open_lots = Ledger.list_trades_for_security(security.id, at("0.90")).open_lots
      assert {name, length(open_lots)} == {name, length(lots)}

      for {lot, {base_cost, base_currency, gain, total}} <- Enum.zip(open_lots, lots) do
        paid = %{base_cost: base_cost, base_currency: base_currency, unrealized_pnl_abs: gain}
        split = if total, do: %{decomposed: true, total_return_base_abs: total}, else: no_split
        assert_figures(lot, Map.merge(split, paid), "#{name}, the lot paid #{base_currency}")
      end
    end
  end

  # User story (ADR-0033, hard requirement 4: honesty over availability):
  # As the agent booking a delivery with the amount it settled for and no cash
  # account,
  # I want that amount read in the booking's own currency where that is not
  # the share's, and in none where it is,
  # so that an amount whose currency nobody named passes for no figure.
  #
  # Acceptance criteria (10 dollar shares, settled 800, quoted at 110, a
  # dollar 0.90 EUR): priced at 80 EUR they cost 800 EUR and return 190;
  # priced at 100 USD they have no base cost and no split.
  test "a settlement without an account is in the booking's currency, or in none",
       %{world: world} do
    rows = [
      {"priced in euros", [price: "80", security_amount: "1000"],
       %{base_cost: "800", base_currency: "EUR", decomposed: true, total_return_base_abs: "190"}},
      {"priced in dollars", [price: "100", currency_code: "USD"],
       %{
         base_cost: nil,
         base_currency: nil,
         decomposed: false,
         undecomposed_reason: :missing_base_cost,
         total_return_base_abs: nil
       }}
    ]

    for {name, priced, expected} <- rows do
      security = create_security!(name: name, ticker: nil, currency: "USD")
      settled = [settlement_amount: "800"] ++ priced
      delivery!(world, "inbound_delivery", security, "10", @bought, settled)
      put_quote!(security, @quoted, "110")

      holdings = Ledger.holdings_for_portfolio(world.portfolio.id, at("0.90"))
      expected = Map.put(expected, :cost_basis, "1000")
      assert_figures(row_of(holdings, security), expected, name)
    end
  end

  # User story (ADR-0033: the holdings carry a pair of costs):
  # As a maintainer selling part of a cross-currency position,
  # I want the sale to take the same part of the dollar and of the euro cost,
  # so that the split of what remains still adds up.
  #
  # Acceptance criteria (5 of 10 sold): 500 USD and 400 EUR of cost remain;
  # price (550 - 500) x 0.90 = 45, currency 500 x 0.90 - 400 = 50.
  test "a sale takes the same part of both costs", %{world: world, dollar: dollar} do
    buy_in_dollars!(world, dollar)

    cross_trade!(world, dollar,
      type: "sell",
      quantity: "5",
      price: "120",
      settled: "540",
      gross: "540",
      date: ~D[2026-03-01]
    )

    put_quote!(dollar, @quoted, "110")
    assert [row] = Ledger.holdings_for_portfolio(world.portfolio.id, at("0.90"))

    assert_figures(
      row,
      %{
        quantity: "5",
        cost_basis: "500",
        base_cost: "400",
        decomposed: true,
        price_return_abs: "45",
        currency_return_abs: "50",
        total_return_base_abs: "95"
      },
      "after the sale"
    )
  end

  # User story (ADR-0033, Consequences: a transfer between depots slices both
  # costs proportionally):
  # As a maintainer moving part of a dollar share to a second depot,
  # I want the euros it cost to move with the dollars it cost,
  # so that neither depot shows dollars as euros, and both together keep the
  # result.
  #
  # Acceptance criteria (4 of 10 moved, quoted at 110, a dollar 0.90 EUR):
  # - The 4 cost 400 USD and 320 EUR: price (440 - 400) x 0.90 = 36, currency
  #   400 x 0.90 - 320 = 40, total 76.
  # - The 6 left cost 600 USD and 480 EUR: 54, 60 and 114.
  test "a transfer hands on the same part of both costs", %{world: world, dollar: dollar} do
    names = [cash_name: "Second Cash", depot_name: "Second Depot"]
    second = add_depot(world.portfolio, names).depot
    buy_in_dollars!(world, dollar)
    security_transfer!(world, world.depot, second, dollar, "4", ~D[2026-02-02])
    put_quote!(dollar, @quoted, "110")

    holdings = Ledger.holdings_for_portfolio(world.portfolio.id, at("0.90"))

    for {name, depot, quantity, cost, base_cost, {price, currency, total}} <- [
          {"the shares moved", second, "4", "400", "320", {"36", "40", "76"}},
          {"the shares left", world.depot, "6", "600", "480", {"54", "60", "114"}}
        ] do
      assert_figures(
        Enum.find(holdings, &(&1.securities_account_id == depot.id)),
        %{
          quantity: quantity,
          cost_basis: cost,
          base_cost: base_cost,
          base_currency: "EUR",
          price_return_abs: price,
          currency_return_abs: currency,
          total_return_base_abs: total
        },
        name
      )
    end
  end

  # User story (ADR-0033, Consequences: a split leaves both costs invariant):
  # As a maintainer whose dollar share split,
  # I want the holding and its open lot to have cost the euros I paid, however
  # many shares they are now,
  # so that a split invents neither a gain nor a loss.
  #
  # Acceptance criteria (10 split 2:1, quoted at 55, a dollar 0.90 EUR): 20
  # shares for 800 EUR, price (1,100 - 1,000) x 0.90 = 90, currency
  # 1,000 x 0.90 - 800 = 100, total 190, on the holding and on its lot.
  test "a split leaves the cost in euros as it was", %{world: world, dollar: dollar} do
    buy_in_dollars!(world, dollar)
    split!(dollar, ~D[2026-03-02], {2, 1})
    put_quote!(dollar, @quoted, "55")

    assert [holding] = Ledger.holdings_for_portfolio(world.portfolio.id, at("0.90"))
    assert [lot] = Ledger.list_trades_for_security(dollar.id, at("0.90")).open_lots

    for {name, row} <- [{"the holding", holding}, {"its open lot", lot}] do
      assert_figures(
        row,
        %{
          quantity: "20",
          base_cost: "800",
          base_currency: "EUR",
          price_return_abs: "90",
          currency_return_abs: "100",
          total_return_base_abs: "190"
        },
        name
      )
    end
  end

  # User story (ADR-0033: open lots on the same basis; "Holdings
  # Calculation", #1142):
  # As a maintainer reading the open lots of an imported position,
  # I want each lot's cost in the security's currency and the holding's split,
  # and a lot whose cost is unknown without a result,
  # so that the lots add up to the holding, and none compares a price in euros
  # with a quote in dollars.
  #
  # Acceptance criteria (quoted at 110, a dollar 0.90 EUR):
  # - 10 bought for 80 EUR each with their legs cost 100 USD each, the price
  #   as booked beside it: +100 USD or 10 %, split 90 and 100.
  # - 2 shares bought at 0 cost nothing: +220 USD, 198 EUR.
  # - Together they are the holding's +320 USD, and a preview of the sale of
  #   all 12 says the same.
  # - A lot at 0.00 beside a cash of 4.00 EUR and one without its legs have no
  #   cost and no result, with the reason.
  test "an open lot states its cost in the security's currency, and the split",
       %{world: world, dollar: dollar} do
    account_trade!(world, "buy", dollar, @bought, Map.merge(@in_euros, @legs))
    two_more!(world, dollar, %{type: "buy", price: "0"})
    put_quote!(dollar, @quoted, "110")
    split = %{decomposed: true, undecomposed_reason: nil, base_currency: "EUR"}

    known = [
      Map.merge(split, %{
        buy_price: "80",
        buy_price_native: "100",
        unrealized_pnl_abs: "100",
        unrealized_pnl_pct: "0.1",
        base_cost: "800",
        price_return_abs: "90",
        currency_return_abs: "100",
        total_return_base_abs: "190"
      }),
      Map.merge(split, %{
        buy_price_native: "0",
        unrealized_pnl_abs: "220",
        base_cost: "0",
        total_return_base_abs: "198"
      })
    ]

    assert [bought, free] = Ledger.list_trades_for_security(dollar.id, at("0.90")).open_lots
    for {lot, figures} <- Enum.zip([bought, free], known), do: assert_figures(lot, figures, "lot")

    both = Decimal.add(bought.unrealized_pnl_abs, free.unrealized_pnl_abs)
    assert [holding] = Ledger.holdings_for_portfolio(world.portfolio.id, at("0.90"))
    preview = Ledger.sell_consumption_preview(dollar.id, Decimal.new("12"))

    for gain <- [both, holding.unrealized_pnl_abs, preview.total_gross_gain],
        do: assert_decimal(gain, "320", "the gain of all")

    rounded = %{type: "buy", quantity: "1000", price: "0.00", gross_amount: "4.00"}
    two_more!(world, dollar, rounded)
    account_trade!(world, "buy", dollar, ~D[2026-02-03], @in_euros)

    assert [_, _ | unknown] = Ledger.list_trades_for_security(dollar.id, at("0.90")).open_lots

    for {lot, price} <- Enum.zip(unknown, ~w(0 80)) do
      absent = [:buy_price_native, :unrealized_pnl_abs, :unrealized_pnl_pct]
      reason = %{decomposed: false, undecomposed_reason: :missing_native_cost, buy_price: price}
      assert_figures(lot, Map.merge(reason, Map.new(absent, &{&1, nil})), "a lot at #{price}")
    end

    assert length(unknown) == 2
  end

  defp row_of(rows, security), do: Enum.find(rows, &(&1.security_id == security.id))
end
