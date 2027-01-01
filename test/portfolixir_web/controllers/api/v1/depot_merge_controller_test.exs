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

  import Portfolixir.DatabaseProbe, only: [journal_mark: 0]
  import Portfolixir.MergeWorlds, only: [depot_example!: 3, import_trade!: 5]

  import Portfolixir.WorldFixtures,
    only: [
      bucket!: 1,
      cash!: 2,
      create_security!: 1,
      delivery!: 6,
      depot!: 3,
      security_transfer!: 6,
      split!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Depot Merge API",
        base_currency_code: "EUR"
      })

    cash_t = cash!(portfolio, "Broker cash")
    cash_s = cash!(portfolio, "Broker cash 2")

    %{
      portfolio: portfolio,
      cash_t: cash_t,
      cash_s: cash_s,
      target: depot!(portfolio, cash_t, "Depot 1"),
      source: depot!(portfolio, cash_s, "Depot 2"),
      meridian: create_security!(name: "Meridian Global Equity ETF", ticker: "MRDN"),
      kestrel: create_security!(name: "Kestrel Industrial Group NV", ticker: "KSTL")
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
  #   cash accounts a collapse changes).
  # - Each transfer carries its fees, its taxes and their currency,
  #   internal_transfer_costs their sum per currency, and
  #   transfer_costs_basis says which read loses them (#1506).
  # - positions_basis states how the figures are folded, what they leave out
  #   and when no realized result is derivable; flow_basis what each kind of
  #   flow is valued at.
  # - Every quantity and financial decimal is a string.
  # - It writes nothing.
  test "the preview answers every figure, decimals as strings, and writes nothing", ctx do
    rows = worked_example!(ctx)

    {:ok, _} =
      Ledger.update_transaction(Actor.owner_ui(), rows.transfer, %{fees: "4.50", taxes: "0.50"})

    mark = journal_mark()

    preview = preview!(ctx)

    assert "sha256:" <> _ = preview["plan_digest"]
    assert preview["kind"] == "securities_account"
    assert preview["source"]["transaction_count"] == 5
    assert preview["target"]["cash_account_id"] == ctx.cash_t.id
    assert preview["choice_required"] == true
    assert Enum.all?(preview["guards"], & &1["passed"])

    cost = %{"currency_code" => "EUR", "fees" => "4.5", "taxes" => "0.5"}
    assert [%{"id" => transfer_id, "quantity" => "10"} = dropped] = preview["internal_transfers"]
    assert transfer_id == rows.transfer.id
    assert Map.take(dropped, Map.keys(cost)) == cost
    assert preview["internal_transfer_costs"] == [cost]
    assert length(preview["key_equal_pairs"]) == 2
    assert preview["former_names"]["after"] == ["Depot 2"]

    assert Enum.map(preview["position_buckets"], &{&1["security_id"], &1["action"]}) ==
             Enum.sort([{ctx.meridian.id, "none"}, {ctx.kestrel.id, "none"}])

    %{"false" => keep, "true" => collapse} = preview["outcome_by_collapse_key_equal"]
    meridian = position(keep, ctx.meridian)

    assert %{"quantity" => "35", "cost_basis" => "3140", "realized_result" => "0"} =
             meridian["source"]

    assert %{"quantity" => "55", "cost_basis" => "4690", "realized_result" => "600"} =
             meridian["target"]

    assert %{"quantity" => "90", "cost_basis" => "7710", "realized_result" => "480"} =
             meridian["after"]

    kestrel = position(keep, ctx.kestrel)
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

    for {basis, phrase} <- [
          {"positions_basis", "moving-average result"},
          {"positions_basis", "realized_result"},
          {"positions_basis", "in every depot"},
          {"positions_basis", "dated after today is not in the figure"},
          {"positions_basis",
           "not derivable, as for a sale of more shares than the depot then held, or of " <>
             "shares a transfer brought in that the sending depot did not hold"},
          {"positions_basis", "FIFO realized gains"},
          {"positions_basis",
           "do not change unless equal bookings are removed as duplicates, which takes " <>
             "them out of the queue"},
          {"flow_basis", "boundary_removed"},
          {"flow_basis", "booked_value"},
          {"flow_basis", "booked price"},
          {"transfer_costs_basis", "GET /api/v1/costs"}
        ],
        do: assert(preview[basis] =~ phrase)

    assert journal_mark() == mark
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
    worked_example!(ctx)
    preview = preview!(ctx)
    outcome = preview["outcome_by_collapse_key_equal"]["true"]
    consent = %{plan_digest: preview["plan_digest"], collapse_key_equal: true}

    assert %{"data" => record, "already_applied" => false} =
             ctx |> merge(consent) |> json_response(201)

    assert record["kind"] == "securities_account"
    assert record["source_id"] == ctx.source.id
    assert record["target_id"] == ctx.target.id
    assert record["plan_digest"] == preview["plan_digest"]
    assert record["actor_type"] == "api_token_rw"
    assert record["manifest"]["choices"] == %{"collapse_key_equal" => true}

    holdings = api_data("/api/v1/portfolios/#{ctx.portfolio.id}/holdings")
    refute Enum.any?(holdings, &(&1["securities_account_id"] == ctx.source.id))
    assert length(outcome["positions"]) == 2

    for position <- outcome["positions"] do
      %{"security_id" => security_id, "after" => stated} = position

      holding =
        Enum.find(
          holdings,
          &(&1["securities_account_id"] == ctx.target.id and &1["security_id"] == security_id)
        )

      for field <- ["quantity", "cost_basis", "avg_cost"],
          do: assert(Decimal.equal?(holding[field], stated[field]), "#{field} of #{security_id}")
    end

    depots = Map.new(api_data("/api/v1/securities_accounts"), &{&1["id"], &1})
    refute Map.has_key?(depots, ctx.source.id)
    assert depots[ctx.target.id]["former_names"] == preview["former_names"]["after"]
    assert depots[ctx.target.id]["cash_account_id"] == ctx.cash_t.id

    transactions = api_data("/api/v1/transactions?securities_account_id=#{ctx.target.id}")
    assert length(transactions) == outcome["transaction_count"]

    mark = journal_mark()

    assert %{"data" => again, "already_applied" => true} =
             ctx |> merge(consent) |> json_response(200)

    assert again["id"] == record["id"]
    assert journal_mark() == mark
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
    rows = worked_example!(ctx)
    spec = bucket!("Speculative")
    :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.source, ctx.meridian, [spec.id])
    mark = journal_mark()

    for response <- [
          get(api_conn(), preview_path(ctx)),
          merge(ctx, %{plan_digest: "sha256:whatever", collapse_key_equal: false})
        ] do
      assert %{"errors" => errors} = json_response(response, 409)
      assert errors["code"] == "position_buckets_mismatch"
      assert errors["detail"] =~ "security ##{ctx.meridian.id} sits in the bucket ##{spec.id}"
      refute errors["detail"] =~ "Meridian Global Equity ETF"
      refute errors["detail"] =~ spec.name

      assert %{"passed" => false} =
               Enum.find(errors["guards"], &(&1["code"] == "position_buckets_mismatch"))
    end

    assert journal_mark() == mark
    :ok = Buckets.clear_position_override(Actor.owner_ui(), ctx.source, ctx.meridian)

    preview = preview!(ctx)
    {:ok, _} = Ledger.update_transaction(Actor.owner_ui(), rows.s_buy_b, %{price: "42.00"})
    mark = journal_mark()

    assert %{"errors" => errors} =
             ctx
             |> merge(%{plan_digest: preview["plan_digest"], collapse_key_equal: false})
             |> json_response(409)

    assert errors["code"] == "plan_changed"
    assert errors["preview"]["kind"] == "securities_account"
    fresh = errors["preview"]["plan_digest"]
    assert fresh != preview["plan_digest"]

    for {field, consent, message} <- [
          {"plan_digest", %{collapse_key_equal: false}, ""},
          {"collapse_key_equal", %{plan_digest: fresh}, "2 key-equal pairs"},
          {"collapse_key_equal", %{plan_digest: fresh, collapse_key_equal: "yes"},
           "must be true or false"}
        ] do
      assert %{"errors" => %{^field => [answer]}} = ctx |> merge(consent) |> json_response(422)
      assert answer =~ message
    end

    assert %{"errors" => %{"target_id" => ["can't be blank"]}} =
             api_conn()
             |> get("/api/v1/securities_accounts/#{ctx.source.id}/merge_preview")
             |> json_response(422)

    assert api_conn()
           |> get(preview_path(%{ctx | source: %{id: 999_999_999}}))
           |> json_response(404)

    assert journal_mark() == mark

    {:ok, _record, :applied} =
      Lifecycle.merge_depot(Actor.owner_ui(), ctx.source.id, ctx.target.id, %{
        plan_digest: fresh,
        collapse_key_equal: false
      })

    assert %{"errors" => errors} =
             %{ctx | target: depot!(ctx.portfolio, ctx.cash_t, "Depot 3")}
             |> merge(%{plan_digest: fresh, collapse_key_equal: false})
             |> json_response(409)

    assert errors["code"] == "already_merged"
    assert errors["merged_into"] == %{"kind" => "securities_account", "id" => ctx.target.id}
    assert errors["detail"] =~ "securities account ##{ctx.source.id} was merged into"
  end

  # User story:
  # As the agent showing the operator what a depot merge does beyond the
  # merged positions,
  # I want the preview to name the external flow a collapse removes, the
  # third depot it changes and every split whose combined rounding differs,
  # with their figures as strings,
  # so that neither a return, a moved share nor a unit of rounding surprises
  # the operator.
  #
  # Acceptance criteria:
  # - Collapsing a delivery both depots recorded is a flow_changes entry of
  #   kind removed with every key: its depot, security and date, quantity
  #   and change (the units and value the day's flow no longer carries),
  #   currency_code and valued_at booked_price, null where a key does not
  #   apply. Keeping both lists none.
  # - Collapsing the transfer a third depot made to both lists that depot,
  #   the security and its quantity before and after, and its four figures
  #   before and after. Keeping both lists none.
  # - A 1:3 split of one share in each depot lists the split's rounding
  #   difference (0.666667 combined, 0.666666 apart).
  # - A move nobody booked, the shares bought in the target and sold from the
  #   source, states no realized result (null) for the source, "0" for the
  #   target and "100" after.
  test "flows, third depots and rounding answer as strings, an unknown result as null", ctx do
    %{source: s, target: t, cash_s: cash_s, cash_t: cash_t} = ctx
    %{meridian: meridian, kestrel: kestrel} = ctx
    heron = create_security!(name: "Heron Bond Fund", ticker: "HRNB")
    lark = create_security!(name: "Lark Small Cap", ticker: "LARK")
    third = depot!(ctx.portfolio, cash_t, "Depot 3")

    [s_delivery, _t_delivery] =
      for depot <- [s, t] do
        world = %{portfolio: ctx.portfolio, depot: depot}
        delivery!(world, "inbound_delivery", heron, "10", ~D[2025-03-03], price: "80.00")
      end

    import_trade!("buy", {third, cash_t}, kestrel, {"10", "100.00"}, ~D[2025-01-05])
    for to <- [s, t], do: security_transfer!(ctx, third, to, kestrel, "4", ~D[2025-02-01])

    import_trade!("buy", {t, cash_t}, meridian, {"1", "10.00"}, ~D[2025-01-10])
    import_trade!("buy", {s, cash_s}, meridian, {"1", "10.00"}, ~D[2025-01-12])
    [split] = split!(meridian, ~D[2025-03-01], {1, 3})

    import_trade!("buy", {t, cash_t}, lark, {"10", "60"}, ~D[2025-01-10])
    import_trade!("sell", {s, cash_s}, lark, {"10", "70"}, ~D[2025-01-15])

    %{"false" => keep, "true" => collapse} = preview!(ctx)["outcome_by_collapse_key_equal"]

    assert keep["flow_changes"] == []

    assert collapse["flow_changes"] == [
             %{
               "kind" => "removed",
               "cash_account_id" => nil,
               "securities_account_id" => s.id,
               "security_id" => heron.id,
               "view_id" => nil,
               "transaction_id" => s_delivery.id,
               "date" => "2025-03-03",
               "quantity" => "-10",
               "change" => "-800",
               "currency_code" => "EUR",
               "valued_at" => "booked_price",
               "collapsed_transaction_id" => s_delivery.id
             }
           ]

    assert keep["other_depots"] == []

    assert collapse["other_depots"] == [
             %{
               "securities_account_id" => third.id,
               "securities_account_name" => "Depot 3",
               "security_id" => kestrel.id,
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

    assert {meridian_id, split_id} == {meridian.id, split.id}

    moved = position(keep, lark)
    assert %{"quantity" => "-10", "realized_result" => nil} = moved["source"]
    assert %{"quantity" => "10", "realized_result" => "0"} = moved["target"]
    assert %{"quantity" => "0", "realized_result" => "100"} = moved["after"]
  end

  # --- the routes and the world -------------------------------------------------

  defp preview_path(%{source: source, target: target}),
    do: "/api/v1/securities_accounts/#{source.id}/merge_preview?target_id=#{target.id}"

  defp preview!(ctx), do: api_data(preview_path(ctx))

  defp merge(ctx, consent) do
    api_request(
      :post,
      "/api/v1/securities_accounts/#{ctx.source.id}/merge",
      Map.put(consent, :target_id, ctx.target.id)
    )
  end

  defp worked_example!(ctx) do
    depot_example!(
      {ctx.source, ctx.cash_s},
      {ctx.target, ctx.cash_t},
      {ctx.meridian, ctx.kestrel}
    )
  end

  defp position(outcome, security),
    do: Enum.find(outcome["positions"], &(&1["security_id"] == security.id))
end
