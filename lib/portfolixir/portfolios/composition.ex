defmodule Portfolixir.Portfolios.Composition do
  @moduledoc """
  What a valuation's wealth consists of: its value per asset class and all
  cash as one more part (ADR-0062, amendment of 2026-12-31, points 2 and 5).

  The parts are read from the valuation's own positions and cash total
  (`Portfolixir.Portfolios.Valuation.for_view/2`, which answers them as
  `by_asset_class`), so they add up to its `total_with_cash`: nothing is
  priced or converted a second time. A position's class is the one the
  valuation gives it, `Portfolixir.Catalog.Security.effective_asset_class/1`,
  as the built-in asset-class tree reads it. Real estate has no class and is
  no part (point 5).

  A share is a part of `total_with_cash`, below zero where the part is. Where
  that total is not above zero there is no share: a part of nothing, or of a
  debt, is no figure a reader can use.
  """

  @zero Decimal.new("0")

  @typedoc "One asset class: `asset_class` is nil for the positions without one."
  @type part :: %{
          asset_class: String.t() | nil,
          value: Decimal.t(),
          share: Decimal.t() | nil,
          position_count: non_neg_integer()
        }

  @type t :: %{
          classes: [part()],
          cash: %{value: Decimal.t(), share: Decimal.t() | nil},
          unvalued_position_count: non_neg_integer()
        }

  @doc """
  The composition of `positions` (a valuation's, each with its `asset_class`,
  `security_id`, `valued` and `market_value`) and the cash `cash`, as parts of
  `total`: the classes, the largest value first and equal ones by their code,
  the positions without a class after their equals.

  A security held in several depots is one position. One without a value is
  counted in `unvalued_position_count` and in no part, so a class whose
  positions all lack a value is not listed.
  """
  @spec by_asset_class([map()], Decimal.t(), Decimal.t()) :: t()
  def by_asset_class(positions, %Decimal{} = cash, %Decimal{} = total) do
    {valued, unvalued} = Enum.split_with(positions, & &1.valued)

    classes =
      valued
      |> Enum.group_by(& &1.asset_class)
      |> Enum.map(fn {asset_class, rows} ->
        value = Enum.reduce(rows, @zero, &Decimal.add(&2, &1.market_value))

        %{
          asset_class: asset_class,
          value: value,
          share: share(value, total),
          position_count: security_count(rows)
        }
      end)
      |> Enum.sort_by(&{is_nil(&1.asset_class), &1.asset_class})
      |> Enum.sort_by(& &1.value, {:desc, Decimal})

    %{
      classes: classes,
      cash: %{value: cash, share: share(cash, total)},
      unvalued_position_count: security_count(unvalued)
    }
  end

  @doc """
  The classes a small tile lists of `classes` (`by_asset_class/3`'s): the
  `count` largest, and the others as one part with how many classes it holds,
  their values and their shares summed. One class more than `count` is listed
  itself, since a line for it takes the same room; the others are then nil.
  """
  @spec largest([part()], pos_integer()) ::
          {[part()],
           %{class_count: pos_integer(), value: Decimal.t(), share: Decimal.t() | nil} | nil}
  def largest(classes, count) when is_integer(count) and count > 0 do
    case Enum.split(classes, count) do
      {largest, [_, _ | _] = others} ->
        {largest,
         %{class_count: length(others), value: sum(others, :value), share: sum(others, :share)}}

      _one_more_at_most ->
        {classes, nil}
    end
  end

  @doc """
  The securities of a composition: its classes' values and their shares summed,
  the share nil where no part has one.
  """
  @spec securities(t()) :: %{value: Decimal.t(), share: Decimal.t() | nil}
  def securities(%{classes: classes, cash: cash}) do
    nothing = %{value: @zero, share: cash.share && @zero}
    %{value: sum([nothing | classes], :value), share: sum([nothing | classes], :share)}
  end

  # A share is nil in every part or in none: it hangs on the total alone.
  defp sum([first | parts], key) do
    if first[key], do: Enum.reduce(parts, first[key], &Decimal.add(&2, &1[key]))
  end

  @doc """
  The computation basis the API and MCP payload state beside the parts
  (AGENTS.md, Hard Rules).
  """
  @spec computation_basis() :: map()
  def computation_basis do
    %{
      input_series:
        "this valuation's positions, each at its market_value in base_currency under the class " <>
          "its security has in the catalog (asset_class, else the one its name or listing " <>
          "gives, else null), and total_cash as the part cash",
      share:
        "value / total_with_cash, below zero for a part below zero; the values add up to " <>
          "total_with_cash and the shares to 1",
      window: "as_of: the prices and rates on that day, no period",
      reference: nil,
      gaps: [
        "a position without a value (valued false) is in no part: unvalued_position_count " <>
          "counts such securities",
        "a cash account without a rate path to base_currency is not in cash: " <>
          "unvalued_cash_count counts those with a balance",
        "position_count and unvalued_position_count count a security held in several " <>
          "depots once",
        "share is null where total_with_cash is not above 0"
      ]
    }
  end

  defp share(value, total) do
    if Decimal.gt?(total, @zero), do: Decimal.div(value, total)
  end

  defp security_count(rows), do: rows |> Enum.uniq_by(& &1.security_id) |> length()
end
