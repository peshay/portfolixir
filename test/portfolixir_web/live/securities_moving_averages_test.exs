defmodule PortfolixirWeb.SecuritiesMovingAveragesTest do
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quotes!: 2]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, open: 2, text: 2]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  # A close that moves every day, so an average is not the price itself.
  defp close_of(index), do: 100 + rem(index * 37, 53)

  defp quoted_security!(name, count) do
    first = Date.add(Clock.today(), -(count - 1))
    security = create_security!(name: name)

    put_quotes!(
      security,
      for(index <- 0..(count - 1), do: {Date.add(first, index), "#{close_of(index)}"})
    )

    security
  end

  defp open_chart(conn, security), do: open(conn, "/securities/#{security.id}?tab=chart")

  defp pick(view, range),
    do: view |> element("button.range-button[phx-value-range='#{range}']") |> render_click()

  # The points of each line of `class` the chart draws, as {x, y}.
  defp lines(view, class) do
    for points <- view |> document() |> Floki.attribute("polyline.#{class}", "points") do
      for point <- String.split(points) do
        [x, y] = String.split(point, ",")
        {String.to_float(x), String.to_float(y)}
      end
    end
  end

  # The price a height stands for, read back through the price line's own
  # scale: its lowest and its highest drawn close fix it.
  defp price_at(y, drawn) do
    {{_, low_y}, low} = Enum.min_by(drawn, &elem(&1, 1))
    {{_, high_y}, high} = Enum.max_by(drawn, &elem(&1, 1))
    low + (y - low_y) * (high - low) / (high_y - low_y)
  end

  # User story (S40 S2, #1529, R-025; ADR-0047, amendment of 2026-12-12,
  # point 2):
  # As the operator reading a security's chart on a short range,
  # I want its 50- and 200-day averages drawn over the stored history,
  # so that a 6M chart shows the 200-day line the grid under it states,
  # and the line ends at that figure.
  #
  # Acceptance criteria:
  # - On 400 daily closes, 6M, which starts past the 200th, draws one point
  #   of MA50 and of MA200 per drawn close; on MAX each average starts on
  #   its n-th close.
  # - The price line draws only the range's closes: the lookback the
  #   averages read never enters it.
  # - The last drawn point of MA200 is the grid's SMA 200 and the API's.
  test "an average is drawn over the stored history and ends at the stated figure",
       %{conn: conn} do
    security = quoted_security!("Average Co", 400)

    %{"metrics" => %{"sma_200" => %{"value" => stated}}} =
      api_data("/api/v1/securities/#{security.id}/metrics")

    view = open_chart(conn, security)

    for {range, closes, averages} <- [
          {"6M", 181, [{50, 181}, {200, 181}]},
          {"MAX", 400, [{50, 351}, {200, 201}]}
        ] do
      pick(view, range)
      [price] = lines(view, "quote-line")
      assert length(price) == closes, "#{range}: the price line"

      for {window, points} <- averages do
        [average] = lines(view, "chart-ma-#{window}")
        assert length(average) == points, "#{range}: MA#{window}"

        # It starts at the x of the close that fills its window.
        {start, _} = hd(average)
        assert {^start, _} = Enum.at(price, closes - points)
      end

      drawn =
        price |> Enum.with_index(400 - closes) |> Enum.map(fn {p, i} -> {p, close_of(i)} end)

      [average] = lines(view, "chart-ma-200")
      {_, last_y} = List.last(average)
      assert_in_delta price_at(last_y, drawn), String.to_float(stated), 0.01, range
    end

    assert text(view, "#detail-metrics") =~ "SMA 200 #{Format.decimal(Decimal.new(stated), 2)}"
  end

  # User story (#1529, and the S40 closing act's edge-case lens):
  # As the operator reading a young security, or a range in its early days,
  # I want the pill of an average that is not drawn to say why,
  # so that a missing line does not read as a fault.
  #
  # Acceptance criteria:
  # - Of 120 closes MA50 is drawn and MA200 is not; the MA200 pill is not
  #   pressed, cannot be pressed, and names the closes it needs and the
  #   closes stored.
  # - A range that ends before the 50th close draws no MA50, and its pill
  #   names that close's day; back on MAX it is drawn and pressed again.
  test "an average that cannot be drawn says why on its pill", %{conn: conn} do
    view = open_chart(conn, quoted_security!("Young Average Co", 120))
    first = Date.add(Clock.today(), -119)

    assert [_line] = lines(view, "chart-ma-50")
    assert lines(view, "chart-ma-200") == []
    assert pill(view, 50) == {"true", nil}
    assert pill(view, 200) == {"false", "Not drawn: 200 closes needed, 120 closes stored."}
    assert text(view, "[data-role='detail-chart-legend']") == "MA50"

    view
    |> form("#detail-custom-range", %{"from" => first, "to" => Date.add(first, 30)})
    |> render_submit()

    assert lines(view, "chart-ma-50") == []

    assert pill(view, 50) ==
             {"false",
              "Not drawn on this range: the 50th close is #{Format.date(Date.add(first, 49))}."}

    pick(view, "MAX")
    assert [_line] = lines(view, "chart-ma-50")
    assert pill(view, 50) == {"true", nil}
    assert {"false", _why} = pill(view, 200)
  end

  # Whether the pill is pressed, and why it is disabled.
  defp pill(view, window) do
    selector = "#toggle-ma-#{window}"
    why = attribute(view, selector, "title")
    assert has_element?(view, "#{selector}[disabled]") == (why != nil)
    {attribute(view, selector, "aria-pressed"), why}
  end
end
