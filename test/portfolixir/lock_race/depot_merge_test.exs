defmodule Portfolixir.LockRace.DepotMergeTest do
  # A depot merge against another writer of a booking its approved plan reads
  # (ADR-0050 §10; ADR-0036, risk-tier), raced on two real connections by the
  # lock-order harness (#996). The merge locks both depots, then in one pass
  # every booking behind the figures the operator approved: both depots', the
  # splits of their securities, and every other depot's booking of a security
  # the source holds. Only then does it compare the plan's digest, so nothing
  # behind the plan changes between that check and the merge's commit.
  #
  # The table of every writer's lock order is `Portfolixir.LockTable`.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits, and need no other test's load on the cores.
  #
  # Every name, figure and date is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.MergeWorlds, only: [held: 2, import_trade!: 5]

  import Portfolixir.WorldFixtures,
    only: [
      cash!: 2,
      create_security!: 1,
      depot!: 3,
      portfolio!: 1,
      security_transfer!: 6,
      split!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits
  alias Portfolixir.Lifecycle
  alias Portfolixir.LockRace
  alias Portfolixir.Repo

  @moduletag :lock_race

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  # User story (ADR-0050 §10):
  # As the operator correcting a booking while an agent merges two depots,
  # I want the correction to wait until the merge has committed,
  # so that the merge lands on the figures I approved, and a correction that
  # answers ok is never lost with a row the merge removed.
  #
  # Acceptance criteria:
  # - With the merge held between its digest check and its first write, each
  #   of these waits for it, and the merge then applies: an edit of the buy
  #   both depots carry, on the source, which the collapse removes; an edit of
  #   a buy the target alone holds; one of a third depot's buy, part of which
  #   it transferred to the source; and the delete of a split of a security
  #   the target alone holds.
  # - The edit of the removed buy then answers not_found; the others go
  #   through.
  # - The target holds 5 of the shared security from the pair and 4 from the
  #   third depot. Neither writer deadlocks.
  test "a write to a booking behind the approved plan waits for the merge", %{db: db} do
    # {the write, how it runs in the race's world, what it answers}
    rows = [
      {"an edit of the source's buy, which the collapse removes", &edit(&1.source_buy),
       :not_found},
      {"an edit of a buy of the target alone", &edit(&1.target_buy), :ok},
      {"an edit of a third depot's buy", &edit(&1.third_buy), :ok},
      {"the delete of a split of the target's security",
       &Splits.delete_split(owner(), &1.target_split), :ok}
    ]

    for {{row, write, answer}, index} <- Enum.with_index(rows) do
      w = world("Race #{index}")
      {:ok, preview} = Lifecycle.preview_depot_merge(w.source.id, w.target.id)
      consent = %{plan_digest: preview.plan_digest, collapse_key_equal: true}
      merge = fn -> Lifecycle.merge_depot(owner(), w.source.id, w.target.id, consent) end

      {merged, written} =
        LockRace.race!(db, {merge, digest_checked()}, fn -> write.(w) end, row: row)

      assert {row, {:ok, _record, :applied}} = {row, merged}
      assert {row, answered(written)} == {row, answer}
      assert {row, held(w.target, w.shared)} == {row, Decimal.new("9")}
    end
  end

  # The merge's first statement after its digest check reserves its record's
  # id; it has written nothing yet.
  defp digest_checked, do: LockRace.query?("merge_records_id_seq")

  defp owner, do: Actor.owner_ui()

  defp edit(booking), do: Ledger.update_transaction(owner(), booking, %{notes: "corrected"})

  defp answered({:ok, _written}), do: :ok
  defp answered({:error, reason}), do: reason

  # Two depots that both booked one buy of 5 on one cash account; a third that
  # bought 10 of the same security and transferred 4 to the source; and a
  # security the target alone holds, with a 2:1 split.
  defp world(name) do
    portfolio = portfolio!(name)
    cash = cash!(portfolio, "#{name} Cash")

    [source, target, third] =
      for role <- ["Source", "Target", "Third"], do: depot!(portfolio, cash, "#{name} #{role}")

    [shared, own] =
      for role <- ["Shared", "Own"],
          do: create_security!(name: "#{name} #{role} Fund", ticker: nil)

    buy = fn depot, security, quantity ->
      import_trade!("buy", {depot, cash}, security, {quantity, "88.00"}, ~D[2025-07-01])
    end

    [source_buy, _twin] = for depot <- [source, target], do: buy.(depot, shared, "5")
    third_buy = buy.(third, shared, "10")
    security_transfer!(%{portfolio: portfolio}, third, source, shared, "4", ~D[2025-07-02])
    target_buy = buy.(target, own, "3")
    [target_split] = split!(own, ~D[2025-08-01], {2, 1})

    %{
      source: source,
      target: target,
      shared: shared,
      source_buy: source_buy,
      target_buy: target_buy,
      target_split: target_split,
      third_buy: third_buy
    }
  end
end
