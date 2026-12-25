defmodule Portfolixir.Portfolios.Performance.WalkPayloadPinTest do
  # The performance walk over one synthetic ledger that holds every kind of
  # booking the walk reduces: its figures by name, and the walks that keep
  # more apart against the plain one.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 2]
  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]
  import Portfolixir.StoredRows, only: [store_close!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      cross_trade!: 3,
      delivery!: 5,
      delivery!: 6,
      deposit!: 3,
      deposit!: 4,
      put_quote!: 3,
      put_quotes!: 2,
      put_rate!: 3,
      security_transfer!: 6,
      sell!: 3,
      split!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Derived.Registry
  alias Portfolixir.Fx
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Contribution

  @today ~D[2025-06-30]

  # -- the ledger -------------------------------------------------------------

  # Weekly closes from `from` to `to`, a gentle synthetic wave above `base`.
  defp weekly(from, to, base) do
    from
    |> Date.range(to, 7)
    |> Enum.with_index(fn date, i -> {date, wave(base, rem(i * 7, 23), 4)} end)
  end

  defp wave(base, step, divisor),
    do: Decimal.add(Decimal.new(base), Decimal.div(Decimal.new(step), divisor))

  defp weekly_rates!(currency, from, to, base) do
    rates =
      from
      |> Date.range(to, 7)
      |> Enum.with_index(fn date, i ->
        %{
          base_currency: "EUR",
          quote_currency: currency,
          date: date,
          rate: wave(base, rem(i * 3, 11), 100),
          source: "manual"
        }
      end)

    {:ok, _count} = Fx.upsert_many(rates)
  end

  # A position quoted long before its first booking (Alpha), one sold out
  # while its closes go on, with a dividend after the sale (Beta), one sold
  # and bought again (Gamma), a retired one whose only later close comes
  # after its sale (Delta), one never quoted while held (Epsilon), one priced
  # by its trade until its first close (Zeta), a split (Eta), a dollar
  # position (Theta), a delivery without a price (Iota), a booking before
  # 1970, every cash kind, and a second portfolio that starts later. The view
  # sees the first portfolio's main depot and cash account and the later
  # portfolio's depot.
  defp ledger! do
    world = base_world(name: "Pin Depot", cash_name: "Pin Cash", depot_name: "Pin Depot")
    later = base_world(name: "Pin Later", cash_name: "Later Cash", depot_name: "Later Depot")

    usd =
      world.portfolio
      |> add_depot(cash_name: "Pin USD", depot_name: "Pin USD Depot", currency: "USD")
      |> Map.put(:portfolio, world.portfolio)

    reserve =
      add_depot(world.portfolio, cash_name: "Pin Reserve", depot_name: "Pin Reserve Depot")

    [alpha, beta, gamma, delta, epsilon, zeta, eta, iota] =
      for name <- ~w(Alpha Beta Gamma Delta Epsilon Zeta Eta Iota),
          do: create_security!(name: name, ticker: nil)

    theta = create_security!(name: "Theta", ticker: nil, currency: "USD")

    weekly_rates!("USD", ~D[2022-06-06], @today, "1.05")
    put_quotes!(alpha, weekly(~D[2022-06-06], @today, "50"))
    put_quotes!(beta, weekly(~D[2022-06-06], @today, "30"))
    put_quotes!(gamma, weekly(~D[2022-06-06], @today, "80"))
    put_quotes!(delta, weekly(~D[2022-06-06], ~D[2023-05-29], "60"))
    put_quote!(delta, ~D[2024-09-02], "41.5")
    put_quotes!(epsilon, weekly(~D[2024-03-04], @today, "47"))
    put_quotes!(zeta, weekly(~D[2023-08-07], @today, "22"))
    put_quotes!(eta, weekly(~D[2022-06-06], ~D[2024-04-08], "10"))
    put_quotes!(eta, weekly(~D[2024-04-15], @today, "5"))
    put_quotes!(theta, weekly(~D[2022-06-06], @today, "120"))
    put_quotes!(iota, weekly(~D[2022-06-06], @today, "15"))

    deposit!(world, "250", ~D[1960-05-02])
    deposit!(world, "100000", ~D[2023-01-02])
    deposit!(usd, "5000", ~D[2023-01-02], currency: "USD")

    buy!(world, alpha, quantity: "10", price: "50", date: ~D[2023-03-01], fees: "1.50")
    buy!(world, alpha, quantity: "5", price: "52.25", date: ~D[2024-02-01])
    security_transfer!(world, world.depot, reserve.depot, alpha, "4", ~D[2024-03-15])

    buy!(world, beta, quantity: "20", price: "30", date: ~D[2023-02-01])
    sell!(world, beta, quantity: "20", price: "33.10", date: ~D[2023-09-15], taxes: "2.40")
    book_cash!(world, "dividend", "12.80", ~D[2023-10-02], security_id: beta.id)

    buy!(world, gamma, quantity: "8", price: "80", date: ~D[2023-04-03])
    sell!(world, gamma, quantity: "8", price: "81.75", date: ~D[2023-07-03])
    buy!(world, gamma, quantity: "4", price: "82", date: ~D[2024-05-02])

    buy!(world, delta, quantity: "6", price: "60", date: ~D[2023-02-15])
    buy!(world, delta, quantity: "1", price: "70", date: ~D[2023-08-01])
    sell!(world, delta, quantity: "7", price: "55", date: ~D[2024-01-10])
    {:ok, _} = Catalog.update_security(Actor.owner_ui(), delta, %{is_retired: true})

    buy!(world, epsilon, quantity: "3", price: "40", date: ~D[2023-05-02])
    sell!(world, epsilon, quantity: "3", price: "45", date: ~D[2023-11-01])

    buy!(world, zeta, quantity: "10", price: "20", date: ~D[2023-06-01])
    delivery!(world, "outbound_delivery", zeta, "2", ~D[2025-03-03], price: "0")

    buy!(world, eta, quantity: "100", price: "10", date: ~D[2023-03-15])
    split!(eta, ~D[2024-04-15], {2, 1})

    cross_trade!(world, theta,
      quantity: "4",
      price: "120",
      settled: "457.14",
      gross: "458.14",
      fees: "1",
      date: ~D[2023-05-15]
    )

    delivery!(world, "inbound_delivery", iota, "5", ~D[2023-10-10])
    delivery!(world, "outbound_delivery", iota, "2", ~D[2025-02-03])

    cash_transfer!(world, world.cash, reserve.cash, "2000", ~D[2023-06-15])
    stated_balance!(reserve.cash, "2100.55", ~D[2024-08-30])
    book_cash!(world, "fee", "7.25", ~D[2023-09-01])
    book_cash!(world, "fee", "3.10", ~D[2024-07-01], security_id: alpha.id)
    book_cash!(world, "tax", "15.40", ~D[2024-02-20])
    book_cash!(world, "interest", "3.10", ~D[2023-12-29])
    book_cash!(usd, "interest", "1.25", ~D[2024-06-28], currency_code: "USD")
    book_cash!(world, "removal", "500", ~D[2024-10-01])

    deposit!(later, "3000", ~D[2024-01-03])
    buy!(later, alpha, quantity: "7", price: "51", date: ~D[2024-01-04])
    buy!(later, beta, quantity: "3", price: "31", date: ~D[2024-03-01])

    view = view_over!([world.depot, later.depot], [world.cash])

    %{
      scopes: %{
        "portfolio" => {world.portfolio.id, nil},
        "later portfolio" => {later.portfolio.id, nil},
        "portfolio in the view" => {world.portfolio.id, view.id},
        "view" => {nil, view.id},
        "everything" => {nil, nil}
      },
      securities: Map.new([alpha, beta, zeta, epsilon, eta, theta, iota], &{&1.name, &1})
    }
  end

  # -- the walks of a scope: a portfolio, whole or in a view, or all of them ----

  defp walk({nil, view}), do: Performance.view_analysis(view, today: @today)

  defp walk({portfolio, view}),
    do: Performance.analysis(portfolio, view: view, today: @today)

  # The walk that keeps each position's figures apart inside `period`.
  defp kept_walk({nil, view}, period, opts) do
    scope = Buckets.load_global_scope(view)
    Performance.view_contribution_analysis(view, scope, period, [today: @today] ++ opts)
  end

  defp kept_walk({portfolio, view}, period, opts) do
    scope = Buckets.load_scope(portfolio, view)
    Performance.contribution_analysis(portfolio, scope, period, [today: @today] ++ opts)
  end

  defp contribution({nil, view}, period),
    do: Contribution.for_view(view, period: period, today: @today)

  defp contribution({portfolio, view}, period),
    do: Contribution.for_portfolio(portfolio, view: view, period: period, today: @today)

  # -- the figures ------------------------------------------------------------

  @half {:range, ~D[2023-07-01], ~D[2023-12-31]}
  @june {:range, ~D[2024-06-01], ~D[2024-06-30]}
  @january {:range, ~D[2023-01-02], ~D[2023-01-31]}
  @before {:range, ~D[2020-01-01], ~D[2022-12-31]}

  # {scope, period}, then its TTWROR, IRR, start value, end value and net
  # external flows.
  @period_figures [
    {{"portfolio", "max"}, {"0.00031606", "0.00021", "0", "104628.6689", "104573.6972"}},
    {{"portfolio", "1y"}, {"-0.00101074", "-0.000993", "105165.7731", "104628.6689", "-432.95"}},
    {{"portfolio", "ytd"}, {"-0.00203299", "-0.004116", "104875.1893", "104628.6689", "-33.5"}},
    {{"portfolio", {:year, 2023}}, {"0.00606077", "0.006287", "0", "105662.8223", "105006.6472"}},
    {{"portfolio", {:year, 2024}},
     {"-0.0036846", "-0.003677", "105662.8223", "104875.1893", "-399.45"}},
    {{"portfolio", @january}, {"-0.00041237", "-0.005178", "0", "104879.6296", "104922.8972"}},
    {{"portfolio", @half}, {"-0.00067488", "-0.000963", "105630.0981", "105662.8223", "83.75"}},
    {{"portfolio", @june}, {"-0.00902295", "-0.107814", "106123.3185", "105165.7731", "0"}},
    {{"portfolio", @before}, {"0", nil, "0", "0", "0"}},
    {{"later portfolio", "max"}, {"0.01", "0.006699", "0", "3030", "3000"}},
    {{"later portfolio", {:year, 2023}}, {"0", nil, "0", "0", "0"}},
    {{"later portfolio", {:year, 2024}}, {"0.01166667", "0.011731", "0", "3035", "3000"}},
    {{"later portfolio", @june}, {"0.00415282", "0.053544", "3010", "3022.5", "0"}},
    {{"portfolio in the view", "max"}, {"0.00227404", "0.001004", "0", "97846.7171", "97600.25"}},
    {{"portfolio in the view", {:year, 2023}},
     {"0.00600319", "0.006206", "0", "98945.8411", "98333.75"}},
    {{"portfolio in the view", {:year, 2024}},
     {"-0.00196596", "-0.001975", "98945.8411", "98051.0086", "-700"}},
    {{"portfolio in the view", @half},
     {"-0.00026657", "-0.000123", "98868.1933", "98945.8411", "83.75"}},
    {{"portfolio in the view", @june},
     {"-0.00927062", "-0.110616", "99198.3374", "98278.7077", "0"}},
    {{"view", "max"}, {"0.00260031", "0.001123", "0", "98326.7171", "98050.25"}},
    {{"view", {:year, 2024}}, {"-0.001599", "-0.001613", "98945.8411", "98536.0086", "-250"}},
    {{"view", @june}, {"-0.0091024", "-0.108713", "99658.3374", "98751.2077", "0"}},
    {{"everything", "max"}, {"0.00077409", "0.000319", "0", "107658.6689", "107573.6972"}},
    {{"everything", "1y"}, {"-0.00091307", "-0.000896", "108188.2731", "107658.6689", "-432.95"}},
    {{"everything", {:year, 2024}},
     {"-0.00323935", "-0.003253", "105662.8223", "107910.1893", "2600.55"}},
    {{"everything", @june}, {"-0.00865955", "-0.103687", "109133.3185", "108188.2731", "0"}}
  ]

  # {scope, period}, then its result, its remainder (interest, fees and taxes
  # of no trade, currency effect on cash, value without an exchange rate) and
  # each position's contribution.
  @contributions [
    {{"portfolio", "max"},
     {"54.9717", ["4.2682", "-25.75", "-225.4367", "0"],
      "Alpha 47.25 Beta 72.4 Delta -45 Epsilon 15 Eta 200 Gamma 22 Iota 6.75 Theta 1.4902 Zeta -18"}},
    {{"portfolio", "ytd"},
     {"-213.0204", ["0", "0", "-40.2288", "0"],
      "Alpha -7.5 Eta -100 Gamma -2 Iota -7 Theta -5.7915 Zeta -50.5"}},
    {{"portfolio", {:year, 2023}},
     {"656.1751", ["3.1", "-7.25", "27.3109", "0"],
      "Alpha 36 Beta 72.4 Delta 60 Epsilon 15 Eta 375 Gamma 14 Iota 10 Theta 25.6142 Zeta 25"}},
    {{"portfolio", {:year, 2024}},
     {"-388.183", ["1.1682", "-18.5", "-212.5187", "0"],
      "Alpha 18.75 Delta -105 Eta -75 Gamma 10 Iota 3.75 Theta -18.3325 Zeta 7.5"}},
    {{"portfolio", @half},
     {"-51.0258", ["3.1", "-7.25", "-44.9236", "0"],
      "Alpha -5 Beta -12.6 Delta 42 Epsilon 15 Eta -50 Gamma -20 Iota 10 Theta -6.3522 Zeta 25"}},
    {{"portfolio", @june},
     {"-957.5454", ["1.1682", "0", "-44.0839", "0"],
      "Alpha 18.75 Eta -900 Gamma 5 Iota 6.25 Theta 0.3703 Zeta -45"}},
    {{"later portfolio", {:year, 2024}}, {"35", ["0", "0", "0", "0"], "Alpha 24.5 Beta 10.5"}},
    {{"later portfolio", @june}, {"12.5", ["0", "0", "0", "0"], "Alpha 8.75 Beta 3.75"}},
    {{"portfolio in the view", "max"},
     {"246.4671", ["3.1", "-25.75", "-16.773", "0"],
      "Alpha 31.25 Beta 72.4 Delta -45 Epsilon 15 Eta 200 Gamma 22 Iota 6.75 Theta 1.4902 Zeta -18"}},
    {{"portfolio in the view", {:year, 2024}},
     {"-194.8325", ["0", "-18.5", "0", "0"],
      "Alpha 0.75 Delta -105 Eta -75 Gamma 10 Iota 3.75 Theta -18.3325 Zeta 7.5"}},
    {{"view", "max"},
     {"276.4671", ["3.1", "-25.75", "-16.773", "0"],
      "Alpha 52.25 Beta 81.4 Delta -45 Epsilon 15 Eta 200 Gamma 22 Iota 6.75 Theta 1.4902 Zeta -18"}},
    {{"view", {:year, 2024}},
     {"-159.8325", ["0", "-18.5", "0", "0"],
      "Alpha 25.25 Beta 10.5 Delta -105 Eta -75 Gamma 10 Iota 3.75 Theta -18.3325 Zeta 7.5"}},
    {{"everything", "max"},
     {"84.9717", ["4.2682", "-25.75", "-225.4367", "0"],
      "Alpha 68.25 Beta 81.4 Delta -45 Epsilon 15 Eta 200 Gamma 22 Iota 6.75 Theta 1.4902 Zeta -18"}},
    {{"everything", {:year, 2024}},
     {"-353.183", ["1.1682", "-18.5", "-212.5187", "0"],
      "Alpha 43.25 Beta 10.5 Delta -105 Eta -75 Gamma 10 Iota 3.75 Theta -18.3325 Zeta 7.5"}}
  ]

  # Closes of 0 and below, as a release before the plausibility bounds could
  # store them, on days without a close of the ledger's: the security, the
  # day, the close, a scope that holds the position, and what that scope is
  # worth on that day.
  @placeholder_closes [
    {"Alpha", ~D[2023-06-30], "0", "portfolio", "105630.0981"},
    {"Alpha", ~D[2023-12-31], "-3", "portfolio", "105662.8223"},
    {"Alpha", ~D[2024-05-30], "0", "portfolio", "106123.3185"},
    {"Alpha", ~D[2024-06-30], "0", "portfolio", "105165.7731"},
    {"Zeta", ~D[2023-07-03], "0", "portfolio", "104929.86"},
    {"Epsilon", ~D[2023-08-01], "0", "portfolio", "105092.3875"},
    {"Eta", ~D[2024-04-14], "0", "portfolio", "105224.6282"},
    {"Theta", ~D[2023-08-15], "-0.01", "portfolio", "105334.4687"},
    {"Iota", ~D[2024-01-03], "0", "portfolio", "105745.3164"},
    {"Beta", ~D[2024-03-05], "0", "later portfolio", "3030"}
  ]

  # The rows a table does not read back, each with what is read now.
  defp moved(rows, read) do
    rows
    |> Enum.map(fn {name, pinned} -> {name, pinned: pinned, read: read.(name)} end)
    |> Enum.reject(fn {_name, row} -> row[:read] == row[:pinned] end)
  end

  # User story (ADR-0051's amendment of 2026-11-21; ADR-0039 §5):
  # As the operator and the agent reading performance figures,
  # I want each figure of the walk to stay what it is until its formula
  # changes, also where an older release stored a close of 0 or below,
  # so that no change of how the walk loads or skips days moves a figure
  # unseen.
  #
  # Acceptance criteria:
  # - Each scope's return, values and flows of a period, and each position's
  #   contribution with the remainder lines, read as the tables name them.
  # - A stored close of 0 or below is no price: the scope is worth on that
  #   day what the last close above 0 makes it.
  # - The figures stand beside the computation versions they were taken
  #   under: whoever moves a figure raises the versions that served the old
  #   one.
  test "every scope and period reads its named figures, over closes of 0 and below" do
    %{scopes: scopes, securities: securities} = ledger!()

    for {name, date, close, _scope, _value} <- @placeholder_closes,
        do: store_close!(securities[name], date, close)

    walks = Map.new(scopes, fn {name, scope} -> {name, walk(scope)} end)

    periods =
      moved(@period_figures, fn {scope, period} ->
        {:ok, read} = Performance.summarise(walks[scope], period)

        {digits(read.ttwror, 8), digits(read.irr, 6), digits(read.start_value, 4),
         digits(read.end_value, 4), digits(read.net_external_flows, 4)}
      end)

    contributions =
      moved(@contributions, fn {scope, period} ->
        {:ok, read} = contribution(scopes[scope], period)
        {digits(read.totals.result, 4), remainder(read), positions(read)}
      end)

    days =
      for({name, date, _, scope, worth} <- @placeholder_closes, do: {{name, date, scope}, worth})
      |> moved(fn {_name, date, scope} ->
        digits(Enum.find(walks[scope].daily, &(&1.date == date)).value, 4)
      end)

    changed = periods ++ contributions ++ days
    assert changed == [], "figures moved:\n" <> Enum.map_join(changed, "\n", &inspect/1)

    assert Map.new(Registry.analytics(), &{&1, Registry.computation_version!(&1)}) == %{
             performance_analysis: 7,
             performance_view_analysis: 7,
             performance_contribution: 9,
             performance_view_contribution: 9,
             performance_bands: 6,
             performance_view_bands: 6,
             benchmark_comparison: 9,
             portfolio_metrics: 5,
             policy_findings: 8,
             security_metrics: 1,
             security_cycles: 1
           }
  end

  defp remainder(read) do
    for line <- [:interest, :standalone_fees_and_taxes, :cash_currency_effect, :unrated_value],
        do: digits(read.remainder[line], 4)
  end

  # "Alpha 47.25 Beta 72.4": the contributions in the order of the names.
  defp positions(read) do
    read.positions
    |> Enum.sort_by(& &1.name)
    |> Enum.map_join(" ", &"#{&1.name} #{digits(&1.contribution, 4)}")
  end

  # -- every variant of the walk against the plain one --------------------------

  # The ledger beside one more portfolio, which no pinned figure reads: dollar
  # trades through the euro account that carry fees and taxes, two buys of
  # one share on one day, one of them through the dollar account; a franc
  # account and a franc share (Nu) bought before the franc's first rate, in May
  # and inside June, in which that rate comes (#1690); a share bought at another price than its close
  # (Kappa), and one delivered before its first close (Lambda). Its scopes
  # are the four ways a walk is scoped: this portfolio, whole and in a view,
  # and all portfolios, in the ledger's view and everything.
  defp compared_ledger! do
    %{scopes: scopes} = ledger!()
    world = base_world(name: "Pin Cross", cash_name: "Cross Cash", depot_name: "Cross Depot")

    usd =
      world.portfolio
      |> add_depot(cash_name: "Cross USD", depot_name: "Cross USD Depot", currency: "USD")
      |> Map.put(:portfolio, world.portfolio)

    deposit!(world, "3000", ~D[2024-05-06])
    deposit!(usd, "1000", ~D[2024-05-06], currency: "USD")
    francs = cash!(world.portfolio, "Cross CHF", "CHF")
    deposit!(%{world | cash: francs}, "500", ~D[2024-05-06], currency: "CHF")

    nu = create_security!(name: "Nu", ticker: nil, currency: "CHF")
    put_quotes!(nu, [{~D[2024-05-20], "50"}, {~D[2024-06-10], "53"}, {~D[2024-06-24], "51"}])

    for date <- [~D[2024-05-20], ~D[2024-06-03]],
        do:
          cross_trade!(world, nu,
            quantity: "3",
            price: "50",
            settled: "155",
            gross: "155",
            date: date
          )

    put_rate!("CHF", ~D[2024-06-10], "0.96")
    put_rate!("CHF", ~D[2024-06-19], "0.93")

    [kappa, lambda] =
      for name <- ~w(Kappa Lambda), do: create_security!(name: name, ticker: nil)

    mu = create_security!(name: "Mu", ticker: nil, currency: "USD")
    put_quote!(kappa, ~D[2024-06-05], "44")
    put_quotes!(lambda, [{~D[2024-06-13], "20"}, {~D[2024-06-24], "24"}])
    put_quotes!(mu, [{~D[2024-05-06], "100"}, {~D[2024-06-04], "110"}, {~D[2024-06-24], "125"}])

    cross_trade!(world, mu,
      quantity: "10",
      price: "100",
      settled: "930",
      fees: "5",
      taxes: "1",
      gross: "936",
      date: ~D[2024-05-13]
    )

    cross_trade!(world, mu,
      quantity: "5",
      price: "110",
      settled: "510",
      fees: "3.50",
      taxes: "0.50",
      gross: "514",
      date: ~D[2024-06-04]
    )

    buy!(usd, mu, quantity: "2", price: "110", fees: "1", date: ~D[2024-06-04], currency: "USD")

    cross_trade!(world, mu,
      type: "sell",
      quantity: "6",
      price: "120",
      settled: "665",
      fees: "4",
      taxes: "2",
      gross: "659",
      date: ~D[2024-06-18]
    )

    buy!(world, kappa, quantity: "10", price: "40", date: ~D[2024-06-05])
    delivery!(world, "inbound_delivery", lambda, "5", ~D[2024-06-06])
    view = view_over!([world.depot], [world.cash])

    scopes = %{
      "portfolio" => {world.portfolio.id, nil},
      "portfolio in a view" => {world.portfolio.id, view.id},
      "view" => scopes["view"],
      "everything" => scopes["everything"]
    }

    %{scopes: scopes, kappa: kappa, lambda: lambda}
  end

  # User story (FR-41, FR-53, FR-57; ADR-0051 §5, I9):
  # As a local portfolio maintainer,
  # I want the walk that keeps each position's figures apart, and the one
  # that also keeps each day's values for the stacked chart, to change
  # nothing it already computes,
  # so that the contribution table and the bands stand beside my line, my
  # TTWROR and my IRR without moving them.
  #
  # Acceptance criteria, for every scope and period:
  # - With contributions kept and with bands kept, the walk's days, names and
  #   basis and the summary read from it are the plain walk's; a window with
  #   a walked day holds positions, any other holds none.
  # - The bands leave the kept positions and lines as they are.
  # - The bands' days are the series' days. On each, the securities and the
  #   cash add up to the series' value and the basis steps to its basis step;
  #   over the window, a security's flows add up to its net flows, and the
  #   start values with the baseline day's cash to the start value.
  # - A trade away from the close, and the first close after a delivery
  #   without a price, keep their basis step under their own security:
  #   10 x (44 - 40) = 40 and 5 x 20 = 100.
  test "the walk that keeps contributions or bands apart answers what the plain walk answers" do
    %{scopes: scopes, kappa: kappa, lambda: lambda} = compared_ledger!()

    walks = for {name, scope} <- scopes, do: {name, scope, walk(scope)}

    for {name, scope, plain} <- walks, period <- ["max", {:year, 2023}, @june, @before] do
      {:ok, summary} = Performance.summarise(plain, period)
      contributions = kept_walk(scope, period, [])
      bands = kept_walk(scope, period, bands: true)

      for {variant, kept} <- [{"contributions kept", contributions}, {"bands kept", bands}] do
        label = "#{variant}: #{name} #{inspect(period)}"
        assert kept.daily == plain.daily, label
        assert unkept(kept) == unkept(plain), label

        {:ok, kept_summary} = Performance.summarise(kept, period)
        assert MemoProbe.figures(kept_summary) == MemoProbe.figures(summary), label

        if summary.start_date,
          do: assert(kept.contribution.positions != %{}, label),
          else: assert(kept.contribution == nil, label)
      end

      label = "bands kept: #{name} #{inspect(period)}"
      assert without_days(bands.contribution) == window_only(contributions.contribution), label
      assert_days_add_up(bands, summary, label)
    end

    bands = kept_walk(scopes["portfolio"], @june, bands: true)

    for {security, date, step} <- [{kappa, ~D[2024-06-05], "40"}, {lambda, ~D[2024-06-13], "100"}] do
      assert digits(bands.contribution.days[date].basis[security.id], 4) == step, security.name
    end
  end

  # What a walk answers beside the figures it keeps apart.
  defp unkept(walk), do: walk |> Map.delete(:contribution) |> MemoProbe.figures()

  # The kept figures without what the bands add.
  defp without_days(nil), do: nil

  defp without_days(kept),
    do: kept |> Map.drop([:days, :cash_start, :day_flows, :day_trips]) |> window_only()

  # The kept figures and their window, without the flags that chose the walk.
  defp window_only(nil), do: nil
  defp window_only(kept), do: Map.update!(kept, :window, &Map.take(&1, [:start, :end]))

  defp assert_days_add_up(%{contribution: nil}, summary, label),
    do: assert(summary.series == [], label)

  defp assert_days_add_up(%{contribution: kept, daily: daily}, summary, label) do
    steps = Map.new(daily, &{&1.date, &1.basis})
    assert Enum.sort(Map.keys(kept.days), Date) == Enum.map(summary.series, & &1.date), label

    for point <- summary.series do
      %{date: date, value: value} = point
      day = kept.days[date]

      assert adds_up?([day.cash | Map.values(day.securities)], value),
             "#{label}: worth on #{date}"

      assert adds_up?(Map.values(day.basis), steps[date]), "#{label}: basis steps on #{date}"
    end

    for {id, position} <- kept.positions do
      flows = for {_date, %{flows: %{^id => flow}}} <- kept.days, do: flow
      assert adds_up?(flows, position.net_flows), "#{label}: flows of #{kept.securities[id].name}"
    end

    starts = for {_id, position} <- kept.positions, do: position.start_value
    assert adds_up?([kept.cash_start | starts], summary.start_value), "#{label}: start value"
  end

  # The ledger's rates do not terminate, so the 34th digit of a sum follows
  # its order: equal to 20 decimals is equal.
  defp adds_up?(terms, total) do
    sum = Enum.reduce(terms, Decimal.new("0"), &Decimal.add/2)
    Decimal.equal?(Decimal.round(sum, 20), Decimal.round(total, 20))
  end

  # A window from the first booking, one that starts before the split and one
  # after it, and one before the history: the walk is seeded only where the
  # window starts after the first booking.
  @seeded_periods [{:year, 2023}, @half, @june, @before]

  # User story (security review 2026-10-12, K08; ADR-0051 I9):
  # As the reviewer holding the contribution walk to ADR-0051's I9,
  # I want the walk a contribution read runs from its window's baseline day
  # to answer what the full walk answers on every day it walks,
  # so that starting at the window saves the days before it and nothing
  # else.
  #
  # Acceptance criteria:
  # - For a portfolio, a portfolio narrowed by a view, a view across
  #   portfolios and the Everything view, and each period, the walk
  #   from the baseline day keeps the full walk's first date, and its days
  #   from the baseline day on are the full walk's: identical, but for the
  #   baseline day's basis step, which no window reads; a portfolio's walk
  #   starts on the baseline day, and a view's merged series walks no
  #   earlier day of a seeded portfolio.
  # - The period's summary, the kept per-position figures and the bands' days
  #   are identical to the full walk's.
  test "a contribution walk from the window's baseline day answers what the full walk answers" do
    %{scopes: scopes} = compared_ledger!()

    walks = for {name, scope} <- scopes, do: {name, scope, walk(scope)}

    for {name, {portfolio, _view} = scope, plain} <- walks, period <- @seeded_periods do
      label = "#{name} #{inspect(period)}"
      full = kept_walk(scope, period, bands: true)
      seeded = kept_walk(scope, period, bands: true, from_baseline: true)

      assert seeded.first_date == plain.first_date, label

      {:ok, plain_summary} = Performance.summarise(plain, period)
      {:ok, seeded_summary} = Performance.summarise(seeded, period)

      baseline = plain_summary.start_date && Date.add(plain_summary.start_date, -1)

      if baseline && Date.compare(baseline, plain.first_date) == :gt do
        walked = &Enum.drop_while(&1, fn point -> Date.compare(point.date, baseline) == :lt end)
        [first | rest] = walked.(seeded.daily)
        [plain_first | plain_rest] = walked.(plain.daily)

        assert first.date == baseline, label
        assert Map.delete(first, :basis) == Map.delete(plain_first, :basis), label
        skipped = Enum.take_while(seeded.daily, &(Date.compare(&1.date, baseline) == :lt))

        if portfolio do
          # The walk itself starts on the baseline day.
          assert hd(seeded.daily).date == baseline and skipped == [], label
        else
          # The merged series counts zero on the days no seeded walk walked.
          assert Enum.all?(skipped, &Decimal.equal?(&1.value, 0)), label
        end

        assert rest == plain_rest, label
      else
        # A window from the first booking on has no earlier day to skip.
        assert seeded.daily == plain.daily, label
      end

      assert MemoProbe.figures(seeded_summary) == MemoProbe.figures(plain_summary), label
      assert window_only(seeded.contribution) == window_only(full.contribution), label
    end
  end
end
