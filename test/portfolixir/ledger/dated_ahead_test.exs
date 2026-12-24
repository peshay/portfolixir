defmodule Portfolixir.Ledger.DatedAheadTest do
  # What is dated after today counts from its date (ADR-0004, amendments of
  # 2026-12-03 and 2026-12-24): every current read of the ledger folds the
  # bookings, splits and rates up to today, so the valuation and the walk state
  # one amount and the reports explain it. Every figure is derived by hand.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      book_days!: 3,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deposit!: 3,
      deposit!: 4,
      put_quote!: 3,
      put_quote!: 4,
      put_rate!: 3,
      split!: 3
    ]

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.DatedAhead
  alias Portfolixir.Ledger.HeldSecurities
  alias Portfolixir.Ledger.PriceOnDay
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.Costs
  alias Portfolixir.Portfolios.ExternalFlows
  alias Portfolixir.Portfolios.Income
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Valuation

  defp ahead(days), do: Date.add(Clock.today(), days)

  # Today's amount by the walk and by the valuation.
  defp amounts(world) do
    {:ok, walk} = Performance.for_portfolio(world.portfolio.id)
    valuation = Valuation.for_portfolio(world.portfolio.id)
    {digits(walk.end_value), digits(valuation.total_with_cash)}
  end

  # A split booked today whose rows are then dated tomorrow, as an instance
  # upgraded under another time zone can hold them: the split writer books only
  # on a day it can check.
  defp split_dated_ahead!(security) do
    for row <- split!(security, Clock.today(), {2, 1}), do: overwrite!(row, date: ahead(1))
  end

  # User story (#1509, R-002):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation and the performance over the API and MCP),
  # I want a deposit dated after today to count from its date,
  # so that the total with cash and the walk's end value state one amount
  # for today, and the deposit shows on its day.
  #
  # Acceptance criteria:
  # - It is in neither the balance nor the total, and the account's as-of date is
  #   the day of the last deposit that counts.
  # - Read as of its own day, the balance holds it.
  # - A deposit dated ahead and nothing else: the total is 0.
  test "a deposit dated ahead counts in neither the balance nor the total until its day" do
    world = base_world()
    deposit!(world, "1000", ahead(-10))
    deposit!(world, "500", ahead(5))

    assert amounts(world) == {"1000", "1000"}

    balance = fn opts ->
      Ledger.cash_balances([portfolio_id: world.portfolio.id] ++ opts)[world.cash.id]
    end

    assert_decimal(balance.([]), "1000")
    assert_decimal(balance.(as_of: ahead(5)), "1500")

    assert Ledger.cash_activity_dates(portfolio_id: world.portfolio.id) == %{
             world.cash.id => ahead(-10)
           }

    only_ahead = base_world(name: "Only Ahead")
    deposit!(only_ahead, "500", ahead(5))
    assert amounts(only_ahead) == {"0", "0"}
  end

  # User story (#1509, R-002):
  # As the operator (and the agent),
  # I want a buy dated after today to count from its date in the
  # positions, the holdings, the held set, the FIFO lots and the total,
  # so that a position is listed, valued and its cash spent only from the
  # day it is bought, as the walk reads it.
  test "a buy dated ahead is in no holding, lot or total until its day" do
    world = base_world()
    security = create_security!(ticker: nil)

    book_days!(world, security, [
      {ahead(-10), deposit: "1000"},
      {ahead(-1), close: "120"},
      {ahead(5), buy: {"5", "100"}}
    ])

    assert amounts(world) == {"1000", "1000"}
    assert Ledger.holdings_for_portfolio(world.portfolio.id) == []
    assert Ledger.positions_for_portfolio(world.portfolio.id) == %{}
    refute Map.has_key?(Ledger.positions_by_security(), security.id)
    refute security.id in HeldSecurities.held_ids()
    assert Ledger.list_trades_for_security(security.id).open_lots == []

    assert [quantity] =
             Map.values(Ledger.positions_for_portfolio(world.portfolio.id, as_of: ahead(5)))

    assert_decimal(quantity, "5")
  end

  # User story (#1509, R-002):
  # As the operator (and the agent),
  # I want the trade-price fallback and the cost lots to take no buy dated
  # after today,
  # so that a security without a close is valued at its last trade up to
  # today, as the walk values it, and its cost is the cost of the shares
  # held today.
  test "the trade-price fallback and the cost lots stop at today" do
    world = base_world()
    security = create_security!(ticker: nil)

    book_days!(world, security, [
      {ahead(-10), deposit: "1000"},
      {ahead(-3), buy: {"5", "100"}},
      {ahead(5), buy: {"1", "150"}}
    ])

    assert [holding] = Ledger.holdings_for_portfolio(world.portfolio.id)

    assert {digits(holding.quantity), digits(holding.cost_basis), digits(holding.latest_price)} ==
             {"5", "500", "100"}

    assert {holding.price_source, holding.price_date} == {:trade, ahead(-3)}

    price = PriceOnDay.on_day([security.id], Clock.today(), :instance)[security.id]
    assert {digits(price.close), price.date, price.price_source} == {"100", ahead(-3), :trade}

    assert amounts(world) == {"1000", "1000"}
  end

  # User story (ADR-0004's amendment of 2026-12-03 with ADR-0028 §2):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation, the holdings and the performance over the API and MCP),
  # I want a split dated after today to count from its date for the price
  # as it already does for the quantity,
  # so that today's price is not halved while the quantity is still the
  # pre-split one, nor a provider's close doubled in the walk.
  #
  # Acceptance criteria:
  # - 10 units at 100 stay 10 at 100, whether the trade, a manual close or a
  #   close the provider adjusts prices them.
  # - The newest close is the stored one: the display basis takes no split
  #   dated ahead.
  test "a split dated ahead scales neither today's quantity nor today's price" do
    # Who stored a close of 100 yesterday, and the newest close read back.
    table = [
      {"no close", nil, nil},
      {"a manual close", "manual", "100"},
      {"a provider's close", "auto", "100"}
    ]

    read =
      for {name, source, _newest} <- table do
        world = base_world()
        security = create_security!(ticker: nil)

        book_days!(world, security, [
          {ahead(-10), deposit: "2000"},
          {ahead(-3), buy: {"10", "100"}}
        ])

        if source, do: put_quote!(security, ahead(-1), "100", source)
        split_dated_ahead!(security)

        [holding] = Ledger.holdings_for_portfolio(world.portfolio.id)
        up_to_today = [through: Clock.today()]
        by_id = Quotes.adjusted_latest_by_security_ids([security.id], up_to_today)

        newest =
          for row <- [Quotes.adjusted_latest(security.id), by_id[security.id]],
              do: row && digits(row.close)

        {name, amounts(world), {digits(holding.quantity), digits(holding.latest_price)}, newest}
      end

    expected =
      for {name, _source, newest} <- table,
          do: {name, {"2000", "2000"}, {"10", "100"}, [newest, newest]}

    assert read == expected
  end

  # User story (#1689; ADR-0004, amendment of 2026-12-24):
  # As the operator reading Cash flow (and the agent reading the same reports
  # over the API and MCP),
  # I want the income, the costs and the deposits to count a booking from its
  # date,
  # so that no report opens a year that has not begun, and each explains the
  # balance the account shows today.
  #
  # Acceptance criteria:
  # - Bookings of today and of next January: each report states this year alone,
  #   and the income lists this year's payment alone.
  # - Dollars booked for next January without a rate are named as left out only
  #   from that day.
  # - Read as of that day, next year stands beside this one.
  # - The computation basis of each states the rule.
  test "the income, the costs and the deposits count a booking from its date" do
    world = base_world()
    dollars = %{world | cash: cash!(world.portfolio, "Dollars", "USD")}
    today = Clock.today()
    later = Date.new!(today.year + 1, 1, 15)

    for {date, deposit, removal, interest, fee} <- [
          {today, "1000", "100", "2", "1"},
          {later, "70", "10", "5", "3"}
        ] do
      deposit!(world, deposit, date)
      book_cash!(world, "removal", removal, date)
      book_cash!(world, "interest", interest, date)
      book_cash!(world, "fee", fee, date)
    end

    for type <- ["deposit", "interest", "fee"],
        do: book_cash!(dollars, type, "9", later, currency_code: "USD")

    years = fn report, total -> for row <- report.annual, do: {row.year, digits(row[total])} end

    read = fn opts ->
      income = Income.for_portfolio(world.portfolio.id, opts)
      costs = Costs.report(opts)
      flows = ExternalFlows.report(opts)

      %{
        "income" => {years.(income, :total), length(income.transactions), income.excluded.count},
        "costs" => {years.(costs, :total), costs.excluded.count},
        "deposits less withdrawals" => {years.(flows, :net_total), flows.excluded.count}
      }
    end

    {this, next} = {today.year, later.year}

    assert read.([]) == %{
             "income" => {[{this, "2"}], 1, 0},
             "costs" => {[{this, "1"}], 0},
             "deposits less withdrawals" => {[{this, "900"}], 0}
           }

    assert read.(as_of: later) == %{
             "income" => {[{next, "5"}, {this, "2"}], 3, 1},
             "costs" => {[{next, "3"}, {this, "1"}], 1},
             "deposits less withdrawals" => {[{next, "60"}, {this, "900"}], 1}
           }

    for report <- [
          Income.for_portfolio(world.portfolio.id),
          Costs.report(),
          ExternalFlows.report()
        ],
        do: assert(report.computation_basis.window =~ "dated after today counts from its day")
  end

  # User story (ADR-0004's amendment of 2026-12-03 with ADR-0010's of the same
  # day):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation and the performance over the API and MCP),
  # I want today's figure converted at the newest rate dated on or before
  # today,
  # so that a rate stored for tomorrow, as a provider ahead of the server's time
  # zone sends it, moves neither the Wealth total nor the walk's end value
  # until its day.
  test "a rate dated tomorrow moves neither a position nor a cash balance" do
    put_rate!("USD", ahead(-10), "1")
    put_rate!("USD", ahead(1), "2")

    # 10 units at 100 dollars, paid from euros.
    dollar_share = create_security!(ticker: nil, currency: "USD")
    euros = base_world()
    deposit!(euros, "1000", ahead(-10))

    cross_trade!(euros, dollar_share,
      quantity: "10",
      price: "100",
      settled: "1000",
      gross: "1000",
      date: ahead(-5)
    )

    put_quote!(dollar_share, ahead(-1), "100")
    assert amounts(euros) == {"1000", "1000"}

    dollars = base_world(name: "Dollars", cash_currency: "USD")
    deposit!(dollars, "500", ahead(-5), currency: "USD")
    assert amounts(dollars) == {"500", "500"}
  end

  # User story (#1509, R-002; ADR-0004's amendment of 2026-12-03, point 2):
  # As the operator (and the agent),
  # I want every booking dated after today named by one read-only check,
  # so that a value-dated booking is seen to count from its date and a
  # mistyped year is visible instead of silent; nothing is refused or
  # rewritten.
  #
  # Acceptance criteria:
  # - The rows are ordered by date; a booking of today or before is none.
  # - The report states its day, the server's time zone, that the rows count
  #   from their dates, and a remedy naming the correction of a mistyped date
  #   and `TZ`.
  test "the check lists every booking dated after today, read-only" do
    world = base_world()
    security = create_security!(name: "Later Equity", ticker: nil)
    deposit!(world, "1000", ahead(-10))
    deposit!(world, "40", Clock.today())
    buy = buy!(world, security, quantity: "2", price: "75.5", date: ahead(12))
    deposit = deposit!(world, "500", ahead(5))

    before = Repo.aggregate(Transaction, :count)
    report = DatedAhead.report()
    assert Repo.aggregate(Transaction, :count) == before

    assert {report.as_of, report.time_zone} == {Clock.today(), Clock.zone()}
    assert report.note =~ "counts from its date"
    assert report.remedy =~ "PATCH /api/v1/transactions/:id"
    assert report.remedy =~ "TZ"

    assert [deposit_row, buy_row] = report.rows

    assert %{type: "deposit", days_ahead: 5, currency_code: "EUR", security_name: nil} =
             deposit_row

    assert deposit_row.security_id == nil

    assert {deposit_row.id, deposit_row.portfolio_id, deposit_row.date} ==
             {deposit.id, world.portfolio.id, ahead(5)}

    assert_decimal(deposit_row.gross_amount, "500")

    assert %{type: "buy", days_ahead: 12, security_name: "Later Equity"} = buy_row
    assert {buy_row.id, buy_row.security_id} == {buy.id, security.id}
    assert {digits(buy_row.quantity), digits(buy_row.price)} == {"2", "75.5"}
  end

  # User story (ADR-0004's amendment of 2026-12-03, point 2, with the split's
  # own refusal, #912):
  # As the operator's agent correcting a booking the check lists,
  # I want the remedy to say how a split row dated ahead is corrected,
  # so that it does not send me to an edit the split row refuses.
  test "the remedy names the split's own correction where a split row is dated ahead" do
    world = base_world()
    security = create_security!(ticker: nil)

    book_days!(world, security, [
      {ahead(-10), deposit: "1000"},
      {ahead(-3), buy: {"10", "100"}},
      {ahead(4), deposit: "50"}
    ])

    ordinary = DatedAhead.report()
    assert ordinary.remedy =~ "PATCH /api/v1/transactions/:id"
    refute ordinary.remedy =~ "split"

    split_dated_ahead!(security)

    report = DatedAhead.report()
    assert Enum.any?(report.rows, &(&1.type == "split"))
    assert report.remedy =~ "PATCH /api/v1/transactions/:id"
    assert report.remedy =~ "A split refuses that edit"
    assert report.remedy =~ "DELETE /api/v1/splits/:transaction_id"
    assert report.remedy =~ "POST /api/v1/splits"
  end
end
