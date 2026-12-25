defmodule Portfolixir.LockRace.ChainReadTest do
  # ADR-0059 §5, §6, §10 (Sprint 29, H3; the closing act's order lens on Lane
  # H): two runs of the chain reader racing (a scheduled run and an
  # on-demand refresh), and a rebinding during a run, on two real
  # connections by the lock-order harness (#996). A deadlock, a writer that
  # never waits and a writer that raises each fail the race. The lock is
  # row 24 of `Portfolixir.LockTable`.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits; the scratch database keeps each case's rows, so every assertion
  # is about the case's own security. The readings are canned (no request is
  # made: the writers run outside the test's stubs), from the synthetic chain
  # of Portfolixir.EsploraFixtures; every name is synthetic.
  use ExUnit.Case, async: false

  import Ecto.Query, only: [from: 2]
  import ExUnit.CaptureLog, only: [with_log: 1]
  import Portfolixir.CycleFixtures, only: [chain_coin!: 0]
  import Portfolixir.EsploraFixtures, only: [reading: 1, reading: 2, timestamp: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Chains
  alias Portfolixir.Chains.Reader
  alias Portfolixir.Journal.Entry, as: JournalEntry
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.LockRace
  alias Portfolixir.Repo

  @moduletag :lock_race

  @tip 870_000

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp run, do: Reader.run(:bitcoin, read: reading(@tip), now: ~U[2026-11-12 12:00:00Z])

  defp tip({:ok, %{tip: tip}}), do: {:ok, tip}
  defp tip({:error, failures}), do: {:error, failures}

  defp halving_entries(security) do
    Repo.all(
      from(e in JournalEntry,
        where: e.resource_type == "security_event" and e.actor_label == "chain_read",
        where: fragment("(?->>'security_id')::bigint", e.after) == ^security.id,
        select: e.id
      )
    )
  end

  defp chain_lock?(%{query: query}) when is_binary(query), do: query =~ "chain read"
  defp chain_lock?(_metadata), do: false

  defp security_share?(%{query: query}) when is_binary(query),
    do: query =~ ~s(FROM "securities") and query =~ "FOR SHARE"

  defp security_share?(_metadata), do: false

  # User story (ADR-0059 §10, the order lens: "two runs racing"):
  # As the operator who presses „Jetzt lesen“ while the scheduled run is
  # going,
  # I want the two runs to write each halving once,
  # so that the journal and the events hold no double.
  #
  # Acceptance criteria:
  # - The second run waits at the chain's lock until the first commits.
  # - It then finds the halvings confirmed and the day's estimate written,
  #   and writes nothing: five journal entries for the security, not ten.
  test "two runs racing write each halving once", %{db: db} do
    security = chain_coin!()

    {first, second} = LockRace.race!(db, {&run/0, &chain_lock?/1}, &run/0)

    assert {:ok, %{host: "mempool.space"}} = first
    assert {:ok, %{host: "mempool.space"}} = second
    assert length(Events.list_for_security(security.id)) == 5
    assert length(halving_entries(security)) == 5
  end

  # User story (ADR-0059 §4, the order lens: "a rebinding during a run"):
  # As the operator who unbinds a security while the chain is being read,
  # I want the unbinding to leave the security without halvings whichever
  # write commits first,
  # so that no halving survives on a security no longer bound to the chain.
  #
  # Acceptance criteria:
  # - A run holding the bound security: the unbinding waits, then deletes
  #   the halvings the run wrote, and counts them.
  # - An unbinding holding the security: the run waits, then leaves the
  #   security out and writes nothing for it.
  describe "a rebinding during a run" do
    test "a run holding the security: the unbinding waits, then deletes its halvings",
         %{db: db} do
      security = chain_coin!()

      {ran, unbound} =
        LockRace.race!(
          db,
          {&run/0, &security_share?/1},
          fn ->
            Catalog.update_security(agent(), security, %{halving_chain: nil}, report: true)
          end
        )

      assert {:ok, %{host: "mempool.space"}} = ran
      assert {:ok, %{halving_chain: nil}, %{halving_events_deleted: 5}} = unbound
      assert Events.list_for_security(security.id) == []
    end

    test "an unbinding holding the security: the run waits, then writes nothing for it",
         %{db: db} do
      security = chain_coin!()

      {unbound, ran} =
        LockRace.race!(
          db,
          {fn ->
             Catalog.update_security(agent(), security, %{halving_chain: nil}, report: true)
           end, &LockRace.lock?/1},
          &run/0
        )

      assert {:ok, %{halving_chain: nil}, %{halving_events_deleted: 0}} = unbound
      assert {:ok, %{host: "mempool.space"}} = ran
      assert Events.list_for_security(security.id) == []
      assert halving_entries(security) == []
    end
  end

  # User story (ADR-0059 §11; the closing act's security lens finding 3 and
  # order lens finding 1 on Lane H):
  # As the operator whose agent and screen may both ask for a fresh read,
  # I want two refreshes sent in the same instant to ask the source once,
  # so that the ten-minute throttle holds against parallel callers too.
  #
  # Acceptance criteria:
  # - The first refresh claims the try in one conditional write before it
  #   reads; held right after that write, the second passes no lock and
  #   answers {:too_soon, 600} without asking the source.
  # - The first then runs and answers status ok; the source was asked once.
  test "two refreshes in the same instant: one claims the try, the other is too soon",
       %{db: db} do
    _security = chain_coin!()
    reads = :counters.new(1, [])

    read = fn heights_for, opts ->
      :counters.add(reads, 1, 1)
      reading(@tip).(heights_for, opts)
    end

    refresh = fn -> Chains.refresh(:bitcoin, read: read, now: ~U[2026-11-20 12:00:00Z]) end

    {first, second} =
      LockRace.race!(db, {refresh, LockRace.query?("chain refresh claim")}, refresh,
        second: :passes
      )

    assert {:ok, %{run: %{status: :ok}}} = first
    assert second == {:error, {:too_soon, 600}}
    assert :counters.get(reads, 1) == 1
  end

  # User story (ADR-0059 §8; the closing act's order lens finding 1):
  # As the agent reading the chain's health and the next halving's inputs,
  # I want a reading that finishes later but was taken earlier never to
  # overwrite a newer one,
  # so that the state row never moves backwards.
  #
  # Acceptance criteria:
  # - A run at 12:05 reading tip 870,001 from mempool.space holds the chain's
  #   lock; a run at 12:00 waits, then stores: a higher tip read from the
  #   other source, or that both sources failed.
  # - Every field of the state row is as the run at 12:05 left it: the host
  #   and no error, the tip and its inputs, the two times, and the day and
  #   the source of the genesis check.
  test "an older run stored after a newer one leaves the state row as the newer left it",
       %{db: db} do
    _security = chain_coin!()

    failures = [
      %{source: :mempool, host: "mempool.space", error: "http_502"},
      %{source: :blockstream, host: "blockstream.info", error: "timeout"}
    ]

    for {name, day, older_read, answer} <- [
          {"another source's higher tip", ~D[2026-11-21],
           reading(870_002, %{source: :blockstream, host: "blockstream.info"}), {:ok, 870_002}},
          {"a failure", ~D[2026-11-22], fn _heights_for, _opts -> {:error, failures} end,
           {:error, failures}}
        ] do
      older_at = DateTime.new!(day, ~T[12:00:00])
      newer_at = DateTime.new!(day, ~T[12:05:00])
      newer = fn -> Reader.run(:bitcoin, read: reading(870_001), now: newer_at) end
      older = fn -> Reader.run(:bitcoin, read: older_read, now: older_at) end

      {{newer_run, older_run}, _log} =
        with_log(fn -> LockRace.race!(db, {newer, &chain_lock?/1}, older) end)

      assert {name, tip(newer_run), tip(older_run)} == {name, {:ok, 870_001}, answer}

      state = :bitcoin |> Reader.state() |> Map.from_struct()

      assert {name, Map.drop(state, [:__meta__, :id, :chain, :inserted_at, :updated_at])} ==
               {name,
                %{
                  source_host: "mempool.space",
                  last_error: nil,
                  tip_height: 870_001,
                  tip_at: DateTime.from_unix!(timestamp(870_001)),
                  tip_2016_at: DateTime.from_unix!(timestamp(870_001 - 2016)),
                  last_tried_at: newer_at,
                  last_ok_at: newer_at,
                  genesis_checked_on: day,
                  genesis_checked_host: "mempool.space"
                }}
    end
  end
end
