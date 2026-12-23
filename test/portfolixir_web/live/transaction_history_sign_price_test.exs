defmodule PortfolixirWeb.TransactionHistorySignPriceTest do
  # How the history writes a booking's figures: the sign of an amount, the
  # currency of a price, the separators of the page's language. Which cash an
  # amount counts is transaction_history_cash_moved_test, the digits of a
  # price transaction_management_live_test. Every name and figure is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      cross_trade!: 3,
      delivery!: 6,
      deposit!: 3,
      sell!: 3,
      split!: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger

  # User story (#1147):
  # As the operator reading my transaction history,
  # I want every inflow to carry an explicit "+" beside the outflows' "-",
  # with no colour,
  # so that a tax refund and a fee do not differ by one hyphen, the direction
  # reads in text and to a screen reader alike, and no buy reads as a loss.
  #
  # Acceptance criteria:
  # - A flow carries its sign; a zero, a set balance (a level) and a delivery
  #   (it moves no cash) carry none. A transfer reads from its sender.
  # - The table and the phone row read the same figure, and neither is
  #   coloured as a gain or a loss.
  test "every flow carries its sign, a level and a zero none", %{conn: conn} do
    world = base_world()
    savings = add_depot(world.portfolio, cash_name: "Tagesgeld", depot_name: "Depot 2").cash
    rail = create_security!(name: "Larkspur Rail AG", ticker: "LRA")

    {:ok, level} =
      Ledger.set_cash_balance(Actor.owner_ui(), savings, %{date: ~D[2026-09-30], amount: "3250"})

    buy = fn quantity, price, fees, date ->
      buy!(world, rail, quantity: quantity, price: price, fees: fees, date: date)
    end

    rows = [
      {"a deposit", deposit!(world, "1500", ~D[2026-10-01]), "+1.500,00 EUR"},
      {"a transfer", cash_transfer!(world, world.cash, savings, "200", ~D[2026-10-01]),
       "-200,00 EUR"},
      {"a buy with its fee", buy.("20", "48.20", "0.90", ~D[2026-10-02]), "-964,90 EUR"},
      {"a sale net of its fee",
       sell!(world, rail, quantity: "10", price: "41.25", fees: "9.90", date: ~D[2026-10-03]),
       "+402,60 EUR"},
      {"a fee", book_cash!(world, "fee", "4.90", ~D[2026-10-05]), "-4,90 EUR"},
      {"a dividend", book_cash!(world, "dividend", "12.50", ~D[2026-10-06], security_id: rail.id),
       "+12,50 EUR"},
      {"a tax refund", book_cash!(world, "tax_refund", "12.40", ~D[2026-10-08]), "+12,40 EUR"},
      {"a buy at zero", buy.("12", "0", "0", ~D[2026-10-07]), "0,00 EUR"},
      {"a set balance", level, "3.250,00 EUR"},
      {"a delivery",
       delivery!(world, "outbound_delivery", rail, "2", ~D[2026-10-08], price: "41"), "82,00 EUR"}
    ]

    {:ok, view, _html} = live(german(conn), "/transactions")
    page = document(view)

    for {row, booking, figure} <- rows do
      amount = cell(booking, "amount")
      assert text(page, amount) == figure, row
      assert classes(page, amount) == ["num"], row
      assert text(page, phone(booking, "phone-amount")) == figure, row
      assert classes(page, phone(booking, "phone-amount")) == ["phone-row__figure"], row
    end

    for coloured <- ~w(.is-positive .is-negative .is-flat) do
      assert texts(page, "[data-role='amount'] #{coloured}") == []
      assert texts(page, "[data-role='phone-amount'] #{coloured}") == []
    end
  end

  # User story (#1148):
  # As the operator reading a USD security bought through a EUR account,
  # I want the price to name its own currency beside the amount's,
  # so that "100,00" beside "-806,00 EUR" does not read as euros, and a price
  # an import booked in the account's currency says EUR without my comparing
  # figures.
  #
  # Acceptance criteria:
  # - The price carries the booking's currency as the value's suffix, in the
  #   table and in the phone row's size.
  # - A dividend and a split have no price: the dash carries no currency.
  test "a price names its own currency, a dash none", %{conn: conn} do
    world = base_world()
    names = [cash_name: "USD-Konto", depot_name: "Depot USD"]
    dollars = add_depot(world.portfolio, [cash_currency: "USD"] ++ names)
    dollars = Map.put(dollars, :portfolio, world.portfolio)
    arbolia = create_security!(name: "Arbolia Inc.", ticker: "ARBL", currency: "USD")
    gardens = create_security!(name: "Wrenfield Gardens AG", ticker: "WGA")

    across =
      cross_trade!(world, arbolia,
        quantity: "8",
        price: "100",
        settled: "800.00",
        fees: "6.00",
        gross: "806.00",
        date: ~D[2026-10-08]
      )

    in_dollars = [quantity: "10", price: "61.40", date: ~D[2026-10-01], currency: "USD"]
    sale = sell!(dollars, arbolia, in_dollars)
    imported = buy!(world, arbolia, quantity: "5", price: "88.10", date: ~D[2026-10-03])
    in_euros = buy!(world, gardens, quantity: "20", price: "48.20", date: ~D[2026-10-06])
    dividend = book_cash!(world, "dividend", "80", ~D[2026-10-05], security_id: arbolia.id)
    [split] = split!(gardens, ~D[2026-10-09], {2, 1})

    {:ok, view, _html} = live(german(conn), "/transactions")
    page = document(view)

    for {row, booking, price, suffix, size} <- [
          {"a USD price paid in euros", across, "100,00 USD", ["USD"], ["8 × 100,00 USD"]},
          {"the same security priced in euros", imported, "88,10 EUR", ["EUR"],
           ["5 × 88,10 EUR"]},
          {"a EUR security", in_euros, "48,20 EUR", ["EUR"], ["20 × 48,20 EUR"]},
          {"a USD price paid in dollars", sale, "61,40 USD", ["USD"], ["10 × 61,40 USD"]},
          {"a dividend", dividend, "—", [], []},
          {"a split", split, "—", [], ["2:1"]}
        ] do
      assert text(page, cell(booking, "price")) == price, row
      assert texts(page, cell(booking, "price") <> " small.value-suffix") == suffix, row
      assert texts(page, phone(booking, "phone-size")) == size, row
    end

    assert text(page, cell(across, "amount")) == "-806,00 EUR"
  end

  # User story (#786, #1147):
  # As a local portfolio maintainer reading the transactions history,
  # I want every number in my language's spelling, the direction of a flow
  # with it,
  # so that a price, a small quantity and an amount in the thousands read as
  # I write them.
  #
  # Acceptance criteria:
  # - Quantity, price and amount take the page's separators; the amount's
  #   currency is its suffix. A figure the booking lacks is a dash, a missing
  #   quantity an empty cell.
  test "the figures take the separators of the page's language", %{conn: conn} do
    world = base_world()
    share = create_security!(name: "Share Co", ticker: "SHR")
    coin = create_security!(name: "Coin", ticker: "CN")
    bought = buy!(world, share, quantity: "30", price: "42.1", date: ~D[2026-02-10])
    small = buy!(world, coin, quantity: "0.05", price: "60000", date: ~D[2026-02-11])
    paid = book_cash!(world, "dividend", "1050", ~D[2026-02-20], security_id: share.id)

    for {locale, conn, heads, rows} <- [
          {"de", german(conn), ["Stückzahl", "Preis", "Betrag"],
           [
             {bought, ["30", "42,10 EUR", "-1.263,00 EUR"]},
             {small, ["0,05", "60.000,00 EUR", "-3.000,00 EUR"]},
             {paid, ["", "—", "+1.050,00 EUR"]}
           ]},
          {"en", conn, ["Quantity", "Price", "Amount"],
           [
             {bought, ["30", "42.10 EUR", "-1,263.00 EUR"]},
             {small, ["0.05", "60,000.00 EUR", "-3,000.00 EUR"]},
             {paid, ["", "—", "+1,050.00 EUR"]}
           ]}
        ] do
      {:ok, view, _html} = live(conn, "/transactions")
      page = document(view)
      assert page |> texts("#transaction-list thead th") |> Enum.slice(4..6) == heads

      for {booking, figures} <- rows do
        row = "#transaction-list tr[data-transaction='#{booking.id}'] td.num"
        assert texts(page, row) == figures, "#{locale}, #{booking.type}"
      end
    end
  end

  defp cell(booking, role),
    do: "#transaction-list tr[data-transaction='#{booking.id}'] td[data-role='#{role}']"

  defp phone(booking, role),
    do: "#transaction-phone-rows li[data-transaction='#{booking.id}'] [data-role='#{role}']"
end
