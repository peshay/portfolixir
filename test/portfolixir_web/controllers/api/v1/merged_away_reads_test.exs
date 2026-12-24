defmodule PortfolixirWeb.Api.V1.MergedAwayReadsTest do
  # ADR-0050 §12 over every security-keyed route (the L3–L5 review round,
  # finding SF-1): "a read of a merged-away id answers 404 with
  # merged_into {kind, id}, following the chain to its live end". The three
  # single-record reads did; every read and write under
  # /api/v1/securities/:security_id/ answered a bare 404 instead, so an
  # agent holding an old id learned nothing. Every name and identifier is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true
  @moduletag :sweep

  import Portfolixir.WorldFixtures, only: [base_world: 1, put_quote!: 3]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Lifecycle

  # The routes that do not name the survivor in a 404. What they answer has a
  # case of its own.
  @answers_otherwise [
    {:delete, "/api/v1/securities/:id"},
    {:get, "/api/v1/securities/:id/merge_preview"},
    {:post, "/api/v1/securities/:id/merge"}
  ]

  # What a write needs beside the id before it can look the security up.
  @bodies %{
    {:patch, "/api/v1/securities/:id"} => %{"security" => %{"halving_chain" => "bitcoin"}},
    {:put, "/api/v1/securities/:security_id/quotes"} => %{
      "quotes" => [%{"date" => "2025-01-02", "close" => "10.00"}]
    },
    {:post, "/api/v1/securities/:security_id/notes"} => %{
      "note" => %{"kind" => "observation", "body" => "Synthetic note."}
    },
    {:post, "/api/v1/securities/:security_id/events"} => %{
      "event" => %{"kind" => "earnings", "date" => "2025-03-01"}
    },
    {:post, "/api/v1/securities/:security_id/isin-change"} => %{
      "isin_change" => %{"new_isin" => "XS00EXSRCH08"}
    }
  }

  setup %{conn: conn} do
    conn =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")

    target = security!("Synthetic Harbour Fund")
    source = security!("Synthetic Harbour Fund")

    {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_security(Actor.owner_ui(), source.id, target.id, %{
        plan_digest: preview.plan_digest
      })

    %{conn: conn, source: source, target: target}
  end

  # User story:
  # As the agent holding the id of a security the operator merged away,
  # I want every read and write under that id to name the survivor,
  # so that I follow it instead of concluding the history is gone.
  #
  # Acceptance criteria:
  # - Every route under /api/v1/securities/:id, a later one included (they are
  #   read from the router), answers a merged-away id 404 with
  #   errors.merged_into {"kind": "security", "id": <survivor>} and one and
  #   the same detail, which names both ids.
  # - The same routes for an id no merge names, and for one that is no id,
  #   answer the plain 404.
  # - Left out are the routes in `@answers_otherwise`, the delete of the
  #   security itself and the two of its merge.
  test "every route under a merged-away id, its delete and merge apart, names the survivor",
       ctx do
    merged_away = %{
      "merged_into" => %{"kind" => "security", "id" => ctx.target.id},
      "detail" =>
        "security ##{ctx.source.id} was merged into security ##{ctx.target.id} and no longer " <>
          "exists; its history lives on security ##{ctx.target.id}"
    }

    plain = %{"detail" => "not found"}
    routes = security_routes()
    assert length(routes) > 20

    for {id, errors} <- [
          {ctx.source.id, merged_away},
          {999_999_999, plain},
          {"not-an-id", plain}
        ],
        {verb, path} = route <- routes -- @answers_otherwise do
      assert {verb, path, id, ask(route, id)} == {verb, path, id, {404, %{"errors" => errors}}}
    end

    # A route that is gone leaves the list, too.
    assert @answers_otherwise -- routes == []
  end

  # Acceptance criteria, for the routes left out above:
  # - The delete answers the plain 404: the row is gone, which is all it asks
  #   for.
  # - The merge and its preview answer 409 already_merged with the same
  #   merged_into.
  test "the delete of a merged-away id answers plainly, its merge already_merged", ctx do
    for id <- [ctx.source.id, 999_999_999, "not-an-id"] do
      assert {id, ask({:delete, "/api/v1/securities/:id"}, id)} ==
               {id, {404, %{"errors" => %{"detail" => "not found"}}}}
    end

    other = security!("Synthetic Harbour Fund")
    path = "/api/v1/securities/#{ctx.source.id}/merge"
    body = %{"target_id" => other.id, "plan_digest" => "sha256:whatever"}

    for {name, answer} <- [
          {"the preview", get(api_conn(), path <> "_preview", %{"target_id" => other.id})},
          {"the merge", api_request(:post, path, body)}
        ] do
      errors = answer |> json_response(409) |> Map.fetch!("errors")

      assert {name, errors["code"], errors["merged_into"]} ==
               {name, "already_merged", %{"kind" => "security", "id" => ctx.target.id}}
    end
  end

  # User story (closing act, EH-4):
  # As the agent holding the id of a security merged into one the operator
  # deleted since (allowed once it held nothing),
  # I want the answer to say the chain ends at a deleted row,
  # so that I am never sent to an id that no longer exists (ADR-0050 §12's
  # "live end").
  #
  # Acceptance criteria:
  # - GET the merged-away security and a route under it answer 404 without
  #   merged_into, the detail naming the deleted survivor; a merge of it
  #   answers already_merged without merged_into.
  test "a chain whose survivor was deleted since names no merged_into", ctx do
    {:ok, _} = Catalog.delete_security(Actor.owner_ui(), ctx.target)

    for path <- [
          "/api/v1/securities/#{ctx.source.id}",
          "/api/v1/securities/#{ctx.source.id}/quotes"
        ] do
      assert %{"errors" => errors} = ctx.conn |> get(path) |> json_response(404), path
      refute Map.has_key?(errors, "merged_into"), path

      assert errors["detail"] ==
               "security ##{ctx.source.id} was merged into security ##{ctx.target.id}, " <>
                 "which has since been deleted",
             path
    end

    other = security!("Synthetic Harbour Fund")

    assert %{"errors" => errors} =
             ctx.conn
             |> post("/api/v1/securities/#{ctx.source.id}/merge", %{
               target_id: other.id,
               plan_digest: "sha256:whatever"
             })
             |> json_response(409)

    assert errors["code"] == "already_merged"
    refute Map.has_key?(errors, "merged_into")

    assert errors["detail"] =~
             "security ##{ctx.target.id}, where the chain ends, has since been deleted"
  end

  # User story (#959; ADR-0050 §12):
  # As the agent comparing against a benchmark security the operator merged
  # away,
  # I want the refusal to name the survivor when the survivor is itself a
  # benchmark, as the merged-away reads do,
  # so that I retry with the security its history lives on instead of
  # concluding the benchmark is gone.
  #
  # Acceptance criteria:
  # - benchmark=security:<merged-away id> on the portfolio, the view and the
  #   view-less benchmark read keeps refusing with errors.benchmark and adds
  #   errors.merged_into {"kind": "security", "id": <survivor>} when the
  #   survivor is a benchmark security: since Sprint 29 B1 (#1416, ADR-0046's
  #   amendment of 2026-11-07) any security with a stored quote, flagged or
  #   not.
  # - A retry with the named survivor answers 200 on each read.
  test "the benchmark parameter names a survivor that is a benchmark", ctx do
    target = benchmark!("Synthetic Broad Index")
    source = benchmark!("Synthetic Broad Index")
    put_quote!(target, ~D[2025-03-03], "200")
    merge!(source, target)
    put_quote!(ctx.target, ~D[2025-03-03], "20")

    paths = benchmark_paths()

    for {source, target} <- [{source, target}, {ctx.source, ctx.target}], path <- paths do
      body =
        ctx.conn
        |> get(path, %{"benchmark" => "security:#{source.id}"})
        |> json_response(422)

      assert body == %{
               "errors" => %{
                 "benchmark" => ["is not a benchmark security"],
                 "merged_into" => %{"kind" => "security", "id" => target.id}
               }
             },
             path

      retry =
        ctx.conn
        |> get(path, %{"benchmark" => "security:#{target.id}"})
        |> json_response(200)

      assert retry["data"]["benchmark"]["security_id"] == target.id, path
    end
  end

  # Acceptance criteria (#959; Sprint 29 B1):
  # - A survivor with no stored quote is no benchmark to retry with: the
  #   merged-away id answers today's body exactly, with no merged_into.
  # - So does an id no merge names; a plain security with no stored quote
  #   answers that it has none.
  test "the benchmark parameter names no survivor that is no benchmark", ctx do
    paths = benchmark_paths()
    plain = security!("Synthetic Plain Fund")

    for path <- paths, id <- [ctx.source.id, 999_999_999] do
      body = ctx.conn |> get(path, %{"benchmark" => "security:#{id}"}) |> json_response(422)

      assert body == %{"errors" => %{"benchmark" => ["is not a benchmark security"]}},
             "#{path} security:#{id}"
    end

    for path <- paths do
      body = ctx.conn |> get(path, %{"benchmark" => "security:#{plain.id}"}) |> json_response(422)
      assert body == %{"errors" => %{"benchmark" => ["has no stored quote"]}}, path
    end
  end

  # Acceptance criteria (#959): a chain that ends at a row deleted since
  # answers today's body exactly, with no merged_into: there is no row to
  # point at.
  test "the benchmark parameter names no survivor when the chain ends deleted", ctx do
    {:ok, _} = Catalog.delete_security(Actor.owner_ui(), ctx.target)

    for path <- benchmark_paths() do
      body =
        ctx.conn
        |> get(path, %{"benchmark" => "security:#{ctx.source.id}"})
        |> json_response(422)

      assert body == %{"errors" => %{"benchmark" => ["is not a benchmark security"]}}, path
    end
  end

  # The three benchmark reads: one portfolio, one view, and every account.
  defp benchmark_paths do
    world =
      base_world(name: "Synthetic Bench", cash_name: "Bench Cash", depot_name: "Bench Depot")

    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Synthetic Everything"})

    [
      "/api/v1/portfolios/#{world.portfolio.id}/performance/benchmark",
      "/api/v1/views/#{view.id}/performance/benchmark",
      "/api/v1/performance/benchmark"
    ]
  end

  # The verb and the path of every route of the API below one security.
  defp security_routes do
    for %{verb: verb, path: "/api/v1/securities/:" <> _ = path} <-
          PortfolixirWeb.Router.__routes__(),
        do: {verb, path}
  end

  # The status and the body `id` answers with on a route.
  defp ask({verb, path} = route, id) do
    path =
      path |> String.replace(~r{:\w+}, "#{id}", global: false) |> String.replace(~r{:\w+}, "1")

    conn =
      if verb == :get,
        do: get(api_conn(), path),
        else: api_request(verb, path, Map.get(@bodies, route, %{}))

    {conn.status, Jason.decode!(conn.resp_body)}
  end

  defp security!(name) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{name: name, currency_code: "EUR"})

    security
  end

  defp benchmark!(name) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: name,
        currency_code: "EUR",
        is_benchmark: true
      })

    security
  end

  defp merge!(source, target) do
    {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_security(Actor.owner_ui(), source.id, target.id, %{
        plan_digest: preview.plan_digest
      })
  end
end
