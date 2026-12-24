defmodule Portfolixir.News.MatcherLockTest do
  # ADR-0056 §2 (Sprint 27 closing act, ORD5): the matcher compiles the
  # universe after it has locked the items, under the advisory lock the
  # re-match shares, so an alias change's re-match is never overwritten by
  # a match against the aliases before it. The other writer runs at the
  # exact point through `Portfolixir.Interleave`; the turns of two real
  # connections are `test/portfolixir/lock_race/news_matcher_order_test.exs`
  # and `news_retier_order_test.exs`. Synthetic names only.
  use Portfolixir.DataCase, async: true

  import Portfolixir.NewsFixtures, only: [feed!: 1, stored_item!: 2, watched!: 2]

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Interleave
  alias Portfolixir.News

  @matcher_lock 727_227_006

  # User story (ADR-0056 §2):
  # As the operator who adds an alias that makes a headline ambiguous,
  # I want the ingest's match that was already running not to write an
  # assignment read from the aliases before my change over my re-match,
  # so that the item reads ambiguous, as the aliases now say.
  #
  # Acceptance criteria:
  # - An alias change committed after the matcher has read the universe
  #   and before it writes leaves the item `ambiguous` with both candidates.
  test "an alias change between the matcher's lock and its write is not overwritten" do
    northwind = watched!("Northwind Harbour AG", "Northwind Harbour")
    harbourline = watched!("Harbourline AG", "Harbourline")

    item =
      stored_item!(feed!(%{class: "aggregator"}), %{
        title: "Northwind Harbour reports third quarter 2026 results",
        domain: "press.example.com"
      })

    # #1457 (Sprint 30, K2): the matcher holds the securities it matches
    # before it locks the items, off a first, unlocked read of the items and
    # the universe, and runs each attempt in a savepoint, which it rolls
    # back to when the universe compiled under the items' locks names a
    # security it does not hold. An alias change interleaved here, on the
    # matcher's own connection, inside that savepoint would be rolled back
    # with it, which a commit on another connection never is; so it runs
    # right after the first read of the universe, the earliest point the
    # change can miss: the first step holds only Northwind, and the match
    # under the items' locks, which reads the change, runs again holding
    # Harbourline too.
    first_universe_read? = fn metadata ->
      metadata[:source] == "securities" and not (to_string(metadata[:query]) =~ "FOR ")
    end

    {{:ok, _counts}, {:ok, _}} =
      Interleave.run(
        first_universe_read?,
        fn ->
          Catalog.update_security(Actor.owner_ui(), harbourline, %{
            news_aliases: [%{token: "Northwind Harbour", context: [], case: "insensitive"}]
          })
        end,
        fn -> News.assign_aggregator_items([item.id]) end
      )

    stored = Repo.reload!(item)
    assert stored.assignment == :ambiguous
    assert stored.candidates == Enum.sort([northwind.id, harbourline.id])
  end

  # The keys of the matcher's lock while a transaction holds it, as {first,
  # second}: an advisory lock of the two-key form reads classid and objid.
  defp lock_keys do
    Repo.transaction(fn ->
      :ok = News.lock_matcher()

      %{rows: rows} =
        Repo.query!(
          """
          SELECT classid::bigint, objid::bigint, objsubid
            FROM pg_locks
           WHERE locktype = 'advisory' AND pid = pg_backend_pid() AND granted
             AND ((objsubid = 2 AND classid::bigint = $1) OR (objsubid = 1 AND objid::bigint = $1))
          """,
          [@matcher_lock]
        )

      Enum.map(rows, fn
        [first, second, 2] -> {first, second}
        [_high, low, 1] -> {low, :single}
      end)
    end)
  end

  # User story:
  # As the maintainer running the suite,
  # I want a sandboxed test's matcher lock to be its own,
  # so that an async test's fetch never waits for another test to end.
  #
  # Acceptance criteria:
  # - In the sandbox, which never commits, the lock's second key is the
  #   backend of the test's own connection (`Portfolixir.DataCase`), so no
  #   other test's lock is the same one.
  # - Outside it, as the app runs, the second key is 0: one lock for the
  #   whole database.
  test "the lock is the test's own in the sandbox and the database's one outside it" do
    %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
    assert lock_keys() == {:ok, [{@matcher_lock, backend}]}

    outside = Task.async(fn -> Sandbox.unboxed_run(Repo, &lock_keys/0) end)
    assert Task.await(outside) == {:ok, [{@matcher_lock, 0}]}
  end
end
