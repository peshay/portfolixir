defmodule Portfolixir.Engines.BucketResolutionTest do
  # Pure engine — no DB, no Repo. Plain ExUnit (ADR-0018, architecture D2/P3).
  use ExUnit.Case, async: true

  alias Portfolixir.Engines.BucketResolution

  @holdings [
    %{ref: :a, buckets: [1]},
    %{ref: :b, buckets: [2]},
    %{ref: :c, buckets: [1, 2]},
    %{ref: :d, buckets: []}
  ]

  defp refs(holdings), do: Enum.map(holdings, & &1.ref)

  # User story:
  # As a local portfolio maintainer,
  # I want a position's effective buckets to come from its own override when set
  # and otherwise from its depot's default set, with "explicit-empty" distinct
  # from "inherit",
  # so that tag assignment is predictable and an empty override is never confused
  # with inheriting the depot defaults (ADR-0018).
  test "a position's own buckets replace its depot's, a deliberate none included" do
    for {override, expected} <- [
          {:inherit, [1, 2]},
          {:explicit_empty, []},
          {{:explicit, [3]}, [3]}
        ] do
      assert {override, BucketResolution.effective_position_buckets(override, [1, 2])} ==
               {override, expected}
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a view to select holdings by an include set (or all) minus an exclude
  # set, with exclude always winning, whether one holding or a list is asked for,
  # so that every analytic scopes to a slice of my wealth by one rule without
  # ever double-counting the single holding universe (ADR-0018, #444).
  test "a view holds what it includes and does not exclude, asked of a list or of one holding" do
    for {view, expected} <- [
          {%{include: :all, exclude: []}, [:a, :b, :c, :d]},
          {%{include: [1], exclude: []}, [:a, :c]},
          {%{include: [2], exclude: []}, [:b, :c]},
          {%{include: [1, 2], exclude: []}, [:a, :b, :c]},
          {%{include: [], exclude: []}, []},
          {%{include: :all, exclude: [2]}, [:a, :d]},
          {%{include: [1], exclude: [2]}, [:a]},
          {%{include: [1], exclude: [1]}, []}
        ] do
      listed = BucketResolution.holdings_matching_view(view, @holdings)
      asked = Enum.filter(@holdings, &BucketResolution.in_view?(view, &1.buckets))

      assert {view, refs(listed), refs(asked)} == {view, expected, expected}
    end
  end

  test "a view is always a subset of the universe and holds nothing twice" do
    for include <- [:all, [1], [2], [1, 2], [1, 1], []], exclude <- [[], [1], [2], [1, 2]] do
      view = %{include: include, exclude: exclude}
      kept = refs(BucketResolution.holdings_matching_view(view, @holdings))

      assert {view, kept -- refs(@holdings)} == {view, []}
    end
  end

  # User story:
  # As a local portfolio maintainer reading a per-bucket breakdown,
  # I want overlapping buckets to be representable as overlapping groups that are
  # never summed as a partition,
  # so that a holding carrying two buckets is shown under both without inflating
  # the single-count total (ADR-0018 double-count guard).
  test "a holding of two buckets stands in the group of each" do
    groups = BucketResolution.group_by_bucket(@holdings)

    assert Map.new(groups, fn {bucket, holdings} -> {bucket, refs(holdings)} end) ==
             %{1 => [:a, :c], 2 => [:b, :c]}
  end
end
