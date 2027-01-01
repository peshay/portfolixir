defmodule PortfolixirWeb.Api.V1.TradingActivityController do
  @moduledoc """
  What was bought and sold per calendar month, over the API (ADR-0063 §2), in
  the performance family's three forms, each answer
  `Portfolixir.Portfolios.TradingActivity`'s:

    * `GET /api/v1/portfolios/:portfolio_id/trading_activity`, in the
      portfolio's base currency, with an optional `view=`;
    * `GET /api/v1/views/:view_id/trading_activity`, the view across all
      portfolios, in EUR, echoed as `view`;
    * `GET /api/v1/trading_activity`, every depot, in EUR.

  `period=`, `year=` and `from=`/`to=` are the performance read's
  (`PortfolixirWeb.Api.V1.PeriodParam`), and so are the refusals.
  """
  use PortfolixirWeb, :controller

  alias Portfolixir.Buckets
  alias Portfolixir.Buckets.View
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.TradingActivity
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.PeriodParam
  alias PortfolixirWeb.Api.V1.ViewParam

  def index(conn, %{"portfolio_id" => portfolio_id} = params) do
    with {:ok, id} <- IdParam.parse(portfolio_id),
         portfolio when not is_nil(portfolio) <- Portfolios.get_portfolio(id),
         {:ok, view} <- ViewParam.resolve(params) do
      answer(conn, params, view, &TradingActivity.for_portfolio(id, &1 ++ ViewParam.opts(view)))
    else
      {:error, :view} -> unprocessable(conn, %{view: ["is invalid"]})
      _missing -> not_found(conn)
    end
  end

  def show(conn, %{"view_id" => view_id} = params) do
    with {:ok, id} <- IdParam.parse(view_id),
         %View{} = view <- Buckets.get_view(id) do
      answer(conn, params, view, &TradingActivity.for_view(id, &1))
    else
      _missing -> not_found(conn)
    end
  end

  def total(conn, params), do: answer(conn, params, nil, &TradingActivity.for_view(nil, &1))

  defp answer(conn, params, view, read) do
    with {:ok, period} <- PeriodParam.resolve(params),
         {:ok, activity} <- read.(period: period) do
      json(conn, %{data: activity |> JSON.trading_activity() |> ViewParam.put_active(view)})
    else
      {:error, :invalid_period} -> unprocessable(conn, %{period: ["is invalid"]})
      # The view vanished between the lookup and the read: a plain 404.
      {:error, :view_not_found} -> not_found(conn)
    end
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
