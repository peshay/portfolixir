defmodule PortfolixirWeb.PortfolioBenchmarkLiveTest do
  # The benchmark comparison on Wealth (/portfolio): the picker, the lines on
  # the chart and the card beside the key figures, against
  # GET /api/v1/performance/benchmark. What of a choice is kept is
  # plugs/benchmark_scope_test.exs; which name is a benchmark, where a late
  # one's line starts and a dashboard's section are
  # dashboard/widgets/performance_section_test.exs; the picker's layout, and
  # that it stays open while the page loads,
  # test/browser/benchmark_picker_layout_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      deposit!: 3,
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
      document: 1,
      open: 2,
      signed_percent: 1,
      text: 1,
      text: 2,
      texts: 2,
      texts: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  @card "#kpi-benchmark"
  @chips "[data-role='benchmark-active'] [data-role='benchmark-chip']"
  @legend "[data-role='benchmark-legend']"
  @form "[data-role='benchmark-form']"

  # The instance on loopback, where the browser labels every request it sends,
  # so a choice made by following the page's own links is remembered (H41).
  setup %{conn: conn}, do: %{conn: %{conn | host: "localhost"}}

  # 1,000 EUR paid in 20 days ago and put into a fund at 100, 500 EUR more ten
  # days ago; the fund closed at 120 yesterday, so the 1,500 are 1,700. The
  # flagged benchmark rose from 50 to 55.
  setup do
    world = base_world()
    held = fund!("World ETF", [{20, "100"}, {1, "120"}])
    deposit!(world, "1000", days_ago(20))
    buy!(world, held, quantity: "10", price: "100", date: days_ago(20))
    deposit!(world, "500", days_ago(10))

    Map.merge(world, %{held: held, bench: benchmark!("Bench ETF", [{20, "50"}, {1, "55"}])})
  end

  defp days_ago(days), do: Date.add(Clock.today(), -days)

  # A security and its closes, each as `{days ago, close}`.
  defp fund!(name, closes, attrs \\ []) do
    security = create_security!([name: name, ticker: nil] ++ attrs)
    put_quotes!(security, Enum.map(closes, fn {days, close} -> {days_ago(days), close} end))
    security
  end

  defp benchmark!(name, closes) do
    fund = fund!(name, closes)
    {:ok, flagged} = Catalog.update_security(Actor.owner_ui(), fund, %{is_benchmark: true})
    flagged
  end

  # Wealth's address with these benchmarks chosen: securities, and a rate in
  # percent.
  defp choosing(benchmarks, params \\ []) do
    pairs =
      Enum.map(benchmarks, fn
        %{id: id} -> {"benchmark[]", "security:#{id}"}
        rate -> {"benchmark_rate", rate}
      end)

    "/portfolio?" <> URI.encode_query(params ++ pairs)
  end

  # The comparison over the page's own default period, for every portfolio or
  # for a view.
  defp read(benchmark, scope \\ "", period \\ "1y") do
    api_data("/api/v1#{scope}/performance/benchmark", %{
      "benchmark" => benchmark,
      "period" => period
    })
  end

  defp in_language(conn, locale), do: put_preference_cookie(conn, "portfolixir_locale", locale)

  # A part of each comparison's row, in the rows' order.
  defp rows(page, part), do: texts(page, "#{@card} [data-role='benchmark-row'] #{part}")

  defp legend(names), do: ["Portfolio (TTWROR)" | Enum.map(names, &(&1 <> " · bought once"))]

  # What the pointer shows on the chart's last day.
  defp last_day(page) do
    [{"script", _attributes, payload}] =
      page |> document() |> Floki.find("#performance-figure script[data-chart-payload]")

    payload |> Enum.join() |> Jason.decode!() |> Map.fetch!("points") |> List.last() |> Enum.at(1)
  end

  # User story (#572, ADR-0046 §4):
  # As a local portfolio maintainer asking whether the effort was worth it,
  # I want to pick up to two benchmarks on the Wealth page and see them as an
  # overlay on the performance chart and as a comparison block next to
  # TTWROR/IRR, remembered on my next visit,
  # so that the answer is on the screen and not only over the API.
  #
  # Acceptance criteria:
  # - The card has a row for each benchmark: the savings plan's delta as the
  #   figure, the bought-once pair and the money-weighted pair, all as GET
  #   /api/v1/performance/benchmark answers them. Twenty days are a short
  #   window, so that pair is the MWR's (ADR-0034 §2).
  # - The chart draws a line for each, names both in its accessible name, its
  #   legend and its table, and the pointer reads the benchmark's return. One
  #   that covers the period names no first close (S40 V2).
  # - The picker shows what is chosen, the rate as a percentage.
  # - While the walk runs the card says so and nothing about costs.
  # - Another period compares again; the next visit has the choice still.
  test "two benchmarks are drawn on the chart and compared on the card", %{conn: conn} = world do
    names = ["Bench ETF", "2.00 % p.a."]
    path = choosing([world.bench, "2"])

    first = conn |> get(path) |> html_response(200)
    assert text(first, "#{@card} [aria-busy='true']") == "computing"
    assert texts(first, "[data-role='benchmark-costs']") == []

    page = open(conn, path)
    reads = Enum.map(["security:#{world.bench.id}", "rate:0.02"], &read/1)

    # 1,000 at 50 and 500 at 50 are 30 units, 1,650 at 55, against 1,700.
    assert hd(reads)["savings_plan"]["end_value_delta"] == "50"

    assert text(page, @card) =~ "Benchmark comparison (1Y)"
    assert rows(page, ".benchmark-row__name") == names

    assert rows(page, "[data-role='benchmark-delta']") ==
             Enum.map(reads, &"savings plan: #{delta(&1)} EUR")

    assert rows(page, "[data-role='benchmark-bought-once']") ==
             Enum.map(reads, &"bought once: #{pair(&1["bought_once"], "ttwror", "return")}")

    assert rows(page, "[data-role='benchmark-irr']") ==
             Enum.map(reads, &"MWR: #{pair(&1["savings_plan"], "mwr", "mwr")}")

    assert rows(page, "[data-role='benchmark-coverage']") == []
    assert texts(page, "[data-role='benchmark-late-basis']") == []

    assert texts(page, @chips) == names
    assert attribute(page, "#{@form} [name='benchmark_rate']", "value") == "2"
    assert texts(page, "#{@legend} li") == legend(names)
    assert Enum.take(texts(page, "[data-role='perf-summary-table'] th"), -2) == names

    assert attribute(page, "#performance-figure svg[role='img']", "aria-label") ==
             "Cumulative TTWROR over time · benchmarks: Bench ETF, 2.00 % p.a."

    for n <- 1..2, do: assert(has_element?(page, "#performance-figure svg .chart-benchmark-#{n}"))
    assert last_day(page) =~ "· Bench ETF +10.0% ·"
    refute last_day(page) =~ "since"

    render_click(page, "select_period", %{"period" => "ytd"})
    assert text(page, @card) =~ "Benchmark comparison (YTD)"
    assert rows(page, ".benchmark-row__name") == names

    again = conn |> get(path) |> recycle() |> open("/portfolio")
    assert rows(again, ".benchmark-row__name") == names
  end

  defp delta(read),
    do: Format.signed_decimal(Decimal.new(read["savings_plan"]["end_value_delta"]), 2)

  defp pair(read, portfolio, benchmark) do
    signed_percent(read["portfolio_#{portfolio}"]) <>
      " vs " <> signed_percent(read["benchmark_#{benchmark}"])
  end

  # User story (UX-DR26; #1366, amendment D-A4, board 07 ③):
  # As the operator with a benchmark chosen, reading the value chart,
  # I want to be told where the benchmarks are drawn, the series named as the
  # switch names it, "% (TTWROR)",
  # so that I do not take the missing lines for a failure.
  #
  # Acceptance criteria:
  # - The value chart draws no benchmark, in the picture, its legend or its
  #   table, and says so once: under the chart at Total, behind the basis
  #   line's ⓘ in the stack.
  # - The form sent with nothing ticked clears the choice.
  test "the value chart draws no benchmark and says where they are drawn",
       %{conn: conn} = world do
    hint = "[data-role='benchmark-value-hint']"
    note = "Benchmarks are drawn in the % (TTWROR) view only — they have no value in EUR."

    total = open(conn, choosing([world.bench], [{"level", "total"}]))
    assert texts(total, hint) == [note]
    assert texts(total, "#performance-figure [class*='chart-benchmark']") == []
    assert texts(total, @legend) == []
    refute "Bench ETF" in texts(total, "[data-role='perf-summary-table'] th")

    stack = open(conn, choosing([world.bench], [{"level", "category"}]))
    assert texts(stack, hint) == [note]

    assert text(stack, "[data-role='stack-basis'] [data-role='section-info'] [role='tooltip']") =~
             note

    german = open(in_language(conn, "de"), choosing([world.bench], [{"level", "total"}]))

    assert texts(german, hint) == [
             "Benchmarks werden nur in der Ansicht % (TTWROR) gezeichnet — sie haben keinen Wert in EUR."
           ]

    chosen = get(conn, choosing([world.bench]))
    cleared = open(recycle(chosen), "/portfolio?benchmark[]=")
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
  # - A late benchmark's row says from which day it is compared and how many
  #   flows enter through the opening value; one without a close before the
  #   last flow covers no window, and its delta is a dash.
  # - The portfolio stood at +5 % on the late one's first close. The pointer
  #   and the card read the benchmark's own return since that close, the
  #   API's, +10.0 %, not the height it is drawn at, +15.5 %.
  # - The card's ⓘ names that first close, and does not claim that the
  #   benchmark was held throughout.
  test "a benchmark that starts late or covers nothing says so in both languages",
       %{conn: conn} = world do
    put_quotes!(world.held, [{days_ago(16), "105"}])
    late = benchmark!("Late Bench", [{15, "50"}, {1, "55"}])
    silent = benchmark!("Silent Bench", [{0, "10"}])
    path = choosing([late, silent])

    assert %{"benchmark_return" => own} = read("security:#{late.id}")["bought_once"]
    assert signed_percent(own) == "+10.0%"

    table = [
      # {locale, the card's title, each row's coverage, its delta, the bought-once pair of the
      #  late one, the pointer, the ⓘ's lines}
      {"en", "Benchmark comparison (1Y)",
       [
         "from #{days_ago(14)} — 1 earlier flow enters through the opening value",
         "no covered window — 2 flows before the benchmark's first priced day"
       ], ~r/^savings plan: —$/, ~r/^bought once: \S+ vs \+10\.0%$/,
       "Late Bench +10.0% since #{days_ago(15)}",
       [
         "or from its first close where that is later",
         "Late Bench is bought once on its first close, #{days_ago(15)}, later than the period's start."
       ]},
      {"de", "Benchmark-Vergleich (1J)",
       [
         "ab #{german_day(14)} — 1 früherer Fluss geht über den Anfangswert ein",
         "kein abgedecktes Fenster — 2 Flüsse vor dem ersten bepreisten Tag der Benchmark"
       ], ~r/^Sparplan: —$/, ~r/^Einmalanlage: \S+ vs\. \+10,0%$/,
       "Late Bench +10,0% seit #{german_day(15)}",
       ["Late Bench wird einmal zu seinem ersten Kurs am #{german_day(15)} gekauft"]}
    ]

    for {locale, title, coverage, silent_delta, late_pair, pointer, basis} <- table do
      page = open(in_language(conn, locale), path)

      assert text(page, @card) =~ title, locale
      assert {locale, rows(page, "[data-role='benchmark-coverage']")} == {locale, coverage}
      assert List.last(rows(page, "[data-role='benchmark-delta']")) =~ silent_delta, locale
      assert hd(rows(page, "[data-role='benchmark-bought-once']")) =~ late_pair, locale
      assert last_day(page) =~ pointer, locale
      for line <- basis, do: assert(text(page, "#tip-benchmark") =~ line, locale)
      refute text(page, "#tip-benchmark") =~ "held throughout"
    end
  end

  defp german_day(days), do: Format.date(days_ago(days), "de")

  # User story (I17; ADR-0046, amended 2026-11-04; board
  # ux-design-2026-11-04-sprint24/02, variant A):
  # As a local portfolio maintainer reading "was it worth it",
  # I want one line under the rows with the fees and taxes my portfolio paid in
  # the same period, and what of them it could not convert,
  # so that I see how large the frictionless benchmark's advantage was, and a
  # missing rate never reads as a smaller cost.
  #
  # Acceptance criteria:
  # - The line stands once, under the rows, with the read's `costs_paid` for
  #   the same scope and period: 4.20 + 1,250.00 and 1.30 + 10.00 - 2.00. The
  #   fee of 400 days ago is outside the page's year.
  # - A fee in USD without a rate on its day is in neither sum and named. A
  #   view that holds only the account in EUR has none to name.
  # - The ⓘ says which costs were summed for the scope, at which rate, and that
  #   the return the money would have earned is not in them.
  # - No remainder is called "selection and timing" (the amendment's point 4).
  test "the costs line states the period's fees and taxes once, for the scope on the page",
       %{conn: conn} = world do
    deposit!(world, "2000", days_ago(12))
    trade = [quantity: "1", price: "100", date: days_ago(8), fees: "4.20", taxes: "1.30"]
    buy!(world, world.held, trade)

    for {type, amount, days} <- [
          {"fee", "3.00", 400},
          {"fee", "1250.00", 5},
          {"tax", "10.00", 4},
          {"tax_refund", "2.00", 3}
        ],
        do: book_cash!(world, type, amount, days_ago(days))

    dollar = %{world | cash: cash!(world.portfolio, "Dollar Cash", "USD")}
    put_rate!("USD", rate_day(), "1.25")
    book_cash!(dollar, "deposit", "500", days_ago(20), currency_code: "USD")
    book_cash!(dollar, "fee", "7.00", days_ago(5), currency_code: "USD")

    view = view_over!([world.depot], [world.cash])
    assert %{"fees" => "1257.2"} = read("rate:0.02", "", "max")["costs_paid"]

    table = [
      # {locale, view on the page, the line, what the ⓘ says of it}
      {"en", nil,
       "Paid in the period: fees\u00a01,254.20 EUR · taxes\u00a09.30 EUR; the benchmark pays none. " <>
         "1 cost in USD has no stored rate on its booking day and is not included.",
       "Paid in the period: the fees and taxes booked in the same period across all portfolios, converted at their booking day's rate; refunds reduce the taxes. Not included is the return the money paid would otherwise have earned."},
      {"en", view,
       "Paid in the period: fees\u00a01,254.20 EUR · taxes\u00a09.30 EUR; the benchmark pays none.",
       "Paid in the period: the fees and taxes paid in the same period from the cash accounts in this view, converted at their booking day's rate; refunds reduce the taxes. Not included is the return the money paid would otherwise have earned."},
      {"de", nil,
       "Im Zeitraum gezahlt: Gebühren\u00a01.254,20 EUR · Steuern\u00a09,30 EUR — die Benchmark zahlt keine. " <>
         "1 Kostenposten in USD ohne gespeicherten Kurs am Buchungstag ist nicht enthalten.",
       "Gezahlt im Zeitraum: die Gebühren und Steuern, die im selben Zeitraum über alle Portfolios gebucht wurden, umgerechnet zum Kurs ihres Buchungstags; Erstattungen mindern die Steuern. Nicht enthalten ist der Ertrag, den das gezahlte Geld sonst erwirtschaftet hätte."},
      {"de", view,
       "Im Zeitraum gezahlt: Gebühren\u00a01.254,20 EUR · Steuern\u00a09,30 EUR — die Benchmark zahlt keine.",
       "Gezahlt im Zeitraum: die Gebühren und Steuern, die im selben Zeitraum von den Verrechnungskonten dieser Ansicht gezahlt wurden, umgerechnet zum Kurs ihres Buchungstags; Erstattungen mindern die Steuern. Nicht enthalten ist der Ertrag, den das gezahlte Geld sonst erwirtschaftet hätte."}
    ]

    for {locale, view, line, info} <- table do
      row = {locale, view && "view"}
      scope = if view, do: "/views/#{view.id}", else: ""

      for benchmark <- ["rate:0.02", "security:#{world.bench.id}"],
          do:
            assert(%{"fees" => "1254.2", "taxes" => "9.3"} = read(benchmark, scope)["costs_paid"])

      params = if view, do: [{"view", view.id}], else: []
      page = open(in_language(conn, locale), choosing([world.bench, "2"], params))

      assert {row, length(rows(page, ".benchmark-row__name"))} == {row, 2}
      costs = "[data-role='benchmark-costs']"
      assert {row, texts(page, costs, sep: "")} == {row, [line]}
      assert {row, texts(page, "#{@card} > #{costs}", sep: "")} == {row, [line]}
      assert text(page, "#tip-benchmark") =~ info, inspect(row)
      refute render(page) =~ ~r/selection and timing|Auswahl und Timing/i, inspect(row)
    end
  end

  # User story (#1416, B2; ADR-0046's amendment of 2026-11-07, point 3;
  # ADR-0058 F5; board 02 ①, Q1 A):
  # As the operator who holds the fund I want to compare with,
  # I want Holdings' "Benchmark…" to offer the flagged benchmarks first and
  # then the securities I hold today,
  # so that I tick my own fund and see the comparison drawn with it, without
  # flagging it reference-only.
  #
  # Acceptance criteria:
  # - The held fund ticked and applied is a chip, a comparison row, a legend
  #   entry, and ticked in the picker.
  # - The row's delta is the read's for the same benchmark and period.
  test "a held fund ticked in the picker is drawn and compared", %{conn: conn} = world do
    page = open(conn, "/portfolio")
    assert groups(page) == [{"Benchmarks", ["Bench ETF"]}, {"In holdings", ["World ETF"]}]

    ticked = "security:#{world.held.id}"
    applied = page |> form(@form, %{"benchmark" => [ticked]}) |> submit_form(conn)
    page = open(recycle(applied), "/portfolio?" <> applied.query_string)

    assert texts(page, @chips) == ["World ETF"]
    assert rows(page, ".benchmark-row__name") == ["World ETF"]
    assert texts(page, "#{@legend} li") == legend(["World ETF"])
    assert attribute(page, "#{@form} input[checked]", "value") == ticked

    assert rows(page, "[data-role='benchmark-delta']") ==
             ["savings plan: #{delta(read(ticked))} EUR"]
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
    buy!(world, world.bench, quantity: "1", price: "50", date: days_ago(20))
    watched = fund!("Watched Fund", [{20, "10"}, {1, "11"}])

    for isin <- ["DE000TWIN011", "LU000TWIN022"] do
      twin = fund!("Twin Fund", [{20, "10"}], isin: isin)
      buy!(world, twin, quantity: "1", price: "10", date: days_ago(20))
    end

    page = open(conn, choosing([watched, world.bench]))

    assert groups(page) == [
             {"Benchmarks", ["Bench ETF"]},
             {"In holdings",
              ["Twin Fund · DE000TWIN011", "Twin Fund · LU000TWIN022", "World ETF"]},
             {"Other", ["Watched Fund"]}
           ]

    [bench, other] = Enum.map([world.bench, watched], &"security:#{&1.id}")

    assert page |> document() |> Floki.find("#{@form} input[checked]") |> Floki.attribute("value") ==
             [bench, other]

    assert attribute(page, "#{@form} [name='benchmark_order']", "value") == "#{other},#{bench}"
    assert texts(page, @chips) == ["Watched Fund", "Bench ETF"]
    assert has_element?(page, "details#benchmark-picker[phx-hook='DisclosureState'] #{@form}")

    german = open(in_language(conn, "de"), choosing([watched]))
    assert Enum.map(groups(german), &elem(&1, 0)) == ["Benchmarks", "Im Bestand", "Weitere"]
    assert text(german, @form) =~ "Fester Zins"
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
