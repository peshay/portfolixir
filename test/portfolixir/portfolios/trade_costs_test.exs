defmodule Portfolixir.Portfolios.TradeCostsTest do
  # The trade costs of a walk day: the fees and taxes of its buys and sells,
  # in the base currency (#708, ADR-0027's amendment of 2026-08-15, §1).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 5,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deposit!: 3,
      deposit!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3
    ]

  alias Portfolixir.Portfolios.Performance

  # User story (#708; #1051, ADR-0015):
  # As a maintainer reading a snapshot comparison,
  # I want the daily walk to carry the fees and taxes a trade cost me, in the
  # currency my broker charged them in,
  # so that the comparison can state what the changes cost and whether they
  # have been earned back.
  #
  # Acceptance criteria:
  # - A buy's and a sell's fees and taxes count on their day. They are part of
  #   the cash leg, so they are read in the cash account's currency, never in
  #   the security's, and also where that one has no rate.
  # - A standalone fee or tax is no trade cost, whichever column holds its
  #   amount: the frozen holder would have paid it too. Nor is the tax
  #   withheld on a dividend or on interest. A day without trades carries 0,
  #   not nil.
  # - The costs are read beside the walk: they leave the day's value and its
  #   flow as they are.
  #
  # Closes and rates never move (1 EUR = 1.25 USD), so a day's value moves by
  # its booking alone.
  test "each day carries the fees and taxes of its trades, in the base currency" do
    euros = base_world(cash_name: "Cash EUR", depot_name: "Depot EUR")

    dollars =
      euros.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot USD")
      |> Map.put(:portfolio, euros.portfolio)

    [euro, dollar, yen] =
      for {name, currency, close} <- [
            {"Euro Fund", "EUR", "100"},
            {"Dollar Fund", "USD", "100"},
            {"Yen Fund", "JPY", "1000"}
          ] do
        security = create_security!(name: name, ticker: nil, currency: currency)
        put_quotes!(security, [{~D[2026-01-01], close}])
        security
      end

    put_rate!("USD", ~D[2025-12-28], "1.25")
    deposit!(euros, "10000", ~D[2026-01-01])
    deposit!(dollars, "1000", ~D[2026-01-01], currency: "USD")

    # Booking, trade costs, the value at the day's end; a booking a day, from
    # 10,800.
    table = [
      {"no booking", fn _day -> :ok end, "0", "10800"},
      {"a buy",
       &buy!(euros, euro, quantity: "10", price: "100", fees: "10", taxes: "2.50", date: &1),
       "12.5", "10787.5"},
      {"a sell",
       &sell!(euros, euro, quantity: "4", price: "100", fees: "5", taxes: "3", date: &1), "8",
       "10779.5"},
      # 2 USD at 0.8.
      {"a buy in dollars, paid in dollars",
       &buy!(dollars, dollar,
         quantity: "5",
         price: "100",
         fees: "2",
         currency: "USD",
         date: &1
       ), "1.6", "10777.9"},
      # 6 EUR, not 6 USD; 800 EUR of units for 796 EUR.
      {"a buy in dollars, paid in euros",
       &cross_trade!(euros, dollar,
         quantity: "10",
         price: "100",
         settled: "790",
         fees: "5",
         taxes: "1",
         gross: "796",
         date: &1
       ), "6", "10781.9"},
      {"a sell in dollars, paid in euros",
       &cross_trade!(euros, dollar,
         type: "sell",
         quantity: "4",
         price: "100",
         settled: "320",
         fees: "2.50",
         taxes: "0.50",
         gross: "317",
         date: &1
       ), "3", "10778.9"},
      # The units count 0, the 65 EUR they cost are gone.
      {"a buy in yen, without a rate, paid in euros",
       &cross_trade!(euros, yen,
         quantity: "10",
         price: "1000",
         settled: "62",
         fees: "2",
         taxes: "1",
         gross: "65",
         date: &1
       ), "3", "10713.9"},
      {"a standalone fee", &book_cash!(euros, "fee", "25", &1, fees: "25"), "0", "10688.9"},
      {"a standalone tax", &book_cash!(euros, "tax", "40", &1, taxes: "40"), "0", "10648.9"},
      {"a dividend with tax withheld",
       &book_cash!(euros, "dividend", "50", &1, security_id: euro.id, taxes: "13"), "0",
       "10698.9"},
      {"interest with tax withheld", &book_cash!(euros, "interest", "10", &1, taxes: "3"), "0",
       "10708.9"}
    ]

    days = Date.range(~D[2026-01-02], ~D[2026-01-12])
    for {{_name, book!, _costs, _value}, day} <- Enum.zip(table, days), do: book!.(day)

    walk = Performance.analysis(euros.portfolio.id, today: days.last)
    points = walk.daily |> tl() |> Enum.zip(table)

    # No booking here is money from outside: every flow is 0.
    assert for(
             {point, {name, _book!, _costs, _value}} <- points,
             do: {name, digits(point.trade_costs), digits(point.value), digits(point.flow)}
           ) == for({name, _book!, costs, value} <- table, do: {name, costs, value, "0"})
  end

  # User story (#1051, ADR-0015):
  # As a maintainer whose portfolio reports in USD, with a EUR account that
  # buys a CHF security,
  # I want the trade's fees to be converted from euros to dollars,
  # so that a base currency other than the hub reads the costs I paid too.
  test "with a USD base, a EUR account's fees on a CHF trade convert from EUR" do
    world = base_world(currency: "USD", cash_currency: "EUR")
    swiss = create_security!(name: "Swiss Fund", ticker: nil, currency: "CHF")

    # 1 EUR = 1.25 USD = 0.8 CHF, so 1 CHF = 1.5625 USD and 1.25 EUR.
    put_rate!("USD", ~D[2025-12-28], "1.25")
    put_rate!("CHF", ~D[2025-12-28], "0.8")
    deposit!(world, "1000", ~D[2026-01-02])

    # 5 @ 40 CHF (250 EUR at the hub) settled 250 EUR, fees 4 EUR.
    cross_trade!(world, swiss,
      quantity: "5",
      price: "40",
      settled: "250",
      fees: "4",
      gross: "254",
      date: ~D[2026-01-05]
    )

    walk = Performance.analysis(world.portfolio.id, today: ~D[2026-01-05])

    # 4 EUR x 1.25, not 4 CHF x 1.5625 (6.25).
    assert walk.base_currency == "USD"
    assert digits(List.last(walk.daily).trade_costs) == "5"
  end
end
