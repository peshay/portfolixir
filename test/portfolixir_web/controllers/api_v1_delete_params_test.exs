defmodule PortfolixirWeb.ApiV1DeleteParamsTest do
  @moduledoc """
  Every `DELETE /api/v1/...` answers 422 for a query or body parameter it
  does not take, naming it (N-07; Sprint 25 retrospective, carry-forward 2):
  a parameter of a delete is honoured or refused, never dropped.

  The routes are read from the router rather than written out, so a DELETE
  route added later is swept by the same assertions without anyone having to
  remember to list it.
  """
  use PortfolixirWeb.ConnCase, async: true
  @moduletag :sweep

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]
  import Portfolixir.WorldFixtures, only: [base_world: 1, bucket!: 1, holding_world!: 0]
  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Buckets

  @no_parameters "is unknown: this request takes no parameters"

  # User story (security review 2026-11, N-07; decision D-4):
  # As an agent that asks a delete a question before it deletes,
  # I want every DELETE route to refuse a parameter it does not take,
  # so that a safety parameter is honoured or refused and never ignored.
  #
  # Acceptance criteria:
  # - Every DELETE route under /api/v1 answers 422 for a query key and for a
  #   JSON body key it does not take, naming the key, and deletes nothing.
  # - `dry_run` is taken by the routes that offer a dry run and refused by
  #   every other DELETE route, in the query and in the body.
  # - The parameters a DELETE route takes are declared on the route in the
  #   router; the routes that declare any are pinned here.
  # - A declared parameter still reaches its action, and no other method is
  #   touched.
  test "every DELETE route refuses a parameter it does not take, in the query and in the body" do
    routes = delete_routes()
    assert length(routes) >= 27, "the router lists only #{length(routes)} DELETE routes"

    for route <- routes do
      path = concrete(route.path)
      dry_run? = "dry_run" in takes(route)

      refused =
        [
          {"dryRun", path <> "?dryRun=true", %{}},
          {"confirm", path, %{"confirm" => false}}
        ] ++
          if dry_run?,
            do: [],
            else: [
              {"dry_run", path <> "?dry_run=true", %{}},
              {"dry_run", path, %{"dry_run" => true}}
            ]

      for {key, url, body} <- refused do
        conn = api_request(:delete, url, body)

        assert {url, conn.status, Jason.decode!(conn.resp_body)} ==
                 {url, 422, %{"errors" => %{key => [refusal(route)]}}}
      end

      # The dry run's own answer for a record that does not exist: the
      # parameter reached the action.
      if dry_run?,
        do: assert(:delete |> api_request(path <> "?dry_run=true") |> json_response(404))
    end
  end

  test "a refused delete deletes nothing" do
    world = holding_world!()
    [bought] = Portfolixir.Ledger.list_transactions(portfolio_id: world.portfolio.id)
    spare = base_world(name: "Spare", cash_name: "Spare Cash", depot_name: "Spare")
    bucket = bucket!("Core")
    stored = fingerprint()

    for path <- [
          "/api/v1/buckets/#{bucket.id}",
          "/api/v1/transactions/#{bought.id}",
          "/api/v1/cash_accounts/#{spare.cash.id}",
          "/api/v1/securities_accounts/#{spare.depot.id}"
        ],
        {url, body} <- [{path <> "?dry_run=true", %{}}, {path, %{"dry_run" => true}}] do
      assert :delete |> api_request(url, body) |> json_response(422)
      assert fingerprint() == stored, "#{url} deleted something"
    end

    # The same route without a parameter is the delete itself.
    assert :delete |> api_request("/api/v1/buckets/#{bucket.id}") |> response(204)
    assert Buckets.get_bucket(bucket.id) == nil
  end

  test "the DELETE routes that take a parameter declare it in the router" do
    declared =
      for route <- delete_routes(), takes(route) != [], into: %{} do
        {String.replace_prefix(route.path, "/api/v1", ""), takes(route)}
      end

    assert declared == %{
             "/classifications/:id" => ~w(dry_run),
             "/classifications/:classification_id/categories/:id" => ~w(dry_run),
             "/views/:id" => ~w(dry_run),
             "/dashboards/:id" => ~w(dry_run),
             "/portfolios/:portfolio_id/targets/:category_id" => ~w(view plan_id),
             "/portfolios/:portfolio_id/position_targets/:category_id/:security_id" =>
               ~w(view plan_id),
             "/cash_accounts/:id/former_names" => ~w(name),
             "/securities_accounts/:id/former_names" => ~w(name)
           }
  end

  test "a declared parameter reaches its action" do
    world = base_world(name: "Declared", cash_name: "Declared Cash", depot_name: "Declared Depot")
    targets = "/api/v1/portfolios/#{world.portfolio.id}/targets/1"

    # The action's own answers, none of them the refusal of an unknown key;
    # the last is that refusal, by the parameters the route does take.
    for {path, status, errors} <- [
          {"/api/v1/cash_accounts/#{world.cash.id}/former_names?name=Never", 404,
           %{"detail" => "not a former name of this account"}},
          {"/api/v1/securities_accounts/#{world.depot.id}/former_names?name=Never", 404,
           %{"detail" => "not a former name of this account"}},
          {targets <> "?plan_id=1", 422, %{"plan_id" => ["is not a plan of this portfolio"]}},
          {targets <> "?view=1", 404, %{"detail" => "not found"}},
          {targets <> "?name=Never", 422,
           %{"name" => ["is unknown: this delete takes only view, plan_id"]}}
        ] do
      answer = :delete |> api_request(path) |> json_response(status)
      assert {path, answer} == {path, %{"errors" => errors}}
    end
  end

  test "a read or a write of another method is not held to a delete's parameters" do
    assert api_data("/api/v1/buckets?dry_run=true") == []

    created =
      api_request(:post, "/api/v1/buckets?dry_run=true", %{"bucket" => %{"name" => "Other"}})

    assert %{"data" => %{"name" => "Other"}} = json_response(created, 201)
  end

  defp delete_routes do
    PortfolixirWeb.Router
    |> Phoenix.Router.routes()
    |> Enum.filter(&(&1.verb == :delete and String.starts_with?(&1.path, "/api/v1/")))
  end

  defp takes(route), do: Map.get(route.metadata, :delete_takes, [])

  defp refusal(route) do
    case takes(route) do
      [] -> @no_parameters
      takes -> "is unknown: this delete takes only " <> Enum.join(takes, ", ")
    end
  end

  # The route's path with every parameter filled by an id no record has.
  defp concrete(path) do
    path
    |> String.split("/")
    |> Enum.map_join("/", fn
      ":" <> _param -> "1"
      segment -> segment
    end)
  end
end
