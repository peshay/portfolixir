defmodule PortfolixirWeb.AllocationHasTargetTest do
  # ADR-0023, amendment of 2026-12-05: the allocation read decides once whether
  # a row has a target, and Wealth's tab „Allokation & Ziele“ and the Overview's
  # two drift widgets ask the row. What a page draws is compared with the
  # allocation route's answer.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest, only: [element: 2, has_element?: 2, render_click: 1]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, money: 1, node!: 2, open: 2, text: 2, texts: 2]

  # Core 50 % and Satellite 50 %, each held at 46 %; Legacy held at 8 %, with
  # the target `legacy_target` names: "0" stores a target of 0 %, nil leaves the
  # category out of the plan. 1000 deposited and spent, so no cash is left.
  # Answers Legacy as the allocation route does.
  defp legacy!(legacy_target) do
    world = base_world()
    deposit!(world, "1000", day(-30))
    tree = tree!("Strategy")

    [core, satellite, legacy] =
      for {name, price} <- [{"Core", "46"}, {"Satellite", "46"}, {"Legacy", "8"}] do
        category = category!(tree, name)
        security = create_security!(name: "#{name} Test Fund", ticker: nil)
        assign!(security, category)
        buy!(world, security, quantity: "10", price: price, date: day(-29))
        put_quote!(security, day(0), price)
        category
      end

    targets = [{core, "0.5"}, {satellite, "0.5"}]
    put_targets!(world, targets ++ if(legacy_target, do: [{legacy, legacy_target}], else: []))

    data =
      api_data("/api/v1/portfolios/#{world.portfolio.id}/allocation?classification_id=#{tree.id}")

    Enum.find(data["categories"], &(&1["name"] == "Legacy"))
  end

  defp overview(conn) do
    dashboard!("Drift", stacked([{"off_target", "L"}, {"allocation_drift", "L"}]))
    open(conn, "/")
  end

  defp click(view, selector), do: view |> element(selector) |> render_click()

  @legacy "tr[data-role='allocation-category'][data-name='Legacy']"
  @drift_row "[data-role='allocation-drift-row'][data-name='Legacy']"
  @attention "#dashboard-attention "

  # The one listed row of `role` that names Legacy's security.
  defp position(view, role) do
    [row] =
      for row <- view |> document() |> Floki.find("tr[data-role='#{role}']"),
          text(row, "[data-role='position-name']") == "Legacy Test Fund",
          do: row

    row
  end

  # What the sunburst says of a category: the target its segment carries, for
  # the pointer and for the tap, and the centre's line once it is tapped.
  defp segment(view, name) do
    path = "path.sunburst-seg[data-label='#{name}']"
    targets = for key <- ~w(data-target phx-value-target), do: attribute(view, path, key)
    click(view, path)
    {targets, text(view, "[data-role='sunburst-centre'] .sunburst-centre__sub")}
  end

  # User story:
  # As the operator who typed 0 % for a category I still hold,
  # I want Wealth to show that target and how far I am from it,
  # so that a holding I decided to wind down reads as off target, not as a
  # category the plan forgot.
  test "Wealth shows a stored 0 % as a target with its drift", %{conn: conn} do
    legacy = legacy!("0")

    assert %{"has_target" => true, "drift_weight" => "0.08", "drift_value" => "80"} = legacy
    assert [%{"rebalance_quantity" => "10", "drift_value" => drift}] = legacy["positions"]

    view = open(conn, "/portfolio?tab=allocation")

    assert texts(view, "#{@legacy} td") ==
             ["▸ Legacy", "80.00", "8.0%", "0.0%", money(legacy["drift_value"]) <> " EUR"]

    assert segment(view, "Legacy") == {["0.0", "0.0"], "8.0 % · target 0.0 %"}

    click(view, "[data-role='drift-chip'][phx-value-pp='5']")
    assert text(view, "[data-role='drift-filter-summary']") =~ "Showing 1 of 3 categories"
    assert texts(view, "tr[data-role='allocation-category'] td:first-child") == ["▸ Legacy"]

    click(view, "[data-role='toggle-all-categories']")

    assert view |> position("allocation-position") |> texts("td") |> List.last() ==
             money(drift) <> " EUR Sell ≈ 10.00 units"
  end

  # User story:
  # As the operator holding a category my plan does not name,
  # I want Wealth to print no drift and no hint for it, and to say why,
  # so that I am never told to sell a holding the plan leaves alone.
  test "Wealth prints a dash and no hint for a category the plan does not name", %{conn: conn} do
    legacy = legacy!(nil)

    assert %{"has_target" => false, "drift_weight" => nil, "drift_value" => nil} = legacy
    assert [%{"drift_value" => nil, "rebalance_quantity" => nil}] = legacy["positions"]

    view = open(conn, "/portfolio?tab=allocation")

    # A dash is hidden from a screen reader, which hears the reason.
    assert texts(view, "#{@legacy} td") ==
             ["▸ Legacy", "80.00", "8.0%", "— No target", "— No drift: the plan sets no target"]

    assert texts(view, "#{@legacy} td.num [aria-hidden='true']") == ["—", "—"]

    assert segment(view, "Legacy") == {[nil, nil], "8.0 %"}
    assert segment(view, "Core") == {["50.0", "50.0"], "46.0 % · target 50.0 %"}

    click(view, "[data-role='toggle-all-categories']")

    assert view |> position("allocation-position") |> texts("td") |> List.last() == "—"

    click(view, "[data-role='drift-chip'][phx-value-pp='5']")
    assert text(view, "[data-role='drift-filter-summary']") =~ "Showing 0 of 3 categories"
    refute has_element?(view, @legacy)

    click(view, "[data-role='allocation-mode-flat']")
    assert view |> position("flat-position") |> texts("td") |> List.last() == "—"
  end

  # User story:
  # As the operator glancing at the Overview,
  # I want a category I set to 0 % and still hold at 8 % listed as off
  # target,
  # so that the card never says "all within ±5 pp" over a holding I meant
  # to sell.
  test "the Overview lists a stored 0 % held at 8 %", %{conn: conn} do
    legacy = legacy!("0")
    view = overview(conn)

    alert = node!(view, @attention <> "[data-role='drift-alert']")
    assert text(alert, []) =~ "Legacy"
    assert text(alert, []) =~ "8.0 pp above target"
    assert text(alert, []) =~ money(legacy["drift_value"]) <> " EUR"
    refute has_element?(view, @attention <> "[data-role='all-clear']")

    assert text(view, @drift_row <> " [data-role='drift-target']") == "0.0%"
    assert text(view, @drift_row <> " [data-role='drift-points']") == "+8.0 pp"
    assert text(view, @drift_row <> " [data-role='drift-arithmetic']") =~ "-80.00"
  end

  # User story:
  # As the operator holding a category my plan does not name,
  # I want the Overview to leave it out of the off-target count and to print
  # no drift for it,
  # so that both screens and the route agree that it has none.
  test "the Overview lists no drift for a category the plan does not name", %{conn: conn} do
    assert %{"drift_weight" => nil} = legacy!(nil)
    view = overview(conn)

    refute has_element?(view, @attention <> "[data-role='drift-alert']")
    assert has_element?(view, @attention <> "[data-role='all-clear']")

    row = text(view, @drift_row)
    assert row =~ "— No target"
    assert row =~ "— No drift: the plan sets no target"
    refute row =~ "pp"
    refute has_element?(view, @drift_row <> " .drift-bar")
    refute has_element?(view, @drift_row <> " [data-role='drift-arithmetic']")
  end
end
