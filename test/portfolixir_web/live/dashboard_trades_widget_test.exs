defmodule PortfolixirWeb.DashboardTradesWidgetTest do
  # The section „Trades“ of a dashboard (`realized_gains`): what its rows say
  # of a trade and its foot of the sales it leaves out. That its figures are
  # its route's stands in dashboard_cashflow_widgets_test.exs. Every name is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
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

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      document: 1,
      entries: 1,
      lines: 2,
      minus: 1,
      node!: 2,
      open: 2,
      text: 2,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  @section "#dashboard-realized-gains"

  setup do
    dashboard = dashboard!("Trades", stacked([{"realized_gains", "row"}]))
    %{trades: "/dashboards/#{dashboard.id}"}
  end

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

  # The section as the page shows it.
  defp section(conn, path), do: conn |> open(path) |> document() |> node!(@section)

  defp rows(section), do: Floki.find(section, "tr[data-role='entry']")

  # What the foot says of the sales that are in no figure.
  defp left_out(section),
    do: text(section, "[data-role='realized-gains-excluded'] .widget-warning__text")

  # Where a link of that note leads.
  defp remedy(section),
    do: Floki.attribute(section, "[data-role='realized-gains-excluded'] a", "href")

  # The realized total to the cent, as its tooltip has it.
  defp total(section),
    do: attribute(section, "[data-role='realized-figures'] .whole-amount", "title")

  # What colours a row's return a year, its gain and its percent.
  defp tones(row),
    do:
      {tone(row, "[data-label='p. a. %']"), tone(row, "[data-lead]"),
       tone(row, "[data-label='Gain %']")}

  defp tone(source, selector) do
    source
    |> classes(selector)
    |> Enum.filter(&(&1 in ~w(is-positive is-negative)))
    |> Enum.join(" ")
  end

  # User story:
  # As the operator asking whether a trade was worth it,
  # I want the section to open on three figures and each closed trade with what
  # it made, over its holding period and per year,
  # so that a two-week trade and a two-year trade with the same percentage do
  # not read alike, and a gain reads as a gain without its colour.
  #
  # Acceptance criteria:
  # - The realized total, the hit rate and the average holding period lead; with
  #   every sale matched and converted the foot warns of nothing.
  # - Each trade links to its security's Trades tab. A phone shows its gain
  #   alone; the sale's day, the gain in percent, the return a year and the days
  #   held are columns from a tile of 600 px. What was paid and received, in the
  #   trade's own currency, the quantity and the buy's day are its detail.
  # - A trade held 365 days or more shows its annualized return, a shorter one a
  #   muted dash with its reason, as its title and for the screen reader.
  # - Every gain, percent and p. a. figure carries its sign and its colour; each
  #   unit stands in the column's head alone. The gains and the total are
  #   without cents, which their tooltips and an opened trade have.
  # - The ⓘ says what cost and proceeds hold and which trades have a p. a.
  test "the section opens on three figures and the closed trades", %{conn: conn, trades: trades} do
    {_world, %{long: long, fade: fade, quick: quick}} = seed_reach!()
    section = section(conn, trades)

    assert Floki.find(section, ".widget-warning") == []

    assert texts(section, "[data-role='realized-figures'] dl > div") == [
             "Realized total EUR +60 +60.00",
             "Hit rate 33.3% over 3 closed trades",
             "Average holding period 497 days"
           ]

    assert tone(section, "[data-role='realized-figures'] .whole-amount") == "is-positive"

    assert texts(section, "[data-role='entries'] thead th") ==
             ["Security", "Sold on", "Gain EUR", "Gain %", "p. a. %", "Days"]

    rows = rows(section)

    assert entries(section) == [
             {"Quickturn Retail",
              %{
                "Sold on" => "2026-03-03",
                "Gain EUR" => minus("-20.00"),
                "Gain %" => minus("-10.0"),
                "p. a. %" => "– not annualized, under one year of holding",
                "Days" => "30",
                "Bought on" => "2026-02-01",
                "Quantity" => "4",
                "Cost EUR" => "200.00",
                "Proceeds EUR" => "180.00"
              }},
             {"Longhold Industries",
              %{
                "Sold on" => "2026-01-01",
                "Gain EUR" => "+440.00",
                "Gain %" => "+44.0",
                "p. a. %" => "+20.0",
                "Days" => "730",
                "Bought on" => "2024-01-02",
                "Quantity" => "10",
                "Cost EUR" => "1,000.00",
                "Proceeds EUR" => "1,440.00"
              }},
             {"Slowfade Materials",
              %{
                "Sold on" => "2025-05-31",
                "Gain EUR" => minus("-360.00"),
                "Gain %" => minus("-36.0"),
                "p. a. %" => minus("-20.0"),
                "Days" => "730",
                "Bought on" => "2023-06-01",
                "Quantity" => "10",
                "Cost EUR" => "1,000.00",
                "Proceeds EUR" => "640.00"
              }}
           ]

    assert texts(section, "td[data-lead] .whole-amount__brief") ==
             [minus("-20"), "+440", minus("-360")]

    assert Enum.map(rows, &tones/1) == [
             {"", "is-negative", "is-negative"},
             {"is-positive", "is-positive", "is-positive"},
             {"is-negative", "is-negative", "is-negative"}
           ]

    assert Enum.map(rows, &attribute(&1, ".entries__link a", "href")) ==
             for(security <- [quick, long, fade], do: "/securities/#{security.id}?tab=trades")

    dash = node!(hd(rows), "[data-label='p. a. %'] .matrix-zero")

    assert attribute(dash, "span.matrix-zero", "title") ==
             "Not annualized under one year of holding"

    assert text(dash, ".visually-hidden") == "not annualized, under one year of holding"

    info = text(section, "[data-role='section-info'] p")

    assert info =~
             "fees and taxes in cost and proceeds, income received while a trade was open not included"

    assert info =~ "Deliveries open no lot"
    assert info =~ "p. a. only from 365 days of holding and only where a rate solves the flows"
  end

  # User story:
  # As the operator reading the section in German,
  # I want its names, figures and reasons in German,
  # so that a total loss after 600 days says why it has no p. a.
  #
  # Acceptance criteria:
  # - A loss below the holding period and one without a solving rate each give
  #   their own reason, as the dash's title and for the screen reader.
  # - A realized total below zero carries its sign and the loss colour.
  test "the section reads German", %{conn: conn, trades: trades} do
    {world, _securities} = seed_reach!()
    tamarisk = create_security!(name: "Tamarisk Mining Ltd", ticker: "TML")
    buy!(world, tamarisk, quantity: "10", price: "40", date: ~D[2024-11-02])
    sell!(world, tamarisk, quantity: "10", price: "0", date: ~D[2026-06-25])

    section = section(german(conn), trades)

    assert text(section, "h2") == "Trades"
    assert total(section) == minus("-340,00")
    assert tone(section, "[data-role='realized-figures'] .whole-amount") == "is-negative"

    no_rate = "keine annualisierte Rendite, kein Zinssatz löst die Zahlungen dieses Trades"
    too_short = "nicht annualisiert, unter einem Jahr Haltedauer"
    rows = rows(section)

    assert for(
             {_name, figures} <- entries(section),
             do: {figures["Gewinn EUR"], figures["p. a. %"]}
           ) ==
             [
               {minus("-400,00"), "– " <> no_rate},
               {minus("-20,00"), "– " <> too_short},
               {"+440,00", "+20,0"},
               {minus("-360,00"), minus("-20,0")}
             ]

    assert {"Tamarisk Mining Ltd", first} = hd(entries(section))
    assert ["02.11.2024", "25.06.2026"] -- Map.values(first) == []

    assert Floki.attribute(rows, "[data-label='p. a. %'] .matrix-zero", "title") == [
             "Keine annualisierte Rendite: kein Zinssatz löst die Zahlungen dieses Trades",
             "Unter einem Jahr Haltedauer nicht annualisiert"
           ]

    info = text(section, "[data-role='section-info'] p")
    assert info =~ "Einlieferungen eröffnen keinen Lot"

    assert info =~
             "p. a. erst ab 365 Tagen Haltedauer und nur, wo ein Zinssatz die Zahlungen löst"
  end

  # User story:
  # As the operator reading a trade that broke even,
  # I want its sign and its colour decided on the figure as displayed,
  # so that no "+0.0" or "-0.00" reads as a gain or a loss.
  #
  # Acceptance criteria:
  # - A break-even trade, a gain of 0.004 EUR and a loss of 0.003 EUR read "0",
  #   "0.0" percent, and "0.0" p. a. from a year of holding, unsigned and
  #   without a colour.
  # - So does a realized total that rounds to zero. A month that rounds to zero
  #   is a dash in the table of years, its year "0.00".
  test "a trade or a total that rounds to zero reads unsigned and without a colour",
       %{conn: conn, trades: trades} do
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

    view = open(conn, trades)
    section = view |> document() |> node!(@section)

    assert total(section) == "0.00"
    assert tone(section, "[data-role='realized-figures'] .whole-amount") == ""
    assert texts(section, "td[data-lead] .whole-amount__brief") == ["0", "0", "0"]

    assert for(
             {name, figures} <- entries(section),
             do: {name, figures["Gain EUR"], figures["Gain %"], figures["p. a. %"]}
           ) == [
             {"Hairline Loss SE", "0.00", "0.0", "– not annualized, under one year of holding"},
             {"Hairline Gain plc", "0.00", "0.0", "0.0"},
             {"Level Lines AG", "0.00", "0.0", "0.0"}
           ]

    assert section |> rows() |> Enum.map(&tones/1) |> Enum.uniq() == [{"", "", ""}]

    view |> element(@section <> " button[phx-value-year='2026']") |> render_click()

    years =
      view
      |> document()
      |> Floki.filter_out(".whole-amount__brief")
      |> Floki.find(@section <> " [data-role='years-table'] tbody tr")
      |> Enum.map(&texts(&1, "th, td"))

    assert Enum.take(years, 4) == [["2026", "0.00"], ["Jan", "–"], ["Feb", "–"], ["Mar", "–"]]
    assert List.last(years) == ["2025", "0.00"]
  end

  # User story:
  # As the operator reading totals that leave sales out,
  # I want the sales no rate converts and the quantities no buy was matched to
  # named under the figures, with what can be done about them,
  # so that a gap in the totals is stated, not silent, and it closes once the
  # rate is stored.
  #
  # Acceptance criteria:
  # - The total, the years and the rows hold the converted trade alone: 1,190.10
  #   of proceeds less 1,000.00.
  # - The sale without a rate on its day leads to the exchange rates. With the
  #   rate stored the section counts it, at that day's rate: 40 pounds at 0.85
  #   are 47.06 euros.
  # - The quantity without a matched buy is listed as security, date and quantity
  #   and offers no remedy: there is none.
  test "the sales the totals leave out are named, and one a rate converts comes in",
       %{conn: conn, trades: trades} do
    world = base_world()
    converted = create_security!(name: "Euro Equity", ticker: nil)
    buy!(world, converted, quantity: "10", price: "100", date: ~D[2026-01-05])
    sell!(world, converted, quantity: "10", price: "120", fees: "9.90", date: ~D[2026-03-10])
    sell_pounds!(world, "Pound Holdings")
    delivered = create_security!(name: "Delivered Holdings", ticker: nil)
    delivery!(world, "inbound_delivery", delivered, "15", ~D[2026-01-10])
    sell!(world, delivered, quantity: "15", price: "20", date: ~D[2026-05-12])

    section = section(conn, trades)

    assert left_out(section) ==
             "In no figure: 1 sale with no stored rate (Pound Holdings)"

    assert remedy(section) == ["/portfolios#exchange-rates"]

    assert text(section, "[data-role='realized-unmatched']") ==
             "⚠ 1 sale has no matched buy for all or part of its quantity (shares from an " <>
               "inbound delivery, for example): that quantity is in none of these figures."

    assert text(section, "[data-role='realized-unmatched-list']") ==
             "The sale Delivered Holdings 2026-05-12 15.0000 units"

    assert total(section) == "+190.10"
    assert texts(section, "[data-role='years-table'] tbody tr") == ["2026 +190 +190.10"]
    assert for({name, _figures} <- entries(section), do: name) == ["Euro Equity"]

    german = section(german(conn), trades)

    assert text(german, "[data-role='realized-unmatched'] .widget-warning__text") ==
             "1 Verkauf hat für seine ganze Stückzahl oder einen Teil davon keinen " <>
               "zugeordneten Kauf (z. B. aus einer Einlieferung): Diese Stückzahl ist in " <>
               "keiner dieser Zahlen enthalten."

    assert text(german, "[data-role='realized-unmatched-list']") ==
             "Der Verkauf Delivered Holdings 12.05.2026 15,0000 Stück"

    put_rate!("GBP", ~D[2026-02-20], "0.85")
    section = section(conn, trades)
    assert Floki.find(section, "[data-role='realized-gains-excluded']") == []
    assert total(section) == "+237.16"

    assert {"Pound Holdings", pounds} = section |> entries() |> List.last()
    assert %{"Cost GBP" => "20.00", "Proceeds GBP" => "60.00"} = pounds
    assert %{"Gain EUR" => "+47.06", "Gain %" => "+200.0"} = pounds
  end

  # User story:
  # As the operator whose sales are left out for more than one reason,
  # I want every count with its sales in one sentence, and a way to the exchange
  # rates where a rate helps,
  # so that the note reads short and sends me to no remedy that cannot act.
  #
  # Acceptance criteria:
  # - The sentence counts the sales of each reason and names them.
  # - A sale without a rate at its close date and one whose buy has no figure in
  #   its currency are what a rate fixes: the note leads to the exchange rates.
  # - A third currency, a buy paid in another currency and a buy of amount zero
  #   are not: the note leads nowhere.
  test "two reasons a rate fixes are counted, named and lead to the exchange rates",
       %{conn: conn, trades: trades} do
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

    section = section(conn, trades)

    assert left_out(section) ==
             "In no figure: 1 sale with no stored rate (Kestrel Inc.); " <>
               "1 sale whose buy has no figure in its currency (Arbolia Inc.)"

    assert remedy(section) == ["/portfolios#exchange-rates"]

    assert conn |> german() |> section(trades) |> left_out() ==
             "In keiner Zahl: 1 Verkauf ohne gespeicherten Wechselkurs (Kestrel Inc.); " <>
               "1 Verkauf, dessen Kauf keinen Gegenwert in seiner Währung hat (Arbolia Inc.)"
  end

  # Acceptance criteria (the story above):
  # - The ⓘ says what each reason means, one per line in the note's order, after
  #   the section's own text and its two lines on the method. A missing rate is
  #   defined by the section's own text.
  test "the reasons no rate fixes are counted, named and defined in the ⓘ",
       %{conn: conn, trades: trades} do
    world = base_world()
    sell_dollar_fund!(world)
    sell_allotted_fund!(world)
    sell_franc_fund!(world)

    section = section(conn, trades)

    assert left_out(section) ==
             "In no figure: 1 sale priced in a third currency (Franc Fund); " <>
               "1 sale whose buy was paid in another currency (Dollar Fund); " <>
               "1 sale whose buy has an amount of zero (Allotted Fund)"

    assert remedy(section) == []

    assert ["The result of every closed trade over every portfolio" <> _ | rest] =
             lines(section, "[data-role='section-info'] p")

    assert rest == [
             "Deliveries open no lot",
             "p. a. only from 365 days of holding and only where a rate solves the flows",
             "Buy without a figure in the sale's currency: a buy the sale closes has no " <>
               "figure in the sale's currency.",
             "Third currency: the sale or a buy it closes is priced in a currency that is " <>
               "neither the security's nor its account's; no rate fixes it.",
             "Buy paid in another currency: a buy the sale closes was paid in another " <>
               "currency than the sale's, which no stored figure bridges; no rate fixes it.",
             "Buy of amount zero: a buy the sale closes has an amount of zero, which the " <>
               "rate backfill does not complete."
           ]

    german = section(german(conn), trades)

    assert left_out(german) ==
             "In keiner Zahl: 1 Verkauf in einer dritten Währung (Franc Fund); " <>
               "1 Verkauf, dessen Kauf in einer anderen Währung bezahlt wurde (Dollar Fund); " <>
               "1 Verkauf, dessen Kauf einen Betrag von null hat (Allotted Fund)"

    assert german |> lines("[data-role='section-info'] p") |> Enum.take(-4) == [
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
  test "an unmatched sell of one unit reads unit", %{conn: conn, trades: trades} do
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

    listed = "[data-role='realized-unmatched-list'] li"

    assert conn |> section(trades) |> texts(listed) == [
             "Brightwater Utilities plc 2026-08-24 1.0000 unit",
             "Saltmarsh Logistics SE 2026-08-04 0.5000 units",
             "Nearshore Cables AG 2026-06-15 1.0000 unit"
           ]

    assert conn |> german() |> section(trades) |> texts(listed) == [
             "Brightwater Utilities plc 24.08.2026 1,0000 Stück",
             "Saltmarsh Logistics SE 04.08.2026 0,5000 Stück",
             "Nearshore Cables AG 15.06.2026 1,0000 Stück"
           ]
  end
end
