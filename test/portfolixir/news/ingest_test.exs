defmodule Portfolixir.News.IngestTest do
  # ADR-0056 §2, §3, §4, A3, B3, B4, B7: what `Ingest.ingest/3` stores,
  # drops, counts and files of a parsed answer. What one hostile answer may
  # cost is ingest_bounds_test's, an item only the database refuses
  # refused_write_test's. Synthetic items and hosts only.
  #
  # The domains rated here are this module's own (#1424). A rating holds its
  # domain's tier lock until the test's sandbox rolls back, and an ingest of
  # an item of that domain waits for it, so a domain another file's items or
  # ratings name would block or fail both under load; `newsroom.example.com`
  # is the fixtures' host and never rated.
  use Portfolixir.DataCase, async: true

  import Ecto.Query

  import Portfolixir.NewsFixtures,
    only: [
      aggregator_item!: 1,
      category!: 0,
      feed!: 1,
      issuer_feed!: 0,
      security!: 0,
      security!: 1,
      watched!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.FeedDay
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Reads
  alias Portfolixir.News.Sources
  alias Portfolixir.News.Stories
  alias Portfolixir.Repo

  @now ~U[2026-11-07 10:00:00.000000Z]
  @newsroom "https://newsroom.example.com/news/"

  defp parsed(n, attrs \\ %{}) do
    struct!(
      Parsed,
      Map.merge(
        %{
          title: "Northwind reports item #{n}",
          link: "#{@newsroom}#{n}",
          guid: "g-#{n}",
          published_at: ~U[2026-11-07 09:00:00Z],
          excerpt: "Revenue rose.",
          source_domain: nil
        },
        attrs
      )
    )
  end

  # An item as a search answers it: the search's link, the publisher named.
  defp found(n, title, domain),
    do: parsed(n, %{title: title, link: search(n), source_domain: domain})

  defp search(n), do: "https://search.example.com/r?u=#{n}"

  defp later(amount, unit), do: DateTime.add(@now, amount, unit)
  defp old(n, attrs \\ %{}), do: parsed(n, Map.put(attrs, :published_at, later(-91, :day)))

  defp items(feed), do: Repo.all(from(i in Item, where: i.feed_id == ^feed.id, order_by: i.id))
  defp links(feed), do: feed |> items() |> Enum.map(& &1.canonical_url)

  defp total(feed, counter),
    do:
      Repo.one(from(d in FeedDay, where: d.feed_id == ^feed.id, select: sum(field(d, ^counter))))

  defp day(feed), do: Repo.get_by!(FeedDay, feed_id: feed.id, day: Clock.local_date(@now))

  # User story:
  # As the operator whose agent reads what my registered feeds say,
  # I want each item stored once, on the security or category its feed is
  # bound to, with the server's clock deciding what is new and a claimed date
  # that cannot run ahead of it,
  # so that a feed's own claims never reorder or refill what I read.
  #
  # Acceptance criteria:
  # - `first_seen_at` is the fetch's clock; a future claim is clamped to it.
  # - The title's normalized words and hashes are stored.
  # - An issuer's or a regulator's item is `assigned` to its feed's security
  #   and `primary`, a thematic one `assigned` to its category, whatever
  #   security of the universe its title names.
  # - The link is stored in its canonical form, one form per document.
  # - An item without a title or without a link is not stored; neither is one
  #   whose title is only format characters (`\p{Cf}`) and whitespace. A
  #   visible title keeps its invisible character as received (plan D-6).
  describe "what an item becomes" do
    test "an issuer item lands on its security, primary, with the server's clock" do
      feed = issuer_feed!()
      title = "Record Q3 for Northwind: record!"
      future = parsed(2, %{published_at: ~U[2026-11-09 00:00:00Z]})

      assert {:ok, %{stored: 2}} = Ingest.ingest(feed, [parsed(1, %{title: title}), future], @now)
      assert [first, second] = items(feed)

      assert %{
               assignment: :assigned,
               tier: :primary,
               class: :issuer,
               domain: "newsroom.example.com",
               language: "en",
               first_seen_at: @now,
               published_at: ~U[2026-11-07 09:00:00.000000Z],
               title: ^title,
               excerpt: "Revenue rose.",
               # The clustering's keys: the distinct words sorted, and the
               # hash over the whole normalized title.
               title_words: ~w(for northwind q3 record)
             } = first

      assert first.security_id == feed.security_id

      assert first.title_norm_hash ==
               :sha256
               |> :crypto.hash("record q3 for northwind record")
               |> Base.encode16(case: :lower)

      assert Map.take(first, [:title_words, :title_norm_hash]) == Stories.title_keys(title)
      assert first.content_hash =~ ~r/\A[0-9a-f]{64}\z/

      # B4: a claim later than the first sight is clamped to it.
      assert second.published_at_claimed == ~U[2026-11-09 00:00:00.000000Z]
      assert second.published_at == @now
    end

    test "the feed's class decides where an item lands, not the title" do
      northwind = watched!("Northwind Harbour Logistics AG", "Northwind Harbour")
      watched!("Larkspur Robotics Inc", "Larkspur")
      category = category!()
      title = "Northwind Harbour comments on Larkspur's offer"

      for {class, binding, tier} <- [
            {"issuer", %{security_id: northwind.id, category_id: nil}, :primary},
            {"regulatory", %{security_id: northwind.id, category_id: nil}, :primary},
            {"thematic", %{security_id: nil, category_id: category.id}, :awareness}
          ] do
        feed = binding |> Map.put(:class, class) |> feed!()
        {:ok, %{stored: 1}} = Ingest.ingest(feed, [parsed(1, %{title: title})], @now)

        assert [item] = items(feed)
        assert {class, Map.take(item, [:security_id, :category_id])} == {class, binding}

        assert {class, item.assignment, item.candidates, item.tier} ==
                 {class, :assigned, [], tier}
      end
    end

    test "the canonical URL drops the fragment, default port, tracking parameters and case" do
      feed = issuer_feed!()
      link = "HTTPS://NewsRoom.Example.com:443/News/1?utm_source=x&id=7&fbclid=y#top"

      {:ok, _} = Ingest.ingest(feed, [parsed(1, %{link: link})], @now)
      assert links(feed) == ["https://newsroom.example.com/News/1?id=7"]
    end

    test "an item without a title one can see, or without a link, is not stored" do
      feed = issuer_feed!()

      for {name, attrs} <- [
            {"no title", %{title: nil}},
            {"no link", %{link: nil}},
            {"zero-width spaces", %{title: "\u200B\u200B"}},
            {"a soft hyphen", %{title: "\u00AD"}},
            {"a direction override", %{title: "\u202E"}},
            {"invisible characters and a space", %{title: "\u200B \uFEFF"}}
          ] do
        {:ok, summary} = Ingest.ingest(feed, [parsed(1, attrs)], @now)
        assert {name, summary.stored, summary.incomplete} == {name, 0, 1}
      end

      shown = parsed(2, %{title: "Northwind\u200B ships"})

      assert {:ok, %{stored: 1, incomplete: 1}} =
               Ingest.ingest(feed, [parsed(1, %{title: nil}), shown], @now)

      assert [%{title: "Northwind\u200B ships"}] = items(feed)
    end
  end

  # User story (N-74; ADR-0056 A1, amendment of 2026-11-24, F6):
  # As the operator who reads an item's domain beside its link,
  # I want an item whose link is not one a browser and the application read
  # alike refused, alone, even when it did not come from the parser,
  # so that no item is stored under a host that is not the one its link
  # opens, and one hostile link cannot stop a feed from storing the rest.
  #
  # Acceptance criteria:
  # - A link with a Unicode space or a backslash is refused by the item's own
  #   check and counted `invalid`; the item beside it is stored. What the
  #   parser hands over is parser_test's.
  # - A link an item already has is not checked again: a row stored before
  #   the rule can still be updated, and its story can still be written.
  describe "a link the item's own check refuses" do
    @differing "https://first.example.org\\@second.example.org/x"

    test "is counted invalid, and the item beside it is stored" do
      feed = issuer_feed!()

      for {link, n} <-
            Enum.with_index([
              "#{@newsroom}a\u3000b",
              "#{@newsroom}a\u2028b",
              "#{@newsroom}a\u2000b",
              "#{@newsroom}a\u200Ab",
              "#{@newsroom}a\u1680b",
              "#{@newsroom}a\\b",
              @differing
            ]) do
        good = parsed(n)
        {:ok, summary} = Ingest.ingest(feed, [parsed(100, %{link: link}), good], @now)
        assert {link, summary.invalid, summary.stored} == {link, 1, 1}
        assert {link, List.last(links(feed))} == {link, good.link}
      end

      changeset = Item.changeset(%Item{}, %{canonical_url: @differing})
      assert "must not contain a backslash" in errors_on(changeset).canonical_url
    end

    test "is left as it is on an item that has it" do
      feed = issuer_feed!()
      {:ok, %{stored: 1}} = Ingest.ingest(feed, [parsed(1)], @now)

      # A row as one stored before the rule: the table's check allows it.
      Repo.update_all(from(i in Item, where: i.feed_id == ^feed.id),
        set: [canonical_url: @differing]
      )

      [stored] = items(feed)

      assert {:ok, %{status: :muted}} =
               stored |> Item.changeset(%{status: :muted}) |> Repo.update()

      # Its story is written again with the link it has.
      scope = {:security, feed.security_id}
      assert {:ok, _summary} = Stories.recluster(scope, "en", @now, full: true)
      story = Repo.get!(Cluster, Repo.get!(Item, stored.id).cluster_id)
      assert story.earliest_url == @differing
    end
  end

  # User story:
  # As the operator whose agent weighs a story by where it came from,
  # I want an aggregator's item to name the publisher it came from, or not
  # to be stored, each stored item rated by the tier table, a blocked
  # domain's items never stored but counted, and an aggregator never able to
  # claim a primary source,
  # so that dedupe and tiers are never blind, no redirect is followed, and a
  # block is visible in the feed's health.
  #
  # Acceptance criteria (§2, §3, B5):
  # - An aggregator item's domain is its `<source>`'s; without one the item
  #   is dropped and counted `dropped_no_source`. It is stored `unassigned`,
  #   with no candidates, for the matcher.
  # - A domain rated `blocked`, or a subdomain of one, is dropped at ingest
  #   and counted `dropped_blocked` in the summary and the day row.
  # - An aggregator item naming a domain rated `primary` is `secondary`; a
  #   `secondary` domain gives `secondary`; an unrated one `awareness`.
  # - An issuer item is `primary` whatever its domain's row says, unless
  #   the domain is blocked.
  describe "sources and tiers" do
    test "an aggregator item takes its source's domain, or is dropped and counted" do
      feed = feed!(%{class: "aggregator"})
      batch = [found(1, "An item", "wire.example.com"), found(2, "No source", nil)]

      assert {:ok, %{stored: 1, dropped_no_source: 1}} = Ingest.ingest(feed, batch, @now)

      assert [
               %{
                 domain: "wire.example.com",
                 assignment: :unassigned,
                 candidates: [],
                 security_id: nil,
                 tier: :awareness
               }
             ] = items(feed)

      assert %{dropped_no_source: 1, items_stored: 1} = day(feed)
    end

    test "an item is stored at the tier its class and its domain give, or dropped" do
      for {domain, tier} <- [
            {"spam.ingest.example.net", :blocked},
            {"newsroom.ingest.example.com", :primary},
            {"wire.ingest.example.com", :secondary},
            {"blog.ingest.example.com", :awareness}
          ],
          do: {:ok, _} = Sources.put_source(Actor.owner_ui(), domain, tier)

      security = security!()

      for {class, domain, tier} <- [
            {"aggregator", "spam.ingest.example.net", :blocked},
            {"aggregator", "eu.spam.ingest.example.net", :blocked},
            {"aggregator", "newsroom.ingest.example.com", :secondary},
            {"aggregator", "wire.ingest.example.com", :secondary},
            {"aggregator", "unrated.example.org", :awareness},
            {"issuer", "blog.ingest.example.com", :primary},
            {"issuer", "spam.ingest.example.net", :blocked}
          ] do
        feed =
          case class do
            "issuer" -> feed!(%{class: class, security_id: security.id})
            "aggregator" -> feed!(%{class: class})
          end

        item = parsed(1, %{link: "https://#{domain}/news", source_domain: domain})
        {:ok, summary} = Ingest.ingest(feed, [item], @now)

        {stored, dropped} = if tier == :blocked, do: {[], 1}, else: {[{domain, tier}], 0}
        row = {class, domain}
        assert {row, Enum.map(items(feed), &{&1.domain, &1.tier})} == {row, stored}

        for counted <- [summary, day(feed)],
            do: assert({row, counted.dropped_blocked} == {row, dropped})
      end
    end
  end

  # User story:
  # As the operator,
  # I want a feed that keeps listing old items not to refill what retention
  # removed, a re-fetch to store nothing twice, a flooding feed capped, and
  # an item the ingest keeps dropping counted once a day, not once a fetch,
  # so that the staging area stays bounded whatever a feed sends, and one old
  # filing reads as one drop, not 144.
  #
  # Acceptance criteria:
  # - A claim older than 90 days is not stored and counts `dropped_old` (B4).
  # - A re-fetch of the same items stores nothing and counts nothing again.
  # - At most 200 items in 24 hours per feed: the first 200 in the feed's
  #   own order; the rest count `dropped_cap` (A3).
  # - A dropped item counts in the day's row once per feed, canonical URL,
  #   reason and server day, however often it is fetched (COR4); the next
  #   server day counts it once again. A fetch's own summary still reports
  #   what it dropped.
  describe "what is dropped, and how it counts" do
    test "a claim older than the retention window is dropped and counted" do
      feed = issuer_feed!()
      edge = parsed(2, %{published_at: later(-89, :day)})

      assert {:ok, %{stored: 1, dropped_old: 1}} = Ingest.ingest(feed, [old(1), edge], @now)
      assert links(feed) == [edge.link]
      assert %{dropped_old: 1, items_stored: 1} = day(feed)
    end

    test "a re-fetch stores nothing again and counts nothing again" do
      feed = issuer_feed!()
      batch = [parsed(1), parsed(2), parsed(1)]

      assert {:ok, %{stored: 2, known: 0}} = Ingest.ingest(feed, batch, @now)
      assert {:ok, %{stored: 0, known: 2}} = Ingest.ingest(feed, batch, later(10, :minute))

      assert length(items(feed)) == 2
      assert %{items_stored: 2, dropped_cap: 0} = day(feed)
    end

    test "a feed past 200 items in 24 hours keeps its first 200 in its own order" do
      feed = issuer_feed!()
      flood = Enum.map(1..205, &parsed/1)

      assert {:ok, %{stored: 200, dropped_cap: 5}} = Ingest.ingest(feed, flood, @now)
      assert links(feed) == for(n <- 1..200, do: "#{@newsroom}#{n}")

      # The same five at the day's next fetch count once.
      assert {:ok, %{stored: 0, known: 200, dropped_cap: 5}} =
               Ingest.ingest(feed, flood, later(5, :minute))

      assert %{dropped_cap: 5, items_stored: 200} = day(feed)

      # The next server day, still inside the 24 hours: the five and one more.
      more = flood ++ [parsed(206)]
      assert {:ok, %{stored: 0, dropped_cap: 6}} = Ingest.ingest(feed, more, later(23, :hour))
      assert total(feed, :dropped_cap) == 11

      # Past them the window has room again.
      assert {:ok, %{stored: 6, dropped_cap: 0}} = Ingest.ingest(feed, more, later(25, :hour))
    end

    test "a dropped item counts once per server day" do
      for {counter, feed, item} <- [
            {:dropped_old, issuer_feed!(), old(1)},
            {:dropped_no_source, feed!(%{class: "aggregator"}), parsed(9)}
          ] do
        for {at, counted} <- [
              {@now, 1},
              {later(10, :minute), 1},
              {later(20, :minute), 1},
              {later(1, :day), 2},
              {later(1, :day), 2}
            ] do
          {:ok, summary} = Ingest.ingest(feed, [item], at)
          assert {counter, at, summary[counter]} == {counter, at, 1}
          assert {counter, at, total(feed, counter)} == {counter, at, counted}
        end

        assert {counter, Map.fetch!(day(feed), counter)} == {counter, 1}
      end
    end
  end

  # User story:
  # As the operator's agent reading one row per event,
  # I want the same release, fetched from the issuer and from several
  # publishers with reworded titles, folded into one story per language as
  # it is stored, and an item the matcher files later folded in as well,
  # so that eleven items about one event read as one story.
  #
  # Acceptance criteria (§4, B3, §14 items 1 and 3, through
  # `Ingest.ingest/3`):
  # - Constructed duplicates (the issuer's release and the same release
  #   from two domains, reworded) are one story in English, represented by
  #   the issuer's primary item; the German release is a story of its own;
  #   an unrelated item is its own story. No item is left without a story.
  # - An item the re-match of an identity change assigns is folded into the
  #   security's stories at once.
  # - An item left without a story (its story could not be written, F5) joins
  #   one at the feed's next fetch and enters its scope then: a list since a
  #   moment between the two fetches holds it beside the new one.
  describe "stories at ingest" do
    test "the same release from several domains is one story per language" do
      northwind = watched!("Northwind Harbour Logistics AG", "Northwind Harbour")
      search = feed!(%{class: "aggregator"})
      issuer = feed!(%{class: "issuer", security_id: northwind.id})
      german = feed!(%{class: "issuer", security_id: northwind.id, language: "de"})

      release = "Northwind Harbour Logistics reports record third quarter revenue"
      reworded = "Northwind Harbour Logistics reports record third-quarter revenue"
      translated = "Northwind Harbour Logistics meldet Rekordumsatz im dritten Quartal"
      unrelated = "Northwind Harbour opens a terminal in the north"

      {:ok, %{stored: 3}} =
        Ingest.ingest(
          search,
          [
            found(1, reworded, "wire.example.com"),
            found(2, release <> " growth", "markets.example.org"),
            found(3, unrelated, "wire.example.com")
          ],
          @now
        )

      half_past = later(30, :minute)
      {:ok, _} = Ingest.ingest(issuer, [parsed(10, %{title: release})], half_past)
      {:ok, _} = Ingest.ingest(german, [parsed(11, %{title: translated})], half_past)

      assert [release_story, terminal] = stories(northwind.id, "en")

      assert release_story.member_count == 3
      assert release_story.best_tier == :primary
      assert Repo.get!(Item, release_story.representative_item_id).feed_id == issuer.id

      assert release_story.items |> Enum.map(& &1.domain) |> Enum.sort() ==
               ~w(markets.example.org newsroom.example.com wire.example.com)

      assert terminal.member_count == 1

      assert [%{member_count: 1, best_tier: :primary}] = stories(northwind.id, "de")

      assert Repo.aggregate(from(i in Item, where: is_nil(i.cluster_id)), :count) == 0
    end

    test "an item an identity change files later joins a story at once" do
      item = aggregator_item!("Larkspur opens a paper mill")
      assert {item.assignment, item.cluster_id} == {:unassigned, nil}

      larkspur = watched!("Larkspur Robotics Inc", "Larkspur")

      assert [%{member_count: 1, items: [filed]}] = stories(larkspur.id, "en")
      assert filed.id == item.id
    end

    test "an item left without a story joins one at the next fetch, new since then" do
      feed = issuer_feed!()
      warning = parsed(1, %{title: "Northwind Harbour issues a warning"})
      {:ok, %{stored: 1}} = Ingest.ingest(feed, [warning], @now)
      :ok = feed |> items() |> hd() |> Stories.detach()

      next = later(10, :minute)
      release = parsed(2, %{title: "A new harbour master is named"})
      assert {:ok, %{stored: 1, known: 1}} = Ingest.ingest(feed, [warning, release], next)

      assert [filed, stored] = items(feed)
      assert {filed.first_seen_at, filed.scope_at} == {@now, next}

      {:ok, page} =
        Reads.list({:security, feed.security_id}, since: later(5, :minute), limit: 20)

      assert Enum.sort(Enum.map(page.rows, & &1.id)) ==
               Enum.sort([filed.cluster_id, stored.cluster_id])
    end

    defp stories(security_id, language) do
      Repo.all(
        from(c in Cluster,
          where: c.security_id == ^security_id and c.language == ^language,
          order_by: [desc: c.member_count, asc: c.earliest_url],
          preload: [:items]
        )
      )
    end
  end

  # User story (#1356; ADR-0056 §4):
  # As the operator who removes a feed and registers it again,
  # I want the items it stored before to count as known,
  # so that a story's count does not double until retention.
  #
  # Acceptance criteria:
  # - A feed deleted and registered again under the same URL, class and
  #   binding stores none of the items its earlier registration left
  #   detached: they are `known`, and only a new item is stored. The same
  #   holds for an aggregator feed, whose items have no binding of their own
  #   at ingest.
  # - A feed of another class, or bound to another security, stores them for
  #   itself: the identity is the class, the binding and the link, never the
  #   feed's row.
  test "a feed registered again knows its earlier items by class, binding and link" do
    northwind = %{security_id: security!().id}
    southwind = %{security_id: security!("Southwind Ferries AG").id}
    water = %{category_id: category!().id}

    # The first registration, the second, and how many of its two earlier
    # items the second one knows.
    for {{name, before, again, known}, n} <-
          Enum.with_index([
            {"an issuer", {"issuer", northwind}, {"issuer", northwind}, 2},
            {"a theme", {"thematic", water}, {"thematic", water}, 2},
            {"an aggregator", {"aggregator", %{}}, {"aggregator", %{}}, 2},
            {"another security", {"issuer", northwind}, {"issuer", southwind}, 0},
            {"another class", {"issuer", northwind}, {"regulatory", northwind}, 0}
          ]) do
      url = "https://newsroom.example.com/again-#{n}.xml"

      [one, two, three] =
        for i <- 1..3,
            do: parsed("#{n}-#{i}", %{title: "Item #{n} #{i}", source_domain: "wire.example.com"})

      first = registered!(before, url)
      {:ok, %{stored: 2}} = Ingest.ingest(first, [one, two], @now)
      {:ok, %{items_detached: 2}} = News.delete_feed(Actor.owner_ui(), first.id)

      second = registered!(again, url)
      {:ok, summary} = Ingest.ingest(second, [one, two, three], later(1, :hour))
      assert {name, summary.known, summary.stored} == {name, known, 3 - known}

      copies = Repo.aggregate(from(i in Item, where: i.canonical_url == ^one.link), :count)
      assert {name, copies} == {name, if(known == 0, do: 2, else: 1)}
    end
  end

  defp registered!({class, binding}, url),
    do: binding |> Map.merge(%{class: class, url: url}) |> feed!()
end
