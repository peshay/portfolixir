defmodule Portfolixir.Ledger.PositionCostsTest do
  # `Ledger.position_costs/1` (ADR-0050 §7, L3b): the holdings' moving-average
  # cost fold read per position, with the result each position's sales
  # realized, and `Ledger.position_figures/3`, the row set it is folded over
  # for a merge preview (R-005). The depot merge states these before and
  # after; this pins the fold and its read. Every figure is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, add_depot: 2, buy!: 3, sell!: 3, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction

  # User story:
  # As the operator previewing a depot merge,
  # I want each position's moving-average cost and realized result stated
  # by the same fold the holdings read,
  # so that the figures a merge promises are the ones I read afterwards.
  #
  # Acceptance criteria:
  # - Two buys (10 @ 100, 10 @ 120) and a sale of 5 @ 130: 15 left at a
  #   running average of 110, cost 1650, realized 5 × (130 − 110) = 100.
  # - Fees and taxes are in neither the cost nor the realized result.
  # - quantity, cost_basis and avg_cost equal the holdings read.
  test "the moving-average cost and realized result of a position" do
    world = base_world(name: "Costs World", depot_name: "Costs Depot")
    security = create_security!(name: "Costs Fund", ticker: "CSTF")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2025-01-02], fees: "4")
    buy!(world, security, quantity: "10", price: "120", date: ~D[2025-01-03])
    sell!(world, security, quantity: "5", price: "130", date: ~D[2025-01-04], taxes: "3")

    figures =
      world.portfolio.id
      |> rows()
      |> Ledger.position_costs()
      |> Map.fetch!({world.depot.id, security.id})

    assert n(figures.quantity) == dec("15")
    assert n(figures.cost_basis) == dec("1650")
    assert n(figures.avg_cost) == dec("110")
    assert n(figures.realized_result) == dec("100")

    [holding] = Ledger.holdings_for_portfolio(world.portfolio.id, prices: %{})
    assert n(holding.quantity) == n(figures.quantity)
    assert n(holding.cost_basis) == n(figures.cost_basis)
    assert n(holding.avg_cost) == n(figures.avg_cost)
  end

  # Acceptance criteria:
  # - A position that was never sold has a realized result of zero.
  # - A security booked in another currency without a security-currency
  #   amount has no derivable cost or sale price: the cost basis and the
  #   realized result are nil, never guessed.
  test "no sale realizes zero; without a security-currency leg the result is nil" do
    world = base_world(name: "Costs World 2", depot_name: "Costs Depot 2")
    held = create_security!(name: "Held Fund", ticker: "HLDF")
    foreign = create_security!(name: "Foreign Fund", ticker: "FRNF", currency: "USD")
    buy!(world, held, quantity: "2", price: "50", date: ~D[2025-01-02])
    # Booked in the account's EUR without a USD amount: no security-currency
    # leg is derivable for either booking.
    buy!(world, foreign, quantity: "4", price: "10", date: ~D[2025-01-02])
    sell!(world, foreign, quantity: "1", price: "11", date: ~D[2025-01-05])

    costs = world.portfolio.id |> rows() |> Ledger.position_costs()

    assert n(costs[{world.depot.id, held.id}].realized_result) == dec("0")
    assert costs[{world.depot.id, foreign.id}].cost_basis == nil
    assert costs[{world.depot.id, foreign.id}].realized_result == nil
  end

  # User story (R-005, #1511):
  # As the operator previewing a merge of two depots, one of which received
  # shares from a third depot,
  # I want the position figures read from every booking of the security in
  # the portfolio, cut at today, as the holdings read folds them,
  # so that no caller can state a position over a row set it chose.
  #
  # Acceptance criteria:
  # - A third depot bought 10 at 100 and transferred 4 to depot A; A has a
  #   buy of 2 at 130 dated 30 days ahead: A stands at 4 for 400, the
  #   holdings read's figures, and the rows answered include the third
  #   depot's buy and leave the buy dated ahead out.
  # - With `repoint: {A, B}` the transfer names B, and A's figures are gone.
  # - A transfer from A to B, void once A's legs name B, is left out: B
  #   holds 4 for 400 after it too.
  # - `without:` leaves the named bookings out.
  test "position_figures folds every depot's bookings of the security, cut at today" do
    world = base_world(name: "Figures World", depot_name: "Depot A")
    b = add_depot(world.portfolio, depot_name: "Depot B", cash_name: "Cash B")
    c = add_depot(world.portfolio, depot_name: "Depot C", cash_name: "Cash C")
    security = create_security!(name: "Figures Fund", ticker: "FGRF")
    c_world = Map.put(c, :portfolio, world.portfolio)
    third_buy = buy!(c_world, security, quantity: "10", price: "100", date: ~D[2025-01-02])
    transfer!(world, c.depot, world.depot, security, "4", ~D[2025-01-03])
    ahead = buy!(world, security, quantity: "2", price: "130", date: Date.add(Clock.today(), 30))

    %{figures: figures, rows: read} = Ledger.position_figures(world.portfolio.id, [security.id])

    a = figures[{world.depot.id, security.id}]
    assert {n(a.quantity), n(a.cost_basis), n(a.avg_cost)} == {dec("4"), dec("400"), dec("100")}

    [holding] =
      Enum.filter(
        Ledger.holdings_for_portfolio(world.portfolio.id, prices: %{}),
        &(&1.securities_account_id == world.depot.id)
      )

    assert {n(holding.quantity), n(holding.cost_basis)} == {dec("4"), dec("400")}
    assert third_buy.id in Enum.map(read, & &1.id)
    refute ahead.id in Enum.map(read, & &1.id)

    moved =
      Ledger.position_figures(world.portfolio.id, [security.id],
        repoint: {world.depot.id, b.depot.id}
      ).figures

    refute Map.has_key?(moved, {world.depot.id, security.id})
    assert n(moved[{b.depot.id, security.id}].cost_basis) == dec("400")

    internal = transfer!(world, world.depot, b.depot, security, "4", ~D[2025-01-04])

    merged =
      Ledger.position_figures(world.portfolio.id, [security.id],
        repoint: {world.depot.id, b.depot.id}
      ).figures

    assert {n(merged[{b.depot.id, security.id}].quantity),
            n(merged[{b.depot.id, security.id}].cost_basis)} == {dec("4"), dec("400")}

    without =
      Ledger.position_figures(world.portfolio.id, [security.id], without: [internal.id]).figures

    assert n(without[{world.depot.id, security.id}].quantity) == dec("4")
    assert Ledger.position_figures(world.portfolio.id, []) == %{figures: %{}, rows: []}
  end

  defp transfer!(world, from, to, security, quantity, date) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: from.id,
        counter_securities_account_id: to.id,
        security_id: security.id,
        type: "security_transfer",
        date: date,
        quantity: quantity,
        currency_code: "EUR"
      })

    tx
  end

  defp rows(portfolio_id) do
    Repo.all(
      from(t in Transaction,
        where: t.portfolio_id == ^portfolio_id,
        preload: [:security, :cash_account]
      )
    )
  end

  defp dec(value), do: value |> Decimal.new() |> Decimal.normalize()
  defp n(%Decimal{} = value), do: Decimal.normalize(value)
end
