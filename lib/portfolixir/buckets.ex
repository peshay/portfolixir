defmodule Portfolixir.Buckets do
  @moduledoc """
  Tag-based wealth scoping: buckets, assignments, and views (ADR-0018, FR-4).

  Buckets are overlapping tags on holdings. Assignment is depot-default +
  per-position override (with `:explicit_empty` distinct from `:inherit`); cash
  accounts carry their own bucket set. Views are global `{include | :all, exclude}`
  filters over buckets, with exclude winning.

  One bucket dimension is exclusive (ADR-0024): a depot/cash account carries at
  most one `"scope"`-dimension bucket (enforced here on assignment), while
  `"tag"` buckets stay free overlapping tags. The one-time portfolio migration
  seeds a scope bucket + view per portfolio: `seed_scope_buckets_at_head/1`
  through this context's writers, for callers on today's schema, and
  `seed_portfolio_scope_buckets/1` with `rollback_portfolio_scope_seed/1`,
  the immutable migration's own pair, frozen to its schema in
  `Portfolixir.Buckets.ScopeSeed` (#1042).

  This context is the **only** writer of the bucket/view tables, with that
  frozen pair as the one exception: plain SQL that only the migration runs.
  Its seed journals what the writers here journaled at its version, an
  assignment's new set with no before-image (the writers here add one since
  #953); its rollback journals only the bucket deletes and lets the foreign
  keys remove the links, unjournaled, as that version did. Every other write is born actor-first (ADR-0017):
  bucket-definition, assignment and view-definition writes are routed
  through `Journal.record/3` in the same `Ecto.Multi`, so each is
  attributable in the audit journal. View-definition writes were
  deliberately unjournaled until Sprint 16 (ADR-0018 §5 as amended; E25 S6,
  F45): a policy rule in force reads a view, so its definition is journaled
  with both bucket sets. Creating a view is the one unjournaled view write.
  The tables stay unarmed scope tables (`Portfolixir.Journal.Allowlist`).

  Resolution helpers delegate the algebra to the pure engine
  `Portfolixir.Engines.BucketResolution` (architecture D2/P3) — this context only
  loads the data the engine needs.
  """
  import Ecto.Query

  require Logger

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Buckets.Bucket
  alias Portfolixir.Buckets.CashAccountBucket
  alias Portfolixir.Buckets.PositionBucketOverride
  alias Portfolixir.Buckets.ScopeSeed
  alias Portfolixir.Buckets.SecuritiesAccountBucket
  alias Portfolixir.Buckets.View
  alias Portfolixir.Buckets.ViewDefinition
  alias Portfolixir.Buckets.ViewExcludeBucket
  alias Portfolixir.Buckets.ViewIncludeBucket
  alias Portfolixir.Catalog.Security
  alias Portfolixir.DryRun
  alias Portfolixir.Engines.BucketResolution
  alias Portfolixir.Input.Text
  alias Portfolixir.Journal
  alias Portfolixir.Journal.Serializer
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.Portfolios.SecuritiesAccount
  alias Portfolixir.Portfolios.Snapshot
  alias Portfolixir.Portfolios.Snapshots
  alias Portfolixir.Portfolios.Target
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Repo

  @scope_dimension "scope"
  @seed_name_suffix " (Portfolio)"
  @name_max_length 100

  # -- buckets (reads) -------------------------------------------------------

  def list_buckets, do: Repo.all(from(b in Bucket, order_by: [asc: b.name, asc: b.id]))

  def get_bucket(id), do: Repo.get(Bucket, id)

  def get_bucket!(id), do: Repo.get!(Bucket, id)

  @doc """
  The names of the buckets `ids` lists, keyed by id; a bucket that is gone is
  absent. One query, and none for an empty list.
  """
  @spec names_by_id([integer()]) :: %{optional(integer()) => String.t()}
  def names_by_id([]), do: %{}

  def names_by_id(ids) when is_list(ids) do
    from(b in Bucket, where: b.id in ^Enum.uniq(ids), select: {b.id, b.name})
    |> Repo.all()
    |> Map.new()
  end

  # -- buckets (journaled writes) --------------------------------------------

  @doc "Creates a bucket on behalf of `actor`; the insert and its journal entry commit together."
  def create_bucket(%Actor{} = actor, attrs) when is_map(attrs) do
    Multi.new()
    |> Multi.insert(:bucket, Bucket.changeset(%Bucket{}, attrs))
    |> Journal.record(actor, resource_type: "bucket", operation: :create, source: :bucket)
    |> Repo.transaction()
    |> case do
      {:ok, %{bucket: bucket}} -> {:ok, bucket}
      {:error, :bucket, %Ecto.Changeset{} = changeset, _} -> {:error, changeset}
    end
  end

  @doc "Updates a bucket on behalf of `actor` (journaled with the pre-image)."
  def update_bucket(%Actor{} = actor, %Bucket{} = bucket, attrs) when is_map(attrs) do
    Multi.new()
    |> Multi.update(:bucket, &Bucket.changeset(Journal.locked_row(&1), attrs))
    |> Journal.record(actor,
      resource_type: "bucket",
      operation: :update,
      source: :bucket,
      before: bucket
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{bucket: bucket}} -> {:ok, bucket}
      {:error, :bucket, %Ecto.Changeset{} = changeset, _} -> {:error, changeset}
      # The row was deleted before the write took its lock (E25 S6, F49).
      {:error, {:journal_lock, _}, :not_found, _} -> {:error, :not_found}
    end
  end

  @doc """
  Deletes a bucket on behalf of `actor` (ADR-0018 as amended, T-10; E25 S6,
  G19, G29), in one transaction.

  Every place the bucket sits is rewritten first, through its journaled
  writer, so each affected owner gets its own entry: every view that
  includes or excludes it (`set_view_buckets/4`, the view's prior and new
  sets), every depot default set and cash-account set
  (`set_depot_default_buckets/3`, `set_cash_account_buckets/3`), and every
  position override (`set_position_override/4`). **An override that loses
  its last bucket stays explicit-empty**: the position keeps "no buckets"
  and does not start inheriting its depot's set, so it enters no view it
  was not in. Then the bucket is deleted, journaled with its row and every
  membership it had (`memberships`) as the before-image. The foreign keys
  still cascade, as a backstop that finds nothing left to remove.

  The owners are locked before the bucket, the order every assignment
  writer takes them in; the bucket's `FOR UPDATE` lock then keeps a new
  membership from being added while they are rewritten. No new refusal: a
  bucket a policy rule's view reads is deleted as well, and the rewritten
  view is journaled. A bucket that is gone answers `{:error, :not_found}`.
  """
  def delete_bucket(%Actor{} = actor, %Bucket{id: bucket_id}) do
    fn ->
      lock_owners(memberships(bucket_id))

      with {:ok, bucket} <- lock_bucket(bucket_id),
           members = memberships(bucket_id),
           :ok <- lock_owners(members),
           :ok <- release_memberships(actor, bucket_id, members),
           {:ok, deleted} <- delete_bucket_row(actor, bucket, members) do
        deleted
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end
    |> Repo.transaction()
  end

  # Where a bucket sits: the views naming it, the owners carrying it.
  defp memberships(bucket_id) do
    %{
      view_include: owner_ids(ViewIncludeBucket, :view_id, bucket_id),
      view_exclude: owner_ids(ViewExcludeBucket, :view_id, bucket_id),
      depot_defaults: owner_ids(SecuritiesAccountBucket, :securities_account_id, bucket_id),
      cash_accounts: owner_ids(CashAccountBucket, :cash_account_id, bucket_id),
      position_overrides:
        Repo.all(
          from(o in PositionBucketOverride,
            where: o.bucket_id == ^bucket_id,
            distinct: true,
            order_by: [o.securities_account_id, o.security_id],
            select: %{securities_account_id: o.securities_account_id, security_id: o.security_id}
          )
        )
    }
  end

  defp owner_ids(schema, owner, bucket_id) do
    Repo.all(
      from(x in schema,
        where: x.bucket_id == ^bucket_id,
        distinct: true,
        order_by: field(x, ^owner),
        select: field(x, ^owner)
      )
    )
  end

  # Views, then cash accounts, then depots, each in id order, FOR NO KEY
  # UPDATE: the lock their writers take, which a booking's foreign-key check
  # does not wait on. A cash merge holds its accounts before it takes the
  # depots linked to them, so the other order deadlocked with it (#1694).
  defp lock_owners(members) do
    lock_rows(View, Enum.uniq(members.view_include ++ members.view_exclude))
    lock_rows(CashAccount, members.cash_accounts)

    lock_rows(
      SecuritiesAccount,
      Enum.uniq(
        members.depot_defaults ++ Enum.map(members.position_overrides, & &1.securities_account_id)
      )
    )

    :ok
  end

  defp lock_rows(_schema, []), do: []

  defp lock_rows(schema, ids) do
    Repo.all(
      from(r in schema,
        where: r.id in ^ids,
        order_by: r.id,
        lock: "FOR NO KEY UPDATE",
        select: r.id
      )
    )
  end

  defp lock_bucket(bucket_id) do
    case Repo.one(from(b in Bucket, where: b.id == ^bucket_id, lock: "FOR UPDATE")) do
      nil -> {:error, :not_found}
      bucket -> {:ok, bucket}
    end
  end

  defp release_memberships(actor, bucket_id, members) do
    views = Enum.uniq(members.view_include ++ members.view_exclude)

    [
      Enum.map(views, &fn -> release_view(actor, &1, bucket_id) end),
      Enum.map(members.depot_defaults, &fn -> release_depot(actor, &1, bucket_id) end),
      Enum.map(members.cash_accounts, &fn -> release_cash_account(actor, &1, bucket_id) end),
      Enum.map(members.position_overrides, &fn -> release_override(actor, &1, bucket_id) end)
    ]
    |> List.flatten()
    |> Enum.reduce_while(:ok, fn release, :ok ->
      case release.() do
        :ok -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  # A view deleted by another writer in the meantime took its links with it:
  # nothing is left to release.
  defp release_view(actor, view_id, bucket_id) do
    case Repo.get(View, view_id) do
      nil ->
        :ok

      view ->
        definition = ViewDefinition.of(Repo, view)

        set_view_buckets(
          actor,
          view,
          definition.include_bucket_ids -- [bucket_id],
          definition.exclude_bucket_ids -- [bucket_id]
        )
    end
  end

  defp release_depot(actor, securities_account_id, bucket_id) do
    actor
    |> write_depot_default_buckets(
      %SecuritiesAccount{id: securities_account_id},
      depot_default_bucket_ids(securities_account_id) -- [bucket_id],
      :exists
    )
    |> owner_gone_is_released()
  end

  defp release_cash_account(actor, cash_account_id, bucket_id) do
    actor
    |> write_cash_account_buckets(
      %CashAccount{id: cash_account_id},
      cash_account_bucket_ids(cash_account_id) -- [bucket_id],
      :exists
    )
    |> owner_gone_is_released()
  end

  # An account deleted by another writer in the meantime took its
  # memberships with it (E25 S6, G10): nothing is left to release.
  defp owner_gone_is_released({:error, :not_found}), do: :ok
  defp owner_gone_is_released(result), do: result

  # The override keeps its other buckets; one left with none is written as
  # explicit-empty, never cleared to inherit (T-10).
  defp release_override(actor, %{securities_account_id: sa_id, security_id: sec_id}, bucket_id) do
    case position_override(sa_id, sec_id) do
      {:explicit, bucket_ids} ->
        actor
        |> write_position_override(
          {%SecuritiesAccount{id: sa_id}, %Security{id: sec_id}},
          bucket_ids -- [bucket_id],
          :exists
        )
        |> owner_gone_is_released()

      # Cleared by another writer in the meantime: nothing names the bucket.
      _inherit_or_empty ->
        :ok
    end
  end

  defp delete_bucket_row(actor, bucket, members) do
    Multi.new()
    |> Multi.delete(:bucket, bucket)
    |> Journal.record(actor,
      resource_type: "bucket",
      operation: :delete,
      source: :bucket,
      before: bucket |> Serializer.snapshot() |> Map.put("memberships", members)
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{bucket: bucket}} -> {:ok, bucket}
      {:error, :bucket, %Ecto.Changeset{} = changeset, _} -> {:error, changeset}
    end
  end

  @doc """
  Finds the bucket named `name` (trimmed) or creates it as a free `"tag"`-
  dimension bucket on behalf of `actor` (journaled like any bucket create).
  Used by the import applier (ADR-0024 story 5): an entered tag that matches
  an existing bucket reuses it instead of erroring on the unique name.

  The lookup is dimension-safe (fix round): a name that belongs to an
  exclusive `"scope"`-dimension bucket is **not** reused as a tag — assigning
  a scope bucket as if it were a free tag would silently break the one-scope-
  bucket-per-account invariant. Returns `{:error, :name_taken_by_scope_bucket}`
  so callers can surface a clear message.
  """
  def ensure_tag_bucket(%Actor{} = actor, name) when is_binary(name) do
    trimmed = String.trim(name)

    # A name the text rule refuses is never looked up (K13): the create's
    # changeset answers it as a field error, before any statement runs.
    lookup =
      if Text.check(trimmed, max: @name_max_length) == :ok,
        do: Repo.get_by(Bucket, name: trimmed)

    case lookup do
      %Bucket{dimension: @scope_dimension} -> {:error, :name_taken_by_scope_bucket}
      %Bucket{} = bucket -> {:ok, bucket}
      nil -> create_bucket(actor, %{name: trimmed, dimension: "tag"})
    end
  end

  @doc """
  Pre-validates a tag-bucket name **before** any write, so an import can
  reject a bad tag in the preview instead of aborting the whole apply at the
  end (fix round). Mirrors exactly what `ensure_tag_bucket/2` would hit:
  the 100-character name limit and the scope-bucket name collision.
  """
  @spec validate_tag_bucket_name(String.t()) ::
          :ok
          | {:error, :name_too_long | :name_taken_by_scope_bucket | {:text, Text.refusal()}}
  def validate_tag_bucket_name(name) when is_binary(name) do
    trimmed = String.trim(name)

    # The text rule runs before the lookup (K13): a name it refuses is named
    # by its refusal and never bound into a query.
    case Text.check(trimmed, max: @name_max_length) do
      {:error, :too_long} ->
        {:error, :name_too_long}

      {:error, refusal} ->
        {:error, {:text, refusal}}

      :ok ->
        if match?(%Bucket{dimension: @scope_dimension}, Repo.get_by(Bucket, name: trimmed)),
          do: {:error, :name_taken_by_scope_bucket},
          else: :ok
    end
  end

  # -- depot default assignment (journaled) ----------------------------------

  @doc """
  Replaces the depot's default bucket set with `bucket_ids` on behalf of `actor`.
  Recorded as one aggregate `depot_bucket_assignment` journal entry, with the
  set as stored before and after the write (#953); resending the stored set
  journals nothing (G02).

  The depot row is locked first (E25 S6, G10), so two writers of one set
  take turns and the later one's set is the one stored. A depot deleted in
  the meantime answers `{:error, :not_found}`.
  """
  def set_depot_default_buckets(%Actor{} = actor, %SecuritiesAccount{} = depot, bucket_ids)
      when is_list(bucket_ids),
      do: write_depot_default_buckets(actor, depot, bucket_ids, :assign)

  defp write_depot_default_buckets(actor, %SecuritiesAccount{id: sa_id}, bucket_ids, check) do
    bucket_ids = Enum.uniq(bucket_ids)
    entries = Enum.map(bucket_ids, &%{securities_account_id: sa_id, bucket_id: &1})

    Multi.new()
    |> lock_owner(SecuritiesAccount, sa_id)
    |> Multi.run(:before_set, fn _repo, _changes -> {:ok, depot_set_image(sa_id)} end)
    |> validate_assignment(bucket_ids, check)
    |> Multi.delete_all(
      :clear,
      from(x in SecuritiesAccountBucket, where: x.securities_account_id == ^sa_id)
    )
    |> insert_all_step(:assign, SecuritiesAccountBucket, entries)
    |> Multi.run(:record, fn _repo, _changes -> {:ok, depot_set_image(sa_id)} end)
    |> Journal.record(actor,
      resource_type: "depot_bucket_assignment",
      operation: :update,
      source: :record,
      before_step: :before_set
    )
    |> Repo.transaction()
    |> normalize_assignment_result()
  end

  # #953: a depot's default set as its journal entry images it, the set as
  # stored, in id order. Read under the depot's lock it is the before-image;
  # read after the write, the after-image, so an unchanged set leaves no
  # entry (ADR-0017, G02).
  defp depot_set_image(sa_id),
    do: %{id: nil, securities_account_id: sa_id, bucket_ids: depot_default_bucket_ids(sa_id)}

  @doc "Bucket ids in a depot's default set."
  def depot_default_bucket_ids(securities_account_id) do
    Repo.all(
      from(x in SecuritiesAccountBucket,
        where: x.securities_account_id == ^securities_account_id,
        order_by: [asc: x.bucket_id],
        select: x.bucket_id
      )
    )
  end

  # -- cash-account assignment (journaled) -----------------------------------

  @doc """
  Replaces a cash account's bucket set with `bucket_ids` on behalf of `actor`.
  Recorded as one aggregate `cash_account_bucket_assignment` journal entry,
  with the set as stored before and after the write (#953); resending the
  stored set journals nothing (G02).

  The cash-account row is locked first (E25 S6, G10), as the depot writer
  locks its depot. A cash account deleted in the meantime answers
  `{:error, :not_found}`.
  """
  def set_cash_account_buckets(%Actor{} = actor, %CashAccount{} = cash_account, bucket_ids)
      when is_list(bucket_ids),
      do: write_cash_account_buckets(actor, cash_account, bucket_ids, :assign)

  defp write_cash_account_buckets(actor, %CashAccount{id: ca_id}, bucket_ids, check) do
    bucket_ids = Enum.uniq(bucket_ids)
    entries = Enum.map(bucket_ids, &%{cash_account_id: ca_id, bucket_id: &1})

    Multi.new()
    |> lock_owner(CashAccount, ca_id)
    |> Multi.run(:before_set, fn _repo, _changes -> {:ok, cash_set_image(ca_id)} end)
    |> validate_assignment(bucket_ids, check)
    |> Multi.delete_all(
      :clear,
      from(x in CashAccountBucket, where: x.cash_account_id == ^ca_id)
    )
    |> insert_all_step(:assign, CashAccountBucket, entries)
    |> Multi.run(:record, fn _repo, _changes -> {:ok, cash_set_image(ca_id)} end)
    |> Journal.record(actor,
      resource_type: "cash_account_bucket_assignment",
      operation: :update,
      source: :record,
      before_step: :before_set
    )
    |> Repo.transaction()
    |> normalize_assignment_result()
  end

  # #953: a cash account's set as its journal entry images it, as the depot's
  # is.
  defp cash_set_image(ca_id),
    do: %{id: nil, cash_account_id: ca_id, bucket_ids: cash_account_bucket_ids(ca_id)}

  @doc "Bucket ids assigned to a cash account."
  def cash_account_bucket_ids(cash_account_id) do
    Repo.all(
      from(x in CashAccountBucket,
        where: x.cash_account_id == ^cash_account_id,
        order_by: [asc: x.bucket_id],
        select: x.bucket_id
      )
    )
  end

  # -- one bucket on several accounts (journaled) ----------------------------

  @doc """
  Adds one bucket to, or takes it from, the set of each of `accounts` (depots
  and cash accounts) on behalf of `actor`: the accounts page's chip edit, for
  one account or for a depot and its cash account as a pair (#1694).

  Each account's own set is read under its lock, inside the transaction that
  writes it, so a bucket another writer put on one of them stays; a caller
  that sent the whole set it had seen would take it away. Each account whose
  set changes gets its own journal entry, as `set_depot_default_buckets/3`
  and `set_cash_account_buckets/3` write it.

  A change one account refuses is written on none and answers
  `{:error, {account, reason}}`, the reasons those of the two writers. Every
  account is locked before the first is read: cash accounts, then depots,
  each in id order, the order a cash merge and `delete_bucket/2` take them in.
  """
  @spec change_account_buckets(
          Actor.t(),
          [%SecuritiesAccount{} | %CashAccount{}],
          {:add | :remove, integer()}
        ) :: :ok | {:error, {%SecuritiesAccount{} | %CashAccount{}, atom()}}
  def change_account_buckets(%Actor{} = actor, accounts, {_add_or_remove, _bucket_id} = change)
      when is_list(accounts) do
    fn ->
      lock_rows(CashAccount, for(%CashAccount{id: id} <- accounts, do: id))
      lock_rows(SecuritiesAccount, for(%SecuritiesAccount{id: id} <- accounts, do: id))

      Enum.each(accounts, fn account ->
        with {:error, reason} <- change_own_set(actor, account, change),
             do: Repo.rollback({account, reason})
      end)
    end
    |> Repo.transaction()
    |> case do
      {:ok, :ok} -> :ok
      {:error, refused} -> {:error, refused}
    end
  end

  defp change_own_set(actor, %SecuritiesAccount{id: id} = depot, change),
    do: set_depot_default_buckets(actor, depot, changed(depot_default_bucket_ids(id), change))

  defp change_own_set(actor, %CashAccount{id: id} = cash, change),
    do: set_cash_account_buckets(actor, cash, changed(cash_account_bucket_ids(id), change))

  defp changed(bucket_ids, {:add, bucket_id}), do: bucket_ids ++ [bucket_id]
  defp changed(bucket_ids, {:remove, bucket_id}), do: bucket_ids -- [bucket_id]

  # -- per-position override (journaled) -------------------------------------

  @doc """
  Sets the per-position override for `(securities_account, security)` to
  `bucket_ids` on behalf of `actor`. An empty list records the **explicit-empty**
  state (deliberately no buckets), distinct from inheriting the depot default.

  Like the account paths, the override enforces the ADR-0024 exclusive
  dimension (fix round): at most one `"scope"`-dimension bucket per position,
  rejected with `{:error, :exclusive_bucket_conflict}` before anything is
  written — otherwise an override could double-count a position into two
  scope-scoped totals.

  The depot row is locked first (E25 S6, G10), so two override writes of
  one position leave one request's set, never the explicit-empty marker next
  to bucket rows. The security is held next, the order the hardened security
  delete takes (#919). A depot or a security deleted in the meantime answers
  `{:error, :not_found}`.

  Journaled with the override as stored before and after the write (#953):
  none before for an inheriting position, an empty set for explicit-empty.
  Resending the stored override journals nothing (G02).
  """
  def set_position_override(
        %Actor{} = actor,
        %SecuritiesAccount{} = depot,
        %Security{} = security,
        bucket_ids
      )
      when is_list(bucket_ids),
      do: write_position_override(actor, {depot, security}, bucket_ids, :assign)

  defp write_position_override(
         actor,
         {%SecuritiesAccount{id: sa_id}, %Security{id: sec_id}},
         bucket_ids,
         check
       ) do
    entries =
      case Enum.uniq(bucket_ids) do
        [] ->
          [%{securities_account_id: sa_id, security_id: sec_id, bucket_id: nil}]

        ids ->
          Enum.map(ids, &%{securities_account_id: sa_id, security_id: sec_id, bucket_id: &1})
      end

    Multi.new()
    |> lock_owner(SecuritiesAccount, sa_id)
    |> hold_security(sec_id)
    |> Multi.run(:before_override, fn _repo, _changes -> {:ok, override_image(sa_id, sec_id)} end)
    |> validate_assignment(bucket_ids, check)
    |> Multi.delete_all(:clear, position_override_query(sa_id, sec_id))
    |> Multi.insert_all(:assign, PositionBucketOverride, entries)
    |> Multi.run(:record, fn _repo, _changes -> {:ok, override_image(sa_id, sec_id)} end)
    |> Journal.record(actor,
      resource_type: "position_bucket_override",
      operation: :update,
      source: :record,
      before_step: :before_override
    )
    |> Repo.transaction()
    |> normalize_assignment_result()
  end

  @doc """
  Clears the per-position override, returning the position to **inherit** the
  depot default. Recorded as a `position_bucket_override` delete whose
  before-image is the override it removed (#953); clearing a position that
  already inherits removes nothing and journals nothing, bumping no derived
  basis (G02). Takes the depot's lock first, then holds the security, like the
  override writer (E25 S6, G10; #919).
  """
  def clear_position_override(
        %Actor{} = actor,
        %SecuritiesAccount{id: sa_id},
        %Security{id: sec_id}
      ) do
    Multi.new()
    |> lock_owner(SecuritiesAccount, sa_id)
    |> hold_security(sec_id)
    |> Multi.run(:before_override, fn _repo, _changes -> {:ok, override_image(sa_id, sec_id)} end)
    |> Multi.delete_all(:clear, position_override_query(sa_id, sec_id))
    |> Multi.run(:record, fn _repo, _changes ->
      {:ok, %{id: nil, securities_account_id: sa_id, security_id: sec_id}}
    end)
    |> Journal.record(actor,
      resource_type: "position_bucket_override",
      operation: :delete,
      source: :record,
      before_step: :before_override
    )
    |> Repo.transaction()
    |> normalize_assignment_result()
  end

  @doc """
  The override state for a position: `:inherit`, `:explicit_empty`, or
  `{:explicit, bucket_ids}` (ADR-0018).
  """
  def position_override(securities_account_id, security_id) do
    from(o in position_override_query(securities_account_id, security_id),
      order_by: [asc: o.bucket_id],
      select: o.bucket_id
    )
    |> Repo.all()
    |> classify_override({securities_account_id, security_id})
  end

  # #953: a position's override as its journal entry images it: none for an
  # inheriting position, an empty set for explicit-empty, else the set as
  # stored, in id order.
  defp override_image(sa_id, sec_id) do
    case position_override(sa_id, sec_id) do
      :inherit ->
        nil

      :explicit_empty ->
        %{id: nil, securities_account_id: sa_id, security_id: sec_id, bucket_ids: []}

      {:explicit, bucket_ids} ->
        %{id: nil, securities_account_id: sa_id, security_id: sec_id, bucket_ids: bucket_ids}
    end
  end

  @doc "The resolved effective bucket ids for a position (override wins over depot default)."
  def effective_position_buckets(securities_account_id, security_id) do
    BucketResolution.effective_position_buckets(
      position_override(securities_account_id, security_id),
      depot_default_bucket_ids(securities_account_id)
    )
  end

  # -- views (reads) ---------------------------------------------------------

  def list_views, do: Repo.all(from(v in View, order_by: [asc: v.name, asc: v.id]))

  def get_view(id), do: Repo.get(View, id)

  def get_view!(id), do: Repo.get!(View, id)

  @doc """
  The pure filter for a view:
  `{:ok, %{include: :all | [bucket_id], exclude: [bucket_id]}}`.
  Feed it to `Portfolixir.Engines.BucketResolution.holdings_matching_view/2`.

  A vanished view returns `{:error, :view_not_found}` instead of raising
  (fix round): a stale view id — deleted in another tab between check and
  use — must degrade at the caller, never crash an async render or turn an
  API 404 into a 500.
  """
  def view_filter(view_id) do
    case Repo.get(View, view_id) do
      nil ->
        {:error, :view_not_found}

      view ->
        include =
          if view.include_all do
            :all
          else
            Repo.all(
              from(x in ViewIncludeBucket, where: x.view_id == ^view_id, select: x.bucket_id)
            )
          end

        exclude =
          Repo.all(
            from(x in ViewExcludeBucket, where: x.view_id == ^view_id, select: x.bucket_id)
          )

        {:ok, %{include: include, exclude: exclude}}
    end
  end

  # -- views (writes) -----------------------------------------------------------
  #
  # A view's definition is what a policy rule in force reads (ADR-0049 §1),
  # so every write that changes one is journaled under `resource_type: "view"`
  # with the whole definition — the row and both bucket sets
  # (`Portfolixir.Buckets.ViewDefinition`) — as its before- and after-image,
  # read under the view row's lock in the writing transaction (ADR-0018 §5 as
  # amended in Sprint 16; E25 S6, F45). The journal seam bumps every
  # portfolio's data version in the same transaction: which holdings a view
  # reaches is itself what changed. Creating a view stays unjournaled: no
  # rule can read a view before it exists, and its first edit's before-image
  # is the view as created.

  @doc "Creates a view. Actor-first for signature uniformity; a new view reaches no rule yet."
  def create_view(%Actor{} = _actor, attrs) when is_map(attrs) do
    %View{}
    |> View.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a view's name or `include_all`, journaled with the view's whole
  definition before and after (F45). A view that is gone answers
  `{:error, :not_found}`.
  """
  def update_view(%Actor{} = actor, %View{id: view_id}, attrs) when is_map(attrs) do
    Multi.new()
    |> lock_view(view_id, :edit)
    |> Multi.update(:view, &View.changeset(&1.locked_view, attrs))
    |> Multi.run(:definition, fn repo, %{view: view} -> {:ok, ViewDefinition.of(repo, view)} end)
    |> Journal.record(actor,
      resource_type: "view",
      operation: :update,
      source: :definition,
      before_step: :before_definition
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{view: view}} -> {:ok, view}
      {:error, :locked_view, :not_found, _changes} -> {:error, :not_found}
      {:error, :view, %Ecto.Changeset{} = changeset, _changes} -> {:error, changeset}
    end
  end

  # The view's row under the lock its write takes, and its definition as it
  # stands under that lock: the before-image of the write.
  defp lock_view(multi, view_id, write) do
    multi
    |> Multi.run(:locked_view, fn repo, _changes ->
      case repo.one(view_lock_query(view_id, write)) do
        nil -> {:error, :not_found}
        view -> {:ok, view}
      end
    end)
    |> Multi.run(:before_definition, fn repo, %{locked_view: view} ->
      {:ok, ViewDefinition.of(repo, view)}
    end)
  end

  # The lock the write itself takes: a delete FOR UPDATE, an edit of the row
  # or its sets FOR NO KEY UPDATE, which a plan's or a rule's foreign-key
  # check on the view does not wait on.
  defp view_lock_query(view_id, :delete),
    do: from(v in View, where: v.id == ^view_id, lock: "FOR UPDATE")

  defp view_lock_query(view_id, :edit),
    do: from(v in View, where: v.id == ^view_id, lock: "FOR NO KEY UPDATE")

  @doc """
  Deletes a view, journaled with its whole definition — the row and both
  bucket sets — as the before-image (F45). The plans scoped to the view
  (ADR-0027) and its depot snapshots are deleted first, one journaled entry
  per row, targets included (F43). A view that is gone answers
  `{:error, :not_found}`.
  """
  def delete_view(%Actor{} = actor, %View{} = view) do
    # ADR-0049 §8: a view a policy rule reads — as its evaluation context or
    # as its subject — is protected, and the answer names the rules.
    case PolicyRules.referencing(:view, view.id) do
      [] -> delete_unreferenced_view(actor, view)
      rules -> {:error, {:policy_rules, rules}}
    end
  end

  @doc """
  The dry run of `delete_view/2` (Sprint 25 X1, #894; plan D-4): the real
  delete, run in a transaction that always rolls back
  (`Portfolixir.DryRun`). Answers `{:ok, removed}`, per kind (the view, its
  include and exclude bucket-set rows, the target plans scoped to it and
  their targets, its depot snapshots) the count and the ids the delete
  would remove, or the refusal the delete would answer. Writes nothing.
  """
  def dry_run_delete_view(%Actor{} = actor, %View{} = view) do
    DryRun.run(view_delete_kinds(), fn -> delete_view(actor, view) end)
  end

  @doc """
  `delete_view/2` held to `held_to:`, the answer of its dry run the screen
  showed (Sprint 26 V4, #894; `Portfolixir.DryRun.held_to/3`):
  `{:ok, removed}` when the delete removes exactly those ids, otherwise
  nothing is deleted and the answer is `{:error, {:changed, removed}}`.
  """
  def delete_view(%Actor{} = actor, %View{} = view, held_to: expected) do
    DryRun.held_to(view_delete_kinds(), expected, fn -> delete_view(actor, view) end)
  end

  # The kinds of row a view's delete reaches.
  defp view_delete_kinds do
    [
      views: View,
      view_include_buckets: ViewIncludeBucket,
      view_exclude_buckets: ViewExcludeBucket,
      target_plans: TargetPlan,
      targets: Target,
      depot_snapshots: Snapshot
    ]
  end

  # E25 S6, F43: the rows scoped to the view go first, each through its
  # journaled writer — every plan with its targets, every depot snapshot —
  # then the view, whose entry carries both bucket sets; the cascades stay as
  # a backstop that finds nothing left. The view is locked first, so no plan
  # or snapshot lands on it in between.
  defp delete_unreferenced_view(actor, %View{id: view_id}) do
    fn ->
      with {:ok, _view} <- lock_view_row(view_id),
           {:ok, _} <- Targets.delete_plans_for_view(actor, view_id),
           :ok <- delete_view_snapshots(actor, view_id),
           {:ok, deleted} <- delete_view_row(actor, view_id) do
        deleted
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end
    |> Repo.transaction()
  end

  defp lock_view_row(view_id) do
    case Repo.one(view_lock_query(view_id, :delete)) do
      nil -> {:error, :not_found}
      view -> {:ok, view}
    end
  end

  defp delete_view_snapshots(actor, view_id) do
    from(s in Snapshot, where: s.view_id == ^view_id, order_by: s.id, lock: "FOR UPDATE")
    |> Repo.all()
    |> Enum.reduce_while(:ok, fn snapshot, :ok ->
      case Snapshots.delete_snapshot(actor, snapshot) do
        {:ok, _} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp delete_view_row(actor, view_id) do
    Multi.new()
    |> lock_view(view_id, :delete)
    |> Multi.delete(:view, fn %{locked_view: view} ->
      view
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.foreign_key_constraint(:id,
        name: :policy_rules_view_id_fkey,
        message: "is read by a policy rule"
      )
      |> Ecto.Changeset.foreign_key_constraint(:id,
        name: :policy_rule_versions_subject_view_id_fkey,
        message: "is read by a policy rule"
      )
    end)
    |> Journal.record(actor,
      resource_type: "view",
      operation: :delete,
      source: :view,
      before_step: :before_definition
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{view: deleted}} -> {:ok, deleted}
      {:error, :locked_view, :not_found, _changes} -> {:error, :not_found}
      {:error, :view, changeset, _changes} -> {:error, changeset}
    end
  end

  @doc """
  Replaces a view's include and exclude bucket sets in one transaction, so a
  view never observes a half-applied filter, journaled with the view's whole
  definition before and after (F45); resending the same sets journals
  nothing. A view that is gone answers `{:error, :not_found}`.

  Option `include_all:` (a boolean) sets the view's include-all flag in the
  same locked, journaled transaction (H44): the bucket picker saves the
  flag and both sets as one write, so a refused set (a bucket deleted
  meanwhile) leaves the flag as it was too, and a save journals one entry.
  """
  def set_view_buckets(%Actor{} = actor, %View{id: view_id}, include_ids, exclude_ids, opts \\ [])
      when is_list(include_ids) and is_list(exclude_ids) and is_list(opts) do
    # A bucket named twice counts once, as in the sibling writers (E25 S4,
    # F12): the join tables hold each (view, bucket) pair once.
    include_ids = Enum.uniq(include_ids)
    exclude_ids = Enum.uniq(exclude_ids)

    include_entries = Enum.map(include_ids, &%{view_id: view_id, bucket_id: &1})
    exclude_entries = Enum.map(exclude_ids, &%{view_id: view_id, bucket_id: &1})

    # The buckets are checked under the view's lock and read FOR SHARE (E25
    # S6 review round, M2), as the assignment writers check theirs: a bucket
    # deleted meanwhile answers `{:error, :bucket_ids}`, never a foreign-key
    # error from the insert.
    Multi.new()
    |> lock_view(view_id, :edit)
    |> validate_assignment(include_ids ++ exclude_ids, :exists)
    |> put_include_all(Keyword.fetch(opts, :include_all))
    |> Multi.delete_all(:clear_in, from(x in ViewIncludeBucket, where: x.view_id == ^view_id))
    |> Multi.delete_all(:clear_ex, from(x in ViewExcludeBucket, where: x.view_id == ^view_id))
    |> insert_all_step(:include, ViewIncludeBucket, include_entries)
    |> insert_all_step(:exclude, ViewExcludeBucket, exclude_entries)
    |> Multi.run(:definition, fn repo, %{view: view} ->
      {:ok, ViewDefinition.of(repo, view)}
    end)
    |> Journal.record(actor,
      resource_type: "view",
      operation: :update,
      source: :definition,
      before_step: :before_definition
    )
    |> Repo.transaction()
    |> case do
      {:ok, _} -> :ok
      {:error, :locked_view, :not_found, _} -> {:error, :not_found}
      {:error, _, reason, _} -> {:error, reason}
    end
  end

  # The view as the write leaves it: the locked row, with its include-all flag
  # set under the same lock when the caller passes one (H44).
  defp put_include_all(multi, :error),
    do: Multi.run(multi, :view, fn _repo, %{locked_view: view} -> {:ok, view} end)

  defp put_include_all(multi, {:ok, include_all}) when is_boolean(include_all) do
    Multi.update(multi, :view, fn %{locked_view: view} ->
      View.changeset(view, %{include_all: include_all})
    end)
  end

  # -- view scope (read seam for analytics, #444) ----------------------------

  @doc """
  Loads a reusable scope for `portfolio_id` under `view_id`. With `view_id == nil`
  it returns `:unscoped` (everything is in scope, so analytics stay byte-identical
  to the unscoped path). Otherwise it bulk-loads — in a fixed number of queries —
  the view filter plus the portfolio's depot defaults, position overrides, and
  cash-account assignments, so subsequent membership checks need no further
  queries. The membership decision itself is the pure
  `Portfolixir.Engines.BucketResolution` (architecture D2/P3): this function is
  the shell that injects the data.

  A vanished `view_id` returns `{:error, :view_not_found}` (fix round) so the
  analytics caller can degrade instead of crashing on a stale id.
  """
  @spec load_scope(integer(), integer() | nil) ::
          :unscoped | map() | {:error, :view_not_found}
  def load_scope(_portfolio_id, nil), do: :unscoped

  def load_scope(portfolio_id, view_id) do
    case view_filter(view_id) do
      {:error, :view_not_found} = error ->
        error

      {:ok, view} ->
        %{
          view: view,
          depot_defaults: depot_defaults_for_portfolio(portfolio_id),
          overrides: overrides_for_portfolio(portfolio_id),
          cash: cash_assignments_for_portfolio(portfolio_id)
        }
    end
  end

  @doc """
  Loads a reusable **instance-wide** scope for `view_id` (ADR-0024): the same
  shape as `load_scope/2` but spanning every depot, position override, and cash
  account, so a cross-portfolio valuation can check membership without a
  portfolio filter. With `view_id == nil` it returns `:unscoped` (the
  "everything" scope — every account matches). A vanished `view_id` returns
  `{:error, :view_not_found}` (fix round).
  """
  @spec load_global_scope(integer() | nil) ::
          :unscoped | map() | {:error, :view_not_found}
  def load_global_scope(nil), do: :unscoped

  def load_global_scope(view_id) do
    case view_filter(view_id) do
      {:error, :view_not_found} = error ->
        error

      {:ok, view} ->
        %{
          view: view,
          depot_defaults: all_depot_defaults(),
          overrides: all_overrides(),
          cash: all_cash_assignments()
        }
    end
  end

  @doc """
  The instance-wide assignment maps a surface composes "where is this bucket
  used" from (issue 802): `depot_defaults` and `cash` map an account id to
  its bucket ids, `overrides` maps `{securities_account_id, security_id}` to
  `:inherit`, `:explicit_empty` or `{:explicit, bucket_ids}` — the same data
  `load_global_scope/1` hands the membership resolution, without a view.
  """
  @spec global_assignments() :: %{
          depot_defaults: %{integer() => [integer()]},
          cash: %{integer() => [integer()]},
          overrides: %{
            {integer(), integer()} => :inherit | :explicit_empty | {:explicit, [integer()]}
          }
        }
  def global_assignments do
    %{
      depot_defaults: all_depot_defaults(),
      overrides: all_overrides(),
      cash: all_cash_assignments()
    }
  end

  @doc """
  Reports whether the scope's **included** buckets overlap on any account: a
  depot or cash account carrying more than one included bucket (exclude wins,
  so excluded buckets never count). Returned as data for UI badges — computed
  from the already-loaded scope, no extra queries. The unscoped "everything"
  scope has no include set and reports no overlap. Overlap is account-level
  (depot defaults and cash assignments); a view whose buckets overlap still
  counts every account exactly once (deduplication is by construction).
  """
  @spec scope_overlap(:unscoped | map()) :: %{
          overlapping?: boolean(),
          securities_account_ids: [integer()],
          cash_account_ids: [integer()]
        }
  def scope_overlap(:unscoped) do
    %{overlapping?: false, securities_account_ids: [], cash_account_ids: []}
  end

  def scope_overlap(scope) when is_map(scope) do
    depot_ids = overlapping_owner_ids(scope.depot_defaults, scope.view)
    cash_ids = overlapping_owner_ids(scope.cash, scope.view)

    %{
      overlapping?: depot_ids != [] or cash_ids != [],
      securities_account_ids: depot_ids,
      cash_account_ids: cash_ids
    }
  end

  @doc """
  Whether the scope matches at least one account or overridden position
  (always true when unscoped or `include: :all`). Computed from the already-
  loaded scope, no extra queries. Drives the "matches no accounts" hint
  (fix round): a view whose include set is empty — or whose included buckets
  are no longer assigned anywhere — should say so instead of showing a silent
  zero total.
  """
  @spec scope_matches_any_account?(:unscoped | map()) :: boolean()
  def scope_matches_any_account?(:unscoped), do: true

  def scope_matches_any_account?(%{view: %{include: :all}}), do: true

  def scope_matches_any_account?(scope) when is_map(scope) do
    in_view? = &BucketResolution.in_view?(scope.view, &1)

    Enum.any?(scope.depot_defaults, fn {_owner, bucket_ids} -> in_view?.(bucket_ids) end) or
      Enum.any?(scope.cash, fn {_owner, bucket_ids} -> in_view?.(bucket_ids) end) or
      Enum.any?(scope.overrides, fn
        {_position, {:explicit, bucket_ids}} -> in_view?.(bucket_ids)
        {_position, _state} -> false
      end)
  end

  @doc "Whether the security position `{sa_id, sec_id}` is in `scope` (always true when unscoped)."
  @spec position_in_scope?(:unscoped | map(), integer(), integer()) :: boolean()
  def position_in_scope?(:unscoped, _sa_id, _sec_id), do: true

  def position_in_scope?(scope, sa_id, sec_id) when is_map(scope) do
    override = Map.get(scope.overrides, {sa_id, sec_id}, :inherit)

    effective =
      BucketResolution.effective_position_buckets(
        override,
        Map.get(scope.depot_defaults, sa_id, [])
      )

    BucketResolution.in_view?(scope.view, effective)
  end

  @doc "Whether the cash account is in `scope` (always true when unscoped)."
  @spec cash_in_scope?(:unscoped | map(), integer()) :: boolean()
  def cash_in_scope?(:unscoped, _cash_account_id), do: true

  def cash_in_scope?(scope, cash_account_id) when is_map(scope) do
    BucketResolution.in_view?(scope.view, Map.get(scope.cash, cash_account_id, []))
  end

  # -- portfolio -> scope-bucket seed (ADR-0024, epic story 2) ----------------

  @doc """
  Seeds the ADR-0024 portfolio migration at head, for the
  `portfolixir.seed_scope_buckets` task and any other caller on today's
  schema: per existing portfolio one exclusive-dimension ("scope") bucket plus
  one editable view including exactly that bucket, and assigns each of the
  portfolio's depots and cash accounts to the bucket (pre-existing tag
  assignments are kept, not replaced).

  Seeded buckets and views carry the portfolio id in `source_portfolio_id`, so
  the seed is **idempotent**: a portfolio that has them gets no second pair,
  and only its accounts that carry no scope bucket yet are assigned.
  Naming is collision-safe (fix round): a taken portfolio name falls back to
  `"<name> (Portfolio)"`, then `"<name> (Portfolio 2)"` and so on until a name
  free among **both** buckets and views is found; over-long portfolio names
  are truncated to fit the 100-character bucket/view limit before suffixing.

  An account that already carries a **different** scope bucket is skipped
  (never crashed on) and counted in `skipped_existing_scope` — its existing
  scope assignment is the user's decision and wins.

  Every write goes through this context's writers: the bucket and view
  changesets validate the names, and bucket creations and account
  assignments are journaled under `actor` per ADR-0017 (the buckets table is
  guard-armed), each invalidating derived values inside its own transaction;
  creating a view is not journaled (ADR-0018 §5). Each write commits on
  its own, so no lock is held from one account to the next.

  Returns `{:ok, %{buckets_created: n, views_created: n, accounts_tagged: n,
  skipped_existing_scope: n}}`; a re-run over a fully seeded instance returns
  all zeros. A failed write stops the seed and reports **which portfolio**
  failed: `{:error, %{portfolio_id: id, portfolio_name: name, reason: reason}}`.
  What committed before it stays, and a re-run picks up where it stopped.

  The migration does not call this: it calls `seed_portfolio_scope_buckets/1`,
  frozen to the migration's own schema.
  """
  def seed_scope_buckets_at_head(%Actor{} = actor) do
    empty = %{
      buckets_created: 0,
      views_created: 0,
      accounts_tagged: 0,
      skipped_existing_scope: 0
    }

    from(p in Portfolio, order_by: [asc: p.id])
    |> Repo.all()
    |> Enum.reduce_while({:ok, empty}, fn portfolio, {:ok, acc} ->
      case seed_portfolio(actor, portfolio, acc) do
        {:ok, acc} ->
          {:cont, {:ok, acc}}

        {:error, reason} ->
          {:halt,
           {:error, %{portfolio_id: portfolio.id, portfolio_name: portfolio.name, reason: reason}}}
      end
    end)
  end

  @doc """
  The migration `20260712130000_seed_portfolio_scope_buckets`'s seed: the
  same bucket, view and assignments as `seed_scope_buckets_at_head/1`, in the
  same journal shape, written by `Portfolixir.Buckets.ScopeSeed` in plain SQL
  over that migration's columns, in one transaction (#1042). It is correct at
  that version, where no derived value exists, so it invalidates none and
  validates no name beyond the bound. **Callers on today's schema use
  `seed_scope_buckets_at_head/1`.**

  Referenced from the immutable migration — keep this signature stable.
  """
  def seed_portfolio_scope_buckets(%Actor{} = actor), do: ScopeSeed.seed(Repo, actor)

  @doc """
  The migration `20260712130000_seed_portfolio_scope_buckets`'s `down`, and
  nothing else calls it: deletes every bucket and view that carries a
  `source_portfolio_id` marker, journaling each bucket delete under `actor`
  with its row as before and after null (#1378), and forgets a dismissed
  migration notice.
  Written by `Portfolixir.Buckets.ScopeSeed` in plain SQL over that
  migration's columns (#1042).

  The links go with the foreign keys, unjournaled, as they did at that
  version, and user-created buckets, views and assignments are untouched.
  One known limit: a position override whose only bucket is a seeded one
  loses its last row and so reads as inherit, where `delete_bucket/2` keeps
  it explicit-empty.

  Referenced from the immutable migration — keep this signature stable.
  """
  def rollback_portfolio_scope_seed(%Actor{} = actor), do: ScopeSeed.rollback(Repo, actor)

  @doc """
  What the ADR-0024 portfolio migration created (for the one-time UI notice):
  the seeded buckets and views, each carrying its `source_portfolio_id`.
  `migrated?` is false once the seed was rolled back or never ran.
  """
  def migration_summary do
    buckets = seeded(Bucket)
    views = seeded(View)
    %{migrated?: buckets != [] or views != [], buckets: buckets, views: views}
  end

  defp seeded(schema) do
    Repo.all(from(r in schema, where: not is_nil(r.source_portfolio_id), order_by: [asc: r.id]))
  end

  defp seed_portfolio(%Actor{} = actor, %Portfolio{} = portfolio, acc) do
    with {:ok, bucket, acc} <- ensure_seeded_bucket(actor, portfolio, acc),
         {:ok, acc} <- ensure_seeded_view(portfolio, bucket, acc) do
      tag_portfolio_accounts(actor, portfolio, bucket, acc)
    end
  end

  defp ensure_seeded_bucket(%Actor{} = actor, %Portfolio{} = portfolio, acc) do
    case Repo.get_by(Bucket, source_portfolio_id: portfolio.id) do
      %Bucket{} = bucket ->
        {:ok, bucket, acc}

      nil ->
        with {:ok, bucket} <- create_seeded_bucket(actor, portfolio) do
          {:ok, bucket, %{acc | buckets_created: acc.buckets_created + 1}}
        end
    end
  end

  # Mirrors `create_bucket/2` (journaled insert) but stamps the seed marker,
  # which is deliberately not castable from attrs.
  defp create_seeded_bucket(%Actor{} = actor, %Portfolio{} = portfolio) do
    changeset =
      Bucket.changeset(%Bucket{source_portfolio_id: portfolio.id}, %{
        name: seed_bucket_name(portfolio),
        dimension: @scope_dimension
      })

    Multi.new()
    |> Multi.insert(:bucket, changeset)
    |> Journal.record(actor, resource_type: "bucket", operation: :create, source: :bucket)
    |> Repo.transaction()
    |> case do
      {:ok, %{bucket: bucket}} -> {:ok, bucket}
      {:error, _step, reason, _changes} -> {:error, reason}
    end
  end

  defp ensure_seeded_view(%Portfolio{} = portfolio, %Bucket{} = bucket, acc) do
    if Repo.get_by(View, source_portfolio_id: portfolio.id) do
      {:ok, acc}
    else
      with :ok <- create_seeded_view(portfolio, bucket) do
        {:ok, %{acc | views_created: acc.views_created + 1}}
      end
    end
  end

  # The view and its single include link commit together; creating a view is
  # not journaled (ADR-0018 §5). The seeded view is a plain view — fully
  # editable, no system special-casing. The view prefers the bucket's exact
  # name (the pair reads as one unit); only a view-name collision — e.g. an
  # earlier partial seed plus a user view created in between — falls to the
  # numbered variants.
  defp create_seeded_view(%Portfolio{} = portfolio, %Bucket{} = bucket) do
    changeset =
      View.changeset(%View{source_portfolio_id: portfolio.id}, %{
        name: seed_view_name(bucket),
        include_all: false
      })

    Multi.new()
    |> Multi.insert(:view, changeset)
    |> Multi.insert(:include, fn %{view: view} ->
      %ViewIncludeBucket{view_id: view.id, bucket_id: bucket.id}
    end)
    |> Repo.transaction()
    |> case do
      {:ok, _changes} -> :ok
      {:error, _step, reason, _changes} -> {:error, reason}
    end
  end

  # The seeded bucket name must be free among buckets AND views, so the view
  # created right after it can carry the same name.
  defp seed_bucket_name(%Portfolio{name: name}) do
    available_name(name, fn candidate ->
      not Repo.exists?(from(b in Bucket, where: b.name == ^candidate)) and
        not Repo.exists?(from(v in View, where: v.name == ^candidate))
    end)
  end

  defp seed_view_name(%Bucket{name: name}) do
    available_name(name, fn candidate ->
      not Repo.exists?(from(v in View, where: v.name == ^candidate))
    end)
  end

  # Collision-safe seed naming (fix round): the name itself, then
  # "<name> (Portfolio)", then "<name> (Portfolio 2)", "<name> (Portfolio 3)",
  # … — each with the base truncated so the whole candidate fits the
  # 100-character bucket/view name limit. The numbered tail is unbounded, so a
  # free name always exists and the seed can never abort on naming.
  defp available_name(base, free?) do
    base = String.trim(base)

    [fit_name(base, ""), fit_name(base, @seed_name_suffix)]
    |> Stream.concat(
      Stream.map(Stream.iterate(2, &(&1 + 1)), &fit_name(base, " (Portfolio #{&1})"))
    )
    |> Enum.find(free?)
  end

  # Counted in code points, as the name bound counts it (E25 S4, R2).
  defp fit_name(base, suffix) do
    Text.truncate(base, max(@name_max_length - Text.codepoint_length(suffix), 1)) <> suffix
  end

  defp tag_portfolio_accounts(%Actor{} = actor, %Portfolio{id: pid}, %Bucket{} = bucket, acc) do
    depots = Repo.all(from(sa in SecuritiesAccount, where: sa.portfolio_id == ^pid))
    cash_accounts = Repo.all(from(ca in CashAccount, where: ca.portfolio_id == ^pid))

    depots
    |> Enum.map(&{&1, depot_default_bucket_ids(&1.id)})
    |> Enum.concat(Enum.map(cash_accounts, &{&1, cash_account_bucket_ids(&1.id)}))
    |> Enum.reduce_while({:ok, acc}, fn {account, current_ids}, {:ok, acc} ->
      case tag_account(account, bucket, current_ids, actor) do
        {:ok, :tagged} ->
          {:cont, {:ok, %{acc | accounts_tagged: acc.accounts_tagged + 1}}}

        {:ok, :skipped_existing_scope} ->
          {:cont, {:ok, %{acc | skipped_existing_scope: acc.skipped_existing_scope + 1}}}

        {:ok, :already_tagged} ->
          {:cont, {:ok, acc}}

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  # Adds the seeded scope bucket to the account's existing set. Idempotent:
  # already-tagged accounts are skipped. An account that already carries a
  # DIFFERENT scope bucket is skipped too (fix round) — the exclusive-dimension
  # rejection is expected there, not a crash: the user's existing scope
  # assignment wins over the seed.
  defp tag_account(account, %Bucket{id: bucket_id}, current_ids, %Actor{} = actor) do
    if bucket_id in current_ids do
      {:ok, :already_tagged}
    else
      case set_account_buckets(actor, account, current_ids ++ [bucket_id]) do
        :ok -> {:ok, :tagged}
        {:error, :exclusive_bucket_conflict} -> {:ok, :skipped_existing_scope}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  defp set_account_buckets(actor, %SecuritiesAccount{} = depot, ids),
    do: set_depot_default_buckets(actor, depot, ids)

  defp set_account_buckets(actor, %CashAccount{} = cash, ids),
    do: set_cash_account_buckets(actor, cash, ids)

  # -- helpers ---------------------------------------------------------------

  defp all_depot_defaults do
    from(x in SecuritiesAccountBucket, select: {x.securities_account_id, x.bucket_id})
    |> Repo.all()
    |> group_owner_ids()
  end

  defp all_cash_assignments do
    from(x in CashAccountBucket, select: {x.cash_account_id, x.bucket_id})
    |> Repo.all()
    |> group_owner_ids()
  end

  defp all_overrides do
    from(o in PositionBucketOverride,
      select: {o.securities_account_id, o.security_id, o.bucket_id}
    )
    |> Repo.all()
    |> classify_grouped_overrides()
  end

  # Owners (depot or cash-account ids) whose bucket set intersects the view's
  # include set in more than one bucket. Excluded buckets never count (exclude
  # wins); under `include: :all` every non-excluded bucket is included.
  defp overlapping_owner_ids(assignments, view) do
    assignments
    |> Enum.filter(fn {_owner, bucket_ids} -> included_bucket_count(view, bucket_ids) > 1 end)
    |> Enum.map(fn {owner, _bucket_ids} -> owner end)
    |> Enum.sort()
  end

  defp included_bucket_count(%{include: include, exclude: exclude}, bucket_ids) do
    bucket_ids
    |> Enum.uniq()
    |> Enum.reject(&(&1 in exclude))
    |> Enum.count(&(include == :all or &1 in include))
  end

  defp depot_defaults_for_portfolio(portfolio_id) do
    from(x in SecuritiesAccountBucket,
      join: sa in SecuritiesAccount,
      on: sa.id == x.securities_account_id,
      where: sa.portfolio_id == ^portfolio_id,
      select: {x.securities_account_id, x.bucket_id}
    )
    |> Repo.all()
    |> group_owner_ids()
  end

  defp cash_assignments_for_portfolio(portfolio_id) do
    from(x in CashAccountBucket,
      join: ca in CashAccount,
      on: ca.id == x.cash_account_id,
      where: ca.portfolio_id == ^portfolio_id,
      select: {x.cash_account_id, x.bucket_id}
    )
    |> Repo.all()
    |> group_owner_ids()
  end

  defp overrides_for_portfolio(portfolio_id) do
    from(o in PositionBucketOverride,
      join: sa in SecuritiesAccount,
      on: sa.id == o.securities_account_id,
      where: sa.portfolio_id == ^portfolio_id,
      select: {o.securities_account_id, o.security_id, o.bucket_id}
    )
    |> Repo.all()
    |> classify_grouped_overrides()
  end

  defp classify_grouped_overrides(rows) do
    rows
    |> Enum.group_by(fn {sa, sec, _b} -> {sa, sec} end, fn {_sa, _sec, b} -> b end)
    |> Map.new(fn {key, bucket_ids} -> {key, classify_override(bucket_ids, key)} end)
  end

  defp group_owner_ids(rows) do
    Enum.group_by(rows, fn {owner, _bucket} -> owner end, fn {_owner, bucket} -> bucket end)
  end

  # Resolves the raw override bucket-id rows for one position into its assignment
  # state. A single NULL row is the explicit-empty marker; the marker must never
  # coexist with real bucket rows — the writers replace a position's set under
  # its depot's lock (E25 S6, G10), so a mixed set is damage. It is logged and
  # read as explicit-empty, the state that adds no bucket (fail closed): one
  # damaged row neither raises in every view-scoped read nor lets the
  # position into a view through a bucket its owner may have removed.
  defp classify_override([], _position), do: :inherit
  defp classify_override([nil], _position), do: :explicit_empty

  defp classify_override(bucket_ids, {securities_account_id, security_id}) do
    if Enum.any?(bucket_ids, &is_nil/1) do
      Logger.warning(
        "position_bucket_overrides holds the explicit-empty marker next to bucket rows " <>
          "for securities account #{securities_account_id} and security #{security_id}; " <>
          "read as explicit-empty"
      )

      :explicit_empty
    else
      {:explicit, bucket_ids}
    end
  end

  # E25 S6 (#891), G10: the first step of every assignment writer. The owning
  # depot or cash account is locked before its set is read or replaced, so
  # two writers of one set take turns and the later one replaces the earlier
  # one's set instead of merging with it. FOR NO KEY UPDATE, the lock
  # `delete_bucket/2` takes on the same owners in the same order: it excludes
  # every other writer of the set without making a booking's foreign-key
  # check on the account wait. An owner deleted in the meantime answers
  # `{:error, :not_found}` before anything is written.
  defp lock_owner(multi, schema, owner_id) do
    Multi.run(multi, :owner, fn repo, _changes ->
      from(o in schema, where: o.id == ^owner_id, lock: "FOR NO KEY UPDATE", select: o.id)
      |> repo.one()
      |> case do
        nil -> {:error, :not_found}
        id -> {:ok, id}
      end
    end)
  end

  # #919: the position's security is held after its depot — the order the
  # hardened security delete and the security merge take (ADR-0050 §10) —
  # FOR KEY SHARE, which only the security's delete or a change of its key
  # waits on. A security deleted in the meantime answers `{:error,
  # :not_found}` before anything is written or journaled, instead of failing
  # the insert at its foreign key.
  defp hold_security(multi, security_id) do
    Multi.run(multi, :security, fn repo, _changes ->
      from(s in Security, where: s.id == ^security_id, lock: "FOR KEY SHARE", select: s.id)
      |> repo.one()
      |> case do
        nil -> {:error, :not_found}
        id -> {:ok, id}
      end
    end)
  end

  # Checks the requested buckets under the owner's lock, reading them FOR
  # SHARE, so a bucket deleted or re-dimensioned while the set is written is
  # refused here rather than failing the insert: every bucket must exist
  # (`{:error, :bucket_ids}`, a clean 422), and at most one may belong to
  # the exclusive "scope" dimension (ADR-0024, `{:error,
  # :exclusive_bucket_conflict}`), so scope-scoped totals always add up.
  #
  # `:exists` checks existence only (E25 S6 review round): a bucket delete
  # releasing the bucket from a set skips the scope count (G19), since
  # removing a bucket cannot add a conflict and a set stored before the rule
  # held for overrides must not block a delete that only shrinks it; a
  # view's include and exclude sets carry no exclusive rule at all (M2).
  defp validate_assignment(multi, bucket_ids, check) do
    ids = Enum.uniq(bucket_ids)

    Multi.run(multi, :buckets, fn repo, _changes ->
      dimensions =
        repo.all(
          from(b in Bucket,
            where: b.id in ^ids,
            order_by: b.id,
            lock: "FOR SHARE",
            select: b.dimension
          )
        )

      cond do
        length(dimensions) < length(ids) ->
          {:error, :bucket_ids}

        check == :assign and Enum.count(dimensions, &(&1 == @scope_dimension)) > 1 ->
          {:error, :exclusive_bucket_conflict}

        true ->
          {:ok, ids}
      end
    end)
  end

  defp position_override_query(sa_id, sec_id) do
    from(o in PositionBucketOverride,
      where: o.securities_account_id == ^sa_id and o.security_id == ^sec_id
    )
  end

  # insert_all with an empty list is a no-op step (keeps the Multi shape uniform).
  defp insert_all_step(multi, _name, _schema, []), do: multi

  defp insert_all_step(multi, name, schema, entries),
    do: Multi.insert_all(multi, name, schema, entries)

  defp normalize_assignment_result({:ok, _changes}), do: :ok
  defp normalize_assignment_result({:error, _step, reason, _changes}), do: {:error, reason}
end
