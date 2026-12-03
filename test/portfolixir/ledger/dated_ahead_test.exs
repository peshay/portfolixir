defmodule Portfolixir.Ledger.DatedAheadTest do
  # Risk-tier (ADR-0036, money): the architecture review of 2026-11-24,
  # R-002 (D1-01) with R-093 (D4-06), #1509, built against ADR-0004's
  # amendment of 2026-12-03 ("a booking counts from its date"). Every
  # current read of the ledger folds the bookings dated up to the day it
  # reads as of, by default today, through one cut in the Ledger; the
  # performance walk already reads that way, so the Wealth total and the
  # walk's end value agree by construction. Every figure is synthetic and
  # exact.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.DatedAhead
  alias Portfolixir.Ledger.HeldSecurities
  alias Portfolixir.Ledger.PriceOnDay
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Valuation
  alias Portfolixir.Tax

  defp ahead(days), do: Date.add(Clock.today(), days)

  defp end_value(world) do
    {:ok, result} = Performance.for_portfolio(world.portfolio.id)
    result.end_value
  end

  defp total_with_cash(world),
    do: Valuation.for_portfolio(world.portfolio.id).total_with_cash

  # User story (#1509, R-002):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation and the performance over the API and MCP),
  # I want a deposit dated after today to count from its date,
  # so that the total with cash and the walk's end value state one amount
  # for today, and the deposit shows on its day.
  #
  # Acceptance criteria:
  # - A deposit of 1,000.00 ten days ago and one of 500.00 dated five days
  #   ahead: the valuation's total_with_cash is 1,000.00, equal to the
  #   walk's end_value, and the cash balance is 1,000.00.
  # - The account's as-of date is the day of the counted deposit, not the
  #   one ahead.
  # - Read as of the deposit's own day, the balance is 1,500.00: a read
  #   that needs another day passes it.
  # - A deposit dated ahead and nothing else: the total is 0, as the walk's
  #   end value is.
  test "a deposit dated ahead counts in neither the balance nor the total until its day" do
    world = base_world(name: "Ahead Cash", cash_name: "AC Cash", depot_name: "AC Depot")
    deposit!(world, "1000.00", ahead(-10))
    deposit!(world, "500.00", ahead(5))

    assert Decimal.equal?(end_value(world), Decimal.new("1000.00"))
    assert Decimal.equal?(total_with_cash(world), Decimal.new("1000.00"))
    assert Decimal.equal?(total_with_cash(world), end_value(world))

    balances = Ledger.cash_balances(portfolio_id: world.portfolio.id)
    assert Decimal.equal?(Map.fetch!(balances, world.cash.id), Decimal.new("1000.00"))

    assert Ledger.cash_activity_dates(portfolio_id: world.portfolio.id) == %{
             world.cash.id => ahead(-10)
           }

    on_its_day = Ledger.cash_balances(portfolio_id: world.portfolio.id, as_of: ahead(5))
    assert Decimal.equal?(Map.fetch!(on_its_day, world.cash.id), Decimal.new("1500.00"))

    only_ahead = base_world(name: "Only Ahead", cash_name: "OA Cash", depot_name: "OA Depot")
    deposit!(only_ahead, "500.00", ahead(5))

    assert Decimal.equal?(end_value(only_ahead), Decimal.new("0"))
    assert Decimal.equal?(total_with_cash(only_ahead), Decimal.new("0"))
  end

  # User story (#1509, R-002):
  # As the operator (and the agent),
  # I want a buy dated after today to count from its date in the
  # positions, the holdings, the held set, the FIFO lots and the total,
  # so that a position is listed, valued and its cash spent only from the
  # day it is bought, as the walk reads it.
  #
  # Acceptance criteria:
  # - A deposit of 1,000.00 ten days ago, a close of 120 yesterday, and a
  #   buy of 5 at 100 dated five days ahead: total_with_cash is 1,000.00,
  #   equal to the walk's end_value; the holdings and the positions list
  #   nothing, the security is not held (the held set's SQL and its list),
  #   and its FIFO read has no open lot.
  # - Read as of the buy's day, the positions hold the 5.
  test "a buy dated ahead is in no holding, lot or total until its day" do
    world = base_world(name: "Ahead Buy", cash_name: "AB Cash", depot_name: "AB Depot")
    security = create_security!(name: "Ahead Equity", ticker: "AHD")
    deposit!(world, "1000.00", ahead(-10))
    put_quote!(security, ahead(-1), "120")
    buy!(world, security, quantity: "5", price: "100", date: ahead(5))

    assert Decimal.equal?(end_value(world), Decimal.new("1000.00"))
    assert Decimal.equal?(total_with_cash(world), Decimal.new("1000.00"))
    assert Decimal.equal?(total_with_cash(world), end_value(world))

    assert Ledger.holdings_for_portfolio(world.portfolio.id) == []
    assert Ledger.positions_for_portfolio(world.portfolio.id) == %{}
    refute Map.has_key?(Ledger.positions_by_security(), security.id)
    refute security.id in HeldSecurities.held_ids()
    assert Ledger.list_trades_for_security(security.id).open_lots == []

    on_its_day = Ledger.positions_for_portfolio(world.portfolio.id, as_of: ahead(5))
    assert [quantity] = Map.values(on_its_day)
    assert Decimal.equal?(quantity, Decimal.new("5"))
  end

  # User story (#1509, R-002):
  # As the operator (and the agent),
  # I want the trade-price fallback and the cost lots to take no buy dated
  # after today,
  # so that a security without a close is valued at its last trade up to
  # today, as the walk values it, and its cost is the cost of the shares
  # held today.
  #
  # Acceptance criteria:
  # - A deposit of 1,000.00, a buy of 5 at 100 three days ago, no close,
  #   and a buy of 1 at 150 dated five days ahead: the holding is 5 at a
  #   cost of 500.00 priced at 100 from the trade three days ago, the
  #   total_with_cash is 1,000.00 and equal to the walk's end_value.
  test "the trade-price fallback and the cost lots stop at today" do
    world = base_world(name: "Ahead Price", cash_name: "AP Cash", depot_name: "AP Depot")
    security = create_security!(name: "Unquoted Equity", ticker: "UNQ")
    deposit!(world, "1000.00", ahead(-10))
    buy!(world, security, quantity: "5", price: "100", date: ahead(-3))
    buy!(world, security, quantity: "1", price: "150", date: ahead(5))

    assert [holding] = Ledger.holdings_for_portfolio(world.portfolio.id)
    assert Decimal.equal?(holding.quantity, Decimal.new("5"))
    assert Decimal.equal?(holding.cost_basis, Decimal.new("500"))
    assert Decimal.equal?(holding.latest_price, Decimal.new("100"))
    assert holding.price_source == :trade
    assert holding.price_date == ahead(-3)

    assert %{close: price, date: date, price_source: :trade} =
             Map.fetch!(PriceOnDay.on_day([security.id], Clock.today(), :instance), security.id)

    assert Decimal.equal?(price, Decimal.new("100"))
    assert date == ahead(-3)

    assert Decimal.equal?(end_value(world), Decimal.new("1000.00"))
    assert Decimal.equal?(total_with_cash(world), Decimal.new("1000.00"))
  end

  # User story (#1509, R-093):
  # As the operator reading the tax page (and the agent reading the tax
  # snapshot),
  # I want the staleness assessment's activity count to stop at today, as
  # its basis says,
  # so that a dividend dated ahead does not flag a statement before it is
  # paid.
  #
  # Acceptance criteria:
  # - A statement as of ten days ago and a dividend dated thirty days
  #   ahead: the count is 0 and there is no activity warning.
  # - Assessed as of the dividend's day, the count is 1.
  test "the tax staleness count takes no booking dated after the day it assesses" do
    world = base_world(name: "Ahead Tax", cash_name: "AT Cash", depot_name: "AT Depot")
    security = create_security!(name: "Paying Equity", ticker: "PAY")

    {:ok, _dividend} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: "dividend",
        date: ahead(30),
        gross_amount: "12.50",
        currency_code: "EUR"
      })

    staleness = Tax.staleness(ahead(-10))
    assert staleness.activity_since_count == 0
    assert staleness.activity_warning == false

    assert Tax.staleness(ahead(-10), ahead(30)).activity_since_count == 1
  end

  # User story (#1509, R-002; ADR-0004's amendment of 2026-12-03, point 2):
  # As the operator (and the agent),
  # I want every booking dated after today named by one read-only check,
  # so that a value-dated booking is seen to count from its date and a
  # mistyped year is visible instead of silent; nothing is refused or
  # rewritten.
  #
  # Acceptance criteria:
  # - `DatedAhead.report/0` lists a deposit dated five days ahead and a buy
  #   dated twelve days ahead, ordered by date, each with its id,
  #   portfolio, kind, date, days ahead, currency, amount, quantity, price
  #   and security; a booking dated today and one dated before are not
  #   listed.
  # - The report states its day (`as_of`, today), the server's time zone,
  #   a note saying the rows count from their dates and a remedy naming the
  #   correction of a mistyped date and `TZ`.
  # - The read writes nothing.
  test "the check lists every booking dated after today, read-only" do
    world = base_world(name: "Ahead Check", cash_name: "AK Cash", depot_name: "AK Depot")
    security = create_security!(name: "Later Equity", ticker: "LTR")
    deposit!(world, "1000.00", ahead(-10))
    deposit!(world, "40.00", Clock.today())
    deposit_ahead = deposit!(world, "500.00", ahead(5))
    buy_ahead = buy!(world, security, quantity: "2", price: "75.5", date: ahead(12))

    before = Repo.aggregate(Transaction, :count)
    report = DatedAhead.report()
    assert Repo.aggregate(Transaction, :count) == before

    assert report.as_of == Clock.today()
    assert report.time_zone == Clock.zone()
    assert report.note =~ "counts from its date"
    assert report.remedy =~ "PATCH /api/v1/transactions/:id"
    assert report.remedy =~ "TZ"

    assert [deposit_row, buy_row] = report.rows

    assert %{
             id: deposit_id,
             portfolio_id: portfolio_id,
             type: "deposit",
             days_ahead: 5,
             currency_code: "EUR",
             security_id: nil,
             security_name: nil
           } = deposit_row

    assert deposit_id == deposit_ahead.id
    assert portfolio_id == world.portfolio.id
    assert deposit_row.date == ahead(5)
    assert Decimal.equal?(deposit_row.gross_amount, Decimal.new("500.00"))

    assert %{id: buy_id, type: "buy", days_ahead: 12, security_name: "Later Equity"} = buy_row
    assert buy_id == buy_ahead.id
    assert buy_row.security_id == security.id
    assert Decimal.equal?(buy_row.quantity, Decimal.new("2"))
    assert Decimal.equal?(buy_row.price, Decimal.new("75.5"))
  end
end
