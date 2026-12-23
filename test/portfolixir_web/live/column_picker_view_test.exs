defmodule PortfolixirWeb.ColumnPickerViewTest do
  # The history's column picker (#732): the operator's counterpart to the
  # API's `fields=`, chosen column by column on the page. The default
  # columns are transaction_management_live_test's.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 3, create_security!: 1]
  import PortfolixirWeb.PageHelpers, only: [texts: 2]

  setup do
    world = base_world()
    pick = create_security!(name: "Pick Co")
    buy!(world, pick, quantity: "10", price: "100", fees: "1.50", date: ~D[2026-01-02])
    %{cash: world.cash}
  end

  # The heads of the columns, without the row menu's.
  defp heads(view), do: texts(view, "#transaction-list thead th:not(.row-actions-head)")

  # User story (issue #732):
  # As a local portfolio maintainer,
  # I want to choose which columns the transaction history shows,
  # so that the fields the agent can select with `fields=` are equally
  # reachable for me — fees and taxes included, which the table never showed.
  #
  # Acceptance criteria:
  # - The default column set matches what the table showed before the picker.
  # - Adding a column (fees) renders its header and the booked value.
  # - Removing columns narrows the table; an empty selection falls back to
  #   the defaults rather than rendering a table of nothing.
  test "the transaction history's column picker adds and removes columns", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/transactions")
    defaults = heads(view)
    refute "Fees" in defaults

    # #850: the picker is a popover on its toggle.
    view |> element("#tx-column-toggle") |> render_click()

    view
    |> element("#tx-column-form")
    |> render_change(%{
      "columns" => ["date", "type", "security", "quantity", "price", "currency", "fees"]
    })

    assert heads(view) == ["Date", "Type", "Security", "Quantity", "Price", "Currency", "Fees"]

    assert ["2026-01-02", "Buy", "Pick Co", "10", "100.00 EUR", "EUR", "1.50" | _menu] =
             texts(view, "#transaction-list tbody td")

    view |> element("#tx-column-form") |> render_change(%{"columns" => ["date", "type"]})
    assert heads(view) == ["Date", "Type"]

    # An empty selection is a broken table, not a preference: fall back.
    view |> element("#tx-column-form") |> render_change(%{"columns" => [""]})
    assert heads(view) == defaults
  end

  # User story (issue #732):
  # As a local portfolio maintainer,
  # I want the Balance column to stay governed by its own rule,
  # so that the picker never fakes a running balance outside the one-account
  # narrowing that makes it meaningful.
  #
  # Acceptance criteria:
  # - The picker offers no "balance" checkbox.
  # - Narrowing to one account still adds the Balance column, whatever the
  #   picker selection says.
  test "the balance column stays rule-bound, not pickable", %{conn: conn, cash: cash} do
    {:ok, view, _html} = live(conn, "/transactions")
    view |> element("#tx-column-toggle") |> render_click()

    refute has_element?(view, "#tx-column-form input[value='balance']")

    view |> element("#tx-column-form") |> render_change(%{"columns" => ["date", "type"]})

    view |> element("#tx-chip-account-#{cash.id}") |> render_click()
    assert heads(view) == ["Date", "Type", "Balance EUR"]
  end

  # User story (issues #732 and #1084):
  # As a local portfolio maintainer,
  # I want my column choices to survive a reload as I made them,
  # so that a table I shaped once stays shaped, also when a later release
  # adds a default column.
  #
  # Acceptance criteria:
  # - The history table carries the ColumnPrefs hook with its own storage key
  #   and restore event.
  # - The hook's restore event applies a stored selection: one from before
  #   "Account" existed shows exactly its columns, and the picker offers
  #   "Account" unticked.
  test "a stored column choice is restored as it was made", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/transactions")

    view
    |> element(
      "#transaction-table-wrapper[phx-hook='ColumnPrefs']" <>
        "[data-storage-key='transactions.columns'][data-restore-event='set_tx_columns']"
    )
    |> render_hook("set_tx_columns", %{
      "columns" => ["date", "type", "security", "quantity", "price", "gross_amount"]
    })

    assert heads(view) == ["Date", "Type", "Security", "Quantity", "Price", "Amount"]
    refute has_element?(view, "#transaction-list td[data-role='account']")

    view |> element("#tx-column-toggle") |> render_click()
    assert has_element?(view, "#tx-column-form input[value='account']:not([checked])")
    assert has_element?(view, "#tx-column-form input[value='price'][checked]")
  end
end
