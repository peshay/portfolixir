defmodule Portfolixir.LockRace.NewsRetierOrderTest do
  # ADR-0056 E1 "Order" (#1444): a rating that re-rates stored items, raced
  # on two real connections by the lock-order harness (#996) against a fetch
  # storing items, a promotion of a story, an assignment by hand, another
  # rating, a security merge and retention. A deadlock, a writer that never
  # waits and a writer that raises each fail the race. The locks are rows 22
  # and 23 of `Portfolixir.LockTable`.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits. Every name and host is synthetic, every rated domain this
  # module's own.
  use ExUnit.Case, async: false

  import Ecto.Query, only: [from: 2]
  import Portfolixir.MergeWorlds, only: [merge_securities: 2]
  import Portfolixir.NewsFixtures, only: [feed!: 1, security!: 1, stored_item!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.LockRace
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Retention
  alias Portfolixir.News.Source
  alias Portfolixir.News.Sources
  alias Portfolixir.News.Stories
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

  # Two labels: the domain is its only suffix, so a rating takes one tier
  # lock (`Sources`), and the pause holds the lock the other writer asks for.
  defp domain, do: "order-#{System.unique_integer([:positive])}.example"

  defp rate!(domain, tier), do: {:ok, %Source{}} = Sources.put_source(agent(), domain, tier)

  # An aggregator item of `domain` that names no security: unassigned.
  defp parsed(domain) do
    n = System.unique_integer([:positive])

    %Parsed{
      title: "A synthetic market wrap #{n}",
      link: "https://search.example.com/r?u=order-#{n}",
      source_domain: domain
    }
  end

  defp fetch(feed, item), do: Ingest.ingest(feed, [item], DateTime.utc_now())

  # One item of `domain` as a fetch stores it, unassigned.
  defp fetch!(domain) do
    feed = feed!(%{class: "aggregator"})
    {:ok, %{stored: 1}} = fetch(feed, parsed(domain))
    Repo.get_by!(Item, feed_id: feed.id)
  end

  # The tiers of the items `feed` stored.
  defp tiers(feed), do: Repo.all(from(i in Item, where: i.feed_id == ^feed.id, select: i.tier))

  # A story of `security` of one aggregator item of `domain`, stored with
  # the tier its domain has now and first seen `days` ago.
  defp story!(security, domain, days \\ 0) do
    at = DateTime.add(DateTime.utc_now(), -days * 86_400 - 3600, :second)

    item =
      stored_item!(feed!(%{class: "aggregator"}), %{
        title: "Synthetic Quay wins a harbour tender",
        domain: domain,
        security_id: security.id,
        assignment: :assigned,
        first_seen_at: at
      })

    {:ok, _} = Stories.recluster({:security, security.id}, "en", DateTime.utc_now(), full: true)
    item = Repo.get!(Item, item.id)
    {item, Repo.get!(Cluster, item.cluster_id)}
  end

  defp promote(security, story) do
    News.append_note_from_story(
      agent(),
      %{"security_id" => security.id, "author" => "agent", "body" => "Synthetic."},
      story.id
    )
  end

  defp counts(domain) do
    %Source{id: id} = Repo.get_by!(Source, domain: domain)

    [entry | _] = Journal.list_entries(resource_type: "news_source", resource_id: to_string(id))
    Map.take(entry.after, ~w(items_rerated items_removed items_kept_promoted))
  end

  # The rating's own tier lock (row 22).
  defp rating_lock?(metadata), do: LockRace.query?("news tier: rating").(metadata)

  # The fetch's shared tier lock of `domain` itself (row 23). A fetch of a
  # subdomain's item takes one key per suffix, one query each, in ascending
  # key order (`Sources.lock_ingest/1`), so its first lock may be the
  # subdomain's key: paused there, it does not yet hold the key a rating of
  # `domain` asks for. Paused after this one, it does.
  defp ingest_lock_of?(domain) do
    ingest_lock? = LockRace.query?("news tier: ingest")
    key = :erlang.phash2(domain)
    &(ingest_lock?.(&1) and match?(%{params: [_tier_lock, ^key]}, &1))
  end

  # Any story's scope lock (`Stories.lock/2`). A promotion takes its story's
  # security `FOR KEY SHARE` before it (the closing act's order lens,
  # finding 2), which a rating's own `FOR KEY SHARE` does not wait for.
  defp any_scope_lock?(metadata), do: LockRace.query?("pg_advisory_xact_lock($1, $2)").(metadata)

  # Counts the rating's tier locks taken from now on, on any connection;
  # answers a function that reads the count and stops counting.
  defp count_rating_locks do
    test = self()
    handler = "retier-attempts-#{System.unique_integer([:positive])}"

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        fn _event, _measurements, metadata, _config ->
          if rating_lock?(metadata), do: send(test, {:rating_lock, handler})
        end,
        nil
      )

    fn ->
      :telemetry.detach(handler)
      count_messages({:rating_lock, handler}, 0)
    end
  end

  defp count_messages(message, count) do
    receive do
      ^message -> count_messages(message, count + 1)
    after
      0 -> count
    end
  end

  # User story (ADR-0056 E1, "a fetch storing items while a rating is
  # written"):
  # As the operator who rates a domain while the fetcher stores its items,
  # I want each item stored either before the rating, and re-rated by it,
  # or after it, reading the new tier,
  # so that no item is stored with the old tier once the rating committed.
  #
  # Acceptance criteria, for an item of the rated domain and of a subdomain:
  # - A rating holding its tier lock: the fetch waits for it, and stores
  #   the item with the new tier, or drops it as blocked.
  # - A fetch holding its tier lock: the rating waits for it, and re-rates
  #   or removes the item the fetch stored, counting it.
  describe "a fetch and a rating" do
    test "a rating holding its lock: the fetch waits, then reads the new tier", %{db: db} do
      for {row, prefix, tier, counted, stored} <- [
            {"an item of the domain", "", :awareness, %{stored: 1, dropped_blocked: 0},
             [:awareness]},
            {"an item of a subdomain, blocked", "www.markets.", :blocked,
             %{stored: 0, dropped_blocked: 1}, []}
          ] do
        rated = domain()
        rate!(rated, :secondary)
        feed = feed!(%{class: "aggregator"})

        {rating, fetched} =
          LockRace.race!(
            db,
            {fn -> Sources.put_source(agent(), rated, tier) end, &rating_lock?/1},
            fn -> fetch(feed, parsed(prefix <> rated)) end,
            row: row
          )

        assert {^row, {:ok, %Source{tier: ^tier}}} = {row, rating}
        assert {^row, {:ok, outcome}} = {row, fetched}
        assert {row, Map.take(outcome, [:stored, :dropped_blocked])} == {row, counted}
        assert {row, tiers(feed)} == {row, stored}
        assert {row, counts(rated)["items_rerated"]} == {row, 0}
      end
    end

    test "a fetch holding its lock: the rating waits, then re-rates or removes what it stored",
         %{db: db} do
      for {row, prefix, tier, counted, left} <- [
            {"an item of the domain", "", :awareness, "items_rerated", [:awareness]},
            {"an item of a subdomain, blocked", "markets.", :blocked, "items_removed", []}
          ] do
        rated = domain()
        rate!(rated, :secondary)
        feed = feed!(%{class: "aggregator"})

        {fetched, rating} =
          LockRace.race!(
            db,
            {fn -> fetch(feed, parsed(prefix <> rated)) end, ingest_lock_of?(rated)},
            fn -> Sources.put_source(agent(), rated, tier) end,
            row: row
          )

        assert {^row, {:ok, %{stored: 1}}} = {row, fetched}
        assert {^row, {:ok, %Source{tier: ^tier}}} = {row, rating}
        assert {row, tiers(feed)} == {row, left}
        assert {row, counts(rated)[counted]} == {row, 1}
      end
    end
  end

  # User story (ADR-0056 E1, "a promotion while a rating is written"):
  # As the operator whose agent keeps a story while I rate its source,
  # I want whichever write commits first to win,
  # so that a member promoted first keeps its tier and the entry's
  # source_quality, and a member re-rated first is promoted at its new tier.
  #
  # Acceptance criteria:
  # - A promotion holding the story's scope lock: the rating waits, leaves
  #   the promoted member's tier, and counts it as kept; the entry says
  #   unverified (one secondary domain).
  # - A rating holding the member's lock: the promotion waits, and the
  #   entry says awareness, the member's new tier.
  # - A block removing the story's one member: the promotion waits, is
  #   answered that there is no such story, and writes no entry.
  describe "a promotion and a rating" do
    test "a promotion first: the member keeps its tier", %{db: db} do
      security = security!("Promotion First Quay AG")
      rated = domain()
      rate!(rated, :secondary)
      {member, story} = story!(security, rated)

      {promoted, rating} =
        LockRace.race!(
          db,
          {fn -> promote(security, story) end, &any_scope_lock?/1},
          fn -> Sources.put_source(agent(), rated, :awareness) end
        )

      assert {:ok, %SecurityNote{source_quality: :unverified}} = promoted
      assert {:ok, %Source{tier: :awareness}} = rating
      assert %Item{tier: :secondary, status: :promoted} = Repo.get!(Item, member.id)

      assert counts(rated) == %{
               "items_rerated" => 0,
               "items_removed" => 0,
               "items_kept_promoted" => 1
             }
    end

    test "a rating first: the member is promoted at its new tier", %{db: db} do
      security = security!("Rating First Quay AG")
      rated = domain()
      rate!(rated, :secondary)
      {member, story} = story!(security, rated)

      {rating, promoted} =
        LockRace.race!(
          db,
          {fn -> Sources.put_source(agent(), rated, :awareness) end,
           LockRace.locks?("news_items")},
          fn -> promote(security, story) end
        )

      assert {:ok, %Source{tier: :awareness}} = rating
      assert {:ok, %SecurityNote{source_quality: :awareness}} = promoted
      assert %Item{tier: :awareness, status: :promoted} = Repo.get!(Item, member.id)
      assert counts(rated)["items_rerated"] == 1
      assert Repo.get!(Cluster, story.id).best_tier == :awareness
    end

    test "a block first: the story it empties is not promoted", %{db: db} do
      security = security!("Emptied Story Quay AG")
      rated = domain()
      rate!(rated, :secondary)
      {member, story} = story!(security, rated)

      {rating, promoted} =
        LockRace.race!(
          db,
          {fn -> Sources.put_source(agent(), rated, :blocked) end, LockRace.locks?("news_items")},
          fn -> promote(security, story) end
        )

      assert {:ok, %Source{tier: :blocked}} = rating
      assert promoted == {:error, %{"cluster_id" => ["names no story"]}}
      assert Repo.all(from(n in SecurityNote, where: n.security_id == ^security.id)) == []
      assert {Repo.get(Item, member.id), Repo.get(Cluster, story.id)} == {nil, nil}
    end
  end

  # User story (ADR-0056 E1 with D4's lock order; the order lens):
  # As the operator whose agent assigns an item by hand while I rate its
  # source,
  # I want the rating to wait for the assignment and re-rate the item in
  # the story it was assigned to,
  # so that neither write fails and the story reads the new tier.
  #
  # Acceptance criteria:
  # - An assignment holding the matcher's lock: the rating waits, finds the
  #   item moved into a scope it did not lock, starts again (its tier lock
  #   taken twice) and re-rates it there; the item's story carries the new
  #   tier.
  describe "an assignment and a rating" do
    test "an assignment first: the rating re-rates the item in its new story", %{db: db} do
      security = security!("Assigned Quay AG")
      rated = domain()
      rate!(rated, :secondary)
      item = fetch!(rated)
      assert item.assignment == :unassigned

      attempts = count_rating_locks()

      {assigned, rating} =
        LockRace.race!(
          db,
          {fn -> News.assign_item(agent(), item.id, security.id) end,
           LockRace.query?("/* news matcher */")},
          fn -> Sources.put_source(agent(), rated, :awareness) end
        )

      # The rating ran twice: the first attempt found the item moved.
      assert attempts.() == 2

      assert {:ok, %Item{assignment: :assigned}} = assigned
      assert {:ok, %Source{tier: :awareness}} = rating

      assert %Item{tier: :awareness, security_id: security_id, cluster_id: cluster_id} =
               Repo.get!(Item, item.id)

      assert security_id == security.id
      assert Repo.get!(Cluster, cluster_id).best_tier == :awareness
      assert counts(rated)["items_rerated"] == 1
    end
  end

  # User story (ADR-0056 E1, "two ratings of overlapping domains"):
  # As the operator who rates a domain and one of its subdomains at once,
  # I want each rating to re-rate only what its own row decides,
  # so that the result depends on the rows, not on which write came first.
  #
  # Acceptance criteria:
  # - A rating of the subdomain holding its locks: the parent's rating
  #   waits for it; the subdomain's items carry its tier, the parent's
  #   other items the parent's.
  # - The parent's first: the subdomain's rating waits and takes its own
  #   items back, but not what a block of the parent removed: the next
  #   fetch stores those at the subdomain's tier.
  # - Two domains whose lock keys collide wait for each other, and each
  #   write still reads and re-rates its own domain only.
  describe "two overlapping ratings" do
    test "the subdomain's rating first: each row keeps its own items", %{db: db} do
      parent = domain()
      child = "markets." <> parent
      [by_child, by_parent] = [fetch!(child), fetch!(parent)]

      {first, second} =
        LockRace.race!(
          db,
          {fn -> Sources.put_source(agent(), child, :secondary) end,
           LockRace.locks?("news_items")},
          fn -> Sources.put_source(agent(), parent, :blocked) end
        )

      assert {:ok, %Source{tier: :secondary}} = first
      assert {:ok, %Source{tier: :blocked}} = second
      assert %Item{tier: :secondary} = Repo.get!(Item, by_child.id)
      assert Repo.get(Item, by_parent.id) == nil
      assert counts(child)["items_rerated"] == 1
      assert counts(parent)["items_removed"] == 1
    end

    test "the parent's rating first: the subdomain's takes back what is still stored",
         %{db: db} do
      for {row, parent_tier, child_tier, left} <- [
            {"a rating", :secondary, :awareness, %{parent: :secondary, child: :awareness}},
            {"a block", :blocked, :secondary, %{parent: nil, child: nil}}
          ] do
        parent = domain()
        child = "markets." <> parent
        items = %{parent: fetch!(parent), child: fetch!(child)}

        {first, second} =
          LockRace.race!(
            db,
            {fn -> Sources.put_source(agent(), parent, parent_tier) end, &rating_lock?/1},
            fn -> Sources.put_source(agent(), child, child_tier) end,
            row: row
          )

        assert {^row, {:ok, %Source{tier: ^parent_tier}}} = {row, first}
        assert {^row, {:ok, %Source{tier: ^child_tier}}} = {row, second}

        stored =
          Map.new(items, fn {side, %{id: id}} ->
            item = Repo.get(Item, id)
            {side, item && item.tier}
          end)

        assert {row, stored} == {row, left}
        assert {row, fetch!(child).tier} == {row, child_tier}
      end
    end

    # The two names share :erlang.phash2/1, the tier key (`Sources`,
    # `tier_key/1`): found by a search, fixed here.
    test "two domains of one lock key: each write waits, and reads its own tier", %{db: db} do
      {a, b} = {"clash-3422.example", "clash-26552.example"}
      assert Sources.tier_keys(a) == Sources.tier_keys(b)
      rate!(a, :secondary)
      rate!(b, :awareness)
      feed = feed!(%{class: "aggregator"})

      {rating, fetched} =
        LockRace.race!(
          db,
          {fn -> Sources.put_source(agent(), a, :blocked) end, &rating_lock?/1},
          fn -> fetch(feed, parsed(b)) end,
          row: "a rating and a fetch"
        )

      assert {:ok, %Source{tier: :blocked}} = rating
      assert {:ok, %{stored: 1}} = fetched
      assert tiers(feed) == [:awareness]

      {first, second} =
        LockRace.race!(
          db,
          {fn -> Sources.put_source(agent(), b, :secondary) end, &rating_lock?/1},
          fn -> Sources.put_source(agent(), a, :awareness) end,
          row: "two ratings"
        )

      assert {:ok, %Source{tier: :secondary}} = first
      assert {:ok, %Source{tier: :awareness}} = second
      assert tiers(feed) == [:secondary]
      assert {counts(b)["items_rerated"], counts(a)["items_rerated"]} == {1, 0}
    end
  end

  # User story (ADR-0056 E1, "Order"; ADR-0050 §9):
  # As the operator merging a security whose news I rate at the same time,
  # I want the merge and the rating to take turns,
  # so that the item ends on the surviving security at its new tier,
  # whichever came first.
  #
  # Acceptance criteria:
  # - A rating holding the item: the merge waits, then moves the re-rated
  #   item.
  # - A merge holding the securities: the rating waits for it, finds the
  #   item moved, runs again and re-rates it, counted, on the survivor.
  describe "a security merge and a rating" do
    # Two securities of one name (the merge's resolvability guard), the
    # source with a story of the rated domain.
    defp merge_world(name) do
      rated = domain()
      rate!(rated, :secondary)
      [source, target] = for _ <- 1..2, do: security!(name)
      {item, _story} = story!(source, rated)
      %{rated: rated, source: source, target: target, item: item}
    end

    defp filed(item) do
      item = Repo.get!(Item, item.id)
      {item.security_id, item.tier}
    end

    test "a rating first: the merge waits, then moves the re-rated item", %{db: db} do
      w = merge_world("Retier First Harbour AG")

      {rating, merged} =
        LockRace.race!(
          db,
          {fn -> Sources.put_source(agent(), w.rated, :awareness) end,
           LockRace.locks?("news_items")},
          fn -> merge_securities(w.source, w.target) end
        )

      assert {:ok, %Source{tier: :awareness}} = rating
      assert {:ok, _record, :applied} = merged
      assert filed(w.item) == {w.target.id, :awareness}
    end

    test "a merge first: the rating waits, runs again and re-rates the item", %{db: db} do
      w = merge_world("Merge First Quay AG")

      {merged, rating} =
        LockRace.race!(
          db,
          {fn -> merge_securities(w.source, w.target) end, LockRace.locks?("securities")},
          fn -> Sources.put_source(agent(), w.rated, :awareness) end
        )

      assert {:ok, _record, :applied} = merged
      assert {:ok, %Source{tier: :awareness}} = rating
      assert filed(w.item) == {w.target.id, :awareness}
      assert counts(w.rated)["items_rerated"] == 1
    end
  end

  # User story (ADR-0056 E1, "Order"; §12):
  # As the operator whose daily retention runs while I rate a source,
  # I want the two to take turns,
  # so that the expired item goes either way, and the rating counts only
  # the items it found.
  #
  # Acceptance criteria:
  # - Retention holding the story's scope: the rating waits and counts none.
  # - A rating holding the item: retention waits, then removes the item the
  #   rating re-rated and counted, with its story.
  describe "retention and a rating" do
    # A story of one item that expired ten days ago.
    defp expired_world(name) do
      rated = domain()
      rate!(rated, :secondary)
      {item, story} = story!(security!(name), rated, 100)
      %{rated: rated, item: item, story: story}
    end

    defp gone?(w), do: {Repo.get(Item, w.item.id), Repo.get(Cluster, w.story.id)} == {nil, nil}

    # Retention holds the scope's advisory lock; since #1470 it takes the
    # scope's security `FOR KEY SHARE` first, which the rating's own
    # `FOR KEY SHARE` does not wait on (`Portfolixir.LockTable`, row 28).
    test "retention first: the rating waits and counts what is left", %{db: db} do
      w = expired_world("Retention First Quay AG")

      {retained, rating} =
        LockRace.race!(
          db,
          {fn -> Retention.run(DateTime.utc_now()) end, LockRace.query?("pg_advisory_xact_lock")},
          fn -> Sources.put_source(agent(), w.rated, :awareness) end
        )

      assert {:ok, %{items: 1}} = retained
      assert {:ok, %Source{tier: :awareness}} = rating
      assert gone?(w)
      assert counts(w.rated)["items_rerated"] == 0
    end

    test "a rating first: retention waits, then removes the re-rated item", %{db: db} do
      w = expired_world("Retained Later Quay AG")

      {rating, retained} =
        LockRace.race!(
          db,
          {fn -> Sources.put_source(agent(), w.rated, :awareness) end,
           LockRace.locks?("news_items")},
          fn -> Retention.run(DateTime.utc_now()) end
        )

      assert {:ok, %Source{tier: :awareness}} = rating
      assert {:ok, %{items: 1}} = retained
      assert gone?(w)
      assert counts(w.rated)["items_rerated"] == 1
    end
  end
end
