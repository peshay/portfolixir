defmodule PortfolixirWeb.ApiV1ValuationTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quote!: 3, view!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Clock

  # User story (#779, #610 and #798; ADR-0010, amendment of 2026-06-10):
  # As the operating agent reading a valuation,
  # I want each position's price_date and price_source, the counts of
  # stale-quoted and of trade-priced positions and the newest quote's date in
  # the payload, on the portfolio, the view and the total alike, and each
  # price's date and source on the by-security read,
  # so that "the total is current" is something I can check rather than
  # assume.
  #
  # Acceptance criteria:
  # - A position valued at its own last trade says so and is counted, apart
  #   from the stale-quoted ones.
  # - The valuation_note names the fields a stale price shows in.
  test "the valuation reads carry the date and the source of their prices" do
    world = base_world()
    today = Clock.today()
    stale_day = Date.add(today, -(DataQuality.stale_days() + 5))
    trade_day = Date.add(today, -50)

    [stale, unquoted, unquoted_too] =
      for name <- ["Stale", "Unquoted", "Unquoted Too"],
          do: create_security!(name: "#{name} Co", ticker: nil)

    deposit!(world, "1000", Date.add(today, -100))

    for security <- [stale, unquoted, unquoted_too],
        do: buy!(world, security, quantity: "1", price: "10", date: trade_day)

    put_quote!(stale, stale_day, "9")

    quoted_on = Date.to_iso8601(stale_day)
    traded = {"trade", Date.to_iso8601(trade_day)}
    prices = %{stale.id => {"quote", quoted_on}, unquoted.id => traded, unquoted_too.id => traded}

    for path <- [
          "/api/v1/portfolios/#{world.portfolio.id}/valuation",
          "/api/v1/views/#{view!("Everything", :all).id}/valuation",
          "/api/v1/valuation"
        ] do
      assert %{
               "stale_priced_count" => 1,
               "trade_priced_count" => 2,
               "newest_quote_date" => ^quoted_on,
               "positions" => positions,
               "valuation_note" => note
             } = api_data(path),
             path

      assert {path, prices(positions)} == {path, prices}

      for field <- ~w(price_date stale_priced_count newest_quote_date),
          do: assert(note =~ field, "#{path}: #{field}")
    end

    assert prices(api_data("/api/v1/holdings/by_security")["holdings"]) == prices
  end

  defp prices(rows),
    do: Map.new(rows, &{&1["security_id"], {&1["price_source"], &1["price_date"]}})
end
