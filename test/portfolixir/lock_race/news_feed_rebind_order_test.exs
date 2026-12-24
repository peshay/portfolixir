defmodule Portfolixir.LockRace.NewsFeedRebindOrderTest do
  # Sprint 30 plan D-5 item 5, the attack lens on K1 (#1457), break 1: a
  # feed's re-binding (`News.put_feed/3`, a feed with no items, COR1)
  # against a security merge, raced on two real connections by the
  # lock-order harness (#996). The re-binding held the feed `FOR NO KEY
  # UPDATE` (the journal's lock step) and then its UPDATE's foreign key took
  # the new security `FOR KEY SHARE`; the merge holds both securities
  # `FOR UPDATE` and then asks the source's feeds `FOR NO KEY UPDATE`
  # (`News.reassign_security/3`). Each held what the other then asked for.
  # The re-binding now takes the feed's old and new security, and of its
  # categories the new one alone, `FOR KEY SHARE` before the feed, as a
  # fetch does (`Portfolixir.LockTable`, rows 13, 23 and 25).
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits. Every name and host is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.MergeWorlds, only: [merge_securities: 2]
  import Portfolixir.NewsFixtures, only: [category!: 0, feed!: 1, security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.LockRace
  alias Portfolixir.News
  alias Portfolixir.News.Feed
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

  # User story (#1457; ADR-0056 §9, B1; ADR-0050 §9):
  # As the operator re-binding an issuer feed while a merge of its security
  # runs,
  # I want the re-binding and the merge to take turns,
  # so that neither is aborted by a deadlock and the feed ends on the
  # surviving security.
  #
  # Acceptance criteria:
  # - A merge holding the securities' locks, then a re-binding of the
  #   source's feed, which read the feed on the source: it waits, then
  #   writes the feed as the merge left it. Bound to the target, it finds
  #   the feed already there; bound to a third security, it moves the feed
  #   on from the target.
  # - A re-binding holding the feed's lock: the merge waits for it and
  #   applies; the feed is on the target.
  # - Neither writer deadlocks (40P01).
  test "a merge holding the securities, then a re-binding of the source's feed", %{db: db} do
    for row <- ["onto the target", "onto a third security"] do
      [source, target] = for _ <- 1..2, do: security!("Rebound Harbour #{row} AG")
      bound_to = if row == "onto the target", do: target, else: security!("Third Harbour AG")
      feed = feed!(%{class: "issuer", security_id: source.id})

      {merged, rebound} =
        LockRace.race!(
          db,
          {fn -> merge_securities(source, target) end, LockRace.locks?("securities")},
          fn -> News.put_feed(agent(), %{security_id: bound_to.id}, id: feed.id) end,
          row: row
        )

      assert {^row, {:ok, _record, :applied}} = {row, merged}
      assert {^row, {:ok, :updated, %Feed{security_id: answered}}} = {row, rebound}
      stored = Repo.get!(Feed, feed.id).security_id
      assert {row, answered, stored} == {row, bound_to.id, bound_to.id}
    end
  end

  test "a re-binding holding the source's feed, then a merge", %{db: db} do
    [source, target] = for _ <- 1..2, do: security!("Rebind First Harbour AG")
    feed = feed!(%{class: "issuer", security_id: source.id})

    {rebound, merged} =
      LockRace.race!(
        db,
        {fn -> News.put_feed(agent(), %{security_id: target.id}, id: feed.id) end,
         LockRace.locks?("news_feeds", "FOR NO KEY UPDATE")},
        fn -> merge_securities(source, target) end
      )

    assert {:ok, :updated, %Feed{security_id: target_id}} = rebound
    assert target_id == target.id
    assert {:ok, _record, :applied} = merged
    assert Repo.get!(Feed, feed.id).security_id == target.id
  end

  # User story (Sprint 30 closing act, the order lens, finding 1; #1457):
  # As the operator moving a theme's empty feed to another category while the
  # category it leaves is being deleted,
  # I want the move to pass the delete,
  # so that it never waits for a category the feed no longer needs, and never
  # closes a cycle with a delete that takes a category and those under it in
  # another order.
  #
  # Acceptance criteria:
  # - A delete holding the feed's old category: the re-binding onto another
  #   one passes it, because a re-binding takes only the category it binds
  #   the feed to (it once took both, in id order, and waited here).
  # - The delete, resumed, finds no feed on its category and deletes it.
  test "a delete holding the feed's old category, then a re-binding away from it", %{db: db} do
    old = category!()
    new = category!()
    feed = feed!(%{class: "thematic", category_id: old.id})

    {deleted, rebound} =
      LockRace.race!(
        db,
        {fn -> Classifications.delete_category(Actor.owner_ui(), old) end,
         LockRace.locks?("classification_categories")},
        fn -> News.put_feed(agent(), %{category_id: new.id}, id: feed.id) end,
        second: :passes
      )

    assert {:ok, :updated, %Feed{category_id: answered}} = rebound
    assert answered == new.id
    assert {:ok, _deleted} = deleted
    refute Classifications.get_category(old.id)
    assert Repo.get!(Feed, feed.id).category_id == new.id
  end

  # User story (Sprint 30 closing act, the order lens, finding 1; #1457):
  # As the operator re-binding a theme's feed to a narrower category while the
  # broader one is deleted with everything under it,
  # I want the two to take turns,
  # so that neither is aborted by a deadlock.
  #
  # A category's subtree delete deletes its categories leaves first
  # (`Classifications.delete_category/2`), each DELETE taking the row `FOR
  # UPDATE`. The write used to hold the feed's old and new categories in id
  # order, which for a child created after its parent is the opposite order;
  # it now takes only the category it binds the feed to
  # (`Portfolixir.LockTable`, row 25).
  #
  # Acceptance criteria:
  # - A subtree delete holding the child: the re-binding onto it waits. The
  #   delete is refused, since the feed still names the parent, and the feed
  #   is then on the child.
  # - Neither writer deadlocks (40P01).
  test "a subtree delete holding the child, then a re-binding from the parent to it", %{db: db} do
    parent = category!()

    {:ok, child} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: parent.classification_id,
        parent_id: parent.id,
        name: "Synthetic Rivers"
      })

    assert child.id > parent.id
    feed = feed!(%{class: "thematic", category_id: parent.id})

    {deleted, rebound} =
      LockRace.race!(
        db,
        {fn -> Classifications.delete_category(Actor.owner_ui(), parent) end,
         LockRace.query?(~s(DELETE FROM "classification_categories"))},
        fn -> News.put_feed(agent(), %{category_id: child.id}, id: feed.id) end
      )

    assert {:error, refused} = deleted
    assert [id: {"is bound to a news feed or story", _constraint}] = refused.errors
    assert {:ok, :updated, %Feed{category_id: child_id}} = rebound
    assert child_id == child.id
  end
end
