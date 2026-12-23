defmodule Portfolixir.Ledger.HeldSecuritiesTest do
  # The one "is it held?" predicate (#839; ADR-0036, risk tier). Three
  # surfaces used to carry their own copy, the securities list's filter, the
  # research log's unreviewed positions and the events' `held_only`, and two of
  # them counted only buys and sales. Each is read here against one ledger, so
  # a copy that drifts from the projection turns this file red.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      delivery!: 5,
      security_transfer!: 6,
      sell!: 3,
      split!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Ledger.HeldSecurities
  alias Portfolixir.Ledger.Positions
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction

  # A security of each shape the predicate must tell apart, all in one ledger.
  defp ledger! do
    world = base_world(name: "Held World", cash_name: "Held Cash", depot_name: "Held Depot A")
    second = add_depot(world.portfolio, cash_name: "Held Cash B", depot_name: "Held Depot B")

    [delivered, moved, emptied, bought, never, sold_out, half_sold] =
      for name <- ~w(Delivered Moved Emptied Bought Never SoldOut HalfSold),
          do: create_security!(name: "#{name} Co", ticker: nil)

    day = ~D[2026-01-05]

    for security <- [delivered, moved, emptied],
        do: delivery!(world, "inbound_delivery", security, "5", day)

    security_transfer!(world, world.depot, second.depot, moved, "5", day)
    delivery!(world, "outbound_delivery", emptied, "5", day)
    buy!(world, bought, date: day)

    # 10 split into 20: the sums of the rows say -10 and 0.
    for {security, sold} <- [{sold_out, "20"}, {half_sold, "10"}] do
      buy!(world, security, quantity: "10", date: day)
      split!(security, ~D[2026-02-01], {2, 1})
      sell!(world, security, quantity: sold, price: "50", date: ~D[2026-03-01])
    end

    %{held: ids([delivered, moved, bought, half_sold]), not_held: ids([emptied, never, sold_out])}
  end

  defp ids(securities), do: securities |> Enum.map(& &1.id) |> Enum.sort()

  test "each kind moves a security's quantity by the sign the projection gives it" do
    signs = %{"buy" => 1, "inbound_delivery" => 1, "sell" => -1, "outbound_delivery" => -1}

    # A transfer between own depots nets to zero for the security, a split
    # scales rather than adds, the cash kinds move no shares.
    for kind <- Transaction.kinds() do
      assert {kind, Projection.security_quantity_sign(kind)} == {kind, Map.get(signs, kind, 0)}
    end
  end

  # User story (#839; ADR-0048 §2; ADR-0028 §3):
  # As the operator whose depot was transferred in rather than bought,
  # I want every surface that asks "is it held?" to mean what the ledger means
  # by it,
  # so that a position delivered in, moved or split is never reported as one I
  # do not own.
  #
  # Acceptance criteria:
  # - Held is what the positions fold leaves a quantity of, over all depots:
  #   delivered in, moved between own depots, and what is left after a split
  #   and a sale in the new units; not what was delivered out or sold in full.
  # - The securities list's filter, the unreviewed positions and the events'
  #   `held_only` answer the same.
  test "every surface that asks 'is it held?' answers what the positions leave" do
    %{held: held, not_held: not_held} = ledger!()

    left =
      for {{_depot, security_id}, _quantity} <- Positions.calculate(Repo.all(Transaction)),
          do: security_id

    assert Enum.sort(left) == held
    assert Enum.sort(HeldSecurities.held_ids()) == held

    assert ids(Catalog.list_securities(holding_status: :held)) == held
    assert ids(Catalog.list_securities(holding_status: :not_held)) == not_held

    today = ~D[2026-09-20]
    unreviewed = Knowledge.unreviewed_positions(today: today)
    assert unreviewed |> Enum.map(& &1.security) |> ids() == held
    assert Enum.sort(Events.held_security_ids()) == held

    for id <- held ++ not_held do
      {:ok, _event} =
        Events.create_event(Actor.owner_ui(), %{
          security_id: id,
          kind: "earnings",
          date: ~D[2026-09-25],
          timing: "exact",
          source_quality: "primary"
        })
    end

    upcoming = Events.upcoming(days: 7, today: today, held_only: true)
    assert upcoming |> Enum.map(& &1.security_id) |> Enum.sort() == held
  end

  # User story (FR-59, ADR-0061 §2, Sprint 30 plan T1):
  # As the tops and flops ranking what a view holds at a window's end,
  # I want the securities a scope holds on a given day,
  # so that a security sold after that day is still held on it and one sold
  # before it is not, whatever today holds.
  #
  # Acceptance criteria:
  # - The bookings dated on or before the day count; a view counts only the
  #   positions in its depots, `nil` every depot.
  # - A security is held when its summed quantity is positive: a sold-out or
  #   oversold position is not, nor one the view sold out while a depot
  #   outside it still holds the security.
  # - A split scales the quantity before it.
  # - A view that does not exist is refused.
  test "what a scope holds on a day: dated, positive, a view or everything" do
    world = base_world(name: "Dated World", cash_name: "Dated Cash", depot_name: "Dated Depot")
    second = add_depot(world.portfolio, cash_name: "Other Cash", depot_name: "Other Depot")
    view = view_over!([world.depot], [])

    [kept, sold, oversold, split, away] =
      for name <- ["Kept", "Sold Later", "Oversold", "Split Later", "Elsewhere"],
          do: create_security!(name: "#{name} Fund", ticker: nil)

    bought = ~D[2026-11-02]
    for security <- [kept, oversold], do: buy!(world, security, quantity: "1", date: bought)
    for security <- [sold, split], do: buy!(world, security, quantity: "2", date: bought)
    buy!(Map.merge(world, second), away, quantity: "1", date: bought)
    buy!(Map.merge(world, second), split, quantity: "1", date: ~D[2026-11-06])
    sell!(world, oversold, quantity: "3", date: ~D[2026-11-04])
    split!(split, ~D[2026-11-05], {2, 1})
    sell!(world, split, quantity: "4", date: ~D[2026-11-08])
    sell!(world, sold, quantity: "2", date: ~D[2026-11-10])

    rows = [
      {"the view before a booking", view.id, ~D[2026-11-01], []},
      {"the view on the day of the buys", view.id, bought, [kept, sold, oversold, split]},
      {"the view after the split", view.id, ~D[2026-11-07], [kept, sold, split]},
      {"the view once the split is sold", view.id, ~D[2026-11-09], [kept, sold]},
      {"the view at the end", view.id, ~D[2026-11-12], [kept]},
      {"everything", nil, ~D[2026-11-09], [kept, sold, split, away]}
    ]

    for {name, scope, day, held} <- rows do
      assert {name, HeldSecurities.in_scope_on(scope, day)} == {name, {:ok, ids(held)}}
    end

    assert {:error, :view_not_found} = HeldSecurities.in_scope_on(9_999_999, ~D[2026-11-09])
  end

  # User story (ADR-0004, amendment of 2026-12-03, point 1; ADR-0028 §3):
  # As the operator whose sale carries a date ahead,
  # I want a security that was split held until the day of that sale, as one
  # that never split is,
  # so that neither the securities list nor a review drops it too early.
  test "a split security sold in full from tomorrow on is still held today" do
    world = base_world(name: "Sale Ahead")
    security = create_security!(name: "Sold Tomorrow Co", ticker: nil)
    ahead = &Date.add(Clock.today(), &1)

    buy!(world, security, quantity: "10", date: ahead.(-30))
    split!(security, ahead.(-7), {2, 1})
    sell!(world, security, quantity: "20", price: "50", date: ahead.(1))

    assert HeldSecurities.held_ids() == [security.id]
    assert ids(Catalog.list_securities(holding_status: :held)) == [security.id]
  end
end
