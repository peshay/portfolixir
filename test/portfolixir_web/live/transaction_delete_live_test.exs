defmodule PortfolixirWeb.TransactionDeleteLiveTest do
  # Deleting a booking from the history (#912): the row menu's "Delete…", its
  # one confirmation, and what the page does with a booking that changed
  # meanwhile. What the dialog says for each kind is
  # transactions/booking_delete_dialog_test. Every name, figure and date is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      buy!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      cross_trade!: 3,
      security_transfer!: 6,
      split!: 3
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, text: 2, text: 3, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits

  @subject "#booking-delete-subject"
  @consequence "[data-role='booking-delete-consequence']"
  @result "#transactions-result .data-note"
  @gone "Problem That transaction no longer exists."

  setup do
    world = base_world(name: "Hauptportfolio", cash_name: "Girokonto", depot_name: "Depot 1")
    fund = create_security!(name: "Global Aktien ETF")
    buy = buy!(world, fund, quantity: "40", price: "62.50", fees: "4.90", date: ~D[2026-09-22])
    %{world: world, buy: buy}
  end

  # User story (#912):
  # As the operator who booked a transaction by mistake,
  # I want to delete it from its row in the history, after one confirmation
  # that names it and says what changes,
  # so that the correction the API and the agent could always make is mine
  # too, without a way to delete the wrong row by a slip.
  #
  # Acceptance criteria:
  # - The row menu names its row and carries "Delete…" last, in the danger
  #   colour.
  # - It opens one dialog that shows the booking as the history does and says
  #   what changes; Cancel has the focus, closes it and deletes nothing.
  # - The confirm asks nothing more: it deletes the booking under the
  #   operator's name, removes the row and says so in the page's result.
  test "the row menu's Delete… confirms once, naming the booking, and deletes it",
       %{conn: conn, buy: buy} do
    {:ok, view, _html} = live(conn, "/transactions")

    view |> element("#tx-kebab-#{buy.id}") |> render_click()
    menu = document(element(view, "#tx-row-menu-#{buy.id}"))
    assert text(menu, ".row-context-menu__caption b") == "Buy, Global Aktien ETF, 2026-09-22"
    # A no-break space holds the separator and the kind to the name.
    assert text(menu, ".row-context-menu__kind") == "\u00a0· Transaction"
    assert List.last(texts(menu, "[role='menuitem']")) == "Delete…"
    delete = node!(menu, "#tx-delete-#{buy.id}.row-context-menu__item--danger")
    assert Floki.attribute(delete, "data-confirm") == []

    view |> element("#tx-delete-#{buy.id}") |> render_click()
    refute has_element?(view, "#tx-row-menu-#{buy.id}")
    dialog = document(element(view, "dialog#booking-delete-dialog"))
    assert text(dialog, "#booking-delete-dialog-title") == "Delete transaction"

    assert text(dialog, @subject) ==
             "2026-09-22 · Buy Global Aktien ETF · Depot 1 -2,504.90 EUR 40 × 62.50 EUR"

    assert text(dialog, @consequence, sep: "") ==
             "Afterwards Depot 1 holds 40 fewer units of Global Aktien ETF, and Girokonto has " <>
               "2,504.90 EUR more. Holdings, balances, returns and trades are recomputed " <>
               "without this booking."

    assert Floki.attribute(dialog, "[autofocus]", "data-role") == ["booking-delete-cancel"]
    confirm = node!(dialog, "#booking-delete-confirm.button-danger")
    assert Floki.attribute(confirm, "data-confirm") == []

    view |> element("[data-role='booking-delete-cancel']") |> render_click()
    refute has_element?(view, "#booking-delete-dialog")
    assert Ledger.get_transaction(buy.id)

    view |> ask_delete(buy) |> confirm()

    refute has_element?(view, "#booking-delete-dialog")
    refute has_element?(view, "tr[data-transaction='#{buy.id}']")
    assert Ledger.get_transaction(buy.id) == nil

    assert result(view) ==
             "Note Transaction deleted: Buy · Global Aktien ETF · 2026-09-22."

    assert [entry] = Journal.list_entries(resource_type: "transaction", operation: :delete)
    assert {entry.actor_type, entry.resource_id} == {:owner_ui, to_string(buy.id)}
  end

  # User story (#912; ADR-0009; ADR-0015):
  # As the operator deleting one booking among those of several accounts,
  # I want the dialog to read the page's own accounts and its whole history,
  # so that it names both sides of a transfer, promises no balance a change
  # that a balance I set later overrides, and states no euros as dollars.
  #
  # Acceptance criteria:
  # - A cash transfer and a security transfer name both accounts, in the box
  #   and in the sentence.
  # - A balance set later on one account bounds that account's clause alone.
  # - A trade in dollars paid in euros reads its amount in euros beside its
  #   price in dollars.
  test "the dialog knows the other account, a balance set later and the account's currency",
       %{conn: conn, world: world, buy: buy} do
    savings = add_depot(world.portfolio, cash_name: "Tagesgeld", depot_name: "Depot 2")
    dollar = create_security!(name: "Kestrel Robotics Inc.", currency: "USD")
    fund = %{id: buy.security_id}
    stated_balance!(world.cash, "900", ~D[2026-10-01])

    in_dollars =
      cross_trade!(world, dollar,
        quantity: "8",
        price: "100",
        settled: "800",
        fees: "6",
        gross: "806",
        date: ~D[2026-10-08]
      )

    recomputed = " Holdings, balances, returns and trades are recomputed without this booking."

    rows = [
      {cash_transfer!(world, world.cash, savings.cash, "200", ~D[2026-09-10]),
       "2026-09-10 · Cash transfer Girokonto → Tagesgeld -200.00 EUR",
       "Afterwards Girokonto has 200.00 EUR more until 2026-09-30, and Tagesgeld has 200.00 " <>
         "EUR less. From the balance set on 2026-10-01 on, the balance of Girokonto stays " <>
         "unchanged."},
      {security_transfer!(world, world.depot, savings.depot, fund, "3", ~D[2026-09-25]),
       "2026-09-25 · Security transfer Global Aktien ETF · Depot 1 → Depot 2 — 3 units",
       "Afterwards Depot 1 holds 3 more units of Global Aktien ETF, and Depot 2 holds 3 fewer " <>
         "units of Global Aktien ETF."},
      {in_dollars, "2026-10-08 · Buy Kestrel Robotics Inc. · Depot 1 -806.00 EUR 8 × 100.00 USD",
       "Afterwards Depot 1 holds 8 fewer units of Kestrel Robotics Inc., and Girokonto has " <>
         "806.00 EUR more."}
    ]

    {:ok, view, _html} = live(conn, "/transactions")

    for {booking, subject, consequence} <- rows do
      ask_delete(view, booking)
      assert text(view, @subject) == subject
      assert text(view, @consequence, sep: "") == consequence <> recomputed
      view |> element("[data-role='booking-delete-cancel']") |> render_click()
    end
  end

  # User story (#912; ADR-0028 §1):
  # As the operator who booked a split with the wrong ratio,
  # I want "Delete…" on any of its rows to delete the split as the one fact
  # I booked, or nothing when it gained a row while I read,
  # so that no portfolio keeps the event, and the dialog's promise and the
  # delete never differ.
  #
  # Acceptance criteria:
  # - The confirm deletes every row of the split in one step and says so.
  # - A listed row deleted alone meanwhile: the confirm deletes the others.
  # - A row added meanwhile: the confirm deletes nothing; the dialog stays
  #   open, says the split changed and names the 3 rows; a second confirm
  #   deletes all 3.
  # - Every row gone meanwhile: the page says so.
  test "a split is deleted whole, as its dialog listed it", %{conn: conn, world: world} do
    second = base_world(name: "Sparplan-Portfolio")
    third = base_world(name: "Depot-Portfolio")
    security = create_security!(name: "Kestrel Robotik SE")
    for world <- [world, second], do: buy!(world, security, date: ~D[2026-09-01])
    rebook! = fn -> split!(security, ~D[2026-09-15], {2, 1}) end
    booked = fn -> length(Splits.booked_on(security.id, ~D[2026-09-15])) end

    ask = fn row ->
      {:ok, view, _html} = live(conn, "/transactions")
      ask_delete(view, row)
    end

    [_first, row] = rebook!.()
    view = ask.(row)
    assert text(view, "#booking-delete-confirm") == "Delete split (2 rows)"
    confirm(view)
    assert booked.() == 0

    assert result(view) ==
             "Note Split deleted: Kestrel Robotik SE · 2:1 · 2026-09-15, 2 rows."

    [_first, row] = rebook!.()
    view = ask.(row)
    {:ok, _deleted} = Ledger.delete_transaction(agent(), row)
    confirm(view)
    assert booked.() == 0
    assert result(view) =~ "Split deleted: Kestrel Robotik SE · 2:1 · 2026-09-15"

    [row, _second] = rebook!.()
    view = ask.(row)
    buy!(third, security, date: ~D[2026-09-03])
    rebook!.()
    confirm(view)
    assert booked.() == 3

    assert text(view, "[data-role='booking-delete-changed']") ==
             "Attention The split changed while this dialog was open. Nothing was deleted; " <>
               "the dialog now shows the new state."

    assert text(view, @subject <> " .phone-row__figure2") == "3 rows"
    assert text(view, "#booking-delete-confirm") == "Delete split (3 rows)"
    confirm(view)
    assert booked.() == 0
    refute has_element?(view, "#booking-delete-dialog")

    [row | _] = rebook!.()
    view = ask.(row)
    {:ok, _deleted} = Splits.delete_split(agent(), Ledger.get_transaction(row.id))
    confirm(view)
    refute has_element?(view, "#booking-delete-dialog")
    assert result(view) == @gone
  end

  # User story (#912):
  # As the operator deleting a booking the agent or another tab changed or
  # deleted after the history loaded,
  # I want the dialog built from the booking as it is stored now, and a
  # booking that is gone said to be gone,
  # so that it never names figures that no longer stand, and nothing else is
  # deleted.
  #
  # Acceptance criteria:
  # - A booking changed since opens the dialog with its stored figures.
  # - A booking gone before "Delete…" opens no dialog; one gone before the
  #   confirm closes it. Both times the page says so and drops the row.
  test "a booking changed or deleted meanwhile is read as stored now",
       %{conn: conn, buy: buy} do
    {:ok, view, _html} = live(conn, "/transactions")
    {:ok, other, _html} = live(conn, "/transactions")
    {:ok, _changed} = Ledger.update_transaction(agent(), buy, %{quantity: "50"})

    ask_delete(view, buy)
    assert text(view, @subject <> " .phone-row__figure2") == "50 × 62.50 EUR"
    assert text(view, @consequence) =~ "Afterwards Depot 1 holds 50 fewer units"

    other |> element("#tx-kebab-#{buy.id}") |> render_click()
    {:ok, _deleted} = Ledger.delete_transaction(agent(), Ledger.get_transaction(buy.id))
    confirm(view)
    other |> element("#tx-delete-#{buy.id}") |> render_click()

    for view <- [view, other] do
      refute has_element?(view, "#booking-delete-dialog")
      refute has_element?(view, "tr[data-transaction='#{buy.id}']")
      assert result(view) == @gone
    end
  end

  # User story (#912):
  # As the operator holding two securities of the same name,
  # I want the delete dialog and its result to name the one I chose with its
  # ISIN, as the row's kebab does,
  # so that I can tell which twin's booking I am deleting.
  #
  # Acceptance criteria:
  # - A twin's booking and a twin's split carry the ISIN, a security with a
  #   unique name does not.
  test "a twin security is named with its ISIN", %{conn: conn, world: world, buy: buy} do
    twin = create_security!(name: "Kestrel Robotik SE", ticker: "KRS", isin: "DE000SYN0A17")
    other = create_security!(name: "Kestrel Robotik SE", ticker: "KRS", isin: "DE000SYN0B24")
    buy!(world, other, date: ~D[2026-09-10])
    twin_buy = buy!(world, twin, quantity: "10", price: "80", date: ~D[2026-09-10])
    [split] = split!(twin, ~D[2026-09-15], {2, 1})

    {:ok, view, _html} = live(conn, "/transactions")

    for {booking, names} <- [
          {buy, "Global Aktien ETF · Depot 1"},
          {split, "Kestrel Robotik SE · DE000SYN0A17"},
          {twin_buy, "Kestrel Robotik SE · DE000SYN0A17 · Depot 1"}
        ] do
      ask_delete(view, booking)
      assert text(view, @subject <> " .phone-row__ids") == names
    end

    confirm(view)

    assert result(view) ==
             "Note Transaction deleted: Buy · Kestrel Robotik SE · DE000SYN0A17 · 2026-09-10."
  end

  # User story (#912; UX-DR26):
  # As the operator reading in a drawer that its booking cannot be corrected
  # here,
  # I want the way to delete it right there,
  # so that the limit the drawer states comes with its remedy.
  #
  # Acceptance criteria:
  # - A split's help line and a transfer's each carry the delete as a button;
  #   it closes the drawer and opens the booking's own delete dialog, never
  #   a dialog from a dialog.
  test "a drawer's help line opens the booking's delete", %{conn: conn, world: world} do
    savings = add_depot(world.portfolio, cash_name: "Tagesgeld")
    transfer = cash_transfer!(world, world.cash, savings.cash, "1500", ~D[2026-09-03])
    security = create_security!(name: "Kestrel Robotik SE")
    buy!(world, security, date: ~D[2026-09-01])
    [split] = split!(security, ~D[2026-09-15], {2, 1})

    {:ok, view, _html} = live(conn, "/transactions")

    for {booking, help, button, title, subject} <- [
          {split, "A wrong split is deleted and then recorded again", "Delete split…",
           "Delete split", "2026-09-15 · Split"},
          {transfer, "corrected over the API or MCP, or it is deleted and booked again there",
           "Delete…", "Delete transaction", "2026-09-03 · Cash transfer"}
        ] do
      choose(view, booking, "edit")
      assert text(view, "#booking-edit-help") =~ help
      view |> element("#booking-edit-help button.link-button", button) |> render_click()

      refute has_element?(view, "#booking-drawer")
      assert text(view, "dialog#booking-delete-dialog h2") == title
      assert text(view, @subject <> " .phone-row__name") == subject
      view |> element("[data-role='booking-delete-cancel']") |> render_click()
    end
  end

  # User story (#912):
  # As a German-reading operator,
  # I want the menu, the dialog and the result in my language,
  # so that the delete reads the same as every other screen.
  test "the delete reads German from the menu to the result", %{conn: conn, buy: buy} do
    {:ok, view, _html} = live(german(conn), "/transactions")

    view |> element("#tx-kebab-#{buy.id}") |> render_click()
    assert text(view, "#tx-delete-#{buy.id}") == "Löschen…"
    view |> element("#tx-delete-#{buy.id}") |> render_click()

    assert text(view, "#booking-delete-dialog-title") == "Transaktion löschen"
    assert text(view, @subject <> " .phone-row__name") == "22.09.2026 · Kauf"
    assert text(view, "#booking-delete-confirm") == "Transaktion löschen"
    confirm(view)

    assert result(view) ==
             "Hinweis Transaktion gelöscht: Kauf · Global Aktien ETF · 22.09.2026."
  end

  # User story (the closing act of Sprint 26):
  # As the operator deleting a booking while the privacy mode is on,
  # I want the dialog's box and its sentence to draw every figure as a bar,
  # so that the dialog keeps the mode and says what changes all the same.
  #
  # Acceptance criteria:
  # - The amount, the size and the sentence's quantity and amount are bars:
  #   no digit of theirs is on the page, and no stand-in text.
  test "the privacy mode draws the dialog's figures as bars", %{conn: conn, buy: buy} do
    {:ok, view, _html} =
      live(put_preference_cookie(conn, "portfolixir_privacy", "on"), "/transactions")

    ask_delete(view, buy)

    for {place, bars, words} <- [
          {@subject <> " .phone-row__figure", 1, "EUR"},
          {@subject <> " .phone-row__figure2", 2, "× EUR"},
          {@consequence, 2,
           "Afterwards Depot 1 holds fewer units of Global Aktien ETF, and Girokonto has EUR " <>
             "more. Holdings, balances, returns and trades are recomputed without this booking."}
        ] do
      assert text(view, place, sep: "") == words, place
      assert length(texts(view, place <> " .pf-mask")) == bars, place
    end
  end

  # User story (#912; WCAG 2.4.3):
  # As a keyboard operator closing the delete dialog or the Edit drawer of a
  # row far down the history,
  # I want the focus back on that row's kebab, with the page where it was,
  # so that I do not lose my place.
  #
  # Acceptance criteria:
  # - The delete dialog, the trade drawer and the notes-only drawer each name
  #   the row's table and phone kebabs as where the focus returns, the
  #   history's heading as the fallback when the row is gone, and the page's
  #   result note as what a close brings into view.
  # - A drawer opened from "Record transaction" keeps its opener.
  test "the dialog and the drawers return the focus to the row's kebab",
       %{conn: conn, world: world, buy: buy} do
    savings = add_depot(world.portfolio, cash_name: "Tagesgeld")
    transfer = cash_transfer!(world, world.cash, savings.cash, "500", ~D[2026-09-04])
    {:ok, view, _html} = live(conn, "/transactions")

    for {booking, item, dialog, close} <- [
          {buy, "delete", "dialog#booking-delete-dialog", "[data-role='booking-delete-cancel']"},
          {buy, "edit", "dialog#booking-drawer:has(#transaction-form)", "#booking-cancel"},
          {transfer, "edit", "dialog#booking-drawer:has(#note-form)", nil}
        ] do
      choose(view, booking, item)

      assert Enum.map(
               ~w(data-focus-return data-focus-fallback data-focus-result),
               &attribute(view, dialog, &1)
             ) == [
               "#tx-kebab-#{booking.id}, #tx-phone-kebab-#{booking.id}",
               "#transaction-history-heading",
               "#transactions-result .data-note"
             ],
             dialog

      if close, do: view |> element(close) |> render_click()
    end

    # The result a close brings into view is on the page once there is one.
    refute has_element?(view, @result)
    view |> form("#note-form", %{"note" => %{"notes" => "per statement"}}) |> render_submit()
    assert result(view) =~ "Booking note saved"

    view |> element("#open-booking") |> render_click()
    assert attribute(view, "dialog#booking-drawer", "data-focus-return") == nil
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp ask_delete(view, booking), do: choose(view, booking, "delete")

  defp choose(view, booking, item) do
    view |> element("#tx-kebab-#{booking.id}") |> render_click()
    view |> element("#tx-#{item}-#{booking.id}") |> render_click()
    view
  end

  defp confirm(view), do: view |> element("#booking-delete-confirm") |> render_click()

  # The page's result, without its dismiss button.
  defp result(view), do: view |> text(@result) |> String.trim_trailing(" ×")
end
