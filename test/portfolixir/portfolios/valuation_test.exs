defmodule Portfolixir.Portfolios.ValuationTest do
  # What a portfolio is worth today and what each position adds to it, and the
  # same per security over all portfolios. A view across portfolios is in
  # `view_valuation_test.exs`, market data shared between reads in
  # `pricing_context_test.exs`. Every name and amount is invented.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, assert_decimal: 3, digits: 1]
  import Portfolixir.StoredRows, only: [store_close!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      day: 1,
      deliver_untraded!: 3,
      deliver_untraded!: 4,
      deposit!: 3,
      further_depot: 3,
      put_quote!: 3,
      put_quote!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      rate_day: 0,
      sell!: 3,
      split!: 3,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Valuation
  alias PortfolixirWeb.ValuationNotes

  # User story:
  # As a local portfolio maintainer with holdings in several currencies (and
  # the LLM I connect over MCP),
  # I want each position I hold priced, converted into my base currency and
  # weighed against the total, and one that cannot be valued to say why,
  # so that I see current values and actual weights without doing the maths by
  # hand, and a missing price or rate never distorts them unnoticed (#406).
  #
  # Acceptance criteria:
  # - A position is priced by its latest quote; without one by its latest
  #   trade, as Portfolio Performance seeds prices from bookings. A price a
  #   caller passes in stands for the quote.
  # - A price in another currency is converted at the stored rate.
  # - A position without a rate path keeps its native price and names the
  #   missing rate; one without any price names that, a retired one as well.
  #   Neither has a value or a weight, and both are counted.
  # - The total is the sum of the valued positions, and their weights are
  #   their shares of it.
  test "a position is priced by quote, else by trade, else says what is missing" do
    world = base_world()

    # Each currency's trades have a depot of their own.
    worlds =
      for currency <- ~w(USD JPY),
          into: %{"EUR" => world},
          do: {currency, further_depot(world, currency, currency)}

    # One euro is 1.25 dollars; no rate for the yen.
    put_rate!("USD", ~D[2026-05-16], "1.25")

    # What each holding is: its currency, the quantity with the price it was
    # bought at (none: delivered), its quote. Then its price, the price's
    # currency and source, its value and why it has none, and its weight.
    rows = [
      {"quoted", "EUR", {"10", "80"}, "100", {"100", "EUR", :quote, "1000", nil}, "0.4"},
      {"never quoted", "EUR", {"10", "50"}, nil, {"50", "EUR", :trade, "500", nil}, "0.2"},
      {"price passed in", "EUR", {"4", "10"}, "20", {"50", "EUR", :quote, "200", nil}, "0.08"},
      {"in dollars", "USD", {"10", "90"}, "100", {"100", "USD", :quote, "800", nil}, "0.32"},
      {"in yen", "JPY", {"3", "1000"}, "1200", {"1200", "JPY", :quote, nil, :missing_fx}, nil},
      {"delivered", "EUR", {"7", nil}, nil, {nil, "EUR", nil, nil, :no_price}, nil},
      {"delivered, retired", "EUR", {"7", nil}, nil, {nil, "EUR", nil, nil, :no_price}, nil}
    ]

    held =
      for {name, currency, {quantity, price}, close, _priced, _weight} <- rows, into: %{} do
        security = create_security!(name: name, ticker: nil, currency: currency)
        world = worlds[currency]

        if price,
          do: buy!(world, security, quantity: quantity, price: price, currency: currency),
          else: deliver_untraded!(world, security, quantity)

        if close, do: put_quote!(security, ~D[2026-06-01], close)
        {name, security}
      end

    retire!(held["delivered, retired"])
    prices = %{held["price passed in"].id => Decimal.new("50")}
    valuation = Valuation.for_portfolio(world.portfolio.id, prices: prices)

    # Each row's own price first, so that a wrong one is named; the total and
    # the weights, which hang on all of them, after.
    assert for(p <- valuation.positions, do: {p.security_name, p.security_currency, priced(p)}) ==
             Enum.map(rows, &{elem(&1, 0), elem(&1, 1), elem(&1, 4)})

    assert {valuation.base_currency, digits(valuation.total_value)} == {"EUR", "2500"}

    assert for(p <- valuation.positions, do: {p.security_name, digits(p.weight)}) ==
             Enum.map(rows, &{elem(&1, 0), elem(&1, 5)})

    assert {valuation.trade_priced_count, valuation.unvalued_count} == {1, 3}
  end

  # User story (#1473, ADR-0051's amendment of 2026-11-21):
  # As the operator reading my holdings' value,
  # I want a stored close of 0 or below skipped by the live valuation, as the
  # performance walk skips it,
  # so that the value I read today and the walk's for today agree, and a
  # feed's placeholder never reads as a total loss.
  #
  # Acceptance criteria:
  # - With a close of 10 and then a 0, the position is priced by the 10 of its
  #   day, and the total is the walk's last day.
  # - A position whose only close is 0 is not quoted: with no trade either it
  #   has no price, and is never worth 0.
  test "a stored close of 0 is no price" do
    world = base_world()
    today = ~D[2026-11-12]

    [fund, placeholder] =
      for name <- ["Ten, then nothing", "Nothing yet"] do
        security = create_security!(name: name, ticker: nil)
        deliver_untraded!(world, security, "1", date: ~D[2026-10-01])
        security
      end

    put_quotes!(fund, [{~D[2026-11-10], "10"}])
    for security <- [fund, placeholder], do: store_close!(security, ~D[2026-11-11], "0")

    valuation = Valuation.for_portfolio(world.portfolio.id)

    assert for(p <- valuation.positions, do: {p.security_name, priced(p), p.price_date}) == [
             {"Ten, then nothing", {"10", "EUR", :quote, "10", nil}, ~D[2026-11-10]},
             {"Nothing yet", {nil, "EUR", nil, nil, :no_price}, nil}
           ]

    assert_decimal(valuation.total_value, "10")

    last = List.last(Performance.analysis(world.portfolio.id, today: today).daily)
    assert {last.date, digits(last.value)} == {today, "10"}
  end

  # User story (ADR-0028 §2/§5 quote-basis matrix, issue #590):
  # As a local portfolio maintainer,
  # I want holdings valuation to use one consistent basis per date,
  # so that a booked split repairs -- never distorts -- the market value,
  # whoever stored the price.
  #
  # Acceptance criteria:
  # - A close I stored before the split is divided by the ratio, a provider's
  #   back-adjusted one is not. Several splits compound, and a reverse split
  #   multiplies the price up.
  # - A trade's price stands in the same way where no close is stored.
  # - The read per security gives the same value.
  test "a price from before a split prices the quantity after it" do
    world = base_world()

    rows = [
      # What was bought on 5 January, the splits since, the close of 31 January
      # and its source; then the quantity, the price and its source, the value.
      {"a close of mine, 10 for 1", {"10", "100"}, [{10, 1}], {"110", "manual"},
       {"100", "11", :quote, "1100"}},
      {"a provider's close, 10 for 1", {"10", "100"}, [{10, 1}], {"11", "coingecko"},
       {"100", "11", :quote, "1100"}},
      {"10 for 1, then 1 for 2", {"10", "100"}, [{10, 1}, {1, 2}], {"99", "manual"},
       {"50", "19.8", :quote, "990"}},
      {"1 for 3", {"9", "90"}, [{1, 3}], {"90", "manual"}, {"3", "270", :quote, "810"}},
      {"no close, 10 for 1", {"10", "100"}, [{10, 1}], nil, {"100", "10", :trade, "1000"}}
    ]

    for {name, {quantity, price}, splits, close, _expected} <- rows do
      security = create_security!(name: name, ticker: nil)
      buy!(world, security, quantity: quantity, price: price, date: ~D[2026-01-05])

      for {ratio, day} <- Enum.zip(splits, [~D[2026-02-01], ~D[2026-03-01]]),
          do: split!(security, day, ratio)

      with {close, source} <- close, do: put_quote!(security, ~D[2026-01-31], close, source)
    end

    expected = for {name, _, _, _, expected} <- rows, do: {name, expected}

    read =
      &{digits(&1.quantity), digits(&1.latest_price), &1.price_source, digits(&1.market_value)}

    positions = Valuation.for_portfolio(world.portfolio.id).positions

    assert for(p <- positions, do: {p.security_name, read.(p)}) == expected

    by_security = Valuation.holdings_by_security()

    assert for(p <- positions, do: {p.security_name, read.(by_security[p.security_id])}) ==
             expected
  end

  # User story (ADR-0028 §5 delete-the-event, issue #590):
  # As a maintainer who booked a wrong split across several portfolios,
  # I want deleting the whole fanned-out row group to restore every
  # portfolio's valuation exactly,
  # so that a mistaken booking is fully reversible (nothing was mutated).
  test "deleting a split's rows restores both portfolios' valuations" do
    security = create_security!(name: "Split by mistake", ticker: nil)

    worlds =
      for {name, quantity} <- [{"North", "10"}, {"South", "4"}] do
        world = base_world(name: name, cash_name: "#{name} Cash", depot_name: "#{name} Depot")
        buy!(world, security, quantity: quantity, price: "100", date: ~D[2026-01-05])
        world
      end

    put_quote!(security, ~D[2026-01-31], "110")

    read = fn ->
      for world <- worlds do
        valuation = Valuation.for_portfolio(world.portfolio.id)
        assert [position] = valuation.positions

        {digits(position.quantity), digits(position.latest_price), digits(valuation.total_value)}
      end
    end

    before = [{"10", "110", "1100"}, {"4", "110", "440"}]
    assert read.() == before

    # Ten times the shares at a tenth of the price: the totals stand.
    assert [_north, _south] = rows = split!(security, ~D[2026-02-01], {10, 1})
    assert read.() == [{"100", "11", "1100"}, {"40", "11", "440"}]

    for row <- rows, do: assert({:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), row))
    assert read.() == before
  end

  # User story (#779 and #610, Sprint 11 Lane X step 3 -- D-3 (c)):
  # As a local portfolio maintainer whose delisted holding still shows its
  # last close as if it were today's,
  # I want the valuation to say when each position's price is from and to
  # count the held positions whose quote is older than the staleness
  # threshold,
  # so that I learn which holdings to mark retired -- the flag the walk's
  # rule keys on -- instead of reading a stale price as a live one.
  #
  # Acceptance criteria:
  # - Every position carries price_date: the quote's date for a quoted
  #   position, the trade's date for a trade-priced one. The rows per security
  #   carry it too.
  # - stale_priced_count counts the quoted positions whose quote is more than
  #   DataQuality.stale_days() days old; a trade-priced position is not
  #   counted twice (it is in trade_priced_count).
  # - Marking a holding retired takes it out of the count, and leaves its
  #   price and date: its listing ended, so an old quote is expected.
  test "a position states its price's day, and old quotes are counted until retired" do
    world = base_world()
    limit = DataQuality.stale_days()
    deposit!(world, "10000", day(-100))

    rows = [
      {"quoted today", 0, {:quote, day(0)}},
      {"quoted at the limit", limit, {:quote, day(-limit)}},
      {"quoted before it", limit + 1, {:quote, day(-limit - 1)}},
      {"delisted", limit + 1, {:quote, day(-limit - 1)}},
      {"never quoted", nil, {:trade, day(-50)}}
    ]

    expected = for {name, _days, price} <- rows, do: {name, price}

    [_today, _limit, _before, delisted, _never] =
      for {name, days, _expected} <- rows do
        security = create_security!(name: name, ticker: nil)
        buy!(world, security, price: "10", date: day(-50))
        if days, do: put_quote!(security, day(-days), "9")
        security
      end

    read = fn ->
      valuation = Valuation.for_portfolio(world.portfolio.id)

      {for(p <- valuation.positions, do: {p.security_name, {p.price_source, p.price_date}}),
       %{stale: valuation.stale_priced_count, traded: valuation.trade_priced_count}}
    end

    assert read.() == {expected, %{stale: 2, traded: 1}}

    by_security = Valuation.holdings_by_security()

    assert for({_id, row} <- Enum.sort(by_security), do: {row.price_source, row.price_date}) ==
             Enum.map(expected, &elem(&1, 1))

    retire!(delisted)
    assert read.() == {expected, %{stale: 1, traded: 1}}
  end

  # User story (#798):
  # As the operator or the agent asking whether a total is current,
  # I want the date of the newest quote behind it,
  # so that I read how fresh the figure is without comparing every position.
  #
  # Acceptance criteria:
  # - newest_quote_date is the newest quote date over the held positions
  #   priced from a quote, for a portfolio and for a view.
  # - A position priced from its own trade does not count, however new the
  #   trade; nor does a retired one, whose stopped feed is expected (#610).
  # - It is nil when no other position is quoted.
  test "newest_quote_date is the newest quote of the held, quoted, non-retired positions" do
    world = base_world()
    deposit!(world, "10000", day(-100))

    quoted = fn name, days_ago ->
      security = create_security!(name: name, ticker: nil)
      buy!(world, security, price: "10", date: day(-50))
      put_quote!(security, day(-days_ago), "9")
      security
    end

    retire!(quoted.("Delisted", 1))
    buy!(world, create_security!(name: "Never quoted", ticker: nil), price: "10", date: day(0))

    newest = fn ->
      for valuation <- [Valuation.for_portfolio(world.portfolio.id), Valuation.for_view(nil)],
          do: valuation.newest_quote_date
    end

    assert newest.() == [nil, nil]

    quoted.("Newer", 2)
    quoted.("Older", 4)
    assert newest.() == [day(-2), day(-2)]
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to value a chosen view of my portfolio (e.g. everything except the
  # long-term Krypto reserve), while the default view stays my whole, single-count
  # wealth, so that I can analyse a slice without distorting my net worth (#444).
  #
  # Acceptance criteria:
  # - With no view, the result is byte-for-byte identical to the unscoped path
  #   (an include-everything view equals no view).
  # - A view restricts positions to those matching it; the total and weights are
  #   computed over the scoped, single-count universe.
  # - A view excluding a bucket also drops cash assigned to that bucket.
  test "a view leaves out its excluded positions and cash" do
    world = base_world()
    owner = Actor.owner_ui()

    [core, krypto] =
      for name <- ["Core Co.", "Krypto Co."] do
        security = create_security!(name: name, ticker: nil)
        buy!(world, security, quantity: "10", price: "10")
        security
      end

    deposit!(world, "300", ~D[2026-01-01])

    bucket = bucket!("Krypto")
    :ok = Buckets.set_position_override(owner, world.depot, krypto, [bucket.id])
    :ok = Buckets.set_cash_account_buckets(owner, world.cash, [bucket.id])

    without = view!("Without Krypto", :all)
    :ok = Buckets.set_view_buckets(owner, without, [], [bucket.id])

    unscoped = Valuation.for_portfolio(world.portfolio.id)

    # 300 deposited minus the two buys of 100.
    assert {digits(unscoped.total_value), digits(unscoped.total_cash)} == {"200", "100"}

    everything = view!("Everything", :all)
    assert Valuation.for_portfolio(world.portfolio.id, view: everything.id) == unscoped

    scoped = Valuation.for_portfolio(world.portfolio.id, view: without.id)
    assert [%{security_id: id, weight: weight}] = scoped.positions
    assert {id, digits(weight)} == {core.id, "1"}
    assert {digits(scoped.total_value), digits(scoped.total_cash)} == {"100", "0"}
  end

  # User story:
  # As a local portfolio maintainer (and the LLM I connect over MCP) with
  # overdraft, Lombard and reserve accounts,
  # I want the valuation to report how much of my portfolio is cash I can
  # spend,
  # so that the quote never reports fake liquidity from a credit line or a
  # reserve, while liabilities still reduce my net worth (ADR-0009).
  #
  # Acceptance criteria:
  # - The cash quote is deployable cash over the positions plus deployable
  #   cash: 1 where cash is all there is, 0 where there is nothing to value.
  # - Deployable is a free_cash account that is not overdrawn. A credit line
  #   never is, drawn or not, and a reserve is not.
  # - The total cash spans every account, so what I owe reduces it.
  test "the cash quote counts free cash that is there, the total every account" do
    world = base_world(cash_name: "Free")
    security = create_security!(name: "Core Equity", ticker: nil)

    # The positions, all cash, the cash that counts, both together, the quote.
    figures = ~w(total_value total_cash counting_cash total_with_cash cash_quote)a

    read = fn ->
      valuation = Valuation.for_portfolio(world.portfolio.id)
      Enum.map(figures, &digits(valuation[&1]))
    end

    assert read.() == ["0", "0", "0", "0", "0"]

    # 1000 paid in, then 800 of it spent on shares.
    deposit!(world, "1000", ~D[2026-01-01])
    assert read.() == ["0", "1000", "1000", "1000", "1"]
    buy!(world, security, quantity: "10", price: "80")
    assert read.() == ["800", "200", "200", "1000", "0.2"]

    rows = [
      {"Free, overdrawn", "free_cash", "-50", false},
      {"Credit line, drawn", "credit_line", "-300", false},
      {"Credit line, in credit", "credit_line", "100", false},
      {"Reserve", "reserve", "500", false}
    ]

    for {name, role, balance, _deployable} <- rows,
        do: cash_account!(world, name, "EUR", role, balance)

    # 200 - 50 - 300 + 100 + 500 = 450 in all; the quote stands.
    assert read.() == ["800", "450", "200", "1250", "0.2"]

    assert for(
             c <- Valuation.for_portfolio(world.portfolio.id).cash_balances,
             do: {c.name, c.liquidity_role, digits(c.balance), c.deployable}
           ) == [{"Free", "free_cash", "200", true} | rows]
  end

  # User story (#1081, D-3 -- the agent's half):
  # As the agent reading a valuation,
  # I want it to count the cash accounts its totals leave out,
  # so that a roll-up read says what total_cash does not hold.
  #
  # Acceptance criteria:
  # - Both forms, the portfolio valuation and the view valuation, count the
  #   accounts in scope with no rate path to the base currency and a
  #   non-zero balance, an overdrawn one, a reserve and a credit line
  #   included, in unvalued_cash_count.
  # - An empty such account is listed with valued: false and not counted; one
  #   whose currency has a rate is converted into the total and is no such
  #   account.
  # - The count and the screens' list of those accounts
  #   (ValuationNotes.unvalued_cash/1) agree.
  test "counts the cash accounts with no rate path and a non-zero balance" do
    world = base_world()
    deposit!(world, "300", ~D[2026-01-01])

    for {name, role, balance} <- [
          {"Empty", "free_cash", nil},
          {"In credit", "free_cash", "1850"},
          {"Line drawn", "credit_line", "-250"},
          {"Overdrawn", "free_cash", "-40"},
          {"Reserve", "reserve", "500"}
        ],
        do: cash_account!(world, name, "USD", role, balance)

    # One euro is 1.1 francs: 100 euros.
    put_rate!("CHF", rate_day(), "1.1")
    cash_account!(world, "Converted", "CHF", "free_cash", "110")

    for {form, valuation} <- [
          {"the portfolio", Valuation.for_portfolio(world.portfolio.id)},
          {"a view", Valuation.for_view(view!("Everything", :all).id)},
          {"everything", Valuation.for_view(nil)}
        ] do
      assert {form, valuation.unvalued_cash_count} == {form, 4}
      assert_decimal(valuation.total_cash, "400", form)

      assert Enum.map(ValuationNotes.unvalued_cash(valuation), & &1.name) ==
               ["In credit", "Line drawn", "Overdrawn", "Reserve"]

      assert for(c <- valuation.cash_balances, not c.valued, do: c.name) ==
               ["Empty", "In credit", "Line drawn", "Overdrawn", "Reserve"]
    end
  end

  # User story (issues #334 and #406):
  # As a maintainer reviewing a classification tree (and the LLM I connect
  # over MCP),
  # I want one read of every security I hold with its quantity and its value
  # in euros, as a map and as a report that describes itself,
  # so that the tree shows a value per security without a query per node, and
  # tree, API and security page explain a missing value as the totals do.
  #
  # Acceptance criteria:
  # - A held security has its quantity, its price with currency and source,
  #   and its value in euros; without one, the reason. A sold one is absent.
  # - The report states the currency, the day it was read and a note, and
  #   lists the same rows in the order of their security.
  # - A security that lacked only the rate is valued once there is one.
  test "the read per security values what is held and says why it cannot" do
    world = base_world()
    deposit!(world, "10000", ~D[2026-01-01])

    [quoted, delivered, sold] =
      for name <- ["Quoted", "Delivered", "Sold"], do: create_security!(name: name, ticker: nil)

    dollar = create_security!(name: "In dollars", ticker: nil, currency: "USD")

    buy!(world, quoted, quantity: "10", price: "80")
    put_quote!(quoted, ~D[2026-06-01], "100")
    deliver_untraded!(world, dollar, "3")
    put_quote!(dollar, ~D[2026-06-01], "120")
    deliver_untraded!(world, delivered, "7")
    buy!(world, sold, quantity: "4", price: "50")
    sell!(world, sold, quantity: "4", price: "60", date: ~D[2026-01-03])

    holdings = Valuation.holdings_by_security()

    assert for({id, row} <- holdings, into: %{}, do: {id, {digits(row.quantity), priced(row)}}) ==
             %{
               quoted.id => {"10", {"100", "EUR", :quote, "1000", nil}},
               dollar.id => {"3", {"120", "USD", :quote, nil, :missing_fx}},
               delivered.id => {"7", {nil, "EUR", nil, nil, :no_price}}
             }

    report = Valuation.holdings_by_security_report()
    assert {report.currency, report.as_of} == {"EUR", Clock.today()}
    assert report.note =~ "converted to the EUR hub"

    assert report.holdings ==
             for(id <- Enum.sort(Map.keys(holdings)), do: Map.put(holdings[id], :security_id, id))

    given = Valuation.holdings_by_security(prices: %{quoted.id => Decimal.new("25")})
    assert priced(given[quoted.id]) == {"25", "EUR", :quote, "250", nil}

    # One euro is 1.20 dollars: 360 / 1.2.
    put_rate!("USD", ~D[2026-05-17], "1.20")

    assert priced(Valuation.holdings_by_security()[dollar.id]) ==
             {"120", "USD", :quote, "300", nil}
  end

  # User story (#406, review fix):
  # As a local portfolio maintainer with a non-EUR-base portfolio,
  # I want the security detail's "counted in totals?" status resolved against
  # the base currencies of the portfolios that actually hold the security,
  # so that the detail line never claims a position is missing from totals
  # that do count it (or vice versa).
  #
  # Acceptance criteria:
  # - A dollar price needs no rate for a dollar portfolio. Against the euro,
  #   which is asked where no base is named, it does.
  # - Of several bases only the ones without a rate are named, and one is
  #   enough for the status to be unvalued.
  # - A security without a price lacks that, not a rate.
  test "a security's status names the base currencies its price does not reach" do
    dollar = create_security!(name: "US Co.", ticker: nil, currency: "USD")
    unpriced = create_security!(name: "Dark Co.", ticker: nil, currency: "USD")
    put_quote!(dollar, ~D[2026-06-01], "120")

    rows = [
      {dollar, ["USD"], {true, nil, []}},
      {dollar, ["EUR"], {false, :missing_fx, ["EUR"]}},
      {dollar, ["EUR", "USD"], {false, :missing_fx, ["EUR"]}},
      {dollar, [], {false, :missing_fx, ["EUR"]}},
      {unpriced, ["EUR", "USD"], {false, :no_price, []}}
    ]

    read = &{&1.valued, &1.unvalued_reason, &1.missing_rate_currencies}

    for {security, bases, expected} <- rows do
      status = Valuation.security_status(security.id, bases)
      assert {security.name, bases, read.(status)} == {security.name, bases, expected}
    end

    status = Valuation.security_status(dollar.id)
    assert read.(status) == {false, :missing_fx, ["EUR"]}
    assert {digits(status.latest_price), status.price_currency} == {"120", "USD"}
    assert {status.price_source, status.price_date} == {:quote, ~D[2026-06-01]}
  end

  # A position or a row per security: its price and currency, where the price
  # is from, its value in the base currency, why it has none.
  defp priced(row) do
    assert row.valued == is_nil(row.unvalued_reason)

    {digits(row.latest_price), row.price_currency, row.price_source, digits(row.market_value),
     row.unvalued_reason}
  end

  defp retire!(security),
    do: {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, %{is_retired: true})

  defp cash_account!(world, name, currency, role, balance) do
    {:ok, account} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: name,
        currency_code: currency,
        liquidity_role: role
      })

    if balance do
      stated = %{date: ~D[2026-01-05], amount: balance}
      {:ok, _} = Ledger.set_cash_balance(Actor.owner_ui(), account, stated)
    end
  end
end
