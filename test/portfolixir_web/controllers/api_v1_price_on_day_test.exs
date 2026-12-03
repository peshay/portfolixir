defmodule PortfolixirWeb.ApiV1PriceOnDayTest do
  # Risk-tier (ADR-0036, money): R-001 (D2-01), #1508, ADR-0010's amendment
  # of 2026-12-03. The agent's half: the valuation read and the performance
  # read state one portfolio value for today.
  use PortfolixirWeb.ConnCase

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quote!: 3]

  alias Portfolixir.Clock

  setup %{conn: conn} do
    conn =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")

    %{conn: conn}
  end

  defp ahead(days), do: Date.add(Clock.today(), days)

  # User story (#1508, R-001):
  # As the operator's agent reading GET /api/v1/portfolios/:id/valuation and
  # GET /api/v1/portfolios/:id/performance,
  # I want both reads to value a position traded after its last close at
  # the same price,
  # so that the two state one portfolio value for today.
  #
  # Acceptance criteria:
  # - A deposit of 10,000.00, a close of 100 and a buy of 20 at 100 ten days
  #   ago, a buy of 10 at 120 three days ago: total_with_cash and the
  #   performance's end_value are both 10,400.00; the position's
  #   latest_price is "120" with price_source "trade".
  test "the valuation read and the performance read state one value for today", %{conn: conn} do
    world = base_world(name: "API One Price", cash_name: "OP Cash", depot_name: "OP Depot")
    security = create_security!(name: "API Traded Later", ticker: "ATL")
    deposit!(world, "10000.00", ahead(-20))
    put_quote!(security, ahead(-10), "100")
    buy!(world, security, quantity: "20", price: "100", date: ahead(-10))
    buy!(world, security, quantity: "10", price: "120", date: ahead(-3))

    %{"data" => valuation} =
      conn |> get("/api/v1/portfolios/#{world.portfolio.id}/valuation") |> json_response(200)

    %{"data" => performance} =
      conn |> get("/api/v1/portfolios/#{world.portfolio.id}/performance") |> json_response(200)

    assert Decimal.equal?(Decimal.new(valuation["total_with_cash"]), Decimal.new("10400.00"))
    assert Decimal.equal?(Decimal.new(performance["end_value"]), Decimal.new("10400.00"))

    assert [position] = valuation["positions"]
    assert Decimal.equal?(Decimal.new(position["latest_price"]), Decimal.new("120"))
    assert position["price_source"] == "trade"
    assert position["price_date"] == Date.to_iso8601(ahead(-3))

    # The valuation's note states the rule the performance read's basis
    # points to (#1508).
    assert valuation["valuation_note"] =~
             "Price: the newest close or booked price of any portfolio (ADR-0010)"

    assert performance["computation_basis"]["gaps"] =~ "its newest observation"
  end
end
