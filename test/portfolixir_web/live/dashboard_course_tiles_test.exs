defmodule PortfolixirWeb.DashboardCourseTilesTest do
  # Sprint 38 K2, „the course“ (ADR-0062's amendment of 2026-12-08, points
  # 1 and 2; boards 02 ① and 03 „Verlauf und Wert“ of
  # `design-language/mockups/ux-design-2026-12-08-sprint38/`): „Gesamtwert“
  # L and „Wertentwicklung“ L on the shared plot. Every figure a tile draws
  # and the last point of its course are compared with the API's answer for
  # the same scope (Everything) and period (1J, the dashboard's default),
  # called through the conn with the API's bearer token. Synthetic data
  # only.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures
  import PortfolixirWeb.PreferenceCookieHelpers

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.Format

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

  defp loaded(conn, path) do
    {:ok, view, _html} = live(conn, path)
    render_async(view)
    view |> render() |> Floki.parse_document!()
  end

  defp store!(items) do
    layout =
      Enum.map(items, fn {kind, size, col, row} ->
        %{"kind" => kind, "size" => size, "col" => col, "row" => row}
      end)

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "K2", "layout" => layout})

    "/dashboards/#{dashboard.id}"
  end

  # The tile's slot `name` in its wide form, where an L draws its parts.
  defp slot(doc, tile, name),
    do: Floki.find(doc, "##{tile} [data-form='wide'] [data-slot='#{name}']")

  defp money(value), do: Format.money(Decimal.new(value))
  defp percent(value), do: Format.signed_percent(Decimal.new(value)) <> "%"

  defp last_point(doc, tile) do
    [value] =
      doc
      |> Floki.find("##{tile} [data-slot='body'] [data-chart='course'] [data-role='plot-last']")
      |> Floki.attribute("data-value")

    Decimal.new(value)
  end

  # A year and more of history in EUR only, two positions, a sale and cash:
  # every balance and position valued, so the total leaves nothing out.
  defp seed do
    world = base_world()
    today = Clock.today()
    alpha = create_security!(name: "Alpha Works", ticker: "ALW")
    beta = create_security!(name: "Beta Lines", ticker: "BTL")
    deposit!(world, "5000", Date.add(today, -420))
    buy!(world, alpha, quantity: "10", price: "100", date: Date.add(today, -400))
    buy!(world, beta, quantity: "20", price: "50", date: Date.add(today, -390))
    sell!(world, alpha, quantity: "2", price: "130", date: Date.add(today, -30))

    put_quotes!(alpha, [
      {Date.add(today, -400), "100"},
      {Date.add(today, -200), "112"},
      {Date.add(today, -90), "125"},
      {Date.add(today, -1), "120"},
      {today, "126"}
    ])

    put_quotes!(beta, [
      {Date.add(today, -390), "50"},
      {Date.add(today, -180), "44"},
      {Date.add(today, -60), "47"},
      {today, "52"}
    ])

    Map.merge(world, %{alpha: alpha, beta: beta, today: today})
  end

  defp usd_account!(world, name, balance) do
    {:ok, account} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: name,
        currency_code: "USD",
        liquidity_role: "free_cash"
      })

    {:ok, _} =
      Portfolixir.Ledger.set_cash_balance(Actor.owner_ui(), account, %{
        date: Date.add(Clock.today(), -5),
        amount: balance
      })

    account
  end

  # User story (board 03 „Verlauf und Wert“, „Gesamtwert“ L; the plan's
  # D-1, exit criterion 5):
  # As the operator reading „Gesamtwert“ at L,
  # I want the total as the figure, the period's TTWROR on its line, the
  # M's three companions and the value's course with its axis filling the
  # body,
  # so that the large tile shows more of the same and its course ends on
  # the figure the agent reads.
  #
  # Acceptance criteria:
  # - Each part in its slot: the figure (the total, GET /api/v1/valuation's
  #   total_with_cash), the line (the TTWROR of GET /api/v1/performance
  #   for 1J), the companions (the period's result, its IRR, the cash
  #   quote), the body (the course on the shared plot, `[data-chart]`).
  # - The course's last point is the performance read's end value for the
  #   same view and period (the course is that read's daily value), and on
  #   this seed, where the total leaves nothing out, the figure above it.
  # - The value axis is an amount's: values in the gutter, the dates under
  #   it.
  test "„Gesamtwert“ L draws the total, its companions and the value's course", %{conn: conn} do
    seed()
    doc = loaded(conn, store!([{"total_value", "L", 1, 1}]))

    valuation = api("/api/v1/valuation?include_positions=false")
    one_year = api("/api/v1/performance?period=1y")

    assert text(Floki.find(slot(doc, "dashboard-wealth", "figure"), "[data-count-digits]")) ==
             money(valuation["total_with_cash"])

    assert text(slot(doc, "dashboard-wealth", "line")) ==
             percent(one_year["ttwror"]) <> " TTWROR · 1Y"

    assert text(Floki.find(slot(doc, "dashboard-wealth", "companions"), "dt")) ==
             "Result · 1Y IRR · 1Y Cash quote"

    body = slot(doc, "dashboard-wealth", "body")
    assert [_course] = Floki.find(body, "figure[data-chart='course']")
    assert Floki.find(body, "[data-role='plot-value']") != []
    assert Floki.find(body, "[data-role='plot-date']") != []

    last = last_point(doc, "dashboard-wealth")
    assert Decimal.equal?(last, Decimal.new(one_year["end_value"]))
    assert Decimal.equal?(last, Decimal.new(valuation["total_with_cash"]))

    # The old 180 px line is gone.
    assert Floki.find(doc, "#dashboard-wealth svg.widget-line") == []
  end

  # User story (ADR-0062's amendment of 2026-12-08, point 2: „Gesamtwert“
  # L says its note in brief):
  # As the operator reading „Gesamtwert“ at L,
  # I want what the total leaves out said in brief on the footer's line,
  # the whole note in its tooltip and for a screen reader,
  # so that the note no longer takes a third of the tile.
  #
  # Acceptance criteria:
  # - The footer's line shows the brief words „Not all in the total“, no
  #   data note box and no link of its own (the footer's „In Wealth →“
  #   opens the same page).
  # - The whole note — every group's count, the names with their native
  #   balances — is the line's tooltip and its text for a screen reader.
  test "„Gesamtwert“ L says its note in brief, the whole note in the tooltip", %{conn: conn} do
    world = seed()
    usd_account!(world, "USD Settlement", "1850")
    doc = loaded(conn, store!([{"total_value", "L", 1, 1}]))

    whole =
      "Not in the total: 1 cash account with no exchange rate to EUR — USD Settlement (1,850.00 USD)."

    [line] = Floki.find(doc, "#dashboard-wealth [data-role='wealth-card-excluded-short']")

    assert text(Floki.find([line], "[data-role='wealth-card-excluded-brief']")) ==
             "Not all in the total"

    assert Floki.attribute([line], "title") == [whole]
    assert text(Floki.find([line], ".visually-hidden")) == whole
    assert Floki.find([line], "a") == []
    assert Floki.find(doc, "#dashboard-wealth .data-note") == []

    assert ["/portfolio"] ==
             doc |> Floki.find("#dashboard-wealth .widget__foot > a") |> Floki.attribute("href")
  end

  # User story (the plan's K2 row: an empty series and one point; D-4):
  # As the operator whose period holds fewer than two days,
  # I want „Gesamtwert“ L to say so in one quiet line,
  # so that the tile never draws a broken path or an empty plot.
  #
  # Acceptance criteria:
  # - With every booking today (one day in the period) the body holds no
  #   plot and one line, „One day: no line“; the figure stays.
  # - Over last year, before the first booking (no day in the period), the
  #   line says so: „No day in this period: no line“.
  test "„Gesamtwert“ L with one day or none draws a quiet line, not a plot", %{conn: conn} do
    world = base_world()
    deposit!(world, "1000", Clock.today())
    path = store!([{"total_value", "L", 1, 1}])
    doc = loaded(conn, path)

    assert Floki.find(doc, "#dashboard-wealth [data-chart]") == []

    assert text(slot(doc, "dashboard-wealth", "body")) == "One day: no line"

    assert text(Floki.find(slot(doc, "dashboard-wealth", "figure"), "[data-count-digits]")) ==
             money("1000")

    assert api("/api/v1/performance?period=prev_year&series=true")["series"] == []
    doc = loaded(conn, path <> "?period=prev_year")

    assert Floki.find(doc, "#dashboard-wealth [data-chart]") == []
    assert text(slot(doc, "dashboard-wealth", "body")) == "No day in this period: no line"
  end

  # User story (the plan's D-1, exit criterion 7):
  # As the operator who turned the privacy mode on,
  # I want „Gesamtwert“ L to show no amount, on its axis or in its text,
  # so that the large tile keeps the figures off a screen others see.
  #
  # Acceptance criteria:
  # - The value axis draws its hairlines and no value; the last point
  #   names no value; the figure, the result and the note's tooltip show
  #   no digit of an amount; the percentages stay.
  test "„Gesamtwert“ L in the privacy mode shows no amount", %{conn: conn} do
    world = seed()
    usd_account!(world, "USD Settlement", "1850")
    conn = put_preference_cookie(conn, "portfolixir_privacy", "on")
    doc = loaded(conn, store!([{"total_value", "L", 1, 1}]))

    one_year = api("/api/v1/performance?period=1y")
    tile = Floki.find(doc, "#dashboard-wealth")
    # The render ran in this process with the mode on; the amounts the
    # tile must not show are formatted with it off.
    PortfolixirWeb.PrivacyMode.put(false)

    assert Enum.all?(Floki.find(tile, "[data-role='plot-value']"), &(text([&1]) == ""))

    assert doc
           |> Floki.find("#dashboard-wealth [data-role='plot-last']")
           |> Floki.attribute("data-value") == []

    for amount <- ["1,850", money(one_year["end_value"]), "5,000"] do
      refute Floki.raw_html(tile) =~ amount
    end

    assert text(slot(doc, "dashboard-wealth", "line")) ==
             percent(one_year["ttwror"]) <> " TTWROR · 1Y"
  end
end
