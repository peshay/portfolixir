defmodule Portfolixir.Ledger.ClosedTradeCurrencyTest do
  # A closed trade where the security, the cash account or a lot are in
  # different currencies (ADR-0015, amendments of 2026-10-07 and 2026-10-09;
  # ADR-0036, risk tier): the trade is in its sale's currency, fees convert at
  # the trade's own stored rate, a lot enters through its own legs or the
  # trade is unavailable. Synthetic figures only.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, assert_decimal: 3]
  import Portfolixir.StoredRows, only: [store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      further_depot: 3,
      put_rate!: 3,
      sell!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.SettlementBackfill
  alias Portfolixir.Portfolios.RealizedGains

  # A result converts at the rate stored for the sale's day. A rate is one row
  # per currency and day, so every sale is on a day of this file's own.
  @bought ~D[2025-04-01]
  @sold ~D[2025-05-06]

  # 1 EUR = 1.25 USD, so a dollar is 0.80 EUR.
  setup do
    put_rate!("USD", @sold, "1.25")
    %{world: base_world()}
  end

  defp dollar_share!(name), do: create_security!(name: name, ticker: nil, currency: "USD")

  defp legs(security_amount, settled, rate),
    do: [security_amount: security_amount, settlement_amount: settled, settlement_fx_rate: rate]

  defp closed(security) do
    assert [trade] = Ledger.list_trades_for_security(security.id).closed_trades
    trade
  end

  defp report, do: RealizedGains.report(base_currency: "EUR")

  defp row_of(rows, security), do: Enum.find(rows, &(&1.security_id == security.id))

  # Every Decimal as its digits, scale included.
  defp exact(%Decimal{} = value), do: Decimal.to_string(value, :normal)
  defp exact(list) when is_list(list), do: Enum.map(list, &exact/1)

  defp exact(map) when is_map(map) and not is_struct(map),
    do: Map.new(map, fn {key, value} -> {key, exact(value)} end)

  defp exact(other), do: other

  # User story (#1108, #1198; the ADR-0015 amendments' identity 4):
  # As a maintainer whose trades are booked in their cash account's currency,
  # I want their closed trades and open lots to read the figures as booked,
  # digit for digit,
  # so that fees convert only where they are in another currency than the
  # price they are added to.
  #
  # Acceptance criteria:
  # - A euro security through a euro account and a dollar security through a
  #   dollar account, the latter with a rate stored beside each trade, read the
  #   same figures.
  # - A dollar security booked in euros by an import, its legs beside it, reads
  #   in euros, sold in part or whole.
  # - The realized result in euros is the trade's own, or converted at the
  #   sale's day (113.40 USD, 90.72 EUR).
  test "a trade in its account's currency reads the figures as booked", %{world: world} do
    {opened, sold} = {~D[2025-02-11], ~D[2025-03-11]}
    put_rate!("USD", sold, "1.25")
    part = [quantity: "6", fees: "3"]
    ten = [quantity: "10", fees: "5", taxes: "1"]
    rate = [settlement_fx_rate: "0.8"]

    trade = %{
      open_date: opened,
      close_date: sold,
      quantity: "6.000000000000",
      buy_fees: "3.0000000",
      buy_taxes: "0.6000000",
      sell_fees: "3.000000",
      sell_taxes: "0.000000",
      holding_period_days: 28,
      annualized_return: nil,
      annualized_return_reason: :holding_period_under_365_days
    }

    lot = %{
      open_date: opened,
      quantity: "4.000000000000",
      original_quantity: "10.000000000000",
      buy_fees: "5.000000",
      buy_taxes: "1.000000"
    }

    native = %{
      avg_buy_price: "100.000000",
      avg_sell_price: "120.000000",
      basis: "603.600000000000000000",
      proceeds: "717.000000000000000000",
      realized_pnl_abs: "113.400000000000000000",
      realized_pnl_pct: "0.1878727634194831013916500994035785",
      lots: [
        %{open_date: opened, quantity: "6.000000000000", cost: "603.600000000000000000"}
      ]
    }

    native_lot = %{
      buy_price: "100.000000",
      buy_price_native: "100.000000",
      base_cost: "400.000000000000000000"
    }

    in_euros = %{currency_code: "EUR", avg_buy_price: "80.000000", avg_sell_price: "96.000000"}

    rows = [
      {"a euro security, a euro account", create_security!(name: "Euro Mill", ticker: "EUM"),
       world, ten ++ [price: "100"], part ++ [price: "120"],
       Map.put(native, :currency_code, "EUR"),
       Map.merge(native_lot, %{currency_code: "EUR", base_currency: "EUR"}),
       "113.400000000000000000"},
      {"a dollar security, a dollar account, a rate beside it", dollar_share!("Dollar Forge"),
       further_depot(world, "USD", "USD"), ten ++ [price: "100"] ++ rate,
       part ++ [price: "120"] ++ rate, Map.put(native, :currency_code, "USD"),
       Map.merge(native_lot, %{currency_code: "USD", base_currency: "USD"}),
       "90.7200000000000000000"},
      {"a dollar security imported in euros, sold in part", dollar_share!("Imported Fund"), world,
       ten ++ [price: "80", gross_amount: "806"] ++ legs("1000", "800", "0.8"),
       part ++ [price: "96", gross_amount: "573"] ++ legs("720", "576", "0.8"),
       Map.merge(in_euros, %{
         basis: "483.600000000000000000",
         proceeds: "573.000000000000000000",
         realized_pnl_abs: "89.400000000000000000",
         realized_pnl_pct: "0.1848635235732009925558312655086849",
         lots: [
           %{open_date: opened, quantity: "6.000000000000", cost: "483.600000000000000000"}
         ]
       }),
       %{
         buy_price: "80.000000",
         buy_price_native: "100",
         currency_code: "EUR",
         base_cost: "320.00000000000",
         base_currency: "EUR"
       }, "89.400000000000000000"},
      {"a dollar security imported in euros, sold whole", dollar_share!("Round Fund"), world,
       ten ++ [price: "80", gross_amount: "806"] ++ legs("1000", "800", "0.8"),
       [quantity: "10", fees: "3", price: "96", gross_amount: "957"] ++
         legs("1200", "960", "0.8"),
       Map.merge(in_euros, %{
         quantity: "10.000000000000",
         buy_fees: "5.000000",
         buy_taxes: "1.000000",
         basis: "806.000000000000000000",
         proceeds: "957.000000000000000000",
         realized_pnl_abs: "151.000000000000000000",
         realized_pnl_pct: "0.1873449131513647642679900744416873",
         lots: [
           %{open_date: opened, quantity: "10.000000000000", cost: "806.000000000000000000"}
         ]
       }), nil, "151.000000000000000000"}
    ]

    for {_name, security, world, buy, sale, _trade, _lot, _euros} <- rows do
      booked = [
        account_trade!(world, "buy", security, opened, buy),
        account_trade!(world, "sell", security, sold, sale)
      ]

      for tx <- booked,
          rate = buy[:settlement_fx_rate],
          do: assert_decimal(tx.settlement_fx_rate, rate)
    end

    realized = report().trades

    for {name, security, _world, _buy, _sale, expected, expected_lot, euros} <- rows do
      expected = Map.merge(trade, expected)
      assert security |> closed() |> Map.take(Map.keys(expected)) |> exact() == expected, name

      expected_lots = if expected_lot, do: [Map.merge(lot, expected_lot)], else: []
      open_lots = Ledger.list_trades_for_security(security.id).open_lots
      shown = for open <- open_lots, do: open |> Map.take(Map.keys(hd(expected_lots))) |> exact()
      assert shown == expected_lots, name

      assert exact(row_of(realized, security).realized_base) == euros, name
    end
  end

  # User story (#984; ADR-0034 §2, ADR-0015):
  # As the operator whose euro portfolio holds a dollar trade of 848 days,
  # I want its annual return solved over the dollars it cost and made,
  # so that the figure is the trade's, not the euro's.
  #
  # Acceptance criteria:
  # - 251 USD made 399 USD: 0.220799 a year on the security's trades, the
  #   realized-gains report and the newest trades. Over the euros of each day,
  #   the dollar at 1.21 and then at 1.10 a euro, it would read 0.27.
  test "a foreign trade is annualized over its own currency", %{world: world} do
    {bought, sold} = {~D[2021-01-05], ~D[2023-05-03]}
    put_rate!("USD", bought, "1.21")
    put_rate!("USD", sold, "1.10")

    harbor = dollar_share!("Synthetic Harbor Corp")
    trade = [quantity: "5", fees: "1", currency: "USD"]
    dollars = further_depot(world, "USD", "USD")
    buy!(dollars, harbor, trade ++ [price: "50", date: bought])
    sell!(dollars, harbor, trade ++ [price: "80", date: sold])

    assert [reported] = report().trades
    assert [newest] = RealizedGains.newest_trades(1, base_currency: "EUR").trades

    for {read, row} <- [trades: closed(harbor), report: reported, newest: newest],
        do: assert({read, exact(row.annualized_return)} == {read, "0.220799"})
  end

  # User story (#1108, the ADR-0015 amendment's identity 4; #1199):
  # As a maintainer with a stored booking priced in neither its security's
  # currency nor its account's, from before the ledger refused one,
  # I want its fees left as recorded,
  # so that a rate between the account's and the security's currency never
  # converts them into a third one.
  test "a booking priced in a third currency keeps its fees as recorded", %{world: world} do
    franc_share = create_security!(name: "Swiss Third", ticker: "SWT", currency: "CHF")

    store_booking!(world, franc_share, %{
      type: "buy",
      date: @bought,
      quantity: Decimal.new("10"),
      price: Decimal.new("100"),
      fees: Decimal.new("5"),
      currency_code: "USD",
      security_amount: Decimal.new("900"),
      settlement_amount: Decimal.new("800"),
      settlement_fx_rate: Decimal.new("0.888889"),
      gross_amount: Decimal.new("805")
    })

    assert [lot] = Ledger.list_trades_for_security(franc_share.id).open_lots
    assert exact(lot.buy_fees) == "5.000000"
    assert exact(lot.buy_taxes) == "0.000000"
  end

  # User story (#1108, #1198; the ADR-0015 amendments' identities 1, 2 and 3):
  # As a maintainer who buys and sells a dollar share through a euro account,
  # by hand or through an import,
  # I want each closed trade in its sale's currency, every lot and every fee
  # converted at the rate its own booking stored,
  # so that no figure adds euros to dollars, a gain never reads as a loss, and
  # a cost the broker converted once is not converted a second time.
  #
  # Acceptance criteria (10 bought at 100 USD, sold at 120 USD):
  # - A lot booked in dollars converts its euro fees at its own rate; one an
  #   import booked in euros enters at its dollar leg; a lot sold by an
  #   imported sale enters at the euros it cost, its fees as recorded.
  # - Where the trades settled at the hub's rate, the realized result in
  #   euros is the cash they moved. A broker's own rate (0.75) converts the
  #   fees, and the result is converted at the sale's day.
  # - Read in dollars, which no account here holds, every result is converted
  #   at the sale's day, 1.25 dollars a euro: no euro of cash passes for a
  #   dollar (the ADR-0015 amendment's note of 2026-10-31).
  # - The realized-gains report and the newest trades read the same trade.
  test "a closed trade is in its sale's currency, whoever booked each side", %{world: world} do
    form = &cross_trade!(world, &1, [quantity: "10", date: @bought, price: "100"] ++ &2)
    form_sale = &cross_trade!(world, &1, [type: "sell", date: @sold, price: "120"] ++ &2)
    import_side = &account_trade!(world, &2, &1, &3, [quantity: "10"] ++ &4)
    whole = [quantity: "10", settled: "960", fees: "3", gross: "957"]

    imported_buy =
      [price: "80", fees: "5", taxes: "1", gross_amount: "806"] ++ legs("1000", "800", "0.8")

    # The bookings; the trade's currency, price a share bought, fees and taxes
    # bought, fees sold, the lots' costs, proceeds and result; the cash the
    # bookings moved, the result in euros and in dollars.
    rows = [
      {"both by hand",
       &[
         form.(&1, settled: "800", fees: "5", taxes: "1", gross: "806"),
         form_sale.(&1, whole)
       ], "USD", ~w(100 6.25 1.25 3.75), ["1007.50"], "1196.25", "188.75",
       {"151", "151", "188.75"}},
      {"by hand, at the broker's own rate",
       &[
         form.(&1, settled: "750", fees: "6", taxes: "1.50", gross: "757.50"),
         form_sale.(&1, quantity: "10", settled: "960", fees: "4", gross: "956")
       ], "USD", ~w(100 8 2 5), ["1010"], "1195", "185", {"198.50", "148", "185"}},
      {"imported, sold by hand",
       &[import_side.(&1, "buy", @bought, imported_buy), form_sale.(&1, whole)], "USD",
       ~w(100 6.25 1.25 3.75), ["1007.50"], "1196.25", "188.75", {"151", "151", "188.75"}},
      {"one lot by hand and one imported",
       &[
         form.(&1, settled: "800", gross: "800"),
         import_side.(
           &1,
           "buy",
           ~D[2025-04-02],
           [price: "80", gross_amount: "800"] ++ legs("1000", "800", "0.8")
         ),
         form_sale.(&1, quantity: "20", settled: "1920", gross: "1920")
       ], "USD", ~w(100 0 0 0), ["1000", "1000"], "2400", "400", {"320", "320", "400"}},
      {"by hand, the sale imported",
       &[
         form.(&1, settled: "800", fees: "5", taxes: "1", gross: "806"),
         import_side.(
           &1,
           "sell",
           @sold,
           [price: "96", fees: "3", gross_amount: "957"] ++ legs("1200", "960", "0.8")
         )
       ], "EUR", ~w(80 5 1 3), ["806"], "957", "151", {"151", "151", "188.75"}}
    ]

    booked =
      for {name, book, currency, prices, costs, proceeds, result, {cash, euros, dollars}} <- rows do
        security = dollar_share!(name)

        moved =
          for tx <- book.(security), reduce: Decimal.new("0") do
            sum when tx.type == "sell" -> Decimal.add(sum, tx.gross_amount)
            sum -> Decimal.sub(sum, tx.gross_amount)
          end

        assert_decimal(moved, cash, name)

        trade = closed(security)
        assert {trade.currency_code, trade.unavailable_reason} == {currency, nil}, name

        figures = [trade.avg_buy_price, trade.buy_fees, trade.buy_taxes, trade.sell_fees]
        for {shown, figure} <- Enum.zip(figures, prices), do: assert_decimal(shown, figure, name)
        assert_decimal(trade.sell_taxes, "0", name)

        assert length(trade.lots) == length(costs), name
        for {lot, cost} <- Enum.zip(trade.lots, costs), do: assert_decimal(lot.cost, cost, name)

        basis = Enum.reduce(costs, Decimal.new("0"), &Decimal.add/2)
        assert_decimal(trade.basis, basis, name)
        assert_decimal(trade.proceeds, proceeds, name)
        assert_decimal(trade.realized_pnl_abs, result, name)
        assert_decimal(trade.realized_pnl_pct, Decimal.div(Decimal.new(result), basis), name)

        {name, security, basis, euros, dollars}
      end

    realized = report().trades
    newest = RealizedGains.newest_trades(length(rows), base_currency: "EUR").trades
    in_dollars = RealizedGains.report(base_currency: "USD")

    for {name, security, basis, euros, dollars} <- booked do
      for trades <- [realized, newest] do
        row = row_of(trades, security)
        assert_decimal(row.realized_base, euros, name)
        assert_decimal(row.basis, basis, name)
      end

      row = row_of(in_dollars.trades, security)
      assert_decimal(row.realized_base, dollars, "#{name}, in dollars")
      assert {name, row.realized_base_source} == {name, :close_date_rate}
    end

    assert_decimal(in_dollars.summary.realized_total, "1151.25")
  end

  # User story (#1108 closing act, BML-2; ADR-0016 §1):
  # As a maintainer whose broker's rate has six places,
  # I want a converted fee to keep every digit of fee ÷ rate,
  # so that no figure is rounded in the computation, only on the screen.
  #
  # Acceptance criteria:
  # - 4.90 EUR at 0.921408 EUR per USD reads its quotient, which does not
  #   terminate, to Decimal's 34 significant digits.
  test "a converted fee keeps every digit of a quotient that does not terminate",
       %{world: world} do
    fund = dollar_share!("Dollar Fund")

    account_trade!(
      world,
      "buy",
      fund,
      @bought,
      [
        quantity: "7",
        price: "113.37",
        fees: "4.90",
        currency_code: "USD",
        gross_amount: "736.12"
      ] ++ legs("793.59", "731.22", "0.921408")
    )

    assert [lot] = Ledger.list_trades_for_security(fund.id).open_lots
    assert exact(lot.buy_fees) == "5.317948183649371396818781690629992"
    assert exact(lot.buy_taxes) == "0"
  end

  # User story (#1198; the ADR-0015 amendment of 2026-10-09, identity 1 with
  # a moving rate, the note of 2026-10-31):
  # As the operator who imported a franc share bought from a euro account and
  # sold it by hand in francs, while the franc moved against the euro,
  # I want the realized result in euros to be the cash the two bookings
  # moved,
  # so that it agrees with the bank's statement, not with the franc result
  # converted at the sale's rate.
  #
  # Acceptance criteria:
  # - Bought for 1,004.00 EUR at 0.94 CHF a euro and sold for 1,154.90 EUR at
  #   0.95: the trade stays in francs (153.39 to the cent), and the report,
  #   its total and the newest trades read 150.90 EUR, path settlement_legs.
  # - Read in francs it is the trade's own 153.39, path close_date_rate, not
  #   the euros it moved at the sale's 0.95.
  # - A round trip booked by hand on both sides converts its 100 CHF at the
  #   sale's day, 100 / 0.95 EUR, path close_date_rate.
  test "a trade that moved cash at two rates reads the cash it moved", %{world: world} do
    {bought, sold} = {~D[2026-07-09], ~D[2026-10-19]}
    put_rate!("CHF", bought, "0.94")
    put_rate!("CHF", sold, "0.95")

    imported = create_security!(name: "Lakeside Turbines AG", ticker: "LKT", currency: "CHF")
    by_hand = create_security!(name: "Lakeside Form AG", ticker: "LKF", currency: "CHF")

    account_trade!(
      world,
      "buy",
      imported,
      bought,
      [quantity: "20", price: "50", fees: "4", gross_amount: "1004"] ++
        legs("940", "1000", "1.063830")
    )

    sale = [type: "sell", quantity: "20", price: "55", date: sold]
    cross_trade!(world, imported, sale ++ [settled: "1157.90", fees: "3", gross: "1154.90"])

    trade = closed(imported)
    assert trade.currency_code == "CHF"
    assert_decimal(Decimal.round(trade.basis, 2), "943.76")
    assert_decimal(Decimal.round(trade.proceeds, 2), "1097.15")
    assert_decimal(Decimal.round(trade.realized_pnl_abs, 2), "153.39")

    assert %{trades: [newest]} = RealizedGains.newest_trades(1, base_currency: "EUR")
    assert newest.security_id == imported.id

    cross_trade!(world, by_hand,
      quantity: "20",
      price: "50",
      settled: "1063.83",
      gross: "1063.83",
      date: bought
    )

    cross_trade!(world, by_hand, sale ++ [settled: "1157.89", gross: "1157.89"])
    assert_decimal(closed(by_hand).realized_pnl_abs, "100")

    report = report()

    for row <- [newest, row_of(report.trades, imported)] do
      assert_decimal(row.realized_base, "150.90")
      assert row.realized_base_source == :settlement_legs
    end

    converted = Decimal.mult(Decimal.new("100"), Decimal.div(Decimal.new("1"), "0.95"))
    row = row_of(report.trades, by_hand)
    assert_decimal(row.realized_base, converted)
    assert row.realized_base_source == :close_date_rate
    assert_decimal(report.summary.realized_total, Decimal.add(converted, "150.90"))

    row = row_of(RealizedGains.report(base_currency: "CHF").trades, imported)
    assert_decimal(Decimal.round(row.realized_base, 2), "153.39")
    assert row.realized_base_source == :close_date_rate
  end

  # User story (#1198; the ADR-0015 amendment of 2026-10-09, point 3):
  # As the operator whose imported dollar share came in before any rate was
  # stored, so without its legs, and was then sold in dollars,
  # I want that closed trade named unavailable with the lot that lacks its
  # leg, and left out of every total,
  # so that no figure adds euros under a dollar code.
  #
  # Acceptance criteria:
  # - The trade keeps its sale's own figures; every figure the lot enters is
  #   null, the lot named by its day and currency.
  # - Beside a euro round trip of 98.00 EUR the report's total is 98.00 over
  #   one trade, and the report and the newest trades name the dollar share
  #   under missing_settlement_leg, apart from a missing rate.
  # - Once the lot's legs are stored the trade reads its figures and the
  #   total 249.00.
  test "a lot without its leg leaves the trade out until the leg is stored", %{world: world} do
    fund = dollar_share!("Dollar Fund")
    figures = [quantity: "10", price: "80", fees: "5", taxes: "1", gross_amount: "806"]
    buy = account_trade!(world, "buy", fund, @bought, figures)

    sale = [type: "sell", quantity: "10", price: "120", date: @sold]
    cross_trade!(world, fund, sale ++ [settled: "960", fees: "3", gross: "957"])

    mill = create_security!(name: "Euro Mill", ticker: "EUM")
    buy!(world, mill, quantity: "10", price: "50", fees: "1", date: @bought)
    sell!(world, mill, quantity: "10", price: "60", fees: "1", date: @sold)

    trade = closed(fund)
    assert {trade.currency_code, trade.open_date, trade.close_date} == {"USD", @bought, @sold}
    assert_decimal(trade.quantity, "10")
    assert_decimal(trade.avg_sell_price, "120")
    assert_decimal(trade.sell_fees, "3.75")
    assert_decimal(trade.proceeds, "1196.25")

    entered = ~w(avg_buy_price buy_fees buy_taxes basis realized_pnl_abs realized_pnl_pct
                 annualized_return)a

    assert Map.take(trade, entered) == Map.new(entered, &{&1, nil})
    assert [%{cost: nil}] = trade.lots
    assert trade.unavailable_reason == :missing_settlement_leg

    assert trade.lots_missing_leg == [
             %{open_date: @bought, currency_code: "EUR", reason: :missing_settlement_leg}
           ]

    report = report()
    assert Enum.map(report.trades, & &1.security_id) == [mill.id]
    assert_decimal(report.summary.realized_total, "98")
    assert report.summary.trade_count == 1
    assert exact(report.summary.hit_rate) == "1.0000"
    assert {report.excluded.count, report.excluded.securities} == {1, ["Dollar Fund"]}
    assert report.excluded.by_reason.no_rate == %{count: 0, securities: []}

    named = %{count: 1, securities: ["Dollar Fund"]}
    assert report.excluded.by_reason.missing_settlement_leg == named

    newest = RealizedGains.newest_trades(5, base_currency: "EUR")
    assert Enum.map(newest.trades, & &1.security_id) == [mill.id]
    assert newest.excluded.by_reason.missing_settlement_leg.securities == ["Dollar Fund"]

    {:ok, _} =
      Ledger.update_transaction(Actor.owner_ui(), buy, Map.new(legs("1000", "800", "0.8")))

    trade = closed(fund)
    assert trade.unavailable_reason == nil
    assert_decimal(trade.basis, "1007.50")
    assert_decimal(trade.realized_pnl_abs, "188.75")
    assert_decimal(report().summary.realized_total, "249")
  end

  # User story (#1198, #1310, #1311; the ADR-0015 amendment of 2026-10-09,
  # point 3):
  # As the operator whose closed trade has no result,
  # I want each cause named for what it is, with the lots it lies in,
  # so that I am told to store a rate only where a rate helps, and correct
  # the booking where none does.
  #
  # Acceptance criteria:
  # - A lot paid in another account's currency than the sale's stays
  #   unavailable for that, whether its legs are stored or the sale's are
  #   derived by the backfill: no leg of it reaches the sale's currency.
  # - So does a free allotment, for its zero amount, which the backfill
  #   counts and derives nothing for. Its two amounts of 0 entered by hand, as
  #   the reason advises, give it a result: nothing converts, so no rate is
  #   needed, and the 600 USD of proceeds are the gain.
  # - A lot priced in a third currency is unavailable even where the sale is
  #   in that currency; beside a lot that only lacks its leg it leads, and
  #   each lot is named with its own reason, oldest first.
  # - The sale's own figures stay; the report counts each trade under its
  #   reason and in no total.
  test "a trade without a result names its reason and the lots it lies in", %{world: world} do
    francs = further_depot(world, "CHF", "CHF")
    form_sale = &cross_trade!(world, &1, [type: "sell", date: @sold, price: "120"] ++ &2)

    [paid_in_francs, paid_in_dollars, allotted, priced_in_francs, two_lots] =
      Enum.map(
        ["Paid in francs", "Paid in dollars", "Allotted", "Priced in francs", "Two lots"],
        &dollar_share!/1
      )

    account_trade!(
      francs,
      "buy",
      paid_in_francs,
      @bought,
      [quantity: "10", price: "90", gross_amount: "900"] ++ legs("1000", "900", "0.9")
    )

    account_trade!(
      world,
      "sell",
      paid_in_francs,
      @sold,
      [quantity: "10", price: "96", gross_amount: "960"] ++ legs("1200", "960", "0.8")
    )

    ten = [quantity: "10", price: "100", currency: "USD", date: @bought]
    world |> further_depot("USD", "USD") |> buy!(paid_in_dollars, ten)
    sale = [quantity: "10", price: "96", fees: "3", gross_amount: "957"]
    account_trade!(world, "sell", paid_in_dollars, @sold, sale)

    allotment = account_trade!(world, "buy", allotted, @bought, quantity: "5", price: "0")
    form_sale.(allotted, quantity: "5", settled: "480", gross: "480")

    # The dollar-paid share's sale gets its legs, the allotment none.
    assert {:ok, %{updated: 1, skipped_zero_amount: 1, skipped_no_rate: 0}} =
             SettlementBackfill.run(Actor.system_job("settlement_backfill"))

    # Stored before the ledger refused a third currency (#1199).
    franc_priced = %{
      type: "buy",
      date: @bought,
      quantity: Decimal.new("10"),
      price: Decimal.new("90"),
      fees: Decimal.new("5"),
      currency_code: "CHF",
      security_amount: Decimal.new("1000"),
      settlement_amount: Decimal.new("800"),
      settlement_fx_rate: Decimal.new("0.888889"),
      gross_amount: Decimal.new("805")
    }

    store_booking!(world, priced_in_francs, franc_priced)

    account_trade!(
      francs,
      "sell",
      priced_in_francs,
      @sold,
      [quantity: "10", price: "100", fees: "3", gross_amount: "997"] ++
        legs("1250", "1000", "0.8")
    )

    legless = [quantity: "10", price: "80", fees: "5", taxes: "1", gross_amount: "806"]
    account_trade!(world, "buy", two_lots, @bought, legless)
    store_booking!(world, two_lots, %{franc_priced | date: ~D[2025-04-02]})
    form_sale.(two_lots, quantity: "20", settled: "1920", fees: "3", gross: "1917")

    # The trade's currency and reason, its lots, and the sale's proceeds and
    # fees.
    rows = [
      {paid_in_francs, "EUR", :other_account_currency,
       [{@bought, "CHF", :other_account_currency}], "960", "0"},
      {paid_in_dollars, "EUR", :other_account_currency,
       [{@bought, "USD", :other_account_currency}], "957", "3"},
      {allotted, "USD", :zero_amount, [{@bought, "EUR", :zero_amount}], "600", "0"},
      {priced_in_francs, "CHF", :third_currency, [{@bought, "CHF", :third_currency}], "997", "3"},
      {two_lots, "USD", :third_currency,
       [
         {@bought, "EUR", :missing_settlement_leg},
         {~D[2025-04-02], "CHF", :third_currency}
       ], "2396.25", "3.75"}
    ]

    for {security, currency, reason, lots, proceeds, fees} <- rows do
      trade = closed(security)

      assert {trade.currency_code, trade.unavailable_reason, trade.annualized_return_reason} ==
               {currency, reason, reason},
             security.name

      assert Enum.map(trade.lots_missing_leg, &{&1.open_date, &1.currency_code, &1.reason}) ==
               lots,
             security.name

      assert {trade.basis, trade.realized_pnl_abs} == {nil, nil}, security.name
      assert_decimal(trade.proceeds, proceeds, security.name)
      assert_decimal(trade.sell_fees, fees, security.name)
    end

    report = report()
    assert report.trades == []

    assert Map.new(report.excluded.by_reason, fn {reason, row} -> {reason, row.securities} end) ==
             %{
               other_account_currency: ["Paid in dollars", "Paid in francs"],
               zero_amount: ["Allotted"],
               third_currency: ["Priced in francs", "Two lots"],
               missing_settlement_leg: [],
               no_rate: []
             }

    amounts = %{security_amount: "0", settlement_amount: "0"}
    {:ok, entered} = Ledger.update_transaction(Actor.owner_ui(), allotment, amounts)
    assert entered.settlement_fx_rate == nil

    trade = closed(allotted)
    assert trade.unavailable_reason == nil
    assert_decimal(trade.basis, "0")
    assert_decimal(trade.realized_pnl_abs, "600")
  end

  # User story (#1198, #1310; the ADR-0015 amendment of 2026-10-09, point 3):
  # As the operator whose dollar share was sold at a franc price through a
  # euro account, a row stored before the ledger refused one (#1199),
  # I want that closed trade named unavailable, without proceeds,
  # so that no figure takes a sale's euro fees from a franc price, and no
  # total sums the result.
  #
  # Acceptance criteria:
  # - The trade is in francs with its price and quantity; proceeds, fees and
  #   taxes sold, basis and result are null, the reason third_currency also
  #   for its lot, although the sale's day has a franc rate.
  # - The dollar round trip beside it, bought at 1.10 and sold at 1.25 USD a
  #   euro, reads 200 USD = 160 EUR at the sale's day, the report's whole
  #   total over one trade.
  test "a sale priced in a third currency has no proceeds and moves no total", %{world: world} do
    {tracked, tracked_until} = {~D[2025-02-06], ~D[2025-06-10]}
    put_rate!("CHF", @sold, "0.95")
    put_rate!("USD", tracked, "1.10")
    put_rate!("USD", tracked_until, "1.25")

    dollars = further_depot(world, "USD", "USD")
    tracker = dollar_share!("Dollar Tracker")
    ten = [quantity: "10", currency: "USD"]
    buy!(dollars, tracker, ten ++ [price: "100", date: tracked])
    sell!(dollars, tracker, ten ++ [price: "120", date: tracked_until])

    fund = dollar_share!("Dollar Fund")

    world
    |> further_depot("CHF", "CHF")
    |> cross_trade!(fund,
      quantity: "10",
      price: "100",
      settled: "900",
      fees: "2",
      gross: "902",
      date: @bought
    )

    store_booking!(world, fund, %{
      type: "sell",
      date: @sold,
      quantity: Decimal.new("10"),
      price: Decimal.new("110"),
      fees: Decimal.new("3"),
      currency_code: "CHF",
      security_amount: Decimal.new("1222.22"),
      settlement_amount: Decimal.new("1100"),
      settlement_fx_rate: Decimal.new("0.9"),
      gross_amount: Decimal.new("1097")
    })

    trade = closed(fund)

    assert {trade.currency_code, trade.unavailable_reason, trade.annualized_return_reason} ==
             {"CHF", :third_currency, :third_currency}

    assert trade.lots_missing_leg == [
             %{open_date: @bought, currency_code: "USD", reason: :third_currency}
           ]

    assert_decimal(trade.avg_sell_price, "110")
    assert_decimal(trade.quantity, "10")

    absent = ~w(proceeds sell_fees sell_taxes basis realized_pnl_abs)a
    assert Map.take(trade, absent) == Map.new(absent, &{&1, nil})

    report = report()
    assert [only] = report.trades
    assert only.security_id == tracker.id
    assert_decimal(only.realized_pnl_abs, "200")
    assert_decimal(only.realized_base, "160")
    assert only.realized_base_source == :close_date_rate
    assert_decimal(report.summary.realized_total, "160")
    assert report.summary.trade_count == 1

    assert report.excluded.count == 1
    assert report.excluded.by_reason.third_currency == %{count: 1, securities: ["Dollar Fund"]}
    assert report.excluded.by_reason.missing_settlement_leg == %{count: 0, securities: []}

    newest = RealizedGains.newest_trades(5, base_currency: "EUR")
    assert Enum.map(newest.trades, & &1.security_id) == [tracker.id]
    assert newest.excluded.by_reason.third_currency.securities == ["Dollar Fund"]
  end
end
