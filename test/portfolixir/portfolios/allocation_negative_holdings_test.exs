defmodule Portfolixir.Portfolios.AllocationNegativeHoldingsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 0, create_security!: 1, buy!: 3, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets

  # User story (#570):
  # As a local portfolio maintainer,
  # I want negative-quantity positions to stay visible in the allocation
  # instead of silently hiding the unassigned bucket,
  # so that import debris from unmodeled corporate actions never blends in
  # (or worse, makes healthy unassigned positions disappear with it).
  #
  # Acceptance criteria:
  # - An unassigned pot with a NEGATIVE total value is still reported, with
  #   its positions (previously it was dropped entirely, hiding the healthy
  #   positions grouped with the debris).
  # - The negative position keeps its negative quantity in the entry.
  test "reports the unassigned bucket even when debris makes its value negative" do
    world = base_world()

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    healthy = create_security!(name: "World ETF", ticker: "WLD", asset_class: "etf")
    doomed = create_security!(name: "Doomed Co.", ticker: "DOOM", asset_class: "equity")

    buy!(world, healthy, quantity: "8", price: "100")
    put_quote!(healthy, ~D[2026-06-01], "110")

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: doomed.id,
        type: "outbound_delivery",
        date: ~D[2026-02-02],
        quantity: "500",
        currency_code: "EUR"
      })

    put_quote!(doomed, ~D[2026-06-01], "10")

    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, classification.id, [])

    assert %{positions: positions} = allocation.unassigned
    # 880 + (−500 × 10) = −4120.
    assert Decimal.equal?(allocation.unassigned.market_value, Decimal.new("-4120"))

    doomed_entry = Enum.find(positions, &(&1.security_id == doomed.id))
    assert Decimal.equal?(doomed_entry.quantity, Decimal.new("-500"))

    healthy_entry = Enum.find(positions, &(&1.security_id == healthy.id))
    assert Decimal.equal?(healthy_entry.quantity, Decimal.new("8"))
  end

  # Review fix (#570 edge): debris that nets the pot to EXACTLY zero must not
  # hide it either — the boundary of the same failure mode.
  test "reports the unassigned bucket when debris nets its value to exactly zero" do
    world = base_world()

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    healthy = create_security!(name: "World ETF", ticker: "WLD", asset_class: "etf")
    doomed = create_security!(name: "Doomed Co.", ticker: "DOOM", asset_class: "equity")

    buy!(world, healthy, quantity: "8", price: "100")
    put_quote!(healthy, ~D[2026-06-01], "110")

    # −88 × 10 = −880 exactly cancels the healthy 8 × 110 = 880.
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: doomed.id,
        type: "outbound_delivery",
        date: ~D[2026-02-02],
        quantity: "88",
        currency_code: "EUR"
      })

    put_quote!(doomed, ~D[2026-06-01], "10")

    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, classification.id, [])

    assert %{positions: positions} = allocation.unassigned
    assert Decimal.equal?(allocation.unassigned.market_value, Decimal.new("0"))
    assert Enum.find(positions, &(&1.security_id == doomed.id))
    assert Enum.find(positions, &(&1.security_id == healthy.id))
  end

  # User story:
  # As the operator reading an allocation that holds import debris,
  # I want a category without a target to keep its row whatever its value,
  # so that a healthy holding does not vanish with the oversold one beside it
  # and the rows add up to the total.
  #
  # Acceptance criteria:
  # - A category without a target whose value is negative, or exactly zero,
  #   through an oversold holding is listed with all its positions, and so are
  #   the categories above it.
  # - Without a target it carries no drift, with a plan of the tree or without.
  # - A category that holds nothing stays out, a security whose depots net to
  #   no shares included.
  describe "a category without a target keeps its row while it holds something" do
    for {net, oversold, value} <- [{"negative", "30", "-700"}, {"exactly zero", "12.5", "0"}] do
      test "at a value that is #{net}" do
        world = base_world()
        %{healthy: healthy, doomed: doomed} = equity_with_debris!(world, unquote(oversold))
        fund = create_security!(name: "World ETF", ticker: "WLD", asset_class: "etf")
        buy!(world, fund, quantity: "4", price: "100")
        put_quote!(fund, ~D[2026-06-01], "100")

        {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, asset_classes().id, [])

        value = Decimal.new(unquote(value))
        equity = row(allocation, "Equity")
        assert equity, "Equity is missing from #{inspect(names(allocation))}"
        assert Decimal.equal?(equity.market_value, value)
        assert Decimal.equal?(equity.own_market_value, value)
        assert Enum.map(equity.positions, & &1.security_id) == [healthy.id, doomed.id]
        assert Decimal.equal?(hd(equity.positions).market_value, Decimal.new("500"))
        refute equity.has_target
        assert equity.drift_weight == nil

        # Every held asset class is a row, no other one is, and the rows add
        # up to the total: nothing is unassigned and no cash counts.
        assert Enum.sort(names(allocation)) == ["ETF", "Equity"]
        assert allocation.unassigned == nil
        assert Decimal.equal?(allocation.total_value, Decimal.add(value, Decimal.new("400")))
      end
    end

    test "below an ancestor, beside a category with a target" do
      world = base_world()
      %{healthy: healthy, doomed: doomed} = equity_with_debris!(world, "30")
      fund = create_security!(name: "World ETF", ticker: "WLD", asset_class: "etf")
      buy!(world, fund, quantity: "20", price: "100")
      put_quote!(fund, ~D[2026-06-01], "100")

      {:ok, tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})
      core = category!(tree, "Core")
      satellites = category!(tree, "Satellites")
      single_names = category!(tree, "Single names", satellites)
      category!(tree, "Bonds")
      assign!(fund, tree, core)
      assign!(healthy, tree, single_names)
      assign!(doomed, tree, single_names)

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
          %{category_id: core.id, target_weight: "1"}
        ])

      {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, tree.id, [])

      assert names(allocation) == ["Core", "Satellites", "Single names"]

      for name <- ["Satellites", "Single names"] do
        assert Decimal.equal?(row(allocation, name).market_value, Decimal.new("-700")), name
        assert row(allocation, name).drift_value == nil, name
      end

      assert row(allocation, "Satellites").positions == []

      for position <- row(allocation, "Single names").positions do
        assert position.drift_value == nil
        assert position.rebalance_quantity == nil
      end
    end

    test "at the price 0 of its only holding" do
      world = base_world()
      worthless = create_security!(name: "Worthless Co.", ticker: "NIL", asset_class: "equity")
      buy!(world, worthless, quantity: "10", price: "50")

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, asset_classes().id,
          prices: %{worthless.id => Decimal.new("0")}
        )

      assert names(allocation) == ["Equity"]
      assert [position] = row(allocation, "Equity").positions
      assert position.security_id == worthless.id
      assert Decimal.equal?(position.quantity, Decimal.new("10"))
    end

    test "but not for a security whose depots net to no shares" do
      world = base_world()

      other =
        add_depot(world.portfolio, depot_name: "Second Depot", cash_name: "Second Cash")

      moved = create_security!(name: "Moved Co.", ticker: "MOVD", asset_class: "equity")
      buy!(world, moved, quantity: "10", price: "50")
      deliver_out!(%{world | depot: other.depot}, moved, "10")
      put_quote!(moved, ~D[2026-06-01], "50")

      {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, asset_classes().id, [])

      assert allocation.categories == []
    end
  end

  # Equity of 10 shares at 50 beside `oversold` shares delivered out of a
  # holding that never had them, at 40.
  defp equity_with_debris!(world, oversold) do
    healthy = create_security!(name: "Sound Co.", ticker: "SND", asset_class: "equity")
    doomed = create_security!(name: "Doomed Co.", ticker: "DOOM", asset_class: "equity")

    buy!(world, healthy, quantity: "10", price: "50")
    put_quote!(healthy, ~D[2026-06-01], "50")
    deliver_out!(world, doomed, oversold)
    put_quote!(doomed, ~D[2026-06-01], "40")

    %{healthy: healthy, doomed: doomed}
  end

  defp deliver_out!(world, security, quantity) do
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: security.id,
        type: "outbound_delivery",
        date: ~D[2026-02-02],
        quantity: quantity,
        currency_code: "EUR"
      })
  end

  defp asset_classes do
    Classifications.ensure_builtins()
    Classifications.get_classification_by_key("asset_class")
  end

  defp category!(tree, name, parent \\ nil) do
    {:ok, category} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: name,
        parent_id: parent && parent.id
      })

    category
  end

  defp assign!(security, tree, category) do
    {:ok, _} =
      Classifications.assign_security(Actor.owner_ui(), security.id, tree.id, category.id)
  end

  defp names(allocation), do: Enum.map(allocation.categories, & &1.name)

  defp row(allocation, name), do: Enum.find(allocation.categories, &(&1.name == name))
end
