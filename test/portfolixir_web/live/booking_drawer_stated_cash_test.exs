defmodule PortfolixirWeb.BookingDrawerStatedCashTest do
  # ADR-0053, amendment of 2026-11-02 (#1371; board
  # ux-design-2026-11-02-sprint23/02 ①a): the booking drawer shows the cash
  # of a buy or sell that stores it and has no settlement legs, prefills it
  # with what changed figures derive, and saves what the field states. Risk
  # tier (ADR-0036): every stored figure is pinned with an exact Decimal.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures, only: [base_world: 1, buy!: 3, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  @note "Menge, Preis, Gebühren, Steuern oder Kauf/Verkauf geändert: Der Betrag folgt nicht von selbst. " <>
          "Vorgeschlagen sind 816,00 = 10 × 81,00 + 5,00 + 1,00. Speichern übernimmt, was im " <>
          "Feld steht — den abgerechneten Betrag eintragen, wenn er abweicht."

  # Synthetic figures only (#1371's example): an imported buy, 10 at 80.00
  # EUR, fees 5.00, taxes 1.00, its cash 806.00 as the file stated it.
  setup do
    world = base_world(name: "Drawer Cash", cash_name: "DC Cash", depot_name: "DC Depot")
    security = create_security!(name: "Drawer Cash Co", ticker: "DCC", currency: "EUR")

    {:ok, buy} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        %{
          portfolio_id: world.portfolio.id,
          securities_account_id: world.depot.id,
          cash_account_id: world.cash.id,
          security_id: security.id,
          type: "buy",
          date: ~D[2026-04-15],
          quantity: "10",
          price: "80.00",
          fees: "5.00",
          taxes: "1.00",
          currency_code: "EUR",
          gross_amount: "806.00"
        },
        import_hash: String.duplicate("d", 64)
      )

    %{world: world, security: security, buy: buy}
  end

  defp open_edit(conn, id) do
    {:ok, view, _html} = live(conn, "/transactions?locale=de")
    render_click(view, "edit_transaction", %{"id" => to_string(id)})
    view
  end

  defp form_inputs(view) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find("#transaction-form input")
    |> Map.new(fn input ->
      {input |> Floki.attribute("name") |> List.first(),
       input |> Floki.attribute("value") |> List.first()}
    end)
  end

  # The fields the browser sends: the form's inputs (the cash field among
  # them), the selects as stored, overlaid with what the operator typed.
  defp params(view, world, security, overrides) do
    view
    |> form_inputs()
    |> Enum.flat_map(fn
      {"transaction[" <> rest, value} -> [{String.trim_trailing(rest, "]"), value}]
      _other -> []
    end)
    |> Map.new()
    |> Map.merge(%{
      "type" => "buy",
      "date" => "2026-04-15",
      "securities_account_id" => to_string(world.depot.id),
      "security_id" => to_string(security.id),
      "notes" => ""
    })
    |> Map.merge(overrides)
  end

  defp change(view, world, security, field, value) do
    render_change(view, "form_changed", %{
      "_target" => ["transaction", field],
      "transaction" => params(view, world, security, %{field => value})
    })
  end

  defp submit(view, world, security, overrides \\ %{}) do
    view
    |> element("#transaction-form")
    |> render_submit(%{"transaction" => params(view, world, security, overrides)})
  end

  defp stored(id), do: Repo.get!(Transaction, id)

  defp text(view, selector) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(selector)
    |> Floki.text()
    |> String.split()
    |> Enum.join(" ")
  end

  # User story (#1371):
  # As the operator correcting the price of an imported buy in the drawer,
  # I want to see the cash it stores, prefilled with what the new figures
  # give and saved as the field states,
  # so that a typo fix never leaves the cash and the lot reading two costs,
  # and the amount the broker settled can still be entered.
  #
  # Acceptance criteria (board 02 ①a, ADR-0053 amendment of 2026-11-02):
  # - The drawer shows "Betrag (EUR)" holding the stored 806, with the help
  #   "Das Geld, das das Konto bewegt. Gespeichert: 806,00 (wie importiert)."
  #   and no attention note.
  # - A price edit to 81 prefills the field with 816,00 and shows the
  #   attention note naming the sum.
  # - Saving without touching the field stores price 81.00 and cash 816.00.
  test "the same edit in the drawer saves 816.00 unless the operator changes the field",
       %{conn: conn, world: w, security: s, buy: buy} do
    view = open_edit(conn, buy.id)

    assert has_element?(view, "#transaction-form label span", "Betrag (EUR)")
    assert form_inputs(view)["transaction[gross_amount]"] == "806"

    assert text(view, ~s([data-role="stored-cash-help"])) ==
             "Das Geld, das das Konto bewegt. Gespeichert: 806,00 (wie importiert)."

    refute has_element?(view, ~s([data-role="cash-restate"]))

    change(view, w, s, "price", "81")

    assert form_inputs(view)["transaction[gross_amount]"] == "816,00"
    assert text(view, ~s([data-role="cash-restate"])) =~ @note

    submit(view, w, s)

    row = stored(buy.id)
    assert Decimal.equal?(row.price, Decimal.new("81.00"))
    assert Decimal.equal?(row.gross_amount, Decimal.new("816.00"))
  end

  # Acceptance criteria:
  # - The field the operator overwrites with the amount settled within a
  #   cent is stored as typed.
  # - A figure off by more than its tolerance (a cent: the price the edit
  #   sets is exact) is refused with the field's own
  #   error, the expected figure in German notation, and nothing moves.
  test "the field states the cash: within its tolerance saved, beyond it refused",
       %{conn: conn, world: w, security: s, buy: buy} do
    view = open_edit(conn, buy.id)
    change(view, w, s, "price", "81")
    submit(view, w, s, %{"gross_amount" => "806,00"})

    assert text(view, "#tx-error-gross_amount") ==
             "passt nicht zu Menge × Preis, Gebühren und Steuern — erwartet 816,00"

    assert Decimal.equal?(stored(buy.id).gross_amount, Decimal.new("806.00"))
    assert Decimal.equal?(stored(buy.id).price, Decimal.new("80.00"))

    # A blank field states no cash: the ledger's first refusal, which
    # names buy/sell among the changes that need it.
    submit(view, w, s, %{"gross_amount" => ""})

    assert text(view, "#tx-error-gross_amount") ==
             "ist anzugeben, wenn sich Menge, Preis, Gebühren, Steuern oder Kauf/Verkauf " <>
               "einer Buchung ändern, die ihren Betrag speichert"

    submit(view, w, s, %{"gross_amount" => "816,01"})
    assert Decimal.equal?(stored(buy.id).gross_amount, Decimal.new("816.01"))
  end

  # Acceptance criteria (the sprint PR's closing act, #1371):
  # - The help line says "(wie importiert)" only while the journal records
  #   no change of the imported cash: a note edit keeps it, a saved price
  #   correction stating 816,00 drops it.
  test "the help line calls the cash as imported only until it is changed",
       %{conn: conn, world: w, security: s, buy: buy} do
    view = open_edit(conn, buy.id)
    submit(view, w, s, %{"notes" => "checked"})

    view = open_edit(conn, buy.id)

    assert text(view, ~s([data-role="stored-cash-help"])) ==
             "Das Geld, das das Konto bewegt. Gespeichert: 806,00 (wie importiert)."

    change(view, w, s, "price", "81")
    submit(view, w, s, %{"notes" => "checked"})
    assert Decimal.equal?(stored(buy.id).gross_amount, Decimal.new("816.00"))

    view = open_edit(conn, buy.id)

    assert text(view, ~s([data-role="stored-cash-help"])) ==
             "Das Geld, das das Konto bewegt. Gespeichert: 816,00."
  end

  # Acceptance criteria (the amendment's point 1, "on every write"; the
  # sprint PR's closing act):
  # - A cash typed alone is checked against the stored figures: 5000,00 is
  #   refused with the field's error naming 806,00 and nothing moves;
  #   806,04, within the stored price's rounding, is stored.
  test "a cash typed alone is checked against the stored figures",
       %{conn: conn, world: w, security: s, buy: buy} do
    view = open_edit(conn, buy.id)
    submit(view, w, s, %{"gross_amount" => "5000,00"})

    assert text(view, "#tx-error-gross_amount") ==
             "passt nicht zu Menge × Preis, Gebühren und Steuern — erwartet 806,00"

    assert Decimal.equal?(stored(buy.id).gross_amount, Decimal.new("806.00"))

    submit(view, w, s, %{"gross_amount" => "806,04"})
    assert Decimal.equal?(stored(buy.id).gross_amount, Decimal.new("806.04"))
  end

  # Acceptance criteria (the sprint PR's closing act): the field cleared,
  # no figure changed, sends "" and is refused with the field's own error,
  # "darf nicht leer sein"; the stored 806.00 is kept, never re-derived.
  test "a cleared cash field alone is refused and keeps the cash",
       %{conn: conn, world: w, security: s, buy: buy} do
    view = open_edit(conn, buy.id)
    submit(view, w, s, %{"gross_amount" => ""})

    assert text(view, "#tx-error-gross_amount") == "darf nicht leer sein"
    assert Decimal.equal?(stored(buy.id).gross_amount, Decimal.new("806.00"))
  end

  # Acceptance criteria:
  # - A note edit keeps the stored cash: the field sends it unchanged.
  # - A booking without a stored cash shows no cash field; its price edit
  #   saves as before.
  test "a note edit keeps the cash; a booking without one shows no field",
       %{conn: conn, world: w, security: s, buy: buy} do
    view = open_edit(conn, buy.id)
    submit(view, w, s, %{"notes" => "checked against the statement"})

    assert stored(buy.id).notes == "checked against the statement"
    assert Decimal.equal?(stored(buy.id).gross_amount, Decimal.new("806.00"))

    plain = buy!(w, s, quantity: "2", price: "50", date: ~D[2026-04-16])
    view = open_edit(conn, plain.id)

    refute Map.has_key?(form_inputs(view), "transaction[gross_amount]")
    refute has_element?(view, ~s([data-role="stored-cash-help"]))

    submit(view, w, s, %{"price" => "51", "date" => "2026-04-16"})
    assert Decimal.equal?(stored(plain.id).price, Decimal.new("51"))
    assert is_nil(stored(plain.id).gross_amount)
  end

  # A buy booked in one currency and stored with a settlement amount past
  # the stated-cash rule before #1493 (N-05): 10 at 81.00 EUR, fees 5.00,
  # taxes 1.00, cash 806.00 and settlement 800.00, inserted below the ledger
  # as the ledger checks' own tests store such a row.
  defp one_currency_row_past_the_rule!(world, security) do
    {:ok, row} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.insert!(%Transaction{
          portfolio_id: world.portfolio.id,
          securities_account_id: world.depot.id,
          cash_account_id: world.cash.id,
          security_id: security.id,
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
      end)

    row
  end

  # User story (#1493; the security review of 2026-11-11, N-05):
  # As the operator correcting a booking the cash-mismatch check lists,
  # I want the drawer to show its stored cash and save the cash I state,
  # so that the check's remedy, "State the cash in the booking form (Edit)",
  # works for a trade an update stored with a settlement amount in one
  # currency.
  #
  # Acceptance criteria (Sprint 35 L1):
  # - The drawer shows "Betrag (EUR)" holding the stored 806.
  # - Stating 816,00, the cash the figures give, stores it; the settlement
  #   amount, which converts nothing in one currency, goes with the save.
  # - A cash its figures do not give is refused with the field's own error
  #   naming 816,00, and nothing moves.
  test "a one-currency trade stored with a settlement amount saves the cash its field states",
       %{conn: conn, world: w, security: s} do
    row = one_currency_row_past_the_rule!(w, s)
    view = open_edit(conn, row.id)

    assert has_element?(view, "#transaction-form label span", "Betrag (EUR)")
    assert form_inputs(view)["transaction[gross_amount]"] == "806"

    submit(view, w, s, %{"date" => "2026-04-16", "gross_amount" => "5000,00"})

    assert text(view, "#tx-error-gross_amount") ==
             "passt nicht zu Menge × Preis, Gebühren und Steuern — erwartet 816,00"

    assert Decimal.equal?(stored(row.id).gross_amount, Decimal.new("806.00"))
    assert Decimal.equal?(stored(row.id).settlement_amount, Decimal.new("800.00"))

    submit(view, w, s, %{"date" => "2026-04-16", "gross_amount" => "816,00"})

    saved = stored(row.id)
    assert Decimal.equal?(saved.gross_amount, Decimal.new("816.00"))
    assert Decimal.equal?(saved.price, Decimal.new("81.00"))
    assert is_nil(saved.settlement_amount)
  end

  # Acceptance criteria (ADR-0053's amendment, point 1, "on every write"):
  # - Turning the buy into a sell prefills the cash the sale's figures give,
  #   10 × 80,00 − 5,00 − 1,00 = 794,00, shows the attention note with the
  #   sale's sum (the closing act: a type change is noted as a figure change
  #   is), and the save stores it.
  test "a buy turned into a sell prefills and saves the sale's cash",
       %{conn: conn, world: w, security: s, buy: buy} do
    view = open_edit(conn, buy.id)
    change(view, w, s, "type", "sell")

    assert form_inputs(view)["transaction[gross_amount]"] == "794,00"
    assert text(view, ~s([data-role="cash-restate"])) =~ "794,00 = 10 × 80,00 − 5,00 − 1,00"

    submit(view, w, s, %{"type" => "sell"})

    row = stored(buy.id)
    assert row.type == "sell"
    assert Decimal.equal?(row.gross_amount, Decimal.new("794.00"))
  end

  # Acceptance criteria (the sprint PR's closing act, #1371):
  # - A figure typed and changed back to the stored one puts the stored cash
  #   back in the field (an imported buy, 7 at 14,29 for a cash of 100,00,
  #   whose figures derive 100,03): no note, and a date-only save keeps
  #   100.00, the broker's figure, never the derived one.
  test "a figure changed and changed back puts the stored cash back",
       %{conn: conn, world: w, security: s} do
    {:ok, row} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        %{
          portfolio_id: w.portfolio.id,
          securities_account_id: w.depot.id,
          cash_account_id: w.cash.id,
          security_id: s.id,
          type: "buy",
          date: ~D[2026-04-20],
          quantity: "7",
          price: "14.29",
          currency_code: "EUR",
          gross_amount: "100.00"
        },
        import_hash: String.duplicate("e", 64)
      )

    view = open_edit(conn, row.id)
    change(view, w, s, "price", "14,3")
    assert form_inputs(view)["transaction[gross_amount]"] == "100,10"

    change(view, w, s, "price", "14,29")

    assert form_inputs(view)["transaction[gross_amount]"] == "100,00"
    refute has_element?(view, ~s([data-role="cash-restate"]))

    submit(view, w, s, %{"date" => "2026-04-21"})

    stored = stored(row.id)
    assert stored.date == ~D[2026-04-21]
    assert Decimal.equal?(stored.price, Decimal.new("14.29"))
    assert Decimal.equal?(stored.gross_amount, Decimal.new("100.00"))
  end

  # Acceptance criteria (Sprint 23's sprint PR closing act, coverage):
  # - Blank fees read as zero: 10 × 80,00 + 0,00 + 1,00 = 801,00.
  # - A price that does not read derives nothing: the field keeps 801,00.
  test "blank fees read as zero, an unreadable price leaves the field",
       %{conn: conn, world: w, security: s, buy: buy} do
    view = open_edit(conn, buy.id)
    change(view, w, s, "fees", "")
    assert form_inputs(view)["transaction[gross_amount]"] == "801,00"

    change(view, w, s, "price", "abc")
    assert form_inputs(view)["transaction[gross_amount]"] == "801,00"
  end

  # Acceptance criteria (a sell's cash is net of fees and taxes):
  # - Its note names the sum with minus signs and the prefilled figure is
  #   4 × 91,00 − 3,00 − 2,50 = 358,50.
  test "a sell's suggestion subtracts its fees and taxes",
       %{conn: conn, world: w, security: s} do
    {:ok, sell} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: s.id,
        type: "sell",
        date: ~D[2026-05-04],
        quantity: "4",
        price: "90.00",
        fees: "3.00",
        taxes: "2.50",
        currency_code: "EUR",
        gross_amount: "354.50"
      })

    view = open_edit(conn, sell.id)

    assert text(view, ~s([data-role="stored-cash-help"])) ==
             "Das Geld, das das Konto bewegt. Gespeichert: 354,50."

    render_change(view, "form_changed", %{
      "_target" => ["transaction", "price"],
      "transaction" =>
        view
        |> params(w, s, %{"price" => "91"})
        |> Map.merge(%{"type" => "sell", "date" => "2026-05-04"})
    })

    assert form_inputs(view)["transaction[gross_amount]"] == "358,50"
    assert text(view, ~s([data-role="cash-restate"])) =~ "358,50 = 4 × 91,00 − 3,00 − 2,50"
  end

  # --- S35 closing act begin ---
  # User story (the L-lane lens of Sprint 35's closing act):
  # As the operator moving an imported cross-currency buy onto the security
  # it really was, in the account's currency, in the drawer,
  # I want the drawer to show the cash it stores once the booking is one in
  # one currency, and to refuse a cash the new figures do not give,
  # so that the drawer never stores a one-currency buy whose cash and lot
  # read two costs, and the refusal names a field I can correct.
  #
  # Acceptance criteria:
  # - The buy of 10 at 80,00, fees 5,00, taxes 1,00, cash 806,00 and
  #   settlement 800,00, booked in EUR from the EUR account in a USD
  #   security, opens in the importer's account mode with no cash field.
  # - The EUR security chosen, the drawer shows "Betrag (EUR)" holding the
  #   stored 806.
  # - Saved with the price 90,00 and that cash, it is refused with the
  #   field's own error naming 906,00, the field marked invalid and its
  #   error described as the drawer's other cash refusals are (the focus
  #   stays where the operator pressed Save), and nothing is stored.
  # - The price 90 typed prefills 906,00; saved, the buy stores the EUR
  #   security, price 90 and cash 906.00, and its legs, which convert
  #   nothing in one currency, go.
  test "a cross-currency buy moved onto a security in its account's currency states its cash",
       %{conn: conn, world: w, security: eur} do
    usd = create_security!(name: "Drawer Cash Inc.", ticker: "DCU", currency: "USD")

    {:ok, cross} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: usd.id,
        type: "buy",
        date: ~D[2026-04-15],
        quantity: "10",
        price: "80.00",
        fees: "5.00",
        taxes: "1.00",
        currency_code: "EUR",
        gross_amount: "806.00",
        settlement_amount: "800.00",
        security_amount: "880.00"
      })

    view = open_edit(conn, cross.id)

    assert form_inputs(view)["transaction[settlement_mode]"] == "account"
    refute Map.has_key?(form_inputs(view), "transaction[gross_amount]")

    change(view, w, eur, "security_id", to_string(eur.id))

    assert has_element?(view, "#transaction-form label span", "Betrag (EUR)")
    assert form_inputs(view)["transaction[gross_amount]"] == "806"

    submit(view, w, eur, %{"price" => "90,00"})

    assert text(view, "#tx-error-gross_amount") ==
             "passt nicht zu Menge × Preis, Gebühren und Steuern — erwartet 906,00"

    assert has_element?(
             view,
             ~s(input[name="transaction[gross_amount]"][aria-invalid="true"]) <>
               ~s([aria-describedby="tx-error-gross_amount stored-cash-help"])
           )

    unchanged = stored(cross.id)
    assert unchanged.security_id == usd.id
    assert Decimal.equal?(unchanged.price, Decimal.new("80.00"))
    assert Decimal.equal?(unchanged.gross_amount, Decimal.new("806.00"))
    assert Decimal.equal?(unchanged.settlement_amount, Decimal.new("800.00"))

    change(view, w, eur, "price", "90")
    assert form_inputs(view)["transaction[gross_amount]"] == "906,00"

    submit(view, w, eur)

    saved = stored(cross.id)
    assert saved.security_id == eur.id
    assert saved.currency_code == "EUR"
    assert Decimal.equal?(saved.price, Decimal.new("90"))
    assert Decimal.equal?(saved.gross_amount, Decimal.new("906.00"))
    assert {saved.settlement_amount, saved.security_amount} == {nil, nil}
  end

  # --- S35 closing act end ---
end
