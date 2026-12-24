defmodule Portfolixir.News.StoriesTest do
  # ADR-0056 §4, B3, B4 and B5: stories as connected components, their
  # survivor and representative never by id or by order. What a recluster
  # may compare and read stands in `stories_bounds_test.exs`. Synthetic data
  # only; the rated domains are this module's own
  # (`*.stories-test.example.com`), so no other async module's uncommitted
  # rating blocks or is blocked by them (#1424).
  use Portfolixir.DataCase, async: true

  import Portfolixir.NewsFixtures,
    only: [category!: 0, feed!: 1, stored_item!: 2, watched!: 2]

  import Portfolixir.StoredRows, only: [under_actor!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Promotion
  alias Portfolixir.News.Reads
  alias Portfolixir.News.Sources
  alias Portfolixir.News.Stories
  alias Portfolixir.Repo
  alias Portfolixir.Settings
  alias Portfolixir.WorldFixtures

  @t ~U[2026-11-03 07:00:00.000000Z]
  # In hours, as the rows below count.
  @microsecond 1 / 3_600_000_000
  @agent Actor.api_token_rw("synthetic-agent")

  @q3 "Northwind Harbour Logistics reports third quarter 2026 results"
  @cfo "Northwind Harbour names new chief financial officer"
  @q3_de "Northwind Harbour Logistics meldet Ergebnisse für das dritte Quartal 2026"

  # The fixture: {key, feed, domain, title, claimed (hours after @t), seen
  # (hours after @t), language}.
  @fixture [
    # The same release from several domains, reworded (§14 item 3): one story.
    {:q3_issuer, :issuer, "newsroom.northwind.example", @q3, 0, 5 / 60, "en"},
    # A future claim, clamped to its first sight (B4).
    {:q3_reg, :regulatory, "filings.regulator.example",
     "Northwind Harbour Logistics: third quarter 2026 results", 24 * 28, 3, "en"},
    # An aggregator naming a primary domain, with the earliest claim of all:
    # secondary (B5), never the representative over a true primary.
    {:q3_wire, :aggregator, "wire.stories-test.example.com", @q3, -1, 40 / 60, "en"},
    {:q3_daily, :aggregator, "daily.stories-test.example.com",
     "NORTHWIND HARBOUR LOGISTICS REPORTS THIRD-QUARTER 2026 RESULTS!", 10 / 60, 50 / 60, "en"},
    # Eight shared words of ten: a Jaccard similarity of exactly 0.8.
    {:q3_chatter, :aggregator, "chatter.example.org",
     "Northwind Harbour Logistics reports third quarter 2026 results, beats estimates", 20 / 60,
     1, "en"},
    # A zero-width space inside a word does not dodge the dedupe.
    {:q3_zw, :aggregator, "gossip.example.org",
     "North\u200Bwind Harbour Logistics reports third quarter 2026 results", 15 / 60, 55 / 60,
     "en"},
    # A ~ B, B ~ C, A not ~ C: one story whatever the order.
    {:chain_a, :aggregator, "daily.stories-test.example.com",
     "Northwind Harbour opens new container terminal at Baltic deepwater port", 30, 30, "en"},
    {:chain_b, :aggregator, "chatter.example.org",
     "Northwind Harbour unveils new container terminal at Baltic deepwater port", 31, 31, "en"},
    {:chain_c, :aggregator, "wire.stories-test.example.com",
     "Northwind Harbour unveils second container terminal at Baltic deepwater port", 32, 32,
     "en"},
    # Linked through time: x ~ y and y ~ z are 60 hours apart, x and z 120.
    {:cfo_x, :issuer, "newsroom.northwind.example", @cfo, 1, 1, "en"},
    {:cfo_y, :aggregator, "daily.stories-test.example.com", @cfo, 61, 61, "en"},
    {:cfo_z, :aggregator, "chatter.example.org", @cfo, 121, 121, "en"},
    # The same title outside the 72 hours: a story of its own.
    {:q3_late, :aggregator, "daily.stories-test.example.com", @q3, 100, 100, "en"},
    {:strike, :aggregator, "chatter.example.org", "Harbour cranes idle during regional strike",
     50, 50, "en"},
    # Titles without a word match nothing, not even each other.
    {:stars_1, :aggregator, "daily.stories-test.example.com", "***", 70, 70, "en"},
    {:stars_2, :aggregator, "chatter.example.org", "***", 70, 70 + 5 / 60, "en"},
    # The same release in German: its own story, apart from the English one.
    {:q3_de_issuer, :issuer, "newsroom.northwind.example", @q3_de, 0, 5 / 60, "de"},
    {:q3_de_wire, :aggregator, "wire.stories-test.example.com", @q3_de, 0, 45 / 60, "de"}
  ]

  # The stories the fixture must give, each with its representative.
  @expected %{
    "en" => [
      {~w(q3_issuer q3_reg q3_wire q3_daily q3_chatter q3_zw)a, :q3_issuer},
      {~w(chain_a chain_b chain_c)a, :chain_a},
      {~w(cfo_x cfo_y cfo_z)a, :cfo_x},
      {~w(q3_late)a, :q3_late},
      {~w(strike)a, :strike},
      {~w(stars_1)a, :stars_1},
      {~w(stars_2)a, :stars_2}
    ],
    "de" => [{~w(q3_de_issuer q3_de_wire)a, :q3_de_issuer}]
  }

  defp at(hours), do: DateTime.add(@t, round(hours * 3_600_000_000), :microsecond)
  defp url({key, _feed, domain, _title, _claimed, _seen, _language}), do: url(key, domain)
  defp url(key, domain), do: "https://#{domain}/#{key}"

  defp expected(language) do
    links = Map.new(@fixture, &{elem(&1, 0), url(&1)})

    MapSet.new(@expected[language], fn {keys, representative} ->
      {MapSet.new(keys, &links[&1]), links[representative]}
    end)
  end

  describe "the title keys (§4)" do
    # User story (ADR-0056 §4):
    # As the operator who wants one story per event,
    # I want titles compared by their words, not their spelling,
    # so that case, punctuation and invisible characters do not split a
    # story, and nothing joins titles that share no word.
    #
    # Acceptance criteria:
    # - The normalized title is lower-cased (Unicode), format characters
    #   (zero-width, bidirectional) removed, every run of characters that
    #   are not letters, marks or digits one space, the ends trimmed.
    # - Its words are the distinct words, sorted; its hash the SHA-256 of
    #   the normalized title in lower-case hex.
    test "case, punctuation and invisible characters do not change the keys" do
      keys = Stories.title_keys(@q3)

      assert Stories.normalize_title(
               "NORTHWIND HARBOUR LOGISTICS REPORTS THIRD-QUARTER 2026 RESULTS!"
             ) ==
               "northwind harbour logistics reports third quarter 2026 results"

      assert Stories.title_keys(
               "  north\u200Bwind harbour  Logistics: reports third quarter 2026 results..."
             ) ==
               keys

      assert keys.title_words ==
               ~w(2026 harbour logistics northwind quarter reports results third)

      assert keys.title_norm_hash ==
               :sha256
               |> :crypto.hash("northwind harbour logistics reports third quarter 2026 results")
               |> Base.encode16(case: :lower)

      assert Stories.title_keys("Übernahme: Ölpreis steigt, Straße gesperrt").title_words ==
               ~w(gesperrt steigt straße ölpreis übernahme)

      assert Stories.title_keys("***").title_words == []
    end
  end

  describe "cluster/2, the pure rule (B3, B4, B5)" do
    # User story (ADR-0056 B3 to B5; §14 item 3):
    # As the operator and the agent who read stories,
    # I want the same items to give the same stories and representatives
    # in any order, a story to be a connected component of "within 72
    # hours and the same or a similar title", and the representative chosen
    # by tier, first sight, clamped time and URL,
    # so that no fetch order, no id and no claim inside an item decides
    # what a story is or which item stands for it.
    #
    # Acceptance criteria:
    # - The fixture gives exactly the expected stories per language, with
    #   the expected representatives, in 50 shuffled orders.
    # - A ~ B, B ~ C, A not ~ C is one story; a similarity of exactly 0.8
    #   links; 72 hours apart links, a microsecond more on either clock, the
    #   feed's claim or the server's first sight, does not.
    # - The representative is the member of the best tier, then the one seen
    #   first, then the one claimed earliest, then the smaller link (F9); an
    #   aggregator item naming a primary domain is secondary and loses to a
    #   true primary (B5).
    test "the fixture gives the expected stories in every order" do
      for language <- ["en", "de"] do
        items = for row <- @fixture, elem(row, 6) == language, do: pure_item(row)

        for _round <- 1..50 do
          assert items |> Enum.shuffle() |> Stories.cluster() |> as_sets() == expected(language)
        end
      end
    end

    test "two items of one title are one story up to 72 hours apart on both clocks" do
      # {row, the second item's claim, its first sight, stories}; the first
      # item was claimed and seen at 0.
      rows = [
        {"72 hours on both clocks", 72, 72, 1},
        {"a microsecond more on both", 72 + @microsecond, 72 + @microsecond, 2},
        {"one claim, seen 72 hours apart", 0, 72, 1},
        {"one claim, seen a microsecond more apart", 0, 72 + @microsecond, 2},
        {"seen at once, claimed 72 hours apart", -72, 0, 1},
        {"seen at once, claimed a microsecond more apart", -72 - @microsecond, 0, 2}
      ]

      found =
        for {row, claimed, seen, _stories} <- rows do
          stories =
            Stories.cluster([member(:a, :secondary, 0, 0), member(:b, :secondary, claimed, seen)])

          {row, length(stories)}
        end

      assert found == for({row, _claimed, _seen, stories} <- rows, do: {row, stories})
    end

    # Since F9 (ADR-0056, amendment of 2026-11-24) the first sight comes
    # before the claim, so a publication time a later item claims never
    # changes a story's title, link or date.
    test "the representative: tier, then first sight, then claim, then link" do
      aggregator_of_primary = Sources.tier(:aggregator, :primary)

      # {row, members as key: {tier, claimed, seen}, representative}; the key
      # ends the link, so `a` has the smaller one.
      rows = [
        {"the best tier, though seen last", [a: {:secondary, 0, 1}, b: {:primary, 3, 3}], :b},
        {"secondary before awareness", [a: {:awareness, 0, 0}, b: {:secondary, 1, 1}], :b},
        {"a primary source before an aggregator's item of one (B5)",
         [a: {aggregator_of_primary, 0, 0}, b: {:primary, 1, 1}], :b},
        {"the first sight, though a later one claims to be older",
         [a: {:secondary, -50, 11}, b: {:secondary, 10, 10}], :b},
        {"of one first sight the earliest claim", [a: {:secondary, 5, 6}, b: {:secondary, 4, 6}],
         :b},
        {"of one first sight and claim the smaller link",
         [a: {:secondary, 4, 6}, b: {:secondary, 4, 6}], :a}
      ]

      found =
        for {row, members, _representative} <- rows do
          members =
            for {key, {tier, claimed, seen}} <- members, do: member(key, tier, claimed, seen)

          [story] = members |> Enum.shuffle() |> Stories.cluster()
          {row, story.representative.key}
        end

      assert found == for({row, _members, representative} <- rows, do: {row, representative})
    end

    test "the similarity and the window are settings" do
      items = for row <- @fixture, elem(row, 6) == "en", do: pure_item(row)

      stories = Stories.cluster(items, similarity: Decimal.new("0.81"))

      assert Enum.any?(
               stories,
               &(urls(&1) == MapSet.new(["https://chatter.example.org/q3_chatter"]))
             )

      stories = Stories.cluster(items, window_hours: 48)

      refute Enum.any?(
               stories,
               &(MapSet.size(urls(&1)) == 3 and &1.representative.canonical_url =~ "cfo_x")
             )

      assert Settings.news_cluster_window_hours() == 72
      assert Settings.news_cluster_similarity() == Decimal.new("0.8")

      assert :ok = Settings.set_news_cluster_window_hours(@agent, 48)
      assert :ok = Settings.set_news_cluster_similarity(@agent, Decimal.new("0.85"))
      assert Settings.news_cluster_window_hours() == 48
      assert Settings.news_cluster_similarity() == Decimal.new("0.85")
      assert Settings.get("news_cluster_similarity") == "0.85"

      assert {:error, :invalid} = Settings.set_news_cluster_window_hours(@agent, 0)
      assert {:error, :invalid} = Settings.set_news_cluster_similarity(@agent, Decimal.new("1.1"))
      assert {:error, :invalid} = Settings.set_news_cluster_similarity(@agent, Decimal.new("0"))

      assert [_, _] =
               Portfolixir.Journal.list_entries(resource_type: "setting")
               |> Enum.filter(&(&1.actor_label == "synthetic-agent"))
    end
  end

  # A security and its feeds by class and language, two of its aggregators'
  # sources rated.
  defp stored_world(_context) do
    {:ok, _} = Sources.put_source(@agent, "wire.stories-test.example.com", :primary)
    {:ok, _} = Sources.put_source(@agent, "daily.stories-test.example.com", :secondary)
    security = WorldFixtures.create_security!(name: "Northwind Harbour", ticker: nil)

    feeds =
      for {class, binding, languages} <- [
            {:issuer, %{security_id: security.id}, ["en", "de"]},
            {:regulatory, %{security_id: security.id}, ["en"]},
            {:aggregator, %{}, ["en", "de"]}
          ],
          language <- languages,
          into: %{},
          do: {{class, language}, feed!(Map.merge(binding, %{class: class, language: language}))}

    %{security: security, feeds: feeds}
  end

  describe "recluster/4 (B3)" do
    setup :stored_world

    # User story (ADR-0056 B3, B7):
    # As the agent that is handed a story's id,
    # I want the stored stories to be the components of the stored items,
    # whatever order the items were fetched in and the reclusters ran in,
    # and a story's id to keep pointing at the same story across reclusters,
    # so that no order decides a story, and an id I hold stays good.
    #
    # Acceptance criteria:
    # - The fixture inserted in ten random orders, with reclusters at random
    #   points and random clocks, stores exactly the expected stories and
    #   representatives per language. Every run of the suite draws other
    #   orders; a failure names its order and the run's seed.
    # - Every stored story counts its members, names a member as its
    #   representative, and carries their best tier and earliest times.
    # - A recluster with nothing new changes no story; a joining item keeps
    #   the story's id; a merge keeps the story whose earliest member is
    #   earliest by (first seen, URL), whichever id is smaller.
    test "the fixture stores the same stories in every order", %{security: security} = world do
      for _round <- 1..10 do
        order = drawn_order(@fixture, ["en", "de"])

        Repo.transaction(fn ->
          store!(order, world)

          for language <- ["en", "de"],
              do: assert_stories(security, language, expected(language), order)

          Repo.rollback(:round_done)
        end)
      end
    end

    test "an id stays with its story; a merge keeps the earliest story", world do
      now = at(200)
      [daily, issuer] = ["daily.stories-test.example.com", "newsroom.northwind.example"]

      # The later story is stored first, so its id is the smaller one.
      late = insert!({:late, :aggregator, daily, @cfo, 100, 100, "en"}, world)
      recluster!(world, now)
      early = insert!({:early, :issuer, issuer, @cfo, 0, 0, "en"}, world)
      recluster!(world, now)

      late_story = Repo.reload!(late).cluster_id
      early_story = Repo.reload!(early).cluster_id
      assert late_story < early_story

      # Nothing new: no story changes.
      before = Repo.all(from(c in Cluster, order_by: c.id))
      recluster!(world, now)
      assert Repo.all(from(c in Cluster, order_by: c.id)) == before

      # An item 50 hours from each links them: the earliest story survives.
      bridge = insert!({:bridge, :aggregator, "chatter.example.org", @cfo, 50, 50, "en"}, world)
      assert recluster!(world, now).merged == 1

      assert [%Cluster{id: ^early_story} = story] = Repo.all(Cluster)
      assert story.member_count == 3
      assert story.representative_item_id == early.id

      assert Enum.map([late, early, bridge], &Repo.reload!(&1).cluster_id) ==
               List.duplicate(early_story, 3)

      # A joining item keeps the id.
      insert!({:joiner, :aggregator, daily, @cfo, 51, 51, "en"}, world)
      recluster!(world, now)
      assert [%Cluster{id: ^early_story, member_count: 4}] = Repo.all(Cluster)
    end

    test "a category's thematic items cluster the same way" do
      category = category!()
      feed = feed!(%{class: "thematic", category_id: category.id})

      for domain <- ["daily.stories-test.example.com", "wire.stories-test.example.com"],
          do: stored_item!(feed, %{title: @q3, domain: domain, first_seen_at: @t})

      assert {:ok, %{created: 1}} = Stories.recluster({:category, category.id}, "en", @t)

      assert [%Cluster{category_id: id, member_count: 2, best_tier: :secondary}] =
               Repo.all(Cluster)

      assert id == category.id
    end

    # User story (ADR-0056 §4: the 72 hours and the 0.8 are "starting
    # values, set by a setting and reviewed against a sample"):
    # As the operator who reviews the two values after some weeks of use,
    # I want the stored stories to follow the values I set,
    # so that what I change is what I and my agent then read.
    #
    # Acceptance criteria:
    # - Two items of one title 60 hours apart are two stories with a window
    #   of 48 hours and one with 72.
    # - Two titles that share nine of eleven words are two stories with a
    #   similarity of 0.95 and one with 0.8.
    test "the stored stories follow the window and the similarity that are set", world do
      rows = for row <- @fixture, elem(row, 0) in ~w(cfo_x cfo_y chain_a chain_b)a, do: row
      keys = Map.new(rows, &{url(&1), elem(&1, 0)})
      Enum.each(rows, &insert!(&1, world))

      # {row, hours, similarity, the stories}, set one after the other.
      settings = [
        {"48 hours", 48, "0.8", [~w(cfo_x)a, ~w(cfo_y)a, ~w(chain_a chain_b)a]},
        {"back to 72 hours", 72, "0.8", [~w(cfo_x cfo_y)a, ~w(chain_a chain_b)a]},
        {"a similarity of 0.95", 72, "0.95", [~w(cfo_x cfo_y)a, ~w(chain_a)a, ~w(chain_b)a]},
        {"back to 0.8", 72, "0.8", [~w(cfo_x cfo_y)a, ~w(chain_a chain_b)a]}
      ]

      stored =
        for {row, hours, similarity, _stories} <- settings do
          :ok = Settings.set_news_cluster_window_hours(@agent, hours)
          :ok = Settings.set_news_cluster_similarity(@agent, Decimal.new(similarity))

          assert {:ok, _summary} =
                   Stories.recluster({:security, world.security.id}, "en", at(200), full: true)

          stories =
            Item
            |> Repo.all()
            |> Enum.group_by(& &1.cluster_id, &keys[&1.canonical_url])
            |> Map.values()

          {row, stories |> Enum.map(&Enum.sort/1) |> Enum.sort()}
        end

      assert stored == for({row, _hours, _similarity, stories} <- settings, do: {row, stories})
    end
  end

  # --- primary stories (ADR-0056 amendment of 2026-11-08, C1 and C2) ----------

  @results "Northwind Harbour reports third quarter 2026 results"
  @resigns "Northwind Harbour chief executive resigns with immediate effect"

  # Titles stepping from `a` to `b` one word at a time, each with a Jaccard
  # similarity of at least 0.8 to the one before: true items an aggregator
  # can publish, which B3 as written lets link any two headlines.
  defp chain(a, b) do
    wa = Stories.title_keys(a).title_words
    wb = Stories.title_keys(b).title_words
    grown = Enum.scan(wb -- wa, wa, fn word, acc -> acc ++ [word] end)
    shrunk = (wa -- wb) |> Enum.scan(List.last(grown), fn word, acc -> acc -- [word] end)
    Enum.map(grown ++ Enum.drop(shrunk, -1), &Enum.join(&1, " "))
  end

  describe "primary stories (C1, C2)" do
    setup :stored_world

    # User story (ADR-0056 amendment of 2026-11-08, C1):
    # As the operator and the agent reading an issuer's headlines,
    # I want a chain of lower-tier items never to join two primary stories,
    # so that ten true aggregator items, each a word away from the last,
    # cannot fold a chief executive's resignation into last quarter's
    # results and hide it from the digest and the list.
    #
    # Acceptance criteria:
    # - The pure rule, in 50 shuffled orders, keeps the two issuer items in
    #   two stories; the chain joins the one whose survivor key is smaller
    #   (the earlier results), and the resignation stands alone.
    # - Stored in six random orders with reclusters at random points, the
    #   stored stories are those of the pure rule; the resignation's story
    #   keeps its id once the chain arrives, and the digest and the list
    #   show its headline.
    # - A lower-tier item linked only through other lower-tier items to a
    #   primary story joins it with them (the fixture's cfo story).
    test "C1: a lower-tier chain cannot join two primary stories",
         %{security: security} = world do
      results = {:results, :issuer, "newsroom.northwind.example", @results, 0, 0, "en"}
      resigns = {:resigns, :issuer, "newsroom.northwind.example", @resigns, 24, 24, "en"}

      links =
        for {title, i} <- Enum.with_index(chain(@results, @resigns)),
            do: {:"chain_#{i}", :aggregator, "attacker.example", title, 1 + i, 25, "en"}

      rows = [results, resigns | links]
      pure = Enum.map(rows, &pure_item/1)

      for _round <- 1..50 do
        stories = pure |> Enum.shuffle() |> Stories.cluster()
        assert length(stories) == 2
        [first, second] = stories
        assert first.representative.key == :results
        assert length(first.members) == length(rows) - 1
        assert [%{key: :resigns}] = second.members
      end

      expected = as_sets(Stories.cluster(pure))

      for _round <- 1..6 do
        order = drawn_order(rows, ["en"])

        Repo.transaction(fn ->
          store!(order, world)
          assert_stories(security, "en", expected, order)
          Repo.rollback(:round_done)
        end)
      end

      # The chain stored last: the resignation's id survives it.
      Repo.transaction(fn ->
        insert!(results, world)
        recluster!(world, at(0))
        resignation = insert!(resigns, world)
        recluster!(world, at(24))
        held = Repo.reload!(resignation).cluster_id
        Enum.each(links, &insert!(&1, world))
        recluster!(world, at(25))

        assert Repo.reload!(resignation).cluster_id == held
        assert {:ok, %{title: @resigns}} = Reads.story(held)

        digest = Reads.digest([security.id], at(23), false, 10)
        # The digest cuts a title at 45: the resignation's is the top.
        assert [%{top: %{title: top}, count: 2}] = digest.rows
        assert top == Reads.clip_spelled(@resigns, 45)

        {:ok, page} = Reads.list({:security, security.id}, limit: 20)
        assert Enum.any?(page.rows, &(&1.title == @resigns))
        Repo.rollback(:done)
      end)
    end

    # The incremental recluster reads every story the relation links to
    # the stories it rewrites, so C1's choice of a primary story is made
    # with all of them: a lower-tier item whose nearest primary stories
    # merge moves to the merged one even when it lies more than a window
    # from the new item.
    test "C1: a recluster after a merge of primary stories equals the full one", world do
      base = "Northwind Harbour board approves new container terminal at Baltic port"

      rows = [
        {:q2, :issuer, "newsroom.northwind.example", base <> " alpha", -50, 300, "en"},
        {:t, :issuer, "newsroom.northwind.example", base <> " beta gamma", 200, 301, "en"},
        {:q1, :issuer, "newsroom.northwind.example", base <> " beta", 70, 302, "en"},
        {:l, :aggregator, "attacker.example", base <> " beta", 140, 303, "en"}
      ]

      Enum.each(rows, &insert!(&1, world))
      recluster!(world, at(303))
      seed = {:seed, :issuer, "newsroom.northwind.example", base, 0, 500, "en"}
      insert!(seed, world)
      recluster!(world, at(500))

      full = [seed | rows] |> Enum.map(&pure_item/1) |> Stories.cluster() |> as_sets()
      assert_stories(world.security, "en", full)
    end

    # User story (ADR-0056 amendment of 2026-11-08, C2):
    # As the agent that holds a primary story's id,
    # I want a merge to keep the id of the story with the best tier, then
    # the earliest first sight, then the smallest link,
    # so that an attacker's link at "https://a.example" cannot make its own
    # story survive a merge with an issuer's and delete the id I hold.
    #
    # Acceptance criteria:
    # - An issuer's story and an aggregator's story first seen in the same
    #   tick, merged by bridging items inserted in any order, keep the
    #   issuer story's id, whether the aggregator's link sorts before or
    #   after the issuer's.
    test "C2: a merge keeps the primary story's id, whatever link the other has", world do
      issuer = "newsroom.northwind.example"

      for attacker <- ["a.example", "zz.example"], _round <- 1..5 do
        Repo.transaction(fn ->
          primary = insert!({:q3, :issuer, issuer, @results, 0, 0, "en"}, world)
          attack = insert!({:x, :aggregator, attacker, @resigns, 0, 0, "en"}, world)
          recluster!(world, at(0))
          held = Repo.reload!(primary).cluster_id
          assert held != Repo.reload!(attack).cluster_id

          for {title, i} <- chain(@results, @resigns) |> Enum.with_index() |> Enum.shuffle(),
              do:
                insert!({:"bridge_#{i}", :aggregator, "bridge.example", title, 1, 2, "en"}, world)

          recluster!(world, at(2))
          assert Repo.reload!(primary).cluster_id == held, attacker
          assert %Cluster{representative_item_id: rep} = Repo.get(Cluster, held)
          assert rep == primary.id
          Repo.rollback(:round_done)
        end)
      end
    end
  end

  # User story (ADR-0056 §4, B3; the amendment of 2026-11-08, C3):
  # As the agent reading a merged security's news,
  # I want the merge to leave the target's stories the components of its
  # items, in every language the source had,
  # so that one event reported for both securities is one story at once,
  # not two for good.
  #
  # Acceptance criteria:
  # - Right after `reassign_security/3`, the target's stored stories equal
  #   the pure rule's components of its items, per language; an item the
  #   source and the target shared as candidates is in a story too.
  # - A later incremental recluster keeps them so.
  # - The moved items enter the target's scope at the merge (`scope_at`),
  #   their first sight unchanged.
  describe "a merged security" do
    setup :stored_world

    test "leaves the target reclustered in full, per language", %{security: target} = world do
      source = WorldFixtures.create_security!(name: "Northwind Harbour dup", ticker: nil)

      [moved | _] =
        for {security, domain, hours} <- [
              {source, "daily.example.com", 0},
              {target, "wire.example.com", 1}
            ],
            language <- ["en", "de"] do
          world = %{world | security: security}
          row = {:"#{language}_#{hours}", :aggregator, domain, @results, hours, hours, language}
          item = insert!(row, world)
          recluster!(world, language, at(hours))
          item
        end

      shared =
        stored_item!(world.feeds[{:aggregator, "en"}], %{
          title: @results,
          domain: "chatter.example.org",
          assignment: :ambiguous,
          candidates: [source.id, target.id],
          first_seen_at: at(2)
        })

      Repo.transaction(fn ->
        {:ok, _} = News.reassign_security(@agent, source.id, target.id)
        under_actor!(fn -> Repo.delete!(Repo.reload!(source)) end)
      end)

      for language <- ["en", "de"] do
        components = components(target, language)
        assert MapSet.size(components) == 1, language
        assert_stories(target, language, components)
      end

      assert Repo.reload!(shared).cluster_id

      moved = Repo.reload!(moved)
      assert moved.first_seen_at == at(0)
      assert DateTime.compare(moved.scope_at, at(2)) == :gt

      # Days later, new news of the target: an incremental recluster.
      insert!({:later, :aggregator, "wire.example.com", @resigns, 100, 100, "en"}, world)
      recluster!(world, at(100))
      assert_stories(target, "en", components(target, "en"))
    end
  end

  # User story:
  # As the operator who keeps a story in the research log,
  # I want a story other sources reported to keep its title, its link and
  # its date when one more feed's item joins it with an earlier claimed
  # date,
  # so that the entry written from the story names the source the server
  # saw first and the day that source stated (N-19).
  #
  # Acceptance criteria:
  # - A story of two items of one feed, joined by an item of another feed
  #   that is first seen later and claims a publication 71 hours earlier,
  #   keeps its representative: the list answers the same title and link,
  #   and the entry's proposal the same `source_url` and `as_of`.
  test "a stored story keeps its representative when a later item claims an earlier date" do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    hours_ago = fn hours -> DateTime.add(now, -hours, :hour) end
    [north, south] = ["north.stories-test.example.com", "south.stories-test.example.com"]
    for domain <- [north, south], do: {:ok, _} = Sources.put_source(@agent, domain, :secondary)

    security = watched!("Reprowind Harbour Logistics AG", "Reprowind Harbour")
    first_title = "Reprowind Harbour raises its guidance for the fiscal year"
    later_title = "Reprowind Harbour cuts its guidance for the fiscal year"

    ingest! = fn items, at ->
      items =
        for {title, link, published, domain} <- items,
            do: %Parsed{title: title, link: link, published_at: published, source_domain: domain}

      {:ok, summary} = Ingest.ingest(feed!(%{class: "aggregator"}), items, at)
      assert summary.stored == length(items)
    end

    ingest!.(
      [
        {first_title, "https://search.example.com/r?u=1", hours_ago.(1), north},
        {first_title, "https://search.example.com/r?u=2", hours_ago.(1), south}
      ],
      DateTime.add(now, -30, :minute)
    )

    [before] = Repo.all(from(c in Cluster, where: c.security_id == ^security.id))
    kept = Repo.get!(Item, before.representative_item_id)
    assert kept.title == first_title

    ingest!.([{later_title, "https://feeds.example.net/1", hours_ago.(72), north}], now)

    [story] = Repo.all(from(c in Cluster, where: c.security_id == ^security.id))
    assert {story.id, story.member_count} == {before.id, 3}
    assert story.representative_item_id == kept.id

    assert {:ok, %{rows: [row]}} = Reads.list({:security, security.id}, limit: 20, title_max: 160)
    assert row.title == first_title

    assert {:ok, proposal} = Promotion.proposal(story.id, security.id)
    assert proposal["headline"] == first_title
    assert proposal["source_url"] == kept.canonical_url
    assert proposal["as_of"] == Clock.local_date(hours_ago.(1))
  end

  # --- helpers ---------------------------------------------------------------

  defp pure_item({key, feed, domain, title, claimed, seen, _language}),
    do: pure_item(key, url(key, domain), title, Sources.tier(feed, rated(domain)), claimed, seen)

  defp member(key, tier, claimed, seen),
    do: pure_item(key, "https://source.example/#{key}", @cfo, tier, claimed, seen)

  # An item as the pure rule reads it, its claim clamped to its first sight (B4).
  defp pure_item(key, url, title, tier, claimed, seen) do
    Map.merge(Stories.title_keys(title), %{
      key: key,
      canonical_url: url,
      tier: tier,
      published_at: at(min(claimed, seen)),
      first_seen_at: at(seen)
    })
  end

  defp rated("wire.stories-test.example.com"), do: :primary
  defp rated("daily.stories-test.example.com"), do: :secondary
  defp rated(_domain), do: nil

  defp urls(story), do: MapSet.new(story.members, & &1.canonical_url)

  defp as_sets(stories),
    do: MapSet.new(stories, &{urls(&1), &1.representative.canonical_url})

  # The rule's stories of the items a security holds.
  defp components(security, language) do
    from(i in Item, where: i.security_id == ^security.id and i.language == ^language)
    |> Repo.all()
    |> Stories.cluster()
    |> as_sets()
  end

  # A row of the fixture's shape, stored as an item of the world's security.
  defp insert!({_key, class, domain, title, claimed, seen, language} = row, world) do
    stored_item!(Map.fetch!(world.feeds, {class, language}), %{
      title: title,
      domain: domain,
      canonical_url: url(row),
      security_id: world.security.id,
      assignment: :assigned,
      first_seen_at: at(seen),
      published_at_claimed: at(claimed)
    })
  end

  defp recluster!(world, language \\ "en", now) do
    {:ok, summary} = Stories.recluster({:security, world.security.id}, language, now)
    summary
  end

  # `rows` in a random order cut into random batches, each followed by a
  # recluster per language. Its clock is one at which every item is recent
  # and read again, or one weeks later, when it reads the new items and what
  # it finds from them. ExUnit seeds the test's process from the run's seed,
  # so `mix test --seed` draws the order again.
  defp drawn_order(rows, languages) do
    clocks = [at(1), at(500)]

    rows
    |> Enum.shuffle()
    |> Enum.chunk_by(fn _row -> :rand.uniform(3) == 1 end)
    |> Enum.map(fn batch ->
      {batch, for(language <- Enum.shuffle(languages), do: {language, Enum.random(clocks)})}
    end)
  end

  defp store!(order, world) do
    for {batch, reclusters} <- order do
      Enum.each(batch, &insert!(&1, world))
      for {language, now} <- reclusters, do: recluster!(world, language, now)
    end
  end

  # The stored stories of one security and language are `expected`, sets of
  # links with their representative's; each story's own fields are those of
  # its members, and no item is left in no story. A failure shows the drawn
  # `order` of the items' keys and the run's seed.
  defp assert_stories(security, language, expected, order \\ []) do
    drawn = %{
      seed: ExUnit.configuration()[:seed],
      order: for({batch, reclusters} <- order, do: {Enum.map(batch, &elem(&1, 0)), reclusters})
    }

    items =
      Repo.all(from(i in Item, where: i.security_id == ^security.id and i.language == ^language))

    stories =
      Repo.all(
        from(c in Cluster, where: c.security_id == ^security.id and c.language == ^language)
      )

    links = Map.new(items, &{&1.id, &1.canonical_url})
    members = Enum.group_by(items, & &1.cluster_id)

    stored =
      MapSet.new(stories, fn story ->
        {MapSet.new(Map.get(members, story.id, []), & &1.canonical_url),
         links[story.representative_item_id]}
      end)

    assert {drawn, stored} == {drawn, expected}
    assert {drawn, members[nil]} == {drawn, nil}

    for story <- stories do
      fields = fields_of(members[story.id])
      assert {drawn, Map.take(story, Map.keys(fields))} == {drawn, fields}
    end
  end

  defp fields_of(members) do
    earliest =
      Enum.min_by(members, &{DateTime.to_unix(&1.first_seen_at, :microsecond), &1.canonical_url})

    %{
      member_count: length(members),
      earliest_first_seen_at: earliest.first_seen_at,
      earliest_url: earliest.canonical_url,
      earliest_published_at: members |> Enum.map(& &1.published_at) |> Enum.min(DateTime),
      best_tier:
        Enum.find([:primary, :secondary, :awareness], fn tier ->
          Enum.any?(members, &(&1.tier == tier))
        end)
    }
  end
end
