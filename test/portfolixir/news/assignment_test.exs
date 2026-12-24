defmodule Portfolixir.News.AssignmentTest do
  # ADR-0056 §2 and §14 item 1: identity. Aggregator items are matched
  # against the universe and written `assigned`, `unassigned` or `ambiguous`
  # with their candidates; every other item is bound by construction and
  # never touched by the matcher; a change to a security's news identity
  # re-matches the open aggregator items of the last 7 days. Which securities
  # are in the universe is universe_test's, what an alias matches
  # matcher_test's. Items are inserted past the ingest. Synthetic names only.
  use Portfolixir.DataCase, async: true

  import Portfolixir.NewsFixtures,
    only: [
      aggregator_item!: 1,
      category!: 0,
      feed!: 1,
      security!: 1,
      stored_item!: 2,
      story!: 2,
      watched!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.News
  alias Portfolixir.News.Alias
  alias Portfolixir.News.Item
  alias Portfolixir.News.Reads
  alias Portfolixir.PPExport
  alias Portfolixir.Repo
  alias Portfolixir.WorldFixtures

  @joint "Larkspur and Northwind Harbour agree a joint venture"

  defp item!(feed, title, attrs \\ %{}),
    do: stored_item!(feed, Map.merge(%{title: title, domain: "press.example.com"}, attrs))

  defp token(token), do: %{token: token, context: [], case: "insensitive"}
  defp reload(item), do: Repo.get!(Item, item.id)

  defp days_ago(days, hours \\ 0),
    do: DateTime.add(DateTime.utc_now(), -(days * 24 + hours), :hour)

  defp identity!(security, attrs) do
    {:ok, security} = Catalog.update_security(Actor.owner_ui(), security, attrs)
    security
  end

  # Where the item stands: its assignment, its security and the candidates.
  defp filed(item) do
    item = reload(item)
    {item.assignment, item.security_id, item.candidates}
  end

  setup do
    %{
      northwind: watched!("Northwind Harbour Logistics AG", "Northwind Harbour"),
      larkspur: watched!("Larkspur Robotics Inc", "Larkspur"),
      aggregator: feed!(%{class: "aggregator"})
    }
  end

  # User story:
  # As the operator's agent reading what the news layer collected,
  # I want an aggregator item filed on the one security it names, left
  # unassigned when it names none, and marked ambiguous with the candidates
  # when it names several,
  # so that nothing is guessed and the queue of the unassigned and ambiguous
  # is what needs a look.
  #
  # Acceptance criteria:
  # - One, none and several matching aliases give `assigned` (with the
  #   security), `unassigned`, and `ambiguous` with the sorted candidates.
  # - The counts of the three outcomes are returned.
  # - An ETF in the universe is never matched from an aggregator item.
  describe "assign_aggregator_items/1" do
    test "one, none and several matching aliases", ctx do
      one = item!(ctx.aggregator, "Northwind Harbour wins a port contract")
      none = item!(ctx.aggregator, "Markets drift ahead of the holiday")
      several = item!(ctx.aggregator, @joint)

      assert {:ok, %{assigned: 1, unassigned: 1, ambiguous: 1}} =
               News.assign_aggregator_items([one, none.id, several])

      assert filed(one) == {:assigned, ctx.northwind.id, []}
      assert filed(none) == {:unassigned, nil, []}

      assert filed(several) ==
               {:ambiguous, nil, Enum.sort([ctx.northwind.id, ctx.larkspur.id])}
    end

    test "an ETF's aliases match no aggregator item", ctx do
      [name: "Synthetic Harbour Index ETF", ticker: nil, asset_class: "etf"]
      |> WorldFixtures.create_security!()
      |> identity!(%{news_watch: true, news_aliases: [token("Harbour Index")]})

      item = item!(ctx.aggregator, "Harbour Index hits a record")

      assert {:ok, %{unassigned: 1}} = News.assign_aggregator_items([item])
      assert filed(item) == {:unassigned, nil, []}
    end
  end

  # User story:
  # As the operator whose issuer and regulatory feeds belong to a security,
  # I want their items to stay on that security whatever their titles say,
  # so that a filing that mentions another company is not moved off its
  # issuer, nor a thematic item off its category.
  #
  # Acceptance criteria:
  # - An issuer, a regulatory and a thematic item handed to the matcher are
  #   left exactly as they were, even when their titles name another
  #   security of the universe.
  # - So is an aggregator item already assigned and sitting in a story, even
  #   when its title names a second security by now: only unassigned and
  #   ambiguous items are matched.
  # - No item at all is no error.
  test "an item bound by construction, or already filed, is never touched", ctx do
    filing = "Northwind Harbour comments on Larkspur's offer"
    issuer = feed!(%{class: "issuer", security_id: ctx.northwind.id})
    regulatory = feed!(%{class: "regulatory", security_id: ctx.northwind.id})
    thematic = feed!(%{class: "thematic", category_id: category!().id})

    story = aggregator_item!("Northwind Harbour opens the Saltmarsh terminal")
    assert {story.assignment, story.security_id} == {:assigned, ctx.northwind.id}
    assert story.cluster_id
    watched!("Saltmarsh Water plc", "Saltmarsh")

    for {name, items} <- [
          {"an issuer's item", [item!(issuer, filing)]},
          {"a regulator's item", [item!(regulatory, filing)]},
          {"a thematic item", [item!(thematic, "Larkspur leads a robotics rally")]},
          {"an aggregator item in a story", [story]},
          {"no item", []}
        ] do
      before = Enum.map(items, &reload/1)
      counts = News.assign_aggregator_items(items)
      assert {name, counts} == {name, {:ok, %{assigned: 0, unassigned: 0, ambiguous: 0}}}
      assert {name, Enum.map(items, &reload/1)} == {name, before}
    end
  end

  # User story:
  # As the operator who just aliased a security, or corrected an alias,
  # I want the last week's unassigned and ambiguous aggregator items matched
  # again at once,
  # so that the news I missed for want of the alias is filed now, and items
  # older than the week stay as they were.
  #
  # Acceptance criteria:
  # - `rematch_recent/1` re-matches unassigned and ambiguous aggregator items
  #   first seen within 7 days of the given time, exactly 7 days before it
  #   included, and none older.
  # - A write through the catalogue that changes what names a security — its
  #   aliases, its ISIN or WKN, its watch flag — or creates a watched one
  #   re-matches at once; a change that leaves the news identity alone does
  #   not.
  # - An ambiguous item listing a security that no longer exists is matched
  #   afresh, the unknown id dropped.
  # - An item filed at the ingest enters its scope at its first sight; one
  #   matched late enters it at the assignment (`scope_at`, ADR-0056 amendment
  #   of 2026-11-08, C3) and keeps its first sight: a list and a digest since a
  #   moment between the two show it as new.
  describe "re-matching the last 7 days" do
    test "rematch_recent/1 reaches exactly 7 days back by first sight", ctx do
      now = DateTime.utc_now()
      edge = DateTime.add(now, -7, :day)
      earlier = DateTime.add(edge, -1, :microsecond)
      recent = item!(ctx.aggregator, "Tidewater orders trains", %{first_seen_at: edge})
      old = item!(ctx.aggregator, "Tidewater wins a tender", %{first_seen_at: earlier})
      tidewater = security!("Tidewater Rail AG")

      # Written past the catalogue, so only the explicit call re-matches.
      Repo.query!("SELECT set_config('portfolixir.journal_actor', 'synthetic-test', true)")

      tidewater
      |> Ecto.Changeset.change(news_watch: true)
      |> Ecto.Changeset.put_embed(:news_aliases, [struct!(Alias, token("Tidewater"))])
      |> Repo.update!()

      assert filed(recent) == {:unassigned, nil, []}

      assert {:ok, %{assigned: 1}} = News.rematch_recent(now)
      assert filed(recent) == {:assigned, tidewater.id, []}
      assert filed(old) == {:unassigned, nil, []}
    end

    test "a change to what names a security files the open items of the last 7 days", ctx do
      isin = PPExport.isin("XJ", 4_711)

      # The title; the security's identity before; the change; who has the
      # item afterwards.
      rows = [
        {"an alias added", "Saltmarsh raises prices", %{news_watch: true},
         %{news_aliases: [token("Saltmarsh")]}, :changed},
        {"an alias removed", "Quillfeather and Northwind Harbour merge",
         %{news_watch: true, news_aliases: [token("Quillfeather")]}, %{news_aliases: []},
         :northwind},
        {"an ISIN given", "Notice on #{isin}", %{news_watch: true}, %{isin: isin}, :changed},
        {"a WKN given", "Notice on A1B2C3", %{news_watch: true}, %{wkn: "A1B2C3"}, :changed},
        {"the watch flag set", "Ironbark expands", %{news_aliases: [token("Ironbark")]},
         %{news_watch: true}, :changed}
      ]

      for {name, title, identity, change, owner} <- rows do
        security = name |> security!() |> identity!(identity)
        recent = item!(ctx.aggregator, title, %{first_seen_at: days_ago(6)})
        old = item!(ctx.aggregator, title, %{first_seen_at: days_ago(7, 1)})
        {:ok, %{assigned: 0}} = News.assign_aggregator_items([recent, old])
        before = filed(old)

        identity!(security, change)

        owner = if owner == :changed, do: security, else: ctx.northwind
        assert {name, filed(recent)} == {name, {:assigned, owner.id, []}}
        assert {name, filed(old)} == {name, before}
      end

      created = item!(ctx.aggregator, "Fernhill ships a lens", %{first_seen_at: days_ago(6)})

      {:ok, fernhill} =
        Catalog.create_security(Actor.owner_ui(), %{
          name: "Fernhill Optics AG",
          currency_code: "EUR",
          asset_class: "equity",
          news_watch: true,
          news_aliases: [token("Fernhill")]
        })

      assert filed(created) == {:assigned, fernhill.id, []}
    end

    test "a change outside the news identity does not re-match", ctx do
      quiet =
        identity!(security!("Quillfeather Paper SE"), %{news_aliases: [token("Quillfeather")]})

      item = item!(ctx.aggregator, "Quillfeather buys a mill")
      # Held now, so in the universe; a holding is not an identity change.
      WorldFixtures.buy!(WorldFixtures.base_world(name: "Quiet"), quiet, quantity: "1")

      identity!(quiet, %{note: "A synthetic note"})
      assert filed(item) == {:unassigned, nil, []}

      assert {:ok, %{assigned: 1}} = News.rematch_recent(DateTime.utc_now())
      assert filed(item) == {:assigned, quiet.id, []}
    end

    test "an item matched late reads as new to its security from the assignment on", ctx do
      first_sight = DateTime.add(DateTime.utc_now(), -2, :hour)
      since = DateTime.add(first_sight, 30, :minute)
      title = "Kestrel line wins a tender"
      item = item!(ctx.aggregator, title, %{first_seen_at: first_sight})

      security = identity!(security!("Epsilon Rail AG"), %{news_watch: true})
      depot = story!(security, title: "Epsilon Rail opens a depot", at: first_sight)
      assert Repo.get_by!(Item, cluster_id: depot.id).scope_at == first_sight

      identity!(security, %{news_aliases: [token("Kestrel")]})

      assert filed(item) == {:assigned, security.id, []}
      assert reload(item).first_seen_at == first_sight
      assert DateTime.compare(reload(item).scope_at, since) == :gt

      assert {:ok, %{rows: [%{title: ^title}]}} =
               Reads.list({:security, security.id}, limit: 20, since: since)

      assert %{rows: [%{count: 1, top: %{title: ^title}}]} =
               Reads.digest([security.id], since, true, 12)
    end

    test "a candidate that no longer exists is dropped on the re-match", ctx do
      item =
        item!(ctx.aggregator, "Northwind Harbour and a vanished company merge", %{
          assignment: "ambiguous",
          candidates: [ctx.northwind.id, 2_000_000_000]
        })

      assert {:ok, %{assigned: 1}} = News.rematch_recent(DateTime.utc_now())
      assert filed(item) == {:assigned, ctx.northwind.id, []}
    end
  end
end
