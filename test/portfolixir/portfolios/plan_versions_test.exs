defmodule Portfolixir.Portfolios.PlanVersionsTest do
  use Portfolixir.DataCase, async: true

  import Ecto.Query

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Targets

  # User story (Andi, 2026-07-16, ADR-0027):
  # As a local portfolio maintainer who wants to restructure my allocation plan,
  # I want to duplicate a plan into a named draft, edit the draft while the old
  # plan stays visible, and activate the draft when I commit to the new strategy,
  # so that old and new plan coexist and every plan write is auditable.
  #
  # Acceptance criteria:
  # - A plan carries a name and a status: active / draft / archived.
  # - Existing plans keep working: loss-free migration defaults them to active.
  # - duplicate_plan/3 copies the targets into a draft, and no cash target
  #   (the view's, Sprint 37 L1).
  # - activate_plan/2 archives the previously active plan of the same
  #   (portfolio, view, classification) scope in the same transaction.
  # - Reads and the allocation engine consume ONLY the active plan; drafts and
  #   archived plans never leak into SOLL/IST.
  # - Every plan/target write is journaled (ADR-0017): actor-first signatures,
  #   entries in audit_journal, direct unjournaled writes are rejected by the
  #   guard trigger.

  defp setup_world do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Local Portfolio",
        base_currency_code: "EUR"
      })

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    {:ok, core} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    {:ok, satellite} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Satellite"
      })

    %{portfolio: portfolio, classification: classification, core: core, satellite: satellite}
  end

  # The column as a writer before Sprint 37 could leave it, past the context.
  defp store_version_cash!(plan_id, weight) do
    Repo.transaction(fn ->
      {type, _label} = Actor.to_columns(Actor.owner_ui())
      Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

      Portfolixir.Portfolios.TargetPlan
      |> where(id: ^plan_id)
      |> Repo.update_all(set: [cash_target_weight: weight])
    end)
  end

  # User story (Sprint 37 L1, R-136):
  # As a maintainer of the targets context,
  # I want the cash target's read and write to take a view and nothing else,
  # so that no caller can store or read a cash target on a plan version.
  #
  # Acceptance criteria:
  # - `plan:` and `classification_id:` are refused on both functions.
  test "the cash target is addressed by its view only" do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: core.id, target_weight: Decimal.new("0.6")}
      ])

    [plan] = Targets.list_plans(portfolio.id, classification_id: classification.id)

    for opts <- [[plan: plan.id], [classification_id: classification.id]] do
      assert_raise ArgumentError, fn ->
        Targets.set_cash_target(Actor.owner_ui(), portfolio.id, Decimal.new("0.1"), opts)
      end

      assert_raise ArgumentError, fn -> Targets.get_cash_target(portfolio.id, opts) end
    end

    {:ok, unchanged} = Targets.fetch_plan(plan.id)
    assert unchanged.cash_target_weight == nil
    assert Targets.get_cash_target(portfolio.id) == nil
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
  test "duplicate_plan copies the targets and no cash target" do
    %{portfolio: portfolio, classification: classification, core: core, satellite: satellite} =
      setup_world()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: core.id, target_weight: Decimal.new("0.6")},
        %{category_id: satellite.id, target_weight: Decimal.new("0.3")}
      ])

    :ok = Targets.set_cash_target(Actor.owner_ui(), portfolio.id, Decimal.new("0.1"))

    [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    assert active.status == "active"

    # A row written before Sprint 37 through the per-version branch.
    store_version_cash!(active.id, Decimal.new("0.2"))

    {:ok, draft} =
      Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "Plan 2027"})

    assert draft.status == "draft"
    assert draft.name == "Plan 2027"
    assert draft.view_id == active.view_id
    assert draft.cash_target_weight == nil
    assert Decimal.equal?(Targets.get_cash_target(portfolio.id), Decimal.new("0.1"))

    draft_targets = Targets.list_targets(portfolio.id, plan: draft.id)
    assert length(draft_targets) == 2

    weights = Map.new(draft_targets, &{&1.category_id, &1.target_weight})
    assert Decimal.equal?(weights[core.id], Decimal.new("0.6"))
    assert Decimal.equal?(weights[satellite.id], Decimal.new("0.3"))
  end

  test "activate_plan archives the previously active plan of the same scope" do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: core.id, target_weight: Decimal.new("0.8")}
      ])

    [old_active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), old_active.id, %{name: "New plan"})

    {:ok, activated} = Targets.activate_plan(Actor.owner_ui(), draft.id)
    assert activated.status == "active"

    plans = Targets.list_plans(portfolio.id, classification_id: classification.id)
    statuses = Map.new(plans, &{&1.id, &1.status})
    assert statuses[draft.id] == "active"
    assert statuses[old_active.id] == "archived"
  end

  test "reads and drift consume only the active plan; drafts never leak" do
    %{portfolio: portfolio, classification: classification, core: core, satellite: satellite} =
      setup_world()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: core.id, target_weight: Decimal.new("0.5")}
      ])

    [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "Draft"})

    # Editing the draft must not change what the engine reads.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [%{category_id: satellite.id, target_weight: Decimal.new("0.4")}],
        plan: draft.id
      )

    visible = Targets.list_targets(portfolio.id, classification_id: classification.id)
    assert Enum.map(visible, & &1.category_id) == [core.id]

    # A view whose only plan is a draft has no plan for the SOLL surface.
    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{
        name: "Stocks #{System.unique_integer([:positive])}"
      })

    {:ok, _view_draft} =
      Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "V", view_id: view.id})

    refute Targets.plan_exists?(portfolio.id, classification.id, view: view.id)
  end

  test "plan and target writes are journaled; direct writes are rejected" do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: core.id, target_weight: Decimal.new("0.7")}
      ])

    assert [%{operation: :create}] = Journal.list_entries(resource_type: "target_plan")
    assert [%{operation: :upsert}] = Journal.list_entries(resource_type: "target")

    [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "Copy"})
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), draft.id)

    plan_entries = Journal.list_entries(resource_type: "target_plan")
    assert Enum.count(plan_entries, &(&1.operation == :create)) == 2
    assert Enum.count(plan_entries, &(&1.operation == :update)) == 2

    # The guard trigger rejects a write that bypasses the journal seam.
    assert_raise Postgrex.Error, ~r/journal actor/i, fn ->
      Repo.insert_all("portfolio_target_plans", [
        %{
          portfolio_id: portfolio.id,
          name: "smuggled",
          status: "draft",
          inserted_at: NaiveDateTime.utc_now(:second),
          updated_at: NaiveDateTime.utc_now(:second)
        }
      ])
    end
  end

  test "repeated activations keep exactly one active plan per scope" do
    %{portfolio: portfolio, classification: classification, core: core} = setup_world()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: core.id, target_weight: Decimal.new("0.7")}
      ])

    [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, a} = Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "A"})
    {:ok, b} = Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "B"})

    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), a.id)
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), b.id)
    # Re-activating the already-active plan is a no-op, not an error.
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), b.id)

    plans = Targets.list_plans(portfolio.id, classification_id: classification.id)
    assert Enum.count(plans, &(&1.status == "active")) == 1
    assert Enum.find(plans, &(&1.status == "active")).id == b.id
  end
end

# Regression tests from the ADR-0026 adversarial review round (2026-07-16).
defmodule Portfolixir.Portfolios.PlanVersionsReviewTest do
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Targets

  # Review finding: plan resolution used to commit outside the batch
  # transaction, so a rejected entry left an empty ACTIVE plan behind —
  # flipping the Wealth page from IST-only into SOLL mode on a failed save.
  test "a rejected batch does not leave a freshly created plan behind" do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: "P", base_currency_code: "EUR"})

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    assert {:error, %Ecto.Changeset{}} =
             Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
               %{category_id: category.id, target_weight: Decimal.new("1.5")}
             ])

    refute Targets.plan_exists?(portfolio.id, classification.id)
    assert Targets.list_plans(portfolio.id, classification_id: classification.id) == []

    # Same guarantee for the cash-target create path.
    assert {:error, %Ecto.Changeset{}} =
             Targets.set_cash_target(Actor.owner_ui(), portfolio.id, Decimal.new("2"))

    assert Targets.list_plans(portfolio.id) == []
  end
end

# Contract tests for the version API's error and addressing paths (coverage
# ratchet #314: every branch a client can reach carries an assertion).
defmodule Portfolixir.Portfolios.PlanVersionsContractTest do
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Portfolios.Targets

  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  defp world do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: "P", base_currency_code: "EUR"})

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    %{portfolio: portfolio, classification: classification, category: category}
  end

  test "the plan lifecycle statuses are the closed active/draft/archived set" do
    assert TargetPlan.statuses() == ["active", "draft", "archived"]
  end

  test "version functions return :not_found for unknown ids" do
    assert {:error, :not_found} = Targets.fetch_plan(999_999)
    assert {:error, :not_found} = Targets.duplicate_plan(Actor.owner_ui(), 999_999)
    assert {:error, :not_found} = Targets.activate_plan(Actor.owner_ui(), 999_999)
    assert {:error, :not_found} = Targets.rename_plan(Actor.owner_ui(), 999_999, "X")
    assert {:error, :not_found} = Targets.delete_plan_version(Actor.owner_ui(), 999_999)
  end

  test "rename rejects a blank name instead of silently doing nothing" do
    %{portfolio: portfolio, classification: classification, category: category} = world()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: category.id, target_weight: Decimal.new("0.5")}
      ])

    [plan] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    assert {:error, :invalid_name} = Targets.rename_plan(Actor.owner_ui(), plan, "   ")

    [unchanged] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    assert unchanged.name == plan.name
  end

  test "a plan: option from another scope is rejected as plan_mismatch" do
    %{portfolio: portfolio, classification: classification, category: category} = world()

    {:ok, other_portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: "Other", base_currency_code: "EUR"})

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: category.id, target_weight: Decimal.new("0.5")}
      ])

    [plan] = Targets.list_plans(portfolio.id, classification_id: classification.id)

    assert {:error, :plan_mismatch} =
             Targets.set_targets(
               Actor.owner_ui(),
               other_portfolio.id,
               classification.id,
               [%{category_id: category.id, target_weight: Decimal.new("0.5")}],
               plan: plan.id
             )
  end

  test "ensure_plan materialises an empty active plan" do
    %{portfolio: portfolio, classification: classification} = world()

    {:ok, %TargetPlan{status: "active"} = plan} =
      Targets.ensure_plan(Actor.owner_ui(), portfolio.id, classification.id)

    assert Targets.plan_exists?(portfolio.id, classification.id)
    # Idempotent: a second ensure returns the same row.
    {:ok, same} = Targets.ensure_plan(Actor.owner_ui(), portfolio.id, classification.id)
    assert same.id == plan.id

    assert {:ok, %TargetPlan{}} = Targets.delete_plan_version(Actor.owner_ui(), plan.id)
    refute Targets.plan_exists?(portfolio.id, classification.id)
  end

  # S37 L2 (#1533, R-029; ADR-0027, note of 2026-12-05): a delete names its
  # version by id, and a caller that showed the version to somebody names
  # the status it showed. The check and the delete are one transaction,
  # under the plan row's lock.
  describe "delete_plan_version/3 with expect_status" do
    setup do
      %{portfolio: portfolio, classification: classification, category: category} = world()
      owner = Actor.owner_ui()

      {:ok, _} =
        Targets.set_targets(owner, portfolio.id, classification.id, [
          %{category_id: category.id, target_weight: Decimal.new("0.5")}
        ])

      [plan] = Targets.list_plans(portfolio.id, classification_id: classification.id)
      %{portfolio: portfolio, classification: classification, owner: owner, plan: plan}
    end

    test "deletes the version while it has the status named", ctx do
      assert {:ok, %TargetPlan{}} =
               Targets.delete_plan_version(ctx.owner, ctx.plan.id, expect_status: "active")

      assert Targets.list_plans(ctx.portfolio.id, classification_id: ctx.classification.id) == []
      assert Targets.list_targets(ctx.portfolio.id, plan: ctx.plan.id) == []
    end

    test "refuses a version archived meanwhile and deletes nothing", ctx do
      {:ok, successor} = Targets.duplicate_plan(ctx.owner, ctx.plan.id, %{name: "Successor"})
      {:ok, _} = Targets.activate_plan(ctx.owner, successor.id)
      journal_before = Portfolixir.Repo.aggregate(Portfolixir.Journal.Entry, :count)

      assert {:error, :plan_archived} =
               Targets.delete_plan_version(ctx.owner, ctx.plan.id, expect_status: "active")

      assert [_, _] =
               Targets.list_plans(ctx.portfolio.id, classification_id: ctx.classification.id)

      assert [_kept] = Targets.list_targets(ctx.portfolio.id, plan: ctx.plan.id)
      assert [_steering] = Targets.list_targets(ctx.portfolio.id, plan: successor.id)
      assert Portfolixir.Repo.aggregate(Portfolixir.Journal.Entry, :count) == journal_before

      # Named as it is now, it goes; the successor stays.
      assert {:ok, %TargetPlan{}} =
               Targets.delete_plan_version(ctx.owner, ctx.plan.id, expect_status: "archived")

      assert [%{id: id, status: "active"}] =
               Targets.list_plans(ctx.portfolio.id, classification_id: ctx.classification.id)

      assert id == successor.id
    end

    test "refuses a draft activated meanwhile and names its status", ctx do
      {:ok, draft} = Targets.duplicate_plan(ctx.owner, ctx.plan.id, %{name: "Next"})
      {:ok, _} = Targets.activate_plan(ctx.owner, draft.id)

      assert {:error, {:plan_status_changed, "active"}} =
               Targets.delete_plan_version(ctx.owner, draft.id, expect_status: "draft")

      assert [_kept] = Targets.list_targets(ctx.portfolio.id, plan: draft.id)
    end

    test "a version that is gone is not found, whatever status is named", ctx do
      {:ok, _} = Targets.delete_plan_version(ctx.owner, ctx.plan.id)

      assert {:error, :not_found} =
               Targets.delete_plan_version(ctx.owner, ctx.plan.id, expect_status: "active")
    end
  end

  test "plan-addressed reads and deletes hit exactly the addressed version" do
    %{portfolio: portfolio, classification: classification, category: category} = world()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: category.id, target_weight: Decimal.new("0.5")}
      ])

    [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active, %{name: "Draft"})

    # get_target/delete_target with plan: address the draft only.
    draft_target = Targets.get_target(portfolio.id, category.id, plan: draft)
    assert Decimal.equal?(draft_target.target_weight, Decimal.new("0.5"))

    assert {:ok, 1} =
             Targets.delete_target(Actor.owner_ui(), portfolio.id, category.id, plan: draft.id)

    assert Targets.list_targets(portfolio.id, plan: draft.id) == []

    [kept] = Targets.list_targets(portfolio.id, classification_id: classification.id)
    assert Decimal.equal?(kept.target_weight, Decimal.new("0.5"))
  end

  test "list_plans filters by view scope, nil meaning Gesamt" do
    %{portfolio: portfolio, classification: classification, category: category} = world()

    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{
        name: "Stocks #{System.unique_integer([:positive])}"
      })

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: category.id, target_weight: Decimal.new("0.5")}
      ])

    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [%{category_id: category.id, target_weight: Decimal.new("0.9")}],
        view: view.id
      )

    all = Targets.list_plans(portfolio.id, classification_id: classification.id)
    assert length(all) == 2

    [gesamt] = Targets.list_plans(portfolio.id, classification_id: classification.id, view: nil)
    assert gesamt.view_id == nil

    [scoped] =
      Targets.list_plans(portfolio.id, classification_id: classification.id, view: view.id)

    assert scoped.view_id == view.id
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
  # - `edit_plan/5`, `set_targets/5`, `delete_target/4` and
  #   `delete_position_target/5` addressed at an archived version by `plan:`
  #   answer `{:error, :plan_archived}` and change nothing.
  # - The same writes into a draft still land.
  test "a write into an archived plan version is refused by the context" do
    %{portfolio: portfolio, classification: classification, category: core} = world()

    {:ok, satellite} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Satellite"
      })

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: core.id, target_weight: Decimal.new("0.8")}
      ])

    [original] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), original.id, %{name: "Successor"})

    assert Targets.writable_plan(draft) == :ok
    assert Targets.writable_plan(original) == :ok

    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), draft.id)
    {:ok, archived} = Targets.fetch_plan(original.id)

    assert Targets.writable_plan(archived) == {:error, :plan_archived}

    pid = portfolio.id
    cid = classification.id
    entry = [%{category_id: satellite.id, target_weight: Decimal.new("0.1")}]
    form = %{categories: %{satellite.id => Decimal.new("0.1")}}

    assert Targets.edit_plan(Actor.owner_ui(), pid, cid, form, plan: archived.id) ==
             {:error, :plan_archived}

    assert Targets.edit_plan(Actor.owner_ui(), pid, cid, %{categories: %{core.id => nil}},
             plan: archived.id
           ) == {:error, :plan_archived}

    # Refused too when the form would change nothing.
    assert Targets.edit_plan(
             Actor.owner_ui(),
             pid,
             cid,
             %{categories: %{core.id => Decimal.new("0.8")}},
             plan: archived.id
           ) == {:error, :plan_archived}

    assert Targets.set_targets(Actor.owner_ui(), pid, cid, entry, plan: archived.id) ==
             {:error, :plan_archived}

    assert Targets.delete_target(Actor.owner_ui(), pid, core.id, plan: archived.id) ==
             {:error, :plan_archived}

    assert Targets.delete_position_target(Actor.owner_ui(), pid, core.id, 1, plan: archived.id) ==
             {:error, :plan_archived}

    weights =
      pid
      |> Targets.list_targets(plan: archived.id)
      |> Enum.map(&{&1.category_id, Decimal.to_string(&1.target_weight)})

    assert weights == [{core.id, "0.8"}]

    # The successor, now active, still takes the same write.
    assert {:ok, %{written: [_]}} =
             Targets.edit_plan(Actor.owner_ui(), pid, cid, form, plan: draft.id)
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
  test "a plan-addressed target delete checks and deletes in one transaction" do
    %{portfolio: portfolio, classification: classification, category: core} = world()

    security = create_security!(name: "Lock Probe")

    {:ok, _} =
      Classifications.assign_security(
        Actor.owner_ui(),
        security.id,
        classification.id,
        core.id
      )

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{category_id: core.id, target_weight: Decimal.new("0.8")},
        %{category_id: core.id, security_id: security.id, target_weight: Decimal.new("0.8")}
      ])

    [plan] = Targets.list_plans(portfolio.id, classification_id: classification.id)

    for delete <- [
          fn ->
            Targets.delete_position_target(Actor.owner_ui(), portfolio.id, core.id, security.id,
              plan: plan.id
            )
          end,
          fn -> Targets.delete_target(Actor.owner_ui(), portfolio.id, core.id, plan: plan.id) end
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
