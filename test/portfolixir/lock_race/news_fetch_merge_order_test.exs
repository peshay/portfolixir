defmodule Portfolixir.LockRace.NewsFetchMergeOrderTest do
  # #1457 (Sprint 30 plan, K1): a news fetch against a security merge, a
  # delete, a re-binding and another fetch, raced on two real connections by
  # the lock-order harness (#996). The fetch (`News.Ingest.ingest/3`) held
  # its feed's row `FOR UPDATE` and then inserted items whose foreign key
  # takes their security `FOR KEY SHARE`; the merge holds both securities
  # `FOR UPDATE` and then asks for the source's feeds `FOR NO KEY UPDATE`
  # (`News.reassign_security/3`). Each held what the other then asked for.
  # The fetch now takes the feed's parent row, its security or its category,
  # `FOR KEY SHARE` before the feed, as every other news writer takes the
  # securities before any news row, reads the feed again under its lock, and
  # runs again (at most three times) when the feed's parent changed between
  # the two (`Portfolixir.LockTable`, rows 13 and 23; ADR-0056 D4).
  #
  # The same order meets a category's delete, which holds the category
  # `FOR UPDATE` and then asks the feeds that name it `FOR KEY SHARE`
  # (the foreign key's restrict check).
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits. Every name and host is synthetic.
  use ExUnit.Case, async: false

  import Ecto.Query, only: [from: 2]
  import ExUnit.CaptureLog, only: [capture_log: 1]
  import Portfolixir.MergeWorlds, only: [merge_securities: 2]
  import Portfolixir.NewsFixtures, only: [category!: 0, feed!: 1, security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.LockRace
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Feed
  alias Portfolixir.News.FeedDay
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Scheduler
  alias Portfolixir.Repo
  alias Portfolixir.ScratchDatabase

  @moduletag :lock_race

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp issuer_feed!(security), do: feed!(%{class: "issuer", security_id: security.id})
  defp thematic_feed!(category), do: feed!(%{class: "thematic", category_id: category.id})

  # Two securities of one name (the merge's resolvability guard), each with
  # an issuer feed of its own.
  defp world(name) do
    [source, target] = for _ <- 1..2, do: security!("#{name} AG")

    %{
      source: source,
      target: target,
      feeds: %{source: issuer_feed!(source), target: issuer_feed!(target)}
    }
  end

  defp parsed do
    n = System.unique_integer([:positive])

    %Parsed{
      title: "Synthetic Harbour reports a quarter #{n}",
      link: "https://newsroom.example.com/release-#{n}"
    }
  end

  defp fetch(feed, item), do: Ingest.ingest(feed, [item], DateTime.utc_now())

  # A fetch that raises answers what it raised: the harness fails a race
  # whose writer raises, and these cases assert on the raise.
  defp fetch_or_raise(feed, item) do
    fetch(feed, item)
  rescue
    error -> {:raised, error}
  end

  defp items(item), do: Repo.all(from(i in Item, where: i.canonical_url == ^item.link))

  # Where the one stored item and its story are filed, as `field` says.
  defp filed(item, field) do
    assert [%Item{} = stored] = items(item)
    {Map.fetch!(stored, field), Map.fetch!(Repo.get!(Cluster, stored.cluster_id), field)}
  end

  defp rebind(feed, security),
    do: News.put_feed(agent(), %{security_id: security.id}, id: feed.id)

  # User story (#1457; ADR-0056 §4, D4; ADR-0050 §9):
  # As the operator merging a security while the fetcher stores the news of
  # an issuer feed of either side,
  # I want the fetch and the merge to take turns,
  # so that neither is aborted by a deadlock, no fetched item is lost, and
  # every item of the merged-away security ends on the surviving one.
  #
  # Acceptance criteria, for the source's feed and for the target's:
  # - A fetch holding its feed's lock: the merge waits for it and applies;
  #   the item the fetch stored ends in a story of the target.
  # - A merge holding the securities' locks: the fetch waits for it, then
  #   stores its item in a story of the target.
  # - Either way the source's feed ends on the target.
  # - Neither writer deadlocks (40P01) and no item is counted invalid.
  describe "a fetch and a security merge" do
    test "a fetch holding its feed's lock, then a merge", %{db: db} do
      for {row, side} <- [{"the source's feed", :source}, {"the target's feed", :target}] do
        w = world("Fetch First Harbour #{side}")
        item = parsed()

        # The fetch folds its item into the stories of its feed's security
        # after its commit, which the merge, released by that commit, may
        # already be removing: that recluster is then refused and logged (the
        # moduledoc of `News.Ingest`), and the merge's own full recluster of
        # the target takes the item.
        log =
          capture_log(fn ->
            outcomes =
              LockRace.race!(
                db,
                {fn -> fetch(w.feeds[side], item) end, LockRace.locks?("news_feeds")},
                fn -> merge_securities(w.source, w.target) end,
                row: row
              )

            send(self(), {:outcomes, outcomes})
          end)

        assert_received {:outcomes, {fetched, merged}}
        assert {^row, {:ok, %{stored: 1, invalid: 0}}} = {row, fetched}
        assert {^row, {:ok, _record, :applied}} = {row, merged}
        assert {row, filed(item, :security_id)} == {row, {w.target.id, w.target.id}}
        assert {row, Repo.get!(Feed, w.feeds.source.id).security_id} == {row, w.target.id}

        for line <- String.split(log, "\n", trim: true), line =~ "[warning]" do
          assert line =~ "news stories of {:security, #{w.source.id}} (en) not written", row
        end
      end
    end

    test "a merge holding the securities' locks, then a fetch", %{db: db} do
      for {row, side} <- [{"the source's feed", :source}, {"the target's feed", :target}] do
        w = world("Merge First Harbour #{side}")
        item = parsed()

        {merged, fetched} =
          LockRace.race!(
            db,
            {fn -> merge_securities(w.source, w.target) end, LockRace.locks?("securities")},
            fn -> fetch(w.feeds[side], item) end,
            row: row
          )

        assert {^row, {:ok, _record, :applied}} = {row, merged}
        assert {^row, {:ok, %{stored: 1, invalid: 0}}} = {row, fetched}
        assert {row, filed(item, :security_id)} == {row, {w.target.id, w.target.id}}
        assert {row, Repo.get!(Feed, w.feeds.source.id).security_id} == {row, w.target.id}
      end
    end
  end

  # User story (#1457; ADR-0056 §2, §4, D4):
  # As the operator re-binding a feed that has no items yet while the
  # fetcher stores its first news,
  # I want the fetch to store its items on the security the feed names when
  # it commits,
  # so that no item lands on a security the feed no longer names and none is
  # lost.
  #
  # Acceptance criteria:
  # - A fetch holding the feed's first security `FOR KEY SHARE`: the
  #   re-binding passes (it asks neither lock the fetch holds), the fetch
  #   finds the feed moved under its lock, runs again on the new security
  #   and stores its item there, counted `stored`, not `invalid`.
  # - A feed re-bound at each of the fetch's three attempts: the fetch
  #   gives up and raises, stores nothing, and the scheduler records the
  #   fetch as failed on the feed (`last_error`, one error in the day's
  #   row), so the item is not lost silently: the next fetch reads it again.
  describe "the feed's parent changing between the fetch's two locks" do
    test "a fetch holding the feed's security, then a re-binding of the feed", %{db: db} do
      first = security!("Rebound Harbour AG")
      second = security!("Rebound Harbour Second AG")
      feed = issuer_feed!(first)
      item = parsed()

      {fetched, rebound} =
        LockRace.race!(
          db,
          {fn -> fetch(feed, item) end, LockRace.locks?("securities", "FOR KEY SHARE")},
          fn -> rebind(feed, second) end,
          second: :passes
        )

      assert {:ok, :updated, %Feed{security_id: second_id}} = rebound
      assert second_id == second.id
      assert {:ok, %{stored: 1, invalid: 0}} = fetched
      assert filed(item, :security_id) == {second.id, second.id}
    end

    test "a feed re-bound at every attempt: the fetch gives up after three and is recorded",
         %{db: db} do
      [first | rest] = for n <- 0..3, do: security!("Restless Harbour #{n} AG")
      feed = issuer_feed!(first)
      item = parsed()
      {:ok, next} = Agent.start_link(fn -> rest end)
      parent_lock? = LockRace.locks?("securities", "FOR KEY SHARE")

      # Each time the fetch has locked a security, another connection
      # re-binds the feed to the next one and commits, before the fetch
      # locks the feed.
      rebind_next = fn ->
        case Agent.get_and_update(next, &Enum.split(&1, 1)) do
          [] ->
            :ok

          [security] ->
            {:ok, :updated, _feed} =
              fn -> ScratchDatabase.run(db, fn -> rebind(feed, security) end) end
              |> Task.async()
              |> Task.await()
        end
      end

      handler = "restless-feed-#{System.unique_integer([:positive])}"

      :ok =
        :telemetry.attach(
          handler,
          [:portfolixir, :repo, :query],
          fn _event, _measurements, metadata, _config ->
            if Process.get(:restless_fetch) && parent_lock?.(metadata), do: rebind_next.()
          end,
          nil
        )

      fetch_it = fn feed, _opts ->
        ScratchDatabase.run(db, fn ->
          Process.put(:restless_fetch, true)
          fetch(feed, item)
        end)
      end

      try do
        log =
          capture_log(fn ->
            assert Scheduler.run_one(feed.id, fetch: fetch_it) == {:error, "fetch_failed"}
          end)

        assert log =~ "news feed #{feed.id} was rebound 3 times during one fetch"
      after
        :telemetry.detach(handler)
      end

      assert items(item) == []
      stored_feed = Repo.get!(Feed, feed.id)
      assert stored_feed.last_error == "fetch_failed"
      assert stored_feed.security_id == List.last(rest).id
      assert [%FeedDay{errors: 1}] = Repo.all(from(d in FeedDay, where: d.feed_id == ^feed.id))
    end
  end

  # User story (#1457; ADR-0056 §12):
  # As the operator removing a feed while the fetcher stores its news,
  # I want the fetch to fail cleanly on the removed feed,
  # so that no deadlock aborts the removal and no item is stored on a feed
  # that is gone.
  #
  # Acceptance criteria:
  # - A fetch holding the feed's security: the delete passes, and the fetch
  #   finds no feed under its lock and raises (the scheduler records it), as
  #   a fetch of an already deleted feed does. Nothing is stored.
  # - A delete holding the feed's row: the fetch takes the security, waits
  #   at the feed, and then raises the same way.
  describe "a feed deleted around the fetch's two locks" do
    test "a fetch holding the feed's security, then the feed's delete", %{db: db} do
      feed = issuer_feed!(security!("Removed Harbour AG"))
      item = parsed()

      {fetched, deleted} =
        LockRace.race!(
          db,
          {fn -> fetch_or_raise(feed, item) end, LockRace.locks?("securities", "FOR KEY SHARE")},
          fn -> News.delete_feed(agent(), feed.id) end,
          second: :passes
        )

      assert {:ok, %{feed: %Feed{}}} = deleted
      assert {:raised, %Ecto.NoResultsError{}} = fetched
      assert items(item) == []
      refute Repo.get(Feed, feed.id)
    end

    test "a delete holding the feed's row, then a fetch of it", %{db: db} do
      feed = issuer_feed!(security!("Removing Harbour AG"))
      item = parsed()

      {deleted, fetched} =
        LockRace.race!(
          db,
          {fn -> News.delete_feed(agent(), feed.id) end, LockRace.locks?("news_feeds")},
          fn -> fetch_or_raise(feed, item) end
        )

      assert {:ok, %{feed: %Feed{}}} = deleted
      assert {:raised, %Ecto.NoResultsError{}} = fetched
      assert items(item) == []
    end
  end

  # User story (#1457; ADR-0056 §4):
  # As the operator whose scheduler and a manual "fetch now" fetch one feed
  # at once,
  # I want the two fetches to take turns,
  # so that an item both read is stored once.
  #
  # Acceptance criteria:
  # - A fetch holding its feed's row: the second takes the security beside
  #   it (`KS` meets `KS`), waits at the feed, and then reads the item as
  #   known; one row.
  test "two fetches of one feed", %{db: db} do
    security = security!("Twice Harbour AG")
    feed = issuer_feed!(security)
    item = parsed()

    {first, second} =
      LockRace.race!(
        db,
        {fn -> fetch(feed, item) end, LockRace.locks?("news_feeds")},
        fn -> fetch(feed, item) end
      )

    assert {:ok, %{stored: 1, invalid: 0}} = first
    assert {:ok, %{stored: 0, known: 1, invalid: 0}} = second
    assert filed(item, :security_id) == {security.id, security.id}
  end

  # User story (#1457; ADR-0050 §11; ADR-0056 §2):
  # As the operator deleting a security while the fetcher stores the news of
  # its issuer feed,
  # I want the delete to wait for the fetch,
  # so that the delete is refused (a feed names the security) without a
  # deadlock and the fetched item is stored.
  test "a fetch holding its feed's lock, then the security's delete", %{db: db} do
    security = security!("Kept Harbour AG")
    feed = issuer_feed!(security)
    item = parsed()

    {fetched, deleted} =
      LockRace.race!(
        db,
        {fn -> fetch(feed, item) end, LockRace.locks?("news_feeds")},
        fn -> Catalog.delete_security(Actor.owner_ui(), security) end
      )

    assert {:ok, %{stored: 1, invalid: 0}} = fetched
    assert {:error, {:referenced, _referenced_by}} = deleted
    assert filed(item, :security_id) == {security.id, security.id}
  end

  # User story (#1457; ADR-0056 §2, §4):
  # As the operator deleting a category, or the category above it, while the
  # fetcher stores the news of a thematic feed bound to it,
  # I want the delete to be refused without a deadlock,
  # so that the fetched item is stored and the category kept.
  #
  # Acceptance criteria:
  # - A fetch holding its feed's lock: the delete of the feed's category, or
  #   of the one above it (the subtree delete, leaves first), waits at the
  #   feed's category and is refused; the item is stored in a story there,
  #   and both categories stay.
  # - A delete holding the feed's category: the fetch waits at the category,
  #   the delete is refused, and the item is stored.
  describe "a thematic fetch and a category's delete" do
    test "a fetch holding its feed's lock, then the delete", %{db: db} do
      for row <- ["the feed's category", "the category above it"] do
        parent = category!()

        {:ok, child} =
          Classifications.create_category(Actor.owner_ui(), %{
            classification_id: parent.classification_id,
            parent_id: parent.id,
            name: "Rivers"
          })

        doomed = if row == "the feed's category", do: child, else: parent
        feed = thematic_feed!(child)
        item = parsed()

        {fetched, deleted} =
          LockRace.race!(
            db,
            {fn -> fetch(feed, item) end, LockRace.locks?("news_feeds")},
            fn -> Classifications.delete_category(Actor.owner_ui(), doomed) end,
            row: row
          )

        assert {^row, {:ok, %{stored: 1, invalid: 0}}} = {row, fetched}
        assert {^row, {:error, %Ecto.Changeset{}}} = {row, deleted}
        assert {row, filed(item, :category_id)} == {row, {child.id, child.id}}
        for kept <- [child, parent], do: assert(Classifications.get_category(kept.id), row)
      end
    end

    test "a delete holding the feed's category, then a fetch", %{db: db} do
      category = category!()
      feed = thematic_feed!(category)
      item = parsed()

      {deleted, fetched} =
        LockRace.race!(
          db,
          {fn -> Classifications.delete_category(Actor.owner_ui(), category) end,
           LockRace.locks?("classification_categories")},
          fn -> fetch(feed, item) end
        )

      assert {:error, %Ecto.Changeset{}} = deleted
      assert {:ok, %{stored: 1, invalid: 0}} = fetched
      assert filed(item, :category_id) == {category.id, category.id}
      assert Classifications.get_category(category.id)
    end
  end
end
