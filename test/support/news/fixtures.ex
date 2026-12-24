defmodule Portfolixir.NewsFixtures do
  @moduledoc """
  Synthetic news feeds for the fetcher's, the ingest's and the scheduler's
  tests (Sprint 27, N3): a feed row written past the context (the context's
  registration write is N8's), and RSS 2.0 bodies built from plain maps.
  Every host is a synthetic name the test resolver answers for.
  """

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Knowledge
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Feed
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Sources
  alias Portfolixir.News.Stories
  alias Portfolixir.Repo
  alias Portfolixir.WorldFixtures

  @doc "A security to bind an issuer or regulatory feed to."
  def security!(name \\ "Northwind Harbour Logistics AG"),
    do: WorldFixtures.create_security!(name: name, ticker: nil, asset_class: "equity")

  @doc "A category to bind a thematic feed to."
  def category! do
    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{
        name: "Themes #{System.unique_integer([:positive])}"
      })

    {:ok, category} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Water"
      })

    category
  end

  @doc """
  A feed. Feeds are journal-armed (B7) and their registering writer is a
  later story's, so this names an actor for the guard and inserts the row, in
  one transaction: outside the sandbox the actor lasts no longer.
  """
  def feed!(attrs) do
    attrs =
      Map.merge(
        %{
          url: "https://newsroom.example.com/feed-#{System.unique_integer([:positive])}.xml",
          language: "en"
        },
        attrs
      )

    {:ok, feed} =
      Repo.transaction(fn ->
        Repo.query!(
          "SELECT set_config('portfolixir.journal_actor', 'synthetic-fetcher-test', true)"
        )

        %Feed{} |> Feed.changeset(attrs) |> Repo.insert!()
      end)

    feed
  end

  @doc "A watched security `name`, matched by the one alias `token` in any case."
  def watched!(name, token) do
    {:ok, security} =
      Catalog.update_security(Actor.owner_ui(), security!(name), %{
        news_watch: true,
        news_aliases: [%{token: token, context: [], case: "insensitive"}]
      })

    security
  end

  @doc """
  A security `name` held in `world` (`Portfolixir.WorldFixtures.base_world/1`);
  with `token`, matched by that one alias in any case.
  """
  def held!(world, name, token \\ nil) do
    security = security!(name)
    WorldFixtures.buy!(world, security, quantity: "1", price: "10")

    if token do
      {:ok, security} =
        Catalog.update_security(Actor.owner_ui(), security, %{
          news_aliases: [%{token: token, context: [], case: "insensitive"}]
        })

      security
    else
      security
    end
  end

  @doc "A feed of the issuer `security`; `attrs` hold any other field of it."
  def issuer_feed!(security \\ security!(), attrs \\ %{}),
    do: feed!(Map.merge(%{class: "issuer", security_id: security.id}, attrs))

  @doc "The time `hours` before `now`; a part of an hour counts."
  def hours_ago(now, hours), do: DateTime.add(now, -round(hours * 3600), :second)

  @doc """
  The item `title` of a new aggregator feed, stored through the ingest at
  `at`, which files it with the securities it matches.
  """
  def aggregator_item!(title, at \\ DateTime.utc_now()) do
    n = System.unique_integer([:positive])
    feed = feed!(%{class: "aggregator", url: "https://search.example.com/rss-#{n}"})
    link = "https://search.example.com/r?u=#{n}"
    item = %Parsed{title: title, link: link, source_domain: "wire.example.com"}
    {:ok, %{stored: 1}} = Ingest.ingest(feed, [item], at)
    Repo.get_by!(Item, canonical_url: link)
  end

  @doc """
  An item of `feed` past the ingest: no matcher and no story sees it. `attrs`
  hold its `:title` and `:domain` and any other field of the item; without
  them it is filed where the feed is bound, first seen now, under a link of
  its own.
  """
  def stored_item!(%Feed{} = feed, %{title: title, domain: domain} = attrs) do
    link = attrs[:canonical_url] || "https://#{domain}/r-#{System.unique_integer([:positive])}"
    bound? = feed.security_id != nil or feed.category_id != nil

    fields = %{
      feed_id: feed.id,
      class: feed.class,
      security_id: feed.security_id,
      category_id: feed.category_id,
      assignment: if(bound?, do: :assigned, else: :unassigned),
      first_seen_at: DateTime.utc_now(),
      canonical_url: link,
      tier: Sources.tier_for(domain, feed.class),
      language: feed.language,
      content_hash: :sha256 |> :crypto.hash(link) |> Base.encode16(case: :lower)
    }

    %Item{}
    |> Item.changeset(title |> Stories.title_keys() |> Map.merge(fields) |> Map.merge(attrs))
    |> Repo.insert!()
  end

  @doc "The id of the story that holds the item stored under `url`."
  def story_of!(url), do: Repo.get_by!(Item, canonical_url: url).cluster_id

  @doc """
  Answers the news fetcher's requests with `plug` for this test and the
  processes it starts (`Portfolixir.News.NoNetwork`). A process the test
  did not start, such as a supervised scheduler, needs
  `Req.Test.allow(Portfolixir.News.Fetcher, self(), pid)`.
  """
  def serve(plug), do: Req.Test.stub(Portfolixir.News.Fetcher, plug)

  @doc """
  An RSS 2.0 body with one `<item>` per map (`:title`, `:link`,
  `:description`, `:pub`, `:source`).
  """
  def rss(items) do
    """
    <?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0"><channel><title>Synthetic</title><link>https://wire.example.com/</link>
    <description>synthetic</description>
    #{Enum.map_join(items, "\n", &rss_item/1)}
    </channel></rss>
    """
  end

  defp rss_item(item) do
    [
      "<item>",
      tag("title", item[:title]),
      tag("link", item[:link]),
      tag("description", item[:description]),
      item[:pub] && tag("pubDate", Calendar.strftime(item[:pub], "%a, %d %b %Y %H:%M:%S GMT")),
      item[:source] && ~s(<source url="#{item[:source]}">Source</source>),
      "</item>"
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join()
  end

  defp tag(_name, nil), do: nil
  defp tag(name, value), do: "<#{name}>#{value}</#{name}>"

  # --- S28 N1 begin ---

  @doc """
  A story of `security`: one item of a new issuer feed of it, stored through
  the ingest at `at` (default now), answered as its
  `Portfolixir.News.Cluster`. Options: `:title`, `:link`, `:excerpt`, `:at`,
  `:feed` (an existing feed of the security instead of a new one).
  """
  def story!(security, opts \\ []) do
    n = System.unique_integer([:positive])

    feed =
      Keyword.get_lazy(opts, :feed, fn -> issuer_feed!(security) end)

    link = Keyword.get(opts, :link, "https://ir.example.com/release-#{n}")

    item = %Parsed{
      title: Keyword.get(opts, :title, "Northwind Harbour release #{n}"),
      link: link,
      excerpt: Keyword.get(opts, :excerpt)
    }

    at = Keyword.get_lazy(opts, :at, fn -> DateTime.utc_now() end)
    {:ok, %{stored: 1}} = Ingest.ingest(feed, [item], at)
    %Item{cluster_id: cluster_id} = Repo.get_by!(Item, canonical_url: link, feed_id: feed.id)
    Repo.get!(Cluster, cluster_id)
  end

  # --- S28 N1 end ---

  # --- S28 N2 begin ---

  @doc """
  The body of a label of `story` as a labeller sends it, every field in its
  range; `attrs` replace or add fields, by their names as text.
  """
  def label_body(story, attrs \\ %{}) do
    Map.merge(
      %{
        "cluster_id" => story.id,
        "model" => "synthetic-model-1",
        "prompt_version" => "v1",
        "event_type" => "earnings",
        "materiality" => 2,
        "tone" => 1,
        "confidence" => "0.85"
      },
      attrs
    )
  end

  @doc """
  A label of the story `cluster_id`, written through the one write
  (`Portfolixir.News.put_label/2`) under a labeller's token: model
  `synthetic-model-1`, prompt version `v1`, event type `earnings`,
  materiality 2, tone 0 and confidence `"0.8"` unless `opts` names
  others (as keyword keys of §7's fields). Answers the stored label.
  """
  def label!(cluster_id, opts \\ []) do
    fields =
      Map.new([tone: 0, confidence: "0.8"] ++ opts, fn {key, value} -> {"#{key}", value} end)

    body = label_body(%{id: cluster_id}, fields)
    {:ok, _written, label} = News.put_label(Actor.api_token_rw("labeller"), body)
    label
  end

  # --- S28 N2 end ---

  @doc """
  A thesis of `security`, intact, whose invalidation condition is `condition`:
  its clauses are what a label's `clause_idx` numbers. `opts` hold any other
  field of the entry (`:supersedes_id`).
  """
  def thesis!(security, condition, opts \\ []) do
    {:ok, note} =
      Knowledge.append_note(
        Actor.owner_ui(),
        Enum.into(opts, %{
          security_id: security.id,
          author: :operator,
          kind: :thesis,
          body: "Synthetic thesis",
          source_quality: :primary,
          as_of: Date.utc_today(),
          invalidation_condition: condition
        })
      )

    note
  end

  # --- S28 N7 begin ---

  @doc """
  A small news world on `security` for the walks that read the news page
  (the privacy backstop and the browser's leak walk, S28 N7): the security
  watched, an issuer story of it, labelled, an aggregator item no security
  claims, and a source rated by hand. Every host is synthetic.
  """
  def page_world!(security) do
    {:ok, _watched} =
      Catalog.update_security(Actor.owner_ui(), security, %{news_watch: true})

    story = story!(security, title: "Synthetic release of the walked security")
    label!(story.id, [])

    aggregator = feed!(%{class: "aggregator", url: "https://search.example.com/rss-walk"})

    item = %Parsed{
      title: "Synthetic market wrap naming no company",
      link: "https://search.example.com/r?u=walk",
      source_domain: "wire.example.com"
    }

    {:ok, %{stored: 1}} = Ingest.ingest(aggregator, [item], DateTime.utc_now())

    {:ok, _source} =
      Sources.put_source(Actor.owner_ui(), "ir.example.com", "primary")

    :ok
  end

  # --- S28 N7 end ---

  # --- S28 N9 begin ---

  @doc """
  A story of `security` kept in its research log three days ago, so the
  security's chart draws a note pin (S28 N9) for the walks that read it
  (the privacy backstop and the browser's leak walk): a close on that day
  (the security's latest close repeated, or `"100"` without one) keeps the
  pin inside the chart's window, and the note is written through the one
  write a story becomes a note by (`Portfolixir.News.append_note_from_story/3`),
  its headline the story's title. Answers the note.
  """
  def chart_note!(security) do
    day = Date.add(Clock.today(), -3)

    case Quotes.latest(security.id) do
      %{date: date} = latest when is_struct(date, Date) ->
        if Date.compare(date, day) == :lt, do: close_on!(security, day, latest.close)

      _none ->
        close_on!(security, day, "100")
    end

    story =
      story!(security,
        title: "Synthetic contract win kept in the research log",
        at: DateTime.new!(day, ~T[12:00:00.000000], "Etc/UTC")
      )

    label!(story.id, event_type: "product", tone: 1, materiality: 2)

    {:ok, note} =
      News.append_note_from_story(
        Actor.owner_ui(),
        %{"security_id" => security.id, "author" => "operator", "body" => "Synthetic finding."},
        story.id
      )

    note
  end

  defp close_on!(security, day, close) do
    {:ok, _quotes} =
      Quotes.upsert_many(security.id, [%{date: day, close: close, source: "manual"}])
  end

  # --- S28 N9 end ---
end

defmodule Portfolixir.News.NoNetwork do
  @moduledoc """
  The news fetcher's adapter in the test configuration, the one plug the
  fetcher merges (closing act, SEC1: no caller hands it request options).
  A test answers its fetches with `Portfolixir.NewsFixtures.serve/1`, a
  `Req.Test` stub owned by the test and seen by the tasks it starts; every
  request no test stubbed answers as a refused connection, through Req's
  plug path, so no fetch in the suite opens a socket.
  """
  @behaviour Plug

  @stub Portfolixir.News.Fetcher

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    case stub() do
      nil -> Req.Test.transport_error(conn, :econnrefused)
      fun when is_function(fun, 1) -> fun.(conn)
      fun when is_function(fun, 2) -> fun.(conn, [])
      module when is_atom(module) -> module.call(conn, module.init([]))
      {module, opts} -> module.call(conn, module.init(opts))
    end
  end

  defp stub do
    Req.Test.__fetch_plug__(@stub)
  rescue
    RuntimeError -> nil
  end
end
