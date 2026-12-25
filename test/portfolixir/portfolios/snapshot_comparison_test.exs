defmodule Portfolixir.Portfolios.SnapshotComparisonTest do
  # The holdings a depot snapshot froze, held to today, beside what the scope
  # really returned since (ADR-0027). Every name and amount is invented.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1, digits: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deposit!: 3,
      deposit!: 4,
      depot!: 3,
      put_quote!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3,
      split!: 3,
      unique: 1,
      view_over!: 2
    ]

  import Portfolixir.StoredRows, only: [store_close!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios.SnapshotComparison
  alias Portfolixir.Portfolios.Snapshots

  @as_of ~D[2026-02-15]
  @today ~D[2026-03-10]

  # User story (ADR-0027; its basis: AGENTS.md, "Every metric … must state its
  # computation basis"):
  # As a local portfolio maintainer who restructured my strategy,
  # I want the holdings frozen by a snapshot valued buy-and-hold over the real
  # stored quote history and compared against my real TTWROR since that date,
  # so that I can see whether I would have done better keeping what I had.
  #
  # Acceptance criteria:
  # - The snapshot side is the exact position set at the as-of date, over every
  #   depot, valued on each day by the last close on or before it, converted to
  #   the base currency through the EUR hub at that day's stored rate.
  # - No trades and no flows enter the snapshot side: trades after the as-of
  #   date change only the real side, the TTWROR chained since that date.
  # - Both sides are indexed to 1 on the as-of date.
  # - The result states its basis: gross and price return only, the window, the
  #   currency, the cost kinds removed and kept, and how a day without a price
  #   and a position without one are treated.
  test "the frozen holdings are valued buy and hold, beside the real return since their day" do
    world = base_world()
    second = %{world | depot: depot!(world.portfolio, world.cash, "Second Depot")}
    euro = create_security!(name: "Euro AG", ticker: nil)
    dollar = create_security!(name: "Dollar Inc", ticker: nil, currency: "USD")

    deposit!(world, "10000", ~D[2026-01-02])
    buy!(world, euro, quantity: "10", price: "100", date: ~D[2026-01-05])
    sell!(world, euro, quantity: "5", price: "105", date: ~D[2026-02-01])
    buy!(world, dollar, quantity: "2", price: "50", date: ~D[2026-01-10])
    buy!(second, dollar, quantity: "3", price: "50", date: ~D[2026-01-10])
    # 9,275 EUR of cash are left, and 5 of each security.

    put_quotes!(euro, [{~D[2026-02-14], "110"}, {@today, "120"}])
    put_quotes!(dollar, [{@as_of, "60"}, {@today, "66"}])
    put_rate!("USD", ~D[2026-02-13], "1.20")
    put_rate!("USD", ~D[2026-03-09], "1.10")

    snapshot = snapshot!(@as_of)

    # After the day: only the real side moves with it.
    buy!(world, euro, quantity: "10", price: "115", date: ~D[2026-03-01])

    comparison = compare!(world, snapshot)

    # 5 x 110 + 5 x 60 / 1.20, and 5 x 120 + 5 x 66 / 1.10.
    assert digits(comparison.as_of_value) == "800"
    assert digits(comparison.current_value) == "900"
    assert digits(comparison.snapshot_return) == "0.125"

    # From 10,075 EUR to 10,225, and no money came in or left.
    assert digits(comparison.real_ttwror, 10) == "0.0148883375"

    point =
      &{digits(&1.snapshot_value), digits(&1.snapshot_indexed), digits(&1.real_indexed, 10)}

    assert Enum.map(comparison.series, & &1.date) == Enum.to_list(Date.range(@as_of, @today))
    assert point.(List.first(comparison.series)) == {"800", "1", "1"}
    assert point.(List.last(comparison.series)) == {"900", "1.125", "1.0148883375"}

    assert comparison.base_currency == "EUR"
    assert comparison.gaps.unvalued_securities == []
    assert digits(comparison.transaction_costs) == "0"

    basis = comparison.basis
    assert %{gross: true, price_return_only: true, base_currency: "EUR"} = basis
    assert basis.window == %{from: @as_of, to: @today}
    assert basis.costs_removed == ["trade_fees", "trade_taxes"]
    assert basis.costs_kept == ["standalone_fees", "standalone_taxes", "dividend_withholding"]
    assert basis.costs_scope =~ "its shares are in the view, wherever its cash account"
    assert basis.gaps =~ "(a stored close of 0 or below is not a price)"
    assert basis.gaps =~ "carried forward"
    assert basis.gaps =~ "gaps.unvalued_securities"
    assert basis.gaps =~ "never valued at 0"
  end

  # User story (ADR-0027):
  # As a local portfolio maintainer who took a snapshot of one view,
  # I want the positions of that view frozen and no others,
  # so that a depot outside it does not change what the view would have made.
  #
  # Acceptance criteria:
  # - The view's depot went from 1,000 to 1,100, the one outside it from 1,000
  #   to 500: the view's snapshot reads the first alone, a snapshot of
  #   everything both.
  test "a view's snapshot freezes the positions of the view alone" do
    world = base_world()
    other = %{world | depot: depot!(world.portfolio, world.cash, "Other Depot")}

    for {place, name, units, before, now} <- [
          {world, "Inside AG", "10", "100", "110"},
          {other, "Outside AG", "5", "200", "100"}
        ] do
      security = create_security!(name: name, ticker: nil)
      buy!(place, security, quantity: units, price: before, date: ~D[2026-01-05])
      put_quotes!(security, [{~D[2026-02-14], before}, {@today, now}])
    end

    read =
      for {name, view_id} <- [view: view_over!([world.depot], []).id, everything: nil] do
        comparison = compare!(world, snapshot!(@as_of, view_id))

        {name, digits(comparison.as_of_value), digits(comparison.current_value),
         digits(comparison.snapshot_return)}
      end

    assert read == [{:view, "1000", "1100", "0.1"}, {:everything, "2000", "1600", "-0.2"}]
  end

  # User story (ADR-0010, #545):
  # As a local portfolio maintainer who holds a share no feed quotes,
  # I want the real side to earn nothing on the day a new purchase re-prices the
  # shares I had,
  # so that the comparison does not credit my changes with a gain no market
  # made.
  #
  # Acceptance criteria:
  # - Ten units at 50 are worth 1,000 once ten more are bought at 100, with the
  #   money for them paid in that day; a quoted fund stays at 1,000. The real
  #   return is 0, before the trades' costs too, on that day and since.
  test "a purchase that re-prices an unquoted share is no return on the real side" do
    world = base_world()
    fund = create_security!(name: "Quoted Fund", ticker: nil)
    unquoted = create_security!(name: "Unquoted AG", ticker: nil)

    deposit!(world, "1500", ~D[2026-01-02])
    buy!(world, fund, quantity: "10", price: "100", date: ~D[2026-01-05])
    put_quotes!(fund, [{~D[2026-01-05], "100"}])
    buy!(world, unquoted, quantity: "10", price: "50", date: ~D[2026-01-05])

    deposit!(world, "1000", ~D[2026-03-01])
    buy!(world, unquoted, quantity: "10", price: "100", date: ~D[2026-03-01])

    comparison = compare!(world, snapshot!(@as_of))

    assert {digits(comparison.real_ttwror), digits(comparison.real_ttwror_before_costs)} ==
             {"0", "0"}

    assert Enum.uniq(Enum.map(comparison.series, &digits(&1.real_indexed))) == ["1"]
  end

  # User story (#1690; ADR-0010, amendment of 2026-12-24):
  # As a local portfolio maintainer who bought dollar shares before the
  # instance held a dollar rate,
  # I want the real side to earn nothing by the purchase or by the first rate,
  # so that my changes are credited with no market move that was none.
  #
  # Acceptance criteria:
  # - 400 of 1,400 euros spent on dollar shares after the snapshot's day, whose
  #   500 dollars read 400 euros at the first rate, 1.25: the real return is 0
  #   on every day, before the trades' costs too, though the real value falls
  #   to 1,000 and rises to 1,400 again.
  # - The dollar share, not held on the snapshot's day, is on no other side.
  test "a purchase before the currency's first rate is no return on the real side" do
    world = base_world()
    fund = create_security!(name: "Quoted Fund", ticker: nil)
    dollar = create_security!(name: "Dollar Share", ticker: nil, currency: "USD")

    deposit!(world, "1400", ~D[2026-01-02])
    buy!(world, fund, quantity: "10", price: "100", date: ~D[2026-01-05])
    put_quotes!(fund, [{~D[2026-01-05], "100"}])

    cross_trade!(world, dollar,
      quantity: "5",
      price: "100",
      settled: "400",
      gross: "400",
      date: ~D[2026-02-20]
    )

    put_quotes!(dollar, [{~D[2026-02-20], "100"}])
    put_rate!("USD", ~D[2026-03-03], "1.25")

    comparison = compare!(world, snapshot!(@as_of))

    assert {digits(comparison.real_ttwror), digits(comparison.real_ttwror_before_costs)} ==
             {"0", "0"}

    assert Enum.uniq(Enum.map(comparison.series, &digits(&1.real_indexed))) == ["1"]
    assert digits(comparison.current_value) == "1000"
  end

  # User story (ADR-0027; #1473, ADR-0051's amendment of 2026-11-21, item 1):
  # As a local portfolio maintainer,
  # I want a frozen position that cannot be priced on the snapshot's day left
  # out and named with its reason,
  # so that it never counts as zero inside the totals.
  #
  # Acceptance criteria:
  # - A position without a close above 0 by that day, and one without a rate
  #   path into the base currency by then, are in no total.
  # - They are listed by security id, the order Wealth's valuation uses, so the
  #   note that names them reads the same on every visit: here they are more
  #   than a small map keeps in order.
  test "a position without a price or a rate by the snapshot's day is left out and named" do
    world = base_world()
    priced = create_security!(name: "Priced AG", ticker: nil)
    put_quotes!(priced, [{~D[2026-02-14], "110"}, {@today, "120"}])
    buy!(world, priced, quantity: "5", price: "100", date: ~D[2026-01-05])

    rows =
      [
        {"Priced at 0 alone", "EUR", :no_quote_at_as_of},
        {"First priced after the day", "EUR", :no_quote_at_as_of},
        {"First rated after the day", "GBP", :no_fx_rate},
        {"Never rated", "JPY", :no_fx_rate}
      ] ++ for n <- 30..1//-1, do: {"Never priced #{n}", "EUR", :no_quote_at_as_of}

    held =
      for {name, currency, _reason} <- rows, into: %{} do
        security = create_security!(name: name, ticker: nil, currency: currency)
        buy!(world, security, quantity: "3", price: "10", date: ~D[2026-01-20])
        {name, security}
      end

    store_close!(held["Priced at 0 alone"], ~D[2026-02-10], "0")
    put_quotes!(held["First priced after the day"], [{~D[2026-02-16], "15"}])
    put_quotes!(held["First rated after the day"], [{~D[2026-02-10], "60"}])
    put_quotes!(held["Never rated"], [{~D[2026-02-10], "60"}])
    put_rate!("GBP", ~D[2026-02-16], "0.8")

    comparison = compare!(world, snapshot!(@as_of))

    assert digits(comparison.as_of_value) == "550"
    assert digits(comparison.current_value) == "600"

    assert Enum.map(
             comparison.gaps.unvalued_securities,
             &{&1.security_id, &1.security_name, &1.reason}
           ) == for({name, _currency, reason} <- rows, do: {held[name].id, name, reason})
  end

  # User story (ADR-0027):
  # As a local portfolio maintainer,
  # I want a snapshot of a day on which I held nothing to say so,
  # so that an empty comparison is an answer and not an error.
  #
  # Acceptance criteria:
  # - Its value is 0 and it has no return and no series. The real side has a
  #   return where the scope had money on that day, and none before.
  # - Without two returns to compare the costs are neither recovered nor not:
  #   they and the return before them stand by themselves.
  test "with nothing held on the snapshot's day the comparison is empty" do
    # What was booked, then the real return since the day, the one before the
    # costs, and the costs.
    table = [
      {"nothing at all", fn _world, _security -> :ok end, {nil, nil, "0"}},
      {"the first booking after the day",
       fn world, security ->
         deposit!(world, "1000", ~D[2026-03-01])
         buy!(world, security, quantity: "5", price: "100", date: ~D[2026-03-02])
       end, {nil, nil, "0"}},
      {"money on the day, a purchase after it",
       fn world, security ->
         deposit!(world, "1000", ~D[2026-02-01])
         buy!(world, security, quantity: "5", price: "100", fees: "10", date: ~D[2026-03-02])
       end, {"-0.01", "0", "10"}}
    ]

    read =
      for {name, book!, _expected} <- table do
        world = base_world(name: name)
        security = create_security!(name: name, ticker: nil)
        put_quotes!(security, [{~D[2026-03-02], "100"}])
        book!.(world, security)

        comparison = compare!(world, snapshot!(@as_of))
        assert {name, comparison.series, comparison.snapshot_return} == {name, [], nil}
        assert {name, digits(comparison.as_of_value)} == {name, "0"}
        assert {name, comparison.gaps.unvalued_securities} == {name, []}
        assert %{state: :not_comparable, outstanding: nil} = comparison.cost_recovery, name

        {name,
         {digits(comparison.real_ttwror), digits(comparison.real_ttwror_before_costs),
          digits(comparison.transaction_costs)}}
      end

    assert read == for({name, _book!, expected} <- table, do: {name, expected})
  end

  # User story (ADR-0027, ADR-0007):
  # As a local portfolio maintainer whose securities are not all in euros,
  # I want each frozen position converted along the stored EUR-hub rates,
  # so that no currency reads as zero.
  #
  # Acceptance criteria:
  # - A position in the portfolio's own currency needs no stored rate, whatever
  #   that currency is.
  # - A price in pence goes through the pound's rate, a hundred to one.
  # - A portfolio in another currency than the euro reads its own rate too.
  test "a frozen position is converted from its currency into the portfolio's" do
    # The portfolio's currency, the security's, the rate stored, ten units'
    # closes on the 14th and today, and what they are worth.
    table = [
      {"dollars in a dollar portfolio, without a rate", "USD", "USD", nil, {"110", "120"},
       {"1100", "1200"}},
      {"pence in a euro portfolio", "EUR", "GBX", {"GBP", "0.8"}, {"500", "600"}, {"62.5", "75"}},
      {"euros in a franc portfolio", "CHF", "EUR", {"CHF", "0.9"}, {"100", "110"}, {"900", "990"}}
    ]

    read =
      for {name, base, currency, rate, {before, now}, _expected} <- table do
        world = base_world(name: name, currency: base, cash_currency: currency)
        security = create_security!(name: name, ticker: nil, currency: currency)

        deposit!(world, "10000", ~D[2026-01-02], currency: currency)

        buy!(world, security,
          quantity: "10",
          price: "100",
          date: ~D[2026-01-05],
          currency: currency
        )

        put_quotes!(security, [{~D[2026-02-14], before}, {@today, now}])
        with {rated, units} <- rate, do: put_rate!(rated, ~D[2026-02-14], units)

        comparison = compare!(world, snapshot!(@as_of))
        assert {name, comparison.base_currency} == {name, base}
        assert {name, comparison.gaps.unvalued_securities} == {name, []}
        {name, {digits(comparison.as_of_value), digits(comparison.current_value)}}
      end

    assert read ==
             for({name, _base, _currency, _rate, _closes, worth} <- table, do: {name, worth})
  end

  # User story (ADR-0027, ADR-0007):
  # As a local portfolio maintainer who looks the day after taking a snapshot,
  # I want the frozen holdings read at that day's price and exchange rate,
  # so that their first move is not hidden until a later one is stored.
  #
  # Acceptance criteria:
  # - A close and a rate dated the day after the snapshot's day both count on
  #   that day, and neither on the snapshot's.
  test "the day after the snapshot reads its own price and its own rate" do
    world = base_world(cash_currency: "NZD")
    security = create_security!(name: "Kiwi Ltd", ticker: nil, currency: "NZD")
    next_day = Date.add(@as_of, 1)

    buy!(world, security, quantity: "6", price: "90", date: ~D[2026-01-05], currency: "NZD")

    put_quotes!(security, [{@as_of, "100"}, {next_day, "110"}])
    put_rate!("NZD", @as_of, "2")
    put_rate!("NZD", next_day, "1.5")

    comparison = compare!(world, snapshot!(@as_of), next_day)

    # 6 x 100 / 2, then 6 x 110 / 1.5: 330 at the old rate, 400 at the old price.
    assert Enum.map(comparison.series, &{&1.date, digits(&1.snapshot_value)}) ==
             [{@as_of, "300"}, {next_day, "440"}]

    assert {digits(comparison.as_of_value), digits(comparison.current_value)} == {"300", "440"}
  end

  # User story (#1473, ADR-0051's amendment of 2026-11-21, item 1):
  # As the operator asking whether I would have done better keeping what I had,
  # I want a stored close of 0 or below read as no price on the snapshot side,
  # as the walk reads it,
  # so that a feed's placeholder never reads as a total loss of the frozen
  # holdings.
  #
  # Acceptance criteria:
  # - A 0 on the as-of date itself, a 0 between two positive closes and a
  #   negative one leave the comparison exactly as the same series without
  #   those rows: the close before each carries.
  test "a close of 0 or below is no price for the frozen holdings" do
    world = base_world()
    fund = create_security!(name: "Fund", ticker: nil)
    deposit!(world, "100", ~D[2026-01-02])
    buy!(world, fund, quantity: "2", price: "10", date: ~D[2026-01-05])
    put_quotes!(fund, [{~D[2026-01-05], "10"}, {~D[2026-02-14], "12"}, {@today, "15"}])

    snapshot = snapshot!(@as_of)
    before = compare!(world, snapshot)
    assert {digits(before.as_of_value), digits(before.current_value)} == {"24", "30"}
    assert digits(before.snapshot_return) == "0.25"

    store_close!(fund, @as_of, "0")
    store_close!(fund, ~D[2026-02-20], "0")
    store_close!(fund, ~D[2026-03-01], "-1")

    assert compare!(world, snapshot) == before
  end

  # User story (ADR-0028 §2 and §5, #590):
  # As a maintainer comparing a frozen snapshot against reality across a split,
  # I want the frozen side to scale its quantities on the split's day and to
  # price each day in that day's own basis, whether the closes are stored as
  # traded or adjusted by the provider,
  # so that the counterfactual shows the true price return instead of a
  # split-sized cliff.
  #
  # Acceptance criteria:
  # - A split before the snapshot's day, or on it, is in the frozen quantity
  #   already: it scales neither the quantity nor the price again.
  test "across a split the frozen holdings keep their value, on either basis of closes" do
    # The same two prices, 110 before a split of 10 for 1 and 12.10 after it:
    # the source, the day of an earlier split of 2 for 1 and the close stored
    # for the 14th, the day before the snapshot's.
    table = [
      {"as traded", "manual", ~D[2026-01-20], "110"},
      {"adjusted by the provider", "coingecko", ~D[2026-01-20], "11"},
      {"as traded, split on the snapshot's day", "manual", @as_of, "220"},
      {"adjusted, split on the snapshot's day", "coingecko", @as_of, "11"}
    ]

    for {name, source, first_split, before_split} <- table do
      world = base_world(name: name)
      security = create_security!(name: name, ticker: nil)
      buy!(world, security, quantity: "5", price: "200", date: ~D[2026-01-05])
      split!(security, first_split, {2, 1})
      put_quote!(security, ~D[2026-02-14], before_split, source)
      put_quote!(security, ~D[2026-03-05], "12.1", source)
      split!(security, ~D[2026-03-01], {10, 1})

      comparison = compare!(world, snapshot!(@as_of))
      assert {name, digits(comparison.snapshot_return)} == {name, "0.1"}

      # 10 at 110, then 100 at 11 and at 12.10.
      assert {name, Enum.map(comparison.series, &digits(&1.snapshot_value))} ==
               {name, List.duplicate("1100", 18) ++ List.duplicate("1210", 6)}
    end
  end

  # User story (#708, ADR-0027's amendment of 2026-08-15, §§1 to 4):
  # As a maintainer who restructured a depot,
  # I want to see what the trades cost and whether they have been earned back,
  # so that "were the changes right?" and "have they paid for themselves yet?"
  # stop being answered by one number that cannot serve both.
  #
  # Acceptance criteria:
  # - The comparison states the trades' costs and the real return before them:
  #   the same walk, the window's trade fees taken as money that left.
  # - Only trades inside the window count; a fee before the snapshot's day was
  #   sunk when it was taken.
  # - Behind the frozen side by nothing but the fee is partly recovered, not
  #   "behind even before costs".
  # - Ahead of the frozen side after its costs, the depot has them back and
  #   nothing is outstanding.
  # - Behind it even before its costs, it is not recovered, and what is
  #   outstanding is the whole gap, not the fee's part of it.
  #
  # Each world holds ten shares at 100 on 1 March and no cash; on the 15th two
  # more are bought at 100 with money paid in for exactly that; today the share
  # is at 110. So the frozen side made 10 %, and so did the real one but for
  # the fee: 1,320 / (1,200 + fee) - 1. In the last two worlds all twelve are
  # sold at 100 the day after: 1,200 of 1,210 is left, whatever the share does.
  test "a trade's costs inside the window separate the real return from the one before them" do
    # The fee of the first purchase and of the second, whether all is sold, and
    # today's close, then: costs, real return, return before costs, frozen
    # return, state and gap.
    table = [
      {"a fee inside the window", "0", "10", :kept, "110",
       {"10", "0.0909090909", "0.1", "0.1", :partly_recovered, "0.0090909091"}},
      {"no fee", "0", "0", :kept, "110", {"0", "0.1", "0.1", "0.1", :recovered, "0"}},
      {"a fee before the snapshot's day", "500", "0", :kept, "110",
       {"0", "0.1", "0.1", "0.1", :recovered, "0"}},
      {"sold before the share fell", "0", "10", :sold, "90",
       {"10", "-0.0082644628", "0", "-0.1", :recovered, "0"}},
      {"sold before the share rose", "0", "10", :sold, "110",
       {"10", "-0.0082644628", "0", "0.1", :not_recovered, "0.1082644628"}}
    ]

    read =
      for {name, first_fee, second_fee, shares, close, _expected} <- table do
        world = base_world(name: name)
        security = create_security!(name: name, ticker: nil)

        put_quotes!(security, [
          {~D[2026-01-02], "100"},
          {~D[2026-03-01], "100"},
          {~D[2026-06-30], close}
        ])

        for {units, amount, fee, date} <- [
              {"10", 1000, first_fee, ~D[2026-01-02]},
              {"2", 200, second_fee, ~D[2026-03-15]}
            ] do
          deposit!(world, Decimal.add(amount, fee), date)
          buy!(world, security, quantity: units, price: "100", fees: fee, date: date)
        end

        if shares == :sold,
          do: sell!(world, security, quantity: "12", price: "100", date: ~D[2026-03-16])

        result = compare!(world, snapshot!(~D[2026-03-01]), ~D[2026-06-30])

        # The return before costs to its last digit.
        {name,
         {digits(result.transaction_costs), digits(result.real_ttwror, 10),
          digits(result.real_ttwror_before_costs), digits(result.snapshot_return),
          result.cost_recovery.state, digits(result.cost_recovery.outstanding, 10)}}
      end

    assert read == for({name, _, _, _, _, expected} <- table, do: {name, expected})
  end

  # User story (#1510, ADR-0027's amendment of 2026-12-03 §1, ADR-0019):
  # As a maintainer who compares a view against a snapshot of it,
  # I want a trade's fee taken out of the view's return only when the fee
  # lowered that return,
  # so that "before transaction costs" shows no gain on a day nothing was
  # earned, and "ahead before costs" only where the fee is the gap.
  #
  # Acceptance criteria:
  # - A fee counts where the trade's shares are in the view, wherever its cash
  #   account is: with the cash account alone in it, the fee leaves inside the
  #   boundary outflow and lowers nothing. The whole portfolio counts every
  #   trade's.
  # - The recovery is read off the return before those costs, so a view behind
  #   its frozen holdings through idle cash is not recovered.
  # - The costs leave at the end of the day, with the money of a sale (#1706,
  #   ADR-0010's amendment of 2026-12-25): shares sold whole at 90 lost 10 %,
  #   and 10.5 % with the fee.
  # - Shares bought and sold on one day read before costs what they would without
  #   them: the fee of their sale is taken out of what it brought. Of a sale of
  #   shares held before as well, that is the part of the ones bought that day.
  #
  # Each world holds 10 A at 100 in Depot and the rest of its deposit in Cash
  # on the snapshot's day, 14 March 2026. A closes again on the 15th; on the
  # 16th, the day of the comparison, Cash pays for one trade with a fee of 5.
  # Every return is pinned to its last digit.
  test "a view bears a trade's costs where it holds the trade's shares" do
    trade = [date: ~D[2026-03-16], fees: "5"]
    buy_outside = fn price -> &buy!(&1.other, &1.b, [price: price] ++ trade) end
    top_up = &buy!(&1, &1.a, [quantity: "2", price: "100"] ++ trade)
    sell_all = &sell!(&1, &1.a, [quantity: "10", price: "90"] ++ trade)

    round_trip = fn key, bought, price ->
      fn world ->
        buy!(world, world[key], [quantity: bought, price: price] ++ trade)
        sell!(world, world[key], [quantity: bought, price: "90"] ++ trade)
      end
    end

    # 1 - 1,200 / 1,205.
    fee = "0.0041493775933609958506224066390041"
    # 1,510 / 1,500 - 1, against the frozen 1 %.
    idle = "0.006666666666666666666666666666667"

    # What the view holds, the deposit, A's close on the 15th, the trade, and:
    # net return, return before costs, costs, frozen return, state, gap.
    table = [
      {"its cash pays for shares outside it", [:depot, :cash], "1205", "100", buy_outside.("200"),
       {"0", "0", "0", "0", :recovered, "0"}},
      {"the same bookings, the whole portfolio", :whole, "1205", "100", buy_outside.("200"),
       {"-" <> fee, "0", "5", "0", :partly_recovered, fee}},
      {"its idle cash pays for shares outside it", [:depot, :cash], "1500", "101",
       buy_outside.("400"),
       {idle, idle, "0", "0.01", :not_recovered, "0.003333333333333333333333333333333"}},
      {"cash outside it pays for its shares", [:depot], "1205", "100", top_up,
       {"-" <> fee, "0", "5", "0", :partly_recovered, fee}},
      # 895 out, and 900 before the fee, of 1,000.
      {"its shares are sold, the cash outside it", [:depot], "1205", "100", sell_all,
       {"-0.105", "-0.1", "5", "0", :not_recovered, "0.105"}},
      # 1,000 that did not move: 1,005 in and 895 out, 1,000 and 900 without fees.
      {"others bought and sold on one day", [:depot], "3000", "100", round_trip.(:b, "10", "100"),
       {"-0.054862842892768079800498753117207", "-0.05", "10", "0", :not_recovered,
        "0.054862842892768079800498753117207"}},
      # Ten of the twenty sold were held: 1,000, 907.50 in and
      # 897.50 out; 900 and 900 without fees.
      {"the same shares bought and sold", [:depot], "4000", "100", round_trip.(:a, "20", "90"),
       {"-0.057667103538663171690694626474443", "-0.0526315789473684210526315789473684", "10",
        "0", :not_recovered, "0.057667103538663171690694626474443"}}
    ]

    read =
      for {name, scope, deposit, close, book!, _expected} <- table do
        w = base_world(name: name, cash_name: "Cash", depot_name: "Depot")
        other = depot!(w.portfolio, w.cash, "Other Depot")
        a = create_security!(name: "A", ticker: nil)
        b = create_security!(name: "B", ticker: nil)

        deposit!(w, deposit, ~D[2026-03-01])
        buy!(w, a, quantity: "10", price: "100", date: ~D[2026-03-01])
        put_quotes!(a, [{~D[2026-03-01], "100"}, {~D[2026-03-15], close}])

        view_id =
          case scope do
            :whole -> nil
            [:depot] -> view_over!([w.depot], []).id
            [:depot, :cash] -> view_over!([w.depot], [w.cash]).id
          end

        snapshot = snapshot!(~D[2026-03-14], view_id)
        book!.(Map.merge(w, %{a: a, b: b, other: %{w | depot: other}}))
        result = compare!(w, snapshot, ~D[2026-03-16])

        {name,
         {digits(result.real_ttwror), digits(result.real_ttwror_before_costs),
          digits(result.transaction_costs), digits(result.snapshot_return),
          result.cost_recovery.state, digits(result.cost_recovery.outstanding)}}
      end

    assert read == for({name, _, _, _, _, expected} <- table, do: {name, expected})
  end

  defp snapshot!(as_of, view_id \\ nil) do
    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{
        name: unique("Before"),
        as_of: as_of,
        view_id: view_id
      })

    snapshot
  end

  defp compare!(world, snapshot, today \\ @today) do
    {:ok, comparison} =
      SnapshotComparison.for_snapshot(snapshot, world.portfolio.id, today: today)

    comparison
  end
end
