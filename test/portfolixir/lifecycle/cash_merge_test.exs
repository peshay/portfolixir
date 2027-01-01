defmodule Portfolixir.Lifecycle.CashMergeTest do
  # ADR-0050 §7 (the cash half), §8, §10, §12's record write and §13, with
  # the §16 invariants of the cash merge written before the code (L3a, #328;
  # risk-tier: money identity and idempotency, ADR-0036): 4 (the held-or-
  # retired hash set only grows), 9 (the cash identity), 11 (one journal
  # entry per moved, restated or deleted row, one aggregate entry per bucket
  # link change, no cascade) and 13 (each refusal answers its code and
  # leaves every table unchanged; a stale digest answers plan_changed and
  # writes nothing). The re-import half (1, 5, 6 and 9's last clause) is
  # test/portfolixir/lifecycle/cash_merge_reimport_test.exs; the API half
  # (12, and 13 over the wire) is the controller test. The file is long and
  # stays one: every describe merges the same two accounts through the
  # helpers at its end.
  #
  # Every name and amount is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, fingerprint: 0, journal_mark: 0]

  import Portfolixir.MergeWorlds,
    only: [
      balance: 1,
      cash_example!: 2,
      cash_example!: 3,
      daily: 1,
      dec: 1,
      failed: 1,
      flows: 1,
      held: 2,
      held_or_retired: 0,
      import_row!: 2,
      import_trade!: 5,
      stated_balance!: 3,
      touch!: 1,
      view_flow: 2
    ]

  import Portfolixir.WorldFixtures,
    only: [
      book!: 3,
      book_cash!: 4,
      bucket!: 1,
      cash!: 2,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      day: 1,
      depot!: 3,
      portfolio!: 1,
      split!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.MergeRecord
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Costs
  alias Portfolixir.Portfolios.SecuritiesAccount

  setup do
    portfolio = portfolio!("Merge World")

    %{
      portfolio: portfolio,
      target: cash!(portfolio, "Savings"),
      source: cash!(portfolio, "Savings (old)")
    }
  end

  describe "the worked example (§7 steps 2–7, §8)" do
    # User story (with #851, ADR-0039, §13 of ADR-0050):
    # As the operator folding an obsolete savings account into its successor,
    # I want the merge to move the history, drop the transfers between the
    # two, restate every balance anchor to the combined balance and ask me
    # about the bookings both accounts carry,
    # so that the survivor shows the sum of both accounts on every day and no
    # figure computed before the merge is served after it.
    #
    # Acceptance criteria:
    # - The preview names each account's own number of bookings, the S↔T
    #   transfer counted on both, the transfer itself, the key-equal pairs and
    #   every anchor with "stated + other account = after", for both values
    #   of collapse_key_equal, and a plan digest.
    # - Without collapse, the source's anchor becomes 900.00 + 712.40 =
    #   1612.40 and moves; the target's becomes 800.00 + 900.00 = 1700.00;
    #   the merged balance is 1710.00, the sum of both accounts.
    # - Without collapse, the performance walk's external flow and total
    #   value are equal on every day before and after the merge, and the
    #   portfolio's data version is higher after it.
    test "the preview states both outcomes, and keeping both rows lands on its figures", ctx do
      rows = cash_example!(ctx.source, ctx.target)
      days = daily(ctx.portfolio)
      basis = DataVersion.portfolio_basis(ctx.portfolio.id)
      version = DataVersion.current(basis)

      preview = preview!(ctx)
      assert "sha256:" <> _ = preview.plan_digest
      assert Enum.all?(preview.guards, & &1.passed)
      assert dec(preview.source.balance) == dec("902.50")
      assert dec(preview.target.balance) == dec("807.50")
      assert {preview.source.transaction_count, preview.target.transaction_count} == {6, 5}
      assert preview.choice_required
      assert Enum.map(preview.internal_transfers, & &1.id) == [rows.transfer.id]

      assert Enum.map(
               preview.key_equal_pairs,
               &{&1.source_transaction_id, &1.target_transaction_id}
             ) == [
               {rows.s_interest.id, rows.t_interest.id},
               {rows.s_interest_late.id, rows.t_interest_late.id}
             ]

      %{false => keep, true => collapse} = preview.outcomes
      assert dec(keep.balance) == dec("1710.00")
      assert dec(collapse.balance) == dec("1702.50")

      assert anchor_line(keep, rows.s_anchor.id) ==
               {~D[2025-04-30], :source, dec("900.00"), dec("712.40"), dec("1612.40")}

      assert anchor_line(keep, rows.t_anchor.id) ==
               {~D[2025-05-31], :target, dec("800.00"), dec("900.00"), dec("1700.00")}

      record = merge!(ctx, false, preview)

      assert %MergeRecord{kind: :cash_account, actor_label: "synthetic-agent"} = record

      assert {record.source_id, record.target_id, record.portfolio_id, record.plan_digest} ==
               {ctx.source.id, ctx.target.id, ctx.portfolio.id, preview.plan_digest}

      assert record.manifest["choices"] == %{"collapse_key_equal" => false}

      assert balance(ctx.target) == dec("1710.00")
      refute Portfolios.get_cash_account(ctx.source.id)
      refute Repo.get(Transaction, rows.transfer.id)

      assert %{gross_amount: restated, cash_account_id: moved_to} =
               Repo.get!(Transaction, rows.s_anchor.id)

      assert {dec(restated), moved_to} == {dec("1612.40"), ctx.target.id}
      assert dec(Repo.get!(Transaction, rows.t_anchor.id).gross_amount) == dec("1700.00")
      assert Repo.get!(Transaction, rows.s_interest.id).cash_account_id == ctx.target.id

      assert daily(ctx.portfolio) == days
      assert DataVersion.current(basis) > version
    end

    # User story (§3, §12, §16 invariant 4):
    # As the operator who removes the bookings both accounts carry, whose
    # history came from an import,
    # I want the survivor's balance to be the one the preview stated and
    # every hash a removed row carried retired under the merge record,
    # so that no writer can book that row again and the set of known hashes
    # only grows.
    #
    # Acceptance criteria:
    # - The two key-equal source rows are deleted, their pairs stay, and the
    #   merged balance is 1702.50: the later collapsed interest is gone, the
    #   earlier one was absorbed by the source's anchor.
    # - Every hash held by a transaction or retired before is still held or
    #   retired. Each removed row's hash is retired under the merge's record,
    #   with reason internal_transfer or collapsed_duplicate (superseded by
    #   its paired target row); the deferred foreign key finds its record.
    # - Ledger.create_transaction/3 with a retired hash answers a changeset
    #   error on import_hash.
    test "removing the pairs lands on the other outcome and retires every removed hash", ctx do
      rows = cash_example!(ctx.source, ctx.target, hashes: true)
      held_before = held_or_retired()

      record = merge!(ctx, true)
      Repo.query!("SET CONSTRAINTS ALL IMMEDIATE")

      assert balance(ctx.target) == dec("1702.50")
      assert record.manifest["choices"] == %{"collapse_key_equal" => true}
      refute Repo.get(Transaction, rows.s_interest.id)
      refute Repo.get(Transaction, rows.s_interest_late.id)
      assert Repo.get(Transaction, rows.t_interest.id)

      assert MapSet.subset?(held_before, held_or_retired())
      retired = Repo.all(from(r in RetiredImportHash, where: r.merge_record_id == ^record.id))

      assert MapSet.new(
               retired,
               &{&1.former_transaction_id, &1.reason, &1.superseded_by_transaction_id}
             ) ==
               MapSet.new([
                 {rows.transfer.id, :internal_transfer, nil},
                 {rows.s_interest.id, :collapsed_duplicate, rows.t_interest.id},
                 {rows.s_interest_late.id, :collapsed_duplicate, rows.t_interest_late.id}
               ])

      again = %{
        portfolio_id: ctx.portfolio.id,
        cash_account_id: ctx.target.id,
        type: "deposit",
        date: ~D[2026-01-05],
        gross_amount: "1.00",
        currency_code: "EUR"
      }

      for %RetiredImportHash{import_hash: hash} <- retired do
        assert {:error, changeset} =
                 Ledger.create_transaction(Actor.import_session(), again, import_hash: hash)

        assert %{import_hash: ["was retired by a merge and cannot be booked again"]} =
                 errors_on(changeset)
      end
    end

    # User story (§3, §12):
    # As the agent reading a merge preview to the operator,
    # I want every row the merge would remove to say whether an import hash
    # is retired with it,
    # so that I can say which removals the next import still recognises.
    #
    # Acceptance criteria:
    # - Of an imported and a hand-booked transfer between the two accounts,
    #   and an imported and a hand-booked interest both accounts carry,
    #   retires_hash is true for the imported one and false for the other:
    #   among the internal transfers, the key-equal pairs and the rows the
    #   collapse deletes.
    test "the preview says which removed rows retire an import hash", ctx do
      %{source: s, target: t} = ctx

      book = fn account, attrs, hash ->
        import_row!(
          Map.merge(
            %{portfolio_id: ctx.portfolio.id, cash_account_id: account.id, currency_code: "EUR"},
            attrs
          ),
          hash
        )
      end

      [imported, typed] =
        for {hash, day} <- [{"cash-merge-import", ~D[2025-02-10]}, {nil, ~D[2025-02-11]}] do
          transfer = %{
            type: "cash_transfer",
            counter_cash_account_id: t.id,
            gross_amount: "20.00",
            date: day
          }

          interest = %{type: "interest", gross_amount: "12.40", date: day}
          book.(t, interest, nil)

          %{
            transfer: book.(s, transfer, hash && hash <> "-transfer").id,
            interest: book.(s, interest, hash).id
          }
        end

      preview = preview!(ctx)

      assert Enum.map(preview.internal_transfers, &{&1.id, &1.retires_hash}) ==
               [{imported.transfer, true}, {typed.transfer, false}]

      assert Enum.map(preview.key_equal_pairs, &{&1.source_transaction_id, &1.retires_hash}) ==
               [{imported.interest, true}, {typed.interest, false}]

      assert Map.new(preview.outcomes[true].deleted, &{&1.id, &1.retires_hash}) == %{
               imported.transfer => true,
               imported.interest => true,
               typed.transfer => false,
               typed.interest => false
             }
    end

    # User story (§8):
    # As the operator asked which bookings both accounts carry,
    # I want every booking paired with at most one twin,
    # so that a collapse never removes a booking that has no twin of its own.
    #
    # Acceptance criteria:
    # - Two deposits of 10.00 on the source and one on the target, all on one
    #   day, are one pair: the lower id of the two and the target's. With the
    #   collapse that one is gone and the target holds 20.00; without it all
    #   three stay and it holds 30.00.
    test "equal bookings pair one to one, lowest id first", ctx do
      for {collapse?, gone, held} <- [{true, 1, "20.00"}, {false, 0, "30.00"}] do
        [source, target] =
          for side <- ["source", "target"],
              do: cash!(ctx.portfolio, "Collapsed: #{collapse?}, #{side}")

        [first, _second, twin] =
          booked =
          for account <- [source, source, target],
              do: book!(ctx, account, "deposit", "10.00", ~D[2025-03-03]).id

        pair = %{ctx | source: source, target: target}
        preview = preview!(pair)

        assert Enum.map(
                 preview.key_equal_pairs,
                 &{&1.source_transaction_id, &1.target_transaction_id}
               ) == [{first, twin}]

        merge!(pair, collapse?, preview)
        kept = [target.id] |> rows_of() |> Enum.map(& &1.id) |> Enum.sort()

        assert {collapse?, kept, balance(target)} ==
                 {collapse?, Enum.drop(booked, gone), dec(held)}
      end
    end
  end

  describe "the cash identity (§7 step 6, §16 invariant 9)" do
    # User story:
    # As the operator merging two accounts that each carry balance anchors,
    # I want the merged account's balance on every day to be the sum of what
    # both accounts showed on that day,
    # so that no anchor erases the other account's history.
    #
    # Acceptance criteria:
    # - At every date either account has a row and today, the merged balance
    #   equals the fold of the source's kept rows plus the fold of the
    #   target's kept rows, each under its own pre-merge anchors: with
    #   anchors on either side, on both sides on one day, two anchors on one
    #   day, and a collapse with an anchor of either side after a collapsed
    #   source row.
    # - On a day where both accounts carry anchors, the target's last anchor
    #   holds the sum of both last anchors, and the others of that day are
    #   deleted.
    # - Equal anchors of one day are summed like any others: 500.00 on each
    #   side, with no booking shared, is no key-equal pair (§8), asks for no
    #   choice and leaves 1000.00.
    test "anchors on either side, on both sides on one day, and two on one day", ctx do
      cash_example!(ctx.source, ctx.target)
      book!(ctx, ctx.source, "deposit", "40.00", ~D[2025-09-01])
      book!(ctx, ctx.target, "deposit", "60.00", ~D[2025-09-02])
      s_fold_first = stated_balance!(ctx.source, "250.00", ~D[2025-09-30])
      s_fold_last = stated_balance!(ctx.source, "300.00", ~D[2025-09-30])
      t_fold_first = stated_balance!(ctx.target, "650.00", ~D[2025-09-30])
      t_fold_last = stated_balance!(ctx.target, "700.00", ~D[2025-09-30])
      book!(ctx, ctx.source, "interest", "3.00", ~D[2025-10-15])
      t_two_a = stated_balance!(ctx.target, "400.00", ~D[2025-10-31])
      t_two_b = stated_balance!(ctx.target, "450.00", ~D[2025-10-31])
      book!(ctx, ctx.target, "fee", "2.00", ~D[2025-11-03])

      oracle = daily_sums(ctx, [])
      merge!(ctx, false)

      assert merged_balances(ctx, Map.keys(oracle)) == oracle

      # The fold day: the target's last anchor holds 300.00 + 700.00, the
      # other three anchors of the day are gone.
      assert dec(Repo.get!(Transaction, t_fold_last.id).gross_amount) == dec("1000.00")
      refute Repo.get(Transaction, s_fold_first.id)
      refute Repo.get(Transaction, s_fold_last.id)
      refute Repo.get(Transaction, t_fold_first.id)

      # Two target anchors on one day, none of the source's: each is
      # restated by the source's end-of-day balance (300.00 + 3.00).
      assert dec(Repo.get!(Transaction, t_two_a.id).gross_amount) == dec("703.00")
      assert dec(Repo.get!(Transaction, t_two_b.id).gross_amount) == dec("753.00")
    end

    test "a collapse with an anchor of either side after a collapsed source row", ctx do
      rows = cash_example!(ctx.source, ctx.target)
      s_after = stated_balance!(ctx.source, "950.00", ~D[2025-08-31])
      t_after = stated_balance!(ctx.target, "820.00", ~D[2025-08-15])

      collapsed = [rows.s_interest.id, rows.s_interest_late.id]
      oracle = daily_sums(ctx, collapsed)
      merge!(ctx, true)

      assert merged_balances(ctx, Map.keys(oracle)) == oracle
      assert Repo.get!(Transaction, s_after.id).cash_account_id == ctx.target.id
      assert Repo.get(Transaction, t_after.id)
    end

    test "one balance both accounts state on one day is summed, never a pair", ctx do
      [folded, stated] =
        for account <- [ctx.source, ctx.target],
            do: stated_balance!(account, "500.00", ~D[2025-09-30])

      preview = preview!(ctx)
      assert {preview.key_equal_pairs, preview.choice_required} == {[], false}

      assert {:ok, _record, :applied} = try_merge(ctx, %{plan_digest: preview.plan_digest})

      assert dec(Repo.get!(Transaction, stated.id).gross_amount) == dec("1000.00")
      refute Repo.get(Transaction, folded.id)
    end

    # User story:
    # As the operator who fills both savings accounts from a third account,
    # I want the merge to go through and each of those transfers to stay,
    # now all into the survivor,
    # so that the survivor's balance is what both accounts showed.
    #
    # Acceptance criteria:
    # - Deposits of 500 on the target, 250 on the source and 300 on the
    #   giro account, which pays 40 to the target and 25 to the source: the
    #   merge applies, the survivor stands at 815 and the giro account at 235,
    #   and every day's balance is the sum of both accounts.
    test "transfers a third account paid in count on the survivor", ctx do
      giro = cash!(ctx.portfolio, "Giro")

      for {account, amount} <- [{ctx.target, "500.00"}, {ctx.source, "250.00"}, {giro, "300.00"}],
          do: book!(ctx, account, "deposit", amount, ~D[2025-01-02])

      cash_transfer!(ctx, giro, ctx.target, "40.00", ~D[2025-02-01])
      cash_transfer!(ctx, giro, ctx.source, "25.00", ~D[2025-03-01])

      oracle = daily_sums(ctx, [])
      merge!(ctx, false)

      assert {balance(ctx.target), balance(giro)} == {dec("815"), dec("235")}
      assert merged_balances(ctx, Map.keys(oracle)) == oracle
    end

    # User story:
    # As the operator whose performance history spans both accounts,
    # I want a collapse to change a day's external flow and the total value
    # by the collapsed rows alone, each such change listed in the preview,
    # so that a merge never rewrites my returns behind my back.
    #
    # Acceptance criteria:
    # - The performance walk's flows differ exactly by the listed changes: a
    #   collapsed deposit removes its flow on its day; a collapsed row
    #   before the source's anchors moves its amount into the residual of the
    #   first of them, on that anchor's day, and into no later one. Each
    #   change names the cash account it lands on.
    # - The values differ by the collapsed rows until the source's anchor
    #   restates them.
    test "with collapse, flows and values change by the collapsed rows alone", ctx do
      rows = cash_example!(ctx.source, ctx.target)
      s_deposit = book!(ctx, ctx.source, "deposit", "25.00", ~D[2025-02-20])
      book!(ctx, ctx.target, "deposit", "25.00", ~D[2025-02-20])
      stated_balance!(ctx.source, "890.00", ~D[2025-06-30])
      before = daily(ctx.portfolio)

      preview = preview!(ctx)
      changes = preview.outcomes[true].flow_changes

      # The deposit's flow leaves its day; as a row before the source's
      # anchors it also moves into the residual of the first, as the interest
      # does. The late interest has no anchor after it.
      assert MapSet.new(
               changes,
               &{&1.kind, &1.cash_account_id, &1.transaction_id, &1.date, dec(&1.change)}
             ) ==
               MapSet.new([
                 {:removed, ctx.source.id, s_deposit.id, ~D[2025-02-20], dec("-25.00")},
                 {:absorbed, ctx.source.id, rows.s_anchor.id, ~D[2025-04-30], dec("25.00")},
                 {:absorbed, ctx.source.id, rows.s_anchor.id, ~D[2025-04-30], dec("12.40")}
               ])

      merge!(ctx, true, preview)
      merged = daily(ctx.portfolio)

      assert flows(merged) == flows_after(before, changes)

      # Values: the deposit and the early interest are gone from 2025-02-20
      # and 2025-03-31 on, until the source's anchor on 2025-04-30 states
      # the balance again; the late interest (2025-07-31) stays gone.
      for {date, {_flow, value}} <- before do
        missing =
          cond do
            Date.compare(date, ~D[2025-02-20]) == :lt -> "0"
            Date.compare(date, ~D[2025-03-31]) == :lt -> "25.00"
            Date.compare(date, ~D[2025-04-30]) == :lt -> "37.40"
            Date.compare(date, ~D[2025-07-31]) == :lt -> "0"
            true -> "7.50"
          end

        {_flow, value_after} = merged[date]
        assert {date, value_after} == {date, dec(Decimal.sub(value, dec(missing)))}
      end
    end

    # User story:
    # As the operator collapsing a transfer the old account and the new one
    # both made to a third account,
    # I want the preview to say that the third account's later set balance
    # absorbs the removed transfer,
    # so that a collapse never moves a flow in my returns I was not shown.
    #
    # Acceptance criteria:
    # - The key-equal pair of the transfers names the third account; the pair
    #   of an interest both accounts carry names none.
    # - The collapse outcome lists an absorbed flow change naming the third
    #   account, its first anchor after the collapsed transfer, that anchor's
    #   date and the third account's leg of the transfer.
    # - After the apply, the performance walk's flows differ from before by
    #   exactly the listed changes.
    test "a collapsed transfer to a third account moves its leg into that account's later anchor",
         ctx do
      side = cash!(ctx.portfolio, "Side pocket")
      book!(ctx, ctx.source, "deposit", "400.00", ~D[2025-01-02])
      book!(ctx, ctx.target, "deposit", "500.00", ~D[2025-01-02])
      s_transfer = cash_transfer!(ctx, ctx.source, side, "50.00", ~D[2025-03-01])
      cash_transfer!(ctx, ctx.target, side, "50.00", ~D[2025-03-01])

      [s_interest, _t_interest] =
        for account <- [ctx.source, ctx.target],
            do: book!(ctx, account, "interest", "12.40", ~D[2025-03-31])

      side_anchor = stated_balance!(side, "100.00", ~D[2025-04-01])
      before = daily(ctx.portfolio)

      preview = preview!(ctx)

      assert Enum.map(
               preview.key_equal_pairs,
               &{&1.source_transaction_id, &1.third_cash_account_id}
             ) == [{s_transfer.id, side.id}, {s_interest.id, nil}]

      assert [absorbed] = changes = preview.outcomes[true].flow_changes

      assert {absorbed.kind, absorbed.cash_account_id, absorbed.transaction_id, absorbed.date,
              absorbed.collapsed_transaction_id, dec(absorbed.change)} ==
               {:absorbed, side.id, side_anchor.id, ~D[2025-04-01], s_transfer.id, dec("50.00")}

      merge!(ctx, true, preview)

      assert flows(daily(ctx.portfolio)) == flows_after(before, changes)
    end

    # User story (with R-006, #1512; §16 invariant 12, its note of
    # 2026-12-04):
    # As the operator collapsing trades both cash accounts settled, once
    # each,
    # I want the preview to say which position changes and by how much, as
    # the holdings read states it,
    # so that a collapse never moves a holding by a figure I was not shown.
    #
    # Acceptance criteria:
    # - The collapse outcome lists the depot and security of each collapsed
    #   trade with its quantity change: two buys of one position summed; a
    #   buy and a sale before a 2:1 split through that split, 6 and not the
    #   booking's 3; nothing for a buy dated tomorrow, which the holdings
    #   read does not count yet. Keeping both lists none.
    # - After the apply, each holding moved by exactly the change stated.
    test "a collapsed trade names the position it changes, as the holdings read moves", ctx do
      depot = depot!(ctx.portfolio, ctx.target, "Depot 1")
      day = ~D[2025-02-03]

      # {what is collapsed, bookings on each account, own bookings,
      #  split?, held before, the change stated, held after}
      rows = [
        {"two buys on two days", [{"buy", day}, {"buy", ~D[2025-02-10]}], [], false, "12", "-6",
         "6"},
        {"a buy before a split", [{"buy", day}], [], true, "12", "-6", "6"},
        {"a sale before a split", [{"sell", day}], ["10"], true, "8", "6", "14"},
        {"a buy dated tomorrow", [{"buy", Date.add(Clock.today(), 1)}], [], false, "0", nil, "0"}
      ]

      rows =
        for {label, pairs, own, split?, held, change, after_merge} <- rows do
          security = create_security!(name: "Synthetic #{label}", ticker: nil)

          for quantity <- own,
              do:
                import_trade!(
                  "buy",
                  {depot, ctx.target},
                  security,
                  {quantity, "40"},
                  ~D[2025-01-10]
                )

          for {type, date} <- pairs,
              cash <- [ctx.source, ctx.target],
              do: import_trade!(type, {depot, cash}, security, {"3", "40.00"}, date)

          if split?, do: split!(security, ~D[2025-03-01], {2, 1})
          {label, security, dec(held), change && dec(change), dec(after_merge)}
        end

      holdings = fn ->
        for {label, security, _, _, _} <- rows, do: {label, held(depot, security)}
      end

      assert holdings.() == for({label, _, held, _, _} <- rows, do: {label, held})

      preview = preview!(ctx)
      assert length(preview.key_equal_pairs) == 5
      assert preview.outcomes[false].positions == []

      assert Enum.sort(
               for(
                 position <- preview.outcomes[true].positions,
                 do:
                   {position.securities_account_id, position.security_id,
                    dec(position.quantity_change)}
               )
             ) ==
               Enum.sort(
                 for(
                   {_, security, _, change, _} <- rows,
                   change,
                   do: {depot.id, security.id, change}
                 )
               )

      merge!(ctx, true, preview)

      assert holdings.() == for({label, _, _, _, held} <- rows, do: {label, held})
    end

    # User story (#1689; ADR-0004, amendment of 2026-12-24):
    # As the operator folding an account that holds a booking dated ahead,
    # I want every balance of the preview and of the merge record to count it
    # from its date,
    # so that the preview states the balances my accounts show, and the balance
    # it announces is the one I read after the merge.
    #
    # Acceptance criteria:
    # - The source holds 400 and the target 500 today; 70 arrive on the source
    #   next month, and both send 50 to a third account then (a key-equal pair).
    # - The preview reads 400, 500 and 900 after, whichever choice is made, and
    #   the third account's balance does not move.
    # - After the merge the target reads 900 today, and on that day the 970 less
    #   the transfer that is left.
    test "a booking dated ahead is in no balance of the preview until its day", ctx do
      side = cash!(ctx.portfolio, "Side pocket")
      book!(ctx, ctx.source, "deposit", "400.00", ~D[2025-01-02])
      book!(ctx, ctx.target, "deposit", "500.00", ~D[2025-01-02])
      book!(ctx, side, "deposit", "30.00", ~D[2025-01-02])

      later = day(30)
      book!(ctx, ctx.source, "deposit", "70.00", later)
      for from <- [ctx.source, ctx.target], do: cash_transfer!(ctx, from, side, "50.00", later)

      preview = preview!(ctx)
      assert [_pair] = preview.key_equal_pairs

      assert {dec(preview.source.balance), dec(preview.target.balance)} ==
               {dec("400"), dec("500")}

      assert Map.new(preview.outcomes, fn {choice, o} -> {choice, dec(o.balance)} end) ==
               %{false => dec("900"), true => dec("900")}

      assert [%{balance_before: before, balance_after: after_collapse}] =
               preview.outcomes[true].other_accounts

      assert {dec(before), dec(after_collapse)} == {dec("30"), dec("30")}

      record = merge!(ctx, true, preview)

      assert dec(record.source_snapshot["balance"]) == dec("400")
      assert balance(ctx.target) == dec("900")
      assert dec(Ledger.cash_balances(as_of: later)[ctx.target.id]) == dec("920")
    end

    # User story (#1689; ADR-0004, amendment of 2026-12-24):
    # As the operator folding an account into one whose balance is set for a
    # day ahead,
    # I want that set balance to take in what the other account holds by then,
    # a booking dated ahead included,
    # so that the merged account reads the sum of both on that day too.
    #
    # Acceptance criteria:
    # - The source holds 400 and gets 70 in 30 days; the target's balance is
    #   set to 500 for the day 40 days ahead.
    # - The merge restates it as 500 + 470 = 970, and every day, the ones ahead
    #   included, reads the sum of what both accounts read before.
    test "a set balance dated ahead takes in what the other account holds by then", ctx do
      book!(ctx, ctx.source, "deposit", "400.00", ~D[2025-01-02])
      book!(ctx, ctx.source, "deposit", "70.00", day(30))
      anchor = stated_balance!(ctx.target, "500.00", day(40))

      oracle = daily_sums(ctx, [])
      merge!(ctx, false)

      assert dec(Repo.get!(Transaction, anchor.id).gross_amount) == dec("970")
      assert merged_balances(ctx, Map.keys(oracle)) == oracle
    end

    # User story (R-016, #1522; §16 invariant 9, its note of 2026-12-04):
    # As the operator collapsing a booking both cash accounts settled, where
    # a view holds its other leg and neither of the two accounts,
    # I want the preview to list the flow across that view's boundary the
    # collapse removes, at the booked value, as the depot and the security
    # merge list it,
    # so that a view's time-weighted return never moves without my seeing it.
    #
    # Acceptance criteria:
    # - The collapse outcome lists kind boundary_removed in EUR (valued_at
    #   booked_value) for that view, with the leg it names: a buy the
    #   source's cash account, the depot and the security, change -440, a
    #   sale likewise, change 440; a transfer to a third account the third
    #   account, change -100. Each is the only booking its merge collapses.
    # - The view's flow on the day moves by exactly that change with the
    #   apply: 880 to 440, -880 to -440, 200 to 100.
    test "a collapsed booking that straddles a view is a listed boundary flow", ctx do
      depot = depot!(ctx.portfolio, ctx.target, "Depot 1")
      reserve = cash!(ctx.portfolio, "Reserve")
      security = create_security!(name: "Synthetic View ETF", ticker: "SVEW")
      import_trade!("buy", {depot, ctx.target}, security, {"50", "80.00"}, ~D[2025-01-10])
      {bought_on, sold_on} = {~D[2025-07-01], ~D[2025-08-01]}
      trade! = &import_trade!(&1, {depot, &2}, security, {"5", "88.00"}, &3)
      held = view_over!([depot], [])

      # {what both accounts booked, its day, the booking, the view on its other
      #  leg, the legs listed for the source, the flow before, the change, the
      #  flow after}
      rows = [
        {"a buy", bought_on, &trade!.("buy", &1, &2), held, &{&1.id, depot.id, security.id},
         "880", "-440", "440"},
        {"a sale", sold_on, &trade!.("sell", &1, &2), held, &{&1.id, depot.id, security.id},
         "-880", "440", "-440"},
        {"a transfer", bought_on, &cash_transfer!(ctx, &1, reserve, "100.00", &2),
         view_over!([], [reserve]), fn _source -> {reserve.id, nil, nil} end, "200", "-100",
         "100"}
      ]

      for {label, day, book!, view, legs, before, change, after_merge} <- rows do
        [source, target] =
          for side <- ["source", "target"], do: cash!(ctx.portfolio, "#{label}, #{side}")

        [collapsed, _twin] = for account <- [source, target], do: book!.(account, day)
        assert {label, view_flow(view, day)} == {label, dec(before)}

        pair = %{ctx | source: source, target: target}
        preview = preview!(pair)

        listed =
          for line <- preview.outcomes[true].flow_changes, line.view_id == view.id do
            {line.kind, line.collapsed_transaction_id,
             {line.cash_account_id, line.securities_account_id, line.security_id}, line.date,
             dec(line.change), line.currency_code, line.valued_at}
          end

        assert {label, listed} ==
                 {label,
                  [
                    {:boundary_removed, collapsed.id, legs.(source), day, dec(change), "EUR",
                     :booked_value}
                  ]}

        merge!(pair, true, preview)
        assert {label, view_flow(view, day)} == {label, dec(after_merge)}
      end
    end
  end

  describe "journal, depots, buckets and names (§7 steps 5 and 7, §13, §16 invariant 11)" do
    # User story:
    # As the maintainer auditing a merge,
    # I want every row it moved, restated or deleted journaled exactly once,
    # the source's bucket links removed in one aggregate entry, its linked
    # depots re-pointed one by one, and nothing removed by a cascade,
    # so that the journal and the merge record reconstruct what happened.
    #
    # Acceptance criteria:
    # - Each moved, restated or deleted transaction has exactly one journal
    #   entry under the merge's actor; unchanged rows have none.
    # - The source's bucket links go in one cash_account_bucket_assignment
    #   entry; each linked depot has one securities_account update; the
    #   source one cash_account delete; the target one update carrying the
    #   former names; the record one merge_record create; each retired hash
    #   one retired_import_hash create — and nothing else is journaled.
    # - No row disappears that the manifest does not list.
    test "one entry per touched row, one per aggregate, nothing else", ctx do
      rows = cash_example!(ctx.source, ctx.target)
      bucket = bucket!("Long term")

      for account <- [ctx.source, ctx.target],
          do: :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), account, [bucket.id])

      depot = depot!(ctx.portfolio, ctx.source, "Broker depot")
      untouched = book!(ctx, ctx.target, "deposit", "1.00", ~D[2025-12-01])
      count_before = Repo.aggregate(Transaction, :count)
      mark = journal_mark()

      record = merge!(ctx, true)

      entries = entries_since(mark)
      assert Enum.all?(entries, &(&1.actor_label == "synthetic-agent"))

      %{"deleted" => deleted, "moved" => moved, "restated" => restated} =
        Map.new(record.manifest["transactions"], fn {what, lines} ->
          {what, Enum.map(lines, & &1["id"])}
        end)

      assert Enum.sort(deleted) ==
               Enum.sort([rows.transfer.id, rows.s_interest.id, rows.s_interest_late.id])

      assert moved != [] and rows.t_anchor.id in restated
      refute untouched.id in (moved ++ restated)

      # Every moved, restated or deleted row has its one entry, and no other
      # row has one: a moved source anchor is one row with one entry.
      assert Enum.sort(
               for(
                 %{resource_type: "transaction"} = entry <- entries,
                 do: {entry.resource_id, entry.operation}
               )
             ) ==
               Enum.sort(
                 for(id <- deleted, do: {to_string(id), :delete}) ++
                   for(id <- Enum.uniq(moved ++ restated), do: {to_string(id), :update})
               )

      assert Repo.aggregate(Transaction, :count) == count_before - length(deleted)

      # The example's rows carry no import hash, so nothing is retired here.
      assert entries
             |> Enum.reject(&(&1.resource_type == "transaction"))
             |> Enum.frequencies_by(&{&1.resource_type, &1.operation}) == %{
               {"cash_account_bucket_assignment", :update} => 1,
               {"securities_account", :update} => 1,
               {"cash_account", :delete} => 1,
               {"cash_account", :update} => 1,
               {"merge_record", :create} => 1
             }

      assert Repo.get!(SecuritiesAccount, depot.id).cash_account_id == ctx.target.id
      assert Buckets.cash_account_bucket_ids(ctx.target.id) == [bucket.id]
      assert record.manifest["securities_accounts"]["repointed"] == [depot.id]
      assert record.manifest["cash_account_buckets"]["removed"] == [bucket.id]
    end

    # User story:
    # As the operator whose next Portfolio Performance import still names
    # the merged-away account,
    # I want its name and its former names to become former names of the
    # survivor,
    # so that the import books onto the survivor.
    #
    # Acceptance criteria:
    # - The target's former names gain the source's name and former names, in
    #   that order, after its own. (Which names are skipped is
    #   account_names_test.exs, merge_names/2.)
    test "the source's names become former names of the target", ctx do
      {:ok, source} =
        Portfolios.update_cash_account(agent(), ctx.source, %{name: "Savings (older)"})

      {:ok, source} = Portfolios.update_cash_account(agent(), source, %{name: "Savings (old)"})
      assert source.former_names == ["Savings (older)"]
      book!(ctx, source, "deposit", "10.00", ~D[2025-01-02])

      preview = preview!(ctx)
      assert preview.former_names.after == ["Savings (old)", "Savings (older)"]
      merge!(ctx, false, preview)

      assert Portfolios.get_cash_account(ctx.target.id).former_names ==
               ["Savings (old)", "Savings (older)"]
    end
  end

  describe "the merge record (§12)" do
    # User story:
    # As the agent whose merge call timed out,
    # I want a retry of the same pair to answer the merge that happened, and
    # a merge of the same source into another account to be refused,
    # so that a retry never merges twice and never fails a completed merge.
    #
    # Acceptance criteria:
    # - A retry of a completed merge of the same pair answers the original
    #   record and journals nothing, whatever digest it carries.
    # - A merge of an already merged source into another target answers
    #   already_merged with the record, and writes nothing.
    test "a retry answers the original record; another target is already_merged", ctx do
      cash_example!(ctx.source, ctx.target)
      %{id: id} = record = merge!(ctx, false)
      other = %{ctx | target: cash!(ctx.portfolio, "Other")}
      consent = %{plan_digest: record.plan_digest, collapse_key_equal: false}
      before = fingerprint()

      assert {:ok, %MergeRecord{id: ^id}, :already_applied} = try_merge(ctx, consent)
      assert {:error, {:already_merged, %MergeRecord{id: ^id}}} = try_merge(other, consent)
      assert {:error, {:already_merged, %MergeRecord{id: ^id}}} = preview(other)

      assert fingerprint() == before
    end
  end

  describe "the cost a dropped transfer takes along (§5, amended 2027-01-01)" do
    # User story (#1506; N-29 of the security review of 2026-11-11, D-6):
    # As the operator folding one account into another,
    # I want every transfer the merge drops to state the fees and taxes
    # booked on it, before the merge and on its record,
    # so that a cost report that shrinks with the merge was announced, and
    # can be traced afterwards.
    #
    # Acceptance criteria:
    # - Each dropped transfer carries its fees and taxes, in the currency the
    #   cost report reads them in, whichever way the money went; one without
    #   a cost says 0, and a transfer to a third account, which moves, is not
    #   among them.
    # - Their sum is what the cost report loses across the merge, to the
    #   cent; the merged balance is the one both accounts had, because a
    #   transfer moves its amount alone.
    # - Nothing is booked in their place: no booking is created.
    # - The record's manifest holds the figures of each dropped transfer, and
    #   only of those.
    test "each dropped transfer states what leaves the cost report", ctx do
      %{source: s, target: t} = ctx
      third = cash!(ctx.portfolio, "Broker cash")
      book!(ctx, s, "deposit", "1000.00", ~D[2025-01-02])

      [out, back, free] =
        for {from, to, costs, day} <- [
              {s, t, %{fees: "1.50", taxes: "0.25"}, ~D[2025-02-01]},
              {t, s, %{fees: "0.40"}, ~D[2025-02-02]},
              {s, t, %{}, ~D[2025-02-03]}
            ],
            do: transfer!(ctx, from, to, costs, day)

      moved = transfer!(ctx, s, third, %{fees: "9.00"}, ~D[2025-02-04])
      kept = book!(ctx, s, "fee", "5.00", ~D[2025-02-05])

      before = costs_of(2025)
      balances = Decimal.add(balance(s), balance(t))
      preview = preview!(ctx)

      assert Enum.map(
               preview.internal_transfers,
               &{&1.id, dec(&1.fees), dec(&1.taxes), &1.currency_code}
             ) == [
               {out.id, dec("1.50"), dec("0.25"), "EUR"},
               {back.id, dec("0.40"), dec("0"), "EUR"},
               {free.id, dec("0"), dec("0"), "EUR"}
             ]

      assert [%{currency_code: "EUR", fees: fees, taxes: taxes}] =
               preview.internal_transfer_costs

      assert {dec(fees), dec(taxes)} == {dec("1.90"), dec("0.25")}

      mark = journal_mark()
      record = merge!(ctx, false, preview)

      assert costs_of(2025) == {
               dec(Decimal.sub(elem(before, 0), fees)),
               dec(Decimal.sub(elem(before, 1), taxes))
             }

      assert costs_of(2025) == {dec("14.00"), dec("0")}
      assert balance(t) == dec(balances)

      refute Enum.any?(
               entries_since(mark),
               &(&1.resource_type == "transaction" and &1.operation == :create)
             )

      for kept <- [moved, kept],
          do: assert(Repo.get(Transaction, kept.id).cash_account_id == t.id)

      assert Enum.map(
               record.manifest["transactions"]["deleted"],
               &Map.take(&1, ~w(id reason currency_code fees taxes))
             ) ==
               for(
                 {row, fees, taxes} <- [
                   {out, "1.5", "0.25"},
                   {back, "0.4", "0"},
                   {free, "0", "0"}
                 ],
                 do: %{
                   "id" => row.id,
                   "reason" => "internal_transfer",
                   "currency_code" => "EUR",
                   "fees" => fees,
                   "taxes" => taxes
                 }
               )
    end

    # User story (#1506):
    # As the operator who approved the cost the merge takes out of the
    # report,
    # I want a merge refused when that cost was corrected since,
    # so that I never confirm one figure and lose another.
    #
    # Acceptance criteria:
    # - A dropped transfer's fee or tax edited after the preview answers
    #   plan_changed; the fresh preview states the new figure; nothing is
    #   written, and the fresh digest merges.
    test "a cost corrected after the preview refuses the merge", ctx do
      transfer = transfer!(ctx, ctx.source, ctx.target, %{fees: "1.50"}, ~D[2025-02-01])

      for {edit, figures} <- [
            {%{fees: "2.50"}, {"2.5", "0"}},
            {%{taxes: "0.10"}, {"2.5", "0.1"}}
          ] do
        preview = preview!(ctx)
        {:ok, _} = Ledger.update_transaction(agent(), Repo.reload!(transfer), edit)
        before = fingerprint()

        assert {:error, {:plan_changed, fresh}} =
                 try_merge(ctx, %{plan_digest: preview.plan_digest})

        assert [%{fees: fees, taxes: taxes}] = fresh.internal_transfers
        assert {dec(fees), dec(taxes)} == {dec(elem(figures, 0)), dec(elem(figures, 1))}
        assert fingerprint() == before
      end

      assert %MergeRecord{} = merge!(ctx, nil)
    end

    test "an account pair without a transfer states no cost", ctx do
      assert %{internal_transfers: [], internal_transfer_costs: []} = preview!(ctx)
    end
  end

  describe "refusals and consent (§7 guards, §8, §10, §16 invariant 13)" do
    # User story (with #965; ADR-0054 §4):
    # As the operator about to merge the wrong pair,
    # I want every merge the guards forbid refused with a named reason before
    # anything is written,
    # so that a foreign-currency account, another liquidity role, other
    # buckets, the account itself or a vanished one can never be merged.
    #
    # Acceptance criteria:
    # - Each guard answers {:refused, guards} naming its code, on the preview
    #   and on the apply, and every table is unchanged.
    # - The bucket refusal names the source's and the target's buckets by
    #   their ids, never by a stored name.
    # - An unknown source answers not_found.
    test "each guard refuses with its code and writes nothing", ctx do
      cash_example!(ctx.source, ctx.target)
      bucket = bucket!("Short term")
      tagged = cash!(ctx.portfolio, "Fixed deposit")
      :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), tagged, [bucket.id])

      {:ok, credit} =
        Portfolios.update_cash_account(agent(), cash!(ctx.portfolio, "Credit line"), %{
          liquidity_role: "credit_line"
        })

      gone = cash!(ctx.portfolio, "Gone")
      {:ok, _} = Portfolios.delete_cash_account(Actor.owner_ui(), gone)

      cases = [
        {:same_account, ctx.source},
        {:currency_mismatch, cash!(ctx.portfolio, "Broker USD", "USD")},
        {:liquidity_role_mismatch, credit},
        {:buckets_mismatch, tagged},
        {:portfolio_mismatch, cash!(portfolio!("Elsewhere"), "Savings abroad")},
        {:not_live, gone}
      ]

      before = fingerprint()

      refused =
        for {code, target} <- cases, into: %{} do
          pair = %{ctx | target: target}

          assert {^code, {:error, {:refused, guards}}} = {code, preview(pair)}
          assert code in failed(guards), "preview #{code}: #{inspect(guards)}"

          assert {^code, {:error, {:refused, on_apply}}} =
                   {code,
                    try_merge(pair, %{plan_digest: "sha256:whatever", collapse_key_equal: false})}

          assert code in failed(on_apply), "apply #{code}: #{inspect(on_apply)}"
          {code, Enum.find(guards, &(&1.code == code)).detail}
        end

      assert refused.buckets_mismatch =~
               "the source account sits in no bucket and the target account in " <>
                 "the bucket ##{bucket.id}: view membership"

      refute refused.buckets_mismatch =~ bucket.name

      assert preview(%{ctx | source: gone}) == {:error, :not_found}
      assert fingerprint() == before
    end

    # User story:
    # As the operator who picks as the target an account an earlier merge
    # took away,
    # I want the refusal to name the account it went into,
    # so that I merge into the survivor instead.
    #
    # Acceptance criteria:
    # - The preview and the apply answer not_live, naming the survivor, and
    #   every table is unchanged.
    test "a target merged away names the account it went into", ctx do
      book!(ctx, ctx.source, "deposit", "40.00", ~D[2025-01-02])
      survivor = cash!(ctx.portfolio, "Savings (new)")
      merge!(%{ctx | source: ctx.target, target: survivor}, false)
      before = fingerprint()

      assert {:error, {:refused, guards}} = preview(ctx)
      assert %{code: :not_live, detail: detail} = Enum.find(guards, &(not &1.passed))
      assert detail =~ "(it was merged into cash account ##{survivor.id})"

      assert {:error, {:refused, [_same, %{code: :not_live, detail: ^detail}]}} =
               try_merge(ctx, %{plan_digest: "sha256:whatever", collapse_key_equal: false})

      assert fingerprint() == before
    end

    # User story:
    # As the operator who approved a preview an hour ago,
    # I want the merge refused when a booking of either account changed
    # since, with the fresh preview,
    # so that the figures applied are always the ones I approved.
    #
    # Acceptance criteria:
    # - An apply whose digest no longer matches answers {:plan_changed,
    #   fresh_preview} and writes nothing; the fresh preview's digest applies.
    # - Without a digest the apply answers {:invalid, :plan_digest, _}; with
    #   key-equal pairs and no collapse_key_equal it answers
    #   {:choice_required, :collapse_key_equal, pairs}; neither writes anything.
    test "a stale digest answers plan_changed with the fresh preview, and writes nothing", ctx do
      rows = cash_example!(ctx.source, ctx.target)
      preview = preview!(ctx)

      {:ok, _} = Ledger.update_transaction(agent(), rows.s_fee, %{gross_amount: "6.00"})
      before = fingerprint()

      assert {:error, {:plan_changed, fresh}} =
               try_merge(ctx, %{plan_digest: preview.plan_digest, collapse_key_equal: false})

      assert fresh.plan_digest != preview.plan_digest
      assert dec(fresh.outcomes[false].balance) == dec("1709.00")

      assert {:error, {:invalid, :plan_digest, _}} = try_merge(ctx, %{collapse_key_equal: false})

      assert {:error, {:choice_required, :collapse_key_equal, 2}} =
               try_merge(ctx, %{plan_digest: fresh.plan_digest})

      assert fingerprint() == before

      assert {:ok, _record, :applied} =
               try_merge(ctx, %{plan_digest: fresh.plan_digest, collapse_key_equal: false})
    end

    # User story (§10, its note of 2026-12-04; R-006, #1512; §16
    # invariant 13):
    # As the operator who approved a preview while the agent was still
    # correcting a booking,
    # I want the merge refused when a row behind it changed in a way the
    # preview shows no figure of,
    # so that my consent never covers a row I did not see in its current
    # state.
    #
    # Acceptance criteria:
    # - The edits: the price of a third account's buy of a collapsed
    #   security, which the position fold reads; the day of a source deposit;
    #   a row's updated_at alone. Each leaves the preview as it was but for
    #   the digest; each answers plan_changed and journals nothing.
    test "an edit that moves no figure the preview shows still answers plan_changed", ctx do
      depot = depot!(ctx.portfolio, ctx.target, "Depot 1")
      security = create_security!(name: "Synthetic Collapse ETF", ticker: "SCOL")
      deposit = book!(ctx, ctx.source, "deposit", "10.00", ~D[2025-02-01])

      for cash <- [ctx.source, ctx.target],
          do: import_trade!("buy", {depot, cash}, security, {"3", "40.00"}, ~D[2025-02-03])

      side = {depot, cash!(ctx.portfolio, "Side pocket")}
      side_buy = import_trade!("buy", side, security, {"3", "40.00"}, ~D[2025-02-20])

      for {edit, booking, change} <- [
            {"a third account's price", side_buy, %{price: "41.00"}},
            {"a booking's day", deposit, %{date: ~D[2025-02-02]}},
            {"updated_at alone", deposit, :touch}
          ] do
        preview = preview!(ctx)

        if change == :touch,
          do: touch!(Repo.reload!(booking)),
          else: {:ok, _} = Ledger.update_transaction(agent(), booking, change)

        mark = journal_mark()

        assert {^edit, {:error, {:plan_changed, fresh}}} =
                 {edit,
                  try_merge(ctx, %{plan_digest: preview.plan_digest, collapse_key_equal: true})}

        assert {edit, Map.delete(fresh, :plan_digest)} ==
                 {edit, Map.delete(preview, :plan_digest)}

        assert {edit, journal_mark()} == {edit, mark}
      end
    end

    # User story:
    # As the operator merging an account whose balance carries the fraction
    # of a trade booked without its amount,
    # I want the merge refused up front, naming the anchor it could not
    # store and the trade that makes it so,
    # so that the preview never promises a figure the ledger cannot hold
    # and the merge never fails after I confirmed it.
    #
    # Acceptance criteria:
    # - A buy on the source of 0.333333333333 shares at 3.333333 with no
    #   amount makes the source's balance -1.111110999998888889, so the
    #   target's later anchor of 100.00 would have to become
    #   98.888889000001111111, which the amount column (6 places) cannot
    #   hold.
    # - Preview and apply answer {:refused, guards} with
    #   unstorable_anchor, whose detail and anchors name the anchor and
    #   whose detail names the trade; every table is unchanged.
    # - With the trade's amount recorded, 1.111111, the anchor becomes
    #   98.888889, the six places the column has, and the same pair merges.
    test "an anchor restatement the amount column cannot hold is refused by name", ctx do
      depot = depot!(ctx.portfolio, ctx.source, "Savings plan depot")
      security = create_security!(name: "Synthetic Fraction Fund", ticker: nil)
      buy = fraction_buy!(depot, ctx.source, security, ~D[2025-01-10])
      anchor = stated_balance!(ctx.target, "100.00", ~D[2025-02-01])
      before = fingerprint()

      assert {:error, {:refused, guards}} = preview(ctx)

      assert :unstorable_anchor in failed(guards)
      failed_guard = Enum.find(guards, &(&1.code == :unstorable_anchor))
      assert [%{id: anchor_id, date: ~D[2025-02-01]}] = failed_guard.anchors
      assert anchor_id == anchor.id
      assert [%{id: booking_id, date: ~D[2025-01-10]}] = failed_guard.bookings
      assert booking_id == buy.id
      assert failed_guard.detail =~ "##{anchor.id}"
      assert failed_guard.detail =~ "##{buy.id}"
      assert failed_guard.detail =~ "98.888889000001111111"

      assert {:error, {:refused, guards}} =
               try_merge(ctx, %{plan_digest: "sha256:whatever"})

      assert :unstorable_anchor in failed(guards)
      assert fingerprint() == before

      {:ok, _} = Ledger.update_transaction(agent(), buy, %{gross_amount: "1.111111"})
      assert {:ok, preview} = preview(ctx)
      merge!(ctx, false, preview)
      assert dec(Repo.get!(Transaction, anchor.id).gross_amount) == dec("98.888889")
      assert balance(ctx.target) == dec("98.888889")
    end

    # User story:
    # As the operator told which bookings hold a merge back,
    # I want only those named whose fraction is in the balance a refused
    # anchor would take in,
    # so that recording the amounts the refusal asks for lets the merge
    # through.
    #
    # Acceptance criteria:
    # - Seven buys without an amount, 1.111110999998888889 each. The
    #   target's anchor of 2025-02-01 takes in the source's balance of that
    #   day: the refusal names the source's buy of 2025-01-10 and the one of
    #   the day itself. The source's anchor of 2025-04-01 takes in the
    #   target's: it names the target's buy of 2025-03-20.
    # - Neither errors.bookings nor the detail names a buy dated after the
    #   anchor, one on the anchor's own account, or one an earlier anchor of
    #   the other account already replaced.
    # - With the amounts of those three recorded and no other, the pair
    #   merges, and every day's balance is the sum of both accounts.
    test "the refusal names only the bookings whose fraction the anchor would take in", ctx do
      depot = depot!(ctx.portfolio, ctx.source, "Savings plan depot")
      fund = create_security!(name: "Synthetic Fraction Fund", ticker: nil)
      buy! = &fraction_buy!(depot, &1, fund, &2)

      s_replaced = buy!.(ctx.source, ~D[2024-12-05])
      stated_balance!(ctx.source, "500.00", ~D[2024-12-31])
      s_early = buy!.(ctx.source, ~D[2025-01-10])
      t_own = buy!.(ctx.target, ~D[2025-01-15])
      s_same_day = buy!.(ctx.source, ~D[2025-02-01])
      t_anchor = stated_balance!(ctx.target, "100.00", ~D[2025-02-01])
      s_later = buy!.(ctx.source, ~D[2025-03-10])
      t_early = buy!.(ctx.target, ~D[2025-03-20])
      s_anchor = stated_balance!(ctx.source, "50.00", ~D[2025-04-01])
      t_later = buy!.(ctx.target, ~D[2025-05-05])

      assert {:error, {:refused, guards}} = preview(ctx)

      refused = Enum.find(guards, &(&1.code == :unstorable_anchor))
      assert Enum.map(refused.anchors, & &1.id) == [t_anchor.id, s_anchor.id]

      assert Enum.map(refused.bookings, &{&1.id, &1.date, &1.cash_account_id}) == [
               {s_early.id, ~D[2025-01-10], ctx.source.id},
               {s_same_day.id, ~D[2025-02-01], ctx.source.id},
               {t_early.id, ~D[2025-03-20], ctx.target.id}
             ]

      for named <- [s_early, s_same_day, t_early],
          do: assert(refused.detail =~ ~r/##{named.id}\b/, "#{named.date} is not named")

      for other <- [s_replaced, t_own, s_later, t_later],
          do: refute(refused.detail =~ ~r/##{other.id}\b/, "#{other.date} is named")

      for named <- [s_early, s_same_day, t_early],
          do: {:ok, _} = Ledger.update_transaction(agent(), named, %{gross_amount: "1.11"})

      sums = daily_sums(ctx, [])
      merge!(ctx, false)
      assert merged_balances(ctx, Map.keys(sums)) == sums
    end

    # User story:
    # As the operator merging two accounts whose balances add up to more
    # than an amount can hold,
    # I want the refusal to say the sum is too large,
    # so that I look for the wrong balance and not for a trade without an
    # amount that does not exist.
    #
    # Acceptance criteria:
    # - 99,999,999,999,999.00 on the source and the target's anchor of
    #   100.00 would make it 100,000,000,000,099.00, 15 digits before the
    #   decimal point where the amount column holds 14: the detail names the
    #   anchor, the sum and that limit, and blames neither decimal places
    #   nor a trade; no booking is named, although the source also holds a
    #   buy without its amount, dated after the anchor.
    # - The same on a day both accounts carry an anchor.
    # - With such a buy before the anchor too, the detail says both, and the
    #   bookings name that buy alone.
    test "a sum too large for the amount column is refused as too large", ctx do
      depot = depot!(ctx.portfolio, ctx.source, "Savings plan depot")
      fund = create_security!(name: "Synthetic Fraction Fund", ticker: nil)
      buy! = &fraction_buy!(depot, ctx.source, fund, &1)

      refused = fn ->
        assert {:error, {:refused, guards}} = preview(ctx)

        assert failed(guards) == [:unstorable_anchor]
        Enum.find(guards, &(&1.code == :unstorable_anchor))
      end

      deposit = book!(ctx, ctx.source, "deposit", "99999999999999.00", ~D[2025-01-02])
      anchor = stated_balance!(ctx.target, "100.00", ~D[2025-02-01])
      buy!.(~D[2025-03-10])

      too_large = refused.()
      assert Enum.map(too_large.anchors, & &1.id) == [anchor.id]
      assert too_large.bookings == []
      assert too_large.detail =~ "##{anchor.id} on 2025-02-01 would hold 100000000000099.00"
      assert too_large.detail =~ "14 digits before the decimal point"
      refute too_large.detail =~ "places"
      refute too_large.detail =~ "trade"

      source_anchor = stated_balance!(ctx.source, "99999999999999.00", ~D[2025-02-01])
      folded = refused.()
      assert Enum.map(folded.anchors, & &1.id) == [anchor.id]
      assert {folded.bookings, folded.detail} == {[], too_large.detail}
      {:ok, _} = Ledger.delete_transaction(agent(), source_anchor)

      early = buy!.(~D[2025-01-10])
      both = refused.()
      assert Enum.map(both.bookings, & &1.id) == [early.id]
      assert both.detail =~ "14 digits before the decimal point"
      assert both.detail =~ "more places than the amount column's 6"

      {:ok, _} = Ledger.update_transaction(agent(), deposit, %{gross_amount: "9999.00"})
      {:ok, _} = Ledger.update_transaction(agent(), early, %{gross_amount: "1.11"})
      assert {:ok, _preview} = preview(ctx)
    end

    # User story (with #1159's flaw, on the collapse choice):
    # As the operator reading back an agent's merge of two accounts that
    # shared no booking,
    # I want the merge to need no choice and its record to hold none,
    # so that the record never claims a decision about equal bookings that
    # there was nothing to make.
    #
    # Acceptance criteria:
    # - Without key-equal pairs, choice_required is false and both outcomes
    #   are equal.
    # - An apply without collapse_key_equal, and one that sends true or false
    #   anyway, merges and records null in the manifest's choices. (With
    #   pairs, the worked example's two applies record the choice as given.)
    test "without key-equal pairs, no choice is required and none is recorded", ctx do
      for choice <- [%{}, %{collapse_key_equal: true}, %{collapse_key_equal: false}] do
        label = "Spare #{inspect(choice)}"

        pair = %{
          ctx
          | source: cash!(ctx.portfolio, "#{label} (old)"),
            target: cash!(ctx.portfolio, label)
        }

        book!(pair, pair.source, "deposit", "10.00", ~D[2025-01-02])
        book!(pair, pair.target, "deposit", "20.00", ~D[2025-01-02])

        preview = preview!(pair)
        refute preview.choice_required
        assert preview.outcomes[false] == preview.outcomes[true]

        assert {:ok, record, :applied} =
                 try_merge(pair, Map.put(choice, :plan_digest, preview.plan_digest))

        assert {choice, record.manifest["choices"], balance(pair.target)} ==
                 {choice, %{"collapse_key_equal" => nil}, dec("30.00")}
      end
    end
  end

  # --- the merge ----------------------------------------------------------------

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp preview(ctx), do: Lifecycle.preview_cash_merge(ctx.source.id, ctx.target.id)

  defp preview!(ctx) do
    {:ok, preview} = preview(ctx)
    preview
  end

  defp try_merge(ctx, consent),
    do: Lifecycle.merge_cash_account(agent(), ctx.source.id, ctx.target.id, consent)

  defp merge!(ctx, collapse?, preview \\ nil) do
    digest = (preview || preview!(ctx)).plan_digest

    {:ok, record, :applied} =
      try_merge(ctx, %{plan_digest: digest, collapse_key_equal: collapse?})

    record
  end

  # --- world ------------------------------------------------------------------

  defp book!(ctx, account, type, amount, date),
    do: book_cash!(%{portfolio: ctx.portfolio, cash: account}, type, amount, date)

  # A transfer of 10.00 with the costs booked on it.
  defp transfer!(ctx, from, to, costs, date) do
    book!(
      ctx,
      "cash_transfer",
      Map.merge(
        %{
          cash_account_id: from.id,
          counter_cash_account_id: to.id,
          gross_amount: "10.00",
          date: date
        },
        costs
      )
    )
  end

  # A buy without an amount: 0.333333333333 at 3.333333, so the balance
  # carries 1.111110999998888889, more places than an amount holds.
  defp fraction_buy!(depot, cash, fund, date),
    do: import_trade!("buy", {depot, cash}, fund, {"0.333333333333", "3.333333"}, date)

  # --- oracles ----------------------------------------------------------------

  # The sum of both accounts' balances at the end of every date either has a
  # row on, and today, from the ledger's own projection over the rows as they
  # stand before the merge, the collapsed source rows left out.
  defp daily_sums(ctx, collapsed_ids) do
    rows = Enum.reject(rows_of([ctx.source.id, ctx.target.id]), &(&1.id in collapsed_ids))
    dates = Enum.uniq([Clock.today() | Enum.map(rows, & &1.date)])

    Map.new(dates, fn date ->
      balances = balances_at(rows, date)
      {date, dec(Decimal.add(balances.(ctx.source.id), balances.(ctx.target.id)))}
    end)
  end

  # The fees and the taxes the cost report (GET /api/v1/costs) states for
  # `year`.
  defp costs_of(year) do
    case Enum.find(Costs.report(base_currency: "EUR").annual, &(&1.year == year)) do
      nil -> {dec("0"), dec("0")}
      %{fees_total: fees, taxes_total: taxes} -> {dec(fees), dec(taxes)}
    end
  end

  defp merged_balances(ctx, dates) do
    rows = rows_of([ctx.target.id])
    Map.new(dates, fn date -> {date, dec(balances_at(rows, date).(ctx.target.id))} end)
  end

  defp rows_of(ids) do
    Repo.all(
      from(t in Transaction,
        where: t.cash_account_id in ^ids or t.counter_cash_account_id in ^ids
      )
    )
  end

  defp balances_at(rows, date) do
    balances =
      rows |> Enum.filter(&(Date.compare(&1.date, date) != :gt)) |> Projection.cash_balances()

    &Map.get(balances, &1, dec("0"))
  end

  defp flows_after(days, changes) do
    Enum.reduce(changes, flows(days), fn %{date: date, change: change}, acc ->
      Map.update!(acc, date, &dec(Decimal.add(&1, change)))
    end)
  end

  defp anchor_line(outcome, id) do
    line = Enum.find(outcome.restated_anchors, &(&1.id == id))
    {line.date, line.side, dec(line.stated), dec(line.other_balance), dec(line.after)}
  end
end
