defmodule Portfolixir.Portfolios.DriftThresholdTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Portfolios.Allocation

  defp row(drift), do: %{drift_weight: drift && Decimal.new(drift)}

  # User story (Sprint 7 closing act, two-way coverage rule for FR-37 #665):
  # As a local portfolio maintainer,
  # I want the drift threshold the agent already has as `min_drift=` to select
  # exactly the same categories when I use it on screen,
  # so that "the categories drifting more than 5 pp" means one set of rows, not
  # two that quietly disagree.
  #
  # Acceptance criteria:
  # - The predicate is ONE function, shared by the JSON serializer and the
  #   allocation page.
  # - No threshold keeps every row.
  # - The comparison is on the ABSOLUTE drift, so an underweight category is
  #   selected as readily as an overweight one.
  # - Exactly meeting the threshold is kept ("more than 5 pp" is inclusive at
  #   the boundary, as the API has always been).
  # - A category without a target carries no drift and is never selected — it
  #   has nothing to deviate from.
  test "a threshold keeps the rows whose drift meets it, in either direction" do
    for {drift, threshold, kept?} <- [
          {"0.0001", nil, true},
          {nil, nil, true},
          {"0.09", "0.05", true},
          {"-0.09", "0.05", true},
          {"0.05", "0.05", true},
          {"-0.050", "0.05", true},
          {"0.0499", "0.05", false},
          {"-0.0499", "0.05", false},
          {"0", "0", true},
          {nil, "0", false}
        ] do
      threshold = threshold && Decimal.new(threshold)

      assert {drift, threshold, Allocation.drift_at_least?(row(drift), threshold)} ==
               {drift, threshold, kept?}
    end
  end

  # Sprint 37 A3 (ADR-0023, amendment of 2026-12-05, point 4): the drift that
  # counts as off target stands beside the predicate, so the Overview's
  # widgets keep no threshold and no rule of their own.
  #
  # Acceptance criteria:
  # - The threshold is 5 pp, as a weight.
  # - `off_target?/1` is the predicate at that threshold: inclusive, on the
  #   absolute drift, and never true for a row without a drift.
  test "off target is the predicate at 5 pp, inclusive, and never a row without a drift" do
    assert Allocation.off_target_threshold() == Decimal.new("0.05")

    for {drift, off?} <- [{"0.05", true}, {"-0.08", true}, {"0.0499", false}, {nil, false}] do
      assert {drift, Allocation.off_target?(row(drift))} == {drift, off?}
    end
  end
end
