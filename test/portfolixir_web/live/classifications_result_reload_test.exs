defmodule PortfolixirWeb.ClassificationsResultReloadTest do
  # The figures of a classification's rows follow an edit made on the page, and
  # only an edit computes them again. How a result adds up its members is
  # test/portfolixir/portfolios/category_result_test, what a row shows
  # classification_tree_rows_test. Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      deliver_untraded!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.ClassificationPage,
    only: [answer: 2, open_tree: 2, show_all: 1, tree_row: 2]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, settle: 1, texts: 2, texts: 3]

  # Alpha AG cost 1,000.00, Bravo AG 500.00; both are held.
  setup do
    world = base_world()

    [alpha, bravo] =
      for {name, quantity} <- [{"Alpha AG", "10"}, {"Bravo AG", "5"}] do
        security = create_security!(name: name)
        buy!(world, security, quantity: quantity, price: "100")
        security
      end

    %{world: world, alpha: alpha, bravo: bravo}
  end

  # A tree with Equity > Core and Satellite beside it. Alpha is filed under
  # Core, so Core and Equity cost 1,000.00; Bravo is unsorted.
  defp strategy!(alpha) do
    tree = tree!("Strategy")
    equity = category!(tree, "Equity")
    core = category!(tree, "Core", parent_id: equity.id)
    satellite = category!(tree, "Satellite")
    assign!(alpha, core)
    %{tree: tree, equity: equity, core: core, satellite: satellite}
  end

  # What the rows of the tree say their members cost, by category.
  defp costs(page) do
    for name <- texts(page, "summary.cat-summary .cat-name__text"),
        name != "Unsorted",
        into: %{},
        do: {name, tree_row(page, name).cost}
  end

  defp delete_core(page, %{core: core}) do
    render_hook(page, "ask_delete_category", %{"id" => "#{core.id}"})
    render_hook(page, "confirm_delete_preview", %{"kind" => "category", "id" => "#{core.id}"})
  end

  defp excluded(page),
    do: page |> texts("[data-role='category-result-excluded']", sep: "") |> Enum.join()

  # User story (#1110; ADR-0041 §1, the result is a statement about the
  # current composition; the Sprint 28 closing act, browser job):
  # As a local portfolio maintainer editing my strategy tree,
  # I want each category's cost, result and partial count to follow the edit
  # I just made, and the tree to say it is busy until they have,
  # so that a deleted category's members no longer count in its parent, and no
  # reader takes a figure for the new one before it has landed.
  #
  # Acceptance criteria:
  # - An edit that changes the tree restarts the category result: a create,
  #   a delete, an assignment (one security or many) or a move (securities
  #   between categories, or a category under another parent).
  # - From the edit until the result has landed the tree is `aria-busy`.
  # - Each edit is answered in words, but for one security filed, whose row
  #   moves to where it was dropped.
  # - A filter change does not restart it: the search and the current-positions
  #   toggle rebuild the tree's rows from the result already computed, and so
  #   does a rename.
  test "the figures follow every edit of the tree", %{conn: conn, alpha: alpha, bravo: bravo} do
    filed = fn t, security_ids ->
      %{"security_ids" => security_ids, "classification_id" => t.tree.id}
    end

    before = %{"Equity" => "1,000.00", "Core" => "1,000.00", "Satellite" => "—"}

    for {edit, change, said, costs} <- [
          {"a category deleted", &delete_core/2, "Category deleted",
           %{"Equity" => "—", "Satellite" => "—"}},
          {"one security filed",
           fn page, t ->
             render_hook(page, "assign_security", %{
               "security_id" => bravo.id,
               "classification_id" => t.tree.id,
               "category_id" => t.satellite.id
             })
           end, "", %{before | "Satellite" => "500.00"}},
          {"several moved at once",
           fn page, t ->
             moved = Map.put(filed.(t, [alpha.id, bravo.id]), "category_id", t.satellite.id)
             render_hook(page, "assign_securities", moved)
           end, "Moved 2 securities",
           %{"Equity" => "—", "Core" => "—", "Satellite" => "1,500.00"}},
          {"several taken out at once",
           fn page, t -> render_hook(page, "unassign_many", filed.(t, [alpha.id])) end,
           "Unassigned 1 security", %{"Equity" => "—", "Core" => "—", "Satellite" => "—"}},
          {"a category moved under another parent",
           fn page, t ->
             moved = %{"id" => "#{t.core.id}", "parent_id" => "#{t.satellite.id}"}
             render_hook(page, "update_category", %{"category" => moved})
           end, "“Core” now sits under “Satellite”.",
           %{"Equity" => "—", "Core" => "1,000.00", "Satellite" => "1,000.00"}}
        ] do
      strategy = strategy!(alpha)
      page = open_tree(conn, strategy.tree)
      assert {edit, costs(page)} == {edit, before}

      edited = change.(page, strategy)
      assert {edit, attribute(edited, "section.tree", "aria-busy")} == {edit, "true"}

      settle(page)
      assert {edit, attribute(page, "section.tree", "aria-busy")} == {edit, nil}
      assert {edit, costs(page)} == {edit, costs}
      assert {edit, answer(page, "status")} == {edit, said}
    end
  end

  # User story (the same; #1048):
  # As a local portfolio maintainer reading which positions "Cost" and
  # "Result" leave out,
  # I want the note over the tree to follow an edit, too,
  # so that it names no category that is gone and no member that has left.
  #
  # Acceptance criteria:
  # - The answer to the edit carries the tree as edited beside the result read
  #   before it: a member whose category is deleted is named without one, and
  #   the page stands.
  # - Once the result read again has landed, the note is gone with the one
  #   member it named, and the other members' figures stand.
  test "the note on those left out follows a member taken out and a category deleted",
       %{conn: conn, world: world, alpha: alpha} do
    # Charlie AG has no quote, so the roll-up leaves it out and names it.
    charlie = create_security!(name: "Charlie AG")
    deliver_untraded!(world, charlie, "2")

    note =
      &("Attention 1 position is not included in “Cost” and “Result”: Charlie AG#{&1}, " <>
          "no usable price.")

    for {edit, change, meanwhile, core} <- [
          {"its member taken out",
           fn page, t ->
             taken = %{"security_id" => charlie.id, "classification_id" => t.tree.id}
             render_hook(page, "unassign", taken)
           end, " (Core)", "1,000.00"},
          {"its category deleted", &delete_core/2, "", nil}
        ] do
      strategy = strategy!(alpha)
      assign!(charlie, strategy.core)

      page = open_tree(conn, strategy.tree)
      assert {edit, excluded(page)} == {edit, note.(" (Core)")}

      edited = change.(page, strategy)
      assert {edit, excluded(edited)} == {edit, note.(meanwhile)}

      settle(page)
      assert {edit, excluded(page)} == {edit, ""}
      assert {edit, costs(page)["Core"]} == {edit, core}
    end
  end

  # An assignment made elsewhere -- another tab, the API -- shows whether the
  # result was computed again: a filter change or a rename does not pick it
  # up, a create does, although the new category holds nothing.
  test "a filter change or a rename does not restart the result, a create does",
       %{conn: conn, alpha: alpha, bravo: bravo} do
    %{tree: tree, satellite: satellite} = strategy!(alpha)
    page = open_tree(conn, tree)
    assign!(bravo, satellite)

    page |> form("#tree-search-form", %{"query" => "AG"}) |> render_change()
    assert %{"Satellite" => "—"} = page |> settle() |> costs()

    show_all(page)
    assert %{"Satellite" => "—"} = page |> settle() |> costs()

    render_hook(page, "update_category", %{
      "category" => %{"id" => "#{satellite.id}", "name" => "Satellites"}
    })

    assert %{"Satellites" => "—"} = page |> settle() |> costs()

    render_hook(page, "create_category", %{
      "category" => %{"classification_id" => "#{tree.id}", "name" => "Bonds"}
    })

    assert %{"Satellites" => "500.00"} = page |> settle() |> costs()
  end
end
