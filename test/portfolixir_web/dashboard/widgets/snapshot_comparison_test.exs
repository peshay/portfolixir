defmodule PortfolixirWeb.Dashboard.Widgets.SnapshotComparisonTest do
  # The comparison against a snapshot, rendered from a plain map, as the tab
  # „Snapshots“ and a dashboard draw it.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [classes: 2, text: 2]

  alias PortfolixirWeb.Dashboard.Widgets.SnapshotComparison

  defp comparison(return) do
    %{
      as_of: ~D[2026-02-15],
      base_currency: "EUR",
      as_of_value: Decimal.new("500"),
      current_value: Decimal.new("500.02"),
      snapshot_return: return,
      real_ttwror: return,
      real_ttwror_before_costs: return,
      transaction_costs: Decimal.new("1"),
      cost_recovery: %{state: :recovered},
      gaps: %{unvalued_securities: []},
      series: []
    }
  end

  # User story (#1149):
  # As the operator comparing a snapshot with what really happened,
  # I want each return in the tone of the figure it prints,
  # so that the comparison does not call a flat hold a gain.
  test "the comparison's returns are toned by the figure as it reads" do
    for {return, printed, tone} <- [
          {"0.00004", "0.0%", "is-flat"},
          {"-0.00004", "0.0%", "is-flat"},
          {"0.031", "+3.1%", "is-positive"},
          {"-0.031", "-3.1%", "is-negative"}
        ] do
      html =
        render_component(&SnapshotComparison.body/1,
          comparison: comparison(Decimal.new(return))
        )

      for figure <- [
            "[data-role='kpi-real'] strong",
            "[data-role='kpi-frozen'] strong",
            "strong[data-role='pre-cost-return']"
          ] do
        assert {figure, return, text(html, figure), classes(html, figure)} ==
                 {figure, return, printed, [tone]}
      end
    end
  end
end
