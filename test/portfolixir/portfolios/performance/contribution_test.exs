defmodule Portfolixir.Portfolios.Performance.ContributionTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 5,
      delivery!: 6,
      deposit!: 3,
      deposit!: 4,
      put_rate!: 3,
      security_transfer!: 6,
      split!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Contribution
  alias Portfolixir.WorldFixtures

  @today ~D[2026-06-30]

  # The invariants of ADR-0051 one at a time, on small worlds; I1, the sum of
  # the table, stands in contribution_identity_test.exs.

  defp zero?(decimal), do: Decimal.equal?(decimal, Decimal.new("0"))
  defp equal?(decimal, expected), do: Decimal.equal?(decimal, Decimal.new(expected))

  defp row(result, security), do: Enum.find(result.positions, &(&1.security_id == security.id))

  defp assert_remainder_zero(result) do
    assert zero?(result.remainder.interest)
    assert zero?(result.remainder.standalone_fees_and_taxes)
    assert zero?(result.remainder.cash_currency_effect)
    assert zero?(result.totals.remainder)
  end

  # A EUR and a USD position bought before 2026, EUR/USD at 1.25 throughout.
  defp steady_world do
    world = base_world(name: "Steady", cash_name: "Cash EUR", depot_name: "Depot EUR")

    usd =
      world.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot USD")
      |> Map.put(:portfolio, world.portfolio)

    eur_fund = create_security!(name: "Steady EUR", ticker: "STE")
    usd_fund = create_security!(name: "Steady USD", ticker: "STU", currency: "USD")

    put_rate!("USD", ~D[2025-12-01], "1.25")
    deposit!(world, "3000", ~D[2025-12-01])
    deposit!(usd, "1000", ~D[2025-12-01], currency: "USD")
    WorldFixtures.buy!(world, eur_fund, quantity: "10", price: "100", date: ~D[2025-12-01])

    WorldFixtures.buy!(usd, usd_fund,
      quantity: "5",
      price: "80",
      date: ~D[2025-12-01],
      currency: "USD"
    )

    WorldFixtures.put_quotes!(eur_fund, [{~D[2025-12-01], "100"}, {~D[2026-03-02], "100"}])
    WorldFixtures.put_quotes!(usd_fund, [{~D[2025-12-01], "80"}, {~D[2026-03-02], "80"}])

    %{world: world, usd: usd, eur_fund: eur_fund, usd_fund: usd_fund}
  end

  # User story (FR-41, ADR-0051 §1):
  # As a local portfolio maintainer,
  # I want to see which position made how much of a period's money result,
  # so that I can tell what moved my wealth and what only sat there.
  #
  # Acceptance criteria (ADR-0051 I2):
  # - With unchanging prices and exchange rates, and no bookings inside the
  #   window except deposits and removals, every position contributes exactly
  #   0, and so does every remainder line.
  # - Each position held across the window is listed with equal start and end
  #   values (base currency, a USD position at the day's rate), held at both
  #   ends, with no flows, income or costs.
  test "nothing moves: every position and every remainder line contributes 0 (I2)" do
    %{world: world, usd: usd, eur_fund: eur_fund, usd_fund: usd_fund} = steady_world()

    # Inside the window: money in and out, in both currencies, and a rate
    # point that restates the same rate.
    deposit!(world, "500", ~D[2026-02-02])
    book_cash!(world, "removal", "200", ~D[2026-03-02])
    deposit!(usd, "100", ~D[2026-04-01], currency: "USD")
    book_cash!(usd, "removal", "50", ~D[2026-05-04], currency_code: "USD")
    put_rate!("USD", ~D[2026-03-02], "1.25")

    {:ok, result} =
      Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    assert result.start_date == ~D[2026-01-01]
    assert result.end_date == @today
    assert result.base_currency == "EUR"
    assert length(result.positions) == 2

    eur_row = row(result, eur_fund)
    usd_row = row(result, usd_fund)

    assert eur_row.name == "Steady EUR"
    assert equal?(eur_row.start_value, "1000")
    assert equal?(eur_row.end_value, "1000")
    # 5 x 80 USD at 0.8 EUR per USD.
    assert equal?(usd_row.start_value, "320")
    assert equal?(usd_row.end_value, "320")

    for position <- result.positions do
      assert zero?(position.contribution)
      assert zero?(position.net_flows)
      assert zero?(position.income)
      assert zero?(position.costs)
      assert position.held_at_start
      assert position.held_at_end
    end

    assert_remainder_zero(result)
    assert zero?(result.totals.positions)
    assert zero?(result.totals.result)
  end

  # User story (FR-41, ADR-0051 §1, §4):
  # As a local portfolio maintainer,
  # I want a position I opened and closed inside the period to show what it
  # made, in money I can check against the two bookings,
  # so that a round trip is not lost just because I hold nothing at either end.
  #
  # Acceptance criteria (ADR-0051 I3):
  # - A position in the base currency, bought and sold entirely inside the
  #   window with no quote in between, contributes exactly
  #   (sell price − buy price) × quantity − costs.
  # - It appears in the table although it is held at neither end: start and
  #   end value 0, net flows buy minus sell value, costs the fees and taxes
  #   of both trades.
  test "a round trip inside the window contributes its trade result (I3)" do
    world = base_world(name: "Round", cash_name: "Cash", depot_name: "Depot")
    share = create_security!(name: "Round Trip", ticker: "RTP")

    deposit!(world, "1000", ~D[2026-01-05])

    WorldFixtures.buy!(world, share,
      quantity: "10",
      price: "20",
      fees: "1.5",
      taxes: "0.5",
      date: ~D[2026-02-02]
    )

    WorldFixtures.sell!(world, share,
      quantity: "10",
      price: "26",
      fees: "1.5",
      taxes: "0.75",
      date: ~D[2026-04-01]
    )

    {:ok, result} = Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    assert [position] = result.positions
    assert position.security_id == share.id
    refute position.held_at_start
    refute position.held_at_end
    assert zero?(position.start_value)
    assert zero?(position.end_value)
    # 10 x 20 bought, 10 x 26 sold.
    assert equal?(position.net_flows, "-60")
    assert equal?(position.costs, "4.25")
    assert zero?(position.income)
    # (26 - 20) x 10 - 4.25
    assert equal?(position.contribution, "55.75")

    assert_remainder_zero(result)
    assert equal?(result.totals.result, "55.75")
  end

  # User story (FR-41, ADR-0051 §3):
  # As a local portfolio maintainer,
  # I want money I pay in or take out to leave every position's contribution
  # and every remainder line alone,
  # so that topping up my account never reads as a position earning money.
  #
  # Acceptance criteria (ADR-0051 I4):
  # - A deposit or a removal changes no contribution and no remainder line,
  #   with prices and exchange rates moving around it.
  # - It leaves the money result alone too: it is an external flow.
  # - A deposit into a foreign-currency account contributes nothing either
  #   (booked after the window's last rate move, so no later revaluation of
  #   the larger balance enters the comparison).
  test "a deposit or a removal changes no contribution and no remainder line (I4)" do
    %{world: world, usd: usd, eur_fund: eur_fund, usd_fund: usd_fund} = steady_world()
    WorldFixtures.put_quote!(eur_fund, ~D[2026-03-02], "110")
    WorldFixtures.put_quote!(usd_fund, ~D[2026-03-02], "90")
    put_rate!("USD", ~D[2026-04-01], "1.6")

    {:ok, before} = Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    deposit!(world, "700", ~D[2026-02-02])
    book_cash!(world, "removal", "300", ~D[2026-05-04])
    deposit!(usd, "40", ~D[2026-04-15], currency: "USD")
    book_cash!(usd, "removal", "25", ~D[2026-06-01], currency_code: "USD")

    {:ok, later} = Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    assert later.positions == before.positions
    assert later.remainder == before.remainder
    assert later.totals == before.totals
    # The prices did move: 10 x (110 - 100) and 5 x 90 x 0.625 - 5 x 80 x 0.8.
    assert equal?(row(later, eur_fund).contribution, "100")
    assert equal?(row(later, usd_fund).contribution, "-38.75")
  end

  # User story (FR-41, ADR-0051 §5, ADR-0028):
  # As a local portfolio maintainer,
  # I want a stock split inside the period to leave the position's
  # contribution exactly where the market move puts it,
  # so that doubling my share count never reads as a gain or a loss.
  #
  # Acceptance criteria (ADR-0051 I5):
  # - A split inside the window changes no contribution: a position that
  #   splits 2:1 contributes exactly what the same position without a split
  #   contributes over the same prices.
  # - The split is no flow: net flows stay 0, and the end value counts the
  #   post-split units at the post-split price.
  test "a split inside the window changes no contribution (I5)" do
    world = base_world(name: "Split", cash_name: "Cash", depot_name: "Depot")
    plain = create_security!(name: "Plain Share", ticker: "PLN")
    splitter = create_security!(name: "Split Share", ticker: "SPL")

    deposit!(world, "3000", ~D[2025-12-01])
    WorldFixtures.buy!(world, plain, quantity: "10", price: "100", date: ~D[2025-12-01])
    WorldFixtures.buy!(world, splitter, quantity: "10", price: "100", date: ~D[2025-12-01])

    WorldFixtures.put_quotes!(plain, [
      {~D[2025-12-01], "100"},
      {~D[2026-02-02], "110"},
      {~D[2026-05-04], "120"}
    ])

    # As-traded closes: 110 before the split, 60 after it (= 120 pre-split).
    WorldFixtures.put_quotes!(splitter, [
      {~D[2025-12-01], "100"},
      {~D[2026-02-02], "110"},
      {~D[2026-05-04], "60"}
    ])

    split!(splitter, ~D[2026-03-02], {2, 1})

    {:ok, result} = Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    plain_row = row(result, plain)
    split_row = row(result, splitter)

    assert equal?(plain_row.contribution, "200")
    assert split_row.contribution == plain_row.contribution
    assert zero?(split_row.net_flows)
    assert equal?(split_row.start_value, "1000")
    # 20 units at 60.
    assert equal?(split_row.end_value, "1200")
    assert equal?(result.totals.result, "400")
  end

  # User story (FR-41, ADR-0051 §6, ADR-0019):
  # As a local portfolio maintainer with two depots,
  # I want moving shares between my depots to change no contribution, and a
  # view that sees one depot to treat the move as money crossing its edge,
  # so that a position is never charged with its own transfer.
  #
  # Acceptance criteria (ADR-0051 I6):
  # - A transfer between two depots of one portfolio changes no contribution.
  # - In a view that sees only one of the two depots, the moved value is a
  #   boundary flow of that position, at the day's price: out of the
  #   sending depot's view, into the receiving one's.
  # - The two views' contributions add up to the portfolio's.
  test "a transfer between depots changes no contribution; a view sees a boundary flow (I6)" do
    world = base_world(name: "Depots", cash_name: "Cash A", depot_name: "Depot A")
    other = add_depot(world.portfolio, cash_name: "Cash B", depot_name: "Depot B")
    mover = create_security!(name: "Mover", ticker: "MOV")

    deposit!(world, "2000", ~D[2025-12-01])
    WorldFixtures.buy!(world, mover, quantity: "10", price: "100", date: ~D[2025-12-01])

    WorldFixtures.put_quotes!(mover, [
      {~D[2025-12-01], "100"},
      {~D[2026-02-02], "110"},
      {~D[2026-05-04], "120"}
    ])

    pid = world.portfolio.id
    {:ok, before} = Contribution.for_portfolio(pid, period: "ytd", today: @today)

    security_transfer!(world, world.depot, other.depot, mover, "4", ~D[2026-03-02])

    {:ok, later} = Contribution.for_portfolio(pid, period: "ytd", today: @today)

    assert later.positions == before.positions
    assert later.remainder == before.remainder
    assert equal?(row(later, mover).contribution, "200")

    view_a = view_over!([world.depot], [world.cash])
    view_b = view_over!([other.depot], [])

    {:ok, in_a} = Contribution.for_portfolio(pid, view: view_a.id, period: "ytd", today: @today)
    {:ok, in_b} = Contribution.for_portfolio(pid, view: view_b.id, period: "ytd", today: @today)

    # Depot A: 10 held at 100, 4 leave at 110 (a boundary outflow of 440),
    # 6 end at 120.
    sender = row(in_a, mover)
    assert equal?(sender.start_value, "1000")
    assert equal?(sender.net_flows, "-440")
    assert equal?(sender.end_value, "720")
    assert equal?(sender.contribution, "160")
    assert equal?(in_a.totals.result, "160")
    assert in_a.view_id == view_a.id

    # Depot B: 4 arrive at 110 (a boundary inflow) and end at 120.
    receiver = row(in_b, mover)
    refute receiver.held_at_start
    assert equal?(receiver.net_flows, "440")
    assert equal?(receiver.end_value, "480")
    assert equal?(receiver.contribution, "40")
    assert equal?(in_b.totals.result, "40")

    assert Decimal.equal?(
             Decimal.add(sender.contribution, receiver.contribution),
             row(later, mover).contribution
           )
  end

  # User story (FR-41, ADR-0051 §10):
  # As a local portfolio maintainer,
  # I want a position the walk could not value to stay in the table, named,
  # with the number of days it counted zero and why,
  # so that the sum still agrees with my money result and I know which price
  # or rate to add.
  #
  # Acceptance criteria (ADR-0051 I7):
  # - A position that counted zero keeps its place in the sum: the positions
  #   plus the remainder still equal the money result.
  # - It carries `unvalued_days`, the window days on which it was held and
  #   counted zero, and `unvalued_reason`: `:no_price` without any price,
  #   `:no_rate` without a rate path to the base currency.
  # - A position unvalued for part of the window counts only those days; a
  #   valued position carries 0 days and no reason.
  test "a position that counted zero keeps its place and carries its days (I7)" do
    world = base_world(name: "Gaps", cash_name: "Cash", depot_name: "Depot")
    valued = create_security!(name: "Valued Fund", ticker: "VAL")
    ghost = create_security!(name: "Ghost Fund", ticker: "GHO")
    late = create_security!(name: "Late Quote", ticker: "LTQ")
    yen = create_security!(name: "Yen Co", ticker: "YEN", currency: "JPY")

    deposit!(world, "1000", ~D[2025-12-01])
    WorldFixtures.buy!(world, valued, quantity: "5", price: "100", date: ~D[2025-12-01])
    WorldFixtures.put_quotes!(valued, [{~D[2025-12-01], "100"}, {~D[2026-04-01], "110"}])

    # Never priced: no booked price, no quote.
    delivery!(world, "inbound_delivery", ghost, "5", ~D[2026-02-02])
    # Unpriced until its first quote lands on 2026-04-01.
    delivery!(world, "inbound_delivery", late, "10", ~D[2026-02-02])
    WorldFixtures.put_quote!(late, ~D[2026-04-01], "20")
    # Priced in JPY, but no JPY rate is stored.
    delivery!(world, "inbound_delivery", yen, "100", ~D[2026-03-02],
      price: "1000",
      currency_code: "JPY"
    )

    {:ok, result} = Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    assert length(result.positions) == 4

    ghost_row = row(result, ghost)
    assert ghost_row.held_at_end
    assert zero?(ghost_row.end_value)
    assert zero?(ghost_row.contribution)
    # 2026-02-02 to 2026-06-30.
    assert ghost_row.unvalued_days == 149
    assert ghost_row.unvalued_reason == :no_price

    yen_row = row(result, yen)
    assert zero?(yen_row.contribution)
    # 2026-03-02 to 2026-06-30.
    assert yen_row.unvalued_days == 121
    assert yen_row.unvalued_reason == :no_rate

    late_row = row(result, late)
    # 2026-02-02 to 2026-03-31; delivered at no value, it ends at 10 x 20.
    assert late_row.unvalued_days == 58
    assert late_row.unvalued_reason == :no_price
    assert equal?(late_row.contribution, "200")

    valued_row = row(result, valued)
    assert valued_row.unvalued_days == 0
    assert valued_row.unvalued_reason == nil
    assert equal?(valued_row.contribution, "50")

    assert equal?(result.totals.result, "250")
    assert equal?(result.totals.positions, "250")
    assert_remainder_zero(result)

    # Every balance was valued: no cash account is named (#1055).
    assert result.unvalued_cash_accounts == []
  end

  # User story (FR-41 review round, ADR-0051 §5 and §10):
  # As a local portfolio maintainer who buys a security priced in a currency
  # the instance holds no rate for yet,
  # I want the trade to bring its units in at the cash it cost,
  # so that the position is not credited with its whole value the day a rate
  # arrives, and the currency line does not book the purchase as a loss.
  #
  # Acceptance criteria:
  # - A trade whose price currency has no rate path to the base on the
  #   booking day is a flow into its position at its cash leg in the base
  #   currency: the position's net flows are what it cost, and the currency
  #   effect on cash holds no settlement difference for it.
  # - Once the first rate arrives, the position contributes its value against
  #   that cost; if none ever arrives, it contributes minus that cost, and it
  #   is named as unvalued with its days (I7).
  # - The positions plus the remainder lines still sum to the money result (I1).
  test "a trade whose price currency has no rate yet flows in at its cash leg" do
    world = base_world(name: "Rateless", cash_name: "Cash", depot_name: "Depot")
    yen = create_security!(name: "Yen Late Co", ticker: "YLC", currency: "JPY")
    franc = create_security!(name: "Franc Never AG", ticker: "FNA", currency: "CHF")

    deposit!(world, "1000", ~D[2025-12-01])

    # 10 @ 1000 JPY settled 62 EUR; the first JPY rate (160) arrives on
    # 2026-04-01 and values the position at 10 x 1000 / 160 = 62.5.
    WorldFixtures.cross_trade!(world, yen,
      quantity: "10",
      price: "1000",
      settled: "62",
      gross: "62",
      date: ~D[2026-02-03]
    )

    WorldFixtures.put_quotes!(yen, [{~D[2026-02-03], "1000"}])
    put_rate!("JPY", ~D[2026-04-01], "160")

    # 1 @ 50 CHF settled 65 EUR; no CHF rate ever arrives.
    WorldFixtures.cross_trade!(world, franc,
      quantity: "1",
      price: "50",
      settled: "65",
      gross: "65",
      date: ~D[2026-02-03]
    )

    WorldFixtures.put_quotes!(franc, [{~D[2026-02-03], "50"}])

    {:ok, result} = Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    yen_row = row(result, yen)
    assert equal?(yen_row.net_flows, "62")
    assert zero?(yen_row.costs)
    assert equal?(yen_row.end_value, "62.5")
    assert equal?(yen_row.contribution, "0.5")
    # 2026-02-03 to 2026-03-31.
    assert yen_row.unvalued_days == 57
    assert yen_row.unvalued_reason == :no_rate

    franc_row = row(result, franc)
    assert equal?(franc_row.net_flows, "65")
    assert zero?(franc_row.end_value)
    assert equal?(franc_row.contribution, "-65")
    # 2026-02-03 to 2026-06-30.
    assert franc_row.unvalued_days == 148
    assert franc_row.unvalued_reason == :no_rate

    assert_remainder_zero(result)
    # 873 cash + 62.5 - the 1000 held at the start.
    assert equal?(result.totals.result, "-64.5")
    assert equal?(result.totals.positions, "-64.5")
  end

  # User story (#1051, ADR-0051 §1 and the 2026-10-03 amendment's no-rate row):
  # As a local portfolio maintainer who buys a security priced in a currency
  # the instance holds no rate for, through my EUR account, and pays fees,
  # I want those fees to be the position's costs, counted once,
  # so that the costs column shows what the trade cost me in fees, exactly
  # the trade costs the walk counts that day.
  #
  # Acceptance criteria:
  # - A trade whose price currency has no rate path on its day flows into its
  #   position at its cash leg less its fees and taxes, and those, read in
  #   the account's currency, are its costs: the position's costs equal the
  #   walk's trade costs that day (ADR-0051 §1).
  # - The position's contribution is what the whole cash leg cost, as before.
  # - No settlement difference is left on the currency effect on cash.
  # - The positions plus the remainder lines still sum to the money result
  #   (I1).
  test "a trade with no rate flows in at its cash leg less its fees and taxes, its costs" do
    world = base_world(name: "Rateless Fees", cash_name: "Cash", depot_name: "Depot")
    franc = create_security!(name: "Franc Fee AG", ticker: "FFA", currency: "CHF")

    deposit!(world, "1000", ~D[2025-12-01])

    # 1 @ 50 CHF settled 65 EUR, fees 2 and taxes 1 EUR: 68 EUR paid. No CHF
    # rate ever arrives.
    WorldFixtures.cross_trade!(world, franc,
      quantity: "1",
      price: "50",
      settled: "65",
      fees: "2",
      taxes: "1",
      gross: "68",
      date: ~D[2026-02-03]
    )

    WorldFixtures.put_quotes!(franc, [{~D[2026-02-03], "50"}])

    {:ok, result} = Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    position = row(result, franc)
    # 68 EUR paid, less the 3 EUR of fees and taxes that are its costs.
    assert equal?(position.net_flows, "65")
    assert equal?(position.costs, "3")
    assert zero?(position.end_value)
    assert equal?(position.contribution, "-68")
    assert position.unvalued_reason == :no_rate

    %{daily: daily} = Performance.analysis(world.portfolio.id, today: @today)
    assert Decimal.equal?(position.costs, costs_on(daily, ~D[2026-02-03]))

    assert_remainder_zero(result)
    # 932 cash - the 1000 held at the start.
    assert equal?(result.totals.result, "-68")
    assert equal?(result.totals.positions, "-68")
  end

  defp costs_on(daily, date) do
    point =
      Enum.find(daily, &(Date.compare(&1.date, date) == :eq)) ||
        flunk("no walk point on #{date}")

    Performance.trade_costs_of(point)
  end

  # -- the edges of the read ------------------------------------------------------

  # User story (FR-41, ADR-0051 §3):
  # As a local portfolio maintainer,
  # I want money I move between my own cash accounts to contribute nothing,
  # so that shifting cash from one account to another never reads as a
  # position earning or losing money.
  #
  # Acceptance criteria (ADR-0051 §3):
  # - A transfer between two accounts inside the scope, in EUR or in a
  #   foreign currency, is no external flow and changes no position's
  #   contribution.
  # - Its two legs cancel in the base currency, so every remainder line and
  #   the money result stay at 0, and the identity still holds.
  test "a cash transfer between own accounts contributes nothing" do
    %{world: world, usd: usd} = steady_world()

    %{cash: second_eur} =
      add_depot(world.portfolio, cash_name: "Cash EUR 2", depot_name: "Depot EUR 2")

    %{cash: second_usd} =
      add_depot(world.portfolio,
        cash_currency: "USD",
        cash_name: "Cash USD 2",
        depot_name: "Depot USD 2"
      )

    {:ok, before} = Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    cash_transfer!(world, world.cash, second_eur, "300", ~D[2026-02-02])
    cash_transfer!(world, usd.cash, second_usd, "250", ~D[2026-03-02])

    {:ok, moved} = Contribution.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    assert moved.positions == before.positions
    for position <- moved.positions, do: assert(zero?(position.contribution))
    assert_remainder_zero(moved)
    assert zero?(moved.totals.positions)
    assert zero?(moved.totals.result)
  end

  # User story (FR-41, ADR-0051 §6):
  # As the operator's agent asking about a view that was deleted meanwhile,
  # I want the contribution read to answer that the view is not found,
  # so that a stale view id costs me one round trip and never a crash.
  #
  # Acceptance criteria:
  # - An unknown view narrowing a portfolio, and an unknown view across
  #   every portfolio, are {:error, :view_not_found}.
  test "an unknown view is a not-found in both forms" do
    %{world: world} = steady_world()

    assert {:error, :view_not_found} =
             Contribution.for_portfolio(world.portfolio.id, view: 9_999_999, today: @today)

    assert {:error, :view_not_found} = Contribution.for_view(9_999_999, today: @today)
  end

  # User story (FR-41, ADR-0051 §5):
  # As a local portfolio maintainer,
  # I want the walk behind the contribution table to end today unless told
  # otherwise, valued in EUR across portfolios,
  # so that the table and the performance badge beside it speak about the
  # same days.
  #
  # Acceptance criteria:
  # - Without :today, the portfolio's and the view's windowed walks end on
  #   the host's today, and the window of a period ending today ends there.
  # - Without :base_currency, the walk across portfolios is valued in EUR.
  test "without a today the windowed walks end on the host's today" do
    %{world: world} = steady_world()

    first_day = Clock.today()
    portfolio = Performance.contribution_analysis(world.portfolio.id, :unscoped, "ytd")
    everything = Performance.view_contribution_analysis(nil, :unscoped, "ytd")
    last_day = Clock.today()

    for analysis <- [portfolio, everything] do
      assert analysis.today in [first_day, last_day]
      assert analysis.contribution.window.end == analysis.today
      assert List.last(analysis.daily).date == analysis.today
      assert analysis.base_currency == "EUR"
    end
  end

  # User story (FR-59, ADR-0061 §4, Sprint 30 plan T1):
  # As the agent ranking positions by what they did for the operator,
  # I want each contribution row to say on how many window days the walk
  # valued it,
  # so that a position valued on no day of the window is told apart from
  # one that moved and came back, without guessing from its end values.
  #
  # Acceptance criteria:
  # - `valued_days` counts the window days on which the position was held
  #   and the walk gave it a value; `unvalued_days` the held days it
  #   counted zero, the baseline day included (#1472, ADR-0051's amendment
  #   of 2026-11-19); their sum is the held window days, plus the baseline
  #   day where it counted zero.
  # - A position delivered without a price and never quoted is valued on no
  #   day; one whose first quote arrives inside the window and that is sold
  #   before the window ends is valued on the days after the quote, though
  #   its start and end values are both 0.
  # - Across portfolios a day counts once, held in either.
  test "each row counts the window days the walk valued it" do
    world = base_world(name: "Valued World", cash_name: "Valued Cash", depot_name: "Valued Depot")
    other = base_world(name: "Valued Other", cash_name: "Other Cash", depot_name: "Other Depot")
    view = view_over!([world.depot, other.depot], [world.cash, other.cash])
    window = {:range, ~D[2026-06-01], ~D[2026-06-05]}
    today = ~D[2026-06-05]

    never = create_security!(name: "Unquoted Fund", ticker: "UQF")
    late = create_security!(name: "Late Quote Fund", ticker: "LQF")
    priced = create_security!(name: "Priced Fund", ticker: "PRF")

    deposit!(world, "1000", ~D[2026-05-20])
    deposit!(other, "1000", ~D[2026-05-20])
    delivery!(world, "inbound_delivery", never, "10", ~D[2026-05-20])
    delivery!(world, "inbound_delivery", late, "4", ~D[2026-05-20])
    WorldFixtures.buy!(world, priced, quantity: "2", price: "100", date: ~D[2026-05-20])
    WorldFixtures.buy!(other, priced, quantity: "1", price: "100", date: ~D[2026-05-20])
    WorldFixtures.put_quotes!(late, [{~D[2026-06-03], "30"}])
    WorldFixtures.put_quotes!(priced, [{~D[2026-06-01], "101"}])
    WorldFixtures.sell!(world, late, quantity: "4", price: "31", date: ~D[2026-06-05])

    {:ok, read} = Contribution.for_view(view.id, period: window, today: today)

    # Held 31 May (the baseline) to 5 June, never priced: six unvalued
    # days, none valued.
    assert %{unvalued_days: 6, valued_days: 0, start_value: start, end_value: finish} =
             row(read, never)

    assert zero?(start) and zero?(finish)

    # Held 31 May to 4 June (sold on the 5th), unpriced until the quote of
    # the 3rd: unvalued on the baseline, the 1st and the 2nd, valued on the
    # 3rd and 4th. Its start and end values are 0 all the same.
    assert %{unvalued_days: 3, valued_days: 2, held_at_end: false} = late_row = row(read, late)
    assert zero?(late_row.start_value) and zero?(late_row.end_value)

    # Held in both portfolios on every window day: each day counts once.
    assert %{unvalued_days: 0, valued_days: 5} = row(read, priced)

    {:ok, narrowed} = Contribution.for_portfolio(world.portfolio.id, period: window, today: today)
    assert %{unvalued_days: 6, valued_days: 0} = row(narrowed, never)
    assert %{unvalued_days: 0, valued_days: 5} = row(narrowed, priced)
  end

  # User story (#1472, ADR-0051 §10 as amended 2026-11-19):
  # As the operator and the agent reading which position made how much of a
  # period's result,
  # I want a position that counted zero at the start value's close named
  # like one that counted zero inside the window,
  # so that a position whose first price or first rate arrived on the
  # window's first day never reads its whole value as a clean gain.
  #
  # Acceptance criteria:
  # - A position held at the baseline day's close and valued at zero there
  #   counts that day in `unvalued_days`, with `unvalued_reason` `:no_price`
  #   or `:no_rate`; `valued_days` still counts window days only.
  # - Its figures stay as the walk counts them: start value 0, its whole
  #   end value as its contribution, in the sum (I1, I7).
  # - A position bought inside the window, and one valued at the baseline
  #   day's close, count no such day.
  # - The view read across portfolios and the portfolio read agree.
  #
  # Independent figures (Python decimal, 34 digits): 3 x 21 = 63; 53 x
  # (1 / 0.8) = 66.25; 2 x (11 - 10) = 2; 31 - 30 = 1; the positions 132.25;
  # the result (80 + 63 + 66.25 + 22 + 31) - (100 + 30) = 132.25.
  test "a position unvalued at the baseline day's close counts that day" do
    world = base_world(name: "Base World", cash_name: "Base Cash", depot_name: "Base Depot")
    view = view_over!([world.depot], [world.cash])
    window = {:range, ~D[2026-06-01], ~D[2026-06-05]}
    today = ~D[2026-06-05]

    priced_late = create_security!(name: "First Close Fund", ticker: "FCF")
    rated_late = create_security!(name: "First Rate Fund", ticker: "FRF", currency: "GBP")
    bought = create_security!(name: "Window Buy Fund", ticker: "WBF")
    steady = create_security!(name: "Steady Fund", ticker: "STF")

    deposit!(world, "100", ~D[2026-05-20])
    delivery!(world, "inbound_delivery", priced_late, "3", ~D[2026-05-20])
    delivery!(world, "inbound_delivery", rated_late, "1", ~D[2026-05-20], currency_code: "GBP")
    delivery!(world, "inbound_delivery", steady, "1", ~D[2026-05-20])

    # The first close on the window's first day; none on the baseline day.
    WorldFixtures.put_quotes!(priced_late, [{~D[2026-06-01], "20"}, {~D[2026-06-05], "21"}])
    # A close before the window, but the first EUR/GBP rate on its first day.
    WorldFixtures.put_quotes!(rated_late, [{~D[2026-05-25], "50"}, {~D[2026-06-05], "53"}])
    put_rate!("GBP", ~D[2026-06-01], "0.8")
    WorldFixtures.put_quotes!(bought, [{~D[2026-06-02], "10"}, {~D[2026-06-05], "11"}])
    WorldFixtures.buy!(world, bought, quantity: "2", price: "10", date: ~D[2026-06-02])
    WorldFixtures.put_quotes!(steady, [{~D[2026-05-29], "30"}, {~D[2026-06-05], "31"}])

    {:ok, read} = Contribution.for_view(view.id, period: window, today: today)
    {:ok, narrowed} = Contribution.for_portfolio(world.portfolio.id, period: window, today: today)

    for result <- [read, narrowed] do
      first_close = row(result, priced_late)
      assert first_close.held_at_start and zero?(first_close.start_value)
      assert equal?(first_close.contribution, "63")

      assert {first_close.unvalued_days, first_close.unvalued_reason, first_close.valued_days} ==
               {1, :no_price, 5}

      first_rate = row(result, rated_late)
      assert first_rate.held_at_start and zero?(first_rate.start_value)
      assert equal?(first_rate.contribution, "66.25")

      assert {first_rate.unvalued_days, first_rate.unvalued_reason, first_rate.valued_days} ==
               {1, :no_rate, 5}

      window_buy = row(result, bought)
      refute window_buy.held_at_start
      assert equal?(window_buy.contribution, "2")
      assert {window_buy.unvalued_days, window_buy.unvalued_reason} == {0, nil}

      valued = row(result, steady)
      assert equal?(valued.start_value, "30") and equal?(valued.contribution, "1")
      assert {valued.unvalued_days, valued.unvalued_reason, valued.valued_days} == {0, nil, 5}

      assert equal?(result.totals.positions, "132.25")
      assert equal?(result.totals.result, "132.25")
      assert_remainder_zero(result)
    end
  end
end
