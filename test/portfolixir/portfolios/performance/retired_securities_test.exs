defmodule Portfolixir.Portfolios.Performance.RetiredSecuritiesTest do
  # Sprint 11 Lane X (D-3 of the plan): the daily walk on securities whose
  # quote feed has stopped — a delivery carrying a booked price (#779) and a
  # retired security's stale quote (#610). Risk-tier (ADR-0036): every figure
  # below is an exact Decimal, derived by hand in the comments.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quote!: 3, sell!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Contribution

  defp r6(decimal), do: Decimal.round(decimal, 6)

  defp day(result, date), do: Enum.find(result.series, &(Date.compare(&1.date, date) == :eq))

  # A delivery, with or without a booked price: `price` is persisted on both
  # delivery kinds (#585) and, since #779, no longer data retention only.
  defp delivery!(world, security, type, quantity, date, opts \\ []) do
    attrs = %{
      portfolio_id: world.portfolio.id,
      securities_account_id: world.depot.id,
      security_id: security.id,
      type: type,
      date: date,
      quantity: quantity,
      currency_code: "EUR"
    }

    attrs =
      case Keyword.get(opts, :price) do
        nil -> attrs
        price -> Map.put(attrs, :price, price)
      end

    {:ok, tx} = Ledger.create_transaction(Actor.owner_ui(), attrs)
    tx
  end

  defp retire!(security) do
    {:ok, retired} = Catalog.update_security(Actor.owner_ui(), security, %{is_retired: true})
    retired
  end

  # User story (#779):
  # As a local portfolio maintainer whose failed holding was booked out of the
  # depot as an outbound delivery at price 0,
  # I want that total loss to enter the period's TTWROR,
  # so that the write-off is a loss in the figure and not a withdrawal at the
  # last stale quote.
  #
  # Acceptance criteria:
  # - A delivery carrying a booked price enters the day's external flow at that
  #   price: booked out at 0, the flow is 0 and the day's return is -100 %.
  # - The position's contribution on that day is the whole value it lost.
  # - The same booking without a price keeps the day's-quote rule: the stale
  #   quote values the outflow, the return base collapses to zero and the day
  #   reads flat, exactly as before this change.
  test "a total loss booked out at price 0 shows the loss in the period's TTWROR" do
    world = base_world(name: "TL", cash_name: "TL Cash", depot_name: "TL Depot")
    security = create_security!(name: "Failed Co", ticker: "FAIL")

    deposit!(world, "1000", ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-01], "100")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])

    # The feed stopped at 100; the position leaves the depot at 0.
    delivery!(world, security, "outbound_delivery", "10", ~D[2026-01-20], price: "0")

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # V_19 = 1000 (10 x the carried 100), F_20 = 10 x 0 = 0, V_20 = 0:
    # r_20 = 0 / (1000 + 0) - 1 = -1.
    assert Decimal.equal?(day(result, ~D[2026-01-20]).flow, Decimal.new("0"))
    assert Decimal.equal?(result.ttwror, Decimal.new("-1"))
    assert Decimal.equal?(result.end_value, Decimal.new("0"))
    # The money facts: the deposit is the only external money.
    assert Decimal.equal?(result.net_external_flows, Decimal.new("1000"))

    # 0 - 1000 - (-0) = -1000, the day's contribution.
    day = {:range, ~D[2026-01-20], ~D[2026-01-20]}

    {:ok, %{positions: [row]}} =
      Contribution.for_portfolio(world.portfolio.id, period: day, today: ~D[2026-01-21])

    assert Enum.map([row.start_value, row.end_value, row.net_flows, row.contribution], &digits/1) ==
             ~w(1000 0 0 -1000)
  end

  test "the same write-off without a booked price stays as today: flat, at the stale quote" do
    world = base_world(name: "TLU", cash_name: "TLU Cash", depot_name: "TLU Depot")
    security = create_security!(name: "Unpriced Exit Co", ticker: "UEX")

    deposit!(world, "1000", ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-01], "100")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])

    delivery!(world, security, "outbound_delivery", "10", ~D[2026-01-20])

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # F_20 = -10 x 100 at the carried quote; the base 1000 - 1000 = 0 makes
    # the day a factor of 1 (day_factor/2), so nothing of the loss shows.
    assert Decimal.equal?(day(result, ~D[2026-01-20]).flow, Decimal.new("-1000"))
    assert Decimal.equal?(result.ttwror, Decimal.new("0"))
    assert Decimal.equal?(result.net_external_flows, Decimal.new("0"))
  end

  # User story (#779, the inbound side):
  # As a local portfolio maintainer recording an inbound delivery at the value
  # the transfer statement carries,
  # I want that value, not the day's quote, to be the flow,
  # so that the walk and the money-weighted set (ADR-0034 §1: deliveries at
  # full transaction value) agree on the same booking.
  #
  # Acceptance criteria:
  # - Delivered in at 80 while the quote is 100, the flow is 5 x 80 = 400 and
  #   the difference to the market value is the day's return.
  test "a priced inbound delivery enters the flow at its booked price" do
    world = base_world(name: "PID", cash_name: "PID Cash", depot_name: "PID Depot")
    security = create_security!(name: "Delivered Co", ticker: "DLV")

    deposit!(world, "1000", ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-01], "100")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])

    delivery!(world, security, "inbound_delivery", "5", ~D[2026-01-10], price: "80")

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-11])

    # V_9 = 1000, F_10 = 5 x 80 = 400, V_10 = 15 x 100 = 1500:
    # r_10 = 1500 / 1400 - 1 = 0.0714285...
    assert Decimal.equal?(day(result, ~D[2026-01-10]).flow, Decimal.new("400"))
    assert Decimal.equal?(r6(result.ttwror), Decimal.new("0.071429"))
    assert Decimal.equal?(result.net_external_flows, Decimal.new("1400"))
  end

  # User story (#779, the basis queue):
  # As a local portfolio maintainer whose unquoted position is delivered out
  # at its booked price on the day a buy re-prices the rest,
  # I want the delivered units to leave the lot queue at that price like a
  # sale would,
  # so that F_d and B_d never disagree about the same units.
  #
  # Acceptance criteria:
  # - Booked out at the old price on a trade-step day: no return, the retained
  #   sleeve's step alone (was: the delivered units marked at the day's price).
  # - Booked out at 0 on the same day: the loss on those units is return, the
  #   retained sleeve's step is unchanged.
  test "a priced outbound delivery leaves the lot queue at its price on a trade-step day" do
    world = base_world(name: "PQ", cash_name: "PQ Cash", depot_name: "PQ Depot")
    security = create_security!(name: "Queue Co", ticker: "QUE")

    deposit!(world, "1000", ~D[2026-01-01])
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])

    delivery!(world, security, "outbound_delivery", "4", ~D[2026-01-10], price: "100")
    buy!(world, security, quantity: "1", price: "500", date: ~D[2026-01-10])

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-11])

    # F_10 = -4 x 100 = -400; lots: the delivery consumes 4 of the sleeve at
    # its own price, the buy adds 1 at 500; B_10 = 6 x (500 - 100) = 2400.
    # V_10 = 7 x 500 - 500 (the buy's cash) = 3000 = 1000 - 400 + 2400.
    assert Decimal.equal?(day(result, ~D[2026-01-10]).flow, Decimal.new("-400"))
    assert Decimal.equal?(day(result, ~D[2026-01-10]).basis, Decimal.new("2400"))
    assert Decimal.equal?(result.ttwror, Decimal.new("0"))
  end

  test "a write-off at 0 on a trade-step day realises the loss on the delivered units only" do
    world = base_world(name: "PQ0", cash_name: "PQ0 Cash", depot_name: "PQ0 Depot")
    security = create_security!(name: "Queue Zero Co", ticker: "QZE")

    deposit!(world, "1000", ~D[2026-01-01])
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])

    delivery!(world, security, "outbound_delivery", "4", ~D[2026-01-10], price: "0")
    buy!(world, security, quantity: "1", price: "500", date: ~D[2026-01-10])

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-11])

    # F_10 = 0, B_10 = 2400 as above; base = 1000 + 0 + 2400 = 3400 against
    # V_10 = 3000: the 4 units worth 400 at basis are the loss, -0.117647.
    assert Decimal.equal?(day(result, ~D[2026-01-10]).flow, Decimal.new("0"))
    assert Decimal.equal?(day(result, ~D[2026-01-10]).basis, Decimal.new("2400"))
    assert Decimal.equal?(r6(result.ttwror), Decimal.new("-0.117647"))
  end

  # User story (#610):
  # As a local portfolio maintainer whose delisted holding keeps its last
  # quote for months,
  # I want a trade that re-prices the retired position to restate the basis
  # instead of booking the difference to a stale quote as return,
  # so that the gap between the feed's last close and the next booking shows
  # zero return — the same rule #545 applies to never-quoted positions.
  #
  # Acceptance criteria:
  # - is_retired set and no newer quote row: the trade point emits the basis
  #   step; the day reads zero.
  # - The same walk with the flag unset keeps booking the re-pricing as return
  #   (the byte-identical guarantee for actively quoted portfolios).
  # - A quote row anywhere after the trade keeps the security measured: the
  #   carried quote is then not stale, and the trade day stays return.
  test "a retired security's stale quote is not a measurement: the re-pricing is a basis step" do
    world = base_world(name: "RET", cash_name: "RET Cash", depot_name: "RET Depot")
    security = create_security!(name: "Delisted Co", ticker: "DLS")

    deposit!(world, "1000", ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-01], "100")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])
    retire!(security)

    deposit!(world, "50", ~D[2026-01-20])
    buy!(world, security, quantity: "1", price: "50", date: ~D[2026-01-20])

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # V_19 = 1000, F_20 = 50, B_20 = 10 x (50 - 100) = -500, V_20 = 11 x 50 = 550
    # = 1000 + 50 - 500: zero return across the gap.
    assert Decimal.equal?(day(result, ~D[2026-01-20]).basis, Decimal.new("-500"))
    assert Decimal.equal?(result.ttwror, Decimal.new("0"))
    assert Decimal.equal?(result.end_value, Decimal.new("550"))
  end

  test "the same walk with the flag unset keeps the re-pricing as return" do
    world = base_world(name: "NRET", cash_name: "NRET Cash", depot_name: "NRET Depot")
    security = create_security!(name: "Still Listed Co", ticker: "STL")

    deposit!(world, "1000", ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-01], "100")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])

    deposit!(world, "50", ~D[2026-01-20])
    buy!(world, security, quantity: "1", price: "50", date: ~D[2026-01-20])

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # r_20 = 550 / (1000 + 50) - 1 = -0.476190...: the trade re-prices the
    # measured position, and that stays return (ADR-0010, 2026-07-24).
    assert Decimal.equal?(day(result, ~D[2026-01-20]).basis, Decimal.new("0"))
    assert Decimal.equal?(r6(result.ttwror), Decimal.new("-0.476190"))
  end

  # User story (PR #1102, retiring to clear the catalog findings):
  # As the operator's agent retiring a sold-out security so it leaves the
  # stale_quote, missing_quote and missing_logo sets,
  # I want the retire to leave the walk alone for a security quoted after
  # its last trade,
  # so that tidying such a security does not move its performance figures.
  #
  # Acceptance criteria:
  # - Bought, sold out and quoted after the sale: the walk read before and
  #   after retiring is identical, the daily series included. (A security
  #   whose feed stopped before its last trade can change by #610's basis
  #   step, which the tests above pin.)
  test "retiring a sold-out security quoted after its last trade leaves the walk identical" do
    world = base_world(name: "RSO", cash_name: "RSO Cash", depot_name: "RSO Depot")
    security = create_security!(name: "Sold Out Co", ticker: "SOC")

    deposit!(world, "1000", ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-01], "100")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-10], "110")
    sell!(world, security, quantity: "10", price: "120", date: ~D[2026-01-15])
    put_quote!(security, ~D[2026-01-20], "130")

    {:ok, before} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])
    retire!(security)
    {:ok, after_retiring} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # Everything but as_of, the second each read was computed in: two reads
    # that straddle a second differ there and nowhere else.
    assert Map.delete(after_retiring, :as_of) == Map.delete(before, :as_of)
    # Not an empty walk compared with itself: the sale's gain is in it.
    assert Decimal.equal?(before.end_value, Decimal.new("1200"))
  end

  test "a quote row after the trade keeps a retired security measured" do
    world = base_world(name: "RLQ", cash_name: "RLQ Cash", depot_name: "RLQ Depot")
    security = create_security!(name: "Relisted Co", ticker: "RLS")

    deposit!(world, "1000", ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-01], "100")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])
    retire!(security)

    deposit!(world, "50", ~D[2026-01-10])
    buy!(world, security, quantity: "1", price: "50", date: ~D[2026-01-10])
    put_quote!(security, ~D[2026-01-20], "60")

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # A newer quote row exists, so the carried quote is not stale: day 10 is
    # return (550 / 1050 - 1), day 20 is the quote move 50 -> 60 (+20 %);
    # chained: 0.523809... x 1.2 - 1 = -0.371428...
    assert Decimal.equal?(day(result, ~D[2026-01-10]).basis, Decimal.new("0"))
    assert Decimal.equal?(r6(result.ttwror), Decimal.new("-0.371429"))
  end

  test "a partial sale of a retired position realises the sold slice and restates the rest" do
    world = base_world(name: "RPS", cash_name: "RPS Cash", depot_name: "RPS Depot")
    security = create_security!(name: "Partly Sold Co", ticker: "PSD")

    deposit!(world, "1000", ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-01], "100")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])
    retire!(security)

    sell!(world, security, quantity: "2", price: "50", date: ~D[2026-01-20])

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # The sale consumes 2 of the sleeve and contributes nothing (real cash);
    # B_20 = 8 x (50 - 100) = -400; V_20 = 8 x 50 + 100 = 500 against
    # 1000 - 400 = 600: the sold slice's loss, -0.166666...
    assert Decimal.equal?(day(result, ~D[2026-01-20]).basis, Decimal.new("-400"))
    assert Decimal.equal?(r6(result.ttwror), Decimal.new("-0.166667"))
  end

  # Closing-act finding (risk-tier verification pass, #779): a priced
  # delivery entered F_d at its booked price but was no price observation, so
  # a security with no price yet was valued at 0 the same day — V_d and F_d
  # disagreed about the very units #779 aligned, and the day read as a loss
  # that never recovered. A priced delivery now seeds the price of a security
  # that has none; an already priced position keeps the day's price.
  test "a priced delivery seeds the price of a security that has none yet" do
    world = base_world(name: "PDS", cash_name: "PDS Cash", depot_name: "PDS Depot")
    security = create_security!(name: "Seeded Co", ticker: "SEED")

    deposit!(world, "1000", ~D[2026-01-01])
    delivery!(world, security, "inbound_delivery", "5", ~D[2026-01-10], price: "80")
    put_quote!(security, ~D[2026-01-20], "80")

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # 01-10: V = 1000 cash + 5 x 80 = 1400, F = 400: r = 1400 / (1000 + 400) - 1 = 0.
    # 01-20: the first quote at the same 80 is a basis step of 0 — nothing moves.
    assert Decimal.equal?(day(result, ~D[2026-01-10]).value, Decimal.new("1400"))
    assert Decimal.equal?(day(result, ~D[2026-01-10]).flow, Decimal.new("400"))
    assert Decimal.equal?(result.ttwror, Decimal.new("0"))
    assert Decimal.equal?(result.end_value, Decimal.new("1400"))
    assert Decimal.equal?(result.invested_capital, Decimal.new("1400"))
  end

  test "a priced delivery as the portfolio's first booking, and one never quoted, are not a total loss" do
    world = base_world(name: "PDF", cash_name: "PDF Cash", depot_name: "PDF Depot")
    security = create_security!(name: "First Delivered Co", ticker: "FDL")

    delivery!(world, security, "inbound_delivery", "5", ~D[2026-01-01], price: "80")

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # 01-01: V = 5 x 80 = 400, F = 400: r = 400 / (0 + 400) - 1 = 0, and the
    # holding stays visible at its booked price with no quote ever.
    assert Decimal.equal?(day(result, ~D[2026-01-01]).value, Decimal.new("400"))
    assert Decimal.equal?(result.ttwror, Decimal.new("0"))
    assert Decimal.equal?(result.end_value, Decimal.new("400"))
  end

  test "a priced delivery re-prices a retired security's stale quote as a basis step, like a trade" do
    world = base_world(name: "PDR", cash_name: "PDR Cash", depot_name: "PDR Depot")
    security = create_security!(name: "Retired Delivered Co", ticker: "RDL")

    deposit!(world, "1000", ~D[2026-01-01])
    put_quote!(security, ~D[2026-01-01], "100")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])
    retire!(security)
    delivery!(world, security, "inbound_delivery", "5", ~D[2026-01-10], price: "80")

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-21])

    # 01-10: the stale 100 is not a measurement, so the booked 80 re-prices
    # the held 10 as basis (-200); F = 5 x 80 = 400; V = 15 x 80 = 1200:
    # r = 1200 / (1000 + 400 - 200) - 1 = 0 — no phantom return on the
    # delivered units, no return on the re-pricing of the held ones.
    assert Decimal.equal?(day(result, ~D[2026-01-10]).value, Decimal.new("1200"))
    assert Decimal.equal?(day(result, ~D[2026-01-10]).flow, Decimal.new("400"))
    assert Decimal.equal?(day(result, ~D[2026-01-10]).basis, Decimal.new("-200"))
    assert Decimal.equal?(result.ttwror, Decimal.new("0"))
  end
end
