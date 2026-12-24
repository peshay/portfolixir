defmodule Portfolixir.Derived.DerivedInvariantsTest do
  @moduledoc """
  ADR-0039 §5: the acceptance criteria as blocking invariants, tested as
  equations rather than examples. Every comparison is exact: whole walks
  structurally (decimals by coefficient and exponent), hand-computed figures
  by their digits, never within a tolerance.

  Covered here: I1 (rebuild equivalence, a property over every kind of
  booking), I2 (incremental equals full after a correction and a deletion), I3
  (backdating, a property of its own), I6 (drop and rebuild against past
  exchange rates), and what one booking does to the walks beside its own. I4's
  structural read shape is pinned in `derived_test.exs`, its payload half in
  the API and MCP serializer tests; I5 is `invalidation_test.exs`, and I7 is
  static (`derived_never_a_write_source_test.exs`).
  """

  use Portfolixir.DataCase, async: false
  use ExUnitProperties

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 2,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 6,
      deposit!: 4,
      depot!: 3,
      put_quote!: 3,
      put_rate!: 3,
      security_transfer!: 6,
      sell!: 3,
      split!: 3,
      unique: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Derived
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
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

  # A world that can take a booking of any kind: cash and a position from
  # before the first drawn day, a second cash account and a second depot.
  defp stocked_world! do
    world = world!()
    deposit!(world, "10000", ~D[2024-01-01], [])
    book_buy!(world, ~D[2024-01-01], "1000", "10")
    quote!(world, ~D[2024-02-01], "105.50")

    Map.merge(world, %{
      second_cash: cash!(world.portfolio, "Second cash"),
      second_depot: depot!(world.portfolio, world.cash, "Second depot")
    })
  end

  # Every kind of booking once, in any order, on any days of the year.
  defp bookings do
    facts =
      gen all(offset <- integer(0..330), units <- integer(1..50), cents <- integer(100..500_000)) do
        {Date.add(~D[2024-01-02], offset), units, Decimal.new(1, cents, -2)}
      end

    gen all(kinds <- shuffle(Transaction.kinds()), days <- list_of(facts, length: length(kinds))) do
      Enum.zip(kinds, days)
    end
  end

  # One builder per kind: a kind that has none fails I1.
  defp book_one!(kind, world, {date, units, amount}) do
    %{security: security, cash: cash, depot: depot} = world

    case kind do
      "buy" ->
        book_buy!(world, date, units, amount)

      "sell" ->
        sell!(world, security, date: date, quantity: units, price: amount)

      "split" ->
        split!(security, date, {units + 1, 1})

      "dividend" ->
        book_cash!(world, kind, amount, date, security_id: security.id)

      "balance_adjustment" ->
        stated_balance!(cash, amount, date)

      "cash_transfer" ->
        cash_transfer!(world, cash, world.second_cash, amount, date)

      "security_transfer" ->
        security_transfer!(world, depot, world.second_depot, security, units, date)

      kind when kind in ~w(inbound_delivery outbound_delivery) ->
        delivery!(world, kind, security, units, date, price: amount)

      kind when kind in ~w(interest deposit removal fee tax tax_refund) ->
        book_cash!(world, kind, amount, date)
    end
  end

  # User story (ADR-0039 §5 I1):
  # As a local portfolio maintainer,
  # I want every materialized series to equal the series rebuilt from the
  # transactions alone, for any ledger state,
  # so that the durable layer can never disagree with the single ledger truth.
  #
  # Acceptance criteria:
  # - derived == rebuild_from_scratch(transactions), structurally exact, after
  #   each booking: every kind there is, a split through its own flow.
  # - Each booking raises its portfolio's version.
  # - The bookings come in any order and on any days, so a later one often
  #   lands before the earlier ones (I3 pins backdating by itself below).
  property "I1: derived == rebuild_from_scratch(transactions) after a booking of any kind" do
    # Each run books every kind, with a read and a rebuild after each: few
    # runs, and few to shrink a failure.
    check all(bookings <- bookings(), max_runs: 5, max_shrinking_steps: 5) do
      world = stocked_world!()
      version = fn -> DataVersion.current(Derived.portfolio_basis(world.portfolio.id)) end
      derived(world)

      for {kind, facts} <- bookings do
        before = version.()
        book_one!(kind, world, facts)

        assert_equal_to_its_rebuild(derived(world), world, "the walk after a #{kind}")
        assert version.() > before, "#{kind}: the portfolio's version stands"
      end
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
