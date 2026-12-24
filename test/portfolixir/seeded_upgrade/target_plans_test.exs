defmodule Portfolixir.SeededUpgrade.TargetPlansTest do
  # ADR-0020 (#464): the migration that made plans of the target weights a
  # portfolio had one set of, and moved the portfolio's cash target onto a
  # plan, run over the rows an instance of June 2026 holds
  # (docs/development/guide.md, "Upgrade migrations over legacy rows").
  # Every name and weight is synthetic.
  #
  # async: false -- see Portfolixir.SeededUpgrade, "Where the cases run".
  use ExUnit.Case, async: false

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.SeededUpgrade

  @moduletag :seeded_upgrade

  # The migration before the plans, and the plans' own.
  @before_plans 20_260_620_120_000
  @plans 20_260_620_130_000

  # User story:
  # As the maintainer rolling out view-bound SOLL plans (ADR-0020),
  # I want the migration to carry my existing global targets and cash target
  # into the Gesamt plan with no loss,
  # so that my current setup simply appears under "Gesamt" and nothing is
  # dropped.
  #
  # Acceptance criteria:
  # - A portfolio gets one plan of the whole portfolio (no view) per tree it
  #   has targets in; each target stands in its own portfolio's and tree's,
  #   at the weight it had.
  # - A stored cash target, 0 included, stands on a plan of the whole
  #   portfolio without a tree; a portfolio without one gets no such plan.
  # - The migration's down leaves the targets and the cash targets as they
  #   were stored before it.
  @tag seeded_upgrade: 20_260_620_130_000
  test "the stored targets and cash targets become plans of the whole portfolio",
       %{seeded_upgrade: migration} do
    upgrade = SeededUpgrade.upgrade!(from: @before_plans, to: @plans, seed: &seed/1)
    assert upgrade.migrated == [migration]

    # portfolio, view, tree, cash target
    assert rows(upgrade, """
           SELECT p.name, plan.view_id, c.name, plan.cash_target_weight
           FROM portfolio_target_plans plan
           JOIN portfolios p ON p.id = plan.portfolio_id
           LEFT JOIN classifications c ON c.id = plan.classification_id
           ORDER BY p.name, c.name NULLS FIRST
           """) == [
             ["Legacy One", nil, nil, "0.05"],
             ["Legacy One", nil, "Regions", nil],
             ["Legacy One", nil, "Strategy", nil],
             ["Legacy Three", nil, nil, "0"],
             ["Legacy Two", nil, "Strategy", nil]
           ]

    # the plan's portfolio and tree, the target's category and weight
    assert rows(upgrade, """
           SELECT p.name, c.name, k.name, t.target_weight
           FROM portfolio_targets t
           JOIN portfolio_target_plans plan ON plan.id = t.plan_id
           JOIN portfolios p ON p.id = plan.portfolio_id
           JOIN classifications c ON c.id = plan.classification_id
           JOIN classification_categories k ON k.id = t.category_id
           ORDER BY 1, 2, 3
           """) == [
             ["Legacy One", "Regions", "Europe", "1"],
             ["Legacy One", "Strategy", "Core", "0.6"],
             ["Legacy One", "Strategy", "Satellite", "0.4"],
             ["Legacy Two", "Strategy", "Core", "1"]
           ]

    assert SeededUpgrade.down!(upgrade, 1) == [migration]
    assert before_plans(upgrade) == upgrade.seeded
  end

  defp seed(db) do
    [one, two, _three] =
      for {name, cash} <- [{"Legacy One", "0.05"}, {"Legacy Two", nil}, {"Legacy Three", "0"}] do
        SeededUpgrade.insert!(db, "portfolios",
          name: name,
          base_currency_code: "EUR",
          cash_target_weight: cash && Decimal.new(cash)
        )
      end

    [strategy, regions] =
      for name <- ["Strategy", "Regions"],
          do: SeededUpgrade.insert!(db, "classifications", name: name)

    [core, satellite, europe] =
      for {tree, name} <- [{strategy, "Core"}, {strategy, "Satellite"}, {regions, "Europe"}],
          do:
            SeededUpgrade.insert!(db, "classification_categories",
              classification_id: tree,
              name: name
            )

    for {portfolio, tree, category, weight} <- [
          {one, strategy, core, "0.60"},
          {one, strategy, satellite, "0.40"},
          {one, regions, europe, "1.00"},
          {two, strategy, core, "1.00"}
        ] do
      SeededUpgrade.insert!(db, "portfolio_targets",
        portfolio_id: portfolio,
        classification_id: tree,
        category_id: category,
        target_weight: Decimal.new(weight)
      )
    end

    before_plans(db)
  end

  # Every portfolio with its cash target and its targets, as they stand
  # without plans.
  defp before_plans(db) do
    rows(db, """
    SELECT p.name, p.cash_target_weight, t.classification_id, t.category_id, t.target_weight
    FROM portfolios p LEFT JOIN portfolio_targets t ON t.portfolio_id = p.id
    ORDER BY p.id, t.id
    """)
  end

  defp rows(db, sql) do
    for row <- SeededUpgrade.query!(db, sql).rows do
      Enum.map(row, &if(is_struct(&1, Decimal), do: digits(&1), else: &1))
    end
  end
end
