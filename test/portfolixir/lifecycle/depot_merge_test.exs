defmodule Portfolixir.Lifecycle.DepotMergeTest do
  # ADR-0050 §7 (the depot half), §8, §10, §12's record write and §13, with
  # the §16 invariants of the depot merge written before the code (L3b,
  # #328; risk-tier: quantity identity and idempotency, ADR-0036): 4 (the
  # held-or-retired hash set only grows), 10's depot half (the depot
  # linearity: at every date the merged quantity per security is the fold of
  # both depots' kept rows, each split scaling the combined position once —
  # the sum before the first split, the rounding difference of a split
  # listed, never a failure), 11 (one journal entry per moved or deleted
  # row, one aggregate entry per bucket or override change, no cascade) and
  # 13 (each refusal answers its code and leaves every table unchanged; a
  # stale digest answers plan_changed and writes nothing). The re-import half
  # (1, 5, 6) is depot_merge_reimport_test.exs; the API half (12, and 13 on
  # the wire) is the controller test.
  #
  # Every name, amount and quantity is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, fingerprint: 0, journal_mark: 0]

  import Portfolixir.MergeWorlds,
    only: [
      balance: 1,
      daily: 1,
      depot_example!: 4,
      failed: 1,
      flows: 1,
      held: 2,
      held_or_retired: 0,
      import_row!: 1,
      import_row!: 2,
      import_trade!: 5,
      import_trade!: 6,
      stored_figures: 2,
      touch!: 1,
      view_flow: 2
    ]

  import Portfolixir.WorldFixtures,
    only: [
      bucket!: 1,
      cash!: 2,
      create_security!: 1,
      delivery!: 6,
      depot!: 3,
      printable_bucket!: 1,
      put_quote!: 3,
      security_transfer!: 6,
      split!: 3,
      unique: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Positions
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.MergeRecord
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.RealizedGains

  setup do
    portfolio = portfolio!("Depot World")
    cash_t = cash!(portfolio, "Broker cash")
    cash_s = cash!(portfolio, "Broker cash 2")

    %{
      portfolio: portfolio,
      cash_t: cash_t,
      cash_s: cash_s,
      target: depot!(portfolio, cash_t, "Depot 1"),
      source: depot!(portfolio, cash_s, "Depot 2"),
      meridian: security!("Meridian Global Equity ETF"),
      kestrel: security!("Kestrel Industrial Group NV"),
      heron: security!("Heron Bond Fund")
    }
  end

  describe "the worked example (§7 depot steps, §8)" do
    # User story (with #851, ADR-0039, §13 of ADR-0050):
    # As the operator folding a second depot at one broker into the first,
    # I want the preview to show every affected position's quantity,
    # moving-average cost and realized result before and after, for either
    # answer to the duplicate question, and the merge to land on exactly
    # those figures,
    # so that I see how the combined lots restate my cost basis before I
    # confirm, and no figure computed before the merge is served after it.
    #
    # Acceptance criteria:
    # - The preview names the transfer between the two depots, the key-equal
    #   pairs and a plan digest; positions held only by the target are not
    #   listed.
    # - Meridian: source 35 (cost 3140, realized 0) + target 55 (cost 4690,
    #   realized 600) → 90 after (cost 7710, realized 480) without collapse,
    #   85 (cost 7270) with it: the target's sale now consumes the combined
    #   average of 84.00.
    # - Kestrel, held by the source alone, moves unchanged: 25 at 1030.
    # - A collapse changes the cash account its collapsed rows booked on,
    #   before and after; without collapse no cash account changes.
    # - The apply moves every source row onto the target, deletes the
    #   transfer and the source, and the target keeps its own cash account.
    # - Without collapse, the performance walk's external flow and total
    #   value are equal on every day before and after the merge, and the
    #   portfolio's data version is higher after it.
    # - Without collapse, the FIFO realized gains the app reads stay (K11):
    #   the queue belongs to the security, not the depot.
    test "the preview states both outcomes, and keeping both rows lands on its figures", ctx do
      rows = worked_example!(ctx)
      days = daily(ctx.portfolio)
      realized = RealizedGains.report().annual
      assert realized != []
      basis = DataVersion.portfolio_basis(ctx.portfolio.id)
      version = DataVersion.current(basis)

      preview = preview!(ctx)
      assert preview.kind == :securities_account
      assert "sha256:" <> _ = preview.plan_digest
      assert Enum.all?(preview.guards, & &1.passed)
      assert preview.choice_required
      assert preview.source.transaction_count == 5
      assert preview.target.transaction_count == 7
      assert Enum.map(preview.internal_transfers, & &1.id) == [rows.transfer.id]

      assert Enum.map(
               preview.key_equal_pairs,
               &{&1.source_transaction_id, &1.target_transaction_id}
             ) == [{rows.s_div.id, rows.t_div.id}, {rows.s_buy_pair.id, rows.t_buy_pair.id}]

      %{false => keep, true => collapse} = preview.outcomes

      assert Enum.map(keep.positions, & &1.security_id) ==
               Enum.sort([ctx.meridian.id, ctx.kestrel.id])

      assert figures(keep, ctx.meridian, :source) == {dec("35"), dec("3140"), dec("0")}
      assert figures(keep, ctx.meridian, :target) == {dec("55"), dec("4690"), dec("600")}
      assert figures(keep, ctx.meridian, :after) == {dec("90"), dec("7710"), dec("480")}
      assert figures(collapse, ctx.meridian, :after) == {dec("85"), dec("7270"), dec("480")}
      assert figures(keep, ctx.kestrel, :source) == {dec("25"), dec("1030"), dec("0")}
      assert position(keep, ctx.kestrel).target == nil
      assert figures(keep, ctx.kestrel, :after) == {dec("25"), dec("1030"), dec("0")}
      assert n(position(keep, ctx.meridian).after.avg_cost) == n(Decimal.div(7710, 90))
      assert keep.rounding_differences == []

      assert keep.cash_accounts == []
      assert [cash_line] = collapse.cash_accounts

      assert {cash_line.id, n(cash_line.balance_before), n(cash_line.balance_after)} ==
               {ctx.cash_t.id, dec("5970"), dec("6360")}

      record = merge!(ctx, false, preview)

      assert %MergeRecord{kind: :securities_account, actor_label: "synthetic-agent"} = record

      assert {record.source_id, record.target_id, record.portfolio_id, record.plan_digest} ==
               {ctx.source.id, ctx.target.id, ctx.portfolio.id, preview.plan_digest}

      assert record.manifest["choices"] == %{"collapse_key_equal" => false}

      refute Portfolios.get_securities_account(ctx.source.id)
      assert Portfolios.get_securities_account(ctx.target.id).cash_account_id == ctx.cash_t.id
      assert Portfolios.get_cash_account(ctx.cash_s.id)
      refute Repo.get(Transaction, rows.transfer.id)

      for row <- [rows.s_buy_a, rows.s_buy_b, rows.s_div, rows.s_buy_pair] do
        moved = Repo.get!(Transaction, row.id)
        assert moved.securities_account_id == ctx.target.id
        assert moved.cash_account_id == row.cash_account_id
      end

      assert held(ctx.target, ctx.meridian) == dec("90")
      assert held(ctx.target, ctx.kestrel) == dec("25")
      assert held(ctx.target, ctx.heron) == dec("5")

      assert daily(ctx.portfolio) == days
      assert RealizedGains.report().annual == realized
      assert DataVersion.current(basis) > version
    end

    # User story (§3, §12, §16 invariant 4):
    # As the operator who removes the bookings both depots carry, whose
    # history came from an import,
    # I want the survivor to hold what the preview stated and every hash a
    # removed row carried retired under the merge record,
    # so that no writer can book that row again and the set of known hashes
    # only grows.
    #
    # Acceptance criteria:
    # - The key-equal source rows go and their pairs stay; every figure the
    #   collapse outcome stated is what the ledger's own moving-average fold
    #   reads from the stored rows.
    # - Every hash held or retired before is still held or retired. The
    #   transfer between the two depots is retired as internal_transfer;
    #   each collapsed row as collapsed_duplicate, superseded by its paired
    #   target row.
    test "removing the pairs lands on the other outcome and retires every removed hash", ctx do
      rows = worked_example!(ctx, hashes: true)
      held_before = held_or_retired()
      preview = preview!(ctx)

      record = merge!(ctx, true, preview)
      Repo.query!("SET CONSTRAINTS ALL IMMEDIATE")

      refute Repo.get(Transaction, rows.s_div.id)
      refute Repo.get(Transaction, rows.s_buy_pair.id)
      assert Repo.get(Transaction, rows.t_div.id)
      assert Repo.get(Transaction, rows.t_buy_pair.id)
      assert held(ctx.target, ctx.meridian) == dec("85")
      assert balance(ctx.cash_t) == dec("6360")
      assert record.manifest["choices"] == %{"collapse_key_equal" => true}

      for %{security_id: security_id, after: stated} <- preview.outcomes[true].positions do
        assert {security_id, stored_figures(ctx.target, %{id: security_id})} ==
                 {security_id, {n(stated.quantity), n(stated.cost_basis), n(stated.avg_cost)}}
      end

      assert MapSet.subset?(held_before, held_or_retired())
      retired = Repo.all(from(r in RetiredImportHash, where: r.merge_record_id == ^record.id))

      assert MapSet.new(
               retired,
               &{&1.former_transaction_id, &1.reason, &1.superseded_by_transaction_id}
             ) ==
               MapSet.new([
                 {rows.transfer.id, :internal_transfer, nil},
                 {rows.s_div.id, :collapsed_duplicate, rows.t_div.id},
                 {rows.s_buy_pair.id, :collapsed_duplicate, rows.t_buy_pair.id}
               ])
    end

    # User story (§3, §12):
    # As the agent reading a merge preview to the operator,
    # I want every row the merge would remove to say whether an import hash
    # is retired with it,
    # so that I can say which removals the next import still recognises.
    #
    # Acceptance criteria:
    # - Of an imported and a hand-booked transfer between the two depots, and
    #   an imported and a hand-booked buy both depots carry, retires_hash is
    #   true for the imported one and false for the other: among the internal
    #   transfers, the key-equal pairs and the rows the collapse deletes.
    test "the preview says which removed rows retire an import hash", ctx do
      %{source: s, target: t, cash_t: cash_t, meridian: meridian} = ctx
      buy!(s, cash_t, meridian, "9", "80.00", ~D[2025-01-10])

      [imported, typed] =
        for {hash, day} <- [{"synthetic-import", ~D[2025-02-10]}, {nil, ~D[2025-02-11]}] do
          transfer =
            import_row!(
              %{
                portfolio_id: ctx.portfolio.id,
                type: "security_transfer",
                securities_account_id: s.id,
                counter_securities_account_id: t.id,
                security_id: meridian.id,
                quantity: "2",
                currency_code: "EUR",
                date: day
              },
              hash && hash <> "-transfer"
            )

          [buy, _twin] =
            for {depot, hash} <- [{s, hash}, {t, nil}],
                do: import_trade!("buy", {depot, cash_t}, meridian, {"5", "88.00"}, day, hash)

          %{transfer: transfer.id, buy: buy.id}
        end

      preview = preview!(ctx)

      assert Enum.map(preview.internal_transfers, &{&1.id, &1.retires_hash}) ==
               [{imported.transfer, true}, {typed.transfer, false}]

      assert Enum.map(preview.key_equal_pairs, &{&1.source_transaction_id, &1.retires_hash}) ==
               [{imported.buy, true}, {typed.buy, false}]

      assert Map.new(preview.outcomes[true].deleted, &{&1.id, &1.retires_hash}) == %{
               imported.transfer => true,
               imported.buy => true,
               typed.transfer => false,
               typed.buy => false
             }
    end
  end

  describe "the depot linearity (§7, §16 invariant 10)" do
    # User story:
    # As the operator merging two depots that both hold a security,
    # I want the merged depot's quantity of each security on every day to
    # be what both depots held together,
    # so that no booking is lost or counted twice by the merge.
    #
    # Acceptance criteria:
    # - At every date either depot has a row and today, the merged quantity
    #   per security equals the fold of both depots' kept rows (the
    #   transfers between them void, the collapsed rows left out).
    # - Before the first split of a security, that is the sum of both
    #   depots' quantities.
    test "at every date the merged quantity is the fold of both depots' kept rows", ctx do
      for collapse? <- [false, true] do
        ctx = fresh_pair!(ctx)
        rows = worked_example!(ctx)
        collapsed = if collapse?, do: [rows.s_div.id, rows.s_buy_pair.id], else: []
        oracle = daily_sums(ctx, collapsed)
        merge!(ctx, collapse?)

        assert merged_quantities(ctx, Map.keys(oracle)) == oracle
      end
    end

    # User story:
    # As the operator whose merged-away depot exchanged shares with a third
    # depot,
    # I want those transfers kept, now between the survivor and the third
    # depot, on whichever leg the merged-away depot stood,
    # so that the third depot's history is untouched.
    #
    # Acceptance criteria:
    # - A transfer from a third depot into the source, and one from the
    #   source to the third depot, name the target afterwards on that leg.
    # - The third depot's quantity is unchanged; the target holds what the
    #   source held.
    test "a transfer with a third depot is re-pointed on either leg", ctx do
      third = depot!(ctx.portfolio, ctx.cash_t, "Depot 3")
      buy!(third, ctx.cash_t, ctx.heron, "10", "100.00", ~D[2025-01-05])
      inbound = security_transfer!(ctx, third, ctx.source, ctx.heron, "4", ~D[2025-02-01])
      outbound = security_transfer!(ctx, ctx.source, third, ctx.heron, "1", ~D[2025-03-01])

      merge!(ctx, false)

      assert Repo.get!(Transaction, inbound.id).counter_securities_account_id == ctx.target.id
      assert Repo.get!(Transaction, inbound.id).securities_account_id == third.id
      assert Repo.get!(Transaction, outbound.id).securities_account_id == ctx.target.id
      assert Repo.get!(Transaction, outbound.id).counter_securities_account_id == third.id
      assert held(ctx.target, ctx.heron) == dec("3")
      assert held(third, ctx.heron) == dec("7")
    end

    # User story:
    # As the operator whose old and new depot each received the same
    # transfer from a third depot,
    # I want the preview to name that third depot and how its holding
    # changes when I remove the duplicate,
    # so that a collapse never changes a depot I was not shown.
    #
    # Acceptance criteria:
    # - The key-equal pair names both depot legs of the transfer.
    # - The collapse outcome lists the third depot, the security and its
    #   quantity before (2) and after (6); without collapse no third depot
    #   changes.
    # - After the apply with collapse, the third depot holds what the
    #   preview said.
    test "a collapsed transfer with a third depot names that depot and its change", ctx do
      third = depot!(ctx.portfolio, ctx.cash_t, "Depot 3")
      buy!(third, ctx.cash_t, ctx.heron, "10", "100.00", ~D[2025-01-05])
      security_transfer!(ctx, third, ctx.source, ctx.heron, "4", ~D[2025-02-01])
      security_transfer!(ctx, third, ctx.target, ctx.heron, "4", ~D[2025-02-01])

      preview = preview!(ctx)

      assert [pair] = preview.key_equal_pairs
      assert pair.securities_account_id == third.id
      assert pair.counter_securities_account_id == ctx.source.id

      assert preview.outcomes[false].other_depots == []

      assert [
               %{
                 securities_account_id: third_id,
                 securities_account_name: "Depot 3",
                 security_id: heron_id,
                 quantity_before: before,
                 quantity_after: after_collapse
               }
             ] = preview.outcomes[true].other_depots

      assert third_id == third.id
      assert heron_id == ctx.heron.id
      assert n(before) == dec("2")
      assert n(after_collapse) == dec("6")

      merge!(ctx, true, preview)

      assert held(third, ctx.heron) == dec("6")
      assert held(ctx.target, ctx.heron) == dec("4")
    end

    # User story (ADR-0050 §7, §16 invariant 12; the Sprint 35 closing act):
    # As the operator merging a depot whose security a third depot also
    # holds at a cost the ledger cannot state (a USD fund delivered in EUR,
    # with no security-currency leg),
    # I want that third depot's position left off the preview, since the
    # merge leaves it as it stands,
    # so that the preview lists only the positions it restates.
    #
    # Acceptance criteria:
    # - The third depot holds 5 with no cost basis and no average cost
    #   before and after the merge; neither outcome lists it.
    # - After the apply, the third depot still holds 5 and the target the
    #   source's 3.
    test "a third depot at an unknown cost the merge leaves as it stands is not listed", ctx do
      fund = create_security!(name: "Plover Dollar Fund", ticker: "PLVR", currency: "USD")

      third = depot!(ctx.portfolio, ctx.cash_t, "Depot 3")
      deliver!(ctx, third, fund, "5", ~D[2025-01-05], price: "40.00")
      deliver!(ctx, ctx.source, fund, "3", ~D[2025-01-06], price: "40.00")

      assert %{cost_basis: nil, avg_cost: nil} =
               third.portfolio_id
               |> Ledger.position_figures([fund.id])
               |> Map.fetch!(:figures)
               |> Map.fetch!({third.id, fund.id})

      preview = preview!(ctx)

      assert preview.outcomes[false].other_depots == []
      assert preview.outcomes[true].other_depots == []

      merge!(ctx, false, preview)

      assert held(third, fund) == dec("5")
      assert held(ctx.target, fund) == dec("3")
    end

    # User story (R-005, #1511; §16 invariant 12, its note of 2026-12-04;
    # ADR-0004's amendment of 2026-12-03):
    # As the operator whose merged-away depot received shares by a transfer
    # from a third depot, sold one, and holds a buy booked ahead,
    # I want the preview's figures before and after to be the ones the
    # holdings read states before and right after the apply,
    # so that I never confirm a merge against a cost the app will not read
    # afterwards.
    #
    # Acceptance criteria:
    # - The third depot bought 10 at 100.00 and transferred 4 to the source,
    #   which sold 1 at 150.00; the target bought 6 at 110.00: the preview
    #   states the source at 3 for 300, not 0, the target at 6 for 660, and
    #   the target after at 9 for 954.
    # - A buy of 2 on the source dated 30 days ahead is in no figure.
    test "shares from a third depot carry their cost into the preview", ctx do
      %{cash_t: cash_t, source: s, target: t, heron: heron} = ctx
      third = depot!(ctx.portfolio, cash_t, "Depot 3")
      buy!(third, cash_t, heron, "10", "100.00", ~D[2025-01-05])
      buy!(t, cash_t, heron, "6", "110.00", ~D[2025-01-10])
      security_transfer!(ctx, third, s, heron, "4", ~D[2025-02-01])
      sell!(s, ctx.cash_s, heron, "1", "150.00", ~D[2025-03-01])
      buy!(s, ctx.cash_s, heron, "2", "130.00", Date.add(Clock.today(), 30))

      preview = preview!(ctx)
      keep = preview.outcomes[false]
      assert figures(keep, heron, :source) == {dec("3"), dec("300"), dec("50")}
      assert figures(keep, heron, :target) == {dec("6"), dec("660"), dec("0")}
      assert figures(keep, heron, :after) == {dec("9"), dec("954"), dec("44")}
      assert stored_figures(s, heron) == {dec("3"), dec("300"), dec("100")}
      assert stored_figures(t, heron) == {dec("6"), dec("660"), dec("110")}

      merge!(ctx, false, preview)

      assert stored_figures(t, heron) == {dec("9"), dec("954"), dec("106")}
    end

    # User story (S35 closing act; §16 invariant 12):
    # As the operator merging a depot that traded shares with others,
    # I want the preview to list every other depot's position whose cost the
    # merge restates, on the split basis, and no other,
    # so that I see a third depot's cost move before confirming.
    #
    # Acceptance criteria:
    # - Heron, a chain: Depot 3 bought 10 at 100.00, the target 10 at
    #   200.00, the source 10 at 50.00; Depot 3 transferred 4 to the source,
    #   the source 5 to Depot 4, the target 2 to Depot 3, Depot 4 1 back to
    #   the source; the source sold 3. The source's transfers now carry the
    #   target's average: Depot 3's cost goes 1000 → 841.67, Depot 4's
    #   257.14 → 483.33.
    # - Kestrel, across a split: Depot 3 bought 10 at 100.00, the target 7 at
    #   110.00, the source 3 at 130.00 and transferred 2 to Depot 3; a 3:1
    #   split followed. Depot 3 goes from 36 for 1260 to 36 for 1232.
    # - Meridian, which Depot 3 holds and no transfer touched, is not listed.
    # - Each line's figures are the holdings read's before the apply and
    #   right after it.
    test "other depots whose cost the merge restates are listed, before and after", ctx do
      %{cash_t: ct, cash_s: cs, source: s, target: t} = ctx
      %{heron: heron, kestrel: kestrel, meridian: meridian} = ctx
      third = depot!(ctx.portfolio, ct, "Depot 3")
      fourth = depot!(ctx.portfolio, ct, "Depot 4")

      buy!(third, ct, heron, "10", "100.00", ~D[2025-01-05])
      buy!(t, ct, heron, "10", "200.00", ~D[2025-01-06])
      buy!(s, cs, heron, "10", "50.00", ~D[2025-01-07])
      security_transfer!(ctx, third, s, heron, "4", ~D[2025-02-01])
      security_transfer!(ctx, s, fourth, heron, "5", ~D[2025-02-10])
      security_transfer!(ctx, t, third, heron, "2", ~D[2025-02-11])
      security_transfer!(ctx, fourth, s, heron, "1", ~D[2025-02-12])
      sell!(s, cs, heron, "3", "150.00", ~D[2025-03-01])

      buy!(third, ct, kestrel, "10", "100.00", ~D[2025-01-05])
      buy!(t, ct, kestrel, "7", "110.00", ~D[2025-01-06])
      buy!(s, cs, kestrel, "3", "130.00", ~D[2025-01-07])
      security_transfer!(ctx, s, third, kestrel, "2", ~D[2025-02-01])
      split!(kestrel, ~D[2025-03-01], {3, 1})

      for depot <- [third, s], do: buy!(depot, ct, meridian, "1", "80.00", ~D[2025-01-05])

      # {which, depot, security, quantity, cost before, cost after}
      rows = [
        {"the first depot of the chain", third, heron, "8", "1000.00", "841.67"},
        {"the second depot of the chain", fourth, heron, "4", "257.14", "483.33"},
        {"across a split", third, kestrel, "36", "1260.00", "1232.00"}
      ]

      preview = preview!(ctx)
      refute preview.choice_required

      lines =
        Map.new(
          preview.outcomes[false].other_depots,
          &{{&1.securities_account_id, &1.security_id}, &1}
        )

      assert MapSet.new(Map.keys(lines)) ==
               MapSet.new(rows, fn {_, depot, security, _, _, _} -> {depot.id, security.id} end)

      for {which, depot, security, quantity, before, after_merge} <- rows do
        line = lines[{depot.id, security.id}]

        assert {which, n(line.quantity_before), n(line.quantity_after)} ==
                 {which, dec(quantity), dec(quantity)}

        assert {which, cents(line.before.cost_basis), cents(line.after.cost_basis)} ==
                 {which, before, after_merge}

        assert {which, stated(line.before)} == {which, stored_figures(depot, security)}
      end

      merge!(ctx, false, preview)

      for {which, depot, security, _, _, _} <- rows do
        assert {which, stated(lines[{depot.id, security.id}].after)} ==
                 {which, stored_figures(depot, security)}
      end
    end

    # User story:
    # As the operator whose two depots both held a security through a
    # reverse split,
    # I want the merge to scale the combined position once, as the ledger
    # would have if it had always been one depot, and to show me where that
    # differs from the two positions rounded apart,
    # so that a difference of one unit of the volume scale is explained,
    # not a surprise and not a refused merge.
    #
    # Acceptance criteria:
    # - One share in each depot and a 1:3 split: apart, each rounds to
    #   0.333333 (0.666666 together); combined, 2 → 0.666667.
    # - The preview lists the security, the split date and both figures
    #   with their difference of 0.000001; the merge applies, and the
    #   target holds 0.666667 afterwards.
    # - Before the split, the merged quantity is the sum of both.
    test "a split scales the combined position once; the rounding difference is listed", ctx do
      buy!(ctx.target, ctx.cash_t, ctx.heron, "1", "10.00", ~D[2025-01-10])
      buy!(ctx.source, ctx.cash_s, ctx.heron, "1", "10.00", ~D[2025-01-12])

      [split] = split!(ctx.heron, ~D[2025-03-01], {1, 3})

      assert held(ctx.target, ctx.heron) == dec("0.333333")
      assert held(ctx.source, ctx.heron) == dec("0.333333")

      preview = preview!(ctx)

      assert [difference] = preview.outcomes[false].rounding_differences
      assert difference.security_id == ctx.heron.id
      assert difference.date == ~D[2025-03-01]
      assert difference.split_transaction_id == split.id
      assert n(difference.combined) == dec("0.666667")
      assert n(difference.separate_sum) == dec("0.666666")
      assert n(difference.difference) == dec("0.000001")
      assert figures(preview.outcomes[false], ctx.heron, :after) |> elem(0) == dec("0.666667")

      oracle = daily_sums(ctx, [])
      merge!(ctx, false, preview)

      assert held(ctx.target, ctx.heron) == dec("0.666667")

      before_split =
        Map.filter(oracle, fn {{date, _security}, _quantity} ->
          Date.compare(date, ~D[2025-03-01]) == :lt
        end)

      merged = merged_quantities(ctx, Map.keys(oracle))
      assert Map.take(merged, Map.keys(before_split)) == before_split
      assert merged[{~D[2025-03-01], ctx.heron.id}] == dec("0.666667")
    end

    # User story:
    # As the operator whose depots both kept booking a security after its
    # reverse split,
    # I want the merge's own check to hold the merged depot to the sum of
    # both depots' bookings on every day after the split too, in exact
    # arithmetic,
    # so that a booking lost or doubled after a split can never commit.
    #
    # Acceptance criteria:
    # - One share in each depot, a 1:3 split, then a buy of 0.5 on the
    #   source and a sale of 0.1 on the target: the merge applies (the
    #   rounding of the combined position is not a failure) and the target
    #   holds 0.666667 + 0.5 - 0.1 = 1.066667.
    test "after a split, bookings on either side merge and the target holds the fold", ctx do
      buy!(ctx.target, ctx.cash_t, ctx.heron, "1", "10.00", ~D[2025-01-10])
      buy!(ctx.source, ctx.cash_s, ctx.heron, "1", "10.00", ~D[2025-01-12])

      split!(ctx.heron, ~D[2025-03-01], {1, 3})

      buy!(ctx.source, ctx.cash_s, ctx.heron, "0.5", "30.00", ~D[2025-04-01])
      sell!(ctx.target, ctx.cash_t, ctx.heron, "0.1", "31.00", ~D[2025-05-01])

      oracle = daily_sums(ctx, [])
      merge!(ctx, false)

      assert held(ctx.target, ctx.heron) == dec("1.066667")
      assert merged_quantities(ctx, Map.keys(oracle)) == oracle
    end

    # User story:
    # As the operator collapsing bookings both depots settled on one cash
    # account,
    # I want the preview to say when a later set balance of that cash
    # account absorbs a removed booking,
    # so that a collapse never moves a flow in my returns I was not shown.
    #
    # Acceptance criteria:
    # - Without collapse nothing moves; the collapse outcome lists, per
    #   collapsed row before the cash account's next anchor, the account, the
    #   anchor, its date and the row's cash leg, in the cash account's
    #   currency (closing act, #957).
    # - After the apply, the performance walk's flows differ from before by
    #   exactly the listed changes.
    test "a collapsed booking before a later anchor of its cash account is a listed flow", ctx do
      rows = worked_example!(ctx)

      {:ok, anchor} =
        Ledger.set_cash_balance(agent(), ctx.cash_t, %{date: ~D[2025-08-01], amount: "6000.00"})

      before = daily(ctx.portfolio)
      preview = preview!(ctx)

      assert preview.outcomes[false].flow_changes == []
      changes = preview.outcomes[true].flow_changes

      assert Enum.sort(
               Enum.map(
                 changes,
                 &{&1.kind, &1.cash_account_id, &1.transaction_id, &1.date, n(&1.change),
                  &1.currency_code, &1.collapsed_transaction_id}
               )
             ) ==
               Enum.sort([
                 {:absorbed, ctx.cash_t.id, anchor.id, ~D[2025-08-01], dec("50.00"), "EUR",
                  rows.s_div.id},
                 {:absorbed, ctx.cash_t.id, anchor.id, ~D[2025-08-01], dec("-440"), "EUR",
                  rows.s_buy_pair.id}
               ])

      merge!(ctx, true, preview)

      expected =
        Enum.reduce(changes, flows(before), fn %{date: date, change: change}, acc ->
          Map.update!(acc, date, &n(Decimal.add(&1, change)))
        end)

      assert flows(daily(ctx.portfolio)) == expected
    end

    # User story:
    # As the operator collapsing a delivery both depots recorded,
    # I want the preview to list the external flow the collapse removes,
    # with its value where the delivery carries a price,
    # so that I see how my time-weighted return changes before I choose.
    #
    # Acceptance criteria:
    # - Without collapse nothing is listed; the collapse outcome lists, per
    #   collapsed delivery, kind removed with the depot, the security, its
    #   date, the units the day's flow no longer carries and their value at
    #   the booked price (valued_at booked_price), or no value where the walk
    #   values the units at the day's price (valued_at market).
    # - After the apply, the performance walk's flow on a priced delivery's
    #   day differs from before by exactly the listed change.
    test "a collapsed delivery's external flow is listed as removed", ctx do
      %{source: s, target: t} = ctx
      s_in = deliver!(ctx, s, ctx.meridian, "10", ~D[2025-03-03], price: "80.00")
      deliver!(ctx, t, ctx.meridian, "10", ~D[2025-03-03], price: "80.00")
      s_bare = deliver!(ctx, s, ctx.kestrel, "4", ~D[2025-04-01])
      deliver!(ctx, t, ctx.kestrel, "4", ~D[2025-04-01])

      before = daily(ctx.portfolio)
      preview = preview!(ctx)

      assert preview.outcomes[false].flow_changes == []

      assert Enum.map(preview.outcomes[true].flow_changes, &flow_line/1) == [
               {:removed, s.id, ctx.meridian.id, nil, ~D[2025-03-03], dec("-10"), dec("-800"),
                "EUR", :booked_price, s_in.id},
               {:removed, s.id, ctx.kestrel.id, nil, ~D[2025-04-01], dec("-4"), nil, nil, :market,
                s_bare.id}
             ]

      merge!(ctx, true, preview)

      assert flows(daily(ctx.portfolio))[~D[2025-03-03]] ==
               n(Decimal.sub(flows(before)[~D[2025-03-03]], dec("800")))
    end

    # User story:
    # As the operator collapsing a booking both depots recorded, where a
    # view holds one of its two legs,
    # I want the preview to list the flow across that view's boundary the
    # collapse removes, and none for a view that holds both,
    # so that a view's time-weighted return never moves without my seeing it.
    #
    # Acceptance criteria:
    # - The collapse outcome lists kind boundary_removed for each view the
    #   booking straddles, with the source's depot, the security and the date:
    #   a transfer to a third depot with the units the view's flow no longer
    #   carries, valued at the day's price (valued_at market, no change); a
    #   buy with its cash account and the booked value (valued_at
    #   booked_value, no quantity), -440 where the view holds the depot and
    #   +440 where it holds the cash account. The buy is booked in USD and
    #   settled at 0.8 on a EUR account: its flow is stated in EUR. A transfer
    #   inside the portfolio is no flow of the portfolio's own walk, so
    #   nothing else is listed. Each is the only booking its merge collapses.
    # - Each view's flow on the day moves by exactly what is listed with the
    #   apply, and stays where nothing is.
    test "a collapsed booking that straddles a view is a listed boundary flow", ctx do
      %{meridian: meridian} = ctx
      dollars = create_security!(name: "Plover Dollar Fund", ticker: nil, currency: "USD")
      third = depot!(ctx.portfolio, ctx.cash_t, "Depot 3")
      [depots, cash] = for name <- ["Merged depots", "Broker cash"], do: bucket!(name)

      views = %{
        depots: view!("Depots", [depots]),
        cash: view!("Cash", [cash]),
        both: view!("Both", [depots, cash])
      }

      {moved_on, bought_on} = {~D[2025-05-12], ~D[2025-07-01]}
      put_quote!(meridian, moved_on, "90.00")

      transfer! = fn _pair, depot ->
        security_transfer!(ctx, depot, third, meridian, "5", moved_on)
      end

      buy_in_dollars! = fn pair, depot ->
        import_row!(%{
          portfolio_id: ctx.portfolio.id,
          securities_account_id: depot.id,
          cash_account_id: pair.cash_t.id,
          security_id: dollars.id,
          type: "buy",
          date: bought_on,
          quantity: "5",
          price: "110.00",
          currency_code: "USD",
          security_amount: "550.00",
          settlement_amount: "440.00",
          settlement_fx_rate: "0.8",
          gross_amount: "440.00"
        })
      end

      # What is listed: units, change, currency and how it is valued.
      moved = {dec("5"), nil, nil, :market}
      paid = &{nil, dec(&1), "EUR", :booked_value}

      # {what both depots booked, the booking, its security and day, and for
      #  each view the day's flow before, what is listed and the flow after}
      rows = [
        {"a transfer", transfer!, meridian, moved_on,
         depots: {"-900", moved, "-450"}, cash: {"0", nil, "0"}, both: {"-900", moved, "-450"}},
        {"a buy", buy_in_dollars!, dollars, bought_on,
         depots: {"880", paid.("-440"), "440"},
         cash: {"-880", paid.("440"), "-440"},
         both: {"0", nil, "0"}}
      ]

      for {label, book!, security, day, expected} <- rows do
        %{source: s, target: t} = pair = fresh_pair!(ctx)

        for depot <- [s, t],
            do: :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [depots.id])

        :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), pair.cash_t, [cash.id])
        buy!(s, pair.cash_s, meridian, "10", "80.00", ~D[2025-01-10])
        buy!(t, pair.cash_t, meridian, "10", "85.00", ~D[2025-01-12])
        [collapsed, _twin] = for depot <- [s, t], do: book!.(pair, depot)

        flows = fn -> for {view, _} <- expected, do: {view, view_flow(views[view], day)} end

        assert {label, flows.()} ==
                 {label, for({view, {before, _, _}} <- expected, do: {view, dec(before)})}

        preview = preview!(pair)

        for {view, {_before, listed, _after}} <- expected do
          changes =
            for change <- preview.outcomes[true].flow_changes,
                change.kind != :boundary_removed or change.view_id == views[view].id,
                do: {change.cash_account_id, flow_line(change)}

          cash_id = if label == "a buy", do: pair.cash_t.id

          lines =
            for {quantity, change, currency, valued_at} <- List.wrap(listed) do
              {cash_id,
               {:boundary_removed, s.id, security.id, views[view].id, day, quantity, change,
                currency, valued_at, collapsed.id}}
            end

          assert {label, view, changes} == {label, view, lines}
        end

        merge!(pair, true, preview)

        assert {label, flows.()} ==
                 {label, for({view, {_, _, later}} <- expected, do: {view, dec(later)})}
      end
    end
  end

  describe "view membership (§7 depot guards, the membership rule)" do
    # User story:
    # As the operator whose depots sit in the same views, some positions
    # filed apart, one deliberately in no view,
    # I want each position's view membership to stay what it was, and
    # nothing written twice,
    # so that a merge never moves history between views behind my back.
    #
    # Acceptance criteria:
    # - The source's override on a security the target does not hold moves
    #   onto the target, an explicitly empty one as explicitly empty (in no
    #   bucket, not the default).
    # - An override of the source that the target's effective set, or its own
    #   override, already equals is dropped as redundant.
    # - A dead override of the target on a security only the source holds,
    #   while the source's position inherits the default, is cleared so the
    #   moved rows keep the default.
    # - An override of the source on a security it has no booking of goes with
    #   the source, as one without rows; one of the target on such a security
    #   stays and is not the merge's to list.
    # - The preview states each position's plan; the record names each override
    #   the source had, the empty one as [], and why each dropped one went.
    test "an override is carried, dropped or cleared so every position keeps its set", ctx do
      long = bucket!("Long term")
      spec = bucket!("Speculative")

      for depot <- [ctx.source, ctx.target],
          do: :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [long.id])

      {s, t} = {{ctx.source, ctx.cash_s}, {ctx.target, ctx.cash_t}}

      # {position, the depots with a booking of it, override in the source,
      #  override in the target, the plan (nil: not listed), override and
      #  effective set afterwards}
      rows = [
        {"filed apart", [s], [spec.id], nil, :carry, {:explicit, [spec.id]}, [spec.id]},
        {"in no bucket", [s], [], nil, :carry, :explicit_empty, []},
        {"filed as the default", [s, t], [long.id], nil, :drop_redundant, :inherit, [long.id]},
        {"filed apart in both", [s], [spec.id], [spec.id], :drop_redundant,
         {:explicit, [spec.id]}, [spec.id]},
        {"a dead override of the target", [s], nil, [spec.id], :clear_target, :inherit,
         [long.id]},
        {"the source's, without a booking", [], [spec.id], nil, :drop_unheld, :inherit,
         [long.id]},
        {"the target's, without a booking", [], nil, [spec.id], nil, {:explicit, [spec.id]},
         [spec.id]}
      ]

      rows =
        for {label, holders, in_source, in_target, plan, override, buckets} <- rows do
          security = security!("Synthetic #{label}")

          for {depot, cash} <- holders,
              do: buy!(depot, cash, security, "3", "20.00", ~D[2025-02-20])

          for {depot, ids} <- [{ctx.source, in_source}, {ctx.target, in_target}],
              ids,
              do: :ok = Buckets.set_position_override(Actor.owner_ui(), depot, security, ids)

          {label, security, in_source, in_target, plan, override, buckets}
        end

      preview = preview!(ctx)

      for {label, security, in_source, in_target, plan, _override, _buckets} <- rows do
        stated = Enum.find(preview.position_buckets, &(&1.security_id == security.id))

        assert {label, stated && {stated.action, stated.source_override, stated.target_override}} ==
                 {label, plan && {plan, in_source, in_target}}
      end

      record = merge!(ctx, false, preview)

      for {label, security, _in_source, _in_target, _plan, override, buckets} <- rows do
        assert {label, Buckets.position_override(ctx.target.id, security.id),
                Buckets.effective_position_buckets(ctx.target.id, security.id)} ==
                 {label, override, buckets}
      end

      assert Enum.sort(record.source_snapshot["position_overrides"]) ==
               Enum.sort(
                 for {_, security, ids, _, _, _, _} <- rows,
                     ids,
                     do: %{"security_id" => security.id, "bucket_ids" => ids}
               )

      reasons = %{drop_redundant: "redundant", drop_unheld: "no_rows"}

      assert Enum.sort(record.manifest["position_bucket_overrides"]["dropped"]) ==
               Enum.sort(
                 for {_, security, _, _, plan, _, _} <- rows,
                     reason = reasons[plan],
                     do: %{"security_id" => security.id, "reason" => reason}
               )
    end

    # User story (ADR-0024; #965, #978):
    # As the operator whose source depot carries an override stored before
    # a position could hold only one scope bucket,
    # I want the preview to refuse the merge naming that position and those
    # buckets by their ids,
    # so that the merge never fails half-way on a write the bucket rules
    # refuse, and a stored name never sits inside the app's own sentence.
    #
    # Acceptance criteria:
    # - The source's override on a security the target does not hold, with
    #   two scope-dimension buckets, refuses as position_buckets_mismatch
    #   naming the position, the buckets and the rule, and writes nothing.
    # - With bucket ids in the printable range the detail reads #<id>, no
    #   charlist; the position's name is the guard's data, not its sentence.
    test "a carried override with two scope buckets is refused up front", ctx do
      buy!(ctx.source, ctx.cash_s, ctx.kestrel, "3", "20.00", ~D[2025-02-20])

      [one, two] =
        for name <- ["Scope A", "Scope B"],
            do: printable_bucket!(%{name: unique(name), dimension: "scope"})

      assert one.id in ?A..?Z and two.id in ?A..?Z

      # Stored the way an override was written before the one-scope rule.
      Repo.insert_all(
        "position_bucket_overrides",
        for(
          bucket <- [one, two],
          do: %{
            securities_account_id: ctx.source.id,
            security_id: ctx.kestrel.id,
            bucket_id: bucket.id
          }
        )
      )

      before = fingerprint()

      assert {:error, {:refused, guards}} = preview(ctx)

      assert %{code: :position_buckets_mismatch, detail: detail, positions: [position]} =
               Enum.find(guards, &(not &1.passed))

      [first, second] = Enum.sort([one.id, two.id])

      assert detail =~
               ~s[security ##{ctx.kestrel.id} carries an override in the source with more ] <>
                 ~s[than one scope bucket, ##{first}, ##{second}, stored before a position ] <>
                 ~s[could hold only one:]

      for stored <- [one.name, two.name, "Kestrel"], do: refute(detail =~ stored)
      assert position.security_name == "Kestrel Industrial Group NV"
      assert fingerprint() == before
    end
  end

  describe "journal and names (§7, §13, §16 invariant 11)" do
    # User story:
    # As the maintainer auditing a depot merge,
    # I want every row it moved or deleted journaled exactly once, each
    # bucket or override change as its one aggregate entry, and nothing
    # removed by a cascade,
    # so that the journal and the merge record reconstruct what happened.
    #
    # Acceptance criteria:
    # - Each moved or deleted transaction has exactly one journal entry under
    #   the merge's actor; unchanged rows have none.
    # - The carried override is one position_bucket_override update on the
    #   target and one delete on the source; the redundant one is one delete;
    #   the source's default set one depot_bucket_assignment entry; the
    #   source one securities_account delete; the target one update carrying
    #   the former names; the record one merge_record create — nothing else.
    # - No row disappears that the manifest does not list.
    test "one entry per touched row, one per aggregate, nothing else", ctx do
      rows = worked_example!(ctx)
      long = bucket!("Long term")
      spec = bucket!("Speculative")
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), ctx.source, [long.id])
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), ctx.target, [long.id])
      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.source, ctx.kestrel, [spec.id])
      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.source, ctx.meridian, [long.id])
      untouched = buy!(ctx.target, ctx.cash_t, ctx.heron, "1", "100.00", ~D[2025-12-01])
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
               Enum.sort([rows.transfer.id, rows.s_div.id, rows.s_buy_pair.id])

      moved = Enum.map(record.manifest["transactions"]["moved"], & &1["id"])
      assert Enum.sort(moved) == Enum.sort([rows.s_buy_a.id, rows.s_buy_b.id])
      assert Enum.sort(transaction_ids) == Enum.sort(Enum.map(deleted ++ moved, &to_string/1))

      assert Repo.aggregate(Transaction, :count) == count_before - length(deleted)
      assert Enum.all?(entries, &(&1.actor_label == "synthetic-agent"))

      by_type = Enum.frequencies_by(entries, &{&1.resource_type, &1.operation})

      assert Map.drop(by_type, [{"transaction", :update}, {"transaction", :delete}]) == %{
               {"position_bucket_override", :update} => 1,
               {"position_bucket_override", :delete} => 2,
               {"depot_bucket_assignment", :update} => 1,
               {"securities_account", :delete} => 1,
               {"securities_account", :update} => 1,
               {"merge_record", :create} => 1
             }

      assert record.manifest["position_bucket_overrides"]["carried"] == [
               %{"security_id" => ctx.kestrel.id, "bucket_ids" => [spec.id]}
             ]

      assert record.manifest["position_bucket_overrides"]["dropped"] == [
               %{"security_id" => ctx.meridian.id, "reason" => "redundant"}
             ]

      assert record.manifest["securities_account_buckets"]["removed"] == [long.id]
    end

    # User story:
    # As the operator whose next Portfolio Performance import still names
    # the merged-away depot,
    # I want its name and its former names to become former names of the
    # surviving depot,
    # so that the import books onto the survivor.
    #
    # Acceptance criteria:
    # - The target's former names gain the source's name and former names,
    #   in that order, after its own.
    test "the source's names become former names of the target", ctx do
      {:ok, source} =
        Portfolios.update_securities_account(agent(), ctx.source, %{name: "Depot 2 (older)"})

      {:ok, source} = Portfolios.update_securities_account(agent(), source, %{name: "Depot 2"})
      assert source.former_names == ["Depot 2 (older)"]
      buy!(source, ctx.cash_s, ctx.kestrel, "1", "40.00", ~D[2025-01-02])

      preview = preview!(ctx)
      assert preview.former_names.after == ["Depot 2", "Depot 2 (older)"]
      merge!(ctx, false, preview)

      assert Portfolios.get_securities_account(ctx.target.id).former_names ==
               ["Depot 2", "Depot 2 (older)"]
    end
  end

  describe "the merge record (§12)" do
    # User story:
    # As the agent whose merge call timed out,
    # I want a retry of the same pair to answer the merge that happened, and
    # a merge of the same source into another depot to be refused,
    # so that a retry never merges twice.
    #
    # Acceptance criteria:
    # - A retry of a completed merge of the same pair answers the original
    #   record and journals nothing.
    # - A merge or preview of an already merged source into another depot
    #   answers already_merged with the record and writes nothing.
    test "a retry answers the original record; another target is already_merged", ctx do
      worked_example!(ctx)
      %{id: id} = record = merge!(ctx, false)
      other = %{ctx | target: depot!(ctx.portfolio, ctx.cash_t, "Depot 3")}
      consent = %{plan_digest: record.plan_digest, collapse_key_equal: false}
      before = fingerprint()

      assert {:ok, %MergeRecord{id: ^id}, :already_applied} = try_merge(ctx, consent)
      assert {:error, {:already_merged, %MergeRecord{id: ^id}}} = try_merge(other, consent)
      assert {:error, {:already_merged, %MergeRecord{id: ^id}}} = preview(other)

      assert fingerprint() == before
    end
  end

  describe "refusals and consent (§7 depot guards, §8, §10, §16 invariant 13)" do
    # User story (with #965, #978; ADR-0054 §4):
    # As the operator about to merge the wrong pair of depots,
    # I want every merge the guards forbid refused with a named reason before
    # anything is written,
    # so that a depot of another portfolio, other default buckets, a
    # position whose view membership would change, the depot itself or a
    # vanished one can never be merged.
    #
    # Acceptance criteria:
    # - Each guard answers {:refused, guards} naming its code, on the preview
    #   and on the apply, and every table is unchanged.
    # - The two bucket refusals name each depot's buckets and the position by
    #   their ids, "no bucket" for none, never by a stored name; the position
    #   one carries its positions as data too, so a page can say it in the
    #   operator's language (L5a).
    # - A target deleted without a merge is said not to exist, and nothing of a
    #   merge is added.
    # - An unknown source answers not_found.
    test "each guard refuses with its code and writes nothing", ctx do
      worked_example!(ctx)
      long = bucket!("Long term")
      spec = bucket!("Speculative")
      # Both depots hold Meridian, and the source's sits in another bucket.
      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.source, ctx.meridian, [spec.id])

      tagged = depot!(ctx.portfolio, ctx.cash_t, "Tagged depot")
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), tagged, [long.id])

      elsewhere = portfolio!("Elsewhere")
      foreign = depot!(elsewhere, cash!(elsewhere, "Abroad cash"), "Depot abroad")
      gone = depot!(ctx.portfolio, ctx.cash_t, "Gone")
      {:ok, _} = Portfolios.delete_securities_account(Actor.owner_ui(), gone)

      cases = [
        {:same_account, ctx.source},
        {:buckets_mismatch, tagged},
        {:portfolio_mismatch, foreign},
        {:not_live, gone},
        {:position_buckets_mismatch, ctx.target}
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
          {code, Enum.find(guards, &(&1.code == code))}
        end

      assert refused.not_live.detail == "securities account ##{gone.id} does not exist"

      assert refused.buckets_mismatch.detail =~
               "the source depot defaults to no bucket and the target depot to " <>
                 "the bucket ##{long.id}: view membership"

      position = refused.position_buckets_mismatch

      assert position.detail =~
               "security ##{ctx.meridian.id} sits in the bucket ##{spec.id} in the source " <>
                 "and in no bucket in the target:"

      refute position.detail =~ "##{ctx.kestrel.id}"

      for stored <- [long.name, spec.name, "Meridian"],
          %{detail: detail} <- [refused.buckets_mismatch, position],
          do: refute(detail =~ stored)

      assert position.positions == [
               %{
                 security_id: ctx.meridian.id,
                 security_name: "Meridian Global Equity ETF",
                 source_buckets: [spec.id],
                 target_buckets: [],
                 action: :refuse
               }
             ]

      assert preview(%{ctx | source: gone}) == {:error, :not_found}
      assert fingerprint() == before
    end

    # User story:
    # As the operator who picks as the target a depot an earlier merge took
    # away,
    # I want the refusal to name the depot it went into,
    # so that I merge into the survivor instead.
    #
    # Acceptance criteria:
    # - The preview and the apply answer not_live, naming the survivor, and
    #   every table is unchanged.
    test "a target merged away names the depot it went into", ctx do
      buy!(ctx.source, ctx.cash_s, ctx.kestrel, "2", "40.00", ~D[2025-01-02])
      survivor = depot!(ctx.portfolio, ctx.cash_t, "Depot 3")
      merge!(%{ctx | source: ctx.target, target: survivor}, false)
      before = fingerprint()

      assert {:error, {:refused, guards}} = preview(ctx)

      assert %{code: :not_live, detail: detail} = Enum.find(guards, &(not &1.passed))
      assert detail =~ "(it was merged into securities account ##{survivor.id})"

      assert {:error, {:refused, [_same, %{code: :not_live, detail: ^detail}]}} =
               try_merge(ctx, %{plan_digest: "sha256:whatever", collapse_key_equal: false})

      assert fingerprint() == before
    end

    # User story:
    # As the operator who approved a preview an hour ago,
    # I want the merge refused when a booking of either depot changed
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

      {:ok, _} = Ledger.update_transaction(agent(), rows.s_buy_b, %{price: "42.00"})
      before = fingerprint()

      assert {:error, {:plan_changed, fresh}} =
               try_merge(ctx, %{plan_digest: preview.plan_digest, collapse_key_equal: false})

      assert fresh.plan_digest != preview.plan_digest

      assert figures(fresh.outcomes[false], ctx.kestrel, :after) ==
               {dec("25"), dec("1050"), dec("0")}

      assert fingerprint() == before

      assert {:error, {:invalid, :plan_digest, _}} = try_merge(ctx, %{collapse_key_equal: false})

      assert {:error, {:choice_required, :collapse_key_equal, 2}} =
               try_merge(ctx, %{plan_digest: fresh.plan_digest})

      assert fingerprint() == before

      assert {:ok, _record, :applied} =
               try_merge(ctx, %{plan_digest: fresh.plan_digest, collapse_key_equal: false})
    end

    # User story (§10, its note of 2026-12-04; R-005, #1511; §16
    # invariant 13):
    # As the operator who approved a preview while the agent was still
    # correcting a booking,
    # I want the merge refused when any row behind the figures I saw changed
    # since, a third depot's and a split included,
    # so that my consent never covers a row I did not see in its current
    # state.
    #
    # Acceptance criteria:
    # - The price of a third depot's buy, which the cost fold reads, and a
    #   new split of a security either depot holds move a figure: the source
    #   stands at 4 for 360.00 after the price's edit.
    # - The day of a source buy and a row's updated_at alone move none; the
    #   digest changes all the same.
    # - Each answers plan_changed and journals nothing.
    test "an edit to a row behind the preview answers plan_changed", ctx do
      %{heron: heron, kestrel: kestrel, source: s, cash_t: cash_t} = ctx
      third = depot!(ctx.portfolio, cash_t, "Depot 3")
      third_buy = buy!(third, cash_t, heron, "10", "100.00", ~D[2025-01-05])
      security_transfer!(ctx, third, s, heron, "4", ~D[2025-02-01])
      own_buy = buy!(s, ctx.cash_s, kestrel, "2", "40.00", ~D[2025-01-02])
      buy!(ctx.target, cash_t, kestrel, "3", "40.00", ~D[2025-01-03])

      change = fn booking, attrs ->
        {:ok, _} = Ledger.update_transaction(agent(), booking, attrs)
      end

      for {edit, run, moves_a_figure?} <- [
            {"a third depot's price", fn -> change.(third_buy, %{price: "90.00"}) end, true},
            {"a split", fn -> split!(kestrel, ~D[2025-09-01], {2, 1}) end, true},
            {"a booking's day", fn -> change.(own_buy, %{date: ~D[2025-01-04]}) end, false},
            {"updated_at alone", fn -> touch!(Repo.reload!(own_buy)) end, false}
          ] do
        preview = preview!(ctx)
        run.()
        mark = journal_mark()

        assert {^edit, {:error, {:plan_changed, fresh}}} =
                 {edit, try_merge(ctx, %{plan_digest: preview.plan_digest})}

        moved? = Map.delete(fresh, :plan_digest) != Map.delete(preview, :plan_digest)
        assert {edit, moved?} == {edit, moves_a_figure?}
        assert {edit, journal_mark()} == {edit, mark}
      end

      assert figures(preview!(ctx).outcomes[false], heron, :source) ==
               {dec("4"), dec("360"), dec("0")}
    end

    # User story (§10; R-005, #1511):
    # As the agent waiting for the operator's yes to a preview,
    # I want a booking the merge has nothing to do with to leave the plan as
    # it was approved,
    # so that a merge is refused only where something behind it moved.
    #
    # Acceptance criteria:
    # - After the preview a third depot buys a security the source never held,
    #   and a depot of another portfolio buys the source's own: the digest
    #   stays the approved one after each, and the merge applies under it.
    test "a booking outside the merge leaves the approved plan standing", ctx do
      buy!(ctx.source, ctx.cash_s, ctx.kestrel, "2", "40.00", ~D[2025-01-02])
      buy!(ctx.target, ctx.cash_t, ctx.kestrel, "3", "40.00", ~D[2025-01-03])

      third = {depot!(ctx.portfolio, ctx.cash_t, "Depot 3"), ctx.cash_t}
      elsewhere = portfolio!("Elsewhere")
      abroad = cash!(elsewhere, "Abroad cash")
      foreign = {depot!(elsewhere, abroad, "Depot abroad"), abroad}

      approved = preview!(ctx).plan_digest

      for {booking, {depot, cash}, security} <- [
            {"a security the source never held", third, ctx.heron},
            {"the source's security in another portfolio", foreign, ctx.kestrel}
          ] do
        buy!(depot, cash, security, "1", "50.00", ~D[2025-02-01])
        assert {booking, preview!(ctx).plan_digest} == {booking, approved}
      end

      assert {:ok, _record, :applied} = try_merge(ctx, %{plan_digest: approved})
    end

    # User story (with #1159's flaw, on the collapse choice):
    # As the operator reading back an agent's merge of two depots that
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
        pair = fresh_pair!(ctx)
        buy!(pair.source, pair.cash_s, ctx.kestrel, "2", "40.00", ~D[2025-01-02])
        buy!(pair.target, pair.cash_t, ctx.kestrel, "3", "40.00", ~D[2025-01-02])

        preview = preview!(pair)
        refute preview.choice_required
        assert preview.outcomes[false] == preview.outcomes[true]

        assert {:ok, record, :applied} =
                 try_merge(pair, Map.put(choice, :plan_digest, preview.plan_digest))

        assert {choice, record.manifest["choices"], held(pair.target, ctx.kestrel)} ==
                 {choice, %{"collapse_key_equal" => nil}, dec("5")}
      end
    end
  end

  # --- the merge ----------------------------------------------------------------

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp preview(ctx), do: Lifecycle.preview_depot_merge(ctx.source.id, ctx.target.id)

  defp preview!(ctx) do
    {:ok, preview} = preview(ctx)
    preview
  end

  defp try_merge(ctx, consent),
    do: Lifecycle.merge_depot(agent(), ctx.source.id, ctx.target.id, consent)

  defp merge!(ctx, collapse?, preview \\ nil) do
    digest = (preview || preview!(ctx)).plan_digest

    {:ok, record, :applied} =
      try_merge(ctx, %{plan_digest: digest, collapse_key_equal: collapse?})

    record
  end

  # --- world ------------------------------------------------------------------

  # The shared example, and 5 Heron bought at 100 in the target, which the
  # merge does not touch.
  defp worked_example!(ctx, opts \\ []) do
    rows =
      depot_example!(
        {ctx.source, ctx.cash_s},
        {ctx.target, ctx.cash_t},
        {ctx.meridian, ctx.kestrel},
        opts
      )

    untouched = buy!(ctx.target, ctx.cash_t, ctx.heron, "5", "100.00", ~D[2025-03-20])
    Map.put(rows, :t_buy_c, untouched)
  end

  # A second pair of depots in the same portfolio, for a test that merges
  # twice.
  defp fresh_pair!(ctx) do
    cash_t = cash!(ctx.portfolio, unique("Broker cash"))
    cash_s = cash!(ctx.portfolio, unique("Broker cash"))

    %{
      ctx
      | cash_t: cash_t,
        cash_s: cash_s,
        target: depot!(ctx.portfolio, cash_t, unique("Depot")),
        source: depot!(ctx.portfolio, cash_s, unique("Depot"))
    }
  end

  defp portfolio!(name) do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: name, base_currency_code: "EUR"})

    portfolio
  end

  defp security!(name), do: create_security!(name: name, ticker: nil)

  defp buy!(depot, cash, security, quantity, price, date),
    do: import_trade!("buy", {depot, cash}, security, {quantity, price}, date)

  defp deliver!(ctx, depot, security, quantity, date, attrs \\ []),
    do:
      delivery!(
        %{portfolio: ctx.portfolio, depot: depot},
        "inbound_delivery",
        security,
        quantity,
        date,
        attrs
      )

  defp sell!(depot, cash, security, quantity, price, date),
    do: import_trade!("sell", {depot, cash}, security, {quantity, price}, date)

  # --- oracles ----------------------------------------------------------------

  # `{date, security_id} => quantity`: at the end of every date either depot
  # has a row on, every split date and today, the fold of both depots' rows
  # before the merge — the transfers between them void, the collapsed rows
  # left out — as one depot, from the ledger's own position fold.
  defp daily_sums(ctx, collapsed_ids) do
    ids = [ctx.source.id, ctx.target.id]

    rows =
      Repo.all(
        from(t in Transaction,
          where: t.securities_account_id in ^ids or t.counter_securities_account_id in ^ids
        )
      )

    securities = rows |> Enum.map(& &1.security_id) |> Enum.uniq()

    splits =
      Repo.all(
        from(t in Transaction,
          where:
            t.type == "split" and t.portfolio_id == ^ctx.portfolio.id and
              t.security_id in ^securities
        )
      )

    kept =
      rows
      |> Enum.reject(&(&1.id in collapsed_ids))
      |> Enum.reject(&internal_transfer?(&1, ctx))
      |> Enum.map(&relabel(&1, ctx))

    dates = Enum.uniq([Portfolixir.Clock.today() | Enum.map(rows ++ splits, & &1.date)])

    for date <- dates, security <- securities, into: %{} do
      positions =
        (kept ++ splits)
        |> Enum.filter(&(Date.compare(&1.date, date) != :gt))
        |> Positions.calculate()

      {{date, security}, n(Map.get(positions, {ctx.target.id, security}, dec("0")))}
    end
  end

  defp internal_transfer?(%{type: "security_transfer"} = row, ctx),
    do:
      Enum.sort([row.securities_account_id, row.counter_securities_account_id]) ==
        Enum.sort([ctx.source.id, ctx.target.id])

  defp internal_transfer?(_row, _ctx), do: false

  defp relabel(row, ctx) do
    swap = fn
      id when id == ctx.source.id -> ctx.target.id
      id -> id
    end

    %{
      row
      | securities_account_id: swap.(row.securities_account_id),
        counter_securities_account_id: swap.(row.counter_securities_account_id)
    }
  end

  defp merged_quantities(ctx, keys) do
    rows = Repo.all(from(t in Transaction, where: t.portfolio_id == ^ctx.portfolio.id))

    Map.new(keys, fn {date, security} = key ->
      positions =
        rows |> Enum.filter(&(Date.compare(&1.date, date) != :gt)) |> Positions.calculate()

      {key, n(Map.get(positions, {ctx.target.id, security}, dec("0")))}
    end)
  end

  # The figures of one side of a preview's line, as stored_figures/2 reads
  # them of the ledger.
  defp stated(side), do: {n(side.quantity), n(side.cost_basis), n(side.avg_cost)}

  defp cents(value), do: value |> Decimal.round(2) |> Decimal.to_string()

  # One listed flow change, decimals normalized.
  defp flow_line(change) do
    {change.kind, change.securities_account_id, change.security_id, change.view_id, change.date,
     change.quantity && n(change.quantity), change.change && n(change.change),
     change.currency_code, change.valued_at, change.collapsed_transaction_id}
  end

  defp position(outcome, security),
    do: Enum.find(outcome.positions, &(&1.security_id == security.id))

  defp figures(outcome, security, side) do
    %{quantity: quantity, cost_basis: cost, realized_result: realized} =
      Map.fetch!(position(outcome, security), side)

    {n(quantity), n(cost), n(realized)}
  end

  defp dec(value), do: value |> Decimal.new() |> Decimal.normalize()
  defp n(%Decimal{} = value), do: Decimal.normalize(value)
end
