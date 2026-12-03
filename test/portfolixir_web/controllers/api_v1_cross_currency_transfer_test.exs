defmodule PortfolixirWeb.ApiV1CrossCurrencyTransferTest do
  # Risk-tier (ADR-0036, money): the security review of 2026-11-11, N-02
  # (#1490), over the agent's path. Every figure is synthetic and exact.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger.CrossCurrencyTransfers
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  defp api_conn(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("content-type", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
  end

  setup do
    world = base_world(name: "Transfer API", cash_name: "Euro Cash", depot_name: "TA Depot")

    {:ok, dollars} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Dollar Cash",
        currency_code: "USD"
      })

    %{world: world, dollars: dollars}
  end

  # User story (#1490, N-02):
  # As an API client (and the LLM I connect over MCP),
  # I want a cash transfer between two currencies answered with a 422 that
  # names the sending account,
  # so that I learn the rule from the refusal and never store a transfer
  # whose one amount the ledger moves in two currencies.
  #
  # Acceptance criteria:
  # - POST /api/v1/transactions with a cash_transfer of 100.00 EUR from the
  #   USD account to the EUR account and a settlement_fx_rate of 1.1
  #   answers 422 with errors.cash_account_id naming both currencies, and
  #   stores nothing.
  test "POST /api/v1/transactions refuses a transfer across two currencies, a rate or not",
       %{conn: conn, world: world, dollars: dollars} do
    before = Repo.aggregate(Transaction, :count)

    body = %{
      "portfolio_id" => world.portfolio.id,
      "type" => "cash_transfer",
      "date" => "2026-03-02",
      "cash_account_id" => dollars.id,
      "counter_cash_account_id" => world.cash.id,
      "gross_amount" => "100.00",
      "currency_code" => "EUR",
      "settlement_fx_rate" => "1.1"
    }

    conn =
      conn |> api_conn() |> post("/api/v1/transactions", Jason.encode!(%{"transaction" => body}))

    assert %{"errors" => errors} = json_response(conn, 422)

    assert errors["cash_account_id"] == [
             "holds USD and the receiving account EUR: a cash transfer moves one amount " <>
               "between two accounts of one currency"
           ]

    assert Repo.aggregate(Transaction, :count) == before
  end

  # User story (#1490, N-02):
  # As an API client (and the LLM I connect over MCP),
  # I want the stored cash transfers between two currencies over the API,
  # so that a transfer booked before the refusal is visible without a
  # console, with both accounts and the remedy, and is corrected by the
  # operator, never rewritten.
  #
  # Acceptance criteria:
  # - GET /api/v1/transactions/cross_currency_transfer lists the stored
  #   transfer from the USD account to the EUR account with its figures as
  #   Decimal strings and both accounts with their names and currencies;
  #   the response is self-describing (as_of, note, remedy) and the read
  #   writes nothing.
  # - A transfer between two accounts of one currency is not listed.
  test "GET /api/v1/transactions/cross_currency_transfer lists the stored transfer",
       %{conn: conn, world: world, dollars: dollars} do
    stored = insert_cross_currency_transfer!(world, dollars, world.cash)
    before = Repo.aggregate(Transaction, :count)

    %{"data" => data} =
      conn
      |> api_conn()
      |> get("/api/v1/transactions/cross_currency_transfer")
      |> json_response(200)

    assert data["as_of"] == Date.to_iso8601(Portfolixir.Clock.today())
    assert data["note"] =~ "two currencies"
    assert data["remedy"] =~ "DELETE /api/v1/transactions/:id"

    assert data["rows"] == [
             %{
               "id" => stored.id,
               "portfolio_id" => world.portfolio.id,
               "date" => "2026-03-02",
               "currency_code" => "EUR",
               "gross_amount" => "100",
               "settlement_fx_rate" => "1.1",
               "settlement_amount" => nil,
               "cash_account_id" => dollars.id,
               "cash_account_name" => "Dollar Cash",
               "cash_account_currency_code" => "USD",
               "counter_cash_account_id" => world.cash.id,
               "counter_cash_account_name" => "Euro Cash",
               "counter_cash_account_currency_code" => "EUR"
             }
           ]

    assert Repo.aggregate(Transaction, :count) == before
  end

  # User story (Sprint 33 closing act, the UAT persona; #1490):
  # As the operator's agent correcting a stored transfer across two
  # currencies,
  # I want the row to carry the stored settlement_amount beside the rate,
  # so that the remedy's removal and deposit can name the cash the
  # operator most likely meant to move.
  #
  # Acceptance criteria:
  # - A transfer stored with gross_amount 100.00 EUR, a settlement_fx_rate
  #   of 1.1 and a settlement_amount of 110.00: the row's settlement_amount
  #   is the Decimal string "110"; the domain row carries
  #   Decimal 110.00.
  # - A transfer stored without one answers null (the test above).
  test "a stored transfer's settlement_amount is in its row",
       %{conn: conn, world: world, dollars: dollars} do
    stored = insert_cross_currency_transfer!(world, dollars, world.cash, Decimal.new("110.00"))

    assert [%{id: id, settlement_amount: amount}] =
             CrossCurrencyTransfers.report().rows

    assert id == stored.id
    assert Decimal.equal?(amount, Decimal.new("110.00"))

    %{"data" => %{"rows" => [row]}} =
      conn
      |> api_conn()
      |> get("/api/v1/transactions/cross_currency_transfer")
      |> json_response(200)

    assert row["id"] == stored.id
    assert row["settlement_amount"] == "110"
    assert row["settlement_fx_rate"] == "1.1"
  end

  # A transfer stored before the refusal, inserted below the ledger the way
  # the other checks' tests store a pre-guard row.
  defp insert_cross_currency_transfer!(world, from, to, settlement_amount \\ nil) do
    {:ok, row} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.insert!(%Transaction{
          portfolio_id: world.portfolio.id,
          type: "cash_transfer",
          date: ~D[2026-03-02],
          cash_account_id: from.id,
          counter_cash_account_id: to.id,
          gross_amount: Decimal.new("100.00"),
          currency_code: "EUR",
          settlement_fx_rate: Decimal.new("1.1"),
          settlement_amount: settlement_amount
        })
      end)

    row
  end
end
