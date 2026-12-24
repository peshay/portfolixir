defmodule PortfolixirWeb.ApiAuthPlugTest do
  # The bearer token in front of the JSON API. What a wrong one costs the
  # address it came from stands in api_auth_throttle_test.exs, the names of
  # several tokens in api_v1_named_principals_test.exs.
  use PortfolixirWeb.ConnCase, async: true
  @moduletag :sweep

  import PortfolixirWeb.ConnCase, only: [api_conn: 2]

  alias Portfolixir.Auth.Throttle

  # User story:
  # As a local portfolio maintainer,
  # I want the local API to require a configured bearer token,
  # so that portfolio data is not exposed by accident when API and MCP access
  # are enabled.
  #
  # Acceptance criteria:
  # - Missing or invalid credentials return 401 JSON.
  # - A valid bearer token can access API resources.
  # - No route under /api/v1 answers without a token, a later one included:
  #   the routes are read from the router.
  test "a read takes the configured token alone" do
    conn = from(255)

    for {name, header} <- [
          {"no token", nil},
          {"another token", "Bearer wrong"},
          {"the token of another length", "Bearer test-api-token-and-more"},
          {"an empty token", "Bearer "},
          {"the token under another scheme", "Basic test-api-token"}
        ] do
      conn = if header, do: put_req_header(conn, "authorization", header), else: conn
      refused = conn |> get("/api/v1/securities") |> json_response(401)
      assert {name, refused["errors"]["detail"]} == {name, "unauthorized"}
    end

    assert conn |> api_conn("test-api-token") |> get("/api/v1/securities") |> json_response(200) ==
             %{"data" => [], "limit" => 5000, "truncated" => false}
  end

  test "no route of the API answers without a token" do
    routes = Enum.filter(PortfolixirWeb.Router.__routes__(), &(&1.path =~ ~r{^/api(/|$)}))
    assert length(routes) > 150

    # A refused request counts against its address: no address asks more often
    # than it may be refused before it is locked.
    answers =
      for {group, number} <- Enum.with_index(Enum.chunk_every(routes, Throttle.max_failures())),
          conn = from(number),
          route <- group do
        answer = dispatch(conn, @endpoint, route.verb, route.path)
        {route.verb, route.path, answer.status}
      end

    assert Enum.reject(answers, &match?({_verb, _path, 401}, &1)) == []
  end

  # A request from an address of this module, without a refusal against it yet.
  defp from(number) do
    address = {10, 78, 0, number}
    Throttle.success(:api, Throttle.source_key(address))
    %{build_conn() | remote_ip: address}
  end
end
