defmodule Portfolixir.Portfolios.Performance.SaleReinvestmentIncomeTest do
  # What the positions a switch bought paid (ADR-0057 §3): `income_apart`,
  # named beside the difference and never in it. What a switch cost is
  # sale_reinvestment_test.exs. Risk tier (ADR-0036): every figure is an exact
  # Decimal derived by hand. Every name and figure here is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 5,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      delivery!: 6,
      put_quotes!: 2,
      security_transfer!: 6,
      sell!: 3,
      split!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Performance.SaleReinvestment

  @today ~D[2026-03-10]

  @december ~D[2024-12-02]
  @buy_day ~D[2025-01-20]
  # Between the buy and the payment.
  @between ~D[2025-02-03]

  # Closes for the spans of one month and of three.
  @flat for date <- [~D[2025-01-15], ~D[2025-02-14], ~D[2025-02-21], ~D[2025-04-15]],
            do: {date, "50"}

  # A switch on flat closes: shares sold at 50 on 2025-01-15, and all their
  # money put into another security at 50, by default 20 shares on 2025-01-20.
  # `name` keeps the switches of one test apart.
  defp switch!(name, buys \\ [{20, @buy_day}]) do
    world = base_world(name: name)
    sold = create_security!(name: "Sold, #{name}", ticker: nil)
    bought = create_security!(name: "Bought, #{name}", ticker: nil)
    for security <- [sold, bought], do: put_quotes!(security, @flat)

    shares = buys |> Enum.map(&elem(&1, 0)) |> Enum.sum()
    sale = sell!(world, sold, quantity: "#{shares}", price: "50", date: ~D[2025-01-15])

    [buy | _more] =
      for {quantity, date} <- buys,
          do: buy!(world, bought, quantity: "#{quantity}", price: "50", date: date)

    %{world: world, bought: bought, sale: sale, buy: buy}
  end

  defp hold!(switch, quantity),
    do: buy!(switch.world, switch.bought, quantity: quantity, price: "45", date: @december)

  defp sell_bought!(switch, quantity),
    do: sell!(switch.world, switch.bought, quantity: quantity, price: "50", date: @between)

  defp deliver_in!(switch, quantity, date),
    do: deliver_untraded!(switch.world, switch.bought, quantity, date: date)

  defp deliver_out!(switch, quantity) do
    delivery!(switch.world, "outbound_delivery", switch.bought, quantity, @between, price: "50")
  end

  # The same portfolio with a second depot and its own cash account.
  defp second_depot!(%{world: world}) do
    second = add_depot(world.portfolio, cash_name: "Cash 2", depot_name: "Depot 2")
    %{world | cash: second.cash, depot: second.depot}
  end

  # A dividend of 10 on the bought security, inside the span of a month, which
  # ends on 2025-02-15.
  defp ten_paid!(%{world: world, bought: bought}),
    do: book_cash!(world, "dividend", "10", ~D[2025-02-10], security_id: bought.id)

  defp span(sale, label) do
    %{spans: spans} = Map.fetch!(SaleReinvestment.blocks([sale], @today), sale.id)
    Enum.find(spans, &(&1.span == label))
  end

  defp income_1m(sale), do: digits(span(sale, "1m").income_apart)

  # User story (R1, ADR-0057 §3: income is price only on both sides):
  # As the operator whose new position paid a dividend,
  # I want the bought positions' booked distributions within the span named
  # apart and never added,
  # so that I see them without the comparison counting what the kept side
  # cannot.
  #
  # Acceptance criteria:
  # - income_apart is each bought position's part of the distributions
  #   booked on its security after the buy and up to the span's end, before
  #   withholding tax (net plus tax): the share of the buy this sale paid for
  #   x the buy's quantity over the quantity held the day before.
  # - The difference does not include it.
  test "the bought positions' distributions are named apart, never added" do
    # 20 held before the sale: the dividends are paid on 40.
    switch = switch!("Two payments")
    hold!(switch, "20")

    for {date, net, tax} <- [{~D[2025-02-10], "18", "2"}, {~D[2025-03-10], "30", "0"}] do
      book_cash!(switch.world, "dividend", net, date, security_id: switch.bought.id, taxes: tax)
    end

    #   1m (2025-02-15): 20 / 40 x (18 + 2) = 10
    #   3m (2025-04-15): 10 + 20 / 40 x 30  = 25
    # At flat prices both sides are worth 1000: the difference stays 0.
    for {label, income} <- [{"1m", "10"}, {"3m", "25"}] do
      read = span(switch.sale, label)
      assert {label, digits(read.income_apart), digits(read.difference)} == {label, income, "0"}
    end
  end

  # User story (ADR-0057 §3: the bought positions' booked distributions are
  # named apart):
  # As the operator who switched into a security and trimmed it before it
  # paid,
  # I want no more than the booked payment named,
  # so that the income beside the difference is money that arrived.
  #
  # Acceptance criteria:
  # - A payment of 10 on what is left of the buys of one sale is theirs, once:
  #   10, never 10 for every share bought.
  # - A split in between changes the quantity, not the sum, a share rounded to
  #   six places (ADR-0028 §3) included.
  test "a distribution after a partial sale is named once" do
    table = [
      # 5 of the 5 left: 10, not 20 / 5 x 10 = 40.
      {"15 of the 20 sold", [{20, @buy_day}], &sell_bought!(&1, "15")},
      # 5 / 25 x 10 = 2 for the first buy, 20 / 25 x 10 = 8 for the second.
      {"15 of two buys' 40 sold", [{20, @buy_day}, {20, ~D[2025-01-23]}],
       &sell_bought!(&1, "15")},
      {"split 2:1, 30 of the 40 sold", [{20, @buy_day}],
       fn switch ->
         split!(switch.bought, ~D[2025-02-01], {2, 1})
         sell_bought!(switch, "30")
       end},
      # 20 / 3 shares are held as 6.666667, and 3.333333 are left.
      {"split 1:3, 3.333334 sold", [{20, @buy_day}],
       fn switch ->
         split!(switch.bought, ~D[2025-02-01], {1, 3})
         sell_bought!(switch, "3.333334")
       end},
      # Each lot of 10 / 7 rounds to 1.428571, the position, rounded as one, to
      # 4.285714.
      {"three buys split 1:7", [{10, @buy_day}, {10, ~D[2025-01-21]}, {10, ~D[2025-01-22]}],
       &split!(&1.bought, ~D[2025-02-01], {1, 7})}
    ]

    read =
      for {name, buys, trim!} <- table do
        switch = switch!(name, buys)
        trim!.(switch)
        ten_paid!(switch)
        {name, income_1m(switch.sale)}
      end

    assert read == for({name, _buys, _trim!} <- table, do: {name, "10"})
  end

  # User story (ADR-0057 §3):
  # As the operator who put the money of two sales into one security,
  # I want its payment shared between the two switches,
  # so that both together name the money that arrived, once.
  #
  # Acceptance criteria:
  # - A second sale of 1000 on 2025-01-22 buys 20 more on 2025-01-23, and 15 of
  #   the 40 are sold. 25 are left, 5 of the first buy and all 20 of the
  #   second: 5 / 25 x 10 = 2 and 20 / 25 x 10 = 8, together 10.
  test "two sales that paid for one security share its payment" do
    first = switch!("Two sales")
    other = create_security!(name: "Sold later", ticker: nil)
    put_quotes!(other, @flat)
    second = sell!(first.world, other, quantity: "20", price: "50", date: ~D[2025-01-22])
    buy!(first.world, first.bought, quantity: "20", price: "50", date: ~D[2025-01-23])
    sell_bought!(first, "15")
    ten_paid!(first)

    assert {income_1m(first.sale), income_1m(second)} == {"2", "8"}
  end

  # User story (ADR-0057 §3; which shares a sale takes is the ledger's
  # first in, first out):
  # As the operator whose bought security was also held, topped up or
  # delivered in,
  # I want a buy's part of a payment to be its own shares still held,
  # so that a payment on other shares is not counted as the switch's income.
  #
  # Acceptance criteria:
  # - A sale takes the shares bought first, and so does a delivery out; the
  #   buy's part is what is left of it over the quantity held the day before
  #   the payment.
  # - A payment that comes after the last share was sold is none of its income,
  #   and the span reads as any other.
  # - The buys of one day are left in proportion to their quantities, so
  #   deleting the buy and booking it again moves nothing.
  test "a buy's part of a distribution is its shares still held, the oldest sold first" do
    # 20 more bought on the buy's day in a second depot, whose account had no
    # sale; 30 of the 40 sold, 20 there and 10 here.
    in_two_depots! = fn switch ->
      second = second_depot!(switch)
      buy!(second, switch.bought, quantity: "20", price: "50", date: @buy_day)
      sell!(second, switch.bought, quantity: "20", price: "50", date: @between)
      sell_bought!(switch, "10")
    end

    table = [
      # The 10 and 4 of the 20 are sold; the 16 left are the buy's.
      {"10 held since December, 14 sold",
       fn switch ->
         hold!(switch, "10")
         sell_bought!(switch, "14")
       end, "10"},
      # 5 of the 20 held are the buy's: 5 / 20 x 10.
      {"15 sold, 15 delivered in after them",
       fn switch ->
         sell_bought!(switch, "15")
         deliver_in!(switch, "15", ~D[2025-02-05])
       end, "2.5"},
      # A day's buys come before its sales: 15 of the 20 held are the buy's.
      {"5 sold on the buy's day, 5 delivered in after them",
       fn switch ->
         sell!(switch.world, switch.bought, quantity: "5", price: "50", date: @buy_day)
         deliver_in!(switch, "5", ~D[2025-02-05])
       end, "7.5"},
      # The 10 left are half the buy's, 5 / 10 x 10, whichever was booked first.
      {"bought in two depots on one day", in_two_depots!, "5"},
      {"bought in two depots on one day, the buy booked again",
       fn switch ->
         in_two_depots!.(switch)
         {:ok, _deleted} = Ledger.delete_transaction(Actor.owner_ui(), switch.buy)
         buy!(switch.world, switch.bought, quantity: "20", price: "50", date: @buy_day)
       end, "5"},
      # The delivery takes the 10 of December, so the 20 left are the buy's.
      {"10 held since December, 10 delivered out",
       fn switch ->
         hold!(switch, "10")
         deliver_out!(switch, "10")
       end, "10"},
      # Sold after the ex-date, the payment a week later: nothing is held.
      {"all 20 sold before the payment", &sell_bought!(&1, "20"), "0"}
    ]

    read =
      for {name, book!, _income} <- table do
        switch = switch!(name)
        book!.(switch)
        ten_paid!(switch)
        span = span(switch.sale, "1m")
        {name, span.status, digits(span.income_apart), digits(span.difference)}
      end

    assert read == for({name, _book!, income} <- table, do: {name, :complete, income, "0"})
  end

  # User story (ADR-0057 §3; ADR-0028 §3):
  # As the operator whose bought security split around a payment,
  # I want the bought shares counted in the basis of the day the payment was
  # earned,
  # so that the buy keeps its part of the shares held, whatever split came
  # before it or after it.
  #
  # Acceptance criteria:
  # - The buy of 20 is half of what is held the day before the payment of 10 on
  #   2025-02-10, so its income is 5, wherever the split stands: one between the
  #   two scales the bought shares, one up to the buy's own day or from the
  #   payment's day on does not.
  test "only a split between the buy and the payment scales the bought shares" do
    # The shares held since December and the day of the 2:1 split; then 20 of
    # 40 held are the buy's, or 40 of 80.
    table = [
      {"before the buy", "10", ~D[2025-01-17]},
      {"on the buy's day", "10", @buy_day},
      {"between the two", "20", ~D[2025-02-03]},
      {"on the payment's day", "20", ~D[2025-02-10]},
      {"after the payment", "20", ~D[2025-02-12]}
    ]

    read =
      for {name, older, split_on} <- table do
        switch = switch!(name)
        hold!(switch, older)
        split!(switch.bought, split_on, {2, 1})
        ten_paid!(switch)
        {name, income_1m(switch.sale)}
      end

    assert read == for({name, _, _} <- table, do: {name, "5"})
  end

  # What the trades read leaves open of the buys of 2025-01-20.
  defp open_of_the_buy(security) do
    Ledger.list_trades_for_security(security.id).open_lots
    |> Enum.filter(&(&1.open_date == @buy_day))
    |> Enum.reduce(Decimal.new(0), &Decimal.add(&1.quantity, &2))
  end

  # User story (ADR-0057 §3, ADR-0011: a delivery moves shares, it buys and
  # sells none):
  # As the operator who moved a bought position to another depot, or had
  # shares of it delivered in,
  # I want the buy's income read off the lot the trades read shows for it,
  # so that a move never costs the switch its income and a buy the trades
  # show as sold never has any.
  #
  # Acceptance criteria:
  # - The 20 bought are moved to a second depot of the portfolio, booked as
  #   one delivery out and one in, or as a security transfer: the lot stays
  #   open with its 20, and the payment of 10 on them is named whole.
  # - A delivery in opens no lot: where 20 delivered in are held beside the
  #   20 bought and 20 are sold, the trades read shows the buy sold, and the
  #   payment on the 20 left is none of its income, whether they came in
  #   before the buy or on its day.
  test "a delivery neither closes nor opens the lot a buy's income is read from" do
    # The name, the bookings, the buy's open shares and its income.
    table = [
      {"moved by a delivery out and one in",
       fn switch ->
         deliver_out!(switch, "20")
         deliver_in!(%{switch | world: second_depot!(switch)}, "20", @between)
       end, {"20", "10"}},
      {"moved by a security transfer",
       fn %{world: world, bought: bought} = switch ->
         security_transfer!(
           world,
           world.depot,
           second_depot!(switch).depot,
           bought,
           "20",
           @between
         )
       end, {"20", "10"}},
      {"20 delivered in before the buy, 20 sold",
       fn switch ->
         deliver_in!(switch, "20", @december)
         sell_bought!(switch, "20")
       end, {"0", "0"}},
      {"20 delivered in on the buy's day, 20 sold",
       fn switch ->
         deliver_in!(switch, "20", @buy_day)
         sell_bought!(switch, "20")
       end, {"0", "0"}}
    ]

    read =
      for {name, book!, _figures} <- table do
        switch = switch!(name)
        book!.(switch)
        ten_paid!(switch)
        {name, {digits(open_of_the_buy(switch.bought)), income_1m(switch.sale)}}
      end

    assert read == for({name, _book!, figures} <- table, do: {name, figures})
  end
end
