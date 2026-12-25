defmodule Portfolixir.Portfolios.Performance.BandsReturnsTest do
  # The value chart's TTWROR scale (FR-57): each band as a line, its own
  # time-weighted return over the window.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3, digits: 1, digits: 2]
  import Portfolixir.BandReads, only: [band: 2, bands!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 1,
      book_days!: 3,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      delivery!: 5,
      delivery!: 6,
      deposit!: 3,
      deposit!: 4,
      put_quote!: 3,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3,
      tree!: 1,
      view_over!: 2
    ]

  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Bands
  alias Portfolixir.Portfolios.Performance.Contribution

  @today ~D[2026-06-30]

  # Six window days, 2026-04-28 (D1) to 2026-05-03 (D6); the baseline is the
  # close of 2026-04-27.
  @window {:range, ~D[2026-04-28], ~D[2026-05-03]}

  # Invented figures only. One EUR portfolio with a EUR and a USD depot.
  #
  #   2026-04-01  deposit 20000 EUR and 5000 USD; buy Alpha 10 @ 100, Bravo
  #               20 @ 50, Delta 5 @ 200, Ucorp 10 @ 80 USD (quotes the same)
  #   D1 04-28    inbound delivery Echo 10 @ 30 (priced)
  #   D2 04-29    sell Alpha 2 @ 150; buy Bravo 1 @ 50 and 3 @ 50; sell
  #               Delta 5 @ 275 (all of it); inbound delivery Ghost 5, no
  #               price
  #   D3 04-30    buy Charlie 10 @ 40; outbound delivery Echo 4, no price
  #   D4 05-01    buy Alpha 2 @ 120; buy Ucorp 2 @ 100 USD
  #
  # EUR/USD 1.25, then 1.6 from 2026-04-30 (D3): a USD value converts at 0.8,
  # then at 0.625, exact.
  #
  # Closes (a trade day carries its own close):
  #
  #   Alpha   100 | 125 150 120 135  —  108
  #   Bravo    50 | 62.5 50 70 93.75 —  90
  #   Charlie   — |  —   —  44  55   —  49.5
  #   Delta   200 | 250 275  (sold out on D2)
  #   Echo      — |  30  36  45  —  40.5  —
  #   Ucorp USD 80| 100  —   —  100 128   —
  #   Ghost     — |  —   —   —  20   24   —
  #
  # The tree "Sleeves" files Alpha and Bravo under Core, Charlie under Late,
  # Delta under Exit, Echo under Gift, Ucorp under Dollar, Ghost under
  # Dormant.
  defp lines_world do
    world = base_world(name: "Lines", cash_name: "Cash EUR", depot_name: "Depot EUR")

    usd =
      world.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot USD")
      |> Map.put(:portfolio, world.portfolio)

    put_rate!("USD", ~D[2025-11-20], "1.25")
    put_rate!("USD", ~D[2026-04-30], "1.6")

    [alpha, bravo, charlie, delta, echo, ghost] =
      Enum.map(~w(Alpha Bravo Charlie Delta Echo Ghost), &create_security!(name: &1))

    ucorp = create_security!(name: "Ucorp", currency: "USD")
    start = ~D[2026-04-01]

    deposit!(world, "20000", start)
    deposit!(usd, "5000", start, currency: "USD")
    buy!(world, alpha, quantity: "10", price: "100", date: start)
    buy!(world, bravo, quantity: "20", price: "50", date: start)
    buy!(world, delta, quantity: "5", price: "200", date: start)
    buy!(usd, ucorp, quantity: "10", price: "80", date: start, currency: "USD")

    delivery!(world, "inbound_delivery", echo, "10", ~D[2026-04-28], price: "30")
    sell!(world, alpha, quantity: "2", price: "150", date: ~D[2026-04-29])
    buy!(world, bravo, quantity: "1", price: "50", date: ~D[2026-04-29])
    buy!(world, bravo, quantity: "3", price: "50", date: ~D[2026-04-29])
    sell!(world, delta, quantity: "5", price: "275", date: ~D[2026-04-29])
    delivery!(world, "inbound_delivery", ghost, "5", ~D[2026-04-29])
    buy!(world, charlie, quantity: "10", price: "40", date: ~D[2026-04-30])
    delivery!(world, "outbound_delivery", echo, "4", ~D[2026-04-30])
    buy!(world, alpha, quantity: "2", price: "120", date: ~D[2026-05-01])

    buy!(usd, ucorp,
      quantity: "2",
      price: "100",
      date: ~D[2026-05-01],
      currency: "USD"
    )

    closes = [
      {alpha,
       [
         {start, "100"},
         {~D[2026-04-28], "125"},
         {~D[2026-04-29], "150"},
         {~D[2026-04-30], "120"},
         {~D[2026-05-01], "135"},
         {~D[2026-05-03], "108"}
       ]},
      {bravo,
       [
         {start, "50"},
         {~D[2026-04-28], "62.5"},
         {~D[2026-04-29], "50"},
         {~D[2026-04-30], "70"},
         {~D[2026-05-01], "93.75"},
         {~D[2026-05-03], "90"}
       ]},
      {charlie, [{~D[2026-04-30], "44"}, {~D[2026-05-01], "55"}, {~D[2026-05-03], "49.5"}]},
      {delta, [{start, "200"}, {~D[2026-04-28], "250"}, {~D[2026-04-29], "275"}]},
      {echo, [{~D[2026-04-28], "30"}, {~D[2026-04-29], "36"}, {~D[2026-04-30], "45"}]},
      {ucorp,
       [{start, "80"}, {~D[2026-04-28], "100"}, {~D[2026-05-01], "100"}, {~D[2026-05-02], "128"}]},
      {ghost, [{~D[2026-05-01], "20"}, {~D[2026-05-02], "24"}]}
    ]

    for {security, points} <- closes, do: put_quotes!(security, points)
    put_quote!(echo, ~D[2026-05-02], "40.5")

    tree = tree!("Sleeves")

    categories = Map.new(~w(Core Late Exit Gift Dollar Dormant), &{&1, category!(tree, &1)})

    for {security, name} <- [
          {alpha, "Core"},
          {bravo, "Core"},
          {charlie, "Late"},
          {delta, "Exit"},
          {echo, "Gift"},
          {ucorp, "Dollar"},
          {ghost, "Dormant"}
        ],
        do: assign!(security, categories[name])

    %{world: world, tree: tree, core: categories["Core"]}
  end

  # The lines of `world`'s portfolio over the window, unless `opts` say
  # otherwise.
  defp lines!(world, opts),
    do: bands!(world, Keyword.merge([period: @window, scale: :ttwror], opts))

  # A line's points, exact; `nil` where it has none.
  defp returns(line), do: Enum.map(line.returns, &digits/1)

  # User story (FR-57, I28; Sprint 28 plan S3, D-1 criterion 7):
  # As the operator's agent comparing how the parts of a view did,
  # I want each band's own time-weighted return over the window, its buys,
  # sells and deliveries as its flows,
  # so that a band's line says how its holdings did, not how much was added
  # to them or taken out.
  #
  # Acceptance criteria (each day's sub-period return r chained, by hand;
  # V the band's value at the day's close, F its day's net flow, B the
  # day's trade-price basis step; an inflow counts at the day's start,
  # 1 + r = V_d / (V_d−1 + F + B), an outflow at its end,
  # 1 + r = (V_d − F) / (V_d−1 + B)):
  # - Alpha, a buy and a partial sale, held at the baseline (V_0 = 10 × 100
  #   = 1000): D1 1250 / 1000 = 1.25; D2 sells 2 @ 150, F = −300:
  #   (8 × 150 + 300) / 1250 = 1.2; D3 960 / 1200 = 0.8; D4 buys 2 @ 120,
  #   F = +240: 10 × 135 / (960 + 240) = 1.125; D5 1; D6 1080 / 1350 = 0.8.
  #   Chained: 1.25, 1.5, 1.2, 1.35, 1.35, 1.08, so the line is 0.25, 0.5,
  #   0.2, 0.35, 0.35, 0.08 and its ttwror 0.08; its net flows −60.
  # - Charlie, bought into on D3 (10 @ 40, close 44): no point on D1 and D2,
  #   0 % on D3 (V 440), then 550 / 440 = 1.25, 1, 495 / 550 = 0.9: 0.25,
  #   0.25, 0.125.
  # - Delta, sold out on D2 (5 @ 275): 1250 / 1000 = 1.25, then
  #   (0 + 1375) / 1250 = 1.1: 0.25, 0.375, and the line ends at the sale
  #   day (no point on D3 to D6); ttwror 0.375, end value 0.
  # - Echo, delivered in on D1 (10 @ 30, F = +300) and 4 out on D3 without a
  #   price (F = −4 × 45 = −180): 0 % on D1 (V 300), 360 / 300 = 1.2,
  #   (270 + 180) / 360 = 1.25, 1, 243 / 270 = 0.9, 1: 0, 0.2, 0.5, 0.5,
  #   0.35, 0.35; net flows +120.
  # - Ucorp in USD, the walk's way (values at each day's rate, flows at the
  #   booking day's): V_0 = 800 × 0.8 = 640; D1 1000 × 0.8 = 800, 1.25; D2
  #   1; D3 1000 × 0.625 = 625, 0.78125; D4 buys 2 @ 100 USD, F = 200 ×
  #   0.625 = 125: 750 / (625 + 125) = 1; D5 1536 × 0.625 = 960, 1.28; D6 1.
  #   Chained: 0.25, 0.25, −0.0234375, −0.0234375, 0.25, 0.25.
  # - Ghost, delivered on D2 without a price and first quoted on D4: held
  #   but valued zero on D2 and D3 (the walk counts it zero), so no point;
  #   0 % on D4 (V 100), 120 / 100 = 1.2 on D5: nil, nil, nil, 0, 0.2, 0.2.
  # - The Everything form answers the same lines.
  # - Core, Alpha and Bravo, its flows the sum of theirs per day, every
  #   booking of the day counted (D2 −300 + 50 + 150 = −100, an outflow; D4
  #   +240): V_0 2000; D1 2500 / 2000 =
  #   1.25; D2 (1200 + 1200 + 100) / 2500 = 1; D3 (960 + 1680) / 2400 = 1.1;
  #   D4 (1350 + 2250) / (2640 + 240) = 1.25; D5 1; D6 3240 / 3600 = 0.9.
  #   Chained: 0.25, 0.25, 0.375, 0.71875, 0.71875, 0.546875; net flows
  #   +140.
  test "each band's own TTWROR over the window, its trades and deliveries as its flows" do
    %{world: world, tree: tree} = lines_world()
    by_security = lines!(world, level: :security)

    {:ok, everything} =
      Bands.for_view(nil, period: @window, today: @today, scale: :ttwror, level: :security)

    # Name, returns, net flows, end value.
    for {form, result} <- [{"portfolio", by_security}, {"everything", everything}],
        {name, returns, net_flows, end_value} <- [
          {"Alpha", ["0.25", "0.5", "0.2", "0.35", "0.35", "0.08"], "-60", "1080"},
          {"Charlie", [nil, nil, "0", "0.25", "0.25", "0.125"], "400", "495"},
          {"Delta", ["0.25", "0.375", nil, nil, nil, nil], "-1375", "0"},
          {"Echo", ["0", "0.2", "0.5", "0.5", "0.35", "0.35"], "120", "243"},
          {"Ucorp", ["0.25", "0.25", "-0.0234375", "-0.0234375", "0.25", "0.25"], "125", "960"},
          {"Ghost", [nil, nil, nil, "0", "0.2", "0.2"], "0", "120"}
        ] do
      line = band(result, name)

      assert {returns(line), digits(line.net_flows), digits(line.end_value)} ==
               {returns, net_flows, end_value},
             "#{form}: #{name}"

      assert digits(line.ttwror) == returns |> Enum.reject(&is_nil/1) |> List.last()
    end

    assert by_security.scale == :ttwror
    assert by_security.dates == Enum.map(0..5, &Date.add(~D[2026-04-28], &1))

    by_category = lines!(world, level: :category, classification_id: tree.id)
    core = band(by_category, "Core")
    assert returns(core) == ["0.25", "0.25", "0.375", "0.71875", "0.71875", "0.546875"]
    assert {digits(core.ttwror), digits(core.net_flows)} == {"0.546875", "140"}

    # A band of one security is that security's line.
    assert band(by_category, "Late").returns == band(by_security, "Charlie").returns
  end

  # User story (FR-57; ADR-0010's amendment of 2026-09-15: a total loss
  # booked out at 0 carries the −100 %):
  # As the operator who booked an insolvent share out at price 0,
  # I want its line to fall to −100 % on that day,
  # so that the chart does not stop at the last close and leave out the rest
  # of the loss.
  #
  # Acceptance criteria (by hand, on the window of the story above):
  # - Quarry, 20 @ 50 at the baseline (1000): closes at 40 on D1, 800 / 1000
  #   = 0.8, and is sold whole at 0 on D2, (0 + 0) / 800 = 0: the line is
  #   −0.2, −1 and has no point afterwards; its ttwror is −1, the value
  #   scale's change.
  # - Relic, bought 10 @ 50 on D1 (close 50) and closing at 40 on D2, is
  #   delivered out whole at 0 on D3: 0, −0.2, −1 and no point afterwards.
  # - Slate, never quoted, 10 @ 30 at the baseline, is sold whole at 0 on
  #   D3: 0, 0, −1 and no point afterwards. Its sale is the loss, not a
  #   trade-price basis step.
  # - The category that holds nothing but Relic, and that category as the
  #   filter's band, are Relic's line.
  test "a holding written off whole at price 0 ends its line at −100 % on that day" do
    world = base_world(name: "Losses", cash_name: "Cash", depot_name: "Depot")
    start = ~D[2026-04-01]
    deposit!(world, "5000", start)
    [quarry, relic, slate] = Enum.map(~w(Quarry Relic Slate), &create_security!(name: &1))

    buy!(world, quarry, quantity: "20", price: "50", date: start)
    buy!(world, slate, quantity: "10", price: "30", date: start)
    buy!(world, relic, quantity: "10", price: "50", date: ~D[2026-04-28])
    sell!(world, quarry, quantity: "20", price: "0", date: ~D[2026-04-29])
    delivery!(world, "outbound_delivery", relic, "10", ~D[2026-04-30], price: "0")
    sell!(world, slate, quantity: "10", price: "0", date: ~D[2026-04-30])

    put_quotes!(quarry, [{start, "50"}, {~D[2026-04-28], "40"}])
    put_quotes!(relic, [{~D[2026-04-28], "50"}, {~D[2026-04-29], "40"}])

    tree = tree!("Fates")
    lost = category!(tree, "Lost")
    assign!(relic, lost)

    by_security = lines!(world, level: :security)
    of_relic = ["0", "-0.2", "-1", nil, nil, nil]

    for {name, returns} <- [
          {"Quarry", ["-0.2", "-1", nil, nil, nil, nil]},
          {"Relic", of_relic},
          {"Slate", ["0", "0", "-1", nil, nil, nil]}
        ] do
      line = band(by_security, name)
      assert {returns(line), digits(line.ttwror)} == {returns, "-1"}, name
    end

    values = lines!(world, level: :security, scale: :value)
    assert digits(band(values, "Quarry").change) == "-1"

    for opts <- [[classification_id: tree.id], [category_id: lost.id]] do
      by_category = lines!(world, [level: :category] ++ opts)
      assert returns(band(by_category, "Lost")) == of_relic, inspect(opts)
    end

    assert returns(lines!(world, level: :security, category_id: lost.id).parent) == of_relic
  end

  # User story (FR-57, I28):
  # As the operator who sold what a band had of value and still holds
  # something in it that counts zero,
  # I want the line to go on at the return it had,
  # so that a line ends only where the band holds nothing any more.
  #
  # Acceptance criteria (by hand, on the window of the first story):
  # - Exit holds Delta, 5 @ 200 at the baseline, sold whole at 275 on D2, and
  #   Ghost, 5 delivered in on D2 and never quoted: 1250 / 1000 = 1.25, 1375 /
  #   1250 = 1.1, so 0.25, 0.375 and 0.375 on each day after; Delta's own line
  #   ends on D2.
  # - Shard, never quoted, 10 @ 30 in each of two depots at the baseline, is
  #   written off at 0 in one of them on D2: 0, −1 and −1 on each day after.
  test "a line goes on while its band holds something worth zero" do
    world = base_world(name: "Zeros", cash_name: "Cash", depot_name: "Depot")
    second = Map.merge(world, add_depot(world.portfolio, cash_name: "Cash 2", depot_name: "Two"))
    start = ~D[2026-04-01]
    for w <- [world, second], do: deposit!(w, "5000", start)
    [delta, ghost, shard] = Enum.map(~w(Delta Ghost Shard), &create_security!(name: &1))

    buy!(world, delta, quantity: "5", price: "200", date: start)
    sell!(world, delta, quantity: "5", price: "275", date: ~D[2026-04-29])
    put_quotes!(delta, [{start, "200"}, {~D[2026-04-28], "250"}, {~D[2026-04-29], "275"}])
    delivery!(world, "inbound_delivery", ghost, "5", ~D[2026-04-29])

    for w <- [world, second], do: buy!(w, shard, quantity: "10", price: "30", date: start)
    sell!(world, shard, quantity: "10", price: "0", date: ~D[2026-04-29])

    tree = tree!("Ends")
    category = category!(tree, "Exit")
    for security <- [delta, ghost], do: assign!(security, category)

    by_category = lines!(world, level: :category, classification_id: tree.id)
    by_security = lines!(world, level: :security)

    read =
      for {result, name} <- [
            {by_category, "Exit"},
            {by_security, "Delta"},
            {by_security, "Shard"}
          ],
          do: {name, returns(band(result, name))}

    assert read == [
             {"Exit", ["0.25", "0.375", "0.375", "0.375", "0.375", "0.375"]},
             {"Delta", ["0.25", "0.375", nil, nil, nil, nil]},
             {"Shard", ["0", "-1", "-1", "-1", "-1", "-1"]}
           ]
  end

  # User story (FR-57; issue #545, ADR-0010):
  # As the operator who bought a security before it had a quote,
  # I want its first quote, and a later buy at another price, to restate what I
  # hold,
  # so that its line reads the market's moves, not the end of a guess.
  #
  # Acceptance criteria (by hand, on the window of the first story):
  # - Early, 10 @ 100 at the baseline and first quoted at 110 on D2, then 132 on
  #   D4: 0 until D3, 1320 / 1100 = 1.2 on D4.
  # - Unquoted, 10 @ 100 at the baseline and 10 more @ 150 on D3: 3000 of value
  #   against 1000, the 1500 paid and a step of 10 x 50, so 0 throughout.
  test "a first quote or a buy that re-prices an unquoted holding is no return in its line" do
    world = base_world(name: "Steps", cash_name: "Cash", depot_name: "Depot")
    start = ~D[2026-04-01]
    deposit!(world, "5000", start)
    [early, unquoted] = Enum.map(~w(Early Unquoted), &create_security!(name: &1))

    for security <- [early, unquoted],
        do: buy!(world, security, quantity: "10", price: "100", date: start)

    put_quotes!(early, [{~D[2026-04-29], "110"}, {~D[2026-05-01], "132"}])
    buy!(world, unquoted, quantity: "10", price: "150", date: ~D[2026-04-30])

    result = lines!(world, level: :security)

    assert for(line <- result.bands, do: {line.name, returns(line), digits(line.end_value)}) == [
             {"Unquoted", ["0", "0", "0", "0", "0", "0"], "3000"},
             {"Early", ["0", "0", "0", "0.2", "0.2", "0.2"], "1320"}
           ]
  end

  # User story (FR-57, I28):
  # As a local portfolio maintainer looking at the TTWROR mode,
  # I want at most eight lines, the largest bands at the window's end, and
  # the line of the level above beside them,
  # so that the chart stays readable and the view's own line is there to
  # compare with.
  #
  # Acceptance criteria:
  # - No band of kind cash, unclassified or other is a line, at any level
  #   without a filter; at the total level the one line is the view's own
  #   TTWROR, exactly the performance read's cumulative series.
  # - `parent` is the view's line without a filter, the filter's band with
  #   one (Core's line for category_id Core, at every level).
  # - The basis names the flows, the start rule, the selection rule and the
  #   gaps, and has no merge rule.
  test "the lines leave out cash and unclassified, and parent is the line one level up" do
    %{world: world, tree: tree, core: core} = lines_world()
    loose = create_security!(name: "Loose")
    buy!(world, loose, quantity: "1", price: "50", date: ~D[2026-04-01])
    put_quote!(loose, ~D[2026-04-01], "50")

    {:ok, performance} =
      Performance.for_portfolio(world.portfolio.id, period: @window, today: @today)

    own = Enum.map(performance.series, &digits(&1.cumulative_ttwror))
    in_tree = [classification_id: tree.id]

    for {level, bands} <- [
          {:total, ["Total"]},
          {:category, ~w(Core Dollar Late Gift Dormant Exit)},
          {:security, ~w(Bravo Alpha Ucorp Charlie Echo Ghost Loose Delta)}
        ] do
      result = lines!(world, [level: level] ++ in_tree)
      assert Enum.map(result.bands, & &1.name) == bands
      assert returns(result.parent) == own, "#{level}"
      assert_decimal(result.parent.ttwror, performance.ttwror, "#{level}")
      refute Map.has_key?(result.computation_basis, :merge_rule)
    end

    assert returns(hd(lines!(world, level: :total).bands)) == own

    top = lines!(world, [level: :category] ++ in_tree)

    for {level, bands} <- [total: ["Core"], category: ["Core"], security: ["Bravo", "Alpha"]] do
      result = lines!(world, level: level, category_id: core.id)
      assert Enum.map(result.bands, & &1.name) == bands
      assert result.parent.key == "category:#{core.id}"
      assert result.parent.returns == band(top, "Core").returns, "#{level}"
    end

    basis = top.computation_basis
    assert basis.flows =~ "net flows"
    assert basis.start_rule =~ "0 %"
    assert basis.selection_rule =~ "never by id"
    assert basis.gaps =~ "counts zero"
  end

  # User story (#1706; ADR-0010, amendment of 2026-12-25):
  # As an operator reading a view of a depot without its cash account,
  # I want its bold line and its bands to count a sale by one rule,
  # so that what the bands earned on the day adds up to what the view reads.
  #
  # Acceptance criteria:
  # - A band that is the whole view reads the view's own return, but for the fee
  #   of a trade, which is in the view's line and in no band's.
  # - Each band's return on what it opened with, summed, is the money the view's
  #   line made before that fee, and the contribution's positions sum to it less
  #   the fee.
  #
  # Ten Alpha at 100 and, in the last world, ten Bravo at 50; on the last day
  # four Alpha are sold at 110, where Alpha closes, and Bravo closes at 60.
  test "on the day of a sale a view's line is what its bands made together" do
    {bought, sold} = {~D[2026-04-01], ~D[2026-04-10]}
    alpha = {"Alpha", "100", "110"}
    bravo = {"Bravo", "50", "60"}

    # What is held and the sale's fee, then the view's return, each band's, what
    # the bands made and what the positions contributed.
    table = [
      # 660 held and 440 out, of 1,000.
      {"one band", [alpha], "0", {"0.1", %{"Alpha" => "0.1"}, "100", "100"}},
      # 660 held and 430 out, of 1,000.
      {"one band, a fee", [alpha], "10", {"0.09", %{"Alpha" => "0.1"}, "100", "90"}},
      # 1,260 held and 440 out, of 1,500.
      {"two bands", [alpha, bravo], "0",
       {"0.1333333333", %{"Alpha" => "0.1", "Bravo" => "0.2"}, "200", "200"}}
    ]

    read =
      for {name, holdings, fee, _figures} <- table do
        world = base_world(name: name)
        deposit!(world, "1500", bought)

        [first | _] =
          for {title, price, close} <- holdings do
            security = create_security!(name: title, ticker: nil)
            buy!(world, security, quantity: "10", price: price, date: bought)
            put_quotes!(security, [{bought, price}, {sold, close}])
            security
          end

        sell!(world, first, quantity: "4", price: "110", fees: fee, date: sold)

        opts = [
          view: view_over!([world.depot], []).id,
          period: {:range, Date.add(bought, 1), sold},
          today: sold
        ]

        lines = bands!(world, [scale: :ttwror, level: :security] ++ opts)
        {:ok, money} = Contribution.for_portfolio(world.portfolio.id, opts)

        made =
          for line <- lines.bands,
              reduce: Decimal.new(0),
              do: (sum -> Decimal.add(sum, Decimal.mult(line.ttwror, line.start_value)))

        {name,
         {digits(lines.parent.ttwror, 10), Map.new(lines.bands, &{&1.name, digits(&1.ttwror)}),
          digits(made), digits(money.totals.positions)}}
      end

    assert read == for({name, _holdings, _fee, figures} <- table, do: {name, figures})
  end

  # User story (#1706; ADR-0010, amendment of 2026-12-25):
  # As an operator who buys and sells the same shares on one day,
  # I want the shares' line, their category's and the view's to count the
  # purchase as money that came in,
  # so that a band does not read more than its shares earned.
  #
  # Acceptance criteria:
  # - A band of one security, a band of a category and the view of the depot
  #   take the same step; the read over all portfolios says the same.
  # - The positions still contribute the view's money result.
  #
  # Each of two portfolios holds ten Alpha and one Bravo at 100. On the last day
  # it buys ten Bravo at 100 and sells all eleven at 110.
  test "units bought and sold on one day came into their band with new money" do
    {bought, traded} = {~D[2026-04-01], ~D[2026-04-10]}
    both = category!(tree!("Sleeves"), "Both")

    [alpha, bravo] =
      for title <- ["Alpha", "Bravo"] do
        security = create_security!(name: title, ticker: nil)
        put_quotes!(security, [{bought, "100"}])
        assign!(security, both)
        security
      end

    [world, other] =
      for name <- ["One", "Other"] do
        world = base_world(name: name)
        deposit!(world, "5000", bought)
        buy!(world, alpha, quantity: "10", price: "100", date: bought)
        buy!(world, bravo, quantity: "1", price: "100", date: bought)
        buy!(world, bravo, quantity: "10", price: "100", date: traded)
        sell!(world, bravo, quantity: "11", price: "110", date: traded)
        world
      end

    view = view_over!([world.depot, other.depot], []).id
    opts = [view: view, period: {:range, Date.add(bought, 1), traded}, today: traded]
    in_tree = [scale: :ttwror, classification_id: both.classification_id]
    lines = fn result -> Map.new(result.bands, &{&1.name, digits(&1.ttwror, 6)}) end

    by_security = bands!(world, [level: :security] ++ in_tree ++ opts)
    by_category = bands!(world, [level: :category] ++ in_tree ++ opts)

    # Bravo: 1,100 out, of 100 and the 890 its share of the open did not pay.
    assert lines.(by_security) == %{"Alpha" => "0", "Bravo" => "0.111111"}
    # 1,000 held and 1,100 out, of 1,100 and 890.
    assert lines.(by_category) == %{"Both" => "0.055276"}
    assert digits(by_security.parent.ttwror, 6) == "0.055276"

    {:ok, across} =
      Bands.for_view(view, [level: :security] ++ in_tree ++ Keyword.delete(opts, :view))

    assert lines.(across) == lines.(by_security)

    {:ok, money} = Contribution.for_portfolio(world.portfolio.id, opts)
    assert {digits(money.totals.positions), digits(money.totals.result)} == {"110", "110"}
  end

  # User story (FR-57; Sprint 28 plan D-8 item 5, the order lens):
  # As the operator's agent,
  # I want the same lines whatever order the categories were created in,
  # so that which bands are drawn never depends on an id.
  #
  # Acceptance criteria:
  # - Ten categories, one security each, plus an unfiled security larger
  #   than all: the eight largest by value on the window's last day are
  #   drawn, equal values decided by name (Kilo 100 before Lima 100 and Mike
  #   100); two bands equal in value and name at the cut (Lima, Lima) are
  #   both left out, since only an id tells them apart; the unclassified
  #   remainder is no line. Seven lines, the same for a tree created
  #   forward and one created in reverse.
  # - sort change orders the lines by ttwror, largest first, equal ones by
  #   name: Charlie, Echo, Foxtrot and Kilo (25 %), Alfa and Delta (20 %),
  #   Bravo (0 %).
  test "which bands are lines depends on value and name, never on ids or order" do
    world = base_world(name: "Order", cash_name: "Cash", depot_name: "Depot")
    start = ~D[2026-04-01]
    deposit!(world, "50000", start)

    # Name, the close at the baseline (its price), the close on the window's
    # last day; the line's ttwror is their quotient less one.
    filed =
      for {name, price, last} <- [
            {"Alfa", "750", "900"},
            {"Bravo", "800", "800"},
            {"Charlie", "560", "700"},
            {"Delta", "500", "600"},
            {"Echo", "400", "500"},
            {"Foxtrot", "320", "400"},
            {"Kilo", "80", "100"},
            {"Lima", "50", "100"},
            {"Lima", "40", "100"},
            {"Mike", "25", "100"}
          ] do
        security = create_security!(name: "#{name} at #{price}")
        buy!(world, security, quantity: "1", price: price, date: start)
        put_quotes!(security, [{start, price}, {~D[2026-05-03], last}])
        {name, security}
      end

    unfiled = create_security!(name: "Zulu")
    buy!(world, unfiled, quantity: "1", price: "5000", date: start)
    put_quote!(unfiled, start, "5000")

    for {label, order} <- [{"Forward", filed}, {"Reverse", Enum.reverse(filed)}] do
      tree = tree!(label)
      for {name, security} <- order, do: assign!(security, category!(tree, name))

      names = fn sort ->
        result = lines!(world, level: :category, classification_id: tree.id, sort: sort)
        Enum.map(result.bands, & &1.name)
      end

      assert names.(:size) == ~w(Alfa Bravo Charlie Delta Echo Foxtrot Kilo), label
      assert names.(:change) == ~w(Charlie Echo Foxtrot Kilo Alfa Delta Bravo), label
    end
  end

  # User story (FR-57; Sprint 28's closing act, D-8, ML1):
  # As the operator reading a category's bands as lines,
  # I want a short covered inside the window to leave the return its band
  # earned before,
  # so that one cover does not paint the band as wiped out.
  #
  # Acceptance criteria:
  # - Value holds Bank SE, 20 bought at 50 and sold at 55, and Short Ltd, 2
  #   sold short at 40 (value −80) and covered at 45 (value 0, an inflow of
  #   90). On the cover day the base −80 + 90 = 10 is positive only because
  #   the inflow nets against the negative opening value; counted, its factor
  #   0 / 10 would take the whole chain to −100 %. A day that opens at or
  #   below zero adds no return: Value's line ends at +10 %, Bank SE's sale.
  # - Short Ltd's line stays at 0 %: it never opened a day above zero.
  # - The line of a view of the depot alone counts the cover day as its bands do
  #   (#1710): Bank SE's sale, and nothing after it.
  # - The basis states the rule in gaps and start_rule.
  test "a short covered inside the window does not wipe out its band's line" do
    world = base_world(name: "Short", cash_name: "Cash", depot_name: "Depot")
    [bank, short] = Enum.map(["Bank SE", "Short Ltd"], &create_security!(name: &1))
    deposit!(world, "5000", ~D[2026-04-01])
    buy!(world, bank, quantity: "20", price: "50", date: ~D[2026-04-01])
    sell!(world, bank, quantity: "20", price: "55", date: ~D[2026-04-28])
    sell!(world, short, quantity: "2", price: "40", date: ~D[2026-04-29])
    buy!(world, short, quantity: "2", price: "45", date: ~D[2026-05-02])
    put_quotes!(bank, [{~D[2026-04-01], "50"}, {~D[2026-04-28], "55"}])
    put_quotes!(short, [{~D[2026-04-29], "40"}, {~D[2026-05-02], "45"}])

    tree = tree!("Filed")
    value = category!(tree, "Value")
    for security <- [bank, short], do: assign!(security, value)

    by_category = lines!(world, level: :category, classification_id: tree.id)
    assert returns(band(by_category, "Value")) == ["0.1", "0.1", "0.1", "0.1", "0.1", nil]

    by_security = lines!(world, level: :security, view: view_over!([world.depot], []).id)
    assert returns(band(by_security, "Short Ltd")) == [nil, "0", "0", "0", "0", nil]
    assert returns(by_security.parent) == ["0.1", "0.1", "0.1", "0.1", "0.1", "0.1"]

    basis = by_category.computation_basis
    assert basis.gaps =~ "opening value (V_prev + B) is not positive"
    assert basis.start_rule =~ "a day opening at or below zero adds no return"
  end

  # User story (#1710; ADR-0010, amendment of 2026-12-25):
  # As the operator who sold a share whole and bought it again later,
  # I want its line to go on from the close of the day I bought it,
  # so that the move from my price to that close stands in the bold line alone.
  #
  # Acceptance criteria:
  # - Ten bought at 100 and sold at 110 on the 28th read +10 %. Ten bought again
  #   at 100 on the 30th, which close at 120 that day and at 126 on the 2nd: the
  #   band adds nothing on the 30th, and 5 % on the 2nd.
  # - The line of a view of the depot alone, the same shares, has the 20 % of the
  #   30th as well.
  test "a band bought again goes on from that day's close" do
    world = base_world(name: "Again", cash_name: "Cash", depot_name: "Depot")
    share = create_security!(name: "Again Ltd")
    deposit!(world, "5000", ~D[2026-04-01])

    book_days!(world, share, [
      {~D[2026-04-01], buy: {"10", "100"}, close: "100"},
      {~D[2026-04-28], sell: {"10", "110"}, close: "110"},
      {~D[2026-04-30], buy: {"10", "100"}, close: "120"},
      {~D[2026-05-02], close: "126"}
    ])

    lines = lines!(world, level: :security, view: view_over!([world.depot], []).id)

    assert returns(band(lines, "Again Ltd")) == ["0.1", nil, "0.1", "0.1", "0.155", "0.155"]
    assert returns(lines.parent) == ["0.1", "0.1", "0.32", "0.32", "0.386", "0.386"]
  end
end
