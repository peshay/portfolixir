defmodule PortfolixirWeb.ApiV1NewsWritesTest do
  # ADR-0056 §9, B1, B2, B7 (Sprint 27, N8): the news layer's upkeep writes
  # over the API — a feed registered, changed and removed, a source rated by
  # hand, an item assigned by hand, and a security's news identity and watch
  # flag. What the contexts refuse is theirs (feed_write_order_test,
  # tables_test, sources_test, security_news_identity_test); here each route
  # shows its answer, its journal entry under the token's name and its own
  # refusals. Not async: the token's name is configured for the whole
  # application. Every name resolves through the test resolver; no test opens
  # a socket.
  use PortfolixirWeb.ConnCase

  import Ecto.Query

  import Portfolixir.NewsFixtures,
    only: [
      aggregator_item!: 1,
      category!: 0,
      feed!: 1,
      security!: 0,
      stored_item!: 2,
      story!: 1,
      watched!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 2]

  alias Portfolixir.Clock
  alias Portfolixir.Journal
  alias Portfolixir.News.Feed
  alias Portfolixir.News.FeedDay
  alias Portfolixir.News.Item
  alias Portfolixir.News.Source
  alias Portfolixir.Repo

  @agent_token String.duplicate("a", 40)
  @feeds "/api/v1/news/feeds"
  @sources "/api/v1/news/sources"

  setup %{conn: conn} do
    previous = Application.get_env(:portfolixir, :api_tokens)
    Application.put_env(:portfolixir, :api_tokens, [{"mcp", @agent_token}])
    on_exit(fn -> Application.put_env(:portfolixir, :api_tokens, previous) end)

    %{conn: api_conn(conn, @agent_token)}
  end

  # The `data` or the `errors` of a PUT of `body`, answered with `status`.
  defp put_json(conn, path, body, status) do
    answer = conn |> put(path, Jason.encode!(body)) |> json_response(status)
    answer["data"] || answer["errors"]
  end

  defp entries(resource_type), do: Journal.list_entries(resource_type: resource_type, limit: 50)

  # User story (ADR-0056 §7's closed schema, applied to every news write):
  # As the operator,
  # I want a write that carries a field it does not take refused by name,
  # wherever the request carries it,
  # so that a misspelt or a system field is never dropped in silence while
  # the write answers as if it had taken it.
  #
  # Acceptance criteria:
  # - An unknown field inside `feed` or `source` (one the system states
  #   included), an unknown key beside it, one that is not an object, and the
  #   wrapper sent in the query beside a valid JSON body (Sprint 28, N1 attack
  #   AT3) answer 422 naming each; nothing is written or journaled.
  test "a write refuses every key it does not take, naming it", %{conn: conn} do
    feed = %{
      class: "issuer",
      url: "https://newsroom.example.com/closed.xml",
      security_id: security!().id,
      language: "en"
    }

    source = %{domain: "closed.writes-test.example.com", tier: "primary"}

    for {path, body, keys, message} <- [
          {@feeds, %{feed: Map.merge(feed, %{last_ok_at: "2026-11-07T10:00:00Z", colour: "red"})},
           ["colour", "last_ok_at"], "is unknown: feed takes only id, class,"},
          {@feeds, %{feed: feed, force: true}, ["force"], "is unknown"},
          {@feeds, %{feed: "x"}, ["feed"], "must be an object"},
          {@feeds, %{feed: 42}, ["feed"], "must be an object"},
          {@feeds, %{feed: ["x"]}, ["feed"], "must be an object"},
          {@feeds <> "?feed[enabled]=false", %{feed: feed}, ["feed"], "is refused in the query"},
          {@feeds <> "?feed=x", %{feed: feed}, ["feed"], "is refused in the query"},
          {@sources, %{source: Map.put(source, :set_by, "seed")}, ["set_by"],
           "is unknown: source takes only domain, tier"},
          {@sources, %{source: source, label: %{}}, ["label"], "is unknown"},
          {@sources, %{source: "x"}, ["source"], "must be an object"},
          {@sources <> "?source[tier]=blocked", %{source: source}, ["source"],
           "is refused in the query"}
        ] do
      errors = put_json(conn, path, body, 422)
      assert {path, body, Map.keys(errors)} == {path, body, keys}
      for {key, [told]} <- errors, do: assert({key, told =~ message, told} == {key, true, told})
    end

    assert {Repo.all(Feed), Repo.all(Source)} == {[], []}
    assert {entries("news_feed"), entries("news_source")} == {[], []}
  end

  # User story (ADR-0056 B1, §9):
  # As the agent that keeps the news layer,
  # I want to register a feed through the API, change it and see what is
  # stored, in a compact answer,
  # so that the fetcher has something to fetch without anyone opening the
  # database.
  #
  # Acceptance criteria:
  # - PUT /api/v1/news/feeds with a new URL creates the feed (201): its id,
  #   class, URL, binding, enabled, interval (the class's default when none
  #   is sent) and language; a field that is null is left out.
  # - The same URL again updates that feed (200), and so does `id`, which
  #   may change the URL; keys not sent keep their stored values.
  # - Each write is journaled as `news_feed` under the token's name.
  # - An id that names no feed answers 404, and nothing is written.
  describe "PUT /api/v1/news/feeds" do
    test "registers a feed of each binding, then updates one by URL and by id", %{conn: conn} do
      url = "https://newsroom.example.com/press.xml"

      [created, thematic, aggregator] =
        for {sent, defaults} <- [
              {%{class: "issuer", url: url, security_id: security!().id, language: "en"},
               %{enabled: true, interval_minutes: 15}},
              {%{
                 class: "thematic",
                 url: url <> "?t",
                 category_id: category!().id,
                 language: "en"
               }, %{enabled: true, interval_minutes: 180}},
              {%{class: "aggregator", url: url <> "?a", interval_minutes: 90, language: "de"},
               %{enabled: true}}
            ] do
          data = put_json(conn, @feeds, %{feed: sent}, 201)
          stored = Map.new(Map.merge(sent, defaults), fn {k, v} -> {to_string(k), v} end)
          assert Map.delete(data, "id") == stored
          data
        end

      by_url =
        put_json(conn, @feeds, %{feed: %{url: url, enabled: false, interval_minutes: 30}}, 200)

      assert by_url == Map.merge(created, %{"enabled" => false, "interval_minutes" => 30})

      moved = %{"url" => "https://newsroom.example.com/moved.xml", "language" => "de"}
      by_id = put_json(conn, @feeds, %{feed: Map.put(moved, :id, created["id"])}, 200)
      assert by_id == Map.merge(by_url, moved)

      assert Repo.aggregate(Feed, :count) == 3

      assert Enum.map(
               Enum.reverse(entries("news_feed")),
               &{&1.operation, &1.resource_id, &1.actor_type, &1.actor_label, &1.after["url"]}
             ) ==
               for(
                 {operation, feed} <- [
                   create: created,
                   create: thematic,
                   create: aggregator,
                   update: by_url,
                   update: by_id
                 ],
                 do: {operation, to_string(feed["id"]), :api_token_rw, "mcp", feed["url"]}
               )
    end

    test "an id that names no feed answers 404 and writes nothing", %{conn: conn} do
      assert conn
             |> put(@feeds, Jason.encode!(%{feed: %{id: 999_999, enabled: false}}))
             |> json_response(404)

      assert {Repo.all(Feed), entries("news_feed")} == {[], []}
    end

    # User story (ADR-0056 B2):
    # As the operator,
    # I want a feed's URL checked with name resolution the moment it is
    # registered,
    # so that a URL that points into my own network is refused before the
    # fetcher ever holds it.
    #
    # Acceptance criteria:
    # - A URL whose name resolves to a private address, or does not resolve,
    #   answers 422 naming `url` and the reason, when a feed is registered and
    #   when its URL changes; an update that keeps the URL is not refused for
    #   it. (Which addresses and URLs are refused is url_policy_test's.)
    # - A field the feed's own rules refuse answers 422 on it, on both.
    # - Nothing refused is stored or journaled.
    test "a URL that resolves privately is refused at once with its reason", %{conn: conn} do
      feed = %{class: "issuer", security_id: security!().id, language: "en"}
      stored = feed!(Map.put(feed, :url, "https://internal.test/stored.xml"))
      update = &Map.put(&1, :id, stored.id)

      for {sent, field, message} <- [
            {Map.put(feed, :url, "https://internal.test/f.xml"), "url",
             "url_not_allowed:private_address"},
            {Map.put(feed, :url, "https://unresolvable.test/f.xml"), "url",
             "url_not_allowed:unresolvable"},
            {update.(%{url: "https://lan.test/f.xml"}), "url", "url_not_allowed:private_address"},
            {%{class: "issuer", url: "https://newsroom.example.com/f.xml", language: "en"},
             "security_id", "an issuer feed names its security"},
            {update.(%{interval_minutes: 0}), "interval_minutes", "must be greater than"},
            {%{id: "x", enabled: false}, "id", "is invalid"}
          ] do
        errors = put_json(conn, @feeds, %{feed: sent}, 422)
        assert {sent, Map.keys(errors)} == {sent, [field]}
        assert hd(errors[field]) =~ message
      end

      assert {Repo.all(Feed), entries("news_feed")} == {[stored], []}

      kept_url = update.(%{url: stored.url, enabled: false})
      assert %{"enabled" => false} = put_json(conn, @feeds, %{feed: kept_url}, 200)
    end
  end

  # User story (ADR-0056 §9, §12, B7):
  # As the agent that keeps the news layer,
  # I want to remove a feed I no longer want fetched,
  # so that it stops, while what it already brought stays until retention
  # and a promoted item stays for good.
  #
  # Acceptance criteria:
  # - DELETE /api/v1/news/feeds/:id removes the feed and its day counters,
  #   detaches its items (feed_id null, every other field kept) and answers
  #   the id and the count detached.
  # - The delete is journaled as `news_feed` under the token's name; the
  #   items and day rows are not (B7).
  # - A second delete answers 404; any query or body parameter answers 422
  #   naming it, and deletes nothing.
  describe "DELETE /api/v1/news/feeds/:id" do
    test "removes the feed and its days, keeps its items detached", %{conn: conn} do
      security = security!()
      feed = feed!(%{class: "issuer", security_id: security.id})
      other = feed!(%{class: "issuer", security_id: security.id})
      release = %{title: "Synthetic release", domain: "ir.example.com"}
      item = stored_item!(feed, release)
      kept = stored_item!(other, release)

      Repo.insert!(%FeedDay{feed_id: feed.id, day: Clock.today(), items_stored: 1})
      Repo.insert!(%FeedDay{feed_id: other.id, day: Clock.today(), items_stored: 1})

      %{"errors" => errors} =
        conn |> delete("/api/v1/news/feeds/#{feed.id}?force=true") |> json_response(422)

      assert Map.keys(errors) == ["force"]
      assert Repo.get(Feed, feed.id)

      assert %{"data" => %{"id" => id, "items_detached" => 1}} =
               conn |> delete("/api/v1/news/feeds/#{feed.id}") |> json_response(200)

      assert id == feed.id
      refute Repo.get(Feed, feed.id)

      detached = Repo.get!(Item, item.id)
      assert detached.feed_id == nil
      assert detached.title == item.title
      assert detached.security_id == security.id
      assert Repo.get!(Item, kept.id).feed_id == other.id

      assert Repo.aggregate(from(d in FeedDay, where: d.feed_id == ^feed.id), :count) == 0
      assert Repo.aggregate(from(d in FeedDay, where: d.feed_id == ^other.id), :count) == 1

      assert [%{operation: :delete, actor_label: "mcp", after: nil} = entry] =
               Enum.filter(entries("news_feed"), &(&1.resource_id == to_string(feed.id)))

      assert entry.before["url"] == feed.url
      assert entries("news_item") == []

      assert conn |> delete("/api/v1/news/feeds/#{feed.id}") |> json_response(404)
      assert conn |> delete("/api/v1/news/feeds/abc") |> json_response(404)
    end
  end

  # User story (ADR-0056 §3, §9):
  # As the agent that rates sources,
  # I want to set a domain's tier by hand through the API,
  # so that the next fetch stores its items with that tier and no seed
  # undoes my correction.
  #
  # Acceptance criteria:
  # - PUT /api/v1/news/sources {source: {domain, tier}} stores the domain
  #   normalized with the tier and set_by hand (which no seed overwrites,
  #   sources_test), answers domain, tier and set_by, and is journaled as
  #   `news_source` under the token's name.
  # - A missing or malformed domain and an unknown tier answer 422 naming the
  #   field, and nothing is written.
  describe "PUT /api/v1/news/sources" do
    test "rates a domain by hand, journaled under the token", %{conn: conn} do
      source = %{domain: "WWW.Wire.Writes-Test.Example.com", tier: "blocked"}

      assert put_json(conn, @sources, %{source: source}, 200) == %{
               "domain" => "wire.writes-test.example.com",
               "tier" => "blocked",
               "set_by" => "hand"
             }

      assert [%Source{domain: "wire.writes-test.example.com", tier: :blocked, set_by: :hand}] =
               Repo.all(Source)

      assert [%{operation: :upsert, actor_type: :api_token_rw, actor_label: "mcp"} = entry] =
               entries("news_source")

      assert entry.after["tier"] == "blocked"
    end

    test "a bad domain or tier answers 422 naming it", %{conn: conn} do
      for {source, errors} <- [
            {%{tier: "primary"}, %{"domain" => ["can't be blank"]}},
            {%{domain: 42, tier: "primary"}, %{"domain" => ["is invalid"]}},
            {%{domain: "a.example.com", tier: "gold"}, %{"tier" => ["is invalid"]}}
          ],
          do:
            assert({source, put_json(conn, @sources, %{source: source}, 422)} == {source, errors})

      assert {Repo.all(Source), entries("news_source")} == {[], []}
    end
  end

  # User story (ADR-0056 §9):
  # As the operator's agent working the queue of items no security, or
  # several, claim,
  # I want to assign one by hand, or give it back to the matcher, through
  # the API,
  # so that it reads in the right security's stories, journaled under my
  # token.
  #
  # Acceptance criteria:
  # - PUT /api/v1/news/items/:id/assignment with {"assignment":
  #   {"security_id": id}} assigns the item and answers it: id, story_id,
  #   assignment, security_id; with null the matcher's answer now, an
  #   ambiguous item with its candidates.
  # - The write is journaled under the token's name.
  # - Closed: a key beside or inside assignment, a missing security_id, a
  #   security_id of the wrong type, an issuer item and a security that does
  #   not exist answer 422 naming the field; an unknown item answers 404.
  describe "PUT /api/v1/news/items/:id/assignment" do
    test "assigns an item by hand and gives it back to the matcher", %{conn: conn} do
      northwind = watched!("Northwind Harbour Logistics AG", "Northwind Harbour")
      harbourline = watched!("Harbourline Shipping AG", "Harbourline")
      item = aggregator_item!("Northwind Harbour and Harbourline agree on a joint venture")
      assert item.assignment == :ambiguous

      put_assignment = fn id, body ->
        put(conn, "/api/v1/news/items/#{id}/assignment", Jason.encode!(body))
      end

      to = &%{assignment: %{security_id: &1}}

      %{"data" => assigned} = put_assignment.(item.id, to.(northwind.id)) |> json_response(200)
      assert %{"assignment" => "assigned", "story_id" => story_id} = assigned
      assert {assigned["id"], assigned["security_id"]} == {item.id, northwind.id}
      assert story_id == Repo.get!(Item, item.id).cluster_id

      %{"data" => back} = put_assignment.(item.id, to.(nil)) |> json_response(200)
      assert back["assignment"] == "ambiguous"
      assert back["candidates"] == Enum.sort([northwind.id, harbourline.id])
      refute Map.has_key?(back, "story_id")

      assert Enum.map(entries("news_item"), & &1.actor_label) == ["mcp", "mcp"]

      issuer_item = Repo.get_by!(Item, cluster_id: story!(northwind).id)

      for {id, body, key} <- [
            {item.id, %{assignment: %{security_id: northwind.id, tier: "primary"}}, "tier"},
            {item.id, Map.put(to.(northwind.id), :status, "promoted"), "status"},
            {item.id, %{assignment: %{}}, "security_id"},
            {item.id, to.("1"), "security_id"},
            {item.id, to.(1.5), "security_id"},
            {item.id, to.(2_000_000_000), "security_id"},
            {item.id, %{}, "assignment"},
            {item.id, %{assignment: "northwind"}, "assignment"},
            {issuer_item.id, to.(harbourline.id), "news_id"}
          ] do
        %{"errors" => errors} = put_assignment.(id, body) |> json_response(422)
        assert {body, Map.keys(errors)} == {body, [key]}
      end

      for unknown <- [2_000_000_000, "x"],
          do: assert(put_assignment.(unknown, to.(northwind.id)) |> json_response(404))

      assert length(entries("news_item")) == 2
    end
  end

  # User story (ADR-0056 §2, §9, B1):
  # As the agent that keeps the news layer,
  # I want to give a security its CIK, its aliases and its watch flag through
  # the security's own update,
  # so that the matcher can find it in aggregator titles and a candidate
  # without a holding is in the universe.
  #
  # Acceptance criteria:
  # - PATCH /api/v1/securities/:id takes `news_identity` {cik, aliases} and
  #   `news_watch`; the answer and the security's read carry both; a key of
  #   news_identity not sent keeps its stored value.
  # - The write is journaled as `security` under the token's name, with the
  #   news fields in its after-image.
  # - An unknown key in news_identity or in an alias, a raw `news_cik` or
  #   `news_aliases`, a news_identity that is not an object and a pattern
  #   token answer 422 naming the field under news_identity; nothing is
  #   written.
  describe "PATCH /api/v1/securities/:id with news_identity and news_watch" do
    test "stores the news identity and the watch flag, journaled", %{conn: conn} do
      security = security!()

      body = %{
        security: %{
          news_identity: %{
            cik: "320193",
            aliases: [
              %{token: "Northwind", case: "insensitive"},
              %{token: "NWH", context: ["shares", "stock"], case: "sensitive"}
            ]
          },
          news_watch: true
        }
      }

      %{"data" => data} =
        conn
        |> patch("/api/v1/securities/#{security.id}", Jason.encode!(body))
        |> json_response(200)

      assert data["news_watch"] == true

      assert data["news_identity"] == %{
               "cik" => "0000320193",
               "aliases" => [
                 %{"token" => "Northwind", "context" => [], "case" => "insensitive"},
                 %{"token" => "NWH", "context" => ["shares", "stock"], "case" => "sensitive"}
               ]
             }

      %{"data" => shown} =
        conn |> get("/api/v1/securities/#{security.id}") |> json_response(200)

      assert shown["news_identity"] == data["news_identity"]

      # A key not sent keeps its stored value.
      %{"data" => data} =
        conn
        |> patch(
          "/api/v1/securities/#{security.id}",
          Jason.encode!(%{security: %{news_identity: %{cik: nil}}})
        )
        |> json_response(200)

      assert data["news_identity"]["cik"] == nil
      assert length(data["news_identity"]["aliases"]) == 2

      assert [cleared, written | _] = entries("security")
      assert written.actor_label == "mcp" and cleared.actor_label == "mcp"
      assert written.after["news_watch"] == true
      assert written.after["news_cik"] == "0000320193"
      assert [%{"token" => "Northwind"}, %{"token" => "NWH"}] = written.after["news_aliases"]
    end

    test "an unknown key, a raw column or a pattern answers 422 naming it", %{conn: conn} do
      security = security!()
      before = Repo.get!(Portfolixir.Catalog.Security, security.id)

      patch_security = fn attrs ->
        conn
        |> patch("/api/v1/securities/#{security.id}", Jason.encode!(%{security: attrs}))
        |> json_response(422)
        |> Map.fetch!("errors")
      end

      assert %{"news_identity" => %{"regex" => [message]}} =
               patch_security.(%{news_identity: %{regex: "N.*"}})

      assert message =~ "is unknown"

      assert %{"news_identity" => %{"aliases" => [%{}, %{"pattern" => [_]}]}} =
               patch_security.(%{
                 news_identity: %{
                   aliases: [
                     %{token: "Northwind", case: "insensitive"},
                     %{token: "NWH", case: "sensitive", pattern: "N.*"}
                   ]
                 }
               })

      assert %{"news_identity" => %{"aliases" => [%{"token" => [_]}]}} =
               patch_security.(%{news_identity: %{aliases: [%{token: "N.*", case: "sensitive"}]}})

      assert %{"news_identity" => %{"cik" => [_]}} =
               patch_security.(%{news_identity: %{cik: "CIK12"}})

      assert %{"news_cik" => [_]} = patch_security.(%{news_cik: "320193"})
      assert %{"news_aliases" => [_]} = patch_security.(%{news_aliases: []})

      for bad <- ["x", 42, nil, ["x"]] do
        assert %{"news_identity" => [_]} = patch_security.(%{news_identity: bad})
      end

      assert %{"news_watch" => [_]} = patch_security.(%{news_watch: "often"})

      assert Repo.get!(Portfolixir.Catalog.Security, security.id) == before
      assert entries("security") |> Enum.filter(&(&1.operation == :update)) == []
    end
  end

  # User story (closing act, SEC4):
  # As the agent that registers a security with its news identity,
  # I want the create to read `news_identity` as the update does,
  # so that a security is never stored with a pattern or a raw column the
  # update would have refused.
  #
  # Acceptance criteria:
  # - `POST /api/v1/securities` with `news_identity` {cik, aliases} stores
  #   the identity; an unknown key in it, a key of an alias other than
  #   token, context and case, and `news_cik` / `news_aliases` sent raw
  #   answer 422 naming them, and nothing is created.
  describe "POST /api/v1/securities with news_identity (closing act, SEC4)" do
    test "stores the identity and refuses what the update refuses", %{conn: conn} do
      create = fn attrs, status ->
        conn
        |> post("/api/v1/securities", Jason.encode!(%{security: attrs}))
        |> json_response(status)
      end

      base = %{name: "Probe Harbour AG", currency_code: "EUR"}

      %{"data" => data} =
        create.(
          Map.put(base, :news_identity, %{
            cik: "320193",
            aliases: [%{token: "Probe Harbour", case: "insensitive"}]
          }),
          201
        )

      assert data["news_identity"] == %{
               "cik" => "0000320193",
               "aliases" => [
                 %{"token" => "Probe Harbour", "context" => [], "case" => "insensitive"}
               ]
             }

      count = Repo.aggregate(Portfolixir.Catalog.Security, :count)

      assert %{"errors" => %{"news_identity" => %{"regex" => [_]}}} =
               create.(Map.put(base, :news_identity, %{cik: "320193", regex: "x"}), 422)

      assert %{"errors" => %{"news_identity" => %{"aliases" => [%{"regex" => [_]}]}}} =
               create.(
                 Map.put(base, :news_identity, %{
                   aliases: [%{token: "Probe", case: "sensitive", regex: "P.*"}]
                 }),
                 422
               )

      assert %{"errors" => %{"news_cik" => [_], "news_aliases" => [_]}} =
               create.(
                 Map.merge(base, %{
                   news_cik: "320193",
                   news_aliases: [%{token: "Probe", case: "sensitive", regex: "P.*"}]
                 }),
                 422
               )

      assert %{"errors" => %{"news_identity" => %{"cik" => [_]}}} =
               create.(Map.put(base, :news_identity, %{cik: "CIK12"}), 422)

      assert Repo.aggregate(Portfolixir.Catalog.Security, :count) == count
    end
  end
end
