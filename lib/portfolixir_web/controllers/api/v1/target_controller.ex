defmodule PortfolixirWeb.Api.V1.TargetController do
  use PortfolixirWeb, :controller

  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.Portfolios.Target
  alias Portfolixir.Portfolios.Targets
  alias PortfolixirWeb.Api.V1.DriftParam
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.SinceParam
  alias PortfolixirWeb.Api.V1.ViewParam

  # The refusal of an archived plan version (#1133), word for word on every
  # path that meets `Targets.writable_plan/1`'s `:plan_archived` (#1187).
  @plan_archived "is archived: activate it, or duplicate it into a draft"

  # FR-38 / #830: a target row's change stamp is its own updated_at OR its
  # plan's — activating another plan version swaps the steering rows without
  # touching any of them, so a row-only cut would hide that change.
  @delta_note "Target rows changed strictly after `since` (UTC): a row counts as changed " <>
                "when its own updated_at or its plan's is after the cut, so activating, " <>
                "renaming or editing a plan version re-delivers that plan's rows. Deletions " <>
                "are not represented - a row removed, or left behind by a plan that stopped " <>
                "being active, is only visible on a full read. Use this response's `as_of` " <>
                "as the next `since`: it lies no later than the start of the oldest write " <>
                "still in flight, so the next read may re-deliver a row but never skips one."

  # Since ADR-0020 a SOLL plan belongs to a view: the target read/write endpoints
  # accept an optional `view` query/body param (omitted/null = the Gesamt plan).
  # The view is resolved with the shared #445 helper so a bad or unknown view
  # fails with the same structured error contract as the analytics endpoints,
  # instead of crashing or silently steering Gesamt.
  def index(conn, %{"portfolio_id" => portfolio_id} = params) do
    with {:ok, pid} <- IdParam.parse(portfolio_id),
         %Portfolio{} <- Portfolios.get_portfolio(pid),
         {:ok, view} <- ViewParam.resolve(params),
         {:ok, since} <- SinceParam.parse(params),
         {:ok, opts, _plan} <- read_scope(params, pid, view) do
      targets = Targets.list_targets(pid, since_opts(opts, since))

      json(
        conn,
        SinceParam.put_envelope(
          %{data: %{targets: Enum.map(targets, &JSON.target/1)}},
          since,
          @delta_note
        )
      )
    else
      :error -> not_found(conn)
      nil -> not_found(conn)
      {:error, :view} -> invalid_view(conn)
      {:error, :since} -> unprocessable(conn, %{since: ["is invalid"]})
      {:error, :classification_id} -> unprocessable(conn, %{classification_id: ["is invalid"]})
      {:error, {:plan_id, message}} -> unprocessable(conn, %{plan_id: [message]})
      :view_not_found -> not_found(conn)
    end
  end

  def set(conn, %{"portfolio_id" => portfolio_id} = params) do
    with {:ok, pid} <- IdParam.parse(portfolio_id),
         %Portfolio{} <- Portfolios.get_portfolio(pid),
         {:ok, view} <- ViewParam.resolve(params),
         {:ok, scope} <- write_scope(params, pid, view) do
      set_for_portfolio(conn, pid, params, scope)
    else
      :error -> not_found(conn)
      nil -> not_found(conn)
      {:error, :view} -> invalid_view(conn)
      {:error, {:plan_id, message}} -> unprocessable(conn, %{plan_id: [message]})
      :view_not_found -> not_found(conn)
    end
  end

  def delete(conn, %{"portfolio_id" => portfolio_id, "category_id" => category_id} = params) do
    with {:ok, pid} <- IdParam.parse(portfolio_id),
         %Portfolio{} <- Portfolios.get_portfolio(pid),
         {:ok, view} <- ViewParam.resolve(params),
         {:ok, scope} <- write_scope(params, pid, view),
         {:ok, cid} <- IdParam.parse(category_id) do
      case Targets.delete_target(conn.assigns.actor, pid, cid, scope) do
        {:ok, count} -> json(conn, %{data: %{deleted: count}})
        {:error, reason} -> render_error(conn, reason)
      end
    else
      :error -> not_found(conn)
      nil -> not_found(conn)
      {:error, :view} -> invalid_view(conn)
      {:error, {:plan_id, message}} -> unprocessable(conn, %{plan_id: [message]})
      :view_not_found -> not_found(conn)
    end
  end

  # Position-level SOLL (ADR-0030, #481): the position rows (a target per
  # security under a category) plus each affected category's effective roll-up
  # (explicit-or-sum, with the conflict flag). Position targets are written
  # through the same `set` endpoint by adding a `security_id` to a target entry.
  #
  # FR-37 reaching the position level (#740): `min_drift=` (the allocation
  # read's spelling, one parser) keeps only the position rows whose
  # |drift_weight| meets the threshold, where drift is the security's actual
  # weight minus its position SOLL exactly as the allocation computes it —
  # one predicate (`Allocation.drift_at_least?/2`), two surfaces. Kept rows
  # carry `drift_weight` and `drift_target_weight`, the target that drift
  # was measured against; the response states the applied `min_drift`,
  # `position_targets_total` (the pre-filter count) and the drift basis.
  def index_positions(conn, %{"portfolio_id" => portfolio_id} = params) do
    with {:ok, pid} <- IdParam.parse(portfolio_id),
         %Portfolio{} <- Portfolios.get_portfolio(pid),
         {:ok, view} <- ViewParam.resolve(params),
         {:ok, min_drift} <- DriftParam.parse(params),
         {:ok, since} <- SinceParam.parse(params),
         {:ok, opts, plan} <- read_scope(params, pid, view) do
      rows = Targets.list_position_targets(pid, since_opts(opts, since))

      # `effective_targets` is a roll-up derived from the WHOLE plan, never
      # from the delta, so it reads without the cut.
      payload = %{
        data: %{
          position_targets: position_rows(rows, pid, drift_scope(view, plan), min_drift),
          position_targets_total: length(rows),
          min_drift: JSON.decimal(min_drift),
          drift_basis: drift_basis(min_drift, plan),
          effective_targets:
            Enum.map(Targets.effective_targets(pid, opts), &JSON.effective_target/1)
        }
      }

      json(conn, SinceParam.put_envelope(payload, since, @delta_note))
    else
      :error -> not_found(conn)
      nil -> not_found(conn)
      {:error, :view} -> invalid_view(conn)
      {:error, :min_drift} -> unprocessable(conn, %{min_drift: ["is invalid"]})
      {:error, :since} -> unprocessable(conn, %{since: ["is invalid"]})
      {:error, :classification_id} -> unprocessable(conn, %{classification_id: ["is invalid"]})
      {:error, {:plan_id, message}} -> unprocessable(conn, %{plan_id: [message]})
      :view_not_found -> not_found(conn)
    end
  end

  # A row the allocation carries no drift for.
  @no_drift %{drift_weight: nil, drift_target_weight: nil}

  defp position_rows(rows, _pid, _scope, nil), do: Enum.map(rows, &JSON.position_target/1)

  defp position_rows(rows, pid, scope, %Decimal{} = min_drift) do
    drifts = position_drifts(rows, pid, scope)

    rows
    |> Enum.map(&{&1, Map.get(drifts, {&1.classification_id, &1.security_id}, @no_drift)})
    |> Enum.filter(fn {_row, drift} -> Allocation.drift_at_least?(drift, min_drift) end)
    |> Enum.map(fn {row, drift} -> JSON.position_target(row, drift) end)
  end

  # The allocation's own position rows, per classification the listing spans,
  # keyed by `{classification_id, security_id}` — categories and the
  # unassigned pot alike, so a stale row (filed under a category its security
  # left) still finds its drift where the allocation counts it. Each drift
  # travels with the target it was measured against (ADR-0040, amendment of
  # 2026-12-05, point 6): under a short plan that is not the row's
  # `target_weight`.
  defp position_drifts(rows, pid, scope) do
    rows
    |> Enum.map(& &1.classification_id)
    |> Enum.uniq()
    |> Enum.flat_map(fn cid ->
      case Allocation.for_portfolio(pid, cid, scope) do
        {:ok, breakdown} -> allocation_position_drifts(breakdown, cid)
        _other -> []
      end
    end)
    |> Map.new()
  end

  defp allocation_position_drifts(breakdown, cid) do
    category_positions = Enum.flat_map(breakdown.categories, &(&1.positions || []))
    unassigned_positions = (breakdown.unassigned && breakdown.unassigned.positions) || []

    for position <- category_positions ++ unassigned_positions,
        not is_nil(position.drift_weight) do
      {{cid, position.security_id}, Map.take(position, [:drift_weight, :drift_target_weight])}
    end
  end

  # #1185: a plan_id read measures the drift against that plan version, in its
  # own view's scope (a plan_id beside another view is refused), as the
  # allocation would with that version active.
  defp drift_scope(view, nil), do: ViewParam.opts(view)
  defp drift_scope(_view, plan), do: [view: plan.view_id, plan: plan.id]

  defp drift_basis(nil, _plan), do: nil

  defp drift_basis(%Decimal{}, %{status: "draft", id: id}),
    do:
      drift_basis(Decimal.new(0), nil) <>
        "; plan_id #{id} names a draft, so the position targets are the draft's, measured as " <>
        "the allocation would measure them with the draft active, in its view"

  defp drift_basis(%Decimal{}, _plan),
    do:
      "drift_weight = actual weight of the security in the steering basis (securities + counting cash, " <>
        "view-scoped) minus drift_target_weight, the row's position target as the allocation read " <>
        "compared it: target_weight, renormalised as the allocation renormalises a short " <>
        "plan (ADR-0040) beside the cash target, target_weight × (1 − cash target) / (plan sum − " <>
        "cash target), and as stored at a sum of 100 % or above and for an unassigned security; rows " <>
        "without a drift (no allocation row for the security) are filtered out; the comparison is " <>
        "on |drift_weight|, inclusive"

  def delete_position(
        conn,
        %{
          "portfolio_id" => portfolio_id,
          "category_id" => category_id,
          "security_id" => security_id
        } =
          params
      ) do
    with {:ok, pid} <- IdParam.parse(portfolio_id),
         %Portfolio{} <- Portfolios.get_portfolio(pid),
         {:ok, view} <- ViewParam.resolve(params),
         {:ok, scope} <- write_scope(params, pid, view),
         {:ok, cid} <- IdParam.parse(category_id),
         {:ok, sid} <- IdParam.parse(security_id) do
      case Targets.delete_position_target(conn.assigns.actor, pid, cid, sid, scope) do
        {:ok, count} -> json(conn, %{data: %{deleted: count}})
        {:error, reason} -> render_error(conn, reason)
      end
    else
      :error -> not_found(conn)
      nil -> not_found(conn)
      {:error, :view} -> invalid_view(conn)
      {:error, {:plan_id, message}} -> unprocessable(conn, %{plan_id: [message]})
      :view_not_found -> not_found(conn)
    end
  end

  # The per-plan cash target moved out of the portfolio object (ADR-0020). It is
  # readable/writable here per view; `view` omitted reads/writes the Gesamt
  # cash plan, which is the same value the legacy portfolio `cash_target_weight`
  # field still reads and writes (back-compat).
  def show_cash_target(conn, %{"portfolio_id" => portfolio_id} = params) do
    with {:ok, pid} <- IdParam.parse(portfolio_id),
         %Portfolio{} <- Portfolios.get_portfolio(pid),
         {:ok, view} <- ViewParam.resolve(params) do
      weight = Targets.get_cash_target(pid, ViewParam.opts(view))
      json(conn, %{data: JSON.cash_target(weight)})
    else
      :error -> not_found(conn)
      nil -> not_found(conn)
      {:error, :view} -> invalid_view(conn)
      :view_not_found -> not_found(conn)
    end
  end

  def set_cash_target(conn, %{"portfolio_id" => portfolio_id} = params) do
    with {:ok, pid} <- IdParam.parse(portfolio_id),
         %Portfolio{} <- Portfolios.get_portfolio(pid),
         {:ok, view} <- ViewParam.resolve(params),
         {:ok, weight} <- cash_target_weight(params) do
      scope = ViewParam.opts(view)

      case Targets.set_cash_target(conn.assigns.actor, pid, weight, scope) do
        :ok -> json(conn, %{data: JSON.cash_target(Targets.get_cash_target(pid, scope))})
        {:error, :not_found} -> not_found(conn)
        {:error, changeset} -> refused_cash_target(conn, JSON.errors(changeset))
      end
    else
      :error -> not_found(conn)
      nil -> not_found(conn)
      {:error, :view} -> invalid_view(conn)
      {:error, :no_weight} -> refused_cash_target(conn, %{cash_target_weight: ["is required"]})
      :view_not_found -> not_found(conn)
    end
  end

  # A body that does not carry the key names no weight. It is refused, never
  # read as the null that clears: the stored target would go with a misspelt
  # key. A blank text clears, as the plan's changeset reads one; it is read
  # here, so that a clear where nothing is stored stores no empty row.
  defp cash_target_weight(%{"cash_target_weight" => weight}) when is_binary(weight),
    do: {:ok, if(String.trim(weight) != "", do: weight)}

  defp cash_target_weight(%{"cash_target_weight" => weight}), do: {:ok, weight}
  defp cash_target_weight(_params), do: {:error, :no_weight}

  # #1143: the refused row is the plan's cash target.
  defp refused_cash_target(conn, errors), do: unprocessable(conn, Map.put(errors, :row, "cash"))

  # #1133 (ADR-0027, note of 2026-10-08): an optional plan_id addresses one
  # plan version, a draft or the active plan, instead of the view's active
  # plan, which is what a write without it addresses. The plan must be this
  # portfolio's, of the view the request names if it names one, and not
  # archived: an archived version steers nothing, and is reused by
  # activating or duplicating it. The set checks the classification too
  # (`:plan_mismatch`). The archived rule is the context's
  # (`Targets.writable_plan/1`, #1187), which the SOLL editor's writes and
  # these writes meet again inside their transaction.
  defp write_scope(params, pid, view) do
    case Map.get(params, "plan_id") do
      absent when absent in [nil, ""] ->
        {:ok, ViewParam.opts(view)}

      raw ->
        with {:ok, plan} <- writable_plan(raw, pid),
             :ok <- same_view(plan, view) do
          {:ok, [plan: plan.id] ++ ViewParam.opts(view)}
        end
    end
  end

  defp writable_plan(raw, pid) do
    with {:ok, plan_id} <- plan_id(raw),
         {:ok, %{portfolio_id: ^pid} = plan} <- Targets.fetch_plan(plan_id) do
      case Targets.writable_plan(plan) do
        :ok -> {:ok, plan}
        {:error, :plan_archived} -> {:error, {:plan_id, @plan_archived}}
      end
    else
      {:error, {:plan_id, _message}} = error -> error
      _unknown_or_foreign -> {:error, {:plan_id, "is not a plan of this portfolio"}}
    end
  end

  defp plan_id(raw) do
    case IdParam.parse(raw) do
      {:ok, plan_id} -> {:ok, plan_id}
      :error -> {:error, {:plan_id, "is invalid"}}
    end
  end

  # #1185: the reads take the writes' plan_id with the writes' refusals; a
  # classification_id beside it must be the plan's, as the PUT's must.
  defp read_scope(params, pid, view) do
    with {:ok, opts} <- list_opts(params, view) do
      plan_scope(Map.get(params, "plan_id"), opts, pid, view)
    end
  end

  defp plan_scope(absent, opts, _pid, _view) when absent in [nil, ""], do: {:ok, opts, nil}

  defp plan_scope(raw, opts, pid, view) do
    with {:ok, plan} <- writable_plan(raw, pid),
         :ok <- same_view(plan, view),
         :ok <- same_classification(plan, Keyword.get(opts, :classification_id)) do
      {:ok, [plan: plan.id] ++ opts, plan}
    end
  end

  defp same_classification(_plan, nil), do: :ok
  defp same_classification(%{classification_id: cid}, cid), do: :ok

  defp same_classification(_plan, _cid),
    do: {:error, {:plan_id, "is a plan of another classification"}}

  defp same_view(_plan, nil), do: :ok
  defp same_view(%{view_id: view_id}, %{id: view_id}), do: :ok
  defp same_view(_plan, _view), do: {:error, {:plan_id, "is a plan of another view"}}

  defp set_for_portfolio(conn, pid, params, scope) do
    with {:ok, cid} <- IdParam.parse(Map.get(params, "classification_id")),
         entries when is_list(entries) <- Map.get(params, "targets") do
      case Targets.set_targets(conn.assigns.actor, pid, cid, entries, scope) do
        {:ok, targets} ->
          json(conn, %{data: %{targets: Enum.map(targets, &JSON.target/1)}})

        {:error, reason} ->
          render_error(conn, reason)
      end
    else
      :error -> unprocessable(conn, %{classification_id: ["is required"]})
      _ -> unprocessable(conn, %{targets: ["must be a list"]})
    end
  end

  defp since_opts(opts, nil), do: opts
  defp since_opts(opts, %{cut: cut}), do: Keyword.put(opts, :changed_since, cut)

  # #1301: a classification_id that is not an id is refused, as the PUT
  # refuses it, instead of dropped: dropped, the read answered for every
  # classification (or, beside plan_id, the plan's) as if it was not sent.
  # Empty stays absent, as an empty plan_id does.
  defp list_opts(params, view) do
    base = ViewParam.opts(view)

    case Map.get(params, "classification_id") do
      absent when absent in [nil, ""] ->
        {:ok, base}

      raw ->
        case IdParam.parse(raw) do
          {:ok, cid} -> {:ok, [{:classification_id, cid} | base]}
          :error -> {:error, :classification_id}
        end
    end
  end

  defp render_error(conn, %Ecto.Changeset{} = changeset),
    do: unprocessable(conn, changeset |> JSON.errors() |> put_refused_row(changeset))

  defp render_error(conn, :not_found), do: not_found(conn)

  # Archived between the scope check and the write (#1187): the same body.
  defp render_error(conn, :plan_archived),
    do: unprocessable(conn, %{plan_id: [@plan_archived]})

  defp render_error(conn, :plan_mismatch),
    do: unprocessable(conn, %{plan_id: ["is a plan of another classification"]})

  defp render_error(conn, :category_mismatch),
    do: unprocessable(conn, %{detail: "category does not belong to the classification"})

  # UAT polish round: name both ids so the operator can act on the 422 without
  # re-deriving which entry of the batch was rejected.
  defp render_error(conn, {:security_category_mismatch, security_id, category_id}),
    do:
      unprocessable(conn, %{
        detail:
          "security #{security_id} is not under category #{category_id} in this " <>
            "classification — assign it there (or a descendant) first, or file the " <>
            "target under its current category"
      })

  # E25 S4 (G11): one row per category and per position, and a bounded batch.
  defp render_error(conn, {:duplicate_category, category_id}),
    do:
      unprocessable(conn, %{
        detail: "category #{category_id} appears more than once in this batch as a category row"
      })

  defp render_error(conn, {:too_many_targets, cap}),
    do:
      unprocessable(conn, %{
        targets: [
          "at most #{cap} rows per request: one per category and one per assigned security"
        ]
      })

  defp render_error(conn, :invalid_entry),
    do:
      unprocessable(conn, %{targets: ["must be a list of {category_id, target_weight} objects"]})

  # #481 fix round: a present-but-garbage security_id is rejected instead of
  # being silently coerced into a category write.
  defp render_error(conn, :invalid_security_id),
    do: unprocessable(conn, %{targets: ["security_id must be a positive integer or null"]})

  defp render_error(conn, {:duplicate_position, security_id}),
    do:
      unprocessable(conn, %{
        detail:
          "a plan carries one position row per security: security #{security_id} already has " <>
            "a position target under a different category, or appears more than once in this batch"
      })

  # #1143 (#945's API half): a row of the batch refused by its changeset, a
  # weight out of range or too fine, is named beside the field error, read
  # off the changeset as the plan editor reads it: the position under its
  # category, or the category row with security_id null. An entry whose
  # category_id is no id names no row.
  defp put_refused_row(errors, %Ecto.Changeset{data: %Target{}} = changeset) do
    case Ecto.Changeset.get_field(changeset, :category_id) do
      category_id when is_integer(category_id) and category_id > 0 ->
        Map.put(errors, :row, %{
          category_id: category_id,
          security_id: Ecto.Changeset.get_field(changeset, :security_id)
        })

      _no_category ->
        errors
    end
  end

  defp put_refused_row(errors, _changeset), do: errors

  defp invalid_view(conn), do: unprocessable(conn, %{view: ["is invalid"]})

  defp unprocessable(conn, errors) do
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
