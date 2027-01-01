defmodule PortfolixirWeb.ClassificationsPlanSumPropertyTest do
  use PortfolixirWeb.ConnCase
  use ExUnitProperties

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [base_world: 0, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets

  @hundred Decimal.new("100")

  # User story (Sprint 37 A1; #1484, finding R-003; ADR-0040, amendment of
  # 2026-12-05, point 2; the Sprint 37 plan's exit criterion 1):
  # As the operator who types a plan into the editor and then reads it on
  # a dashboard, and as the agent reading it over the API,
  # I want the editor's Σ and the allocation read's sum to be one figure for
  # every tree and every plan,
  # so that the editor never says "100% ✓" over a plan the engine reads as
  # 60 % with 40 % unallocated.
  #
  # Acceptance criteria, for every generated tree (up to six categories, any
  # nesting) and plan (own weights, an explicit 0 among them, position
  # targets, a cash target, each present or absent):
  # - the Σ the editor shows while the plan is typed (`phx-change`), before
  #   anything is stored, equals `top_level_target_sum` of the allocation
  #   read once that plan is stored (story workflow, the sixth rule: the
  #   figure is pinned to the read after the write);
  # - the Σ the editor shows when it loads the stored plan equals it too;
  # - the "Not allocated" row equals `unallocated_remainder`, and is absent
  #   exactly where that is 0;
  # - each parent's "children Σ" hint equals its row's `child_target_sum`,
  #   and is absent exactly where the row has none.
  #
  # Both sides go through their production entry points: the LiveView's form
  # event and mount on the one side, `Allocation.for_portfolio/3` on the
  # other. Percentages are compared as exact Decimals.
  property "the editor's Σ, typed and loaded, is the allocation read's sum", %{conn: conn} do
    world = base_world()

    check all(plan <- plan(), max_runs: 25) do
      tree = build_tree!(plan)

      {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, nil)
      {:ok, _plan} = Targets.ensure_plan(Actor.owner_ui(), world.portfolio.id, tree.id, view: nil)

      {:ok, view, _html} = live(conn, "/classifications/#{tree.id}")
      render_async(view)

      # The cash target is the view's and has its own save (S37 L1): the
      # Σ counts the stored one, so it is saved in its row before the plan
      # is typed. The plan's own rows are still unsaved.
      view |> form("#soll-view-cash-form", %{"cash_target" => plan.cash || ""}) |> render_submit()

      typed =
        view
        |> element("#soll-plan-form")
        |> render_change(form_params(plan, tree))
        |> editor_figures()

      store!(world.portfolio, tree, plan)

      {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, tree.id)
      engine = engine_figures(allocation)

      {:ok, reloaded, _html} = live(conn, "/classifications/#{tree.id}")
      loaded = reloaded |> render_async() |> editor_figures()

      for {label, editor} <- [typed: typed, loaded: loaded] do
        assert_same(editor.sum, engine.sum, "#{label} Σ", plan)
        assert_same(editor.remainder, engine.remainder, "#{label} remainder", plan)

        assert Map.keys(editor.child_sums) |> Enum.sort() ==
                 Map.keys(engine.child_sums) |> Enum.sort(),
               "#{label} children Σ rows differ for #{inspect(plan)}"

        for {category_id, sum} <- engine.child_sums do
          assert_same(
            Map.fetch!(editor.child_sums, category_id),
            sum,
            "#{label} children Σ",
            plan
          )
        end
      end
    end
  end

  # -- the generated plan ------------------------------------------------------

  # A weight in percent with at most two decimal places, as a string the
  # operator could type. Round figures come up often, so plans that sum to
  # exactly 100 % and parents that equal their children are generated too.
  defp percent do
    StreamData.frequency([
      {2, StreamData.member_of(~w(0 5 10 15 20 25 30 40 50 60 75 100))},
      {1, StreamData.map(StreamData.integer(0..10_000), &hundredths/1)}
    ])
  end

  defp hundredths(integer),
    do:
      integer
      |> Decimal.new()
      |> Decimal.div(@hundred)
      |> Decimal.normalize()
      |> Decimal.to_string(:normal)

  defp blank_or(generator, blank_weight),
    do: StreamData.frequency([{blank_weight, StreamData.constant(nil)}, {2, generator}])

  # `parents` names each category's parent by its index in the list, or nil
  # for a root; a parent always comes before its children.
  defp plan do
    gen all(
          size <- StreamData.integer(1..6),
          parents <-
            StreamData.fixed_list(
              for index <- 0..(size - 1) do
                if index == 0,
                  do: StreamData.constant(nil),
                  else:
                    StreamData.one_of([
                      StreamData.constant(nil),
                      StreamData.integer(0..(index - 1))
                    ])
              end
            ),
          weights <- StreamData.list_of(blank_or(percent(), 2), length: size),
          positions <- StreamData.list_of(blank_or(percent(), 8), length: size),
          cash <- blank_or(percent(), 2)
        ) do
      %{parents: parents, weights: weights, positions: positions, cash: cash}
    end
  end

  # -- writing the plan --------------------------------------------------------

  defp build_tree!(plan) do
    unique = System.unique_integer([:positive])

    {:ok, tree} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Generated #{unique}"})

    categories =
      plan.parents
      |> Enum.with_index()
      |> Enum.reduce([], fn {parent_index, index}, built ->
        {:ok, category} =
          Classifications.create_category(Actor.owner_ui(), %{
            classification_id: tree.id,
            name: "Category #{index}",
            parent_id: parent_index && Enum.at(built, parent_index).id
          })

        built ++ [category]
      end)

    securities =
      for {weight, index} <- Enum.with_index(plan.positions) do
        if weight do
          security = create_security!(name: "Generated #{unique}-#{index}", ticker: nil)
          category = Enum.at(categories, index)

          {:ok, _} =
            Classifications.assign_security(Actor.owner_ui(), security.id, tree.id, category.id)

          security
        end
      end

    %{id: tree.id, categories: categories, securities: securities}
  end

  # What the operator types into the plan form: every category's own weight
  # (blank where the plan has none) and each position target.
  defp form_params(plan, tree) do
    weights =
      for {category, weight} <- Enum.zip(tree.categories, plan.weights), into: %{} do
        {Integer.to_string(category.id), weight || ""}
      end

    positions =
      for {category, security, weight} <-
            Enum.zip([tree.categories, tree.securities, plan.positions]),
          weight,
          into: %{} do
        {Integer.to_string(category.id), %{Integer.to_string(security.id) => weight}}
      end

    %{"weights" => weights, "positions" => positions}
  end

  # The same plan stored through the context, as the API's write stores it.
  defp store!(portfolio, tree, plan) do
    category_rows =
      for {category, weight} <- Enum.zip(tree.categories, plan.weights), weight do
        %{"category_id" => category.id, "target_weight" => fraction(weight)}
      end

    position_rows =
      for {category, security, weight} <-
            Enum.zip([tree.categories, tree.securities, plan.positions]),
          weight do
        %{
          "category_id" => category.id,
          "security_id" => security.id,
          "target_weight" => fraction(weight)
        }
      end

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, tree.id, category_rows ++ position_rows)

    {:ok, _} =
      Portfolios.set_cash_target(
        Actor.owner_ui(),
        portfolio,
        plan.cash && Decimal.new(fraction(plan.cash))
      )
  end

  defp fraction(percent),
    do: percent |> Decimal.new() |> Decimal.div(@hundred) |> Decimal.to_string(:normal)

  # -- reading both sides --------------------------------------------------------

  # The editor's figures as the page prints them, in percent.
  defp editor_figures(html) do
    doc = Floki.parse_document!(html)

    child_sums =
      for row <- Floki.find(doc, "#soll-plan-form tbody tr.soll-row"),
          [id] <-
            [Floki.attribute(row, "[id^='soll-weight-'], [id^='soll-position-sum-']", "id")],
          hint = printed_percent(row, "[data-role='soll-child-hint']"),
          into: %{} do
        {id |> String.split("-") |> List.last() |> String.to_integer(), hint}
      end

    %{
      sum: printed_percent(doc, "[data-role='soll-sum']"),
      remainder: printed_percent(doc, "[data-role='soll-remainder']"),
      child_sums: child_sums
    }
  end

  # The one percentage an element prints, or nil where the element is absent.
  defp printed_percent(node, selector) do
    case Floki.find(node, selector) do
      [] ->
        nil

      [element] ->
        [_, figure] = Regex.run(~r/(-?[\d.,]+)\s*%/, Floki.text(element))
        figure |> String.replace(",", "") |> Decimal.new()
    end
  end

  # The allocation read's figures, restated in percent.
  defp engine_figures(allocation) do
    remainder = allocation.unallocated_remainder

    %{
      sum: Decimal.mult(allocation.top_level_target_sum, @hundred),
      remainder: unless(Decimal.equal?(remainder, 0), do: Decimal.mult(remainder, @hundred)),
      child_sums:
        for(
          row <- allocation.categories,
          row.child_target_sum,
          into: %{},
          do: {row.category_id, Decimal.mult(row.child_target_sum, @hundred)}
        )
    }
  end

  defp assert_same(nil, nil, _label, _plan), do: :ok

  defp assert_same(editor, engine, label, plan) do
    assert match?(%Decimal{}, editor) and match?(%Decimal{}, engine) and
             Decimal.equal?(editor, engine),
           "#{label}: the editor shows #{inspect(editor)}, the allocation read " <>
             "#{inspect(engine)}, for #{inspect(plan)}"
  end
end
