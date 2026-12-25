defmodule PortfolixirWeb.ApiV1LedgerDataQualityTest do
  # The read-only checks of what the ledger stores, over the API: one case a
  # check, its rows whole. Each answer says the day it was read on, what it
  # lists and the remedy, and rewrites nothing. What a check lists and leaves
  # out is the ledger's (test/portfolixir/ledger).
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.StoredRows, only: [store_booking!: 3, store_past_changeset!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book!: 3,
      buy!: 3,
      cash!: 3,
      create_security!: 0,
      create_security!: 1,
      deposit!: 3,
      split_row!: 4
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  alias Portfolixir.Clock
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  # Reads a check, which leaves the ledger as it was, states its day and says
  # the `phrases` of itself, each under its key.
  defp check(path, phrases) do
    before = stored_bookings()
    report = api_data("/api/v1/#{path}")
    assert stored_bookings() == before

    assert report["as_of"] == Date.to_iso8601(Clock.today())
    for {key, phrase} <- phrases, do: assert(report[to_string(key)] =~ phrase, "#{key}")
    report
  end

  defp stored_bookings, do: Transaction |> Repo.all() |> Enum.sort_by(& &1.id)

  # A buy of 10 as a database may hold it from before the ledger's rules.
  defp stored_buy!(world, security, date, currency, amounts) do
    buy = %{type: "buy", date: date, quantity: Decimal.new("10"), currency_code: currency}
    amounts = Map.new(amounts, fn {field, amount} -> {field, Decimal.new(amount)} end)
    store_booking!(world, security, Map.merge(buy, amounts))
  end

  # User story (#1292):
  # As an API client (and the LLM I connect over MCP),
  # I want the stored split events that miss a positioned portfolio over the
  # API,
  # so that a portfolio whose lots a split scales while its holding stays
  # unscaled is visible without a console.
  test "a split missing a portfolio is listed with the portfolio and its quantity" do
    security = create_security!(name: "Split Gap Co", ticker: "SGC", isin: "XX0000000016")
    [a, b] = for name <- ["Portfolio A", "Portfolio B"], do: base_world(name: name)
    buy!(a, security, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(b, security, quantity: "7.5", price: "100", date: ~D[2026-01-02])
    split = split_row!(a.portfolio, security, ~D[2026-02-02], {2, 1})

    report = check("splits/incomplete", note: "FIFO lots", remedy: "POST /api/v1/splits")

    assert report["rows"] == [
             %{
               "security_id" => security.id,
               "security_name" => "Split Gap Co",
               "isin" => "XX0000000016",
               "date" => "2026-02-02",
               "ratio_numerator" => 2,
               "ratio_denominator" => 1,
               "booked_portfolio_ids" => [a.portfolio.id],
               "transaction_ids" => [split.id],
               "missing_portfolios" => [
                 %{
                   "portfolio_id" => b.portfolio.id,
                   "portfolio_name" => "Portfolio B",
                   "quantity_before" => "7.5"
                 }
               ]
             }
           ]
  end

  # User story (#1290):
  # As an API client (and the LLM I connect over MCP),
  # I want the stored cross-currency trades with a settlement rate and
  # neither amount over the API,
  # so that the cash each books and the cash its rate implies are visible
  # without a console, and a booking is still read by its id beside them.
  test "a trade with a rate and no cash is listed with the cash its rate implies" do
    world = base_world()
    security = create_security!(name: "US Rate Co", ticker: "URC", currency: "USD")

    amounts = %{price: "200.00", fees: "4.90", settlement_fx_rate: "1.000004"}
    row = stored_buy!(world, security, ~D[2026-04-01], "USD", amounts)
    says = [note: "settlement rate", remedy: "PATCH /api/v1/transactions/:id"]

    assert check("transactions/rate_only", says)["rows"] == [
             %{
               "id" => row.id,
               "portfolio_id" => world.portfolio.id,
               "security_id" => security.id,
               "security_name" => "US Rate Co",
               "cash_account_id" => world.cash.id,
               "cash_account_currency_code" => "EUR",
               "date" => "2026-04-01",
               "type" => "buy",
               "currency_code" => "USD",
               "quantity" => "10",
               "price" => "200",
               "fees" => "4.9",
               "taxes" => "0",
               "settlement_fx_rate" => "1.000004",
               "booked_cash" => "2004.9",
               "expected_cash" => "2004.908",
               "difference" => "-0.008"
             }
           ]

    assert api_data("/api/v1/transactions/#{row.id}")["id"] == row.id
  end

  # User story (#1371; ADR-0053, amendment of 2026-11-02, point 4; #1493):
  # As an API client (and the LLM I connect over MCP),
  # I want the stored buys and sells whose cash misses quantity × price ±
  # fees and taxes over the API,
  # so that a row edited before the rule, whose cash balance and lot read
  # two costs, is visible and the operator can state its cash.
  #
  # Acceptance criteria (10 × 81.00 + 5.00 + 1.00 = 816.00):
  # - A cash of 806.00 is listed with the cash derived, the difference and
  #   the row's tolerance (a cent and 10 × 0.005, the price's own rounding);
  #   a settlement amount beside it, on a trade booked in one currency, takes
  #   it off no list.
  # - A cash within the tolerance, none stored, and a trade priced in another
  #   currency than its account's, the settlement check's, are not listed.
  # - A trade of a dollar security booked in its account's euros is listed with
  #   its settlement amount (ADR-0053, second amendment of 2026-12-24, #1669):
  #   a buy whose quantity alone went from 10 to 5. The remedy names the
  #   settlement's two amounts.
  test "a stored cash that misses its trade's figures is listed" do
    world = base_world()
    euro = create_security!(name: "Cash Mismatch Co", ticker: "CMC")
    dollar = create_security!(name: "Cash Mismatch Inc.", ticker: "CMI", currency: "USD")
    buy = %{price: "81.00", fees: "5.00", taxes: "1.00"}
    settled = %{gross_amount: "806.00", settlement_amount: "800.00"}
    halved = %{quantity: "5", price: "181.818", fees: "0", taxes: "0", gross_amount: "1818.18"}
    halved = Map.merge(halved, %{settlement_amount: "1818.18", security_amount: "2000.00"})

    [edited, past_the_rule, in_euros | _unlisted] =
      for {date, security, currency, cash} <- [
            {~D[2026-04-15], euro, "EUR", %{gross_amount: "806.00"}},
            {~D[2026-04-16], euro, "EUR", settled},
            {~D[2026-04-20], dollar, "EUR", halved},
            {~D[2026-04-17], euro, "EUR", %{gross_amount: "816.01"}},
            {~D[2026-04-18], euro, "EUR", %{}},
            {~D[2026-04-19], dollar, "USD", settled}
          ],
          do: stored_buy!(world, security, date, currency, Map.merge(buy, cash))

    report =
      check("transactions/cash_mismatch",
        note: "quantity × price",
        tolerance_rule: "half a unit of the price's last digit",
        remedy:
          "State the cash in the booking form (Edit) or as gross_amount with PATCH " <>
            "/api/v1/transactions/:id: the amount settled, or the one the figures give. " <>
            "A trade that stores its settlement in two currencies states settlement_amount " <>
            "and security_amount with it. Nothing is changed automatically."
      )

    {rows, abroad} = Enum.split(report["rows"], 2)

    assert abroad == [
             %{
               "id" => in_euros.id,
               "portfolio_id" => world.portfolio.id,
               "security_id" => dollar.id,
               "security_name" => "Cash Mismatch Inc.",
               "cash_account_id" => world.cash.id,
               "date" => "2026-04-20",
               "type" => "buy",
               "currency_code" => "EUR",
               "quantity" => "5",
               "price" => "181.818",
               "fees" => "0",
               "taxes" => "0",
               "stored_cash" => "1818.18",
               "derived_cash" => "909.09",
               "difference" => "909.09",
               "tolerance" => "0.0125"
             }
           ]

    assert rows ==
             for(
               {row, date} <- [{edited, "2026-04-15"}, {past_the_rule, "2026-04-16"}],
               do: %{
                 "id" => row.id,
                 "portfolio_id" => world.portfolio.id,
                 "security_id" => euro.id,
                 "security_name" => "Cash Mismatch Co",
                 "cash_account_id" => world.cash.id,
                 "date" => date,
                 "type" => "buy",
                 "currency_code" => "EUR",
                 "quantity" => "10",
                 "price" => "81",
                 "fees" => "5",
                 "taxes" => "1",
                 "stored_cash" => "806",
                 "derived_cash" => "816",
                 "difference" => "-10",
                 "tolerance" => "0.06"
               }
             )
  end

  # User story (#1490, N-02):
  # As an API client (and the LLM I connect over MCP),
  # I want the stored cash transfers between two currencies over the API,
  # with both accounts and the settlement amount where one is stored,
  # so that a transfer booked before the refusal is visible without a
  # console and the remedy's removal and deposit can name the cash meant.
  test "a stored transfer between two currencies is listed with both accounts" do
    world = base_world(cash_name: "Euro Cash")
    dollars = cash!(world.portfolio, "Dollar Cash", "USD")

    transfers =
      for {date, settlement} <- [{~D[2026-03-02], nil}, {~D[2026-03-03], Decimal.new("110.00")}] do
        store_past_changeset!(%Transaction{
          portfolio_id: world.portfolio.id,
          type: "cash_transfer",
          date: date,
          cash_account_id: dollars.id,
          counter_cash_account_id: world.cash.id,
          gross_amount: Decimal.new("100.00"),
          currency_code: "EUR",
          settlement_fx_rate: Decimal.new("1.1"),
          settlement_amount: settlement
        })
      end

    says = [note: "two currencies", remedy: "DELETE /api/v1/transactions/:id"]
    report = check("transactions/cross_currency_transfer", says)

    row = %{
      "portfolio_id" => world.portfolio.id,
      "currency_code" => "EUR",
      "gross_amount" => "100",
      "settlement_fx_rate" => "1.1",
      "cash_account_id" => dollars.id,
      "cash_account_name" => "Dollar Cash",
      "cash_account_currency_code" => "USD",
      "counter_cash_account_id" => world.cash.id,
      "counter_cash_account_name" => "Euro Cash",
      "counter_cash_account_currency_code" => "EUR"
    }

    [plain, settled] = Enum.map(transfers, & &1.id)

    assert report["rows"] == [
             Map.merge(row, %{
               "id" => plain,
               "date" => "2026-03-02",
               "settlement_amount" => nil
             }),
             Map.merge(row, %{
               "id" => settled,
               "date" => "2026-03-03",
               "settlement_amount" => "110"
             })
           ]
  end

  # User story (#1509, R-002; ADR-0004's amendment of 2026-12-03, point 2):
  # As an API client (and the LLM I connect over MCP),
  # I want every booking dated after today over the API,
  # so that I can tell a value-dated booking from a mistyped date, and
  # know why the balance and the holdings do not show it yet.
  test "a booking dated after today is listed with the days it is ahead" do
    world = base_world()
    ahead = Date.add(Clock.today(), 5)
    deposit!(world, "40.00", Clock.today())
    stored = deposit!(world, "500.00", ahead)

    says = [note: "counts from its date", remedy: "PATCH /api/v1/transactions/:id"]
    report = check("transactions/dated_ahead", says)
    assert report["time_zone"] == Clock.zone()

    assert report["rows"] == [
             %{
               "id" => stored.id,
               "portfolio_id" => world.portfolio.id,
               "type" => "deposit",
               "date" => Date.to_iso8601(ahead),
               "days_ahead" => 5,
               "currency_code" => "EUR",
               "gross_amount" => "500",
               "quantity" => nil,
               "price" => nil,
               "security_id" => nil,
               "security_name" => nil,
               "cash_account_id" => world.cash.id,
               "securities_account_id" => nil
             }
           ]
  end

  # User story (#570):
  # As an API client (and the LLM I connect over MCP),
  # I want the negative holdings over the API,
  # so that import debris from an unmodeled corporate action is visible to
  # automation as the Wealth page reports it: per depot, and in total over
  # every depot, so a transfer's debris is told from a sale of shares never
  # held.
  test "a negative holding is listed per depot and in total" do
    world = base_world(depot_name: "Main Depot")
    second = base_world(name: "Second")
    doomed = create_security!(name: "Doomed Co.", ticker: "DOOM", isin: "XX0000000024")
    buy!(world, create_security!(), quantity: "10")
    buy!(second, doomed, quantity: "150")

    book!(world, "outbound_delivery", %{
      securities_account_id: world.depot.id,
      security_id: doomed.id,
      date: ~D[2026-02-02],
      quantity: "500"
    })

    report = check("holdings/negative", note: "negative")

    assert report["rows"] == [
             %{
               "portfolio_id" => world.portfolio.id,
               "securities_account_id" => world.depot.id,
               "depot_name" => "Main Depot",
               "security_id" => doomed.id,
               "security_name" => "Doomed Co.",
               "isin" => "XX0000000024",
               "quantity" => "-500",
               "total_quantity" => "-350"
             }
           ]

    assert report["totals"] == [
             %{
               "security_id" => doomed.id,
               "security_name" => "Doomed Co.",
               "total_quantity" => "-350"
             }
           ]
  end
end
