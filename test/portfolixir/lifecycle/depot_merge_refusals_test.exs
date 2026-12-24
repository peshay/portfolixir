defmodule Portfolixir.Lifecycle.DepotMergeRefusalsTest do
  # What the depot merge refuses, and the consent it asks for (ADR-0050 §7,
  # §8, §10 and §16 invariant 13; risk-tier, ADR-0036): each refusal answers
  # its code and leaves every table unchanged; a stale digest answers
  # plan_changed and writes nothing. The same over the wire is the controller
  # test.
  #
  # Every name, amount and quantity is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0, journal_mark: 0]

  import Portfolixir.DepotMergeWorld,
    only: [
      buy!: 6,
      figures: 3,
      fresh_pair!: 1,
      merge!: 2,
      preview: 1,
      preview!: 1,
      try_merge: 2,
      two_depots!: 0,
      worked_example!: 1
    ]

  import Portfolixir.MergeWorlds, only: [dec: 1, failed: 1, held: 2, touch!: 1]

  import Portfolixir.WorldFixtures,
    only: [bucket!: 1, cash!: 2, depot!: 3, portfolio!: 1, security_transfer!: 6, split!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  setup do
    two_depots!()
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

  defp agent, do: Actor.api_token_rw("synthetic-agent")
end
