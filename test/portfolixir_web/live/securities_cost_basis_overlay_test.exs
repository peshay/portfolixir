defmodule PortfolixirWeb.SecuritiesCostBasisOverlayTest do
  # The cost-basis line on a security's Chart tab: where it is drawn, and
  # that it ends at the average cost the other readers state. The averages
  # themselves are the Ledger's (average_cost_series_test.exs). Every name
  # and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      delivery!: 6,
      put_quote!: 3,
      put_quotes!: 2,
      split!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, squish: 1]

  alias PortfolixirWeb.SecuritiesLive

  # User story (S35 F1 and its closing act, #1515, R-009):
  # As the operator reading a security's chart with "Cost basis" switched on,
  # I want the line drawn on the days I held the security, level from one
  # booking to the next, across the whole range I look at,
  # so that it never shows a cost no day had, nor one for a day on which I
  # held nothing.
  #
  # Acceptance criteria (a row each): the quotes' days, the average cost the
  # Ledger states from a booking's day on, and the stretches drawn as
  # `{day, value}`.
  test "the line covers the days the security was held inside the chart's range" do
    apart = [[{5, 100.0}, {15, 100.0}], [{25, 70.0}, {40, 70.0}]]

    rows = [
      {"from the buy to the last quote", [1, 40], [{5, "100"}], [[{5, 100.0}, {40, 100.0}]]},
      {"level over a booking that leaves the average as it was", [1, 40],
       [{5, "100"}, {15, "100"}], [[{5, 100.0}, {15, 100.0}, {40, 100.0}]]},
      {"a step on the day a booking changes the average", [1, 40], [{5, "100"}, {30, "75"}],
       [[{5, 100.0}, {30, 100.0}, {30, 75.0}, {40, 75.0}]]},
      {"apart from the sale to the next buy", [1, 40], [{5, "100"}, {15, :nothing}, {25, "70"}],
       apart},
      {"apart over a dividend paid while nothing is held", [1, 40],
       [{5, "100"}, {15, :nothing}, {20, :nothing}, {25, "70"}], apart},
      {"to the last sale, each stretch in its turn", [1, 40],
       [{5, "100"}, {15, :nothing}, {25, "70"}, {35, :nothing}],
       [[{5, 100.0}, {15, 100.0}], [{25, 70.0}, {35, 70.0}]]},
      {"from the first quote when bought before it", [100, 200], [{5, "65"}],
       [[{100, 65.0}, {200, 65.0}]]},
      {"to the sale when bought before the first quote", [100, 200], [{5, "65"}, {150, :nothing}],
       [[{100, 65.0}, {150, 65.0}]]},
      {"without the stretch that closed before the first quote", [100, 200],
       [{5, "65"}, {50, :nothing}, {150, "70"}], [[{150, 70.0}, {200, 70.0}]]},
      {"from the new average when booked on the first quote's day", [100, 200],
       [{5, "65"}, {100, "75"}], [[{100, 75.0}, {200, 75.0}]]},
      {"nowhere when a held cost is unknown, also where it is known again", [1, 40],
       [{5, :unknown}, {15, :nothing}, {25, "70"}], []},
      {"a point for the chart to leave out when there is no quote", [], [{5, "100"}],
       [[{5, 100.0}]]},
      {"nowhere when never held", [1, 40], [], []}
    ]

    for {row, quotes, costs, stretches} <- rows do
      drawn =
        for points <- SecuritiesLive.cost_basis_stretches(quotes(quotes), costs(costs), []) do
          for %{date: date, value: value} <- points, do: {Date.diff(date, ~D[2026-01-01]), value}
        end

      assert drawn == stretches, "#{row}: #{inspect(drawn)}"
    end
  end

  defp day(number), do: Date.add(~D[2026-01-01], number)

  defp quotes(days), do: for(number <- days, do: %{date: day(number)})

  # The Ledger's points: 10 units held at an average, held at an unknown cost,
  # or nothing held.
  defp costs(points) do
    for {number, cost} <- points do
      case cost do
        :nothing -> point(number, "0", Decimal.new(0), nil)
        :unknown -> point(number, "10", nil, nil)
        average -> point(number, "10", Decimal.mult(10, average), Decimal.new(average))
      end
    end
  end

  defp point(number, quantity, cost_basis, avg_cost) do
    %{
      date: day(number),
      quantity: Decimal.new(quantity),
      cost_basis: cost_basis,
      avg_cost: avg_cost
    }
  end

  # The points of each polyline of `class`, as `{x, y}`.
  defp polylines(view, class) do
    for points <- view |> document() |> Floki.attribute("polyline.#{class}", "points") do
      for point <- String.split(points) do
        [x, y] = String.split(point, ",")
        {String.to_float(x), String.to_float(y)}
      end
    end
  end

  defp click(view, selector), do: view |> element(selector) |> render_click()

  # User story (E17 closing-act review, finding 1b; S35 closing act):
  # As the operator inspecting the cost basis after a split,
  # I want the cost from before it on the basis the prices are shown on, and
  # the chart's axis to reach it,
  # so that a cost of 100 before a 10:1 split is a line at 10 I can see, and
  # not one that shoots off the chart.
  #
  # Acceptance criteria:
  # - Bought at 100, split 10:1, the closes read 12 and 11: one level line,
  #   inside the plot although it lies below every close.
  # - No line stands before "Cost basis" is switched on.
  test "the cost from before a split is drawn on the closes' basis, inside the plot",
       %{conn: conn} do
    security = create_security!(name: "Split Co", ticker: "SPLC", asset_class: "equity")
    today = Date.utc_today()

    put_quotes!(security, [{Date.add(today, -45), "120"}, {Date.add(today, -5), "11"}])
    buy!(base_world(), security, quantity: "10", price: "100", date: Date.add(today, -40))
    split!(security, Date.add(today, -10), {10, 1})

    view = open(conn, "/securities/#{security.id}?tab=chart")
    assert polylines(view, "chart-cost-basis") == []

    click(view, "#toggle-cost-basis")

    assert [[{_x, level} | _] = line] = polylines(view, "chart-cost-basis")
    assert length(line) == 3
    assert Enum.all?(line, fn {_x, y} -> y == level end), "not level: #{inspect(line)}"

    [closes] = polylines(view, "quote-line")
    lowest_close = closes |> Enum.map(&elem(&1, 1)) |> Enum.max()
    assert level > lowest_close and level <= 332.0, "outside the plot: #{level}"
  end

  # User story (S35 F1, #1515, R-009):
  # As the operator reading a security's chart with "Cost basis" switched on,
  # I want the line to end at the average cost the Holdings tab of the same
  # page prints,
  # so that the chart and the table answer the same question with the same
  # figure, whichever way the shares came in.
  #
  # Acceptance criteria:
  # - Buy 10 at 100, deliver 10 in at 50: the Holdings tab and the API say
  #   75.00, and the line ends at the last close, which is exactly that.
  test "the line ends at the average cost the Holdings tab and the API state", %{conn: conn} do
    world = base_world()
    security = create_security!(name: "Delivery Co", ticker: "FDC", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))
    delivery!(world, "inbound_delivery", security, "10", Date.add(today, -30), price: "50")
    put_quotes!(security, [{Date.add(today, -45), "110"}, {Date.add(today, -5), "75"}])

    view = open(conn, "/securities/#{security.id}?tab=holdings")

    [row] =
      view
      |> document()
      |> Floki.find("#detail-tab-panel-holdings tbody tr:not(.bucket-override-row)")

    [_depot, _quantity, avg_cost | _rest] = Floki.find(row, "td")
    assert avg_cost |> Floki.text() |> squish() == "75.00 EUR"

    assert [%{"avg_cost" => stated}] =
             api_data(
               "/api/v1/portfolios/#{world.portfolio.id}/holdings?security_id=#{security.id}"
             )

    assert Decimal.equal?(stated, "75")

    click(view, "#detail-tab-chart")
    click(view, "#toggle-cost-basis")

    [closes] = polylines(view, "quote-line")
    assert [line] = polylines(view, "chart-cost-basis")
    assert List.last(line) == List.last(closes)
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
    split!(security, Date.add(today, -10), {10, 1})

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
  # I want the Quotes tab's basis hint to say the prices are shown as
  # recorded, as the Chart tab's does (securities_chart_tab_test.exs),
  # so that the UI never claims a split adjustment that cannot have
  # happened.
  test "the basis hint does not claim split-adjusted without split events", %{conn: conn} do
    world = base_world(name: "NoSplit World", cash_name: "NS Cash", depot_name: "NS Depot")
    security = create_security!(name: "NoSplit Co", ticker: "NSP", asset_class: "equity")
    today = Date.utc_today()

    put_quote!(security, Date.add(today, -10), "100")
    buy!(world, security, quantity: "1", price: "100", date: Date.add(today, -20))

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=quotes")
    quotes_hint = view |> element("[data-role='quotes-basis']") |> render()
    refute quotes_hint =~ "split-adjusted"
    assert quotes_hint =~ "as recorded"
  end
end
