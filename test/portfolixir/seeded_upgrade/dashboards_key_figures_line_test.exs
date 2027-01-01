defmodule Portfolixir.SeededUpgrade.DashboardsKeyFiguresLineTest do
  # Sprint 46 W2 (ADR-0062's third amendment of 2027-01-01, point 8): the
  # migration that turns the kind `summary_line` into the form `line` of
  # `wealth_key_figures`, run over the dashboards an upgrading instance holds,
  # and back (docs/development/guide.md, "Upgrade migrations over legacy
  # rows"). Every name is synthetic.
  #
  # async: false -- see Portfolixir.SeededUpgrade, "Where the cases run".
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures, only: [item: 4, item: 5]

  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.ScratchDatabase
  alias Portfolixir.SeededUpgrade

  @moduletag :seeded_upgrade

  # The last migration before, and this one.
  @before 20_270_102_141_500
  @line 20_270_102_200_000

  # The view an item names, stored in the scratch database.
  @view 7

  # „Allokation & Ziele“ as an operator keeps it: the line at its head, another
  # with a view and a pin among the widgets, one without settings.
  @former [
    %{"kind" => "summary_line", "size" => "row", "col" => 1, "row" => 1, "settings" => %{}},
    %{"kind" => "allocation", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}},
    %{"kind" => "due", "size" => "S", "col" => 10, "row" => 3, "settings" => %{}},
    %{
      "kind" => "summary_line",
      "size" => "row",
      "col" => 1,
      "row" => 9,
      "settings" => %{"view_id" => @view, "period" => "3m"}
    },
    %{
      "kind" => "wealth_key_figures",
      "size" => "row",
      "col" => 1,
      "row" => 10,
      "settings" => %{}
    },
    %{"kind" => "summary_line", "size" => "row", "col" => 1, "row" => 11}
  ]

  @turned [
    %{
      "kind" => "wealth_key_figures",
      "size" => "row",
      "col" => 1,
      "row" => 1,
      "settings" => %{"form" => "line"}
    },
    %{"kind" => "allocation", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}},
    %{"kind" => "due", "size" => "S", "col" => 10, "row" => 3, "settings" => %{}},
    %{
      "kind" => "wealth_key_figures",
      "size" => "row",
      "col" => 1,
      "row" => 9,
      "settings" => %{"form" => "line", "view_id" => @view, "period" => "3m"}
    },
    %{
      "kind" => "wealth_key_figures",
      "size" => "row",
      "col" => 1,
      "row" => 10,
      "settings" => %{}
    },
    %{
      "kind" => "wealth_key_figures",
      "size" => "row",
      "col" => 1,
      "row" => 11,
      "settings" => %{"form" => "line"}
    }
  ]

  # User story (ADR-0062's third amendment of 2027-01-01, point 8):
  # As the operator whose dashboard opens on the line of key figures,
  # I want it to come through the update as „Kennzahlen“ in one line, where it
  # stood,
  # so that the update costs me no widget and moves none.
  #
  # Acceptance criteria:
  # - Seeded with a dashboard of three lines among others, one without a line,
  #   one that holds „Kennzahlen“ already and an empty one, each line is
  #   `wealth_key_figures` with `form` `line` at its place, in its size, with
  #   its view and its period; every other item is as it was, in its order.
  # - The layout is valid, read through the context.
  # - The changed dashboard has the next lock_version and one journal entry
  #   with the row before and after, by the system job; the others are not
  #   touched, and an entry written before stays as it was.
  # - Run again, it changes nothing and journals nothing.
  # - Rolled back, every layout is the one seeded.
  @tag seeded_upgrade: 20_270_102_200_000
  test "the line of key figures becomes a form of them in its place, once, and goes back",
       %{seeded_upgrade: migration} do
    upgrade = SeededUpgrade.upgrade!(from: @before, to: @line, seed: &seed/1)
    assert upgrade.migrated == [migration]
    [lines, neither, figures, empty] = upgrade.seeded

    others = [
      [neither, 1, [item("due", "S", 1, 1)]],
      [figures, 5, [item("wealth_key_figures", "row", 1, 1, %{"period" => "ytd"})]],
      [empty, 1, []]
    ]

    moved = [[lines, 4, @turned] | others]
    assert stored(upgrade) == moved

    {layout, validated} =
      ScratchDatabase.run(upgrade, fn ->
        layout = Dashboards.get_dashboard(lines).layout
        {layout, Layout.validate(layout)}
      end)

    assert layout == @turned
    assert validated == {:ok, @turned}

    assert [[^lines, _ui, "create", nil, written], [^lines, job, "update", before, later]] =
             entries = journal(upgrade)

    assert job == "key_figures_replace_summary_line"
    assert written["layout"] == @former
    assert before["layout"] == @former
    assert later["layout"] == @turned
    assert {before["lock_version"], later["lock_version"]} == {3, 4}

    assert Map.drop(before, ~w(layout lock_version updated_at)) ==
             Map.drop(later, ~w(layout lock_version updated_at))

    assert {:ok, _time, 0} = DateTime.from_iso8601(later["updated_at"])

    # Run again over what it left.
    SeededUpgrade.query!(upgrade, "DELETE FROM schema_migrations WHERE version = $1", [@line])
    ScratchDatabase.migrate!(upgrade, @line, upgrade.migrations)
    assert stored(upgrade) == moved
    assert journal(upgrade) == entries

    assert SeededUpgrade.down!(upgrade, 1) == [migration]
    assert [[^lines, 5, back] | untouched] = stored(upgrade)
    assert untouched == others
    assert back == List.update_at(@former, 5, &Map.put(&1, "settings", %{}))
    assert [_create, _up, [^lines, ^job, "update", _turned, _former]] = journal(upgrade)
  end

  # User story:
  # As the operator who goes back to the release before,
  # I want „Kennzahlen“ kept in its full form to be one the old release takes,
  # so that the next save of my dashboard is not refused for it.
  #
  # Acceptance criteria:
  # - An item with `form` `full` stays `wealth_key_figures` and loses the
  #   setting the release before does not know; its view and its period stay.
  @tag seeded_upgrade: 20_270_102_200_000
  test "the full form goes back without the setting the release before does not know",
       %{seeded_upgrade: migration} do
    upgrade = SeededUpgrade.upgrade!(from: @before, to: @line, seed: fn _db -> nil end)
    assert upgrade.migrated == [migration]
    kept = %{"form" => "full", "view_id" => @view, "period" => "1m"}

    SeededUpgrade.journaled!(upgrade, fn ->
      dashboard(upgrade, "Danach", 1, [item("wealth_key_figures", "row", 1, 1, kept)])
    end)

    assert SeededUpgrade.down!(upgrade, 1) == [migration]

    assert [[_id, 2, layout]] = stored(upgrade)
    assert layout == [item("wealth_key_figures", "row", 1, 1, Map.delete(kept, "form"))]
  end

  defp stored(db) do
    SeededUpgrade.query!(db, "SELECT id, lock_version, layout FROM dashboards ORDER BY id").rows
  end

  defp journal(db) do
    SeededUpgrade.query!(
      db,
      """
      SELECT resource_id::bigint, actor_label, operation, before, after FROM audit_journal
       WHERE resource_type = 'dashboard' ORDER BY id
      """
    ).rows
  end

  defp seed(db) do
    SeededUpgrade.query!(
      db,
      "INSERT INTO views (id, name, inserted_at, updated_at) VALUES ($1, 'Kern', now(), now())",
      [@view]
    )

    lines = dashboard(db, "Allokation & Ziele", 1, @former, 3)

    SeededUpgrade.query!(
      db,
      """
      INSERT INTO audit_journal
        (actor_type, actor_label, operation, resource_type, resource_id, after, inserted_at)
      VALUES ('operator_ui', NULL, 'create', 'dashboard', $1, $2, now())
      """,
      [Integer.to_string(lines), %{"layout" => @former}]
    )

    [
      lines,
      dashboard(db, "Ohne", 2, [item("due", "S", 1, 1)]),
      dashboard(
        db,
        "Bestände",
        3,
        [item("wealth_key_figures", "row", 1, 1, %{"period" => "ytd"})],
        5
      ),
      dashboard(db, "Leer", 4, [])
    ]
  end

  defp dashboard(db, name, position, layout, version \\ 1) do
    %{rows: [[id]]} =
      SeededUpgrade.query!(
        db,
        """
        INSERT INTO dashboards
          (name, position, grid, layout, lock_version, inserted_at, updated_at)
        VALUES ($1, $2, 2, $3, $4, now(), now())
        RETURNING id
        """,
        [name, position, layout, version]
      )

    id
  end
end
