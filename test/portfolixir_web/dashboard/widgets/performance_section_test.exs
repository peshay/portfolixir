defmodule PortfolixirWeb.Dashboard.Widgets.PerformanceSectionTest do
  # The section „Performance“, drawn without a page, as Wealth and a dashboard
  # draw it, and the benchmark card beside Wealth's key figures. That Wealth
  # hands the card its period, its view and the comparisons the API answers is
  # test/portfolixir_web/live/portfolio_benchmark_live_test.exs; that a
  # dashboard takes its benchmarks from the address,
  # test/portfolixir_web/live/dashboard_holdings_widgets_test.exs.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.Assertions, only: [assert_decimal: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      buy!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quote!: 3,
      put_quotes!: 2,
      view_over!: 2
    ]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      chart_payload: 2,
      classes: 2,
      document: 1,
      text: 1,
      text: 2,
      texts: 2,
      texts: 3
    ]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.PerformanceSection

  @year %{start_date: ~D[2025-01-01], end_date: ~D[2025-12-31]}

  # An answer of `Benchmark.compare/3`, without its series: a fund quoted all
  # year, nothing left out and nothing paid. `over` says what differs.
  defp comparison(over \\ %{}) do
    Map.merge(
      %{
        benchmark: %{kind: :security, name: "Bench ETF"},
        base_currency: "EUR",
        requested_window: @year,
        window: Map.put(@year, :rebase_day, ~D[2024-12-31]),
        excluded_flows: [],
        bought_once: %{portfolio_ttwror: Decimal.new("0.2"), benchmark_return: Decimal.new("0.1")},
        savings_plan: %{
          end_value_delta: Decimal.new("50"),
          portfolio_irr: Decimal.new("0.21"),
          benchmark_irr: Decimal.new("0.11"),
          portfolio_mwr: Decimal.new("0.04"),
          benchmark_mwr: Decimal.new("0.03"),
          portfolio_mwr_reason: nil,
          benchmark_mwr_reason: nil
        },
        costs_paid: %{
          fees: Decimal.new(0),
          taxes: Decimal.new(0),
          excluded: %{count: 0, currencies: []}
        }
      },
      Map.new(over)
    )
  end

  # What a benchmark first closed on `first_close` covers of the year: the days
  # after it, or none without a close.
  defp late_window(first_close) do
    %{
      start_date: first_close && Date.add(first_close, 1),
      end_date: @year.end_date,
      rebase_day: first_close
    }
  end

  # The benchmark card over the last year, across all portfolios.
  defp card(comparisons, assigns \\ []) do
    render_component(
      &PerformanceSection.benchmark_card/1,
      Keyword.merge([comparisons: comparisons, computing: false, period_label: "1Y"], assigns)
    )
  end

  # User story (#1149):
  # As the operator reading the period's badge,
  # I want the return and the money each in the tone of the figure it prints,
  # so that a flat period does not read as a gain, and a loss of money beside a
  # positive return reads as a loss.
  #
  # Acceptance criteria:
  # - A figure that reads zero carries no sign and is `is-flat`; the badge's
  #   own tone is the return's, the money's is its own.
  test "the badge's return and money are toned by the figure as it reads" do
    for {ttwror, result, badge, return, money, amount} <- [
          {"0.000004", "0.004", "is-flat", "0.0%", "is-flat", "0.00 EUR"},
          {"-0.000004", "-0.004", "is-flat", "0.0%", "is-flat", "0.00 EUR"},
          {"0.05", "-12.5", "is-positive", "+5.0%", "is-negative", "-12.50 EUR"}
        ] do
      html =
        render_component(&PerformanceSection.badge/1,
          period_label: "1Y",
          performance: %{
            ttwror: Decimal.new(ttwror),
            result: Decimal.new(result),
            base_currency: "EUR"
          }
        )

      drawn =
        {classes(html, "[data-role='period-badge']"), text(html, "strong"),
         classes(html, "[data-role='period-badge-money']"),
         text(html, "[data-role='period-badge-money']")}

      assert {result, drawn} == {result, {["perf-badge", badge], return, [money], amount}}
    end
  end

  # User story (#572, ADR-0046 §4; #1416, ADR-0058 F5):
  # As the operator whose address or cookie names what I compare with,
  # I want each name resolved as the API resolves it, and one that is no
  # benchmark left out,
  # so that the picker shows what is compared and nothing else.
  #
  # Acceptance criteria:
  # - A security with a stored quote is a benchmark, flagged or not; one
  #   without a quote or unknown is none.
  # - A rate inside the comparison's bounds is one.
  # - The first two are taken, in their order.
  test "a chosen benchmark is a security with a quote or a rate, two at most" do
    [quoted, second, third] =
      for name <- ["Quoted Fund", "Second Fund", "Third Fund"] do
        security = create_security!(name: name)
        put_quote!(security, ~D[2026-01-05], "10")
        "security:#{security.id}"
      end

    unquoted = "security:#{create_security!(name: "Unquoted Fund").id}"

    for {selectors, benchmarks} <- [
          {[quoted], ["Quoted Fund"]},
          {[unquoted, second], ["Second Fund"]},
          {["security:9223372036854775807", "security:x", "bogus", "rate:0.02"], ["2.00 % p.a."]},
          {["rate:10.000001", "rate:x"], []},
          {["rate:-0.025", quoted, second], ["-2.50 % p.a.", "Quoted Fund"]},
          {[third, unquoted, second, quoted], ["Third Fund", "Second Fund"]},
          {nil, []}
        ] do
      resolved = PerformanceSection.resolve_benchmarks(selectors)

      assert {selectors, Enum.map(resolved, &PerformanceSection.benchmark_name/1)} ==
               {selectors, benchmarks}
    end
  end

  # User story (S40 V2; ADR-0046's amendment of 2026-12-12, point 1):
  # As the operator comparing two lines,
  # I want a late benchmark drawn from the portfolio's level on its first close,
  # so that the lines compare from that day while the tooltip prints the
  # benchmark's own return.
  #
  # Acceptance criteria:
  # - Each point carries the drawn level, (1 + 0.05) x (1 + 0.1) - 1 = 0.155,
  #   and beside it the benchmark's return, 0.1, which the line does not read.
  # - The value series draws no benchmark: a return has no amount.
  test "a late benchmark's line starts at the portfolio's level, its points keep its return" do
    series = [
      %{date: ~D[2025-11-27], cumulative_ttwror: Decimal.new("0.02")},
      %{date: ~D[2025-11-28], cumulative_ttwror: Decimal.new("0.05")},
      %{date: ~D[2025-12-31], cumulative_ttwror: Decimal.new("0.155")}
    ]

    comparison = %{
      benchmark: %{kind: :security, name: "Late Bench"},
      requested_window: %{start_date: ~D[2025-10-01]},
      window: %{start_date: ~D[2025-11-29], rebase_day: ~D[2025-11-28]},
      bought_once: %{
        series: [
          %{date: ~D[2025-11-29], cumulative_return: Decimal.new("0")},
          %{date: ~D[2025-12-31], cumulative_return: Decimal.new("0.1")}
        ]
      }
    }

    assert [%{label: "Late Bench", points: points}] =
             PerformanceSection.benchmark_overlays("ttwror", [comparison], series)

    assert Enum.map(points, &{&1.date, &1.value}) ==
             [{~D[2025-11-29], 5.0}, {~D[2025-12-31], 15.5}]

    for {point, level, return} <- Enum.zip([points, ["0.05", "0.155"], ["0", "0.1"]]) do
      assert_decimal(point.fraction, level)
      assert_decimal(point.cumulative_return, return)
    end

    assert PerformanceSection.benchmark_overlays("value", [comparison], series) == []
  end

  # User story (ADR-0046 §4; ADR-0034 §2; #1149):
  # As the operator asking whether the effort was worth it,
  # I want each benchmark's difference in the tone of the figure it prints, and
  # its rates named for what they are,
  # so that a loss against the benchmark reads as one, and the rate of a few
  # months is not taken for a yearly one.
  #
  # Acceptance criteria:
  # - A difference that reads zero is unsigned and `is-flat`.
  # - A covered window under a year shows the MWR pair, a year the IRR pair.
  # - A benchmark that covers nothing shows dashes, never a zero; a card whose
  #   walk failed shows one.
  test "a comparison's row tones its difference and names its rates by its window" do
    plan = comparison().savings_plan
    months = %{start_date: ~D[2025-01-02], end_date: ~D[2025-12-31]}
    nothing = %{start_date: nil, end_date: ~D[2025-12-31]}

    for {name, delta, window, tone, difference, rates} <- [
          {"ahead over a year", "50", @year, ["is-positive"], "+50.00 EUR",
           "IRR: +21.0% vs +11.0%"},
          {"behind, a day under a year", "-12.5", months, ["is-negative"], "-12.50 EUR",
           "MWR: +4.0% vs +3.0%"},
          {"level", "0.004", @year, ["is-flat"], "0.00 EUR", "IRR: +21.0% vs +11.0%"}
        ] do
      row = %{window: window, savings_plan: %{plan | end_value_delta: Decimal.new(delta)}}
      drawn = card([comparison(row)])

      assert {name, classes(drawn, "[data-role='benchmark-delta']")} == {name, tone}

      assert {name, text(drawn, "[data-role='benchmark-delta']")} ==
               {name, "savings plan: " <> difference}

      assert {name, text(drawn, "[data-role='benchmark-irr']")} == {name, rates}
      assert text(drawn, "[data-role='benchmark-bought-once']") == "bought once: +20.0% vs +10.0%"
    end

    uncovered =
      card([
        comparison(
          window: nothing,
          bought_once: %{portfolio_ttwror: nil, benchmark_return: nil},
          savings_plan: Map.new(plan, fn {figure, _value} -> {figure, nil} end)
        )
      ])

    assert text(uncovered, "[data-role='benchmark-delta']") == "savings plan: —"
    assert classes(uncovered, "[data-role='benchmark-delta']") == []
    assert text(uncovered, "[data-role='benchmark-bought-once']") == "bought once: — vs —"
    assert text(uncovered, "[data-role='benchmark-irr']") == "IRR: — vs —"
    assert text(card([]), "#kpi-benchmark > strong") == "—"
  end

  # User story (#1670, ADR-0034, amendment of 2026-12-24; ADR-0046):
  # As the operator beside a savings account at 2 %, in the language I read,
  # I want the row to state the MWR of the side that has one, and words where
  # neither has,
  # so that my loss is not told as days on which the account held no money.
  #
  # Acceptance criteria (1000 paid in, 200 days):
  # - All of it lost on the tenth day: the account's +1.1 % beside a dash, and
  #   the ⓘ says nothing of days without money.
  # - Doubled half-way and 1500 paid out: +217.1 % beside the dash of an
  #   account that would owe 495 from then on; the ⓘ says the rule.
  # - All of it paid out on the tenth day: neither side has one; the row says
  #   why in place of two dashes, and the ⓘ says the rule.
  test "one side without money leaves the other its MWR" do
    words = %{"en" => "no figure, days without money", "de" => "keine Angabe, Tage ohne Geld"}

    rule = %{
      "en" => "held no money on more than one in twenty of its days",
      "de" => "an mehr als einem von zwanzig Tagen kein Geld lag"
    }

    for {name, booked, pair, rule?} <- [
          {"a loss of everything", [{"fee", "1000", -190}], "— vs +1.1%", false},
          {"a payout beyond the account", [{"interest", "1000", -100}, {"removal", "1500", -100}],
           "+217.1% vs —", true},
          {"everything paid out", [{"removal", "1000", -190}], words, true}
        ] do
      world = base_world(name: name, cash_name: name)
      deposit!(world, "1000", day(-200))
      for {type, sum, on} <- booked, do: book_cash!(world, type, sum, day(on))

      view = view_over!([], [world.cash])

      %{comparisons: comparisons} =
        PerformanceSection.read({view.id, "1y", "total", "ttwror"}, ["rate:0.02"])

      for locale <- if(is_map(pair), do: ["en", "de"], else: ["en"]) do
        Gettext.put_locale(PortfolixirWeb.Gettext, locale)
        drawn = card(comparisons)
        said = if is_map(pair), do: pair[locale], else: pair

        assert {name, text(drawn, "[data-role='benchmark-irr']")} == {name, "MWR: " <> said}
        assert {name, text(drawn, "#tip-benchmark") =~ rule[locale]} == {name, rule?}
      end
    end
  end

  # User story (#1690; ADR-0046, amended 2026-12-24):
  # As the operator beside a savings plan, in the language I read,
  # I want the ⓘ to say what value without an exchange rate is, in a period
  # that has some,
  # so that I know why the plan ends above what I paid in.
  #
  # Acceptance criteria:
  # - The sentence stands in the ⓘ of such a period and of no other.
  test "the card's ⓘ explains value without an exchange rate where there is any" do
    for {language, rule} <- [
          {"en", "read it as money put in or taken out"},
          {"de", "lesen ihn als eingezahltes oder entnommenes Geld"}
        ] do
      Gettext.with_locale(PortfolixirWeb.Gettext, language, fn ->
        for unrated <- [true, false] do
          drawn = card([comparison()], unrated: unrated)
          assert {language, text(drawn, "#tip-benchmark") =~ rule} == {language, unrated}
        end
      end)
    end
  end

  # User story (#572, UX-DR13):
  # As the operator comparing against an index whose history starts after my
  # first deposit, in the language I read,
  # I want the card to say from which day the comparison runs and what it
  # leaves out,
  # so that a shorter benchmark history never reads as a shorter portfolio.
  #
  # Acceptance criteria:
  # - The line names the benchmark's first close, as its row in the table and
  #   the ⓘ do, not the day after it on which the covered window begins
  #   (#1609), and counts the flows until then; one flow is no plural.
  # - Without a covered window it says so and names no day.
  # - A benchmark that leaves nothing out has no line.
  # - The ⓘ does not claim that every benchmark was held throughout.
  test "the coverage line names the first close and counts the flows until then" do
    march = ~D[2025-03-01]

    assert text(card([comparison()]), "#tip-benchmark") =~
             "held from the period's start, or from its first close where that is later"

    for {locale, first_close, flows, line} <- [
          {"en", march, 0, nil},
          {"en", march, 1,
           "from its first close on 2025-03-01: 1 flow until then enters through the opening value"},
          {"en", march, 2,
           "from its first close on 2025-03-01: 2 flows until then enter through the opening value"},
          {"en", nil, 1, "no covered window — 1 flow before the benchmark's first priced day"},
          {"en", nil, 2, "no covered window — 2 flows before the benchmark's first priced day"},
          {"de", march, 1,
           "ab dem ersten Kurs am 01.03.2025: 1 Fluss bis dahin geht über den Anfangswert ein"},
          {"de", march, 2,
           "ab dem ersten Kurs am 01.03.2025: 2 Flüsse bis dahin gehen über den Anfangswert ein"},
          {"de", nil, 1,
           "kein abgedecktes Fenster — 1 Fluss vor dem ersten bepreisten Tag der Benchmark"},
          {"de", nil, 2,
           "kein abgedecktes Fenster — 2 Flüsse vor dem ersten bepreisten Tag der Benchmark"}
        ] do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)

      late =
        comparison(
          window: late_window(first_close),
          excluded_flows: List.duplicate(%{date: ~D[2025-01-15], amount: Decimal.new(500)}, flows)
        )

      row = {locale, first_close, flows}

      assert {row, texts(card([late]), "[data-role='benchmark-coverage']")} ==
               {row, List.wrap(line)}
    end
  end

  # User story (I17; ADR-0046, amended 2026-11-04; board
  # ux-design-2026-11-04-sprint24/02, variant A):
  # As the operator reading "was it worth it", in the language I read,
  # I want one line under the rows with the fees and taxes my portfolio paid in
  # the period, and what of them it could not convert,
  # so that I see how large the frictionless benchmark's advantage was, and a
  # missing rate never reads as a smaller cost.
  #
  # Acceptance criteria:
  # - The line stands once, under the rows, however many benchmarks there are;
  #   the space before each figure does not break.
  # - Costs without a stored rate are counted and their currencies named; where
  #   every cost was converted, the line says nothing of it.
  # - The ⓘ, which describes the card, says which costs were summed for the
  #   scope, at which rate, and that the return the money would have earned is
  #   not in them.
  test "the costs line says what was paid, what it leaves out and for which scope" do
    paid = %{
      "en" =>
        "Paid in the period: fees\u00a01,254.20 EUR · taxes\u00a09.30 EUR; the benchmark pays none.",
      "de" =>
        "Im Zeitraum gezahlt: Gebühren\u00a01.254,20 EUR · Steuern\u00a09,30 EUR — die Benchmark zahlt keine."
    }

    costs_line = "[data-role='benchmark-costs']"

    for {locale, currencies, left_out} <- [
          {"en", [], ""},
          {"en", ["USD"],
           " 1 cost in USD has no stored rate on its booking day and is not included."},
          {"en", ["CHF", "USD"],
           " 2 costs in CHF, USD have no stored rate on their booking days and are not included."},
          {"de", [], ""},
          {"de", ["USD"],
           " 1 Kostenposten in USD ohne gespeicherten Kurs am Buchungstag ist nicht enthalten."},
          {"de", ["CHF", "USD"],
           " 2 Kostenposten in CHF, USD ohne gespeicherten Kurs am Buchungstag sind nicht enthalten."}
        ] do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)

      costs = %{
        fees: Decimal.new("1254.2"),
        taxes: Decimal.new("9.3"),
        excluded: %{count: length(currencies), currencies: currencies}
      }

      rate = %{kind: :rate, annual_rate: Decimal.new("0.02")}

      drawn =
        card([comparison(costs_paid: costs), comparison(benchmark: rate, costs_paid: costs)])

      row = {locale, currencies}
      line = [paid[locale] <> left_out]
      assert {row, texts(drawn, costs_line, sep: "")} == {row, line}
      under_the_rows = "[data-role='benchmark-rows'] + " <> costs_line
      assert {row, texts(drawn, under_the_rows, sep: "")} == {row, line}
    end

    for {locale, view_id, info} <- [
          {"en", nil,
           "Paid in the period: the fees and taxes booked in the same period across all portfolios, converted at their booking day's rate; refunds reduce the taxes. Not included is the return the money paid would otherwise have earned."},
          {"en", 3,
           "Paid in the period: the fees and taxes paid in the same period from the cash accounts in this view, converted at their booking day's rate; refunds reduce the taxes. Not included is the return the money paid would otherwise have earned."},
          {"de", nil,
           "Gezahlt im Zeitraum: die Gebühren und Steuern, die im selben Zeitraum über alle Portfolios gebucht wurden, umgerechnet zum Kurs ihres Buchungstags; Erstattungen mindern die Steuern. Nicht enthalten ist der Ertrag, den das gezahlte Geld sonst erwirtschaftet hätte."},
          {"de", 3,
           "Gezahlt im Zeitraum: die Gebühren und Steuern, die im selben Zeitraum von den Verrechnungskonten dieser Ansicht gezahlt wurden, umgerechnet zum Kurs ihres Buchungstags; Erstattungen mindern die Steuern. Nicht enthalten ist der Ertrag, den das gezahlte Geld sonst erwirtschaftet hätte."}
        ] do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)
      drawn = card([comparison()], view_id: view_id)

      assert attribute(drawn, "#kpi-benchmark", "aria-describedby") == "tip-benchmark"

      assert {locale, view_id, texts(drawn, "#tip-benchmark .benchmark-costs__info")} ==
               {locale, view_id, [info]}
    end
  end

  # User story (ADR-0046, amended 2026-11-04, point 4):
  # As the operator who reads how far I am ahead beside what I paid,
  # I want no figure for what is left between the two,
  # so that a remainder the bookings do not make is never read as my skill,
  # whatever it is called.
  #
  # Acceptance criteria:
  # - A card that says all it can prints its name, each benchmark's row and the
  #   costs, and nothing else; the ⓘ prints no figure beside the first close's
  #   day.
  test "the card prints the comparison and the costs, and no figure for the rest" do
    drawn =
      card([
        comparison(
          window: late_window(~D[2025-03-01]),
          excluded_flows: [%{date: ~D[2025-01-15], amount: Decimal.new(500)}],
          costs_paid: %{
            fees: Decimal.new("7"),
            taxes: Decimal.new("1.5"),
            excluded: %{count: 1, currencies: ["USD"]}
          }
        )
      ])

    [{"article", _attributes, parts}] = drawn |> document() |> Floki.filter_out("details")
    assert [name, rows, costs] = parts
    assert text(name) == "Benchmark comparison (1Y)"

    assert text(rows) ==
             "Bench ETF savings plan: +50.00 EUR bought once: +20.0% vs +10.0% · MWR: +4.0% vs +3.0% " <>
               "from its first close on 2025-03-01: 1 flow until then enters through the opening value"

    assert text(costs, sep: "") ==
             "Paid in the period: fees\u00a07.00 EUR · taxes\u00a01.50 EUR; the benchmark pays none. " <>
               "1 cost in USD has no stored rate on its booking day and is not included."

    refute drawn |> text("#tip-benchmark") |> String.replace("2025-03-01", "") =~ ~r/\d/
  end

  # User story (S40 V2; ADR-0046's amendment of 2026-12-12, points 2 and 5):
  # As the operator comparing against an index quoted later than my period
  # starts, on a dashboard,
  # I want its return read from its own first close, and that close named,
  # so that the section's chart, its card and the API say the same.
  #
  # Acceptance criteria:
  # - The portfolio stands at +5 % on the benchmark's first close: the pointer
  #   reads the benchmark's +10.0 % since then, not the height it is drawn at,
  #   +15.5 %.
  # - The card's ⓘ names that first close; the section's says from when a
  #   benchmark is held.
  test "a late benchmark is read and named from its first close" do
    [start, before, first, yesterday] = Enum.map([20, 16, 15, 1], &Date.add(Clock.today(), -&1))

    world = base_world()
    held = create_security!(name: "World ETF")
    put_quotes!(held, [{start, "100"}, {before, "105"}, {yesterday, "120"}])
    deposit!(world, "1000", start)
    buy!(world, held, quantity: "10", price: "100", date: start)
    late = create_security!(name: "Late Bench", ticker: "LATE")
    put_quotes!(late, [{first, "50"}, {yesterday, "55"}])

    card = PerformanceSection.read({nil, "1y", "total", "ttwror"}, ["security:#{late.id}"])
    [item] = Widget.items([item("performance", "row", 1, 1)], nil, [])

    html =
      render_component(&PerformanceSection.widget/1,
        item: item,
        period: "1y",
        card: card,
        state: %{mode: "ttwror", level: "total"},
        action: "/"
      )

    [_day, pointer | _rest] = List.last(chart_payload(html, "figure")["points"])
    assert pointer =~ "Late Bench +10.0% since #{first}"

    assert text(html, "#tip-benchmark") =~
             "Late Bench is bought once on its first close, #{first}"

    assert text(html, "[data-role='section-info']") =~
             "bought once, from the period's start or from its first close where that is later"
  end

  # User story (ADR-0024, modification 4; ADR-0039 C4; #1366, board 07 ②):
  # As the operator reading the series of a view,
  # I want it to say that today's buckets are applied to its whole history, and
  # every series which days it covers and when it was computed, once,
  # so that I do not read a past membership into it, nor an old figure as new.
  #
  # Acceptance criteria:
  # - Under a view the section says whose membership it is, at each level;
  #   over everything it says nothing of a membership.
  # - At Total the section's line has the days and the instant; at a level the
  #   bands' own line has them, and the section's is gone.
  test "a view's series names its membership, every series its days and its instant" do
    world = base_world()
    held = create_security!(name: "World ETF")
    put_quotes!(held, [{day(-20), "100"}, {day(-1), "120"}])
    deposit!(world, "1000", day(-20))
    buy!(world, held, quantity: "10", price: "100", date: day(-20))
    view = view_over!([world.depot], [world.cash])

    membership =
      "Composition as of today — the view's current bucket membership is applied to the whole history."

    for {view_id, said} <- [{nil, []}, {view.id, [membership]}],
        {level, mode, line} <- [
          {"total", "ttwror", "performance-basis"},
          {"total", "value", "performance-basis"},
          {"category", "ttwror", "stack-basis-line"},
          {"security", "value", "stack-basis-line"}
        ] do
      [item] = Widget.items([item("performance", "row", 1, 1)], view_id, [])

      html =
        render_component(&PerformanceSection.widget/1,
          item: item,
          period: "1y",
          card: PerformanceSection.read({view_id, "1y", level, mode}, []),
          state: %{mode: mode, level: level},
          action: "/"
        )

      case = {view_id, level, mode}
      assert {case, texts(html, "[data-role='composition-label']")} == {case, said}

      assert [basis] =
               texts(html, "[data-role='performance-basis']") ++
                 texts(html, "[data-role='stack-basis-line']")

      assert {case, text(html, "[data-role='#{line}']")} == {case, basis}
      assert basis =~ "#{day(0)} · computed "
    end
  end
end
