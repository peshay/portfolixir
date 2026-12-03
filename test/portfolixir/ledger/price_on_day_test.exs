defmodule Portfolixir.Ledger.PriceOnDayTest do
  # Risk-tier (ADR-0036, money): the architecture review of 2026-11-24,
  # R-001 (D2-01) with R-138 (O8-06), #1508, built against ADR-0010's
  # amendment of 2026-12-03 ("one price on a day"). One function answers
  # "the price of security S on day D": the newest observation dated on or
  # before D wins, a close over a booking's price on one day, and a priced
  # delivery prices a security nothing priced before it (the amendment of
  # 2026-09-15). The valuation reads it for today, the walk for each walked
  # day, so the Wealth total and the walk's end value state one amount for
  # the same bookings. Every figure is synthetic and exact.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.PriceOnDay
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Valuation

  defp ahead(days), do: Date.add(Clock.today(), days)

  defp end_value(world) do
    {:ok, result} = Performance.for_portfolio(world.portfolio.id)
    result.end_value
  end

  defp valuation(world), do: Valuation.for_portfolio(world.portfolio.id)

  defp delivery!(world, security, quantity, price, date) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: security.id,
        type: "inbound_delivery",
        date: date,
        quantity: quantity,
        price: price,
        currency_code: "EUR"
      })

    tx
  end

  defp assert_one_amount(world, expected) do
    expected = Decimal.new(expected)
    total = valuation(world).total_with_cash
    view_total = Valuation.for_view(nil).total_with_cash

    assert Decimal.equal?(end_value(world), expected),
           "walk end_value #{end_value(world)}, expected #{expected}"

    assert Decimal.equal?(total, expected),
           "valuation total_with_cash #{total}, expected #{expected}"

    assert Decimal.equal?(view_total, expected),
           "view-less valuation total_with_cash #{view_total}, expected #{expected}"
  end

  # User story (#1508, R-001, shape (a)):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation and the performance over the API and MCP),
  # I want a position traded after its last stored close valued at the
  # trade's price until the next close,
  # so that the Wealth total and the walk's end value state one amount for
  # today.
  #
  # Acceptance criteria:
  # - A deposit of 10,000.00, a close of 100 and a buy of 20 at 100 ten days
  #   ago, and a buy of 10 at 120 three days ago, no later close: the
  #   valuation's total_with_cash, the view-less total and the walk's
  #   end_value are all 10,400.00 (30 x 120 + 6,800.00 cash).
  # - The position, its holdings row and its security status carry the
  #   price 120 from the trade (price_source trade, price_date three days
  #   ago).
  # - A close of 110 yesterday wins again: all three are 10,100.00.
  test "a position bought after its last close is valued at the trade's price until the next close" do
    world = base_world(name: "After Close", cash_name: "AC Cash", depot_name: "AC Depot")
    security = create_security!(name: "Traded Later Equity", ticker: "TLE")
    deposit!(world, "10000.00", ahead(-20))
    put_quote!(security, ahead(-10), "100")
    buy!(world, security, quantity: "20", price: "100", date: ahead(-10))
    buy!(world, security, quantity: "10", price: "120", date: ahead(-3))

    assert_one_amount(world, "10400.00")

    assert [position] = valuation(world).positions
    assert Decimal.equal?(position.latest_price, Decimal.new("120"))
    assert position.price_source == :trade
    assert position.price_date == ahead(-3)

    assert [holding] = Ledger.holdings_for_portfolio(world.portfolio.id)
    assert Decimal.equal?(holding.latest_price, Decimal.new("120"))
    assert holding.price_source == :trade

    status = Valuation.security_status(security.id)
    assert Decimal.equal?(status.latest_price, Decimal.new("120"))
    assert status.price_date == ahead(-3)

    put_quote!(security, ahead(-1), "110")
    assert_one_amount(world, "10100.00")
    assert [%{price_source: :quote}] = valuation(world).positions
  end

  # User story (#1508, R-001, shape (b)):
  # As the operator (and the agent),
  # I want a position that came in by a priced delivery and has no close
  # valued at the delivery's booked price,
  # so that it is in the Wealth total, as the walk counts it.
  #
  # Acceptance criteria:
  # - A deposit of 1,000.00 ten days ago and an inbound delivery of 5 at 80
  #   five days ago, no close and no trade: the position is valued (80,
  #   price_source trade, price_date five days ago), and the valuation's
  #   total_with_cash, the view-less total and the walk's end_value are all
  #   1,400.00.
  test "a priced delivery with no close is valued at its booked price" do
    world = base_world(name: "Delivered", cash_name: "DL Cash", depot_name: "DL Depot")
    security = create_security!(name: "Delivered Equity", ticker: "DLV")
    deposit!(world, "1000.00", ahead(-10))
    delivery!(world, security, "5", "80", ahead(-5))

    assert_one_amount(world, "1400.00")

    assert [position] = valuation(world).positions
    assert position.valued
    assert Decimal.equal?(position.latest_price, Decimal.new("80"))
    assert position.price_source == :trade
    assert position.price_date == ahead(-5)
  end

  # User story (#1508; ADR-0010's amendment of 2026-09-15, kept by the
  # amendment of 2026-12-03):
  # As the operator (and the agent),
  # I want a priced delivery to price only a security nothing priced
  # before, or a retired one whose close has no successor,
  # so that the valuation and the walk agree on it as they agree on a
  # trade.
  #
  # Acceptance criteria:
  # - A close of 100 and a buy of 5 at 100 ten days ago, a delivery of 5 at
  #   80 three days ago: the close keeps pricing the 10, 1,500.00 in both.
  # - The same bookings for a retired security: the delivery's 80 prices
  #   the 10, 1,300.00 in both.
  test "a priced delivery after a close moves the price of a retired security only" do
    world = base_world(name: "Delivered Late", cash_name: "DT Cash", depot_name: "DT Depot")
    security = create_security!(name: "Quoted Equity", ticker: "QTE")
    deposit!(world, "1000.00", ahead(-20))
    put_quote!(security, ahead(-10), "100")
    buy!(world, security, quantity: "5", price: "100", date: ahead(-10))
    delivery!(world, security, "5", "80", ahead(-3))

    assert_one_amount(world, "1500.00")

    retired_world = base_world(name: "Retired", cash_name: "RT Cash", depot_name: "RT Depot")
    retired = create_security!(name: "Delisted Equity", ticker: "DLE")
    deposit!(retired_world, "1000.00", ahead(-20))
    put_quote!(retired, ahead(-10), "100")
    buy!(retired_world, retired, quantity: "5", price: "100", date: ahead(-10))
    {:ok, _} = Catalog.update_security(Actor.owner_ui(), retired, %{is_retired: true})
    delivery!(retired_world, retired, "5", "80", ahead(-3))

    assert Decimal.equal?(end_value(retired_world), Decimal.new("1300.00"))
    assert Decimal.equal?(valuation(retired_world).total_with_cash, Decimal.new("1300.00"))
  end

  # User story (#1508; ADR-0010's amendment of 2026-12-03, point 1: each
  # observation dated on or before D):
  # As the operator (and the agent),
  # I want a close dated tomorrow, which the market-data bounds still
  # store, to be no price today,
  # so that the valuation reads the same closes the walk reads.
  #
  # Acceptance criteria:
  # - A close of 100 and a buy of 5 at 100 ten days ago, and a close of 130
  #   dated tomorrow: 1,000.00 in both, priced at 100.
  test "a close dated after today is no price today" do
    world = base_world(name: "Close Ahead", cash_name: "CA Cash", depot_name: "CA Depot")
    security = create_security!(name: "Early Close Equity", ticker: "ECE")
    deposit!(world, "1000.00", ahead(-20))
    put_quote!(security, ahead(-10), "100")
    buy!(world, security, quantity: "5", price: "100", date: ahead(-10))
    put_quote!(security, ahead(1), "130")

    assert_one_amount(world, "1000.00")
    assert [%{price_date: price_date}] = valuation(world).positions
    assert price_date == ahead(-10)
  end

  # User story (#1508; AGENTS.md, "Every metric ... must state its
  # computation basis"; ADR-0010's amendment of 2026-12-03):
  # As the agent checking a figure,
  # I want every read the price rule feeds to state that rule, the newest
  # observation winning and whose bookings,
  # so that "a security with no quote yet is priced by its own latest
  # trade", which was true of neither engine in full, is gone.
  #
  # Acceptance criteria:
  # - The gaps of the performance read, the contribution table, the band
  #   read and the movers' money side state the walk's sentence (the walked
  #   portfolio's bookings); none says "no quote yet".
  # - The holdings read's price basis states the valuation's (any
  #   portfolio's bookings).
  test "every basis read from the price rule states it, with whose bookings" do
    world = base_world(name: "Rule Basis", cash_name: "RB Cash", depot_name: "RB Depot")
    security = create_security!(name: "Basis Equity", ticker: "BEQ")
    deposit!(world, "1000.00", ahead(-10))
    buy!(world, security, quantity: "1", price: "100", date: ahead(-5))
    pid = world.portfolio.id
    opts = [period: "max"]

    {:ok, performance} = Performance.for_portfolio(pid, opts)
    {:ok, contribution} = Performance.Contribution.for_portfolio(pid, opts)
    {:ok, bands} = Performance.Bands.for_portfolio(pid, [level: :security] ++ opts)

    {:ok, view} =
      Portfolixir.Buckets.create_view(Actor.owner_ui(), %{name: "Rule", include_all: true})

    {:ok, movers} = Performance.Movers.read(view.id, "day")

    for {name, basis} <- [
          performance: performance.computation_basis,
          contribution: contribution.computation_basis,
          bands: bands.computation_basis,
          movers: movers.contribution.computation_basis
        ] do
      assert basis.gaps =~ "a security's price on a day is its newest observation", "#{name}"
      assert basis.gaps =~ "a priced buy or sell of the walked portfolio", "#{name}"
      refute basis.gaps =~ "no quote yet", "#{name}"
    end

    assert Ledger.holding_price_basis() =~ "the newest close or booked price of any portfolio"
  end

  # User story (Sprint 33 closing act, lane D, finding 1; the owner's
  # decision of 2026-12-03: only an acquisition at 0 is no price):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation and the performance over the API and MCP),
  # I want a buy or an inbound delivery booked at 0 — a free allotment, a
  # spin-off — to be no price, as a close of 0 is none,
  # so that one such booking neither values the rest of a held position at
  # 0 nor values a position with no close at 0.
  #
  # Acceptance criteria:
  # - A deposit of 1,000.00, a buy of 10 at 100, a close of 120 and then a
  #   buy of 1 at 0 dated after it: the 11 units are valued at the close
  #   of 120, 1,320.00 with 0.00 cash, in the valuation's total_with_cash,
  #   the view-less total and the walk's end_value.
  # - An inbound delivery of 5 at 0 with no close and no other booking:
  #   the position is unvalued for :no_price, not valued at 0.
  test "a free allotment at price 0 after the last close does not value the position at 0" do
    world = base_world(name: "ZP World", cash_name: "ZP Cash", depot_name: "ZP Depot")
    security = create_security!(name: "ZP Co", ticker: "ZPC")
    deposit!(world, "1000.00", ahead(-10))
    buy!(world, security, quantity: "10", price: "100", date: ahead(-5))
    put_quote!(security, ahead(-2), "120")
    buy!(world, security, quantity: "1", price: "0", date: ahead(-1))

    # 11 shares at the close of 120 = 1,320.00, plus 1,000.00 - 1,000.00 -
    # 0.00 = 0.00 cash.
    assert_one_amount(world, "1320.00")

    assert [position] = valuation(world).positions
    assert position.price_source == :quote
    assert Decimal.equal?(position.latest_price, Decimal.new("120"))
  end

  test "a delivery at price 0 with no close leaves the position unvalued, not valued at 0" do
    world = base_world(name: "ZD World", cash_name: "ZD Cash", depot_name: "ZD Depot")
    security = create_security!(name: "ZD Spin", ticker: "ZDS")
    delivery!(world, security, "5", "0", ahead(-1))

    assert [position] = valuation(world).positions
    assert {position.market_value, position.unvalued_reason} == {nil, :no_price}
  end

  # User story (finding 1, the boundary the owner kept; ADR-0010's
  # residuals, "a partial write-off and a full one do not report the same
  # percentage"):
  # As the operator writing part of an unquoted holding off by a sale at 0,
  # I want that sale to stay a price observation, as before,
  # so that the rest is valued at it in both engines and the walk's
  # history of a write-off does not move.
  #
  # Acceptance criteria:
  # - A deposit of 1,000.00, a buy of 10 at 100 and a sale of 4 at 0, no
  #   close: the 6 units left are priced at the sale's 0 (price_source
  #   trade, price_date the sale's day), and the valuation's
  #   total_with_cash, the view-less total and the walk's end_value are
  #   all 0.00.
  test "a partial sale at 0 still prices the rest at 0, in both engines" do
    world = base_world(name: "WO World", cash_name: "WO Cash", depot_name: "WO Depot")
    security = create_security!(name: "WO Co", ticker: "WOC")
    deposit!(world, "1000.00", ahead(-10))
    buy!(world, security, quantity: "10", price: "100", date: ahead(-5))
    sell!(world, security, quantity: "4", price: "0", date: ahead(-1))

    assert_one_amount(world, "0.00")

    assert [position] = valuation(world).positions
    assert Decimal.equal?(position.latest_price, Decimal.new("0"))
    assert position.price_source == :trade
    assert position.price_date == ahead(-1)
  end

  defp obs(source, date, close, seq \\ 0),
    do: %{date: date, close: Decimal.new(close), currency: "EUR", price_source: source, seq: seq}

  describe "price/3, the one rule" do
    test "the newest observation dated on or before the day wins" do
      observations = [
        obs(:quote, ~D[2026-01-01], "100"),
        obs(:trade, ~D[2026-01-05], "120", 7),
        obs(:trade, ~D[2026-01-09], "150", 8)
      ]

      assert %{close: close, price_source: :trade, date: ~D[2026-01-05]} =
               PriceOnDay.price(observations, ~D[2026-01-08])

      assert Decimal.equal?(close, Decimal.new("120"))
      assert %{price_source: :quote} = PriceOnDay.price(observations, ~D[2026-01-04])
      assert PriceOnDay.price(observations, ~D[2025-12-31]) == nil
    end

    test "on one day a close wins over a booking's price, bookings in replay order" do
      observations = [
        obs(:quote, ~D[2026-01-05], "110"),
        obs(:trade, ~D[2026-01-05], "120", 9),
        obs(:trade, ~D[2026-01-06], "130", 12),
        obs(:trade, ~D[2026-01-06], "125", 11)
      ]

      assert %{close: close, price_source: :quote} =
               PriceOnDay.price(observations, ~D[2026-01-05])

      assert Decimal.equal?(close, Decimal.new("110"))

      assert %{close: later} = PriceOnDay.price(observations, ~D[2026-01-06])
      assert Decimal.equal?(later, Decimal.new("130"))
    end

    test "a close of 0 or below is no price" do
      observations = [obs(:trade, ~D[2026-01-01], "50", 1), obs(:quote, ~D[2026-01-02], "0")]
      assert %{close: close} = PriceOnDay.price(observations, ~D[2026-01-03])
      assert Decimal.equal?(close, Decimal.new("50"))
    end

    test "a buy or an inbound delivery at 0 or below is no price; a sale at 0 stays one" do
      observations = [
        obs(:quote, ~D[2026-01-01], "100"),
        Map.put(obs(:trade, ~D[2026-01-03], "0", 4), :type, "buy"),
        obs(:trade, ~D[2026-01-05], "120", 5)
      ]

      assert %{close: carried, price_source: :quote, date: ~D[2026-01-01]} =
               PriceOnDay.price(observations, ~D[2026-01-04])

      assert Decimal.equal?(carried, Decimal.new("100"))

      assert %{close: later, date: ~D[2026-01-05]} =
               PriceOnDay.price(observations, ~D[2026-01-05])

      assert Decimal.equal?(later, Decimal.new("120"))

      spin_off = Map.put(obs(:delivery, ~D[2026-01-02], "0", 1), :type, "inbound_delivery")
      assert PriceOnDay.price([spin_off], ~D[2026-01-03]) == nil

      negative = Map.put(obs(:trade, ~D[2026-01-02], "-1", 1), :type, "buy")
      assert PriceOnDay.price([negative], ~D[2026-01-03]) == nil

      write_off = Map.put(obs(:trade, ~D[2026-01-03], "0", 4), :type, "sell")

      assert %{close: zero, date: ~D[2026-01-03]} =
               PriceOnDay.price([obs(:quote, ~D[2026-01-01], "100"), write_off], ~D[2026-01-04])

      assert Decimal.equal?(zero, Decimal.new("0"))

      zero = Decimal.new("0")
      assert PriceOnDay.source(%{type: "buy", price: zero}) == nil
      assert PriceOnDay.source(%{type: "inbound_delivery", price: zero}) == nil
      assert PriceOnDay.source(%{type: "sell", price: zero}) == :trade
      assert PriceOnDay.source(%{type: "outbound_delivery", price: zero}) == :delivery
      assert PriceOnDay.source(%{type: "buy", price: Decimal.new("0.01")}) == :trade
    end

    test "a priced delivery prices a security nothing priced before it" do
      first = obs(:delivery, ~D[2026-01-02], "80", 3)
      second = obs(:delivery, ~D[2026-01-04], "90", 4)

      assert %{close: seeded, price_source: :trade} =
               PriceOnDay.price([first, second], ~D[2026-01-05])

      assert Decimal.equal?(seeded, Decimal.new("80"))

      quoted = [obs(:quote, ~D[2026-01-01], "100"), first]
      assert %{price_source: :quote} = PriceOnDay.price(quoted, ~D[2026-01-05])

      assert %{close: retired} = PriceOnDay.price(quoted, ~D[2026-01-05], retired: true)
      assert Decimal.equal?(retired, Decimal.new("80"))

      assert %{price_source: :quote} =
               PriceOnDay.price(quoted, ~D[2026-01-05], retired: true, close_ahead: true)

      later_close = quoted ++ [obs(:quote, ~D[2026-01-09], "95")]

      assert %{price_source: :quote, date: ~D[2026-01-01]} =
               PriceOnDay.price(later_close, ~D[2026-01-05], retired: true)
    end
  end
end
