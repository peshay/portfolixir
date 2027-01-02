defmodule PortfolixirWeb.DashboardBenchmarkLiveTest do
  # The benchmark comparison of the section „Performance“ on a dashboard: the
  # picker, the lines on the chart and the card under it, against
  # GET /api/v1/performance/benchmark. What of a choice is kept is
  # plugs/benchmark_scope_test.exs; which name is a benchmark, what the card
  # says of a comparison and where a late one's line starts are
  # dashboard/widgets/performance_section_test.exs; the picker's
  # layout, and that it stays open while the page loads,
  # test/browser/benchmark_picker_layout_test.exs.
  #
  # group: :dashboards -- it stores the dashboards it opens.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      merge_security!: 2,
      put_quotes!: 2,
      put_rate!: 3,
      rate_day: 0,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      chart_payload: 2,
      document: 1,
      heard: 2,
      open: 2,
      signed_percent: 1,
      text: 1,
      text: 2,
      text: 3,
      texts: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Format

  @card "#kpi-benchmark"
  @chips "[data-role='benchmark-active'] [data-role='benchmark-chip']"
  @legend "[data-role='benchmark-legend']"
  @form "[data-role='benchmark-form']"
  @figure "#dashboard-performance-figure"

  # The instance on loopback, where the browser labels every request it sends,
  # so a choice made by following the page's own links is remembered (H41).
  setup %{conn: conn}, do: %{conn: %{conn | host: "localhost"}}

  # 1,000 EUR paid in 20 days ago and put into a fund at 100, 500 EUR more ten
  # days ago; the fund closed at 120 yesterday, so the 1,500 are 1,700. The
  # flagged benchmark rose from 50 to 55.
  setup do
    world = base_world()
    held = fund!("World ETF", [{20, "100"}, {1, "120"}])
    deposit!(world, "1000", day(-20))
    buy!(world, held, quantity: "10", price: "100", date: day(-20))
    deposit!(world, "500", day(-10))

    Map.merge(world, %{held: held, bench: benchmark!("Bench ETF", [{20, "50"}, {1, "55"}])})
  end

  # A dashboard of the section alone, as its item keeps it, and its address.
  defp section!(settings \\ %{}),
    do: address(dashboard!("Against", [item("performance", "row", 1, 1, settings)]))

  defp address(dashboard), do: "/dashboards/#{dashboard.id}"

  # A security and its closes, each as `{days ago, close}`.
  defp fund!(name, closes, attrs \\ []) do
    security = create_security!([name: name, ticker: nil] ++ attrs)
    put_quotes!(security, Enum.map(closes, fn {days, close} -> {day(-days), close} end))
    security
  end

  defp benchmark!(name, closes) do
    fund = fund!(name, closes)
    {:ok, flagged} = Catalog.update_security(Actor.owner_ui(), fund, %{is_benchmark: true})
    flagged
  end

  # The address `path` with these benchmarks chosen: securities, and a rate in
  # percent.
  defp choosing(path, benchmarks, params \\ []) do
    pairs =
      Enum.map(benchmarks, fn
        %{id: id} -> {"benchmark[]", "security:#{id}"}
        rate -> {"benchmark_rate", rate}
      end)

    path <> "?" <> URI.encode_query(params ++ pairs)
  end

  # The comparison over a period of the dashboard's, its own where none is
  # picked, for every portfolio or for a view.
  defp read(benchmark, scope \\ "", period \\ "1y") do
    {:ok, params} = Widgets.source_params("performance", period, Clock.today())
    api_data("/api/v1#{scope}/performance/benchmark", Map.put(params, "benchmark", benchmark))
  end

  defp in_language(conn, locale), do: put_preference_cookie(conn, "portfolixir_locale", locale)

  # A part of each comparison's row, in the rows' order.
  defp rows(page, part), do: texts(page, "#{@card} [data-role='benchmark-row'] #{part}")

  defp legend(names), do: ["Portfolio (TTWROR)" | Enum.map(names, &(&1 <> " · bought once"))]

  # What the pointer shows on the chart's last day.
  defp last_day(page) do
    [_day, pointer | _place] = List.last(chart_payload(page, @figure)["points"])
    pointer
  end

  # User story (#572, ADR-0046 §4):
  # As a local portfolio maintainer asking whether the effort was worth it,
  # I want to pick up to two benchmarks on the section „Performance“ and see
  # them as an overlay on its chart and as a comparison under it, remembered
  # on my next visit,
  # so that the answer is on the screen and not only over the API.
  #
  # Acceptance criteria:
  # - The card has a row for each benchmark: the savings plan's delta as the
  #   figure, the bought-once pair and the money-weighted pair, all as GET
  #   /api/v1/performance/benchmark answers them. Twenty days are a short
  #   window, so that pair is the MWR's (ADR-0034 §2).
  # - The chart draws a line for each, in the colour of its row on the card,
  #   names both in its accessible name, its legend and its table, and the
  #   pointer reads the benchmark's return. One that covers the period names no
  #   first close (S40 V2).
  # - The picker shows what is chosen, the rate as a percentage.
  # - The card speaks of the costs across all portfolios.
  # - Another period of the dashboard's compares again: over the last week the
  #   fund rose from 90 and the row says so, as the read of those days does.
  # - The card stands at every level and in either series, and a section
  #   without a benchmark has none.
  # - The next visit has the choice still.
  test "two benchmarks are drawn on the chart and compared on the card", %{conn: conn} = world do
    put_quotes!(world.held, [{day(-9), "90"}])
    names = ["Bench ETF", "2.00% p.a."]
    section = section!()
    refute conn |> open(section) |> has_element?(@card)

    page = open(conn, choosing(section, [world.bench, "2"]))
    benchmarks = ["security:#{world.bench.id}", "rate:0.02"]
    reads = Enum.map(benchmarks, &read/1)

    # 1,000 at 50 and 500 at 50 are 30 units, 1,650 at 55, against 1,700.
    assert hd(reads)["savings_plan"]["end_value_delta"] == "50"

    assert text(page, @card) =~ "Benchmark comparison (1Y)"
    assert rows(page, ".benchmark-row__name") == names

    assert compared(page) == Enum.map(reads, &figures/1)
    assert rows(page, "[data-role='benchmark-coverage']") == []
    assert texts(page, "[data-role='benchmark-late-basis']") == []
    assert text(page, "#tip-benchmark") =~ "booked in the same period across all portfolios"

    assert texts(page, @chips) == names
    assert attribute(page, "#{@form} [name='benchmark_rate']", "value") == "2"
    assert texts(page, "#{@legend} li") == legend(names)

    assert Enum.take(texts(page, "[data-role='perf-summary-table'] thead th"), -2) ==
             Enum.map(names, &(&1 <> " %"))

    assert attribute(page, "#{@figure} svg[role='img']", "aria-label") ==
             "Cumulative TTWROR over time · benchmarks: Bench ETF, 2.00% p.a."

    for n <- 1..2 do
      assert has_element?(page, "#{@figure} svg .chart-benchmark-#{n}")
      assert has_element?(page, "#{@card} [data-role='benchmark-row'] .chart-benchmark-#{n}")
    end

    assert last_day(page) =~ "· Bench ETF +10.0% ·"
    refute last_day(page) =~ "since"

    week = open(conn, choosing(section, [world.bench, "2"], [{"period", "1w"}]))
    reads = Enum.map(benchmarks, &read(&1, "", "1w"))

    # The 1,500 stood at 1,400 before the week: 1,540 with the benchmark.
    assert hd(reads)["savings_plan"]["end_value_delta"] == "160"

    assert text(week, @card) =~ "Benchmark comparison (1W)"
    assert rows(week, ".benchmark-row__name") == names
    assert compared(week) == Enum.map(reads, &figures/1)

    for settings <- [%{"mode" => "value"}, %{"level" => "category"}, %{"level" => "security"}] do
      kept = open(conn, choosing(section!(settings), [world.bench, "2"]))
      assert {settings, rows(kept, ".benchmark-row__name")} == {settings, names}
    end

    again = conn |> get(choosing(section, [world.bench, "2"])) |> recycle() |> open(section)
    assert rows(again, ".benchmark-row__name") == names
  end

  # What each row says of its benchmark: the savings plan's difference, then the
  # two returns, the portfolio's beside the benchmark's.
  defp compared(page) do
    for row <- page |> document() |> Floki.find("#{@card} [data-role='benchmark-row']") do
      heard(row, "[data-role='benchmark-delta']") ++
        for part <- ~w(benchmark-bought-once benchmark-irr),
            do: [
              text(row, "[data-role='#{part}'] th")
              | texts(row, "[data-role='#{part}'] td")
            ]
    end
  end

  # The same, as the read answers it.
  defp figures(read) do
    [
      delta(read),
      ["Bought once (TTWROR)" | pair(read["bought_once"], "ttwror", "return")],
      ["As a savings plan (MWR)" | pair(read["savings_plan"], "mwr", "mwr")]
    ]
  end

  defp delta(read),
    do: Format.signed_decimal(Decimal.new(read["savings_plan"]["end_value_delta"]), 2)

  # Each as a column of percents shows it, the unit in its head.
  defp pair(read, portfolio, benchmark) do
    for key <- ["portfolio_#{portfolio}", "benchmark_#{benchmark}"],
        do: Format.signed_percent(Decimal.new(read[key]))
  end

  # User story (ADR-0046, amended 2026-11-04, point 4):
  # As the operator, or my agent, who reads how far I am ahead beside what I
  # paid,
  # I want no figure for what is left between the two,
  # so that a remainder the bookings do not make is never read as my skill,
  # whatever it is called.
  #
  # Acceptance criteria:
  # - A comparison answers the figures named here and no other. That the card
  #   prints none is dashboard/widgets/performance_section_test.exs.
  test "a comparison answers its figures and none for the rest", world do
    for benchmark <- ["security:#{world.bench.id}", "rate:0.02"] do
      read = read(benchmark)
      parts = Map.take(read, ~w(bought_once savings_plan costs_paid))

      assert {benchmark, Enum.sort(Map.keys(read))} ==
               {benchmark,
                ~w(as_of base_currency benchmark bought_once computation_basis costs_paid
                   excluded_flows period requested_window savings_plan stale
                   unvalued_cash_accounts view_id window)}

      assert {benchmark, Map.new(parts, fn {part, held} -> {part, Enum.sort(Map.keys(held))} end)} ==
               {benchmark,
                %{
                  "bought_once" => ~w(benchmark_return portfolio_ttwror),
                  "savings_plan" => ~w(benchmark_end_value benchmark_irr benchmark_mwr
                     benchmark_mwr_reason benchmark_units end_value_delta invested_capital
                     portfolio_end_value portfolio_irr portfolio_mwr portfolio_mwr_reason),
                  "costs_paid" => ~w(computation_basis excluded fees taxes window)
                }}
    end
  end

  # User story (UX-DR26; #1366, amendment D-A4, board 07 ③):
  # As the operator with a benchmark chosen, reading the value chart,
  # I want to be told where the benchmarks are drawn, the series named as the
  # switch names it, "% (TTWROR)",
  # so that I do not take the missing lines for a failure.
  #
  # Acceptance criteria:
  # - The value chart draws no benchmark, in the picture, its legend or its
  #   table, and says so once, under the chart, at every level: a chip of a
  #   benchmark over a chart without its line says why (#1358).
  # - The TTWROR lines of a level say the same of theirs: the benchmarks stand
  #   over the scope's own line, at Total.
  # - The form sent with nothing ticked clears the choice.
  test "the value chart draws no benchmark and says where they are drawn",
       %{conn: conn} = world do
    hint = "[data-role='benchmark-value-hint']"
    note = "Benchmarks are drawn in the % (TTWROR) view only — they have no value in EUR."

    values = section!(%{"mode" => "value", "level" => "total"})
    total = open(conn, choosing(values, [world.bench]))
    assert texts(total, hint) == [note]
    assert texts(total, "#{@figure} [class*='chart-benchmark']") == []
    assert texts(total, @legend) == []
    refute "Bench ETF %" in texts(total, "[data-role='perf-summary-table'] th")

    stacked = section!(%{"mode" => "value", "level" => "category"})
    stack = open(conn, choosing(stacked, [world.bench]))
    assert texts(stack, hint) == [note]

    lines = section!(%{"level" => "category"})

    assert conn
           |> open(choosing(lines, [world.bench]))
           |> texts("[data-role='benchmark-lines-hint']") == [
             "Benchmarks are drawn over the view's own line, at the level Total without a filter."
           ]

    german = open(in_language(conn, "de"), choosing(values, [world.bench]))

    assert texts(german, hint) == [
             "Benchmarks werden nur in der Ansicht % (TTWROR) gezeichnet — sie haben keinen Wert in EUR."
           ]

    chosen = get(conn, choosing(values, [world.bench]))
    cleared = open(recycle(chosen), values <> "?benchmark[]=")
    refute has_element?(cleared, @card)
    assert texts(cleared, @chips) == []
  end

  # User story (#572, UX-DR13; S40 V2, ADR-0046's amendment of 2026-12-12):
  # As a local portfolio maintainer comparing against an index whose history
  # starts after my first deposit, in the language I read,
  # I want the card to say from which day the comparison runs and what it
  # leaves out,
  # so that a shorter benchmark history never reads as a shorter portfolio.
  #
  # Acceptance criteria:
  # - A late benchmark's row says from which close it is compared, the one the
  #   ⓘ names (#1609), and how many flows until then enter through the opening
  #   value; one without a close before the last flow covers no window, and its
  #   delta is a dash.
  # - The portfolio stood at +5 % on the late one's first close. The pointer
  #   and the card read the benchmark's own return since that close, the
  #   API's, +10.0 %, not the height it is drawn at, +15.5 %.
  # - The card's ⓘ names that first close.
  test "a German page says from when a late benchmark is compared, and that one covers nothing",
       %{conn: conn} = world do
    put_quotes!(world.held, [{day(-16), "105"}])
    late = benchmark!("Late Bench", [{15, "50"}, {1, "55"}])
    silent = benchmark!("Silent Bench", [{0, "10"}])

    assert %{"benchmark_return" => own} = read("security:#{late.id}")["bought_once"]
    assert signed_percent(own) == "+10.0%"

    page = open(in_language(conn, "de"), choosing(section!(), [late, silent]))
    assert text(page, @card) =~ "Benchmark-Vergleich (1J)"

    assert rows(page, "[data-role='benchmark-coverage']") == [
             "ab dem ersten Kurs am #{german_day(15)}: 1 Fluss bis dahin geht über den Anfangswert ein",
             "kein abgedecktes Fenster — 2 Flüsse vor dem ersten bepreisten Tag der Benchmark"
           ]

    assert List.last(rows(page, "[data-role='benchmark-delta']")) == "—"
    assert hd(rows(page, "[data-role='benchmark-bought-once']")) =~ ~r/ \+10,0$/

    assert last_day(page) =~ "Late Bench +10,0\u00a0% seit #{german_day(15)}"

    assert text(page, "#tip-benchmark") =~
             "Late Bench wird einmal zu seinem ersten Kurs am #{german_day(15)} gekauft"
  end

  defp german_day(days), do: Format.date(day(-days), "de")

  # User story (I17; ADR-0046, amended 2026-11-04):
  # As a local portfolio maintainer reading "was it worth it" under a view,
  # I want the fees and taxes on the card to be the ones this view's accounts
  # paid in the section's period,
  # so that they stand beside the difference they belong to.
  #
  # Acceptance criteria:
  # - The figures are the read's `costs_paid` for the same view and period:
  #   4.20 + 1,250.00 and 1.30 + 10.00 - 2.00. The fee of 400 days ago is
  #   outside the section's year, the one of another account outside the view.
  # - A fee in USD without a rate on its day is in neither sum and named.
  # - The ⓘ speaks of the accounts in this view.
  # - From the first booking on, the old fee is in the sum.
  test "the costs are what the view's accounts paid in the section's period",
       %{conn: conn} = world do
    deposit!(world, "2000", day(-12))
    trade = [quantity: "1", price: "100", date: day(-8), fees: "4.20", taxes: "1.30"]
    buy!(world, world.held, trade)

    for {type, amount, days} <- [
          {"fee", "3.00", 400},
          {"fee", "1250.00", 5},
          {"tax", "10.00", 4},
          {"tax_refund", "2.00", 3}
        ],
        do: book_cash!(world, type, amount, day(-days))

    dollar = %{world | cash: cash!(world.portfolio, "Dollar Cash", "USD")}
    put_rate!("USD", rate_day(), "1.25")
    book_cash!(dollar, "deposit", "500", day(-20), currency_code: "USD")
    book_cash!(dollar, "fee", "7.00", day(-5), currency_code: "USD")

    other = %{world | cash: cash!(world.portfolio, "Other Cash", "EUR")}
    deposit!(other, "100", day(-20))
    book_cash!(other, "fee", "6.00", day(-5))

    view = view_over!([world.depot], [world.cash, dollar.cash])
    of_view = "/views/#{view.id}"

    assert %{"fees" => "1257.2"} = read("rate:0.02", of_view, "max")["costs_paid"]
    assert %{"fees" => "1260.2"} = read("rate:0.02")["costs_paid"]

    assert %{
             "fees" => "1254.2",
             "taxes" => "9.3",
             "excluded" => %{"count" => 1, "currencies" => ["USD"]}
           } = read("rate:0.02", of_view)["costs_paid"]

    section = section!()
    page = open(conn, choosing(section, ["2"], [{"scope", view.id}]))

    assert heard(page, "[data-role='benchmark-costs'] .figure-grid__cell") ==
             ["Fees EUR 1,254.20", "Taxes EUR 9.30"]

    assert text(page, "[data-role='benchmark-costs-excluded']") ==
             "1 cost in USD has no stored rate on its booking day and is not included."

    assert text(page, "#tip-benchmark") =~
             "paid in the same period from the cash accounts in this view"

    page = open(conn, choosing(section, ["2"], [{"scope", view.id}, {"period", "max"}]))
    assert hd(heard(page, "[data-role='benchmark-fees']")) == "Fees EUR 1,257.20"
  end

  # User story (#1416, B2; ADR-0046's amendment of 2026-11-07, point 3;
  # ADR-0058 F5; board 02 ①, Q1 A):
  # As the operator who holds the fund I want to compare with,
  # I want the section's "Benchmark…" to offer the flagged benchmarks first and
  # then the securities I hold today,
  # so that I tick my own fund and see the comparison drawn with it, without
  # flagging it reference-only.
  #
  # Acceptance criteria:
  # - The held fund ticked and applied is a chip, a comparison row, a legend
  #   entry, and ticked in the picker.
  # - The row's delta is the read's for the same benchmark and period.
  test "a held fund ticked in the picker is drawn and compared", %{conn: conn} = world do
    section = section!()
    page = open(conn, section)
    assert groups(page) == [{"Benchmarks", ["Bench ETF"]}, {"In holdings", ["World ETF"]}]

    ticked = "security:#{world.held.id}"
    applied = page |> form(@form, %{"benchmark" => [ticked]}) |> submit_form(conn)
    page = open(recycle(applied), section <> "?" <> applied.query_string)

    assert texts(page, @chips) == ["World ETF"]
    assert rows(page, ".benchmark-row__name") == ["World ETF"]
    assert texts(page, "#{@legend} li") == legend(["World ETF"])
    assert attribute(page, "#{@form} input[checked]", "value") == ticked

    assert heard(page, "#{@card} [data-role='benchmark-delta']") == [delta(read(ticked))]
  end

  # User story (#1416, B2; ADR-0058 F5; the closing act, UAT-13's rule):
  # As the operator who opens the picker with a choice in the address,
  # I want what I chose found and ticked in it, each security once and told
  # from its twin,
  # so that Apply keeps what I had.
  #
  # Acceptance criteria:
  # - The flagged ones stand first, one that is also held only there; then the
  #   held ones; a third group holds the chosen one neither offers.
  # - Two held funds of one name carry what tells them apart.
  # - The form sends the chosen ones' order along, so they keep it, and the
  #   chips show it.
  # - The picker is the disclosure the shell keeps open across a load.
  test "the picker offers each security once and keeps the address's order",
       %{conn: conn} = world do
    buy!(world, world.bench, quantity: "1", price: "50", date: day(-20))
    watched = fund!("Watched Fund", [{20, "10"}, {1, "11"}])

    for isin <- ["XSBENCHPK014", "XSBENCHPK022"] do
      twin = fund!("Twin Fund", [{20, "10"}], isin: isin)
      buy!(world, twin, quantity: "1", price: "10", date: day(-20))
    end

    page = open(conn, choosing(section!(), [watched, world.bench]))

    assert groups(page) == [
             {"Benchmarks", ["Bench ETF"]},
             {"In holdings",
              ["Twin Fund · XSBENCHPK014", "Twin Fund · XSBENCHPK022", "World ETF"]},
             {"Other", ["Watched Fund"]}
           ]

    [bench, other] = Enum.map([world.bench, watched], &"security:#{&1.id}")

    assert page |> document() |> Floki.find("#{@form} input[checked]") |> Floki.attribute("value") ==
             [bench, other]

    assert attribute(page, "#{@form} [name='benchmark_order']", "value") == "#{other},#{bench}"
    assert texts(page, @chips) == ["Watched Fund", "Bench ETF"]
    picker = "details#dashboard-benchmark-picker[phx-hook='DisclosureState']"
    assert has_element?(page, "#{picker} #{@form}")

    german = open(in_language(conn, "de"), choosing(section!(), [watched]))
    assert Enum.map(groups(german), &elem(&1, 0)) == ["Benchmarks", "Im Bestand", "Weitere"]
    assert text(german, @form) =~ "Fester Zins"
  end

  # User story (ADR-0050 §12):
  # As the operator whose chosen benchmark was merged into another security,
  # I want the section to compare with the one its history lives on in now,
  # and to be told,
  # so that the comparison neither vanishes silently nor swaps behind my back.
  #
  # Acceptance criteria:
  # - A choice naming the merged-away security compares with its survivor, as
  #   chip, row and line, at the end of a chain of merges too, and once where
  #   both are chosen.
  # - The section says so, with the survivor's name and the merge's day, until
  #   the choice is applied again, which names the survivor.
  # - Without a merge behind it the section says nothing of one.
  test "a benchmark merged away compares with its survivor and says so", %{conn: conn} = world do
    note = "[data-role='benchmark-merged']"
    [first, second] = for _ <- 1..2, do: benchmark!("Chain ETF", [{20, "50"}, {1, "55"}])
    merge_security!(first, second)
    last = benchmark!("Chain ETF", [{20, "50"}, {1, "55"}])
    merge_security!(second, last)

    section = section!()
    page = open(conn, choosing(section, [first, last]))
    assert texts(page, @chips) == ["Chain ETF"]
    assert rows(page, ".benchmark-row__name") == ["Chain ETF"]
    assert texts(page, "#{@legend} li") == legend(["Chain ETF"])

    assert text(page, note, sep: "") =~
             "The benchmark named a security that was merged into “Chain ETF” on " <>
               "#{Format.date(day(0))}; the comparison now uses it."

    assert attribute(page, "#{@form} [name='benchmark_order']", "value") ==
             "security:#{last.id}"

    refute conn |> open(choosing(section, [world.bench])) |> has_element?(note)
  end

  # The picker's groups, each with the securities it offers.
  defp groups(page) do
    form = page |> element(@form) |> document()

    for label <- Floki.find(form, ".bm-groups__label") do
      [id] = Floki.attribute(label, "id")
      {text(label), texts(form, "[aria-labelledby='#{id}'] label")}
    end
  end
end
