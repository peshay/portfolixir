defmodule Portfolixir.HeldDeleteTest do
  # Sprint 26 V4 (F21, #894; board 04, "the confirm holds to the list it
  # showed"): the screen's delete dialog lists what the dry run says a delete
  # removes, and its confirm runs the delete held to that list. The delete,
  # the comparison and the commit or the rollback are one transaction
  # (`Portfolixir.DryRun.held_to/3`), so no row can land between a check and
  # the delete it allowed.
  use Portfolixir.DataCase, async: true

  import Portfolixir.CascadeWorld, only: [cascade_world!: 0]
  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]
  import Portfolixir.WorldFixtures, only: [assign!: 2, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Classifications.Classification
  alias Portfolixir.Portfolios.Snapshots

  defp owner, do: Actor.owner_ui()

  # User story (V4, #894):
  # As the operator confirming a delete the dialog listed,
  # I want the delete to remove exactly the rows the list named,
  # so that what I confirmed is what happened.
  #
  # Acceptance criteria:
  # - Held to the dry run's answer, each of the three deletes removes the
  #   rows and answers what it removed, equal to the dry run's answer.
  test "a delete held to its dry run's answer removes those rows" do
    t = cascade_world!()

    {:ok, answer} = Buckets.dry_run_delete_view(owner(), t.view)
    assert {:ok, ^answer} = Buckets.delete_view(owner(), t.view, held_to: answer)
    refute Buckets.get_view(t.view.id)

    {:ok, answer} = Classifications.dry_run_delete_category(owner(), t.root)
    assert {:ok, ^answer} = Classifications.delete_category(owner(), t.root, held_to: answer)
    refute Classifications.get_category(t.root.id)
    refute Classifications.get_category(t.child.id)

    {:ok, answer} = Classifications.dry_run_delete_classification(owner(), t.tree)

    assert {:ok, ^answer} =
             Classifications.delete_classification(owner(), t.tree, held_to: answer)

    refute Classifications.get_classification(t.tree.id)
  end

  # User story (V4, #894; board 04, "F21 ohne Abgleich" not taken):
  # As the operator whose tree changed while the delete dialog was open,
  # I want the confirm to delete nothing and tell me what the delete removes
  # now,
  # so that I never delete a row the dialog did not show me.
  #
  # Acceptance criteria:
  # - A security assigned, or a snapshot stored in the view, after the dry
  #   run makes the held delete answer `{:error, {:changed, now}}`, `now`
  #   the dry run's answer as it is now, the new row in it.
  # - The content of every table, the journal included, is the same as
  #   before the confirm.
  test "a delete held to an answer that no longer holds deletes nothing" do
    t = cascade_world!()

    deletes = [
      {"a category", &Classifications.dry_run_delete_category/2,
       &Classifications.delete_category/3, t.root, :assignments, t.assignment},
      {"a classification", &Classifications.dry_run_delete_classification/2,
       &Classifications.delete_classification/3, t.tree, :assignments, t.assignment},
      {"a view", &Buckets.dry_run_delete_view/2, &Buckets.delete_view/3, t.view, :depot_snapshots,
       t.snapshot}
    ]

    shown =
      for {name, dry_run, _delete, record, _kind, _row} <- deletes, into: %{} do
        {:ok, answer} = dry_run.(owner(), record)
        {name, answer}
      end

    other = create_security!(name: "Larkspur Robotics Inc", ticker: "LRK")

    {:ok, later} =
      Snapshots.create_snapshot(owner(), %{
        name: "Later",
        view_id: t.view.id,
        as_of: ~D[2026-07-01]
      })

    new = %{assignments: assign!(other, t.root), depot_snapshots: later}
    before = fingerprint()

    for {name, dry_run, delete, record, kind, row} <- deletes do
      assert shown[name][kind].ids == [row.id], name
      {:ok, now} = dry_run.(owner(), record)
      assert {name, now[kind].ids} == {name, [row.id, new[kind].id]}

      assert {name, delete.(owner(), record, held_to: shown[name])} ==
               {name, {:error, {:changed, now}}}
    end

    assert fingerprint() == before
  end

  # Acceptance criteria:
  # - A refusal the delete answers (a built-in tree) is the held delete's
  #   answer too, and nothing is deleted.
  test "a refused delete is refused held as well" do
    builtin = %Classification{id: 0, name: "Asset class", built_in: true}

    assert {:error, :builtin_locked} =
             Classifications.delete_classification(owner(), builtin, held_to: %{})
  end
end
