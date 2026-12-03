defmodule PortfolixirWeb.ApiV1CrossCurrencyTransferTest do
  # Risk-tier (ADR-0036, money): the security review of 2026-11-11, N-02
  # (#1490), over the agent's path. Every figure is synthetic and exact.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 1]

  alias Portfolixir.Actor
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
end
