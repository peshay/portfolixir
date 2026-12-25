defmodule Portfolixir.LockRace.DashboardsRaceTest do
  # The writers of the stored dashboards, raced on two real connections by
  # the lock-order harness (#996; ADR-0062 §2). `Portfolixir.LockTable` row
  # 30 registers their locks: a create's and a copy's advisory lock on the
  # count, every other write's row lock.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits. Every name is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, fill_menu!: 1, item: 4]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Journal
  alias Portfolixir.LockRace
  alias Portfolixir.Repo

  @moduletag :lock_race

  # What the first writer is held after: the row lock of a replace or an
  # update, a delete's, and the lock on the count.
  @row_lock "FOR NO KEY UPDATE"
  @delete_lock "FOR UPDATE"
  @count_lock "pg_advisory_xact_lock"

  setup_all do
    %{db: LockRace.database!()}
  end

  # Each case starts from no dashboard: the scratch database outlives a
  # case, and one of them fills it to 50.
  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)

    for dashboard <- Dashboards.list_dashboards(),
        do: {:ok, _} = Dashboards.delete_dashboard(Actor.owner_ui(), dashboard.id)

    :ok
  end

  defp raced!, do: dashboard!("Raced", [item("due", "S", 1, 1)])

  # The writes, as functions a race runs: the operator's page and the agent.
  defp replace(actor, id, version, col) do
    attrs = %{"name" => "Raced", "layout" => [item("due", "S", col, 1)]}
    fn -> Dashboards.replace_dashboard(actor, id, Map.put(attrs, "lock_version", version)) end
  end

  defp rename(id, name),
    do: fn -> Dashboards.update_dashboard(Actor.api_token_rw("mcp"), id, %{"name" => name}) end

  defp delete(id), do: fn -> Dashboards.delete_dashboard(Actor.owner_ui(), id) end

  defp create(name),
    do: fn -> Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => name}) end

  defp copy, do: fn -> Dashboards.copy_template(Actor.api_token_rw("mcp"), "overview", %{}) end

  defp race!(db, first, held_after, second),
    do: LockRace.race!(db, {first, LockRace.query?(held_after)}, second)

  defp entries(id, operation) do
    [resource_type: "dashboard", resource_id: to_string(id), operation: operation]
    |> Journal.list_entries()
    |> Enum.sort_by(& &1.id)
  end

  # User story:
  # As the operator saving a dashboard while my agent saves the same one,
  # I want the save that comes second, though both read the same
  # lock_version, refused with the stored dashboard,
  # so that neither edit overwrites the other unseen.
  test "two replaces on one lock_version: the second waits, then is stale", %{db: db} do
    %{id: id} = raced!()

    {first, second} =
      race!(
        db,
        replace(Actor.owner_ui(), id, 1, 4),
        @row_lock,
        replace(Actor.api_token_rw("mcp"), id, 1, 7)
      )

    assert {:ok, %Dashboard{lock_version: 2}} = first
    assert {:error, :stale, %Dashboard{lock_version: 2, layout: [%{"col" => 4}]}} = second

    assert %Dashboard{lock_version: 2, layout: [%{"col" => 4}]} = Dashboards.get_dashboard(id)
    assert [%{actor_type: :owner_ui}] = entries(id, :update)
  end

  # User story:
  # As the operator,
  # I want each of two dashboards created at the same moment, one of them a
  # template's copy, on a place of its own, and the limit of 50 to hold when
  # they meet at the 50th,
  # so that the menu's order is clear and the screen and an agent together
  # cannot store a 51st.
  test "a create and a copy that meet take their own places, up to 50", %{db: db} do
    fill_menu!(47)

    # Free places left: the second waits for the count and goes behind the first.
    {created, copied} = race!(db, create("Forty-eighth"), @count_lock, copy())
    assert {:ok, %Dashboard{name: "Forty-eighth", position: 48}} = created
    assert {:ok, %Dashboard{template_key: "overview", position: 49}} = copied

    # One place left: the second waits, counts 50 and is refused.
    {fiftieth, refused} = race!(db, copy(), @count_lock, create("Fifty-first"))
    assert {:ok, %Dashboard{template_key: "overview", position: 50}} = fiftieth
    assert refused == {:error, :too_many_dashboards}

    stored = Dashboards.list_dashboards()
    assert Enum.map(stored, & &1.position) == Enum.to_list(1..50)

    assert [[_create], [_copy], [_fiftieth]] =
             stored |> Enum.drop(47) |> Enum.map(&entries(&1.id, :create))
  end

  # User story:
  # As the operator saving a dashboard while my agent renames it,
  # I want the save that comes second refused with the renamed dashboard,
  # and a rename that comes second applied on top of the save,
  # so that neither the name nor the layout is lost unseen.
  test "a rename meeting a replace: neither is lost unseen", %{db: db} do
    %{id: id} = raced!()

    {renamed, stale} =
      race!(db, rename(id, "Agent's"), @row_lock, replace(Actor.owner_ui(), id, 1, 4))

    assert {:ok, %Dashboard{name: "Agent's", lock_version: 2}} = renamed
    assert {:error, :stale, %Dashboard{name: "Agent's", lock_version: 2}} = stale

    {replaced, renamed_again} =
      race!(db, replace(Actor.owner_ui(), id, 2, 4), @row_lock, rename(id, "Agent's again"))

    assert {:ok, %Dashboard{name: "Raced", lock_version: 3}} = replaced

    assert {:ok, %Dashboard{name: "Agent's again", layout: [%{"col" => 4}], lock_version: 4}} =
             renamed_again

    # The journal tells the same: the second rename starts from the replace.
    assert [_rename, replace_entry, rename_entry] = entries(id, :update)
    assert replace_entry.after["name"] == "Raced"
    assert rename_entry.before["name"] == "Raced"
    assert rename_entry.before["layout"] == [item("due", "S", 4, 1)]
  end

  # User story:
  # As the operator deleting a dashboard my agent renames at that moment,
  # I want the delete's answer to be the dashboard it deleted, as the
  # journal records it,
  # so that the screen does not show a name the journal never deleted.
  test "a delete that waited for a rename answers the renamed row", %{db: db} do
    %{id: id} = raced!()

    {renamed, deleted} = race!(db, rename(id, "After"), @row_lock, delete(id))

    assert {:ok, %Dashboard{name: "After"}} = renamed
    assert {:ok, %Dashboard{name: "After", lock_version: 2}} = deleted
    assert [%{before: %{"name" => "After"}}] = entries(id, :delete)
  end

  # User story:
  # As the operator deleting a dashboard while my agent saves it,
  # I want the save that comes second told the dashboard is gone,
  # so that it neither raises nor writes a row back.
  test "a replace that waited for a delete answers not found", %{db: db} do
    %{id: id} = raced!()

    {deleted, replaced} =
      race!(db, delete(id), @delete_lock, replace(Actor.api_token_rw("mcp"), id, 1, 4))

    assert {:ok, %Dashboard{}} = deleted
    assert replaced == {:error, :not_found}
    assert Dashboards.get_dashboard(id) == nil
    assert entries(id, :update) == []
  end
end
