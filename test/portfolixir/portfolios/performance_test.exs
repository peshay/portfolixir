defmodule Portfolixir.Portfolios.PerformanceTest do
  # The return of a portfolio over a period: the daily chain, what counts as an
  # external flow, the currencies and the money figures beside it.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1, digits: 2]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      book!: 3,
      book_cash!: 4,
      book_cash!: 5,
      book_days!: 3,
      bucket!: 1,
      buy!: 3,
      create_security!: 0,
      create_security!: 1,
      deposit!: 3,
      deposit!: 4,
      deliver_untraded!: 4,
      further_depot: 2,
      put_quotes!: 2,
      put_rate!: 3,
      security_transfer!: 6,
      sell!: 3,
      view!: 2,
      view_over!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Ledger
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Benchmark

  # 1000 paid in and put into 10 units at 100 on `date`.
  defp invested!(date) do
    world = base_world()
    fund = create_security!()
    deposit!(world, "1000", date)
    buy!(world, fund, quantity: "10", price: "100", date: date)
    Map.put(world, :fund, fund)
  end

  defp performance!(world, opts) do
    {:ok, result} = Performance.for_portfolio(world.portfolio.id, opts)
    result
  end

  # User story:
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want the portfolio's true time-weighted return (TTWROR) like Portfolio
  # Performance computes it,
  # so that I can judge my investments' performance independently of when I
  # deposited or withdrew money.
  #
  # Acceptance criteria:
  # - Daily returns chain geometrically; a deposit on the way is no return.
  # - The series holds every day, and its last cumulative return is the
  #   period's.
  # - The money-weighted return is solved from the same flows and end value.
  test "chains the daily returns and neutralises deposits" do
    world = invested!(~D[2026-01-01])

    put_quotes!(world.fund, [
      {~D[2026-01-01], "100"},
      {~D[2026-01-10], "120"},
      {~D[2026-01-20], "130"}
    ])

    deposit!(world, "600", ~D[2026-01-11])
    buy!(world, world.fund, quantity: "5", price: "120", date: ~D[2026-01-11])

    result = performance!(world, today: ~D[2026-01-20])

    # 1.2 * (130/120) - 1; weighted by the money it would differ.
    assert digits(result.ttwror, 6) == "0.3"
    assert_decimal(result.net_external_flows, "1600")
    assert_decimal(result.start_value, "0")
    assert_decimal(result.end_value, "1950")
    assert length(result.series) == 20
    assert Decimal.equal?(List.last(result.series).cumulative_ttwror, result.ttwror)
    assert Decimal.positive?(result.irr)
  end

  # User story:
  # As a maintainer with holdings in other currencies, one of them quoted in
  # London pence,
  # I want the daily walk to value them and their cash through the stored
  # EUR-hub rates of each day,
  # so that my TTWROR holds both the price moves and the moves of the rate.
  #
  # Acceptance criteria:
  # - Each day counts its own rate, so a move of the rate alone is return; a
  #   deposit is a flow at its day's rate.
  # - Pence convert through the pound times 100, and a rate stored before the
  #   first day is carried in.
  # - Without a rate the position and its deposit count 0 (ADR-0010), and the
  #   read still answers.
  test "values each day at the exchange rate of the day" do
    day = &Date.new!(2024, 5, &1)

    # One euro in dollars, in pounds.
    put_rate!("USD", day.(7), "1.25")
    put_rate!("USD", day.(25), "1.20")
    put_rate!("GBP", day.(5), "0.80")

    # The account's and the fund's currency, the deposit, the buy, the closes;
    # then the flows, the end value and the return.
    table = [
      # 800 EUR in; 960 after the price, 1000 after the rate.
      {"dollars", "USD", "1000", {"10", "100"}, [{day.(7), "100"}, {day.(15), "120"}],
       {"800", "1000", "0.25"}},
      # 100,000 pence are 1250 EUR; 60,000 and 50,000 in cash are 1375.
      {"pence", "GBX", "100000", {"100", "500"}, [{day.(7), "500"}, {day.(10), "600"}],
       {"1250", "1375", "0.1"}},
      {"francs, without a rate", "CHF", "1000", {"10", "100"}, [{day.(7), "100"}],
       {"0", "0", "0"}}
    ]

    read =
      for {name, currency, paid_in, {quantity, price}, closes, _figures} <- table do
        world = base_world(cash_currency: currency)
        fund = create_security!(currency: currency)
        put_quotes!(fund, closes)
        deposit!(world, paid_in, day.(7), currency: currency)

        buy!(world, fund, quantity: quantity, price: price, date: day.(7), currency: currency)

        result = performance!(world, today: day.(25))

        {name, result.base_currency,
         {digits(result.net_external_flows), digits(result.end_value), digits(result.ttwror, 6)}}
      end

    assert read ==
             for({name, _, _, _, _, figures} <- table, do: {name, "EUR", figures})
  end

  # User story (#444, ADR-0019):
  # As a local portfolio maintainer,
  # I want the performance of a chosen view (a slice of my holdings), while the
  # default stays my whole-portfolio TTWROR,
  # so that I can judge a slice on its own, with money crossing the view's edge
  # treated as a deposit to the slice or a withdrawal from it.
  #
  # Acceptance criteria:
  # - A view of everything reads what no view reads.
  # - A view that leaves a fund out reads its own return, and a buy of that
  #   fund with the view's cash is an outflow.
  test "a view reads its own return, and what leaves it is an outflow" do
    world = invested!(~D[2026-01-01])
    other = create_security!(name: "Other ETF", ticker: "OTH")
    deposit!(world, "1000", ~D[2026-01-01])
    buy!(world, other, quantity: "10", price: "100", date: ~D[2026-01-01])
    put_quotes!(world.fund, [{~D[2026-01-01], "100"}, {~D[2026-01-10], "120"}])
    put_quotes!(other, [{~D[2026-01-01], "100"}, {~D[2026-01-10], "100"}])

    left_out = bucket!("Left out")
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, other, [left_out.id])
    without_other = view!("Without the other", :all)
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), without_other, [], [left_out.id])

    whole = performance!(world, today: ~D[2026-01-10])
    everything = performance!(world, today: ~D[2026-01-10], view: view!("Everything", :all).id)
    scoped = performance!(world, today: ~D[2026-01-10], view: without_other.id)

    assert MemoProbe.figures(everything) == MemoProbe.figures(whole)

    # 2000 in, 1200 and 1000 at the end.
    assert digits(whole.ttwror, 6) == "0.1"
    assert_decimal(whole.net_external_flows, "2000")

    # 2000 in and 1000 out for the other fund; 1000 became 1200.
    assert digits(scoped.ttwror, 6) == "0.2"
    assert_decimal(scoped.net_external_flows, "1000")
    assert_decimal(scoped.end_value, "1200")
  end

  # User story (ADR-0019):
  # As a local portfolio maintainer reading a view that holds one position,
  # I want units that reach it from outside the view to count as money paid in,
  # so that the slice's return is not credited with what I added to it.
  #
  # Acceptance criteria:
  # - A delivery, and units moved in from a depot outside the view, come in at
  #   the day's close, whatever amount the transfer was booked with.
  # - A buy paid from cash outside the view comes in at what it cost, fee included.
  test "units that enter a view are an inflow" do
    day = ~D[2026-01-01]

    # 5 units arrive while the fund stands at 100; it closes at 120 on the last
    # day.
    table = [
      {"a delivery", fn world, fund -> deliver_untraded!(world, fund, "5", date: day) end,
       {"500", "0.2", "600"}},
      # 500 against 410, then 100 to 120.
      {"a buy with cash from outside the view",
       fn world, fund -> buy!(world, fund, quantity: "5", price: "80", fees: "10", date: day) end,
       {"410", "0.463415", "600"}},
      {"a transfer from a depot outside the view",
       fn world, fund ->
         outside = add_depot(world.portfolio, depot_name: "Outside", cash_name: "Outside")
         deliver_untraded!(Map.merge(world, outside), fund, "5", date: day)

         book!(world, "security_transfer",
           securities_account_id: outside.depot.id,
           counter_securities_account_id: world.depot.id,
           security_id: fund.id,
           date: day,
           quantity: "5",
           gross_amount: "400"
         )
       end, {"500", "0.2", "600"}}
    ]

    read =
      for {name, arrive!, _figures} <- table do
        world = base_world()
        fund = create_security!()
        put_quotes!(fund, [{~D[2025-12-31], "100"}, {~D[2026-01-10], "120"}])
        inside = bucket!("Inside")
        :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, fund, [inside.id])
        arrive!.(world, fund)

        result = performance!(world, today: ~D[2026-01-10], view: view!("Inside", [inside]).id)

        {name,
         {digits(result.net_external_flows), digits(result.ttwror, 6), digits(result.end_value)}}
      end

    assert read == for({name, _arrive!, figures} <- table, do: {name, figures})
  end

  # User story (#1706; ADR-0010, amendment of 2026-12-25):
  # As a local portfolio maintainer reading a view of a depot without its cash
  # account, or a portfolio I take money out of,
  # I want what goes out to count at the end of its day and what comes in at
  # its start,
  # so that a sale reads what the shares earned until then, and never as a
  # total loss.
  #
  # Acceptance criteria:
  # - The view reads a sale as the whole portfolio does: sold whole at a loss
  #   or at a gain, in part, and beside a purchase paid from its proceeds.
  # - The flows of one day are netted first: 1,100 from a sale that buys shares
  #   for 1,100 the same day is no money in and none out.
  # - A removal of half the portfolio is judged against what was there while the
  #   prices moved.
  # - A total loss booked out at 0 still reads -100 %.
  # - The money result is the same on either rule. The read over all portfolios
  #   and the portfolio's side of the benchmark comparison say the same return.
  #
  # Each world holds ten shares bought at 100, the cash left over, and on the
  # 10th the row's bookings; the view holds the depot alone.
  test "what comes in counts at the day's start, what goes out at its end" do
    last = ~D[2026-01-10]
    buy_other = fn units -> &buy!(&1, &1.other, quantity: units, price: "110", date: last) end

    # The deposit, the day's bookings in the fund, what else is booked, and the
    # return of the portfolio, the return of the view and the view's result.
    table = [
      {"all sold at a loss", "1000", [sell: {"10", "90"}], nil, {"-0.1", "-0.1", "-100"}},
      {"all sold at a gain", "1000", [sell: {"10", "110"}], nil, {"0.1", "0.1", "100"}},
      # 660 held and 440 out, of 1,000.
      {"a part sold", "1000", [close: "110", sell: {"4", "110"}], nil, {"0.1", "0.1", "100"}},
      # 550 held and 550 out, of 1,000.
      {"all sold, half of it spent", "1000", [sell: {"10", "110"}], buy_other.("5"),
       {"0.1", "0.1", "100"}},
      # 1,100 held, of 1,000: not 2,200 of 2,100.
      {"all sold, all of it spent", "1000", [sell: {"10", "110"}], buy_other.("10"),
       {"0.1", "0.1", "100"}},
      # 1,100 held and 1,000 out, of 2,000.
      {"half the portfolio removed", "2000", [close: "110"],
       &book_cash!(&1, "removal", "1000", last), {"0.05", "0.1", "100"}},
      {"all booked out at 0", "1000", [deliver_out: {"10", "0"}], nil, {"-1", "-1", "-1000"}}
    ]

    read =
      for {name, deposit, days, book_more!, _figures} <- table do
        world = base_world(name: name)
        fund = create_security!()
        world = Map.put(world, :other, create_security!(name: "Other ETF", ticker: "OTH"))

        first = {~D[2026-01-01], deposit: deposit, buy: {"10", "100"}, close: "100"}
        book_days!(world, fund, [first, {last, days}])
        book_more! && book_more!.(world)

        view = view_over!([world.depot], [])
        whole = performance!(world, today: last)
        scoped = performance!(world, today: last, view: view.id)

        {:ok, across} = Performance.for_view(view.id, today: last)

        {:ok, compared} =
          Benchmark.for_view(view.id, {:rate, Decimal.new(0)}, today: last, period: "max")

        assert {name, across.ttwror} == {name, scoped.ttwror}
        assert {name, compared.bought_once.portfolio_ttwror} == {name, scoped.ttwror}

        {name, {digits(whole.ttwror, 6), digits(scoped.ttwror, 6), digits(scoped.result)}}
      end

    assert read == for({name, _, _, _, figures} <- table, do: {name, figures})
  end

  # User story (#1706; ADR-0010, amendment of 2026-12-25):
  # As a local portfolio maintainer who buys and sells the same shares on one
  # day, in a view of the depot without its cash account,
  # I want the purchase to count as money that came in,
  # so that the day reads what it earned on that money, and never as a total
  # loss that stays in the chained return for good.
  #
  # Acceptance criteria:
  # - A sale of units that came in the same day pays for no purchase of the day:
  #   both count in full, whatever else the view holds.
  # - Units held at the open go first, per depot, after a split of the day; only
  #   what is sold beyond them came in that day, and never more than came in.
  # - Units delivered in and out are read as units bought and sold.
  # - Units bought in one depot of the view, moved to another and sold there came
  #   in that day. The depots of a move count as one depot, and no others do.
  # - The whole portfolio, whose trades are no flows, reads what the day earned on
  #   all its money.
  #
  # Each world pays in 5,000 and buys at 100 on the 1st. Still stays at 100,
  # Moving closes at the last day's price; the view holds the world's depots.
  test "units that come in and go out on one day pay for no purchase of the day" do
    {first, last} = {~D[2026-01-01], ~D[2026-01-10]}

    trip = fn units, price -> [buy: {units, "100"}, sell: {units, price}] end

    # Units of Still and of Moving held at the open, the day's bookings in
    # Moving, and the return of the view, its result, the portfolio's return.
    table = [
      {"nothing else, at a loss", {"0", "0"}, trip.("10", "90"), {"-0.1", "-100", "-0.02"}},
      {"nothing else, at a gain", {"0", "0"}, trip.("10", "110"), {"0.1", "100", "0.02"}},
      # 100 held and 900 out, of 1,100.
      {"beside 100, at a loss", {"1", "0"}, trip.("10", "90"), {"-0.090909", "-100", "-0.02"}},
      {"beside 100, at a gain", {"1", "0"}, trip.("10", "110"), {"0.090909", "100", "0.02"}},
      {"beside 1,000, at a loss", {"10", "0"}, trip.("10", "90"), {"-0.05", "-100", "-0.02"}},
      {"beside 1,000, at a gain", {"10", "0"}, trip.("10", "110"), {"0.05", "100", "0.02"}},
      # Seven of the twelve came in that day: 330 held and 770 out, of 500 and 450.
      {"twelve sold of five and ten", {"0", "5"},
       [close: "110", buy: {"10", "100"}, sell: {"12", "110"}], {"0.157895", "150", "0.03"}},
      # Twelve held after the split: none of the ten sold came in that day.
      # 1,210 held, of 600 and 450.
      {"a split two for one before the trades", {"0", "6"},
       [close: "55", split: {2, 1}, buy: {"20", "50"}, sell: {"10", "55"}],
       {"0.152381", "160", "0.032"}},
      # 220 of the 1,320 is a sale of what is not there: 780 held and 1,100 out,
      # of 1,000 and 780.
      {"two more sold than there were", {"10", "0"},
       [close: "110", buy: {"10", "100"}, sell: {"12", "110"}], {"0.05618", "100", "0.02"}},
      {"delivered in, then sold", {"1", "0"}, [deliver_in: {"10", "100"}, sell: {"10", "110"}],
       {"0.090909", "100", "0.016667"}},
      {"bought, then delivered out", {"1", "0"}, [buy: {"10", "100"}, deliver_out: {"10", "90"}],
       {"-0.090909", "-100", "-0.02"}},
      # The one row in which the units are a flow of the whole portfolio, both ways.
      {"delivered in, then out", {"1", "0"},
       [deliver_in: {"10", "100"}, deliver_out: {"10", "90"}], {"-0.090909", "-100", "-0.016667"}}
    ]

    read =
      for {name, held, days, _figures} <- table do
        world = same_day_world!(name, held, first)
        book_days!(world, world.moving, [{last, days}])
        same_day_figures(name, world, [world.depot], last)
      end

    assert read == for({name, _, _, figures} <- table, do: {name, figures})

    # Ten bought in the first depot, moved along `path` and sold from its end.
    moved = fn path, units, price ->
      fn world ->
        buy!(world, world.moving, quantity: "10", price: "100", date: last)

        seller =
          for next <- path, reduce: world do
            from ->
              security_transfer!(world, from.depot, world[next].depot, world.moving, "10", last)
              world[next]
          end

        sell!(seller, world.moving, quantity: units, price: price, date: last)
      end
    end

    # The view's further depots, the Moving held in the second, which close at 110.
    more_depots = [
      # They are none of the ten bought and sold in the first: 1,100 held and
      # 1,100 out, of 1,000 and 1,000.
      {"a depot that sells none", "10", &book_days!(&1, &1.moving, [{last, trip.("10", "110")}]),
       {"0.1", "200", "0.04"}},
      # Moved to the first and sold there, they came into the view on no such day
      # and pay for five Still: 500 held and 600 out, of 1,000.
      {"units moved between them, then sold", "10",
       fn world ->
         security_transfer!(world, world.second.depot, world.depot, world.moving, "10", last)
         sell!(world, world.moving, quantity: "10", price: "110", date: last)
         buy!(world, world.still, quantity: "5", price: "100", date: last)
       end, {"0.1", "100", "0.02"}},
      {"bought, moved, sold at a loss", "0", moved.([:second], "10", "90"),
       {"-0.1", "-100", "-0.02"}},
      {"bought, moved, sold at a gain", "0", moved.([:second], "10", "110"),
       {"0.1", "100", "0.02"}},
      {"moved on through a third", "0", moved.([:third, :second], "10", "90"),
       {"-0.1", "-100", "-0.02"}},
      # As in one depot: seven of the twelve came in that day.
      {"twelve sold where five were held", "5", moved.([:second], "12", "110"),
       {"0.157895", "150", "0.03"}},
      # The ten held in the second are not among them: 1,100 held and 1,100 out,
      # of 1,000 and 1,000.
      {"moved past a depot that sells none", "10", moved.([:third], "10", "110"),
       {"0.1", "200", "0.04"}}
    ]

    read =
      for {name, held, book!, _figures} <- more_depots do
        world = same_day_world!(name, {"0", "0"}, first)
        [second, third] = for title <- ~w(Second Third), do: further_depot(world, title)
        in_second = [quantity: held, price: "100", date: first]
        if held != "0", do: buy!(second, world.moving, in_second)
        put_quotes!(world.moving, [{last, "110"}])
        book!.(Map.merge(world, %{second: second, third: third}))
        same_day_figures(name, world, [world.depot, second.depot, third.depot], last)
      end

    assert read == for({name, _, _, figures} <- more_depots, do: {name, figures})
  end

  defp same_day_world!(name, {still, moving}, date) do
    world = base_world(name: name)
    deposit!(world, "5000", date)

    for {key, units} <- [still: still, moving: moving], into: world do
      security = create_security!(name: "Share #{key}", ticker: nil)
      put_quotes!(security, [{date, "100"}])
      if units != "0", do: buy!(world, security, quantity: units, price: "100", date: date)
      {key, security}
    end
  end

  defp same_day_figures(name, world, depots, last) do
    whole = performance!(world, today: last)
    view = view_over!(depots, [])
    scoped = performance!(world, today: last, view: view.id)
    {:ok, across} = Performance.for_view(view.id, today: last)
    assert {name, across.ttwror} == {name, scoped.ttwror}
    {name, {digits(scoped.ttwror, 6), digits(scoped.result), digits(whole.ttwror, 6)}}
  end

  # User story (#568, ADR-0034):
  # As a local portfolio maintainer,
  # I want net invested capital, the wealth multiple and the period MWR
  # next to TTWROR and IRR,
  # so that a cumulative TTWROR in the thousands cannot read as a wealth
  # multiple it is not: the real "my money xN" sits right beside it.
  #
  # Acceptance criteria:
  # - `invested_capital` = opening value + net external period flows, both
  #   also exposed separately (two labeled numbers, ADR-0034 §3).
  # - `wealth_multiple` = end value / invested capital.
  # - `irr` is the money-weighted rate of a year; `mwr` the rate of the period
  #   that solves the same flows, equal to it over exactly one year. Over a
  #   shorter window it is what the window made, not a year of such windows.
  test "derives invested capital, wealth multiple, IRR and period MWR" do
    world = invested!(~D[2025-06-13])
    put_quotes!(world.fund, [{~D[2025-06-13], "100"}, {~D[2026-06-13], "110"}])

    result = performance!(world, today: ~D[2026-06-13])

    assert_decimal(result.invested_capital, "1000")
    assert_decimal(result.wealth_multiple, "1.1")
    assert {digits(result.irr, 6), digits(result.mwr, 6)} == {"0.1", "0.1"}
  end

  test "a short window's MWR is the return of the window, not of a year" do
    world = invested!(~D[2025-12-01])
    put_quotes!(world.fund, [{~D[2025-12-01], "100"}, {~D[2026-04-01], "105"}])

    ytd = performance!(world, today: ~D[2026-04-01], period: "ytd")

    # The opening value and the period's flows stay two numbers.
    assert_decimal(ytd.start_value, "1000")
    assert_decimal(ytd.net_external_flows, "0")
    assert_decimal(ytd.invested_capital, "1000")
    assert_decimal(ytd.wealth_multiple, "1.05")

    # 5 % in 90 days; over a year it would read about 21.9 %.
    assert digits(ytd.mwr, 6) == "0.05"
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
    world = invested!(~D[2025-12-01])

    for {today, close, move, irr} <- [
          {~D[2026-01-02], "102.5", "0.025", nil},
          {~D[2026-01-02], "95", "-0.05", "-0.999999"},
          {~D[2026-01-04], "90", "-0.1", "-0.999997"},
          {~D[2026-01-07], "113", "0.13", nil},
          {~D[2026-01-08], "113", "0.13", "584.681756"},
          {~D[2026-01-08], "70", "-0.3", "-0.999999"}
        ] do
      put_quotes!(world.fund, [{~D[2025-12-31], "100"}, {today, close}])
      ytd = performance!(world, today: today, period: "ytd")

      assert {today, close, digits(ytd.mwr), digits(ytd.ttwror, 6), digits(ytd.irr)} ==
               {today, close, move, move, irr}
    end
  end

  # User story:
  # As the operator reading a view, or a portfolio, that held money on only a
  # few days of the period,
  # I want no period MWR, and why there is none,
  # so that a position up 1 % after three days never stands as +224.6 %, nor
  # one up 6 % as +98,647.8 %.
  #
  # Acceptance criteria (ADR-0034 §2 and its amendment of 2026-12-24:
  # annualizing a short window explodes the figure, and so does stretching
  # three days over a year to date):
  # - A view whose first position was bought three days before the window's
  #   end at 100 and stands at 101 or 106 reads its result and its TTWROR
  #   beside a null mwr, for days_without_money; the irr is the year's rate,
  #   null above 1000.
  # - So does a portfolio paid out before the window's end, whatever the
  #   price it was sold at.
  # - computation_basis.gaps names the case, so the null is no riddle.
  test "a window with money on a few of its days states no period MWR, and why" do
    world = invested!(~D[2025-01-02])
    young = create_security!(name: "Young Fund", ticker: "YNG")
    deposit!(world, "1000", ~D[2025-01-02])
    buy!(world, young, quantity: "10", price: "100", date: ~D[2025-12-19])
    put_quotes!(young, [{~D[2025-12-19], "100"}])

    bucket = bucket!("Young")
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, young, [bucket.id])
    view = view!("Young", [bucket])

    for {close, result, ttwror, irr} <- [
          {"101", "10", "0.01", "2.355576"},
          {"106", "60", "0.06", nil}
        ] do
      put_quotes!(young, [{~D[2025-12-22], close}])
      {:ok, ytd} = Performance.for_view(view.id, today: ~D[2025-12-22], period: "ytd")

      assert_decimal(ytd.start_value, "0")
      assert_decimal(ytd.result, result)
      assert_decimal(ytd.ttwror, ttwror)

      assert {close, digits(ytd.irr), ytd.mwr, ytd.mwr_reason} ==
               {close, irr, nil, :days_without_money}

      gaps = ytd.computation_basis.gaps

      assert gaps =~
               "mwr alone is null, with mwr_reason days_without_money, in a window under a year"

      # The row at 106: both are null, and the reason is not the solver's.
      assert gaps =~
               "or days_without_money where the year's rate lies above 1000 and the window had " <>
                 "such days"
    end

    # 1000 at the year's end, sold on 3 January and paid out on 5 January.
    for {price, proceeds} <- [
          {"110", "1100"},
          {"112", "1120"},
          {"113", "1130"},
          {"75", "750"},
          {"70", "700"}
        ] do
      out = invested!(~D[2025-12-01])
      sell!(out, out.fund, quantity: "10", price: price, date: ~D[2026-01-03])
      book_cash!(out, "removal", proceeds, ~D[2026-01-05])

      ytd = performance!(out, today: ~D[2026-01-07], period: "ytd")
      assert {price, ytd.mwr, ytd.mwr_reason} == {price, nil, :days_without_money}
    end
  end

  # User story (#568, ADR-0034 §3):
  # As a local portfolio maintainer,
  # I want each cash booking read for what it is, my money or its earnings,
  # so that a correction of the balance is no gain, a dividend is no deposit,
  # and a multiple never stands where there is nothing to divide by.
  #
  # Acceptance criteria:
  # - A removal and the jump of a stated balance are external flows; a fee and
  #   a dividend are return.
  # - The wealth multiple is rounded to four places, half up: 1000 grown by
  #   0.05 is 1.00005 of itself and reads 1.0001, by 0.04 it reads 1.
  # - There is no wealth multiple where the capital paid in is 0, nor where the
  #   end value is negative.
  # - An empty portfolio has no series, no rate and no multiple.
  test "a cash booking is a flow or a return" do
    day = ~D[2026-01-05]

    # After 1000 paid in; then the flows, the end value, the return and the
    # multiple.
    table = [
      {"a removal", &book_cash!(&1, "removal", "1000", day), {"0", "0", "0", nil}},
      {"a stated balance",
       fn world ->
         stated = %{"date" => "2026-01-05", "amount" => "1500"}
         {:ok, _anchor} = Ledger.set_cash_balance(Actor.owner_ui(), world.cash, stated)
       end, {"1500", "1500", "0", "1"}},
      {"a dividend", &book_cash!(&1, "dividend", "50", day, security_id: create_security!().id),
       {"1000", "1050", "0.05", "1.05"}},
      {"an interest of half a step", &book_cash!(&1, "interest", "0.05", day),
       {"1000", "1000.05", "0.00005", "1.0001"}},
      {"an interest of less than half a step", &book_cash!(&1, "interest", "0.04", day),
       {"1000", "1000.04", "0.00004", "1"}},
      # 1000 becomes -500.
      {"a fee above the balance", &book_cash!(&1, "fee", "1500", day),
       {"1000", "-500", "-1.5", nil}}
    ]

    read =
      for {name, book!, _figures} <- table do
        world = base_world()
        deposit!(world, "1000", ~D[2026-01-01])
        book!.(world)
        result = performance!(world, today: ~D[2026-01-10])

        assert Decimal.equal?(result.invested_capital, result.net_external_flows)

        {name,
         {digits(result.net_external_flows), digits(result.end_value), digits(result.ttwror),
          digits(result.wealth_multiple)}}
      end

    assert read == for({name, _book!, figures} <- table, do: {name, figures})
  end

  # User story (AGENTS.md, "Every metric documents its computation basis"):
  # As the agent reading a year's result,
  # I want to be told that a holding without a price counts zero,
  # so that I do not report its first quote as money earned.
  #
  # Acceptance criteria:
  # - 4 units delivered without a price before the period and first quoted at 50
  #   inside it add 200 to the period's result.
  # - The basis says how a holding without a price is counted.
  test "a holding's first price inside the period is result, and the basis says so" do
    world = base_world()
    unpriced = create_security!()
    deposit!(world, "1000", ~D[2025-01-02])
    deliver_untraded!(world, unpriced, "4", date: ~D[2025-01-02])
    put_quotes!(unpriced, [{~D[2026-05-04], "50"}])

    result = performance!(world, today: ~D[2026-08-12], period: "1y")

    assert_decimal(result.start_value, "1000")
    assert_decimal(result.result, "200")

    assert result.computation_basis.assumptions =~
             "no price on a day counts zero on that day, so its first price enters result"
  end

  test "an empty portfolio has no series, no rate and no multiple" do
    result = performance!(base_world(), today: ~D[2026-01-20])

    assert result.series == []
    assert {result.irr, result.mwr, result.wealth_multiple} == {nil, nil, nil}
    assert result.mwr_reason == :too_few_cashflows
    assert_decimal(result.invested_capital, "0")
  end

  # User story:
  # As a maintainer whose import once stored a typo in a date,
  # I want such a booking applied on the first plausible day and named,
  # so that my series does not walk centuries and I can correct the booking.
  test "applies implausibly dated bookings on the first plausible day" do
    world = base_world()

    # Year 0219 for 2019 would be some 660,000 days. Every writer refuses the
    # date since E25 S4 (F70): the row is one an older release stored.
    removal = book_cash!(world, "removal", "300", ~D[2019-03-07])
    overwrite!(removal, date: ~D[0219-03-07])
    deposit!(world, "1000", ~D[2026-01-01])

    result = performance!(world, today: ~D[2026-01-10])

    assert result.start_date == ~D[2026-01-01]
    assert length(result.series) == 10
    assert result.suspect_dates == [~D[0219-03-07]]
    # Both flows land on the first day, no return.
    assert_decimal(result.end_value, "700")
    assert_decimal(result.net_external_flows, "700")
    assert_decimal(result.ttwror, "0")
  end

  # A century's slip in the only booking of a new portfolio.
  test "a portfolio with implausibly dated bookings alone is walked from today" do
    world = base_world()
    deposit!(world, "1000", ~D[1965-03-01])

    result = performance!(world, today: ~D[2026-01-10])

    assert {result.start_date, length(result.series)} == {~D[2026-01-10], 1}
    assert result.suspect_dates == [~D[1965-03-01]]
    assert_decimal(result.end_value, "1000")
    assert_decimal(result.net_external_flows, "1000")
    assert_decimal(result.ttwror, "0")
  end

  # User story:
  # As a maintainer whose account was overdrawn for a while,
  # I want a day that starts with nothing invested, or less, to add no return,
  # so that a fee on an empty account does not explode the chain.
  test "a day whose return base is zero or negative adds no return" do
    world = base_world()
    deposit!(world, "100", ~D[2026-01-01])
    book_cash!(world, "removal", "100", ~D[2026-01-02])
    # From 0 to -50, then from -50 to -150, a factor of 3.
    book_cash!(world, "fee", "50", ~D[2026-01-03])
    book_cash!(world, "fee", "100", ~D[2026-01-04])

    result = performance!(world, today: ~D[2026-01-05])

    assert_decimal(result.end_value, "-150")
    assert_decimal(result.ttwror, "0")
  end

  # User story (#1710; ADR-0010, amendment of 2026-12-25):
  # As a maintainer whose account is overdrawn or whose shares are sold short,
  # I want a day that opens below zero to add no return, whatever comes in on it,
  # so that paying a debt back never reads as a total loss.
  #
  # Acceptance criteria:
  # - An overdraft repaid with more than was owed, a short covered in a view of
  #   the depot, and one covered with more than was short add nothing.
  # - The opening value counts the day's own price for shares without a close.
  # - The return goes on with the next day that opens above zero.
  # - A day that opens at zero has its return, as a first day has.
  #
  # Each world opens the 2nd as the row says. On the 3rd it holds something, and
  # on the 4th that earns the row's return; the share closes at 100, 110 and 121.
  test "a day that opens below zero adds no return, whatever comes in on it" do
    [first, second, third, last] = for day <- 1..4, do: Date.new!(2026, 1, day)

    in_cash = fn day_one, day_two ->
      fn world, _share ->
        for {date, bookings} <- [{first, day_one}, {second, day_two}],
            {type, amount} <- bookings,
            do: book_cash!(world, to_string(type), amount, date)

        deposit!(world, "100", third)
        book_cash!(world, "interest", "10", last)
      end
    end

    in_shares = fn days ->
      fn world, share ->
        put_quotes!(share, [{first, "100"}, {second, "110"}, {last, "121"}])
        book_days!(world, share, Enum.zip([first, second, third], days))
      end
    end

    # What is booked, whether the figures are the depot's alone, and the return,
    # the result and the end value.
    table = [
      {"an overdraft repaid, 5 of it a fee", in_cash.([removal: "900"], deposit: "905", fee: "5"),
       :whole, {"0.1", "5", "110"}},
      {"a short covered",
       in_shares.([[sell: {"5", "100"}], [buy: {"5", "110"}], [buy: {"1", "110"}]]), :depot,
       {"0.1", "-39", "121"}},
      # 660 came in, 500 of it owed, for one share worth 110.
      {"one more bought than was short",
       in_shares.([[sell: {"5", "100"}], [buy: {"6", "110"}], []]), :depot,
       {"0.1", "-39", "121"}},
      # Ten shares at 100 against a debt of 500. The one bought at 40 on the 2nd
      # says what the ten are worth, 400, and the 4 of interest are no return.
      {"shares re-priced below the debt",
       fn world, share ->
         book_cash!(world, "removal", "500", first)
         deposit!(world, "1000", first)
         buy!(world, share, quantity: "10", price: "100", date: first)
         buy!(world, share, quantity: "1", price: "40", date: second)
         deposit!(world, "500", second)
         book_cash!(world, "interest", "4", second)
         book_cash!(world, "interest", "40.4", last)
       end, :whole, {"0.1", "-555.6", "444.4"}},
      # The ten bought at 100 close at 110 on the first day already.
      {"a day that opens at zero", in_shares.([[], [buy: {"10", "100"}], []]), :depot,
       {"0.21", "210", "1210"}}
    ]

    read =
      for {name, book!, scope, _figures} <- table do
        world = base_world(name: name)
        book!.(world, create_security!(name: "Share", ticker: nil))
        view = if scope == :depot, do: view_over!([world.depot], []).id
        result = performance!(world, today: last, view: view)
        {name, {digits(result.ttwror, 6), digits(result.result), digits(result.end_value)}}
      end

    assert read == for({name, _, _, figures} <- table, do: {name, figures})
  end

  # User story (#563):
  # As a local portfolio maintainer,
  # I want the performance over a named period, a single year or a range of
  # dates of my own,
  # so that I can answer "how was 2025?" without reading it off the max chart.
  #
  # Acceptance criteria:
  # - A period chains only its own days, from the value just before it.
  # - Its ends are clamped to the history and to today.
  # - A period without a walked day is empty: no dates, no figure carried in.
  # - An unknown period and a backwards range are refused.
  # - `for_portfolio/2` answers what `summarise/2` makes of the stored walk, so
  #   a page switches periods without walking again.
  test "a period chains its own days from the value just before it" do
    today = ~D[2026-01-20]
    world = invested!(~D[2020-06-01])

    # One close on the day before each period.
    put_quotes!(world.fund, [
      {~D[2020-06-01], "100"},
      {~D[2021-01-19], "120"},
      {~D[2023-01-19], "150"},
      {~D[2024-12-31], "160"},
      {~D[2025-01-19], "200"},
      {~D[2025-12-31], "192"},
      {today, "240"}
    ])

    empty = {nil, today, 0, "0", "0", "0", "0"}

    # First day, last day, days, start value, end value, return, flows.
    table = [
      {"ytd", {~D[2026-01-01], today, 20, "1920", "2400", "0.25", "0"}},
      {"1y", {~D[2025-01-20], today, 366, "2000", "2400", "0.2", "0"}},
      {"3y", {~D[2023-01-20], today, 1097, "1500", "2400", "0.6", "0"}},
      {"5y", {~D[2021-01-20], today, 1827, "1200", "2400", "1", "0"}},
      {"max", {~D[2020-06-01], today, 2060, "0", "2400", "1.4", "1000"}},
      {{:year, 2025}, {~D[2025-01-01], ~D[2025-12-31], 365, "1600", "1920", "0.2", "0"}},
      {{:year, 2026}, {~D[2026-01-01], today, 20, "1920", "2400", "0.25", "0"}},
      {{:range, ~D[2025-01-01], ~D[2025-12-31]},
       {~D[2025-01-01], ~D[2025-12-31], 365, "1600", "1920", "0.2", "0"}},
      {{:range, ~D[2020-01-01], ~D[2030-01-01]},
       {~D[2020-06-01], today, 2060, "0", "2400", "1.4", "1000"}},
      {{:year, 2027}, empty},
      {{:year, 2019}, empty},
      {{:range, ~D[2026-06-01], ~D[2026-09-01]}, empty},
      {{:range, ~D[2019-01-01], ~D[2019-12-31]}, empty},
      # The first year taken; a mistyped one is none.
      {{:year, 1970}, empty},
      {{:year, 1969}, :invalid_period},
      {{:year, 26}, :invalid_period},
      {{:year, -5}, :invalid_period},
      {"2w", :invalid_period},
      {{:range, ~D[2025-06-01], ~D[2025-01-01]}, :invalid_period}
    ]

    analysis = Performance.analysis(world.portfolio.id, today: today)

    read =
      for {period, _expected} <- table do
        case Performance.summarise(analysis, period) do
          {:ok, result} ->
            assert is_nil(result.irr) == is_nil(result.start_date), inspect(period)

            {period,
             {result.start_date, result.end_date, length(result.series),
              digits(result.start_value), digits(result.end_value), digits(result.ttwror, 6),
              digits(result.net_external_flows)}}

          {:error, reason} ->
            {period, reason}
        end
      end

    assert read == table
    assert Performance.periods() -- Enum.map(table, &elem(&1, 0)) == []

    for period <- ["ytd", {:year, 2025}, {:range, ~D[2025-01-01], ~D[2025-12-31]}] do
      {:ok, summary} = Performance.summarise(analysis, period)

      assert MemoProbe.figures(performance!(world, period: period, today: today)) ==
               MemoProbe.figures(summary)
    end

    for period <- ["2w", {:range, ~D[2025-06-01], ~D[2025-01-01]}] do
      assert Performance.for_portfolio(world.portfolio.id, period: period) ==
               {:error, :invalid_period}
    end
  end

  # User story (#563):
  # As a maintainer who looks at the last year on a 29 February,
  # I want it to start on the 28 February of the earlier year,
  # so that the leap day has a period like every other day.
  test "on a 29 February the periods of years start on a 28 February" do
    today = ~D[2024-02-29]
    world = invested!(~D[2018-12-01])
    put_quotes!(world.fund, [{~D[2018-12-01], "100"}, {~D[2023-02-27], "110"}, {today, "121"}])

    # First day, start value, return.
    table = [
      {"1y", {~D[2023-02-28], "1100", "0.1"}},
      {"3y", {~D[2021-02-28], "1000", "0.21"}},
      {"5y", {~D[2019-02-28], "1000", "0.21"}}
    ]

    read =
      for {period, _expected} <- table do
        result = performance!(world, period: period, today: today)
        {period, {result.start_date, digits(result.start_value), digits(result.ttwror, 6)}}
      end

    assert read == table
  end
end
