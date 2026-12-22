defmodule PortfolixirWeb.Api.V1.CashAccountController do
  use PortfolixirWeb, :controller

  # #853: a wrapper that is not a JSON object is a 422 naming it, never a 500.
  plug(PortfolixirWeb.Api.V1.BodyObject, "cash_account" when action in [:create, :update])

  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.MergedAway
  alias PortfolixirWeb.Api.V1.ReferencedConflict

  def index(conn, _params) do
    balances = Ledger.cash_balances()

    data =
      Portfolios.list_cash_accounts()
      |> Enum.map(fn account ->
        balance = Map.get(balances, account.id, Decimal.new("0"))

        account
        |> JSON.cash_account()
        |> Map.put(:balance, JSON.decimal(balance))
      end)

    json(conn, %{data: data})
  end

  def show(conn, %{"id" => id}) do
    with {:ok, cid} <- IdParam.parse(id),
         %CashAccount{} = account <- Portfolios.get_cash_account(cid) do
      json(conn, %{data: JSON.cash_account(account)})
    else
      # ADR-0050 §12: a merged-away account names the one it lives on.
      _ -> MergedAway.not_found(conn, :cash_account, id)
    end
  end

  def create(conn, params) do
    # ADR-0024: no portfolio decision required — a missing portfolio_id
    # resolves to the deterministic internal default; an explicit id keeps
    # winning for compatibility clients.
    attrs =
      params
      |> Map.get("cash_account", %{})
      |> default_portfolio_binding(conn.assigns.actor)

    case Portfolios.create_cash_account(conn.assigns.actor, attrs) do
      {:ok, account} ->
        conn
        |> put_status(:created)
        |> json(%{data: JSON.cash_account(account)})

      {:error, changeset} ->
        unprocessable(conn, JSON.errors(changeset))
    end
  end

  def update(conn, %{"id" => id} = params) do
    # Never let an update move an account into a different portfolio.
    attrs = params |> Map.get("cash_account", %{}) |> Map.drop(["portfolio_id"])

    with {:ok, cid} <- IdParam.parse(id),
         %CashAccount{} = account <- Portfolios.get_cash_account(cid),
         {:ok, updated} <- Portfolios.update_cash_account(conn.assigns.actor, account, attrs) do
      json(conn, %{data: JSON.cash_account(updated)})
    else
      nil -> not_found(conn)
      :error -> not_found(conn)
      {:error, :not_found} -> not_found(conn)
      {:error, changeset} -> unprocessable(conn, JSON.errors(changeset))
    end
  end

  def delete(conn, %{"id" => id}) do
    with {:ok, cid} <- IdParam.parse(id),
         %CashAccount{} = account <- Portfolios.get_cash_account(cid) do
      case Portfolios.delete_cash_account(conn.assigns.actor, account) do
        {:ok, _} ->
          send_resp(conn, :no_content, "")

        {:error, {:referenced, referenced_by}} ->
          ReferencedConflict.render(conn, account, referenced_by)

        {:error, :raced} ->
          ReferencedConflict.render_raced(conn, account)

        {:error, :not_found} ->
          not_found(conn)

        {:error, %Ecto.Changeset{} = changeset} ->
          unprocessable(conn, JSON.errors(changeset))
      end
    else
      nil -> not_found(conn)
      :error -> not_found(conn)
    end
  end

  @doc """
  Records an absolute cash-balance snapshot for one account (ADR-0009): the
  current balance as of `date`, without mirroring every booking. Body:
  `{"date": "2026-06-01", "amount": "4250.00"}` (`notes` optional). A refused
  amount answers 422 on `errors.amount`.
  """
  def set_balance(conn, %{"id" => id} = params) do
    attrs = Map.take(params, ["date", "amount", "notes"])

    with {:ok, cid} <- IdParam.parse(id),
         %CashAccount{} = account <- Portfolios.get_cash_account(cid),
         {:ok, transaction} <- Ledger.set_cash_balance(conn.assigns.actor, account, attrs) do
      conn
      |> put_status(:created)
      |> json(%{data: JSON.transaction(transaction)})
    else
      nil -> not_found(conn)
      :error -> not_found(conn)
      {:error, changeset} -> unprocessable(conn, balance_errors(changeset))
    end
  end

  # The snapshot is stored as a booking whose `gross_amount` is the body's
  # `amount`: a refusal names the field the caller sends.
  defp balance_errors(changeset) do
    case changeset |> JSON.errors() |> Map.pop(:gross_amount) do
      {nil, errors} -> errors
      {messages, errors} -> Map.put(errors, :amount, messages)
    end
  end

  defp default_portfolio_binding(attrs, actor) when is_map(attrs) do
    case Map.get(attrs, "portfolio_id") do
      value when value in [nil, ""] ->
        Map.put(attrs, "portfolio_id", Portfolios.default_portfolio(actor).id)

      _explicit ->
        attrs
    end
  end

  defp default_portfolio_binding(attrs, _actor), do: attrs

  @doc """
  Removes one former name of the account (ADR-0050 §4), journaled under the
  token, and answers the account:
  `DELETE /api/v1/cash_accounts/:id/former_names?name=<name>`. An import that still
  names the removed name then creates a new account. A name the account does
  not carry answers 404, a missing `name` 422.
  """
  def remove_former_name(conn, %{"id" => id} = params) do
    with {:ok, account_id} <- IdParam.parse(id),
         %CashAccount{} = account <- Portfolios.get_cash_account(account_id),
         {:ok, name} <- former_name_param(params),
         {:ok, updated} <-
           Portfolios.remove_cash_account_former_name(conn.assigns.actor, account, name) do
      json(conn, %{data: JSON.cash_account(updated)})
    else
      :blank -> unprocessable(conn, %{name: ["can't be blank"]})
      {:error, :not_a_former_name} -> not_found(conn, "not a former name of this account")
      {:error, %Ecto.Changeset{} = changeset} -> unprocessable(conn, JSON.errors(changeset))
      _not_found -> not_found(conn)
    end
  end

  defp former_name_param(%{"name" => name}) when is_binary(name) and name != "", do: {:ok, name}
  defp former_name_param(_params), do: :blank

  defp unprocessable(conn, errors) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: errors})
  end

  defp not_found(conn, detail \\ "not found") do
    conn
    |> put_status(:not_found)
    |> json(%{errors: %{detail: detail}})
  end
end
