defmodule PortfolixirWeb.Api.V1.IncomeController do
  use PortfolixirWeb, :controller

  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Income
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.ListLimit

  # #776: over every portfolio the bound is a number of years of the annual
  # matrix, as the sibling cash-flow reads bound theirs.
  @default_years 100
  @max_years 1_000

  # The payments the figures are made from, a row each: all of them unless
  # asked for the newest (ADR-0054, amendment of 2027-01-01, point 3).
  @max_payments 10_000

  def index(conn, %{"portfolio_id" => portfolio_id} = params) do
    with {:ok, id} <- IdParam.parse(portfolio_id),
         portfolio when not is_nil(portfolio) <- Portfolios.get_portfolio(id),
         {:ok, limit} <- ListLimit.optional(params, :limit, @max_payments) do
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

  # Over every portfolio (#1611), beside /external_flows, /costs and
  # /realized_gains. An action of its own: a stray `portfolio_id` in the query
  # must not turn this read into the other one.
  def every_portfolio(conn, params) do
    with {:ok, limit} <- ListLimit.parse(params, @default_years, @max_years),
         {:ok, payments} <- ListLimit.optional(params, :transactions_limit, @max_payments) do
      report = Income.report(limit: limit)
      {page, truncated} = ListLimit.page(report.transactions, payments)

      json(conn, %{
        data:
          JSON.income(
            Map.merge(report, %{
              transactions: page,
              transactions_limit: payments,
              transactions_truncated: truncated,
              transactions_total: length(report.transactions)
            })
          )
      })
    else
      {:error, field} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: %{field => ["is invalid"]}})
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
