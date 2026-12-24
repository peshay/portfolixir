defmodule Portfolixir.DepotMergeWorld do
  @moduledoc """
  Two depots of one portfolio and their merge, as the agent runs it: what the
  depot merge's test files share. Each test's context holds the two depots
  (`:source`, `:target`), the cash accounts they settle on (`:cash_s`,
  `:cash_t`) and three securities.
  """

  import Portfolixir.MergeWorlds, only: [dec: 1, depot_example!: 4, import_trade!: 5]

  import Portfolixir.WorldFixtures,
    only: [cash!: 2, create_security!: 1, depot!: 3, portfolio!: 1, unique: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.MergeRecord

  @doc "The two depots, empty, for a `setup`."
  @spec two_depots!() :: map()
  def two_depots! do
    portfolio = portfolio!("Depot World")
    cash_t = cash!(portfolio, "Broker cash")
    cash_s = cash!(portfolio, "Broker cash 2")

    %{
      portfolio: portfolio,
      cash_t: cash_t,
      cash_s: cash_s,
      target: depot!(portfolio, cash_t, "Depot 1"),
      source: depot!(portfolio, cash_s, "Depot 2"),
      meridian: create_security!(name: "Meridian Global Equity ETF", ticker: nil),
      kestrel: create_security!(name: "Kestrel Industrial Group NV", ticker: nil),
      heron: create_security!(name: "Heron Bond Fund", ticker: nil)
    }
  end

  @doc "`ctx` with another pair of depots in its portfolio, for a test that merges twice."
  @spec fresh_pair!(map()) :: map()
  def fresh_pair!(ctx) do
    cash_t = cash!(ctx.portfolio, unique("Broker cash"))
    cash_s = cash!(ctx.portfolio, unique("Broker cash"))

    %{
      ctx
      | cash_t: cash_t,
        cash_s: cash_s,
        target: depot!(ctx.portfolio, cash_t, unique("Depot")),
        source: depot!(ctx.portfolio, cash_s, unique("Depot"))
    }
  end

  @doc """
  The worked example (`Portfolixir.MergeWorlds.depot_example!/4`) between
  `ctx`'s two depots, and 5 Heron bought at 100 in the target, which the
  merge does not touch. Answers the bookings by name.
  """
  @spec worked_example!(map(), keyword()) :: %{atom() => Transaction.t()}
  def worked_example!(ctx, opts \\ []) do
    rows =
      depot_example!(
        {ctx.source, ctx.cash_s},
        {ctx.target, ctx.cash_t},
        {ctx.meridian, ctx.kestrel},
        opts
      )

    untouched = buy!(ctx.target, ctx.cash_t, ctx.heron, "5", "100.00", ~D[2025-03-20])
    Map.put(rows, :t_buy_c, untouched)
  end

  @doc "A buy in `depot` paid from `cash`."
  @spec buy!(struct(), struct(), struct(), String.t(), String.t(), Date.t()) :: Transaction.t()
  def buy!(depot, cash, security, quantity, price, date),
    do: import_trade!("buy", {depot, cash}, security, {quantity, price}, date)

  @doc "What the merge of `ctx`'s source into its target answers when asked for its preview."
  @spec preview(map()) :: {:ok, map()} | {:error, term()}
  def preview(ctx), do: Lifecycle.preview_depot_merge(ctx.source.id, ctx.target.id)

  @doc "The preview of a merge no guard refuses."
  @spec preview!(map()) :: map()
  def preview!(ctx) do
    {:ok, preview} = preview(ctx)
    preview
  end

  @doc "What the merge answers the agent for `consent`."
  @spec try_merge(map(), map()) :: {:ok, MergeRecord.t(), atom()} | {:error, term()}
  def try_merge(ctx, consent) do
    agent = Actor.api_token_rw("synthetic-agent")
    Lifecycle.merge_depot(agent, ctx.source.id, ctx.target.id, consent)
  end

  @doc """
  Merges under `preview`, or under one of its own, removing the equal pairs
  if `collapse?`; answers the merge record.
  """
  @spec merge!(map(), boolean(), map() | nil) :: MergeRecord.t()
  def merge!(ctx, collapse?, preview \\ nil) do
    digest = (preview || preview!(ctx)).plan_digest

    {:ok, record, :applied} =
      try_merge(ctx, %{plan_digest: digest, collapse_key_equal: collapse?})

    record
  end

  @doc "The line of `security` in one outcome of a preview, `nil` without one."
  @spec position(map(), struct()) :: map() | nil
  def position(outcome, security),
    do: Enum.find(outcome.positions, &(&1.security_id == security.id))

  @doc """
  What an outcome states of `security` on one `side` (`:source`, `:target` or
  `:after`): its quantity, cost basis and realized result, without trailing
  zeros.
  """
  @spec figures(map(), struct(), atom()) :: {Decimal.t(), Decimal.t(), Decimal.t()}
  def figures(outcome, security, side) do
    %{quantity: quantity, cost_basis: cost, realized_result: realized} =
      Map.fetch!(position(outcome, security), side)

    {dec(quantity), dec(cost), dec(realized)}
  end

  @doc """
  What one side of a preview's line states: quantity, cost basis and average
  cost, as `Portfolixir.MergeWorlds.stored_figures/2` reads them of the
  ledger.
  """
  @spec stated(map()) :: {Decimal.t(), Decimal.t(), Decimal.t()}
  def stated(side), do: {dec(side.quantity), dec(side.cost_basis), dec(side.avg_cost)}
end
