defmodule Portfolixir.Portfolios.AllocationTest do
  # The allocation's categories and what a plan makes of them; the positions
  # in them stand in allocation_positions_test.exs. How the targets of a
  # plan add up varies in plan_sum_test.exs; how cash is spread on the
  # built-in currency tree stands in allocation_currency_tree_test.exs, whose
  # trees are unique instance-wide.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1, digits: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      bucket!: 1,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      deposit!: 3,
      hold!: 3,
      hold!: 4,
      put_targets!: 2,
      put_targets!: 3,
      tree!: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets

  defp read!(world, tree, opts \\ []) do
    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, tree.id, opts)
    allocation
  end

  defp row(allocation, category),
    do: Enum.find(allocation.categories, &(&1.category_id == category.id))

  defp cash_target!(world, weight, opts \\ []) do
    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, Decimal.new(weight), opts)
  end

  # A portfolio of 1000 EUR over a tree of its own, and that tree. Each line
  # is a category, named by its path in the tree; the EUR held in a fund of
  # its own there; and its target, `{:position, weight}` being the fund's own.
  # What no line holds is cash.
  defp plan_world!(lines, cash_target) do
    world = base_world()
    deposit!(world, "1000", ~D[2026-01-01])
    tree = tree!("Plan tree")

    {targets, _categories} =
      Enum.map_reduce(lines, %{}, fn {path, held, target}, categories ->
        parent = categories[Path.dirname(path)]
        category = category!(tree, Path.basename(path), parent_id: parent && parent.id)
        fund = held && hold!(world, category, held)

        entry =
          case target do
            nil -> []
            {:position, weight} -> [{category, fund, weight}]
            weight -> [{category, weight}]
          end

        {entry, Map.put(categories, path, category)}
      end)

    if List.flatten(targets) != [], do: put_targets!(world, List.flatten(targets))
    if cash_target, do: cash_target!(world, cash_target)
    {world, tree}
  end

  # Builds and reads every plan of a table below as its row writes it, and
  # names the rows that do not hold.
  defp assert_plans(plans, basis) do
    wrong =
      for {name, {lines, cash_target}, sums, rows, cash} <- plans,
          read = read_plan(lines, cash_target),
          read != {basis, sums, rows, cash},
          do: {name, read}

    assert wrong == [], "read instead: #{inspect(wrong, pretty: true, limit: :infinity)}"
  end

  defp read_plan(lines, cash_target) do
    {world, tree} = plan_world!(lines, cash_target)
    allocation = read!(world, tree)

    assert allocation.has_plan
    assert digits(allocation.total_value) == "1000"

    {allocation.drift_basis,
     {digits(allocation.top_level_target_sum), digits(allocation.unallocated_remainder),
      digits(allocation.deep_target_sum)}, Enum.map(allocation.categories, &category_figures/1),
     cash_figures(allocation.cash)}
  end

  defp category_figures(row) do
    {row.name, row.target_source, row.has_target && digits(row.target_weight),
     digits(row.child_target_sum), digits(row.actual_weight), digits(row.drift_target_weight),
     digits(row.drift_weight), digits(row.drift_value)}
  end

  defp cash_figures(cash) do
    {cash.has_target && digits(cash.target_weight), digits(cash.actual_weight),
     digits(cash.drift_target_weight), digits(cash.drift_weight), digits(cash.drift_value)}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the allocation to optionally scope to a view, while no view stays my
  # whole steering basis, so that I can read SOLL/IST for a slice of my wealth
  # (#444). Excluding a bucket from a view carves it out of the steering basis
  # (ADR-0018; replaces the retired exclude flag, ADR-0013).
  test "a view scopes the allocation steering basis; the default is identical" do
    world = base_world()
    tree = tree!("Strategy")
    category = category!(tree, "Core")
    [inside, _outside] = [hold!(world, category, "100"), hold!(world, category, "100")]

    bucket = bucket!("Only inside")
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, inside, [bucket.id])

    assert digits(read!(world, tree).total_value) == "200"
    assert digits(read!(world, tree, view: view!("Inside", [bucket]).id).total_value) == "100"
  end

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
  test "breaks the valuation down by category and reports drift against targets" do
    world = base_world()
    tree = tree!("Strategy")

    [core, satellite, defensive] =
      for name <- ~w(Core Satellite Defensive), do: category!(tree, name)

    # The buys leave no cash, so the basis is the securities.
    deposit!(world, "1400", ~D[2026-01-01])
    core_fund = hold!(world, core, "700")
    hold!(world, satellite, "400")
    loose = create_security!(name: "Loose Equity", ticker: nil)
    buy!(world, loose, quantity: "5", price: "60")

    put_targets!(world, [{core, "0.6"}, {satellite, "0.3"}, {defensive, "0.1"}])

    # The caller's price wins over the 70 a unit was bought at.
    allocation = read!(world, tree, prices: %{core_fund.id => Decimal.new("80")})

    assert allocation.classification_name == "Strategy"
    assert digits(allocation.total_value) == "1500"

    assert for(
             row <- allocation.categories,
             do:
               {row.name, digits(row.market_value), digits(row.actual_weight, 4),
                digits(row.target_weight), digits(row.drift_weight, 4),
                digits(row.drift_value, 2)}
           ) == [
             # category, value, share, target, drift, drift in EUR
             {"Core", "800", "0.5333", "0.6", "-0.0667", "-100"},
             {"Satellite", "400", "0.2667", "0.3", "-0.0333", "-50"},
             {"Defensive", "0", "0", "0.1", "-0.1", "-150"}
           ]

    assert digits(allocation.unassigned.market_value) == "300"
    assert digits(allocation.unassigned.actual_weight) == "0.2"
    assert [%{security_name: "Loose Equity"}] = allocation.unassigned.positions
  end

  test "rolls subcategory values up into their parent and tags depth" do
    world = base_world()
    tree = tree!("Strategy")
    # The sibling is older than the children, which still stand before it.
    [growth, other] = for name <- ["Growth", "Other"], do: category!(tree, name)

    [tech, emerging] =
      for name <- ["Tech", "Emerging"], do: category!(tree, name, parent_id: growth.id)

    deposit!(world, "1000", ~D[2026-01-01])
    hold!(world, tech, "600")
    hold!(world, emerging, "400")
    put_targets!(world, [{growth, "0.5"}, {other, "0.5"}])

    allocation = read!(world, tree)

    assert for(
             row <- allocation.categories,
             do:
               {row.name, row.parent_id, row.depth, digits(row.own_market_value),
                digits(row.market_value), digits(row.actual_weight), digits(row.drift_value),
                for(
                  position <- row.positions,
                  do:
                    {position.security_name, digits(position.market_value),
                     digits(position.weight)}
                )}
           ) == [
             # category, parent, depth, held in it, held below it too, share,
             # drift in EUR, its own positions
             {"Growth", nil, 0, "0", "1000", "1", "500", []},
             {"Tech", growth.id, 1, "600", "600", "0.6", nil, [{"Tech fund", "600", "0.6"}]},
             {"Emerging", growth.id, 1, "400", "400", "0.4", nil,
              [{"Emerging fund", "400", "0.4"}]},
             {"Other", nil, 0, "0", "0", "0", "-500", []}
           ]
  end

  test "returns not_found for an unknown classification" do
    assert {:error, :not_found} = Allocation.for_portfolio(base_world().portfolio.id, 999_999)
  end

  # A portfolio nobody stored: nothing is held, and nothing is divided by the
  # empty basis (issue #335).
  test "an empty basis reads 0 on every row" do
    {:ok, allocation} = Allocation.for_portfolio(999_999, tree!("Strategy").id)

    assert allocation.categories == []

    assert for(
             value <- [
               allocation.total_value,
               allocation.cash.market_value,
               allocation.cash.actual_weight,
               allocation.cash.target_weight
             ],
             do: digits(value)
           ) == ["0", "0", "0", "0"]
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
  # - With no view (Gesamt), the SOLL side is the portfolio-wide plan's.
  # - A named view loads ONLY its own (view, classification) plan: its category
  #   and position targets, its cash target, its top_level_target_sum.
  # - A category that has no in-scope value and no target in the active plan is
  #   not rendered, even when another plan carries a target for it (ghost row).
  # - An active view with no plan for the classification yields an IST-only
  #   result: no targets, no cash target, top_level_target_sum 0, has_plan false.
  test "the plan compared is the view's own, whatever the other plans say" do
    world = base_world()
    tree = tree!("Strategy")
    [core, satellite] = for name <- ["Core", "Satellite"], do: category!(tree, name)
    deposit!(world, "600", ~D[2026-01-01])
    hold!(world, core, "Held fund", "600")
    wanted = create_security!(name: "Wanted fund", ticker: nil)
    assign!(wanted, core)

    put_targets!(world, [{core, "0.5"}, {satellite, "0.3"}])
    cash_target!(world, "0.2")

    own_cash = view!("Own cash", :all)
    put_targets!(world, [{core, "0.6"}, {satellite, "0.35"}], view: own_cash)
    cash_target!(world, "0.05", view: own_cash.id)

    core_only = view!("Core only", :all)
    put_targets!(world, [{core, "1"}], view: core_only)

    a_position = view!("A position", :all)
    put_targets!(world, [{core, wanted, "0.4"}], view: a_position)

    held = ["Held fund"]

    plans = [
      # view, has a plan, sum, the cash row's target,
      # the rows: category, target, positions
      {"no view", [], true, "1", "0.2", [{"Core", "0.5", held}, {"Satellite", "0.3", []}]},
      {"view nil", [view: nil], true, "1", "0.2",
       [{"Core", "0.5", held}, {"Satellite", "0.3", []}]},
      {"own categories and cash", [view: own_cash.id], true, "1", "0.05",
       [{"Core", "0.6", held}, {"Satellite", "0.35", []}]},
      {"one category", [view: core_only.id], true, "1", nil, [{"Core", "1", held}]},
      {"one position", [view: a_position.id], true, "0.4", nil,
       [{"Core", "0.4", held ++ ["Wanted fund"]}]},
      {"no plan", [view: view!("No plan", :all).id], false, "0", nil, [{"Core", false, held}]}
    ]

    for {name, opts, _has_plan, _sum, _cash, _rows} = plan <- plans do
      allocation = read!(world, tree, opts)

      # What is held is the same under each of them.
      assert {name, digits(allocation.total_value), digits(row(allocation, core).market_value)} ==
               {name, "600", "600"}

      rows =
        for row <- allocation.categories do
          {row.name, row.has_target && digits(row.target_weight),
           Enum.map(row.positions, & &1.security_name)}
        end

      assert {name, opts, allocation.has_plan, digits(allocation.top_level_target_sum),
              digits(allocation.cash.drift_target_weight), rows} == plan
    end
  end

  # User story (ADR-0040 and its amendment of 2026-12-05; #709, #1484,
  # findings R-003 and R-027):
  # As a portfolio maintainer (and the agent I connect over the API and MCP)
  # who leaves a parent category blank, steers a cash quote beside the
  # categories or leaves a part of the plan open,
  # I want the allocation to sum my plan as the plan editor does, to take the
  # cash target as a share of the whole, and to measure the categories against
  # the portion they are given,
  # so that a portfolio held exactly on plan reads a drift of 0 on every row
  # and a deviation is my portfolio's, never an artifact of the gap.
  #
  # Acceptance criteria:
  # - `total_value` is the securities and the counting cash. The cash row's
  #   drift is its actual weight minus its stored target, in every plan; the
  #   cash target is never scaled.
  # - `top_level_target_sum` S is the root categories' effective targets plus
  #   the cash target c; `unallocated_remainder` is 1 minus it, never below 0;
  #   `deep_target_sum` is it without the cash target.
  # - A blank parent's target is the sum of its children's effective targets
  #   (`target_source` `:children`), below the top level too; a stored weight
  #   reads `:own`, a position sum `:positions`, a category without a target
  #   nil. A parent's own weight counts, and `child_target_sum` shows the
  #   other figure beside it.
  # - Where S is above 0 and below 1 and the categories carry S − c, a target
  #   t is compared as t × (1 − c) / (S − c), `drift_basis`
  #   "allocated_portion"; without a cash target that is t / S. Any other plan
  #   compares t itself, "full_plan", holdings without a target included.
  # - `target_weight` is the target as typed; `drift_target_weight` is the one
  #   the drift was measured against, nil on a row without a target.
  # - The amendment's worked examples hold as exact decimals.
  test "a plan that leaves nothing open compares the targets as typed" do
    plans = [
      {"with a cash target", {[{"Core", "600", "0.6"}, {"Satellite", "320", "0.35"}], "0.05"},
       {"1", "0", "0.95"},
       [
         # category, target's source, target, its children's sum, held,
         # compared with, drift, drift in EUR
         {"Core", :own, "0.6", nil, "0.6", "0.6", "0", "0"},
         {"Satellite", :own, "0.35", nil, "0.32", "0.35", "-0.03", "-30"}
         # the cash row: target, held, compared with, drift, drift in EUR
       ], {"0.05", "0.08", "0.05", "0.03", "30"}},
      {"beside a holding it does not name",
       {[{"Core", "500", "0.6"}, {"Satellite", "400", "0.4"}, {"Other", "100", nil}], nil},
       {"1", "0", "1"},
       [
         {"Core", :own, "0.6", nil, "0.5", "0.6", "-0.1", "-100"},
         {"Satellite", :own, "0.4", nil, "0.4", "0.4", "0", "0"},
         {"Other", nil, false, nil, "0.1", nil, nil, nil}
       ], {false, "0", nil, nil, nil}},
      {"example 1: a blank parent, held on plan",
       {[
          {"Core", "600", "0.6"},
          {"Satellite", nil, nil},
          {"Satellite/One", "250", "0.25"},
          {"Satellite/Two", "150", "0.15"}
        ], nil}, {"1", "0", "1"},
       [
         {"Core", :own, "0.6", nil, "0.6", "0.6", "0", "0"},
         {"Satellite", :children, "0.4", "0.4", "0.4", "0.4", "0", "0"},
         {"One", :own, "0.25", nil, "0.25", "0.25", "0", "0"},
         {"Two", :own, "0.15", nil, "0.15", "0.15", "0", "0"}
       ], {false, "0", nil, nil, nil}},
      {"example 2: a blank parent beside a cash target, held on plan",
       {[
          {"Invested", nil, nil},
          {"Invested/Core", "500", "0.5"},
          {"Invested/Satellite", "100", "0.1"}
        ], "0.4"}, {"1", "0", "0.6"},
       [
         {"Invested", :children, "0.6", "0.6", "0.6", "0.6", "0", "0"},
         {"Core", :own, "0.5", nil, "0.5", "0.5", "0", "0"},
         {"Satellite", :own, "0.1", nil, "0.1", "0.1", "0", "0"}
       ], {"0.4", "0.4", "0.4", "0", "0"}},
      {"example 3: only the cash has a target, which no gap divides",
       {[{"Core", "920", nil}], "0.05"}, {"0.05", "0.95", "0"},
       [{"Core", nil, false, nil, "0.92", nil, nil, nil}],
       {"0.05", "0.08", "0.05", "0.03", "30"}},
      {"above 100 %", {[{"Core", "900", "0.9"}], "0.2"}, {"1.1", "0", "0.9"},
       [{"Core", :own, "0.9", nil, "0.9", "0.9", "0", "0"}],
       {"0.2", "0.1", "0.2", "-0.1", "-100"}},
      {"a parent's own weight over its children's, a blank one below it, an unheld 0 %",
       {[
          {"Root", nil, "1"},
          {"Root/Mid", nil, nil},
          {"Root/Mid/One", "700", "0.6"},
          {"Root/Mid/Two", "300", "0.3"},
          {"Rest", nil, "0"}
        ], nil}, {"1", "0", "1"},
       [
         {"Root", :own, "1", "0.9", "1", "1", "0", "0"},
         {"Mid", :children, "0.9", "0.9", "1", "0.9", "0.1", "100"},
         {"One", :own, "0.6", nil, "0.7", "0.6", "0.1", "100"},
         {"Two", :own, "0.3", nil, "0.3", "0.3", "0", "0"},
         {"Rest", :own, "0", nil, "0", "0", "0", "0"}
       ], {false, "0", nil, nil, nil}}
    ]

    assert_plans(plans, "full_plan")
  end

  test "a plan short of 100 % compares the targets scaled to the portion they share" do
    plans = [
      {"without a cash target", {[{"Core", "600", "0.5"}, {"Satellite", "400", "0.3"}], nil},
       {"0.8", "0.2", "0.8"},
       [
         # category, target's source, target, its children's sum, held,
         # compared with, drift, drift in EUR
         {"Core", :own, "0.5", nil, "0.6", "0.625", "-0.025", "-25"},
         {"Satellite", :own, "0.3", nil, "0.4", "0.375", "0.025", "25"}
         # the cash row: target, held, compared with, drift, drift in EUR
       ], {false, "0", nil, nil, nil}},
      {"example 4: the category fills what the cash target leaves",
       {[{"Core", "950", "0.55"}], "0.05"}, {"0.6", "0.4", "0.55"},
       [{"Core", :own, "0.55", nil, "0.95", "0.95", "0", "0"}],
       {"0.05", "0.05", "0.05", "0", "0"}},
      {"example 5: two equal halves", {[{"A", "500", "0.3"}, {"B", "500", "0.3"}], nil},
       {"0.6", "0.4", "0.6"},
       [
         {"A", :own, "0.3", nil, "0.5", "0.5", "0", "0"},
         {"B", :own, "0.3", nil, "0.5", "0.5", "0", "0"}
       ], {false, "0", nil, nil, nil}},
      # All 34 digits a division keeps: nothing is rounded on the way.
      {"a division that does not end, beside a holding it does not name",
       {[{"A", "300", "0.3"}, {"B", "400", "0.4"}, {"Idle", "200", nil}], nil},
       {"0.7", "0.3", "0.7"},
       [
         {"A", :own, "0.3", nil, "0.3", "0.4285714285714285714285714285714286",
          "-0.1285714285714285714285714285714286", "-128.5714285714285714285714285714286"},
         {"B", :own, "0.4", nil, "0.4", "0.5714285714285714285714285714285714",
          "-0.1714285714285714285714285714285714", "-171.4285714285714285714285714285714"},
         {"Idle", nil, false, nil, "0.2", nil, nil, nil}
       ], {false, "0.1", nil, nil, nil}},
      {"a blank parent over a position's target",
       {[{"Top", nil, nil}, {"Top/Sub", "900", {:position, "0.8"}}], "0.1"},
       {"0.9", "0.1", "0.8"},
       [
         {"Top", :children, "0.8", "0.8", "0.9", "0.9", "0", "0"},
         {"Sub", :positions, "0.8", nil, "0.9", "0.9", "0", "0"}
       ], {"0.1", "0.1", "0.1", "0", "0"}},
      {"the smallest weight a plan can hold", {[{"Core", "1000", "0.000001"}], nil},
       {"0.000001", "0.999999", "0.000001"},
       [{"Core", :own, "0.000001", nil, "1", "1", "0", "0"}], {false, "0", nil, nil, nil}}
    ]

    assert_plans(plans, "allocated_portion")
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
  test "a held category without a target drifts nowhere; one with a stored 0 % drifts by its weight" do
    legacy = fn target ->
      {world, tree} =
        plan_world!(
          [{"Core", "460", "0.5"}, {"Other", "460", "0.5"}, {"Legacy", "80", target}],
          nil
        )

      [core, _other, row] = read!(world, tree).categories
      # Beside it nothing changes: −40 at 46 a unit.
      assert {digits(core.drift_weight), digits(core.drift_value)} == {"-0.04", "-40"}
      assert [%{rebalance_quantity: quantity}] = core.positions
      assert digits(quantity, 4) == "-0.8696"
      refute Allocation.off_target?(core)

      [position] = row.positions

      {row.has_target, row.target_source, digits(row.target_weight),
       digits(row.drift_target_weight), digits(row.drift_weight), digits(row.drift_value),
       {digits(position.drift_weight), digits(position.drift_value),
        digits(position.rebalance_quantity)}, Allocation.drift_at_least?(row, Decimal.new("0")),
       Allocation.off_target?(row)}
    end

    # has a target, its source, target, compared with, drift, drift in EUR,
    # its position's (own drift, share of the drift, hint), selected by the
    # threshold 0, by the one for off target
    assert %{"no target" => legacy.(nil), "0 %" => legacy.("0")} == %{
             "no target" => {false, nil, "0", nil, nil, nil, {nil, nil, nil}, false, false},
             # The whole holding: 80 at 8 a unit is the 10 units held.
             "0 %" => {true, :own, "0", "0", "0.08", "80", {nil, "80", "10"}, true, true}
           }
  end

  test "the cash row has a target where one is stored, a stored 0 included, and no drift without one" do
    {world, tree} = plan_world!([{"Core", "920", "1"}], nil)

    cash = fn target ->
      if target, do: cash_target!(world, target)
      cash = read!(world, tree).cash

      {digits(cash.market_value), digits(cash.actual_weight), cash.has_target,
       digits(cash.target_weight), digits(cash.drift_target_weight), digits(cash.drift_weight),
       digits(cash.drift_value), Allocation.off_target?(cash)}
    end

    # cash, share, has a target, target, compared with, drift, drift in EUR,
    # off target
    assert for(target <- [nil, "0", "0.05"], do: {target, cash.(target)}) == [
             {nil, {"80", "0.08", false, "0", nil, nil, nil, false}},
             {"0", {"80", "0.08", true, "0", "0", "0.08", "80", true}},
             {"0.05", {"80", "0.08", true, "0.05", "0.05", "0.03", "30", false}}
           ]
  end

  test "without a plan no row has a target or a drift" do
    {world, tree} = plan_world!([{"Core", "920", nil}], nil)
    allocation = read!(world, tree)

    refute allocation.has_plan
    assert digits(allocation.top_level_target_sum) == "0"
    assert digits(allocation.unallocated_remainder) == "1"

    assert [core] = allocation.categories
    refute core.has_target
    assert digits(core.target_weight) == "0"
    assert {core.drift_weight, core.drift_value} == {nil, nil}
    assert [%{drift_value: nil, rebalance_quantity: nil, quantity: quantity}] = core.positions
    assert digits(quantity) == "10"

    refute allocation.cash.has_target
    assert {allocation.cash.drift_weight, allocation.cash.drift_value} == {nil, nil}
  end
end
