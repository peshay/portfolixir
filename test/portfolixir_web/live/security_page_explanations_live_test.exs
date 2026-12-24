defmodule PortfolixirWeb.SecurityPageExplanationsLiveTest do
  # Board `ux-design-2026-11-03-sprint23-i1` on the security page (I1,
  # variant R with Sprint 22's Q1 corrections): each tab's method sentences
  # sit in the ⓘ that ends the kept basis line on Chart, Quotes, Research and
  # Dates (reading 1; the Trades tab's is securities_trades_tab_test.exs),
  # its basis stays on the page, and every note clamps with its remedy in
  # view. Also the lines of the polish list #1365 the board assigns to the
  # page. Every name, identifier, figure and date is invented.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.WorldFixtures

  # A line's own text, without the ⓘ that ends it.
  defp line(view, selector),
    do: view |> node!(selector) |> Floki.filter_out("details") |> text()

  # The board's Tamarisk: held, sold on a day whose quote is ten times its
  # price, so the Overview leads with the implausible-quote problem.
  defp implausible! do
    usd = WorldFixtures.base_world(name: "USD Depot", currency: "USD")

    tamarisk =
      WorldFixtures.create_security!(
        name: "Tamarisk Systems Inc.",
        ticker: "TMSK",
        currency: "USD"
      )

    WorldFixtures.buy!(usd, tamarisk,
      quantity: "50",
      price: "4.12",
      currency: "USD",
      date: ~D[2025-11-03]
    )

    WorldFixtures.sell!(usd, tamarisk,
      quantity: "10",
      price: "4.12",
      currency: "USD",
      date: ~D[2026-04-03]
    )

    WorldFixtures.put_quote!(tamarisk, ~D[2026-04-02], "41.20")
    WorldFixtures.put_quote!(tamarisk, Clock.today(), "41.80")
    tamarisk
  end

  # User story (I1, board `ux-design-2026-11-03-sprint23-i1` ⑤ ③ on the
  # security's Overview):
  # As the operator opening a security whose quotes contradict its bookings,
  # I want the problem cut to two lines with its two links below the cut,
  # so that the note leads the tab without hiding where the fix is made.
  #
  # Acceptance criteria:
  # - `implausible-quote-note` clamps (`data-note--clamped`), still the
  #   first child of the Overview panel; its text keeps the sentence through
  #   "then the booking:", with no link in it.
  # - „Quotes · Transactions“ sit in the note's actions, Quotes first.
  test "Overview: the implausible-quote problem clamps and its links sit in its actions",
       %{conn: conn} do
    tamarisk = implausible!()

    {:ok, view, _html} = live(conn, "/securities/#{tamarisk.id}")

    note = ~s(#detail-tab-panel-overview > [data-role="implausible-quote-note"])
    assert has_element?(view, note <> ".data-note--problem.data-note--clamped")

    assert text(view, note <> " .data-note__text") =~
             ~r/^Quote does not match the bookings: .* then the booking:$/

    refute has_element?(view, note <> " .data-note__text a")

    links =
      view
      |> element(note <> " .data-note__actions")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.attribute("a", "href")

    assert links == [
             "/securities/#{tamarisk.id}?tab=quotes",
             "/securities/#{tamarisk.id}?tab=transactions"
           ]
  end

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

  # User story (#1334 on the security page, assigned by the board):
  # As the operator opening an international bond,
  # I want its avatar to be its initial, not a flag that stands for no
  # country,
  # so that "XS" never reads as a country.
  #
  # Acceptance criteria:
  # - A bond whose ISIN starts "XS" shows the initial avatar ("L") in the
  #   detail pane and no flag; a German bond keeps its flag.
  test "an international bond's avatar is its initial, not a flag", %{conn: conn} do
    {:ok, larkspur} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Larkspur Supranational 2033",
        isin: "XSLARKSPUR33",
        currency_code: "EUR",
        asset_class: "bond"
      })

    {:ok, view, _html} = live(conn, "/securities/#{larkspur.id}")

    refute has_element?(view, "#security-detail-pane .security-logo--flag")
    assert text(view, "#security-detail-pane .security-logo--initial") == "L"

    {:ok, gravonia} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Gravonia Federal Bond",
        isin: "DEEXMPL20530",
        currency_code: "EUR",
        asset_class: "bond"
      })

    {:ok, view, _html} = live(conn, "/securities/#{gravonia.id}")
    assert has_element?(view, "#security-detail-pane .security-logo--flag")
  end
end
