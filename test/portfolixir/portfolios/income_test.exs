defmodule Portfolixir.Portfolios.IncomeTest do
  # Every name and figure is synthetic. A rate is one row per pair and day: the
  # days with a rate here are this file's own.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      cash!: 3,
      create_security!: 1,
      put_rate!: 3
    ]

  alias Portfolixir.Portfolios.Income

  # `world` paid into a cash account of its own in `currency`.
  defp paid_in(world, currency),
    do: %{world | cash: cash!(world.portfolio, "#{currency} Cash", currency)}

  # The figures of a payment or a position in the portfolio's currency, and in
  # the currency they were paid in.
  defp base(row), do: {digits(row.gross), digits(row.tax), digits(row.net)}
  defp native(row), do: {digits(row.native_gross), digits(row.native_tax), digits(row.native_net)}

  # The months of a year that hold a payment: dividends and interest; a
  # month's total is their sum.
  defp paid_months(year) do
    for month <- 1..12,
        %{dividends: dividends, interest: interest, total: total} =
          Map.fetch!(year.months, month),
        Decimal.equal?(total, Decimal.add(dividends, interest)) or flunk("month #{month}"),
        not Decimal.equal?(total, 0),
        do: {month, digits(dividends), digits(interest)}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a retrospective income report of the dividends and interest already
  # booked in my ledger, split by year and per position with gross, withheld
  # tax and net,
  # so that I can see what my holdings actually paid without leaving the app.
  #
  # Acceptance criteria:
  # - A booking holds the cash credited and the tax withheld: every payment
  #   reads net = the cash, gross = net + tax, a taxed interest booking and a
  #   bond's coupon as a dividend; without tax gross is the net. The newest
  #   payment leads.
  # - The annual matrix splits dividends and interest per month, before tax,
  #   with a yearly total; the newest year leads.
  # - The per-position table reports security, gross, withheld tax, net, number
  #   of payments and the last one, the highest payer first. Interest that names
  #   a security, a bond's coupon, stands on that security's row, other interest
  #   on a row without one; the matrix counts both as interest.
  test "a year of payments reads as its months, its positions and its payments" do
    world = base_world()
    payer = create_security!(name: "Payer Inc", ticker: "PAY")
    bond = create_security!(name: "Rail Bond 2031", ticker: "RLB", asset_class: "bond")

    book_cash!(world, "dividend", "40", ~D[2024-09-16], security_id: payer.id)
    book_cash!(world, "dividend", "73.62", ~D[2025-03-14], security_id: payer.id, taxes: "26.38")
    book_cash!(world, "interest", "73.62", ~D[2025-06-30], taxes: "26.38")
    book_cash!(world, "interest", "36.81", ~D[2025-09-15], security_id: bond.id, taxes: "13.19")
    book_cash!(world, "dividend", "90", ~D[2025-09-19], security_id: payer.id, taxes: "10")
    book_cash!(world, "interest", "15.00", ~D[2025-12-31])

    report = Income.for_portfolio(world.portfolio.id)

    assert {report.portfolio_id, report.base_currency} == {world.portfolio.id, "EUR"}
    assert {report.unconverted_count, report.excluded} == {0, %{count: 0, currencies: []}}

    assert for(p <- report.transactions, do: {p.date, p.kind, p.security_name, base(p)}) == [
             {~D[2025-12-31], "interest", nil, {"15", "0", "15"}},
             {~D[2025-09-19], "dividend", "Payer Inc", {"100", "10", "90"}},
             {~D[2025-09-15], "interest", "Rail Bond 2031", {"50", "13.19", "36.81"}},
             {~D[2025-06-30], "interest", nil, {"100", "26.38", "73.62"}},
             {~D[2025-03-14], "dividend", "Payer Inc", {"100", "26.38", "73.62"}},
             {~D[2024-09-16], "dividend", "Payer Inc", {"40", "0", "40"}}
           ]

    assert Enum.map(report.transactions, & &1.year) == List.duplicate(2025, 5) ++ [2024]

    assert for(
             year <- report.annual,
             do:
               {year.year, digits(year.dividends_total), digits(year.interest_total),
                digits(year.total), paid_months(year)}
           ) == [
             {2025, "200", "165", "365",
              [{3, "100", "0"}, {6, "0", "100"}, {9, "100", "50"}, {12, "0", "15"}]},
             {2024, "40", "0", "40", [{9, "40", "0"}]}
           ]

    assert for(
             p <- report.positions,
             do: {p.security_id, p.security_name, base(p), p.payment_count, p.last_payment}
           ) == [
             {payer.id, "Payer Inc", {"240", "36.38", "203.62"}, 3, ~D[2025-09-19]},
             {nil, nil, {"115", "26.38", "88.62"}, 2, ~D[2025-12-31]},
             {bond.id, "Rail Bond 2031", {"50", "13.19", "36.81"}, 1, ~D[2025-09-15]}
           ]

    assert report.computation_basis.series =~
             "read alike on a dividend and on an interest booking, a bond's coupon included"
  end

  # User story:
  # As the operator or the agent of a portfolio paid in several currencies,
  # I want each payment converted at its own booking date's rate and each
  # position's row in one payment currency, the converted figures beside,
  # so that a figure never stands under a currency it is not in.
  #
  # Acceptance criteria:
  # - A payment converts at the last rate stored on or before its day: at 1.25
  #   USD per EUR in April and 1.10 in October, taxed interest as a dividend.
  # - A security paid into a USD and a EUR account has two position rows, each
  #   with its native figures; `security_currency` is the security's own, and
  #   the payment's on the row of the interest that names none.
  test "a payment converts at its own day's rate, a position has a row per payment currency" do
    put_rate!("USD", ~D[2025-04-02], "1.25")
    put_rate!("USD", ~D[2025-10-08], "1.10")

    euros = base_world()
    dollars = paid_in(euros, "USD")
    payer = create_security!(name: "US Payer", ticker: "USP", currency: "USD")
    usd = %{currency_code: "USD"}
    dividend = Map.put(usd, :security_id, payer.id)

    book_cash!(dollars, "dividend", "100", ~D[2025-04-15], Map.put(dividend, :taxes, "25"))
    book_cash!(euros, "dividend", "30", ~D[2025-06-02], security_id: payer.id)
    book_cash!(dollars, "interest", "17.60", ~D[2025-10-08], Map.put(usd, :taxes, "4.40"))
    book_cash!(dollars, "dividend", "44", ~D[2025-10-15], Map.put(dividend, :taxes, "11"))

    report = Income.for_portfolio(euros.portfolio.id)

    assert for(p <- report.transactions, do: {p.date, p.currency, native(p), base(p)}) == [
             {~D[2025-10-15], "USD", {"55", "11", "44"}, {"50", "10", "40"}},
             {~D[2025-10-08], "USD", {"22", "4.4", "17.6"}, {"20", "4", "16"}},
             {~D[2025-06-02], "EUR", {"30", "0", "30"}, {"30", "0", "30"}},
             {~D[2025-04-15], "USD", {"125", "25", "100"}, {"100", "20", "80"}}
           ]

    assert Enum.all?(report.transactions, & &1.converted)

    assert for(
             p <- report.positions,
             do:
               {p.security_name, p.security_currency, p.currency, native(p), base(p),
                p.payment_count, p.last_payment}
           ) == [
             {"US Payer", "USD", "USD", {"180", "36", "144"}, {"150", "30", "120"}, 2,
              ~D[2025-10-15]},
             {"US Payer", "USD", "EUR", {"30", "0", "30"}, {"30", "0", "30"}, 1, ~D[2025-06-02]},
             {nil, "USD", "USD", {"22", "4.4", "17.6"}, {"20", "4", "16"}, 1, ~D[2025-10-08]}
           ]

    assert [%{year: 2025, excluded_count: 0} = year] = report.annual

    assert {digits(year.dividends_total), digits(year.interest_total), digits(year.total)} ==
             {"180", "20", "200"}

    assert report.computation_basis.reference ==
             "EUR hub rates, the most recent stored on or before each booking date"

    assert report.computation_basis.positions =~ "one row per security and payment currency"
  end

  # User story (security review 2026-10-12, K07; #1293):
  # As the operator or the agent reading the income report,
  # I want a payment with no rate path to the base currency left out of every
  # base-currency total and named, and a year of such payments kept as a year,
  # so that a total never adds two currencies one to one and every payment the
  # excluded note counts has a year to be found in.
  #
  # Acceptance criteria:
  # - A payment without a rate on or before its day, a later rate stored or not,
  #   is in no total and no position; its row keeps the native figures and has
  #   no figure in the base currency.
  # - `excluded` counts per currency, names the securities and counts the
  #   interest that names none.
  # - A year without a converted payment keeps its row with zero totals; every
  #   year says how many of its payments are excluded.
  test "a payment without a rate is in no total, named, and keeps its year" do
    put_rate!("GBP", ~D[2025-06-20], "0.80")

    euros = base_world()
    pounds = paid_in(euros, "GBP")
    francs = paid_in(euros, "CHF")
    payer = create_security!(name: "Payer Inc", ticker: "PAY")
    uk = create_security!(name: "UK Payer", ticker: "UKP", currency: "GBP")
    albion = create_security!(name: "Albion Payer", ticker: "ALB", currency: "GBP")
    gbp = %{currency_code: "GBP"}

    book_cash!(pounds, "dividend", "20", ~D[2024-03-01], Map.put(gbp, :security_id, uk.id))
    book_cash!(pounds, "dividend", "40", ~D[2024-05-02], Map.put(gbp, :security_id, albion.id))
    book_cash!(pounds, "interest", "5", ~D[2024-09-30], gbp)
    book_cash!(francs, "interest", "7", ~D[2024-12-31], currency_code: "CHF")
    book_cash!(euros, "dividend", "30", ~D[2025-05-02], security_id: payer.id)

    book_cash!(
      pounds,
      "dividend",
      "85",
      ~D[2025-05-02],
      Map.merge(gbp, %{security_id: uk.id, taxes: "15"})
    )

    report = Income.for_portfolio(euros.portfolio.id)

    assert report.unconverted_count == 5

    assert report.excluded == %{
             count: 5,
             currencies: [
               %{currency_code: "CHF", count: 1, securities: [], interest_count: 1},
               %{
                 currency_code: "GBP",
                 count: 4,
                 securities: ["Albion Payer", "UK Payer"],
                 interest_count: 1
               }
             ]
           }

    assert for(
             year <- report.annual,
             do:
               {year.year, digits(year.dividends_total), digits(year.interest_total),
                digits(year.total), paid_months(year), year.excluded_count}
           ) == [{2025, "30", "0", "30", [{5, "30", "0"}], 1}, {2024, "0", "0", "0", [], 4}]

    assert for(p <- report.positions, do: {p.security_name, base(p)}) ==
             [{"Payer Inc", {"30", "0", "30"}}]

    none = {nil, nil, nil}

    assert for(
             p <- report.transactions,
             do: {p.date, p.currency, native(p), base(p), p.converted}
           ) ==
             [
               {~D[2025-05-02], "GBP", {"100", "15", "85"}, none, false},
               {~D[2025-05-02], "EUR", {"30", "0", "30"}, {"30", "0", "30"}, true},
               {~D[2024-12-31], "CHF", {"7", "0", "7"}, none, false},
               {~D[2024-09-30], "GBP", {"5", "0", "5"}, none, false},
               {~D[2024-05-02], "GBP", {"40", "0", "40"}, none, false},
               {~D[2024-03-01], "GBP", {"20", "0", "20"}, none, false}
             ]

    assert report.computation_basis.gaps =~ "is excluded from every total"
    assert report.computation_basis.gaps =~ "keeps its annual row with zero totals"
  end

  # User story (the ADR-0015 amendment of 2026-10-07, the income report's
  # sibling of #1107):
  # As a maintainer whose USD security pays its dividend into my EUR account,
  # I want the income report to read the euros credited as euros,
  # so that the dividend is the cash that arrived, not that cash converted a
  # second time as if it were dollars.
  #
  # Acceptance criteria (exact Decimal expectations, risk-tier):
  # - A dividend booked in USD (the security's currency) with a stored
  #   settlement rate, 80.00 EUR credited net and 20.00 EUR withheld, through
  #   a EUR account, 1 EUR = 1.25 USD: gross 100.00, tax 20.00, net 80.00 EUR
  #   (before the amendment 80.00, 16.00 and 64.00, read as dollars).
  # - Its detail names the currency its native amounts are in, the
  #   account's: EUR, native gross 100.00.
  # - The per-position row keeps the security's currency, USD.
  # - `conversion_note` and the basis say in whose currency the cash is read,
  #   and what happens without a rate.
  test "a dividend credited to an account in another currency is read in that account's currency" do
    put_rate!("USD", ~D[2025-07-16], "1.25")

    world = base_world()
    payer = create_security!(name: "Cross Payer", ticker: "CRP", currency: "USD")

    book_cash!(world, "dividend", "80.00", ~D[2025-07-16],
      security_id: payer.id,
      taxes: "20.00",
      currency_code: "USD",
      settlement_fx_rate: "0.8"
    )

    report = Income.for_portfolio(world.portfolio.id)
    figures = {"100", "20", "80"}

    assert for(p <- report.transactions, do: {p.currency, native(p), base(p), p.converted}) ==
             [{"EUR", figures, figures, true}]

    assert for(p <- report.positions, do: {p.security_currency, p.currency, native(p), base(p)}) ==
             [{"USD", "EUR", figures, figures}]

    assert for(year <- report.annual, do: {year.year, digits(year.dividends_total)}) ==
             [{2025, "100"}]

    assert report.unconverted_count == 0

    assert report.conversion_note ==
             "Amounts converted to EUR via the EUR hub at the most recent stored rate on or " <>
               "before each booking date; a payment with no such rate is excluded from every " <>
               "total and named in excluded, never counted at parity. Original currency " <>
               "retained. A booking's cash and withheld tax are read in its cash account's " <>
               "currency, the currency they were credited in."

    assert report.computation_basis.currency =~ "read in its cash account's currency"
  end

  # User story (#1611, ADR-0062's second amendment of 2027-01-01, point 3):
  # As the operator of more than one portfolio,
  # I want one income report over every portfolio, as the deposits and the
  # costs have,
  # so that what came in stands beside what went out of the same accounts.
  #
  # Acceptance criteria:
  # - Each month, each year and each position's row is the sum of the
  #   portfolios' own reports; a security paid into two portfolios has one row
  #   per payment currency, its payments counted together.
  # - A payment without a rate is named from either portfolio and in no total.
  # - The own report of a portfolio reads as it did.
  # - A limit keeps the newest years and their payments and says so; the
  #   positions stay the whole history's.
  test "the report over every portfolio is the sum of the portfolios' own" do
    first = base_world(name: "First")
    second = base_world(name: "Second")
    francs = paid_in(second, "CHF")
    payer = create_security!(name: "Payer Inc", ticker: "PAY")
    other = create_security!(name: "Other Inc", ticker: "OTH")

    book_cash!(first, "dividend", "40", ~D[2024-09-16], security_id: payer.id)
    book_cash!(first, "dividend", "73.62", ~D[2025-03-14], security_id: payer.id, taxes: "26.38")
    book_cash!(first, "interest", "7", ~D[2025-03-31])
    book_cash!(second, "dividend", "20", ~D[2025-03-20], security_id: payer.id)
    book_cash!(second, "dividend", "300", ~D[2025-06-02], security_id: other.id)
    book_cash!(francs, "interest", "9", ~D[2025-12-31], currency_code: "CHF")

    owns = for world <- [first, second], do: Income.for_portfolio(world.portfolio.id)
    report = Income.report()

    sum = fn figure ->
      owns |> Enum.map(figure) |> Enum.reduce(Decimal.new(0), &Decimal.add/2) |> digits()
    end

    year = fn own, year -> Enum.find(own.annual, &(&1.year == year)) end

    of = fn own, n, key ->
      if row = year.(own, n), do: Map.fetch!(row, key), else: Decimal.new(0)
    end

    assert Enum.map(report.annual, & &1.year) == [2025, 2024]

    for row <- report.annual, key <- [:dividends_total, :interest_total, :total] do
      assert digits(Map.fetch!(row, key)) == sum.(&of.(&1, row.year, key)), "#{row.year} #{key}"
    end

    assert for(row <- report.annual, do: {row.year, digits(row.total), paid_months(row)}) == [
             {2025, "427", [{3, "120", "7"}, {6, "300", "0"}]},
             {2024, "40", [{9, "40", "0"}]}
           ]

    assert for(
             p <- report.positions,
             do: {p.security_name, p.currency, base(p), p.payment_count, p.last_payment}
           ) == [
             {"Other Inc", "EUR", {"300", "0", "300"}, 1, ~D[2025-06-02]},
             {"Payer Inc", "EUR", {"160", "26.38", "133.62"}, 3, ~D[2025-03-20]},
             {nil, "EUR", {"7", "0", "7"}, 1, ~D[2025-03-31]}
           ]

    assert report.excluded == %{
             count: 1,
             currencies: [%{currency_code: "CHF", count: 1, securities: [], interest_count: 1}]
           }

    assert length(report.transactions) == 6
    assert {report.limit, report.truncated} == {nil, false}
    refute is_map_key(report, :portfolio_id)
    assert report.computation_basis.series =~ "of every portfolio"
    assert report.computation_basis.window =~ "full ledger history, grouped by booking date"
    assert report.computation_basis.transactions =~ "the payments of the years in annual"

    cut = Income.report(limit: 1)
    assert {Enum.map(cut.annual, & &1.year), cut.limit, cut.truncated} == {[2025], 1, true}
    assert cut.transactions |> Enum.map(& &1.year) |> Enum.uniq() == [2025]
    assert cut.positions == report.positions
    assert cut.computation_basis.window =~ "the newest 1 years of the full ledger history"

    [own, _second] = owns

    assert {own.portfolio_id, Enum.map(own.annual, &digits(&1.total))} ==
             {first.portfolio.id, ["107", "40"]}

    assert own.computation_basis.series =~ "bookings of the portfolio"
  end

  # User story (#1611):
  # As the operator with portfolios in two base currencies,
  # I want the report over every portfolio in one of them,
  # so that the sum is in one currency, the one the deposits and costs use.
  #
  # Acceptance criteria:
  # - Every payment is in the first portfolio's base currency, as the sibling
  #   reads are; without a portfolio the report is empty and in EUR.
  test "the report over every portfolio is in the first portfolio's base currency" do
    empty = Income.report()
    assert {empty.base_currency, empty.annual, empty.positions} == {"EUR", [], []}

    put_rate!("USD", ~D[2025-08-13], "1.25")
    dollars = base_world(name: "Dollars", currency: "USD")
    euros = base_world(name: "Euros")
    payer = create_security!(name: "Payer Inc", ticker: "PAY")

    book_cash!(dollars, "interest", "10", ~D[2025-08-14], currency_code: "USD")
    book_cash!(euros, "dividend", "80", ~D[2025-08-14], security_id: payer.id)

    report = Income.report()
    assert report.base_currency == "USD"
    assert [%{year: 2025} = year] = report.annual
    assert {digits(year.dividends_total), digits(year.interest_total)} == {"100", "10"}
  end
end
