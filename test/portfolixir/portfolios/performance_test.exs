defmodule Portfolixir.Portfolios.PerformanceTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 1, create_security!: 1, deposit!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.WorldFixtures

  # User story:
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want the portfolio's true time-weighted return (TTWROR) like Portfolio
  # Performance computes it,
  # so that I can judge my investments' performance independently of when I
  # deposited or withdrew money.
  #
  # Acceptance criteria:
  # - Daily returns chain geometrically; deposits/removals are neutralised.
  # - A balance snapshot's jump is an external flow, not return.
  # - Dividends count as return.
  # - Periods (ytd/1y/3y/5y/max) chain only the days inside the period,
  #   starting from the value just before the period.
  # - A security without quotes is priced at the latest own trade price until
  #   a quote exists, so imported portfolios are not valued at zero.
  # - Bookings with implausible dates (before 1970, e.g. a 0219 import typo)
  #   are applied on the first plausible day instead of walking centuries,
  #   and are reported as suspect_dates.
  # - A day with a zero-or-negative return base contributes no return.
  # - analysis/2 + summarise/2 equals for_portfolio/2, so the UI can cache
  #   the daily walk and switch periods without recomputing.

  # `as_of` is the instant a walk was computed, not one of its computed VALUES.
  # Two independent computations legitimately carry two instants, so comparing
  # whole results with `==` turns a one-second boundary into a failed money
  # assertion — which is the entirety of the intermittent failure filed as #722.
  # Confirmed rather than guessed: forcing the boundary with a sleep between the
  # two computations reproduces it every time, and the two maps are equal the
  # moment `as_of` is dropped.
  #
  # The annotation is still asserted; it is asserted as an annotation.
  defp assert_same_result(left, right) do
    assert %DateTime{} = left.as_of
    assert %DateTime{} = right.as_of
    assert Map.delete(left, :as_of) == Map.delete(right, :as_of)
  end

  defp setup_world do
    world = base_world(name: "P", cash_name: "Cash", depot_name: "Depot")
    security = create_security!(name: "Index Fund", ticker: "IDX", asset_class: "etf")
    Map.put(world, :security, security)
  end

  defp buy!(world, qty, price, date) do
    WorldFixtures.buy!(world, world.security, quantity: qty, price: price, date: date)
  end

  defp quote!(world, close, date) do
    WorldFixtures.put_quote!(world.security, date, close)
  end

  defp rounded(decimal, places), do: Decimal.round(decimal, places)

  # User story:
  # As a local portfolio maintainer,
  # I want the performance of a chosen view (a slice of my holdings), while the
  # default stays my whole-portfolio TTWROR, so that I can judge a slice on its
  # own — with money crossing the view's edge treated as a deposit/withdrawal to
  # the slice (ADR-0019, #444).
  test "scopes the TTWROR to a view and treats boundary transfers as flows" do
    world = setup_world()
    other = create_security!(name: "Other ETF", ticker: "OTH", asset_class: "etf")

    deposit!(world, "2000", ~D[2026-01-01])
    WorldFixtures.buy!(world, world.security, quantity: "10", price: "100", date: ~D[2026-01-01])
    WorldFixtures.buy!(world, other, quantity: "10", price: "100", date: ~D[2026-01-01])
    quote!(world, "100", ~D[2026-01-01])
    quote!(world, "120", ~D[2026-01-10])
    WorldFixtures.put_quote!(other, ~D[2026-01-01], "100")
    WorldFixtures.put_quote!(other, ~D[2026-01-10], "100")

    {:ok, excl} =
      Buckets.create_bucket(Actor.owner_ui(), %{
        name: "Excl #{System.unique_integer([:positive])}"
      })

    {:ok, no_other} = Buckets.create_view(Actor.owner_ui(), %{name: "NoOther", include_all: true})
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), no_other, [], [excl.id])
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, other, [excl.id])

    {:ok, everything} =
      Buckets.create_view(Actor.owner_ui(), %{
        name: "All #{System.unique_integer([:positive])}",
        include_all: true
      })

    {:ok, unscoped} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10])

    {:ok, permissive} =
      Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10], view: everything.id)

    {:ok, scoped} =
      Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10], view: no_other.id)

    # An include-everything view computes the same result as no view, down to
    # every figure — two independent computations, so their compute instants
    # are compared as the annotations they are (see assert_same_result/2).
    assert_same_result(permissive, unscoped)

    # Whole portfolio: both bought at 100 (value 2000), day 10 -> 1200 + 1000 = 2200 (+10%).
    assert rounded(unscoped.ttwror, 6) |> Decimal.equal?(Decimal.new("0.1"))
    assert Decimal.equal?(unscoped.net_external_flows, Decimal.new("2000"))

    # View = only the index fund: +20% on its own. Buying "Other" with in-view cash
    # is a 1000 outflow at the boundary, so the deposit nets to 1000 for the slice.
    assert rounded(scoped.ttwror, 6) |> Decimal.equal?(Decimal.new("0.2"))
    assert Decimal.equal?(scoped.net_external_flows, Decimal.new("1000"))
    assert Decimal.equal?(scoped.end_value, Decimal.new("1200"))
  end

  # A delivery into an in-view position, and a buy of an in-view security funded
  # from out-of-view cash, are both boundary inflows to the view (ADR-0019).
  test "scoped flow: delivery and a buy funded from out-of-view cash are inflows" do
    world = setup_world()

    {:ok, mine} =
      Buckets.create_bucket(Actor.owner_ui(), %{
        name: "Mine #{System.unique_integer([:positive])}"
      })

    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "MineA", include_all: false})
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [mine.id], [])
    # Security is in view; cash is untagged, so it is out of an include-set view.
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, world.security, [mine.id])

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: world.security.id,
        type: "inbound_delivery",
        date: ~D[2026-01-01],
        quantity: "5",
        currency_code: "EUR"
      })

    WorldFixtures.buy!(world, world.security, quantity: "5", price: "100", date: ~D[2026-01-01])
    quote!(world, "100", ~D[2026-01-01])
    quote!(world, "110", ~D[2026-01-10])

    {:ok, scoped} =
      Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10], view: view.id)

    # Day 1: delivery 5@100 (500) + buy 5@100 from out-of-view cash (500) = 1000 in,
    # value 1000. Day 10: 10 @ 110 = 1100 -> +10%.
    assert rounded(scoped.ttwror, 6) |> Decimal.equal?(Decimal.new("0.1"))
    assert Decimal.equal?(scoped.net_external_flows, Decimal.new("1000"))
    assert Decimal.equal?(scoped.end_value, Decimal.new("1100"))
  end

  # A security transfer from an out-of-view depot into an in-view depot is a
  # cashless boundary inflow, valued at market (ADR-0019).
  test "scoped flow: a security transfer into the view is a market-valued inflow" do
    world = setup_world()
    extra = WorldFixtures.add_depot(world.portfolio, depot_name: "Depot B", cash_name: "Cash B")

    {:ok, mine} =
      Buckets.create_bucket(Actor.owner_ui(), %{
        name: "Mine #{System.unique_integer([:positive])}"
      })

    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "MineB", include_all: false})
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [mine.id], [])
    # Only the main-depot position is in view; the Depot-B position is untagged.
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, world.security, [mine.id])

    # Stock Depot B (out of view), then transfer into the main depot (in view).
    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: extra.depot.id,
        security_id: world.security.id,
        type: "inbound_delivery",
        date: ~D[2026-01-01],
        quantity: "5",
        currency_code: "EUR"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: extra.depot.id,
        counter_securities_account_id: world.depot.id,
        security_id: world.security.id,
        type: "security_transfer",
        date: ~D[2026-01-01],
        quantity: "5",
        gross_amount: "500",
        currency_code: "EUR"
      })

    quote!(world, "100", ~D[2026-01-01])
    quote!(world, "120", ~D[2026-01-10])

    {:ok, scoped} =
      Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10], view: view.id)

    # The view sees only the main-depot position: 5 units arrive (500 inflow at market),
    # day 10 at 120 -> 600 (+20%).
    assert rounded(scoped.ttwror, 6) |> Decimal.equal?(Decimal.new("0.2"))
    assert Decimal.equal?(scoped.net_external_flows, Decimal.new("500"))
    assert Decimal.equal?(scoped.end_value, Decimal.new("600"))
  end

  test "chains daily returns and neutralises deposits" do
    world = setup_world()

    # Day 1: 1000 in, all invested at 100. Day 10: quote 120 (+20%).
    # Day 11: 600 more in, invested at 120 (no gain that day).
    # Day 20: quote 130 (+8.33% on the 1800 invested).
    deposit!(world, "1000", ~D[2026-01-01])
    buy!(world, "10", "100", ~D[2026-01-01])
    quote!(world, "100", ~D[2026-01-01])
    quote!(world, "120", ~D[2026-01-10])
    deposit!(world, "600", ~D[2026-01-11])
    buy!(world, "5", "120", ~D[2026-01-11])
    quote!(world, "130", ~D[2026-01-20])

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-20])

    # 1.2 * (130/120) - 1 = 0.3 — money-weighting would differ.
    assert rounded(result.ttwror, 6) |> Decimal.equal?(Decimal.new("0.3"))
    assert Decimal.equal?(result.net_external_flows, Decimal.new("1600"))
    assert Decimal.equal?(result.start_value, Decimal.new("0"))
    assert Decimal.equal?(result.end_value, Decimal.new("1950"))
    assert length(result.series) == 20

    last = List.last(result.series)
    assert Decimal.equal?(last.cumulative_ttwror, result.ttwror)

    # The money-weighted return (IRR) is solved from the same dated flows and
    # terminal value; with two contributions and a gain it is a positive rate.
    assert %Decimal{} = result.irr
    assert Decimal.compare(result.irr, Decimal.new("0")) == :gt
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a money-weighted return (IRR) next to the TTWROR,
  # so that I can also judge the timing of my own deposits and withdrawals.
  #
  # Acceptance criteria:
  # - A single deposit invested for a full year that ends 10% higher yields an
  #   IRR of 10%, computed from the same series and external flows.
  # - A portfolio with no flows to weight has no IRR (nil), never a crash.
  test "computes a money-weighted IRR over a full-year holding" do
    world = setup_world()

    start = ~D[2025-06-13]
    today = ~D[2026-06-13]

    deposit!(world, "1000", start)
    buy!(world, "10", "100", start)
    quote!(world, "100", start)
    quote!(world, "110", today)

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: today)

    assert Decimal.equal?(result.end_value, Decimal.new("1100"))
    assert rounded(result.irr, 6) |> Decimal.equal?(Decimal.new("0.1"))
  end

  # User story (#568, ADR-0034):
  # As a local portfolio maintainer,
  # I want net invested capital, the wealth multiple and the period MWR
  # next to TTWROR and IRR,
  # so that a cumulative TTWROR in the thousands cannot read as a wealth
  # multiple it is not — the real "my money ×N" sits right beside it.
  #
  # Acceptance criteria:
  # - `invested_capital` = opening value + net external period flows, both
  #   also exposed separately (two labeled numbers, ADR-0034 §3).
  # - `wealth_multiple` = end value ÷ invested capital; nil when invested
  #   capital is not positive — never a negative or infinite multiple.
  # - `mwr` is the non-annualized period money-weighted return: the rate that
  #   solves the same flows, per window instead of per year.
  # - An empty portfolio carries zero invested capital and nil multiple/MWR.
  test "derives invested capital, wealth multiple and period MWR (#568)" do
    world = setup_world()

    start = ~D[2025-06-13]
    today = ~D[2026-06-13]

    deposit!(world, "1000", start)
    buy!(world, "10", "100", start)
    quote!(world, "100", start)
    quote!(world, "110", today)

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: today)

    # 1000 in on day one, nothing before the period: invested = 0 + 1000.
    assert Decimal.equal?(result.invested_capital, Decimal.new("1000"))
    assert Decimal.equal?(result.wealth_multiple, Decimal.new("1.1"))

    # Exactly one Act/365 year: the period MWR equals the annualized IRR.
    assert rounded(result.irr, 6) |> Decimal.equal?(Decimal.new("0.1"))
    assert rounded(result.mwr, 6) |> Decimal.equal?(Decimal.new("0.1"))
  end

  test "a short window's MWR is the non-annualized period return (#568)" do
    world = setup_world()

    # Bought and quoted at 100 before the window; +5% by April 1.
    deposit!(world, "1000", ~D[2025-12-01])
    buy!(world, "10", "100", ~D[2025-12-01])
    quote!(world, "100", ~D[2025-12-01])
    quote!(world, "105", ~D[2026-04-01])

    analysis = Performance.analysis(world.portfolio.id, today: ~D[2026-04-01])
    {:ok, ytd} = Performance.summarise(analysis, "ytd")

    # Period-scoped invested capital: opening value and net period flows stay
    # two separate numbers (ADR-0034 §3); their sum is the multiple's basis.
    assert Decimal.equal?(ytd.start_value, Decimal.new("1000"))
    assert Decimal.equal?(ytd.net_external_flows, Decimal.new("0"))
    assert Decimal.equal?(ytd.invested_capital, Decimal.new("1000"))
    assert Decimal.equal?(ytd.wealth_multiple, Decimal.new("1.05"))

    # 90 days at +5%: the period MWR is 5%; annualizing explodes it (~21.9%),
    # which is exactly why short windows display the period figure.
    assert rounded(ytd.mwr, 6) |> Decimal.equal?(Decimal.new("0.05"))
    assert Decimal.compare(ytd.irr, ytd.mwr) == :gt
  end

  # User story:
  # As the operator reading the year to date in the first days of January,
  # I want the period MWR to read what the money did in those days,
  # so that a good or a bad week never shows a dash or another loss than the
  # TTWROR beside it.
  #
  # Acceptance criteria (ADR-0034 §2: a window under a year shows the
  # non-annualized period MWR):
  # - Without flows the MWR of a window of one to seven days is the window's
  #   price move, to the sixth decimal, for a gain and for a loss.
  # - The irr beside it stays the year's rate: null where that lies above
  #   1000 (100,000 % a year), -0.999999 where it rounds to -1.
  test "a window of a few days reads its own move as the period MWR" do
    world = setup_world()

    deposit!(world, "1000", ~D[2025-12-01])
    buy!(world, "10", "100", ~D[2025-12-01])

    for {today, close, move, irr} <- [
          {~D[2026-01-02], "102.5", "0.025", nil},
          {~D[2026-01-02], "95", "-0.05", "-0.999999"},
          {~D[2026-01-04], "90", "-0.1", "-0.999997"},
          {~D[2026-01-07], "113", "0.13", nil},
          {~D[2026-01-08], "113", "0.13", "584.681756"},
          {~D[2026-01-08], "70", "-0.3", "-0.999999"}
        ] do
      quote!(world, "100", ~D[2025-12-31])
      quote!(world, close, today)
      {:ok, ytd} = Performance.for_portfolio(world.portfolio.id, today: today, period: "ytd")

      figures = {today, close, ytd.mwr && Decimal.to_string(ytd.mwr, :normal)}
      assert figures == {today, close, move |> Decimal.new() |> rounded(6) |> Decimal.to_string()}
      assert Decimal.equal?(rounded(ytd.ttwror, 6), ytd.mwr)
      assert {today, close, ytd.irr} == {today, close, irr && Decimal.new(irr)}
    end
  end

  # User story:
  # As the operator reading a view, or a portfolio, that held money on only a
  # few days of the period,
  # I want no period MWR where the year's rate cannot be read,
  # so that a position up 6 % after three days never stands as +98,647.8 %.
  #
  # Acceptance criteria (ADR-0034 §2: annualizing a short window explodes the
  # figure, and so does stretching three days over a year to date):
  # - A view whose first position was bought three days before the window's
  #   end at 100 and stands at 106 reads a result of 60 and a TTWROR of 6 %
  #   beside a null irr and a null mwr.
  # - So does a portfolio paid out before the window's end, whatever the
  #   price it was sold at.
  # - computation_basis.gaps names the case, so the null is no riddle.
  test "a window with money on a few of its days states no period MWR beyond the solver's range" do
    world = setup_world()
    young = create_security!(name: "Young Fund", ticker: "YNG", asset_class: "etf")

    deposit!(world, "2000", ~D[2025-01-02])
    buy!(world, "10", "100", ~D[2025-01-02])
    WorldFixtures.buy!(world, young, quantity: "10", price: "100", date: ~D[2025-12-19])
    WorldFixtures.put_quotes!(young, [{~D[2025-12-19], "100"}, {~D[2025-12-22], "106"}])

    {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Young", color: "#4A5A6B"})
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, young, [bucket.id])
    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Young", include_all: false})
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [bucket.id], [])

    {:ok, ytd} = Performance.for_view(view.id, today: ~D[2025-12-22], period: "ytd")

    assert Decimal.equal?(ytd.start_value, Decimal.new("0"))
    assert Decimal.equal?(ytd.result, Decimal.new("60"))
    assert Decimal.equal?(ytd.ttwror, Decimal.new("0.06"))
    assert {ytd.irr, ytd.mwr} == {nil, nil}

    assert ytd.computation_basis.gaps =~
             "mwr is then still given where the window held a value above zero"

    # 1000 at the year's end, sold on 3 January and paid out on 5 January.
    sold = create_security!(name: "Sold Fund", ticker: "SLD", asset_class: "etf")

    for price <- ["110", "112", "113", "75", "70"] do
      out = base_world(name: "Paid out at #{price}")
      deposit!(out, "1000", ~D[2025-12-01])
      WorldFixtures.buy!(out, sold, quantity: "10", price: "100", date: ~D[2025-12-01])
      WorldFixtures.sell!(out, sold, quantity: "10", price: price, date: ~D[2026-01-03])

      {:ok, _removal} =
        Ledger.create_transaction(Actor.owner_ui(), %{
          portfolio_id: out.portfolio.id,
          cash_account_id: out.cash.id,
          type: "removal",
          date: ~D[2026-01-05],
          gross_amount: Decimal.mult(Decimal.new(price), 10),
          currency_code: "EUR"
        })

      {:ok, ytd} =
        Performance.for_portfolio(out.portfolio.id, today: ~D[2026-01-07], period: "ytd")

      assert {price, ytd.mwr} == {price, nil}
    end
  end

  test "no wealth multiple when net invested capital is not positive (#568)" do
    world = setup_world()

    # All external money went in and out again: invested capital is zero.
    deposit!(world, "1000", ~D[2026-01-01])

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        type: "removal",
        date: ~D[2026-01-05],
        gross_amount: "1000",
        currency_code: "EUR"
      })

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10])

    assert Decimal.equal?(result.invested_capital, Decimal.new("0"))
    assert result.wealth_multiple == nil
  end

  test "no wealth multiple when the end value is negative (#568, review finding)" do
    world = setup_world()

    # 1000 in, 1500 of fees out: the period ends overdrawn. A ×-0.5 would
    # contradict ADR-0034 §3 — the multiple renders n/a instead.
    deposit!(world, "1000", ~D[2026-01-01])

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        type: "fee",
        date: ~D[2026-01-05],
        gross_amount: "1500",
        currency_code: "EUR"
      })

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10])

    assert Decimal.equal?(result.invested_capital, Decimal.new("1000"))
    assert Decimal.equal?(result.end_value, Decimal.new("-500"))
    assert result.wealth_multiple == nil
  end

  test "has no IRR for an empty portfolio" do
    world = setup_world()

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-20])

    assert result.series == []
    assert result.irr == nil
    assert result.mwr == nil
    assert result.wealth_multiple == nil
    assert Decimal.equal?(result.invested_capital, Decimal.new("0"))
  end

  test "a balance snapshot's jump is an external flow, not return" do
    world = setup_world()

    deposit!(world, "1000", ~D[2026-01-01])

    {:ok, _} =
      Ledger.set_cash_balance(
        Portfolixir.Actor.owner_ui(),
        Portfolios.get_cash_account(world.cash.id),
        %{
          "date" => "2026-01-05",
          "amount" => "1500"
        }
      )

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10])

    assert Decimal.equal?(result.ttwror, Decimal.new("0"))
    assert Decimal.equal?(result.end_value, Decimal.new("1500"))
    assert Decimal.equal?(result.net_external_flows, Decimal.new("1500"))
  end

  test "dividends count as return" do
    world = setup_world()

    deposit!(world, "1000", ~D[2026-01-01])

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        security_id: world.security.id,
        type: "dividend",
        date: ~D[2026-01-05],
        gross_amount: "50",
        currency_code: "EUR"
      })

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10])

    assert Decimal.equal?(result.ttwror, Decimal.new("0.05"))
  end

  test "a period chains only its own days, from the value just before it" do
    world = setup_world()

    # 2025: +10% (100 -> 110). 2026 so far: +10% (110 -> 121).
    deposit!(world, "1000", ~D[2025-12-01])
    buy!(world, "10", "100", ~D[2025-12-01])
    quote!(world, "100", ~D[2025-12-01])
    quote!(world, "110", ~D[2025-12-31])
    quote!(world, "121", ~D[2026-01-20])

    {:ok, ytd} =
      Performance.for_portfolio(world.portfolio.id, period: "ytd", today: ~D[2026-01-20])

    {:ok, max} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-20])

    assert ytd.start_date == ~D[2026-01-01]
    assert Decimal.equal?(ytd.start_value, Decimal.new("1100"))
    assert rounded(ytd.ttwror, 6) |> Decimal.equal?(Decimal.new("0.1"))
    assert rounded(max.ttwror, 6) |> Decimal.equal?(Decimal.new("0.21"))
  end

  test "rejects an unknown period" do
    world = setup_world()

    assert {:error, :invalid_period} =
             Performance.for_portfolio(world.portfolio.id, period: "2w")
  end

  test "prices an unquoted security at the latest own trade price" do
    world = setup_world()

    # No quote exists: the buy itself is the price observation, so the
    # position is worth its cost and the chain shows no phantom loss.
    deposit!(world, "1000", ~D[2026-01-01])
    buy!(world, "10", "100", ~D[2026-01-01])

    {:ok, flat} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-05])

    assert Decimal.equal?(flat.end_value, Decimal.new("1000"))
    assert Decimal.equal?(flat.ttwror, Decimal.new("0"))

    # Once a quote appears it wins over the stale trade price.
    quote!(world, "120", ~D[2026-01-10])

    {:ok, quoted} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10])

    assert Decimal.equal?(quoted.end_value, Decimal.new("1200"))

    # The valuation jumps to 1,200 — but the 100 it jumped from was never a
    # market price, only the portfolio's own buy. The first quote ever for a
    # trade-priced position is therefore a basis step, not a one-day +20 %
    # (issue #545, ADR-0010 amendment rule 2). Before that rule this read
    # 0.2, and on a real forward-only quote load — the normal shape, where
    # the feed only covers recent dates — the same mechanism discharged years
    # of accumulated drift as a four-digit percentage in one day.
    assert Decimal.equal?(quoted.ttwror, Decimal.new("0"))
  end

  test "applies implausibly dated bookings on the first plausible day" do
    world = setup_world()

    # A PP export typo: year 0219 instead of 2019. Walking from year 0219
    # would mean ~660,000 daily steps — the walk must start at the first
    # plausible booking instead, with the ancient cash effect preserved.
    # Every writer refuses such a date since E25 S4 (F70), so the row is
    # history already in a database: written past the changeset.
    {:ok, removal} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        type: "removal",
        date: ~D[2019-03-07],
        gross_amount: "300",
        currency_code: "EUR"
      })

    {:ok, {1, _}} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Transaction
        |> where(id: ^removal.id)
        |> Repo.update_all(set: [date: ~D[0219-03-07]])
      end)

    deposit!(world, "1000", ~D[2026-01-01])

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-10])

    assert result.start_date == ~D[2026-01-01]
    assert length(result.series) == 10
    assert result.suspect_dates == [~D[0219-03-07]]
    # Both flows land on the first day: 1000 in, 300 out, no return.
    assert Decimal.equal?(result.end_value, Decimal.new("700"))
    assert Decimal.equal?(result.net_external_flows, Decimal.new("700"))
    assert Decimal.equal?(result.ttwror, Decimal.new("0"))
  end

  test "a day with a zero-or-negative return base contributes no return" do
    world = setup_world()

    deposit!(world, "100", ~D[2026-01-01])

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        type: "removal",
        date: ~D[2026-01-02],
        gross_amount: "200",
        currency_code: "EUR"
      })

    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-05])

    # Overdrawn data (value -100) must not explode the chain.
    assert Decimal.equal?(result.end_value, Decimal.new("-100"))
    assert Decimal.equal?(result.ttwror, Decimal.new("0"))
  end

  # User story (#563):
  # As a local portfolio maintainer,
  # I want to chain the performance over a previous year (any single year with
  # data) or a custom from/to date range,
  # so that I can answer "how was 2025?" without reading it off the max chart.
  #
  # Acceptance criteria:
  # - `{:year, y}` chains exactly that calendar year, starting from the value
  #   just before Jan 1 and ending Dec 31 (clamped to today for the current
  #   year, and to the available history when the year starts earlier).
  # - `{:range, from, to}` chains exactly the days from..to (same clamping).
  # - A range with from > to is rejected as `{:error, :invalid_period}`.
  # - Both stay pure re-chains of the cached analysis — no new daily walk.
  test "chains a single calendar year from the value just before it" do
    world = setup_world()

    # 2024: 1000 in at 100. 2024-12-31: 110. 2025-12-31: 121 (+10% in 2025).
    # 2026-01-20: 133.1 (+10% in 2026 so far).
    deposit!(world, "1000", ~D[2024-06-01])
    buy!(world, "10", "100", ~D[2024-06-01])
    quote!(world, "100", ~D[2024-06-01])
    quote!(world, "110", ~D[2024-12-31])
    quote!(world, "121", ~D[2025-12-31])
    quote!(world, "133.1", ~D[2026-01-20])

    analysis = Performance.analysis(world.portfolio.id, today: ~D[2026-01-20])

    {:ok, year_2025} = Performance.summarise(analysis, {:year, 2025})

    assert year_2025.start_date == ~D[2025-01-01]
    assert year_2025.end_date == ~D[2025-12-31]
    assert Decimal.equal?(year_2025.start_value, Decimal.new("1100"))
    assert Decimal.equal?(year_2025.end_value, Decimal.new("1210"))
    assert rounded(year_2025.ttwror, 6) |> Decimal.equal?(Decimal.new("0.1"))
    assert length(year_2025.series) == 365

    # The current year clamps to today and equals ytd.
    {:ok, year_2026} = Performance.summarise(analysis, {:year, 2026})
    {:ok, ytd} = Performance.summarise(analysis, "ytd")

    assert year_2026.end_date == ~D[2026-01-20]
    assert Decimal.equal?(year_2026.ttwror, ytd.ttwror)
    assert Decimal.equal?(year_2026.end_value, ytd.end_value)

    # A year fully before the history clamps to nothing, honestly: no days,
    # no return, never an invented number.
    {:ok, year_2023} = Performance.summarise(analysis, {:year, 2023})

    assert year_2023.series == []
    assert Decimal.equal?(year_2023.ttwror, Decimal.new("0"))

    # for_portfolio accepts the same period term (same validate + re-chain).
    {:ok, direct} =
      Performance.for_portfolio(world.portfolio.id, period: {:year, 2025}, today: ~D[2026-01-20])

    assert_same_result(direct, year_2025)
  end

  # Fix round (#563 review): a bounded period whose window contains no walked
  # day must be the same honest emptiness as "nothing to walk yet" — never a
  # window with inverted dates carrying the portfolio's current value as both
  # start and end.
  test "a bounded period outside the walked history is empty, not invented" do
    world = setup_world()

    deposit!(world, "1000", ~D[2024-06-01])
    buy!(world, "10", "100", ~D[2024-06-01])
    quote!(world, "100", ~D[2024-06-01])
    quote!(world, "121", ~D[2025-12-31])

    analysis = Performance.analysis(world.portfolio.id, today: ~D[2026-01-20])

    for period <- [
          {:year, 2027},
          {:year, 2023},
          {:range, ~D[2026-06-01], ~D[2026-09-01]},
          {:range, ~D[2023-01-01], ~D[2023-12-31]}
        ] do
      {:ok, result} = Performance.summarise(analysis, period)

      assert result.series == []
      assert is_nil(result.start_date)
      assert Decimal.equal?(result.start_value, Decimal.new("0"))
      assert Decimal.equal?(result.end_value, Decimal.new("0"))
      assert Decimal.equal?(result.ttwror, Decimal.new("0"))
      assert is_nil(result.irr)
    end
  end

  test "chains a custom from/to range and rejects a backwards one" do
    world = setup_world()

    deposit!(world, "1000", ~D[2024-06-01])
    buy!(world, "10", "100", ~D[2024-06-01])
    quote!(world, "100", ~D[2024-06-01])
    quote!(world, "110", ~D[2024-12-31])
    quote!(world, "121", ~D[2025-12-31])

    analysis = Performance.analysis(world.portfolio.id, today: ~D[2026-01-20])

    # A range spelling out 2025 equals the year period.
    {:ok, range} = Performance.summarise(analysis, {:range, ~D[2025-01-01], ~D[2025-12-31]})
    {:ok, year} = Performance.summarise(analysis, {:year, 2025})

    assert Decimal.equal?(range.ttwror, year.ttwror)
    assert Decimal.equal?(range.start_value, year.start_value)
    assert Decimal.equal?(range.end_value, year.end_value)
    assert range.start_date == year.start_date
    assert range.end_date == year.end_date

    # An end date in the future clamps to today; a start before the history
    # clamps to the first walked day.
    {:ok, clamped} = Performance.summarise(analysis, {:range, ~D[2020-01-01], ~D[2030-01-01]})
    {:ok, max} = Performance.summarise(analysis, "max")

    assert clamped.start_date == ~D[2024-06-01]
    assert clamped.end_date == ~D[2026-01-20]
    assert Decimal.equal?(clamped.ttwror, max.ttwror)

    # from > to is invalid, never a silent empty chain.
    assert {:error, :invalid_period} =
             Performance.summarise(analysis, {:range, ~D[2025-06-01], ~D[2025-01-01]})

    assert {:error, :invalid_period} =
             Performance.for_portfolio(world.portfolio.id,
               period: {:range, ~D[2025-06-01], ~D[2025-01-01]},
               today: ~D[2026-01-20]
             )
  end

  test "analysis plus summarise equals for_portfolio for every period" do
    world = setup_world()

    deposit!(world, "1000", ~D[2025-12-01])
    buy!(world, "10", "100", ~D[2025-12-01])
    quote!(world, "100", ~D[2025-12-01])
    quote!(world, "110", ~D[2025-12-31])
    quote!(world, "121", ~D[2026-01-20])

    analysis = Performance.analysis(world.portfolio.id, today: ~D[2026-01-20])

    for period <- Performance.periods() do
      {:ok, from_analysis} = Performance.summarise(analysis, period)

      {:ok, direct} =
        Performance.for_portfolio(world.portfolio.id, period: period, today: ~D[2026-01-20])

      assert_same_result(from_analysis, direct)
    end

    assert {:error, :invalid_period} = Performance.summarise(analysis, "2w")
  end
end
