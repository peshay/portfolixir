defmodule Portfolixir.Portfolios.AllocationTest do
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest).
  use Portfolixir.DataCase, async: true, group: :builtin_classifications

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, base_world: 1, create_security!: 1, buy!: 3, deposit!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets

  # User story:
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want one call that breaks my live valuation down by strategy category and
  # compares it to my stored target weights,
  # so that my weekly SOLL/IST check and the drift per category come from a
  # single response instead of joining holdings, classifications and targets.
  #
  # Acceptance criteria:
  # - Each category reports its market value and actual weight (share of total).
  # - Each category reports its stored target weight and the drift
  #   (actual - target: positive = overweight, ADR-0023), both as a weight and
  #   restated in the base currency.
  # - A category with a target but no holdings still appears (drift = -target).
  # - Securities held but unassigned in the tree are summed into `unassigned`.
  # - A parent category rolls up the value of its whole subtree: a position
  #   assigned to a child counts toward the child AND every ancestor, so a
  #   parent with a target is compared against its children's sum (not 0%).
  # - Rows come back in tree order (parent before children) tagged with depth,
  #   and each carries its own (direct) value next to the rolled-up value.

  defp setup_world do
    world = base_world()

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, core} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    {:ok, satellite} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Satellite"
      })

    {:ok, defensive} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Defensive"
      })

    Map.merge(world, %{
      classification: classification,
      core: core,
      satellite: satellite,
      defensive: defensive
    })
  end

  defp equity!(name, ticker),
    do: create_security!(name: name, ticker: ticker, asset_class: "equity")

  defp buy!(world, security, qty, price), do: buy!(world, security, quantity: qty, price: price)

  defp fetch_category(allocation, category_id) do
    Enum.find(allocation.categories, &(&1.category_id == category_id))
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the allocation to optionally scope to a view, while no view stays my
  # whole steering basis, so that I can read SOLL/IST for a slice of my wealth
  # (#444). Excluding a bucket from a view carves it out of the steering basis
  # (ADR-0018; replaces the retired exclude flag, ADR-0013).
  test "a view scopes the allocation steering basis; the default is identical" do
    world = setup_world()
    sec_a = equity!("Sec A", "SECA")
    sec_b = equity!("Sec B", "SECB")
    buy!(world, sec_a, "10", "10")
    buy!(world, sec_b, "10", "10")
    prices = %{sec_a.id => Decimal.new("10"), sec_b.id => Decimal.new("10")}

    {:ok, bucket} =
      Buckets.create_bucket(Actor.owner_ui(), %{
        name: "OnlyA #{System.unique_integer([:positive])}"
      })

    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "ViewA", include_all: false})
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [bucket.id], [])
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, sec_a, [bucket.id])

    {:ok, full} =
      Allocation.for_portfolio(world.portfolio.id, world.classification.id, prices: prices)

    {:ok, scoped} =
      Allocation.for_portfolio(world.portfolio.id, world.classification.id,
        prices: prices,
        view: view.id
      )

    assert Decimal.equal?(full.total_value, Decimal.new("200"))
    assert Decimal.equal?(scoped.total_value, Decimal.new("100"))
  end

  test "breaks the valuation down by category and reports drift against targets" do
    world = setup_world()

    %{classification: classification, core: core, satellite: satellite, defensive: defensive} =
      world

    core_security = equity!("Core Equity", "CORE")
    satellite_security = equity!("Satellite Equity", "SAT")
    unassigned_security = equity!("Loose Equity", "LOOSE")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        core_security.id,
        classification.id,
        core.id
      )

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        satellite_security.id,
        classification.id,
        satellite.id
      )

    # Fund the cash account so the buys leave it at zero: counting cash is 0, so
    # the basis here is securities only (the cash-in-basis case is covered by the
    # dedicated test below). See issue #335.
    deposit!(world, "1500", ~D[2026-01-01])

    buy!(world, core_security, "10", "80")
    buy!(world, satellite_security, "10", "40")
    buy!(world, unassigned_security, "5", "60")

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.6"},
        %{"category_id" => satellite.id, "target_weight" => "0.3"},
        %{"category_id" => defensive.id, "target_weight" => "0.1"}
      ])

    prices = %{
      core_security.id => Decimal.new("80"),
      satellite_security.id => Decimal.new("40"),
      unassigned_security.id => Decimal.new("60")
    }

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

    # Total of the valued positions: 800 + 400 + 300.
    assert Decimal.equal?(allocation.total_value, Decimal.new("1500"))
    assert allocation.classification_name == "Strategy"

    core_row = fetch_category(allocation, core.id)
    assert Decimal.equal?(core_row.market_value, Decimal.new("800"))
    assert Decimal.equal?(Decimal.round(core_row.actual_weight, 4), Decimal.new("0.5333"))
    assert Decimal.equal?(core_row.target_weight, Decimal.new("0.6"))
    # actual - target = 0.5333... - 0.6 (ADR-0023); restated: -100 EUR, i.e.
    # underweight by 100 EUR (negative = buy to reach target).
    assert Decimal.equal?(Decimal.round(core_row.drift_value, 2), Decimal.new("-100"))

    satellite_row = fetch_category(allocation, satellite.id)
    assert Decimal.equal?(satellite_row.market_value, Decimal.new("400"))
    assert Decimal.equal?(Decimal.round(satellite_row.drift_value, 2), Decimal.new("-50"))

    # Defensive has a target but no holdings: it still appears, fully under target.
    defensive_row = fetch_category(allocation, defensive.id)
    assert Decimal.equal?(defensive_row.market_value, Decimal.new("0"))
    assert Decimal.equal?(defensive_row.target_weight, Decimal.new("0.1"))
    assert Decimal.equal?(Decimal.round(defensive_row.drift_value, 2), Decimal.new("-150"))

    # The loose security is summed into the unassigned bucket, with its
    # per-position breakdown attached.
    assert Decimal.equal?(allocation.unassigned.market_value, Decimal.new("300"))
    assert [%{security_name: "Loose Equity"}] = allocation.unassigned.positions

    assert Decimal.equal?(
             Decimal.round(allocation.unassigned.actual_weight, 4),
             Decimal.new("0.2")
           )
  end

  test "rolls subcategory values up into their parent and tags depth" do
    world = setup_world()
    %{classification: classification, core: growth, satellite: sibling} = world

    # Growth (target 50%) is a parent with two children; nothing is assigned to
    # Growth directly, only to its children — its IST must be their sum, not 0%.
    {:ok, tech} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Tech",
        parent_id: growth.id
      })

    {:ok, emerging} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Emerging",
        parent_id: growth.id
      })

    tech_security = equity!("Tech Co.", "TECH")
    emerging_security = equity!("Emerging Co.", "EMRG")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        tech_security.id,
        classification.id,
        tech.id
      )

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        emerging_security.id,
        classification.id,
        emerging.id
      )

    # Fund the cash account so the buys leave it at zero (basis = securities).
    deposit!(world, "1000", ~D[2026-01-01])

    buy!(world, tech_security, "10", "60")
    buy!(world, emerging_security, "10", "40")

    # Completed to a full plan (Σ = 1.0) so this stays a FULL-ALLOCATION
    # fixture: ADR-0040 renormalises drift only where a plan is short, and
    # this test is about the subcategory roll-up and depth tagging, not about the remainder.
    # The sibling category holds nothing, so every figure asserted below is
    # unchanged -- which is the point: a full plan is untouched.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
        %{"category_id" => growth.id, "target_weight" => "0.5"},
        %{"category_id" => sibling.id, "target_weight" => "0.5"}
      ])

    prices = %{
      tech_security.id => Decimal.new("60"),
      emerging_security.id => Decimal.new("40")
    }

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

    # Total: 600 + 400 = 1000.
    assert Decimal.equal?(allocation.total_value, Decimal.new("1000"))

    growth_row = fetch_category(allocation, growth.id)
    # Rolled-up: 600 + 400 = 1000 -> 100% IST, even though nothing is assigned
    # to Growth directly (own value 0).
    assert growth_row.depth == 0
    assert Decimal.equal?(growth_row.own_market_value, Decimal.new("0"))
    assert Decimal.equal?(growth_row.market_value, Decimal.new("1000"))
    assert Decimal.equal?(growth_row.actual_weight, Decimal.new("1"))
    assert Decimal.equal?(growth_row.target_weight, Decimal.new("0.5"))
    # Over target by 0.5 -> +500 EUR overweight (positive = sell, ADR-0023).
    assert Decimal.equal?(Decimal.round(growth_row.drift_value, 2), Decimal.new("500"))

    tech_row = fetch_category(allocation, tech.id)
    assert tech_row.depth == 1
    assert tech_row.parent_id == growth.id
    assert Decimal.equal?(tech_row.own_market_value, Decimal.new("600"))
    assert Decimal.equal?(tech_row.market_value, Decimal.new("600"))
    assert Decimal.equal?(tech_row.actual_weight, Decimal.new("0.6"))

    # The per-position breakdown behind a category's own value (sunburst ring).
    assert [tech_position] = tech_row.positions
    assert tech_position.security_name == "Tech Co."
    assert Decimal.equal?(tech_position.market_value, Decimal.new("600"))
    assert Decimal.equal?(tech_position.weight, Decimal.new("0.6"))
    assert fetch_category(allocation, growth.id).positions == []

    # Tree order: the parent comes before its children.
    ids = Enum.map(allocation.categories, & &1.category_id)

    assert Enum.find_index(ids, &(&1 == growth.id)) <
             Enum.find_index(ids, &(&1 == tech.id))
  end

  # User story:
  # As a local portfolio maintainer rebalancing against my plan (ADR-0023),
  # I want a category's member securities to carry their share of the category
  # drift and an indicative buy/sell quantity at the valuation's price,
  # so that I can read what a corrective trade would look like — without the
  # app ever creating, storing, or transmitting an order.
  #
  # Acceptance criteria:
  # - Each category position carries its `quantity` and, when the view has a
  #   plan, `drift_value` (its proportional share of the category's drift,
  #   weighted by market value within the rolled-up subtree value) and
  #   `rebalance_quantity` (that share at the position's implied base-currency
  #   unit price, i.e. drift_value × quantity / rolled value).
  # - Positive values mean sell (overweight), negative mean buy (underweight).
  # - Without a plan, and for `unassigned` positions, both fields are nil.
  # - Values keep full precision (ADR-0016); rounding happens at display.
  test "positions carry their drift share and an indicative rebalance quantity" do
    world = setup_world()
    %{classification: classification, core: core, satellite: satellite} = world

    sec_a = equity!("Alpha ETF", "ALPH")
    sec_b = equity!("Beta ETF", "BETA")
    loose = equity!("Loose Equity", "LOOSE")

    for security <- [sec_a, sec_b] do
      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          security.id,
          classification.id,
          core.id
        )
    end

    # Fund exactly: cash ends at zero, basis = securities 800 + 400 + 300 = 1500.
    deposit!(world, "1500", ~D[2026-01-01])
    buy!(world, sec_a, "10", "80")
    buy!(world, sec_b, "40", "10")
    buy!(world, loose, "5", "60")

    # Completed to a full plan (Σ = 1.0) so this stays a FULL-ALLOCATION
    # fixture: ADR-0040 renormalises drift only where a plan is short, and
    # this test is about the per-position drift share and its indicative quantity, not about the remainder.
    # The sibling category holds nothing, so every figure asserted below is
    # unchanged -- which is the point: a full plan is untouched.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.6"},
        %{"category_id" => satellite.id, "target_weight" => "0.4"}
      ])

    prices = %{
      sec_a.id => Decimal.new("80"),
      sec_b.id => Decimal.new("10"),
      loose.id => Decimal.new("60")
    }

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

    # Core: actual 1200/1500 = 0.8 vs target 0.6 -> drift_value +300 (sell).
    core_row = fetch_category(allocation, core.id)
    assert Decimal.equal?(Decimal.round(core_row.drift_value, 2), Decimal.new("300"))

    # Positions come back largest first: Alpha (800), then Beta (400).
    assert [alpha, beta] = core_row.positions

    # Alpha: share of the drift = 300 × 800/1200 = 200; at the implied unit
    # price of 80 that is an indicative sale of 2.5 units.
    assert alpha.security_name == "Alpha ETF"
    assert Decimal.equal?(alpha.quantity, Decimal.new("10"))
    assert Decimal.equal?(Decimal.round(alpha.drift_value, 2), Decimal.new("200"))
    assert Decimal.equal?(Decimal.round(alpha.rebalance_quantity, 4), Decimal.new("2.5"))

    # Beta: 300 × 400/1200 = 100; at unit price 10 -> sell 10 units.
    assert beta.security_name == "Beta ETF"
    assert Decimal.equal?(beta.quantity, Decimal.new("40"))
    assert Decimal.equal?(Decimal.round(beta.drift_value, 2), Decimal.new("100"))
    assert Decimal.equal?(Decimal.round(beta.rebalance_quantity, 4), Decimal.new("10"))

    # Unassigned positions never carry a drift share or a hint.
    assert [loose_entry] = allocation.unassigned.positions
    assert Decimal.equal?(loose_entry.quantity, Decimal.new("5"))
    assert is_nil(loose_entry.drift_value)
    assert is_nil(loose_entry.rebalance_quantity)
  end

  test "a zero-valued position gets no rebalance quantity (undefined unit price)" do
    world = setup_world()
    %{classification: classification, core: core, satellite: satellite} = world

    held = equity!("Held ETF", "HELD")
    worthless = equity!("Worthless Co", "ZERO")

    for security <- [held, worthless] do
      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          security.id,
          classification.id,
          core.id
        )
    end

    deposit!(world, "1100", ~D[2026-01-01])
    buy!(world, held, "10", "100")
    buy!(world, worthless, "10", "10")

    # Completed to a full plan (Σ = 1.0) so this stays a FULL-ALLOCATION
    # fixture: ADR-0040 renormalises drift only where a plan is short, and
    # this test is about an undefined implied unit price, not about the remainder.
    # The sibling category holds nothing, so every figure asserted below is
    # unchanged -- which is the point: a full plan is untouched.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.5"},
        %{"category_id" => satellite.id, "target_weight" => "0.5"}
      ])

    # The worthless position is valued at 0: its implied unit price is
    # undefined, so no indicative quantity may be derived from it.
    prices = %{held.id => Decimal.new("100"), worthless.id => Decimal.new("0")}

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

    core_row = fetch_category(allocation, core.id)
    zero_entry = Enum.find(core_row.positions, &(&1.security_name == "Worthless Co"))

    assert Decimal.equal?(zero_entry.market_value, Decimal.new("0"))
    # E25 S4, G14 (board 12, zero-value drift): no share of the category's
    # drift either — nil, as for an unassigned position, not a signed zero.
    assert is_nil(zero_entry.drift_value)
    assert is_nil(zero_entry.rebalance_quantity)
  end

  test "positions carry no drift share or hint when the view has no plan" do
    world = setup_world()
    %{classification: classification, core: core} = world

    security = equity!("Solo ETF", "SOLO")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        security.id,
        classification.id,
        core.id
      )

    deposit!(world, "500", ~D[2026-01-01])
    buy!(world, security, "5", "100")

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, classification.id,
        prices: %{security.id => Decimal.new("100")}
      )

    refute allocation.has_plan

    core_row = fetch_category(allocation, core.id)
    assert [entry] = core_row.positions
    assert Decimal.equal?(entry.quantity, Decimal.new("5"))
    assert is_nil(entry.drift_value)
    assert is_nil(entry.rebalance_quantity)
  end

  # User story:
  # As a local portfolio maintainer setting targets at several levels,
  # I want the breakdown to carry advisory consistency figures (sum of a
  # parent's child targets, and the sum of the top-level targets),
  # so that the UI can hint at divergence without enforcing it.
  #
  # Acceptance criteria:
  # - Each row exposes `child_target_sum`: the sum of its direct children's
  #   targets, or nil when no direct child carries a target.
  # - The breakdown exposes `top_level_target_sum`: the sum of the root
  #   categories' targets (zero when none have a target).
  test "exposes advisory child and top-level target sums" do
    world = setup_world()
    %{classification: classification, core: core, satellite: satellite} = world

    {:ok, tech} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Tech",
        parent_id: core.id
      })

    {:ok, emerging} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Emerging",
        parent_id: core.id
      })

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.6"},
        %{"category_id" => satellite.id, "target_weight" => "0.3"},
        %{"category_id" => tech.id, "target_weight" => "0.3"},
        %{"category_id" => emerging.id, "target_weight" => "0.2"}
      ])

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, classification.id, prices: %{})

    core_row = fetch_category(allocation, core.id)
    # Children 0.3 + 0.2 = 0.5 (≠ Core's own 0.6 → the UI flags this).
    assert Decimal.equal?(core_row.child_target_sum, Decimal.new("0.5"))

    # Satellite has no children with targets, so no comparison is offered.
    assert fetch_category(allocation, satellite.id).child_target_sum == nil

    # Top-level sum is Core 0.6 + Satellite 0.3 = 0.9 (≠ 1 → header flags it).
    assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.9"))
  end

  # Rewritten in Sprint 37 A1 (ADR-0040, amendment of 2026-12-05): the sum is
  # 0 only where NO category carries a target. It read "when no root carries
  # a target", the roots-only rule; a root left blank over a targeted child
  # now counts with that child.
  test "returns a zero top-level target sum when no category carries a target" do
    world = setup_world()

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, world.classification.id, prices: %{})

    assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0"))
    assert Decimal.equal?(allocation.unallocated_remainder, Decimal.new("1"))

    {:ok, child} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Under Core",
        parent_id: world.core.id
      })

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{"category_id" => child.id, "target_weight" => "0.7"}
      ])

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, world.classification.id, prices: %{})

    # No root carries a weight of its own, and the plan still sums to 0.7.
    assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.7"))
    assert Decimal.equal?(allocation.unallocated_remainder, Decimal.new("0.3"))
  end

  # User story:
  # As a local portfolio maintainer who steers a cash quote (e.g. ~5%),
  # I want cash tracked inside the same SOLL/IST drift logic as my categories,
  # so that the allocation's 100% basis is securities + counting cash, a "Cash"
  # row reports its actual/target/drift, and the category percentages shrink once
  # cash joins the basis.
  #
  # Acceptance criteria:
  # - The 100% basis = securities (within the active view) + counting cash.
  # - A `cash` row reports actual (counting cash share), target (the portfolio's
  #   cash_target_weight) and drift (actual - target, ADR-0023), restated in
  #   base currency.
  # - Category percentages are shares of the larger basis (they shrink vs. a
  #   securities-only basis).
  # - The Σ header (top_level_target_sum) includes the cash target.
  test "treats counting cash as part of the allocation basis with its own row" do
    world = setup_world()
    %{classification: classification, core: core, satellite: satellite} = world

    core_security = equity!("Core Equity", "CORE")
    satellite_security = equity!("Satellite Equity", "SAT")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        core_security.id,
        classification.id,
        core.id
      )

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        satellite_security.id,
        classification.id,
        satellite.id
      )

    # Securities worth 600 + 320 = 920; deposit 1000 then spend 920 on the buys
    # leaves 80 cash -> 100% basis = securities 920 + cash 80 = 1000.
    deposit!(world, "1000", ~D[2026-01-01])
    buy!(world, core_security, "10", "60")
    buy!(world, satellite_security, "8", "40")

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.6"},
        %{"category_id" => satellite.id, "target_weight" => "0.35"}
      ])

    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.05"))

    prices = %{
      core_security.id => Decimal.new("60"),
      satellite_security.id => Decimal.new("40")
    }

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

    # The 100% basis is securities (920) + counting cash (80) = 1000.
    assert Decimal.equal?(allocation.total_value, Decimal.new("1000"))

    # The cash row: actual 80/1000 = 0.08 (8%), target 0.05 (5%); drift
    # actual - target = +0.03 (cash is 3 pp overweight, ADR-0023), restated as
    # +30 EUR (i.e. reduce cash by 30 to hit the 5% target).
    assert Decimal.equal?(allocation.cash.market_value, Decimal.new("80"))
    assert Decimal.equal?(allocation.cash.actual_weight, Decimal.new("0.08"))
    assert Decimal.equal?(allocation.cash.target_weight, Decimal.new("0.05"))
    assert Decimal.equal?(allocation.cash.drift_weight, Decimal.new("0.03"))
    assert Decimal.equal?(Decimal.round(allocation.cash.drift_value, 2), Decimal.new("30"))

    # Category percentages shrink once cash joins the basis: Core is 600/1000 =
    # 0.60, NOT 600/920 = 0.6522 (the securities-only basis).
    core_row = fetch_category(allocation, core.id)
    assert Decimal.equal?(core_row.market_value, Decimal.new("600"))
    assert Decimal.equal?(core_row.actual_weight, Decimal.new("0.6"))
    refute Decimal.equal?(Decimal.round(core_row.actual_weight, 4), Decimal.new("0.6522"))

    satellite_row = fetch_category(allocation, satellite.id)
    assert Decimal.equal?(satellite_row.market_value, Decimal.new("320"))
    assert Decimal.equal?(satellite_row.actual_weight, Decimal.new("0.32"))

    # The Σ header includes the cash target: 0.6 + 0.35 + 0.05 = 1.0.
    assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("1.0"))
  end

  test "cash row uses a zero target when no cash target is set" do
    world = setup_world()

    deposit!(world, "100", ~D[2026-01-01])

    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, world.classification.id, prices: %{})

    # 100% basis is just the cash (no securities): cash actual is the whole basis.
    assert Decimal.equal?(allocation.cash.market_value, Decimal.new("100"))
    assert Decimal.equal?(allocation.cash.actual_weight, Decimal.new("1"))
    assert Decimal.equal?(allocation.cash.target_weight, Decimal.new("0"))
  end

  test "returns not_found for an unknown classification" do
    world = setup_world()
    assert {:error, :not_found} = Allocation.for_portfolio(world.portfolio.id, 999_999)
  end

  # An unknown portfolio still resolves the (existing) classification, so the
  # cash target lookup falls back to nil rather than raising: there is no stored
  # cash_target_weight to steer when the portfolio does not exist (issue #335).
  test "falls back to a nil cash target for an unknown portfolio id" do
    world = setup_world()

    {:ok, allocation} =
      Allocation.for_portfolio(999_999, world.classification.id, prices: %{})

    # No portfolio, no positions, no cash: the basis is zero and the cash row's
    # target defaults to zero (the nil cash target maps to a 0 weight).
    assert Decimal.equal?(allocation.total_value, Decimal.new("0"))
    assert Decimal.equal?(allocation.cash.target_weight, Decimal.new("0"))
  end

  # User story:
  # As a local portfolio maintainer who steers currency exposure,
  # I want cash attributed to its account's currency bucket in the Currency
  # classification view (EUR cash → EUR, USD cash → USD),
  # so that the drift table and sunburst reflect my true currency exposure
  # including cash — not a separate, currency-less "Cash" lump (issue #407).
  #
  # Acceptance criteria:
  # - In the Currency classification, each cash account's balance is attributed
  #   to its own currency_code bucket (grouped with securities of that currency).
  # - No separate currency-less cash row appears in the Currency view.
  # - The total_value/basis is unchanged: counting cash still enters the 100%.
  # - The asset-class classification keeps cash as its own separate row (#335).
  # - Multi-currency: foreign cash converted to EUR via the hub for the basis.
  describe "currency classification cash attribution (issue #407)" do
    defp setup_currency_world do
      # EUR portfolio with one EUR and one USD cash account plus a EUR depot.
      world = base_world(name: "Currency Portfolio", currency: "EUR")

      {:ok, usd_cash} =
        Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: world.portfolio.id,
          name: "USD Cash",
          currency_code: "USD"
        })

      # Seed the EUR/USD rate so USD cash can be converted (ADR-0007).
      {:ok, _} =
        Portfolixir.Fx.upsert_many([
          %{
            base_currency: "EUR",
            quote_currency: "USD",
            rate: "1.1",
            date: Date.utc_today(),
            source: "manual"
          }
        ])

      Map.put(world, :usd_cash, usd_cash)
    end

    test "EUR cash is attributed to the EUR currency bucket" do
      world = setup_currency_world()
      Classifications.ensure_builtins()
      currency_cl = Classifications.get_classification_by_key("currency")

      # Deposit 100 EUR into the EUR cash account.
      deposit!(world, "100", ~D[2026-01-01])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, currency_cl.id, prices: %{})

      # Basis: no securities, 100 EUR counting cash.
      assert Decimal.equal?(allocation.total_value, Decimal.new("100"))

      # Cash is attributed to currency category, not a separate row.
      assert allocation.cash.distributed == true

      eur_row = Enum.find(allocation.categories, &(&1.name =~ "EUR"))
      assert eur_row != nil
      # EUR cash value (100) attributed to the EUR currency bucket.
      assert Decimal.equal?(eur_row.market_value, Decimal.new("100"))
      assert Decimal.equal?(eur_row.actual_weight, Decimal.new("1"))
    end

    test "USD cash is attributed to the USD currency bucket using base_value" do
      world = setup_currency_world()
      Classifications.ensure_builtins()
      currency_cl = Classifications.get_classification_by_key("currency")

      # Set USD cash balance to 110 USD = 100 EUR at 1 EUR = 1.1 USD.
      {:ok, _} =
        Portfolixir.Ledger.set_cash_balance(
          Portfolixir.Actor.owner_ui(),
          world.usd_cash,
          %{date: ~D[2026-01-01], amount: "110"}
        )

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, currency_cl.id, prices: %{})

      # Basis: 110 USD counting cash = 100 EUR base value.
      assert Decimal.equal?(allocation.total_value, Decimal.new("100"))

      usd_row = Enum.find(allocation.categories, &(&1.name =~ "USD"))
      assert usd_row != nil
      # USD cash at 100 EUR base value attributed to USD bucket.
      assert Decimal.equal?(usd_row.market_value, Decimal.new("100"))
    end

    test "EUR security + EUR cash: both appear in EUR bucket; total unchanged" do
      world = setup_currency_world()
      Classifications.ensure_builtins()
      currency_cl = Classifications.get_classification_by_key("currency")

      eur_security = create_security!(name: "EUR Bond", ticker: "EURBND", currency: "EUR")

      # Deposit 200, buy security for 100, leaving 100 EUR cash.
      deposit!(world, "200", ~D[2026-01-01])
      buy!(world, eur_security, quantity: "2", price: "50")

      prices = %{eur_security.id => Decimal.new("50")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, currency_cl.id, prices: prices)

      # Basis: securities 100 + counting cash 100 = 200.
      assert Decimal.equal?(allocation.total_value, Decimal.new("200"))

      eur_row = Enum.find(allocation.categories, &(&1.name =~ "EUR"))
      # EUR security 100 + EUR cash 100 = 200 in the EUR bucket.
      assert Decimal.equal?(eur_row.market_value, Decimal.new("200"))
      assert Decimal.equal?(eur_row.actual_weight, Decimal.new("1"))
    end

    test "EUR security + USD cash: separate buckets; total unchanged" do
      world = setup_currency_world()
      Classifications.ensure_builtins()
      currency_cl = Classifications.get_classification_by_key("currency")

      eur_security = create_security!(name: "EUR Stock", ticker: "EURST", currency: "EUR")

      # Buy EUR security for 100.
      deposit!(world, "100", ~D[2026-01-01])
      buy!(world, eur_security, quantity: "2", price: "50")

      # USD cash: 110 USD = 100 EUR at 1.1.
      {:ok, _} =
        Portfolixir.Ledger.set_cash_balance(
          Portfolixir.Actor.owner_ui(),
          world.usd_cash,
          %{date: ~D[2026-01-01], amount: "110"}
        )

      prices = %{eur_security.id => Decimal.new("50")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, currency_cl.id, prices: prices)

      # Basis: EUR security 100 + USD counting cash 100 EUR = 200.
      assert Decimal.equal?(allocation.total_value, Decimal.new("200"))

      eur_row = Enum.find(allocation.categories, &(&1.name =~ "EUR"))
      usd_row = Enum.find(allocation.categories, &(&1.name =~ "USD"))

      # EUR bucket: security only (100).
      assert Decimal.equal?(eur_row.market_value, Decimal.new("100"))
      # USD bucket: USD cash only (100 EUR base value).
      assert Decimal.equal?(usd_row.market_value, Decimal.new("100"))

      # No separate cash row.
      assert allocation.cash.distributed == true
    end

    test "asset-class classification keeps cash as its own separate row" do
      world = setup_currency_world()
      Classifications.ensure_builtins()
      asset_cl = Classifications.get_classification_by_key("asset_class")

      deposit!(world, "100", ~D[2026-01-01])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, asset_cl.id, prices: %{})

      # Asset-class view: the separate cash row is present and not distributed.
      refute Map.get(allocation.cash, :distributed, false)
      assert Decimal.equal?(allocation.cash.market_value, Decimal.new("100"))
    end

    test "total_value basis is the same regardless of currency classification" do
      # This pins the invariant: switching from a custom classification to the
      # built-in currency classification must not change the total_value (basis).
      world = setup_currency_world()
      Classifications.ensure_builtins()
      currency_cl = Classifications.get_classification_by_key("currency")

      {:ok, custom_cl} =
        Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Custom"})

      eur_security = create_security!(name: "EUR Fund", ticker: "EURFD", currency: "EUR")

      deposit!(world, "200", ~D[2026-01-01])
      buy!(world, eur_security, quantity: "2", price: "50")

      prices = %{eur_security.id => Decimal.new("50")}

      {:ok, custom_alloc} =
        Allocation.for_portfolio(world.portfolio.id, custom_cl.id, prices: prices)

      {:ok, currency_alloc} =
        Allocation.for_portfolio(world.portfolio.id, currency_cl.id, prices: prices)

      # Both views report the same total basis: security 100 + cash 100 = 200.
      assert Decimal.equal?(custom_alloc.total_value, currency_alloc.total_value)
      assert Decimal.equal?(currency_alloc.total_value, Decimal.new("200"))
    end
  end

  # User story:
  # As a local portfolio maintainer who steers several views with their own
  # 100% plans (ADR-0020),
  # I want the allocation's SOLL side to come from the *active view's* plan for
  # the classification — its category targets, its cash target, its Σ — and
  # nothing from any other view,
  # so that each view reads as one coherent plan and the ghost-row / ~200% Σ bug
  # is gone by construction.
  #
  # Acceptance criteria:
  # - With no view (Gesamt), the SOLL side is identical to today's behaviour.
  # - A named view loads ONLY its own (view, classification) plan: its targets,
  #   its cash target, its top_level_target_sum.
  # - A category that has no in-scope value and no target in the active plan is
  #   not rendered, even when another plan carries a target for it (ghost row).
  # - An active view with no plan for the classification yields an IST-only
  #   result: no targets, no cash target, top_level_target_sum 0, has_plan false.
  # - Two views with different plans over the same classification never produce a
  #   Σ above 100%; each view's Σ is its own plan only.
  describe "view-bound SOLL plans (ADR-0020, #465)" do
    # View names are unique instance-wide, and async test modules write at
    # the same time: a name another module also uses makes one test's insert
    # wait on the other's uncommitted row (#1018, the class of #947). Each
    # view here gets a name of its own.
    defp named_view(name) do
      {:ok, view} =
        Buckets.create_view(Actor.owner_ui(), %{
          name: "#{name} #{System.unique_integer([:positive])}",
          include_all: true
        })

      view
    end

    test "no view passed yields the same SOLL side as the Gesamt plan (view_id NULL)" do
      world = setup_world()
      %{classification: classification, core: core, satellite: satellite} = world

      core_security = equity!("Core Equity", "CORE")

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          core_security.id,
          classification.id,
          core.id
        )

      deposit!(world, "600", ~D[2026-01-01])
      buy!(world, core_security, "10", "60")

      # Write the plan to the Gesamt plan explicitly (view: nil), plus a Gesamt
      # cash target.
      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "target_weight" => "0.7"},
          %{"category_id" => satellite.id, "target_weight" => "0.3"}
        ])

      {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.0"))

      prices = %{core_security.id => Decimal.new("60")}

      {:ok, no_view} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      {:ok, gesamt} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices, view: nil)

      assert no_view.has_plan == true
      assert gesamt.has_plan == true

      assert Decimal.equal?(no_view.top_level_target_sum, gesamt.top_level_target_sum)
      assert Decimal.equal?(no_view.top_level_target_sum, Decimal.new("1.0"))

      no_view_core = fetch_category(no_view, core.id)
      gesamt_core = fetch_category(gesamt, core.id)
      assert Decimal.equal?(no_view_core.target_weight, gesamt_core.target_weight)
      assert Decimal.equal?(no_view_core.target_weight, Decimal.new("0.7"))
      assert Decimal.equal?(no_view_core.drift_value, gesamt_core.drift_value)
      assert Decimal.equal?(no_view.cash.target_weight, gesamt.cash.target_weight)
    end

    test "a named view loads only its own plan's category targets and Σ" do
      world = setup_world()
      %{classification: classification, core: core, satellite: satellite} = world
      view = named_view("Stocks")

      core_security = equity!("Core Equity", "CORE")

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          core_security.id,
          classification.id,
          core.id
        )

      deposit!(world, "600", ~D[2026-01-01])
      buy!(world, core_security, "10", "60")

      # Gesamt plan: Core 0.9 — must NOT bleed into the view's reading.
      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "target_weight" => "0.9"}
        ])

      # The view's own plan: Core 0.6, Satellite 0.4.
      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          classification.id,
          [
            %{"category_id" => core.id, "target_weight" => "0.6"},
            %{"category_id" => satellite.id, "target_weight" => "0.4"}
          ],
          view: view.id
        )

      prices = %{core_security.id => Decimal.new("60")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: prices,
          view: view.id
        )

      assert allocation.has_plan == true

      core_row = fetch_category(allocation, core.id)
      # The view's own target (0.6), NOT the Gesamt 0.9.
      assert Decimal.equal?(core_row.target_weight, Decimal.new("0.6"))

      satellite_row = fetch_category(allocation, satellite.id)
      assert Decimal.equal?(satellite_row.target_weight, Decimal.new("0.4"))

      # Σ over the view's plan only: 0.6 + 0.4 = 1.0 (the Gesamt 0.9 never counts).
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("1.0"))
    end

    test "a named view reads its own cash target, not the Gesamt cash target" do
      world = setup_world()
      %{classification: classification, core: core} = world
      view = named_view("CashView")

      deposit!(world, "100", ~D[2026-01-01])

      # Gesamt cash target 0.20 (portfolio-wide cash plan).
      {:ok, _} =
        Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.20"))

      # The view needs a plan for the classification to be "steered" at all.
      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          classification.id,
          [%{"category_id" => core.id, "target_weight" => "0.5"}],
          view: view.id
        )

      # The view's own cash target 0.05 (portfolio-wide cash plan for this view).
      :ok =
        Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, Decimal.new("0.05"),
          view: view.id
        )

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: %{},
          view: view.id
        )

      # The view's cash target (0.05), not the Gesamt 0.20.
      assert Decimal.equal?(allocation.cash.target_weight, Decimal.new("0.05"))
    end

    test "an active view with no plan yields an IST-only result (no SOLL leakage)" do
      world = setup_world()
      %{classification: classification, core: core} = world
      view = named_view("Empty")

      core_security = equity!("Core Equity", "CORE")

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          core_security.id,
          classification.id,
          core.id
        )

      deposit!(world, "600", ~D[2026-01-01])
      buy!(world, core_security, "10", "60")

      # The Gesamt plan has targets + cash; the view has NO plan -> IST-only.
      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "target_weight" => "0.9"}
        ])

      {:ok, _} =
        Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.25"))

      prices = %{core_security.id => Decimal.new("60")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: prices,
          view: view.id
        )

      # No plan for this view: SOLL side collapses to zero, has_plan is false.
      assert allocation.has_plan == false
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0"))

      core_row = fetch_category(allocation, core.id)
      # The Gesamt 0.9 must NOT leak into the view with no plan.
      assert Decimal.equal?(core_row.target_weight, Decimal.new("0"))

      # The Gesamt cash target (0.25) must NOT leak either.
      assert Decimal.equal?(allocation.cash.target_weight, Decimal.new("0"))

      # The IST side is unchanged: Core still values at 600 (100% of the basis).
      assert Decimal.equal?(allocation.total_value, Decimal.new("600"))
      assert Decimal.equal?(core_row.market_value, Decimal.new("600"))
      assert Decimal.equal?(core_row.actual_weight, Decimal.new("1"))
    end

    test "ghost row: a category targeted only by another plan is not rendered" do
      world = setup_world()
      %{classification: classification, core: core, satellite: satellite} = world
      view = named_view("CoreOnly")

      core_security = equity!("Core Equity", "CORE")

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          core_security.id,
          classification.id,
          core.id
        )

      deposit!(world, "600", ~D[2026-01-01])
      buy!(world, core_security, "10", "60")

      # The GESAMT plan targets Satellite (which has no value). Under the view's
      # plan, Satellite has no target and no value -> it must not render as a
      # ghost row in the view's breakdown.
      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => satellite.id, "target_weight" => "0.5"}
        ])

      # The view's plan only targets Core.
      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          classification.id,
          [%{"category_id" => core.id, "target_weight" => "1.0"}],
          view: view.id
        )

      prices = %{core_security.id => Decimal.new("60")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: prices,
          view: view.id
        )

      # Core renders (value + target); Satellite is absent (no value, no target
      # in the active plan), so no ghost row and no foreign-target leak into Σ.
      assert fetch_category(allocation, core.id) != nil
      assert fetch_category(allocation, satellite.id) == nil
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("1.0"))
    end

    test "two views with their own plans over one classification each Σ to <= 100%" do
      world = setup_world()
      %{classification: classification, core: core, satellite: satellite} = world
      stocks = named_view("Stocks")
      crypto = named_view("Crypto")

      core_security = equity!("Core Equity", "CORE")

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          core_security.id,
          classification.id,
          core.id
        )

      deposit!(world, "600", ~D[2026-01-01])
      buy!(world, core_security, "10", "60")

      # Each view steers the same classification to its own 100%.
      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          classification.id,
          [%{"category_id" => core.id, "target_weight" => "1.0"}],
          view: stocks.id
        )

      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          classification.id,
          [%{"category_id" => satellite.id, "target_weight" => "1.0"}],
          view: crypto.id
        )

      prices = %{core_security.id => Decimal.new("60")}

      {:ok, stocks_alloc} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: prices,
          view: stocks.id
        )

      {:ok, crypto_alloc} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: prices,
          view: crypto.id
        )

      # Each view's Σ is its own coherent 100% — never the ~200% of the old
      # shared-target world.
      assert Decimal.equal?(stocks_alloc.top_level_target_sum, Decimal.new("1.0"))
      assert Decimal.equal?(crypto_alloc.top_level_target_sum, Decimal.new("1.0"))
      assert Decimal.compare(stocks_alloc.top_level_target_sum, Decimal.new("1")) != :gt
      assert Decimal.compare(crypto_alloc.top_level_target_sum, Decimal.new("1")) != :gt
    end
  end

  # User story (#481 slice 2a, ADR-0030 — the owner's own words):
  # As the portfolio owner steering per position,
  # I set SOLL on positions I do not own yet — that is the point of
  # position-level SOLL — and those positions must be visible in the
  # allocation view's plan, not silently dropped because I hold nothing yet.
  #
  # Acceptance criteria (binding display rule):
  # - A position row is shown when it has holdings in scope OR a position SOLL
  #   target > 0 in the active view's plan.
  # - A position with SOLL > 0 and zero holdings shows with IST 0 (weight 0,
  #   value 0) and the full underweight drift — it tells the owner "this needs
  #   buying". Where a price is available the indicative ADR-0023 quantity uses
  #   the latest quote; without a price no quantity is invented (nil).
  # - A position is hidden ONLY when SOLL is 0/absent AND holdings are zero.
  # - The category's SOLL is the EFFECTIVE target (explicit-or-position-sum;
  #   the position sum wins when position rows exist), with `conflict` and
  #   `has_stale` carried through; categories without position rows keep
  #   today's explicit-weight behaviour unchanged.
  # - Target rows come from the active view's plan only (ADR-0020).
  describe "position-level SOLL in the allocation view (ADR-0030 slice 2a, #481)" do
    test "position SOLL: the union row for an unheld target with IST 0 and full underweight drift" do
      world = setup_world()
      %{classification: classification, core: core} = world

      held = equity!("Held ETF", "HELD")
      wanted = equity!("Wanted ETF", "WANT")
      unpriced = equity!("Unpriced Co", "UNPR")

      for security <- [held, wanted, unpriced] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            core.id
          )
      end

      # Fund exactly: cash ends at zero, basis = the held security only (1000).
      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, held, "10", "100")

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "security_id" => held.id, "target_weight" => "0.5"},
          %{"category_id" => core.id, "security_id" => wanted.id, "target_weight" => "0.4"},
          %{"category_id" => core.id, "security_id" => unpriced.id, "target_weight" => "0.1"}
        ])

      # `wanted` has a price but no holdings; `unpriced` has neither.
      prices = %{held.id => Decimal.new("100"), wanted.id => Decimal.new("50")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      core_row = fetch_category(allocation, core.id)

      # The category target is the position sum (0.5 + 0.4 + 0.1 = 1.0).
      assert Decimal.equal?(core_row.target_weight, Decimal.new("1.0"))
      assert core_row.conflict == false
      assert core_row.has_stale == false

      # The union: the held position first (largest value), then the two
      # target-only rows.
      assert [held_entry | rest] = core_row.positions
      assert held_entry.security_name == "Held ETF"
      assert held_entry.held == true
      assert Decimal.equal?(held_entry.target_weight, Decimal.new("0.5"))
      # Its own SOLL drift: actual 1000/1000 = 1 vs 0.5 → +0.5 → +500 EUR,
      # sell 500 / 100 = 5 units at the implied unit price.
      assert Decimal.equal?(held_entry.drift_weight, Decimal.new("0.5"))
      assert Decimal.equal?(Decimal.round(held_entry.drift_value, 2), Decimal.new("500"))
      assert Decimal.equal?(Decimal.round(held_entry.rebalance_quantity, 4), Decimal.new("5"))

      wanted_entry = Enum.find(rest, &(&1.security_name == "Wanted ETF"))
      unpriced_entry = Enum.find(rest, &(&1.security_name == "Unpriced Co"))

      # The unheld target renders with IST 0 (quantity, value, weight all 0)
      # and the full underweight drift: 0 - 0.4 = -0.4 → -400 EUR; at the
      # latest quote (50) that is an indicative buy of 8 units.
      assert wanted_entry.held == false
      assert Decimal.equal?(wanted_entry.quantity, Decimal.new("0"))
      assert Decimal.equal?(wanted_entry.market_value, Decimal.new("0"))
      assert Decimal.equal?(wanted_entry.weight, Decimal.new("0"))
      assert Decimal.equal?(wanted_entry.target_weight, Decimal.new("0.4"))
      assert Decimal.equal?(wanted_entry.drift_weight, Decimal.new("-0.4"))
      assert Decimal.equal?(Decimal.round(wanted_entry.drift_value, 2), Decimal.new("-400"))
      assert Decimal.equal?(Decimal.round(wanted_entry.rebalance_quantity, 4), Decimal.new("-8"))

      # No price -> no indicative quantity is ever invented; the drift still
      # shows (-0.1 → -100 EUR).
      assert unpriced_entry.held == false
      assert Decimal.equal?(unpriced_entry.drift_weight, Decimal.new("-0.1"))
      assert Decimal.equal?(Decimal.round(unpriced_entry.drift_value, 2), Decimal.new("-100"))
      assert is_nil(unpriced_entry.rebalance_quantity)
    end

    test "position SOLL: the hide rule works in both directions" do
      world = setup_world()
      %{classification: classification, core: core, satellite: satellite} = world

      held_plain = equity!("Held Plain", "HPLN")
      held_zero = equity!("Held Zero Target", "HZRO")
      hidden = equity!("Hidden Wish", "HIDN")
      satellite_wish = equity!("Satellite Wish", "SWSH")

      for security <- [held_plain, held_zero, hidden] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            core.id
          )
      end

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          satellite_wish.id,
          classification.id,
          satellite.id
        )

      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, held_plain, "5", "100")
      buy!(world, held_zero, "5", "100")

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "security_id" => held_zero.id, "target_weight" => "0"},
          %{"category_id" => core.id, "security_id" => hidden.id, "target_weight" => "0"},
          %{
            "category_id" => satellite.id,
            "security_id" => satellite_wish.id,
            "target_weight" => "0.2"
          }
        ])

      prices = %{held_plain.id => Decimal.new("100"), held_zero.id => Decimal.new("100")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      core_names = Enum.map(fetch_category(allocation, core.id).positions, & &1.security_name)

      # Shown: holdings in scope (with or without a SOLL target).
      assert "Held Plain" in core_names
      assert "Held Zero Target" in core_names
      # Hidden ONLY when SOLL is 0/absent AND holdings are zero.
      refute "Hidden Wish" in core_names

      # Shown: SOLL > 0 without holdings — even in a category that holds
      # nothing at all (the category is kept for its position target).
      satellite_row = fetch_category(allocation, satellite.id)
      assert satellite_row != nil
      assert Decimal.equal?(satellite_row.target_weight, Decimal.new("0.2"))
      assert [wish] = satellite_row.positions
      assert wish.security_name == "Satellite Wish"
      assert wish.held == false
    end

    test "position SOLL: the category target is the effective roll-up, carrying conflict and stale" do
      world = setup_world()
      %{classification: classification, core: core, satellite: satellite} = world

      held = equity!("Held ETF", "HELD")

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          held.id,
          classification.id,
          core.id
        )

      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, held, "10", "100")

      # Explicit category weight 0.5 AND a position row 0.3: the position sum
      # wins (ADR-0030), the mismatch is surfaced, never silently dropped.
      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "target_weight" => "0.5"},
          %{"category_id" => core.id, "security_id" => held.id, "target_weight" => "0.3"}
        ])

      prices = %{held.id => Decimal.new("100")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      core_row = fetch_category(allocation, core.id)
      assert Decimal.equal?(core_row.target_weight, Decimal.new("0.3"))
      assert core_row.conflict == true
      assert core_row.has_stale == false

      # The drift and the Σ consume the effective value: actual 1 - 0.3 = 0.7
      # → +700 EUR; Σ top level = 0.3, not the explicit 0.5.
      # ADR-0040 (#709): this plan allocates 0.3 and leaves 0.7 deliberately
      # unsteered, so drift is measured against the allocated portion -- core's
      # target renormalises to 0.3/0.3 = 1.0 and its actual is 1.0, giving 0.
      # The old expectation of +0.7 WAS the phantom the ADR removes: it is
      # exactly the unallocated share, reported as overweight on the one
      # category that carries a target. The subject of this test -- the
      # effective target being the position sum rather than the explicit
      # weight -- is asserted above and is unchanged.
      assert Decimal.equal?(core_row.drift_weight, Decimal.new("0"))
      assert Decimal.equal?(Decimal.round(core_row.drift_value, 2), Decimal.new("0"))
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.3"))

      # Reassigning the security elsewhere leaves the row counting where it was
      # filed (auditability) but flags the category as carrying a stale row.
      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          held.id,
          classification.id,
          satellite.id
        )

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      core_row = fetch_category(allocation, core.id)
      assert Decimal.equal?(core_row.target_weight, Decimal.new("0.3"))
      assert core_row.has_stale == true
    end

    test "position SOLL: a category without position rows behaves exactly as before" do
      world = setup_world()
      %{classification: classification, core: core} = world

      sec_a = equity!("Alpha ETF", "ALPH")
      sec_b = equity!("Beta ETF", "BETA")

      for security <- [sec_a, sec_b] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            core.id
          )
      end

      deposit!(world, "1200", ~D[2026-01-01])
      buy!(world, sec_a, "10", "80")
      buy!(world, sec_b, "40", "10")

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "target_weight" => "0.6"}
        ])

      prices = %{sec_a.id => Decimal.new("80"), sec_b.id => Decimal.new("10")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      core_row = fetch_category(allocation, core.id)

      # The explicit category weight steers unchanged; no conflict, no stale.
      assert Decimal.equal?(core_row.target_weight, Decimal.new("0.6"))
      assert core_row.conflict == false
      assert core_row.has_stale == false
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.6"))

      # The positions carry NO position SOLL (nil target/drift weight) and keep
      # the pre-slice category-share drift and hint byte-identical: Core is
      # 1200/1200 = 1 vs 0.6 → +480; Alpha 480 × 800/1200 = 320, sell 4 units.
      assert [alpha, beta] = core_row.positions
      assert is_nil(alpha.target_weight)
      assert is_nil(alpha.drift_weight)
      assert alpha.held == true
      # ADR-0040 (#709): this plan allocates 0.6 and core is the ONLY targeted
      # category, holding the whole basis. Its target therefore renormalises to
      # 0.6/0.6 = 1.0 against an actual of 1.0, so the category drift is zero and
      # every proportional share derived from it is zero too. The old 320 was
      # core's share of a +0.4 drift -- exactly the unallocated remainder,
      # reported as overweight, which is the phantom this ADR removes.
      #
      # A short plan whose single targeted category holds everything is
      # structurally driftless. That is a real consequence of the decision, not
      # an artifact of this fixture, and it is why the proportional-share
      # mechanic is exercised by "positions carry their drift share and an
      # indicative rebalance quantity" instead -- a FULL plan, which this change
      # leaves untouched. The subject of this test (a category with no position
      # rows falls back to its explicit weight) is asserted above.
      assert Decimal.equal?(Decimal.round(alpha.drift_value, 2), Decimal.new("0"))
      assert Decimal.equal?(Decimal.round(alpha.rebalance_quantity, 4), Decimal.new("0"))
      assert is_nil(beta.target_weight)
      assert Decimal.equal?(Decimal.round(beta.drift_value, 2), Decimal.new("0"))
      assert Decimal.equal?(Decimal.round(beta.rebalance_quantity, 4), Decimal.new("0"))
    end

    test "position SOLL: a target in view A's plan does not appear under view B or Gesamt" do
      world = setup_world()
      %{classification: classification, core: core} = world
      view_a = named_view("Plan A")
      view_b = named_view("Plan B")

      held = equity!("Held ETF", "HELD")
      wanted = equity!("Wanted ETF", "WANT")

      for security <- [held, wanted] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            core.id
          )
      end

      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, held, "10", "100")

      # Only view A's plan carries the position SOLL for the unheld security.
      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          classification.id,
          [%{"category_id" => core.id, "security_id" => wanted.id, "target_weight" => "0.4"}],
          view: view_a.id
        )

      # View B carries its own (category-only) plan, so it is not IST-only.
      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          classification.id,
          [%{"category_id" => core.id, "target_weight" => "0.5"}],
          view: view_b.id
        )

      prices = %{held.id => Decimal.new("100"), wanted.id => Decimal.new("50")}

      {:ok, under_a} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: prices,
          view: view_a.id
        )

      {:ok, under_b} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: prices,
          view: view_b.id
        )

      {:ok, gesamt} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      names = fn allocation ->
        Enum.map(fetch_category(allocation, core.id).positions, & &1.security_name)
      end

      assert "Wanted ETF" in names.(under_a)
      refute "Wanted ETF" in names.(under_b)
      refute "Wanted ETF" in names.(gesamt)

      # View A's category target is the position sum; view B keeps its own plan.
      assert Decimal.equal?(fetch_category(under_a, core.id).target_weight, Decimal.new("0.4"))
      assert Decimal.equal?(fetch_category(under_b, core.id).target_weight, Decimal.new("0.5"))
    end
  end

  # User story (#481 slice 2a fix round — review + UAT findings):
  # As the portfolio owner steering per position,
  # I want every rendered position row to carry its SOLL — including a held
  # security that fell out of its category (unassigned) — plus honest markers
  # for stale rows and the price basis of buy hints,
  # so that no SOLL silently steers a Σ without a visible row and no hint is
  # fabricated for a security I already hold.
  describe "position SOLL fix round (#481 slice 2a review + UAT)" do
    # Acceptance criteria (F1):
    # - A held-but-unassigned security with a (stale) SOLL row shows that SOLL
    #   on its unassigned row: target_weight, its own drift, and stale: true.
    test "an unassigned held security's row carries its (stale) position SOLL" do
      world = setup_world()
      %{classification: classification, core: core} = world

      drifted = equity!("Drifted ETF", "DRFT")

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          drifted.id,
          classification.id,
          core.id
        )

      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, drifted, "10", "100")

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "security_id" => drifted.id, "target_weight" => "0.6"}
        ])

      # Unassigning leaves the SOLL row counting under Core (stale), while the
      # held position falls into the unassigned bucket.
      {:ok, _} =
        Classifications.unassign_security(
          Portfolixir.Actor.owner_ui(),
          drifted.id,
          classification.id
        )

      prices = %{drifted.id => Decimal.new("100")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      # The stale row still steers Core's Σ …
      core_row = fetch_category(allocation, core.id)
      assert Decimal.equal?(core_row.target_weight, Decimal.new("0.6"))
      assert core_row.has_stale == true

      # … and the unassigned row now SHOWS that SOLL instead of hiding it:
      # actual 1 vs target 0.6 → +0.4 → +400 EUR, sell 4 units at 100.
      assert [entry] = allocation.unassigned.positions
      assert entry.security_name == "Drifted ETF"
      assert Decimal.equal?(entry.target_weight, Decimal.new("0.6"))
      assert Decimal.equal?(entry.drift_weight, Decimal.new("0.4"))
      assert Decimal.equal?(Decimal.round(entry.drift_value, 2), Decimal.new("400"))
      assert Decimal.equal?(Decimal.round(entry.rebalance_quantity, 4), Decimal.new("4"))
      assert entry.stale == true
    end

    # Acceptance criteria (F2):
    # - "Held" means holdings presence (quantity ≠ 0), not "valued": a held but
    #   unpriceable security is never re-labelled "not held" and never gets a
    #   fabricated latest-quote buy hint.
    # - The unvalued position keeps its existing unvalued surfaces
    #   (unvalued_count); it does not enter the valued category rows.
    test "a held but unpriceable security is not turned into a not-held SOLL row" do
      world = setup_world()
      %{classification: classification, core: core} = world

      held = equity!("Held ETF", "HELD")
      # USD-quoted with no EUR/USD rate: held, but unpriceable in EUR.
      unpriceable = create_security!(name: "Unpriceable Co", ticker: "UNPR", currency: "USD")

      for security <- [held, unpriceable] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            core.id
          )
      end

      deposit!(world, "1100", ~D[2026-01-01])
      buy!(world, held, "10", "100")
      buy!(world, unpriceable, "10", "10")

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "security_id" => held.id, "target_weight" => "0.5"},
          %{"category_id" => core.id, "security_id" => unpriceable.id, "target_weight" => "0.3"}
        ])

      # The USD price override cannot be converted (no rate) → unvalued.
      prices = %{held.id => Decimal.new("100"), unpriceable.id => Decimal.new("10")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert allocation.unvalued_count == 1

      core_row = fetch_category(allocation, core.id)

      # No entry pretends the held security is "not held": no held: false row,
      # no IST-0 row, no fabricated buy hint for it.
      refute Enum.any?(core_row.positions, fn entry ->
               entry.security_id == unpriceable.id and entry.held == false
             end)

      # The unvalued holding stays off the valued rows entirely (existing
      # unvalued surfaces cover it); only the held, valued entry renders.
      assert [held_entry] = core_row.positions
      assert held_entry.security_id == held.id
      assert held_entry.held == true
    end

    # Acceptance criteria (F3):
    # - A held entry whose attached SOLL row is stale carries stale: true, so
    #   the row itself can be marked, not only the category badge.
    test "a reassigned security's held entry carries the stale flag" do
      world = setup_world()
      %{classification: classification, core: core, satellite: satellite} = world

      held = equity!("Held ETF", "HELD")

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          held.id,
          classification.id,
          core.id
        )

      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, held, "10", "100")

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "security_id" => held.id, "target_weight" => "0.5"}
        ])

      # Reassigning the security moves its held row to Satellite while the SOLL
      # row keeps counting under Core (stale).
      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          held.id,
          classification.id,
          satellite.id
        )

      prices = %{held.id => Decimal.new("100")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert fetch_category(allocation, core.id).has_stale == true

      assert [entry] = fetch_category(allocation, satellite.id).positions
      assert entry.security_id == held.id
      assert Decimal.equal?(entry.target_weight, Decimal.new("0.5"))
      assert entry.stale == true

      # A non-stale attached SOLL row keeps stale: false — re-file and check.
      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          held.id,
          classification.id,
          core.id
        )

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert [entry] = fetch_category(allocation, core.id).positions
      assert entry.stale == false
    end

    # Acceptance criteria (F7):
    # - An unheld entry states the quote date its buy hint is priced at
    #   (quote_date), nil when no stored quote exists.
    test "an unheld entry carries the date of the quote its hint is priced at" do
      world = setup_world()
      %{classification: classification, core: core} = world

      held = equity!("Held ETF", "HELD")
      wanted = equity!("Wanted ETF", "WANT")

      for security <- [held, wanted] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            core.id
          )
      end

      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, held, "10", "100")

      # The stored quote history: the hint must be priced at (and name) the
      # LATEST stored quote's date.
      Portfolixir.WorldFixtures.put_quotes!(wanted, [
        {~D[2026-07-01], "40"},
        {~D[2026-07-18], "50"}
      ])

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "security_id" => held.id, "target_weight" => "0.5"},
          %{"category_id" => core.id, "security_id" => wanted.id, "target_weight" => "0.4"}
        ])

      prices = %{held.id => Decimal.new("100")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      core_row = fetch_category(allocation, core.id)
      wanted_entry = Enum.find(core_row.positions, &(&1.security_id == wanted.id))
      held_entry = Enum.find(core_row.positions, &(&1.security_id == held.id))

      # Priced at the 2026-07-18 close (50): drift -0.4 × 1000 = -400 → buy 8.
      assert wanted_entry.quote_date == ~D[2026-07-18]
      # ADR-0040 (#709): the two position targets sum to 0.9, so this plan is
      # short and the unheld target renormalises to the allocated portion --
      # 0.4/0.9 = 0.4444..., i.e. -444.44 EUR, an indicative buy of 8.8889 units
      # at the quote of 50 rather than 8. The subject of this test -- that the
      # hint states the DATE of the quote it was priced at -- is asserted below
      # and is unchanged.
      assert Decimal.equal?(
               Decimal.round(wanted_entry.rebalance_quantity, 4),
               Decimal.new("-8.8889")
             )

      # A held entry prices at the valuation, not a quote-date lookup.
      assert is_nil(held_entry.quote_date)
    end

    # Acceptance criteria (F9, red-team gap):
    # - A USD-quoted unheld target in a EUR-based portfolio converts its hint
    #   price at the stored rate (exact Decimal).
    test "a cross-currency unheld target prices its hint through the stored rate" do
      world = setup_world()
      %{classification: classification, core: core} = world

      held = equity!("Held ETF", "HELD")
      usd_wanted = create_security!(name: "US Wanted", ticker: "USWT", currency: "USD")

      for security <- [held, usd_wanted] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            core.id
          )
      end

      deposit!(world, "600", ~D[2026-01-01])
      buy!(world, held, "10", "60")

      Portfolixir.WorldFixtures.put_quote!(usd_wanted, ~D[2026-07-18], "50")

      # 1 EUR = 1.25 USD → 50 USD = 40 EUR exactly.
      {:ok, _} =
        Portfolixir.Fx.upsert_many([
          %{
            base_currency: "EUR",
            quote_currency: "USD",
            rate: "1.25",
            date: ~D[2026-07-18],
            source: "manual"
          }
        ])

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "security_id" => held.id, "target_weight" => "0.6"},
          %{"category_id" => core.id, "security_id" => usd_wanted.id, "target_weight" => "0.4"}
        ])

      prices = %{held.id => Decimal.new("60")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      core_row = fetch_category(allocation, core.id)
      entry = Enum.find(core_row.positions, &(&1.security_id == usd_wanted.id))

      # Basis 600; drift -0.4 × 600 = -240 EUR; at 40 EUR/unit → buy 6 exactly.
      assert entry.held == false
      assert Decimal.equal?(Decimal.round(entry.drift_value, 2), Decimal.new("-240"))
      assert Decimal.equal?(Decimal.round(entry.rebalance_quantity, 4), Decimal.new("-6"))
      assert entry.quote_date == ~D[2026-07-18]
    end

    # Acceptance criteria (F9, red-team gap):
    # - With a quote but no FX path, no quantity is invented (nil) and the row
    #   still shows with its drift.
    test "a cross-currency unheld target without an FX rate shows without a quantity" do
      world = setup_world()
      %{classification: classification, core: core} = world

      held = equity!("Held ETF", "HELD")
      usd_wanted = create_security!(name: "US Wanted", ticker: "USWT", currency: "USD")

      for security <- [held, usd_wanted] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            core.id
          )
      end

      deposit!(world, "600", ~D[2026-01-01])
      buy!(world, held, "10", "60")

      Portfolixir.WorldFixtures.put_quote!(usd_wanted, ~D[2026-07-18], "50")

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "security_id" => held.id, "target_weight" => "0.6"},
          %{"category_id" => core.id, "security_id" => usd_wanted.id, "target_weight" => "0.4"}
        ])

      prices = %{held.id => Decimal.new("60")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      entry =
        allocation
        |> fetch_category(core.id)
        |> Map.fetch!(:positions)
        |> Enum.find(&(&1.security_id == usd_wanted.id))

      # The row shows (SOLL > 0) with its drift, but no rate → no quantity.
      assert entry != nil
      assert Decimal.equal?(Decimal.round(entry.drift_value, 2), Decimal.new("-240"))
      assert is_nil(entry.rebalance_quantity)
    end

    # Acceptance criteria (F5, rewritten in Sprint 37 A1; ADR-0040, amendment
    # of 2026-12-05, points 2 and 3):
    # - When no top-level category carries a weight of its own but deeper
    #   categories do, the plan's sum is the deeper targets rolled up: the
    #   top level no longer reads 0 % over a plan steered below it.
    # - deep_target_sum stays in the breakdown and equals the sum minus the
    #   cash target; it is no longer a second figure.
    # - The drift is measured within that sum (0.8 held against 0.8 of a
    #   plan that allocates 0.8: no drift).
    test "a plan steered below a blank top level sums to its deeper targets" do
      world = setup_world()
      %{classification: classification, core: parent} = world

      {:ok, child} =
        Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
          classification_id: classification.id,
          name: "Child",
          parent_id: parent.id
        })

      planned = equity!("Planned ETF", "PLND")

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          planned.id,
          classification.id,
          child.id
        )

      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, planned, "10", "100")

      # The whole plan lives one level down: a position SOLL of 0.8 on the
      # child; no root category carries a target.
      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => child.id, "security_id" => planned.id, "target_weight" => "0.8"}
        ])

      prices = %{planned.id => Decimal.new("100")}

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      # The blank root counts with its child's position sum …
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.8"))
      assert Decimal.equal?(allocation.unallocated_remainder, Decimal.new("0.2"))
      # … and deep_target_sum is that sum, there being no cash target.
      assert Decimal.equal?(allocation.deep_target_sum, Decimal.new("0.8"))

      root = fetch_category(allocation, parent.id)
      assert Decimal.equal?(root.target_weight, Decimal.new("0.8"))
      assert root.target_source == :children
      assert fetch_category(allocation, child.id).target_source == :positions

      # 1000 held of 1000, all of it under the root: the root holds 100 % and
      # the plan steers 80 %, measured within the allocated portion (0.8 / 0.8).
      assert allocation.drift_basis == "allocated_portion"
      assert Decimal.equal?(root.drift_weight, Decimal.new("0"))

      # The cash target is added on top, and deep_target_sum stays without it.
      {:ok, _} =
        Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.1"))

      {:ok, with_cash} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert Decimal.equal?(with_cash.top_level_target_sum, Decimal.new("0.9"))
      assert Decimal.equal?(with_cash.deep_target_sum, Decimal.new("0.8"))

      {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, nil)

      # With a targeted root, the root's own target represents its subtree.
      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => parent.id, "target_weight" => "0.9"}
        ])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.9"))
      assert Decimal.equal?(allocation.deep_target_sum, Decimal.new("0.9"))
    end
  end

  # User story (#709, ADR-0040):
  # As a local portfolio maintainer whose plan is deliberately short of 100 %,
  # I want the unallocated share stated as part of the plan and drift measured
  # against the portion I actually steer,
  # so that the Overview stops reporting deviations that are an artifact of the
  # gap rather than of my portfolio.
  #
  # THE ARITHMETIC, stated because ADR-0040 §2 does not spell it out and this is
  # a number the operator steers by: the TARGET is renormalised to the allocated
  # portion, the ACTUAL is left alone. With targets 0.5 / 0.3 (Σ 0.8) the drift
  # base becomes 0.625 / 0.375.
  #
  # The alternative reading -- renormalise BOTH sides to the steered set -- is
  # excluded by #709's own invariant, not by taste: it rescales the actual, so a
  # plan summing to 1.0 that has untargeted holdings would change behaviour, and
  # the issue requires such a plan to be "untouched by construction". The last
  # test in this block is what discriminates the two.
  #
  # Acceptance criteria:
  # - The allocation states `unallocated_remainder` = 1 - Σ top-level targets,
  #   computed and never stored (ADR-0040 §1).
  # - Per-category drift is `actual - target / allocated`, so the unallocated
  #   share is not distributed as phantom overweight.
  # - The drifts of the steered categories sum to zero when all value sits in
  #   them -- the property whose absence was the defect.
  # - `target_weight` still reports the target as typed; only the drift base
  #   moves (ADR-0023's sign convention is unchanged).
  # - `drift_basis` names the base, so neither a reviewer nor an agent has to
  #   infer it.
  describe "unallocated remainder and drift base (#709, ADR-0040)" do
    test "a short plan states its remainder and drifts against the allocated portion" do
      world = setup_world()
      %{classification: classification, core: core, satellite: satellite} = world

      core_security = equity!("Core Equity", "CORE")
      satellite_security = equity!("Satellite Equity", "SAT")

      for {security, category} <- [{core_security, core}, {satellite_security, satellite}] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            category.id
          )
      end

      # 600 + 400 = 1000, and the deposit is spent exactly, so cash is 0 and the
      # whole basis sits in the two steered categories: actual 0.6 / 0.4.
      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, core_security, "10", "60")
      buy!(world, satellite_security, "10", "40")

      # Σ = 0.8. The remaining 0.2 is deliberately not steered.
      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "target_weight" => "0.5"},
          %{"category_id" => satellite.id, "target_weight" => "0.3"}
        ])

      prices = %{
        core_security.id => Decimal.new("60"),
        satellite_security.id => Decimal.new("40")
      }

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert Decimal.equal?(allocation.total_value, Decimal.new("1000"))
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.8"))

      # ADR-0040 §1: the remainder is a named, computed part of the plan.
      assert Decimal.equal?(allocation.unallocated_remainder, Decimal.new("0.2"))
      assert allocation.drift_basis == "allocated_portion"

      core_row = fetch_category(allocation, core.id)
      satellite_row = fetch_category(allocation, satellite.id)

      # The target still reads as typed.
      assert Decimal.equal?(core_row.target_weight, Decimal.new("0.5"))
      assert Decimal.equal?(satellite_row.target_weight, Decimal.new("0.3"))

      # Drift is against the allocated portion: 0.5/0.8 = 0.625, 0.3/0.8 = 0.375.
      # Actual 0.6 and 0.4 -> -0.025 and +0.025.
      assert Decimal.equal?(core_row.actual_weight, Decimal.new("0.6"))
      assert Decimal.equal?(satellite_row.actual_weight, Decimal.new("0.4"))
      assert Decimal.equal?(Decimal.round(core_row.drift_weight, 6), Decimal.new("-0.025000"))
      assert Decimal.equal?(Decimal.round(satellite_row.drift_weight, 6), Decimal.new("0.025000"))

      # The property whose absence was the defect: with every euro inside the
      # steered categories, the steered drifts cancel. Before this change they
      # summed to +0.2 -- exactly the remainder, reported as phantom overweight.
      assert Decimal.equal?(
               Decimal.round(Decimal.add(core_row.drift_weight, satellite_row.drift_weight), 6),
               Decimal.new("0.000000")
             )
    end

    test "a plan summing to 1.0 is untouched, even with untargeted holdings" do
      world = setup_world()

      %{classification: classification, core: core, satellite: satellite, defensive: defensive} =
        world

      core_security = equity!("Core Equity", "CORE")
      satellite_security = equity!("Satellite Equity", "SAT")
      untargeted_security = equity!("Untargeted Equity", "UNT")

      for {security, category} <- [
            {core_security, core},
            {satellite_security, satellite},
            {untargeted_security, defensive}
          ] do
        {:ok, _} =
          Classifications.assign_security(
            Portfolixir.Actor.owner_ui(),
            security.id,
            classification.id,
            category.id
          )
      end

      # 500 + 400 + 100 = 1000. Defensive carries NO target, so 0.1 of the
      # basis sits outside the plan while the plan itself sums to 1.0.
      deposit!(world, "1000", ~D[2026-01-01])
      buy!(world, core_security, "10", "50")
      buy!(world, satellite_security, "10", "40")
      buy!(world, untargeted_security, "10", "10")

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => core.id, "target_weight" => "0.6"},
          %{"category_id" => satellite.id, "target_weight" => "0.4"}
        ])

      prices = %{
        core_security.id => Decimal.new("50"),
        satellite_security.id => Decimal.new("40"),
        untargeted_security.id => Decimal.new("10")
      }

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("1.0"))
      assert Decimal.equal?(allocation.unallocated_remainder, Decimal.new("0"))
      assert allocation.drift_basis == "full_plan"

      core_row = fetch_category(allocation, core.id)
      satellite_row = fetch_category(allocation, satellite.id)

      # Untouched by construction: plain actual - target, exactly as before.
      # 0.5 - 0.6 = -0.1 and 0.4 - 0.4 = 0. The untargeted 0.1 shows up as the
      # core row being under, which is the pre-existing, correct behaviour --
      # and is what a both-sides renormalisation would have silently changed.
      assert Decimal.equal?(core_row.drift_weight, Decimal.new("-0.1"))
      assert Decimal.equal?(satellite_row.drift_weight, Decimal.new("0.0"))
    end
  end

  # User story (Sprint 37 A1; #1484, finding R-003; ADR-0040, amendment of
  # 2026-12-05, points 1 to 3):
  # As the operator who leaves a parent category blank and steers by its
  # children, and as the agent reading the allocation,
  # I want the allocation read to sum the plan the way the plan editor does,
  # so that a portfolio held exactly on plan reads a sum of 100 % and no
  # drift, on every surface.
  #
  # Acceptance criteria:
  # - A blank parent's target is the sum of its children's effective targets,
  #   and its row says so (`target_source: :children`); a stored weight reads
  #   `:own`, a position sum `:positions`, a category without a target nil.
  # - `top_level_target_sum` is the root categories' effective targets plus
  #   the cash target; `unallocated_remainder` is 1 minus it; `deep_target_sum`
  #   is the sum minus the cash target.
  # - R-003's plan (Core 60 %, Satellite blank over 25 % and 15 %, held 600 /
  #   250 / 150) reads sum 1, remainder 0 and every drift 0.
  # - #1484's plan (a blank parent over Core 50 % and Satellite 10 %, cash
  #   40 %, held on plan) reads sum 1 and every drift 0, the cash row's too.
  # - A parent whose own weight and whose children's sum disagree counts with
  #   its own weight; `child_target_sum` shows the other figure.
  describe "one function sums a plan (S37 A1, #1484, R-003)" do
    defp tree!(names_and_parents) do
      {:ok, classification} =
        Classifications.create_classification(Actor.owner_ui(), %{name: "Plan tree"})

      categories =
        Enum.reduce(names_and_parents, %{}, fn {name, parent}, acc ->
          {:ok, category} =
            Classifications.create_category(Actor.owner_ui(), %{
              classification_id: classification.id,
              name: name,
              parent_id: parent && Map.fetch!(acc, parent).id
            })

          Map.put(acc, name, category)
        end)

      {classification, categories}
    end

    # Buys 10 units at `price` of a new security filed under `category`.
    defp hold!(world, classification, category, name, price) do
      security = equity!(name, String.upcase(String.slice(name, 0, 4)))

      {:ok, _} =
        Classifications.assign_security(
          Actor.owner_ui(),
          security.id,
          classification.id,
          category.id
        )

      buy!(world, security, "10", price)
      {security.id, Decimal.new(price)}
    end

    test "R-003: Core 60 % and a blank Satellite over 25 % and 15 %, held on plan, sums to 1 and drifts by 0" do
      world = base_world()

      {classification, c} =
        tree!([
          {"Core", nil},
          {"Satellite", nil},
          {"Sat one", "Satellite"},
          {"Sat two", "Satellite"}
        ])

      deposit!(world, "1000", ~D[2026-01-01])

      prices =
        Map.new([
          hold!(world, classification, c["Core"], "Core fund", "60"),
          hold!(world, classification, c["Sat one"], "One fund", "25"),
          hold!(world, classification, c["Sat two"], "Two fund", "15")
        ])

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => c["Core"].id, "target_weight" => "0.6"},
          %{"category_id" => c["Sat one"].id, "target_weight" => "0.25"},
          %{"category_id" => c["Sat two"].id, "target_weight" => "0.15"}
        ])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert Decimal.equal?(allocation.total_value, Decimal.new("1000"))
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("1"))
      assert Decimal.equal?(allocation.unallocated_remainder, Decimal.new("0"))
      assert Decimal.equal?(allocation.deep_target_sum, Decimal.new("1"))
      assert allocation.drift_basis == "full_plan"

      satellite = fetch_category(allocation, c["Satellite"].id)
      assert Decimal.equal?(satellite.target_weight, Decimal.new("0.40"))
      assert satellite.target_source == :children
      assert satellite.has_target
      assert Decimal.equal?(satellite.child_target_sum, Decimal.new("0.40"))

      assert fetch_category(allocation, c["Core"].id).target_source == :own
      assert fetch_category(allocation, c["Sat one"].id).target_source == :own

      for row <- allocation.categories do
        assert Decimal.equal?(row.drift_weight, Decimal.new("0")), "#{row.name} drifts"
        assert Decimal.equal?(row.drift_value, Decimal.new("0")), "#{row.name} drifts"
      end

      # No cash target is stored: the cash row has no drift (S37 A3).
      refute allocation.cash.has_target
      assert allocation.cash.drift_weight == nil
    end

    test "#1484: a blank parent over Core 50 % and Satellite 10 % with cash 40 %, held on plan, sums to 1 and drifts by 0" do
      world = base_world()

      {classification, c} =
        tree!([{"Invested", nil}, {"Core", "Invested"}, {"Satellite", "Invested"}])

      # 500 + 100 bought of 1000 deposited: 400 stays as cash.
      deposit!(world, "1000", ~D[2026-01-01])

      prices =
        Map.new([
          hold!(world, classification, c["Core"], "Core fund", "50"),
          hold!(world, classification, c["Satellite"], "Sat fund", "10")
        ])

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => c["Core"].id, "target_weight" => "0.5"},
          %{"category_id" => c["Satellite"].id, "target_weight" => "0.1"}
        ])

      {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.4"))

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert Decimal.equal?(allocation.total_value, Decimal.new("1000"))
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("1"))
      assert Decimal.equal?(allocation.unallocated_remainder, Decimal.new("0"))
      # The sum minus the cash target (ADR-0040's amendment, point 3).
      assert Decimal.equal?(allocation.deep_target_sum, Decimal.new("0.6"))
      assert allocation.drift_basis == "full_plan"

      invested = fetch_category(allocation, c["Invested"].id)
      assert Decimal.equal?(invested.target_weight, Decimal.new("0.6"))
      assert invested.target_source == :children

      for row <- allocation.categories do
        assert Decimal.equal?(row.drift_weight, Decimal.new("0")), "#{row.name} drifts"
      end

      assert Decimal.equal?(allocation.cash.actual_weight, Decimal.new("0.4"))
      assert Decimal.equal?(allocation.cash.drift_weight, Decimal.new("0"))
      assert Decimal.equal?(allocation.cash.drift_value, Decimal.new("0"))
    end

    test "a parent whose own weight and whose children's sum disagree counts with its own weight" do
      world = base_world()

      {classification, c} =
        tree!([{"Core", nil}, {"Rest", nil}, {"Core one", "Core"}, {"Core two", "Core"}])

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => c["Core"].id, "target_weight" => "0.6"},
          %{"category_id" => c["Core one"].id, "target_weight" => "0.3"},
          %{"category_id" => c["Core two"].id, "target_weight" => "0.2"},
          %{"category_id" => c["Rest"].id, "target_weight" => "0"}
        ])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: %{})

      core = fetch_category(allocation, c["Core"].id)
      assert Decimal.equal?(core.target_weight, Decimal.new("0.6"))
      assert core.target_source == :own
      assert Decimal.equal?(core.child_target_sum, Decimal.new("0.5"))

      # An explicit 0 is a target of its own.
      rest = fetch_category(allocation, c["Rest"].id)
      assert Decimal.equal?(rest.target_weight, Decimal.new("0"))
      assert rest.target_source == :own
      assert rest.has_target

      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.6"))
      assert Decimal.equal?(allocation.unallocated_remainder, Decimal.new("0.4"))
    end

    test "a position sum is the category's source, and it rolls up into a blank parent" do
      world = base_world()
      {classification, c} = tree!([{"Top", nil}, {"Sub", "Top"}, {"Idle", nil}])

      deposit!(world, "1000", ~D[2026-01-01])
      {security_id, price} = hold!(world, classification, c["Sub"], "Sub fund", "80")
      hold!(world, classification, c["Idle"], "Idle fund", "20")

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => c["Sub"].id, "security_id" => security_id, "target_weight" => "0.8"}
        ])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: %{security_id => price}
        )

      assert fetch_category(allocation, c["Sub"].id).target_source == :positions

      top = fetch_category(allocation, c["Top"].id)
      assert Decimal.equal?(top.target_weight, Decimal.new("0.8"))
      assert top.target_source == :children

      # Held and not named by the plan: no target, from no source.
      idle = fetch_category(allocation, c["Idle"].id)
      assert idle.target_source == nil
      refute idle.has_target

      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.8"))
      assert Decimal.equal?(allocation.unallocated_remainder, Decimal.new("0.2"))
    end

    # Closing act, A (F1): the roll-up is not a rule of the top level. A
    # plan whose every root stores a weight still reads differently where a
    # category below the root is blank over targeted children (amendment
    # point 1), which the contract entry and the upgrade notes had denied.
    test "a blank parent below the top level gains its children's sum, a drift, and its root a child_target_sum" do
      world = base_world()

      {classification, c} =
        tree!([{"Root", nil}, {"Mid", "Root"}, {"Leaf one", "Mid"}, {"Leaf two", "Mid"}])

      deposit!(world, "1000", ~D[2026-01-01])

      prices =
        Map.new([
          hold!(world, classification, c["Leaf one"], "One fund", "70"),
          hold!(world, classification, c["Leaf two"], "Two fund", "30")
        ])

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
          %{"category_id" => c["Root"].id, "target_weight" => "1"},
          %{"category_id" => c["Leaf one"].id, "target_weight" => "0.6"},
          %{"category_id" => c["Leaf two"].id, "target_weight" => "0.3"}
        ])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      # Every root stores a weight: the plan's sum is what it was.
      assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("1"))
      assert allocation.drift_basis == "full_plan"

      mid = fetch_category(allocation, c["Mid"].id)
      assert mid.has_target
      assert mid.target_source == :children
      assert Decimal.equal?(mid.target_weight, Decimal.new("0.9"))
      assert Decimal.equal?(mid.drift_target_weight, Decimal.new("0.9"))
      assert Decimal.equal?(mid.drift_weight, Decimal.new("0.1"))
      assert Decimal.equal?(mid.drift_value, Decimal.new("100"))

      root = fetch_category(allocation, c["Root"].id)
      assert root.target_source == :own
      assert Decimal.equal?(root.child_target_sum, Decimal.new("0.9"))
    end
  end

  # User story:
  # As a portfolio maintainer (and the agent I connect over the API and MCP)
  # who steers a cash quote beside my categories,
  # I want the cash target read as a share of the whole portfolio and the
  # category targets as filling what it leaves,
  # so that a portfolio held exactly on a plan that is short of 100 % reads
  # a drift of 0 on every row, the cash row included.
  #
  # Acceptance criteria (ADR-0040, amendment of 2026-12-05, points 4 to 6):
  # - The cash row's drift is its actual weight minus its stored target, in
  #   every plan; the cash target is never scaled.
  # - Where the plan's sum S is above 0 and below 1 and the categories carry
  #   S − c (c the cash target), a category's or a position's target t is
  #   compared as t × (1 − c) / (S − c). Without a cash target that is t / S,
  #   at a sum of 1 it is t, above 1 nothing is scaled.
  # - Every row and position entry with a target carries
  #   `drift_target_weight`, the target its drift was measured against;
  #   a row or an entry without a target carries nil.
  # - The amendment's five worked examples hold as exact Decimals.
  describe "the cash target is a share of the whole (S37 A2, #1484, R-027)" do
    defp d(string), do: Decimal.new(string)

    defp assert_exact(%Decimal{} = actual, expected, label) do
      assert Decimal.equal?(actual, d(expected)),
             "#{label}: expected #{expected}, got #{Decimal.to_string(actual)}"
    end

    defp assert_exact(other, expected, label),
      do: flunk("#{label}: expected #{expected}, got #{inspect(other)}")

    defp category_targets!(world, classification, entries) do
      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          classification.id,
          Enum.map(entries, fn {category, weight} ->
            %{"category_id" => category.id, "target_weight" => weight}
          end)
        )

      :ok
    end

    defp cash_target!(world, weight) do
      {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, d(weight))
      :ok
    end

    test "example 1: Core 60, Satellite blank over 25 and 15, held on plan: every drift 0" do
      world = base_world()

      {classification, c} =
        tree!([
          {"Core", nil},
          {"Satellite", nil},
          {"Sat one", "Satellite"},
          {"Sat two", "Satellite"}
        ])

      deposit!(world, "1000", ~D[2026-01-01])

      prices =
        Map.new([
          hold!(world, classification, c["Core"], "Core fund", "60"),
          hold!(world, classification, c["Sat one"], "One fund", "25"),
          hold!(world, classification, c["Sat two"], "Two fund", "15")
        ])

      category_targets!(world, classification, [
        {c["Core"], "0.6"},
        {c["Sat one"], "0.25"},
        {c["Sat two"], "0.15"}
      ])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert_exact(allocation.top_level_target_sum, "1", "sum")
      assert_exact(allocation.unallocated_remainder, "0", "remainder")
      assert allocation.drift_basis == "full_plan"

      for row <- allocation.categories do
        assert_exact(row.drift_weight, "0", "#{row.name} drift")
        assert_exact(row.drift_value, "0", "#{row.name} drift value")
      end

      # No cash target is stored: the cash row has no drift (S37 A3).
      assert allocation.cash.drift_weight == nil

      # Point 6: at a sum of 100 % the target a drift is measured against is
      # the target itself, the blank parent's being its children's sum.
      for {name, target} <- [
            {"Core", "0.6"},
            {"Satellite", "0.4"},
            {"Sat one", "0.25"},
            {"Sat two", "0.15"}
          ] do
        row = fetch_category(allocation, c[name].id)
        assert_exact(row.drift_target_weight, target, "#{name} drift target")
      end

      # No cash target is stored: the cash row names none.
      assert allocation.cash.drift_target_weight == nil
    end

    test "example 2: a blank parent over Core 50 and Satellite 10, cash 40, held on plan: every drift 0" do
      world = base_world()

      {classification, c} =
        tree!([{"Invested", nil}, {"Core", "Invested"}, {"Satellite", "Invested"}])

      # 500 + 100 bought of 1000 deposited: 400 stays as cash.
      deposit!(world, "1000", ~D[2026-01-01])

      prices =
        Map.new([
          hold!(world, classification, c["Core"], "Core fund", "50"),
          hold!(world, classification, c["Satellite"], "Sat fund", "10")
        ])

      category_targets!(world, classification, [{c["Core"], "0.5"}, {c["Satellite"], "0.1"}])
      cash_target!(world, "0.4")

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert_exact(allocation.top_level_target_sum, "1", "sum")
      assert allocation.drift_basis == "full_plan"

      for row <- allocation.categories do
        assert_exact(row.drift_weight, "0", "#{row.name} drift")
      end

      assert_exact(allocation.cash.drift_weight, "0", "cash drift")
      assert_exact(allocation.cash.drift_value, "0", "cash drift value")

      for {name, target} <- [{"Invested", "0.6"}, {"Core", "0.5"}, {"Satellite", "0.1"}] do
        row = fetch_category(allocation, c[name].id)
        assert_exact(row.drift_target_weight, target, "#{name} drift target")
      end

      assert_exact(allocation.cash.drift_target_weight, "0.4", "cash drift target")
    end

    test "example 3: cash 5 and no category target, one category 92 and cash 8: cash +3.0 pp" do
      world = base_world()
      {classification, c} = tree!([{"Core", nil}])

      # 920 bought of 1000 deposited: 80 stays as cash.
      deposit!(world, "1000", ~D[2026-01-01])
      prices = Map.new([hold!(world, classification, c["Core"], "Core fund", "92")])

      cash_target!(world, "0.05")

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert allocation.has_plan
      assert_exact(allocation.total_value, "1000", "basis")
      assert_exact(allocation.top_level_target_sum, "0.05", "sum")
      assert_exact(allocation.unallocated_remainder, "0.95", "remainder")

      # R-027: 8 % held against 5 % is 3 pp over, where 5 % divided by the
      # sum it alone made read "92 pp below target".
      assert_exact(allocation.cash.actual_weight, "0.08", "cash weight")
      assert_exact(allocation.cash.drift_weight, "0.03", "cash drift")
      assert_exact(allocation.cash.drift_value, "30", "cash drift value")
      assert_exact(allocation.cash.drift_target_weight, "0.05", "cash drift target")

      # The categories carry S − c = 0: nothing of theirs is scaled, there
      # is no division by zero, and the read names no scaling.
      assert allocation.drift_basis == "full_plan"

      core = fetch_category(allocation, c["Core"].id)
      refute core.has_target
      assert core.drift_target_weight == nil
      assert_exact(core.actual_weight, "0.92", "Core weight")
      # No target, no drift and no hint (S37 A3).
      assert core.drift_weight == nil
      assert core.drift_value == nil
      assert [%{drift_value: nil, rebalance_quantity: nil}] = core.positions
    end

    test "example 4: Core 55 and cash 5 (remainder 40), held Core 95 and cash 5: every drift 0" do
      world = base_world()
      {classification, c} = tree!([{"Core", nil}])

      # 950 bought of 1000 deposited: 50 stays as cash.
      deposit!(world, "1000", ~D[2026-01-01])
      prices = Map.new([hold!(world, classification, c["Core"], "Core fund", "95")])

      category_targets!(world, classification, [{c["Core"], "0.55"}])
      cash_target!(world, "0.05")

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert_exact(allocation.top_level_target_sum, "0.6", "sum")
      assert_exact(allocation.unallocated_remainder, "0.4", "remainder")
      assert allocation.drift_basis == "allocated_portion"

      # Core fills what the cash target leaves: 0.55 × 0.95 / 0.55 = 0.95.
      # Before: 0.95 − 0.55 / 0.6 = +3.3 pp, and cash 0.05 − 0.05 / 0.6 =
      # −3.3 pp.
      core = fetch_category(allocation, c["Core"].id)
      assert_exact(core.target_weight, "0.55", "Core target")
      assert_exact(core.actual_weight, "0.95", "Core weight")
      assert_exact(core.drift_weight, "0", "Core drift")
      assert_exact(core.drift_value, "0", "Core drift value")
      assert_exact(core.drift_target_weight, "0.95", "Core drift target")

      assert_exact(allocation.cash.target_weight, "0.05", "cash target")
      assert_exact(allocation.cash.drift_weight, "0", "cash drift")
      assert_exact(allocation.cash.drift_value, "0", "cash drift value")
      assert_exact(allocation.cash.drift_target_weight, "0.05", "cash drift target")
    end

    test "example 5: A 30 and B 30 (remainder 40), no cash target, held 50 / 50: unchanged, 0 and 0" do
      world = base_world()
      {classification, c} = tree!([{"A", nil}, {"B", nil}])

      deposit!(world, "1000", ~D[2026-01-01])

      prices =
        Map.new([
          hold!(world, classification, c["A"], "Alpha fund", "50"),
          hold!(world, classification, c["B"], "Beta fund", "50")
        ])

      category_targets!(world, classification, [{c["A"], "0.3"}, {c["B"], "0.3"}])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert_exact(allocation.top_level_target_sum, "0.6", "sum")
      assert_exact(allocation.unallocated_remainder, "0.4", "remainder")
      assert allocation.drift_basis == "allocated_portion"

      for name <- ["A", "B"] do
        row = fetch_category(allocation, c[name].id)
        assert_exact(row.drift_weight, "0", "#{name} drift")
        # 0.3 / 0.6, the division §2 takes without a cash target.
        assert_exact(row.drift_target_weight, "0.5", "#{name} drift target")
      end

      # No cash target is stored: the cash row has no drift (S37 A3).
      assert allocation.cash.drift_weight == nil
      assert allocation.cash.drift_target_weight == nil
    end

    test "a position's target is scaled as its category's, held and not held alike" do
      world = base_world()
      {classification, c} = tree!([{"Core", nil}])

      # 480 + 160 bought of 1000 deposited: 360 stays as cash.
      deposit!(world, "1000", ~D[2026-01-01])
      {first_id, first_price} = hold!(world, classification, c["Core"], "First fund", "48")
      {second_id, second_price} = hold!(world, classification, c["Core"], "Second fund", "16")

      unheld = equity!("Third fund", "THRD")

      {:ok, _} =
        Classifications.assign_security(
          Actor.owner_ui(),
          unheld.id,
          classification.id,
          c["Core"].id
        )

      # Position targets 0.3 + 0.1 + 0.1 = 0.5 and cash 0.2: S = 0.7, and
      # each target counts × (1 − 0.2) / 0.5.
      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          classification.id,
          for {security_id, weight} <- [{first_id, "0.3"}, {second_id, "0.1"}, {unheld.id, "0.1"}] do
            %{
              "category_id" => c["Core"].id,
              "security_id" => security_id,
              "target_weight" => weight
            }
          end
        )

      cash_target!(world, "0.2")

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id,
          prices: %{first_id => first_price, second_id => second_price}
        )

      assert_exact(allocation.top_level_target_sum, "0.7", "sum")
      assert allocation.drift_basis == "allocated_portion"

      core = fetch_category(allocation, c["Core"].id)
      assert core.target_source == :positions
      assert_exact(core.drift_weight, "-0.16", "Core drift")
      assert_exact(core.drift_target_weight, "0.8", "Core drift target")

      by_security = Map.new(core.positions, &{&1.security_id, &1})

      first = Map.fetch!(by_security, first_id)
      assert_exact(first.target_weight, "0.3", "first target")
      assert_exact(first.drift_target_weight, "0.48", "first drift target")
      assert_exact(first.drift_weight, "0", "first drift")

      second = Map.fetch!(by_security, second_id)
      assert_exact(second.drift_target_weight, "0.16", "second drift target")
      assert_exact(second.drift_weight, "0", "second drift")

      third = Map.fetch!(by_security, unheld.id)
      refute third.held
      assert_exact(third.drift_target_weight, "0.16", "third drift target")
      assert_exact(third.drift_weight, "-0.16", "third drift")
      assert_exact(third.drift_value, "-160", "third drift value")

      # The cash target is not scaled: 0.36 held against 0.2.
      assert_exact(allocation.cash.drift_weight, "0.16", "cash drift")
      assert_exact(allocation.cash.drift_target_weight, "0.2", "cash drift target")

      # The scaled position targets sum to their category's, and with the
      # cash target to the whole.
      assert_exact(
        Enum.reduce(core.positions, Decimal.new(0), &Decimal.add(&2, &1.drift_target_weight)),
        "0.8",
        "Σ position drift targets"
      )
    end

    test "above 100 % nothing is scaled, with a cash target too" do
      world = base_world()
      {classification, c} = tree!([{"Core", nil}])

      deposit!(world, "1000", ~D[2026-01-01])
      prices = Map.new([hold!(world, classification, c["Core"], "Core fund", "90")])

      category_targets!(world, classification, [{c["Core"], "0.9"}])
      cash_target!(world, "0.2")

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert_exact(allocation.top_level_target_sum, "1.1", "sum")
      assert allocation.drift_basis == "full_plan"

      core = fetch_category(allocation, c["Core"].id)
      assert_exact(core.drift_target_weight, "0.9", "Core drift target")
      assert_exact(core.drift_weight, "0", "Core drift")
      assert_exact(allocation.cash.drift_target_weight, "0.2", "cash drift target")
      assert_exact(allocation.cash.drift_weight, "-0.1", "cash drift")
    end

    # ADR-0040's amendment, "Consequences": for every plan that is not one
    # of the three moved shapes each figure is the one served before. The
    # expectation is the arithmetic the engine took before this story,
    # computed here and compared as the same Decimal, digit for digit.
    test "a plan short of 100 % without a cash target keeps target / sum, digit for digit" do
      world = base_world()
      {classification, c} = tree!([{"A", nil}, {"B", nil}, {"Idle", nil}])

      # 300 + 400 + 200 bought of 1000 deposited: 100 stays as cash.
      deposit!(world, "1000", ~D[2026-01-01])

      prices =
        Map.new([
          hold!(world, classification, c["A"], "Alpha fund", "30"),
          hold!(world, classification, c["B"], "Beta fund", "40"),
          hold!(world, classification, c["Idle"], "Idle fund", "20")
        ])

      # Σ = 0.7, and 0.3 / 0.7 does not terminate.
      category_targets!(world, classification, [{c["A"], "0.3"}, {c["B"], "0.4"}])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      sum = allocation.top_level_target_sum
      assert_exact(sum, "0.7", "sum")
      assert allocation.drift_basis == "allocated_portion"

      for {name, target} <- [{"A", "0.3"}, {"B", "0.4"}] do
        row = fetch_category(allocation, c[name].id)
        before = Decimal.div(d(target), sum)

        assert row.drift_target_weight == before, "#{name} drift target"
        assert row.drift_weight == Decimal.sub(row.actual_weight, before), "#{name} drift"

        assert row.drift_value == Decimal.mult(row.drift_weight, allocation.total_value),
               "#{name} drift value"
      end

      # No cash target: the cash row has no drift, and neither has Idle,
      # which the plan does not name (S37 A3; ADR-0023, amendment of
      # 2026-12-05). Before, each was compared with 0.
      assert allocation.cash.drift_weight == nil
      assert fetch_category(allocation, c["Idle"].id).drift_weight == nil
    end

    test "a plan that sums to 100 % with a cash target keeps actual minus target, digit for digit" do
      world = base_world()
      {classification, c} = tree!([{"A", nil}, {"B", nil}])

      # 310 + 590 bought of 1000 deposited: 100 stays as cash.
      deposit!(world, "1000", ~D[2026-01-01])

      prices =
        Map.new([
          hold!(world, classification, c["A"], "Alpha fund", "31"),
          hold!(world, classification, c["B"], "Beta fund", "59")
        ])

      category_targets!(world, classification, [{c["A"], "0.35"}, {c["B"], "0.6"}])
      cash_target!(world, "0.05")

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert_exact(allocation.top_level_target_sum, "1", "sum")
      assert allocation.drift_basis == "full_plan"

      for row <- allocation.categories do
        assert row.drift_target_weight == row.target_weight, "#{row.name} drift target"

        assert row.drift_weight == Decimal.sub(row.actual_weight, row.target_weight),
               "#{row.name} drift"
      end

      assert_exact(fetch_category(allocation, c["A"].id).drift_weight, "-0.04", "A drift")
      assert_exact(fetch_category(allocation, c["B"].id).drift_weight, "-0.01", "B drift")

      cash = allocation.cash
      assert cash.drift_weight == Decimal.sub(cash.actual_weight, cash.target_weight)
      assert_exact(cash.drift_weight, "0.05", "cash drift")
    end

    test "the currency tree, where cash sits inside its categories, keeps target / sum" do
      world = base_world()
      Classifications.ensure_builtins()
      classification = Classifications.get_classification_by_key("currency")
      eur = Enum.find(Classifications.list_categories(classification.id), &(&1.key == "EUR"))

      deposit!(world, "1000", ~D[2026-01-01])

      category_targets!(world, classification, [{eur, "0.5"}])
      cash_target!(world, "0.2")

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: %{})

      # The cash target is not added to the sum (#407), so c counts as 0.
      assert allocation.cash.distributed
      assert_exact(allocation.top_level_target_sum, "0.5", "sum")
      assert allocation.drift_basis == "allocated_portion"

      row = fetch_category(allocation, eur.id)
      assert_exact(row.actual_weight, "1", "EUR weight")
      assert_exact(row.drift_target_weight, "1", "EUR drift target")
      assert_exact(row.drift_weight, "0", "EUR drift")
    end
  end

  # User story (Sprint 37 A3; #1518 and #1519, findings R-012 and R-013;
  # ADR-0023, amendment of 2026-12-05):
  # As the operator and the agent reading an allocation,
  # I want the read itself to say whether a row has a target and to give a
  # row without one no drift and no hint,
  # so that no screen and no agent decides it again from a weight of 0.
  #
  # Acceptance criteria:
  # - Point 1: a held category the plan does not name carries `has_target`
  #   false and nil for `drift_weight` and `drift_value`; its position
  #   carries no share of a drift and no `rebalance_quantity`; no threshold
  #   selects the row.
  # - Point 2: a stored 0 % is a target: `has_target` true, the drift is the
  #   actual weight, the position carries the hint, the threshold selects
  #   the row.
  # - Point 3: the cash row carries `has_target`, true for a stored cash
  #   target, a stored 0 included, and no drift without one.
  # - Without a plan no row has a drift.
  describe "no target, no drift; a stored 0 % is a target (S37 A3, #1518, #1519)" do
    # Core 50 % and Satellite 50 %, each held at 46 %; Legacy held at 8 %.
    defp legacy_world(legacy_target) do
      world = base_world()
      {classification, c} = tree!([{"Core", nil}, {"Satellite", nil}, {"Legacy", nil}])

      deposit!(world, "1000", ~D[2026-01-01])

      prices =
        Map.new([
          hold!(world, classification, c["Core"], "Core fund", "46"),
          hold!(world, classification, c["Satellite"], "Satellite fund", "46"),
          hold!(world, classification, c["Legacy"], "Legacy fund", "8")
        ])

      category_targets!(
        world,
        classification,
        [{c["Core"], "0.5"}, {c["Satellite"], "0.5"}] ++
          if(legacy_target, do: [{c["Legacy"], legacy_target}], else: [])
      )

      {world, classification, c, prices}
    end

    test "a held category the plan does not name has no drift and its position no hint" do
      {world, classification, c, prices} = legacy_world(nil)

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      assert allocation.has_plan
      legacy = fetch_category(allocation, c["Legacy"].id)

      refute legacy.has_target
      assert legacy.target_source == nil
      assert_exact(legacy.actual_weight, "0.08", "Legacy weight")
      assert_exact(legacy.target_weight, "0", "Legacy target")
      assert legacy.drift_target_weight == nil
      assert legacy.drift_weight == nil
      assert legacy.drift_value == nil

      assert [position] = legacy.positions
      assert_exact(position.market_value, "80", "Legacy fund value")
      assert position.drift_weight == nil
      assert position.drift_value == nil
      assert position.rebalance_quantity == nil

      # The predicate's nil clause is reached by a row the read builds.
      refute Allocation.drift_at_least?(legacy, d("0"))
      refute Allocation.off_target?(legacy)
      assert Allocation.drift_at_least?(legacy, nil)

      # A row with a target keeps its drift and its position's hint.
      core = fetch_category(allocation, c["Core"].id)
      assert core.has_target
      assert_exact(core.drift_weight, "-0.04", "Core drift")
      assert_exact(core.drift_value, "-40", "Core drift value")
      assert [%{rebalance_quantity: %Decimal{} = quantity}] = core.positions
      # −40 at 46 a unit.
      assert Decimal.equal?(Decimal.mult(quantity, d("46")), d("-40"))
    end

    test "a stored 0 % is a target: the row drifts by its actual weight and its position carries the hint" do
      {world, classification, c, prices} = legacy_world("0")

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      legacy = fetch_category(allocation, c["Legacy"].id)

      assert legacy.has_target
      assert legacy.target_source == :own
      assert_exact(legacy.target_weight, "0", "Legacy target")
      assert_exact(legacy.drift_target_weight, "0", "Legacy drift target")
      assert_exact(legacy.drift_weight, "0.08", "Legacy drift")
      assert_exact(legacy.drift_value, "80", "Legacy drift value")

      # The whole holding: 80 at 8 a unit is the 10 units held.
      assert [position] = legacy.positions
      assert_exact(position.drift_value, "80", "Legacy fund drift value")
      assert_exact(position.rebalance_quantity, "10", "Legacy fund hint")

      assert Allocation.off_target?(legacy)
      refute Allocation.off_target?(fetch_category(allocation, c["Core"].id))
    end

    test "the cash row has a target where one is stored, a stored 0 included, and no drift without one" do
      world = base_world()
      {classification, c} = tree!([{"Core", nil}])

      # 920 bought of 1000 deposited: 80 stays as cash, 8 % of the basis.
      deposit!(world, "1000", ~D[2026-01-01])
      prices = Map.new([hold!(world, classification, c["Core"], "Core fund", "92")])
      category_targets!(world, classification, [{c["Core"], "1"}])

      read = fn ->
        {:ok, allocation} =
          Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

        allocation.cash
      end

      cash = read.()
      refute cash.has_target
      assert_exact(cash.actual_weight, "0.08", "cash weight")
      assert_exact(cash.target_weight, "0", "cash target")
      assert cash.drift_target_weight == nil
      assert cash.drift_weight == nil
      assert cash.drift_value == nil
      refute Allocation.off_target?(cash)

      cash_target!(world, "0")
      cash = read.()
      assert cash.has_target
      assert_exact(cash.target_weight, "0", "cash target")
      assert_exact(cash.drift_target_weight, "0", "cash drift target")
      assert_exact(cash.drift_weight, "0.08", "cash drift")
      assert_exact(cash.drift_value, "80", "cash drift value")
      assert Allocation.off_target?(cash)

      cash_target!(world, "0.05")
      cash = read.()
      assert cash.has_target
      assert_exact(cash.drift_weight, "0.03", "cash drift")
      refute Allocation.off_target?(cash)
    end

    test "without a plan no row has a target or a drift" do
      world = base_world()
      {classification, c} = tree!([{"Core", nil}])

      deposit!(world, "1000", ~D[2026-01-01])
      prices = Map.new([hold!(world, classification, c["Core"], "Core fund", "92")])

      {:ok, allocation} =
        Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

      refute allocation.has_plan

      core = fetch_category(allocation, c["Core"].id)
      refute core.has_target
      assert core.drift_weight == nil
      assert core.drift_value == nil
      assert [%{drift_value: nil, rebalance_quantity: nil}] = core.positions

      refute allocation.cash.has_target
      assert allocation.cash.drift_weight == nil
      assert allocation.cash.drift_value == nil
    end
  end
end
