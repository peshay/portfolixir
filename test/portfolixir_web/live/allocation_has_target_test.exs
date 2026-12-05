defmodule PortfolixirWeb.AllocationHasTargetTest do
  # Sprint 37 A3 (#1518 and #1519, findings R-012 and R-013; ADR-0023,
  # amendment of 2026-12-05): the allocation read decides once whether a
  # row has a target, and Wealth's tab „Allokation & Ziele“ and the
  # Overview's two drift widgets ask the row. Every figure a screen draws
  # here is compared with the allocation route's answer for the same
  # portfolio, tree and scope; the read has no period. Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Portfolios.Targets
  alias PortfolixirWeb.Format

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(html),
    do:
      html
      |> Floki.parse_fragment!()
      |> Floki.text(sep: " ")
      |> String.replace(~r/\s+/, " ")
      |> String.trim()

  # Core 50 % and Satellite 50 %, each held at 46 %; Legacy held at 8 %,
  # with the target `legacy_target` names: "0" stores a target of 0 %, nil
  # leaves the category out of the plan. 1000 deposited and spent, so the
  # basis is 1000 and no cash is left.
  defp world(legacy_target) do
    today = Clock.today()
    world = base_world(name: "Targets")
    deposit!(world, "1000", Date.add(today, -30))

    owner = Actor.owner_ui()
    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategy"})

    categories =
      for {name, security_name, ticker, price} <- [
            {"Core", "Core Test Fund", "CTF", "46"},
            {"Satellite", "Satellite Test Fund", "STF", "46"},
            {"Legacy", "Legacy Test Fund", "LTF", "8"}
          ],
          into: %{} do
        {:ok, category} =
          Classifications.create_category(owner, %{classification_id: tree.id, name: name})

        security = create_security!(name: security_name, ticker: ticker)
        {:ok, _} = Classifications.assign_security(owner, security.id, tree.id, category.id)
        buy!(world, security, quantity: "10", price: price, date: Date.add(today, -29))
        put_quote!(security, today, price)

        {name, category}
      end

    targets =
      [
        %{"category_id" => categories["Core"].id, "target_weight" => "0.5"},
        %{"category_id" => categories["Satellite"].id, "target_weight" => "0.5"}
      ] ++
        if legacy_target,
          do: [%{"category_id" => categories["Legacy"].id, "target_weight" => legacy_target}],
          else: []

    {:ok, _} = Targets.set_targets(owner, world.portfolio.id, tree.id, targets)

    Map.merge(world, %{tree: tree, categories: categories})
  end

  defp allocation_api(world),
    do:
      api(
        "/api/v1/portfolios/#{world.portfolio.id}/allocation?classification_id=#{world.tree.id}"
      )

  defp api_row(data, name), do: Enum.find(data["categories"], &(&1["name"] == name))

  defp wealth(conn) do
    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)
    view
  end

  defp category_row(view, name),
    do: view |> element(~s(tr[data-role="allocation-category"][data-name="#{name}"])) |> render()

  defp overview(conn) do
    {:ok, _} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Drift",
        "layout" => [
          %{"kind" => "off_target", "size" => "L", "col" => 1, "row" => 1},
          %{"kind" => "allocation_drift", "size" => "L", "col" => 1, "row" => 5}
        ]
      })

    {:ok, view, _html} = live(conn, "/")
    render_async(view)
    view
  end

  # User story:
  # As the operator who typed 0 % for a category I still hold,
  # I want Wealth to show that target and how far I am from it,
  # so that a holding I decided to wind down reads as off target, not as a
  # category the plan forgot.
  #
  # Acceptance criteria:
  # - Legacy at a stored 0 %, held at 8 %: its row prints the target 0.0 %
  #   and the drift the route answers (80.00 EUR), no dash.
  # - The „≥ 5 pp“ chip lists the row, and the count line counts it.
  # - Its security carries the category's share of the drift and the hint.
  test "Wealth shows a stored 0 % as a target with its drift", %{conn: conn} do
    world = world("0")
    data = allocation_api(world)
    legacy = api_row(data, "Legacy")

    assert legacy["has_target"] == true
    assert legacy["drift_weight"] == "0.08"
    assert legacy["drift_value"] == "80"

    view = wealth(conn)
    row = text(category_row(view, "Legacy"))

    assert row =~ "8.0%"
    assert row =~ "0.0%"
    assert row =~ Format.money(Decimal.new(legacy["drift_value"])) <> " EUR"
    refute row =~ "—"

    view |> element(~s([data-role="drift-chip"][phx-value-pp="5"])) |> render_click()

    summary = view |> element(~s([data-role="drift-filter-summary"])) |> render() |> text()
    assert summary =~ "Showing 1 of 3 categories"
    assert has_element?(view, ~s(tr[data-role="allocation-category"][data-name="Legacy"]))
    refute has_element?(view, ~s(tr[data-role="allocation-category"][data-name="Core"]))

    view |> element(~s([data-role="toggle-all-categories"])) |> render_click()

    position =
      view |> element(~s(tr[data-role="allocation-position"]), "Legacy Test Fund") |> render()

    [api_position] = legacy["positions"]
    assert api_position["rebalance_quantity"] == "10"
    assert text(position) =~ Format.money(Decimal.new(api_position["drift_value"])) <> " EUR"
    assert position =~ ~s(data-role="rebalance-hint")
    assert text(position) =~ "Sell ≈ 10.00 units"
  end

  # User story:
  # As the operator holding a category my plan does not name,
  # I want Wealth to print no drift and no hint for it, and to say why,
  # so that I am never told to sell a holding the plan leaves alone.
  #
  # Acceptance criteria:
  # - Legacy without a target row: its Target and Drift cells print a dash
  #   whose reading says there is no target, as the route answers null.
  # - The „≥ 5 pp“ chip does not list the row and does not count it.
  # - Its security prints a dash and no hint, in the tree and in the flat
  #   list.
  test "Wealth prints a dash and no hint for a category the plan does not name", %{conn: conn} do
    world = world(nil)
    data = allocation_api(world)
    legacy = api_row(data, "Legacy")

    assert legacy["has_target"] == false
    assert legacy["drift_weight"] == nil
    assert legacy["drift_value"] == nil
    assert [%{"drift_value" => nil, "rebalance_quantity" => nil}] = legacy["positions"]

    view = wealth(conn)
    row = category_row(view, "Legacy")

    assert text(row) =~ "8.0%"
    refute text(row) =~ "EUR"
    # Two dashes, each hidden from a screen reader, which hears the reason.
    assert row |> Floki.parse_fragment!() |> Floki.find(~s([aria-hidden="true"])) |> length() >= 2
    assert text(row) =~ "No target"
    assert text(row) =~ "No drift: the plan sets no target"

    view |> element(~s([data-role="toggle-all-categories"])) |> render_click()

    position =
      view |> element(~s(tr[data-role="allocation-position"]), "Legacy Test Fund") |> render()

    refute position =~ ~s(data-role="rebalance-hint")
    refute text(position) =~ "EUR"
    assert text(position) =~ "—"

    view |> element(~s([data-role="drift-chip"][phx-value-pp="5"])) |> render_click()

    summary = view |> element(~s([data-role="drift-filter-summary"])) |> render() |> text()
    assert summary =~ "Showing 0 of 3 categories"
    refute has_element?(view, ~s(tr[data-role="allocation-category"][data-name="Legacy"]))

    view |> element(~s([data-role="allocation-mode-flat"])) |> render_click()

    flat =
      view |> element(~s(tr[data-role="flat-position"]), "Legacy Test Fund") |> render()

    refute flat =~ ~s(data-role="rebalance-hint")
    refute text(flat) =~ "EUR"
  end

  # User story:
  # As the operator glancing at the Overview,
  # I want a category I set to 0 % and still hold at 8 % listed as off
  # target,
  # so that the card never says "all within ±5 pp" over a holding I meant
  # to sell.
  #
  # Acceptance criteria:
  # - „Abseits des Ziels“ lists Legacy, 8.0 pp above target and the amount
  #   the route answers; the all-clear line is absent.
  # - „Allokation und Drift“ prints Legacy's target 0.0 % and +8.0 pp, and
  #   its amount to target.
  test "the Overview lists a stored 0 % held at 8 %", %{conn: conn} do
    world = world("0")
    legacy = world |> allocation_api() |> api_row("Legacy")
    view = overview(conn)

    alert =
      view |> element(~s(#dashboard-attention [data-role="drift-alert"]), "Legacy") |> render()

    assert text(alert) =~ "8.0 pp above target"
    assert text(alert) =~ Format.money(Decimal.new(legacy["drift_value"])) <> " EUR"
    refute has_element?(view, "#dashboard-attention [data-role='all-clear']")

    row =
      view
      |> element(~s([data-role="allocation-drift-row"][data-name="Legacy"]))
      |> render()

    assert row
           |> Floki.parse_fragment!()
           |> Floki.find(~s([data-role="drift-target"]))
           |> text_of() ==
             "0.0%"

    assert row
           |> Floki.parse_fragment!()
           |> Floki.find(~s([data-role="drift-points"]))
           |> text_of() ==
             "+8.0 pp"

    assert row =~ ~s(data-role="drift-arithmetic")
    assert text(row) =~ "-80.00"
  end

  # User story:
  # As the operator holding a category my plan does not name,
  # I want the Overview to leave it out of the off-target count and to print
  # no drift for it,
  # so that both screens and the route agree that it has none.
  #
  # Acceptance criteria:
  # - „Abseits des Ziels“ does not list Legacy and says all targets are
  #   within the threshold.
  # - „Allokation und Drift“ prints a dash for Legacy's target and drift,
  #   each with a reading, no bar and no amount.
  test "the Overview lists no drift for a category the plan does not name", %{conn: conn} do
    world = world(nil)
    assert %{"drift_weight" => nil} = world |> allocation_api() |> api_row("Legacy")
    view = overview(conn)

    refute has_element?(view, ~s(#dashboard-attention [data-role="drift-alert"]))
    assert has_element?(view, "#dashboard-attention [data-role='all-clear']")

    row =
      view
      |> element(~s([data-role="allocation-drift-row"][data-name="Legacy"]))
      |> render()

    assert text(row) =~ "No target"
    assert text(row) =~ "No drift: the plan sets no target"
    refute row =~ "drift-bar"
    refute row =~ ~s(data-role="drift-arithmetic")
    refute text(row) =~ "pp"
  end

  defp text_of(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()
end
