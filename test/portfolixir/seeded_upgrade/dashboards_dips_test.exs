defmodule Portfolixir.SeededUpgrade.DashboardsDipsTest do
  # Sprint 44 W3 (ADR-0062's amendment of 2027-01-01, point 2): the migration
  # that turns the kinds `crashes` and `rebounders` into `dips`, run over the
  # dashboards an upgrading instance holds, and back (docs/development/guide.md,
  # "Upgrade migrations over legacy rows"). Every name is synthetic.
  #
  # async: false -- see Portfolixir.SeededUpgrade, "Where the cases run".
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures,
    only: [crash_kinds_until_sprint44_layout: 1, crash_kinds_as_dips_layout: 1, item: 4, item: 5]

  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.ScratchDatabase
  alias Portfolixir.SeededUpgrade

  @moduletag :seeded_upgrade

  # The last migration of the release before, and this one.
  @before 20_261_125_140_100
  @dips 20_270_101_120_000

  # The view an item names, stored in the scratch database.
  @view 7

  # Sprint 31's grid: an M of 6 × 2 and an L of 8 × 3, both drawn as an L.
  @old_grid [
    %{"kind" => "crashes", "size" => "M", "col" => 1, "row" => 1, "settings" => %{}},
    %{"kind" => "crashes", "size" => "L", "col" => 1, "row" => 3}
  ]

  # User story (ADR-0062's amendment of 2027-01-01, point 2):
  # As the operator whose dashboards hold the crashes compared and the
  # rebounders,
  # I want both to come through the update as „Dips im Vergleich“ where they
  # stood,
  # so that the update changes what a tile answers, never costs me one.
  #
  # Acceptance criteria:
  # - Seeded with a dashboard of both kinds between two others, one written on
  #   Sprint 31's grid, one without either kind and an empty one, each item of
  #   the two kinds is `dips` at its place, in its size, with its view; the
  #   rebounders keep `recovery`. Every other item is as it was, in its order.
  # - Read through the context, each layout is valid, and each tile is as
  #   large as the release before drew it.
  # - Each changed dashboard has the next lock_version and one journal entry
  #   with the row before and after; the entry written before stays as it was,
  #   and a dashboard without the kinds is not touched.
  # - Run again, it changes nothing and journals nothing.
  # - Rolled back, every layout is the one seeded.
  @tag seeded_upgrade: 20_270_101_120_000
  test "the two crash kinds become dips in their places, once, and go back",
       %{seeded_upgrade: migration} do
    upgrade = SeededUpgrade.upgrade!(from: @before, to: @dips, seed: &seed/1)
    assert upgrade.migrated == [migration]
    [both, old_grid, neither, empty] = upgrade.seeded

    moved = [
      [both, 2, 4, crash_kinds_as_dips_layout(@view)],
      [
        old_grid,
        1,
        2,
        [
          %{"kind" => "dips", "size" => "M", "col" => 1, "row" => 1, "settings" => %{}},
          %{"kind" => "dips", "size" => "M", "col" => 1, "row" => 3}
        ]
      ],
      [neither, 2, 1, [item("due", "S", 1, 1)]],
      [empty, 2, 1, []]
    ]

    assert stored(upgrade) == moved

    for {id, sizes} <- [{both, ~w(S S L L XL)}, {old_grid, ~w(L L)}] do
      {layout, validated} =
        ScratchDatabase.run(upgrade, fn ->
          layout = Dashboards.get_dashboard(id).layout
          {layout, Layout.validate(layout)}
        end)

      assert Enum.map(layout, & &1["size"]) == sizes
      assert {:ok, [_ | _]} = validated
    end

    assert [[^both, "create", nil, written], [^both, "update", before, later], [^old_grid | _]] =
             entries = journal(upgrade)

    assert written["layout"] == crash_kinds_until_sprint44_layout(@view)
    assert before["layout"] == crash_kinds_until_sprint44_layout(@view)
    assert later["layout"] == crash_kinds_as_dips_layout(@view)
    assert {before["lock_version"], later["lock_version"]} == {3, 4}

    assert Map.drop(before, ~w(layout lock_version updated_at)) ==
             Map.drop(later, ~w(layout lock_version updated_at))

    assert Enum.sort(Map.keys(later)) ==
             ~w(grid id inserted_at layout lock_version name position template_key updated_at view_id)

    assert {:ok, _time, 0} = DateTime.from_iso8601(later["updated_at"])

    # Run again over what it left.
    SeededUpgrade.query!(upgrade, "DELETE FROM schema_migrations WHERE version = $1", [@dips])
    ScratchDatabase.migrate!(upgrade, @dips, upgrade.migrations)
    assert stored(upgrade) == moved
    assert journal(upgrade) == entries

    assert SeededUpgrade.down!(upgrade, 1) == [migration]

    assert [
             [^both, 2, 5, layout],
             [^old_grid, 1, 3, [first, second]],
             [^neither, 2, 1, [_due]],
             [^empty, 2, 1, []]
           ] = stored(upgrade)

    assert layout == crash_kinds_until_sprint44_layout(@view)
    assert {first["kind"], first["size"]} == {"crashes", "M"}
    assert {second["kind"], second["size"]} == {"crashes", "M"}
  end

  # User story:
  # As the operator who goes back to the release before,
  # I want a tile made with the new one to be a tile the old one draws,
  # so that a rollback costs a view, never a tile.
  #
  # Acceptance criteria:
  # - An XL of „Gefallen“ with its own view and depth goes back as `crashes` at
  #   L without settings; one of „Erholt“ as `rebounders` at its size with its
  #   view.
  @tag seeded_upgrade: 20_270_101_120_000
  test "a tile made after the update goes back as one the release before takes",
       %{seeded_upgrade: migration} do
    upgrade = SeededUpgrade.upgrade!(from: @before, to: @dips, seed: fn _db -> nil end)
    assert upgrade.migrated == [migration]

    SeededUpgrade.journaled!(upgrade, fn ->
      dashboard(upgrade, "Danach", 1, 2, [
        item("dips", "XL", 1, 1, %{"view_id" => @view, "mode" => "fall", "depth" => "crash"}),
        item("dips", "XL", 1, 5, %{"view_id" => @view, "mode" => "recovery", "depth" => "dip"})
      ])
    end)

    assert SeededUpgrade.down!(upgrade, 1) == [migration]

    assert [[_id, 2, 2, layout]] = stored(upgrade)

    assert layout == [
             item("crashes", "L", 1, 1),
             item("rebounders", "XL", 1, 5, %{"view_id" => @view})
           ]
  end

  defp stored(db) do
    SeededUpgrade.query!(
      db,
      "SELECT id, grid, lock_version, layout FROM dashboards ORDER BY id"
    ).rows
  end

  defp journal(db) do
    SeededUpgrade.query!(
      db,
      """
      SELECT resource_id::bigint, operation, before, after FROM audit_journal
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

    both = dashboard(db, "Überblick", 1, 2, crash_kinds_until_sprint44_layout(@view), 3)

    SeededUpgrade.query!(
      db,
      """
      INSERT INTO audit_journal
        (actor_type, actor_label, operation, resource_type, resource_id, after, inserted_at)
      VALUES ('operator_ui', NULL, 'create', 'dashboard', $1, $2, now())
      """,
      [Integer.to_string(both), %{"layout" => crash_kinds_until_sprint44_layout(@view)}]
    )

    [
      both,
      dashboard(db, "Alt", 2, 1, @old_grid),
      dashboard(db, "Ohne", 3, 2, [item("due", "S", 1, 1)]),
      dashboard(db, "Leer", 4, 2, [])
    ]
  end

  defp dashboard(db, name, position, grid, layout, version \\ 1) do
    %{rows: [[id]]} =
      SeededUpgrade.query!(
        db,
        """
        INSERT INTO dashboards
          (name, position, grid, layout, lock_version, inserted_at, updated_at)
        VALUES ($1, $2, $3, $4, $5, now(), now())
        RETURNING id
        """,
        [name, position, grid, layout, version]
      )

    id
  end
end
