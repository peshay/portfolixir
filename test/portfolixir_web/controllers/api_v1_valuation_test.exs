defmodule PortfolixirWeb.ApiV1ValuationTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quote!: 3, view!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Clock

  # User story (#779, #610 and #798; the agent's half):
  # As the operating agent reading a valuation,
  # I want each position's price_date, the count of stale-quoted positions
  # and the newest quote's date in the payload, on the portfolio scope, the
  # view scope and the by-security read alike,
  # so that "the total is current" is something I can check rather than
  # assume.
  #
  # Acceptance criteria:
  # - Both valuations carry stale_priced_count and newest_quote_date, each
  #   position its price_date, and the valuation_note names the fields.
  # - The by-security rows carry price_date too.
  test "the three valuation reads carry the date of their prices" do
    world = base_world()
    stale = create_security!(name: "Stale Co", ticker: "STA")
    today = Clock.today()
    stale_day = Date.add(today, -(DataQuality.stale_days() + 5))
    quoted_on = Date.to_iso8601(stale_day)

    deposit!(world, "1000", Date.add(today, -100))
    buy!(world, stale, quantity: "1", price: "10", date: Date.add(today, -50))
    put_quote!(stale, stale_day, "9")

    for path <- [
          "/api/v1/portfolios/#{world.portfolio.id}/valuation",
          "/api/v1/views/#{view!("Everything", :all).id}/valuation"
        ] do
      assert %{
               "stale_priced_count" => 1,
               "newest_quote_date" => ^quoted_on,
               "positions" => [%{"price_date" => ^quoted_on, "price_source" => "quote"}],
               "valuation_note" => note
             } = api_data(path),
             path

      for field <- ~w(price_date stale_priced_count newest_quote_date),
          do: assert(note =~ field, "#{path}: #{field}")
    end

    assert %{"holdings" => [%{"price_date" => ^quoted_on}]} =
             api_data("/api/v1/holdings/by_security")
  end
end
