defmodule PortfolixirWeb.DashboardWidgetFiguresTest do
  # „Gesamtwert“ at S against the routes it reads.
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.WorldFixtures
  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 1]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  defp loaded(conn), do: conn |> open("/") |> document()

  defp compact(doc, widget), do: Floki.find(doc, "##{widget} [data-form='compact']")
  # An S's slot (Sprint 34 C2): what it draws at every width.
  defp slot(doc, widget, name), do: Floki.find(doc, "##{widget} [data-slot='#{name}']")

  defp money(value), do: Format.money(Decimal.new(value))
  defp percent(value), do: Format.signed_percent(Decimal.new(value)) <> "%"

  # A held position priced today, one with a stale quote (16 days), a
  # closed trade, and cash.
  defp seed do
    world = base_world()
    today = Clock.today()
    fresh = create_security!(name: "Fresh Co", ticker: "FRS")
    stale = create_security!(name: "Stale Co", ticker: "STL")
    deposit!(world, "5000", Date.add(today, -400))
    buy!(world, fresh, quantity: "10", price: "100", date: Date.add(today, -380))
    buy!(world, stale, quantity: "4", price: "50", date: Date.add(today, -380))
    sell!(world, fresh, quantity: "2", price: "130", date: Date.add(today, -20))
    put_quotes!(fresh, [{Date.add(today, -1), "120"}, {today, "125"}])
    put_quote!(stale, Date.add(today, -16), "55")
    Map.merge(world, %{fresh: fresh, stale: stale, today: today})
  end

  # User story:
  # As the operator reading „Gesamtwert“,
  # I want its total, its cash quote, its returns and its quote date to be
  # the figures the agent reads for the same scope and period,
  # so that the widget and the API never disagree.
  #
  # Acceptance criteria:
  # - At S (the template's until Sprint 33, read from a copy stored then;
  #   Sprint 34 C5 made the template's M), at every width since Sprint 34
  #   C2 (ADR-0062's
  #   amendment of 2026-12-03, point 1): the figure is the total and its
  #   currency of GET /api/v1/valuation, its line the dashboard period's
  #   (1J) TTWROR of GET /api/v1/performance?period=1y, its companion the
  #   course in miniature; one markup, no compact form beside it (until
  #   Sprint 34 the compact form drew the total and its change again).
  # - The strip at M: dashboard_d4_widgets_test.exs.
  test "„Gesamtwert“ draws GET /api/v1/valuation and the performance read", %{conn: conn} do
    seed()
    Portfolixir.DashboardFixtures.overview_until_sprint33!()
    doc = loaded(conn)
    valuation = api_data("/api/v1/valuation?include_positions=false")
    one_year = api_data("/api/v1/performance?period=1y")

    total = money(valuation["total_with_cash"])
    figure = slot(doc, "dashboard-wealth", "figure")
    assert text(Floki.find(figure, "[data-count-digits]")) == total
    assert text(Floki.find(figure, ".value-suffix")) == valuation["base_currency"]

    assert text(slot(doc, "dashboard-wealth", "line")) ==
             percent(one_year["ttwror"]) <> " TTWROR · 1Y"

    assert Floki.find(slot(doc, "dashboard-wealth", "companions"), "svg[data-role='total-spark']") !=
             []

    assert Floki.find(doc, "#dashboard-kpi-strip") == []
    assert compact(doc, "dashboard-wealth") == []
  end
end
