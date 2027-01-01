defmodule PortfolixirWeb.Api.V1.ClassificationController do
  use PortfolixirWeb, :controller

  plug(PortfolixirWeb.Api.V1.BodyObject, "classification" when action in [:create, :update])

  plug(
    PortfolixirWeb.Api.V1.BodyObject,
    "category" when action in [:create_category, :update_category]
  )

  alias Portfolixir.Classifications
  alias Portfolixir.Classifications.Classification
  alias PortfolixirWeb.Api.V1.DryRunParam
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.PolicyConflict

  # assignments=count (ADR-0054, amendment of 2027-01-01, point 3): a row per
  # security and tree is most of this answer, and who looks for a category's
  # id needs none of them.
  def index(conn, params) do
    case params["assignments"] do
      all when all in [nil, "", "all"] ->
        json(conn, %{data: Enum.map(Classifications.list_trees(), &JSON.classification_tree/1)})

      "count" ->
        trees = Enum.map(Classifications.list_trees(), &JSON.classification_tree_counts/1)
        json(conn, %{data: trees})

      _other ->
        unprocessable(conn, %{assignments: ["must be all or count"]})
    end
  end

  def create(conn, params) do
    attrs = Map.get(params, "classification", %{})

    case Classifications.create_classification(conn.assigns.actor, attrs) do
      {:ok, classification} ->
        conn
        |> put_status(:created)
        |> json(%{data: JSON.classification(classification)})

      {:error, changeset} ->
        unprocessable(conn, JSON.errors(changeset))
    end
  end

  def update(conn, %{"id" => id} = params) do
    attrs = Map.get(params, "classification", %{})

    with {:ok, cid} <- IdParam.parse(id),
         %Classification{} = classification <- Classifications.get_classification(cid) do
      case Classifications.update_classification(conn.assigns.actor, classification, attrs) do
        {:ok, classification} ->
          json(conn, %{data: JSON.classification(classification)})

        {:error, reason} ->
          render_error(conn, reason)
      end
    else
      nil -> not_found(conn)
      :error -> not_found(conn)
    end
  end

  # dry_run=true (Sprint 25 X1, #894): the same delete, rolled back, answers
  # what it would remove, or the refusal the delete answers.
  def delete(conn, %{"id" => id}) do
    with {:ok, dry_run} <- DryRunParam.parse(conn),
         {:ok, cid} <- IdParam.parse(id),
         %Classification{} = classification <- Classifications.get_classification(cid) do
      actor = conn.assigns.actor

      if dry_run do
        actor
        |> Classifications.dry_run_delete_classification(classification)
        |> render_dry_run(conn, "classification")
      else
        actor
        |> Classifications.delete_classification(classification)
        |> render_delete(conn, "classification")
      end
    else
      {:error, {:dry_run_param, errors}} -> DryRunParam.invalid(conn, errors)
      nil -> not_found(conn)
      :error -> not_found(conn)
    end
  end

  # A delete's answer; its dry run answers what it would remove, and is
  # refused as the delete is.
  defp render_dry_run({:ok, removed}, conn, _kind), do: DryRunParam.answer(conn, removed)

  defp render_dry_run({:error, :concurrent_change}, conn, _kind),
    do: DryRunParam.concurrent_change(conn)

  defp render_dry_run(refused, conn, kind), do: render_delete(refused, conn, kind)

  defp render_delete({:ok, _deleted}, conn, _kind), do: json(conn, %{data: %{deleted: true}})

  defp render_delete({:error, {:policy_rules, rules}}, conn, kind),
    do: PolicyConflict.render(conn, rules, kind)

  defp render_delete({:error, reason}, conn, _kind), do: render_error(conn, reason)

  def create_category(conn, %{"classification_id" => classification_id} = params) do
    with {:ok, id} <- IdParam.parse(classification_id) do
      attrs = params |> Map.get("category", %{}) |> Map.put("classification_id", id)

      case Classifications.create_category(conn.assigns.actor, attrs) do
        {:ok, category} ->
          conn
          |> put_status(:created)
          |> json(%{data: JSON.category(category)})

        {:error, reason} ->
          render_error(conn, reason)
      end
    else
      :error -> not_found(conn)
    end
  end

  def update_category(conn, %{"classification_id" => classification_id, "id" => id} = params) do
    # Only patch user-editable fields; never let a request re-home a category
    # into a different classification.
    attrs = params |> Map.get("category", %{}) |> Map.drop(["classification_id"])

    with {:ok, cid} <- IdParam.parse(classification_id),
         {:ok, category_id} <- IdParam.parse(id),
         %{classification_id: ^cid} = category <- Classifications.get_category(category_id) do
      case Classifications.update_category(conn.assigns.actor, category, attrs) do
        {:ok, category} -> json(conn, %{data: JSON.category(category)})
        {:error, reason} -> render_error(conn, reason)
      end
    else
      :error -> not_found(conn)
      nil -> not_found(conn)
      %{} -> not_found(conn)
    end
  end

  def delete_category(conn, %{"classification_id" => classification_id, "id" => id}) do
    with {:ok, dry_run} <- DryRunParam.parse(conn),
         {:ok, cid} <- IdParam.parse(classification_id),
         {:ok, category_id} <- IdParam.parse(id),
         %{classification_id: ^cid} = category <- Classifications.get_category(category_id) do
      actor = conn.assigns.actor

      if dry_run do
        actor
        |> Classifications.dry_run_delete_category(category)
        |> render_dry_run(conn, "category")
      else
        actor
        |> Classifications.delete_category(category)
        |> render_delete(conn, "category")
      end
    else
      {:error, {:dry_run_param, errors}} -> DryRunParam.invalid(conn, errors)
      :error -> not_found(conn)
      nil -> not_found(conn)
      %{} -> not_found(conn)
    end
  end

  def assign(conn, %{"classification_id" => classification_id} = params) do
    with {:ok, cid} <- IdParam.parse(classification_id),
         {:ok, security_id} <- IdParam.parse(Map.get(params, "security_id")),
         {:ok, category_id} <- IdParam.parse(Map.get(params, "category_id")) do
      previous = Classifications.get_assignment(security_id, cid)

      case Classifications.assign_security(conn.assigns.actor, security_id, cid, category_id) do
        {:ok, assignment} ->
          json(conn, %{data: assignment_result(assignment, previous)})

        {:error, reason} ->
          render_error(conn, reason)
      end
    else
      :error -> not_found(conn)
    end
  end

  def assign_bulk(conn, %{"classification_id" => classification_id} = params) do
    with {:ok, cid} <- IdParam.parse(classification_id),
         {:ok, category_id} <- IdParam.parse(Map.get(params, "category_id")),
         {:ok, security_ids} <- IdParam.parse_list(Map.get(params, "security_ids")) do
      case Classifications.assign_securities(conn.assigns.actor, security_ids, cid, category_id) do
        {:ok, count} ->
          json(conn, %{
            data: %{assigned: count, category_id: category_id, security_ids: security_ids}
          })

        {:error, reason} ->
          render_error(conn, reason)
      end
    else
      :error -> not_found(conn)
    end
  end

  # Reports whether the assignment was newly created, moved between categories,
  # or already pointed at the target category.
  defp assignment_result(assignment, previous) do
    status =
      cond do
        is_nil(previous) -> "created"
        previous.category_id == assignment.category_id -> "unchanged"
        true -> "moved"
      end

    assignment
    |> JSON.assignment()
    |> Map.put(:status, status)
    |> Map.put(:previous_category_id, previous && previous.category_id)
  end

  def unassign(conn, %{"classification_id" => classification_id, "security_id" => security_id}) do
    with {:ok, cid} <- IdParam.parse(classification_id),
         {:ok, sid} <- IdParam.parse(security_id) do
      {:ok, count} = Classifications.unassign_security(conn.assigns.actor, sid, cid)
      json(conn, %{data: %{unassigned: count}})
    else
      :error -> not_found(conn)
    end
  end

  defp render_error(conn, %Ecto.Changeset{} = changeset),
    do: unprocessable(conn, JSON.errors(changeset))

  defp render_error(conn, :not_found), do: not_found(conn)
  defp render_error(conn, :category_not_found), do: not_found(conn)

  defp render_error(conn, :builtin_locked),
    do: unprocessable(conn, %{detail: "classification is built-in and cannot be edited"})

  defp render_error(conn, :category_mismatch),
    do: unprocessable(conn, %{detail: "category does not belong to the classification"})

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
