defmodule PortfolixirWeb.CrossCurrencyLabelsTest do
  # Each money figure of a booking across two currencies names its own: the
  # cash, fees and taxes are in the cash account's, the price and quantity ×
  # price in the booking's (ADR-0015, amendment of 2026-10-07). Every name,
  # figure and date is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      book!: 3,
      book_cash!: 5,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deposit!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias PortfolixirWeb.BookingDrawer

  # A USD security in a portfolio whose account is in EUR.
  setup do
    %{
      world: base_world(),
      arbolia: create_security!(name: "Arbolia Inc.", ticker: "ARBL", currency: "USD")
    }
  end

  # User story (#1213, #1148):
  # As the operator reading the bookings of a USD security bought through a
  # EUR account,
  # I want the fees, the taxes and the gross of a booking across currencies
  # to name theirs, and a booking in one currency to stay as it is,
  # so that I do not read euro fees and a dollar gross as both dollars beside
  # a price labelled USD.
  #
  # Acceptance criteria:
  # - Fees and taxes name the account's currency, the gross the booking's; a
  #   dividend's gross, the cash credited plus the tax withheld (#1331), the
  #   account's.
  # - A booking in its account's currency names none but its price's.
  # - A figure that is not there is a dash without a currency.
  test "a booking across currencies names each figure's, one in one currency none",
       %{conn: conn, world: world, arbolia: arbolia} do
    across =
      cross_trade!(world, arbolia,
        quantity: "10",
        price: "100",
        settled: "800.00",
        fees: "5.00",
        taxes: "1.00",
        gross: "806.00",
        date: ~D[2026-08-12]
      )

    in_one = buy!(world, arbolia, quantity: "2", price: "80", fees: "1.50")

    dividend = dividend!(world, arbolia)

    # Fees and taxes always hold a figure, so the price and the gross are the
    # two a booking can lack.
    delivery =
      book!(world, "inbound_delivery", %{
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: arbolia.id,
        date: ~D[2026-08-15],
        quantity: "3",
        settlement_fx_rate: "0.8",
        currency_code: "USD"
      })

    {:ok, view, _html} = live(german(conn), "/securities/#{arbolia.id}?tab=transactions")

    for {row, booking, figures} <- [
          {"a buy across currencies", across,
           ["100,00 USD", "5,00 EUR", "1,00 EUR", "1.000,00 USD"]},
          {"a buy in the account's currency", in_one, ["80,00 EUR", "1,50", "0,00", "160,00"]},
          {"a dividend credited in euros", dividend, ["—", "0,00 EUR", "12,00 EUR", "92,00 EUR"]},
          {"a delivery without a price", delivery, ["—", "0,00 EUR", "0,00 EUR", "—"]}
        ] do
      cells =
        for role <- ~w(price fees taxes gross),
            do: text(view, "tr[data-tx-id='#{booking.id}'] td[data-role='#{role}']")

      assert cells == figures, row
    end
  end

  # User story (#1213):
  # As the operator reading a security's closed trades,
  # I want the result to name the trade's currency,
  # so that two trades of one security in two currencies cannot be read in
  # one.
  #
  # Acceptance criteria:
  # - Of the USD security, the trade through a USD account reads its result in
  #   USD, the one booked in euros in EUR; the average prices stay bare.
  test "a closed trade's result names the trade's currency",
       %{conn: conn, world: world, arbolia: arbolia} do
    names = [cash_name: "US Broker", depot_name: "Depot USD"]
    dollars = add_depot(world.portfolio, [currency: "USD"] ++ names)
    dollars = Map.put(dollars, :portfolio, world.portfolio)

    for {world, currency, bought, sold} <- [
          {dollars, "USD", ~D[2026-02-02], ~D[2026-08-14]},
          {world, "EUR", ~D[2026-01-02], ~D[2026-07-14]}
        ] do
      lot = [quantity: "10", currency: currency]
      buy!(world, arbolia, [price: "100", date: bought] ++ lot)
      sell!(world, arbolia, [price: "120", date: sold] ++ lot)
    end

    {:ok, view, _html} = live(german(conn), "/securities/#{arbolia.id}?tab=trades")

    # Eröffnet · Geschlossen · Stückzahl · Ø Kauf · Ø Verkauf · Tage · p. a. · G/V · %
    row = "#detail-closed-trades-table tbody tr"
    assert texts(view, row <> " td:nth-child(8)") == ["+200,00 EUR", "+200,00 USD"]
    assert texts(view, row <> " td:nth-child(4)") == ["100,00", "100,00"]
    assert texts(view, row <> " td:nth-child(5)") == ["120,00", "120,00"]
  end

  # User story (#1213):
  # As the operator opening a dividend of a USD security that was credited in
  # euros,
  # I want the drawer to label its amount and its taxes with the account's
  # currency, as the history row does,
  # so that "80,00" does not read as dollars.
  #
  # Acceptance criteria:
  # - The notes-only drawer of a dividend across currencies and the form of
  #   a deposit both name the account's.
  test "the drawer labels a cash booking's figures with the account's currency",
       %{conn: conn, world: world, arbolia: arbolia} do
    dividend = dividend!(world, arbolia)
    deposit = deposit!(world, "5000", ~D[2026-08-01])
    {:ok, view, _html} = live(german(conn), "/transactions")

    BookingDrawer.edit(view, dividend)
    facts = text(view, "#booking-facts")
    assert facts =~ "Betrag (EUR)"
    assert facts =~ "Steuern (EUR)"
    refute facts =~ "USD"
    assert has_element?(view, "#booking-facts input[name='note[gross_amount]'][value='80,00']")
    assert has_element?(view, "#booking-facts input[name='note[taxes]'][value='12,00']")

    BookingDrawer.edit(view, deposit)
    assert text(view, "#transaction-form") =~ "Betrag (EUR)"
  end

  # 92.00 euros of dividend on the USD security, 80.00 of them credited.
  defp dividend!(world, security) do
    book_cash!(world, "dividend", "80.00", ~D[2026-08-20],
      security_id: security.id,
      taxes: "12.00",
      settlement_fx_rate: "0.8",
      currency_code: "USD"
    )
  end
end
