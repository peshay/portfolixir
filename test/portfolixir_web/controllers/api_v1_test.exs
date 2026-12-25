defmodule PortfolixirWeb.ApiV1Test do
  # What every client of the API meets first: the bearer token, the first
  # portfolio, and a security created, changed and deleted. Each route's own
  # rules are in the file named after it.
  use PortfolixirWeb.ConnCase, async: true
  @moduletag :sweep

  import PortfolixirWeb.ConnCase,
    only: [api_conn: 0, api_data: 1, api_errors: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Auth.Throttle
  alias Portfolixir.Catalog

  # The data of a record that must be created.
  defp created(path, body),
    do: :post |> api_request(path, body) |> json_response(201) |> Map.fetch!("data")

  # Every route of the API, with a number for each id, and the address its
  # request comes from. A refused request counts against its address, which is
  # locked past max_failures/0 of them: no address asks more often.
  defp routes_and_sources do
    PortfolixirWeb.Router
    |> Phoenix.Router.routes()
    |> Enum.filter(&String.starts_with?(&1.path, "/api"))
    |> Enum.map(&{&1.verb, Regex.replace(~r/:[a-z_]+/, &1.path, "1")})
    |> Enum.with_index(&{&1, {203, 0, 113, div(&2, Throttle.max_failures())}})
  end

  # A request with `headers` and nothing else a client of the API sends.
  defp asked({verb, path}, source, headers \\ []) do
    conn = %{build_conn() | remote_ip: source, req_headers: headers}
    answer = dispatch(conn, @endpoint, verb, path)
    {answer.status, answer.resp_body}
  end

  # User story (FR-28, ADR-0017; #1356):
  # As a local portfolio maintainer,
  # I want every API route closed to a request without the configured token,
  # and the refusal to name the token it takes,
  # so that no portfolio data is exposed by accident, and an agent that sent
  # the MCP companion's token fixes it instead of retrying into the lockout.
  #
  # Acceptance criteria:
  # - Every route under /api, read from the router, answers 401 without a
  #   token, before it looks at the request.
  # - A wrong token is the same 401: "unauthorized", and in expected_token
  #   PORTFOLIXIR_API_TOKEN, PORTFOLIXIR_API_TOKENS and that the companion's
  #   PORTFOLIXIR_MCP_TOKEN is not accepted. Nothing sent is echoed.
  # - The configured token reads the list.
  test "every route refuses a request without the token and names the one it takes" do
    asked_from = routes_and_sources()
    assert length(asked_from) > 200
    wrong = {198, 51, 100, 1}
    sources = [wrong | Enum.map(asked_from, &elem(&1, 1))]

    on_exit(fn -> for ip <- sources, do: Throttle.success(:api, Throttle.source_key(ip)) end)

    sent = "companion-token-qqqqqqqq"
    list = {:get, "/api/v1/securities"}
    {status, refusal} = asked(list, wrong, [{"authorization", "Bearer " <> sent}])
    assert status == 401

    assert %{"errors" => %{"detail" => "unauthorized", "expected_token" => named} = errors} =
             Jason.decode!(refusal)

    assert map_size(errors) == 2

    for part <- [
          "PORTFOLIXIR_API_TOKEN,",
          "PORTFOLIXIR_API_TOKENS",
          "PORTFOLIXIR_MCP_TOKEN is not accepted"
        ],
        do: assert(named =~ part, part)

    for part <- ["companion-token", "qqqq"], do: refute(refusal =~ part, part)

    open =
      for {route, source} <- asked_from,
          answer = asked(route, source),
          answer != {401, refusal},
          do: {route, answer}

    assert open == []

    assert api_conn() |> get("/api/v1/securities") |> json_response(200) ==
             %{"data" => [], "limit" => 5000, "truncated" => false}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the manual portfolio workflow available through JSON API calls,
  # so that non-browser clients and the MCP companion can perform the same
  # local actions as the UI.
  #
  # Acceptance criteria:
  # - The API can create securities, one portfolio, linked cash/depot accounts,
  #   and manual buy/sell transactions.
  # - Decimal values are accepted and returned as strings, not floats.
  # - Holdings are derived from the recorded transactions.
  test "creates the manual portfolio workflow and returns decimal strings" do
    security =
      created("/api/v1/securities", %{
        "security" => %{
          "name" => "Synthetic Global ETF",
          "ticker_symbol" => "SYN",
          "currency_code" => "EUR",
          "asset_class" => "equity",
          "provider" => "manual"
        }
      })

    assert security["ticker_symbol"] == "SYN"

    portfolio =
      created("/api/v1/portfolios", %{
        "portfolio" => %{"name" => "Local Portfolio", "base_currency_code" => "EUR"}
      })

    cash =
      created("/api/v1/cash_accounts", %{
        "cash_account" => %{
          "portfolio_id" => portfolio["id"],
          "name" => "Cash EUR",
          "currency_code" => "EUR"
        }
      })

    depot =
      created("/api/v1/securities_accounts", %{
        "securities_account" => %{
          "portfolio_id" => portfolio["id"],
          "cash_account_id" => cash["id"],
          "name" => "Depot"
        }
      })

    booked = %{
      "portfolio_id" => portfolio["id"],
      "securities_account_id" => depot["id"],
      "security_id" => security["id"]
    }

    figures = %{
      "type" => "buy",
      "date" => "2026-05-15",
      "quantity" => "3.25",
      "price" => "101.23",
      "fees" => "1.50",
      "taxes" => "0",
      "currency_code" => "EUR"
    }

    assert %{"quantity" => "3.25", "price" => "101.23", "fees" => "1.5", "taxes" => "0"} =
             created("/api/v1/transactions", %{"transaction" => Map.merge(booked, figures)})

    assert [%{"quantity" => "3.25"} = holding] =
             api_data("/api/v1/portfolios/#{portfolio["id"]}/holdings")

    assert Map.take(holding, Map.keys(booked)) == booked
  end

  # User story:
  # As a local portfolio maintainer using API clients,
  # I want updates, deletes, and validation errors to be predictable,
  # so that clients can recover without scraping HTML or stack traces.
  #
  # Acceptance criteria:
  # - PATCH updates an existing security and DELETE removes it.
  # - Validation errors are returned as structured JSON field errors.
  # - Invalid external action inputs are rejected without creating atoms.
  test "updates deletes and reports structured validation errors" do
    old = %{"name" => "Old Name", "currency_code" => "EUR", "provider" => "manual"}
    %{"id" => id} = created("/api/v1/securities", %{"security" => old})

    changed = %{"security" => %{"name" => "New Name", "ticker_symbol" => "new"}}

    assert %{"data" => %{"name" => "New Name", "ticker_symbol" => "NEW"}} =
             :patch |> api_request("/api/v1/securities/#{id}", changed) |> json_response(200)

    assert %{"errors" => %{"currency_code" => [_], "name" => [_]}} =
             :post
             |> api_request("/api/v1/securities", %{"security" => %{"name" => ""}})
             |> json_response(422)

    assert api_errors("/api/v1/securities/search?query=arbolia&type=__bad__") ==
             %{"type" => ["is invalid"]}

    assert api_errors("/api/v1/securities?sort=__bad__") == %{"sort" => ["is invalid"]}

    assert :delete |> api_request("/api/v1/securities/#{id}") |> response(204) == ""
    assert Catalog.get_security(id) == nil
  end
end
