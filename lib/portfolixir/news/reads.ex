defmodule Portfolixir.News.Reads do
  @moduledoc """
  The news layer's reads (ADR-0056 §9, §11, B4; Sprint 27, N7): a scope's
  stories, a story's items and the unassigned and ambiguous remainder, one
  story or item, and the digest. Compact by §9's rule: a list carries no
  link and no excerpt (only `story/2` and `item/1` do), names are short
  (`short_name/1`; a security's cut name adds its ticker or WKN,
  `security_name/1`), and a page is capped with a `truncated` flag and a
  cursor. Titles and excerpts are cut by the width the companion spells
  them in (`clip_spelled/2`, C5): 160 for a title in a list and in a story
  or item, 45 in the digest (100 before S28 N2, 50 before its closing act),
  600 for an excerpt; a caller may cut a list's titles shorter
  (`:title_max`, the API's 80: §9's 60 tokens a row). `news.get` holds §9's
  400 tokens on the companion's text, its link and members included: the
  link is cut at 300 characters as the companion spells them (the whole
  link stays stored; S28 N2 finding: a link of one letter and combining
  marks is one grapheme, so a grapheme cut handed it back whole), every
  domain at 40 (a member's at 28, closing act AG1), and the excerpt last, to what the rest of the answer leaves of the
  400 (`story/2`, `item/1`), every id counted at its widest so the cut does
  not move with the ids: a long answer gives up excerpt, never its source.

  ## Labels (S28 N2, §7)

  The list, a story and the digest read one prompt version's labels (the
  caller's `prompt_version`, which the controller defaults to
  `Portfolixir.News.Labels.newest_prompt_version/0`), and of it each
  story's active label (`Portfolixir.News.Labels.active/1`). A label sorts
  and filters only stories without an issuer or regulatory member
  (aggregator and thematic ones): `min_materiality` and `include_unlabeled`
  never hide a certain story. `tone` is read by `story/2` only, never as a
  filter or an order. Without labels every read answers as before
  (fail-open); only the digest's `unlabeled` counts the stories.

  ## What is new: `since` and `as_of` (B4)

  `since` compares an item's `scope_at` (C3, ADR-0056 amendment of
  2026-11-08), the server's time it entered its scope — its first sight,
  or the time of a later assignment by the re-match, a merge or a
  candidate left alone — never the feed's claim: a story is new when any
  of its members entered its scope strictly after `since`. `as_of/0` is the `since` a reader passes next, by
  `Portfolixir.DeltaCursor`'s rule (overlap, never loss): no later than the
  start of the oldest write still in flight, and earlier again by
  `fetch_lag_seconds/0`, because the fetcher stamps an item's
  `first_seen_at` and `scope_at` with the clock it read **before** its request (up to the
  fetch's 30-second deadline and the per-host pace wait before the write
  begins). A story re-delivered is the price; a story lost is not paid.

  ## Ordering and pages

  Stories come newest first by their newest member's `scope_at`; items by
  their `scope_at`. Rows that entered their scope in the same microsecond —
  one scheduler tick stamps every item it stores alike — come by tier
  (primary first), then by publication (the representative's, clamped;
  newest first), then by link (the MD5 of the canonical URL), and only then
  by id (closing act, ORD4): an aggregator's flood stored after an issuer's
  release in one tick cannot push it off the first page. A page is `limit`
  rows; when more matched, `truncated` is true and `cursor` (those five
  keys of the page's last row) continues it in the same order, without
  loss or repeat. The ids decide no story and no representative (B3).
  """

  import Ecto.Query

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Classifications.Category
  alias Portfolixir.DeltaCursor
  alias Portfolixir.Input.Text
  alias Portfolixir.Ledger.HeldSecurities
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Item
  alias Portfolixir.News.Label
  alias Portfolixir.News.Labels
  alias Portfolixir.News.Shapes
  alias Portfolixir.News.Universe
  alias Portfolixir.Repo

  @fetch_lag_seconds 120
  @short_name_max 20
  # #1356 (Sprint 30, A2): the ticker or WKN a cut security name carries.
  @name_tag_max 10
  @members_max 5
  # #1356 (Sprint 30, A2): the notes news.get names, the newest; more set
  # `note_ids_truncated`. Three, because the widest story (every domain at
  # 253, a link of 2,048, five members, the widest label and name) leaves
  # its excerpt one character already, and three ids at a bigint's 19
  # digits with the flag keep it ten tokens under the 400; five did not.
  @get_note_ids_max 3
  # S28 N2: a digest row's title is cut at 50 (it was 100 in Sprint 27), so
  # the row's materiality and event types fit §9's 800 tokens at the default
  # max_rows; the whole title is list's and get's. The closing act (AG1)
  # cut it at 45: measured with every id, count and tier at its widest, 50
  # left no margin.
  @digest_title_max 45
  # S28 N2 (§9): the digest's default threshold, and how many event types a
  # row names.
  @digest_min_materiality 2
  @digest_event_types 2
  @certain_classes ["issuer", "regulatory"]
  @tier_rank %{primary: 3, secondary: 2, awareness: 1}

  # ORD4: a page's order within one `scope_at` is the tier first (0 for
  # primary), then the publication, newest first, then the link's key (its
  # MD5, so a cursor stays short however long the link), and the id last.
  @tier_order %{primary: 0, secondary: 1, awareness: 2}
  @rank_sql "CASE ? WHEN 'primary' THEN 0 WHEN 'secondary' THEN 1 ELSE 2 END"

  @type tier :: :primary | :secondary | :awareness
  @type selector ::
          {:security, pos_integer()}
          | {:category, pos_integer()}
          | {:cluster, pos_integer()}
          | {:assignment, :unassigned | :ambiguous}
  @type cursor ::
          {DateTime.t(), 0..2, DateTime.t(), String.t(), pos_integer()}
  @type list_opts :: [
          since: DateTime.t() | nil,
          tier_min: tier() | nil,
          limit: pos_integer(),
          cursor: cursor() | nil,
          prompt_version: String.t() | nil,
          min_materiality: 0..3,
          title_max: pos_integer() | nil
        ]
  @type page :: %{
          kind: :stories | :items,
          rows: [map()],
          truncated: boolean(),
          cursor: cursor() | nil
        }

  @doc """
  How much earlier than `Portfolixir.DeltaCursor.as_of/0` the next `since`
  lies: the fetch's 30-second deadline and the pace wait before its write,
  with room to spare (see the moduledoc).
  """
  @spec fetch_lag_seconds() :: pos_integer()
  def fetch_lag_seconds, do: @fetch_lag_seconds

  @doc "The `since` a reader passes next; see the moduledoc."
  @spec as_of() :: DateTime.t()
  def as_of, do: DateTime.add(DeltaCursor.as_of(), -@fetch_lag_seconds, :second)

  @doc """
  A name of at most 20 characters (§9) as the companion spells them
  (`clip_spelled/2`): the name itself when it fits, else its first
  characters and an ellipsis. *Why spelled, not graphemes (Sprint 28, N1
  attack AT1):* a name of one letter and 254 combining marks is one
  grapheme and 255 characters on the wire, so a grapheme count would hand
  it whole to every read that names a security or a category.
  """
  @spec short_name(String.t()) :: String.t()
  def short_name(name) when is_binary(name), do: clip_spelled(name, @short_name_max)

  @doc """
  A security's name as a news answer gives it (#1356, Sprint 30 A2): its
  `short_name/1`, and when that cut the name, after a middle dot, its
  ticker, else its WKN, cut at 10 characters as the companion spells them.
  *Why:* two names that agree in their first 19 characters cut to the same
  short name ("Alder Creek Timber Fund" and "… Class B"), and only the ids
  told them apart; the ticker or WKN the operator knows them by does. A
  security with neither keeps the cut name, its id beside it. A name that
  fits is answered as it is, so most names cost nothing more.
  """
  @spec security_name(%{
          required(:name) => String.t(),
          optional(:ticker_symbol) => String.t() | nil,
          optional(:wkn) => String.t() | nil
        }) :: String.t()
  def security_name(%{name: name} = security) when is_binary(name) do
    short = short_name(name)
    tag = present(security[:ticker_symbol]) || present(security[:wkn])

    if short != name and is_binary(tag),
      do: short <> " · " <> clip_spelled(tag, @name_tag_max),
      else: short
  end

  defp present(value) when is_binary(value) and value != "", do: value
  defp present(_value), do: nil

  # --- closing act, Fix-2: the spelled width (AG1, C5) ----------------------

  @list_title_max 160
  @get_title_max 160
  @get_excerpt_max 600
  @get_url_max 300

  # --- closing act, AG1 rest: news.get's 400 tokens, link included ----------
  # §9's 400 tokens as characters of the companion's text (C5: four a
  # token), less what the controller adds around the answer Reads builds:
  # `{"data":…}`, `"kind":"story"` and the excerpt's quotes over its `null`,
  # and a margin (Sprint 28 closing act, AG1): 40 characters, so the widest
  # answer stays ten tokens under the budget, not on it.
  @get_chars 400 * 4
  @get_envelope 40
  @get_margin 40
  @domain_max 40
  # Sprint 28 closing act, AG1: a member's domain is cut at 28, so a story
  # of five members on the longest domains, every id, count and tier at its
  # widest, holds the 400 with its margin once its excerpt is gone; the
  # story's own domain keeps 40.
  @member_domain_max 28
  @widest_integer 9_223_372_036_854_775_807
  # --- end closing act, AG1 rest ---------------------------------------------

  @doc """
  `text` cut to at most `max` characters **as the companion spells it**
  (ADR-0056 amendment of 2026-11-08, C5; ADR-0054 §4): every code point
  counts one, an invisible one (`Portfolixir.Input.Text`) counts the
  length of its `[U+XXXX]` spelling, and one the JSON text escapes (`"`,
  `\\`, a control) the length of its escape. A cut ends in an ellipsis,
  inside the width. A grapheme count would read a run of tag characters as one
  character and a soft hyphen as none, and the agent would pay eight
  characters for each. Each code point is measured on its own, which
  spells a joiner or a selector that its neighbours would leave as it is:
  never less than the companion spells, so the width is a bound.
  """
  @spec clip_spelled(String.t() | nil, pos_integer()) :: String.t() | nil
  def clip_spelled(nil, _max), do: nil

  def clip_spelled(text, max) when is_binary(text) do
    widths = Enum.map(String.codepoints(text), &{&1, spelled_width(&1)})

    if Enum.sum_by(widths, &elem(&1, 1)) <= max do
      text
    else
      widths
      |> Enum.reduce_while({[], 0}, fn {point, width}, {kept, used} ->
        if used + width <= max - 1,
          do: {:cont, {[point | kept], used + width}},
          else: {:halt, {kept, used}}
      end)
      |> elem(0)
      |> Enum.reverse()
      |> Enum.join()
      |> Kernel.<>("…")
    end
  end

  # --- S28 N5 begin ---

  @doc """
  The width of `text` as the companion spells it, `clip_spelled/2`'s
  measure: every code point counts one, an invisible one the length of its
  `[U+XXXX]` spelling, one the JSON text escapes the length of its escape.
  """
  @spec spelled_width(String.t()) :: non_neg_integer()
  def spelled_width(text) when is_binary(text),
    do: text |> String.codepoints() |> Enum.sum_by(&point_width/1)

  defp point_width(point), do: point |> Text.escape_invisible() |> json_width()

  @doc """
  `text` cut to at most `max` characters as the companion spells them
  (`spelled_width/1`), **on a word boundary** (Sprint 28, N5: a headline
  pre-filled from a story's title, ADR-0044's amendment of 2026-11-06):
  the text itself when it fits; else its longest run of whole words, ended
  by an ellipsis inside the width; a first word too long for that is cut
  as `clip_spelled/2` cuts.
  """
  @spec clip_spelled_words(String.t(), pos_integer()) :: String.t()
  def clip_spelled_words(text, max) when is_binary(text) and is_integer(max) and max > 1 do
    if spelled_width(text) <= max do
      text
    else
      text
      |> String.codepoints()
      |> Enum.reduce_while({[], 0, nil}, fn point, {kept, used, cut} ->
        cut = if Shapes.space?(point) and kept != [], do: kept, else: cut
        width = point_width(point)

        if used + width <= max - 1,
          do: {:cont, {[point | kept], used + width, cut}},
          else: {:halt, {kept, used, cut}}
      end)
      |> word_cut(text, max)
    end
  end

  defp word_cut({_kept, _used, nil}, text, max), do: clip_spelled(text, max)

  defp word_cut({_kept, _used, cut}, text, max) do
    case cut |> Enum.reverse() |> Enum.join() |> String.trim_trailing() do
      "" -> clip_spelled(text, max)
      words -> words <> "…"
    end
  end

  # --- S28 N5 end ---

  # The characters `text` takes inside a JSON string: `"` and `\\` two, a
  # control its escape (closing act, AG1 rest). Counted in code points, as
  # the companion counts (N1 attack AT1): a grapheme count would join a
  # combining mark to the quote before it and count it as nothing.
  defp json_width(text), do: code_points(Jason.encode!(text)) - 2

  defp code_points(text), do: text |> String.codepoints() |> length()

  # The excerpt last (closing act, AG1 rest): cut to what the answer without
  # it leaves of `@get_chars`, measured as the companion spells the JSON,
  # and never past `@get_excerpt_max`. Every integer counts as the widest
  # id (a bigint's 19 digits) and every tier as the widest tier's name
  # (Sprint 28 closing act, AG1), so the cut does not move with them, and
  # times encoded with microseconds and the excerpt's own `null` count more
  # than the controller sends: the measure is a bound.
  defp fit_excerpt(answer, excerpt) do
    used = answer |> Map.put(:excerpt, nil) |> widest() |> spelled_json()
    room = @get_chars - @get_envelope - @get_margin - used
    Map.put(answer, :excerpt, clip_spelled(excerpt, room |> min(@get_excerpt_max) |> max(1)))
  end

  defp spelled_json(answer),
    do: answer |> Jason.encode!() |> Text.escape_invisible() |> code_points()

  defp widest(%DateTime{} = at), do: at
  defp widest(%{} = map), do: Map.new(map, fn {key, value} -> {key, widest(value)} end)
  defp widest(list) when is_list(list), do: Enum.map(list, &widest/1)
  defp widest(integer) when is_integer(integer), do: @widest_integer
  defp widest(tier) when is_map_key(@tier_rank, tier), do: :secondary
  defp widest(other), do: other

  # --- end closing act, Fix-2 -------------------------------------------------

  @doc "The tiers at or above `tier` (every stored tier for nil)."
  @spec tiers_from(tier() | nil) :: [tier()]
  def tiers_from(nil), do: Map.keys(@tier_rank)

  def tiers_from(tier) when is_map_key(@tier_rank, tier),
    do: for({t, rank} <- @tier_rank, rank >= @tier_rank[tier], do: t)

  # -- the list ---------------------------------------------------------------

  @doc """
  One page of `selector`'s rows (`news.list`):

    * `{:security, id}` / `{:category, id}` — the scope's stories, one row
      each: `id`, `title` (the representative's), `tier` (the story's best),
      `at` (the representative's clamped publication), `count`, `url` (the
      representative's link), `domain` (its domain, cut at 40 as spelled;
      S28 N8) and `note_ids` (every member's notes);
    * `{:cluster, id}` — the story's items;
    * `{:assignment, :unassigned | :ambiguous}` — the aggregator items no
      security, or several, claim; an ambiguous one with its `candidates`.

  An item row is `id`, `title`, `tier`, `at`, `domain` (cut at 40, AG2), `candidates`,
  `url` and `note_ids`. `{:error, :not_found}` when the security, category
  or story does not exist. Options: `since`, `tier_min`, `limit`, `cursor`,
  `title_max` (the width a title is cut to as spelled, 160 by default; the
  API passes 80, Sprint 28 closing act, AG1),
  and for a scope's stories `prompt_version` and `min_materiality` (S28 N2):
  a story row adds its active label's `materiality` and `event_type`, and a
  threshold above 0 keeps only the certain stories and those labelled at or
  above it.
  """
  @spec list(selector(), list_opts()) :: {:ok, page()} | {:error, :not_found}
  def list(selector, opts) do
    if exists?(selector), do: {:ok, page(selector, opts)}, else: {:error, :not_found}
  end

  defp exists?({:security, id}), do: Repo.exists?(from(s in Security, where: s.id == ^id))
  defp exists?({:category, id}), do: Repo.exists?(from(c in Category, where: c.id == ^id))
  defp exists?({:cluster, id}), do: Repo.exists?(from(c in Cluster, where: c.id == ^id))
  defp exists?({:assignment, _assignment}), do: true

  defp page({scope, id} = selector, opts) when scope in [:security, :category] do
    limit = Keyword.fetch!(opts, :limit)

    seen =
      from(i in Item,
        where: not is_nil(i.cluster_id),
        group_by: i.cluster_id,
        select: %{
          cluster_id: i.cluster_id,
          seen: max(i.scope_at),
          certain:
            fragment("bool_or(? = ANY(?))", i.class, type(^@certain_classes, {:array, :string}))
        }
      )
      |> where_scope(selector)

    rows =
      from(c in Cluster,
        join: s in subquery(seen),
        on: s.cluster_id == c.id,
        join: r in Item,
        on: r.id == c.representative_item_id,
        # S28 N2: the story's active label of the read's prompt version.
        left_join: l in subquery(Labels.active(opts[:prompt_version])),
        on: l.cluster_id == c.id,
        where: field(c, ^scope_field(scope)) == ^id,
        where: c.best_tier in ^tiers_from(opts[:tier_min]),
        order_by: [
          desc: s.seen,
          asc: fragment(@rank_sql, c.best_tier),
          desc: r.published_at,
          asc: fragment("md5(?)", r.canonical_url),
          desc: c.id
        ],
        limit: ^(limit + 1),
        select: %{
          id: c.id,
          title: r.title,
          tier: c.best_tier,
          at: r.published_at,
          count: c.member_count,
          url: r.canonical_url,
          # --- S28 N8 begin ---
          # The representative's domain, which `fields=std` answers beside
          # its link: the source the security's tab shows (§10).
          domain: r.domain,
          # --- S28 N8 end ---
          seen: s.seen,
          link_key: fragment("md5(?)", r.canonical_url),
          materiality: l.materiality,
          event_type: l.event_type
        }
      )
      |> min_materiality(Keyword.get(opts, :min_materiality, 0))
      |> since(opts[:since], dynamic([_c, s], s.seen))
      |> after_cursor(opts[:cursor], [
        dynamic([_c, s], s.seen),
        dynamic([c], fragment(@rank_sql, c.best_tier)),
        dynamic([_c, _s, r], r.published_at),
        dynamic([_c, _s, r], fragment("md5(?)", r.canonical_url)),
        dynamic([c], c.id)
      ])
      |> Repo.all()

    {rows, truncated} = Enum.split(rows, limit)

    rows =
      rows
      |> clip_titles(opts)
      |> Enum.map(&Map.update!(&1, :domain, fn d -> clip_spelled(d, @domain_max) end))
      |> put_story_notes()

    %{kind: :stories, rows: rows, truncated: truncated != [], cursor: cursor(rows, truncated)}
  end

  defp page(selector, opts) do
    limit = Keyword.fetch!(opts, :limit)

    rows =
      from(i in Item,
        where: i.tier in ^tiers_from(opts[:tier_min]),
        order_by: [
          desc: i.scope_at,
          asc: fragment(@rank_sql, i.tier),
          desc: i.published_at,
          asc: fragment("md5(?)", i.canonical_url),
          desc: i.id
        ],
        limit: ^(limit + 1),
        select: %{
          id: i.id,
          title: i.title,
          tier: i.tier,
          at: i.published_at,
          domain: i.domain,
          candidates: i.candidates,
          url: i.canonical_url,
          note_ids: i.note_ids,
          seen: i.scope_at,
          link_key: fragment("md5(?)", i.canonical_url)
        }
      )
      |> where_items(selector)
      |> since(opts[:since], dynamic([i], i.scope_at))
      |> after_cursor(opts[:cursor], [
        dynamic([i], i.scope_at),
        dynamic([i], fragment(@rank_sql, i.tier)),
        dynamic([i], i.published_at),
        dynamic([i], fragment("md5(?)", i.canonical_url)),
        dynamic([i], i.id)
      ])
      |> Repo.all()

    {rows, truncated} = Enum.split(rows, limit)

    # Closing act of Sprint 28, AG2: an item row's domain is cut at 40 as a
    # story row's is, so a 253-character domain does not cost a row 60
    # tokens on its own.
    rows =
      rows
      |> clip_titles(opts)
      |> Enum.map(&Map.update!(&1, :domain, fn d -> clip_spelled(d, @domain_max) end))

    %{kind: :items, rows: rows, truncated: truncated != [], cursor: cursor(rows, truncated)}
  end

  # --- S28 N2 begin ---
  # §7: a story with an issuer or regulatory member is certain, and no label
  # hides it; min_materiality acts on the others, aggregator and thematic
  # stories, and keeps those whose active label reaches it (an unlabeled one
  # has no materiality, so any threshold above 0 leaves it out).
  defp min_materiality(query, 0), do: query

  defp min_materiality(query, min) when min in 1..3,
    do: where(query, [_c, s, _r, l], s.certain or l.materiality >= ^min)

  # --- S28 N2 end ---

  defp clip_titles(rows, opts) do
    max = Keyword.get(opts, :title_max) || @list_title_max
    Enum.map(rows, &Map.update!(&1, :title, fn title -> clip_spelled(title, max) end))
  end

  defp scope_field(:security), do: :security_id
  defp scope_field(:category), do: :category_id

  # A story's items carry its security (or category), so the newest sight is
  # read from the scope's items only.
  defp where_scope(query, {scope, id}),
    do: where(query, [i], field(i, ^scope_field(scope)) == ^id)

  defp where_items(query, {:cluster, id}), do: where(query, [i], i.cluster_id == ^id)

  defp where_items(query, {:assignment, assignment}),
    do: where(query, [i], i.assignment == ^assignment)

  defp since(query, nil, _stamp), do: query

  defp since(query, %DateTime{} = since, stamp),
    do: where(query, ^dynamic(^stamp > type(^since, :utc_datetime_usec)))

  # The rows after the cursor in the order (scope_at desc, tier, publication
  # desc, link's key, id desc): `keys` are those five expressions.
  defp after_cursor(query, nil, _keys), do: query

  defp after_cursor(query, {seen, rank, at, link_key, after_id}, [s, t, p, l, i]) do
    last = dynamic(^i < ^after_id)
    by_link = dynamic(^l > ^link_key or (^l == ^link_key and ^last))

    by_at =
      dynamic(
        ^p < type(^at, :utc_datetime_usec) or
          (^p == type(^at, :utc_datetime_usec) and ^by_link)
      )

    by_rank = dynamic(^t > ^rank or (^t == ^rank and ^by_at))

    where(
      query,
      ^dynamic(
        ^s < type(^seen, :utc_datetime_usec) or
          (^s == type(^seen, :utc_datetime_usec) and ^by_rank)
      )
    )
  end

  defp cursor(_rows, []), do: nil

  defp cursor(rows, _more) do
    last = List.last(rows)
    {last.seen, @tier_order[last.tier], last.at, last.link_key, last.id}
  end

  defp put_story_notes([]), do: []

  defp put_story_notes(rows) do
    notes = story_notes(Enum.map(rows, & &1.id))
    Enum.map(rows, &Map.put(&1, :note_ids, Map.get(notes, &1.id, [])))
  end

  # Every note a story's members were promoted to (§8), ascending.
  defp story_notes(cluster_ids) do
    from(i in Item,
      where: i.cluster_id in ^cluster_ids and fragment("cardinality(?) > 0", i.note_ids),
      select: {i.cluster_id, i.note_ids}
    )
    |> Repo.all()
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {id, lists} -> {id, lists |> List.flatten() |> Enum.uniq() |> Enum.sort()} end)
  end

  # -- one story, one item ----------------------------------------------------

  @doc """
  One story (`news.get` with a `cluster_id`): its representative's title,
  link, domain, excerpt and clamped publication, the story's best tier, its
  language, its earliest first sight, its count, at most five members
  (`id`, `domain`, `tier`, `at`; the representative first, then by best
  tier, earliest publication, smallest link: a list's order, which chooses
  no representative, ADR-0056 F9), the notes of
  every member, its security or category (`id`, short `name`), and its
  active `label` of `prompt_version` (S28 N2; none for `nil`).
  """
  @spec story(pos_integer(), String.t() | nil) :: {:ok, map()} | {:error, :not_found}
  def story(cluster_id, prompt_version \\ nil) when is_integer(cluster_id) do
    case Repo.get(Cluster, cluster_id) do
      nil -> {:error, :not_found}
      cluster -> {:ok, story_of(cluster, prompt_version)}
    end
  end

  defp story_of(%Cluster{} = cluster, prompt_version) do
    representative = Repo.get!(Item, cluster.representative_item_id)

    members =
      from(i in Item,
        where: i.cluster_id == ^cluster.id,
        select: %{
          id: i.id,
          domain: i.domain,
          tier: i.tier,
          at: i.published_at,
          url: i.canonical_url
        }
      )
      |> Repo.all()
      |> Enum.sort_by(
        &{&1.id != representative.id, -@tier_rank[&1.tier], DateTime.to_unix(&1.at, :microsecond),
         &1.url}
      )
      |> Enum.take(@members_max)
      |> Enum.map(
        &(&1
          |> Map.delete(:url)
          |> Map.update!(:domain, fn d -> clip_spelled(d, @member_domain_max) end))
      )

    %{
      id: cluster.id,
      title: clip_spelled(representative.title, @get_title_max),
      url: clip_spelled(representative.canonical_url, @get_url_max),
      domain: clip_spelled(representative.domain, @domain_max),
      tier: cluster.best_tier,
      language: cluster.language,
      published_at: representative.published_at,
      first_seen_at: cluster.earliest_first_seen_at,
      count: cluster.member_count,
      members: members,
      security: named(Security, cluster.security_id),
      category: named(Category, cluster.category_id),
      label: cluster.id |> Labels.active_label(prompt_version) |> label_json()
    }
    |> put_note_ids(Map.get(story_notes([cluster.id]), cluster.id, []))
    |> fit_excerpt(representative.excerpt)
  end

  # --- S28 N2 begin ---
  # §9: news.get answers the story's active label as the proposal it is
  # (NFR-10: machine_generated, always true). The model and the prompt
  # version are left out (the version is the read's; both are in the
  # journal): news.get's 400 tokens hold the label, and the excerpt, cut
  # last, gives way to it.
  defp label_json(nil), do: nil

  defp label_json(label) do
    %{
      event_type: label.event_type,
      materiality: label.materiality,
      tone: label.tone,
      confidence: Decimal.to_string(label.confidence, :normal),
      thesis_note_id: label.thesis_note_id,
      clause_idx: label.clause_idx,
      machine_generated: true
    }
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Map.new()
  end

  # --- S28 N2 end ---

  @doc """
  One item (`news.get` with a `news_id`): its story, title, link, domain,
  tier, class, language, times, excerpt, assignment, candidates, status,
  notes, and its security or category (`id`, short `name`).
  """
  @spec item(pos_integer()) :: {:ok, map()} | {:error, :not_found}
  def item(item_id) when is_integer(item_id) do
    case Repo.get(Item, item_id) do
      nil ->
        {:error, :not_found}

      item ->
        {:ok,
         %{
           id: item.id,
           story_id: item.cluster_id,
           title: clip_spelled(item.title, @get_title_max),
           url: clip_spelled(item.canonical_url, @get_url_max),
           domain: clip_spelled(item.domain, @domain_max),
           tier: item.tier,
           class: item.class,
           language: item.language,
           published_at: item.published_at,
           first_seen_at: item.first_seen_at,
           assignment: item.assignment,
           candidates: item.candidates,
           status: item.status,
           security: named(Security, item.security_id),
           category: named(Category, item.category_id)
         }
         |> put_note_ids(item.note_ids)
         |> fit_excerpt(item.excerpt)}
    end
  end

  # The fields `security_name/1` reads.
  @named_security [:name, :ticker_symbol, :wkn]

  defp named(_schema, nil), do: nil

  defp named(Security, id) do
    case Repo.one(from(s in Security, where: s.id == ^id, select: map(s, @named_security))) do
      nil -> nil
      security -> %{id: id, name: security_name(security)}
    end
  end

  defp named(schema, id) do
    case Repo.one(from(r in schema, where: r.id == ^id, select: r.name)) do
      nil -> nil
      name -> %{id: id, name: short_name(name)}
    end
  end

  # At most `@get_note_ids_max` notes, the newest, ascending; more set
  # `note_ids_truncated` (#1356, Sprint 30 A2), so a story promoted to many
  # notes keeps news.get's 400 tokens and says that it left notes out.
  defp put_note_ids(answer, note_ids) when length(note_ids) > @get_note_ids_max do
    answer
    |> Map.put(:note_ids, note_ids |> Enum.sort() |> Enum.take(-@get_note_ids_max))
    |> Map.put(:note_ids_truncated, true)
  end

  defp put_note_ids(answer, note_ids), do: Map.put(answer, :note_ids, Enum.sort(note_ids))

  # -- the digest -------------------------------------------------------------

  @doc """
  The securities a digest reads (§9): with a `view_id`, those the view
  holds today (`Portfolixir.Ledger.HeldSecurities.in_view/1`: a position of
  any portfolio in the view's scope whose quantity summed over them is not
  zero, the rule a crash window's view universe reads too); without one, the news universe
  (`Portfolixir.News.Universe`: held, targeted or watched).
  `{:error, :not_found}` for a view that does not exist.
  """
  @spec digest_securities(pos_integer() | nil) :: {:ok, [pos_integer()]} | {:error, :not_found}
  def digest_securities(nil), do: {:ok, Enum.map(Universe.members(), & &1.id)}

  def digest_securities(view_id) when is_integer(view_id) do
    case HeldSecurities.in_view(view_id) do
      {:ok, held} -> {:ok, held}
      {:error, :view_not_found} -> {:error, :not_found}
    end
  end

  @doc """
  The digest (`news.digest`, §9, §11) of `security_ids` since `since` (a
  consumer's confirmed position is passed as `since`, S28 N3,
  `Portfolixir.News.DigestCursor`, and as `:labelled_since`):

    * `rows` — one per security with a story new since `since` (a member
      that entered its scope strictly after it, B4, C3): `id`, short `name`, `count` (its new
      stories), its labelled stories' highest `materiality` and
      `event_types` (at most two, the most material first; S28 N2) and
      `top` (`id`, `title`, `tier`, `at`): the best tier, then
      the newest publication, then the smallest link — never an id. Rows are
      ordered by their highest materiality from 3 down to 1 (a label orders
      them, §7), then a row of noise or without a label, each by its top
      story's tier and publication, then by security id (closing act,
      AT5: no longer by its link, so a page key holds a row's place). The top
      story's title is cut to 50 characters (an ellipsis marks the cut), so
      a row with its labels fits §9's budget whatever the feed wrote; the
      whole title is in `list/2` and `story/2`.
    * **A label's time counts for a consumer** (closing act, AT6): with
      `:labelled_since` a story whose label of `:prompt_version` was
      written or replaced after it is new as well, so a story hidden as
      unlabelled when the consumer confirmed reads once its label shows it
      (at least once, §9). *Why the write's time, not the creation's:* a
      label replaced in place from noise to material shows a hidden story
      just as a first label does. A stateless `since` keeps reading
      `scope_at` alone: its caller chooses the window.
    * **Which stories count** (§7): a story with an `issuer` or `regulatory`
      member always; a story of `aggregator` items only, and a `thematic`
      story, when its active label's materiality reaches `:min_materiality`
      (default 2), or without a label with `include_unlabeled: true` — both
      act on those two classes and never hide a primary story.
    * `categories` — with `include_unlabeled`, the thematic stories per
      category, rows of the same shape (a category is no security).
    * `hidden` (C5, ADR-0056 amendment of 2026-11-08) — the aggregator
      and thematic stories new since `since` that `:min_materiality` or
      `include_unlabeled: false` left out; `unlabeled` (S28 N2) — the new
      stories without a label of `:prompt_version`. A security whose only new stories
      are hidden is not quiet: news only from an aggregator must not read as
      the false calm §6 exists to prevent.
    * `quiet` — the securities without a row and without a hidden story;
      `unassigned` and `ambiguous`
      — the aggregator items that became so after `since` (`scope_at`) that
      no security, or several, claim.
    * **For a view** (`view: true`, closing act): a view holds securities,
      so `categories` and `unassigned` are left out (nil), `hidden` counts
      only the securities' stories, and `ambiguous` only the items naming
      one of them among their candidates.
    * `max_rows` caps `rows` and `categories` each; `truncated` and `more`
      (the rows left out) say so. `:after` (`{rows key, categories key}`,
      `nil` for none) reads on after the rows a page already answered, by
      their place in the order (closing act, AT5), and `page_keys` is the
      place of the last row of each this answer holds, for the next page
      (`encode_page_key/1`).
    * **A continued page reads the rows a write has moved, too** (#1496).
      The pages read live rows, so one that a newer story, a label, a
      rating or a merge lifts before a page's key is behind it, answered or
      not. With `:until` (the first page's `as_of/0`) the rows after the key
      are followed by every row with a story written since that page, in the
      order of their ids, which no write changes: nothing is lost, and a
      row may come more than once. A row whose stories all entered their scope after
      `:until` is not among them: the next read, from that position, holds
      it whole.
  """
  @spec digest([pos_integer()], DateTime.t(), boolean(), pos_integer(), keyword()) :: map()
  def digest(security_ids, %DateTime{} = since, include_unlabeled, max_rows, opts \\ [])
      when is_list(security_ids) and is_boolean(include_unlabeled) and is_integer(max_rows) do
    view? = Keyword.get(opts, :view, false)
    min = Keyword.get(opts, :min_materiality, @digest_min_materiality)

    new =
      security_ids
      |> new_stories(
        since,
        Keyword.get(opts, :prompt_version),
        Keyword.get(opts, :labelled_since)
      )
      |> Enum.reject(&(view? and is_nil(&1.security_id)))

    {stories, hidden} = Enum.split_with(new, &shown?(&1, min, include_unlabeled))

    {by_security, by_category} = Enum.split_with(stories, &(not is_nil(&1.security_id)))

    # C5: a security with only hidden stories has news; it is not quiet.
    with_news =
      (by_security ++ hidden)
      |> Enum.map(& &1.security_id)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    until = Keyword.get(opts, :until)
    {rows_after, categories_after} = Keyword.get(opts, :after, {nil, nil})

    rows =
      by_security |> digest_rows(:security_id, Security, until) |> page_of(rows_after, max_rows)

    categories =
      by_category
      |> digest_rows(:category_id, Category, until)
      |> page_of(categories_after, max_rows)

    more = rows.left + categories.left
    open = open_counts(since, if(view?, do: security_ids))

    %{
      rows: rows.shown,
      categories:
        if(not view? and (include_unlabeled or categories.shown != []), do: categories.shown),
      page_keys: {rows.key, categories.key},
      quiet: length(security_ids) - length(with_news),
      hidden: length(hidden),
      unlabeled: Enum.count(new, &is_nil(&1.materiality)),
      unassigned: if(not view?, do: Map.get(open, :unassigned, 0)),
      ambiguous: Map.get(open, :ambiguous, 0),
      truncated: more > 0,
      more: if(more > 0, do: more)
    }
  end

  # --- S28 N2 begin ---
  # §7, §14 item 7: an issuer's or a regulator's story is shown whatever its
  # label; an aggregator's or a thematic one when its active label reaches
  # min_materiality, or, without a label, with include_unlabeled.
  defp shown?(%{certain: true}, _min, _include_unlabeled), do: true
  defp shown?(%{materiality: nil}, _min, include_unlabeled), do: include_unlabeled
  defp shown?(%{materiality: materiality}, min, _include_unlabeled), do: materiality >= min

  # A label orders the rows (§7): the highest materiality from 3 down to 1
  # first; a row of noise (0) or without a label comes by its top story.
  defp materiality_rank(nil), do: 0
  defp materiality_rank(materiality), do: -materiality

  # A row's highest materiality and the event types of its labelled
  # stories, the most material first (then by name), at most
  # @digest_event_types of them: every story's would not fit §9's budget.
  defp row_labels(group) do
    labelled =
      group
      |> Enum.reject(&is_nil(&1.materiality))
      |> Enum.sort_by(&{-&1.materiality, Atom.to_string(&1.event_type)})

    case labelled do
      [] ->
        {nil, nil}

      [most | _] ->
        {most.materiality,
         labelled |> Enum.map(& &1.event_type) |> Enum.uniq() |> Enum.take(@digest_event_types)}
    end
  end

  # --- S28 N2 end ---

  # Every story of the securities and every category's story with a member
  # new since `since`, each marked `certain` when it has an issuer or
  # regulatory member, with its active label's materiality and event type
  # under `prompt_version` (S28 N2). With `labelled_since` (a consumer's
  # position, closing act AT6) a story whose label of `prompt_version` was
  # written or replaced after it is new too.
  defp new_stories(security_ids, since, prompt_version, labelled_since) do
    news =
      from(i in Item,
        where: not is_nil(i.cluster_id),
        where: i.security_id in ^security_ids or not is_nil(i.category_id),
        group_by: i.cluster_id,
        having: ^new_since(since, prompt_version, labelled_since),
        select: %{
          cluster_id: i.cluster_id,
          scope_at: max(i.scope_at),
          certain:
            fragment("bool_or(? = ANY(?))", i.class, type(^@certain_classes, {:array, :string}))
        }
      )

    from(c in Cluster,
      join: n in subquery(news),
      on: n.cluster_id == c.id,
      join: r in Item,
      on: r.id == c.representative_item_id,
      left_join: l in subquery(Labels.active(prompt_version)),
      on: l.cluster_id == c.id,
      select: %{
        certain: n.certain,
        materiality: l.materiality,
        event_type: l.event_type,
        security_id: c.security_id,
        category_id: c.category_id,
        id: c.id,
        title: r.title,
        tier: c.best_tier,
        at: r.published_at,
        url: r.canonical_url,
        scope_at: n.scope_at,
        # A story without a label has no label's time; GREATEST skips a NULL.
        written_at:
          type(fragment("GREATEST(?, ?)", c.updated_at, l.updated_at), :utc_datetime_usec)
      }
    )
    |> Repo.all()
  end

  defp new_since(since, prompt_version, labelled_since)
       when is_nil(prompt_version) or is_nil(labelled_since),
       do: dynamic([i], max(i.scope_at) > type(^since, :utc_datetime_usec))

  # The stories labelled since are read first (a HAVING takes no
  # subquery): the label writes since a consumer's last confirmation.
  defp new_since(since, prompt_version, %DateTime{} = labelled_since) do
    labelled =
      from(l in Label,
        where: l.prompt_version == ^prompt_version,
        where: l.updated_at > type(^labelled_since, :utc_datetime_usec),
        distinct: true,
        select: l.cluster_id
      )
      |> Repo.all()

    dynamic(
      [i],
      max(i.scope_at) > type(^since, :utc_datetime_usec) or
        i.cluster_id in type(^labelled, {:array, :integer})
    )
  end

  defp digest_rows([], _key, _schema, _until), do: []

  defp digest_rows(stories, key, schema, until) do
    grouped = Enum.group_by(stories, &Map.fetch!(&1, key))
    names = row_names(schema, Map.keys(grouped))

    grouped
    |> Enum.map(fn {id, group} ->
      top = Enum.min_by(group, &top_key/1)
      {materiality, event_types} = row_labels(group)

      %{
        id: id,
        name: Map.get(names, id, ""),
        count: length(group),
        materiality: materiality,
        event_types: event_types,
        top: %{
          id: top.id,
          title: clip_spelled(top.title, @digest_title_max),
          tier: top.tier,
          at: top.at
        },
        key: row_key(materiality, top, id),
        changed: changed?(group, until)
      }
    end)
    |> Enum.sort_by(& &1.key)
  end

  # A row's name: a security's as `security_name/1` gives it (#1356), a
  # category's short.
  defp row_names(Security, ids) do
    from(s in Security, where: s.id in ^ids, select: {s.id, map(s, @named_security)})
    |> Repo.all()
    |> Map.new(fn {id, security} -> {id, security_name(security)} end)
  end

  defp row_names(schema, ids) do
    from(r in schema, where: r.id in ^ids, select: {r.id, r.name})
    |> Repo.all()
    |> Map.new(fn {id, name} -> {id, short_name(name)} end)
  end

  # --- closing act, AT5 begin ---
  # A row's place (§9, AT5): its highest materiality, its top story's tier
  # and publication, then the security's (or category's) id — every part a
  # number, so a page key carries it whole and a later page continues after
  # it (`:after`). The top story's link no longer orders rows: it would not
  # fit a page key, and the id after it was already the last tie-break.
  defp row_key(materiality, top, id) do
    {tier, published, _url} = top_key(top)
    {materiality_rank(materiality), tier, published, id}
  end

  # A page of `rows`, its key, and how many it leaves (#1496): the rows
  # after `key` in their order, then the changed ones at or before it by id.
  # A page that reached those reads on from the last one's id alone
  # (`{:changed, id}`): every row no write had touched by then has kept its
  # place, so an earlier page answered it.
  defp page_of(rows, key, max_rows) do
    {ahead, changed} = ahead(rows, key)
    {shown, left} = Enum.split(ahead ++ changed, max_rows)

    %{
      shown: Enum.map(shown, &Map.drop(&1, [:key, :changed])),
      left: length(left),
      key: last_key(List.last(shown), length(shown) > length(ahead), key)
    }
  end

  defp ahead(rows, nil), do: {rows, []}

  defp ahead(rows, {:changed, id}),
    do: {[], rows |> changed() |> Enum.filter(&(&1.id > id))}

  defp ahead(rows, key) do
    {ahead, passed} = Enum.split_with(rows, &(&1.key > key))
    {ahead, changed(passed)}
  end

  defp changed(rows), do: rows |> Enum.filter(& &1.changed) |> Enum.sort_by(& &1.id)

  defp last_key(nil, _changed?, previous), do: previous
  defp last_key(row, true, _previous), do: {:changed, row.id}
  defp last_key(row, false, _previous), do: row.key

  # Whether a write since the read's first page touched a row that page
  # already read. `until` lies `@fetch_lag_seconds` before the instant that
  # bounds the writes in flight then (`as_of/0`); a story and a label are
  # stamped inside their own transaction, so that instant is their bound.
  defp changed?(_group, nil), do: false

  defp changed?(group, until) do
    first_page = DateTime.add(until, @fetch_lag_seconds, :second)

    Enum.any?(group, &DateTime.after?(&1.written_at, first_page)) and
      Enum.any?(group, &(not DateTime.after?(&1.scope_at, until)))
  end

  @doc """
  A page key as text (`nil` as `-`): `<materiality 0..3>.<tier
  1..3>.<publication µs>.<id>`, the parts `digest/5`'s `:after` compares, or
  `c.<id>` among the changed rows.
  """
  @spec encode_page_key(tuple() | nil) :: String.t()
  def encode_page_key(nil), do: "-"
  def encode_page_key({:changed, id}), do: "c.#{id}"

  def encode_page_key({rank, tier, published, id}),
    do: Enum.join([-rank, -tier, -published, id], ".")

  @doc "The page key `encode_page_key/1` wrote, or `:error`."
  @spec decode_page_key(String.t()) :: {:ok, tuple() | nil} | :error
  def decode_page_key("-"), do: {:ok, nil}

  def decode_page_key(text) when is_binary(text) do
    place = ~r/\A(?:c|([0-3])\.([1-3])\.(-?[0-9]{1,19}))\.([1-9][0-9]{0,18})\z/

    case Regex.run(place, text) do
      [_, "", "", "", id] ->
        {:ok, {:changed, String.to_integer(id)}}

      [_, rank, tier, published, id] ->
        {:ok,
         {-String.to_integer(rank), -String.to_integer(tier), -String.to_integer(published),
          String.to_integer(id)}}

      nil ->
        :error
    end
  end

  # --- closing act, AT5 end ---

  # The best tier, then the newest publication, then the smallest link.
  defp top_key(story),
    do: {-@tier_rank[story.tier], -DateTime.to_unix(story.at, :microsecond), story.url}

  # Without a view, every unassigned and ambiguous aggregator item; for a
  # view, the ambiguous ones naming one of its securities.
  defp open_counts(since, nil) do
    from(i in Item,
      where: i.class == :aggregator and i.assignment in [:unassigned, :ambiguous],
      where: i.scope_at > type(^since, :utc_datetime_usec),
      group_by: i.assignment,
      select: {i.assignment, count(i.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  defp open_counts(since, security_ids) do
    ambiguous =
      from(i in Item,
        where: i.class == :aggregator and i.assignment == :ambiguous,
        where: i.scope_at > type(^since, :utc_datetime_usec),
        where: fragment("? && ?", i.candidates, type(^security_ids, {:array, :integer}))
      )
      |> Repo.aggregate(:count)

    %{ambiguous: ambiguous}
  end
end
