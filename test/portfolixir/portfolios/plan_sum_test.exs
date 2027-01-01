defmodule Portfolixir.Portfolios.PlanSumTest do
  use ExUnit.Case, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Portfolios.PlanSum

  # User story (Sprint 37 A1; #1484, finding R-003; ADR-0040, amendment of
  # 2026-12-05, points 1 to 3):
  # As the operator who writes a plan in the editor and reads it on a dashboard,
  # and as the agent reading it over the API,
  # I want one function to say what a plan sums to and what each category's
  # target is,
  # so that the editor's Σ and the allocation read cannot name two sums for
  # one plan.
  #
  # Acceptance criteria:
  # - A category's effective target is the sum of its position rows where it
  #   has any, else its own weight where one is stored (an explicit 0
  #   included), else the sum of its children's effective targets where at
  #   least one child has one; with none of the three it has no target. The
  #   answer names the source: `:positions`, `:own`, `:children` or nil.
  # - The plan's sum is the root categories' effective targets plus the cash
  #   target; where cash is distributed into the categories (the currency
  #   tree, #407) the cash target is not added.
  # - The remainder is 100 % minus the sum, and 0 where the sum is above it.
  # - A parent whose own weight and whose children's sum disagree counts with
  #   its own weight, and its children's sum is answered beside it.

  # The weights are fractions of the whole: "0.6" is 60 %. A tree names each
  # category with its parent, `nil` for a root; `targets` and `child_sums` name
  # the categories that have one.
  @targets [
    %{
      plan: "a blank parent counts with its children (R-003)",
      tree: [core: nil, satellite: nil, growth: :satellite, value: :satellite],
      own: [core: "0.6", growth: "0.25", value: "0.15"],
      targets: %{
        core: {"0.6", :own},
        satellite: {"0.4", :children},
        growth: {"0.25", :own},
        value: {"0.15", :own}
      },
      child_sums: %{satellite: "0.4"},
      sum: "1",
      remainder: "0"
    },
    %{
      plan: "positions win over the own weight, the own weight over the children",
      tree: [core: nil, world: :core, bonds: nil, state: :bonds, bare: nil],
      own: [core: "0.5", world: "0.2", bonds: "0.3", state: "0.1"],
      positions: [core: "0.35"],
      targets: %{
        core: {"0.35", :positions},
        world: {"0.2", :own},
        bonds: {"0.3", :own},
        state: {"0.1", :own}
      },
      child_sums: %{core: "0.2", bonds: "0.1"},
      sum: "0.65",
      remainder: "0.35"
    },
    %{
      plan: "an explicit 0 is a weight of its own and stops the children",
      tree: [core: nil, world: :core],
      own: [core: "0", world: "0.7"],
      targets: %{core: {"0", :own}, world: {"0.7", :own}},
      child_sums: %{core: "0.7"},
      sum: "0",
      remainder: "1"
    },
    %{
      plan: "blank levels are reached through, up to each stored weight",
      tree: [
        core: nil,
        shares: :core,
        world: :shares,
        sector: :shares,
        chips: :sector,
        gold: :core
      ],
      own: [world: "0.1", sector: "0.2", chips: "0.9", gold: "0.3"],
      targets: %{
        core: {"0.6", :children},
        shares: {"0.3", :children},
        world: {"0.1", :own},
        sector: {"0.2", :own},
        chips: {"0.9", :own},
        gold: {"0.3", :own}
      },
      child_sums: %{core: "0.6", shares: "0.3", sector: "0.9"},
      sum: "0.6",
      remainder: "0.4"
    },
    %{
      plan: "a child steered by its positions counts into its blank parent",
      tree: [core: nil, world: :core],
      own: [],
      positions: [world: "0.8"],
      targets: %{core: {"0.8", :children}, world: {"0.8", :positions}},
      child_sums: %{core: "0.8"},
      sum: "0.8",
      remainder: "0.2"
    },
    %{
      plan: "without a weight anywhere no category has a target",
      tree: [core: nil, world: :core],
      own: [],
      targets: %{},
      child_sums: %{},
      sum: "0",
      remainder: "1"
    },
    # `lost` hangs under a parent that is not in the tree; the last two name
    # each other.
    %{
      plan: "a category no root reaches keeps its target and never counts",
      tree: [core: nil, lost: :gone, hen: :egg, egg: :hen],
      own: [core: "0.4", lost: "0.3"],
      targets: %{core: {"0.4", :own}, lost: {"0.3", :own}},
      child_sums: %{},
      sum: "0.4",
      remainder: "0.6"
    }
  ]

  test "each category's target comes from its positions, its own weight or its children" do
    read =
      for row <- @targets do
        plan = PlanSum.compute(tree(row.tree), weights(row.own), weights(row[:positions]), nil)

        targets =
          for {id, _parent} <- row.tree,
              PlanSum.has_target?(plan, id),
              into: %{},
              do: {id, {digits(PlanSum.target(plan, id)), PlanSum.source(plan, id)}}

        child_sums =
          for {id, _parent} <- row.tree,
              sum = plan.child_sums[id],
              into: %{},
              do: {id, digits(sum)}

        row
        |> Map.take([:plan, :tree, :own, :positions])
        |> Map.merge(%{
          targets: targets,
          child_sums: child_sums,
          sum: digits(plan.sum),
          remainder: digits(plan.remainder)
        })
      end

    assert read == @targets

    bare = PlanSum.compute(tree(bare: nil), %{}, %{}, nil)
    assert {PlanSum.target(bare, :bare), PlanSum.source(bare, :bare)} == {nil, nil}
  end

  # The plan, its tree, the own weights, the cash target, what is said about
  # cash, then the categories' sum, the plan's sum and the remainder.
  @sums [
    {"cash beside a blank parent of 50 and 10 (#1484)",
     [core: nil, world: :core, satellite: :core], [world: "0.5", satellite: "0.1"], "0.4", [],
     {"0.6", "1", "0"}},
    {"cash is added", [core: nil], [core: "0.9"], "0.05", [], {"0.9", "0.95", "0.05"}},
    {"cash inside the categories is not added", [core: nil], [core: "0.9"], "0.05",
     [cash_distributed: true], {"0.9", "0.9", "0.1"}},
    {"a cash target alone", [core: nil, world: :core], [], "0.05", [], {"0", "0.05", "0.95"}},
    {"above 100 % nothing remains", [core: nil, satellite: nil], [core: "0.7", satellite: "0.5"],
     nil, [], {"1.2", "1.2", "0"}},
    {"no category at all", [], [], nil, [], {"0", "0", "1"}}
  ]

  test "the plan sums its roots and the cash target, and names what remains" do
    read =
      for {label, tree, own, cash, opts, _expected} <- @sums do
        plan = PlanSum.compute(tree(tree), weights(own), %{}, cash && Decimal.new(cash), opts)
        {label, {digits(plan.category_sum), digits(plan.sum), digits(plan.remainder)}}
      end

    assert read == for({label, _, _, _, _, expected} <- @sums, do: {label, expected})
  end

  defp tree(categories), do: for({id, parent} <- categories, do: %{id: id, parent_id: parent})

  defp weights(nil), do: %{}
  defp weights(rows), do: Map.new(rows, fn {id, weight} -> {id, Decimal.new(weight)} end)
end
