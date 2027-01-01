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
  import Portfolixir.NewsFixtures, only: [category!: 0, feed!: 1, security!: 1, stored_item!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.LockRace
  alias Portfolixir.News
  alias Portfolixir.News.Feed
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

  # User story (#1499; ADR-0056 §12; ADR-0050 §9):
  # As the operator removing a feed while a merge of a security it brought
  # news of runs,
  # I want the two to take turns,
  # so that neither is aborted by a deadlock and the news the feed brought
  # ends on the surviving security.
  #
  # Acceptance criteria, for the source's issuer feed, which the merge moves,
  # and for an aggregator's feed, whose items alone it moves:
  # - A delete first: the merge of the issuer feed's security waits at the
  #   feed and, finding it gone, moves nothing and asks for a fresh preview;
  #   the merge of the aggregator's item waits at the item and applies.
  # - A merge first: the delete waits at the feed, or at the item, and then
  #   removes the feed.
  # - Either way the feed is gone, and its item, detached, is on the security
  #   that stays.
  # - An assignment by hand first, which writes the item twice as the merge
  #   does, the item and then its story: the delete waits at the item.
  describe "a feed's delete and a write of its item" do
    test "a delete first, then a merge", %{db: db} do
      holds_feed? = LockRace.locks?("news_feeds", "FOR NO KEY UPDATE")

      for {kind, pause_after?, merged} <- [
            {:issuer, holds_feed?, :plan_changed},
            {:aggregator, LockRace.updates?("news_items"), :applied}
          ] do
        w = fed_world(kind, "Removed First")
        delete = {fn -> News.delete_feed(agent(), w.feed.id) end, pause_after?}
        merge = fn -> merge_securities(w.source, w.target) end
        {deleted, answer} = LockRace.race!(db, delete, merge, row: "#{kind}")

        assert {^kind, {:ok, %{items_detached: 1}}} = {kind, deleted}
        assert {kind, outcome(answer)} == {kind, merged}
        stays = if merged == :applied, do: w.target.id, else: w.source.id
        assert {kind, left(w)} == {kind, {nil, {nil, stays}}}
      end
    end

    test "a merge first, then a delete", %{db: db} do
      for {kind, pause_after?} <- [
            issuer: LockRace.locks?("news_feeds", "FOR NO KEY UPDATE"),
            aggregator: LockRace.updates?("news_items")
          ] do
        w = fed_world(kind, "Removed Last")
        merge = {fn -> merge_securities(w.source, w.target) end, pause_after?}
        delete = fn -> News.delete_feed(agent(), w.feed.id) end
        {answer, deleted} = LockRace.race!(db, merge, delete, row: "#{kind}")

        assert {kind, outcome(answer)} == {kind, :applied}
        assert {^kind, {:ok, %{items_detached: 1}}} = {kind, deleted}
        assert {kind, left(w)} == {kind, {nil, {nil, w.target.id}}}
      end
    end

    test "an assignment first, then a delete", %{db: db} do
      w = fed_world(:aggregator, "Removed While Assigned")
      assign = fn -> News.assign_item(agent(), w.item.id, w.target.id) end
      delete = fn -> News.delete_feed(agent(), w.feed.id) end

      {assigned, deleted} =
        LockRace.race!(db, {assign, LockRace.updates?("news_items")}, delete)

      assert {:ok, %Item{}} = assigned
      assert {:ok, %{items_detached: 1}} = deleted
      assert left(w) == {nil, {nil, w.target.id}}
    end
  end

  # Two securities of one name, and a feed that has brought one item of the
  # source: the source's own feed, or an aggregator's with the item matched.
  defp fed_world(kind, name) do
    [source, target] = for _ <- 1..2, do: security!("#{name} #{kind} AG")
    item = %{title: "Synthetic quarter", domain: "wire.example.com"}

    {bound, matched} =
      if kind == :issuer,
        do: {%{security_id: source.id}, %{}},
        else: {%{}, %{security_id: source.id, assignment: :assigned}}

    feed = feed!(Map.put(bound, :class, kind))
    item = stored_item!(feed, Map.merge(item, matched))
    %{source: source, target: target, feed: feed, item: item}
  end

  defp outcome({:ok, _record, applied}), do: applied
  defp outcome({:error, {reason, _preview}}), do: reason

  # The feed, and the item's feed and security, as they are stored now.
  defp left(w) do
    item = Repo.get!(Item, w.item.id)
    {Repo.get(Feed, w.feed.id), {item.feed_id, item.security_id}}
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
