defmodule PortfolixirWeb.TableScrollersLiveTest do
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 0,
      deposit!: 3,
      put_quote!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.PageHelpers, only: [open: 2]

  alias Portfolixir.Clock

  # User story (#788, UX-DR15: every wide block owns its scroller; Sprint 7
  # UAT):
  # As a local portfolio maintainer on a narrow screen,
  # I want every table to scroll inside its own wrapper,
  # so that the next wide column never clips a value again.
  #
  # Acceptance criteria:
  # - The history, Wealth's cash accounts, its chart as a table and its drift
  #   table each sit in the shared `.data-table-wrapper`.
  test "each of these tables sits in the shared wrapper", %{conn: conn} do
    world = base_world()
    share = create_security!()
    today = Clock.today()
    deposit!(world, "1000", Date.add(today, -10))
    buy!(world, share, quantity: "2", price: "100", date: Date.add(today, -9))
    put_quote!(share, today, "110")
    assign!(share, category!(tree!("Strategy"), "Core"))

    for {path, tables} <- [
          {"/transactions", ["#transaction-list"]},
          {"/portfolio", ["table.cash-table", "table.perf-data-table"]},
          {"/portfolio?tab=allocation", ["table.drift-table"]}
        ],
        page = open(conn, path),
        table <- tables do
      assert has_element?(page, ".data-table-wrapper > #{table}"), "#{table} on #{path}"
    end
  end
end
