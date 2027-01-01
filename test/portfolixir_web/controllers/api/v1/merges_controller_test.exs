defmodule PortfolixirWeb.Api.V1.MergesControllerTest do
  # ADR-0050 §12 over the API: the merge records a lifecycle merge leaves
  # behind, listed as the audit read of a destructive write. What the summary
  # of a manifest counts is `Lifecycle.manifest_summary/1`
  # (test/portfolixir/lifecycle_test.exs), which the operator's list reads
  # too. Every name and amount is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, book!: 3, book_cash!: 4, cash!: 2, depot!: 3]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Lifecycle

  # User story:
  # As the agent auditing what happened to a household's accounts,
  # I want to list every merge the instance recorded, newest first, with
  # what went into what, who did it and what it moved and removed,
  # so that I can explain a missing account or a former name without
  # reading the journal row by row.
  #
  # Acceptance criteria:
  # - GET /api/v1/merges answers the merge records of accounts and depots
  #   newest first, each with id, kind, source {id, name}, target {id, name,
  #   merged_into}, portfolio_id, actor_type, actor_label, inserted_at and
  #   manifest_summary, and nothing else: neither the manifest nor the
  #   source's snapshot.
  # - The source's name is the one its snapshot recorded; the target's is its
  #   live name, and merged_into is null while it is live. A target a later
  #   merge took away keeps the name that merge recorded, and merged_into
  #   names the live end of the chain.
  # - The summary carries the operator's choices, counts in place of the
  #   lists, and the removed bookings per reason beside their total.
  # - Where a transfer was dropped, the summary sums the fees and taxes it
  #   took out of the cost report, per currency, as strings (#1506).
  # - meta states the order, the count and the limit applied.
  test "lists the merge records newest first with the manifest summarized" do
    world = base_world(cash_name: "Savings", depot_name: "Depot 1")
    %{portfolio: portfolio, cash: savings, depot: depot} = world
    old = cash!(portfolio, "Savings (old)")
    older = cash!(portfolio, "Savings (older)")
    depot_2 = depot!(portfolio, savings, "Depot 2")

    book_cash!(%{world | cash: older}, "deposit", "40.00", ~D[2025-01-03])
    book_cash!(%{world | cash: old}, "deposit", "100.00", ~D[2025-01-02])

    for cash <- [old, savings],
        do: book_cash!(%{world | cash: cash}, "fee", "5.00", ~D[2025-01-04])

    book!(world, "cash_transfer", %{
      cash_account_id: old.id,
      counter_cash_account_id: savings.id,
      gross_amount: "20.00",
      fees: "1.50",
      date: ~D[2025-01-05]
    })

    first = merge!(:cash, older, old)
    second = merge!(:cash, old, savings, true)
    third = merge!(:depot, depot_2, depot)

    assert %{"data" => listed, "meta" => meta} = merges()
    assert meta == %{"order" => "inserted_at:desc,id:desc", "count" => 3, "limit" => 100}
    assert Enum.map(listed, & &1["id"]) == [third.id, second.id, first.id]

    for {row, {record, kind, source, target}} <-
          Enum.zip(listed, [
            {third, "securities_account", depot_2, {depot, nil}},
            {second, "cash_account", old, {savings, nil}},
            {first, "cash_account", older, {old, savings.id}}
          ]) do
      {%{id: target_id, name: target_name}, merged_into} = target

      assert Map.drop(row, ["inserted_at", "manifest_summary"]) == %{
               "id" => record.id,
               "kind" => kind,
               "source" => %{"id" => source.id, "name" => source.name},
               "target" => %{
                 "id" => target_id,
                 "name" => target_name,
                 "merged_into" => merged_into
               },
               "portfolio_id" => portfolio.id,
               "actor_type" => "api_token_rw",
               "actor_label" => "merges-test"
             }

      assert {:ok, _at, 0} = DateTime.from_iso8601(row["inserted_at"])
    end

    [of_depots, of_accounts | _first] = Enum.map(listed, & &1["manifest_summary"])
    assert of_depots["rounding_differences"] == 0

    assert %{
             "choices" => %{"collapse_key_equal" => true},
             "former_names" => %{"appended" => 2, "not_kept" => 0},
             "linearity" => %{"dates_checked" => 5}
           } = of_accounts

    assert of_accounts["transactions"] == %{
             "moved" => 2,
             "restated" => 0,
             "deleted" => 2,
             "deleted_by_reason" => %{"internal_transfer" => 1, "collapsed_duplicate" => 1},
             "internal_transfer_costs" => [
               %{"currency_code" => "EUR", "fees" => "1.5", "taxes" => "0"}
             ]
           }

    refute Map.has_key?(of_depots["transactions"], "internal_transfer_costs")
  end

  # User story:
  # As the agent,
  # I want the merge list bounded like every other list read,
  # so that one call never asks the instance to materialise an unbounded
  # table.
  #
  # Acceptance criteria:
  # - limit= keeps the newest records; absent is 100, an oversized value is
  #   capped at 1000 and echoed in meta.limit.
  # - Zero, a negative or a non-number answers 422 naming limit.
  # - No merge yet answers an empty list.
  test "takes the list-limit family's limit" do
    assert %{"data" => [], "meta" => %{"count" => 0, "limit" => 100}} = merges()

    %{portfolio: portfolio, cash: giro} = base_world(cash_name: "Giro")
    [old, older] = for name <- ["Giro (old)", "Giro (older)"], do: cash!(portfolio, name)
    merge!(:cash, older, giro)
    %{id: newest} = merge!(:cash, old, giro)

    assert %{"data" => [%{"id" => ^newest}], "meta" => %{"limit" => 1, "count" => 1}} =
             merges(limit: 1)

    assert %{"meta" => %{"limit" => 1000, "count" => 2}} = merges(limit: 999_999)

    for bad <- ["0", "-3", "abc"] do
      assert %{"errors" => %{"limit" => [_ | _]}} =
               api_conn() |> get("/api/v1/merges", limit: bad) |> json_response(422)
    end
  end

  defp merges(params \\ []),
    do: api_conn() |> get("/api/v1/merges", params) |> json_response(200)

  defp merge!(kind, source, target, collapse_key_equal \\ nil) do
    {preview, merge} =
      case kind do
        :cash -> {&Lifecycle.preview_cash_merge/2, &Lifecycle.merge_cash_account/4}
        :depot -> {&Lifecycle.preview_depot_merge/2, &Lifecycle.merge_depot/4}
      end

    {:ok, %{plan_digest: digest}} = preview.(source.id, target.id)

    {:ok, record, :applied} =
      merge.(Actor.api_token_rw("merges-test"), source.id, target.id, %{
        plan_digest: digest,
        collapse_key_equal: collapse_key_equal
      })

    record
  end
end
