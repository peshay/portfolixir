defmodule PortfolixirWeb.NewsLiveTest do
  # The page „Nachrichten“ (ADR-0056 §10): the operator's view of what the
  # agent reads. Each region reads through the context function the API's
  # read uses, so a test per region holds the screen to the API's answer for
  # the same request. Synthetic names and hosts only, no socket. A rating
  # locks its domain until the test ends, so the rated domains are this
  # file's own.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.NewsFixtures,
    only: [
      aggregator_item!: 1,
      category!: 0,
      feed!: 1,
      label!: 2,
      stored_item!: 2,
      story!: 2,
      watched!: 2
    ]

  import Portfolixir.PPExport, only: [isin: 2]
  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Journal
  alias Portfolixir.News.DigestConsumer
  alias Portfolixir.News.Feed
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Sources
  alias Portfolixir.Repo
  alias PortfolixirWeb.EventTypeLabel
  alias PortfolixirWeb.Format

  # Two watched securities, an issuer story of the first (labelled), an
  # aggregator story of it no label lets through (hidden), an item both
  # names claim (ambiguous) and one neither does (unassigned).
  defp news_world! do
    northwind = watched!("Northwind Harbour Logistics AG", "Northwind Harbour")
    harbourline = watched!("Harbourline Shipping AG", "Harbourline")

    issuer = feed!(%{class: "issuer", security_id: northwind.id})
    story = story!(northwind, feed: issuer, title: "Northwind Harbour raises its outlook")
    label!(story.id, event_type: "earnings", materiality: 2)

    aggregator_item!("Northwind Harbour wins a port contract")

    %{
      northwind: northwind,
      harbourline: harbourline,
      issuer: issuer,
      ambiguous: aggregator_item!("Northwind Harbour and Harbourline agree on a venture"),
      unassigned: aggregator_item!("Central bank leaves rates unchanged")
    }
  end

  # The body of the table `selector`, row by row, each a list of its cells.
  defp rows(view, selector) do
    for row <- view |> document() |> Floki.find(selector <> " tbody tr"), do: texts(row, "td")
  end

  defp time(nil), do: "—"

  defp time(iso) do
    {:ok, at, 0} = DateTime.from_iso8601(iso)
    Format.date(DateTime.to_date(at)) <> " " <> Calendar.strftime(at, "%H:%M")
  end

  # User story (ADR-0056 §10; DESIGN.md, empty states):
  # As the operator who runs an agent on the news layer,
  # I want each of the tabs Reports, Feeds and Sources to be an address and
  # each region to say when it is empty and how it fills,
  # so that I can hand over a link to a tab, and an empty table never reads
  # as a broken page.
  #
  # Acceptance criteria:
  # - Each address opens its tab, marked current, with that tab's regions
  #   and no other; a click on a tab goes to its address.
  # - With no feed, item or source each region shows its sentence and no
  #   table, and the health line counts no feed.
  # - A tab the page does not know opens Reports.
  test "each tab is an address, and with nothing stored its regions say so", %{conn: conn} do
    tabs = [
      {"Feeds", "/news?tab=feeds", [{"news-feeds", "No feed is registered yet."}]},
      {"Sources", "/news?tab=sources", [{"news-sources", "No source is rated yet:"}]},
      {"Reports", "/news",
       [{"news-queue", "Nothing to assign:"}, {"news-digest", "Nothing new since the cut."}]}
    ]

    clicked = open(conn, "/news")

    for {name, address, regions} <- tabs do
      clicked |> element("#news-tabs a", name) |> render_click()
      assert_patch(clicked, address)

      for view <- [clicked, open(conn, address)] do
        assert current_tab(view) == {name, address}
        assert text(view, "#app-topbar-title") == "News"
        assert attribute(view, "#nav-news", "aria-current") == "page"
        assert text(view, "[data-role='news-health-feeds']") == "0 feeds"
        assert regions(view) == Enum.map(regions, &elem(&1, 0))

        for {region, sentence} <- regions do
          assert text(view, "##{region}-empty") =~ sentence
          refute has_element?(view, "##{region}-table"), region
        end
      end
    end

    assert conn |> open("/news?tab=archive") |> current_tab() == {"Reports", "/news"}
  end

  defp current_tab(view) do
    tab = "#news-tabs a[aria-current='page']"
    {text(view, tab), attribute(view, tab, "href")}
  end

  defp regions(view) do
    view
    |> document()
    |> Floki.find("#news-workspace section[aria-labelledby]")
    |> Enum.flat_map(&Floki.attribute(&1, "id"))
  end

  # User story (ADR-0056 §6, §9, §10):
  # As the operator who checks the agent's picture of the news,
  # I want the Reports tab to show the health line, the queue of items no
  # security or several claim, and the digest per security with what it hid,
  # each as the API answers it,
  # so that the screen and the agent never disagree about what is new.
  #
  # Acceptance criteria:
  # - The health line counts news.health's feeds: the stale ones, the errors
  #   of today and yesterday and the items of 24 hours, and the day's
  #   unassigned, ambiguous, dropped and blocked items.
  # - The queue lists news.list's ambiguous items, then the unassigned: title,
  #   candidates by name, domain, tier and time.
  # - The digest lists news.digest's rows for the same since, stateless (no
  #   consumer, so no cursor moves): the whole name, linked, count, top
  #   story, tier, time, the event types in words and the materiality,
  #   marked machine-made; then how many securities were quiet and how many
  #   stories it hid.
  # - The story column is named for what picks it, „Newest from the best
  #   source“, and the ⓘ says that the label column sums up every new story
  #   of the row, so a row's highest materiality is not read as the shown
  #   story's; German too.
  test "Reports answers as news.health, news.list and news.digest do", %{conn: conn} do
    world = news_world!()
    counts = [errors: 2, dropped_cap: 1, dropped_no_source: 2, dropped_old: 3, dropped_blocked: 4]
    :ok = Ingest.add_to_day(world.issuer.id, now(), counts)

    since = now() |> DateTime.add(-3600, :second) |> DateTime.to_iso8601()
    address = "/news?" <> URI.encode_query(since: since)
    view = open(conn, address)

    %{"feeds" => feeds, "day" => day} = api_data("/api/v1/news/health")
    sum = fn key -> feeds |> Enum.map(& &1[key]) |> Enum.sum() end

    assert texts(view, "#news-health .badge") == [
             "#{length(feeds)} feeds",
             "#{Enum.count(feeds, & &1["stale"])} stale",
             "#{sum.("err_24h")} errors (today and yesterday)",
             "#{sum.("items_24h")} items in 24 h",
             "today #{day["unassigned"]} unassigned · #{day["ambiguous"]} ambiguous",
             "today 10 dropped, #{day["blocked"]} of them from blocked sources"
           ]

    assert {length(feeds), sum.("err_24h"), sum.("items_24h")} == {4, 2, 4}
    assert %{"unassigned" => 1, "ambiguous" => 1, "blocked" => 4} = day

    queue =
      for assignment <- ["ambiguous", "unassigned"],
          row <- api_data("/api/v1/news/stories", assignment: assignment)["rows"] do
        [
          row["title"] <> " " <> queue_state(row["candidates"]),
          row["domain"] <> " " <> row["tier"],
          time(row["at"])
        ]
      end

    assert length(queue) == 2
    assert view |> rows("#news-queue-table") |> Enum.map(&Enum.take(&1, 3)) == queue

    digest = api_data("/api/v1/news/digest", since: since)
    assert [%{"id" => id, "top" => top, "event_types" => [type]} = row] = digest["rows"]
    assert id == world.northwind.id
    # The agent's short name (§9's 20 characters) is the start of the whole
    # name the page has the room for.
    name = world.northwind.name
    assert String.starts_with?(name, String.trim_trailing(row["name"], "…"))

    assert rows(view, "#news-digest-table") == [
             [
               name,
               "#{row["count"]}",
               "#{top["title"]} #{top["tier"]} · #{time(top["at"])}",
               "#{EventTypeLabel.event_type(type)} · materiality #{row["materiality"]} machine-made"
             ]
           ]

    assert has_element?(view, "#news-digest-table a[href='/securities/#{id}']", name)

    assert %{"quiet" => 1, "hidden" => 1} = digest

    assert text(view, "[data-role='digest-left-out']") ==
             "1 security without news · 1 story of aggregators or themes hidden " <>
               "(no label or materiality below 2)"

    # The screen moves no agent's cursor.
    assert Repo.aggregate(DigestConsumer, :count) == 0

    german = conn |> german() |> open(address)

    for {page, story_column, sentence} <- [
          {view, "Newest from the best source",
           "„Newest from the best source“ is the newest story of the row's best tier; " <>
             "„Label“ sums up all its new stories, their highest materiality and their " <>
             "event types, so the two can name different stories."},
          {german, "Neueste der besten Quelle",
           "„Einordnung“ fasst alle neuen Meldungen der Zeile zusammen"}
        ] do
      assert page |> texts("#news-digest-table th") |> Enum.at(2) == story_column
      assert text(page, "#news-digest") =~ sentence
    end
  end

  defp queue_state(nil), do: "unassigned · no security of the universe named"

  defp queue_state(candidates),
    do: "ambiguous · candidates: " <> Enum.map_join(candidates, " · ", &name/1)

  defp name(id), do: Catalog.get_security!(id).name

  # User story (ADR-0056 §9, §10; UAT-13):
  # As the operator working the queue,
  # I want to assign an item to a security with „Assign“, two securities of
  # one name told apart in the picker,
  # so that the item reads in that security's stories, journaled as mine, and
  # never in those of its namesake.
  #
  # Acceptance criteria:
  # - Each queue row offers its candidates first, then the rest of the news
  #   universe; same-named securities read „‹name› · ‹ISIN›“, as every other
  #   picker tells them apart, a unique name stays bare.
  # - Submitting without a security writes nothing and says so.
  # - The write is news.assign's: the item leaves the queue, the page says
  #   where it went, and the journal records one news_item update under the
  #   UI actor.
  test "Assign files a queue item under the security picked, journaled", %{conn: conn} do
    world = news_world!()

    [{first, first_name}, {second, second_name}] =
      for n <- 1..2 do
        twin = watched!("Juniper Rail AG", "Juniper Rail")
        isin = isin("XY", n)
        {:ok, twin} = Catalog.update_security(Actor.owner_ui(), twin, %{isin: isin})
        {twin, "Juniper Rail AG · " <> isin}
      end

    view = open(conn, "/news")
    row = "#news-queue-table tr[data-item='#{world.ambiguous.id}']"

    assert choices(view, row) == [
             {"", "— choose a security —"},
             {"#{world.northwind.id}", "Northwind Harbour Logistics AG"},
             {"#{world.harbourline.id}", "Harbourline Shipping AG"},
             {"#{first.id}", first_name},
             {"#{second.id}", second_name}
           ]

    view |> form(row <> " form", %{"security_id" => ""}) |> render_submit()
    assert has_element?(view, row)
    assert text(view, "#news-assign-result") =~ "Choose a security first."
    assert Journal.list_entries(resource_type: "news_item") == []

    view |> form(row <> " form", %{"security_id" => world.harbourline.id}) |> render_submit()
    refute has_element?(view, row)
    assert text(view, "#news-assign-result") =~ "assigned to Harbourline Shipping AG"

    item = Repo.reload!(world.ambiguous)
    assert {item.assignment, item.security_id} == {:assigned, world.harbourline.id}

    assert [entry] = Journal.list_entries(resource_type: "news_item")
    assert {entry.actor_type, entry.resource_id} == {:owner_ui, "#{item.id}"}
  end

  # A row's choices, in order: each value with its words.
  defp choices(view, row) do
    for option <- view |> document() |> Floki.find(row <> " option") do
      [value] = Floki.attribute(option, "value")
      {value, text(option)}
    end
  end

  # User story (ADR-0056 §6, A3):
  # As the operator who decides whether a feed earns its keep,
  # I want the Feeds tab to show each feed with news.health's fields and its
  # state, and the Sources tab each rated domain with its tier and who set
  # it,
  # so that a dead or useless feed and a wrongly rated source are visible,
  # while registering and rating stay with the API and the agent.
  #
  # Acceptance criteria:
  # - Each feed news.registry lists has its row: URL, class, binding and
  #   language, and of news.health the last good fetch, the last error, the
  #   items of 24 hours and 30 days, the errors, the promoted ones and the
  #   yield as a percentage.
  # - Its state reads paused, stale, low yield (50 items of which none was
  #   kept), last fetch failed, or ok; the health line counts low yields too.
  # - Each source news.registry lists has its row: domain, tier and "by hand"
  #   or "default".
  # - Neither tab offers a control that writes.
  test "Feeds and Sources answer as news.health and news.registry do", %{conn: conn} do
    world = news_world!()
    fetched!(world.issuer, %{last_ok_at: now()})
    thematic = feed!(%{class: "thematic", category_id: category!().id, language: "de"})
    fetched!(thematic, %{last_ok_at: DateTime.add(now(), -25, :hour), last_error: "http_503"})
    feed!(%{class: "aggregator", enabled: false})
    useless = fetched!(feed!(%{class: "aggregator"}), %{last_ok_at: now()})
    for n <- 1..50, do: stored_item!(useless, %{title: "Item #{n}", domain: "wire.example.com"})

    for {domain, tier, set_by} <- [
          {"ir.news-page.example.com", "primary", :hand},
          {"wire.news-page.example.com", "secondary", :seed}
        ],
        do: {:ok, _} = Sources.put_source(Actor.owner_ui(), domain, tier, set_by: set_by)

    registry = api_data("/api/v1/news/registry")
    health = Map.new(api_data("/api/v1/news/health")["feeds"], &{&1["id"], &1})
    view = open(conn, "/news?tab=feeds")

    expected =
      for feed <- registry["feeds"], health = health[feed["id"]] do
        error = if health["last_error"], do: " last error: " <> health["last_error"], else: ""

        [
          feed["url"] <> error,
          feed["class"],
          binding_name(feed) <> " · " <> feed["language"],
          time(health["last_ok_at"]),
          "#{health["items_24h"]}",
          "#{health["err_24h"]}",
          "#{health["items_30d"]}",
          "#{health["promoted_30d"]}",
          percent(health["yield_30d"])
        ]
      end

    rows = rows(view, "#news-feeds-table")
    assert Enum.map(rows, &Enum.take(&1, 9)) == expected

    # The issuer's feed, the world's three aggregators, the thematic one, the
    # paused one and the one that is of no use.
    assert Enum.map(rows, &List.last/1) ==
             ["ok", "ok", "ok", "ok", "stale last fetch failed", "paused", "low yield"]

    assert text(view, "[data-role='news-health-low-yield']") == "1 with low yield"

    link = "#news-feeds-table a[href='/securities/#{world.northwind.id}']"
    assert text(view, link) == world.northwind.name

    sources = open(conn, "/news?tab=sources")

    assert rows(sources, "#news-sources-table") ==
             for(s <- registry["sources"], do: [s["domain"], s["tier"], set_by(s["set_by"])])

    assert Enum.map(registry["sources"], & &1["set_by"]) == ["hand", "seed"]

    for {page, region} <- [{view, "#news-feeds"}, {sources, "#news-sources"}] do
      refute has_element?(page, region <> " form"), region
      refute has_element?(page, region <> " button[phx-click]"), region
    end
  end

  defp fetched!(feed, attrs),
    do: feed |> Feed.health_changeset(Map.put(attrs, :last_fetch_at, now())) |> Repo.update!()

  defp now, do: DateTime.utc_now()

  defp binding_name(%{"security_id" => id}), do: name(id)
  defp binding_name(%{"category_id" => _id}), do: "Water"
  defp binding_name(_aggregator), do: "Universe"

  defp percent(nil), do: "—"
  defp percent(value), do: Format.percent(Decimal.new(value)) <> " %"

  defp set_by("hand"), do: "by hand"
  defp set_by("seed"), do: "default"

  # User story (ADR-0056 §9, ADR-0054 §4):
  # As the operator reading text a feed wrote,
  # I want an invisible character in a stored title spelled [U+XXXX], as the
  # companion spells it for the agent,
  # so that a hidden character can neither hide nor reorder what I read.
  #
  # Acceptance criteria:
  # - A queue title with a zero-width space reads „[U+200B]“ in its place.
  test "a stored title's invisible character is spelled", %{conn: conn} do
    aggregator_item!("Rates\u200Bunchanged again")

    assert conn |> open("/news") |> text("[data-role='queue-title']") ==
             "Rates[U+200B]unchanged again"
  end
end
