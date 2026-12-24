defmodule Portfolixir.Portfolios.PlanVersionsTest do
  # A plan as a version among others (ADR-0027): duplicated, activated,
  # renamed, listed, deleted. What a plan holds stands in targets_test.exs,
  # one save of the plan editor in targets_edit_plan_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      category!: 2,
      create_security!: 1,
      portfolio!: 1,
      put_targets!: 2,
      put_targets!: 3,
      tree!: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios.Target
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Portfolios.Targets

  # No row has it: the ids start at 1.
  @unknown 0

  setup do
    tree = tree!("Strategy")

    %{
      portfolio: portfolio!("Local Portfolio"),
      tree: tree,
      core: category!(tree, "Core"),
      satellite: category!(tree, "Satellite")
    }
  end

  defp owner, do: Actor.owner_ui()

  # Core's target saved, and the active plan it stands in.
  defp plan!(%{core: core} = world, weight, opts \\ []) do
    [target] = put_targets!(world, [{core, weight}], opts)
    {:ok, plan} = Targets.fetch_plan(target.plan_id)
    plan
  end

  defp copy!(plan, attrs \\ %{}) do
    {:ok, %TargetPlan{} = copy} = Targets.duplicate_plan(owner(), plan, attrs)
    copy
  end

  defp activate!(plan) do
    {:ok, %TargetPlan{status: "active"} = active} = Targets.activate_plan(owner(), plan)
    active
  end

  defp delete!(plan) do
    {:ok, %TargetPlan{}} = Targets.delete_plan_version(owner(), plan)
  end

  # The versions of the world's tree, in the order they are listed.
  defp versions(%{portfolio: portfolio, tree: tree}, opts \\ []),
    do: Targets.list_plans(portfolio.id, [classification_id: tree.id] ++ opts)

  defp weights(portfolio, opts) do
    for target <- Targets.list_targets(portfolio.id, opts),
        do: {target.category_id, digits(target.target_weight)}
  end

  # User story (Sprint 37 L1, R-136):
  # As a maintainer of the targets context,
  # I want the cash target's read and write to take a view and nothing else,
  # so that no caller can store or read a cash target on a plan version.
  #
  # Acceptance criteria:
  # - `plan:` and `classification_id:` are refused on both functions.
  test "the cash target is addressed by its view only", world do
    %{portfolio: portfolio, tree: tree} = world
    plan = plan!(world, "0.6")

    for opts <- [[plan: plan.id], [classification_id: tree.id]] do
      assert_raise ArgumentError, fn ->
        Targets.set_cash_target(owner(), portfolio.id, Decimal.new("0.1"), opts)
      end

      assert_raise ArgumentError, fn -> Targets.get_cash_target(portfolio.id, opts) end
    end

    assert Targets.list_plans(portfolio.id) == [plan]
    assert {plan.cash_target_weight, Targets.get_cash_target(portfolio.id)} == {nil, nil}
  end

  # User story (Sprint 37 L1, R-136; ADR-0027, note of 2026-12-05):
  # As the operator or an agent who duplicates a plan to edit it,
  # I want the copy to carry the target weights and no cash target,
  # so that no version holds a cash figure that steers nothing: the cash
  # target is the view's, stored once per view.
  #
  # Acceptance criteria:
  # - The draft carries the source's targets.
  # - It carries no cash target, also where the source's row still holds
  #   one in the column no door writes any more.
  # - The view's cash target is as it was.
  test "a duplicate is a draft with the plan's targets and no cash target", world do
    %{portfolio: portfolio, core: core, satellite: satellite} = world
    [%{plan_id: id} | _] = put_targets!(world, [{core, "0.6"}, {satellite, "0.3"}])
    :ok = Targets.set_cash_target(owner(), portfolio.id, Decimal.new("0.1"))

    # A row written before Sprint 37 through the per-version branch.
    {:ok, plan} = Targets.fetch_plan(id)
    plan = overwrite!(plan, cash_target_weight: Decimal.new("0.2"))
    copy = copy!(plan.id, %{name: "Plan 2027"})

    assert {copy.name, copy.status, copy.view_id, copy.cash_target_weight} ==
             {"Plan 2027", "draft", nil, nil}

    assert weights(portfolio, plan: copy.id) == [{core.id, "0.6"}, {satellite.id, "0.3"}]
    assert digits(Targets.get_cash_target(portfolio.id)) == "0.1"
  end

  # User story (E25 S4, G17 and G24, #889):
  # As an operator whose plan has a long name written with combining marks,
  # I want to duplicate the plan without typing a new name,
  # so that the default copy name never makes the duplicate fail.
  #
  # Acceptance criteria:
  # - The default name is the source's with " (copy)", cut to the 120 code
  #   points a plan's name may have.
  test "a duplicate without a name is named after its source, within the bound", world do
    plan = plan!(world, "0.5")
    # One grapheme, three code points.
    mark = "e\u0301\u0301"

    for {name, copied} <- [
          {"Growth", "Growth (copy)"},
          {"X" <> String.duplicate(mark, 39), "X" <> String.duplicate(mark, 39) <> " ("},
          {String.duplicate(mark, 40), String.duplicate(mark, 40)}
        ] do
      assert {:ok, %TargetPlan{name: ^name}} = Targets.rename_plan(owner(), plan.id, name)
      assert copy!(plan.id).name == copied
    end
  end

  # User story (Andi, 2026-07-16, ADR-0027):
  # As a local portfolio maintainer who wants to restructure my allocation plan,
  # I want to duplicate a plan into a named draft, edit the draft while the old
  # plan stays visible, and activate the draft when I commit to the new strategy,
  # so that old and new plan coexist and every plan write is auditable.
  #
  # Acceptance criteria:
  # - Activating a version archives the one of its portfolio, view and tree
  #   that was active, so a scope has one active plan; the other views' plans
  #   stay as they are.
  # - An archived version is activated like a draft.
  # - Activating the active version writes and journals nothing.
  test "an activation archives the scope's active version and nothing else", world do
    view = view!("Stocks", :all)

    [{whole, whole_a, whole_b}, {_of_view, view_a, _view_b}] =
      for scope <- [nil, view] do
        plan = plan!(world, "0.8", view: scope)
        {plan, copy!(plan, %{name: "A"}), copy!(plan, %{name: "B"})}
      end

    # The first version's status, A's and B's, in the whole portfolio and in
    # the view.
    read = fn ->
      for scope <- [nil, view] do
        by_name = Map.new(versions(world, view: scope), &{&1.name, &1.status})
        {by_name["Plan"], by_name["A"], by_name["B"]}
      end
    end

    fresh = {"active", "draft", "draft"}
    assert read.() == [fresh, fresh]

    for {what, version, journaled, in_whole, in_view} <- [
          {"a draft", whole_a, 2, {"archived", "active", "draft"}, fresh},
          {"the other draft", whole_b, 2, {"archived", "archived", "active"}, fresh},
          {"the active version", whole_b, 0, {"archived", "archived", "active"}, fresh},
          {"an archived version", whole, 2, {"active", "archived", "archived"}, fresh},
          {"a view's draft", view_a, 2, {"active", "archived", "archived"},
           {"archived", "active", "draft"}}
        ] do
      mark = journal_mark()
      assert activate!(version.id).id == version.id

      assert {what, length(entries_since(mark)), read.()} ==
               {what, journaled, [in_whole, in_view]}
    end
  end

  # Acceptance criteria:
  # - Reads and the allocation engine consume only the active plan: a draft's
  #   targets are read once it is activated, and a view whose only plan is a
  #   draft has none.
  test "a draft is read by nobody until it is activated", world do
    %{portfolio: portfolio, tree: tree, core: core, satellite: satellite} = world
    draft = world |> plan!("0.5") |> copy!(%{name: "Draft"})
    put_targets!(world, [{satellite, "0.4"}], plan: draft.id)

    assert weights(portfolio, classification_id: tree.id) == [{core.id, "0.5"}]

    activate!(draft.id)

    assert weights(portfolio, classification_id: tree.id) ==
             [{core.id, "0.5"}, {satellite.id, "0.4"}]

    view = view!("Stocks", :all)
    assert copy!(draft.id, %{name: "Of the view", view_id: view.id}).view_id == view.id
    refute Targets.plan_exists?(portfolio.id, tree.id, view: view.id)
  end

  # Acceptance criteria:
  # - Every write of a plan and of its targets is journaled (ADR-0017), a
  #   status with the one before it; the guard trigger refuses one that
  #   bypasses the journal.
  test "a version's life is journaled, and no write goes past the journal", world do
    %{portfolio: portfolio} = world
    mark = journal_mark()

    plan = plan!(world, "0.7")
    copy = copy!(plan.id, %{name: "Copy"})
    activate!(copy.id)
    {:ok, _} = Targets.rename_plan(owner(), copy.id, "Plan 2027")
    delete!(plan.id)

    images = fn entry -> {entry.before["status"], entry.after["status"]} end

    assert for(
             entry <- entries_since(mark),
             do: {entry.resource_type, entry.operation, images.(entry)}
           ) == [
             {"target_plan", :create, {nil, "active"}},
             {"target", :upsert, {nil, nil}},
             {"target_plan", :create, {nil, "draft"}},
             {"target", :create, {nil, nil}},
             {"target_plan", :update, {"active", "archived"}},
             {"target_plan", :update, {"draft", "active"}},
             {"target_plan", :update, {"active", "active"}},
             {"target", :delete, {nil, nil}},
             {"target_plan", :delete, {"archived", nil}}
           ]

    assert_raise Postgrex.Error, ~r/journal actor/i, fn ->
      Repo.insert!(%TargetPlan{portfolio_id: portfolio.id, status: "draft"})
    end
  end

  test "a version is active, a draft or archived, and nothing else", world do
    plan = plan!(world, "0.5")

    for {status, errors} <- [
          {"active", %{}},
          {"draft", %{}},
          {"archived", %{}},
          {"retired", %{status: ["is invalid"]}},
          {nil, %{status: ["can't be blank"]}}
        ] do
      assert {status, errors_on(TargetPlan.changeset(plan, %{status: status}))} ==
               {status, errors}
    end

    assert_raise Postgrex.Error, ~r/portfolio_target_plans_status_check/, fn ->
      overwrite!(plan, status: "retired")
    end
  end

  # User story (Sprint 37 closing act, L; ADR-0027, note of 2026-12-05):
  # As an agent that takes a plan id from the plans read,
  # I want the functions of a version to refuse the row a view's cash target
  # is stored on,
  # so that deleting, copying, activating or renaming "a plan" can never
  # take the view's cash target with it.
  test "an unknown id and the row of a view's cash target are no version", world do
    %{portfolio: portfolio} = world
    :ok = Targets.set_cash_target(owner(), portfolio.id, Decimal.new("0.05"))
    [%TargetPlan{classification_id: nil} = cash_row] = Targets.list_plans(portfolio.id)
    mark = journal_mark()

    for {what, id} <- [{"no row", @unknown}, {"the cash target's row", cash_row.id}],
        {how, answer} <- [
          {"duplicated", Targets.duplicate_plan(owner(), id)},
          {"activated", Targets.activate_plan(owner(), id)},
          {"renamed", Targets.rename_plan(owner(), id, "Mine")},
          {"deleted", Targets.delete_plan_version(owner(), id)}
        ] do
      assert {what, how, answer} == {what, how, {:error, :not_found}}
    end

    assert Targets.fetch_plan(@unknown) == {:error, :not_found}
    assert entries_since(mark) == []
    assert Targets.list_plans(portfolio.id) == [cash_row]
  end

  test "a version is renamed, but not to a blank", world do
    plan = plan!(world, "0.5")

    for {name, answer, stored} <- [
          {" Plan 2027 ", :ok, "Plan 2027"},
          {"   ", {:error, :invalid_name}, "Plan 2027"}
        ] do
      renamed = Targets.rename_plan(owner(), plan.id, name)
      assert {name, with({:ok, _plan} <- renamed, do: :ok)} == {name, answer}
      assert {name, Enum.map(versions(world), & &1.name)} == {name, [stored]}
    end
  end

  test "a write names a version of its own portfolio and tree", world do
    %{portfolio: portfolio, tree: tree, core: core} = world
    regions = tree!("Regions")
    europe = category!(regions, "Europe")
    plan = plan!(world, "0.5")
    mark = journal_mark()

    for {what, portfolio_id, tree_id, category} <- [
          {"another portfolio's", portfolio!("Other").id, tree.id, core},
          {"another tree's", portfolio.id, regions.id, europe}
        ] do
      entries = [%{category_id: category.id, target_weight: "0.4"}]
      answer = Targets.set_targets(owner(), portfolio_id, tree_id, entries, plan: plan.id)
      assert {what, answer} == {what, {:error, :plan_mismatch}}
    end

    assert Enum.reject(entries_since(mark), &(&1.resource_type == "portfolio")) == []
    assert weights(portfolio, plan: plan.id) == [{core.id, "0.5"}]
  end

  # An empty plan (a plan row without targets) is not "no plan at all"
  # (ADR-0020), and each scope has its own.
  test "ensure_plan materialises an empty active plan of the scope it names", world do
    %{portfolio: portfolio, tree: tree} = world
    view = view!("Stocks", :all)
    planned? = &Targets.plan_exists?(portfolio.id, tree.id, &1)

    for {scope, opts, others} <- [
          {"the whole portfolio", [], [view: view]},
          {"a view", [view: view], []}
        ] do
      refute planned?.(opts), scope

      {:ok, %TargetPlan{status: "active"} = plan} =
        Targets.ensure_plan(owner(), portfolio.id, tree.id, opts)

      assert {scope, planned?.(opts), planned?.(others)} == {scope, true, false}
      assert Targets.list_targets(portfolio.id, opts) == []

      # Idempotent: a second ensure returns the same row.
      {:ok, same} = Targets.ensure_plan(owner(), portfolio.id, tree.id, opts)
      assert same.id == plan.id

      delete!(plan.id)
      refute planned?.(opts), scope
    end
  end

  # User story (S37 L2, #1533, R-029; ADR-0027, note of 2026-12-05):
  # As the operator deleting the version I see, while my agent activates
  # another one,
  # I want the delete to go through only while the version has the status I
  # was shown,
  # so that I never delete the plan that steers in the belief it is a draft.
  #
  # Acceptance criteria:
  # - A delete that names the version's status takes it with its targets and
  #   leaves the other versions.
  # - One that names another status deletes and journals nothing: it says
  #   that the version is archived, or which status it has now.
  # - A version that is gone is not found, whatever status is named.
  test "a version is deleted under the status its caller was shown", world do
    archived = plan!(world, "0.5")
    active = archived |> copy!(%{name: "Successor"}) |> then(&activate!(&1.id))
    draft = copy!(active, %{name: "Next"})
    all = [active.id, draft.id, archived.id]
    changed = &{:error, {:plan_status_changed, &1}}

    for {what, version, shown, answer, left} <- [
          {"archived, shown active", archived, "active", {:error, :plan_archived}, all},
          {"archived, shown a draft", archived, "draft", {:error, :plan_archived}, all},
          {"active, shown a draft", active, "draft", changed.("active"), all},
          {"active, shown archived", active, "archived", changed.("active"), all},
          {"a draft, shown active", draft, "active", changed.("draft"), all},
          {"archived, shown so", archived, "archived", :ok, [active.id, draft.id]},
          {"active, shown so", active, "active", :ok, [draft.id]},
          {"a draft, shown so", draft, "draft", :ok, []},
          {"gone, shown a draft", draft, "draft", {:error, :not_found}, []},
          {"gone, nothing shown", draft, nil, {:error, :not_found}, []}
        ] do
      mark = journal_mark()
      deleted = Targets.delete_plan_version(owner(), version.id, expect_status: shown)
      assert {what, with({:ok, _plan} <- deleted, do: :ok)} == {what, answer}

      # The version and its one target, or nothing.
      assert {what, length(entries_since(mark))} == {what, if(answer == :ok, do: 2, else: 0)}
      with_target = Repo.all(from(t in Target, select: t.plan_id))

      assert {what, Enum.map(versions(world), & &1.id), Enum.sort(with_target)} ==
               {what, left, Enum.sort(left)}
    end
  end

  # Acceptance criteria:
  # - A view named lists its versions, `nil` the whole portfolio's, no view
  #   every version of the tree.
  # - The active versions stand first, then the drafts, then the archived
  #   ones, each group the oldest first.
  test "the versions are listed by view, the active ones first", world do
    view = view!("Stocks", :all)
    first = plan!(world, "0.5")
    [second, third] = for name <- ["Second", "Third"], do: copy!(first, %{name: name})
    of_view = plan!(world, "0.9", view: view.id)
    activate!(third.id)

    for {what, opts, listed} <- [
          {"no view", [], [third, of_view, second, first]},
          {"view nil", [view: nil], [third, second, first]},
          {"a view by its id", [view: view.id], [of_view]},
          {"by its struct", [view: view], [of_view]}
        ] do
      assert {what, Enum.map(versions(world, opts), & &1.id)} ==
               {what, Enum.map(listed, & &1.id)}
    end
  end

  # User story (#1187, Sprint 21 γ6):
  # As the operator editing plan versions on the classification screen, and as
  # the agent writing targets over the API,
  # I want the Targets context itself to refuse a write into an archived plan
  # version,
  # so that the screen and the API read one rule: an archived version steers
  # nothing and is reused by activating it or duplicating it into a draft
  # (ADR-0027 §3, note of 2026-10-08).
  #
  # Acceptance criteria:
  # - `writable_plan/1` is the rule: `:ok` for an active or a draft version,
  #   `{:error, :plan_archived}` for an archived one.
  # - A save, a batch and both deletes addressed at an archived version by
  #   `plan:` answer `{:error, :plan_archived}` and change nothing, a save
  #   that would change nothing included.
  # - The same writes into its successor still land.
  test "a write into an archived version is refused by the context", world do
    %{portfolio: portfolio, tree: tree, core: core, satellite: satellite} = world
    archived = plan!(world, "0.8")
    successor = copy!(archived, %{name: "Successor"})
    refused = {:error, :plan_archived}

    writable = fn ->
      for plan <- [archived, successor] do
        {:ok, stored} = Targets.fetch_plan(plan.id)
        Targets.writable_plan(stored)
      end
    end

    assert writable.() == [:ok, :ok]
    activate!(successor.id)
    assert writable.() == [refused, :ok]

    save = fn plan, category, weight ->
      form = %{categories: %{category.id => weight}}
      Targets.edit_plan(owner(), portfolio.id, tree.id, form, plan: plan.id)
    end

    entry = %{category_id: satellite.id, target_weight: Decimal.new("0.1")}
    into = [plan: archived.id]
    mark = journal_mark()

    for {what, answer} <- [
          {"a save", save.(archived, satellite, Decimal.new("0.1"))},
          {"a save that clears", save.(archived, core, nil)},
          {"a save that changes nothing", save.(archived, core, Decimal.new("0.8"))},
          {"a batch", Targets.set_targets(owner(), portfolio.id, tree.id, [entry], into)},
          {"a category's delete", Targets.delete_target(owner(), portfolio.id, core.id, into)},
          {"a position's delete",
           Targets.delete_position_target(owner(), portfolio.id, core.id, 1, into)}
        ] do
      assert {what, answer} == {what, refused}
    end

    assert entries_since(mark) == []
    assert weights(portfolio, into) == [{core.id, "0.8"}]

    assert {:ok, %{written: [_]}} = save.(successor, satellite, Decimal.new("0.1"))
  end

  # User story (#1091, review round):
  # As a local portfolio maintainer on the classification screen,
  # I want the plan dot on a view's chip to mean that this tree has a plan
  # for that view -- the plan its editor shows, active or draft --
  # so that the dot never contradicts the editor below it.
  #
  # Acceptance criteria:
  # - Each view (`nil` for Everything) with a plan of this tree maps to
  #   whether one of its versions is active, however many it has.
  # - A cash target alone, another tree's plan and another portfolio's plan
  #   are no plan of this tree here.
  test "a view with a plan of the tree maps to whether one of its versions is active", world do
    %{portfolio: portfolio, tree: tree} = world
    regions = tree!("Regions")
    other_tree = %{world | tree: regions, core: category!(regions, "Europe")}
    other_portfolio = %{world | portfolio: portfolio!("Other")}

    rows = [
      # what the view holds, and what it maps to
      {"an active plan", &plan!(world, "0.5", view: &1), true},
      {"an active plan and a draft", fn view -> world |> plan!("0.5", view: view) |> copy!() end,
       true},
      {"an activated copy and its archived source",
       fn view -> world |> plan!("0.5", view: view) |> copy!() |> then(&activate!(&1.id)) end,
       true},
      {"a draft",
       fn view ->
         plan = plan!(world, "0.5", view: view)
         copy!(plan)
         delete!(plan)
       end, false},
      {"two drafts",
       fn view ->
         plan = plan!(world, "0.5", view: view)
         for _draft <- 1..2, do: copy!(plan)
         delete!(plan)
       end, false},
      {"a cash target",
       &(:ok = Targets.set_cash_target(owner(), portfolio.id, Decimal.new("0.1"), view: &1)),
       nil},
      {"another tree's plan", &plan!(other_tree, "1", view: &1), nil},
      {"another portfolio's plan", &plan!(other_portfolio, "1", view: &1), nil}
    ]

    views =
      for {what, fill, _active?} <- rows, into: %{} do
        view = view!("Scope", :all)
        fill.(view)
        {view.id, what}
      end

    plan!(world, "0.6")
    found = Targets.plan_views(portfolio.id, tree.id)

    planned = for {what, _fill, active?} <- rows, active? != nil, do: {what, active?}

    assert Map.new(found, fn {view_id, active?} -> {views[view_id], active?} end) ==
             Map.new([{nil, true} | planned])
  end

  # The queries `fun` sends on this process, in order (telemetry), each with
  # the transaction depth it ran at: "begin" opens a level, "commit" and
  # "rollback" close one.
  defp observe_queries(fun) do
    handler = "plan-archived-queries-#{System.unique_integer([:positive])}"
    me = self()

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        fn _event, _measurements, meta, _config ->
          if self() == me and is_binary(meta[:query]),
            do: Process.put(:plan_queries, [meta[:query] | Process.get(:plan_queries, [])])
        end,
        nil
      )

    try do
      fun.()
    after
      :telemetry.detach(handler)
    end

    :plan_queries
    |> Process.delete()
    |> Enum.reverse()
    |> Enum.map_reduce(0, fn query, depth ->
      depth =
        case String.downcase(query) do
          "begin" -> depth + 1
          closing when closing in ["commit", "rollback"] -> depth - 1
          _other -> depth
        end

      {{query, depth}, depth}
    end)
    |> elem(0)
  end

  # Review of the γ6 range (S1, #1187): the archived check is a `FOR SHARE`
  # read of the plan row, and the share lock lives only as long as its
  # transaction. Outside one, the lock ends with the statement, and an
  # activation could archive the plan before the DELETE runs.
  #
  # Acceptance criteria:
  # - `delete_target/4` and `delete_position_target/5` addressed by `plan:`
  #   read the plan `FOR SHARE` inside a transaction that stays open until
  #   their DELETE has run.
  test "a plan-addressed target delete checks and deletes in one transaction", world do
    %{portfolio: portfolio, core: core} = world
    security = create_security!(name: "Lock Probe")
    assign!(security, core)
    [%{plan_id: plan_id} | _] = put_targets!(world, [{core, "0.8"}, {core, security, "0.8"}])

    for delete <- [
          fn ->
            Targets.delete_position_target(Actor.owner_ui(), portfolio.id, core.id, security.id,
              plan: plan_id
            )
          end,
          fn -> Targets.delete_target(Actor.owner_ui(), portfolio.id, core.id, plan: plan_id) end
        ] do
      queries = observe_queries(fn -> assert {:ok, 1} = delete.() end)

      share = Enum.find_index(queries, fn {query, _} -> query =~ "FOR SHARE" end)

      removed =
        Enum.find_index(queries, fn {query, _} ->
          query =~ ~r/^DELETE FROM "portfolio_targets"/
        end)

      assert share && removed && share < removed, inspect(queries)

      # The read and the DELETE sit in one transaction: it is open at the
      # read and never closes before the DELETE.
      {_query, at_share} = Enum.at(queries, share)
      assert at_share >= 1, inspect(queries)

      assert queries |> Enum.slice(share..removed) |> Enum.all?(fn {_, depth} -> depth >= 1 end),
             inspect(queries)
    end
  end
end
