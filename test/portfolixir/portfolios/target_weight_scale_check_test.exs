defmodule Portfolixir.Portfolios.TargetWeightScaleCheckTest do
  # E25 S4, G14 (#889): the changesets bound a weight's scale, and the
  # database refuses a finer one on every writer that bypasses them.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [under_actor!: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, category!: 2, put_targets!: 2, tree!: 1]

  alias Portfolixir.Portfolios.Target
  alias Portfolixir.Portfolios.TargetPlan

  test "a raw write of a weight finer than six decimal places violates the check" do
    world = base_world(name: "Scale check")
    growth = category!(tree!("Strategy"), "Growth")
    [target] = put_targets!(world, [{growth, "0.123456"}])

    assert_raise Postgrex.Error, ~r/portfolio_targets_target_weight_scale_check/, fn ->
      under_actor!(fn ->
        Target
        |> where(id: ^target.id)
        |> Repo.update_all(set: [target_weight: Decimal.new("0.1234567")])
      end)
    end

    assert_raise Postgrex.Error, ~r/portfolio_target_plans_cash_target_weight_scale_check/, fn ->
      under_actor!(fn ->
        TargetPlan
        |> where(id: ^target.plan_id)
        |> Repo.update_all(set: [cash_target_weight: Decimal.new("0.0500001")])
      end)
    end

    assert Decimal.equal?(Repo.reload(target).target_weight, Decimal.new("0.123456"))
  end
end
