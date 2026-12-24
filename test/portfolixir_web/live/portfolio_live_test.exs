defmodule PortfolixirWeb.PortfolioLiveTest do
  # Wealth's tab „Holdings“ (/portfolio): what its sections show for a world
  # and while a read runs. The key figures' tiers are
  # wealth_kpi_band_test.exs, the positions wealth_positions_live_test.exs, the
  # findings portfolio_data_quality_test.exs, the rate sync
  # wealth_rate_sync_test.exs, the other tab wealth_allocation_live_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 1,
      book_cash!: 4,
      buy!: 3,
      category!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      controls: 1,
      document: 1,
      money: 1,
      node!: 2,
      open: 2,
      signed_percent: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios

  # 1,000 EUR paid in ten days ago, 800 of it in a fund that rose from 100 to
  # 110: securities 880, cash 200, together 1,080 and a return of 8 %. The
  # fund is filed under Core, whose target is 60 %.
  defp seed_world do
    world = base_world(name: "Home", cash_name: "Giro", depot_name: "Depot")
    fund = create_security!(name: "World ETF")
    deposit!(world, "1000", days_ago(10))
    buy!(world, fund, quantity: "8", price: "100", date: days_ago(10))
    put_quotes!(fund, [{days_ago(10), "100"}, {Clock.today(), "110"}])

    core = category!(tree!("Strategy"), "Core", color: "#2563eb")
    assign!(fund, core)
    put_targets!(world, [{core, "0.6"}])
    world
  end

  defp days_ago(days), do: Date.add(Clock.today(), -days)

  # User story (#577):
  # As a local portfolio maintainer with more than one internal portfolio,
  # I want the return to cover exactly the accounts the total covers,
  # so that the page never shows the first portfolio's return beside a total
  # over all accounts.
  test "the total and the return cover every portfolio", %{conn: conn} do
    seed_world()
    second = base_world(name: "Second", cash_name: "Second cash", depot_name: "Second depot")
    deposit!(second, "500", days_ago(5))

    page = open(conn, "/portfolio")

    # 1,080 + 500; the return on 1,500 with both deposits neutralised, where
    # the first portfolio alone made +8.0%.
    assert text(page, "#kpi-total strong") == "1,580.00 EUR"
    assert text(page, "#kpi-ttwror strong") == "+5.3%"
  end

  # User story (#670, EXPERIENCE.md → Component Patterns → Cash accounts;
  # #833):
  # As a local portfolio maintainer with a reserve, a credit line and an
  # overdrawn account beside my cash,
  # I want every account listed with its balance, and one the cash quote
  # leaves out with the reason,
  # so that I can tell my deployable cash from the rest, and read it here
  # without an entry form in sight.
  #
  # Acceptance criteria:
  # - A reserve, a credit line whatever its balance, and an overdrawn account
  #   each name why they do not count; the total holds them, the quote does
  #   not.
  # - The balance is a numeric column.
  # - The section holds no control but the link to where balances are set.
  test "the cash accounts name why the cash quote leaves one out", %{conn: conn} do
    world = seed_world()

    for {name, role, amount} <- [
          {"Business", "reserve", "500"},
          {"Lombard", "credit_line", "100"}
        ] do
      account =
        add_depot(world.portfolio, cash_name: name, depot_name: name, liquidity_role: role)

      deposit!(Map.merge(world, account), amount, days_ago(5))
    end

    overdrawn = add_depot(world.portfolio, cash_name: "Overdrawn", depot_name: "Overdrawn")
    book_cash!(Map.merge(world, overdrawn), "removal", "50", days_ago(5))

    page = open(conn, "/portfolio")
    rows = page |> document() |> Floki.find("#portfolio-cash .cash-table tbody tr")

    assert rows |> Enum.map(&texts(&1, "td")) |> Enum.sort() == [
             ["Business reserve", "500.00 EUR"],
             ["Giro", "200.00 EUR"],
             ["Lombard credit line", "100.00 EUR"],
             ["Overdrawn not in cash quote", "-50.00 EUR"]
           ]

    assert texts(page, "#portfolio-cash th.num") == ["Balance"]
    assert length(texts(page, "#portfolio-cash td.num")) == 4

    # 880 + 200 + 500 + 100 − 50; the quote stays 200 of 1,080.
    assert text(page, "#kpi-total strong") == "1,630.00 EUR"
    assert text(page, "#kpi-cash strong") == "18.5%"

    assert page |> node!("#portfolio-cash") |> controls() == [{"a", ["/portfolios"]}]
  end

  # User story (ADR-0024):
  # As a new user opening Wealth before any depot or account exists,
  # I want the page to lead me to creating them,
  # so that no screen asks for a portfolio: grouping is buckets and views.
  #
  # Acceptance criteria:
  # - The page asks for a depot and a cash account and links to where they are
  #   made, also where a portfolio record stands without accounts.
  test "without an account the page leads to creating one", %{conn: conn} do
    assert empty_state(conn) == {"/portfolios", "Create a depot and cash account"}

    {:ok, _portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: "Ghost", base_currency_code: "EUR"})

    assert empty_state(conn) == {"/portfolios", "Create a depot and cash account"}
  end

  defp empty_state(conn) do
    page = open(conn, "/portfolio")
    {attribute(page, ".empty-state a", "href"), text(page, ".empty-state a")}
  end

  # User story (#336, #411; UX-DR10, UX-DR11; ADR-0022):
  # As a maintainer reading the performance chart,
  # I want its axes labelled, every day's return and value under the pointer,
  # the same series as a table, and under it its period and no lecture,
  # so that I can read the line at any point, with a screen reader too, and
  # the return is explained in one place.
  #
  # Acceptance criteria:
  # - The value axis reads signed percent, the date axis ends today, the zero
  #   line is drawn, and the picture has a name.
  # - The pointer's data hold for each day its date, its return and its value.
  # - The table has a caption and a row per month.
  # - The line under the chart is the period and when it was computed; what a
  #   time-weighted return is stands in its key figure's tip alone.
  test "the performance chart reads on its axes, under the pointer and as a table", %{
    conn: conn
  } do
    seed_world()
    page = open(conn, "/portfolio")
    [first, last] = days = [days_ago(10), Clock.today()]
    [from, to] = Enum.map(days, &Date.to_iso8601/1)

    chart = "#performance-figure svg.security-chart[role='img']"
    assert attribute(page, chart, "aria-label") == "Cumulative TTWROR over time"
    assert [_line] = page |> document() |> Floki.find(chart <> " .chart-zeroline")

    values = texts(page, chart <> " .chart-axis-y")
    assert length(values) == 5
    for value <- values, do: assert(value =~ ~r/^[+-]\d+\.\d%$/)
    assert texts(page, chart <> " .chart-axis-x") == [from, to]

    assert has_element?(page, "#performance-figure [phx-hook='ChartCrosshair']")
    [payload] = page |> document() |> Floki.find("#performance-figure script[data-chart-payload]")
    points = payload |> Floki.children() |> to_string() |> Jason.decode!() |> Map.fetch!("points")
    assert length(points) == 11
    assert [^from, "0.0% · 1,000.00 EUR" | _place] = hd(points)
    assert [^to, "+8.0% · 1,080.00 EUR" | _place] = List.last(points)

    table = "#performance-figure table[data-role='perf-summary-table']"
    assert text(page, table <> " caption") == "Performance by period"

    assert texts(page, table <> " tbody td:first-child") ==
             first
             |> Date.range(last)
             |> Enum.map(&Calendar.strftime(&1, "%Y-%m"))
             |> Enum.uniq()

    assert text(page, "[data-role='performance-basis']") =~
             ~r/^#{from} – #{to} · computed [-\d]{10} \d\d:\d\d UTC$/

    assert [_before, _after] = page |> text() |> String.split("neutralised")
    assert text(page, "#kpi-ttwror") =~ "neutralised"
  end

  # User story (issues #402, #638, #723; UX-DR20; ADR-0039's amendment of
  # 2026-08-18):
  # As a local portfolio maintainer opening Wealth while its figures compute,
  # I want a placeholder of each figure's size in its place, and the word
  # "computing" where the wait takes seconds,
  # so that the page does not jump, "still loading" never reads as "cannot be
  # computed", and a wait too short to read does not flicker.
  #
  # Acceptance criteria:
  # - Before the reads land every slot is a busy placeholder. Those that wait
  #   for the performance walk, and the chart, say "computing"; those that
  #   wait for the valuation, and the allocation, say nothing.
  # - Once they landed no placeholder is left.
  test "a figure on its way holds its place, and says so where it takes seconds", %{conn: conn} do
    seed_world()

    # The first response starts no read, so every slot still waits.
    [holdings, allocation] =
      for path <- ["/portfolio", "/portfolio?tab=allocation"],
          do: conn |> get(path) |> html_response(200)

    for {response, slot, words} <- [
          {holdings, "strong[data-waits='valuation'][aria-busy='true']:has(.value-skeleton)", ""},
          {holdings, "strong[data-waits='performance'][aria-busy='true']:has(.value-skeleton)",
           "computing"},
          {holdings, "[data-role='performance-skeleton'][aria-busy='true']", "computing"},
          {allocation, "[data-role='allocation-skeleton'][aria-busy='true']", ""}
        ] do
      assert {slot, response |> texts(slot) |> Enum.uniq()} == {slot, [words]}
    end

    for {path, landed} <- [
          {"/portfolio", "svg.security-chart"},
          {"/portfolio?tab=allocation", ".drift-table"}
        ] do
      page = open(conn, path)
      assert {path, texts(page, "[data-waits], [data-role$='-skeleton']")} == {path, []}
      assert has_element?(page, landed)
    end
  end

  # User story (#336; ADR-0024; S40 P2, #1604):
  # As a maintainer reading the performance chart,
  # I want the period's result in percent and in money above it, the figures
  # my agent reads, and the line in either,
  # so that the chart answers "how much am I up?" at a glance, and nobody
  # subtracts it a second way.
  #
  # Acceptance criteria:
  # - The badge prints the return and the result that GET /api/v1/performance
  #   answers for the period, the period beside them, in the colour of a gain.
  # - "Value" draws the wealth in money and stays the choice when the period
  #   changes.
  test "the badge is the API's result for the period, and the line switches to money", %{
    conn: conn
  } do
    seed_world()
    page = open(conn, "/portfolio")

    api = api_data("/api/v1/performance?period=1y")
    assert {signed_percent(api["ttwror"]), money(api["result"])} == {"+8.0%", "80.00"}

    assert text(page, "[data-role='period-badge'].is-positive") ==
             "#{signed_percent(api["ttwror"])} · +#{money(api["result"])} EUR (1Y)"

    assert text(page, "button[phx-value-mode='ttwror']") == "% (TTWROR)"
    assert attribute(page, "#performance-figure", "data-chart-mode") == "ttwror"

    page |> element("button[phx-value-mode='value']") |> render_click()
    page |> element("[data-role='stack-level'] a[data-level='total']") |> render_click()
    assert attribute(page, "#performance-figure", "data-chart-mode") == "value"
    assert attribute(page, "svg.security-chart", "aria-label") =~ ~r/^Value over time/

    page |> element("button[phx-value-period='ytd']") |> render_click()
    assert attribute(page, "#performance-figure", "data-chart-mode") == "value"
  end

  # User story (#568, ADR-0034):
  # As a local portfolio maintainer reading the Wealth KPI cards,
  # I want invested capital (opening value and net flows as two labeled
  # numbers), the wealth multiple and — for windows under a year — the
  # non-annualized period MWR next to TTWROR,
  # so that a cumulative TTWROR cannot read as a wealth multiple it is not.
  #
  # Acceptance criteria:
  # - A KPI card shows opening value and net period flows as two labeled
  #   numbers, never one merged figure.
  # - A KPI card shows the wealth multiple (×N.NN) with an ⓘ tooltip;
  #   net invested at or below zero renders "n/a".
  # - For a window shorter than one year the money-weighted KPI is labeled
  #   MWR and shows the non-annualized period figure.
  test "shows invested capital, wealth multiple and short-window MWR (#568)", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    # Two labeled numbers: opening value (0 — everything happened inside the
    # max period) and +1,000.00 net external flows.
    invested = view |> element("#kpi-invested") |> render()
    assert invested =~ "Opening value"
    assert invested =~ "net flows"
    assert invested =~ "+1,000.00"
    assert invested =~ "ⓘ"
    assert invested =~ ~s(role="group")

    # Wealth multiple: 1,080 end value on 1,000 invested = ×1.08.
    multiple = view |> element("#kpi-multiple") |> render()
    assert multiple =~ "×1.08"
    assert multiple =~ "ⓘ"

    # The 10-day seed window is far under a year: the money-weighted KPI
    # shows the period MWR (8%), not an annualized explosion (~1500%).
    mwr_kpi = view |> element("#kpi-irr") |> render()
    assert mwr_kpi =~ "MWR ("
    assert mwr_kpi =~ "8.0"
    refute mwr_kpi =~ "IRR ("
    # The ⓘ affordance follows the visible label (review finding): a screen
    # reader must not hear "IRR info" on a card labeled MWR.
    assert mwr_kpi =~ "MWR info"
    refute mwr_kpi =~ "IRR info"
  end

  # User story:
  # As a local portfolio maintainer watching a headline value land,
  # I want the value to count up briefly while visibly not-final,
  # so that the arrival is legible without ever asserting a wrong final
  # number (owner pick 2026-08-05: settling state, count starts only once
  # the final value is known; under reduced motion it never runs).
  #
  # Acceptance criteria:
  # - The headline money KPIs carry the CountUp hook with the raw decimal
  #   value and its precision as data attributes.
  test "headline money KPIs carry the CountUp hook", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    assert html =~ ~s(phx-hook="CountUp")
    assert [_, raw] = Regex.run(~r/data-count-to="([0-9.]+)"/, html)
    assert Decimal.new(raw)
  end

  # User story:
  # As a local portfolio maintainer scanning the Wealth KPI cards,
  # I want signed metrics to carry gain/loss colour plus an explicit sign,
  # so that a loss never renders in the brand accent and its direction
  # survives without the hue channel (UX-DR7, issue 637).
  #
  # Acceptance criteria:
  # - A negative TTWROR and IRR/MWR render with the is-negative class and
  #   their minus sign; positive values with is-positive and a leading plus.
  # - Unsigned magnitudes (total, securities) carry no sign class — they keep
  #   the accent.
  test "KPI cards colour signed metrics by sign, never by accent (#637)", %{conn: conn} do
    world = base_world(name: "Home", cash_name: "Giro", depot_name: "Depot")
    security = create_security!(name: "World ETF")

    today = Clock.today()
    start = days_ago(30)

    deposit!(world, "1000", start)
    buy!(world, security, quantity: "10", price: "100", date: start)
    put_quotes!(security, [{start, "100"}, {today, "90"}])

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    ttwror = view |> element("#kpi-ttwror strong") |> render()
    assert ttwror =~ "is-negative"
    assert ttwror =~ "-"

    total = view |> element("#kpi-total strong") |> render()
    refute total =~ "is-negative"
    refute total =~ "is-positive"

    # The same world in profit: the sign class flips and a plus sign appears.
    put_quotes!(security, [{start, "100"}, {today, "120"}])

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    ttwror = view |> element("#kpi-ttwror strong") |> render()
    assert ttwror =~ "is-positive"
    assert ttwror =~ "+"
  end

  test "renders n/a for the wealth multiple when nothing is invested (#568)", %{conn: conn} do
    world = seed_world()

    # The full external deposit leaves again: net invested capital is zero.
    book_cash!(world, "removal", "1000", days_ago(5))

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    assert view |> element("#kpi-multiple") |> render() =~ "n/a"
  end

  test "labels the money-weighted KPI IRR for windows of a year or more (#568)", %{conn: conn} do
    world = base_world(name: "Home", cash_name: "Giro", depot_name: "Depot")
    security = create_security!(name: "World ETF")

    today = Clock.today()
    start = days_ago(400)

    deposit!(world, "1000", start)
    buy!(world, security, quantity: "10", price: "100", date: start)
    put_quotes!(security, [{start, "100"}, {today, "110"}])

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    irr_kpi = view |> element("#kpi-irr") |> render()
    assert irr_kpi =~ "IRR ("
    refute irr_kpi =~ "MWR ("
    assert irr_kpi =~ "IRR info"
  end

  # User story:
  # As a local portfolio maintainer reading the KPI cards,
  # I want focusable ⓘ info tooltips next to TTWROR, IRR, SOLL-IST (drift) and
  # cash quote,
  # so that I can understand what each metric measures without leaving the page
  # (WCAG 1.4.13: content is dismissible, hoverable, and persistent).
  #
  # Acceptance criteria:
  # - An ⓘ affordance (summary inside a details element) is rendered next to
  #   TTWROR, IRR, the drift table heading (SOLL-IST), and cash quote.
  # - Each tooltip body carries the explanatory text describing the metric's
  #   basis (time-weighted / annualized / target vs actual / cash ratio).
  # - The details element carries role="group" so screen readers announce the
  #   association, and aria-describedby links the KPI label to the tooltip body.
  # - The IRR's tooltip says whose return it is: the base currency's, exchange
  #   rates included (ADR-0034 §3).
  # - All copy is delivered through gettext so it switches locale with the page.
  test "renders focusable info tooltips for TTWROR, IRR, SOLL-IST and cash quote",
       %{conn: conn} do
    seed_world()

    # The KPI band renders on Holdings only since #797 (the Allocation tab
    # carries a summary line instead); the drift table lives on the
    # Allocation & targets tab (ADR-0022).
    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    # TTWROR tooltip: basis must state "selected period", not annualized.
    ttwror_kpi = view |> element(~s(#kpi-ttwror)) |> render()
    assert ttwror_kpi =~ "ⓘ"
    assert ttwror_kpi =~ "selected period"
    assert ttwror_kpi =~ ~s(role="group")
    assert ttwror_kpi =~ "aria-describedby"

    # IRR tooltip: basis must state "annualized".
    irr_kpi = view |> element(~s(#kpi-irr)) |> render()
    assert irr_kpi =~ "ⓘ"
    assert irr_kpi =~ "annualized"
    assert irr_kpi =~ ~s(role="group")
    assert irr_kpi =~ "aria-describedby"

    assert text(node!(view, "#tip-irr")) =~
             "Both are the return in the base currency, exchange-rate changes included."

    {:ok, german, _html} = live(conn, "/portfolio?locale=de")
    render_async(german)

    assert text(node!(german, "#tip-irr")) =~
             "Beide sind die Rendite in der Basiswährung, Wechselkursänderungen eingeschlossen."

    # Cash-quote tooltip: formula must mention deployable cash.
    cash_kpi = view |> element(~s(#kpi-cash)) |> render()
    assert cash_kpi =~ "ⓘ"
    assert cash_kpi =~ "deployable cash"
    assert cash_kpi =~ ~s(role="group")
    assert cash_kpi =~ "aria-describedby"

    # SOLL-IST tooltip on the drift table: mentions target and actual weights.
    {:ok, allocation_view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(allocation_view)
    drift_section = allocation_view |> element(~s(#portfolio-allocation)) |> render()
    assert drift_section =~ "ⓘ"
    assert drift_section =~ "target"
    assert drift_section =~ "actual"
    assert drift_section =~ "drift"

    # Tooltip content is present in the rendered HTML (not hidden server-side).
    assert html =~ "time-weighted return"
    assert html =~ "money-weighted"
    assert html =~ "deployable cash"
  end
end
