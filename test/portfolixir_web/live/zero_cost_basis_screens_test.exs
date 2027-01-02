defmodule PortfolixirWeb.ZeroCostBasisScreensTest do
  # #1142 (Sprint 20 β B3, plan D-6; board ux-design-2026-10-07/02-money-findings,
  # before/after; found while drawing 9): a return on a cost basis of zero is
  # not a number. Every cell that printed "0,0%" for it is the existing muted
  # dash with #1089's reason anatomy (Sprint 19's pick J4): a `title` and a
  # visually hidden sentence. At 390 px the reason is on the row, in words.
  #
  # The data is invented, the board's: "Larkspur Rail AG", 12 bonus shares
  # booked as a buy at 0,00 on 03.03.2025, 25 bought at 38,50 on 11.11.2025,
  # 8 sold on 13.08.2026 at 41,25 (+330,00 EUR), latest close 41,80;
  # "Fennwick Labs AG", 15 shares delivered in at no price, latest close
  # 22,40 (336,00 EUR); "Kestrel Robotik SE", delivered in with no quote and
  # no own trade, so it has no price at all (a bought one is valued at its
  # trade price, ADR-0010; #1316).
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1, starter_path!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      put_quote!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      document: 1,
      entries: 2,
      node!: 2,
      open: 2,
      text: 1,
      text: 2,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Classifications

  @no_return {"No return: no cost basis", "no return, no cost basis"}
  @no_pa {"No annualized return: no cost basis", "no annualized return, no cost basis"}

  setup do
    Classifications.ensure_builtins()
    world = base_world(name: "Bonus World", cash_name: "Girokonto", depot_name: "Depot 1")
    deposit!(world, "5000", ~D[2025-01-02])

    larkspur = create_security!(name: "Larkspur Rail AG", ticker: "LKR")
    buy!(world, larkspur, quantity: "12", price: "0", date: ~D[2025-03-03])
    buy!(world, larkspur, quantity: "25", price: "38.50", date: ~D[2025-11-11])
    sell!(world, larkspur, quantity: "8", price: "41.25", date: ~D[2026-08-13])
    put_quote!(larkspur, ~D[2026-10-06], "41.80")

    fennwick = create_security!(name: "Fennwick Labs AG", ticker: "FWL")
    deliver_untraded!(world, fennwick, "15", date: ~D[2026-02-02])
    put_quote!(fennwick, ~D[2026-10-06], "22.40")

    kestrel = create_security!(name: "Kestrel Robotik SE", ticker: "KRS")
    deliver_untraded!(world, kestrel, "40", date: ~D[2025-03-14])

    %{world: world, larkspur: larkspur, fennwick: fennwick, kestrel: kestrel}
  end

  # The reason anatomy of #1089: a muted dash, aria-hidden, the reason in the
  # node's title and in a visually hidden sentence, and nothing beside it.
  defp assert_reason_dash(source, selector, {title, sentence}) do
    node = node!(source, selector)
    classes = classes(source, selector)

    assert "trade-pa--na" in classes, selector
    refute Enum.any?(classes, &(&1 in ~w(is-positive is-negative is-flat))), selector
    assert attribute(source, selector, "title") == title, selector
    assert text(node) == "— " <> sentence, selector
    assert text(node, "[aria-hidden='true']") == "—", selector
    assert text(node, ".visually-hidden") == sentence, selector
  end

  # What is missing for want of a price is the bare dash: it names no reason.
  defp assert_plain_dash(source, selector) do
    assert text(source, selector) == "—", selector
    assert attribute(source, selector, "title") == nil, selector
    refute "trade-pa--na" in classes(source, selector), selector
  end

  # User story (#1142, the section „Trades“; board 02 "Nachher"):
  # As a local portfolio maintainer reading the closed trades on a dashboard,
  # I want a trade on no cost to show the dash with its reason where "0.0%"
  # stood, and its p. a. dash to name that reason first,
  # so that +330.00 EUR on free shares is not read as a flat trade.
  #
  # Acceptance criteria:
  # - The gain keeps "+330.00"; its percent is the muted dash, title "No
  #   return: no cost basis", hidden "no return, no cost basis".
  # - The p. a. cell's dash takes "No annualized return: no cost basis".
  # - German: "Keine Rendite: keine Kostenbasis", "Keine annualisierte
  #   Rendite: keine Kostenbasis".
  test "the section „Trades“ shows the reason dash for a trade on no cost", %{conn: conn} do
    dashboard = dashboard!("Trades", stacked([{"realized_gains", "row"}]))
    section = "#dashboard-realized-gains"
    dash = fn label -> section <> " td[data-label='#{label}'] .matrix-zero" end

    view = open(conn, "/dashboards/#{dashboard.id}")

    assert [{_name, %{"Gain EUR" => "+330.00"} = figures}] = entries(view, section)
    assert figures["Gain %"] == "– no return, no cost basis"
    assert figures["p. a. %"] == "– no annualized return, no cost basis"
    assert attribute(view, dash.("Gain %"), "title") == elem(@no_return, 0)
    assert attribute(view, dash.("p. a. %"), "title") == elem(@no_pa, 0)

    view = open(german(conn), "/dashboards/#{dashboard.id}")
    assert attribute(view, dash.("Gewinn %"), "title") == "Keine Rendite: keine Kostenbasis"

    assert attribute(view, dash.("p. a. %"), "title") ==
             "Keine annualisierte Rendite: keine Kostenbasis"
  end

  # Where a row has no cell for the reason, it says it in words.
  defp assert_words(source, selector) do
    assert text(source, selector) == "— no cost basis", selector
    assert text(source, selector <> " [data-role='return-absent'] [aria-hidden='true']") == "—"
  end

  # User story (#1142, the security's Trades tab; board 02 "Nachher"):
  # As a local portfolio maintainer on Larkspur's Trades tab,
  # I want the open lot of the free shares and the closed trade on no cost
  # to show the dash with its reason,
  # so that neither reads "0.0%" beside a gain.
  #
  # Acceptance criteria:
  # - The open lot bought at 0.00 has the reason dash in its "%" cell; the
  #   lot bought at 38.50 keeps "+8.6%".
  # - The closed trade's "%" cell is the reason dash, its p. a. dash names
  #   no cost basis, and its phone row reads "— no cost basis".
  test "the Trades tab shows the reason dash on the lot and the trade on no cost", %{
    conn: conn,
    larkspur: larkspur
  } do
    view = open(conn, "/securities/#{larkspur.id}?tab=trades")

    [lots_table | _closed] =
      view |> document() |> Floki.find("#detail-tab-panel-trades table.detail-trades-table")

    assert [free, bought] = Floki.find(lots_table, "tbody tr")
    assert text(free, "td:nth-child(1)") == "2025-03-03"
    assert_reason_dash(free, "td:nth-child(6)", @no_return)
    assert text(bought, "td:nth-child(6)") == "+8.6%"

    closed = node!(view, "#detail-closed-trades-table tbody tr")
    assert_reason_dash(closed, "td:nth-child(9)", @no_return)
    assert_reason_dash(closed, "td:nth-child(7)", @no_pa)

    phone = node!(view, "#detail-closed-trades-phone-rows li.phone-row")
    assert_words(phone, ".phone-row__figure2")
    assert text(phone, "[data-role='pa-absent']") == "no return, no cost basis"
  end

  # User story (#1142, the unrealized side, the issue's own example; board 02
  # "Nachher"):
  # As a local portfolio maintainer holding shares delivered in at no cost,
  # I want the Holdings tab's "%", in the row and in the total, and "P&L %" on a
  # dashboard to show the dash with its reason, in the dash's colour,
  # so that 336.00 on no cost is not printed as "0.00 %" in the gain colour.
  #
  # Acceptance criteria:
  # - Fennwick's Holdings tab "%" cell is the reason dash, not the gain
  #   colour of the amount beside it, and so is the total's; the Overview's
  #   tile prints the amount and no percent.
  # - The "P&L %" cell of the positions for Fennwick is the reason dash.
  # - A holding with no price keeps the plain dash on both pages, with no
  #   reason: its percentage is missing for want of a price, not of a cost.
  test "the Holdings tab and the positions' P&L % show the reason dash on no cost", %{
    conn: conn,
    fennwick: fennwick,
    kestrel: kestrel
  } do
    row = "table.detail-holdings-table > tbody > tr:not([id])"

    view = open(conn, "/securities/#{fennwick.id}?tab=holdings")
    assert text(view, row <> " > td:nth-child(5)") == "+336.00"
    assert_reason_dash(view, row <> " > td:nth-child(6)", @no_return)
    assert text(view, "[data-role='holdings-total-pnl']") == "+336.00"
    assert_reason_dash(view, "[data-role='holdings-total-pct']", @no_return)

    tile = conn |> open("/securities/#{fennwick.id}") |> text("[data-role='overview-unrealised']")
    assert tile =~ "+336.00"
    refute tile =~ "%"

    unpriced = open(conn, "/securities/#{kestrel.id}?tab=holdings")
    assert_plain_dash(unpriced, row <> " > td:nth-child(6)")

    board = open(conn, starter_path!("holdings"))

    render_change(board, "set_holdings_columns", %{
      "columns" => ["security", "unrealized_pnl_pct"]
    })

    held =
      for row <- board |> document() |> Floki.find("table.holdings-positions-table tbody tr"),
          into: %{},
          do: {text(row, "td:nth-child(1)"), row}

    assert_reason_dash(held[fennwick.name], "td:nth-child(2)", @no_return)
    assert_plain_dash(held[kestrel.name], "td:nth-child(2)")
  end

  # User story (#1142; board 02, found while drawing 9):
  # As a local portfolio maintainer reading the Overview's closed trades,
  # I want a trade on no cost to say "no cost basis" and have a dash where
  # "0.0%" stood,
  # so that the card says what the facet and the tab say.
  #
  # Acceptance criteria:
  # - The line under the name ends in "no cost basis", and both percent columns
  #   are a dash with their reason; German "keine Kostenbasis".
  test "the Overview card names a trade on no cost in words", %{conn: conn} do
    line = "a[data-role='closed-trade'] .attention-item__sub"
    percent = "a[data-role='closed-trade'] [data-label$='%']"

    view = open(conn, "/")
    assert String.ends_with?(text(view, line), " no cost basis")

    assert texts(view, percent) == [
             "Gain % – no return, no cost basis",
             "p. a. % – no annualized return, no cost basis"
           ]

    assert conn
           |> german()
           |> open("/")
           |> text(line)
           |> String.ends_with?(" keine Kostenbasis")
  end
end
