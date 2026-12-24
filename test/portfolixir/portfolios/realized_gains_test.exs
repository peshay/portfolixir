defmodule Portfolixir.Portfolios.RealizedGainsTest do
  # What selling made, across every security: the whole report and the read of
  # its newest trades. A sale counts at the rate stored on its own close date;
  # without one it is left out and named, never read at a neighbouring day's
  # rate (D-1, #724). How a trade's own result forms, and the reasons a trade
  # has none, are closed_trade_currency_test's.
  #
  # The rates stand on days of 2015 that no other file uses: a currency has one
  # rate a day, and an async file that stored the same one would wait (#1018).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [capture_all_queries: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      book_days!: 3,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deliver_untraded!: 4,
      put_rate!: 3,
      sell!: 3
    ]

  alias Portfolixir.Clock
  alias Portfolixir.Ledger.TradeReturn
  alias Portfolixir.Portfolios.RealizedGains

  @no_exclusion %{count: 0, securities: []}

  # A second depot of `world`'s portfolio, whose account is in `currency`.
  defp in_currency(world, currency) do
    names = [cash_name: "#{currency} Cash", depot_name: "#{currency} Depot"]
    Map.merge(world, add_depot(world.portfolio, [currency: currency] ++ names))
  end

  # `world`'s trades of a new security in the account's currency.
  defp traded!(world, name, days) do
    security = create_security!(name: name, ticker: nil, currency: world.cash.currency_code)
    book_days!(world, security, days)
    security
  end

  # The months of a year that made or lost something, and its total.
  defp year(%{year: year, months: months, total: total}) do
    {year,
     for({month, made} <- months, digits(made) != "0", into: %{}, do: {month, digits(made)}),
     digits(total)}
  end

  describe "report/1" do
    # User story (#724, #807; plan D-3 of Sprint 13):
    # As a local portfolio maintainer,
    # I want the closed round trips of all securities listed, summed per month
    # and read as one total, a hit rate and an average holding period,
    # so that "what did selling actually make" has one answer, whose trades I
    # can see.
    #
    # Acceptance criteria:
    # - A trade's result is its proceeds, net of the sale's fees and taxes, less
    #   its cost, in the month of its close; one in dollars counts at the rate
    #   of its close date.
    # - The newest close and the newest year are first, each trade names its
    #   security.
    # - A trade that ends at exactly zero is no hit. The rate has four places,
    #   the holding period is a whole day.
    # - The payload states its basis.
    test "every closed trade counts once: in the list, in its month and in the three figures" do
      euros = base_world()
      dollars = in_currency(euros, "USD")
      put_rate!("USD", ~D[2015-03-06], "1.25")

      # Name, account, quantity; bought, sold (with fees); then what the list
      # reads: days held, cost, proceeds, result in percent and in euros.
      table = [
        # 100 USD at 1.25.
        {"Winner Co", dollars, "4", {~D[2015-02-04], "50"}, {~D[2015-03-06], "75", "0"},
         {30, "200", "300", "0.5", "80"}},
        {"Loser Co", euros, "10", {~D[2015-02-20], "100"}, {~D[2015-03-02], "80", "9.90"},
         {10, "1000", "790.1", "-0.2099", "-209.9"}},
        {"Even Co", euros, "5", {~D[2014-11-03], "20"}, {~D[2014-11-18], "20", "0"},
         {15, "100", "100", "0", "0"}}
      ]

      expected =
        for {name, world, quantity, {bought, cost}, {sold, price, fees}, figures} <- table do
          currency = world.cash.currency_code
          security = create_security!(name: name, ticker: nil, currency: currency)
          trade = [quantity: quantity, currency: currency]
          buy!(world, security, trade ++ [price: cost, date: bought])
          sell!(world, security, trade ++ [price: price, fees: fees, date: sold])
          {security.id, name, bought, sold, quantity, figures}
        end

      report = RealizedGains.report()

      assert Enum.map(report.trades, fn trade ->
               {trade.security_id, trade.security_name, trade.open_date, trade.close_date,
                digits(trade.quantity),
                {trade.holding_period_days, digits(trade.basis), digits(trade.proceeds),
                 digits(trade.realized_pnl_pct), digits(trade.realized_base)}}
             end) == expected

      assert Enum.map(report.annual, &year/1) == [
               {2015, %{3 => "-129.9"}, "-129.9"},
               {2014, %{}, "0"}
             ]

      # One hit of three, 55 days over three.
      assert Map.update!(report.summary, :realized_total, &digits/1) == %{
               realized_total: "-129.9",
               hit_rate: Decimal.new("0.3333"),
               average_holding_period_days: 18,
               trade_count: 3
             }

      assert report.base_currency == "EUR"
      assert report.excluded.count == 0
      assert report.unmatched_sells == %{count: 0, sells: []}

      basis = report.computation_basis
      assert basis.series =~ "FIFO"
      assert basis.reference =~ "EUR hub"
      assert basis.gaps =~ "excluded"
      assert basis.summary =~ "a break-even trade counts as a miss"
    end

    # User story (#724, D-1; #1198, the ADR-0015 amendment of 2026-10-09,
    # point 3 and identity 3):
    # As the operator reading the realized gains,
    # I want a sale that cannot be stated in my currency left out and named
    # under its reason,
    # so that no total is made with a guessed rate, and I reach for the right
    # remedy: the day's rate, or the lot's legs.
    #
    # Acceptance criteria:
    # - A rate stored the day after the close does not convert the sale, nor
    #   does the one of the day before: both are `no_rate`.
    # - A sale closing a lot booked in euros without its leg is
    #   `missing_settlement_leg`, although its close date has a rate.
    # - None of them is in the list, the months or the three figures; `excluded`
    #   counts and names them all, and each under its reason.
    test "a sale that cannot be converted is in no figure and is named under its reason" do
      euros = base_world()

      kept =
        traded!(euros, "Euro Co", [
          {~D[2015-02-02], buy: {"1", "100"}},
          {~D[2015-04-10], sell: {"1", "150"}}
        ])

      for {name, currency, rate_day} <- [
            {"Rated Later Co", "GBP", ~D[2015-04-21]},
            {"Rated Before Co", "USD", ~D[2015-04-19]}
          ] do
        put_rate!(currency, rate_day, "0.80")

        euros
        |> in_currency(currency)
        |> traded!(name, [
          {~D[2015-02-03], buy: {"2", "10"}},
          {~D[2015-04-20], sell: {"2", "30"}}
        ])
      end

      # Imported in the account's currency before a rate was stored: no leg.
      franc = create_security!(name: "Legless Co", ticker: nil, currency: "CHF")
      put_rate!("CHF", ~D[2015-04-24], "1.25")
      buy!(euros, franc, quantity: "10", price: "80", date: ~D[2015-02-05])

      cross_trade!(euros, franc,
        type: "sell",
        quantity: "10",
        price: "120",
        settled: "960",
        gross: "960",
        date: ~D[2015-04-24]
      )

      report = RealizedGains.report()

      assert Enum.map(report.trades, & &1.security_id) == [kept.id]
      assert Enum.map(report.annual, &year/1) == [{2015, %{4 => "50"}, "50"}]
      assert {report.summary.trade_count, digits(report.summary.realized_total)} == {1, "50"}

      assert report.excluded == %{
               count: 3,
               securities: ["Legless Co", "Rated Before Co", "Rated Later Co"],
               by_reason: %{
                 no_rate: %{count: 2, securities: ["Rated Before Co", "Rated Later Co"]},
                 missing_settlement_leg: %{count: 1, securities: ["Legless Co"]},
                 third_currency: @no_exclusion,
                 other_account_currency: @no_exclusion,
                 zero_amount: @no_exclusion
               }
             }
    end

    # User story (#984 rescoped, Sprint 17 T1b; UX-DR25):
    # As a local portfolio maintainer with an imported history, who bought 5 of
    # the 20 shares I sold and had 15 delivered in,
    # I want the part of a sale no buy covers named beside the figures, and the
    # 5 charged their share of the sale's fees and taxes,
    # so that a round trip missing from every total is a stated gap, and the
    # total and the percentage are the matched part's own.
    #
    # Acceptance criteria:
    # - The report names each such sale, newest first: its security, its date
    #   and the quantity no lot covered. Delivered shares open no lot, and a
    #   history that starts with the sale has none.
    # - 20 sold at 110 with fees 8 and taxes 32: the trade of 5 bought at 100 has
    #   540 of proceeds, a result of 40 and 8 %, here and in the newest trades.
    # - The unmatched part is in none of the figures, and the basis says why.
    test "the part of a sale no buy covers is named, and the rest carries its own costs" do
      world = base_world()
      delivered = create_security!(name: "Delivered Co", ticker: nil)
      partly = create_security!(name: "Partly Co", ticker: nil)

      for security <- [delivered, partly],
          do: deliver_untraded!(world, security, "15", date: ~D[2015-02-10])

      sell!(world, delivered, quantity: "10", price: "120", date: ~D[2015-05-13])

      only_sold = create_security!(name: "Only Sold Co", ticker: nil)
      sell!(world, only_sold, quantity: "7", price: "90", date: ~D[2015-05-11])

      buy!(world, partly, quantity: "5", price: "100", date: ~D[2015-02-11])

      sell!(world, partly,
        quantity: "20",
        price: "110",
        fees: "8",
        taxes: "32",
        date: ~D[2015-05-12]
      )

      report = RealizedGains.report()

      assert %{count: 3, sells: sells} = report.unmatched_sells

      assert Enum.map(sells, &{&1.security_id, &1.security_name, &1.date, digits(&1.quantity)}) ==
               [
                 {delivered.id, "Delivered Co", ~D[2015-05-13], "10"},
                 {partly.id, "Partly Co", ~D[2015-05-12], "15"},
                 {only_sold.id, "Only Sold Co", ~D[2015-05-11], "7"}
               ]

      assert [trade] = report.trades

      assert Enum.map(
               [trade.quantity, trade.basis, trade.proceeds, trade.realized_pnl_abs] ++
                 [trade.realized_pnl_pct, report.summary.realized_total],
               &digits/1
             ) == ["5", "500", "540", "40", "0.08", "40"]

      assert %{trades: [newest]} = RealizedGains.newest_trades(5)
      assert digits(newest.realized_base) == "40"

      basis = report.computation_basis.unmatched_sells
      assert basis =~ "an inbound delivery opens no lot"
      assert basis =~ "The closed part carries the sell's fees and taxes prorated"
    end
  end

  # User story (#724, #807, #1030):
  # As a maintainer who has not sold anything yet,
  # I want both reads to say so,
  # so that no hit rate and no holding period is made of nothing.
  #
  # Acceptance criteria:
  # - The total is zero, the hit rate and the holding period are absent: the
  #   average of nothing is not zero.
  # - Every list and every reason is there, empty.
  test "without a sell both reads are empty and state no average" do
    world = base_world()
    buy!(world, create_security!(ticker: nil), date: ~D[2015-02-10])

    none = %{
      count: 0,
      securities: [],
      by_reason: %{
        no_rate: @no_exclusion,
        missing_settlement_leg: @no_exclusion,
        third_currency: @no_exclusion,
        other_account_currency: @no_exclusion,
        zero_amount: @no_exclusion
      }
    }

    report = RealizedGains.report()

    assert {report.trades, report.annual, report.excluded} == {[], [], none}
    assert report.unmatched_sells == %{count: 0, sells: []}

    assert report.summary == %{
             realized_total: Decimal.new("0"),
             hit_rate: nil,
             average_holding_period_days: nil,
             trade_count: 0
           }

    assert RealizedGains.newest_trades(5) == %{
             base_currency: "EUR",
             trades: [],
             excluded: none,
             excluded_securities: Map.new(none.by_reason, fn {reason, _} -> {reason, []} end)
           }
  end

  # User story (#724, #1030):
  # As a maintainer who keeps the first portfolio in dollars,
  # I want both reads in dollars when I name no currency,
  # so that a dollar profit is not shown as euros, or left out for want of a
  # rate it does not need.
  #
  # Acceptance criteria:
  # - The first portfolio's base currency counts, not the euro and not a later
  #   portfolio's; no rate is stored here and none is needed.
  test "without a currency given both reads are in the first portfolio's" do
    dollars = base_world(name: "First Portfolio", currency: "USD")
    base_world(name: "Second Portfolio", currency: "EUR")

    traded!(dollars, "Dollar Co", [
      {~D[2015-06-01], buy: {"10", "100"}},
      {~D[2015-06-30], sell: {"10", "150"}}
    ])

    report = RealizedGains.report()

    for {name, read} <- [report: report, newest: RealizedGains.newest_trades(5)] do
      made = Enum.map(read.trades, &digits(&1.realized_base))
      assert {name, read.base_currency, made, read.excluded.count} == {name, "USD", ["500"], 0}
    end

    assert digits(report.summary.realized_total) == "500"
  end

  # User story (ADR-0004, amendment of 2026-12-03, point 1):
  # As a maintainer who has entered a sale with the date it will be booked on,
  # I want it in neither read before that day,
  # so that the Overview shows no gain I have not made yet.
  #
  # Acceptance criteria:
  # - 4 of 10 shares are sold already, the other 6 on a day ahead: both reads
  #   have the first sale alone. (A security whose only sale is ahead is not
  #   read at all, so the first sale is what makes the second one a question.)
  test "a sale dated ahead is in neither read" do
    ahead = &Date.add(Clock.today(), &1)

    traded!(base_world(), "Partly Sold Co", [
      {ahead.(-60), buy: {"10", "20"}},
      {ahead.(-30), sell: {"4", "25"}},
      {ahead.(5), sell: {"6", "30"}}
    ])

    for {name, read} <- [report: RealizedGains.report(), newest: RealizedGains.newest_trades(5)] do
      made =
        Enum.map(read.trades, &{&1.close_date, digits(&1.quantity), digits(&1.realized_base)})

      assert {name, made} == {name, [{ahead.(-30), "4", "20"}]}
    end
  end

  describe "newest_trades/2" do
    # Closed trades whose order the read keeps exactly as the report has it: a
    # tie of close dates across two securities, two sells of one security on one
    # day and one of it months before them, a sell of two lots, a pound sale
    # converted at its close date's rate and one without a rate, a sale of
    # delivered shares (no trade), and trades older than the cut.
    defp newest_world! do
      euros = base_world()
      pounds = in_currency(euros, "GBP")
      put_rate!("GBP", ~D[2015-09-16], "0.80")

      for {world, name, days} <- [
            {euros, "Oldmoor Paper",
             [{~D[2012-02-01], buy: {"3", "100"}}, {~D[2012-03-01], sell: {"3", "110"}}]},
            {euros, "Longacre Rail",
             [{~D[2013-06-03], buy: {"10", "100"}}, {~D[2015-07-01], sell: {"10", "144"}}]},
            {euros, "Tie Alpha",
             [
               {~D[2013-07-01], buy: {"5", "100"}},
               {~D[2014-02-03], buy: {"5", "110"}},
               {~D[2015-08-10], sell: {"10", "120"}}
             ]},
            {euros, "Tie Bravo",
             [{~D[2015-07-02], buy: {"4", "50"}}, {~D[2015-08-10], sell: {"4", "45"}}]},
            {euros, "Twice Sold Co",
             [
               {~D[2014-05-06], buy: {"12", "10"}},
               {~D[2015-03-02], sell: {"2", "11"}},
               {~D[2015-09-01], sell: {"4", "12"}, sell: {"6", "9"}}
             ]},
            {pounds, "Unrated Pound plc",
             [{~D[2015-07-09], buy: {"2", "10"}}, {~D[2015-09-20], sell: {"2", "30"}}]},
            {pounds, "Rated Pound plc",
             [{~D[2014-05-09], buy: {"2", "10"}}, {~D[2015-09-16], sell: {"2", "20"}}]},
            {euros, "Delivered Only AG",
             [{~D[2015-07-10], deliver_in: {"5", nil}}, {~D[2015-10-01], sell: {"5", "20"}}]}
          ],
          do: traded!(world, name, days)

      euros
    end

    # How many queries `fun` sends, those of its tasks too (an Ecto preload of
    # several associations runs in tasks).
    defp queries(fun) do
      {_result, queries} = capture_all_queries(fun)
      length(queries)
    end

    # How many trades `fun` annualizes, traced in a process of its own, so that
    # no other test's calls are counted.
    defp annualized(fun) do
      # A module that is not loaded yet has no function to trace.
      Code.ensure_loaded!(TradeReturn)
      session = :trace.session_create(:annualized_trades, self(), [])

      reader =
        Task.async(fn ->
          receive do: (:read -> fun.())
        end)

      assert :trace.function(session, {TradeReturn, :annualized, 2}, true, [:local]) == 1
      :trace.process(session, reader.pid, true, [:call])
      send(reader.pid, :read)
      Task.await(reader)
      delivered = :trace.delivered(session, reader.pid)
      assert_receive {:trace_delivered, _pid, ^delivered}
      :trace.session_destroy(session)
      calls(0)
    end

    defp calls(count) do
      receive do
        {:trace, _pid, :call, {TradeReturn, :annualized, _args}} -> calls(count + 1)
      after
        0 -> count
      end
    end

    # User story (#1030):
    # As a local portfolio maintainer landing on the Overview,
    # I want the closed-trades card to read the realized report's newest rows,
    # computed without the rest of the report,
    # so that the card is cheaper and never a different card.
    #
    # Acceptance criteria:
    # - The newest `limit` converted trades, in the report's order (ties
    #   included), with the same fields and figures, the annualized return
    #   among them; a pound trade's result at its close date's rate.
    # - The same exclusions, over every trade, and the same base currency.
    test "the newest trades are the report's own, cut to the limit" do
      newest_world!()
      report = RealizedGains.report()

      for limit <- [1, 3, 5, 50] do
        assert Map.take(RealizedGains.newest_trades(limit), [:base_currency, :trades, :excluded]) ==
                 %{
                   base_currency: report.base_currency,
                   trades: Enum.take(report.trades, limit),
                   excluded: report.excluded
                 }
      end

      newest = RealizedGains.newest_trades(5)

      # (40 - 20) GBP at 0.80 GBP a euro are 25 EUR.
      assert Enum.map(newest.trades, &{&1.security_name, &1.close_date, digits(&1.realized_base)}) ==
               [
                 {"Rated Pound plc", ~D[2015-09-16], "25"},
                 {"Twice Sold Co", ~D[2015-09-01], "8"},
                 {"Twice Sold Co", ~D[2015-09-01], "-6"},
                 {"Tie Bravo", ~D[2015-08-10], "-20"},
                 {"Tie Alpha", ~D[2015-08-10], "150"}
               ]

      assert newest.excluded.by_reason.no_rate == %{count: 1, securities: ["Unrated Pound plc"]}
      assert Enum.all?(newest.trades, &Map.has_key?(&1, :annualized_return))
    end

    # User story (#1320, the Overview's polish list #1358; Sprint 31 D3):
    # As the operator reading the note under „Verkaufsrückblick“,
    # I want two left-out securities of one name told apart,
    # so that „Twin Pound plc“ twice does not read as one sale named twice.
    #
    # Acceptance criteria:
    # - The read names each left-out security by its id and name per reason
    #   (`excluded_securities`), one entry per security, by name then id;
    #   the `excluded` summary stays the report's.
    test "the left-out securities carry their ids, twins apart" do
      pounds = in_currency(base_world(), "GBP")

      # Each sold in two parts: two sales left out, the security named once.
      twins =
        for _twin <- 1..2 do
          traded!(pounds, "Twin Pound plc", [
            {~D[2015-07-09], buy: {"2", "10"}},
            {~D[2015-10-20], sell: {"1", "30"}},
            {~D[2015-10-21], sell: {"1", "31"}}
          ])
        end

      newest = RealizedGains.newest_trades(5)

      assert newest.excluded.by_reason.no_rate == %{count: 4, securities: ["Twin Pound plc"]}

      assert newest.excluded_securities.no_rate ==
               twins
               |> Enum.sort_by(& &1.id)
               |> Enum.map(&%{security_id: &1.id, security_name: "Twin Pound plc"})

      assert newest.excluded_securities.missing_settlement_leg == []
    end

    # User story (#1030):
    # As the operator whose Overview is the landing page,
    # I want the read of the newest trades to compute only the trades it
    # returns,
    # so that it does not cost more with every trade I ever closed.
    #
    # Acceptance criteria:
    # - Its query count does not grow with the number of sold securities: the
    #   transactions are read once, not per security. (The whole report's
    #   count does grow.)
    # - Of the nine closed trades it annualizes the five it returns; the report
    #   annualizes them all.
    test "the read computes only the trades it returns, in queries that do not grow" do
      world = newest_world!()

      assert annualized(fn -> RealizedGains.newest_trades(5) end) == 5
      assert annualized(fn -> RealizedGains.report() end) == 9

      before_newest = queries(fn -> RealizedGains.newest_trades(5) end)
      before_report = queries(fn -> RealizedGains.report() end)

      for n <- 1..6 do
        traded!(world, "Extra Holdings #{n}", [
          {~D[2013-07-03], buy: {"10", "100"}},
          {~D[2015-07-01], sell: {"10", "105"}}
        ])
      end

      after_newest = queries(fn -> RealizedGains.newest_trades(5) end)
      after_report = queries(fn -> RealizedGains.report() end)

      assert after_newest == before_newest
      assert after_report > before_report
      assert after_newest < after_report
    end
  end
end
