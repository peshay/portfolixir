defmodule PortfolixirWeb.ClassificationsPlanFollowsTreeTest do
  # S37 W2 (#1521; R-015 of the architecture review of 2026-11-24): the plan
  # editor and the tree above it are one page, and an edit of the tree loads
  # the plan again. The tests drive the page's own controls: the category's
  # × and the dialog's confirm, the "New category" form, the edit form's
  # parent, the event the drag-and-drop hook pushes, and `#soll-plan-form`.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      category!: 2,
      create_security!: 1,
      put_targets!: 2,
      put_targets!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 3, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Targets

  setup do
    world = base_world()
    tree = tree!("Strategy")
    [equity, bonds] = for name <- ["Equity", "Bonds"], do: category!(tree, name)
    put_targets!(world, [{equity, "0.6"}, {bonds, "0.4"}])

    Map.merge(world, %{tree: tree, equity: equity, bonds: bonds})
  end

  defp open_tree(conn, tree, query \\ ""),
    do: open(conn, "/classifications/#{tree.id}#{query}")

  defp stored_weights(ctx) do
    ctx.portfolio.id
    |> Targets.list_targets(classification_id: ctx.tree.id)
    |> Map.new(&{&1.category_id, Decimal.to_string(Decimal.normalize(&1.target_weight))})
  end

  defp sum_cell(view), do: text(view, "[data-role='soll-sum']", sep: "")

  defp remainder(view), do: text(view, "[data-role='soll-remainder']", sep: "")

  # The categories the editor warns of: a target, and no position under it.
  defp warned(view) do
    view
    |> texts("#soll-plan-form .soll-row__name")
    |> Enum.filter(&(&1 =~ "no assigned positions"))
  end

  defp delete_category!(view, category) do
    view
    |> element("button[phx-click='ask_delete_category'][phx-value-id='#{category.id}']")
    |> render_click()

    view |> element("button[phx-click='confirm_delete_preview']") |> render_click()
    assert has_element?(view, "#classifications-result", "Category deleted")
  end

  defp create_category!(view, ctx, name) do
    view |> form("form.category-form") |> render_submit(%{"category" => %{"name" => name}})
    assert has_element?(view, "#classifications-result", "Category created")

    ctx.tree.id
    |> Classifications.list_categories()
    |> Enum.find(&(&1.name == name))
  end

  defp type!(view, weights),
    do: view |> form("#soll-plan-form") |> render_change(%{"weights" => weights})

  # User story (#1521; R-015, the audit's three cases and the move it did
  # not run, their assertions turned round):
  # As the operator editing a tree and its target plan in one visit,
  # I want the plan editor to follow every edit of the tree,
  # so that the Σ I read is the plan that is stored and the plan I am
  # typing, not the tree as it was when the page opened.
  #
  # Acceptance criteria:
  # - A targeted category deleted on the page takes its weight out of the Σ:
  #   60 % with "Not allocated 40 %", not "100% ✓"; it is what is stored.
  # - A weight typed for a category just created counts in the Σ, and the
  #   save stores what the Σ showed.
  # - A category moved under another parent is summed where it now sits.
  # - A security assigned on the page is offered as a position row, and no
  #   longer once it is unassigned.
  # - A category with a target and no position says so, since no booking can
  #   reach the target (#501); the warning goes and comes with the position.
  test "a targeted category deleted on the page leaves the plan's sum",
       %{conn: conn} = ctx do
    view = open_tree(conn, ctx.tree)
    assert sum_cell(view) =~ "100%"
    assert has_element?(view, "[data-role='soll-sum'] .soll-ok")

    delete_category!(view, ctx.bonds)

    assert sum_cell(view) == "60%"
    refute has_element?(view, "[data-role='soll-sum'] .soll-ok")
    assert remainder(view) == "40%"
    assert stored_weights(ctx) == %{ctx.equity.id => "0.6"}
  end

  test "a weight typed for a category just created counts in the sum",
       %{conn: conn} = ctx do
    view = open_tree(conn, ctx.tree)
    gold = create_category!(view, ctx, "Gold")
    assert sum_cell(view) =~ "100%"

    typed = %{"#{gold.id}" => "10"}
    type!(view, typed)

    assert sum_cell(view) =~ "110%"
    assert has_element?(view, "[data-role='soll-sum'] .soll-bad")
    refute has_element?(view, "[data-role='soll-sum'] .soll-ok")

    # What the Σ showed is what the save stores.
    view |> form("#soll-plan-form") |> render_submit(%{"weights" => typed})

    assert stored_weights(ctx) == %{
             ctx.equity.id => "0.6",
             ctx.bonds.id => "0.4",
             gold.id => "0.1"
           }

    assert sum_cell(view) =~ "110%"
  end

  test "a category moved under another parent is summed where it now sits",
       %{conn: conn} = ctx do
    view = open_tree(conn, ctx.tree)
    assert sum_cell(view) =~ "100%"

    render_hook(view, "update_category", %{
      "category" => %{"id" => to_string(ctx.bonds.id), "parent_id" => to_string(ctx.equity.id)}
    })

    # Equity's own 60 % is the plan's; Bonds' 40 % now sits below it.
    assert sum_cell(view) == "60%"
    assert remainder(view) == "40%"

    assert text(view, "[data-role='soll-child-hint']", sep: "") == "children Σ 40%"
  end

  test "a security assigned on the page is offered as a position row",
       %{conn: conn} = ctx do
    timber = create_security!(name: "Timber AG", ticker: "TIM")
    view = open_tree(conn, ctx.tree)
    refute has_element?(view, "#soll-positions-toggle-#{ctx.equity.id}")
    # The note above the tree that asks to file the unsorted ones.
    assert has_element?(view, "[data-role='assignment-nudge']")
    assert warned(view) == ["Equity no assigned positions", "Bonds no assigned positions"]

    render_hook(view, "assign_security", %{
      "security_id" => timber.id,
      "classification_id" => ctx.tree.id,
      "category_id" => ctx.equity.id
    })

    assert has_element?(view, "#soll-positions-toggle-#{ctx.equity.id}", "Position (1)")
    assert has_element?(view, "#soll-position-#{ctx.equity.id}-#{timber.id}")
    refute has_element?(view, "[data-role='assignment-nudge']")
    assert warned(view) == ["Bonds no assigned positions"]

    render_hook(view, "unassign", %{
      "security_id" => timber.id,
      "classification_id" => ctx.tree.id
    })

    refute has_element?(view, "#soll-positions-toggle-#{ctx.equity.id}")
    refute has_element?(view, "#soll-position-#{ctx.equity.id}-#{timber.id}")
    assert warned(view) == ["Equity no assigned positions", "Bonds no assigned positions"]
  end

  # User story (#1521, the second half of the row):
  # As the operator who typed weights and then edits the tree before saving,
  # I want what I typed kept where its row still exists,
  # so that an edit of the tree does not cost me the plan I was writing.
  #
  # Acceptance criteria:
  # - A weight typed and not saved stays in its field after a category is
  #   created, another is deleted and a security is assigned; a field I
  #   emptied stays empty. The Σ counts what the fields hold.
  # - A typed weight whose category is deleted goes with its row.
  # - A typed position target stays while its row exists and goes when the
  #   security is unassigned; the category takes a weight again.
  # - Nothing typed is written before "Save plan".
  # - A pending "Copy from another view…" stays pending: its note is still
  #   shown, counted again against the tree as it is now, and the save
  #   still replaces the plan.
  # - An editor nobody typed in shows what is stored after the edit.
  test "what is typed and not saved is kept where its row still exists",
       %{conn: conn} = ctx do
    timber = create_security!(name: "Timber AG", ticker: "TIM")
    view = open_tree(conn, ctx.tree)

    type!(view, %{"#{ctx.equity.id}" => "50", "#{ctx.bonds.id}" => ""})
    assert sum_cell(view) == "50%"

    gold = create_category!(view, ctx, "Gold")
    assert has_element?(view, "#soll-weight-#{ctx.equity.id}[value='50']")
    assert has_element?(view, "#soll-weight-#{ctx.bonds.id}[value='']")
    assert has_element?(view, "#soll-weight-#{gold.id}[value='']")
    assert sum_cell(view) == "50%"

    type!(view, %{"#{gold.id}" => "25"})
    assert sum_cell(view) == "75%"

    render_hook(view, "assign_security", %{
      "security_id" => timber.id,
      "classification_id" => ctx.tree.id,
      "category_id" => ctx.bonds.id
    })

    assert has_element?(view, "#soll-weight-#{ctx.equity.id}[value='50']")
    assert has_element?(view, "#soll-weight-#{gold.id}[value='25']")
    assert sum_cell(view) == "75%"

    # The typed weight of a deleted category goes with its row.
    delete_category!(view, gold)
    refute has_element?(view, "#soll-weight-#{gold.id}")
    assert has_element?(view, "#soll-weight-#{ctx.equity.id}[value='50']")
    assert sum_cell(view) == "50%"
    assert remainder(view) == "50%"

    # Nothing was written on the way.
    assert stored_weights(ctx) == %{ctx.equity.id => "0.6", ctx.bonds.id => "0.4"}

    view
    |> form("#soll-plan-form")
    |> render_submit(%{"weights" => %{"#{ctx.equity.id}" => "50", "#{ctx.bonds.id}" => ""}})

    assert stored_weights(ctx) == %{ctx.equity.id => "0.5"}
    assert sum_cell(view) == "50%"
  end

  test "a typed position target goes when its security is unassigned",
       %{conn: conn} = ctx do
    timber = create_security!(name: "Timber AG", ticker: "TIM")

    assign!(timber, ctx.bonds)

    view = open_tree(conn, ctx.tree)

    typed = %{"positions" => %{"#{ctx.bonds.id}" => %{"#{timber.id}" => "15"}}}
    view |> form("#soll-plan-form") |> render_change(typed)

    # Bonds follows its position: 60 % + 15 %. Its own field is gone from
    # the form, so the next input no longer carries its 40 %.
    assert sum_cell(view) == "75%"
    assert has_element?(view, "#soll-position-sum-#{ctx.bonds.id}")
    view |> form("#soll-plan-form") |> render_change(typed)

    gold = create_category!(view, ctx, "Gold")
    assert has_element?(view, "#soll-position-#{ctx.bonds.id}-#{timber.id}[value='15']")
    assert has_element?(view, "#soll-weight-#{gold.id}[value='']")
    assert sum_cell(view) == "75%"

    render_hook(view, "unassign", %{
      "security_id" => timber.id,
      "classification_id" => ctx.tree.id
    })

    # The row is gone, so its typed target is. Bonds takes a weight again:
    # a field the form did not carry, so it shows the stored 40 %.
    refute has_element?(view, "#soll-position-#{ctx.bonds.id}-#{timber.id}")
    assert has_element?(view, "#soll-weight-#{ctx.bonds.id}[value='40']")
    assert has_element?(view, "#soll-weight-#{ctx.equity.id}[value='60']")
    assert sum_cell(view) =~ "100%"
  end

  test "a pending copy stays pending across an edit of the tree", %{conn: conn} = ctx do
    {:ok, named} = Buckets.create_view(Actor.owner_ui(), %{name: "Stocks"})
    timber = category!(ctx.tree, "Timber")

    # This view's plan holds a row the source ("Everything": Equity 60 %,
    # Bonds 40 %) does not, so the copy removes one stored row.
    put_targets!(ctx, [{ctx.bonds, "0.3"}, {timber, "0.1"}], view: named.id)

    view = open_tree(conn, ctx.tree, "?view=#{named.id}")
    view |> element("#soll-copy-form") |> render_change(%{"copy_from" => "total"})

    note = fn -> text(view, "[data-role='soll-copy-preview']", sep: "") end
    assert note.() == "Saving replaces this plan with the copy: 1 stored row is removed."
    assert sum_cell(view) =~ "100%"

    gold = create_category!(view, ctx, "Gold")

    assert has_element?(view, "#soll-weight-#{ctx.equity.id}[value='60']")
    assert has_element?(view, "#soll-weight-#{ctx.bonds.id}[value='40']")
    assert has_element?(view, "#soll-weight-#{timber.id}[value='']")
    assert has_element?(view, "#soll-weight-#{gold.id}[value='']")
    assert sum_cell(view) =~ "100%"
    assert note.() == "Saving replaces this plan with the copy: 1 stored row is removed."

    # The stored row the copy would have removed goes with its category, and
    # the note counts again: nothing is left for the save to remove.
    delete_category!(view, timber)
    assert sum_cell(view) =~ "100%"
    assert note.() == "Saving replaces this plan with the copy: 0 stored rows are removed."

    view |> form("#soll-plan-form") |> render_submit()

    assert has_element?(view, "#classifications-result", "Plan saved")
    refute has_element?(view, "[data-role='soll-copy-preview']")

    stored =
      ctx.portfolio.id
      |> Targets.list_targets(classification_id: ctx.tree.id, view: named.id)
      |> Map.new(&{&1.category_id, Decimal.to_string(Decimal.normalize(&1.target_weight))})

    assert stored == %{ctx.equity.id => "0.6", ctx.bonds.id => "0.4"}
  end

  test "an editor nobody typed in shows what is stored after the edit",
       %{conn: conn} = ctx do
    view = open_tree(conn, ctx.tree)

    # Another writer changes the plan while the page is open.
    put_targets!(ctx, [{ctx.equity, "0.3"}])

    create_category!(view, ctx, "Gold")

    assert has_element?(view, "#soll-weight-#{ctx.equity.id}[value='30']")
    assert sum_cell(view) == "70%"
  end
end
