defmodule PortfolixirWeb.WealthPolishPassTest do
  # Sprint 30 W2, the Wealth polish pass (#1366; board
  # `mockups/ux-design-2026-11-15-sprint30/02-wealth-polish`, plan D-7): the
  # line LiveViewTest can drive that no file of its own holds. The layout
  # lines are measured in Chromium by test/browser/wealth_polish_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, create_security!: 1, deliver_untraded!: 4]

  defp day(offset), do: Date.add(Date.utc_today(), offset)

  # User story (#1366, Sprint 29 PR 2's fixer on #1461):
  # As the operator reading Wealth's data-quality note "no price at all",
  # I want its link to open the securities it counts,
  # so that the list I land on holds the positions the note named, not
  # every unquoted security of the catalogue.
  #
  # Acceptance criteria:
  # - The note links /securities?dq=missing_quote&holding=held.
  # - That list shows the held security without a quote and leaves out a
  #   watch-list security without one.
  test "the no-price note links the held securities without a price", %{conn: conn} do
    world = base_world(name: "Synthetic Unpriced Depot")
    held = create_security!(name: "Synthetic Held Unpriced AG", ticker: "SHU")
    deliver_untraded!(world, held, "3", date: day(-10))
    _watched = create_security!(name: "Synthetic Watched Unpriced AG", ticker: "SWU")

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    href = "/securities?dq=missing_quote&holding=held"
    assert has_element?(view, ~s([data-role="dq-no-price"] a[href="#{href}"]))

    {:ok, list, _html} = live(conn, href)
    assert has_element?(list, "td", "Synthetic Held Unpriced AG")
    refute has_element?(list, "td", "Synthetic Watched Unpriced AG")
  end
end
