defmodule PortfolixirWeb.DashboardScopeGoneInFlightTest do
  # S40 closing act on G2's surface (#1602; R-026's dashboard form): a
  # dashboard opened on a view by its address whose view is deleted while
  # the page's first reads are still on their way. Synthetic data only.
  #
  # async: false -- the test holds the shared `Portfolixir.CappedTasks`
  # supervisor for a moment, so the reads the page asked for start their
  # work only after the delete; no other test may wait on it meanwhile.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 3, view_over!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, heard: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.Format

  # Two depots in one currency: Home holds Alpha Works, Away holds Bravo
  # Freight. The view includes Away's depot only.
  setup do
    Classifications.ensure_builtins()

    home = base_world(name: "Home", cash_name: "Home Cash", depot_name: "Home Depot")
    away = base_world(name: "Away", cash_name: "Away Cash", depot_name: "Away Depot")

    alpha = create_security!(name: "Alpha Works", ticker: "ALPW")
    bravo = create_security!(name: "Bravo Freight", ticker: "BRVF")

    buy!(home, alpha, quantity: "10", price: "100", date: ~D[2026-01-05])
    buy!(away, bravo, quantity: "4", price: "50", date: ~D[2026-01-05])
    put_quote!(alpha, ~D[2026-01-06], "110")
    put_quote!(bravo, ~D[2026-01-06], "55")

    view = view_over!([away.depot], [])
    {:ok, board} = Dashboards.copy_template(Actor.owner_ui(), "holdings", %{})

    %{alpha: alpha, bravo: bravo, view: view, board: board}
  end

  defp position_ids(doc) do
    doc
    |> Floki.find(~s(#dashboard-positions-list tbody [data-role="entry"]))
    |> Floki.attribute("id")
    |> Enum.map(&(&1 |> String.split("-") |> List.last()))
    |> Enum.uniq()
    |> Enum.sort()
  end

  # User story (S40 closing act, G2's surface; #1602, R-026's dashboard form):
  # As the operator who opened a dashboard on a view by its address,
  # I want the dashboard to notice a view deleted while its first reads are
  # still running,
  # so that no footer names the deleted view beside figures that fell back
  # to Everything one by one, with no word why.
  #
  # Acceptance criteria:
  # - Once the reads asked under the view have landed, every footer names
  #   Everything, the dashboard's default; „Kennzahlen“'s total equals
  #   GET /api/v1/valuation's and „Positionen“ lists both depots' rows.
  # - One notice says the view no longer exists and what the dashboard
  #   reads instead.
  test "a view deleted while the first reads run is noticed when they land",
       %{conn: conn, alpha: alpha, bravo: bravo, board: board, view: view} do
    supervisor = Process.whereis(Portfolixir.CappedTasks)
    :sys.suspend(supervisor)

    {:ok, lv, _html} =
      try do
        live(conn, "/dashboards/#{board.id}?scope=#{view.id}")
      after
        {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)
        :sys.resume(supervisor)
      end

    # The reads asked under the view land, then the ones asked again.
    render_async(lv)
    render_async(lv)
    render_async(lv)
    landed = document(lv)

    footers = texts(landed, ~s([data-role="widget-scope"]))
    assert length(footers) == 6
    assert Enum.all?(footers, &(&1 == "View Everything")), inspect(footers)

    valuation = api_data("/api/v1/valuation")
    assert valuation["total_with_cash"] == "120"

    assert heard(landed, ~s([data-role="kf-total"] .widget-figure__value)) |> Enum.uniq() == [
             Format.money(Decimal.new(valuation["total_with_cash"])) <> " EUR"
           ]

    assert position_ids(landed) == Enum.sort([to_string(alpha.id), to_string(bravo.id)])

    assert texts(landed, ~s([data-role="dashboard-scope-gone"])) == [
             "The selected view no longer exists · reads Everything"
           ]
  end
end
