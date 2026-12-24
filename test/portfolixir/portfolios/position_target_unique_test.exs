defmodule Portfolixir.Portfolios.PositionTargetUniqueTest do
  # E25 S6 (#891), G13: a plan carries one position row per security, and
  # the rule was checked with a read that nothing held, so two writes filing
  # one security under two categories could both pass the check and both
  # insert. A partial unique index on (plan, security) where the security is
  # set now holds the rule in the database; the writer maps its violation to
  # the duplicate-position refusal the check already answers. The migration
  # stops, naming each pair, when an instance already holds such a pair.
  #
  # async: false — the migration test drops and re-creates an index on
  # portfolio_targets, which every concurrent targets test would wait on.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.StoredRows, only: [store_past_changeset!: 1]

  import Portfolixir.WorldFixtures,
    only: [assign!: 2, category!: 2, category!: 3, create_security!: 1, portfolio!: 1, tree!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Interleave
  alias Portfolixir.Portfolios.Target
  alias Portfolixir.Portfolios.Targets

  @migration "priv/repo/migrations/20260925210000_unique_position_target_per_plan.exs"
  @migration_module Portfolixir.Repo.Migrations.UniquePositionTargetPerPlan
  @index "portfolio_targets_plan_security_index"

  # A saved plan whose tree files `security` under a parent and its child, so
  # a target may name either category.
  setup do
    portfolio = portfolio!("Local Portfolio")
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    tech = category!(tree, "Tech", parent_id: core.id)
    security = create_security!(name: "Unique Alpha", ticker: nil)
    assign!(security, tech)
    {:ok, plan} = Targets.ensure_plan(Actor.owner_ui(), portfolio.id, tree.id)

    %{plan: plan, core: core, tech: tech, security: security}
  end

  # A row as another writer's, past this writer's check.
  defp file!(plan, category, security, weight) do
    store_past_changeset!(%Target{
      plan_id: plan.id,
      portfolio_id: plan.portfolio_id,
      classification_id: plan.classification_id,
      category_id: category.id,
      security_id: security.id,
      target_weight: Decimal.new(weight)
    })
  end

  # User story:
  # As the operator and the agent steering one plan at the same time,
  # I want a security filed under one category by one of us and under
  # another by the other to end with one position row,
  # so that a security never steers two categories of one plan.
  #
  # Acceptance criteria:
  # - When another writer's row for the security lands after this write's
  #   check, this write answers the duplicate-position refusal, which the API
  #   words (api_v1_targets_test.exs), and stores and journals nothing.
  test "a write that loses the race to file one security answers duplicate position", world do
    %{plan: plan, core: core, tech: tech, security: security} = world
    mark = journal_mark()

    checked? =
      &(&1.query =~ ~r/^SELECT .* FROM "portfolio_targets" .*"security_id" = ANY/s)

    entry = %{category_id: tech.id, security_id: security.id, target_weight: "0.3"}

    {result, filed} =
      Interleave.run(
        checked?,
        fn -> file!(plan, core, security, "0.2") end,
        fn ->
          Targets.set_targets(Actor.owner_ui(), plan.portfolio_id, plan.classification_id, [
            entry
          ])
        end
      )

    assert {digits(filed.target_weight), result} ==
             {"0.2", {:error, {:duplicate_position, security.id}}}

    # In one connection the other writer's row rolls back with this write; in
    # one of its own it was committed first and stays. Either way this write
    # left no row.
    assert Targets.list_position_targets(plan.portfolio_id) == []
    assert entries_since(mark) == []
  end

  # User story:
  # As the operator upgrading an instance that already holds a security
  # filed twice in one plan,
  # I want the upgrade to stop and name each such pair,
  # so that I choose which row stays rather than the upgrade choosing for me.
  #
  # Acceptance criteria:
  # - With such a pair the migration step raises, naming the plan, the
  #   security and each row id, and the index is not created.
  # - The message names a remedy that works while this release cannot start
  #   (E25 S6 review round, D1): the pre-upgrade backup and the previous
  #   release, where the plan editor and the API remove the rows journaled.
  # - Without one, the index is created.
  test "the migration names an existing duplicate instead of choosing a row", world do
    %{plan: plan, core: core, tech: tech, security: security} = world
    Repo.query!("DROP INDEX #{@index}")

    first = file!(plan, core, security, "0.2")
    second = file!(plan, tech, security, "0.3")

    error = assert_raise RuntimeError, fn -> migration().create_index(Repo) end

    assert error.message =~
             "plan #{plan.id}, security #{security.id} (categories #{core.id}, #{tech.id}; " <>
               "portfolio_targets rows #{first.id}, #{second.id})"

    assert error.message =~ "restore the backup taken before this upgrade"
    assert error.message =~ "start the previous release on it"
    refute index_exists?()

    {:ok, 1} =
      Targets.delete_position_target(Actor.owner_ui(), plan.portfolio_id, tech.id, security.id)

    assert :ok = migration().create_index(Repo)
    assert index_exists?()
  end

  defp index_exists? do
    Repo.query!("SELECT count(*) FROM pg_indexes WHERE indexname = $1", [@index]).rows == [[1]]
  end

  defp migration do
    unless Code.ensure_loaded?(@migration_module), do: Code.require_file(@migration)
    @migration_module
  end
end
