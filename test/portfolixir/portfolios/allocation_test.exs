defmodule Portfolixir.Portfolios.AllocationTest do
  # The allocation's rows and what a plan makes of them. How the targets of a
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
  alias Portfolixir.Classifications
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
  end

  # User story (ADR-0040, amendment of 2026-12-05, points 4 to 6):
  # As the operator whose plan is short of 100 % and weighs single positions,
  # I want a position's target scaled as its category's,
  # so that the positions of a category add up to the row above them.
  #
  # Acceptance criteria:
  # - A position's target t is compared as t × (1 − c) / (S − c), c the cash
  #   target and S the plan's sum, held or not; `drift_target_weight` names
  #   the figure, and those of a category add up to its own.
  # - The cash target is not scaled.
  test "a position's target is scaled as its category's, held and not held alike" do
    world = base_world()
    deposit!(world, "1000", ~D[2026-01-01])
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    first = hold!(world, core, "First", "480")
    second = hold!(world, core, "Second", "160")
    third = create_security!(name: "Third", ticker: nil)
    assign!(third, core)

    # S is 0.7, so each target counts × 0.8 / 0.5.
    put_targets!(world, [{core, first, "0.3"}, {core, second, "0.1"}, {core, third, "0.1"}])

    cash_target!(world, "0.2")

    allocation = read!(world, tree)
    assert digits(allocation.top_level_target_sum) == "0.7"
    assert allocation.drift_basis == "allocated_portion"

    assert [row] = allocation.categories

    assert {digits(row.target_weight), digits(row.drift_target_weight), digits(row.drift_weight)} ==
             {"0.5", "0.8", "-0.16"}

    assert for(
             position <- row.positions,
             do:
               {position.security_name, digits(position.target_weight),
                digits(position.drift_target_weight), digits(position.drift_weight),
                digits(position.drift_value)}
           ) == [
             # position, target, compared with, drift, drift in EUR
             {"First", "0.3", "0.48", "0", "0"},
             {"Second", "0.1", "0.16", "0", "0"},
             {"Third", "0.1", "0.16", "-0.16", "-160"}
           ]

    assert {digits(allocation.cash.drift_target_weight), digits(allocation.cash.drift_weight)} ==
             {"0.2", "0.16"}
  end
end
