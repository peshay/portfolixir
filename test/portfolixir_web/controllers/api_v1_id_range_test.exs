defmodule PortfolixirWeb.ApiV1IdRangeTest do
  @moduledoc """
  The `/api/v1` error contract for ids (#840): an id a PostgreSQL `bigint`
  cannot hold is answered like any other malformed id — never a 500.

  `PortfolixirWeb.Api.V1.IdRangeGuard` refuses it in the pipeline, before a
  controller runs. So one key proves the guard on every route, read from the
  router, and one route proves it for every key.
  """
  use PortfolixirWeb.ConnCase, async: true
  @moduletag :sweep

  import Portfolixir.WorldFixtures, only: [create_security!: 0]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1]

  alias Plug.Conn.Query
  alias PortfolixirWeb.Api.V1.IdParam

  # The largest bigint, one past it, and the value the edge-case hunter used.
  @max_int8 "9223372036854775807"
  @past_int8 "9223372036854775808"
  @far "99999999999999999999"
  @far_number 99_999_999_999_999_999_999

  # Every key through which an id reaches a controller today.
  @id_keys ~w(id security_id portfolio_id securities_account_id cash_account_id
    counter_cash_account_id counter_securities_account_id classification_id
    category_id parent_id supersedes_id view_id view bucket_id plan_id
    running_balance_for)

  @id_list_keys ~w(security_ids bucket_ids)

  defp api_routes do
    PortfolixirWeb.Router
    |> Phoenix.Router.routes()
    |> Enum.filter(&String.starts_with?(&1.path, "/api/v1/"))
  end

  defp with_path_ids(route, id), do: Regex.replace(~r/:[a-z_]+/, route.path, id)

  # Dispatches and reports a raise as a result of its own, so one failing
  # route does not hide the rest of the table.
  defp request(verb, path, body \\ %{}) do
    api_conn()
    |> dispatch(@endpoint, verb, path, Jason.encode!(body))
    |> then(&{&1.status, Jason.decode!(&1.resp_body)})
  rescue
    exception -> {:raised, exception.__struct__}
  end

  describe "IdParam" do
    test "parses a positive id a bigint column can hold, as a string or an integer" do
      for {raw, parsed} <- [
            {"1", {:ok, 1}},
            {42, {:ok, 42}},
            {@max_int8, {:ok, 9_223_372_036_854_775_807}},
            # What no id column can hold.
            {@past_int8, :error},
            {@far, :error},
            {@far_number, :error},
            {"0", :error},
            {"-1", :error},
            {0, :error},
            {-1, :error},
            {"-#{@far}", :error},
            # What is no whole number.
            {"", :error},
            {"abc", :error},
            {"1.5", :error},
            {"1abc", :error},
            {nil, :error},
            {1.0, :error},
            {%{}, :error},
            {["1"], :error}
          ] do
        assert IdParam.parse(raw) == parsed, inspect(raw)
      end
    end

    test "a list parses whole or not at all" do
      assert IdParam.parse_list(["1", 2]) == {:ok, [1, 2]}
      assert IdParam.parse_list([]) == {:ok, []}
      assert IdParam.parse_list(["1", @far]) == :error
      assert IdParam.parse_list("1") == :error
    end
  end

  # User story (#840):
  # As the operator's agent,
  # I want an id no record can have answered like any unknown id,
  # so that a typo or a corrupted id never looks like a server fault.
  #
  # Acceptance criteria:
  # - Every /api/v1 route with a path id answers 404 with the JSON error
  #   envelope for an id past the bigint range, as it does for a malformed id.
  # - The largest bigint is still an ordinary id: it reaches the route, which
  #   answers it as it answers any unknown id (404, the 422 an empty body
  #   earns, or an idempotent delete's 200), never a 500.
  test "every route answers a path id past the bigint range with 404, never 500" do
    routes = Enum.filter(api_routes(), &(&1.path =~ "/:"))
    assert length(routes) > 100

    failures =
      for route <- routes,
          {id, statuses} <- [
            {@past_int8, [404]},
            {@far, [404]},
            {"-#{@far}", [404]},
            {"abc", [404]},
            {@max_int8, [200, 404, 422]}
          ],
          {status, body} = request(route.verb, with_path_ids(route, id)),
          status not in statuses or (status != 200 and not match?(%{"errors" => _}, body)),
          do: {route.verb, route.path, id, status, body}

    assert failures == []
  end

  # User story (#840):
  # As the operator's agent,
  # I want an out-of-range id in a query string or a request body refused as
  # a field error,
  # so that the filter or the reference I sent is named instead of the
  # server failing.
  #
  # Acceptance criteria:
  # - Every /api/v1 route answers 422 naming the key for an id past the bigint
  #   range in its query, and every write route for one in its body.
  # - So does each key that carries an id, as a string or as a number, in the
  #   query, at the top of the body, inside the body's attribute wrapper and
  #   in a list of rows; a list of ids is refused for one such member.
  # - The largest bigint is a filter like any other.
  test "every route refuses an id past the bigint range in its query and its body" do
    refused = {422, %{"errors" => %{"security_id" => ["is invalid"]}}}

    failures =
      for route <- api_routes(),
          path = with_path_ids(route, "1"),
          {place, path, body} <- [
            {:query, path <> "?security_id=" <> @far, %{}},
            {:body, path, %{"security_id" => @far_number}}
          ],
          # A GET's body is not read.
          {route.verb, place} != {:get, :body},
          answer = request(route.verb, path, body),
          answer != refused,
          do: {route.verb, route.path, place, answer}

    assert failures == []
  end

  test "every key that carries an id is refused past the bigint range, wherever it stands" do
    path = "/api/v1/transactions"

    # A key, the id as text and as a number.
    keys =
      Enum.map(@id_keys, &{&1, @far, @far_number}) ++
        Enum.map(@id_list_keys, &{&1, ["1", @far], [1, @far_number]})

    failures =
      for {key, text, number} <- keys,
          {place, answer} <- [
            {"query", request(:get, path <> "?" <> Query.encode(%{key => text}))},
            {"body", request(:post, path, %{key => number})},
            {"wrapper", request(:post, path, %{"transaction" => %{key => text}})},
            {"rows", request(:post, path, %{"rows" => [%{"name" => "A"}, %{key => number}]})}
          ],
          answer != {422, %{"errors" => %{key => ["is invalid"]}}},
          do: {key, place, answer}

    assert failures == []
    assert api_data(path <> "?security_id=" <> @max_int8) == []
  end

  # User story (#840):
  # As the operator's agent,
  # I want a text that merely looks like an id stored and searched as sent,
  # so that a provider's own long number is no refusal.
  #
  # Acceptance criteria:
  # - A key inside a security's free-form attributes, its `online_id` (the
  #   quote provider's identifier) and the journal's `resource_id` filter
  #   take a 20-digit value.
  test "a text that merely looks like an id is left alone" do
    security = create_security!()
    texts = %{"online_id" => @far, "attributes" => %{"provider_id" => @far}}

    assert {200, %{"data" => stored}} =
             request(:patch, "/api/v1/securities/#{security.id}", %{"security" => texts})

    assert Map.take(stored, ["online_id", "attributes"]) == texts
    assert api_data("/api/v1/journal?resource_id=" <> @far) == []
  end
end
