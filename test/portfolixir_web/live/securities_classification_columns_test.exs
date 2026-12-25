defmodule PortfolixirWeb.SecuritiesClassificationColumnsTest do
  # A classification tree's level as a column of the securities list (#565):
  # offered, shown, sorted by and remembered. Which category a security has
  # on a level is classifications_test.exs. The group: files that seed the
  # built-in trees write the same rows, so one of them runs at a time.
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [assign!: 2, category!: 2, category!: 3, create_security!: 1, tree!: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.SecuritiesPage,
    only: [listed: 1, row_cells: 2, show_columns: 2]

  alias Portfolixir.Classifications

  # A tree "Strategy" of two levels: Alpha lies on the second, Beta on the
  # first, Gamma in none.
  defp world! do
    Classifications.ensure_builtins()

    tree = tree!("Strategy")
    growth = category!(tree, "Growth")
    tech = category!(tree, "Tech", parent_id: growth.id)
    stability = category!(tree, "Stability")

    [alpha, beta, gamma] =
      for name <- ["Alpha AG", "Beta AG", "Gamma AG"],
          do: create_security!(name: name, asset_class: "equity")

    assign!(alpha, tech)
    assign!(beta, stability)

    %{tree: tree, alpha: alpha, beta: beta, gamma: gamma}
  end

  defp column(tree, level), do: "classification:#{tree.id}:#{level}"

  # User story (#565):
  # As a local portfolio maintainer,
  # I want to add a classification tree and level as a column of the list,
  # so that each security's category on that level is visible there.
  #
  # Acceptance criteria:
  # - The picker offers every tree once per level, custom and built-in; a
  #   tree of one level needs no level in its name.
  # - The column shows a security's category on that level: the one above
  #   for a deeper assignment, blank without one or with one further up.
  # - The columns chosen go to the browser, which keeps them.
  test "every tree and level is offered, and the one chosen shows its category", %{conn: conn} do
    %{tree: tree, alpha: alpha, beta: beta, gamma: gamma} = world!()

    view = open(conn, "/securities")
    view |> element("#toggle-column-popover") |> render_click()

    group =
      view
      |> document()
      |> Floki.find("#column-picker fieldset")
      |> Enum.find(&(text(&1, "legend") == "Classifications"))

    offered =
      for label <- Floki.find(group, "label"),
          into: %{},
          do: {text(label), attribute(label, "input", "value")}

    for key <- ~w(asset_class currency) do
      built_in = Classifications.get_classification_by_key(key)
      assert column(built_in, 1) in Map.values(offered), key
    end

    assert offered["Strategy (level 1)"] == column(tree, 1)
    assert offered["Strategy (level 2)"] == column(tree, 2)
    assert Enum.count(offered, fn {label, _value} -> label =~ "Strategy" end) == 2
    assert Enum.filter(Map.keys(offered), &(&1 =~ ~r/^Currency/)) == ["Currency"]

    for {level, categories} <- [
          {1, [{alpha, "Growth"}, {beta, "Stability"}, {gamma, ""}]},
          {2, [{alpha, "Tech"}, {beta, ""}, {gamma, ""}]}
        ] do
      columns = ["name", column(tree, level)]
      view |> element("#column-picker form") |> render_change(%{"columns" => columns})

      assert_push_event(view, "column-prefs-changed", %{
        key: "securities.columns",
        columns: ^columns
      })

      assert "Strategy (level #{level})" in texts(view, "#securities-table thead th")

      for {security, category} <- categories,
          do: assert(row_cells(view, security) == [category], "#{security.name} #{level}")
    end
  end

  # User story (#565):
  # As a local portfolio maintainer,
  # I want to sort the list by a classification column,
  # so that the securities of a category stand together.
  #
  # Acceptance criteria:
  # - The rows go by the category's name, up and down; a security without
  #   one on that level is last both ways.
  test "a classification column sorts by category, the unassigned last both ways", %{conn: conn} do
    %{tree: tree} = world!()

    view = open(conn, "/securities")
    show_columns(view, ["name", column(tree, 1)])

    for names <- [["Alpha AG", "Beta AG", "Gamma AG"], ["Beta AG", "Alpha AG", "Gamma AG"]] do
      view
      |> element("#securities-table button.sort-toggle[phx-value-key='#{column(tree, 1)}']")
      |> render_click()

      assert listed(view) == names
    end
  end

  # User story (#565):
  # As a local portfolio maintainer,
  # I want my classification columns back on my next visit,
  # so that the list looks as I left it.
  #
  # Acceptance criteria:
  # - A key the browser kept shows its column again.
  # - A key of a tree or a level that is gone is dropped; with nothing left,
  #   the list opens on its default columns.
  test "a stored classification column returns, one of a gone tree does not", %{conn: conn} do
    %{tree: tree} = world!()
    view = open(conn, "/securities")

    [_row_menu, "Name" <> _marker | default] = texts(view, "#securities-table thead th")
    assert "Ticker" in default

    for {stored, titles} <- [
          {["name", column(tree, 1)], ["Strategy (level 1)"]},
          {["name", "classification:999999999:1", column(tree, 9)], []},
          {["classification:999999999:1"], default}
        ] do
      show_columns(view, stored)
      assert [_row_menu, "Name" <> _marker | ^titles] = texts(view, "#securities-table thead th")
    end
  end
end
