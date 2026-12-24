defmodule PortfolixirWeb.RealizedTradesLiveTest do
  # The Trades facet of Cash flow. The page's other facets stand in
  # income_live_test.exs. Every name is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import Portfolixir.StoredRows, only: [store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      add_depot: 2,
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deposit!: 3,
      delivery!: 5,
      put_rate!: 3,
      sell!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger

  @trades "/cashflow?tab=realized"

  # The note's sentence on the rate backfill, where one can help.
  @backfill "The daily rate sync cannot fill a past date. The backfill fetches the " <>
              "historical ECB series once, stores every published day and derives from it " <>
              "the settlement legs imported buys and sells lack; a day the ECB did not " <>
              "publish stays excluded."

  # Three closed trades: two held 730 days, one gaining 20 % a year (1440 / 1000
  # over two years) and one losing 20 % a year (640 / 1000), and one held 30
  # days, which is not annualized.
  defp seed_reach! do
    world = base_world()
    long = create_security!(name: "Longhold Industries", ticker: "LHI")
    fade = create_security!(name: "Slowfade Materials", ticker: "SFM")
    quick = create_security!(name: "Quickturn Retail", ticker: "QTR")
    deposit!(world, "100000", ~D[2023-01-02])

    buy!(world, long, quantity: "10", price: "100", date: ~D[2024-01-02])
    sell!(world, long, quantity: "10", price: "144", date: ~D[2026-01-01])
    buy!(world, fade, quantity: "10", price: "100", date: ~D[2023-06-01])
    sell!(world, fade, quantity: "10", price: "64", date: ~D[2025-05-31])
    buy!(world, quick, quantity: "4", price: "50", date: ~D[2026-02-01])
    sell!(world, quick, quantity: "4", price: "45", date: ~D[2026-03-03])

    {world, %{long: long, fade: fade, quick: quick}}
  end

  # The same portfolio through a depot whose cash account is in `currency`.
  defp through_account_in(world, currency) do
    names = [cash_name: "#{currency} Cash", depot_name: "#{currency} Depot"]
    Map.merge(world, add_depot(world.portfolio, [currency: currency] ++ names))
  end

  # A closed trade in pounds. No rate is stored for its close date, so no total
  # holds it.
  defp sell_pounds!(world, name) do
    security = create_security!(name: name, ticker: nil, currency: "GBP")
    pounds = through_account_in(world, "GBP")
    buy!(pounds, security, quantity: "2", price: "10", date: ~D[2026-01-09], currency: "GBP")
    sell!(pounds, security, quantity: "2", price: "30", date: ~D[2026-02-20], currency: "GBP")
  end

  # A sale priced in dollars, `settled` in euros on the account.
  defp sell_dollars!(world, security, date, opts) do
    cross_trade!(world, security, [type: "sell", gross: opts[:settled], date: date] ++ opts)
  end

  # Three sales no rate converts. Bought through a dollar account, sold through
  # the euro account:
  defp sell_dollar_fund!(world) do
    fund = create_security!(name: "Dollar Fund", ticker: nil, currency: "USD")
    dollars = through_account_in(world, "USD")
    buy!(dollars, fund, quantity: "10", price: "100", date: ~D[2025-04-01], currency: "USD")

    account_trade!(world, "sell", fund, ~D[2025-05-02],
      quantity: "10",
      price: "96",
      security_amount: "1200",
      settlement_amount: "960",
      settlement_fx_rate: "0.8",
      gross_amount: "960"
    )
  end

  # Allotted for nothing:
  defp sell_allotted_fund!(world) do
    fund = create_security!(name: "Allotted Fund", ticker: nil, currency: "USD")
    account_trade!(world, "buy", fund, ~D[2025-04-01], quantity: "5", price: "0")
    sell_dollars!(world, fund, ~D[2025-05-02], quantity: "5", price: "120", settled: "480")
  end

  # Stored with a buy priced in francs, a third currency:
  defp sell_franc_fund!(world) do
    fund = create_security!(name: "Franc Fund", ticker: nil, currency: "USD")

    store_booking!(world, fund, %{
      type: "buy",
      date: ~D[2025-04-01],
      quantity: Decimal.new("5"),
      price: Decimal.new("90"),
      fees: Decimal.new("5"),
      currency_code: "CHF",
      security_amount: Decimal.new("450"),
      settlement_amount: Decimal.new("400"),
      settlement_fx_rate: Decimal.new("0.888889"),
      gross_amount: Decimal.new("405")
    })

    sell_dollars!(world, fund, ~D[2025-05-02], quantity: "5", price: "120", settled: "480")
  end

  # The sentences of the note on the sales no total holds.
  defp exclusions(source),
    do: texts(source, "#realized-excluded.data-note--clamped .data-note__text > [data-role]")

  # The trades of the table and of the phone rows, in the order of the page.
  defp table_rows(source),
    do: source |> document() |> Floki.find("#realized-trades-table tbody tr")

  defp phone_rows(source),
    do: source |> document() |> Floki.find("#realized-trades-phone-rows li.phone-row")

  # A phone row as it is read: name, dates and days, result, returns, and the
  # sentence only a screen reader gets.
  defp phone_row(row) do
    [
      text(row, ".phone-row__name"),
      text(row, ".phone-row__ids"),
      text(row, ".phone-row__figure"),
      text(row, ".phone-row__figure2")
      | texts(row, ".visually-hidden[data-role='pa-absent']")
    ]
  end

  # What colours the node `selector` finds in `source`.
  defp tone(source, selector) do
    source
    |> classes(selector)
    |> Enum.filter(&(&1 in ~w(is-positive is-negative is-flat trade-pa--na)))
    |> Enum.join(" ")
  end

  # The phone row's return line as markup, not as joined text: each coloured
  # span as {class, text}, each bare text trimmed.
  defp figure2_nodes(row) do
    {_tag, _attributes, children} = node!(row, ".phone-row__figure2")

    children
    |> Enum.map(fn
      text when is_binary(text) -> String.trim(text)
      span -> {span |> Floki.attribute("class") |> List.first(), text(span)}
    end)
    |> Enum.reject(&(&1 == ""))
  end

  # User story:
  # As the operator asking whether a trade was worth it,
  # I want the Trades facet to open on three figures and the closed trades with
  # what each made, over its holding period and per year,
  # so that a two-week trade and a two-year trade with the same percentage do
  # not read alike, and a gain reads as a gain without its colour.
  #
  # Acceptance criteria:
  # - The realized total, the hit rate and the average holding period lead; with
  #   every sale matched no note stands above them.
  # - Each trade links to its security's Trades tab. "p. a." stands directly left
  #   of "Result": a trade held 365 days or more shows its annualized return, a
  #   shorter one a muted dash with its reason, as the cell's title and for the
  #   screen reader.
  # - Every result, percent and p. a. figure carries its sign and its colour, and
  #   a space parts it from its currency.
  # - Under 560 px the table gives way to two-line rows: the name over "bought →
  #   sold · days", the result over the return and, from 365 days, " · p. a.". A
  #   row without p. a. ends its return in "total", outside the coloured figure,
  #   and gives the screen reader the reason the table's dash gives.
  # - The line under the list says what cost and proceeds hold; the facet's ⓘ
  #   says which trades have a p. a.
  # - The year × month matrix stays behind a disclosure under its own heading.
  test "the facet opens on three figures and the closed trades", %{conn: conn} do
    {_world, %{long: long, fade: fade, quick: quick}} = seed_reach!()
    view = open(conn, @trades)
    page = document(view)

    refute has_element?(view, "#realized-trades .data-note")

    assert texts(page, "#realized-figures article") == [
             "Realized total +60.00 EUR",
             "Hit rate 33.3% over 3 closed trades",
             "Average holding period 497 days"
           ]

    assert tone(page, "#realized-figures [data-role='realized-total']") == "is-positive"

    assert texts(page, "#realized-trades-table-wrapper > #realized-trades-table thead th") ==
             ["Security", "Bought → sold", "Holding period", "Quantity", "Cost", "Proceeds"] ++
               ["p. a.", "Result"]

    rows = table_rows(page)

    assert Enum.map(rows, &texts(&1, "td")) == [
             ["Quickturn Retail", "2026-02-01 → 2026-03-03", "30 days", "4.0000"] ++
               ["200.00 EUR", "180.00 EUR"] ++
               ["— not annualized, under one year of holding", "-20.00 EUR -10.0%"],
             ["Longhold Industries", "2024-01-02 → 2026-01-01", "730 days", "10.0000"] ++
               ["1,000.00 EUR", "1,440.00 EUR", "+20.0%", "+440.00 EUR +44.0%"],
             ["Slowfade Materials", "2023-06-01 → 2025-05-31", "730 days", "10.0000"] ++
               ["1,000.00 EUR", "640.00 EUR", "-20.0%", "-360.00 EUR -36.0%"]
           ]

    assert for(
             row <- rows,
             do: {tone(row, "td.trade-pa"), tone(row, "td[data-role='trade-result']")}
           ) ==
             [
               {"trade-pa--na", "is-negative"},
               {"is-positive", "is-positive"},
               {"is-negative", "is-negative"}
             ]

    assert Enum.map(rows, &attribute(&1, "a", "href")) ==
             for(security <- [quick, long, fade], do: "/securities/#{security.id}?tab=trades")

    dash = node!(hd(rows), "td.trade-pa--na")
    assert attribute(dash, "td", "title") == "Not annualized under one year of holding"
    assert text(dash, "[aria-hidden='true']") == "—"
    assert text(dash, ".visually-hidden") == "not annualized, under one year of holding"

    phone = phone_rows(page)

    assert Enum.map(phone, &phone_row/1) == [
             ["Quickturn Retail", "2026-02-01 → 2026-03-03 · 30 days", "-20.00 EUR"] ++
               ["-10.0% total", "not annualized, under one year of holding"],
             ["Longhold Industries", "2024-01-02 → 2026-01-01 · 730 days", "+440.00 EUR"] ++
               ["+44.0% · +20.0% p. a."],
             ["Slowfade Materials", "2023-06-01 → 2025-05-31 · 730 days", "-360.00 EUR"] ++
               ["-36.0% · -20.0% p. a."]
           ]

    assert Enum.map(phone, &tone(&1, ".phone-row__figure")) ==
             ["is-negative", "is-positive", "is-negative"]

    assert Enum.map(phone, &figure2_nodes/1) == [
             [{"decimal-negative", "-10.0%"}, "total"],
             [{"decimal-positive", "+44.0%"}, "·", {"decimal-positive", "+20.0%"}, "p. a."],
             [{"decimal-negative", "-36.0%"}, "·", {"decimal-negative", "-20.0%"}, "p. a."]
           ]

    assert Enum.map(phone, &attribute(&1, "a.phone-row__target", "href")) ==
             Enum.map(rows, &attribute(&1, "a", "href"))

    # Read without the space `text/2` puts between two elements.
    assert text(page, "[data-role='realized-total']", sep: "") == "+60.00 EUR"
    assert text(hd(rows), "td[data-role='trade-result']", sep: "") == "-20.00 EUR -10.0%"
    assert text(hd(phone), ".phone-row__figure", sep: "") == "-20.00 EUR"

    assert text(page, "#realized-trades > p.summary-basis[data-role='trades-basis']") ==
             "fees and taxes in cost and proceeds · income received while a trade was open not included"

    info = text(page, "[data-role='facet-composition']")
    assert info =~ "Deliveries open no lot"
    assert info =~ "p. a. only from 365 days of holding and only where a rate solves the flows"

    assert text(page, "#realized-annual > h2") == "Realized per period"
    assert text(page, "#realized-annual-disclosure > summary") == "Year and month matrix"

    assert texts(page, "#realized-annual-disclosure tbody td:first-child") ==
             ["2026 (EUR)", "2025 (EUR)"]
  end

  # User story:
  # As the operator reading the Trades facet in German,
  # I want its names, figures and reasons in German, and the top bar to follow
  # the facet I switch to,
  # so that the page carries its name at 390 px too, where the subtitle is
  # hidden, and a total loss after 600 days says why it has no p. a.
  #
  # Acceptance criteria:
  # - The top bar reads "Cashflow" on Income and "Trades" after switching to the
  #   facet in place; the subtitle and the switch follow.
  # - A loss below the holding period or without a solving rate reads its return
  #   as "gesamt"; both rows give the reason, in the words of the table's dash.
  # - A realized total below zero carries its sign and the loss colour.
  test "the facet reads German, and the top bar follows the switch to it", %{conn: conn} do
    {world, _securities} = seed_reach!()
    tamarisk = create_security!(name: "Tamarisk Mining Ltd", ticker: "TML")
    buy!(world, tamarisk, quantity: "10", price: "40", date: ~D[2024-11-02])
    sell!(world, tamarisk, quantity: "10", price: "0", date: ~D[2026-06-25])

    view = open(german(conn), "/cashflow")
    assert text(view, "#app-topbar-title") == "Cashflow"

    view |> element("[data-role='cashflow-facets'] a[href='#{@trades}']") |> render_click()
    page = view |> settle() |> document()

    assert text(page, "#app-topbar-title") == "Trades"
    assert texts(page, "[data-role='cashflow-facets'] a[aria-current='true']") == ["Trades"]

    assert text(page, "#app-topbar-subtitle") ==
             "Abgeschlossene Trades und ihr realisiertes Ergebnis"

    assert text(page, "[data-role='facet-basis']") =~ "FIFO je Wertpapier · alle Depots"

    no_rate = "keine annualisierte Rendite, kein Zinssatz löst die Zahlungen dieses Trades"
    too_short = "nicht annualisiert, unter einem Jahr Haltedauer"

    assert text(page, "[data-role='realized-total']") == "-340,00 EUR"
    assert tone(page, "[data-role='realized-total']") == "is-negative"

    assert Enum.map(table_rows(page), &(&1 |> texts("td") |> Enum.take(-2))) == [
             ["— " <> no_rate, "-400,00 EUR -100,0%"],
             ["— " <> too_short, "-20,00 EUR -10,0%"],
             ["+20,0%", "+440,00 EUR +44,0%"],
             ["-20,0%", "-360,00 EUR -36,0%"]
           ]

    assert for(
             row <- Enum.take(table_rows(page), 2),
             do: attribute(row, "td.trade-pa--na", "title")
           ) ==
             [
               "Keine annualisierte Rendite: kein Zinssatz löst die Zahlungen dieses Trades",
               "Unter einem Jahr Haltedauer nicht annualisiert"
             ]

    assert Enum.map(phone_rows(page), &phone_row/1) == [
             ["Tamarisk Mining Ltd", "02.11.2024 → 25.06.2026 · 600 Tage", "-400,00 EUR"] ++
               ["-100,0% gesamt", no_rate],
             ["Quickturn Retail", "01.02.2026 → 03.03.2026 · 30 Tage", "-20,00 EUR"] ++
               ["-10,0% gesamt", too_short],
             ["Longhold Industries", "02.01.2024 → 01.01.2026 · 730 Tage", "+440,00 EUR"] ++
               ["+44,0% · +20,0% p. a."],
             ["Slowfade Materials", "01.06.2023 → 31.05.2025 · 730 Tage", "-360,00 EUR"] ++
               ["-36,0% · -20,0% p. a."]
           ]

    assert figure2_nodes(hd(phone_rows(page))) == [{"decimal-negative", "-100,0%"}, "gesamt"]

    assert text(page, "[data-role='trades-basis']") =~
             "Gebühren und Steuern in Einstand und Erlös"

    info = text(page, "[data-role='facet-composition']")
    assert info =~ "Einlieferungen eröffnen keinen Lot"

    assert info =~
             "p. a. erst ab 365 Tagen Haltedauer und nur, wo ein Zinssatz die Zahlungen löst"
  end

  # User story:
  # As the operator before the first sale,
  # I want the figures over no trade to read as absent,
  # so that the average of nothing is not read as 0 % or 0 days.
  #
  # Acceptance criteria:
  # - The hit rate and the holding period are dashes; the realized total is
  #   0.00 without a sign, in body ink.
  # - An empty state stands in the list's place, and no line about its basis.
  test "with no closed trades the derived figures read as absent, not as zero", %{conn: conn} do
    base_world()
    view = open(conn, @trades)

    assert texts(view, "#realized-figures article") == [
             "Realized total 0.00 EUR",
             "Hit rate —",
             "Average holding period —"
           ]

    assert tone(view, "[data-role='realized-total']") == "is-flat"
    assert text(view, "#realized-trades .empty-state") == "No closed sales booked yet."
    assert table_rows(view) == [] and phone_rows(view) == []
    refute has_element?(view, "[data-role='trades-basis']")
  end

  # User story:
  # As the operator reading a trade that broke even,
  # I want its sign and its colour decided on the figure as displayed,
  # so that no "+0.0" or "-0.00" reads as a gain or a loss.
  #
  # Acceptance criteria:
  # - A break-even trade, a gain of 0.004 EUR and a loss of 0.003 EUR read
  #   "0.00 EUR" over "0.0%", and "0.0%" p. a. from a year of holding, unsigned
  #   and `is-flat` in the table and in the phone rows.
  # - So does a realized total that rounds to zero.
  test "a trade or a total that rounds to zero reads unsigned and is-flat", %{conn: conn} do
    world = base_world()
    deposit!(world, "10000", ~D[2024-01-02])
    level = create_security!(name: "Level Lines AG", ticker: "LVL")
    gain = create_security!(name: "Hairline Gain plc", ticker: "HLG")
    loss = create_security!(name: "Hairline Loss SE", ticker: "HLL")

    buy!(world, level, quantity: "10", price: "50", date: ~D[2024-02-01])
    sell!(world, level, quantity: "10", price: "50", date: ~D[2025-04-01])
    buy!(world, gain, quantity: "1", price: "100", date: ~D[2024-01-02])
    sell!(world, gain, quantity: "1", price: "100.004", date: ~D[2026-01-01])
    buy!(world, loss, quantity: "1", price: "100", date: ~D[2026-02-02])
    sell!(world, loss, quantity: "1", price: "99.997", date: ~D[2026-03-04])

    view = open(conn, @trades)

    assert text(view, "[data-role='realized-total']") == "0.00 EUR"
    assert tone(view, "[data-role='realized-total']") == "is-flat"

    figure = fn row, selector -> {text(row, selector), tone(row, selector)} end
    absent = {"— not annualized, under one year of holding", "trade-pa--na"}

    assert for(
             row <- table_rows(view),
             do:
               {text(row, "[data-role='trade-name']"), figure.(row, "td.trade-pa"),
                figure.(row, "td[data-role='trade-result']")}
           ) == [
             {"Hairline Loss SE", absent, {"0.00 EUR 0.0%", "is-flat"}},
             {"Hairline Gain plc", {"0.0%", "is-flat"}, {"0.00 EUR 0.0%", "is-flat"}},
             {"Level Lines AG", {"0.0%", "is-flat"}, {"0.00 EUR 0.0%", "is-flat"}}
           ]

    annualized = [{"is-flat", "0.0%"}, "·", {"is-flat", "0.0%"}, "p. a."]

    assert for(
             row <- phone_rows(view),
             do:
               {text(row, ".phone-row__name"), figure.(row, ".phone-row__figure"),
                figure2_nodes(row)}
           ) == [
             {"Hairline Loss SE", {"0.00 EUR", "is-flat"}, [{"is-flat", "0.0%"}, "total"]},
             {"Hairline Gain plc", {"0.00 EUR", "is-flat"}, annualized},
             {"Level Lines AG", {"0.00 EUR", "is-flat"}, annualized}
           ]
  end

  # User story:
  # As the operator reading totals that leave sales out,
  # I want the sales no rate converts and the quantities no buy was matched to
  # named above the figures, with what can be done about them,
  # so that a gap in the totals is stated, not silent.
  #
  # Acceptance criteria:
  # - Two attention notes lead the section, before the figures, and clamp:
  #   first the sale without a rate at its close date, then the quantity
  #   without a matched buy.
  # - The first says what the backfill can do and holds its button. It has no
  #   link: the daily sync cannot fill a past date.
  # - The second lists each sale as security, date and quantity and offers no
  #   remedy: there is none.
  # - The total and the matrix hold the converted trade alone: 1,190.10 of
  #   proceeds less 1,000.00.
  test "the sales the totals leave out are named above them", %{conn: conn} do
    world = base_world()
    converted = create_security!(name: "Euro Equity", ticker: nil)
    buy!(world, converted, quantity: "10", price: "100", date: ~D[2026-01-05])
    sell!(world, converted, quantity: "10", price: "120", fees: "9.90", date: ~D[2026-03-10])
    sell_pounds!(world, "Pound Holdings")
    delivered = create_security!(name: "Delivered Holdings", ticker: nil)
    delivery!(world, "inbound_delivery", delivered, "15", ~D[2026-01-10])
    sell!(world, delivered, quantity: "15", price: "20", date: ~D[2026-05-12])

    page = conn |> open(@trades) |> document()

    assert page
           |> node!("#realized-trades")
           |> Floki.children(include_text: false)
           |> Enum.take(3)
           |> Enum.flat_map(&Floki.attribute(&1, "id")) ==
             ["realized-excluded", "realized-unmatched", "realized-figures"]

    for note <- ["#realized-excluded", "#realized-unmatched"] do
      assert ["data-note--attention", "data-note--clamped"] -- classes(page, note) == [], note
    end

    assert text(page, "#realized-excluded .data-note__text") ==
             "1 sale could not be converted — no stored rate at its close date — and is " <>
               "excluded from every total: Pound Holdings. " <> @backfill

    assert texts(page, "#realized-excluded .data-note__actions button") ==
             ["Backfill historical rates"]

    assert texts(page, "#realized-excluded a") == []

    assert text(page, "#realized-unmatched .data-note__text") ==
             "1 sale has no matched buy for all or part of its quantity (shares from an " <>
               "inbound delivery, for example): that quantity is not included in the three " <>
               "figures, the rows or the matrix."

    assert text(page, "#realized-unmatched .data-note__actions") ==
             "The sale Delivered Holdings 2026-05-12 15.0000 units"

    assert text(page, "[data-role='realized-total']") == "+190.10 EUR"

    assert texts(page, "#realized-annual tbody tr") ==
             ["2026 (EUR) – – 190.10 – – – – – – – – – 190.10"]

    in_german = conn |> german() |> open(@trades) |> document()

    assert text(in_german, "#realized-unmatched .data-note__text") ==
             "1 Verkauf hat für seine ganze Stückzahl oder einen Teil davon keinen " <>
               "zugeordneten Kauf (z. B. aus einer Einlieferung): Diese Stückzahl ist in " <>
               "keiner der drei Kennzahlen, keiner Zeile und nicht in der Matrix enthalten."

    assert text(in_german, "#realized-unmatched .data-note__actions") ==
             "Der Verkauf Delivered Holdings 12.05.2026 15,0000 Stück"
  end

  # User story:
  # As the operator whose sales are left out for more than one reason,
  # I want every count once in the note's first sentence and each reason after
  # it naming its sales, with the backfill offered where a rate helps,
  # so that the note reads short and sends me to no remedy that cannot act.
  #
  # Acceptance criteria:
  # - The first sentence counts the sales of each reason; then each reason is
  #   said by its name and its sales, a name's own full stop ending the
  #   sentence.
  # - A sale without a rate at its close date and one whose buy has no figure in
  #   its currency are what a rate fixes: the backfill's sentence ends the note
  #   and its button stands below.
  # - A third currency, a buy paid in another currency and a buy of amount zero
  #   are not: no backfill is spoken of.
  test "two reasons a rate fixes are counted, named and offered the backfill", %{conn: conn} do
    world = base_world()
    arbolia = create_security!(name: "Arbolia Inc.", ticker: nil, currency: "USD")
    put_rate!("USD", ~D[2026-07-08], "1.25")

    account_trade!(world, "buy", arbolia, ~D[2025-02-12],
      quantity: "10",
      price: "80",
      gross_amount: "800"
    )

    sell_dollars!(world, arbolia, ~D[2026-07-08], quantity: "10", price: "120", settled: "960")

    # No rate is stored for the close date.
    kestrel = create_security!(name: "Kestrel Inc.", ticker: nil, currency: "USD")

    cross_trade!(world, kestrel,
      quantity: "10",
      price: "50",
      settled: "500",
      gross: "500",
      date: ~D[2026-01-05]
    )

    sell_dollars!(world, kestrel, ~D[2026-03-02], quantity: "10", price: "60", settled: "600")

    view = open(conn, @trades)

    assert exclusions(view) == [
             "Excluded from every total: 1 sale with no stored rate; " <>
               "1 sale whose buy has no figure in its currency.",
             "No stored rate: Kestrel Inc.",
             "Buy without a figure in the sale's currency: Arbolia Inc.",
             @backfill
           ]

    assert has_element?(view, "#realized-excluded .data-note__actions #fx-backfill-button")

    assert conn |> german() |> open(@trades) |> exclusions() |> Enum.take(3) == [
             "Aus jeder Summe ausgeschlossen: 1 Verkauf ohne gespeicherten Wechselkurs; " <>
               "1 Verkauf, dessen Kauf keinen Gegenwert in seiner Währung hat.",
             "Ohne gespeicherten Wechselkurs: Kestrel Inc.",
             "Kauf ohne Gegenwert in der Währung des Verkaufs: Arbolia Inc."
           ]
  end

  # Acceptance criteria (the story above):
  # - The facet's ⓘ says what each reason means, one per line in the note's
  #   order, after the facet's own text and the list's two method lines. A
  #   missing rate is defined by the facet's own text.
  test "the reasons no rate fixes are counted, named and defined in the ⓘ", %{conn: conn} do
    world = base_world()
    sell_dollar_fund!(world)
    sell_allotted_fund!(world)
    sell_franc_fund!(world)

    view = open(conn, @trades)

    assert exclusions(view) == [
             "Excluded from every total: 1 sale priced in a third currency; " <>
               "1 sale whose buy was paid in another currency; " <>
               "1 sale whose buy has an amount of zero.",
             "Third currency: Franc Fund.",
             "Buy paid in another currency: Dollar Fund.",
             "Buy of amount zero: Allotted Fund."
           ]

    refute has_element?(view, "#realized-excluded .data-note__actions")
    refute has_element?(view, "#fx-backfill-button")

    assert ["Realized gains and losses from FIFO-matched sales" <> _ | rest] =
             lines(view, "[data-role='facet-info'] p[role='tooltip']")

    assert rest == [
             "",
             "Deliveries open no lot",
             "p. a. only from 365 days of holding and only where a rate solves the flows",
             "",
             "Buy without a figure in the sale's currency: a buy the sale closes has no " <>
               "figure in the sale's currency.",
             "Third currency: the sale or a buy it closes is priced in a currency that is " <>
               "neither the security's nor its account's; no rate fixes it.",
             "Buy paid in another currency: a buy the sale closes was paid in another " <>
               "currency than the sale's, which no stored figure bridges; no rate fixes it.",
             "Buy of amount zero: a buy the sale closes has an amount of zero, which the " <>
               "rate backfill does not complete."
           ]

    in_german = conn |> german() |> open(@trades) |> document()

    assert exclusions(in_german) == [
             "Aus jeder Summe ausgeschlossen: 1 Verkauf in einer dritten Währung; " <>
               "1 Verkauf, dessen Kauf in einer anderen Währung bezahlt wurde; " <>
               "1 Verkauf, dessen Kauf einen Betrag von null hat.",
             "Dritte Währung: Franc Fund.",
             "Kauf in anderer Währung bezahlt: Dollar Fund.",
             "Kauf mit Betrag null: Allotted Fund."
           ]

    assert in_german |> lines("[data-role='facet-info'] p[role='tooltip']") |> Enum.take(-4) == [
             "Kauf ohne Gegenwert in der Währung des Verkaufs: Ein Kauf, den der Verkauf " <>
               "schließt, hat keinen Gegenwert in der Währung des Verkaufs.",
             "Dritte Währung: Der Verkauf oder ein Kauf, den er schließt, ist weder in der " <>
               "Währung des Wertpapiers noch in der seines Kontos bepreist; kein Wechselkurs " <>
               "behebt das.",
             "Kauf in anderer Währung bezahlt: Ein Kauf, den der Verkauf schließt, wurde in " <>
               "einer anderen Währung als der des Verkaufs bezahlt, die kein gespeicherter " <>
               "Wert überbrückt; kein Wechselkurs behebt das.",
             "Kauf mit Betrag null: Ein Kauf, den der Verkauf schließt, hat einen Betrag von " <>
               "null, den das Nachladen der Kurse nicht ergänzt."
           ]
  end

  # User story:
  # As the operator whose sales are left out for one reason,
  # I want that reason said in a full sentence that names its sales,
  # so that a single reason needs no count before it and no look at the ⓘ.
  test "a reason that stands alone is said in one sentence", %{conn: conn} do
    world = base_world()

    rows = [
      {"a buy paid in another currency", &sell_dollar_fund!/1,
       "1 sale is not convertible — a buy it closes was paid in another currency than the " <>
         "sale's, which no stored figure bridges — and is excluded from every total: Dollar Fund."},
      {"a buy of amount zero", &sell_allotted_fund!/1,
       "1 sale is not convertible — a buy it closes has an amount of zero, which the rate " <>
         "backfill does not complete — and is excluded from every total: Allotted Fund."}
    ]

    shown =
      for {reason, sell!, _sentence} <- rows do
        sale = sell!.(world)
        said = conn |> open(@trades) |> exclusions()
        # The sale goes again, so that the next row's reason stands alone too.
        {:ok, _sale} = Ledger.delete_transaction(Actor.owner_ui(), sale)
        {reason, said}
      end

    assert shown == for({reason, _sell, sentence} <- rows, do: {reason, [sentence]})
  end

  # User story:
  # As a local portfolio maintainer reading the English page,
  # I want a quantity of one to read "unit",
  # so that the unmatched-sells list does not say "1.0000 units".
  #
  # Acceptance criteria:
  # - One unit reads "1.0000 unit"; any other quantity, a fraction included,
  #   reads "units".
  # - The plural follows the quantity as displayed, at four places: 0.99996
  #   reads "1.0000 unit", never "1.0000 units".
  # - German reads "Stück" in both forms.
  test "an unmatched sell of one unit reads unit", %{conn: conn} do
    world = base_world()

    for {name, quantity, delivered, sold} <- [
          {"Brightwater Utilities plc", "1", ~D[2026-08-01], ~D[2026-08-24]},
          {"Saltmarsh Logistics SE", "0.5", ~D[2026-07-01], ~D[2026-08-04]},
          {"Nearshore Cables AG", "0.99996", ~D[2026-06-01], ~D[2026-06-15]}
        ] do
      security = create_security!(name: name, ticker: nil)
      delivery!(world, "inbound_delivery", security, quantity, delivered)
      sell!(world, security, quantity: quantity, price: "20", date: sold)
    end

    assert texts(open(conn, @trades), "[data-role='realized-unmatched-list'] li") == [
             "Brightwater Utilities plc 2026-08-24 1.0000 unit",
             "Saltmarsh Logistics SE 2026-08-04 0.5000 units",
             "Nearshore Cables AG 2026-06-15 1.0000 unit"
           ]

    assert texts(open(german(conn), @trades), "[data-role='realized-unmatched-list'] li") == [
             "Brightwater Utilities plc 24.08.2026 1,0000 Stück",
             "Saltmarsh Logistics SE 04.08.2026 0,5000 Stück",
             "Nearshore Cables AG 15.06.2026 1,0000 Stück"
           ]
  end

  # User story:
  # As a local portfolio maintainer who came from the Overview card's note
  # on a sale with no exchange rate,
  # I want the facet's note to name the same missing thing,
  # so that "kein gespeicherter Kurs" (a price) on the facet does not
  # contradict "Wechselkurs" (an exchange rate) on the card.
  #
  # Acceptance criteria:
  # - The German currency note says "kein gespeicherter Wechselkurs".
  # - The facet's ⓘ speaks of the exchange rate too.
  test "the German currency note names the exchange rate", %{conn: conn} do
    sell_pounds!(base_world(), "Harborline Freight Inc.")
    view = open(german(conn), @trades)

    assert text(view, "#realized-excluded") =~
             "1 Verkauf konnte nicht konvertiert werden — kein gespeicherter Wechselkurs an " <>
               "seinem Schlussdatum — und ist aus jeder Summe ausgeschlossen: Harborline Freight Inc."

    info = text(view, "[data-role='facet-composition']")
    assert info =~ "zum Wechselkurs seines eigenen Schlusstags"
    assert info =~ "kein Wechselkurs gespeichert"
    refute info =~ "zum Kurs"
  end

  # Acceptance criteria (board G1 rules 1, 2, 3 and 6, the CSS the pick adds):
  # - The dash is muted; the list's basis line has the basis voice; under
  #   560 px the table's wrapper gives way to the rows, which take the
  #   two-child track; the sign colour of Result and p. a. holds in the
  #   table (`.data-table tbody td { color }` outranks the bare class; since
  #   #1010 the general `.data-table td.is-positive / .is-negative` restores
  #   it in every data table and rule 6's scoped copy is retired).
  # - The dash is muted inside the table too, where the same td rule
  #   outranked it (closing act γ D4); the table is a reading table that
  #   fits its wrapper, the name and dates wrapping and the figures not, so
  #   Result stays in view at laptop widths (γ D9).
  test "the stylesheet carries the pick's rules" do
    css = File.read!("priv/static/app.css")

    assert css =~ ~r/\.trade-pa--na\s*\{[^}]*color:\s*var\(--color-text-muted\)/
    # #1142 (board 02 rule ②): the table's own dash rule became the general
    # one, which every data table's reason dash shares.
    assert css =~ ~r/\n\.data-table td\.trade-pa--na\s*\{[^}]*var\(--color-text-muted\)/
    refute css =~ "#realized-trades-table td.trade-pa--na"
    assert css =~ ~r/\.data-table-wrapper > #realized-trades-table\s*\{[^}]*min-width:\s*0/

    assert css =~
             ~r/#realized-trades-table td\.num,\s*#realized-trades-table th\.num\s*\{[^}]*nowrap/

    assert css =~ ~r/#realized-trades > \.summary-basis[^{]*\{[^}]*font-size:\s*12px/
    assert css =~ ~r/#realized-trades-phone-rows \.phone-row\s*\{[^}]*minmax\(0, 1fr\) auto/
    assert css =~ ~r/\n\.data-table td\.is-positive\s*\{[^}]*var\(--color-positive\)/
    assert css =~ ~r/\n\.data-table td\.is-negative\s*\{[^}]*var\(--color-danger\)/

    [phone_block] =
      Regex.run(~r/@media \(max-width: 560px\) \{\s*\/\* phone lists.*?\n\}/s, css)

    assert phone_block =~ "#realized-trades-table-wrapper"
  end
end
