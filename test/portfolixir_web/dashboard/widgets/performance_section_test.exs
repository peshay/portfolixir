defmodule PortfolixirWeb.Dashboard.Widgets.PerformanceSectionTest do
  # The section „Performance“, drawn without a page, as Wealth and a dashboard
  # draw it. That a dashboard takes its benchmarks from the address is
  # test/portfolixir_web/live/dashboard_holdings_widgets_test.exs.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.Assertions, only: [assert_decimal: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      put_quotes!: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, text: 2]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.PerformanceSection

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

  # User story (S40 V2; ADR-0046's amendment of 2026-12-12, points 2 and 5):
  # As the operator comparing against an index quoted later than my period
  # starts, on a dashboard,
  # I want its return read from its own first close, and that close named,
  # so that the section says the same as Wealth's card and the API.
  #
  # Acceptance criteria:
  # - The portfolio stands at +5 % on the benchmark's first close: the pointer
  #   reads the benchmark's +10.0 % since then, not the height it is drawn at,
  #   +15.5 %.
  # - The ⓘ names that first close, and says from when a benchmark is held.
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

    [{"script", _attributes, payload}] =
      html |> document() |> Floki.find("figure script[data-chart-payload]")

    [_day, pointer | _rest] =
      payload |> Enum.join() |> Jason.decode!() |> Map.fetch!("points") |> List.last()

    assert pointer =~ "Late Bench +10.0% since #{first}"

    info = text(html, "[data-role='section-info']")
    assert info =~ "Late Bench is bought once on its first close, #{first}"

    assert info =~
             "bought once, from the period's start or from its first close where that is later"
  end
end
