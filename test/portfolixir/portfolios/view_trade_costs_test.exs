defmodule Portfolixir.Portfolios.ViewTradeCostsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 1, create_security!: 1, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Bands
  alias Portfolixir.Portfolios.Performance.Contribution
  alias Portfolixir.Portfolios.SnapshotComparison
  alias Portfolixir.Portfolios.Snapshots

  # A view's trade costs by its shares (#1510, finding R-004, ADR-0027's
  # amendment of 2026-12-03, ADR-0051 §1's sentence of the same day).
  #
  # The audit's three worlds, rebuilt from invented figures, each computable
  # by hand. A trade's fee lowers a view's return exactly when the trade's
  # units are in the view: with only its cash account in view, the fee leaves
  # inside the boundary outflow and the day's factor is 1 (runs A and B); with
  # only its units in view, they arrive at the cash they cost, fee included,
  # and the day's factor falls below 1 by the fee (run C).
  #
  #   run A: Depot (in view) and Cash (in view) hold 10 P at 100 and 205 cash
  #          at the as-of date, 2026-03-14 (1,205). On 2026-03-15 Cash pays
  #          200 + a fee of 5 for one Q into Second depot, outside the view:
  #          the view holds 1,000, flow −205, factor 1,000 / 1,000.
  #   run B: run A's shape with idle cash: 10 P at 100 and 500 cash at the
  #          as-of date, 2026-03-23 (1,500); P closes at 101 on 2026-03-24
  #          (1,510); on 2026-03-25 Cash pays 400 + 5 for one Q into Second
  #          depot: the view holds 1,105, flow −405, factor 1.
  #   run C: the mirror. Depot in view, its Cash outside. 10 P at 100 at the
  #          as-of date, 2026-03-14 (1,000); on 2026-03-15 the out-of-view
  #          Cash pays 200 + 5 for two more P: the view holds 1,200, flow
  #          +205, factor 1,200 / 1,205.

  defp book!(world, attrs) do
    {:ok, tx} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        Map.merge(%{portfolio_id: world.portfolio.id, currency_code: "EUR"}, attrs)
      )

    tx
  end

  defp deposit!(world, amount, date),
    do:
      book!(world, %{
        cash_account_id: world.cash.id,
        type: "deposit",
        date: date,
        gross_amount: amount
      })

  # A buy's gross_amount includes its fees and taxes (`Projection.buy_cost/1`),
  # a sell's is the proceeds credited after them (`Projection.sell_proceeds/1`):
  # each is the cash the trade moved.
  defp trade!(world, type, depot, security, date, qty, price, opts \\ []) do
    fees = Decimal.new(Keyword.get(opts, :fees, "0"))
    taxes = Decimal.new(Keyword.get(opts, :taxes, "0"))
    value = Decimal.mult(Decimal.new(qty), Decimal.new(price))

    gross =
      case type do
        "buy" -> value |> Decimal.add(fees) |> Decimal.add(taxes)
        "sell" -> value |> Decimal.sub(fees) |> Decimal.sub(taxes)
      end

    book!(world, %{
      cash_account_id: world.cash.id,
      securities_account_id: depot.id,
      security_id: security.id,
      type: type,
      date: date,
      quantity: qty,
      price: price,
      gross_amount: Decimal.to_string(gross, :normal),
      fees: Decimal.to_string(fees, :normal),
      taxes: Decimal.to_string(taxes, :normal)
    })
  end

  # A second depot settling through the world's existing cash account.
  defp second_depot!(world) do
    {:ok, depot} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        name: "Second depot"
      })

    depot
  end

  defp core_view!(depots, cash_accounts) do
    {:ok, core} =
      Buckets.create_bucket(Actor.owner_ui(), %{
        name: "Core #{System.unique_integer([:positive])}"
      })

    for depot <- depots,
        do: :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [core.id])

    for cash <- cash_accounts,
        do: :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, [core.id])

    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{
        name: "Core #{System.unique_integer([:positive])}",
        include_all: false
      })

    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [core.id], [])
    view
  end

  defp snapshot!(name, as_of, view_id) do
    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: name, as_of: as_of, view_id: view_id})

    snapshot
  end

  defp compare(world, snapshot, today) do
    {:ok, result} = SnapshotComparison.for_snapshot(snapshot, world.portfolio.id, today: today)
    result
  end

  defp world(name) do
    world = base_world(name: name, cash_name: "Cash", depot_name: "Depot")

    world
    |> Map.put(:p, create_security!(name: "#{name} P", ticker: "P"))
    |> Map.put(:q, create_security!(name: "#{name} Q", ticker: "Q"))
  end

  defp d(value), do: Decimal.new(value)

  # Exact, digit for digit: a non-terminating quotient is pinned to the last
  # digit the comparison's `Decimal` chain carries.
  defp assert_decimal(actual, expected, label) do
    assert Decimal.equal?(actual, d(expected)),
           "#{label}: expected #{expected}, got #{inspect(actual)}"
  end

  defp walk_costs(%{daily: daily}),
    do: Enum.reduce(daily, d("0"), &Decimal.add(&2, Performance.trade_costs_of(&1)))

  defp positions_costs(%{positions: positions}),
    do: Enum.reduce(positions, d("0"), &Decimal.add(&2, &1.costs))

  defp run_a do
    w = world("Run A")
    second = second_depot!(w)
    view = core_view!([w.depot], [w.cash])

    deposit!(w, "1205", ~D[2026-03-01])
    trade!(w, "buy", w.depot, w.p, ~D[2026-03-01], "10", "100")
    put_quotes!(w.p, [{~D[2026-03-01], "100"}, {~D[2026-03-15], "100"}])
    put_quotes!(w.q, [{~D[2026-03-15], "200"}])

    as_view = snapshot!("Run A view", ~D[2026-03-14], view.id)
    whole = snapshot!("Run A whole", ~D[2026-03-14], nil)

    trade!(w, "buy", second, w.q, ~D[2026-03-15], "1", "200", fees: "5")

    %{world: w, view: view, as_view: as_view, whole: whole, today: ~D[2026-03-15]}
  end

  # User story (#1510, ADR-0027's amendment of 2026-12-03 §1, ADR-0019):
  # As a maintainer who compares a view against a snapshot of it,
  # I want a trade's fee taken out of the view's return only when the fee
  # lowered that return,
  # so that "before transaction costs" never shows a gain on a day nothing
  # was earned.
  #
  # Acceptance criteria (run A):
  # - A buy paid from the view's cash account into a depot outside the view
  #   is no transaction cost of the view: its fee left inside the boundary
  #   outflow, and the day's factor is exactly 1.
  # - The view's comparison reads net 0, before costs 0, costs 0, recovered.
  # - The whole portfolio's comparison of the same bookings is unchanged:
  #   net 1,200 / 1,205 − 1, before costs 0, costs 5, partly recovered.
  test "run A: a fee whose units leave the view is no cost of the view" do
    %{world: w, as_view: as_view, whole: whole, today: today} = run_a()

    view_result = compare(w, as_view, today)

    assert_decimal(view_result.real_ttwror, "0", "A view net")
    assert_decimal(view_result.real_ttwror_before_costs, "0", "A view before costs")
    assert_decimal(view_result.transaction_costs, "0", "A view costs")
    assert_decimal(view_result.snapshot_return, "0", "A view frozen")
    assert view_result.cost_recovery.state == :recovered
    assert_decimal(view_result.cost_recovery.outstanding, "0", "A view outstanding")

    whole_result = compare(w, whole, today)

    assert_decimal(
      whole_result.real_ttwror,
      "-0.0041493775933609958506224066390041",
      "A whole net"
    )

    assert_decimal(whole_result.real_ttwror_before_costs, "0", "A whole before costs")
    assert_decimal(whole_result.transaction_costs, "5", "A whole costs")
    assert whole_result.cost_recovery.state == :partly_recovered

    assert_decimal(
      whole_result.cost_recovery.outstanding,
      "0.0041493775933609958506224066390041",
      "A whole outstanding"
    )
  end

  # User story (#1510, ADR-0027's amendment of 2026-12-03 §1):
  # As a maintainer whose view lags its frozen holdings through idle cash,
  # I want the recovery state to say the changes are behind even before
  # costs,
  # so that a fee that never touched the view's return does not make them
  # look ahead on merit.
  #
  # Acceptance criteria (run B):
  # - Net 1,510 / 1,500 − 1, before costs the same, costs 0, frozen +1 %.
  # - The state is not_recovered, outstanding 0.01 − 1,510 / 1,500 + 1.
  test "run B: a view behind its frozen holdings through idle cash is not recovered" do
    w = world("Run B")
    second = second_depot!(w)
    view = core_view!([w.depot], [w.cash])

    deposit!(w, "1500", ~D[2026-03-01])
    trade!(w, "buy", w.depot, w.p, ~D[2026-03-01], "10", "100")

    put_quotes!(w.p, [
      {~D[2026-03-01], "100"},
      {~D[2026-03-23], "100"},
      {~D[2026-03-24], "101"}
    ])

    put_quotes!(w.q, [{~D[2026-03-25], "400"}])

    snapshot = snapshot!("Run B view", ~D[2026-03-23], view.id)

    trade!(w, "buy", second, w.q, ~D[2026-03-25], "1", "400", fees: "5")

    result = compare(w, snapshot, ~D[2026-03-25])

    assert_decimal(result.real_ttwror, "0.006666666666666666666666666666667", "B net")

    assert_decimal(
      result.real_ttwror_before_costs,
      "0.006666666666666666666666666666667",
      "B before"
    )

    assert_decimal(result.transaction_costs, "0", "B costs")
    assert_decimal(result.snapshot_return, "0.01", "B frozen")
    assert result.cost_recovery.state == :not_recovered

    assert_decimal(
      result.cost_recovery.outstanding,
      "0.003333333333333333333333333333333",
      "B gap"
    )
  end

  defp run_c do
    w = world("Run C")
    view = core_view!([w.depot], [])

    deposit!(w, "1205", ~D[2026-03-01])
    trade!(w, "buy", w.depot, w.p, ~D[2026-03-01], "10", "100")
    put_quotes!(w.p, [{~D[2026-03-01], "100"}, {~D[2026-03-15], "100"}])

    snapshot = snapshot!("Run C view", ~D[2026-03-14], view.id)

    trade!(w, "buy", w.depot, w.p, ~D[2026-03-15], "2", "100", fees: "5")

    %{world: w, view: view, snapshot: snapshot, today: ~D[2026-03-15]}
  end

  # User story (#1510, ADR-0027's amendment of 2026-12-03 §1):
  # As a maintainer who tops up a position of a view from an account the
  # view leaves out,
  # I want the fee the view's return bore stated as its transaction cost,
  # so that a top-up whose only gap to the frozen holdings is the fee reads
  # "ahead before costs", not "behind even before costs".
  #
  # Acceptance criteria (run C):
  # - Net 1,200 / 1,205 − 1, before costs 0, costs 5, frozen 0.
  # - The state is partly_recovered, outstanding 1 − 1,200 / 1,205.
  # - The basis states the rule: in a view a trade's fees and taxes count
  #   when its shares are in the view, wherever its cash account is.
  test "run C: a fee whose units are in the view is a cost of the view" do
    %{world: w, snapshot: snapshot, today: today} = run_c()

    result = compare(w, snapshot, today)

    assert_decimal(result.real_ttwror, "-0.0041493775933609958506224066390041", "C net")
    assert_decimal(result.real_ttwror_before_costs, "0", "C before costs")
    assert_decimal(result.transaction_costs, "5", "C costs")
    assert_decimal(result.snapshot_return, "0", "C frozen")
    assert result.cost_recovery.state == :partly_recovered

    assert_decimal(
      result.cost_recovery.outstanding,
      "0.0041493775933609958506224066390041",
      "C gap"
    )

    assert result.basis.costs_scope =~ "shares are in the view"
    assert result.basis.costs_scope =~ "wherever its cash account is"
  end

  # User story (#1510, ADR-0051 §1's sentence of 2026-12-03, I1):
  # As a maintainer who reads a view's contribution table beside its
  # comparison,
  # I want the positions' costs to be the walk's trade costs, a straddling
  # trade's included,
  # so that the table and the comparison name one cost figure.
  #
  # Acceptance criteria:
  # - In runs A and C, and in run C's world with a later sell into the
  #   out-of-view account, the positions' costs sum to the walk's trade
  #   costs over the window, for the portfolio narrowed by the view and for
  #   the view across portfolios.
  # - Run C: the walk's costs are 5, P's costs 5, its net flows 1,000 + 200,
  #   its contribution −5, and the money identity holds.
  # - The sell (3 P at 100, fees 2, taxes 1): P's costs 8, net flows 900,
  #   contribution −8; the view's money result is −8.
  test "the positions' costs sum to the walk's trade costs in a view" do
    %{world: a, view: a_view, today: a_today} = run_a()
    assert_costs_agree(a, a_view, a_today, "0", "run A")

    %{world: c, view: c_view, today: c_today} = run_c()
    assert_costs_agree(c, c_view, c_today, "5", "run C")

    {:ok, c_table} =
      Contribution.for_portfolio(c.portfolio.id, view: c_view.id, period: "max", today: c_today)

    [c_row] = c_table.positions
    assert_decimal(c_row.costs, "5", "run C P costs")
    assert_decimal(c_row.net_flows, "1200", "run C P net flows")
    assert_decimal(c_row.contribution, "-5", "run C P contribution")
    assert_decimal(c_table.totals.result, "-5", "run C result")
    assert_decimal(c_table.totals.positions, "-5", "run C positions")

    w = world("Sell")
    view = core_view!([w.depot], [])

    deposit!(w, "1205", ~D[2026-03-01])
    trade!(w, "buy", w.depot, w.p, ~D[2026-03-01], "10", "100")
    put_quotes!(w.p, [{~D[2026-03-01], "100"}, {~D[2026-03-16], "100"}])
    trade!(w, "buy", w.depot, w.p, ~D[2026-03-15], "2", "100", fees: "5")
    trade!(w, "sell", w.depot, w.p, ~D[2026-03-16], "3", "100", fees: "2", taxes: "1")

    today = ~D[2026-03-16]
    assert_costs_agree(w, view, today, "8", "sell")

    {:ok, table} =
      Contribution.for_portfolio(w.portfolio.id, view: view.id, period: "max", today: today)

    [row] = table.positions
    assert_decimal(row.costs, "8", "sell P costs")
    assert_decimal(row.net_flows, "900", "sell P net flows")
    assert_decimal(row.end_value, "900", "sell P end value")
    assert_decimal(row.contribution, "-8", "sell P contribution")
    assert_decimal(table.totals.result, "-8", "sell result")
    assert_decimal(table.totals.positions, "-8", "sell positions")
  end

  # User story (#1510, ADR-0051 §1's sentence of 2026-12-03, FR-53):
  # As a maintainer who reads a view's value chart in bands,
  # I want a top-up's fee to fall where it falls for a trade wholly inside
  # the view,
  # so that the security's band shows the market's move, not my broker's
  # fee.
  #
  # Acceptance criteria (run C, the day of the top-up, narrowed and across
  # portfolios):
  # - P's band starts at 1,000, ends at 1,200, flows 200 in and changes 0.
  # - The cash band carries the fee: net flows 5, no value.
  test "run C: the bands carry a straddling top-up's fee on cash" do
    %{world: w, view: view, today: today} = run_c()
    opts = [period: {:range, today, today}, today: today, level: :security]

    {:ok, narrowed} = Bands.for_portfolio(w.portfolio.id, [view: view.id] ++ opts)
    {:ok, across} = Bands.for_view(view.id, opts)

    for {label, result} <- [{"narrowed", narrowed}, {"across", across}] do
      p = Enum.find(result.bands, &(&1.key == "security:#{w.p.id}"))
      cash = Enum.find(result.bands, &(&1.key == "cash"))

      assert_decimal(p.start_value, "1000", "#{label} P start")
      assert_decimal(p.end_value, "1200", "#{label} P end")
      assert_decimal(p.net_flows, "200", "#{label} P flows")
      assert_decimal(p.change, "0", "#{label} P change")
      assert_decimal(cash.net_flows, "5", "#{label} cash flows")
      assert_decimal(cash.end_value, "0", "#{label} cash end")
    end
  end

  defp assert_costs_agree(world, view, today, expected, label) do
    pid = world.portfolio.id

    narrowed = Performance.analysis(pid, view: view.id, today: today)

    {:ok, narrowed_table} =
      Contribution.for_portfolio(pid, view: view.id, period: "max", today: today)

    across = Performance.view_analysis(view.id, today: today)
    {:ok, across_table} = Contribution.for_view(view.id, period: "max", today: today)

    assert_decimal(walk_costs(narrowed), expected, "#{label}: the narrowed walk's costs")
    assert_decimal(positions_costs(narrowed_table), expected, "#{label}: the narrowed table")
    assert_decimal(walk_costs(across), expected, "#{label}: the view walk's costs")
    assert_decimal(positions_costs(across_table), expected, "#{label}: the view table")

    for table <- [narrowed_table, across_table] do
      assert Decimal.equal?(
               Decimal.add(table.totals.positions, table.totals.remainder),
               table.totals.result
             ),
             "#{label}: I1"
    end
  end
end
