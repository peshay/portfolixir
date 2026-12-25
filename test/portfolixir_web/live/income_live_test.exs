defmodule PortfolixirWeb.IncomeLiveTest do
  # The Cash-flow page and its Income, Flows and Costs facets. The Trades facet
  # stands in realized_trades_live_test.exs, the exchange-rate backfill in
  # cashflow_backfill_test.exs. Every name is synthetic. A rate is one row per
  # pair and day: the days with a rate here are this file's own.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      deposit!: 3,
      put_rate!: 3,
      sell!: 3
    ]

  # The year × month matrix under `selector`, each row as the texts of its
  # cells. A cell that spans several columns counts as that many.
  defp matrix(view, selector) do
    for row <- view |> document() |> Floki.find("#{selector} tbody tr") do
      row
      |> Floki.find("td")
      |> Enum.flat_map(fn cell ->
        span = cell |> Floki.attribute("colspan") |> List.first("1") |> String.to_integer()
        List.duplicate(text(cell), span)
      end)
    end
  end

  # A row of such a matrix: its head, the figures of the months named and a dash
  # in the others, its total.
  defp row(head, figures, total),
    do: head ++ for(month <- 1..12, do: Map.get(figures, month, "–")) ++ [total]

  # User story:
  # As the operator opening a facet of the Cash-flow page,
  # I want the page to name the facet, one line to say what its figures count
  # and the ⓘ beside it to say what they leave out,
  # so that no figure stands under another facet's name and "income" is not read
  # as all the money that came in.
  #
  # Acceptance criteria:
  # - The top bar's title reads "Trades" on the Trades facet and "Cash flow" on
  #   the others; the subtitle and the facet switch name the facet, and the
  #   Wealth tab "Cash flow" is current.
  # - A facet opens with one basis line and one ⓘ, without a paragraph above
  #   its first table; the ⓘ names what the figures count and what they
  #   exclude. The Costs ⓘ says that staying at overview level is on purpose.
  # - An unknown facet in the address opens Income.
  test "every facet names itself, its basis and what it leaves out", %{conn: conn} do
    world = base_world()
    share = create_security!(name: "Share Co", ticker: "SHR")
    deposit!(world, "1000", ~D[2026-02-01])
    buy!(world, share, quantity: "2", price: "100", date: ~D[2026-02-10])

    income = %{
      title: "Cash flow",
      switch: ["Income"],
      subtitle: "Received dividends and interest",
      basis: "Amounts in EUR · dividends and interest · this portfolio",
      info: [
        "Dividends and interest booked in the ledger",
        "at the most recent stored rate on or before each booking date; " <>
          "a payment with no such rate is excluded and named",
        "Excludes realized gains from sales, deposits and withdrawals, and costs",
        "Original currency retained."
      ],
      opens: "#income-annual"
    }

    facets = %{
      "/cashflow" => income,
      "/cashflow?tab=__nope__" => income,
      "/cashflow?tab=realized" => %{
        title: "Trades",
        switch: ["Trades"],
        subtitle: "Closed trades and their realized result",
        basis: "Amounts in EUR · FIFO per security · all depots",
        info: ["Excludes dividends and interest, deposits and withdrawals, and costs"],
        opens: "#realized-annual"
      },
      "/cashflow?tab=flows" => %{
        title: "Cash flow",
        switch: ["Deposits & withdrawals"],
        subtitle: "Deposits and withdrawals",
        basis: "Amounts in EUR · external deposits and withdrawals · all portfolios",
        info: [
          "Excludes dividends and interest, realized gains, and costs",
          "Securities delivered in or out and balance-snapshot jumps are not counted here"
        ],
        opens: "#flows-annual"
      },
      "/cashflow?tab=costs" => %{
        title: "Cash flow",
        switch: ["Costs"],
        subtitle: "Fees and taxes",
        basis: "Amounts in EUR · fees and taxes at overview level · all portfolios",
        info: [
          "Gross amounts are never summed",
          "Excludes dividends and interest, realized gains, and deposits and withdrawals",
          "This facet stays at overview level on purpose"
        ],
        opens: "#costs-annual"
      }
    }

    shown =
      for {path, facet} <- facets, into: %{} do
        view = open(conn, path)
        basis = node!(view, "[data-role='facet-basis']")
        info = text(basis, "details.metric-tooltip p[role='tooltip']")

        assert text(basis, "details.metric-tooltip > summary") == "ⓘ", path
        assert texts(view, "section.workspace-section > p.muted") == [], path
        assert has_element?(view, ".area-tab[href='/cashflow'][aria-current='page']"), path

        {path,
         %{
           title: text(view, ".topbar-page[aria-live='polite'] h1#app-topbar-title"),
           switch: texts(view, "[data-role='cashflow-facets'] [aria-current='true']"),
           subtitle: text(view, ".topbar-page #app-topbar-subtitle"),
           basis: [basis] |> Floki.filter_out("details") |> text(),
           info: Enum.filter(facet.info, &(info =~ &1)),
           opens: if(has_element?(view, facet.opens), do: facet.opens)
         }}
      end

    assert shown == facets
  end

  # User story:
  # As the operator of a new instance,
  # I want the page to say what income needs and where to create it,
  # so that an empty page is a next step.
  #
  # Acceptance criteria:
  # - With no depot and no cash account the page is its empty state with a link
  #   to the accounts page, titled "Cash flow" whichever facet the address
  #   names: there is no facet to name.
  test "without accounts every facet's address is the page's empty state", %{conn: conn} do
    for path <- ["/cashflow", "/cashflow?tab=realized"] do
      view = open(conn, path)

      assert text(view, "#app-topbar-title") == "Cash flow", path

      assert text(view, ".workspace-section.empty-state") ==
               "Income Income needs a depot with a cash account. Create a depot and cash account",
             path

      assert attribute(view, ".empty-state a", "href") == "/portfolios", path
    end
  end

  test "accounts without a dividend or interest read as nothing booked yet", %{conn: conn} do
    base_world()

    view = open(conn, "/cashflow")

    assert text(view, "#income-annual") ==
             "Annual overview No dividends or interest booked yet."

    assert text(view, "#income-positions") == "Per position No dividends or interest booked yet."
  end

  # User story:
  # As the operator reading the income report,
  # I want each year as a bar that shows dividends and interest apart, the
  # highest payers beside it and every position's figures below,
  # so that I see at a glance what I earn, whether it grows and who pays it.
  #
  # Acceptance criteria:
  # - The chart is an image whose name says what it adds up; each year stacks a
  #   bar for dividends and one for interest, on one scale, and a legend names
  #   the two.
  # - A segment at least 24 px tall carries its figure, a lower one does not:
  #   of 1,010.00 at the top, 200.00 is 28 px and 10.00 is 1 px. Each year's
  #   label carries its total.
  # - The payers are ranked by what they paid before tax.
  # - A position shows gross, withheld tax and net in its currency, the
  #   converted net, the number of payments and the last one.
  # - The matrix behind the chart is one press away, under "Data as table".
  test "the Income facet draws the years and lists the payers", %{conn: conn} do
    world = base_world()
    big = create_security!(name: "Big Payer", ticker: "BIG")
    small = create_security!(name: "Small Payer", ticker: "SML")

    book_cash!(world, "dividend", "800", ~D[2024-05-15], security_id: big.id)
    book_cash!(world, "interest", "200", ~D[2024-06-01])
    book_cash!(world, "dividend", "900", ~D[2025-05-15], security_id: big.id)
    book_cash!(world, "dividend", "80", ~D[2025-05-15], security_id: small.id, taxes: "20")
    book_cash!(world, "interest", "10", ~D[2025-06-01])

    view = open(conn, "/cashflow")
    chart = node!(view, "#income-chart")

    assert attribute(chart, "svg[role='img']", "aria-label") == "Dividends and interest per year"
    assert texts(chart, "[data-role='income-legend'] li") == ["Dividends", "Interest"]

    # The heights in percent of the highest year.
    assert for(
             bar <- Floki.find(chart, "svg rect"),
             do: {attribute(bar, "rect", "data-year"), series(bar), height(bar)}
           ) == [
             {"2024", "dividends", 79.21},
             {"2024", "interest", 19.8},
             {"2025", "dividends", 99.01},
             {"2025", "interest", 0.99}
           ]

    # A figure's centre lies over its year's bar, in percent of the plot.
    assert for(
             label <- Floki.find(chart, ".income-bar-value"),
             do: {attribute(label, "span", "data-year"), series(label), text(label), left(label)}
           ) == [
             {"2024", "dividends", "800.00", "left: 25.0%"},
             {"2024", "interest", "200.00", "left: 25.0%"},
             {"2025", "dividends", "1,000.00", "left: 75.0%"}
           ]

    assert texts(chart, "button.income-bar-label") == ["2024 1,000.00", "2025 1,010.00"]

    assert texts(view, "#income-top-contributors li") == [
             "Big Payer 1,700.00 net 1,700.00",
             "Interest 210.00 net 210.00",
             "Small Payer 100.00 net 80.00"
           ]

    assert texts(view, "#income-positions tbody tr") == [
             "Big Payer EUR 1,700.00 0.00 1,700.00 1,700.00 2 2025-05-15",
             "Interest EUR 210.00 0.00 210.00 210.00 2 2025-06-01",
             "Small Payer EUR 100.00 20.00 80.00 80.00 1 2025-05-15"
           ]

    table = node!(view, "#income-annual details[data-role='income-annual-disclosure']")
    assert text(table, "summary") == "Data as table"
    assert [_chevron] = Floki.find(table, "summary .disclosure-chevron")

    assert text(table, "[data-role='disclosure-purpose']") ==
             "Year × month, dividends and interest apart — the chart data without the chart."

    assert length(Floki.find(table, "tbody tr")) == 4
  end

  defp series(node), do: node |> Floki.attribute("data-series") |> List.first()

  defp left(label), do: label |> attribute("span", "style") |> String.split(";") |> hd()

  defp height(bar),
    do: bar |> Floki.attribute("height") |> List.first() |> Float.parse() |> elem(0)

  # User story:
  # As the operator reading the chart after a year without income,
  # I want that year to keep its place,
  # so that the chart does not misrepresent time.
  #
  # Acceptance criteria:
  # - Years are continuous between the first and the last booking; a year
  #   without bookings has an empty bar and shows "–".
  test "years are continuous and an empty year shows a dash", %{conn: conn} do
    world = base_world()
    book_cash!(world, "interest", "120", ~D[2023-05-15])
    book_cash!(world, "interest", "12.50", ~D[2026-05-15])

    view = open(conn, "/cashflow")

    assert texts(view, "#income-chart button.income-bar-label") ==
             ["2023 120.00", "2024 –", "2025 –", "2026 12.50"]

    assert for(
             bar <- view |> document() |> Floki.find("#income-chart rect[data-empty='true']"),
             do: attribute(bar, "rect", "data-year")
           ) == ["2024", "2025"]
  end

  # User story:
  # As the operator reading a facet's year × month matrix,
  # I want every month's figure per series, a quiet dash where a month reads
  # zero, and the year's totals,
  # so that the figures that count are what the eye finds.
  #
  # Acceptance criteria:
  # - Income splits dividends, before their tax, from interest; Trades shows the
  #   realized result by close date; Flows shows deposits, withdrawals and the
  #   year's net; Costs shows fees and taxes with a refund netted, and a Total
  #   row with a cell per month.
  # - What reads zero in a month is a dash, a result of -0.004 as well as
  #   nothing at all, never "0.00" or "-0.00"; a year's total stays a figure.
  # - The newest year leads.
  test "every facet's matrix prints its months, its dashes and its totals", %{conn: conn} do
    world = base_world()
    payer = create_security!(name: "Payer Inc", ticker: "PAY")
    nordwind = create_security!(name: "Nordwind Industrie AG", ticker: "NWI")
    charged = create_security!(name: "Charged ETF", ticker: "CHG")

    buy!(world, nordwind, quantity: "1", price: "100.004", date: ~D[2025-01-12])
    sell!(world, nordwind, quantity: "1", price: "100", date: ~D[2025-02-16])
    book_cash!(world, "fee", "5.00", ~D[2025-03-05])

    deposit!(world, "1000.00", ~D[2026-01-10])

    buy!(world, charged,
      quantity: "10",
      price: "100",
      fees: "9.90",
      taxes: "2.10",
      date: ~D[2026-01-15]
    )

    book_cash!(world, "dividend", "80", ~D[2026-02-10], security_id: payer.id, taxes: "20")
    book_cash!(world, "removal", "200.00", ~D[2026-02-20])
    book_cash!(world, "tax_refund", "10.00", ~D[2026-03-05])
    sell!(world, charged, quantity: "10", price: "120", date: ~D[2026-04-10])

    matrices = %{
      "income" => [
        row(["2026 (EUR)", "Dividends"], %{2 => "100.00"}, "100.00"),
        row(["Interest"], %{}, "0.00")
      ],
      "realized" => [
        row(["2026 (EUR)"], %{4 => "188.00"}, "188.00"),
        row(["2025 (EUR)"], %{}, "0.00")
      ],
      "flows" => [
        row(["2026 (EUR)", "Deposits"], %{1 => "1,000.00"}, "1,000.00"),
        row(["Withdrawals"], %{2 => "200.00"}, "200.00"),
        ["Net"] ++ List.duplicate("", 12) ++ ["800.00"]
      ],
      "costs" => [
        row(["2026 (EUR)", "Fees"], %{1 => "9.90"}, "9.90"),
        row(["Taxes"], %{1 => "2.10", 2 => "20.00", 3 => "-10.00"}, "12.10"),
        row(["Total"], %{1 => "12.00", 2 => "20.00", 3 => "-10.00"}, "22.00"),
        row(["2025 (EUR)", "Fees"], %{3 => "5.00"}, "5.00"),
        row(["Taxes"], %{}, "0.00"),
        row(["Total"], %{3 => "5.00"}, "5.00")
      ]
    }

    shown =
      for {tab, _rows} <- matrices, into: %{} do
        {tab, conn |> open("/cashflow?tab=#{tab}") |> matrix("##{tab}-annual")}
      end

    assert shown == matrices
  end

  # User story:
  # As a German-locale maintainer reading the annual matrix,
  # I want the month column headers in my language,
  # so that the German page does not leak English month abbreviations.
  test "the matrix's month headers follow the page's language", %{conn: conn} do
    book_cash!(base_world(), "interest", "100", ~D[2025-03-15])

    months = fn path ->
      conn |> open(path) |> texts("#income-annual thead th") |> Enum.slice(2, 12)
    end

    assert months.("/cashflow?locale=de") ==
             ~w(Jan Feb Mär Apr Mai Jun Jul Aug Sep Okt Nov Dez)

    assert months.("/cashflow?locale=en") ==
             ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)
  end

  # User story:
  # As the operator who spots a strong year,
  # I want to press that year and see its months, how the year built up and
  # every payment in it,
  # so that I see when the income landed without hunting through the matrix.
  #
  # Acceptance criteria:
  # - The year opens from its label under the chart, from its bar and from the
  #   matrix; "Close" closes it again.
  # - The months are bars on the scale of the highest one. The running total
  #   carries each month and every month before it, so a month without a
  #   booking repeats the one before.
  # - Both charts are images whose names say what they show.
  # - The year's payments stand under "Data as table", another year's do not.
  test "a pressed year opens its months, its running total and its payments", %{conn: conn} do
    world = base_world()
    payer = create_security!(name: "Payer Inc", ticker: "PAY")

    book_cash!(world, "interest", "15", ~D[2025-06-30])
    book_cash!(world, "dividend", "80", ~D[2026-02-10], security_id: payer.id, taxes: "20")
    book_cash!(world, "dividend", "50", ~D[2026-04-10], security_id: payer.id)
    book_cash!(world, "interest", "25", ~D[2026-04-20])

    view = open(conn, "/cashflow")

    for control <- [
          "#income-annual button.link-button[phx-value-year='2026']",
          "#income-chart rect[data-series='dividends'][data-year='2026']",
          "#income-chart button.income-bar-label[data-year='2026']"
        ] do
      refute has_element?(view, "#income-detail"), control
      view |> element(control) |> render_click()
      assert text(view, "#income-detail h2") == "Payments in 2026 Close", control
      view |> element("#income-detail button", "Close") |> render_click()
    end

    refute has_element?(view, "#income-detail")
    view |> element("#income-chart button[data-year='2026']") |> render_click()
    detail = node!(view, "#income-detail")

    assert attribute(detail, "#income-month-chart svg[role='img']", "aria-label") ==
             "Income per month in 2026"

    bars = Floki.find(detail, "#income-month-chart .income-month-bar")
    assert Enum.map(bars, &attribute(&1, "rect", "data-month")) == Enum.map(1..12, &to_string/1)
    assert Enum.map(bars, &height/1) == [0.0, 100.0, 0.0, 75.0] ++ List.duplicate(0.0, 8)

    assert attribute(detail, "#income-accumulated-chart svg[role='img']", "aria-label") ==
             "Accumulated dividends and interest through 2026"

    assert for(
             month <- Floki.find(detail, "#income-accumulated-chart [data-month]"),
             do: attribute(month, "span[data-total]", "data-total")
           ) == ["0", "100", "100"] ++ List.duplicate("175", 9)

    # The line starts on the ground and reaches the top with the year's total.
    assert attribute(detail, "#income-accumulated-chart polyline", "points") ==
             "0,100.0 1,42.86 2,42.86 3,0.0 4,0.0 5,0.0 6,0.0 7,0.0 8,0.0 9,0.0 10,0.0 11,0.0"

    table = node!(detail, "details[data-role='income-payments-disclosure']")
    assert text(table, "summary") == "Data as table"

    assert texts(table, "tbody tr") == [
             "2026-02-10 Dividend Payer Inc 100.00 20.00 80.00 EUR 80.00",
             "2026-04-10 Dividend Payer Inc 50.00 0.00 50.00 EUR 50.00",
             "2026-04-20 Interest Interest 25.00 0.00 25.00 EUR 25.00"
           ]
  end

  # User story:
  # As the operator reading a year's payments for tax,
  # I want gross, tax and net in the currency the Currency column names and the
  # converted net in a column of its own,
  # so that 25.00 withheld reads as 25.00 USD and never as euros labelled USD.
  #
  # Acceptance criteria:
  # - "Per position" has a row per payment currency; taxed interest that names
  #   no security stands under "Interest", a coupon under its bond, both with
  #   their gross, tax and net.
  # - "Top contributors" lists a security once, its rows of every payment
  #   currency summed in the portfolio's.
  # - A pressed year's payments have the same columns, and the line above them
  #   says that the net is also in EUR.
  test "a payment's figures stand under its currency, the converted net beside", %{conn: conn} do
    put_rate!("USD", ~D[2025-04-09], "1.25")
    put_rate!("USD", ~D[2025-10-06], "1.10")

    world = base_world()
    dollars = %{world | cash: cash!(world.portfolio, "Dollar Cash", "USD")}
    payer = create_security!(name: "Dollar Payer", ticker: "SDP", currency: "USD")
    bond = create_security!(name: "Rail Bond 2031", ticker: "RLB", asset_class: "bond")
    dividend = %{security_id: payer.id, currency_code: "USD"}

    book_cash!(dollars, "dividend", "100.00", ~D[2025-04-15], Map.put(dividend, :taxes, "25.00"))
    book_cash!(world, "dividend", "30.00", ~D[2025-06-02], security_id: payer.id)
    book_cash!(world, "interest", "36.81", ~D[2025-06-30], taxes: "13.19")
    book_cash!(world, "interest", "7.50", ~D[2025-09-15], security_id: bond.id, taxes: "2.50")
    book_cash!(dollars, "dividend", "44.00", ~D[2025-10-15], Map.put(dividend, :taxes, "11.00"))

    view = open(conn, "/cashflow")

    assert texts(view, "#income-positions thead th") ==
             ~w(Security Currency Gross) ++
               ["Withheld tax", "Net", "Net (EUR)", "Payments", "Last payment"]

    assert texts(view, "#income-positions tbody tr") == [
             "Dollar Payer USD 180.00 36.00 144.00 120.00 2 2025-10-15",
             "Interest EUR 50.00 13.19 36.81 36.81 1 2025-06-30",
             "Dollar Payer EUR 30.00 0.00 30.00 30.00 1 2025-06-02",
             "Rail Bond 2031 EUR 10.00 2.50 7.50 7.50 1 2025-09-15"
           ]

    assert texts(view, "#income-top-contributors li") == [
             "Dollar Payer 180.00 net 150.00",
             "Interest 50.00 net 36.81",
             "Rail Bond 2031 10.00 net 7.50"
           ]

    view |> element("#income-chart button[data-year='2025']") |> render_click()
    payments = node!(view, "#income-detail details[data-role='income-payments-disclosure']")

    assert text(payments, "[data-role='disclosure-purpose']") ==
             "Every payment of the year with gross, tax and net in its currency, the net also in EUR."

    assert texts(payments, "thead th") ==
             ~w(Date Type Security Gross Tax Net Currency) ++ ["Net (EUR)"]

    assert texts(payments, "tbody tr") == [
             "2025-04-15 Dividend Dollar Payer 125.00 25.00 100.00 USD 80.00",
             "2025-06-02 Dividend Dollar Payer 30.00 0.00 30.00 EUR 30.00",
             "2025-06-30 Interest Interest 50.00 13.19 36.81 EUR 36.81",
             "2025-09-15 Interest Rail Bond 2031 10.00 2.50 7.50 EUR 7.50",
             "2025-10-15 Dividend Dollar Payer 55.00 11.00 44.00 USD 40.00"
           ]
  end

  # User story (security review 2026-10-12, K07; #1293):
  # As the operator whose payments have no stored rate,
  # I want them out of every figure, named in the note and listed in their own
  # currency in the year they were paid,
  # so that I read a total for what it is, and the note's count points at rows I
  # can see.
  #
  # Acceptance criteria:
  # - A year with nothing but such payments keeps its label under the chart: a
  #   dash that says why, never "0.00".
  # - The note names each currency with its securities and says "Interest" for
  #   the interest that names none.
  # - A pressed year lists such a payment with its own figures and "not
  #   convertible" for the converted net, also beside payments that converted.
  # - 100.00 EUR and 3,300.00 TWD are nowhere 3,400.00.
  test "a payment without a rate is out of the figures, named and listed", %{conn: conn} do
    world = base_world()
    dollars = %{world | cash: cash!(world.portfolio, "Dollar Cash", "USD")}
    taipei = %{world | cash: cash!(world.portfolio, "Taipei Cash", "TWD")}

    payer = create_security!(name: "Payer Inc", ticker: "PAY")
    dollar_payer = create_security!(name: "Dollar Payer", ticker: "SDP", currency: "USD")
    taipei_payer = create_security!(name: "Taipei Payer", ticker: "STP", currency: "TWD")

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

    view = open(conn, "/cashflow")

    assert texts(view, "#income-chart button.income-bar-label") == ["2024 —", "2025 100.00"]

    assert attribute(view, "#income-chart .income-bar-label[data-year='2024'] span", "title") ==
             "2 payments not convertible — in no total"

    assert text(view, "#income-excluded .data-note__text") =~
             "3 payments could not be converted — no stored exchange rate to EUR on or before " <>
               "their booking dates — and are excluded from every total. " <>
               "Affected currencies: TWD (Taipei Payer), USD (Dollar Payer, Interest)."

    assert texts(view, "#income-positions tbody tr") ==
             ["Payer Inc EUR 100.00 0.00 100.00 100.00 1 2025-03-14"]

    refute render(view) =~ "3,400.00"

    for {year, payments} <- [
          {"2024",
           [
             "2024-03-01 Dividend Dollar Payer 20.00 0.00 20.00 USD — not convertible",
             "2024-09-30 Interest Interest 5.00 0.00 5.00 USD — not convertible"
           ]},
          {"2025",
           [
             "2025-03-14 Dividend Payer Inc 100.00 0.00 100.00 EUR 100.00",
             "2025-03-17 Dividend Taipei Payer 3,300.00 0.00 3,300.00 TWD — not convertible"
           ]}
        ] do
      view |> element("#income-chart button[data-year='#{year}']") |> render_click()
      assert texts(view, "#income-detail tbody tr") == payments, year
    end
  end

  # User story (#1293's review):
  # As the operator whose payments all lack a rate,
  # I want "Per position" to say they could not be converted,
  # so that I do not read the table as "nothing was paid".
  test "with no payment converted Per position says so and points to the note", %{conn: conn} do
    francs = base_world(currency: "EUR", cash_currency: "CHF")
    payer = create_security!(name: "Franc Payer", ticker: "SFP", currency: "CHF")

    book_cash!(francs, "dividend", "40.00", ~D[2025-05-02],
      security_id: payer.id,
      currency_code: "CHF"
    )

    view = open(conn, "/cashflow")

    assert text(view, "#income-positions") ==
             "Per position 1 payment could not be converted to EUR, so no position has a " <>
               "figure — the note above names it."

    assert text(view, "#income-excluded .data-note__text") =~
             "1 payment could not be converted — no stored exchange rate to EUR on or before " <>
               "its booking date — and is excluded from every total. " <>
               "Affected currency: CHF (Franc Payer)."

    assert conn |> german() |> open("/cashflow") |> text("#income-positions .empty-state") ==
             "1 Zahlung konnte nicht nach EUR umgerechnet werden, daher hat keine Position " <>
               "einen Betrag — der Hinweis oben nennt sie."
  end

  # User story:
  # As the owner who does not read code,
  # I want each month's bar total in a drilled year held against the income
  # read the agent gets for the same portfolio,
  # so that the bar the operator hovers and the API's month cannot drift
  # apart unnoticed.
  #
  # Acceptance criteria (the registry row `income_live.ex month_bars/2` in
  # page_figures_have_a_twin_test.exs):
  # - Period: the calendar months of 2025, the drilled year.
  # - Each of the twelve bars' totals (its tooltip) equals the read's
  #   `annual[2025].months[m]` dividends + interest, a month the read does
  #   not list reading 0.00; March holds a dividend with tax withheld and an
  #   interest booking, so both terms count.
  test "a drilled month's bar total is the income read's dividends plus interest",
       %{conn: conn} do
    world = base_world()
    payer = create_security!(name: "Linden Payer AG", ticker: "LPA")

    book_cash!(world, "dividend", "73.62", ~D[2025-03-14], security_id: payer.id, taxes: "26.38")
    book_cash!(world, "interest", "4.17", ~D[2025-03-31])
    book_cash!(world, "dividend", "120.05", ~D[2025-09-19], security_id: payer.id)
    book_cash!(world, "interest", "0.83", ~D[2025-12-31])

    view = open(conn, "/cashflow")
    view |> element("#income-chart button[data-year='2025']") |> render_click()
    page = texts(view, "#income-month-chart .income-month-bar title")

    [%{"year" => 2025, "months" => months}] =
      api_data("/api/v1/portfolios/#{world.portfolio.id}/income")["annual"]

    read =
      for {name, month} <-
            Enum.with_index(~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec), 1) do
        cell = Map.get(months, "#{month}", %{"dividends" => "0", "interest" => "0"})
        total = Decimal.add(Decimal.new(cell["dividends"]), Decimal.new(cell["interest"]))
        "#{name}: #{total |> Decimal.to_string() |> money()}"
      end

    assert page == read
    assert "Mar: 104.17" in page and "Sep: 120.05" in page and "Dec: 0.83" in page
  end

  # User story:
  # As a maintainer reading the income chart on a phone,
  # I want every year bar and its label reachable on a 375px viewport,
  # so that the chart is usable on mobile instead of being cut off to the
  # right with no way to scroll to the missing bars.
  #
  # Acceptance criteria:
  # - The chart content (SVG + labels) sits inside a track wrapped by a
  #   scrollable container (own overflow-x scroller, UX-DR15).
  # - The track never compresses below its labels' intrinsic width, so on a
  #   narrow viewport the container scrolls instead of clipping.
  # - Desktop is unaffected: the track still spans the full width when the
  #   container is wide enough.
  test "income charts scroll horizontally on narrow viewports", %{conn: conn} do
    book_cash!(base_world(), "interest", "100", ~D[2025-03-15])

    view = open(conn, "/cashflow")

    # Annual chart: SVG and labels share one scrollable track.
    assert has_element?(view, "#income-chart .income-chart-track svg.income-bars")
    assert has_element?(view, "#income-chart .income-chart-track .income-bar-labels")

    # The month drilldown chart takes the same treatment.
    view |> element("#income-chart button[data-year='2025']") |> render_click()
    assert has_element?(view, "#income-month-chart .income-chart-track svg.income-bars")

    # The scroller/track pair is backed by CSS: the container scrolls,
    # the track keeps its intrinsic minimum width and full-width default.
    app_css = File.read!("priv/static/app.css")
    assert app_css =~ ~r/\.income-chart\s*\{[^}]*overflow-x:\s*auto/s
    assert app_css =~ ~r/\.income-chart-track\s*\{[^}]*min-width:\s*max-content/s

    # UX-DR15's affordance clause: the scrolled block sits in a bordered,
    # radiused container so its edge reads as an edge, not as a cut
    # (review finding; mirrors .data-table-wrapper).
    assert app_css =~ ~r/\.income-chart\s*\{[^}]*border:\s*1px solid var\(--color-border\)/s
    assert app_css =~ ~r/\.income-chart\s*\{[^}]*border-radius:\s*var\(--radius-md\)/s
  end
end
