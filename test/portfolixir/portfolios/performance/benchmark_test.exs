defmodule Portfolixir.Portfolios.Performance.BenchmarkTest do
  # Sprint 11 Lane B (D-1 = ADR-0046): the benchmark comparison engine — a
  # benchmark is a price series the portfolio's own flows are replayed into.
  # Risk-tier (ADR-0036): the three identities named in ADR-0046's
  # consequences are the first tests, and every money figure below is an
  # exact Decimal derived by hand in the comments.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.StoredRows, only: [store_close!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 4,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3,
      split!: 3,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Portfolios.Costs
  alias Portfolixir.Portfolios.Performance.Benchmark

  defp d(value), do: Decimal.new(value)

  defp benchmark_security!(opts) do
    security = create_security!(opts)
    {:ok, flagged} = Catalog.update_security(Actor.owner_ui(), security, %{is_benchmark: true})
    flagged
  end

  # A portfolio with `amount` deposited on 2026-01-01.
  defp funded!(name, amount \\ "1000") do
    world = base_world(name: name, cash_name: "#{name} Cash", depot_name: "#{name} Depot")
    deposit!(world, amount, ~D[2026-01-01])
    world
  end

  defp compare!(world, benchmark, opts) do
    {:ok, cmp} = Benchmark.for_portfolio(world.portfolio.id, benchmark, opts)
    cmp
  end

  defp window(start_date, end_date, rebase_day),
    do: %{start_date: start_date, end_date: end_date, rebase_day: rebase_day}

  # User story (#572, ADR-0046 identity 1):
  # As a local portfolio maintainer asking whether the effort was worth it,
  # I want my own flows replayed into a 0 % baseline to end at exactly the
  # net invested capital of ADR-0034,
  # so that the delta against a savings account is the money the investing
  # itself made.
  #
  # Acceptance criteria:
  # - benchmark_end_value equals invested_capital exactly.
  # - end_value_delta is the real end value minus that; the bought-once
  #   return of a 0 % rate is 0 and its IRR is 0.
  # - The comparison carries the window, the freshness pair and the basis.
  # - The view scope compares the cross-portfolio walk under the same rules.
  test "a 0 % fixed-rate savings plan ends at exactly the net invested capital" do
    world = funded!("Identity One")
    security = create_security!(name: "World ETF", ticker: "WLD")

    put_quotes!(security, [
      {~D[2026-01-01], "100"},
      {~D[2026-01-10], "110"},
      {~D[2026-01-20], "120"}
    ])

    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-01])
    deposit!(world, "500", ~D[2026-01-10])

    cmp = compare!(world, {:rate, d("0")}, today: ~D[2026-01-21])

    # Invested capital: 0 opening value + 1000 + 500 = 1500. The real end
    # value is 10 x 120 + 500 cash = 1700, so the delta is 200.
    assert cmp.period == "max"
    assert cmp.portfolio_id == world.portfolio.id
    assert cmp.base_currency == "EUR"

    assert cmp.window == window(~D[2026-01-01], ~D[2026-01-21], ~D[2026-01-01])

    assert cmp.requested_window == %{start_date: ~D[2026-01-01], end_date: ~D[2026-01-21]}
    assert cmp.excluded_flows == []
    assert_decimal(cmp.savings_plan.invested_capital, "1500")
    assert_decimal(cmp.savings_plan.benchmark_end_value, "1500")
    assert_decimal(cmp.savings_plan.portfolio_end_value, "1700")
    assert_decimal(cmp.savings_plan.end_value_delta, "200")
    assert_decimal(cmp.bought_once.benchmark_return, "0")
    assert_decimal(cmp.savings_plan.benchmark_irr, "0")
    assert %Decimal{} = cmp.savings_plan.portfolio_irr
    assert %{kind: :rate, annual_rate: rate} = cmp.benchmark
    assert_decimal(rate, "0")
    assert %DateTime{} = cmp.as_of
    assert cmp.stale == false
    assert cmp.computation_basis.window == cmp.window
    assert cmp.computation_basis.frictionless == true

    {:ok, total} = Benchmark.for_view(nil, {:rate, d("0")}, today: ~D[2026-01-21])

    assert {total.portfolio_id, total.view_id, total.base_currency} == {nil, nil, "EUR"}
    assert_decimal(total.savings_plan.invested_capital, "1500")
    assert_decimal(total.savings_plan.benchmark_end_value, "1500")
    assert_decimal(total.savings_plan.end_value_delta, "200")
  end

  # User story (ADR-0046 section 3):
  # As the operator who keeps a strategy in a view of one portfolio,
  # I want the savings plan fed with the view's deposits alone,
  # so that "was it worth it" is answered for the strategy, not for the
  # household.
  #
  # Acceptance criteria:
  # - 1000 paid into the view's account and 500 into another one of the same
  #   portfolio: the plan invests 1000 with the view and 1500 without it.
  test "a portfolio compared under a view leaves the other accounts' deposits out" do
    world = funded!("Scoped")
    outside = add_depot(world.portfolio, cash_name: "Outside", depot_name: "Outside Depot")
    deposit!(%{world | cash: outside.cash}, "500", ~D[2026-01-05])

    strategy = bucket!("Strategy")
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), world.cash, [strategy.id])
    view = view!("Strategy", [strategy])

    for {name, scope, figure} <- [
          {"the view", [view: view.id], "1000"},
          {"the portfolio", [], "1500"}
        ] do
      plan = compare!(world, {:rate, d("0")}, [today: ~D[2026-01-21]] ++ scope).savings_plan

      assert {name, digits(plan.invested_capital), digits(plan.benchmark_end_value),
              digits(plan.portfolio_end_value)} == {name, figure, figure, figure}
    end
  end

  # User story (#572, ADR-0046 identity 2):
  # As a local portfolio maintainer whose benchmark is the very ETF I hold,
  # I want the savings-plan replay to reproduce my own end value,
  # so that a zero delta and equal IRRs prove the replay books my flows the
  # way the walk does.
  #
  # Acceptance criteria:
  # - The same flows at the same prices give the same units, so the end-value
  #   delta is exactly 0 and the two IRRs are equal.
  test "a benchmark that is the portfolio's single holding with the same flows yields a zero delta and equal IRRs" do
    world = funded!("Identity Two")
    bench = benchmark_security!(name: "Bench ETF", ticker: "BNCH")

    put_quotes!(bench, [
      {~D[2026-01-01], "100"},
      {~D[2026-01-05], "104"},
      {~D[2026-01-10], "110"},
      {~D[2026-01-15], "99"},
      {~D[2026-01-20], "120"}
    ])

    buy!(world, bench, quantity: "10", price: "100", date: ~D[2026-01-01])
    deposit!(world, "550", ~D[2026-01-10])
    buy!(world, bench, quantity: "5", price: "110", date: ~D[2026-01-10])
    sell!(world, bench, quantity: "3", price: "99", date: ~D[2026-01-15])
    book_cash!(world, "removal", "297", ~D[2026-01-15])

    cmp = compare!(world, {:security, bench}, today: ~D[2026-01-21])

    # Units: 1000/100 + 550/110 - 297/99 = 10 + 5 - 3 = 12, the depot's own
    # count; end value 12 x 120 = 1440 on both sides, cash is 0 throughout.
    assert_decimal(cmp.savings_plan.benchmark_units, "12")
    assert_decimal(cmp.savings_plan.benchmark_end_value, "1440")
    assert_decimal(cmp.savings_plan.portfolio_end_value, "1440")
    assert_decimal(cmp.savings_plan.end_value_delta, "0")
    assert %Decimal{} = cmp.savings_plan.portfolio_irr
    assert Decimal.equal?(cmp.savings_plan.portfolio_irr, cmp.savings_plan.benchmark_irr)
    # Bought once: 120/100 - 1.
    assert_decimal(cmp.bought_once.benchmark_return, "0.2")

    assert %{kind: :security, security_id: id, name: "Bench ETF", currency_code: "EUR"} =
             cmp.benchmark

    assert id == bench.id
  end

  # User story (#572, ADR-0046 identity 3):
  # As a local portfolio maintainer comparing against an index whose history
  # starts after my first bookings,
  # I want the flows before the benchmark's first quote excluded and named,
  # so that the comparison states the window it actually covers instead of
  # pricing those flows at a quote that did not exist.
  #
  # Acceptance criteria:
  # - The covered window opens the day after the first quote; the portfolio
  #   figures are re-chained over it, the earlier flows are listed.
  # - The computation basis names the window, the reference and the
  #   exclusion rule.
  # - A flow dated on the rebase day is invested at that day's close, so it is
  #   not listed (a finding of the closing act's risk-tier pass).
  test "a flow dated before the benchmark's first quote is excluded and named, and the window it covers is stated" do
    world = funded!("Identity Three")
    held = create_security!(name: "World ETF", ticker: "WLD")
    put_quotes!(held, [{~D[2026-01-01], "100"}, {~D[2026-01-20], "120"}])
    bench = benchmark_security!(name: "Late Bench", ticker: "LATE")
    put_quotes!(bench, [{~D[2026-01-10], "50"}, {~D[2026-01-20], "55"}])

    buy!(world, held, quantity: "10", price: "100", date: ~D[2026-01-01])
    deposit!(world, "200", ~D[2026-01-05])
    deposit!(world, "300", ~D[2026-01-12])

    cmp = compare!(world, {:security, bench}, today: ~D[2026-01-21])

    assert cmp.requested_window == %{start_date: ~D[2026-01-01], end_date: ~D[2026-01-21]}

    assert cmp.window == window(~D[2026-01-11], ~D[2026-01-21], ~D[2026-01-10])

    assert [%{date: ~D[2026-01-01], flow: f1}, %{date: ~D[2026-01-05], flow: f2}] =
             cmp.excluded_flows

    assert_decimal(f1, "1000")
    assert_decimal(f2, "200")

    # The covered window opens on V(01-10) = 10 x 100 + 200 = 1200, struck at
    # the benchmark's 50; the 300 of 01-12 buys at 50 too: 24 + 6 = 30 units,
    # 30 x 55 = 1650 at the end against the real 10 x 120 + 500 = 1700.
    assert_decimal(cmp.savings_plan.invested_capital, "1500")
    assert_decimal(cmp.savings_plan.benchmark_units, "30")
    assert_decimal(cmp.savings_plan.benchmark_end_value, "1650")
    assert_decimal(cmp.savings_plan.end_value_delta, "50")
    assert_decimal(cmp.bought_once.benchmark_return, "0.1")
    # Portfolio TTWROR over the covered window: 01-12 is 1500/(1200+300) - 1
    # = 0, 01-20 is 1700/1500 - 1 = 2/15.
    assert Decimal.equal?(Decimal.round(cmp.bought_once.portfolio_ttwror, 6), d("0.133333"))
    assert hd(cmp.bought_once.series).date == ~D[2026-01-11]

    assert cmp.computation_basis.window == cmp.window
    # E25 S7, F75: the basis names the benchmark by id and currency only.
    assert cmp.computation_basis.reference == "security #{bench.id} (#{bench.currency_code})"
    refute cmp.computation_basis.input_series =~ "Late Bench"
    assert cmp.computation_basis.gaps =~ "excluded"
    assert cmp.computation_basis.assumptions =~ "frictionless"
    assert cmp.computation_basis.assumptions =~ "float"
    assert cmp.computation_basis.gaps =~ "excluded_flows"
    assert cmp.computation_basis.gaps =~ "rate path"
    assert cmp.computation_basis.gaps =~ "opening value"
    assert cmp.computation_basis.gaps =~ "rebase_day"

    # 400 more on the rebase day itself: V(01-10) = 1000 + 200 + 400 = 1600
    # at 50 is 32 units, + 300/50 = 6: 38 units, 38 x 55 = 2090 against the
    # real 10 x 120 + 900 = 2100.
    deposit!(world, "400", ~D[2026-01-10])
    on_the_day = compare!(world, {:security, bench}, today: ~D[2026-01-21])

    assert on_the_day.window == cmp.window
    assert on_the_day.excluded_flows == cmp.excluded_flows
    assert_decimal(on_the_day.savings_plan.benchmark_units, "38")
    assert_decimal(on_the_day.savings_plan.end_value_delta, "10")
  end

  # User story (#572, ADR-0046 §1 "compounding daily from a base of 1"):
  # As a local portfolio maintainer typing the rate my savings account pays,
  # I want 2 % to mean 2 % after one year,
  # so that the baseline is the account I could have used.
  #
  # Acceptance criteria:
  # - The rate is an effective annual rate compounded daily on Act/365: a
  #   deposit held 365 days grows by exactly the rate.
  # - The rate series has a point on every day of the window.
  # - A window that opens with money starts at the close of the day before it, so
  #   a calendar year is 365 days of interest.
  test "a fixed rate compounds daily to its effective annual rate over 365 days" do
    world = base_world(name: "Two Percent")
    deposit!(world, "1000", ~D[2025-01-01])

    cmp = compare!(world, {:rate, d("0.02")}, today: ~D[2026-01-01])

    assert cmp.window == window(~D[2025-01-01], ~D[2026-01-01], ~D[2025-01-01])

    assert_decimal(cmp.savings_plan.benchmark_units, "1000")
    # The period money-weighted pair rides along (ADR-0034 §2): over 365
    # days the period rate is the annual rate.
    assert Decimal.equal?(Decimal.round(cmp.savings_plan.benchmark_mwr, 4), d("0.02"))
    assert %Decimal{} = cmp.savings_plan.portfolio_mwr
    assert Decimal.equal?(Decimal.round(cmp.savings_plan.benchmark_end_value, 6), d("1020"))
    assert Decimal.equal?(Decimal.round(cmp.savings_plan.end_value_delta, 6), d("-20"))
    assert Decimal.equal?(Decimal.round(cmp.bought_once.benchmark_return, 8), d("0.02"))
    assert Decimal.equal?(Decimal.round(cmp.savings_plan.benchmark_irr, 5), d("0.02"))
    assert length(cmp.bought_once.series) == 366
    assert Decimal.equal?(hd(cmp.bought_once.series).cumulative_return, d("0"))

    opened = base_world(name: "Ten Percent")
    deposit!(opened, "1000", ~D[2025-12-01])

    year = compare!(opened, {:rate, d("0.1")}, today: ~D[2026-12-31], period: {:year, 2026})

    assert year.window == window(~D[2026-01-01], ~D[2026-12-31], ~D[2025-12-31])
    assert Decimal.equal?(Decimal.round(year.bought_once.benchmark_return, 8), d("0.1"))
    assert Decimal.equal?(Decimal.round(year.savings_plan.benchmark_end_value, 6), d("1100"))
  end

  # User story (ADR-0046; #563):
  # As the operator comparing a part of the history,
  # I want the benchmark struck at the close before the window, as the TTWROR
  # chain's start value is that close,
  # so that both sides cover the same days.
  #
  # Acceptance criteria:
  # - A calendar-year period, the one the API's ?year= resolves to, reads as
  #   the range it spans.
  test "a bounded window rebases the benchmark at the close before it" do
    world = funded!("Bounded")
    bench = benchmark_security!(name: "Bench ETF", ticker: "BNCH")

    put_quotes!(bench, [
      {~D[2026-01-01], "100"},
      {~D[2026-01-10], "110"},
      {~D[2026-01-20], "121"}
    ])

    buy!(world, bench, quantity: "10", price: "100", date: ~D[2026-01-01])

    for {period, window, return} <- [
          # Opening value V(01-10) = 1100 at the benchmark's 110: 10 units,
          # 1210 at the end on both sides; 121/110 - 1 bought once, as is the
          # chain 1210/1100 - 1.
          {{:range, ~D[2026-01-11], ~D[2026-01-21]},
           window(~D[2026-01-11], ~D[2026-01-21], ~D[2026-01-10]), "0.1"},
          # The first day has no close before it: struck at its own.
          {{:range, ~D[2026-01-01], ~D[2026-01-21]},
           window(~D[2026-01-01], ~D[2026-01-21], ~D[2026-01-01]), "0.21"},
          {{:year, 2026}, window(~D[2026-01-01], ~D[2026-01-21], ~D[2026-01-01]), "0.21"}
        ] do
      cmp = compare!(world, {:security, bench}, today: ~D[2026-01-21], period: period)

      assert {cmp.period, cmp.window} == {period, window}

      assert %{
               units: digits(cmp.savings_plan.benchmark_units),
               delta: digits(cmp.savings_plan.end_value_delta),
               benchmark: digits(cmp.bought_once.benchmark_return),
               portfolio: digits(cmp.bought_once.portfolio_ttwror)
             } == %{units: "10", delta: "0", benchmark: return, portfolio: return},
             inspect(period)

      assert [%{date: first_day, cumulative_return: first} | _] = cmp.bought_once.series
      assert {first_day, digits(first)} == {window.start_date, "0"}
    end
  end

  # User story (ADR-0046):
  # As a EUR investor comparing against an index quoted in another currency,
  # I want it read as a price series in my base currency at each day's stored
  # rate,
  # so that the move of the currency is part of what I would have earned.
  #
  # Acceptance criteria:
  # - A pence quote follows the walk's own rule, GBX is GBP / 100, and a rate
  #   stored before the window carries into it like a close does.
  # - A day without a close reads the most recent one before it.
  # - A day without a stored rate is a day without a price: the window opens
  #   after the first rate, and the earlier flow enters through the opening
  #   value, named.
  test "a benchmark in another currency is priced in the base currency" do
    for {name, currency, closes, {hub_currency, rates}, read} <- [
          # 100 CAD is 100 EUR at 1.0 and 80 EUR at 1.25: 1000 buys 10 units,
          # 800 at the end against 1000 in cash.
          {"a rate that moves", "CAD", {"100", "100"},
           {"CAD", [{~D[2026-01-01], "1.0"}, {~D[2026-01-11], "1.25"}]},
           %{
             window: window(~D[2026-01-01], ~D[2026-01-11], ~D[2026-01-01]),
             excluded: [],
             units: "10",
             end_value: "800",
             delta: "200",
             return: "-0.2"
           }},
          # 1 EUR = 0.8 GBP = 80 GBX: 1000 GBX is 12.5 EUR and 1200 GBX is 15
          # EUR. 1000 EUR at 12.5 is 80 units; 80 x 15 = 1200.
          {"pence at a rate from before", "GBX", {"1000", "1200"},
           {"GBP", [{~D[2025-12-20], "0.8"}]},
           %{
             window: window(~D[2026-01-01], ~D[2026-01-11], ~D[2026-01-01]),
             excluded: [],
             units: "80",
             end_value: "1200",
             delta: "-200",
             return: "0.2"
           }},
          # V(01-06) = 1000 at 100 USD = 100 EUR: 10 units; 100 USD is 80 EUR
          # at 1.25.
          {"no rate before the sixth", "USD", {"100", "100"},
           {"USD", [{~D[2026-01-06], "1.0"}, {~D[2026-01-11], "1.25"}]},
           %{
             window: window(~D[2026-01-07], ~D[2026-01-11], ~D[2026-01-06]),
             excluded: [{~D[2026-01-01], "1000"}],
             units: "10",
             end_value: "800",
             delta: "200",
             return: "-0.2"
           }}
        ] do
      {first_close, last_close} = closes
      for {date, rate} <- rates, do: put_rate!(hub_currency, date, rate)
      bench = benchmark_security!(name: name, ticker: nil, currency: currency)
      put_quotes!(bench, [{~D[2026-01-01], first_close}, {~D[2026-01-11], last_close}])

      cmp = compare!(funded!(name), {:security, bench}, today: ~D[2026-01-11])

      assert %{
               window: cmp.window,
               excluded: Enum.map(cmp.excluded_flows, &{&1.date, digits(&1.flow)}),
               units: digits(cmp.savings_plan.benchmark_units),
               end_value: digits(cmp.savings_plan.benchmark_end_value),
               delta: digits(cmp.savings_plan.end_value_delta),
               return: digits(cmp.bought_once.benchmark_return)
             } == read,
             name
    end
  end

  # User story (ADR-0028 section 2, "every read of stored closes"):
  # As the operator comparing against a security that split,
  # I want its closes from before the split read in the units after it,
  # so that a booked split is no loss of the index.
  #
  # Acceptance criteria:
  # - It is none when the close from before it lies in the window, nor when
  #   the window opens after that close and takes it as its start value.
  test "a split of the benchmark is no move of it" do
    world = funded!("Split")
    bench = benchmark_security!(name: "Split ETF", ticker: "SPLT")
    put_quotes!(bench, [{~D[2026-01-01], "200"}, {~D[2026-01-10], "100"}])
    buy!(world, bench, quantity: "5", price: "200", date: ~D[2026-01-01])
    split!(bench, ~D[2026-01-10], {2, 1})

    cmp = compare!(world, {:security, bench}, today: ~D[2026-01-11])

    # 200 for one unit is 100 for each of two: 1000 buys 10, worth 100 each at
    # the end, as the depot's 5 units became 10.
    assert_decimal(cmp.bought_once.benchmark_return, "0")
    assert_decimal(cmp.savings_plan.benchmark_units, "10")
    assert_decimal(cmp.savings_plan.benchmark_end_value, "1000")
    assert_decimal(cmp.savings_plan.end_value_delta, "0")

    later = {:range, ~D[2026-01-05], ~D[2026-01-11]}
    cmp = compare!(world, {:security, bench}, period: later, today: ~D[2026-01-11])

    assert cmp.window == window(~D[2026-01-05], ~D[2026-01-11], ~D[2026-01-04])
    assert_decimal(cmp.bought_once.benchmark_return, "0")
    assert_decimal(cmp.savings_plan.end_value_delta, "0")
  end

  test "days without a benchmark close carry the most recent close forward" do
    bench = benchmark_security!(name: "Gappy", ticker: "GAP")
    put_quotes!(bench, [{~D[2026-01-01], "100"}, {~D[2026-01-05], "110"}])

    cmp = compare!(funded!("Carried"), {:security, bench}, today: ~D[2026-01-07])

    assert Enum.map(cmp.bought_once.series, &{&1.date, digits(&1.cumulative_return)}) == [
             {~D[2026-01-01], "0"},
             {~D[2026-01-02], "0"},
             {~D[2026-01-03], "0"},
             {~D[2026-01-04], "0"},
             {~D[2026-01-05], "0.1"},
             {~D[2026-01-06], "0.1"},
             {~D[2026-01-07], "0.1"}
           ]
  end

  # User story:
  # As the operator comparing the first days of a year with an index,
  # I want both MWRs to read what those days made,
  # so that the pair a short window shows never has a dash on one side.
  #
  # Acceptance criteria (ADR-0034 §2, ADR-0046):
  # - Year to date on 2 January, the holding at -10 % and the benchmark at
  #   +2.5 %: the pair reads -0.1 and 0.025, whatever a year of such days
  #   would come to.
  test "the MWR pair of a one-day window reads the two moves" do
    world = base_world(name: "First Days")
    held = create_security!(name: "Held", ticker: "HLD")
    bench = benchmark_security!(name: "Index", ticker: "IDX")

    deposit!(world, "1000", ~D[2025-12-01])
    buy!(world, held, quantity: "10", price: "100", date: ~D[2025-12-01])
    put_quotes!(held, [{~D[2025-12-01], "100"}, {~D[2026-01-02], "90"}])
    put_quotes!(bench, [{~D[2025-12-01], "200"}, {~D[2026-01-02], "205"}])

    cmp = compare!(world, {:security, bench}, period: "ytd", today: ~D[2026-01-02])

    assert cmp.savings_plan.portfolio_mwr == d("-0.100000")
    assert cmp.savings_plan.benchmark_mwr == d("0.025000")
    assert is_nil(cmp.savings_plan.portfolio_mwr_reason)
    assert is_nil(cmp.savings_plan.benchmark_mwr_reason)
  end

  # User story (#1670, ADR-0034, amendment of 2026-12-24):
  # As the operator comparing a year to date in which my money was there for
  # three days,
  # I want no MWR on either side of the pair, and why,
  # so that no benchmark reads the return of a year from three days.
  #
  # Acceptance criteria:
  # - Paid out before the year began and back on 19 June, up 1 % on the 22nd
  #   beside a benchmark at +2.5 %: both MWRs are nil for days_without_money.
  # - The end values, their delta and both irr are stated as before, and
  #   computation_basis.gaps names the case and whose money it asks.
  test "the MWR pair of a window with days without money has no figure on either side" do
    world = base_world(name: "Late Money")
    held = create_security!(name: "Late", ticker: "LTE")
    bench = benchmark_security!(name: "Index", ticker: "IDX")

    deposit!(world, "500", ~D[2025-12-01])
    book_cash!(world, "removal", "500", ~D[2025-12-02])
    deposit!(world, "1000", ~D[2026-06-19])
    buy!(world, held, quantity: "10", price: "100", date: ~D[2026-06-19])
    put_quotes!(held, [{~D[2026-06-19], "100"}, {~D[2026-06-22], "101"}])
    put_quotes!(bench, [{~D[2025-12-01], "200"}, {~D[2026-06-22], "205"}])

    cmp = compare!(world, {:security, bench}, period: "ytd", today: ~D[2026-06-22])

    plan = cmp.savings_plan
    assert {plan.portfolio_mwr, plan.benchmark_mwr} == {nil, nil}

    assert {plan.portfolio_mwr_reason, plan.benchmark_mwr_reason} ==
             {:days_without_money, :days_without_money}

    assert cmp.computation_basis.gaps =~
             "days_without_money where the window is under a year and held no money on more " <>
               "than one in twenty of the days before its last"

    assert_decimal(plan.end_value_delta, "-15")
    assert plan.portfolio_irr == d("2.355576")
    assert %Decimal{} = plan.benchmark_irr

    assert cmp.computation_basis.gaps =~
             "each side by the money it held at the end of a day, and benchmark_mwr also " <>
               "where portfolio_mwr is null for days_without_money"
  end

  # User story (ADR-0034, amendment of 2026-12-24; ADR-0046):
  # As the operator whose portfolio lost everything beside a savings account
  # that did not,
  # I want the account's own MWR,
  # so that my loss is not read as days on which the account held no money.
  #
  # Acceptance criteria:
  # - 1000 in on 1 January, all of it gone on the 4th in a fee, or in a
  #   holding sold at 0; 90 days at 2 % a year: the plan reads 0.4895 % and
  #   no reason, the portfolio its own case, no_sign_change.
  # - Paid out instead, up from 1000 to 1200: the plan owes the 199 it never
  #   made, so neither side has an MWR, and both say days_without_money.
  # - Down from 1000 to 800 and paid out: the plan holds the 200 it is ahead
  #   by, which is no 90 days' money either; the pair has none.
  test "the plan's MWR is judged by the money the plan held" do
    rate = {:rate, d("0.02")}

    rows = [
      {"a fee", nil, {nil, :no_sign_change}, {d("0.004895"), nil}},
      {"a sale at 0", "0", {nil, :no_sign_change}, {d("0.004895"), nil}},
      {"a gain paid out", "120", {nil, :days_without_money}, {nil, :days_without_money}},
      {"a loss paid out", "80", {nil, :days_without_money}, {nil, :days_without_money}}
    ]

    outcomes =
      for {name, sold_at, _portfolio, _plan} <- rows do
        world = funded!(name)
        spend!(world, sold_at)
        plan = compare!(world, rate, today: ~D[2026-04-01]).savings_plan

        {name, sold_at, {plan.portfolio_mwr, plan.portfolio_mwr_reason},
         {plan.benchmark_mwr, plan.benchmark_mwr_reason}}
      end

    assert outcomes == rows
  end

  # The 1000 is gone in a fee, or buys ten shares sold at `price` three days
  # later and paid out.
  defp spend!(world, nil), do: book_cash!(world, "fee", "1000", ~D[2026-01-04])

  defp spend!(world, price) do
    held = create_security!(name: "Held at #{price}", ticker: "H#{price}")
    buy!(world, held, quantity: "10", price: "100", date: ~D[2026-01-01])
    sell!(world, held, quantity: "10", price: price, date: ~D[2026-01-04])
    unless price == "0", do: book_cash!(world, "removal", "#{price}0", ~D[2026-01-04])
  end

  # User story (#1710; ADR-0034, amendment of 2026-12-25):
  # As the operator comparing a period that opens with an overdraft,
  # I want the debt among the flows of both sides,
  # so that a plan that earns nothing reads 0 %, and my own rate stands beside it.
  #
  # Acceptance criteria:
  # - 900 owed at the open, then 1,792.20, 538.70 and 810.00 paid in: at 0 % the
  #   plan ends at the 2,240.90 put in and reads 0 %. The portfolio, 421.02 up,
  #   reads the rate of the same flows.
  test "a period that opens below zero reads the debt on both sides" do
    world = base_world(name: "Overdrawn", cash_name: "Cash", depot_name: "Depot")

    for {type, amount, date} <- [
          {"removal", "900", ~D[2026-03-01]},
          {"deposit", "1792.20", ~D[2026-03-02]},
          {"deposit", "538.70", ~D[2026-03-04]},
          {"deposit", "810", ~D[2026-03-05]},
          {"interest", "421.02", ~D[2026-03-05]}
        ],
        do: book_cash!(world, type, amount, date)

    period = {:range, ~D[2026-03-02], ~D[2026-03-05]}
    cmp = compare!(world, {:rate, d("0")}, today: ~D[2026-03-05], period: period)
    plan = cmp.savings_plan
    assert cmp.computation_basis.gaps =~ "A window that opens below zero reads so at any length"

    assert {digits(plan.portfolio_mwr), digits(plan.benchmark_mwr), digits(plan.invested_capital),
            digits(plan.benchmark_end_value), digits(plan.portfolio_end_value)} ==
             {"0.400195", "0", "2240.9", "2240.9", "2661.92"}
  end

  # User story (#572, ADR-0046):
  # As the operator comparing where there is nothing to compare,
  # I want an empty comparison that names what it left out,
  # so that no figure stands on days the portfolio or the benchmark never had.
  #
  # Acceptance criteria:
  # - Without a booking, and without a close of the benchmark in the window, the
  #   window it covers has no first day, and no benchmark figure is given.
  # - Every flow the benchmark has no close for is named with its date.
  test "a portfolio with nothing to walk yields an empty comparison, never an inverted one" do
    world = base_world(name: "Nothing Walked")

    cmp = compare!(world, {:rate, d("0.02")}, today: ~D[2026-01-21])

    assert cmp.window == %{start_date: nil, end_date: ~D[2026-01-21], rebase_day: nil}
    assert cmp.bought_once.series == []
    assert is_nil(cmp.bought_once.benchmark_return)
    assert is_nil(cmp.savings_plan.benchmark_end_value)
    assert is_nil(cmp.savings_plan.end_value_delta)
    assert no_mwr_pair(cmp)
    assert cmp.excluded_flows == []
  end

  test "a benchmark without a quote in the window covers nothing and names every flow" do
    world = funded!("No Quote")
    deposit!(world, "500", ~D[2026-01-10])
    bench = benchmark_security!(name: "Silent", ticker: "SIL")

    cmp = compare!(world, {:security, bench}, today: ~D[2026-01-21])

    assert cmp.requested_window == %{start_date: ~D[2026-01-01], end_date: ~D[2026-01-21]}
    assert cmp.window == %{start_date: nil, end_date: ~D[2026-01-21], rebase_day: nil}
    assert [%{date: ~D[2026-01-01]}, %{date: ~D[2026-01-10]}] = cmp.excluded_flows
    assert is_nil(cmp.savings_plan.end_value_delta)
    assert is_nil(cmp.bought_once.benchmark_return)
    assert cmp.bought_once.series == []
    assert no_mwr_pair(cmp)
  end

  # A comparison that covers no day has no pair and says why (ADR-0034,
  # amendment of 2026-12-24: a missing MWR never stands without its reason).
  defp no_mwr_pair(%{savings_plan: plan, computation_basis: basis}) do
    assert {plan.portfolio_mwr, plan.benchmark_mwr} == {nil, nil}

    assert {plan.portfolio_mwr_reason, plan.benchmark_mwr_reason} ==
             {:too_few_cashflows, :too_few_cashflows}

    assert basis.gaps =~
             "A comparison that covers no day (window.start_date null) names too_few_cashflows"
  end

  # User story (#1473; ADR-0051's amendment of 2026-11-21, "one rule for every
  # price read"):
  # As the agent reading a comparison across a close of 0 a release before the
  # plausibility bounds stored,
  # I want that close treated as no price, on the day the series is seeded
  # from and inside the window alike,
  # so that the positive close before it carries and no figure moves.
  test "a stored close that is not positive moves no figure of the comparison" do
    for {name, closes, zeros, window, excluded} <- [
          # 1000 on 01-01 and 500 on 01-08, both at 50: 30 units.
          {"before the window", [{~D[2025-12-28], "50"}, {~D[2026-01-10], "55"}],
           [~D[2025-12-30]], window(~D[2026-01-01], ~D[2026-01-11], ~D[2026-01-01]), []},
          # The first real close is 01-05: the window opens the day after and
          # the 01-01 flow is named. The 0 on 01-08 carries 50 forward, so
          # the 500 buys 10 units beside the opening value's 20.
          {"inside it", [{~D[2026-01-05], "50"}, {~D[2026-01-10], "55"}],
           [~D[2026-01-01], ~D[2026-01-08]],
           window(~D[2026-01-06], ~D[2026-01-11], ~D[2026-01-05]), [~D[2026-01-01]]}
        ] do
      world = funded!("Zero #{name}")
      deposit!(world, "500", ~D[2026-01-08])
      bench = benchmark_security!(name: "Zero #{name}", ticker: nil)
      put_quotes!(bench, closes)

      read = fn ->
        world |> compare!({:security, bench}, today: ~D[2026-01-11]) |> Map.delete(:as_of)
      end

      without = read.()
      assert {name, without.window} == {name, window}
      assert {name, Enum.map(without.excluded_flows, & &1.date)} == {name, excluded}
      assert_decimal(without.savings_plan.benchmark_units, "30")
      assert_decimal(without.savings_plan.benchmark_end_value, "1650")
      assert without.computation_basis.gaps =~ "(a stored close of 0 or below is not a price)"

      for date <- zeros, do: store_close!(bench, date, "0")
      assert read.() == without, name
    end
  end

  # User story (ADR-0034 §2, ADR-0046):
  # As an Elixir caller of the engine, which its API parser and the page's
  # plug stand before,
  # I want a benchmark it cannot price refused by one bound,
  # so that a rate a hair above -100 % or beyond what a float holds never
  # crashes the arithmetic.
  #
  # Acceptance criteria:
  # - A rate from -99.9999 % to 1000 % is taken, the bounds included.
  # - A term that is neither a rate nor a security is refused, and so is an
  #   unknown period.
  test "the engine refuses what it cannot price" do
    world = funded!("Refusals")

    for {benchmark, period, answer} <- [
          {{:rate, d("-0.999999")}, "max", :ok},
          {{:rate, d("0")}, "max", :ok},
          {{:rate, d("0.02")}, "max", :ok},
          {{:rate, d("10")}, "max", :ok},
          {{:rate, d("-1")}, "max", :invalid_benchmark},
          {{:rate, d("-0.9999995")}, "max", :invalid_benchmark},
          {{:rate, d("-0.99999999999999999999")}, "max", :invalid_benchmark},
          {{:rate, d("10.000001")}, "max", :invalid_benchmark},
          {{:rate, d("1e100")}, "max", :invalid_benchmark},
          {{:rate, d("1e309")}, "max", :invalid_benchmark},
          {{:rate, "0.02"}, "max", :invalid_benchmark},
          {{:rate, 0.02}, "max", :invalid_benchmark},
          {{:security, nil}, "max", :invalid_benchmark},
          {:bogus, "max", :invalid_benchmark},
          {{:rate, d("0")}, "bogus", :invalid_period}
        ] do
      read =
        case Benchmark.for_portfolio(world.portfolio.id, benchmark,
               today: ~D[2026-01-21],
               period: period
             ) do
          {:ok, _cmp} -> :ok
          {:error, reason} -> reason
        end

      assert {benchmark, period, read} == {benchmark, period, answer}

      with {{:rate, rate}, "max"} <- {benchmark, period},
           do: assert({rate, Benchmark.valid_rate?(rate)} == {rate, answer == :ok})
    end
  end

  # User story (E25 S4, F06; #1356):
  # As the agent comparing against a fixed rate,
  # I want a rate the engine cannot hold exactly refused, and any other known by
  # one short spelling,
  # so that no read prints a rate of thousands of characters, or one it did not
  # compute with.
  #
  # Acceptance criteria:
  # - A rate has at most 15 decimal places, trailing zeros not counted.
  # - 0.05000000000000 is 0.05, and a zero of any sign or exponent is 0.
  # - What the engine's bound refuses is refused here too.
  test "a rate is exact at the engine's scale, in one spelling" do
    for {rate, exact} <- [
          {"0.05000000000000", "0.05"},
          {"0.000000000000001", "0.000000000000001"},
          {"0.0500000000000000000000", "0.05"},
          {"1E+1", "10"},
          {"-0.00", "0"},
          {"0.0000000000000001", nil},
          {"1E-6144", nil},
          {"11", nil}
        ] do
      read =
        case Benchmark.exact_rate(d(rate)) do
          {:ok, exact} -> digits(exact)
          :error -> nil
        end

      assert {rate, read} == {rate, exact}
    end

    assert {:ok, %Decimal{coef: 5, exp: -2}} = Benchmark.exact_rate(d("0.05000000000000"))
    assert Benchmark.exact_rate("0.05") == :error
  end

  # User story (#1416; ADR-0046, amended 2026-11-07):
  # As the operator whose comparison's reference is the fund I hold,
  # I want it taken without the benchmark flag, and the basis to say what kind
  # of security the benchmark is,
  # so that the fund stays bookable and a reader knows what stands behind it.
  #
  # Acceptance criteria:
  # - A flagged security, a held one without the flag and one nobody holds each
  #   compare; the basis calls them flagged, held and unheld, and a rate none.
  # - The held fund compares as any other: 1000 at 100 are 10 units, worth 1200
  #   at 120.
  test "the basis says what kind of security the benchmark is" do
    world = funded!("Standing")
    held = create_security!(name: "Held Fund", ticker: "HLD")
    unheld = create_security!(name: "Watched Fund", ticker: "WTC")
    flagged = benchmark_security!(name: "Index", ticker: "IDX")
    buy!(world, held, quantity: "1", price: "100", date: ~D[2026-01-01])

    for security <- [held, unheld, flagged],
        do: put_quotes!(security, [{~D[2026-01-01], "100"}, {~D[2026-01-20], "120"}])

    for {benchmark, kind} <- [
          {{:security, flagged}, :flagged},
          {{:security, held}, :held},
          {{:security, unheld}, :unheld},
          {{:rate, d("0.02")}, nil}
        ] do
      cmp = compare!(world, benchmark, today: ~D[2026-01-21])
      assert Map.fetch!(cmp.computation_basis, :benchmark_security) == kind
    end

    cmp = compare!(world, {:security, held}, today: ~D[2026-01-21])
    assert_decimal(cmp.savings_plan.benchmark_units, "10")
    assert_decimal(cmp.savings_plan.benchmark_end_value, "1200")
  end

  # What the real portfolio paid beside the comparison, `Costs.paid/4`'s answer
  # over the requested window (Sprint 24 Lane B, B1; ADR-0046, amended
  # 2026-11-04; idea I17). What counts as a cost, and at which rate, is
  # `Portfolixir.Portfolios.CostsTest`'s.
  describe "costs_paid" do
    # February 2026, read a month later.
    @window {:range, ~D[2026-02-01], ~D[2026-02-28]}
    @read [period: @window, today: ~D[2026-03-31]]

    # User story (I17; ADR-0046, amended 2026-11-04, point 3):
    # As the owner comparing one portfolio, one view or everything,
    # I want a cost counted where the cash account that paid it counts,
    # so that the figure speaks about the same money as the gap beside it.
    #
    # Acceptance criteria (exact Decimal expectations):
    # - Portfolio A pays a 5.00 fee on a buy from its view's cash account and
    #   a 2.00 tax from a second account outside the view; portfolio B pays a
    #   3.00 fee whose buy's depot is in the view and whose cash account is
    #   not: B's fee is outside the view, as the cash it moved is.
    # - Over max the total reads every booking, as the facet's own sum does:
    #   one rule, two windows.
    test "count where the paying cash account counts" do
      security = create_security!(name: "Scope ETF", ticker: "SCP")
      put_quotes!(security, [{~D[2026-01-01], "100"}, {~D[2026-03-01], "110"}])
      [a, b] = [funded!("Scope A", "2000"), funded!("Scope B", "2000")]
      second = add_depot(a.portfolio, cash_name: "A Second", depot_name: "A Second Depot")

      buy!(a, security, quantity: "5", fees: "5.00", date: ~D[2026-02-03])
      book_cash!(%{a | cash: second.cash}, "tax", "2.00", ~D[2026-02-04])
      buy!(b, security, quantity: "5", fees: "3.00", date: ~D[2026-02-05])

      filed = bucket!("Costs In")
      :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), a.cash, [filed.id])

      for %{depot: depot} <- [a, b],
          do: :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [filed.id])

      view = view!("Costs View", [filed])
      free = {:rate, d("0")}

      for {name, read, paid} <- [
            {"portfolio A", Benchmark.for_portfolio(a.portfolio.id, free, @read), {"5", "2"}},
            {"portfolio B", Benchmark.for_portfolio(b.portfolio.id, free, @read), {"3", "0"}},
            {"portfolio A in the view",
             Benchmark.for_portfolio(a.portfolio.id, free, [view: view.id] ++ @read), {"5", "0"}},
            {"the view", Benchmark.for_view(view.id, free, @read), {"5", "0"}},
            {"everything", Benchmark.for_view(nil, free, @read), {"8", "2"}}
          ] do
        assert {:ok, %{costs_paid: costs}} = read, name
        assert {name, {digits(costs.fees), digits(costs.taxes)}} == {name, paid}
        assert costs.computation_basis.scope =~ "cash account"
      end

      {:ok, all} = Benchmark.for_view(nil, free, period: "max", today: ~D[2026-03-31])
      [year] = Costs.report(base_currency: "EUR").annual

      assert {digits(all.costs_paid.fees), digits(all.costs_paid.taxes)} ==
               {digits(year.fees_total), digits(year.taxes_total)}
    end

    # User story (I17; ADR-0046, amended 2026-11-04, points 1 and 4):
    # As the owner who compares against two benchmarks at once,
    # I want one costs figure for both, with a basis that says what it is
    # and what it is not,
    # so that the screen shows it once and nobody reads it as the gap's
    # explanation.
    #
    # Acceptance criteria:
    # - A fixed rate and a security whose quotes start inside the window (its
    #   covered window is shorter) read the same costs_paid over the
    #   requested window.
    # - computation_basis states the series rule, the conversion, the scope,
    #   the window, the reference and the gaps, and says the figure is not
    #   subtracted from the gap and names no residual; it never calls
    #   anything "selection and timing".
    test "are the same for every benchmark of a request, and say what they leave out" do
      world = funded!("Two Benchmarks", "2000")
      security = create_security!(name: "Held ETF", ticker: "HLD")
      put_quotes!(security, [{~D[2026-01-01], "100"}, {~D[2026-03-01], "110"}])
      buy!(world, security, quantity: "5", fees: "5.00", taxes: "1.00", date: ~D[2026-02-03])

      late = benchmark_security!(name: "Late Index", ticker: "LATE")
      put_quotes!(late, [{~D[2026-02-10], "50"}, {~D[2026-02-20], "55"}])

      by_rate = compare!(world, {:rate, d("0.02")}, @read)
      by_index = compare!(world, {:security, late}, @read)

      assert by_index.window.start_date != by_rate.window.start_date
      assert by_index.costs_paid == by_rate.costs_paid
      assert_decimal(by_rate.costs_paid.fees, "5.00")
      assert_decimal(by_rate.costs_paid.taxes, "1.00")

      basis = by_rate.costs_paid.computation_basis
      assert basis.input_series =~ "tax_refund"
      assert basis.currency =~ "cash account's currency"
      assert basis.scope =~ "cash account"
      assert basis.window == %{start_date: ~D[2026-02-01], end_date: ~D[2026-02-28]}
      assert basis.reference =~ "booking date"
      assert basis.not_included =~ "not subtracted"
      assert basis.not_included =~ "compounded"

      refute basis
             |> Map.values()
             |> Enum.filter(&is_binary/1)
             |> Enum.any?(&(&1 =~ ~r/selection and timing/i))
    end
  end
end
