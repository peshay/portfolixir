defmodule PortfolixirWeb.SecuritiesTradesTabTest do
  # The Trades tab of a security: its open lots, its closed trades and the
  # sells no buy was matched to (ADR-0015, ADR-0033; board
  # ux-design-2026-10-02/01-trades-tab-pa). What a trade earns a year is
  # trade_return_test.exs, which lots a trade closes the ledger's own files;
  # a trade no rate converts is unconvertible_trade_live_test.exs. Every
  # name, date and figure is invented.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [has_element?: 2]
  import Portfolixir.StoredRows, only: [store_booking!: 3]
  import Portfolixir.WorldFixtures
  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  @panel "#detail-tab-panel-trades"
  @closed "#detail-closed-trades-table"
  @phone "#detail-closed-trades-phone-rows li.phone-row"
  @unmatched "#detail-closed-trades-note"

  defp trades(conn, security), do: open(conn, "/securities/#{security.id}?tab=trades")

  defp world!(name),
    do: base_world(name: name, cash_name: "#{name} Cash", depot_name: "#{name} Depot")

  # One invented security with three closed trades and two sells of
  # delivered-in shares, FIFO in one queue:
  # - 2023-06-01 → 2025-05-31, 730 days, 10 × 100 → 10 × 64: -20 % a year;
  # - 2024-01-02 → 2026-01-01, 730 days, 10 × 100 → 10 × 144: +20 % a year;
  # - 2026-02-01 → 2026-03-03, 30 days, 4 × 50 → 4 × 45: not annualized;
  # - 20 shares delivered in on 2026-04-01, sold as 8 (2026-04-20) and
  #   12 (2026-05-28): no lot, so no trade.
  defp nordwind! do
    world = world!("Tab World")
    nordwind = create_security!(name: "Nordwind Industrie AG", ticker: "NWI")

    buy!(world, nordwind, quantity: "10", price: "100", date: ~D[2023-06-01])
    buy!(world, nordwind, quantity: "10", price: "100", date: ~D[2024-01-02])
    sell!(world, nordwind, quantity: "10", price: "64", date: ~D[2025-05-31])
    sell!(world, nordwind, quantity: "10", price: "144", date: ~D[2026-01-01])
    buy!(world, nordwind, quantity: "4", price: "50", date: ~D[2026-02-01])
    sell!(world, nordwind, quantity: "4", price: "45", date: ~D[2026-03-03])
    deliver_untraded!(world, nordwind, "20", date: ~D[2026-04-01])
    sell!(world, nordwind, quantity: "8", price: "60", date: ~D[2026-04-20])
    sell!(world, nordwind, quantity: "12", price: "62", date: ~D[2026-05-28])
    nordwind
  end

  # The closed trades as the table shows them, in the order they closed, each
  # cell as it reads: the texts of one cell joined as they stand, so a missing
  # space shows.
  defp closed(view) do
    for row <- view |> document() |> Floki.find(@closed <> " tbody tr"),
        do: texts(row, "td", sep: "")
  end

  # The open lots as the table shows them.
  defp lots(view) do
    [table | _closed] = view |> document() |> Floki.find(@panel <> " table.detail-trades-table")
    for row <- Floki.find(table, "tbody tr"), do: texts(row, "td")
  end

  # The phone rows: opened → closed, quantity · days, the result, the period
  # return with the p. a. figure, and why there is none.
  defp phone(view) do
    for row <- view |> document() |> Floki.find(@phone) do
      Enum.map(
        ~w(.phone-row__name .phone-row__ids .phone-row__figure .phone-row__figure2),
        &text(row, &1)
      ) ++ texts(row, ".visually-hidden[data-role='pa-absent']")
    end
  end

  # What colours the signed cells of a row: gain, loss or flat.
  defp signs(row) do
    for cell <- Floki.find(row, "td"),
        class <- cell |> Floki.attribute("class") |> Enum.flat_map(&String.split/1),
        String.starts_with?(class, "is-"),
        do: class
  end

  # The unmatched sells: the note's text, its disclosure and its rows.
  defp unmatched(view) do
    {text(view, @unmatched <> " .data-note__text"), text(view, @unmatched <> " summary"),
     for(
       row <- view |> document() |> Floki.find(@unmatched <> " .excluded-list li"),
       do: texts(row, "span.num")
     )}
  end

  # User story (#1029, Sprint 18 F6; board ux-design-2026-10-02/01-trades-tab-pa,
  # pick H1 "after"; UX-DR25 and UX-DR27):
  # As a local portfolio maintainer who followed a trade from the Trades
  # facet or the Overview card to its security,
  # I want the security's own closed trades to show each trade's p. a. figure
  # beside its result, on a phone as in the table, and the sells no buy was
  # matched to named above them,
  # so that a two-year trade and a two-week trade no longer read alike, and
  # an inbound delivery that opened no lot does not read as an error.
  #
  # Acceptance criteria:
  # - "p. a." sits between "Days" and "Realised P&L". From 365 days of
  #   holding it is the trade's annualized return, one decimal, signed, in
  #   its sign's colour; below, a muted dash whose reason rides the cell's
  #   title and a visually hidden sentence.
  # - The result reads figure, space, currency (#1213, #1321).
  # - A phone row reads opened → closed, quantity · days, the result, the
  #   period return and, from 365 days, the p. a. figure; without one it
  #   says why to a screen reader and shows no dash.
  # - The note leads the section, under its heading, counts the sells, names
  #   an inbound delivery as the usual cause and lists each sell, newest
  #   first, in a closed disclosure; it holds no remedy control.
  # - The basis line under the list states the rules. "p. a." is set with a
  #   no-break space, so it never breaks across lines.
  test "the closed trades read with their p. a. figure, the unmatched sells above them",
       %{conn: conn} do
    view = trades(conn, nordwind!())

    assert texts(view, @closed <> " thead th") ==
             ["Opened", "Closed", "Quantity", "Avg buy", "Avg sell", "Days", "p.\u00A0a."] ++
               ["Realised P&L", "%"]

    under_a_year = "not annualized, under one year of holding"

    assert closed(view) == [
             ["2023-06-01", "2025-05-31", "10.0000", "100.00", "64.00", "730"] ++
               ["-20.0%", "-360.00 EUR", "-36.0%"],
             ["2024-01-02", "2026-01-01", "10.0000", "100.00", "144.00", "730"] ++
               ["+20.0%", "+440.00 EUR", "+44.0%"],
             ["2026-02-01", "2026-03-03", "4.0000", "50.00", "45.00", "30"] ++
               ["—" <> under_a_year, "-20.00 EUR", "-10.0%"]
           ]

    assert view |> document() |> Floki.find(@closed <> " tbody tr") |> Enum.map(&signs/1) == [
             ["is-negative", "is-negative", "is-negative"],
             ["is-positive", "is-positive", "is-positive"],
             ["is-negative", "is-negative"]
           ]

    dash = node!(view, @closed <> " td.trade-pa--na")
    assert Floki.attribute(dash, "title") == ["Not annualized under one year of holding"]
    assert text(dash, "[aria-hidden='true']") == "—"
    assert text(dash, ".visually-hidden") == under_a_year

    assert attribute(view, "ul#detail-closed-trades-phone-rows", "aria-label") == "Closed trades"

    assert phone(view) == [
             ["2023-06-01 → 2025-05-31", "10.0000 units · 730 days", "-360.00 EUR"] ++
               ["-36.0% · -20.0% p.\u00A0a."],
             ["2024-01-02 → 2026-01-01", "10.0000 units · 730 days", "+440.00 EUR"] ++
               ["+44.0% · +20.0% p.\u00A0a."],
             ["2026-02-01 → 2026-03-03", "4.0000 units · 30 days", "-20.00 EUR", "-10.0%"] ++
               [under_a_year]
           ]

    [_fade, long, _quick] = view |> document() |> Floki.find(@phone)
    assert "is-positive" in classes(long, ".phone-row__figure")

    assert long |> Floki.find(".phone-row__figure2 span") |> Floki.attribute("class") ==
             ["decimal-positive", "decimal-positive"]

    assert unmatched(view) == {
             "2 sales have no matched buy for all or part of their quantity (shares from " <>
               "inbound deliveries, for example): that quantity is not included in any closed trade.",
             "The 2 sales",
             [["2026-05-28", "12.0000 units"], ["2026-04-20", "8.0000 units"]]
           }

    assert "data-note--attention" in classes(view, @unmatched)
    assert attribute(view, @unmatched <> " details", "open") == nil
    refute has_element?(view, @unmatched <> " .data-note__body button")

    blocks =
      for block <- view |> node!(@panel) |> Floki.children(include_text: false),
          do: hd(Floki.attribute(block, "id") ++ Floki.attribute(block, "class"))

    assert Enum.take(blocks, 5) ==
             ["section-title"] ++
               Enum.map(~w(note table-wrap phone-rows basis), &"detail-closed-trades-#{&1}")

    assert text(view, "#detail-closed-trades-basis") ==
             "Across every depot · fees and taxes in the realised P&L, not in avg buy and avg " <>
               "sell · income received while a trade was open not included"
  end

  # User story (#1060, Sprint 19 PR γ U2; board ux-design-2026-10-04/04-trades):
  # As a local portfolio maintainer reading a security's Trades tab in German,
  # I want its words, its dates and its figures in the German form,
  # so that the tab no longer reads "2024-03-14" and "+27,07 %" beside a phone
  # row and a p. a. column that read "+27,1%".
  #
  # Acceptance criteria:
  # - The columns, the dash's reason, the note and its list, the basis line
  #   and the phone rows are German; no ISO date is left on the panel.
  # - Both "%" columns print one decimal with the sign glued on.
  test "the Trades tab is German where the page is", %{conn: conn} do
    view = conn |> german() |> trades(nordwind!())

    assert view |> texts(@closed <> " thead th") |> Enum.slice(5, 3) ==
             ["Tage", "p.\u00A0a.", "Realisierter G/V"]

    under_a_year = "nicht annualisiert, unter einem Jahr Haltedauer"

    assert closed(view) == [
             ["01.06.2023", "31.05.2025", "10,0000", "100,00", "64,00", "730"] ++
               ["-20,0%", "-360,00 EUR", "-36,0%"],
             ["02.01.2024", "01.01.2026", "10,0000", "100,00", "144,00", "730"] ++
               ["+20,0%", "+440,00 EUR", "+44,0%"],
             ["01.02.2026", "03.03.2026", "4,0000", "50,00", "45,00", "30"] ++
               ["—" <> under_a_year, "-20,00 EUR", "-10,0%"]
           ]

    assert attribute(view, @closed <> " td.trade-pa--na", "title") ==
             "Unter einem Jahr Haltedauer nicht annualisiert"

    assert view |> phone() |> Enum.at(1) ==
             ["02.01.2024 → 01.01.2026", "10,0000 Stück · 730 Tage", "+440,00 EUR"] ++
               ["+44,0% · +20,0% p.\u00A0a."]

    assert unmatched(view) == {
             "2 Verkäufe haben für ihre ganze Stückzahl oder einen Teil davon keinen " <>
               "zugeordneten Kauf (z. B. aus Einlieferungen): Diese Stückzahl ist in keinem " <>
               "abgeschlossenen Trade enthalten.",
             "Die 2 Verkäufe",
             [["28.05.2026", "12,0000 Stück"], ["20.04.2026", "8,0000 Stück"]]
           }

    assert text(view, @unmatched <> " .data-note__word") == "Achtung"

    assert text(view, "#detail-closed-trades-basis") ==
             "Über alle Depots · Gebühren und Steuern im G/V, nicht in Ø Kauf und Ø Verkauf · " <>
               "Erträge während der Haltedauer nicht enthalten"

    # No ISO date and no "5 %" is left on the panel.
    refute text(view, @panel) =~ ~r/\d{4}-\d{2}-\d{2}|\d %/
  end

  # User story (#1089 and #1060; board ux-design-2026-11-03-sprint23-i1 ①):
  # As the operator reading why a closed trade has no p. a. figure, by eye or
  # with a screen reader,
  # I want a total loss held for years to say that no rate solves it, in the
  # table and on its phone row, and the ⓘ beside „Closed trades (FIFO)“ to
  # hold the rule,
  # so that the dash does not read as a short holding period.
  #
  # Acceptance criteria:
  # - The p. a. cell is the muted dash with the solver's reason in its title
  #   and its hidden sentence; the phone row carries the same sentence.
  # - The heading's ⓘ, labelled „About this section“, holds the section's
  #   two rules, one per line. Each in English and in German.
  test "a long trade no rate solves says so, and the heading's ⓘ holds the rule", %{conn: conn} do
    world = world!("Loss World")
    halvorsen = create_security!(name: "Halvorsen Shipping AS", ticker: "HSA")
    buy!(world, halvorsen, quantity: "50", price: "12.40", date: ~D[2021-03-01])
    sell!(world, halvorsen, quantity: "50", price: "0", date: ~D[2025-12-01])

    for {locale, conn, title, sentence, loss, heading, about, rules} <- [
          {"en", conn, "No annualized return: no rate solves this trade's flows",
           "no annualized return, no rate solves this trade's flows", "-100.0%",
           "Closed trades (FIFO)", "About this section",
           [
             "Deliveries open no lot",
             "p. a. only from 365 days of holding and only where a rate solves the flows"
           ]},
          {"de", german(conn),
           "Keine annualisierte Rendite: kein Zinssatz löst die Zahlungen dieses Trades",
           "keine annualisierte Rendite, kein Zinssatz löst die Zahlungen dieses Trades",
           "-100,0%", "Abgeschlossene Trades (FIFO)", "Zu diesem Abschnitt",
           [
             "Einlieferungen eröffnen keinen Lot",
             "p. a. erst ab 365 Tagen Haltedauer und nur, wo ein Zinssatz die Zahlungen löst"
           ]}
        ] do
      view = trades(conn, halvorsen)

      assert [[_opened, _closed, _quantity, _buy, _sell, "1736", dash, _result, ^loss]] =
               closed(view)

      assert dash == "—" <> sentence, locale
      assert attribute(view, @closed <> " td.trade-pa--na", "title") == title, locale
      assert [[_dates, _held, _figure, ^loss, ^sentence]] = phone(view)

      section = @panel <> " > div.section-title"
      assert text(view, section <> " h3") == heading, locale
      info = section <> " details.metric-tooltip--section[data-role='section-info']"
      assert attribute(view, info <> " summary", "aria-label") == about, locale
      assert lines(view, info <> " p[role='tooltip']") == rules, locale
    end
  end

  # User story (#1365; #1310 and #1311):
  # As the operator whose sale closes a buy priced in a third currency and
  # another the rates cannot help either,
  # I want the note to name both buys, each with its remedy,
  # so that correcting the first booking is not the end of it.
  #
  # Acceptance criteria:
  # - The note clamps, its whole text there. It names the franc buy first,
  #   then the other as standing beside it, with the remedy that fits: the
  #   figures by hand for an allotment of zero amount, the booking's
  #   currency for a buy paid through a dollar account.
  # - It names no backfill, which would change nothing.
  test "a trade blocked for two reasons names both buys, each with its remedy", %{conn: conn} do
    for {name, account, buy, sale, beside, daneben} <- [
          {"a buy of zero amount", :euro, [price: "0"], %{currency_code: "USD", price: "120"},
           "Beside it, the buy of 2025-03-03 has an amount of zero and no figure in USD, the " <>
             "sale's currency, which the rate backfill does not complete. " <>
             "Remedy: enter the buy's figures in USD on the booking by hand.",
           "Daneben hat der Kauf vom 03.03.2025 einen Betrag von null und keinen Gegenwert in " <>
             "USD, der Währung des Verkaufs, den das Nachladen der Kurse nicht ergänzt. " <>
             "Abhilfe: die Beträge des Kaufs in USD von Hand auf der Buchung erfassen."},
          {"a buy paid in dollars", :dollar, [price: "100", currency: "USD"],
           %{currency_code: "EUR", price: "96"},
           "Beside it, the buy of 2025-03-03 was paid in another currency than the sale's " <>
             "(EUR), and none of its stored figures can be in EUR. " <>
             "Remedy: correct the stored booking's currency or amounts.",
           "Daneben wurde der Kauf vom 03.03.2025 in einer anderen Währung als der des " <>
             "Verkaufs (EUR) bezahlt, und keiner seiner gespeicherten Werte kann in EUR stehen. " <>
             "Abhilfe: Währung oder Beträge der gespeicherten Buchung korrigieren."}
        ] do
      euro = world!(name)
      paid_in = [name: "#{name} D", cash_name: "#{name} USD", cash_currency: "USD"]
      accounts = %{euro: euro, dollar: Map.merge(euro, add_depot(euro.portfolio, paid_in))}
      fund = create_security!(name: "Fund, #{name}", ticker: nil, currency: "USD")

      buy!(accounts[account], fund, [quantity: "5", date: ~D[2025-03-03]] ++ buy)

      # A buy in francs, neither the security's currency nor its account's,
      # as a database stored it before the ledger refused one (#1199).
      store_booking!(euro, fund, %{
        type: "buy",
        date: ~D[2025-04-01],
        quantity: Decimal.new("5"),
        price: Decimal.new("90"),
        fees: Decimal.new("5"),
        currency_code: "CHF",
        security_amount: Decimal.new("500"),
        settlement_amount: Decimal.new("400"),
        settlement_fx_rate: Decimal.new("0.888889"),
        gross_amount: Decimal.new("405")
      })

      settled = %{
        securities_account_id: euro.depot.id,
        cash_account_id: euro.cash.id,
        security_id: fund.id,
        date: ~D[2025-05-02],
        quantity: "10",
        security_amount: "1200",
        settlement_amount: "960",
        settlement_fx_rate: "0.8",
        gross_amount: "960"
      }

      book!(euro, "sell", Map.merge(settled, sale))

      note = "#detail-closed-trades-unavailable.data-note--clamped .data-note__text"
      reasons = conn |> trades(fund) |> text(note)

      assert reasons =~
               "1 trade not convertible: the buy of 2025-04-01 is priced in a currency that is " <>
                 "neither the security's nor its account's (CHF)",
             name

      assert String.ends_with?(reasons, beside), "#{name}: #{reasons}"
      refute reasons =~ "Backfill", name

      german_reasons = conn |> german() |> trades(fund) |> text(note)
      assert String.ends_with?(german_reasons, daneben), "#{name}: #{german_reasons}"
    end
  end

  # User story (ADR-0033, the open lots; #1060):
  # As a maintainer on the Trades tab,
  # I want each open lot to show its cost in the security's own currency, its
  # unrealised result at the latest quote and the price and currency return
  # that make up its total, in the page's language,
  # so that the lot view agrees with the holdings view by construction.
  #
  # Acceptance criteria:
  # - 10 bought at 80.00 EUR, 1,000.00 USD at 0.80, now at 110.00 USD and
  #   1 EUR = 1.00 USD: basis 100.00 (never the recorded 80.00), result
  #   +100.00 and 10 %, price return +100.00, currency return +200.00
  #   (1,000 × 1 − 800), total +300.00 EUR.
  # - The labelled ⓘ above the table names the two returns.
  test "an open lot reads its own-currency basis, its result and both returns", %{conn: conn} do
    world = world!("Lot World")
    security = create_security!(name: "Lot US Equity", ticker: "LUS", currency: "USD")

    book!(world, "buy", %{
      securities_account_id: world.depot.id,
      cash_account_id: world.cash.id,
      security_id: security.id,
      date: ~D[2026-01-15],
      quantity: "10",
      price: "80.00",
      currency_code: "EUR",
      security_amount: "1000.00",
      settlement_amount: "800.00",
      settlement_fx_rate: "0.80"
    })

    put_quote!(security, ~D[2026-07-22], "110.00")
    put_rate!("USD", ~D[2026-07-22], "1.00")

    for {conn, heading, returns, lot} <- [
          {conn, "Open positions (FIFO)", "Price & currency return",
           ["2026-01-15", "10.0000", "100.00", "110.00", "+100.00", "+10.0%"] ++
             ["+100.00", "+200.00", "+300.00 EUR"]},
          {german(conn), "Offene Positionen (FIFO)", "Kurs- & Währungsbeitrag",
           ["15.01.2026", "10,0000", "100,00", "110,00", "+100,00", "+10,0%"] ++
             ["+100,00", "+200,00", "+300,00 EUR"]}
        ] do
      view = trades(conn, security)
      assert text(view, @panel <> " > h3") == heading
      assert lots(view) == [lot]

      info = @panel <> " details.metric-tooltip--labelled[data-role='lot-decomposition-info']"
      assert text(view, info <> " summary") == "ⓘ " <> returns
    end
  end

  # User story (#1369; ADR-0010):
  # As a local portfolio maintainer reading the Trades tab of a security
  # without a quote,
  # I want its open lots priced at the last own trade price, the source and
  # its date beside the price, and every result column following,
  # so that the tab reads the figure the holdings and Wealth show instead of
  # "—".
  test "the open lots of a security without a quote count at its last trade price",
       %{conn: conn} do
    world = world!("Helios Tab")
    helios = create_security!(name: "Helios Example SE", ticker: "HLX")
    buy!(world, helios, quantity: "15", price: "18.00", date: ~D[2025-02-12])
    buy!(world, helios, quantity: "5", price: "19.20", date: ~D[2025-03-14])

    assert conn |> german() |> trades(helios) |> lots() == [
             ["12.02.2025", "15,0000", "18,00", "19,20 Handelspreis · 14.03.2025", "+18,00"] ++
               ["+6,7%", "+18,00", "0,00", "+18,00 EUR"],
             ["14.03.2025", "5,0000", "19,20", "19,20 Handelspreis · 14.03.2025", "0,00"] ++
               ["0,0%", "0,00", "0,00", "0,00 EUR"]
           ]
  end

  # Acceptance criteria (#1029, board N1, only delivered-in shares were
  # sold):
  # - The section shows its heading, the note and the basis line, no table.
  # - The empty sentence "record some buys and sells first" is dropped: there
  #   is no buy to record. A security with no trade at all keeps it.
  test "with only delivered-in shares sold the section is its note", %{conn: conn} do
    world = world!("Delivered World")
    birkenhain = create_security!(name: "Birkenhain Wasser AG", ticker: "BWA")
    deliver_untraded!(world, birkenhain, "40", date: ~D[2026-01-15])
    sell!(world, birkenhain, quantity: "40", price: "25", date: ~D[2026-03-09])
    untouched = create_security!(name: "Kestrel Robotik SE", ticker: "KRS")

    view = trades(conn, birkenhain)
    assert text(view, @panel <> " > div.section-title h3") == "Closed trades (FIFO)"

    assert unmatched(view) == {
             "1 sale has no matched buy for all or part of its quantity (shares from an " <>
               "inbound delivery, for example): that quantity is not included in any closed trade.",
             "The sale",
             [["2026-03-09", "40.0000 units"]]
           }

    shown = fn view ->
      for selector <-
            [@closed, "#detail-closed-trades-phone-rows", ".detail-tab-empty"] ++
              ["#detail-closed-trades-basis"],
          do: has_element?(view, @panel <> " " <> selector)
    end

    assert shown.(view) == [false, false, false, true]

    view = trades(conn, untouched)
    assert shown.(view) == [false, false, true, false]
    assert text(view, @panel <> " .detail-tab-empty") =~ "No matched trades yet"
  end

  # User story (the Sprint 19 U2 review; #1060 and #1089):
  # As a local portfolio maintainer reading a security's Trades tab, and as
  # one who cannot tell its green from its red,
  # I want a figure's sign and its colour decided on the figure as shown, and
  # a percent that does not exist shown as a dash,
  # so that "0.00" or "0.0%" never reads in the gain colour, and a lot with
  # no price reads as unknown rather than as zero.
  #
  # Acceptance criteria:
  # - An open lot and a closed trade whose results round to zero at the
  #   places they are shown at (a gain of 0.004 EUR, 0.004 %) read "0.00"
  #   and "0.0%" — and "0.0%" p. a. — with no sign; the cells and the phone
  #   figures are `is-flat`, never a gain or loss colour.
  # - An open lot with no price has no percent: its "%" cell reads "—" in
  #   no colour. (#1369: a bought security is priced at its last trade
  #   price, so the lot without one is a USD security bought in EUR with no
  #   stored rate: its trade price has no value in USD.)
  test "a figure that rounds to zero is unsigned, a missing percent a dash", %{conn: conn} do
    world = world!("Hairline Tab")
    hairline = create_security!(name: "Hairline Gain plc", ticker: "HLG")
    buy!(world, hairline, quantity: "1", price: "100", date: ~D[2024-01-02])
    sell!(world, hairline, quantity: "1", price: "100.004", date: ~D[2026-01-01])
    buy!(world, hairline, quantity: "1", price: "100", date: ~D[2026-02-02])
    put_quote!(hairline, ~D[2026-10-01], "100.004")

    view = trades(conn, hairline)

    assert lots(view) == [
             ["2026-02-02", "1.0000", "100.00", "100.00", "0.00", "0.0%"] ++
               ["0.00", "0.00", "0.00 EUR"]
           ]

    assert closed(view) == [
             ["2024-01-02", "2026-01-01", "1.0000", "100.00", "100.00", "730"] ++
               ["0.0%", "0.00 EUR", "0.0%"]
           ]

    # Five signed cells of the lot, three of the trade.
    assert view
           |> document()
           |> Floki.find(@panel <> " .detail-trades-table tbody tr")
           |> Enum.map(&signs/1) ==
             [List.duplicate("is-flat", 5), List.duplicate("is-flat", 3)]

    assert phone(view) == [
             ["2024-01-02 → 2026-01-01", "1.0000 unit · 730 days", "0.00 EUR"] ++
               ["0.0% · 0.0% p.\u00A0a."]
           ]

    assert classes(view, @phone <> " .phone-row__figure") -- ["phone-row__figure"] == ["is-flat"]

    assert view
           |> document()
           |> Floki.find(@phone <> " .phone-row__figure2 span")
           |> Floki.attribute("class") == ["is-flat", "is-flat"]

    unpriced = create_security!(name: "Kestrel Robotik SE", ticker: "KRS", currency: "USD")
    buy!(world, unpriced, quantity: "40", price: "52.10", date: ~D[2024-03-14])

    view = trades(conn, unpriced)
    assert [["2024-03-14", "40.0000", _basis, "—", "—", "—" | _returns]] = lots(view)
    assert view |> node!(@panel <> " .detail-trades-table tbody tr") |> signs() == []
  end

  # User story (#1074's trades half, the Sprint 19 U2 review):
  # As a local portfolio maintainer reading the English page,
  # I want the unit's plural decided on the quantity as it is shown,
  # so that a quantity that rounds to one at four places reads "1.0000
  # unit", never "1.0000 units".
  #
  # Acceptance criteria:
  # - A closed trade and an unmatched sell of 0.99996 units read "1.0000
  #   unit" in the phone row and in the note's list.
  test "a quantity that rounds to one unit reads unit", %{conn: conn} do
    world = world!("Round Tab")
    near = create_security!(name: "Nearshore Cables AG", ticker: "NSC")
    buy!(world, near, quantity: "0.99996", price: "80", date: ~D[2026-01-12])
    sell!(world, near, quantity: "0.99996", price: "86", date: ~D[2026-05-20])
    deliver_untraded!(world, near, "0.99996", date: ~D[2026-08-01])
    sell!(world, near, quantity: "0.99996", price: "90", date: ~D[2026-08-24])

    view = trades(conn, near)

    assert [[_dates, "1.0000 unit · 128 days" | _figures]] = phone(view)
    assert {_text, _summary, [["2026-08-24", "1.0000 unit"]]} = unmatched(view)
  end

  # User story (Sprint 20 β B3, board ux-design-2026-10-07/02-money-findings,
  # found while drawing 11; #1060's alignment carried to the Holdings tab):
  # As a local portfolio maintainer reading a security's Holdings tab,
  # I want its "%" column in the form the Trades tab uses, coloured by the
  # percent it shows,
  # so that "0,00 %" no longer wraps onto two lines in a narrow column, and a
  # percent that reads zero is not printed in the gain colour of the amount
  # beside it.
  #
  # Acceptance criteria:
  # - The "%" cell prints one decimal with the sign and the percent sign
  #   glued on ("+18,7%"), as the Trades tab's "%" columns do.
  # - Its colour is the percent's own as displayed: a gain of 4.00 EUR on
  #   100,000.00 is "+4.00" in the gain colour beside "0.0%", unsigned and
  #   `is-flat` (before: "+0.00 %" in the amount's gain colour).
  # - The tab's ⓘ on the two returns is the labelled one, as the Trades
  #   tab's.
  test "the Holdings tab's percent is the Trades tab's form, coloured by itself", %{conn: conn} do
    world = world!("Holdings Pct")
    kestrel = create_security!(name: "Kestrel Robotik SE", ticker: "KRS")
    buy!(world, kestrel, quantity: "40", price: "52.10", date: ~D[2024-03-14])
    put_quote!(kestrel, ~D[2026-10-01], "61.85")
    hairline = create_security!(name: "Hairline Gain plc", ticker: "HLG")
    buy!(world, hairline, quantity: "1000", price: "100", date: ~D[2024-01-02])
    put_quote!(hairline, ~D[2026-10-01], "100.004")

    for {conn, security, result, percent, sign} <- [
          {german(conn), kestrel, "+390,00", "+18,7%", "is-positive"},
          {conn, hairline, "+4.00", "0.0%", "is-flat"}
        ] do
      view = open(conn, "/securities/#{security.id}?tab=holdings")

      [row | _bucket_row] =
        view |> document() |> Floki.find("table.detail-holdings-table tbody tr")

      assert row |> texts("td") |> Enum.slice(4, 2) == [result, percent]

      assert ["num", sign] ==
               row
               |> Floki.find("td")
               |> Enum.at(5)
               |> Floki.attribute("class")
               |> hd()
               |> String.split()

      assert has_element?(
               view,
               "details.metric-tooltip--labelled[data-role='pnl-decomposition-info']"
             )
    end
  end

  # User story (#1059, Sprint 19 PR γ U2; board 04 rule ④):
  # As a local portfolio maintainer on a phone or a tablet,
  # I want the labelled ⓘ pill "Price & currency return" to show its whole
  # label,
  # so that its first ~50 px no longer fall off the left edge of the screen.
  #
  # Acceptance criteria:
  # - Under `pointer: coarse` the labelled pill keeps `width: auto; height:
  #   auto` with the coarse ⓘ's 1.75rem as its minimum height.
  # - The rule comes after the coarse ⓘ circle's rule, which it overrides at
  #   the same specificity.
  test "the labelled ⓘ pill keeps its width under a coarse pointer" do
    css = File.read!("priv/static/app.css")

    # The coarse block's circle rule, then — next in the same block, a
    # comment at most between them — the labelled pill's rule.
    [_rule, body] =
      Regex.run(
        ~r/@media \(pointer: coarse\) \{\s*\.metric-tooltip summary \{\s*width: 1\.75rem;[^}]*\}\s*(?:\/\*(?:[^*]|\*(?!\/))*\*\/\s*)?\.metric-tooltip--labelled summary \{([^}]*)\}/,
        css
      )

    assert body =~ ~r/width:\s*auto;/
    assert body =~ ~r/height:\s*auto;/
    assert body =~ ~r/min-height:\s*1\.75rem;/
  end

  # Acceptance criteria (board rules ① to ④, the CSS the pick adds):
  # - Sign colour and the muted dash inside this table (`.data-table tbody td
  #   { color }` outranks the bare classes): since #1010 the sign colour is
  #   the general `.data-table td.is-positive / .is-negative`, the dash keeps
  #   its table-scoped rule.
  # - The note's list has two columns at every width; the basis line keeps
  #   its distance from the list; the phone rows take the two-child track and
  #   the 560 px block hides the table's wrapper.
  # - `.detail-tab-warning` lost its last user and is gone.
  test "the stylesheet carries the pick's rules" do
    css = File.read!("priv/static/app.css")

    assert css =~ ~r/\n\.data-table td\.is-positive\s*\{[^}]*var\(--color-positive\)/
    assert css =~ ~r/\n\.data-table td\.is-negative\s*\{[^}]*var\(--color-danger\)/

    # #1142 (board 02 rule ②): the table's own dash rule became the general
    # one, which the open lots' and the Holdings tab's reason dashes share.
    assert css =~ ~r/\n\.data-table td\.trade-pa--na\s*\{[^}]*var\(--color-text-muted\)/
    refute css =~ "#detail-closed-trades-table td.trade-pa--na"

    assert css =~ ~r/#detail-closed-trades-note\s*\{[^}]*margin:\s*0 0 var\(--space-2\)/

    assert css =~
             ~r/#detail-closed-trades-note \.excluded-list\s*\{[^}]*grid-template-columns:\s*auto auto/

    assert css =~
             ~r/#detail-closed-trades-note \.excluded-list li > :first-child\s*\{[^}]*grid-column:\s*auto/

    assert css =~ ~r/#detail-closed-trades-basis\s*\{[^}]*margin-top:\s*var\(--space-2\)/
    assert css =~ ~r/#detail-closed-trades-phone-rows \.phone-row\s*\{[^}]*minmax\(0, 1fr\) auto/

    [phone_block] =
      Regex.run(~r/@media \(max-width: 560px\) \{\s*\/\* phone lists.*?\n\}/s, css)

    assert phone_block =~ "#detail-closed-trades-table-wrap"
    refute css =~ ".detail-tab-warning"
  end
end
