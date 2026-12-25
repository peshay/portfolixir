defmodule Portfolixir.Journal.CascadeRemovalsTest do
  # E25 S6 (#891), F43: deleting a classification, a category, a plan or a
  # view removed its children — categories, stored assignments, plans and
  # their targets, depot snapshots — through the database's ON DELETE
  # CASCADE, so the journal recorded only the parent. Each delete now removes
  # its children through their journaled context functions first (the #481
  # pattern), one entry per row, and the cascades stay as a backstop that
  # finds nothing left. ADR-0050 §11 covered the account, depot and security
  # share. What a classification, a category and a view take with them is
  # compared with their dry run in dry_run_delete_test.exs; here stand the
  # deletes no dry run answers for.
  use Portfolixir.DataCase, async: true

  import Portfolixir.CascadeWorld, only: [cascade_world!: 0]

  import Portfolixir.DatabaseProbe,
    only: [deletes_since: 1, entries_since: 1, journal_mark: 0]

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [category!: 2, tree!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Targets

  defp owner, do: Actor.owner_ui()

  # User story (E25 S6 review round, M4):
  # As the operator deleting a tree whose categories hold a parent loop
  # stored before the parent guard,
  # I want every category of the loop journaled on its own,
  # so that the loop's categories are no gap in the journal.
  #
  # Acceptance criteria:
  # - The loop is broken first by a journaled update of the loop's lowest id
  #   (its parent set to none), and then each category of the loop, and of
  #   a self-parent, is deleted with its own journal entry.
  test "a stored parent loop is broken by a journaled update and each category journals its delete" do
    tree = tree!("Looped")

    [a, b, c, selfie] =
      for name <- ["Loop A", "Loop B", "Loop C", "Self"], do: category!(tree, name)

    # Parents as a writer before the parent guard stored them.
    for {category, parent} <- [{a, b}, {b, c}, {c, a}, {selfie, selfie}],
        do: overwrite!(category, parent_id: parent.id)

    mark = journal_mark()
    assert {:ok, _} = Classifications.delete_classification(owner(), tree)

    assert deletes_since(mark) == %{
             "category" => Enum.sort([a.id, b.id, c.id, selfie.id]),
             "classification" => [tree.id]
           }

    broken =
      for %{resource_type: "category", operation: :update} = entry <- entries_since(mark) do
        assert entry.after["parent_id"] == nil
        String.to_integer(entry.resource_id)
      end

    assert Enum.sort(broken) == Enum.sort([Enum.min([a.id, b.id, c.id]), selfie.id])
  end

  # User story:
  # As the operator cleaning up a plan version,
  # I want its targets journaled as they go,
  # so that the version's weights stay readable in the journal.
  #
  # Acceptance criteria:
  # - Deleting a plan version journals each of its targets, then the plan.
  test "deleting a plan version removes its targets per row" do
    t = cascade_world!()
    mark = journal_mark()

    assert {:ok, _} = Targets.delete_plan_version(owner(), t.plan.id)

    assert deletes_since(mark) == %{
             "target" => t.targets |> Enum.map(& &1.id) |> Enum.sort(),
             "target_plan" => [t.plan.id]
           }
  end
end
