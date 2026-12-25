defmodule Portfolixir.Portfolios.Performance.UnratedValueTest do
  # What has no exchange rate stands outside the return (#1690; ADR-0010,
  # amendment of 2026-12-24): what the return, the money result and its
  # split read of money that moves into a currency without a rate, and of
  # what enters with the currency's first one.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1, digits: 2]
  import Portfolixir.StoredRows, only: [store_past_changeset!: 1]
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Bands
  alias Portfolixir.Portfolios.Performance.Benchmark
  alias Portfolixir.Portfolios.Performance.Contribution

  @zero Decimal.new("0")

  # Every world runs from 1 to 12 January 2019. The dollar's first rate is of
  # the 10th, 1.25 for one euro; the pound's, 0.8, is older than the world.
  @first ~D[2019-01-01]
  @bought ~D[2019-01-05]
  @between ~D[2019-01-07]
  @rated ~D[2019-01-10]
  @later ~D[2019-01-11]
  @today ~D[2019-01-12]

  # -- the worlds -------------------------------------------------------------

  defp rates! do
    put_rate!("GBP", ~D[2018-12-03], "0.8")
    put_rate!("USD", @rated, "1.25")
  end

  defp share!(currency \\ "USD", name \\ "Share"),
    do: create_security!(name: name, ticker: nil, currency: currency)

  # 1,000 EUR paid in on the 1st, 4 dollar shares bought for 400 EUR on the
  # 5th; `costs` add the trade's fees.
  defp euros_into_shares!(share, costs \\ []) do
    world = base_world()
    deposit!(world, "1000", @first)
    buy_for_euros!(world, share, costs)
    world
  end

  defp buy_for_euros!(world, share, costs \\ []) do
    fees = Keyword.get(costs, :fees, "0")

    cross_trade!(world, share,
      quantity: "4",
      price: "100",
      settled: "400",
      fees: fees,
      gross: Decimal.add("400", fees),
      date: @bought
    )
  end

  defp sell_for_euros!(world, share, amount, date, price \\ "110") do
    cross_trade!(world, share,
      type: "sell",
      quantity: "4",
      price: price,
      settled: amount,
      gross: amount,
      date: date
    )
  end

  # 1,000 USD paid in and spent on 10 dollar shares, first closed at 120 on the
  # day of the first rate: 960 EUR.
  defp dollars_into_shares!(world, share) do
    book_days!(world, share, [
      {@first, deposit: "1000", buy: {"10", "100"}},
      {@rated, close: "120"}
    ])

    world
  end

  # -- the reads --------------------------------------------------------------

  # The TTWROR, the money result and the part of it that entered or left for
  # want of a rate, over the whole history unless `opts` name another window.
  defp figures(scope, opts \\ []) do
    read = performance(scope, opts)
    {digits(read.ttwror, 6), digits(read.result, 4), digits(Map.get(read, :unrated_value))}
  end

  defp performance({:view, view_id}, opts), do: ok!(Performance.for_view(view_id, reading(opts)))

  defp performance({portfolio, view_id}, opts),
    do: ok!(Performance.for_portfolio(portfolio.id, reading([view: view_id] ++ opts)))

  defp performance(world, opts), do: performance({world.portfolio, nil}, opts)

  defp contribution({:view, view_id}, opts),
    do: ok!(Contribution.for_view(view_id, reading(opts)))

  defp contribution({portfolio, view_id}, opts),
    do: ok!(Contribution.for_portfolio(portfolio.id, reading([view: view_id] ++ opts)))

  defp contribution(world, opts), do: contribution({world.portfolio, nil}, opts)

  defp bands({:view, view_id}, opts), do: ok!(Bands.for_view(view_id, reading(opts)))

  defp bands({portfolio, view_id}, opts),
    do: ok!(Bands.for_portfolio(portfolio.id, reading([view: view_id] ++ opts)))

  defp bands(world, opts), do: bands({world.portfolio, nil}, opts)

  defp reading(opts), do: Keyword.merge([period: "max", today: @today], opts)
  defp ok!({:ok, read}), do: read

  # What holds in every world, scope and window: the result is the end value
  # less the start value less the flows; the positions and the lines add up to
  # it, the line of its own being the performance read's figure; and what the
  # bands made, each less its flows, adds up to the result less that figure.
  defp assert_adds_up(label, scope, opts \\ []) do
    read = performance(scope, opts)
    split = contribution(scope, opts)
    layers = bands(scope, [level: :security] ++ opts)
    unrated = Map.get(read, :unrated_value, @zero)

    booked =
      read.end_value |> Decimal.sub(read.start_value) |> Decimal.sub(read.net_external_flows)

    split_up = Decimal.add(split.totals.positions, split.totals.remainder)

    made =
      for band <- layers.bands, reduce: @zero do
        sum ->
          band.end_value
          |> Decimal.sub(band.start_value)
          |> Decimal.sub(band.net_flows)
          |> Decimal.add(sum)
      end

    assert {label, digits(booked), digits(split_up), digits(split.remainder[:unrated_value]),
            digits(Decimal.add(made, unrated))} ==
             {label, digits(read.result), digits(read.result), digits(unrated),
              digits(read.result)}
  end

  # -- the return -------------------------------------------------------------

  # User story (#1690; ADR-0010, amendment of 2026-12-24):
  # As a local portfolio maintainer who holds money in a currency before the
  # instance has a rate for it,
  # I want the value that comes into my total with the first rate, and the
  # money that leaves it for such a currency, to stand outside my return,
  # so that my TTWROR says what my money earned and not when a rate arrived.
  #
  # Acceptance criteria, each a row; the figures are the TTWROR, the money
  # result and `unrated_value`, what entered less what left:
  # - What is held in a currency enters at the day's price and rate, the
  #   shares and the cash, beside no other money, beside euros and beside
  #   pounds that had a rate all along.
  # - What a trade pays for a share in such a currency leaves at its amount,
  #   also where it is all the money there is, and its fee is a loss.
  # - A sale before the first rate brings its proceeds back in; what it made
  #   is in no return.
  # - A share whose price comes to be stated in such a currency leaves at its
  #   value of the day before.
  # - An overdraft enters as what it is, a debt.
  # - A split on or before the day of the first rate changes nothing.
  # - A dividend credited in euros is return, one credited in the currency
  #   without a rate enters with the balance.
  # - Money paid in on the day it leaves for such a currency is not netted with
  #   it (#1706): the day reads as it would with a rate.
  test "value enters and leaves the total for want of a rate without being a return" do
    rates!()

    table = [
      {"1,000 USD in shares, first closed on the day of the rate", {"0", "960", "960"},
       fn -> dollars_into_shares!(base_world(cash_currency: "USD"), share!()) end},
      {"the same beside 1,000 EUR that earn 10", {"0.005102", "970", "960"},
       fn ->
         world = base_world(cash_currency: "USD")
         euros = further_depot(world, "Euro")
         deposit!(euros, "1000", @first)
         book_cash!(euros, "interest", "10", @rated)
         dollars_into_shares!(world, share!())
       end},
      {"the same beside 800 GBP that earn 8", {"0.005102", "970", "960"},
       fn ->
         world = base_world(cash_currency: "USD")
         pounds = further_depot(world, "Pound", "GBP")
         deposit!(pounds, "800", @first, currency: "GBP")
         book_cash!(pounds, "interest", "8", @rated, currency_code: "GBP")
         dollars_into_shares!(world, share!())
       end},
      {"400 of 1,000 EUR spent on dollar shares worth 400", {"0", "0", "0"},
       fn ->
         share = share!()
         put_quote!(share, @rated, "125")
         euros_into_shares!(share)
       end},
      {"the same, quoted since the purchase", {"0", "0", "0"},
       fn ->
         share = share!()
         put_quotes!(share, [{@bought, "100"}, {@rated, "125"}])
         euros_into_shares!(share)
       end},
      {"all 400 EUR spent on dollar shares", {"0", "0", "0"},
       fn ->
         share = share!()
         world = base_world()
         deposit!(world, "400", @first)
         buy_for_euros!(world, share)
         put_quote!(share, @rated, "125")
         world
       end},
      # 1,010 held and 400 left, of 1,000 and 400.
      {"400 EUR paid in and spent so on a day that earns 10", {"0.007143", "10", "0"},
       fn ->
         share = share!()
         world = euros_into_shares!(share)
         deposit!(world, "400", @bought)
         book_cash!(world, "interest", "10", @bought)
         put_quote!(share, @rated, "125")
         world
       end},
      # (595 + 400) / 1000; the shares enter at 480.
      {"a fee of 5 on the purchase, the shares worth 480", {"-0.005", "75", "80"},
       fn ->
         share = share!()
         put_quote!(share, @rated, "150")
         euros_into_shares!(share, fees: "5")
       end},
      {"sold for 450 EUR before the first rate", {"0", "50", "50"},
       fn ->
         share = share!()
         world = euros_into_shares!(share)
         sell_for_euros!(world, share, "450", @between)
         world
       end},
      # 4 x 120 / 1.25 = 384 on the day of the rate.
      {"bought in euros, then closed in dollars", {"0", "-16", "-16"},
       fn ->
         share = share!()
         world = base_world()
         deposit!(world, "1000", @first)

         account_trade!(world, "buy", share, @first, quantity: "4", price: "100")

         put_quote!(share, @bought, "120")
         world
       end},
      # A fee of 125 USD on an empty dollar account: 100 EUR of debt.
      {"an overdrawn dollar account beside 1,000 EUR", {"0", "-100", "-100"},
       fn ->
         world = base_world()
         dollars = further_depot(world, "Dollar", "USD")
         deposit!(world, "1000", @first)
         book_cash!(dollars, "fee", "125", @bought, currency_code: "USD")
         world
       end},
      {"a split two for one before the first rate", {"0", "80", "80"},
       fn ->
         share = share!()
         world = euros_into_shares!(share)
         split!(share, @between, {2, 1})
         put_quote!(share, @rated, "75")
         world
       end},
      {"a split two for one on the day of the first rate", {"0", "80", "80"},
       fn ->
         share = share!()
         world = euros_into_shares!(share)
         split!(share, @rated, {2, 1})
         put_quote!(share, @rated, "75")
         world
       end},
      # (600 + 12) / 600.
      {"a dividend of 12 EUR before the first rate", {"0.02", "12", "0"},
       fn ->
         share = share!()
         world = euros_into_shares!(share)
         book_cash!(world, "dividend", "12", @between, security_id: share.id)
         put_quote!(share, @rated, "125")
         world
       end},
      # 1,000 USD in shares at 120 and 25 USD of cash.
      {"a dividend of 25 USD before the first rate", {"0", "980", "980"},
       fn ->
         share = share!()
         world = dollars_into_shares!(base_world(cash_currency: "USD"), share)

         book_cash!(world, "dividend", "25", @between,
           security_id: share.id,
           currency_code: "USD"
         )

         world
       end}
    ]

    built = for {name, expected, build} <- table, do: {name, expected, build.()}

    assert for({name, _expected, world} <- built, do: {name, figures(world)}) ==
             for({name, expected, _world} <- built, do: {name, expected})

    for {name, _expected, world} <- built, do: assert_adds_up(name, world)
  end

  # User story (#1690; ADR-0010, amendment of 2026-12-24, points 1 to 3):
  # As a local portfolio maintainer whose accounts are in several currencies,
  # I want each currency to come into my return with its own first rate, and
  # what moves between two accounts to cross by the side that has a rate,
  # so that one missing rate moves no other money's return.
  #
  # Acceptance criteria, each a row with the TTWROR, the money result and
  # `unrated_value`:
  # - Two currencies whose first rates come on different days enter each on
  #   its own day.
  # - A sale of euro shares into a dollar account without a rate leaves at the
  #   price it was sold at: the price move of its day stays return.
  # - A purchase of euro shares at a dollar price enters at their euro close,
  #   and their move from then on is return.
  # - A transfer stored between a euro and a dollar account leaves with the
  #   euros it took, and enters the other way round with the euros it brought.
  # - Shares delivered in at a euro price while their close is in dollars are
  #   a flow at that price and leave; delivered out at one, they enter first.
  # - Euro shares delivered at a dollar price are a flow of 0: they enter at their
  #   close, and leave at it.
  # - A deposit in a currency without a rate is a flow of 0.
  # - A gap after the first rate is carried: the next rate's move is return.
  test "each currency enters with its own first rate, and a gap after it is carried" do
    rates!()
    put_rate!("CHF", @between, "0.5")

    table = [
      # 2,000 EUR with 100 CHF from the 7th, 1,000 USD from the 10th, 41 EUR of
      # interest on the 11th: 3,041 / 3,000.
      {"francs on the 7th, dollars on the 10th", {"0.013667", "1041", "1000"},
       fn ->
         world = base_world()
         deposit!(world, "2000", @first)

         deposit!(further_depot(world, "Franc", "CHF"), "100", @first, currency: "CHF")
         deposit!(further_depot(world, "Dollar", "USD"), "1000", @first, currency: "USD")
         book_cash!(world, "interest", "41", @later)
         world
       end},
      # 10 at 100, sold at 110 for 1,375 USD, 1,100 EUR on the day of the rate.
      {"euro shares sold into dollars", {"0.1", "100", "0"},
       fn ->
         share = share!("EUR")
         world = base_world(cash_currency: "USD")
         delivery!(world, "inbound_delivery", share, "10", @first, price: "100")
         put_quotes!(share, [{@first, "100"}, {@bought, "110"}])

         cross_trade!(world, share,
           type: "sell",
           quantity: "10",
           price: "110",
           settled: "1375",
           gross: "1375",
           date: @bought
         )

         world
       end},
      # 4 enter at 80 EUR beside 1,000 EUR on the 5th, the 100 USD left over on
      # the day of the rate; then 88 EUR a share: 1,432 / 1,400.
      {"euro shares bought at a dollar price", {"0.022857", "432", "400"},
       fn ->
         share = share!("EUR")
         world = base_world()
         dollars = further_depot(world, "Dollar", "USD")
         deposit!(world, "1000", @first)
         deposit!(dollars, "500", @first, currency: "USD")
         account_trade!(dollars, "buy", share, @bought, quantity: "4", price: "100")
         put_quotes!(share, [{@bought, "80"}, {@later, "88"}])
         world
       end},
      {"euros moved to a dollar account", {"0", "-300", "-300"},
       fn ->
         world = base_world()
         dollars = further_depot(world, "Dollar", "USD")
         deposit!(world, "1000", @first)
         store_transfer!(world, world.cash, dollars.cash, "300")
         book_cash!(dollars, "removal", "300", @between, currency_code: "USD")
         world
       end},
      {"dollars moved to a euro account", {"0", "300", "300"},
       fn ->
         world = base_world()
         dollars = further_depot(world, "Dollar", "USD")
         deposit!(world, "1000", @first)
         deposit!(dollars, "300", @first, currency: "USD")
         store_transfer!(world, dollars.cash, world.cash, "300")
         world
       end},
      # In at 400 EUR on the 5th, worth 480 on the day of the rate.
      {"shares delivered in at a euro price, closed in dollars", {"0", "80", "80"},
       fn ->
         share = share!()
         world = base_world()
         deposit!(world, "1000", @first)
         put_quotes!(share, [{@first, "100"}, {@rated, "150"}])
         delivery!(world, "inbound_delivery", share, "4", @bought, price: "100")
         world
       end},
      {"delivered out again at a euro price before the rate", {"0", "40", "40"},
       fn ->
         share = share!()
         world = base_world()
         deposit!(world, "1000", @first)
         put_quote!(share, @first, "100")
         delivery!(world, "inbound_delivery", share, "4", @bought, price: "100")
         delivery!(world, "outbound_delivery", share, "4", @between, price: "110")
         world
       end},
      {"euro shares delivered in at a dollar price", {"0", "1000", "1000"},
       fn ->
         share = share!("EUR")
         world = base_world()
         deposit!(world, "1000", @first)
         put_quote!(share, @first, "100")
         at_dollars = [price: "110", currency_code: "USD"]
         delivery!(world, "inbound_delivery", share, "10", @bought, at_dollars)
         world
       end},
      {"euro shares delivered out at one", {"0", "-1000", "-1000"},
       fn ->
         share = share!("EUR")
         world = base_world()
         at_dollars = [price: "110", currency_code: "USD"]

         book_days!(world, share, [
           {@first, deposit: "2000", buy: {"10", "100"}, close: "100"}
         ])

         delivery!(world, "outbound_delivery", share, "10", @bought, at_dollars)
         world
       end},
      {"dollars paid in and taken out before the rate", {"0", "0", "0"},
       fn ->
         world = base_world()
         dollars = further_depot(world, "Dollar", "USD")
         deposit!(world, "1000", @first)
         deposit!(dollars, "300", @first, currency: "USD")
         book_cash!(dollars, "removal", "300", @between, currency_code: "USD")
         world
       end},
      # The pound's rate of December is carried to the 10th: 1,000 to 1,250 EUR.
      {"a gap after the first rate", {"0.25", "250", "0"},
       fn ->
         world = base_world(cash_currency: "GBP")
         deposit!(world, "800", @first, currency: "GBP")
         world
       end}
    ]

    built = for {name, expected, build} <- table, do: {name, expected, build.()}
    put_rate!("GBP", @rated, "0.64")

    assert for({name, _expected, world} <- built, do: {name, figures(world)}) ==
             for({name, expected, _world} <- built, do: {name, expected})

    for {name, _expected, world} <- built, do: assert_adds_up(name, world)
  end

  # User story (#1690; ADR-0010, amendment of 2026-12-24, point 2):
  # As a local portfolio maintainer whose first rate comes on a day on which
  # something else happens too,
  # I want only what was carried into that day to enter, at the day's start,
  # so that what the day itself earned stays return.
  #
  # Acceptance criteria, each a row with the TTWROR, the money result and
  # `unrated_value`:
  # - Interest and a dividend credited on the day are return, on what entered;
  #   a deposit and a removal of the day are flows, and no flow is netted with
  #   what entered (#1706): the day reads as with a rate all along.
  # - Shares sold on the day at its close enter first and make nothing.
  # - Shares bought with crowns that have a rate leave with the crowns, and
  #   enter with their own currency's first rate.
  # - A first rate on the history's last day enters beside that day's return.
  # - What enters was there at the open: money that enters beside a debt of less
  #   makes the day one that opens above zero, and a debt that enters beside less
  #   money one that opens below it, which has no return (#1710).
  test "on the day of the first rate only what was carried into it enters" do
    rates!()
    put_rate!("SEK", @between, "10")
    put_rate!("NOK", @today, "10")

    # 1,000 EUR beside 1,000 units of `currency`, then one more booking there.
    beside_euros = fn currency, booking ->
      world = base_world()
      deposit!(world, "1000", @first)
      account = further_depot(world, "Further", currency)
      deposit!(account, "1000", @first, currency: currency)
      booking.(world, account)
      world
    end

    dollars = fn type, amount ->
      fn _world, account ->
        book_cash!(account, type, amount, @rated, currency_code: "USD")
      end
    end

    # The euros and the dollars there before, then the euros of the day.
    in_two_currencies = fn {euros, dollars}, bookings ->
      fn ->
        world = base_world()
        account = further_depot(world, "Further", "USD")
        for {type, amount} <- euros, do: book_cash!(world, to_string(type), amount, @first)
        for {type, amount} <- bookings, do: book_cash!(world, to_string(type), amount, @rated)

        for {type, amount} <- dollars,
            do: book_cash!(account, to_string(type), amount, @first, currency_code: "USD")

        world
      end
    end

    table = [
      # 7 on 700.
      {"800 enter beside a debt of 100", {"0.01", "807", "800"},
       in_two_currencies.({[removal: "100"], [deposit: "1000"]}, interest: "7")},
      {"a debt of 400 enters beside 100", {"0", "-393", "-400"},
       in_two_currencies.({[deposit: "100"], [removal: "500"]}, deposit: "1000", interest: "7")},
      # 8 on 1,800.
      {"interest of 10 USD", {"0.004444", "808", "800"},
       fn -> beside_euros.("USD", dollars.("interest", "10")) end},
      {"a deposit of 500 USD", {"0", "800", "800"},
       fn -> beside_euros.("USD", dollars.("deposit", "500")) end},
      {"a removal of 500 USD", {"0", "800", "800"},
       fn -> beside_euros.("USD", dollars.("removal", "500")) end},
      # 1,010 held and 800 out, of 1,000 and the 800 that entered.
      {"a removal of all 1,000 USD, beside 10 EUR of interest", {"0.005556", "810", "800"},
       fn ->
         beside_euros.("USD", fn world, account ->
           book_cash!(world, "interest", "10", @rated)
           book_cash!(account, "removal", "1000", @rated, currency_code: "USD")
         end)
       end},
      # 8 on 600 and 480.
      {"a dividend of 10 USD on shares worth 480", {"0.007407", "88", "80"},
       fn ->
         share = share!()
         world = euros_into_shares!(share)
         put_quote!(share, @rated, "150")
         account = further_depot(world, "Dollar", "USD")

         book_cash!(account, "dividend", "10", @rated,
           security_id: share.id,
           currency_code: "USD"
         )

         world
       end},
      {"shares sold at the day's close, for 480", {"0", "80", "80"},
       fn ->
         share = share!()
         world = euros_into_shares!(share)
         put_quote!(share, @rated, "150")
         sell_for_euros!(world, share, "480", @rated, "150")
         world
       end},
      # 1,000 SEK are 100 EUR; 500 of them bought shares worth 400.
      {"shares bought with crowns", {"0", "450", "450"},
       fn ->
         share = share!()
         world = base_world(cash_currency: "SEK")
         deposit!(world, "1000", @first, currency: "SEK")

         cross_trade!(world, share,
           quantity: "4",
           price: "100",
           settled: "500",
           gross: "500",
           date: ~D[2019-01-08]
         )

         put_quote!(share, @rated, "125")
         world
       end},
      # 10 on 1,000 and the 100 that 1,000 NOK are.
      {"a first rate on the last day", {"0.009091", "110", "100"},
       fn ->
         beside_euros.("NOK", fn world, _account ->
           book_cash!(world, "interest", "10", @today)
         end)
       end}
    ]

    built = for {name, expected, build} <- table, do: {name, expected, build.()}

    assert for({name, _expected, world} <- built, do: {name, figures(world)}) ==
             for({name, expected, _world} <- built, do: {name, expected})

    for {name, _expected, world} <- built, do: assert_adds_up(name, world)
  end

  # A transfer between two currencies: stored before the rule that refuses it
  # (#1490), one amount in the first account's currency.
  defp store_transfer!(world, from, to, amount) do
    store_past_changeset!(%Transaction{
      portfolio_id: world.portfolio.id,
      cash_account_id: from.id,
      counter_cash_account_id: to.id,
      type: "cash_transfer",
      date: @bought,
      gross_amount: Decimal.new(amount),
      currency_code: from.currency_code
    })
  end

  # -- a view -----------------------------------------------------------------

  # User story (#1690; ADR-0019; ADR-0010, amendment of 2026-12-24):
  # As a local portfolio maintainer reading one view of my accounts,
  # I want what crosses the view's edge to stay a flow and what crosses into a
  # currency without a rate inside the view to stand outside its return,
  # so that no booking is counted on both edges.
  #
  # Acceptance criteria, for 4 dollar shares bought for 400 EUR and a fee of 5
  # on the 5th, worth 480 EUR on the day of the first rate, and 100 USD of
  # cash; the figures are the TTWROR, the money result and `unrated_value`:
  # - The view of the depot alone takes the purchase as a flow of 405 and
  #   loses its fee; the 400 leave and 480 enter.
  # - The view of the euro account alone gives 405 away and returns nothing.
  # - The view of the dollar account alone starts with the first rate.
  # - A view of all accounts and no view answer what the portfolio does, and
  #   so does the portfolio narrowed by each view.
  # - The depot whose euro shares were paid in dollars without a rate starts
  #   with the price they were bought at.
  test "a view takes its edge as a flow and the missing rate as none" do
    rates!()
    share = share!()
    world = euros_into_shares!(share, fees: "5")
    dollars = further_depot(world, "Dollar", "USD")
    deposit!(dollars, "100", @first, currency: "USD")
    put_quote!(share, @rated, "150")

    of_euros = share!("EUR", "Euro share")
    other = base_world(name: "Second", cash_currency: "USD")

    cross_trade!(other, of_euros,
      quantity: "10",
      price: "50",
      settled: "600",
      gross: "600",
      date: @bought
    )

    put_quotes!(of_euros, [{@bought, "50"}, {@later, "55"}])

    depot = bucket!("Depot")
    euro = bucket!("Euro")
    dollar = bucket!("Dollar")
    second = bucket!("Second")

    file!([world.depot], [], depot)
    file!([], [world.cash], euro)
    file!([], [dollars.cash], dollar)
    file!([other.depot], [], second)
    file!([], [other.cash], second)

    views = %{
      depot: view!("Depot", [depot]).id,
      euro: view!("Euro", [euro]).id,
      dollar: view!("Dollar", [dollar]).id,
      first: view!("First", [depot, euro, dollar]).id,
      second: view!("Second", [second]).id
    }

    # 400 / 405 on the day of the purchase; 995 / 1000 with the cash beside it.
    table = [
      {:depot, {"-0.012346", "75", "80"}},
      {:euro, {"0", "0", "0"}},
      {:dollar, {"0", "80", "80"}},
      {:first, {"-0.005", "155", "160"}}
    ]

    for scope <- [&{:view, &1}, &{world.portfolio, &1}] do
      assert for({view, _expected} <- table, do: {view, figures(scope.(views[view]))}) == table

      for {view, _expected} <- table,
          do: assert_adds_up(view, scope.(views[view]))
    end

    assert figures(world) == {"-0.005", "155", "160"}
    # 500 enter on the 5th; 600 USD of debt on the 10th, 480 EUR; 550 on the 11th:
    # (550 - 480) / (500 - 480).
    assert figures(other) == {"2.5", "70", "20"}
    assert figures({:view, views.second}) == figures(other)

    everything = {:view, nil}
    assert {_ttwror, "225", "180"} = figures(everything)
    assert_adds_up("everything", everything)
    assert_adds_up("the second portfolio", other)

    # Its depot without its account: the units came for nothing countable.
    of_depot = view_over!([other.depot], [])
    assert figures({:view, of_depot.id}) == {"0.1", "550", "500"}
    assert_adds_up("the second depot", {:view, of_depot.id})
  end

  defp file!(depots, accounts, bucket) do
    owner = Actor.owner_ui()
    for depot <- depots, do: :ok = Buckets.set_depot_default_buckets(owner, depot, [bucket.id])
    for cash <- accounts, do: :ok = Buckets.set_cash_account_buckets(owner, cash, [bucket.id])
  end

  # -- a window ---------------------------------------------------------------

  # User story (#1690):
  # As a local portfolio maintainer switching periods,
  # I want a period to hold what left or entered inside it and no more,
  # so that each period's return starts with what the total held.
  #
  # Acceptance criteria, for 1,000 EUR of which 400 bought dollar shares on
  # the 5th, worth 480 with the first rate on the 10th and 528 on the 12th;
  # the figures are the TTWROR, the money result and `unrated_value`:
  # - The whole history holds both crossings.
  # - A period that starts between the purchase and the first rate, or on the
  #   day of the first rate, holds the 480 that enter.
  # - One that starts after it holds neither, and its start value holds the 480.
  # - One that ends before the first rate holds the 400 that left, and one that
  #   ends on its day both.
  # - A view of 1,000 dollars alone, which earn 10 on the 11th, holds nothing
  #   before the first rate and starts with it, on the period's first day or
  #   on its last.
  test "a period holds what crossed inside it" do
    rates!()
    share = share!()
    world = euros_into_shares!(share)
    put_quotes!(share, [{@rated, "150"}, {@today, "165"}])

    table = [
      {{@first, @today}, {"0.044444", "128", "80"}},
      {{@between, @today}, {"0.044444", "528", "480"}},
      {{@rated, @today}, {"0.044444", "528", "480"}},
      {{@later, @today}, {"0.044444", "48", "0"}},
      {{@first, @between}, {"0", "-400", "-400"}},
      {{@between, ~D[2019-01-08]}, {"0", "0", "0"}},
      {{@first, @rated}, {"0", "80", "80"}},
      {{@rated, @rated}, {"0", "480", "480"}}
    ]

    window = fn {from, to} -> [period: {:range, from, to}] end

    assert for({days, _expected} <- table, do: {days, figures(world, window.(days))}) == table

    for {days, _expected} <- table do
      assert_adds_up(days, world, window.(days))
      assert_adds_up(days, {:view, nil}, window.(days))
    end

    dollars = further_depot(world, "Dollar", "USD")
    deposit!(dollars, "1000", @first, currency: "USD")
    book_cash!(dollars, "interest", "10", @later, currency_code: "USD")
    alone = {:view, view_over!([], [dollars.cash]).id}

    table = [
      {{@first, @between}, {"0", "0", "0"}},
      {{@first, @rated}, {"0", "800", "800"}},
      {{@rated, @today}, {"0.01", "808", "800"}},
      {{@later, @today}, {"0.01", "8", "0"}}
    ]

    assert for({days, _expected} <- table, do: {days, figures(alone, window.(days))}) == table
    for {days, _expected} <- table, do: assert_adds_up(days, alone, window.(days))
  end

  # -- the split of the result ------------------------------------------------

  # User story (#1690; ADR-0051 §3 and §5, amended on 2026-12-24):
  # As a local portfolio maintainer reading which position made my result,
  # I want a position to start with its currency's first rate, and what
  # entered or left for want of one on a line of its own,
  # so that no position is credited with its own purchase and no currency gain
  # is reported that was none.
  #
  # Acceptance criteria:
  # - A position held before its currency's first rate has the value it entered
  #   at as its net flow; its contribution is what it made from then on, less
  #   the fee of its purchase.
  # - One sold before the first rate, and one whose currency never gets one,
  #   contribute their fees alone.
  # - A balance enters on the line and moves the currency effect on cash from
  #   the next day on.
  # - The line is what the performance read calls `unrated_value`.
  test "a position starts with its currency's first rate, and the line holds what crossed" do
    rates!()
    put_rate!("USD", @today, "1")

    [held, sold, never] =
      for {c, n} <- [{"USD", "Held"}, {"USD", "Sold"}, {"SEK", "Never"}],
          do: share!(c, n)

    world = euros_into_shares!(held, fees: "5")
    deposit!(world, "1000", @first)
    dollars = further_depot(world, "Dollar", "USD")
    deposit!(dollars, "100", @first, currency: "USD")
    buy_for_euros!(world, sold, fees: "3")
    sell_for_euros!(world, sold, "450", @between)
    buy_for_euros!(world, never, fees: "2")
    put_quote!(held, @rated, "150")

    split = contribution(world, [])

    rows =
      for row <- split.positions, into: %{} do
        {row.name,
         {digits(row.net_flows), digits(row.costs), digits(row.end_value),
          digits(row.contribution)}}
      end

    assert rows == %{
             # 480 with the first rate, 600 on the 12th.
             "Held" => {"480", "5", "600", "115"},
             "Sold" => {"0", "3", "0", "-3"},
             "Never" => {"0", "2", "0", "-2"}
           }

    assert Map.new(split.remainder, fn {line, amount} -> {line, digits(amount)} end) == %{
             interest: "0",
             standalone_fees_and_taxes: "0",
             # 100 USD: 80 EUR on the 10th, 100 on the 12th.
             cash_currency_effect: "20",
             # -400 -400 +450 -400, then 480 and 80.
             unrated_value: "-190"
           }

    assert_adds_up("three positions", world)
  end

  # User story (#1690; FR-57):
  # As a local portfolio maintainer reading each band's own return,
  # I want a band to start with its currency's first rate and to leave where
  # its price loses one,
  # so that a band reads no gain and no loss the whole reads none of.
  #
  # Acceptance criteria, on the return scale:
  # - A share bought before the first rate starts at 0 % on its day and reads
  #   10 % after 480 became 528.
  # - One valued at its euro price until a dollar close without a rate came
  #   keeps the return it had, 0 %, and goes on from the value it enters at.
  # - A category that holds the first of them beside a euro share of 500 reads
  #   what the two made together from the first rate on.
  # - The line of the whole is the TTWROR.
  test "a band's own return starts where its value does" do
    rates!()
    [entering, leaving] = for name <- ["Entering", "Leaving"], do: share!("USD", name)
    steady = share!("EUR", "Steady")
    world = euros_into_shares!(entering)
    deposit!(world, "900", @first)
    account_trade!(world, "buy", leaving, @first, quantity: "4", price: "100")
    buy!(world, steady, quantity: "5", price: "100", date: @first)
    put_quote!(steady, @first, "100")
    put_quote!(leaving, @between, "120")
    put_quotes!(entering, [{@rated, "150"}, {@today, "165"}])

    tree = tree!("Sleeves")
    mixed = category!(tree, "Mixed")
    for security <- [entering, steady], do: assign!(security, mixed)

    returns = fn read ->
      for band <- read.bands, into: %{} do
        {band.name, band.returns |> Enum.map(&(&1 && digits(&1, 6))) |> Enum.dedup()}
      end
    end

    by_security = bands(world, level: :security, scale: :ttwror)
    by_category = bands(world, level: :category, scale: :ttwror, classification_id: tree.id)

    assert returns.(by_security) == %{
             "Entering" => [nil, "0", "0.1"],
             "Leaving" => ["0"],
             "Steady" => ["0"]
           }

    # 500, then 980 with the first rate and 1,028.
    assert returns.(by_category) == %{"Mixed" => ["0", "0.04898"]}

    # 600 EUR of cash, 500, 384 and 480; the 480 become 528.
    assert {ttwror, _result, _unrated} = figures(world)
    assert {ttwror, digits(by_security.parent.ttwror, 6)} == {"0.02444", "0.02444"}
    assert_adds_up("three bands", world)
  end

  # -- the money-weighted figures and the benchmark ---------------------------

  # User story (#1690; ADR-0034 and ADR-0046, amended on 2026-12-24):
  # As a local portfolio maintainer comparing my money with a benchmark,
  # I want what enters with a first rate read as money put in, and what leaves
  # as money taken out, by the MWR, the wealth multiple and the savings plan,
  # so that no figure beside the TTWROR reports the gain the TTWROR no longer
  # does.
  #
  # Acceptance criteria, over money on which nothing was earned:
  # - 1,000 USD that enter beside 1,000 EUR, and 400 EUR that leave for a share
  #   whose currency gets no rate: an irr and an mwr of 0, a multiple of 1, and
  #   an invested capital of the opening value, the flows and what crossed.
  # - A savings plan at 0 % ends at the invested capital, the portfolio's own
  #   end value, with an mwr of 0 on both sides (ADR-0046's first identity).
  # - One at a rate earns it on what entered from its day on: 800 EUR for two
  #   days beside 1,000 for eleven.
  # - A benchmark first quoted on the 11th takes the 1,800 as its opening
  #   value: what entered the day before is in it, and the deposit alone is
  #   named as a flow left out.
  test "the money-weighted figures and the savings plan read it as money put in or taken out" do
    rates!()
    entering = base_world()
    deposit!(entering, "1000", @first)
    dollars = further_depot(entering, "Dollar", "USD")
    deposit!(dollars, "1000", @first, currency: "USD")

    leaving = euros_into_shares!(share!("SEK", "Never rated"))

    for {name, world, invested} <- [{"entering", entering, "1800"}, {"leaving", leaving, "600"}] do
      read = performance(world, [])

      assert {name, digits(read.irr), digits(read.mwr), digits(read.wealth_multiple),
              digits(read.invested_capital), digits(read.end_value)} ==
               {name, "0", "0", "1", invested, invested}

      plan = savings_plan(world, "0")

      assert {name, digits(plan.invested_capital), digits(plan.benchmark_end_value),
              digits(plan.end_value_delta), digits(plan.portfolio_mwr),
              digits(plan.benchmark_mwr)} == {name, invested, invested, "0", "0", "0"}
    end

    rate = Decimal.new("0.1")
    factor = Benchmark.daily_rate_factor(rate)
    grown = fn amount, days -> Decimal.mult(amount, power(factor, days)) end

    assert digits(savings_plan(entering, "0.1").benchmark_end_value, 8) ==
             digits(Decimal.add(grown.(1000, 11), grown.(800, 2)), 8)

    index = share!("EUR", "Index Fund")
    put_quotes!(index, [{@later, "50"}, {@today, "55"}])
    late = benchmark(entering, {:security, index})

    assert {digits(late.savings_plan.invested_capital),
            digits(late.savings_plan.benchmark_end_value)} == {"1800", "1980"}

    assert [%{date: @first, flow: deposit}] = late.excluded_flows
    assert digits(deposit) == "1000"
  end

  defp savings_plan(world, rate),
    do: benchmark(world, {:rate, Decimal.new(rate)}).savings_plan

  defp benchmark(world, reference),
    do: ok!(Benchmark.for_portfolio(world.portfolio.id, reference, reading([])))

  defp power(factor, days),
    do: Enum.reduce(1..days//1, Decimal.new(1), fn _day, grown -> Decimal.mult(grown, factor) end)
end
