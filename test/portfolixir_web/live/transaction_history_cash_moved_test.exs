defmodule PortfolixirWeb.TransactionHistoryCashMovedTest do
  # What the history's amounts and the summary's sums count: the cash each
  # booking moved in its account. Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.StoredRows, only: [store_past_changeset!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      cash!: 2,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 6,
      deposit!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo
  alias PortfolixirWeb.BookingDrawer

  @left_out "#transaction-summary a[data-role='summary-left-out']"

  # User story (#1209):
  # As the operator reading one cash account's history,
  # I want each row's amount to be the cash that row moved in its account,
  # fees and taxes included,
  # so that the amounts add up to what the balance beside them did, whichever
  # route booked the trade.
  #
  # Acceptance criteria:
  # - A buy booked without a gross amount, by the API's route or by the
  #   drawer, reads its costs in its cash; a sale reads its proceeds net of
  #   them; a buy at price 0 reads no minus.
  # - The four trades add up to the balance's fall, 1.167,50.
  # - The summary sums the same figures and says that it sums cash moved.
  test "an amount is the cash the balance moves, and the summary sums the same",
       %{conn: conn} do
    world = base_world()
    share = create_security!(name: "Wrenfield Gardens AG", ticker: "WGA")
    deposit = deposit!(world, "3000", ~D[2026-10-01])

    api_buy =
      buy!(world, share, quantity: "20", price: "48.20", fees: "1", date: ~D[2026-10-02])

    {:ok, view, _html} = live(german(conn), "/transactions")

    view
    |> BookingDrawer.record()
    |> BookingDrawer.save(
      type: "buy",
      date: "2026-10-05",
      securities_account_id: world.depot.id,
      security_id: share.id,
      quantity: "10",
      price: "50",
      fees: "1,00"
    )

    drawer_buy = Repo.get_by!(Transaction, date: ~D[2026-10-05])
    assert [api_buy.gross_amount, drawer_buy.gross_amount] == [nil, nil]

    zero_buy = buy!(world, share, quantity: "1", price: "0", date: ~D[2026-10-06])

    sale =
      sell!(world, share,
        quantity: "5",
        price: "60",
        fees: "1",
        taxes: "0.50",
        date: ~D[2026-10-07]
      )

    page = open_account(conn, world.cash)

    assert amounts(page) == [
             {sale.id, "+298,50 EUR", "1.832,50"},
             {zero_buy.id, "0,00 EUR", "1.534,00"},
             {drawer_buy.id, "-501,00 EUR", "1.534,00"},
             {api_buy.id, "-965,00 EUR", "2.035,00"},
             {deposit.id, "+3.000,00 EUR", "3.000,00"}
           ]

    assert summary(page, "buy") == "Kauf: 3 · 1.466,00 EUR"
    assert summary(page, "sell") == "Verkauf: 1 · 298,50 EUR"
    assert text(page, "[data-role='summary-basis']") =~ "bewegtes Geld je Art"
  end

  # User story (#1209):
  # As the operator reading one cash account's history,
  # I want a sale whose fees exceed its proceeds to read as the money that
  # left the account,
  # so that the amounts still add up to what the balance beside them did.
  #
  # Acceptance criteria:
  # - A worthless holding written off at a fee of 1,00 reads -1,00, in the
  #   table and on the phone row, the balance falls by it, and the sum of the
  #   sales is the same figure.
  # - The summary's basis line says that such a sale lowers the sum, and does
  #   not call the sums unsigned.
  test "a sale whose fees exceed its proceeds reads as money leaving the account",
       %{conn: conn} do
    world = base_world()
    share = create_security!(name: "Wrenfield Gardens AG", ticker: "WGA")
    deposit = deposit!(world, "100", ~D[2026-10-01])
    buy = buy!(world, share, price: "10", date: ~D[2026-10-02])
    write_off = sell!(world, share, price: "0", fees: "1", date: ~D[2026-10-03])

    page = open_account(conn, world.cash)

    assert amounts(page) == [
             {write_off.id, "-1,00 EUR", "89,00"},
             {buy.id, "-10,00 EUR", "90,00"},
             {deposit.id, "+100,00 EUR", "100,00"}
           ]

    assert texts(page, "#transaction-phone-rows [data-role='phone-amount']") ==
             ["-1,00 EUR", "-10,00 EUR", "+100,00 EUR"]

    assert summary(page, "sell") == "Verkauf: 1 · -1,00 EUR"

    basis = text(page, "[data-role='summary-basis']")
    assert basis =~ "je Währung summiert und nicht umgerechnet."
    refute basis =~ "ohne Vorzeichen"

    assert text(page, "[data-role='summary-basis'] details.metric-tooltip [role='tooltip']") =~
             "Jede Art wird in ihrer eigenen Richtung summiert; ein Verkauf, dessen " <>
               "Gebühren und Steuern seinen Erlös übersteigen, mindert die Summe der Verkäufe."
  end

  # User story (#1603; R-048, the parity pin):
  # As the owner who does not read code,
  # I want the amount of a booking that moves no cash held against the
  # booking the agent reads,
  # so that the figure the history computes for it and the stored booking
  # cannot drift apart unnoticed.
  #
  # Acceptance criteria (the registry row
  # `transaction_management_live.ex stored_value/1` in
  # page_figures_have_a_twin_test.exs):
  # - Period: none; one booking's own fields.
  # - An inbound delivery of 4 at 80.255 with no gross amount moves no cash,
  #   so its amount is the stored value: quantity × price of
  #   GET /api/v1/transactions/:id (its gross_amount null), to the printed
  #   cent, bare, without a direction.
  test "a booking that moves no cash reads the booking's quantity × price", %{conn: conn} do
    share = create_security!(name: "Ashgrove Delivery AG", ticker: "AGD")

    delivery =
      delivery!(base_world(), "inbound_delivery", share, "4", ~D[2026-10-03], price: "80.255")

    booking = api_data("/api/v1/transactions/#{delivery.id}")
    assert booking["gross_amount"] == nil
    twin = Decimal.mult(Decimal.new(booking["quantity"]), Decimal.new(booking["price"]))

    {:ok, view, _html} = live(conn, "/transactions")
    page = text(view, "#transaction-list [data-role='amount']")
    assert page == "321.02 EUR"

    figure = page |> String.trim_trailing(" EUR") |> Decimal.new()
    assert Decimal.equal?(figure, Decimal.round(twin, 2))
  end

  # User story (#1577):
  # As the operator reading the page's summary,
  # I want a transfer stored between accounts of two currencies left out of
  # the sums per currency, with a line that says how many were left out and
  # leads to where each is corrected,
  # so that no sum on the history adds two currencies into one figure.
  #
  # Acceptance criteria:
  # - Beside a transfer of 600 EUR in one currency, the stored one of 475
  #   from EUR to CHF is counted but not summed. Without it the line is
  #   absent and the sum is the whole.
  # - The line links to /transactions?dq=cross_currency_transfer, which lists
  #   exactly that transfer under its note.
  test "a stored transfer across two currencies is counted, not summed, and linked",
       %{conn: conn} do
    world = base_world()
    savings = cash!(world.portfolio, "Euro Savings")
    francs = cash!(world.portfolio, "Franken Konto", "CHF")
    cash_transfer!(world, world.cash, savings, "600", ~D[2026-03-03])

    {:ok, view, _html} = live(german(conn), "/transactions")
    assert summary(view, "cash_transfer") == "Umbuchung: 1 · 600,00 EUR"
    refute has_element?(view, "[data-role='summary-left-out']")

    stored = store_transfer!(world, francs, "475")

    {:ok, view, _html} = live(german(conn), "/transactions")
    assert summary(view, "cash_transfer") == "Umbuchung: 2 · 600,00 EUR"
    assert text(view, @left_out) == "1 Umbuchung über zwei Währungen nicht summiert"

    view |> element(@left_out) |> render_click()
    assert_patch(view, "/transactions?dq=cross_currency_transfer")
    assert shown(view) == [stored.id]
    assert has_element?(view, "#transaction-dq-note")
  end

  # User story (Sprint 34's process finding 2):
  # As the operator reading the history changed since a day,
  # I want the "not summed" line's link to keep that cut, and the focus to
  # land on the note that says what the list now shows,
  # so that the count I followed and the bookings it lists agree, and a
  # keyboard or screen-reader user hears where the link took them.
  #
  # Acceptance criteria:
  # - Of two stored transfers across two currencies, the line counts and its
  #   link lists the one changed since the day.
  # - The page moves the focus onto the filter's note, which takes it.
  test "the not-summed link keeps the since cut and puts the focus on the filter's note",
       %{conn: conn} do
    world = base_world()
    francs = cash!(world.portfolio, "Franken Konto", "CHF")
    store_transfer!(world, francs, "475", ~N[2026-01-01 00:00:00])
    changed = store_transfer!(world, francs, "300", ~N[2026-12-04 00:00:00])

    {:ok, view, _html} = live(german(conn), "/transactions?since=2026-06-01")
    assert text(view, @left_out) == "1 Umbuchung über zwei Währungen nicht summiert"

    view |> element(@left_out) |> render_click()
    assert_patch(view, "/transactions?since=2026-06-01&dq=cross_currency_transfer")
    assert shown(view) == [changed.id]

    assert_push_event(view, "focus-into-view", %{id: "transaction-dq-note"})
    assert has_element?(view, "#transaction-dq-note[tabindex='-1']")
  end

  # The history in German, narrowed to one cash account, which shows its
  # balance beside each booking.
  defp open_account(conn, cash) do
    {:ok, view, _html} = live(german(conn), "/transactions")
    view |> element("#tx-chip-account-#{cash.id}") |> render_click()
    document(view)
  end

  # Each row's booking, amount and balance, newest first.
  defp amounts(page) do
    Enum.zip([
      shown(page),
      texts(page, "#transaction-list td[data-role='amount']"),
      texts(page, "#transaction-list td[data-role='running-balance']")
    ])
  end

  defp shown(source) do
    source
    |> document()
    |> Floki.attribute("#transaction-list tbody tr", "data-transaction")
    |> Enum.map(&String.to_integer/1)
  end

  defp summary(source, type),
    do: text(source, "#transaction-summary .summary-type[data-type='#{type}']")

  # A transfer from the world's EUR account to `francs`, as it was stored
  # before the ledger refused it.
  defp store_transfer!(world, francs, amount, changed_at \\ nil) do
    store_past_changeset!(%Transaction{
      portfolio_id: world.portfolio.id,
      type: "cash_transfer",
      date: ~D[2026-03-04],
      cash_account_id: world.cash.id,
      counter_cash_account_id: francs.id,
      gross_amount: Decimal.new(amount),
      currency_code: "CHF",
      inserted_at: changed_at,
      updated_at: changed_at
    })
  end
end
