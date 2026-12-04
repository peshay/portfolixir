defmodule Portfolixir.Ledger.AverageCostSeriesTest do
  # S35 F1 (#1515, R-009; ADR-0028 §3 and its note of 2026-12-04): the
  # security chart's cost-basis line is the Ledger's own series, folded by
  # the moving-average fold the holdings read states, over every depot and
  # every kind, cut at today. The data is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, buy!: 3, create_security!: 1, sell!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits

  defp dec(value), do: Decimal.new(value)

  defp delivery!(world, security, type, date, quantity, price) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: security.id,
        type: type,
        date: date,
        quantity: quantity,
        price: price,
        currency_code: "EUR"
      })

    tx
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

  # The holdings read's own average of what is held: the rows' summed cost
  # over their summed quantity (one row: its `avg_cost`).
  defp holdings_average(security) do
    rows = Ledger.holdings_for_security(security.id, latest_price: dec("1"))
    cost = rows |> Enum.map(& &1.cost_basis) |> Enum.reduce(dec("0"), &Decimal.add/2)
    quantity = rows |> Enum.map(& &1.quantity) |> Enum.reduce(dec("0"), &Decimal.add/2)
    Decimal.div(cost, quantity)
  end

  # User story (S35 F1, #1515):
  # As the operator reading a security's chart beside its Holdings tab,
  # I want the cost-basis line's figures to come from the Ledger's own
  # moving-average fold,
  # so that the line and the table cannot disagree about any booking kind
  # or any depot.
  #
  # Acceptance criteria:
  # - Deliveries in and out, a transfer between two depots, a second
  #   portfolio and a sale move the series as they move the holdings read:
  #   the last point equals the holdings rows' summed cost over their summed
  #   quantity, exactly.
  # - A booking dated ahead is not in the series (the cut at today).
  test "the series' last point is the holdings read's average, over every kind and depot" do
    world = base_world(name: "ACS World", cash_name: "ACS Cash", depot_name: "ACS Depot")
    second = add_depot(world.portfolio, cash_name: "ACS Cash 2", depot_name: "ACS Depot 2")
    other = base_world(name: "ACS Other", cash_name: "ACS Other Cash", depot_name: "ACS Other")
    security = create_security!(name: "ACS Co", ticker: "ACS", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -50))
    delivery!(world, security, "inbound_delivery", Date.add(today, -45), "10", "50")
    delivery!(world, security, "outbound_delivery", Date.add(today, -40), "4", nil)
    transfer!(world, world.depot, second.depot, security, "6", Date.add(today, -35))
    buy!(other, security, quantity: "3", price: "40", date: Date.add(today, -30))
    sell!(world, security, quantity: "2", price: "90", date: Date.add(today, -25))
    buy!(world, security, quantity: "1", price: "1", date: Date.add(today, 3))

    series = Ledger.average_cost_series(security.id)
    last = List.last(series)

    # 20 held at 75 → 4 out (16 at 75) → 6 to depot 2 → 3 at 40 elsewhere
    # → 2 sold from depot 1 (8 at 75): (8 × 75 + 6 × 75 + 3 × 40) / 17.
    assert last.date == Date.add(today, -25)
    assert Decimal.equal?(last.quantity, dec("17"))
    assert Decimal.equal?(last.cost_basis, dec("1170"))
    assert Decimal.equal?(last.avg_cost, holdings_average(security))
    assert Decimal.equal?(last.avg_cost, Decimal.div(dec("1170"), dec("17")))

    assert Enum.map(series, & &1.date) ==
             Enum.map([-50, -45, -40, -35, -30, -25], &Date.add(today, &1))

    assert Decimal.equal?(Enum.at(series, 1).avg_cost, dec("75"))
  end

  # Acceptance criteria:
  # - A position sold out has no average cost: the day it closes answers
  #   `nil`, and a later buy starts again at its own price.
  # - A split scales the lot and keeps its cost: the average divides.
  test "a closed position answers no average, and a split divides it" do
    world = base_world(name: "ACS Close", cash_name: "ACS C Cash", depot_name: "ACS C Depot")
    security = create_security!(name: "ACS Close Co", ticker: "ACC", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))
    sell!(world, security, quantity: "10", price: "90", date: Date.add(today, -30))
    buy!(world, security, quantity: "10", price: "70", date: Date.add(today, -20))

    {:ok, _} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: Date.add(today, -10),
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    assert [
             %{avg_cost: first},
             %{avg_cost: nil, quantity: closed},
             %{avg_cost: reopened},
             %{avg_cost: split, quantity: twenty}
           ] = Ledger.average_cost_series(security.id)

    assert Decimal.equal?(first, dec("100"))
    assert Decimal.equal?(closed, 0)
    assert Decimal.equal?(reopened, dec("70"))
    assert Decimal.equal?(split, dec("35"))
    assert Decimal.equal?(twenty, dec("20"))
    assert Decimal.equal?(split, holdings_average(security))
  end
end
