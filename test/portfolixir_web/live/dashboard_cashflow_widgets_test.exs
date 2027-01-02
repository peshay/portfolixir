defmodule PortfolixirWeb.DashboardCashflowWidgetsTest do
  # The sections of „Cashflow“ on a dashboard (ADR-0062's second amendment of
  # 2027-01-01, points 1 to 3; board ux-design-2027-01-01-sprint45/02; #1611):
  # each section's figures are its route's, a year opens its months in place,
  # and what a section leaves out is named with the way to close it. Their
  # common table is pinned by years_table_test.exs; what a phone makes of it by
  # the walks that open every section.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      document: 1,
      entries: 2,
      minus: 1,
      money: 1,
      node!: 2,
      open: 2,
      settle: 1,
      text: 2,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  # What a closed year draws of an amount; the other span has it to the cent.
  @whole ".whole-amount__brief"

  @income "#dashboard-income"
  @flows "#dashboard-external-flows"
  @costs "#dashboard-costs"
  @trades "#dashboard-realized-gains"
  @after_sale "#dashboard-sale-hindsight"

  # Last year and the year before: whole years in the past, whatever day the
  # test runs on.
  defp years do
    last = Clock.today().year - 1
    {last, last - 1}
  end

  defp at(year, month, day \\ 15), do: Date.new!(year, month, day)

  defp open_section(conn, kind) do
    dashboard = dashboard!("Sections", stacked([{kind, "row"}]))
    view = open(conn, "/dashboards/#{dashboard.id}")
    settle(view)
    view
  end

  # The table as it stands: a year's row and, where it is open, its months',
  # each amount to the cent, as an open year has it.
  defp rows(page, root, rows \\ "tr[data-year]") do
    table = Floki.filter_out(node!(page, root <> " [data-role='years-table']"), @whole)
    for row <- Floki.find(table, rows), do: texts(row, "th, td")
  end

  # An entry's own figures, without what its opened part adds.
  defp own(page, root), do: page |> Floki.filter_out(".entries__detail") |> entries(root)

  defp press_year(view, root, year) do
    view |> element("#{root} button[phx-value-year='#{year}']") |> render_click()
    document(view)
  end

  # What the table shows for an amount: a part that is zero is a dash.
  defp part(amount),
    do: if(Decimal.equal?(Decimal.round(Decimal.new(amount), 2), 0), do: "–", else: money(amount))

  # User story (#1611):
  # As the operator looking up what came in,
  # I want the dividends and interest of every portfolio by year and month,
  # and the securities that paid, the one that paid most first,
  # so that one section answers it, whatever portfolio a payment sits in.
  #
  # Acceptance criteria:
  # - Every row is GET /api/v1/income's: a year's dividends, interest and sum,
  #   and the months of the year that is open. Opening a year closes the other.
  # - A phone shows a year's sum alone until the year is open.
  # - Each security stands once, by gross, with its tax, its net, its payments
  #   and the last one, in the base currency: the sums of the route's rows.
  # - The foot says that every year counts and no view filters it.
  test "income shows the route's years, contributors and positions", %{conn: conn} do
    {last, before} = years()
    world = base_world()
    other = base_world(name: "Second", cash_name: "Second cash", depot_name: "Second depot")
    water = create_security!(name: "Velden Water AG")
    grid = create_security!(name: "Norrland Grid AB")

    book_cash!(world, "dividend", "212.50", at(last, 5), security_id: water.id, taxes: "37.50")
    book_cash!(other, "dividend", "80.00", at(last, 11), security_id: grid.id)
    book_cash!(other, "interest", "12.34", at(last, 12))
    book_cash!(world, "dividend", "190.00", at(before, 5), security_id: water.id)

    view = open_section(conn, "income")
    page = document(view)
    route = api_data("/api/v1/income")

    assert rows(page, @income) ==
             for(
               year <- route["annual"],
               do: [
                 Integer.to_string(year["year"]),
                 part(year["dividends_total"]),
                 part(year["interest_total"]),
                 money(year["total"])
               ]
             )

    assert hd(rows(page, @income)) == ["#{last}", "330.00", "12.34", "342.34"]

    opened = press_year(view, @income, last)
    months = rows(opened, @income, "tr[data-month]")
    assert length(months) == 12
    assert Enum.at(months, 4) == ["May", "250.00", "–", "250.00"]
    assert Enum.at(months, 11) == ["Dec", "–", "12.34", "12.34"]
    assert Enum.at(months, 0) == ["Jan", "–", "–", "–"]

    other_year = press_year(view, @income, before)
    assert attribute(other_year, @income <> " [data-role='years']", "data-open") == "#{before}"
    assert length(rows(other_year, @income, "tr[data-month]")) == 12
    closed = press_year(view, @income, before)
    assert rows(closed, @income, "tr[data-month]") == []

    assert [_years] = Floki.find(page, @income <> " [data-role='years'][data-brief]")
    assert texts(page, @income <> " .cashflow-lists h3") == ["Per position"]

    assert entries(page, @income) == [
             {"Velden Water AG", paid("440.00", "37.50", "402.50", 2, at(last, 5))},
             {"Norrland Grid AB", paid("80.00", "–", "80.00", 1, at(last, 11))},
             {"Interest", paid("12.34", "–", "12.34", 1, at(last, 12))}
           ]

    for {name, figures} <- entries(page, @income),
        {label, key} <- [{"Gross EUR", "gross"}, {"Withheld tax EUR", "tax"}, {"Net EUR", "net"}] do
      amounts =
        for row <- route["positions"], (row["security_name"] || "Interest") == name, do: row[key]

      sum = Enum.reduce(amounts, Decimal.new(0), &Decimal.add/2)
      assert {name, label, figures[label]} == {name, label, part(sum)}
    end

    # Paid in the base currency, a security has nothing more to open.
    assert Floki.find(page, @income <> " tr[data-detailed]") == []

    assert text(page, @income <> " [data-role='widget-scope']") ==
             "All years · all portfolios · EUR"
  end

  defp paid(gross, tax, net, count, last) do
    %{
      "Gross EUR" => gross,
      "Withheld tax EUR" => tax,
      "Net EUR" => net,
      "Payments" => "#{count}",
      "Last payment" => "#{last}"
    }
  end

  # Acceptance criteria:
  # - A payment without an exchange rate is in no figure; the foot's warning
  #   counts it, names its currency and security, and leads to the section
  #   „Exchange rates“ of „Accounts & depots“.
  # - Without a payment the section says so and draws no table; without one
  #   that converts it says that none has a figure.
  test "income names the payments it leaves out", %{conn: conn} do
    {last, _before} = years()
    world = base_world(cash_currency: "CHF")
    water = create_security!(name: "Velden Water AG")
    book_cash!(world, "fee", "1.00", at(last, 1), currency_code: "CHF")

    empty = document(open_section(conn, "income"))

    assert text(empty, @income <> " [data-role='income-empty']") ==
             "No dividends or interest booked yet."

    assert Floki.find(empty, @income <> " table") == []

    book_cash!(world, "dividend", "50.00", at(last, 3),
      security_id: water.id,
      currency_code: "CHF"
    )

    page = document(open_section(conn, "income"))

    assert text(page, @income <> " [data-role='income-excluded'] .widget-warning__text") ==
             "1 payment without an exchange rate, in no figure: CHF (Velden Water AG)"

    assert attribute(page, @income <> " [data-role='income-excluded'] a", "href") ==
             "/portfolios#exchange-rates"

    assert entries(page, @income) == []
  end

  # User story:
  # As the operator reading what was withheld for tax,
  # I want a security's gross, tax and net in one currency down the column and
  # what it paid in its own once I open it,
  # so that 30.00 withheld is never read as dollars beside euros, and the sums
  # of two payments at two rates are right.
  #
  # Acceptance criteria:
  # - A security paid in two currencies stands once, both summed, each payment
  #   converted at its own day's rate: 125 dollars at 1.25 and 55 at 1.10 are
  #   150.00. Opened it has a part for each currency, the one it paid in
  #   another with the net in it.
  # - One paid in another currency alone adds its net in it and no more.
  # - Taxed interest that names no security stands under „Interest“, a coupon
  #   under its bond, both with their tax.
  test "a security stands in the base currency and opens its own net", %{conn: conn} do
    put_rate!("USD", ~D[2025-04-09], "1.25")
    put_rate!("USD", ~D[2025-10-06], "1.10")
    world = base_world()
    dollars = %{world | cash: cash!(world.portfolio, "Dollar Cash", "USD")}
    payer = create_security!(name: "Dollar Payer", currency: "USD")
    bond = create_security!(name: "Rail Bond 2031", asset_class: "bond")
    alone = create_security!(name: "Dollar Only", currency: "USD")
    dividend = %{security_id: payer.id, currency_code: "USD"}

    book_cash!(dollars, "dividend", "100.00", ~D[2025-04-15], Map.put(dividend, :taxes, "25.00"))
    book_cash!(world, "dividend", "30.00", ~D[2025-06-02], security_id: payer.id)
    book_cash!(world, "interest", "36.81", ~D[2025-06-30], taxes: "13.19")
    book_cash!(world, "interest", "7.50", ~D[2025-09-15], security_id: bond.id, taxes: "2.50")
    book_cash!(dollars, "dividend", "44.00", ~D[2025-10-15], Map.put(dividend, :taxes, "11.00"))

    book_cash!(dollars, "dividend", "22.00", ~D[2025-10-20],
      security_id: alone.id,
      currency_code: "USD"
    )

    page = document(open_section(conn, "income"))

    assert texts(page, @income <> " .entries thead th") ==
             ["Security", "Gross EUR", "Withheld tax EUR", "Net EUR", "Payments", "Last payment"]

    assert own(page, @income) == [
             {"Dollar Payer", paid("180.00", "30.00", "150.00", 3, ~D[2025-10-15])},
             {"Interest", paid("50.00", "13.19", "36.81", 1, ~D[2025-06-30])},
             {"Dollar Only", paid("20.00", "–", "20.00", 1, ~D[2025-10-20])},
             {"Rail Bond 2031", paid("10.00", "2.50", "7.50", 1, ~D[2025-09-15])}
           ]

    details = Floki.find(page, @income <> " tr[data-detailed]")
    assert [both, dollars] = Enum.map(details, &texts(&1, ".entries__detail h4, dt, dd"))

    assert both ==
             ["Paid in USD", "Net USD", "144.00", "Gross EUR", "150.00"] ++
               ["Withheld tax EUR", "30.00", "Net EUR", "120.00"] ++
               ["Payments", "2", "Last payment", "2025-10-15"] ++
               ["Paid in EUR", "Gross EUR", "30.00", "Withheld tax EUR", "–"] ++
               ["Net EUR", "30.00", "Payments", "1", "Last payment", "2025-06-02"]

    assert dollars == ["Net USD", "22.00"]
  end

  # User story (security review 2026-10-12, K07; #1293):
  # As the operator whose payments have no stored rate,
  # I want them out of every figure and their year kept with the reason,
  # so that I read a total for what it is, and no year reads as one without
  # income.
  #
  # Acceptance criteria:
  # - A year with nothing but such payments keeps its row: its sum is a dash
  #   that says how many could not be converted, never "0.00".
  # - The note names each currency with its securities and says „Interest“ for
  #   the interest that names none.
  # - 100.00 EUR and 3,300.00 TWD are nowhere 3,400.00.
  test "a year no rate converts keeps its row and says why it has no sum", %{conn: conn} do
    world = base_world()
    dollars = %{world | cash: cash!(world.portfolio, "Dollar Cash", "USD")}
    taipei = %{world | cash: cash!(world.portfolio, "Taipei Cash", "TWD")}
    payer = create_security!(name: "Payer Inc")
    dollar_payer = create_security!(name: "Dollar Payer", currency: "USD")
    taipei_payer = create_security!(name: "Taipei Payer", currency: "TWD")

    book_cash!(dollars, "dividend", "20.00", ~D[2024-03-01],
      security_id: dollar_payer.id,
      currency_code: "USD"
    )

    book_cash!(dollars, "interest", "5.00", ~D[2024-09-30], currency_code: "USD")
    book_cash!(world, "dividend", "100", ~D[2025-03-14], security_id: payer.id)

    book_cash!(taipei, "dividend", "3300", ~D[2025-03-17],
      security_id: taipei_payer.id,
      currency_code: "TWD"
    )

    view = open_section(conn, "income")
    page = document(view)
    unconverted = "2 payments not convertible — in no total"

    assert rows(page, @income) ==
             [["2025", "100.00", "–", "100.00"], ["2024", "–", "–", "– " <> unconverted]]

    assert attribute(
             page,
             @income <> " tr[data-year='2024'] .years-table__sum span[title]",
             "title"
           ) ==
             unconverted

    assert text(page, @income <> " [data-role='income-excluded'] .widget-warning__text") ==
             "3 payments without an exchange rate, in no figure: " <>
               "TWD (Taipei Payer), USD (Dollar Payer, Interest)"

    assert own(page, @income) ==
             [{"Payer Inc", paid("100.00", "–", "100.00", 1, ~D[2025-03-14])}]

    refute render(view) =~ "3,400.00"
  end

  # User story (#672; #1150):
  # As the operator opening the sections,
  # I want each one's ⓘ to say what its figures count, what they leave out and
  # at which rate they are converted,
  # so that "income" is not read as all the money that came in, and in German
  # „Kurs“ keeps meaning a security's price.
  #
  # Acceptance criteria:
  # - The ⓘ of each names what stands in another section, and for deposits and
  #   withdrawals why the performance's invested capital can differ.
  # - Income converts at the newest rate on or before the day, the others at
  #   the day's own; each says that what has none is in no figure.
  # - In German the ⓘ and the note on what is left out say „Wechselkurs“, never
  #   „Kurs“ alone.
  test "each section says what it counts, and German keeps Kurs for a price", %{conn: conn} do
    pounds =
      base_world(name: "Pounds", cash_name: "Pound cash", cash_currency: "GBP", depot_name: "P")

    equity = create_security!(name: "Pound Equity", ticker: nil, currency: "GBP")
    booked = [currency_code: "GBP"]
    book_cash!(pounds, "deposit", "100", ~D[2026-01-05], booked)
    buy!(pounds, equity, quantity: "2", price: "10", date: ~D[2026-01-09], currency: "GBP")
    book_cash!(pounds, "dividend", "3", ~D[2026-02-10], [security_id: equity.id] ++ booked)
    book_cash!(pounds, "fee", "5", ~D[2026-02-20], booked)
    sell!(pounds, equity, quantity: "2", price: "30", date: ~D[2026-02-20], currency: "GBP")

    kinds = ~w(income external_flows costs realized_gains)
    dashboard = dashboard!("Said", stacked(Enum.map(kinds, &{&1, "row"})))
    address = "/dashboards/#{dashboard.id}"
    info = " [data-role='section-info'] p"
    english = conn |> open(address) |> document()

    for {root, said} <- [
          {@income,
           ["Realized results, deposits, withdrawals and costs are not in it"] ++
             ["at the newest stored rate on or before its day"]},
          {@flows,
           ["Dividends, interest, realized results and costs are not in it"] ++
             ["nor are securities delivered in or out and the jump a set balance makes"] ++
             ["at the rate stored on its own day"]},
          {@costs, ["Tax refunds are taken off the taxes", "at the rate stored on its own day"]},
          {@trades,
           ["income received while a trade was open not included"] ++
             ["at the rate stored on the day of the sale"]}
        ],
        part <- said do
      assert text(english, root <> info) =~ part, root
      assert text(english, root <> info) =~ "in no figure and named here", root
    end

    german = conn |> german() |> open(address) |> document()

    for {root, left_out} <- [
          {@income, "1 Zahlung ohne Wechselkurs, in keiner Zahl: GBP (Pound Equity)"},
          {@flows, "1 Buchung ohne Wechselkurs ihres Tages, in keiner Zahl: Pound cash"},
          {@costs, "1 Kostenbuchung ohne Wechselkurs ihres Tages, in keiner Zahl: GBP"},
          {@trades, "In keiner Zahl: 1 Verkauf ohne gespeicherten Wechselkurs (Pound Equity)"}
        ] do
      said = text(german, root <> info)
      noted = text(german, root <> " .widget-warning__text")
      assert {root, noted} == {root, left_out}
      assert said =~ "Wechselkurs", root
      refute said <> noted =~ ~r/(zum|kein|ohne|gespeicherte[nr]?) Kurs\b/, root
    end
  end

  # User story (#1611):
  # As the operator looking up what I paid in and took out,
  # I want a year's deposits, withdrawals and their net, and its months,
  # so that I see when the money moved.
  #
  # Acceptance criteria:
  # - Every row is GET /api/v1/external_flows'; a month's net is its deposits
  #   less its withdrawals.
  # - A flow without the rate of its day is counted, with its account, and
  #   leads to the exchange rates.
  test "deposits and withdrawals show the route's years and months", %{conn: conn} do
    {last, before} = years()
    world = base_world()

    abroad =
      base_world(
        name: "Abroad",
        cash_name: "Zurich cash",
        cash_currency: "CHF",
        depot_name: "Abroad depot"
      )

    book_cash!(world, "deposit", "1200.00", at(last, 1))
    book_cash!(world, "deposit", "500.00", at(last, 4))
    book_cash!(world, "removal", "2600.00", at(last, 4))
    book_cash!(world, "deposit", "1000.00", at(before, 7))
    book_cash!(abroad, "deposit", "99.00", at(last, 2), currency_code: "CHF")

    view = open_section(conn, "external_flows")
    page = document(view)
    route = api_data("/api/v1/external_flows")

    assert rows(page, @flows) ==
             for(
               year <- route["annual"],
               do: [
                 Integer.to_string(year["year"]),
                 part(year["deposits_total"]),
                 part(year["withdrawals_total"]),
                 money(year["net_total"])
               ]
             )

    assert hd(rows(page, @flows)) == ["#{last}", "1,700.00", "2,600.00", "−900.00"]
    months = rows(press_year(view, @flows, last), @flows, "tr[data-month]")
    assert Enum.at(months, 0) == ["Jan", "1,200.00", "–", "1,200.00"]
    assert Enum.at(months, 3) == ["Apr", "500.00", "2,600.00", "−2,100.00"]
    assert Enum.at(months, 1) == ["Feb", "–", "–", "–"]

    assert text(page, @flows <> " [data-role='external-flows-excluded'] .widget-warning__text") ==
             "1 booking without the rate of its day, in no figure: Zurich cash"

    assert attribute(page, @flows <> " [data-role='external-flows-excluded'] a", "href") ==
             "/portfolios#exchange-rates"
  end

  # User story (#1611):
  # As the operator looking up what trading and holding cost me,
  # I want a year's fees, taxes and their sum, and its months,
  # so that I see them without a table of twelve columns.
  #
  # Acceptance criteria:
  # - Every row is GET /api/v1/costs', a refund of taxes netted.
  # - A cost without the rate of its day is counted, with its currency.
  test "costs show the route's years and months", %{conn: conn} do
    {last, before} = years()
    world = base_world()

    abroad =
      base_world(
        name: "Abroad",
        cash_name: "Zurich cash",
        cash_currency: "CHF",
        depot_name: "Abroad depot"
      )

    book_cash!(world, "fee", "9.90", at(last, 2))
    book_cash!(world, "tax", "40.00", at(last, 2))
    book_cash!(world, "tax_refund", "55.00", at(last, 9))
    book_cash!(world, "fee", "3.00", at(before, 6))
    book_cash!(abroad, "fee", "7.00", at(last, 2), currency_code: "CHF")
    book_cash!(abroad, "fee", "8.00", at(last, 3), currency_code: "CHF")

    view = open_section(conn, "costs")
    page = document(view)
    route = api_data("/api/v1/costs")

    assert rows(page, @costs) ==
             for(
               year <- route["annual"],
               do: [
                 Integer.to_string(year["year"]),
                 part(year["fees_total"]),
                 part(year["taxes_total"]),
                 money(year["total"])
               ]
             )

    assert hd(rows(page, @costs)) == ["#{last}", "9.90", "−15.00", "−5.10"]
    months = rows(press_year(view, @costs, last), @costs, "tr[data-month]")
    assert Enum.at(months, 1) == ["Feb", "9.90", "40.00", "49.90"]
    assert Enum.at(months, 8) == ["Sep", "–", "−55.00", "−55.00"]

    assert text(page, @costs <> " [data-role='costs-excluded'] .widget-warning__text") ==
             "2 costs without the rate of their day, in no figure: CHF"
  end

  # User story (#1611):
  # As the operator asking what my sales made,
  # I want the result, the hit rate and the holding period over every closed
  # trade, a year's result with its months, and a row per trade,
  # so that one section answers it, whatever depot a trade sat in.
  #
  # Acceptance criteria:
  # - The three figures, the years and the rows are GET
  #   /api/v1/realized_gains'; a result carries its sign.
  # - A trade leads to its security's trades and names its gain, in the base
  #   currency and in percent, its return a year, days, dates, quantity, cost
  #   and proceeds. One held under a year has a dash for the return a year, which
  #   says why.
  # - Ten trades stand before the button that shows every one.
  test "trades show the route's figures, years and rows", %{conn: conn} do
    {last, before} = years()
    world = base_world()
    grid = create_security!(name: "Norrland Grid AB")
    water = create_security!(name: "Velden Water AG")
    buy!(world, grid, quantity: "10", price: "100", date: at(before, 1))
    sell!(world, grid, quantity: "10", price: "150", fees: "9.90", date: at(last, 3))
    buy!(world, water, quantity: "20", price: "30", date: at(last, 2))
    sell!(world, water, quantity: "20", price: "25", date: at(last, 4))

    view = open_section(conn, "realized_gains")
    page = document(view)
    route = api_data("/api/v1/realized_gains")

    days = route["summary"]["average_holding_period_days"]
    assert figures(page) == ["+390 +390.10", "50.0%", "#{days} days"]
    assert Decimal.equal?(Decimal.new(route["summary"]["realized_total"]), "390.10")

    assert rows(page, @trades) == [["#{last}", "+390.10"]]
    months = rows(press_year(view, @trades, last), @trades, "tr[data-month]")
    assert Enum.slice(months, 1..3) == [["Feb", "–"], ["Mar", "+490.10"], ["Apr", "−100.00"]]

    [short, long] = route["trades"]

    assert trades(page) == [
             {"Velden Water AG",
              %{
                "Sold on" => "#{at(last, 4)}",
                "Gain EUR" => minus("-100.00"),
                "Gain %" => minus("-16.7"),
                "p. a. %" => "– not annualized, under one year of holding",
                "Days" => "#{short["holding_period_days"]}",
                "Bought on" => "#{at(last, 2)}",
                "Quantity" => "20",
                "Cost EUR" => "600.00",
                "Proceeds EUR" => "500.00"
              }},
             {"Norrland Grid AB",
              %{
                "Sold on" => "#{at(last, 3)}",
                "Gain EUR" => "+490.10",
                "Gain %" => "+49.0",
                "p. a. %" => signed_percent(long["annualized_return"]),
                "Days" => "#{long["holding_period_days"]}",
                "Bought on" => "#{at(before, 1)}",
                "Quantity" => "10",
                "Cost EUR" => "1,000.00",
                "Proceeds EUR" => "1,490.10"
              }}
           ]

    assert Floki.attribute(page, @trades <> " .entries__link a", "href") ==
             for(trade <- route["trades"], do: "/securities/#{trade["security_id"]}?tab=trades")

    for month <- 1..9 do
      buy!(world, water, quantity: "1", price: "10", date: at(before, month))
      sell!(world, water, quantity: "1", price: "11", date: at(before, month, 20))
    end

    view = open_section(conn, "realized_gains")
    assert length(trades(document(view))) == 10

    view
    |> element(@trades <> " [data-role='cashflow-show-all']", "Show all 11")
    |> render_click()

    assert length(trades(document(view))) == 11
  end

  # Acceptance criteria:
  # - Days from a thousand on are grouped like every figure beside them.
  # - Two sales of one security on one day are two entries, each with an id of
  #   its own, so opening one opens it alone.
  test "a trade's days are grouped, and each trade is an entry of its own", %{conn: conn} do
    world = base_world()
    grid = create_security!(name: "Norrland Grid AB")
    buy!(world, grid, quantity: "10", price: "100", date: ~D[2015-01-05])
    sell!(world, grid, quantity: "4", price: "150", date: ~D[2025-01-05])
    sell!(world, grid, quantity: "6", price: "150", date: ~D[2025-01-05])
    page = document(open_section(conn, "realized_gains"))

    assert [{_name, %{"Days" => "3,653"}}, {_same, %{"Days" => "3,653"}}] = trades(page)
    assert List.last(figures(page)) == "3,653 days"

    ids = Floki.attribute(page, @trades <> " .entries__toggle", "id")
    assert [_one, _other] = Enum.uniq(ids)
  end

  defp trades(page), do: entries(page, @trades)

  defp figures(page),
    do: texts(page, @trades <> " [data-role='realized-figures'] dd[data-figure]")

  defp signed_percent(fraction),
    do: fraction |> Decimal.new() |> Format.signed_percent()

  # Acceptance criteria:
  # - A sale that no rate converts, or that no rate can convert, is in no
  #   figure: the foot counts each reason and names its securities. It leads to
  #   the exchange rates only where one of them helps.
  # - A quantity sold without a matched buy is named by its security, its day
  #   and its quantity. Both notes are the foot's warning line, one under the
  #   other, and the list of the sales stands under its sentence.
  # - Without a sale the section says so and draws no table.
  test "trades name the sales they leave out", %{conn: conn} do
    {last, before} = years()
    world = base_world()
    book_cash!(world, "deposit", "500.00", at(before, 1))
    empty = document(open_section(conn, "realized_gains"))

    assert text(empty, @trades <> " [data-role='realized-gains-empty']") ==
             "No closed sales booked yet."

    assert Floki.find(empty, @trades <> " table") == []

    dollar =
      base_world(name: "Abroad", cash_name: "Dollars", cash_currency: "USD", depot_name: "D")

    given = create_security!(name: "Saltmarsh Mining plc", ticker: nil, currency: "USD")
    buy!(dollar, given, quantity: "10", price: "10", currency: "USD", date: at(before, 2))

    account_trade!(world, "sell", given, at(before, 3),
      quantity: 10,
      price: "12",
      gross_amount: 120
    )

    sold = create_security!(name: "Velden Water AG")
    sell!(world, sold, quantity: "15", price: "20", date: at(last, 5))

    page = document(open_section(conn, "realized_gains"))
    warning = @trades <> " [data-role='realized-gains-excluded']"

    assert text(page, warning <> " .widget-warning__text") ==
             "In no figure: 1 sale whose buy was paid in another currency (Saltmarsh Mining plc)"

    assert Floki.find(page, warning <> " a") == []

    assert text(page, @trades <> " [data-role='realized-unmatched-list']") ==
             "The sale Velden Water AG #{at(last, 5)} 15.0000 units"

    assert Floki.attribute(page, @trades <> " .widget__foot .widget-warning", "data-role") ==
             ["realized-unmatched", "realized-gains-excluded"]

    assert text(page, @trades <> " [data-role='realized-unmatched'] .widget-warning__text") =~
             "1 sale has no matched buy for all or part of its quantity"

    assert Floki.find(page, @trades <> " [data-role='realized-unmatched'] + details") != []
    assert Floki.find(page, @trades <> " .data-note") == []

    pound = create_security!(name: "Norrland Grid AB", ticker: nil, currency: "USD")
    buy!(dollar, pound, quantity: "10", price: "10", currency: "USD", date: at(before, 2))
    sell!(dollar, pound, quantity: "10", price: "12", currency: "USD", date: at(last, 2))

    page = document(open_section(conn, "realized_gains"))

    assert text(page, warning <> " .widget-warning__text") ==
             "In no figure: 1 sale with no stored rate (Norrland Grid AB); " <>
               "1 sale whose buy was paid in another currency (Saltmarsh Mining plc)"

    assert attribute(page, warning <> " a", "href") == "/portfolios#exchange-rates"
  end

  # User story (#1611):
  # As the operator asking how a security moved on after I sold it,
  # I want each sale with its four spans, and to choose in the section what they
  # are compared with,
  # so that two comparisons can stand on one dashboard.
  #
  # Acceptance criteria:
  # - Every sale is GET /api/v1/sales/hindsight's, in its order, and a span
  #   leads with the route's figure: the price move, or its difference to the
  #   chosen comparison.
  # - „Fixed rate“ asks for a rate, and with one the spans lead with the
  #   difference to it; what is no rate is named and compares with nothing.
  #   „Security“ compares with the one picked, „Follow-on purchase“ with the
  #   buys the money went into.
  # - The choice belongs to the section: the address stays, and a second
  #   section keeps its own. A crafted choice changes nothing.
  # - A press shows at once; the rows before it stay, marked busy, until the
  #   new ones are read.
  test "after the sale compares with what the section chose", %{conn: conn} do
    {sale, bench} = sold_and_compared!()

    dashboard =
      dashboard!("Twice", stacked([{"sale_hindsight", "row"}, {"sale_hindsight", "row"}]))

    view = open(conn, "/dashboards/#{dashboard.id}")
    settle(view)
    [first, second] = Enum.map(sections(view, "sale_hindsight"), &("#" <> &1))

    assert lead(view, second, sale, "3M pp") ==
             route_lead(%{"benchmark" => "security:#{bench.id}"}, sale)

    # While the answer is read, the rows before it stay under the new choice.
    pressed = view |> element(second <> " button[phx-value-mode='none']") |> render_click()
    pressed = Floki.parse_document!(pressed)
    assert attribute(pressed, second, "aria-busy") == "true"
    assert [_entry] = Floki.find(pressed, sale_entry(second, sale))
    assert attribute(pressed, second <> " [aria-pressed='true']", "phx-value-mode") == "none"

    settle(view)
    assert Floki.attribute(document(view), second, "aria-busy") == []
    assert lead(view, second, sale, "3M %") == route_lead(%{}, sale)
    assert lead(view, second, sale, "3M %") == "+20.0"

    choose(view, second, "rate")
    assert lead(view, second, sale, "3M %") == "+20.0"
    compare(view, second, "rate", "5")
    assert lead(view, second, sale, "3M pp") == route_lead(%{"benchmark" => "rate:0.05"}, sale)

    compare(view, second, "rate", "five")
    assert text(document(view), second <> " [data-role='hindsight-rate-error']") =~ "Not a rate"
    assert lead(view, second, sale, "3M %") == "+20.0"

    choose(view, second, "reinvestment")

    assert text(document(view), sale_entry(second, sale) <> " .entries__note") =~
             "No follow-on purchases found"

    # The first section still compares with the flagged benchmark.
    assert lead(view, first, sale, "3M pp") ==
             route_lead(%{"benchmark" => "security:#{bench.id}"}, sale)

    page = document(view)

    for params <- [
          %{},
          %{"item" => "none", "mode" => "none"},
          %{"item" => String.trim_leading(first, "#"), "mode" => "advice"},
          %{"item" => "sale_hindsight", "mode" => %{}},
          %{"item" => "sale_hindsight", "benchmark" => "x"},
          %{"item" => "sale_hindsight", "rate" => []}
        ],
        do: render_click(view, "hindsight_choose", params)

    settle(view)
    assert document(view) == page
  end

  # Acceptance criteria:
  # - The sales of every security stand in the route's order, one without a
  #   close too, each leading to its security's trades.
  # - A sale is its security, its four spans with the unit in the head, and its
  #   day; opened it has the quantity, the booked price and the close the spans
  #   start from, at every width, and no second list holds them.
  # - The title stands once, and the security compared with is named by its
  #   chooser alone; what has no figure is the dash „–“ of the other sections.
  # - A sale without a start close says so in a span that has not ended: it
  #   will have no figure then either.
  # - Without a sale the section says so.
  test "after the sale draws each sale once, with its names", %{conn: conn} do
    book_cash!(base_world(name: "Cash only"), "deposit", "500.00", ~D[2024-12-02])
    empty = document(open_section(conn, "sale_hindsight"))

    assert text(empty, @after_sale <> " [data-role='sale-hindsight-empty']") ==
             "No sale booked yet."

    {sale, bench} = sold_and_compared!()
    bare = create_security!(name: "Synthetic Unpriced Fund")
    unpriced = create_security!(name: "Synthetic Fund Sold Today")
    world = base_world(name: "Second", cash_name: "Second cash", depot_name: "Second depot")
    sell!(world, bare, quantity: "2", price: "12", date: ~D[2025-06-02])
    startless = sell!(world, unpriced, quantity: "1", price: "9", date: Clock.today())
    view = open_section(conn, "sale_hindsight")
    section = Floki.find(document(view), @after_sale)

    assert text(section, "[data-role='hindsight-measure']") == "Difference to the benchmark"

    assert text(section, "select [selected]") == bench.name
    refute section |> Floki.filter_out("select") |> Floki.text() =~ bench.name

    assert [entry] = Floki.find(section, sale_entry(@after_sale, startless))

    assert entry |> texts("[data-role='hindsight-spans'] [data-span]") |> Enum.take(3) ==
             ["1M no start close", "3M no start close", "12M no start close"]

    refute Floki.text(section) =~ "—"

    choose(view, @after_sale, "none")
    page = document(view)
    route = api_data("/api/v1/sales/hindsight")["rows"]
    assert length(route) == 3

    assert for(
             id <- Floki.attribute(page, @after_sale <> " [data-role='entry']", "id"),
             do: id |> String.split("-") |> List.last()
           ) == Enum.map(route, &Integer.to_string(&1["sale_id"]))

    assert Floki.attribute(page, @after_sale <> " [data-role='entry'] .entries__plain", "href") ==
             for(
               security <- [unpriced.id, bare.id, sale.security_id],
               do: "/securities/#{security}?tab=trades"
             )

    assert List.last(entries(page, @after_sale)) ==
             {"Synthetic Sold Fund",
              %{
                "1M %" => "+10.0",
                "3M %" => "+20.0",
                "12M %" => minus("-10.0"),
                "To date %" => minus("-10.0"),
                "Sold on" => "2025-01-15",
                "Quantity" => "10",
                "Price EUR" => "101.50",
                "Start close EUR" => "100.00"
              }}
  end

  # A fund sold on 2025-01-15 and a flagged benchmark with closes on the same
  # days, so every span has an end.
  defp sold_and_compared! do
    world = base_world()
    sold = create_security!(name: "Synthetic Sold Fund")
    buy!(world, sold, quantity: "10", price: "90", date: ~D[2024-12-02])
    sale = sell!(world, sold, quantity: "10", price: "101.50", date: ~D[2025-01-15])
    bench = create_security!(name: "Synthetic Bench Index")
    {:ok, bench} = Catalog.update_security(Actor.owner_ui(), bench, %{is_benchmark: true})

    for {security, closes} <- [{sold, ~w(100 110 120 90)}, {bench, ~w(200 204 210 220)}] do
      days = [~D[2025-01-15], ~D[2025-02-14], ~D[2025-04-15], ~D[2026-01-15]]
      put_quotes!(security, Enum.zip(days, closes))
    end

    {sale, bench}
  end

  defp sections(view, kind) do
    for section <- Floki.find(document(view), "[data-widget-kind='#{kind}']"),
        do: section |> Floki.attribute("id") |> hd()
  end

  defp choose(view, root, mode) do
    view |> element("#{root} button[phx-value-mode='#{mode}']") |> render_click()
    settle(view)
  end

  defp compare(view, root, "rate", rate) do
    view
    |> form("#{root} [data-role='hindsight-rate-form']", %{"rate" => rate})
    |> render_submit()

    settle(view)
  end

  # A sale's entry in a section.
  defp sale_entry(root, sale), do: "#{root} [id$='-sales-#{sale.id}']"

  defp lead(view, root, sale, label),
    do: text(document(view), "#{sale_entry(root, sale)} > td[data-label='#{label}']")

  # The figure the route leads a span with, as the screen writes it.
  defp route_lead(params, sale) do
    span =
      "/api/v1/sales/hindsight"
      |> api_data(params)
      |> Map.fetch!("rows")
      |> Enum.find(&(&1["sale_id"] == sale.id))
      |> Map.fetch!("spans")
      |> Enum.find(&(&1["span"] == "3m"))

    signed_percent(span["difference"] || span["security"]["return"])
  end

  # Acceptance criteria:
  # - Two sections of one kind open their years apart, and a crafted toggle
  #   changes neither nor ends the page.
  test "a year opens in the section it was clicked in", %{conn: conn} do
    {last, _before} = years()
    book_cash!(base_world(), "fee", "9.90", at(last, 2))
    dashboard = dashboard!("Twice", stacked([{"costs", "row"}, {"costs", "row"}]))
    view = open(conn, "/dashboards/#{dashboard.id}")
    settle(view)

    [first, second] =
      view
      |> document()
      |> Floki.find("[data-widget-kind='costs']")
      |> Enum.map(&(&1 |> Floki.attribute("id") |> hd()))

    page = press_year(view, "#" <> second, last)
    assert rows(page, "#" <> first, "tr[data-month]") == []
    assert length(rows(page, "#" <> second, "tr[data-month]")) == 12

    for params <- [
          %{},
          %{"item" => "costs", "year" => "1999"},
          %{"item" => "none", "year" => "#{last}"},
          %{"item" => %{}, "year" => []}
        ],
        do: render_click(view, "years_toggle", params)

    page = document(view)
    assert rows(page, "#" <> first, "tr[data-month]") == []
    assert length(rows(page, "#" <> second, "tr[data-month]")) == 12
  end

  # Acceptance criteria (the privacy mode):
  # - No amount of a section stands in the page.
  test "the privacy mode hides every amount of the sections", %{conn: conn} do
    {last, _before} = years()
    world = base_world()
    water = create_security!(name: "Velden Water AG")
    book_cash!(world, "dividend", "4321.00", at(last, 5), security_id: water.id)
    book_cash!(world, "deposit", "5432.00", at(last, 5))
    book_cash!(world, "fee", "6543.00", at(last, 5))
    buy!(world, water, quantity: "1", price: "7654.00", date: at(last, 5))
    sell!(world, water, quantity: "1", price: "8765.00", date: at(last, 6))
    put_quotes!(water, [{at(last, 6), "9876.00"}])

    kinds = ~w(income external_flows costs realized_gains sale_hindsight)
    dashboard = dashboard!("Private", stacked(Enum.map(kinds, &{&1, "row"})))
    conn = put_preference_cookie(conn, "portfolixir_privacy", "on")
    view = open(conn, "/dashboards/#{dashboard.id}")
    settle(view)
    for root <- [@income, @flows, @costs, @trades], do: press_year(view, root, last)
    html = render(view)

    for root <- [@income, @flows, @costs, @trades, @after_sale],
        do: assert(Floki.find(Floki.parse_document!(html), root <> " .pf-mask") != [], root)

    for digits <- ~w(4321 5432 6543 7654 8765 1111), {head, tail} = String.split_at(digits, 1) do
      refute html =~ digits, digits
      refute html =~ "#{head},#{tail}", digits
    end
  end
end
