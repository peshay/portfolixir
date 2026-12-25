defmodule Portfolixir.Portfolios.Performance.ContributionTest do
  # What each position and each remainder line contributes, on small worlds
  # computable by hand (ADR-0051 I2 to I7, I12 and I13). I1, the sum of the
  # table for every period and scope, stands in contribution_identity_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.StoredRows, only: [store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      book!: 3,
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
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3,
      split!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Contribution

  @today ~D[2026-06-30]

  # The year to date unless `opts` name another window.
  defp contribution!(world, opts \\ []) do
    opts = Keyword.merge([period: "ytd", today: @today], opts)
    {:ok, result} = Contribution.for_portfolio(world.portfolio.id, opts)
    result
  end

  # The table by name: start value, net flows, income, costs, end value,
  # contribution (= end − start − net flows + income − costs).
  defp rows(result) do
    result.positions
    |> Enum.map(fn p ->
      {p.name, digits(p.start_value), digits(p.net_flows), digits(p.income), digits(p.costs),
       digits(p.end_value), digits(p.contribution)}
    end)
    |> Enum.sort()
  end

  # Unvalued days, their reason, valued days, by name.
  defp days(result),
    do:
      Map.new(
        result.positions,
        &{&1.name, {&1.unvalued_days, &1.unvalued_reason, &1.valued_days}}
      )

  # Held at the start and at the end, by name.
  defp held(result), do: Map.new(result.positions, &{&1.name, {&1.held_at_start, &1.held_at_end}})

  # The positions' sum; interest, standalone fees and taxes, currency effect
  # on cash, value without an exchange rate; the money result.
  defp foot(%{totals: totals, remainder: remainder}) do
    {digits(totals.positions),
     {digits(remainder.interest), digits(remainder.standalone_fees_and_taxes),
      digits(remainder.cash_currency_effect), digits(remainder.unrated_value)},
     digits(totals.result)}
  end

  @no_remainder {"0", "0", "0", "0"}

  # 10 Euro Fund at 100 EUR and 5 Dollar Fund at 80 USD bought before 2026,
  # 2000 EUR and 600 USD left in cash, EUR/USD at 1.25.
  defp steady_world do
    world = base_world(cash_name: "Cash EUR", depot_name: "Depot EUR")

    usd =
      world.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot USD")
      |> Map.put(:portfolio, world.portfolio)

    euro = create_security!(name: "Euro Fund", ticker: nil)
    dollar = create_security!(name: "Dollar Fund", ticker: nil, currency: "USD")
    bought = ~D[2025-12-01]

    put_rate!("USD", bought, "1.25")
    deposit!(world, "3000", bought)
    deposit!(usd, "1000", bought, currency: "USD")
    buy!(world, euro, quantity: "10", price: "100", date: bought)
    buy!(usd, dollar, quantity: "5", price: "80", date: bought, currency: "USD")
    put_quotes!(euro, [{bought, "100"}])
    put_quotes!(dollar, [{bought, "80"}])

    %{world: world, usd: usd, euro: euro, dollar: dollar}
  end

  # User story (FR-41, ADR-0051 §1):
  # As a local portfolio maintainer,
  # I want to see which position made how much of a period's money result,
  # so that I can tell what moved my wealth and what only sat there.
  #
  # Acceptance criteria (ADR-0051 I2):
  # - With unchanging prices and exchange rates, and no bookings inside the
  #   window except deposits and removals, every position contributes exactly
  #   0, and so does every remainder line.
  # - Each position held across the window is listed with equal start and end
  #   values, in the base currency (a USD position at the day's rate).
  test "nothing moves: every position and every remainder line contributes 0 (I2)" do
    %{world: world, usd: usd, euro: euro, dollar: dollar} = steady_world()

    # The same closes and the same rate again, and money in and out.
    put_quotes!(euro, [{~D[2026-03-02], "100"}])
    put_quotes!(dollar, [{~D[2026-03-02], "80"}])
    put_rate!("USD", ~D[2026-03-02], "1.25")
    deposit!(world, "500", ~D[2026-02-02])
    book_cash!(world, "removal", "200", ~D[2026-03-02])
    deposit!(usd, "100", ~D[2026-04-01], currency: "USD")
    book_cash!(usd, "removal", "50", ~D[2026-05-04], currency_code: "USD")

    result = contribution!(world)

    assert {result.start_date, result.end_date} == {~D[2026-01-01], @today}
    assert result.base_currency == "EUR"

    # 5 x 80 USD at 0.8 EUR per USD.
    assert rows(result) == [
             {"Dollar Fund", "320", "0", "0", "0", "320", "0"},
             {"Euro Fund", "1000", "0", "0", "0", "1000", "0"}
           ]

    assert held(result) == %{"Dollar Fund" => {true, true}, "Euro Fund" => {true, true}}
    assert foot(result) == {"0", @no_remainder, "0"}
  end

  # User story (FR-41, ADR-0051 §1, §4):
  # As a local portfolio maintainer,
  # I want a position I opened and closed inside the period to show what it
  # made, in money I can check against the two bookings,
  # so that a round trip is not lost just because I hold nothing at either end.
  #
  # Acceptance criteria (ADR-0051 I3):
  # - A position bought and sold inside the window with no quote in between
  #   contributes (sell price − buy price) × quantity − costs, and stands in
  #   the table although it is held at neither end.
  test "a round trip inside the window contributes its trade result (I3)" do
    world = base_world()
    share = create_security!(name: "Round Trip", ticker: nil)
    deposit!(world, "1000", ~D[2026-01-05])
    bought = [quantity: "10", price: "20", fees: "1.5", taxes: "0.5", date: ~D[2026-02-02]]
    sold = [quantity: "10", price: "26", fees: "1.5", taxes: "0.75", date: ~D[2026-04-01]]
    buy!(world, share, bought)
    sell!(world, share, sold)

    result = contribution!(world)

    # 200 bought less 260 sold; (26 - 20) x 10 - 4.25.
    assert rows(result) == [{"Round Trip", "0", "-60", "0", "4.25", "0", "55.75"}]
    assert held(result) == %{"Round Trip" => {false, false}}
    assert foot(result) == {"55.75", @no_remainder, "55.75"}
  end

  # User story (FR-41, ADR-0051 §1, §4):
  # As a local portfolio maintainer,
  # I want a position I sold and bought back inside the period to stay one row,
  # so that its result counts the trades between and not the shares twice.
  test "sold and bought back inside the window is one row with its net trades" do
    world = base_world()
    share = create_security!(name: "Sold And Back", ticker: nil)
    deposit!(world, "1000", ~D[2025-12-01])
    buy!(world, share, quantity: "5", price: "40", date: ~D[2025-12-01])
    sell!(world, share, quantity: "5", price: "41", date: ~D[2026-02-02])
    buy!(world, share, quantity: "5", price: "43", date: ~D[2026-02-04])
    put_quotes!(share, [{~D[2025-12-01], "40"}, {~D[2026-04-01], "44"}])

    result = contribution!(world)

    # 5 x 43 bought back less 5 x 41 sold; 5 x 44 - 5 x 40 - 10.
    assert rows(result) == [{"Sold And Back", "200", "10", "0", "0", "220", "10"}]
    assert held(result) == %{"Sold And Back" => {true, true}}
  end

  # User story (FR-41, ADR-0051 §3):
  # As a local portfolio maintainer,
  # I want money I pay in, take out or move between my own accounts to leave
  # every position's contribution and every remainder line alone,
  # so that topping up my account never reads as a position earning money.
  #
  # Acceptance criteria (ADR-0051 I4):
  # - None of these changes a contribution, a remainder line or the money
  #   result, in euros or in dollars, with prices and rates moving around it.
  # - A deposit or removal in dollars is booked after the window's last rate
  #   move: before it, the larger balance would be revalued with it.
  test "money paid in, taken out or moved changes nothing in the table (I4)" do
    %{world: world, usd: usd, euro: euro, dollar: dollar} = steady_world()
    put_quotes!(euro, [{~D[2026-03-02], "110"}])
    put_quotes!(dollar, [{~D[2026-03-02], "90"}])
    put_rate!("USD", ~D[2026-04-02], "1.6")
    euros = cash!(world.portfolio, "Second EUR", "EUR")
    dollars = cash!(world.portfolio, "Second USD", "USD")
    in_dollars = [currency_code: "USD"]

    unmoved = contribution!(world)

    # 10 x (110 - 100); 5 x 90 x 0.625 - 5 x 80 x 0.8; 600 USD x (0.625 - 0.8).
    assert rows(unmoved) == [
             {"Dollar Fund", "320", "0", "0", "0", "281.25", "-38.75"},
             {"Euro Fund", "1000", "0", "0", "0", "1100", "100"}
           ]

    assert foot(unmoved) == {"61.25", {"0", "0", "-105", "0"}, "-43.75"}

    for {name, book!} <- [
          {"a deposit", &deposit!(&1, "700", ~D[2026-02-02])},
          {"a removal", &book_cash!(&1, "removal", "300", ~D[2026-05-04])},
          {"a deposit in dollars",
           fn _ -> deposit!(usd, "40", ~D[2026-04-15], currency: "USD") end},
          {"a removal in dollars",
           fn _ -> book_cash!(usd, "removal", "25", ~D[2026-06-01], in_dollars) end},
          {"a transfer", &cash_transfer!(&1, world.cash, euros, "300", ~D[2026-02-02])},
          {"a transfer in dollars", &cash_transfer!(&1, usd.cash, dollars, "250", ~D[2026-03-02])}
        ] do
      book!.(world)
      moved = contribution!(world)

      assert {name, moved.positions, moved.remainder, moved.totals} ==
               {name, unmoved.positions, unmoved.remainder, unmoved.totals}
    end
  end

  # User story (FR-41, ADR-0051 §5, ADR-0028):
  # As a local portfolio maintainer,
  # I want a stock split inside the period to leave the position's
  # contribution exactly where the market move puts it,
  # so that doubling my share count never reads as a gain or a loss.
  #
  # Acceptance criteria (ADR-0051 I5):
  # - A position that splits 2:1 contributes what the same position without a
  #   split contributes over the same prices; the split is no flow.
  test "a split inside the window changes no contribution (I5)" do
    world = base_world()
    plain = create_security!(name: "Plain Share", ticker: nil)
    splitter = create_security!(name: "Split Share", ticker: nil)
    deposit!(world, "3000", ~D[2025-12-01])

    for share <- [plain, splitter],
        do: buy!(world, share, quantity: "10", price: "100", date: ~D[2025-12-01])

    before_split = [{~D[2025-12-01], "100"}, {~D[2026-02-02], "110"}]
    put_quotes!(plain, before_split ++ [{~D[2026-05-04], "120"}])
    # As traded: 60 after the split is 120 before it.
    put_quotes!(splitter, before_split ++ [{~D[2026-05-04], "60"}])
    split!(splitter, ~D[2026-03-02], {2, 1})

    result = contribution!(world)

    # 10 x 120, and 20 x 60.
    assert rows(result) == [
             {"Plain Share", "1000", "0", "0", "0", "1200", "200"},
             {"Split Share", "1000", "0", "0", "0", "1200", "200"}
           ]

    assert foot(result) == {"400", @no_remainder, "400"}
  end

  # User story (FR-41, ADR-0051 §5, ADR-0028):
  # As a local portfolio maintainer,
  # I want a reverse split, and a split on the day the window or its start
  # value stands on, to leave the contribution to the closes as well,
  # so that no split reads as a gain or a loss, whenever it falls.
  test "a reverse split, or one on the window's first days, changes no contribution" do
    world = base_world()

    # The window is 9 to 12 June, its start value 8 June's. Each row ends with
    # the start value, the end value and the contribution.
    splits = [
      # 20 x 9.5 - 100 x 2.
      {"1:5 inside the window", "100", {~D[2026-06-10], {1, 5}},
       [{~D[2026-06-05], "2"}, {~D[2026-06-12], "9.5"}], {"200", "190", "-10"}},
      # 8 x 50.5 - 4 x 100.
      {"2:1 on the start value's day, no close of it", "4", {~D[2026-06-08], {2, 1}},
       [{~D[2026-06-05], "100"}, {~D[2026-06-12], "50.5"}], {"400", "404", "4"}},
      # 8 x (48.3 - 46).
      {"2:1 on the start value's day, with its close", "4", {~D[2026-06-08], {2, 1}},
       [{~D[2026-06-05], "90"}, {~D[2026-06-08], "46"}, {~D[2026-06-12], "48.3"}],
       {"368", "386.4", "18.4"}},
      # 8 x 46 - 4 x 90.
      {"2:1 on the window's first day", "4", {~D[2026-06-09], {2, 1}},
       [{~D[2026-06-05], "90"}, {~D[2026-06-09], "46"}], {"360", "368", "8"}}
    ]

    for {name, quantity, {split_on, ratio}, closes, _figures} <- splits do
      share = create_security!(name: name, ticker: nil)
      buy!(world, share, quantity: quantity, price: "1", date: ~D[2026-06-01])
      put_quotes!(share, closes)
      split!(share, split_on, ratio)
    end

    window = [period: {:range, ~D[2026-06-09], ~D[2026-06-12]}, today: ~D[2026-06-12]]

    assert rows(contribution!(world, window)) ==
             Enum.sort(
               for {name, _, _, _, {first, last, contribution}} <- splits,
                   do: {name, first, "0", "0", "0", last, contribution}
             )
  end

  # User story (FR-41, ADR-0051 §6, ADR-0019):
  # As a local portfolio maintainer with two depots,
  # I want moving shares between my depots to change no contribution, and a
  # view that sees one depot to treat the move as money crossing its edge,
  # so that a position is never charged with its own transfer.
  #
  # Acceptance criteria (ADR-0051 I6):
  # - A transfer between two depots of one portfolio changes no contribution.
  # - In a view that sees only one of the two depots, the moved value is a
  #   boundary flow of that position, at the day's price: out of the
  #   sending depot's view, into the receiving one's. A price the booking
  #   states changes nothing.
  # - The two views' contributions add up to the portfolio's.
  test "a transfer between depots changes no contribution; a view sees a boundary flow (I6)" do
    for stated <- [nil, "90"] do
      world = base_world(cash_name: "Cash A", depot_name: "Depot A")
      other = add_depot(world.portfolio, cash_name: "Cash B", depot_name: "Depot B")
      mover = create_security!(name: "Mover", ticker: nil)
      deposit!(world, "2000", ~D[2025-12-01])
      buy!(world, mover, quantity: "10", price: "100", date: ~D[2025-12-01])

      put_quotes!(mover, [
        {~D[2025-12-01], "100"},
        {~D[2026-02-02], "110"},
        {~D[2026-05-04], "120"}
      ])

      held_still = contribution!(world)

      book!(world, "security_transfer", %{
        securities_account_id: world.depot.id,
        counter_securities_account_id: other.depot.id,
        security_id: mover.id,
        quantity: "4",
        price: stated,
        date: ~D[2026-03-02]
      })

      moved = contribution!(world)

      assert rows(moved) == [{"Mover", "1000", "0", "0", "0", "1200", "200"}]
      assert {moved.positions, moved.remainder} == {held_still.positions, held_still.remainder}

      # 4 leave at 110 and 6 end at 120: 720 - 1000 + 440.
      sender = view_over!([world.depot], [world.cash])
      in_sender = contribution!(world, view: sender.id)

      assert {stated, rows(in_sender)} ==
               {stated, [{"Mover", "1000", "-440", "0", "0", "720", "160"}]}

      assert foot(in_sender) == {"160", @no_remainder, "160"}
      assert in_sender.view_id == sender.id

      # 4 arrive at 110 and end at 120: 480 - 440.
      receiver = view_over!([other.depot], [])
      in_receiver = contribution!(world, view: receiver.id)

      assert {stated, rows(in_receiver)} ==
               {stated, [{"Mover", "0", "440", "0", "0", "480", "40"}]}

      assert held(in_receiver) == %{"Mover" => {false, true}}
      assert foot(in_receiver) == {"40", @no_remainder, "40"}
    end
  end

  # User story (FR-41, ADR-0051 §10 as amended 2026-11-19 (#1472); FR-59,
  # ADR-0061 §4):
  # As the operator and the agent reading which position made how much of a
  # period's result,
  # I want a position the walk could not value to stay in the table with the
  # days it counted zero, why, and the days it was valued,
  # so that the sum still agrees with my money result, a first price never
  # reads as a clean gain, and I know which price or rate to add.
  #
  # Acceptance criteria (ADR-0051 I7), over 1 to 5 June with 31 May as the
  # start value's day:
  # - `unvalued_days` counts the days, the start value's included, on which
  #   the position was held and counted zero; `unvalued_reason` is `:no_price`
  #   without any price, `:no_rate` without a rate path to the base currency,
  #   for a position two portfolios hold as for one.
  # - `valued_days` counts the window days on which the walk gave it a value;
  #   a day held in two portfolios counts once.
  # - Its figures stay in the sum as the walk counts them, from a start value
  #   of 0; one whose first rate comes starts with its value of that day
  #   (amendment of 2026-12-24, #1690). The read of a view agrees with the
  #   portfolio's.
  test "a position that counted zero keeps its place and carries its days (I7)" do
    world = base_world(name: "First", cash_name: "First Cash", depot_name: "First Depot")
    other = base_world(name: "Second", cash_name: "Second Cash", depot_name: "Second Depot")
    before = ~D[2026-05-20]
    for w <- [world, other], do: deposit!(w, "1000", before)

    security = fn name, currency ->
      create_security!(name: name, ticker: nil, currency: currency)
    end

    never = security.("Never priced, in both portfolios", "EUR")
    for w <- [world, other], do: delivery!(w, "inbound_delivery", never, "10", before)

    arrives = security.("Never priced, delivered on the 3rd", "EUR")
    delivery!(world, "inbound_delivery", arrives, "5", ~D[2026-06-03])

    unrated = security.("Never rated, in both portfolios", "JPY")
    booked = [price: "1000", currency_code: "JPY"]
    for w <- [world, other], do: delivery!(w, "inbound_delivery", unrated, "100", before, booked)

    sold = security.("First priced on the 3rd, sold on the 5th", "EUR")
    delivery!(world, "inbound_delivery", sold, "4", before)
    put_quotes!(sold, [{~D[2026-06-03], "30"}])
    sell!(world, sold, quantity: "4", price: "31", date: ~D[2026-06-05])

    priced = security.("First priced on the 1st", "EUR")
    delivery!(world, "inbound_delivery", priced, "3", before)
    put_quotes!(priced, [{~D[2026-06-01], "20"}, {~D[2026-06-05], "21"}])

    rated = security.("First rated on the 1st", "GBP")
    delivery!(world, "inbound_delivery", rated, "1", before, currency_code: "GBP")
    put_quotes!(rated, [{~D[2026-05-25], "50"}, {~D[2026-06-05], "53"}])
    put_rate!("GBP", ~D[2026-06-01], "0.8")

    bought = security.("Bought on the 2nd", "EUR")
    buy!(world, bought, quantity: "2", price: "10", date: ~D[2026-06-02])
    put_quotes!(bought, [{~D[2026-06-02], "10"}, {~D[2026-06-05], "11"}])

    shared = security.("Priced, in both portfolios", "EUR")
    buy!(world, shared, quantity: "2", price: "100", date: before)
    buy!(other, shared, quantity: "1", price: "100", date: before)
    put_quotes!(shared, [{~D[2026-06-01], "101"}])

    window = [period: {:range, ~D[2026-06-01], ~D[2026-06-05]}, today: ~D[2026-06-05]]
    view = view_over!([world.depot, other.depot], [world.cash, other.cash])
    {:ok, in_view} = Contribution.for_view(view.id, window)
    in_portfolio = contribution!(world, window)

    assert rows(in_portfolio) == [
             {"Bought on the 2nd", "0", "20", "0", "0", "22", "2"},
             {"First priced on the 1st", "0", "0", "0", "0", "63", "63"},
             # 4 x 31 sold; worth 0 at both ends.
             {"First priced on the 3rd, sold on the 5th", "0", "-124", "0", "0", "0", "124"},
             # 50 GBP / 0.8 with the first rate, then 53 GBP / 0.8.
             {"First rated on the 1st", "0", "62.5", "0", "0", "66.25", "3.75"},
             {"Never priced, delivered on the 3rd", "0", "0", "0", "0", "0", "0"},
             {"Never priced, in both portfolios", "0", "0", "0", "0", "0", "0"},
             {"Never rated, in both portfolios", "0", "0", "0", "0", "0", "0"},
             {"Priced, in both portfolios", "200", "0", "0", "0", "202", "2"}
           ]

    assert foot(in_portfolio) == {"194.75", {"0", "0", "0", "62.5"}, "257.25"}

    assert rows(in_view) ==
             List.replace_at(
               rows(in_portfolio),
               7,
               {"Priced, in both portfolios", "300", "0", "0", "0", "303", "3"}
             )

    assert foot(in_view) == {"195.75", {"0", "0", "0", "62.5"}, "258.25"}

    for {scope, read} <- [portfolio: in_portfolio, view: in_view] do
      assert {scope, days(read)} ==
               {scope,
                %{
                  "Never priced, in both portfolios" => {6, :no_price, 0},
                  "Never priced, delivered on the 3rd" => {3, :no_price, 0},
                  "Never rated, in both portfolios" => {6, :no_rate, 0},
                  "First priced on the 3rd, sold on the 5th" => {3, :no_price, 2},
                  "First priced on the 1st" => {1, :no_price, 5},
                  "First rated on the 1st" => {1, :no_rate, 5},
                  "Bought on the 2nd" => {0, nil, 4},
                  "Priced, in both portfolios" => {0, nil, 5}
                }}

      # Held is what the ledger says, also where the walk counts zero.
      assert %{
               "Never priced, in both portfolios" => {true, true},
               "First priced on the 1st" => {true, true},
               "First priced on the 3rd, sold on the 5th" => {true, false},
               "Bought on the 2nd" => {false, true}
             } = held(read)

      # Every cash balance was valued: no account is named (#1055).
      assert read.unvalued_cash_accounts == []
    end
  end

  # User story (FR-41 review round, ADR-0051 §5 and §10; #1051, §1; the
  # amendment of 2026-12-24, #1690):
  # As a local portfolio maintainer who buys a security priced in a currency
  # the instance holds no rate for yet,
  # I want the position to start with the currency's first rate and the trade's
  # fees to be its costs, counted once,
  # so that the position is credited neither with its own purchase nor with
  # its whole value the day a rate arrives, and the currency line does not book
  # the purchase as a loss.
  #
  # Acceptance criteria:
  # - Such a trade is no flow into its position, whose units count nothing
  #   yet; its fees and taxes, in the account's currency, are its costs, the
  #   walk's trade costs that day. The cash less those costs left for want of
  #   a rate.
  # - Once the first rate arrives, the position flows in at its value of that
  #   day; if none ever arrives, it contributes minus its costs, and it is
  #   named as unvalued with its days (I7).
  # - A trade stored in a third currency without a rate, of a security that has
  #   a close in a rated one, flows in at its cash less those costs: its units
  #   count from the first day, and no settlement difference is left.
  test "a trade whose price currency has no rate yet costs its fees alone" do
    world = base_world()
    deposit!(world, "1000", ~D[2025-12-01])

    for {name, currency, price, settled, paid, costs} <- [
          {"Rated later", "JPY", "1000", "62", "62", []},
          {"Never rated", "CHF", "50", "65", "65", []},
          {"Never rated, with fees", "CHF", "50", "65", "68", [fees: "2", taxes: "1"]}
        ] do
      security = create_security!(name: name, ticker: nil, currency: currency)

      trade = [
        quantity: "10",
        price: price,
        settled: settled,
        gross: paid,
        date: ~D[2026-02-03]
      ]

      cross_trade!(world, security, trade ++ costs)
      put_quotes!(security, [{~D[2026-02-03], price}])
    end

    third = create_security!(name: "Third currency", ticker: nil)
    put_quotes!(third, [{~D[2026-02-03], "7"}])

    store_booking!(world, third, %{
      type: "buy",
      date: ~D[2026-02-03],
      quantity: Decimal.new("10"),
      price: Decimal.new("50"),
      fees: Decimal.new("4"),
      gross_amount: Decimal.new("70"),
      currency_code: "CHF"
    })

    put_rate!("JPY", ~D[2026-04-01], "160")

    result = contribution!(world)

    assert rows(result) == [
             {"Never rated", "0", "0", "0", "0", "0", "0"},
             {"Never rated, with fees", "0", "0", "0", "3", "0", "-3"},
             # 10 x 1000 JPY / 160.
             {"Rated later", "0", "62.5", "0", "0", "62.5", "0"},
             # 70 paid less 4, for units worth 70.
             {"Third currency", "0", "66", "0", "4", "70", "0"}
           ]

    # To 30 June, and to 31 March.
    assert days(result) == %{
             "Never rated" => {148, :no_rate, 0},
             "Never rated, with fees" => {148, :no_rate, 0},
             "Rated later" => {57, :no_rate, 91},
             "Third currency" => {0, nil, 148}
           }

    # 62 + 65 + 65 left, 62.5 entered.
    assert foot(result) == {"-3", {"0", "0", "0", "-129.5"}, "-132.5"}

    walk = Performance.analysis(world.portfolio.id, today: @today)
    day = Enum.find(walk.daily, &(&1.date == ~D[2026-02-03]))
    assert digits(Performance.trade_costs_of(day)) == "7"
  end

  # User story (ADR-0051 section 1 and its amendment of 2026-10-09):
  # As the operator whose dividends and coupons arrive after withheld tax,
  # I want a position's income to be what was credited,
  # so that the table adds up to the money I got.
  #
  # Acceptance criteria:
  # - 73.50 credited after 26.50 withheld is an income of 73.50; the tax
  #   recorded on the booking is in no figure and no remainder line.
  test "a dividend or a coupon counts as credited, after the tax withheld on it" do
    for type <- ["dividend", "interest"] do
      world = base_world()
      payer = create_security!(name: "Payer", ticker: nil)
      deposit!(world, "1000", ~D[2025-12-01])
      buy!(world, payer, quantity: "10", price: "100", date: ~D[2025-12-01])
      put_quotes!(payer, [{~D[2025-12-01], "100"}])
      withheld = [security_id: payer.id, taxes: "26.50"]
      book_cash!(world, type, "73.50", ~D[2026-04-15], withheld)

      result = contribution!(world)

      assert {type, rows(result)} ==
               {type, [{"Payer", "1000", "0", "73.5", "0", "1000", "73.5"}]}

      assert {type, foot(result)} == {type, {"73.5", @no_remainder, "73.5"}}
    end
  end

  # User story (#928, ADR-0051 I12 and I13, the amendment of 2026-10-09):
  # As the operator holding a bond,
  # I want an interest booking that names it counted as the bond's income, as
  # a dividend is, and the interest line to keep the interest that names no
  # security,
  # so that the bond's contribution reads its whole return, not its price
  # move alone.
  #
  # Acceptance criteria:
  # - A view keeps the coupon only where it holds the account the coupon was
  #   credited to: with the account and without the depot, the bond stands in
  #   the table with its income alone; with the depot and without the
  #   account, with its price move alone.
  # - The read across portfolios gives the figures of the portfolio's.
  test "a coupon naming its bond is the bond's income, where the account is in the scope" do
    world = base_world()
    bond = create_security!(name: "Rail Bond 2031", ticker: nil, isin: "XSLARKSPUR33")
    deposit!(world, "10000", ~D[2025-03-02])
    buy!(world, bond, quantity: "100", price: "99.50", fees: "5", date: ~D[2025-03-10])
    put_quotes!(bond, [{~D[2025-12-31], "99"}, {~D[2026-06-30], "100.25"}])
    book_cash!(world, "interest", "1.10", ~D[2026-03-31])
    book_cash!(world, "interest", "400", ~D[2026-04-15], security_id: bond.id)

    account = view_over!([], [world.cash])
    depot = view_over!([world.depot], [])

    for {scope, view_id, row, foot} <- [
          {"the portfolio", nil, {"9900", "0", "400", "0", "10025", "525"},
           {"525", {"1.1", "0", "0", "0"}, "526.1"}},
          {"the account alone", account.id, {"0", "0", "400", "0", "0", "400"},
           {"400", {"1.1", "0", "0", "0"}, "401.1"}},
          {"the depot alone", depot.id, {"9900", "0", "0", "0", "10025", "125"},
           {"125", @no_remainder, "125"}}
        ] do
      {:ok, across} = Contribution.for_view(view_id, period: "ytd", today: @today)

      for read <- [contribution!(world, view: view_id), across] do
        assert {scope, rows(read)} == {scope, [Tuple.insert_at(row, 0, bond.name)]}
        assert {scope, foot(read)} == {scope, foot}
        assert [%{isin: "XSLARKSPUR33"}] = read.positions
      end
    end
  end

  # -- the edges of the read ------------------------------------------------------

  # User story (FR-41, ADR-0051 §6):
  # As the operator's agent asking about a view that was deleted meanwhile,
  # I want the contribution read to answer that the view is not found,
  # so that a stale view id costs me one round trip and never a crash.
  test "an unknown view is a not-found, narrowing a portfolio or across them" do
    world = base_world()
    narrowed = Contribution.for_portfolio(world.portfolio.id, view: 9_999_999, today: @today)

    assert narrowed == {:error, :view_not_found}
    assert Contribution.for_view(9_999_999, today: @today) == {:error, :view_not_found}
  end

  # User story (FR-41, ADR-0051 §5):
  # As a local portfolio maintainer,
  # I want the contribution table to end today unless told otherwise, valued
  # in EUR across portfolios,
  # so that the table and the performance badge beside it speak about the
  # same days.
  test "without a today the window ends on the host's today, in euros" do
    world = base_world()
    first_day = Clock.today()
    deposit!(world, "100", Date.add(first_day, -3))

    {:ok, in_portfolio} = Contribution.for_portfolio(world.portfolio.id)
    {:ok, across} = Contribution.for_view(nil)
    last_day = Clock.today()

    for {scope, read} <- [portfolio: in_portfolio, across: across] do
      assert read.end_date in [first_day, last_day], "#{scope}: #{read.end_date}"
      assert {scope, read.base_currency} == {scope, "EUR"}
    end
  end
end
