defmodule Portfolixir.Ledger.AverageCostSeriesTest do
  # S35 F1 (#1515, R-009; ADR-0028 §3 and its note of 2026-12-04): the
  # security chart's cost-basis line is the Ledger's own series, folded by
  # the moving-average fold the holdings read states, over every depot and
  # every kind, cut at today. The data is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book!: 3,
      book_cash!: 5,
      buy!: 3,
      create_security!: 1,
      delivery!: 5,
      delivery!: 6,
      security_transfer!: 6,
      sell!: 3,
      split!: 3
    ]

  alias Portfolixir.Ledger

  defp dec(value), do: Decimal.new(value)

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
    delivery!(world, "inbound_delivery", security, "10", Date.add(today, -45), price: "50")
    delivery!(world, "outbound_delivery", security, "4", Date.add(today, -40))
    security_transfer!(world, world.depot, second.depot, security, "6", Date.add(today, -35))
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
  #   `nil`, a dividend paid afterwards does too, and a later buy starts again
  #   at its own price.
  # - A split scales the lot and keeps its cost: the average divides.
  test "a closed position answers no average, and a split divides it" do
    world = base_world(name: "ACS Close", cash_name: "ACS C Cash", depot_name: "ACS C Depot")
    security = create_security!(name: "ACS Close Co", ticker: "ACC", asset_class: "equity")
    today = Date.utc_today()

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))
    sell!(world, security, quantity: "10", price: "90", date: Date.add(today, -30))

    book_cash!(world, "dividend", "5.00", Date.add(today, -25),
      security_id: security.id,
      securities_account_id: world.depot.id
    )

    buy!(world, security, quantity: "10", price: "70", date: Date.add(today, -20))
    split!(security, Date.add(today, -10), {2, 1})

    assert [
             %{avg_cost: first},
             %{avg_cost: nil, quantity: closed},
             %{avg_cost: nil, quantity: paid},
             %{avg_cost: reopened},
             %{avg_cost: split, quantity: twenty}
           ] = Ledger.average_cost_series(security.id)

    assert Decimal.equal?(first, dec("100"))
    assert Decimal.equal?(closed, 0)
    assert Decimal.equal?(paid, 0)
    assert Decimal.equal?(reopened, dec("70"))
    assert Decimal.equal?(split, dec("35"))
    assert Decimal.equal?(twenty, dec("20"))
    assert Decimal.equal?(split, holdings_average(security))
  end

  # User story:
  # As the operator whose security is held in two portfolios,
  # I want its split counted once, though each portfolio books a row of it,
  # so that the average after a 10:1 split is a tenth and not a hundredth.
  #
  # Acceptance criteria:
  # - 10 at 100 in each of two portfolios, split 10:1: 200 units at 10.
  test "a split booked in two portfolios divides the average once" do
    first = base_world(name: "ACS Split A", cash_name: "ACS A Cash", depot_name: "ACS A Depot")
    second = base_world(name: "ACS Split B", cash_name: "ACS B Cash", depot_name: "ACS B Depot")
    security = create_security!(name: "ACS Split Co", ticker: "ACP", asset_class: "equity")
    today = Date.utc_today()

    for world <- [first, second],
        do: buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))

    assert [_row, _other_portfolios_row] = split!(security, Date.add(today, -10), {10, 1})

    assert [bought, split] = Ledger.average_cost_series(security.id)
    assert_decimal(bought.avg_cost, "100")
    assert_decimal(split.avg_cost, "10")
    assert_decimal(split.quantity, "200")
  end

  # User story (ADR-0033):
  # As the operator who bought a security in US dollars from a euro account,
  # I want its average cost stated in dollars, or not at all,
  # so that a euro figure never stands beside dollar prices.
  #
  # Acceptance criteria:
  # - Booked at 80.00 EUR with 1,000.00 USD for the 10 units: 100 USD each.
  # - Booked at 80.00 EUR and nothing that says the dollars: held, and no
  #   cost.
  test "a buy booked in another currency counts at its price in the security's, or not at all" do
    world = base_world(name: "ACS Dollar", cash_name: "ACS D Cash", depot_name: "ACS D Depot")
    date = Date.add(Date.utc_today(), -20)

    booked = fn name, legs ->
      security = create_security!(name: name, ticker: nil, currency: "USD")

      book!(
        world,
        "buy",
        Map.merge(
          %{
            securities_account_id: world.depot.id,
            cash_account_id: world.cash.id,
            security_id: security.id,
            date: date,
            quantity: "10",
            price: "80.00"
          },
          legs
        )
      )

      assert [%{date: ^date} = point] = Ledger.average_cost_series(security.id)
      point
    end

    known =
      booked.("ACS Known Co", %{
        security_amount: "1000.00",
        settlement_amount: "800.00",
        settlement_fx_rate: "0.80"
      })

    assert_decimal(known.avg_cost, "100")
    assert_decimal(known.cost_basis, "1000")

    unknown = booked.("ACS Unknown Co", %{})
    assert_decimal(unknown.quantity, "10")
    assert {unknown.cost_basis, unknown.avg_cost} == {nil, nil}
  end
end
