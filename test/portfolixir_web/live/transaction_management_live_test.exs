defmodule PortfolixirWeb.TransactionManagementLiveTest do
  # The transactions page: its history, filters and summary. The booking
  # drawer is booking_drawer_live_test, the column picker
  # column_picker_view_test, the phone's filter sheet
  # transaction_filter_sheet_test. Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DatabaseProbe, only: [capture_all_queries: 1]
  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]
  import Portfolixir.StoredRows, only: [store_deposits!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      buy!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 5,
      deposit!: 3,
      deposit!: 4,
      security_transfer!: 6,
      sell!: 3,
      split!: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  # User story:
  # As a German-speaking maintainer with a year of bookings,
  # I want the history in my language, each month under its name and the
  # count of its bookings,
  # so that no English word leaks in, and no head adds buys, deposits and
  # sales into a sum that is neither a cash flow nor a turnover.
  #
  # Acceptance criteria:
  # - The table and the phone list hold one head per month, newest first,
  #   that reads the month and "2 Transaktionen", one booking in the
  #   singular, and nothing else.
  # - The count follows a deleted booking.
  # - The chips, the closed filters, the summary and the page's subtitle
  #   read German; the summary writes its sums with their currency.
  test "a year's history reads German, each month with its count alone", %{conn: conn} do
    world = base_world()
    for month <- 1..12, do: deposit!(world, "1000", Date.new!(2026, month, 1))
    fund = create_security!(name: "World ETF")
    buy = buy!(world, fund, quantity: "2", price: "50", date: ~D[2026-03-02])

    heads = fn march ->
      ["Dezember", "November", "Oktober", "September", "August", "Juli", "Juni", "Mai", "April"]
      |> Enum.map(&"#{&1} 2026 1 Transaktion")
      |> Kernel.++(["März 2026 #{march}"])
      |> Kernel.++(["Februar 2026 1 Transaktion", "Januar 2026 1 Transaktion"])
    end

    {:ok, view, _html} = live(german(conn), "/transactions")

    assert month_heads(view) == %{
             table: heads.("2 Transaktionen"),
             phone: heads.("2 Transaktionen")
           }

    assert text(view, "#app-topbar-subtitle") == "Alle Buchungen über alle Konten und Depots"
    assert text(view, "#tx-family-account") == "Konto"
    assert texts(view, "#transaction-chips [phx-value-family='type']") == ["Kauf", "Einlage"]
    assert text(view, "#transaction-more-filters summary") == "Weitere Filter"
    assert text(view, "#transaction-summary .summary-total") == "13 Transaktionen"

    assert texts(view, "#transaction-summary .summary-type") == [
             "Kauf: 1 · 100,00 EUR",
             "Einlage: 12 · 12.000,00 EUR"
           ]

    view |> element("#tx-kebab-#{buy.id}") |> render_click()
    view |> element("#tx-delete-#{buy.id}") |> render_click()
    view |> element("#booking-delete-confirm") |> render_click()

    assert month_heads(view) == %{
             table: heads.("1 Transaktion"),
             phone: heads.("1 Transaktion")
           }
  end

  # User story (#414):
  # As a maintainer with a long transaction history,
  # I want a summary of what the list shows, its bookings under their months
  # and a chip for each kind,
  # so that I understand my transactions instead of scrolling a flat wall
  # of rows.
  #
  # Acceptance criteria:
  # - The summary counts the bookings shown, in total and per kind, with the
  #   cash each kind moved.
  # - A kind's chip narrows the list, its months and the summary.
  # - The subtitle says what the history holds, not a buy and sell journal.
  test "a kind's chip narrows the list, its months and the summary", %{conn: conn} do
    %{sale: sale, bond_buy: bond_buy, fund_buy: fund_buy} = three_trades()

    {:ok, view, _html} = live(conn, "/transactions")

    assert text(view, "#app-topbar-subtitle") == "Every booking across accounts and depots"
    assert shown(view) == [sale.id, bond_buy.id, fund_buy.id]

    assert month_heads(view).table == [
             "March 2026 1 transaction",
             "February 2026 1 transaction",
             "January 2026 1 transaction"
           ]

    assert text(view, "#transaction-summary .summary-total") == "3 transactions"

    assert texts(view, "#transaction-summary .summary-type") == [
             "Buy: 2 · 1,250.00 EUR",
             "Sell: 1 · 480.00 EUR"
           ]

    toggle(view, "type", "sell")

    assert shown(view) == [sale.id]
    assert month_heads(view).table == ["March 2026 1 transaction"]
    assert text(view, "#transaction-summary [data-role='summary-total']") == "1"
    assert texts(view, "#transaction-summary .summary-type") == ["Sell: 1 · 480.00 EUR"]
  end

  # User story (#414):
  # As a maintainer looking for a booking,
  # I want to filter the history by its security, its days and a word,
  # so that I find it without scrolling.
  #
  # Acceptance criteria:
  # - Both days of a range belong to it; a day that does not exist filters
  #   nothing.
  # - The word is found in the security's name and in the kind, in any case.
  # - The closed "More filters" says how many conditions it hides.
  # - A filter that matches nothing says so, in other words than an empty
  #   history.
  test "the filters keep the bookings that match them", %{conn: conn} do
    %{sale: sale, bond_buy: bond_buy, fund_buy: fund_buy, bond: bond} = three_trades()

    {:ok, view, _html} = live(conn, "/transactions")
    count = "#transaction-more-filters [data-role='more-filters-count']"
    assert texts(view, count) == []

    # The bond was bought on 20 February, the fund before and sold after it.
    for {row, filters, bookings, conditions} <- [
          {"a security", %{"security_id" => "#{bond.id}"}, [bond_buy], "1"},
          {"from a booking's day", %{"from" => "2026-02-20"}, [sale, bond_buy], "1"},
          {"from the day after it", %{"from" => "2026-02-21"}, [sale], "1"},
          {"to a booking's day", %{"to" => "2026-02-20"}, [bond_buy, fund_buy], "1"},
          {"to the day before it", %{"to" => "2026-02-19"}, [fund_buy], "1"},
          {"one day", %{"from" => "2026-02-20", "to" => "2026-02-20"}, [bond_buy], "2"},
          {"a day that does not exist", %{"from" => "2026-02-30"}, [sale, bond_buy, fund_buy],
           "1"},
          {"a word of the name", %{"query" => " world "}, [sale, fund_buy], "1"},
          {"a kind", %{"query" => "SELL"}, [sale], "1"},
          {"a word from a day on", %{"query" => "world", "from" => "2026-02-01"}, [sale], "2"},
          {"a word nothing holds", %{"query" => "no such word"}, [], "1"}
        ] do
      filter(view, filters)
      assert shown(view) == Enum.map(bookings, & &1.id), row
      assert texts(view, count) == [conditions], row
    end

    assert text(view, "#transaction-no-match") == "No transactions match the current filter."
    refute has_element?(view, "#transaction-list")
    refute has_element?(view, "#no-transactions")
  end

  # User story (#414):
  # As a maintainer reading the history of one cash account,
  # I want to narrow to that account with a chip and read the balance after
  # each booking,
  # so that I can follow the money down the page instead of adding it up
  # myself.
  #
  # Acceptance criteria:
  # - The chip narrows the list to the account's bookings and reads as
  #   pressed.
  # - Only then does each row show the balance it left, in the table and on
  #   the phone row, where it names its currency.
  # - The balance covers the account's whole history: a filter that hides
  #   the opening deposit does not change it, and does not release the chip.
  test "one account in view shows the balance after each booking", %{conn: conn} do
    %{cash: cash, opening: opening, buy: buy} = two_accounts()
    balances = "#transaction-list [data-role='running-balance']"
    phone_balances = "#transaction-phone-rows [data-role='running-balance']"

    {:ok, view, _html} = live(conn, "/transactions")
    assert texts(view, balances) ++ texts(view, phone_balances) == []

    toggle(view, "account", cash.id)

    assert has_element?(view, "#tx-chip-account-#{cash.id}[aria-pressed='true']")
    assert shown(view) == [buy.id, opening.id]
    assert text(view, "#transaction-summary [data-role='summary-total']") == "2"
    assert texts(view, balances) == ["800.00", "1,000.00"]
    assert texts(view, phone_balances) == ["Balance 800.00 EUR", "Balance 1,000.00 EUR"]

    filter(view, %{"from" => "2026-03-01"})
    assert shown(view) == [buy.id]
    assert texts(view, balances) == ["800.00"]
  end

  # User story (#414):
  # As a maintainer narrowing the history with several chips,
  # I want two accounts to widen the list and a kind to narrow it,
  # so that I can ask for the deposits of both accounts.
  #
  # Acceptance criteria:
  # - Chips of one family add up; chips of two families both have to match.
  test "chips of one family compose as OR, chips of two families as AND", %{conn: conn} do
    %{cash: cash, second_cash: second_cash} = accounts = two_accounts()

    {:ok, view, _html} = live(conn, "/transactions")

    toggle(view, "account", cash.id)
    toggle(view, "account", second_cash.id)
    assert shown(view) == [accounts.other.id, accounts.buy.id, accounts.opening.id]

    toggle(view, "type", "deposit")
    assert shown(view) == [accounts.other.id, accounts.opening.id]
  end

  # User story (#414):
  # As a maintainer with accounts in two currencies,
  # I want the summary to state one sum per currency,
  # so that no figure adds dollars to euros and names neither.
  #
  # Acceptance criteria:
  # - A kind's sums stand beside each other, each with its currency; a set
  #   balance is a kind of its own.
  test "the summary adds nothing across currencies", %{conn: conn} do
    world = base_world()
    names = [cash_name: "USD Cash", depot_name: "USD Depot"]
    %{cash: dollars} = add_depot(world.portfolio, [cash_currency: "USD"] ++ names)
    deposit!(world, "1000", ~D[2026-04-01])
    deposit!(%{world | cash: dollars}, "700", ~D[2026-04-01], currency: "USD")
    stated_balance!(dollars, "1850", ~D[2026-04-30])

    {:ok, view, _html} = live(conn, "/transactions")

    assert texts(view, "#transaction-summary .summary-type") == [
             "Balance snapshot: 1 · 1,850.00 USD",
             "Deposit: 2 · 1,000.00 EUR · 700.00 USD"
           ]
  end

  # User story (#913):
  # As a maintainer scanning the history,
  # I want a split's row to name its kind and to show its ratio where the
  # quantity stands,
  # so that I recognise the corporate action among the bookings.
  #
  # Acceptance criteria:
  # - The row reads "Split" and "10:1", and a dash for a price and an amount
  #   it does not have.
  test "a split's row shows its ratio where the quantity stands", %{conn: conn} do
    world = base_world()
    security = create_security!(name: "Ratio Co")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-03])
    [split] = split!(security, ~D[2026-01-10], {10, 1})

    {:ok, view, _html} = live(conn, "/transactions")

    assert ["2026-01-10", "Split", "Ratio Co", "", "10:1", "—", "—" | _menu] =
             texts(view, "#transaction-list tr[data-transaction='#{split.id}'] td")
  end

  # User story (#1084):
  # As the operator reading the history at desktop width,
  # I want a column, on by default, that names the account each booking's
  # amount moved through,
  # so that a deposit or a set balance is never a row that names nothing.
  #
  # Acceptance criteria:
  # - The default columns are Datum, Typ, Wertpapier, Konto, Stückzahl,
  #   Preis and Betrag; the picker offers "Konto" under "Buchung", ticked.
  # - The cell names the cash account, both sides of a transfer with the
  #   sender first, or the depot of a booking without cash; a split has
  #   none. Each stored name is isolated, the arrow stands outside.
  # That only the names wrap, and that the figures end at one edge, is the
  # browser's (test/browser/transactions_page_test.exs).
  test "the history names each booking's account by default", %{conn: conn} do
    world = base_world(cash_name: "Demo Cash", depot_name: "Depot 1")
    dollars = add_depot(world.portfolio, cash_currency: "USD", cash_name: "USD Settlement").cash
    savings = add_depot(world.portfolio, cash_name: "Tagesgeld", depot_name: "Depot 2")
    kestrel = create_security!(name: "Kestrel NV")

    bookings = [
      {deposit!(world, "1500", ~D[2026-08-01]), ["Demo Cash"]},
      {buy!(world, kestrel, quantity: "10", price: "24", date: ~D[2026-08-02]), ["Demo Cash"]},
      {cash_transfer!(world, world.cash, savings.cash, "200", ~D[2026-08-03]),
       ["Demo Cash", "Tagesgeld"]},
      {delivery!(world, "inbound_delivery", kestrel, "5", ~D[2026-08-04]), ["Depot 1"]},
      {security_transfer!(world, world.depot, savings.depot, kestrel, "3", ~D[2026-08-05]),
       ["Depot 1", "Depot 2"]},
      {hd(split!(kestrel, ~D[2026-08-06], {2, 1})), []},
      {stated_balance!(dollars, "1850", ~D[2026-08-07]), ["USD Settlement"]}
    ]

    {:ok, view, _html} = live(german(conn), "/transactions")
    page = document(view)

    assert texts(page, "#transaction-list thead th:not(.row-actions-head)") ==
             ["Datum", "Typ", "Wertpapier", "Konto", "Stückzahl", "Preis", "Betrag"]

    for {booking, names} <- bookings do
      row = "#transaction-list tr[data-transaction='#{booking.id}']"
      account = row <> " td[data-role='account']"
      assert text(page, account) == Enum.join(names, " → "), booking.type
      assert texts(page, account <> " bdi") == names, booking.type
    end

    view |> element("#tx-column-toggle") |> render_click()
    booking = "#tx-column-form fieldset:has(input[value='date'])"
    assert text(view, booking <> " legend") == "Buchung"
    assert has_element?(view, booking <> " input[value='account'][checked]")
  end

  # User story:
  # As the operator reading the ledger of my savings account,
  # I want a transfer into it to read as money arriving, under the names of
  # both its accounts,
  # so that the row does not say "-200,00" while the balance beside it rises
  # by 200, nor stand under the name of the account it left alone.
  #
  # Acceptance criteria:
  # - Only with the receiving account in view and not its sender does the
  #   amount read +200,00, in the table, on the phone row and in the delete
  #   dialog's box, which repeats the row; one account's balance stands
  #   beside its own side of the transfer.
  # - The phone row names the sender, an arrow and the receiver, whichever
  #   account is in view, each name isolated; a deposit names its one
  #   account.
  test "a cash transfer reads from the side of the account in view", %{conn: conn} do
    world = base_world(cash_name: "Demo Cash")
    savings = add_depot(world.portfolio, cash_name: "Tagesgeld", depot_name: "Depot 2").cash
    deposit = deposit!(world, "1000", ~D[2026-07-01])
    transfer = cash_transfer!(world, world.cash, savings, "200", ~D[2026-07-14])
    phone = &"#transaction-phone-rows li[data-transaction='#{&1.id}'] .phone-row__#{&2}"
    row = "#transaction-list tr[data-transaction='#{transfer.id}']"
    amount = row <> " [data-role='amount']"

    {:ok, view, _html} = live(german(conn), "/transactions")

    for {in_view, chip, figure, balance} <- [
          {"every account", nil, "-200,00 EUR", []},
          {"the receiver", savings, "+200,00 EUR", ["200,00"]},
          {"both", world.cash, "-200,00 EUR", []},
          {"the sender", savings, "-200,00 EUR", ["800,00"]}
        ] do
      if chip, do: toggle(view, "account", chip.id)
      assert text(view, amount) == figure, in_view
      assert texts(view, row <> " [data-role='running-balance']") == balance, in_view
      assert text(view, phone.(transfer, "figure")) == figure, in_view
      assert text(view, phone.(transfer, "ids")) == "Demo Cash → Tagesgeld", in_view
      assert texts(view, phone.(transfer, "ids") <> " bdi") == ["Demo Cash", "Tagesgeld"], in_view
    end

    assert text(view, phone.(deposit, "ids")) == "Demo Cash"

    toggle(view, "account", world.cash.id)
    toggle(view, "account", savings.id)
    view |> element("#tx-kebab-#{transfer.id}") |> render_click()
    view |> element("#tx-delete-#{transfer.id}") |> render_click()
    assert text(view, "#booking-delete-subject .phone-row__figure") == "+200,00 EUR"
  end

  # User story (#1073):
  # As the operator who imported a Portfolio Performance export,
  # I want a price the importer derived by division to read the same
  # wherever the booking stands,
  # so that 1.234,56 EUR for 17 shares does not print "72,621176" beside
  # "72,62" for the same booking.
  #
  # Acceptance criteria:
  # - The Price column, the phone row, the delete dialog's box and the
  #   security's own list of transactions read 72,6212 EUR: the figure of
  #   Format.stored_figure/1, whose rules are format_test's.
  test "a stored price reads the same on every page", %{conn: conn} do
    security = create_security!(name: "Quotient Werke AG")

    buy =
      buy!(base_world(), security, quantity: "17", price: "72.621176", date: ~D[2026-03-02])

    {:ok, view, _html} = live(german(conn), "/transactions")
    assert text(view, "#transaction-list td[data-role='price']") == "72,6212 EUR"
    assert text(view, "#transaction-phone-rows .phone-row__figure2") == "17 × 72,6212 EUR"

    view |> element("#tx-kebab-#{buy.id}") |> render_click()
    view |> element("#tx-delete-#{buy.id}") |> render_click()
    assert text(view, "#booking-delete-subject .phone-row__figure2") == "17 × 72,6212 EUR"

    {:ok, tab, _html} =
      live(german(conn), "/securities/#{security.id}?tab=transactions")

    assert text(tab, "#detail-tab-panel-transactions tbody td[data-role='price']") ==
             "72,6212 EUR"
  end

  # User story (#1517, R-011; WCAG 2.4.3 and 4.1.3):
  # As the operator of a ledger that grows for years,
  # I want the history to open with its newest hundred bookings and to load
  # the next hundred when I ask,
  # so that the page opens whatever the ledger holds, and I know how much of
  # it I see.
  #
  # Acceptance criteria:
  # - Under the newest 100 bookings stands „100 von 1.302 Transaktionen“ with the
  #   button „Weitere 100 laden“, which names the rest on the last page and
  #   then goes; the line stays and says that all are there. A list of 100 or
  #   fewer has neither.
  # - The summary and a month's count are over every booking, loaded or not,
  #   and a month cut by the page keeps one head when the rest arrives.
  # - A load hands the focus to the first booking it brought, on the table's
  #   row or the phone's.
  # - No read of the page brings more rows than it shows.
  test "the history opens with its newest hundred and loads the next", %{conn: conn} do
    world = base_world()
    stored = store_deposits!(world, 1302, ~D[2026-03-31])
    ids = Enum.map(stored, & &1.id)

    {{:ok, view, _html}, queries} =
      capture_all_queries(fn -> live(german(conn), "/transactions") end)

    assert queries |> Enum.map(& &1.rows) |> Enum.max() == 100

    assert shown(view) == Enum.take(ids, 100)

    assert text(view, "#transaction-history-more [role='status']") ==
             "100 von 1.302 Transaktionen"

    assert text(view, "#transaction-history-more button") == "Weitere 100 laden"
    assert text(view, "#transaction-summary .summary-total") == "1.302 Transaktionen"

    assert texts(view, "#transaction-summary .summary-type") == [
             "Einlage: 1.302 · 848.253,00 EUR"
           ]

    assert List.last(month_heads(view).table) == "Dezember 2025 31 Transaktionen"

    load_more(view)

    first_new = Enum.at(ids, 100)
    first = "#tx-kebab-#{first_new}, #tx-phone-kebab-#{first_new}"
    assert_push_event(view, "focus-into-view", %{first: ^first, block: "nearest"})
    assert shown(view) == Enum.take(ids, 200)

    assert text(view, "#transaction-history-more [role='status']") ==
             "200 von 1.302 Transaktionen"

    assert Enum.filter(month_heads(view).table, &(&1 =~ "Dezember 2025")) ==
             ["Dezember 2025 31 Transaktionen"]

    filter(view, %{"from" => "2025-12-20"})
    assert text(view, "#transaction-history-more [role='status']") == "100 von 102 Transaktionen"
    assert text(view, "#transaction-history-more button") == "Weitere 2 laden"

    load_more(view)
    assert shown(view) == Enum.take(ids, 102)
    refute has_element?(view, "#transaction-history-more button")
    assert text(view, "#transaction-history-more [role='status']") == "102 von 102 Transaktionen"

    filter(view, %{"from" => "2025-12-22"})
    assert length(shown(view)) == 100
    refute has_element?(view, "#transaction-history-more")
  end

  # User story (#1517):
  # As the operator who narrows a long history,
  # I want the line under the list to count what the filter keeps,
  # so that I read how much is left of what I asked for.
  #
  # Acceptance criteria:
  # - The count is the filter's, and another filter starts with its newest
  #   hundred again, as does the changed-since cut in the address.
  # - The balance beside a loaded booking is the account's, over the rows
  #   that are not loaded too.
  test "a filter counts its own bookings and starts with its newest hundred", %{conn: conn} do
    world = base_world()
    stored = store_deposits!(world, 230, ~D[2026-03-31])
    fund = create_security!(name: "World ETF")
    old = buy!(world, fund, quantity: "1", price: "5", date: ~D[2024-01-02])

    {:ok, view, _html} = live(conn, "/transactions")
    load_more(view)
    assert length(shown(view)) == 200
    assert text(view, "#transaction-history-more [role='status']") == "200 of 231 transactions"
    assert text(view, "#transaction-history-more button") == "Load 31 more"

    toggle(view, "account", world.cash.id)
    assert length(shown(view)) == 100
    newest = stored |> hd() |> Map.fetch!(:id)

    # 230 deposits of 1 to 230, less the one buy.
    assert text(view, "tr[data-transaction='#{newest}'] [data-role='running-balance']") ==
             "26,560.00"

    toggle(view, "type", "deposit")
    assert text(view, "#transaction-history-more [role='status']") == "100 of 230 transactions"

    load_more(view)
    toggle(view, "type", "deposit")
    filter(view, %{"query" => "world"})
    assert shown(view) == [old.id]
    refute has_element?(view, "#transaction-history-more")

    filter(view, %{})
    load_more(view)
    render_patch(view, "/transactions?since=2020-01-01")
    assert length(shown(view)) == 100
  end

  # User story (#1517; #809, #912):
  # As the operator correcting bookings far down the list,
  # I want the rows I loaded to stay after a write, and a booking that is not
  # loaded to open all the same,
  # so that I keep my place and no booking is out of reach.
  #
  # Acceptance criteria:
  # - A note saved and a booking deleted among the second hundred leave the
  #   loaded range on the page, with the row as it is stored now.
  # - The drawer and the delete dialog of a booking outside the loaded range
  #   open, name its security and, from a balance set later that is not
  #   loaded either, the days the delete changes.
  test "a write keeps the loaded range, and a booking outside it opens", %{conn: conn} do
    world = base_world(cash_name: "Giro")
    fund = create_security!(name: "World ETF")
    old = buy!(world, fund, quantity: "1", price: "5", date: ~D[2024-01-02])
    stated_balance!(world.cash, "40", ~D[2024-01-10])
    stored = store_deposits!(world, 230, ~D[2026-03-31])
    {kept, gone} = {Enum.at(stored, 150), Enum.at(stored, 151)}

    {:ok, view, _html} = live(conn, "/transactions")
    load_more(view)

    render_click(view, "edit_transaction", %{"id" => to_string(kept.id)})
    view |> form("#transaction-form", transaction: %{gross_amount: "7.50"}) |> render_submit()
    assert length(shown(view)) == 200
    assert text(view, "tr[data-transaction='#{kept.id}'] [data-role='amount']") == "+7.50 EUR"

    render_click(view, "ask_delete", %{"id" => to_string(gone.id)})
    view |> element("#booking-delete-confirm") |> render_click()
    assert length(shown(view)) == 200
    refute gone.id in shown(view)

    refute old.id in shown(view)
    render_click(view, "edit_transaction", %{"id" => to_string(old.id)})
    assert has_element?(view, "#transaction-form option[selected]", "World ETF")

    render_click(view, "ask_delete", %{"id" => to_string(old.id)})
    assert text(view, ".booking-delete-dialog") =~ "World ETF"
    assert text(view, "[data-role='booking-delete-consequence']") =~ "until 2024-01-09"
  end

  # A fund bought on 10 January and sold in part on 15 March; a bond bought on
  # 20 February.
  defp three_trades do
    world = base_world()
    fund = create_security!(name: "World ETF")
    bond = create_security!(name: "Bond Fund", ticker: "BND")

    %{
      bond: bond,
      fund_buy: buy!(world, fund, quantity: "10", price: "100", date: ~D[2026-01-10]),
      sale: sell!(world, fund, quantity: "4", price: "120", date: ~D[2026-03-15]),
      bond_buy: buy!(world, bond, quantity: "5", price: "50", date: ~D[2026-02-20])
    }
  end

  # 1,000 paid in and 200 spent on one account, 500 paid into the other.
  defp two_accounts do
    world = base_world(cash_name: "Cash A", depot_name: "Depot A")
    second = add_depot(world.portfolio, cash_name: "Cash B", depot_name: "Depot B")
    fund = create_security!(name: "World ETF")

    %{
      cash: world.cash,
      second_cash: second.cash,
      opening: deposit!(world, "1000", ~D[2026-01-05]),
      buy: buy!(world, fund, quantity: "2", price: "100", date: ~D[2026-03-10]),
      other: deposit!(%{world | cash: second.cash}, "500", ~D[2026-03-11])
    }
  end

  # The bookings the table lists, by id, in its order; the phone rows list the
  # same.
  defp shown(view) do
    page = document(view)
    rows = Floki.attribute(page, "#transaction-list tbody tr", "data-transaction")
    assert Floki.attribute(page, "#transaction-phone-rows li", "data-transaction") == rows
    Enum.map(rows, &String.to_integer/1)
  end

  defp month_heads(view) do
    %{
      table: texts(view, "#transaction-list tr.tx-group-head"),
      phone: texts(view, "#transaction-phone-rows li.phone-rows__group")
    }
  end

  # `phx-value-option`, not `phx-value-value`: a button's own DOM value
  # overwrites the latter in a browser (invariants/phx_value_value_test.exs).
  defp toggle(view, family, option) do
    view
    |> element("#transaction-chips [phx-value-family='#{family}'][phx-value-option='#{option}']")
    |> render_click()
  end

  defp load_more(view), do: view |> element("#transaction-history-more button") |> render_click()

  # The four conditions as given, the others blank.
  defp filter(view, filters) do
    blank = %{"security_id" => "", "from" => "", "to" => "", "query" => ""}

    view
    |> form("#transaction-filters", %{"filters" => Map.merge(blank, filters)})
    |> render_change()
  end
end
