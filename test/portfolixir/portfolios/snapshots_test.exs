defmodule Portfolixir.Portfolios.SnapshotsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [deletes_since: 1, entries_since: 1, journal_mark: 0]
  import Portfolixir.WorldFixtures, only: [day: 1, view!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios.Snapshots

  defp create(attrs, opts \\ []),
    do: Snapshots.create_snapshot(Actor.owner_ui(), attrs, opts)

  defp snapshot!(name, view, as_of) do
    {:ok, snapshot} = create(%{name: name, view_id: view && view.id, as_of: as_of})
    snapshot
  end

  defp names(opts \\ []), do: opts |> Snapshots.list_snapshots() |> Enum.map(& &1.name)

  # User story (Andi, 2026-07-16, ADR-0027):
  # As a local portfolio maintainer about to restructure my strategy,
  # I want to freeze "the depot state as of today" as a named snapshot of a
  # view scope — a pure ledger marker, copying no data —
  # so that I can later compare my real performance against having kept
  # exactly those holdings.
  #
  # Acceptance criteria:
  # - A snapshot is (name, view scope, as-of date); view NULL = everything.
  # - The list is the newest as-of first, of all scopes or of one, and a
  #   scope and a snapshot are named by the row or its id.
  test "a snapshot is a name, a scope and a day, listed by scope and deleted" do
    view = view!("Stocks", :all)
    before = snapshot!("Before restructuring", view, ~D[2026-07-01])
    after_it = snapshot!("After restructuring", view, ~D[2026-07-02])
    everything = snapshot!("All-in marker", nil, ~D[2026-06-30])

    assert {before.name, before.view_id, before.as_of} ==
             {"Before restructuring", view.id, ~D[2026-07-01]}

    assert everything.view_id == nil

    of_view = ["After restructuring", "Before restructuring"]
    assert names() == of_view ++ ["All-in marker"]
    assert names(view: view) == of_view
    assert names(view: view.id) == of_view
    assert names(view: nil) == ["All-in marker"]

    for {addressed_by, snapshot} <- [{before.id, before}, {after_it, after_it}] do
      assert {:ok, deleted} = Snapshots.delete_snapshot(Actor.owner_ui(), addressed_by)
      assert deleted.id == snapshot.id
    end

    assert names() == ["All-in marker"]
  end

  # Acceptance criteria:
  # - The as-of date must not lie in the future: the day is the caller's
  #   `today:`, and the clock's without one.
  # - Names are unique per view scope.
  test "a day ahead and a second one of the name in its scope are refused" do
    today = ~D[2026-07-02]
    view = view!("Stocks", :all)
    snapshot!("Twice", nil, ~D[2026-07-01])

    for {what, attrs, field, message} <- [
          {"tomorrow", %{name: "Ahead", as_of: ~D[2026-07-03]}, :as_of,
           "must not lie in the future"},
          {"the name again", %{name: "Twice", as_of: today}, :name, "has already been taken"}
        ] do
      assert {:error, changeset} = create(attrs, today: today)
      assert {what, errors_on(changeset)} == {what, %{field => [message]}}
    end

    assert {:ok, _} = create(%{name: "Ahead", as_of: today}, today: today)
    assert {:ok, _} = create(%{name: "Twice", as_of: today, view_id: view.id}, today: today)

    assert {:error, changeset} = create(%{name: "By the clock", as_of: day(1)})
    assert errors_on(changeset) == %{as_of: ["must not lie in the future"]}
    assert {:ok, _} = create(%{name: "By the clock", as_of: day(0)})
  end

  # Acceptance criteria:
  # - Create and delete are journaled (actor-first).
  # - Deleting a view removes its snapshots, through the journaled writer
  #   before the view (E25 S6, F43); "everything" snapshots survive.
  test "snapshot writes are journaled, a view's snapshots deleted with it too" do
    view = view!("Crypto", :all)
    mark = journal_mark()
    scoped = snapshot!("Scoped", view, ~D[2026-07-01])
    unscoped = snapshot!("Everything", nil, ~D[2026-07-01])

    created = for entry <- entries_since(mark), do: {entry.operation, entry.resource_id}
    assert created == [create: "#{scoped.id}", create: "#{unscoped.id}"]

    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)
    assert names() == ["Everything"]
    {:ok, _} = Snapshots.delete_snapshot(Actor.owner_ui(), unscoped)

    assert deletes_since(mark)["snapshot"] == [scoped.id, unscoped.id]
  end
end
