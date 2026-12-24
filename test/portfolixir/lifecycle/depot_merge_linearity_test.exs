defmodule Portfolixir.Lifecycle.DepotMergeLinearityTest do
  # The depot linearity of ADR-0050 §7 and §16 invariant 10 (risk-tier:
  # quantity identity, ADR-0036): at every date the merged quantity per
  # security is the fold of both depots' kept rows, each split scaling the
  # combined position once -- the sum before the first split, the rounding
  # difference of a split listed, never a failure -- and the costs and flows
  # a merge changes in other depots and in views are listed, before and
  # after.
  #
  # Every name, amount and quantity is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 2]

  import Portfolixir.DepotMergeWorld,
    only: [
      buy!: 6,
      figures: 3,
      fresh_pair!: 1,
      merge!: 2,
      merge!: 3,
      preview!: 1,
      stated: 1,
      two_depots!: 0,
      worked_example!: 1
    ]

  import Portfolixir.MergeWorlds,
    only: [
      daily: 1,
      dec: 1,
      flows: 1,
      held: 2,
      import_row!: 1,
      import_trade!: 5,
      stored_figures: 2,
      view_flow: 2
    ]

  import Portfolixir.WorldFixtures,
    only: [
      bucket!: 1,
      create_security!: 1,
      delivery!: 6,
      depot!: 3,
      put_quote!: 3,
      security_transfer!: 6,
      split!: 3,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Positions
  alias Portfolixir.Ledger.Transaction

  setup do
    two_depots!()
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
      assert dec(before) == dec("2")
      assert dec(after_collapse) == dec("6")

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
        {"the first depot of the chain", third, heron, "8", "1000", "841.67"},
        {"the second depot of the chain", fourth, heron, "4", "257.14", "483.33"},
        {"across a split", third, kestrel, "36", "1260", "1232"}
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

        assert {which, dec(line.quantity_before), dec(line.quantity_after)} ==
                 {which, dec(quantity), dec(quantity)}

        assert {which, digits(line.before.cost_basis, 2), digits(line.after.cost_basis, 2)} ==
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
      assert dec(difference.combined) == dec("0.666667")
      assert dec(difference.separate_sum) == dec("0.666666")
      assert dec(difference.difference) == dec("0.000001")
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
                 &{&1.kind, &1.cash_account_id, &1.transaction_id, &1.date, dec(&1.change),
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
          Map.update!(acc, date, &dec(Decimal.add(&1, change)))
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
               dec(Decimal.sub(flows(before)[~D[2025-03-03]], dec("800")))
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

  defp agent, do: Actor.api_token_rw("synthetic-agent")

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

    dates = Enum.uniq([Clock.today() | Enum.map(rows ++ splits, & &1.date)])

    for date <- dates, security <- securities, into: %{} do
      positions =
        (kept ++ splits)
        |> Enum.filter(&(Date.compare(&1.date, date) != :gt))
        |> Positions.calculate()

      {{date, security}, dec(Map.get(positions, {ctx.target.id, security}, dec("0")))}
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

      {key, dec(Map.get(positions, {ctx.target.id, security}, dec("0")))}
    end)
  end

  # One listed flow change, decimals normalized.
  defp flow_line(change) do
    {change.kind, change.securities_account_id, change.security_id, change.view_id, change.date,
     change.quantity && dec(change.quantity), change.change && dec(change.change),
     change.currency_code, change.valued_at, change.collapsed_transaction_id}
  end
end
