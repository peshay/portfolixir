defmodule PortfolixirWeb.ApiV1CashBalanceTest do
  use PortfolixirWeb.ConnCase

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 3]

  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want to set a cash account's balance with a single call,
  # so that external cash stays current without booking every movement.
  #
  # Acceptance criteria:
  # - POST /cash_accounts/:id/balance records a balance_adjustment snapshot.
  # - The cash account listing then reflects the snapshot balance.
  test "sets a cash balance snapshot and reflects it in the account balance" do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "P",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Giro",
        currency_code: "EUR"
      })

    created =
      api_request(:post, "/api/v1/cash_accounts/#{cash.id}/balance", %{
        "date" => "2026-06-01",
        "amount" => "4250"
      })
      |> json_response(201)
      |> Map.fetch!("data")

    assert created["type"] == "balance_adjustment"
    assert created["cash_account_id"] == cash.id
    assert created["gross_amount"] == "4250"

    assert [account] = api_data("/api/v1/cash_accounts")
    assert account["id"] == cash.id
    assert account["balance"] == "4250"
  end

  test "returns 404 for an unknown cash account" do
    response =
      api_request(:post, "/api/v1/cash_accounts/999999/balance", %{
        "date" => "2026-06-01",
        "amount" => "1"
      })
      |> json_response(404)

    assert response == %{"errors" => %{"detail" => "not found"}}
  end

  # User story:
  # As an API client whose balance call is refused,
  # I want the refusal to name the field I send,
  # so that I correct that field instead of adding one the call does not read.
  #
  # Acceptance criteria:
  # - A balance call whose amount is missing, null, empty, sent under another
  #   name, no decimal, or longer than 14 digits before the decimal point
  #   answers 422 with errors.amount and no other key, never gross_amount,
  #   the booking's field the call does not take.
  # - A refused date is named under its own name, beside the amount or alone.
  # - Nothing is booked.
  test "a refused balance names amount, the field the call takes" do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "P",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Giro",
        currency_code: "EUR"
      })

    path = "/api/v1/cash_accounts/#{cash.id}/balance"
    blank = ["can't be blank"]
    invalid = ["is invalid"]
    too_long = ["must have at most 14 digits before the decimal point"]

    refused = [
      {"missing", %{}, blank},
      {"null", %{"amount" => nil}, blank},
      {"empty", %{"amount" => ""}, blank},
      {"under the booking's name", %{"gross_amount" => "4250.00"}, blank},
      {"no decimal", %{"amount" => "abc"}, invalid},
      {"15 digits", %{"amount" => "123456789012345"}, too_long},
      {"15 digits, overdrawn", %{"amount" => "-123456789012345.00"}, too_long}
    ]

    for {shape, body, messages} <- refused do
      answer =
        api_request(:post, path, Map.put(body, "date", "2026-06-01"))
        |> json_response(422)

      assert {shape, answer} == {shape, %{"errors" => %{"amount" => messages}}}
    end

    assert %{"errors" => errors} =
             api_request(:post, path, %{"date" => "2026-06", "amount" => "abc"})
             |> json_response(422)

    assert errors["amount"] == invalid
    assert Enum.sort(Map.keys(errors)) == ["amount", "date"]

    assert %{"errors" => alone} =
             api_request(:post, path, %{"date" => "2026-06", "amount" => "4250.00"})
             |> json_response(422)

    assert Map.keys(alone) == ["date"]

    assert Repo.aggregate(Transaction, :count) == 0
  end
end
