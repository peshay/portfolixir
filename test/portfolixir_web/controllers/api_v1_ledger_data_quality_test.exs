defmodule PortfolixirWeb.ApiV1LedgerDataQualityTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 1, buy!: 3, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  defp api_conn(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
  end

  defp transaction_count, do: Repo.aggregate(Transaction, :count)

  # User story (#1292):
  # As an API client (and the LLM I connect over MCP),
  # I want the stored split events that miss a positioned portfolio over the
  # API,
  # so that a portfolio whose lots a split scales while its holding stays
  # unscaled is visible without a console.
  #
  # Acceptance criteria:
  # - GET /api/v1/splits/incomplete lists each such event with the security,
  #   the date, the integer ratio parts, the booked rows' portfolios and
  #   transaction ids, and each missing portfolio with its quantity entering
  #   the date as a Decimal string.
  # - The response is self-describing (as_of, note, remedy) and the read
  #   writes nothing; without such an event the list is empty.
  test "GET /api/v1/splits/incomplete lists the event and the missing portfolio",
       %{conn: conn} do
    security = create_security!(name: "Split Gap Co", ticker: "SGC", asset_class: "equity")
    a = base_world(name: "Portfolio A", cash_name: "A Cash", depot_name: "A Depot")
    b = base_world(name: "Portfolio B", cash_name: "B Cash", depot_name: "B Depot")
    buy!(a, security, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(b, security, quantity: "7.5", price: "100", date: ~D[2026-01-02])

    {:ok, split_a} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        %{
          portfolio_id: a.portfolio.id,
          security_id: security.id,
          type: "split",
          date: ~D[2026-02-02],
          currency_code: "EUR",
          split_ratio_numerator: 2,
          split_ratio_denominator: 1
        },
        split_flow: true
      )

    before = transaction_count()

    data =
      conn
      |> api_conn()
      |> get("/api/v1/splits/incomplete")
      |> json_response(200)
      |> Map.fetch!("data")

    assert data["as_of"] =~ ~r/^\d{4}-\d{2}-\d{2}$/
    assert data["note"] =~ "FIFO lots"
    assert data["remedy"] =~ "POST /api/v1/splits"

    assert [event] = data["rows"]

    assert event == %{
             "security_id" => security.id,
             "security_name" => "Split Gap Co",
             "isin" => nil,
             "date" => "2026-02-02",
             "ratio_numerator" => 2,
             "ratio_denominator" => 1,
             "booked_portfolio_ids" => [a.portfolio.id],
             "transaction_ids" => [split_a.id],
             "missing_portfolios" => [
               %{
                 "portfolio_id" => b.portfolio.id,
                 "portfolio_name" => "Portfolio B",
                 "quantity_before" => "7.5"
               }
             ]
           }

    assert transaction_count() == before
  end

  test "GET /api/v1/splits/incomplete answers an empty list without such an event",
       %{conn: conn} do
    data =
      conn
      |> api_conn()
      |> get("/api/v1/splits/incomplete")
      |> json_response(200)
      |> Map.fetch!("data")

    assert data["rows"] == []
  end

  # User story (#1290):
  # As an API client (and the LLM I connect over MCP),
  # I want the stored cross-currency trades with a settlement rate and
  # neither amount over the API,
  # so that T-19's rows have an operator surface beside the console.
  #
  # Acceptance criteria:
  # - GET /api/v1/transactions/rate_only lists each such trade with its
  #   figures, the cash booked, the cash its rate implies and the
  #   difference, every financial figure a Decimal string, whatever the
  #   size of the gap.
  # - The response is self-describing (as_of, note, remedy) and the read
  #   writes nothing; GET /api/v1/transactions/:id still answers a booking.
  test "GET /api/v1/transactions/rate_only lists the stored rate-only trades", %{conn: conn} do
    world = base_world(name: "Rate World", cash_name: "EUR Cash", depot_name: "Rate Depot")
    usd = create_security!(name: "US Rate Co", ticker: "URC", currency: "USD")
    row = insert_rate_only!(world, usd, ~D[2026-04-01], "1.000004")
    before = transaction_count()

    data =
      conn
      |> api_conn()
      |> get("/api/v1/transactions/rate_only")
      |> json_response(200)
      |> Map.fetch!("data")

    assert data["as_of"] =~ ~r/^\d{4}-\d{2}-\d{2}$/
    assert data["note"] =~ "settlement rate"
    assert data["remedy"] =~ "PATCH /api/v1/transactions/:id"

    assert [listed] = data["rows"]

    assert listed == %{
             "id" => row.id,
             "portfolio_id" => world.portfolio.id,
             "security_id" => usd.id,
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

    assert transaction_count() == before

    assert conn
           |> api_conn()
           |> get("/api/v1/transactions/#{row.id}")
           |> json_response(200)
           |> get_in(["data", "id"]) == row.id
  end

  # User story (#1371; ADR-0053, amendment of 2026-11-02, point 4):
  # As an API client (and the LLM I connect over MCP),
  # I want the stored buys and sells whose cash misses quantity × price ±
  # fees and taxes by more than a cent over the API,
  # so that a row edited before the rule, whose cash balance and lot read
  # two costs, is visible and the operator can state its cash.
  #
  # Acceptance criteria:
  # - GET /api/v1/transactions/cash_mismatch lists each such row with its
  #   figures, stored_cash, derived_cash and difference, every financial
  #   figure a Decimal string, and the row's tolerance (0.01 plus 10 ×
  #   0.005, the price's own rounding).
  # - A row within a cent, a row without a stored cash and a cross-currency
  #   row priced in its security's currency (the settlement check's) are not
  #   listed.
  # - A row booked in its cash account's currency while its security has
  #   another one is listed with its settlement amount: its cash and its
  #   figures are in one currency (ADR-0053, second amendment of 2026-12-24,
  #   #1669). The example is the buy whose quantity was corrected from 10 to
  #   5 alone. The remedy names its settlement figures.
  # - The response is self-describing (as_of, note, remedy) and the read
  #   writes nothing.
  test "GET /api/v1/transactions/cash_mismatch lists the stored cash that misses its figures",
       %{conn: conn} do
    world = base_world(name: "Cash World", cash_name: "CW Cash", depot_name: "CW Depot")
    security = create_security!(name: "Cash Mismatch Co", ticker: "CMC", currency: "EUR")

    # #1371's example, its price edited to 81.00 before the rule: cash 806.00.
    edited = insert_trade!(world, security, ~D[2026-04-15], %{gross_amount: "806.00"})
    # Within a cent: 10 × 81.00 + 5.00 + 1.00 = 816.00, stored 816.01.
    _within = insert_trade!(world, security, ~D[2026-04-16], %{gross_amount: "816.01"})
    # No stored cash: the ledger books the figures.
    _derived = insert_trade!(world, security, ~D[2026-04-17], %{gross_amount: nil})
    # A USD security paid from the EUR account: booked in USD it is the
    # settlement check's row, booked in EUR this check's.
    usd = create_security!(name: "Cash Mismatch Inc.", ticker: "CMI", currency: "USD")
    settled = %{gross_amount: "806.00", settlement_amount: "800.00"}
    _in_dollars = insert_trade!(world, usd, ~D[2026-04-18], Map.put(settled, :currency, "USD"))

    halved =
      insert_trade!(world, usd, ~D[2026-04-19], %{
        gross_amount: "1818.18",
        settlement_amount: "1818.18",
        security_amount: "2000.00",
        quantity: "5",
        price: "181.818",
        costs: "0"
      })

    before = transaction_count()

    data =
      conn
      |> api_conn()
      |> get("/api/v1/transactions/cash_mismatch")
      |> json_response(200)
      |> Map.fetch!("data")

    assert data["as_of"] =~ ~r/^\d{4}-\d{2}-\d{2}$/
    assert data["note"] =~ "quantity × price"
    assert data["tolerance_rule"] =~ "half a unit of the price's last digit"

    assert data["remedy"] ==
             "State the cash in the booking form (Edit) or as gross_amount with PATCH " <>
               "/api/v1/transactions/:id: the amount settled, or the one the figures give. " <>
               "A trade that stores its settlement in two currencies states " <>
               "settlement_amount and security_amount with it. Nothing is changed " <>
               "automatically."

    assert data["rows"] == [
             %{
               "id" => edited.id,
               "portfolio_id" => world.portfolio.id,
               "security_id" => security.id,
               "security_name" => "Cash Mismatch Co",
               "cash_account_id" => world.cash.id,
               "date" => "2026-04-15",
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
             },
             %{
               "id" => halved.id,
               "portfolio_id" => world.portfolio.id,
               "security_id" => usd.id,
               "security_name" => "Cash Mismatch Inc.",
               "cash_account_id" => world.cash.id,
               "date" => "2026-04-19",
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

    assert transaction_count() == before
  end

  # User story (#1493; the security review of 2026-11-11, N-05):
  # As an API client (and the LLM I connect over MCP),
  # I want the cash-mismatch check to list a trade booked in one currency
  # whose cash misses its figures even when it carries a settlement amount,
  # so that a row an update stored past the stated-cash rule before Sprint
  # 35 is visible and the operator can state its cash.
  #
  # Acceptance criteria (Sprint 35 L1):
  # - A buy whose security, cash account and booking are all EUR, stored
  #   with gross_amount 806.00 and settlement_amount 800.00 against 10 ×
  #   81.00 + 5.00 + 1.00, is listed with stored_cash 806, derived_cash 816
  #   and difference -10.
  # - The read writes nothing: the row keeps its settlement amount.
  test "GET /api/v1/transactions/cash_mismatch lists a one-currency trade past the rule",
       %{conn: conn} do
    world = base_world(name: "Past Rule", cash_name: "PR Cash", depot_name: "PR Depot")
    security = create_security!(name: "Past Rule Co", ticker: "PRC", currency: "EUR")

    stored =
      insert_trade!(world, security, ~D[2026-04-15], %{
        gross_amount: "806.00",
        settlement_amount: "800.00"
      })

    data =
      conn
      |> api_conn()
      |> get("/api/v1/transactions/cash_mismatch")
      |> json_response(200)
      |> Map.fetch!("data")

    assert [listed] = data["rows"]
    assert listed["id"] == stored.id
    assert listed["currency_code"] == "EUR"

    assert {listed["stored_cash"], listed["derived_cash"], listed["difference"]} ==
             {"806", "816", "-10"}

    assert Decimal.equal?(Repo.get!(Transaction, stored.id).settlement_amount, Decimal.new("800"))
  end

  # A buy stored before ADR-0053's amendment of 2026-11-02 (an old edit),
  # inserted below the ledger the way the rate-only rows are.
  defp insert_trade!(world, security, date, money) do
    decimal = fn field, default ->
      with text when is_binary(text) <- Map.get(money, field, default), do: Decimal.new(text)
    end

    {:ok, row} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.insert!(%Transaction{
          portfolio_id: world.portfolio.id,
          securities_account_id: world.depot.id,
          cash_account_id: world.cash.id,
          security_id: security.id,
          type: "buy",
          date: date,
          quantity: decimal.(:quantity, "10"),
          price: decimal.(:price, "81.00"),
          fees: decimal.(:costs, "5.00"),
          taxes: decimal.(:costs, "1.00"),
          currency_code: Map.get(money, :currency, "EUR"),
          gross_amount: decimal.(:gross_amount, nil),
          settlement_amount: decimal.(:settlement_amount, nil),
          security_amount: decimal.(:security_amount, nil)
        })
      end)

    row
  end

  # A row stored before the guard refused the shape (H35), inserted below
  # the ledger the way the guard's own test stores one.
  defp insert_rate_only!(world, security, date, rate) do
    {:ok, row} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.insert!(%Transaction{
          portfolio_id: world.portfolio.id,
          securities_account_id: world.depot.id,
          cash_account_id: world.cash.id,
          security_id: security.id,
          type: "buy",
          date: date,
          quantity: Decimal.new("10"),
          price: Decimal.new("200.00"),
          fees: Decimal.new("4.90"),
          taxes: Decimal.new("0"),
          currency_code: "USD",
          settlement_fx_rate: Decimal.new(rate)
        })
      end)

    row
  end
end
