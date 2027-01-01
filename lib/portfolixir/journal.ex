defmodule Portfolixir.Journal do
  @moduledoc """
  Append-only audit journal for financial writes (ADR-0017, FR-28).

  This is the **only** module that writes `audit_journal`, with two
  exceptions: `Portfolixir.Tax.BuiltinSeed` and `Portfolixir.Buckets.ScopeSeed`,
  the code two immutable migrations call, frozen to those migrations' schemas
  (#1015, #1042). They write their entries as plain SQL naming the journal's
  columns at their version, because this module follows today's schema and a
  column added later would stop the migration. The list is held to those two
  by `test/invariants/raw_journal_writers_test.exs`.

  A context routes a financial write through `record/3`, which appends the
  journal insert to the caller's `Ecto.Multi` so the business write and its
  journal entry commit in one database transaction — both or neither.

  `record/3` also sets the transaction-local `portfolixir.journal_actor` session
  variable that the per-table guard trigger requires (and resets it in a final
  step, so a stale actor cannot leak across the Ecto SQL sandbox's outer
  transaction). Until a context is armed, no guard trigger exists; `record/3` is
  still the correct seam to journal that context's writes.

  The read surface (`list_entries/1`) default-filters to real (non-scenario)
  writes; pass `include_scenarios: true` to include persisted what-if entries.
  What a page shows is bounded in bytes as well as in entries:
  `list_entries(images: false)` reads the entries without their snapshots, and
  `load_images/2` adds the snapshots that fit one page (#1503).
  """
  import Ecto.Query

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.DeltaCursor
  alias Portfolixir.Derived.Invalidation
  alias Portfolixir.Journal.Entry
  alias Portfolixir.Journal.Serializer
  alias Portfolixir.Repo

  @actor_setting "portfolixir.journal_actor"

  # A decoded snapshot and its JSON answer take up to about 90 bytes of heap
  # for each byte stored (a list of one-letter texts is the worst measured), so
  # a page of 4 MiB stays inside the 512 MiB one process may hold
  # (`Portfolixir.HeapCap`), and one of 8 MiB does not.
  @max_image_bytes 4 * 1024 * 1024

  # Measuring reads every snapshot of the page inside the database, at about
  # 150 MB a second: a page of the largest writes takes longer than the pool's
  # default 15 seconds.
  @measure_timeout 60_000

  @head_fields Entry.__schema__(:fields) -- [:before, :after]

  @doc """
  Appends an audit-journal step to `multi`, recording one entry for the write
  produced by the `:source` step.

  Options:

    * `:resource_type` (required) — stable string code, e.g. `"transaction"`.
    * `:operation` (required) — one of `Entry.operations/0`.
    * `:source` (required) — the name of the `Ecto.Multi` step whose result is
      the written record; its serialized form becomes `after` and supplies
      `resource_id`. A `delete` stores `after: nil` whatever its step
      returns (ADR-0017, amendment of 2026-11-04): after a delete nothing
      stands, and the deleted record is the entry's `before`.
    * `:before` — the prior record/changeset-data struct (for `update`/`delete`);
      serialized into `before`. Defaults to `nil` (creates).
    * `:before_step` — instead of `:before`, the name of an earlier Multi step
      whose result is the prior image, for an aggregate the write reads
      inside its own transaction (a view's definition, E25 S6, F45; a bucket
      assignment's set, #953).
    * `:resource_id` — the id the entry is filed under when the `:source`
      record is an aggregate without one of its own (a security's quotes are
      filed under the security's id, E25 S6); defaults to the record's `id`.
    * `:scenario_id` — marks a persisted what-if write; defaults to `nil` (real).
    * `:journal_step` — the Multi step name for the insert; defaults to
      `:journal_entry`.

  Returns the augmented `Ecto.Multi`. The actor is set first (so the guard
  trigger sees it during the business write) and reset last.

  An `update` whose record equals its `:before` snapshot changed nothing and
  records no entry: the step answers `:unchanged` (E25 S6, G02). So does a
  `delete` whose before-image, read by its `:before_step` under the write's
  lock, is none: there was nothing to delete (#953, a position override
  cleared where the position already inherits). So does a `create` whose insert
  yielded to a row another writer stored first (`on_conflict: :nothing`, which
  answers a row without an id): it wrote nothing, and its caller goes on with
  the stored row.

  **The before-image is read under a lock** (E25 S6, F49). When `:before` is
  a stored row (a schema struct with an id) of an `update`, a `delete` or an
  `upsert`, a step `{:journal_lock, journal_step}` runs first — right after
  the actor is set, ahead of the business write — and re-reads that row under
  the lock the write itself takes (`FOR NO KEY UPDATE` for an update or an
  upsert, `FOR UPDATE` for a delete). The re-read row, not the struct the
  caller read earlier outside the transaction, is the entry's before-image,
  and a business step builds its changeset on it through `locked_row/2`; an
  `update`'s after-image is the row re-read after the write, as stored. Two
  writers acting on one read therefore chain in the journal (the second's
  before-image is the first's after-image) instead of both claiming the same
  prior state. A row that is gone by then fails the lock step with
  `:not_found`, before anything is written: the transaction answers
  `{:error, {:journal_lock, step}, :not_found, changes}`. An upsert's prior
  row that is gone leaves no before-image instead: the upsert inserts it
  afresh.
  """
  @spec record(Multi.t(), Actor.t(), keyword()) :: Multi.t()
  def record(%Multi{} = multi, %Actor{} = actor, opts) when is_list(opts) do
    resource_type = Keyword.fetch!(opts, :resource_type)
    operation = Keyword.fetch!(opts, :operation)
    source = Keyword.fetch!(opts, :source)
    before = Keyword.get(opts, :before)
    scenario_id = Keyword.get(opts, :scenario_id)
    journal_step = Keyword.get(opts, :journal_step, :journal_entry)
    filed_under = Keyword.get(opts, :resource_id)
    lock_step = lock_step(operation, before, journal_step)
    imaged? = Keyword.has_key?(opts, :before_step)
    image_step = Keyword.get(opts, :before_step) || lock_step

    multi
    |> Multi.prepend(lock_before_multi(lock_step, operation, before))
    |> Multi.prepend(set_actor_multi(actor))
    |> Multi.run(journal_step, fn repo, changes ->
      before = locked_before(changes, image_step, before)
      record = stored_after(repo, operation, lock_step, Map.fetch!(changes, source))

      if unchanged?(operation, before, record, imaged?) do
        {:ok, :unchanged}
      else
        id = if filed_under, do: to_string(filed_under), else: resource_id(record)
        insert_entry(repo, actor, {operation, resource_type, id}, record, before, scenario_id)
      end
    end)
    |> Multi.run(:derived_invalidation, fn repo, changes ->
      # ADR-0032 §3.4 / ADR-0039 I5: the data version of every basis this
      # write can affect is bumped here, inside the writing transaction, so no
      # read after a committed write can be served a pre-write derived value.
      # A write kind the resolver does not know widens to "every portfolio"
      # rather than to none.
      # #851: the before-image rides along, so an edit that MOVES a record
      # (a transaction to another security or portfolio) also bumps what the
      # record used to affect — the radius is the union of both images.
      # An update that changed nothing (no entry, G02) changes no derived
      # value either, so it bumps nothing (E25 S6 review round, M3).
      if Map.fetch!(changes, journal_step) == :unchanged do
        {:ok, :unchanged}
      else
        Invalidation.after_write(
          repo,
          resource_type,
          Map.fetch!(changes, source),
          locked_before(changes, image_step, before)
        )

        {:ok, :invalidated}
      end
    end)
    |> Multi.run(:journal_reset_actor, fn repo, _changes -> reset_actor(repo) end)
  end

  @doc """
  The row the lock step of `journal_step` re-read under its lock (F49), for a
  business step to build its changeset on: `Multi.update(:x,
  &Schema.changeset(Journal.locked_row(&1), attrs))`. The changeset then
  starts from the stored row, as the before-image does, not from the
  caller's earlier read.
  """
  @spec locked_row(map(), atom()) :: struct()
  def locked_row(changes, journal_step \\ :journal_entry),
    do: Map.fetch!(changes, {:journal_lock, journal_step})

  @doc """
  Lists journal entries, newest first. Filters (all optional):
  `:resource_type`, `:resource_id`, `:actor_type`, `:operation`, `:limit`.
  By default only real writes are returned; `include_scenarios: true` adds
  persisted what-if entries.

  Option `:since` (a `Portfolixir.DeltaCursor` cursor, Sprint 24 J2) keeps
  the entries after the cut, compared to the microsecond the entries are
  stamped with. Option `:order` is `:desc` (the default: newest first, the
  page) or `:asc` (oldest first, by `inserted_at` and then the id: the API's
  paged delta, K17).

  Option `images: false` leaves `before` and `after` unread, for a page that
  adds them with `load_images/2`.
  """
  @spec list_entries(keyword()) :: [Entry.t()]
  def list_entries(opts \\ []) when is_list(opts) do
    Entry
    |> filter_scenarios(opts[:include_scenarios])
    |> filter_eq(:resource_type, opts[:resource_type])
    |> filter_eq(:resource_id, opts[:resource_id])
    |> filter_eq(:actor_type, opts[:actor_type])
    |> filter_eq(:operation, opts[:operation])
    |> filter_since(opts[:since])
    |> order_entries(Keyword.get(opts, :order, :desc))
    |> maybe_limit(opts[:limit])
    |> select_images(Keyword.get(opts, :images, true))
    |> Repo.all()
  end

  @doc """
  Adds `before` and `after` to one page of entries read with `images: false`,
  as many as fit `max_bytes` of JSON together (#1503, N-26). The smallest
  entries are added first, so a large one never costs a small one its
  snapshots; among equals the page's order decides. An entry left out keeps
  both snapshots `nil` and says why in `omitted`: the bytes of each
  (`before_bytes`, `after_bytes`; `nil` for a snapshot the entry does not
  have) and `fits_alone`, whether a page of this entry only would carry them.

  The sizes are measured in the database, before a snapshot is loaded.
  """
  @spec load_images([Entry.t()], pos_integer()) :: [Entry.t()]
  def load_images(entries, max_bytes \\ @max_image_bytes) when is_list(entries) do
    sizes = entries |> Enum.map(& &1.id) |> image_sizes()
    images = entries |> fitting(sizes, max_bytes) |> images()

    Enum.map(entries, fn entry ->
      case Map.fetch(images, entry.id) do
        {:ok, {before, after_image}} -> %{entry | before: before, after: after_image}
        :error -> %{entry | omitted: omitted(Map.fetch!(sizes, entry.id), max_bytes)}
      end
    end)
  end

  defp image_sizes(ids) do
    from(e in Entry,
      where: e.id in ^ids,
      select:
        {e.id,
         {fragment("octet_length(?::text)", e.before), fragment("octet_length(?::text)", e.after)}}
    )
    |> Repo.all(timeout: @measure_timeout)
    |> Map.new()
  end

  defp fitting(entries, sizes, max_bytes) do
    entries
    |> Enum.map(&{&1.id, total(sizes[&1.id])})
    |> Enum.sort_by(fn {_id, bytes} -> bytes end)
    |> Enum.reduce_while({[], 0}, fn {id, bytes}, {ids, sum} ->
      if sum + bytes <= max_bytes,
        do: {:cont, {[id | ids], sum + bytes}},
        else: {:halt, {ids, sum}}
    end)
    |> elem(0)
  end

  defp images(ids) do
    from(e in Entry, where: e.id in ^ids, select: {e.id, {e.before, e.after}})
    |> Repo.all()
    |> Map.new()
  end

  defp omitted({before_bytes, after_bytes} = sizes, max_bytes) do
    %{
      before_bytes: before_bytes,
      after_bytes: after_bytes,
      fits_alone: total(sizes) <= max_bytes
    }
  end

  defp total({before_bytes, after_bytes}), do: (before_bytes || 0) + (after_bytes || 0)

  defp select_images(query, true), do: query
  defp select_images(query, false), do: select(query, [e], struct(e, ^@head_fields))

  defp insert_entry(
         repo,
         %Actor{} = actor,
         {operation, resource_type, id},
         record,
         before,
         scenario_id
       ) do
    {actor_type, actor_label} = Actor.to_columns(actor)

    attrs = %{
      actor_type: actor_type,
      actor_label: actor_label,
      operation: operation,
      resource_type: resource_type,
      resource_id: id,
      before: Serializer.snapshot(before),
      after: after_image(operation, record),
      scenario_id: scenario_id
    }

    %Entry{}
    |> Entry.changeset(attrs)
    |> repo.insert()
  end

  # `after` is what stands after the write (ADR-0017, amendment of
  # 2026-11-04, #1378). After a delete nothing does, whatever the business
  # step returned: a row delete's step returns the deleted row, which
  # repeated `before`, and a set's delete returns the emptied set. Set here,
  # for every writer at once, so none can store either shape again.
  defp after_image(:delete, _record), do: nil
  defp after_image(_operation, record), do: Serializer.snapshot(record)

  defp set_actor_multi(%Actor{} = actor) do
    Multi.run(Multi.new(), :journal_set_actor, fn repo, _changes ->
      {type, label} = Actor.to_columns(actor)
      payload = if label, do: type <> ":" <> label, else: type
      # set_config/3 is the parameterizable form of `SET LOCAL` (is_local = true),
      # so the actor value is bound, never string-interpolated into SQL.
      repo.query!("SELECT set_config($1, $2, true)", [@actor_setting, payload])
      {:ok, payload}
    end)
  end

  defp reset_actor(repo) do
    repo.query!("SELECT set_config($1, NULL, true)", [@actor_setting])
    {:ok, :reset}
  end

  # F49: only a stored row of an update, a delete or an upsert is re-read
  # under a lock; an aggregate (a map, a struct without a table or an id)
  # keeps the image its caller built. A struct can exist while its module is
  # not loaded yet (a literal needs no call), and function_exported?/3 is
  # false for such a module, so it is loaded first (#936).
  defp lock_step(operation, %schema{id: id}, journal_step)
       when operation in [:update, :delete, :upsert] and not is_nil(id) do
    if ecto_schema?(schema) and schema.__schema__(:source) != nil,
      do: {:journal_lock, journal_step},
      else: nil
  end

  defp lock_step(_operation, _before, _journal_step), do: nil

  defp ecto_schema?(module),
    do: Code.ensure_loaded?(module) and function_exported?(module, :__schema__, 1)

  defp lock_before_multi(nil, _operation, _before), do: Multi.new()

  # The lock is the one the write itself takes, only earlier: an update of
  # non-key columns holds FOR NO KEY UPDATE, so a booking's foreign-key check
  # (KEY SHARE) on the row does not wait for it; a delete holds FOR UPDATE.
  defp lock_before_multi(step, :delete, before),
    do: lock_row_multi(step, before, from(r in before.__struct__, lock: "FOR UPDATE"), :not_found)

  # An upsert whose prior row is gone inserts it afresh: its before-image is
  # then none, not an error.
  defp lock_before_multi(step, :upsert, before),
    do: lock_row_multi(step, before, from(r in before.__struct__, lock: "FOR NO KEY UPDATE"), nil)

  defp lock_before_multi(step, :update, before),
    do:
      lock_row_multi(
        step,
        before,
        from(r in before.__struct__, lock: "FOR NO KEY UPDATE"),
        :not_found
      )

  defp lock_row_multi(step, %{id: id}, query, when_gone) do
    Multi.run(Multi.new(), step, fn repo, _changes ->
      case {repo.one(from(r in query, where: r.id == ^id)), when_gone} do
        {nil, nil} -> {:ok, nil}
        {nil, :not_found} -> {:error, :not_found}
        {row, _when_gone} -> {:ok, row}
      end
    end)
  end

  defp locked_before(_changes, nil, before), do: before
  defp locked_before(changes, step, _before), do: Map.fetch!(changes, step)

  # An update's after-image is the row as stored: the struct Ecto returns is
  # the caller's read with the changes applied, which misses what another
  # writer changed in between.
  defp stored_after(repo, :update, step, %schema{id: id} = record) when not is_nil(step),
    do: repo.get(schema, id) || record

  defp stored_after(_repo, _operation, _step, record), do: record

  # An update whose after-image equals its before-image changed nothing: a
  # valid changeset without changes is not written (Ecto returns the row
  # untouched), and it leaves no entry either (E25 S6, G02). A real change
  # keeps ADR-0017's full before and after snapshots.
  defp unchanged?(:update, before, record, _imaged?) when not is_nil(before),
    do: Serializer.snapshot(before) == Serializer.snapshot(record)

  # A delete whose own write read its before-image under its lock
  # (`:before_step`) and found none deleted nothing: no entry, and no derived
  # basis bumped (#953, G02). A delete given no image at all keeps its entry.
  defp unchanged?(:delete, nil, _record, true = _imaged?), do: true

  # An insert that yielded to a stored row (`on_conflict: :nothing`): every row
  # Ecto inserts comes back with its id.
  defp unchanged?(:create, _before, %schema{id: nil}, _imaged?), do: ecto_schema?(schema)

  defp unchanged?(_operation, _before, _record, _imaged?), do: false

  defp resource_id(%{id: id}) when not is_nil(id), do: to_string(id)
  defp resource_id(_record), do: nil

  defp filter_scenarios(query, true), do: query
  defp filter_scenarios(query, _), do: where(query, [e], is_nil(e.scenario_id))

  defp filter_eq(query, _field, nil), do: query
  defp filter_eq(query, field, value), do: where(query, [e], field(e, ^field) == ^value)

  defp filter_since(query, nil), do: query

  defp filter_since(query, cursor),
    do:
      DeltaCursor.after_cursor(query, dynamic([e], e.inserted_at), cursor,
        precision: :microsecond
      )

  defp order_entries(query, :desc), do: order_by(query, [e], desc: e.inserted_at, desc: e.id)
  defp order_entries(query, :asc), do: order_by(query, [e], asc: e.inserted_at, asc: e.id)

  defp maybe_limit(query, nil), do: query
  defp maybe_limit(query, n) when is_integer(n) and n > 0, do: limit(query, ^n)
end
