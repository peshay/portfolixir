defmodule Portfolixir.Auth.ThrottleTest do
  # Issue #771 (and ADR-0045 §1): failed credential checks are counted per
  # source and locked out with an exponential back-off, without a dependency.
  #
  # async: false -- a case fills the one table that every credential check of
  # the suite writes to: beside it, another test's success would take a row out
  # of the full table, and another test's failure would not be recorded in it.
  use ExUnit.Case, async: false

  alias Portfolixir.Auth.Throttle

  defp key(label), do: "#{label}-#{System.unique_integer([:positive])}"

  # User story:
  # As the operator,
  # I want repeated wrong tokens or passwords from one source locked out for a growing interval,
  # so that online guessing is bounded by the back-off, not by network speed.
  #
  # Acceptance criteria:
  # - Below ten failures the source is allowed.
  # - At the tenth the source is locked for two seconds; each further failure
  #   doubles the lock, up to five minutes.
  # - The lock expires by itself; a success clears the count.
  test "locks at the threshold, for twice as long per further failure, up to the longest lock" do
    source = key("lock")
    now = 1_000

    for _ <- 1..9 do
      Throttle.failure(:api, source, now: now)
      assert Throttle.check(:api, source, now: now) == :ok
    end

    locks =
      for _ <- 1..10 do
        Throttle.failure(:api, source, now: now)
        assert {:locked, seconds} = Throttle.check(:api, source, now: now)
        assert Throttle.check(:api, source, now: now + seconds) == :ok
        seconds
      end

    assert locks == [2, 4, 8, 16, 32, 64, 128, 256, 300, 300]

    assert {hd(locks), List.last(locks)} ==
             {Throttle.base_lock_seconds(), Throttle.max_lock_seconds()}
  end

  test "a success clears the count and scopes are independent" do
    source = key("reset")

    Enum.each(1..Throttle.max_failures(), fn _ -> Throttle.failure(:api, source, now: 5) end)
    assert {:locked, _} = Throttle.check(:api, source, now: 5)
    assert Throttle.check(:ui, source, now: 5) == :ok

    Throttle.success(:api, source)
    assert Throttle.check(:api, source, now: 5) == :ok
  end

  # User story:
  # As the operator,
  # I want the throttle table to forget sources that have been quiet for well
  # past the longest lock, and nothing else,
  # so that memory stays bounded without handing a slow guesser fresh attempts.
  #
  # Acceptance criteria:
  # - A source whose last failure is older than the retention is dropped by the sweep.
  # - A source that failed recently keeps its count, locked or not.
  test "the sweep forgets only sources quiet for longer than the retention" do
    stale = key("stale")
    recent = key("recent")
    now = System.os_time(:second)

    Enum.each(1..Throttle.max_failures(), fn _ ->
      Throttle.failure(:api, stale, now: now - Throttle.retention_seconds() - 60)
    end)

    Enum.each(1..(Throttle.max_failures() - 1), fn _ ->
      Throttle.failure(:api, recent, now: now)
    end)

    send(Process.whereis(Throttle), :sweep)
    :sys.get_state(Throttle)

    assert :ets.lookup(Throttle, {:api, stale}) == []
    assert [{_, count, 0, _}] = :ets.lookup(Throttle, {:api, recent})
    assert count == Throttle.max_failures() - 1

    Throttle.failure(:api, recent, now: now)
    assert {:locked, _} = Throttle.check(:api, recent, now: now)
  end

  # User story (E25 S1, F04):
  # As the operator,
  # I want a locked-out source to stay escalated after its lock runs out and
  # the table is swept,
  # so that waiting for the sweep does not hand a guesser a fresh set of attempts.
  #
  # Acceptance criteria:
  # - The retention, an hour, is well past the longest lock.
  # - A source escalated to a long lock, quiet for longer than the longest lock
  #   but inside the retention, keeps its count through a sweep: its next
  #   failure locks it again at once, for the longest lock.
  test "escalation survives a sweep" do
    assert Throttle.retention_seconds() == 3_600

    source = key("escalated")
    now = System.os_time(:second)
    earlier = now - 2 * Throttle.max_lock_seconds()

    Enum.each(1..(Throttle.max_failures() + 10), fn _ ->
      Throttle.failure(:api, source, now: earlier)
    end)

    assert Throttle.check(:api, source, now: now) == :ok

    send(Process.whereis(Throttle), :sweep)
    :sys.get_state(Throttle)

    Throttle.failure(:api, source, now: now)
    assert {:locked, seconds} = Throttle.check(:api, source, now: now)
    assert seconds == Throttle.max_lock_seconds()
  end

  # User story (E25 S1, F04):
  # As an operator with a UI password,
  # I want failed logins counted across all sources as well as per source,
  # so that spreading guesses over many addresses does not multiply them.
  #
  # Acceptance criteria:
  # - The UI scope has a rolling ceiling, 100 failures an hour; the API scope
  #   has none.
  # - Failures spread over rotating sources, each below its own threshold,
  #   trip the scope-wide ceiling: every source is then told to wait,
  #   including one that never failed.
  # - The lock lasts until enough failures have aged out of the rolling window,
  #   and not longer than the window.
  test "failures spread over rotating sources trip the scope-wide ceiling" do
    assert {100 = ceiling, 3_600 = window} = Throttle.scope_ceiling(:ui)
    assert Throttle.scope_ceiling(:api) == nil

    # A fixed clock long past, so no test on the real clock shares the window.
    now = 1_000 * window

    Enum.each(1..(ceiling - 1), fn i ->
      Throttle.failure(:ui, key("rotating-#{i}"), now: now)
    end)

    assert Throttle.check(:ui, key("bystander"), now: now) == :ok

    Throttle.failure(:ui, key("rotating-last"), now: now + 30)

    assert {:locked, seconds} = Throttle.check(:ui, key("bystander"), now: now + 30)
    assert seconds > 0 and seconds <= window
    assert {:locked, _} = Throttle.check(:ui, key("bystander"), now: now + window - 60)
    assert Throttle.check(:ui, key("bystander"), now: now + window + 60) == :ok

    # The API scope is not affected by the UI's ceiling.
    assert Throttle.check(:api, key("bystander"), now: now + 30) == :ok
  end

  # User story (security review 2026-10-12, H03):
  # As the operator,
  # I want the API scope to stop taking first failures from sources it does
  # not remember once a rolling ceiling is reached,
  # so that failures spread over many prefixes cannot grow the table without
  # bound or hand an unrecorded source unlimited attempts.
  #
  # Acceptance criteria:
  # - The API scope has a first-failure ceiling, 1,000 sources an hour, a
  #   fiftieth of the table's rows; the UI scope, whose failures the scope-wide
  #   ceiling already bounds, has none.
  # - Past it, a source the scope does not remember is told to wait and its
  #   failure is not recorded, so the scope holds no more sources than the
  #   ceiling; a source it remembers keeps its own count.
  # - The ceiling lasts no longer than its window.
  test "past the first-failure ceiling an unknown source waits and is not recorded" do
    assert {1_000 = ceiling, 3_600 = window} = Throttle.new_source_ceiling(:api)
    assert Throttle.new_source_ceiling(:ui) == nil
    assert Throttle.max_rows() == 50_000

    # A fixed clock long past, so no test on the real clock shares the window.
    now = 2_000 * window
    known = key("known")
    Throttle.failure(:api, known, now: now)

    flood = key("flood")
    fail = fn i -> Throttle.failure(:api, "#{flood}-#{i}", now: now) end
    Enum.each(2..ceiling, fail)

    stranger = key("stranger")
    assert {:locked, seconds} = Throttle.check(:api, stranger, now: now + 30)
    assert seconds > 0 and seconds <= window
    Throttle.failure(:api, stranger, now: now + 30)
    assert :ets.lookup(Throttle, {:api, stranger}) == []

    assert Throttle.check(:api, known, now: now + 30) == :ok
    Throttle.failure(:api, known, now: now + 30)
    assert [{_, 2, _, _}] = :ets.lookup(Throttle, {:api, known})

    # Of twice as many sources the scope remembers the known one and 999 more.
    Enum.each((ceiling + 1)..(2 * ceiling), fail)

    sources =
      :ets.select(Throttle, [{{{:api, :"$1"}, :_, :_, :_}, [{:is_binary, :"$1"}], [:"$1"]}])

    assert Enum.count(sources, &String.starts_with?(&1, flood)) == 999

    assert Throttle.check(:api, stranger, now: now + window + 60) == :ok
  end

  # User story (security review 2026-10-12, H03):
  # As the operator,
  # I want first failures from unseen sources counted toward the API scope's
  # ceiling even once the table holds its cap,
  # so that a full table cannot switch the ceiling off.
  #
  # Acceptance criteria:
  # - With the table full, an unseen source's failure adds no row, whether its
  #   scope has a first-failure ceiling (the API) or none (the login), and below
  #   the ceiling an unseen source is not told to wait.
  # - Unseen sources still reach the ceiling: past it, an unseen source is
  #   told to wait.
  test "a full table still counts unseen sources toward the first-failure ceiling" do
    {ceiling, window} = Throttle.new_source_ceiling(:api)
    # A fixed clock long past, so no test on the real clock shares the window.
    now = 3_000 * window

    try do
      # On the real clock: the table's own sweep, every ten minutes, keeps them.
      fill = Throttle.max_rows() - :ets.info(Throttle, :size)
      Enum.each(1..max(fill, 1), fn i -> Throttle.failure(:full_fill, "fill-#{i}") end)
      assert :ets.info(Throttle, :size) >= Throttle.max_rows()

      login = key("unseen-login")
      Throttle.failure(:ui, login, now: now)
      assert :ets.lookup(Throttle, {:ui, login}) == []

      first = key("unseen-first")
      Throttle.failure(:api, first, now: now)
      assert :ets.lookup(Throttle, {:api, first}) == []
      assert Throttle.check(:api, key("probe"), now: now) == :ok

      Enum.each(2..ceiling, fn i -> Throttle.failure(:api, key("unseen-#{i}"), now: now) end)

      assert {:locked, seconds} = Throttle.check(:api, key("stranger"), now: now + 30)
      assert seconds > 0 and seconds <= window
    after
      :ets.select_delete(Throttle, [{{{:full_fill, :_}, :_, :_, :_}, [], [true]}])
      :ets.delete(Throttle, {:api, {:new_sources, div(now, 60)}})
      :ets.delete(Throttle, {:ui, {:scope_failures, div(now, 60)}})
    end
  end

  # User story (security review 2026-10-12, H03):
  # As the operator whose clients also arrive over IPv6,
  # I want every address of one /64 counted as one source,
  # so that one client's prefix is remembered once, not once per address.
  test "a source is an IPv4 address or an IPv6 /64" do
    for {name, address, key} <- [
          {"IPv4", {198, 51, 100, 7}, "198.51.100.7"},
          {"IPv4 mapped into IPv6", {0, 0, 0, 0, 0, 0xFFFF, 0xC633, 0x6407}, "198.51.100.7"},
          {"IPv6", {0x2001, 0xDB8, 1, 2, 0, 0, 0, 0x1F}, "2001:db8:1:2::"},
          {"IPv6, the same /64", {0x2001, 0xDB8, 1, 2, 0xAB, 0xCD, 0xEF, 0x99}, "2001:db8:1:2::"},
          {"IPv6, the next /64", {0x2001, 0xDB8, 1, 3, 0, 0, 0, 0x1F}, "2001:db8:1:3::"},
          {"no address", :unknown, ":unknown"}
        ] do
      assert Throttle.source_key(address) == key, "#{name}: #{Throttle.source_key(address)}"
    end
  end

  test "concurrent failures are all counted" do
    source = key("concurrent")

    1..50
    |> Task.async_stream(fn _ -> Throttle.failure(:api, source, now: 7) end, max_concurrency: 50)
    |> Stream.run()

    assert [{_, 50, _, _}] = :ets.lookup(Throttle, {:api, source})
  end
end
