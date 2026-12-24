defmodule PortfolixirWeb.ColumnPickerConvergenceTest do
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 2, create_security!: 0]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, open: 2, texts: 2]

  alias Portfolixir.Catalog.SecurityFields

  # User story (#850; DESIGN.md → Inventory → Overlays, pick E3 of board
  # ux-design-2026-09-20/03-column-picker):
  # As the operator shaping a table,
  # I want every column picker to be the same popover with its columns
  # grouped,
  # so that choosing columns looks and works alike on every list, and a
  # picker never pushes the table down when it opens.
  #
  # Acceptance criteria:
  # - The transaction history, Wealth's positions and the securities list
  #   each have one toggle, "Columns" or the icon named so, that reports
  #   whether its picker is open.
  # - The picker is one dialog over the page (`.popover.column-picker`), no
  #   `<details>`, with a name, a heading and the columns in named groups.
  # - It offers every column its table can show, each once.
  # - Its close button and Escape close it and hand the focus back to the
  #   toggle.
  test "every column picker is one grouped dialog over its own columns", %{conn: conn} do
    buy!(base_world(), create_security!())

    pickers = [
      {"/transactions", "tx-column-toggle", "tx-column-picker", "tx-column-form",
       ["Booking", "Amounts", "Other"],
       ~w(date type security account quantity price gross_amount fees taxes currency notes)},
      {"/portfolio", "holdings-column-toggle", "holdings-column-picker", "holdings-column-form",
       ["Position", "Identifiers", "Valuation"],
       ~w(depot security quantity isin wkn currency avg_cost latest_price market_value
          unrealized_pnl_abs unrealized_pnl_pct)},
      {"/securities", "toggle-column-popover", "column-picker", "securities-column-form",
       ["Core data", "Prices", "Online source", "Other"],
       Enum.map(SecurityFields.all(), &Atom.to_string(&1.key))}
    ]

    for {path, toggle, id, form, groups, columns} <- pickers do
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
end
