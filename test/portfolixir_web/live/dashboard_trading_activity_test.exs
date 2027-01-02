defmodule PortfolixirWeb.DashboardTradingActivityTest do
  # „Handelsaktivität“ on a dashboard: the period above it, its view and its own
  # switch. What it draws is
  # test/portfolixir_web/dashboard/widgets/trading_activity_test.exs; the widths
  # are test/browser/dashboard_months_test.exs.
  # async: false -- the modules that create dashboards are one group
  # (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, sell!: 3, view_over!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, heard: 2, open: 2, settle: 1]
  import PortfolixirWeb.PeriodMenuHelpers, only: [pick_period: 2]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  @large "#dashboard-trading-activity "
  @medium "#dashboard-trading-activity-2 "

  setup %{conn: conn} do
    world = base_world()
    other = base_world()
    fund = create_security!(ticker: nil)
    year = Clock.today().year

    for {world, price} <- [{world, "100"}, {other, "55"}] do
      deposit!(world, "5000", Date.new!(year - 3, 1, 4))
      buy!(world, fund, quantity: "10", price: price, date: Date.new!(year - 3, 4, 7))
      sell!(world, fund, quantity: "4", price: price, date: Date.new!(year - 1, 9, 15))
    end

    view = view_over!([world.depot], [world.cash])

    dashboard =
      dashboard!("Trades", [
        item("trading_activity", "L", 1, 1, %{}),
        item("trading_activity", "M", 1, 5, %{"view_id" => view.id})
      ])

    %{page: open(conn, "/dashboards/#{dashboard.id}?period=max"), scope: view}
  end

  defp sums(page, tile), do: page |> document() |> heard(tile <> "[data-role='trading-sum']")

  # Both sums as a tile says them: an M's line has the currency after each
  # amount, an L's label before it.
  defp answered(path, params, tile) do
    for {word, key} <- [{"Buys", "buys"}, {"Sells", "sells"}] do
      amount = api_data(path, params)["totals"][key] |> Decimal.new() |> Format.money()
      if tile == @medium, do: "#{word} #{amount} EUR", else: "#{word} EUR #{amount}"
    end
  end

  # User story (ADR-0063 §2; board ux-design-2027-01-01-sprint45/01 ②):
  # As the operator looking at a year and at all of them,
  # I want the trades of the period above the dashboard, in volume or in number,
  # so that I see whether I traded more often or only in larger amounts.
  #
  # Acceptance criteria:
  # - Each tile reads its own view over the dashboard's period, and another
  #   period's figures when that changes.
  # - The switch turns its own tile between volume and count, and keeps what it
  #   shows when the period changes.
  test "the tiles follow the period, and each turns by its own switch", context do
    %{page: page, scope: scope} = context
    all = "/api/v1/trading_activity"
    view = "/api/v1/views/#{scope.id}/trading_activity"

    assert sums(page, @large) == answered(all, [period: "max"], @large)
    assert sums(page, @medium) == answered(view, [period: "max"], @medium)

    page |> element(@medium <> "[phx-value-to='count']") |> render_click()
    settle(page)
    assert sums(page, @medium) == ["Buys 1", "Sells 1"]
    assert sums(page, @large) == answered(all, [period: "max"], @large)

    pick_period(page, "prev_year")
    settle(page)
    assert sums(page, @medium) == ["Buys 0", "Sells 1"]
    assert sums(page, @large) == answered(all, [year: Clock.today().year - 1], @large)
  end
end
