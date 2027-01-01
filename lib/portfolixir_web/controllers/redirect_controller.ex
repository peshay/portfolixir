defmodule PortfolixirWeb.RedirectController do
  @moduledoc """
  The addresses of the pages a dashboard took the place of (ADR-0062's second
  amendment of 2027-01-01, points 5 and 6; #1620), so that a link in a note, in
  an agent's memory or in the browser's history stays good.

  Each answers with the address of the starter that draws what the page drew
  (`PortfolixirWeb.LiveMenu.starter_path/2`): the stored one, or the page that
  offers its template. A view, a period and the benchmarks go along. A range
  of days and a widget's own switches do not, because a dashboard's address
  has no place for them.

  A plain HTTP redirect, so it works for a client that opens no socket, and a
  temporary one, because the dashboard that answers is the operator's to
  delete and to make again. It stores nothing.
  """
  use PortfolixirWeb, :controller

  alias Portfolixir.Dashboards
  alias Portfolixir.Periods
  alias PortfolixirWeb.LiveMenu
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.ViewScope

  @benchmarks ~w(benchmark benchmark_order benchmark_rate)

  @doc "`/portfolio`, which was Wealth."
  def wealth(conn, %{"tab" => "allocation"}), do: lead_on(conn, "allocation_targets")
  def wealth(conn, _params), do: lead_on(conn, "holdings")

  @doc "`/income`, the cash flow page's first address (#672)."
  def cashflow(conn, _params), do: redirect(conn, to: "/cashflow")

  defp lead_on(conn, key) do
    params = conn.query_params

    pairs =
      scope(params) ++ period(params) ++ LiveParam.carried(Map.take(params, @benchmarks))

    redirect(conn, to: LiveMenu.starter_path(key, pairs, Dashboards.entries()))
  end

  defp scope(params) do
    case ViewScope.choice(params["view"]) do
      nil -> []
      choice -> [{"scope", to_string(choice)}]
    end
  end

  # The page named a year beside the period.
  defp period(%{"year" => year}) do
    case LiveParam.year(year) do
      nil -> []
      year -> [{"period", "year:#{year}"}]
    end
  end

  defp period(%{"period" => period}) do
    case Periods.resolve(period) do
      {:ok, _term} -> [{"period", period}]
      {:error, _reason} -> []
    end
  end

  defp period(_params), do: []
end
