defmodule Portfolixir.Lifecycle.CashMergeLegacyAnchorTest do
  # ADR-0050 §1, §3 and §7 step 4 against the one state the record did not
  # foresee (L3a, #328; risk-tier: idempotency, ADR-0036). §1 says an anchor
  # holds no import hash, and the check behind it is NOT VALID on an
  # instance where an imported row was re-typed to `balance_adjustment`
  # before this release (L1's review round): such a legacy anchor keeps its
  # hash, and every edit of it is refused by the check. A merge deletes an
  # anchor it folds, which the check allows, and retires its hash so the
  # held-or-retired set still only grows; an anchor it would have to restate
  # or move cannot be written, so the merge refuses up front with a named
  # reason and the remedy the upgrade logged, instead of failing at the
  # database.
  #
  # async: false -- a legacy row takes a constraint off `transactions` and
  # adds it back, a lock every concurrent test on the ledger would wait on.
  use Portfolixir.DataCase, async: false

  import Portfolixir.LegacyHashRows, only: [legacy_anchor!: 4]
  import Portfolixir.MergeWorlds, only: [legacy_guard: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.Portfolios

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Legacy World",
        base_currency_code: "EUR"
      })

    %{
      portfolio: portfolio,
      source: cash!(portfolio, "Savings (old)"),
      target: cash!(portfolio, "Savings")
    }
  end

  # User story:
  # As the operator of an instance where an agent once re-typed an imported
  # deposit into a balance anchor,
  # I want a merge that folds that anchor into the survivor's anchor of the
  # same day to go through and keep its hash retired,
  # so that the re-import of the export it came from still books nothing.
  #
  # Acceptance criteria:
  # - The folded legacy anchor is deleted, its hash retired as a
  #   collapsed_duplicate superseded by the anchor that absorbs it.
  # - The survivor's anchor holds the sum of both.
  test "a folded legacy anchor is deleted and its hash retired", ctx do
    deposit!(ctx, ctx.source, "100.00", ~D[2025-01-02])
    legacy = legacy_anchor!(ctx.source, "300.00", ~D[2025-06-30], "synthetic-legacy-fold")
    absorbing = anchor!(ctx.target, "700.00", ~D[2025-06-30])

    {:ok, preview} = Lifecycle.preview_cash_merge(ctx.source.id, ctx.target.id)
    assert Enum.all?(preview.guards, & &1.passed)

    {:ok, record, :applied} =
      Lifecycle.merge_cash_account(agent(), ctx.source.id, ctx.target.id, %{
        plan_digest: preview.plan_digest,
        collapse_key_equal: false
      })

    Repo.query!("SET CONSTRAINTS ALL IMMEDIATE")

    refute Repo.get(Transaction, legacy.id)

    assert Decimal.equal?(
             Repo.get!(Transaction, absorbing.id).gross_amount,
             Decimal.new("1000.00")
           )

    assert [
             %RetiredImportHash{
               import_hash: "synthetic-legacy-fold",
               reason: :collapsed_duplicate,
               superseded_by_transaction_id: superseded_by,
               merge_record_id: record_id
             }
           ] = Repo.all(RetiredImportHash)

    assert superseded_by == absorbing.id
    assert record_id == record.id
  end

  # User story:
  # As the operator whose legacy anchor would have to be restated or moved,
  # I want the merge refused with a reason that names the row and the remedy,
  # so that it never fails half-way at the database.
  #
  # Acceptance criteria:
  # - The preview and the apply answer {:refused, guards} with the
  #   legacy_hashed_anchor guard failed, naming the transaction id in its
  #   detail and, as data, the anchor's id, date and account.
  # - Nothing is written.
  test "a legacy anchor that would have to be restated or moved refuses the merge", ctx do
    deposit!(ctx, ctx.target, "100.00", ~D[2025-01-02])
    legacy = legacy_anchor!(ctx.source, "300.00", ~D[2025-06-30], "synthetic-legacy-move")

    assert {:error, {:refused, guards}} =
             Lifecycle.preview_cash_merge(ctx.source.id, ctx.target.id)

    guard = Enum.find(guards, &(&1.code == :legacy_hashed_anchor))
    assert guard.detail =~ "##{legacy.id}"

    # The refusal names the row as data too, so a dialog can say which set
    # balance to change (review finding M-4); the dialog's sentence is read
    # over `legacy_guard/1`.
    assert guard.anchors == [
             %{id: legacy.id, date: ~D[2025-06-30], cash_account_id: ctx.source.id}
           ]

    assert Map.drop(guard, [:check, :detail]) == legacy_guard(legacy)

    assert {:error, {:refused, _guards}} =
             Lifecycle.merge_cash_account(agent(), ctx.source.id, ctx.target.id, %{
               plan_digest: "sha256:whatever",
               collapse_key_equal: false
             })

    assert Repo.get!(Transaction, legacy.id).cash_account_id == ctx.source.id
    assert Repo.all(RetiredImportHash) == []
  end

  # --- world ------------------------------------------------------------------

  defp cash!(portfolio, name) do
    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: name,
        currency_code: "EUR"
      })

    cash
  end

  defp deposit!(ctx, account, amount, date) do
    {:ok, tx} =
      Ledger.create_transaction(agent(), %{
        portfolio_id: ctx.portfolio.id,
        cash_account_id: account.id,
        type: "deposit",
        date: date,
        gross_amount: amount,
        currency_code: "EUR"
      })

    tx
  end

  defp anchor!(account, amount, date) do
    {:ok, tx} = Ledger.set_cash_balance(agent(), account, %{date: date, amount: amount})
    tx
  end
end
