defmodule PortfolixirWeb.Api.V1.LifecycleDeleteControllerTest do
  # DELETE of a cash account, a depot and a security (ADR-0050 §11; risk tier:
  # audit, ADR-0036). What counts as a reference and which remedy it leaves is
  # the domain's (test/portfolixir/lifecycle/delete_test.exs).
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      bucket!: 1,
      buy!: 2,
      cash!: 2,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      depot!: 3,
      put_quote!: 3,
      sell!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_request: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge
  alias Portfolixir.Portfolios
  alias Portfolixir.Predictions

  # The errors of a delete that is refused for what references the row.
  defp refused(path),
    do: :delete |> api_request(path) |> json_response(409) |> Map.fetch!("errors")

  defp note!(security) do
    {:ok, _note} =
      Knowledge.append_note(Actor.owner_ui(), %{
        security_id: security.id,
        author: "agent",
        kind: "evidence",
        body: "a dated finding",
        source_quality: "primary",
        as_of: ~D[2026-08-01]
      })
  end

  defp predict!(security, benchmark, direction) do
    {:ok, _prediction} =
      Predictions.create_prediction(Actor.api_token_rw("agent"), %{
        "security_id" => security.id,
        "direction" => direction,
        "probability" => "0.60",
        "benchmark" => "security:#{benchmark.id}",
        "resolves_on" => Date.to_iso8601(day(90)),
        "model" => "example-model-1"
      })
  end

  # User story:
  # As the agent tidying up accounts over the API,
  # I want a refused delete to tell me what references the account, counted, and
  # the route of the remedy,
  # so that I merge the account instead of guessing why the delete failed.
  #
  # Acceptance criteria:
  # - DELETE of a cash account a transaction or a depot references, and of a
  #   depot a transaction references, answers 409 with the referencing tables
  #   counted, the remedy "merge" and the route of its preview.
  # - The detail says the same in words, and the account survives.
  test "a referenced account answers 409 with what references it and the merge route" do
    world = base_world()
    security = create_security!([])
    deposit!(world, "100", ~D[2026-01-02])
    cash = "/api/v1/cash_accounts/#{world.cash.id}"

    assert refused(cash) == %{
             "referenced_by" => %{"transactions" => 1, "securities_accounts" => 1},
             "remedy" => "merge",
             "remedy_route" => "GET #{cash}/merge_preview?target_id=",
             "detail" =>
               "cash account is referenced by existing records (1 securities account, " <>
                 "1 transaction); merge it into the cash account to keep instead, which moves " <>
                 "what references it: preview the merge with GET #{cash}/merge_preview?" <>
                 "target_id=<id of the cash account to keep>"
           }

    buy!(world, security)
    sell!(world, security)
    depot = "/api/v1/securities_accounts/#{world.depot.id}"

    assert refused(depot) == %{
             "referenced_by" => %{"transactions" => 2},
             "remedy" => "merge",
             "remedy_route" => "GET #{depot}/merge_preview?target_id=",
             "detail" =>
               "securities account is referenced by existing records (2 transactions); merge it " <>
                 "into the securities account to keep instead, which moves what references it: " <>
                 "preview the merge with GET #{depot}/merge_preview?target_id=<id of the " <>
                 "securities account to keep>"
           }

    assert Portfolios.get_cash_account(world.cash.id)
    assert Portfolios.get_securities_account(world.depot.id)
  end

  # User story (ADR-0055 §2):
  # As the agent removing a duplicate security over the API,
  # I want the 409 to count what references it and point me at the remedy that
  # can work,
  # so that I merge a duplicate, and retire a security whose research log or
  # scored record can neither move nor vanish.
  #
  # Acceptance criteria:
  # - Bookings and quotes, or one close alone, leave the merge as the remedy and
  #   its preview as the route.
  # - A research note, or a prediction about the security or scored against it,
  #   leaves "retire" and the security's PATCH; the detail says why.
  # - Every security survives, and the lone close with it.
  test "a referenced security answers 409 with the remedy that can work" do
    world = base_world()
    named = &create_security!(name: &1, ticker: nil)

    booked = named.("Booked ETF")
    buy!(world, booked)
    quoted = named.("Quoted ETF")
    noted = named.("Noted ETF")
    note!(noted)
    called = named.("Called ETF")
    index = named.("Index ETF")

    for security <- [booked, quoted, index],
        do: put_quote!(security, ~D[2026-05-16], "43.75")

    for direction <- ["outperform", "underperform"], do: predict!(called, index, direction)

    # The security; what references it, as counted and in words; the remedy.
    rows = [
      {booked, %{"transactions" => 1, "security_quotes" => 1}, "1 quote, 1 transaction", :merge},
      {quoted, %{"security_quotes" => 1}, "1 quote", :merge},
      {noted, %{"security_notes" => 1}, "1 research note", :retire},
      {called, %{"predictions" => 2}, "2 predictions", :retire},
      {index, %{"predictions" => 2, "security_quotes" => 1}, "2 predictions, 1 quote", :retire}
    ]

    for {%{id: id, name: name}, referenced_by, counted, remedy} <- rows do
      path = "/api/v1/securities/#{id}"

      {route, sentence} =
        case remedy do
          :merge ->
            {"GET #{path}/merge_preview?target_id=",
             "merge it into the security to keep instead, which moves what references it: " <>
               "preview the merge with GET #{path}/merge_preview?target_id=<id of the security " <>
               "to keep>"}

          :retire ->
            {"PATCH #{path}",
             "research notes, policy-rule versions and predictions can neither move nor " <>
               "vanish, so the security cannot be merged away: retire it instead with PATCH " <>
               ~s(#{path} and {"security": {"is_retired": true}})}
        end

      assert {name, refused(path)} ==
               {name,
                %{
                  "referenced_by" => referenced_by,
                  "remedy" => to_string(remedy),
                  "remedy_route" => route,
                  "detail" =>
                    "security is referenced by existing records (#{counted}); " <> sentence
                }}

      assert Catalog.get_security(id), name
    end

    assert [%{close: close}] = Quotes.range(quoted.id, ~D[2026-05-01], ~D[2026-05-31])
    assert Decimal.equal?(close, "43.75")
  end

  # User story:
  # As the operator reading the journal after the agent deleted an account,
  # I want the account's bucket links removed under the agent's token, journaled,
  # so that the API leaves the same record the screen does.
  #
  # Acceptance criteria:
  # - DELETE of an unreferenced cash account with bucket links, and of a depot
  #   with default buckets, answers 204; the links are gone, and one entry each,
  #   attributed to the API token, records it.
  # - The same DELETE again answers 404.
  test "an unreferenced account goes with its bucket links, journaled under the token" do
    world = base_world()
    bucket = bucket!("Family")
    cash = cash!(world.portfolio, "Spare")
    depot = depot!(world.portfolio, world.cash, "Spare Depot")
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, [bucket.id])
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [bucket.id])

    for path <- ["/api/v1/cash_accounts/#{cash.id}", "/api/v1/securities_accounts/#{depot.id}"] do
      assert :delete |> api_request(path) |> response(204), path
      assert :delete |> api_request(path) |> json_response(404), path
    end

    assert Buckets.cash_account_bucket_ids(cash.id) == []
    assert Buckets.depot_default_bucket_ids(depot.id) == []

    for {type, key, id} <- [
          {"cash_account_bucket_assignment", "cash_account_id", cash.id},
          {"depot_bucket_assignment", "securities_account_id", depot.id}
        ] do
      entries = Journal.list_entries(resource_type: type)

      assert [%{after: %{"bucket_ids" => []}}] =
               Enum.filter(entries, &(&1.after[key] == id and &1.actor_type == :api_token_rw)),
             type
    end
  end
end
