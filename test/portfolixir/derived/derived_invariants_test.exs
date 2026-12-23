defmodule Portfolixir.Derived.DerivedInvariantsTest do
  @moduledoc """
  ADR-0039 §5: the acceptance criteria as blocking invariants, tested as
  equations rather than examples. Every comparison is exact: whole walks
  structurally (decimals by coefficient and exponent), hand-computed figures
  by their digits, never within a tolerance.

  Covered here: I1 (rebuild equivalence, a property), I2 (incremental equals
  full after a correction and a deletion), I3 (backdating, a property of its
  own), I5 (each write raises the version of what it can affect), I6
  (drop and rebuild against past exchange rates), and what one booking does to
  the walks beside its own. I4's structural read shape is pinned in
  `derived_test.exs`, its payload half in the API and MCP serializer tests; I7
  is static (`derived_never_a_write_source_test.exs`).
  """

  use Portfolixir.DataCase, async: false
  use ExUnitProperties

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      cash!: 2,
      create_security!: 1,
      delivery!: 6,
      deposit!: 4,
      put_quote!: 3,
      put_rate!: 3,
      unique: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Derived
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Ledger
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance

  @runs 15
  @today ~D[2024-12-31]

  setup do
    Memo.reset()
    DerivedConfig.enable!(lifetimes: [performance_analysis: :durable])
    :ok
  end

  # A portfolio in EUR whose cash account and security are in `currency`.
  defp world!(currency \\ "EUR") do
    security = create_security!(name: unique("Inv AG"), ticker: nil, currency: currency)
    Map.put(base_world(name: unique("Inv"), cash_currency: currency), :security, security)
  end

  defp book_buy!(world, date, quantity, price) do
    currency = world.security.currency_code
    buy!(world, world.security, date: date, quantity: quantity, price: price, currency: currency)
  end

  defp quote!(world, date, close), do: put_quote!(world.security, date, close)

  # The walk as the mechanism serves it, and the same walk with the layer off:
  # nothing memoized, nothing stored, nothing versioned.
  defp derived(world), do: Performance.analysis(world.portfolio.id, today: @today)

  defp rebuild_from_scratch(world), do: DerivedConfig.with_layer_off(fn -> derived(world) end)

  defp assert_equal_to_its_rebuild(served, world, label \\ "the served walk") do
    assert MemoProbe.figures(served) == MemoProbe.figures(rebuild_from_scratch(world)),
           "#{label} differs from its rebuild"
  end

  defp on(analysis, date), do: Enum.find(analysis.daily, &(&1.date == date))

  # -- I1: rebuild equivalence ------------------------------------------------

  defp booking_op do
    gen all(
          kind <- member_of([:buy, :deposit]),
          offset <- integer(0..330),
          quantity <- integer(1..50),
          cents <- integer(100..500_000)
        ) do
      amount = cents |> Decimal.new() |> Decimal.div(100) |> Decimal.round(2)
      %{kind: kind, date: Date.add(~D[2024-01-02], offset), quantity: quantity, amount: amount}
    end
  end

  # User story (ADR-0039 §5 I1):
  # As a local portfolio maintainer,
  # I want every materialized series to equal the series rebuilt from the
  # transactions alone, for any ledger state,
  # so that the durable layer can never disagree with the single ledger truth.
  #
  # Acceptance criteria:
  # - derived == rebuild_from_scratch(transactions), structurally exact.
  # - The property holds with reads interleaved between writes, so every
  #   intermediate materialization is invalidated correctly — random booking
  #   dates make later inserts land before earlier ones (backdating included
  #   by construction; I3 pins the case deterministically below).
  property "I1: derived == rebuild_from_scratch(transactions) for any ledger state" do
    check all(ops <- list_of(booking_op(), min_length: 1, max_length: 6), max_runs: @runs) do
      world = world!()
      quote!(world, ~D[2024-02-01], "105.50")

      Enum.each(ops, fn op ->
        case op.kind do
          :buy -> book_buy!(world, op.date, op.quantity, op.amount)
          :deposit -> deposit!(world, op.amount, op.date, [])
        end

        # Materialize between writes: the invariant covers every version.
        derived(world)
      end)

      assert_equal_to_its_rebuild(derived(world), world)
    end
  end

  # -- I2: incremental equals full --------------------------------------------

  # User story (ADR-0039 §5 I2):
  # As a local portfolio maintainer,
  # I want a corrected and a deleted booking to renew the served series,
  # so that a repaired ledger never shows the figures of the mistake.
  #
  # Acceptance criteria:
  # - After each of the two writes the served walk differs from the one before
  #   and equals the full rebuild. There deliberately is no incremental path
  #   (ADR-0032 rejected one, the inputs are not append-only): what the
  #   mechanism does instead is invalidate and recompute.
  test "I2: after a corrected and after a deleted booking the served walk equals the full rebuild" do
    corrected = %{price: Decimal.new("90"), gross_amount: Decimal.new("900")}

    for {write, change} <- [
          correction: &Ledger.update_transaction(Actor.owner_ui(), &1, corrected),
          deletion: &Ledger.delete_transaction(Actor.owner_ui(), &1)
        ] do
      world = world!()
      book_buy!(world, ~D[2024-01-10], "10", "100")
      booking = book_buy!(world, ~D[2024-03-01], "10", "110")
      quote!(world, ~D[2024-02-01], "120")
      before = derived(world)

      {:ok, _changed} = change.(booking)

      served = derived(world)
      assert_equal_to_its_rebuild(served, world, "the walk after the #{write}")
      refute MemoProbe.figures(served) == MemoProbe.figures(before), "#{write}: nothing moved"
    end
  end

  # -- I3: backdating ---------------------------------------------------------

  # User story (ADR-0039 §5 I3):
  # As a local portfolio maintainer,
  # I want a transaction dated before the last materialized point to
  # invalidate everything downstream,
  # so that a late booking rewrites the series behind its own date instead of
  # leaving a stale prefix standing.
  #
  # Acceptance criteria:
  # - Its own property, always backdated — a generator would roll the case
  #   too rarely (ADR-0039 §5).
  # - The served series equals the full rebuild including the backdated
  #   booking, and differs from the pre-write materialization.
  property "I3: a backdated booking invalidates the materialized series behind its date" do
    check all(
            back_offset <- integer(1..30),
            quantity <- integer(1..20),
            max_runs: @runs
          ) do
      world = world!()
      book_buy!(world, ~D[2024-06-01], "10", "100")
      quote!(world, ~D[2024-07-01], "120")

      materialized = derived(world)

      # Strictly before every materialized point that carries the position.
      backdated_date = Date.add(~D[2024-06-01], -back_offset)
      book_buy!(world, backdated_date, quantity, "80")

      served = derived(world)

      assert_equal_to_its_rebuild(served, world)
      refute MemoProbe.figures(served) == MemoProbe.figures(materialized)
      assert served.first_date == backdated_date
    end
  end

  # -- I5: every write raises the version of what it can affect ----------------

  # User story (ADR-0039 §5 I5):
  # As a local portfolio maintainer,
  # I want every kind of write to announce itself to the derived layer,
  # so that no stored figure outlives a write that could have moved it.
  #
  # Acceptance criteria:
  # - A booking and a new cash account (through the journal) and a quote
  #   (beside it) raise the portfolio's version and the instance's.
  # - A rate (beside the journal) raises the instance's version; a portfolio
  #   in one currency is converted nowhere, so its own stands.
  test "I5: every write raises the version of what it can affect" do
    world = world!()

    versions = fn ->
      {DataVersion.current(Derived.portfolio_basis(world.portfolio.id)),
       DataVersion.current(Derived.global_basis())}
    end

    for {write, make, moves_portfolio?} <- [
          {"a booking", fn -> book_buy!(world, ~D[2024-01-10], "10", "100") end, true},
          {"a new cash account", fn -> cash!(world.portfolio, "Second cash") end, true},
          {"a quote", fn -> quote!(world, ~D[2024-02-01], "120") end, true},
          {"a rate", fn -> put_rate!("USD", ~D[2024-03-01], "1.10") end, false}
        ] do
      {portfolio_before, instance_before} = versions.()
      make.()
      {portfolio, instance} = versions.()

      assert portfolio > portfolio_before == moves_portfolio?, "#{write}: the portfolio's version"
      assert instance > instance_before, "#{write}: the instance's version"
    end
  end

  # -- I6: drop and rebuild against past exchange rates -------------------------

  # User story (ADR-0039 §5 I6):
  # As a local portfolio maintainer,
  # I want drop-and-rebuild to reproduce historical numbers, not today's,
  # so that the emergency procedure is a rebuild of the truth rather than a
  # re-pricing of the past at current rates.
  #
  # Acceptance criteria:
  # - The fixture carries HISTORICAL exchange rates: the rate changes midway,
  #   and the rebuilt series values each day at its own day's rate.
  # - Exact figures on days before and after the rate change.
  # - The rebuilt analysis is structurally identical to the pre-drop one.
  test "I6: drop-and-rebuild reproduces historical numbers exactly" do
    world = world!("USD")
    put_rate!("USD", ~D[2024-01-04], "1.25")
    put_rate!("USD", ~D[2024-03-01], "1.60")
    deposit!(world, "1000", ~D[2024-01-05], currency: "USD")
    book_buy!(world, ~D[2024-01-10], "10", "100")
    quote!(world, ~D[2024-02-01], "110")

    before_drop = derived(world)

    # Each day at its own rate (EUR hub, USD per EUR): 1000 USD cash / 1.25;
    # 1100 USD position / 1.25; the same position / 1.60.
    assert for(
             date <- [~D[2024-01-06], ~D[2024-02-15], ~D[2024-12-30]],
             do: digits(on(before_drop, date).value)
           ) == ["800", "880", "687.5"]

    {:ok, %{dropped: dropped, runtime_ms: runtime_ms}} =
      Derived.rebuild(fn -> derived(world) end)

    assert dropped >= 1
    assert is_integer(runtime_ms) and runtime_ms >= 0
    assert MemoProbe.figures(derived(world)) == MemoProbe.figures(before_drop)
  end

  # -- what a write does to the walks beside it --------------------------------

  # User story (2026-07-29, ADR-0032 §6 and §7.6, issues #562 and #577;
  # ADR-0039 C4):
  # As a local portfolio maintainer with more than one portfolio,
  # I want a booking to renew the walks it can move and only those, and the
  # walk it superseded to stay readable, marked stale,
  # so that a page shows the last figures while the new ones compute, and one
  # booking does not make every other portfolio recompute.
  #
  # Acceptance criteria:
  # - Before the booking no walk is handed out as superseded.
  # - After it the portfolio's own walk and the walk across portfolios are
  #   computed anew, each equal to its rebuild; the other portfolio's is still
  #   the memo's.
  # - Until a new one is stored, the walk before the booking is what the
  #   superseded read answers, with `stale: true`, for the portfolio and
  #   across portfolios.
  test "a booking renews its portfolio's walk and the instance's, and leaves the other portfolio's" do
    a = world!()
    b = %{world!() | security: a.security}
    book_buy!(a, ~D[2024-01-02], "10", "100")
    book_buy!(b, ~D[2024-01-02], "10", "100")

    everything = fn -> Performance.view_analysis(nil, today: @today) end
    own_superseded = fn -> Performance.previous_analysis(a.portfolio.id, today: @today) end
    superseded = fn -> Performance.previous_view_analysis(nil, today: @today) end

    own_before = derived(a)
    other_before = derived(b)
    everything_before = everything.()
    assert {own_superseded.(), superseded.()} == {nil, nil}

    MemoProbe.mark!()
    book_buy!(a, ~D[2024-04-02], "10", "110")

    assert MemoProbe.unmarked(own_superseded.()) == %{own_before | stale: true}
    assert MemoProbe.unmarked(superseded.()) == %{everything_before | stale: true}

    own = derived(a)
    refute MemoProbe.marked?(own), "the portfolio's walk outlived the booking"
    refute MemoProbe.figures(own) == MemoProbe.figures(own_before)
    assert_equal_to_its_rebuild(own, a)

    renewed = everything.()
    refute MemoProbe.marked?(renewed), "the walk across portfolios outlived the booking"
    refute MemoProbe.figures(renewed) == MemoProbe.figures(everything_before)

    assert MemoProbe.figures(renewed) ==
             MemoProbe.figures(DerivedConfig.with_layer_off(everything))

    other = derived(b)
    assert MemoProbe.marked?(other), "the other portfolio's walk was computed again"
    assert MemoProbe.unmarked(other) == other_before
  end

  # User story (ADR-0039, amendment of 2026-12-03; ADR-0039 I1; R-008, #1514):
  # As the operator's agent reading a portfolio's performance,
  # I want a rate write in a booking's own currency to reach the stored walk,
  # so that the walk served after the write equals its rebuild, from the memo
  # and from the durable row alike.
  #
  # Acceptance criteria:
  # - An EUR portfolio with an EUR account and an EUR security takes a
  #   delivery of 10 at 100 USD; at 1 EUR = 1.25 USD its flow and value on
  #   the delivery day are 800 EUR.
  # - A rate write of 2.00 for the same day makes them 500 EUR on the next
  #   read, with `stale: false`, exactly the walk rebuilt with the layer off,
  #   and the same again once the memo is emptied (the durable row).
  test "a rate write in a delivery's own currency reaches the served walk, from memo and row" do
    world = world!()
    put_rate!("USD", ~D[2024-01-08], "1.25")

    delivery!(world, "inbound_delivery", world.security, "10", ~D[2024-01-10],
      price: "100",
      currency_code: "USD"
    )

    flow_and_value = fn analysis ->
      day = on(analysis, ~D[2024-01-10])
      {digits(day.flow), digits(day.value)}
    end

    before = derived(world)
    assert {before.stale, flow_and_value.(before)} == {false, {"800", "800"}}

    put_rate!("USD", ~D[2024-01-08], "2.00")
    assert flow_and_value.(rebuild_from_scratch(world)) == {"500", "500"}

    for {tier, forget} <- [memo: fn -> :ok end, row: &Memo.reset/0] do
      forget.()
      served = derived(world)
      assert served.stale == false, "#{tier}"
      assert_equal_to_its_rebuild(served, world, "the walk from the #{tier}")
    end
  end
end
