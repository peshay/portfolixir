defmodule Portfolixir.Portfolios.PlanSumTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Portfolios.PlanSum

  # User story (Sprint 37 A1; #1484, finding R-003; ADR-0040, amendment of
  # 2026-12-05, points 1 to 3):
  # As the operator who writes a plan in the editor and reads it on Wealth,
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

  defp d(value), do: Decimal.new(value)

  defp category(id, parent_id \\ nil), do: %{id: id, parent_id: parent_id}

  # Exact, whatever the exponent: 1.00 is 1.
  defp assert_decimal(actual, expected) do
    assert %Decimal{} = actual
    assert Decimal.equal?(actual, Decimal.new(expected)), "expected #{expected}, got #{actual}"
  end

  defp assert_decimals(actual, expected) do
    assert Map.keys(actual) |> Enum.sort() == Map.keys(expected) |> Enum.sort()
    for {key, value} <- expected, do: assert_decimal(Map.fetch!(actual, key), value)
  end

  describe "compute/5" do
    test "R-003: a blank parent counts with its children, so Core 60 over Satellite 25 + 15 sums to 100 %" do
      categories = [category(1), category(2), category(3, 2), category(4, 2)]
      own = %{1 => d("0.6"), 3 => d("0.25"), 4 => d("0.15")}

      plan = PlanSum.compute(categories, own, %{}, nil)

      assert_decimal(plan.sum, "1.00")
      assert_decimal(plan.category_sum, "1.00")
      assert_decimal(plan.remainder, "0.00")

      assert_decimal(PlanSum.target(plan, 2), "0.40")
      assert PlanSum.source(plan, 2) == :children
      assert PlanSum.source(plan, 1) == :own
      assert PlanSum.source(plan, 3) == :own
      assert_decimals(plan.child_sums, %{2 => d("0.40")})
    end

    test "#1484: a blank parent over Core 50 and Satellite 10 with cash 40 sums to 100 %" do
      categories = [category(1), category(2, 1), category(3, 1)]
      own = %{2 => d("0.5"), 3 => d("0.1")}

      plan = PlanSum.compute(categories, own, %{}, d("0.4"))

      assert_decimal(plan.category_sum, "0.6")
      assert_decimal(plan.sum, "1.0")
      assert_decimal(plan.remainder, "0.0")
      assert_decimal(PlanSum.target(plan, 1), "0.6")
      assert PlanSum.source(plan, 1) == :children
    end

    test "the sources take precedence in the order positions, own, children" do
      categories = [category(1), category(2, 1), category(3), category(4, 3), category(5)]
      own = %{1 => d("0.5"), 2 => d("0.2"), 3 => d("0.3"), 4 => d("0.1")}
      positions = %{1 => d("0.35")}

      plan = PlanSum.compute(categories, own, positions, nil)

      # Positions win over the stored weight (ADR-0030 §2) and over children.
      assert_decimal(PlanSum.target(plan, 1), "0.35")
      assert PlanSum.source(plan, 1) == :positions
      # A stored weight wins over the children's sum, which stays beside it.
      assert_decimal(PlanSum.target(plan, 3), "0.3")
      assert PlanSum.source(plan, 3) == :own
      assert_decimals(plan.child_sums, %{1 => d("0.2"), 3 => d("0.1")})
      # A category with none of the three has no target.
      assert PlanSum.target(plan, 5) == nil
      assert PlanSum.source(plan, 5) == nil
      refute PlanSum.has_target?(plan, 5)
      assert PlanSum.has_target?(plan, 3)

      assert_decimal(plan.sum, "0.65")
      assert_decimal(plan.remainder, "0.35")
    end

    test "an explicit 0 is a target of its own and stops the roll-up" do
      categories = [category(1), category(2, 1)]
      own = %{1 => d("0"), 2 => d("0.7")}

      plan = PlanSum.compute(categories, own, %{}, nil)

      assert_decimal(PlanSum.target(plan, 1), "0")
      assert PlanSum.source(plan, 1) == :own
      assert PlanSum.has_target?(plan, 1)
      assert_decimals(plan.child_sums, %{1 => d("0.7")})
      assert_decimal(plan.sum, "0")
      assert_decimal(plan.remainder, "1")
    end

    test "the roll-up reaches through several blank levels and stops at each stored weight" do
      categories = [
        category(1),
        category(2, 1),
        category(3, 2),
        category(4, 2),
        category(5, 4),
        category(6, 1)
      ]

      # 4 carries its own 0.2 over a child of 0.9: the 0.9 is not counted.
      own = %{3 => d("0.1"), 4 => d("0.2"), 5 => d("0.9"), 6 => d("0.3")}

      plan = PlanSum.compute(categories, own, %{}, nil)

      assert_decimal(PlanSum.target(plan, 2), "0.3")
      assert PlanSum.source(plan, 2) == :children
      assert_decimal(PlanSum.target(plan, 1), "0.6")
      assert PlanSum.source(plan, 1) == :children
      assert_decimals(plan.child_sums, %{1 => d("0.6"), 2 => d("0.3"), 4 => d("0.9")})
      assert_decimal(plan.sum, "0.6")
      assert_decimal(plan.remainder, "0.4")
    end

    test "a child steered by its positions counts into its blank parent" do
      categories = [category(1), category(2, 1)]

      plan = PlanSum.compute(categories, %{}, %{2 => d("0.8")}, nil)

      assert PlanSum.source(plan, 2) == :positions
      assert_decimal(PlanSum.target(plan, 1), "0.8")
      assert PlanSum.source(plan, 1) == :children
      assert_decimal(plan.sum, "0.8")
    end

    test "the cash target is added, except where cash is distributed into the categories" do
      categories = [category(1)]
      own = %{1 => d("0.9")}

      added = PlanSum.compute(categories, own, %{}, d("0.05"))
      assert_decimal(added.category_sum, "0.9")
      assert_decimal(added.sum, "0.95")
      assert_decimal(added.remainder, "0.05")

      distributed = PlanSum.compute(categories, own, %{}, d("0.05"), cash_distributed: true)
      assert_decimal(distributed.category_sum, "0.9")
      assert_decimal(distributed.sum, "0.9")
      assert_decimal(distributed.remainder, "0.1")
    end

    test "a cash target alone is the plan's sum, and no category has a target" do
      plan = PlanSum.compute([category(1), category(2, 1)], %{}, %{}, d("0.05"))

      assert plan.targets == %{}
      assert_decimals(plan.child_sums, %{})
      assert_decimal(plan.category_sum, "0")
      assert_decimal(plan.sum, "0.05")
      assert_decimal(plan.remainder, "0.95")
    end

    test "a sum above 100 % leaves no remainder" do
      plan =
        PlanSum.compute([category(1), category(2)], %{1 => d("0.7"), 2 => d("0.5")}, %{}, nil)

      assert_decimal(plan.sum, "1.2")
      assert_decimal(plan.remainder, "0")
    end

    test "an empty plan sums to 0 with the whole as its remainder" do
      plan = PlanSum.compute([], %{}, %{}, nil)

      assert_decimal(plan.sum, "0")
      assert_decimal(plan.remainder, "1")
      assert plan.targets == %{}
    end

    test "a category outside the tree's roots never loops and never counts into the sum" do
      # 7 hangs under a parent that is not in the list; 8 and 9 name each other.
      categories = [category(1), category(7, 99), category(8, 9), category(9, 8)]
      own = %{1 => d("0.4"), 7 => d("0.3")}

      plan = PlanSum.compute(categories, own, %{}, nil)

      assert_decimal(plan.sum, "0.4")
      assert_decimal(PlanSum.target(plan, 7), "0.3")
      assert PlanSum.target(plan, 8) == nil
      assert PlanSum.target(plan, 9) == nil
    end
  end
end
