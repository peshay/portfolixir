defmodule PortfolixirWeb.SecurityPageExplanationsLiveTest do
  # Board `ux-design-2026-11-03-sprint23-i1` on the security page (I1,
  # variant R with Sprint 22's Q1 corrections): each tab's method sentences
  # sit in the ⓘ that ends the kept basis line on Chart, Quotes, Research and
  # Dates (reading 1; the Trades tab's is securities_trades_tab_test.exs),
  # and its basis stays on the page. The notes' clamp is
  # securities_dq_notes_test.exs. Every name and figure is invented.
  use PortfolixirWeb.ConnCase, async: true

  import PortfolixirWeb.PageHelpers, only: [lines: 2, node!: 2, open: 2, text: 1]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock
  alias Portfolixir.WorldFixtures

  # A line's own text, without the ⓘ that ends it.
  defp line(view, selector),
    do: view |> node!(selector) |> Floki.filter_out("details") |> text()

  # User story (I1, board ① ② on the Chart, Quotes, Research and Dates
  # tabs, reading 1):
  # As the operator reading one of a security's tabs,
  # I want what it lists on the page, once, and the rule behind the ⓘ that
  # ends that line,
  # so that the tab starts with its figures and entries.
  #
  # Acceptance criteria:
  # - Each tab's basis line, a `div` (a `<details>` is not phrasing
  #   content), reads its set or series alone and ends in a section ⓘ that
  #   holds its rules, one per line.
  test "each tab keeps its basis on the line and the rule in the line's ⓘ", %{conn: conn} do
    security =
      WorldFixtures.create_security!(
        name: "Harborline Freight Inc",
        ticker: "HBLF",
        currency: "USD"
      )

    WorldFixtures.put_quote!(security, Clock.today(), "33.00")

    for {tab, role, conn, line, rules} <- [
          {"chart", "metrics-basis", conn,
           "Over this security's own split-adjusted closes in USD, never converted.",
           [
             "A day without a stored close produces no return observation, so nothing is carried forward and differenced.",
             "Volatility is the population standard deviation of the window's daily returns, annualized by the square root of 252.",
             "Reported, not evaluated: no signal, rating or recommendation is derived here."
           ]},
          {"quotes", "quotes-basis", conn, "Price basis: as recorded.",
           [
             "The stored column keeps the unmodified values.",
             "Where a split adjusted a close, “stored” under it shows the unmodified value."
           ]},
          {"quotes", "quotes-basis", german(conn), "Kursbasis: wie erfasst.",
           [
             "Die Spalte Gespeichert zeigt die unveränderten Werte.",
             "Wo ein Split einen Kurs angepasst hat, zeigt „gespeichert“ darunter den unveränderten Wert."
           ]},
          {"research", "research-basis", conn, "Dated, sourced entries about this security.",
           [
             "Entries are never edited or removed; a wrong finding is withdrawn by a retraction that supersedes it, and both stay visible."
           ]},
          {"events", "events-basis", conn, "Dated calendar facts about this security.",
           [
             "An event books nothing: when a dividend is actually paid it is booked through the ledger as always and the event is marked confirmed."
           ]}
        ] do
      view = open(conn, "/securities/#{security.id}?tab=#{tab}")
      basis = "#detail-tab-panel-#{tab} div.detail-tab-hint[data-role='#{role}']"

      assert line(view, basis) == line, tab

      assert lines(view, basis <> " > details[data-role='section-info'] p[role='tooltip']") ==
               rules,
             tab
    end
  end
end
