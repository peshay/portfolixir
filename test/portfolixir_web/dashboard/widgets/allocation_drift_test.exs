defmodule PortfolixirWeb.Dashboard.Widgets.AllocationDriftTest do
  # The module of the widget „Allokation und Drift“, drawn without a page
  # from an allocation as the read gives it. Its figures against the API's
  # are test/portfolixir_web/live/dashboard_drift_widgets_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]

  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.AllocationDrift

  # A row of the read: its weight and its target in percent, `nil` for a row
  # the plan does not name; the drift their difference, in 10,000 EUR.
  defp figures(actual, target) do
    [actual, target] = Enum.map([actual, target], &(&1 && Decimal.div(Decimal.new(&1), 100)))
    drift = target && Decimal.sub(actual, target)

    %{
      actual_weight: actual,
      target_weight: target,
      has_target: target != nil,
      drift_target_weight: target,
      drift_weight: drift,
      drift_value: drift && Decimal.mult(drift, 10_000)
    }
  end

  # The widget at L over the categories `{name, depth, actual, target}` and
  # the cash's `{actual, target}` of a plan as entered.
  defp draw(categories, {cash_actual, cash_target}) do
    card = %{
      state: :ok,
      allocation: %{
        categories:
          for {name, depth, actual, target} <- categories do
            Map.merge(figures(actual, target), %{name: name, depth: depth, color: nil})
          end,
        cash: figures(cash_actual, cash_target),
        has_plan: true,
        base_currency: "EUR"
      },
      portfolio_name: nil,
      view_id: nil,
      tree: %{id: 1, key: nil, name: "Steering"},
      plan_names: ["Plan"]
    }

    render(card)
  end

  defp render(card) do
    [item] = Widget.items([item("allocation_drift", "L", 1, 1)], nil, [])
    document(render_component(&AllocationDrift.widget/1, item: item, card: card))
  end

  # A bar's parts: each its name and its width.
  defp bar(page, of) do
    for part <- Floki.find(page, "[data-of='#{of}'] [data-role='drift-share-part']") do
      [name] = Floki.attribute(part, "data-name")
      [style] = Floki.attribute(part, "style")
      [_all, width] = Regex.run(~r/width: ([^;]+);/, style)
      {name, width}
    end
  end

  # User story:
  # As the operator comparing the two bars part by part,
  # I want both drawn to one scale, also under a plan above 100 %,
  # so that no part is cut at the tile's edge and an equal width is an equal
  # weight.
  #
  # Acceptance criteria:
  # - Each row: the plan, and the parts of „Actual“ and of „Target“. A part
  #   is as wide as its weight; where the targets sum to more than 100 %,
  #   both bars' parts are divided by that sum. A row without a target, or
  #   with a weight of zero or below, draws no part.
  test "the share bars take one scale, the larger sum where a plan is above 100 %" do
    for {plan, categories, cash, actual, target} <- [
          {"a full plan", [{"Core", 0, "60", "50"}, {"Satellite", 0, "30", "21"}], {"10", "29"},
           [{"Core", "60.00%"}, {"Satellite", "30.00%"}, {"Cash", "10.00%"}],
           [{"Core", "50.00%"}, {"Satellite", "21.00%"}, {"Cash", "29.00%"}]},
          {"above 100 %", [{"Core", 0, "60", "60"}, {"Satellite", 0, "30", "30"}], {"10", "15"},
           [{"Core", "57.14%"}, {"Satellite", "28.57%"}, {"Cash", "9.52%"}],
           [{"Core", "57.14%"}, {"Satellite", "28.57%"}, {"Cash", "14.29%"}]},
          {"a row without a target, cash overdrawn",
           [{"Core", 0, "70", "80"}, {"Legacy", 0, "20", nil}, {"New", 0, "0", "20"}],
           {"-10", nil}, [{"Core", "70.00%"}, {"Legacy", "20.00%"}],
           [{"Core", "80.00%"}, {"New", "20.00%"}]}
        ] do
      page = draw(categories, cash)
      assert {plan, bar(page, "actual")} == {plan, actual}
      assert {plan, bar(page, "target")} == {plan, target}
    end
  end

  # User story:
  # As the operator reading which rows below the top level are off target,
  # I want the largest of them listed and the others counted,
  # so that the tile lists a deeper row only where it is off target and
  # leaves none out unsaid.
  #
  # Acceptance criteria:
  # - Each row: the categories below Core, the rows the block lists and the
  #   line that counts the rest. A category right under the top level is
  #   listed from 5 pp on, the largest drift first, three at most; a fourth
  #   one, and one a level further down, is counted.
  # - A tree without a second level, or with one inside ±5 pp, draws no block.
  # - Core and cash are on target, so the table gives each an amount of zero,
  #   also where a row below bears the same name and is off target.
  test "the block of deeper drifts lists three, counts the rest, and is absent without one" do
    for {plan, below, listed, rest} <- [
          {"no second level", [], [], []},
          {"inside ±5 pp", [{"Global", 1, "50", "46"}, {"Regional", 1, "10", "14.9"}], [], []},
          {"at 5 pp", [{"Global", 1, "50", "45"}, {"Regional", 1, "10", "14"}], ["Global"], []},
          {"named as the row above it", [{"Core", 1, "50", "45"}], ["Core"], []},
          {"four, the third level too",
           [
             {"Small", 1, "10", "16"},
             {"Global", 1, "20", "10"},
             {"World", 2, "20", "10"},
             {"Regional", 1, "20", "40"},
             {"Micro", 1, "10", "2"}
           ], ["Regional", "Global", "Micro"], ["and 2 more off target"]}
        ] do
      page = draw([{"Core", 0, "60", "60"} | below], {"40", "40"})
      block = "data-role='allocation-drift-deeper"
      arithmetic = "[data-role='drift-arithmetic']"
      names = page |> Floki.find("[#{block}-row']") |> Floki.attribute("data-name")

      assert {plan, names} == {plan, listed}

      assert {plan, texts(page, "[data-role='allocation-drift-row'] #{arithmetic}")} ==
               {plan, ["Core ≈ 0.00 EUR", "Cash ≈ 0.00 EUR"]}

      assert {plan, texts(page, "[#{block}-rest']")} == {plan, rest}
      assert {plan, Floki.find(page, "[#{block}']") == []} == {plan, listed == []}
    end
  end

  # User story:
  # As the operator whose widget has nothing to draw yet,
  # I want one quiet line that says why,
  # so that no bar or row stands for a target that is not there.
  #
  # Acceptance criteria:
  # - Each row: what the read answered, and the line. Before it lands a
  #   skeleton stands instead of a line.
  test "a read that failed or found nothing is one line" do
    for {card, role, line} <- [
          {nil, "skeleton", ""},
          {:error, "failed", "Couldn't load the allocation."},
          {%{state: :no_tree}, "empty", "No classification to steer by yet."},
          {%{state: :no_portfolio}, "empty", "No portfolio yet."}
        ] do
      page = render(card)
      assert text(page, "[data-role='allocation-drift-#{role}']") == line

      for part <- ~w(shares table deeper note),
          do: assert(Floki.find(page, "[data-role='allocation-drift-#{part}']") == [])
    end
  end
end
