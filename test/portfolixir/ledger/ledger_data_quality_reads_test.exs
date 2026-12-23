defmodule Portfolixir.Ledger.LedgerDataQualityReadsTest do
  # The read-only checks of stored rows (#1290, #1292; ADR-0036, risk tier):
  # each names what is wrong and its remedy, changes nothing, and forgets the
  # row once the remedy is booked. Every figure is synthetic and exact.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2]
  import Portfolixir.StoredRows, only: [store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, base_world: 1, book!: 3, buy!: 3, create_security!: 1, split_row!: 4]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Ledger.Splits

  # User story (#1292):
  # As the operator whose ledger may hold a split booked for one portfolio
  # only, before the split flow closed that path, or through an import,
  # I want a read-only check that lists every stored split event missing a
  # portfolio that held the security entering its day,
  # so that I see where a portfolio's lots are scaled while its holding is
  # not, and know to book the missing row through the split flow.
  #
  # Acceptance criteria:
  # - The event is listed with its security, day, ratio, the portfolios and
  #   rows booked, and each missing portfolio with its exact quantity
  #   entering the day; a complete event and a portfolio that bought only
  #   after the day are not.
  # - The report carries its day, a note and the split flow as its remedy;
  #   reading it writes nothing.
  # - Booking the identical split through the split flow adds the missing row
  #   alone, and the event leaves the list.
  test "a split missing a portfolio is listed until the split flow adds its row" do
    gap = create_security!(name: "Split Gap Co", ticker: "SGC")
    whole = create_security!(name: "Split Whole Co", ticker: "SWC")
    [a, b, late] = for name <- ["Portfolio A", "Portfolio B", "Late"], do: base_world(name: name)

    buy!(a, gap, quantity: "10", date: ~D[2026-01-02])
    buy!(b, gap, quantity: "7.5", date: ~D[2026-01-02])
    buy!(late, gap, quantity: "3", date: ~D[2026-03-01])
    split = split_row!(a.portfolio, gap, ~D[2026-02-02], {2, 1})

    buy!(a, whole, quantity: "4", date: ~D[2026-01-02])
    split_row!(a.portfolio, whole, ~D[2026-02-02], {3, 1})
    stored = Ledger.count_transactions()

    report = Splits.incomplete_events_report()
    assert report.as_of == Clock.today()
    assert report.note =~ "split"
    assert report.remedy =~ "split flow"

    assert [event] = report.rows
    assert {event.security_id, event.security_name} == {gap.id, "Split Gap Co"}
    assert event.date == ~D[2026-02-02]
    assert {event.ratio_numerator, event.ratio_denominator} == {2, 1}
    assert {event.booked_portfolio_ids, event.transaction_ids} == {[a.portfolio.id], [split.id]}

    assert [missing] = event.missing_portfolios
    assert {missing.portfolio_id, missing.portfolio_name} == {b.portfolio.id, "Portfolio B"}
    assert_decimal(missing.quantity_before, "7.5")
    assert Ledger.count_transactions() == stored

    assert {:ok, [added]} =
             Splits.book_split(Actor.owner_ui(), %{
               security_id: gap.id,
               date: ~D[2026-02-02],
               ratio_numerator: 2,
               ratio_denominator: 1
             })

    assert added.portfolio_id == b.portfolio.id
    assert Splits.incomplete_events_report().rows == []
  end

  # User story (#1290):
  # As the operator whose ledger may hold cross-currency trades stored with a
  # settlement rate and neither a cash nor a settlement amount, from before
  # the guard refused them,
  # I want a read that lists every such trade, whatever the size of the gap,
  # so that I see them without a console and record the cash the broker
  # settled.
  #
  # Acceptance criteria (10 at 200 USD, fee 4.90):
  # - Each is listed with the cash booked, the cash its own rate implies and
  #   the difference, exact, also one under the cent the guard's own list
  #   leaves out.
  # - A trade with its cash amount, one in its account's currency with a
  #   rate, and a delivery with a rate, which books no cash, are not listed.
  # - The report carries its day, a note and the cash amount as its remedy;
  #   reading it writes nothing.
  # - Recording the cash through an edit takes the trade off the list.
  test "a trade with a rate and no cash is listed until its cash is recorded" do
    world = base_world()
    dollar = create_security!(name: "US Rate Co", ticker: "URC", currency: "USD")
    euro = create_security!(name: "EUR Rate Co", ticker: "ERC")

    ids =
      &%{securities_account_id: world.depot.id, cash_account_id: world.cash.id, security_id: &1}

    trade = %{quantity: Decimal.new("10"), price: Decimal.new("200"), fees: Decimal.new("4.90")}

    [wide, narrow] =
      for {date, rate} <- [{~D[2026-04-01], "0.90909"}, {~D[2026-04-02], "1.000004"}] do
        rated = %{type: "buy", date: date, currency_code: "USD"}
        attrs = Map.put(rated, :settlement_fx_rate, Decimal.new(rate))
        store_booking!(world, dollar, Map.merge(trade, attrs))
      end

    rated = %{currency_code: "USD", settlement_fx_rate: "0.90909"}

    unlisted = [
      {"buy", dollar, Map.put(rated, :gross_amount, "1823.08")},
      {"buy", euro, %{settlement_fx_rate: "1.1"}},
      {"inbound_delivery", dollar, rated}
    ]

    for {type, security, fields} <- unlisted do
      booking = trade |> Map.merge(ids.(security.id)) |> Map.merge(fields)
      book!(world, type, Map.put(booking, :date, ~D[2026-04-03]))
    end

    stored = Ledger.count_transactions()

    report = SettlementGuard.rate_only_report()
    assert report.as_of == Clock.today()
    assert report.note =~ "rate"
    assert report.remedy =~ "gross_amount"

    rows = [
      {wide, "0.90909", "1823.08", "181.82"},
      {narrow, "1.000004", "2004.908", "-0.008"}
    ]

    assert Enum.map(report.rows, & &1.id) == [wide.id, narrow.id]

    for {row, {tx, rate, implied, difference}} <- Enum.zip(report.rows, rows) do
      assert {row.portfolio_id, row.cash_account_id, row.cash_account_currency_code} ==
               {world.portfolio.id, world.cash.id, "EUR"}

      assert {row.security_id, row.security_name} == {dollar.id, "US Rate Co"}
      assert {row.type, row.date, row.currency_code} == {"buy", tx.date, "USD"}
      assert_decimal(row.settlement_fx_rate, rate)
      assert_decimal(row.booked_cash, "2004.90")
      assert_decimal(row.expected_cash, implied)
      assert_decimal(row.difference, difference)
    end

    refute Enum.any?(SettlementGuard.violations(), &(&1.id == narrow.id))
    assert Ledger.count_transactions() == stored

    {:ok, _} = Ledger.update_transaction(Actor.owner_ui(), wide, %{gross_amount: "1823.08"})
    assert Enum.map(SettlementGuard.rate_only_report().rows, & &1.id) == [narrow.id]
  end
end
