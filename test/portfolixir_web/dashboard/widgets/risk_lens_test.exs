defmodule PortfolixirWeb.Dashboard.Widgets.RiskLensTest do
  # The sections of the concentration lens, drawn without a page from a risk
  # read as the lens gives it, as the Risk tab and a dashboard draw them. Its
  # figures against the API's are
  # test/portfolixir_web/live/dashboard_risk_widgets_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, text: 2, texts: 2]

  alias Portfolixir.Portfolios.Risk
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.RiskLens

  # A metric as the read gives it over a year: its figure, `nil` where it is
  # undefined, or `{had, needed}` observations where the read refuses it. A
  # drawdown's figure comes with the days of its peak, trough and recovery.
  defp metric(value, fields \\ [])

  defp metric({had, needed}, _fields),
    do: %{value: nil, insufficient_data: true, observations: had, required: needed}

  defp metric(value, fields) do
    Map.merge(
      %{
        value: value && Decimal.new(value),
        insufficient_data: false,
        observations: 365,
        required: 20,
        risk_free_rate: Decimal.new("0"),
        peak_date: nil,
        trough_date: nil,
        recovery_date: nil
      },
      Map.new(fields)
    )
  end

  defp fall(value, peak, trough, recovery),
    do: metric(value, peak_date: peak, trough_date: trough, recovery_date: recovery)

  defp pair(a, b, value, observations) do
    %{
      security_id_a: a,
      security_id_b: b,
      value: value && Decimal.new(value),
      observations: observations,
      required: 60
    }
  end

  # The read with the metrics named, every other one refused, and the parts of
  # it that a case changes.
  defp risk(metrics, changes \\ %{}) do
    figures =
      Map.new([:volatility, :max_drawdown, :risk_adjusted_return], fn name ->
        {name, %{"365d" => metrics[name] || metric({0, 20})}}
      end)

    correlations = %{
      pairs: metrics[:pairs] || [],
      excluded: metrics[:excluded] || [],
      leading_names: 0
    }

    Map.merge(
      %{
        base_currency: "EUR",
        top_holdings: [],
        hhi: %{value: Decimal.new("0"), band: "low"},
        metrics: Map.put(figures, :correlations, correlations)
      },
      changes
    )
  end

  # The widget `kind` at `size` over a read.
  defp draw(widget, kind, size, risk) do
    [item] = Widget.items([item(kind, size, 1, 1)], nil, [])
    card = %{state: :ok, risk: risk, defaults: Risk.defaults()}
    document(render_component(widget, item: item, card: card))
  end

  defp key_figures(risk), do: draw(&RiskLens.key_figures_widget/1, "key_figures", "M", risk)

  # User story (FR-40, ADR-0047 §3 and §5; #1343):
  # As the operator reading the portfolio's metrics,
  # I want each card to say its figure with what it rests on, or why it has
  # none,
  # so that I tell a figure from a refusal, and am never told of a fall that
  # did not happen.
  #
  # Acceptance criteria:
  # - A metric below its minimum is refused: "not computable", with what it
  #   had and what it needed — never a dash and never a number.
  # - A risk-adjusted return over a volatility of 0 is undefined, a different
  #   statement from "short of data".
  # - A drawdown of exactly 0 names no day; a real one that reads 0.0 keeps
  #   its days (the rule is the value, not the rounding); one that climbed
  #   back names the day.
  # - The correlations' card shows the highest pair computed, else what the
  #   best covered pair had, else that there are fewer than two names.
  test "a metric's card says its figure, or why it has none" do
    {peak, trough, back} = {~D[2026-01-05], ~D[2026-02-05], ~D[2026-03-05]}

    for {name, card, metrics, state, figure, line} <- [
          # {name, card, what the read says, state, figure, line under it}
          {"a volatility", "volatility", %{volatility: metric("0.1234")}, :computed, "12.3 %",
           "1 year · 365 observations · min. 20"},
          {"a volatility over six days", "volatility", %{volatility: metric({6, 20})}, :refused,
           "not computable", "6 of 20 observations"},
          {"no fall", "max-drawdown", %{max_drawdown: metric("0")}, :computed, "0.0 %",
           "no decline in the period"},
          {"a fall that reads zero", "max-drawdown",
           %{max_drawdown: fall("-0.00004", peak, trough, back)}, :computed, "0.0 %",
           "2026-01-05 → 2026-02-05 · recovered 2026-03-05"},
          {"a fall made good", "max-drawdown", %{max_drawdown: fall("-0.1", peak, trough, back)},
           :computed, "−10.0 %", "2026-01-05 → 2026-02-05 · recovered 2026-03-05"},
          {"a fall not made good", "max-drawdown",
           %{max_drawdown: fall("-0.1", peak, trough, nil)}, :computed, "−10.0 %",
           "2026-01-05 → 2026-02-05 · not recovered"},
          {"a return per unit of risk", "risk-adjusted-return",
           %{risk_adjusted_return: metric("0.847", risk_free_rate: Decimal.new("0.025"))},
           :computed, "0.85", "risk-free rate 2.50% · return per unit of risk"},
          {"a return over no volatility", "risk-adjusted-return",
           %{risk_adjusted_return: metric(nil)}, :computed, "undefined — volatility is 0", nil},
          {"a return over six days", "risk-adjusted-return",
           %{risk_adjusted_return: metric({6, 20})}, :refused, "not computable",
           "6 of 20 observations"},
          {"the highest pair", "correlations",
           %{pairs: [pair(1, 2, "0.42", 250), pair(1, 3, nil, 260), pair(2, 3, "-0.7", 250)]},
           :computed, "0.42", "highest of 2 pairs · 1 year"},
          {"no pair computed", "correlations",
           %{pairs: [pair(1, 2, nil, 12), pair(1, 3, nil, 42)]}, :refused, "not computable",
           "42 of 60 observations"},
          {"one name", "correlations", %{}, :refused, "not computable", "fewer than two names"}
        ] do
      html = render_component(&RiskLens.metrics/1, risk: risk(metrics))
      root = "[data-role='risk-metric-#{card}']"
      state_shown = if attribute(html, root, "data-refused"), do: :refused, else: :computed

      assert {name, state_shown, text(html, root <> " strong"),
              List.first(texts(html, root <> " .stat__sub"))} == {name, state, figure, line}
    end
  end

  # User story (#1149):
  # As the operator reading the Risk tab or „Kennzahlen des Portfolios“,
  # I want a maximum drawdown in the tone of the figure it prints,
  # so that one that reads zero is not coloured as a loss.
  test "the maximum drawdown is toned by the figure as it reads" do
    card = "[data-role='risk-metric-max-drawdown'] strong span"
    m = "[data-role='risk-m-max-drawdown'] dd span"

    for {drawdown, printed, tone, m_tone} <- [
          {"-0.00004", "0.0", ["is-flat"], []},
          {"0", "0.0", ["is-flat"], []},
          {"-0.124", "−12.4", ["is-negative"], ["is-negative"]}
        ] do
      risk = risk(%{max_drawdown: metric(drawdown)})
      html = render_component(&RiskLens.metrics/1, risk: risk)
      assert {drawdown, text(html, card), classes(html, card)} == {drawdown, printed, tone}

      page = key_figures(risk)
      assert {drawdown, text(page, m), classes(page, m)} == {drawdown, printed <> "%", m_tone}
    end
  end

  # User story:
  # As the operator whose book is young, has never moved or holds nothing,
  # I want „Kennzahlen des Portfolios“ at M to say why a figure is missing,
  # so that an undefined ratio never reads as a missing history, and „not
  # computable“ never stands without its reason.
  #
  # Acceptance criteria:
  # - Each row: volatility, drawdown and risk-adjusted return of the read,
  #   then the tile's figure, what follows the volatility's basis on its line,
  #   and the two companions.
  # - A refused metric is „not computable“; the line says how many
  #   observations the volatility had of those it needs, then the drawdown's,
  #   by its name.
  # - Over a volatility of 0 the risk-adjusted return is undefined, not short
  #   of data.
  test "the M shows each metric, or says what it lacks or why it has none" do
    companion = fn page, role ->
      text(page, "[data-slot='companions'] [data-role='#{role}'] dd")
    end

    rows = [
      {"all computed", {"0.1843", "-0.124", "0.517"}, {"18.4%", "", "−12.4%", "0.52"}},
      {"a young book", {{5, 20}, "0", {4, 20}},
       {"not computable", " · 5 of 20 observations", "0.0%", "not computable"}},
      {"a book that never moved", {"0", "0", nil},
       {"0.0%", "", "0.0%", "undefined — volatility is 0"}},
      {"a view that holds nothing", {{0, 20}, {1, 2}, {0, 20}},
       {"not computable", " · 0 of 20 observations · Max. drawdown 1 of 2 observations",
        "not computable", "not computable"}}
    ]

    wrong =
      for {name, {volatility, drawdown, risk_adjusted}, {figure, lacks, fall, ratio}} <- rows,
          read = %{
            volatility: metric(volatility),
            max_drawdown: metric(drawdown),
            risk_adjusted_return: metric(risk_adjusted)
          },
          page = key_figures(risk(read)),
          drawn =
            {text(page, "[data-slot='figure']"), text(page, "[data-slot='line']"),
             companion.(page, "risk-m-max-drawdown"),
             companion.(page, "risk-m-risk-adjusted-return")},
          drawn != {figure, "Volatility p. a. · daily returns · 1Y" <> lacks, fall, ratio},
          do: {name, drawn}

    assert wrong == []
  end

  # User story:
  # As the operator whose book is spread or concentrated,
  # I want „Klumpenrisiko“ to name the band beside the index,
  # so that I read the number with what the lens calls it.
  #
  # Acceptance criteria:
  # - Each row: the read's index and band, then the index as drawn and its
  #   mark's place on the track from 0 to 10,000. The „Zeile“ and the S say
  #   the same.
  test "the HHI stands with its band and its place on the track, at both sizes" do
    for {value, band, printed, place} <- [
          {"950", "low", "950", "left: 9.5%"},
          {"2005.6", "moderate", "2,006", "left: 20.1%"},
          {"10000", "concentrated", "10,000", "left: 100.0%"}
        ] do
      risk = risk(%{}, %{hhi: %{value: Decimal.new(value), band: band}})
      [row, s] = for size <- ~w(row S), do: concentration(size, risk)

      assert {band, text(row, "[data-role='risk-hhi'] strong")} == {band, "#{printed} #{band}"}
      assert {band, text(s, "[data-slot='figure']")} == {band, printed}
      assert {band, text(s, "[data-slot='line']")} == {band, band}

      for page <- [row, s] do
        assert attribute(page, "[data-band]", "data-band") == band
        assert {band, attribute(page, ".risk-hhi__marker", "style")} == {band, place}
      end
    end
  end

  defp concentration(size, risk),
    do: draw(&RiskLens.concentration_widget/1, "concentration", size, risk)

  # User story:
  # As the operator reading my largest names,
  # I want each one's weight beside the threshold it is above or below, and
  # the bar with the threshold's stroke,
  # so that the mark names the lens' line and rates nothing.
  #
  # Acceptance criteria:
  # - Each row: the asset class, the weight and the read's severity, then the
  #   weight and the threshold in percent as drawn, 7 and 10 for a single name
  #   and 25 for an ETF, and the words of the mark. Every bar and stroke
  #   stands on one scale, which ends a twentieth above the largest.
  test "a largest name is marked with the threshold it is above or below" do
    rows = [
      {"etf", "35", "warn", {"35.0", "25", "above the threshold", "95.24%", "68.03%"}},
      {"etf", "24.94", "ok", {"24.9", "25", "below the threshold", "67.86%", "68.03%"}},
      {"equity", "10.4", "hard", {"10.4", "10", "above the threshold", "28.3%", "27.21%"}},
      {"equity", "9", "warn", {"9.0", "7", "above the threshold", "24.49%", "19.05%"}},
      {"equity", "6", "ok", {"6.0", "7", "below the threshold", "16.33%", "19.05%"}}
    ]

    holdings =
      for {{asset_class, weight, severity, _drawn}, id} <- Enum.with_index(rows, 1) do
        %{
          security_id: id,
          security_name: "Name #{id}",
          asset_class: asset_class,
          market_value: Decimal.mult(100, Decimal.new(weight)),
          weight: Decimal.new(weight),
          severity: severity
        }
      end

    page =
      draw(
        &RiskLens.top_holdings_widget/1,
        "top_holdings",
        "row",
        risk(%{}, %{top_holdings: holdings})
      )

    drawn =
      for row <- Floki.find(page, "tbody tr") do
        [weight, threshold, _value] = texts(row, "td.num")

        {attribute(row, ".badge", "data-severity"),
         {weight, threshold, text(row, ".badge"),
          attribute(row, ".target-bar__value", "style") |> String.replace("width: ", ""),
          attribute(row, ".target-bar__target", "style") |> String.replace("left: ", "")}}
      end

    assert drawn == for({_class, _weight, severity, drawn} <- rows, do: {severity, drawn})
    assert texts(page, "thead th") == ["Security", "Share %", "Threshold %", "Value EUR"]
  end

  # User story:
  # As the operator who asks whether my largest names fall together,
  # I want each pair of them led by its coefficient, its sign included, or by
  # the words that it has none, beside the closes it had and needed,
  # so that I read a spread that is there and not one a short history
  # suggests.
  #
  # Acceptance criteria:
  # - The pairs stand in the read's order, each named by its two securities
  #   and led by its coefficient to two places, or by „not computable“;
  #   beside it the observations the pair had and those it needs. A stored
  #   rate that no figure can carry leaves a pair without a coefficient over
  #   enough closes.
  # - A name left out for want of an exchange rate is named.
  test "each pair leads with its coefficient or says it has none" do
    names = %{
      1 => "Nordic Grid AB",
      2 => "Helios Solar SE",
      3 => "Fjord Freight ASA",
      4 => "Kestrel Industrial Group NV"
    }

    risk =
      risk(
        %{
          pairs: [
            pair(1, 2, "-0.4261", 69),
            pair(2, 3, nil, 4),
            pair(1, 3, "0.7", 60),
            pair(1, 4, nil, 365)
          ],
          excluded: [%{security_id: 3}]
        },
        %{top_holdings: for({id, name} <- names, do: %{security_id: id, security_name: name})}
      )

    page =
      draw(&RiskLens.asset_class_limits_widget/1, "asset_class_limits", "row", risk)

    rows =
      for row <- Floki.find(page, "tbody tr"),
          do:
            {hd(texts(row, "[data-name-slot]")), hd(texts(row, ".entries__note")),
             texts(row, "td.num")}

    assert rows == [
             {"Nordic Grid AB", "with Helios Solar SE", ["−0.43", "69", "60"]},
             {"Helios Solar SE", "with Fjord Freight ASA", ["not computable", "4", "60"]},
             {"Nordic Grid AB", "with Fjord Freight ASA", ["0.70", "60", "60"]},
             {"Nordic Grid AB", "with Kestrel Industrial Group NV",
              ["not computable", "365", "60"]}
           ]

    assert texts(page, "thead th") == ["Pair", "Correlation", "Observations", "Minimum"]

    assert "Left out, no stored exchange-rate path: Fjord Freight ASA" in texts(page, "p.hint")
  end
end
