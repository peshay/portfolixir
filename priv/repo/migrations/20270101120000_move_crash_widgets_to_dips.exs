defmodule Portfolixir.Repo.Migrations.MoveCrashWidgetsToDips do
  @moduledoc """
  Sprint 44 W3 (ADR-0062's amendment of 2027-01-01, point 2): two widget
  kinds become one. Every stored item of the kinds `crashes` („Crashes im
  Vergleich“) and `rebounders` („Erholer nach Crashes“) becomes `dips`
  („Dips im Vergleich“) at its place, in its size and with its view; the
  rebounders open in „Erholt“ (`settings.mode` `recovery`). No item is added,
  dropped or moved, and a layout without either kind is not touched, so a
  second run changes nothing.

  **Sprint 31's grid** (`grid` 1): its L is read as an XL today
  (`Portfolixir.Dashboards.Grid`), a size `crashes` did not take and was
  therefore drawn as an L. `dips` takes it, so such an item is stored as the
  M that grid reads as an L: it stays as large as it was drawn.

  **Back again:** an item of `dips` that keeps `recovery` becomes
  `rebounders`, any other `crashes`, which knows one size (L) and takes no
  view. What only `dips` can hold, an XL of „Gefallen“, its view and its
  depth, is lost with the kind; the item is not.

  Each dashboard it changes gets the next `lock_version`, so a save begun
  before the update is told that the layout changed, and a journal entry with
  the layout before and after, under the system job `dips_replace_crashes`.
  The entries written before stay as they are. Plain SQL over the columns of
  this version, no application code (docs/development/guide.md, "Upgrade
  migrations over legacy rows").
  """
  use Ecto.Migration

  @settings "COALESCE(NULLIF(item -> 'settings', 'null'::jsonb), '{}'::jsonb)"

  def up do
    rewrite(~w(crashes rebounders), """
    CASE item ->> 'kind'
      WHEN 'crashes' THEN
        item || '{"kind": "dips"}'::jsonb ||
          CASE WHEN prior.grid = 1 AND item ->> 'size' = 'L'
            THEN '{"size": "M"}'::jsonb ELSE '{}'::jsonb END
      WHEN 'rebounders' THEN
        item || jsonb_build_object(
          'kind', 'dips', 'settings', #{@settings} || '{"mode": "recovery"}'::jsonb)
      ELSE item
    END
    """)
  end

  def down do
    rewrite(~w(dips), """
    CASE
      WHEN item ->> 'kind' IS DISTINCT FROM 'dips' THEN item
      WHEN item #>> '{settings,mode}' = 'recovery' THEN
        item || jsonb_build_object(
          'kind', 'rebounders', 'settings', #{@settings} - 'mode' - 'depth')
      ELSE
        item || jsonb_build_object(
          'kind', 'crashes',
          'size', CASE WHEN prior.grid = 1 THEN 'M' ELSE 'L' END,
          'settings', #{@settings} - 'mode' - 'depth' - 'view_id')
    END
    """)
  end

  # Every dashboard whose layout holds an item of `kinds`, its items rewritten
  # in their order by the SQL expression `item`, and its journal entry.
  defp rewrite(kinds, item) do
    held = Enum.map_join(kinds, " OR ", &~s(layout @> '[{"kind": "#{&1}"}]'::jsonb))

    execute(
      "SELECT set_config('portfolixir.journal_actor', 'system_job:dips_replace_crashes', true)"
    )

    execute("""
    WITH prior AS (
      SELECT * FROM dashboards WHERE #{held} FOR UPDATE
    ),
    moved AS (
      UPDATE dashboards
         SET layout = rewritten.layout,
             lock_version = prior.lock_version + 1,
             updated_at = timezone('UTC', now())
        FROM prior,
             LATERAL (
               SELECT jsonb_agg(#{item} ORDER BY place) AS layout
                 FROM jsonb_array_elements(prior.layout) WITH ORDINALITY AS items (item, place)
             ) AS rewritten
       WHERE dashboards.id = prior.id
      RETURNING dashboards.*
    )
    INSERT INTO audit_journal
      (actor_type, actor_label, operation, resource_type, resource_id, before, after, inserted_at)
    SELECT 'system_job', 'dips_replace_crashes', 'update', 'dashboard', moved.id::text,
           #{snapshot("prior")}, #{snapshot("moved")}, timezone('UTC', now())
      FROM moved JOIN prior ON prior.id = moved.id
     ORDER BY moved.id
    """)

    execute("SELECT set_config('portfolixir.journal_actor', NULL, true)")
  end

  # The row as the journal stores one: every column, a time in ISO 8601.
  defp snapshot(row) do
    """
    to_jsonb(#{row}) || jsonb_build_object(
      'inserted_at', to_char(#{row}.inserted_at, 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'updated_at', to_char(#{row}.updated_at, 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'))
    """
  end
end
