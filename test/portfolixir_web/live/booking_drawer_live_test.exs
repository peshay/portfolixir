defmodule PortfolixirWeb.BookingDrawerLiveTest do
  # The booking drawer of the transactions page: how it opens, books, refuses
  # and closes, and a trade corrected in it. Its cash kinds are
  # booking_drawer_cash_kinds_live_test, a trade settled in another currency
  # transaction_settlement_form_test, the cash a trade stores
  # booking_drawer_stated_cash_test. Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 0,
      create_security!: 1,
      deposit!: 3
    ]

  import PortfolixirWeb.BookingDrawer,
    only: [
      cancel: 1,
      change: 3,
      choices: 2,
      edit: 2,
      fields: 1,
      input: 2,
      record: 1,
      said: 1,
      save: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Ledger
  alias Portfolixir.MergeWorlds
  alias Portfolixir.Portfolios

  # User story:
  # As the maintainer opening the transactions page,
  # I want the history to fill it and the booking form to slide in beside it,
  # with every field and its label,
  # so that I read by default and record a booking with one press.
  #
  # Acceptance criteria:
  # - The page opens without a form; "Record transaction" stands in the head
  #   of the history and says that it opens a dialog, and whether it stands
  #   open.
  # - The drawer is a dialog named by its title, a sheet below 720 px, and
  #   names the event its Escape sends. It holds the trade's nine fields,
  #   with costs and note behind one disclosure, and no currency: the depot
  #   sets it.
  # - A benchmark is not offered as a security to book.
  # - A saved booking closes the drawer, the page says so, and the history
  #   lists it under its kind's name.
  test "the history opens alone, its control opens the drawer, a save books and closes it",
       %{conn: conn} do
    world = base_world()
    fund = create_security!()

    {:ok, _benchmark} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "World Index",
        currency_code: "EUR",
        is_benchmark: true
      })

    view = open(conn, "/transactions")
    control = "#transaction-list-panel .section-head #open-booking"

    refute has_element?(view, "#transaction-form")
    assert text(view, control) == "Record transaction"
    assert attribute(view, control, "aria-haspopup") == "dialog"
    assert attribute(view, control, "aria-expanded") == "false"

    record(view)

    assert attribute(view, control, "aria-expanded") == "true"
    assert attribute(view, "dialog.detail-pane", "id") == "booking-drawer"
    assert attribute(view, "#booking-drawer", "phx-hook") == "ModalDialog"
    assert attribute(view, "#booking-drawer", "data-close-event") == "close_booking"
    assert attribute(view, "#booking-drawer", "data-sheet-below") == "720"
    assert attribute(view, "#booking-drawer", "aria-labelledby") == "booking-drawer-title"
    assert text(view, "#booking-drawer #booking-drawer-title") == "Record transaction"

    assert fields(view) ==
             ~w(type date securities_account_id security_id quantity price fees taxes notes)

    assert texts(view, "#booking-drawer label > span") ==
             ["Type", "Date", "Books to depot", "Security", "Quantity", "Price"] ++
               ["Fees", "Taxes", "Notes"]

    assert text(view, "details#transaction-costs summary") == "Costs and note"

    assert texts(view, "details#transaction-costs label > span") == ["Fees", "Taxes", "Notes"]

    assert text(view, "[data-role='derived-currency']") ==
             "Currency is set by the selected depot."

    assert choices(view, :security_id) ==
             [{"", "Select security"}, {to_string(fund.id), "World ETF (WLD)"}]

    save(view,
      date: "2026-02-01",
      securities_account_id: world.depot.id,
      security_id: fund.id,
      quantity: "2",
      price: "50"
    )

    assert [%{type: "buy"}] = Ledger.list_transactions()
    refute has_element?(view, "#booking-drawer")
    assert attribute(view, control, "aria-expanded") == "false"
    assert said(view) == "Transaction recorded"
    assert "Buy" in texts(view, "#transaction-list tbody tr td")
  end

  # User story:
  # As the maintainer who saves a booking with a field left blank,
  # I want the field itself marked and tied to its message, and the rest of
  # what I typed kept,
  # so that a screen reader says the error on the field and I correct one
  # figure.
  #
  # Acceptance criteria:
  # - The drawer stays open and nothing is booked; the blank quantity is
  #   marked invalid and names its message, the page names it too.
  # - The price is not marked and keeps its figure.
  # - The mark goes with the next change.
  test "a refused save marks the field, ties it to its message and keeps the draft",
       %{conn: conn} do
    world = base_world()
    fund = create_security!()
    quantity = "#booking-drawer input[name='transaction[quantity]']"
    price = "#booking-drawer input[name='transaction[price]']"

    view = conn |> open("/transactions") |> record()

    save(view,
      date: "2026-02-01",
      securities_account_id: world.depot.id,
      security_id: fund.id,
      quantity: "",
      price: "50"
    )

    assert Ledger.list_transactions() == []
    assert attribute(view, quantity, "aria-invalid") == "true"
    assert attribute(view, quantity, "aria-describedby") == "tx-error-quantity"
    assert text(view, "#tx-error-quantity") == "can't be blank"
    assert said(view) == "Quantity can't be blank"

    assert attribute(view, price, "aria-invalid") == nil
    assert input(view, :price) == "50"

    change(view, :quantity, "2")
    assert attribute(view, quantity, "aria-invalid") == nil
  end

  # User story:
  # As the maintainer who closes the drawer without saving,
  # I want its draft gone, also the one of a booking I was correcting,
  # so that the next booking starts blank and nothing I gave up is saved.
  #
  # Acceptance criteria:
  # - "Cancel", and the event the dialog's Escape sends, close the drawer;
  #   opened again, the form is blank.
  # - After a cancelled edit the drawer records a new booking, and the
  #   booking is as it was.
  test "a closed drawer discards its draft", %{conn: conn} do
    world = base_world()
    buy = buy!(world, create_security!(), quantity: "10", price: "100", date: ~D[2026-01-05])
    title = "#booking-drawer-title"

    view = conn |> open("/transactions") |> record() |> change(:quantity, "7")
    assert input(view, :quantity) == "7"

    cancel(view)
    refute has_element?(view, "#booking-drawer")

    record(view)
    assert input(view, :quantity) == nil

    change(view, :quantity, "7")
    render_hook(view, "close_booking", %{})
    refute has_element?(view, "#booking-drawer")
    assert attribute(view, "#open-booking", "aria-expanded") == "false"

    edit(view, buy)
    assert {text(view, title), input(view, :quantity)} == {"Edit transaction", "10"}

    view |> change(:quantity, "12") |> cancel()
    refute has_element?(view, "#booking-drawer")

    record(view)
    assert {text(view, title), input(view, :quantity)} == {"Record transaction", nil}
    assert input(view, :date) == nil
    assert_decimal(Ledger.get_transaction(buy.id).quantity, "10")
  end

  # User story:
  # As the maintainer of a new instance without an account,
  # I want the page to say what a booking needs instead of a form that can
  # only refuse,
  # so that I open an account first.
  test "without an account to book on there is no control, only the way to one", %{conn: conn} do
    view = open(conn, "/transactions")

    refute has_element?(view, "#open-booking")
    refute has_element?(view, "#booking-drawer")
    assert has_element?(view, "#transaction-setup-empty a[href='/portfolios']")
  end

  # User story:
  # As the maintainer with a depot and no security yet,
  # I want the form to say that a security comes first and take me there,
  # so that I do not fill in a form whose security list is empty.
  test "without a security the drawer names what is missing and where it is created",
       %{conn: conn} do
    base_world()
    view = conn |> open("/transactions") |> record()

    refute "security_id" in fields(view)

    assert text(view, "#transaction-no-securities") ==
             "No securities yet. Create a security first"

    assert has_element?(view, "#transaction-no-securities a[href='/securities']")
  end

  # User story:
  # As a German-speaking maintainer,
  # I want the drawer in my language,
  # so that no English word stands in it.
  test "the drawer reads German on a German page", %{conn: conn} do
    base_world()
    create_security!()
    view = conn |> german() |> open("/transactions") |> record()

    assert text(view, "#booking-drawer-title") == "Transaktion erfassen"

    assert texts(view, "#booking-drawer label > span") ==
             ["Typ", "Datum", "Bucht auf Depot", "Wertpapier", "Stückzahl", "Preis"] ++
               ["Gebühren", "Steuern", "Notizen"]

    assert text(view, "details#transaction-costs summary") == "Kosten und Notiz"
    assert text(view, "#booking-cancel") == "Abbrechen"
  end

  # User story:
  # As the operator booking in the drawer,
  # I want it to book the kinds it offers and no other, whatever is sent,
  # so that a split, which re-bases a security's prices for every portfolio,
  # goes through the split's own checks, and a booking with two accounts is
  # never booked by a form that names one.
  #
  # Acceptance criteria:
  # - The drawer offers buy, sell and the seven cash kinds, by name.
  # - A save that carries a split or a cash transfer between two accounts
  #   is refused on its kind; nothing is stored and the drawer stays.
  test "the drawer books the kinds it offers and no other", %{conn: conn} do
    world = base_world()
    second = add_depot(world.portfolio, cash_name: "Savings", depot_name: "Second Depot")
    fund = create_security!()

    view = conn |> open("/transactions") |> record()

    assert choices(view, :type) == [
             {"buy", "Buy"},
             {"sell", "Sell"},
             {"dividend", "Dividend"},
             {"interest", "Interest"},
             {"deposit", "Deposit"},
             {"removal", "Removal"},
             {"fee", "Fee"},
             {"tax", "Tax"},
             {"tax_refund", "Tax refund"}
           ]

    unoffered = [
      %{
        "type" => "split",
        "security_id" => to_string(fund.id),
        "split_ratio_numerator" => "3",
        "split_ratio_denominator" => "1"
      },
      %{
        "type" => "cash_transfer",
        "cash_account_id" => to_string(world.cash.id),
        "counter_cash_account_id" => to_string(second.cash.id),
        "gross_amount" => "100"
      }
    ]

    for fields <- unoffered do
      render_submit(view, "save_transaction", %{
        "transaction" =>
          Map.merge(fields, %{
            "portfolio_id" => to_string(world.portfolio.id),
            "date" => "2026-02-01",
            "currency_code" => "EUR"
          })
      })

      assert {fields["type"], Ledger.list_transactions()} == {fields["type"], []}
      assert said(view) =~ "Type is invalid"
      assert has_element?(view, "#booking-drawer")
    end
  end

  # User story:
  # As the maintainer with depots in two portfolios,
  # I want to choose the depot alone,
  # so that the booking lands in its portfolio, on its cash account and in
  # that account's currency, without a field for any of them.
  #
  # Acceptance criteria:
  # - Both portfolios' depots are offered, each with its cash account.
  # - The depot chosen stays chosen and names its currency; the buy is
  #   booked there.
  test "the chosen depot sets the portfolio, the cash account and the currency",
       %{conn: conn} do
    alpha = base_world(name: "Alpha", depot_name: "Alpha Depot", cash_name: "Alpha Cash")

    beta =
      base_world(name: "Beta", currency: "USD", depot_name: "Beta Depot", cash_name: "Beta Cash")

    fund = create_security!(currency: "USD")
    view = conn |> open("/transactions") |> record()

    assert choices(view, :securities_account_id) == [
             {"", "Select depot"},
             {to_string(alpha.depot.id), "Alpha Depot (Alpha Cash)"},
             {to_string(beta.depot.id), "Beta Depot (Beta Cash)"}
           ]

    change(view, :securities_account_id, beta.depot.id)
    assert text(view, "[data-role='derived-currency']") == "Currency: USD"

    save(view, date: "2026-02-01", security_id: fund.id, quantity: "3", price: "100")

    assert [booked] = Ledger.list_transactions()
    assert booked.portfolio_id == beta.portfolio.id
    assert booked.securities_account_id == beta.depot.id
    assert booked.cash_account_id == beta.cash.id
    assert booked.currency_code == "USD"
  end

  # User story:
  # As the maintainer typing figures as my statement prints them,
  # I want them stored exactly, with the costs I left alone at zero,
  # so that the booking is the statement's.
  test "the figures typed are the figures stored", %{conn: conn} do
    world = base_world()
    fund = create_security!()

    #  typed                                                      stored: quantity, price, fees, taxes
    rows = [
      {[quantity: "2", price: "50"], ~w(2 50 0 0)},
      {[quantity: "2", price: "50", fees: "3.50", taxes: "1.20"], ~w(2 50 3.5 1.2)},
      {[quantity: "2,5", price: "100,50", fees: "1,25"], ~w(2.5 100.5 1.25 0)}
    ]

    view = open(conn, "/transactions")
    trade = [date: "2026-02-01", securities_account_id: world.depot.id, security_id: fund.id]

    stored =
      for {typed, _stored} <- rows do
        booked = MapSet.new(Ledger.list_transactions(), & &1.id)
        view |> record() |> save(trade ++ typed)
        [new] = Enum.reject(Ledger.list_transactions(), &(&1.id in booked))

        {typed, Enum.map([new.quantity, new.price, new.fees, new.taxes], &digits/1)}
      end

    assert stored == rows
  end

  # User story:
  # As a German-speaking maintainer whose booking is refused,
  # I want one sentence that names every field by its label with the reason,
  # so that I never read a column's name, and a page opened before a change
  # elsewhere tells me what changed.
  #
  # Acceptance criteria:
  # - A trade without its depot, security and date and with negative costs
  #   names all five, and no cash account: the drawer has no field for it.
  # - A depot deleted since the page was opened does not exist.
  # - A save the form never sends, from an outdated page, is refused the
  #   same way: a kind there is not with half a currency, and a cash kind
  #   without its fields.
  # - Each reason follows a German label; nothing is booked.
  #
  # Finding, as it stands (S3): the trade without its fields also names
  # "Währung" and "Portfolio", which the drawer has no field for.
  test "a refused save names every field in the page's language", %{conn: conn} do
    world = base_world()
    gone = add_depot(world.portfolio, cash_name: "Second Cash", depot_name: "Second Depot")
    fund = create_security!()

    view = conn |> german() |> open("/transactions") |> record()
    {:ok, _} = Portfolios.delete_securities_account(Actor.owner_ui(), gone.depot)

    trade = [
      date: "2026-01-05",
      security_id: fund.id,
      quantity: "2",
      price: "10",
      fees: "0",
      taxes: "0"
    ]

    push = fn fields ->
      render_submit(view, "save_transaction", %{
        "transaction" => Map.put(fields, "date", "2026-01-05")
      })
    end

    refusals = [
      {"a trade without its fields",
       fn -> save(view, quantity: "2", price: "10", fees: "-1", taxes: "-1") end,
       [
         "Depot darf nicht leer sein",
         "Wertpapier darf nicht leer sein",
         "Datum darf nicht leer sein",
         "Gebühren muss größer oder gleich 0 sein",
         "Steuern muss größer oder gleich 0 sein"
       ]},
      {"a depot deleted since",
       fn -> save(view, [securities_account_id: gone.depot.id] ++ trade) end,
       ["Depot existiert nicht"]},
      {"a kind there is not",
       fn ->
         push.(%{"type" => "bogus", "currency_code" => "EU", "quantity" => "1", "price" => "1"})
       end, ["Typ ist ungültig", "Währung muss genau 3 Zeichen lang sein"]},
      {"a cash kind without its fields", fn -> push.(%{"type" => "dividend"}) end,
       [
         "Verrechnungskonto darf nicht leer sein",
         "Betrag darf nicht leer sein",
         "Wertpapier darf nicht leer sein"
       ]}
    ]

    for {name, save, reasons} <- refusals do
      save.()
      said = view |> said() |> String.split("; ")

      unsaid = Enum.reject(reasons, fn reason -> Enum.any?(said, &(&1 =~ ~r/^#{reason}/)) end)
      assert {name, unsaid} == {name, []}

      assert {name, Enum.reject(said, &(&1 =~ ~r/^\p{Lu}\p{Ll}+ /u))} == {name, []}

      account? = Enum.any?(said, &(&1 =~ "Verrechnungskonto"))
      assert {name, account?} == {name, name == "a cash kind without its fields"}
    end

    assert Ledger.list_transactions() == []
  end

  # User story:
  # As the maintainer who booked a trade with a wrong figure,
  # I want to correct it from its row,
  # so that a correction needs neither the API nor a second booking.
  #
  # Acceptance criteria:
  # - "Edit" opens the drawer with the booking's figures; it offers buy and
  #   sell, since another kind is another booking.
  # - It says in plain words, in the page's language, what a correction does
  #   and that the journal records it.
  # - A refused correction keeps the drawer and what I typed, and leaves the
  #   booking as it was.
  # - A saved one changes the booking in place, and the holding follows.
  test "a trade is corrected in place from its row", %{conn: conn} do
    world = base_world()
    fund = create_security!()
    deposit!(world, "10000", ~D[2026-01-01])
    buy = buy!(world, fund, quantity: "10", price: "100", date: ~D[2026-01-05])

    view = open(conn, "/transactions")
    refute has_element?(view, "#booking-drawer")

    edit(view, buy)
    assert text(view, "#booking-drawer-title") == "Edit transaction"
    assert choices(view, :type) == [{"buy", "Buy"}, {"sell", "Sell"}]

    assert for(field <- [:date, :quantity, :price], do: input(view, field)) ==
             ["2026-01-05", "10", "100"]

    for {page, says} <- [
          {view,
           "Corrects the booking in place; the derived holdings follow, and the journal " <>
             "records the change."},
          {conn |> german() |> open("/transactions") |> edit(buy),
           "Korrigiert die Buchung an Ort und Stelle; die abgeleiteten Bestände folgen, und " <>
             "das Journal hält die Änderung fest."}
        ] do
      assert text(page, "#booking-drawer .detail-pane-sub") == says
    end

    save(view, quantity: "-1")
    assert input(view, :quantity) == "-1"
    assert text(view, "#tx-error-quantity") == "must be greater than 0"
    assert_decimal(Ledger.get_transaction(buy.id).quantity, "10")

    save(view, quantity: "12")
    refute has_element?(view, "#booking-drawer")
    assert said(view) == "Transaction updated"
    assert Ledger.count_transactions() == 2
    assert_decimal(Ledger.get_transaction(buy.id).quantity, "12")
    assert [holding] = Ledger.holdings_for_portfolio(world.portfolio.id)
    assert_decimal(holding.quantity, "12")
  end

  # User story (docs/handbook/transactions.md, "Correcting a booking"):
  # As the maintainer who booked a trade to the wrong depot,
  # I want its correction to move the cash with the depot, as a new booking
  # takes the chosen depot's cash account,
  # so that both cash balances are right without a field the drawer does not
  # show.
  #
  # Acceptance criteria:
  # - A buy of 10 at 100 moved to another depot of its portfolio is paid by
  #   that depot's account, and the first has its 1,000 back.
  # - Moved on to a depot of another portfolio, it takes that portfolio too.
  test "a buy moved to another depot moves its cash along", %{conn: conn} do
    world = base_world()
    second = add_depot(world.portfolio, cash_name: "Second Cash", depot_name: "Second Depot")
    other = base_world(name: "Other", cash_name: "Other Cash", depot_name: "Other Depot")
    accounts = [world.cash, second.cash, other.cash]

    for cash <- accounts,
        do: deposit!(%{portfolio: %{id: cash.portfolio_id}, cash: cash}, "5000", ~D[2026-01-01])

    buy = buy!(world, create_security!(), quantity: "10", price: "100", date: ~D[2026-01-05])
    balances = fn -> Enum.map(accounts, &balance/1) end
    assert balances.() == ~w(4000 5000 5000)

    view = open(conn, "/transactions")

    for {portfolio, target, after_move} <- [
          {world.portfolio, second, ~w(5000 4000 5000)},
          {other.portfolio, other, ~w(5000 5000 4000)}
        ] do
      view |> edit(buy) |> save(securities_account_id: target.depot.id)

      refute has_element?(view, "#booking-drawer")
      moved = Ledger.get_transaction(buy.id)
      assert moved.securities_account_id == target.depot.id
      assert moved.cash_account_id == target.cash.id
      assert moved.portfolio_id == portfolio.id
      assert balances.() == after_move
    end
  end

  # User story (docs/handbook/transactions.md, "Correcting a booking"):
  # As the maintainer noting something on a trade an import paid from another
  # account than its depot's,
  # I want the account left as stored,
  # so that a note never moves cash.
  test "a note on a trade paid from another account leaves the account", %{conn: conn} do
    world = base_world()
    second = add_depot(world.portfolio, cash_name: "Second Cash", depot_name: "Second Depot")
    fund = create_security!()

    imported =
      MergeWorlds.import_trade!(
        "buy",
        {world.depot, second.cash},
        fund,
        {"4", "25"},
        ~D[2026-01-16]
      )

    view = conn |> open("/transactions") |> edit(imported)
    save(view, notes: "paid from the second account")

    refute has_element?(view, "#booking-drawer")
    stored = Ledger.get_transaction(imported.id)
    assert stored.notes == "paid from the second account"
    assert stored.securities_account_id == world.depot.id
    assert stored.cash_account_id == second.cash.id
    assert balance(second.cash) == "-100"
  end

  defp balance(cash), do: Ledger.cash_balances() |> Map.fetch!(cash.id) |> digits()
end
