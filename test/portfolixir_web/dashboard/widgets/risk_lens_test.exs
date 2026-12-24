defmodule PortfolixirWeb.Dashboard.Widgets.RiskLensTest do
  # The sections of the concentration lens, drawn without a page from a risk
  # read as the lens gives it, as the Risk tab and a dashboard draw them. Its
  # figures against the API's are
  # test/portfolixir_web/live/dashboard_risk_widgets_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, pairs: 1, text: 2, texts: 2]

  alias Portfolixir.Portfolios.Risk
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.RiskLens

  # A metric as the read gives it: its figure, `nil` where it is undefined, or
  # `{had, needed}` observations where the read refuses it.
  defp metric({had, needed}),
    do: %{value: nil, insufficient_data: true, observations: had, required: needed}

  defp metric(value) do
    %{
      value: value && Decimal.new(value),
      insufficient_data: false,
      observations: 365,
      required: 20,
      risk_free_rate: Decimal.new("0"),
      peak_date: ~D[2026-01-05],
      trough_date: ~D[2026-02-05],
      recovery_date: nil
    }
  end

  defp risk(volatility, drawdown, risk_adjusted, changes \\ %{}) do
    Map.merge(
      %{
        base_currency: "EUR",
        top_holdings: [],
        hhi: %{value: Decimal.new("0"), band: "low"},
        metrics: %{
          volatility: %{"365d" => metric(volatility)},
          max_drawdown: %{"365d" => metric(drawdown)},
          risk_adjusted_return: %{"365d" => metric(risk_adjusted)},
          correlations: %{pairs: [], excluded: [], leading_names: 0}
        }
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
          {"-0.124", "-12.4", ["is-negative"], ["is-negative"]}
        ] do
      risk = risk({0, 20}, drawdown, {0, 20})
      html = render_component(&RiskLens.metrics/1, risk: risk)
      assert {drawdown, text(html, card), classes(html, card)} == {drawdown, printed, tone}

      page = key_figures(risk)
      assert {drawdown, text(page, m), classes(page, m)} == {drawdown, printed <> " %", m_tone}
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
      {"all computed", {"0.1843", "-0.124", "0.517"}, {"18.4 %", "", "-12.4 %", "0.52"}},
      {"a young book", {{5, 20}, "0", {4, 20}},
       {"not computable", " · 5 of 20 observations", "0.0 %", "not computable"}},
      {"a book that never moved", {"0", "0", nil},
       {"0.0 %", "", "0.0 %", "undefined — volatility is 0"}},
      {"a view that holds nothing", {{0, 20}, {1, 2}, {0, 20}},
       {"not computable", " · 0 of 20 observations · Max. drawdown 1 of 2 observations",
        "not computable", "not computable"}}
    ]

    wrong =
      for {name, {volatility, drawdown, risk_adjusted}, {figure, lacks, fall, ratio}} <- rows,
          page = key_figures(risk(volatility, drawdown, risk_adjusted)),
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
      risk = risk("0", "0", nil, %{hhi: %{value: Decimal.new(value), band: band}})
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
  # I want each one's weight beside the threshold it is above or below,
  # so that the mark names the lens' line and rates nothing.
  #
  # Acceptance criteria:
  # - Each row: the asset class, the weight and the read's severity, then the
  #   threshold named: 7 % and 10 % for a single name, 25 % for an ETF.
  test "a largest name is marked with the threshold it is above or below" do
    rows = [
      {"etf", "35", "warn", {"35.0 %", "above 25 %"}},
      {"etf", "24.94", "ok", {"24.9 %", "below 25 %"}},
      {"equity", "10.4", "hard", {"10.4 %", "above 10 %"}},
      {"equity", "9", "warn", {"9.0 %", "above 7 %"}},
      {"equity", "6", "ok", {"6.0 %", "below 7 %"}}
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
        risk("0", "0", nil, %{top_holdings: holdings})
      )

    drawn =
      for row <- Floki.find(page, "tbody tr"),
          do:
            {text(row, "[data-lead]"), attribute(row, ".badge", "data-severity"),
             text(row, ".badge")}

    assert drawn ==
             for(
               {_class, _weight, severity, {weight, mark}} <- rows,
               do: {weight, severity, mark}
             )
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
  #   „Observations“ reads those the pair had of those it needs.
  # - A name left out for want of an exchange rate is named.
  test "each pair leads with its coefficient or says it has none" do
    names = %{1 => "Nordic Grid AB", 2 => "Helios Solar SE", 3 => "Fjord Freight ASA"}

    pair = fn a, b, value, observations ->
      %{
        security_id_a: a,
        security_id_b: b,
        value: value && Decimal.new(value),
        observations: observations,
        required: 60
      }
    end

    risk =
      risk("0", "0", nil, %{
        top_holdings: for({id, name} <- names, do: %{security_id: id, security_name: name})
      })
      |> put_in([:metrics, :correlations], %{
        pairs: [pair.(1, 2, "-0.4261", 69), pair.(2, 3, nil, 4), pair.(1, 3, "0.7", 60)],
        excluded: [%{security_id: 3}],
        leading_names: 3
      })

    page =
      draw(&RiskLens.asset_class_limits_widget/1, "asset_class_limits", "row", risk)

    rows =
      for row <- Floki.find(page, "table[data-rows] tbody tr"),
          do: {text(row, "td:first-child"), text(row, "[data-lead]"), pairs(row)}

    assert rows == [
             {"Nordic Grid AB · Helios Solar SE", "-0.43", [{"Observations", "69 / 60"}]},
             {"Helios Solar SE · Fjord Freight ASA", "not computable",
              [{"Observations", "4 / 60"}]},
             {"Nordic Grid AB · Fjord Freight ASA", "0.70", [{"Observations", "60 / 60"}]}
           ]

    assert "Left out, no stored exchange-rate path: Fjord Freight ASA" in texts(page, "p.hint")
  end
end
