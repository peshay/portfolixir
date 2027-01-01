defmodule PortfolixirWeb.Api.V1.TradeController do
  use PortfolixirWeb, :controller

  alias Portfolixir.Catalog
  alias Portfolixir.Ledger
  alias PortfolixirWeb.Api.V1.DateParam
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.ListLimit
  alias PortfolixirWeb.Api.V1.MergedAway

  @max_limit 10_000
  @legs [:open_lots, :closed_trades, :orphan_sells]

  def index(conn, %{"security_id" => security_id} = params) do
    with {:ok, from} <- date_param(params, "from", :from),
         {:ok, to} <- date_param(params, "to", :to),
         {:ok, limit} <- ListLimit.optional(params, :limit, @max_limit),
         {:ok, id} <- IdParam.parse(security_id),
         security when not is_nil(security) <- Catalog.get_security(id) do
      trades =
        security.id
        |> Ledger.list_trades_for_security()
        |> filter_trades(from, to)

      json(conn, %{data: trades |> newest(limit) |> JSON.trades()})
    else
      {:error, field} -> unprocessable(conn, field)
      :error -> not_found(conn)
      nil -> MergedAway.not_found(conn, :security, security_id)
    end
  end

  # Optional date-range filter, applied to each leg by its own date: open lots by
  # open date, closed round-trips by close date, orphan sells by sell date.
  defp filter_trades(trades, nil, nil), do: trades

  defp filter_trades(trades, from, to) do
    %{
      trades
      | open_lots: Enum.filter(trades.open_lots, &in_range?(&1.open_date, from, to)),
        closed_trades: Enum.filter(trades.closed_trades, &in_range?(&1.close_date, from, to)),
        orphan_sells: Enum.filter(trades.orphan_sells, &in_range?(&1.date, from, to))
    }
  end

  # The newest rows of each leg, which the matcher answers oldest first, and
  # how many each leg holds.
  defp newest(trades, limit) do
    pages = Map.new(@legs, &{&1, ListLimit.page_newest(Map.fetch!(trades, &1), limit)})

    trades
    |> Map.merge(Map.new(pages, fn {leg, {rows, _cut}} -> {leg, rows} end))
    |> Map.merge(%{
      limit: limit,
      truncated: Enum.any?(pages, fn {_leg, {_rows, cut}} -> cut end),
      totals: Map.new(@legs, &{&1, length(Map.fetch!(trades, &1))})
    })
  end

  defp in_range?(%Date{} = date, from, to) do
    (is_nil(from) or Date.compare(date, from) != :lt) and
      (is_nil(to) or Date.compare(date, to) != :gt)
  end

  defp in_range?(_date, _from, _to), do: true

  # The bounded date every writer meets (DateParam, F70 review round).
  defp date_param(params, key, field) do
    case DateParam.parse(params, key) do
      {:ok, date} -> {:ok, date}
      :error -> {:error, field}
    end
  end

  defp unprocessable(conn, field) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: %{field => ["is invalid"]}})
  end

  defp not_found(conn) do
    conn
    |> put_status(:not_found)
    |> json(%{errors: %{detail: "not found"}})
  end
end
