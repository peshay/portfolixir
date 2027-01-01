defmodule PortfolixirWeb.DashboardHoldingsWidgetsTest do
  # Sprint 32 W1 (I57; ADR-0062's amendment of 2026-11-25, points 3 and 5;
  # plan D-7; planning board ux-design-2026-11-25-sprint32/02 ①): the
  # sections of Wealth's tab „Bestände“ as section widgets. Each widget's
  # module draws its section on Wealth and on a dashboard, so one code path
  # draws both, and every figure it draws is compared with its route's
  # for the same scope and period. What a module draws from its read alone
  # is in test/portfolixir_web/dashboard/widgets/. Synthetic data only.
  # group: :builtin_classifications -- „Kennzahlen“'s test recolours a class of
  # the built-in tree, whose keys are unique across the database.
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest

  import Portfolixir.DashboardFixtures,
    only: [dashboard!: 2, dashboard!: 3, item: 4, stacked: 1, template_copy!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      put_quote!: 3,
      put_quotes!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      document: 1,
      money: 1,
      node!: 2,
      open: 2,
      pairs: 1,
      settle: 1,
      signed_percent: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Journal
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  defp page(conn, path), do: conn |> open(path) |> document()

  defp signed(value), do: Format.signed_decimal(Decimal.new(value), 2)

  # Two portfolios, each with a cash account and a deposit, one security
  # bought, so the totals hold securities and cash.
  defp seed do
    today = Clock.today()
    home = base_world(name: "Home", cash_name: "Home Cash", depot_name: "Home Depot")
    away = base_world(name: "Away", cash_name: "Away Cash", depot_name: "Away Depot")
    deposit!(home, "12000.25", Date.add(today, -400))
    deposit!(away, "3000.10", Date.add(today, -300))
    security = create_security!(name: "Alpha Werke")
    put_quotes!(security, [{Date.add(today, -390), "100"}, {today, "112.5"}])
    buy!(home, security, quantity: "40", price: "100", date: Date.add(today, -390))
    %{home: home, away: away, security: security}
  end

  # User story:
  # As the operator who keeps Wealth's sections as a dashboard,
  # I want the section „Verrechnungskonten“ as a widget,
  # so that each cash account's balance stands on my dashboard as Wealth
  # shows it, and the same as the API answers.
  #
  # Acceptance criteria:
  # - At „Zeile“ it lists each cash account of the scope with its balance
  #   and currency, equal to GET /api/v1/valuation's cash_balances, in
  #   the order Wealth lists them; Wealth's section lists the same rows.
  # - At S it shows the scope's cash, GET /api/v1/valuation's total_cash.
  # - Setting a balance stays on Accounts & depots: the widget links there.
  test "Verrechnungskonten: each balance as Wealth and the valuation read give it",
       %{conn: conn} do
    seed()
    dashboard!("Bestände", stacked([{"cash_accounts", "row"}, {"cash_accounts", "S"}]))
    valuation = api_data("/api/v1/valuation")
    page = page(conn, "/")
    rows = Floki.find(page, "#dashboard-cash-accounts [data-role='cash-account']")

    assert Enum.map(rows, &{Floki.attribute(&1, "data-cash-account-id"), text(&1)}) ==
             for(
               cash <- valuation["cash_balances"],
               do:
                 {["#{cash["cash_account_id"]}"],
                  "#{cash["name"]} #{money(cash["balance"])} #{cash["currency"]}"}
             )

    assert length(rows) == 2
    assert [_] = Floki.find(page, "#dashboard-cash-accounts a[href='/portfolios']")

    assert text(page, "#dashboard-cash-accounts-2 [data-slot='figure'][data-role='cash-total']") ==
             money(valuation["total_cash"]) <> " EUR"

    assert conn |> page("/portfolio") |> texts("#portfolio-cash [data-role='cash-account']") ==
             Enum.map(rows, &text/1)
  end

  # User story (board 06, variant A; Sprint 41 N4, ADR-0062's amendment of
  # 2026-12-13, point 1: one form in every width class):
  # As the operator who reads Wealth's key figures on a dashboard, at the
  # desk or on a phone,
  # I want the section „Kennzahlen“ with its value bridge whole,
  # so that the total, its split, the period's result, TTWROR and IRR and
  # the bridge stand in one widget, each figure the API's.
  #
  # Acceptance criteria:
  # - The total incl. cash, the securities, the cash and the cash quote
  #   equal GET /api/v1/valuation's; Ergebnis, TTWROR and IRR equal GET
  #   /api/v1/performance?period=1y's, Ergebnis its end_value −
  #   start_value − net_external_flows, the figure Wealth calls the
  #   period's gain.
  # - The widget draws one bridge, Anfang with its date + Nettoflüsse +
  #   Ergebnis = heute for a period that ends today, from the performance
  #   read's start_value, net_external_flows, the result and end_value; its
  #   displayed figures add up to the cent, no gap is said, and the
  #   multiplier is the read's wealth_multiple.
  # - Wealth's key-figure band shows the same TTWROR and result.
  test "Kennzahlen: the totals, the returns and a bridge that adds up, as the API answers",
       %{conn: conn} do
    seed()
    dashboard!("Bestände", stacked([{"wealth_key_figures", "row"}]))
    valuation = api_data("/api/v1/valuation")
    perf = api_data("/api/v1/performance?period=1y")
    widget = conn |> page("/") |> node!("#dashboard-wealth-key-figures")
    at = &text(widget, "[data-role='#{&1}']")

    [start_value, flows, end_value] =
      for key <- ~w(start_value net_external_flows end_value), do: Decimal.new(perf[key])

    result = end_value |> Decimal.sub(start_value) |> Decimal.sub(flows)
    assert perf["end_date"] == Date.to_iso8601(Clock.today())

    assert at.("kf-total") =~ money(valuation["total_with_cash"]) <> " EUR"
    assert at.("kf-securities") == "Securities " <> money(valuation["total_value"])

    assert at.("kf-cash") ==
             "Cash #{money(valuation["total_cash"])} · Cash quote " <>
               Format.percent(Decimal.new(valuation["cash_quote"])) <> "%"

    assert at.("kf-result-value") == signed(result)
    assert at.("kf-ttwror-value") == signed_percent(perf["ttwror"])
    assert at.("kf-irr-value") == signed_percent(perf["irr"])

    start_date = Date.from_iso8601!(perf["start_date"])

    assert at.("key-figures-bridge") ==
             "Start #{Format.date(start_date)} #{money(start_value)} + " <>
               "Net flows #{signed(flows)} + Result #{signed(result)} = " <>
               "today #{money(end_value)} EUR " <>
               "Multiple ×#{Format.plain_decimal(Decimal.new(perf["wealth_multiple"]), 2)}"

    cents = &Decimal.round(&1, 2)

    assert cents.(start_value)
           |> Decimal.add(cents.(flows))
           |> Decimal.add(cents.(result))
           |> Decimal.equal?(cents.(end_value))

    wealth = page(conn, "/portfolio")
    assert text(wealth, "#kpi-ttwror strong") == at.("kf-ttwror-value")
    assert text(wealth, "[data-role='period-gain'] b") == at.("kf-result-value")
  end

  # User story (ADR-0062, amendment of 2026-12-31, points 1 and 2):
  # As the operator whose dashboard holds „Gesamtwert“ and „Kennzahlen“,
  # I want „Kennzahlen“ to draw the parts of the wealth the agent reads too,
  # so that the screen and the agent never name two compositions.
  #
  # Acceptance criteria:
  # - At S, M and „Zeile“ the legend's lines are GET /api/v1/valuation's
  #   by_asset_class, each class by its name with its share, the cash last; S
  #   sums what follows the third class, five being held.
  # - A class wears the colour the operator gave it in the asset-class tree,
  #   as the allocation draws it.
  # - The change moves nothing: a stored dashboard and „Überblick“ draw every
  #   item at the size and the place stored, and the opening stores nothing.
  test "Kennzahlen: the parts of the wealth as the API answers them, no layout moved",
       %{conn: conn} do
    %{home: home} = seed()

    for {class, price} <- [equity: "30", crypto: "20", bond: "15", fund: "10"] do
      security = create_security!(name: "Synthetic #{class}", asset_class: "#{class}")
      buy!(home, security, quantity: "50", price: price, date: Date.add(Clock.today(), -20))
    end

    :ok = Classifications.ensure_builtins()
    tree = Enum.find(Classifications.list_classifications(), &(&1.key == "asset_class"))
    etf = Enum.find(Classifications.list_categories(tree.id), &(&1.key == "etf"))
    {:ok, _etf} = Classifications.recolor_category(Actor.owner_ui(), etf, "#123456")

    mine = dashboard!("Mine", stacked(for size <- ~w(S M row), do: {"wealth_key_figures", size}))
    %{"classes" => classes, "cash" => cash} = api_data("/api/v1/valuation")["by_asset_class"]
    assert length(classes) == 5

    percent = &(Format.percent(Decimal.new(&1)) <> "%")

    lines =
      for part <- classes,
          do: AssetClasses.label(part["asset_class"]) <> " " <> percent.(part["share"])

    cash_line = "Cash " <> percent.(cash["share"])
    [fourth, fifth] = for part <- Enum.drop(classes, 3), do: Decimal.new(part["share"])
    others = "2 more classes " <> percent.(Decimal.to_string(Decimal.add(fourth, fifth)))

    page = page(conn, "/dashboards/#{mine.id}")

    for {size, expected} <- [
          {"S", Enum.take(lines, 3) ++ [others, cash_line]},
          {"M", lines ++ [cash_line]},
          {"row", lines ++ [cash_line]}
        ] do
      tile = "[data-widget-kind='wealth_key_figures'][data-size='#{size}'] "
      assert {size, texts(page, tile <> "[data-role='kf-part']")} == {size, expected}

      # An S says nothing of a period, so it marks none.
      marked? = Floki.find(page, tile <> "[data-role='widget-period']") != []
      assert {size, marked?} == {size, size != "S"}

      segment = tile <> "[data-role='kf-segment'][data-part='etf']"
      assert {size, attribute(page, segment, "style") =~ "background: #123456"} == {size, true}
    end

    for stored <- [mine, template_copy!("overview")] do
      drawn =
        for {_tag, attributes, _parts} <-
              conn |> page("/dashboards/#{stored.id}") |> Floki.find("section[data-widget-kind]"),
            at = Map.new(attributes),
            do: Enum.map(~w(data-widget-kind data-size data-col data-row), &at[&1])

      layout = for i <- stored.layout, do: [i["kind"], i["size"], "#{i["col"]}", "#{i["row"]}"]
      assert Enum.sort(drawn) == Enum.sort(layout)
      %{layout: layout_now, lock_version: version} = Dashboards.get_dashboard(stored.id)
      assert {layout_now, version} == {stored.layout, stored.lock_version}
    end
  end

  # User story (Sprint 32 closing act, PR 2, the correctness lens):
  # As the operator who reads „Kennzahlen“ over a period that has ended,
  # I want the bridge to end on the period's last day and no warning to
  # set that day's value against today's total,
  # so that last year's figures read as last year's and no false gap
  # appears.
  #
  # Acceptance criteria:
  # - On prev_year the bridge's end is the performance read's end_value
  #   labelled „am“ its end_date, a day before today, never „heute“.
  # - On year:1999, before the first booking, the read walks no day: it
  #   answers start_date null and the value 0. The widget draws no bridge
  #   for a window with nothing in it, so none ends „heute“.
  # - On both, the footer's warning that the read's end value and the
  #   valuation's total are apart is not drawn: today's total is set only
  #   against a walked window that ends today.
  test "a period that has ended ends its bridge on its last day and sets nothing against today",
       %{conn: conn} do
    seed()
    dashboard!("Bestände", stacked([{"wealth_key_figures", "row"}]))

    perf = api_data("/api/v1/performance?period=prev_year")
    end_date = Date.from_iso8601!(perf["end_date"])
    assert end_date == Date.new!(Clock.today().year - 1, 12, 31)

    ended = conn |> page("/?period=prev_year") |> node!("#dashboard-wealth-key-figures")

    assert text(ended, "[data-role='bridge-end']") ==
             "on #{Format.date(end_date)} #{money(perf["end_value"])} EUR"

    assert %{"start_date" => nil, "end_value" => "0"} =
             api_data("/api/v1/performance?period=year:1999")

    empty = conn |> page("/?period=year:1999") |> node!("#dashboard-wealth-key-figures")
    assert [_] = Floki.find(empty, "[data-role='kf-result']")
    assert Floki.find(empty, "[data-role='key-figures-bridge']") == []

    for widget <- [ended, empty],
        do: assert(Floki.find(widget, "[data-role='key-figures-apart']") == [])
  end

  # User story:
  # As the operator who wants to see which position made the period's
  # result,
  # I want Wealth's table „Beitrag je Position“ as a widget,
  # so that the same contributions stand on my dashboard as on Wealth and
  # in the API.
  #
  # Acceptance criteria:
  # - At „Zeile“ the table lists the ten largest positions in the order
  #   GET /api/v1/performance/contribution?period=1y answers; Wealth's
  #   table on the same period lists the same rows. The widget's head names
  #   the table, which repeats no title.
  # - Under a tile of 820 px, the width its columns take, the table is
  #   rows (`data-rows="wide"`): each leads with its contribution and
  #   names Start, Flows, Income, Costs and End as pairs, each the
  #   route's figure.
  # - The rows no position owns lead with the read's remainder figures;
  #   their dashes are no pair. The sum row leads with totals.result and
  #   names the same five.
  # - „Alle 11 anzeigen“ stands in the table and opens every position in
  #   the widget, as on Wealth.
  test "Beitrag je Position: the contributions of the period as Wealth and the API give them",
       %{conn: conn} do
    %{home: home} = seed()
    today = Clock.today()

    for {name, n} <-
          Enum.with_index(~w(Beta Gamma Delta Epsilon Zeta Eta Theta Iota Kappa Lambda), 1) do
      security = create_security!(name: name <> " Linien")
      put_quotes!(security, [{Date.add(today, -380), "50"}, {today, Integer.to_string(50 + n)}])
      buy!(home, security, quantity: "2", price: "50", date: Date.add(today, -380))
    end

    dashboard!("Bestände", stacked([{"contribution", "row"}]))
    read = api_data("/api/v1/performance/contribution?period=1y")
    view = open(conn, "/")
    widget = node!(view, "#dashboard-contribution")
    rows = Floki.find(widget, "table[data-rows='wide'] [data-role='contribution-row']")
    assert length(rows) == 10
    positions = Map.new(read["positions"], &{to_string(&1["security_id"]), &1})

    for row <- rows do
      position = positions[hd(Floki.attribute(row, "data-security-id"))]
      assert text(row, "[data-lead]") == signed(position["contribution"])

      assert pairs(row) == [
               {"Start", money(position["start_value"])},
               {"Flows", signed(position["net_flows"])},
               {"Income", signed(position["income"])},
               {"Costs", money(position["costs"])},
               {"End", money(position["end_value"])}
             ]
    end

    remainder = Floki.find(widget, "[data-role='contribution-remainder']")

    assert Enum.map(remainder, &{hd(Floki.attribute(&1, "data-line")), text(&1, "[data-lead]")}) ==
             Enum.map(
               ~w(interest standalone_fees_and_taxes cash_currency_effect),
               &{&1, signed(read["remainder"][&1])}
             )

    for row <- remainder do
      assert pairs(row) == []
      assert length(Floki.find(row, "td[data-none]")) == 5
    end

    sum = node!(widget, "[data-role='contribution-sum']")
    assert text(sum, "[data-lead]") =~ signed(read["totals"]["result"])
    assert Enum.map(pairs(sum), &elem(&1, 0)) == ~w(Start Flows Income Costs End)
    assert Floki.find(widget, "h3") == []

    assert conn
           |> page("/portfolio")
           |> texts("#contribution-table [data-role='contribution-row']") ==
             Enum.map(rows, &text/1)

    show_all = element(view, "#dashboard-contribution table [data-role='contribution-show-all']")
    assert text(show_all) == "Show all 11"
    render_click(show_all)

    all = "#dashboard-contribution table [data-role='contribution-row']"
    assert view |> document() |> Floki.find(all) |> length() == 11
  end

  # User story (Sprint 32 closing act, PR 2, coverage):
  # As the operator who reads the contributions of one view,
  # I want the short list to show a loss as a loss, the table to name
  # the view, and a period nothing was held in to say so,
  # so that an empty list is never read as a failed one.
  #
  # Acceptance criteria:
  # - On a dashboard scoped to a view, at L each row's figure is GET
  #   /api/v1/performance/contribution?period=1y&view_id='s for that
  #   security, a loss signed and coloured as one; at „Zeile“ the table
  #   names the view.
  # - Over year:1999, before the first booking, the read lists no
  #   position, and the L list says „No position contributed in this
  #   period.“
  test "Beitrag je Position on a view: a loss as one, an empty period as empty",
       %{conn: conn} do
    %{home: home, security: gainer} = seed()
    today = Clock.today()
    loser = create_security!(name: "Sinking Test Linien")
    put_quotes!(loser, [{Date.add(today, -380), "50"}, {today, "40"}])
    buy!(home, loser, quantity: "5", price: "50", date: Date.add(today, -380))

    {:ok, scope} =
      Buckets.create_view(Actor.owner_ui(), %{name: "Alles drin", include_all: true})

    layout = [item("contribution", "L", 1, 1), item("contribution", "row", 1, 5)]
    dashboard!("Beitrag", layout, scope.id)

    read = api_data("/api/v1/performance/contribution?period=1y&view_id=#{scope.id}")

    answered =
      Map.new(read["positions"], &{to_string(&1["security_id"]), signed(&1["contribution"])})

    page = page(conn, "/")
    figure = ".widget-row__figure span"

    listed =
      for item <- Floki.find(page, "#dashboard-contribution [data-role='contribution-item']"),
          into: %{},
          do: {hd(Floki.attribute(item, "data-security-id")), item}

    assert Map.new(listed, fn {id, item} -> {id, text(item, figure)} end) == answered
    assert classes(listed["#{loser.id}"], figure) == ["is-negative"]
    assert classes(listed["#{gainer.id}"], figure) == ["is-positive"]
    assert text(page, "#dashboard-contribution-2") =~ "Alles drin"

    assert api_data("/api/v1/performance/contribution?period=year:1999")["positions"] == []

    assert conn
           |> page("/?period=year:1999")
           |> text("#dashboard-contribution [data-role='contribution-widget-empty']") ==
             "No position contributed in this period."
  end

  # User story:
  # As the operator who keeps Wealth's position table on a dashboard,
  # I want the section „Positionen“ as a widget with its column picker,
  # so that the positions read as on Wealth, in the columns I picked.
  #
  # Acceptance criteria:
  # - The widget lists one row per depot and security, the rows Wealth's
  #   table lists, each named by its security and led by its quantity, the
  #   holdings read's (GET /api/v1/portfolios/:id/holdings).
  # - Its column picker adds the market value, which equals the view
  #   valuation's market_value for the same depot and security
  #   (GET /api/v1/valuation); the choice is written to the same browser
  #   key as Wealth's.
  test "Positionen: the positions and their picked columns as Wealth has them", %{conn: conn} do
    %{home: home, away: away, security: security} = seed()
    buy!(away, security, quantity: "7", price: "100", date: Date.add(Clock.today(), -200))
    dashboard!("Bestände", stacked([{"positions", "row"}]))

    [_, _] =
      holdings =
      Enum.flat_map([home, away], &api_data("/api/v1/portfolios/#{&1.portfolio.id}/holdings"))

    [_, _] = positions = api_data("/api/v1/valuation")["positions"]
    view = open(conn, "/")

    rows =
      view |> document() |> Floki.find("#dashboard-positions [data-role='holdings-position']")

    assert Floki.attribute(rows, "data-security-id") == ["#{security.id}", "#{security.id}"]

    assert Enum.sort(
             for row <- rows,
                 do:
                   {text(row, "td[data-name][data-column='security']"),
                    text(row, "td[data-lead][data-column='quantity']")}
           ) ==
             Enum.sort(
               for %{"quantity" => quantity} <- holdings,
                   do: {"Alpha Werke", Format.exact(Decimal.new(quantity))}
             )

    assert conn
           |> page("/portfolio")
           |> texts("#holdings-positions-table [data-role='holdings-position']") ==
             Enum.map(rows, &text/1)

    view |> element("#dashboard-positions-column-toggle") |> render_click()

    view
    |> form("#dashboard-positions-column-form", %{"columns" => ["security", "market_value"]})
    |> render_change()

    assert_push_event(view, "column-prefs-changed", %{
      key: "wealth.holdings.columns",
      columns: ["security", "market_value"]
    })

    assert view
           |> texts("#dashboard-positions tbody td")
           |> Enum.chunk_every(2)
           |> Enum.sort() ==
             Enum.sort(
               for position <- positions,
                   do: ["Alpha Werke", money(position["market_value"]) <> " EUR"]
             )
  end

  # User story (with #1366 line 8, #1320's remainder):
  # As the operator who wants to know why a total may be off,
  # I want Wealth's data notes as a widget that stands only when a note
  # exists, two securities of one name told apart in it,
  # so that my dashboard says what Wealth says, and nothing when all is
  # well.
  #
  # Acceptance criteria:
  # - Without a note the widget draws nothing; in the edit mode it says
  #   so in one quiet line.
  # - Held positions without any price give the note „no price at all“
  #   naming each as Wealth's section does, two of one name with what tells
  #   them apart (their ISIN); GET /api/v1/valuation's unvalued_count counts
  #   the same.
  # - A held position with a price and no rate is in a note of its own, with
  #   its price in a bare bracket: the sentence says it is a price.
  test "Datenhinweise: Wealth's notes when one exists, and nothing otherwise", %{conn: conn} do
    %{home: home} = seed()
    dashboard!("Bestände", stacked([{"data_notes", "row"}]))

    view = open(conn, "/")
    refute has_element?(view, "#dashboard-data-notes")
    render_click(view, "edit_start", %{})
    settle(view)
    assert has_element?(view, "#dashboard-data-notes [data-role='data-notes-none']")

    for {name, isin} <- [
          {"Ohne Kurs AG", nil},
          {"Zwilling Werke", "DE000TWIN001"},
          {"Zwilling Werke", "DE000TWIN002"}
        ] do
      unpriced = create_security!(name: name, isin: isin, ticker: nil)
      deliver_untraded!(home, unpriced, "3", date: Date.add(Clock.today(), -30))
    end

    priced = create_security!(name: "Harborline Freight", ticker: "HBF", currency: "USD")
    deliver_untraded!(home, priced, "5", date: Date.add(Clock.today(), -30))
    put_quote!(priced, Date.add(Clock.today(), -1), "12.40")

    assert api_data("/api/v1/valuation")["unvalued_count"] == 4
    notes = page(conn, "/")
    note = text(notes, "#dashboard-data-notes [data-role='dq-no-price']")

    for name <- [
          "Ohne Kurs AG",
          "Zwilling Werke · ISIN DE000TWIN001",
          "Zwilling Werke · ISIN DE000TWIN002"
        ],
        do: assert(note =~ name)

    no_rate = text(notes, "#dashboard-data-notes [data-role='dq-missing-fx'] .data-note__text")
    assert no_rate =~ ": Harborline Freight (12.40 USD)."

    wealth = page(conn, "/portfolio")
    assert text(wealth, "#portfolio-data-quality [data-role='dq-no-price']") == note

    assert text(wealth, "#portfolio-data-quality [data-role='dq-missing-fx'] .data-note__text") ==
             no_rate
  end

  # User story:
  # As the operator who keeps Wealth's performance chart on a dashboard,
  # I want the section „Performance“ as a Zeile with its series, its
  # level, its benchmark picker and „Daten als Tabelle“,
  # so that the chart reads on the dashboard's period as on Wealth.
  #
  # Acceptance criteria:
  # - The badge's TTWROR and result equal GET /api/v1/performance?period=1y
  #   and Wealth's badge on the same period; „Daten als Tabelle“ lists
  #   Wealth's rows, each led by its TTWROR, its start, end and flows
  #   named pairs with the currency.
  # - „Wert“ switches the widget's series, „Kategorien“ and „Wertpapiere“
  #   its level: the bands of
  #   GET /api/v1/performance/bands?level=<level>&period=1y are drawn, and
  #   under the plot each is a row that leads with its end value and names
  #   its share and its change; nothing is stored.
  # - The benchmark picker sends its GET form to the dashboard's own
  #   address, so the remembered selection is Wealth's.
  test "Performance: Wealth's chart, badge and table; the series and the level switch",
       %{conn: conn} do
    seed()
    dashboard = dashboard!("Bestände", stacked([{"performance", "row"}]))
    perf = api_data("/api/v1/performance?period=1y")
    path = "/dashboards/#{dashboard.id}"
    view = open(conn, path)
    widget = node!(view, "#dashboard-performance-section")
    wealth = page(conn, "/portfolio")

    result =
      perf["end_value"]
      |> Decimal.new()
      |> Decimal.sub(Decimal.new(perf["start_value"]))
      |> Decimal.sub(Decimal.new(perf["net_external_flows"]))

    badge = text(widget, "[data-role='period-badge']")
    assert badge =~ signed_percent(perf["ttwror"])
    assert badge =~ signed(result)
    assert text(wealth, "[data-role='period-badge']") == badge

    rows = Floki.find(widget, "table[data-rows][data-role='perf-summary-table'] tbody tr")
    assert rows != []

    assert texts(wealth, "#portfolio-performance [data-role='perf-summary-table'] tbody tr") ==
             Enum.map(rows, &text/1)

    for row <- rows do
      assert attribute(row, "[data-lead]", "data-lead-label") == "TTWROR"
      assert Enum.map(pairs(row), &elem(&1, 0)) == ["Start (EUR)", "End (EUR)", "Flows (EUR)"]
    end

    assert attribute(widget, "[data-role='benchmark-form']", "action") == path

    view
    |> element(
      "#dashboard-performance-section [data-role='chart-series'] button[phx-value-mode='value']"
    )
    |> render_click()

    settle(view)
    assert has_element?(view, "#dashboard-performance-section figure[data-chart-mode='value']")

    for level <- ~w(category security) do
      drawn = level!(view, "dashboard-performance-section", level)
      bands = api_data("/api/v1/performance/bands?period=1y&level=#{level}")["bands"]
      assert bands != [], level

      # One drawn band per band the route answers, the stack of its level.
      assert [_ | _] = Floki.find(drawn, "[data-level='#{level}']")
      assert length(Floki.find(drawn, "[class~='stack-band']")) == length(bands), level

      legend = Floki.find(drawn, "table.stack-legend[data-rows] tbody tr")

      assert Enum.sort(
               for row <- legend,
                   do: {hd(Floki.attribute(row, "data-band")), text(row, "[data-lead]")}
             ) ==
               Enum.sort(for band <- bands, do: {"#{band["key"]}", money(band["end_value"])}),
             level

      for row <- legend, do: assert(Enum.map(pairs(row), &elem(&1, 0)) == ["Share", "Change"])
    end

    # Nothing stored: the series and the level are the page's.
    assert Repo.reload!(dashboard).lock_version == dashboard.lock_version
  end

  # Switches the „Performance“ row `id` to `level`, by the button that says so;
  # answers what it then draws.
  defp level!(view, id, level) do
    words = %{"total" => "Total", "category" => "Categories", "security" => "Securities"}
    word = Map.fetch!(words, level)

    view
    |> element("##{id} [data-role='performance-level'] button[phx-value-level='#{level}']", word)
    |> render_click()

    view |> settle() |> node!("##{id}")
  end

  # User story (Sprint 32 closing act, PR 2, coverage):
  # As the operator who compares the parts of my book on a dashboard,
  # I want „Kategorien“ and „Wertpapiere“ in the % series to draw one
  # line per band the route answers, and a benchmark in the address to be
  # drawn and named in the widget,
  # so that the dashboard's chart reads as Wealth's at every level.
  #
  # Acceptance criteria:
  # - In the % series, „Kategorien“ draws the view's line and one line
  #   per band of GET
  #   /api/v1/performance/bands?period=1y&level=category&scale=ttwror,
  #   „Wertpapiere“ those of level=security, each under its band's key.
  # - A security benchmark and a fixed rate in the dashboard's address
  #   are named as the picker's active chips and drawn as two overlays
  #   on the TTWROR chart, whose accessible name names both; the one
  #   chart's legend names the security.
  # - Nothing is stored.
  test "Performance: a line per band at each level and the benchmarks of the address",
       %{conn: conn} do
    %{security: security} = seed()
    today = Clock.today()
    owner = Actor.owner_ui()
    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategy"})

    {:ok, growth} =
      Classifications.create_category(owner, %{classification_id: tree.id, name: "Growth"})

    {:ok, _} = Classifications.assign_security(owner, security.id, tree.id, growth.id)

    bench = create_security!(name: "Bench Test Index", ticker: "BTI")
    put_quotes!(bench, [{Date.add(today, -390), "50"}, {today, "60"}])
    dashboard = dashboard!("Bestände", stacked([{"performance", "row"}]))

    view =
      open(
        conn,
        "/dashboards/#{dashboard.id}?benchmark[]=security:#{bench.id}&benchmark_rate=2"
      )

    widget = node!(view, "#dashboard-performance-section")
    assert texts(widget, "[data-role='benchmark-chip']") == ["Bench Test Index", "2.00 % p.a."]
    for n <- 1..2, do: assert([_ | _] = Floki.find(widget, "figure .chart-benchmark-#{n}"))
    legend = text(widget, ".perf-figure [data-role='benchmark-legend']")
    assert legend =~ "Bench Test Index"

    assert [label] =
             widget
             |> Floki.find("figure svg[aria-label]")
             |> Floki.attribute("aria-label")
             |> Enum.filter(&(&1 =~ "benchmarks"))

    assert label =~ "Bench Test Index"
    assert label =~ "2.00 % p.a."

    for level <- ~w(category security) do
      drawn = level!(view, "dashboard-performance-section", level)
      read = api_data("/api/v1/performance/bands?period=1y&level=#{level}&scale=ttwror")
      assert read["bands"] != [], level

      lines =
        drawn
        |> Floki.find("figure[data-level='#{level}'] g.stack-line")
        |> Floki.attribute("data-band")

      expected = [read["parent"]["key"] | Enum.map(read["bands"], & &1["key"])]
      assert Enum.sort(lines) == Enum.sort(Enum.map(expected, &to_string/1)), level
    end

    assert Repo.reload!(dashboard).lock_version == dashboard.lock_version
  end

  # User story (the S32 closing act, PR 2's coverage pass, S2):
  # As the operator with two „Performance“ rows on one dashboard,
  # I want each row's chart to keep its own ids at every level,
  # so that the page patches both, each in its place.
  #
  # Acceptance criteria:
  # - Two „Performance“ rows, each switched to „Kategorien“ and then to
  #   „Wertpapiere“ in the % series (the TTWROR lines), draw no id twice;
  #   each row's lines figure and its plot carry the widget's suffix.
  # - That no kind shares an id with another, at any size, is
  #   test/invariants/widget_one_form_own_ids_test.exs.
  test "Performance: two rows at a level draw their lines under ids of their own",
       %{conn: conn} do
    seed()
    dashboard = dashboard!("Zwei", stacked([{"performance", "row"}, {"performance", "row"}]))
    view = open(conn, "/dashboards/#{dashboard.id}")
    rows = ~w(dashboard-performance-section dashboard-performance-section-2)

    for level <- ~w(category security) do
      for row <- rows, do: level!(view, row, level)
      page = document(view)
      ids = page |> Floki.find("[id]") |> Floki.attribute("id")
      assert ids -- Enum.uniq(ids) == [], level

      for row <- rows do
        suffix = String.replace_prefix(row, "dashboard-performance", "")

        for {part, name} <- [
              {"figure.lines-figure", "performance-figure-lines"},
              {"figure.chart-plot", "lines-plot"}
            ],
            do: assert(attribute(page, "##{row} #{part}", "id") == name <> suffix)
      end
    end
  end

  # User story (Sprint 43 V2; ADR-0062's amendment of 2026-12-31, point 3;
  # board ux-design-2026-12-31-sprint43/01 ②):
  # As the operator who reads the wealth by category every day,
  # I want „Ansicht merken“ to keep the figure and the level I chose,
  # so that the section opens with them on every device, and a short look
  # at the return changes nothing.
  #
  # Acceptance criteria:
  # - Where the switches show the kept view no button is drawn; a switch
  #   away draws it beside them and stores nothing: a new page opens as
  #   before.
  # - A click stores the figure and the level beside the item's view and
  #   pin, by one replace journaled under the UI's actor; the button
  #   leaves, the status line says what the section opens with, and a new
  #   page opens with it, its level's bands drawn.
  # - The next switch empties the status line. A second section of the
  #   dashboard keeps a view of its own.
  # - „Ansicht merken“ on „% (TTWROR)“ at „Gesamt“ removes the two
  #   settings, and no other.
  test "Performance: „Ansicht merken“ stores a section's own view, a switch alone nothing",
       %{conn: conn} do
    seed()
    [first, second] = stacked([{"performance", "row"}, {"performance", "row"}])
    pin = %{"period" => "max"}
    dashboard = dashboard!("Zwei", [Map.put(first, "settings", pin), second])
    path = "/dashboards/#{dashboard.id}"
    [one, two] = ~w(dashboard-performance-section dashboard-performance-section-2)
    view = open(conn, path)

    assert Enum.map([one, two], &shown(view, &1)) == List.duplicate({"ttwror", "total"}, 2)
    refute has_element?(view, "[data-role='keep-view']")

    series!(view, one, "value")
    level!(view, one, "category")
    assert has_element?(view, "##{one} .widget__switch [data-role='keep-view']", "Keep view")
    refute has_element?(view, "##{two} [data-role='keep-view']")
    assert Repo.reload!(dashboard).lock_version == dashboard.lock_version
    assert conn |> open(path) |> shown(one) == {"ttwror", "total"}

    keep!(view, one)
    refute has_element?(view, "[data-role='keep-view']")

    assert kept_settings(dashboard) == [
             Map.merge(pin, %{"mode" => "value", "level" => "category"}),
             %{}
           ]

    assert Repo.reload!(dashboard).lock_version == dashboard.lock_version + 1

    assert [%{operation: :create}, %{operation: :update, actor_type: :owner_ui}] =
             [resource_type: "dashboard"] |> Journal.list_entries() |> Enum.sort_by(& &1.id)

    said = "##{one} [data-role='keep-view-status'][role='status']"
    assert text(view, said) == "View kept: the section opens with Value (EUR), Categories."
    assert text(view, "##{two} [data-role='keep-view-status']") == ""

    level!(view, two, "security")
    assert text(view, said) == ""
    keep!(view, two)

    fresh = open(conn, path)

    assert Enum.map([one, two], &shown(fresh, &1)) == [
             {"value", "category"},
             {"ttwror", "security"}
           ]

    assert has_element?(fresh, "##{one} figure[data-level='category']")
    refute has_element?(fresh, "[data-role='keep-view']")

    series!(fresh, one, "ttwror")
    level!(fresh, one, "total")
    keep!(fresh, one)
    assert kept_settings(dashboard) == [pin, %{"mode" => "ttwror", "level" => "security"}]
  end

  # User story (Sprint 43, closing act):
  # As the operator who switched one „Wertentwicklung“ to value and then took
  # it off the dashboard,
  # I want the one that stays to open as it is kept,
  # so that no widget takes over what I chose on another.
  #
  # Acceptance criteria:
  # - After „Done“ the widget that moved up shows its own view, and no „Keep
  #   view“ is offered for a switch nobody pressed.
  test "Performance: a section that takes a removed one's place opens as it is kept",
       %{conn: conn} do
    seed()
    dashboard = dashboard!("Zwei", stacked([{"performance", "row"}, {"performance", "row"}]))
    view = open(conn, "/dashboards/#{dashboard.id}")
    [one, two] = ~w(dashboard-performance-section dashboard-performance-section-2)

    series!(view, one, "value")
    assert Enum.map([one, two], &shown(view, &1)) == [{"value", "total"}, {"ttwror", "total"}]

    view |> element("#dashboard-edit-start") |> render_click()
    view |> element("#dashboard-edit-remove-1") |> render_click()
    view |> element("#dashboard-edit-done") |> render_click()
    settle(view)

    assert [_one_left] = Repo.reload!(dashboard).layout
    assert shown(view, one) == {"ttwror", "total"}
    refute has_element?(view, "[data-role='keep-view']")
  end

  # What the „Performance“ row `id` shows: its pressed figure and level.
  defp shown(view, id) do
    section = node!(view, "##{id}")

    {attribute(section, "[data-role='chart-series'] [aria-pressed='true']", "phx-value-mode"),
     attribute(
       section,
       "[data-role='performance-level'] [aria-pressed='true']",
       "phx-value-level"
     )}
  end

  defp series!(view, id, mode) do
    view
    |> element("##{id} [data-role='chart-series'] button[phx-value-mode='#{mode}']")
    |> render_click()

    settle(view)
  end

  defp keep!(view, id) do
    view |> element("##{id} [data-role='keep-view']") |> render_click()
    settle(view)
  end

  defp kept_settings(dashboard), do: Enum.map(Repo.reload!(dashboard).layout, & &1["settings"])

  # User story (Sprint 43 V2):
  # As the operator on a page that cannot store a view, or whose dashboard
  # my agent changed meanwhile,
  # I want no button that would fail, and the stored dashboard shown
  # rather than my view written over it,
  # so that neither change is lost unseen.
  #
  # Acceptance criteria:
  # - A template and the edit mode show no „Ansicht merken“, whatever the
  #   switches show; neither does the full size of an S, whose item takes
  #   no view. The event sent there all the same stores nothing.
  # - On a lock_version another write has passed nothing is stored; the
  #   page draws the stored layout, that write's view and no other, and
  #   says in the page's language that the dashboard was changed elsewhere
  #   and the view was not kept.
  # - An event that names no section, or arrives with nothing to keep,
  #   stores nothing.
  test "Performance: „Ansicht merken“ stands only where it can store, and overwrites nothing",
       %{conn: conn} do
    seed()
    id = "dashboard-performance-section"

    template = open(conn, "/?full=performance")
    level!(template, id, "security")
    refute has_element?(template, "[data-role='keep-view']")
    render_click(template, "keep_view", %{"item" => "performance"})
    assert Dashboards.list_dashboards() == []

    dashboard = dashboard!("Alpha", stacked([{"performance", "row"}, {"performance", "S"}]))
    path = "/dashboards/#{dashboard.id}"
    unstored = fn -> Repo.reload!(dashboard).lock_version == dashboard.lock_version end

    full = open(conn, path <> "?full=performance-2")
    level!(full, id <> "-2", "category")
    refute has_element?(full, "[data-role='keep-view']")
    render_click(full, "keep_view", %{"item" => "performance-2"})
    assert unstored.()

    view = conn |> german() |> open(path)

    for item <- ["performance", "performance-2", "performance-9", "movers", "", nil],
        do: render_click(view, "keep_view", %{"item" => item})

    assert unstored.()

    series!(view, id, "value")
    assert has_element?(view, "[data-role='keep-view']", "Ansicht merken")
    view |> element("#dashboard-edit-start") |> render_click()
    refute has_element?(view, "[data-role='keep-view']")
    render_click(view, "keep_view", %{"item" => "performance"})
    assert unstored.()
    view |> element("[data-role='edit-done']") |> render_click()
    assert has_element?(view, "[data-role='keep-view']")

    layout = put_in(dashboard.layout, [Access.at(0), "settings"], %{"level" => "security"})

    {:ok, elsewhere} =
      Dashboards.replace_dashboard(Actor.api_token_rw("test-agent"), dashboard.id, %{
        "name" => dashboard.name,
        "layout" => layout,
        "lock_version" => dashboard.lock_version
      })

    keep!(view, id)
    assert Repo.reload!(dashboard).layout == elsewhere.layout
    assert shown(view, id) == {"ttwror", "security"}
    refute has_element?(view, "[data-role='keep-view']")
    note = text(view, "#dashboard-customize-status")
    assert note =~ "anderswo geändert"
    assert note =~ "die Ansicht wurde nicht gemerkt"
  end
end
