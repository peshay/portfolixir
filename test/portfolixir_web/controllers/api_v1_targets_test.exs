defmodule PortfolixirWeb.ApiV1TargetsTest do
  use PortfolixirWeb.ConnCase

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, base_world: 1, create_security!: 1, buy!: 3, put_quote!: 3, deposit!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Repo

  @auth {"authorization", "Bearer test-api-token"}

  defp api_conn(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("content-type", "application/json")
    |> put_req_header(elem(@auth, 0), elem(@auth, 1))
  end

  defp get_json(conn, path), do: conn |> api_conn() |> get(path)
  defp put_json(conn, path, body), do: conn |> api_conn() |> put(path, Jason.encode!(body))
  defp patch_json(conn, path, body), do: conn |> api_conn() |> patch(path, Jason.encode!(body))
  defp delete_json(conn, path), do: conn |> api_conn() |> delete(path)

  defp setup_world do
    world = base_world()

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, core} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    security = create_security!(name: "Core Equity", ticker: "CORE", asset_class: "equity")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        security.id,
        classification.id,
        core.id
      )

    # Fund the cash account so the buy leaves it at zero: counting cash is 0, so
    # the allocation basis here is securities only (issue #335).
    deposit!(world, "1000", ~D[2026-01-01])
    buy!(world, security, quantity: "10", price: "100")
    put_quote!(security, ~D[2026-06-01], "120")

    Map.merge(world, %{classification: classification, core: core, security: security})
  end

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want to store target weights and read a SOLL/IST allocation breakdown,
  # so that my weekly drift check runs entirely against the Portfolixir API.
  #
  # Acceptance criteria:
  # - PUT targets stores weights and GET targets returns them.
  # - GET allocation reports market value, actual/target weight and drift per
  #   category, against the stored quote-based valuation.
  # - GET allocation without classification_id returns 422.
  # - An out-of-range weight returns 422; DELETE removes a target.
  test "stores targets and reports allocation drift through the API", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    assert get_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets")
           |> json_response(200) == %{"data" => %{"targets" => []}}

    set =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => [%{"category_id" => core.id, "target_weight" => "0.8"}]
      })

    assert %{"data" => %{"targets" => [target]}} = json_response(set, 200)
    assert target["category_id"] == core.id
    assert target["target_weight"] == "0.8"

    # Completed to Sigma = 1.0 with an empty sibling so this stays a
    # FULL-ALLOCATION fixture (ADR-0040, #709): drift renormalises only where a
    # plan is deliberately short, and this test is about the drift REPORT, not
    # about the remainder. Every Core figure below is unchanged; the sibling
    # adds one SOLL-only row with no holdings.
    {:ok, satellite} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Satellite"
      })

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.8"},
        %{"category_id" => satellite.id, "target_weight" => "0.2"}
      ])

    allocation =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/allocation?classification_id=#{classification.id}"
      )

    assert %{"data" => data} = json_response(allocation, 200)
    assert data["total_value"] == "1200"

    assert [category, _satellite_row] = data["categories"]
    assert category["category_id"] == core.id
    assert category["market_value"] == "1200"
    assert category["actual_weight"] == "1"
    assert category["target_weight"] == "0.8"
    # actual - target (positive = overweight, ADR-0023): 1 - 0.8 = 0.2.
    assert category["drift_weight"] == "0.2"
    assert category["drift_value"] == "240"

    # Drill-down with display-only rebalancing hints (ADR-0023): the position
    # carries its quantity, its share of the category drift and the indicative
    # quantity to sell at the implied unit price (240 / 120 = 2). Positive =
    # sell; nothing is persisted or transmitted as an order.
    assert [position] = category["positions"]
    assert position["security_name"] == "Core Equity"
    assert position["quantity"] == "10"
    assert position["drift_value"] == "240"
    assert position["rebalance_quantity"] == "2"

    # The allocation carries a cash row (here cash is 0) and the Σ top level.
    assert data["cash"]["market_value"] == "0"
    assert data["cash"]["actual_weight"] == "0"
    assert data["cash"]["target_weight"] == "0"
    assert data["top_level_target_sum"] == "1"

    # ADR-0040 §4: the remainder and the drift base are in the payload, so an
    # agent never has to subtract to learn a plan is short on purpose, and never
    # reads drift without knowing what it is drift against.
    assert data["unallocated_remainder"] == "0"
    assert data["drift_basis"] == "full_plan"

    # Core has no children carrying a target, so its advisory child_target_sum is
    # null (issue #378): the consumer can tell "no comparison offered" apart from
    # "the children sum to zero".
    assert category["child_target_sum"] == nil
  end

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want each allocation row to carry the advisory sum of its direct children's
  # targets (child_target_sum) as a Decimal string,
  # so that I can flag target-tree inconsistency without recomputing it.
  #
  # Acceptance criteria:
  # - A parent row whose direct children carry targets exposes child_target_sum
  #   as a Decimal string (the sum of those children's targets).
  # - A row without child targets exposes child_target_sum as null.
  test "exposes the advisory child_target_sum per allocation row", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    {:ok, tech} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Tech",
        parent_id: core.id
      })

    {:ok, emerging} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Emerging",
        parent_id: core.id
      })

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.6"},
        %{"category_id" => tech.id, "target_weight" => "0.3"},
        %{"category_id" => emerging.id, "target_weight" => "0.2"}
      ])

    data =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/allocation?classification_id=#{classification.id}"
      )
      |> json_response(200)
      |> Map.fetch!("data")

    rows = Map.new(data["categories"], &{&1["category_id"], &1})

    # Core's direct children (Tech 0.3 + Emerging 0.2) sum to 0.5, rendered as a
    # Decimal string.
    core_row = rows[core.id]
    assert core_row["child_target_sum"] == "0.5"
    assert is_binary(core_row["child_target_sum"])

    # The leaf children have no targeted children of their own, so null.
    assert rows[tech.id]["child_target_sum"] == nil
    assert rows[emerging.id]["child_target_sum"] == nil
  end

  # User story:
  # As an API client (and the LLM I connect over MCP) steering a cash quote,
  # I want to set the portfolio's cash target and read the allocation cash row,
  # so that cash is part of the same SOLL/IST basis as the categories.
  #
  # Acceptance criteria:
  # - PATCH /portfolios/:id sets cash_target_weight; it is returned and feeds the
  #   allocation cash row and the Σ top level.
  # - The 100% basis is securities + counting cash, so a category percentage
  #   shrinks once cash is present.
  test "sets the cash target and reports it in the allocation cash row", %{conn: conn} do
    world = setup_world()
    %{portfolio: portfolio, classification: classification} = world

    # Add 120 EUR of counting cash on top of the (funded) 1200 EUR of securities:
    # basis becomes 1320; the core category is 1200/1320 and cash is 120/1320.
    deposit!(world, "120", ~D[2026-06-02])

    patched =
      patch_json(conn, "/api/v1/portfolios/#{portfolio.id}", %{
        "portfolio" => %{"cash_target_weight" => "0.05"}
      })

    assert %{"data" => updated} = json_response(patched, 200)
    assert updated["cash_target_weight"] == "0.05"

    data =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/allocation?classification_id=#{classification.id}"
      )
      |> json_response(200)
      |> Map.fetch!("data")

    assert data["total_value"] == "1320"
    assert data["cash"]["market_value"] == "120"
    assert data["cash"]["target_weight"] == "0.05"
    assert data["top_level_target_sum"] == "0.05"

    # ADR-0040, amendment of 2026-12-05, point 4 (S37 A2, R-027): the cash
    # target is a share of the whole and is never scaled, so the cash row
    # drifts by its actual weight minus the stored 0.05, and names that
    # target. Before, 0.05 was divided by the sum it alone made.
    assert data["cash"]["drift_target_weight"] == "0.05"

    assert Decimal.equal?(
             Decimal.new(data["cash"]["drift_weight"]),
             Decimal.sub(
               Decimal.div(Decimal.new("120"), Decimal.new("1320")),
               Decimal.new("0.05")
             )
           )

    [category] = data["categories"]
    # Shrunk from 1 (securities-only) to 1200/1320 once cash joins the basis.
    refute category["actual_weight"] == "1"
    # No category target: no target the drift was measured against.
    assert category["drift_target_weight"] == nil
  end

  # User story:
  # As an API client (and the LLM I connect over MCP) steering by a cash
  # target, alone or beside category targets,
  # I want each drift served with the target it was measured against,
  # so that I read "3 pp over" for 8 % of cash held against 5 % and never
  # divide to check a drift.
  #
  # Acceptance criteria (ADR-0040, amendment of 2026-12-05, points 4 to 6):
  # - A cash target alone: the cash row's drift_weight is actual − target.
  # - Short of 100 % with a cash target: a category's drift is measured
  #   against target × (1 − cash target) / (sum − cash target), served as
  #   drift_target_weight, a Decimal string; the cash row's against its own.
  test "the cash row drifts against its stored target, and a row names its drift target",
       %{conn: conn} do
    world = base_world()
    %{portfolio: portfolio} = world

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    {:ok, core} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    security = create_security!(name: "Core Equity", ticker: "CORE", asset_class: "equity")

    {:ok, _} =
      Classifications.assign_security(Actor.owner_ui(), security.id, classification.id, core.id)

    # 920 bought of 1000 deposited: 80 stays as cash, 8 % of the basis.
    deposit!(world, "1000", ~D[2026-01-01])
    buy!(world, security, quantity: "10", price: "92")
    put_quote!(security, ~D[2026-06-01], "92")

    patched =
      patch_json(conn, "/api/v1/portfolios/#{portfolio.id}", %{
        "portfolio" => %{"cash_target_weight" => "0.05"}
      })

    assert json_response(patched, 200)

    read = fn ->
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/allocation?classification_id=#{classification.id}"
      )
      |> json_response(200)
      |> Map.fetch!("data")
    end

    # A cash target alone (R-027: this read "92 pp below target").
    cash_only = read.()
    assert cash_only["total_value"] == "1000"
    assert cash_only["top_level_target_sum"] == "0.05"
    assert cash_only["cash"]["actual_weight"] == "0.08"
    assert cash_only["cash"]["target_weight"] == "0.05"
    assert cash_only["cash"]["drift_weight"] == "0.03"
    assert cash_only["cash"]["drift_target_weight"] == "0.05"
    assert cash_only["cash"]["drift_value"] == "30"
    # Nothing is scaled: the categories carry none of the sum.
    assert cash_only["drift_basis"] == "full_plan"
    assert [%{"drift_target_weight" => nil}] = cash_only["categories"]

    # Core 0.55 beside it: the sum is 0.6, and Core fills what the cash
    # target leaves, 0.55 × 0.95 / 0.55 = 0.95.
    set =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => [%{"category_id" => core.id, "target_weight" => "0.55"}]
      })

    assert json_response(set, 200)

    short = read.()
    assert short["top_level_target_sum"] == "0.6"
    assert short["unallocated_remainder"] == "0.4"
    assert short["drift_basis"] == "allocated_portion"

    assert [row] = short["categories"]
    assert row["target_weight"] == "0.55"
    assert row["actual_weight"] == "0.92"
    assert row["drift_target_weight"] == "0.95"
    assert row["drift_weight"] == "-0.03"
    assert row["drift_value"] == "-30"

    assert short["cash"]["drift_target_weight"] == "0.05"
    assert short["cash"]["drift_weight"] == "0.03"

    # A position without a target of its own names none.
    assert [%{"target_weight" => nil, "drift_target_weight" => nil}] = row["positions"]
  end

  test "requires classification_id for the allocation endpoint", %{conn: conn} do
    %{portfolio: portfolio} = setup_world()

    response =
      get_json(conn, "/api/v1/portfolios/#{portfolio.id}/allocation") |> json_response(422)

    assert response == %{"errors" => %{"classification_id" => ["is required"]}}
  end

  test "rejects an out-of-range target weight and deletes targets", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    rejected =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => [%{"category_id" => core.id, "target_weight" => "1.5"}]
      })

    assert %{"errors" => %{"target_weight" => [_ | _]}} = json_response(rejected, 422)

    stored =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => [%{"category_id" => core.id, "target_weight" => "0.5"}]
      })

    assert %{"data" => %{"targets" => [_]}} = json_response(stored, 200)

    deleted =
      delete_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets/#{core.id}")
      |> json_response(200)

    assert deleted == %{"data" => %{"deleted" => 1}}
  end

  test "rejects a malformed targets list with 422 instead of crashing", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = setup_world()

    response =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => [1]
      })

    assert %{"errors" => %{"targets" => [_ | _]}} = json_response(response, 422)
  end

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want clear 404/422 errors for unknown portfolios, missing fields and
  # cross-tree categories,
  # so that a bad targets request fails loudly instead of mis-filing a weight.
  #
  # Acceptance criteria:
  # - An unknown or non-numeric portfolio id returns 404 on index/set/delete.
  # - A set request without classification_id returns 422; without a targets
  #   list returns 422 ("must be a list").
  # - Setting a target against an unknown classification returns 404.
  # - A category from another classification returns 422 (category mismatch).
  # - GET targets scoped by classification_id returns only that tree's targets.
  test "returns 404 for an unknown or non-numeric portfolio", %{conn: conn} do
    assert get_json(conn, "/api/v1/portfolios/999999/targets") |> json_response(404) ==
             %{"errors" => %{"detail" => "not found"}}

    assert put_json(conn, "/api/v1/portfolios/not-a-number/targets", %{
             "classification_id" => 1,
             "targets" => []
           })
           |> json_response(404) == %{"errors" => %{"detail" => "not found"}}

    assert delete_json(conn, "/api/v1/portfolios/999999/targets/1")
           |> json_response(404) == %{"errors" => %{"detail" => "not found"}}
  end

  test "returns 404 deleting a target with a non-numeric category id", %{conn: conn} do
    %{portfolio: portfolio} = setup_world()

    assert delete_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets/not-a-number")
           |> json_response(404) == %{"errors" => %{"detail" => "not found"}}
  end

  test "requires classification_id and a targets list on set", %{conn: conn} do
    %{portfolio: portfolio, core: core} = setup_world()

    missing_classification =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "targets" => [%{"category_id" => core.id, "target_weight" => "0.5"}]
      })

    assert json_response(missing_classification, 422) ==
             %{"errors" => %{"classification_id" => ["is required"]}}

    %{classification: classification} = setup_world()

    not_a_list =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => "nope"
      })

    assert json_response(not_a_list, 422) == %{"errors" => %{"targets" => ["must be a list"]}}
  end

  test "returns 404 setting targets against an unknown classification", %{conn: conn} do
    %{portfolio: portfolio, core: core} = setup_world()

    response =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => 999_999,
        "targets" => [%{"category_id" => core.id, "target_weight" => "0.5"}]
      })

    assert json_response(response, 404) == %{"errors" => %{"detail" => "not found"}}
  end

  test "returns 422 for a category from another classification", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = setup_world()

    {:ok, other} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Regions"})

    {:ok, foreign} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: other.id,
        name: "Europe"
      })

    response =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => [%{"category_id" => foreign.id, "target_weight" => "0.5"}]
      })

    assert %{"errors" => %{"detail" => detail}} = json_response(response, 422)
    assert detail =~ "category does not belong"
  end

  test "scopes the targets index to one classification", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.7"}
      ])

    scoped =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}"
      )
      |> json_response(200)

    assert %{"data" => %{"targets" => [target]}} = scoped
    assert target["category_id"] == core.id

    # A different classification id scopes to an empty list.
    empty =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id + 999}"
      )
      |> json_response(200)

    assert empty == %{"data" => %{"targets" => []}}
  end

  # User story:
  # As an API client (and the LLM I connect over MCP) steering several coherent
  # plans,
  # I want the target read/write endpoints to accept a `view` parameter (ADR-0020),
  # so that I can store and read a separate SOLL plan per view without the plans
  # bleeding into each other.
  #
  # Acceptance criteria:
  # - PUT/GET targets with `view=<id>` write/read only that view's plan; the
  #   Gesamt plan (view omitted) stays untouched and independent.
  # - DELETE targets with `view=<id>` removes only that view's target.
  # - The plans are independent: a weight set under a view is invisible to Gesamt
  #   and vice versa.
  test "stores and reads a view-scoped target plan independently of Gesamt", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()
    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Stocks", include_all: true})

    # Gesamt plan: 0.4
    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [%{"category_id" => core.id, "target_weight" => "0.4"}]
    })

    # View plan: 0.9, scoped by the `view` param.
    set =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "view" => view.id,
        "targets" => [%{"category_id" => core.id, "target_weight" => "0.9"}]
      })

    assert %{"data" => %{"targets" => [target]}} = json_response(set, 200)
    assert target["target_weight"] == "0.9"
    assert is_binary(target["target_weight"])

    # Reading the view's plan returns only its 0.9.
    view_read =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}&view=#{view.id}"
      )
      |> json_response(200)

    assert %{"data" => %{"targets" => [%{"target_weight" => "0.9"}]}} = view_read

    # Reading Gesamt (view omitted) still returns 0.4 — the plans are independent.
    gesamt_read =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}"
      )
      |> json_response(200)

    assert %{"data" => %{"targets" => [%{"target_weight" => "0.4"}]}} = gesamt_read

    # Deleting the view's target leaves Gesamt's untouched.
    assert delete_json(
             conn,
             "/api/v1/portfolios/#{portfolio.id}/targets/#{core.id}?view=#{view.id}"
           )
           |> json_response(200) == %{"data" => %{"deleted" => 1}}

    assert get_json(
             conn,
             "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}&view=#{view.id}"
           )
           |> json_response(200) == %{"data" => %{"targets" => []}}

    gesamt_after =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}"
      )
      |> json_response(200)

    assert %{"data" => %{"targets" => [%{"target_weight" => "0.4"}]}} = gesamt_after
  end

  # User story:
  # As an API client reading the allocation under a view,
  # I want the SOLL side of the allocation to reflect that view's plan (ADR-0020),
  # so that the drift table steers against the view's coherent 100% plan, not the
  # Gesamt one.
  #
  # Acceptance criteria:
  # - GET allocation?view=<id> echoes the active view (#445) AND reports the
  #   view's plan target/drift, not the Gesamt plan's.
  test "allocation under a view reflects that view's SOLL plan", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()
    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Stocks", include_all: true})

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.4"}
      ])

    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [%{"category_id" => core.id, "target_weight" => "0.9"}],
        view: view.id
      )

    data =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/allocation?classification_id=#{classification.id}&view=#{view.id}"
      )
      |> json_response(200)
      |> Map.fetch!("data")

    # #445: the active view is echoed.
    assert data["view"] == %{"id" => view.id, "name" => "Stocks"}

    # SOLL side reflects the view's plan (0.9), not Gesamt's (0.4).
    [category] = data["categories"]
    assert category["target_weight"] == "0.9"
    assert category["actual_weight"] == "1"
    # actual - target (ADR-0023): 1 - 0.9 = 0.1 overweight.
    # ADR-0040 (#709): the view's plan allocates 0.9 and leaves 0.1 deliberately
    # unsteered, so Core's target renormalises to 0.9/0.9 = 1 against an actual
    # of 1 -> zero drift. The old +0.1 was exactly the unallocated share,
    # reported as overweight on the one category carrying a target. The subject
    # of this test -- that the VIEW's plan (0.9) steers rather than Gesamt's
    # (0.4) -- is asserted above and is unchanged.
    assert category["drift_weight"] == "0"
    assert data["top_level_target_sum"] == "0.9"
  end

  # User story:
  # As an API client (and the LLM I connect over MCP) steering a cash quote per
  # view,
  # I want to read and write the per-plan cash target over the API (ADR-0020 — it
  # moved out of the portfolio object),
  # so that each view's plan owns its own cash steering and the legacy portfolio
  # cash target keeps working as the Gesamt cash target.
  #
  # Acceptance criteria:
  # - PUT /portfolios/:id/cash_target sets the cash target; GET returns it; both
  #   accept `view` (omitted = Gesamt) and serialize the decimal as a string.
  # - A view's cash target is independent of the Gesamt cash target.
  # - The legacy portfolio PATCH `cash_target_weight` still works and reads back
  #   as the Gesamt cash target (back-compat).
  test "reads and writes the per-plan cash target with a view scope", %{conn: conn} do
    %{portfolio: portfolio} = setup_world()
    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Stocks", include_all: true})

    # No cash target yet on either plan.
    assert get_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target")
           |> json_response(200) == %{"data" => %{"cash_target_weight" => nil}}

    # Set the Gesamt cash target.
    gesamt =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target", %{
        "cash_target_weight" => "0.05"
      })

    assert %{"data" => %{"cash_target_weight" => "0.05"}} = json_response(gesamt, 200)

    # Set a different cash target on the view's plan.
    scoped =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target", %{
        "view" => view.id,
        "cash_target_weight" => "0.2"
      })

    assert %{"data" => %{"cash_target_weight" => weight}} = json_response(scoped, 200)
    assert weight == "0.2"
    assert is_binary(weight)

    # The two plans are independent.
    assert get_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target?view=#{view.id}")
           |> json_response(200) == %{"data" => %{"cash_target_weight" => "0.2"}}

    assert get_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target")
           |> json_response(200) == %{"data" => %{"cash_target_weight" => "0.05"}}

    # Back-compat: the legacy portfolio PATCH reads/writes the Gesamt cash target.
    patched =
      patch_json(conn, "/api/v1/portfolios/#{portfolio.id}", %{
        "portfolio" => %{"cash_target_weight" => "0.07"}
      })

    assert %{"data" => %{"cash_target_weight" => "0.07"}} = json_response(patched, 200)

    # The PATCH wrote the Gesamt cash target — the view's plan is untouched.
    assert get_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target")
           |> json_response(200) == %{"data" => %{"cash_target_weight" => "0.07"}}

    assert get_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target?view=#{view.id}")
           |> json_response(200) == %{"data" => %{"cash_target_weight" => "0.2"}}

    # Clearing with null is accepted.
    cleared =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target", %{
        "view" => view.id,
        "cash_target_weight" => nil
      })

    assert %{"data" => %{"cash_target_weight" => nil}} = json_response(cleared, 200)
  end

  # User story:
  # As an API client (and the LLM I connect over MCP) steering per position (#481),
  # I want to set SOLL targets on individual positions and read the category
  # roll-up over the API (ADR-0030),
  # so that the position-first SOLL model is machine-usable before the editor UI
  # ships.
  #
  # Acceptance criteria (ADR-0030, #481 slice 1):
  # - PUT /targets accepts a security_id in an entry and stores a position target
  #   (financials as strings); category-only writes are unchanged.
  # - GET /position_targets returns the position rows AND the per-category
  #   effective roll-up, surfacing an explicit/position conflict.
  # - DELETE /position_targets/:category_id/:security_id removes one position row.
  # - A position target for a security not under the category returns 422.
  test "stores, reads and deletes per-position targets through the API", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core, security: security} =
      setup_world()

    # A category target coexists with the position targets under it.
    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [%{"category_id" => core.id, "target_weight" => "0.6"}]
    })

    set =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => [
          %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.5"}
        ]
      })

    assert %{"data" => %{"targets" => [target]}} = json_response(set, 200)
    assert target["security_id"] == security.id
    assert target["target_weight"] == "0.5"

    # The category list endpoint stays category-only (back-compat).
    category_read =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}"
      )
      |> json_response(200)

    assert %{"data" => %{"targets" => [category_row]}} = category_read
    assert category_row["category_id"] == core.id
    assert category_row["security_id"] == nil
    assert category_row["target_weight"] == "0.6"

    # The position endpoint returns the position rows plus the effective roll-up.
    data =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/position_targets?classification_id=#{classification.id}"
      )
      |> json_response(200)
      |> Map.fetch!("data")

    # The row is self-sufficient (UAT polish round): it names its security so a
    # client does not need a second call to render "Core Equity 0.5".
    assert [%{"security_id" => psid, "security_name" => "Core Equity", "target_weight" => "0.5"}] =
             data["position_targets"]

    assert psid == security.id

    assert [effective] = data["effective_targets"]
    assert effective["category_id"] == core.id
    assert effective["explicit"] == "0.6"
    assert effective["position_sum"] == "0.5"
    assert effective["effective"] == "0.5"
    assert effective["conflict"] == true

    # Delete the single position row; the category row is untouched.
    deleted =
      delete_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/position_targets/#{core.id}/#{security.id}"
      )
      |> json_response(200)

    assert deleted == %{"data" => %{"deleted" => 1}}

    assert %{"data" => %{"position_targets" => [], "effective_targets" => []}} =
             get_json(conn, "/api/v1/portfolios/#{portfolio.id}/position_targets")
             |> json_response(200)

    assert %{"data" => %{"targets" => [_]}} =
             get_json(
               conn,
               "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}"
             )
             |> json_response(200)
  end

  # User story (#481 slice 2a, ADR-0030 — the owner's own words):
  # As an API client (and the LLM I connect over MCP),
  # I want the allocation to report position SOLL — including positions I do
  # not own yet, visible with IST 0 — and the category's EFFECTIVE target,
  # so that the machine-readable plan view matches what the owner steers.
  #
  # Acceptance criteria:
  # - Each allocation category carries `conflict` and `has_stale`; its
  #   `target_weight` is the effective target (position sum wins).
  # - Each position row carries `target_weight`, `drift_weight` (strings) and
  #   `held`; a SOLL-only row reports IST 0 and the indicative quantity at the
  #   latest quote (or null without a price). All decimals are strings.
  test "reports position SOLL and effective targets in the allocation", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core, security: security} =
      setup_world()

    next_buy = create_security!(name: "Next Buy", ticker: "NEXT", asset_class: "equity")
    put_quote!(next_buy, ~D[2026-06-01], "60")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        next_buy.id,
        classification.id,
        core.id
      )

    # Explicit category weight 0.6 plus position rows summing to 0.75: the
    # position sum steers and the conflict is surfaced (ADR-0030).
    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [%{"category_id" => core.id, "target_weight" => "0.6"}]
    })

    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [
        %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.5"},
        %{"category_id" => core.id, "security_id" => next_buy.id, "target_weight" => "0.25"}
      ]
    })

    data =
      get_json(
        conn,
        "/api/v1/portfolios/#{portfolio.id}/allocation?classification_id=#{classification.id}"
      )
      |> json_response(200)
      |> Map.fetch!("data")

    assert [category] = data["categories"]
    # The effective target (0.5 + 0.25), not the explicit 0.6; the mismatch is
    # flagged, and the Σ consumes the same effective value.
    assert category["target_weight"] == "0.75"
    assert category["conflict"] == true
    assert category["has_stale"] == false
    assert data["top_level_target_sum"] == "0.75"

    positions = Map.new(category["positions"], &{&1["security_name"], &1})

    # The held position with its own SOLL drift: actual 1 - 0.5 = 0.5 →
    # +600 EUR, sell 600 × 10 / 1200 = 5 units.
    held = positions["Core Equity"]
    assert held["held"] == true
    assert held["target_weight"] == "0.5"
    # ADR-0040 (#709): this plan allocates 0.75 and leaves 0.25 deliberately
    # unsteered, so the position target renormalises to the allocated portion --
    # 0.5/0.75 = 0.6666..., against an actual of 1 -> +0.3333... The old +0.5
    # was the phantom: it was exactly the unallocated 0.25 plus the real 0.25 of
    # overweight, indistinguishable from each other.
    #
    # The repeating decimal is carried in full and NOT rounded here: ADR-0016
    # computes and persists at full precision and rounds only at the human
    # display boundary, which the JSON API is not. The UI formats it.
    assert held["drift_weight"] == "0.3333333333333333333333333333333333"
    # 0.3333... x 1200 lands exactly on 400 EUR to move.
    assert held["drift_value"] == "400"
    # 400 EUR at the implied unit price of 120 -> 3.3333... units to sell.
    assert held["rebalance_quantity"] == "3.333333333333333333333333333333333"
    assert is_binary(held["target_weight"]) and is_binary(held["drift_weight"])

    # The not-yet-held position: IST 0, full underweight drift (-0.25 →
    # -300 EUR), indicative buy of 300 / 60 = 5 units at the latest quote.
    wanted = positions["Next Buy"]
    assert wanted["held"] == false
    assert wanted["quantity"] == "0"
    assert wanted["market_value"] == "0"
    assert wanted["weight"] == "0"
    assert wanted["target_weight"] == "0.25"
    # 0.25/0.75 = 0.3333... renormalised, unheld, so the full underweight.
    assert wanted["drift_weight"] == "-0.3333333333333333333333333333333333"
    assert wanted["drift_value"] == "-400"
    assert wanted["rebalance_quantity"] == "-6.666666666666666666666666666666667"
  end

  test "rejects a position target for a security not under the category with 422", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    # A security that is not assigned under Core.
    other = create_security!(name: "Unrelated", ticker: "UNRL", asset_class: "equity")

    response =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => [
          %{"category_id" => core.id, "security_id" => other.id, "target_weight" => "0.5"}
        ]
      })

    assert %{"errors" => %{"detail" => detail}} = json_response(response, 422)
    # UAT polish round: the 422 names BOTH ids so the operator can act on it
    # without re-deriving which entry was rejected.
    assert detail =~ "security #{other.id} is not under category #{core.id}"
    assert detail =~ "assign it there (or a descendant) first"
  end

  # User story:
  # As an API client whose position target carries no readable category_id,
  # I want the refusal to name category_id,
  # so that I correct my entry instead of assigning again a security that is
  # assigned correctly.
  #
  # Acceptance criteria:
  # - A position entry whose category_id is missing, null, empty, sent under
  #   another name or no id answers 422 with errors.category_id and no other
  #   key, exactly as a category entry of the same shape does. An id is a
  #   positive whole number, so 0 and -1 are none.
  # - The answer is the same once the plan holds a row for that position.
  # - Nothing of the batch is written: no plan is created, and a stored
  #   weight stays.
  test "a position target without a readable category_id is refused on category_id",
       %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core, security: security} =
      setup_world()

    path = "/api/v1/portfolios/#{portfolio.id}/targets"
    category_row = %{"category_id" => core.id, "target_weight" => "0.6"}

    put_batch = fn entries ->
      put_json(conn, path, %{"classification_id" => classification.id, "targets" => entries})
    end

    blank = ["can't be blank"]
    invalid = ["is invalid"]

    refused = [
      {"missing", %{}, blank},
      {"null", %{"category_id" => nil}, blank},
      {"empty", %{"category_id" => ""}, blank},
      {"under another name", %{"categoryId" => core.id}, blank},
      {"a name", %{"category_id" => "abc"}, invalid},
      {"a fraction", %{"category_id" => 1.5}, invalid},
      {"zero", %{"category_id" => 0}, invalid},
      {"zero as text", %{"category_id" => "0"}, invalid},
      {"below zero", %{"category_id" => -1}, invalid}
    ]

    refuse_each = fn state ->
      for {shape, named, messages} <- refused,
          {row, security} <- [{"category", %{}}, {"position", %{"security_id" => security.id}}] do
        entry = named |> Map.merge(security) |> Map.put("target_weight", "0.25")
        answer = put_batch.([category_row, entry]) |> json_response(422)

        assert {state, row, shape, answer} ==
                 {state, row, shape, %{"errors" => %{"category_id" => messages}}}
      end
    end

    refuse_each.("no plan yet")
    assert Targets.list_plans(portfolio.id) == []

    position_row = %{
      "category_id" => core.id,
      "security_id" => security.id,
      "target_weight" => "0.3"
    }

    assert put_batch.([position_row]) |> json_response(200)

    refuse_each.("the position has a row")
    assert Targets.list_targets(portfolio.id) == []
    assert [stored] = Targets.list_position_targets(portfolio.id)
    assert Decimal.equal?(stored.target_weight, Decimal.new("0.3"))
  end

  # User story:
  # As an API client (#481 fix round),
  # I want a present-but-garbage security_id to fail loudly with 422,
  # so that a malformed position write can never be silently coerced into a
  # category write that overwrites my stored category target.
  #
  # Acceptance criteria:
  # - A non-numeric string security_id returns 422.
  # - A float security_id (a JSON number like 12.5) returns 422.
  # - The stored category row is untouched and no position row appears.
  test "rejects a present-but-invalid security_id with 422 and leaves the category row untouched",
       %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [%{"category_id" => core.id, "target_weight" => "0.6"}]
    })

    for bad <- ["abc", 12.5] do
      response =
        put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
          "classification_id" => classification.id,
          "targets" => [
            %{"category_id" => core.id, "security_id" => bad, "target_weight" => "0.9"}
          ]
        })

      assert %{"errors" => %{"targets" => [message]}} = json_response(response, 422)
      assert message =~ "security_id"
    end

    # The category row still carries its original weight; no position row exists.
    assert %{"data" => %{"targets" => [%{"target_weight" => "0.6"}]}} =
             get_json(
               conn,
               "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}"
             )
             |> json_response(200)

    assert %{"data" => %{"position_targets" => []}} =
             get_json(conn, "/api/v1/portfolios/#{portfolio.id}/position_targets")
             |> json_response(200)
  end

  # User story:
  # As an API client (#481 fix round),
  # I want duplicate position rows for one security rejected with a helpful 422,
  # so that a plan never carries the same security steering two categories.
  test "rejects duplicate position entries for one security with 422", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core, security: security} =
      setup_world()

    response =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
        "classification_id" => classification.id,
        "targets" => [
          %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.3"},
          %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.4"}
        ]
      })

    assert %{"errors" => %{"detail" => detail}} = json_response(response, 422)
    assert detail =~ "one position row per security"

    assert %{"data" => %{"position_targets" => []}} =
             get_json(conn, "/api/v1/portfolios/#{portfolio.id}/position_targets")
             |> json_response(200)
  end

  # User story:
  # As an API client (#481 fix round),
  # I want stale position rows surfaced in the position-targets read,
  # so that a reclassified security's row is visibly steering its old category
  # instead of being silently miscounted or dropped.
  #
  # Acceptance criteria:
  # - Each position_targets row carries stale (false while the security sits
  #   under the stored category, true after it is reassigned elsewhere).
  # - Each effective_targets entry carries has_stale.
  test "surfaces stale position rows through the position-targets endpoint", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core, security: security} =
      setup_world()

    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [
        %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.5"}
      ]
    })

    data =
      get_json(conn, "/api/v1/portfolios/#{portfolio.id}/position_targets")
      |> json_response(200)
      |> Map.fetch!("data")

    assert [%{"stale" => false}] = data["position_targets"]
    assert [%{"has_stale" => false}] = data["effective_targets"]

    # Reassign the security to another category: the stored row goes stale.
    {:ok, edge} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Edge"
      })

    {:ok, _} =
      Classifications.assign_security(Actor.owner_ui(), security.id, classification.id, edge.id)

    data =
      get_json(conn, "/api/v1/portfolios/#{portfolio.id}/position_targets")
      |> json_response(200)
      |> Map.fetch!("data")

    assert [%{"stale" => true}] = data["position_targets"]
    assert [%{"has_stale" => true}] = data["effective_targets"]
  end

  test "rejects an out-of-range cash target with 422", %{conn: conn} do
    %{portfolio: portfolio} = setup_world()

    response =
      put_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target", %{
        "cash_target_weight" => "1.5"
      })

    assert %{"errors" => %{"cash_target_weight" => [_ | _]}} = json_response(response, 422)
  end

  # User story:
  # As an API client (and the LLM I connect over MCP) steering a cash quote,
  # I want a cash-target write that names no weight refused, and every other
  # one answered with what is stored,
  # so that a misspelt field never takes a stored target away unseen.
  #
  # Acceptance criteria:
  # - A body without `cash_target_weight`, empty or with the key misspelt,
  #   answers 422 on `cash_target_weight`, beside the row "cash", and leaves
  #   the target as stored, the Gesamt scope's and a view's.
  # - `null` clears the target, and so does a blank text; both answer null.
  # - A weight answers as GET reads it, not as it was spelled.
  # - A clear where nothing is stored stores nothing, in either spelling.
  test "a cash-target write without its weight is refused and keeps the stored target",
       %{conn: conn} do
    %{portfolio: portfolio} = setup_world()
    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Stocks", include_all: true})
    path = "/api/v1/portfolios/#{portfolio.id}/cash_target"

    for scope <- [%{}, %{"view" => view.id}] do
      stored = Map.put(scope, "cash_target_weight", "0.15")
      assert conn |> put_json(path, stored) |> json_response(200)

      for weightless <- [%{}, %{"cash_target_weigth" => "0.25"}] do
        body = Map.merge(scope, weightless)

        assert conn |> put_json(path, body) |> json_response(422) ==
                 %{"errors" => %{"cash_target_weight" => ["is required"], "row" => "cash"}}

        assert conn |> get_json("#{path}?#{URI.encode_query(scope)}") |> json_response(200) ==
                 %{"data" => %{"cash_target_weight" => "0.15"}}
      end
    end
  end

  test "a cash-target write answers the stored target, and a clear stores no empty one",
       %{conn: conn} do
    %{portfolio: portfolio} = setup_world()
    path = "/api/v1/portfolios/#{portfolio.id}/cash_target"
    weight = &(&1 |> json_response(200) |> get_in(["data", "cash_target_weight"]))
    put_weight = &weight.(put_json(conn, path, %{"cash_target_weight" => &1}))
    read = fn -> weight.(get_json(conn, path)) end

    for clear <- [nil, "", " "] do
      assert {clear, put_weight.(clear)} == {clear, nil}
      assert {clear, Repo.aggregate(TargetPlan, :count)} == {clear, 0}
    end

    for {sent, stored} <- [{"0.10", "0.1"}, {"1.5e-1", "0.15"}, {"+.25", "0.25"}] do
      assert {sent, put_weight.(sent), read.()} == {sent, stored, stored}
    end

    for clear <- [nil, "", " "] do
      assert put_weight.("0.15") == "0.15"
      assert {clear, put_weight.(clear), read.()} == {clear, nil, nil}
    end
  end

  test "returns 404 reading the cash target of an unknown portfolio", %{conn: conn} do
    assert get_json(conn, "/api/v1/portfolios/999999/cash_target")
           |> json_response(404) == %{"errors" => %{"detail" => "not found"}}
  end

  # User story:
  # As an API client,
  # I want a bad `view` parameter to fail with the existing structured error
  # contract on every target endpoint (ADR-0020, reusing #445's view_param),
  # so that a malformed or unknown view never crashes the request or silently
  # falls back to Gesamt.
  #
  # Acceptance criteria:
  # - A non-integer `view` returns 422 {view: ["is invalid"]}.
  # - An unknown `view` id returns 404.
  # - This holds across GET/PUT/DELETE targets and the cash-target endpoints.
  test "validates the view parameter on the target endpoints", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    bad = %{"errors" => %{"view" => ["is invalid"]}}
    missing = %{"errors" => %{"detail" => "not found"}}

    # GET targets
    assert get_json(
             conn,
             "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}&view=nope"
           )
           |> json_response(422) == bad

    assert get_json(
             conn,
             "/api/v1/portfolios/#{portfolio.id}/targets?classification_id=#{classification.id}&view=999999"
           )
           |> json_response(404) == missing

    # PUT targets
    assert put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
             "classification_id" => classification.id,
             "view" => "nope",
             "targets" => [%{"category_id" => core.id, "target_weight" => "0.5"}]
           })
           |> json_response(422) == bad

    assert put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
             "classification_id" => classification.id,
             "view" => 999_999,
             "targets" => [%{"category_id" => core.id, "target_weight" => "0.5"}]
           })
           |> json_response(404) == missing

    # DELETE targets
    assert delete_json(
             conn,
             "/api/v1/portfolios/#{portfolio.id}/targets/#{core.id}?view=nope"
           )
           |> json_response(422) == bad

    assert delete_json(
             conn,
             "/api/v1/portfolios/#{portfolio.id}/targets/#{core.id}?view=999999"
           )
           |> json_response(404) == missing

    # GET/PUT cash_target
    assert get_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target?view=nope")
           |> json_response(422) == bad

    assert put_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target", %{
             "view" => 999_999,
             "cash_target_weight" => "0.1"
           })
           |> json_response(404) == missing
  end

  # User story (#1133, answered by the Sprint 20 decision pass):
  # As the operator's agent restructuring a plan (ADR-0027),
  # I want the target writes to take the plan version they write,
  # so that I can duplicate the active plan, change the draft's category and
  # position targets, and activate it, as the SOLL editor does, while the
  # active plan keeps steering.
  #
  # Acceptance criteria:
  # - PUT /targets with "plan_id" writes that plan's category and position
  #   rows; the active plan is untouched. Without plan_id the active plan is
  #   written, as before.
  # - DELETE /targets/:category_id and DELETE /position_targets/... with
  #   ?plan_id= remove that plan's row only.
  # - An archived plan, a plan of another portfolio or an unknown one, a plan
  #   of another classification (on the set), a plan of another view than the
  #   one named, and a malformed plan_id each answer 422 on plan_id and write
  #   nothing.
  test "the target writes edit a draft by plan_id and refuse an archived plan", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core, security: security} =
      setup_world()

    pid = portfolio.id
    targets = "/api/v1/portfolios/#{pid}/targets"

    put_json(conn, targets, %{
      "classification_id" => classification.id,
      "targets" => [%{"category_id" => core.id, "target_weight" => "0.8"}]
    })
    |> json_response(200)

    [%{id: active_id}] = Targets.list_plans(pid, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active_id, %{name: "Draft"})

    weights = fn plan_id ->
      pid
      |> Targets.list_targets(plan: plan_id)
      |> Enum.concat(Targets.list_position_targets(pid, plan: plan_id))
      |> Enum.map(&{&1.category_id, &1.security_id, Decimal.to_string(&1.target_weight)})
      |> Enum.sort()
    end

    written =
      put_json(conn, targets, %{
        "classification_id" => classification.id,
        "plan_id" => draft.id,
        "targets" => [
          %{"category_id" => core.id, "target_weight" => "0.6"},
          %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.55"}
        ]
      })
      |> json_response(200)

    assert length(written["data"]["targets"]) == 2
    assert weights.(draft.id) == [{core.id, security.id, "0.55"}, {core.id, nil, "0.6"}]
    assert weights.(active_id) == [{core.id, nil, "0.8"}]

    # The reads keep following the active plan.
    assert [%{"target_weight" => "0.8"}] =
             get_json(conn, targets) |> json_response(200) |> get_in(["data", "targets"])

    assert delete_json(
             conn,
             "/api/v1/portfolios/#{pid}/position_targets/#{core.id}/#{security.id}?plan_id=#{draft.id}"
           )
           |> json_response(200) == %{"data" => %{"deleted" => 1}}

    assert delete_json(conn, "#{targets}/#{core.id}?plan_id=#{draft.id}")
           |> json_response(200) == %{"data" => %{"deleted" => 1}}

    assert weights.(draft.id) == []
    assert weights.(active_id) == [{core.id, nil, "0.8"}]

    # Activating the draft archives the old plan, which the writes refuse.
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), draft.id)
    archived = %{"plan_id" => ["is archived: activate it, or duplicate it into a draft"]}

    assert put_json(conn, targets, %{
             "classification_id" => classification.id,
             "plan_id" => active_id,
             "targets" => [%{"category_id" => core.id, "target_weight" => "0.1"}]
           })
           |> json_response(422) == %{"errors" => archived}

    assert delete_json(conn, "#{targets}/#{core.id}?plan_id=#{active_id}")
           |> json_response(422) == %{"errors" => archived}

    assert delete_json(
             conn,
             "/api/v1/portfolios/#{pid}/position_targets/#{core.id}/#{security.id}?plan_id=#{active_id}"
           )
           |> json_response(422) == %{"errors" => archived}

    assert weights.(active_id) == [{core.id, nil, "0.8"}]

    # A plan the request cannot write: another portfolio's, another
    # classification's, another view's, an unknown one, a malformed id.
    other = base_world(name: "Other Book", cash_name: "Other Cash", depot_name: "Other Depot")

    {:ok, other_plan} =
      Targets.ensure_plan(Actor.owner_ui(), other.portfolio.id, classification.id)

    {:ok, second_tree} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Second Tree"})

    {:ok, second_plan} = Targets.ensure_plan(Actor.owner_ui(), pid, second_tree.id)

    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Plan View", include_all: true})

    for {plan_id, view_id, message} <- [
          {other_plan.id, nil, "is not a plan of this portfolio"},
          {999_999_999, nil, "is not a plan of this portfolio"},
          {second_plan.id, nil, "is a plan of another classification"},
          {draft.id, view.id, "is a plan of another view"},
          {"twelve", nil, "is invalid"}
        ] do
      body =
        %{
          "classification_id" => classification.id,
          "plan_id" => plan_id,
          "targets" => [%{"category_id" => core.id, "target_weight" => "0.2"}]
        }
        |> then(&if(view_id, do: Map.put(&1, "view", view_id), else: &1))

      assert put_json(conn, targets, body) |> json_response(422) ==
               %{"errors" => %{"plan_id" => [message]}},
             inspect({plan_id, message})
    end

    assert delete_json(conn, "#{targets}/#{core.id}?plan_id=#{other_plan.id}")
           |> json_response(422) ==
             %{"errors" => %{"plan_id" => ["is not a plan of this portfolio"]}}

    assert weights.(draft.id) == []
  end

  # User story (#1185, Sprint 21 β2):
  # As the operator's agent restructuring a plan (ADR-0027),
  # I want the target reads to take the plan_id the writes take,
  # so that I can read a draft's category and position targets back between
  # portfolixir.plans.duplicate and portfolixir.plans.activate, and see how
  # far the holdings sit from the draft before I activate it.
  #
  # Acceptance criteria:
  # - GET /targets?plan_id= and GET /position_targets?plan_id= list that
  #   plan version's rows, and the position read's effective_targets roll up
  #   that plan; without plan_id both keep reading the view's active plan.
  # - With min_drift, a draft's drift_weight is the security's actual weight
  #   minus the draft's position target, as the allocation would compute it
  #   with the draft active: 1 - 0.6 = 0.4 here, where the active plan's is
  #   1 - 0.75 = 0.25 (the holding is the whole steering basis, and the cash
  #   target of 0.4 keeps both plans at or above 100%, so no renormalisation).
  #   Reading the draft's drift off the active plan breaks this.
  # - A view plan's draft read by plan_id alone (no view=) is measured in the
  #   plan's own view, against that view's cash target: with the draft's core
  #   and position targets at 0.4 and the view's cash at 0.1, the steered sum
  #   is 0.4 + 0.1 = 0.5 (ADR-0040), the position target renormalises to
  #   0.4 / 0.5 = 0.8 and the drift is 1 - 0.8 = 0.2; against Gesamt's cash of
  #   0.4 (Σ 0.8, 0.4 / 0.8 = 0.5) it would read 0.5.
  # - The drift basis says when it reads a draft, and names it; an active
  #   plan addressed by plan_id reads as before.
  # - The writes' refusals hold on both reads, each a 422 on plan_id: a
  #   malformed id, an unknown plan or another portfolio's, another
  #   classification's (beside a classification_id), another view's (beside a
  #   view) and an archived plan.
  test "the target reads take a draft's plan_id and refuse what the writes refuse",
       %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core, security: security} =
      setup_world()

    pid = portfolio.id
    targets = "/api/v1/portfolios/#{pid}/targets"
    positions = "/api/v1/portfolios/#{pid}/position_targets"

    put_json(conn, "/api/v1/portfolios/#{pid}/cash_target", %{"cash_target_weight" => "0.4"})
    |> json_response(200)

    put_json(conn, targets, %{
      "classification_id" => classification.id,
      "targets" => [
        %{"category_id" => core.id, "target_weight" => "0.8"},
        %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.75"}
      ]
    })
    |> json_response(200)

    [%{id: active_id}] = Targets.list_plans(pid, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active_id, %{name: "Draft"})

    put_json(conn, targets, %{
      "classification_id" => classification.id,
      "plan_id" => draft.id,
      "targets" => [
        %{"category_id" => core.id, "target_weight" => "0.65"},
        %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.6"}
      ]
    })
    |> json_response(200)

    category_weights = fn query ->
      get_json(conn, targets <> query)
      |> json_response(200)
      |> get_in(["data", "targets"])
      |> Enum.map(&{&1["category_id"], &1["target_weight"]})
    end

    assert category_weights.("") == [{core.id, "0.8"}]
    assert category_weights.("?plan_id=#{draft.id}") == [{core.id, "0.65"}]
    assert category_weights.("?plan_id=#{active_id}") == [{core.id, "0.8"}]

    assert category_weights.("?plan_id=#{draft.id}&classification_id=#{classification.id}") ==
             [{core.id, "0.65"}]

    read_positions = fn query ->
      get_json(conn, positions <> query) |> json_response(200) |> Map.fetch!("data")
    end

    draft_read = read_positions.("?plan_id=#{draft.id}")

    assert Enum.map(draft_read["position_targets"], &{&1["security_id"], &1["target_weight"]}) ==
             [{security.id, "0.6"}]

    assert [%{"explicit" => "0.65", "position_sum" => "0.6", "effective" => "0.6"}] =
             draft_read["effective_targets"]

    assert [%{"effective" => "0.75"}] = read_positions.("")["effective_targets"]

    drifts = fn data ->
      Enum.map(data["position_targets"], &{&1["security_id"], &1["drift_weight"]})
    end

    active_drift = read_positions.("?min_drift=0")
    draft_drift = read_positions.("?min_drift=0&plan_id=#{draft.id}")
    active_by_id = read_positions.("?min_drift=0&plan_id=#{active_id}")

    assert Decimal.equal?(Decimal.new(elem(hd(drifts.(active_drift)), 1)), Decimal.new("0.25"))
    assert Decimal.equal?(Decimal.new(elem(hd(drifts.(draft_drift)), 1)), Decimal.new("0.4"))
    assert drifts.(active_by_id) == drifts.(active_drift)

    refute active_drift["drift_basis"] =~ "draft"
    assert active_by_id["drift_basis"] == active_drift["drift_basis"]
    assert draft_drift["drift_basis"] =~ "plan_id #{draft.id} names a draft"
    assert String.starts_with?(draft_drift["drift_basis"], active_drift["drift_basis"])

    # A view plan's draft, read without view=: its drift is measured in the
    # plan's own view, against that view's cash target, not Gesamt's.
    {:ok, plan_view} =
      Buckets.create_view(Actor.owner_ui(), %{name: "Draft View", include_all: true})

    put_json(conn, "/api/v1/portfolios/#{pid}/cash_target", %{
      "cash_target_weight" => "0.1",
      "view" => plan_view.id
    })
    |> json_response(200)

    put_json(conn, targets, %{
      "classification_id" => classification.id,
      "view" => plan_view.id,
      "targets" => [
        %{"category_id" => core.id, "target_weight" => "0.8"},
        %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.75"}
      ]
    })
    |> json_response(200)

    [%{id: view_active_id}] =
      Targets.list_plans(pid, classification_id: classification.id, view: plan_view.id)

    {:ok, view_draft} =
      Targets.duplicate_plan(Actor.owner_ui(), view_active_id, %{name: "View Draft"})

    put_json(conn, targets, %{
      "classification_id" => classification.id,
      "view" => plan_view.id,
      "plan_id" => view_draft.id,
      "targets" => [
        %{"category_id" => core.id, "target_weight" => "0.4"},
        %{"category_id" => core.id, "security_id" => security.id, "target_weight" => "0.4"}
      ]
    })
    |> json_response(200)

    view_draft_drift = read_positions.("?min_drift=0&plan_id=#{view_draft.id}")

    # The draft sums to 0.5 with the view's cash target of 0.1, so its
    # position target fills what that cash target leaves (ADR-0040,
    # amendment of 2026-12-05, point 5; S37 A2): 0.4 × 0.9 / 0.4 = 0.9, and
    # the security, all of the basis, drifts by 1 − 0.9. It was 1 − 0.4 / 0.5
    # = 0.2 while the cash target was divided too. Against Gesamt's cash
    # target of 0.4 it would be 1 − 0.4 × 0.6 / 0.4 = 0.4.
    assert Decimal.equal?(
             Decimal.new(elem(hd(drifts.(view_draft_drift)), 1)),
             Decimal.new("0.1")
           )

    # The writes' refusals, on both reads.
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), draft.id)
    other = base_world(name: "Other Book", cash_name: "Other Cash", depot_name: "Other Depot")

    {:ok, other_plan} =
      Targets.ensure_plan(Actor.owner_ui(), other.portfolio.id, classification.id)

    {:ok, second_tree} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Second Tree"})

    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Plan View", include_all: true})

    for path <- [targets, positions],
        {query, message} <- [
          {"plan_id=#{active_id}", "is archived: activate it, or duplicate it into a draft"},
          {"plan_id=#{other_plan.id}", "is not a plan of this portfolio"},
          {"plan_id=999999999", "is not a plan of this portfolio"},
          {"plan_id=#{draft.id}&classification_id=#{second_tree.id}",
           "is a plan of another classification"},
          {"plan_id=#{draft.id}&view=#{view.id}", "is a plan of another view"},
          {"plan_id=twelve", "is invalid"}
        ] do
      assert get_json(conn, "#{path}?#{query}") |> json_response(422) ==
               %{"errors" => %{"plan_id" => [message]}},
             "#{path}?#{query}"
    end
  end

  # User story (#1185, Sprint 21 β2):
  # As the operator's agent reading a draft plan's drift before I activate it
  # (ADR-0027),
  # I want the position read's drift_basis to say that a short plan's targets
  # are renormalised, as the allocation renormalises them (ADR-0040),
  # so that I can reproduce the drift_weight from the basis it states.
  #
  # Acceptance criteria:
  # - A view plan's draft, read by plan_id alone, with Core at 0.9, a held
  #   position at 0.6 and an unheld one at 0.3, and no cash target in the
  #   view, steers 0.9 in all: each position target renormalises by 0.9, so
  #   the held security (the whole steering basis) drifts 1 - 0.6 / 0.9 =
  #   0.333… and the unheld one 0 - 0.3 / 0.9 = -0.333…, where "actual weight
  #   minus its position target" alone would give 0.4 and -0.3.
  # - drift_basis says so: "renormalised as the allocation renormalises a
  #   short plan (ADR-0040)", on the active plan's basis and on the draft's,
  #   which still names the draft.
  test "a short draft's drift is renormalised, and its drift_basis says so", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core, security: held} =
      setup_world()

    pid = portfolio.id
    targets = "/api/v1/portfolios/#{pid}/targets"

    unheld = create_security!(name: "Core Satellite", ticker: "CSAT", asset_class: "equity")

    {:ok, _} =
      Classifications.assign_security(Actor.owner_ui(), unheld.id, classification.id, core.id)

    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Short View", include_all: true})

    put_json(conn, targets, %{
      "classification_id" => classification.id,
      "view" => view.id,
      "targets" => [%{"category_id" => core.id, "target_weight" => "1"}]
    })
    |> json_response(200)

    [%{id: active_id}] =
      Targets.list_plans(pid, classification_id: classification.id, view: view.id)

    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active_id, %{name: "Short Draft"})

    put_json(conn, targets, %{
      "classification_id" => classification.id,
      "view" => view.id,
      "plan_id" => draft.id,
      "targets" => [
        %{"category_id" => core.id, "target_weight" => "0.9"},
        %{"category_id" => core.id, "security_id" => held.id, "target_weight" => "0.6"},
        %{"category_id" => core.id, "security_id" => unheld.id, "target_weight" => "0.3"}
      ]
    })
    |> json_response(200)

    data =
      get_json(conn, "/api/v1/portfolios/#{pid}/position_targets?min_drift=0&plan_id=#{draft.id}")
      |> json_response(200)
      |> Map.fetch!("data")

    drift = fn security ->
      data["position_targets"]
      |> Enum.find(&(&1["security_id"] == security.id))
      |> Map.fetch!("drift_weight")
      |> Decimal.new()
      |> Decimal.round(6)
    end

    assert Decimal.equal?(drift.(held), Decimal.new("0.333333"))
    assert Decimal.equal?(drift.(unheld), Decimal.new("-0.333333"))

    clause = "renormalised as the allocation renormalises a short plan (ADR-0040)"
    assert data["drift_basis"] =~ clause
    assert data["drift_basis"] =~ "plan_id #{draft.id} names a draft"

    active =
      get_json(conn, "/api/v1/portfolios/#{pid}/position_targets?min_drift=0&view=#{view.id}")
      |> json_response(200)
      |> Map.fetch!("data")

    assert active["drift_basis"] =~ clause
  end

  # User story (Sprint 37 closing act, A; ADR-0040, amendment of
  # 2026-12-05, point 6):
  # As the operator's agent reading position drifts with min_drift,
  # I want each row's drift served with the target it was measured against,
  # so that I do not subtract a row's target_weight from its actual weight
  # and find another drift than the one beside it.
  #
  # Acceptance criteria:
  # - With min_drift, a position row carries drift_target_weight, a Decimal
  #   string, beside target_weight and drift_weight: position targets of
  #   0.3, 0.1 and 0.1 with a cash target of 0.2 sum to 0.7, so 0.3 is
  #   compared as 0.3 × (1 − 0.2) / (0.7 − 0.2) = 0.48.
  # - drift_basis names the field.
  # - Without min_drift a row carries neither drift field, as before.
  test "min_drift serves each position's drift with the target it was measured against",
       %{conn: conn} do
    world = base_world()
    %{portfolio: portfolio} = world
    owner = Actor.owner_ui()

    {:ok, classification} = Classifications.create_classification(owner, %{name: "Strategy"})

    {:ok, core} =
      Classifications.create_category(owner, %{classification_id: classification.id, name: "Core"})

    # 500 bought of 1000 deposited: 30 %, 10 % and 10 % of the basis.
    deposit!(world, "1000", ~D[2026-01-01])

    [first, second, third] =
      for {name, ticker, price} <- [
            {"First Test Fund", "FTF", "30"},
            {"Second Test Fund", "STF", "10"},
            {"Third Test Fund", "TTF", "10"}
          ] do
        security = create_security!(name: name, ticker: ticker, asset_class: "equity")
        {:ok, _} = Classifications.assign_security(owner, security.id, classification.id, core.id)
        buy!(world, security, quantity: "10", price: price)
        put_quote!(security, ~D[2026-06-01], price)
        security
      end

    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [
        %{"category_id" => core.id, "security_id" => first.id, "target_weight" => "0.3"},
        %{"category_id" => core.id, "security_id" => second.id, "target_weight" => "0.1"},
        %{"category_id" => core.id, "security_id" => third.id, "target_weight" => "0.1"}
      ]
    })
    |> json_response(200)

    patch_json(conn, "/api/v1/portfolios/#{portfolio.id}", %{
      "portfolio" => %{"cash_target_weight" => "0.2"}
    })
    |> json_response(200)

    positions = "/api/v1/portfolios/#{portfolio.id}/position_targets"

    data =
      get_json(conn, positions <> "?min_drift=0") |> json_response(200) |> Map.fetch!("data")

    row = fn security ->
      Enum.find(data["position_targets"], &(&1["security_id"] == security.id))
    end

    assert row.(first)["target_weight"] == "0.3"
    assert row.(first)["drift_target_weight"] == "0.48"
    assert row.(first)["drift_weight"] == "-0.18"

    for security <- [second, third] do
      assert row.(security)["target_weight"] == "0.1"
      assert row.(security)["drift_target_weight"] == "0.16"
      assert row.(security)["drift_weight"] == "-0.06"
    end

    assert data["drift_basis"] =~
             "drift_weight = actual weight of the security in the steering basis"

    assert data["drift_basis"] =~
             "minus drift_target_weight, the row's position target as the allocation read " <>
               "compared it"

    plain = get_json(conn, positions) |> json_response(200) |> Map.fetch!("data")

    for plain_row <- plain["position_targets"] do
      refute Map.has_key?(plain_row, "drift_weight")
      refute Map.has_key?(plain_row, "drift_target_weight")
    end
  end

  # User story (#1301, Sprint 22):
  # As the operator's agent reading a plan version's targets by plan_id,
  # I want a malformed classification_id refused instead of dropped,
  # so that I never read the default classification's (or the plan's) rows
  # believing my filter held.
  #
  # Acceptance criteria:
  # - GET /targets and GET /position_targets answer 422
  #   errors.classification_id ["is invalid"] for a classification_id that is
  #   not a positive integer id, beside plan_id and alone, as the PUT does.
  # - An empty classification_id stays absent: the read answers 200 for the
  #   default scope.
  test "the target reads refuse a malformed classification_id with 422", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    pid = portfolio.id
    targets = "/api/v1/portfolios/#{pid}/targets"
    positions = "/api/v1/portfolios/#{pid}/position_targets"

    put_json(conn, targets, %{
      "classification_id" => classification.id,
      "targets" => [%{"category_id" => core.id, "target_weight" => "0.8"}]
    })
    |> json_response(200)

    [%{id: plan_id}] = Targets.list_plans(pid, classification_id: classification.id)

    for path <- [targets, positions],
        query <- [
          "plan_id=#{plan_id}&classification_id=abc",
          "plan_id=#{plan_id}&classification_id=0",
          "classification_id=abc",
          "classification_id=-3"
        ] do
      assert get_json(conn, "#{path}?#{query}") |> json_response(422) ==
               %{"errors" => %{"classification_id" => ["is invalid"]}},
             "#{path}?#{query}"
    end

    assert [%{"category_id" => category_id, "target_weight" => "0.8"}] =
             get_json(conn, "#{targets}?classification_id=&plan_id=#{plan_id}")
             |> json_response(200)
             |> get_in(["data", "targets"])

    assert category_id == core.id
  end

  # User story (Sprint 37 A1; #1484, finding R-003; ADR-0040, amendment of
  # 2026-12-05, points 1 to 3):
  # As the agent reading a plan whose parent category is left blank over
  # targeted children,
  # I want the allocation read to answer the sum the plan editor shows and to
  # say where each category's target comes from,
  # so that a portfolio held exactly on plan reads no drift and I never
  # re-derive a target from the tree.
  #
  # Acceptance criteria:
  # - Core 60 %, Satellite blank over 25 % and 15 %, held 600 / 250 / 150:
  #   `top_level_target_sum` "1", `unallocated_remainder` "0", `drift_basis`
  #   "full_plan", and every row's `drift_weight` and `drift_value` are zero.
  # - Satellite's `target_weight` is "0.40" with `target_source` "children";
  #   a row with a stored weight says "own".
  # - `deep_target_sum` stays in the payload and equals the sum minus the
  #   cash target.
  # - A category the plan does not name carries `target_source` null, and one
  #   steered by position rows says "positions".
  test "a blank parent counts with its children: sum 1, no drift, and each row names its target's source",
       %{conn: conn} do
    %{portfolio: portfolio} = world = base_world()

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    category = fn name, parent ->
      {:ok, category} =
        Classifications.create_category(Actor.owner_ui(), %{
          classification_id: classification.id,
          name: name,
          parent_id: parent && parent.id
        })

      category
    end

    core = category.("Core", nil)
    satellite = category.("Satellite", nil)
    sat_one = category.("Sat one", satellite)
    sat_two = category.("Sat two", satellite)

    deposit!(world, "1000", ~D[2026-01-01])

    held =
      for {name, ticker, filed_under, price} <- [
            {"Core fund", "COREF", core, "60"},
            {"One fund", "ONEF", sat_one, "25"},
            {"Two fund", "TWOF", sat_two, "15"}
          ] do
        security = create_security!(name: name, ticker: ticker, asset_class: "equity")

        {:ok, _} =
          Classifications.assign_security(
            Actor.owner_ui(),
            security.id,
            classification.id,
            filed_under.id
          )

        buy!(world, security, quantity: "10", price: price)
        put_quote!(security, ~D[2026-06-01], price)
        security
      end

    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [
        %{"category_id" => core.id, "target_weight" => "0.6"},
        %{"category_id" => sat_one.id, "target_weight" => "0.25"},
        %{"category_id" => sat_two.id, "target_weight" => "0.15"}
      ]
    })
    |> json_response(200)

    path = "/api/v1/portfolios/#{portfolio.id}/allocation?classification_id=#{classification.id}"
    %{"data" => data} = conn |> get_json(path) |> json_response(200)

    assert data["total_value"] == "1000"
    assert data["top_level_target_sum"] == "1"
    assert data["unallocated_remainder"] == "0"
    assert data["deep_target_sum"] == "1"
    assert data["drift_basis"] == "full_plan"

    rows = Map.new(data["categories"], &{&1["category_id"], &1})
    assert map_size(rows) == 4

    assert rows[satellite.id]["target_weight"] == "0.4"
    assert rows[satellite.id]["target_source"] == "children"
    assert rows[satellite.id]["child_target_sum"] == "0.4"
    assert rows[core.id]["target_source"] == "own"
    assert rows[sat_one.id]["target_source"] == "own"
    assert rows[sat_two.id]["target_source"] == "own"

    for {_id, row} <- rows do
      assert row["drift_weight"] == "0", row["name"]
      assert row["drift_value"] == "0", row["name"]
    end

    # Position rows steer Sat one from now on, at the same 25 %.
    [_core_fund, one_fund, _two_fund] = held

    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [
        %{"category_id" => sat_one.id, "security_id" => one_fund.id, "target_weight" => "0.25"}
      ]
    })
    |> json_response(200)

    %{"data" => data} = conn |> get_json(path) |> json_response(200)
    rows = Map.new(data["categories"], &{&1["category_id"], &1})

    assert rows[sat_one.id]["target_source"] == "positions"
    assert rows[satellite.id]["target_source"] == "children"
    assert rows[satellite.id]["target_weight"] == "0.4"
    assert data["top_level_target_sum"] == "1"

    # The cash target is added to the sum and left out of deep_target_sum.
    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target", %{
      "cash_target_weight" => "0.05"
    })
    |> json_response(200)

    %{"data" => data} = conn |> get_json(path) |> json_response(200)
    assert data["top_level_target_sum"] == "1.05"
    assert data["deep_target_sum"] == "1"

    # Core is held and no longer named by the plan: no target, from no source.
    conn
    |> delete_json("/api/v1/portfolios/#{portfolio.id}/targets/#{core.id}")
    |> json_response(200)

    %{"data" => data} = conn |> get_json(path) |> json_response(200)
    core_row = Enum.find(data["categories"], &(&1["category_id"] == core.id))

    assert Map.has_key?(core_row, "target_source")
    assert core_row["target_source"] == nil
    assert data["top_level_target_sum"] == "0.45"
    assert data["deep_target_sum"] == "0.4"
  end

  # User story (Sprint 37 A3; #1518 and #1519, findings R-012 and R-013;
  # ADR-0023, amendment of 2026-12-05):
  # As the agent reading the allocation of a plan that does not name every
  # held category,
  # I want a row without a target to carry no drift and no hint, and the row
  # to say whether it has a target,
  # so that I never read "sell all of it" for a holding the plan leaves
  # alone, and can tell a target of 0 % from no target.
  #
  # Acceptance criteria:
  # - Core 100 %, Loose held and not named, 500 each: Loose serves
  #   `has_target` false and null for `drift_weight` and `drift_value`, its
  #   position null for `drift_value` and `rebalance_quantity`; Core keeps
  #   its drift and its position's hint.
  # - `min_drift=` never selects the row without a target.
  # - The cash row serves `has_target` false and null for both drift fields
  #   while no cash target is stored.
  # - A stored 0 % is a target: Loose at 0 % serves `has_target` true and
  #   its actual weight as drift, and its position the hint; a stored cash
  #   target of 0 does the same on the cash row.
  test "a row without a target has no drift and no hint, and a stored 0 % is a target",
       %{conn: conn} do
    %{portfolio: portfolio} = world = base_world()

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    category = fn name ->
      {:ok, category} =
        Classifications.create_category(Actor.owner_ui(), %{
          classification_id: classification.id,
          name: name
        })

      category
    end

    core = category.("Core")
    loose = category.("Loose")

    # 1000 deposited, 500 into each fund: no cash is left.
    deposit!(world, "1000", ~D[2026-01-01])

    for {name, ticker, filed_under} <- [
          {"Core fund", "COREF", core},
          {"Loose fund", "LOOSF", loose}
        ] do
      security = create_security!(name: name, ticker: ticker, asset_class: "equity")

      {:ok, _} =
        Classifications.assign_security(
          Actor.owner_ui(),
          security.id,
          classification.id,
          filed_under.id
        )

      buy!(world, security, quantity: "10", price: "50")
      put_quote!(security, ~D[2026-06-01], "50")
    end

    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [%{"category_id" => core.id, "target_weight" => "1"}]
    })
    |> json_response(200)

    path = "/api/v1/portfolios/#{portfolio.id}/allocation?classification_id=#{classification.id}"

    read = fn path ->
      %{"data" => data} = conn |> get_json(path) |> json_response(200)
      {data, Map.new(data["categories"], &{&1["category_id"], &1})}
    end

    {data, rows} = read.(path)
    assert data["total_value"] == "1000"

    assert rows[loose.id]["actual_weight"] == "0.5"
    assert rows[loose.id]["target_weight"] == "0"
    assert Map.has_key?(rows[loose.id], "drift_weight")
    assert rows[loose.id]["drift_weight"] == nil
    assert rows[loose.id]["drift_value"] == nil
    assert rows[loose.id]["drift_target_weight"] == nil
    assert rows[loose.id]["has_target"] == false

    assert [%{"security_name" => "Loose fund"} = loose_fund] = rows[loose.id]["positions"]
    assert Map.has_key?(loose_fund, "rebalance_quantity")
    assert loose_fund["rebalance_quantity"] == nil
    assert loose_fund["drift_value"] == nil
    assert loose_fund["drift_weight"] == nil

    assert rows[core.id]["has_target"] == true
    assert rows[core.id]["drift_weight"] == "-0.5"
    assert rows[core.id]["drift_value"] == "-500"

    assert [%{"drift_value" => "-500", "rebalance_quantity" => "-10"}] =
             rows[core.id]["positions"]

    # No cash target is stored: the cash row has none, and no drift.
    assert data["cash"]["has_target"] == false
    assert data["cash"]["target_weight"] == "0"
    assert Map.has_key?(data["cash"], "drift_weight")
    assert data["cash"]["drift_weight"] == nil
    assert data["cash"]["drift_value"] == nil

    # The threshold never selects a row without a target.
    {filtered, filtered_rows} = read.(path <> "&min_drift=0.05")
    assert filtered["categories_total"] == 2
    assert Map.keys(filtered_rows) == [core.id]

    # A stored 0 % is a target, on the category and on the cash row.
    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/targets", %{
      "classification_id" => classification.id,
      "targets" => [%{"category_id" => loose.id, "target_weight" => "0"}]
    })
    |> json_response(200)

    put_json(conn, "/api/v1/portfolios/#{portfolio.id}/cash_target", %{
      "cash_target_weight" => "0"
    })
    |> json_response(200)

    {data, rows} = read.(path)

    assert rows[loose.id]["has_target"] == true
    assert rows[loose.id]["target_weight"] == "0"
    assert rows[loose.id]["drift_target_weight"] == "0"
    assert rows[loose.id]["drift_weight"] == "0.5"
    assert rows[loose.id]["drift_value"] == "500"
    assert [%{"drift_value" => "500", "rebalance_quantity" => "10"}] = rows[loose.id]["positions"]

    assert data["cash"]["has_target"] == true
    assert data["cash"]["target_weight"] == "0"
    assert data["cash"]["drift_target_weight"] == "0"
    assert data["cash"]["drift_weight"] == "0"
    assert data["cash"]["drift_value"] == "0"

    {_filtered, filtered_rows} = read.(path <> "&min_drift=0.05")
    assert Enum.sort(Map.keys(filtered_rows)) == Enum.sort([core.id, loose.id])
  end
end
