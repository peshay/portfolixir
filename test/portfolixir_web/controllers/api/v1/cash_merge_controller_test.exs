defmodule PortfolixirWeb.Api.V1.CashMergeControllerTest do
  # ADR-0050 §7, §8, §10 and §12 over the API (L3a, #328; risk-tier: money
  # identity and idempotency, ADR-0036): the cash-account merge preview, a
  # read, and the apply, which takes the preview's digest and the operator's
  # choice. §16 invariant 12 (the preview's after-figures equal the API reads
  # right after the apply) and 13 (each refusal answers its code and writes
  # nothing; a stale digest answers 409 plan_changed with the fresh preview)
  # are pinned here on the wire. Every name and amount is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DatabaseProbe, only: [journal_mark: 0]
  import Portfolixir.MergeWorlds, only: [cash_example!: 2, import_trade!: 5, stated_balance!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      book_cash!: 4,
      cash!: 2,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      depot!: 3,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Merge API",
        base_currency_code: "EUR"
      })

    %{
      portfolio: portfolio,
      target: cash!(portfolio, "Savings"),
      source: cash!(portfolio, "Savings (old)")
    }
  end

  # User story:
  # As the agent tidying up a household's accounts,
  # I want a preview of merging one cash account into another that states
  # every figure the merge will produce, for either answer to the duplicate
  # question, with a digest I send back,
  # so that I can show the operator the consequence before anything is
  # written.
  #
  # Acceptance criteria:
  # - GET /api/v1/cash_accounts/:id/merge_preview?target_id= answers 200 with
  #   plan_digest, both accounts with their balances, the guards, the S↔T
  #   transfers, the key-equal pairs, the former names after, and
  #   outcome_by_collapse_key_equal for "false" and "true" (balance, rows
  #   moved and deleted, restated anchors as stated + other = after, flow
  #   changes).
  # - balance_basis says that a balance holds the bookings dated up to today
  #   (#1689).
  # - Each S↔T transfer carries its fees, its taxes and their currency,
  #   internal_transfer_costs their sum per currency, and
  #   transfer_costs_basis says which read loses them (#1506).
  # - Every financial decimal is a string.
  # - It writes nothing.
  test "the preview answers every figure, decimals as strings, and writes nothing", ctx do
    rows = cash_example!(ctx.source, ctx.target)
    cost!(rows.transfer, %{fees: "1.50", taxes: "0.25"})
    mark = journal_mark()

    preview = preview!(ctx)

    assert "sha256:" <> _ = preview["plan_digest"]
    assert preview["kind"] == "cash_account"
    assert preview["source"]["balance"] == "902.5"
    assert preview["target"]["balance"] == "807.5"
    assert preview["balance_basis"] =~ "the account's bookings dated up to today"
    assert preview["choice_required"] == true
    assert Enum.all?(preview["guards"], & &1["passed"])
    cost = %{"currency_code" => "EUR", "fees" => "1.5", "taxes" => "0.25"}

    assert [%{"id" => transfer_id, "gross_amount" => "200"} = dropped] =
             preview["internal_transfers"]

    assert transfer_id == rows.transfer.id
    assert Map.take(dropped, Map.keys(cost)) == cost
    assert preview["internal_transfer_costs"] == [cost]
    assert preview["transfer_costs_basis"] =~ "GET /api/v1/costs"
    assert length(preview["key_equal_pairs"]) == 2
    assert preview["former_names"]["after"] == ["Savings (old)"]

    %{"false" => keep, "true" => collapse} = preview["outcome_by_collapse_key_equal"]
    assert keep["balance"] == "1710"
    assert collapse["balance"] == "1702.5"

    assert %{
             "stated" => "900",
             "other_balance" => "712.4",
             "after" => "1612.4",
             "side" => "source"
           } = Enum.find(keep["restated_anchors"], &(&1["id"] == rows.s_anchor.id))

    assert [%{"kind" => "absorbed", "change" => "12.4", "cash_account_id" => absorbed_on}] =
             collapse["flow_changes"]

    assert absorbed_on == ctx.source.id
    assert journal_mark() == mark
  end

  # User story:
  # As the operator whose agent merged the accounts I approved,
  # I want the figures the API reads right after the merge to be the ones
  # the preview promised,
  # so that what I approved is what I got.
  #
  # Acceptance criteria:
  # - POST /api/v1/cash_accounts/:id/merge with target_id, plan_digest and
  #   collapse_key_equal answers 201 with the merge record (the actor is the
  #   token's).
  # - Right after, GET /api/v1/cash_accounts shows the target with the
  #   preview's balance and former names and no source; the linked depot
  #   links to the target; every restated anchor carries the preview's
  #   after amount on GET /api/v1/transactions.
  # - GET /api/v1/costs loses the preview's internal_transfer_costs and
  #   nothing else; the record's manifest holds them on the dropped transfer.
  # - A retry of the same call answers 200 with the same record and journals
  #   nothing.
  test "the apply lands on the preview's figures, and a retry answers the record", ctx do
    rows = cash_example!(ctx.source, ctx.target)
    cost!(rows.transfer, %{fees: "1.50", taxes: "0.25"})
    assert costs_of(2025) == {"6.5", "0.25"}
    depot = depot!(ctx.portfolio, ctx.source, "Broker depot")

    preview = preview!(ctx)
    outcome = preview["outcome_by_collapse_key_equal"]["true"]
    consent = %{plan_digest: preview["plan_digest"], collapse_key_equal: true}

    assert %{"data" => record, "already_applied" => false} =
             ctx |> merge(consent) |> json_response(201)

    assert record["kind"] == "cash_account"
    assert record["source_id"] == ctx.source.id
    assert record["target_id"] == ctx.target.id
    assert record["plan_digest"] == preview["plan_digest"]
    assert record["actor_type"] == "api_token_rw"
    assert record["manifest"]["choices"] == %{"collapse_key_equal" => true}

    assert [%{"currency_code" => "EUR", "fees" => "1.5", "taxes" => "0.25"}] =
             preview["internal_transfer_costs"]

    assert costs_of(2025) == {"5", "0"}

    assert %{"fees" => "1.5", "taxes" => "0.25", "currency_code" => "EUR"} =
             Enum.find(
               record["manifest"]["transactions"]["deleted"],
               &(&1["reason"] == "internal_transfer")
             )

    accounts = Map.new(api_data("/api/v1/cash_accounts"), &{&1["id"], &1})
    refute Map.has_key?(accounts, ctx.source.id)
    target = accounts[ctx.target.id]
    assert target["balance"] == outcome["balance"]
    assert target["former_names"] == preview["former_names"]["after"]

    depots = api_data("/api/v1/securities_accounts")
    assert Enum.find(depots, &(&1["id"] == depot.id))["cash_account_id"] == ctx.target.id

    transactions = api_data("/api/v1/transactions")
    assert outcome["restated_anchors"] != []

    for %{"id" => id, "after" => amount} <- outcome["restated_anchors"] do
      stored = Enum.find(transactions, &(&1["id"] == id))["gross_amount"]
      assert {id, Decimal.compare(stored, amount)} == {id, :eq}
    end

    assert Enum.count(
             transactions,
             &(ctx.target.id in [&1["cash_account_id"], &1["counter_cash_account_id"]])
           ) == outcome["transaction_count"]

    mark = journal_mark()

    assert %{"data" => again, "already_applied" => true} =
             ctx |> merge(consent) |> json_response(200)

    assert again["id"] == record["id"]
    assert journal_mark() == mark
  end

  # User story:
  # As the agent whose merge was refused,
  # I want the answer to name its code and what to do,
  # so that I never retry blindly and never half-merge.
  #
  # Acceptance criteria:
  # - A pair a guard forbids answers 409 with errors.code (currency_mismatch
  #   here), errors.detail and errors.guards, on the preview and the apply,
  #   and writes nothing.
  # - A digest that no longer matches answers 409 plan_changed with
  #   errors.preview, the fresh preview, and writes nothing.
  # - A missing plan_digest answers 422 on plan_digest; a missing
  #   collapse_key_equal where pairs exist answers 422 on collapse_key_equal;
  #   a non-boolean one 422; a missing target_id 422 on target_id.
  # - An unknown source answers 404; a source already merged into another
  #   account answers 409 already_merged naming the survivor.
  test "each refusal answers its code and writes nothing", ctx do
    rows = cash_example!(ctx.source, ctx.target)
    abroad = %{ctx | target: cash!(ctx.portfolio, "Broker USD", "USD")}
    preview = preview!(ctx)
    {:ok, _} = Ledger.update_transaction(Actor.owner_ui(), rows.s_fee, %{gross_amount: "6.00"})
    mark = journal_mark()

    for response <- [
          get(api_conn(), preview_path(abroad)),
          merge(abroad, %{plan_digest: "sha256:whatever", collapse_key_equal: false})
        ] do
      assert %{"errors" => errors} = json_response(response, 409)
      assert errors["code"] == "currency_mismatch"
      assert errors["detail"] =~ "EUR and USD"
      assert %{"passed" => false} = guard(errors, "currency_mismatch")
    end

    assert %{"errors" => errors} =
             ctx
             |> merge(%{plan_digest: preview["plan_digest"], collapse_key_equal: false})
             |> json_response(409)

    assert errors["code"] == "plan_changed"
    fresh = errors["preview"]["plan_digest"]
    assert fresh != preview["plan_digest"]
    assert errors["preview"]["outcome_by_collapse_key_equal"]["false"]["balance"] == "1709"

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
             |> get("/api/v1/cash_accounts/#{ctx.source.id}/merge_preview")
             |> json_response(422)

    assert api_conn()
           |> get(preview_path(%{ctx | source: %{id: 999_999_999}}))
           |> json_response(404)

    assert journal_mark() == mark

    {:ok, _record, :applied} =
      Lifecycle.merge_cash_account(Actor.owner_ui(), ctx.source.id, ctx.target.id, %{
        plan_digest: fresh,
        collapse_key_equal: false
      })

    assert %{"errors" => errors} =
             %{ctx | target: cash!(ctx.portfolio, "Other")}
             |> merge(%{plan_digest: fresh, collapse_key_equal: false})
             |> json_response(409)

    assert errors["code"] == "already_merged"
    assert errors["merged_into"] == %{"kind" => "cash_account", "id" => ctx.target.id}
  end

  # User story:
  # As the agent asked to merge an account into one whose set balance could
  # not be stored afterwards,
  # I want the refusal to name that anchor, and the booking behind it where
  # there is one,
  # so that I can tell the operator which booking to complete, and never
  # send them looking for a trade where the sum is just too large.
  #
  # Acceptance criteria:
  # - The preview answers 409 unstorable_anchor with errors.anchors naming
  #   the target's anchor, its date and account.
  # - A trade booked without its amount, whose fraction the anchor would take
  #   in: errors.bookings names it with date, account and type, and the
  #   detail names it too.
  # - A sum of more than the 14 digits an amount holds: the detail states
  #   the sum as a decimal and that limit, and there is no errors.bookings.
  test "an anchor the amount column cannot hold answers 409 unstorable_anchor", ctx do
    fund = create_security!(name: "Synthetic Fraction Fund", ticker: nil)

    for {why, book!} <- [
          fraction: fn source ->
            depot = depot!(ctx.portfolio, source, "Savings plan depot")
            amounts = {"0.333333333333", "3.333333"}
            import_trade!("buy", {depot, source}, fund, amounts, ~D[2025-01-10])
          end,
          too_large: fn source ->
            world = %{portfolio: ctx.portfolio, cash: source}
            book_cash!(world, "deposit", "99999999999999.00", ~D[2025-01-02])
          end
        ] do
      source = cash!(ctx.portfolio, "Old #{why}")
      target = cash!(ctx.portfolio, "New #{why}")
      booking = book!.(source)
      anchor = stated_balance!(target, "100.00", ~D[2025-02-01])

      assert %{"errors" => errors} =
               api_conn()
               |> get(preview_path(%{source: source, target: target}))
               |> json_response(409)

      assert errors["code"] == "unstorable_anchor"

      assert errors["anchors"] == [
               %{"id" => anchor.id, "date" => "2025-02-01", "cash_account_id" => target.id}
             ]

      case why do
        :fraction ->
          assert errors["bookings"] == [
                   %{
                     "id" => booking.id,
                     "date" => "2025-01-10",
                     "cash_account_id" => source.id,
                     "type" => "buy"
                   }
                 ]

          assert errors["detail"] =~ "##{booking.id}"

        :too_large ->
          refute Map.has_key?(errors, "bookings")
          assert errors["detail"] =~ "100000000000099.00"
          assert errors["detail"] =~ "14 digits before the decimal point"
          refute errors["detail"] =~ "trade"
      end
    end
  end

  # User story (with R-016, #1522):
  # As the agent showing the operator what a collapse changes beyond the two
  # accounts,
  # I want the preview to name the third accounts, the positions and the
  # view flows a collapsed row touches, with their figures as strings,
  # so that I can say which balance, which holding and which view's return
  # move before the operator chooses.
  #
  # Acceptance criteria:
  # - Collapsing a transfer both accounts made to a third account lists that
  #   account with its balance before and after.
  # - Collapsing a buy both accounts paid for lists the depot and security
  #   with its quantity change.
  # - Where a view holds the depot and neither cash account, that buy is a
  #   flow_changes entry of kind boundary_removed: the view, the source's
  #   cash account, the date, the change and the booking collapsed.
  # - Keeping both lists none of the three.
  test "a collapse names the third accounts, positions and view flows, as strings", ctx do
    side = cash!(ctx.portfolio, "Side pocket")
    depot = depot!(ctx.portfolio, ctx.target, "Depot 1")
    view = view_over!([depot], [])
    security = create_security!(name: "Synthetic Collapse ETF", ticker: "SCOL")

    [s_buy, _t_buy] =
      for cash <- [ctx.source, ctx.target] do
        cash_transfer!(ctx, cash, side, "50.00", ~D[2025-03-01])
        import_trade!("buy", {depot, cash}, security, {"3", "40.00"}, ~D[2025-04-01])
      end

    %{"false" => keep, "true" => collapse} = preview!(ctx)["outcome_by_collapse_key_equal"]

    for part <- ["other_accounts", "positions", "flow_changes"],
        do: assert({part, keep[part]} == {part, []})

    assert collapse["other_accounts"] == [
             %{
               "id" => side.id,
               "name" => "Side pocket",
               "balance_before" => "100",
               "balance_after" => "50"
             }
           ]

    assert collapse["positions"] == [
             %{
               "securities_account_id" => depot.id,
               "security_id" => security.id,
               "quantity_change" => "-3"
             }
           ]

    assert Enum.filter(collapse["flow_changes"], &(&1["view_id"] == view.id)) == [
             %{
               "kind" => "boundary_removed",
               "view_id" => view.id,
               "cash_account_id" => ctx.source.id,
               "transaction_id" => s_buy.id,
               "date" => "2025-04-01",
               "change" => "-120",
               "collapsed_transaction_id" => s_buy.id
             }
           ]
  end

  # --- the routes -------------------------------------------------------------

  defp preview_path(%{source: source, target: target}),
    do: "/api/v1/cash_accounts/#{source.id}/merge_preview?target_id=#{target.id}"

  defp preview!(ctx), do: api_data(preview_path(ctx))

  defp merge(ctx, consent) do
    api_request(
      :post,
      "/api/v1/cash_accounts/#{ctx.source.id}/merge",
      Map.put(consent, :target_id, ctx.target.id)
    )
  end

  defp guard(errors, code), do: Enum.find(errors["guards"], &(&1["code"] == code))

  # The fees and the taxes the cost report states for `year`.
  defp costs_of(year) do
    %{"annual" => annual} = api_data("/api/v1/costs")
    %{"fees_total" => fees, "taxes_total" => taxes} = Enum.find(annual, &(&1["year"] == year))
    {fees, taxes}
  end

  defp cost!(booking, costs),
    do: {:ok, _} = Ledger.update_transaction(Actor.owner_ui(), booking, costs)
end
