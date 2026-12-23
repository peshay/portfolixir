defmodule Portfolixir.Portfolios.Performance.BandsTest do
  # The value chart's bands (FR-53): the performance walk's series split by
  # security or by category. The filter stands in bands_filter_test.exs, the
  # bands' own returns in bands_returns_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3, digits: 1]
  import Portfolixir.BandReads, only: [band: 2, gaps: 2, worth_on: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      delivery!: 5,
      deposit!: 3,
      deposit!: 4,
      put_quote!: 3,
      put_quotes!: 2,
      put_rate!: 3,
      put_targets!: 2,
      sell!: 3,
      tree!: 1,
      view_over!: 2
    ]

  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Bands

  @today ~D[2026-06-30]

  # -- the synthetic world ------------------------------------------------------
  #
  # Invented figures only. One EUR-base portfolio with a EUR and a USD cash
  # account, each with its own depot. EUR/USD 1.25, then 1.6 from
  # 2026-04-27: rates whose reciprocals terminate (0.8, 0.625), so every
  # figure is exact in Decimal and computable by hand.
  #
  #   2025-12-01  deposit 10000 EUR, deposit 1000 USD
  #               buy Alpha 10 @ 100 EUR; buy Ucorp 5 @ 80 USD (Cash USD)
  #   2026-02-02  buy Beta 20 @ 50 EUR
  #   2026-03-02  buy Alpha 5 @ 110 EUR
  #   2026-03-16  dividend Alpha 15 EUR
  #   2026-04-01  inbound delivery Ghost 5, no price, never quoted
  #   2026-05-04  sell Beta 20 @ 55, fees 2
  #   2026-05-15  removal 500 EUR
  #
  # Quotes: Alpha 100 (2025-12-01), 110 (2026-03-02), 120 (2026-06-01);
  # Beta 50 (2026-02-02), 55 (2026-04-01); Ucorp 80 (2025-12-01), 90
  # (2026-06-01).
  #
  # A second portfolio pays in 1000 EUR and buys 5 Alpha at 100 on
  # 2025-12-01. The view sees both portfolios' EUR accounts and depots, not
  # the USD ones.
  defp bands_world do
    world = base_world(name: "Bands", cash_name: "Cash EUR", depot_name: "Depot EUR")
    side = base_world(name: "Side", cash_name: "Side Cash", depot_name: "Side Depot")

    usd =
      world.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot USD")
      |> Map.put(:portfolio, world.portfolio)

    [alpha, beta, ghost] =
      Enum.map(~w(Alpha Beta Ghost), &create_security!(name: &1, ticker: nil))

    ucorp = create_security!(name: "Ucorp", ticker: nil, currency: "USD")
    start = ~D[2025-12-01]

    put_rate!("USD", ~D[2025-11-18], "1.25")
    put_rate!("USD", ~D[2026-04-27], "1.6")

    deposit!(world, "10000", start)
    deposit!(usd, "1000", start, currency: "USD")
    buy!(world, alpha, quantity: "10", price: "100", date: start)
    buy!(usd, ucorp, quantity: "5", price: "80", date: start, currency: "USD")
    deposit!(side, "1000", start)
    buy!(side, alpha, quantity: "5", price: "100", date: start)

    buy!(world, beta, quantity: "20", price: "50", date: ~D[2026-02-02])
    buy!(world, alpha, quantity: "5", price: "110", date: ~D[2026-03-02])
    book_cash!(world, "dividend", "15", ~D[2026-03-16], security_id: alpha.id)
    delivery!(world, "inbound_delivery", ghost, "5", ~D[2026-04-01])
    sell!(world, beta, quantity: "20", price: "55", fees: "2", date: ~D[2026-05-04])
    book_cash!(world, "removal", "500", ~D[2026-05-15])

    put_quotes!(alpha, [{start, "100"}, {~D[2026-03-02], "110"}, {~D[2026-06-01], "120"}])
    put_quotes!(beta, [{~D[2026-02-02], "50"}, {~D[2026-04-01], "55"}])
    put_quotes!(ucorp, [{start, "80"}, {~D[2026-06-01], "90"}])

    %{
      world: world,
      view: view_over!([world.depot, side.depot], [world.cash, side.cash]),
      alpha: alpha,
      beta: beta,
      ucorp: ucorp
    }
  end

  # The tree "Strategy": Growth holds Alpha, Income holds Beta itself and
  # Ucorp through its child Dividends; Ghost is filed nowhere.
  defp strategy!(w) do
    tree = tree!("Strategy")
    growth = category!(tree, "Growth")
    income = category!(tree, "Income")
    assign!(w.alpha, growth)
    assign!(w.beta, income)
    assign!(w.ucorp, category!(tree, "Dividends", parent_id: income.id))
    %{tree: tree, growth: growth}
  end

  # The bands of `world`'s portfolio, ytd unless `opts` say otherwise.
  defp bands!(world, opts) do
    {:ok, result} =
      Bands.for_portfolio(world.portfolio.id, Keyword.merge([period: "ytd", today: @today], opts))

    result
  end

  # -- the bands ------------------------------------------------------------------

  # The whole history, windows that start later or end earlier, a year after
  # today and a range before the history.
  @periods [
    "max",
    "ytd",
    {:year, 2025},
    {:year, 2027},
    {:range, ~D[2026-02-01], ~D[2026-04-30]},
    {:range, ~D[2024-01-01], ~D[2024-06-30]}
  ]

  # User story (I23, FR-53):
  # As a local portfolio maintainer,
  # I want the value chart split into bands by total, by category or by
  # security, each band's daily values adding up to the line,
  # so that I see what my wealth is made of without the line changing.
  #
  # Acceptance criteria:
  # - At every level, in the portfolio, the narrowed and the view forms, the
  #   bands' values sum exactly, day by day, to the performance read's series
  #   of the same period, and the bands' dates are the series' dates.
  # - The total level is one band: the series itself.
  # - Across portfolios a security both hold is one band of both holdings,
  #   and the cash is the cash of both: Alpha (15 + 5) x 120, cash 8438 + 500.
  test "on every day the bands sum exactly to the series' value, at every level" do
    %{world: world, view: view} = w = bands_world()
    tree = strategy!(w).tree
    pid = world.portfolio.id
    today = [today: @today]

    scopes = [
      {"portfolio", &Bands.for_portfolio(pid, &1), Performance.analysis(pid, today)},
      {"portfolio in the view", &Bands.for_portfolio(pid, [view: view.id] ++ &1),
       Performance.analysis(pid, [view: view.id] ++ today)},
      {"view", &Bands.for_view(view.id, &1), Performance.view_analysis(view.id, today)},
      {"everything", &Bands.for_view(nil, &1), Performance.view_analysis(nil, today)}
    ]

    for {scope, read, walk} <- scopes,
        period <- @periods,
        {:ok, %{series: series}} = Performance.summarise(walk, period),
        level <- [:total, :category, :security] do
      label = "#{scope} #{inspect(period)} #{level}"
      {:ok, result} = read.([period: period, level: level, classification_id: tree.id] ++ today)
      values = Enum.map(series, & &1.value)

      assert result.dates == Enum.map(series, & &1.date), label
      assert gaps(result, values) == [], label

      if level == :total and series != [],
        do: assert([%{key: "total", values: ^values}] = result.bands, label)
    end

    {:ok, everything} = Bands.for_view(nil, [period: "ytd", level: :security] ++ today)

    assert worth_on(everything, @today) ==
             %{"Alpha" => "2400", "Beta" => "0", "Cash" => "8938", "Ghost" => "0"}
             |> Map.put("Ucorp", "281.25")
  end

  # User story (I23, FR-53; Sprint 27 plan D-5):
  # As a local portfolio maintainer,
  # I want a buy to show as a step in its own band, a security with no price
  # to count zero as the line counts it, and each band's change over the
  # period without the money moved in or out,
  # so that the stack tells composition honestly and "Veränderung" says how
  # the band did, not how much I added.
  #
  # Acceptance criteria:
  # - Alpha steps from 1000 (10 at 100) to 1650 (15 at 110) on the day 5 were
  #   bought, Beta from 0 to 1000 on the day it was bought.
  # - Ghost, delivered without a price and never quoted, is a band of zeros.
  # - A security band's change is (end − start − net flows) / start, its net
  #   flows ADR-0051's. Without a start value it is none: Beta and Ghost, not
  #   held at the baseline, and every band of a window that starts with the
  #   history.
  # - The cash band's net flows are the scope's net external flows less the
  #   positions' net flows (−500 − 450 = −950), the total band's the net
  #   external flows.
  # - The share is the band's value over the bands' sum on the last day.
  # - Sorted by change, the largest change comes first and a band without one
  #   last, those by name; also the cash, the first band of all, where the
  #   window opened with none.
  test "a buy is a step in its band, and a band's change leaves its flows out" do
    %{world: world} = bands_world()
    result = bands!(world, level: :security, sort: :change)

    for {date, alpha, beta} <- [
          {~D[2026-02-01], "1000", "0"},
          {~D[2026-02-02], "1000", "1000"},
          {~D[2026-03-01], "1000", "1000"},
          {~D[2026-03-02], "1650", "1000"}
        ] do
      assert %{"Alpha" => ^alpha, "Beta" => ^beta} = worth_on(result, date)
    end

    assert Enum.uniq(Enum.map(band(result, "Ghost").values, &digits/1)) == ["0"]

    # Name, start value, net flows, end value, change. The money changes,
    # 250 − 92 − 38.75 + 100, are the period's result, 219.25.
    assert Enum.map(result.bands, &figures/1) == [
             {"Alpha", "1000", "550", "1800", "0.25"},
             {"Cash", "9480", "-950", "8438", digits(Decimal.div(-92, 9480))},
             # 5 x 80 USD at 0.8, 5 x 90 USD at 0.625.
             {"Ucorp", "320", "0", "281.25", "-0.12109375"},
             {"Beta", "0", "-100", "0", nil},
             {"Ghost", "0", "0", "0", nil}
           ]

    assert result.sort == :change

    assert_decimal(
      band(result, "Alpha").share,
      Decimal.div(1800, Decimal.new("10519.25")),
      "Alpha's share"
    )

    assert [total] = bands!(world, level: :total).bands

    assert figures(total) ==
             {"Total", "10800", "-500", "10519.25",
              digits(Decimal.div(Decimal.new("219.25"), 10_800))}

    assert_decimal(total.share, "1", "the total's share")

    first = bands!(world, period: {:range, ~D[2025-12-01], ~D[2025-12-31]}, level: :security)
    assert Enum.map(first.bands, & &1.change) == [nil, nil, nil]

    # 1000 paid in and spent before the window, 10 x 125 at its end.
    spent = base_world(name: "Spent")
    share = create_security!(name: "Share", ticker: nil)
    deposit!(spent, "1000", ~D[2025-12-01])
    buy!(spent, share, quantity: "10", price: "100", date: ~D[2025-12-01])
    put_quotes!(share, [{~D[2025-12-01], "100"}, {~D[2026-03-02], "125"}])

    assert Enum.map(bands!(spent, level: :security, sort: :change).bands, &figures/1) == [
             {"Share", "1000", "0", "1250", "0.25"},
             {"Cash", "0", "0", "0", nil}
           ]
  end

  defp figures(band) do
    {band.name, digits(band.start_value), digits(band.net_flows), digits(band.end_value),
     digits(band.change)}
  end

  # User story (I23, FR-53; Sprint 27 plan D-5):
  # As a local portfolio maintainer,
  # I want a security I moved to another category to be drawn in the category
  # it has now, over the whole period,
  # so that the stack follows my classification as it is stored, without a
  # history it does not have.
  #
  # Acceptance criteria:
  # - Beta, filed under Income and then moved to Growth, is in Growth on every
  #   day of the window, and Income holds Ucorp alone.
  # - The basis says that a security is drawn in its category of today.
  test "a security that changed category is in its category of today for the whole window" do
    %{world: world, beta: beta} = w = bands_world()
    %{tree: tree, growth: growth} = strategy!(w)
    opts = [level: :category, classification_id: tree.id]

    before = bands!(world, opts)
    assign!(beta, growth)
    now = bands!(world, opts)

    # Beta is worth 1000, then 1100 from 2026-04-01, and is sold in May.
    for {date, filed, refiled} <- [
          {~D[2026-02-02], {"1000", "1320"}, {"2000", "320"}},
          {~D[2026-04-01], {"1650", "1420"}, {"2750", "320"}},
          {~D[2026-06-30], {"1800", "281.25"}, {"1800", "281.25"}}
        ] do
      assert growth_and_income(before, date) == filed, "before, #{date}"
      assert growth_and_income(now, date) == refiled, "now, #{date}"
    end

    assert now.computation_basis.category_change =~ "category of today"
  end

  defp growth_and_income(result, date) do
    %{"Growth" => growth, "Income" => income} = worth_on(result, date)
    {growth, income}
  end

  # User story (I23, FR-53; Sprint 27 plan D-5, board 01 A and the closing
  # act's design critic, D4):
  # As a local portfolio maintainer,
  # I want at most eight bands, the smallest merged into "other" on top of
  # the stack,
  # so that the chart stays readable, the rest never sits where the largest
  # band belongs, and the same data always draws the same bands.
  #
  # Acceptance criteria:
  # - Seven securities and the cash are eight bands, each under its own name.
  # - Nine securities and the cash are ten bands: the cash keeps its own, the
  #   six largest securities by value on the window's last day keep theirs,
  #   and the other three merge into other, eight bands in all.
  # - A tie on the last day's value is broken by name, never by id: Zulu
  #   (booked first, the smaller id) merges and Able keeps its band. A tie in
  #   value and name alike is no reason to look at an id: both merge.
  # - other carries its members and sums them day by day.
  # - By size the largest band comes first, by change (0 for each) the names
  #   decide; other is the last band either way, though its 130 are more than
  #   Able's 100 and its name comes before Quill's. The basis says so.
  test "more than eight bands merge the smallest into other, the last band whatever the sort" do
    world = base_world(name: "Many", cash_name: "Cash", depot_name: "Depot")
    deposit!(world, "10000", ~D[2025-12-01])

    hold! = fn name, price ->
      security = create_security!(name: name, ticker: nil)
      buy!(world, security, quantity: "1", price: price, date: ~D[2025-12-01])
      put_quote!(security, ~D[2025-12-01], price)
    end

    names = fn result -> Enum.map(result.bands, & &1.name) end

    for {name, price} <- [
          {"Zulu", "100"},
          {"Able", "100"},
          {"Big 1", "900"},
          {"Big 2", "800"},
          {"Big 3", "700"},
          {"Big 4", "600"},
          {"Quill", "500"}
        ],
        do: hold!.(name, price)

    assert names.(bands!(world, level: :security)) ==
             ["Cash", "Big 1", "Big 2", "Big 3", "Big 4", "Quill", "Able", "Zulu"]

    hold!.("Tiny 2", "20")
    hold!.("Tiny 1", "10")
    result = bands!(world, level: :security)

    assert names.(result) ==
             ["Cash", "Big 1", "Big 2", "Big 3", "Big 4", "Quill", "Able", "Other"]

    assert names.(bands!(world, level: :security, sort: :change)) ==
             ["Able", "Big 1", "Big 2", "Big 3", "Big 4", "Cash", "Quill", "Other"]

    other = band(result, "Other")
    assert other.key == "other"
    assert Enum.map(other.members, & &1.name) == ["Zulu", "Tiny 2", "Tiny 1"]
    assert Enum.uniq(Enum.map(other.values, &digits/1)) == ["130"]

    assert result.computation_basis.merge_rule =~
             "other is always the last band, on top of the stack"

    hold!.("Able", "100")
    twins = bands!(world, level: :security)
    assert names.(twins) == ["Cash", "Big 1", "Big 2", "Big 3", "Big 4", "Quill", "Other"]

    assert Enum.map(band(twins, "Other").members, & &1.name) ==
             ["Able", "Able", "Zulu", "Tiny 2", "Tiny 1"]
  end

  # User story (I23, FR-53; Sprint 27 plan D-5):
  # As a local portfolio maintainer,
  # I want the category stack to follow the tree my allocation targets use
  # when I name none,
  # so that the chart and the drift table speak about the same categories.
  #
  # Acceptance criteria:
  # - Without a classification_id, the category level stacks by the tree of
  #   the scope's active target plan's categories (chosen_by targets).
  # - With no target in the scope, it stacks by the default steering tree,
  #   the first custom classification (chosen_by default); a view's own plan
  #   is another scope than the portfolio's.
  # - A requested tree is used as asked (chosen_by requested).
  # - The basis states the rule. At the total and the security level it says
  #   that the level groups by no classification, in both scales.
  test "the default classification is the one the allocation targets use, else the first tree" do
    world = base_world()
    first = tree!("First")
    second = tree!("Second")
    growth = category!(second, "Growth")
    view = view_over!([world.depot], [world.cash])

    chosen = fn opts ->
      %{classification: tree} = bands!(world, [level: :category] ++ opts)
      {tree.id, tree.chosen_by}
    end

    assert chosen.([]) == {first.id, :default}
    put_targets!(world, [{growth, "0.5"}])
    assert chosen.([]) == {second.id, :targets}
    assert chosen.(view: view.id) == {first.id, :default}
    assert chosen.(classification_id: first.id) == {first.id, :requested}

    assert bands!(world, level: :category).computation_basis.classification =~
             "allocation targets"

    for level <- [:total, :security], scale <- [:value, :ttwror] do
      result = bands!(world, level: level, scale: scale)

      assert result.computation_basis.classification =~
               "none: this level groups by no classification",
             "#{level}, #{scale}"
    end
  end

  # User story (I23, FR-53, FR-56, FR-57):
  # As the operating agent,
  # I want a wrong level, sort, scale, period or id refused by name,
  # so that I never read a stack I did not ask for.
  #
  # Acceptance criteria, for a portfolio and for a view across portfolios:
  # - An unknown level, sort, scale, period and classification, and an
  #   unknown view, are each an error naming it.
  # - An unknown category, a category of another tree than the requested one
  #   and a filter that is neither an id nor :unclassified are one at every
  #   level.
  test "a request that names no known level, sort, scale, period, tree, category or view is refused" do
    pid = base_world().portfolio.id
    growth = category!(tree!("Strategy"), "Growth")
    other = tree!("Other")

    unknown = [
      {[level: :sector], :invalid_level},
      {[sort: :name], :invalid_sort},
      {[scale: :percent], :invalid_scale},
      {[scale: "ttwror"], :invalid_scale},
      {[period: "2y"], :invalid_period},
      {[classification_id: -1], :classification_not_found}
    ]

    filters =
      for level <- [:total, :category, :security],
          {filter, reason} <- [
            {[category_id: -1], :category_not_found},
            {[category_id: growth.id, classification_id: other.id],
             :category_outside_classification},
            {[category_id: "none"], :invalid_category}
          ],
          do: {[level: level] ++ filter, reason}

    not_refused =
      for {opts, reason} <- unknown ++ filters,
          answer <- [Bands.for_portfolio(pid, opts), Bands.for_view(nil, opts)],
          answer != {:error, reason},
          do: {opts, reason, answer}

    assert not_refused == []
    assert Bands.for_portfolio(pid, view: -1) == {:error, :view_not_found}
    assert Bands.for_view(-1, []) == {:error, :view_not_found}
  end

  # User story (#1510, ADR-0051 §1's sentence of 2026-12-03, FR-53):
  # As a maintainer who reads a view's value chart in bands,
  # I want a top-up's fee to fall where it falls for a trade wholly inside
  # the view,
  # so that the security's band shows the market's move, not my broker's
  # fee.
  #
  # Acceptance criteria (10 P at 100 in a view without the cash account, 2
  # more bought at 100 with a fee of 5; the day of that top-up, narrowed and
  # across portfolios):
  # - P's band starts at 1,000, ends at 1,200, flows 200 in and changes 0.
  # - The cash band carries the fee: net flows 5, no value.
  test "in a view without its cash account a top-up's fee falls on the cash band" do
    world = base_world(name: "Top-up", cash_name: "Outside", depot_name: "Inside")
    share = create_security!(name: "P", ticker: nil)
    view = view_over!([world.depot], [])
    day = ~D[2026-03-15]

    deposit!(world, "1205", ~D[2026-03-01])
    buy!(world, share, quantity: "10", price: "100", date: ~D[2026-03-01])
    buy!(world, share, quantity: "2", price: "100", fees: "5", date: day)
    put_quotes!(share, [{~D[2026-03-01], "100"}, {day, "100"}])

    opts = [period: {:range, day, day}, today: day, level: :security]
    {:ok, across} = Bands.for_view(view.id, opts)

    for {scope, result} <- [
          {"narrowed", bands!(world, [view: view.id] ++ opts)},
          {"across portfolios", across}
        ] do
      assert Enum.map(result.bands, &figures/1) == [
               {"P", "1000", "200", "1200", "0"},
               {"Cash", "0", "5", "0", nil}
             ],
             scope
    end
  end

  # -- the bound when a quotient does not terminate (closing act, M2) ------------

  # Four USD securities and one EUR one in three categories, at EUR/USD
  # 1.0832, then 1.0917 from 2026-03-10: a USD value over these rates does
  # not terminate, so the walk rounds at Decimal's 34 significant digits.
  defp rounding_world do
    world = base_world(name: "Dollar Bands", cash_name: "Cash EUR", depot_name: "Depot EUR")

    usd =
      world.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot USD")
      |> Map.put(:portfolio, world.portfolio)

    put_rate!("USD", ~D[2025-11-18], "1.0832")
    put_rate!("USD", ~D[2026-03-10], "1.0917")
    deposit!(world, "10000", ~D[2025-12-01])
    deposit!(usd, "5000", ~D[2025-12-01], currency: "USD")

    tree = tree!("Regions")
    [a, b, c] = Enum.map(~w(Alpha Beta Gamma), &category!(tree, &1))

    for {name, price, later, quantity, category, currency} <- [
          {"U1", "123.45", "124.56", "7", a, "USD"},
          {"U2", "77.13", "78.24", "11", b, "USD"},
          {"U3", "41.97", "43.08", "3", c, "USD"},
          {"E1", "99.99", "101.10", "13", a, "EUR"},
          {"U4", "250.01", "251.12", "2", b, "USD"}
        ] do
      security = create_security!(name: name, currency: currency)
      into = if currency == "USD", do: usd, else: world

      buy!(into, security,
        quantity: quantity,
        price: price,
        date: ~D[2025-12-02],
        currency: currency
      )

      put_quotes!(security, [{~D[2025-12-02], price}, {~D[2026-02-02], later}])
      assign!(security, category)
    end

    %{world: world, tree: tree}
  end

  # User story (I23, FR-53; the closing act's money lens, M2):
  # As the operator's agent adding up the bands of a category stack in a
  # foreign currency,
  # I want the payload to say how far the sum may sit from the series, and
  # the sum to keep to it,
  # so that I do not mistake Decimal's rounding for a missing amount.
  #
  # Acceptance criteria:
  # - At the security and total levels the bands of this world sum exactly
  #   to the series on every day, though a USD value over 1.0832 or 1.0917
  #   does not terminate.
  # - At the category level the sum is within one unit in the 34th
  #   significant digit of the day's value per band added, and on some day it
  #   is not exact, so the bound is exercised.
  # - `computation_basis.input_series` states that bound, and that it applies
  #   only at the category level and only when a quotient does not terminate.
  test "a category stack sums to the series within one unit in the 34th digit when FX does not terminate" do
    %{world: world, tree: tree} = rounding_world()
    pid = world.portfolio.id
    today = [today: @today]

    for {scope, read, walk} <- [
          {"portfolio", &Bands.for_portfolio(pid, &1), Performance.analysis(pid, today)},
          {"everything", &Bands.for_view(nil, &1), Performance.view_analysis(nil, today)}
        ],
        {:ok, %{series: [_ | _] = series}} = Performance.summarise(walk, "ytd"),
        level <- [:total, :category, :security] do
      label = "#{scope} #{level}"
      {:ok, result} = read.([period: "ytd", level: level, classification_id: tree.id] ++ today)
      gaps = gaps(result, Enum.map(series, & &1.value))

      if level == :category do
        assert gaps != [], "#{label}: every day is exact"
        assert_within(gaps, length(result.bands), label)
      else
        assert gaps == [], label
      end

      assert result.computation_basis.input_series =~
               "at the category level, the bands' sum may differ from the series by at most " <>
                 "one unit in the 34th significant digit per band added, and only when a " <>
                 "conversion quotient does not terminate"
    end
  end

  defp assert_within(gaps, units, label) do
    for {date, gap} <- gaps, do: assert(Decimal.lte?(gap, units), "#{label} #{date}: #{gap}")
  end
end
