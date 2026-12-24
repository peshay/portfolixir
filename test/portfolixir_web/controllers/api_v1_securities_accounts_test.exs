defmodule PortfolixirWeb.ApiV1SecuritiesAccountsTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [add_depot: 2, base_world: 1]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_request: 2, api_request: 3]

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want full CRUD over securities accounts (depots) with clear errors,
  # so that I can manage where holdings live entirely through the JSON API.
  #
  # Acceptance criteria:
  # - GET lists depots and GET /:id returns one.
  # - POST creates a depot (201) and rejects invalid attrs (422).
  # - PATCH updates a depot, never moves it to another portfolio, and rejects
  #   invalid attrs (422).
  # - DELETE removes an unreferenced depot (204). A referenced one is refused
  #   in test/portfolixir_web/controllers/api/v1/lifecycle_delete_controller_test.exs.
  # - An unknown or non-numeric id returns 404 on GET, PATCH and DELETE.

  test "lists and shows securities accounts" do
    %{depot: depot} = base_world(name: "Depots")

    assert Enum.any?(api_data("/api/v1/securities_accounts"), &(&1["id"] == depot.id))

    shown = api_data("/api/v1/securities_accounts/#{depot.id}")
    assert shown["id"] == depot.id
    assert shown["name"] == "Main Depot"
  end

  test "creates a depot and rejects invalid attributes" do
    %{portfolio: portfolio, cash: cash} = base_world(name: "Create")

    created =
      api_request(:post, "/api/v1/securities_accounts", %{
        "securities_account" => %{
          "portfolio_id" => portfolio.id,
          "cash_account_id" => cash.id,
          "name" => "Second Depot"
        }
      })

    assert %{"data" => data} = json_response(created, 201)
    assert data["name"] == "Second Depot"
    assert data["portfolio_id"] == portfolio.id

    rejected =
      api_request(:post, "/api/v1/securities_accounts", %{"securities_account" => %{"name" => ""}})

    assert %{"errors" => %{"name" => [_ | _]}} = json_response(rejected, 422)
  end

  test "updates a depot without moving it to another portfolio, and rejects invalid attributes" do
    %{portfolio: portfolio, depot: depot} = base_world(name: "Update")
    path = "/api/v1/securities_accounts/#{depot.id}"

    updated =
      api_request(:patch, path, %{
        "securities_account" => %{"name" => "Renamed Depot", "portfolio_id" => 999_999}
      })

    assert %{"data" => data} = json_response(updated, 200)
    assert data["name"] == "Renamed Depot"
    # portfolio_id is dropped from the update, so the depot stays put.
    assert data["portfolio_id"] == portfolio.id

    rejected = api_request(:patch, path, %{"securities_account" => %{"name" => ""}})
    assert %{"errors" => %{"name" => [_ | _]}} = json_response(rejected, 422)
    assert api_data(path)["name"] == "Renamed Depot"
  end

  test "deletes an unreferenced depot" do
    %{portfolio: portfolio} = base_world(name: "Delete")
    %{depot: spare} = add_depot(portfolio, cash_name: "Spare Cash", depot_name: "Spare Depot")
    path = "/api/v1/securities_accounts/#{spare.id}"

    assert :delete |> api_request(path) |> response(204)
    assert api_conn() |> get(path) |> json_response(404)
  end

  test "an unknown or non-numeric id is a 404 on every route of one depot" do
    rename = %{"securities_account" => %{"name" => "x"}}

    for id <- ["999999999", "not-a-number"] do
      path = "/api/v1/securities_accounts/#{id}"

      for {verb, answer} <- [
            get: get(api_conn(), path),
            patch: api_request(:patch, path, rename),
            delete: api_request(:delete, path)
          ] do
        assert {verb, id, json_response(answer, 404)} ==
                 {verb, id, %{"errors" => %{"detail" => "not found"}}}
      end
    end
  end
end
