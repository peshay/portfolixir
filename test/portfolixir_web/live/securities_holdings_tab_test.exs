defmodule PortfolixirWeb.SecuritiesHoldingsTabTest do
  # The Holdings tab of a security: a row per depot. Every name and figure is
  # invented.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 1, create_security!: 1, delivery!: 5]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2, texts: 2]

  # User story (#570):
  # As a local portfolio maintainer,
  # I want a negative holding in a depot visibly marked on the security's
  # Holdings tab instead of blending in,
  # so that import debris from an unmodeled corporate action is recognisable
  # right where I inspect the position.
  #
  # Acceptance criteria:
  # - The row of a depot with a negative derived quantity carries a marker in
  #   words beside the depot's name (no colour-only signal, UX-DR7).
  test "a negative quantity in a depot is marked in words", %{conn: conn} do
    world = base_world(depot_name: "Main Depot")
    doomed = create_security!(name: "Doomed Co.", ticker: "DOOM")
    delivery!(world, "outbound_delivery", doomed, "500", ~D[2026-02-02])

    view = open(conn, "/securities/#{doomed.id}?tab=holdings")
    marker = "#detail-tab-panel-holdings tbody [data-role='negative-holding']"

    assert text(view, marker) == "negative quantity"

    assert ["Main Depot negative quantity", "-500.0000" | _figures] =
             texts(view, "#detail-tab-panel-holdings tbody tr:first-child td")
  end
end
