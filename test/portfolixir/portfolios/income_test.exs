defmodule Portfolixir.Portfolios.IncomeTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Income
  alias Portfolixir.WorldFixtures

  # User story:
  # As a local portfolio maintainer,
  # I want a retrospective income report of the dividends and interest already
  # booked in my ledger, split by year and per position with gross, withheld
  # tax and net,
  # so that I can see what my holdings actually paid without leaving the app.
  #
  # Acceptance criteria:
  # - The annual matrix splits dividends and interest per month with a yearly
  #   total, all as Decimal amounts in the portfolio base currency.
  # - The per-position table reports security, gross, withheld tax, net, number
  #   of payments and the last payment date; gross = net + withheld tax.
  # - Interest that names a security, a bond's coupon, stands on that
  #   security's row, other interest on a row without one; the matrix counts
  #   both as interest (#928, ADR-0051's amendment of 2026-10-09).
  # - Foreign-currency income is converted via the EUR hub at the booking date's
  #   stored rate while the original currency stays visible.

  defp dividend!(%{portfolio: portfolio, cash: cash}, security, opts) do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        security_id: WorldFixtures.security_id_for(security),
        type: "dividend",
        date: Keyword.fetch!(opts, :date),
        gross_amount: Keyword.fetch!(opts, :net),
        taxes: Keyword.get(opts, :tax, "0"),
        currency_code: Keyword.get(opts, :currency, "EUR")
      })

    tx
  end

  defp interest!(%{portfolio: portfolio, cash: cash}, opts) do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        type: "interest",
        date: Keyword.fetch!(opts, :date),
        gross_amount: Keyword.fetch!(opts, :amount),
        currency_code: Keyword.get(opts, :currency, "EUR")
      })

    tx
  end

  test "aggregates dividends and interest into an annual matrix in the base currency" do
    world = WorldFixtures.base_world(currency: "EUR")
    security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

    dividend!(world, security, date: ~D[2025-03-15], net: "80", tax: "20")
    dividend!(world, security, date: ~D[2025-09-15], net: "90", tax: "10")
    interest!(world, date: ~D[2025-06-30], amount: "15")
    dividend!(world, security, date: ~D[2024-03-15], net: "40", tax: "0")

    income = Income.for_portfolio(world.portfolio.id)

    assert income.base_currency == "EUR"
    assert income.conversion_note =~ "EUR"

    years = Map.new(income.annual, &{&1.year, &1})

    y2025 = years[2025]
    # March + September dividends, gross of withheld tax: (80+20)+(90+10) = 200
    assert Decimal.equal?(y2025.dividends_total, Decimal.new("200"))
    assert Decimal.equal?(y2025.interest_total, Decimal.new("15"))
    assert Decimal.equal?(y2025.total, Decimal.new("215"))
    assert Decimal.equal?(y2025.months[3].dividends, Decimal.new("100"))
    assert Decimal.equal?(y2025.months[6].interest, Decimal.new("15"))
    assert Decimal.equal?(y2025.months[9].dividends, Decimal.new("100"))

    y2024 = years[2024]
    assert Decimal.equal?(y2024.dividends_total, Decimal.new("40"))
  end

  test "per-position table reports gross, withheld tax, net, count and last payment" do
    world = WorldFixtures.base_world(currency: "EUR")
    security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")
    bond = WorldFixtures.create_security!(name: "Rail Bond 2031", ticker: nil)

    dividend!(world, security, date: ~D[2025-03-15], net: "80", tax: "20")
    dividend!(world, security, date: ~D[2025-09-15], net: "90", tax: "10")
    WorldFixtures.book_cash!(world, "interest", "150", ~D[2026-04-15], security_id: bond.id)
    interest!(world, date: ~D[2026-03-31], amount: "1.10")

    income = Income.for_portfolio(world.portfolio.id)

    assert for(p <- income.positions, do: {p.security_name, digits(p.gross), digits(p.tax)}) == [
             {"Payer Inc", "200", "30"},
             {"Rail Bond 2031", "150", "0"},
             {nil, "1.1", "0"}
           ]

    assert for(p <- income.positions, do: {p.security_id, digits(p.net)}) ==
             [{security.id, "170"}, {bond.id, "150"}, {nil, "1.1"}]

    assert for(p <- income.positions, do: {p.payment_count, p.last_payment}) ==
             [{2, ~D[2025-09-15]}, {1, ~D[2026-04-15]}, {1, ~D[2026-03-31]}]

    assert [year] = Enum.filter(income.annual, &(&1.year == 2026))
    assert {digits(year.interest_total), digits(year.dividends_total)} == {"151.1", "0"}
  end

  test "converts a foreign-currency dividend via the EUR hub at the booking date" do
    # 1 EUR = 1.25 USD on the booking date.
    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2025-04-03],
          rate: "1.25",
          source: "manual"
        }
      ])

    world = WorldFixtures.base_world(currency: "EUR", cash_currency: "USD")
    security = WorldFixtures.create_security!(name: "US Payer", ticker: "USP", currency: "USD")

    # 100 USD net + 25 USD tax => 125 USD gross => /1.25 = 100 EUR gross.
    dividend!(world, security, date: ~D[2025-04-03], net: "100", tax: "25", currency: "USD")

    income = Income.for_portfolio(world.portfolio.id)

    row = Enum.find(income.positions, &(&1.security_id == security.id))
    assert row.security_currency == "USD"
    assert Decimal.equal?(row.gross, Decimal.new("100"))
    assert Decimal.equal?(row.tax, Decimal.new("20"))
    assert Decimal.equal?(row.net, Decimal.new("80"))

    years = Map.new(income.annual, &{&1.year, &1})
    assert Decimal.equal?(years[2025].dividends_total, Decimal.new("100"))
  end

  # Security review 2026-10-12, K07: a booking with no rate path stays out
  # of every base-currency total and is named, as the sibling Cash-flow
  # facets do; it is never counted at parity.
  test "excludes and names an unconvertible booking when no rate exists" do
    # No EUR/GBP rate is stored, so the GBP dividend cannot be converted.
    world = WorldFixtures.base_world(currency: "EUR", cash_currency: "GBP")
    security = WorldFixtures.create_security!(name: "UK Payer", ticker: "UKP", currency: "GBP")

    dividend!(world, security, date: ~D[2025-05-01], net: "100", tax: "0", currency: "GBP")

    income = Income.for_portfolio(world.portfolio.id)

    assert income.unconverted_count == 1
    refute Enum.any?(income.positions, &(&1.security_id == security.id))
    # #1293: the year keeps its row, with zero totals and its excluded count.
    assert [%{year: 2025, excluded_count: 1} = year] = income.annual
    assert Decimal.equal?(year.total, Decimal.new("0"))

    assert income.excluded == %{
             count: 1,
             currencies: [
               %{currency_code: "GBP", count: 1, securities: ["UK Payer"], interest_count: 0}
             ]
           }

    [detail] = Enum.filter(income.transactions, &(&1.year == 2025))
    refute detail.converted
    assert Decimal.equal?(detail.native_gross, Decimal.new("100"))
    # No base-currency figure: never the native amount at parity.
    assert detail.gross == nil
    assert detail.tax == nil
    assert detail.net == nil
  end

  test "lists per-transaction detail for a year drilldown" do
    world = WorldFixtures.base_world(currency: "EUR")
    security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

    dividend!(world, security, date: ~D[2025-03-15], net: "80", tax: "20")
    interest!(world, date: ~D[2025-06-30], amount: "15")

    income = Income.for_portfolio(world.portfolio.id)

    detail = Enum.filter(income.transactions, &(&1.year == 2025))
    assert length(detail) == 2

    dividend_detail = Enum.find(detail, &(&1.kind == "dividend"))
    assert Decimal.equal?(dividend_detail.gross, Decimal.new("100"))
    assert Decimal.equal?(dividend_detail.tax, Decimal.new("20"))
    assert Decimal.equal?(dividend_detail.net, Decimal.new("80"))
    assert dividend_detail.security_name == "Payer Inc"

    interest_detail = Enum.find(detail, &(&1.kind == "interest"))
    assert Decimal.equal?(interest_detail.gross, Decimal.new("15"))
  end

  # User story (the ADR-0015 amendment of 2026-10-07, the income report's
  # sibling of #1107, found while triaging it):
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
  # - The per-position row keeps the booking's currency, USD.
  test "a dividend credited to an account in another currency is read in that account's currency" do
    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2025-07-01],
          rate: "1.25",
          source: "manual"
        }
      ])

    world = WorldFixtures.base_world(currency: "EUR", cash_currency: "EUR")
    security = WorldFixtures.create_security!(name: "Cross Payer", ticker: "CRP", currency: "USD")

    {:ok, _dividend} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: "dividend",
        date: ~D[2025-07-01],
        gross_amount: "80.00",
        taxes: "20.00",
        currency_code: "USD",
        settlement_fx_rate: "0.8"
      })

    income = Income.for_portfolio(world.portfolio.id)

    assert [detail] = income.transactions
    assert Decimal.equal?(detail.gross, Decimal.new("100.00"))
    assert Decimal.equal?(detail.tax, Decimal.new("20.00"))
    assert Decimal.equal?(detail.net, Decimal.new("80.00"))
    assert detail.currency == "EUR"
    assert Decimal.equal?(detail.native_gross, Decimal.new("100.00"))

    assert [row] = income.positions
    assert row.security_currency == "USD"
    assert Decimal.equal?(row.gross, Decimal.new("100.00"))
    assert Decimal.equal?(row.net, Decimal.new("80.00"))

    years = Map.new(income.annual, &{&1.year, &1})
    assert Decimal.equal?(years[2025].dividends_total, Decimal.new("100.00"))
    assert income.unconverted_count == 0
  end
end
