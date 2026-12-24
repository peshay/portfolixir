defmodule PortfolixirWeb.ApiV1CashBalanceTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quote!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 3]

  alias Portfolixir.Actor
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

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want to read and set a cash account's liquidity_role,
  # so that an overdraft/Lombard or a business reserve stays visible without
  # reporting fake deployable cash.
  #
  # Acceptance criteria:
  # - Cash account responses carry liquidity_role (default free_cash).
  # - POST and PATCH /api/v1/cash_accounts accept liquidity_role.
  # - An unknown liquidity_role is rejected with 422.
  # - The valuation lists each account with its liquidity_role and a deployable
  #   flag, and computes cash_quote over deployable cash only: beside
  #   total_with_cash it carries counting_cash, the cash that enters the
  #   quote, each a Decimal string.
  test "liquidity_role is readable, settable, validated; reserves leave the quote" do
    portfolio = base_world().portfolio

    create = fn attrs ->
      attrs = Map.merge(%{"portfolio_id" => portfolio.id, "currency_code" => "EUR"}, attrs)
      api_request(:post, "/api/v1/cash_accounts", %{"cash_account" => attrs})
    end

    free = json_response(create.(%{"name" => "Giro"}), 201)["data"]
    assert free["liquidity_role"] == "free_cash"

    reserve =
      json_response(create.(%{"name" => "Business", "liquidity_role" => "reserve"}), 201)["data"]

    assert reserve["liquidity_role"] == "reserve"
    path = "/api/v1/cash_accounts/#{reserve["id"]}"
    set = &api_request(:patch, path, %{"cash_account" => %{"liquidity_role" => &1}})

    for {verb, answer} <- [
          create: create.(%{"name" => "Bogus", "liquidity_role" => "nonsense"}),
          update: set.("nope")
        ] do
      assert {verb, json_response(answer, 422)["errors"]} ==
               {verb, %{"liquidity_role" => ["is invalid"]}}
    end

    for role <- ["free_cash", "reserve"] do
      assert json_response(set.(role), 200)["data"]["liquidity_role"] == role
      assert api_data(path)["liquidity_role"] == role
    end

    # Valuation: 800 invested + 200 deployable cash + 500 excluded reserve.
    {:ok, depot} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: free["id"],
        name: "Giro Depot"
      })

    world = %{portfolio: portfolio, depot: depot, cash: %{id: free["id"]}}
    security = create_security!(name: "Core Equity", ticker: "CORE", asset_class: "equity")
    deposit!(world, "1000", ~D[2026-01-01])
    buy!(world, security, quantity: "10", price: "80")
    deposit!(%{world | cash: %{id: reserve["id"]}}, "500", ~D[2026-01-03])
    put_quote!(security, ~D[2026-06-01], "80")

    data = api_data("/api/v1/portfolios/#{portfolio.id}/valuation")

    assert %{
             "total_cash" => "700",
             "total_with_cash" => "1500",
             "counting_cash" => "200",
             "cash_quote" => "0.2"
           } = data

    by_id = Map.new(data["cash_balances"], &{&1["cash_account_id"], &1})

    assert %{"liquidity_role" => "reserve", "deployable" => false, "balance" => "500"} =
             by_id[reserve["id"]]

    assert %{"liquidity_role" => "free_cash", "deployable" => true} = by_id[free["id"]]
  end
end
