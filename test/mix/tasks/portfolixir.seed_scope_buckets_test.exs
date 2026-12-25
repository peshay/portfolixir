defmodule Mix.Tasks.Portfolixir.SeedScopeBucketsTest do
  @moduledoc """
  Pins the on-demand seed task for restore-after-migrate installs (fix round,
  ADR-0024). The task calls `Portfolixir.Buckets.seed_scope_buckets_at_head/1`,
  the head seed through the context's journaled writers, which
  `Portfolixir.Buckets.PortfolioSeedTest` pins; the migration runs its own
  frozen seed instead (#1042). Here we assert the operator-facing behavior —
  the printed summary, that it is the head seed that ran, and the idempotent
  re-run.

  `Mix.shell/1` is global, so this case must not run async.
  """
  use Portfolixir.DataCase, async: false

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.WorldFixtures, only: [base_world: 1]

  alias Portfolixir.Buckets

  setup do
    previous_shell = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous_shell) end)
    :ok
  end

  # User story (fix round, restore-after-migrate installs):
  # As a local portfolio maintainer who migrated an empty database and restored
  # my data afterwards,
  # I want `mix portfolixir.seed_scope_buckets` to create the missing
  # bucket/view pairs and tell me exactly what it did,
  # so that I can verify the catch-up migration without reading the database.
  #
  # Acceptance criteria:
  # - The task seeds what the migration seeds, through the head seed, and
  #   prints the summary counters (buckets/views created, accounts tagged,
  #   skipped).
  # - The journal carries the set each account had before, which the head seed
  #   writes and the migration's frozen seed does not.
  # - A second run is a no-op and reports all zeros.
  test "seeds the missing bucket/view pairs and prints the summary" do
    base_world(name: "Restored", cash_name: "R Cash", depot_name: "R Depot")
    mark = journal_mark()

    # Rerun the task exactly as the CLI would; the `app.start` requirement is
    # a no-op here because the app is already running inside the test sandbox.
    Mix.Task.rerun("portfolixir.seed_scope_buckets")

    assert_received {:mix_shell, :info, [summary]}
    assert summary =~ "Portfolio scope seed complete"
    assert summary =~ "buckets created:        1"
    assert summary =~ "views created:          1"
    assert summary =~ "accounts tagged:        2"
    assert summary =~ "skipped (other scope):  0"

    assert %{migrated?: true, buckets: [%{name: "Restored"}], views: [%{name: "Restored"}]} =
             Buckets.migration_summary()

    assert for(
             entry <- entries_since(mark),
             do: {entry.resource_type, entry.before["bucket_ids"]}
           ) ==
             [
               {"bucket", nil},
               {"depot_bucket_assignment", []},
               {"cash_account_bucket_assignment", []}
             ]

    # Idempotency: the second run changes nothing and says so.
    Mix.Task.rerun("portfolixir.seed_scope_buckets")

    assert_received {:mix_shell, :info, [rerun_summary]}
    assert rerun_summary =~ "buckets created:        0"
    assert rerun_summary =~ "views created:          0"
    assert rerun_summary =~ "accounts tagged:        0"

    assert length(Buckets.migration_summary().buckets) == 1
  end
end
