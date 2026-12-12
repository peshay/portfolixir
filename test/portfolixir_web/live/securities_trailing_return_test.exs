defmodule PortfolixirWeb.SecuritiesTrailingReturnTest do
  # Sprint 40, S1 (#1525, R-021; ADR-0047, amendment of 2026-12-12, point 1):
  # one coverage rule for the trailing return.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.WorldFixtures

  defp day(offset), do: Date.add(Portfolixir.Clock.today(), offset)

  # Two securities with a close yesterday, whose figures stand, and two whose
  # newest close lies before a window's cutoff: 400 days old (no 1Y, no 1M)
  # and 40 days old (no 1M; with no close a year back it has no 1Y either).
  defp world do
    fresh_a = WorldFixtures.create_security!(name: "Fresh Alpha AG", ticker: "FRA")

    WorldFixtures.put_quotes!(fresh_a, [
      {day(-400), "30.00"},
      {day(-45), "90.00"},
      {day(-1), "100.00"}
    ])

    fresh_b = WorldFixtures.create_security!(name: "Fresh Beta AG", ticker: "FRB")

    WorldFixtures.put_quotes!(fresh_b, [
      {day(-400), "50.00"},
      {day(-45), "100.00"},
      {day(-1), "80.00"}
    ])

    stale_month = WorldFixtures.create_security!(name: "Stale Month AG", ticker: "STM")
    WorldFixtures.put_quotes!(stale_month, [{day(-60), "90.00"}, {day(-40), "100.00"}])

    stale_year = WorldFixtures.create_security!(name: "Stale Year AG", ticker: "STY")
    WorldFixtures.put_quotes!(stale_year, [{day(-500), "80.00"}, {day(-400), "100.00"}])

    %{fresh_a: fresh_a, fresh_b: fresh_b, stale_month: stale_month, stale_year: stale_year}
  end

  defp metrics(security) do
    [%{metrics: metrics}] = Quotes.attach_metrics([security])
    metrics
  end

  # The 1M and 1Y cells of a table row, as their text, in that order.
  defp list_cells(html, security) do
    html
    |> Floki.parse_document!()
    |> Floki.find("#security-row-#{security.id} > td")
    |> Enum.drop(2)
    |> Enum.map(&(&1 |> Floki.text() |> String.trim()))
  end

  defp api_names(query) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get("/api/v1/securities?" <> query)
    |> json_response(200)
    |> Map.fetch!("data")
    |> Enum.map(& &1["name"])
  end

  # User story (#1525, R-021):
  # As the operator, and as the operator's agent, reading a security's
  # trailing return,
  # I want no 1M or 1Y figure when the newest close does not lie after the
  # window's start,
  # so that a security whose quotes ended long ago never reads as 0 % and
  # never sorts among the securities that do have the figure.
  #
  # Acceptance criteria:
  # - `Quotes.attach_metrics/1` answers nil for performance_1y when the
  #   newest close is 400 days old, and nil for performance_1m when it is
  #   40 days old (each read 0 before).
  # - A security with a close yesterday keeps both figures to the last
  #   digit: 100 / 30 - 1 and 100 / 90 - 1, unrounded at the
  #   context's 34 digits.
  test "attach_metrics answers no trailing return without a close after the cutoff" do
    w = world()

    stale_year = metrics(w.stale_year)
    assert stale_year.performance_1y == nil
    assert stale_year.performance_1m == nil
    assert Decimal.equal?(stale_year.latest_price, Decimal.new("100.00"))

    stale_month = metrics(w.stale_month)
    assert stale_month.performance_1m == nil
    assert stale_month.performance_1y == nil

    fresh = metrics(w.fresh_a)

    assert Decimal.equal?(
             fresh.performance_1y,
             Decimal.new("2.333333333333333333333333333333333")
           )

    assert Decimal.equal?(
             fresh.performance_1m,
             Decimal.new("0.1111111111111111111111111111111111")
           )
  end

  # Acceptance criteria:
  # - The Overview's 1Y tile prints the dash every missing figure prints for
  #   the security whose newest close is 400 days old, where it read 0.0%.
  # - The list's 1M and 1Y cells print the same dash for both stale
  #   securities: the 400-day one (which read 0.0%) and the 40-day one (whose
  #   1M read 0.0% and whose 1Y cell was empty); a fresh row keeps its figures.
  test "the Overview's 1Y tile and the list's two cells print the dash", %{conn: conn} do
    w = world()

    {:ok, view, _html} = live(conn, "/securities/#{w.stale_year.id}")

    tile =
      view
      |> element(~s([data-role="overview-1y"] dd))
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()

    assert tile =~ "—"
    refute tile =~ "%"

    {:ok, list, _html} = live(conn, "/securities")

    html =
      render_hook(list, "set_columns", %{
        "columns" => ["name", "performance_1m", "performance_1y"]
      })

    assert list_cells(html, w.stale_year) == ["—", "—"]
    assert list_cells(html, w.stale_month) == ["—", "—"]
    assert list_cells(html, w.fresh_a) == ["+11.1%", "+233.3%"]
  end

  # Acceptance criteria:
  # - GET /api/v1/securities?sort=performance_1y and sort=performance_1m put
  #   both stale securities last in both directions, in name order, and the
  #   fresh ones by their figure.
  test "the API's sort by a trailing return puts a security without it last" do
    world()

    stale = ["Stale Month AG", "Stale Year AG"]

    assert api_names("sort=performance_1y&direction=desc") ==
             ["Fresh Alpha AG", "Fresh Beta AG" | stale]

    assert api_names("sort=performance_1y&direction=asc") ==
             ["Fresh Beta AG", "Fresh Alpha AG" | stale]

    assert api_names("sort=performance_1m&direction=desc") ==
             ["Fresh Alpha AG", "Fresh Beta AG" | stale]

    assert api_names("sort=performance_1m&direction=asc") ==
             ["Fresh Beta AG", "Fresh Alpha AG" | stale]
  end
end
