defmodule Portfolixir.LockRace.SecurityDeleteCandidatesOrderTest do
  # Sprint 31, K1's attack lens (#1470's family, `Portfolixir.LockTable`,
  # row 29): a security's delete against a merge, and against another
  # delete, over a news item ambiguous between two securities, raced on two
  # real connections by the lock-order harness (#996). The delete
  # (`Lifecycle.Delete.delete/2`) held its security `FOR UPDATE`, then
  # assigned each item left with one candidate to it
  # (`News.forget_security/2`): the item's row, then its foreign key's
  # `FOR KEY SHARE` on the security it falls to. A merge of that security
  # holds it `FOR UPDATE` and then rewrites the item's candidates; a delete
  # of it holds it `FOR UPDATE` and then rewrites the item too. Each held
  # what the other then asked for. The delete now takes its own security
  # `FOR UPDATE` and the securities its items fall to `FOR KEY SHARE` in one
  # pass, in id order, before any item, so the writers meet at a security.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits. Every name and host is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.MergeWorlds, only: [merge_securities: 2]
  import Portfolixir.NewsFixtures, only: [feed!: 1, security!: 1, stored_item!: 2]
  import Portfolixir.WorldFixtures, only: [base_world: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.LockRace
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Item
  alias Portfolixir.Repo

  @moduletag :lock_race

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  # An aggregator item ambiguous between the securities `ids`.
  defp ambiguous!(ids) do
    stored_item!(feed!(%{class: "aggregator"}), %{
      title: "Synthetic Quay wins a harbour tender",
      domain: "quay-#{System.unique_integer([:positive])}.example",
      candidates: ids,
      assignment: :ambiguous
    })
  end

  defp delete(security), do: Catalog.delete_security(Actor.owner_ui(), security)

  # The item, assigned to `security` and in one of its stories.
  defp assigned_to!(item_id, security) do
    item = Repo.get!(Item, item_id)
    assert %Item{assignment: :assigned, candidates: []} = item
    assert item.security_id == security.id
    assert %Cluster{security_id: story_security} = Repo.get!(Cluster, item.cluster_id)
    assert story_security == security.id
  end

  # User story (#1470's family; ADR-0056 §2, D4; ADR-0050 §9, §11):
  # As the operator deleting a security that a news item lists beside
  # another one while that other one is merged, or deleted too,
  # I want the two writes to take turns,
  # so that neither is aborted by a deadlock and the item ends assigned to
  # the security that survives both.
  #
  # Acceptance criteria:
  # - A merge holding the securities: the delete of the item's other
  #   candidate waits for it, then deletes and assigns the item to the
  #   merge's target.
  # - A delete holding its security and the item's other candidate: the
  #   merge of that candidate waits for it, then moves the item, now
  #   assigned to its source, onto its target.
  # - Two deletes of the item's two candidates: the second waits for the
  #   first, and is then refused, the item being assigned to it.
  # - No writer deadlocks (40P01).
  describe "a security's delete and an item ambiguous between two securities" do
    test "a merge holding the securities, then a delete of the item's other candidate",
         %{db: db} do
      doomed = security!("Doomed Candidate Quay AG")
      other = security!("Surviving Candidate Quay AG")
      target = security!("Surviving Candidate Quay AG")
      item = ambiguous!([doomed.id, other.id])

      {merged, deleted} =
        LockRace.race!(
          db,
          {fn -> merge_securities(other, target) end, LockRace.locks?("securities")},
          fn -> delete(doomed) end
        )

      assert {:ok, _record, :applied} = merged
      assert {:ok, _deleted} = deleted
      assert Catalog.get_security(doomed.id) == nil
      assigned_to!(item.id, target)
    end

    test "a delete holding its security and the other candidate, then a merge of that one",
         %{db: db} do
      other = security!("Merged Candidate Quay AG")
      target = security!("Merged Candidate Quay AG")
      doomed = security!("Doomed Late Quay AG")
      item = ambiguous!([doomed.id, other.id])

      {deleted, merged} =
        LockRace.race!(
          db,
          {fn -> delete(doomed) end, LockRace.locks?("securities")},
          fn -> merge_securities(other, target) end
        )

      assert {:ok, _deleted} = deleted
      assert {:ok, _record, :applied} = merged
      assigned_to!(item.id, target)
    end

    test "two deletes of the item's two candidates", %{db: db} do
      first = security!("Doomed One Quay AG")
      second = security!("Doomed Two Quay AG")
      item = ambiguous!([first.id, second.id])

      {deleted_second, deleted_first} =
        LockRace.race!(
          db,
          {fn -> delete(second) end, LockRace.locks?("securities")},
          fn -> delete(first) end
        )

      assert {:ok, _deleted} = deleted_second
      assert {:error, {:referenced, %{"news_items" => 1}}} = deleted_first
      assert Catalog.get_security(first.id)
      assigned_to!(item.id, first)
    end
  end

  # User story (#417, #919, #954; ADR-0050 §4 and §10):
  # As the operator deleting a security while a position override for it is
  # cleared on one of my depots,
  # I want the delete and the override writer to take the depot before the
  # security,
  # so that one waits for the other and neither is aborted by a deadlock.
  #
  # Acceptance criteria:
  # - With the delete held right after its first lock and the clear run into
  #   it, neither writer deadlocks.
  # - The delete removes the security and its override; the clear, which
  #   finds the security gone, answers not found and writes nothing.
  test "a security's delete and a clear of its position override do not deadlock", %{db: db} do
    world = base_world(name: "Lock Order Delete", depot_name: "Override Depot")
    security = security!("Doomed Override Quay AG")
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, security, [])

    {deleted, cleared} =
      LockRace.race!(
        db,
        {fn -> delete(security) end, &LockRace.lock?/1},
        fn -> Buckets.clear_position_override(Actor.owner_ui(), world.depot, security) end
      )

    assert {:ok, _deleted} = deleted
    assert {:error, :not_found} = cleared
    assert Catalog.get_security(security.id) == nil
    assert Buckets.position_override(world.depot.id, security.id) == :inherit
  end
end
