defmodule PortfolixirWeb.DashboardHoldingsStarterTest do
  # The starter „Bestände“ on a world whose states a reader has to understand:
  # an account the cash quote leaves out, money without an exchange rate, a
  # return nobody can compute, a chart read without eyes, and the wait. Each
  # section's figures against its route are dashboard_holdings_widgets_test.exs,
  # the findings dashboard_data_notes_widget_test.exs, the positions
  # dashboard_positions_widget_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 1,
      book_cash!: 4,
      buy!: 3,
      cash!: 3,
      category!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      deposit!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      chart_payload: 2,
      heard: 2,
      controls: 1,
      document: 1,
      node!: 2,
      open: 2,
      settle: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  # A section that reads.
  @waiting "[data-role$='-skeleton'][aria-busy='true']"

  # Those of each starter, in their order, each with the words of its wait.
  @holdings_wait [
    {"key-figures-skeleton", ["computing"]},
    {"performance-section-skeleton", ["computing"]},
    {"contribution-skeleton", ["computing"]},
    {"positions-skeleton", []},
    {"cash-skeleton", []}
  ]
  @allocation_waits [{"key-figures-skeleton", ["computing"]}, {"allocation-skeleton", []}]

  # 1,000 EUR paid in ten days ago, 800 of it in a fund that rose from 100 to
  # 110: securities 880, cash 200, together 1,080 and a return of 8 %. The
  # fund is filed under Core, whose target is 60 %.
  defp seed_world do
    world = base_world(name: "Home", cash_name: "Giro", depot_name: "Depot")
    fund = create_security!(name: "World ETF")
    deposit!(world, "1000", day(-10))
    buy!(world, fund, quantity: "8", price: "100", date: day(-10))
    put_quotes!(fund, [{day(-10), "100"}, {Clock.today(), "110"}])

    core = category!(tree!("Strategy"), "Core", color: "#2563eb")
    assign!(fund, core)
    put_targets!(world, [{core, "0.6"}])
    world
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

      deposit!(Map.merge(world, account), amount, day(-5))
    end

    overdrawn = add_depot(world.portfolio, cash_name: "Overdrawn", depot_name: "Overdrawn")
    book_cash!(Map.merge(world, overdrawn), "removal", "50", day(-5))

    page = open(conn, starter_path!("holdings"))
    rows = page |> document() |> Floki.find("#dashboard-cash-accounts table tbody tr")

    balance = &(&1 |> Floki.find("td .whole-amount__exact") |> text())

    assert rows |> Enum.map(&{text(&1, "td:first-child"), balance.(&1)}) |> Enum.sort() == [
             {"Business reserve", "500.00"},
             {"Giro", "200.00"},
             {"Lombard credit line", "100.00"},
             {"Overdrawn not in cash quote", Format.money(Decimal.new("-50"))}
           ]

    assert texts(page, "#dashboard-cash-accounts th.num") == ["Balance EUR"]
    assert length(texts(page, "#dashboard-cash-accounts td.num")) == 4

    # 880 + 200 + 500 + 100 − 50; the quote stays 200 of 1,080.
    assert heard(page, "[data-role='kf-total']") == ["Total value 1,630.00 EUR"]
    assert heard(page, "[data-part='cash'] td[data-lead]") == ["750.00"]
    assert text(page, "[data-role='kf-cash-quote']") == "Cash quote 18.5%"

    # Without the frame's menu, every widget's: its size.
    section = page |> node!("#dashboard-cash-accounts") |> Floki.filter_out(".widget__menu")
    assert for({"a", to} <- controls(section), do: to) == [["/portfolios"]]

    assert for({tag, _to} <- controls(section), tag in ~w(button form input select), do: tag) ==
             []
  end

  # User story (#1690; ADR-0010, amendment of 2026-12-24; ADR-0034, amended the
  # same day):
  # As the operator whose franc account was filled before the franc had an
  # exchange rate, in the language I read,
  # I want the key figures to name what came into the total with that rate,
  # so that a result of 2,500 beside a return of nothing is no fault, and the
  # 2,500 are no gain.
  #
  # Acceptance criteria:
  # - The TTWROR is zero beside a result of 2,500.00; the multiple counts them
  #   as money put in: ×1.00. The ⓘ says what the 2,500.00 are.
  test "the key figures name what came in with a currency's first exchange rate", %{conn: conn} do
    world = base_world(name: "Francs", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", day(-60))

    francs = %{world | cash: cash!(world.portfolio, "Tagesgeld CHF", "CHF")}
    deposit!(francs, "2000", day(-59), currency: "CHF")
    put_rate!("CHF", day(-45), "0.8")

    for {conn, rate, result, flows, multiple, rule} <- [
          {conn, "0.0%", "+2,500.00", "Net flows +1,000.00", "Multiple ×1.00",
           "Value without an exchange rate came into the total with its currency's first rate"},
          {german(conn), "0,0\u00A0%", "+2.500,00", "Nettoflüsse +1.000,00",
           "Multiplikator ×1,00",
           "Wert ohne Wechselkurs kam mit dem ersten Wechselkurs seiner Währung in die Summe"}
        ] do
      page = open(conn, starter_path!("holdings"))

      assert text(page, "[data-role='kf-ttwror-value']") == rate
      assert heard(page, "[data-role='kf-result-value']") == [result]
      assert heard(page, "[data-role='bridge-flows']") == [flows]
      assert text(page, "[data-role='bridge-multiple']") == multiple
      assert text(page, "#dashboard-wealth-key-figures [data-role='section-info']") =~ rule
    end
  end

  # User story (G12, #889; ADR-0034 §2):
  # As the operator whose wealth grew ten-thousandfold in a year, past the
  # rate the money-weighted return is computed to,
  # I want my holdings to open without that one figure,
  # so that one oddity does not take the page and every other figure with it.
  test "a money-weighted return that cannot be computed is a dash", %{conn: conn} do
    world = base_world(name: "Home", cash_name: "Giro", depot_name: "Depot")
    fund = create_security!(name: "World ETF")
    deposit!(world, "1000", day(-400))
    buy!(world, fund, quantity: "10", price: "100", date: day(-400))
    put_quotes!(fund, [{day(-400), "100"}, {Clock.today(), "1000000"}])

    page = open(conn, starter_path!("holdings"))
    assert text(page, "[data-role='kf-irr-value']") == "—"
    assert heard(page, "[data-role='kf-total']") == ["Total value 10,000,000.00 EUR"]
    assert text(page, "[data-role='kf-ttwror-value']") == "+999,900.0%"
  end

  # User story (#336, #411; UX-DR10, UX-DR11; ADR-0022):
  # As a maintainer reading the performance chart,
  # I want its axes labelled, every day's return and value under the pointer,
  # the same series as a table, and under it its period,
  # so that I can read the line at any point, with a screen reader too.
  #
  # Acceptance criteria:
  # - The value axis reads signed percent, the date axis ends today, the zero
  #   line is drawn, and the picture has a name.
  # - The pointer's data hold for each day its date, its return and its value.
  # - The table has a name and a row per month.
  # - The line under the chart is the period and when it was computed.
  # - "Value" draws the wealth in money and stays the choice when the period
  #   changes.
  test "the performance chart reads on its axes, under the pointer and as a table", %{
    conn: conn
  } do
    seed_world()
    page = open(conn, starter_path!("holdings"))
    [first, last] = days = [day(-10), Clock.today()]
    [from, to] = Enum.map(days, &Date.to_iso8601/1)

    chart = "#dashboard-performance-figure svg.security-chart[role='img']"
    assert attribute(page, chart, "aria-label") == "Cumulative TTWROR over time"
    assert [_line] = page |> document() |> Floki.find(chart <> " .chart-zeroline")

    axis = "#dashboard-performance-figure .chart-plot"
    values = texts(page, axis <> "__y [data-role='plot-value']")
    assert length(values) == 5
    for value <- values, do: assert(value =~ ~r/^[+−]\d+\.\d%$/u)
    assert texts(page, axis <> "__x [data-role='plot-date']") == [from, to]

    assert has_element?(page, "#dashboard-performance-figure [phx-hook='ChartCrosshair']")
    points = chart_payload(page, "#dashboard-performance-figure")["points"]
    assert length(points) == 11
    assert [^from, "0.0% · 1,000.00 EUR" | _place] = hd(points)
    assert [^to, "+8.0% · 1,080.00 EUR" | _place] = List.last(points)

    table = "#dashboard-performance-figure [data-role='perf-summary-table'] table"
    assert attribute(page, table, "aria-label") == "Performance by period"

    assert texts(page, table <> " tbody th .entries__plain") ==
             first
             |> Date.range(last)
             |> Enum.map(&Calendar.strftime(&1, "%Y-%m"))
             |> Enum.uniq()

    assert text(page, "[data-role='performance-basis']") =~
             ~r/^#{from} – #{to} · computed [-\d]{10} \d\d:\d\d UTC$/

    page |> element("button[phx-value-mode='value']") |> render_click()
    render_hook(page, "set_period", %{"period" => "3m"})
    settle(page)
    assert attribute(page, "#dashboard-performance-figure", "data-chart-mode") == "value"
    assert attribute(page, chart, "aria-label") =~ ~r/^Value over time/
  end

  # User story (issues #402, #638, #723; UX-DR20; ADR-0039's amendment of
  # 2026-08-18):
  # As a local portfolio maintainer opening my holdings or my allocation while
  # their figures compute,
  # I want a placeholder in each section's place, and the word "computing"
  # where the wait takes seconds,
  # so that the page does not jump, "still loading" never reads as "cannot be
  # computed", and a wait too short to read does not flicker.
  #
  # Acceptance criteria:
  # - Before the reads land every section that reads is a busy placeholder; the
  #   ones that wait for the performance walk say "computing", the ones that
  #   wait for the valuation say nothing.
  # - Once they landed no placeholder is left.
  test "a section on its way holds its place, and says so where it takes seconds", %{conn: conn} do
    seed_world()

    for {key, landed, waits} <- [
          {"holdings", "svg.security-chart", @holdings_wait},
          {"allocation_targets", ".drift-table", @allocation_waits}
        ] do
      path = starter_path!(key)
      # The first response starts no read, so every section still waits.
      painted = conn |> get(path) |> html_response(200) |> document()

      assert {key,
              for(
                place <- Floki.find(painted, @waiting),
                do: {hd(Floki.attribute(place, "data-role")), texts(place, ".recomputing-cue")}
              )} == {key, waits}

      page = open(conn, path)
      assert {key, texts(page, @waiting)} == {key, []}
      assert has_element?(page, landed)
    end
  end
end
