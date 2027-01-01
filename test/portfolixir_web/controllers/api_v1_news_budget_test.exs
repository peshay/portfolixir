defmodule PortfolixirWeb.ApiV1NewsBudgetTest do
  # ADR-0056 §9, §14 item 2 and the amendment of 2026-11-08, C5 (Sprint 27
  # closing act, AG1): the agent's news reads hold their budgets on the text
  # the companion returns, on hostile text and at the widest ids
  # (`PortfolixirWeb.CompanionBudget`). Items are stored through the ingest at
  # times relative to now; synthetic names and hosts only, no socket.
  use PortfolixirWeb.ConnCase, async: true

  import Ecto.Query, only: [from: 2]
  import Portfolixir.NewsFixtures, only: [hours_ago: 2, label!: 2, story!: 2, thesis!: 2]
  import Portfolixir.PPExport, only: [isin: 2]
  import Portfolixir.StoredRows, only: [under_actor!: 1]

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, buy!: 3, create_security!: 1, view_over!: 2]

  import PortfolixirWeb.CompanionBudget,
    only: [fixture!: 2, fixture!: 3, long_host: 2, tokens: 1, tokens: 2]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1]

  alias Portfolixir.News.Cluster
  alias Portfolixir.News.DigestConsumer
  alias Portfolixir.News.Item
  alias Portfolixir.News.Label
  alias Portfolixir.Repo

  setup do
    %{now: DateTime.utc_now() |> DateTime.truncate(:second)}
  end

  # -- the hostile text --------------------------------------------------------

  @shy "\u00AD"
  @tag_a <<0xE0041::utf8>>

  # 160 code points: a soft hyphen after every letter, each spelled
  # [U+00AD], eight characters, where the operator sees nothing.
  defp shy_title(n) do
    "Holding #{n} quarterly release and outlook raised"
    |> String.graphemes()
    |> Enum.map_join(&(&1 <> @shy))
    |> String.slice(0, 160)
  end

  # 160 code points: a few words, then tag characters, which a grapheme
  # count reads as one character.
  defp tag_title(n), do: String.pad_trailing("Profit warning #{n} ", 160, @tag_a)
  defp tag_excerpt, do: String.pad_trailing("Excerpt ", 600, @tag_a)

  # A name of one letter and 254 combining marks, one grapheme and 255
  # characters on the wire (Sprint 28, N1 attack AT1), is cut like any other.
  @hostile_name "H" <> String.duplicate("\u0301", 254)

  # #1356 (Sprint 30, A2): a cut name carries the security's ticker, cut at
  # 10 characters, so every holding has one longer than that and each name is
  # answered at its widest.
  @wide_ticker String.duplicate("W", 64)

  # The longest prompt version a label takes (§7).
  @wide_version String.duplicate("p", 64)

  # A link of 2,048 characters, the most the ingest stores.
  defp long_link(host), do: String.pad_trailing("https://#{host}/", 2_048, "a")

  # A consumer standing where its first read starts, a day back. Stored as a
  # row: that read takes the one lock of the consumers' count until the test
  # ends.
  defp consumer!(name, now) do
    position = DateTime.add(now, -86_400_000_000, :microsecond)
    Repo.insert!(%DigestConsumer{name: name, position: position}).name
  end

  # -- the world ----------------------------------------------------------------

  defp held!(world, n, opts \\ []) do
    security =
      [name: "Holding #{n} Synthetic Group AG", ticker: @wide_ticker, asset_class: "equity"]
      |> Keyword.merge(opts)
      |> create_security!()

    buy!(world, security, quantity: "1", price: "10")
    security
  end

  # The widest label a read answers (§7): the longest prompt version and event
  # type, the most material, a four-place confidence and a negative tone.
  defp wide_label!(cluster_id, attrs \\ []) do
    label!(
      cluster_id,
      Keyword.merge(
        [
          prompt_version: @wide_version,
          materiality: 3,
          event_type: "capital_measure",
          tone: -1,
          confidence: "0.8125"
        ],
        attrs
      )
    )
  end

  # A story of `title` and one half an hour older, each with the widest label:
  # a digest's row names both event types.
  defp two_stories!(security, n, title, at) do
    hostile = story!(security, title: title, link: "https://ir#{n}.example.com/r/#{n}", at: at)
    wide_label!(hostile.id, event_type: "regulatory")

    capital = [title: "Capital measure #{n} filed", at: DateTime.add(at, -1800, :second)]
    filed = story!(security, [link: "https://ir#{n}.example.com/c/#{n}"] ++ capital)
    wide_label!(filed.id)
    # The same story from another host.
    story!(security, [link: "https://wire#{n}.example.com/c/#{n}"] ++ capital)
  end

  # The story of `title`: at `link`, and five members more at `links`, each
  # with an excerpt of tag characters; its label names the sixth clause of the
  # security's thesis. Answers the item stored at `link`.
  defp six_members!(security, title, link, links, at) do
    for {link, n} <- Enum.with_index([link | links]),
        do:
          story!(security,
            title: title,
            link: link,
            excerpt: tag_excerpt(),
            at: DateTime.add(at, n, :second)
          )

    item = Repo.get_by!(Item, canonical_url: link)
    thesis = thesis!(security, "a; b; c; d; e; f")
    wide_label!(item.cluster_id, thesis_note_id: thesis.id, clause_idx: 6)
    item
  end

  # The 40 securities of §14 item 2, their stories in three times:
  # - 14 with two stories of the last day, titles of soft hyphens;
  # - 20 in a depot of their own with two stories of the day before, titles of
  #   tag characters;
  # - six with stories older than both, one for each worst case of a list and
  #   of a story.
  defp hostile_world!(now) do
    world = base_world(name: "Budget")
    accounts = add_depot(world.portfolio, cash_name: "Tagged cash", depot_name: "Tagged")
    tagged = Map.merge(world, accounts)
    older = hours_ago(now, 60)

    for n <- 1..14 do
      security = held!(world, n, if(n == 1, do: [name: @hostile_name], else: []))
      two_stories!(security, n, shy_title(n), hours_ago(now, 2 + n * 0.1))
    end

    for n <- 15..34 do
      security = held!(tagged, n, if(n == 15, do: [name: @hostile_name], else: []))
      two_stories!(security, n, tag_title(n), hours_ago(now, 26 + n * 0.1))
    end

    # 21 stories, one more than a page holds, and an older one whose link is
    # as long as a link may be.
    busy = held!(world, 35, name: @hostile_name)

    for n <- 1..21 do
      story =
        story!(busy,
          title: tag_title(100 + n),
          link: "https://ir.example.com/t/#{n}",
          at: DateTime.add(older, -n, :second)
        )

      wide_label!(story.id)
    end

    long =
      six_members!(
        busy,
        tag_title(999),
        long_link("ir.example.com"),
        for(n <- 1..5, do: "https://newsroom-#{n}.example.com/x"),
        hours_ago(now, 62)
      )

    # The same with every domain of 253 characters, promoted to more notes
    # than news.get names (#1356).
    [worst_link | links] = for n <- 1..6, do: long_link(long_host("n", n))
    worst = six_members!(held!(world, 36), tag_title(777), worst_link, links, older)

    Repo.update_all(from(i in Item, where: i.cluster_id == ^worst.cluster_id),
      set: [status: :promoted, note_ids: Enum.to_list(1..8)]
    )

    linked = held!(world, 37)

    for n <- 1..20 do
      story =
        story!(linked,
          title: tag_title(200 + n),
          link: long_link(long_host("n", 100 + n)),
          at: DateTime.add(older, -n, :second)
        )

      wide_label!(story.id)
    end

    one! = fn n, link, attrs ->
      story!(held!(world, n), [link: link, at: older] ++ attrs)
      Repo.get_by!(Item, canonical_url: link)
    end

    %{
      tagged: view_over!([accounts.depot], [accounts.cash]),
      busy: busy,
      linked: linked,
      long: long,
      worst: worst,
      # Characters JSON quotes, each two on the wire.
      quoted:
        one!.(38, "https://ir.example.com/q",
          title: "Quote " <> String.duplicate(~s("), 154),
          excerpt: String.duplicate("\\", 600)
        ),
      # A link of one letter and 2,000 combining marks: one grapheme and 2,001
      # code points on the wire.
      marked:
        one!.(39, "https://ir.example.com/H" <> String.duplicate("\u0301", 2_000),
          title: "Marked link"
        ),
      plain:
        one!.(40, "https://ir.example.com/p",
          title: String.pad_trailing("A plain title", 160, " and more words"),
          excerpt: String.pad_trailing("A plain excerpt", 600, " and more words")
        )
    }
  end

  # -- the reads ----------------------------------------------------------------

  # The data of GET /api/v1/news/`path`, whose answer costs at most `budget`
  # tokens; `fixture` names the file the companion's test measures it by.
  defp within!(path, budget, fixture \\ nil) do
    answer = get(api_conn(), "/api/v1/news/" <> path)
    data = json_response(answer, 200)["data"]
    cost = tokens(answer.resp_body)
    assert cost <= budget, "#{path}: #{cost} tokens"
    if fixture, do: fixture!(fixture, answer.resp_body)
    data
  end

  defp digest(query), do: "digest?" <> URI.encode_query(query)
  defp iso(at), do: DateTime.to_iso8601(at)

  defp dearest_row(%{"rows" => rows}),
    do: rows |> Enum.map(&(&1 |> Jason.encode!() |> tokens())) |> Enum.max()

  # Every name a digest row carries is cut at 20 code points, the hostile one
  # among them, and carries its ticker cut at 10 after a middle dot (#1356):
  # at most 33 code points.
  defp assert_short_names(%{"rows" => rows}) do
    names = Enum.map(rows, & &1["name"])
    assert Enum.any?(names, &String.starts_with?(&1, "H\u0301"))
    assert Enum.reject(names, &String.ends_with?(&1, "… · WWWWWWWWW…")) == []
    assert Enum.reject(names, &(length(String.codepoints(&1)) <= 33)) == []
  end

  defp cut?(text, width),
    do: String.ends_with?(text, "…") and length(String.codepoints(text)) == width

  # User story (ADR-0056 §9, §14 item 2; the amendment of 2026-11-08, C5):
  # As the operator whose agent pays for every token it reads,
  # I want the digest, a list page and one story to hold their budgets on
  # a portfolio of 40 securities, on the text the companion hands the agent,
  # whatever invisible characters a feed put in its titles and excerpts and
  # however long its links,
  # so that reading the news costs a known, small context, and a hostile feed
  # cannot make a read cost ten times its budget.
  #
  # Acceptance criteria (tokens as `PortfolixirWeb.CompanionBudget` counts
  # them, every story with the widest label):
  # - the digest at its default max_rows of 10, 14 securities active, titles
  #   of 160 code points with a soft hyphen after every letter: at most 800,
  #   and so each page of a consumer's; a view's with tag-character titles:
  #   at most 800; one security named by one letter and 254 combining marks;
  # - 20 list rows with tag-character titles: at most 1,500, and each row at
  #   most 60 (§9; closing act of Sprint 28, AG1);
  # - 20 rows with fields=std, each a link of 2,048 characters on a domain of
  #   253: each link cut to 300 as news.get cuts it, each domain to 40, at
  #   most 155 a row and 3,200 the page (closing act of Sprint 28, AG2);
  # - news.get of a story, and of one item, at most 400: with a tag-character
  #   title and excerpt, a link of 2,048 characters, which is cut to 300 (the
  #   whole link stays stored), and five members; the same with every domain
  #   of 253 characters, the story's cut to 40 and its members' to 28, with
  #   three note ids and `note_ids_truncated` (#1356); with a title and
  #   excerpt of JSON-quoted characters; with a link of combining marks. A
  #   plain title of 160 characters and excerpt of 600 are answered whole;
  # - the answers the companion's test measures are its fixtures.
  test "digest, list and get hold their budgets on hostile text at the widest ids", %{now: now} do
    world = hostile_world!(now)

    day = within!("digest", 800, "digest-soft-hyphens")
    assert %{"truncated" => true, "more" => 4, "quiet" => 26} = day
    assert length(day["rows"]) == 10
    assert_short_names(day)

    for row <- day["rows"] do
      # A story of two links counts once.
      assert %{"count" => 2, "event_types" => ["capital_measure", "regulatory"]} = row
      assert row["materiality"] == 3 and row["top"]["title"] =~ @shy
    end

    two_days = iso(hours_ago(now, 48))
    tagged = within!(digest(view_id: world.tagged.id, since: two_days), 800)
    assert length(tagged["rows"]) == 10
    assert Enum.all?(tagged["rows"], &(&1["top"]["title"] =~ @tag_a))
    assert_short_names(tagged)

    # A caller may ask for up to 40 rows: every security active is shown, a
    # plain title cut at 45.
    all = api_data("/api/v1/news/" <> digest(since: iso(hours_ago(now, 72)), max_rows: 40))
    assert %{"truncated" => false, "quiet" => 0, "rows" => rows} = all
    assert length(rows) == 40
    assert Enum.any?(rows, &(&1["top"]["title"] =~ ~r/^A plain/ and cut?(&1["top"]["title"], 45)))

    list = within!("stories?security_id=#{world.busy.id}", 1_500, "list-tag-characters")
    assert length(list["rows"]) == 20 and list["truncated"]
    assert Enum.all?(list["rows"], &(&1["materiality"] == 3))
    assert dearest_row(list) <= 60, "a list row: #{dearest_row(list)}"

    std = "stories?security_id=#{world.linked.id}&fields=std"
    std = within!(std, 3_200, "list-std-long-links")
    assert length(std["rows"]) == 20
    assert Enum.all?(std["rows"], &(cut?(&1["url"], 300) and cut?(&1["domain"], 40)))
    assert dearest_row(std) <= 155, "a std row: #{dearest_row(std)}"

    for item <- [world.long, world.worst, world.quoted, world.marked, world.plain],
        do: within!("items/#{item.id}", 400)

    assert String.length(world.long.canonical_url) == 2_048
    long = within!("stories/#{world.long.cluster_id}", 400, "get-tag-characters")
    assert cut?(long["url"], 300)
    assert %{"clause_idx" => 6, "machine_generated" => true} = long["label"]

    assert String.length(world.worst.domain) == 253
    worst = within!("stories/#{world.worst.cluster_id}", 400, "get-worst-case")
    assert %{"note_ids" => [6, 7, 8], "note_ids_truncated" => true} = worst
    assert %{"clause_idx" => 6, "materiality" => 3} = worst["label"]
    assert cut?(worst["url"], 300) and cut?(worst["domain"], 40)
    assert length(worst["members"]) == 5
    assert Enum.all?(worst["members"], &cut?(&1["domain"], 28))

    within!("stories/#{world.quoted.cluster_id}", 400)
    marked = within!("stories/#{world.marked.cluster_id}", 400)
    assert cut?(marked["url"], 300)

    plain = within!("stories/#{world.plain.cluster_id}", 400)
    assert {plain["title"], plain["excerpt"]} == {world.plain.title, world.plain.excerpt}
    assert {String.length(plain["title"]), String.length(plain["excerpt"])} == {160, 600}

    # The digest with a consumer (S28 N3) also shows the older stories
    # labelled since: 37 securities. It is paged (closing act, AT5), the last
    # page alone with the cursor. The world was written an hour before: a later
    # page answers again what was written since the first (#1496).
    written = hours_ago(now, 1)

    under_actor!(fn ->
      Repo.update_all(Cluster, set: [updated_at: written])
      Repo.update_all(Label, set: [created_at: written, updated_at: written])
    end)

    consumer = consumer!("budget-run-with-a-long-name-0001", now)
    first = within!(digest(consumer: consumer), 800, "digest-cursor-soft-hyphens")

    next = &digest(consumer: consumer, page: &1["next_page"])
    second = within!(next.(first), 800)
    third = within!(next.(second), 800)
    last = within!(next.(third), 800, "digest-cursor-last-page")

    assert Enum.map([first, second, third, last], &{length(&1["rows"]), &1["truncated"]}) ==
             [{10, true}, {10, true}, {10, true}, {7, false}]

    refute Enum.any?([first, second, third], &is_map_key(&1, "cursor"))
    assert is_binary(last["cursor"])
  end

  # User story (ADR-0056 §9: at most 100 tokens with nothing new; closing act
  # of Sprint 28, AG4):
  # As the operator whose agent reads the digest every run,
  # I want an answer with nothing new to cost at most 100 tokens on the
  # companion's text, a consumer's cursor and restart and the longest prompt
  # version included,
  # so that a quiet day costs my agent almost nothing.
  #
  # Acceptance criteria:
  # - a digest since now has no rows and holds 100;
  # - a consumer whose page was overtaken by its own confirmation reads
  #   restarted: true, no rows and a cursor: at most 100, with a view_id and
  #   without one (then with its unassigned items);
  # - each of the consumer's answers is the fixture the companion's test
  #   measures.
  test "the digest with nothing new holds 100 tokens", %{now: now} do
    world = base_world(name: "Quiet")
    view = view_over!([world.depot], [world.cash])
    for n <- 1..2, do: story!(held!(world, n), at: hours_ago(now, 2 + n))

    assert %{"rows" => [], "quiet" => 2} = within!(digest(since: iso(now)), 100)

    for {name, scope} <- [{"view", [view_id: view.id]}, {"universe", []}] do
      consumer = consumer!("quiet-run-with-a-long-name-0001-" <> name, now)
      base = [consumer: consumer, prompt_version: @wide_version] ++ scope
      read = &api_data("/api/v1/news/" <> digest(base ++ &1))

      assert %{"next_page" => page} = read.(max_rows: 1)
      assert %{"cursor" => cursor} = read.(page: page)
      assert %{"rows" => []} = read.(ack_cursor: cursor)

      quiet = within!(digest(base ++ [page: page]), 100, "digest-nothing-new-" <> name)
      assert %{"restarted" => true, "rows" => [], "cursor" => _} = quiet
    end
  end

  # User story (ADR-0056 §7, §9; the amendment of 2026-11-08, C5; Sprint 28
  # plan D-8, carry-forward 4):
  # As the operator whose labeller pays for every token it reads,
  # I want news.unlabeled to hold its budget on the text the companion
  # hands the labeller, whatever invisible characters a feed put in its
  # titles and excerpts, however long its domains, and however wide a
  # thesis's clauses,
  # so that a hostile feed or a long thesis cannot make one batch cost ten
  # times its budget.
  #
  # Acceptance criteria:
  # - at the default limit of 10 (one more story stored, so truncated), over a
  #   universe of 40 held securities with ISINs, each story's title 160 tag
  #   characters, its excerpt 600 and its domain 253 characters, and each
  #   story's security with an intact thesis of eight clauses of 200 double
  #   quotes: at most 6,000 tokens, about 600 a story with its thesis, the
  #   universe once; the domain cut to 40, at most six clauses listed with
  #   `more`; one security named by one letter and 254 combining marks;
  # - the answer is the fixture the companion's test measures.
  #
  # Alone among the news reads it is counted with ids of nine digits: with its
  # 80 ids at the widest a bigint is, this world costs about 6,190.
  @nine_digits "999999999"

  test "news.unlabeled holds 6,000 tokens on hostile text", %{now: now} do
    world = base_world(name: "Labeller")

    # The widest a clause can be on the wire: a research note refuses
    # invisible characters, and JSON spells a double quote with two.
    condition = Enum.map_join(1..8, ";\n", fn _n -> String.duplicate(~s("), 200) end)

    for n <- 1..40 do
      name = if n == 1, do: [name: @hostile_name], else: []
      security = held!(world, n, [isin: isin("XJ", n)] ++ name)

      if n <= 11 do
        thesis!(security, condition)

        story!(security,
          title: tag_title(n),
          link: "https://#{long_host("n", n)}/r/#{n}",
          excerpt: tag_excerpt(),
          at: DateTime.add(now, -n, :second)
        )
      end
    end

    answer = get(api_conn(), "/api/v1/news/unlabeled?prompt_version=v1")
    data = json_response(answer, 200)["data"]
    cost = tokens(answer.resp_body, @nine_digits)
    assert cost <= 6_000, "#{cost} tokens"
    fixture!("unlabeled-worst-case", answer.resp_body, @nine_digits)

    assert %{"rows" => rows, "theses" => theses, "universe" => universe} = data
    assert {length(rows), data["truncated"], length(theses)} == {10, true, 10}
    assert Enum.all?(rows, &cut?(&1["domain"], 40))
    assert Enum.all?(theses, &(length(&1["clauses"]) == 6 and &1["more"] == 2))
    assert length(universe) == 40
    assert_short_names(%{"rows" => universe})
  end
end
