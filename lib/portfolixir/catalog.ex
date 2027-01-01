defmodule Portfolixir.Catalog do
  @moduledoc "Security master data and online search integration."

  import Ecto.Query
  require Logger

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Catalog.IdentifierAlias
  alias Portfolixir.Catalog.IdentifierAliases
  alias Portfolixir.Catalog.LogoDiscovery
  alias Portfolixir.Catalog.LogoFetch
  alias Portfolixir.Catalog.LogoLookup
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.Catalog.QuoteEnrichment
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.Catalog.SecurityFields.Field
  alias Portfolixir.Catalog.SecuritySearch.SearchResult
  alias Portfolixir.Catalog.SecurityWithMetrics
  alias Portfolixir.DeltaCursor
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Ledger.HeldSecurities
  alias Portfolixir.Lifecycle.Delete
  alias Portfolixir.News
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Repo

  @doc """
  Lists securities with optional :query, :filters and :sort. Unknown keys or
  invalid operators are silently dropped (with a Logger warning).

  Options:
    * `:query` – substring match on name/ticker/isin/wkn (case-insensitive)
    * `:filters` – list of `{field_key, op, value}` tuples
    * `:sort` – `{field_key, :asc | :desc}`, default `{:name, :asc}`
    * `:limit` – cap the number of rows returned (for pagination)
    * `:offset` – skip this many rows (for pagination)
    * `:delta` – a `Portfolixir.DeltaCursor` cursor: the rows changed after
      it, oldest change first, replacing `:sort` (the API's paged delta
      read, K17)
    * `:is_benchmark` – `true` lists only the benchmark securities
      (ADR-0046 §1), `false` leaves them out; absent lists both
    * `:is_retired` – `true` lists only the retired securities, `false`
      leaves them out; absent lists both
  """
  def list_securities(opts \\ []) when is_list(opts) do
    sort = opts[:sort] || {:name, :asc}

    Security
    |> from(as: :security)
    |> apply_query(opts[:query])
    |> apply_filters(opts[:filters] || [])
    |> apply_holding_status(opts[:holding_status])
    |> apply_is_benchmark(opts[:is_benchmark])
    |> apply_is_retired(opts[:is_retired])
    |> apply_logo_status(opts[:logo_status])
    |> apply_updated_since(opts[:updated_since])
    |> apply_currencies(opts[:currencies])
    |> apply_sort_or_delta(db_sort_or_default(sort), opts[:delta])
    |> apply_limit(opts[:limit])
    |> apply_offset(opts[:offset])
    |> Repo.all()
  end

  # #717: the currency chips compose OR within their family, which a list of
  # `currency_code:eq` filters cannot express (filters AND together).
  defp apply_currencies(query, nil), do: query
  defp apply_currencies(query, []), do: query

  defp apply_currencies(query, currencies) when is_list(currencies),
    do: from(s in query, where: s.currency_code in ^currencies)

  @doc "The distinct currencies the catalog uses, sorted (#717 chip family)."
  def currencies_in_use do
    Repo.all(
      from(s in Security, distinct: true, select: s.currency_code, order_by: s.currency_code)
    )
  end

  @doc """
  The distinct EFFECTIVE asset classes in use, in the classes' canonical
  order (#717 chip family). Effective — stored or inferred — because the
  chips must agree with what the list displays (`effective_asset_class/1`),
  while the Unclassified chip stays keyed on the stored column (#700).
  """
  def effective_asset_classes_in_use do
    in_use =
      Repo.all(
        from(s in Security,
          select: %Security{
            id: s.id,
            name: s.name,
            isin: s.isin,
            ticker_symbol: s.ticker_symbol,
            asset_class: s.asset_class,
            attributes: s.attributes
          }
        )
      )
      |> Enum.map(&Security.effective_asset_class/1)
      |> Enum.reject(&is_nil/1)
      |> MapSet.new()

    Enum.filter(AssetClasses.codes(), &(&1 in in_use))
  end

  # Delta reads (FR-38, #666): rows created or updated strictly after the
  # naive-UTC cut. updated_at >= inserted_at always, so this covers creates.
  defp apply_updated_since(query, nil), do: query

  defp apply_updated_since(query, %NaiveDateTime{} = cut),
    do: from(s in query, where: s.updated_at > ^cut)

  # `:logo_status` narrows the list by logo state, used by the "securities
  # without logo" overview. `:missing` is the one "missing" predicate (#933):
  # no path and not locked, or a path whose file the reconciliation marked
  # missing, whatever the lock. It leaves out stored logos and the operator's
  # "no logo" choice (no path, locked). `:present` is a stored logo whose file
  # is not marked missing, `has_logo` in `logo_status/1`.
  defp apply_logo_status(query, status) when status in [:missing, "missing"] do
    from(s in query,
      where:
        fragment(
          "((? ->> ?) IS NULL AND coalesce(? ->> ?, 'false') <> 'true') OR coalesce(? ->> ?, 'false') = 'true'",
          s.attributes,
          ^"logo_path",
          s.attributes,
          ^"logo_locked",
          s.attributes,
          ^"logo_file_missing"
        )
    )
  end

  defp apply_logo_status(query, status) when status in [:present, "present"] do
    from(s in query,
      where:
        not is_nil(fragment("? ->> ?", s.attributes, ^"logo_path")) and
          fragment("coalesce(? ->> ?, 'false') <> 'true'", s.attributes, ^"logo_file_missing")
    )
  end

  defp apply_logo_status(query, _status), do: query

  defp apply_limit(query, nil), do: query
  defp apply_limit(query, value) when is_integer(value), do: limit(query, ^value)

  defp apply_offset(query, nil), do: query
  defp apply_offset(query, value) when is_integer(value), do: offset(query, ^value)

  @doc """
  Like `list_securities/1` but returns `%SecurityWithMetrics{}` wrappers,
  enriched with latest/prev/1M/1Y closes from quote history. Sort on metric
  columns is applied in Elixir post-enrichment (DB sort falls back to
  `{:name, :asc}` for that case, so ties keep name order), and `:limit` and
  `:offset` then cut the sorted rows: a page is never cut by name before a
  metric sort (#1186).
  """
  def list_securities_with_metrics(opts \\ []) when is_list(opts) do
    sort = opts[:sort] || {:name, :asc}

    # A paged delta read keeps its change order (K17), and pages in its query.
    {page, query_opts} =
      if metric_sort?(sort) and is_nil(opts[:delta]),
        do: Keyword.split(opts, [:limit, :offset]),
        else: {[], opts}

    rows =
      query_opts
      |> list_securities()
      |> Quotes.attach_metrics()

    if opts[:delta], do: rows, else: rows |> sort_metric_rows(sort) |> apply_page(page)
  end

  @doc """
  Whether `sort` (`{field_key, direction}`) sorts by a quote metric, which
  only `list_securities_with_metrics/1` can apply (#1186).
  """
  def metric_sort?({key, _dir}), do: match?(%Field{source: :metric}, SecurityFields.get(key))
  def metric_sort?(_sort), do: false

  defp apply_page(rows, page) do
    rows = Enum.drop(rows, page[:offset] || 0)

    case page[:limit] do
      nil -> rows
      limit -> Enum.take(rows, limit)
    end
  end

  @doc """
  Backfills `asset_class` for securities that have none persisted yet, using
  the same heuristic as `Security.effective_asset_class/1`.

  Legacy rows imported before asset-class inference existed keep
  `asset_class = nil`. The securities list derives a class for display via
  `effective_asset_class/1`, but column-backed filters match the persisted
  value, so such a row could be shown as e.g. ETF yet disappear when filtering
  for ETF. Persisting the inferred class keeps display and filters consistent.

  Rows with an explicit class, or where inference yields nothing, are left
  unchanged. Returns the number of rows updated.

  FR-28 note: this is a **migration-only** data backfill invoked from immutable
  historical migrations (which run before the `securities` guard trigger is
  armed), so its arity cannot change and it carries no `actor`. The audit
  journal's no-bypass meta-test excludes it as a migration helper, not as a
  grandfathered context writer. Calling it at runtime against the armed table
  fails the guard loudly — by design.

  Pinned, not frozen (#1042), since the second migration exists to apply
  newer inference rules: the two asset-class cases in
  `test/portfolixir/seeded_upgrade/app_code_migrations_test.exs` turn red when
  a later change makes this code touch a column those migrations' versions
  lack.
  """
  def backfill_inferred_asset_classes do
    # Schema-snapshot safe: select only the columns asset-class inference reads
    # and update via update_all. This data backfill is invoked from historical
    # migrations, so it must never SELECT or write columns that did not yet
    # exist at that point in history (e.g. columns added by later migrations).
    Security
    |> where([s], is_nil(s.asset_class))
    |> select([s], %{id: s.id, name: s.name, isin: s.isin, ticker_symbol: s.ticker_symbol})
    |> Repo.all()
    |> Enum.reduce(0, fn attrs, updated ->
      case Security.effective_asset_class(struct(Security, attrs)) do
        class when is_binary(class) ->
          Security
          |> where([s], s.id == ^attrs.id)
          |> Repo.update_all(set: [asset_class: class])

          updated + 1

        _ ->
          updated
      end
    end)
  end

  defp db_sort_or_default({key, _dir} = sort) do
    case SecurityFields.get(key) do
      %Field{source: :metric} -> {:name, :asc}
      _ -> sort
    end
  end

  defp db_sort_or_default(other), do: other

  defp sort_metric_rows(rows, {key, dir}) do
    case SecurityFields.get(key) do
      %Field{source: :metric} = field ->
        Enum.sort_by(rows, &metric_sort_key(field, &1), metric_comparator(dir))

      _ ->
        rows
    end
  end

  defp sort_metric_rows(rows, _), do: rows

  defp metric_sort_key(field, %SecurityWithMetrics{} = wrapped) do
    SecurityFields.value(field, wrapped)
  end

  defp metric_comparator(:asc) do
    fn a, b -> compare_nilable(a, b, :asc) end
  end

  defp metric_comparator(:desc) do
    fn a, b -> compare_nilable(a, b, :desc) end
  end

  defp compare_nilable(nil, nil, _), do: true
  defp compare_nilable(nil, _, :asc), do: false
  defp compare_nilable(_, nil, :asc), do: true
  defp compare_nilable(nil, _, :desc), do: false
  defp compare_nilable(_, nil, :desc), do: true

  defp compare_nilable(%Decimal{} = a, %Decimal{} = b, :asc), do: Decimal.compare(a, b) != :gt
  defp compare_nilable(%Decimal{} = a, %Decimal{} = b, :desc), do: Decimal.compare(a, b) != :lt
  defp compare_nilable(%Date{} = a, %Date{} = b, :asc), do: Date.compare(a, b) != :gt
  defp compare_nilable(%Date{} = a, %Date{} = b, :desc), do: Date.compare(a, b) != :lt
  defp compare_nilable(a, b, :asc), do: a <= b
  defp compare_nilable(a, b, :desc), do: a >= b

  def count_securities, do: Repo.aggregate(Security, :count, :id)

  def get_security!(id), do: Repo.get!(Security, id)

  def get_security(id) when is_integer(id), do: Repo.get(Security, id)

  def get_security(id) when is_binary(id) do
    case Integer.parse(id) do
      {security_id, ""} -> get_security(security_id)
      _ -> nil
    end
  end

  def get_security(_id), do: nil

  @doc """
  `get_security/1` for many ids at once: `%{security_id => %Security{}}`.

  The batched form read paths use instead of one `Repo.get` per position
  (ADR-0035). Ids without a security are simply absent, so a caller that knows
  which ids it asked for can still tell "no such security" from "not loaded".
  """
  def get_securities_by_ids([]), do: %{}

  def get_securities_by_ids(ids) when is_list(ids) do
    Security
    |> where([s], s.id in ^Enum.uniq(ids))
    |> Repo.all()
    |> Map.new(&{&1.id, &1})
  end

  @doc """
  Creates a security on behalf of `actor` (FR-28). The insert and its audit
  journal entry commit in one transaction (ADR-0017, P9); the security table is
  guard-armed, so this is the only sanctioned create path.
  """
  def create_security(%Actor{} = actor, attrs) when is_map(attrs) do
    changeset = Security.changeset(%Security{}, attrs)

    multi =
      Multi.new()
      |> alias_guard(changeset)
      |> Multi.insert(:security, changeset)
      |> Journal.record(actor, resource_type: "security", operation: :create, source: :security)

    case Repo.transaction(multi) do
      {:ok, %{security: security}} ->
        maybe_enrich_security(security)
        # A new security joins the news universe only by its watch flag: it
        # has no holding and no target yet (ADR-0056 §2).
        if security.news_watch, do: rematch_news()
        {:ok, security}

      {:error, _step, %Ecto.Changeset{} = changeset, _changes} ->
        {:error, changeset}
    end
  end

  # The bidirectional alias guard (ADR-0029 §3): every security-ISIN write —
  # create, update, and the import applier's create path (which calls
  # `create_security/2`) — rejects an ISIN recorded as a former ISIN of any
  # security, inside the same write transaction as the journaled write.
  defp alias_guard(multi, changeset) do
    Multi.run(multi, :alias_guard, fn repo, _changes ->
      IdentifierAliases.guard_isin_not_aliased(repo, changeset)
    end)
  end

  @doc false
  # Every quote backfill, an import's batch and a single create alike, queues
  # on the one serial, deduplicating QuoteEnrichment worker (E25, G04).
  # Spawning a task per security (a large import creates hundreds, an agent
  # creates one call after another) floods the provider and exhausts the DB
  # connection pool — page loads then time out with 500s. Logos queue through
  # the LogoDiscovery server the same way.
  def enrich_security_ids_async(ids) when is_list(ids) do
    if quote_enrichment_enabled?(), do: QuoteEnrichment.enqueue(ids)
    if logo_enrichment_enabled?(), do: LogoDiscovery.enqueue_security_ids(ids)
    :ok
  end

  @doc false
  def enqueue_missing_security_logos_async do
    LogoDiscovery.enqueue_missing_security_logos()
  end

  @doc false
  def enrich_security_async(%Security{id: id}), do: enrich_security_async(id)

  def enrich_security_async(id) when is_integer(id), do: enrich_security_ids_async([id])

  defp maybe_enrich_security(%Security{} = security) do
    if Repo.in_transaction?() do
      :ok
    else
      enrich_security_async(security)
    end
  end

  defp quote_enrichment_enabled? do
    Application.get_env(:portfolixir, QuoteSync, [])
    |> Keyword.get(:enabled?, false)
  end

  defp logo_enrichment_enabled? do
    Application.get_env(:portfolixir, :enable_logo_discovery, false)
  end

  @doc """
  Updates a security on behalf of `actor` (FR-28). The update and its audit
  journal entry (with the pre-image as `before`) commit in one transaction.

  A write that changes `halving_chain`, unbinding or rebinding the security,
  deletes its `halving` events in the same transaction, one journaled delete
  each (ADR-0059 §4; ADR-0048's amendment, item 7). With `report: true` the
  answer is `{:ok, security, %{halving_events_deleted: n}}`, the count the
  API returns.
  """
  def update_security(%Actor{} = actor, %Security{} = security, attrs, opts \\ [])
      when is_map(attrs) do
    # Built on the row as stored, re-read under its lock by the journal step
    # (E25 S6, F49): the guard and the write see the same changes.
    changeset = &Security.changeset(Journal.locked_row(&1), attrs)

    multi =
      Multi.new()
      |> Multi.run(:alias_guard, fn repo, changes ->
        # An invalid changeset is refused by the write below; the guard would
        # only query with a value the column cannot hold.
        case changeset.(changes) do
          %Ecto.Changeset{valid?: true} = valid ->
            IdentifierAliases.guard_isin_not_aliased(repo, valid)

          _invalid ->
            {:ok, :not_applicable}
        end
      end)
      |> Multi.update(:security, changeset)
      |> Journal.record(actor,
        resource_type: "security",
        operation: :update,
        source: :security,
        before: security
      )
      |> Multi.run(:halving_events, fn _repo, %{security: updated} = changes ->
        if Journal.locked_row(changes).halving_chain != updated.halving_chain,
          do: Events.delete_halvings(actor, updated.id),
          else: {:ok, 0}
      end)
      |> Multi.prepend(isin_write_lock(security, attrs))

    case Repo.transaction(multi) do
      {:ok, %{security: updated, halving_events: deleted} = changes} ->
        if news_identity(Journal.locked_row(changes)) != news_identity(updated),
          do: rematch_news()

        if Keyword.get(opts, :report, false),
          do: {:ok, updated, %{halving_events_deleted: deleted}},
          else: {:ok, updated}

      {:error, _step, %Ecto.Changeset{} = changeset, _changes} ->
        {:error, changeset}

      # The row was deleted before the write took its lock (E25 S6, F49).
      {:error, {:journal_lock, _}, :not_found, _changes} ->
        {:error, :not_found}
    end
  end

  # What decides which aggregator items name a security (ADR-0056 §2): its
  # aliases, its ISIN and WKN (matched as literal words), and its watch flag
  # (whether it is in the universe at all).
  defp news_identity(%Security{} = security) do
    {Enum.map(security.news_aliases || [], &Map.take(&1, [:token, :context, :case])),
     security.isin, security.wkn, security.news_watch}
  end

  # ADR-0056 §2: a change to a security's news identity re-matches the last
  # 7 days' unassigned and ambiguous aggregator items. It runs right after
  # the identity write commits, not inside its transaction: the re-match is
  # a system job's unjournaled write to the staging items (B7), it reads the
  # whole universe and a week of items, and neither its time nor a failure of
  # it may hold the security's row lock or undo the operator's journaled
  # write. It reads the committed aliases, so it sees the change. Should it
  # fail, the write stands and the error is logged; the next identity change
  # re-matches the same window again. Called inside a caller's own
  # transaction, it runs and commits with that transaction.
  defp rematch_news do
    if Repo.in_transaction?() do
      {:ok, _counts} = News.rematch_recent(DateTime.utc_now())
    else
      try do
        {:ok, _counts} = News.rematch_recent(DateTime.utc_now())
      rescue
        exception ->
          Logger.error(
            "news re-match after a news identity change failed: " <>
              inspect(exception.__struct__)
          )
      end
    end

    :ok
  end

  # An edit that may change the ISIN takes the ISIN write lock ahead of the
  # journal's row lock (E25 S6 review round, F49): every ISIN writer — the
  # ISIN change, an import, an alias edit — takes the advisory lock first and
  # the security's row after it, and two writers taking the two in opposite
  # orders could deadlock. The locks are the security's own, then those of
  # the ISIN it writes and the one it replaces (one per ISIN, security
  # review 2026-10-12, H53).
  defp isin_write_lock(security, attrs) do
    if Map.has_key?(attrs, :isin) or Map.has_key?(attrs, "isin") do
      new_isin = Map.get(attrs, :isin) || Map.get(attrs, "isin")

      Multi.run(Multi.new(), :isin_write_lock, fn repo, _changes ->
        IdentifierAliases.lock_security_isin_writes(repo, [security.id], [new_isin])
      end)
    else
      Multi.new()
    end
  end

  @doc """
  The background logo discovery's write of the logo bookkeeping (#766),
  journaled under the fixed logo system job: `put_logo_attributes/3` with
  `Actor.system_job("logo")`. A write a person or a token asked for (an
  override, a removal, a rediscovery) goes through `put_logo_attributes/3`
  with the request's actor (security review 2026-10-12, H61).
  """
  def put_logo_attributes(%Security{} = security, logo_attrs) when is_map(logo_attrs),
    do: put_logo_attributes(Actor.system_job("logo"), security, logo_attrs)

  @doc """
  Writes the logo bookkeeping on a security on behalf of `actor` (#766, H61):
  the only path that sets `logo_path`, `logo_source`, `logo_source_host`,
  `logo_sha256` and `logo_locked`. A nil value removes the key.

  A locked logo (a manual override or an explicit removal) changes only by a
  write that itself decides the lock (`logo_locked` among `logo_attrs`): a
  discovery's write, which does not, answers `{:error, :locked}` and writes
  nothing when the row is locked under the write's own lock. The lock is
  re-read there, not taken from `security`, because a discovery reads its
  security before the lookup's network round-trip, and an override or a
  removal can land in between (Sprint 22's closing act).
  """
  def put_logo_attributes(%Actor{} = actor, %Security{} = security, logo_attrs)
      when is_map(logo_attrs) do
    multi =
      Multi.new()
      |> Multi.run(:logo_lock, fn _repo, changes ->
        locked? = (Journal.locked_row(changes).attributes || %{})["logo_locked"] == true

        if locked? and not Map.has_key?(logo_attrs, "logo_locked"),
          do: {:error, :locked},
          else: {:ok, locked?}
      end)
      |> Multi.update(:security, &Security.logo_changeset(Journal.locked_row(&1), logo_attrs))
      |> Journal.record(actor,
        resource_type: "security",
        operation: :update,
        source: :security,
        before: security
      )

    case Repo.transaction(multi) do
      {:ok, %{security: updated}} -> {:ok, updated}
      {:error, :logo_lock, :locked, _changes} -> {:error, :locked}
      {:error, _step, %Ecto.Changeset{} = changeset, _changes} -> {:error, changeset}
      # The row was deleted before the write took its lock (E25 S6, F49).
      {:error, {:journal_lock, _}, :not_found, _changes} -> {:error, :not_found}
    end
  end

  @doc """
  Journals that `actor` sends the instance to `host` for a logo of `security`
  (#1501), as a `"logo_fetch"` create filed under the security's id. Called
  before anything leaves, outside any transaction, so the entry stands
  whatever the host answers.
  """
  @spec record_logo_fetch(Actor.t(), Security.t(), String.t()) ::
          :ok | {:error, Ecto.Changeset.t()}
  def record_logo_fetch(%Actor{} = actor, %Security{id: id}, host) when is_binary(host) do
    multi =
      Multi.new()
      |> Multi.put(:logo_fetch, %LogoFetch{security_id: id, host: host})
      |> Journal.record(actor,
        resource_type: "logo_fetch",
        operation: :create,
        source: :logo_fetch,
        resource_id: id
      )

    case Repo.transaction(multi) do
      {:ok, _changes} -> :ok
      {:error, _step, %Ecto.Changeset{} = changeset, _changes} -> {:error, changeset}
    end
  end

  @doc """
  Deletes a security on behalf of `actor` (FR-28), through the hardened delete
  path of ADR-0050 §11 (`Portfolixir.Lifecycle.Delete`). The deletion is
  journaled with the full `before` snapshot, so a removed security stays
  traceable in the audit journal.

  A security a policy rule reads is not deleted (ADR-0049 §8): the answer is
  `{:error, {:policy_rules, rules}}`, naming them. A version that has been in
  force keeps its subject as part of its history, so retiring the rule stops
  its evaluation but does not free the security; retiring the security does.

  Otherwise the row is locked `FOR UPDATE`, and a security that bookings,
  quotes, research notes, security events or rule versions reference answers
  `{:error, {:referenced, referenced_by}}` (the referencing tables, counted)
  and is left alone. An unreferenced security's memberships are removed first,
  each through its journaled writer: category assignments and position
  targets (ADR-0030, #481) per row, position bucket overrides per position,
  identifier aliases per row (ADR-0029 §3). No cascade removes any of them;
  the foreign keys restrict. A vanished security answers `{:error,
  :not_found}`.
  """
  def delete_security(%Actor{} = actor, %Security{} = security) do
    # ADR-0049 §8: a security a policy rule reads is protected, and the answer
    # names the rules rather than a foreign key.
    case PolicyRules.referencing(:security, security.id) do
      [] -> Delete.delete(actor, security)
      rules -> {:error, {:policy_rules, rules}}
    end
  end

  @doc """
  Records an ISIN change (ADR-0029 §3): the current ISIN becomes a journaled
  alias row and `new_isin` is written onto the security, one transaction. See
  `Portfolixir.Catalog.IdentifierAliases.record_isin_change/4` for the guards.
  """
  defdelegate record_isin_change(actor, security, new_isin, opts \\ []), to: IdentifierAliases

  @doc "Lists a security's recorded former-ISIN aliases, newest change first."
  defdelegate list_identifier_aliases(security), to: IdentifierAliases, as: :list_for_security

  @doc "Fetches one identifier alias scoped to its security (nil when absent)."
  defdelegate get_identifier_alias(security_id, alias_id),
    to: IdentifierAliases,
    as: :get_for_security

  @doc "Deletes an identifier alias, journaled (ADR-0029 §3 correctability)."
  defdelegate delete_identifier_alias(actor, alias_row), to: IdentifierAliases, as: :delete_alias

  @doc "Updates/reassigns an identifier alias, journaled."
  defdelegate update_identifier_alias(actor, alias_row, attrs),
    to: IdentifierAliases,
    as: :update_alias

  @doc """
  Writes a security's quotes on behalf of `actor`, journaled with the rows
  it replaced, every row stored as manual (E25 S6, T-9). See
  `Portfolixir.Catalog.Quotes.upsert_authored/3`.
  """
  defdelegate upsert_quotes(actor, security_id, rows), to: Quotes, as: :upsert_authored

  @doc """
  Releases a security's manual quotes of a date range back to provider data,
  journaled (E25 S6, T-9). See `Portfolixir.Catalog.Quotes.release_manual/4`.
  """
  defdelegate release_manual_quotes(actor, security_id, from, to),
    to: Quotes,
    as: :release_manual

  @doc "Preloads the security's identifier aliases (newest change first)."
  def with_identifier_aliases(%Security{} = security) do
    Repo.preload(security,
      identifier_aliases: from(a in IdentifierAlias, order_by: [desc: a.changed_on, desc: a.id])
    )
  end

  @doc """
  Reports the logo state of a security for the API/UI.

  Returns a map with the stored `path`, the resolving `source` (e.g.
  `"coingecko"`, `"wikipedia"`, `"manual"`), whether a logo is present,
  whether the choice is `locked` (manual override or explicit removal), and
  whether the reconciliation found the path's file gone (`file_missing`,
  #933). A logo whose file is missing is no logo: `has_logo` is false, while
  the path, the source and the lock read as stored.
  """
  def logo_status(%Security{attributes: attributes}) do
    attrs = attributes || %{}
    path = attrs["logo_path"]
    file_missing = attrs["logo_file_missing"] == true

    %{
      path: path,
      source: attrs["logo_source"],
      has_logo: is_binary(path) and not file_missing,
      locked: attrs["logo_locked"] == true,
      file_missing: file_missing
    }
  end

  @doc """
  Sets a manual logo override from an image URL on behalf of `actor`. Locks
  the security so background discovery never replaces the manual choice. The
  journal entry names `actor` and the URL's host (H61).
  """
  def set_logo_override(%Actor{} = actor, %Security{} = security, url, opts \\ [])
      when is_binary(url) do
    LogoStore.store_manual_override(actor, security, url, opts)
  end

  @doc """
  Removes a security's logo on behalf of `actor` and records an explicit
  "no logo" decision.
  """
  def remove_logo(%Actor{} = actor, %Security{} = security, opts \\ []) do
    LogoStore.remove_logo(actor, security, opts)
  end

  @doc """
  The logo reconciliation's write (#933): sets `logo_file_missing` on
  `security` when `file_present?` answers false, and removes it when true —
  a compare-and-set inside the locked row. Nothing is written, and
  `{:error, :changed}` answers, when the stored path is no longer
  `checked_path` or the mark already agrees with the file state re-checked
  under the lock. It never touches the path, the source or the lock.
  Journaled under the system job `logo_reconcile`, so a reader tells it from
  discovery's `logo`.
  """
  @spec put_logo_file_mark(Security.t(), String.t(), (-> boolean())) ::
          {:ok, Security.t()} | {:error, :changed | :not_found | Ecto.Changeset.t()}
  def put_logo_file_mark(%Security{} = security, checked_path, file_present?)
      when is_binary(checked_path) and is_function(file_present?, 0) do
    multi =
      Multi.new()
      |> Multi.run(:logo_file_mark, fn _repo, changes ->
        attributes = Journal.locked_row(changes).attributes || %{}
        mark = if file_present?.(), do: nil, else: true

        if attributes["logo_path"] == checked_path and attributes["logo_file_missing"] != mark,
          do: {:ok, mark},
          else: {:error, :changed}
      end)
      |> Multi.update(:security, fn %{logo_file_mark: mark} = changes ->
        Security.logo_changeset(Journal.locked_row(changes), %{"logo_file_missing" => mark})
      end)
      |> Journal.record(Actor.system_job("logo_reconcile"),
        resource_type: "security",
        operation: :update,
        source: :security,
        before: security
      )

    case Repo.transaction(multi) do
      {:ok, %{security: updated}} -> {:ok, updated}
      {:error, :logo_file_mark, :changed, _changes} -> {:error, :changed}
      {:error, _step, %Ecto.Changeset{} = changeset, _changes} -> {:error, changeset}
      {:error, {:journal_lock, _}, :not_found, _changes} -> {:error, :not_found}
    end
  end

  @doc """
  The quote sync's record, on behalf of `actor`, of the currency its provider
  stated for `security` (#1415, Sprint 28 Q3): `provider_currency` and
  `provider_currency_at`, `read_at` being the time of the sync that read it. Called on every sync
  that reads a currency, a refused one's too (#1411), and written only when
  the currency differs from the one stored under the row's lock, so a sync
  that reads the same currency again writes nothing and the time stays that
  of the read that stored it. The sync writes it as the system job
  `quote_sync`, so the journal is the history of what the provider stated. A value that is
  not three letters is a changeset error and is not stored.
  """
  @spec put_provider_currency(Actor.t(), Security.t(), String.t(), DateTime.t()) ::
          {:ok, Security.t()} | {:error, :not_found | Ecto.Changeset.t()}
  def put_provider_currency(
        %Actor{} = actor,
        %Security{} = security,
        currency,
        %DateTime{} = read_at
      )
      when is_binary(currency) do
    multi =
      Multi.new()
      |> Multi.update(:security, fn changes ->
        Security.provider_currency_changeset(Journal.locked_row(changes), currency, read_at)
      end)
      |> Journal.record(actor,
        resource_type: "security",
        operation: :update,
        source: :security,
        before: security
      )

    case Repo.transaction(multi) do
      {:ok, %{security: updated}} -> {:ok, updated}
      {:error, _step, %Ecto.Changeset{} = changeset, _changes} -> {:error, changeset}
      {:error, {:journal_lock, _}, :not_found, _changes} -> {:error, :not_found}
    end
  end

  @doc """
  Starts the logo reconciliation once the supervisor is up (#933), as a task
  under `Portfolixir.LogoSupervisor`: it never holds up or stops the boot,
  and a crash in it is logged. `run` is the work, `reconcile_logos/0`
  unless a test hands in another, and `supervisor` the task supervisor,
  `Portfolixir.LogoSupervisor` unless a test names another. Gated by the `:reconcile_logos_on_boot`
  config (default true; off in the test environment, where tests call the
  reconciliation directly), like `Classifications.seed_builtins_on_boot/0`.
  Answers the task's `{:ok, pid}`, `{:error, reason}` when the task could
  not start (logged, and the boot goes on), or `:ignore` when the gate is
  off.
  """
  @spec reconcile_logos_on_boot((-> term()), Supervisor.supervisor()) ::
          {:ok, pid()} | {:error, term()} | :ignore
  def reconcile_logos_on_boot(
        run \\ &reconcile_logos/0,
        supervisor \\ Portfolixir.LogoSupervisor
      )
      when is_function(run, 0) do
    if Application.get_env(:portfolixir, :reconcile_logos_on_boot, true) do
      start_logged(supervisor, fn -> run_logged(run) end)
    else
      :ignore
    end
  end

  defp start_logged(supervisor, task) do
    case Task.Supervisor.start_child(supervisor, task) do
      {:ok, _pid} = started ->
        started

      {:error, reason} = error ->
        Logger.error("The logo reconciliation (#933) could not start: #{inspect(reason)}")
        error
    end
  catch
    :exit, reason ->
      Logger.error("The logo reconciliation (#933) could not start: #{inspect(reason)}")
      {:error, reason}
  end

  defp run_logged(run) do
    run.()
  rescue
    exception ->
      Logger.error(
        "The logo reconciliation (#933) failed:\n" <>
          Exception.format(:error, exception, __STACKTRACE__)
      )
  catch
    kind, reason ->
      Logger.error(
        "The logo reconciliation (#933) failed:\n" <>
          Exception.format(kind, reason, __STACKTRACE__)
      )
  end

  @doc """
  The boot task's work (#933): `LogoStore.reconcile_missing_files/1` over the
  configured directory, whatever `PORTFOLIXIR_BACKGROUND_FETCH` says, since it
  uses no network. When it marked a logo, the missing-logo scan is queued
  again, which acts only when discovery is on: discovery's own startup scan
  has usually run before the marks were set, and an unlocked marked row would
  otherwise wait for the next periodic rescan to be fetched again.
  """
  @spec reconcile_logos() ::
          {:ok, counts}
          | {:skipped, File.posix()}
          | {:stopped, File.posix(), counts}
        when counts: %{
               marked: non_neg_integer(),
               unmarked: non_neg_integer(),
               failed: non_neg_integer()
             }
  def reconcile_logos do
    case LogoStore.reconcile_missing_files() do
      {:ok, %{marked: marked}} = result ->
        if marked > 0, do: LogoDiscovery.enqueue_missing_security_logos()
        result

      {:stopped, _reason, %{marked: marked}} = result ->
        if marked > 0, do: LogoDiscovery.enqueue_missing_security_logos()
        result

      skipped ->
        skipped
    end
  end

  @doc """
  Re-runs automatic logo discovery for a single security synchronously,
  bypassing the background queue, on behalf of `actor`, whom the journal
  names (H61). Used by the "search again" action. A locked security is left
  untouched.
  """
  def rediscover_logo(%Actor{} = actor, %Security{} = security, opts \\ []) do
    if logo_status(security).locked do
      :skip
    else
      LogoLookup.run(actor, security, opts)
    end
  end

  @doc """
  Sets the persisted `asset_class` on many securities in one statement on behalf
  of `actor` (FR-28). `code` must be a valid asset-class code (callers pass a
  built-in category key), or `nil` to clear it back to "automatic" (inferred on
  read). Returns the count of rows updated.

  Any other code is `{:error, :invalid_asset_class}`, checked before the
  `update_all`, which skips the per-row changeset's inclusion check: a group
  node's key of the built-in tree (`leverage_products`) or an unknown code
  would otherwise be stored (#1494, N-06 of the security review of
  2026-11-11). Nothing is written or journaled then.

  This bulk reclassification is journaled as a single aggregate `update` entry
  on `resource_type: "security"` (resource_id `nil`) carrying the affected ids —
  the guard-armed `securities` table still requires the actor on every row, so
  the whole `update_all` runs inside one actor-set transaction (ADR-0017). Its
  before-image lists every affected security with the asset class it had,
  read under the rows' lock in the same transaction (E25 S6, F43), so a
  mistaken bulk move can be read back.
  """
  # --- S35 L2 begin ---
  def set_asset_class(%Actor{} = _actor, _security_ids, code)
      when not is_nil(code) and not is_binary(code),
      do: {:error, :invalid_asset_class}

  def set_asset_class(%Actor{} = actor, security_ids, code) when is_binary(code) do
    if code in AssetClasses.codes(),
      do: write_asset_class(actor, security_ids, code),
      else: {:error, :invalid_asset_class}
  end

  def set_asset_class(%Actor{} = actor, security_ids, nil),
    do: write_asset_class(actor, security_ids, nil)

  # --- S35 L2 end ---

  defp write_asset_class(%Actor{} = _actor, [], _code), do: 0

  defp write_asset_class(%Actor{} = actor, security_ids, code) when is_list(security_ids) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    multi =
      Multi.new()
      |> Multi.run(:prior_asset_classes, fn repo, _changes ->
        prior =
          repo.all(
            from(s in Security,
              where: s.id in ^security_ids,
              order_by: s.id,
              lock: "FOR NO KEY UPDATE",
              select: %{security_id: s.id, asset_class: s.asset_class}
            )
          )

        {:ok, %{id: nil, security_ids: security_ids, asset_classes: prior}}
      end)
      |> Multi.update_all(
        :bulk,
        from(s in Security, where: s.id in ^security_ids),
        set: [asset_class: code, updated_at: now]
      )
      |> Multi.run(:bulk_record, fn _repo, %{bulk: {count, _}} ->
        {:ok, %{id: nil, asset_class: code, security_ids: security_ids, updated_count: count}}
      end)
      |> Journal.record(actor,
        resource_type: "security",
        operation: :update,
        source: :bulk_record,
        before_step: :prior_asset_classes
      )

    {:ok, %{bulk: {count, _}}} = Repo.transaction(multi)
    count
  end

  @doc """
  Finds an existing security that matches the search result (provider+online_id,
  ISIN, or ticker+currency) without inserting. Returns `{:exists, security}`
  when found, `:not_found` otherwise.
  """
  def find_matching_security(%SearchResult{} = result, market \\ nil) do
    attrs = SearchResult.to_security_attrs(result, market)

    with nil <- lookup_by_provider(attrs),
         nil <- lookup_by_isin(attrs),
         nil <- lookup_by_ticker(attrs) do
      :not_found
    else
      %Security{} = existing -> {:exists, existing}
    end
  end

  defp lookup_by_provider(%{provider: provider, online_id: online_id})
       when is_binary(provider) and is_binary(online_id) do
    Repo.get_by(Security, provider: provider, online_id: online_id)
  end

  defp lookup_by_provider(_), do: nil

  defp lookup_by_isin(%{isin: isin}) when is_binary(isin) do
    Repo.get_by(Security, isin: isin)
  end

  defp lookup_by_isin(_), do: nil

  defp lookup_by_ticker(%{ticker_symbol: ticker, currency_code: currency})
       when is_binary(ticker) and is_binary(currency) do
    Repo.get_by(Security, ticker_symbol: ticker, currency_code: currency)
  end

  defp lookup_by_ticker(_), do: nil

  @doc """
  Creates a security from a search result. When an existing record is found,
  returns `{:conflict, existing_security}` so the UI can ask the user whether
  to open the existing record or merge the online fields.
  """
  def create_from_search_result(
        %Actor{} = actor,
        %SearchResult{} = result,
        market \\ nil,
        overrides \\ %{}
      ) do
    attrs = result |> SearchResult.to_security_attrs(market) |> Map.merge(overrides)

    with nil <- lookup_by_provider(attrs),
         nil <- lookup_by_isin(attrs),
         nil <- lookup_by_ticker(attrs) do
      create_security(actor, attrs)
    else
      %Security{} = existing -> {:conflict, existing}
    end
  end

  @doc """
  Merges online fields from a search result into an existing security. Keeps
  user-edited fields (`note`) and merges `attributes` rather than replacing:
  only the attribute keys the search result sets are written, into the
  attributes as stored when the write locks the row (`update_security/3`),
  so an attribute another writer stored after `existing` was read is kept
  (#1146).
  """
  def merge_search_result(actor, existing, result, market \\ nil, overrides \\ %{})

  def merge_search_result(
        %Actor{} = actor,
        %Security{} = existing,
        %SearchResult{} = result,
        market,
        overrides
      ) do
    incoming = SearchResult.to_security_attrs(result, market)

    # The changeset merges these keys into the locked row's attributes; a
    # map merged here from `existing` would write back what it held when the
    # dialog loaded it (#1146).
    attrs =
      incoming
      |> Map.drop([:note, :attributes])
      |> Map.put(:attributes, incoming[:attributes] || %{})
      |> Map.merge(normalize_overrides(overrides))

    update_security(actor, existing, attrs)
  end

  defp normalize_overrides(overrides) when is_map(overrides) do
    overrides
    |> Enum.flat_map(fn
      {k, v} when is_atom(k) ->
        [{k, v}]

      {k, v} when is_binary(k) ->
        case Map.fetch(string_to_security_key(), k) do
          {:ok, atom} -> [{atom, v}]
          :error -> []
        end
    end)
    |> Map.new()
  end

  defp normalize_overrides(_), do: %{}

  defp string_to_security_key do
    ~w(name ticker_symbol isin wkn currency_code exchange_code asset_class
       note feed feed_url latest_feed latest_feed_url is_retired is_benchmark
       treat_quotes_as_raw online_id provider)a
    |> Enum.map(fn key -> {Atom.to_string(key), key} end)
    |> Map.new()
  end

  # -- query helpers ---------------------------------------------------------

  defp apply_query(query, nil), do: query
  defp apply_query(query, ""), do: query

  # Text PostgreSQL cannot hold (a NUL, invalid UTF-8) matches no stored row,
  # and binding it would fail the whole read (E25 G24's read side): whatever
  # sends it — a search box, a URL, a filter — gets no match.
  defp apply_query(query, term) when is_binary(term) do
    if holdable_text?(term), do: match_query(query, term), else: match_nothing(query)
  end

  defp holdable_text?(value), do: String.valid?(value) and not String.contains?(value, <<0>>)

  defp match_nothing(query), do: from(s in query, where: false)

  defp match_query(query, term) do
    pattern = "%" <> escape_like(String.trim(term)) <> "%"

    from(security in query,
      where:
        ilike(security.name, ^pattern) or
          ilike(security.ticker_symbol, ^pattern) or
          ilike(security.isin, ^pattern) or
          ilike(security.wkn, ^pattern)
    )
  end

  defp escape_like(value) do
    value
    |> String.replace("\\", "\\\\")
    |> String.replace("%", "\\%")
    |> String.replace("_", "\\_")
  end

  defp apply_filters(query, filters) do
    Enum.reduce(filters, query, fn filter, acc ->
      case normalize_filter(filter) do
        {:ok, key, op, value} ->
          field = SecurityFields.get!(key)

          cond do
            is_binary(value) and not holdable_text?(value) ->
              match_nothing(acc)

            SecurityFields.valid_filter?(key, op, value) ->
              add_filter(acc, field, op, value)

            true ->
              Logger.warning("dropping invalid security filter: #{inspect(filter)}")
              acc
          end

        :error ->
          Logger.warning("dropping malformed security filter: #{inspect(filter)}")
          acc
      end
    end)
  end

  defp apply_holding_status(query, status) do
    case normalize_holding_status(status) do
      :all ->
        query

      # The one held predicate (#839): every kind the canonical projection
      # moves quantity with, not only buys and sells.
      :held ->
        from(s in query, where: s.id in subquery(HeldSecurities.held_ids_query()))

      :not_held ->
        from(s in query, where: s.id not in subquery(HeldSecurities.held_ids_query()))
    end
  end

  # ADR-0046 §1: the booking forms, the import mapping and the catalog-hygiene
  # checks ask for `false`; the securities read offers both directions.
  defp apply_is_benchmark(query, nil), do: query
  defp apply_is_benchmark(query, true), do: from(s in query, where: s.is_benchmark == true)
  defp apply_is_benchmark(query, false), do: from(s in query, where: s.is_benchmark == false)

  # The catalog-hygiene checks ask for `false` (`Catalog.DataQuality`): a
  # retired security leaves them in the query, before any LIMIT/OFFSET.
  defp apply_is_retired(query, nil), do: query
  defp apply_is_retired(query, true), do: from(s in query, where: s.is_retired == true)
  defp apply_is_retired(query, false), do: from(s in query, where: s.is_retired == false)

  defp normalize_holding_status(nil), do: :all
  defp normalize_holding_status(""), do: :all
  defp normalize_holding_status(:all), do: :all
  defp normalize_holding_status("all"), do: :all
  defp normalize_holding_status(:held), do: :held
  defp normalize_holding_status("held"), do: :held
  defp normalize_holding_status(:not_held), do: :not_held
  defp normalize_holding_status("not_held"), do: :not_held

  defp normalize_holding_status(other) do
    Logger.warning("dropping invalid holding status filter: #{inspect(other)}")
    :all
  end

  defp normalize_filter({key, op, value}) when is_atom(key) and is_atom(op) do
    {:ok, key, op, value}
  end

  defp normalize_filter(%{key: key, op: op, value: value}) when is_atom(key) and is_atom(op) do
    {:ok, key, op, value}
  end

  defp normalize_filter(_), do: :error

  defp add_filter(query, %Field{source: :column, key: key}, :eq, value),
    do: from(s in query, where: field(s, ^key) == ^value)

  defp add_filter(query, %Field{source: :column, key: key}, :neq, value),
    do: from(s in query, where: field(s, ^key) != ^value)

  defp add_filter(query, %Field{source: :column, key: key}, :contains, value),
    do: from(s in query, where: ilike(field(s, ^key), ^"%#{value}%"))

  defp add_filter(query, %Field{source: :column, key: key}, :starts_with, value),
    do: from(s in query, where: ilike(field(s, ^key), ^"#{value}%"))

  defp add_filter(query, %Field{source: :column, key: key}, :gt, value),
    do: from(s in query, where: field(s, ^key) > ^value)

  defp add_filter(query, %Field{source: :column, key: key}, :lt, value),
    do: from(s in query, where: field(s, ^key) < ^value)

  defp add_filter(query, %Field{source: :column, key: key}, :is_true, _),
    do: from(s in query, where: field(s, ^key) == true)

  defp add_filter(query, %Field{source: :column, key: key}, :is_false, _),
    do: from(s in query, where: field(s, ^key) == false)

  defp add_filter(query, %Field{source: :column, key: key}, :is_nil, _),
    do: from(s in query, where: is_nil(field(s, ^key)))

  defp add_filter(query, %Field{source: {:attributes, jsonb_key}}, :eq, value),
    do:
      from(s in query,
        where: fragment("? ->> ? = ?", s.attributes, ^jsonb_key, ^to_string(value))
      )

  defp add_filter(query, %Field{source: {:attributes, jsonb_key}}, :neq, value),
    do:
      from(s in query,
        where: fragment("? ->> ? <> ?", s.attributes, ^jsonb_key, ^to_string(value))
      )

  defp add_filter(query, %Field{source: {:attributes, jsonb_key}}, :contains, value),
    do:
      from(s in query,
        where: fragment("(? ->> ?) ILIKE ?", s.attributes, ^jsonb_key, ^"%#{value}%")
      )

  defp add_filter(query, %Field{source: {:attributes, jsonb_key}}, :starts_with, value),
    do:
      from(s in query,
        where: fragment("(? ->> ?) ILIKE ?", s.attributes, ^jsonb_key, ^"#{value}%")
      )

  defp apply_sort(query, {key, dir}) when is_atom(key) and dir in [:asc, :desc] do
    case SecurityFields.get(key) do
      %Field{sortable?: true} = field ->
        order_by_field(query, field, dir)

      _ ->
        from(s in query, order_by: [asc: s.name])
    end
  end

  defp apply_sort(query, _), do: from(s in query, order_by: [asc: s.name])

  # #1294: the id breaks every sort's ties, last and ascending whatever the
  # sort's direction, so rows sharing a sort value (every security with no
  # value for an attribute) come in one order on every read and a
  # limit/offset walk neither skips nor repeats one. The metric sorts sort
  # stably in Elixir over this order, so their ties keep it too.
  defp apply_sort_or_delta(query, sort, nil),
    do: query |> apply_sort(sort) |> order_by([s], asc: s.id)

  defp apply_sort_or_delta(query, _sort, cursor),
    do: DeltaCursor.page(query, dynamic([s], s.updated_at), cursor)

  defp order_by_field(query, %Field{source: :column, key: key}, :asc) do
    from(s in query, order_by: [asc: field(s, ^key)])
  end

  defp order_by_field(query, %Field{source: :column, key: key}, :desc) do
    from(s in query, order_by: [desc: field(s, ^key)])
  end

  # The cast runs only on a value of numeric shape (H37): one stored before
  # the write was typed sorts with the empty ones instead of failing the read.
  @numeric_text "^-?[0-9]+(\\.[0-9]+)?$"

  defp order_by_field(query, %Field{source: {:attributes, jsonb_key}, type: type}, dir)
       when type in [:integer, :decimal] and dir in [:asc, :desc] do
    from(s in query,
      order_by: [
        {^dir,
         fragment(
           "CASE WHEN (? ->> ?) ~ ? THEN (? ->> ?)::numeric END",
           s.attributes,
           ^jsonb_key,
           ^@numeric_text,
           s.attributes,
           ^jsonb_key
         )}
      ]
    )
  end

  defp order_by_field(query, %Field{source: {:attributes, jsonb_key}}, :asc) do
    from(s in query, order_by: [asc: fragment("? ->> ?", s.attributes, ^jsonb_key)])
  end

  defp order_by_field(query, %Field{source: {:attributes, jsonb_key}}, :desc) do
    from(s in query, order_by: [desc: fragment("? ->> ?", s.attributes, ^jsonb_key)])
  end
end
