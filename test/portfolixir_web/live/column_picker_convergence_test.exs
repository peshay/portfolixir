defmodule PortfolixirWeb.ColumnPickerConvergenceTest do
  # The one column picker (`PortfolixirWeb.ColumnPicker`) on every table that
  # has one, and that the web layer has no other. What a pick does to a table
  # is that table's own test.
  #
  # Group :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  @moduletag :sweep

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 2, category!: 2, category!: 3, create_security!: 0, tree!: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, open: 2, texts: 2]

  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.LibSource
  alias Portfolixir.SourceValues

  @component "lib/portfolixir_web/components/column_picker.ex"
  @transactions "lib/portfolixir_web/live/transaction_management_live.ex"
  @positions "lib/portfolixir_web/live/dashboard/widgets/positions.ex"
  @securities "lib/portfolixir_web/live/securities_live.ex"

  # User story (#850; DESIGN.md → Inventory → Overlays, pick E3 of board
  # ux-design-2026-09-20/03-column-picker):
  # As the operator shaping a table,
  # I want every column picker to be the same popover with its columns
  # grouped,
  # so that choosing columns looks and works alike on every list, and a
  # picker never pushes the table down when it opens.
  #
  # Acceptance criteria:
  # - The transaction history, Wealth's positions, the dashboard's and the
  #   securities list each have one toggle, "Columns" or the icon named so,
  #   that reports whether its picker is open.
  # - The picker is one dialog over the page (`.popover.column-picker`), no
  #   `<details>`, with a name, a heading and the columns in named groups.
  # - It offers every column its table can show, each once.
  # - Its close button and Escape close it and hand the focus back to the
  #   toggle.
  # - Every file that draws the shared picker is among these.
  test "every column picker is one grouped dialog over its own columns", %{conn: conn} do
    buy!(base_world(), create_security!())
    tree = tree!("Strategy")
    category!(tree, "Growth", parent_id: category!(tree, "Shares").id)
    dashboard = dashboard!("Positions", stacked([{"positions", "row"}]))

    transactions =
      ~w(date type security account quantity price gross_amount fees taxes currency notes)

    positions =
      ~w(depot security quantity isin wkn currency avg_cost latest_price market_value
         unrealized_pnl_abs unrealized_pnl_pct)

    # A column a table gains is owed here, and with it in the picker.
    assert Enum.sort(registry(@transactions, :tx_column_keys)) == Enum.sort(transactions)
    assert Enum.sort(registry(@positions, :column_keys)) == Enum.sort(positions)

    of_a_position = {["Position", "Identifiers", "Valuation"], positions}

    pickers = [
      {@transactions, "/transactions", "tx-column-toggle", "tx-column-picker", "tx-column-form",
       {["Booking", "Amounts", "Other"], transactions}},
      {@positions, "/portfolio", "holdings-column-toggle", "holdings-column-picker",
       "holdings-column-form", of_a_position},
      {@positions, "/dashboards/#{dashboard.id}", "dashboard-positions-column-toggle",
       "dashboard-positions-column-picker", "dashboard-positions-column-form", of_a_position},
      {@securities, "/securities", "toggle-column-popover", "column-picker",
       "securities-column-form",
       {["Core data", "Prices", "Online source", "Other", "Classifications"],
        Enum.map(SecurityFields.all(), &Atom.to_string(&1.key)) ++
          ["classification:#{tree.id}:1", "classification:#{tree.id}:2"]}}
    ]

    drawn_by = for path <- web_files(), path != @component, names_picker?(path), do: path
    assert drawn_by == pickers |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.sort()

    for {_file, path, toggle, id, form, {groups, columns}} <- pickers do
      view = open(conn, path)
      expanded = fn -> attribute(view, "##{toggle}", "aria-expanded") end

      refute has_element?(view, "##{id}"), "#{path}: the picker is open before its toggle is used"
      assert {path, expanded.()} == {path, "false"}

      view |> element("##{toggle}") |> render_click()
      assert {path, expanded.()} == {path, "true"}

      {tag, _, _} = node!(view, "##{id}")
      assert {path, tag} == {path, "div"}
      assert has_element?(view, "##{id}.popover.column-picker[role='dialog'][aria-label]"), path
      assert {path, texts(view, "##{id} .popover-head h3")} == {path, ["Columns"]}
      assert {path, texts(view, "##{id} ##{form} fieldset > legend")} == {path, groups}

      offered =
        view
        |> document()
        |> Floki.find("##{id} input[type='checkbox']")
        |> Floki.attribute("value")

      assert {path, Enum.sort(offered)} == {path, Enum.sort(columns)}

      close = "##{id} [data-role='column-picker-close']"

      for command <- [
            attribute(view, "##{id}", "phx-window-keydown"),
            attribute(view, close, "phx-click")
          ] do
        assert ["focus", %{"to" => "##{toggle}"}] in Jason.decode!(command),
               "#{path}: closing does not hand the focus back to the toggle"
      end

      view |> element(close) |> render_click()
      refute has_element?(view, "##{id}"), "#{path}: the close button did not close it"

      view |> element("##{toggle}") |> render_click()
      view |> element("##{id}") |> render_keydown(%{"key" => "Escape"})
      refute has_element?(view, "##{id}"), "#{path}: Escape did not close it"
    end
  end

  # User story (#850; DESIGN.md → Inventory → Overlays):
  # As the operator shaping a table,
  # I want no list to draw a column picker of its own,
  # so that each one opens, reads and closes as the others do.
  #
  # Acceptance criteria:
  # - Only the shared component draws the field a column is ticked in.
  test "only the shared picker draws a column's checkbox" do
    assert Enum.filter(web_files(), &(LibSource.read!(&1) =~ "columns[]")) == [@component]
  end

  defp web_files, do: "lib/portfolixir_web/**/*.{ex,heex}" |> Path.wildcard() |> Enum.sort()

  # A file can only draw the picker by its module's name, be it in a template
  # or in the alias that shortens it.
  defp names_picker?(path), do: LibSource.read!(path) =~ "ColumnPicker"

  # The columns a table can show: the list its module holds a pick against.
  defp registry(path, attribute) do
    tree = path |> LibSource.read!() |> LibSource.parse!()

    for {list, _function} <- SourceValues.of({:@, [], [{attribute, [], nil}]}, {}, tree),
        column <- list |> Code.eval_quoted() |> elem(0),
        do: column
  end
end
