defmodule PortfolixirWeb.IncomeLiveTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Ledger
  alias Portfolixir.WorldFixtures

  defp dividend!(world, security, opts) do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        security_id: WorldFixtures.security_id_for(security),
        type: "dividend",
        date: Keyword.fetch!(opts, :date),
        gross_amount: Keyword.fetch!(opts, :net),
        taxes: Keyword.get(opts, :tax, "0"),
        currency_code: "EUR"
      })

    tx
  end

  defp interest!(world, opts) do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        type: "interest",
        date: Keyword.fetch!(opts, :date),
        gross_amount: Keyword.fetch!(opts, :amount),
        currency_code: "EUR"
      })

    tx
  end

  # User story:
  # As a local portfolio maintainer,
  # I want an income page showing the dividends and interest already booked,
  # by year and per position, with a year drilldown into the single payments,
  # so that the retrospective income view works in the app, not only over the
  # API.
  #
  # Acceptance criteria:
  # - The page renders an annual year x month matrix split into dividends and
  #   interest with a totals column, and a per-position table.
  # - Clicking a year shows the per-transaction detail for that year.
  # - Money is formatted for the locale (en: 1,100.00).

  test "renders the annual matrix and per-position table, with a year drilldown", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Mein Depot", currency: "EUR")
    security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

    dividend!(world, security, date: ~D[2025-03-15], net: "1080", tax: "20")
    interest!(world, date: ~D[2025-06-30], amount: "15")

    {:ok, view, html} = live(conn, "/cashflow")

    # Annual matrix with the dividends series and totals column.
    assert html =~ "income-annual"
    assert html =~ "2025"
    # Gross dividends 1080 + 20 = 1100, formatted for the en locale.
    assert html =~ "1,100.00"

    # Per-position table.
    assert html =~ "income-positions"
    assert html =~ "Payer Inc"

    # Drilling into the year reveals the per-transaction detail.
    detail_html =
      view
      |> element(".link-button[phx-value-year='2025']")
      |> render_click()

    assert detail_html =~ "income-detail"
    assert detail_html =~ "Payer Inc"

    # Closing the drilldown hides the detail section again.
    closed_html =
      view
      |> element("[phx-click='clear_year']")
      |> render_click()

    refute closed_html =~ "income-detail"
  end

  # User story:
  # As a German-locale portfolio maintainer,
  # I want the income page's currency-conversion note to be translated,
  # so that the page is fully German and does not leak an English sentence
  # built by the domain layer.
  #
  # Acceptance criteria:
  # - With ?locale=de the conversion note renders in German.
  # - The raw English domain note is not shown in the German UI.
  # User story:
  # As a maintainer scanning the income surface,
  # I want the EUR-hub conversion explanation behind an on-demand ⓘ tooltip,
  # so that the sightline keeps a terse basis line and the methodology stays
  # reachable without permanent prose (UX-DR11, Sprint 5 Lane D).
  #
  # Acceptance criteria:
  # - The full conversion sentence renders inside a role="tooltip" body
  #   behind an ⓘ summary, not as free-standing prose.
  # - A terse visible line still names the display currency.
  test "the EUR-hub conversion note is an on-demand tooltip", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Mein Depot", currency: "EUR")
    security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")
    dividend!(world, security, date: ~D[2025-03-15], net: "100", tax: "0")

    {:ok, view, _html} = live(conn, "/cashflow")

    note = view |> element(~s([data-role="facet-basis"])) |> render()
    assert note =~ "ⓘ"
    assert note =~ ~s(role="tooltip")
    assert note =~ "Original currency retained"
  end

  test "translates the conversion note for the German locale", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Mein Depot", currency: "EUR")
    security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")
    dividend!(world, security, date: ~D[2025-03-15], net: "100", tax: "0")

    {:ok, _view, html} = live(conn, "/cashflow?locale=de")

    assert html =~ "Originalwährung beibehalten"
    refute html =~ "Original currency retained"
  end

  # User story (Steve UAT, reconsolidation):
  # As a German-locale maintainer reading the annual matrix,
  # I want the month column headers in my language,
  # so that the German UI does not leak English month abbreviations
  # (Mär/Mai/Okt/Dez, not Mar/May/Oct/Dec).
  test "localizes the month column headers", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Mein Depot", currency: "EUR")
    security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")
    dividend!(world, security, date: ~D[2025-03-15], net: "100", tax: "0")

    {:ok, _view, german} = live(conn, "/cashflow?locale=de")

    assert german =~ "Mär"
    assert german =~ "Okt"
    assert german =~ "Dez"
    refute german =~ ">Oct<"
    refute german =~ ">Dec<"

    {:ok, _view, english} = live(conn, "/cashflow?locale=en")
    assert english =~ "Oct"
    assert english =~ "Dec"
  end

  test "shows an empty state when the portfolio has no income yet", %{conn: conn} do
    WorldFixtures.base_world(name: "Empty Depot", currency: "EUR")

    {:ok, _view, html} = live(conn, "/cashflow")

    assert html =~ "income-annual"
    assert html =~ "No dividends or interest booked yet."
  end

  test "points to creating a depot and cash account when no accounts exist", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/cashflow")

    assert html =~ "/portfolios"
    assert html =~ "Create a depot and cash account"
    refute html =~ "Create one portfolio"
  end

  # User story (Steve UAT #415):
  # As a maintainer reading the income report,
  # I want a visual overview of income per year and the top contributors,
  # so that I can see at a glance what I earn and whether it is growing,
  # instead of only reading a wall of matrix rows.
  #
  # Acceptance criteria:
  # - A server-rendered SVG bar chart shows total income per year (role="img"
  #   + aria-label), one labelled bar per year.
  # - A top-contributors view lists the highest-earning positions first.
  # - The annual matrix stays as the backing data (chart-as-table, UX-DR10).
  test "renders a per-year income chart and a top-contributors view (#415)", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Mein Depot", currency: "EUR")
    big = WorldFixtures.create_security!(name: "Big Payer", ticker: "BIG")
    small = WorldFixtures.create_security!(name: "Small Payer", ticker: "SML")

    dividend!(world, big, date: ~D[2024-05-15], net: "800", tax: "0")
    dividend!(world, big, date: ~D[2025-05-15], net: "1000", tax: "0")
    dividend!(world, small, date: ~D[2025-05-15], net: "100", tax: "0")

    {:ok, view, _html} = live(conn, "/cashflow")

    # Server-rendered, accessible SVG chart with one bar per year.
    assert has_element?(view, "#income-chart svg[role='img'][aria-label]")
    assert has_element?(view, "#income-chart [data-year='2024']")
    assert has_element?(view, "#income-chart [data-year='2025']")

    # Top contributors lead with the biggest earner (Big Payer: 1800 > 100).
    assert has_element?(view, "#income-top-contributors li:first-child", "Big Payer")

    # The annual matrix is still present as the backing data (UX-DR10).
    assert has_element?(view, "#income-annual table")
  end

  # User story (#560, mobile defect):
  # As a maintainer reading the income chart on a phone,
  # I want every year bar and its label reachable on a 375px viewport,
  # so that the chart is usable on mobile instead of being cut off to the
  # right with no way to scroll to the missing bars.
  #
  # Acceptance criteria:
  # - The chart content (SVG + labels) sits inside a track wrapped by a
  #   scrollable container (own overflow-x scroller, UX-DR15).
  # - The track never compresses below its labels' intrinsic width, so on a
  #   narrow viewport the container scrolls instead of clipping.
  # - Desktop is unaffected: the track still spans the full width when the
  #   container is wide enough.
  test "income charts scroll horizontally on narrow viewports (#560)", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Mein Depot", currency: "EUR")
    sec = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

    dividend!(world, sec, date: ~D[2024-05-15], net: "800", tax: "0")
    dividend!(world, sec, date: ~D[2025-03-15], net: "100", tax: "0")

    {:ok, view, _html} = live(conn, "/cashflow")

    # Annual chart: SVG and labels share one scrollable track.
    assert has_element?(view, "#income-chart .income-chart-track svg.income-bars")
    assert has_element?(view, "#income-chart .income-chart-track .income-bar-labels")

    # The month drilldown chart takes the same treatment.
    view |> element("#income-chart button[data-year='2025']") |> render_click()
    assert has_element?(view, "#income-month-chart .income-chart-track svg.income-bars")

    # The scroller/track pair is backed by CSS: the container scrolls,
    # the track keeps its intrinsic minimum width and full-width default.
    app_css = File.read!("priv/static/app.css")
    assert app_css =~ ~r/\.income-chart\s*\{[^}]*overflow-x:\s*auto/s
    assert app_css =~ ~r/\.income-chart-track\s*\{[^}]*min-width:\s*max-content/s

    # UX-DR15's affordance clause: the scrolled block sits in a bordered,
    # radiused container so its edge reads as an edge, not as a cut
    # (review finding; mirrors .data-table-wrapper).
    assert app_css =~ ~r/\.income-chart\s*\{[^}]*border:\s*1px solid var\(--color-border\)/s
    assert app_css =~ ~r/\.income-chart\s*\{[^}]*border-radius:\s*var\(--radius-md\)/s
  end

  # User story (Steve UAT #415 follow-up):
  # As a maintainer who spots a strong year in the overview chart,
  # I want to click that year's bar to drill into a per-month breakdown,
  # so that I can see when within the year the income landed without hunting
  # through the matrix.
  #
  # Acceptance criteria:
  # - Each year bar is a drill control (button) carrying its year.
  # - Clicking it opens that year's detail with a per-month SVG breakdown
  #   (role="img" + aria-label), the payments table staying as backing data.
  test "drilling a year bar opens its per-month breakdown (#415 follow-up)", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Mein Depot", currency: "EUR")
    sec = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

    dividend!(world, sec, date: ~D[2025-03-15], net: "100", tax: "0")
    dividend!(world, sec, date: ~D[2025-09-20], net: "200", tax: "0")

    {:ok, view, _html} = live(conn, "/cashflow")

    # The year bar is a drill button.
    assert has_element?(view, "#income-chart button[data-year='2025']")
    refute has_element?(view, "#income-detail")

    # Clicking it opens the year detail with a per-month breakdown chart.
    view |> element("#income-chart button[data-year='2025']") |> render_click()

    assert has_element?(view, "#income-detail")
    assert has_element?(view, "#income-month-chart svg[role='img'][aria-label]")
    # Twelve month slots, including the two paid months.
    assert has_element?(view, "#income-month-chart .income-month-bar[data-month='3']")
    assert has_element?(view, "#income-month-chart .income-month-bar[data-month='9']")
  end

  # User story (Sprint 40 P3, #1603; R-048, the parity pin):
  # As the owner who does not read code,
  # I want each month's bar total in a drilled year held against the income
  # read the agent gets for the same portfolio,
  # so that the bar the operator hovers and the API's month cannot drift
  # apart unnoticed.
  #
  # Acceptance criteria (the registry row `income_live.ex month_bars/2` in
  # page_figures_have_a_twin_test.exs):
  # - Period: the calendar months of 2025, the drilled year.
  # - Each of the twelve bars' totals (its tooltip) equals the read's
  #   `annual[2025].months[m]` dividends + interest, a month the read does
  #   not list reading 0.00; March holds a dividend with tax withheld and an
  #   interest booking, so both terms count.
  test "a drilled month's bar total is the income read's dividends plus interest",
       %{conn: conn} do
    world = WorldFixtures.base_world(name: "Month Pin", currency: "EUR")
    sec = WorldFixtures.create_security!(name: "Linden Payer AG", ticker: "LPA")

    dividend!(world, sec, date: ~D[2025-03-14], net: "73.62", tax: "26.38")
    interest!(world, date: ~D[2025-03-31], amount: "4.17")
    dividend!(world, sec, date: ~D[2025-09-19], net: "120.05", tax: "0")
    interest!(world, date: ~D[2025-12-31], amount: "0.83")

    {:ok, view, _html} = live(conn, "/cashflow")
    view |> element("#income-chart button[data-year='2025']") |> render_click()

    doc = view |> render() |> Floki.parse_document!()

    page =
      for month <- 1..12, into: %{} do
        [title] =
          doc
          |> Floki.find("#income-month-chart .income-month-bar[data-month='#{month}'] title")
          |> Enum.map(&Floki.text/1)

        [_label, figure] = String.split(title, ": ")
        {month, figure |> String.replace(",", "") |> Decimal.new()}
      end

    year =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")
      |> get("/api/v1/portfolios/#{world.portfolio.id}/income")
      |> json_response(200)
      |> get_in(["data", "annual"])
      |> Enum.find(&(&1["year"] == 2025))

    for month <- 1..12 do
      twin =
        case year["months"][Integer.to_string(month)] do
          %{"dividends" => dividends, "interest" => interest} ->
            dividends |> Decimal.new() |> Decimal.add(Decimal.new(interest)) |> Decimal.round(2)

          nil ->
            Decimal.new("0.00")
        end

      assert Decimal.equal?(page[month], twin), "month #{month}: page #{page[month]}, API #{twin}"
    end

    assert Decimal.equal?(page[3], Decimal.new("104.17"))
    assert Decimal.equal?(page[9], Decimal.new("120.05"))
    assert Decimal.equal?(page[12], Decimal.new("0.83"))
  end

  # User story (#672, UX-DR4 and the 2026-08-05 design session):
  # As a local portfolio maintainer,
  # I want the Income page to live under a Cash flow area,
  # so that realized gains, external flows and costs have somewhere to land
  # that is not called "income" — the Portfolio Performance ambiguity the whole
  # rename exists to remove.
  #
  # Acceptance criteria:
  # - `/cashflow` serves the surface; `/income` permanently redirects to it, so
  #   existing links survive.
  # - The Wealth tab reads "Cash flow" and is current on the new route.
  # - The sidebar's Wealth entry claims `/cashflow` (UX-DR4 reachability).
  # - An unknown facet falls back to the default rather than erroring.
  describe "the /cashflow parent (#672)" do
    defp cashflow_world do
      world = WorldFixtures.base_world(name: "Cashflow", currency: "EUR")
      security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

      dividend!(world, security, date: ~D[2026-02-10], net: "100", tax: "0")
      dividend!(world, security, date: ~D[2026-03-10], net: "50", tax: "0")
      interest!(world, date: ~D[2026-02-20], amount: "10")

      world
    end

    test "/cashflow serves the surface and names the area", %{conn: conn} do
      cashflow_world()

      {:ok, view, html} = live(conn, "/cashflow")

      assert html =~ "Cash flow"
      assert has_element?(view, "#income-annual")

      # The Wealth tab row points at the new route and marks it current.
      assert has_element?(view, ".area-tab[href='/cashflow'][aria-current='page']")
    end

    test "/income redirects to /cashflow so old links survive", %{conn: conn} do
      cashflow_world()

      assert conn |> get("/income") |> redirected_to() == "/cashflow"
    end

    test "the sidebar's Wealth entry is current on /cashflow", %{conn: conn} do
      cashflow_world()

      {:ok, _view, html} = live(conn, "/cashflow")

      assert html =~ ~r/nav-link[^>]*is-active[^>]*href="\/portfolio"/ or
               html =~ ~r/href="\/portfolio"[^>]*aria-current="page"/
    end

    test "an unknown facet falls back to the default instead of erroring", %{conn: conn} do
      cashflow_world()

      {:ok, view, _html} = live(conn, "/cashflow?tab=__nope__")

      assert has_element?(view, "#income-annual")
    end
  end

  # User story (#672, EXPERIENCE.md "Every aggregate names what it aggregates"):
  # As a maintainer reading a number on this page,
  # I want each figure to say what it contains and what it leaves out,
  # so that "income" stops being the ambiguous word the rename was supposed to
  # fix.
  #
  # Acceptance criteria:
  # - The surface states its composition once, in the operator's terms.
  # - It states what it EXCLUDES, since those omissions are the reason the
  #   other facets exist.
  # - Aggregated figures read alone (chart aria-labels) name their content
  #   rather than saying "income".
  # - The chart and the matrix do not disagree: bars carry the same
  #   dividends/interest split the table shows.
  describe "naming what is aggregated (#672)" do
    test "the surface states its composition and its exclusions once", %{conn: conn} do
      world = WorldFixtures.base_world(name: "Naming", currency: "EUR")
      security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")
      dividend!(world, security, date: ~D[2026-02-10], net: "100", tax: "0")

      {:ok, view, _html} = live(conn, "/cashflow")

      composition = view |> element("[data-role='facet-composition']") |> render()
      assert composition =~ "Dividends and interest"

      # The omissions are named, because they are the reason the sibling facets
      # exist at all.
      assert composition =~ "realized gains"
      assert composition =~ "deposits"
    end

    test "the charts name what they aggregate rather than saying 'income'", %{conn: conn} do
      world = WorldFixtures.base_world(name: "Labels", currency: "EUR")
      security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")
      dividend!(world, security, date: ~D[2026-02-10], net: "100", tax: "0")

      {:ok, view, _html} = live(conn, "/cashflow")

      chart = view |> element("#income-chart svg") |> render()
      assert chart =~ "Dividends and interest per year"
      refute chart =~ "Total income per year"
    end

    test "the year bars carry the same split the matrix shows", %{conn: conn} do
      world = WorldFixtures.base_world(name: "Split", currency: "EUR")
      security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

      dividend!(world, security, date: ~D[2026-02-10], net: "100", tax: "0")
      interest!(world, date: ~D[2026-02-20], amount: "25")

      {:ok, view, _html} = live(conn, "/cashflow")

      # Two segments per year, not one bar silently summing them.
      assert has_element?(view, "#income-chart [data-series='dividends'][data-year='2026']")
      assert has_element?(view, "#income-chart [data-series='interest'][data-year='2026']")
    end
  end

  # User story (#672, the owner's Portfolio Performance walkthrough of
  # 2026-08-05 — the chart they called "great as a chart"):
  # As a maintainer looking at a year of payments,
  # I want the running total across the months of that year,
  # so that I can see how the year built up rather than reading twelve
  # unrelated bars.
  #
  # Acceptance criteria:
  # - Drilling a year shows an accumulated-per-month series alongside the
  #   per-month bars.
  # - It accumulates: each month carries the sum of that month and every month
  #   before it in the year.
  # - It states what it accumulates (UX-DR21), like every other figure here.
  test "a drilled year shows the accumulated-per-month series (#672)", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Accum", currency: "EUR")
    security = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

    dividend!(world, security, date: ~D[2026-02-10], net: "100", tax: "0")
    dividend!(world, security, date: ~D[2026-04-10], net: "50", tax: "0")
    interest!(world, date: ~D[2026-04-20], amount: "25")

    {:ok, view, _html} = live(conn, "/cashflow")
    view |> element("button.income-bar-label[phx-value-year='2026']") |> render_click()

    assert has_element?(view, "#income-accumulated-chart")

    # Feb: 100. Mar: still 100 (nothing booked). Apr: 100 + 75 = 175, and it
    # stays there for the rest of the year.
    assert has_element?(view, "#income-accumulated-chart [data-month='2'][data-total='100']")
    assert has_element?(view, "#income-accumulated-chart [data-month='3'][data-total='100']")
    assert has_element?(view, "#income-accumulated-chart [data-month='4'][data-total='175']")
    assert has_element?(view, "#income-accumulated-chart [data-month='12'][data-total='175']")

    label = view |> element("#income-accumulated-chart svg") |> render()
    assert label =~ "Accumulated dividends and interest"
  end

  # User story (issue #724):
  # As a local portfolio maintainer,
  # I want the Realized-gains facet on /cashflow,
  # so that what selling actually made is readable by period — converted on
  # a stated basis, with the unconvertible sales named instead of guessed.
  #
  # Acceptance criteria:
  # - /cashflow?tab=realized renders the facet with its composition line
  #   (UX-DR21) and the facet tab row (income stays the default).
  # - The converted roll-up shows per period; a sale with no close-date rate
  #   is excluded from the totals and named in an attention data note.
  test "the realized facet shows the converted roll-up and names exclusions (#724)",
       %{conn: conn} do
    world = WorldFixtures.base_world(name: "Realized", currency: "EUR")

    eur = WorldFixtures.create_security!(name: "Euro Equity", ticker: "EEQ", currency: "EUR")
    WorldFixtures.buy!(world, eur, quantity: "10", price: "100", date: ~D[2026-01-05])

    WorldFixtures.sell!(world, eur,
      quantity: "10",
      price: "120",
      fees: "9.90",
      date: ~D[2026-03-10]
    )

    gbp = WorldFixtures.create_security!(name: "Pound Equity", ticker: "PGB", currency: "GBP")

    gbp_world =
      Map.merge(
        world,
        WorldFixtures.add_depot(world.portfolio,
          currency: "GBP",
          cash_name: "GBP Cash",
          depot_name: "GBP Depot"
        )
      )

    WorldFixtures.buy!(gbp_world, gbp,
      quantity: "2",
      price: "10",
      date: ~D[2026-01-09],
      currency: "GBP"
    )

    WorldFixtures.sell!(gbp_world, gbp,
      quantity: "2",
      price: "30",
      date: ~D[2026-02-20],
      currency: "GBP"
    )

    {:ok, view, html} = live(conn, "/cashflow?tab=realized")

    # The facet tab row exists now that more than one facet has a read, and
    # the active facet is marked — named "Trades" since #984 (pick G1-A).
    assert has_element?(view, ~s([data-role="cashflow-facets"]))

    assert view |> element(~s([data-role="cashflow-facets"] [aria-current])) |> render() =~
             "Trades"

    assert html =~ ~s(data-role="facet-composition")
    composition = view |> element(~s([data-role="facet-composition"])) |> render()
    assert composition =~ "Excludes dividends and interest"

    # The EUR round-trip: 1190.10 proceeds − 1000 basis = 190.10.
    table = view |> element("#realized-annual") |> render()
    assert table =~ "190.10"

    # The GBP sale has no stored rate at its close date: excluded and named.
    note = view |> element(~s([data-role="realized-excluded"])) |> render()
    assert note =~ "Pound Equity"
    assert note =~ "data-note--attention"

    # Income stays the default facet, and a garbled tab degrades to it.
    {:ok, _view, default_html} = live(conn, "/cashflow")
    assert default_html =~ ~s(id="income-annual")

    {:ok, _view, garbled} = live(conn, "/cashflow?tab=nonsense")
    assert garbled =~ ~s(id="income-annual")
  end

  # User story (issue #725):
  # As a local portfolio maintainer,
  # I want the Deposits & withdrawals facet on /cashflow,
  # so that what I put in and took out is readable per period, separate
  # from what the portfolio earned — with the invested-capital difference
  # stated instead of discoverable.
  #
  # Acceptance criteria:
  # - /cashflow?tab=flows renders the facet with its composition line
  #   naming what it excludes (deliveries, balance snapshots).
  # - Deposits and withdrawals show as two series with a net; an
  #   unconvertible flow is excluded and named by its account.
  test "the flows facet shows deposits and withdrawals with the stated difference (#725)",
       %{conn: conn} do
    world = WorldFixtures.base_world(name: "Flows", currency: "EUR")
    WorldFixtures.deposit!(world, "1000.00", ~D[2026-01-10])

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        type: "removal",
        date: ~D[2026-02-20],
        gross_amount: "200.00",
        currency_code: "EUR"
      })

    {:ok, view, _html} = live(conn, "/cashflow?tab=flows")

    assert view |> element(~s([data-role="cashflow-facets"] [aria-current])) |> render() =~
             "Deposits"

    composition = view |> element(~s([data-role="facet-composition"])) |> render()
    assert composition =~ "delivered"

    table = view |> element("#flows-annual") |> render()
    assert table =~ "1,000.00"
    assert table =~ "200.00"
    assert table =~ "800.00"
  end

  # User story (issue #726):
  # As a local portfolio maintainer,
  # I want the Costs facet on /cashflow,
  # so that what the portfolio cost to run — fees and taxes per period —
  # is one readable figure at overview level, not a per-transaction
  # ledger.
  #
  # Acceptance criteria:
  # - /cashflow?tab=costs renders the facet with its composition line
  #   stating the legs-not-gross series.
  # - Fees and taxes show as two series with a total; a tax refund nets
  #   against taxes; an unconvertible cost is excluded and named by its
  #   currency.
  test "the costs facet shows fees and taxes on the stated legs basis (#726)",
       %{conn: conn} do
    world = WorldFixtures.base_world(name: "Costs", currency: "EUR")
    security = WorldFixtures.create_security!(name: "Charged ETF", ticker: "CHG")

    WorldFixtures.buy!(world, security,
      quantity: "10",
      price: "100",
      fees: "9.90",
      taxes: "2.10",
      date: ~D[2026-01-15]
    )

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        type: "tax_refund",
        date: ~D[2026-03-05],
        gross_amount: "10.00",
        currency_code: "EUR"
      })

    {:ok, view, _html} = live(conn, "/cashflow?tab=costs")

    assert view |> element(~s([data-role="cashflow-facets"] [aria-current])) |> render() =~
             "Costs"

    composition = view |> element(~s([data-role="facet-composition"])) |> render()
    assert composition =~ "gross"

    table = view |> element("#costs-annual") |> render()
    assert table =~ "9.90"
    assert table =~ "-10.00"
    assert table =~ "2.00"
  end

  # User story (#1210, Sprint 21 γ4; board ux-design-2026-10-09/04-wealth-income
  # ④ and found while drawing 5):
  # As the operator reading the Costs matrix,
  # I want the "Total" row to print each month's fees + taxes,
  # so that a January with 5.00 of fees and 1.00 of taxes shows its 6.00
  # instead of an empty span.
  #
  # Acceptance criteria:
  # - The Total row has a cell per month, then the year's total: 14 cells,
  #   no colspan.
  # - A month's cell is its read's total ("6.00"); a month that sums to zero
  #   is the matrix's quiet dash "–"; the year's total stays a figure.
  test "the Costs matrix's Total row prints each month's total (#1210)", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Month Costs", currency: "EUR")
    security = WorldFixtures.create_security!(name: "Charged ETF", ticker: "CHG")

    WorldFixtures.buy!(world, security,
      quantity: "10",
      price: "100",
      fees: "5.00",
      taxes: "1.00",
      date: ~D[2026-01-15]
    )

    WorldFixtures.buy!(world, security,
      quantity: "1",
      price: "100",
      fees: "9.90",
      date: ~D[2026-03-02]
    )

    {:ok, _view, html} = live(conn, "/cashflow?tab=costs")

    [total_row] =
      html |> Floki.parse_document!() |> Floki.find("#costs-annual tbody tr.totals-row")

    cells = Floki.find(total_row, "td")
    assert length(cells) == 14
    assert Floki.attribute(cells, "colspan") == []

    figures =
      cells
      |> Enum.drop(1)
      |> Enum.map(&(&1 |> Floki.text() |> String.trim()))

    assert figures == ["6.00", "–", "9.90"] ++ List.duplicate("–", 9) ++ ["15.90"]
  end

  # User story (#724 D-1 / #726, and the two rules the Sprint 8 design
  # amendment records as UX-DR25 and UX-DR26):
  # As a local portfolio maintainer whose figure is incomplete,
  # I want the exclusion named WITHOUT a control that cannot help, and a
  # deliberate limit stated where I would look for the missing detail,
  # so that the page never turns a stated limit into a failed attempt, and
  # never reads as unfinished when it is finished by decision.
  #
  # Acceptance criteria:
  # - The realized-gains exclusion note names the gap and offers no link:
  #   rate sync fetches the daily feed and cannot fill a past booking date
  #   (issue #737), so a "store the missing rates" control would fail.
  # - The Costs facet states that overview level is on purpose.
  test "an exclusion names the gap without a control that cannot act", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Depot", currency: "EUR")
    today = Date.utc_today()

    dollar = WorldFixtures.create_security!(name: "Dollar ETF", ticker: "USE", currency: "USD")

    usd =
      WorldFixtures.add_depot(world.portfolio,
        currency: "USD",
        cash_name: "USD Cash",
        depot_name: "USD Depot"
      )

    usd_world = %{portfolio: world.portfolio, depot: usd.depot, cash: usd.cash}

    WorldFixtures.buy!(usd_world, dollar,
      quantity: "10",
      price: "100",
      date: Date.add(today, -100),
      currency: "USD"
    )

    WorldFixtures.sell!(usd_world, dollar,
      quantity: "10",
      price: "120",
      date: Date.add(today, -5),
      currency: "USD"
    )

    {:ok, view, _html} = live(conn, "/cashflow?tab=realized")

    note = view |> element(~s([data-role="realized-excluded"])) |> render()
    assert note =~ "Dollar ETF"
    refute note =~ "<a ", "the note must not offer a control that cannot fill a past date"

    {:ok, view, _html} = live(conn, "/cashflow?tab=costs")
    composition = view |> element(~s([data-role="facet-composition"])) |> render()
    assert composition =~ "on purpose"
  end

  # User story (#794):
  # As a local portfolio maintainer reading the Income facet's chart,
  # I want the stacked bars to say what they stack, every year to have its
  # slot, zero cells to stay quiet, and both charts to carry their table,
  # so that the chart never misrepresents time or hides a split in hue.
  #
  # Acceptance criteria:
  # - A legend names dividends and interest; a segment tall enough carries
  #   its value as text; the chart's aria-label names both kinds.
  # - Years are continuous between the first and the last booking; a year
  #   without bookings shows "–".
  # - Zero matrix cells render "–"; totals and non-zero cells unchanged.
  # - Two disclosures, one per chart, same label and control as the
  #   performance chart's.
  describe "the income chart says what it stacks (#794)" do
    defp text(nodes),
      do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

    test "legend and direct labels on the stacked bars", %{conn: conn} do
      world = WorldFixtures.base_world(name: "Stack", currency: "EUR")
      payer = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

      # 2024: 800 dividends + 200 interest; 2025: 1,000 dividends + 10 interest.
      dividend!(world, payer, date: ~D[2024-05-15], net: "800", tax: "0")
      interest!(world, date: ~D[2024-06-01], amount: "200")
      dividend!(world, payer, date: ~D[2025-05-15], net: "1000", tax: "0")
      interest!(world, date: ~D[2025-06-01], amount: "10")

      {:ok, view, html} = live(conn, "/cashflow")
      doc = Floki.parse_document!(html)

      legend = Floki.find(doc, ~s(#income-chart [data-role="income-legend"] li))
      assert length(legend) == 2
      assert text(legend) =~ "Dividends"
      assert text(legend) =~ "Interest"

      assert view |> element("#income-chart svg.income-bars") |> render() =~
               "Dividends and interest"

      # 800 of 1,010 max → 111 px, 200 → 28 px: both labelled; 10 → 1 px: not.
      labels = Floki.find(doc, "#income-chart .income-bar-value")

      assert text(
               Floki.find(
                 doc,
                 ~s(#income-chart .income-bar-value[data-year="2024"][data-series="dividends"])
               )
             ) == "800.00"

      assert text(
               Floki.find(
                 doc,
                 ~s(#income-chart .income-bar-value[data-year="2024"][data-series="interest"])
               )
             ) == "200.00"

      assert Floki.find(
               doc,
               ~s(#income-chart .income-bar-value[data-year="2025"][data-series="interest"])
             ) == []

      assert length(labels) == 3
    end

    test "years are continuous and an empty year shows a dash", %{conn: conn} do
      world = WorldFixtures.base_world(name: "Gap", currency: "EUR")
      payer = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

      dividend!(world, payer, date: ~D[2023-05-15], net: "120", tax: "0")
      dividend!(world, payer, date: ~D[2026-05-15], net: "12.50", tax: "0")

      {:ok, _view, html} = live(conn, "/cashflow")
      doc = Floki.parse_document!(html)

      years =
        Floki.find(doc, "#income-chart button.income-bar-label")
        |> Enum.map(&Floki.attribute(&1, "data-year"))

      assert years == [["2023"], ["2024"], ["2025"], ["2026"]]
      assert [_] = Floki.find(doc, ~s(#income-chart [data-year="2024"][data-empty="true"]))

      assert text(Floki.find(doc, ~s(#income-chart button.income-bar-label[data-year="2024"]))) =~
               "–"

      assert text(Floki.find(doc, ~s(#income-chart button.income-bar-label[data-year="2023"]))) =~
               "120.00"
    end

    # One rule for the four matrices (#794; #1149): what reads zero in a month
    # is a dash, a sum of -0.004 as well as nothing at all, never "0.00" and
    # never "-0.00"; the year's total stays a figure.
    test "a month that reads zero is a quiet dash in every matrix; totals stay figures",
         %{conn: conn} do
      world = WorldFixtures.base_world(name: "Quiet", currency: "EUR")
      payer = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")
      nordwind = WorldFixtures.create_security!(name: "Nordwind Industrie AG", ticker: "NWI")

      WorldFixtures.deposit!(world, "1000.00", ~D[2026-01-10])
      WorldFixtures.buy!(world, nordwind, quantity: "1", price: "100.004", date: ~D[2026-01-12])
      dividend!(world, payer, date: ~D[2026-02-10], net: "100", tax: "0")
      WorldFixtures.sell!(world, nordwind, quantity: "1", price: "100", date: ~D[2026-02-16])
      WorldFixtures.book_cash!(world, "fee", "5.00", ~D[2026-03-05])

      # A year of dashes with the figures of the months named, then the total.
      year = fn figures, total ->
        for(month <- 1..12, do: Map.get(figures, month, "–")) ++ [total]
      end

      for {tab, rows} <- [
            {"income", [year.(%{2 => "100.00"}, "100.00"), year.(%{}, "0.00")]},
            {"realized", [year.(%{}, "0.00")]},
            {"flows", [year.(%{1 => "1,000.00"}, "1,000.00")]},
            {"costs", [year.(%{3 => "5.00"}, "5.00"), year.(%{}, "0.00")]}
          ] do
        {:ok, _view, html} = live(conn, "/cashflow?tab=#{tab}")

        drawn =
          for row <- html |> Floki.parse_document!() |> Floki.find("##{tab}-annual tbody tr"),
              do: row |> Floki.find("td.num") |> Enum.map(&text([&1]))

        assert {tab, Enum.take(drawn, length(rows))} == {tab, rows}
      end
    end

    test "both charts carry the data-as-table disclosure", %{conn: conn} do
      world = WorldFixtures.base_world(name: "Disclose", currency: "EUR")
      payer = WorldFixtures.create_security!(name: "Payer Inc", ticker: "PAY")

      dividend!(world, payer, date: ~D[2026-02-10], net: "100", tax: "0")

      {:ok, view, html} = live(conn, "/cashflow")
      doc = Floki.parse_document!(html)

      annual = Floki.find(doc, ~s(details[data-role="income-annual-disclosure"]))
      assert text(Floki.find(annual, "> summary")) =~ "Data as table"
      assert [_] = Floki.find(annual, "summary .disclosure-chevron")
      assert [_] = Floki.find(annual, ~s([data-role="disclosure-purpose"]))
      assert [_] = Floki.find(annual, "table")

      view |> element("#income-chart button[data-year='2026']") |> render_click()
      drilled = Floki.parse_document!(render(view))
      payments = Floki.find(drilled, ~s(details[data-role="income-payments-disclosure"]))
      assert text(Floki.find(payments, "> summary")) =~ "Data as table"
      assert [_] = Floki.find(payments, "table")
    end
  end
end
