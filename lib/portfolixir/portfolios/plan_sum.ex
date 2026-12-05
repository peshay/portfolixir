defmodule Portfolixir.Portfolios.PlanSum do
  @moduledoc """
  What a target plan sums to, and what each category's target is: the one
  computation behind the plan editor's Σ, the allocation read
  (`Portfolixir.Portfolios.Allocation`) and everything served from it
  (ADR-0040, amendment of 2026-12-05, points 1 to 3).

  Pure: the caller loads the plan and hands it over as data. Weights are
  fractions of the whole portfolio (`1` is 100 %), as they are stored.

  ## A category's effective target

  Three sources, in this order:

  1. `:positions` — the sum of the category's position rows, where it has any
     (ADR-0030 §2);
  2. `:own` — its own stored weight, an explicit `0` included;
  3. `:children` — the sum of its children's effective targets, where at
     least one child has one.

  A category with none of the three has no target. A parent whose own weight
  and whose children's sum disagree counts with its own weight; the
  children's sum is answered beside it in `child_sums`.

  ## The plan's sum

  The root categories' effective targets (`category_sum`) plus the cash
  target. Where cash is distributed into the categories (the currency tree,
  #407) the cash target is inside them already and is not added. The
  remainder is 100 % minus the sum, and `0` where the sum is above it
  (ADR-0040 §1, §3).

  A category that no root reaches (a parent outside the list, a cycle) keeps
  the target its own rows give it and never counts into the sum, as it never
  shows in the tree.
  """

  @zero Decimal.new("0")
  @one Decimal.new("1")

  @type source :: :positions | :own | :children
  @type category_id :: term()

  @type t :: %{
          targets: %{category_id() => %{weight: Decimal.t(), source: source()}},
          child_sums: %{category_id() => Decimal.t()},
          category_sum: Decimal.t(),
          sum: Decimal.t(),
          remainder: Decimal.t()
        }

  @doc """
  Sums a plan.

  - `categories`: the tree, each entry with `id` and `parent_id` (`nil` for a
    root);
  - `own_weights`: `%{category_id => weight}`, the stored category rows;
  - `position_sums`: `%{category_id => sum}`, one entry per category that has
    position rows;
  - `cash_target`: the cash target, or `nil` where none is stored;
  - `opts[:cash_distributed]`: `true` where cash sits inside the categories
    (the currency tree), so the cash target is not added. Default `false`.

  Answers `targets` (only the categories that have one, each with its
  `weight` and `source`), `child_sums` (per parent, the sum of its direct
  children's effective targets, only where a child has one), `category_sum`
  (the roots' effective targets), `sum` and `remainder`.
  """
  @spec compute(
          Enumerable.t(),
          %{category_id() => Decimal.t()},
          %{category_id() => Decimal.t()},
          Decimal.t() | nil,
          keyword()
        ) :: t()
  def compute(categories, own_weights, position_sums, cash_target, opts \\ []) do
    children_by_parent =
      categories
      |> Enum.group_by(& &1.parent_id, & &1.id)
      |> Map.new(fn {parent_id, ids} -> {parent_id, Enum.uniq(ids)} end)

    plan = %{children: children_by_parent, own: own_weights, positions: position_sums}

    resolved =
      Enum.reduce(categories, %{}, fn category, acc ->
        resolve(category.id, plan, acc, MapSet.new())
      end)

    targets = for {id, %{} = target} <- resolved, into: %{}, do: {id, target}
    roots = Map.get(children_by_parent, nil, [])
    category_sum = sum_of(roots, targets) || @zero

    sum =
      if Keyword.get(opts, :cash_distributed, false),
        do: category_sum,
        else: Decimal.add(category_sum, cash_target || @zero)

    %{
      targets: targets,
      child_sums: child_sums(children_by_parent, targets),
      category_sum: category_sum,
      sum: sum,
      remainder: remainder(sum)
    }
  end

  @doc "A category's effective target, or `nil` where it has none."
  @spec target(t(), category_id()) :: Decimal.t() | nil
  def target(%{targets: targets}, category_id) do
    case Map.get(targets, category_id) do
      %{weight: weight} -> weight
      nil -> nil
    end
  end

  @doc "Where a category's effective target comes from, or `nil` where it has none."
  @spec source(t(), category_id()) :: source() | nil
  def source(%{targets: targets}, category_id) do
    case Map.get(targets, category_id) do
      %{source: source} -> source
      nil -> nil
    end
  end

  @doc "Whether the plan gives a category a target, from any of the three sources."
  @spec has_target?(t(), category_id()) :: boolean()
  def has_target?(%{targets: targets}, category_id), do: Map.has_key?(targets, category_id)

  # Post-order with a memo: a category's children are resolved before it, and
  # each category once. `path` holds the categories above the one in hand, so
  # a cycle ends at its first repeat instead of recursing.
  defp resolve(category_id, plan, resolved, path) do
    cond do
      Map.has_key?(resolved, category_id) ->
        resolved

      MapSet.member?(path, category_id) ->
        resolved

      true ->
        children = Map.get(plan.children, category_id, [])
        path = MapSet.put(path, category_id)
        resolved = Enum.reduce(children, resolved, &resolve(&1, plan, &2, path))
        Map.put(resolved, category_id, effective(category_id, children, plan, resolved))
    end
  end

  defp effective(category_id, children, plan, resolved) do
    cond do
      weight = Map.get(plan.positions, category_id) ->
        %{weight: weight, source: :positions}

      weight = Map.get(plan.own, category_id) ->
        %{weight: weight, source: :own}

      weight = sum_of(children, resolved) ->
        %{weight: weight, source: :children}

      true ->
        nil
    end
  end

  defp child_sums(children_by_parent, targets) do
    for {parent_id, children} <- children_by_parent,
        not is_nil(parent_id),
        sum = sum_of(children, targets),
        into: %{},
        do: {parent_id, sum}
  end

  # nil when none of the categories has a target, so "no target" and "a sum
  # of 0" stay apart.
  defp sum_of(category_ids, targets) do
    Enum.reduce(category_ids, nil, fn id, acc ->
      case Map.get(targets, id) do
        %{weight: weight} -> Decimal.add(acc || @zero, weight)
        nil -> acc
      end
    end)
  end

  defp remainder(sum) do
    remainder = Decimal.sub(@one, sum)
    if Decimal.gt?(remainder, @zero), do: remainder, else: @zero
  end
end
