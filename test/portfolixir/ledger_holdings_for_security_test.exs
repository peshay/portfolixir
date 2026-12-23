defmodule Portfolixir.LedgerHoldingsForSecurityTest do
  # One security's positions, a row per portfolio and depot
  # (`Ledger.holdings_for_security/2`). How the cost follows the shares is
  # ledger_holdings_for_portfolio_test, over the same fold; the rows' total is
  # security_holdings_total_test.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, delivery!: 6, put_quote!: 3, sell!: 3]

  alias Portfolixir.Ledger

  setup do
    [joint, personal] =
      for name <- ["Joint", "Personal"],
          do: base_world(name: name, currency: "USD", cash_name: name, depot_name: name)

    %{joint: joint, personal: personal}
  end

  defp dollar!(name), do: create_security!(name: name, ticker: nil, currency: "USD")

  defp trade(quantity, price, date),
    do: [quantity: quantity, price: price, date: date, currency: "USD"]

  defp deliver!(world, type, security, quantity, date),
    do: delivery!(world, type, security, quantity, date, currency_code: "USD")

  # A row's figures without trailing zeros.
  defp figures(row, keys) do
    for key <- keys, figure = Map.fetch!(row, key) do
      figure |> Decimal.normalize() |> Decimal.to_string(:normal)
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to see how many units of a security each of my depots holds, what
  # they cost on average and what they are worth,
  # so that the security's page is a summary of that one holding.
  #
  # Acceptance criteria:
  # - Each depot that holds the security has a row, ordered by its portfolio's
  #   name: the quantity after buys, sales and deliveries, and the moving
  #   average cost, which a sale and a delivery out leave as it is; shares
  #   delivered in without a price cost nothing.
  # - Without a quote the row is valued at the last own trade's price, named
  #   with its day (ADR-0010; #1316); with one, at the latest quote.
  test "a security has a row per depot that holds it", %{joint: joint, personal: personal} do
    security = dollar!("Held Inc.")
    buy!(personal, security, trade("10", "100", ~D[2026-01-10]))
    buy!(personal, security, trade("10", "200", ~D[2026-02-10]))
    sell!(personal, security, trade("5", "180", ~D[2026-03-10]))
    deliver!(personal, "outbound_delivery", security, "4", ~D[2026-03-11])
    deliver!(joint, "inbound_delivery", security, "3", ~D[2026-02-10])

    cost = ~w(quantity avg_cost cost_basis)a
    value = ~w(current_value unrealized_pnl_abs)a

    assert [in_joint, in_personal] = rows = Ledger.holdings_for_security(security.id)

    assert {in_joint.portfolio.id, in_joint.depot.id} == {joint.portfolio.id, joint.depot.id}

    assert {in_personal.portfolio.id, in_personal.depot.id} ==
             {personal.portfolio.id, personal.depot.id}

    assert Enum.map(rows, &figures(&1, cost)) == [~w(3 0 0), ~w(11 150 1650)]
    assert Enum.map(rows, &figures(&1, value)) == [~w(540 540), ~w(1980 330)]
    for row <- rows, do: assert(%{price_source: :trade, price_date: ~D[2026-03-10]} = row)

    put_quote!(security, ~D[2026-05-14], "90")
    put_quote!(security, ~D[2026-05-15], "160")
    rows = Ledger.holdings_for_security(security.id)
    assert Enum.map(rows, &figures(&1, value)) == [~w(480 480), ~w(1760 110)]
    for row <- rows, do: assert(%{price_source: :quote, price_date: ~D[2026-05-15]} = row)
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a position that left the depot to be gone from the security's page,
  # so that shares taken over, which leave without a sale, are not reported as
  # still held.
  test "a security sold or delivered out in full has no row", %{personal: personal} do
    for {name, leave} <- [
          {"sold", &sell!(personal, &1, trade("10", "180", ~D[2026-03-10]))},
          {"delivered out", &deliver!(personal, "outbound_delivery", &1, "10", ~D[2026-03-10])}
        ] do
      security = dollar!(name)
      buy!(personal, security, trade("10", "100", ~D[2026-01-10]))
      leave.(security)
      assert {name, Ledger.holdings_for_security(security.id)} == {name, []}
    end
  end
end
