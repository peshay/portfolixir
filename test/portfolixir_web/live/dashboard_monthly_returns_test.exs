defmodule PortfolixirWeb.DashboardMonthlyReturnsTest do
  # „Rendite je Monat“ on a dashboard: each tile's own switch, its view and its
  # years, whatever period stands above. What a cell and the foot say is
  # test/portfolixir_web/dashboard/widgets/monthly_returns_test.exs; the widths
  # are test/browser/dashboard_months_test.exs.
  # async: false -- the modules that create dashboards are one group
  # (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book_days!: 3, create_security!: 1, view_over!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, settle: 1, text: 2, texts: 2]

  alias Portfolixir.Clock
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  @large "#dashboard-monthly-returns "
  @row "#dashboard-monthly-returns-2 "

  # Two depots, each with a fund of its own, and a view over the first.
  setup %{conn: conn} do
    world = base_world()
    other = base_world()
    year = Clock.today().year

    for {%{} = world, close} <- [{world, "112"}, {other, "93"}] do
      book_days!(world, create_security!(ticker: nil), [
        {Date.new!(year - 1, 3, 12), deposit: "1000", buy: {"10", "100"}, close: "100"},
        {Date.new!(year - 1, 5, 29), close: close}
      ])
    end

    view = view_over!([world.depot], [world.cash])

    dashboard =
      dashboard!("Months", [
        item("monthly_returns", "L", 1, 1, %{}),
        item("monthly_returns", "row", 1, 5, %{"view_id" => view.id})
      ])

    %{
      page: open(conn, "/dashboards/#{dashboard.id}?period=1m"),
      dashboard: dashboard,
      scope: view
    }
  end

  defp press(page, tile, unit) do
    page
    |> element(tile <> "[data-role='tile-switch'] [phx-value-to='#{unit}']")
    |> render_click()

    settle(page)
  end

  defp figures(page, tile) do
    drawn = page |> document() |> Floki.filter_out(".visually-hidden")
    for text <- texts(drawn, tile <> "[data-role='months-figure']"), text != "", do: text
  end

  defp answered(path, key) do
    format =
      if key == "return", do: &Format.signed_percent/1, else: &Format.signed_decimal(&1, 0)

    for %{"months" => months} <- api_data(path, calendar: "true")["calendar"]["years"],
        month <- 1..12,
        figure = months["#{month}"][key],
        do: format.(Decimal.new(figure))
  end

  # User story (ADR-0063 §1; board ux-design-2027-01-01-sprint45/01 ①):
  # As the operator with the months of my whole depot beside those of one view,
  # I want to turn one of them to money and back,
  # so that I read how much a month was worth without losing the other.
  #
  # Acceptance criteria:
  # - Each tile reads its own view, whole years, whatever period stands above;
  #   it names no period.
  # - The switch turns its own tile alone; nothing of it is stored.
  # - A value the switch does not offer, or a tile that is not there, changes
  #   nothing.
  test "each tile turns its own figures, over whole years of its view", context do
    %{page: page, dashboard: dashboard, scope: scope} = context
    all = "/api/v1/performance"
    view = "/api/v1/views/#{scope.id}/performance"

    assert figures(page, @large) == answered(all, "return")
    assert figures(page, @row) == answered(view, "return")
    refute answered(all, "return") == answered(view, "return")
    refute has_element?(page, @large <> "[data-role='widget-period']")
    assert text(document(page), @row <> "[data-role='widget-scope']") =~ scope.name

    press(page, @row, "money")
    assert figures(page, @row) == answered(view, "result")
    assert figures(page, @large) == answered(all, "return")

    for {item, to} <- [{"monthly_returns-2", "gold"}, {"monthly_returns-9", "percent"}] do
      render_hook(page, "tile_switch", %{"item" => item, "to" => to})
    end

    assert figures(page, @row) == answered(view, "result")

    press(page, @row, "percent")
    assert figures(page, @row) == answered(view, "return")

    assert Repo.reload!(Repo.get!(Portfolixir.Dashboards.Dashboard, dashboard.id)).lock_version ==
             1
  end
end
