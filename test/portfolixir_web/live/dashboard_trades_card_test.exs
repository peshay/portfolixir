defmodule PortfolixirWeb.DashboardTradesCardTest do
  # „Verkaufsrückblick“, alone on the dashboard `/` opens: what it draws of
  # the newest closed trades, what it says of a sale it leaves out, and what
  # it reads. Which trades those are, in which order and at which rate, is
  # test/portfolixir/portfolios/realized_gains_test.exs; the sales no
  # rate can convert are unconvertible_trade_live_test.exs, a trade on no cost
  # zero_cost_basis_screens_test.exs, the widget's footer at each size
  # dashboard_anatomy_kinds_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.DatabaseProbe, only: [capture_all_queries: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      put_rate!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      document: 1,
      lines: 2,
      minus: 1,
      open: 2,
      settle: 1,
      text: 1,
      text: 2,
      text: 3,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias PortfolixirWeb.Format

  @card "#dashboard-trades"
  @head "#dashboard-trades .widget__head h2"
  @trade "#dashboard-trades [data-role='closed-trade']"
  @names "#dashboard-trades [data-role='sale-review-head'] > span"
  @basis "#dashboard-trades [data-role='trades-card-basis']"

  setup do
    dashboard!("Sales", stacked([{"sale_review", "L"}]))
    :ok
  end

  # A security bought and sold again, ten of it.
  defp trade!(world, name, {bought, buy_price}, {sold, sell_price}) do
    security = create_security!(name: name, ticker: nil)
    buy!(world, security, quantity: "10", price: buy_price, date: bought)
    sell!(world, security, quantity: "10", price: sell_price, date: sold)
  end

  # Six closed trades: two held for two years, four short ones, of which the
  # oldest close is the one the widget leaves out.
  defp six_trades! do
    world = base_world()
    deposit!(world, "100000", ~D[2023-01-02])
    trade!(world, "Oldest Close Co", {~D[2023-02-01], "10"}, {~D[2023-03-01], "11"})
    trade!(world, "Slowfade Materials", {~D[2023-06-01], "100"}, {~D[2025-05-31], "64"})
    trade!(world, "Longhold Industries", {~D[2024-01-02], "100"}, {~D[2026-01-01], "144"})
    trade!(world, "Quickturn Retail", {~D[2026-02-01], "50"}, {~D[2026-03-03], "45"})
    trade!(world, "Second Short Co", {~D[2026-03-01], "10"}, {~D[2026-04-01], "12"})
    trade!(world, "Flatline Co", {~D[2026-04-01], "10"}, {~D[2026-05-01], "10"})
    world
  end

  # User story (#984, board G1 pick A; #1171; #1351 I1; #1030):
  # As the operator landing on the Overview,
  # I want the five trades closed last, each with its result and its return,
  # in my language,
  # so that „was the trade worth it“ is answered where I look, with the
  # figures the agent reads.
  #
  # Acceptance criteria:
  # - Newest close first, each linked to its security's trades: the name, the
  #   day it was sold and the days held; then in columns the signed gain in the
  #   base currency and in percent and the return per year, a dash that says why
  #   below 365 days. Units and „p. a.“ stand in the head alone. Each figure
  #   wears its sign's colour; the gain is without cents, its tooltip has them.
  # - The rows and their figures are those of GET /api/v1/realized_gains.
  # - The ⓘ names both limits of „p. a.“, then what the list is.
  test "the five newest closed trades, as the route answers them", %{conn: conn} do
    six_trades!()

    english = open(conn, "/")
    assert text(english, @head) == "Sale review"
    assert texts(english, @names) == ["Security", "Gain EUR", "Gain %", "p. a. %"]

    short = "– not annualized, under one year of holding"

    assert texts(english, @trade) == [
             "Flatline Co sold 2026-05-01 · 30 days Gain EUR 0 0.00 Gain % 0.0 p. a. % #{short}",
             "Second Short Co sold 2026-04-01 · 31 days Gain EUR +20 +20.00 Gain % +20.0 " <>
               "p. a. % #{short}",
             "Quickturn Retail sold 2026-03-03 · 30 days " <>
               minus("Gain EUR -50 -50.00 Gain % -10.0 p. a. % ") <> short,
             "Longhold Industries sold 2026-01-01 · 730 days Gain EUR +440 +440.00 " <>
               "Gain % +44.0 p. a. % +20.0",
             "Slowfade Materials sold 2025-05-31 · 730 days " <>
               minus("Gain EUR -360 -360.00 Gain % -36.0 p. a. % -20.0")
           ]

    signs =
      for row <- english |> document() |> Floki.find(@trade),
          do:
            row
            |> Floki.find("[class*='is-positive'], [class*='is-negative']")
            |> Floki.attribute("class")
            |> Enum.map(&(&1 |> String.split() |> List.last()))

    assert signs == [
             [],
             ["is-positive", "is-positive"],
             ["is-negative", "is-negative"],
             ["is-positive", "is-positive", "is-positive"],
             ["is-negative", "is-negative", "is-negative"]
           ]

    report = api_data("/api/v1/realized_gains")
    assert report["base_currency"] == "EUR"

    assert drawn(english) ==
             for(
               trade <- Enum.take(report["trades"], 5),
               do:
                 {"/securities/#{trade["security_id"]}?tab=trades",
                  Format.signed_decimal(Decimal.new(trade["realized_base"]), 2),
                  signed_percent(trade["realized_pnl_pct"]),
                  if(trade["annualized_return"],
                    do: signed_percent(trade["annualized_return"]),
                    else: short
                  )}
             )

    tip = @card <> " .widget__head [data-role='section-info'] p[role='tooltip']"

    assert lines(english, tip) == [
             "p. a. only from 365 days of holding and only where a rate solves the flows",
             "The 5 most recently closed · result in EUR · FIFO across every depot, " <>
               "whatever the view"
           ]

    de_view = conn |> german() |> open("/")
    assert text(de_view, @head) == "Verkaufsrückblick"
    assert texts(de_view, @names) == ["Wertpapier", "Gewinn EUR", "Gewinn %", "p. a. %"]

    assert de_view |> texts(@trade) |> List.last() ==
             minus(
               "Slowfade Materials verkauft 31.05.2025 · 730 Tage Gewinn EUR -360 -360,00 " <>
                 "Gewinn % -36,0 p. a. % -20,0"
             )

    assert lines(de_view, tip) == [
             "p. a. erst ab 365 Tagen Haltedauer und nur, wo ein Zinssatz die Zahlungen löst",
             "Die 5 zuletzt abgeschlossenen · Ergebnis in EUR · FIFO über alle Depots, " <>
               "unabhängig von der Ansicht"
           ]
  end

  # Each row's link, exact gain, gain in percent and return per year.
  defp drawn(view) do
    for row <- view |> document() |> Floki.find(@trade) do
      figure = fn label ->
        row
        |> Floki.find("[data-label='#{label}']")
        |> Floki.filter_out(".visually-hidden")
        |> text()
      end

      annual = text(row, "[data-label='p. a. %']")

      {attribute(row, "a", "href"), text(row, ".whole-amount__exact"), figure.("Gain %"),
       String.replace_prefix(annual, "p. a. % ", "")}
    end
  end

  defp signed_percent(fraction), do: fraction |> Decimal.new() |> Format.signed_percent()

  # User story (UX-DR20; Sprint 31 D4, a widget is always drawn):
  # As the operator who has closed no trade yet,
  # I want the widget to say so, from the first paint on where nothing was
  # sold,
  # so that no placeholder stands for a list that cannot come.
  #
  # Acceptance criteria:
  # - With no sale booked the quiet line stands before the read lands and
  #   after it.
  # - A sale of shares that were delivered in closes no trade: under its
  #   title the widget waits on a busy placeholder, then says the same.
  test "without a closed trade a quiet line stands in the list's place", %{conn: conn} do
    world = base_world()
    held = create_security!(name: "Held Co", ticker: nil)
    deposit!(world, "1000", ~D[2026-01-02])
    buy!(world, held, quantity: "1", price: "100", date: ~D[2026-01-05])

    empty = @card <> " [data-role='trades-card-empty']"
    {:ok, view, first_paint} = live(conn, "/")
    assert text(first_paint, empty) == "No closed sales booked yet."
    assert text(settle(view), empty) == "No closed sales booked yet."
    refute has_element?(view, @trade)

    delivered = create_security!(name: "Delivered Co", ticker: nil)
    deliver_untraded!(world, delivered, "5", date: ~D[2026-01-10])
    sell!(world, delivered, quantity: "5", price: "20", date: ~D[2026-02-02])

    {:ok, view, first_paint} = live(conn, "/")
    assert texts(first_paint, empty) == []
    assert text(first_paint, @head) == "Sale review"
    assert attribute(first_paint, @card <> " .section-skeleton", "aria-busy") == "true"
    assert text(settle(view), empty) == "No closed sales booked yet."
    refute has_element?(view, @trade)
  end

  # User story (#984, UX-DR25; #1320):
  # As the operator whose sale in another currency has no rate on its day,
  # I want the widget to name it and say where the rate is loaded, two of one
  # name told apart,
  # so that no sale is missing without a word, or named for another.
  #
  # Acceptance criteria:
  # - One sale left out and one trade listed: note and ⓘ speak of one; a rate
  #   of a later day does not convert it.
  # - Two more sales, of securities with one name: the note counts three and
  #   names each once, the two each with its ISIN, by id.
  test "a sale without a rate is left out and named, twins apart", %{conn: conn} do
    world = base_world()

    pounds =
      Map.merge(
        world,
        add_depot(world.portfolio, currency: "GBP", cash_name: "GBP Cash", depot_name: "GBP")
      )

    in_pounds! = fn attrs ->
      security = create_security!([ticker: nil, currency: "GBP"] ++ attrs)
      buy!(pounds, security, quantity: "2", price: "10", date: ~D[2026-01-09], currency: "GBP")
      sell!(pounds, security, quantity: "2", price: "30", date: ~D[2026-02-20], currency: "GBP")
    end

    trade!(world, "Euro Co", {~D[2026-01-05], "100"}, {~D[2026-02-05], "110"})
    in_pounds!.(name: "Pound Co")
    put_rate!("GBP", ~D[2026-02-24], "0.85")

    note = @card <> " [data-role='trades-card-excluded'] .data-note__text"
    view = open(conn, "/")

    assert text(view, note, sep: "") ==
             "1 sale with no stored rate on its close date is left out of the trades: " <>
               "Pound Co. Historical rates are fetched under Accounts & depots → “Exchange " <>
               "rates”."

    assert text(view, @basis) ==
             "The most recently closed · result in EUR · FIFO across every depot, " <>
               "whatever the view"

    assert ["Euro Co sold " <> _rest] = texts(view, @trade)

    de_view = conn |> german() |> open("/")

    assert text(de_view, note, sep: "") ==
             "1 Verkauf ohne gespeicherten Wechselkurs an seinem Schlussdatum fehlt bei den " <>
               "Trades: Pound Co. Historische Wechselkurse werden unter Konten & Depots → " <>
               "„Wechselkurse“ nachgeladen."

    assert text(de_view, @basis) ==
             "Der zuletzt abgeschlossene · Ergebnis in EUR · FIFO über alle Depots, " <>
               "unabhängig von der Ansicht"

    for isin <- ~w(GB0000000102 GB0000000101),
        do: in_pounds!.(name: "Twin Pound plc", isin: isin)

    assert conn |> open("/") |> text(note, sep: "") ==
             "3 sales with no stored rate on their close dates are left out of the trades: " <>
               "Pound Co, Twin Pound plc · ISIN GB0000000102, Twin Pound plc · ISIN " <>
               "GB0000000101. Historical rates are fetched under Accounts & depots → “Exchange " <>
               "rates”."
  end

  # User story (#1030):
  # As the operator whose Overview is the landing page,
  # I want the widget to read only what it shows,
  # so that it does not cost more with every security I ever sold.
  #
  # Acceptance criteria:
  # - With six more securities sold the page asks for bookings as often as
  #   before. (Its closes are not counted: the page's total reads those of
  #   every security ever held, whatever the dashboard shows.)
  test "the bookings are read as often however many securities were sold", %{conn: conn} do
    world = six_trades!()

    reads = fn ->
      {_view, queries} = capture_all_queries(fn -> open(conn, "/") end)
      Enum.count(queries, &(&1.query =~ ~s(FROM "transactions")))
    end

    before = reads.()
    assert before > 0

    for n <- 1..6,
        do: trade!(world, "Extra Co #{n}", {~D[2024-06-03], "100"}, {~D[2025-12-01], "105"})

    assert reads.() == before
  end
end
