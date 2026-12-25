defmodule PortfolixirWeb.TransactionNotesDrawerLiveTest do
  # "Edit" on a booking the drawer does not book: its facts read-only, its
  # note editable, and the way to correct it. The bookings the drawer books
  # are booking_drawer_live_test and booking_drawer_cash_kinds_live_test; the
  # digits of a stored figure are stored_figure/1's table in
  # transaction_management_live_test. Every name, figure and date is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 5,
      cash!: 2,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 6,
      security_transfer!: 6,
      split!: 3
    ]

  import PortfolixirWeb.BookingDrawer, only: [edit: 2, said: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Ledger

  @sub "#booking-drawer .detail-pane-sub"
  @help "#booking-edit-help"

  # Girokonto with Depot 1 and Tagesgeld with Depot 2, a cash transfer
  # between the accounts and a split of the security Depot 1 holds.
  setup do
    world = base_world(cash_name: "Girokonto", depot_name: "Depot 1")
    savings = add_depot(world.portfolio, cash_name: "Tagesgeld", depot_name: "Depot 2")
    security = create_security!(name: "Nordwind Industrie AG", ticker: "NWI")

    delivery =
      delivery!(world, "inbound_delivery", security, "5", ~D[2026-09-11], price: "41.1234")

    [split] = split!(security, ~D[2026-09-20], {2, 1})
    transfer = cash_transfer!(world, world.cash, savings.cash, "1500", ~D[2026-09-03])

    %{
      world: world,
      savings: savings,
      security: security,
      delivery: delivery,
      split: split,
      transfer: transfer
    }
  end

  # User story (#912, #1213):
  # As the operator checking a booking the history shows only in part,
  # I want the drawer to show the fields that kind stores, fixed, in the
  # words of the booking form,
  # so that I read the whole booking without deleting it, and the drawer
  # never offers a form that can only refuse.
  #
  # Acceptance criteria:
  # - No kind outside the drawer's own opens the booking form; each shows its
  #   facts and no other, every one in a disabled control.
  # - A cash kind stored in another currency than its account's, with its
  #   rate, is such a booking: a corrected amount would stand beside a stale
  #   rate. Its amount and taxes are in the account's currency. So is one that
  #   stores an amount in its security's currency (#1699), which the cash form
  #   does not show.
  # - A figure reads with the digits it was stored with, at least two places.
  test "each kind the drawer does not book shows the facts it stores, fixed",
       %{conn: conn, world: world, savings: savings, security: security} = context do
    moved =
      security_transfer!(world, world.depot, savings.depot, security, "3", ~D[2026-09-12])

    unpriced =
      delivery!(world, "outbound_delivery", security, "1", ~D[2026-09-13], [])

    dollars = [currency_code: "USD", settlement_fx_rate: "0.8", security_id: security.id]
    dividend_figures = [taxes: "8.61", settlement_amount: "39.00"] ++ dollars
    dividend = book_cash!(world, "dividend", "48.75", ~D[2026-09-26], dividend_figures)
    fee = book_cash!(world, "fee", "4.90", ~D[2026-09-27], dollars)

    beside_dollars =
      book_cash!(world, "dividend", "40.00", ~D[2026-09-28],
        security_id: security.id,
        security_amount: "50.00"
      )

    balance = stated_balance!(world.cash, "900", ~D[2026-09-30])
    named = {"Security", "Nordwind Industrie AG (NWI)"}

    view = open(conn, "/transactions")

    for {row, booking, facts} <- [
          {"a cash transfer", context.transfer,
           [
             {"Type", "Cash transfer"},
             {"Date", "2026-09-03"},
             {"From account", "Girokonto"},
             {"To account", "Tagesgeld"},
             {"Amount (EUR)", "1,500.00"}
           ]},
          {"a split", context.split,
           [
             {"Type", "Split"},
             {"Effective date", "2026-09-20"},
             named,
             {"Ratio (new:old shares)", "2:1"}
           ]},
          {"a delivery with its price", context.delivery,
           [
             {"Type", "Inbound delivery"},
             {"Date", "2026-09-11"},
             named,
             {"Depot", "Depot 1"},
             {"Quantity", "5"},
             {"Price", "41.1234"}
           ]},
          {"a delivery without a price", unpriced,
           [
             {"Type", "Outbound delivery"},
             {"Date", "2026-09-13"},
             named,
             {"Depot", "Depot 1"},
             {"Quantity", "1"}
           ]},
          {"a security transfer", moved,
           [
             {"Type", "Security transfer"},
             {"Date", "2026-09-12"},
             named,
             {"From depot", "Depot 1"},
             {"To depot", "Depot 2"},
             {"Quantity", "3"}
           ]},
          {"a set balance", balance,
           [
             {"Type", "Balance snapshot"},
             {"Date", "2026-09-30"},
             {"Cash account", "Girokonto"},
             {"Balance (EUR)", "900.00"}
           ]},
          {"a dividend in another currency", dividend,
           [
             {"Type", "Dividend"},
             {"Date", "2026-09-26"},
             named,
             {"Cash account", "Girokonto"},
             {"Amount (EUR)", "48.75"},
             {"Taxes (EUR)", "8.61"}
           ]},
          {"a dividend with an amount in its security's currency", beside_dollars,
           [
             {"Type", "Dividend"},
             {"Date", "2026-09-28"},
             named,
             {"Cash account", "Girokonto"},
             {"Amount (EUR)", "40.00"},
             {"Taxes (EUR)", "0.00"}
           ]},
          {"a fee in another currency", fee,
           [
             {"Type", "Fee"},
             {"Date", "2026-09-27"},
             named,
             {"Cash account", "Girokonto"},
             {"Amount (EUR)", "4.90"}
           ]}
        ] do
      edit(view, booking)
      assert facts(view) == facts, row
      assert has_element?(view, "dialog#booking-drawer #note-form"), row
      refute has_element?(view, "#transaction-form"), row
    end
  end

  # User story (#912):
  # As the operator who opened "Edit" to correct such a booking,
  # I want the drawer to say what it changes and which way corrects the rest,
  # so that I am told the way back that exists for this booking.
  #
  # Acceptance criteria:
  # - The sub line names the kind's limit, that only the note changes, and
  #   that the journal records the change, in plain words in both languages.
  # - The help line names the correction: over the API or by deleting and
  #   booking again there; importing again only for an imported booking; a
  #   split recorded again on the security, a balance set again under
  #   Accounts & depots. The delete stands beside it as a button.
  test "the drawer says what it changes and how the booking is corrected",
       %{conn: conn, world: world, savings: savings, split: split, transfer: transfer} do
    imported =
      overwrite!(cash_transfer!(world, world.cash, savings.cash, "48.75", ~D[2026-09-26]),
        import_hash: String.duplicate("b2", 32)
      )

    note = "only the note changes here, and the journal records the change."
    notiz = "hier ändert sich nur die Notiz, und das Journal hält die Änderung fest."
    not_booked = "The screen does not book the kind “Cash transfer”; " <> note
    nicht_gebucht = "Die Art „Umbuchung“ bucht die Oberfläche nicht; " <> notiz

    fixed =
      "The date, amounts and accounts of this booking are fixed here; the screen books buys, sells and cash bookings, not this kind. The booking is corrected over the API or MCP, or it is deleted and "

    rows = [
      {"a transfer", transfer, not_booked, nicht_gebucht, fixed <> "booked again there. Delete…"},
      {"an imported transfer", imported, not_booked, nicht_gebucht,
       fixed <> "imported again. Delete…"},
      {"a split", split, "A split is a fact about the security; " <> note,
       "Ein Split ist eine Tatsache am Wertpapier; " <> notiz,
       "The effective date, ratio and security of a booked split are fixed. A wrong split is deleted and then recorded again on the security with “Record split”. Delete split…"},
      {"a set balance", stated_balance!(world.cash, "900", ~D[2026-09-30]),
       "A balance is set under Accounts & depots; " <> note,
       "Ein Saldo wird unter Konten & Depots gesetzt; " <> notiz,
       "The date, balance and account of a set balance are fixed here. It is corrected over the API or MCP, or it is deleted and set again under Accounts & depots. Delete…"}
    ]

    english = open(conn, "/transactions")
    german = conn |> german() |> open("/transactions")

    for {row, booking, sub, german_sub, help} <- rows do
      edit(english, booking)
      assert text(english, @sub) == sub, row
      assert text(english, @help) == help, row
      assert has_element?(english, @help <> " button.link-button[phx-click='ask_delete']"), row

      edit(german, booking)
      assert text(german, @sub) == german_sub, row
    end
  end

  # User story (#912, #891):
  # As the operator annotating such a booking,
  # I want "Save note" to store the note and nothing else,
  # so that the booking never moves past the checks that booked it.
  #
  # Acceptance criteria:
  # - The result names what was saved in the page's language, so that it does
  #   not read "Note Note saved" after the result's own word.
  test "a save stores the note alone", %{conn: conn, split: split, transfer: transfer} do
    for {booking, conn, answer} <- [
          {transfer, conn, "Booking note saved"},
          {split, german(conn), "Notiz gespeichert"}
        ] do
      before = Ledger.get_transaction(booking.id)
      view = conn |> open("/transactions") |> edit(booking) |> save_note("per the bank statement")

      refute has_element?(view, "#booking-drawer"), booking.type
      assert said(view) == answer, booking.type

      assert %{Ledger.get_transaction(booking.id) | updated_at: before.updated_at} ==
               %{before | notes: "per the bank statement"},
             booking.type
    end
  end

  # User story (#912):
  # As the operator of a page whose notes-only drawer has no booking form,
  # I want a booking save sent to it refused,
  # so that the drawer cannot change a booking's kind or figures behind the
  # form it shows.
  test "a booking save sent to the notes-only drawer changes nothing",
       %{conn: conn, world: world, security: security, split: split, transfer: transfer} do
    view = open(conn, "/transactions")

    for booking <- [transfer, split] do
      before = Ledger.get_transaction(booking.id)
      edit(view, booking)

      render_submit(view, "save_transaction", %{
        "transaction" => %{
          "type" => "buy",
          "date" => "2026-09-04",
          "securities_account_id" => to_string(world.depot.id),
          "security_id" => to_string(security.id),
          "quantity" => "10",
          "price" => "1"
        }
      })

      assert has_element?(view, "#note-form"), booking.type
      assert Ledger.get_transaction(booking.id) == before, booking.type
    end
  end

  # User story (#1333):
  # As the operator whose agent opened an account and booked on it while my
  # transaction screen stood open,
  # I want "Edit" on that booking to open its facts anyway,
  # so that an account the page has not loaded yet never breaks the drawer.
  #
  # Acceptance criteria:
  # - The account the page knows reads by its name, the one it has not loaded
  #   as a dash.
  test "an account the page has not loaded reads as a dash", %{conn: conn, world: world} do
    view = open(conn, "/transactions")
    late = cash!(world.portfolio, "Festgeld")
    transfer = cash_transfer!(world, world.cash, late, "200", ~D[2026-09-04])

    # The page holds no row of the booking yet, so no menu to open.
    render_click(view, "edit_transaction", %{"id" => to_string(transfer.id)})

    assert facts(view) == [
             {"Type", "Cash transfer"},
             {"Date", "2026-09-04"},
             {"From account", "Girokonto"},
             {"To account", "—"},
             {"Amount (EUR)", "200.00"}
           ]
  end

  # User story (#891):
  # As the operator whose note was refused,
  # I want the text I typed kept in the drawer,
  # so that a refusal names what to correct, never what to type again.
  test "a refused note keeps what was typed and marks the field",
       %{conn: conn, split: split} do
    typed = "typed " <> String.duplicate("x", 10_001)
    view = conn |> open("/transactions") |> edit(split) |> save_note(typed)

    assert text(view, "#note-form textarea[aria-invalid='true']") == typed
    assert has_element?(view, "#note-form #tx-error-notes")
    assert Ledger.get_transaction(split.id).notes == split.notes
  end

  # User story:
  # As the operator editing the note of a booking stored before invisible
  # characters were refused,
  # I want the drawer to mark them as the booking drawer does,
  # so that its only editable field does not hide what the agent reads.
  #
  # Acceptance criteria:
  # - Such a note stands above its field with the characters spelled out, and
  #   the drawer says how it becomes clean. A clean note has no such mark.
  test "a stored note's invisible characters are marked", %{conn: conn, split: split} do
    marked = "#note-form [data-role='invisible-text-note']"
    view = conn |> open("/transactions") |> edit(split)
    refute has_element?(view, marked)

    overwrite!(split, notes: "Split per notice\u200B of the bank\u{E0041}")
    view = conn |> open("/transactions") |> edit(split)

    assert text(view, marked) =~ "The text contains 2 invisible characters."
    assert text(view, marked) =~ "Typed in anew, it is clean."
    assert text(view, marked) =~ "Split per notice[U+200B] of the bank[U+E0041]"
  end

  defp save_note(view, note) do
    view |> form("#note-form", note: %{notes: note}) |> render_submit()
    view
  end

  # Each fact's label with what its disabled control holds.
  defp facts(view) do
    for fact <- view |> document() |> Floki.find("#booking-facts label") do
      value =
        case Floki.attribute(fact, "input[disabled]", "value") do
          [value] -> value
          [] -> text(fact, "select[disabled] option[selected]")
        end

      {text(fact, "span"), value}
    end
  end
end
