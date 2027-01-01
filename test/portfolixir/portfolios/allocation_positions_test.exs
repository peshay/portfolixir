defmodule Portfolixir.Portfolios.AllocationPositionsTest do
  # The positions inside an allocation's rows and the pot of the unassigned.
  # What a plan makes of the categories themselves stands in
  # allocation_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1, digits: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      delivery!: 5,
      deposit!: 3,
      hold!: 4,
      put_quote!: 3,
      put_rate!: 3,
      rate_day: 0,
      put_targets!: 2,
      split_row!: 4,
      tree!: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets

  # A portfolio with `amount` in cash and a tree with the categories `names`.
  defp world!(amount, names) do
    world = base_world()
    deposit!(world, amount, ~D[2026-01-01])
    tree = tree!("Strategy")
    {world, tree, Enum.map(names, &category!(tree, &1))}
  end

  defp fund!(name, currency \\ "EUR"),
    do: create_security!(name: name, ticker: nil, currency: currency)

  defp read!(world, tree, prices \\ %{}) do
    prices = Map.new(prices, fn {security, price} -> {security.id, Decimal.new(price)} end)
    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, tree.id, prices: prices)
    allocation
  end

  # User story:
  # As a local portfolio maintainer rebalancing against my plan (ADR-0023),
  # I want a category's member securities to carry their share of the category
  # drift and an indicative buy/sell quantity at the valuation's price,
  # so that I can read what a corrective trade would look like — without the
  # app ever creating, storing, or transmitting an order.
  #
  # Acceptance criteria:
  # - Each category position carries its `quantity` and, when its category has
  #   a target, `drift_value` (its proportional share of the category's drift,
  #   weighted by market value within the rolled-up subtree value) and
  #   `rebalance_quantity` (that share at the position's implied base-currency
  #   unit price, i.e. drift_value × quantity / market value).
  # - Positive values mean sell (overweight), negative mean buy (underweight).
  # - A position valued at 0 has no share and no unit price, so both fields are
  #   nil (board 12); they are nil for a position in a category without a
  #   target and for an unassigned one.
  # - A category without position targets steers by its own weight, without a
  #   conflict or a stale flag, and its positions carry no target of their own.
  test "a category's drift is shared among its positions by their value" do
    {world, tree, [core, other]} = world!("1600", ["Core", "Other"])
    below = category!(tree, "Below", parent_id: core.id)

    hold!(world, core, "Alpha", "600")
    beta = assign_to!(core, fund!("Beta"))
    buy!(world, beta, quantity: "30", price: "10")
    worthless = hold!(world, core, "Worthless", "100")
    hold!(world, below, "Gamma", "300")
    buy!(world, fund!("Loose"), quantity: "5", price: "60")
    put_targets!(world, [{core, "0.6"}, {other, "0.4"}])

    allocation = read!(world, tree, %{worthless => "0"})
    [core_row, below_row, _other] = allocation.categories

    # 1200 of 1500 against 60 %: 300 to sell, of which the 300 held below
    # Core would be a quarter.
    assert digits(allocation.total_value) == "1500"
    assert digits(core_row.drift_value) == "300"
    assert {core_row.conflict, core_row.has_stale} == {false, false}

    shares = fn positions ->
      for position <- positions do
        assert {position.held, position.stale, position.quote_date} == {true, false, nil}
        assert {position.target_weight, position.drift_weight} == {nil, nil}

        {position.security_name, digits(position.market_value), digits(position.quantity),
         digits(position.drift_value), digits(position.rebalance_quantity)}
      end
    end

    # position, value, quantity, its share of the drift, units to sell
    assert shares.(core_row.positions) == [
             {"Alpha", "600", "10", "150", "2.5"},
             {"Beta", "300", "30", "75", "7.5"},
             {"Worthless", "0", "10", nil, nil}
           ]

    assert shares.(below_row.positions) == [{"Gamma", "300", "10", nil, nil}]
    assert shares.(allocation.unassigned.positions) == [{"Loose", "300", "5", nil, nil}]
  end

  # User story (#481 slice 2a, ADR-0030 — the owner's own words):
  # As the portfolio owner steering per position,
  # I set SOLL on positions I do not own yet — that is the point of
  # position-level SOLL — and those positions must be visible in the
  # allocation view's plan, not silently dropped because I hold nothing yet.
  #
  # Acceptance criteria:
  # - The category's target is the sum of its positions' targets.
  # - A position with a target above 0 and no holding shows with quantity,
  #   value and weight 0 and the full underweight drift — it tells the owner
  #   "this needs buying". The indicative ADR-0023 quantity is taken at the
  #   price the caller gave, else at the latest stored quote, whose date
  #   (`quote_date`) the entry then names, converted at the stored rate. A
  #   quote from before a split counts as what it is worth after it
  #   (ADR-0028).
  # - Without a price, without a rate to convert it, or at a price of 0 no
  #   quantity is invented; the drift still shows.
  # - They stand below the held ones, the largest target first.
  test "a targeted position that is not held shows its whole target as the drift to buy" do
    {world, tree, [core]} = world!("1000", ["Core"])
    held = hold!(world, core, "Held", "1000")
    put_rate!("USD", rate_day(), "1.25")

    # The position and its currency; what is stored of it by day, a close or a
    # split's `{new, old}`; the price the caller gives; its target; the drift
    # in EUR, the units to sell and the date of the stored quote they are
    # priced at. In the order the read lists them.
    rows = [
      {"Quoted", "EUR", [{~D[2026-07-01], "40"}, {~D[2026-07-18], "25"}], nil, "0.15",
       {"-150", "-6", ~D[2026-07-18]}},
      # 50 dollars at 1.25 are 40 EUR.
      {"Quoted in dollars", "USD", [{~D[2026-07-17], "50"}], nil, "0.12",
       {"-120", "-3", ~D[2026-07-17]}},
      # 110 before a split of ten for one are 11.
      {"Quoted before a split", "EUR", [{~D[2026-07-14], "110"}, {~D[2026-07-15], {10, 1}}], nil,
       "0.11", {"-110", "-10", ~D[2026-07-14]}},
      {"Quoted without a rate", "CHF", [{~D[2026-07-16], "50"}], nil, "0.1",
       {"-100", nil, ~D[2026-07-16]}},
      {"Price given", "EUR", [], "50", "0.09", {"-90", "-1.8", nil}},
      {"No price", "EUR", [], nil, "0.08", {"-80", nil, nil}},
      {"Price given as 0", "EUR", [], "0", "0.05", {"-50", nil, nil}}
    ]

    wished =
      for {name, currency, stored, price, target, _hint} <- rows do
        security = assign_to!(core, fund!(name, currency))

        for entry <- stored, do: store!(world, security, entry)
        {security, price, Decimal.new(target)}
      end

    # The held one's target takes what is left of 100 %, so that none is
    # scaled and a new row leaves the others as they are.
    wishes = for {security, _price, target} <- wished, do: {core, security, target}
    sum = Enum.reduce(wishes, Decimal.new(0), &Decimal.add(elem(&1, 2), &2))
    put_targets!(world, [{core, held, Decimal.sub(1, sum)} | wishes])
    prices = for {security, price, _target} <- wished, price, into: %{}, do: {security, price}

    assert [row] = read!(world, tree, prices).categories
    assert {row.target_source, digits(row.target_weight)} == {:positions, "1"}
    assert {row.conflict, row.has_stale} == {false, false}
    assert [%{security_name: "Held"} | not_held] = row.positions

    for position <- not_held do
      assert {position.security_name, position.held, digits(position.quantity),
              digits(position.market_value), digits(position.weight)} ==
               {position.security_name, false, "0", "0", "0"}
    end

    assert for(
             position <- not_held,
             do:
               {position.security_name, digits(position.target_weight),
                digits(position.drift_weight),
                {digits(position.drift_value), digits(position.rebalance_quantity),
                 position.quote_date}}
           ) ==
             for(
               {name, _currency, _stored, _price, target, hint} <- rows,
               do: {name, target, "-" <> target, hint}
             )
  end

  # A close of `security` on a day, or a split in the world's portfolio.
  defp store!(world, security, {day, {_new, _old} = ratio}),
    do: split_row!(world.portfolio, security, day, ratio)

  defp store!(_world, security, {day, close}), do: put_quote!(security, day, close)

  # Acceptance criteria (ADR-0030, #481 slice 2a; ADR-0023):
  # - A held position with a target drifts by its own weight against it, the
  #   units taken at the price it is valued at, so no quote date is named.
  # - At a price of 0 no quantity is invented; the drift still shows.
  test "a targeted position that is held drifts by its own weight" do
    {world, tree, [core]} = world!("1100", ["Core"])
    held = hold!(world, core, "Held", "1000")
    worthless = hold!(world, core, "Held at a price of 0", "100")
    wish = assign_to!(core, fund!("Wish"))
    put_targets!(world, [{core, held, "0.25"}, {core, worthless, "0.05"}, {core, wish, "0.7"}])

    assert [row] = read!(world, tree, %{worthless => "0"}).categories

    assert for(
             position <- row.positions,
             position.held,
             do:
               {position.security_name, digits(position.weight), digits(position.target_weight),
                digits(position.drift_weight), digits(position.drift_value),
                digits(position.rebalance_quantity), position.quote_date}
           ) == [
             # position, weight, target, drift, drift in EUR, units to sell, no
             # date of its own
             {"Held", "1", "0.25", "0.75", "750", "7.5", nil},
             {"Held at a price of 0", "0", "0.05", "-0.05", "-50", nil, nil}
           ]
  end

  # User story (ADR-0062, amendment of 2026-12-31, points 4 and 6):
  # As the operator reading a quantity beside a drift,
  # I want the price it was divided by, that price's day, and whether it rests
  # on the security's own target or on its share of its category's drift,
  # so that I can check the hint and know what it stands for.
  #
  # Acceptance criteria:
  # - `unit_price` is in the base currency: a held position's is the one the
  #   valuation priced it at, of `price_date`; an unheld one's is its stored
  #   quote, of `quote_date`.
  # - Quantity times price is the hint's amount, but for the division's last
  #   digits (ADR-0016).
  # - A position with a target of its own rests on it (`:own_target`), one
  #   without on its category's drift (`:category_share`).
  # - A position without a hint has no price and no basis either: valued at 0,
  #   with a target of its own or without, not held and never quoted, in a
  #   category without a target, or in no category.
  test "a hint names the price it was divided by, that price's day and what it rests on" do
    {world, tree, [core, satellite, loose]} = world!("0.01", ["Core", "Satellite", "Loose"])
    put_rate!("USD", rate_day(), "1.1")

    quoted = fn security, day, close ->
      put_quote!(security, day, close)
      security
    end

    hold!(world, core, "Alpha", "600") |> quoted.(~D[2026-07-17], "60")
    dollar = assign_to!(core, fund!("Dollar", "USD"))
    delivery!(world, "inbound_delivery", dollar, "3", ~D[2026-01-02])
    quoted.(dollar, ~D[2026-07-16], "50")
    worthless = hold!(world, core, "Worthless", "100")

    held = hold!(world, satellite, "Held", "250") |> quoted.(~D[2026-07-15], "30")
    worthless_too = hold!(world, satellite, "Worthless with a target", "100")
    wish = assign_to!(satellite, fund!("Wish")) |> quoted.(~D[2026-07-18], "25")
    never_quoted = assign_to!(satellite, fund!("Never quoted"))

    hold!(world, loose, "Loose", "100")
    buy!(world, fund!("Stray"), quantity: "5", price: "60")

    put_targets!(world, [
      {core, "0.55"},
      {satellite, held, "0.2"},
      {satellite, worthless_too, "0.05"},
      {satellite, wish, "0.15"},
      {satellite, never_quoted, "0.05"}
    ])

    allocation = read!(world, tree, %{worthless => "0", worthless_too => "0"})

    positions =
      Enum.flat_map(allocation.categories, & &1.positions) ++ allocation.unassigned.positions

    assert Map.new(
             positions,
             &{&1.security_name,
              {digits(&1.unit_price, 4), &1.hint_basis, &1.rebalance_quantity != nil,
               if(&1.held, do: &1.unit_price && &1.price_date, else: &1.quote_date)}}
           ) == %{
             # the price in EUR, what the hint rests on, whether there is one,
             # the price's day
             "Alpha" => {"60", :category_share, true, ~D[2026-07-17]},
             # 50 dollars at 1.1
             "Dollar" => {"45.4545", :category_share, true, ~D[2026-07-16]},
             "Worthless" => {nil, nil, false, nil},
             "Held" => {"30", :own_target, true, ~D[2026-07-15]},
             "Worthless with a target" => {nil, nil, false, nil},
             "Wish" => {"25", :own_target, true, ~D[2026-07-18]},
             "Never quoted" => {nil, nil, false, nil},
             "Loose" => {nil, nil, false, nil},
             "Stray" => {nil, nil, false, nil}
           }

    # The sign is the drift's, and the payload says so itself (Sprint 43,
    # closing act): a reader of the figure alone would buy where it says sell.
    assert Allocation.computation_basis().rebalance_quantity =~
             "above 0 is units to sell, below 0 units to buy"

    for %{unit_price: %Decimal{} = price} = position <- positions do
      amount = Decimal.mult(position.rebalance_quantity, price)

      assert {position.security_name, digits(amount, 20)} ==
               {position.security_name, digits(position.drift_value, 20)}
    end
  end

  # User story (ADR-0040, amendment of 2026-12-05, points 4 to 6):
  # As the operator whose plan is short of 100 % and weighs single positions,
  # I want a position's target scaled as its category's,
  # so that the positions of a category add up to the row above them.
  #
  # Acceptance criteria:
  # - A position's target t is compared as t × (1 − c) / (S − c), c the cash
  #   target and S the plan's sum, held or not; `drift_target_weight` names
  #   the figure, and those of a category add up to its own.
  # - The cash target is not scaled.
  test "a position's target is scaled as its category's, held and not held alike" do
    {world, tree, [core]} = world!("1000", ["Core"])
    first = hold!(world, core, "First", "480")
    second = hold!(world, core, "Second", "160")
    third = assign_to!(core, fund!("Third"))

    # S is 0.7, so each target counts × 0.8 / 0.5.
    put_targets!(world, [{core, first, "0.3"}, {core, second, "0.1"}, {core, third, "0.1"}])

    :ok =
      Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, Decimal.new("0.2"), [])

    allocation = read!(world, tree)
    assert digits(allocation.top_level_target_sum) == "0.7"
    assert allocation.drift_basis == "allocated_portion"

    assert [row] = allocation.categories

    assert {digits(row.target_weight), digits(row.drift_target_weight), digits(row.drift_weight)} ==
             {"0.5", "0.8", "-0.16"}

    assert for(
             position <- row.positions,
             do:
               {position.security_name, digits(position.target_weight),
                digits(position.drift_target_weight), digits(position.drift_weight),
                digits(position.drift_value)}
           ) == [
             # position, target, compared with, drift, drift in EUR
             {"First", "0.3", "0.48", "0", "0"},
             {"Second", "0.1", "0.16", "0", "0"},
             {"Third", "0.1", "0.16", "-0.16", "-160"}
           ]

    assert {digits(allocation.cash.drift_target_weight), digits(allocation.cash.drift_weight)} ==
             {"0.2", "0.16"}
  end

  # User story (ADR-0030, the binding display rule):
  # As the portfolio owner steering per position,
  # I want a position hidden only when it is neither held nor wanted,
  # so that a row I can act on is never missing.
  #
  # Acceptance criteria:
  # - A position shows when it has holdings in scope, at a target of 0 or
  #   without one too, or when its target is above 0.
  # - A category that holds nothing is kept for a position target in it.
  test "a position hides only when it is neither held nor targeted above 0" do
    {world, tree, [core, satellite]} = world!("1000", ["Core", "Satellite"])
    hold!(world, core, "Held", "600")
    at_zero = hold!(world, core, "Held at a target of 0", "400")
    hidden = assign_to!(core, fund!("Not held at a target of 0"))
    wish = assign_to!(satellite, fund!("Wish"))

    put_targets!(world, [{core, at_zero, "0"}, {core, hidden, "0"}, {satellite, wish, "0.2"}])

    assert for(
             row <- read!(world, tree).categories,
             do:
               {row.name, digits(row.target_weight),
                Enum.map(row.positions, &{&1.security_name, &1.held})}
           ) == [
             {"Core", "0", [{"Held", true}, {"Held at a target of 0", true}]},
             {"Satellite", "0.2", [{"Wish", false}]}
           ]
  end

  # User story (#481 slice 2a and its fix round, F1 and F3):
  # As the portfolio owner steering per position,
  # I want a security's target to keep counting where I filed it when the
  # security moves on, and every row it touches to say so,
  # so that no target silently steers a sum without a row that shows it.
  #
  # Acceptance criteria:
  # - Where positions carry targets their sum is the category's target; a
  #   weight of the category's own that differs is flagged as a `conflict`,
  #   never dropped silently, and counts in no sum.
  # - The security filed elsewhere, or nowhere, leaves the target counting
  #   under the category it was set in, whose row reads `has_stale`; the
  #   security's own entry carries the target and `stale`. Held it stands
  #   where the security is filed now, not held in the category of its target.
  # - An unassigned position belongs to no portion of the plan, so its target
  #   is compared as typed, where a filed one's is scaled.
  test "a position's target counts where it was set, wherever the security goes" do
    {world, tree, [core, satellite]} = world!("1000", ["Core", "Satellite"])
    held = hold!(world, core, "Held", "1000")
    wish = assign_to!(core, fund!("Wish"))
    put_targets!(world, [{core, "0.6"}, {core, held, "0.3"}, {core, wish, "0.2"}])

    unassign = &Classifications.unassign_security(Actor.owner_ui(), &1.id, tree.id)

    # The row an entry stands in; its target, what that is compared with, its
    # drift and the units to sell; its own stale flag.
    in_core = {"Core", {"0.3", "0.6", "0.4", "4"}, false}
    wished = &{"Core", {"0.2", "0.4", "-0.4", nil}, &1}

    for {name, file, has_stale, held_entry, wish_entry} <- [
          {"in Core", fn _security -> :as_it_is end, false, in_core, wished.(false)},
          {"moved", &assign!(&1, satellite), true,
           {"Satellite", {"0.3", "0.6", "0.4", "4"}, true}, wished.(true)},
          {"unassigned", unassign, true, {:unassigned, {"0.3", "0.3", "0.7", "7"}, true},
           wished.(true)},
          {"back in Core", &assign!(&1, core), false, in_core, wished.(false)}
        ] do
      for security <- [held, wish], do: file.(security)
      allocation = read!(world, tree)
      [core_row | _rest] = allocation.categories

      assert {name, core_row.name, digits(core_row.target_weight), core_row.conflict,
              core_row.has_stale, digits(allocation.top_level_target_sum)} ==
               {name, "Core", "0.5", true, has_stale, "0.5"}

      unassigned = (allocation.unassigned || %{positions: []}).positions

      rows = [
        {:unassigned, unassigned} | Enum.map(allocation.categories, &{&1.name, &1.positions})
      ]

      entries =
        for {place, positions} <- rows, entry <- positions do
          {entry.security_name,
           {place,
            {digits(entry.target_weight), digits(entry.drift_target_weight),
             digits(entry.drift_weight), digits(entry.rebalance_quantity)}, entry.stale}}
        end

      assert {name, Enum.sort(entries)} == {name, [{"Held", held_entry}, {"Wish", wish_entry}]}
    end
  end

  # User story (#481 slice 2a fix round, F2):
  # As the portfolio owner steering per position,
  # I want a security I hold never read as one I do not,
  # so that no buy hint is made up for shares already in the depot.
  #
  # Acceptance criteria:
  # - "Held" is a quantity, not a value: a held security that cannot be
  #   valued gets no row of an unheld one and no hint; `unvalued_count`
  #   counts it.
  # - Every row counts the held securities nothing values in it and under it
  #   (Sprint 43, lens 1): its weight leaves them out, and its rows cannot
  #   name them. A security held in two depots counts once.
  test "a held but unpriceable security is not turned into a not-held SOLL row" do
    {world, tree, [core]} = world!("1100", ["Core"])
    held = hold!(world, core, "Held", "1000")
    # Priced in yen, and no rate leads from there to the euro.
    unpriceable = assign_to!(core, fund!("Unpriceable", "JPY"))
    buy!(world, unpriceable, quantity: "10", price: "10")
    put_targets!(world, [{core, held, "0.5"}, {core, unpriceable, "0.3"}])

    allocation = read!(world, tree, %{unpriceable => "10"})

    assert allocation.unvalued_count == 1
    assert [row] = allocation.categories
    assert Enum.map(row.positions, &{&1.security_name, &1.held}) == [{"Held", true}]
    assert {allocation.unvalued_position_count, row.unvalued_position_count} == {1, 1}

    below = category!(tree, "Below", parent_id: core.id)
    deep = assign_to!(below, fund!("Deep", "JPY"))
    second = add_depot(world.portfolio, depot_name: "Second Depot", cash_name: "Second Cash")
    for at <- [world, Map.merge(world, second)], do: buy!(at, deep, quantity: "5", price: "10")
    nowhere = fund!("Nowhere", "JPY")
    buy!(world, nowhere, quantity: "5", price: "10")
    put_targets!(world, [{core, held, "0.5"}, {core, unpriceable, "0.3"}, {below, "0.1"}])

    allocation = read!(world, tree, %{unpriceable => "10", deep => "10", nowhere => "10"})

    assert allocation.unvalued_position_count == 3

    assert Enum.map(allocation.categories, &{&1.name, &1.unvalued_position_count}) ==
             [{"Core", 2}, {"Below", 1}]
  end

  # User story (#570):
  # As a local portfolio maintainer,
  # I want negative-quantity positions to stay visible in the allocation
  # instead of silently hiding the unassigned bucket,
  # so that import debris from unmodeled corporate actions never blends in
  # (or worse, makes healthy unassigned positions disappear with it).
  #
  # Acceptance criteria:
  # - An unassigned pot worth less than 0, or exactly 0, is reported with its
  #   positions, the healthy one beside the debris.
  # - The oversold position keeps its negative quantity.
  test "the unassigned pot shows whatever it is worth" do
    # Eight at 110 beside `oversold` delivered out at 10.
    pot = fn oversold ->
      {world, tree, []} = world!("800", [])
      healthy = fund!("Sound")
      buy!(world, healthy, quantity: "8", price: "100")
      put_quote!(healthy, ~D[2026-06-01], "110")
      debris!(world, fund!("Doomed"), oversold, "10")

      pot = read!(world, tree).unassigned

      {digits(pot.market_value),
       Enum.map(pot.positions, &{&1.security_name, digits(&1.quantity)})}
    end

    assert %{"below 0" => pot.("500"), "exactly 0" => pot.("88")} == %{
             "below 0" => {"-4120", [{"Sound", "8"}, {"Doomed", "-500"}]},
             "exactly 0" => {"0", [{"Sound", "8"}, {"Doomed", "-88"}]}
           }
  end

  # User story:
  # As the operator reading an allocation that holds import debris,
  # I want a category without a target to keep its row whatever its value,
  # so that a healthy holding does not vanish with the oversold one beside it
  # and the rows add up to the total.
  #
  # Acceptance criteria:
  # - A category without a target whose value is negative, or exactly zero,
  #   is listed with all its positions, and so is every category above it.
  # - Without a target it carries no drift, with a plan of the tree or without.
  # - A category that holds nothing stays out, a security whose depots net to
  #   no shares included.
  test "a category without a target keeps its row while it holds something" do
    # What "Single names" holds; how it came there, answering the prices to
    # read at; the rows below Core, each with its value and its positions; the
    # total, of which 2000 are in Core and nothing is cash.
    rows = [
      {"worth less than 0", &sound_and_oversold!(&1, &2, "30"),
       [
         {"Satellites", "-700", []},
         {"Themes", "-700", []},
         {"Single names", "-700", [{"Sound", "10"}, {"Doomed", "-30"}]}
       ], "1300"},
      {"worth exactly 0", &sound_and_oversold!(&1, &2, "12.5"),
       [
         {"Satellites", "0", []},
         {"Themes", "0", []},
         {"Single names", "0", [{"Sound", "10"}, {"Doomed", "-12.5"}]}
       ], "2000"},
      {"a holding at a price of 0",
       fn world, category -> %{hold!(world, category, "Worthless", "500") => "0"} end,
       [
         {"Satellites", "0", []},
         {"Themes", "0", []},
         {"Single names", "0", [{"Worthless", "10"}]}
       ], "2000"},
      {"depots that net to no shares",
       fn world, category ->
         moved = hold!(world, category, "Moved", "500")
         second = add_depot(world.portfolio, depot_name: "Second Depot", cash_name: "Second Cash")
         debris!(%{world | depot: second.depot}, moved, "10", "50")
         %{}
       end, [], "2000"}
    ]

    for {name, book, kept, total} <- rows do
      {world, tree, [core, satellites, _bonds]} = world!("2500", ["Core", "Satellites", "Bonds"])
      themes = category!(tree, "Themes", parent_id: satellites.id)
      single_names = category!(tree, "Single names", parent_id: themes.id)
      hold!(world, core, "World fund", "2000")
      prices = book.(world, single_names)

      for plan <- ["no plan", "a plan"] do
        if plan == "a plan", do: put_targets!(world, [{core, "1"}])
        allocation = read!(world, tree, prices)

        assert {name, plan,
                for(
                  row <- allocation.categories,
                  do:
                    {row.name, digits(row.market_value),
                     Enum.map(row.positions, &{&1.security_name, digits(&1.quantity)})}
                )} == {name, plan, [{"Core", "2000", [{"World fund", "10"}]} | kept]}

        assert {name, digits(allocation.total_value), allocation.unassigned} ==
                 {name, total, nil}

        for row <- tl(allocation.categories) do
          assert {name, plan, row.has_target, row.drift_weight, row.drift_value} ==
                   {name, plan, false, nil, nil}

          for position <- row.positions do
            assert {name, position.drift_value, position.rebalance_quantity} == {name, nil, nil}
          end
        end
      end
    end
  end

  # Ten shares at 50 beside `quantity` delivered out at 40, both filed under
  # `category`. The read needs no price of the caller's.
  defp sound_and_oversold!(world, category, quantity) do
    hold!(world, category, "Sound", "500")
    debris!(world, assign_to!(category, fund!("Doomed")), quantity, "40")
    %{}
  end

  # `quantity` shares delivered out that the depot never had, quoted at
  # `close` since.
  defp debris!(world, security, quantity, close) do
    delivery!(world, "outbound_delivery", security, quantity, ~D[2026-02-02])
    put_quote!(security, ~D[2026-06-01], close)
  end

  defp assign_to!(category, security) do
    assign!(security, category)
    security
  end
end
