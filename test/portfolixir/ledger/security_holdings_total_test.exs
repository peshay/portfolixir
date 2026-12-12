defmodule Portfolixir.Ledger.SecurityHoldingsTotalTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Ledger

  # Board 02's world (Sprint 40, R-024): a dollar security held in two
  # depots. Depot Nord bought it in dollars, so its cost is known; Depot Süd
  # bought it in euros with no dollar amount and no stored rate, so no cost
  # in dollars can be derived for it. The quote is 110 USD.
  defp board_world(sued_booking) do
    world =
      base_world(
        name: "Board Two",
        cash_currency: "USD",
        cash_name: "Dollar Cash",
        depot_name: "Depot Nord"
      )

    sued = add_depot(world.portfolio, cash_name: "Euro Cash", depot_name: "Depot Süd")
    sued_world = Map.merge(world, sued)
    security = create_security!(name: "Northwind Example Inc.", ticker: "NWX", currency: "USD")

    buy!(world, security, quantity: "10", price: "100", currency: "USD", date: ~D[2026-03-02])
    sued_booking.(sued_world, security)
    put_quote!(security, ~D[2026-06-01], "110")

    %{world: world, sued: sued_world, security: security}
  end

  # An acquisition in another currency with no security amount and no rate
  # (the trigger of R-024).
  defp euro_buy_without_amount(world, security) do
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-03-09],
        quantity: "10",
        price: "80",
        currency_code: "EUR"
      })
  end

  # The control: a delivery without a price in the security's own currency,
  # whose cost is known and is 0.
  defp priceless_delivery_in_dollars(world, security) do
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: security.id,
        type: "inbound_delivery",
        date: ~D[2026-03-09],
        quantity: "10",
        currency_code: "USD"
      })
  end

  defp names(rows), do: Enum.map(rows, & &1.depot.name)

  defp same?(%Decimal{} = figure, expected), do: Decimal.equal?(figure, Decimal.new(expected))
  defp same?(_none, _expected), do: false

  # User story (S40 S3, #1528, R-024; board 02 option A):
  # As the operator reading a security held in several depots,
  # I want the security's total to be one answer of the Ledger, its rows
  # and for each figure the depots it leaves out,
  # so that every surface that prints the total prints the same figure and
  # can name what is missing from it.
  #
  # Acceptance criteria:
  # - The rows are `holdings_for_security/2`'s rows.
  # - Quantity and value count every priced depot; cost and the unrealised
  #   result count the depots that have a cost; the percent is the result
  #   over the cost of the depots it counts.
  # - Each figure names the depots left out of it.
  test "board 02: the total counts the depot with a cost and names the one without" do
    w = board_world(&euro_buy_without_amount/2)

    %{rows: rows, total: total} = Ledger.security_holdings(w.security.id)

    assert rows == Ledger.holdings_for_security(w.security.id)
    assert names(rows) |> Enum.sort() == ["Depot Nord", "Depot Süd"]

    assert same?(total.quantity, "20")
    assert same?(total.value, "2200")
    assert same?(total.cost, "1000")
    assert same?(total.unrealized_pnl_abs, "100")
    assert same?(total.unrealized_pnl_pct, "0.1")
    assert total.positions == 2

    assert total.left_out.value == []
    assert names(total.left_out.cost) == ["Depot Süd"]
    assert names(total.left_out.unrealized_pnl) == ["Depot Süd"]
  end

  test "the control: a priceless delivery in the security's currency keeps its cost of 0" do
    w = board_world(&priceless_delivery_in_dollars/2)

    %{total: total} = Ledger.security_holdings(w.security.id)

    # 1,100 - 1,000 in Nord plus 1,100 - 0 in Süd, over the cost of 1,000.
    assert same?(total.value, "2200")
    assert same?(total.cost, "1000")
    assert same?(total.unrealized_pnl_abs, "1200")
    assert same?(total.unrealized_pnl_pct, "1.2")
    assert total.left_out == %{value: [], cost: [], unrealized_pnl: []}
  end

  test "no depot with a cost: no result, and every depot is named" do
    world = base_world(name: "Euro Only", depot_name: "Depot Süd")
    security = create_security!(name: "Southwind Example Inc.", ticker: "SWX", currency: "USD")
    euro_buy_without_amount(world, security)
    put_quote!(security, ~D[2026-06-01], "110")

    %{total: total} = Ledger.security_holdings(security.id)

    assert same?(total.quantity, "10")
    assert same?(total.value, "1100")
    assert total.cost == nil
    assert total.unrealized_pnl_abs == nil
    assert total.unrealized_pnl_pct == nil
    assert names(total.left_out.cost) == ["Depot Süd"]
    assert names(total.left_out.unrealized_pnl) == ["Depot Süd"]
  end

  test "a depot with no price is left out of the value and the result, not of the cost" do
    world = base_world(name: "Dark", depot_name: "Depot Dunkel")
    security = create_security!(name: "Placeholder Note", ticker: "PLN")
    deliver_untraded!(world, security, "5", date: ~D[2026-02-02])

    %{total: total} = Ledger.security_holdings(security.id)

    assert same?(total.quantity, "5")
    assert total.value == nil
    assert same?(total.cost, "0")
    assert total.unrealized_pnl_abs == nil
    assert names(total.left_out.value) == ["Depot Dunkel"]
    assert total.left_out.cost == []
    assert names(total.left_out.unrealized_pnl) == ["Depot Dunkel"]
  end

  test "a security without a position has no rows and no figures" do
    security = create_security!(name: "Unheld Example", ticker: "UNX")

    assert %{rows: [], total: total} = Ledger.security_holdings(security.id)
    assert total.quantity == nil
    assert total.value == nil
    assert total.unrealized_pnl_abs == nil
    assert total.positions == 0
  end
end
