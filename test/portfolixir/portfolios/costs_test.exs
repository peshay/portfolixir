defmodule Portfolixir.Portfolios.CostsTest do
  # What a portfolio cost to run: the fees and taxes that ride a booking and
  # the ones booked alone, refunds netted. Gross amounts are never summed: a
  # buy's contains its costs, a sell's is net of them (#726).
  #
  # The rates stand on days of 2016 that no other file uses: a currency has one
  # rate a day, and an async file that stored the same one would wait (#1018).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      cross_trade!: 3,
      delivery!: 6,
      deposit!: 3,
      put_rate!: 3,
      sell!: 3
    ]

  alias Portfolixir.Portfolios.Costs
  alias Portfolixir.Portfolios.Performance

  # A booking on another cash account of the portfolio, in its currency.
  defp book_on!(cash, world, type, amount, date),
    do: book_cash!(%{world | cash: cash}, type, amount, date, currency_code: cash.currency_code)

  # Decimals as their digits, so that a pin reads the figures.
  defp printable(%Decimal{} = value), do: digits(value)

  defp printable(%{} = map) when not is_struct(map),
    do: Map.new(map, fn {k, v} -> {k, printable(v)} end)

  defp printable(list) when is_list(list), do: Enum.map(list, &printable/1)
  defp printable(other), do: other

  # User story (#726, #1210; Sprint 24 B1; ADR-0046, amended 2026-11-04):
  # As a local portfolio maintainer,
  # I want what the portfolio cost to run, fees and taxes per month and year
  # with their total,
  # so that costs are one readable figure, not a per-transaction ledger, and
  # sharing the rule with the benchmark comparison moves none of them.
  #
  # Acceptance criteria:
  # - Every cost-bearing kind counts: a buy's and a sell's fee and tax legs, a
  #   dividend's tax leg, a delivery's fee leg (no cash account: read in its
  #   own currency), the standalone fee and tax, a refund netted against the
  #   taxes, a fee in a USD account at its own day's rate. A GBP fee with no
  #   rate is excluded and named; every other kind adds nothing.
  # - A month's total is its fees plus its taxes, negative with a refund alone;
  #   a year's figures sum its twelve months; the newest year is first.
  # - The whole report (matrix, totals, excluded, notes and basis) is the
  #   pinned literal.
  test "the whole report, across every cost-bearing kind" do
    world = base_world()
    security = create_security!(name: "Pinned ETF", ticker: "PIN")
    dollars = cash!(world.portfolio, "Dollar Cash", "USD")
    pounds = cash!(world.portfolio, "Pound Cash", "GBP")

    put_rate!("USD", ~D[2016-06-03], "1.60")

    # December: a buy with fees 4.00 and taxes 1.00; money in is no cost.
    deposit!(world, "5000", ~D[2015-12-01])

    buy!(world, security,
      quantity: "10",
      price: "100",
      fees: "4.00",
      taxes: "1.00",
      date: ~D[2015-12-01]
    )

    # April: a sell with fees 3.00 and taxes 7.00, a dividend taxed 2.50.
    sell!(world, security,
      quantity: "2",
      price: "110",
      fees: "3.00",
      taxes: "7.00",
      date: ~D[2016-04-10]
    )

    book_cash!(world, "dividend", "10.00", ~D[2016-04-20],
      security_id: security.id,
      taxes: "2.50"
    )

    # May: a delivery carrying a 1.50 fee, a fee 6.00, a tax 9.00 and a refund
    # 4.00; interest adds nothing.
    delivery!(world, "inbound_delivery", security, "1", ~D[2016-05-02],
      price: "100",
      fees: "1.50"
    )

    book_cash!(world, "fee", "6.00", ~D[2016-05-03])
    book_cash!(world, "tax", "9.00", ~D[2016-05-04])
    book_cash!(world, "tax_refund", "4.00", ~D[2016-05-05])
    book_cash!(world, "interest", "1.00", ~D[2016-05-06])

    # June: 8.00 USD at 1.60 = 5.00 EUR; 2.00 GBP has no rate.
    book_on!(dollars, world, "fee", "8.00", ~D[2016-06-03])
    book_on!(pounds, world, "fee", "2.00", ~D[2016-06-04])

    # July: a refund alone.
    book_cash!(world, "tax_refund", "10.00", ~D[2016-07-03])

    report = Costs.report(base_currency: "EUR")

    zero_month = %{fees: "0", taxes: "0", total: "0"}

    assert printable(report.annual) == [
             %{
               year: 2016,
               months:
                 Map.merge(Map.new(1..12, &{&1, zero_month}), %{
                   4 => %{fees: "3", taxes: "9.5", total: "12.5"},
                   5 => %{fees: "7.5", taxes: "5", total: "12.5"},
                   6 => %{fees: "5", taxes: "0", total: "5"},
                   7 => %{fees: "0", taxes: "-10", total: "-10"}
                 }),
               fees_total: "15.5",
               taxes_total: "4.5",
               total: "20"
             },
             %{
               year: 2015,
               months:
                 Map.merge(Map.new(1..12, &{&1, zero_month}), %{
                   12 => %{fees: "4", taxes: "1", total: "5"}
                 }),
               fees_total: "4",
               taxes_total: "1",
               total: "5"
             }
           ]

    assert Map.delete(report, :annual) == %{
             base_currency: "EUR",
             limit: nil,
             truncated: false,
             excluded: %{count: 1, currencies: ["GBP"]},
             conversion_note:
               "Each cost converted to EUR via the EUR hub at the rate stored on its own booking " <>
                 "date; a cost with no stored rate for that date is excluded from the totals and " <>
                 "named by its currency.",
             computation_basis: %{
               series:
                 "fee and tax legs riding any transaction plus standalone fee/tax bookings, " <>
                   "with tax_refund netted against taxes; gross amounts are never summed " <>
                   "(a buy's gross includes its legs, a sell's is net of them)",
               currency:
                 "each cost is read in its cash account's currency, the currency of the cash leg " <>
                   "it is part of, and converted from that currency at the EUR hub rate stored on " <>
                   "its booking date: a cross-currency trade's fees and taxes (ADR-0015) are never " <>
                   "read in the security's currency; a booking without a cash account is read in " <>
                   "its own currency; an excluded cost is named by the currency it was read in",
               totals:
                 "each month's total is that month's fees plus its taxes, both after the " <>
                   "conversion above; a year's fees_total, taxes_total and total sum its " <>
                   "twelve months; an excluded cost is in no total",
               window: "full ledger history, grouped by booking date",
               reference: "EUR hub rates on each booking date itself",
               gaps:
                 "a cost with no stored booking-date rate is excluded from the totals and named"
             }
           }
  end

  # User story (#1356; ADR-0046's amendment of 2026-11-04):
  # As the maintainer who reads that a cost was left out for want of a rate,
  # I want it back once that day's rate is stored, and not before,
  # so that no cost is stated at a rate of another day.
  #
  # Acceptance criteria:
  # - A cost in pounds is out and named with the rates of the day before and
  #   the day after stored; with its own day's rate 3.00 GBP at 0.80 are
  #   3.75 EUR.
  test "a foreign cost counts at its own day's rate or not at all" do
    world = base_world()
    book_cash!(world, "fee", "5.00", ~D[2016-02-01])
    pounds = cash!(world.portfolio, "Pound Cash", "GBP")
    book_on!(pounds, world, "fee", "3.00", ~D[2016-02-03])

    for day <- [~D[2016-02-02], ~D[2016-02-04]], do: put_rate!("GBP", day, "0.80")

    report = Costs.report(base_currency: "EUR")
    assert [digits(hd(report.annual).total), report.excluded.currencies] == ["5", ["GBP"]]

    put_rate!("GBP", ~D[2016-02-03], "0.80")

    report = Costs.report(base_currency: "EUR")
    assert [digits(hd(report.annual).total), report.excluded.currencies] == ["8.75", []]
  end

  # User story (#1107, the ADR-0015 amendment of 2026-10-07, identity 2):
  # As a maintainer who buys a security of one currency through an account of
  # another,
  # I want the fees and taxes my broker charged read in the account's
  # currency,
  # so that the costs and the performance walk read one figure for one
  # booking, it is the cash the trade moved beyond its settlement, and a cost
  # left out names the rate to fetch.
  #
  # Acceptance criteria:
  # - A trade in dollars or francs through the EUR account counts its euros,
  #   whether or not the security's currency has a rate that day, and equals
  #   the walk's trade costs of the day.
  # - A trade in dollars through the GBP account is excluded and named GBP: the
  #   dollar's rate does not help.
  test "a cross-currency trade's costs are in its cash account's currency" do
    euros = base_world()

    pounds =
      Map.merge(
        euros,
        add_depot(euros.portfolio,
          cash_currency: "GBP",
          cash_name: "Pound Cash",
          depot_name: "Pound Depot"
        )
      )

    dollar = create_security!(name: "Dollar Fund", ticker: "DFU", currency: "USD")
    franc = create_security!(name: "Franc Fund", ticker: "FFU", currency: "CHF")

    deposit!(euros, "2000", ~D[2016-08-01])
    for day <- [~D[2016-08-02], ~D[2016-10-04]], do: put_rate!("USD", day, "1.25")

    # Account, security and day; settled, fees, taxes and cash; the month's fees,
    # taxes and total.
    table = [
      {euros, dollar, ~D[2016-08-02], ~w(790 5 1 796), ~w(5 1 6)},
      {euros, franc, ~D[2016-09-05], ~w(190 3 0 193), ~w(3 0 3)},
      {pounds, dollar, ~D[2016-10-04], ~w(160 2 0 162), ~w(0 0 0)}
    ]

    for {world, security, day, [settled, fees, taxes, gross], _costs} <- table do
      cross_trade!(world, security,
        quantity: "10",
        price: "100",
        settled: settled,
        fees: fees,
        taxes: taxes,
        gross: gross,
        date: day
      )
    end

    report = Costs.report(base_currency: "EUR")
    [%{months: months}] = report.annual

    for {_world, security, day, _booking, costs} <- table do
      month = months[day.month]
      read = Enum.map([month.fees, month.taxes, month.total], &digits/1)
      assert {security.name, day.month, read} == {security.name, day.month, costs}
    end

    assert report.excluded == %{count: 1, currencies: ["GBP"]}

    %{daily: walk} = Performance.analysis(euros.portfolio.id, today: ~D[2016-09-10])

    for {world, security, day, _booking, [_fees, _taxes, total]} <- table, world == euros do
      point = Enum.find(walk, &(&1.date == day))
      assert {security.name, digits(Performance.trade_costs_of(point))} == {security.name, total}
    end
  end

  # User story (I17; ADR-0046, amended 2026-11-04, identities 1 to 4):
  # As the owner reading "was it worth it" beside a frictionless benchmark,
  # I want what my portfolio paid in fees and taxes in a window,
  # so that the figure reads the window's own bookings, no others, and a
  # window without a cost reads 0 instead of leaving me to guess.
  #
  # Acceptance criteria:
  # - Both ends of the window count; the day before it and the day after do not.
  # - A USD cost converts at the rate stored on its own booking day, not at a
  #   later one of the window: 5.00 at 1.25 is 4.00 EUR, never 3.125.
  # - A tax_refund is netted against the taxes, each at its own day's rate.
  # - A cost without a stored rate on its day is left out and named, never
  #   read as a cost of zero.
  test "paid/4 sums the fees and taxes booked in a window" do
    # No USD rate on 10 November itself.
    for {date, rate} <- [
          {~D[2016-11-02], "1.25"},
          {~D[2016-11-05], "1.25"},
          {~D[2016-11-11], "1.25"},
          {~D[2016-11-15], "1.60"},
          {~D[2016-11-20], "1.60"}
        ],
        do: put_rate!("USD", date, rate)

    window = %{start_date: ~D[2016-11-01], end_date: ~D[2016-11-30]}
    security = create_security!(name: "Charged Fund", ticker: "CHG")

    # Bookings; then the fees, the taxes and the currencies left out.
    for {name, bookings, fees, taxes, excluded} <- [
          {"no cost", [{"buy", "EUR", "0", ~D[2016-11-10]}], "0", "0", []},
          {"a fee on the first day", [{"buy", "EUR", "5.00", ~D[2016-11-01]}], "5", "0", []},
          {"a fee on the last day", [{"buy", "EUR", "5.00", ~D[2016-11-30]}], "5", "0", []},
          {"a fee the day before", [{"buy", "EUR", "5.00", ~D[2016-10-31]}], "0", "0", []},
          {"a fee the day after", [{"buy", "EUR", "5.00", ~D[2016-12-01]}], "0", "0", []},
          {"a USD fee", [{"fee", "USD", "5.00", ~D[2016-11-02]}], "4", "0", []},
          {"a tax and a refund",
           [
             {"tax", "EUR", "10.00", ~D[2016-11-05]},
             {"tax_refund", "EUR", "2.00", ~D[2016-11-15]}
           ], "0", "8", []},
          # 10.00 at 1.25 = 8.00, 2.00 at 1.60 = 1.25.
          {"a USD tax and refund",
           [
             {"tax", "USD", "10.00", ~D[2016-11-05]},
             {"tax_refund", "USD", "2.00", ~D[2016-11-15]}
           ], "0", "6.75", []},
          {"a USD fee without a rate",
           [{"fee", "EUR", "5.00", ~D[2016-11-10]}, {"fee", "USD", "7.00", ~D[2016-11-10]}], "5",
           "0", ["USD"]}
        ] do
      world = base_world(name: "Paid #{name}")
      cash = %{"EUR" => world.cash, "USD" => cash!(world.portfolio, "Dollars", "USD")}

      for {type, currency, amount, date} <- bookings do
        if type == "buy",
          do: buy!(world, security, fees: amount, date: date),
          else: book_on!(cash[currency], world, type, amount, date)
      end

      paid =
        Costs.paid(
          {:portfolio, world.portfolio.id, :unscoped},
          window.start_date,
          window.end_date,
          "EUR"
        )

      assert {name, digits(paid.fees), digits(paid.taxes)} == {name, fees, taxes}
      assert {name, paid.excluded} == {name, %{count: length(excluded), currencies: excluded}}
      assert {paid.window, paid.computation_basis.window} == {window, window}
      assert paid.computation_basis.gaps =~ "excluded"
    end
  end
end
