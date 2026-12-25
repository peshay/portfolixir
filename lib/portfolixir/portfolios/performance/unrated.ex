defmodule Portfolixir.Portfolios.Performance.Unrated do
  @moduledoc """
  What has no exchange rate, on a day of the walk (ADR-0010, amendment of
  2026-12-24, #1690): what entered the total that day and what left it for
  want of one, each positive for money and negative for a debt.

  A point of `Portfolixir.Portfolios.Performance`'s daily series carries both
  under `:unrated`, only on a day on which something crossed. Here is the
  arithmetic on such a point alone: no read and no walk, so that the
  money-weighted return, which a booking's figures use too, stays apart from
  the derived layer (ADR-0039 I7).
  """

  @zero Decimal.new("0")
  @none %{entered: @zero, left: @zero}

  @type t :: %{entered: Decimal.t(), left: Decimal.t()}

  @doc "A day on which nothing crossed."
  @spec none() :: t()
  def none, do: @none

  @doc "Both together."
  @spec add(t(), t()) :: t()
  def add(a, b),
    do: %{entered: Decimal.add(a.entered, b.entered), left: Decimal.add(a.left, b.left)}

  @doc "`crossed` with one booking's amount: what came into the total entered, what went out left."
  @spec book(t(), Decimal.t()) :: t()
  def book(crossed, amount) do
    if Decimal.negative?(amount),
      do: %{crossed | left: Decimal.sub(crossed.left, amount)},
      else: %{crossed | entered: Decimal.add(crossed.entered, amount)}
  end

  @doc "What entered less what left."
  @spec value(t()) :: Decimal.t()
  def value(%{entered: entered, left: left}), do: Decimal.sub(entered, left)

  @doc "`point` with what crossed on its day; every other point keeps its shape."
  @spec put(map(), t()) :: map()
  def put(point, %{entered: entered, left: left} = crossed) do
    if Decimal.equal?(entered, @zero) and Decimal.equal?(left, @zero),
      do: point,
      else: Map.put(point, :unrated, crossed)
  end

  @doc "What crossed on `point`'s day."
  @spec of(map()) :: t()
  def of(point), do: Map.get(point, :unrated, @none)

  @doc """
  The money put into the total on `point`'s day, negative when it was taken
  out: the external flow and what entered or left for want of an exchange
  rate. The money-weighted figures and the benchmark's savings plan read it
  (ADR-0034 and ADR-0046, amended on 2026-12-24).
  """
  @spec money_in(map()) :: Decimal.t()
  def money_in(%{unrated: crossed, flow: flow}), do: Decimal.add(flow, value(crossed))
  def money_in(%{flow: flow}), do: flow
end
