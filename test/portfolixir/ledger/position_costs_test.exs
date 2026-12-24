defmodule Portfolixir.Ledger.PositionCostsTest do
  # `Ledger.position_costs/1` (ADR-0050 §7, L3b): the holdings' moving-average
  # cost fold read per position, with the result each position's sales
  # realized, and `Ledger.position_figures/3`, the row set it is folded over
  # for a merge preview (R-005). The depot merge states these before and
  # after; this pins the fold and its read. Every figure is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      add_depot: 2,
      buy!: 3,
      sell!: 3,
      create_security!: 1,
      cross_trade!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits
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
  # - So where the sale alone has its price in dollars, 5 of 10 at 120 USD:
  #   600 of proceeds on an unknown cost are no gain of 600.
  test "no sale realizes zero; without a security-currency leg the result is nil" do
    world = base_world(name: "Costs World 2", depot_name: "Costs Depot 2")
    held = create_security!(name: "Held Fund", ticker: "HLDF")
    foreign = create_security!(name: "Foreign Fund", ticker: "FRNF", currency: "USD")
    buy!(world, held, quantity: "2", price: "50", date: ~D[2025-01-02])
    # Booked in the account's EUR without a USD amount: no security-currency
    # leg is derivable for either booking.
    buy!(world, foreign, quantity: "4", price: "10", date: ~D[2025-01-02])
    sell!(world, foreign, quantity: "1", price: "11", date: ~D[2025-01-05])

    priced = create_security!(name: "Priced Sale Fund", ticker: "PRSF", currency: "USD")
    buy!(world, priced, quantity: "10", price: "80", date: ~D[2025-01-02])
    sale = [type: "sell", quantity: "5", price: "120", settled: "480", gross: "480"]
    cross_trade!(world, priced, sale ++ [date: ~D[2025-01-05]])

    costs = world.portfolio.id |> rows() |> Ledger.position_costs()

    assert n(costs[{world.depot.id, held.id}].realized_result) == dec("0")

    for security <- [foreign, priced] do
      figures = costs[{world.depot.id, security.id}]

      assert {security.name, figures.cost_basis, figures.realized_result} ==
               {security.name, nil, nil}
    end
  end

  # User story:
  # As the operator writing off a worthless USD security with a sale at 0 my
  # broker booked in EUR,
  # I want the whole cost read as realized loss,
  # so that the currency of a price of nothing does not hide it.
  #
  # Acceptance criteria:
  # - 8 at 50 USD, sold at 0 in EUR: −400.
  # - A sale at 0.00 beside a cash of 4.00 EUR has a price in dollars nobody
  #   stored: no result.
  test "a sale at a price of 0 realizes the whole cost whatever its currency" do
    world = base_world(name: "Write-off World", depot_name: "Write-off Depot")

    for {ticker, cash, result} <- [
          {"WOEF", %{}, dec("-400")},
          {"WORF", %{gross_amount: "4.00"}, nil}
        ] do
      security = create_security!(name: "#{ticker} Fund", ticker: ticker, currency: "USD")

      cross_trade!(world, security,
        quantity: "8",
        price: "50",
        settled: "320",
        gross: "320",
        date: ~D[2025-01-02]
      )

      {:ok, _sale} =
        Ledger.create_transaction(
          Actor.owner_ui(),
          Map.merge(
            %{
              portfolio_id: world.portfolio.id,
              securities_account_id: world.depot.id,
              security_id: security.id,
              type: "sell",
              date: ~D[2025-01-03],
              quantity: "8",
              price: "0",
              currency_code: "EUR"
            },
            cash
          )
        )

      costs = world.portfolio.id |> rows() |> Ledger.position_costs()
      assert {ticker, realized(costs, world.depot, security)} == {ticker, result}
    end
  end

  # User story:
  # As the operator repairing a depot whose history sells more shares than it
  # ever held, by merging it with the depot the shares lie in,
  # I want the realized result of such a sale to read as not derivable,
  # so that shares without a purchase cost never count as pure gain.
  #
  # Acceptance criteria:
  # - A sale of what the depot holds has its result: 4 at 50, sold at 70: 80.
  # - A sale larger than the depot holds has none, partly covered (10 of 4) or
  #   with nothing held, and with it the position: a covered sale beside it
  #   does not bring the figure back.
  test "a sale of more shares than the depot held has no realized result" do
    world = base_world(name: "Shortage World", depot_name: "Shortage Depot")
    covered = create_security!(name: "Covered Fund", ticker: "CVRF")
    partly = create_security!(name: "Partly Covered Fund", ticker: "PCVF")
    nothing = create_security!(name: "Nothing Held Fund", ticker: "NTHF")
    beside = create_security!(name: "Covered Beside Fund", ticker: "CBSF")

    for {security, sold} <- [{covered, "4"}, {partly, "10"}] do
      buy!(world, security, quantity: "4", price: "50", date: ~D[2025-01-02])
      sell!(world, security, quantity: sold, price: "70", date: ~D[2025-01-03])
    end

    sell!(world, nothing, quantity: "10", price: "70", date: ~D[2025-01-03])

    buy!(world, beside, quantity: "4", price: "50", date: ~D[2025-01-02])
    sell!(world, beside, quantity: "1", price: "70", date: ~D[2025-01-03])
    sell!(world, beside, quantity: "4", price: "70", date: ~D[2025-01-04])
    buy!(world, beside, quantity: "2", price: "60", date: ~D[2025-01-05])
    sell!(world, beside, quantity: "1", price: "70", date: ~D[2025-01-06])

    costs = world.portfolio.id |> rows() |> Ledger.position_costs()

    assert Map.new([covered, partly, nothing, beside], fn security ->
             {security.name, realized(costs, world.depot, security)}
           end) == %{
             "Covered Fund" => dec("80"),
             "Partly Covered Fund" => nil,
             "Nothing Held Fund" => nil,
             "Covered Beside Fund" => nil
           }
  end

  # User story:
  # As the operator whose depot sold shares it had received by a transfer the
  # sending depot could not cover,
  # I want that sale to have no realized result either,
  # so that a transfer booked before its buy does not turn a sale's proceeds
  # into a gain.
  #
  # Acceptance criteria:
  # - 10 sent on by a depot that held none or 4 at 50, sold at 70 in the
  #   receiving one: no result, where it read 700 and 500. So through a
  #   second transfer, and beside 5 bought there at 60.
  # - A lot without shares starts over: once the 10 are out again, 2 bought at
  #   60 and sold at 70 in a depot that sold none of the 10 have 20.
  # - 10 sent by a depot that held them at 60 keep their result, 100.
  test "a sale of shares a transfer brought without a cost has no realized result" do
    world = base_world(name: "Transfer World", depot_name: "Receiving Depot")

    [from, over] =
      for name <- ["Sending", "Middle"] do
        world.portfolio
        |> add_depot(depot_name: "#{name} Depot", cash_name: "#{name} Cash")
        |> Map.put(:portfolio, world.portfolio)
      end

    send_ten! = &transfer!(world, &1.depot, &2.depot, &3, "10", &4)
    sell_ten! = &sell!(world, &1, quantity: "10", price: "70", date: ~D[2025-01-10])

    late = create_security!(name: "Bought Late Fund", ticker: "BLTF")
    send_ten!.(from, world, late, ~D[2025-01-02])
    buy!(from, late, quantity: "10", price: "60", date: ~D[2025-01-04])
    sell_ten!.(late)

    partly = create_security!(name: "Bought Partly Fund", ticker: "BPTF")
    buy!(from, partly, quantity: "4", price: "50", date: ~D[2025-01-02])
    send_ten!.(from, world, partly, ~D[2025-01-03])
    sell_ten!.(partly)

    twice = create_security!(name: "Sent Twice Fund", ticker: "STWF")
    send_ten!.(from, over, twice, ~D[2025-01-02])
    send_ten!.(over, world, twice, ~D[2025-01-03])
    buy!(world, twice, quantity: "5", price: "60", date: ~D[2025-01-04])
    sell_ten!.(twice)

    buy!(over, twice, quantity: "2", price: "60", date: ~D[2025-01-04])
    sell!(over, twice, quantity: "2", price: "70", date: ~D[2025-01-05])

    held = create_security!(name: "Bought In Time Fund", ticker: "BITF")
    buy!(from, held, quantity: "10", price: "60", date: ~D[2025-01-02])
    send_ten!.(from, world, held, ~D[2025-01-04])
    sell_ten!.(held)

    costs = world.portfolio.id |> rows() |> Ledger.position_costs()

    assert Map.new([late, partly, twice, held], fn security ->
             {security.name, realized(costs, world.depot, security)}
           end) == %{
             "Bought Late Fund" => nil,
             "Bought Partly Fund" => nil,
             "Sent Twice Fund" => nil,
             "Bought In Time Fund" => dec("100")
           }

    assert realized(costs, over.depot, twice) == dec("20")
  end

  # Acceptance criteria:
  # - The sale the merge covers has its real result: 10 bought at 60 in one
  #   depot and sold at 70 in the other read nil apart and 100 merged.
  # - What a split's rounding leaves is no shortage (ADR-0050 §7: "expected,
  #   not a check failure"): 2 at 30 in each depot, a 1:3 split, 0.666667 sold
  #   at 120 in each: 20.00004 each, and 40.00008 merged, though the merged
  #   depot then held 1.333333, one unit short of both sales.
  test "a merge that covers the sale states its real result, a split's rounding included" do
    world = base_world(name: "Repair World", depot_name: "Selling Depot")
    other = add_depot(world.portfolio, depot_name: "Buying Depot", cash_name: "Buying Cash")
    other = Map.put(other, :portfolio, world.portfolio)
    moved = create_security!(name: "Unbooked Move Fund", ticker: "UBMF")
    split = create_security!(name: "Split Fund", ticker: "SPLF")

    buy!(other, moved, quantity: "10", price: "60", date: ~D[2025-01-02])
    sell!(world, moved, quantity: "10", price: "70", date: ~D[2025-01-03])

    for depot <- [world, other],
        do: buy!(depot, split, quantity: "2", price: "30", date: ~D[2025-01-02])

    {:ok, [_split]} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: split.id,
        date: ~D[2025-03-01],
        ratio_numerator: 1,
        ratio_denominator: 3
      })

    for depot <- [world, other],
        do: sell!(depot, split, quantity: "0.666667", price: "120", date: ~D[2025-03-02])

    ids = [moved.id, split.id]
    apart = Ledger.position_figures(world.portfolio.id, ids).figures

    merged =
      Ledger.position_figures(world.portfolio.id, ids, repoint: {world.depot.id, other.depot.id}).figures

    assert realized(apart, world.depot, moved) == nil
    assert realized(apart, other.depot, moved) == dec("0")
    assert realized(merged, other.depot, moved) == dec("100")

    assert realized(apart, world.depot, split) == dec("20.00004")
    assert realized(apart, other.depot, split) == dec("20.00004")
    assert realized(merged, other.depot, split) == dec("40.00008")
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

  defp realized(costs, depot, security) do
    case costs[{depot.id, security.id}].realized_result do
      nil -> nil
      # The moving average divides, so a sum may end in a 28th digit.
      result -> result |> Decimal.round(10) |> n()
    end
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
