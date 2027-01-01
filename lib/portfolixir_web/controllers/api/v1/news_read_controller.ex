defmodule PortfolixirWeb.Api.V1.NewsReadController do
  @moduledoc """
  The news layer's reads (ADR-0056 §6, §9, §11, B4; Sprint 27, N7):

    * `GET /api/v1/news/stories` (`news.list`) — one page of rows of exactly
      one selector: `security_id` or `category_id` (the scope's stories),
      `cluster_id` (the story's items) or `assignment=unassigned|ambiguous`
      (the remainder, with candidates). `since` (by `scope_at`, B4, C3),
      `tier_min` (`primary`, `secondary`, `awareness`), `limit` (default 20,
      at most 100), `fields=slim|std` (`std` adds `url` and `note_ids`, and
      to a story row its `domain`, S28 N8; the link cut at 300 characters as
      the companion spells it, closing act AG2) and `cursor` (the `cursor` of a
      truncated page); a title is cut at 80 characters as the companion
      spells them (closing act, AG1). See
      `Portfolixir.News.Reads.list/2`. Story rows carry their active
      label's `materiality` and `event_type`; `min_materiality` (0 to 3,
      default 0) leaves out the aggregator and thematic stories below it
      (S28 N2).
    * `GET /api/v1/news/stories/:id` and `GET /api/v1/news/items/:id`
      (`news.get`) — one story or one item: the only reads with the excerpt
      and the link; a story adds its active `label`.
    * `GET /api/v1/news/health` (`news.health`) — `Portfolixir.News.health/1`
      at the server's clock; a feed's `yield_30d` is a decimal string (S28
      N2, A3); `unfiled` counts the assigned items in no story (ADR-0056
      F5).
    * `GET /api/v1/news/digest` (`news.digest`) — one row per security with
      something new since `since` (default 24 hours before now), or since
      a `consumer`'s confirmed position, which `ack_cursor` moves (S28 N3,
      §9; `Portfolixir.News.DigestCursor`); a consumer's truncated answer
      carries `next_page`, sent back as `page`, and only its last page the
      `cursor` (closing act, AT5): `view_id` (else the news universe),
      `min_materiality` (2) and `include_unlabeled` (`false`), acting on
      aggregator and thematic stories only (§7, S28 N2), `max_rows` (10, at
      most 40, C5; 12 before the closing act of Sprint 28, AG1). See `Portfolixir.News.Reads.digest/5`.
    * `GET /api/v1/news/registry` (`news.registry`, S28 N7's coverage) —
      every registered feed (`id`, `url`, `class`, `security_id` or
      `category_id`, `language`, `enabled`) by id, then every rated source
      (`domain`, `tier`, `set_by`) by domain: what the news page's Feeds and
      Quellen tabs show, read through the same
      `Portfolixir.News.registry/1`. `limit` (default 40, at most 100)
      counts feeds and sources together; a truncated page carries `cursor`.
      A link is cut at 300 characters as the companion spells it, as
      `news.get` cuts a story's.

  **Labels (S28 N2, §7):** the list, a story and the digest read one prompt
  version's active labels, `prompt_version` or else the newest
  (`Portfolixir.News.newest_prompt_version/0`), and name it; with no label
  every read answers as before, the digest's `unlabeled` counting the
  stories without one. `tone` is never a filter or a sort key: no read
  takes it.

  **Compact by §9's rule:** enums as their codes, times to the second in
  UTC, names at most 20 characters (a security's cut one adds its ticker,
  else its WKN, `Portfolixir.News.Reads.security_name/1`, #1356), a field
  without a value left out, and
  no link or excerpt in a list. **Closed:** a parameter a read does not take
  answers 422 naming it, never dropped in silence — `event_types` among
  them, which no read takes yet.
  Stored text is answered as stored (ADR-0054 §4); the companion spells
  what an operator cannot see.
  """
  use PortfolixirWeb, :controller

  alias Portfolixir.News
  alias Portfolixir.News.DigestCursor
  alias Portfolixir.News.Label
  alias Portfolixir.News.Reads
  alias PortfolixirWeb.Api.V1.DigestCursorKey
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.ListLimit
  alias PortfolixirWeb.Api.V1.SinceParam

  @selectors ~w(security_id category_id cluster_id assignment)
  # --- S28 N2 begin ---
  # The labels' parameters (§7, §9) of the list and the digest.
  @label_params ~w(min_materiality prompt_version)
  @digest_min_materiality 2
  # --- S28 N2 end ---
  @list_params @selectors ++ ~w(since tier_min limit fields cursor) ++ @label_params
  @list_default 20
  @list_max 100
  # Sprint 28 closing act, AG1: §9's at most 60 tokens a list row, measured
  # with every id, count and tier at its widest, leaves a title 80
  # characters as the companion spells them; the screens keep 160, and
  # news.get answers the title at 160.
  @list_title_max 80
  # Closing act, AG2: fields=std cuts a row's link at 300 characters as the
  # companion spells it, as news.get and the registry cut theirs (the whole
  # link stays stored), so 20 rows cannot answer 2,048 characters each.
  @list_url_max 300

  @tiers %{"primary" => :primary, "secondary" => :secondary, "awareness" => :awareness}
  @assignments %{"unassigned" => :unassigned, "ambiguous" => :ambiguous}
  @fields ~w(slim std)

  # --- S28 N3 begin ---
  # The digest's consumer cursor (§9).
  @cursor_params ~w(consumer ack_cursor page)
  # --- S28 N3 end ---
  @digest_params ~w(view_id since include_unlabeled max_rows) ++ @label_params ++ @cursor_params
  # Sprint 28 closing act, AG1: 10, so §9's 800 tokens hold with every id,
  # count and tier at its widest (12 held only while the ids were small).
  @digest_rows 10
  @digest_rows_max 40
  @day_seconds 24 * 60 * 60

  def index(conn, params) do
    with :ok <- closed(conn, @list_params),
         {:ok, selector} <- selector(params),
         {:ok, opts} <- list_opts(params),
         :ok <- stories_only(selector, params),
         {:ok, page} <- Reads.list(selector, opts) do
      std? = Map.get(params, "fields") == "std"

      data =
        compact(%{
          kind: page.kind,
          rows: Enum.map(page.rows, &row(page.kind, &1, std?)),
          limit: opts[:limit],
          truncated: page.truncated,
          cursor: encode_cursor(page.cursor),
          since: params["since"],
          as_of: time(opts[:as_of]),
          prompt_version: if(page.kind == :stories, do: opts[:prompt_version])
        })

      json(conn, %{data: data})
    else
      {:error, :not_found} -> not_found(conn)
      {:error, errors} -> refuse(conn, errors)
    end
  end

  def show_story(conn, %{"id" => id}) do
    with :ok <- closed(conn, ["prompt_version"]),
         {:ok, version} <- prompt_version(conn.query_params["prompt_version"]) do
      show(conn, id, &Reads.story(&1, version), &story_json/1)
    else
      {:error, errors} -> refuse(conn, errors)
    end
  end

  def show_item(conn, %{"id" => id}) do
    case closed(conn, []) do
      :ok -> show(conn, id, &Reads.item/1, &item_json/1)
      {:error, errors} -> refuse(conn, errors)
    end
  end

  def health(conn, _params) do
    case closed(conn, []) do
      :ok ->
        report = News.health(DateTime.utc_now())

        json(conn, %{
          data: %{
            as_of: time(report.as_of),
            feeds: Enum.map(report.feeds, &feed_health_json/1),
            day: Map.update!(report.day, :date, &Date.to_iso8601/1),
            unfiled: report.unfiled
          }
        })

      {:error, errors} ->
        refuse(conn, errors)
    end
  end

  def digest(conn, params) do
    with :ok <- closed(conn, @digest_params),
         {:ok, view_id} <- view_id(params["view_id"]),
         {:ok, consumer_name} <- consumer_params(params),
         {:ok, since} <- digest_since(params),
         {:ok, include_unlabeled} <- include_unlabeled(params["include_unlabeled"]),
         {:ok, max_rows} <- max_rows(params["max_rows"]),
         {:ok, min} <- min_materiality(params["min_materiality"], @digest_min_materiality),
         {:ok, version} <- prompt_version(params["prompt_version"]),
         as_of = Reads.as_of(),
         {:ok, security_ids} <- Reads.digest_securities(view_id),
         {:ok, consumer} <- consumer(consumer_name, params["ack_cursor"]),
         {:ok, paging} <- paging(consumer, params, as_of, version) do
      since = if consumer, do: consumer.position, else: since

      digest =
        Reads.digest(security_ids, since, include_unlabeled, max_rows,
          view: not is_nil(view_id),
          min_materiality: min,
          prompt_version: paging.prompt_version,
          labelled_since: consumer && consumer.position,
          after: paging.after,
          until: paging.until
        )

      data =
        compact(%{
          since: time(since),
          as_of: if(is_nil(consumer), do: time(as_of)),
          cursor: if(consumer && not digest.truncated, do: digest_cursor(consumer, paging)),
          next_page: if(consumer && digest.truncated, do: next_page(consumer, paging, digest)),
          restarted: if(paging.restarted, do: true),
          view_id: view_id,
          rows: Enum.map(digest.rows, &digest_row/1),
          categories: digest.categories && Enum.map(digest.categories, &digest_row/1),
          quiet: digest.quiet,
          hidden: digest.hidden,
          unlabeled: digest.unlabeled,
          prompt_version: paging.prompt_version,
          unassigned: digest.unassigned,
          ambiguous: digest.ambiguous,
          truncated: digest.truncated,
          more: digest.more
        })

      json(conn, %{data: data})
    else
      {:error, :not_found} -> not_found(conn)
      {:error, errors} -> refuse(conn, errors)
    end
  end

  defp show(conn, id, read, render) do
    with {:ok, id} <- id_or_not_found(id),
         {:ok, record} <- read.(id) do
      json(conn, %{data: render.(record)})
    else
      {:error, :not_found} -> not_found(conn)
      {:error, errors} -> refuse(conn, errors)
    end
  end

  # -- parameters -------------------------------------------------------------

  # A read's closed query: every key not taken is named (path parameters are
  # the route's, not the query's).
  # Every parameter a news read takes is one value: a list or a map
  # (`max_rows[]=5`) is refused naming it, never read as a string.
  defp closed(conn, allowed) do
    case Map.keys(conn.query_params) -- allowed do
      [] ->
        scalars(conn.query_params)

      unknown ->
        message =
          if allowed == [],
            do: "is unknown: this read takes no parameters",
            else: "is unknown: this read takes only #{Enum.join(allowed, ", ")}"

        {:error, Map.new(unknown, &{&1, [message]})}
    end
  end

  defp scalars(params) do
    case for({key, value} <- params, not is_binary(value), do: key) do
      [] -> :ok
      keys -> {:error, Map.new(keys, &{&1, ["must be a single value, not a list or a map"]})}
    end
  end

  defp selector(params) do
    case Enum.filter(@selectors, &present?(params[&1])) do
      [key] ->
        parse_selector(key, params[key])

      [] ->
        {:error,
         %{
           "security_id" => [
             "one of security_id, category_id, cluster_id or assignment is required"
           ]
         }}

      keys ->
        {:error,
         Map.new(keys, &{&1, ["only one of security_id, category_id, cluster_id or assignment"]})}
    end
  end

  defp parse_selector("assignment", value) do
    case Map.fetch(@assignments, value) do
      {:ok, assignment} -> {:ok, {:assignment, assignment}}
      :error -> {:error, %{"assignment" => ["must be unassigned or ambiguous"]}}
    end
  end

  defp parse_selector(key, value) do
    scope =
      case key do
        "security_id" -> :security
        "category_id" -> :category
        "cluster_id" -> :cluster
      end

    case IdParam.parse(value) do
      {:ok, id} -> {:ok, {scope, id}}
      :error -> {:error, %{key => ["is invalid"]}}
    end
  end

  defp list_opts(params) do
    with {:ok, since} <- since(params),
         {:ok, tier_min} <- tier_min(params["tier_min"]),
         {:ok, limit} <- limit(params),
         :ok <- fields(params["fields"]),
         {:ok, cursor} <- decode_cursor(params["cursor"]),
         {:ok, min} <- min_materiality(params["min_materiality"], 0),
         {:ok, version} <- prompt_version(params["prompt_version"]) do
      {:ok,
       [
         since: since,
         tier_min: tier_min,
         limit: limit,
         cursor: cursor,
         as_of: Reads.as_of(),
         min_materiality: min,
         prompt_version: version,
         title_max: @list_title_max
       ]}
    end
  end

  # --- S28 N2 begin ---
  # A label is a story's (§7), so min_materiality reads stories: on a
  # story's items or the remainder it is refused, never ignored.
  defp stories_only({scope, _id}, params) when scope in [:cluster, :assignment] do
    if present?(params["min_materiality"]),
      do: {:error, %{"min_materiality" => ["acts on stories: pass security_id or category_id"]}},
      else: :ok
  end

  defp stories_only(_selector, _params), do: :ok

  defp min_materiality(value, default) when value in [nil, ""], do: {:ok, default}

  defp min_materiality(value, _default) do
    case Integer.parse(value) do
      {min, ""} when min in 0..3 -> {:ok, min}
      _other -> {:error, %{"min_materiality" => ["must be 0, 1, 2 or 3"]}}
    end
  end

  # The read's prompt version: the one named, else the newest
  # (`Portfolixir.News.newest_prompt_version/0`), nil without labels.
  defp prompt_version(value) when value in [nil, ""], do: {:ok, News.newest_prompt_version()}

  defp prompt_version(value) do
    if Label.identifier?(value),
      do: {:ok, value},
      else:
        {:error,
         %{
           "prompt_version" => [
             "must be 1 to 64 letters, digits or . _ : / @ + -, starting with a letter or digit"
           ]
         }}
  end

  # --- S28 N2 end ---

  defp since(params) do
    case SinceParam.parse(params) do
      {:ok, nil} -> {:ok, nil}
      {:ok, %{cut: cut}} -> {:ok, DateTime.from_naive!(cut, "Etc/UTC")}
      {:error, :since} -> {:error, %{"since" => ["must be an ISO8601 datetime or date"]}}
    end
  end

  defp tier_min(value) when value in [nil, ""], do: {:ok, nil}

  defp tier_min(value) do
    case Map.fetch(@tiers, value) do
      {:ok, tier} -> {:ok, tier}
      :error -> {:error, %{"tier_min" => ["must be primary, secondary or awareness"]}}
    end
  end

  defp limit(params, default \\ @list_default) do
    case ListLimit.parse(params, default, @list_max) do
      {:ok, limit} -> {:ok, limit}
      {:error, :limit} -> {:error, %{"limit" => ["must be a positive integer"]}}
    end
  end

  defp fields(value) when value in [nil | @fields], do: :ok
  defp fields(_value), do: {:error, %{"fields" => ["must be slim or std"]}}

  defp decode_cursor(value) when value in [nil, ""], do: {:ok, nil}

  # `<scope_at>~<tier 0..2>~<publication>~<link key>~<id>` (Reads' order).
  defp decode_cursor(value) when is_binary(value) do
    with [instant, rank, published, link_key, id] <- String.split(value, "~"),
         {:ok, seen, 0} <- DateTime.from_iso8601(instant),
         {rank, ""} when rank in 0..2 <- Integer.parse(rank),
         {:ok, at, 0} <- DateTime.from_iso8601(published),
         true <- link_key =~ ~r/\A[0-9a-f]{32}\z/,
         {:ok, id} <- IdParam.parse(id) do
      {:ok, {seen, rank, at, link_key, id}}
    else
      _malformed -> {:error, %{"cursor" => ["is not a cursor this read answered"]}}
    end
  end

  defp decode_cursor(_value), do: {:error, %{"cursor" => ["is not a cursor this read answered"]}}

  defp encode_cursor(nil), do: nil

  defp encode_cursor({seen, rank, at, link_key, id}),
    do: Enum.join([DateTime.to_iso8601(seen), rank, DateTime.to_iso8601(at), link_key, id], "~")

  defp view_id(value) when value in [nil, ""], do: {:ok, nil}

  defp view_id(value) do
    case IdParam.parse(value) do
      {:ok, id} -> {:ok, id}
      :error -> {:error, %{"view_id" => ["is invalid"]}}
    end
  end

  defp digest_since(params) do
    case since(params) do
      {:ok, nil} -> {:ok, DateTime.add(DateTime.utc_now(), -@day_seconds, :second)}
      other -> other
    end
  end

  # --- S28 N3 begin ---
  # §9: `consumer or since`. With a consumer the server keeps its position,
  # so a `since` beside it would be a second start: refused, never read
  # past. `ack_cursor` confirms a consumer's cursor, so it needs one.
  defp consumer_params(%{"consumer" => name} = params) when name not in [nil, ""] do
    cond do
      not DigestCursor.name?(name) ->
        {:error,
         %{
           "consumer" => [
             "must be 1 to 64 letters, digits or . _ : / @ + -, starting with a letter or digit"
           ]
         }}

      present?(params["since"]) ->
        {:error,
         %{
           "since" => [
             "is not taken with consumer: the server reads from the consumer's position"
           ]
         }}

      present?(params["page"]) and present?(params["ack_cursor"]) ->
        {:error,
         %{
           "page" => [
             "continues an answer not yet confirmed: send ack_cursor with the call after " <>
               "the last page"
           ]
         }}

      true ->
        {:ok, name}
    end
  end

  defp consumer_params(params) do
    cond do
      present?(params["ack_cursor"]) ->
        {:error, %{"ack_cursor" => ["confirms a consumer's cursor: pass it with consumer"]}}

      present?(params["page"]) ->
        {:error, %{"page" => ["continues a consumer's answer: pass it with consumer"]}}

      true ->
        {:ok, nil}
    end
  end

  # Last of the digest's steps, so a refused parameter neither creates a
  # consumer nor confirms its cursor.
  defp consumer(nil, _ack_cursor), do: {:ok, nil}

  defp consumer(name, ack_cursor) do
    ack_cursor = if present?(ack_cursor), do: ack_cursor

    case News.digest_consumer(name, ack_cursor, DateTime.utc_now(), DigestCursorKey.key()) do
      {:ok, consumer} ->
        {:ok, consumer}

      {:error, :not_issued} ->
        {:error, %{"ack_cursor" => ["is not a cursor this server issued to consumer #{name}"]}}

      {:error, {:cap, cap}} ->
        {:error,
         %{
           "consumer" => [
             "is a new consumer, and the server keeps at most #{cap}: use one already stored"
           ]
         }}
    end
  end

  # --- S28 N3 end ---

  # --- closing act, AT5 begin ---
  # §9, at least once: a consumer's truncated answer is paged. Its pages
  # read until the first page's as_of, after the rows already answered and
  # by the labels of its prompt version unless the call names one, and
  # answer again what was written since (#1496, `Reads.digest/5`); only the
  # last carries the cursor, so a confirmation never passes a row an answer
  # left out. A page of a position the consumer has moved past since (another
  # run confirmed) starts again from the position, flagged.
  defp paging(consumer, %{"page" => page} = params, as_of, version)
       when not is_nil(consumer) and page not in [nil, ""] do
    with {:ok, %{position: position, until: until, keys: [rows, categories, mark]}} <-
           News.verify_digest_page(consumer, page, DigestCursorKey.page_key()),
         {:ok, rows} <- Reads.decode_page_key(rows),
         {:ok, categories} <- Reads.decode_page_key(categories) do
      if DateTime.compare(position, consumer.position) == :eq do
        named? = present?(params["prompt_version"])
        version = if named?, do: version, else: News.marked_prompt_version(mark)

        {:ok,
         %{
           until: until,
           after: {rows, categories},
           prompt_version: version,
           restarted: false
         }}
      else
        {:ok, %{first_page(as_of, version) | restarted: true}}
      end
    else
      _not_issued ->
        {:error, %{"page" => ["is not a page this server issued to consumer #{consumer.name}"]}}
    end
  end

  defp paging(_consumer, _params, as_of, version), do: {:ok, first_page(as_of, version)}

  defp first_page(as_of, version),
    do: %{until: as_of, after: {nil, nil}, prompt_version: version, restarted: false}

  defp digest_cursor(consumer, paging),
    do: News.issue_digest_cursor(consumer, paging.until, DigestCursorKey.key())

  defp next_page(consumer, paging, digest) do
    {rows, categories} = digest.page_keys

    News.issue_digest_page(
      consumer,
      paging.until,
      [
        Reads.encode_page_key(rows),
        Reads.encode_page_key(categories),
        News.prompt_version_mark(paging.prompt_version)
      ],
      DigestCursorKey.page_key()
    )
  end

  # --- closing act, AT5 end ---

  defp include_unlabeled(value) when value in [nil, "", "false", false], do: {:ok, false}
  defp include_unlabeled(value) when value in ["true", true], do: {:ok, true}

  defp include_unlabeled(_value),
    do: {:error, %{"include_unlabeled" => ["must be true or false"]}}

  defp max_rows(value) when value in [nil, ""], do: {:ok, @digest_rows}

  defp max_rows(value) do
    case Integer.parse(to_string(value)) do
      {rows, ""} when rows > 0 -> {:ok, min(rows, @digest_rows_max)}
      _other -> {:error, %{"max_rows" => ["must be a positive integer (at most 40 is used)"]}}
    end
  end

  defp present?(value), do: value not in [nil, ""]

  defp id_or_not_found(id) do
    case IdParam.parse(id) do
      {:ok, id} -> {:ok, id}
      :error -> {:error, :not_found}
    end
  end

  # --- S28 N7 begin ---
  # The registry (ADR-0056 §10, the coverage rule): the feeds and sources
  # the page's Feeds and Quellen tabs show, paged by limit and cursor.
  @registry_default 40
  @registry_url_max 300

  def registry(conn, params) do
    with :ok <- closed(conn, ~w(limit cursor)),
         {:ok, limit} <- limit(params, @registry_default),
         {:ok, after_key} <- registry_cursor(params["cursor"]) do
      page = News.registry(limit: limit, after: after_key)

      json(conn, %{
        data:
          compact(%{
            feeds: Enum.map(page.feeds, &registry_feed/1),
            sources: Enum.map(page.sources, &registry_source/1),
            limit: limit,
            truncated: page.truncated,
            cursor: encode_registry_cursor(page.cursor)
          })
      })
    else
      {:error, errors} -> refuse(conn, errors)
    end
  end

  # `feed~<id>` or `source~<domain>`, the last row's key.
  defp registry_cursor(value) when value in [nil, ""], do: {:ok, nil}

  defp registry_cursor("feed~" <> id) do
    case IdParam.parse(id) do
      {:ok, id} -> {:ok, {:feed, id}}
      :error -> registry_cursor(:malformed)
    end
  end

  defp registry_cursor("source~" <> domain) do
    if domain =~ ~r/\A[a-z0-9][a-z0-9.-]{0,252}\z/,
      do: {:ok, {:source, domain}},
      else: registry_cursor(:malformed)
  end

  defp registry_cursor(_malformed),
    do: {:error, %{"cursor" => ["is not a cursor this read answered"]}}

  defp encode_registry_cursor(nil), do: nil
  defp encode_registry_cursor({:feed, id}), do: "feed~#{id}"
  defp encode_registry_cursor({:source, domain}), do: "source~" <> domain

  defp registry_feed(feed) do
    compact(%{
      id: feed.id,
      url: Reads.clip_spelled(feed.url, @registry_url_max),
      class: feed.class,
      security_id: feed.security_id,
      category_id: feed.category_id,
      language: feed.language,
      enabled: feed.enabled
    })
  end

  defp registry_source(source),
    do: %{domain: source.domain, tier: source.tier, set_by: source.set_by}

  # --- S28 N7 end ---

  # -- answers ----------------------------------------------------------------

  defp row(:stories, story, std?) do
    slim =
      compact(%{
        id: story.id,
        title: story.title,
        tier: story.tier,
        at: time(story.at),
        count: story.count,
        materiality: story.materiality,
        event_type: story.event_type
      })

    # S28 N8: std adds the representative's domain beside its link.
    if std?,
      do:
        Map.merge(slim, %{
          url: list_url(story.url),
          domain: story.domain,
          note_ids: story.note_ids
        }),
      else: slim
  end

  defp row(:items, item, std?) do
    slim =
      compact(%{
        id: item.id,
        title: item.title,
        tier: item.tier,
        at: time(item.at),
        domain: item.domain,
        candidates: non_empty(item.candidates)
      })

    if std?, do: Map.merge(slim, %{url: list_url(item.url), note_ids: item.note_ids}), else: slim
  end

  defp list_url(url), do: Reads.clip_spelled(url, @list_url_max)

  defp digest_row(row), do: compact(%{row | top: %{row.top | at: time(row.top.at)}})

  defp story_json(story) do
    story
    |> Map.merge(%{
      kind: :story,
      published_at: time(story.published_at),
      first_seen_at: time(story.first_seen_at),
      members: Enum.map(story.members, &%{&1 | at: time(&1.at)})
    })
    |> compact()
  end

  defp item_json(item) do
    item
    |> Map.merge(%{
      kind: :item,
      published_at: time(item.published_at),
      first_seen_at: time(item.first_seen_at),
      candidates: non_empty(item.candidates)
    })
    |> compact()
  end

  defp feed_health_json(feed) do
    feed
    |> Map.put(:last_ok_at, time(feed.last_ok_at))
    |> Map.put(:retry_at, time(feed.retry_at))
    # --- S28 N2 begin ---
    # A3: the yield is a decimal string (ADR-0003), left out without items.
    |> Map.update!(:yield_30d, &(&1 && Decimal.to_string(&1, :normal)))
    # --- S28 N2 end ---
    |> compact()
  end

  defp time(nil), do: nil
  defp time(%DateTime{} = at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp non_empty([]), do: nil
  defp non_empty(list), do: list

  defp compact(map), do: map |> Enum.reject(fn {_key, value} -> is_nil(value) end) |> Map.new()

  defp refuse(conn, errors) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: errors})
  end

  defp not_found(conn) do
    conn
    |> put_status(:not_found)
    |> json(%{errors: %{detail: "not found"}})
  end
end
