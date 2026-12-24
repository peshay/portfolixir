defmodule PortfolixirWeb.Dashboard.Widgets.RiskLensTest do
  # The sections of the concentration lens, drawn without a page, as the Risk
  # tab and a dashboard draw them.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [classes: 2, text: 2]

  alias PortfolixirWeb.Dashboard.Widgets.RiskLens

  defp refused, do: %{value: nil, insufficient_data: true, observations: 0, required: 20}

  defp risk(drawdown) do
    metric = %{
      value: Decimal.new(drawdown),
      insufficient_data: false,
      observations: 365,
      required: 20,
      peak_date: ~D[2026-01-05],
      trough_date: ~D[2026-02-05],
      recovery_date: nil
    }

    %{
      base_currency: "EUR",
      metrics: %{
        volatility: %{"365d" => refused()},
        max_drawdown: %{"365d" => metric},
        risk_adjusted_return: %{"365d" => refused()},
        correlations: %{pairs: [], excluded: [], leading_names: 0}
      }
    }
  end

  # User story (#1149):
  # As the operator reading the Risk tab,
  # I want a maximum drawdown in the tone of the figure it prints,
  # so that one that reads zero is not coloured as a loss.
  test "the maximum drawdown is toned by the figure as it reads" do
    figure = "[data-role='risk-metric-max-drawdown'] strong span"

    for {drawdown, printed, tone} <- [
          {"-0.00004", "0.0", "is-flat"},
          {"0", "0.0", "is-flat"},
          {"-0.124", "-12.4", "is-negative"}
        ] do
      html = render_component(&RiskLens.metrics/1, risk: risk(drawdown))
      assert {drawdown, text(html, figure), classes(html, figure)} == {drawdown, printed, [tone]}
    end
  end
end
