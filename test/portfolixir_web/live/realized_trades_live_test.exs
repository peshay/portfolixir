defmodule PortfolixirWeb.RealizedTradesLiveTest do
  # The Trades facet of Cash flow. The page's other facets stand in
  # income_live_test.exs. Every name is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      delivery!: 5,
      sell!: 3
    ]

  @trades "/cashflow?tab=realized"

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

  # A closed trade in pounds. No rate is stored for its close date, so no total
  # holds it.
  defp sell_pounds!(world, name) do
    security = create_security!(name: name, ticker: nil, currency: "GBP")

    pounds =
      Map.merge(
        world,
        add_depot(world.portfolio,
          currency: "GBP",
          cash_name: "GBP Cash",
          depot_name: "GBP Depot"
        )
      )

    buy!(pounds, security, quantity: "2", price: "10", date: ~D[2026-01-09], currency: "GBP")
    sell!(pounds, security, quantity: "2", price: "30", date: ~D[2026-02-20], currency: "GBP")
  end

  # The trades of the table and of the phone rows, in the order of the page.
  defp table_rows(view),
    do: view |> document() |> Floki.find("#realized-trades-table tbody tr")

  defp phone_rows(view),
    do: view |> document() |> Floki.find("#realized-trades-phone-rows li.phone-row")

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
  # - Every result, percent and p. a. figure carries its sign and its colour.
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

    refute has_element?(view, "#realized-trades .data-note")

    assert texts(view, "#realized-figures article") == [
             "Realized total +60.00 EUR",
             "Hit rate 33.3% over 3 closed trades",
             "Average holding period 497 days"
           ]

    assert tone(view, "#realized-figures [data-role='realized-total']") == "is-positive"

    assert texts(view, "#realized-trades-table-wrapper > #realized-trades-table thead th") ==
             ["Security", "Bought → sold", "Holding period", "Quantity", "Cost", "Proceeds"] ++
               ["p. a.", "Result"]

    rows = table_rows(view)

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

    phone = phone_rows(view)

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

    assert text(view, "#realized-trades > p.summary-basis[data-role='trades-basis']") ==
             "fees and taxes in cost and proceeds · income received while a trade was open not included"

    info = text(view, "[data-role='facet-composition']")
    assert info =~ "Deliveries open no lot"
    assert info =~ "p. a. only from 365 days of holding and only where a rate solves the flows"

    assert text(view, "#realized-annual > h2") == "Realized per period"
    assert text(view, "#realized-annual-disclosure > summary") == "Year and month matrix"

    assert texts(view, "#realized-annual-disclosure tbody td:first-child") ==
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
    settle(view)

    assert text(view, "#app-topbar-title") == "Trades"
    assert texts(view, "[data-role='cashflow-facets'] a[aria-current='true']") == ["Trades"]

    assert text(view, "#app-topbar-subtitle") ==
             "Abgeschlossene Trades und ihr realisiertes Ergebnis"

    assert text(view, "[data-role='facet-basis']") =~ "FIFO je Wertpapier · alle Depots"

    no_rate = "keine annualisierte Rendite, kein Zinssatz löst die Zahlungen dieses Trades"
    too_short = "nicht annualisiert, unter einem Jahr Haltedauer"

    assert text(view, "[data-role='realized-total']") == "-340,00 EUR"
    assert tone(view, "[data-role='realized-total']") == "is-negative"

    assert Enum.map(table_rows(view), &(&1 |> texts("td") |> Enum.take(-2))) == [
             ["— " <> no_rate, "-400,00 EUR -100,0%"],
             ["— " <> too_short, "-20,00 EUR -10,0%"],
             ["+20,0%", "+440,00 EUR +44,0%"],
             ["-20,0%", "-360,00 EUR -36,0%"]
           ]

    assert for(
             row <- Enum.take(table_rows(view), 2),
             do: attribute(row, "td.trade-pa--na", "title")
           ) ==
             [
               "Keine annualisierte Rendite: kein Zinssatz löst die Zahlungen dieses Trades",
               "Unter einem Jahr Haltedauer nicht annualisiert"
             ]

    assert Enum.map(phone_rows(view), &phone_row/1) == [
             ["Tamarisk Mining Ltd", "02.11.2024 → 25.06.2026 · 600 Tage", "-400,00 EUR"] ++
               ["-100,0% gesamt", no_rate],
             ["Quickturn Retail", "01.02.2026 → 03.03.2026 · 30 Tage", "-20,00 EUR"] ++
               ["-10,0% gesamt", too_short],
             ["Longhold Industries", "02.01.2024 → 01.01.2026 · 730 Tage", "+440,00 EUR"] ++
               ["+44,0% · +20,0% p. a."],
             ["Slowfade Materials", "01.06.2023 → 31.05.2025 · 730 Tage", "-360,00 EUR"] ++
               ["-36,0% · -20,0% p. a."]
           ]

    assert figure2_nodes(hd(phone_rows(view))) == [{"decimal-negative", "-100,0%"}, "gesamt"]

    assert text(view, "[data-role='trades-basis']") =~
             "Gebühren und Steuern in Einstand und Erlös"

    info = text(view, "[data-role='facet-composition']")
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
  # As a local portfolio maintainer with an imported history,
  # I want the sells no buy could be matched to named where the totals are
  # read,
  # so that a sale of delivered-in shares missing from every figure is a
  # stated gap, not a silent one.
  #
  # Acceptance criteria:
  # - An attention note leads the section with the count and the reason,
  #   after the currency-exclusion note when both appear, before the figures.
  # - Its disclosure lists each sell as security · date · quantity.
  # - It carries no remedy control: there is none (UX-DR25 clause 3); the
  #   basis line under the list states the limit.
  # - The note speaks of the unmatched quantity: a sale larger than the
  #   shares bought keeps its matched part as a trade.
  test "the sells no buy was matched to are named after the currency note", %{conn: conn} do
    world = base_world()
    delivered = create_security!(name: "Delivered Holdings", ticker: "DHD")
    delivery!(world, "inbound_delivery", delivered, "15", ~D[2026-01-10])
    sell!(world, delivered, quantity: "15", price: "20", date: ~D[2026-05-12])

    # The currency note.
    sell_pounds!(world, "Pound Holdings")

    view = open(conn, @trades)

    assert text(view, "#realized-unmatched[data-role='realized-unmatched'] .data-note__text") ==
             "1 sale has no matched buy for all or part of its quantity (shares from an inbound delivery, for example): that quantity is not included in the three figures, the rows or the matrix."

    assert texts(view, "[data-role='realized-unmatched-list'] li") ==
             ["Delivered Holdings 2026-05-12 15.0000 units"]

    # No remedy control in the note's body; the clamp's own "more" (I1,
    # #1351) sits outside it.
    refute has_element?(view, "#realized-unmatched .data-note__body button")

    section = view |> element("#realized-trades") |> render()
    {excluded_at, _} = :binary.match(section, "realized-excluded")
    {unmatched_at, _} = :binary.match(section, "realized-unmatched")
    {figures_at, _} = :binary.match(section, "realized-figures")
    assert excluded_at < unmatched_at and unmatched_at < figures_at

    # In German, the board's copy and the German date and quantity forms.
    in_german = open(german(conn), @trades)

    assert text(in_german, "#realized-unmatched .data-note__text") ==
             "1 Verkauf hat für seine ganze Stückzahl oder einen Teil davon keinen zugeordneten Kauf (z. B. aus einer Einlieferung): Diese Stückzahl ist in keiner der drei Kennzahlen, keiner Zeile und nicht in der Matrix enthalten."

    assert text(in_german, "[data-role='realized-unmatched-list'] summary") == "Der Verkauf"

    assert texts(in_german, "[data-role='realized-unmatched-list'] li") ==
             ["Delivered Holdings 12.05.2026 15,0000 Stück"]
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
