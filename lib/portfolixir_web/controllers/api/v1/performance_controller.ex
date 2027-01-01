defmodule PortfolixirWeb.Api.V1.PerformanceController do
  use PortfolixirWeb, :controller

  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Performance
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.PeriodParam
  alias PortfolixirWeb.Api.V1.ViewParam

  def index(conn, %{"portfolio_id" => portfolio_id} = params) do
    with {:ok, id} <- IdParam.parse(portfolio_id),
         portfolio when not is_nil(portfolio) <- Portfolios.get_portfolio(id),
         {:ok, view} <- ViewParam.resolve(params),
         {:ok, period} <- PeriodParam.resolve(params),
         {:ok, calendar} <- PeriodParam.calendar(params) do
      include_series? = Map.get(params, "series") in ["true", "1"]
      opts = [period: period, calendar: calendar] ++ ViewParam.opts(view)

      case Performance.for_portfolio(id, opts) do
        {:ok, result} ->
          data = result |> JSON.performance(include_series?) |> ViewParam.put_active(view)
          json(conn, %{data: data})

        {:error, :invalid_period} ->
          invalid_period(conn)

        # The view vanished between resolve and read (fix round TOCTOU):
        # still a plain 404, never a 500.
        {:error, :view_not_found} ->
          not_found(conn)
      end
    else
      :error -> not_found(conn)
      nil -> not_found(conn)
      {:error, :view} -> unprocessable(conn, %{view: ["is invalid"]})
      # A malformed year or half-given range (#563) is a plain 422, matching
      # the unknown-period contract.
      {:error, :invalid_period} -> invalid_period(conn)
      {:error, :calendar} -> unprocessable(conn, %{calendar: ["is invalid: true or false"]})
      :view_not_found -> not_found(conn)
    end
  end

  defp invalid_period(conn) do
    unprocessable(conn, %{period: ["is invalid"]})
  end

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
