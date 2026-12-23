defmodule PortfolixirWeb.Dashboard.Widgets.PerformanceSectionTest do
  # The section „Performance“, drawn without a page, as Wealth and a dashboard
  # draw it.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [classes: 2, text: 2]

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
end
