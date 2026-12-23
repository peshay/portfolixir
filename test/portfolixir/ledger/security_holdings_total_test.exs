defmodule Portfolixir.Ledger.SecurityHoldingsTotalTest do
  # A security's total over its depots, and what it leaves out (R-024).
  # Synthetic: a dollar security quoted at 110, no exchange rate stored.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, buy!: 3, create_security!: 1, delivery!: 6, put_quote!: 3]

  alias Portfolixir.Ledger

  defp plain(nil), do: nil
  defp plain(figure), do: figure |> Decimal.normalize() |> Decimal.to_string(:normal)

  # User story (S40 S3, #1528, R-024; board 02 option A):
  # As the operator reading a security held in several depots,
  # I want the security's total to be one answer of the ledger: its rows, and
  # for each figure the depots it leaves out,
  # so that every surface that prints the total prints the same figure and can
  # name what is missing from it.
  #
  # Acceptance criteria:
  # - The rows are `holdings_for_security/2`'s.
  # - Quantity counts every depot; the value those with a price, the cost
  #   those with a cost, the result those with both, its percent over their
  #   cost; each figure names the depots left out of it.
  # - A cost of nothing is a cost. Where no depot carries a figure there is
  #   none, nor for a security nobody holds.
  test "a security's total counts each figure over the depots that carry it" do
    north =
      base_world(name: "Total", cash_currency: "USD", cash_name: "Dollars", depot_name: "North")

    south = Map.merge(north, add_depot(north.portfolio, cash_name: "Euros", depot_name: "South"))

    # 10 for 1,000 dollars.
    dollars = &buy!(north, &1, quantity: "10", price: "100", currency: "USD")
    # 10 paid in euros, with no dollar amount and no rate: no cost in dollars.
    euros = &buy!(south, &1, quantity: "10", price: "80")
    # 10 delivered in without a price: a cost of 0.
    delivered =
      &delivery!(south, "inbound_delivery", &1, "10", ~D[2026-03-09], currency_code: "USD")

    # The bookings and whether a close is stored; the total's quantity, value,
    # cost, result and percent; the depots left out of value, cost and result.
    rows = [
      {"a cost in one depot only", [dollars, euros], true, ["20", "2200", "1000", "100", "0.1"],
       {[], ["South"], ["South"]}},
      {"a cost of nothing in one", [dollars, delivered], true,
       ["20", "2200", "1000", "1200", "1.2"], {[], [], []}},
      {"no cost in any depot", [euros], true, ["10", "1100", nil, nil, nil],
       {[], ["South"], ["South"]}},
      {"no price", [delivered], false, ["10", nil, "0", nil, nil], {["South"], [], ["South"]}},
      {"held by nobody", [], true, [nil, nil, nil, nil, nil], {[], [], []}}
    ]

    for {name, bookings, quoted?, figures, {value, cost, result}} <- rows do
      security = create_security!(name: name, ticker: nil, currency: "USD")
      for book <- bookings, do: book.(security)
      if quoted?, do: put_quote!(security, ~D[2026-06-01], "110")

      assert %{rows: held, total: total} = Ledger.security_holdings(security.id)
      assert held == Ledger.holdings_for_security(security.id), name
      assert {name, length(held), total.positions} == {name, length(bookings), length(bookings)}

      stated = [
        total.quantity,
        total.value,
        total.cost,
        total.unrealized_pnl_abs,
        total.unrealized_pnl_pct
      ]

      assert {name, Enum.map(stated, &plain/1)} == {name, figures}

      left_out =
        Map.new(total.left_out, fn {key, depots} ->
          {key, for(row <- depots, do: row.depot.name)}
        end)

      assert {name, left_out} == {name, %{value: value, cost: cost, unrealized_pnl: result}}
    end
  end
end
