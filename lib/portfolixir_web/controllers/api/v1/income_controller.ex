defmodule PortfolixirWeb.Api.V1.IncomeController do
  use PortfolixirWeb, :controller

  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Income
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.ListLimit

  @max_limit 10_000

  def index(conn, %{"portfolio_id" => portfolio_id} = params) do
    with {:ok, id} <- IdParam.parse(portfolio_id),
         portfolio when not is_nil(portfolio) <- Portfolios.get_portfolio(id),
         {:ok, limit} <- ListLimit.optional(params, :limit, @max_limit) do
      json(conn, %{data: id |> Income.for_portfolio() |> newest(limit) |> JSON.income()})
    else
      :error ->
        not_found(conn)

      nil ->
        not_found(conn)

      {:error, :limit} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: %{limit: ["is invalid"]}})
    end
  end

  # The payments stand newest first; the years and positions beside them are
  # made from all of them.
  defp newest(%{transactions: payments} = income, limit) do
    {page, truncated} = ListLimit.page(payments, limit)

    Map.merge(income, %{
      transactions: page,
      limit: limit,
      truncated: truncated,
      transactions_total: length(payments)
    })
  end

  defp not_found(conn) do
    conn
    |> put_status(:not_found)
    |> json(%{errors: %{detail: "not found"}})
  end
end
