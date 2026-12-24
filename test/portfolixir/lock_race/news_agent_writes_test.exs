defmodule Portfolixir.LockRace.NewsAgentWritesTest do
  # The news writes an agent makes, raced on two real connections by the
  # lock-order harness (#996): an assignment (`news.assign`, Sprint 28 N4)
  # and a digest consumer's creation (N3).
  #
  # news.assign took the matcher's advisory lock, the scope lock of the
  # item's security, the item's row FOR UPDATE, and then the target security
  # FOR KEY SHARE. A security merge takes both securities FOR UPDATE first
  # and the source's items' rows later (`Portfolixir.News.reassign_security/3`).
  # So each held what the other waited for. Since the closing act (AT4)
  # news.assign holds the securities first, in id order
  # (`Portfolixir.LockTable`, row 21).
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits.
  #
  # Every name is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.MergeWorlds, only: [merge_securities: 2]
  import Portfolixir.NewsFixtures, only: [aggregator_item!: 1, security!: 1, watched!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.LockRace
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.DigestConsumer
  alias Portfolixir.News.DigestCursor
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

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  # Two securities of one name (the merge's resolvability guard), and an item
  # whose title names the source alone.
  defp world(name) do
    n = System.unique_integer([:positive])
    source = watched!("#{name} AG", "Sourcetoken#{n}")
    target = watched!("#{name} AG", "Targettoken#{n}")
    item = aggregator_item!("Sourcetoken#{n} reports third quarter results")
    assert {item.assignment, item.security_id} == {:assigned, source.id}
    %{source: source, target: target, item: item}
  end

  # User story (plan D-8 carry-forward 5, the order lens; #1470):
  # As the operator merging a security while my agent assigns one of its
  # news items by hand,
  # I want the two writes to wait for each other in one order,
  # so that neither fails with a deadlock and the item ends where the later
  # write puts it.
  #
  # Acceptance criteria:
  # - The assignment holding the item's row: the merge waits and applies.
  # - The merge holding the securities, and moving the item under the
  #   assignment: the assignment read the item in the source's scope and
  #   holds the securities it names, in id order; it then finds the item in
  #   a scope whose security it does not hold, rolls back and runs again,
  #   and the item and its story land on the security it names.
  describe "an assignment and a merge" do
    test "an assignment holding the item's lock, then a merge of its security", %{db: db} do
      w = world("Assign First Harbour")

      {assigned, merged} =
        LockRace.race!(
          db,
          {fn -> News.assign_item(agent(), w.item.id, w.target.id) end,
           LockRace.locks?("news_items")},
          fn -> merge_securities(w.source, w.target) end
        )

      assert {:ok, _item} = assigned
      assert {:ok, _record, :applied} = merged
      assert Repo.get!(Item, w.item.id).security_id == w.target.id
    end

    test "a merge holding the securities, then an assignment of an item it moves", %{db: db} do
      third = security!("Assign Third Quay AG")
      w = world("Assign Merge Quay")

      {merged, assigned} =
        LockRace.race!(
          db,
          {fn -> merge_securities(w.source, w.target) end, LockRace.locks?("securities")},
          fn -> News.assign_item(agent(), w.item.id, third.id) end
        )

      assert {:ok, _record, :applied} = merged
      assert {:ok, %Item{security_id: answered, assignment: :assigned}} = assigned
      assert answered == third.id
      assert %Cluster{} = story = Repo.get!(Cluster, Repo.get!(Item, w.item.id).cluster_id)
      assert story.security_id == third.id
    end
  end

  # User story (ADR-0056 C3, §9 at least once; closing act, AT8):
  # As the operator whose agent assigns an item while another write holds
  # the target security,
  # I want the item to enter its new scope at the time the assignment
  # writes, not at the time it started waiting,
  # so that a consumer that confirmed a position while it waited still
  # reads the item as new.
  #
  # Acceptance criteria:
  # - An assignment that waited on a lock of the target security stamps
  #   scope_at after the holder's last statement, not before its wait.
  test "an assignment that waited on its target stamps scope_at after the wait", %{db: db} do
    w = world("Waiting Harbour")

    {released_at, assigned} =
      LockRace.race!(
        db,
        {fn ->
           {:ok, at} =
             Repo.transaction(fn ->
               Repo.query!("SELECT id FROM securities WHERE id = $1 FOR UPDATE", [w.target.id])
               DateTime.utc_now()
             end)

           at
         end, LockRace.query?("FOR UPDATE")},
        fn -> News.assign_item(agent(), w.item.id, w.target.id) end
      )

    assert {:ok, %Item{scope_at: scope_at}} = assigned

    assert DateTime.compare(scope_at, released_at) == :gt,
           "scope_at #{scope_at} was read before the wait, which ended after #{released_at}"
  end

  # User story (ADR-0056 §9, the cap; plan D-8 security lens):
  # As the operator whose agents name consumers concurrently,
  # I want two new consumers racing for the last slot to leave exactly 32,
  # so that the cap holds under concurrency.
  #
  # Acceptance criteria:
  # - With 31 stored, two creations racing: one is stored, the other is
  #   refused with the cap; the second waits on the first's creation lock.
  test "two new consumers racing for the 32nd slot: one stored, one refused", %{db: db} do
    key = :crypto.strong_rand_bytes(32)
    now = DateTime.utc_now()
    for n <- 1..31, do: {:ok, _} = DigestCursor.consumer("slot-#{n}", nil, now, key)

    {first, second} =
      LockRace.race!(
        db,
        {fn -> DigestCursor.consumer("racer-a", nil, now, key) end,
         LockRace.query?("pg_advisory_xact_lock")},
        fn -> DigestCursor.consumer("racer-b", nil, now, key) end
      )

    assert {:ok, %DigestConsumer{name: "racer-a"}} = first
    assert second == {:error, {:cap, 32}}
    assert Repo.aggregate(DigestConsumer, :count) == 32
  end
end
