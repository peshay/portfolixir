defmodule Portfolixir.Portfolios.TargetsEditPlanTest do
  # One save of the plan editor (ADR-0030, amendment of 2026-12-05): what
  # `Targets.edit_plan/5` writes and clears of a plan for a form, and what
  # `Targets.preview_edit/4` counts of it. A target written, read or deleted
  # by itself stands in targets_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      category!: 2,
      create_security!: 1,
      portfolio!: 1,
      stored_targets: 1,
      tree!: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios.Targets

  setup do
    tree = tree!("Strategy")
    [core, satellite] = for name <- ["Core", "Satellite"], do: category!(tree, name)

    [alpha, beta] =
      for name <- ["Alpha", "Beta"] do
        security = create_security!(name: name, ticker: nil)
        assign!(security, core)
        security
      end

    %{
      portfolio: portfolio!("Local Portfolio"),
      tree: tree,
      core: core,
      satellite: satellite,
      alpha: alpha,
      beta: beta
    }
  end

  defp d(value), do: Decimal.new(value)

  # The plan's stored rows as `{category_id, security_id | nil} => weight`.
  defp stored_rows(%{portfolio: portfolio}) do
    for {category_id, security_id, weight} <- stored_targets(portfolio),
        into: %{},
        do: {{category_id, security_id}, weight}
  end

  defp save(world, form, opts \\ []),
    do: Targets.edit_plan(Actor.owner_ui(), world.portfolio.id, world.tree.id, form, opts)

  defp preview(world, form, opts \\ []),
    do: Targets.preview_edit(world.portfolio.id, world.tree.id, form, opts)

  defp store!(world, entries) do
    {:ok, _} = Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.tree.id, entries)
    :ok
  end

  # User story (S37 W1; R-057 and R-014 of the architecture review of
  # 2026-11-24; ADR-0030, amendment of 2026-12-05, points 1, 2 and 4):
  # As the operator saving the plan editor (and the agent that writes the
  # same plan over the API),
  # I want the context to decide what one save writes and clears from what
  # the form carried and what it sent back,
  # so that the page holds the form and no rule, and a save never rewrites
  # a row whose field I did not change.
  #
  # Acceptance criteria:
  # - `edit_plan/5` takes the form: per carried category field and per
  #   carried position field the weight sent back, `nil` for a blank one.
  # - A save that changes nothing writes nothing and journals nothing, the
  #   cash target included, and creates no plan.
  test "a save that changes nothing writes and journals nothing", world do
    %{core: core, satellite: satellite, alpha: alpha} = world

    # Two explicit writes that disagree (ADR-0030 §2): both stay stored.
    store!(world, [%{category_id: core.id, target_weight: "0.5"}])
    store!(world, [%{category_id: core.id, security_id: alpha.id, target_weight: "0.3"}])
    store!(world, [%{category_id: satellite.id, target_weight: "0.4"}])
    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, d("0.1"))

    mark = journal_mark()

    # What the editor carries for this plan: Core as "Σ positions" (no
    # field), its position and Satellite's field. The cash target is no
    # field of the plan form (S37 L1) and stays as stored.
    form = %{
      categories: %{satellite.id => d("0.40")},
      positions: %{{core.id, alpha.id} => d("0.3"), {core.id, world.beta.id} => nil}
    }

    assert {:ok, %{changed?: false, written: [], cleared: 0}} = save(world, form)

    assert entries_since(mark) == []

    assert stored_rows(world) == %{
             {core.id, nil} => "0.5",
             {core.id, alpha.id} => "0.3",
             {satellite.id, nil} => "0.4"
           }

    # A blank form over no plan writes nothing either, and creates no plan.
    named = view!("Stocks", :all)
    mark = journal_mark()

    assert {:ok, %{changed?: false}} =
             save(world, %{categories: %{core.id => nil}}, view: named.id)

    assert entries_since(mark) == []
    assert Targets.list_plans(world.portfolio.id, view: named.id) == []
  end

  # Acceptance criteria (point 2, first rule):
  # - A category that has position rows after the save gets no explicit
  #   weight written: a weight the form sent for it is not stored.
  # - When the save changes one of its position rows, its row follows the
  #   positions' sum, as the editor's save did before the rule moved; an
  #   untouched category's row is left as it is.
  test "a category with position rows takes no weight from the form", world do
    %{core: core, alpha: alpha, beta: beta} = world

    store!(world, [%{category_id: core.id, target_weight: "0.5"}])

    assert {:ok, %{changed?: true}} =
             save(world, %{
               categories: %{core.id => d("0.9")},
               positions: %{{core.id, alpha.id} => d("0.08"), {core.id, beta.id} => d("0.52")}
             })

    assert stored_rows(world) == %{
             {core.id, nil} => "0.6",
             {core.id, alpha.id} => "0.08",
             {core.id, beta.id} => "0.52"
           }

    # No position row changed: the weight sent for the category is ignored.
    mark = journal_mark()

    assert {:ok, %{changed?: false}} =
             save(world, %{
               categories: %{core.id => d("0.9")},
               positions: %{{core.id, alpha.id} => d("0.08"), {core.id, beta.id} => d("0.52")}
             })

    assert entries_since(mark) == []
    assert stored_rows(world)[{core.id, nil}] == "0.6"
  end

  # Acceptance criteria (point 2, second rule):
  # - A category whose last position row the save clears loses its row too.
  # - Unless the same save carries an explicit weight for it.
  test "clearing the last position row clears the category's row", world do
    %{core: core, alpha: alpha, beta: beta} = world

    rows = [
      %{category_id: core.id, target_weight: "0.3"},
      %{category_id: core.id, security_id: alpha.id, target_weight: "0.1"},
      %{category_id: core.id, security_id: beta.id, target_weight: "0.2"}
    ]

    store!(world, rows)

    # One of two cleared: the category keeps a position, its row follows.
    assert {:ok, %{cleared: 1}} = save(world, %{positions: %{{core.id, alpha.id} => nil}})

    assert stored_rows(world) == %{
             {core.id, nil} => "0.2",
             {core.id, beta.id} => "0.2"
           }

    # The last one cleared: the row goes with it.
    assert {:ok, %{cleared: 2, written: []}} =
             save(world, %{positions: %{{core.id, beta.id} => nil}})

    assert stored_rows(world) == %{}

    # With an explicit weight in the same save, the category keeps a row.
    store!(world, rows)

    assert {:ok, %{cleared: 2}} =
             save(world, %{
               categories: %{core.id => d("0.35")},
               positions: %{{core.id, alpha.id} => nil, {core.id, beta.id} => nil}
             })

    assert stored_rows(world) == %{{core.id, nil} => "0.35"}
  end

  # Acceptance criteria (point 2, third rule, the new one; R-014):
  # - A blank category field that the form carried clears the stored row.
  # - A field the form did not carry is left alone.
  # - A blank field without a stored row writes nothing.
  test "a blank category field the form carried clears its row", world do
    %{core: core, satellite: satellite} = world

    store!(world, [
      %{category_id: core.id, target_weight: "0.6"},
      %{category_id: satellite.id, target_weight: "0.4"}
    ])

    mark = journal_mark()

    assert {:ok, %{changed?: true, cleared: 1, written: []}} =
             save(world, %{categories: %{satellite.id => nil}})

    assert stored_rows(world) == %{{core.id, nil} => "0.6"}

    assert [%{resource_type: "target", operation: :delete}] = entries_since(mark)
    mark = journal_mark()
    assert {:ok, %{changed?: false}} = save(world, %{categories: %{satellite.id => nil}})
    assert entries_since(mark) == []
    assert stored_rows(world) == %{{core.id, nil} => "0.6"}
  end

  # Acceptance criteria (point 2, fourth rule; ADR-0030 §2):
  # - A stale position row the save did not change is left as it is, and
  #   does not block the save.
  # - A changed stale row goes to the write, which refuses it with the
  #   reason; the refused save changes nothing, a clear of the same save
  #   included.
  test "an unchanged stale position row is left as it is", world do
    %{core: core, satellite: satellite, alpha: alpha, beta: beta} = world

    store!(world, [
      %{category_id: core.id, security_id: alpha.id, target_weight: "0.08"},
      %{category_id: core.id, security_id: beta.id, target_weight: "0.2"}
    ])

    assign!(alpha, satellite)

    assert {:ok, %{changed?: true}} =
             save(world, %{
               positions: %{{core.id, alpha.id} => d("0.08"), {core.id, beta.id} => d("0.25")}
             })

    assert {:error, {:security_category_mismatch, _, _}} =
             save(world, %{
               positions: %{{core.id, alpha.id} => d("0.09"), {core.id, beta.id} => nil}
             })

    assert stored_rows(world) == %{
             {core.id, nil} => "0.33",
             {core.id, alpha.id} => "0.08",
             {core.id, beta.id} => "0.25"
           }
  end

  # User story (S37 W1; R-014, run 3; the amendment's point 3):
  # As the operator copying another view's plan over this view's plan,
  # I want the save to replace the plan,
  # so that the stored plan is the copy and not the union of both.
  #
  # Acceptance criteria:
  # - With `replace: true` the save also clears every stored row whose
  #   field the form did not carry, in the save's one transaction: a refused
  #   write leaves every row.
  # - `preview_edit/4` answers how many rows the save would write and clear
  #   without writing, and the save then does exactly that.
  test "a save with replace: true clears the rows the form does not carry", world do
    %{core: core, satellite: satellite, alpha: alpha, beta: beta} = world

    extra = category!(world.tree, "Extra")

    stored = [
      %{category_id: satellite.id, target_weight: "0.4"},
      %{category_id: extra.id, target_weight: "0.1"},
      %{category_id: core.id, target_weight: "0.2"},
      %{category_id: core.id, security_id: beta.id, target_weight: "0.2"}
    ]

    store!(world, stored)

    form = %{
      categories: %{satellite.id => nil},
      positions: %{{core.id, alpha.id} => d("0.7")}
    }

    assert preview(world, form, replace: true) ==
             %{written: 2, cleared: 3}

    assert preview(world, form) == %{written: 2, cleared: 1}

    # A view without a plan has nothing to clear; another tree's plan is
    # none the save would take.
    assert preview(world, form, replace: true, view: view!("Stocks", :all)) ==
             %{written: 2, cleared: 0}

    {:ok, foreign} =
      Targets.ensure_plan(Actor.owner_ui(), world.portfolio.id, tree!("Regions").id)

    assert preview(world, form, plan: foreign.id) == %{written: 0, cleared: 0}
    assert save(world, form, plan: foreign.id) == {:error, :plan_mismatch}

    # Refused whole: a weight above 100 % rolls the clears back.
    assert {:error, %Ecto.Changeset{}} =
             save(world, put_in(form, [:positions, {core.id, alpha.id}], d("1.7")), replace: true)

    assert map_size(stored_rows(world)) == 4

    assert {:ok, %{cleared: 3, written: written}} = save(world, form, replace: true)
    assert length(written) == 2

    assert stored_rows(world) == %{
             {core.id, nil} => "0.7",
             {core.id, alpha.id} => "0.7"
           }
  end

  # Acceptance criteria (S37 closing act, W; the amendment's point 3):
  # - With `replace: true` a stored category row beside position rows the
  #   save does not change follows their sum, and `preview_edit/4` counts it
  #   as written; without `replace:` it is left, as a row the form did not
  #   carry.
  # - A category without a stored row gets none from an unchanged copy.
  test "a save with replace: true rewrites a category row beside unchanged positions", world do
    %{core: core, alpha: alpha} = world

    store!(world, [%{category_id: core.id, security_id: alpha.id, target_weight: "0.3"}])
    form = %{categories: %{}, positions: %{{core.id, alpha.id} => d("0.3")}}

    assert preview(world, form, replace: true) ==
             %{written: 0, cleared: 0}

    store!(world, [%{category_id: core.id, target_weight: "0.5"}])

    assert {:ok, %{changed?: false}} = save(world, form)

    assert preview(world, form, replace: true) ==
             %{written: 1, cleared: 0}

    assert {:ok, %{cleared: 0, written: [_row], changed?: true}} =
             save(world, form, replace: true)

    assert stored_rows(world) == %{
             {core.id, nil} => "0.3",
             {core.id, alpha.id} => "0.3"
           }

    assert {:ok, %{changed?: false}} = save(world, form, replace: true)
  end

  # Acceptance criteria (Sprint 37 L1, #1531; ADR-0027, note of 2026-12-05):
  # - A plan save never writes the view's cash target: `edit_plan/5` takes
  #   no `cash:` option any more and refuses one, and a save beside a stored
  #   cash target leaves it and journals no plan row for it.
  test "a save takes no cash target: it is the view's, saved on its own", world do
    %{core: core} = world
    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, d("0.05"))

    assert_raise ArgumentError, fn -> save(world, %{}, cash: d("0.4")) end
    assert_raise ArgumentError, fn -> save(world, %{}, cash: nil) end

    # The first save creates the tree's plan, the second writes a target alone.
    assert {:ok, %{changed?: true}} = save(world, %{categories: %{core.id => d("0.6")}})
    mark = journal_mark()

    assert {:ok, %{changed?: true}} = save(world, %{categories: %{core.id => d("0.7")}})
    assert [%{resource_type: "target"}] = entries_since(mark)
    assert digits(Targets.get_cash_target(world.portfolio.id)) == "0.05"
  end

  # A form value that is no Decimal is refused before anything is read.
  test "a save refuses a form weight that is no Decimal", world do
    assert save(world, %{categories: %{world.core.id => "0.5"}}) == {:error, :invalid_weight}
    assert save(world, %{positions: %{{world.core.id, 1} => 0.5}}) == {:error, :invalid_weight}
    assert preview(world, %{categories: %{world.core.id => "0.5"}}) == %{written: 0, cleared: 0}
    assert stored_rows(world) == %{}
  end
end
