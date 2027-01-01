defmodule Portfolixir.Repo.Migrations.MoveSummaryLineToKeyFigures do
  @moduledoc """
  Sprint 46 W2 (ADR-0062's third amendment of 2027-01-01, point 8): the line
  of key figures becomes a form of the key figures. Every stored item of the
  kind `summary_line` („Kennzahlen-Zeile“) becomes `wealth_key_figures`
  („Kennzahlen“) with `settings.form` `line`, at its place, in its size, which
  both take, and with its view and its period. No item is added, dropped or
  moved, and a layout without a line is not touched, so a second run changes
  nothing.

  **Back again:** an item of `wealth_key_figures` whose form is `line` becomes
  `summary_line`; one whose form is `full` stays and loses the setting, which
  the release before would refuse at the next save.

  Each dashboard it changes gets the next `lock_version`, so a save begun
  before the update is told that the layout changed, and a journal entry with
  the layout before and after, under the system job
  `key_figures_replace_summary_line`. The entries written before stay as they
  are. Plain SQL over the columns of this version, no application code
  (docs/development/guide.md, "Upgrade migrations over legacy rows").
  """
  use Ecto.Migration

  @settings "COALESCE(NULLIF(item -> 'settings', 'null'::jsonb), '{}'::jsonb)"

  def up do
    rewrite([~s([{"kind": "summary_line"}])], """
    CASE item ->> 'kind'
      WHEN 'summary_line' THEN
        item || jsonb_build_object(
          'kind', 'wealth_key_figures', 'settings', #{@settings} || '{"form": "line"}'::jsonb)
      ELSE item
    END
    """)
  end

  def down do
    rewrite(
      for(
        form <- ~w(line full),
        do: ~s([{"kind": "wealth_key_figures", "settings": {"form": "#{form}"}}])
      ),
      """
      CASE
        WHEN item ->> 'kind' IS DISTINCT FROM 'wealth_key_figures' THEN item
        WHEN item #>> '{settings,form}' = 'line' THEN
          item || jsonb_build_object('kind', 'summary_line', 'settings', #{@settings} - 'form')
        WHEN item #>> '{settings,form}' = 'full' THEN
          item || jsonb_build_object('settings', #{@settings} - 'form')
        ELSE item
      END
      """
    )
  end

  # Every dashboard whose layout holds one of `held`, its items rewritten in
  # their order by the SQL expression `item`, and its journal entry.
  defp rewrite(held, item) do
    held = Enum.map_join(held, " OR ", &"layout @> '#{&1}'::jsonb")

    execute(
      "SELECT set_config('portfolixir.journal_actor', 'system_job:key_figures_replace_summary_line', true)"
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
    SELECT 'system_job', 'key_figures_replace_summary_line', 'update', 'dashboard',
           moved.id::text, #{snapshot("prior")}, #{snapshot("moved")}, timezone('UTC', now())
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
