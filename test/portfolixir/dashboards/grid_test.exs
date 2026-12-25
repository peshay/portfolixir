defmodule Portfolixir.Dashboards.GridTest do
  # `Dashboards.Grid`: a layout stored on the older grid, read on today's
  # (ADR-0062's amendment of 2026-11-25, point 3). The older grid's sizes were
  # S, W, M, T and L and its rows grew with their content; the context reads
  # them as S, M, L, L and XL, so the screen, the API and the MCP companion see
  # the same, and the next save of the layout stores it on today's grid. The
  # migration that brought the column is seeded_upgrade/dashboards_grid_test.exs.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use Portfolixir.DataCase, async: true, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Grid
  alias Portfolixir.Dashboards.Layout

  # „Überblick“ as the older grid stored it in every copy:
  # {kind, its place then, its place on today's grid}.
  @overview [
    {"total_value", {"S", 1, 1}, {"S", 1, 1}},
    {"data_quality", {"S", 4, 1}, {"S", 4, 1}},
    {"due", {"S", 7, 1}, {"S", 7, 1}},
    {"off_target", {"S", 10, 1}, {"S", 10, 1}},
    {"performance", {"L", 1, 2}, {"XL", 1, 3}},
    {"allocation_drift", {"T", 9, 2}, {"L", 1, 7}},
    {"movers", {"M", 1, 5}, {"L", 7, 7}},
    {"crashes", {"M", 7, 5}, {"L", 1, 11}},
    {"bitcoin_cycle", {"M", 1, 7}, {"L", 7, 11}},
    {"sale_review", {"M", 7, 7}, {"L", 1, 15}},
    {"snapshots", {"S", 1, 9}, {"S", 7, 15}}
  ]

  defp older_overview,
    do: for({kind, {size, col, row}, _today} <- @overview, do: item(kind, size, col, row))

  defp overview_today,
    do: for({kind, _then, {size, col, row}} <- @overview, do: item(kind, size, col, row))

  # User story:
  # As the operator updating from a release of the older grid,
  # I want my stored dashboards read on the new grid without a widget lost
  # or laid over another,
  # so that the update changes how they look, never what they hold.
  #
  # Acceptance criteria:
  # - Every widget is kept, in its order, each in the family its old size maps
  #   to, the rows doubled and the layout arranged: no overlap, and no gap a
  #   widget could float into.
  # - A size the kind no longer takes is read as the one of its sizes nearest
  #   to it; an unregistered kind keeps the family.
  # - A layout on the current grid is read as stored.
  test "a layout of the older grid is read in today's sizes, arranged, nothing lost" do
    assert Grid.read(1, older_overview()) == overview_today()
    assert Layout.validate(overview_today()) == {:ok, overview_today()}
    assert Grid.read(Grid.current(), overview_today()) == overview_today()

    rows = [
      {"a W as M", "due", "W", "M"},
      {"an M as L, too large for the kind", "due", "M", "M"},
      {"an L as XL, too wide for the kind", "crashes", "L", "L"},
      {"an S, too small for the kind", "contribution", "S", "L"},
      {"a T of a kind registered no more", "gone_kind", "T", "L"}
    ]

    read =
      for {name, kind, size, _today} <- rows do
        [%{"size" => today, "col" => 1, "row" => 1}] = Grid.read(1, [item(kind, size, 1, 1)])
        {name, kind, size, today}
      end

    assert read == rows
  end

  # Acceptance criteria:
  # - A dashboard stored on the older grid reads through the context, alone, in
  #   the list and in the menu, as today's grid reads it; a read and a rename
  #   leave the layout stored as it was.
  # - The next save of the layout stores it on the current grid, in the new
  #   sizes.
  test "a dashboard stored on the older grid reads on today's; the next save stores it so" do
    %{id: id} = overwrite!(dashboard!("Alt", []), grid: 1, layout: older_overview())
    stored = fn -> Map.take(Repo.get!(Dashboard, id), [:grid, :layout]) end

    assert Dashboards.get_dashboard(id).layout == overview_today()
    assert [%Dashboard{id: ^id} = listed] = Dashboards.list_dashboards()
    assert listed.layout == overview_today()
    assert Dashboards.entries() == [%{type: :dashboard, dashboard: listed}]
    assert stored.() == %{grid: 1, layout: older_overview()}

    {:ok, renamed} = Dashboards.update_dashboard(Actor.owner_ui(), id, %{"name" => "Neu"})
    assert renamed.layout == overview_today()
    assert stored.() == %{grid: 1, layout: older_overview()}

    {:ok, saved} =
      Dashboards.replace_dashboard(Actor.owner_ui(), id, %{
        "name" => "Neu",
        "layout" => overview_today(),
        "lock_version" => renamed.lock_version
      })

    assert saved.layout == overview_today()
    assert stored.() == %{grid: Grid.current(), layout: overview_today()}
  end
end
