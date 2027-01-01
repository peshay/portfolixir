defmodule PortfolixirWeb.ApiV1CashflowFacetsTest do
  # The cash-flow roll-ups over the API: realized gains (#724), income (#1611),
  # deposits and withdrawals (#725) and costs (#726). The figures are held by
  # realized_gains_test.exs, income_test.exs, external_flows_test.exs and costs_test.exs of
  # test/portfolixir/portfolios; here is what each read serves and states.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      deposit!: 4,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  # User story (#724):
  # As the operating LLM agent,
  # I want the realized gains over the API, year by month,
  # so that the figure the operator reads on the page is the one I reason
  # over, with its basis.
  #
  # Acceptance criteria:
  # - A year states its months and its total; a trade that cannot be converted
  #   is left out, counted and named under its reason.
  # - The basis states the series, the window, the reference and the gaps.
  test "realized gains are served by month, with what was left out and the basis" do
    world = base_world()
    euro = create_security!(name: "Euro Equity")
    buy!(world, euro, quantity: "10", price: "100", date: ~D[2026-01-05])
    sell!(world, euro, quantity: "10", price: "120", fees: "9.90", date: ~D[2026-03-10])

    second = [currency: "GBP", depot_name: "GBP Depot", cash_name: "GBP Cash"]
    pounds = Map.merge(world, add_depot(world.portfolio, second))
    pound = create_security!(name: "Pound Equity", currency: "GBP")
    lot = [quantity: "2", currency: "GBP"]
    buy!(pounds, pound, [price: "10", date: ~D[2026-01-09]] ++ lot)
    sell!(pounds, pound, [price: "30", date: ~D[2026-01-20]] ++ lot)

    data = api_data("/api/v1/realized_gains")

    assert data["base_currency"] == "EUR"
    # 10 x (120 - 100) - 9.90.
    assert [%{"year" => 2026, "total" => "190.1", "months" => %{"3" => "190.1"}}] = data["annual"]

    named = %{"count" => 1, "securities" => ["Pound Equity"]}
    none = %{"count" => 0, "securities" => []}

    assert data["excluded"] ==
             Map.put(named, "by_reason", %{
               "no_rate" => named,
               "missing_settlement_leg" => none,
               "third_currency" => none,
               "other_account_currency" => none,
               "zero_amount" => none
             })

    assert data["conversion_note"] =~ "EUR hub"

    for {key, said} <- [
          {"series", "FIFO"},
          {"window", "close date"},
          {"reference", "EUR hub"},
          {"gaps", "excluded"}
        ],
        do: assert(data["computation_basis"][key] =~ said, key)
  end

  # User story (#984):
  # As the operating LLM agent,
  # I want the sells no buy was matched to named,
  # so that I never report a total as complete when a delivered position's
  # sale is missing from it.
  #
  # Acceptance criteria:
  # - The realized gains name each such sell with the quantity left over, and
  #   why it is no trade; the security's own read names the same sell.
  test "a sell no buy was matched to is named by both reads" do
    world = base_world()
    delivered = create_security!(name: "Delivered Equity")
    deliver_untraded!(world, delivered, "7.5", date: ~D[2026-01-05])
    sell!(world, delivered, quantity: "2.5", price: "40", date: ~D[2026-02-02])

    data = api_data("/api/v1/realized_gains")

    assert data["unmatched_sells"] == %{
             "count" => 1,
             "sells" => [
               %{
                 "security_id" => delivered.id,
                 "security_name" => "Delivered Equity",
                 "date" => "2026-02-02",
                 "quantity" => "2.5"
               }
             ]
           }

    assert data["trades"] == []
    assert data["computation_basis"]["unmatched_sells"] =~ "inbound delivery"

    own = api_data("/api/v1/securities/#{delivered.id}/trades")
    assert [%{"date" => "2026-02-02", "quantity" => "2.5"}] = own["orphan_sells"]
    assert own["computation_basis"]["orphan_sells"] =~ "unmatched_sells"
  end

  # User story (#1611; ADR-0062's second amendment of 2027-01-01, point 3):
  # As the operating LLM agent,
  # I want the income of every portfolio over the API, beside the deposits and
  # the costs,
  # so that I add up no portfolio by hand.
  #
  # Acceptance criteria:
  # - Two portfolios' payments stand in one matrix, one table of positions and
  #   one list of payments, every amount a decimal string, in the fields the
  #   read of one portfolio has; no portfolio is named.
  # - A payment without a rate is in no total, counted and named.
  # - The basis states the series, the window, the reference and the gaps.
  test "income is served over every portfolio, with what was left out and the basis" do
    first = base_world(name: "First")
    second = base_world(name: "Second")
    payer = create_security!(name: "Payer Inc")

    book_cash!(first, "dividend", "73.62", ~D[2026-01-15], security_id: payer.id, taxes: "26.38")
    book_cash!(second, "interest", "8", ~D[2026-02-10])

    pounds =
      add_depot(second.portfolio, currency: "GBP", depot_name: "GBP Depot", cash_name: "GBP Cash")

    book_cash!(Map.merge(second, pounds), "interest", "5", ~D[2026-02-11], currency_code: "GBP")

    data = api_data("/api/v1/income")
    own = api_data("/api/v1/portfolios/#{first.portfolio.id}/income")

    assert Map.keys(own) -- Map.keys(data) == ["portfolio_id"]
    assert Map.keys(data) -- Map.keys(own) == ["transactions_limit", "transactions_truncated"]

    assert [%{"year" => 2026, "total" => "108", "excluded_count" => 1} = year] = data["annual"]
    assert year["months"]["1"] == %{"dividends" => "100", "interest" => "0", "total" => "100"}
    assert year["months"]["2"] == %{"dividends" => "0", "interest" => "8", "total" => "8"}

    assert for(p <- data["positions"], do: {p["security_name"], p["gross"], p["tax"], p["net"]}) ==
             [{"Payer Inc", "100", "26.38", "73.62"}, {nil, "8", "0", "8"}]

    assert [%{"currency" => "GBP", "converted" => false, "net" => nil} | _older] =
             data["transactions"]

    assert %{"count" => 1, "currencies" => [%{"currency_code" => "GBP"}]} = data["excluded"]

    for {key, said} <- [
          {"series", "of every portfolio"},
          {"window", "full ledger history, grouped by booking date"},
          {"reference", "EUR hub"},
          {"gaps", "excluded from every total"}
        ],
        do: assert(data["computation_basis"][key] =~ said, key)
  end

  # User story (#725):
  # As the operating LLM agent,
  # I want the deposits and withdrawals over the API,
  # so that the savings I quote carry their basis, and what sets them apart
  # from the invested capital.
  #
  # Acceptance criteria:
  # - A month states its deposits and withdrawals, a year their totals and
  #   the net.
  # - A flow without a rate on its day is in no total; its account is named.
  # - The basis states the series, the window, the reference and the gaps, and
  #   which currency a flow is read in (ADR-0015).
  test "deposits and withdrawals are served by month, with what was left out and the basis" do
    world = base_world()
    deposit!(world, "1000.00", ~D[2026-01-10])
    book_cash!(world, "removal", "250.00", ~D[2026-02-03])

    pounds =
      add_depot(world.portfolio, currency: "GBP", depot_name: "GBP Depot", cash_name: "GBP Cash")

    deposit!(Map.merge(world, pounds), "80.00", ~D[2026-02-05], currency: "GBP")

    data = api_data("/api/v1/external_flows")

    assert data["base_currency"] == "EUR"
    assert data["excluded"] == %{"count" => 1, "accounts" => ["GBP Cash"]}
    assert [%{"year" => 2026} = year] = data["annual"]

    assert {year["deposits_total"], year["withdrawals_total"], year["net_total"]} ==
             {"1000", "250", "750"}

    assert year["months"]["1"] == %{"deposits" => "1000", "withdrawals" => "0", "net" => "1000"}
    assert year["months"]["2"] == %{"deposits" => "0", "withdrawals" => "250", "net" => "-250"}

    for {key, said} <- [
          {"series", "deposit and removal"},
          {"window", "full ledger history, grouped by booking date"},
          {"reference", "EUR hub"},
          {"gaps", "excluded from the totals and named"},
          {"excludes", "invested-capital"},
          {"currency", "cash account's currency"}
        ],
        do: assert(data["computation_basis"][key] =~ said, key)
  end

  # User story (#726, #1210):
  # As the operating LLM agent,
  # I want the fees and taxes over the API with each month's total,
  # so that I read a month's costs as one figure, and the basis says what it
  # counts.
  #
  # Acceptance criteria:
  # - A month and a year state their fees, their taxes and the total; a month
  #   without a cost reads 0.
  # - The basis says that a trade's legs are counted, not its gross, and what
  #   a total is made of.
  test "costs are served by month with their total and basis" do
    world = base_world()

    buy!(world, create_security!(name: "Charged ETF"),
      quantity: "10",
      price: "100",
      fees: "9.90",
      taxes: "2.10",
      date: ~D[2026-01-15]
    )

    data = api_data("/api/v1/costs")

    assert data["base_currency"] == "EUR"
    assert data["excluded"] == %{"count" => 0, "currencies" => []}
    assert [%{"year" => 2026} = year] = data["annual"]

    assert {year["fees_total"], year["taxes_total"], year["total"]} == {"9.9", "2.1", "12"}
    assert year["months"]["1"] == %{"fees" => "9.9", "taxes" => "2.1", "total" => "12"}
    assert year["months"]["2"] == %{"fees" => "0", "taxes" => "0", "total" => "0"}

    for {key, said} <- [
          {"series", "legs"},
          {"series", "gross"},
          {"gaps", "excluded"},
          {"totals", "fees plus its taxes"}
        ],
        do: assert(data["computation_basis"][key] =~ said, "#{key}: #{said}")
  end
end
