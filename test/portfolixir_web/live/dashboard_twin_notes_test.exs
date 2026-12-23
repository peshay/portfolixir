defmodule PortfolixirWeb.DashboardTwinNotesTest do
  # #1320: two securities of one name in the sale review's note, told apart
  # by the house's twin rule (`PortfolixirWeb.SecurityNames`) from the ids
  # the read carries. The total's note is dashboard_total_excluded_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 3]

  # User story (#1320):
  # As the operator reading the note under „Verkaufsrückblick“,
  # I want two left-out sales of securities with one name told apart,
  # so that the note does not name one security for two sales.
  #
  # Acceptance criteria:
  # - Two GBP sales with no stored rate, of two securities named „Twin
  #   Pound plc“, are named once each, each with its ISIN, in the order of
  #   their ids.
  test "the sale review's note tells twins apart", %{conn: conn} do
    world = base_world()

    gbp =
      Map.merge(
        world,
        add_depot(world.portfolio, currency: "GBP", cash_name: "GBP Cash", depot_name: "GBP")
      )

    for isin <- ~w(GB0000000102 GB0000000101) do
      twin = create_security!(name: "Twin Pound plc", ticker: nil, currency: "GBP", isin: isin)
      buy!(gbp, twin, quantity: "2", price: "10", date: ~D[2026-01-09], currency: "GBP")
      sell!(gbp, twin, quantity: "2", price: "30", date: ~D[2026-04-20], currency: "GBP")
    end

    assert conn |> open("/") |> text("[data-role='trades-card-excluded-no-rate']", sep: "") ==
             "2 sales with no stored rate on their close dates are left out of the trades: " <>
               "Twin Pound plc · ISIN GB0000000102, Twin Pound plc · ISIN GB0000000101. " <>
               "The rate backfill is under “Trades” in Cash flow."
  end
end
