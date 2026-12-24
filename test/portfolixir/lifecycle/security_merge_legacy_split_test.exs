defmodule Portfolixir.Lifecycle.SecurityMergeLegacySplitTest do
  # ADR-0050 §1, §3 and §9 against the one legacy state the record did not
  # foresee for splits (risk-tier: idempotency, ADR-0036). §1 says a split
  # holds no import hash, and the check behind it is NOT VALID on an instance
  # where an imported row was re-typed to `split` before that release: such a
  # split keeps its hash, and every edit of it is refused by the check. The
  # merge deletes one it collapses, which the check allows, and retires its
  # hash, so the held-or-retired set still only grows; one it would have to
  # move is refused up front with a named reason and the remedy the upgrade
  # logged, instead of failing at the database after the operator confirmed.
  # The cash merge's half is cash_merge_legacy_anchor_test.exs.
  #
  # async: false -- a legacy row takes a constraint off `transactions` and
  # adds it back, a lock every concurrent test on the ledger would wait on.
  use Portfolixir.DataCase, async: false

  import Portfolixir.LegacyHashRows, only: [legacy_split!: 4]
  import Portfolixir.MergeWorlds, only: [held: 2, legacy_guard: 1]
  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 3, create_security!: 1, split!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.RetiredImportHash

  @split_day ~D[2025-03-01]

  # One name for both, so the stored identity of either resolves to the
  # survivor (§9's precondition) and the test is about the split alone.
  setup do
    [source, target] =
      for _side <- 1..2, do: create_security!(name: "Synthetic Split Fund", ticker: nil)

    %{world: base_world(), source: source, target: target}
  end

  # User story:
  # As the operator of an instance where an imported booking of a duplicate
  # security was once re-typed into a split,
  # I want the merge to refuse up front when it would have to move that
  # split, naming it and the remedy,
  # so that it never fails at the database after I confirmed it.
  #
  # Acceptance criteria:
  # - The preview and the apply answer {:refused, guards} with
  #   legacy_hashed_split failed, naming the row in its detail and, as
  #   data, its id and date.
  # - The detail holds neither the source's name nor an identifier of it, which
  #   an earlier session wrote (ADR-0054 §4; H11).
  # - Nothing is written.
  test "a legacy split the merge would have to move refuses it by name", ctx do
    buy!(ctx.world, ctx.source, quantity: "10", date: ~D[2025-01-10])
    legacy = legacy!(ctx, "synthetic-legacy-split-move")

    overwrite!(ctx.source,
      name: "PLANTED name",
      isin: "PLANTED ISIN",
      wkn: "PLANTED WKN",
      ticker_symbol: "PLANTED ticker"
    )

    buy!(ctx.world, ctx.target, quantity: "4", date: ~D[2025-04-01])

    assert {:error, {:refused, guards}} =
             Lifecycle.preview_security_merge(ctx.source.id, ctx.target.id)

    guard = Enum.find(guards, &(&1.code == :legacy_hashed_split))
    assert guard.detail =~ "##{legacy.id}"
    refute guard.detail =~ "PLANTED"

    # What a page and the API make of it is read over `legacy_guard/1`.
    assert guard.splits == [%{id: legacy.id, date: @split_day}]
    assert Map.drop(guard, [:check, :detail]) == legacy_guard(legacy)

    assert {:error, {:refused, _guards}} =
             Lifecycle.merge_security(agent(), ctx.source.id, ctx.target.id, %{
               plan_digest: "sha256:whatever",
               collapse_key_equal: false
             })

    assert Repo.get!(Transaction, legacy.id).security_id == ctx.source.id
    assert Repo.all(RetiredImportHash) == []
  end

  # User story:
  # As the operator of such an instance whose survivor carries the same
  # split,
  # I want the merge that collapses the legacy split into the survivor's to
  # go through and keep its hash retired,
  # so that a re-import of the export it came from still books nothing.
  #
  # Acceptance criteria:
  # - The legacy split is deleted, its hash retired as a collapsed_duplicate
  #   superseded by the survivor's split of that day.
  # - The survivor holds both positions scaled once.
  test "a collapsed legacy split is deleted and its hash retired", ctx do
    buy!(ctx.world, ctx.target, quantity: "4", date: ~D[2025-01-05])
    buy!(ctx.world, ctx.source, quantity: "10", date: ~D[2025-01-10])
    [twin] = split!(ctx.target, @split_day, {2, 1})
    legacy = legacy!(ctx, "synthetic-legacy-split-fold")

    {:ok, preview} = Lifecycle.preview_security_merge(ctx.source.id, ctx.target.id)
    assert Enum.all?(preview.guards, & &1.passed)

    {:ok, record, :applied} =
      Lifecycle.merge_security(agent(), ctx.source.id, ctx.target.id, %{
        plan_digest: preview.plan_digest,
        collapse_key_equal: false
      })

    Repo.query!("SET CONSTRAINTS ALL IMMEDIATE")

    refute Repo.get(Transaction, legacy.id)
    assert Repo.get(Transaction, twin.id)

    assert [
             %RetiredImportHash{
               import_hash: "synthetic-legacy-split-fold",
               reason: :collapsed_duplicate,
               former_transaction_id: former_id,
               superseded_by_transaction_id: superseded_by,
               merge_record_id: record_id
             }
           ] = Repo.all(RetiredImportHash)

    assert {former_id, superseded_by, record_id} == {legacy.id, twin.id, record.id}
    assert held(ctx.world.depot, ctx.target) == Decimal.new("28")
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp legacy!(%{world: world, source: source}, import_hash),
    do: legacy_split!({world.depot, world.cash}, source, @split_day, import_hash)
end
