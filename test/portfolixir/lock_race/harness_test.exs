defmodule Portfolixir.LockRace.HarnessTest do
  # The lock-order harness's own failure paths (Sprint 17, Lane G-2, #996),
  # run for real in CI: two writers locking two rows of a table of the
  # scratch database in opposite orders make the race fail on the 40P01 the
  # database answers -- the in-CI form of the mutation evidence the Sprint 16
  # races were verified with -- and every other way a race can go wrong
  # fails it by name.
  #
  # async: false -- the races share a scratch database.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Portfolixir.LockRace
  alias Portfolixir.Repo
  alias Portfolixir.ScratchDatabase

  @moduletag :lock_race

  setup_all do
    db = LockRace.database!()
    ScratchDatabase.query!(db, "CREATE TABLE lock_race_rows (id integer PRIMARY KEY)")
    ScratchDatabase.query!(db, "INSERT INTO lock_race_rows SELECT generate_series(1, 20)")
    %{db: db}
  end

  # One transaction locking `ids` FOR UPDATE, in that order.
  defp lock_rows(ids) do
    fn ->
      Repo.transaction(fn ->
        for id <- ids do
          Repo.query!("SELECT id FROM lock_race_rows WHERE id = $1 FOR UPDATE", [id])
        end

        ids
      end)
    end
  end

  defp never_ends, do: fn -> receive(do: (:never -> :ok)) end

  # User story:
  # As the maintainer relying on a lock-order case to stop two writers that
  # could deadlock,
  # I want the harness to fail the case when the database aborts a writer
  # with a deadlock, and when the race could not have tested a lock order,
  # so that a green race means the two writers really queued.
  #
  # Acceptance criteria:
  # - Two writers locking two rows in opposite orders fail the race naming
  #   the 40P01 and the query it aborted, after the row of the case when it
  #   gives one; in one order they both finish.
  # - A second writer that never waits on the first, a writer that raises, a
  #   first writer that ends before its pause point and a step not reached in
  #   time each fail the race with a message of its own, and every writer the
  #   race left paused or waiting is killed with its transaction.
  # - A writer that cannot get a connection fails it by name too.
  test "two writers locking two rows in opposite orders fail on the deadlock", %{db: db} do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        LockRace.race!(db, {lock_rows([1, 2]), &LockRace.lock?/1}, lock_rows([2, 1]),
          row: "opposite orders"
        )
      end

    # The database aborts whichever writer's deadlock check finds the cycle:
    # the second, which waited first, unless a loaded machine delays it.
    assert error.message =~
             ~r/^opposite orders: a deadlock \(40P01\): the database aborted the (first|second) writer at/

    assert error.message =~ "FROM lock_race_rows WHERE id = $1 FOR UPDATE"

    assert {{:ok, [3, 4]}, {:ok, [3, 4]}} =
             LockRace.race!(db, {lock_rows([3, 4]), &LockRace.lock?/1}, lock_rows([3, 4]))
  end

  # Only the rows that must run into the step limit shorten it. The second of
  # them also has to pause its first writer within it, so its limit is longer.
  test "a race that tested no lock order fails naming why", %{db: db} do
    raising = fn ->
      lock_rows([7]).()
      raise "synthetic writer failure"
    end

    rows = [
      {"the second never waits", lock_rows([5]), lock_rows([6]), [],
       ~r/so the race tested\s+no lock order/},
      {"a writer raises", raising, lock_rows([7]), [],
       ~r/the first writer raised:\s+\*\* \(RuntimeError\) synthetic writer failure/},
      {"the first ends before its pause", fn -> :no_lock end, lock_rows([8]), [],
       ~r/the first writer ended before it reached its pause point:\s+returned :no_lock/},
      {"the first does not pause in time", never_ends(), lock_rows([9]), [timeout: 250],
       ~r/the first writer did not reach its pause point within 250 ms/},
      {"the second neither waits nor ends", lock_rows([10]), never_ends(), [timeout: 500],
       ~r/the second writer neither waited on the first nor ended within 500 ms/}
    ]

    failures =
      for {row, first, second, opts, _message} <- rows, into: %{} do
        error =
          assert_raise ExUnit.AssertionError, fn ->
            LockRace.race!(db, {first, &LockRace.lock?/1}, second, [row: row] ++ opts)
          end

        {row, error.message}
      end

    for {row, _first, _second, _opts, message} <- rows,
        do: assert(failures[row] =~ message, failures[row])

    # The writers those races left paused or waiting were killed with their
    # transactions: every row they locked is free again.
    all = Enum.to_list(5..10)

    assert {{:ok, ^all}, {:ok, ^all}} =
             LockRace.race!(db, {lock_rows(all), &LockRace.lock?/1}, lock_rows(all))
  end

  # User story (#922 closing act):
  # As the maintainer pinning a lock a writer no longer takes,
  # I want a race in which the second writer must pass the held first one,
  # so that a lock that comes back fails the case by name.
  #
  # Acceptance criteria:
  # - With `second: :passes`, a second writer that ends while the first is
  #   held passes the race, and the first then resumes and ends.
  # - One the database reports blocked by the first fails the race.
  test "a second writer that is to pass the first passes it or fails the race", %{db: db} do
    assert {{:ok, [12]}, {:ok, [13]}} =
             LockRace.race!(db, {lock_rows([12]), &LockRace.lock?/1}, lock_rows([13]),
               second: :passes
             )

    assert_raise ExUnit.AssertionError,
                 ~r/the second writer waited on the first, which it was to pass/,
                 fn ->
                   LockRace.race!(db, {lock_rows([14]), &LockRace.lock?/1}, lock_rows([14]),
                     second: :passes
                   )
                 end
  end

  test "a writer that cannot get a connection fails the race", %{db: db} do
    gone = %{db | repo: spawn(fn -> :ok end)}

    # The writer logs its crash report before it exits (#1046), so the report
    # is in this capture by the time the race has seen the exit.
    log =
      capture_log(fn ->
        assert_raise ExUnit.AssertionError,
                     ~r/the first writer exited before it got a connection/,
                     fn ->
                       LockRace.race!(gone, {lock_rows([11]), &LockRace.lock?/1}, lock_rows([11]))
                     end
      end)

    assert log =~ "the first writer raised:"
  end

  test "the pause predicates pass over a query event that carries no text" do
    assert LockRace.lock?(%{query: "SELECT id FROM t WHERE id = $1 FOR NO KEY UPDATE"})
    assert LockRace.lock?(%{query: "SELECT pg_advisory_xact_lock($1)"})
    refute LockRace.lock?(%{query: "SELECT id FROM t"})
    refute LockRace.lock?(%{})

    insert? = LockRace.query?(~s(INSERT INTO "transactions"))
    assert insert?.(%{query: ~s|INSERT INTO "transactions" ("id") VALUES ($1)|})
    refute insert?.(%{query: nil})

    held = ~s|SELECT s0."id" FROM "securities" AS s0 WHERE (s0."id" = $1) |
    assert LockRace.locks?("securities").(%{query: held <> "FOR UPDATE"})
    refute LockRace.locks?("securities").(%{query: held <> "FOR KEY SHARE"})
    assert LockRace.locks?("securities", "FOR KEY SHARE").(%{query: held <> "FOR KEY SHARE"})
    refute LockRace.locks?("news_feeds").(%{query: held <> "FOR UPDATE"})
    refute LockRace.locks?("securities").(%{})
  end
end
