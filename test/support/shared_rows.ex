defmodule Portfolixir.SharedRows do
  @moduledoc """
  The rows and locks of which the database has one for every test, each with
  the `group:` of the async modules that write it: the second table of
  test/support/README.md.

  A sandboxed test holds what it writes until it ends, and another one that
  writes the same waits for it that long. ExUnit runs the modules of a group
  one after another, so inside a group nobody waits. `Portfolixir.DataCase`
  calls `check!/2` at the end of every async test: it reads what the test's
  connection holds, not what its source calls.
  """

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Repo

  @groups Map.new(
            ~w(builtin_classifications chain_reads crash_benchmark dashboards digest_consumers)a,
            &{Atom.to_string(&1), &1}
          )

  @held """
  WITH advisory (grp, held, key) AS (VALUES
    ('crash_benchmark', 'the crash benchmark',
     hashtextextended('setting|crash_benchmark_security_id', 0)),
    ('dashboards', 'the count of the dashboards', hashtextextended('dashboards|count', 0)),
    ('dashboards', 'the count of the stored periods', hashtextextended('periods|count', 0)),
    ('dashboards', 'the default view', hashtextextended('setting|default_view_id', 0)),
    ('dashboards', 'the quick choice of periods',
     hashtextextended('setting|period_quick_choice', 0)),
    ('dashboards', 'the starters', hashtextextended('dashboards|starters', 0)),
    ('digest_consumers', 'the count of the news digest''s consumers', 727228003))
  SELECT grp, held FROM advisory
  JOIN pg_locks ON locktype = 'advisory' AND pid = pg_backend_pid()
    AND (classid::bigint << 32) | objid::bigint = key
  UNION ALL SELECT 'builtin_classifications', 'the built-in classification trees'
  WHERE EXISTS (SELECT FROM classifications WHERE key IN ('asset_class', 'currency'))
  UNION ALL SELECT 'chain_reads', 'the state of Bitcoin''s chain reads'
  WHERE EXISTS (SELECT FROM chain_reads WHERE chain = 'bitcoin')
  UNION ALL SELECT 'dashboards', 'the dismissed migration notice'
  WHERE EXISTS (SELECT FROM settings WHERE key = 'portfolio_migration_notice_dismissed')
  """

  @doc """
  What of the table the calling process's connection holds: `{group, row}`
  each, none where the connection is gone or another process still uses it.
  """
  @spec held() :: [{atom(), String.t()}]
  def held do
    case Repo.query(@held, [], log: false, queue: false) do
      {:ok, %{rows: rows}} -> for [group, row] <- rows, do: {Map.fetch!(@groups, group), row}
      {:error, _gone_or_busy} -> []
    end
  catch
    # A process of the test was stopped in the middle of a query, and its
    # connection with it.
    :exit, _gone -> []
  end

  @doc """
  Fails the async test of `tags` when the connection of its sandbox `owner`
  holds a row or a lock of another group than its module's.
  """
  @spec check!(pid(), map()) :: :ok
  def check!(owner, %{async: true} = tags) do
    if Process.alive?(owner) do
      Sandbox.allow(Repo, owner, self())
      refused = refusal(held(), tags)
      if refused, do: raise(refused)
    end

    :ok
  end

  def check!(_owner, _tags), do: :ok

  @doc "The words that refuse a test of `tags` that holds `held`; `nil` where it may."
  @spec refusal([{atom(), String.t()}], map()) :: String.t() | nil
  def refusal(held, %{module: module} = tags) do
    outside = Enum.reject(held, fn {group, _row} -> group == tags[:test_group] end)

    unless outside == [] do
      "#{inspect(module)} is async and holds what other async tests write too, until its " <>
        "test ends:\n" <>
        Enum.map_join(outside, fn {group, row} -> "  #{row}: group: #{inspect(group)}\n" end) <>
        "Give the test a row of its own, or its module that group (test/support/README.md)."
    end
  end
end
