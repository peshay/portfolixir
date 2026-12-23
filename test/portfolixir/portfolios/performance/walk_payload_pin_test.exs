defmodule Portfolixir.Portfolios.Performance.WalkPayloadPinTest do
  # The performance walk over one synthetic ledger that holds every kind of
  # booking the walk reduces: its figures by name, and the walks that keep
  # more apart against the plain one.
  use Portfolixir.DataCase, async: true

  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]
  import Portfolixir.StoredRows, only: [store_close!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      cross_trade!: 3,
      delivery!: 5,
      delivery!: 6,
      deposit!: 3,
      deposit!: 4,
      put_quote!: 3,
      put_quotes!: 2,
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
    {{"portfolio", "max"}, {"0.00031694", "0.00021", "0", "104628.6689", "104573.6972"}},
    {{"portfolio", "1y"}, {"-0.00100987", "-0.000993", "105165.7731", "104628.6689", "-432.95"}},
    {{"portfolio", "ytd"}, {"-0.00203211", "-0.004116", "104875.1893", "104628.6689", "-33.5"}},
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
    {{"portfolio in the view", "max"}, {"0.00227542", "0.001004", "0", "97846.7171", "97600.25"}},
    {{"portfolio in the view", {:year, 2023}},
     {"0.00600319", "0.006206", "0", "98945.8411", "98333.75"}},
    {{"portfolio in the view", {:year, 2024}},
     {"-0.00196596", "-0.001975", "98945.8411", "98051.0086", "-700"}},
    {{"portfolio in the view", @half},
     {"-0.00026657", "-0.000123", "98868.1933", "98945.8411", "83.75"}},
    {{"portfolio in the view", @june},
     {"-0.00927062", "-0.110616", "99198.3374", "98278.7077", "0"}},
    {{"view", "max"}, {"0.00260174", "0.001123", "0", "98326.7171", "98050.25"}},
    {{"view", {:year, 2024}}, {"-0.001599", "-0.001613", "98945.8411", "98536.0086", "-250"}},
    {{"view", @june}, {"-0.0091024", "-0.108713", "99658.3374", "98751.2077", "0"}},
    {{"everything", "max"}, {"0.00077496", "0.000319", "0", "107658.6689", "107573.6972"}},
    {{"everything", "1y"}, {"-0.0009122", "-0.000896", "108188.2731", "107658.6689", "-432.95"}},
    {{"everything", {:year, 2024}},
     {"-0.00323935", "-0.003253", "105662.8223", "107910.1893", "2600.55"}},
    {{"everything", @june}, {"-0.00865955", "-0.103687", "109133.3185", "108188.2731", "0"}}
  ]

  # {scope, period}, then its result, its remainder (interest, fees and taxes
  # of no trade, currency effect on cash) and each position's contribution.
  @contributions [
    {{"portfolio", "max"},
     {"54.9717", ["4.2682", "-25.75", "-225.4367"],
      "Alpha 47.25 Beta 72.4 Delta -45 Epsilon 15 Eta 200 Gamma 22 Iota 6.75 Theta 1.4902 Zeta -18"}},
    {{"portfolio", "ytd"},
     {"-213.0204", ["0", "0", "-40.2288"],
      "Alpha -7.5 Eta -100 Gamma -2 Iota -7 Theta -5.7915 Zeta -50.5"}},
    {{"portfolio", {:year, 2023}},
     {"656.1751", ["3.1", "-7.25", "27.3109"],
      "Alpha 36 Beta 72.4 Delta 60 Epsilon 15 Eta 375 Gamma 14 Iota 10 Theta 25.6142 Zeta 25"}},
    {{"portfolio", {:year, 2024}},
     {"-388.183", ["1.1682", "-18.5", "-212.5187"],
      "Alpha 18.75 Delta -105 Eta -75 Gamma 10 Iota 3.75 Theta -18.3325 Zeta 7.5"}},
    {{"portfolio", @half},
     {"-51.0258", ["3.1", "-7.25", "-44.9236"],
      "Alpha -5 Beta -12.6 Delta 42 Epsilon 15 Eta -50 Gamma -20 Iota 10 Theta -6.3522 Zeta 25"}},
    {{"portfolio", @june},
     {"-957.5454", ["1.1682", "0", "-44.0839"],
      "Alpha 18.75 Eta -900 Gamma 5 Iota 6.25 Theta 0.3703 Zeta -45"}},
    {{"later portfolio", {:year, 2024}}, {"35", ["0", "0", "0"], "Alpha 24.5 Beta 10.5"}},
    {{"later portfolio", @june}, {"12.5", ["0", "0", "0"], "Alpha 8.75 Beta 3.75"}},
    {{"portfolio in the view", "max"},
     {"246.4671", ["3.1", "-25.75", "-16.773"],
      "Alpha 31.25 Beta 72.4 Delta -45 Epsilon 15 Eta 200 Gamma 22 Iota 6.75 Theta 1.4902 Zeta -18"}},
    {{"portfolio in the view", {:year, 2024}},
     {"-194.8325", ["0", "-18.5", "0"],
      "Alpha 0.75 Delta -105 Eta -75 Gamma 10 Iota 3.75 Theta -18.3325 Zeta 7.5"}},
    {{"view", "max"},
     {"276.4671", ["3.1", "-25.75", "-16.773"],
      "Alpha 52.25 Beta 81.4 Delta -45 Epsilon 15 Eta 200 Gamma 22 Iota 6.75 Theta 1.4902 Zeta -18"}},
    {{"view", {:year, 2024}},
     {"-159.8325", ["0", "-18.5", "0"],
      "Alpha 25.25 Beta 10.5 Delta -105 Eta -75 Gamma 10 Iota 3.75 Theta -18.3325 Zeta 7.5"}},
    {{"everything", "max"},
     {"84.9717", ["4.2682", "-25.75", "-225.4367"],
      "Alpha 68.25 Beta 81.4 Delta -45 Epsilon 15 Eta 200 Gamma 22 Iota 6.75 Theta 1.4902 Zeta -18"}},
    {{"everything", {:year, 2024}},
     {"-353.183", ["1.1682", "-18.5", "-212.5187"],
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

  # A figure as the tables write it: rounded, without trailing zeros.
  defp figure(nil, _places), do: nil

  defp figure(decimal, places),
    do: decimal |> Decimal.round(places) |> Decimal.normalize() |> Decimal.to_string(:normal)

  # The rows a table does not read back, each with what is read now.
  defp moved(rows, read) do
    for {name, pinned} <- rows,
        now = read.(name),
        now != pinned,
        do: {name, pinned: pinned, read: now}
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

        {figure(read.ttwror, 8), figure(read.irr, 6), figure(read.start_value, 4),
         figure(read.end_value, 4), figure(read.net_external_flows, 4)}
      end)

    contributions =
      moved(@contributions, fn {scope, period} ->
        {:ok, read} = contribution(scopes[scope], period)
        {figure(read.totals.result, 4), remainder(read), positions(read)}
      end)

    days =
      for({name, date, _, scope, worth} <- @placeholder_closes, do: {{name, date, scope}, worth})
      |> moved(fn {_name, date, scope} ->
        figure(Enum.find(walks[scope].daily, &(&1.date == date)).value, 4)
      end)

    changed = periods ++ contributions ++ days
    assert changed == [], "figures moved:\n" <> Enum.map_join(changed, "\n", &inspect/1)

    assert Map.new(Registry.analytics(), &{&1, Registry.computation_version!(&1)}) == %{
             performance_analysis: 6,
             performance_view_analysis: 6,
             performance_contribution: 8,
             performance_view_contribution: 8,
             performance_bands: 5,
             performance_view_bands: 5,
             benchmark_comparison: 7,
             portfolio_metrics: 4,
             policy_findings: 7,
             security_metrics: 1,
             security_cycles: 1
           }
  end

  defp remainder(read) do
    for line <- [:interest, :standalone_fees_and_taxes, :cash_currency_effect],
        do: figure(read.remainder[line], 4)
  end

  # "Alpha 47.25 Beta 72.4": the contributions in the order of the names.
  defp positions(read) do
    read.positions
    |> Enum.sort_by(& &1.name)
    |> Enum.map_join(" ", &"#{&1.name} #{figure(&1.contribution, 4)}")
  end

  # A window from the first booking, windows that start later, and one
  # before the history: the walk is seeded only where the window starts after
  # the first booking.
  @seeded_periods ["max", "ytd", {:year, 2023}, @half, @june, @before]

  # The kept figures and their window, without the flag that chose the walk.
  defp kept(nil), do: nil
  defp kept(kept), do: Map.update!(kept, :window, &Map.take(&1, [:start, :end]))

  # User story (security review 2026-10-12, K08; ADR-0051 I9):
  # As the reviewer holding the contribution walk to ADR-0051's I9,
  # I want the walk a contribution read runs from its window's baseline day
  # to answer what the full walk answers on every day it walks,
  # so that starting at the window saves the days before it and nothing
  # else.
  #
  # Acceptance criteria:
  # - For each portfolio, a view-narrowed portfolio, a view across
  #   portfolios and the Everything view, and each period, the walk
  #   from the baseline day keeps the full walk's first date, and its days
  #   from the baseline day on are the full walk's: identical, but for the
  #   baseline day's basis step, which no window reads; a portfolio's walk
  #   starts on the baseline day, and a view's merged series walks no
  #   earlier day of a seeded portfolio.
  # - The period's summary and the kept per-position figures are identical
  #   to the full contribution walk's.
  test "a contribution walk from the window's baseline day answers what the full walk answers" do
    %{scopes: scopes} = ledger!()

    for {name, {portfolio, _view} = scope} <- scopes,
        plain = walk(scope),
        period <- @seeded_periods do
      label = "#{name} #{inspect(period)}"
      full = kept_walk(scope, period, [])
      seeded = kept_walk(scope, period, from_baseline: true)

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

      assert Map.drop(seeded_summary, [:as_of, :stale]) ==
               Map.drop(plain_summary, [:as_of, :stale]),
             label

      assert kept(seeded.contribution) == kept(full.contribution), label
    end
  end
end
