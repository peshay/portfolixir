defmodule Portfolixir.News.RetentionTest do
  # ADR-0056 §12, §14 item 9, B4, B7 (Sprint 27, N6): the retention run, at a
  # fixture clock. A run in which one scope's removal fails is
  # refused_write_test's, when it runs scheduler_process_test's. Synthetic
  # items and hosts only.
  use Portfolixir.DataCase, async: true

  import Ecto.Query

  import Portfolixir.NewsFixtures,
    only: [category!: 0, feed!: 1, label!: 1, security!: 0, security!: 1, stored_item!: 2]

  import Portfolixir.StoredRows, only: [overwrite!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.DigestConsumer
  alias Portfolixir.News.DigestCursor
  alias Portfolixir.News.FeedDay
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Label
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Retention
  alias Portfolixir.Repo

  @now ~U[2026-11-07 10:00:00.000000Z]
  @newsroom "https://newsroom.example.com/news/"

  # The instant `days` before the run's clock, `hours` later.
  defp days_ago(days, hours \\ 0),
    do: @now |> DateTime.add(-days, :day) |> DateTime.add(hours, :hour)

  # Items of `feed` stored through the ingest at `at`, `{n, title}` each, so
  # their stories are the clustering's own.
  defp ingest!(feed, titles, at) do
    items = for {n, title} <- titles, do: %Parsed{title: title, link: "#{@newsroom}#{n}"}
    {:ok, %{stored: stored}} = Ingest.ingest(feed, items, at)
    assert stored == length(items)
  end

  defp item(n), do: Repo.get_by(Item, canonical_url: "#{@newsroom}#{n}")

  defp stories(security_id) do
    Repo.all(
      from(c in Cluster,
        where: c.security_id == ^security_id,
        order_by: c.earliest_url,
        preload: [:items]
      )
    )
  end

  defp urls(story), do: story.items |> Enum.map(& &1.canonical_url) |> Enum.sort()

  # The days of `table` with a row of `feed`, the youngest first.
  defp days(table, feed),
    do:
      Repo.all(
        from(t in table, where: t.feed_id == ^feed.id, order_by: [desc: t.day], select: t.day)
      )

  setup do
    security = security!()
    %{security: security, feed: feed!(%{class: "issuer", security_id: security.id})}
  end

  # User story:
  # As the operator whose news layer must never become an archive,
  # I want items kept 90 days by the server's clock of their first sight,
  # unless I promoted them or a note links them,
  # so that what is stored stays a staging area and what became knowledge
  # keeps its source.
  #
  # Acceptance criteria (§12, §14 item 9, B4):
  # - An item first seen more than 90 days before the run goes, whoever
  #   claims it; one first seen 90 days before stays.
  # - A promoted item, and an item naming a note, stay whatever their age.
  # - The run reads `first_seen_at`, never the claim: an old claim first
  #   seen recently stays.
  # - The window is the ingest's: a claim older than it is never stored
  #   (`dropped_old`), so retention and ingest agree on 90 days.
  test "items go 90 days after their first sight, unless a note keeps them", %{feed: issuer} do
    assert {Retention.days(), Ingest.retention_days()} == {90, 90}

    theme = feed!(%{class: "thematic", category_id: category!().id})
    search = feed!(%{class: "aggregator"})
    several = [security!("Alder Creek AG").id, security!("Birchwood AG").id]
    past = DateTime.add(days_ago(90), -1, :microsecond)

    rows = [
      {"a security's, a microsecond past the window", issuer, %{first_seen_at: past}, :goes},
      {"a category's", theme, %{first_seen_at: past}, :goes},
      {"one no security claims", search, %{first_seen_at: past}, :goes},
      {"one several securities claim", search,
       %{first_seen_at: past, assignment: :ambiguous, candidates: several}, :goes},
      {"one at the window's end", issuer, %{first_seen_at: days_ago(90)}, :stays},
      {"one claimed 91 days ago, seen today", issuer,
       %{first_seen_at: @now, published_at_claimed: days_ago(91)}, :stays},
      {"a promoted one", issuer, %{first_seen_at: past, status: :promoted, note_ids: [7001]},
       :stays},
      {"one that names a note", issuer, %{first_seen_at: past, note_ids: [7002]}, :stays}
    ]

    for {name, feed, attrs, _fate} <- rows,
        do: stored_item!(feed, Map.merge(%{title: name, domain: "newsroom.example.com"}, attrs))

    assert {:ok, %{items: 4}} = Retention.run(@now)

    kept = Repo.all(from(i in Item, select: i.title))

    assert for({name, _, _, _} <- rows, do: {name, if(name in kept, do: :stays, else: :goes)}) ==
             for({name, _, _, fate} <- rows, do: {name, fate})
  end

  # User story:
  # As the operator's agent reading stories,
  # I want a story to follow its items: gone when its last item goes,
  # recounted when it loses some, split when the item that held it together
  # goes, and never pointing at a deleted representative,
  # so that a story never stands for an item that is no longer there.
  #
  # Acceptance criteria (§12, B3):
  # - A story whose every member expired is deleted.
  # - A story that lost its representative keeps its id, its count and its
  #   earliest fields recomputed, and the remaining member, kept for its age
  #   or its promotion, as representative.
  # - A story held together by an expired item splits into its components;
  #   the remaining member earliest by the survivor key keeps the id, and
  #   with it the story's label (D4). Each part is represented by its own
  #   member.
  describe "stories follow their items (§12, B3)" do
    test "an emptied story is deleted", ctx do
      titles = [{1, "Northwind ships a crane order"}, {2, "Northwind ships crane order"}]
      ingest!(ctx.feed, titles, days_ago(91))
      assert [%{member_count: 2}] = stories(ctx.security.id)

      assert {:ok, %{items: 2, stories_deleted: 1}} = Retention.run(@now)
      assert stories(ctx.security.id) == []
    end

    test "a story that lost its representative keeps its id and is recounted" do
      rows =
        for {{name, seen, kept_by}, n} <-
              Enum.with_index([
                {"kept for its age", days_ago(90, 1), %{}},
                {"kept for its note", days_ago(91, 1), %{status: :promoted, note_ids: [7003]}}
              ]) do
          security = security!("Synthetic Harbour #{n}")
          feed = feed!(%{class: "issuer", security_id: security.id})
          {lost, kept} = {"lost-#{n}", "kept-#{n}"}
          ingest!(feed, [{lost, "Northwind ships a crane order"}], days_ago(91))
          ingest!(feed, [{kept, "Northwind ships crane order"}], seen)
          kept |> item() |> Item.changeset(kept_by) |> Repo.update!()

          assert [%{member_count: 2} = story] = stories(security.id)
          assert story.representative_item_id == item(lost).id
          {name, security, story, item(kept)}
        end

      assert {:ok, %{items: 2, stories_deleted: 0}} = Retention.run(@now)

      for {name, security, story, kept} <- rows do
        assert [now] = stories(security.id), name

        assert {name, now.id, now.member_count, now.representative_item_id} ==
                 {name, story.id, 1, kept.id}

        assert {name, now.earliest_url, now.earliest_first_seen_at, now.earliest_published_at} ==
                 {name, kept.canonical_url, kept.first_seen_at, kept.first_seen_at}
      end
    end

    test "a story held together by an expired item splits", ctx do
      words = ~w(kilo alpha bravo charlie delta echo foxtrot golf hotel india lima mike)
      title = fn range -> Enum.map_join(range, " ", &Enum.at(words, &1 - 1)) end

      # B (1..11) links A (1..10) and C (2..12); A and C are not linked. What
      # tells the three apart sorts last, where the comparison's walk ends.
      ingest!(ctx.feed, [{2, title.(1..11)}], days_ago(90, -1))
      ingest!(ctx.feed, [{1, title.(1..10)}, {3, title.(2..12)}], days_ago(90, 1))
      assert [%{member_count: 3} = story] = stories(ctx.security.id)
      label = label!(story.id)

      assert {:ok, %{items: 1}} = Retention.run(@now)

      # The old story goes with its earliest remaining member (news/1, by
      # first sight and then URL); the other component is a new story.
      assert [first, second] = stories(ctx.security.id)
      assert {urls(first), urls(second)} == {["#{@newsroom}1"], ["#{@newsroom}3"]}
      assert {first.member_count, second.member_count} == {1, 1}
      assert first.id == story.id
      assert second.id != story.id

      assert {first.representative_item_id, second.representative_item_id} ==
               {item(1).id, item(3).id}

      assert Repo.get!(Label, label.id).cluster_id == story.id
    end
  end

  # User story (§6; closing act, COR4):
  # As the operator reading my feeds' health,
  # I want the day counters, and the record of which items each day dropped,
  # kept as long as the health read needs them and no longer,
  # so that neither table grows without bound, and the record never outlives
  # the figure it keeps honest.
  #
  # Acceptance criteria:
  # - Day rows and drop records older than 30 days before the run's server
  #   day are deleted; the ones 30 days back and younger stay.
  # - A feed's removal takes its drop records with it.
  test "a day's counters and drop records go after 30 days", %{feed: feed} do
    old = %Parsed{title: "Northwind lists an old release", link: "#{@newsroom}1"}
    old = %{old | published_at: days_ago(200)}

    for days <- [31, 30, 0],
        do: assert({:ok, %{dropped_old: 1}} = Ingest.ingest(feed, [old], days_ago(days)))

    assert length(days("news_feed_drops", feed)) == 3
    assert {:ok, %{feed_days: 1}} = Retention.run(@now)

    today = Clock.local_date(@now)
    assert days(FeedDay, feed) == [today, Date.add(today, -30)]
    assert days("news_feed_drops", feed) == [today, Date.add(today, -30)]

    assert {:ok, _removed} = News.delete_feed(Actor.owner_ui(), feed.id)
    assert days("news_feed_drops", feed) == []
  end

  # User story (ADR-0056 §9, §12; Sprint 28, N3's open question 2):
  # As the operator whose agents name digest consumers,
  # I want a consumer nobody confirmed for 90 days removed by the daily
  # retention, as the items are,
  # so that the 32-consumer cap frees itself and a run under a new name is
  # not refused forever.
  #
  # Acceptance criteria:
  # - A consumer whose last confirmation (or, never confirmed, creation)
  #   is more than 90 days before the run's clock is deleted and counted; one
  #   at 90 days stays, its position untouched.
  test "a digest consumer goes 90 days after its last confirmation" do
    [stale, fresh] =
      for {name, at} <- [
            {"stale-run", DateTime.add(days_ago(90), -1, :microsecond)},
            {"fresh-run", days_ago(90)}
          ] do
        {:ok, _} = DigestCursor.consumer(name, nil, @now, String.duplicate("k", 32))
        DigestConsumer |> Repo.get_by!(name: name) |> overwrite!(updated_at: at)
      end

    assert {:ok, %{consumers: 1}} = Retention.run(@now)
    assert Repo.reload(stale) == nil
    assert Repo.reload(fresh) == fresh
  end

  # User story (closing act, COR2):
  # As the agent that reads what is new,
  # I want a dateless item that retention removed to stay removed while its
  # feed keeps listing it,
  # so that an old item never comes back as new (B4: no refill).
  #
  # Acceptance criteria:
  # - Retention leaves a tombstone of each removed item that had a feed: the
  #   feed and a SHA-256 of its canonical URL, never the URL.
  # - The feed listing the same dateless item again after removal drops it
  #   as `dropped_old`; a dateless item never stored is stored.
  # - A tombstone is kept 90 days after its item's removal, then pruned; the
  #   feed's removal takes the ones left with it.
  test "a removed dateless item is not stored again while its tombstone lasts", %{feed: feed} do
    release = %Parsed{title: "Northwind lists an undated release", link: "#{@newsroom}1"}
    another = %Parsed{title: "Northwind lists another", link: "#{@newsroom}2"}

    tombstones = fn ->
      Repo.all(from(t in "news_item_tombstones", select: {t.feed_id, t.url_hash}))
    end

    tombstone = fn n ->
      {feed.id, Base.encode16(:crypto.hash(:sha256, "#{@newsroom}#{n}"), case: :lower)}
    end

    {:ok, %{stored: 1}} = Ingest.ingest(feed, [release], days_ago(91))
    assert {:ok, %{items: 1}} = Retention.run(@now)
    assert tombstones.() == [tombstone.(1)]

    assert {:ok, %{stored: 1, dropped_old: 1}} =
             Ingest.ingest(feed, [release, another], days_ago(0, 1))

    assert {item(1), item(2) != nil} == {nil, true}

    # The first item's tombstone goes; this run removes the second item and
    # leaves its own.
    Retention.run(days_ago(-90))
    assert tombstone.(1) in tombstones.()
    Retention.run(days_ago(-91))
    assert tombstones.() == [tombstone.(2)]

    assert {:ok, _removed} = News.delete_feed(Actor.owner_ui(), feed.id)
    assert tombstones.() == []
  end
end
