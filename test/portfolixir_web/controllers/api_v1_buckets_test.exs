defmodule PortfolixirWeb.ApiV1BucketsTest do
  # Buckets, views and what they narrow, over the API (ADR-0020, ADR-0024).
  # What a bucket and a view are is held by test/portfolixir/buckets_test.exs;
  # ids that are no numbers are refused on every route in
  # api_v1_id_range_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      bucket!: 1,
      bucket!: 2,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      tree!: 1,
      unique: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase,
    only: [api_conn: 0, api_data: 1, api_errors: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Journal

  @not_found %{"errors" => %{"detail" => "not found"}}

  defp written(verb, path, body, status \\ 200),
    do: verb |> api_request(path, body) |> json_response(status) |> Map.fetch!("data")

  # Each row is {verb, path, body, field, message}: the write is refused on
  # that field with that message alone.
  defp assert_refused(rows) do
    for {verb, path, body, field, message} <- rows do
      answer = verb |> api_request(path, body) |> json_response(422)

      assert {verb, path, body, answer} ==
               {verb, path, body, %{"errors" => %{field => [message]}}}
    end
  end

  defp assert_not_found(rows) do
    for {verb, path} <- rows do
      conn = if verb == :get, do: get(api_conn(), path), else: api_request(verb, path, %{})
      assert {verb, path, json_response(conn, 404)} == {verb, path, @not_found}
    end
  end

  # User story (ADR-0017, ADR-0024):
  # As an agent filing accounts and positions,
  # I want to manage buckets through the API,
  # so that I can build the scopes of the wealth without the web UI.
  #
  # Acceptance criteria:
  # - A bucket is created, listed, read, renamed and deleted; it says whether
  #   it is a tag, the default, or a scope.
  # - Each write is journaled.
  test "a bucket is created, listed, renamed and deleted" do
    name = unique("Retirement")
    bucket = written(:post, "/api/v1/buckets", %{"bucket" => %{"name" => name}}, 201)
    path = "/api/v1/buckets/#{bucket["id"]}"

    assert Map.drop(bucket, ~w(id inserted_at updated_at)) ==
             %{"name" => name, "color" => nil, "dimension" => "tag"}

    assert api_data("/api/v1/buckets") == [bucket]
    assert api_data(path) == bucket

    renamed = unique("Pension")
    assert written(:patch, path, %{"bucket" => %{"name" => renamed}})["name"] == renamed
    assert :delete |> api_request(path) |> response(204) == ""
    assert_not_found([{:get, path}])

    entries = Journal.list_entries(resource_type: "bucket", resource_id: "#{bucket["id"]}")
    assert Enum.sort(Enum.map(entries, & &1.operation)) == [:create, :delete, :update]

    scope = %{"name" => unique("Main"), "dimension" => "scope"}
    stored = written(:post, "/api/v1/buckets", %{"bucket" => scope}, 201)
    assert api_data("/api/v1/buckets/#{stored["id"]}")["dimension"] == "scope"
  end

  # Acceptance criteria:
  # - A blank name, an unknown dimension and a change of a bucket's dimension
  #   answer 422 on the field.
  # - A bucket that is not there answers 404 on every route.
  test "a bucket's name and dimension are refused by field" do
    bucket = "/api/v1/buckets/#{bucket!("Existing").id}"
    layer = %{"name" => unique("Bad"), "dimension" => "layer"}

    assert_refused([
      {:post, "/api/v1/buckets", %{"bucket" => %{"name" => ""}}, "name", "can't be blank"},
      {:patch, bucket, %{"bucket" => %{"name" => ""}}, "name", "can't be blank"},
      {:post, "/api/v1/buckets", %{"bucket" => layer}, "dimension", "is invalid"},
      {:patch, bucket, %{"bucket" => %{"dimension" => "scope"}}, "dimension",
       "cannot be changed after creation"}
    ])

    assert_not_found(for verb <- [:get, :patch, :delete], do: {verb, "/api/v1/buckets/999999"})
  end

  # User story (ADR-0020):
  # As an agent defining a reusable scope,
  # I want to manage views and the buckets they include and exclude,
  # so that a read can be narrowed to them.
  #
  # Acceptance criteria:
  # - A view starts with everything included; its sets are stored beside that
  #   and show once it is narrowed.
  # - It is created, listed, read, patched and deleted.
  test "a view is created, given its buckets, narrowed and deleted" do
    {liquid, illiquid} = {bucket!("Liquid"), bucket!("Illiquid")}
    name = unique("Liquid only")
    created = written(:post, "/api/v1/views", %{"view" => %{"name" => name}}, 201)
    path = "/api/v1/views/#{created["id"]}"

    assert %{"name" => ^name, "include_all" => true, "include" => "all", "exclude" => []} =
             created

    sets = %{"include" => [liquid.id], "exclude" => [illiquid.id]}

    assert %{"include" => "all", "exclude" => [excluded]} =
             written(:put, "#{path}/buckets", sets)

    assert excluded == illiquid.id

    patched = written(:patch, path, %{"view" => %{"include_all" => false}})

    assert Map.take(patched, ~w(include_all include)) == %{
             "include_all" => false,
             "include" => [liquid.id]
           }

    assert api_data(path) == patched
    assert patched in api_data("/api/v1/views")

    assert :delete |> api_request(path) |> response(204) == ""
    assert_not_found([{:get, path}])
  end

  # Acceptance criteria:
  # - A blank name, and a set that is no list of ids, answer 422 on the field.
  # - A view that is not there answers 404 on every route.
  test "a view's name and sets are refused by field" do
    view = "/api/v1/views/#{view!("Listed", :all).id}"

    assert_refused([
      {:post, "/api/v1/views", %{"view" => %{"name" => ""}}, "name", "can't be blank"},
      {:patch, view, %{"view" => %{"name" => ""}}, "name", "can't be blank"},
      {:put, "#{view}/buckets", %{"include" => ["x"]}, "include", "is invalid"},
      {:put, "#{view}/buckets", %{"exclude" => "nope"}, "exclude", "is invalid"}
    ])

    assert_not_found([
      {:put, "/api/v1/views/999999/buckets"}
      | for(verb <- [:get, :patch, :delete], do: {verb, "/api/v1/views/999999"})
    ])
  end

  # User story (#1315):
  # As the operator's agent narrowing a view that includes everything,
  # I want the sets and `include_all` written together, as the bucket picker
  # saves them, and a write to the wrong place refused instead of ignored,
  # so that no write answers 200 while it leaves the view as it was.
  #
  # Acceptance criteria:
  # - PUT …/buckets takes `include_all` beside the sets, leaves it as it is
  #   when it is absent and refuses one that is no boolean.
  # - A PATCH with a field outside the `view` object is refused naming it, and
  #   a set in a PATCH is pointed to its own route; the view stays as it was.
  test "a view's sets and include_all are written together, and nowhere else" do
    bucket = bucket!("Family")
    view = view!("Everything", :all)
    path = "/api/v1/views/#{view.id}"
    narrow = %{"include_all" => false, "include" => [bucket.id], "exclude" => []}
    shown = &Map.take(&1, Map.keys(narrow))

    assert shown.(written(:put, "#{path}/buckets", Map.delete(narrow, "exclude"))) == narrow
    assert shown.(written(:put, "#{path}/buckets", %{"include" => [bucket.id]})) == narrow

    wrapper = "must be sent inside the view object"
    renamed = %{"view" => %{"name" => "Kept"}, "include_all" => true}

    assert_refused(
      for(
        bad <- ["false", 0, %{}],
        do:
          {:put, "#{path}/buckets", %{"include_all" => bad, "include" => []}, "include_all",
           "is invalid"}
      ) ++
        [
          {:patch, path, %{"include_all" => true}, "include_all", wrapper},
          {:patch, path, %{"name" => "Renamed"}, "name", wrapper},
          {:patch, path, renamed, "include_all", wrapper}
        ]
    )

    elsewhere = ["is set with PUT /api/v1/views/:id/buckets"]

    assert :patch
           |> api_request(path, %{"include" => [], "exclude" => [bucket.id]})
           |> json_response(422) ==
             %{"errors" => %{"include" => elsewhere, "exclude" => elsewhere}}

    stored = api_data(path)
    assert {stored["name"], shown.(stored)} == {view.name, narrow}

    assert %{"include_all" => true, "include" => "all"} =
             written(:put, "#{path}/buckets", %{"include_all" => true})
  end

  # User story (ADR-0024):
  # As an agent filing the accounts,
  # I want to give a depot and a cash account their buckets,
  # so that a view can be drawn over them.
  #
  # Acceptance criteria:
  # - The answer names the buckets the account now has; without a list it has
  #   none.
  test "a depot and a cash account take their buckets" do
    world = base_world()
    bucket = bucket!("Core")

    for account <- ["securities_accounts/#{world.depot.id}", "cash_accounts/#{world.cash.id}"],
        {body, filed} <- [{%{"bucket_ids" => [bucket.id]}, [bucket.id]}, {%{}, []}] do
      data = written(:put, "/api/v1/#{account}/buckets", body)
      assert {account, body, data["bucket_ids"]} == {account, body, filed}
    end
  end

  # Acceptance criteria:
  # - A position takes buckets of its own in place of its depot's, and none
  #   when the list is empty; the override deleted, it has the depot's again.
  test "a position overrides its depot's buckets and gives them back" do
    %{depot: depot} = base_world()
    security = create_security!(name: "ACME")
    {core, own} = {bucket!("Core"), bucket!("Own")}
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [core.id])
    path = "/api/v1/securities_accounts/#{depot.id}/positions/#{security.id}/buckets"

    for {verb, body, override, effective} <- [
          {:put, %{"bucket_ids" => [own.id]}, "explicit", [own.id]},
          {:put, %{"bucket_ids" => []}, "explicit_empty", []},
          {:delete, %{}, "inherit", [core.id]},
          {:delete, %{}, "inherit", [core.id]}
        ] do
      data = written(verb, path, body)

      assert {verb, body, data["override"], data["effective_bucket_ids"]} ==
               {verb, body, override, effective}
    end
  end

  # User story (ADR-0024):
  # As an agent filing accounts and positions,
  # I want an assignment the server cannot take refused,
  # so that a scope never covers what I did not file.
  #
  # Acceptance criteria:
  # - A list that is none, or holds no ids, and two scope buckets at once
  #   answer 422 on `bucket_ids`, on all three routes, and nothing is written.
  # - A depot, a cash account or a security that is not there answers 404.
  test "an assignment is refused on all three routes, and nothing is written" do
    %{depot: depot, cash: cash} = base_world()
    security = create_security!(name: "ACME")
    scopes = for name <- ["A", "B"], do: bucket!(name, "scope").id
    two = "carries more than one scope-dimension bucket (at most one per account)"
    depots = "/api/v1/securities_accounts"
    position = "#{depots}/#{depot.id}/positions/#{security.id}/buckets"

    assert_refused(
      for path <- [
            "#{depots}/#{depot.id}/buckets",
            "/api/v1/cash_accounts/#{cash.id}/buckets",
            position
          ],
          {ids, message} <- [{"nope", "is invalid"}, {["x"], "is invalid"}, {scopes, two}],
          do: {:put, path, %{"bucket_ids" => ids}, "bucket_ids", message}
    )

    assert Buckets.depot_default_bucket_ids(depot.id) == []
    assert Buckets.cash_account_bucket_ids(cash.id) == []
    assert Buckets.position_override(depot.id, security.id) == :inherit

    assert_not_found([
      {:put, "#{depots}/999999/buckets"},
      {:put, "/api/v1/cash_accounts/999999/buckets"}
      | for(
          verb <- [:put, :delete],
          path <- [
            "#{depots}/999999/positions/#{security.id}/buckets",
            "#{depots}/#{depot.id}/positions/999999/buckets"
          ],
          do: {verb, path}
        )
    ])
  end

  # User story (ADR-0020):
  # As an agent asked about one part of the wealth,
  # I want the reads of a portfolio narrowed to a view,
  # so that each describes the positions in it, and says which view it used.
  #
  # Acceptance criteria:
  # - Valuation, allocation, performance and risk count the view's position
  #   alone and echo the view; without one, or with an empty one, they count
  #   both and echo none.
  # - A view that is no id answers 422 on `view`, an unknown one 404, and so
  #   does the allocation of an unknown classification.
  test "a portfolio's reads are narrowed to a view" do
    world = base_world()
    deposit!(world, "1500", ~D[2026-01-02])
    {inside, outside} = {create_security!(name: "Inside"), create_security!(name: "Outside")}

    for {security, shares} <- [{inside, "10"}, {outside, "5"}] do
      buy!(world, security, quantity: shares, price: "100", date: ~D[2026-01-05])
      put_quote!(security, ~D[2026-06-01], "100")
    end

    bucket = bucket!("Core")
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, inside, [bucket.id])
    view = view!("Core view", [bucket])
    portfolio = "/api/v1/portfolios/#{world.portfolio.id}"
    tree = tree!("Strategy")

    for {read, total} <- [
          {"#{portfolio}/valuation?", "total_value"},
          {"#{portfolio}/allocation?classification_id=#{tree.id}&", "total_value"},
          {"#{portfolio}/performance?", "end_value"},
          {"#{portfolio}/risk?", "steerable_basis"}
        ] do
      data = api_data("#{read}view=#{view.id}")
      assert {read, data[total]} == {read, "1000"}
      assert {read, data["view"]} == {read, %{"id" => view.id, "name" => view.name}}

      for none <- ["", "view="] do
        data = api_data(read <> none)
        assert {read, none, data[total]} == {read, none, "1500"}
        refute Map.has_key?(data, "view"), read
      end

      assert {read, api_errors("#{read}view=abc")} == {read, %{"view" => ["is invalid"]}}
      assert_not_found([{:get, "#{read}view=999999"}])
    end

    assert_not_found([
      {:get, "#{portfolio}/allocation?classification_id=999999&view=#{view.id}"}
    ])
  end
end
