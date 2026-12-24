defmodule Portfolixir.News.SchedulerProcessTest do
  # ADR-0056 §5, §12, B6 (Sprint 27, N3): the scheduler's own process: where it
  # runs, and what one tick does beside its fetches. What a run does with its
  # feeds is scheduler_test's. Not async: the process reads the database, so
  # the sandbox is shared, and one case sets the quote sync's configuration.
  use Portfolixir.DataCase, async: false

  import Ecto.Query
  import ExUnit.CaptureLog, only: [with_log: 1]
  import Portfolixir.Assertions, only: [wait_until: 1]

  import Portfolixir.NewsFixtures,
    only: [feed!: 1, rss: 1, security!: 0, serve: 1, story!: 2, watched!: 2]

  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.HeapCap
  alias Portfolixir.News.Item
  alias Portfolixir.News.Reads
  alias Portfolixir.News.Scheduler
  alias Portfolixir.News.Stories
  alias Portfolixir.Repo

  # A scheduler whose own tick is an hour away: the test sends each one and
  # waits for its run, so no run outlives the test's sandbox. Every feed
  # answers `releases`.
  defp scheduler!(opts \\ [], releases \\ []) do
    serve(fn conn -> Plug.Conn.send_resp(conn, 200, rss(releases)) end)

    scheduler =
      start_supervised!(
        {Scheduler, opts ++ [name: nil, enabled?: true, tick_ms: :timer.hours(1)]}
      )

    Req.Test.allow(Portfolixir.News.Fetcher, self(), scheduler)
    scheduler
  end

  defp tick(scheduler) do
    send(scheduler, :tick)
    wait_until(fn -> :sys.get_state(scheduler).running == nil end)
  end

  # User story:
  # As the operator,
  # I want the news scheduler to run exactly where the quote sync runs, and
  # an enabled feed to be its only opt-in,
  # so that there is no second switch to forget and a feed nobody registered
  # reaches no host (B6).
  #
  # Acceptance criteria:
  # - The supervision tree starts the scheduler with the quote sync's
  #   `enabled?` and nothing else: on in production, in development with
  #   PORTFOLIXIR_BACKGROUND_FETCH, off in tests and without a setting.
  # - An enabled scheduler ticks by itself; a disabled one never does.
  test "it is enabled exactly where the quote sync is" do
    settings = Application.get_env(:portfolixir, QuoteSync)
    on_exit(fn -> Application.put_env(:portfolixir, QuoteSync, settings) end)

    for {quotes, opts} <- [
          {[enabled?: true], [enabled?: true]},
          {[enabled?: false], [enabled?: false]},
          {[], [enabled?: false]}
        ] do
      Application.put_env(:portfolixir, QuoteSync, quotes)
      child = List.keyfind(Portfolixir.Application.children(), Scheduler, 0)
      assert {quotes, child} == {quotes, {Scheduler, opts}}
    end
  end

  test "an enabled scheduler ticks by itself, a disabled one never" do
    test_pid = self()
    opts = [tick_ms: 20, retention: fn _now -> send(test_pid, :ticked) end]

    scheduler!(opts)
    assert_receive :ticked, 5_000
    stop_supervised!(Scheduler)

    scheduler!([enabled?: false] ++ opts)
    refute_receive :ticked, 60
  end

  # User story (§12, B6, B7):
  # As the operator whose news layer must stay a staging area,
  # I want a tick to fetch what is due and, once a day, remove what has
  # expired, by itself,
  # so that nothing older than 90 days piles up and nobody has to start it.
  #
  # Acceptance criteria:
  # - A tick fetches the due feed, stores its release and removes the item
  #   first seen 91 days ago.
  # - The next tick of the same server day removes nothing.
  test "a tick stores what is new and removes what expired, once a server day" do
    security = security!()
    feed = feed!(%{class: "issuer", security_id: security.id})
    old = DateTime.add(DateTime.utc_now(), -91, :day)
    titles = fn -> Repo.all(from(i in Item, order_by: i.id, select: i.title)) end

    release = %{title: "Northwind ships", link: "https://newsroom.example.com/s/1"}
    scheduler = scheduler!([], [release])

    story!(security, feed: feed, title: "Expired before the first tick", at: old)
    tick(scheduler)
    assert titles.() == ["Northwind ships"]

    story!(security, feed: feed, title: "Expired before the second", at: old)
    tick(scheduler)
    assert titles.() == ["Northwind ships", "Expired before the second"]
  end

  # User story (N-14; F4):
  # As the operator,
  # I want a server day to count as retained only once a retention run
  # finished, a run that failed tried again after a bounded wait, and the
  # run held to the heap cap,
  # so that a failed run is neither forgotten until tomorrow nor repeated
  # at every tick, and cannot grow without limit.
  #
  # Acceptance criteria:
  # - A run that raises is logged; the next tick does not run it again before
  #   the wait is over (an hour by default), the first tick after it does.
  # - A run that finished is not run again that server day.
  # - The task that runs the retention carries the heap cap.
  test "a failed retention is run again only after its wait, a finished one not that day" do
    for {name, opts, runs_after_each_tick} <- [
          {"the wait of an hour", [], [1, 1, 1]},
          {"a wait that is over", [retention_retry_ms: 0], [1, 2, 2]}
        ] do
      runs = :counters.new(1, [])

      fails_once = fn _now ->
        :counters.add(runs, 1, 1)
        if :counters.get(runs, 1) == 1, do: raise("synthetic failure")
      end

      scheduler = scheduler!([retention: fails_once] ++ opts)

      {seen, log} =
        with_log(fn ->
          for _ <- 1..3 do
            tick(scheduler)
            :counters.get(runs, 1)
          end
        end)

      assert {name, seen} == {name, runs_after_each_tick}
      assert log =~ "news retention failed: synthetic failure"
      stop_supervised!(Scheduler)
    end
  end

  test "the retention runs under the heap cap" do
    test_pid = self()
    retention = fn _now -> send(test_pid, Process.info(self(), :max_heap_size)) end

    tick(scheduler!(retention: retention))

    assert_received {:max_heap_size, flag}
    assert flag.size == HeapCap.max_heap_words()
    assert flag.kill
  end

  # User story (N-15; B4, C3, F5):
  # As the operator whose agent reads the digest once a run,
  # I want an item whose story could not be written when it was fetched to
  # be filed by the scheduler's next tick, and to count as new from the
  # moment it is filed,
  # so that a stored issuer item is never left out of every read, and a
  # reader that confirmed in between still gets its story.
  #
  # Acceptance criteria:
  # - The next tick files the item into a story, though the feed's next
  #   answer brings nothing new; its first sight stays.
  # - It enters its scope when it is filed (`scope_at`): the digest and the
  #   list since a position confirmed before the tick hold its story.
  test "an item left without a story is filed by the next tick, new to who read on meanwhile" do
    security = watched!("Northwind Harbour Logistics AG", "Northwind Harbour")
    seen = DateTime.add(DateTime.utc_now(), -600, :second)
    title = "Northwind Harbour issues a warning"
    item = Repo.get!(Item, story!(security, title: title, at: seen).representative_item_id)
    :ok = Stories.detach(item)

    position = Reads.as_of()
    scheduler = scheduler!()
    assert new_since(position, security) == {[], []}
    tick(scheduler)

    assert %{first_seen_at: ^seen, cluster_id: story} = Repo.reload!(item)
    assert new_since(position, security) == {[{security.id, 1}], [{story, title}]}
  end

  # The digest's rows and the security's stories that are new since `position`.
  defp new_since(position, security) do
    {:ok, page} = Reads.list({:security, security.id}, since: position, limit: 20)
    digest = Reads.digest([security.id], position, false, 10)
    {Enum.map(digest.rows, &{&1.id, &1.count}), Enum.map(page.rows, &{&1.id, &1.title})}
  end
end
