defmodule Portfolixir.Ledger.PriceOnDayTest do
  # The price of a security on a day (ADR-0010, amendment of 2026-12-03): the
  # newest observation dated on or before it, a close over a booking's price on
  # one day. The valuation reads it for today, the walk for each walked day, so
  # both state one amount for the same bookings. Every figure is derived by hand.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book_days!: 3, create_security!: 1, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.PriceOnDay
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Valuation

  defp ahead(days), do: Date.add(Clock.today(), days)

  defp booked!(days, security \\ create_security!(ticker: nil)) do
    world = base_world()
    book_days!(world, security, Enum.map(days, fn {day, bookings} -> {ahead(day), bookings} end))
    world
  end

  defp end_value(world) do
    {:ok, result} = Performance.for_portfolio(world.portfolio.id)
    digits(result.end_value)
  end

  defp total(valuation), do: digits(valuation.total_with_cash)

  # The world's amount by the walk and by the valuation, and what prices its one
  # position: the price, its source and how many days from today it stands.
  defp read(world) do
    valuation = Valuation.for_portfolio(world.portfolio.id)
    assert [position] = valuation.positions
    day = position.price_date && Date.diff(position.price_date, Clock.today())

    {{end_value(world), total(valuation)},
     {digits(position.latest_price), position.price_source, day}}
  end

  # User story (#1508, R-001):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation and the performance over the API and MCP),
  # I want a position traded after its last stored close valued at the
  # trade's price until the next close,
  # so that the Wealth total and the walk's end value state one amount for
  # today.
  #
  # Acceptance criteria:
  # - The valuation, the one over every portfolio, the holdings row, the
  #   security's status and the walk all take the trade's price.
  # - A later close wins again.
  test "a position bought after its last close is valued at the trade's price until the next close" do
    security = create_security!(ticker: nil)

    # 30 units at 120 beside 6800 of cash.
    world =
      booked!(
        [
          {-20, deposit: "10000"},
          {-10, close: "100", buy: {"20", "100"}},
          {-3, buy: {"10", "120"}}
        ],
        security
      )

    assert read(world) == {{"10400", "10400"}, {"120", :trade, -3}}
    assert total(Valuation.for_view(nil)) == "10400"

    assert [holding] = Ledger.holdings_for_portfolio(world.portfolio.id)
    assert {digits(holding.latest_price), holding.price_source} == {"120", :trade}

    status = Valuation.security_status(security.id)
    assert {digits(status.latest_price), status.price_date} == {"120", ahead(-3)}

    put_quote!(security, ahead(-1), "110")
    assert read(world) == {{"10100", "10100"}, {"110", :quote, -1}}
    assert total(Valuation.for_view(nil)) == "10100"
  end

  # User story (#1508; ADR-0010's amendments of 2026-09-15 and 2026-12-03):
  # As the operator (and the agent),
  # I want a priced delivery to price only a security nothing priced
  # before, or a retired one whose close has no successor, and a close dated
  # tomorrow, which the market-data bounds still store, to be no price today,
  # so that the valuation and the walk agree on them as they agree on a trade.
  test "which observation prices a position today" do
    # 5 bought at 100 on the day of a close of 100, then 5 in at 80.
    delivered_late = [
      {-20, deposit: "1000"},
      {-10, close: "100", buy: {"5", "100"}},
      {-3, deliver_in: {"5", "80"}}
    ]

    table = [
      {"a priced delivery without a close", :listed,
       [{-10, deposit: "1000"}, {-5, deliver_in: {"5", "80"}}], "1400", {"80", :trade, -5}},
      {"a priced delivery after a close", :listed, delivered_late, "1500", {"100", :quote, -10}},
      {"a priced delivery after a retired security's close", :retired, delivered_late, "1300",
       {"80", :trade, -3}},
      {"a close dated tomorrow", :listed,
       [{-20, deposit: "1000"}, {-10, close: "100", buy: {"5", "100"}}, {1, close: "130"}],
       "1000", {"100", :quote, -10}}
    ]

    read =
      for {name, listing, days, _amount, _price} <- table do
        security = create_security!(ticker: nil)

        if listing == :retired,
          do: {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, %{is_retired: true})

        {name, read(booked!(days, security))}
      end

    assert read ==
             for({name, _, _, amount, price} <- table, do: {name, {{amount, amount}, price}})

    # The four portfolios together.
    assert total(Valuation.for_view(nil)) == "5200"
  end

  # User story (the owner's decision of 2026-12-03: only an acquisition at 0
  # is no price):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation and the performance over the API and MCP),
  # I want a buy or an inbound delivery booked at 0 (a free allotment, a
  # spin-off) to be no price, as a close of 0 is none, and a sale at 0 to stay
  # one,
  # so that such a booking values neither the rest of a position nor a position
  # without a close at 0, while the history of a write-off does not move.
  test "an acquisition at 0 is no price, a sale at 0 is one" do
    table = [
      # 11 units at 120, the cash spent.
      {"a free unit after the last close",
       [
         {-10, deposit: "1000"},
         {-5, buy: {"10", "100"}},
         {-2, close: "120"},
         {-1, buy: {"1", "0"}}
       ], "1320", {"120", :quote, -2}, nil},
      {"units delivered at 0, never quoted", [{-1, deliver_in: {"5", "0"}}], "0", {nil, nil, nil},
       :no_price},
      {"4 of 10 units sold at 0, never quoted",
       [{-10, deposit: "1000"}, {-5, buy: {"10", "100"}}, {-1, sell: {"4", "0"}}], "0",
       {"0", :trade, -1}, nil}
    ]

    read =
      for {name, days, _amount, _price, _reason} <- table do
        world = booked!(days)
        [position] = Valuation.for_portfolio(world.portfolio.id).positions
        {name, read(world), {position.market_value == nil, position.unvalued_reason}}
      end

    assert read ==
             for(
               {name, _, amount, price, reason} <- table,
               do: {name, {{amount, amount}, price}, {reason != nil, reason}}
             )

    assert total(Valuation.for_view(nil)) == "1320"
  end

  # User story (ADR-0010, amendment of 2026-12-03):
  # As the agent reading any figure that prices a position,
  # I want one rule to answer which observation counts on a day,
  # so that no read and no day of the walk decides it on its own.
  #
  # Acceptance criteria:
  # - The newest observation dated on or before the day wins; before the first
  #   there is no price. On one day a close beats a booking, and of two bookings
  #   the later one in replay order counts.
  # - A close, a buy or an inbound delivery at 0 or below is passed over; a sale
  #   at 0 counts.
  # - A priced delivery counts for a security nothing priced before it, and for
  #   a retired one without a later close; that later one may also be known
  #   without being among the observations (`close_ahead`).
  test "one rule picks the observation of a day" do
    close = &%{date: &1, close: Decimal.new(&2), currency: "EUR", price_source: :quote, seq: 0}

    booked = fn kind, type, day, price, seq ->
      Map.merge(close.(day, price), %{price_source: kind, type: type, seq: seq})
    end

    trade = &booked.(:trade, "buy", &1, &2, &3)
    sale = &booked.(:trade, "sell", &1, &2, &3)
    delivery = &booked.(:delivery, "inbound_delivery", &1, &2, &3)

    history = [
      close.(~D[2026-01-01], "100"),
      trade.(~D[2026-01-05], "120", 7),
      trade.(~D[2026-01-09], "150", 8)
    ]

    one_day = [
      close.(~D[2026-01-05], "110"),
      trade.(~D[2026-01-05], "120", 9),
      trade.(~D[2026-01-06], "130", 12),
      trade.(~D[2026-01-06], "125", 11)
    ]

    free = [
      close.(~D[2026-01-01], "100"),
      trade.(~D[2026-01-03], "0", 4),
      trade.(~D[2026-01-05], "120", 5)
    ]

    delivered = [close.(~D[2026-01-01], "100"), delivery.(~D[2026-01-02], "80", 3)]

    table = [
      {"the newest up to the day", history, ~D[2026-01-08], [], {"120", :trade, 5}},
      {"the close before the trade", history, ~D[2026-01-04], [], {"100", :quote, 1}},
      {"before the first", history, ~D[2025-12-31], [], nil},
      {"a close and a trade on one day", one_day, ~D[2026-01-05], [], {"110", :quote, 5}},
      {"two trades on one day", one_day, ~D[2026-01-06], [], {"130", :trade, 6}},
      {"a close of 0", [trade.(~D[2026-01-01], "50", 1), close.(~D[2026-01-02], "0")],
       ~D[2026-01-03], [], {"50", :trade, 1}},
      {"a buy at 0", free, ~D[2026-01-04], [], {"100", :quote, 1}},
      {"a trade after a buy at 0", free, ~D[2026-01-05], [], {"120", :trade, 5}},
      {"a buy below 0 alone", [trade.(~D[2026-01-02], "-1", 1)], ~D[2026-01-03], [], nil},
      {"a delivery at 0 alone", [delivery.(~D[2026-01-02], "0", 1)], ~D[2026-01-03], [], nil},
      {"a sale at 0", [close.(~D[2026-01-01], "100"), sale.(~D[2026-01-03], "0", 4)],
       ~D[2026-01-04], [], {"0", :trade, 3}},
      {"the first of two deliveries",
       [delivery.(~D[2026-01-02], "80", 3), delivery.(~D[2026-01-04], "90", 4)], ~D[2026-01-05],
       [], {"80", :trade, 2}},
      {"a delivery after a close", delivered, ~D[2026-01-05], [], {"100", :quote, 1}},
      {"the same, retired", delivered, ~D[2026-01-05], [retired: true], {"80", :trade, 2}},
      {"the same, retired, a later close known", delivered, ~D[2026-01-05],
       [retired: true, close_ahead: true], {"100", :quote, 1}},
      {"the same, retired, a later close stored", delivered ++ [close.(~D[2026-01-09], "95")],
       ~D[2026-01-05], [retired: true], {"100", :quote, 1}}
    ]

    read =
      for {name, observations, day, opts, _price} <- table do
        price = PriceOnDay.price(observations, day, opts)
        {name, price && {digits(price.close), price.price_source, price.date.day}}
      end

    assert read == for({name, _, _, _, price} <- table, do: {name, price})
  end

  # User story (the owner's decision of 2026-12-03):
  # As the agent reading any figure that prices a position,
  # I want a booking classed once as a price or as none,
  # so that a free allotment is passed over wherever observations are gathered.
  test "which bookings are a price, and of which kind" do
    table = [
      {"buy", "0", nil},
      {"buy", "0.01", :trade},
      {"sell", "0", :trade},
      {"inbound_delivery", "0", nil},
      {"outbound_delivery", "0", :delivery}
    ]

    assert table ==
             for(
               {type, price, _source} <- table,
               do: {type, price, PriceOnDay.source(%{type: type, price: Decimal.new(price)})}
             )
  end
end
