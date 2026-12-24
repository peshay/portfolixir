defmodule Portfolixir.Portfolios.SnapshotTransactionCostsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 1, create_security!: 1, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.SnapshotComparison
  alias Portfolixir.Portfolios.Snapshots
  alias Portfolixir.WorldFixtures

  # User story (#708, ADR-0027 amendment of 2026-08-15):
  # As a maintainer who restructured a depot,
  # I want to see what the trades cost and whether they have been earned back,
  # so that "were the changes right?" and "have they paid for themselves yet?"
  # stop being answered by one number that cannot serve both.
  #
  # Acceptance criteria (§2, §3, §4, §5):
  # - The comparison carries the real return BEFORE transaction costs: the same
  #   daily walk with window trade fees/taxes reclassified as external flows.
  # - It carries the transaction-cost total in the base currency.
  # - It carries a three-state recovery: recovered / partly_recovered /
  #   not_recovered.
  # - Only trades INSIDE the window count.
  # - The payload states its basis: window, which cost kinds were removed and
  #   which were kept, base currency, and that the frozen side is price-return
  #   only.

  @today ~D[2026-06-30]

  defp world do
    w = base_world(name: "Costs", cash_name: "Cash", depot_name: "Depot")
    Map.put(w, :security, create_security!(name: "Cost AG", ticker: "CST"))
  end

  defp book!(w, attrs) do
    {:ok, tx} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        Map.merge(%{portfolio_id: w.portfolio.id, currency_code: "EUR"}, attrs)
      )

    tx
  end

  # A buy's gross_amount is INCLUSIVE of its fees and taxes
  # (`Projection.buy_cost/1`). A fixture that passes a bare quantity x price
  # beside a non-zero fee describes a trade whose fee never leaves the cash
  # account — and then the pre-cost figure removes a cost nobody paid, which
  # is how an earlier draft of this file produced a +103 % pre-cost return
  # without failing.
  defp buy!(w, date, qty, price, opts \\ []) do
    fees = Keyword.get(opts, :fees, "0")
    taxes = Keyword.get(opts, :taxes, "0")

    gross =
      Decimal.new(qty)
      |> Decimal.mult(Decimal.new(price))
      |> Decimal.add(Decimal.new(fees))
      |> Decimal.add(Decimal.new(taxes))

    book!(w, %{
      cash_account_id: w.cash.id,
      securities_account_id: w.depot.id,
      security_id: w.security.id,
      type: "buy",
      date: date,
      quantity: qty,
      price: price,
      gross_amount: Decimal.to_string(gross, :normal),
      fees: fees,
      taxes: taxes
    })
  end

  defp snapshot!(w, as_of) do
    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{
        name: "Before",
        as_of: as_of,
        portfolio_id: w.portfolio.id
      })

    snapshot
  end

  defp compare(w, snapshot) do
    {:ok, result} = SnapshotComparison.for_snapshot(snapshot, w.portfolio.id, today: @today)
    result
  end

  # A hand-computable world, and every figure below is checked against the
  # arithmetic rather than against "bigger than the other one".
  #
  #   as-of 2026-03-01: 10 shares at 100 = 1,000, no cash.
  #   frozen side  -> 10 x 110 = 1,100 today, so +10 % exactly.
  #   in-window    -> deposit `funding`, buy 2 at 100 with `fees`. Because
  #                   gross_amount is INCLUSIVE of the fee (Projection.buy_cost),
  #                   an exactly-funded top-up leaves no cash behind.
  #
  # On the trade day: net factor 1,200 / (1,000 + 210) and pre-cost factor
  # 1,200 / (1,000 + 210 - 10) = exactly 1. Then 1,320 / 1,200 to today.
  defp seeded_world(fees) do
    w = world()
    fee = Decimal.new(fees)
    funding = Decimal.add(Decimal.new("200"), fee)

    book!(w, %{
      cash_account_id: w.cash.id,
      type: "deposit",
      date: ~D[2026-01-01],
      gross_amount: "1000"
    })

    buy!(w, ~D[2026-01-02], "10", "100")

    put_quote!(w.security, ~D[2026-01-02], "100")
    put_quote!(w.security, ~D[2026-03-01], "100")
    put_quote!(w.security, @today, "110")

    snapshot = snapshot!(w, ~D[2026-03-01])

    book!(w, %{
      cash_account_id: w.cash.id,
      type: "deposit",
      date: ~D[2026-03-15],
      gross_amount: Decimal.to_string(funding, :normal)
    })

    buy!(w, ~D[2026-03-15], "2", "100", fees: fees)

    {w, snapshot}
  end

  test "the comparison states the cost, the pre-cost return and the recovery" do
    {w, snapshot} = seeded_world("10")

    result = compare(w, snapshot)

    # Exact, because every step of this fixture is hand-computable.
    assert Decimal.equal?(result.transaction_costs, Decimal.new("10"))

    # The frozen side: 10 shares from 100 to 110.
    assert Decimal.equal?(result.snapshot_return, Decimal.new("0.1"))

    # Before costs the real side matches it EXACTLY -- the top-up was funded
    # to the cent, so the only thing separating the two sides is the fee. This
    # is the arithmetic check that a "pre is bigger than net" assertion cannot
    # make: it pins the value, not the direction.
    assert Decimal.equal?(result.real_ttwror_before_costs, Decimal.new("0.1"))

    # After costs: 1,320 / 1,210 - 1.
    assert Decimal.equal?(
             Decimal.round(result.real_ttwror, 10),
             Decimal.round(Decimal.div(Decimal.new("110"), Decimal.new("1210")), 10)
           )
  end

  # §3, and the reason the boundary is `>=` rather than `>`: with the two sides
  # equal before costs, the fee is the ENTIRE gap. Reporting "behind even
  # before costs" there would be false, and false in the direction that
  # discourages a correct decision.
  test "equal before costs is partly recovered, not 'behind even before costs'" do
    {w, snapshot} = seeded_world("10")

    recovery = compare(w, snapshot).cost_recovery

    assert recovery.state == :partly_recovered

    # The outstanding gap is frozen minus net, to the same precision.
    assert Decimal.equal?(
             Decimal.round(recovery.outstanding, 10),
             Decimal.round(
               Decimal.sub(
                 Decimal.new("0.1"),
                 Decimal.div(Decimal.new("110"), Decimal.new("1210"))
               ),
               10
             )
           )
  end

  test "a window without trade costs leaves the two returns identical" do
    {w, snapshot} = seeded_world("0")

    result = compare(w, snapshot)

    assert Decimal.equal?(result.transaction_costs, Decimal.new("0"))
    assert Decimal.equal?(result.real_ttwror_before_costs, result.real_ttwror)

    # With nothing paid the middle state cannot arise: there is no cost to be
    # the reason for a gap.
    refute result.cost_recovery.state == :partly_recovered
  end

  test "only trades inside the window count" do
    w = world()

    book!(w, %{
      cash_account_id: w.cash.id,
      type: "deposit",
      date: ~D[2026-01-01],
      gross_amount: "10000"
    })

    # A costly trade BEFORE the as-of date: already sunk when the snapshot was
    # taken, so it is not something the change since then cost.
    buy!(w, ~D[2026-01-02], "10", "100", fees: "500")

    put_quote!(w.security, ~D[2026-01-02], "100")
    put_quote!(w.security, ~D[2026-03-01], "100")
    put_quote!(w.security, @today, "110")

    snapshot = snapshot!(w, ~D[2026-03-01])

    assert Decimal.equal?(compare(w, snapshot).transaction_costs, Decimal.new("0"))
  end

  # §5: the payload states its basis, so a reader never has to infer which
  # costs left the return and which stayed in it.
  test "the payload states its computation basis" do
    {w, snapshot} = seeded_world("10")

    basis = compare(w, snapshot).basis

    assert basis.window == %{from: ~D[2026-03-01], to: @today}
    assert basis.base_currency == "EUR"
    assert basis.costs_removed == ["trade_fees", "trade_taxes"]
    assert "standalone_fees" in basis.costs_kept
    assert "standalone_taxes" in basis.costs_kept
    assert "dividend_withholding" in basis.costs_kept
    # Unchanged by this amendment, and still true of the frozen side.
    assert basis.price_return_only == true
  end

  # User story (#1051, ADR-0015, ADR-0027 amendment of 2026-08-15 §1):
  # As a maintainer who restructured a depot by buying a USD security through
  # my EUR account,
  # I want the comparison's transaction costs to be the fees and taxes my
  # broker charged in euros, counted as euros,
  # so that "have the changes paid for themselves?" is measured against what
  # they really cost.
  #
  # Acceptance criteria:
  # - A cross-currency buy inside the window, with fees 5 and taxes 1 EUR at
  #   1 EUR = 1.25 USD, makes transaction_costs exactly 6.00, read in its
  #   cash account's currency, not 6 read as USD (4.8).
  test "a cross-currency trade's fees and taxes count in its cash account's currency" do
    w = world()
    fund = create_security!(name: "US Fund", ticker: "USF", currency: "USD")

    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2026-01-01],
          rate: "1.25",
          source: "manual"
        }
      ])

    book!(w, %{
      cash_account_id: w.cash.id,
      type: "deposit",
      date: ~D[2026-01-01],
      gross_amount: "2000"
    })

    buy!(w, ~D[2026-01-02], "10", "100")
    put_quote!(w.security, ~D[2026-01-02], "100")
    put_quote!(w.security, ~D[2026-03-01], "100")
    put_quote!(w.security, @today, "110")
    snapshot = snapshot!(w, ~D[2026-03-01])

    # 10 @ 100 USD settled 790 EUR, fees 5 and taxes 1 EUR: 796 EUR paid.
    WorldFixtures.cross_trade!(w, fund,
      quantity: "10",
      price: "100",
      settled: "790",
      fees: "5.00",
      taxes: "1.00",
      gross: "796",
      date: ~D[2026-04-01]
    )

    put_quote!(fund, ~D[2026-04-01], "100")
    put_quote!(fund, @today, "100")

    assert Decimal.equal?(compare(w, snapshot).transaction_costs, Decimal.new("6.00"))
  end

  # User story (#1510, ADR-0027's amendment of 2026-12-03 §1, ADR-0019):
  # As a maintainer who compares a view against a snapshot of it,
  # I want a trade's fee taken out of the view's return only when the fee
  # lowered that return,
  # so that "before transaction costs" shows no gain on a day nothing was
  # earned, and "ahead before costs" only where the fee is the gap.
  #
  # Acceptance criteria:
  # - A fee counts where the trade's shares are in the view, wherever its cash
  #   account is: with the cash account alone in it, the fee leaves inside the
  #   boundary outflow and lowers nothing. The whole portfolio counts every
  #   trade's.
  # - The recovery is read off the return before those costs, so a view behind
  #   its frozen holdings through idle cash is not recovered.
  # - The basis states the rule.
  #
  # Each world holds 10 A at 100 in Depot and the rest of its deposit in Cash
  # on the snapshot's day, 14 March 2026. A closes again on the 15th; on the
  # 16th, the day of the comparison, Cash pays for one trade with a fee of 5.
  # Every return is pinned to its last digit.
  test "a view bears a trade's costs where it holds the trade's shares" do
    trade = [date: ~D[2026-03-16], fees: "5"]
    buy_outside = fn price -> &WorldFixtures.buy!(&1.other, &1.b, [price: price] ++ trade) end
    top_up = &WorldFixtures.buy!(&1, &1.a, [quantity: "2", price: "100"] ++ trade)

    # 1 - 1,200 / 1,205.
    fee = "0.0041493775933609958506224066390041"
    # 1,510 / 1,500 - 1, against the frozen 1 %.
    idle = "0.006666666666666666666666666666667"

    # What the view holds, the deposit, A's close on the 15th, the trade, and:
    # net return, return before costs, costs, frozen return, state, gap.
    table = [
      {"its cash pays for shares outside it", [:depot, :cash], "1205", "100", buy_outside.("200"),
       {"0", "0", "0", "0", :recovered, "0"}},
      {"the same bookings, the whole portfolio", :whole, "1205", "100", buy_outside.("200"),
       {"-" <> fee, "0", "5", "0", :partly_recovered, fee}},
      {"its idle cash pays for shares outside it", [:depot, :cash], "1500", "101",
       buy_outside.("400"),
       {idle, idle, "0", "0.01", :not_recovered, "0.003333333333333333333333333333333"}},
      {"cash outside it pays for its shares", [:depot], "1205", "100", top_up,
       {"-" <> fee, "0", "5", "0", :partly_recovered, fee}}
    ]

    read =
      for {name, scope, deposit, close, book!, _expected} <- table do
        w = base_world(name: name, cash_name: "Cash", depot_name: "Depot")
        other = WorldFixtures.depot!(w.portfolio, w.cash, "Other Depot")
        a = create_security!(name: "A", ticker: nil)
        b = create_security!(name: "B", ticker: nil)

        WorldFixtures.deposit!(w, deposit, ~D[2026-03-01])
        WorldFixtures.buy!(w, a, quantity: "10", price: "100", date: ~D[2026-03-01])
        put_quote!(a, ~D[2026-03-01], "100")
        put_quote!(a, ~D[2026-03-15], close)

        view_id =
          case scope do
            :whole -> nil
            [:depot] -> WorldFixtures.view_over!([w.depot], []).id
            [:depot, :cash] -> WorldFixtures.view_over!([w.depot], [w.cash]).id
          end

        {:ok, snapshot} =
          Snapshots.create_snapshot(Actor.owner_ui(), %{
            name: name,
            as_of: ~D[2026-03-14],
            view_id: view_id
          })

        book!.(Map.merge(w, %{a: a, b: b, other: %{w | depot: other}}))

        {:ok, result} =
          SnapshotComparison.for_snapshot(snapshot, w.portfolio.id, today: ~D[2026-03-16])

        assert result.basis.costs_scope =~ "its shares are in the view, wherever its cash account"

        {name,
         {digits(result.real_ttwror), digits(result.real_ttwror_before_costs),
          digits(result.transaction_costs), digits(result.snapshot_return),
          result.cost_recovery.state, digits(result.cost_recovery.outstanding)}}
      end

    assert read == for({name, _, _, _, _, expected} <- table, do: {name, expected})
  end
end
