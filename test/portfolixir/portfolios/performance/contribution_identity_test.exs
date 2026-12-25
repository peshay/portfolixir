defmodule Portfolixir.Portfolios.Performance.ContributionIdentityTest do
  # ADR-0051 I1: the positions and the three remainder lines of the
  # contribution table add up to the period's money result, and a position's
  # costs are the walk's trade costs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3, digits: 1]
  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      cross_trade!: 3,
      delivery!: 5,
      delivery!: 6,
      deposit!: 3,
      deposit!: 4,
      depot!: 3,
      put_quotes!: 2,
      put_rate!: 3,
      security_transfer!: 6,
      sell!: 3,
      split!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Contribution

  @today ~D[2026-06-30]

  # -- the rich synthetic world -------------------------------------------------
  #
  # Invented figures only. One EUR-base portfolio with a EUR and a USD cash
  # account (each with its own depot), and a second small portfolio, so a view
  # can span two portfolios. EUR/USD moves 1.25 -> 1.6 -> 1.28, rates whose
  # reciprocals terminate (0.8, 0.625, 0.78125), so every figure below is
  # exact in Decimal and computable by hand.
  #
  #   2025-01-02  deposit 10000 EUR, deposit 2000 USD
  #               buy Euro Fund 50 @ 100 EUR, fees 5 (Depot A, Cash EUR)
  #               buy US Corp 10 @ 100 USD (Depot B, Cash USD)
  #   2025-02-03  buy US Tech 20 @ 50 USD through Cash EUR, settled 820 EUR
  #   2025-03-03  inbound delivery Gift Fund 10 @ 30 (booked price)
  #   2025-04-01  inbound delivery Ghost Fund 5, no price, never quoted
  #   2025-05-02  dividend Euro Fund 40 EUR
  #   2025-06-02  interest 12 EUR
  #   2025-07-01  custody fee 7 EUR naming Euro Fund (standalone)
  #   2025-08-01  split Euro Fund 2:1
  #   2025-10-01  transfer 40 Euro Fund from Depot A to Depot D
  #   2025-11-03  sell US Corp 4 @ 130 USD, fees 2 USD
  #   2025-12-01  removal 1000 EUR
  #   2026-01-15  interest 3 USD
  #               sell Euro Fund 10 @ 66, fees 2, from Depot D into Cash EUR
  #   2026-02-02  tax refund 6 EUR; delivery Yen Co 100 @ 1000 JPY (no JPY rate)
  #   2026-03-02  buy US Tech 4 @ 55 USD, fees 1 USD, into Depot C from Cash USD
  #   2026-04-01  dividend US Corp 8 USD
  #   2026-05-04  buy Flip Share 10 @ 20, fees 1 (never quoted)
  #   2026-05-15  balance snapshot Cash USD 1309 (a residual jump of 1 USD)
  #   2026-05-20  sell Flip Share 10 @ 25, fees 1
  #   2026-06-01  deposit 500 EUR
  #
  # Since #1055 the rich portfolio also holds a "Reserve CHF" account, 500 CHF
  # deposited on 2025-04-01, in a currency the instance never holds a rate
  # for: the walk counts it zero every day (its deposit is a flow of 0), so
  # no figure below moves, and every read whose scope holds it names it.
  #
  # Depot C settles through Cash USD, Depot D through Cash EUR. The side
  # portfolio deposits 1000 EUR and buys Euro Fund 5 @ 100 on 2025-01-02.
  # The view "Core" sees Depot A, Depot C, Cash EUR and the side portfolio's
  # two accounts; Depot B, Depot D and Cash USD are out of view, so the depot
  # transfer and the two 2026 trades straddle its boundary.
  defp rich_world do
    rich = base_world(name: "Rich", cash_name: "Cash EUR", depot_name: "Depot A")

    usd =
      rich.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot B")
      |> Map.put(:portfolio, rich.portfolio)

    depot_c = depot!(rich.portfolio, usd.cash, "Depot C")
    depot_d = depot!(rich.portfolio, rich.cash, "Depot D")
    side = base_world(name: "Side", cash_name: "Side Cash", depot_name: "Side Depot")

    euro = create_security!(name: "Euro Fund", ticker: "EUF", isin: "DE000CONTR01")
    us_corp = create_security!(name: "US Corp", ticker: "USC", currency: "USD")
    us_tech = create_security!(name: "US Tech", ticker: "UST", currency: "USD")
    gift = create_security!(name: "Gift Fund", ticker: "GFT")
    ghost = create_security!(name: "Ghost Fund", ticker: "GHO")
    flip = create_security!(name: "Flip Share", ticker: "FLP")
    yen = create_security!(name: "Yen Co", ticker: "YEN", currency: "JPY")

    put_rate!("USD", ~D[2024-12-31], "1.25")
    put_rate!("USD", ~D[2025-09-30], "1.6")
    put_rate!("USD", ~D[2026-03-31], "1.28")

    deposit!(rich, "10000", ~D[2025-01-02])
    deposit!(usd, "2000", ~D[2025-01-02], currency: "USD")
    deposit!(side, "1000", ~D[2025-01-02])

    reserve = cash!(rich.portfolio, "Reserve CHF", "CHF")
    deposit!(%{portfolio: rich.portfolio, cash: reserve}, "500", ~D[2025-04-01], currency: "CHF")

    buy!(rich, euro, quantity: "50", price: "100", fees: "5", date: ~D[2025-01-02])
    buy!(side, euro, quantity: "5", price: "100", date: ~D[2025-01-02])

    buy!(usd, us_corp,
      quantity: "10",
      price: "100",
      date: ~D[2025-01-02],
      currency: "USD"
    )

    cross_trade!(rich, us_tech,
      quantity: "20",
      price: "50",
      settled: "820",
      gross: "820",
      date: ~D[2025-02-03]
    )

    delivery!(rich, "inbound_delivery", gift, "10", ~D[2025-03-03], price: "30")
    delivery!(rich, "inbound_delivery", ghost, "5", ~D[2025-04-01])
    book_cash!(rich, "dividend", "40", ~D[2025-05-02], security_id: euro.id)
    book_cash!(rich, "interest", "12", ~D[2025-06-02])
    book_cash!(rich, "fee", "7", ~D[2025-07-01], security_id: euro.id)
    split!(euro, ~D[2025-08-01], {2, 1})

    security_transfer!(rich, rich.depot, depot_d, euro, "40", ~D[2025-10-01])

    sell!(usd, us_corp,
      quantity: "4",
      price: "130",
      fees: "2",
      date: ~D[2025-11-03],
      currency: "USD"
    )

    book_cash!(rich, "removal", "1000", ~D[2025-12-01])
    book_cash!(usd, "interest", "3", ~D[2026-01-15], currency_code: "USD")

    sell!(%{rich | depot: depot_d}, euro,
      quantity: "10",
      price: "66",
      fees: "2",
      date: ~D[2026-01-15]
    )

    book_cash!(rich, "tax_refund", "6", ~D[2026-02-02])

    delivery!(rich, "inbound_delivery", yen, "100", ~D[2026-02-02],
      price: "1000",
      currency_code: "JPY"
    )

    buy!(%{usd | depot: depot_c}, us_tech,
      quantity: "4",
      price: "55",
      fees: "1",
      date: ~D[2026-03-02],
      currency: "USD"
    )

    book_cash!(usd, "dividend", "8", ~D[2026-04-01],
      security_id: us_corp.id,
      currency_code: "USD"
    )

    buy!(rich, flip, quantity: "10", price: "20", fees: "1", date: ~D[2026-05-04])
    stated_balance!(usd.cash, "1309", ~D[2026-05-15])
    sell!(rich, flip, quantity: "10", price: "25", fees: "1", date: ~D[2026-05-20])
    deposit!(rich, "500", ~D[2026-06-01])

    put_quotes!(euro, [
      {~D[2025-01-02], "100"},
      {~D[2025-06-30], "110"},
      {~D[2025-07-31], "120"},
      {~D[2025-08-01], "60"},
      {~D[2025-12-31], "65"},
      {~D[2026-06-30], "70"}
    ])

    put_quotes!(us_corp, [
      {~D[2025-01-02], "100"},
      {~D[2025-06-30], "110"},
      {~D[2025-12-31], "120"},
      {~D[2026-06-30], "125"}
    ])

    put_quotes!(us_tech, [
      {~D[2025-02-03], "50"},
      {~D[2025-12-31], "55"},
      {~D[2026-06-30], "60"}
    ])

    put_quotes!(gift, [{~D[2025-03-03], "30"}, {~D[2026-06-30], "33"}])

    view = view_over!([rich.depot, depot_c, side.depot], [rich.cash, side.cash])

    %{rich: rich, reserve: reserve, view: view}
  end

  # -- reading a contribution ---------------------------------------------------

  # The contribution read of the four ways a period is scoped, each with the
  # plain walk its money result is held against: read once, summarised per
  # period.
  defp scopes(portfolio_id, view_id) do
    today = [today: @today]

    [
      {"portfolio", &Contribution.for_portfolio(portfolio_id, [period: &1] ++ today),
       Performance.analysis(portfolio_id, today)},
      {"portfolio in the view",
       &Contribution.for_portfolio(portfolio_id, [period: &1, view: view_id] ++ today),
       Performance.analysis(portfolio_id, [view: view_id] ++ today)},
      {"view", &Contribution.for_view(view_id, [period: &1] ++ today),
       Performance.view_analysis(view_id, today)},
      {"everything", &Contribution.for_view(nil, [period: &1] ++ today),
       Performance.view_analysis(nil, today)}
    ]
  end

  defp contribution!(portfolio_id, opts) do
    {:ok, result} = Contribution.for_portfolio(portfolio_id, opts ++ [today: @today])
    result
  end

  # The table as the screen lists it, its figures exact.
  defp rows(result) do
    for p <- result.positions do
      {p.name, digits(p.contribution), digits(p.net_flows), digits(p.income), digits(p.costs),
       p.unvalued_reason}
    end
  end

  # Interest, standalone fees and taxes, currency effect on cash. Every
  # currency that counts has a rate from its first booking on, so the fourth
  # line is zero (unrated_value_test.exs has the others).
  defp lines(%{remainder: remainder}) do
    assert digits(remainder.unrated_value) == "0"

    {digits(remainder.interest), digits(remainder.standalone_fees_and_taxes),
     digits(remainder.cash_currency_effect)}
  end

  defp sum(decimals), do: Enum.reduce(decimals, Decimal.new("0"), &Decimal.add/2)

  # I1: `result` adds up to the money result `summary` reads off the plain
  # walk of the same scope and period, and no line is a plug.
  defp assert_adds_up(result, summary, label) do
    totals = result.totals

    money_result =
      summary.end_value
      |> Decimal.sub(summary.start_value)
      |> Decimal.sub(summary.net_external_flows)

    assert_decimal(totals.result, money_result, "#{label}: result")

    assert_decimal(
      Decimal.add(totals.positions, totals.remainder),
      totals.result,
      "#{label}: positions plus remainder"
    )

    contributions = Enum.map(result.positions, & &1.contribution)
    assert_decimal(sum(contributions), totals.positions, "#{label}: positions")
    assert_decimal(sum(Map.values(result.remainder)), totals.remainder, "#{label}: remainder")
    assert contributions == Enum.sort(contributions, {:desc, Decimal}), "#{label}: order"

    for p <- result.positions do
      own = [p.end_value, Decimal.negate(p.start_value), Decimal.negate(p.net_flows)]
      own = sum(own ++ [p.income, Decimal.negate(p.costs)])
      assert_decimal(p.contribution, own, "#{label}: #{p.name}")
    end

    assert result.start_date == summary.start_date, label
    # #1055: both reads of one scope and window name the same accounts.
    assert result.unvalued_cash_accounts == summary.unvalued_cash_accounts, label
  end

  # -- I1 -------------------------------------------------------------------------

  # A window from the first booking ("3y" and "5y" reach before it and read
  # the same one), windows that start later, one that ends before today, a
  # year after today and a range before the history.
  @periods [
    "max",
    "ytd",
    "1y",
    {:year, 2025},
    {:year, 2027},
    {:range, ~D[2025-03-01], ~D[2026-02-28]},
    {:range, ~D[2024-01-01], ~D[2024-06-30]}
  ]

  # User story (FR-41, ADR-0051 §1, §3, §4, §6):
  # As a local portfolio maintainer (and the agent I run),
  # I want the positions and three itemised remainder lines to add up to the
  # period's money result to the cent and beyond, for any period and scope,
  # so that the table agrees with the "+x EUR in the period" figure beside my
  # TTWROR instead of being a third number nobody can reconcile.
  #
  # Acceptance criteria (ADR-0051 I1):
  # - The positions plus the remainder lines sum to end − start − net external
  #   flows, exact in Decimal, for every kind of period and every scope (a
  #   portfolio, a portfolio narrowed by a view, a view across portfolios, the
  #   Everything view), on a world with a cross-currency position, a dividend,
  #   interest, a standalone fee, deliveries, a split, a transfer, a snapshot
  #   and unvalued positions.
  # - The money result is the one the performance read shows for the same
  #   period and scope.
  # - No line is a plug: each remainder line equals the sum of its own
  #   bookings, pinned for three periods; each position's contribution is
  #   end − start − net flows + income − costs; positions are sorted largest
  #   first.
  # - A window holding no walked day is empty: no positions, never zeros.
  test "positions plus remainder sum exactly to the money result, every period and scope (I1)" do
    %{rich: rich, reserve: reserve, view: view} = rich_world()
    pid = rich.portfolio.id

    for {scope, contribution, walk} <- scopes(pid, view.id), period <- @periods do
      {:ok, result} = contribution.(period)
      {:ok, summary} = Performance.summarise(walk, period)
      label = "#{scope} #{inspect(period)}"
      assert_adds_up(result, summary, label)

      if period in [{:year, 2027}, {:range, ~D[2024-01-01], ~D[2024-06-30]}],
        do: assert({result.start_date, result.positions} == {nil, []}, label)
    end

    # The whole history, by hand (see the world's comment for the bookings):
    # name, contribution, net flows, income, costs, why it counted zero.
    max = contribution!(pid, period: "max")

    assert rows(max) == [
             # 90 units at 70 (100 after the split, 40 of them moved to Depot
             # D, 10 sold from there at 66): bought for 5000, sold for 660, a
             # 40 dividend, fees of 5 and 2.
             {"Euro Fund", "1993", "4340", "40", "7", nil},
             # 20 x 50 USD at the hub rate (800, settled at 820 EUR) and 4 x 55
             # USD at 0.625 (137.5, a fee of 1 USD); 24 end at 60 USD x 0.78125.
             {"US Tech", "186.875", "937.5", "0", "0.625", nil},
             # 6 left at 125 USD x 0.78125, bought 800, sold 325 (4 x 130 x
             # 0.625), an 8 USD dividend at 0.78125, fees of 2 USD at 0.625.
             {"US Corp", "115.9375", "475", "6.25", "1.25", nil},
             # 10 x 20 bought, 10 x 25 sold.
             {"Flip Share", "48", "-50", "0", "2", nil},
             # Delivered at its booked 30, ends at 33.
             {"Gift Fund", "30", "300", "0", "0", nil},
             {"Ghost Fund", "0", "0", "0", "0", :no_price},
             {"Yen Co", "0", "0", "0", "0", :no_rate}
           ]

    # Interest 12 EUR + 3 USD x 0.625; fee -7 and refund +6; the settlement
    # difference -20 (800 at the hub rate, 820 paid) and the USD balance's
    # revaluation: 1000 x (0.625 - 0.8) + 1300 x (0.78125 - 0.625).
    assert lines(max) == {"13.875", "-1", "8.125"}
    assert digits(max.totals.positions) == "2373.8125"
    assert digits(max.totals.result) == "2394.8125"
    assert lines(contribution!(pid, period: {:year, 2025})) == {"12", "-7", "-195"}
    assert lines(contribution!(pid, period: "ytd")) == {"1.875", "6", "203.125"}

    # The view sees Depot A, Depot C and Cash EUR. 40 Euro Fund leave at 60 on
    # the transfer; the sale from Depot D only brings cash in; the US Tech
    # bought with USD arrives at the cash it cost, 221 USD x 0.625, of which
    # the fee of 1 USD x 0.625 is its cost, because its shares are in the view
    # (#1510, ADR-0027's amendment of 2026-12-03), so 220 USD x 0.625 is its
    # flow; the USD account and its interest, and US Corp, stay outside.
    core = contribution!(pid, view: view.id, period: "max")

    assert rows(core) == [
             {"Euro Fund", "1635", "2600", "40", "5", nil},
             {"US Tech", "186.875", "937.5", "0", "0.625", nil},
             {"Flip Share", "48", "-50", "0", "2", nil},
             {"Gift Fund", "30", "300", "0", "0", nil},
             {"Ghost Fund", "0", "0", "0", "0", :no_price},
             {"Yen Co", "0", "0", "0", "0", :no_rate}
           ]

    assert lines(core) == {"12", "-1", "-20"}
    assert digits(core.totals.result) == "1890.875"

    # #1055: the CHF reserve counted zero on every day since its deposit and
    # its currency never got a rate, so it is named with no first-rate date;
    # Core leaves the account out, and names nothing.
    assert [account] = max.unvalued_cash_accounts
    assert_decimal(account.balance, "500", "the reserve's balance")

    assert Map.delete(account, :balance) == %{
             cash_account_id: reserve.id,
             name: "Reserve CHF",
             currency_code: "CHF",
             unvalued_days: Date.diff(@today, ~D[2025-04-01]) + 1,
             unvalued_reason: :no_rate,
             unvalued_through_end: true,
             first_rate_date: nil
           }

    assert core.unvalued_cash_accounts == []
    assert core.view_id == view.id
  end

  # -- #1051: a cross-currency trade's fees and taxes ----------------------------
  #
  # Invented figures only. One EUR-base portfolio: Cash EUR settles Depot A,
  # Cash USD settles Depot B, and one USD security is bought and sold through
  # Cash EUR (ADR-0015). A cross-currency trade records its fees and taxes in
  # its cash account's currency, the cash leg they are part of
  # (`Ledger.SettlementGuard`). EUR/USD moves 1.25 -> 1.6 (0.8 -> 0.625 EUR
  # per USD), so every figure is exact in Decimal and computable by hand.
  #
  #   2025-12-01  deposit 2000 EUR, deposit 500 USD
  #               buy US Fund 10 @ 100 USD into Depot A, settled 790 EUR,
  #               fees 5 and taxes 1 EUR (796 EUR paid)
  #   2026-02-02  buy US Fund 5 @ 110 USD into Depot A, settled 440 EUR,
  #               fees 3.50 and taxes 0.50 EUR (444 EUR paid)
  #   2026-03-02  buy US Fund 2 @ 105 USD into Depot B from Cash USD, fees
  #               1 USD (211 USD paid: a same-currency trade)
  #   2026-05-04  sell US Fund 6 @ 120 USD from Depot A, settled 446.40 EUR,
  #               fees 4 and taxes 2 EUR (440.40 EUR received)
  #
  # The view "Core" sees Depot A and Cash EUR; Depot B and Cash USD are out
  # of view.
  defp cross_world do
    world = base_world(name: "Cross", cash_name: "Cash EUR", depot_name: "Depot A")

    usd =
      world.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot B")
      |> Map.put(:portfolio, world.portfolio)

    fund = create_security!(name: "US Fund", ticker: "USF", currency: "USD")

    put_rate!("USD", ~D[2025-11-17], "1.25")
    put_rate!("USD", ~D[2026-04-09], "1.6")

    deposit!(world, "2000", ~D[2025-12-01])
    deposit!(usd, "500", ~D[2025-12-01], currency: "USD")

    cross_trade!(world, fund,
      quantity: "10",
      price: "100",
      settled: "790",
      fees: "5",
      taxes: "1",
      gross: "796",
      date: ~D[2025-12-01]
    )

    cross_trade!(world, fund,
      quantity: "5",
      price: "110",
      settled: "440",
      fees: "3.50",
      taxes: "0.50",
      gross: "444",
      date: ~D[2026-02-02]
    )

    buy!(usd, fund,
      quantity: "2",
      price: "105",
      fees: "1",
      date: ~D[2026-03-02],
      currency: "USD"
    )

    cross_trade!(world, fund,
      type: "sell",
      quantity: "6",
      price: "120",
      settled: "446.40",
      fees: "4",
      taxes: "2",
      gross: "440.40",
      date: ~D[2026-05-04]
    )

    put_quotes!(fund, [
      {~D[2025-12-01], "100"},
      {~D[2025-12-31], "105"},
      {~D[2026-02-02], "110"},
      {~D[2026-06-30], "125"}
    ])

    view = view_over!([world.depot], [world.cash])

    %{world: world, view: view}
  end

  # User story (#1051, ADR-0051 §1, §3, ADR-0015):
  # As a local portfolio maintainer who buys USD securities through my EUR
  # account,
  # I want a position's costs to be the fees and taxes my broker charged in
  # euros, counted as euros,
  # so that the costs column shows what I paid, and the currency effect on
  # cash holds only what the broker's rate made of the trade.
  #
  # Acceptance criteria:
  # - A cross-currency trade's fees and taxes are its position's costs,
  #   converted from its cash account's currency, exact in Decimal.
  # - The walk's trade costs on the trade's day are the same figure, in a
  #   portfolio and in a view whose scope holds the trade's depot; a trade
  #   whose depot is out of view is not counted (#1510: its shares decide).
  # - The settlement difference left on cash_currency_effect is the hub value
  #   against the settled amount alone.
  # - The positions plus the remainder lines sum to the money result (I1).
  test "a cross-currency trade's fees and taxes are its position's costs, read in its account's currency (I1)" do
    %{world: world, view: view} = cross_world()
    pid = world.portfolio.id

    walk = Performance.analysis(pid, today: @today)
    max = contribution!(pid, period: "max")
    {:ok, summary} = Performance.summarise(walk, "max")
    assert_adds_up(max, summary, "portfolio")

    # Costs: 6 + 4 + 6 EUR on the three cross-currency trades, and 1 USD at
    # 0.8 on the Depot B buy: not 6, 4 and 6 read as USD (4.8, 3.2 and 3.75).
    # Net flows: 10 × 100 and 5 × 110 USD at 0.8, 2 × 105 USD at 0.8, 6 × 120
    # USD out at 0.625: 800 + 440 + 168 - 450. It ends with 11 units at 125
    # USD × 0.625 = 859.375.
    assert rows(max) == [{"US Fund", "-115.425", "958", "0", "16.8", nil}]

    # The settlement differences: 800 at the hub for 790 (+10), 440 for 440
    # (0), 450 for 446.40 (-3.60); and Cash USD's 289 USD revalued from 0.8
    # to 0.625 (-50.575).
    assert lines(max) == {"0", "0", "-44.175"}
    # 1200.40 EUR + 289 USD × 0.625 + 859.375, less 2000 EUR and 500 USD
    # × 0.8 paid in.
    assert digits(max.totals.result) == "-159.6"

    # The view sees Depot A and Cash EUR: the three cross-currency trades
    # whole, Depot B's buy and Cash USD not at all.
    core_walk = Performance.analysis(pid, view: view.id, today: @today)
    core = contribution!(pid, view: view.id, period: "max")
    {:ok, core_summary} = Performance.summarise(core_walk, "max")
    assert_adds_up(core, core_summary, "portfolio in the view")
    assert rows(core) == [{"US Fund", "-102.875", "790", "0", "16", nil}]
    assert lines(core) == {"0", "0", "6.4"}
    assert digits(core.totals.result) == "-96.475"

    # The walk's trade costs are the same figures, day by day.
    assert costs_by_day(walk) == %{
             ~D[2025-12-01] => "6",
             ~D[2026-02-02] => "4",
             ~D[2026-03-02] => "0.8",
             ~D[2026-05-04] => "6"
           }

    assert costs_by_day(core_walk) == %{
             ~D[2025-12-01] => "6",
             ~D[2026-02-02] => "4",
             ~D[2026-05-04] => "6"
           }
  end

  # The days on which the walk counts trade costs, and how much.
  defp costs_by_day(%{daily: daily}) do
    daily
    |> Map.new(&{&1.date, digits(Performance.trade_costs_of(&1))})
    |> Map.reject(fn {_date, costs} -> costs == "0" end)
  end

  # 10 P bought at 100 on 2026-03-01 from 1205 of cash, and worth 100 all
  # along; `cash_in_view?` says whether the view over its depot also sees the
  # cash account.
  defp viewed_world!(name, cash_in_view?) do
    world = base_world(name: name, cash_name: "Cash", depot_name: "Depot")
    share = create_security!(name: "P", ticker: nil)
    deposit!(world, "1205", ~D[2026-03-01])
    buy!(world, share, quantity: "10", price: "100", date: ~D[2026-03-01])
    put_quotes!(share, [{~D[2026-03-01], "100"}, {~D[2026-03-16], "100"}])
    view = view_over!([world.depot], if(cash_in_view?, do: [world.cash], else: []))
    Map.merge(world, %{share: share, view: view})
  end

  # User story (#1510, ADR-0027's amendment of 2026-12-03 §1, ADR-0051 §1's
  # sentence of the same day):
  # As a maintainer who reads a view's contribution table beside its
  # comparison with a snapshot,
  # I want a trade that crosses the view's edge to cost the view its fees and
  # taxes when its shares are in the view, wherever its cash account is,
  # so that the table and the comparison name one cost figure.
  #
  # Acceptance criteria, for the portfolio narrowed by the view and for the
  # view across portfolios:
  # - The positions' costs sum to the walk's trade costs over the window.
  # - Cash in view, 1 Q at 200 bought into a depot outside it, fee 5: the fee
  #   leaves inside the boundary outflow and costs the view nothing.
  # - Cash outside, 2 more P at 100 bought from it, fee 5: P's costs are 5,
  #   its net flows 1,000 + 200, its contribution −5.
  # - The same, and 3 P at 100 sold into that cash, fees 2 and taxes 1: P's
  #   costs 8, its net flows 900, its contribution −8.
  # - P's contribution is the view's whole money result (I1).
  test "the positions' costs sum to the walk's trade costs in a view" do
    leaves = fn w ->
      second = depot!(w.portfolio, w.cash, "Second depot")
      other = create_security!(name: "Q", ticker: nil)
      buy!(%{w | depot: second}, other, price: "200", fees: "5", date: ~D[2026-03-15])
    end

    top_up = fn w ->
      buy!(w, w.share, quantity: "2", price: "100", fees: "5", date: ~D[2026-03-15])
    end

    sale = fn w ->
      top_up.(w)

      sell!(w, w.share,
        quantity: "3",
        price: "100",
        fees: "2",
        taxes: "1",
        date: ~D[2026-03-16]
      )
    end

    today = ~D[2026-03-16]

    for {name, cash_in_view?, book!, contribution, net_flows, costs} <- [
          {"the shares leave the view", true, leaves, "0", "1000", "0"},
          {"the shares enter the view", false, top_up, "-5", "1200", "5"},
          {"a part of them is sold out of it", false, sale, "-8", "900", "8"}
        ] do
      w = viewed_world!(name, cash_in_view?)
      book!.(w)
      pid = w.portfolio.id
      opts = [period: "max", today: today]

      for {scope, result, walk} <- [
            {"portfolio in the view", Contribution.for_portfolio(pid, [view: w.view.id] ++ opts),
             Performance.analysis(pid, view: w.view.id, today: today)},
            {"view", Contribution.for_view(w.view.id, opts),
             Performance.view_analysis(w.view.id, today: today)}
          ] do
        label = "#{name}, #{scope}"
        {:ok, table} = result
        assert rows(table) == [{"P", contribution, net_flows, "0", costs, nil}], label
        assert_decimal(sum(Enum.map(walk.daily, &Performance.trade_costs_of/1)), costs, label)
        {:ok, summary} = Performance.summarise(walk, "max")
        assert_adds_up(table, summary, label)
        assert digits(table.totals.result) == contribution, label
      end
    end
  end
end
