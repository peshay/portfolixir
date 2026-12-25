defmodule PortfolixirWeb.DeletePreviewDialogLiveTest do
  # Deleting a classification, a category or a view through the app's own
  # dialog (Sprint 26 V4, F21, #894; board 04, pick A "counts only"): a page's
  # button opens it on the delete's dry run, and the confirm deletes what it
  # listed. What the dialog says for given data is delete_preview_dialog_test.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      policy_rule!: 3,
      policy_rule!: 4,
      put_targets!: 2,
      put_targets!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, settle: 1, text: 2, texts: 3]

  alias Portfolixir.Buckets
  alias Portfolixir.Classifications

  @dialog "#delete-preview-dialog"
  @confirm "#delete-preview-confirm"
  @cancel @dialog <> " [data-role='delete-preview-cancel']"

  # The tree "Strategy": the category "Growth" with one security, and below it
  # "Growth income" with another. A plan of Everything has a target on the
  # child, one of the view "Held scope" a target on the root. "Bare scope" is a
  # view with nothing on it, "Quillfeather" a security in no category.
  setup do
    world = base_world(name: "Dialog Portfolio")

    [first, second, third] =
      for name <- ["Northwind Harbour Logistics AG", "Larkspur Robotics", "Quillfeather Paper SE"],
          do: create_security!(name: name, ticker: nil)

    tree = tree!("Strategy")
    root = category!(tree, "Growth")
    child = category!(tree, "Growth income", parent_id: root.id)
    assign!(first, root)
    assign!(second, child)

    held = view!("Held scope", :all)
    put_targets!(world, [{child, "0.4"}])
    put_targets!(world, [{root, "0.5"}], view: held)

    %{
      world: world,
      securities: [first, second, third],
      third: third,
      tree: tree,
      root: root,
      child: child,
      held: held,
      bare: view!("Bare scope", :all)
    }
  end

  # The tree page loads its holdings and per-category results in tasks
  # (`PortfolixirWeb.CappedAsync`), at mount and again after its tree changes.
  # They share this async test's one sandbox connection (#1425), so a test lets
  # them land before the next database work and before it ends: `open/2` after
  # the mount, `settle/1` after a confirm, which may reload the tree.
  defp open_tree(conn, tree), do: open(conn, "/classifications/#{tree.id}")

  defp confirm(view) do
    answer = view |> element(@confirm) |> render_click()
    if is_binary(answer), do: settle(view)
    answer
  end

  # Presses a delete button; the dialog asks, and the browser does not as well.
  defp ask(view, button) do
    assert attribute(view, button, "data-confirm") == nil
    view |> element(button) |> render_click()
    view
  end

  defp ask_tree(view), do: ask(view, "header.detail-head button.button-danger")

  defp ask_category(view, category),
    do: ask(view, "button[phx-click='ask_delete_category'][phx-value-id='#{category.id}']")

  defp ask_view(buckets, view) do
    buckets
    |> element("button.row-actions__kebab[phx-value-kind='view'][phx-value-id='#{view.id}']")
    |> render_click()

    ask(buckets, "[role='menu'] button[phx-click='ask_delete_view'][phx-value-id='#{view.id}']")
  end

  # What the dialog says: its title, its box and its lines.
  defp title(view), do: text(view, "#delete-preview-title")
  defp subject(view), do: text(view, @dialog <> " [data-role='delete-preview-subject']")

  defp lines(view),
    do: texts(view, @dialog <> " [data-role='delete-preview-removes'] li", sep: "")

  # What the API says the same delete removes, a count per kind with rows.
  defp would_remove(path) do
    answer = api_conn() |> delete(path <> "?dry_run=true") |> json_response(200)

    for {kind, %{"count" => count}} <- answer["data"]["would_remove"],
        count > 0,
        into: %{},
        do: {kind, count}
  end

  # User story (V4, #894; board 04):
  # As the operator deleting a classification, a branch of it or a view,
  # I want the confirmation to say what goes with it, read from the delete's
  # own dry run,
  # so that I know what I give up before I give it up.
  #
  # Acceptance criteria:
  # - The button opens the app's dialog, with no browser confirmation. Its box
  #   names the subject, and its lines count what the API's `dry_run=true`
  #   counts for the same delete.
  # - Confirming deletes it with its rows; the page says so.
  test "a classification's dialog lists the dry run's counts, and its confirm deletes",
       %{conn: conn, tree: tree, child: child} do
    assert would_remove("/api/v1/classifications/#{tree.id}") == %{
             "classifications" => 1,
             "categories" => 2,
             "assignments" => 2,
             "target_plans" => 2,
             "targets" => 2
           }

    view = conn |> open_tree(tree) |> ask_tree()

    assert title(view) == "Delete classification"
    assert subject(view) == "Strategy 2 categories · 2 levels"

    assert lines(view) == [
             "2 categories",
             "2 security assignments",
             "2 target plans",
             "2 target weights"
           ]

    assert {:error, {:live_redirect, %{to: "/classifications"}}} = confirm(view)
    refute Classifications.get_classification(tree.id)
    refute Classifications.get_category(child.id)
  end

  test "the classification index's row menu opens the same dialog", %{conn: conn, tree: tree} do
    {:ok, view, _html} = live(conn, "/classifications")
    view |> element("#tree-kebab-#{tree.id}") |> render_click()
    ask(view, "#tree-delete-#{tree.id}")

    assert title(view) == "Delete classification"
    assert "2 categories" in lines(view)

    view |> element(@confirm) |> render_click()
    refute Classifications.get_classification(tree.id)
  end

  test "a category's dialog counts the branch, and its confirm deletes it",
       %{conn: conn, tree: tree, root: root, child: child} do
    assert would_remove("/api/v1/classifications/#{tree.id}/categories/#{root.id}") ==
             %{"categories" => 2, "assignments" => 2, "targets" => 2}

    view = conn |> open_tree(tree) |> ask_category(root)

    assert title(view) == "Delete category"
    assert subject(view) == "Growth Category in Strategy 0 positions"

    assert lines(view) == [
             "“Growth” and 1 category below it",
             "2 security assignments",
             "2 target weights"
           ]

    confirm(view)
    assert text(view, "#classifications-result-status") =~ "Category deleted"
    refute has_element?(view, @dialog)
    refute Classifications.get_category(root.id)
    refute Classifications.get_category(child.id)
  end

  test "a view's dialog lists its plan, or that nothing else goes",
       %{conn: conn, held: held, bare: bare} do
    assert %{"views" => 1, "target_plans" => 1, "targets" => 1} =
             would_remove("/api/v1/views/#{held.id}")

    {:ok, buckets, _html} = live(conn, "/buckets")
    ask_view(buckets, held)

    assert title(buckets) == "Delete view"
    # The box names the view as its row does, but for the amount.
    assert subject(buckets) ==
             "#{held.name} All depots, cash accounts and positions · no filters 0 positions 1 account"

    assert lines(buckets) == ["1 target plan", "1 target weight"]

    buckets |> element(@confirm) |> render_click()
    assert text(buckets, "#buckets-result-status") =~ "View deleted"
    refute Buckets.get_view(held.id)

    ask_view(buckets, bare)
    assert lines(buckets) == []
    assert has_element?(buckets, @dialog <> " [data-role='delete-preview-nothing']")
  end

  # User story (V4, #894; board 04, ADR-0049 §8; #871, pick G6-A):
  # As the operator deleting something a policy rule reads,
  # I want the dialog to say so before I click delete, naming the rules,
  # so that I do not confirm a delete that will be refused.
  #
  # Acceptance criteria:
  # - Whichever of the three is deleted, the dialog names the rules that read
  #   it, or a part of it, each linked to Risk in the view it applies in, and
  #   has no delete button.
  # - The confirm event, sent anyway, deletes nothing.
  test "a delete a rule blocks names the rule and has no delete button",
       %{conn: conn, world: world, tree: tree, root: root, held: held} do
    band = %{
      subject_type: "category",
      classification_id: tree.id,
      category_id: root.id,
      measure: "drift",
      kind: "band",
      lower: "-3",
      upper: "3",
      severity: "warn"
    }

    cap = %{
      subject_type: "view",
      subject_view_id: held.id,
      measure: "weight",
      kind: "cap",
      threshold: "5",
      severity: "hard"
    }

    spread = %{
      subject_type: "basis",
      measure: "hhi",
      kind: "cap",
      threshold: "2500",
      severity: "warn"
    }

    policy_rule!(world, "Growth in band", band, view_id: held.id)
    policy_rule!(world, "Held scope small", cap)
    policy_rule!(world, "Held scope spread", spread, view_id: held.id)

    everything = "/risk?view=total"
    inside = "/risk?view=#{held.id}"
    growth = {"Growth in band", inside, "“Growth in band” (in force, view “#{held.name}”)"}

    view = conn |> open_tree(tree) |> ask_category(root)
    assert refusal(view) == [growth]

    render_click(view, "confirm_delete_preview", %{"kind" => "category", "id" => "#{root.id}"})
    settle(view)
    assert Classifications.get_category(root.id)

    assert view |> ask_tree() |> refusal() == [growth]
    confirmed = %{"kind" => "classification", "id" => "#{tree.id}"}
    render_click(view, "confirm_delete_preview", confirmed)
    settle(view)
    assert Classifications.get_classification(tree.id)

    {:ok, buckets, _html} = live(conn, "/buckets")

    assert buckets |> ask_view(held) |> refusal() |> Enum.sort() == [
             growth,
             {"Held scope small", everything, "“Held scope small” (in force, view “Everything”)"},
             {"Held scope spread", inside, "“Held scope spread” (in force, view “#{held.name}”)"}
           ]

    render_click(buckets, "confirm_delete_preview", %{"kind" => "view", "id" => "#{held.id}"})
    assert Buckets.get_view(held.id)
  end

  # The rules a refusal names: the name, its link and the whole line.
  defp refusal(view) do
    assert title(view) == "Cannot delete"
    refute has_element?(view, @confirm)

    for line <- Floki.find(document(view), @dialog <> " [data-role='delete-preview-rules'] li") do
      {text(line, "a"), attribute(line, "a", "href"), text(line, sep: "")}
    end
  end

  # User story (V4, #894; board 04, "the confirm holds to the list it
  # showed"; closing act, UAT persona on V4):
  # As the operator whose tree changed while the dialog was open,
  # I want the confirm to delete nothing and show me the new state,
  # so that I never delete a row the dialog did not list.
  #
  # Acceptance criteria:
  # - A category added, or a security filed, after the dialog opened: the
  #   confirm deletes nothing, and the dialog stays open with the attention
  #   note, the new count in its lines and in its box.
  # - Confirming the new state deletes.
  test "a change while the dialog is open deletes nothing and shows the new state",
       %{conn: conn, tree: tree, root: root, child: child} = ctx do
    # Held, so the tree's rows count them as positions.
    for security <- ctx.securities, do: buy!(ctx.world, security, [])
    changed = @dialog <> " [data-role='delete-preview-changed']"

    view = conn |> open_tree(tree) |> ask_tree()
    assert subject(view) =~ "2 categories · 2 levels"

    small_caps = category!(tree, "Growth income small caps", parent_id: child.id)
    confirm(view)

    assert has_element?(view, changed)
    assert subject(view) =~ "3 categories · 3 levels"
    assert "3 categories" in lines(view)
    assert Classifications.get_classification(tree.id)

    view |> element(@cancel) |> render_click()
    ask_category(view, root)
    refute has_element?(view, changed)
    assert subject(view) =~ "2 positions"
    assert "2 security assignments" in lines(view)

    assign!(ctx.third, small_caps)
    confirm(view)

    assert has_element?(view, changed)
    assert subject(view) =~ "3 positions"
    assert "3 security assignments" in lines(view)
    assert Classifications.get_category(root.id)

    confirm(view)
    refute Classifications.get_category(root.id)
  end

  # User story (V4, #894):
  # As the operator who opened a delete dialog by mistake,
  # I want Cancel, the close button and Escape to close it,
  # so that nothing is deleted.
  #
  # Acceptance criteria:
  # - Escape sends the close event the dialog names; it and Cancel close the
  #   dialog, and every row stays.
  test "Cancel and Escape close the dialog and delete nothing",
       %{conn: conn, tree: tree, root: root, child: child} do
    view = conn |> open_tree(tree) |> ask_category(root)

    view |> element(@cancel) |> render_click()
    refute has_element?(view, @dialog)

    ask_category(view, root)
    render_hook(view, attribute(view, @dialog, "data-close-event"), %{})
    refute has_element?(view, @dialog)

    assert Classifications.get_category(root.id)
    assert Classifications.get_category(child.id)
  end

  # User story (V4, #894; Sprint 25 carry-forward 2, plan D-8):
  # As the operator whose screen only asks before it deletes,
  # I want no event or parameter the page receives — misspelled, forged or
  # sent without the dialog — to reach the real delete,
  # so that opening the dialog can never delete and the confirm deletes only
  # what the dialog showed.
  #
  # Acceptance criteria:
  # - Opening runs only the dry run; a misspelled open parameter opens
  #   nothing.
  # - The confirm sent without an open dialog deletes nothing.
  # - The confirm with a forged id or kind deletes neither the forged target
  #   nor the dialog's subject.
  # - A misspelled confirm event and the retired direct-delete events
  #   delete nothing.
  test "no misspelled or forged event or parameter reaches the real delete",
       %{conn: conn, tree: tree, root: root, child: child, bare: bare} do
    view = open_tree(conn, tree)

    render_click(view, "confirm_delete_preview", %{"kind" => "category", "id" => "#{root.id}"})
    settle(view)
    render_click(view, "ask_delete_category", %{"ID" => "#{root.id}"})
    refute has_element?(view, @dialog)

    render_click(view, "ask_delete_category", %{"id" => "#{root.id}"})
    assert has_element?(view, @dialog)
    assert Classifications.get_category(root.id)

    for params <- [
          %{"kind" => "category", "id" => "#{child.id}"},
          %{"kind" => "classification", "id" => "#{root.id}"},
          %{"kind" => "categroy", "id" => "#{root.id}"},
          %{"kind" => "category", "id" => "#{root.id}x"},
          %{"kind" => "category"},
          %{}
        ] do
      render_click(view, "confirm_delete_preview", params)
    end

    for event <- [
          "confirm_delete_previews",
          "confirm-delete-preview",
          "delete_category",
          "delete_classification",
          "delete_classification_row"
        ] do
      render_click(view, event, %{"id" => "#{root.id}"})
    end

    settle(view)
    assert Classifications.get_category(root.id)
    assert Classifications.get_category(child.id)
    assert Classifications.get_classification(tree.id)

    {:ok, buckets, _html} = live(conn, "/buckets")
    render_click(buckets, "confirm_delete_preview", %{"kind" => "view", "id" => "#{bare.id}"})
    render_click(buckets, "delete_view", %{"id" => "#{bare.id}"})
    render_click(buckets, "ask_delete_view", %{"view_id" => "#{bare.id}"})
    refute has_element?(buckets, @dialog)
    assert Buckets.get_view(bare.id)
  end
end
