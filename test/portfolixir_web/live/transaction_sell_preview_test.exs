defmodule PortfolixirWeb.TransactionSellPreviewTest do
  # The preview under the trade form of a sale (#620): the lots it closes, its
  # gross gain and the price it is priced at. What a stored sale's closed
  # trade says is the ledger's trades read, which every preview of a stored
  # sale is held to. Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book!: 3,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      put_quote!: 3,
      put_rate!: 3,
      sell!: 3,
      split!: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, text: 2, texts: 2]

  alias Portfolixir.Ledger
  alias Portfolixir.Repo
  alias PortfolixirWeb.ExcludedSales
  alias PortfolixirWeb.Format

  @preview "#booking-drawer #sell-lot-preview"
  @total "#sell-lot-preview [data-role='preview-total']"
  @hint "#sell-lot-preview [data-role='preview-price-hint']"

  setup do
    world = base_world(name: "Sell Form", cash_name: "SF Cash", depot_name: "SF Depot")

    %{
      world: world,
      security: create_security!(name: "SF Equity"),
      dollar_security: create_security!(name: "SF US Equity", currency: "USD")
    }
  end

  # User story (#620):
  # As a local portfolio maintainer entering a sell on the transaction form,
  # I want to see which FIFO purchase tranches the sale would consume and
  # the resulting gross gain, right where the sale is decided,
  # so that I can judge the sale before booking it.
  #
  # Acceptance criteria:
  # - Under the form, each lot shows what the sale takes from it and what
  #   that gains, and the total shows the sum.
  # - The figure is called a gross gain, says what it leaves out, and is
  #   never a tax figure (ADR-0031 correction 1).
  # - A gain of a fraction of a cent reads zero, without a sign or a colour
  #   (#1149).
  # - A buy has no preview.
  test "a sell being entered shows the lots it closes and its gross gain",
       %{conn: conn, world: world, security: security} do
    buy!(world, security, booking(~D[2026-01-02], "10", "100"))
    buy!(world, security, booking(~D[2026-02-02], "10", "120"))

    {:ok, view, _html} = live(conn, "/transactions")
    enter(view, world, security, %{"quantity" => "15", "price" => "150"})

    assert lot_rows(view) == [
             ["2026-01-02", "10", "100.00 EUR", "+500.00 EUR"],
             ["2026-02-02", "5", "120.00 EUR", "+150.00 EUR"]
           ]

    assert text(view, @total) == "+650.00 EUR"
    assert classes(view, @total) == ["is-positive"]
    refute has_element?(view, @hint)

    preview = text(view, @preview)
    assert preview =~ "Gross gain if the sale executes at the given price"
    assert preview =~ "before fees"
    refute preview =~ ~r/tax/i

    enter(view, world, security, %{"quantity" => "1", "price" => "100.004"})
    assert text(view, @total) == "0.00 EUR"
    refute Enum.any?(classes(view, @total), &(&1 in ["is-positive", "is-negative"]))

    enter(view, world, security, %{"type" => "buy", "quantity" => "1", "price" => "110"})
    assert has_element?(view, "#booking-drawer #transaction-form")
    refute has_element?(view, "#sell-lot-preview")
  end

  # User story (#1337):
  # As a German-speaking operator entering a sell,
  # I want the preview's dates, prices and quantities in the history's
  # format, and to type a quantity with its comma,
  # so that one booking reads the same on both surfaces of the page.
  #
  # Acceptance criteria:
  # - A date reads "02.01.2026", a price "24,00 EUR", as the history's cell of
  #   the same buy does, a fractional quantity "2,5".
  # - What the lots do not cover is named in the same format.
  test "the German preview reads like the history beside it",
       %{conn: conn, world: world, security: security} do
    buy!(world, security, booking(~D[2026-01-02], "5", "24"))
    buy!(world, security, booking(~D[2026-02-02], "5", "26.4"))

    {:ok, view, _html} = live(conn, "/transactions?locale=de")

    enter(view, world, security, %{"quantity" => "7,5", "price" => "30"})
    lots = lot_rows(view)

    assert lots == [
             ["02.01.2026", "5", "24,00 EUR", "+30,00 EUR"],
             ["02.02.2026", "2,5", "26,40 EUR", "+9,00 EUR"]
           ]

    refute has_element?(view, "[data-role='sell-shortfall']")

    history =
      Enum.zip(history_cells(view, "td.cell-date"), history_cells(view, "[data-role='price']"))

    assert Enum.sort(history) == for([date, _quantity, price, _gain] <- lots, do: {date, price})
    refute text(view, @preview) =~ ~r/steuer/i

    enter(view, world, security, %{"quantity" => "12,5", "price" => "30"})

    assert text(view, "[data-role='sell-shortfall']") ==
             "2,5 der eingegebenen Menge ist nicht durch offene Lots gedeckt."
  end

  # Acceptance criteria (Sprint 22 R10):
  # - The lot table fits the drawer: it no longer sizes to its max-content,
  #   its headings wrap, and a figure keeps its currency on its line, so the
  #   gross gain is not cut off at the drawer's width.
  test "the lot table fits the drawer instead of cutting off the gross gain" do
    css = File.read!("priv/static/app.css")

    assert css =~
             ~r/\.data-table-wrapper > #sell-lot-preview-table\s*\{[^}]*min-width:\s*min-content/

    assert css =~ ~r/\n#sell-lot-preview-table th\s*\{[^}]*white-space:\s*normal/
    assert css =~ ~r/\n#sell-lot-preview-table td\s*\{[^}]*white-space:\s*nowrap/
  end

  # User story (#1369; ADR-0010; ADR-0028, a sale dated before a split):
  # As a maintainer entering a sell with no price typed yet,
  # I want the preview priced at the price the holdings count at, and to be
  # told which price that is, of which day, and when it is in the shares of
  # the sale's day,
  # so that the gross gain is the figure the holdings imply, and I do not
  # look for a price the history and the quotes never had.
  #
  # Acceptance criteria:
  # - A stored quote prices the sale; without one the last own trade does,
  #   with its day.
  # - Dated before a split booked since, the sale is priced in the shares of
  #   its day, and the line says so.
  test "a sell without a price names the price it is priced at",
       %{conn: conn, world: world, security: traded} do
    buy!(world, traded, booking(~D[2025-02-12], "15", "18"))
    buy!(world, traded, booking(~D[2025-03-14], "5", "19.20"))

    quoted = create_security!(name: "SF Quoted")
    buy!(world, quoted, booking(~D[2025-01-05], "10", "100"))
    put_quote!(quoted, ~D[2025-06-30], "130")

    # Two shares for one on 1 March, then a buy at 55; the second one has a
    # quote of the day after it, too.
    [split, split_quoted] =
      for name <- ["SF Split", "SF Split Quoted"] do
        security = create_security!(name: name)
        buy!(world, security, booking(~D[2026-01-02], "10", "100"))
        split!(security, ~D[2026-03-01], {2, 1})
        buy!(world, security, booking(~D[2026-03-05], "1", "55"))
        security
      end

    put_quote!(split_quoted, ~D[2026-03-06], "56")

    {:ok, view, _html} = live(conn, "/transactions")
    {:ok, german_view, _html} = live(conn, "/transactions?locale=de")

    for {security, quantity, date, total, english, german} <- [
          {traded, "5", "2026-06-01", "+6.00 EUR",
           "Priced at the last own trade price: 19.20 (2025-03-14).",
           "Bepreist zum letzten eigenen Handelspreis: 19,20 (14.03.2025)."},
          {quoted, "4", "2026-06-01", "+120.00 EUR", "Priced at the latest stored price: 130.00.",
           "Bepreist zum zuletzt gespeicherten Preis: 130,00."},
          {split, "10", "2026-02-28", "+100.00 EUR",
           "Priced at the last own trade price, in the shares of the sale's day: 110.00 (2026-03-05).",
           "Bepreist zum letzten eigenen Handelspreis, in den Stücken des Verkaufstags: 110,00 (05.03.2026)."},
          {split, "10", "2026-03-06", "+50.00 EUR",
           "Priced at the last own trade price: 55.00 (2026-03-05).",
           "Bepreist zum letzten eigenen Handelspreis: 55,00 (05.03.2026)."},
          {split_quoted, "10", "2026-02-28", "+120.00 EUR",
           "Priced at the latest stored price, in the shares of the sale's day: 112.00.",
           "Bepreist zum zuletzt gespeicherten Preis, in den Stücken des Verkaufstags: 112,00."},
          {split_quoted, "10", "2026-03-06", "+60.00 EUR",
           "Priced at the latest stored price: 56.00.",
           "Bepreist zum zuletzt gespeicherten Preis: 56,00."}
        ] do
      row = "#{security.name} sold on #{date}"
      sale = %{"quantity" => quantity, "date" => date}

      enter(view, world, security, sale)
      assert text(view, @hint) == english, row
      assert text(view, @total) == total, row

      enter(german_view, world, security, sale)
      assert text(german_view, @hint) == german, row
    end
  end

  # User story (#1369, honesty over availability):
  # As a maintainer entering a sale of a dollar security bought in euros,
  # I want a dash that says what is missing where no stored rate turns those
  # euros into dollars,
  # so that no gain is stated that rests on a price or a cost there is none
  # of.
  #
  # Acceptance criteria:
  # - Without a price of its own, a last trade in euros prices nothing: no
  #   line above the lots names a price.
  # - With one, a lot booked in euros alone has no cost in dollars.
  test "a gain no stored rate can state is a dash that says why",
       %{conn: conn, world: world, dollar_security: unpriced} do
    in_dollars = booking(~D[2026-01-05], "10", "100")
    cross_trade!(world, unpriced, in_dollars ++ [settled: "800", gross: "800"])
    import_trade!(world, unpriced, "buy", ~D[2026-02-05], "80", nil)

    without_cost = create_security!(name: "SF Bare Import", currency: "USD")
    import_trade!(world, without_cost, "buy", ~D[2026-01-05], "80", nil)

    {:ok, view, _html} = live(conn, "/transactions")

    for {security, price, cost, reason} <- [
          {unpriced, "", "100.00 USD", "No price is available for this security."},
          {without_cost, "110", "—",
           "No security-currency cost is derivable from the recorded booking (no settlement " <>
             "legs, no stored rate at the booking date)."}
        ] do
      sale = %{"quantity" => "10", "price" => price, "date" => "2026-03-05"}
      enter(view, world, security, sale)

      assert lot_rows(view) == [["2026-01-05", "10", cost, "—", "—", "—", "—"]], security.name
      assert text(view, @total) == "—", security.name
      assert has_element?(view, ~s(#sell-lot-preview-table td[title="#{reason}"]), "—"), reason
      refute has_element?(view, @hint)
    end
  end

  # User story (#620):
  # As a maintainer entering a forgotten sell after a later one is stored,
  # I want the preview matched on the sell's own date,
  # so that it names the lots the booked sale closes, not those the later
  # sell left.
  #
  # Acceptance criteria:
  # - Dated before the stored sell, the new one shows the first lot; the
  #   closed trade has that lot and that gain once it is booked.
  # - Dated before the first buy, it shows no lot and the whole quantity as
  #   not covered.
  # - A date not typed yet reads as today; a date that is none shows no
  #   preview, as a quantity that is none does.
  test "a sell entered with an earlier date previews the lots open on that date",
       %{conn: conn, world: world, security: security} do
    buy!(world, security, booking(~D[2026-01-05], "5", "40"))
    buy!(world, security, booking(~D[2026-02-05], "5", "60"))
    sell!(world, security, booking(~D[2026-04-05], "5", "70"))

    {:ok, view, _html} = live(conn, "/transactions")
    sale = %{"quantity" => "5", "price" => "55"}

    enter(view, world, security, Map.put(sale, "date", "2026-01-04"))

    assert shown_preview(view) == %{
             lots: [],
             total: nil,
             shortfall: "5 of the entered quantity is not covered by open lots."
           }

    enter(view, world, security, Map.put(sale, "date", ""))
    assert %{lots: [{"2026-02-05", "5", "-25.00 EUR"}]} = shown_preview(view)

    enter(view, world, security, Map.put(sale, "date", "2026-03"))
    refute has_element?(view, "#sell-lot-preview")

    enter(view, world, security, Map.put(sale, "date", "2026-03-05"))

    assert shown_preview(view) == %{
             lots: [{"2026-01-05", "5", "+75.00 EUR"}],
             total: "+75.00 EUR",
             shortfall: nil
           }

    view |> form("#transaction-form") |> render_submit()

    assert closed_trade(security, ~D[2026-03-05]) == %{
             lots: [{"2026-01-05", "5"}],
             total: "+75.00 EUR"
           }
  end

  # User story (#620, #809):
  # As a maintainer correcting a stored sell in the drawer,
  # I want the preview to show the lots and the gain its closed trade has once
  # I save,
  # so that I correct a booking on the figures the correction leads to.
  #
  # Acceptance criteria:
  # - The booking under correction is no part of its own match: its lots count
  #   as open, no shortfall is named that the save does not leave, and a
  #   security sold off completely still shows its lots.
  # - The sale is matched at its place in the ledger's order: a sell booked
  #   after it takes the lots it leaves; moved behind another sell, it shows
  #   the lots that sell leaves.
  # - Every preview equals the closed trade the trades read serves after the
  #   save (no fees and no taxes here, so its result is the gross gain).
  test "a stored sell's preview is the trade its save leaves", %{conn: conn, world: world} do
    first = {~D[2026-01-05], "5", "40"}
    second = {~D[2026-02-05], "5", "60"}
    sale = {~D[2026-03-05], "5", "50"}
    later = {~D[2026-04-05], "5", "70"}

    for {row, buys, sale, later_sells, changes, lot} <- [
          {"another lot still open", [first, second], sale, [], %{"price" => "55"},
           {"2026-01-05", "5", "+75.00 EUR"}},
          {"raised within its lot", [{~D[2026-01-05], "10", "40"}], {~D[2026-03-05], "6", "50"},
           [], %{"quantity" => "7"}, {"2026-01-05", "7", "+70.00 EUR"}},
          {"everything held sold", [first], sale, [], %{"price" => "55"},
           {"2026-01-05", "5", "+75.00 EUR"}},
          {"a later sell stored", [first, second], sale, [later], %{"price" => "55"},
           {"2026-01-05", "5", "+75.00 EUR"}},
          {"moved behind another sell", [first, second], sale, [later], %{"date" => "2026-05-05"},
           {"2026-02-05", "5", "-50.00 EUR"}}
        ] do
      security = create_security!(name: "SF " <> row)

      for {date, quantity, price} <- buys,
          do: buy!(world, security, booking(date, quantity, price))

      [sell | _later] =
        for {date, quantity, price} <- [sale | later_sells],
            do: sell!(world, security, booking(date, quantity, price))

      {:ok, view, _html} = live(conn, "/transactions")
      drawer = correct(view, sell, changes)

      {date, quantity, gain} = lot
      assert shown_preview(view) == %{lots: [lot], total: gain, shortfall: nil}, row

      render_submit(drawer)

      assert closed_trade(security, Repo.reload!(sell).date) ==
               %{lots: [{date, quantity}], total: gain},
             row
    end
  end

  # Acceptance criteria (#620): two sells of one day keep their order, each
  # with the lot it closed.
  test "a stored sell keeps its place among the sells of its day",
       %{conn: conn, world: world, security: security} do
    buy!(world, security, booking(~D[2026-01-05], "5", "40"))
    buy!(world, security, booking(~D[2026-02-05], "5", "60"))
    first = sell!(world, security, booking(~D[2026-03-05], "5", "50"))
    second = sell!(world, security, booking(~D[2026-03-05], "5", "50"))

    {:ok, view, _html} = live(conn, "/transactions")

    for {sell, lot} <- [
          {first, {"2026-01-05", "5", "+75.00 EUR"}},
          {second, {"2026-02-05", "5", "-25.00 EUR"}}
        ] do
      correct(view, sell, %{"price" => "55"})
      assert %{lots: [^lot], shortfall: nil} = shown_preview(view)
    end
  end

  # User story (#569, #620; ADR-0033; ADR-0015: a trade's rate is the one it
  # settled at):
  # As a maintainer selling a dollar security from a euro account,
  # I want its gain split into the price's and the currency's part at the
  # sale's own rate,
  # so that a rate that moved since does not turn its result around, and the
  # preview agrees with the holdings and the lots.
  #
  # Acceptance criteria:
  # - Three columns more: the price return, the currency return and their
  #   total in the account's currency.
  # - While no settlement figure is typed, for a new sale as for a stored
  #   one, the rate stored on or before the sale's date stands in, never the
  #   latest one.
  # - 10 bought at 100 USD for 800 EUR, sold at 110 USD for 990 EUR: price
  #   return +90.00, currency return +100.00, total +190.00 EUR, which is what
  #   the two bookings moved. Another settlement amount moves them with it.
  test "a cross-currency sale is decomposed at its own rate, not at today's",
       %{conn: conn, world: world, dollar_security: security} do
    put_rate!("USD", ~D[2026-02-24], "1.25")
    put_rate!("USD", ~D[2026-05-27], "2")
    bought = booking(~D[2026-01-05], "10", "100")
    cross_trade!(world, security, bought ++ [settled: "800", gross: "800"])
    at_the_buys_rate = ["+80.00", "0.00", "+80.00 EUR"]

    {:ok, view, _html} = live(conn, "/transactions")
    sale = %{"quantity" => "10", "price" => "110", "date" => "2026-03-05"}
    enter(view, world, security, sale)

    assert texts(view, "#sell-lot-preview-table thead th") ==
             ["Open date", "Quantity used", "Buy price", "Gross gain"] ++
               ["Price return", "Currency return", "Total (base)"]

    assert lot_rows(view) == [
             ["2026-01-05", "10", "100.00 USD", "+100.00 USD" | at_the_buys_rate]
           ]

    assert text(view, @total) == "+100.00 USD"
    refute text(view, @preview) =~ ~r/tax/i

    sold = booking(~D[2026-03-05], "10", "110")
    sell = cross_trade!(world, security, sold ++ [type: "sell", settled: "990", gross: "990"])
    {:ok, view, _html} = live(conn, "/transactions")
    render_click(view, "edit_transaction", %{"id" => to_string(sell.id)})

    for {target, changes, decomposition} <- [
          {"notes", %{"notes" => "checked"}, ["+90.00", "+100.00", "+190.00 EUR"]},
          {"settlement_amount", %{"settlement_amount" => "880"}, at_the_buys_rate},
          {"notes", %{"settlement_amount" => "", "settlement_fx_rate" => ""}, at_the_buys_rate}
        ] do
      view
      |> form("#transaction-form", transaction: changes)
      |> render_change(%{"_target" => ["transaction", target]})

      assert lot_rows(view) == [["2026-01-05", "10", "100.00 USD", "+100.00 USD" | decomposition]],
             inspect(changes)
    end
  end

  # User story (#620; ADR-0015, amendment of 2026-10-09, point 2: a closed
  # trade is in its sell's currency):
  # As a maintainer correcting an imported sale of a dollar security,
  # I want the preview to read its price in the euros it is booked in,
  # so that it shows the gain its closed trade states, not a euro price set
  # against a dollar cost.
  #
  # Acceptance criteria:
  # - 10 bought at 80 EUR (1,000 USD), sold at 88 EUR (1,100 USD): +80.00 EUR,
  #   its lot at 80.00 EUR, whatever booked the lot; corrected to 90 EUR,
  #   +100.00 EUR.
  # - A sale stored without its worth in dollars reads the same; its currency
  #   return is a dash where no rate is stored for it.
  # - A lot with no figure in euros shows a dash and says why, and so does the
  #   total, as its closed trade does.
  # - Every total equals the closed trade's result after the save, in amount
  #   and currency.
  test "a sale imported in euros previews the trade its save leaves",
       %{conn: conn, world: world} do
    dollars = [currency: "USD", cash_name: "SF Dollars", depot_name: "SF Dollar Depot"]
    dollar_world = Map.merge(world, add_depot(world.portfolio, dollars))
    bought = booking(~D[2026-01-05], "10", "100")

    lots = %{
      imported: &import_trade!(world, &1, "buy", ~D[2026-01-05], "80", "1000"),
      bare: &import_trade!(world, &1, "buy", ~D[2026-01-05], "80", nil),
      booked: &cross_trade!(world, &1, bought ++ [settled: "800", gross: "800"]),
      paid_in_dollars: &buy!(dollar_world, &1, bought ++ [currency: "USD"])
    }

    for {row, lot, usd, changes, cells, total} <- [
          {"its lot imported", :imported, "1100", %{"notes" => "checked"},
           ["80.00 EUR", "+80.00 EUR", "+80.00", "0.00", "+80.00 EUR"], "+80.00 EUR"},
          {"its price corrected", :imported, "1100", %{"price" => "90"},
           ["80.00 EUR", "+100.00 EUR", "+100.00", "0.00", "+100.00 EUR"], "+100.00 EUR"},
          {"its lot booked in dollars", :booked, "1100", %{"notes" => "checked"},
           ["80.00 EUR", "+80.00 EUR", "+80.00", "0.00", "+80.00 EUR"], "+80.00 EUR"},
          {"no worth in dollars", :imported, nil, %{"notes" => "checked"},
           ["80.00 EUR", "+80.00 EUR", "—", "—", "—"], "+80.00 EUR"},
          {"none, like its lot", :bare, nil, %{"notes" => "checked"},
           ["80.00 EUR", "+80.00 EUR", "—", "—", "—"], "+80.00 EUR"},
          {"its lot paid in dollars", :paid_in_dollars, "1100", %{"notes" => "checked"},
           ["—", "—"], "—"}
        ] do
      security = create_security!(name: "SF " <> row, currency: "USD")
      lots[lot].(security)
      sell = import_trade!(world, security, "sell", ~D[2026-03-05], "88", usd)

      {:ok, view, _html} = live(conn, "/transactions")
      drawer = correct(view, sell, changes)

      assert lot_rows(view) == [["2026-01-05", "10" | cells]], row
      assert %{total: ^total, shortfall: nil} = shown_preview(view)

      why = ~s(#sell-lot-preview-table td[title^="Buy paid in another currency"])
      assert has_element?(view, why) == (total == "—"), row

      render_submit(drawer)

      assert closed_trade(security, ~D[2026-03-05]) ==
               %{lots: [{"2026-01-05", "10"}], total: total},
             row
    end
  end

  # User story (#1625 beside #1369):
  # As a maintainer who picks a dollar depot for a sale imported in euros, which
  # the save refuses,
  # I want the preview to state no gain and say why,
  # so that it never reads the price of 88 euros as 88 dollars.
  test "a sale imported in euros has no gain on a dollar depot",
       %{conn: conn, world: world, dollar_security: security} do
    dollars = [currency: "USD", cash_name: "SF Dollars", depot_name: "SF Dollar Depot"]
    %{depot: dollar_depot} = add_depot(world.portfolio, dollars)
    import_trade!(world, security, "buy", ~D[2026-01-05], "80", "1000")
    sell = import_trade!(world, security, "sell", ~D[2026-03-05], "88", "1100")

    {:ok, view, _html} = live(conn, "/transactions")
    correct(view, sell, %{"securities_account_id" => to_string(dollar_depot.id)})

    assert %{total: "—", lots: [{"2026-01-05", "10", "—"}]} = shown_preview(view)
    why = ExcludedSales.definition(:third_currency)
    assert has_element?(view, ~s(#sell-lot-preview-table td[title="#{why}"]))
  end

  defp booking(date, quantity, price), do: [date: date, quantity: quantity, price: price]

  # 10 shares bought or sold as an import books them: priced in the account's
  # euros, with their worth in dollars beside it where `usd` gives one.
  defp import_trade!(world, security, type, date, price, usd) do
    euros = Decimal.mult(10, price)

    legs =
      if usd,
        do: %{
          security_amount: usd,
          settlement_amount: euros,
          settlement_fx_rate: Decimal.div(euros, usd)
        },
        else: %{}

    book!(
      world,
      type,
      Map.merge(legs, %{
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        date: date,
        quantity: "10",
        price: price,
        gross_amount: euros
      })
    )
  end

  # Types a sale of `security` from `world`'s depot into the drawer the
  # history's head opens (#803).
  defp enter(view, world, security, params) do
    sale = %{
      "type" => "sell",
      "date" => "2026-06-01",
      "securities_account_id" => to_string(world.depot.id),
      "security_id" => to_string(security.id),
      "quantity" => "",
      "price" => "",
      "fees" => "0",
      "taxes" => "0",
      "notes" => ""
    }

    view |> element("#open-booking") |> render_click()

    view
    |> element("#transaction-form")
    |> render_change(%{"transaction" => Map.merge(sale, params)})
  end

  # Opens the stored sale in the drawer and changes the fields given; answers
  # the form, to be saved.
  defp correct(view, sell, changes) do
    render_click(view, "edit_transaction", %{"id" => to_string(sell.id)})
    drawer = form(view, "#transaction-form", transaction: changes)
    render_change(drawer)
    drawer
  end

  # Each lot row's cells, as the drawer shows them.
  defp lot_rows(view) do
    for row <- Floki.find(document(view), "#sell-lot-preview-table tbody tr"),
        do: texts(row, "td")
  end

  defp history_cells(view, cell), do: texts(view, "#transaction-list tbody #{cell}")

  # The preview as the drawer shows it: each lot's open date, quantity used
  # and gross gain, the total and the shortfall line, each nil without one.
  defp shown_preview(view) do
    page = document(view)
    one = &(page |> texts(&1) |> List.first())

    %{
      lots:
        for([date, quantity, _price, gain | _rest] <- lot_rows(view), do: {date, quantity, gain}),
      total: one.(@total),
      shortfall: one.("#sell-lot-preview [data-role='sell-shortfall']")
    }
  end

  # The sell of `date` as the trades read states it once it is stored.
  defp closed_trade(security, date) do
    trades = Ledger.list_trades_for_security(security.id)
    assert trades.orphan_sells == []
    assert [trade] = Enum.filter(trades.closed_trades, &(&1.close_date == date))

    %{
      lots:
        for lot <- trade.lots do
          quantity = lot.quantity |> Decimal.normalize() |> Decimal.to_string(:normal)
          {Date.to_iso8601(lot.open_date), quantity}
        end,
      total:
        if(trade.realized_pnl_abs,
          do: Format.signed_decimal(trade.realized_pnl_abs, 2) <> " " <> trade.currency_code,
          else: "—"
        )
    }
  end
end
