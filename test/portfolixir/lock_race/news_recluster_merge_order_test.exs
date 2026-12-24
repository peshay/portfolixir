defmodule Portfolixir.LockRace.NewsReclusterMergeOrderTest do
  # #1470 (Sprint 31 plan, K1): a recluster of a scope's stories, and
  # retention, against a merge or a delete of the scope's security or
  # category, raced on two real connections by the lock-order harness
  # (#996). The recluster (`Stories.recluster/4`) takes its scope's advisory
  # lock, writes the stories (an UPDATE takes each story's row) and then
  # moves the items into them (an UPDATE of each item's row). The merge holds
  # both securities `FOR UPDATE` and then writes the source's items
  # (`scope_at`), its stories (`security_id`, a column of a unique index, so
  # each story `FOR UPDATE`) and its items again
  # (`News.reassign_security/3`). A recluster holding a story and a merge
  # holding its items each ask what the other holds. The scope's lock
  # (`Stories.lock_scope/2`, behind `recluster/4`, `remove/5` and `lock/2`)
  # now takes the scope's parent row, its security or its category,
  # `FOR KEY SHARE` before its advisory lock, as every other news writer
  # takes the securities before any news row (`Portfolixir.LockTable`, rows
  # 13 and 28; ADR-0056 D4), so the writers meet at the parent.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits. Every name and host is synthetic.
  use ExUnit.Case, async: false

  import Ecto.Query, only: [from: 2]
  import Portfolixir.MergeWorlds, only: [merge_securities: 2]
  import Portfolixir.NewsFixtures, only: [category!: 0, feed!: 1, security!: 1, stored_item!: 2]
  import Portfolixir.WorldFixtures, only: [unique: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.LockRace
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Retention
  alias Portfolixir.News.Stories
  alias Portfolixir.Repo

  @moduletag :lock_race

  @title "Synthetic Quay wins a harbour tender"
  @hour 3600
  @expired 100 * 24 * @hour

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  # An item of the scope with the one title, first seen `age` seconds ago, on
  # a feed of its own, not yet in any story.
  defp item!(scope, age \\ @hour)

  defp item!({:security, id}, age) do
    stored_item!(feed!(%{class: "aggregator"}), Map.put(fields(age), :security_id, id))
  end

  defp item!({:category, id}, age),
    do: stored_item!(feed!(%{class: "thematic", category_id: id}), fields(age))

  defp fields(age) do
    at = DateTime.add(DateTime.utc_now(), -age, :second)
    domain = "quay-#{System.unique_integer([:positive])}.example"
    %{title: @title, domain: domain, assignment: :assigned, first_seen_at: at, published_at: at}
  end

  # Two securities of one name, which no third one of the run carries (the
  # merge's resolvability guard).
  defp pair!(name) do
    name = unique(name)
    for _ <- 1..2, do: security!("#{name} AG")
  end

  # A category and one below it.
  defp branch! do
    parent = category!()

    {:ok, child} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: parent.classification_id,
        parent_id: parent.id,
        name: "Synthetic Canals"
      })

    {parent, child}
  end

  defp delete_category(category),
    do: Classifications.delete_category(Actor.owner_ui(), category)

  defp recluster(scope, opts \\ []),
    do: Stories.recluster(scope, "en", DateTime.utc_now(), opts)

  # The advisory lock of one scope and language (row 28's second lock): the
  # race pauses on this scope's, not on another's a run reaches first.
  defp locks_scope?({kind, id}) do
    key = :erlang.phash2({kind, id, "en"})

    fn
      %{query: query, params: params} when is_binary(query) and is_list(params) ->
        query =~ "pg_advisory_xact_lock" and key in params

      _metadata ->
        false
    end
  end

  # The story the item is in; the item and the story are `security`'s.
  defp story_of!(item_id, security) do
    %Item{cluster_id: story_id, security_id: item_security} = Repo.get!(Item, item_id)
    assert %Cluster{security_id: story_security} = Repo.get!(Cluster, story_id)
    assert {item_security, story_security} == {security.id, security.id}
    story_id
  end

  defp stories(field, id),
    do: Repo.aggregate(from(c in Cluster, where: field(c, ^field) == ^id), :count)

  # User story (#1470; ADR-0056 §4, D4; ADR-0050 §9):
  # As the operator merging a security while its news stories are
  # rewritten,
  # I want the recluster and the merge to take turns,
  # so that neither is aborted by a deadlock and every item of the
  # merged-away security ends in a story of the surviving one.
  #
  # Acceptance criteria:
  # - A recluster holding a story of the source: the merge waits for it and
  #   applies; the item the recluster folded in ends in the target's story.
  # - A merge holding the source's items: the recluster of the source waits
  #   for it, and then finds nothing left to write; the merge's own
  #   recluster of the target folds the item in.
  # - A fetch's recluster after its commit, holding a story of the source:
  #   the merge waits for it and applies.
  # - Neither writer deadlocks (40P01).
  describe "a recluster and a security merge" do
    # The source has one story of one item.
    setup do
      [source, target] = pair!("Recluster Merge Quay")
      first = item!({:security, source.id})
      {:ok, _} = recluster({:security, source.id})
      %{source: source, target: target, story_id: story_of!(first.id, source)}
    end

    test "a recluster holding a story of the source, then a merge", %{db: db} = ctx do
      second = item!({:security, ctx.source.id})

      {reclustered, merged} =
        LockRace.race!(
          db,
          {fn -> recluster({:security, ctx.source.id}) end, LockRace.updates?("news_clusters")},
          fn -> merge_securities(ctx.source, ctx.target) end
        )

      assert {:ok, %{stories: 1, moved: 1}} = reclustered
      assert {:ok, _record, :applied} = merged
      assert story_of!(second.id, ctx.target) == ctx.story_id
    end

    test "a merge holding the source's items, then a recluster of the source",
         %{db: db} = ctx do
      second = item!({:security, ctx.source.id})

      {merged, reclustered} =
        LockRace.race!(
          db,
          {fn -> merge_securities(ctx.source, ctx.target) end, LockRace.updates?("news_items")},
          fn -> recluster({:security, ctx.source.id}) end
        )

      assert {:ok, _record, :applied} = merged
      assert {:ok, %{stories: 0}} = reclustered
      assert story_of!(second.id, ctx.target) == ctx.story_id
    end

    test "a fetch's recluster after its commit, holding a story, then a merge",
         %{db: db} = ctx do
      feed = feed!(%{class: "issuer", security_id: ctx.source.id})
      parsed = %Parsed{title: @title, link: "https://newsroom.example.com/k1-tender"}

      {fetched, merged} =
        LockRace.race!(
          db,
          {fn -> Ingest.ingest(feed, [parsed], DateTime.utc_now()) end,
           LockRace.updates?("news_clusters")},
          fn -> merge_securities(ctx.source, ctx.target) end
        )

      assert {:ok, %{stored: 1, invalid: 0}} = fetched
      assert {:ok, _record, :applied} = merged
      item = Repo.get_by!(Item, canonical_url: parsed.link)
      assert story_of!(item.id, ctx.target) == ctx.story_id
    end
  end

  # User story (#1470; ADR-0056 §4, §12, D4; ADR-0050 §9):
  # As the operator whose news layer is pruned while a security is merged,
  # I want the pruning and the merge to take turns,
  # so that neither is aborted by a deadlock and no item or story is left on
  # a security that no longer exists.
  #
  # Acceptance criteria:
  # - Retention holding the source's scope: the merge waits, and applies; the
  #   expired item and its story are gone, the fresh one is the target's.
  # - A merge holding the securities: retention waits, finds the source's
  #   scope empty and removes nothing of it; every item is the target's, and
  #   the next run removes the expired one there.
  describe "retention and a security merge" do
    setup do
      [source, target] = pair!("Retention Merge Quay")
      old = item!({:security, source.id}, @expired)
      fresh = item!({:security, source.id})
      {:ok, _} = recluster({:security, source.id}, full: true)
      %{source: source, target: target, old: old, fresh: fresh}
    end

    test "retention holding the source's scope, then a merge", %{db: db} = ctx do
      old_story = story_of!(ctx.old.id, ctx.source)

      {retained, merged} =
        LockRace.race!(
          db,
          {fn -> Retention.run(DateTime.utc_now()) end, locks_scope?({:security, ctx.source.id})},
          fn -> merge_securities(ctx.source, ctx.target) end
        )

      assert {:ok, %{items: 1}} = retained
      assert {:ok, _record, :applied} = merged
      refute Repo.get(Item, ctx.old.id)
      refute Repo.get(Cluster, old_story)
      story_of!(ctx.fresh.id, ctx.target)
    end

    test "a merge holding the securities, then retention", %{db: db} = ctx do
      {merged, retained} =
        LockRace.race!(
          db,
          {fn -> merge_securities(ctx.source, ctx.target) end, LockRace.locks?("securities")},
          fn -> Retention.run(DateTime.utc_now()) end
        )

      assert {:ok, _record, :applied} = merged
      assert {:ok, %{items: 0}} = retained
      refute Catalog.get_security(ctx.source.id)
      # The expired item moved to the target before retention read the
      # source's scope: it waits for the next run, in the target's story.
      for item <- [ctx.old, ctx.fresh], do: story_of!(item.id, ctx.target)
      assert stories(:security_id, ctx.source.id) == 0

      assert {:ok, %{items: 1}} = Retention.run(DateTime.utc_now())
      refute Repo.get(Item, ctx.old.id)
    end
  end

  # User story (#1470; ADR-0056 §4, D4):
  # As the operator deleting a category or a security while the stories
  # filed under it are rewritten,
  # I want the two to take turns at the category or the security,
  # so that neither is aborted by a deadlock and no story names one that no
  # longer exists.
  #
  # Acceptance criteria:
  # - A category's recluster holding the category: its subtree delete waits
  #   and is refused (the story now names the category).
  # - A subtree delete holding the categories, or a security's delete holding
  #   the security: a recluster of the scope waits, then writes nothing.
  describe "a recluster and a delete of what its scope names" do
    test "a recluster holding the category, then the category's subtree delete", %{db: db} do
      {parent, _child} = branch!()
      item = item!({:category, parent.id})

      {reclustered, deleted} =
        LockRace.race!(
          db,
          {fn -> recluster({:category, parent.id}) end, locks_scope?({:category, parent.id})},
          fn -> delete_category(parent) end
        )

      assert {:ok, %{stories: 1, created: 1}} = reclustered
      assert {:error, _reason} = deleted
      story_id = Repo.get!(Item, item.id).cluster_id
      assert Repo.get!(Cluster, story_id).category_id == parent.id
      assert Classifications.get_category(parent.id)
    end

    test "a subtree delete holding a category, then a recluster of its scope", %{db: db} do
      {parent, child} = branch!()

      {deleted, reclustered} =
        LockRace.race!(
          db,
          {fn -> delete_category(parent) end,
           LockRace.query?(~s(DELETE FROM "classification_categories"))},
          fn -> recluster({:category, child.id}) end
        )

      assert {:ok, _category} = deleted
      assert {:ok, %{stories: 0}} = reclustered
      refute Classifications.get_category(child.id)
      assert stories(:category_id, child.id) == 0
    end

    test "a security's delete holding it, then a recluster of its scope", %{db: db} do
      doomed = security!("Vanishing Scope Quay AG")

      {deleted, reclustered} =
        LockRace.race!(
          db,
          {fn -> Catalog.delete_security(Actor.owner_ui(), doomed) end,
           LockRace.locks?("securities")},
          fn -> recluster({:security, doomed.id}) end
        )

      assert {:ok, _deleted} = deleted
      assert {:ok, %{stories: 0}} = reclustered
      refute Catalog.get_security(doomed.id)
    end
  end
end
