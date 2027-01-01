defmodule PortfolixirWeb.ApiV1TradingActivityTest do
  # GET /api/v1/portfolios/:portfolio_id/trading_activity,
  # /api/v1/views/:view_id/trading_activity and, without a view,
  # /api/v1/trading_activity. What the months hold stands in
  # trading_activity_test.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      delivery!: 5,
      put_rate!: 3,
      sell!: 3,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 2, api_errors: 2]

  alias Portfolixir.Clock

  @range [from: "2026-01-10", to: "2026-02-28"]

  # User story (ADR-0063 §2 and §3):
  # As the operator's agent asked when the operator bought and sold,
  # I want each month's sums and bookings of a portfolio, a view or everything,
  # over the period I name,
  # so that I answer from one read instead of adding up transactions in three
  # currencies.
  #
  # Acceptance criteria:
  # - Every form answers the same shape: the months, the oldest first, and their
  #   totals, each amount a Decimal string, each count a number, a cut month
  #   with its days, the bookings without a rate counted and their currencies
  #   named.
  # - A view is echoed. A portfolio's read takes view= as its other reads do.
  # - The view-less read says in its basis that it covers every account in EUR.
  # - A period that is none is a 422 on period, a malformed view= a 422 on view,
  #   an unknown portfolio or view a 404.
  test "answers the months of a period for a portfolio, a view and everything" do
    world = base_world(name: "Alpha", cash_currency: "USD")
    fund = create_security!(ticker: nil, currency: "USD")
    put_rate!("USD", ~D[2026-01-12], "1.25")

    trade = [currency: "USD", price: "50"]
    buy!(world, fund, trade ++ [quantity: "5", fees: "2.5", date: ~D[2026-01-12]])
    sell!(world, fund, trade ++ [quantity: "1", date: ~D[2026-02-03]])
    delivery!(world, "inbound_delivery", fund, "1", ~D[2026-02-04])

    none = %{
      "buys" => "0",
      "sells" => "0",
      "buy_count" => 0,
      "sell_count" => 0,
      "fees" => "0",
      "taxes" => "0",
      "deliveries_in" => 0,
      "deliveries_out" => 0,
      "excluded_count" => 0
    }

    january = %{none | "buys" => "200", "buy_count" => 1, "fees" => "2"}
    february = %{none | "sell_count" => 1, "deliveries_in" => 1, "excluded_count" => 1}

    figures = %{
      "base_currency" => "EUR",
      "period" => "2026-01-10..2026-02-28",
      "start_date" => "2026-01-12",
      "end_date" => "2026-02-28",
      "months" => [
        Map.merge(january, %{
          "month" => "2026-01",
          "partial" => %{"days" => 22, "days_in_month" => 31}
        }),
        Map.merge(february, %{"month" => "2026-02", "partial" => nil})
      ],
      "totals" =>
        Map.merge(january, Map.take(february, ~w(sell_count deliveries_in excluded_count))),
      "excluded" => %{"count" => 1, "currencies" => ["USD"]},
      "suspect_dates" => []
    }

    view = view_over!([world.depot], [])
    portfolio = "/api/v1/portfolios/#{world.portfolio.id}/trading_activity"
    echo = %{"id" => view.id, "name" => view.name}

    for {path, ids, own_basis?} <- [
          {portfolio, %{"portfolio_id" => world.portfolio.id, "view_id" => nil}, true},
          {"#{portfolio}?view=#{view.id}",
           %{"portfolio_id" => world.portfolio.id, "view_id" => view.id, "view" => echo}, true},
          {"/api/v1/views/#{view.id}/trading_activity",
           %{"portfolio_id" => nil, "view_id" => view.id, "view" => echo}, true},
          {"/api/v1/trading_activity", %{"portfolio_id" => nil, "view_id" => nil}, false}
        ] do
      {basis, data} = path |> api_data(@range) |> Map.pop("computation_basis")
      assert {path, data} == {path, Map.merge(figures, ids)}

      assert basis["window"] == %{"start_date" => "2026-01-12", "end_date" => "2026-02-28"}
      assert basis["time_zone"] == Clock.zone()
      assert {path, basis["input_series"] =~ "Scope: every account"} == {path, not own_basis?}

      assert api_errors(path, period: "2w") == %{"period" => ["is invalid"]}
    end

    assert api_data("/api/v1/trading_activity", [])["period"] == "max"
    assert api_errors(portfolio, view: "abc") == %{"view" => ["is invalid"]}

    for path <- [
          "/api/v1/portfolios/#{world.portfolio.id + 1_000_000}/trading_activity",
          "/api/v1/views/#{view.id + 1_000_000}/trading_activity",
          "/api/v1/views/abc/trading_activity",
          "#{portfolio}?view=#{view.id + 1_000_000}"
        ],
        do: assert(api_conn() |> get(path) |> json_response(404), path)
  end
end
