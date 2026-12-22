defmodule Portfolixir.Ledger.PositionsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      create_security!: 1,
      delivery!: 5,
      depot!: 3,
      security_transfer!: 6
    ]

  alias Portfolixir.Ledger

  # User story:
  # As a local portfolio maintainer importing my Portfolio Performance history,
  # I want deliveries and security transfers to move my held quantities just
  # like PP shows them,
  # so that positions that entered my depots without a cash leg are not
  # missing from the valuation and allocation.
  #
  # Acceptance criteria:
  # - An inbound delivery adds quantity; an outbound delivery removes it.
  # - A security transfer moves quantity between two own depots without
  #   changing the portfolio-level total.
  # - Buy/sell arithmetic is unchanged.

  defp setup_world do
    %{portfolio: portfolio, cash: cash, depot: depot_a} =
      world =
      base_world(name: "P", cash_name: "Cash", depot_name: "Depot A")

    # A second depot sharing the same cash account, so a security transfer can
    # move quantity between two own depots without a cash leg.
    depot_b = depot!(portfolio, cash, "Depot B")
    security = create_security!(name: "Moved Co.", ticker: "MOVE", asset_class: "equity")

    Map.merge(world, %{depot_a: depot_a, depot_b: depot_b, security: security})
  end

  test "deliveries move quantity in and out of a depot" do
    w = setup_world()

    delivery!(w, "inbound_delivery", w.security, "10", ~D[2026-01-02])
    delivery!(w, "outbound_delivery", w.security, "4", ~D[2026-01-10])

    positions = Ledger.positions_for_portfolio(w.portfolio.id)

    assert Decimal.equal?(positions[{w.depot_a.id, w.security.id}], Decimal.new("6"))
  end

  test "a security transfer moves quantity between own depots, total unchanged" do
    w = setup_world()

    delivery!(w, "inbound_delivery", w.security, "10", ~D[2026-01-02])

    security_transfer!(w, w.depot_a, w.depot_b, w.security, "3", ~D[2026-01-05])

    positions = Ledger.positions_for_portfolio(w.portfolio.id)

    assert Decimal.equal?(positions[{w.depot_a.id, w.security.id}], Decimal.new("7"))
    assert Decimal.equal?(positions[{w.depot_b.id, w.security.id}], Decimal.new("3"))
  end
end
