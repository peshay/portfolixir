defmodule PortfolixirWeb.ApiV1PlansAndSnapshotsTest do
  # Plan versions and depot snapshots over the API (ADR-0027). What a version
  # is and does is held by test/portfolixir/portfolios/plan_versions_test.exs,
  # the comparison's figures by
  # test/portfolixir/portfolios/snapshot_comparison_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quote!: 3]

  import PortfolixirWeb.ConnCase,
    only: [api_conn: 0, api_data: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Targets

  # A portfolio with one plan, 80 % in one category.
  defp plan_world do
    world = base_world()
    actor = Actor.owner_ui()

    {:ok, classification} =
      Classifications.create_classification(actor, %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(actor, %{
        classification_id: classification.id,
        name: "Equity"
      })

    {:ok, _} =
      Targets.set_targets(actor, world.portfolio.id, classification.id, [
        %{category_id: category.id, target_weight: Decimal.new("0.8")}
      ])

    Map.merge(world, %{
      classification: classification,
      plans: "/api/v1/portfolios/#{world.portfolio.id}/plans",
      cash_target: "/api/v1/portfolios/#{world.portfolio.id}/cash_target"
    })
  end

  # User story (ADR-0027; FR-13, FR-14):
  # As an agent restructuring an allocation over the API,
  # I want a plan's versions listed, copied, renamed, activated and deleted,
  # so that a new strategy is prepared beside the one that steers.
  #
  # Acceptance criteria:
  # - A copy is a draft under the name I give it; activated, it takes the
  #   active one's place, which is archived and can be deleted.
  # - The list narrows to one classification.
  test "a plan is copied, renamed, activated, and the old one deleted" do
    world = plan_world()

    assert [%{"id" => first, "name" => "Plan", "status" => "active"}] =
             api_data(world.plans)["plans"]

    draft =
      :post
      |> api_request("/api/v1/plans/#{first}/duplicate", %{"name" => "Plan 2027"})
      |> json_response(201)
      |> Map.fetch!("data")

    assert {draft["name"], draft["status"]} == {"Plan 2027", "draft"}
    path = "/api/v1/plans/#{draft["id"]}"

    renamed = :patch |> api_request(path, %{"name" => "Plan 2028"}) |> json_response(200)
    assert renamed["data"]["name"] == "Plan 2028"

    activated = :post |> api_request(path <> "/activate", %{}) |> json_response(200)
    assert activated["data"]["status"] == "active"

    of_tree = world.plans <> "?classification_id=#{world.classification.id}"
    stored = Map.new(api_data(of_tree)["plans"], &{&1["id"], {&1["name"], &1["status"]}})

    assert stored == %{
             first => {"Plan", "archived"},
             draft["id"] => {"Plan 2028", "active"}
           }

    assert api_data(world.plans <> "?classification_id=999999")["plans"] == []

    deleted = :delete |> api_request("/api/v1/plans/#{first}") |> json_response(200)
    assert deleted["data"]["id"] == first
    assert Enum.map(api_data(of_tree)["plans"], & &1["id"]) == [draft["id"]]
  end

  # User story (R-136; ADR-0027, note of 2026-12-05):
  # As an agent reading a portfolio's plan versions,
  # I want no cash target on a version,
  # so that I read and set it where it is stored and steers, on the view.
  #
  # Acceptance criteria:
  # - Neither the list nor a copy's answer carries one while the view has one.
  # - Copying a version leaves the view's as it is; null on its own route
  #   clears it.
  test "a version carries no cash target, the view does" do
    world = plan_world()
    api_request(:put, world.cash_target, %{"cash_target_weight" => "0.05"})

    plans = api_data(world.plans)["plans"]
    version = Enum.find(plans, &(&1["classification_id"] == world.classification.id))

    copy =
      :post
      |> api_request("/api/v1/plans/#{version["id"]}/duplicate", %{})
      |> json_response(201)
      |> Map.fetch!("data")

    for plan <- [copy | plans], do: refute(Map.has_key?(plan, "cash_target_weight"))
    assert api_data(world.cash_target) == %{"cash_target_weight" => "0.05"}

    assert :put
           |> api_request(world.cash_target, %{"cash_target_weight" => nil})
           |> json_response(200)

    assert api_data(world.cash_target) == %{"cash_target_weight" => nil}
  end

  # User story (ADR-0027, note of 2026-12-05):
  # As an agent addressing a plan or a snapshot,
  # I want one that is not there answered as not found,
  # so that a wrong id never looks like something done.
  #
  # Acceptance criteria:
  # - Every version and snapshot route answers 404 for an unknown id.
  # - The row a view's cash target is stored on is listed, but is no version:
  #   the version routes answer 404 for it too.
  test "a plan or a snapshot that is not there answers 404" do
    world = plan_world()
    api_request(:put, world.cash_target, %{"cash_target_weight" => "0.05"})
    plans = api_data(world.plans)["plans"]
    %{"id" => cash_row} = Enum.find(plans, &is_nil(&1["classification_id"]))

    snapshot =
      :post
      |> api_request("/api/v1/snapshots", %{"name" => "Marker", "as_of" => "2026-02-15"})
      |> json_response(201)

    id = snapshot["data"]["id"]
    portfolio = world.portfolio.id

    for {verb, path} <- [
          {:get, "/api/v1/portfolios/999999/plans"},
          {:post, "/api/v1/plans/999999/duplicate"},
          {:post, "/api/v1/plans/999999/activate"},
          {:patch, "/api/v1/plans/999999"},
          {:delete, "/api/v1/plans/999999"},
          {:delete, "/api/v1/plans/#{cash_row}"},
          {:delete, "/api/v1/snapshots/999999"},
          {:get, "/api/v1/portfolios/999999/snapshots/#{id}/comparison"},
          {:get, "/api/v1/portfolios/#{portfolio}/snapshots/999999/comparison"}
        ] do
      body = if verb == :patch, do: %{"name" => "X"}, else: %{}

      conn =
        if verb == :get, do: get(api_conn(), path), else: api_request(verb, path, body)

      assert {verb, path, conn.status} == {verb, path, 404}
      assert %{"errors" => %{"detail" => _}} = json_response(conn, 404)
    end
  end

  # User story (ADR-0027):
  # As an agent naming a version or a snapshot,
  # I want a name that cannot be stored refused under its field,
  # so that I can correct it.
  #
  # Acceptance criteria:
  # - A rename without a name, a copy with one of 121 characters and a
  #   snapshot with a blank one answer 422 on `name`.
  test "a missing, an overlong and a blank name are refused" do
    world = plan_world()
    [%{"id" => plan}] = api_data(world.plans)["plans"]
    long = String.duplicate("x", 121)

    for {verb, path, body} <- [
          {:patch, "/api/v1/plans/#{plan}", %{}},
          {:post, "/api/v1/plans/#{plan}/duplicate", %{"name" => long}},
          {:post, "/api/v1/snapshots", %{"name" => "", "as_of" => "2026-02-15"}}
        ] do
      errors = verb |> api_request(path, body) |> json_response(422) |> Map.fetch!("errors")
      assert {path, Map.keys(errors)} == {path, ["name"]}
    end
  end

  # User story (ADR-0027, amendment #708; AR-4, AR-11):
  # As an agent checking whether a restructuring paid off,
  # I want a depot marked on a day and compared with what is held now,
  # so that I hand over the server's comparison, with what it leaves out.
  #
  # Acceptance criteria:
  # - A snapshot is stored, listed, compared and deleted.
  # - The comparison states both values, its window, its currency and that it
  #   is gross and price only, with the costs and what they won back.
  # - A security without a close on the snapshot's day is named, with why.
  test "a depot is marked, compared with today and the mark deleted" do
    world = base_world()
    security = create_security!(name: "EUR Stock")
    unquoted = create_security!(name: "Unquoted")
    deposit!(world, "10000", ~D[2026-01-02])
    buy!(world, security, quantity: "5", price: "100", date: ~D[2026-01-05])
    put_quote!(security, ~D[2026-02-14], "110")
    put_quote!(security, ~D[2026-03-10], "120")

    created =
      :post
      |> api_request("/api/v1/snapshots", %{"name" => "Before", "as_of" => "2026-02-15"})
      |> json_response(201)
      |> Map.fetch!("data")

    id = created["id"]
    assert created == %{"id" => id, "name" => "Before", "as_of" => "2026-02-15", "view_id" => nil}
    assert api_data("/api/v1/snapshots")["snapshots"] == [created]

    path = "/api/v1/portfolios/#{world.portfolio.id}/snapshots/#{id}/comparison"
    data = api_data(path)

    assert {data["as_of_value"], data["current_value"], data["base_currency"]} ==
             {"550", "600", "EUR"}

    assert [%{"snapshot_value" => "550"} | _] = data["series"]
    assert data["transaction_costs"] == "0"
    assert Map.has_key?(data, "real_ttwror_before_costs")

    assert data["cost_recovery"]["state"] in ~w(recovered partly_recovered not_recovered not_comparable)

    assert %{
             "gross" => true,
             "price_return_only" => true,
             "costs_removed" => ["trade_fees", "trade_taxes"],
             "window" => window
           } = data["basis"]

    assert window == %{"from" => "2026-02-15", "to" => Date.to_iso8601(Date.utc_today())}
    assert "dividend_withholding" in data["basis"]["costs_kept"]
    assert data["gaps"]["unvalued_securities"] == []

    buy!(world, unquoted, quantity: "3", price: "10", date: ~D[2026-01-20])

    assert [%{"security_name" => "Unquoted", "reason" => "no_quote_at_as_of"}] =
             api_data(path)["gaps"]["unvalued_securities"]

    assert :delete |> api_request("/api/v1/snapshots/#{id}") |> json_response(200)
    assert api_data("/api/v1/snapshots")["snapshots"] == []
  end
end
