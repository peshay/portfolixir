defmodule PortfolixirWeb.SecuritiesTransactionsTabTest do
  # The Transactions tab of a security: a row per booking that names it. A
  # row whose account settles in another currency is
  # cross_currency_labels_test.exs. Every name and figure is invented.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.MergeWorlds, only: [import_row!: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, book!: 3, book_cash!: 5, buy!: 3, create_security!: 1, split!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 2, texts: 2]

  alias Portfolixir.Portfolios.Income

  @panel "#detail-tab-panel-transactions"

  defp transactions(conn, security),
    do: open(conn, "/securities/#{security.id}?tab=transactions")

  # User story (ADR-0024; E17 closing-act review, finding 7):
  # As a local portfolio maintainer,
  # I want every booking that touched a security on its Transactions tab, the
  # newest first,
  # so that I can audit its buys, sells and corporate actions without
  # scanning every depot.
  #
  # Acceptance criteria:
  # - A row states date, kind, quantity, price with its currency, fees,
  #   taxes, gross, depot and note; a figure the booking does not have is a
  #   dash, without a currency.
  # - A split's quantity is its ratio, "10:1"; it has no money figure at all.
  # - The internal portfolio is no column.
  test "the bookings stand newest first, each figure in its cell", %{conn: conn} do
    world = base_world(name: "Harbour Books", cash_currency: "USD", depot_name: "Main Depot")
    arbolia = create_security!(name: "Arbolia Inc.", ticker: "ARBL", currency: "USD")

    trade = %{
      securities_account_id: world.depot.id,
      cash_account_id: world.cash.id,
      security_id: arbolia.id,
      currency_code: "USD"
    }

    book!(
      world,
      "buy",
      Map.merge(trade, %{
        date: ~D[2026-01-10],
        quantity: "5",
        price: "150.00",
        fees: "1.50",
        notes: "Initial entry"
      })
    )

    split!(arbolia, ~D[2026-02-02], {10, 1})

    book_cash!(world, "dividend", "12.34", ~D[2026-03-15],
      security_id: arbolia.id,
      currency_code: "USD",
      notes: "Quarterly dividend"
    )

    book!(
      world,
      "sell",
      Map.merge(trade, %{
        date: ~D[2026-04-22],
        quantity: "20",
        price: "18.00",
        fees: "1.20",
        taxes: "0.50"
      })
    )

    view = transactions(conn, arbolia)

    assert texts(view, @panel <> " thead th") ==
             ["Date", "Type", "Quantity", "Price", "Fees", "Taxes", "Gross", "Depot", "Notes"]

    rows =
      for row <- view |> document() |> Floki.find(@panel <> " tbody tr"), do: texts(row, "td")

    assert rows == [
             ["2026-04-22", "Sell", "20.0000", "18.00 USD", "1.20", "0.50", "360.00"] ++
               ["Main Depot", ""],
             ["2026-03-15", "Dividend", "—", "—", "0.00", "0.00", "12.34"] ++
               ["—", "Quarterly dividend"],
             ["2026-02-02", "Split", "10:1", "—", "—", "—", "—", "—", ""],
             ["2026-01-10", "Buy", "5.0000", "150.00 USD", "1.50", "0.00", "750.00"] ++
               ["Main Depot", "Initial entry"]
           ]
  end

  # User story (#1331, #1309; Sprint 40 P3, #1603; R-048, the parity pin):
  # As a local portfolio maintainer,
  # I want a booking's gross on the security's Transactions tab to be the
  # gross every other reader states,
  # so that one booking has one gross figure on every screen and for the
  # agent.
  #
  # Acceptance criteria (the registry row `securities_live.ex tx_gross/1` in
  # page_figures_have_a_twin_test.exs):
  # - Period: none; one booking's own fields.
  # - A dividend and a bond's coupon read what Income reads: the cash credited
  #   plus the tax withheld.
  # - A trade reads quantity × price of GET /api/v1/transactions/:id, to the
  #   printed cent, its fees left out: also one an import wrote, whose stored
  #   gross_amount is the cash moved, fees included. (The security merge
  #   preview prints that stored amount, securities_merge_live_test.exs.)
  test "a booking's gross is Income's, or the API's quantity × price", %{conn: conn} do
    world = base_world(name: "Gross Books")
    wrenfield = create_security!(name: "Wrenfield Example AG", ticker: "WRG")

    imported =
      import_row!(%{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: wrenfield.id,
        type: "buy",
        date: ~D[2026-02-03],
        quantity: "10",
        price: "150.37",
        fees: "2.50",
        gross_amount: "1506.20",
        currency_code: "EUR"
      })

    entered =
      buy!(world, wrenfield, quantity: "3.5", price: "99.99", fees: "1.00", date: ~D[2026-02-10])

    paid = fn type, cash, tax, date ->
      book_cash!(world, type, cash, date, security_id: wrenfield.id, taxes: tax)
    end

    dividend = paid.("dividend", "7.50", "1.98", ~D[2026-03-12])
    coupon = paid.("interest", "10.00", "2.50", ~D[2026-04-01])

    view = transactions(conn, wrenfield)

    for {row, booking, shown, twin} <- [
          {"a dividend", dividend, "9.48", Income.gross_of(dividend)},
          {"a coupon", coupon, "12.50", Income.gross_of(coupon)},
          {"a buy as imported", imported, "1,503.70", quantity_times_price(imported)},
          {"a buy as entered", entered, "349.97", quantity_times_price(entered)}
        ] do
      gross = text(view, ~s(#{@panel} tr[data-tx-id="#{booking.id}"] td[data-role="gross"]))
      assert gross == shown, row

      figure = gross |> String.replace(",", "") |> Decimal.new()
      assert Decimal.equal?(figure, Decimal.round(twin, 2)), "#{row}: its twin says #{twin}"
    end

    assert Decimal.equal?(imported.gross_amount, "1506.20")
  end

  defp quantity_times_price(booking) do
    %{"quantity" => quantity, "price" => price} = api_data("/api/v1/transactions/#{booking.id}")
    Decimal.mult(quantity, price)
  end
end
