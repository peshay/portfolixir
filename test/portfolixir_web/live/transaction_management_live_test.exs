defmodule PortfolixirWeb.TransactionManagementLiveTest do
  # The transactions page: its history, filters and summary. The booking
  # drawer is booking_drawer_live_test, the column picker
  # column_picker_view_test, the phone's filter sheet
  # transaction_filter_sheet_test. Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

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

  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias PortfolixirWeb.TransactionManagementLive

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
    assert text(view, "#transaction-summary .summary-total") == "1 transactions"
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
    set_balance!(dollars, "1850", ~D[2026-04-30])

    {:ok, view, _html} = live(conn, "/transactions")

    assert texts(view, "#transaction-summary .summary-type") == [
             "Balance snapshot: 1 · 1,850.00 USD",
             "Deposit: 2 · 1,000.00 EUR · 700.00 USD"
           ]
  end

  # User story (#913):
  # As a maintainer scanning the history,
  # I want a split's row to name its kind and to show its ratio where the
  # quantity stands, aligned like every figure of its column,
  # so that the corporate action is recognisable.
  #
  # Acceptance criteria:
  # - The row reads "Split" and "10:1", and a dash for a price and an amount
  #   it does not have.
  # - The ratio and the balance carry `num`, the class of a figure's column.
  test "a split's row shows its ratio as the column's figure", %{conn: conn} do
    world = base_world()
    security = create_security!(name: "Ratio Co")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-03])
    [split] = split!(security, ~D[2026-01-10], {10, 1})
    row = "#transaction-list tr[data-transaction='#{split.id}']"

    {:ok, view, _html} = live(conn, "/transactions")

    assert ["2026-01-10", "Split", "Ratio Co", "", "10:1", "—", "—" | _menu] =
             texts(view, row <> " td")

    assert classes(view, row <> " [data-role='split-ratio']") == ["num"]

    toggle(view, "account", world.cash.id)
    assert text(view, "#transaction-list thead th.num.col-subject") == "Balance EUR"
    assert has_element?(view, "#transaction-list td.num.col-subject[data-role='running-balance']")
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
  # - The names are the cells that wrap; the date, the kind and the figures
  #   stay on one line.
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
      {set_balance!(dollars, "1850", ~D[2026-08-07]), ["USD Settlement"]}
    ]

    {:ok, view, _html} = live(german(conn), "/transactions")
    page = document(view)

    assert ["Datum", "Typ", "Wertpapier", "Konto", "Stückzahl", "Preis", "Betrag" | _menu] =
             texts(page, "#transaction-list thead th")

    for {booking, names} <- bookings do
      row = "#transaction-list tr[data-transaction='#{booking.id}']"
      account = row <> " td[data-role='account']"
      assert text(page, account) == Enum.join(names, " → "), booking.type
      assert texts(page, account <> " bdi") == names, booking.type

      assert [~w(cell-date), ~w(cell-kind), ~w(cell-name), ~w(cell-name), ~w(num), _num, _amount] =
               for(cell <- 1..7, do: classes(page, "#{row} td:nth-child(#{cell})")),
             booking.type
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
  #   stored_figure/1, whose rules are the next table.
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

  # User story (#1073):
  # As the operator who books fine prices, a penny stock or a token priced
  # in fractions of a cent,
  # I want a price with the digits it was stored with, but not the residue
  # of a division,
  # so that 41,1234 does not read 41,12, and 0,000045 never reads zero.
  #
  # Acceptance criteria:
  # - A figure keeps two to four decimal places, trailing zeros trimmed.
  # - Under 1 it keeps three significant digits, however small.
  test "stored_figure/1 keeps the stored digits up to four places" do
    for {stored, german, english} <- [
          {"41.1234", "41,1234", "41.1234"},
          {"24", "24,00", "24.00"},
          {"24.500000", "24,50", "24.50"},
          {"1500", "1.500,00", "1,500.00"},
          {"72.621176", "72,6212", "72.6212"},
          {"1.000045", "1,0000", "1.0000"},
          {"0.12345", "0,1235", "0.1235"},
          {"0.001234", "0,00123", "0.00123"},
          {"0.000045", "0,000045", "0.000045"},
          {"-0.000045", "-0,000045", "-0.000045"},
          {"0", "0,00", "0.00"}
        ] do
      figure = Decimal.new(stored)
      assert in_locale("de", fn -> TransactionManagementLive.stored_figure(figure) end) == german
      assert in_locale("en", fn -> TransactionManagementLive.stored_figure(figure) end) == english
    end

    assert TransactionManagementLive.stored_figure(nil) == "—"
  end

  # User story (#799):
  # As the operator reading the history on a phone,
  # I want a booking's size on one line, its quantity without the zeros it
  # is stored with,
  # so that the row says how much of what at which price.
  #
  # Acceptance criteria:
  # - A trade reads its quantity times its price in the booking's currency,
  #   a booking without a price its units, a split its ratio.
  # - A booking without a quantity has no size.
  test "phone_size/1 says how much a booking moved" do
    for {booking, german, english} <- [
          {%{quantity: "0.537", price: "93.1046"}, "0,537 × 93,1046 EUR", "0.537 × 93.1046 EUR"},
          {%{quantity: "200.000000000000", price: "10"}, "200 × 10,00 EUR", "200 × 10.00 EUR"},
          {%{quantity: "1000000", price: "0.000045"}, "1.000.000 × 0,000045 EUR",
           "1,000,000 × 0.000045 EUR"},
          {%{quantity: "1", price: nil}, "1 Stück", "1 unit"},
          {%{quantity: "0.5", price: nil}, "0,5 Stück", "0.5 units"},
          {%{type: "split", split_ratio_numerator: 10, split_ratio_denominator: 1}, "10:1",
           "10:1"},
          {%{type: "deposit", quantity: nil}, nil, nil}
        ] do
      booking =
        Map.new(booking, fn
          {key, figure} when key in [:quantity, :price] -> {key, figure && Decimal.new(figure)}
          other -> other
        end)

      booking = Map.merge(%{type: "buy", currency_code: "EUR"}, booking)
      assert in_locale("de", fn -> TransactionManagementLive.phone_size(booking) end) == german
      assert in_locale("en", fn -> TransactionManagementLive.phone_size(booking) end) == english
    end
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

  defp set_balance!(cash, amount, date) do
    {:ok, balance} =
      Ledger.set_cash_balance(Actor.owner_ui(), cash, %{date: date, amount: amount})

    balance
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

  # The four conditions as given, the others blank.
  defp filter(view, filters) do
    blank = %{"security_id" => "", "from" => "", "to" => "", "query" => ""}

    view
    |> form("#transaction-filters", %{"filters" => Map.merge(blank, filters)})
    |> render_change()
  end

  defp in_locale(locale, fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, locale, fun)
end
