defmodule PortfolixirWeb.Api.V1.RealizedGainsController do
  use PortfolixirWeb, :controller

  alias Portfolixir.Portfolios.RealizedGains
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.ListLimit

  # #776: the bound of a roll-up is a number of years of its annual matrix,
  # newest first; the payload's computation_basis names a cut when one
  # happened. Sized above any real ledger so a routine read never sees it.
  @default_limit 100
  @max_limit 1_000

  # The closed trades the figures are made from, a row each: all of them
  # unless asked for the newest (ADR-0054, amendment of 2027-01-01, point 3).
  @max_trades 10_000

  # Issue #724: the realized-gains roll-up, cross-security and
  # cross-portfolio (FIFO trades match per security across portfolios), so
  # the route is global like /holdings/by_security. The FX basis (D-1)
  # travels in the payload.
  def index(conn, params) do
    with {:ok, limit} <- ListLimit.parse(params, @default_limit, @max_limit),
         {:ok, trades_limit} <- ListLimit.optional(params, :trades_limit, @max_trades) do
      report = [limit: limit] |> RealizedGains.report() |> newest(trades_limit)
      json(conn, %{data: JSON.realized_gains(report)})
    else
      {:error, field} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: %{field => ["is invalid"]}})
    end
  end

  defp newest(%{trades: trades} = report, limit) do
    {page, truncated} = ListLimit.page(trades, limit)

    Map.merge(report, %{
      trades: page,
      trades_limit: limit,
      trades_truncated: truncated,
      trades_total: length(trades)
    })
  end
end
