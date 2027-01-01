defmodule PortfolixirWeb.DashboardPositionsWidgetTest do
  # „Positionen“ on the starter „Bestände“: the list in the columns the
  # operator picked. Which columns the picker offers, and how it opens and
  # closes, is components/column_picker_test.exs; how one figure is drawn and
  # from which width the list is a table is
  # test/portfolixir_web/dashboard/widgets/positions_test.exs; the rule for two
  # securities of one name is test/portfolixir_web/security_names_test.exs.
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
    only: [document: 1, heard: 2, open: 2, text: 1, text: 2, texts: 2, texts: 3]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias PortfolixirWeb.Format

  @list "#dashboard-positions-list"

  defp heads(view), do: texts(view, @list <> " thead th")

  # The list's entries: the name with what stands under it, then each figure
  # as a screen reader reads it, its amount to the cent.
  defp rows(view) do
    page = view |> document() |> Floki.filter_out("[aria-hidden='true'], .entries__plain")

    for row <- Floki.find(page, @list <> " tbody tr"),
        do: [text(row, "th") | texts(row, "td")]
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
  # - Before a pick the list shows value, share, quantity and result
  #   (ADR-0062, third amendment of 2027-01-01, point 10).
  # - A pick shows exactly the picked columns, and the browser is told to
  #   store them under the key the list's hook restores from.
  # - The hook's event applies a stored choice, one from before the value was
  #   shown included; an empty choice shows the first columns again, never a
  #   list without a figure.
  test "the picked columns are shown, stored and restored", %{conn: conn} do
    world = base_world(depot_name: "Demo Depot")
    security = create_security!(name: "Column Co", isin: "XSWPOSLV0018")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-05])
    put_quote!(security, ~D[2026-01-06], "120")

    first = ["Position", "Value EUR", "Share %", "Quantity", "Result EUR", "Result %"]

    view = open(conn, starter_path!("holdings"))
    assert heads(view) == first
    assert rows(view) == [["Column Co", "1,200.00", "100.0", "10", "+200.00", "+20.0"]]

    view |> element("#dashboard-positions-column-toggle") |> render_click()
    picked = ["market_value", "latest_price", "isin"]
    view |> form("#dashboard-positions-column-form", %{"columns" => picked}) |> render_change()

    assert_push_event(view, "column-prefs-changed", %{
      key: "wealth.holdings.columns",
      columns: ^picked
    })

    assert heads(view) == ["Position", "Value EUR", "Latest price EUR", "ISIN"]
    assert rows(view) == [["Column Co", "1,200.00", "120.00", "XSWPOSLV0018"]]

    view
    |> element(
      "#dashboard-positions-positions-wrapper[phx-hook='ColumnPrefs']" <>
        "[data-storage-key='wealth.holdings.columns'][data-restore-event='set_holdings_columns']"
    )
    |> render_hook("set_holdings_columns", %{"columns" => ["depot", "security", "quantity"]})

    assert rows(view) == [["Column Co", "10", "Demo Depot"]]

    view |> form("#dashboard-positions-column-form", %{"columns" => [""]}) |> render_change()
    assert heads(view) == first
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
  # - Value and result are to the cent for a tooltip and a screen reader and
  #   whole for the eye (the amendment of 2027-01-01, point 2), a price has two
  #   to four places, a result in percent one, each in the language's
  #   separators.
  # - The unit stands once, in the column's head.
  # - The results carry their sign and its colour.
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
      ~w(market_value quantity unrealized_pnl_abs unrealized_pnl_pct avg_cost latest_price)

    less = &Format.signed_decimal(Decimal.new(&1), &2, &3)

    quantity =
      Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
        Gettext.pgettext(PortfolixirWeb.Gettext, "a position's", "Quantity")
      end)

    table = [
      {"en",
       ["Position", "Value EUR", "Quantity", "Result EUR", "Result %", "Avg cost EUR"] ++
         ["Latest price EUR"],
       [
         ["Nordwind Industrie AG", "2,569.68", "20", "+254.28", "+11.0", "115.77", "128.4838"],
         [
           "Halvorsen Shipping AS",
           "1,040.00",
           "52",
           less.("-65", 2, "en"),
           less.("-5.9", 1, "en"),
           "21.25",
           "20.00"
         ],
         ["Saltmarsh Logistics SE", "102.30", "3", "+2.30", "+2.3", "33.3333", "34.10"]
       ], ["2,570", "+254", "1,040", less.("-65", 0, "en"), "102", "+2"]},
      {"de",
       ["Position", "Wert EUR", quantity, "Ergebnis EUR", "Ergebnis %", "Ø Kosten EUR"] ++
         ["Letzter Kurs EUR"],
       [
         ["Nordwind Industrie AG", "2.569,68", "20", "+254,28", "+11,0", "115,77", "128,4838"],
         [
           "Halvorsen Shipping AS",
           "1.040,00",
           "52",
           less.("-65", 2, "de"),
           less.("-5.9", 1, "de"),
           "21,25",
           "20,00"
         ],
         ["Saltmarsh Logistics SE", "102,30", "3", "+2,30", "+2,3", "33,3333", "34,10"]
       ], ["2.570", "+254", "1.040", less.("-65", 0, "de"), "102", "+2"]}
    ]

    for {language, heads, expected, seen} <- table do
      view = holdings(conn, language, columns)
      assert {language, heads(view)} == {language, heads}
      assert {language, rows(view)} == {language, expected}
      assert {language, texts(view, @list <> " .whole-amount__brief")} == {language, seen}

      [gain, loss, other_gain] = expected
      signed = &texts(Floki.filter_out(document(view), ".whole-amount__brief"), &1)
      assert signed.(@list <> " td.is-negative") == Enum.slice(loss, 3, 2)

      assert signed.(@list <> " td.is-positive") ==
               Enum.slice(gain, 3, 2) ++ Enum.slice(other_gain, 3, 2)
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
  # - A USD position's value is in EUR at the latest stored rate; its price and
  #   its result stay in USD, and with more than one currency in the list each
  #   price and result names its own.
  # - A position without a price, and a CHF one that no exchange rate
  #   reaches, name their reason and are in no total and last in the list.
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
         ["Quoted Equity AG", "1,200.00", "+200.00 EUR", "120.00 EUR"],
         ["Arbolia Example Inc", "1,100.00", "+110.00 USD", "121.00 USD"],
         ["Helios Example SE", "96.00", "+4.80 EUR", "19.20 EUR Trade price · 2025-03-14"],
         [
           "Alpine Example AG",
           "no exchange rate · not in the total",
           "+150.00 CHF",
           "50.00 CHF"
         ],
         ["Placeholder Bond"] ++
           ["no price · not in the total", "—", "no price · not in the total"]
       ], "2,396.00",
       {"One row per depot and security, valued at the newer of the latest stored close " <>
          "and the last own booked price.", "Market value in EUR, the figure the total sums."}},
      {"de",
       [
         ["Quoted Equity AG", "1.200,00", "+200,00 EUR", "120,00 EUR"],
         ["Arbolia Example Inc", "1.100,00", "+110,00 USD", "121,00 USD"],
         ["Helios Example SE", "96,00", "+4,80 EUR", "19,20 EUR Handelspreis · 14.03.2025"],
         [
           "Alpine Example AG",
           "ohne Wechselkurs · nicht in der Summe",
           "+150,00 CHF",
           "50,00 CHF"
         ],
         ["Placeholder Bond"] ++
           ["kein Preis · nicht in der Summe", "—", "kein Preis · nicht in der Summe"]
       ], "2.396,00",
       {"Eine Zeile je Depot und Wertpapier, bewertet zum neueren aus zuletzt gespeichertem " <>
          "Kurs und letztem eigenen Buchungspreis.", "Marktwert in EUR, wie ihn die Summe zählt."}}
    ]

    for {language, expected, total, {line, tip}} <- table do
      view = holdings(conn, language, ~w(market_value unrealized_pnl_abs latest_price))
      assert {language, rows(view)} == {language, expected}

      # The securities' part of the total, then the cash.
      assert heard(view, "[data-role='kf-securities'] td[data-lead]") == [total]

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
          {"total", ["Alpha Works", "Bravo Freight"]},
          {scoped.id, ["Bravo Freight"]}
        ] do
      page = open(conn, path <> "?scope=#{scope}")
      assert {scope, texts(page, @list <> " tbody th button [data-name-slot]")} == {scope, names}
    end
  end

  # User story (#1057; board 06, pick J6.2 A; EXPERIENCE.md → UX-DR27):
  # As the operator reading my positions,
  # I want two securities of one name told apart, and a position in each of two
  # depots named by its depot,
  # so that no entry reads as another one printed twice.
  #
  # Acceptance criteria:
  # - Two securities of one name carry their ISIN, else their WKN, else their
  #   number ("no. 42", "Nr. 42"), after the name, in one depot or in two;
  #   where one has only an ISIN and the other only a WKN, both carry their
  #   number. One security in two depots carries none.
  # - With positions in two depots each entry names its depot under its name.
  # - Each entry's quantity has all its stored digits.
  test "two positions of one name are told apart", %{conn: conn} do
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
    hold.(second, create_security!(name: "Quarry Lane AG", isin: "XSWPOSLV0067"), "5")

    # By value, which at one price is the quantity.
    entries = fn number, point ->
      [
        {"Nordwind Industrie AG", "Demo Depot", "25"},
        {"Juniper Rail AG ISIN XSWPOSLV0034", "Demo Depot", "18"},
        {"Nordwind Industrie AG", "Depot 2", "10"},
        {"Juniper Rail AG ISIN XSWPOSLV0042", "Demo Depot", "9"},
        {"Pinecrest Utilities SA WKN WPOSL2", "Demo Depot", "8"},
        {"Quarry Lane AG ISIN XSWPOSLV0067", "Depot 2", "5"},
        {"Harbour Mills plc #{number} #{harbour_b.id}", "Demo Depot", "4"},
        {"Pinecrest Utilities SA WKN WPOSL3", "Demo Depot", "3"},
        {"Quarry Lane AG ISIN XSWPOSLV0059", "Demo Depot", "2#{point}5"},
        {"Harbour Mills plc #{number} #{harbour_a.id}", "Demo Depot", "2"},
        {"Orchid Bay plc #{number} #{orchid_a.id}", "Demo Depot", "1"},
        {"Orchid Bay plc #{number} #{orchid_b.id}", "Demo Depot", "0#{point}333333333333"}
      ]
    end

    for {language, number, point} <- [{"en", "no.", "."}, {"de", "Nr.", ","}] do
      view = conn |> in_language(language) |> open(starter_path!("holdings"))
      entry = &texts(view, "#{@list} tbody #{&1}")

      assert {language,
              Enum.zip([
                entry.("th button"),
                entry.(".entries__note"),
                entry.("td:nth-of-type(3)")
              ])} == {language, entries.(number, point)}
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

    for gone <- [@list, "#dashboard-positions-column-toggle"],
        do: refute(has_element?(view, gone), gone)
  end
end
