defmodule Portfolixir.Portfolios.TradingActivityTest do
  # What was bought and sold in each calendar month of a period (ADR-0063 §2).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [capture_queries: 1]
  import Portfolixir.StoredRows, only: [store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      delivery!: 6,
      deposit!: 3,
      put_rate!: 3,
      security_transfer!: 6,
      sell!: 3,
      split!: 3,
      view!: 2,
      view_over!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.TradingActivity

  @today ~D[2026-03-20]

  defp activity!(world, opts \\ []) do
    {:ok, activity} = TradingActivity.for_portfolio(world.portfolio.id, [today: @today] ++ opts)
    activity
  end

  # A month's or the total's figures: what was bought and sold, the bookings, the
  # costs, the deliveries, and the bookings no sum holds.
  defp line(figures) do
    {{digits(figures.buys), digits(figures.sells)}, {figures.buy_count, figures.sell_count},
     {digits(figures.fees), digits(figures.taxes)},
     {figures.deliveries_in, figures.deliveries_out}, figures.excluded_count}
  end

  defp months(activity), do: for(m <- activity.months, do: {m.month, line(m)})

  @nothing {{"0", "0"}, {0, 0}, {"0", "0"}, {0, 0}, 0}

  # User story (ADR-0063 §2):
  # As the operator looking back at when I bought and sold,
  # I want each month's buys and sells at what was booked,
  # so that I see my own trading and nothing else that moved shares or money.
  #
  # Acceptance criteria:
  # - A buy and a sell count at quantity times price; fees and taxes stand beside
  #   them and are in neither.
  # - Deliveries are counted apart. A split, a transfer between two depots, a
  #   deposit and a booking dated ahead do not appear.
  # - Every month from the first trade or delivery to today is there, one without
  #   a trade with zeros. A month the period or today cuts says how many of its
  #   days are in it; the month of the first trade is whole.
  # - The totals are the sums of the months.
  test "sums the buys and the sells of each month, and nothing else" do
    world = base_world()
    fund = create_security!(ticker: nil)
    second = add_depot(world.portfolio, cash_name: "Second Cash", depot_name: "Second Depot")

    deposit!(world, "9000", ~D[2025-11-03])
    buy!(world, fund, quantity: "10", price: "100", fees: "5", date: ~D[2025-12-10])
    buy!(world, fund, quantity: "2", price: "110.5", fees: "1.5", date: ~D[2025-12-29])
    split!(fund, ~D[2026-01-05], {2, 1})
    security_transfer!(world, world.depot, second.depot, fund, "4", ~D[2026-01-07])
    sell!(world, fund, quantity: "6", price: "70", fees: "2", taxes: "9", date: ~D[2026-02-02])
    buy!(world, fund, quantity: "1", price: "60", date: ~D[2026-02-28])
    delivery!(world, "inbound_delivery", fund, "3", ~D[2026-02-11], price: "65")
    delivery!(world, "outbound_delivery", fund, "1", ~D[2026-03-02], price: "65")
    buy!(world, fund, quantity: "9", price: "65", date: ~D[2026-03-21])

    activity = activity!(world)

    assert months(activity) == [
             {~D[2025-12-01], {{"1221", "0"}, {2, 0}, {"6.5", "0"}, {0, 0}, 0}},
             {~D[2026-01-01], @nothing},
             {~D[2026-02-01], {{"60", "420"}, {1, 1}, {"2", "9"}, {1, 0}, 0}},
             {~D[2026-03-01], {{"0", "0"}, {0, 0}, {"0", "0"}, {0, 1}, 0}}
           ]

    assert line(activity.totals) == {{"1281", "420"}, {3, 1}, {"8.5", "9"}, {1, 1}, 0}

    running = %{days: 20, days_in_month: 31}
    assert for(m <- activity.months, do: m.partial) == [nil, nil, nil, running]

    cut = activity!(world, period: {:range, ~D[2025-12-15], ~D[2026-02-28]})
    assert for(m <- cut.months, do: m.partial) == [%{days: 17, days_in_month: 31}, nil, nil]
    assert line(hd(cut.months)) == {{"221", "0"}, {1, 0}, {"1.5", "0"}, {0, 0}, 0}

    assert {activity.start_date, activity.end_date, activity.base_currency} ==
             {~D[2025-12-10], @today, "EUR"}
  end

  # User story (ADR-0063 §2; ADR-0015, ADR-0033):
  # As the operator who buys in dollars, in pence and through an account in
  # euros,
  # I want each trade at the rate of its own day,
  # so that a bar says what was traded then and not what it would be today.
  #
  # Acceptance criteria:
  # - The value converts from the currency the price is in, the fees and taxes
  #   from the cash account's.
  # - Only the rate stored for the booking's own day counts. A trade without one
  #   is counted, is in no sum, its costs included, and its currency is named.
  # - A portfolio's own read is in its base currency.
  # - The rates are read once, however many trades there are.
  test "converts each trade at the rate of its own day" do
    put_rate!("USD", ~D[2026-01-14], "1.25")
    put_rate!("USD", ~D[2026-01-15], "1.6")
    put_rate!("USD", ~D[2026-02-10], "2")
    put_rate!("GBP", ~D[2026-01-15], "0.8")

    usd = create_security!(name: "Dollar Fund", ticker: nil, currency: "USD")
    gbx = create_security!(name: "Pence Fund", ticker: nil, currency: "GBX")
    eur = create_security!(name: "Euro Fund", ticker: nil)

    # The world's base and account; the trade; then its month's figures.
    table = [
      {"dollars, at the day's rate", [cash_currency: "USD"],
       fn world ->
         buy!(world, usd,
           quantity: "4",
           price: "100",
           fees: "8",
           currency: "USD",
           date: ~D[2026-01-15]
         )
       end, {{"250", "0"}, {1, 0}, {"5", "0"}, {0, 0}, 0}},
      {"pence", [cash_currency: "GBX"],
       fn world ->
         sell!(world, gbx,
           quantity: "4",
           price: "200",
           currency: "GBX",
           date: ~D[2026-01-15]
         )
       end, {{"0", "10"}, {0, 1}, {"0", "0"}, {0, 0}, 0}},
      # 400 USD settled at 260 EUR: the booking's day has 250, the fee is in EUR.
      {"settled through an account in euros", [],
       fn world ->
         cross_trade!(world, usd,
           quantity: "4",
           price: "100",
           settled: "260",
           gross: "263",
           fees: "3",
           date: ~D[2026-01-15]
         )
       end, {{"250", "0"}, {1, 0}, {"3", "0"}, {0, 0}, 0}},
      {"priced in the account's currency, as an import books it", [],
       fn world ->
         account_trade!(world, "buy", usd, ~D[2026-01-16], %{
           quantity: "4",
           price: "65",
           fees: "1"
         })
       end, {{"260", "0"}, {1, 0}, {"1", "0"}, {0, 0}, 0}},
      {"no rate for the day, one the day before", [cash_currency: "USD"],
       fn world ->
         buy!(world, usd,
           quantity: "4",
           price: "100",
           fees: "8",
           currency: "USD",
           date: ~D[2026-01-16]
         )
       end, {{"0", "0"}, {1, 0}, {"0", "0"}, {0, 0}, 1}},
      {"a base currency of its own", [currency: "USD", cash_currency: "EUR"],
       fn world -> buy!(world, eur, quantity: "1", price: "50", date: ~D[2026-02-10]) end,
       {{"100", "0"}, {1, 0}, {"0", "0"}, {0, 0}, 0}}
    ]

    read =
      for {name, opts, trade, _figures} <- table do
        world = base_world([name: name] ++ opts)
        trade.(world)
        activity = activity!(world)
        {name, line(hd(activity.months)), activity.excluded}
      end

    expected =
      for {name, _opts, _trade, figures} <- table do
        unrated = elem(figures, 4)
        currencies = if unrated > 0, do: ["USD"], else: []
        {name, figures, %{count: unrated, currencies: currencies}}
      end

    assert read == expected

    world = base_world(name: "Many trades", cash_currency: "USD")
    book = &buy!(world, usd, price: "1", currency: "USD", date: &1)
    queries = fn -> world |> then(&capture_queries(fn -> activity!(&1) end)) |> elem(1) end

    book.(~D[2026-01-15])
    once = length(queries.())
    for _ <- 1..3, do: book.(~D[2026-02-10])
    assert length(queries.()) == once
  end

  # User story (ADR-0063 §2 and §3):
  # As the operator reading a view,
  # I want the trades of the positions it holds, over the period I chose,
  # so that the bars belong to the figures beside them.
  #
  # Acceptance criteria:
  # - A view holds a trade when it holds the traded position, across portfolios;
  #   no view holds every trade. A portfolio's read takes a view as well.
  # - The period starts and ends where the performance's does, but not before
  #   the scope's first trade or delivery. Without one in the scope, or before
  #   it, no month is there.
  # - A vanished view and a period that is none are refused.
  # - A booking dated before 1970 is in no figure, and its day is named.
  test "a view's trades over a period" do
    fund = create_security!(ticker: nil)

    [alpha, beta] =
      for name <- ["Alpha", "Beta"] do
        world = base_world(name: name)
        bucket = bucket!(name)
        :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, [bucket.id])
        Map.put(world, :bucket, bucket)
      end

    buy!(alpha, fund, quantity: "1", price: "100", date: ~D[2024-05-06])
    buy!(alpha, fund, quantity: "2", price: "100", date: ~D[2026-01-09])
    buy!(beta, fund, quantity: "5", price: "100", date: ~D[2025-06-10])

    both = view!("Both", [alpha.bucket, beta.bucket])
    only_beta = view!("Only Beta", [beta.bucket])
    no_depot = view_over!([], [alpha.cash])

    # The view, the period; the first day, the months and what was bought.
    table = [
      {"no view", nil, "max", {~D[2024-05-06], 23, "800"}},
      {"both", both.id, "max", {~D[2024-05-06], 23, "800"}},
      {"one of them", only_beta.id, "max", {~D[2025-06-10], 10, "500"}},
      {"a year back, after the first trade", both.id, "1y", {~D[2025-03-20], 13, "700"}},
      {"a year back, before the first trade", only_beta.id, "1y", {~D[2025-06-10], 10, "500"}},
      {"one calendar year", both.id, {:year, 2025}, {~D[2025-01-01], 12, "500"}},
      {"a year before the first trade", only_beta.id, {:year, 2024}, {nil, 0, "0"}},
      {"a range that ends after today", both.id, {:range, ~D[2026-01-09], ~D[2026-12-31]},
       {~D[2026-01-09], 3, "200"}},
      {"cash alone", no_depot.id, "max", {nil, 0, "0"}}
    ]

    read =
      for {name, view_id, period, _} <- table do
        {:ok, read} = TradingActivity.for_view(view_id, period: period, today: @today)
        assert {name, read.view_id, read.portfolio_id} == {name, view_id, nil}
        {name, {read.start_date, length(read.months), digits(read.totals.buys)}}
      end

    assert read == for({name, _view, _period, expected} <- table, do: {name, expected})

    {:ok, walked} = Performance.for_view(both.id, period: "1y", today: @today)
    {:ok, year} = TradingActivity.for_view(both.id, period: "1y", today: @today)
    assert {year.start_date, year.end_date} == {walked.start_date, walked.end_date}

    assert digits(activity!(alpha, view: both.id).totals.buys) == "300"
    assert digits(activity!(alpha, view: only_beta.id).totals.buys) == "0"

    gone = both.id + 1_000_000
    assert TradingActivity.for_view(gone) == {:error, :view_not_found}

    assert TradingActivity.for_portfolio(alpha.portfolio.id, view: gone) ==
             {:error, :view_not_found}

    assert TradingActivity.for_view(nil, period: "2w") == {:error, :invalid_period}

    store_booking!(beta, fund, %{
      type: "buy",
      date: ~D[0219-03-07],
      quantity: Decimal.new("7"),
      price: Decimal.new("100"),
      currency_code: "EUR"
    })

    typo = activity!(beta)
    assert {typo.start_date, digits(typo.totals.buys)} == {~D[2025-06-10], "500"}
    assert typo.suspect_dates == [~D[0219-03-07]]

    {:ok, now} = TradingActivity.for_view(nil)
    assert {now.end_date, now.period} == {Clock.today(), "max"}
    assert now.computation_basis.time_zone == Clock.zone()
  end
end
