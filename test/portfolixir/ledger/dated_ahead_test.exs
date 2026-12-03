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
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.DatedAhead
  alias Portfolixir.Ledger.HeldSecurities
  alias Portfolixir.Ledger.PriceOnDay
  alias Portfolixir.Ledger.Splits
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

  # A split booked today whose rows are then dated tomorrow, as an
  # upgraded instance under another time zone can hold them (the split
  # writer books only on a day it can check).
  defp split_dated_ahead!(security) do
    {:ok, rows} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: Clock.today(),
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    ids = Enum.map(rows, & &1.id)

    {:ok, {count, _}} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Transaction
        |> where([t], t.id in ^ids)
        |> Repo.update_all(set: [date: ahead(1)])
      end)

    assert count == length(ids)
  end

  # User story (Sprint 33 closing act, lane D, finding 2; ADR-0004's
  # amendment of 2026-12-03 with ADR-0028 §2):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation, the holdings and the performance over the API and MCP),
  # I want a split dated after today to count from its date for the price
  # as it already does for the quantity,
  # so that today's price is not halved while the quantity is still the
  # pre-split one.
  #
  # Acceptance criteria:
  # - A deposit of 2,000.00, a buy of 10 at 100 and a 2:1 split dated
  #   tomorrow: the walk's end_value and the valuation's total_with_cash
  #   are both 2,000.00; the holding is 10 at a latest_price of 100.
  # - With a close of 100 stored yesterday, the newest adjusted close is
  #   100 (the display basis takes no split dated ahead), and the total
  #   stays 2,000.00.
  test "a split dated ahead neither scales today's position nor today's price" do
    world = base_world(name: "SA World", cash_name: "SA Cash", depot_name: "SA Depot")
    security = create_security!(name: "SA Co", ticker: "SAC")
    deposit!(world, "2000.00", ahead(-10))
    buy!(world, security, quantity: "10", price: "100", date: ahead(-3))
    split_dated_ahead!(security)

    assert Decimal.equal?(end_value(world), Decimal.new("2000.00"))
    assert Decimal.equal?(total_with_cash(world), Decimal.new("2000.00"))

    assert [holding] = Ledger.holdings_for_portfolio(world.portfolio.id)
    assert Decimal.equal?(holding.quantity, Decimal.new("10"))
    assert Decimal.equal?(holding.latest_price, Decimal.new("100"))

    put_quote!(security, ahead(-1), "100")

    assert %{close: close} = Quotes.adjusted_latest(security.id)
    assert Decimal.equal?(close, Decimal.new("100"))

    assert %{close: through_today} =
             Map.fetch!(
               Quotes.adjusted_latest_by_security_ids([security.id], through: Clock.today()),
               security.id
             )

    assert Decimal.equal?(through_today, Decimal.new("100"))
    assert Decimal.equal?(end_value(world), Decimal.new("2000.00"))
    assert Decimal.equal?(total_with_cash(world), Decimal.new("2000.00"))
  end

  # User story (Sprint 33 closing act, lane D, finding 2, the walk's side):
  # As the agent reading the performance walk and the figures built on it,
  # I want a provider-adjusted close read in its as-traded basis without a
  # split dated after today,
  # so that the walk does not value the pre-split quantity at twice the
  # close.
  #
  # Acceptance criteria:
  # - A deposit of 2,000.00, a buy of 10 at 100, a provider close of 100
  #   yesterday and a 2:1 split dated tomorrow: the walk's end_value and
  #   the valuation's total_with_cash are both 2,000.00.
  test "a split dated ahead does not double a provider-adjusted close in the walk" do
    world = base_world(name: "SP World", cash_name: "SP Cash", depot_name: "SP Depot")
    security = create_security!(name: "SP Co", ticker: "SPC")
    deposit!(world, "2000.00", ahead(-10))
    buy!(world, security, quantity: "10", price: "100", date: ahead(-3))

    {:ok, _} =
      Quotes.upsert_many(security.id, [%{date: ahead(-1), close: "100", source: "auto"}])

    split_dated_ahead!(security)

    assert Decimal.equal?(end_value(world), Decimal.new("2000.00"))
    assert Decimal.equal?(total_with_cash(world), Decimal.new("2000.00"))
  end

  # User story (Sprint 33 closing act, lane D, finding 4; ADR-0004's
  # amendment of 2026-12-03, point 2, with the split's own refusal, U1
  # #912):
  # As the operator's agent correcting a booking the check lists,
  # I want the remedy to say how a split row dated ahead is corrected,
  # so that it does not send me to an edit the split row refuses.
  #
  # Acceptance criteria:
  # - With only an ordinary booking dated ahead the remedy is the one it
  #   was: correct the date with PATCH /api/v1/transactions/:id, and no
  #   word of a split.
  # - With a split row dated ahead the remedy also says that a split
  #   refuses that edit and is deleted whole (DELETE
  #   /api/v1/splits/:transaction_id) and booked again (POST
  #   /api/v1/splits).
  test "the remedy names the split's own correction where a split row is dated ahead" do
    world = base_world(name: "Ahead Remedy", cash_name: "AY Cash", depot_name: "AY Depot")
    security = create_security!(name: "Remedy Equity", ticker: "RMY")
    deposit!(world, "1000.00", ahead(-10))
    buy!(world, security, quantity: "10", price: "100", date: ahead(-3))
    deposit!(world, "50.00", ahead(4))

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
