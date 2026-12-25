defmodule PortfolixirWeb.ApiV1PortfoliosTest do
  # The writes of a portfolio, which the views replaced and which keep working
  # (ADR-0024), and the accounts made without naming one.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 0]

  import PortfolixirWeb.ConnCase,
    only: [api_conn: 0, api_refused!: 3, api_request: 3]

  alias Portfolixir.Portfolios

  defp created!(path, body),
    do: :post |> api_request(path, body) |> json_response(201) |> Map.fetch!("data")

  # User story (ADR-0024 modification 1):
  # As an API/MCP consumer still writing portfolios,
  # I want portfolio write endpoints to keep working but signal deprecation,
  # so that automation learns to move to buckets/views before the records are
  # merged away, while nothing breaks in phase 1.
  #
  # Acceptance criteria:
  # - POST /api/v1/portfolios still creates (201) and carries
  #   `Deprecation: true`.
  # - PATCH /api/v1/portfolios/:id still updates (200) and carries
  #   `Deprecation: true`.
  # - Read endpoints (GET /api/v1/portfolios) carry no deprecation header.
  test "portfolio write endpoints keep working and signal deprecation" do
    create =
      api_request(:post, "/api/v1/portfolios", %{
        "portfolio" => %{"name" => "Compat", "base_currency_code" => "EUR"}
      })

    assert %{"data" => %{"id" => id}} = json_response(create, 201)
    assert get_resp_header(create, "deprecation") == ["true"]

    update =
      api_request(:patch, "/api/v1/portfolios/#{id}", %{
        "portfolio" => %{"name" => "Compat Renamed"}
      })

    assert %{"data" => %{"name" => "Compat Renamed"}} = json_response(update, 200)
    assert get_resp_header(update, "deprecation") == ["true"]

    index = get(api_conn(), "/api/v1/portfolios")
    assert json_response(index, 200)
    assert get_resp_header(index, "deprecation") == []
  end

  # User story (ADR-0024):
  # As an API/MCP consumer creating bookkeeping entities,
  # I want cash accounts and depots to be creatable without naming a
  # portfolio,
  # so that the internal compatibility record never forces a grouping
  # decision on clients either.
  #
  # Acceptance criteria:
  # - POST /api/v1/cash_accounts without portfolio_id binds the account to
  #   the deterministic internal default portfolio.
  # - POST /api/v1/securities_accounts without portfolio_id does the same.
  # - An explicit portfolio_id keeps winning (compatibility).
  test "cash accounts and depots are creatable without a portfolio id" do
    cash =
      created!("/api/v1/cash_accounts", %{
        "cash_account" => %{"name" => "Cash EUR", "currency_code" => "EUR"}
      })

    default = Portfolios.get_cash_account(cash["id"]).portfolio_id
    assert Portfolios.get_portfolio(default).name == "Default"

    depot =
      created!("/api/v1/securities_accounts", %{
        "securities_account" => %{"name" => "Depot", "cash_account_id" => cash["id"]}
      })

    assert Portfolios.get_securities_account(depot["id"]).portfolio_id == default

    # Explicit binding still wins for compatibility clients.
    %{portfolio: explicit} = base_world()

    bound =
      created!("/api/v1/cash_accounts", %{
        "cash_account" => %{
          "portfolio_id" => explicit.id,
          "name" => "Bound Cash",
          "currency_code" => "EUR"
        }
      })

    assert Portfolios.get_cash_account(bound["id"]).portfolio_id == explicit.id
  end

  # User story:
  # As a local portfolio maintainer steering a cash quote (issue #335),
  # I want to set a portfolio's cash target weight through the API,
  # so that non-browser clients and the MCP companion can manage the SOLL cash
  # share like the UI.
  #
  # Acceptance criteria:
  # - PATCH /api/v1/portfolios/:portfolio_id with a valid cash_target_weight in
  #   [0, 1] returns 200 and the stored value as a decimal string.
  # - An out-of-range or a non-numeric cash_target_weight returns 422 with a
  #   field error.
  # - An unknown and a non-numeric portfolio id return the normal 404 JSON.
  test "patches a portfolio's cash target weight and reports errors" do
    %{portfolio: %{id: id}} = base_world()
    path = &"/api/v1/portfolios/#{&1}"
    weighing = &%{"portfolio" => %{"cash_target_weight" => &1}}

    assert %{"data" => %{"id" => ^id, "cash_target_weight" => "0.05"}} =
             :patch |> api_request(path.(id), weighing.("0.05")) |> json_response(200)

    for weight <- ["2", "not-a-number"] do
      errors = api_refused!(:patch, path.(id), weighing.(weight))
      assert {weight, Map.keys(errors)} == {weight, ["cash_target_weight"]}
    end

    for unknown <- ["999999", "not-an-id"] do
      conn = api_request(:patch, path.(unknown), weighing.("0.05"))
      assert json_response(conn, 404) == %{"errors" => %{"detail" => "not found"}}, unknown
    end
  end
end
