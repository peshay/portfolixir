defmodule PortfolixirWeb.ClassificationsIndexRowsTest do
  # The list of classifications (`/classifications`): a row per tree and the
  # row's menu. What the delete behind the menu does is
  # delete_preview_dialog_live_test. Every name is synthetic.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose keys are
  # unique (see test/portfolixir/classifications_test.exs).
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest

  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      category!: 2,
      category!: 3,
      create_security!: 1,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, node!: 2, open: 2, text: 2, texts: 2]

  alias Portfolixir.Classifications

  # What the row of `tree` says, part by part; its badges are the attention
  # word on the unassigned securities and „Built-in“.
  defp row(page, tree) do
    row = node!(page, "#classification-row-#{tree.id}")

    %{
      name: text(row, "a[href='/classifications/#{tree.id}']"),
      badges: texts(row, ".badge"),
      size: text(row, "[data-role='tree-categories']"),
      assigned: text(row, "[data-role='tree-assigned']"),
      plan: text(row, "[data-role='tree-plan-name']"),
      plan_state: text(row, "[data-role='tree-plan']")
    }
  end

  # User story (#808, review C11; ADR-0022, the page owns the trees):
  # As a local portfolio maintainer opening Classifications,
  # I want one row per tree saying what it holds,
  # so that the list answers a tree's size, its assignment state and whether
  # it carries a plan, instead of being three names and a sentence.
  #
  # Acceptance criteria:
  # - A row links to its tree and shows the category count, the levels of a
  #   nested tree, assigned of total securities with the unassigned count as an
  #   attention word, and the plan the tree carries.
  # - A built-in tree says so.
  # - "+" in the heading opens the form for a new tree.
  test "a row links to its tree and says what the tree holds", %{conn: conn} do
    [first, second] =
      for name <- ["Corvid Minerals", "Pellucid Glass"], do: create_security!(name: name)

    nested = tree!("Strategy")
    growth = category!(nested, "Growth")
    category!(nested, "Growth income", parent_id: growth.id)
    assign!(first, growth)
    put_targets!(base_world(), [{growth, "0.4"}])

    flat = tree!("Regions")
    europe = category!(flat, "Europe")
    for security <- [first, second], do: assign!(security, europe)

    :ok = Classifications.ensure_builtins()
    currency = Classifications.get_classification_by_key("currency")

    page = open(conn, "/classifications")

    assert row(page, nested) == %{
             name: "Strategy",
             badges: ["1 unassigned"],
             size: "2 categories · 2 levels",
             assigned: "1 of 2 securities assigned",
             plan: "Plan: Plan",
             plan_state: "active"
           }

    assert row(page, flat) == %{
             name: "Regions",
             badges: [],
             size: "1 category",
             assigned: "2 of 2 securities assigned",
             plan: "",
             plan_state: "No plan"
           }

    assert %{name: "Currency", badges: ["Built-in"]} = row(page, currency)

    assert attribute(page, ".section-head #new-classification", "href") == "/classifications/new"
  end

  # Acceptance criteria (#808): the kebab opens the row's menu with its actions;
  # a built-in tree has nothing to delete.
  test "a row's menu opens its tree, and deletes one of the operator's own", %{conn: conn} do
    :ok = Classifications.ensure_builtins()
    builtin = Classifications.get_classification_by_key("asset_class")
    own = tree!("Strategy")
    page = open(conn, "/classifications")

    for {tree, entries} <- [{own, ["Open", "Delete"]}, {builtin, ["Open"]}] do
      menu = "#tree-row-menu-#{tree.id}"
      refute has_element?(page, menu)
      page |> element("#tree-kebab-#{tree.id}") |> render_click()

      assert {tree.name, texts(page, "#{menu} [role='menuitem']")} == {tree.name, entries}

      assert attribute(page, "#{menu} #tree-open-#{tree.id}", "href") ==
               "/classifications/#{tree.id}"
    end
  end

  # User story (found by the edge-case hunter in the Sprint 13 closing act):
  # As the operator who re-homed a category under its own descendant,
  # I want the list to still open,
  # so that one ordinary write cannot brick the only page that could undo it.
  #
  # Acceptance criteria:
  # - A category above itself, or its own parent, is counted instead of looped
  #   over: the walk is bounded as `Classifications`' own root path is.
  #
  # Since E25 S4 (F11) the write path refuses such a parent, so the loops here
  # are history already stored: written past the changeset.
  @tag timeout: 20_000
  test "a stored loop of parents does not hang the list", %{conn: conn} do
    pair = tree!("Pair")
    first = category!(pair, "First")
    second = category!(pair, "Second", parent_id: first.id)
    overwrite!(first, parent_id: second.id)

    alone = tree!("Alone")
    only = category!(alone, "Only")
    overwrite!(only, parent_id: only.id)

    page = open(conn, "/classifications")

    assert %{name: "Pair", size: "2 categories" <> _} = row(page, pair)
    assert %{name: "Alone", size: "1 category" <> _} = row(page, alone)
  end
end
