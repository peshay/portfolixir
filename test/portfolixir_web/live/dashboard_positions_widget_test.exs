defmodule PortfolixirWeb.DashboardPositionsWidgetTest do
  # „Positionen“ on the starter „Bestände“: the table in the columns the
  # operator picked. Which columns the picker offers, and how it opens and
  # closes, is components/column_picker_test.exs; under which width the table
  # is rows is test/portfolixir_web/dashboard/widgets/positions_test.exs; the
  # rule for two securities of one name is
  # test/portfolixir_web/security_names_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      day: 1,
      deliver_untraded!: 3,
      deposit!: 3,
      put_quote!: 3,
      put_rate!: 3,
      rate_day: 0,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, open: 2, text: 1, text: 2, texts: 2, texts: 3]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets

  @table "#dashboard-positions-positions-table"

  defp heads(view), do: texts(view, @table <> " thead th")

  # The table's rows, each cell as it reads.
  defp rows(view) do
    for row <- view |> document() |> Floki.find(@table <> " tbody tr"),
        do: row |> Floki.find("td") |> Enum.map(&text/1)
  end

  # The starter in English or German, its positions in `columns`.
  defp holdings(conn, language, columns) do
    view = conn |> in_language(language) |> open(starter_path!("holdings"))
    render_change(view, "set_holdings_columns", %{"columns" => columns})
    view
  end

  defp in_language(conn, "en"), do: conn
  defp in_language(conn, "de"), do: german(conn)

  # User story (#814; AGENTS.md → "API And MCP Coverage"):
  # As a local portfolio maintainer,
  # I want the holdings projection's fields on the positions table,
  # behind a column picker that remembers my choice,
  # so that the fields an agent reads over `fields=` are readable by me too.
  #
  # Acceptance criteria:
  # - Before a pick the table shows depot, security and quantity.
  # - A pick shows exactly the picked columns, and the browser is told to
  #   store them under the key the table's hook restores from.
  # - The security's column carries the name's class (`cell-name`), which its
  #   width keys on, wherever the pick puts it.
  # - The hook's event applies a stored choice; an empty choice shows the
  #   first columns again, never a table without a column.
  test "the picked columns are shown, stored and restored", %{conn: conn} do
    world = base_world(depot_name: "Demo Depot")
    security = create_security!(name: "Column Co", isin: "XSWPOSLV0018")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-05])
    put_quote!(security, ~D[2026-01-06], "120")

    view = open(conn, starter_path!("holdings"))
    assert heads(view) == ["Depot", "Security", "Quantity"]
    assert rows(view) == [["Demo Depot", "Column Co", "10"]]
    assert texts(view, @table <> " .cell-name") == ["Security", "Column Co"]

    view |> element("#dashboard-positions-column-toggle") |> render_click()
    picked = ["security", "isin", "latest_price", "market_value"]
    view |> form("#dashboard-positions-column-form", %{"columns" => picked}) |> render_change()

    assert_push_event(view, "column-prefs-changed", %{
      key: "wealth.holdings.columns",
      columns: ^picked
    })

    assert heads(view) == ["Security", "ISIN", "Latest price", "Market value"]
    assert rows(view) == [["Column Co", "XSWPOSLV0018", "120.00 EUR", "1,200.00 EUR"]]
    assert texts(view, @table <> " .cell-name") == ["Security", "Column Co"]

    view
    |> element(
      "#dashboard-positions-positions-wrapper[phx-hook='ColumnPrefs']" <>
        "[data-storage-key='wealth.holdings.columns'][data-restore-event='set_holdings_columns']"
    )
    |> render_hook("set_holdings_columns", %{"columns" => ["security", "currency"]})

    assert rows(view) == [["Column Co", "EUR"]]

    view |> form("#dashboard-positions-column-form", %{"columns" => [""]}) |> render_change()
    assert heads(view) == ["Depot", "Security", "Quantity"]
  end

  # User story (#1125, board 04 of 2026-10-09, pick N5 A; Sprint 20 β B3):
  # As the operator who switched on the value columns,
  # I want money to read as money, a price as the history prints a stored
  # price, and a return as a percentage,
  # so that a market value reads "2.569,68 EUR", not "2.569,676EUR", an
  # average cost of 100 ÷ 3 does not print 28 digits, and +11.0 % is not
  # printed as the raw fraction.
  #
  # Acceptance criteria:
  # - Market value and P&L read at two places, a price at two to four, a
  #   P&L % at one, each in the language's separators.
  # - Every money figure names its currency after a space, also where the
  #   column "Currency" is not picked.
  # - P&L and P&L % carry their sign and its colour.
  test "money, prices and returns read in the reader's figures", %{conn: conn} do
    world = base_world()

    for {name, trades, close} <- [
          {"Halvorsen Shipping AS", [{"52", "21.25"}], "20"},
          {"Nordwind Industrie AG", [{"20", "115.77"}], "128.4838"},
          {"Saltmarsh Logistics SE", [{"1", "30"}, {"2", "35"}], "34.1"}
        ] do
      security = create_security!(name: name)

      for {quantity, price} <- trades,
          do: buy!(world, security, quantity: quantity, price: price, date: ~D[2026-01-05])

      put_quote!(security, ~D[2026-01-06], close)
    end

    columns =
      ~w(security quantity avg_cost latest_price market_value unrealized_pnl_abs unrealized_pnl_pct)

    table = [
      {"en",
       [
         [
           "Halvorsen Shipping AS",
           "52",
           "21.25 EUR",
           "20.00 EUR",
           "1,040.00 EUR",
           "−65.00 EUR",
           "−5.9%"
         ],
         [
           "Nordwind Industrie AG",
           "20",
           "115.77 EUR",
           "128.4838 EUR",
           "2,569.68 EUR",
           "+254.28 EUR",
           "+11.0%"
         ],
         [
           "Saltmarsh Logistics SE",
           "3",
           "33.3333 EUR",
           "34.10 EUR",
           "102.30 EUR",
           "+2.30 EUR",
           "+2.3%"
         ]
       ]},
      {"de",
       [
         [
           "Halvorsen Shipping AS",
           "52",
           "21,25 EUR",
           "20,00 EUR",
           "1.040,00 EUR",
           "−65,00 EUR",
           "−5,9\u00A0%"
         ],
         [
           "Nordwind Industrie AG",
           "20",
           "115,77 EUR",
           "128,4838 EUR",
           "2.569,68 EUR",
           "+254,28 EUR",
           "+11,0\u00A0%"
         ],
         [
           "Saltmarsh Logistics SE",
           "3",
           "33,3333 EUR",
           "34,10 EUR",
           "102,30 EUR",
           "+2,30 EUR",
           "+2,3\u00A0%"
         ]
       ]}
    ]

    for {language, [loss | gains] = expected} <- table do
      view = holdings(conn, language, columns)
      assert {language, rows(view)} == {language, expected}

      # The currency is the figure's quiet suffix; the signed columns, the
      # last two, wear the colour of their sign.
      assert texts(view, @table <> " small.value-suffix") == List.duplicate("EUR", 12)
      assert texts(view, @table <> " td.is-negative") == Enum.take(loss, -2)
      assert texts(view, @table <> " td.is-positive") == Enum.flat_map(gains, &Enum.take(&1, -2))
    end
  end

  # User story (#1332, and the D-9 finding that rides it; ADR-0010's
  # amendment of 2026-06-10; Sprint 22 plan D-1 and D-6, board 02 ①, and its
  # closing act, S3):
  # As a local portfolio maintainer,
  # I want every position valued by the rule the total uses, in the total's
  # currency, and a position in no total to say why,
  # so that the rows add up to the securities' figure above them, a USD row
  # included.
  #
  # Acceptance criteria:
  # - A position without a quote reads its last own trade price with
  #   "Trade price · <date>", its market value and its P&L, never "—".
  # - A USD position's market value is in EUR at the latest stored rate; its
  #   price and its P&L stay in USD.
  # - A position without a price, and a CHF one that no exchange rate
  #   reaches, name their reason and are in no total.
  # - The rows' market values, 96 + 1,200 + 1,100, are the securities' figure
  #   of the total.
  # - The section's line says what a row is and what values it, not where the
  #   table's figures come from (#1090); its ⓘ says what the total sums.
  test "every row is valued by the total's rule, or says why it is in no total", %{conn: conn} do
    world = base_world(depot_name: "Demo Depot")

    helios = create_security!(name: "Helios Example SE")
    buy!(world, helios, quantity: "4", price: "18.00", date: ~D[2025-01-10])
    buy!(world, helios, quantity: "1", price: "19.20", date: ~D[2025-03-14])

    deliver_untraded!(world, create_security!(name: "Placeholder Bond"), "5")

    quoted = create_security!(name: "Quoted Equity AG")
    buy!(world, quoted, quantity: "10", price: "100", date: ~D[2025-01-05])
    put_quote!(quoted, ~D[2025-06-30], "120.00")

    swiss =
      add_depot(world.portfolio, cash_name: "Francs", depot_name: "Swiss Depot", currency: "CHF")

    alpine = create_security!(name: "Alpine Example AG", currency: "CHF")
    deliver_untraded!(Map.merge(world, swiss), alpine, "3")
    put_quote!(alpine, ~D[2025-06-30], "50.00")

    us = add_depot(world.portfolio, cash_name: "Dollars", depot_name: "US Depot", currency: "USD")
    arbolia = create_security!(name: "Arbolia Example Inc", currency: "USD")

    buy!(Map.merge(world, us), arbolia,
      quantity: "10",
      price: "110",
      date: ~D[2025-01-06],
      currency: "USD"
    )

    put_quote!(arbolia, ~D[2025-06-30], "121.00")
    # The later of the two rates is the one that counts: 968.00 at the first.
    for rate <- ["1.25", "1.10"], do: put_rate!("USD", rate_day(), rate)

    table = [
      {"en",
       [
         ["Helios Example SE", "19.20 EUR Trade price · 2025-03-14", "96.00 EUR", "+4.80 EUR"],
         ["Placeholder Bond", "— no price · not in the total", "—", "—"],
         ["Quoted Equity AG", "120.00 EUR", "1,200.00 EUR", "+200.00 EUR"],
         [
           "Alpine Example AG",
           "50.00 CHF",
           "— no exchange rate · not in the total",
           "+150.00 CHF"
         ],
         ["Arbolia Example Inc", "121.00 USD", "1,100.00 EUR", "+110.00 USD"]
       ], "2,396.00",
       {"One row per depot and security, valued at the newer of the latest stored close " <>
          "and the last own booked price.", "Market value in EUR, the figure the total sums."}},
      {"de",
       [
         ["Helios Example SE", "19,20 EUR Handelspreis · 14.03.2025", "96,00 EUR", "+4,80 EUR"],
         ["Placeholder Bond", "— kein Preis · nicht in der Summe", "—", "—"],
         ["Quoted Equity AG", "120,00 EUR", "1.200,00 EUR", "+200,00 EUR"],
         [
           "Alpine Example AG",
           "50,00 CHF",
           "— ohne Wechselkurs · nicht in der Summe",
           "+150,00 CHF"
         ],
         ["Arbolia Example Inc", "121,00 USD", "1.100,00 EUR", "+110,00 USD"]
       ], "2.396,00",
       {"Eine Zeile je Depot und Wertpapier, bewertet zum neueren aus zuletzt gespeichertem " <>
          "Kurs und letztem eigenen Buchungspreis.", "Marktwert in EUR, wie ihn die Summe zählt."}}
    ]

    for {language, expected, total, {line, tip}} <- table do
      view = holdings(conn, language, ~w(security latest_price market_value unrealized_pnl_abs))
      assert {language, rows(view)} == {language, expected}

      # The securities' part of the total, then the cash.
      assert [^total, _cash] = texts(view, ".key-figures__split b")

      assert text(view, "[data-role='positions-basis']") =~ line
      assert text(view, "[data-role='positions-basis'] [role='tooltip']") == tip
    end
  end

  # User story (#1124, Sprint 20 plan D-8; ADR-0024):
  # As a local portfolio maintainer with a second portfolio,
  # I want the table to read the dashboard's view, over every portfolio,
  # so that a holding the totals count is a row I can find.
  #
  # Acceptance criteria:
  # - Under Everything the table lists every portfolio's holdings, one whose
  #   base currency is the dollar among them; under a view the positions it
  #   holds, and no others.
  test "the rows are the view's, over every portfolio", %{conn: conn} do
    home = base_world(name: "Home", cash_name: "Home Cash", depot_name: "Home Depot")

    overseas =
      base_world(name: "Overseas", currency: "USD", cash_name: "Away", depot_name: "Away Depot")

    for {world, name, currency} <- [
          {home, "Alpha Works", "EUR"},
          {overseas, "Bravo Freight", "USD"}
        ] do
      security = create_security!(name: name, currency: currency)
      buy!(world, security, quantity: "4", price: "50", date: day(-30), currency: currency)
    end

    bucket = bucket!("Overseas")

    :ok =
      Buckets.set_depot_default_buckets(Actor.owner_ui(), overseas.depot, [bucket.id])

    scoped = view!("Overseas view", [bucket])
    path = starter_path!("holdings")

    for {scope, names} <- [
          {"total", ["Bravo Freight", "Alpha Works"]},
          {scoped.id, ["Bravo Freight"]}
        ] do
      page = open(conn, path <> "?scope=#{scope}")
      assert {scope, texts(page, @table <> " tbody td.cell-name")} == {scope, names}
    end
  end

  # User story (#1065 and #1057; board 06, picks J6 A and J6.2 A;
  # EXPERIENCE.md → UX-DR27):
  # As the operator reading my positions on a phone,
  # I want each position led by its quantity under its name, and two
  # securities of one name told apart,
  # so that the quantity is on the screen without a sideways swipe and no row
  # reads as another one printed twice.
  #
  # Acceptance criteria:
  # - The one table lists a position per row by depot, then name; where a
  #   narrow tile draws it as rows, the security names a row, the quantity
  #   leads it with all its stored digits, and the depot stands under both.
  # - Two securities of one name carry their ISIN, else their WKN, else their
  #   number ("no. 42", "Nr. 42"), in one depot or in two; where one has only an ISIN and the other only a WKN,
  #   both carry their number. One security in two depots carries none.
  test "a position is led by its quantity, two of one name told apart", %{conn: conn} do
    first = base_world(depot_name: "Demo Depot")

    second =
      Map.merge(first, add_depot(first.portfolio, cash_name: "Cash 2", depot_name: "Depot 2"))

    hold = fn world, security, quantity ->
      buy!(world, security, quantity: quantity, price: "10", date: ~D[2026-01-05])
      security
    end

    harbour_a =
      hold.(first, create_security!(name: "Harbour Mills plc", isin: "XSWPOSLV0026"), "2")

    harbour_b = hold.(first, create_security!(name: "Harbour Mills plc", wkn: "WPOSL1"), "4")
    hold.(first, create_security!(name: "Juniper Rail AG", isin: "XSWPOSLV0034"), "18")
    hold.(first, create_security!(name: "Juniper Rail AG", isin: "XSWPOSLV0042"), "9")
    nordwind = hold.(first, create_security!(name: "Nordwind Industrie AG"), "25")
    orchid_a = hold.(first, create_security!(name: "Orchid Bay plc"), "1")
    orchid_b = hold.(first, create_security!(name: "Orchid Bay plc"), "0.333333333333")
    hold.(first, create_security!(name: "Pinecrest Utilities SA", wkn: "WPOSL2"), "8")
    hold.(first, create_security!(name: "Pinecrest Utilities SA", wkn: "WPOSL3"), "3")
    hold.(first, create_security!(name: "Quarry Lane AG", isin: "XSWPOSLV0059"), "2.5")
    hold.(second, nordwind, "10")
    hold.(second, create_security!(name: "Quarry Lane AG", isin: "XSWPOSLV0067"), "4")

    names = fn number ->
      [
        {"Demo Depot", "Harbour Mills plc #{number} #{harbour_a.id}"},
        {"Demo Depot", "Harbour Mills plc #{number} #{harbour_b.id}"},
        {"Demo Depot", "Juniper Rail AG ISIN XSWPOSLV0034"},
        {"Demo Depot", "Juniper Rail AG ISIN XSWPOSLV0042"},
        {"Demo Depot", "Nordwind Industrie AG"},
        {"Demo Depot", "Orchid Bay plc #{number} #{orchid_a.id}"},
        {"Demo Depot", "Orchid Bay plc #{number} #{orchid_b.id}"},
        {"Demo Depot", "Pinecrest Utilities SA WKN WPOSL2"},
        {"Demo Depot", "Pinecrest Utilities SA WKN WPOSL3"},
        {"Demo Depot", "Quarry Lane AG ISIN XSWPOSLV0059"},
        {"Depot 2", "Nordwind Industrie AG"},
        {"Depot 2", "Quarry Lane AG ISIN XSWPOSLV0067"}
      ]
    end

    table = [
      {"en", names.("no."), ~w(2 4 18 9 25 1 0.333333333333 8 3 2.5 10 4)},
      {"de", names.("Nr."), ~w(2 4 18 9 25 1 0,333333333333 8 3 2,5 10 4)}
    ]

    for {language, names, quantities} <- table do
      view = conn |> in_language(language) |> open(starter_path!("holdings"))

      # Inline text, as a browser joins it: a name and its identifier stand
      # apart by the space the page has between them.
      cells = &texts(view, "#{@table}[data-rows] #{&1}", sep: "")

      assert {language, Enum.zip(cells.("td[data-column='depot']"), cells.("td[data-name]"))} ==
               {language, names}

      assert cells.("td[data-lead][data-column='quantity']") == quantities
    end
  end

  # User story (#1065; the review of PR γ U4):
  # As the operator of a portfolio with no holdings yet,
  # I want the section to keep its one sentence,
  # so that no empty table and no column control with nothing behind it show.
  #
  # Acceptance criteria:
  # - The section says "No holdings yet"; it draws no table and no "Columns"
  #   toggle.
  test "without a position the section says so and offers no columns", %{conn: conn} do
    deposit!(base_world(), "1000", ~D[2026-01-05])
    view = open(conn, starter_path!("holdings"))

    assert has_element?(view, "#dashboard-positions", "No holdings yet")

    for gone <- [@table, "#dashboard-positions-column-toggle"],
        do: refute(has_element?(view, gone), gone)
  end
end
