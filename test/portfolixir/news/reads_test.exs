defmodule Portfolixir.News.ReadsTest do
  # The news reads' own rules (ADR-0056 §9, B3, C5): the widths they cut to,
  # the order within one tick with its cursor, and the notes a story names.
  # What a route answers is pinned in api_v1_news_reads_test. Synthetic
  # names and hosts only; the rated domain is this module's own.
  use Portfolixir.DataCase, async: true

  import Ecto.Query, only: [from: 2]
  import Portfolixir.NewsFixtures, only: [feed!: 1, security!: 1, story!: 1, watched!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Reads
  alias Portfolixir.News.Sources
  alias Portfolixir.Repo

  @combining "\u0301"
  @press "reads-press.example.org"

  defp width(text), do: text |> String.codepoints() |> length()

  # User story (ADR-0056 §9; the amendment of 2026-11-08, C5; N1 attack AT1):
  # As the operator whose agent pays for every token it reads,
  # I want a name, a title or a clause made of combining marks cut by the
  # characters the companion sends, not by the graphemes a screen draws,
  # so that a name of one letter and 254 accents cannot cost ten times its
  # share of a read's budget.
  #
  # Acceptance criteria:
  # - `short_name/1` of one letter and 254 combining marks: at most 20 code
  #   points, ending in an ellipsis; a name that fits is kept as it is.
  # - `clip_spelled/2` of a 300-code-point run of combining marks at 160:
  #   at most 160 code points.
  test "names and titles of combining marks are cut by code points" do
    name = Reads.short_name("A" <> String.duplicate(@combining, 254))
    assert width(name) <= 20 and String.ends_with?(name, "…"), "#{width(name)} code points"
    assert Reads.short_name("Northwind AG") == "Northwind AG"

    title = Reads.clip_spelled("T" <> String.duplicate(@combining, 299), 160)
    assert width(title) <= 160, "#{width(title)} code points"
  end

  # User story (ADR-0044's amendment of 2026-11-06; C5):
  # As the operating agent who keeps a story in the research log,
  # I want the headline taken from its title cut between two words, by the
  # width the companion spells it in,
  # so that a cut headline still reads as words and never overruns.
  test "a headline is cut on a word boundary by its spelled width" do
    outlook = "Northwind raises its outlook"

    rows = [
      {"a text as long as the width", outlook, 28, outlook},
      {"one too long", outlook, 27, "Northwind raises its…"},
      {"the ellipsis fits beside a word", outlook, 21, "Northwind raises its…"},
      {"the ellipsis does not", outlook, 20, "Northwind raises…"},
      {"several spaces at the cut", "Northwind raises   its outlook", 20, "Northwind raises…"},
      {"a quote and a backslash count two each", ~S(The "Harbour" \ dock opens), 21,
       ~S(The "Harbour" \…)},
      {"a quote more than fits", ~S(The "Harbour" \ dock opens), 17, ~S(The "Harbour"…)},
      {"a soft hyphen counts as [U+00AD]", "Harbour\u00AD dock opens", 20, "Harbour\u00AD…"},
      {"one word longer than the width", "Northwindharbourlogistics", 20, "Northwindharbourlog…"}
    ]

    cuts = for {name, text, max, _cut} <- rows, do: {name, Reads.clip_spelled_words(text, max)}
    assert cuts == for({name, _text, _max, cut} <- rows, do: {name, cut})
  end

  # User story (Sprint 27 closing act, ORD4; ADR-0056 B3):
  # As the agent reading the first page of a security's stories,
  # I want rows that entered their scope in the same tick ordered by tier,
  # then publication, then link — never by id —
  # so that an aggregator's flood stored after an issuer's release in the
  # same tick cannot push the release off the first page.
  #
  # Acceptance criteria:
  # - Stories of one tick, stored in another order: the issuer's first though
  #   it is the oldest, then the rated source's, then the rest by their
  #   publication, newest first, and at one publication by the link's MD5.
  # - The items no security claims come in the same order.
  # - Read one row at a time by the cursor, the rows are the same in the same
  #   order, each once.
  test "within one tick rows come by tier, publication and link, and the cursor follows" do
    now = DateTime.utc_now()
    {:ok, _} = Sources.put_source(Actor.owner_ui(), @press, :secondary)
    security = watched!("Northwind Harbour Logistics AG", "Northwind")
    issuer = feed!(%{class: "issuer", security_id: security.id})
    release = {issuer, "Northwind annual report", "https://ir.example.com/a", nil, 5}

    stories = store!([release | tick("Northwind")], now)
    items = store!(tick("Southwind"), now)

    for {selector, expected} <- [
          {{:security, security.id}, Enum.map(stories, & &1.cluster_id)},
          {{:assignment, :unassigned}, Enum.map(items, & &1.id)}
        ] do
      {:ok, whole} = Reads.list(selector, limit: 20)
      assert Enum.map(whole.rows, & &1.id) == expected, inspect(selector)
      refute whole.truncated
      assert one_by_one(selector) == expected, inspect(selector)
    end
  end

  # Four items of one aggregator feed about `name`, in the order they are read
  # in: `{feed, title, link, source, hours since the publication it claims}`.
  defp tick(name) do
    feed = feed!(%{class: "aggregator"})
    links = for n <- 1..3, do: "https://agg.example.com/#{name}/#{n}"
    [first, second, third] = Enum.sort_by(links, &:crypto.hash(:md5, &1))

    [
      {feed, "#{name} wins a tender", "https://agg.example.com/#{name}/press", @press, 4},
      {feed, "#{name} opens a terminal", third, "wire.example.com", 1},
      {feed, "#{name} names a chief", first, "wire.example.com", 2},
      {feed, "#{name} buys two ferries", second, "wire.example.com", 2}
    ]
  end

  # Stores `rows` at `now`, the second half first, so that no order of the ids
  # is the order they are read in; the items in the order of `rows`.
  defp store!(rows, now) do
    {early, late} = Enum.split(rows, div(length(rows), 2))

    for {feed, title, link, source, hours} <- late ++ early do
      published = DateTime.add(now, -hours, :hour)
      item = %Parsed{title: title, link: link, source_domain: source, published_at: published}
      {:ok, %{stored: 1}} = Ingest.ingest(feed, [item], now)
    end

    for {_feed, _title, link, _source, _hours} <- rows,
        do: Repo.get_by!(Item, canonical_url: link)
  end

  # The ids of `selector`'s rows, each page of one row from the cursor of the
  # page before.
  defp one_by_one(selector, cursor \\ nil) do
    {:ok, page} = Reads.list(selector, limit: 1, cursor: cursor)
    ids = Enum.map(page.rows, & &1.id)
    if page.truncated, do: ids ++ one_by_one(selector, page.cursor), else: ids
  end

  # User story (#1356; ADR-0056 §9's 400 tokens):
  # As the operator's agent reading one story,
  # I want its note_ids capped, with a flag when the cap left notes out,
  # so that a story promoted to many notes still fits its budget.
  #
  # Acceptance criteria:
  # - A story or item with more than three notes names the newest three,
  #   ascending, and says `note_ids_truncated` (three keep the widest story
  #   within its 400 tokens).
  # - One with three or fewer names them all, ascending, and has no flag.
  test "a story and an item name their newest three notes and say when more exist" do
    security = security!("Cedar Lane AG")

    for {notes, named, flag} <- [
          {[1008, 1001, 1007, 1002, 1006], [1006, 1007, 1008], true},
          {[2003, 2001, 2002], [2001, 2002, 2003], nil}
        ] do
      story = story!(security)

      Repo.update_all(from(i in Item, where: i.cluster_id == ^story.id),
        set: [status: :promoted, note_ids: notes]
      )

      for read <- [Reads.story(story.id), Reads.item(story.representative_item_id)] do
        assert {:ok, answer} = read
        assert {answer.note_ids, answer[:note_ids_truncated]} == {named, flag}
      end
    end
  end
end
