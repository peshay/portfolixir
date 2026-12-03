defmodule PortfolixirWeb.ApiV1DatedAheadTest do
  # Risk-tier (ADR-0036, money): the architecture review of 2026-11-24,
  # R-002 (D1-01), #1509, over the agent's path, against ADR-0004's
  # amendment of 2026-12-03. Every figure is synthetic and exact.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures

  alias Portfolixir.Clock
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  defp api_conn(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
  end

  defp ahead(days), do: Date.add(Clock.today(), days)

  # User story (#1509, R-002):
  # As an API client (and the LLM I connect over MCP),
  # I want the valuation and the performance to state one value for today
  # when a booking is dated after it,
  # so that I never compare two portfolio values for one day.
  #
  # Acceptance criteria:
  # - A deposit of 1,000.00 ten days ago and one of 500.00 dated five days
  #   ahead: GET /api/v1/portfolios/:id/valuation answers total_with_cash
  #   "1000.00"-equal, the same amount as GET /api/v1/portfolios/:id/
  #   performance's end_value, both Decimal strings.
  test "the valuation's total and the walk's end value agree for a deposit dated ahead",
       %{conn: conn} do
    world = base_world(name: "Ahead API", cash_name: "AA Cash", depot_name: "AA Depot")
    deposit!(world, "1000.00", ahead(-10))
    deposit!(world, "500.00", ahead(5))

    %{"data" => valuation} =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/valuation")
      |> json_response(200)

    %{"data" => performance} =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/performance")
      |> json_response(200)

    assert Decimal.equal?(Decimal.new(valuation["total_with_cash"]), Decimal.new("1000.00"))
    assert Decimal.equal?(Decimal.new(performance["end_value"]), Decimal.new("1000.00"))
  end

  # User story (#1509, R-002; ADR-0004's amendment of 2026-12-03, point 2):
  # As an API client (and the LLM I connect over MCP),
  # I want every booking dated after today over the API,
  # so that I can tell a value-dated booking from a mistyped date, and
  # know why the balance and the holdings do not show it yet.
  #
  # Acceptance criteria:
  # - GET /api/v1/transactions/dated_ahead lists the deposit dated five
  #   days ahead with its figures as Decimal strings, its days_ahead and
  #   its kind; the response is self-describing (as_of, time_zone, note,
  #   remedy) and the read writes nothing.
  # - A booking dated today is not listed.
  test "GET /api/v1/transactions/dated_ahead lists the booking dated after today",
       %{conn: conn} do
    world = base_world(name: "Ahead Read", cash_name: "AR Cash", depot_name: "AR Depot")
    deposit!(world, "40.00", Clock.today())
    stored = deposit!(world, "500.00", ahead(5))
    before = Repo.aggregate(Transaction, :count)

    %{"data" => data} =
      conn
      |> api_conn()
      |> get("/api/v1/transactions/dated_ahead")
      |> json_response(200)

    assert data["as_of"] == Date.to_iso8601(Clock.today())
    assert data["time_zone"] == Clock.zone()
    assert data["note"] =~ "counts from its date"
    assert data["remedy"] =~ "PATCH /api/v1/transactions/:id"

    assert data["rows"] == [
             %{
               "id" => stored.id,
               "portfolio_id" => world.portfolio.id,
               "type" => "deposit",
               "date" => Date.to_iso8601(ahead(5)),
               "days_ahead" => 5,
               "currency_code" => "EUR",
               "gross_amount" => "500",
               "quantity" => nil,
               "price" => nil,
               "security_id" => nil,
               "security_name" => nil,
               "cash_account_id" => world.cash.id,
               "securities_account_id" => nil
             }
           ]

    assert Repo.aggregate(Transaction, :count) == before
  end
end
