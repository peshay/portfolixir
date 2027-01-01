defmodule Portfolixir.Portfolios.ExternalFlowsTest do
  # The owner's own money, put in and taken out per period: booked deposits
  # and removals only. The performance walk's invested capital also counts
  # deliveries and balance snapshots; the report says so (#725).
  #
  # The rates stand on days of 2017 that no other file uses: a currency has one
  # rate a day, and an async file that stored the same one would wait (#1018).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book_cash!: 4, book_cash!: 5, cash!: 3, deposit!: 3, put_rate!: 3]

  alias Portfolixir.Portfolios.ExternalFlows

  # A year as its months with a flow, {deposits, withdrawals, net}, and its
  # totals.
  defp figures(year) do
    months =
      for month <- 1..12,
          %{deposits: deposits, withdrawals: withdrawals, net: net} = year.months[month],
          flows = {digits(deposits), digits(withdrawals), digits(net)},
          flows != {"0", "0", "0"},
          into: %{},
          do: {month, flows}

    totals = Enum.map([year.deposits_total, year.withdrawals_total, year.net_total], &digits/1)
    {year.year, months, totals}
  end

  # User story (#725):
  # As a local portfolio maintainer,
  # I want deposits and withdrawals per period, separate from what the
  # portfolio earned,
  # so that "how much of my own money went in and came out" is one honest
  # read instead of a mental subtraction.
  #
  # Acceptance criteria:
  # - Two series per month and year with a net, the newest year first; a
  #   deposit in dollars counts at its own day's rate. Interest is no flow.
  # - The payload states the basis, how a month's and a year's net are formed
  #   and what the invested capital counts beside it.
  test "deposits and withdrawals add up per month and year, on the stated basis" do
    world = base_world()
    deposit!(world, "1000.00", ~D[2017-02-10])
    deposit!(world, "500.00", ~D[2017-03-05])
    book_cash!(world, "removal", "200.00", ~D[2017-03-20])
    book_cash!(world, "interest", "7.00", ~D[2017-03-21])
    book_cash!(world, "removal", "50.00", ~D[2016-12-30])

    # 125 USD at 1.25 = 100 EUR.
    put_rate!("USD", ~D[2017-03-10], "1.25")
    dollars = %{world | cash: cash!(world.portfolio, "USD Cash", "USD")}
    book_cash!(dollars, "deposit", "125.00", ~D[2017-03-10], currency_code: "USD")

    report = ExternalFlows.report(base_currency: "EUR")

    assert Enum.map(report.annual, &figures/1) == [
             {2017, %{2 => {"1000", "0", "1000"}, 3 => {"600", "200", "400"}},
              ["1600", "200", "1400"]},
             {2016, %{12 => {"0", "50", "-50"}}, ["0", "50", "-50"]}
           ]

    assert report.excluded == %{count: 0, accounts: []}
    assert report.computation_basis.series =~ "deposit"
    assert report.computation_basis.gaps =~ "excluded"
    assert report.computation_basis.totals =~ "net is its deposits less its withdrawals"
    assert report.computation_basis.excludes =~ "deliver"
  end

  # User story (#725, the rule #724 signed for the realized gains):
  # As the maintainer whose account's currency has no rate on a day,
  # I want the flow left out and its account named,
  # so that the total is never made with another day's rate.
  #
  # Acceptance criteria:
  # - A deposit in pounds is out of the totals and its account is named, with
  #   the rates of the day before and the day after stored.
  test "a flow without a rate on its booking date is excluded and named by account" do
    world = base_world()
    deposit!(world, "300.00", ~D[2017-04-01])

    pounds = %{world | cash: cash!(world.portfolio, "GBP Cash", "GBP")}
    book_cash!(pounds, "deposit", "80.00", ~D[2017-04-05], currency_code: "GBP")
    for day <- [~D[2017-04-04], ~D[2017-04-06]], do: put_rate!("GBP", day, "0.80")

    report = ExternalFlows.report(base_currency: "EUR")

    assert Enum.map(report.annual, &figures/1) == [
             {2017, %{4 => {"300", "0", "300"}}, ["300", "0", "300"]}
           ]

    assert report.excluded == %{count: 1, accounts: ["GBP Cash"]}
  end

  # User story (the ADR-0015 amendment of 2026-10-07, point 1, #1107):
  # As a maintainer who books a deposit in dollars into my EUR account, with
  # the broker's rate stored on it,
  # I want the report to read the euros credited as euros,
  # so that "how much of my own money went in" is the cash that arrived, not
  # that cash converted a second time as if it were dollars.
  #
  # Acceptance criteria:
  # - 100.00 credited and 50.00 debited on a EUR account, both booked in USD
  #   with their settlement rate, read 100.00 and 50.00 EUR (80.00 and 40.00 if
  #   read as dollars at 1.25).
  # - The basis says which currency a flow is read in.
  test "a flow booked in another currency is read in its cash account's" do
    put_rate!("USD", ~D[2017-05-02], "1.25")
    world = base_world()

    for {type, amount} <- [{"deposit", "100.00"}, {"removal", "50.00"}] do
      book_cash!(world, type, amount, ~D[2017-05-02],
        currency_code: "USD",
        settlement_fx_rate: "0.8"
      )
    end

    report = ExternalFlows.report(base_currency: "EUR")

    assert Enum.map(report.annual, &figures/1) == [
             {2017, %{5 => {"100", "50", "50"}}, ["100", "50", "50"]}
           ]

    assert report.excluded.count == 0
    assert report.computation_basis.currency =~ "cash account's currency"
  end
end
