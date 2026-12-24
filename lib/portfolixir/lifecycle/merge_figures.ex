defmodule Portfolixir.Lifecycle.MergeFigures do
  @moduledoc """
  The per-day position folds a merge's preview states and its linearity
  check reads (ADR-0050 §7's depot check, §9's security check), the cash
  accounts, positions and flows a collapse changes. Shared by the depot
  merge (`Portfolixir.Lifecycle.DepotMerge`) and the security merge
  (`Portfolixir.Lifecycle.SecurityMerge`); the cash merge
  (`Portfolixir.Lifecycle.CashMerge`) states a collapse's positions
  (`collapsed_positions/3`) and flows (`collapse_flow_effects/1`) through
  the same functions (ADR-0050's note of 2026-12-04; R-006, R-016).

  Two folds over the same legs of `Portfolixir.Ledger.Projection.effects/1`,
  replayed in the shared order (`Projection.replay_sort/1`):

    * `eod_positions/1` — the ledger's own fold, one booking at a time
      (`Portfolixir.Ledger.Positions.apply_transaction/3`): a split's scaled
      quantity is rounded once at volume scale 6 (ADR-0028 §3), exactly as
      every read of a position states it;
    * `eod_exact/1` — the same fold in exact rational arithmetic: a split
      multiplies by its ratio and rounds nothing. Every leg of the fold is
      linear, so in this fold the merged quantity equals the sum of the
      parts **exactly** whenever every booking is scaled by the same splits
      after the merge as before it. A difference here is never a rounding
      artefact: it is a split that would rescale bookings it never scaled
      (§9's refusal), where a difference in the rounded fold alone is the
      one-unit-per-split rounding §7 lists.

  Both answer `[{date, positions}]`, ascending: the positions at the end of
  each day a row falls on. `sample/2` reads a series at given dates.
  """

  import Ecto.Query

  alias Portfolixir.Buckets
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Positions
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  @zero Decimal.new("0")

  @typedoc "An exact quantity: `{numerator, denominator}`, reduced, the denominator positive."
  @type rational :: {integer(), pos_integer()}

  @typedoc "Positions at the end of each day a row falls on, ascending by day."
  @type series :: [{Date.t(), map()}]

  @doc "The ledger's own position fold, per day (see the moduledoc)."
  @spec eod_positions([map()]) :: series()
  def eod_positions(rows) do
    ordered = Projection.replay_sort(rows)
    accounts = Projection.account_portfolios(ordered)

    ordered
    |> Enum.reduce({[], %{}}, fn row, {days, positions} ->
      positions = Positions.apply_transaction(positions, row, accounts)
      {end_of_day(days, row.date, positions), positions}
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  @doc "The same fold in exact rational arithmetic, per day (see the moduledoc)."
  @spec eod_exact([map()]) :: series()
  def eod_exact(rows) do
    ordered = Projection.replay_sort(rows)
    accounts = Projection.account_portfolios(ordered)

    ordered
    |> Enum.reduce({[], %{}}, fn row, {days, positions} ->
      positions =
        Enum.reduce(Projection.effects(row).quantities, positions, &exact_leg(&1, &2, accounts))

      {end_of_day(days, row.date, positions), positions}
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  # A scale leg multiplies every position of its security in its own
  # portfolio, as `Positions` does, without the rounding.
  defp exact_leg({:scale, scale}, positions, accounts) do
    {numerator, denominator} = scale.ratio

    Map.new(positions, fn {{account_id, security_id} = key, quantity} ->
      if security_id == scale.security_id and
           Map.get(accounts, account_id) == scale.portfolio_id,
         do: {key, mult(quantity, numerator, denominator)},
         else: {key, quantity}
    end)
  end

  defp exact_leg({account_id, security_id, delta}, positions, _accounts) do
    delta = rational(delta)
    Map.update(positions, {account_id, security_id}, delta, &add(&1, delta))
  end

  # A later row of the same day replaces the day's positions.
  defp end_of_day([{date, _earlier} | rest] = days, day, positions) do
    if Date.compare(date, day) == :eq,
      do: [{date, positions} | rest],
      else: [{day, positions} | days]
  end

  defp end_of_day([], day, positions), do: [{day, positions}]

  @doc """
  `%{date => positions}` at the end of each of `dates`: the last day on or
  before it, or nothing. One walk over both ascending lists.
  """
  @spec sample(series(), [Date.t()]) :: %{Date.t() => map()}
  def sample(series, dates) do
    dates
    |> Enum.uniq()
    |> Enum.sort(Date)
    |> Enum.reduce({series, %{}, %{}}, fn date, {rest, current, acc} ->
      {rest, current} = advance(rest, current, date)
      {rest, current, Map.put(acc, date, current)}
    end)
    |> elem(2)
  end

  defp advance([{day, positions} | rest] = series, current, date) do
    if Date.compare(day, date) == :gt,
      do: {series, current},
      else: advance(rest, positions, date)
  end

  defp advance([], current, _date), do: {[], current}

  @doc "The rounded quantity of `key` in a sampled series at `date` (zero when not held)."
  @spec quantity(%{Date.t() => map()}, Date.t(), term()) :: Decimal.t()
  def quantity(sampled, date, key),
    do: sampled |> Map.get(date, %{}) |> Map.get(key, @zero)

  @doc "The exact quantity of `key` in a sampled exact series at `date` (zero when not held)."
  @spec exact(%{Date.t() => map()}, Date.t(), term()) :: rational()
  def exact(sampled, date, key),
    do: sampled |> Map.get(date, %{}) |> Map.get(key, {0, 1})

  # --- exact arithmetic ---------------------------------------------------------------

  @doc "A `Decimal` as an exact rational."
  @spec rational(Decimal.t()) :: rational()
  def rational(%Decimal{sign: sign, coef: coef, exp: exp}) when is_integer(coef) do
    if exp >= 0,
      do: {sign * coef * pow10(exp), 1},
      else: reduce(sign * coef, pow10(-exp))
  end

  @doc "The sum of two exact rationals."
  @spec add(rational(), rational()) :: rational()
  def add({a, b}, {c, d}), do: reduce(a * d + c * b, b * d)

  defp mult({a, b}, numerator, denominator), do: reduce(a * numerator, b * denominator)

  defp reduce(0, _denominator), do: {0, 1}

  defp reduce(numerator, denominator) do
    gcd = Integer.gcd(numerator, denominator)
    {div(numerator, gcd), div(denominator, gcd)}
  end

  defp pow10(n), do: Integer.pow(10, n)

  @doc """
  An exact rational as a `Decimal`, for a message: exact where it
  terminates within 12 places, rounded to 12 places otherwise.
  """
  @spec to_decimal(rational()) :: Decimal.t()
  def to_decimal({numerator, denominator}) do
    numerator
    |> Decimal.new()
    |> Decimal.div(Decimal.new(denominator))
    |> Decimal.round(12)
    |> Decimal.normalize()
  end

  # --- the cash side of a collapse ------------------------------------------------------

  @doc """
  Where a collapse moves a flow (ADR-0050 §16 invariant 9). A collapsed
  row's leg `delta` on the cash account `account_id` is no longer part of
  the running balance the account's next balance anchor states, so that
  anchor's residual — an external flow — changes by the leg, on the
  anchor's date. `anchors` are the account's balance anchors. Answers `[]`
  when no anchor follows the row in replay order or the leg is zero,
  otherwise one `:absorbed` change naming the account, the anchor, its
  date, the change and the collapsed row.
  """
  @spec absorbed(map(), term(), Decimal.t(), [map()]) :: [map()]
  def absorbed(row, account_id, delta, anchors) do
    key = Projection.replay_key(row)

    anchors
    |> Enum.filter(&(Projection.replay_key(&1) > key))
    |> Enum.min_by(&Projection.replay_key/1, fn -> nil end)
    |> absorbed_change(row, account_id, delta)
  end

  defp absorbed_change(nil, _row, _account_id, _delta), do: []

  defp absorbed_change(anchor, row, account_id, delta) do
    if Decimal.equal?(delta, @zero) do
      []
    else
      [
        %{
          kind: :absorbed,
          cash_account_id: account_id,
          transaction_id: anchor.id,
          date: anchor.date,
          change: delta,
          collapsed_transaction_id: row.id
        }
      ]
    end
  end

  @doc "The sum of `row`'s additive cash legs on `account_id` (zero when it has none)."
  @spec cash_delta(map(), term()) :: Decimal.t()
  def cash_delta(row, account_id) do
    for {^account_id, {:add, delta}} <- Projection.effects(row).cash, reduce: @zero do
      acc -> Decimal.add(acc, delta)
    end
  end

  @doc """
  The flows a collapse of `pairs` (`{source_row, target_row}`, the source
  row collapsed) moves into a set balance, for every cash account a
  collapsed row books on (`absorbed/4`), in the order of the pairs. `[]`
  without pairs.
  """
  @spec collapse_flow_changes([{map(), map()}]) :: [map()]
  def collapse_flow_changes([]), do: []

  def collapse_flow_changes(pairs) do
    ids =
      for {row, _target_row} <- pairs,
          {account_id, {:add, _delta}} <- Projection.effects(row).cash,
          account_id != nil,
          uniq: true,
          do: account_id

    anchors =
      Repo.all(
        from(t in Transaction,
          where: t.type == "balance_adjustment" and t.cash_account_id in ^ids
        )
      )
      |> Enum.group_by(& &1.cash_account_id)

    for {row, _target_row} <- pairs,
        account_id <- ids,
        change <-
          absorbed(row, account_id, cash_delta(row, account_id), anchors[account_id] || []),
        do: change
  end

  @doc """
  The external flows a collapse of `pairs` (`{source_row, target_row}`, the
  source row collapsed) removes from the performance walk (ADR-0050 §16
  invariant 9, issue 957), in the order of the pairs, then the flows it moves
  into a later balance anchor (`collapse_flow_changes/1`, kind `:absorbed`,
  `currency_code` its cash account's currency). `[]` without pairs. Every change carries every key, `nil` where it does
  not apply. All three merges list a collapse's flows through this one rule
  (ADR-0050's note of 2026-12-04; R-016).

    * `:removed` — a collapsed delivery: its units entered or left the
      portfolio, an external flow on its date in its depot. `quantity` is the
      change in the units that day's flow carries (the leg negated), `change`
      their value at the delivery's booked price in `currency_code`
      (`valued_at: :booked_price`), or `nil` where the walk values them at
      the day's price (`valued_at: :market`), as `Performance` does (#779).
      A collapsed deposit or removal: its cash entered or left the
      portfolio, an external flow on its date on its cash account; `change`
      is its cash leg negated, in the account's currency
      (`valued_at: :booked_value`);
    * `:boundary_removed` — a collapsed security transfer, buy, sell or
      cash transfer with exactly one leg in view `view_id`: a flow across
      that view's boundary, never one of the portfolio's own walk. One
      change per view it straddles. A security transfer names the in-view
      leg's depot and is valued at the day's price; a trade names its cash
      account and depot, and `change` is its booked value across the
      boundary in the cash account's currency (`valued_at: :booked_value`):
      the kept cash leg, or the cash it moved negated where the position is
      the kept leg; a cash transfer names the in-view leg's cash account,
      and `change` is that leg negated, in its currency
      (`valued_at: :booked_value`).

  The membership is read as it stands: the merge guards keep every
  position's effective view membership unchanged (§7, §9).
  """
  @straddling ["security_transfer", "buy", "sell", "cash_transfer"]

  @spec collapse_flow_effects([{map(), map()}]) :: [map()]
  def collapse_flow_effects([]), do: []

  def collapse_flow_effects(pairs) do
    rows = Enum.map(pairs, &elem(&1, 0))

    absorbed = collapse_flow_changes(pairs)
    scopes = if Enum.any?(rows, &(&1.type in @straddling)), do: view_scopes(), else: []
    context = %{scopes: scopes, currencies: cash_currencies(rows, absorbed)}

    removed = Enum.flat_map(rows, &removed_flows(&1, Projection.effects(&1), context))

    # An absorbed change is a cash leg, so it is stated in its cash account's
    # currency (closing act, #957).
    removed ++
      Enum.map(absorbed, fn change ->
        change
        |> Map.put(:currency_code, Map.get(context.currencies, change.cash_account_id))
        |> flow_change()
      end)
  end

  # A collapsed deposit or removal: the cash it moved was a flow of the
  # portfolio on its date (the cash merge's case; a depot or a security
  # merge never pairs a booking without a depot or a security).
  defp removed_flows(row, %{external: true, quantities: [], cash: legs}, context) do
    for {account_id, {:add, delta}} <- legs,
        account_id != nil,
        not Decimal.equal?(delta, @zero) do
      flow_change(%{
        kind: :removed,
        cash_account_id: account_id,
        transaction_id: row.id,
        date: row.date,
        change: Decimal.negate(delta),
        currency_code: Map.get(context.currencies, account_id, row.currency_code),
        valued_at: :booked_value,
        collapsed_transaction_id: row.id
      })
    end
  end

  defp removed_flows(row, %{external: true, quantities: legs}, _context) do
    for {depot_id, security_id, delta} <- legs do
      quantity = Decimal.negate(delta)

      {change, currency, valued_at} =
        case row do
          %{price: %Decimal{} = price, currency_code: currency} when is_binary(currency) ->
            {Decimal.mult(quantity, price), currency, :booked_price}

          _ ->
            {nil, nil, :market}
        end

      flow_change(%{
        kind: :removed,
        securities_account_id: depot_id,
        security_id: security_id,
        transaction_id: row.id,
        date: row.date,
        quantity: quantity,
        change: change,
        currency_code: currency,
        valued_at: valued_at,
        collapsed_transaction_id: row.id
      })
    end
  end

  defp removed_flows(%{type: "security_transfer"} = row, effect, %{scopes: scopes}) do
    for {view_id, scope} <- scopes,
        [{depot_id, security_id, delta}] <- [in_view_legs(effect.quantities, scope)] do
      flow_change(%{
        kind: :boundary_removed,
        view_id: view_id,
        securities_account_id: depot_id,
        security_id: security_id,
        transaction_id: row.id,
        date: row.date,
        quantity: Decimal.negate(delta),
        valued_at: :market,
        collapsed_transaction_id: row.id
      })
    end
  end

  # A trade straddles a view when exactly one of its cash and quantity legs
  # is in it; the view's flow is then its booked value across the boundary,
  # as `Performance` states it: the kept cash leg, or the quantity leg worth
  # the negated cash it moved.
  defp removed_flows(%{type: type} = row, effect, context) when type in ["buy", "sell"] do
    [{cash_id, {:add, cash_delta}}] = effect.cash
    [{depot_id, security_id, _delta}] = effect.quantities

    for {view_id, scope} <- context.scopes,
        cash_id != nil,
        cash_in? <- [cash_id != nil and Buckets.cash_in_scope?(scope, cash_id)],
        cash_in? != Buckets.position_in_scope?(scope, depot_id, security_id) do
      flow = if cash_in?, do: cash_delta, else: Decimal.negate(cash_delta)

      flow_change(%{
        kind: :boundary_removed,
        view_id: view_id,
        cash_account_id: cash_id,
        securities_account_id: depot_id,
        security_id: security_id,
        transaction_id: row.id,
        date: row.date,
        change: Decimal.negate(flow),
        currency_code: Map.get(context.currencies, cash_id, row.currency_code),
        valued_at: :booked_value,
        collapsed_transaction_id: row.id
      })
    end
  end

  # A cash transfer straddles a view when exactly one of its two legs is in
  # it; the view's flow is then that leg, which the collapse removes.
  defp removed_flows(%{type: "cash_transfer"} = row, effect, context) do
    for {view_id, scope} <- context.scopes,
        [{cash_id, delta}] <- [in_view_cash_legs(effect.cash, scope)] do
      flow_change(%{
        kind: :boundary_removed,
        view_id: view_id,
        cash_account_id: cash_id,
        transaction_id: row.id,
        date: row.date,
        change: Decimal.negate(delta),
        currency_code: Map.get(context.currencies, cash_id, row.currency_code),
        valued_at: :booked_value,
        collapsed_transaction_id: row.id
      })
    end
  end

  defp removed_flows(_row, _effect, _context), do: []

  defp in_view_cash_legs(legs, scope) do
    for {cash_id, {:add, delta}} <- legs,
        cash_id != nil,
        Buckets.cash_in_scope?(scope, cash_id),
        do: {cash_id, delta}
  end

  # The currency of every cash account a listed change names: a trade's, a
  # collapsed deposit's or removal's, both legs of a cash transfer, and an
  # absorbing anchor's.
  defp cash_currencies(rows, absorbed) do
    trade_ids =
      for %{type: type} = row <- rows,
          type in ["buy", "sell", "deposit", "removal", "cash_transfer"],
          id <- [row.cash_account_id, Map.get(row, :counter_cash_account_id)],
          id != nil,
          do: id

    case Enum.uniq(trade_ids ++ Enum.map(absorbed, & &1.cash_account_id)) do
      [] ->
        %{}

      ids ->
        Map.new(
          Repo.all(from(a in CashAccount, where: a.id in ^ids, select: {a.id, a.currency_code}))
        )
    end
  end

  defp in_view_legs(legs, scope) do
    for {depot_id, security_id, _delta} = leg <- legs,
        Buckets.position_in_scope?(scope, depot_id, security_id),
        do: leg
  end

  defp view_scopes do
    for view <- Buckets.list_views(),
        %{} = scope <- [Buckets.load_global_scope(view.id)],
        do: {view.id, scope}
  end

  defp flow_change(change) do
    Map.merge(
      %{
        cash_account_id: nil,
        securities_account_id: nil,
        security_id: nil,
        view_id: nil,
        quantity: nil,
        change: nil,
        currency_code: nil,
        valued_at: nil
      },
      change
    )
  end

  @doc """
  The positions a collapse changes, as the holdings read states them
  (ADR-0050 §16 invariant 12, its note of 2026-12-04; R-006): for each
  `{securities_account_id, security_id}` of `keys`, its quantity before and
  after the collapse of `pairs` (`{source_row, target_row}`, the source row
  collapsed), each from `Portfolixir.Ledger.position_figures/3` — every
  booking of the security in the portfolio `portfolio_id`, through the
  portfolio's splits, cut at today — the second without the collapsed rows.
  The depot merge states a third depot a collapsed transfer names through
  it, the cash merge every position a collapsed trade names.

  Answers `%{positions: [%{securities_account_id, security_id,
  quantity_before, quantity_after}], rows: rows}`, the positions sorted by
  key, `rows` the bookings the fold read, for the caller's plan digest
  (ADR-0050 §10). The read takes no lock; a caller that applies under the
  digest locks those rows first.
  """
  @spec collapsed_positions(integer(), [{integer(), integer()}], [{map(), map()}]) :: %{
          positions: [map()],
          rows: [Transaction.t()]
        }
  def collapsed_positions(_portfolio_id, [], _pairs), do: %{positions: [], rows: []}

  def collapsed_positions(portfolio_id, keys, pairs) do
    security_ids = keys |> Enum.map(&elem(&1, 1)) |> Enum.uniq()
    collapsed = Enum.map(pairs, fn {row, _target_row} -> row.id end)

    before = Ledger.position_figures(portfolio_id, security_ids)
    after_collapse = Ledger.position_figures(portfolio_id, security_ids, without: collapsed)

    positions =
      for {depot_id, security_id} = key <- keys |> Enum.uniq() |> Enum.sort() do
        %{
          securities_account_id: depot_id,
          security_id: security_id,
          quantity_before: held(before.figures, key),
          quantity_after: held(after_collapse.figures, key)
        }
      end

    %{positions: positions, rows: before.rows}
  end

  defp held(figures, key) do
    case Map.get(figures, key) do
      %{quantity: quantity} -> quantity
      nil -> @zero
    end
  end

  @doc """
  A collapsed booking leaves its cash account too: each cash account a row
  of `pairs` (`{source_row, target_row}`, the source row collapsed) books on,
  with its balance before and after the collapse. `[]` without pairs.
  """
  @spec collapsed_cash_accounts([{map(), map()}]) :: [map()]
  def collapsed_cash_accounts([]), do: []

  def collapsed_cash_accounts(pairs) do
    collapsed = MapSet.new(pairs, fn {row, _target_row} -> row.id end)

    ids =
      for {row, _target_row} <- pairs,
          {account_id, _leg} <- Projection.effects(row).cash,
          account_id != nil,
          uniq: true,
          do: account_id

    case ids do
      [] -> []
      ids -> cash_account_lines(ids, collapsed)
    end
  end

  @doc """
  The balance per cash account a merge states over `rows`: the fold of those
  dated up to today, as `Ledger.cash_balances/1` reads the account
  (`Ledger.counts_as_of/2`; ADR-0004, amendment of 2026-12-24). A merge's
  checks read every date instead (`CashMerge`'s end-of-day balances).
  """
  @spec cash_balances([Transaction.t()]) :: %{optional(integer()) => Decimal.t()}
  def cash_balances(rows), do: rows |> Ledger.counts_as_of() |> Projection.cash_balances()

  defp cash_account_lines(ids, collapsed) do
    names = Map.new(Repo.all(from(a in CashAccount, where: a.id in ^ids, select: {a.id, a.name})))

    rows =
      Repo.all(
        from(t in Transaction,
          where: t.cash_account_id in ^ids or t.counter_cash_account_id in ^ids
        )
      )

    before = cash_balances(rows)

    after_collapse =
      rows |> Enum.reject(&MapSet.member?(collapsed, &1.id)) |> cash_balances()

    for id <- Enum.sort(ids) do
      %{
        id: id,
        name: Map.get(names, id),
        balance_before: Map.get(before, id, @zero),
        balance_after: Map.get(after_collapse, id, @zero)
      }
    end
  end
end
