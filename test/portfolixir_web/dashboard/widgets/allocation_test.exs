defmodule PortfolixirWeb.Dashboard.Widgets.AllocationTest do
  # The module of the section „Allokation“, drawn without a page, as Wealth
  # and a dashboard draw it. Its figures and its controls are
  # test/portfolixir_web/live/dashboard_allocation_widgets_test.exs.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, category!: 2, deposit!: 3, tree!: 1, view!: 2]

  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, node!: 2, text: 1]

  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias PortfolixirWeb.Dashboard.Widgets.Allocation

  # User story (Sprint 37 L3, #1532, R-028; ADR-0020):
  # As the operator reading the allocation on a tree without a plan,
  # I want the hint to say where such a plan is written, by the API and the
  # agent on a built-in tree, whose page has no editor, by a link into the
  # editor on my own,
  # so that I am not sent to a dead end.
  #
  # Acceptance criteria:
  # - On a built-in tree the hint names the API and
  #   `portfolixir.targets.set` and carries no link, over a view too.
  # - On an own tree it links into the tree's page, on the view it reads.
  test "the hint of a tree without a plan names the way to one" do
    deposit!(base_world(), "100", Clock.today())
    own = tree!("Regions")
    category!(own, "Europe")
    view = view!("Alles drin", :all)
    :ok = Classifications.ensure_builtins()

    built_in =
      Enum.find(Classifications.list_classifications(), &(&1.key == "asset_class"))

    everything = %{
      "en" => "No target plan yet — showing actual allocation only.",
      "de" => "Noch kein Soll-Plan — es wird nur die Ist-Aufteilung gezeigt."
    }

    agent = %{
      "en" =>
        "A target plan on a built-in tree is written over the API or by the agent " <>
          "(portfolixir.targets.set).",
      "de" =>
        "Ein Soll-Plan auf einem vordefinierten Baum wird über die API oder vom Agenten " <>
          "geschrieben (portfolixir.targets.set)."
    }

    for {tree, view_id, locale, words, links} <- [
          {built_in, nil, "en", "#{everything["en"]} #{agent["en"]}", []},
          {built_in, nil, "de", "#{everything["de"]} #{agent["de"]}", []},
          {built_in, view.id, "en",
           "No target plan for this view — showing actual allocation only. #{agent["en"]}", []},
          {own, nil, "en", "#{everything["en"]} Create a plan",
           ["/classifications/#{own.id}?view=total"]},
          {own, nil, "de", "#{everything["de"]} Plan anlegen",
           ["/classifications/#{own.id}?view=total"]},
          {own, view.id, "en",
           "No target plan for this view — showing actual allocation only. " <>
             "Create a plan for this view", ["/classifications/#{own.id}?view=#{view.id}"]}
        ] do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)
      read = Allocation.read(view_id, tree.id)

      drawn =
        render_component(
          &Allocation.body/1,
          Allocation.initial_state()
          |> Map.merge(read)
          |> Map.take(~w(allocation mode classification_id selected_segment expanded parent_map
               parents_with_children min_drift_pp flat_sort view_id view_name)a)
        )

      hint = node!(drawn, "[data-role='no-plan-hint']")
      row = {tree.name, view_id, locale}
      assert {row, text(hint)} == {row, words}
      assert {row, hint |> Floki.find("a") |> Floki.attribute("href")} == {row, links}
    end
  end

  # An allocation of one category holding one position beside cash, each of
  # them `drift` away from its target.
  defp allocation(drift) do
    d = &Decimal.new/1

    position = %{
      security_id: 1,
      security_name: "Helios Solar Systems SE",
      twin_id: nil,
      held: true,
      stale: false,
      market_value: d.("100"),
      weight: d.("0.5"),
      target_weight: d.("0.5"),
      drift_value: drift,
      rebalance_quantity: nil,
      quote_date: nil,
      price_date: nil
    }

    category = %{
      category_id: 1,
      parent_id: nil,
      name: "Growth",
      color: "#336699",
      depth: 0,
      market_value: d.("100"),
      actual_weight: d.("0.5"),
      has_target: true,
      target_weight: d.("0.5"),
      drift_target_weight: d.("0.5"),
      child_target_sum: nil,
      conflict: nil,
      has_stale: false,
      drift_value: drift,
      positions: [position]
    }

    %{
      classification_name: "Strategy",
      base_currency: "EUR",
      total_value: d.("200"),
      has_plan: true,
      top_level_target_sum: d.("1"),
      categories: [category],
      unassigned: nil,
      cash: %{
        distributed: false,
        market_value: d.("100"),
        actual_weight: d.("0.5"),
        has_target: true,
        target_weight: d.("0.5"),
        drift_target_weight: d.("0.5"),
        drift_value: drift
      }
    }
  end

  defp draw(allocation, mode) do
    render_component(&Allocation.body/1,
      allocation: allocation,
      mode: mode,
      classification_id: 1,
      selected_segment: nil,
      expanded: MapSet.new([1]),
      parent_map: %{1 => nil},
      parents_with_children: MapSet.new(),
      min_drift_pp: nil,
      flat_sort: Allocation.default_sort(),
      currency: "EUR",
      view_id: nil
    )
  end

  # User story (UX-DR7, #1149):
  # As the operator reading the allocation's drift,
  # I want what is under its target in the loss tone beside its minus,
  # so that an underweight stands out, and a drift that reads zero does not.
  test "a drift is toned as an underweight only where it reads below zero" do
    rows = [
      tree: "tr[data-role='allocation-category']",
      tree: "tr[data-role='allocation-position']",
      tree: "tr[data-role='allocation-cash']",
      flat: "tr[data-role='flat-position']",
      flat: "tr[data-role='flat-cash']"
    ]

    for {drift, printed, tone} <- [
          {"-0.004", "0.00 EUR", []},
          {"-92", "-92.00 EUR", ["is-negative"]},
          {"92", "92.00 EUR", []}
        ],
        {mode, row} <- rows do
      cell =
        drift
        |> Decimal.new()
        |> allocation()
        |> draw(mode)
        |> document()
        |> Floki.find("#{row} td[data-lead]")

      assert {drift, row, text(cell), classes(cell, "td") -- ["num", "col-subject"]} ==
               {drift, row, printed, tone}
    end
  end
end
