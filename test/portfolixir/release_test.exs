defmodule Portfolixir.ReleaseTest do
  # Issue #760 (ADR-0045 §2): the production image carries no Mix, so the two
  # operator commands the docs name run through `Portfolixir.Release`.
  use Portfolixir.DataCase, async: false

  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 2, create_security!: 0]

  alias Portfolixir.Derived.Memo
  alias Portfolixir.Derived.Value
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Release

  # User story:
  # As an operator upgrading the production image,
  # I want the entrypoint to run every pending migration before the app starts,
  # so that a release never serves a schema it was not built for.
  #
  # Acceptance criteria:
  # - migrate/0 runs to :ok on a migrated database (nothing pending is a no-op).
  #   Pending ones run through the same call in `Portfolixir.SeededUpgrade`.
  test "migrate/0 answers :ok on a database that is already migrated" do
    assert Release.migrate() == :ok
  end

  # User story (#760; security review 2026-10-12, K05):
  # As an operator running the derived-value rebuild beside a running
  # instance (`docker compose exec app bin/portfolixir eval ...`),
  # I want the rebuild without Mix, and without the application's web
  # listener, its schedulers' boot work or its boot steps,
  # so that the emergency procedure ADR-0039 §6 names is one command there
  # too, works while the instance holds its port, and does nothing but the
  # rebuild.
  #
  # Acceptance criteria:
  # - The stored values are dropped and stored anew, and the report the Mix
  #   task prints counts them.
  # - With the endpoint configured to serve and every scheduler on, the
  #   configuration it started under has the endpoint's server off, the quote
  #   and FX syncs, the warm-up and logo discovery off, and the boot seed, the
  #   starter dashboards (Sprint 32 S3) and logo reconciliation off. (The
  #   derived refresher has no boot work: it acts only on a write's notice.)
  @schedulers [
    Portfolixir.Catalog.QuoteSync,
    Portfolixir.Fx.RateSync,
    Portfolixir.Portfolios.Performance.Warmup
  ]
  @boot_switches [
    :enable_logo_discovery,
    :seed_builtins_on_boot,
    :seed_starters_on_boot,
    :reconcile_logos_on_boot
  ]

  test "rebuild_derived/0 stores the values anew, without listener, schedulers or boot steps" do
    DerivedConfig.enable!(lifetimes: [performance_analysis: :durable])
    Memo.reset()

    world = base_world()
    buy!(world, create_security!())
    Performance.analysis(world.portfolio.id)
    assert [_ | _] = stored = stored_ids()

    # Set once the world stands: a new security would look for its logo.
    restore_after_test([PortfolixirWeb.Endpoint | @schedulers ++ @boot_switches])
    merge_env(PortfolixirWeb.Endpoint, server: true)
    for key <- @schedulers, do: merge_env(key, enabled?: true)
    for key <- @boot_switches, do: Application.put_env(:portfolixir, key, true)

    assert {:ok, %{dropped: dropped, runtime_ms: runtime_ms}} = Release.rebuild_derived()
    assert dropped == length(stored)
    assert is_integer(runtime_ms) and runtime_ms >= 0

    assert [_ | _] = rebuilt = stored_ids()
    assert rebuilt -- stored == rebuilt, "a value from before the rebuild is left"

    refute Phoenix.Endpoint.Supervisor.server?(:portfolixir, PortfolixirWeb.Endpoint)

    for key <- @schedulers do
      assert Application.get_env(:portfolixir, key)[:enabled?] == false, inspect(key)
    end

    for key <- @boot_switches do
      assert Application.get_env(:portfolixir, key) == false, inspect(key)
    end
  end

  defp stored_ids, do: Repo.all(from(value in Value, select: value.id))

  defp merge_env(key, opts) do
    merged = :portfolixir |> Application.get_env(key, []) |> Keyword.merge(opts)
    Application.put_env(:portfolixir, key, merged)
  end

  defp restore_after_test(keys) do
    previous = Map.new(keys, &{&1, Application.fetch_env(:portfolixir, &1)})

    on_exit(fn ->
      for {key, value} <- previous do
        case value do
          {:ok, value} -> Application.put_env(:portfolixir, key, value)
          :error -> Application.delete_env(:portfolixir, key)
        end
      end
    end)
  end
end
