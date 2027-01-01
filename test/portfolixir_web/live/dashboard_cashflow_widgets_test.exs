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
    only: [base_world: 0, base_world: 1, book_cash!: 4, book_cash!: 5, create_security!: 1]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, money: 1, node!: 2, open: 2, settle: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3]

  alias Portfolixir.Clock

  @income "#dashboard-income"
  @flows "#dashboard-external-flows"
  @costs "#dashboard-costs"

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

  # The table as it stands: a year's row and, where it is open, its months'.
  defp rows(page, root, rows \\ "tr[data-year]") do
    for row <- Floki.find(node!(page, root <> " [data-role='years-table']"), rows),
        do: texts(row, "th, td")
  end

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
  # the securities that paid most and a row per position,
  # so that one section answers it, whatever portfolio a payment sits in.
  #
  # Acceptance criteria:
  # - Every row is GET /api/v1/income's: a year's dividends, interest and sum,
  #   and the months of the year that is open. Opening a year closes the other.
  # - The five securities that paid most stand with their gross and net, a
  #   security paid in two currencies once.
  # - Each position names its payments, the last one, gross, tax and net in
  #   the base currency; one paid in another currency names its own net too.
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

    assert texts(page, @income <> " [data-role='income-contributor']") == [
             "Velden Water AG 440.00 net 402.50",
             "Norrland Grid AB 80.00 net 80.00",
             "Interest 12.34 net 12.34"
           ]

    shown =
      for row <- Floki.find(page, @income <> " [data-role='income-position']"),
          do: texts(row, "td, th")

    assert shown ==
             for(
               row <- route["positions"],
               do: [
                 row["security_name"] || "Interest",
                 Integer.to_string(row["payment_count"]),
                 PortfolixirWeb.Format.date(Date.from_iso8601!(row["last_payment"])),
                 money(row["gross"]),
                 part(row["tax"]),
                 money(row["net"])
               ]
             )

    assert text(page, @income <> " [data-role='widget-scope']") ==
             "All years · all portfolios · EUR"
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

    assert Floki.find(page, @income <> " [data-role='income-position']") == []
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

    assert hd(rows(page, @flows)) == ["#{last}", "1,700.00", "2,600.00", "-900.00"]
    months = rows(press_year(view, @flows, last), @flows, "tr[data-month]")
    assert Enum.at(months, 0) == ["Jan", "1,200.00", "–", "1,200.00"]
    assert Enum.at(months, 3) == ["Apr", "500.00", "2,600.00", "-2,100.00"]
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

    assert hd(rows(page, @costs)) == ["#{last}", "9.90", "-15.00", "-5.10"]
    months = rows(press_year(view, @costs, last), @costs, "tr[data-month]")
    assert Enum.at(months, 1) == ["Feb", "9.90", "40.00", "49.90"]
    assert Enum.at(months, 8) == ["Sep", "–", "-55.00", "-55.00"]

    assert text(page, @costs <> " [data-role='costs-excluded'] .widget-warning__text") ==
             "2 costs without the rate of their day, in no figure: CHF"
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

    kinds = ~w(income external_flows costs)
    dashboard = dashboard!("Private", stacked(Enum.map(kinds, &{&1, "row"})))
    conn = put_preference_cookie(conn, "portfolixir_privacy", "on")
    view = open(conn, "/dashboards/#{dashboard.id}")
    settle(view)
    for root <- [@income, @flows, @costs], do: press_year(view, root, last)
    html = render(view)

    for root <- [@income, @flows, @costs],
        do: assert(Floki.find(Floki.parse_document!(html), root <> " .pf-mask") != [], root)

    for digits <- ~w(4,321 4321 5,432 5432 6,543 6543), do: refute(html =~ digits, digits)
  end
end
