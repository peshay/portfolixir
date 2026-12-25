defmodule PortfolixirWeb.BookingDrawerStatedCashTest do
  # The cash a trade stores, and the settlement beside it, shown, suggested
  # and saved in the booking drawer (ADR-0053, amendment of 2026-11-02, second
  # and third one of 2026-12-24; ADR-0036, risk tier). The relation itself is
  # stated_cash_test's. The pages read German; every figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.StoredRows, only: [overwrite!: 2, store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book!: 3, buy!: 3, cash!: 3, create_security!: 1, further_depot: 2]

  import PortfolixirWeb.BookingDrawer,
    only: [
      change: 3,
      choices: 2,
      edit: 2,
      fields: 1,
      input: 2,
      record: 1,
      save: 1,
      save: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.MergeWorlds
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  @cash "#transaction-form input[name='transaction[gross_amount]']"
  @error "#tx-error-gross_amount"
  @help "[data-role='stored-cash-help']"
  @note "[data-role='cash-restate']"
  @cash_line "[data-role='settlement-cash']"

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
  # - A cash typed fills in the settlement it gives; one emptied leaves the
  #   settlement as it stands.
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
      {"an emptied cash", buy, [gross_amount: ""], {nil, "1818,18", "2000"}},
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

  # A buy of 10 of a USD security at 200.00 USD, as the drawer books it: cash
  # and settlement 1,818.18 EUR = 2,000.00 USD.
  defp book_in_dollars!(world, fields \\ []) do
    security = create_security!(name: "Drawer Own Inc.", ticker: "DOI", currency: "USD")

    settled = %{
      type: "buy",
      date: ~D[2026-04-15],
      currency_code: "USD",
      quantity: "10",
      price: "200",
      gross_amount: "1818.18",
      settlement_amount: "1818.18",
      security_amount: "2000"
    }

    book!(
      world,
      "buy",
      world |> accounts(security) |> Map.merge(settled) |> Map.merge(Map.new(fields))
    )
  end

  # Both sides of the settlement and its rate, as the fieldset shows them.
  defp settled(view),
    do:
      {input(view, :settlement_amount), input(view, :security_amount),
       input(view, :settlement_fx_rate)}

  # User story (ADR-0053, third amendment of 2026-12-24; ADR-0015, #1698):
  # As the operator correcting the quantity of a buy booked in dollars and
  # paid from my euro account,
  # I want the drawer to show both sides of its settlement and to fill in
  # what the new figures give at the booking's own rate,
  # so that a halved quantity never keeps the euros of the whole trade.
  #
  # Acceptance criteria:
  # - The fieldset shows the settlement in EUR and in USD and the rate as
  #   stored, and names that rate as the booking's own.
  # - A quantity of 5 fills in 909,09 and 1.000,00 and leaves the rate; saved,
  #   the buy stores them and the cash they give. Changed back, the stored
  #   amounts are back.
  test "a changed quantity fills in the settlement of a trade priced in dollars",
       %{conn: conn, world: world} do
    row = book_in_dollars!(world)
    view = open_edit(conn, row)
    labels = texts(view, "#settlement-fieldset label > span")

    assert labels == ["Abrechnungsbetrag (EUR)", "Abrechnungsbetrag (USD)", "Kurs EUR je USD"]
    assert settled(view) == {"1818,18", "2000,00", "0,90909"}

    assert text(view, "#settlement-help") =~
             "Die Abrechnungsbeträge folgen dem Kurs dieser Buchung, 0,90909 EUR je USD."

    change(view, :quantity, "5")
    assert settled(view) == {"909,09", "1000,00", "0,90909"}
    change(view, :quantity, "10")
    assert settled(view) == {"1818,18", "2000,00", "0,90909"}

    change(view, :quantity, "5")
    save(view)
    refute has_element?(view, "#booking-drawer")
    assert traded(row) == ~w(5 200 909.09 909.09 1000)
    assert_decimal(stored(row).settlement_fx_rate, "0.90909")
  end

  # Acceptance criteria:
  # - Each amount can be overwritten. The settlement typed as 910,00 stands
  #   when the price changes next, and the dollars follow the figures.
  # - 1.000,02 USD, which the price's rounding allows, are stored. 2.000,00
  #   for 5 at 200,00 are refused on their field, naming 1.000,00, and so is
  #   an emptied field; the booking is as it was.
  test "the settlement filled in is overwritten by what is typed", %{conn: conn, world: world} do
    row = book_in_dollars!(world)
    before = stored(row)
    view = open_edit(conn, row)
    change(view, :quantity, "5")

    save(view, security_amount: "2000,00")

    assert text(view, "#tx-error-security_amount") ==
             "passt nicht zu Menge × Preis — erwartet 1000,00"

    save(view, security_amount: "")

    assert text(view, "#tx-error-security_amount") ==
             "ist erforderlich, wenn Wertpapier und Geldkonto verschiedene Währungen haben"

    assert stored(row) == before

    view = open_edit(conn, row)
    change(view, :quantity, "5")
    change(view, :settlement_amount, "910,00")
    assert settled(view) == {"910,00", "1000,00", "0,91"}
    change(view, :price, "182")
    assert settled(view) == {"910,00", "910,00", "1"}
    change(view, :price, "200")
    change(view, :security_amount, "1000,02")
    assert settled(view) == {"910,00", "1000,02", "0,909982"}

    save(view)
    refute has_element?(view, "#booking-drawer")
    assert traded(row) == ~w(5 200 910 910 1000.02)
  end

  # Acceptance criteria:
  # - The statement's 2.000,04 USD, or 2.010,02 at 201,00, typed beside euros
  #   nobody typed are the trade's dollars: a quantity typed after them works
  #   both amounts out anew, 909,09 for five shares and not the 1.818,18 of
  #   ten. A rate typed before them stands.
  # - An emptied rate is the booking's own again.
  test "dollars typed or a rate emptied never keep the euros of another quantity",
       %{conn: conn, world: world} do
    rows = [
      {[security_amount: "2000,04"], ~w(5 200 909.09 909.09 1000)},
      {[price: "201", security_amount: "2010,02"], ~w(5 201 913.64 913.64 1005)},
      {[settlement_fx_rate: "0,95", security_amount: "2000,04"], ~w(5 200 950 950 1000)},
      {[settlement_fx_rate: ""], ~w(5 200 909.09 909.09 1000)}
    ]

    outcomes =
      for {typed, _stored} <- rows do
        row = book_in_dollars!(world)
        view = open_edit(conn, row)
        for {field, value} <- typed, do: change(view, field, value)
        view |> change(:quantity, "5") |> save()
        {typed, traded(row)}
      end

    assert outcomes == rows
  end

  # User story (the same amendment; #1698):
  # As the operator the check sends here, five shares at 200.00 USD beside the
  # 2,000.00 USD and 1,818.18 EUR of ten,
  # I want the dollars I put right to put the euros right,
  # so that following the check's advice leaves no euros of ten shares.
  #
  # Acceptance criteria:
  # - 1.000,00 USD typed fill in 909,09 EUR at the booking's own rate, and the
  #   save stores both. Euros typed before them stand.
  test "dollars put right on a trade that contradicts itself move its euros",
       %{conn: conn, world: world} do
    rows = [
      {[security_amount: "1000,00"], {"909,09", "1000,00", "0,90909"},
       ~w(5 200 909.09 909.09 1000)},
      {[settlement_amount: "900,00", security_amount: "1000,00"], {"900,00", "1000,00", "0,9"},
       ~w(5 200 900 900 1000)}
    ]

    for {typed, shown, stored} <- rows do
      row = overwrite!(book_in_dollars!(world), quantity: Decimal.new("5"))
      view = open_edit(conn, row)
      assert settled(view) == {"1818,18", "2000,00", "0,90909"}
      for {field, value} <- typed, do: change(view, field, value)
      assert settled(view) == shown

      save(view)
      refute has_element?(view, "#booking-drawer")
      assert traded(row) == stored
    end
  end

  # User story (the same amendment; #1698):
  # As the operator correcting a price I mistyped beside the euros of my
  # statement,
  # I want the form to say which amounts it changed and what is stored,
  # so that 1,818.18 EUR never turn into 18,181.80 behind my back.
  #
  # Acceptance criteria:
  # - 10 at 20 with 1,818.18 EUR opens and names no stored amount. A price of
  #   200 fills in 18.181,80, and beside it stands "Gespeichert: 1.818,18
  #   EUR.", as beside the dollars; the field is described by it.
  # - The stored amount typed again takes its line away.
  # - A trade priced in its account's currency names both the same way, and
  #   neither once the quantity is back.
  # - One that stores its cash and its rate alone names no amount it does not
  #   store, but the cash that changes with them.
  # - No line names the figure the field shows: 212,12 typed for 212.1212.
  test "each amount the form changed names the stored one", %{conn: conn, world: world} do
    row = book_in_dollars!(world, price: "20", security_amount: "200")
    view = open_edit(conn, row)
    assert stored_beside(view) == [nil, nil]

    change(view, :price, "200")
    assert settled(view) == {"18181,80", "2000,00", "9,0909"}
    assert stored_beside(view) == ["Gespeichert: 1.818,18 EUR.", "Gespeichert: 200,00 USD."]

    field = "#transaction-form input[name='transaction[settlement_amount]']"

    assert attribute(view, field, "aria-describedby") ==
             "settlement_amount-help settlement-help"

    change(view, :settlement_amount, "1818,18")
    assert stored_beside(view) == [nil, "Gespeichert: 200,00 USD."]

    view = conn |> open_edit(import_abroad!(world)) |> change(:quantity, "5")
    assert ["Der Handel" <> _, "Derselbe Handel" <> _] = stored_beside(view)

    for {line, stored} <- Enum.zip(stored_beside(view), ["1.818,18 EUR", "2.000,00 USD"]),
        do: assert(line =~ "Gespeichert: #{stored}.")

    change(view, :quantity, "10")

    assert stored_beside(view) == [
             "Der Handel vor Gebühren und Steuern.",
             "Derselbe Handel in der Währung des Wertpapiers."
           ]

    at_rate = [settlement_amount: nil, security_amount: nil, settlement_fx_rate: "0.90909"]
    view = conn |> open_edit(book_in_dollars!(world, at_rate)) |> change(:quantity, "5")
    assert stored_beside(view) == [nil, nil]
    assert text(view, @cash_line) == "Geldbetrag: 909,09 EUR. Gespeichert: 1.818,18 EUR."
    change(view, :quantity, "10")
    refute has_element?(view, @cash_line)

    fine = [quantity: "7", price: "33.333333", security_amount: "233.333331"]
    fine = fine ++ [settlement_amount: "212.1212", gross_amount: "212.1212"]
    view = open_edit(conn, book_in_dollars!(world, fine))
    change(view, :settlement_amount, "212,12")
    assert stored_beside(view) == [nil, nil]
    change(view, :settlement_amount, "212,13")
    assert stored_beside(view) == ["Gespeichert: 212,12 EUR.", nil]
  end

  # The help beside each settlement amount, `nil` where none stands.
  defp stored_beside(view) do
    for field <- ~w(settlement_amount security_amount) do
      help = "##{field}-help"
      if has_element?(view, help), do: text(view, help)
    end
  end

  # User story (ADR-0053, third amendment of 2026-12-24; #1698):
  # As the operator putting right a trade I booked at a price of 0,
  # I want its settlement filled in at the rate it stores,
  # so that a price typed later does not ask me for a rate the booking has.
  #
  # Acceptance criteria:
  # - A price of 200 fills in 1.818,18 EUR and 2.000,00 USD at 0,90909, and
  #   the save stores them.
  test "a trade booked at price 0 takes its settlement from the rate it stores",
       %{conn: conn, world: world} do
    nothing = [price: "0", settlement_amount: "0", security_amount: "0", gross_amount: nil]
    row = book_in_dollars!(world, nothing ++ [settlement_fx_rate: "0.90909"])
    view = conn |> open_edit(row) |> change(:price, "200")
    assert settled(view) == {"1818,18", "2000,00", "0,90909"}

    save(view)
    refute has_element?(view, "#booking-drawer")
    assert traded(row) == ~w(10 200 1818.18 1818.18 2000)
  end

  # User story (ADR-0015):
  # As the operator whose depot settles through a dollar account since,
  # I want an older trade of it to open with the euro account it was paid
  # from,
  # so that a note, or a corrected quantity, asks for nothing the booking has.
  #
  # Acceptance criteria:
  # - A note on a trade that stores both amounts, on one that stores its cash
  #   and its rate and on one in euros changes the note alone.
  # - The settlement of a trade in dollars shows as before, its depot named
  #   with the account the trade keeps, and a quantity of 5 stores 909,09 EUR
  #   on that account.
  # - The next booking recorded in that depot settles in dollars.
  test "a trade keeps its cash account when its depot was given another one",
       %{conn: conn, world: world, buy: in_euros} do
    at_rate = [settlement_amount: nil, security_amount: nil, settlement_fx_rate: "0.90909"]
    both = book_in_dollars!(world)
    rows = Enum.map([both, book_in_dollars!(world, at_rate), in_euros], &stored/1)
    dollars = cash!(world.portfolio, "Dollar Cash", "USD")

    {:ok, _depot} =
      Portfolios.update_securities_account(Actor.owner_ui(), world.depot, %{
        cash_account_id: dollars.id
      })

    for row <- rows do
      conn |> open_edit(row) |> save(notes: "checked against the statement")

      assert Map.drop(stored(row), [:notes, :updated_at]) ==
               Map.drop(row, [:notes, :updated_at])

      assert stored(row).notes == "checked against the statement"
    end

    view = open_edit(conn, both)
    assert settled(view) == {"1818,18", "2000,00", "0,90909"}
    depot = to_string(world.depot.id)
    assert {depot, "Main Depot (Local Cash)"} in choices(view, :securities_account_id)

    view |> change(:quantity, "5") |> save()
    assert traded(both) == ~w(5 200 909.09 909.09 1000)
    assert stored(both).cash_account_id == world.cash.id

    record(view)
    assert {depot, "Main Depot (Dollar Cash)"} in choices(view, :securities_account_id)
    change(view, :securities_account_id, depot)
    change(view, :security_id, both.security_id)
    refute "settlement_amount" in fields(view)
  end

  # Acceptance criteria:
  # - A note saved changes the note alone, also on a booking that an old edit
  #   left with the settlement of ten shares for five and a rate its amounts
  #   do not give to the last digit, and on one whose amounts have three
  #   decimals, which a German page could read either way.
  # - A fee moves the cash with it and leaves the settlement.
  # - The amounts typed for its figures are stored.
  test "a note keeps the settlement of a trade priced in dollars", %{conn: conn, world: world} do
    row = book_in_dollars!(world)
    row = overwrite!(row, quantity: Decimal.new("5"), settlement_fx_rate: Decimal.new("0.909091"))

    conn |> open_edit(row) |> save(notes: "checked against the statement")
    assert Map.drop(stored(row), [:notes, :updated_at]) == Map.drop(row, [:notes, :updated_at])

    thirds = [settlement_amount: "885.522", security_amount: "974.075", gross_amount: "885.522"]
    three = book_in_dollars!(world, [quantity: "1", price: "974.075"] ++ thirds)
    three = overwrite!(three, settlement_fx_rate: Decimal.new("0.909091"))
    conn |> open_edit(three) |> save(notes: "checked against the statement")

    assert Map.drop(stored(three), [:notes, :updated_at]) ==
             Map.drop(three, [:notes, :updated_at])

    conn |> open_edit(row) |> save(fees: "5")
    assert traded(row) == ~w(5 200 1823.18 1818.18 2000)
    assert_decimal(stored(row).settlement_fx_rate, "0.909091")

    view = open_edit(conn, row)
    change(view, :security_amount, "1000")
    change(view, :settlement_amount, "909,09")
    save(view)
    assert traded(row) == ~w(5 200 914.09 909.09 1000)
  end

  # Acceptance criteria:
  # - A security in GBP names no rate of this booking's: the settlement is
  #   the stored exchange rate's suggestion, or empty without one, and the
  #   amount in GBP is quantity × price. Without a security the form shows no
  #   amount at all, since none has a currency. The dollar security chosen
  #   again puts the stored amounts back.
  # - Typed, the settlement is stored with the trade in pounds.
  test "another security's currency asks for another settlement", %{conn: conn, world: world} do
    pound = create_security!(name: "Drawer Pound plc", ticker: "DPP", currency: "GBP")
    row = book_in_dollars!(world)
    view = open_edit(conn, row)

    change(view, :security_id, pound.id)
    assert settled(view) == {nil, "2000,00", nil}
    refute text(view, "#settlement-help") =~ "folgen dem Kurs"

    change(view, :security_id, "")
    shown = fields(view)
    assert Enum.filter(~w(gross_amount settlement_amount security_amount), &(&1 in shown)) == []

    change(view, :security_id, row.security_id)
    assert settled(view) == {"1818,18", "2000,00", "0,90909"}

    change(view, :security_id, pound.id)
    change(view, :settlement_amount, "2400,00")
    assert settled(view) == {"2400,00", "2000,00", "1,2"}
    save(view)

    refute has_element?(view, "#booking-drawer")
    assert stored(row).currency_code == "GBP"
    assert traded(row) == ~w(10 200 2400 2400 2000)
  end

  # User story (ADR-0053, third amendment of 2026-12-24, point 3; #1700):
  # As the operator correcting a trade priced in dollars that stores its cash
  # and its rate alone,
  # I want the drawer to open with the settlement that cash is,
  # so that I correct it like every other trade in dollars.
  #
  # Acceptance criteria:
  # - It opens with 1.818,18, 2.000,00 and the stored rate. A quantity of 5
  #   fills in 909,09 and 1.000,00; saved, the buy stores them with their cash.
  # - A note saved changes the note alone; a fee moves the cash and no other
  #   figure.
  # - Moved to a security in euros the form shows the stored cash in euros;
  #   the save stores what it states and drops the rate.
  test "a trade that stores its cash and its rate opens with its settlement",
       %{conn: conn, world: world, security: security} do
    fields = [settlement_amount: nil, security_amount: nil, settlement_fx_rate: "0.90909"]
    book = fn -> stored(book_in_dollars!(world, fields)) end

    [halved, noted, charged, moved] = for _each <- 1..4, do: book.()
    view = open_edit(conn, halved)
    assert settled(view) == {"1818,18", "2000,00", "0,90909"}
    change(view, :quantity, "5")
    assert settled(view) == {"909,09", "1000,00", "0,90909"}
    save(view)
    assert traded(halved) == ~w(5 200 909.09 909.09 1000)

    conn |> open_edit(noted) |> save(notes: "checked against the statement")

    assert Map.drop(stored(noted), [:notes, :updated_at]) ==
             Map.drop(noted, [:notes, :updated_at])

    conn |> open_edit(charged) |> save(fees: "5")
    assert traded(charged) == ["10", "200", "1823.18", nil, nil]

    view = open_edit(conn, moved)
    change(view, :security_id, security.id)
    assert "Betrag (EUR)" in texts(view, "#transaction-form label > span")
    assert input(view, :gross_amount) == "1818,18"
    change(view, :price, "181,818")
    save(view)
    refute has_element?(view, "#booking-drawer")
    assert traded(moved) == ["10", "181.818", "1818.18", nil, nil]
    assert {stored(moved).currency_code, stored(moved).settlement_fx_rate} == {"EUR", nil}
  end

  # What the drawer leaves of `row` after each of `typed` and a save: whether it
  # closed, and the cash, both amounts and the rate the booking stores.
  defp corrected(conn, row, typed) do
    view = open_edit(conn, row)
    for {field, value} <- typed, do: change(view, field, value)
    save(view)
    amounts = [:gross_amount, :settlement_amount, :security_amount, :settlement_fx_rate]
    {not has_element?(view, "#booking-drawer"), Enum.map(amounts, &figure(stored(row), &1))}
  end

  defp figure(row, field),
    do: with(%Decimal{} = value <- Map.fetch!(row, field), do: digits(value))

  # User story (ADR-0053, third amendment of 2026-12-24, point 3; #1698):
  # As the operator whose trade stores the dollars per euro as its rate,
  # I want the rate I type beside its right amounts stored,
  # so that "updated" is true of the one figure I corrected.
  #
  # Acceptance criteria:
  # - 0,90909 typed on a trade that stores 1.1, or 0.9091, is stored; so is
  #   the rate the form shows once the euros are typed again. The amounts and
  #   the cash stay.
  # - A note, or a rate typed and emptied, leaves the stored rate.
  test "a rate typed beside the stored amounts is saved", %{conn: conn, world: world} do
    rows = [
      {"1.1", [settlement_fx_rate: "0,90909"], "0.90909"},
      {"0.9091", [settlement_fx_rate: "0,90909"], "0.90909"},
      {"1.1", [settlement_fx_rate: "0,90909090909"], "0.909091"},
      {"1.1", [settlement_amount: "1818,19", settlement_amount: "1818,18"], "0.90909"},
      {"1.1", [settlement_fx_rate: "0,90909", fees: "0,00"], "0.90909"},
      {"1.1", [settlement_fx_rate: "0,90909", settlement_fx_rate: ""], "1.1"},
      {"1.1", [notes: "checked against the statement"], "1.1"}
    ]

    outcomes =
      for {rate, typed, _stored} <- rows do
        row = overwrite!(book_in_dollars!(world), settlement_fx_rate: Decimal.new(rate))
        {saved?, ["1818.18", "1818.18", "2000", now]} = corrected(conn, row, typed)
        {rate, typed, saved? && now}
      end

    assert outcomes == rows
  end

  # User story (ADR-0053, third amendment of 2026-12-24, point 3; ADR-0015):
  # As the operator with an old trade in dollars that stores no rate, or 0,
  # I want its note, its date, its depot and its fee editable in the drawer,
  # so that a rate its own amounts give is not asked of me.
  #
  # Acceptance criteria:
  # - It opens with 0,90909, the rate 1.818,18 EUR and 2.000,00 USD give, also
  #   where only the euros or only the cash is stored. Each edit stores that
  #   rate; a fee moves the cash, no other amount changes.
  test "a trade without a rate is edited at the one its amounts give",
       %{conn: conn, world: world} do
    other = further_depot(world, "Second").depot.id
    both = ["1818.18", "2000", "0.90909"]
    euros = ["1818.18", nil, "0.90909"]

    rows = [
      {[], [notes: "checked"], ["1818.18" | both]},
      {[], [date: "2026-04-16"], ["1818.18" | both]},
      {[], [securities_account_id: other], ["1818.18" | both]},
      {[], [fees: "7"], ["1825.18" | both]},
      {[security_amount: nil], [notes: "checked"], ["1818.18" | euros]},
      {[security_amount: nil], [fees: "7"], ["1825.18" | euros]},
      {[security_amount: nil, settlement_amount: nil], [notes: "checked"],
       ["1818.18", nil, nil, "0.90909"]},
      {[security_amount: nil, settlement_amount: nil], [fees: "7"],
       ["1825.18", nil, nil, "0.90909"]}
    ]

    outcomes =
      for rate <- [nil, Decimal.new(0)], {lacks, typed, _stored} <- rows do
        row = overwrite!(book_in_dollars!(world), [settlement_fx_rate: rate] ++ lacks)
        assert settled(open_edit(conn, row)) == {"1818,18", "2000,00", "0,90909"}
        {saved?, now} = corrected(conn, row, typed)
        {lacks, typed, saved? && now}
      end

    assert outcomes == rows ++ rows
  end

  # User story (ADR-0053, third amendment of 2026-12-24, point 1; #1698):
  # As the operator with a trade in dollars whose stored cash misses its
  # settlement, 1,900.00 EUR beside 1,818.18 EUR and a fee of 5.00,
  # I want the form to say which cash it would book and which is stored, and to
  # save it when I move the trade or change a figure,
  # so that no save is refused over a field the form does not have, and no cash
  # changes unseen.
  #
  # Acceptance criteria:
  # - It opens with "Geldbetrag: 1.823,18 EUR. Gespeichert: 1.900,00 EUR.",
  #   without the second sentence where none is stored. A cash a cent off agrees
  #   and is not named.
  # - Another depot, another dollar security, a fee and an amount typed store
  #   the cash named. A note, a date or a figure typed and typed back store
  #   none, also on a trade that stores no rate.
  # - A trade without a rate that lacks an amount too is compared at the rate it
  #   gets, so its note stores the cash as well.
  test "a trade whose cash misses its settlement is moved with the cash the form names",
       %{conn: conn, world: world} do
    depot = further_depot(world, "Second").depot.id
    twin = create_security!(name: "Drawer Twin Inc.", ticker: "DTI", currency: "USD").id
    misses = [fees: "5", gross_amount: "1900"]
    none = [fees: "5", gross_amount: nil]
    sold = &[type: "sell", fees: "5", gross_amount: &1]
    no_rate = [settlement_fx_rate: nil]
    line = "Geldbetrag: 1.823,18 EUR."
    both = line <> " Gespeichert: 1.900,00 EUR."
    sale = "Geldbetrag: 1.813,18 EUR. Gespeichert: 1.813,16 EUR."

    rows = [
      {misses, both, [securities_account_id: depot], "1823.18"},
      {misses, both, [security_id: twin], "1823.18"},
      {misses, both, [fees: "7"], "1825.18"},
      {misses, both, [settlement_amount: "1818,18"], "1823.18"},
      {misses, both, [settlement_fx_rate: "0,90909"], "1823.18"},
      {misses, both, [notes: "checked"], "1900"},
      {misses, both, [date: "2026-04-16"], "1900"},
      {misses, both, [quantity: "5", quantity: "10"], "1900"},
      {none, line, [securities_account_id: depot], "1823.18"},
      {none, line, [security_id: twin], "1823.18"},
      {none, line, [notes: "checked"], nil},
      {sold.("1813.16"), sale, [securities_account_id: depot], "1813.18"},
      {sold.("1813.16"), sale, [notes: "checked"], "1813.16"},
      {sold.("1813.17"), nil, [securities_account_id: depot], "1813.17"},
      {misses ++ no_rate, both, [notes: "checked"], "1900"},
      {misses ++ no_rate, both, [securities_account_id: depot], "1823.18"},
      {misses ++ no_rate ++ [security_amount: nil], both, [notes: "checked"], "1823.18"}
    ]

    outcomes =
      for {stored, _line, typed, _cash} <- rows do
        row = overwrite!(book_in_dollars!(world), Enum.map(stored, &decimal/1))
        view = open_edit(conn, row)
        line = if has_element?(view, @cash_line), do: text(view, @cash_line)
        {saved?, [cash, "1818.18" | _rest]} = corrected(conn, row, typed)
        {stored, line, typed, if(saved?, do: cash, else: :refused)}
      end

    assert outcomes == rows
  end

  # User story (ADR-0053, third amendment of 2026-12-24, point 4; #1700):
  # As the operator with a yen trade that stores the cash of its statement
  # beside a rate rounded to four places,
  # I want the drawer to send the two amounts it shows with a corrected fee,
  # so that the save is not refused for want of figures I have before me.
  #
  # Acceptance criteria:
  # - 100 at 3,012 JPY for 1,850.00 EUR at 0.0061, which gives 1,837.32. A fee
  #   of 5 and another side store both amounts beside the rate.
  # - The euros typed again store the rate the form shows with them. A note, a
  #   date, another depot and another security in yen leave the cash, the rate
  #   and the amounts as they are stored.
  # - A cash the rate does not explain, 1,900.00, is refused with a fee on the
  #   rate, a field the form has.
  test "a yen trade beside a rounded rate is saved with the amounts the form shows",
       %{conn: conn, world: world} do
    depot = further_depot(world, "Second").depot.id
    yen = create_security!(name: "Larchwood Test KK", ticker: "LTK", currency: "JPY")
    twin = create_security!(name: "Alder Test KK", ticker: "ATK", currency: "JPY").id
    kept = ["1850", nil, nil, "0.0061"]
    amounts = ["1850", "301200", "0.0061"]

    rows = [
      {[notes: "checked"], kept},
      {[date: "2026-04-16"], kept},
      {[securities_account_id: depot], kept},
      {[security_id: twin], kept},
      {[fees: "5"], ["1855" | amounts]},
      {[type: "sell", fees: "5"], ["1845" | amounts]},
      {[settlement_amount: "1850,00"], ["1850", nil, nil, "0.006142"]}
    ]

    book = fn cash ->
      fields = [currency_code: "JPY", quantity: "100", price: "3012", security_id: yen.id]
      fields = fields ++ [settlement_amount: nil, security_amount: nil, gross_amount: "1837.32"]
      row = book_in_dollars!(world, fields ++ [settlement_fx_rate: "0.0061"])
      overwrite!(row, gross_amount: Decimal.new(cash))
    end

    outcomes =
      for {typed, _stored} <- rows do
        {saved?, now} = corrected(conn, book.("1850"), typed)
        {typed, if(saved?, do: now, else: :refused)}
      end

    assert outcomes == rows

    view = open_edit(conn, book.("1900"))
    change(view, :fees, "5")
    save(view)

    assert text(view, "#tx-error-settlement_fx_rate") ==
             "passt nicht zu den beiden Abrechnungsbeträgen — erwartet 0,006308"
  end

  defp decimal({:type, type}), do: {:type, type}
  defp decimal({field, value}), do: {field, value && Decimal.new(value)}
end
