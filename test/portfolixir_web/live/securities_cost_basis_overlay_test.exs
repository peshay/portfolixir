defmodule PortfolixirWeb.SecuritiesCostBasisOverlayTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, buy!: 3, create_security!: 1, put_quote!: 3, sell!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits

  @plot_top 16.0
  @plot_bottom 332.0

  defp book_split!(security, date, numerator, denominator) do
    {:ok, _} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: date,
        ratio_numerator: numerator,
        ratio_denominator: denominator
      })
  end

  defp cost_basis_ys(view) do
    html =
      view
      |> element("button[phx-click='toggle_detail_cost_basis']")
      |> render_click()

    assert [_, points] = Regex.run(~r/class="chart-cost-basis"[^>]*points="([^"]*)"/s, html),
           "cost-basis overlay polyline not rendered"

    points
    |> String.split(" ", trim: true)
    |> Enum.map(fn pair ->
      [_x, y] = String.split(pair, ",")
      String.to_float(y)
    end)
  end

  # User story (E17 closing-act review, finding 1b):
  # As a local portfolio maintainer inspecting the cost-basis overlay after
  # a split,
  # I want pre-split cost points transformed to the same display basis as
  # the price series,
  # so that a pre-split average of 100 with a later 10:1 split renders as 10
  # on the ~9-11 adjusted price scale instead of shooting off the chart.
  #
  # Acceptance criteria:
  # - Every overlay point of a constant display-basis cost of 10 renders at
  #   one and the same y coordinate.
  # - All overlay points lie inside the plot area (a raw 100 against the
  #   adjusted scale would land far outside).
  test "cost-basis overlay renders pre-split points in display basis", %{conn: conn} do
    world = base_world(name: "CB World", cash_name: "CB Cash", depot_name: "CB Depot")
    security = create_security!(name: "CB Co", ticker: "CBB", asset_class: "equity")
    today = Date.utc_today()

    put_quote!(security, Date.add(today, -45), "110")
    put_quote!(security, Date.add(today, -5), "9")
    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))
    book_split!(security, Date.add(today, -10), 10, 1)

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=chart")

    ys = cost_basis_ys(view)
    assert length(ys) >= 2

    [reference | rest] = ys

    for y <- ys do
      assert y >= @plot_top - 1.0 and y <= @plot_bottom + 1.0,
             "cost point rendered outside the plot at y=#{y} (raw-basis point on adjusted scale)"
    end

    for y <- rest do
      assert abs(y - reference) < 0.5,
             "cost overlay is not flat: y=#{y} vs #{reference} — pre-split point not rebased"
    end
  end

  # User story (E17 closing-act review, finding 1a):
  # As a maintainer whose split fanned out to several portfolios,
  # I want the overlay to apply the ratio once per security-level EVENT, not
  # once per fan-out row,
  # so that a 10:1 split held in two portfolios leaves the post-split
  # average at 10, not 1.
  #
  # Acceptance criteria:
  # - With two portfolios holding, the overlay stays one flat display-basis
  #   line (double application would drop the post-split points tenfold).
  test "cost-basis overlay applies a fanned-out split once per event", %{conn: conn} do
    world_a = base_world(name: "DA World", cash_name: "DA Cash", depot_name: "DA Depot")
    world_b = base_world(name: "DB World", cash_name: "DB Cash", depot_name: "DB Depot")
    security = create_security!(name: "DD Co", ticker: "DDD", asset_class: "equity")
    today = Date.utc_today()

    put_quote!(security, Date.add(today, -45), "110")
    put_quote!(security, Date.add(today, -5), "9")
    buy!(world_a, security, quantity: "10", price: "100", date: Date.add(today, -40))
    buy!(world_b, security, quantity: "10", price: "100", date: Date.add(today, -40))
    book_split!(security, Date.add(today, -10), 10, 1)

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=chart")

    ys = cost_basis_ys(view)
    assert length(ys) >= 3

    [reference | rest] = ys

    for y <- ys do
      assert y >= @plot_top - 1.0 and y <= @plot_bottom + 1.0,
             "cost point rendered outside the plot at y=#{y}"
    end

    for y <- rest do
      assert abs(y - reference) < 0.5,
             "cost overlay is not flat: y=#{y} vs #{reference} — split applied per fan-out row"
    end
  end

  # The last `x,y` pair of the polyline whose class is `class`.
  defp last_point(html, class) do
    assert [_, points] = Regex.run(~r/class="#{class}"[^>]*points="([^"]*)"/s, html),
           "#{class} polyline not rendered"

    points |> String.split(" ", trim: true) |> List.last()
  end

  defp chart_with_cost_line(conn, security) do
    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=chart")

    view
    |> element("button[phx-click='toggle_detail_cost_basis']")
    |> render_click()
  end

  # The Avg cost cell of each row of the security page's Holdings tab, as
  # the Decimal it prints.
  defp holdings_tab_avg_costs(conn, security) do
    {:ok, _view, html} = live(conn, "/securities/#{security.id}?tab=holdings")

    html
    |> Floki.parse_document!()
    |> Floki.find("#detail-tab-panel-holdings tbody tr:not(.bucket-override-row)")
    |> Enum.map(fn row ->
      [_depot, _quantity, avg_cost | _rest] =
        row |> Floki.find("td") |> Enum.map(&Floki.text/1)

      [figure | _currency] = String.split(avg_cost, ~r/\s+/, trim: true)
      figure |> String.replace(",", "") |> Decimal.new()
    end)
  end

  defp api_avg_costs(conn, portfolio, security) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get("/api/v1/portfolios/#{portfolio.id}/holdings?security_id=#{security.id}")
    |> json_response(200)
    |> Map.fetch!("data")
    |> Enum.map(&(&1 |> Map.fetch!("avg_cost") |> Decimal.new() |> Decimal.round(2)))
  end

  # User story (S35 F1, #1515, R-009):
  # As the operator reading a security's chart with "Cost basis" switched
  # on,
  # I want the line to end at the average cost the Holdings tab of the same
  # page prints,
  # so that the chart and the table answer the same question with the same
  # figure, whichever way the shares came in and wherever they are held.
  #
  # Acceptance criteria:
  # - A priced inbound delivery moves the line as it moves the Holdings
  #   tab's average cost: buy 10 at 100, deliver 10 in at 50, the line ends
  #   at 75.00, the Holdings tab's and the API's figure.
  # - A security held in two depots: the line is the average of what is
  #   held. Depot A buys 10 at 100, depot B 10 at 70, depot A sells its 10:
  #   the line ends at 70.00, the only row left, not at a pooled 85.
  # - "To the cent": the last quote closes at exactly that figure, and the
  #   line's last point is drawn at the quote line's last point (the chart's
  #   coordinates carry two decimals, about a fifth of a cent here).
  test "the cost-basis line ends at the Holdings tab's average cost after a priced delivery",
       %{conn: conn} do
    world = base_world(name: "F1 World", cash_name: "F1 Cash", depot_name: "F1 Depot")
    security = create_security!(name: "F1 Delivery Co", ticker: "FDC", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))

    {:ok, _delivery} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: security.id,
        type: "inbound_delivery",
        date: Date.add(today, -30),
        quantity: "10",
        price: "50",
        currency_code: "EUR"
      })

    put_quote!(security, Date.add(today, -45), "110")
    put_quote!(security, Date.add(today, -5), "75")

    assert holdings_tab_avg_costs(conn, security) == [Decimal.new("75.00")]
    assert api_avg_costs(conn, world.portfolio, security) == [Decimal.new("75.00")]

    html = chart_with_cost_line(conn, security)
    assert last_point(html, "chart-cost-basis") == last_point(html, "quote-line")
  end

  test "the cost-basis line ends at the Holdings tab's average cost of a security in two depots",
       %{conn: conn} do
    world = base_world(name: "F1 Two", cash_name: "F1 Two Cash", depot_name: "F1 Depot A")
    depot_b = add_depot(world.portfolio, cash_name: "F1 Cash B", depot_name: "F1 Depot B")
    world_b = %{world | cash: depot_b.cash, depot: depot_b.depot}
    security = create_security!(name: "F1 Two Depots Co", ticker: "FTD", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))
    buy!(world_b, security, quantity: "10", price: "70", date: Date.add(today, -35))
    sell!(world, security, quantity: "10", price: "90", date: Date.add(today, -20))

    put_quote!(security, Date.add(today, -45), "110")
    put_quote!(security, Date.add(today, -5), "70")

    assert holdings_tab_avg_costs(conn, security) == [Decimal.new("70.00")]
    assert api_avg_costs(conn, world.portfolio, security) == [Decimal.new("70.00")]

    html = chart_with_cost_line(conn, security)
    assert last_point(html, "chart-cost-basis") == last_point(html, "quote-line")
  end

  # Acceptance criteria (S35 F1): a position sold out has no average cost,
  # so the line stops on the day it closed and starts again at the next
  # buy, where the old fold drew one line through the gap.
  test "the cost-basis line stops while nothing is held", %{conn: conn} do
    world = base_world(name: "F1 Gap", cash_name: "F1 Gap Cash", depot_name: "F1 Gap Depot")
    security = create_security!(name: "F1 Gap Co", ticker: "FGC", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))
    sell!(world, security, quantity: "10", price: "90", date: Date.add(today, -30))
    buy!(world, security, quantity: "10", price: "70", date: Date.add(today, -20))

    put_quote!(security, Date.add(today, -45), "110")
    put_quote!(security, Date.add(today, -5), "70")

    html = chart_with_cost_line(conn, security)

    assert [first, second] =
             Regex.scan(~r/class="chart-cost-basis"[^>]*points="([^"]*)"/s, html,
               capture: :all_but_first
             )
             |> Enum.map(fn [points] -> String.split(points, " ", trim: true) end)

    [_buy_x, buy_y] = first |> List.first() |> String.split(",")
    [_sale_x, sale_y] = first |> List.last() |> String.split(",")
    assert length(first) == 2 and buy_y == sale_y
    assert List.last(second) == last_point(html, "quote-line")
  end

  # User story (S35 closing act, the UAT persona's findings 1 and 2, on
  # F1's surface):
  # As the operator reading the cost-basis line of a security whose average
  # cost lies below every quote of the range,
  # I want the line inside the chart, and drawn as steps,
  # so that I can see where it ends and read the cost that held between two
  # bookings, which a slope between booking days misstates.
  #
  # Acceptance criteria:
  # - Buy 10 at 40 with quotes from 60 to 70: every point of the line lies
  #   inside the plot area (the axis reaches down to the cost line).
  # - Buy 10 at 100, deliver 10 in at 50 thirty days later: the line holds
  #   100 up to the delivery's day and drops there to 75 — a vertical step
  #   at the delivery's x, not a slope from the buy's day.
  test "the cost-basis line stays inside the chart when the cost lies below every quote",
       %{conn: conn} do
    world = base_world(name: "F1 Low", cash_name: "F1 Low Cash", depot_name: "F1 Low Depot")
    security = create_security!(name: "F1 Low Co", ticker: "FLC", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "40", date: Date.add(today, -40))
    put_quote!(security, Date.add(today, -45), "60")
    put_quote!(security, Date.add(today, -20), "65")
    put_quote!(security, Date.add(today, -5), "70")

    html = chart_with_cost_line(conn, security)
    assert [line] = polyline_points(html, "chart-cost-basis")

    for point <- line do
      y = point |> y_of() |> String.to_float()
      assert y >= @plot_top and y <= @plot_bottom, "#{point} lies outside the plot area"
    end
  end

  test "the cost-basis line steps on the day the average cost changes", %{conn: conn} do
    world = base_world(name: "F1 Step", cash_name: "F1 Step Cash", depot_name: "F1 Step Depot")
    security = create_security!(name: "F1 Step Co", ticker: "FSP", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))

    {:ok, _delivery} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: security.id,
        type: "inbound_delivery",
        date: Date.add(today, -10),
        quantity: "10",
        price: "50",
        currency_code: "EUR"
      })

    put_quote!(security, Date.add(today, -45), "110")
    put_quote!(security, Date.add(today, -40), "100")
    put_quote!(security, Date.add(today, -10), "90")
    put_quote!(security, Date.add(today, -5), "75")

    html = chart_with_cost_line(conn, security)
    [[_first, at_buy, at_delivery, last_quote]] = polyline_points(html, "quote-line")

    assert [[buy_point, step_top, step_foot, end_point]] =
             polyline_points(html, "chart-cost-basis")

    assert buy_point == at_buy
    assert step_top == "#{x_of(at_delivery)},#{y_of(at_buy)}"
    assert x_of(step_foot) == x_of(at_delivery)
    assert end_point == last_quote
    assert y_of(step_foot) == y_of(last_quote)
  end

  defp polyline_points(html, class) do
    Regex.scan(~r/class="#{class}"[^>]*points="([^"]*)"/s, html, capture: :all_but_first)
    |> Enum.map(fn [points] -> String.split(points, " ", trim: true) end)
  end

  defp x_of(point), do: point |> String.split(",") |> List.first()
  defp y_of(point), do: point |> String.split(",") |> List.last()

  # User story (S35 closing act, on F1's surface):
  # As the operator reading the chart of a security I bought long ago, on
  # the default 1Y range, with "Cost basis" switched on,
  # I want the line drawn across the whole visible range at the average
  # cost in effect on each day,
  # so that the legend's "Cost basis" names a line I can see, and not one
  # whose only point inside the range draws nothing.
  #
  # Acceptance criteria:
  # - Bought 10 at 65 five hundred days ago, nothing booked since, quotes
  #   inside the year at 60, 65 and 70: the line has at least two points,
  #   starts at the range's first quote and ends at its last, every point
  #   at the height of the quote that closed at 65.
  # - Bought then, sold out a hundred days ago (inside the range): the line
  #   runs from the range's first quote to the day of the sale, at 65.
  test "the cost-basis line spans the 1Y range when the buy lies before it", %{conn: conn} do
    world = base_world(name: "F1 Old", cash_name: "F1 Old Cash", depot_name: "F1 Old Depot")
    security = create_security!(name: "F1 Old Co", ticker: "FOC", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "65", date: Date.add(today, -500))
    put_quote!(security, Date.add(today, -500), "50")
    put_quote!(security, Date.add(today, -200), "60")
    put_quote!(security, Date.add(today, -100), "65")
    put_quote!(security, Date.add(today, -5), "70")

    html = chart_with_cost_line(conn, security)

    [[first_quote, at_65, last_quote]] = polyline_points(html, "quote-line")
    assert [line] = polyline_points(html, "chart-cost-basis")
    assert length(line) >= 2
    assert x_of(List.first(line)) == x_of(first_quote)
    assert x_of(List.last(line)) == x_of(last_quote)
    assert Enum.all?(line, &(y_of(&1) == y_of(at_65)))
  end

  test "the cost-basis line keeps the in-range part of a stretch that closed inside the range",
       %{conn: conn} do
    world = base_world(name: "F1 Shut", cash_name: "F1 Shut Cash", depot_name: "F1 Shut Depot")
    security = create_security!(name: "F1 Shut Co", ticker: "FSC", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "65", date: Date.add(today, -500))
    sell!(world, security, quantity: "10", price: "65", date: Date.add(today, -100))
    put_quote!(security, Date.add(today, -500), "50")
    put_quote!(security, Date.add(today, -200), "60")
    put_quote!(security, Date.add(today, -100), "65")
    put_quote!(security, Date.add(today, -5), "70")

    html = chart_with_cost_line(conn, security)

    [[first_quote, sale_day, _last_quote]] = polyline_points(html, "quote-line")
    assert [line] = polyline_points(html, "chart-cost-basis")
    assert line == ["#{x_of(first_quote)},#{y_of(sale_day)}", sale_day]
  end

  # User story (S35 closing act, on F1's surface):
  # As the operator reading the 1Y chart of a security I held once long
  # ago, sold out before the range, and bought again inside it,
  # I want only the stretch held inside the range drawn,
  # so that a line from a closed position never reaches into a range in
  # which it was not held.
  #
  # Acceptance criteria:
  # - Bought at 65 five hundred days ago, sold four hundred days ago,
  #   bought again at 70 a hundred days ago; quotes inside the year at 60,
  #   65 and 70: one line, from the day of the second buy to the last quote,
  #   at the height of the quote that closed at 70.
  test "the cost-basis line leaves out a stretch that closed before the range",
       %{conn: conn} do
    world = base_world(name: "F1 Gone", cash_name: "F1 Gone Cash", depot_name: "F1 Gone Depot")
    security = create_security!(name: "F1 Gone Co", ticker: "FGO", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "65", date: Date.add(today, -500))
    sell!(world, security, quantity: "10", price: "65", date: Date.add(today, -400))
    buy!(world, security, quantity: "10", price: "70", date: Date.add(today, -100))
    put_quote!(security, Date.add(today, -500), "50")
    put_quote!(security, Date.add(today, -200), "60")
    put_quote!(security, Date.add(today, -100), "65")
    put_quote!(security, Date.add(today, -5), "70")

    html = chart_with_cost_line(conn, security)

    [[_first_quote, rebuy_day, last_quote]] = polyline_points(html, "quote-line")

    assert polyline_points(html, "chart-cost-basis") == [
             ["#{x_of(rebuy_day)},#{y_of(last_quote)}", last_quote]
           ]
  end

  # User story (S35 closing act, on F1's surface):
  # As the operator who bought again on the day the 1Y range's first quote
  # closed, having held the security since before the range,
  # I want the line to start at that day's average cost, not at the one
  # in effect before it,
  # so that the line's first point is the cost of what was held that day.
  #
  # Acceptance criteria:
  # - Bought 10 at 65 five hundred days ago and 10 more at 85 on the day of
  #   the range's first quote (60): the line starts at that quote's day at
  #   75.00, the average after the second buy, and ends at the last quote
  #   (75) at the same height.
  test "the cost-basis line starts at a booking on the range's first quote day",
       %{conn: conn} do
    world = base_world(name: "F1 Edge", cash_name: "F1 Edge Cash", depot_name: "F1 Edge Depot")
    security = create_security!(name: "F1 Edge Co", ticker: "FEG", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "65", date: Date.add(today, -500))
    buy!(world, security, quantity: "10", price: "85", date: Date.add(today, -200))
    put_quote!(security, Date.add(today, -500), "50")
    put_quote!(security, Date.add(today, -200), "60")
    put_quote!(security, Date.add(today, -100), "65")
    put_quote!(security, Date.add(today, -5), "75")

    html = chart_with_cost_line(conn, security)

    [[first_quote, _at_65, last_quote]] = polyline_points(html, "quote-line")

    assert polyline_points(html, "chart-cost-basis") == [
             ["#{x_of(first_quote)},#{y_of(last_quote)}", last_quote]
           ]
  end

  # User story (S35 F1):
  # As the operator who sold a position out and was then paid a dividend on
  # it, before buying again,
  # I want the line to stay apart from the sale to the next buy, the
  # dividend day included,
  # so that a day on which nothing was held draws no average cost.
  #
  # Acceptance criteria:
  # - Buy 10 at 100, sell them, a dividend of 5.00, buy 10 at 70: two
  #   lines, the first from the buy to the sale at one height, the second
  #   from the second buy to the last quote (70).
  test "the cost-basis line stays apart over a dividend paid while nothing is held",
       %{conn: conn} do
    world = base_world(name: "F1 Div", cash_name: "F1 Div Cash", depot_name: "F1 Div Depot")
    security = create_security!(name: "F1 Div Co", ticker: "FDV", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))
    sell!(world, security, quantity: "10", price: "90", date: Date.add(today, -30))

    {:ok, _dividend} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: "dividend",
        date: Date.add(today, -25),
        gross_amount: "5.00",
        currency_code: "EUR"
      })

    buy!(world, security, quantity: "10", price: "70", date: Date.add(today, -20))
    put_quote!(security, Date.add(today, -45), "110")
    put_quote!(security, Date.add(today, -5), "70")

    html = chart_with_cost_line(conn, security)

    assert [[buy, sale], [rebuy, last]] = polyline_points(html, "chart-cost-basis")
    assert y_of(buy) == y_of(sale)
    assert y_of(rebuy) == y_of(last)
    assert last == last_point(html, "quote-line")
  end

  # User story (S35 F1):
  # As the operator opening the chart of a security I hold but for which no
  # price has been recorded yet,
  # I want the chart to say there is no price history and draw no cost
  # line, with "Cost basis" switched on,
  # so that the page opens rather than failing on a line it has no prices
  # to place against.
  #
  # Acceptance criteria:
  # - Bought 10 at 100, no quote: the chart reads "No price history yet."
  #   and no cost-basis line is drawn.
  test "the cost-basis line is not drawn without a quote", %{conn: conn} do
    world = base_world(name: "F1 Bare", cash_name: "F1 Bare Cash", depot_name: "F1 Bare Depot")
    security = create_security!(name: "F1 Bare Co", ticker: "FBR", asset_class: "equity")

    buy!(world, security, quantity: "10", price: "100", date: Date.add(Date.utc_today(), -40))

    html = chart_with_cost_line(conn, security)

    assert html =~ "No price history yet."
    assert polyline_points(html, "chart-cost-basis") == []
  end

  # User story (E17 closing-act review, finding 7):
  # As a maintainer reading a security's transaction list,
  # I want a split row to show its ratio instead of dashes with a stray
  # currency code and zero fees/taxes,
  # so that the corporate action is recognisable at a glance.
  #
  # Acceptance criteria:
  # - The split row renders the ratio as "10:1".
  # - The split row shows no currency code and no 0.00 fee/tax clutter.
  test "the transactions tab renders a split row with its ratio, without money clutter", %{
    conn: conn
  } do
    world = base_world(name: "TxTab World", cash_name: "TT Cash", depot_name: "TT Depot")
    security = create_security!(name: "TxTab Co", ticker: "TTB", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))
    book_split!(security, Date.add(today, -10), 10, 1)

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=transactions")

    row = view |> element("tr.tx-row--split") |> render()
    assert row =~ "10:1"
    refute row =~ "EUR"
    refute row =~ "0.00"

    # The trade rows keep their money columns untouched.
    buy_row = view |> element("tr.tx-row--buy") |> render()
    assert buy_row =~ "EUR"
    assert buy_row =~ "100.00"
  end

  # User story (E17 closing-act review, finding 11):
  # As a maintainer of a security without any booked split,
  # I want the chart/quotes basis hint to say the prices are shown as
  # recorded,
  # so that the UI never claims a split adjustment that cannot have
  # happened.
  #
  # Acceptance criteria:
  # - With zero split events the chart and quotes hints do not contain
  #   "split-adjusted" and use the as-recorded wording instead.
  test "the basis hint does not claim split-adjusted without split events", %{conn: conn} do
    world = base_world(name: "NoSplit World", cash_name: "NS Cash", depot_name: "NS Depot")
    security = create_security!(name: "NoSplit Co", ticker: "NSP", asset_class: "equity")
    today = Date.utc_today()

    put_quote!(security, Date.add(today, -10), "100")
    buy!(world, security, quantity: "1", price: "100", date: Date.add(today, -20))

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=chart")
    chart_hint = view |> element("[data-role='chart-basis']") |> render()
    refute chart_hint =~ "split-adjusted"
    assert chart_hint =~ "as recorded"

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=quotes")
    quotes_hint = view |> element("[data-role='quotes-basis']") |> render()
    refute quotes_hint =~ "split-adjusted"
    assert quotes_hint =~ "as recorded"
  end
end
