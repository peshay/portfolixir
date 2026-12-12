defmodule PortfolixirWeb.DashboardScopeGoneTest do
  # S40 G2 (#1602; R-026's dashboard form): a dashboard opened on a view by
  # its address, `?scope=<id>`, whose view is deleted in a second session.
  # Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.Format

  # Two depots in one currency: Home holds Alpha Works, Away holds Bravo
  # Freight. The view "Away view" includes Away's depot only.
  defp seed do
    Classifications.ensure_builtins()

    home = base_world(name: "Home", cash_name: "Home Cash", depot_name: "Home Depot")
    away = base_world(name: "Away", cash_name: "Away Cash", depot_name: "Away Depot")

    alpha = create_security!(name: "Alpha Works", ticker: "ALPW")
    bravo = create_security!(name: "Bravo Freight", ticker: "BRVF")

    buy!(home, alpha, quantity: "10", price: "100", date: ~D[2026-01-05])
    buy!(away, bravo, quantity: "4", price: "50", date: ~D[2026-01-05])
    put_quote!(alpha, ~D[2026-01-06], "110")
    put_quote!(bravo, ~D[2026-01-06], "55")

    {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Away tag"})
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), away.depot, [bucket.id])

    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Away view", include_all: false})
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [bucket.id], [])

    {:ok, board} = Dashboards.copy_template(Actor.owner_ui(), "holdings", %{})

    %{alpha: alpha, bravo: bravo, view: view, board: board}
  end

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp doc(lv), do: lv |> render() |> Floki.parse_document!()

  defp texts(doc, selector) do
    doc
    |> Floki.find(selector)
    |> Enum.map(&(&1 |> Floki.text() |> String.replace(~r/\s+/, " ") |> String.trim()))
  end

  # The one text the selector reads, in every form the widget draws it.
  defp text(doc, selector) do
    [text] = doc |> texts(selector) |> Enum.uniq()
    text
  end

  defp position_ids(doc) do
    doc
    |> Floki.find(~s(#dashboard-positions-positions-table [data-role="holdings-position"]))
    |> Floki.attribute("data-security-id")
    |> Enum.uniq()
    |> Enum.sort()
  end

  # User story (S40 G2, #1602; R-026's dashboard form):
  # As the operator who opened a dashboard on a view by its address,
  # I want the dashboard to fall back to its default scope for every widget
  # once that view is deleted in a second session, and to say so once,
  # so that no footer names a view that no longer exists and no figure is
  # left over from it beside figures of another scope.
  #
  # Acceptance criteria:
  # - A starter opened with `?scope=<view>` reads the view: every footer
  #   names it, and „Kennzahlen“'s total is the view's.
  # - After the view's delete and a period switch, every footer names
  #   Everything, the dashboard's default; „Kennzahlen“'s total,
  #   securities and cash equal GET /api/v1/valuation's, the period's
  #   result GET /api/v1/performance's over the same period, and
  #   „Positionen“ and „Konten“ list both depots' rows.
  # - One notice says the view no longer exists and what the dashboard
  #   reads instead, and it stands while the address names the view.
  test "a dashboard whose address names a deleted view reads its default, and says so",
       %{conn: conn} do
    %{alpha: alpha, bravo: bravo, board: board, view: view} = seed()

    {:ok, lv, _html} = live(conn, "/dashboards/#{board.id}?scope=#{view.id}")
    render_async(lv)
    before = doc(lv)

    footers = texts(before, ~s([data-role="widget-scope"]))
    assert length(footers) == 6
    assert Enum.all?(footers, &(&1 == "View Away view")), inspect(footers)
    # The view's: Bravo's 4 × 55 in its depot, no cash account.
    assert text(before, ~s([data-role="kf-total"] .widget-figure__value)) == "220.00 EUR"
    assert position_ids(before) == [to_string(bravo.id)]
    assert texts(before, ~s([data-role="dashboard-scope-gone"])) == []

    # The second session deletes the view while this page shows it.
    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)

    render_patch(lv, "/dashboards/#{board.id}?scope=#{view.id}&period=max")
    render_async(lv)
    render_async(lv)
    after_delete = doc(lv)

    footers = texts(after_delete, ~s([data-role="widget-scope"]))
    assert length(footers) == 6
    assert Enum.all?(footers, &(&1 == "View Everything")), inspect(footers)

    valuation = api("/api/v1/valuation")
    performance = api("/api/v1/performance?period=max")
    money = &Format.money(Decimal.new(&1))

    # Everything: 1,100.00 + 220.00 in the depots, -1,000.00 - 200.00 in
    # the cash accounts the buys drew on.
    assert valuation["total_with_cash"] == "120"

    assert text(after_delete, ~s([data-role="kf-total"] .widget-figure__value)) ==
             money.(valuation["total_with_cash"]) <> " EUR"

    assert text(after_delete, ~s([data-role="kf-securities"] b)) ==
             money.(valuation["total_value"])

    assert text(after_delete, ~s([data-role="kf-cash"] b)) == money.(valuation["total_cash"])

    result =
      Decimal.new(performance["end_value"])
      |> Decimal.sub(Decimal.new(performance["start_value"]))
      |> Decimal.sub(Decimal.new(performance["net_external_flows"]))

    assert text(after_delete, ~s([data-role="kf-result-value"])) ==
             Format.signed_decimal(result, 2)

    assert position_ids(after_delete) == Enum.sort([to_string(alpha.id), to_string(bravo.id)])

    cash = after_delete |> texts("#dashboard-cash-accounts table") |> Enum.join(" ")
    assert cash =~ "Home Cash"
    assert cash =~ "Away Cash"

    assert texts(after_delete, ~s([data-role="dashboard-scope-gone"])) == [
             "The selected view no longer exists · reads Everything"
           ]

    assert texts(after_delete, ~s([data-role="dashboard-scope-name"])) == ["Everything"]
  end

  # User story (S40 closing act, G2's surface; #1602, R-026's dashboard form):
  # As the operator who opened a dashboard on a view by its address,
  # I want a widget control that changes no address to notice that the view
  # was deleted in a second session,
  # so that the page never shows two scopes side by side, nor a footer that
  # names a view that no longer exists.
  #
  # Acceptance criteria:
  # - After the view's delete, a tree switch in „Allokation“ (no address
  #   change) reads the dashboard's default: every footer names
  #   Everything, the allocation lists Everything's positions and the
  #   bar's note says the view no longer exists.
  test "a widget control after the view's delete reads the default, and says so",
       %{conn: conn} do
    %{alpha: alpha, view: view} = seed()
    {:ok, board} = Dashboards.copy_template(Actor.owner_ui(), "allocation_targets", %{})

    {:ok, lv, _html} = live(conn, "/dashboards/#{board.id}?scope=#{view.id}")
    render_async(lv)
    before = doc(lv)

    footers = texts(before, ~s([data-role="widget-scope"]))
    assert footers != []
    assert Enum.all?(footers, &(&1 == "View Away view")), inspect(footers)
    refute before |> Floki.find("#dashboard-allocation") |> Floki.text() =~ alpha.name

    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)

    select = "#dashboard-allocation-allocation-classification"
    [current] = before |> Floki.find(select <> " option[selected]") |> Floki.attribute("value")

    other =
      before
      |> Floki.find(select <> " option")
      |> Floki.attribute("value")
      |> Enum.find(&(&1 != current))

    lv
    |> form(select <> "-form", %{"classification_id" => other})
    |> render_change()

    render_async(lv)
    render_async(lv)
    after_delete = doc(lv)

    footers = texts(after_delete, ~s([data-role="widget-scope"]))
    assert footers != []
    assert Enum.all?(footers, &(&1 == "View Everything")), inspect(footers)
    assert after_delete |> Floki.find("#dashboard-allocation") |> Floki.text() =~ alpha.name

    assert texts(after_delete, ~s([data-role="dashboard-scope-gone"])) == [
             "The selected view no longer exists · reads Everything"
           ]
  end
end
