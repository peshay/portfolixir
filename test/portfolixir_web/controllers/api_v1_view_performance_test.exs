defmodule PortfolixirWeb.ApiV1ViewPerformanceTest do
  # GET /api/v1/views/:view_id/performance and, without a view,
  # GET /api/v1/performance.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      deposit!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      tree!: 1,
      unique: 1,
      view!: 2,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_data: 2]

  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios.Performance
  alias PortfolixirWeb.Api.V1.JSON

  @bad_period %{"errors" => %{"period" => ["is invalid"]}}

  # A portfolio with 1000 paid in ten days ago and put into 10 units at 100,
  # which close at `close` today.
  defp portfolio!(name, close) do
    start = Date.add(Date.utc_today(), -10)
    world = base_world(name: name, cash_name: "#{name} Cash", depot_name: "#{name} Depot")
    fund = create_security!(name: "#{name} Fund", ticker: nil)
    deposit!(world, "1000", start)
    buy!(world, fund, quantity: "10", price: "100", date: start)
    put_quotes!(fund, [{start, "100"}, {Date.utc_today(), close}])
    world
  end

  # User story (#577):
  # As an API client (and the LLM I connect over MCP),
  # I want a view's TTWROR/IRR across all portfolios from one endpoint,
  # so that the performance figures cover exactly the accounts the view
  # valuation covers, without client-side stitching of per-portfolio series.
  #
  # Acceptance criteria:
  # - The read answers one figure set across portfolios, financial decimals as
  #   strings, with the view echoed.
  # - ?period=, ?year=, ?series= and ?calendar= work as on the portfolio's read.
  # - An unknown and a non-integer view id are a 404, a bad period a 422.
  test "answers a view's performance across portfolios" do
    alpha = portfolio!("Alpha", "120")
    beta = portfolio!("Beta", "110")
    view = view_over!([alpha.depot, beta.depot], [alpha.cash, beta.cash])
    path = "/api/v1/views/#{view.id}/performance"

    data = api_data(path, %{"series" => "true"})

    # 2000 in, 2300 at the end.
    assert data["view_id"] == view.id
    assert data["view"] == %{"id" => view.id, "name" => view.name}
    assert data["period"] == "max"
    assert data["base_currency"] == "EUR"
    assert data["end_value"] == "2300"
    assert data["net_external_flows"] == "2000"
    assert data["ttwror"] |> Decimal.new() |> Decimal.round(6) |> Decimal.equal?("0.15")
    assert data["invested_capital"] == "2000"
    assert data["wealth_multiple"] == "1.15"
    assert is_binary(data["mwr"])
    assert length(data["series"]) == 11

    # Freshness and basis stand on every performance payload (ADR-0039 C4). The
    # basis is the engine's, without the scope of the view-less read (#1056).
    assert data["stale"] == false
    assert {:ok, %DateTime{}, _offset} = DateTime.from_iso8601(data["as_of"])
    assert %{"input_series" => input, "window" => _, "gaps" => _} = data["computation_basis"]
    refute input =~ "Scope:"

    plain = api_data(path)
    refute Map.has_key?(plain, "series")
    refute Map.has_key?(plain, "calendar")

    # Ten days lie in one year or in two.
    years = api_data(path, %{"calendar" => "true"})["calendar"]["years"]
    assert Enum.sum_by(years, &String.to_integer(&1["result"])) == 300

    this_year = Date.utc_today().year
    assert api_data(path, %{"year" => this_year})["period"] == Integer.to_string(this_year)

    for query <- ["period=2w", "from=2026-05-01&to=2026-01-01"] do
      answer = api_conn() |> get("#{path}?#{query}") |> json_response(422)
      assert {query, answer} == {query, @bad_period}
    end

    for id <- ["999999", "abc"] do
      assert api_conn() |> get("/api/v1/views/#{id}/performance") |> json_response(404), id
    end
  end

  # The first portfolio in USD, 1250 USD paid in and 1000 of them put into a
  # fund that rises to 1200; the second in EUR, 1000 that become 1100. One euro
  # is 1.25 USD throughout, so the end value is 960 + 200 + 1100 = 2260 EUR.
  defp two_currencies! do
    start = Date.add(Date.utc_today(), -10)
    put_rate!("USD", ~D[2019-05-02], "1.25")

    dollar = base_world(name: "Dollar", currency: "USD")
    fund = create_security!(name: "US Fund", ticker: nil, currency: "USD")
    deposit!(dollar, "1250", start, currency: "USD")
    buy!(dollar, fund, quantity: "10", price: "100", date: start, currency: "USD")
    put_quotes!(fund, [{start, "100"}, {Date.utc_today(), "120"}])

    %{dollar: dollar, euro: portfolio!("Euro", "110")}
  end

  # User story (#1056):
  # As the agent asked how everything did, with no view picked,
  # I want the return of every account in one read,
  # so that I answer the operator's Everything scope without creating a
  # catch-all view first or adding up returns that do not add up.
  #
  # Acceptance criteria:
  # - The read answers `Performance.for_view(nil)`: every account of every
  #   portfolio, each counted once, with view_id null and no view echo.
  # - It answers in EUR, the hub, also when the first portfolio's base currency
  #   is not EUR.
  # - computation_basis.input_series adds the scope and the currency to the
  #   engine's sentence, and says that the screen's Everything scope is computed
  #   in the first portfolio's base currency.
  # - The period and the series work as on the view read; a bad period is a 422
  #   on period.
  test "answers the performance of every account without a view" do
    two_currencies!()
    assert Buckets.list_views() == []

    data = api_data("/api/v1/performance", %{"period" => "ytd"})

    assert data["view_id"] == nil
    refute Map.has_key?(data, "view")
    refute Map.has_key?(data, "portfolio_id")
    refute Map.has_key?(data, "series")
    assert data["base_currency"] == "EUR"
    assert data["period"] == "ytd"
    assert data["end_value"] == "2260"
    assert data["suspect_dates"] == []

    # The engine's walk without a view, figure for figure.
    {:ok, expected} = Performance.for_view(nil, period: "ytd")

    for key <- ~w(start_value end_value net_external_flows ttwror irr invested_capital
                  wealth_multiple mwr)a do
      assert {key, data[Atom.to_string(key)]} == {key, JSON.decimal(Map.fetch!(expected, key))}
    end

    basis = data["computation_basis"]["input_series"]
    assert String.starts_with?(basis, expected.computation_basis.input_series)
    assert basis =~ "Scope: every account in every portfolio, each counted once, with no view"
    assert basis =~ "in EUR, converted through the EUR hub"
    assert basis =~ "computed in the first portfolio's base currency"

    with_series = api_data("/api/v1/performance", %{"series" => "true"})
    assert is_list(with_series["series"])
    assert with_series["period"] == "max"

    with_months = api_data("/api/v1/performance", %{"calendar" => "true"})
    assert length(with_months["calendar"]["years"]) in 1..2

    for query <- ["period=nope", "from=2026-05-01&to=2026-01-01", "year=abc"] do
      answer = api_conn() |> get("/api/v1/performance?#{query}") |> json_response(422)
      assert {query, answer} == {query, @bad_period}
    end
  end

  # Acceptance criteria (#1056): the view-less read takes no scope. A view= or a
  # portfolio_id= is ignored, as on GET /api/v1/valuation; the view's and the
  # portfolio's routes are the ones that take one.
  test "the view-less performance ignores view= and portfolio_id=" do
    %{euro: euro} = two_currencies!()
    narrow = view!("Narrow", [])

    plain = api_data("/api/v1/performance", %{"period" => "ytd"})
    scope = %{"view" => narrow.id, "portfolio_id" => euro.portfolio.id}
    scoped = api_data("/api/v1/performance", Map.put(scope, "period", "ytd"))

    assert scoped["view_id"] == nil
    refute Map.has_key?(scoped, "view")
    assert scoped["end_value"] == "2260"
    assert Map.delete(scoped, "as_of") == Map.delete(plain, "as_of")

    assert api_data("/api/v1/performance", %{"view" => "abc"})["end_value"] == "2260"
  end

  # Acceptance criteria (#1056, #1091): the four view-less reads answer 200 on an
  # instance with no portfolio, and on one whose portfolio has no booking, and
  # still state their scope: the performance family in
  # computation_basis.input_series, the category result in basis_note.
  test "the four view-less reads answer on an empty instance" do
    tree = tree!(unique("Strategy"))

    for instance <- ["no portfolio", "no booking"] do
      if instance == "no booking", do: base_world(name: "Idle")

      [performance, benchmark, contribution] =
        for path <- ["performance", "performance/benchmark", "performance/contribution"] do
          data = api_data("/api/v1/#{path}", %{"benchmark" => "rate:0"})

          assert {instance, path, data["view_id"], data["base_currency"]} ==
                   {instance, path, nil, "EUR"}

          assert data["computation_basis"]["input_series"] =~
                   "Scope: every account in every portfolio, each counted once, with no view",
                 "#{instance} #{path}"

          data
        end

      assert {performance["start_date"], performance["ttwror"]} == {nil, "0"}, instance
      assert benchmark["benchmark"]["kind"] == "rate", instance
      assert {contribution["start_date"], contribution["positions"]} == {nil, []}, instance

      assert contribution["totals"] == %{"result" => "0", "positions" => "0", "remainder" => "0"},
             instance

      categories = api_data("/api/v1/category-results", %{"classification_id" => tree.id})

      assert {categories["scope"], categories["categories"], categories["excluded_members"]} ==
               {"all", [], []},
             instance

      assert categories["basis_note"] =~ "Scope: the positions of every portfolio", instance
    end
  end
end
