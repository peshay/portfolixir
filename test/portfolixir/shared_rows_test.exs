defmodule Portfolixir.SharedRowsTest do
  # The rows and locks that async tests share, each with its group
  # (test/support/README.md).
  #
  # async: false -- the test writes all of them, and a module has one group.
  use Portfolixir.DataCase, async: false

  import Portfolixir.CycleFixtures, only: [chain_state!: 2]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.News
  alias Portfolixir.Periods
  alias Portfolixir.Settings
  alias Portfolixir.SharedRows

  @owner Actor.owner_ui()

  # User story:
  # As the author of an async test, human or agent,
  # I want a test that writes what the tests of a group share to fail outside
  # that group, and to name the group,
  # so that no test waits for another one's row until that one has ended.
  #
  # Acceptance criteria:
  # - Each write below holds what the table in test/support/README.md names, and
  #   nothing of another group.
  # - A dashboard the fixture stores holds none.
  # - A test in the row's group is let through; one in another group or in none
  #   is refused with its module, the row and the group.
  test "a test that holds a shared row outside the row's group is refused, the group named" do
    dashboard!("Alpha", [])
    assert SharedRows.held() == []

    period = %{"name" => "Umbau", "from" => "2026-01-01", "to" => "2026-02-01"}

    for {group, row, write} <- [
          {:builtin_classifications, "the built-in classification trees",
           &Classifications.ensure_builtins/0},
          {:chain_reads, "the state of Bitcoin's chain reads",
           fn -> chain_state!(:bitcoin, source_host: "example.test") end},
          {:crash_benchmark, "the crash benchmark",
           fn -> Settings.set_crash_benchmark(@owner, nil) end},
          {:dashboards, "the count of the dashboards",
           fn -> Dashboards.create_dashboard(@owner, %{"name" => "Beta"}) end},
          {:dashboards, "the count of the stored periods",
           fn -> Periods.create_saved(@owner, period) end},
          {:dashboards, "the default view", fn -> Settings.set_default_view(@owner, nil) end},
          {:dashboards, "the dismissed migration notice", &Settings.dismiss_migration_notice/0},
          {:dashboards, "the quick choice of periods",
           fn -> Periods.put_quick_choice(@owner, ["1y"]) end},
          {:dashboards, "the starters", fn -> Starters.seed(@owner) end},
          {:digest_consumers, "the count of the news digest's consumers",
           fn ->
             key = String.duplicate("k", 32)
             News.digest_consumer("shared-rows-run", nil, DateTime.utc_now(), key)
           end}
        ] do
      # Undone each time, so that the next write holds its own alone.
      {:error, held} =
        Repo.transaction(fn ->
          write.()
          Repo.rollback(SharedRows.held())
        end)

      assert {group, row} in held, "#{row}: #{inspect(held)}"
      assert {row, Enum.uniq(Keyword.keys(held))} == {row, [group]}

      test = %{module: __MODULE__, test_group: group}
      assert SharedRows.refusal([{group, row}], test) == nil

      for other <- [nil, :another] do
        refused = SharedRows.refusal([{group, row}], %{test | test_group: other})

        for part <- [inspect(__MODULE__), row, "group: #{inspect(group)}"],
            do: assert(refused =~ part)
      end
    end
  end

  # User story:
  # As the author of an async test that ends on a refused statement,
  # I want the check to ask nothing where the connection answers nothing,
  # so that I read my test's own failure and not the check's.
  #
  # Acceptance criterion:
  # - After a statement the database refused, inside its transaction, the
  #   check finds nothing held and raises nothing.
  test "a connection that answers no query holds nothing" do
    {:error, held} =
      Repo.transaction(fn ->
        Settings.set_default_view(@owner, nil)
        {:error, _refused} = Repo.query("SELECT no_such_column")
        Repo.rollback(SharedRows.held())
      end)

    assert held == []
  end
end
