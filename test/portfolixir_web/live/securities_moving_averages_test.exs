defmodule PortfolixirWeb.SecuritiesMovingAveragesTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  @closes 600
  @ranges ~w(1M 3M 6M YTD 1Y 3Y 5Y MAX)

  # A close that moves every day, so an average is not the price itself.
  defp close_of(index), do: 100 + rem(index * 37, 53)

  defp seed_series!(security_id, count) do
    first = Date.add(Clock.today(), -(count - 1))

    rows =
      for index <- 0..(count - 1) do
        %{
          date: Date.add(first, index),
          close: Decimal.new(close_of(index)),
          source: "manual"
        }
      end

    {:ok, _} = Quotes.upsert_many(security_id, rows)
    :ok
  end

  defp chart_on(view, range) do
    view
    |> element("button[phx-click='set_detail_range'][phx-value-range='#{range}']")
    |> render_click()
  end

  defp polyline_points(html, class) do
    Regex.scan(~r/class="#{class}"[^>]*points="([^"]*)"/s, html, capture: :all_but_first)
    |> Enum.map(fn [points] -> String.split(points, " ", trim: true) end)
  end

  defp coords(point) do
    [x, y] = String.split(point, ",")
    {String.to_float(x), String.to_float(y)}
  end

  # The price the line's last point stands for, read back through the
  # price line's own scale: two drawn closes of different heights fix it.
  defp value_at(point, quote_points, count) do
    first_index = count - length(quote_points)

    {{_xa, ya}, va} =
      quote_points
      |> Enum.with_index()
      |> Enum.min_by(fn {_, k} -> close_of(first_index + k) end)
      |> then(fn {p, k} -> {coords(p), close_of(first_index + k)} end)

    {{_xb, yb}, vb} =
      quote_points
      |> Enum.with_index()
      |> Enum.max_by(fn {_, k} -> close_of(first_index + k) end)
      |> then(fn {p, k} -> {coords(p), close_of(first_index + k)} end)

    {_x, y} = coords(point)
    va + (y - ya) * (vb - va) / (yb - ya)
  end

  defp api_sma_200(security) do
    %{"data" => %{"metrics" => %{"sma_200" => %{"value" => value}}}} =
      build_conn()
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")
      |> get("/api/v1/securities/#{security.id}/metrics")
      |> json_response(200)

    Decimal.new(value)
  end

  # User story (S40 S2, #1529, R-025; ADR-0047, amendment of 2026-12-12,
  # point 2):
  # As the operator reading a security's chart on a short range,
  # I want its 50- and 200-day averages drawn over the stored history,
  # so that a 6M chart shows the 200-day line the grid under it states,
  # and the line ends at that figure.
  #
  # Acceptance criteria:
  # - On 600 daily closes, every range from 1M to 1Y draws one point of
  #   MA50 and of MA200 per drawn close.
  # - A history that starts inside the range (3Y, 5Y, MAX) starts its
  #   average on its n-th close, as before.
  # - The price line draws only the range's closes: the lookback the
  #   averages read never enters it.
  # - The last drawn point of MA200 is the grid's SMA 200 and the API's.
  test "the averages are drawn on every range, over the stored history", %{conn: conn} do
    security = create_security!(name: "Average Co", ticker: "AVG")
    seed_series!(security.id, @closes)
    sma_200 = api_sma_200(security)

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=chart")

    for range <- @ranges do
      html = chart_on(view, range)
      [quote_points] = polyline_points(html, "quote-line")
      drawn = length(quote_points)
      {from, _to} = range_dates(range)
      assert drawn == min(@closes, Date.diff(Clock.today(), from) + 1), "#{range}: price line"

      for n <- [50, 200] do
        expected = min(drawn, @closes - n + 1)
        if range in ~w(1M 3M 6M YTD 1Y), do: assert(expected == drawn)

        ma_points = html |> polyline_points("chart-ma-#{n}") |> List.flatten()

        assert length(ma_points) == expected,
               "#{range}: MA#{n} draws #{length(ma_points)} points for #{drawn} closes"

        # The average starts n closes into the history, at that close's x.
        {first_x, _} = coords(hd(ma_points))
        {quote_x, _} = coords(Enum.at(quote_points, drawn - expected))
        assert first_x == quote_x
      end

      [ma_points] = polyline_points(html, "chart-ma-200")
      last = value_at(List.last(ma_points), quote_points, @closes)

      assert abs(last - Decimal.to_float(sma_200)) < 0.01,
             "#{range}: the line ends at #{last}, the API states #{sma_200}"

      grid = view |> element("#detail-metrics") |> render()
      assert grid =~ Format.decimal(sma_200, 2)
    end
  end

  # Acceptance criteria:
  # - A security with 120 closes draws MA50 and no MA200 on any range.
  # - The MA200 pill is not pressed, cannot be pressed, and says why: the
  #   closes it needs and the closes stored.
  test "a security too young for the 200-day average says so on its pill", %{conn: conn} do
    security = create_security!(name: "Young Average Co", ticker: "YAV")
    seed_series!(security.id, 120)

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=chart")

    for range <- ~w(6M 1Y MAX) do
      html = chart_on(view, range)
      assert polyline_points(html, "chart-ma-200") == [], "#{range}: MA200 drawn"
      assert [_line] = polyline_points(html, "chart-ma-50"), "#{range}: MA50 missing"
    end

    pill = view |> element("#toggle-ma-200") |> render()
    assert pill =~ ~s(aria-pressed="false")
    assert pill =~ "disabled"
    assert pill =~ "Not drawn: 200 closes needed, 120 closes stored."

    refute view |> element("[data-role='detail-chart-legend']") |> render() =~ "MA200"

    fifty = view |> element("#toggle-ma-50") |> render()
    assert fifty =~ ~s(aria-pressed="true")
    refute fifty =~ "disabled"
  end

  # S40 closing act (edge-case lens): a range that ends before an
  # average's n-th close draws none of it, though the history is long
  # enough; the pill says so as the young security's does.
  #
  # Acceptance criteria:
  # - On 120 daily closes, a custom range from the first close to 30 days
  #   later draws no MA50, and the MA50 pill is not pressed, is disabled
  #   and names the day of the 50th close.
  # - Back on MAX, the MA50 pill is pressed again and draws its line.
  test "a range that ends before the 50th close says so on the pill", %{conn: conn} do
    security = create_security!(name: "Short Range Co", ticker: "SRC")
    seed_series!(security.id, 120)
    first = Date.add(Clock.today(), -119)
    fiftieth = Date.add(first, 49)

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=chart")

    html =
      view
      |> form("#detail-custom-range", %{
        "from" => Date.to_iso8601(first),
        "to" => Date.to_iso8601(Date.add(first, 30))
      })
      |> render_submit()

    assert polyline_points(html, "chart-ma-50") == []

    pill = view |> element("#toggle-ma-50") |> render()
    assert pill =~ ~s(aria-pressed="false")
    assert pill =~ "disabled"
    assert pill =~ "Not drawn on this range: the 50th close is #{Format.date(fiftieth)}."

    html = chart_on(view, "MAX")
    assert [_line] = polyline_points(html, "chart-ma-50")
    assert view |> element("#toggle-ma-50") |> render() =~ ~s(aria-pressed="true")
  end

  defp range_dates(range) do
    today = Clock.today()

    case range do
      "1M" -> {Date.add(today, -30), today}
      "3M" -> {Date.add(today, -90), today}
      "6M" -> {Date.add(today, -180), today}
      "YTD" -> {Date.new!(today.year, 1, 1), today}
      "1Y" -> {Date.add(today, -365), today}
      "3Y" -> {Date.add(today, -3 * 365), today}
      "5Y" -> {Date.add(today, -5 * 365), today}
      "MAX" -> {Date.add(today, -(@closes - 1)), today}
    end
  end
end
