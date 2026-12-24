defmodule PortfolixirWeb.BookingDrawerStatedCashTest do
  # The cash a trade stores, and the settlement beside it, shown, suggested
  # and saved in the booking drawer (ADR-0053, amendment of 2026-11-02 and
  # second one of 2026-12-24; ADR-0036, risk tier). The relation itself is
  # stated_cash_test's. The pages read German; every figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.StoredRows, only: [store_booking!: 3]
  import Portfolixir.WorldFixtures, only: [base_world: 0, book!: 3, buy!: 3, create_security!: 1]

  import PortfolixirWeb.BookingDrawer,
    only: [change: 3, edit: 2, fields: 1, input: 2, save: 1, save: 2]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.MergeWorlds
  alias Portfolixir.Repo

  @cash "#transaction-form input[name='transaction[gross_amount]']"
  @error "#tx-error-gross_amount"
  @help "[data-role='stored-cash-help']"
  @note "[data-role='cash-restate']"

  # An imported buy of 10 at 80.00 EUR, fees 5.00, taxes 1.00, its cash
  # 806.00 as the file stated it.
  setup %{conn: conn} do
    world = base_world()
    security = create_security!(name: "Drawer Cash Co", ticker: "DCC", currency: "EUR")
    buy = import!(world, security, quantity: "10", price: "80.00", fees: "5.00", taxes: "1.00")

    %{conn: german(conn), world: world, security: security, buy: buy}
  end

  defp import!(world, security, figures) do
    %{gross_amount: "806.00", date: ~D[2026-04-15]}
    |> Map.merge(accounts(world, security))
    |> Map.merge(%{type: "buy", currency_code: "EUR"})
    |> Map.merge(Map.new(figures))
    |> MergeWorlds.import_row!("cash-#{System.unique_integer([:positive])}")
  end

  defp accounts(world, security) do
    %{
      portfolio_id: world.portfolio.id,
      securities_account_id: world.depot.id,
      cash_account_id: world.cash.id,
      security_id: security.id
    }
  end

  defp open_edit(conn, row), do: conn |> open("/transactions") |> edit(row)

  defp stored(%{id: id}), do: Repo.get!(Transaction, id)

  # User story:
  # As the operator correcting the price of an imported buy in the drawer,
  # I want to see the cash it stores, prefilled with what the new figures
  # give and saved as the field states,
  # so that a corrected typo never leaves the cash and the lot reading two
  # costs, and the amount the broker settled can still be entered.
  #
  # Acceptance criteria:
  # - The drawer shows "Betrag (EUR)" holding the stored 806, says where it
  #   comes from, and asks nothing.
  # - A price of 81 prefills 816,00 and shows the note with the sum.
  # - Saved untouched, the buy stores price 81.00 and cash 816.00, which is
  #   no longer the import's.
  test "a changed price prefills the cash, and the save stores both", %{conn: conn, buy: buy} do
    view = open_edit(conn, buy)

    assert "Betrag (EUR)" in texts(view, "#transaction-form label > span")
    assert input(view, :gross_amount) == "806"
    assert attribute(view, @cash, "aria-describedby") == "stored-cash-help"

    assert text(view, @help) ==
             "Das Geld, das das Konto bewegt. Gespeichert: 806,00 (wie importiert)."

    refute has_element?(view, @note)

    change(view, :price, "81")
    assert input(view, :gross_amount) == "816,00"

    assert text(view, @note) =~
             "Menge, Preis, Gebühren, Steuern oder Kauf/Verkauf geändert: Der Betrag folgt nicht von selbst. " <>
               "Vorgeschlagen sind 816,00 = 10 × 81,00 + 5,00 + 1,00. Speichern übernimmt, was im " <>
               "Feld steht — den abgerechneten Betrag eintragen, wenn er abweicht."

    save(view)
    refute has_element?(view, "#booking-drawer")
    assert_decimal(stored(buy).price, "81")
    assert_decimal(stored(buy).gross_amount, "816")

    edit(view, buy)
    assert text(view, @help) == "Das Geld, das das Konto bewegt. Gespeichert: 816,00."
  end

  # User story:
  # As the operator correcting a figure in the drawer,
  # I want the cash suggested from every figure I change, for a sale as for
  # a buy, and the sum shown,
  # so that I see where the suggestion comes from before I save it.
  #
  # Acceptance criteria:
  # - A buy adds its fees and taxes, a sale subtracts them, also a buy
  #   turned into one; blank fees count as zero.
  # - A price that does not read suggests nothing: the field keeps what it
  #   held.
  test "the cash suggested follows every changed figure", %{conn: conn, buy: buy} = context do
    sale =
      book!(
        context.world,
        "sell",
        Map.merge(accounts(context.world, context.security), %{
          date: ~D[2026-05-04],
          quantity: "4",
          price: "90.00",
          fees: "3.00",
          taxes: "2.50",
          gross_amount: "354.50"
        })
      )

    rows = [
      {"the price of a sale", sale, [price: "91"], "358,50", "358,50 = 4 × 91,00 − 3,00 − 2,50"},
      {"a buy turned into a sale", buy, [type: "sell"], "794,00",
       "794,00 = 10 × 80,00 − 5,00 − 1,00"},
      {"the quantity", buy, [quantity: "11"], "886,00", "886,00 = 11 × 80,00 + 5,00 + 1,00"},
      {"the taxes", buy, [taxes: "2,5"], "807,50", "807,50 = 10 × 80,00 + 5,00 + 2,50"},
      {"no fees", buy, [fees: ""], "801,00", "801,00 = 10 × 80,00 + 0,00 + 1,00"},
      {"no fees, then a price that does not read", buy, [fees: "", price: "abc"], "801,00", nil}
    ]

    suggested =
      for {name, row, changes, _cash, _sum} <- rows do
        view = open_edit(conn, row)
        for {field, value} <- changes, do: change(view, field, value)
        {name, input(view, :gross_amount), view |> texts(@note) |> Enum.map(&sum/1)}
      end

    assert suggested ==
             for({name, _row, _changes, cash, sum} <- rows, do: {name, cash, List.wrap(sum)})

    view = open_edit(conn, sale)
    assert text(view, @help) == "Das Geld, das das Konto bewegt. Gespeichert: 354,50."
  end

  # The sum the note prints.
  defp sum(note), do: ~r/sind (.+?)\. Speichern/u |> Regex.run(note) |> List.last()

  # User story:
  # As the operator whose stated cash does not fit,
  # I want the reason on its field, in my language and with the cash the
  # figures give,
  # so that I correct the figure that is wrong, and nothing is stored until
  # it fits.
  #
  # Acceptance criteria:
  # - A cash beyond its tolerance, one left out of a changed trade and one
  #   cleared alone each say their own reason; the booking is as it was.
  # - The cash settled within a cent, typed next, is stored as typed.
  test "a cash that does not fit is refused on its field", %{conn: conn, buy: buy} do
    before = stored(buy)

    rows = [
      {[gross_amount: ""], "darf nicht leer sein"},
      {[price: "81", gross_amount: "806,00"],
       "passt nicht zu Menge × Preis, Gebühren und Steuern — erwartet 816,00"},
      {[price: "81", gross_amount: ""],
       "ist anzugeben, wenn sich Menge, Preis, Gebühren, Steuern oder Kauf/Verkauf " <>
         "einer Buchung ändern, die ihren Betrag speichert"}
    ]

    view = open_edit(conn, buy)

    for {typed, message} <- rows do
      save(view, typed)
      assert {typed, text(view, @error)} == {typed, message}
      assert attribute(view, @cash, "aria-invalid") == "true"

      assert attribute(view, @cash, "aria-describedby") ==
               "tx-error-gross_amount stored-cash-help"

      assert stored(buy) == before
    end

    save(view, gross_amount: "816,01")
    assert_decimal(stored(buy).gross_amount, "816.01")
  end

  # User story:
  # As the operator correcting a note,
  # I want the cash left as stored, and no cash field where none is stored,
  # so that a correction elsewhere never touches the cash.
  test "a note edit keeps the cash, a booking without one shows no field",
       %{conn: conn, world: world, security: security, buy: buy} do
    conn |> open_edit(buy) |> save(notes: "checked against the statement")

    assert stored(buy).notes == "checked against the statement"
    assert_decimal(stored(buy).gross_amount, "806")

    plain = buy!(world, security, quantity: "2", price: "50", date: ~D[2026-04-16])
    view = open_edit(conn, plain)

    refute "gross_amount" in fields(view)
    refute has_element?(view, @help)

    save(view, price: "51")
    assert_decimal(stored(plain).price, "51")
    assert is_nil(stored(plain).gross_amount)
  end

  # User story:
  # As the operator who changed a figure and took it back,
  # I want the stored cash back in the field,
  # so that the broker's figure is never replaced by the one the figures
  # give.
  #
  # Acceptance criteria:
  # - An imported buy of 7 at 14,29 for a cash of 100,00, whose figures give
  #   100,03: the price changed suggests 100,10, changed back it holds
  #   100,00 and asks nothing.
  # - A date saved then keeps price and cash.
  test "a figure changed and changed back puts the stored cash back",
       %{conn: conn, world: world, security: security} do
    row = import!(world, security, quantity: "7", price: "14.29", gross_amount: "100.00")
    view = open_edit(conn, row)

    change(view, :price, "14,3")
    assert input(view, :gross_amount) == "100,10"

    change(view, :price, "14,29")
    assert input(view, :gross_amount) == "100,00"
    refute has_element?(view, @note)

    save(view, date: "2026-04-21")
    assert stored(row).date == ~D[2026-04-21]
    assert_decimal(stored(row).price, "14.29")
    assert_decimal(stored(row).gross_amount, "100")
  end

  # User story:
  # As the operator correcting a booking the cash-mismatch check lists,
  # I want the drawer to show its stored cash and save the cash I state,
  # so that the check's remedy works for a trade in one currency that an
  # older release stored with a settlement amount.
  #
  # Acceptance criteria:
  # - A cash its figures do not give is refused naming 816,00, and nothing
  #   moves.
  # - 816,00 is stored; the settlement amount, which converts nothing in
  #   one currency, goes with the save.
  test "a trade in one currency stored with a settlement saves the cash its field states",
       %{conn: conn, world: world, security: security} do
    row =
      store_booking!(world, security, %{
        type: "buy",
        date: ~D[2026-04-16],
        quantity: Decimal.new("10"),
        price: Decimal.new("81.00"),
        fees: Decimal.new("5.00"),
        taxes: Decimal.new("1.00"),
        currency_code: "EUR",
        gross_amount: Decimal.new("806.00"),
        settlement_amount: Decimal.new("800.00")
      })

    before = stored(row)
    view = open_edit(conn, row)

    assert "Betrag (EUR)" in texts(view, "#transaction-form label > span")
    assert input(view, :gross_amount) == "806"

    save(view, gross_amount: "5000,00")

    assert text(view, @error) ==
             "passt nicht zu Menge × Preis, Gebühren und Steuern — erwartet 816,00"

    assert stored(row) == before

    save(view, gross_amount: "816,00")
    assert_decimal(stored(row).gross_amount, "816")
    assert_decimal(stored(row).price, "81")
    assert is_nil(stored(row).settlement_amount)
  end

  # User story:
  # As the operator moving an imported cross-currency buy onto the security
  # it really was, in the account's currency,
  # I want the drawer to show the cash it stores once the booking is one in
  # one currency, and to refuse a cash the new figures do not give,
  # so that it never stores a buy whose cash and lot read two costs, and the
  # refusal names a field I can correct.
  #
  # Acceptance criteria:
  # - The buy booked in EUR in a USD security opens with its cash and its
  #   settlement; the EUR security chosen, the drawer shows the cash alone.
  # - Saved with the price 90,00 and that cash it is refused naming 906,00,
  #   and nothing is stored.
  # - The price typed prefills 906,00; saved, the buy stores the security,
  #   the price and the cash, and its settlement, which converts nothing in
  #   one currency, goes.
  test "a cross-currency buy moved onto a security in its account's currency states its cash",
       %{conn: conn, world: world, security: eur} do
    usd = create_security!(name: "Drawer Cash Inc.", ticker: "DCU", currency: "USD")

    cross =
      import!(world, usd,
        quantity: "10",
        price: "80.00",
        fees: "5.00",
        taxes: "1.00",
        settlement_amount: "800.00",
        security_amount: "880.00"
      )

    before = stored(cross)
    view = open_edit(conn, cross)

    assert input(view, :settlement_mode) == "account"
    assert amounts(view) == {"806", "800", "880"}

    change(view, :security_id, eur.id)
    assert "Betrag (EUR)" in texts(view, "#transaction-form label > span")
    assert input(view, :gross_amount) == "806"
    refute "security_amount" in fields(view)

    save(view, price: "90,00")

    assert text(view, @error) ==
             "passt nicht zu Menge × Preis, Gebühren und Steuern — erwartet 906,00"

    assert stored(cross) == before

    change(view, :price, "90")
    assert input(view, :gross_amount) == "906,00"

    save(view)
    saved = stored(cross)
    assert {saved.security_id, saved.currency_code} == {eur.id, "EUR"}
    assert_decimal(saved.price, "90")
    assert_decimal(saved.gross_amount, "906")
    assert {saved.settlement_amount, saved.security_amount} == {nil, nil}
  end

  # A trade of a USD security paid from the EUR account, as an import books
  # it: 10 at 181.818 EUR, 1,818.18 EUR = 2,000.00 USD.
  defp import_abroad!(world, figures \\ []) do
    usd = create_security!(name: "Drawer Dollar Inc.", ticker: "DDI", currency: "USD")

    import!(
      world,
      usd,
      Keyword.merge(
        [
          quantity: "10",
          price: "181.818",
          gross_amount: "1818.18",
          settlement_amount: "1818.18",
          security_amount: "2000.00",
          settlement_fx_rate: "0.90909"
        ],
        figures
      )
    )
  end

  # The cash, the settlement and the security amount the fields hold.
  defp amounts(view),
    do:
      {input(view, :gross_amount), input(view, :settlement_amount), input(view, :security_amount)}

  # The same three as the booking stores them, after its quantity and price.
  defp traded(row) do
    row = stored(row)

    for field <- ~w(quantity price gross_amount settlement_amount security_amount)a,
        do: digits(Map.fetch!(row, field))
  end

  # User story (ADR-0053, second amendment of 2026-12-24; ADR-0015, #1669):
  # As the operator correcting the quantity of an imported buy of a dollar
  # security paid from my euro account,
  # I want the drawer to show its cash and both sides of its settlement and
  # to fill in what the new figures give at the booking's own rate,
  # so that a halved quantity never leaves the whole trade's money behind.
  #
  # Acceptance criteria:
  # - The drawer shows the cash and the settlement in EUR and in USD as
  #   stored. A quantity of 5 fills in 909,09, 909,09 and 1.000,00 and names
  #   the rate; saved, the buy stores them.
  # - A quantity saved without them is refused on each field, and the
  #   booking is as it was.
  test "a changed quantity fills in the cash and both sides of the settlement",
       %{conn: conn, world: world} do
    row = import_abroad!(world)
    before = stored(row)
    view = open_edit(conn, row)

    labels = texts(view, "#transaction-form label > span")

    for label <- ["Betrag (EUR)", "Abrechnungsbetrag (EUR)", "Abrechnungsbetrag (USD)"],
        do: assert(label in labels)

    assert amounts(view) == {"1818,18", "1818,18", "2000"}

    save(view, quantity: "5", gross_amount: "", settlement_amount: "", security_amount: "")

    asked =
      "ist anzugeben, wenn sich Menge, Preis, Gebühren, Steuern, Kauf/Verkauf oder der Betrag " <>
        "einer Buchung ändern, die ihre Abrechnung speichert"

    for leg <- ["settlement_amount", "security_amount"],
        do: assert({leg, text(view, "#tx-error-#{leg}")} == {leg, asked})

    assert has_element?(view, @error)
    assert stored(row) == before

    view = open_edit(conn, row)
    change(view, :quantity, "5")
    assert amounts(view) == {"909,09", "909,09", "1000,00"}

    assert text(view, @note) =~
             "Die Abrechnungsbeträge folgen dem Kurs dieser Buchung, 0,90909 EUR je USD."

    save(view)
    refute has_element?(view, "#booking-drawer")
    assert traded(row) == ~w(5 181.818 909.09 909.09 1000)
    assert_decimal(stored(row).settlement_fx_rate, "0.90909")
  end

  # Acceptance criteria:
  # - A price, a fee and a tax fill the amounts in like a quantity, for a
  #   sale as for a buy; the settlement is the trade before fees and taxes.
  # - A cash typed fills in the settlement it gives.
  # - Figures changed back put the stored amounts back.
  test "the settlement suggested follows every changed figure and the cash",
       %{conn: conn, world: world} do
    buy = import_abroad!(world)
    book_sale = [type: "sell", quantity: "4", price: "90.00", fees: "3.00", taxes: "2.50"]

    legs = [
      gross_amount: "354.50",
      settlement_amount: "360.00",
      security_amount: "450.00",
      settlement_fx_rate: "0.8"
    ]

    sale =
      import!(
        world,
        create_security!(name: "Drawer Sale Inc.", ticker: "DSI", currency: "USD"),
        book_sale ++ legs
      )

    rows = [
      {"the price of a buy", buy, [price: "190"], {"1900,00", "1900,00", "2090,00"}},
      {"the fee of a buy", buy, [fees: "5"], {"1823,18", "1818,18", "2000,00"}},
      {"the quantity of a sale", sale, [quantity: "2"], {"174,50", "180,00", "225,00"}},
      {"the taxes of a sale", sale, [taxes: "0"], {"357,00", "360,00", "450,00"}},
      {"the cash of a buy", buy, [quantity: "5", gross_amount: "909,10"],
       {"909,10", "909,10", "1000,01"}},
      {"a quantity changed back", buy, [quantity: "5", quantity: "10"],
       {"1818,18", "1818,18", "2000,00"}}
    ]

    suggested =
      for {name, row, changes, _amounts} <- rows do
        view = open_edit(conn, row)
        for {field, value} <- changes, do: change(view, field, value)
        {name, amounts(view)}
      end

    assert suggested == for({name, _row, _changes, amounts} <- rows, do: {name, amounts})
  end

  # Acceptance criteria:
  # - A note saved keeps the amounts and the rate, also a rate that the two
  #   amounts do not give to the last digit.
  # - An old booking whose quantity alone was corrected, which the
  #   cash-mismatch check lists, takes its cash and its settlement here.
  test "a note keeps the settlement, and a listed booking takes a new one",
       %{conn: conn, world: world} do
    row = import_abroad!(world, quantity: "5", settlement_fx_rate: "0.909091")
    conn |> open_edit(row) |> save(notes: "checked against the statement")

    assert stored(row).notes == "checked against the statement"
    assert traded(row) == ~w(5 181.818 1818.18 1818.18 2000)
    assert_decimal(stored(row).settlement_fx_rate, "0.909091")

    view = open_edit(conn, row)
    change(view, :gross_amount, "909,09")
    save(view)
    assert traded(row) == ~w(5 181.818 909.09 909.09 1000)
  end

  # User story (ADR-0053, second amendment of 2026-12-24):
  # As the operator correcting a buy of a dollar security that an old import
  # stored without its cash,
  # I want the same three fields,
  # so that I can state the settlement the correction asks for.
  #
  # Acceptance criteria:
  # - The cash field is empty and says that none is stored; the settlement
  #   shows as stored. A note saved stores no cash.
  # - A quantity of 5 fills in all three, changed back the stored ones, the
  #   cash empty again; saved, the buy stores them.
  test "a trade that stores no cash shows its settlement and takes a new one",
       %{conn: conn, world: world} do
    row = import_abroad!(world, gross_amount: nil)
    view = open_edit(conn, row)

    assert amounts(view) == {nil, "1818,18", "2000"}

    assert text(view, @help) ==
             "Das Geld, das das Konto bewegt. Keines gespeichert: Es bewegt, was die Zahlen ergeben."

    save(view, notes: "checked against the statement")
    assert traded(row) == ["10", "181.818", nil, "1818.18", "2000"]

    view = open_edit(conn, row)
    change(view, :quantity, "5")
    assert amounts(view) == {"909,09", "909,09", "1000,00"}
    change(view, :quantity, "10")
    assert amounts(view) == {nil, "1818,18", "2000,00"}

    change(view, :quantity, "5")
    save(view)
    refute has_element?(view, "#booking-drawer")
    assert traded(row) == ~w(5 181.818 909.09 909.09 1000)
  end

  # User story (ADR-0053, second amendment of 2026-12-24):
  # As the operator who picks the right security for an imported buy, one in
  # a third currency, or empties a settlement amount,
  # I want to be asked for the amount,
  # so that dollars are never stored as pounds and no amount is lost unsaid.
  #
  # Acceptance criteria:
  # - A security in GBP leaves "Abrechnungsbetrag (GBP)" empty, also once the
  #   quantity changes, and names no rate; the settlement follows the cash.
  #   Saved so it is refused on that field. The dollar security chosen again
  #   puts the stored amounts back.
  # - 1.545,45 typed is stored, with the rate the two amounts give.
  # - An amount emptied alone is refused on its field; nothing is stored.
  test "a security in a third currency and an emptied amount ask for the amount",
       %{conn: conn, world: world} do
    pound = create_security!(name: "Drawer Pound plc", ticker: "DPP", currency: "GBP")
    row = import_abroad!(world)
    before = stored(row)
    view = open_edit(conn, row)

    change(view, :security_id, pound.id)
    assert "Abrechnungsbetrag (GBP)" in texts(view, "#transaction-form label > span")
    assert amounts(view) == {"1818,18", "1818,18", nil}

    change(view, :quantity, "5")
    assert amounts(view) == {"909,09", "909,09", nil}
    refute text(view, @note) =~ "folgen dem Kurs"

    change(view, :quantity, "10")
    save(view)

    assert text(view, "#tx-error-security_amount") ==
             "ist in USD gespeichert: in GBP angeben"

    change(view, :security_id, row.security_id)
    assert amounts(view) == {"1818,18", "1818,18", "2000,00"}

    for leg <- [:settlement_amount, :security_amount] do
      save(view, [{leg, ""}])
      assert {leg, text(view, "#tx-error-#{leg}")} == {leg, "darf nicht leer sein"}
    end

    assert stored(row) == before

    change(view, :security_id, pound.id)
    save(view, security_amount: "1545,45")
    refute has_element?(view, "#booking-drawer")
    assert stored(row).security_id == pound.id
    assert traded(row) == ~w(10 181.818 1818.18 1818.18 1545.45)
    assert_decimal(stored(row).settlement_fx_rate, "1.176473")
  end
end
