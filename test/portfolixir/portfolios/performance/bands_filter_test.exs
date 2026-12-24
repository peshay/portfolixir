defmodule Portfolixir.Portfolios.Performance.BandsFilterTest do
  # The filter of the value chart's bands (FR-56): one category's subtree, or
  # what the tree files nowhere, split at every level.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3, digits: 1]
  import Portfolixir.BandReads, only: [band: 2, bands!: 2, gaps: 2, worth_on: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 1,
      book_cash!: 4,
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
      sell!: 3,
      tree!: 1
    ]

  alias Portfolixir.Portfolios.Performance

  @today ~D[2026-06-30]

  # The names `filter_world/0` stores, none of them a word of the basis.
  @stored_names ~r/Sectors|Equity|Tech|Chips|Value|Bonds/

  # Invented figures only. One EUR-base portfolio with a EUR and a USD cash
  # account. EUR/USD 1.25, then 1.6 from 2026-04-28 (reciprocals 0.8 and
  # 0.625: every figure exact and computable by hand). The window is ytd,
  # 2026-01-01 to 2026-06-30, its baseline day 2025-12-31.
  #
  # The tree "Sectors": Equity with the sub-categories Tech (with its own
  # sub-category Chips) and Value; Bonds without one; Dormant, which holds
  # nothing. Direct Co is filed in Equity itself, Soft AG in Tech itself,
  # Chip Inc (USD) in Chips, Bank SE, Ghost and Short Ltd in Value, Bund in
  # Bonds; Loose plc nowhere. Soft AG was first filed in Value and then
  # re-filed in Tech (a category change).
  #
  #   2025-12-01  deposit 10000 EUR, 1000 USD; buy Direct Co 10 @ 100,
  #               Chip Inc 5 @ 80 USD, Bank SE 20 @ 50, Soft AG 4 @ 25,
  #               Loose plc 3 @ 10
  #   2026-02-02  buy Bund 10 @ 100                       (a buy)
  #   2026-02-10  buy Soft AG 4 @ 30                      (a buy)
  #   2026-03-02  sell Bank SE 20 @ 55                    (a sale)
  #   2026-04-01  inbound delivery Ghost 5, never quoted  (an unpriced day)
  #   2026-04-15  removal 12000 EUR; 2026-04-22 deposit 12000 EUR
  #               (the EUR cash negative for seven days)
  #   2026-05-11  sell Short Ltd 2 @ 40, held none: −2 until
  #   2026-05-20  buy Short Ltd 2 @ 45                    (a negative band)
  #
  # Quotes: Direct Co 100, 120 from 2026-03-02; Chip Inc 80, 96 USD from
  # 2026-05-04; Soft AG 25, 30 from 2026-02-10; Bank SE 50, 55 from
  # 2026-03-02; Short Ltd 40 from 2026-05-11, 45 from 2026-05-20; Bund 100;
  # Loose plc 10, 12 from 2026-06-01.
  defp filter_world do
    world = base_world(name: "Filter", cash_name: "Cash EUR", depot_name: "Depot EUR")

    usd =
      world.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot USD")
      |> Map.put(:portfolio, world.portfolio)

    start = ~D[2025-12-01]
    put_rate!("USD", ~D[2025-11-19], "1.25")
    put_rate!("USD", ~D[2026-04-28], "1.6")
    deposit!(world, "10000", start)
    deposit!(usd, "1000", start, currency: "USD")

    [direct, soft, bank, ghost, short, bund, loose] =
      Enum.map(
        ["Direct Co", "Soft AG", "Bank SE", "Ghost", "Short Ltd", "Bund", "Loose plc"],
        &create_security!(name: &1, ticker: nil)
      )

    chip = create_security!(name: "Chip Inc", ticker: nil, currency: "USD")

    buy!(world, direct, quantity: "10", price: "100", date: start)
    buy!(usd, chip, quantity: "5", price: "80", date: start, currency: "USD")
    buy!(world, bank, quantity: "20", price: "50", date: start)
    buy!(world, soft, quantity: "4", price: "25", date: start)
    buy!(world, loose, quantity: "3", price: "10", date: start)
    buy!(world, bund, quantity: "10", price: "100", date: ~D[2026-02-02])
    buy!(world, soft, quantity: "4", price: "30", date: ~D[2026-02-10])
    sell!(world, bank, quantity: "20", price: "55", date: ~D[2026-03-02])
    delivery!(world, "inbound_delivery", ghost, "5", ~D[2026-04-01])
    book_cash!(world, "removal", "12000", ~D[2026-04-15])
    deposit!(world, "12000", ~D[2026-04-22])
    sell!(world, short, quantity: "2", price: "40", date: ~D[2026-05-11])
    buy!(world, short, quantity: "2", price: "45", date: ~D[2026-05-20])

    put_quotes!(direct, [{start, "100"}, {~D[2026-03-02], "120"}])
    put_quotes!(chip, [{start, "80"}, {~D[2026-05-04], "96"}])
    put_quotes!(soft, [{start, "25"}, {~D[2026-02-10], "30"}])
    put_quotes!(bank, [{start, "50"}, {~D[2026-03-02], "55"}])
    put_quotes!(short, [{~D[2026-05-11], "40"}, {~D[2026-05-20], "45"}])
    put_quotes!(bund, [{~D[2026-02-02], "100"}])
    put_quotes!(loose, [{start, "10"}, {~D[2026-06-01], "12"}])

    tree = tree!("Sectors")
    equity = category!(tree, "Equity", color: "#445566")
    tech = category!(tree, "Tech", parent_id: equity.id)
    chips = category!(tree, "Chips", parent_id: tech.id)
    value = category!(tree, "Value", parent_id: equity.id)
    bonds = category!(tree, "Bonds")
    dormant = category!(tree, "Dormant")

    assign!(direct, equity)
    assign!(soft, value)
    assign!(chip, chips)
    for security <- [bank, ghost, short], do: assign!(security, value)
    assign!(bund, bonds)
    # The category change: Soft AG moves from Value to Tech.
    assign!(soft, tech)

    %{
      world: world,
      tree: tree,
      equity: equity,
      tech: tech,
      chips: chips,
      value: value,
      bonds: bonds,
      dormant: dormant,
      in_equity: [bank, chip, direct, ghost, short, soft],
      loose: loose
    }
  end

  # A filter's id, how the read chose its tree, how the basis calls the filter
  # and the line it is compared with.
  defp named(:unclassified),
    do: {:unclassified, :requested, "unclassified", "the unclassified band's line, the filter's"}

  defp named(%{id: id}),
    do:
      {id, :category, "category #{id}",
       "the line of category #{id}, the filter's band one level up"}

  defp sum(result, field) do
    result.bands |> Enum.map(&Map.fetch!(&1, field)) |> Enum.reduce(&Decimal.add/2)
  end

  # User story (FR-56, I29; Sprint 28 plan S1, D-1 criterion 7; AGENTS.md
  # metric rule):
  # As a local portfolio maintainer whose classification has sub-categories,
  # I want a category filter to split the category into its direct
  # sub-categories, each over its subtree, and a band „‹name› (direkt)“ for
  # what is filed in the category itself, and „Nicht zugeordnet“ to be a
  # filter as well,
  # so that I read a tree with several levels one level at a time, the parts
  # always add up to the whole I clicked, and I see what my tree files
  # nowhere.
  #
  # Acceptance criteria:
  # - `category_id` at the category level answers one band per direct
  #   sub-category holding something (key `category:<id>`) plus one band of
  #   kind `direct` (key `direct:<id>`, the category's id and name, no
  #   colour) for the securities filed in the category itself; no cash, no
  #   unclassified. A category without sub-categories is one band, its own;
  #   so is the filter at the total level, „the filtered category's line“;
  #   at the securities level it is one band per security of the subtree.
  # - `:unclassified` answers the securities the tree files nowhere, one
  #   band at the category and total levels.
  # - On every day the filtered bands sum exactly to the filter's band of the
  #   read one level up; so do their start values and net flows.
  # - The read names its filter, stacks in the category's own tree, and its
  #   basis says what a band is at that level. In both scales the basis names
  #   the category and the tree by their kind and id, never by their stored
  #   names, which travel as data (ADR-0054 §4).
  # - Pinned by hand, with a buy, a sale, a re-filed security, an unpriced
  #   day, a negative cash day, a USD security and a band negative for nine
  #   days.
  test "a filter's bands are the parts of its category, summing to its band one level up" do
    f = filter_world()
    in_tree = [classification_id: f.tree.id]
    unfiltered = bands!(f.world, [level: :category] ++ in_tree)
    # Without a requested tree a category stacks in its own.
    equity = bands!(f.world, level: :category, category_id: f.equity.id)
    tech = bands!(f.world, level: :category, category_id: f.tech.id)

    category = &{"category:#{&1.id}", &1.name}
    direct = &{"direct:#{&1.id}", &1.name}
    security = &{"security:#{&1.id}", &1.name}
    unclassified = {"unclassified", "Unclassified"}

    undivided = &"category #{&1.id} has no sub-categories, so one band"
    line = &"the filtered category's line, keyed category:#{&1.id}"

    # Level, filter, the bands it answers, its band one level up, what the
    # basis says a band is.
    for {level, filter, bands, parent, meaning} <- [
          {:category, f.equity, [category.(f.tech), category.(f.value), direct.(f.equity)],
           band(unfiltered, "Equity"),
           "one band per direct sub-category of category #{f.equity.id} "},
          {:category, f.tech, [category.(f.chips), direct.(f.tech)], band(equity, "Tech"),
           "plus one band of kind direct (key direct:#{f.tech.id}"},
          {:category, f.value, [category.(f.value)], band(equity, "Value"), undivided.(f.value)},
          {:category, f.chips, [category.(f.chips)], band(tech, "Chips"), undivided.(f.chips)},
          {:category, f.bonds, [category.(f.bonds)], band(unfiltered, "Bonds"),
           undivided.(f.bonds)},
          {:total, f.equity, [category.(f.equity)], band(unfiltered, "Equity"), line.(f.equity)},
          {:total, f.tech, [category.(f.tech)], band(equity, "Tech"), line.(f.tech)},
          {:security, f.equity, Enum.map(f.in_equity, security), band(unfiltered, "Equity"),
           "one band per security filed under category #{f.equity.id} or any of its descendants"},
          {:security, :unclassified, [security.(f.loose)], band(unfiltered, "Unclassified"),
           "one band per security the classification files nowhere, no cash"},
          {:category, :unclassified, [unclassified], band(unfiltered, "Unclassified"),
           "one band, unclassified"},
          {:total, :unclassified, [unclassified], band(unfiltered, "Unclassified"),
           "one band, unclassified"}
        ] do
      {id, chosen_by, named, parent_line} = named(filter)
      label = "#{level} level, filter #{inspect(id)}"
      result = bands!(f.world, [level: level, category_id: id] ++ in_tree)
      lines = bands!(f.world, [level: level, category_id: id, scale: :ttwror] ++ in_tree)

      assert Enum.sort(Enum.map(result.bands, &{&1.key, &1.name})) == Enum.sort(bands), label
      assert result.dates == unfiltered.dates, label
      assert gaps(result, parent.values) == [], label
      assert_decimal(sum(result, :start_value), parent.start_value, "#{label}: start value")
      assert_decimal(sum(result, :net_flows), parent.net_flows, "#{label}: net flows")

      assert {result.category_id, is_nil(result.category)} == {id, filter == :unclassified}, label
      assert {result.classification.id, result.classification.chosen_by} == {f.tree.id, chosen_by}

      for basis <- [result.computation_basis, lines.computation_basis] do
        assert basis.filter =~ "#{named}: the securities", label
        assert basis.level =~ meaning, label
        assert basis.classification =~ "classification #{f.tree.id} (", label
        refute inspect(basis) =~ @stored_names, label
      end

      assert lines.computation_basis.reference == "parent: " <> parent_line, label

      assert result.computation_basis.input_series =~
               "with category_id, the bands sum to the filter's band one level up",
             label
    end

    assert equity.category == %{id: f.equity.id, name: "Equity", color: "#445566"}
    assert equity.classification == %{id: f.tree.id, name: "Sectors", chosen_by: :category}
    refute inspect(equity.computation_basis) =~ @stored_names

    # The read without a filter: the roots, the cash and what is filed
    # nowhere, Loose plc's 3 at 12; its cash is negative in April.
    assert {unfiltered.category_id, unfiltered.category} == {nil, nil}
    assert unfiltered.computation_basis.filter =~ "none"
    assert unfiltered.computation_basis.classification =~ "classification #{f.tree.id} ("
    refute inspect(unfiltered.computation_basis) =~ @stored_names

    assert %{"Bonds" => "1000", "Equity" => "1740", "Unclassified" => "36", "Cash" => _} =
             worth_on(unfiltered, @today)

    assert map_size(worth_on(unfiltered, @today)) == 4
    assert "-" <> _ = worth_on(unfiltered, ~D[2026-04-15])["Cash"]

    # Direct Co 10 at 100, then at 120; Tech Chip Inc 5 x 80 USD x 0.8, then
    # 5 x 96 USD x 0.625, and Soft AG 4 x 25, then 8 x 30, in Tech also on
    # the days before it was re-filed; Value Bank SE 1000, sold in March, and
    # Short Ltd -2 x 40.
    for {date, own, in_tech, in_value} <- [
          {~D[2026-01-15], "1000", "420", "1000"},
          {~D[2026-03-02], "1200", "560", "0"},
          {~D[2026-05-15], "1200", "540", "-80"},
          {~D[2026-05-20], "1200", "540", "0"},
          {~D[2026-06-30], "1200", "540", "0"}
        ] do
      assert worth_on(equity, date) == %{
               "Equity" => own,
               "Tech" => in_tech,
               "Value" => in_value
             }
    end

    assert worth_on(tech, ~D[2026-01-15]) == %{"Chips" => "320", "Tech" => "100"}
    assert worth_on(tech, ~D[2026-05-15]) == %{"Chips" => "300", "Tech" => "240"}

    # Value is negative on exactly the nine days Short Ltd is held short.
    values = Enum.zip(equity.dates, band(equity, "Value").values)

    assert for({date, worth} <- values, Decimal.negative?(worth), do: date) ==
             Enum.map(0..8, &Date.add(~D[2026-05-11], &1))

    # Kind, colour, start value, net flows and share. Tech holds Chip Inc 320
    # and Soft AG 100 on the baseline day and buys 120; Value holds Bank SE
    # 1000, sells it for 1100, and goes short and back for −80 + 90.
    assert Map.new(equity.bands, fn band ->
             {band.name,
              {band.kind, band.color, digits(band.start_value), digits(band.net_flows),
               digits(band.share)}}
           end) == %{
             "Equity" => {:direct, nil, "1000", "0", digits(Decimal.div(1200, 1740))},
             "Tech" => {:category, nil, "420", "120", digits(Decimal.div(540, 1740))},
             "Value" => {:category, nil, "1000", "-1090", "0"}
           }

    assert digits(band(equity, "Equity").change) == "0.2"
    assert band(unfiltered, "Equity").color == "#445566"
  end

  # User story (I23, FR-53; the closing act's money lens, M4):
  # As the operator's agent drilling into a category that holds nothing in
  # this scope,
  # I want the answer to keep the window and its days, with no band,
  # so that I can tell "nothing filed here" from "no day in this window".
  #
  # Acceptance criteria:
  # - A drilled category with no security in scope answers the window's
  #   start_date, the series' dates and an empty bands list; the basis's
  #   window keeps its start date.
  # - A window holding no walked day still answers start_date nil and no
  #   dates.
  test "a drilled category with nothing in scope keeps the window's days" do
    %{world: world, dormant: dormant} = filter_world()
    opts = [level: :security, category_id: dormant.id]

    {:ok, performance} =
      Performance.for_portfolio(world.portfolio.id, period: "ytd", today: @today)

    drilled = bands!(world, opts)

    assert drilled.bands == []
    assert drilled.start_date == ~D[2026-01-01]
    assert drilled.dates == Enum.map(performance.series, & &1.date)
    assert drilled.computation_basis.window.start_date == ~D[2026-01-01]

    empty = bands!(world, [period: {:range, ~D[2024-01-01], ~D[2024-06-30]}] ++ opts)
    assert {empty.start_date, empty.dates, empty.bands} == {nil, [], []}
  end

  # User story (FR-56; Sprint 28 plan D-8 carry-forward 5, the order lens):
  # As a local portfolio maintainer filtering a category with many
  # sub-categories,
  # I want at most eight bands, the smallest merged into „Sonstige“, and
  # the same bands merged however the tree was built,
  # so that the chart stays readable and the same data draws the same bands.
  #
  # Acceptance criteria:
  # - A filter with nine sub-categories and its own securities is ten
  #   bands: seven keep theirs, three merge into other; no band is fixed,
  #   since a filter has no cash and no unclassified.
  # - Which bands merge depends on the last day's value and the name, never
  #   on an id or on the order the categories were created in: the same
  #   holdings filed in two trees, one built in the reverse order of the
  #   other, merge the same names; at the cut, Kilo and Lima (equal values)
  #   are decided by name, Kilo kept.
  # - The bands still sum to the category's band every day.
  test "the eight-band merge applies inside a filter, independent of ids and order" do
    world = base_world(name: "Many", cash_name: "Cash", depot_name: "Depot")
    deposit!(world, "10000", ~D[2025-12-01])

    # Each sub-category's one security and its price; Many holds one itself.
    filed =
      for {name, price} <- [
            {"Alfa", "900"},
            {"Bravo", "800"},
            {"Charlie", "700"},
            {"Delta", "600"},
            {"Echo", "500"},
            {"Many", "300"},
            {"Kilo", "100"},
            {"Lima", "100"},
            {"Mike", "20"},
            {"November", "10"}
          ] do
        security = create_security!(name: "#{name} Co", ticker: nil)
        buy!(world, security, quantity: "1", price: price, date: ~D[2025-12-01])
        put_quote!(security, ~D[2025-12-01], price)
        {name, security}
      end

    for {label, order} <- [{"Forward", filed}, {"Reverse", Enum.reverse(filed)}] do
      tree = tree!(label)
      root = category!(tree, "Many")

      for {name, security} <- order do
        into = if name == "Many", do: root, else: category!(tree, name, parent_id: root.id)
        assign!(security, into)
      end

      unfiltered = bands!(world, level: :category, classification_id: tree.id)
      result = bands!(world, level: :category, category_id: root.id)

      assert Enum.map(result.bands, &{&1.kind, &1.name}) == [
               {:category, "Alfa"},
               {:category, "Bravo"},
               {:category, "Charlie"},
               {:category, "Delta"},
               {:category, "Echo"},
               {:direct, "Many"},
               {:category, "Kilo"},
               {:other, "Other"}
             ],
             label

      other = band(result, "Other")
      assert Enum.map(other.members, & &1.name) == ["Lima", "Mike", "November"], label
      assert digits(other.end_value) == "130", label
      assert gaps(result, band(unfiltered, "Many").values) == [], label
    end
  end

  # User story (FR-56; the closing act's money lens, M2 and ML3):
  # As the operator's agent adding up a filtered category's bands in a
  # foreign currency,
  # I want the stated bound to hold, at every level,
  # so that a rounding difference within it is never mistaken for a missing
  # amount and one beyond it always is.
  #
  # Acceptance criteria, for six USD positions over EUR/USD 1.0832, whose
  # quotients do not terminate:
  # - Filed in three sub-categories, or in one and the category itself, each
  #   band rounds its partial sums: their sum differs from the filter's band
  #   by one unit in the 34th significant digit per band added, three and
  #   two, so "one unit per day" does not hold and the stated bound does.
  # - The six securities, added up largest first, are one unit off.
  # - The one band of the total level sums the same members in the same
  #   order and is exact.
  # - The basis states the bound.
  test "a filter's bands sum to its band within one unit per band added when FX does not terminate" do
    world =
      base_world(name: "Bound", cash_name: "Cash", depot_name: "Depot", cash_currency: "USD")

    put_rate!("USD", ~D[2025-11-19], "1.0832")
    deposit!(world, "1000000", ~D[2026-01-02], currency: "USD")

    in_three = tree!("In three")
    three = category!(in_three, "Three")
    [a, b, c] = Enum.map(~w(A B C), &category!(in_three, &1, parent_id: three.id))
    in_two = tree!("In two")
    two = category!(in_two, "Two")
    sub = category!(in_two, "Sub", parent_id: two.id)

    for {price, of_three, of_two} <- [
          {"49846", b, two},
          {"78810", a, sub},
          {"37316", b, two},
          {"77793", c, sub},
          {"81361", a, two},
          {"73701", c, sub}
        ] do
      security = create_security!(name: "S#{price}", currency: "USD")
      buy!(world, security, price: price, date: ~D[2026-01-02], currency: "USD")
      put_quote!(security, ~D[2026-01-02], price)
      assign!(security, of_three)
      assign!(security, of_two)
    end

    opts = [period: {:range, ~D[2026-01-05], ~D[2026-01-06]}]

    for {root, level, count, off} <- [
          {three, :category, 3, ["3"]},
          {two, :category, 2, ["2"]},
          {three, :security, 6, ["1"]},
          {three, :total, 1, []}
        ] do
      label = "#{root.name}, #{level} level"
      tree = [classification_id: root.classification_id]
      [parent] = Enum.filter(bands!(world, opts ++ tree ++ [level: :category]).bands, & &1.id)
      result = bands!(world, opts ++ [level: level, category_id: root.id])

      assert length(result.bands) == count, label
      assert Enum.uniq(Enum.map(gaps(result, parent.values), &elem(&1, 1))) == off, label

      assert result.computation_basis.input_series =~
               "within one unit in the 34th significant digit per band added"
    end
  end
end
