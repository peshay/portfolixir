defmodule PortfolixirWeb.Api.V1.LifecycleFreezeControllerTest do
  # PATCH of a field that is frozen once history hangs on it (ADR-0050 §11
  # first bullet and §16 invariant 15; risk tier: money and identity,
  # ADR-0036). What freezes a field is the domain's
  # (test/portfolixir/lifecycle/freeze_test.exs). The MCP tools
  # `portfolixir.cash_accounts.update` and `portfolixir.securities.update` call
  # these routes and say so in their descriptions
  # (mcp-server/test/tools-accounts.test.ts and tools-securities.test.ts).
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 2, create_security!: 1, portfolio!: 1, put_quote!: 3]

  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  alias Portfolixir.Catalog
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios

  # User story:
  # As the agent correcting an account or a security over the API,
  # I want a currency change on one with history refused with a field error that
  # counts what froze it,
  # so that I never re-denominate bookings or prices by accident and know why
  # the change did not land.
  #
  # Acceptance criteria:
  # - A new `currency_code` for a cash account a transaction or a depot
  #   references, or for a security with a transaction or a quote, answers 422;
  #   the currency stays and nothing is journaled.
  # - A new name beside the stored currency answers 200 and lands.
  # - A security with neither still changes its currency.
  test "a currency is refused once something is booked in it, a name is not" do
    world = base_world()
    booked = create_security!(name: "Booked ETF", ticker: "BKD")
    fresh = create_security!(name: "Fresh ETF", ticker: "FRSH")
    buy!(world, booked)
    put_quote!(booked, ~D[2026-01-02], "100")

    for {kind, routes, record, read, counted} <- [
          {"cash_account", "cash_accounts", world.cash, &Portfolios.get_cash_account/1,
           "1 securities account, 1 transaction"},
          {"security", "securities", booked, &Catalog.get_security/1, "1 quote, 1 transaction"}
        ] do
      patch = &api_request(:patch, "/api/v1/#{routes}/#{record.id}", %{kind => &1})

      assert %{"currency_code" => "USD"} |> patch.() |> json_response(422) == %{
               "errors" => %{"currency_code" => ["is frozen once referenced (#{counted})"]}
             }

      assert read.(record.id).currency_code == "EUR", kind

      assert Journal.list_entries(
               resource_type: kind,
               operation: :update,
               resource_id: "#{record.id}"
             ) == [],
             kind

      assert %{"data" => %{"name" => "Renamed", "currency_code" => "EUR"}} =
               %{"name" => "Renamed", "currency_code" => "eur"}
               |> patch.()
               |> json_response(200),
             kind

      assert read.(record.id).name == "Renamed", kind
    end

    body = %{"security" => %{"currency_code" => "USD"}}

    assert %{"data" => %{"currency_code" => "USD"}} =
             :patch |> api_request("/api/v1/securities/#{fresh.id}", body) |> json_response(200)
  end

  # User story:
  # As the maintainer of the composite keys that pin bookings to their portfolio,
  # I want the API never to move an account or a depot to another portfolio,
  # so that the binding of a referenced account holds on this path too — here
  # more strictly than the changeset's freeze, because the API never forwards
  # `portfolio_id` on an update at all (ADR-0024; ADR-0050 §14 puts moving
  # accounts between portfolios out of scope).
  test "a portfolio named in a PATCH moves nothing, the other fields land" do
    world = base_world()
    other = portfolio!("Other")

    for {kind, routes, record, read} <- [
          {"cash_account", "cash_accounts", world.cash, &Portfolios.get_cash_account/1},
          {"securities_account", "securities_accounts", world.depot,
           &Portfolios.get_securities_account/1}
        ] do
      body = %{kind => %{"portfolio_id" => other.id, "name" => "Moved?"}}
      path = "/api/v1/#{routes}/#{record.id}"
      assert :patch |> api_request(path, body) |> json_response(200), kind

      stored = read.(record.id)
      assert {kind, stored.portfolio_id, stored.name} == {kind, world.portfolio.id, "Moved?"}
    end
  end
end
