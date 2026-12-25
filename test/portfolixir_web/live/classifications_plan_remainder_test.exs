defmodule PortfolixirWeb.ClassificationsPlanRemainderTest do
  # The plan editor's sum row, its mark and the row of what is not allocated.
  # What a plan sums to is test/portfolixir/portfolios/plan_sum_test, and that
  # the editor shows that sum for any plan is
  # classifications_plan_sum_property_test.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, category!: 2, category!: 3, tree!: 1]

  import PortfolixirWeb.PageHelpers, only: [classes: 2, open: 2, text: 2, text: 3, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  setup do
    base_world()
    tree = tree!("Strategy")
    %{tree: tree, equity: category!(tree, "Equity"), bonds: category!(tree, "Bonds")}
  end

  # A view without a plan, its empty plan just created.
  defp open_new_plan(conn, tree) do
    view = open(conn, "/classifications/#{tree.id}")
    view |> element("button[phx-click='create_soll_plan']") |> render_click()
    view
  end

  defp type(view, weights) do
    typed = Map.new(weights, fn {category, percent} -> {"#{category.id}", percent} end)
    view |> element("#soll-plan-form") |> render_change(%{"weights" => typed})
  end

  # User story (#969; pick H8.4 = A, board 08-dialogs-copy; ADR-0040 §3):
  # As the operator typing a plan's weights, and keeping part of it
  # deliberately unallocated,
  # I want the sum of the categories and the view's cash target beside them,
  # marked only when it is exactly 100 % or above it, and the gap as a plain
  # row,
  # so that I see at once whether the plan adds up, and a deliberate choice
  # does not read like a mistake.
  #
  # Acceptance criteria:
  # - Under 100 % the sum has no mark and no warning, and a last row "Not
  #   allocated", muted, carries 100 less the sum, without a field.
  # - At exactly 100 % the sum reads "100% ✓", above it "✗" with the warning's
  #   class; neither has the row. The smallest weight a plan stores, 0.0001 %,
  #   is enough for either side.
  # - Saving the cash target, which has its own button (S37 L1), moves the sum
  #   and leaves the typed weights as they are.
  test "the sum is marked from 100 % on, and under it the gap is a row", %{conn: conn} = ctx do
    view = open_new_plan(conn, ctx.tree)

    # Typed for Equity and Bonds, saved as the cash target, and what the sum
    # and the gap read.
    for {equity, bonds, cash, sum, gap} <- [
          {"55", "25", "12", "92%", ["Not allocated 8%"]},
          {"55", "24.9999", "20", "99.9999%", ["Not allocated 0.0001%"]},
          {"55", "25", "20", "100% ✓", []},
          {"55", "25.0001", "20", "100.0001% ✗", []},
          {"55", "29", "20", "104% ✗", []}
        ] do
      type(view, [{ctx.equity, equity}, {ctx.bonds, bonds}])
      view |> form("#soll-view-cash-form", %{"cash_target" => cash}) |> render_submit()

      assert text(view, "[data-role='soll-sum']") == sum
      warned? = "is-target-mismatch" in classes(view, "tr.soll-row--sum")
      assert warned? == String.contains?(sum, "✗"), sum
      assert texts(view, "tfoot tr.soll-row--remainder:last-child") == gap, sum
      refute has_element?(view, "tr.soll-row--remainder input"), sum
    end
  end

  # User story (closing-act finding UAT-8):
  # As a maintainer reading the plan editor in German,
  # I want its running sums in the page's number format,
  # so that the editor and the Allocation basis line print one plan's sum the
  # same way.
  #
  # Acceptance criteria:
  # - The sum, a parent's sum of its children and the gap carry a decimal
  #   comma. The parent counts with its own weight; its children's stays a
  #   hint.
  test "the sums read in German, in the page's number format", %{conn: conn} = ctx do
    large = category!(ctx.tree, "Large caps", parent_id: ctx.equity.id)
    view = open_new_plan(german(conn), ctx.tree)

    type(view, [{ctx.equity, "55.5"}, {large, "31.5"}, {ctx.bonds, "40"}])

    assert text(view, "[data-role='soll-editor-scope']") == "für Ansicht Alles"
    assert text(view, "[data-role='soll-sum']") == "95,5%"
    assert text(view, "[data-role='soll-child-hint']", sep: "") == "Kinder Σ 31,5%"
    assert text(view, "tr.soll-row--remainder") == "Nicht verteilt 4,5%"
  end
end
