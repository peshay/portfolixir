defmodule Portfolixir.Portfolios.RiskMetricsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal_text: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      book_cash!: 4,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deposit!: 3,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3,
      split!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Portfolios.Risk
  alias Portfolixir.Portfolios.RiskMetrics

  @as_of ~D[2026-09-19]

  defp day(offset), do: Date.add(@as_of, offset)

  defp daily_closes(security, from_offset, close_fun) do
    points = for offset <- from_offset..0, do: {day(offset), close_fun.(offset)}
    put_quotes!(security, points)
  end

  # User story (FR-40, ADR-0047 §2 and §11, identity I1 — risk-tier):
  # As the operator who saves into the portfolio and sometimes takes money out,
  # I want the portfolio's volatility and drawdown measured over the TTWROR
  # chain's flow-adjusted return factors,
  # so that my deposits and withdrawals are never reported as risk.
  #
  # Acceptance criteria:
  # - A portfolio whose prices never move, with several deposits, buys and a
  #   withdrawal, has volatility exactly 0 and maximum drawdown exactly 0 at
  #   scale 6, in every window — read through the real daily walk, not a
  #   hand-built factor list.
  test "I1: unchanging prices with deposits and withdrawals give volatility 0 and drawdown 0" do
    world = base_world()
    security = create_security!(name: "Flat Co", ticker: "FLT")

    deposit!(world, "1000", day(-100))
    buy!(world, security, quantity: "5", price: "100", date: day(-100))
    deposit!(world, "500", day(-70))
    buy!(world, security, quantity: "2", price: "100", date: day(-70))
    book_cash!(world, "removal", "200", day(-40))
    deposit!(world, "300", day(-20))
    daily_closes(security, -100, fn _ -> "100" end)

    metrics = RiskMetrics.for_portfolio(world.portfolio.id, [security.id], as_of: @as_of)

    for window <- ~w(30d 90d 365d) do
      volatility = metrics.volatility[window]
      refute volatility.insufficient_data, "#{window} refused: #{inspect(volatility)}"
      assert_decimal_text(volatility.value, "0.000000")

      drawdown = metrics.max_drawdown[window]
      refute drawdown.insufficient_data
      assert_decimal_text(drawdown.value, "0.000000")
    end

    # The 365d window reads every walked day that had a return base: 101
    # walked days, and the first one's base is its opening deposit.
    assert metrics.volatility["365d"].observations == 101
  end

  # Acceptance criteria (#1690; ADR-0010, amendment of 2026-12-24):
  # - I1 holds across a currency's first exchange rate: 400 of 1,000 euros
  #   spent on dollar shares 50 days ago, worth 440 euros from the first rate
  #   30 days ago on, have volatility and maximum drawdown exactly 0. What
  #   leaves the total and what enters it is no day of the return.
  test "I1 holds where a currency gets its first rate inside the window" do
    world = base_world()
    security = create_security!(name: "Dollar Flat Co", ticker: "DFL", currency: "USD")
    deposit!(world, "1000", day(-100))

    cross_trade!(world, security,
      quantity: "5",
      price: "100",
      settled: "400",
      gross: "400",
      date: day(-50)
    )

    daily_closes(security, -50, fn _ -> "110" end)
    put_rate!("USD", day(-30), "1.25")

    metrics = RiskMetrics.for_portfolio(world.portfolio.id, [security.id], as_of: @as_of)

    for window <- ~w(90d 365d) do
      assert_decimal_text(metrics.volatility[window].value, "0.000000")
      assert_decimal_text(metrics.max_drawdown[window].value, "0.000000")
    end

    assert metrics.volatility["365d"].observations == 101
  end

  # Acceptance criteria (ADR-0047 §2, the contrast that makes I1 mean
  # something):
  # - Three fully invested portfolios on the same price path report the SAME
  #   volatility to the last digit, although one of them saved five times its
  #   starting value along the way and one sold half of its shares on the day
  #   the price moved and took the money out (#1706): a saver, a spender and a
  #   holder read the same risk.
  # - The figure is non-zero: the price path does move.
  test "money put in or taken out along the way does not change the volatility of a price path" do
    closes = fn offset -> if offset >= -10, do: "110", else: "100" end

    saver = base_world()
    saver_security = create_security!(name: "Saver Co", ticker: "SAV")
    deposit!(saver, "1000", day(-60))
    buy!(saver, saver_security, quantity: "10", price: "100", date: day(-60))
    deposit!(saver, "5000", day(-30))
    buy!(saver, saver_security, quantity: "50", price: "100", date: day(-30))
    deposit!(saver, "2200", day(-5))
    buy!(saver, saver_security, quantity: "20", price: "110", date: day(-5))
    daily_closes(saver_security, -60, closes)

    [spender, holder] =
      for name <- ["Spender Co", "Holder Co"] do
        world = base_world()
        security = create_security!(name: name, ticker: nil)
        deposit!(world, "1000", day(-60))
        buy!(world, security, quantity: "10", price: "100", date: day(-60))
        daily_closes(security, -60, closes)
        Map.put(world, :security, security)
      end

    sell!(spender, spender.security, quantity: "5", price: "110", date: day(-10))
    book_cash!(spender, "removal", "550", day(-10))

    [saver_figures, spender_figures, holder_figures] =
      for {world, security} <- [
            {saver, saver_security},
            {spender, spender.security},
            {holder, holder.security}
          ] do
        metrics = RiskMetrics.for_portfolio(world.portfolio.id, [security.id], as_of: @as_of)

        for metric <- [:volatility, :risk_adjusted_return],
            do: {metric, Decimal.to_string(metrics[metric]["90d"].value)}
      end

    refute holder_figures[:volatility] == "0.000000"
    assert saver_figures == holder_figures
    assert spender_figures == holder_figures
  end

  # Acceptance criteria (#1706; ADR-0010, amendment of 2026-12-25):
  # - A view of a depot without its cash account draws down by what its shares
  #   lost on the day they were all sold: 10 %, not everything. The day is an
  #   observation, whether they were sold at a loss or at a gain.
  test "a view sold out draws down by the loss of its shares" do
    # What the ten shares bought at 100 are sold at, the drawdown and the
    # observations: the day of the purchase, five days held, the day of the sale.
    table = [{"at a loss", "90", {"-0.100000", 7}}, {"at a gain", "110", {"0.000000", 7}}]

    read =
      for {name, price, _figures} <- table do
        world = base_world()
        security = create_security!(name: "Sold Co", ticker: nil)
        deposit!(world, "1000", day(-10))
        buy!(world, security, quantity: "10", price: "100", date: day(-10))
        put_quotes!(security, [{day(-10), "100"}])
        sell!(world, security, quantity: "10", price: price, date: day(-4))

        view = view_over!([world.depot], [])
        metrics = RiskMetrics.for_portfolio(world.portfolio.id, [], as_of: @as_of, view: view.id)

        {name,
         {Decimal.to_string(metrics.max_drawdown["30d"].value, :normal),
          metrics.volatility["30d"].observations}}
      end

    assert read == for({name, _price, figures} <- table, do: {name, figures})
  end

  # Acceptance criteria (closing-act finding F2/F3, I1 under currency
  # conversion): a flat multi-currency portfolio whose walk leaves Decimal
  # division residue in a factor (0.999…9 at 34 places) still reads as flat —
  # volatility and drawdown "0.000000", no risk-adjusted-return number made
  # of rounding noise, and no "-0" drawdown left unrecovered: the drawdown is
  # exactly 0, so it names no peak, trough or recovery at all, and the basis
  # says so (#1343).
  test "I1 survives currency conversion: division residue is not a return" do
    for {ccy, rate} <- [{"USD", "3"}, {"CHF", "7"}], do: put_rate!(ccy, day(-150), rate)

    world = base_world()
    usd = create_security!(name: "Flat USD", ticker: "FUS", currency: "USD")
    chf = create_security!(name: "Flat CHF", ticker: "FCH", currency: "CHF")

    deposit!(world, "1000", day(-100))
    buy!(world, usd, quantity: "1", price: "33", date: day(-100))
    buy!(world, chf, quantity: "1", price: "14", date: day(-100))

    for {amount, offset} <- [
          {"7", -90},
          {"61", -80},
          {"999", -70},
          {"9001", -50},
          {"13", -40},
          {"88888", -30},
          {"3", -20},
          {"900001", -10},
          {"1", -3}
        ],
        do: deposit!(world, amount, day(offset))

    daily_closes(usd, -100, fn _ -> "100" end)
    daily_closes(chf, -100, fn _ -> "100" end)

    metrics = RiskMetrics.for_portfolio(world.portfolio.id, [usd.id, chf.id], as_of: @as_of)

    for window <- ~w(30d 90d 365d) do
      assert_decimal_text(metrics.volatility[window].value, "0.000000")
      assert_decimal_text(metrics.max_drawdown[window].value, "0.000000")

      assert %{peak_date: nil, trough_date: nil, recovery_date: nil} =
               metrics.max_drawdown[window]

      assert metrics.risk_adjusted_return[window].value == nil
    end

    assert metrics.computation_basis.gaps =~
             "A max_drawdown of exactly 0 carries null peak_date, trough_date and recovery_date"
  end

  # User story (FR-40, ADR-0047 §3 and §11, identity I7):
  # As the operator holding positions in several currencies,
  # I want the correlation matrix computed in my base currency,
  # so that two holdings sharing an FX leg show that shared movement.
  #
  # Acceptance criteria:
  # - A foreign (AUD) security whose AUD price never moves, held by a EUR
  #   portfolio,
  #   correlates exactly 1 with a EUR security that tracks the converted
  #   price: the matrix converted first.
  # - A security whose currency has no stored rate path is absent from the
  #   matrix and listed in `excluded`, never silently unconverted.
  test "I7: correlations convert to the base currency first, and exclude what cannot be converted" do
    world = base_world()
    usd = create_security!(name: "Dollar Co", ticker: "AUDC", currency: "AUD")
    tracker = create_security!(name: "Tracker Co", ticker: "TRK")
    no_rate = create_security!(name: "Franc Co", ticker: "CHFC", currency: "CHF")

    # EUR/AUD moves every day; 1 AUD = 1/rate EUR. The AUD rates are this
    # module's own: rates are unique per (base, quote, date), and another
    # async module storing the same day would wait on these rows (#1018).
    rate_of = fn offset -> Decimal.add(Decimal.new("1.1"), Decimal.div(offset + 100, 1000)) end
    for offset <- -100..0, do: put_rate!("AUD", day(offset), rate_of.(offset))

    daily_closes(usd, -100, fn _ -> "100" end)
    daily_closes(tracker, -100, fn offset -> Decimal.div(Decimal.new(100), rate_of.(offset)) end)
    daily_closes(no_rate, -100, fn offset -> "#{100 + rem(offset, 5)}" end)

    metrics =
      RiskMetrics.for_portfolio(world.portfolio.id, [usd.id, tracker.id, no_rate.id],
        as_of: @as_of
      )

    correlations = metrics.correlations
    assert correlations.security_ids == [usd.id, tracker.id]
    assert correlations.excluded == [%{security_id: no_rate.id, reason: "no_rate_path"}]

    [pair] = correlations.pairs
    assert {pair.security_id_a, pair.security_id_b} == {usd.id, tracker.id}
    assert pair.observations == 100
    assert_decimal_text(pair.value, "1.000000")
  end

  # Acceptance criteria (ADR-0047 §3, I7 — the conversion's edges):
  # - A GBX (pence) security converts through GBP × 100, as `Fx` resolves it.
  # - A close dated before its currency's first stored rate is not a point:
  #   the pair's overlap shrinks rather than reading an unconverted close.
  # - A portfolio whose BASE currency has no stored rate path cannot convert
  #   anything foreign: every foreign name is excluded, never unconverted. The
  #   names in its own currency need no rate and are correlated all the same.
  test "I7 at the edges: GBX through GBP, closes before the first rate, a base with no rate" do
    world = base_world()
    pence = create_security!(name: "Pence Co", ticker: "PNC", currency: "GBX")
    tracker = create_security!(name: "Sterling Tracker", ticker: "STR")

    # GBP rates only from day -80: the 20 earlier closes have no converted value.
    rate_of = fn offset -> Decimal.add(Decimal.new("0.8"), Decimal.div(offset + 100, 2000)) end
    for offset <- -80..0, do: put_rate!("GBP", day(offset), rate_of.(offset))

    daily_closes(pence, -100, fn _ -> "10000" end)

    daily_closes(tracker, -100, fn offset ->
      Decimal.div(Decimal.new(100), rate_of.(max(offset, -80)))
    end)

    %{correlations: correlations} =
      RiskMetrics.for_portfolio(world.portfolio.id, [pence.id, tracker.id], as_of: @as_of)

    [pair] = correlations.pairs
    assert pair.observations == 80
    assert_decimal_text(pair.value, "1.000000")

    # A CHF-based portfolio with no CHF rate stored: nothing converts.
    empty = Portfolixir.WorldFixtures.base_world(currency: "CHF")

    %{correlations: chf} =
      RiskMetrics.for_portfolio(empty.portfolio.id, [pence.id, tracker.id], as_of: @as_of)

    assert chf.security_ids == []
    assert Enum.map(chf.excluded, & &1.security_id) == [pence.id, tracker.id]

    # Two CHF securities, the second always at twice the first's close.
    own = create_security!(name: "Franc One", ticker: "FR1", currency: "CHF")
    twice = create_security!(name: "Franc Two", ticker: "FR2", currency: "CHF")
    daily_closes(own, -90, fn offset -> "#{100 + rem(offset, 5)}" end)
    daily_closes(twice, -90, fn offset -> "#{200 + 2 * rem(offset, 5)}" end)

    %{correlations: chf} =
      RiskMetrics.for_portfolio(empty.portfolio.id, [own.id, twice.id], as_of: @as_of)

    assert {chf.security_ids, chf.excluded} == {[own.id, twice.id], []}
    [pair] = chf.pairs
    assert pair.observations == 90
    assert_decimal_text(pair.value, "1.000000")
  end

  # User story (ADR-0028 §2; ADR-0047 §3):
  # As the operator holding a share that was split,
  # I want its correlation read over split-adjusted closes,
  # so that the day the price fell to a tenth is no day the share fell.
  #
  # Acceptance criteria:
  # - Two holdings whose closes, stored as traded, move alike day by day, one
  #   split 10 for 1 halfway: the pair correlates at exactly 1.
  test "a split between two holdings that move alike leaves their correlation at 1" do
    world = base_world()
    split = create_security!(name: "Split Co", ticker: "SPL")
    steady = create_security!(name: "Steady Co", ticker: "STY")
    deposit!(world, "5000", day(-90))
    buy!(world, split, quantity: "1", price: "1000", date: day(-90))
    buy!(world, steady, quantity: "10", price: "100", date: day(-90))
    split!(split, day(-45), {10, 1})

    close = fn offset -> 100 + rem(offset, 5) end
    daily_closes(steady, -90, close)
    daily_closes(split, -90, &if(&1 < -45, do: 10 * close.(&1), else: close.(&1)))

    %{correlations: %{pairs: [pair]}} =
      RiskMetrics.for_portfolio(world.portfolio.id, [split.id, steady.id], as_of: @as_of)

    assert pair.observations == 90
    assert_decimal_text(pair.value, "1.000000")
  end

  # Acceptance criteria (ADR-0047 §9):
  # - The figures ride the existing risk read, scoped by the view the lens
  #   honours, over the lens's own Top-N.
  test "the risk lens carries the metrics over its own Top-N" do
    world = base_world()
    a = create_security!(name: "Alpha", ticker: "ALP")
    b = create_security!(name: "Beta", ticker: "BET")
    deposit!(world, "2000", day(-90))
    buy!(world, a, quantity: "10", price: "100", date: day(-90))
    buy!(world, b, quantity: "5", price: "100", date: day(-90))
    daily_closes(a, -90, fn offset -> "#{100 + rem(offset, 3)}" end)
    daily_closes(b, -90, fn offset -> "#{100 - rem(offset, 4)}" end)

    risk = Risk.for_portfolio(world.portfolio.id, as_of: @as_of)

    assert risk.metrics.correlations.security_ids == Enum.map(risk.top_holdings, & &1.security_id)
    assert risk.metrics.as_of == @as_of
    refute risk.metrics.volatility["90d"].insufficient_data
    assert risk.metrics.volatility["90d"].required == 20
  end
end
