defmodule Portfolixir.Lifecycle.CashMergeReimportTest do
  # What importing an export again does after its two cash accounts were
  # merged: ADR-0050 §2 and its §16 invariants 1, 5, 6 and the last clause of
  # 9 (risk-tier: import idempotency, ADR-0036). The exports are synthetic;
  # every name, amount and identifier is invented.
  use Portfolixir.DataCase, async: true

  import Portfolixir.PPExport
  import Portfolixir.WorldFixtures, only: [portfolio!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount

  setup do
    portfolio = portfolio!("Import target")
    assert %{created_transactions: 6} = apply!(household(:applied), portfolio)

    %{
      portfolio: portfolio,
      source: Repo.get_by!(CashAccount, name: "Savings (old)"),
      target: Repo.get_by!(CashAccount, name: "Savings")
    }
  end

  # User story:
  # As the operator who merged "Savings (old)" into "Savings",
  # I want the next import of the same export, byte-identical or drifted, to
  # create nothing, and a later export that still names the old account to
  # book its new rows once, on the survivor,
  # so that the merge never books the history a second time and the history
  # stays in one place.
  #
  # Acceptance criteria:
  # - The export as it was applied creates no booking, account, depot or
  #   security, with the preview's prefill and without a mapping; each row is
  #   reported with the layer that caught it: `hash` for a row that moved or
  #   stayed, `retired` for the internal transfer and a collapsed row.
  # - The drifted export (another decimal precision, so no content hash
  #   matches) creates nothing either: the old name resolves to the survivor
  #   as a former name, its rows are caught by their figures, and the transfer
  #   between the two is a reported internal transfer. The preview's counts
  #   say so before the apply; its first pass knows the hashes alone.
  # - A newer file's new row naming "Savings (old)" is booked on "Savings",
  #   and nothing else; the file imported again creates nothing.
  for collapse? <- [false, true] do
    @tag collapse: collapse?
    test "an export imported again books only what is new (collapse_key_equal #{collapse?})",
         %{portfolio: portfolio, target: target} = ctx do
      merge!(ctx, ctx.collapse)
      assert Repo.reload!(target).former_names == ["Savings (old)"]

      applied = household(:applied)
      drifted = household(:drifted)

      # Rows: 1 deposit (source), 2 deposit (target), 3 the transfer, 4 and 5
      # the interest pair of equal key, 6 the purchase.
      pair = if ctx.collapse, do: :retired, else: :hash

      files = [
        {"as applied", applied,
         [{1, :hash}, {2, :hash}, {3, :retired}, {4, pair}, {5, :hash}, {6, :hash}], []},
        {"drifted", drifted, for(row <- [1, 2, 4, 5, 6], do: {row, :economics}), [3]}
      ]

      for {file, preview, layers, transfers} <- files,
          {mapping, params} <- [
            {"prefilled", prefilled(preview)},
            {"unmapped", %{portfolio_id: portfolio.id}}
          ] do
        {{:ok, result}, written} = attempt(preview, params)

        assert {file, mapping, written} == {file, mapping, %{}}

        assert {file, mapping, Enum.map(result.duplicate_entries, &{&1.row, &1.layer})} ==
                 {file, mapping, layers}

        assert {file, mapping, Enum.map(result.internal_transfers, & &1.row)} ==
                 {file, mapping, transfers}
      end

      assert Imports.resolve_accounts(drifted).cash_accounts == %{
               "Savings (old)" => {:ok, target.id, :former},
               "Savings" => {:ok, target.id, :live}
             }

      assert %{
               total: %{new: 0, economics: 5, internal_transfer: 1, hash: 0, retired: 0},
               cash_accounts: %{
                 "Savings (old)" => %{new: 0, internal_transfer: 1},
                 "Savings" => %{new: 0, internal_transfer: 1}
               }
             } = Imports.reimport_counts(drifted, portfolio_id: portfolio.id)

      assert %{total: %{new: 6, economics: 0, internal_transfer: 0, hash: 0}} =
               Imports.reimport_counts(drifted, portfolio_id: portfolio.id, dry_run: false)

      newer = household(:applied, [deposit("Savings (old)", "300.00", "2025-06-01")])
      {{:ok, _result}, written} = attempt(newer, prefilled(newer))

      assert {"newer", written} == {"newer", %{bookings: 1}}
      assert Repo.get_by!(Transaction, date: ~D[2025-06-01]).cash_account_id == target.id

      {{:ok, _result}, written} = attempt(newer, prefilled(newer))
      assert {"newer, once more", written} == {"newer, once more", %{}}
    end
  end

  # User story:
  # As the operator whose merge restated a balance anchor,
  # I want an import that later books a row on the survivor dated on or
  # before that anchor to say that the anchor absorbs its amount,
  # so that a row that leaves the balance unchanged is never silent.
  #
  # Acceptance criteria:
  # - The row is inserted, and reported in behind_restated_anchor with the
  #   anchor's id, date and account; so is one with an ordinary booking of the
  #   account between it and the anchor.
  # - A row dated after the anchor is inserted and not reported.
  # - A row on an account no merge restated an anchor on is not reported.
  test "a row behind a restated anchor is booked and reported with that anchor", ctx do
    {:ok, anchor} =
      Ledger.set_cash_balance(agent(), ctx.source, %{date: ~D[2025-05-31], amount: "1200.00"})

    merge!(ctx, false)
    assert Repo.reload!(anchor).cash_account_id == ctx.target.id

    # Rows 7 to 11, behind the export's six. The interest of 2025-03-31 lies
    # between the last one and the anchor.
    newer =
      household(:applied, [
        deposit("Savings", "50.00", "2025-04-15"),
        deposit("Savings (old)", "20.00", "2025-05-31"),
        deposit("Savings", "70.00", "2025-07-01"),
        deposit("Giro", "90.00", "2025-04-15"),
        deposit("Savings", "30.00", "2025-03-15")
      ])

    {{:ok, result}, written} = attempt(newer, prefilled(newer))
    assert written == %{bookings: 5, cash_accounts: 1}

    assert result.behind_restated_anchor ==
             for(
               row <- [7, 8, 11],
               do: %{
                 row: row,
                 anchor_id: anchor.id,
                 anchor_date: ~D[2025-05-31],
                 cash_account_id: ctx.target.id
               }
             )
  end

  # Two savings accounts in one file: a deposit each, a transfer from the old
  # to the new one, one interest each on the same day with the same amount
  # (the pair of equal key a merge asks about), and a purchase paid from the
  # old one. The drifted variant writes every number with another precision,
  # as an export after an edit inside Portfolio Performance would.
  defp household(variant, more \\ []) do
    {old, new, moved, interest, amount, shares} =
      case variant do
        :applied -> {"1000.00", "500.00", "200.00", "12.40", "500.00", "5"}
        :drifted -> {"1000.0", "500.000", "200.0", "12.400", "500.0", "5.0"}
      end

    fund = %{"name" => "Example Fund", "isin" => isin("XT", 1), "currency" => "EUR"}

    rows = [
      deposit("Savings (old)", old, "2025-01-02"),
      deposit("Savings", new, "2025-01-03"),
      deposit("Savings (old)", moved, "2025-02-01", %{
        "type" => "CASH_TRANSFER",
        "otherAccount" => "Savings"
      }),
      interest("Savings (old)", interest, "2025-03-31"),
      interest("Savings", interest, "2025-03-31"),
      purchase({"Depot", "Savings (old)"}, fund, {shares, amount}, "2025-01-10")
    ]

    parse!(json(rows ++ more))
  end

  defp merge!(ctx, collapse?) do
    {:ok, preview} = Lifecycle.preview_cash_merge(ctx.source.id, ctx.target.id)
    assert [_pair] = preview.key_equal_pairs

    {:ok, _record, :applied} =
      Lifecycle.merge_cash_account(agent(), ctx.source.id, ctx.target.id, %{
        plan_digest: preview.plan_digest,
        collapse_key_equal: collapse?
      })

    assert Repo.get_by!(SecuritiesAccount, name: "Depot").cash_account_id == ctx.target.id
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")
end
