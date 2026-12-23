defmodule PortfolixirWeb.Api.V1.DepotMergeControllerTest do
  # ADR-0050 §7 (the depot half), §8, §10 and §12 over the API (L3b, #328;
  # risk-tier: quantity identity and idempotency, ADR-0036): the depot merge
  # preview, a read, and the apply, which takes the preview's digest and the
  # operator's choice. §16 invariant 12 (the preview's after-figures equal the
  # API reads right after the apply) and 13 (each refusal answers its code
  # and writes nothing; a stale digest answers 409 plan_changed with the
  # fresh preview) are pinned here on the wire. Every name, amount and
  # quantity is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Ecto.Query, only: [from: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios

  setup %{conn: conn} do
    conn =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")

    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Depot Merge API",
        base_currency_code: "EUR"
      })

    cash_t = cash!(portfolio, "Broker cash")
    cash_s = cash!(portfolio, "Broker cash 2")

    %{
      conn: conn,
      portfolio: portfolio,
      cash_t: cash_t,
      cash_s: cash_s,
      target: depot!(portfolio, cash_t, "Depot 1"),
      source: depot!(portfolio, cash_s, "Depot 2"),
      meridian: security!("Meridian Global Equity ETF", "MRDN"),
      kestrel: security!("Kestrel Industrial Group NV", "KSTL")
    }
  end

  # User story:
  # As the agent tidying up two depots at one broker,
  # I want a preview of merging one depot into the other that states every
  # affected position before and after, for either answer to the duplicate
  # question, with its computation basis and a digest I send back,
  # so that I can show the operator the consequence before anything is
  # written.
  #
  # Acceptance criteria:
  # - GET /api/v1/securities_accounts/:id/merge_preview?target_id= answers
  #   200 with plan_digest, both depots, the guards, the transfers between
  #   them, the key-equal pairs, the bucket plan per position, the former
  #   names after, and outcome_by_collapse_key_equal for "false" and "true"
  #   (positions with quantity, cost_basis, avg_cost and realized_result for
  #   source and target before and target after, rounding differences, the
  #   cash accounts a collapse changes) and positions_basis.
  # - Every quantity and financial decimal is a string.
  # - It writes nothing.
  test "the preview answers every figure, decimals as strings, and writes nothing", ctx do
    rows = example!(ctx)
    mark = journal_mark()

    assert %{"data" => preview} =
             ctx.conn
             |> get(
               "/api/v1/securities_accounts/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}"
             )
             |> json_response(200)

    assert "sha256:" <> _ = preview["plan_digest"]
    assert preview["kind"] == "securities_account"
    assert preview["source"]["transaction_count"] == 5
    assert preview["target"]["cash_account_id"] == ctx.cash_t.id
    assert preview["choice_required"] == true
    assert Enum.all?(preview["guards"], & &1["passed"])

    assert [%{"id" => transfer_id, "quantity" => "10"}] = preview["internal_transfers"]
    assert transfer_id == rows.transfer.id
    assert length(preview["key_equal_pairs"]) == 2
    assert preview["former_names"]["after"] == ["Depot 2"]

    assert Enum.map(preview["position_buckets"], &{&1["security_id"], &1["action"]}) ==
             Enum.sort([{ctx.meridian.id, "none"}, {ctx.kestrel.id, "none"}])

    %{"false" => keep, "true" => collapse} = preview["outcome_by_collapse_key_equal"]
    meridian = Enum.find(keep["positions"], &(&1["security_id"] == ctx.meridian.id))

    assert %{"quantity" => "35", "cost_basis" => "3140", "realized_result" => "0"} =
             meridian["source"]

    assert %{"quantity" => "55", "cost_basis" => "4690", "realized_result" => "600"} =
             meridian["target"]

    assert %{"quantity" => "90", "cost_basis" => "7710", "realized_result" => "480"} =
             meridian["after"]

    kestrel = Enum.find(keep["positions"], &(&1["security_id"] == ctx.kestrel.id))
    assert kestrel["target"] == nil
    assert kestrel["after"]["quantity"] == "25"

    assert [%{"id" => cash_id, "balance_before" => "6470", "balance_after" => "6860"}] =
             collapse["cash_accounts"]

    assert cash_id == ctx.cash_t.id
    assert keep["rounding_differences"] == []
    assert collapse["flow_changes"] == []
    assert collapse["other_depots"] == []

    assert Enum.all?(
             preview["key_equal_pairs"],
             &(&1["securities_account_id"] == ctx.source.id and
                 Map.has_key?(&1, "counter_securities_account_id"))
           )

    assert preview["positions_basis"] =~ "moving-average"
    assert preview["positions_basis"] =~ "realized_result"
    assert journal_mark() == mark
  end

  # User story:
  # As the agent previewing the merge that repairs a move nobody booked, the
  # shares bought in one depot and sold from the other,
  # I want the sale without shares to state no realized result, and the basis
  # to say why,
  # so that I never report the proceeds of a sale as its gain.
  #
  # Acceptance criteria:
  # - The target bought 10 at 60 and the source sold 10 at 70: the source's
  #   realized_result is null, the target's "0" before and "100" after.
  # - positions_basis names the case.
  test "a sale the depot's shares do not cover has a null realized_result, named in the basis",
       ctx do
    row!(ctx, "buy", {ctx.target, ctx.cash_t}, ctx.kestrel, {"10", "60"}, ~D[2025-01-10])
    row!(ctx, "sell", {ctx.source, ctx.cash_s}, ctx.kestrel, {"10", "70"}, ~D[2025-01-15])

    preview = preview!(ctx)
    [position] = preview["outcome_by_collapse_key_equal"]["false"]["positions"]

    assert %{"quantity" => "-10", "realized_result" => nil} = position["source"]
    assert %{"quantity" => "10", "realized_result" => "0"} = position["target"]
    assert %{"quantity" => "0", "realized_result" => "100"} = position["after"]

    assert preview["positions_basis"] =~
             "not derivable, as for a sale of more shares than the depot then held, or of " <>
               "shares a transfer brought in that the sending depot did not hold"
  end

  # User story:
  # As the agent asked to collapse a delivery both depots recorded,
  # I want the preview to list the external flow the collapse removes, with
  # the basis it is valued on,
  # so that I can tell the operator how the time-weighted return changes.
  #
  # Acceptance criteria:
  # - The "true" outcome's flow_changes lists the collapsed delivery: kind
  #   removed, its depot, security and date, quantity and change as strings
  #   (the units and value the day's flow no longer carries), currency_code
  #   and valued_at booked_price; every key present, null where it does not
  #   apply. The "false" outcome lists nothing.
  # - flow_basis states the computation basis of every kind.
  test "the preview lists a collapsed delivery's removed flow with its basis", ctx do
    delivery =
      for depot <- [ctx.source, ctx.target] do
        insert!(%{
          portfolio_id: ctx.portfolio.id,
          securities_account_id: depot.id,
          security_id: ctx.meridian.id,
          type: "inbound_delivery",
          date: ~D[2025-03-03],
          quantity: "10",
          price: "80.00",
          currency_code: "EUR"
        })
      end

    preview = preview!(ctx)
    %{"false" => keep, "true" => collapse} = preview["outcome_by_collapse_key_equal"]

    assert keep["flow_changes"] == []

    assert collapse["flow_changes"] == [
             %{
               "kind" => "removed",
               "cash_account_id" => nil,
               "securities_account_id" => ctx.source.id,
               "security_id" => ctx.meridian.id,
               "view_id" => nil,
               "transaction_id" => hd(delivery).id,
               "date" => "2025-03-03",
               "quantity" => "-10",
               "change" => "-800",
               "currency_code" => "EUR",
               "valued_at" => "booked_price",
               "collapsed_transaction_id" => hd(delivery).id
             }
           ]

    assert preview["flow_basis"] =~ "boundary_removed"
    assert preview["flow_basis"] =~ "booked_value"
    assert preview["flow_basis"] =~ "booked price"
  end

  # User story:
  # As the operator whose agent merged the depots I approved,
  # I want the figures the API reads right after the merge to be the ones
  # the preview promised,
  # so that what I approved is what I got.
  #
  # Acceptance criteria:
  # - POST /api/v1/securities_accounts/:id/merge with target_id,
  #   plan_digest and collapse_key_equal answers 201 with the merge record.
  # - Right after, GET /api/v1/portfolios/:id/holdings shows each affected
  #   position on the target with the preview's quantity, cost_basis and
  #   avg_cost; GET /api/v1/securities_accounts shows the target with the
  #   preview's former names, its own cash account, and no source; GET
  #   /api/v1/transactions?securities_account_id= counts the preview's
  #   bookings.
  # - A retry of the same call answers 200 with the same record and journals
  #   nothing.
  test "the apply lands on the preview's figures, and a retry answers the record", ctx do
    example!(ctx)
    preview = preview!(ctx)
    outcome = preview["outcome_by_collapse_key_equal"]["true"]

    body = %{
      target_id: ctx.target.id,
      plan_digest: preview["plan_digest"],
      collapse_key_equal: true
    }

    assert %{"data" => record, "already_applied" => false} =
             ctx.conn
             |> post("/api/v1/securities_accounts/#{ctx.source.id}/merge", body)
             |> json_response(201)

    assert record["kind"] == "securities_account"
    assert record["source_id"] == ctx.source.id
    assert record["target_id"] == ctx.target.id
    assert record["plan_digest"] == preview["plan_digest"]
    assert record["actor_type"] == "api_token_rw"
    assert record["manifest"]["choices"] == %{"collapse_key_equal" => true}

    holdings =
      ctx.conn
      |> get("/api/v1/portfolios/#{ctx.portfolio.id}/holdings")
      |> json_response(200)
      |> Map.fetch!("data")

    for %{"security_id" => security_id, "after" => after_figures} <- outcome["positions"] do
      holding =
        Enum.find(
          holdings,
          &(&1["securities_account_id"] == ctx.target.id and &1["security_id"] == security_id)
        )

      for field <- ["quantity", "cost_basis", "avg_cost"] do
        assert Decimal.equal?(Decimal.new(holding[field]), Decimal.new(after_figures[field])),
               "#{field} of security #{security_id}"
      end
    end

    refute Enum.any?(holdings, &(&1["securities_account_id"] == ctx.source.id))

    depots =
      ctx.conn |> get("/api/v1/securities_accounts") |> json_response(200) |> Map.fetch!("data")

    refute Enum.any?(depots, &(&1["id"] == ctx.source.id))
    target = Enum.find(depots, &(&1["id"] == ctx.target.id))
    assert target["former_names"] == preview["former_names"]["after"]
    assert target["cash_account_id"] == ctx.cash_t.id

    transactions =
      ctx.conn
      |> get("/api/v1/transactions?securities_account_id=#{ctx.target.id}")
      |> json_response(200)
      |> Map.fetch!("data")

    assert length(transactions) == outcome["transaction_count"]

    mark = journal_mark()

    assert %{"data" => again, "already_applied" => true} =
             ctx.conn
             |> post("/api/v1/securities_accounts/#{ctx.source.id}/merge", body)
             |> json_response(200)

    assert again["id"] == record["id"]
    assert journal_mark() == mark
  end

  # User story (R-005, #1511):
  # As the agent previewing a depot merge for the operator, where the
  # merged-away depot received shares from a third depot and sold one,
  # I want the preview's figures before and after to be the ones the
  # holdings read states before and right after the apply,
  # so that the operator confirms the figures the app reads afterwards
  # (ADR-0050 §16 invariant 12, its note of 2026-12-04).
  #
  # Acceptance criteria:
  # - A third depot bought 10 at 100.00 and transferred 4 to the source;
  #   the target bought 6 at 110.00; the source sold 1 at 150.00.
  # - GET merge_preview states the source at 3 for 300 (average 100), the
  #   target at 6 for 660 (average 110), and the target after at 9 for 954
  #   (average 106), each equal to GET /api/v1/portfolios/:id/holdings
  #   before the apply and right after it; positions_basis says the fold
  #   reads every depot.
  test "invariant 12 holds for shares that came from a third depot", ctx do
    %{cash_t: cash_t, cash_s: cash_s, source: s, target: t} = ctx
    third = depot!(ctx.portfolio, cash_t, "Depot 3")
    heron = security!("Heron Bond Fund", "HRNB")
    row!(ctx, "buy", {third, cash_t}, heron, {"10", "100.00"}, ~D[2025-01-05])
    row!(ctx, "buy", {t, cash_t}, heron, {"6", "110.00"}, ~D[2025-01-10])
    transfer_row!(ctx, third, s, heron, "4", ~D[2025-02-01])
    row!(ctx, "sell", {s, cash_s}, heron, {"1", "150.00"}, ~D[2025-03-01])

    position = preview_position!(ctx, heron)
    assert figures_of(position["source"]) == {"3", "300", "100"}
    assert figures_of(position["target"]) == {"6", "660", "110"}
    assert figures_of(position["after"]) == {"9", "954", "106"}
    assert preview!(ctx)["positions_basis"] =~ "in every depot"
    assert_same_figures(position["source"], holding!(ctx, s, heron))
    assert_same_figures(position["target"], holding!(ctx, t, heron))

    apply_merge!(ctx)

    assert_same_figures(position["after"], holding!(ctx, t, heron))
  end

  # User story (R-005, #1511; ADR-0004's amendment of 2026-12-03):
  # As the agent previewing a depot merge where the merged-away depot holds
  # a buy dated after today,
  # I want the preview to count a booking from its date, as the holdings
  # read does,
  # so that the figures promised today are today's figures.
  #
  # Acceptance criteria:
  # - The source bought 4 at 100.00 and has a buy of 2 at 130.00 dated 30
  #   days ahead; the target bought 6 at 110.00.
  # - GET merge_preview states the source at 4 for 400 and the target after
  #   at 10 for 1060, each equal to the holdings read before the apply and
  #   right after it; positions_basis says a booking dated after today is
  #   not in the figure.
  test "invariant 12 holds when a booking is dated after today", ctx do
    %{cash_t: cash_t, cash_s: cash_s, source: s, target: t} = ctx
    heron = security!("Heron Bond Fund", "HRNB")
    row!(ctx, "buy", {s, cash_s}, heron, {"4", "100.00"}, ~D[2025-01-05])
    row!(ctx, "buy", {s, cash_s}, heron, {"2", "130.00"}, Date.add(Clock.today(), 30))
    row!(ctx, "buy", {t, cash_t}, heron, {"6", "110.00"}, ~D[2025-01-10])

    position = preview_position!(ctx, heron)
    assert figures_of(position["source"]) == {"4", "400", "100"}
    assert figures_of(position["after"]) == {"10", "1060", "106"}
    assert preview!(ctx)["positions_basis"] =~ "dated after today is not in the figure"
    assert_same_figures(position["source"], holding!(ctx, s, heron))
    assert_same_figures(position["target"], holding!(ctx, t, heron))

    apply_merge!(ctx)

    assert_same_figures(position["after"], holding!(ctx, t, heron))
  end

  # User story (S35 closing act; ADR-0050 §7, §16 invariant 12):
  # As the agent previewing a depot merge where a third depot traded shares
  # with the two,
  # I want the preview to list every other depot's position whose figures
  # the merge restates, with its quantity, cost, average and realized result
  # before and after,
  # so that the operator sees a third depot's cost move before confirming.
  #
  # Acceptance criteria:
  # - Depot 3 bought 10 at 100.00, the target 10 at 200.00, the source 10 at
  #   50.00; Depot 3 transferred 4 to the source, the source 5 to Depot 4,
  #   the target 2 to Depot 3, Depot 4 1 back to the source; the source sold
  #   3. Merged without collapse, the source's transfers carry the target's
  #   average: Depot 3's cost goes 1000 → 841.67, Depot 4's 257.14 → 483.33.
  # - The "false" outcome's other_depots lists exactly those two positions,
  #   each with before and after (quantity, cost_basis, avg_cost,
  #   realized_result), equal to GET /api/v1/portfolios/:id/holdings before
  #   the apply and right after it.
  test "invariant 12 holds for the third depots whose cost the merge restates", ctx do
    %{cash_t: ct, cash_s: cs, source: s, target: t} = ctx
    third = depot!(ctx.portfolio, ct, "Depot 3")
    fourth = depot!(ctx.portfolio, ct, "Depot 4")
    heron = security!("Heron Bond Fund", "HRNB")
    row!(ctx, "buy", {third, ct}, heron, {"10", "100.00"}, ~D[2025-01-05])
    row!(ctx, "buy", {t, ct}, heron, {"10", "200.00"}, ~D[2025-01-06])
    row!(ctx, "buy", {s, cs}, heron, {"10", "50.00"}, ~D[2025-01-07])
    transfer_row!(ctx, third, s, heron, "4", ~D[2025-02-01])
    transfer_row!(ctx, s, fourth, heron, "5", ~D[2025-02-10])
    transfer_row!(ctx, t, third, heron, "2", ~D[2025-02-11])
    transfer_row!(ctx, fourth, s, heron, "1", ~D[2025-02-12])
    row!(ctx, "sell", {s, cs}, heron, {"3", "150.00"}, ~D[2025-03-01])

    lines = other_depots!(ctx)

    assert Enum.map(lines, &{&1["securities_account_id"], &1["security_id"]}) ==
             [{third.id, heron.id}, {fourth.id, heron.id}]

    assert Enum.map(lines, &rounded_costs/1) == [{"1000.00", "841.67"}, {"257.14", "483.33"}]
    assert_other_depots_hold(ctx, lines, [third, fourth], heron)
  end

  # User story (S35 closing act; ADR-0050 §7, §16 invariant 12):
  # As the agent previewing a depot merge after a split,
  # I want a third depot that received shares from the source listed with
  # its restated cost on the split basis,
  # so that the figures I show are the ones the holdings read states after.
  #
  # Acceptance criteria:
  # - Depot 3 bought 10 at 100.00, the target 7 at 110.00, the source 3 at
  #   130.00; the source transferred 2 to Depot 3; a 3:1 split followed.
  # - other_depots lists Depot 3 at 36 for 1260 (average 35) before and 36
  #   for 1232 (average 34.2222…) after, equal to the holdings read before
  #   the apply and right after it.
  test "invariant 12 holds for a third depot's cost restated across a split", ctx do
    %{cash_t: ct, cash_s: cs, source: s, target: t} = ctx
    third = depot!(ctx.portfolio, ct, "Depot 3")
    heron = security!("Heron Bond Fund", "HRNB")
    row!(ctx, "buy", {third, ct}, heron, {"10", "100.00"}, ~D[2025-01-05])
    row!(ctx, "buy", {t, ct}, heron, {"7", "110.00"}, ~D[2025-01-06])
    row!(ctx, "buy", {s, cs}, heron, {"3", "130.00"}, ~D[2025-01-07])
    transfer_row!(ctx, s, third, heron, "2", ~D[2025-02-01])

    {:ok, _split} =
      Ledger.Splits.book_split(Actor.owner_ui(), %{
        security_id: heron.id,
        date: ~D[2025-03-01],
        ratio_numerator: 3,
        ratio_denominator: 1
      })

    assert [line] = other_depots!(ctx)
    assert {line["securities_account_id"], line["security_id"]} == {third.id, heron.id}
    assert {line["quantity_before"], line["quantity_after"]} == {"36", "36"}
    assert figures_of(line["before"]) == {"36", "1260", "35"}

    assert {plain(line["after"]["quantity"]), plain(line["after"]["cost_basis"])} ==
             {"36", "1232"}

    assert line["after"]["avg_cost"] |> Decimal.new() |> Decimal.round(4) ==
             Decimal.new("34.2222")

    assert_other_depots_hold(ctx, [line], [third], heron)
  end

  # User story:
  # As the agent whose depot merge was refused,
  # I want the answer to name its code and what to do,
  # so that I never retry blindly and never half-merge.
  #
  # Acceptance criteria:
  # - A position whose buckets differ where both depots hold it answers 409
  #   position_buckets_mismatch with errors.detail naming the position and
  #   its buckets by their ids, never by a stored name (#965; the names are
  #   fields of the security and the bucket), and errors.guards, on the
  #   preview and the apply, and writes nothing.
  # - A digest that no longer matches answers 409 plan_changed with
  #   errors.preview, the fresh preview, and writes nothing.
  # - A missing plan_digest answers 422 on plan_digest; a missing
  #   collapse_key_equal where pairs exist answers 422 naming how many; a
  #   non-boolean one 422; a missing target_id 422.
  # - An unknown source answers 404; a source already merged into another
  #   depot answers 409 already_merged naming the survivor.
  test "each refusal answers its code and writes nothing", ctx do
    rows = example!(ctx)

    {:ok, spec} =
      Buckets.create_bucket(Actor.owner_ui(), %{
        name: "Speculative #{System.unique_integer([:positive])}"
      })

    :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.source, ctx.meridian, [spec.id])
    mark = journal_mark()
    path = "/api/v1/securities_accounts/#{ctx.source.id}/merge"

    for request <- [
          fn ->
            get(
              ctx.conn,
              "/api/v1/securities_accounts/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}"
            )
          end,
          fn ->
            post(ctx.conn, path, %{
              target_id: ctx.target.id,
              plan_digest: "sha256:whatever",
              collapse_key_equal: false
            })
          end
        ] do
      assert %{"errors" => errors} = request.() |> json_response(409)
      assert errors["code"] == "position_buckets_mismatch"
      assert errors["detail"] =~ "security ##{ctx.meridian.id} sits in the bucket ##{spec.id}"
      refute errors["detail"] =~ "Meridian Global Equity ETF"
      refute errors["detail"] =~ spec.name

      assert Enum.any?(
               errors["guards"],
               &(&1["code"] == "position_buckets_mismatch" and &1["passed"] == false)
             )
    end

    assert journal_mark() == mark
    :ok = Buckets.clear_position_override(Actor.owner_ui(), ctx.source, ctx.meridian)

    preview = preview!(ctx)
    {:ok, _} = Ledger.update_transaction(Actor.owner_ui(), rows.s_buy_b, %{price: "42.00"})
    mark = journal_mark()

    assert %{"errors" => errors} =
             ctx.conn
             |> post(path, %{
               target_id: ctx.target.id,
               plan_digest: preview["plan_digest"],
               collapse_key_equal: false
             })
             |> json_response(409)

    assert errors["code"] == "plan_changed"
    assert errors["preview"]["kind"] == "securities_account"
    assert errors["preview"]["plan_digest"] != preview["plan_digest"]
    fresh = errors["preview"]["plan_digest"]

    assert %{"errors" => %{"plan_digest" => [_]}} =
             ctx.conn
             |> post(path, %{target_id: ctx.target.id, collapse_key_equal: false})
             |> json_response(422)

    assert %{"errors" => %{"collapse_key_equal" => [message]}} =
             ctx.conn
             |> post(path, %{target_id: ctx.target.id, plan_digest: fresh})
             |> json_response(422)

    assert message =~ "2 key-equal pairs"

    assert %{"errors" => %{"collapse_key_equal" => ["must be true or false"]}} =
             ctx.conn
             |> post(path, %{
               target_id: ctx.target.id,
               plan_digest: fresh,
               collapse_key_equal: "yes"
             })
             |> json_response(422)

    assert %{"errors" => %{"target_id" => ["can't be blank"]}} =
             ctx.conn
             |> get("/api/v1/securities_accounts/#{ctx.source.id}/merge_preview")
             |> json_response(422)

    assert journal_mark() == mark

    assert ctx.conn
           |> get(
             "/api/v1/securities_accounts/999999999/merge_preview?target_id=#{ctx.target.id}"
           )
           |> json_response(404)

    other = depot!(ctx.portfolio, ctx.cash_t, "Depot 3")

    {:ok, _record, :applied} =
      Portfolixir.Lifecycle.merge_depot(Actor.owner_ui(), ctx.source.id, ctx.target.id, %{
        plan_digest: fresh,
        collapse_key_equal: false
      })

    assert %{"errors" => errors} =
             ctx.conn
             |> post(path, %{target_id: other.id, plan_digest: fresh, collapse_key_equal: false})
             |> json_response(409)

    assert errors["code"] == "already_merged"
    assert errors["merged_into"] == %{"kind" => "securities_account", "id" => ctx.target.id}
    assert errors["detail"] =~ "securities account ##{ctx.source.id} was merged into"
  end

  # User story:
  # As the agent showing the operator what a depot merge does beyond the two
  # depots,
  # I want the preview to name the third depot a collapsed transfer changes
  # and every split whose combined rounding differs, with their figures as
  # strings,
  # so that neither a moved share nor a unit of rounding surprises the
  # operator.
  #
  # Acceptance criteria:
  # - Collapsing the transfer a third depot made to both lists that depot,
  #   the security and its quantity before and after, and its four figures
  #   before and after, as strings.
  # - A 1:3 split of one share in each depot lists the split's rounding
  #   difference (0.666667 combined, 0.666666 apart), as strings.
  test "the third depots and the rounding differences answer as strings", ctx do
    third = depot!(ctx.portfolio, ctx.cash_t, "Depot 3")
    row!(ctx, "buy", {third, ctx.cash_t}, ctx.kestrel, {"10", "100.00"}, ~D[2025-01-05])

    for to <- [ctx.source, ctx.target] do
      insert!(%{
        portfolio_id: ctx.portfolio.id,
        securities_account_id: third.id,
        counter_securities_account_id: to.id,
        security_id: ctx.kestrel.id,
        type: "security_transfer",
        date: ~D[2025-02-01],
        quantity: "4",
        currency_code: "EUR"
      })
    end

    row!(ctx, "buy", {ctx.target, ctx.cash_t}, ctx.meridian, {"1", "10.00"}, ~D[2025-01-10])
    row!(ctx, "buy", {ctx.source, ctx.cash_s}, ctx.meridian, {"1", "10.00"}, ~D[2025-01-12])

    {:ok, [split]} =
      Ledger.Splits.book_split(Actor.owner_ui(), %{
        security_id: ctx.meridian.id,
        date: ~D[2025-03-01],
        ratio_numerator: 1,
        ratio_denominator: 3
      })

    %{"false" => keep, "true" => collapse} = preview!(ctx)["outcome_by_collapse_key_equal"]

    assert keep["other_depots"] == []

    assert collapse["other_depots"] == [
             %{
               "securities_account_id" => third.id,
               "securities_account_name" => "Depot 3",
               "security_id" => ctx.kestrel.id,
               "security_name" => "Kestrel Industrial Group NV",
               "currency_code" => "EUR",
               "quantity_before" => "2",
               "quantity_after" => "6",
               "before" => %{
                 "quantity" => "2",
                 "cost_basis" => "200",
                 "avg_cost" => "100",
                 "realized_result" => "0"
               },
               "after" => %{
                 "quantity" => "6",
                 "cost_basis" => "600",
                 "avg_cost" => "100",
                 "realized_result" => "0"
               }
             }
           ]

    assert [
             %{
               "security_id" => meridian_id,
               "date" => "2025-03-01",
               "split_transaction_id" => split_id,
               "combined" => "0.666667",
               "separate_sum" => "0.666666",
               "difference" => "0.000001"
             }
           ] = keep["rounding_differences"]

    assert {meridian_id, split_id} == {ctx.meridian.id, split.id}
  end

  # --- world ------------------------------------------------------------------

  # The worked example of the context test: Meridian held by both depots
  # (the target sells between the buys), Kestrel by the source alone, a
  # transfer between them, and two key-equal pairs booked on "Broker cash".
  defp example!(ctx) do
    %{cash_t: cash_t, cash_s: cash_s, source: s, target: t, meridian: meridian} = ctx
    cash_book!(ctx, cash_t, "deposit", "10000.00", ~D[2025-01-02])
    cash_book!(ctx, cash_s, "deposit", "5000.00", ~D[2025-01-02])

    %{
      t_buy_a: row!(ctx, "buy", {t, cash_t}, meridian, {"60", "80.00"}, ~D[2025-01-10]),
      s_buy_a: row!(ctx, "buy", {s, cash_s}, meridian, {"40", "90.00"}, ~D[2025-02-10]),
      s_buy_b: row!(ctx, "buy", {s, cash_s}, ctx.kestrel, {"25", "41.20"}, ~D[2025-02-15]),
      t_sell_a: row!(ctx, "sell", {t, cash_t}, meridian, {"30", "100.00"}, ~D[2025-03-10]),
      t_buy_a2: row!(ctx, "buy", {t, cash_t}, meridian, {"10", "95.00"}, ~D[2025-04-10]),
      transfer:
        insert!(%{
          portfolio_id: ctx.portfolio.id,
          securities_account_id: s.id,
          counter_securities_account_id: t.id,
          security_id: meridian.id,
          type: "security_transfer",
          date: ~D[2025-05-10],
          quantity: "10",
          currency_code: "EUR"
        }),
      s_div: dividend!(ctx, s, meridian),
      t_div: dividend!(ctx, t, meridian),
      s_pair: row!(ctx, "buy", {s, cash_t}, meridian, {"5", "88.00"}, ~D[2025-07-01]),
      t_pair: row!(ctx, "buy", {t, cash_t}, meridian, {"5", "88.00"}, ~D[2025-07-01])
    }
  end

  defp preview!(ctx) do
    ctx.conn
    |> get(
      "/api/v1/securities_accounts/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}"
    )
    |> json_response(200)
    |> Map.fetch!("data")
  end

  # One security's position in the preview's outcome without collapse (the
  # worlds of invariant 12's tests hold no key-equal pair).
  defp preview_position!(ctx, security) do
    preview = preview!(ctx)
    refute preview["choice_required"]

    Enum.find(
      preview["outcome_by_collapse_key_equal"]["false"]["positions"],
      &(&1["security_id"] == security.id)
    )
  end

  defp apply_merge!(ctx) do
    preview = preview!(ctx)

    ctx.conn
    |> post("/api/v1/securities_accounts/#{ctx.source.id}/merge", %{
      target_id: ctx.target.id,
      plan_digest: preview["plan_digest"]
    })
    |> json_response(201)
  end

  defp holding!(ctx, depot, security) do
    ctx.conn
    |> get("/api/v1/portfolios/#{ctx.portfolio.id}/holdings")
    |> json_response(200)
    |> Map.fetch!("data")
    |> Enum.find(&(&1["securities_account_id"] == depot.id and &1["security_id"] == security.id))
  end

  defp figures_of(figures) do
    {plain(figures["quantity"]), plain(figures["cost_basis"]), plain(figures["avg_cost"])}
  end

  defp plain(value),
    do: value |> Decimal.new() |> Decimal.normalize() |> Decimal.to_string(:normal)

  defp assert_same_figures(preview_figures, holding) do
    assert figures_of(preview_figures) == figures_of(holding)
  end

  # The "false" outcome's other depots (the worlds hold no key-equal pair).
  defp other_depots!(ctx) do
    preview = preview!(ctx)
    refute preview["choice_required"]
    preview["outcome_by_collapse_key_equal"]["false"]["other_depots"]
  end

  defp rounded_costs(line) do
    {round2(line["before"]["cost_basis"]), round2(line["after"]["cost_basis"])}
  end

  defp round2(value), do: value |> Decimal.new() |> Decimal.round(2) |> Decimal.to_string()

  # §16 invariant 12 for the other depots: each listed line's before is the
  # holdings read now, its after the holdings read right after the apply
  # (quantity, cost_basis, avg_cost; the holdings read states no realized
  # result), and every other depot's position the apply moves is listed.
  defp assert_other_depots_hold(ctx, lines, depots, security) do
    before = Map.new(depots, &{&1.id, holding!(ctx, &1, security)})

    for line <- lines do
      assert_same_figures(line["before"], Map.fetch!(before, line["securities_account_id"]))
    end

    apply_merge!(ctx)

    for line <- lines do
      depot = Enum.find(depots, &(&1.id == line["securities_account_id"]))
      assert_same_figures(line["after"], holding!(ctx, depot, security))
    end

    moved =
      for depot <- depots,
          figures_of(Map.fetch!(before, depot.id)) != figures_of(holding!(ctx, depot, security)),
          do: depot.id

    assert Enum.map(lines, & &1["securities_account_id"]) == moved
  end

  defp transfer_row!(ctx, from, to, security, quantity, date) do
    insert!(%{
      portfolio_id: ctx.portfolio.id,
      securities_account_id: from.id,
      counter_securities_account_id: to.id,
      security_id: security.id,
      type: "security_transfer",
      date: date,
      quantity: quantity,
      currency_code: "EUR"
    })
  end

  defp cash!(portfolio, name) do
    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: name,
        currency_code: "EUR"
      })

    cash
  end

  defp depot!(portfolio, cash, name) do
    {:ok, depot} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: name
      })

    depot
  end

  defp security!(name, ticker) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: name,
        ticker_symbol: ticker,
        currency_code: "EUR",
        asset_class: "etf"
      })

    security
  end

  defp cash_book!(ctx, cash, type, amount, date) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: ctx.portfolio.id,
        cash_account_id: cash.id,
        type: type,
        date: date,
        gross_amount: amount,
        currency_code: "EUR"
      })

    tx
  end

  defp row!(ctx, type, {depot, cash}, security, {quantity, price}, date) do
    insert!(%{
      portfolio_id: ctx.portfolio.id,
      securities_account_id: depot.id,
      cash_account_id: cash.id,
      security_id: security.id,
      type: type,
      date: date,
      quantity: quantity,
      price: price,
      currency_code: "EUR"
    })
  end

  defp dividend!(ctx, depot, security) do
    insert!(%{
      portfolio_id: ctx.portfolio.id,
      securities_account_id: depot.id,
      cash_account_id: ctx.cash_t.id,
      security_id: security.id,
      type: "dividend",
      date: ~D[2025-06-30],
      gross_amount: "50.00",
      currency_code: "EUR"
    })
  end

  # Written the way the Portfolio Performance importer writes a row: the
  # file names the cash account a trade settled on, which need not be the
  # depot's linked one.
  defp insert!(attrs) do
    {:ok, %{transaction: tx}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:transaction, Transaction.import_changeset(%Transaction{}, attrs))
      |> Journal.record(Actor.import_session(),
        resource_type: "transaction",
        operation: :create,
        source: :transaction
      )
      |> Portfolixir.Repo.transaction()

    tx
  end

  defp journal_mark do
    Portfolixir.Repo.one(from(e in Journal.Entry, select: max(e.id))) || 0
  end
end
