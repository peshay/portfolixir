defmodule Portfolixir.Portfolios.Targets do
  @moduledoc """
  Stored target weights (SOLL) per portfolio, view and classification category
  (ADR-0020), organised into named plan versions (ADR-0027).

  This is the persistence side of the SOLL/IST workflow: a portfolio's desired
  allocation lives in Portfolixir instead of an external document, so
  `Portfolixir.Portfolios.Allocation` can compute drift from a single call.

  Since ADR-0020 a SOLL plan **belongs to a view**. Targets are keyed by their
  `(portfolio, view, classification)` **plan** (`Portfolixir.Portfolios.TargetPlan`).
  The `view` option (a `%View{}`, a view id, or `nil`) selects the plan;
  **`view: nil` is the Gesamt/Total plan** — today's portfolio-wide behaviour
  and the default for every function here.

  **The cash target is the view's, not a plan version's** (ADR-0027, note of
  2026-12-05; R-136): it is stored once per `(portfolio, view)`, on that
  view's row without a classification, and applies to every tree and every
  plan version of the view. `get_cash_target/2` and `set_cash_target/4` take
  a view and nothing else; no version carries one, a copy copies none, and
  deleting a version leaves it. The column `cash_target_weight` on a tree's
  plan rows is dead storage since Sprint 37: nothing reads or writes it
  there, and a planned migration may drop it from those rows.

  Since ADR-0027 a plan is a **named version** with a status (`active` /
  `draft` / `archived`). View-addressed reads and writes resolve the **active**
  plan of the scope; pass `plan:` (a `%TargetPlan{}` or id) to address a
  specific version instead — that is how a draft is edited while the active
  plan keeps steering the SOLL surface. `duplicate_plan/3` copies a plan into a
  draft; `activate_plan/2` swaps it in, archiving the previously active plan in
  the same transaction.

  Every write is journaled (ADR-0017, FR-28): the tables are guard-armed, all
  write functions are actor-first, and each row write commits together with its
  `audit_journal` entry.
  """

  import Ecto.Query

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Buckets.View
  alias Portfolixir.Classifications
  alias Portfolixir.Input.BoundedDecimal
  alias Portfolixir.Input.Text
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.Portfolios.Target
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Repo

  # -- reads -------------------------------------------------------------------

  @doc """
  Lists a portfolio's targets for one plan. Pass `classification_id:` to scope to
  one tree and `view:` to select the **active** plan (default `nil` = the Gesamt
  plan), or `plan:` to read a specific plan version (e.g. a draft).

  Loads **only** the addressed plan's targets.

  Option `:changed_since` (a naive-UTC cut, FR-38 / #830) keeps the rows that
  changed strictly after it — the delta read — where a row counts as changed
  when the row itself OR its plan was updated after the cut. The plan half is
  what makes the delta honest: activating another plan version swaps the
  steering rows without touching a single one of them.
  """
  def list_targets(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    portfolio_id
    |> scoped_query(opts)
    |> where([t], is_nil(t.security_id))
    |> filter_classification(Keyword.get(opts, :classification_id))
    |> filter_changed_since(Keyword.get(opts, :changed_since))
    |> order_by([t], asc: t.classification_id, asc: t.category_id)
    |> select([t], t)
    |> Repo.all()
  end

  @doc """
  Fetches a single **category** target for `category_id` within the addressed
  plan (default `view: nil` = the active Gesamt plan; `plan:` addresses a
  specific version), or `nil`. Position rows (ADR-0030) are excluded — read them
  with `list_position_targets/2` / `get_position_target/4`.
  """
  def get_target(portfolio_id, category_id, opts \\ [])
      when is_integer(portfolio_id) and is_integer(category_id) do
    portfolio_id
    |> scoped_query(opts)
    |> where([t], t.category_id == ^category_id and is_nil(t.security_id))
    |> select([t], t)
    |> Repo.one()
  end

  @doc """
  Lists a portfolio's **position** targets (ADR-0030, #481): the rows that carry
  a `security_id`, i.e. SOLL weights on individual securities under a category.
  Same scoping options as `list_targets/2` (`classification_id:`, `view:`,
  `plan:`).

  Each row's virtual `:stale` flag is populated (#481 fix round): `true` when
  the security no longer sits under the stored category in that classification
  (reassigned elsewhere or unassigned). A stale row keeps counting where it was
  filed — re-filing it is the operator's move; the flag only surfaces it.

  Each row's `:security` association is preloaded (one batched query, no
  per-row lookup) so serializers can name the position without a second fetch.

  A caller that already holds a classification's category data (the allocation
  breakdown does) can pass `lookup: {classification_id, security_categories,
  categories}` so the stale annotation reuses it instead of re-deriving the
  category map per call (#481 slice 2a fix round, perf). Without the option the
  lookups are built here as before.
  """
  def list_position_targets(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    portfolio_id
    |> scoped_query(opts)
    |> where([t], not is_nil(t.security_id))
    |> filter_classification(Keyword.get(opts, :classification_id))
    |> filter_changed_since(Keyword.get(opts, :changed_since))
    |> order_by([t], asc: t.classification_id, asc: t.category_id, asc: t.security_id)
    |> select([t], t)
    |> Repo.all()
    |> Repo.preload(:security)
    |> annotate_stale(preloaded_lookups(opts))
  end

  @doc """
  The set of security ids carrying at least one position-level SOLL target row
  (ADR-0030), across all plan versions. Used by the import ladder's
  config-at-risk warning and pre-apply inverse check (ADR-0029 §2).
  """
  def security_ids_with_position_targets do
    from(t in Target, where: not is_nil(t.security_id), distinct: true, select: t.security_id)
    |> Repo.all()
    |> MapSet.new()
  end

  @doc """
  Fetches a single **position** target for `(category_id, security_id)` within
  the addressed plan (ADR-0030), or `nil`.
  """
  def get_position_target(portfolio_id, category_id, security_id, opts \\ [])
      when is_integer(portfolio_id) and is_integer(category_id) and is_integer(security_id) do
    portfolio_id
    |> scoped_query(opts)
    |> where([t], t.category_id == ^category_id and t.security_id == ^security_id)
    |> select([t], t)
    |> Repo.one()
  end

  @doc """
  Computes a category's **effective** target (ADR-0030, #481) within the
  addressed plan, or `nil` when the category has neither an explicit category
  target nor any position targets.

  Positions are the source of truth: when position rows exist, their **sum** is
  the effective steering number; otherwise the explicit category-row weight is
  used. Both the explicit weight and the position sum are returned, and
  `:conflict` is `true` when both are present and disagree, so a mismatch is
  **surfaced, never silently dropped** (the target-consistency advisory). Fields:

    * `:category_id`
    * `:explicit` — the category-row weight, or `nil`;
    * `:position_sum` — the sum of the category's position rows, or `nil` when
      it has none;
    * `:effective` — the resolved steering weight (position sum wins);
    * `:conflict` — `true` when explicit and position sum both exist and differ;
    * `:has_stale` — `true` when any of the category's position rows is stale
      (its security no longer sits under this category — #481 fix round). The
      stale row still counts in `:position_sum`; the flag surfaces it.
  """
  def effective_target(portfolio_id, category_id, opts \\ [])
      when is_integer(portfolio_id) and is_integer(category_id) do
    explicit = get_target(portfolio_id, category_id, opts)

    positions =
      portfolio_id
      |> scoped_query(opts)
      |> where([t], t.category_id == ^category_id and not is_nil(t.security_id))
      |> Repo.all()
      |> annotate_stale()

    build_effective(category_id, explicit, positions)
  end

  @doc """
  The effective target roll-up (ADR-0030) for **every category that carries
  position targets** within the addressed plan, one `effective_target/3` map per
  category (in `list_position_targets/2` order). Categories steered only at the
  category level are not included — read those with `list_targets/2`.
  """
  def effective_targets(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    portfolio_id
    |> list_position_targets(opts)
    |> Enum.map(& &1.category_id)
    |> Enum.uniq()
    |> Enum.map(&effective_target(portfolio_id, &1, opts))
    |> Enum.reject(&is_nil/1)
  end

  defp build_effective(category_id, explicit, positions) do
    explicit_weight = explicit && explicit.target_weight

    position_sum =
      case positions do
        [] -> nil
        rows -> Enum.reduce(rows, Decimal.new(0), &Decimal.add(&2, &1.target_weight))
      end

    effective = position_sum || explicit_weight

    if is_nil(effective) do
      nil
    else
      %{
        category_id: category_id,
        explicit: explicit_weight,
        position_sum: position_sum,
        effective: effective,
        conflict:
          not is_nil(position_sum) and not is_nil(explicit_weight) and
            not Decimal.equal?(position_sum, explicit_weight),
        has_stale: Enum.any?(positions, & &1.stale)
      }
    end
  end

  # An injected `lookup: {classification_id, security_categories, categories}`
  # (from a caller that already loaded the classification's category data)
  # becomes a preloaded per-classification stale lookup; anything else means
  # "derive everything here" (#481 slice 2a fix round, perf).
  defp preloaded_lookups(opts) do
    case Keyword.get(opts, :lookup) do
      {classification_id, security_categories, categories}
      when is_integer(classification_id) and is_map(security_categories) and is_list(categories) ->
        %{classification_id => {security_categories, ancestor_sets(categories)}}

      _none ->
        %{}
    end
  end

  # Populates each position row's virtual `:stale` flag (#481 fix round): a row
  # is stale when its security's CURRENT assignment in the row's classification
  # no longer sits under the stored category. Rows keep their query order; the
  # per-classification lookups are built once per classification in the batch
  # (reusing a preloaded lookup when the caller injected one). A vanished
  # classification (unresolvable lookup) marks its rows stale rather than
  # crashing — the row is then by definition steering nothing current.
  defp annotate_stale(rows, preloaded \\ %{})

  defp annotate_stale([], _preloaded), do: []

  defp annotate_stale(rows, preloaded) do
    lookups =
      rows
      |> Enum.map(& &1.classification_id)
      |> Enum.uniq()
      |> Map.new(fn classification_id ->
        {classification_id,
         Map.get_lazy(preloaded, classification_id, fn -> stale_lookup(classification_id) end)}
      end)

    Enum.map(rows, fn row ->
      %{row | stale: stale?(row, Map.fetch!(lookups, row.classification_id))}
    end)
  end

  defp stale_lookup(classification_id) do
    case Classifications.security_category_map(classification_id) do
      {:ok, security_categories} ->
        {security_categories, ancestor_sets(Classifications.list_categories(classification_id))}

      {:error, :not_found} ->
        :missing
    end
  end

  defp stale?(_row, :missing), do: true

  defp stale?(row, {security_categories, ancestor_sets}) do
    not position_under_category?(
      row.security_id,
      row.category_id,
      security_categories,
      ancestor_sets
    )
  end

  # A target query scoped to the addressed plan: the active plan for the view
  # (default `view: nil` = Gesamt), or a specific `plan:` version. Callers add
  # the category / security filters. The first binding is always the target, so
  # category-only clauses read `[t]` in both branches.
  defp scoped_query(portfolio_id, opts) do
    case plan_ref(opts) do
      nil ->
        Target
        |> join(:inner, [t], p in TargetPlan, on: p.id == t.plan_id)
        |> where([t, p], t.portfolio_id == ^portfolio_id and p.status == "active")
        |> filter_plan_view(view_id(Keyword.get(opts, :view)))

      plan_id ->
        Target
        |> where([t], t.plan_id == ^plan_id and t.portfolio_id == ^portfolio_id)
    end
  end

  @doc """
  Lists a portfolio's plan versions (ADR-0027), active first, then drafts and
  archived plans, each group oldest-first. Filters (all optional):
  `classification_id:` scopes to one tree; `view:` scopes to one view's plans
  where `nil` means the Gesamt scope (pass the key to filter — omitting it
  returns plans across all views).
  """
  def list_plans(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    from(p in TargetPlan, where: p.portfolio_id == ^portfolio_id)
    |> filter_plan_classification_option(opts)
    |> filter_plan_view_option(opts)
    |> order_by(
      [p],
      asc: fragment("CASE ? WHEN 'active' THEN 0 WHEN 'draft' THEN 1 ELSE 2 END", p.status),
      asc: p.inserted_at,
      asc: p.id
    )
    |> Repo.all()
  end

  @doc """
  Fetches one plan version by id (or passes a loaded `%TargetPlan{}` through).
  Returns `{:ok, %TargetPlan{}}` or `{:error, :not_found}`.
  """
  def fetch_plan(%TargetPlan{} = plan), do: {:ok, plan}

  def fetch_plan(plan_id) when is_integer(plan_id) do
    case Repo.get(TargetPlan, plan_id) do
      nil -> {:error, :not_found}
      plan -> {:ok, plan}
    end
  end

  # A plan **version** by id, for the doors that act on one (delete,
  # duplicate, activate, rename). The row without a classification is where
  # a view's cash target is stored and no version of a tree (ADR-0027, note
  # of 2026-12-05), so those doors do not find it: deleting it would take the
  # view's cash target, and a copy of it activated would archive it.
  # `set_cash_target/4` writes and clears that row, and a view's delete
  # removes it with the view.
  defp fetch_version(plan_or_id) do
    case fetch_plan(plan_or_id) do
      {:ok, %TargetPlan{classification_id: nil}} -> {:error, :not_found}
      found_or_not -> found_or_not
    end
  end

  @doc """
  Whether a write may go into this plan version (#1187; ADR-0027 §3 and its
  note of 2026-10-08): `:ok` for an active or a draft version,
  `{:error, :plan_archived}` for an archived one, which steers nothing and is
  reused by activating it or duplicating it into a draft. The one rule the
  plan-addressed writes below, the SOLL editor and the API's `plan_id` read.
  """
  def writable_plan(%TargetPlan{status: "archived"}), do: {:error, :plan_archived}
  def writable_plan(%TargetPlan{}), do: :ok

  @doc """
  Whether an **active** plan row exists for `(portfolio, view, classification)`
  (default `view: nil` = Gesamt). `true` for an empty plan; `false` when the
  scope has no active plan (drafts don't count — the SOLL surface is IST-only
  until a draft is activated).
  """
  def plan_exists?(portfolio_id, classification_id, opts \\ [])
      when is_integer(portfolio_id) and is_integer(classification_id) do
    view_id = view_id(Keyword.get(opts, :view))
    not is_nil(get_active_plan(portfolio_id, classification_id, view_id))
  end

  @doc """
  The views in which `classification_id` has a plan in `portfolio_id`, as
  `%{view_id => active?}` (`nil` is the Gesamt scope, "Everything"): every
  view with a plan version of this tree -- active, draft or archived, the
  plan the classification screen's editor shows -- mapped to whether one of
  them is active. One read of the tree's plans (#1091, review round).

  The classification screen's plan dots read its keys, so a dot means "this
  tree has a plan for that view" and never contradicts the editor below it;
  a portfolio-wide cash target alone is no plan of this tree. Its copy picker
  reads the `true` entries, the views with an active plan to copy from.
  Wealth's dots keep the allocation engine's own definition.
  """
  def plan_views(portfolio_id, classification_id)
      when is_integer(portfolio_id) and is_integer(classification_id) do
    from(p in TargetPlan,
      where: p.portfolio_id == ^portfolio_id and p.classification_id == ^classification_id,
      select: {p.view_id, p.status}
    )
    |> Repo.all()
    |> Enum.reduce(%{}, fn {view_id, status}, acc ->
      Map.update(acc, view_id, status == "active", &(&1 or status == "active"))
    end)
  end

  @doc """
  The view's cash target weight, or `nil` when none is steered.

  It is the view's (default `view: nil` = Gesamt), stored on that view's row
  without a classification, and applies to every tree and every plan
  version of the view (ADR-0027, note of 2026-12-05). `view:` is the only
  option: a plan version carries no cash target, so `plan:` and
  `classification_id:` raise.
  """
  def get_cash_target(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    case view_cash_plan(portfolio_id, opts) do
      %TargetPlan{cash_target_weight: weight} -> weight
      nil -> nil
    end
  end

  # The view's row without a classification, the cash target's one home.
  defp view_cash_plan(portfolio_id, opts) do
    [view: view] = Keyword.validate!(opts, view: nil)
    get_active_plan(portfolio_id, nil, view_id(view))
  end

  # -- writes (actor-first, journaled — ADR-0017/ADR-0027) ---------------------

  @doc """
  Upserts the given `%{category_id, target_weight}` entries for one portfolio,
  classification and plan, on behalf of `actor`. Pass `view:` to address the
  **active** plan (default `nil` = Gesamt; created on first write) or `plan:`
  to edit a specific version (e.g. a draft). Every category must belong to the
  classification. Runs in a transaction so an invalid entry rolls back the
  whole batch (including a just-created empty plan); each upsert commits with
  its audit-journal entry.

  An entry may carry a `security_id` (ADR-0030, #481): the row then targets that
  individual position **under** `category_id`. The security must sit under the
  category (its assignment in this classification is `category_id` or a
  descendant of it); an unassigned or foreign security is rejected. A category
  row (no `security_id`) and its position rows are stored side by side. A
  present `security_id` must normalize to a positive integer (`nil` keeps
  meaning "category row"); garbage is rejected, never silently coerced into a
  category write. A plan carries at most **one** position row per security:
  filing a security under a second category — within the batch or against an
  existing row — is rejected, as is naming the same `(category, security)`
  twice in one batch. The database holds the one-row rule as well (E25 S6,
  G13), so a write that loses a race to file the security under another
  category gets the same `{:error, {:duplicate_position, security_id}}`.

  Returns `{:ok, [%Target{}]}`, `{:error, :not_found}` (unknown classification),
  `{:error, :category_mismatch}` (a category from another tree),
  `{:error, {:duplicate_category, category_id}}` (a category row named twice in
  the batch), `{:error, {:too_many_targets, cap}}` (more rows than the
  classification's categories plus its assigned securities, or than
  `max_batch/0` — E25 S4, G11),
  `{:error, {:security_category_mismatch, security_id, category_id}}` (a
  position whose security is not under the named category — the ids identify
  the offending pair), `{:error, :invalid_security_id}` (a present but
  non-positive-integer `security_id`), `{:error, {:duplicate_position,
  security_id}}` (a second position row for one security), `{:error,
  :plan_mismatch}` (a `plan:` that does not belong to the addressed
  portfolio/classification), `{:error, :plan_archived}` (a `plan:` that names
  an archived version, `writable_plan/1`), or `{:error, %Ecto.Changeset{}}` (a
  refused weight, or a category or position entry without a readable
  `category_id`).
  """
  def set_targets(%Actor{} = actor, portfolio_id, classification_id, entries, opts \\ [])
      when is_integer(portfolio_id) and is_integer(classification_id) and is_list(entries) do
    with :ok <- ensure_within_max_batch(entries),
         {:ok, _classification} <- fetch_classification(classification_id),
         :ok <- ensure_entries_are_maps(entries),
         :ok <- ensure_security_ids(entries),
         :ok <- ensure_unique_category_rows(entries),
         :ok <- ensure_within_classification(classification_id, entries),
         :ok <- ensure_categories(classification_id, entries),
         :ok <- ensure_positions(classification_id, entries) do
      batch = fn -> run_targets_batch(actor, portfolio_id, classification_id, entries, opts) end
      retry_once_on_plan_race(batch.(), batch)
    end
  end

  @typedoc """
  What the plan editor's form carried and what it sent back (ADR-0030,
  amendment of 2026-12-05): one key per field the form carried, a category's
  under `:categories` and a position's under `:positions`, each with the
  weight it sent back as a fraction of the whole, `nil` for a blank field.
  A field the form did not carry has no key.
  """
  @type plan_form :: %{
          optional(:categories) => %{optional(integer()) => Decimal.t() | nil},
          optional(:positions) => %{optional({integer(), integer()}) => Decimal.t() | nil}
        }

  @doc """
  One save of the plan editor: decides from `form` (`t:plan_form/0`) and the
  plan's stored rows what is written and what is cleared, and does both in
  **one** transaction, so a refused write also rolls the clears back and a
  refused save changes nothing. Every rule of a plan edit is here (ADR-0030,
  amendment of 2026-12-05, point 2); the caller holds the form and no rule:

  - a **position** field sent back blank clears its stored row; one sent
    back with the stored weight is left as it is, a stale row included (its
    security was re-filed since, and writing it again would be refused); any
    other weight is written as `set_targets/5` writes it;
  - a **category that has position rows** after the save takes no weight
    from the form. When the save wrote or cleared one of its position rows,
    its row follows the positions' sum; otherwise it is left as it is, so a
    row another writer stored beside the positions stays (§2);
  - a category whose **last position row** the save clears loses its row
    too, unless the form sent a weight for it;
  - a **category** field sent back blank clears its stored row, and writes
    nothing where none is stored; one sent back with the stored weight is
    left as it is; a field the form did not carry is left alone;
  - a save that changes nothing writes nothing, journals nothing and creates
    no plan.

  Options: `plan:` / `view:` address the plan as for `set_targets/5`. With
  `replace: true` the save is a copy over the plan (point 3): every stored
  row whose field the form did not carry is cleared as well, so the plan
  afterwards holds what the form sent and nothing else. A stored category
  row beside position rows then follows their sum, also where the save
  changes none of them. Any other option
  raises: a save takes no `cash:` since Sprint 37 (story L1), because the
  cash target is the view's and is saved on its own (`set_cash_target/4`).

  Returns `{:ok, %{written: [%Target{}], cleared: count, changed?: boolean}}`
  (`changed?` is false when the save wrote nothing at all),
  `{:error, :invalid_weight}` for a form weight that is neither a
  `Decimal` nor `nil`, or `set_targets/5`'s errors. `preview_edit/4` answers
  what a save would do without doing it.
  """
  @spec edit_plan(Actor.t(), integer(), integer(), plan_form(), keyword()) ::
          {:ok, %{written: [Target.t()], cleared: non_neg_integer(), changed?: boolean()}}
          | {:error, term()}
  def edit_plan(%Actor{} = actor, portfolio_id, classification_id, form, opts \\ [])
      when is_integer(portfolio_id) and is_integer(classification_id) and is_map(form) do
    {edit, scope} =
      opts |> Keyword.validate!([:replace, :plan, :view]) |> Keyword.split([:replace])

    with :ok <- ensure_form_weights(form) do
      Repo.transaction(fn ->
        with {:ok, plan} <- resolve_edit_plan(portfolio_id, classification_id, scope),
             decision = decide_edit(plan_rows(plan), form, edit[:replace] == true),
             {:ok, cleared} <- delete_targets(decision.clear, actor),
             {:ok, written} <-
               write_entries(actor, portfolio_id, classification_id, decision.write, scope) do
          %{written: written, cleared: cleared, changed?: written != [] or cleared > 0}
        else
          {:error, reason} -> Repo.rollback(reason)
        end
      end)
    end
  end

  @doc """
  What `edit_plan/5` would do with `form` and the same `plan:` / `view:` /
  `replace:` options, without writing: `%{written: count, cleared: count}`,
  the rows it would write and the stored rows it would clear. The plan
  editor shows the second figure before a copy over a plan is saved; the
  decision is the save's own, so the figure is what the save then does. A
  form or a plan the save would refuse answers zeros.
  """
  @spec preview_edit(integer(), integer(), plan_form(), keyword()) ::
          %{written: non_neg_integer(), cleared: non_neg_integer()}
  def preview_edit(portfolio_id, classification_id, form, opts \\ [])
      when is_integer(portfolio_id) and is_integer(classification_id) and is_map(form) do
    with :ok <- ensure_form_weights(form),
         plan = resolve_read_plan(portfolio_id, [classification_id: classification_id] ++ opts),
         true <- plan == nil or plan.classification_id == classification_id do
      decision = decide_edit(plan_rows(plan), form, opts[:replace] == true)
      %{written: length(decision.write), cleared: length(decision.clear)}
    else
      _refused -> %{written: 0, cleared: 0}
    end
  end

  defp ensure_form_weights(form) do
    weights =
      Map.values(Map.get(form, :categories, %{})) ++ Map.values(Map.get(form, :positions, %{}))

    if Enum.all?(weights, &(is_nil(&1) or match?(%Decimal{}, &1))),
      do: :ok,
      else: {:error, :invalid_weight}
  end

  # The plan a save reads its stored rows from, and nil where the view has
  # none yet: a save that writes nothing must not create one. A `plan:` meets
  # the checks of a write (`resolve_write_plan/4`), so an archived or a
  # foreign version is refused even when the form would change nothing.
  defp resolve_edit_plan(portfolio_id, classification_id, scope) do
    case plan_ref(scope) do
      nil ->
        {:ok, get_active_plan(portfolio_id, classification_id, view_id(scope[:view]))}

      plan_id ->
        with {:ok, plan} <- fetch_plan_for_write(plan_id) do
          if plan.portfolio_id == portfolio_id and plan.classification_id == classification_id do
            with :ok <- writable_plan(plan), do: {:ok, plan}
          else
            {:error, :plan_mismatch}
          end
        end
    end
  end

  defp plan_rows(nil), do: []
  defp plan_rows(%TargetPlan{id: plan_id}), do: targets_of_plan(plan_id)

  # The rules of one save (ADR-0030, amendment of 2026-12-05, point 2), on
  # the plan's stored rows and the form: the entries to write, positions
  # first, and the stored rows to clear. Pure; `edit_plan/5` applies it and
  # `preview_edit/4` counts it.
  defp decide_edit(stored, form, replace?) do
    {stored_categories, stored_positions} =
      Enum.reduce(stored, {%{}, %{}}, fn
        %Target{security_id: nil} = row, {categories, positions} ->
          {Map.put(categories, row.category_id, row), positions}

        %Target{} = row, {categories, positions} ->
          {categories, Map.put(positions, {row.category_id, row.security_id}, row)}
      end)

    sent_categories = Map.get(form, :categories, %{})
    sent_positions = Map.get(form, :positions, %{})

    position_writes =
      for {{category_id, security_id} = key, %Decimal{} = weight} <- sent_positions,
          not stored_weight?(stored_positions[key], weight) do
        %{category_id: category_id, security_id: security_id, target_weight: weight}
      end

    position_clears =
      for {key, row} <- stored_positions, cleared_field?(sent_positions, key, replace?), do: row

    # The categories whose position rows this save writes or clears, and each
    # category's position sum as it stands after the save.
    changed =
      MapSet.new(position_writes ++ position_clears, & &1.category_id)

    sums = position_sums_after(stored_positions, position_clears, sent_positions)

    category_ids =
      [Map.keys(stored_categories), Map.keys(sent_categories), Map.keys(sums)]
      |> Enum.concat()
      |> Enum.uniq()

    {category_writes, category_clears} =
      Enum.reduce(category_ids, {[], []}, fn category_id, {writes, clears} ->
        row = stored_categories[category_id]

        case category_edit(
               row,
               Map.fetch(sums, category_id),
               Map.fetch(sent_categories, category_id),
               MapSet.member?(changed, category_id),
               replace?
             ) do
          {:write, weight} ->
            {[%{category_id: category_id, target_weight: weight} | writes], clears}

          :clear ->
            {writes, [row | clears]}

          :leave ->
            {writes, clears}
        end
      end)

    %{
      write: position_writes ++ Enum.reverse(category_writes),
      clear: position_clears ++ Enum.reverse(category_clears)
    }
  end

  # One category's row: `sum` is its position rows' sum after the save
  # (`:error` without a position row), `sent` the weight the form sent back
  # for it (`:error` for a field the form did not carry), and
  # `positions_changed?` whether the save wrote or cleared one of its
  # position rows.
  defp category_edit(row, {:ok, sum}, _sent, true, _replace?),
    do: if(stored_weight?(row, sum), do: :leave, else: {:write, sum})

  # A copy that replaces the plan (point 3) leaves no explicit weight of the
  # old plan beside position rows that are already the source's: the stored
  # row follows their sum. A category without a row gets none from it.
  defp category_edit(%Target{} = row, {:ok, sum}, _sent, false, true),
    do: if(stored_weight?(row, sum), do: :leave, else: {:write, sum})

  defp category_edit(_row, {:ok, _sum}, _sent, false, _replace?), do: :leave

  defp category_edit(row, :error, {:ok, %Decimal{} = weight}, _positions_changed?, _replace?),
    do: if(stored_weight?(row, weight), do: :leave, else: {:write, weight})

  defp category_edit(nil, :error, _sent, _positions_changed?, _replace?), do: :leave
  defp category_edit(_row, :error, {:ok, nil}, _positions_changed?, _replace?), do: :clear

  # Not carried: the row goes with its category's last position row, or
  # with a copy that replaces the plan.
  defp category_edit(_row, :error, :error, positions_changed?, replace?),
    do: if(positions_changed? or replace?, do: :clear, else: :leave)

  defp position_sums_after(stored_positions, position_clears, sent_positions) do
    cleared = MapSet.new(position_clears, &{&1.category_id, &1.security_id})

    kept =
      for {key, row} <- stored_positions,
          not MapSet.member?(cleared, key),
          into: %{},
          do: {key, row.target_weight}

    sent = for {key, %Decimal{} = weight} <- sent_positions, into: %{}, do: {key, weight}

    kept
    |> Map.merge(sent)
    |> Enum.reduce(%{}, fn {{category_id, _security_id}, weight}, sums ->
      Map.update(sums, category_id, weight, &Decimal.add(&1, weight))
    end)
  end

  defp stored_weight?(nil, _weight), do: false
  defp stored_weight?(%Target{target_weight: stored}, weight), do: Decimal.equal?(stored, weight)

  defp cleared_field?(sent, key, replace?) do
    case Map.fetch(sent, key) do
      {:ok, nil} -> true
      {:ok, _weight} -> false
      :error -> replace?
    end
  end

  # No entry, no write: `set_targets/5` would create the view's plan.
  defp write_entries(_actor, _portfolio_id, _classification_id, [], _scope), do: {:ok, []}

  defp write_entries(actor, portfolio_id, classification_id, entries, scope),
    do: set_targets(actor, portfolio_id, classification_id, entries, scope)

  # Plan resolution runs INSIDE the batch transaction (review finding): a
  # rejected entry must also roll back a plan row created for this batch —
  # otherwise a failed first save leaves an empty active plan behind and flips
  # the Wealth page from IST-only into SOLL mode.
  defp run_targets_batch(actor, portfolio_id, classification_id, entries, opts) do
    Repo.transaction(fn ->
      with {:ok, plan} <- resolve_write_plan(actor, portfolio_id, classification_id, opts),
           :ok <- ensure_single_position_per_security(plan.id, entries) do
        Enum.map(entries, fn entry ->
          case upsert_target(actor, plan, portfolio_id, classification_id, entry) do
            {:ok, target} -> target
            {:error, changeset} -> Repo.rollback(position_race_or(changeset))
          end
        end)
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  # One position row per (plan, security) — #481 fix round. A position entry
  # whose security already carries a position row under a DIFFERENT category of
  # the same plan is rejected; the same (category, security) pair stays a
  # legitimate upsert. Runs inside the batch transaction, after the plan is
  # resolved (in-batch duplicates are rejected earlier, before any write). An
  # entry without a readable category id is left for the changeset to refuse.
  defp ensure_single_position_per_security(plan_id, entries) do
    pairs =
      for entry <- entries,
          sid = normalize_id(entry["security_id"] || entry[:security_id]),
          not is_nil(sid),
          cid = category_id(entry),
          not is_nil(cid),
          do: {sid, cid}

    if pairs == [] do
      :ok
    else
      security_ids = Enum.map(pairs, &elem(&1, 0))

      existing_categories =
        from(t in Target,
          where: t.plan_id == ^plan_id and t.security_id in ^security_ids,
          select: {t.security_id, t.category_id}
        )
        |> Repo.all()
        |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

      Enum.reduce_while(pairs, :ok, fn {security_id, category_id}, :ok ->
        stored = Map.get(existing_categories, security_id, [])

        if Enum.all?(stored, &(&1 == category_id)) do
          {:cont, :ok}
        else
          {:halt, {:error, {:duplicate_position, security_id}}}
        end
      end)
    end
  end

  # The check above reads rows nothing holds, so a concurrent write can file
  # the security under another category after it: the (plan, security) index
  # refuses the insert, answered as the same refusal (E25 S6, G13).
  defp position_race_or(%Ecto.Changeset{errors: errors, changes: changes} = changeset) do
    case errors[:security_id] do
      {_message, opts} ->
        if opts[:constraint] == :unique and
             opts[:constraint_name] == "portfolio_targets_plan_security_index",
           do: {:duplicate_position, changes.security_id},
           else: changeset

      nil ->
        changeset
    end
  end

  defp position_race_or(reason), do: reason

  # A racing first-writer beat this call to the active-unique index: one fresh
  # attempt converges on the winner's plan instead of surfacing a spurious save
  # failure (the behaviour the pre-versioning `ensure_plan!` guaranteed). The
  # retry runs in a NEW transaction — the losing one is already rolled back.
  defp retry_once_on_plan_race({:error, %Ecto.Changeset{errors: errors}} = result, retry) do
    if unique_violation?(errors), do: retry.(), else: result
  end

  defp retry_once_on_plan_race(result, _retry), do: result

  @doc """
  Removes the **category** target for one category within the addressed plan
  (default `view: nil` = the active Gesamt plan; `plan:` addresses a version), on
  behalf of `actor`. Position rows (ADR-0030) for the category are left in place;
  remove those with `delete_position_target/5`. Returns `{:ok, count}`, or
  `{:error, :plan_archived}` when `plan:` names an archived version
  (`writable_plan/1`). Leaves the plan row itself in place.
  """
  def delete_target(%Actor{} = actor, portfolio_id, category_id, opts \\ [])
      when is_integer(portfolio_id) and is_integer(category_id) do
    portfolio_id
    |> scoped_query(opts)
    |> where([t], t.category_id == ^category_id and is_nil(t.security_id))
    |> delete_in_plan(actor, opts)
  end

  @doc """
  Removes a single **position** target for `(category_id, security_id)` within
  the addressed plan (ADR-0030), on behalf of `actor`. Returns `{:ok, count}`
  (0 when none existed), or `{:error, :plan_archived}` when `plan:` names an
  archived version (`writable_plan/1`). The category row and other positions are untouched.
  """
  def delete_position_target(%Actor{} = actor, portfolio_id, category_id, security_id, opts \\ [])
      when is_integer(portfolio_id) and is_integer(category_id) and is_integer(security_id) do
    portfolio_id
    |> scoped_query(opts)
    |> where([t], t.category_id == ^category_id and t.security_id == ^security_id)
    |> delete_in_plan(actor, opts)
  end

  # The archived check, the read and the deletes in one transaction (#1187,
  # the review of γ6): the check's share lock on the plan row lasts until the
  # deletes have run, so an activation cannot archive the plan in between.
  defp delete_in_plan(query, actor, opts) do
    Repo.transaction(fn ->
      with :ok <- ensure_writable_ref(opts),
           {:ok, count} <- query |> select([t], t) |> Repo.all() |> delete_targets(actor) do
        count
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  @doc """
  Removes **every** position-target row referencing `security_id` — across all
  portfolios, plans and plan statuses (active, draft, archived) — on behalf of
  `actor`, journaled per row (ADR-0017), in one transaction. Returns
  `{:ok, count}`.

  This is the explicit seam the hardened security delete path
  (`Portfolixir.Lifecycle.Delete`, ADR-0050 §11; #481 fix round) calls so
  removing a security leaves a `"target"` journal delete entry for each SOLL
  row it takes with it. The `security_id` foreign key restricts, so no cascade
  removes a position target silently.
  """
  def delete_position_targets_for_security(%Actor{} = actor, security_id)
      when is_integer(security_id) do
    from(t in Target, where: t.security_id == ^security_id)
    |> Repo.all()
    |> delete_targets(actor)
  end

  @doc """
  Moves one **position** row onto the security `security_id` on behalf of
  `actor` (ADR-0050 §9: a security merge re-points the source's position
  targets, in any plan status, where they neither collide nor go stale): the
  same row, one journaled `target` update with the row as stored under its
  lock as the before-image. Answers `{:ok, target}`, `{:error, :not_found}`
  for a row gone, or `{:error, changeset}`.
  """
  @spec reassign_position_target(Actor.t(), Target.t(), integer()) ::
          {:ok, Target.t()} | {:error, :not_found | Ecto.Changeset.t()}
  def reassign_position_target(%Actor{} = actor, %Target{} = target, security_id)
      when is_integer(security_id) do
    Multi.new()
    |> Multi.update(:record, fn changes ->
      changes |> Journal.locked_row() |> Target.reassign_changeset(security_id)
    end)
    |> Journal.record(actor,
      resource_type: "target",
      operation: :update,
      source: :record,
      before: target
    )
    |> Repo.transaction()
    |> normalize_write()
  end

  @doc """
  Deletes the given target rows on behalf of `actor`, one journaled `target`
  delete per row, each re-read under its lock first (a row another writer
  removed meanwhile is not counted). The seam a security merge deletes the
  source's colliding and stale position targets through (ADR-0050 §9).
  Returns `{:ok, count}`.
  """
  @spec delete_target_rows(Actor.t(), [Target.t()]) :: {:ok, non_neg_integer()} | {:error, term()}
  def delete_target_rows(%Actor{} = actor, targets) when is_list(targets),
    do: delete_targets(targets, actor)

  @doc """
  For each of `categories` (one classification's), the set of its own id and
  every ancestor's: a position filed under category `c` sits under it when
  its security's category `a` has `c` in `category_ancestors(categories)[a]`
  — the rule the stale flag reads, and the one a security merge evaluates a
  moved position target against (ADR-0030, ADR-0050 §9).
  """
  @spec category_ancestors([map()]) :: %{optional(integer()) => MapSet.t(integer())}
  def category_ancestors(categories) when is_list(categories), do: ancestor_sets(categories)

  # The rows are re-read under their lock first, so each per-row delete finds
  # its row: one another writer removed in the meantime is simply not listed
  # (E25 S6, F49).
  defp delete_targets(targets, actor) do
    Repo.transaction(fn ->
      ids = Enum.map(targets, & &1.id)

      locked =
        Repo.all(from(t in Target, where: t.id in ^ids, order_by: t.id, lock: "FOR UPDATE"))

      Enum.each(locked, fn target ->
        case journaled_delete(actor, target, "target") do
          {:ok, _} -> :ok
          {:error, changeset} -> Repo.rollback(changeset)
        end
      end)

      length(locked)
    end)
  end

  @doc """
  Deletes one plan **version** by id (any status), on behalf of `actor`: the
  one way a plan is deleted (ADR-0027, note of 2026-12-05: a delete removes
  the version its caller names, never another one that became active in the
  meantime). Its targets are deleted first, one journaled delete per row
  (F43), then the plan row. Deleting the active version leaves the scope
  without a plan of this classification (`plan_exists?/3` is `false`);
  draft and archived versions of the scope are untouched.

  **The view's cash target stays and keeps steering** (ADR-0027, note of
  2026-12-05; #1531, R-027): it is no part of a version, so a view with one
  stored stays in target mode on it for every tree, and its cash row keeps
  drifting against it. `set_cash_target/4` with `nil` clears it.

  A caller that showed the version to somebody passes `expect_status:`, the
  status it showed. The plan row is locked, and the delete happens only
  while the version still has that status, in the same transaction;
  otherwise nothing is deleted.

  The row a view's cash target is stored on (no classification) is no
  version: this, `duplicate_plan/3`, `activate_plan/2` and `rename_plan/3`
  answer `{:error, :not_found}` for its id.

  Returns `{:ok, %TargetPlan{}}`, `{:error, :not_found}`, `{:error,
  :plan_archived}` (the version named as active or draft was archived in the
  meantime, the refusal the plan-addressed writes give) or `{:error,
  {:plan_status_changed, status}}` (it has another status than the one
  named, and is not archived).
  """
  def delete_plan_version(%Actor{} = actor, plan_or_id, opts \\ []) do
    with {:ok, plan} <- fetch_version(plan_or_id) do
      delete_plan_rows(actor, plan, Keyword.get(opts, :expect_status))
    end
  end

  @doc """
  Deletes every plan version of a classification — all portfolios, views and
  statuses — each with its targets, one journaled delete per row (E25 S6,
  F43). The seam the classification delete calls before its row goes.
  Returns `{:ok, count}` with the number of plans removed.
  """
  @spec delete_plans_for_classification(Actor.t(), integer()) ::
          {:ok, non_neg_integer()} | {:error, term()}
  def delete_plans_for_classification(%Actor{} = actor, classification_id)
      when is_integer(classification_id) do
    delete_plans(actor, from(p in TargetPlan, where: p.classification_id == ^classification_id))
  end

  @doc """
  Deletes every plan version scoped to a view — all portfolios,
  classifications and statuses — each with its targets, one journaled delete
  per row (F43). The seam the view delete calls before its row goes.
  Returns `{:ok, count}` with the number of plans removed.
  """
  @spec delete_plans_for_view(Actor.t(), integer()) ::
          {:ok, non_neg_integer()} | {:error, term()}
  def delete_plans_for_view(%Actor{} = actor, view_id) when is_integer(view_id) do
    delete_plans(actor, from(p in TargetPlan, where: p.view_id == ^view_id))
  end

  @doc """
  Deletes every target — category and position rows, across all plans —
  filed under one of `category_ids`, one journaled delete per row (F43). The
  seam a category delete calls for its subtree before the categories go.
  Returns `{:ok, count}`.
  """
  @spec delete_targets_for_categories(Actor.t(), [integer()]) ::
          {:ok, non_neg_integer()} | {:error, term()}
  def delete_targets_for_categories(%Actor{} = actor, category_ids) when is_list(category_ids) do
    from(t in Target, where: t.category_id in ^category_ids)
    |> Repo.all()
    |> delete_targets(actor)
  end

  # The plans are locked first, in id order, so a target written onto one
  # waits for its delete instead of landing after its targets were read.
  defp delete_plans(actor, query) do
    Repo.transaction(fn ->
      plans = Repo.all(from(p in query, order_by: p.id, lock: "FOR UPDATE"))

      Enum.each(plans, fn plan ->
        case delete_plan_rows(actor, plan) do
          {:ok, _} -> :ok
          {:error, reason} -> Repo.rollback(reason)
        end
      end)

      length(plans)
    end)
  end

  # One plan: locked first, so no target lands on it after its targets were
  # read; its targets per row, journaled; then the plan row, journaled.
  defp delete_plan_rows(actor, %TargetPlan{id: plan_id}, expected_status \\ nil) do
    Repo.transaction(fn ->
      with {:ok, plan} <- lock_plan(plan_id),
           :ok <- expected_status(plan, expected_status),
           {:ok, _} <- plan_id |> targets_of_plan() |> delete_targets(actor),
           {:ok, deleted} <- journaled_delete(actor, plan, "target_plan") do
        deleted
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  # Read under the plan row's lock, so no activation can land between the
  # check and the delete.
  defp expected_status(_plan, nil), do: :ok
  defp expected_status(%TargetPlan{status: status}, status), do: :ok
  defp expected_status(%TargetPlan{status: "archived"}, _expected), do: {:error, :plan_archived}

  defp expected_status(%TargetPlan{status: status}, _expected),
    do: {:error, {:plan_status_changed, status}}

  defp lock_plan(plan_id) do
    case Repo.one(from(p in TargetPlan, where: p.id == ^plan_id, lock: "FOR UPDATE")) do
      nil -> {:error, :not_found}
      plan -> {:ok, plan}
    end
  end

  @doc """
  Finds or creates the **active** plan for `(portfolio, view, classification)`
  (default `view: nil` = Gesamt), on behalf of `actor`. Use this to materialise
  an **empty** plan (a plan row that carries no category targets), which is
  deliberately distinct from "no plan at all". Returns `{:ok, %TargetPlan{}}`.
  """
  def ensure_plan(%Actor{} = actor, portfolio_id, classification_id, opts \\ [])
      when is_integer(portfolio_id) and is_integer(classification_id) do
    view_id = view_id(Keyword.get(opts, :view))
    ensure_plan_journaled(actor, portfolio_id, classification_id, view_id)
  end

  @doc """
  Duplicates a plan version into a **draft** (ADR-0027): copies the plan row
  and all its category and position targets, on behalf of `actor`. The copy
  carries no cash target: that is the view's (note of 2026-12-05).

  `attrs` may carry `:name` (default: `"<source name> (copy)"`) and `:view_id`
  to retarget the copy to another view scope (e.g. copy the Gesamt plan into a
  strategy view). Returns `{:ok, %TargetPlan{}}`, `{:error, :not_found}`, or
  `{:error, %Ecto.Changeset{}}`.
  """
  def duplicate_plan(%Actor{} = actor, plan_or_id, attrs \\ %{}) do
    with {:ok, source} <- fetch_version(plan_or_id) do
      copy_attrs = %{
        portfolio_id: source.portfolio_id,
        view_id: attr(attrs, :view_id, source.view_id),
        classification_id: source.classification_id,
        # The default copy name is clamped to the 120-char limit so a
        # maximum-length source name still duplicates (review finding),
        # counted in code points as the name bound counts it (E25 S4, R2).
        name: attr(attrs, :name, Text.truncate(source.name <> " (copy)", 120)),
        status: "draft"
      }

      Repo.transaction(fn ->
        copy =
          case journaled_insert(
                 actor,
                 TargetPlan.changeset(%TargetPlan{}, copy_attrs),
                 "target_plan"
               ) do
            {:ok, copy} -> copy
            {:error, changeset} -> Repo.rollback(changeset)
          end

        source.id
        |> targets_of_plan()
        |> Enum.each(fn target ->
          changeset =
            Target.changeset(%Target{}, %{
              plan_id: copy.id,
              portfolio_id: target.portfolio_id,
              classification_id: target.classification_id,
              category_id: target.category_id,
              security_id: target.security_id,
              target_weight: plan_weight(target.target_weight)
            })

          case journaled_insert(actor, changeset, "target") do
            {:ok, _} -> :ok
            {:error, changeset} -> Repo.rollback(changeset)
          end
        end)

        copy
      end)
    end
  end

  # A copy is a new write, so it meets the weight scale (E25 S4, G14): a
  # weight stored before the bound is rounded half up to the places a plan
  # holds (ADR-0016 §2), never refused, so such a plan still duplicates.
  defp plan_weight(%Decimal{} = weight),
    do: BoundedDecimal.round_to_scale(weight, Target.weight_scale())

  @doc """
  Activates a plan version (ADR-0027), on behalf of `actor`: the previously
  active plan of the same `(portfolio, view, classification)` scope is archived
  in the same transaction, so the scope always carries at most one active plan.
  Activating the already-active plan is a no-op. Returns `{:ok, %TargetPlan{}}`,
  `{:error, :not_found}`, or `{:error, %Ecto.Changeset{}}`.
  """
  def activate_plan(%Actor{} = actor, plan_or_id) do
    with {:ok, plan} <- fetch_version(plan_or_id) do
      if plan.status == "active" do
        {:ok, plan}
      else
        Repo.transaction(fn ->
          lock_portfolio(plan.portfolio_id)
          archive_current_active!(actor, plan)

          case journaled_update(actor, plan, %{status: "active"}, "target_plan") do
            {:ok, activated} -> activated
            {:error, changeset} -> Repo.rollback(changeset)
          end
        end)
      end
    end
  end

  # Archives the scope's currently active plan (if any) inside the caller's
  # activation transaction; a failed archive rolls the whole activation back.
  defp archive_current_active!(actor, plan) do
    case get_active_plan(plan.portfolio_id, plan.classification_id, plan.view_id) do
      nil ->
        :ok

      %TargetPlan{} = current ->
        case journaled_update(actor, current, %{status: "archived"}, "target_plan") do
          {:ok, _} -> :ok
          {:error, changeset} -> Repo.rollback(changeset)
        end
    end
  end

  @doc """
  Renames a plan version, on behalf of `actor`. Returns `{:ok, %TargetPlan{}}`,
  `{:error, :not_found}`, or `{:error, %Ecto.Changeset{}}`.
  """
  def rename_plan(%Actor{} = actor, plan_or_id, name) when is_binary(name) do
    # An empty name would be silently dropped by cast/3 (empty values), turning
    # the rename into a confusing no-op — reject it explicitly instead.
    case String.trim(name) do
      "" ->
        {:error, :invalid_name}

      trimmed ->
        with {:ok, plan} <- fetch_version(plan_or_id) do
          journaled_update(actor, plan, %{name: trimmed}, "target_plan")
        end
    end
  end

  @doc """
  Sets (or clears with `nil`) the view's cash target weight, on behalf of
  `actor`. `view:` names the view (default `nil` = Gesamt) and is the only
  option: the cash target is the view's and applies to every tree and every
  plan version of it (ADR-0027, note of 2026-12-05), so `plan:` and
  `classification_id:` raise.

  Returns `:ok` or `{:error, %Ecto.Changeset{}}` (a weight out of range).
  """
  def set_cash_target(%Actor{} = actor, portfolio_id, weight, opts \\ [])
      when is_integer(portfolio_id) do
    case {weight, view_cash_plan(portfolio_id, opts)} do
      # Clearing a cash target where none is stored is a no-op: don't
      # materialise an empty row just to store "no cash target".
      {nil, nil} ->
        :ok

      {_weight, nil} ->
        view_id = view_id(Keyword.get(opts, :view))
        write = fn -> run_cash_target_create(actor, portfolio_id, nil, view_id, weight) end
        retry_once_on_plan_race(write.(), write)

      {_weight, %TargetPlan{} = plan} ->
        write_cash_target(actor, plan, weight)
    end
  end

  # One transaction, so a rejected weight also rolls back a plan row created
  # for this write (mirrors set_targets — review finding).
  defp run_cash_target_create(actor, portfolio_id, classification_id, view_id, weight) do
    Repo.transaction(fn ->
      with {:ok, plan} <-
             ensure_plan_journaled(actor, portfolio_id, classification_id, view_id),
           :ok <- write_cash_target(actor, plan, weight) do
        :ok
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
    |> case do
      {:ok, :ok} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp write_cash_target(actor, %TargetPlan{} = plan, weight) do
    case journaled_update(actor, plan, %{cash_target_weight: weight}, "target_plan") do
      {:ok, _plan} -> :ok
      {:error, changeset} -> {:error, changeset}
    end
  end

  # -- journaled write helpers -------------------------------------------------

  # Each helper runs one row write together with its audit-journal entry in one
  # (possibly nested) transaction — the seam the guard triggers require.
  defp journaled_insert(actor, changeset, resource_type, insert_opts \\ []) do
    Multi.new()
    |> Multi.insert(:record, changeset, insert_opts)
    |> Journal.record(actor, resource_type: resource_type, operation: :create, source: :record)
    |> Repo.transaction()
    |> normalize_write()
  end

  defp journaled_update(actor, record, attrs, resource_type) do
    Multi.new()
    |> Multi.update(:record, &TargetPlan.changeset(Journal.locked_row(&1), attrs))
    |> Journal.record(actor,
      resource_type: resource_type,
      operation: :update,
      source: :record,
      before: record
    )
    |> Repo.transaction()
    |> normalize_write()
  end

  defp journaled_delete(actor, record, resource_type) do
    Multi.new()
    |> Multi.delete(:record, record)
    |> Journal.record(actor,
      resource_type: resource_type,
      operation: :delete,
      source: :record,
      before: record
    )
    |> Repo.transaction()
    |> normalize_write()
  end

  defp normalize_write({:ok, %{record: record}}), do: {:ok, record}
  defp normalize_write({:error, :record, changeset, _changes}), do: {:error, changeset}

  # The row was deleted before the write took its lock (E25 S6, F49).
  defp normalize_write({:error, {:journal_lock, _}, :not_found, _changes}),
    do: {:error, :not_found}

  # -- plan resolution -----------------------------------------------------------

  # The plan a write addresses: an explicit `plan:` (verified against the
  # portfolio/classification scope), or the active plan of the view scope,
  # created on first write.
  defp resolve_write_plan(actor, portfolio_id, classification_id, opts) do
    case plan_ref(opts) do
      nil ->
        view_id = view_id(Keyword.get(opts, :view))
        ensure_plan_journaled(actor, portfolio_id, classification_id, view_id)

      plan_id ->
        with {:ok, plan} <- fetch_plan_for_write(plan_id) do
          if plan.portfolio_id == portfolio_id and plan.classification_id == classification_id do
            with :ok <- writable_plan(plan), do: {:ok, plan}
          else
            {:error, :plan_mismatch}
          end
        end
    end
  end

  # A write that names its version reads the version's status under a share
  # lock (#1187). Every caller runs it inside the transaction that then
  # writes, so the lock is held to that commit: an activation in another tab
  # that archives the version waits for the write, or the write, reading
  # after the activation committed, sees the version archived.
  defp fetch_plan_for_write(plan_id) do
    case Repo.one(from(p in TargetPlan, where: p.id == ^plan_id, lock: "FOR SHARE")) do
      nil -> {:error, :not_found}
      plan -> {:ok, plan}
    end
  end

  # The plan-addressed writes refuse an archived version (#1187); a write
  # addressed by view goes to the view's active plan and needs no check.
  defp ensure_writable_ref(opts) do
    case plan_ref(opts) do
      nil ->
        :ok

      plan_id ->
        case fetch_plan_for_write(plan_id) do
          {:ok, plan} -> writable_plan(plan)
          {:error, :not_found} -> :ok
        end
    end
  end

  # The plan a read addresses: an explicit `plan:` (scope-checked against the
  # portfolio), or the active plan for (view, classification).
  defp resolve_read_plan(portfolio_id, opts) do
    case plan_ref(opts) do
      nil ->
        classification_id = Keyword.get(opts, :classification_id)
        get_active_plan(portfolio_id, classification_id, view_id(Keyword.get(opts, :view)))

      plan_id ->
        case fetch_plan(plan_id) do
          {:ok, %TargetPlan{portfolio_id: ^portfolio_id} = plan} -> plan
          _ -> nil
        end
    end
  end

  defp ensure_plan_journaled(actor, portfolio_id, classification_id, view_id) do
    case get_active_plan(portfolio_id, classification_id, view_id) do
      %TargetPlan{} = plan -> {:ok, plan}
      nil -> create_active_plan(actor, portfolio_id, classification_id, view_id)
    end
  end

  # E25 S6 review round (G18): every write that makes a plan active holds the
  # portfolio row first and then reads the scope's active plan again, so two
  # first writers take turns and the later one finds the earlier one's plan.
  # A unique violation inside a caller's transaction (the portfolio write's
  # cash target) cannot be retried — it aborts that transaction — so the
  # writers must not collide in the first place.
  defp create_active_plan(actor, portfolio_id, classification_id, view_id) do
    Repo.transaction(fn ->
      lock_portfolio(portfolio_id)

      case get_active_plan(portfolio_id, classification_id, view_id) do
        %TargetPlan{} = plan ->
          plan

        nil ->
          changeset =
            TargetPlan.changeset(%TargetPlan{}, %{
              portfolio_id: portfolio_id,
              view_id: view_id,
              classification_id: classification_id,
              name: "Plan",
              status: "active"
            })

          case journaled_insert(actor, changeset, "target_plan") do
            {:ok, plan} -> plan
            {:error, reason} -> Repo.rollback(reason)
          end
      end
    end)
  end

  # FOR NO KEY UPDATE: the lock a portfolio write takes, which a booking's
  # foreign-key check does not wait on. A portfolio that is gone locks
  # nothing; the insert then answers its constraint error.
  defp lock_portfolio(portfolio_id) do
    Repo.all(
      from(p in Portfolio, where: p.id == ^portfolio_id, lock: "FOR NO KEY UPDATE", select: p.id)
    )

    :ok
  end

  defp unique_violation?(errors) do
    match?({_msg, opts} when is_list(opts), errors[:portfolio_id]) and
      Keyword.get(elem(errors[:portfolio_id], 1), :constraint) == :unique
  end

  defp get_active_plan(portfolio_id, classification_id, view_id) do
    from(p in TargetPlan, where: p.portfolio_id == ^portfolio_id and p.status == "active")
    |> filter_plan_view_root(view_id)
    |> filter_plan_classification_root(classification_id)
    |> Repo.one()
  end

  defp targets_of_plan(plan_id) do
    Repo.all(from(t in Target, where: t.plan_id == ^plan_id))
  end

  # -- query helpers ---------------------------------------------------------

  defp filter_classification(query, nil), do: query

  defp filter_classification(query, classification_id),
    do: where(query, [t], t.classification_id == ^classification_id)

  # FR-38 / #830: a row is in the delta when it or its plan changed after the
  # cut. Plans are looked up by subquery so the filter composes with both
  # scoped_query/2 shapes (joined to the active plan, or addressed by id).
  defp filter_changed_since(query, nil), do: query

  defp filter_changed_since(query, %NaiveDateTime{} = cut) do
    changed_plans = from(p in TargetPlan, where: p.updated_at > ^cut, select: p.id)
    where(query, [t], t.updated_at > ^cut or t.plan_id in subquery(changed_plans))
  end

  # Scope a target query (joined to its plan as the 2nd binding) to one plan view.
  defp filter_plan_view(query, nil), do: where(query, [_t, p], is_nil(p.view_id))
  defp filter_plan_view(query, view_id), do: where(query, [_t, p], p.view_id == ^view_id)

  # Scope a plan query (plan as the 1st binding) to one view.
  defp filter_plan_view_root(query, nil), do: where(query, [p], is_nil(p.view_id))
  defp filter_plan_view_root(query, view_id), do: where(query, [p], p.view_id == ^view_id)

  defp filter_plan_classification_root(query, nil),
    do: where(query, [p], is_nil(p.classification_id))

  defp filter_plan_classification_root(query, classification_id),
    do: where(query, [p], p.classification_id == ^classification_id)

  # list_plans option filters: the key's *presence* opts in (so both "all
  # classifications" and "the Gesamt scope, view NULL" stay expressible).
  defp filter_plan_classification_option(query, opts) do
    case Keyword.fetch(opts, :classification_id) do
      {:ok, classification_id} -> filter_plan_classification_root(query, classification_id)
      :error -> query
    end
  end

  defp filter_plan_view_option(query, opts) do
    case Keyword.fetch(opts, :view) do
      {:ok, view} -> filter_plan_view_root(query, view_id(view))
      :error -> query
    end
  end

  # A `view` option may be a %View{}, an integer view id, or nil (Gesamt).
  defp view_id(nil), do: nil
  defp view_id(%View{id: id}), do: id
  defp view_id(id) when is_integer(id), do: id

  # A `plan` option may be a %TargetPlan{} or an integer plan id.
  defp plan_ref(opts) do
    case Keyword.get(opts, :plan) do
      nil -> nil
      %TargetPlan{id: id} -> id
      id when is_integer(id) -> id
    end
  end

  # Duplicate attrs may arrive with atom or string keys (API); an explicitly
  # present key wins over the source-plan default, even when set to nil.
  defp attr(attrs, key, default) do
    cond do
      Map.has_key?(attrs, key) -> Map.get(attrs, key)
      Map.has_key?(attrs, Atom.to_string(key)) -> Map.get(attrs, Atom.to_string(key))
      true -> default
    end
  end

  defp fetch_classification(classification_id) do
    case Classifications.get_classification(classification_id) do
      nil -> {:error, :not_found}
      classification -> {:ok, classification}
    end
  end

  # Each entry must be an object; a bare scalar (e.g. `targets: [1]`) is rejected
  # here so it surfaces as a 422 instead of crashing on `entry["category_id"]`.
  # E25 S4 (G11): one request writes a bounded number of journaled rows. The
  # fixed maximum is checked before anything is read; the classification's
  # own bound — one row per category and one per assigned security, the most
  # a plan can meaningfully carry — after the entries are known to be maps.
  @max_batch 10_000

  @doc "The most target rows one `set_targets/5` call accepts, whatever the tree."
  @spec max_batch() :: pos_integer()
  def max_batch, do: @max_batch

  defp ensure_within_max_batch(entries) do
    if length(entries) > @max_batch, do: {:error, {:too_many_targets, @max_batch}}, else: :ok
  end

  defp ensure_within_classification(classification_id, entries) do
    count = length(entries)
    categories = classification_id |> Classifications.list_categories() |> length()

    # The assignments are read only when the categories alone do not cover
    # the batch.
    if count <= categories do
      :ok
    else
      case Classifications.security_category_map(classification_id) do
        {:ok, assigned} ->
          cap = categories + map_size(assigned)
          if count > cap, do: {:error, {:too_many_targets, cap}}, else: :ok

        {:error, :not_found} = error ->
          error
      end
    end
  end

  # A category row (no security_id) names its category once per batch, as a
  # position row names its security once (E25 S4, G11).
  defp ensure_unique_category_rows(entries) do
    entries
    |> Enum.reject(&position_entry?/1)
    |> Enum.map(&category_id/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.frequencies()
    |> Enum.find(fn {_category_id, count} -> count > 1 end)
    |> case do
      nil -> :ok
      {category_id, _count} -> {:error, {:duplicate_category, category_id}}
    end
  end

  defp ensure_entries_are_maps(entries) do
    if Enum.all?(entries, &is_map/1), do: :ok, else: {:error, :invalid_entry}
  end

  # #481 fix round: an entry whose `security_id` KEY is present must carry a
  # value that normalizes to a positive integer (or an explicit `nil`, which
  # keeps meaning "category row" — the JSON-null back-compat). Garbage (`"abc"`,
  # a float, `true`, zero, a negative id) is rejected here; letting
  # `normalize_id/1`'s nil-on-garbage fallback swallow it would silently turn
  # the position write into a category write that overwrites the category row.
  # The nil fallback stays correct for ABSENT keys.
  defp ensure_security_ids(entries) do
    if Enum.all?(entries, &valid_security_id_entry?/1) do
      :ok
    else
      {:error, :invalid_security_id}
    end
  end

  defp valid_security_id_entry?(entry) do
    case fetch_present(entry, :security_id) do
      :absent ->
        true

      {:present, nil} ->
        true

      {:present, value} ->
        case normalize_id(value) do
          id when is_integer(id) and id > 0 -> true
          _ -> false
        end
    end
  end

  # Fetches a key that may arrive as a string (API) or an atom (internal),
  # distinguishing "absent" from "present with any value" (including nil).
  defp fetch_present(entry, key) do
    string_key = Atom.to_string(key)

    cond do
      Map.has_key?(entry, string_key) -> {:present, Map.get(entry, string_key)}
      Map.has_key?(entry, key) -> {:present, Map.get(entry, key)}
      true -> :absent
    end
  end

  defp ensure_categories(classification_id, entries) do
    valid =
      classification_id
      |> Classifications.list_categories()
      |> MapSet.new(& &1.id)

    if Enum.any?(entries, &foreign_category?(&1, valid)) do
      {:error, :category_mismatch}
    else
      :ok
    end
  end

  # A supplied category is foreign when it names a category id that is not part
  # of the target classification. A missing id is left for the changeset to flag.
  defp foreign_category?(entry, valid) do
    case category_id(entry) do
      nil -> false
      id -> not MapSet.member?(valid, id)
    end
  end

  # ADR-0030 (#481): a position entry (one carrying a `security_id`) must name a
  # category the security actually sits **under** — its assignment in this
  # classification is `category_id` itself or a descendant of it. An unassigned
  # or otherwise foreign security is rejected, so a position target can never be
  # filed against a category the security is not in. Category-only entries (no
  # `security_id`) skip this check entirely, keeping the legacy behaviour intact.
  # An entry without a readable category id names no pair to check: the
  # changeset refuses it on `category_id`, as it refuses a category row's.
  defp ensure_positions(classification_id, entries) do
    position_entries = Enum.filter(entries, &position_entry?/1)

    if position_entries == [] do
      :ok
    else
      # A racing classification delete between fetch_classification/1 and here
      # degrades to the existing not-found error instead of a MatchError
      # (#481 fix round).
      with :ok <- ensure_unique_batch_positions(position_entries),
           {:ok, security_categories} <- Classifications.security_category_map(classification_id) do
        ancestor_sets = ancestor_sets(Classifications.list_categories(classification_id))

        Enum.reduce_while(position_entries, :ok, fn entry, :ok ->
          security_id = normalize_id(entry["security_id"] || entry[:security_id])
          category_id = category_id(entry)

          if is_nil(category_id) or
               position_under_category?(
                 security_id,
                 category_id,
                 security_categories,
                 ancestor_sets
               ) do
            {:cont, :ok}
          else
            {:halt, {:error, {:security_category_mismatch, security_id, category_id}}}
          end
        end)
      end
    end
  end

  # #481 fix round: one batch may name a security at most once as a position.
  # Twice under the same category would be a silent last-wins write; under two
  # different categories it would violate one-position-row-per-security. Both
  # are rejected outright before anything is written.
  defp ensure_unique_batch_positions(position_entries) do
    position_entries
    |> Enum.map(&normalize_id(&1["security_id"] || &1[:security_id]))
    |> Enum.frequencies()
    |> Enum.find(fn {_security_id, count} -> count > 1 end)
    |> case do
      nil -> :ok
      {security_id, _count} -> {:error, {:duplicate_position, security_id}}
    end
  end

  defp position_entry?(entry) do
    not is_nil(normalize_id(entry["security_id"] || entry[:security_id]))
  end

  # The security sits under `category_id` when its assigned category (in this
  # classification) is `category_id` or one of its descendants — i.e. the target
  # category is in the assigned category's self-and-ancestors set.
  defp position_under_category?(security_id, category_id, security_categories, ancestor_sets) do
    with assigned_id when not is_nil(assigned_id) <- Map.get(security_categories, security_id),
         ancestors when not is_nil(ancestors) <- Map.get(ancestor_sets, assigned_id) do
      MapSet.member?(ancestors, category_id)
    else
      _ -> false
    end
  end

  # For each category, the set of its own id plus all its ancestors' ids (walking
  # `parent_id` up to a root), so an assigned leaf can be checked against a target
  # set at any level above it. The `seen` guard makes a corrupt parent cycle safe.
  defp ancestor_sets(categories) do
    parent_by_id = Map.new(categories, &{&1.id, &1.parent_id})

    Map.new(categories, fn %{id: id} ->
      {id, self_and_ancestors(id, parent_by_id, MapSet.new())}
    end)
  end

  defp self_and_ancestors(nil, _parent_by_id, acc), do: acc

  defp self_and_ancestors(id, parent_by_id, acc) do
    if MapSet.member?(acc, id) do
      acc
    else
      self_and_ancestors(Map.get(parent_by_id, id), parent_by_id, MapSet.put(acc, id))
    end
  end

  # Upsert one target into the plan, journaled as an :upsert with the pre-image
  # (nil for a first write) — `returning: true` so the after-image carries the
  # replaced row's identity on conflict. A category row (security_id NULL) and a
  # position row (security_id set) are backed by different partial unique indexes
  # (ADR-0030), so the ON CONFLICT target names the matching partial index.
  defp upsert_target(actor, %TargetPlan{id: plan_id}, portfolio_id, classification_id, entry) do
    security_id = normalize_id(entry["security_id"] || entry[:security_id])

    attrs = %{
      "plan_id" => plan_id,
      "portfolio_id" => portfolio_id,
      "classification_id" => classification_id,
      "category_id" => entry["category_id"] || entry[:category_id],
      "security_id" => security_id,
      "target_weight" => entry["target_weight"] || entry[:target_weight]
    }

    {conflict_target, before} =
      upsert_conflict(plan_id, category_id(entry), security_id)

    Multi.new()
    |> Multi.insert(:record, Target.changeset(%Target{}, attrs),
      on_conflict: {:replace, [:classification_id, :target_weight, :updated_at]},
      conflict_target: conflict_target,
      returning: true
    )
    |> Journal.record(actor,
      resource_type: "target",
      operation: :upsert,
      source: :record,
      before: before
    )
    |> Repo.transaction()
    |> normalize_write()
  end

  @category_conflict {:unsafe_fragment, "(plan_id, category_id) WHERE security_id IS NULL"}
  @position_conflict {:unsafe_fragment,
                      "(plan_id, category_id, security_id) WHERE security_id IS NOT NULL"}

  # A missing category id: the changeset rejects the row, so no pre-image lookup.
  defp upsert_conflict(_plan_id, nil, _security_id), do: {@category_conflict, nil}

  # A category row: the pre-image is the existing category row (security_id NULL).
  defp upsert_conflict(plan_id, category_id, nil) do
    before =
      Repo.one(
        from(t in Target,
          where: t.plan_id == ^plan_id and t.category_id == ^category_id and is_nil(t.security_id)
        )
      )

    {@category_conflict, before}
  end

  # A position row: the pre-image is the existing (category, security) position.
  defp upsert_conflict(plan_id, category_id, security_id) do
    before =
      Repo.get_by(Target, plan_id: plan_id, category_id: category_id, security_id: security_id)

    {@position_conflict, before}
  end

  # The category an entry names, nil when it names none: an id is a positive
  # whole number, and what is no id is left for the changeset to refuse on
  # `category_id`.
  defp category_id(entry) do
    case normalize_id(entry["category_id"] || entry[:category_id]) do
      id when is_integer(id) and id > 0 -> id
      _no_id -> nil
    end
  end

  defp normalize_id(value) when is_integer(value), do: value

  defp normalize_id(value) when is_binary(value) do
    case Integer.parse(value) do
      {id, ""} -> id
      _ -> nil
    end
  end

  defp normalize_id(_value), do: nil
end
