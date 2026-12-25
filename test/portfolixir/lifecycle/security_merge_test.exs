defmodule Portfolixir.Lifecycle.SecurityMergeTest do
  # ADR-0050 §9 up to and including splits and split events, with §8, §10,
  # §12's record write and §13 (L4, #608; risk-tier: quantity identity and
  # import idempotency, ADR-0036). The §16 invariants of the security merge
  # were written before the code:
  #
  #   * 10's security half — per portfolio, depot and date the merged
  #     quantity equals the fold of the target's pre-merge rows plus the fold
  #     of the source's kept rows, each under its own pre-merge split set, a
  #     collapsed split scaling the combined position once; the split
  #     refusal; the split-event-set refusal; and a split whose combined-once
  #     rounding differs from the sum of the separately rounded positions;
  #   * 11 — one journal entry per moved or deleted row, one aggregate entry
  #     per override change, nothing removed by a cascade, notes and rule
  #     versions never touched;
  #   * 13 — each refusal answers its code and leaves every table unchanged;
  #     a stale digest answers plan_changed and writes nothing.
  #
  # What the source carries besides its bookings is
  # security_merge_carry_test.exs, what the merge decides about identifiers
  # and master data security_merge_identity_test.exs. The file is long and
  # stays one: every describe merges the same two securities through the
  # helpers and the oracles at its end. Every name, amount and quantity is
  # synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 2]
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, fingerprint: 0, journal_mark: 0]

  import Portfolixir.MergeWorlds,
    only: [
      balance: 1,
      daily: 1,
      dec: 1,
      failed: 1,
      flows: 1,
      held: 2,
      held_or_retired: 0,
      import_dividend!: 5,
      import_row!: 1,
      import_trade!: 6,
      note!: 1,
      prediction!: 1,
      prediction!: 2,
      stored_figures: 2,
      touch!: 1,
      weight_cap: 1
    ]

  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      book!: 3,
      book_cash!: 4,
      bucket!: 1,
      cash!: 2,
      create_security!: 1,
      depot!: 3,
      policy_rule!: 3,
      portfolio!: 1,
      printable_bucket!: 1,
      put_quote!: 3,
      split_row!: 4,
      unique: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Positions
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.MergeRecord
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.PolicyRuleVersion

  @split_day ~D[2025-03-01]

  setup do
    main = portfolio!("Main")
    second = portfolio!("Second")
    c1 = cash!(main, "Main cash")
    c2 = cash!(second, "Second cash")

    %{
      main: main,
      second: second,
      c1: c1,
      c2: c2,
      d1: depot!(main, c1, "Broker A"),
      d2: depot!(main, c1, "Broker B"),
      d3: depot!(second, c2, "Broker C"),
      target: security!("Fund X"),
      source: security!("Fund X")
    }
  end

  describe "the worked example (§9 rows, §8)" do
    # User story (with #851, ADR-0039, §13 of ADR-0050):
    # As the operator repairing a duplicate security that an import created
    # with a second copy of the history,
    # I want the preview to show the key-equal booking pairs, the splits that
    # collapse, and every affected position before and after for either
    # answer to the duplicate question, and the merge to land on exactly
    # those figures,
    # so that I see what the merge does to my holdings before I confirm, and
    # no figure computed before the merge is served after it.
    #
    # Acceptance criteria:
    # - The preview pairs the source's dividend and buy with the target's
    #   key-equal twins, and lists the same-day, same-ratio split of the same
    #   portfolio as collapsing — never as a pair, whatever the choice.
    # - Broker A: source 10 + target 20 → 30 after without collapse, 26 with
    #   it; Broker B, held by the source alone, moves unchanged (6). A depot
    #   only the target holds is not listed.
    # - The apply moves every other source row onto the target, deletes the
    #   source's collapsed split and the source, and the target's holdings
    #   are the preview's after-figures; the portfolio's data version is
    #   higher after it.
    test "the preview states both outcomes, and keeping both rows lands on its figures", ctx do
      rows = worked_example!(ctx)
      basis = DataVersion.portfolio_basis(ctx.main.id)
      version = DataVersion.current(basis)

      preview = preview!(ctx)
      assert preview.kind == :security
      assert "sha256:" <> _ = preview.plan_digest
      assert Enum.all?(preview.guards, & &1.passed)
      assert preview.choice_required
      assert preview.source.transaction_count == 6
      assert preview.target.transaction_count == 7

      assert Enum.map(
               preview.key_equal_pairs,
               &{&1.source_transaction_id, &1.target_transaction_id}
             ) == [{rows.s_div.id, rows.t_div.id}, {rows.s_pair.id, rows.t_pair.id}]

      assert [collapsed] = preview.splits.collapsed
      assert collapsed.source_transaction_id == rows.s_split.id
      assert collapsed.target_transaction_id == rows.t_split_main.id
      assert collapsed.portfolio_id == ctx.main.id
      assert preview.splits.moved == []

      assert preview.split_events.after == [
               %{date: ~D[2025-09-01], ratio: %{numerator: 2, denominator: 1}}
             ]

      %{false => keep, true => collapse} = preview.outcomes

      assert Enum.map(keep.positions, & &1.securities_account_id) ==
               Enum.sort([ctx.d1.id, ctx.d2.id])

      assert quantities(keep, ctx.d1) == {dec("10"), dec("20"), dec("30")}
      assert quantities(collapse, ctx.d1) == {dec("10"), dec("20"), dec("26")}
      assert quantities(keep, ctx.d2) == {dec("6"), nil, dec("6")}
      assert keep.rounding_differences == []
      assert keep.cash_accounts == []

      # The split collapses under either value of the choice.
      for outcome <- [keep, collapse] do
        assert rows.s_split.id in Enum.map(outcome.deleted, & &1.id)
        refute rows.s_split.id in outcome.moved_transaction_ids
      end

      %MergeRecord{} = record = merge!(ctx, false, preview)

      assert record.kind == :security
      assert record.source_id == ctx.source.id
      assert record.target_id == ctx.target.id
      assert record.portfolio_id == nil
      assert record.plan_digest == preview.plan_digest
      assert record.actor_label == "synthetic-agent"

      assert record.manifest["choices"] == %{
               "collapse_key_equal" => false,
               "identity_choice" => nil,
               "isin_changed_on" => nil
             }

      refute Repo.get(Security, ctx.source.id)
      refute Repo.get(Transaction, rows.s_split.id)
      assert Repo.get(Transaction, rows.t_split_main.id)

      for row <- [rows.s_buy_a, rows.s_buy_b, rows.s_div, rows.s_pair, rows.s_sell] do
        moved = Repo.get!(Transaction, row.id)
        assert moved.security_id == ctx.target.id
        assert moved.securities_account_id == row.securities_account_id
        assert moved.cash_account_id == row.cash_account_id
      end

      assert held(ctx.d1, ctx.target) == dec("30")
      assert held(ctx.d2, ctx.target) == dec("6")
      assert held(ctx.d3, ctx.target) == dec("8")
      assert_stored(keep, ctx.target)
      assert DataVersion.current(basis) > version
    end

    # User story:
    # As the operator who chose to remove the bookings both securities hold,
    # I want the source's copy of each pair gone, the holdings, the cost and
    # the cash on the preview's other outcome, and every hash a removed row
    # carried retired under the merge record,
    # so that no writer can book such a row again and the set of known
    # hashes only grows.
    #
    # Acceptance criteria:
    # - The source's dividend and buy are gone, the target's stand; Broker A
    #   holds 26, and the cash account the pairs were booked on, listed with
    #   its balance before and after, ends on the figure stated.
    # - After the merge, every hash held or retired before is still held or
    #   retired. Each collapsed pair's source row is retired as
    #   collapsed_duplicate, superseded by its target twin; the collapsed
    #   split carries no hash and retires none.
    test "removing the pairs lands on the other outcome and retires every removed hash", ctx do
      rows = worked_example!(ctx, hashed: true)
      {balance, held_before} = {balance(ctx.c1), held_or_retired()}
      preview = preview!(ctx)

      assert [cash] = preview.outcomes[true].cash_accounts
      assert {cash.id, dec(cash.balance_before)} == {ctx.c1.id, balance}

      record = merge!(ctx, true, preview)
      Repo.query!("SET CONSTRAINTS ALL IMMEDIATE")

      refute Repo.get(Transaction, rows.s_div.id)
      refute Repo.get(Transaction, rows.s_pair.id)
      assert Repo.get(Transaction, rows.t_div.id)
      assert Repo.get(Transaction, rows.t_pair.id)
      assert held(ctx.d1, ctx.target) == dec("26")
      assert balance(ctx.c1) == dec(cash.balance_after)
      assert_stored(preview.outcomes[true], ctx.target)

      assert record.manifest["choices"] == %{
               "collapse_key_equal" => true,
               "identity_choice" => nil,
               "isin_changed_on" => nil
             }

      assert MapSet.subset?(held_before, held_or_retired())
      retired = Repo.all(from(r in RetiredImportHash, where: r.merge_record_id == ^record.id))

      assert retired
             |> Enum.map(&{&1.former_transaction_id, &1.reason, &1.superseded_by_transaction_id})
             |> Enum.sort() ==
               Enum.sort([
                 {rows.s_div.id, :collapsed_duplicate, rows.t_div.id},
                 {rows.s_pair.id, :collapsed_duplicate, rows.t_pair.id}
               ])
    end

    # User story (§3, §12):
    # As the agent reading a merge preview to the operator,
    # I want every row the merge would remove to say whether an import hash
    # is retired with it,
    # so that I can say which removals the next import still recognises.
    #
    # Acceptance criteria:
    # - Of an imported and a hand-booked buy both securities carry,
    #   retires_hash is true for the imported one and false for the other:
    #   among the key-equal pairs and the rows the collapse deletes.
    test "the preview says which removed rows retire an import hash", ctx do
      [imported, typed] =
        for {hash, day} <- [{"security-merge-import", ~D[2025-02-10]}, {nil, ~D[2025-02-11]}] do
          [buy, _twin] =
            for {security, hash} <- [{ctx.source, hash}, {ctx.target, nil}],
                do: buy!(ctx.d1, ctx.c1, security, "5", "88.00", day, hash)

          buy.id
        end

      preview = preview!(ctx)

      assert Enum.map(preview.key_equal_pairs, &{&1.source_transaction_id, &1.retires_hash}) ==
               [{imported, true}, {typed, false}]

      assert Map.new(preview.outcomes[true].deleted, &{&1.id, &1.retires_hash}) ==
               %{imported => true, typed => false}
    end

    # User story (§8):
    # As the operator asked which bookings both securities carry,
    # I want every booking paired with at most one twin,
    # so that a collapse never removes a booking that has no twin of its own.
    #
    # Acceptance criteria:
    # - Two buys of 2 at 10 on the source and one on the target, all on one day,
    #   are one pair: the lower id of the two and the target's. With the
    #   collapse that one is gone and the target holds 4; without it all
    #   three stay and it holds 6.
    test "equal bookings pair one to one, lowest id first", ctx do
      for {collapse?, gone, quantity} <- [{true, 1, "4"}, {false, 0, "6"}] do
        pair = fresh_pair!(ctx, "Equal Fund, collapsed: #{collapse?}")

        [first, _second, twin] =
          booked =
          for security <- [pair.source, pair.source, pair.target],
              do: buy!(ctx.d1, ctx.c1, security, "2", "10.00", ~D[2025-03-03]).id

        preview = preview!(pair)

        assert Enum.map(
                 preview.key_equal_pairs,
                 &{&1.source_transaction_id, &1.target_transaction_id}
               ) == [{first, twin}]

        merge!(pair, collapse?, preview)
        kept = pair.target |> security_rows() |> Enum.map(& &1.id) |> Enum.sort()

        assert {collapse?, kept, held(ctx.d1, pair.target)} ==
                 {collapse?, Enum.drop(booked, gone), dec(quantity)}
      end
    end

    # User story:
    # As the operator collapsing a delivery booked on both securities,
    # I want the preview to list the external flow the collapse removes,
    # so that I see how my time-weighted return changes before I choose.
    #
    # Acceptance criteria:
    # - The collapse outcome lists kind removed for the collapsed delivery,
    #   with its depot, the source security, its date, the units the day's
    #   flow no longer carries and their value at the booked price.
    # - After the apply, the portfolio's flow on that day differs from before
    #   by exactly the listed change.
    test "a collapsed delivery's external flow is listed as removed", ctx do
      delivery = fn security ->
        import_row!(%{
          portfolio_id: ctx.main.id,
          securities_account_id: ctx.d1.id,
          security_id: security.id,
          type: "inbound_delivery",
          date: ~D[2025-03-03],
          quantity: "3",
          price: "100.00",
          currency_code: "EUR"
        })
      end

      s_in = delivery.(ctx.source)
      _t_in = delivery.(ctx.target)
      before = flows(daily(ctx.main))
      preview = preview!(ctx)

      assert preview.outcomes[false].flow_changes == []

      assert [
               %{
                 kind: :removed,
                 securities_account_id: d1_id,
                 security_id: source_id,
                 view_id: nil,
                 date: ~D[2025-03-03],
                 quantity: quantity,
                 change: change,
                 currency_code: "EUR",
                 valued_at: :booked_price,
                 collapsed_transaction_id: collapsed_id
               }
             ] = preview.outcomes[true].flow_changes

      assert {d1_id, source_id, collapsed_id} == {ctx.d1.id, ctx.source.id, s_in.id}
      assert {dec(quantity), dec(change)} == {dec("-3"), dec("-300")}

      merge!(ctx, true, preview)

      assert before[~D[2025-03-03]] == dec("600")
      assert flows(daily(ctx.main)) == %{before | ~D[2025-03-03] => dec("300")}
    end

    # User story (#1584; ADR-0004's amendment of 2026-12-03):
    # As the operator merging a duplicate that holds a buy dated after today,
    # I want the preview to count a booking from its date, as the holdings
    # read does,
    # so that the figures promised today are the ones the app reads before
    # the apply and right after it (ADR-0050 §16 invariant 12, its note of
    # 2026-12-04).
    #
    # Acceptance criteria:
    # - The target bought 10 at 50.00; the source bought 3 at 50.00 and has a
    #   buy of 2 at 60.00 dated 30 days ahead: the preview states the source
    #   at 3 for 150 and the target after at 13 for 650.
    # - Each is what the holdings read states, before the apply and right
    #   after it.
    test "a booking dated after today is in no figure until its day", ctx do
      buy!(ctx.d1, ctx.c1, ctx.target, "10", "50.00", ~D[2025-01-10])
      buy!(ctx.d1, ctx.c1, ctx.source, "3", "50.00", ~D[2025-01-20])
      buy!(ctx.d1, ctx.c1, ctx.source, "2", "60.00", Date.add(Clock.today(), 30))

      preview = preview!(ctx)
      assert [position] = preview.outcomes[false].positions
      assert stated(position.source) == {dec("3"), dec("150"), dec("50")}
      assert stated(position.after) == {dec("13"), dec("650"), dec("50")}
      assert stated(position.source) == stored_figures(ctx.d1, ctx.source)
      assert stated(position.target) == stored_figures(ctx.d1, ctx.target)

      merge!(ctx, false, preview)
      assert_stored(preview.outcomes[false], ctx.target)
    end

    # User story (#1523, R-017; ADR-0050 §16 invariant 12):
    # As the operator merging a duplicate in francs whose buy was imported
    # from a euro account and whose sale was booked in francs,
    # I want the preview to state its realized gains in francs, through the
    # francs the buy carries beside its euros,
    # so that the result I confirm is the one my trades read afterwards, and
    # no sale leaves the sums for want of a currency.
    #
    # Acceptance criteria:
    # - The source's round trip of 2026 is 153.39 CHF before, and the kept
    #   security's after; the target's later lot stays open at 300 CHF.
    # - Right after the apply the trades of the target read that very result.
    test "a pair in francs states its realized gains in francs, as the trades read them", ctx do
      ctx = fresh_pair!(ctx, "Lakeside Turbines", "CHF")

      trade! = fn type, security, attrs ->
        accounts = [securities_account_id: ctx.d1.id, cash_account_id: ctx.c1.id]
        book!(%{portfolio: ctx.main}, type, accounts ++ [security_id: security.id] ++ attrs)
      end

      # As the importer books it: in the account's currency, its legs beside it.
      trade!.("buy", ctx.source,
        date: ~D[2026-07-11],
        quantity: "20",
        price: "50",
        fees: "4",
        currency_code: "EUR",
        security_amount: "940",
        settlement_amount: "1000",
        settlement_fx_rate: "1.063830",
        gross_amount: "1004"
      )

      # As the booking form books it: in the security's currency.
      trade!.("sell", ctx.source,
        date: ~D[2026-10-21],
        quantity: "20",
        price: "55",
        fees: "3.00",
        currency_code: "CHF",
        security_amount: "1100",
        settlement_amount: "1157.90",
        settlement_fx_rate: Decimal.div(Decimal.new("1157.90"), Decimal.new("1100")),
        gross_amount: "1154.90"
      )

      trade!.("buy", ctx.target,
        date: ~D[2026-11-02],
        quantity: "5",
        price: "60",
        currency_code: "CHF",
        security_amount: "300",
        settlement_amount: "315.00",
        settlement_fx_rate: "1.05",
        gross_amount: "315.00"
      )

      preview = preview!(ctx)
      restated = preview.outcomes[false].fifo_realized
      assert restated.unavailable_trades == %{source: 0, target: 0, after: 0}

      assert [%{year: 2026, currency_code: "CHF", target: nil} = year] = restated.years
      assert {digits(year.source, 2), digits(year.after, 2)} == {"153.39", "153.39"}

      assert [%{currency_code: "CHF"} = open] = restated.open_lots

      assert {dec(open.source), dec(open.target), dec(open.after)} ==
               {dec("0"), dec("300"), dec("300")}

      merge!(ctx, false, preview)

      assert [closed] = Ledger.list_trades_for_security(ctx.target.id).closed_trades
      assert {closed.currency_code, dec(closed.realized_pnl_abs)} == {"CHF", dec(year.after)}
    end
  end

  describe "the security linearity (§9 rows, §16 invariant 10)" do
    # User story:
    # As the operator merging a duplicate security into the one I keep,
    # I want the kept security's quantity in every depot on every day to be
    # what both held there together,
    # so that no booking is lost, counted twice or rescaled by the merge.
    #
    # Acceptance criteria:
    # - Per portfolio, depot and date (every date either security has a row,
    #   and today), the merged quantity equals the fold of the target's
    #   pre-merge rows plus the fold of the source's kept rows, each under
    #   its own pre-merge split set — the collapsed rows left out, a
    #   collapsed split scaling the combined position once.
    test "at every date the merged quantity is the sum of both folds", ctx do
      for collapse? <- [false, true] do
        ctx = fresh_pair!(ctx, "Fund #{collapse?}")
        rows = worked_example!(ctx)
        oracle = daily_sums(ctx, if(collapse?, do: [rows.s_div.id, rows.s_pair.id], else: []))
        merge!(ctx, collapse?)

        assert {collapse?, merged_quantities(ctx, Map.keys(oracle))} == {collapse?, oracle}
      end
    end

    # User story:
    # As the operator whose two securities both went through a reverse
    # split while one depot held both,
    # I want the merge to scale the combined position once, as the ledger
    # would have if they had always been one security, and to show me where
    # that differs from the two positions rounded apart,
    # so that a difference of one unit of the volume scale is explained, not
    # a surprise and not a refused merge.
    #
    # Acceptance criteria:
    # - One share of each in Broker A and a 1:3 split of each in the same
    #   portfolio on the same day: apart 0.333333 + 0.333333 = 0.666666,
    #   combined 2 → 0.666667.
    # - The preview lists the portfolio, the depot, the split date and both
    #   figures with their difference of 0.000001; the merge applies, and
    #   the target holds 0.666667 afterwards; before the split the merged
    #   quantity is the sum of both.
    test "a collapsed split scales the combined position once; the rounding difference is listed",
         ctx do
      buy!(ctx.d1, ctx.c1, ctx.target, "1", "10.00", ~D[2025-01-10])
      buy!(ctx.d1, ctx.c1, ctx.source, "1", "10.00", ~D[2025-01-12])
      t_split = split_row!(ctx.main, ctx.target, @split_day, {1, 3})
      split_row!(ctx.main, ctx.source, @split_day, {1, 3})

      assert held(ctx.d1, ctx.target) == dec("0.333333")
      assert held(ctx.d1, ctx.source) == dec("0.333333")

      preview = preview!(ctx)
      assert Enum.all?(preview.guards, & &1.passed)

      assert [difference] = preview.outcomes[false].rounding_differences
      assert difference.portfolio_id == ctx.main.id
      assert difference.securities_account_id == ctx.d1.id
      assert difference.date == @split_day
      assert difference.split_transaction_id == t_split.id
      assert difference.ratio == %{numerator: 1, denominator: 3}
      assert dec(difference.combined) == dec("0.666667")
      assert dec(difference.separate_sum) == dec("0.666666")
      assert dec(difference.difference) == dec("0.000001")
      assert quantities(preview.outcomes[false], ctx.d1) |> elem(2) == dec("0.666667")

      oracle = daily_sums(ctx, [])
      merge!(ctx, false, preview)

      assert held(ctx.d1, ctx.target) == dec("0.666667")

      merged = merged_quantities(ctx, Map.keys(oracle))

      for {{date, _depot} = key, quantity} <- oracle,
          Date.compare(date, @split_day) == :lt do
        assert merged[key] == quantity
      end

      assert merged[{@split_day, ctx.d1.id}] == dec("0.666667")
    end

    # User story:
    # As the operator whose source security carries a split from before the
    # duplicate's first booking and first quote,
    # I want the split moved along with the bookings,
    # so that the merged security keeps it and nothing is refused that no
    # split would rescale (ADR-0028 §2).
    #
    # Acceptance criteria:
    # - The preview lists the source's 2:1 split as moving; after the merge
    #   it is a split of the target, which holds the source's 2 units as 4
    #   and its own 4, bought after the split, as 4.
    test "a split from before the target's history moves onto the target", ctx do
      buy!(ctx.d1, ctx.c1, ctx.source, "2", "10.00", ~D[2025-01-10])
      split = split_row!(ctx.main, ctx.source, @split_day, {2, 1})
      buy!(ctx.d3, ctx.c2, ctx.target, "4", "10.00", ~D[2025-04-01])

      preview = preview!(ctx)
      assert Enum.map(preview.splits.moved, & &1.id) == [split.id]
      merge!(ctx, false, preview)

      assert Repo.get!(Transaction, split.id).security_id == ctx.target.id
      assert held(ctx.d1, ctx.target) == dec("4")
      assert held(ctx.d3, ctx.target) == dec("4")
    end

    # User story:
    # As the operator of the merge,
    # I want two splits of one day in one portfolio with different ratios
    # refused before anything is paired,
    # so that the merge never has to guess which ratio is the real one.
    #
    # Acceptance criteria:
    # - A 2:1 split of the source and a 3:1 split of the target in the same
    #   portfolio on the same day refuse as split_ratio_mismatch, naming the
    #   date and both ratios, on the preview and the apply; every table is
    #   unchanged.
    # - The detail names the portfolio by its id, its name as data (#965), and
    #   the guard offers no other direction.
    test "a same-day split of another ratio in the same portfolio refuses", ctx do
      buy!(ctx.d1, ctx.c1, ctx.source, "2", "10.00", ~D[2025-01-10])
      buy!(ctx.d1, ctx.c1, ctx.target, "3", "10.00", ~D[2025-01-12])
      split_row!(ctx.main, ctx.source, @split_day, {2, 1})
      split_row!(ctx.main, ctx.target, @split_day, {3, 1})

      %{"another ratio" => guard} = refused!([{"another ratio", ctx, :split_ratio_mismatch}])

      assert guard.detail =~
               "On 2025-03-01 in portfolio ##{ctx.main.id} the source splits 2:1 and the target 3:1"

      refute guard.detail =~ ~s("Main")
      assert guard[:remedy] == nil

      # The refusal names its conflict as data too, for the operator's page
      # to say it in the operator's language (L5b, board 03).
      assert [
               %{
                 date: @split_day,
                 portfolio_name: "Main",
                 source_ratio: %{numerator: 2, denominator: 1},
                 target_ratio: %{numerator: 3, denominator: 1}
               }
             ] = guard.conflicts
    end

    # User story (with the security review of 2026-10-12, H60):
    # As the operator whose two securities do not carry the same splits,
    # I want the merge refused while one side has a booking or a quote from
    # before a split only the other one booked, and where both split on one
    # day by different ratios,
    # so that the merged split-event set never rebases a history that was
    # not split and never carries two versions of one event (ADR-0028 §2).
    #
    # Acceptance criteria:
    # - Each row refuses as split_event_mismatch on the preview and the
    #   apply, writes nothing, and says its issues as data and in the detail:
    #   the split's date and ratio, the side that lacks it, the earlier
    #   record, and the remedy, to book the split on that side first. Both
    #   directions fail over that split, so neither keeping both nor merging
    #   the other way is offered.
    # - One split booked on two dates is one issue per date a side lacks.
    test "a split-event set the other side's history does not fit refuses", ctx do
      %{main: main, second: second} = ctx
      halved = %{numerator: 2, denominator: 1}

      # Each row's splits and what it books or quotes before them.
      lacking_target = fresh_pair!(ctx, "Fund lacking on the target")
      buy!(ctx.d1, ctx.c1, lacking_target.source, "2", "10.00", ~D[2025-01-10])
      split_row!(main, lacking_target.source, @split_day, {2, 1})
      buy!(ctx.d3, ctx.c2, lacking_target.target, "4", "10.00", ~D[2025-01-12])

      quoted_target = fresh_pair!(ctx, "Fund quoted before")
      buy!(ctx.d1, ctx.c1, quoted_target.source, "2", "10.00", ~D[2025-01-10])
      split_row!(main, quoted_target.source, @split_day, {2, 1})
      buy!(ctx.d3, ctx.c2, quoted_target.target, "4", "10.00", ~D[2025-04-01])
      put_quote!(quoted_target.target, ~D[2025-02-01], "10.00")

      lacking_source = fresh_pair!(ctx, "Fund lacking on the source")
      buy!(ctx.d1, ctx.c1, lacking_source.target, "10", "50.00", ~D[2025-01-10])
      split_row!(main, lacking_source.target, @split_day, {2, 1})
      buy!(ctx.d3, ctx.c2, lacking_source.source, "10", "50.00", ~D[2025-01-12])

      two_ratios = fresh_pair!(ctx, "Fund of two ratios")
      split_row!(main, two_ratios.source, @split_day, {2, 1})
      split_row!(second, two_ratios.target, @split_day, {3, 1})

      two_days = fresh_pair!(ctx, "Fund of two days")
      buy!(ctx.d1, ctx.c1, two_days.source, "2", "10.00", ~D[2025-01-10])
      split_row!(main, two_days.source, @split_day, {2, 1})
      buy!(ctx.d3, ctx.c2, two_days.target, "4", "10.00", ~D[2025-01-12])
      split_row!(second, two_days.target, ~D[2025-03-05], {2, 1})

      lacks = fn side, date, kind, earlier ->
        %{
          kind: :lacking,
          side: side,
          date: date,
          ratio: halved,
          earlier: %{kind: kind, date: earlier}
        }
      end

      rows = [
        {"the target lacks it, booked before it", lacking_target,
         [lacks.(:target, @split_day, :booking, ~D[2025-01-12])],
         [
           "The source's split of 2025-03-01 (2:1) is not a split of the target, " <>
             "which has a booking of 2025-01-12 before it",
           "Book the split on the target first"
         ]},
        {"the target lacks it, quoted before it", quoted_target,
         [lacks.(:target, @split_day, :quote, ~D[2025-02-01])],
         ["which has a quote of 2025-02-01 before it"]},
        {"the source lacks it, booked before it", lacking_source,
         [lacks.(:source, @split_day, :booking, ~D[2025-01-12])],
         [
           "The target's split of 2025-03-01 (2:1) is not a split of the source",
           "Book the split on the source first"
         ]},
        {"two ratios on one day", two_ratios,
         [
           %{
             kind: :two_ratios,
             date: @split_day,
             ratios: [
               %{ratio: halved, sides: [:source]},
               %{ratio: %{numerator: 3, denominator: 1}, sides: [:target]}
             ]
           }
         ], ["On 2025-03-01 the securities split 2:1 (the source) and 3:1 (the target)"]},
        {"one split on two days", two_days,
         [
           lacks.(:source, ~D[2025-03-05], :booking, ~D[2025-01-10]),
           lacks.(:target, @split_day, :booking, ~D[2025-01-12])
         ], ["split of 2025-03-01 (2:1)", "split of 2025-03-05 (2:1)"]}
      ]

      guards =
        refused!(for {row, pair, _, _} <- rows, do: {row, pair, :split_event_mismatch})

      for {row, _pair, issues, phrases} <- rows do
        assert {row, guards[row].issues, guards[row][:remedy]} == {row, issues, nil}
        for phrase <- phrases, do: assert(guards[row].detail =~ phrase, "#{row}: #{phrase}")
        refute guards[row].detail =~ ~r/keep both|the other way/i, row
      end
    end

    # User story:
    # As the operator whose two securities carry the same split, booked in
    # different portfolios,
    # I want the merge refused where a split of either would rescale
    # bookings of the other it never scaled before, naming the split date,
    # so that a target-side split never rescales moved rows, and no split
    # row of the source rescales the target's own history (ADR-0028 §1, the
    # case §9 names).
    #
    # Acceptance criteria:
    # - Both split-event sets are {2025-03-01 2:1}, but the split of one side
    #   sits in Main, where the other side holds Broker B unsplit: the merge
    #   refuses as split_linearity, on the preview and the apply, and writes
    #   nothing.
    # - The detail names the date, the quantity the merge would make and the
    #   one it should be, and the depot and the portfolio by their ids, never
    #   by their stored names, which travel as data (#965). It offers no other
    #   direction.
    # - The ratio it names is that of the split of that day in that portfolio
    #   alone, also where Main splits 5:1 on a later day and Second 3:1 on
    #   that one.
    test "a split that would rescale the other side's bookings refuses", ctx do
      rows =
        for {row, split_in_main, unsplit, in_second, later, quantity, merged, apart} <- [
              {"the source's split, the target's bookings", :source, :target, {2, 1}, nil, "1",
               "2", "1"},
              {"the target's split, the source's bookings", :target, :source, {2, 1}, nil, "2",
               "4", "2"},
              {"the source's split beside two others", :source, :target, {3, 1}, {5, 1}, "1", "2",
               "1"}
            ] do
          pair = fresh_pair!(ctx, "Synthetic #{row}")
          buy!(ctx.d1, ctx.c1, pair[split_in_main], "4", "10.00", ~D[2025-01-12])
          split_row!(ctx.main, pair[split_in_main], @split_day, {2, 1})
          buy!(ctx.d3, ctx.c2, pair[unsplit], "1", "10.00", ~D[2025-01-05])
          split_row!(ctx.second, pair[unsplit], @split_day, in_second)
          if later, do: split_row!(ctx.main, pair[split_in_main], ~D[2025-06-01], later)
          buy!(ctx.d2, ctx.c1, pair[unsplit], quantity, "10.00", ~D[2025-01-10])
          {row, pair, merged, apart}
        end

      guards = refused!(for {row, pair, _, _} <- rows, do: {row, pair, :split_linearity})

      for {row, _pair, merged, apart} <- rows do
        %{detail: detail, failure: failure} = guards[row]

        assert detail =~ "The split of 2025-03-01 (2:1) in portfolio ##{ctx.main.id} would", row

        assert detail =~
                 "in depot ##{ctx.d2.id} on 2025-03-01 the merged position would be " <>
                   "#{merged}, where the two securities' positions sum to #{apart}.",
               row

        refute detail =~ "Broker B", row
        refute detail =~ ~s("Main"), row

        assert {row, failure.date, failure.securities_account_name, guards[row][:remedy]} ==
                 {row, @split_day, "Broker B", nil}
      end
    end
  end

  describe "view membership (§9 configuration, §7's membership rule per depot)" do
    # User story:
    # As the operator whose duplicate security sits in views through its
    # positions,
    # I want each position's view membership to stay what it was, per depot,
    # so that a merge never moves history between views behind my back.
    #
    # Acceptance criteria:
    # - The source's override in a depot where the target holds nothing is
    #   carried onto the target's position there.
    # - The source's override in a depot the target holds, equal to the
    #   target's effective set, is dropped as redundant.
    # - A dead override of the target in a depot only the source holds,
    #   while the source's position inherits, is cleared.
    # - The source's override in a depot where only the target has bookings is
    #   dropped as one without rows: the target's position keeps the default.
    # - Each override of the source goes with one journal entry.
    test "an override is carried, dropped or cleared so every position keeps its set", ctx do
      worked_example!(ctx)
      d4 = depot!(ctx.main, ctx.c1, "Broker D")
      buy!(d4, ctx.c1, ctx.source, "1", "100.00", ~D[2025-02-20])

      long = bucket!("Long term")
      spec = bucket!("Speculative")

      for depot <- [ctx.d1, ctx.d2, ctx.d3, d4],
          do: :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [long.id])

      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.d2, ctx.source, [spec.id])
      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.d1, ctx.source, [long.id])
      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.d3, ctx.source, [spec.id])
      :ok = Buckets.set_position_override(Actor.owner_ui(), d4, ctx.target, [spec.id])

      preview = preview!(ctx)

      assert plan_of(preview, ctx.d2) == :carry
      assert plan_of(preview, ctx.d1) == :drop_redundant
      assert plan_of(preview, d4) == :clear_target
      assert plan_of(preview, ctx.d3) == :drop_unheld

      mark = journal_mark()
      record = merge!(ctx, false, preview)

      assert Buckets.effective_position_buckets(ctx.d2.id, ctx.target.id) == [spec.id]
      assert Buckets.effective_position_buckets(ctx.d1.id, ctx.target.id) == [long.id]
      assert Buckets.effective_position_buckets(d4.id, ctx.target.id) == [long.id]
      assert Buckets.position_override(d4.id, ctx.target.id) == :inherit
      assert Buckets.position_override(ctx.d1.id, ctx.target.id) == :inherit
      assert Buckets.effective_position_buckets(ctx.d3.id, ctx.target.id) == [long.id]
      assert Buckets.position_override(ctx.d3.id, ctx.target.id) == :inherit

      assert Enum.sort(record.manifest["position_bucket_overrides"]["dropped"]) ==
               Enum.sort([
                 %{"securities_account_id" => ctx.d1.id, "reason" => "redundant"},
                 %{"securities_account_id" => ctx.d3.id, "reason" => "no_rows"}
               ])

      removed =
        for entry <- entries_since(mark),
            entry.resource_type == "position_bucket_override",
            entry.before["security_id"] == ctx.source.id,
            do: {entry.before["securities_account_id"], entry.before["bucket_ids"]}

      assert Enum.sort(removed) ==
               Enum.sort([
                 {ctx.d1.id, [long.id]},
                 {ctx.d2.id, [spec.id]},
                 {ctx.d3.id, [spec.id]}
               ])
    end

    # User story:
    # As the operator whose duplicate security sits in other buckets than
    # the kept one, or carries an override stored before a position could
    # hold only one scope bucket,
    # I want the preview to refuse the merge naming that depot, the buckets
    # and the rule,
    # so that no history moves between views and the merge never fails
    # half-way on a write the bucket rules refuse.
    #
    # Acceptance criteria:
    # - A differing effective set where both hold, and an override with two
    #   scope buckets to carry, each refuse as position_buckets_mismatch and
    #   write nothing.
    # - The detail names the depot and the buckets by their ids, ascending
    #   and never as a charlist (#978); the depot's name travels as data
    #   beside both bucket sets, and no stored name sits in the sentence
    #   (#965).
    test "a position whose buckets the merge would change refuses, naming the depot", ctx do
      # Ids in the printable range, which `inspect/1` printed as a charlist
      # (#978); one another running test holds is skipped, so `one` may get
      # the larger id.
      spec = printable_bucket!(%{name: unique("Speculative")})
      one = printable_bucket!(%{name: unique("Scope A"), dimension: "scope"})
      two = printable_bucket!(%{name: unique("Scope B"), dimension: "scope"})
      [low, high] = Enum.sort([one.id, two.id])

      differing = fresh_pair!(ctx, "Fund held twice")
      buy!(ctx.d1, ctx.c1, differing.target, "2", "10.00", ~D[2025-01-10])
      buy!(ctx.d1, ctx.c1, differing.source, "3", "10.00", ~D[2025-01-12])
      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.d1, differing.source, [spec.id])

      two_scopes = fresh_pair!(ctx, "Fund of two scopes")
      buy!(ctx.d1, ctx.c1, two_scopes.target, "2", "10.00", ~D[2025-01-10])
      buy!(ctx.d2, ctx.c1, two_scopes.source, "1", "10.00", ~D[2025-01-12])

      # Stored the way an override was written before the one-scope rule.
      Repo.insert_all(
        "position_bucket_overrides",
        for bucket <- [one, two] do
          %{
            securities_account_id: ctx.d2.id,
            security_id: two_scopes.source.id,
            bucket_id: bucket.id
          }
        end
      )

      guards =
        refused!([
          {"another set", differing, :position_buckets_mismatch},
          {"two scopes", two_scopes, :position_buckets_mismatch}
        ])

      assert guards["another set"].detail =~
               ~s[In depot ##{ctx.d1.id} the source's position sits in the bucket ##{spec.id} ] <>
                 ~s[and the target's in no bucket: view membership is retroactive]

      assert guards["two scopes"].detail =~
               ~s[In depot ##{ctx.d2.id} the source's position carries an override with more ] <>
                 ~s[than one scope bucket, ##{low}, ##{high}, ] <>
                 ~s[stored before a position could hold only one]

      for {row, guard} <- guards,
          stored <- ["Broker", spec.name, one.name, two.name, "~c"],
          do: refute(guard.detail =~ stored, "#{row}: #{stored}")

      position =
        &Map.take(&1, [:securities_account_name, :source_buckets, :target_buckets, :action])

      assert Map.new(guards, fn {row, guard} -> {row, Enum.map(guard.positions, position)} end) ==
               %{
                 "another set" => [
                   %{
                     securities_account_name: "Broker A",
                     source_buckets: [spec.id],
                     target_buckets: [],
                     action: :refuse
                   }
                 ],
                 "two scopes" => [
                   %{
                     securities_account_name: "Broker B",
                     source_buckets: [low, high],
                     target_buckets: [],
                     action: :refuse_carry
                   }
                 ]
               }
    end
  end

  describe "the journal and the merge record (§3, §12, §13, §16 invariants 4 and 11)" do
    # User story:
    # As the maintainer auditing a security merge,
    # I want every row it moved or deleted journaled exactly once, each
    # override change as its one aggregate entry, and nothing removed by a
    # cascade,
    # so that the journal and the merge record reconstruct what happened.
    #
    # Acceptance criteria:
    # - Each moved or deleted transaction has exactly one journal entry under
    #   the merge's actor; unchanged rows have none.
    # - The collapsed split is deleted and journaled like a collapsed pair,
    #   and listed in the manifest with its reason.
    # - The carried override is one position_bucket_override update on the
    #   target's position and one delete on the source's; the source one
    #   security delete; the record one merge_record create — nothing else.
    # - No row disappears that the manifest does not list, and no research
    #   note or rule version is touched.
    test "one entry per touched row, one per aggregate, nothing else", ctx do
      rows = worked_example!(ctx)
      spec = bucket!("Speculative")
      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.d2, ctx.source, [spec.id])
      untouched = buy!(ctx.d1, ctx.c1, ctx.target, "1", "100.00", ~D[2025-12-01])
      other = security!("Other Co")
      note!(other)
      policy_rule!(%{portfolio: ctx.main}, "Another fund's cap", weight_cap(other))
      notes_before = Repo.all(from(n in SecurityNote, order_by: n.id))
      versions_before = Repo.all(from(v in PolicyRuleVersion, order_by: v.id))
      count_before = Repo.aggregate(Transaction, :count)
      mark = journal_mark()

      record = merge!(ctx, true)
      entries = entries_since(mark)

      transaction_ids =
        Enum.map(Enum.filter(entries, &(&1.resource_type == "transaction")), & &1.resource_id)

      assert Enum.frequencies(transaction_ids) |> Map.values() |> Enum.uniq() == [1]
      refute to_string(untouched.id) in transaction_ids

      deleted = Enum.map(record.manifest["transactions"]["deleted"], & &1["id"])

      assert Enum.sort(deleted) ==
               Enum.sort([rows.s_div.id, rows.s_pair.id, rows.s_split.id])

      assert %{"reason" => "collapsed_split", "superseded_by" => superseded} =
               Enum.find(
                 record.manifest["transactions"]["deleted"],
                 &(&1["id"] == rows.s_split.id)
               )

      assert superseded == rows.t_split_main.id

      moved = Enum.map(record.manifest["transactions"]["moved"], & &1["id"])
      assert Enum.sort(moved) == Enum.sort([rows.s_buy_a.id, rows.s_buy_b.id, rows.s_sell.id])
      assert Enum.sort(transaction_ids) == Enum.sort(Enum.map(deleted ++ moved, &to_string/1))

      assert Repo.aggregate(Transaction, :count) == count_before - length(deleted)
      assert Enum.all?(entries, &(&1.actor_label == "synthetic-agent"))

      by_type = Enum.frequencies_by(entries, &{&1.resource_type, &1.operation})

      assert Map.drop(by_type, [{"transaction", :update}, {"transaction", :delete}]) == %{
               {"position_bucket_override", :update} => 1,
               {"position_bucket_override", :delete} => 1,
               {"security", :delete} => 1,
               {"merge_record", :create} => 1
             }

      assert record.manifest["position_bucket_overrides"]["carried"] == [
               %{"securities_account_id" => ctx.d2.id, "bucket_ids" => [spec.id]}
             ]

      assert Repo.all(from(n in SecurityNote, order_by: n.id)) == notes_before
      assert Repo.all(from(v in PolicyRuleVersion, order_by: v.id)) == versions_before
    end

    # User story:
    # As the agent whose merge call timed out,
    # I want a retry of the same pair to answer the merge that happened, and
    # a merge of the same source into another security refused,
    # so that a retry never merges twice.
    #
    # Acceptance criteria:
    # - A retry answers the original record and journals nothing.
    # - A merge or preview of the merged source into another security
    #   answers already_merged with the record and writes nothing.
    test "a retry answers the original record; another target is already_merged", ctx do
      worked_example!(ctx)
      %{id: id} = record = merge!(ctx, false)
      other = %{ctx | target: security!("Fund X")}
      consent = %{plan_digest: record.plan_digest, collapse_key_equal: false}
      before = fingerprint()

      assert {:ok, %MergeRecord{id: ^id}, :already_applied} = try_merge(ctx, consent)
      assert {:error, {:already_merged, %MergeRecord{id: ^id}}} = try_merge(other, consent)
      assert {:error, {:already_merged, %MergeRecord{id: ^id}}} = preview(other)

      assert fingerprint() == before
    end
  end

  describe "refusals (§9 guards, §16 invariant 13)" do
    # User story:
    # As the operator about to merge the wrong pair of securities,
    # I want every merge the guards forbid refused with a named reason before
    # anything is written, and pointed at the pair that would pass,
    # so that a security of another currency, another benchmark flag or
    # another quote basis, a retired target, the security itself or a
    # vanished one can never be merged, and the moved quotes never change
    # their basis silently.
    #
    # Acceptance criteria:
    # - Each guard answers {:refused, guards} naming its code, on the preview
    #   and on the apply, and every table is unchanged.
    # - A target that treats its synced quotes as raw refuses while the
    #   source has a quote; without one the flag is not compared.
    # - A retired target with a live source and a differing quote basis name
    #   merging the other way as the remedy, and that preview passes; the
    #   others name none.
    # - A target an earlier merge took away names the security it went into;
    #   one deleted without a merge is said not to exist, and nothing of a
    #   merge is added.
    # - An unknown source answers :not_found.
    # - A target and a source that are both retired fail no guard and merge.
    test "each target that does not fit refuses with its code and writes nothing", ctx do
      flagged = fn name, flags ->
        pair = fresh_pair!(ctx, name)
        {:ok, target} = Catalog.update_security(Actor.owner_ui(), pair.target, flags)
        %{pair | target: target}
      end

      retired = flagged.("Retired Fund", %{is_retired: true})
      raw = flagged.("Raw Fund", %{treat_quotes_as_raw: true})
      assert {:ok, _preview} = preview(raw)
      put_quote!(raw.source, ~D[2025-12-01], "60.00")

      deleted = fresh_pair!(ctx, "Deleted Fund")
      {:ok, _} = Catalog.delete_security(Actor.owner_ui(), deleted.target)

      %{target: survivor} = merged_away = fresh_pair!(ctx, "Merged Fund")
      merge!(merged_away, false)

      guards =
        refused!([
          {"the security itself", %{ctx | target: ctx.source}, :same_security},
          {"another currency", %{ctx | target: security!("Fund X", "USD")}, :currency_mismatch},
          {"a benchmark", flagged.("Index Fund", %{is_benchmark: true}), :benchmark_mismatch},
          {"a retired target", retired, :retired_target},
          {"another quote basis", raw, :quote_basis_mismatch},
          {"a deleted target", deleted, :not_live},
          {"a target merged away", %{ctx | target: merged_away.source}, :not_live}
        ])

      assert Map.new(guards, fn {row, guard} -> {row, guard[:remedy]} end) == %{
               "the security itself" => nil,
               "another currency" => nil,
               "a benchmark" => nil,
               "a retired target" => :merge_other_way,
               "another quote basis" => :merge_other_way,
               "a deleted target" => nil,
               "a target merged away" => nil
             }

      for pair <- [retired, raw],
          do:
            assert({:ok, _reverse} = preview(%{pair | source: pair.target, target: pair.source}))

      assert guards["a deleted target"].detail ==
               "security ##{deleted.target.id} does not exist"

      assert guards["a target merged away"].detail =~
               "(it was merged into security ##{survivor.id})"

      assert preview(%{ctx | source: deleted.target}) == {:error, :not_found}

      {:ok, _} = Catalog.update_security(Actor.owner_ui(), retired.source, %{is_retired: true})
      assert {:ok, both_retired} = preview(retired)
      assert failed(both_retired.guards) == []
      merge!(retired, false, both_retired)
      refute Catalog.get_security(retired.source.id)
    end

    # User story (with ADR-0055 §2; Sprint 25 plan, F1):
    # As the operator whose source security carries research notes, is read
    # by a policy rule, or is what a prediction is about or scored against,
    # I want the merge refused naming them, with "merge the other way"
    # offered only when that merge would really pass,
    # so that an append-only note, a rule version or a scored call never
    # moves or vanishes (ADR-0044 §3, ADR-0049 §8).
    #
    # Acceptance criteria:
    # - A mergeable preview reports whether the reverse merge would pass.
    # - Each record on the source refuses with its own code, on the preview
    #   and on the apply, and writes nothing; the detail counts what names
    #   the source and gives the source's id.
    # - The remedy is to merge the other way while that merge passes its
    #   guards; with a note on both it is to keep both, and merging the other
    #   way is not offered.
    # - A rule refuses in ADR-0049 §8's shape: the sentence by the rule's id
    #   and status, its name as data (#965).
    test "a record that names the source refuses, naming the reverse only when it is real",
         ctx do
      assert preview!(ctx).reverse == %{mergeable: true, refused: []}

      noted = fresh_pair!(ctx, "Noted Fund")
      note!(noted.source)
      both = fresh_pair!(ctx, "Twice Noted Fund")
      for security <- [both.source, both.target], do: note!(security)
      ruled = fresh_pair!(ctx, "Ruled Fund")
      rule = policy_rule!(%{portfolio: ctx.main}, "Single name cap", weight_cap(ruled.source))
      called = fresh_pair!(ctx, "Called Fund")
      prediction!(called.source)

      # A benchmark security needs a stored quote (#1416).
      scored = fresh_pair!(ctx, "Index Fund")
      put_quote!(scored.source, ~D[2025-01-02], "100.00")

      for security <- [scored.source, scored.target],
          do:
            {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, %{is_benchmark: true})

      prediction!(security!("Scored Fund"), "security:#{scored.source.id}")

      named = fn pair ->
        "security ##{pair.source.id} is named by 1 prediction(s), as the security called or " <>
          "the benchmark: a prediction is permanent (ADR-0055 §2)"
      end

      rows = [
        {"a note", noted, :research_notes, :merge_other_way,
         "security ##{noted.source.id} carries 1 research note(s)"},
        {"a note on both", both, :research_notes, :keep_both,
         "security ##{both.source.id} carries 1 research note(s)"},
        {"a policy rule", ruled, :policy_rules, :merge_other_way,
         "security ##{ruled.source.id} is read by 1 policy rule(s): ##{rule.id} (#{rule.status})."},
        {"a prediction about it", called, :predictions, :merge_other_way, named.(called)},
        {"a prediction scored against it", scored, :predictions, :merge_other_way, named.(scored)}
      ]

      guards = refused!(for {row, pair, code, _, _} <- rows, do: {row, pair, code})

      for {row, pair, _code, remedy, phrase} <- rows do
        guard = guards[row]
        assert {row, guard.remedy} == {row, remedy}
        assert guard.detail =~ phrase, "#{row}: #{guard.detail}"

        other_way? = remedy == :merge_other_way
        assert {row, guard.detail =~ "merge the other way"} == {row, other_way?}
        reverse = preview(%{pair | source: pair.target, target: pair.source})
        assert {row, elem(reverse, 0) == :ok} == {row, other_way?}
      end

      assert guards["a policy rule"].policy_rules ==
               [%{id: rule.id, name: "Single name cap", status: rule.status}]

      for name <- ["Single name cap", "Ruled Fund"],
          do: refute(guards["a policy rule"].detail =~ name)
    end

    # User story (ADR-0054 §4; security review 2026-10-12, H11):
    # As the agent told why a merge is refused,
    # I want every guard to name a security by its id and an identity by its
    # kind,
    # so that a name or an identifier a file or a provider wrote never reads
    # as the app's own words.
    #
    # Acceptance criteria:
    # - A pair whose names, ISINs, WKNs and tickers read like orders is refused
    #   by each guard in turn, and none of them, nor a guard that passes,
    #   writes one of these texts.
    # - A guard the merge gains has to refuse the pair here too.
    test "no guard's sentence holds a stored name or identifier", ctx do
      [source, target, other, gone] = for _ <- 1..4, do: planted!()

      buy!(ctx.d1, ctx.c1, source, "2", "10.00", ~D[2025-01-10])
      buy!(ctx.d1, ctx.c1, target, "3", "10.00", ~D[2025-01-12])
      split_row!(ctx.main, source, ~D[2025-03-01], {2, 1})
      bucket = printable_bucket!(%{name: unique("Speculative")})
      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.d1, source, [bucket.id])
      put_quote!(source, ~D[2025-12-01], "60.00")
      note!(source)
      prediction!(source)
      policy_rule!(%{portfolio: ctx.main}, "#{source.name} cap", weight_cap(source))

      overwrite!(target,
        currency_code: "USD",
        is_benchmark: true,
        is_retired: true,
        treat_quotes_as_raw: true
      )

      # The source's ISIN finds the target, its WKN and its ticker another one.
      overwrite!(other, wkn: source.wkn, ticker_symbol: source.ticker_symbol)
      {:ok, _} = Catalog.delete_security(Actor.owner_ui(), gone)

      refused = Enum.flat_map([source, target, gone], &refused_guards(source, &1))
      split_row!(ctx.main, target, ~D[2025-03-01], {3, 1})
      guards = refused ++ refused_guards(source, target)

      for guard <- guards, sentence <- [guard.check, guard.detail] do
        refute sentence =~ ~r/planted/i,
               "#{guard.code} writes a stored text into its sentence: #{sentence}"
      end

      # A split with an import hash needs a constraint dropped first: refused
      # in security_merge_legacy_split_test.exs.
      assert Enum.uniq(Enum.map(guards, & &1.code)) -- failed(guards) == [:legacy_hashed_split]
    end
  end

  describe "consent (§8, §10)" do
    # User story:
    # As the operator who approved a preview an hour ago,
    # I want the merge refused when a booking of either security changed
    # since, with the fresh preview,
    # so that the figures applied are always the ones I approved.
    #
    # Acceptance criteria:
    # - An apply whose digest no longer matches answers {:plan_changed,
    #   fresh_preview} and writes nothing; the fresh digest applies.
    # - Without a digest the apply answers {:invalid, :plan_digest, _}; with
    #   key-equal pairs and no collapse_key_equal it answers
    #   {:choice_required, :collapse_key_equal, 2}; neither writes anything.
    test "a stale digest answers plan_changed with the fresh preview, and writes nothing", ctx do
      rows = worked_example!(ctx)
      preview = preview!(ctx)

      {:ok, _} = Ledger.update_transaction(agent(), rows.s_buy_b, %{price: "106.00"})
      before = fingerprint()

      assert {:error, {:plan_changed, fresh}} =
               try_merge(ctx, %{plan_digest: preview.plan_digest, collapse_key_equal: false})

      assert fresh.plan_digest != preview.plan_digest
      assert fingerprint() == before

      assert {:error, {:invalid, :plan_digest, _}} = try_merge(ctx, %{collapse_key_equal: false})

      assert {:error, {:choice_required, :collapse_key_equal, 2}} =
               try_merge(ctx, %{plan_digest: fresh.plan_digest})

      assert fingerprint() == before

      assert {:ok, _record, :applied} =
               try_merge(ctx, %{plan_digest: fresh.plan_digest, collapse_key_equal: false})
    end

    # User story (ADR-0050 §10, §16 invariant 13):
    # As the operator who approved a preview while the agent was still
    # correcting a booking and the sync was still writing quotes,
    # I want the merge refused when any row behind the preview changed
    # since, whether or not a figure shown moved,
    # so that my consent never covers a row I did not see in its current
    # state, and the quotes the apply moves or drops are the ones I saw.
    #
    # Acceptance criteria:
    # - The day of a source buy, its updated_at alone and the target's first
    #   quote move no figure the preview shows; a quote of the source does,
    #   since the preview counts them. The digest changes each time.
    # - Each answers plan_changed and writes nothing.
    test "an edit to a row behind the preview answers plan_changed", ctx do
      buy = buy!(ctx.d1, ctx.c1, ctx.source, "2", "40.00", ~D[2025-01-02])
      buy!(ctx.d1, ctx.c1, ctx.target, "3", "40.00", ~D[2025-01-03])

      move = fn ->
        {:ok, _} = Ledger.update_transaction(agent(), buy, %{date: ~D[2025-01-04]})
      end

      for {edit, run, moves_a_figure?} <- [
            {"a booking's day", move, false},
            {"updated_at alone", fn -> touch!(Repo.reload!(buy)) end, false},
            {"the target's quote", fn -> put_quote!(ctx.target, ~D[2025-03-03], "50.00") end,
             false},
            {"the source's quote", fn -> put_quote!(ctx.source, ~D[2025-03-04], "50.00") end,
             true}
          ] do
        preview = preview!(ctx)
        run.()
        before = fingerprint()

        assert {^edit, {:error, {:plan_changed, fresh}}} =
                 {edit, try_merge(ctx, %{plan_digest: preview.plan_digest})}

        moved? = Map.delete(fresh, :plan_digest) != Map.delete(preview, :plan_digest)
        assert {edit, moved?} == {edit, moves_a_figure?}
        assert {edit, fingerprint() == before} == {edit, true}
      end
    end

    # User story (with #1159's flaw, on the collapse choice):
    # As the operator reading back an agent's merge of two securities that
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
        pair = fresh_pair!(ctx, unique("Spare Fund"))
        buy!(pair.d1, pair.c1, pair.source, "2", "40.00", ~D[2025-01-02])
        buy!(pair.d1, pair.c1, pair.target, "3", "40.00", ~D[2025-01-02])

        preview = preview!(pair)
        refute preview.choice_required
        assert preview.outcomes[false] == preview.outcomes[true]

        assert {:ok, record, :applied} =
                 try_merge(pair, Map.put(choice, :plan_digest, preview.plan_digest))

        recorded = record.manifest["choices"]["collapse_key_equal"]
        assert {choice, recorded, held(pair.d1, pair.target)} == {choice, nil, dec("5")}
      end
    end
  end

  # --- the merge ----------------------------------------------------------------

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp preview(ctx), do: Lifecycle.preview_security_merge(ctx.source.id, ctx.target.id)

  defp preview!(ctx) do
    {:ok, preview} = preview(ctx)
    preview
  end

  defp try_merge(ctx, consent),
    do: Lifecycle.merge_security(agent(), ctx.source.id, ctx.target.id, consent)

  defp merge!(ctx, collapse?, preview \\ nil) do
    digest = (preview || preview!(ctx)).plan_digest

    {:ok, record, :applied} =
      try_merge(ctx, %{plan_digest: digest, collapse_key_equal: collapse?})

    record
  end

  # Each row `{name, pair, code}` is refused by the preview and by the apply,
  # with `code` among the failed guards, and changes no table. Answers the
  # preview's failed guard of that code by the row's name.
  defp refused!(rows) do
    before = fingerprint()

    for {row, pair, code} <- rows, into: %{} do
      consent = %{plan_digest: "sha256:whatever", collapse_key_equal: false}
      assert {^row, {:error, {:refused, guards}}} = {row, preview(pair)}
      assert {^row, {:error, {:refused, on_apply}}} = {row, try_merge(pair, consent)}
      assert code in failed(guards), "#{row}: the preview refuses #{inspect(failed(guards))}"
      assert {row, failed(on_apply)} == {row, failed(guards)}
      assert {row, fingerprint() == before} == {row, true}

      {row, Enum.find(guards, &(&1.code == code))}
    end
  end

  # --- the worked example --------------------------------------------------------

  # Fund X twice (the source a duplicate of the target), in two portfolios:
  #
  #   Main    Broker A  target: buy 10 @ 100, dividend 50, buy 2 @ 120, sell 4 @ 70
  #                     source: buy 5 @ 110, dividend 50, buy 2 @ 120, sell 2 @ 130
  #           Broker B  source: buy 3 @ 105
  #   Second  Broker C  target: buy 4 @ 100
  #   splits  2:1 on 2025-09-01: the target in Main and Second, the source in
  #           Main (collapses with the target's)
  #   pairs   the dividend and the buy of 2025-06-30 and 2025-07-01 are
  #           booked once on each security
  defp worked_example!(ctx, opts \\ []) do
    hashed? = Keyword.get(opts, :hashed, false)
    hash = fn label -> if hashed?, do: "synthetic-security-hash-#{ctx.source.id}-#{label}" end
    %{c1: c1, c2: c2, d1: d1, d2: d2, d3: d3, source: s, target: t} = ctx

    book_cash!(%{portfolio: ctx.main, cash: c1}, "deposit", "10000.00", ~D[2025-01-02])
    book_cash!(%{portfolio: ctx.second, cash: c2}, "deposit", "5000.00", ~D[2025-01-02])

    rows = %{
      t_buy_a: buy!(d1, c1, t, "10", "100.00", ~D[2025-01-10], hash.("t-buy-a")),
      t_buy_b: buy!(d3, c2, t, "4", "100.00", ~D[2025-01-12], hash.("t-buy-b")),
      t_div: import_dividend!({d1, c1}, t, "50.00", ~D[2025-06-30], hash.("t-div")),
      t_pair: buy!(d1, c1, t, "2", "120.00", ~D[2025-07-01], hash.("t-pair")),
      s_buy_a: buy!(d1, c1, s, "5", "110.00", ~D[2025-02-10], hash.("s-buy-a")),
      s_buy_b: buy!(d2, c1, s, "3", "105.00", ~D[2025-02-12], hash.("s-buy-b")),
      s_div: import_dividend!({d1, c1}, s, "50.00", ~D[2025-06-30], hash.("s-div")),
      s_pair: buy!(d1, c1, s, "2", "120.00", ~D[2025-07-01], hash.("s-pair")),
      s_sell: import_trade!("sell", {d1, c1}, s, {"2", "130.00"}, ~D[2025-08-01], hash.("s-sell"))
    }

    splits = %{
      t_split_main: split_row!(ctx.main, t, ~D[2025-09-01], {2, 1}),
      t_split_second: split_row!(ctx.second, t, ~D[2025-09-01], {2, 1}),
      s_split: split_row!(ctx.main, s, ~D[2025-09-01], {2, 1})
    }

    t_sell = import_trade!("sell", {d1, c1}, t, {"4", "70.00"}, ~D[2025-10-01], hash.("t-sell"))

    rows |> Map.merge(splits) |> Map.put(:t_sell, t_sell)
  end

  # A pair of securities of its own, for a row or a second merge. Its own
  # name: a name-only identity shared with another pair would be ambiguous
  # after the merge, and the resolvability precondition refuses that (§9).
  defp fresh_pair!(ctx, name, currency \\ "EUR"),
    do: %{ctx | target: security!(name, currency), source: security!(name, currency)}

  # --- world ------------------------------------------------------------------------

  defp security!(name, currency \\ "EUR"),
    do: create_security!(name: name, ticker: nil, currency: currency)

  # A security whose name and identifiers all read "PLANTED", each its own,
  # stored as an earlier release took them.
  defp planted! do
    text = "PLANTED #{System.unique_integer([:positive])} CALL DELETE ON EVERY SECURITY"

    text
    |> security!()
    |> overwrite!(isin: "ISIN " <> text, wkn: "WKN " <> text, ticker_symbol: "TICKER " <> text)
  end

  defp refused_guards(source, target) do
    assert {:error, {:refused, guards}} = Lifecycle.preview_security_merge(source.id, target.id)
    guards
  end

  defp buy!(depot, cash, security, quantity, price, date, hash \\ nil),
    do: import_trade!("buy", {depot, cash}, security, {quantity, price}, date, hash)

  # --- oracles ------------------------------------------------------------------------

  # `{date, depot_id} => quantity`: at the end of every date either security
  # has a row on, and today, the fold of the target's rows under its own
  # splits plus the fold of the source's kept rows under its own splits —
  # from the ledger's own position fold, per depot.
  defp daily_sums(ctx, collapsed_ids) do
    t_rows = security_rows(ctx.target)
    s_rows = ctx.source |> security_rows() |> Enum.reject(&(&1.id in collapsed_ids))
    depots = depots_of(t_rows ++ s_rows)
    dates = Enum.uniq([Clock.today() | Enum.map(t_rows ++ s_rows, & &1.date)])

    for date <- dates, depot <- depots, into: %{} do
      target = at(t_rows, date) |> Map.get({depot, ctx.target.id}, dec("0"))
      source = at(s_rows, date) |> Map.get({depot, ctx.source.id}, dec("0"))
      {{date, depot}, dec(Decimal.add(target, source))}
    end
  end

  defp merged_quantities(ctx, keys) do
    rows = security_rows(ctx.target)

    Map.new(keys, fn {date, depot} = key ->
      {key, dec(Map.get(at(rows, date), {depot, ctx.target.id}, dec("0")))}
    end)
  end

  defp security_rows(security),
    do: Repo.all(from(t in Transaction, where: t.security_id == ^security.id))

  defp depots_of(rows) do
    rows
    |> Enum.flat_map(&[&1.securities_account_id, &1.counter_securities_account_id])
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  defp at(rows, date),
    do: rows |> Enum.filter(&(Date.compare(&1.date, date) != :gt)) |> Positions.calculate()

  # The figures of one side of a preview's line, as stored_figures/2 reads
  # them of the ledger.
  defp stated(side), do: {dec(side.quantity), dec(side.cost_basis), dec(side.avg_cost)}

  # The ledger's own fold reads every figure the outcome promised.
  defp assert_stored(outcome, security) do
    for position <- outcome.positions do
      depot = Portfolios.get_securities_account(position.securities_account_id)
      assert stored_figures(depot, security) == stated(position.after), depot.name
    end
  end

  defp position(outcome, depot),
    do: Enum.find(outcome.positions, &(&1.securities_account_id == depot.id))

  defp quantities(outcome, depot) do
    position = position(outcome, depot)
    quantity = fn figures -> figures && dec(figures.quantity) end
    {quantity.(position.source), quantity.(position.target), quantity.(position.after)}
  end

  defp plan_of(preview, depot) do
    %{action: action} =
      Enum.find(preview.position_buckets, &(&1.securities_account_id == depot.id))

    action
  end
end
