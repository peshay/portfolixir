defmodule Portfolixir.Lifecycle.DepotMergeTest do
  # The merge of one depot into another, as the operator previews it and the
  # agent runs it (ADR-0050 §7, §8, §12 and §13; risk-tier: quantity identity
  # and idempotency, ADR-0036): the worked example, the view membership of
  # each position, the journal and the merge record. Of §16 it holds the
  # depot half of invariant 4 (the held-or-retired hash set only grows) and 11
  # (one journal entry per moved or deleted row, one aggregate entry per
  # bucket or override change, no cascade). Beside it stand
  # depot_merge_linearity_test.exs (every quantity, cost and flow the merge
  # moves), depot_merge_refusals_test.exs (what it refuses, and the consent it
  # asks for) and depot_merge_reimport_test.exs; the API half is the
  # controller test.
  #
  # Every name, amount and quantity is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, fingerprint: 0, journal_mark: 0]

  import Portfolixir.DepotMergeWorld,
    only: [
      buy!: 6,
      figures: 3,
      fresh_pair!: 1,
      merge!: 2,
      merge!: 3,
      position: 2,
      preview: 1,
      preview!: 1,
      try_merge: 2,
      two_depots!: 0,
      worked_example!: 1,
      worked_example!: 2
    ]

  import Portfolixir.MergeWorlds,
    only: [
      balance: 1,
      daily: 1,
      dec: 1,
      held: 2,
      held_or_retired: 0,
      import_row!: 2,
      import_trade!: 6,
      stored_figures: 2
    ]

  import Portfolixir.WorldFixtures,
    only: [
      bucket!: 1,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      depot!: 3,
      printable_bucket!: 1,
      unique: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle.MergeRecord
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Costs
  alias Portfolixir.Portfolios.RealizedGains

  setup do
    two_depots!()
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
      assert dec(position(keep, ctx.meridian).after.avg_cost) == dec(Decimal.div(7710, 90))
      assert keep.rounding_differences == []

      assert keep.cash_accounts == []
      assert [cash_line] = collapse.cash_accounts

      assert {cash_line.id, dec(cash_line.balance_before), dec(cash_line.balance_after)} ==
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

      for position <- preview.outcomes[true].positions do
        %{security_id: security_id, after: stated} = position

        assert {security_id, stored_figures(ctx.target, %{id: security_id})} ==
                 {security_id,
                  {dec(stated.quantity), dec(stated.cost_basis), dec(stated.avg_cost)}}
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
        for {hash, day} <- [{"depot-merge-import", ~D[2025-02-10]}, {nil, ~D[2025-02-11]}] do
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

    # User story (§8):
    # As the operator asked which bookings both depots carry,
    # I want every booking paired with at most one twin,
    # so that a collapse never removes a booking that has no twin of its own.
    #
    # Acceptance criteria:
    # - Two buys of 2 Meridian at 80 in the source and one in the target, all on
    #   one day, are one pair: the lower id of the two and the target's. With
    #   the collapse that one is gone and the target holds 4; without it all
    #   three stay and it holds 6.
    test "equal bookings pair one to one, lowest id first", ctx do
      for {collapse?, gone, quantity} <- [{true, 1, "4"}, {false, 0, "6"}] do
        pair = fresh_pair!(ctx)

        [first, _second, twin] =
          booked =
          for depot <- [pair.source, pair.source, pair.target],
              do: buy!(depot, ctx.cash_t, ctx.meridian, "2", "80.00", ~D[2025-03-03]).id

        preview = preview!(pair)

        assert Enum.map(
                 preview.key_equal_pairs,
                 &{&1.source_transaction_id, &1.target_transaction_id}
               ) == [{first, twin}]

        merge!(pair, collapse?, preview)

        kept =
          Repo.all(
            from(t in Transaction,
              where: t.securities_account_id == ^pair.target.id,
              order_by: t.id,
              select: t.id
            )
          )

        assert {collapse?, kept, held(pair.target, ctx.meridian)} ==
                 {collapse?, Enum.drop(booked, gone), dec(quantity)}
      end
    end

    # User story (#1689; ADR-0004, amendment of 2026-12-24):
    # As the operator collapsing a buy both depots carry, dated ahead,
    # I want the cash balances beside the choice to count it from its date,
    # so that the preview states the balance my account shows, before and after.
    #
    # Acceptance criteria:
    # - The account holds 1,000; both depots buy 3 at 50 through it next month.
    # - The collapse outcome reads 1,000 before and after, as the account's own
    #   balance does after the merge.
    test "a collapsed buy dated ahead moves no cash balance before its day", ctx do
      deposit!(%{portfolio: ctx.portfolio, cash: ctx.cash_t}, "1000", ~D[2025-01-02])

      for depot <- [ctx.source, ctx.target],
          do: buy!(depot, ctx.cash_t, ctx.meridian, "3", "50.00", day(30))

      preview = preview!(ctx)
      assert [_pair] = preview.key_equal_pairs

      assert [%{balance_before: before, balance_after: after_collapse}] =
               preview.outcomes[true].cash_accounts

      assert {dec(before), dec(after_collapse)} == {dec("1000"), dec("1000")}

      merge!(ctx, true, preview)

      assert balance(ctx.cash_t) == dec("1000")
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
    #   the source, as one without rows, also where the target holds the
    #   security: its position keeps the default. One of the target on a
    #   security the source has no booking of stays and is not the merge's to
    #   list.
    # - The preview states each position's plan; the record names each override
    #   the source had, the empty one as [], and why each dropped one went.
    #   Each went with one journal entry.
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
        {"the source's, on one only the target holds", [t], [spec.id], nil, :drop_unheld,
         :inherit, [long.id]},
        {"the target's, without a booking", [], nil, [spec.id], nil, {:explicit, [spec.id]},
         [spec.id]}
      ]

      rows =
        for {label, holders, in_source, in_target, plan, override, buckets} <- rows do
          security = create_security!(name: "Synthetic #{label}", ticker: nil)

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

      mark = journal_mark()
      record = merge!(ctx, false, preview)

      for {label, security, _in_source, _in_target, _plan, override, buckets} <- rows do
        assert {label, Buckets.position_override(ctx.target.id, security.id),
                Buckets.effective_position_buckets(ctx.target.id, security.id)} ==
                 {label, override, buckets}
      end

      overrides =
        for {_, security, ids, _, _, _, _} <- rows,
            ids,
            do: %{"security_id" => security.id, "bucket_ids" => ids}

      assert Enum.sort(record.source_snapshot["position_overrides"]) == Enum.sort(overrides)

      removed =
        for entry <- entries_since(mark),
            entry.resource_type == "position_bucket_override",
            entry.before["securities_account_id"] == ctx.source.id,
            do: Map.take(entry.before, ["security_id", "bucket_ids"])

      assert Enum.sort(removed) == Enum.sort(overrides)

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

  describe "the cost a dropped transfer takes along (§5, amended 2027-01-01)" do
    # User story (#1506; N-29 of the security review of 2026-11-11, D-6):
    # As the operator folding one depot into another,
    # I want every security transfer the merge drops to state the fees and
    # taxes booked on it, in their own currency,
    # so that I know which costs leave the cost report with it.
    #
    # Acceptance criteria:
    # - Each dropped transfer carries its fees and taxes in the currency the
    #   cost report reads them in: the currency of the cash account on the
    #   booking, its own where it names none.
    # - The sums are one line per currency, never added across two.
    # - The cost report loses exactly those: 7.00 and 1.00 EUR, and the one
    #   USD cost it named as excluded for want of a rate.
    # - The record's manifest holds each transfer's figures; the equal
    #   bookings a collapse removes carry none.
    test "each dropped transfer states what leaves the cost report", ctx do
      heron_usd = create_security!(name: "Heron USD", ticker: nil, currency: "USD")
      rows = worked_example!(ctx)
      cash = %{cash_account_id: ctx.cash_s.id}

      booked =
        for {security, costs, day} <- [
              {ctx.meridian, %{fees: "4.00", taxes: "1.00"}, ~D[2025-05-11]},
              {heron_usd, %{fees: "2.00"}, ~D[2025-05-12]},
              {heron_usd, Map.put(cash, :fees, "3.00"), ~D[2025-05-13]}
            ],
            do: transfer!(ctx, security, costs, day)

      [in_eur, in_usd, on_cash] = Enum.map(booked, & &1.id)
      before = Costs.report(base_currency: "EUR")
      preview = preview!(ctx)

      assert Enum.map(
               preview.internal_transfers,
               &{&1.id, dec(&1.fees), dec(&1.taxes), &1.currency_code}
             ) == [
               {rows.transfer.id, dec("0"), dec("0"), "EUR"},
               {in_eur, dec("4"), dec("1"), "EUR"},
               {in_usd, dec("2"), dec("0"), "USD"},
               {on_cash, dec("3"), dec("0"), "EUR"}
             ]

      assert Enum.map(
               preview.internal_transfer_costs,
               &{&1.currency_code, dec(&1.fees), dec(&1.taxes)}
             ) == [{"EUR", dec("7"), dec("1")}, {"USD", dec("2"), dec("0")}]

      record = merge!(ctx, true, preview)
      assert {before.excluded.count, before.excluded.currencies} == {1, ["USD"]}
      assert [%{fees_total: fees, taxes_total: taxes}] = before.annual
      assert {dec(fees), dec(taxes)} == {dec("7"), dec("1")}

      afterwards = Costs.report(base_currency: "EUR")
      assert {afterwards.annual, afterwards.excluded.count} == {[], 0}

      costs =
        for %{"id" => id, "reason" => reason} = row <- record.manifest["transactions"]["deleted"],
            do: {id, reason, row["currency_code"], row["fees"], row["taxes"]}

      assert Enum.sort(costs) ==
               Enum.sort([
                 {rows.transfer.id, "internal_transfer", "EUR", "0", "0"},
                 {in_eur, "internal_transfer", "EUR", "4", "1"},
                 {in_usd, "internal_transfer", "USD", "2", "0"},
                 {on_cash, "internal_transfer", "EUR", "3", "0"},
                 {rows.s_div.id, "collapsed_duplicate", nil, nil, nil},
                 {rows.s_buy_pair.id, "collapsed_duplicate", nil, nil, nil}
               ])
    end
  end

  # One unit of `security` moved from the source to the target, with the costs
  # booked on it.
  defp transfer!(ctx, security, costs, date) do
    import_row!(
      Map.merge(
        %{
          portfolio_id: ctx.portfolio.id,
          securities_account_id: ctx.source.id,
          counter_securities_account_id: ctx.target.id,
          security_id: security.id,
          type: "security_transfer",
          date: date,
          quantity: "1",
          currency_code: security.currency_code
        },
        costs
      ),
      nil
    )
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")
end
