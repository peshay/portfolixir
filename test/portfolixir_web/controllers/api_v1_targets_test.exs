defmodule PortfolixirWeb.ApiV1TargetsTest do
  # The target routes of a portfolio: targets, position_targets and
  # cash_target. What a target write takes varies in
  # portfolios/targets_test.exs; the plan versions' own routes stand in
  # api_v1_plans_and_snapshots_test.exs, the allocation in
  # api_v1_allocation_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      hold!: 4,
      portfolio!: 1,
      put_targets!: 2,
      put_targets!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase,
    only: [api_conn: 0, api_data: 1, api_data: 2, api_errors: 2, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Repo

  # No row has it: it lies far above any id a test database reaches.
  @unknown 999_999_999

  # A tree with two categories and a security filed under the first, for a
  # portfolio that holds nothing.
  setup do
    tree = tree!("Strategy")
    [core, satellite] = for name <- ["Core", "Satellite"], do: category!(tree, name)
    security = create_security!(name: "Core Equity", ticker: nil)
    assign!(security, core)

    %{
      portfolio: portfolio!("Local Portfolio"),
      tree: tree,
      core: core,
      satellite: satellite,
      security: security
    }
  end

  defp url(%{portfolio: portfolio}, route), do: "/api/v1/portfolios/#{portfolio.id}/#{route}"

  defp row(category, weight), do: %{"category_id" => category.id, "target_weight" => weight}

  defp row(category, security, weight),
    do: category |> row(weight) |> Map.put("security_id", security.id)

  # Sends a batch of targets of the world's tree; `named` adds a view or a
  # plan to the body, or replaces what it holds.
  defp put_rows(world, rows, named \\ %{}) do
    body = Map.merge(%{"classification_id" => world.tree.id, "targets" => rows}, named)
    api_request(:put, url(world, "targets"), body)
  end

  defp stored!(world, rows, named \\ %{}),
    do: world |> put_rows(rows, named) |> json_response(200) |> get_in(["data", "targets"])

  # The status and the body of an answer.
  defp answer(conn), do: {conn.status, Jason.decode!(conn.resp_body)}

  # The targets stored for the whole portfolio or by `opts`, each as
  # `{category id, security id, weight}`.
  defp stored(%{portfolio: portfolio}, opts \\ []) do
    rows =
      Targets.list_targets(portfolio.id, opts) ++
        Targets.list_position_targets(portfolio.id, opts)

    for row <- rows, do: {row.category_id, row.security_id, digits(row.target_weight)}
  end

  defp active_plan!(%{portfolio: portfolio, tree: tree}, view \\ nil) do
    [plan | _] = Targets.list_plans(portfolio.id, classification_id: tree.id, view: view)
    plan
  end

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want to store target weights and read them back per view (ADR-0020),
  # so that I can keep a separate SOLL plan per view without the plans
  # bleeding into each other.
  #
  # Acceptance criteria:
  # - PUT answers the rows it stored, GET lists them, a classification_id
  #   narrows the list to that tree's; weights are strings.
  # - PUT, GET and DELETE with `view=<id>` write, read and remove that view's
  #   rows only; without one the whole portfolio's.
  test "targets are written, listed and deleted for the portfolio and for a view", world do
    %{portfolio: portfolio, tree: tree, core: core} = world
    regions = tree!("Regions")
    europe = category!(regions, "Europe")
    view = view!("Stocks", :all)
    targets = url(world, "targets")

    assert api_data(targets) == %{"targets" => []}

    json = fn category, weight ->
      %{
        "portfolio_id" => portfolio.id,
        "classification_id" => category.classification_id,
        "category_id" => category.id,
        "security_id" => nil,
        "target_weight" => weight
      }
    end

    assert stored!(world, [row(core, "0.4")]) == [json.(core, "0.4")]
    assert stored!(world, [row(europe, "1")], %{"classification_id" => regions.id})
    assert stored!(world, [row(core, "0.9")], %{"view" => view.id}) == [json.(core, "0.9")]

    lists = fn ->
      for query <- [
            [],
            [classification_id: tree.id],
            [classification_id: tree.id, view: view.id]
          ],
          do: api_data(targets, query)["targets"]
    end

    of_portfolio = [[json.(core, "0.4"), json.(europe, "1")], [json.(core, "0.4")]]
    assert lists.() == of_portfolio ++ [[json.(core, "0.9")]]

    for {query, left} <- [
          {"?view=#{view.id}", of_portfolio ++ [[]]},
          {"", [[json.(europe, "1")], [], []]}
        ] do
      deleted = answer(api_request(:delete, "#{targets}/#{core.id}#{query}"))
      assert {query, deleted, lists.()} == {query, {200, %{"data" => %{"deleted" => 1}}}, left}
    end
  end

  # User story (E25 S4, #889; #481; #1143, #945's API half):
  # As the operator's agent writing a plan's targets,
  # I want a batch with something wrong in it refused as a whole, with an
  # answer that says what to correct and in which row,
  # so that a malformed or endless write never lands half, and never as
  # another write than the one I sent.
  #
  # Acceptance criteria:
  # - A batch takes one row per category and one per assigned security, and
  #   never more than a fixed maximum.
  # - A refused weight names its row, a category's with security_id null; a
  #   refusal of the batch's shape names no row.
  # - A security_id that is no id is refused, not read as a category's row.
  # - A security filed elsewhere is named with the category, beside the way
  #   out.
  test "a refused batch of targets says what to correct and stores nothing", world do
    %{core: core, satellite: satellite, security: security} = world
    europe = category!(tree!("Regions"), "Europe")
    loose = create_security!(name: "Unrelated", ticker: nil)
    good = row(core, "0.5")
    # One row more than the tree's two categories and one security.
    position = row(core, security, "0.5")
    more = [good, row(satellite, "0.4"), position, position]
    endless = List.duplicate(good, Targets.max_batch() + 1)

    stored!(world, [row(core, "0.6")])
    mark = journal_mark()

    not_found = %{"detail" => "not found"}
    no_security = %{"targets" => ["security_id must be a positive integer or null"]}

    at_most = fn most ->
      rule = "at most #{most} rows per request: one per category and one per assigned security"
      %{"targets" => [rule]}
    end

    refused = [
      # what is wrong, the rows, what else the body names, status, errors
      {"no classification", [good], %{"classification_id" => nil}, 422,
       %{"classification_id" => ["is required"]}},
      {"no such classification", [good], %{"classification_id" => @unknown}, 404, not_found},
      {"no list", "nope", %{}, 422, %{"targets" => ["must be a list"]}},
      {"no objects", [1], %{}, 422,
       %{"targets" => ["must be a list of {category_id, target_weight} objects"]}},
      {"more rows than the tree takes", more, %{}, 422, at_most.(3)},
      {"more rows than any batch", endless, %{}, 422, at_most.(Targets.max_batch())},
      {"another tree's category", [good, row(europe, "0.5")], %{}, 422,
       %{"detail" => "category does not belong to the classification"}},
      {"a category twice", [good, good], %{}, 422,
       %{
         "detail" => "category #{core.id} appears more than once in this batch as a category row"
       }},
      {"a security twice", [row(core, security, "0.3"), row(core, security, "0.4")], %{}, 422,
       %{
         "detail" =>
           "a plan carries one position row per security: security #{security.id} already has " <>
             "a position target under a different category, or appears more than once in this " <>
             "batch"
       }},
      {"a security filed elsewhere", [row(core, loose, "0.5")], %{}, 422,
       %{
         "detail" =>
           "security #{loose.id} is not under category #{core.id} in this classification — " <>
             "assign it there (or a descendant) first, or file the target under its current " <>
             "category"
       }},
      {"a name as security_id", [row(core, %{id: "abc"}, "0.9")], %{}, 422, no_security},
      {"a fraction as security_id", [row(core, %{id: 12.5}, "0.9")], %{}, 422, no_security},
      {"a category's weight above 1", [good, row(satellite, "1.5")], %{}, 422,
       %{
         "target_weight" => ["must be less than or equal to 1"],
         "row" => %{"category_id" => satellite.id, "security_id" => nil}
       }},
      {"a position's weight too fine", [good, row(core, security, "0.1234567")], %{}, 422,
       %{
         "target_weight" => ["must have at most 6 decimal places"],
         "row" => %{"category_id" => core.id, "security_id" => security.id}
       }}
    ]

    answers =
      for {what, rows, named, status, errors} <- refused,
          do: {what, answer(put_rows(world, rows, named)), {status, %{"errors" => errors}}}

    assert Enum.reject(answers, fn {_what, got, expected} -> got == expected end) == []
    assert entries_since(mark) == []
    assert stored(world) == [{core.id, nil, "0.6"}]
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
  test "a position target without a readable category_id is refused on category_id", world do
    %{portfolio: portfolio, core: core, security: security} = world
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
          {kind, security} <- [{"category", %{}}, {"position", %{"security_id" => security.id}}] do
        entry = named |> Map.merge(security) |> Map.put("target_weight", "0.25")

        assert {state, kind, shape, answer(put_rows(world, [row(core, "0.6"), entry]))} ==
                 {state, kind, shape, {422, %{"errors" => %{"category_id" => messages}}}}
      end
    end

    refuse_each.("no plan yet")
    assert Targets.list_plans(portfolio.id) == []

    stored!(world, [row(core, security, "0.3")])

    refuse_each.("the position has a row")
    assert stored(world) == [{core.id, security.id, "0.3"}]
  end

  # User story (ADR-0020, reusing #445's view parameter):
  # As an API client,
  # I want a portfolio, a view or a category that does not exist, or that is
  # no id, answered in the one error shape on every target route,
  # so that a request never crashes and never falls back to another scope.
  #
  # Acceptance criteria:
  # - An unknown or malformed portfolio or category in the path answers 404,
  #   and so does an unknown view.
  # - A view that is no id answers 422 `{view: ["is invalid"]}`.
  test "each target route refuses a portfolio, a view and a category it does not find", world do
    %{portfolio: portfolio, core: core, security: security} = world
    stored!(world, [row(core, "0.6"), row(core, security, "0.5")])
    mark = journal_mark()

    not_found = {404, %{"errors" => %{"detail" => "not found"}}}
    invalid_view = {422, %{"errors" => %{"view" => ["is invalid"]}}}

    refused = [
      # what is wrong, the portfolio, the view, the answer
      {"an unknown portfolio", @unknown, %{}, not_found},
      {"no portfolio id", "abc", %{}, not_found},
      {"an unknown view", portfolio.id, %{"view" => @unknown}, not_found},
      {"no view id", portfolio.id, %{"view" => "nope"}, invalid_view}
    ]

    for {what, id, named, expected} <- refused do
      assert {what, answers(routes(world), id, named)} ==
               {what, for({route, _send} <- routes(world), do: {route, expected})}
    end

    for path <- [
          "targets/abc",
          "position_targets/abc/#{security.id}",
          "position_targets/#{core.id}/abc"
        ] do
      assert {path, answer(api_request(:delete, url(world, path)))} == {path, not_found}
    end

    assert entries_since(mark) == []
  end

  # Every target route of `world`: its name, and a function that sends the
  # request for a portfolio's id, a view or a plan added where the route
  # reads it, in the body of a PUT and in the query of the others.
  defp routes(%{tree: tree, core: core, security: security}) do
    targets = %{"classification_id" => tree.id, "targets" => [row(core, "0.1")]}

    read = fn route -> fn id, named -> get(api_conn(), route.(id), named) end end

    remove = fn route ->
      fn id, named -> api_request(:delete, "#{route.(id)}?#{URI.encode_query(named)}") end
    end

    write = fn route, body ->
      fn id, named -> api_request(:put, route.(id), Map.merge(body, named)) end
    end

    to = fn route -> &"/api/v1/portfolios/#{&1}/#{route}" end

    [
      {"GET targets", read.(to.("targets"))},
      {"PUT targets", write.(to.("targets"), targets)},
      {"DELETE targets", remove.(to.("targets/#{core.id}"))},
      {"GET position_targets", read.(to.("position_targets"))},
      {"DELETE position_targets", remove.(to.("position_targets/#{core.id}/#{security.id}"))},
      {"GET cash_target", read.(to.("cash_target"))},
      {"PUT cash_target", write.(to.("cash_target"), %{"cash_target_weight" => "0.1"})}
    ]
  end

  defp answers(routes, portfolio_id, named),
    do: for({route, send} <- routes, do: {route, answer(send.(portfolio_id, named))})

  # User story (ADR-0030, #481; UAT polish round; #481 fix round):
  # As an API client (and the LLM I connect over MCP) steering per position,
  # I want to set targets on single positions and read what they make of
  # their category,
  # so that the position-first plan is machine-usable, and a reclassified
  # security's row is visibly steering its old category instead of being
  # silently miscounted or dropped.
  #
  # Acceptance criteria:
  # - The category list names categories only; the position list names each
  #   row's security and the categories' effective targets, a conflict with
  #   the category's own weight among them.
  # - `stale` and `has_stale` say that the security left the category.
  # - DELETE removes the one position row and leaves the category's.
  test "position targets are read with what they make of their category", world do
    %{portfolio: portfolio, tree: tree, core: core, security: security} = world
    positions = url(world, "position_targets")
    category = %{"category_id" => core.id, "security_id" => nil, "target_weight" => "0.6"}

    position = %{
      "portfolio_id" => portfolio.id,
      "classification_id" => tree.id,
      "category_id" => core.id,
      "security_id" => security.id,
      "target_weight" => "0.5"
    }

    assert [_, ^position] = stored!(world, [row(core, "0.6"), row(core, security, "0.5")])
    assert [listed] = api_data(url(world, "targets"))["targets"]
    assert Map.take(listed, Map.keys(category)) == category

    read = fn stale ->
      %{
        "position_targets" => [
          Map.merge(position, %{"security_name" => "Core Equity", "stale" => stale})
        ],
        "position_targets_total" => 1,
        "effective_targets" => [
          %{
            "category_id" => core.id,
            "explicit" => "0.6",
            "position_sum" => "0.5",
            "effective" => "0.5",
            "conflict" => true,
            "has_stale" => stale
          }
        ],
        "min_drift" => nil,
        "drift_basis" => nil
      }
    end

    assert api_data(positions, classification_id: tree.id) == read.(false)
    assign!(security, world.satellite)
    assert api_data(positions) == read.(true)

    delete = "#{positions}/#{core.id}/#{security.id}"
    assert answer(api_request(:delete, delete)) == {200, %{"data" => %{"deleted" => 1}}}
    assert %{"position_targets" => [], "effective_targets" => []} = api_data(positions)
    assert stored(world) == [{core.id, nil, "0.6"}]
  end

  # User story (Sprint 37 closing act, A; #1185, Sprint 21 β2; ADR-0040,
  # amendment of 2026-12-05, point 6):
  # As the operator's agent reading position drifts with min_drift, of a
  # draft before I activate it too,
  # I want each row's drift served with the target it was measured against
  # and the basis named,
  # so that I can reproduce the drift from what the answer states.
  #
  # Acceptance criteria:
  # - With min_drift, a position row carries drift_target_weight beside
  #   target_weight and drift_weight, all strings: position targets of 0.3,
  #   0.1 and 0.1 with a cash target of 0.2 sum to 0.7, so 0.3 is compared as
  #   0.3 × (1 − 0.2) / (0.7 − 0.2) = 0.48.
  # - A draft is measured in its own view, against that view's cash target:
  #   0.2 and 0.2 beside 0.1 of cash are compared as 0.45 each.
  # - `drift_basis` names the field and the renormalisation, and the draft
  #   where one was read.
  test "min_drift serves each position's drift with the target it was measured against", world do
    %{core: core} = world
    world = Map.merge(world, base_world())
    deposit!(world, "1000", ~D[2026-01-01])

    # 500 of 1000 held: 30 %, 10 % and 10 % of the basis.
    [first, second, third] =
      for {name, value} <- [{"First", "300"}, {"Second", "100"}, {"Third", "100"}],
          do: hold!(world, core, name, value)

    put_targets!(world, [{core, first, "0.3"}, {core, second, "0.1"}, {core, third, "0.1"}])
    cash = url(world, "cash_target")
    assert api_request(:put, cash, %{"cash_target_weight" => "0.2"}).status == 200

    read = &api_data(url(world, "position_targets"), &1)

    drifts = fn data ->
      for row <- data["position_targets"] do
        {row["security_name"], row["target_weight"], Map.fetch!(row, "drift_target_weight"),
         Map.fetch!(row, "drift_weight")}
      end
    end

    active = read.(min_drift: "0")

    assert drifts.(active) == [
             {"First", "0.3", "0.48", "-0.18"},
             {"Second", "0.1", "0.16", "-0.06"},
             {"Third", "0.1", "0.16", "-0.06"}
           ]

    assert active["drift_basis"] =~ "minus drift_target_weight"

    assert active["drift_basis"] =~
             "renormalised as the allocation renormalises a short plan (ADR-0040)"

    refute active["drift_basis"] =~ "draft"

    assert %{"min_drift" => "0.1", "position_targets_total" => 3} =
             above = read.(min_drift: "0.1")

    assert drifts.(above) == [{"First", "0.3", "0.48", "-0.18"}]
    assert read.(min_drift: "0", plan_id: active_plan!(world).id) == active

    # A view's draft, read by its plan_id alone.
    view = view!("Stocks", :all)
    body = %{"cash_target_weight" => "0.1", "view" => view.id}
    assert api_request(:put, cash, body).status == 200
    put_targets!(world, [{core, first, "0.3"}, {core, second, "0.1"}], view: view)
    draft = draft!(active_plan!(world, view))
    put_targets!(world, [{core, first, "0.2"}, {core, second, "0.2"}], plan: draft.id)

    of_draft = read.(min_drift: "0", plan_id: draft.id)

    assert drifts.(of_draft) == [
             {"First", "0.2", "0.45", "-0.15"},
             {"Second", "0.2", "0.45", "-0.35"}
           ]

    assert String.starts_with?(of_draft["drift_basis"], active["drift_basis"])
    assert of_draft["drift_basis"] =~ "plan_id #{draft.id} names a draft"
  end

  defp draft!(plan) do
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), plan.id, %{name: "Draft"})
    draft
  end

  # User story (#1133, answered by the Sprint 20 decision pass; #1185,
  # Sprint 21 β2; ADR-0027):
  # As the operator's agent restructuring a plan,
  # I want the target routes to take the plan version they write or read,
  # so that I can duplicate the active plan, change the draft, read it back
  # and activate it, as the SOLL editor does, while the active plan keeps
  # steering.
  #
  # Acceptance criteria:
  # - With plan_id, PUT, GET and DELETE write, list and remove that plan's
  #   category and position rows, and the effective targets are that plan's.
  # - Without it they are the active plan's, as before.
  test "a draft's targets are written, read and deleted by its plan_id", world do
    %{tree: tree, core: core, security: security} = world
    stored!(world, [row(core, "0.8"), row(core, security, "0.75")])
    active = active_plan!(world)
    draft = draft!(active)
    targets = url(world, "targets")
    positions = url(world, "position_targets")

    # The category's weight, the position's, and the category's effective one.
    read = fn query ->
      %{"position_targets" => rows, "effective_targets" => effective} = api_data(positions, query)

      {for(row <- api_data(targets, query)["targets"], do: row["target_weight"]),
       for(row <- rows, do: row["target_weight"]),
       for(row <- effective, do: {row["explicit"], row["effective"]})}
    end

    of_active = {["0.8"], ["0.75"], [{"0.8", "0.75"}]}
    rows = [row(core, "0.65"), row(core, security, "0.6")]

    assert [%{"target_weight" => "0.65"}, %{"target_weight" => "0.6"}] =
             stored!(world, rows, %{"plan_id" => draft.id})

    for {query, expected} <- [
          {[plan_id: draft.id], {["0.65"], ["0.6"], [{"0.65", "0.6"}]}},
          {[plan_id: draft.id, classification_id: tree.id],
           {["0.65"], ["0.6"], [{"0.65", "0.6"}]}},
          {[plan_id: active.id], of_active},
          {[], of_active}
        ] do
      assert {query, read.(query)} == {query, expected}
    end

    for path <- ["#{positions}/#{core.id}/#{security.id}", "#{targets}/#{core.id}"] do
      assert {path, answer(api_request(:delete, "#{path}?plan_id=#{draft.id}"))} ==
               {path, {200, %{"data" => %{"deleted" => 1}}}}
    end

    assert read.(plan_id: draft.id) == {[], [], []}
    assert read.([]) == of_active
  end

  test "each target route refuses a plan_id it cannot write", world do
    %{portfolio: portfolio, tree: tree, core: core, security: security} = world
    stored!(world, [row(core, "0.8"), row(core, security, "0.75")])
    archived = active_plan!(world)
    draft = draft!(archived)
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), draft.id)

    ensure! = fn portfolio, tree ->
      {:ok, plan} = Targets.ensure_plan(Actor.owner_ui(), portfolio.id, tree.id)
      plan
    end

    view = view!("Plan view", :all)
    of_this_tree = %{"classification_id" => tree.id}

    refused = [
      # the plan, its id, what else the request names, the answer
      {"an archived plan", archived.id, %{},
       "is archived: activate it, or duplicate it into a draft"},
      {"another portfolio's", ensure!.(portfolio!("Other Book"), tree).id, %{},
       "is not a plan of this portfolio"},
      {"an unknown one", @unknown, %{}, "is not a plan of this portfolio"},
      {"no id", "twelve", %{}, "is invalid"},
      {"another view's", draft.id, %{"view" => view.id}, "is a plan of another view"},
      {"another tree's", ensure!.(portfolio, tree!("Second Tree")).id, of_this_tree,
       "is a plan of another classification"}
    ]

    mark = journal_mark()

    # A cash target is the view's, no plan's; a DELETE names no tree.
    of_a_plan = Enum.reject(routes(world), fn {route, _} -> route =~ "cash_target" end)
    of_a_tree = Enum.reject(of_a_plan, fn {route, _} -> route =~ "DELETE" end)

    for {what, plan_id, named, message} <- refused do
      routes = if named == of_this_tree, do: of_a_tree, else: of_a_plan
      expected = {422, %{"errors" => %{"plan_id" => [message]}}}

      assert {what, answers(routes, portfolio.id, Map.put(named, "plan_id", plan_id))} ==
               {what, for({route, _send} <- routes, do: {route, expected})}
    end

    assert entries_since(mark) == []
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
  test "the target reads refuse a malformed classification_id with 422", world do
    stored!(world, [row(world.core, "0.8")])
    plan_id = active_plan!(world).id

    for route <- ["targets", "position_targets"],
        tree_id <- ["abc", "0", "-3"],
        beside <- [[], [plan_id: plan_id]] do
      errors = api_errors(url(world, route), [classification_id: tree_id] ++ beside)

      assert {route, tree_id, beside, errors} ==
               {route, tree_id, beside, %{"classification_id" => ["is invalid"]}}
    end

    assert %{"targets" => [%{"target_weight" => "0.8"}]} =
             api_data(url(world, "targets"), classification_id: "", plan_id: plan_id)
  end

  # User story:
  # As an API client (and the LLM I connect over MCP) steering a cash quote per
  # view (ADR-0020),
  # I want to read and set the cash target scoped to a view, while the legacy
  # portfolio cash_target_weight field keeps reading/writing the whole
  # portfolio's cash target,
  # so that a view's coherent plan includes its own cash position without
  # breaking existing clients.
  #
  # Acceptance criteria:
  # - GET and PUT cash_target with `view=<id>` read and write that view's cash
  #   target, without one the whole portfolio's.
  # - PATCH portfolios/:id with cash_target_weight writes the latter.
  test "a cash target is a view's own, and the portfolio's field is the whole portfolio's",
       %{portfolio: portfolio} = world do
    view = view!("Stocks", :all)
    path = url(world, "cash_target")

    read = fn ->
      for query <- [[], [view: view.id]], do: api_data(path, query)["cash_target_weight"]
    end

    assert read.() == [nil, nil]

    for {body, expected} <- [
          {%{"cash_target_weight" => "0.2", "view" => view.id}, [nil, "0.2"]},
          {%{"cash_target_weight" => "0.05"}, ["0.05", "0.2"]}
        ] do
      assert answer(api_request(:put, path, body)) ==
               {200, %{"data" => Map.delete(body, "view")}}

      assert read.() == expected
    end

    patch = %{"portfolio" => %{"cash_target_weight" => "0.07"}}

    assert {200, %{"data" => %{"cash_target_weight" => "0.07"}}} =
             answer(api_request(:patch, "/api/v1/portfolios/#{portfolio.id}", patch))

    assert read.() == ["0.07", "0.2"]
  end

  # User story (#1143, #945's API half):
  # As an API client (and the LLM I connect over MCP) steering a cash quote,
  # I want a cash-target write that names no weight, or one the plan cannot
  # hold, refused, and every other one answered with what is stored,
  # so that a misspelt field never takes a stored target away unseen.
  #
  # Acceptance criteria:
  # - A body without `cash_target_weight`, empty or with the key misspelt,
  #   answers 422 on `cash_target_weight`, beside the row "cash", and leaves
  #   the target as stored, the Gesamt scope's and a view's. So does a weight
  #   out of range or finer than 6 decimal places.
  # - `null` clears the target, and so does a blank text; both answer null,
  #   and the other scope keeps its own.
  # - A weight answers as GET reads it, not as it was spelled.
  # - A clear where nothing is stored stores nothing, in either spelling.
  test "a cash-target write without its weight is refused and keeps the stored target", world do
    path = url(world, "cash_target")

    for scope <- [%{}, %{"view" => view!("Stocks", :all).id}] do
      stored = Map.put(scope, "cash_target_weight", "0.15")
      assert api_request(:put, path, stored).status == 200

      for {named, message} <- [
            {%{}, "is required"},
            {%{"cash_target_weigth" => "0.25"}, "is required"},
            {%{"cash_target_weight" => "1.5"}, "must be less than or equal to 1"},
            {%{"cash_target_weight" => "0.0500001"}, "must have at most 6 decimal places"}
          ] do
        errors = %{"cash_target_weight" => [message], "row" => "cash"}

        assert {named, answer(api_request(:put, path, Map.merge(scope, named)))} ==
                 {named, {422, %{"errors" => errors}}}

        assert {named, api_data(path, scope)} == {named, %{"cash_target_weight" => "0.15"}}
      end
    end
  end

  test "a cash-target write answers the stored target, and a clear stores no empty one", world do
    path = url(world, "cash_target")
    whole = %{}
    view = %{"view" => view!("Stocks", :all).id}

    # The whole portfolio's cash target, the view's.
    read = fn -> for scope <- [whole, view], do: api_data(path, scope)["cash_target_weight"] end

    put_weight = fn scope, weight ->
      {200, %{"data" => data}} =
        answer(api_request(:put, path, Map.put(scope, "cash_target_weight", weight)))

      Map.fetch!(data, "cash_target_weight")
    end

    for scope <- [whole, view], clear <- [nil, "", " "] do
      assert {scope, clear, put_weight.(scope, clear)} == {scope, clear, nil}
      assert {scope, clear, Repo.aggregate(TargetPlan, :count)} == {scope, clear, 0}
    end

    for {sent, stored} <- [{"0.10", "0.1"}, {"1.5e-1", "0.15"}, {"+.25", "0.25"}] do
      assert {sent, put_weight.(whole, sent), read.()} == {sent, stored, [stored, nil]}
    end

    for {scope, left} <- [{whole, [nil, "0.2"]}, {view, ["0.15", nil]}],
        clear <- [nil, "", " "] do
      assert {put_weight.(whole, "0.15"), put_weight.(view, "0.2")} == {"0.15", "0.2"}
      assert {scope, clear, put_weight.(scope, clear), read.()} == {scope, clear, nil, left}
    end
  end

  # E25 S4, G11: an agent reads the bound where it builds the call. That the
  # companion's validator takes what this schema names stands in
  # mcp-server/test/published.test.ts.
  test "the MCP companion's schema names the API's most rows of a batch" do
    source = File.read!("mcp-server/src/tools.ts")
    [schema] = Regex.run(~r/const targetsSetSchema = \{.*?\n\};/s, source)
    [_, most] = Regex.run(~r/maxItems: ([\d_]+)/, schema)

    assert most |> String.replace("_", "") |> String.to_integer() == Targets.max_batch()
  end
end
