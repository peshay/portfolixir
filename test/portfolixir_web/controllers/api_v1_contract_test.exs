defmodule PortfolixirWeb.ApiV1ContractTest do
  # ADR-0044 §8 (issue #752): the contract-version read over the API.
  use PortfolixirWeb.ConnCase

  alias PortfolixirWeb.Api.V1.Contract

  defp get_json(conn, path, status \\ 200) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(status)
  end

  # User story (ADR-0044 §8, issue #752):
  # As the operating agent,
  # I want one cheap read that says what the surface offers and when it last
  # changed, pollable with since=,
  # so that a capability shipped for me is not invisible until my next
  # requirements edition asks for it again.
  #
  # Acceptance criteria:
  # - GET /api/v1/contract answers version, last_changed_at, the totals and
  #   the entries newest first, each naming endpoints, tools and parameters.
  # - since=<date> narrows to entries strictly after it and answers changed;
  #   a since at or after last_changed_at answers changed: false and no
  #   entries; an invalid since is a 422.
  # - The first entry records this batch's own additions, #740's parameters
  #   included.
  test "serves the manifest, newest first, and answers since=", %{conn: conn} do
    %{"data" => data} = get_json(conn, "/api/v1/contract")

    assert data["version"] == Contract.version()
    assert data["last_changed_at"] == Date.to_iso8601(Contract.last_changed_at())
    assert data["since"] == nil
    assert data["changed"] == true
    assert data["endpoints_total"] == MapSet.size(Contract.endpoints())
    assert data["tools_total"] == MapSet.size(Contract.tools())
    assert data["contract_note"] =~ "since="

    [newest | _] = data["entries"]
    assert newest["version"] == Contract.version()

    # The newest entry says what moved — an entry that names nothing is the
    # failure mode this read exists to prevent. Which KIND of thing moved is
    # the batch's business (Sprint 11 moved parameters, Sprint 13 endpoints
    # and tools), so the assertion is on the entry saying something, plus
    # this batch's own additions below.
    assert newest["endpoints"] != [] or newest["tools"] != [] or
             newest["parameters"] != []

    # The decisions of 2026-12-24 on what a booking states and a figure counts
    # (version 45): the old answer beside the new one. No endpoint, no tool, no
    # field removed.
    assert newest["version"] == 45
    assert newest["date"] == "2026-12-24"
    assert newest["endpoints"] == [] and newest["tools"] == []
    assert newest["removed_endpoints"] == [] and newest["removed_tools"] == []

    for said <- [
          "states its settlement with its cash when a figure of it changes",
          "state no mwr for a window under a year that had days without money",
          "the tax-free trim budget counts the general loss pot"
        ],
        do: assert(newest["summary"] =~ said, said)

    for {start, parts} <- [
          {"PATCH /api/v1/transactions/:id on a trade booked in its cash account's currency ",
           [
             "states gross_amount, settlement_amount and security_amount",
             "422 on each one left out",
             "for one the update books in its security's currency",
             "set to null alone answers 422"
           ]},
          {"PATCH /api/v1/transactions/:id with a security_id ",
           [
             "a security in a third currency states security_amount anew",
             "settlement_fx_rate follows"
           ]},
          {"GET /api/v1/transactions/cash_mismatch (portfolixir.transactions.cash_mismatch)",
           ["it lists such trades too"]},
          {"GET /api/v1/portfolios/:portfolio_id/performance, GET ",
           ["more than one in twenty of the days", "Added: mwr_reason", "days_without_money"]},
          {"GET /api/v1/portfolios/:portfolio_id/performance/benchmark, GET ",
           [
             "Added to savings_plan: portfolio_mwr_reason and benchmark_mwr_reason",
             "a portfolio that lost everything leaves benchmark_mwr its figure",
             "a comparison that covers no day names too_few_cashflows"
           ]},
          {"GET /api/v1/tax/trim_budget (portfolixir.tax_snapshots.trim_budget, ",
           [
             "loss_pot_equities + loss_pot_other + allowance_remaining",
             "Added: computation_basis"
           ]},
          {"GET, POST, PATCH and DELETE /api/v1/tax/statement_snapshots ",
           ["tax_free_trim_budget counts its loss_pot_other the same way"]}
        ] do
      assert [said] = Enum.filter(newest["parameters"], &String.starts_with?(&1, start)), start
      for part <- parts, do: assert(said =~ part, part)
    end

    # The reports over the bookings count each from its date (version 44,
    # #1689), found by version from the decisions after it on. No endpoint, no
    # tool, no field removed.
    newest = Enum.find(data["entries"], &(&1["version"] == 44))
    assert newest["version"] == 44
    assert newest["date"] == "2026-12-24"
    assert newest["endpoints"] == [] and newest["tools"] == []
    assert newest["removed_endpoints"] == [] and newest["removed_tools"] == []
    assert newest["summary"] =~ "a booking dated after today is in no figure of the income"

    # The test review's corrections to bookings and figures (version 43), found
    # by version from #1689 on: the old answer beside the new one, so a client
    # that keeps a figure or reads an error key learns here what moved. No
    # endpoint, no tool, no field removed.
    newest = Enum.find(data["entries"], &(&1["version"] == 43))
    assert newest["version"] == 43
    assert newest["date"] == "2026-12-23"
    assert newest["endpoints"] == [] and newest["tools"] == []
    assert newest["removed_endpoints"] == [] and newest["removed_tools"] == []

    for said <- [
          "a trade books to its depot's cash account when an update moves it",
          "states every amount it stores anew",
          "a sale of shares without a cost states no moving-average result",
          "names the bookings whose fraction the refused anchor would",
          "liable for church tax needs its church_tax_rate",
          "a cash-target write that names no weight is refused",
          "\"deposit without an account — row not imported\"",
          "\"buy without a quantity above 0 — row not imported\"",
          "figures that the reads stated wrongly, or left null where there is one, move"
        ],
        do: assert(newest["summary"] =~ said, said)

    for {start, parts} <- [
          {"PATCH /api/v1/transactions/:id (portfolixir.transactions.update, ",
           [
             ~s(["must match the selected depot"]),
             ~s(["is stored in EUR: state it in GBP"]),
             "where a dividend's 100.00 became the cash of a buy worth 810.00"
           ]},
          {"POST /api/v1/transactions (portfolixir.transactions.create), ",
           [
             ~s(errors.cash_account_id ["is invalid"]),
             ~s(errors.securities_account_id ["does not exist"])
           ]},
          {"GET /api/v1/securities_accounts/:id/merge_preview?target_id= " <>
             "(portfolixir.securities_accounts.merge_preview) and GET " <>
             "/api/v1/securities/:id/merge_preview?target_id= ",
           ["realized_result is null", "where their proceeds counted as gain"]},
          {"GET /api/v1/portfolios/:portfolio_id/holdings (portfolixir.holdings.list) and ",
           [~s(buy_price_native "0"), "where all of them were null"]},
          {"GET /api/v1/cash_accounts/:id/merge_preview?target_id= ",
           ["errors.bookings names the trades", "more than 14 digits before the decimal point"]},
          {"POST /api/v1/tax/profiles and PATCH /api/v1/tax/profiles/:id ",
           [
             ~s(["must be greater than 0 when liable for church tax"]),
             "where it answered 201 or 200 and stored the rate 0"
           ]},
          {"PUT /api/v1/portfolios/:portfolio_id/cash_target ",
           [~s(errors.cash_target_weight ["is required"]), "is the stored value"]},
          {"The MCP prompt import_converter (prompts/get; MCP only, no route serves a prompt), " <>
             "no tool changed: it says that a CSV row", ["Konto", "Wertpapier"]},
          {"The MCP prompt import_converter (prompts/get; MCP only, no route serves a prompt), " <>
             "no tool changed: it says that the preview", ["Stück", "Kurs"]},
          {"POST /api/v1/splits/preview (portfolixir.splits.preview): ",
           ["counts the bookings dated up to today"]},
          {"GET /api/v1/securities/:security_id/trades (portfolixir.trades.list) and GET ",
           ["the matched share of the sale's fees and taxes", "a rate above 1000"]},
          {"GET /api/v1/portfolios/:portfolio_id/performance, GET ",
           ["states its own mwr, where it was null", "every irr that was stated"]},
          {"GET /api/v1/portfolios/:portfolio_id/performance/bands, GET ",
           ["ends its line at -1 on that day"]},
          {"GET /api/v1/sales/hindsight (portfolixir.sales.hindsight): ",
           ["dated after today counts from its day", "income_apart names a payment once"]},
          {"GET /api/v1/portfolios/:portfolio_id/allocation (portfolixir.portfolios.allocation): ",
           ["is a row whatever its value", "portfolixir.portfolios.policy_findings"]},
          {"GET /api/v1/securities/:id (portfolixir.securities.get, ",
           ["two_scales is judged by its latest stored quote", "names and anchors its top"]}
        ] do
      assert [said] = Enum.filter(newest["parameters"], &String.starts_with?(&1, start)), start
      for part <- parts, do: assert(said =~ part, part)
    end

    # Corrections after Sprint 42 (version 42), found by version from the
    # corrections after them on: what a read or a write answers to a request it
    # cannot use. No endpoint, no tool, no field removed. Each correction
    # appends its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 42))
    assert newest["version"] == 42
    assert newest["date"] == "2026-12-22"
    assert newest["endpoints"] == [] and newest["tools"] == []
    assert newest["removed_endpoints"] == [] and newest["removed_tools"] == []

    # --- C-32 begin ---
    # Test review C-32 (R-019; #1301's rule): the plans read refuses a filter it
    # cannot use, as the targets read does.
    assert newest["summary"] =~ "Test review C-32 (R-019; #1301's rule): the plans read refuses"

    assert [plans_filter] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/plans (portfolixir.plans.list, unchanged"
               )
             )

    for part <- [
          "classification_id that is not a positive integer id answers 422",
          ~s(errors.classification_id ["is invalid"]),
          "answered every plan of the portfolio with 200",
          "an empty classification_id stays absent"
        ],
        do: assert(plans_filter =~ part, part)

    # --- C-32 end ---

    # --- C-31 begin ---
    # Test review C-31: the risk read's note names the HHI's own scale.
    assert newest["summary"] =~ "Test review C-31: the risk read's note"

    assert [risk_scale] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/risk (portfolixir.portfolios.risk, whose"
               )
             )

    for part <- [
          "Weights and caps are on a 0-100 percentage scale, the HHI on 0-10000",
          "a holding below zero counts with its negative value",
          "hhi.value, its band and hhi_bands are on 0-10000 as before"
        ],
        do: assert(risk_scale =~ part, part)

    # --- C-31 end ---

    # The writes whose refusal moved to the field the caller sent (test review
    # C-16, C-26), or answers where a 500 or a silent default stood (C-27 with
    # C-29, C-30): the old answer beside the new one, so a client that read the
    # old error key learns it here.
    writes = [
      {"C-16", "POST /api/v1/cash_accounts/:id/balance (portfolixir.cash_accounts.set_balance",
       ["answers 422 errors.amount", "where it answered errors.gross_amount"]},
      {"C-26", "PUT /api/v1/portfolios/:portfolio_id/targets (portfolixir.targets.set",
       [
         ~s(answers 422 errors.category_id ["can't be blank"]),
         ~s(["is invalid"]),
         "where it answered errors.detail"
       ]},
      {"C-27", "POST /api/v1/tax/profiles and PATCH /api/v1/tax/profiles/:id",
       [
         "holder, jurisdiction, church_tax_liable, church_tax_rate or assessment_type",
         "answers 422 naming the field",
         "where a null could answer 500"
       ]},
      {"C-27", "PUT /api/v1/tax/parameters (portfolixir.tax_parameters.upsert",
       ["answers 422 errors.church_tax_rates", "[] still clears them"]},
      {"C-30",
       "POST /api/v1/tax/statement_snapshots and PATCH /api/v1/tax/statement_snapshots/:id",
       [
         "the eleven amounts, holder or institution",
         "answers 422 naming the field",
         "stored 0 over the recorded figure"
       ]}
    ]

    for {item, start, parts} <- writes do
      assert newest["summary"] =~ "Test review #{item}"
      assert [said] = Enum.filter(newest["parameters"], &String.starts_with?(&1, start))
      for part <- parts, do: assert(said =~ part, part)
    end

    # Sprint 42's second PR (version 41), found by version from the
    # corrections after it on: the catalogue lists four kinds more, the group
    # „Steuern“ and the starters' templates (ADR-0062, amendments of
    # 2026-12-13, points 2 and 3, and of 2026-12-17, point 6). Additive: no
    # endpoint, no tool, no field removed.
    newest = Enum.find(data["entries"], &(&1["version"] == 41))
    assert newest["version"] == 41
    assert newest["date"] == "2026-12-18"
    assert newest["endpoints"] == [] and newest["tools"] == []
    assert newest["removed_endpoints"] == [] and newest["removed_tools"] == []

    # --- S42 T3 begin ---
    # T3: the starter „Steuern“ (`taxes`), the kinds it and „Prognosen“
    # draw, and the group `tax`.
    assert newest["summary"] =~ "Sprint 42, T3 (ADR-0062, amendments of 2026-12-13, "
    assert newest["summary"] =~ "no field is removed"

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/widgets (portfolixir.dashboards.list), added: "
               ) and
                 Enum.all?(
                   ~w(tax_budget tax_statements prediction_calibration prediction_list),
                   fn kind -> &1 =~ kind end
                 ) and &1 =~ "groups[] tax" and &1 =~ "no field is removed")
           )

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
                   "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: "
               ) and &1 =~ "taxes" and &1 =~ "after risk")
           )

    # --- S42 T3 end ---

    # --- S42 P2 begin ---
    # P2: the starter „Prognosen“ (`predictions`), after „Steuern“.
    assert newest["summary"] =~ "Sprint 42, P2 (ADR-0062, amendments of 2026-12-13, "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
                   "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: " <>
                   "the template predictions"
               ) and &1 =~ "after taxes" and
                 &1 =~
                   "prediction_calibration then " <>
                     "prediction_list")
           )

    # --- S42 P2 end ---

    # Sprint 42's first PR (version 40), found by version from the second
    # PR on: the companion speaks the protocol's revision 2026-07-28
    # beside the older handshake (R1; ADR-0002, amendment of 2026-12-18,
    # point 5). No endpoint and no tool, as entry 23 recorded the move to
    # the SDK's v2.
    newest = Enum.find(data["entries"], &(&1["version"] == 40))
    assert newest["version"] == 40
    assert newest["date"] == "2026-12-18"
    assert newest["endpoints"] == [] and newest["tools"] == []

    # --- S42 R1 begin ---
    assert newest["summary"] =~ "Sprint 42, R1 (ADR-0002, amendment of 2026-12-18): "
    assert newest["summary"] =~ "2026-07-28"
    assert newest["summary"] =~ "2025-11-25"

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "The MCP companion, over stdio and HTTP, no tool changed: "
               ) and
                 &1 =~ "server/discover" and &1 =~ "stdio-surface.json")
           )

    # --- S42 R1 end ---

    # --- S42 R2 begin ---
    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /mcp and DELETE /mcp on the MCP companion's HTTP listener"
               ) and
                 &1 =~ "405" and &1 =~ "before a body is read")
           )

    # --- S42 R2 end ---

    # --- S42 R3 begin ---
    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "tools/list and prompts/list of the protocol's revision 2026-07-28"
               ) and
                 &1 =~ "ttlMs 300000" and &1 =~ "cacheScope \"private\"")
           )

    # --- S42 R3 end ---

    # Sprint 41's sprint PR (version 39), found by version from Sprint 42
    # on. Each story appended its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 39))
    assert newest["version"] == 39
    assert newest["date"] == "2026-12-16"

    # --- S41 F1 begin ---
    # F1 (idea I67; ADR-0062's addition of 2026-12-15, point 6): the
    # catalogue names per kind what its full size draws; additive.
    assert newest["summary"] =~ "Sprint 41, F1 (idea I67; "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/widgets (portfolixir.dashboards.list), added: "
               ) and
                 &1 =~ "widgets[].full_form" and &1 =~ "grid.full" and
                 &1 =~ "no field is removed")
           )

    # --- S41 F1 end ---

    # Sprint 40's sprint PR (version 38), found by version from Sprint 41
    # on. Each story appended its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 38))
    assert newest["version"] == 38
    assert newest["date"] == "2026-12-12"

    # --- S40 S1 begin ---
    # S1 (#1525, R-021): a trailing return without a newest close after the
    # window's cutoff is no figure, and the metric sort puts it last.
    assert newest["summary"] =~ "Sprint 40, S1 (#1525, R-021; "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/securities?sort=performance_1m or performance_1y " <>
                   "(portfolixir.securities.list)"
               ) and &1 =~ "sorts last in either direction" and
                 &1 =~ "newest close does not lie after" and &1 =~ "(#1525; ")
           )

    # --- S40 S1 end ---

    # --- S40 F1 begin ---
    # F1 (#1523, R-017): fifo_basis names both paths of the realized-gains
    # read; no field and no figure changes.
    assert newest["summary"] =~ "Sprint 40, F1 (#1523, R-017)"

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/securities/:id/merge_preview " <>
                   "(portfolixir.securities.merge_preview), reworded: fifo_basis"
               ) and &1 =~ "realized_base_source" and &1 =~ "settlement_legs" and
                 &1 =~ "close_date_rate" and &1 =~ "No field and no figure changes (#1523)")
           )

    # --- S40 F1 end ---

    # --- S40 P2 begin ---
    # P2 (#1604, R-048): the performance read answers the period's result,
    # the contribution read's totals.result; additive.
    assert newest["summary"] =~ "Sprint 40, P2 (#1604, R-048)"

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/performance, ") and
                 &1 =~ "new field result" and &1 =~ "totals.result" and
                 &1 =~ "computation_basis gains assumptions" and &1 =~ "(#1604)")
           )

    # --- S40 P2 end ---

    # Sprint 37's sprint PR (version 37), found by version from Sprint 40
    # on. Each story appended its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 37))
    assert newest["version"] == 37
    assert newest["date"] == "2026-12-05"

    # --- S37 A1 begin ---
    # A1 (#1484, R-003): one function sums a plan; the allocation read's
    # top_level_target_sum rolls a blank parent up from its children, and
    # each category row names its target's source.
    assert newest["summary"] =~ "Sprint 37, A1 (#1484, R-003; "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/allocation " <>
                   "(portfolixir.portfolios.allocation), changed: every categories[] row " <>
                   "gains target_source"
               ) and &1 =~ "a string or null" and &1 =~ "positions (the sum of its position" and
                 &1 =~ "own (its stored weight" and &1 =~ "children (the sum of its children's" and
                 &1 =~ "or null (no target" and &1 =~ "top_level_target_sum" and
                 &1 =~ "unallocated_remainder" and &1 =~ "deep_target_sum" and
                 &1 =~ "child_target_sum" and &1 =~ "drift_weight" and &1 =~ "(#1484)")
           )

    # Closing act, A: the roll-up holds at every level, so "reads as
    # before" is said of the plans without a blank parent over a targeted
    # child, not of the plans whose roots all store a weight.
    refute Enum.any?(
             newest["parameters"],
             &(&1 =~ "A plan whose every root stores a weight or position targets reads as before")
           )

    assert Enum.any?(
             newest["parameters"],
             &(&1 =~
                 "A blank category below the top level over targeted children gains them " <>
                   "too" and
                 &1 =~
                   "A plan in which no category without a weight or position targets of " <>
                     "its own has a targeted child reads as before")
           )

    # --- S37 A1 end ---

    # --- S37 A2 begin ---
    # A2 (#1484, R-027): the cash target is a share of the whole and is
    # never scaled; each drift names the target it was measured against;
    # policy_findings is computed again under version 6.
    assert newest["summary"] =~ "Sprint 37, A2 (#1484, R-027; "
    assert newest["summary"] =~ "policy_findings 5 to 6"

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/allocation " <>
                   "(portfolixir.portfolios.allocation), changed: every categories[] row, " <>
                   "the cash row and every position entry"
               ) and &1 =~ "gain drift_target_weight, a Decimal string or null" and
                 &1 =~ "target_weight × (1 − cash target) / (top_level_target_sum − cash target)" and
                 &1 =~ "The cash row's drift_target_weight is the stored cash target" and
                 &1 =~ "full_plan for a cash target alone" and
                 &1 =~ "0.03 (was -0.92)" and &1 =~ "policy_findings" and
                 &1 =~ "computation version 6" and &1 =~ "(#1484)")
           )

    # Closing act, A (amendment point 6): the position targets read with
    # min_drift serves each drift with the target it was measured against.
    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/position_targets with min_drift " <>
                   "(portfolixir.targets.list_positions), changed: every position_targets[] " <>
                   "row gains drift_target_weight, a Decimal string"
               ) and &1 =~ "beside drift_weight" and
                 &1 =~ "drift_target_weight 0.48" and &1 =~ "drift_basis names the field" and
                 &1 =~ "Without min_drift a row carries neither")
           )

    # --- S37 A2 end ---

    # --- S37 A3 begin ---
    # A3 (#1518, R-012; #1519, R-013): a row without a target has no drift
    # and no hint, an explicit 0 % is a target, and the read serves
    # has_target on category rows and the cash row.
    assert newest["summary"] =~ "Sprint 37, A3 (#1518, R-012; #1519, R-013; "
    assert newest["summary"] =~ "an explicit 0 % is a target"
    refute Enum.any?(newest["parameters"], &(&1 =~ "keeps its drift_weight for now"))

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/allocation " <>
                   "(portfolixir.portfolios.allocation), changed: every categories[] row " <>
                   "and the cash row gain has_target, a boolean"
               ) and &1 =~ "a stored 0 included" and
                 &1 =~ "drift_weight and drift_value become nullable" and
                 &1 =~ "null where has_target is false" and
                 &1 =~ "null for drift_value and rebalance_quantity" and
                 &1 =~ "min_drift never returns a row whose has_target is false" and
                 &1 =~ "An agent that summed drift_weight or drift_value over all rows reads null" and
                 &1 =~ "drift_weight null (was 0.5)" and &1 =~ "policy_findings" and
                 &1 =~ "(#1518, #1519)")
           )

    # --- S37 A3 end ---

    # --- S37 L1 begin ---
    # L1 (#1531, R-027; R-136): the cash target is the view's; the plans
    # read serves none on a version, a copy carries none, and a delete
    # leaves the view's.
    assert newest["summary"] =~ "Sprint 37, L1 (#1531, R-027; R-136; "
    assert newest["summary"] =~ "the cash target is the view's, not a plan version's"

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/plans (portfolixir.plans.list), " <>
                   "removed: cash_target_weight on every plan object"
               ) and &1 =~ "POST /api/v1/plans/:id/duplicate (portfolixir.plans.duplicate)" and
                 &1 =~ "POST /api/v1/plans/:id/activate" and &1 =~ "PATCH /api/v1/plans/:id" and
                 &1 =~ "DELETE /api/v1/plans/:id (portfolixir.plans.delete)" and
                 &1 =~ "It was null on every version a door wrote" and
                 &1 =~ "GET /api/v1/portfolios/:portfolio_id/cash_target" and
                 &1 =~ "copies no cash target" and
                 &1 =~ "leaves the view's cash target" and
                 &1 =~ "classification_id is null" and &1 =~ "(#1531)")
           )

    # The closing act: the row a view's cash target is stored on is no
    # version, and the four version endpoints answer 404 for its id.
    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "DELETE /api/v1/plans/:id (portfolixir.plans.delete), POST " <>
                   "/api/v1/plans/:id/duplicate (portfolixir.plans.duplicate), POST " <>
                   "/api/v1/plans/:id/activate (portfolixir.plans.activate) and PATCH " <>
                   "/api/v1/plans/:id (portfolixir.plans.rename), changed: 404 for the id " <>
                   "of the row whose classification_id is null"
               ) and &1 =~ "answered 200, and 201 for the duplicate" and
                 &1 =~ "took the view's cash target" and
                 &1 =~ "PUT /api/v1/portfolios/:portfolio_id/cash_target")
           )

    # --- S37 L1 end ---

    # Sprint 35's sprint PR (version 36), found by version from Sprint 37
    # on. Each story appended its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 36))
    assert newest["version"] == 36
    assert newest["date"] == "2026-12-04"

    # --- S35 L1 begin ---
    # L1 (#1493, N-05): the stated-cash rule scoped by the three
    # currencies; the cash-mismatch check lists the rows stored before.
    assert newest["summary"] =~ "Sprint 35, L1 (#1493, N-05): "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "PATCH /api/v1/transactions/:id (portfolixir.transactions.update)"
               ) and &1 =~ "errors.gross_amount" and &1 =~ "(#1493)")
           )

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/transactions/cash_mismatch (portfolixir.transactions.cash_mismatch)"
               ) and &1 =~ "(#1493)")
           )

    # --- S35 L1 end ---

    # --- S35 P1 begin ---
    # P1 (R-005, #1511): the depot merge preview's position figures fold
    # what the holdings read folds; figures move, no field is added.
    assert newest["summary"] =~ "Sprint 35, P1 (R-005, #1511; "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/securities_accounts/:id/merge_preview " <>
                   "(portfolixir.securities_accounts.merge_preview), changed:"
               ) and &1 =~ "third depot" and &1 =~ "dated after today" and
                 &1 =~ "plan_changed")
           )

    # --- S35 P1 end ---

    # --- S35 P2 begin ---
    # P2 (R-006, #1512; R-016, #1522): the cash merge preview's position
    # change through the splits and the cut; its flow list gains view_id and
    # the boundary rule of the other two merges.
    assert newest["summary"] =~ "Sprint 35, P2 (R-006, #1512; R-016, #1522; "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/cash_accounts/:id/merge_preview " <>
                   "(portfolixir.cash_accounts.merge_preview), changed:"
               ) and &1 =~ "quantity_change" and &1 =~ "-6, not -3" and
                 &1 =~ "view_id" and &1 =~ "boundary_removed" and &1 =~ "plan_changed")
           )

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/securities_accounts/:id/merge_preview " <>
                   "(portfolixir.securities_accounts.merge_preview), changed: other_depots[]"
               ) and &1 =~ "dated after today")
           )

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/securities/:id/merge_preview " <>
                   "(portfolixir.securities.merge_preview), changed:"
               ) and &1 =~ "dated after today" and &1 =~ "(#1584)")
           )

    # --- S35 P2 end ---

    # --- S35 closing act begin ---
    # The L-lane lens: a PATCH that books a cross-currency trade in one
    # currency states its cash.
    assert newest["summary"] =~ "Sprint 35's closing act (#1493): "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "PATCH /api/v1/transactions/:id (portfolixir.transactions.update), changed: a " <>
                   "patch of a buy or sell storing gross_amount and a cross-currency"
               ) and &1 =~ "errors.gross_amount" and &1 =~ "even when no figure changed" and
                 &1 =~ "(S35 closing act)")
           )

    # --- S35 closing act end ---

    # --- S35 L2 begin ---
    # L2 (#1494, N-06): a move onto a group node is refused; the securities
    # read takes data_quality=asset_class_outside_set with note and remedy.
    assert newest["summary"] =~ "Sprint 35, L2 (#1494, N-06): "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/securities (portfolixir.securities.list), changed: data_quality " <>
                   "takes asset_class_outside_set"
               ) and &1 =~ "note and remedy" and &1 =~ "(#1494)")
           )

    # --- S35 L2 end ---

    # --- S35 closing act (merges) begin ---
    # The closing act's merge fixes: the depot merge preview lists every
    # other depot's restated position with its figures before and after.
    assert newest["summary"] =~ "Sprint 35, closing act (merges; "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/securities_accounts/:id/merge_preview " <>
                   "(portfolixir.securities_accounts.merge_preview), changed: in both outcomes, " <>
                   "other_depots[]"
               ) and &1 =~ "before and after" and &1 =~ "(S35 closing act)")
           )

    # A cash merge position the collapse does not move is not listed.
    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/cash_accounts/:id/merge_preview " <>
                   "(portfolixir.cash_accounts.merge_preview), changed: " <>
                   "outcome_by_collapse_key_equal.true.positions[] leaves out"
               ) and &1 =~ "quantity_change is 0" and &1 =~ "(S35 closing act)")
           )

    # The security merge preview's FIFO restatement cuts at today (#1585).
    assert newest["summary"] =~ "FIFO restatement counts a booking from its date"

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/securities/:id/merge_preview " <>
                   "(portfolixir.securities.merge_preview), changed: in both outcomes, " <>
                   "fifo_realized"
               ) and &1 =~ "dated after today" and &1 =~ "(#1585)")
           )

    # --- S35 closing act (merges) end ---

    # Sprint 34's sprint PR (version 35), found by version from Sprint 35
    # on. Dated 2026-12-03 as entry 34 is (a date is never in the future),
    # so since=2026-12-02 returns both. Each story appends its own items
    # between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 35))
    assert newest["version"] == 35
    assert newest["date"] == "2026-12-03"

    # --- S34 C1 begin ---
    # C1 (ADR-0062's amendment of 2026-12-03, points 1 and 6): four kinds
    # take M in the catalogue.
    assert newest["summary"] =~ "Sprint 34, C1 (ADR-0062's amendment of 2026-12-03): "

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/widgets (portfolixir.dashboards.list)") and
                 &1 =~ "data_quality" and &1 =~ "due" and &1 =~ "off_target" and
                 &1 =~ "movers")
           )

    # --- S34 C1 end ---

    # Sprint 33's sprint PR (version 34), found by version from Sprint 34
    # on. Dated strictly after entry 33, so since=2026-11-25 still returns
    # it. Each story appends its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 34))
    assert newest["version"] == 34
    assert newest["date"] == "2026-12-03"

    # --- S33 L1 begin ---
    # L1 (#1490, N-02): the write refused and the read-only check.
    assert newest["summary"] =~ "Sprint 33, L1 (#1490, N-02): "
    assert "GET /api/v1/transactions/cross_currency_transfer" in newest["endpoints"]
    assert "portfolixir.transactions.cross_currency_transfer" in newest["tools"]

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "POST /api/v1/transactions and PATCH /api/v1/transactions/:id"
               ) and
                 &1 =~ "errors.cash_account_id" and &1 =~ "settlement_fx_rate")
           )

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/transactions/cross_currency_transfer (portfolixir.transactions.cross_currency_transfer)"
               ) and &1 =~ "(#1490)")
           )

    # --- S33 L1 end ---

    # --- S33 D3 begin ---
    # D3 (#1510): a view's trade costs follow its shares; figures move, no
    # endpoint or tool is added.
    assert newest["summary"] =~
             "Sprint 33, D3 (#1510; ADR-0027's amendment of 2026-12-03): in a view, a " <>
               "trade's fees and taxes are a transaction cost when its shares are in the view"

    assert newest["summary"] =~ "performance_view_analysis"
    assert newest["summary"] =~ "performance_view_contribution"

    assert Enum.any?(
             newest["parameters"],
             &String.starts_with?(
               &1,
               "GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison " <>
                 "(portfolixir.snapshots.comparison), added: basis.costs_scope"
             )
           )

    assert Enum.any?(
             newest["parameters"],
             &String.starts_with?(
               &1,
               "GET /api/v1/portfolios/:portfolio_id/performance/contribution"
             )
           )

    # --- S33 D3 end ---

    # --- S33 L3 begin ---
    # L3 (#1492, N-04): an explicit church-tax rate of 0 is kept, and the
    # write it now refuses; no endpoint or tool is added.
    assert newest["summary"] =~
             "Sprint 33, L3 (#1492, N-04): on a new tax statement snapshot (POST " <>
               "/api/v1/tax/statement_snapshots, portfolixir.tax_snapshots.create), a " <>
               "church_tax_rate the caller sends is stored as sent, 0 included"

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "POST /api/v1/tax/statement_snapshots (portfolixir.tax_snapshots.create), changed: "
               ) and &1 =~ "errors.church_tax_withheld" and &1 =~ "(#1492)")
           )

    # The closing act (#1492): a blank rate is not supplied, and a correction
    # with a null, empty or blank rate keeps the frozen one.
    assert newest["summary"] =~ "An absent, null, empty or blank rate still takes the profile's"

    assert Enum.any?(
             newest["parameters"],
             &(&1 =~ "(portfolixir.tax_snapshots.update), changed: a null, empty or blank " and
                 &1 =~ "church_tax_rate keeps the frozen rate")
           )

    # --- S33 L3 end ---

    # --- S33 D4 begin ---
    # D4 (#1509, R-002 with R-093): a booking counts from its date; the
    # read-only check of the bookings dated after today.
    assert newest["summary"] =~
             "Sprint 33, D4 (#1509, R-002 with R-093; ADR-0004's amendment of 2026-12-03): " <>
               "a booking counts from its date"

    assert newest["summary"] =~ "policy_findings"
    assert newest["summary"] =~ "TZ"
    assert "GET /api/v1/transactions/dated_ahead" in newest["endpoints"]
    assert "portfolixir.transactions.dated_ahead" in newest["tools"]

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/transactions/dated_ahead (portfolixir.transactions.dated_ahead)"
               ) and &1 =~ "(#1509)")
           )

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/valuation") and
                 &1 =~ "dated after today" and &1 =~ "(#1509)")
           )

    # --- S33 D4 end ---

    # --- S33 D5 begin ---
    # D5 (#1508, R-001 with R-138): one price on a day for the valuation
    # and the walk; figures move, no endpoint or tool is added.
    assert newest["summary"] =~
             "Sprint 33, D5 (#1508, R-001 with R-138; ADR-0010's amendment of 2026-12-03): " <>
               "a security's price on a day is one rule"

    assert newest["summary"] =~ "policy_findings 4 to 5"

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/valuation") and
                 &1 =~ "price_source" and &1 =~ "(#1508)")
           )

    assert Enum.any?(
             newest["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/performance") and
                 &1 =~ "computation_basis.gaps" and &1 =~ "(#1508)")
           )

    # --- S33 D5 end ---

    # Sprint 32's sprint PR (version 33), found by version from Sprint 33
    # on. Dated strictly after entry 32, so since=2026-11-24 still returns
    # it. Each story appends its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 33))
    assert newest["version"] == 33
    assert newest["date"] == "2026-11-25"

    # --- S32 E3 begin ---
    assert newest["summary"] =~ "Sprint 32, E3 (ADR-0062's amendment of 2026-11-25, point 2): "

    assert ("PUT /api/v1/dashboards/:id (portfolixir.dashboards.put), added: dashboard.arrange " <>
              "\"push\" with dashboard.arranged_index, the others make room for that item; an " <>
              "arrangement with no place up to row 200 answers layout_item.reason no_room") in newest[
             "parameters"
           ]

    # --- S32 E3 end ---

    # --- S32 E4 begin ---
    assert newest["summary"] =~ "Sprint 32, E4 (ADR-0062's amendment of 2026-11-25, point 3): "

    assert ("GET /api/v1/widgets (portfolixir.dashboards.list), changed: grid.sizes are S, M, L " <>
              "and XL, each with columns, rows and family; added: grid.row_height and " <>
              "grid.size_rule; each kind's sizes are families") in newest["parameters"]

    # --- S32 E4 end ---

    # --- S32 T1 begin ---
    # T1 (I59): the period vocabulary on every read of the performance
    # family and on the dashboard pins; no endpoint or tool.
    assert newest["summary"] =~
             "Sprint 32, T1 (I59; ADR-0062's amendment of 2026-11-25, point 6): period= on"

    assert [line] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(
                 &1,
                 "period on GET /api/v1/portfolios/:portfolio_id/performance"
               )
             )

    assert line =~ "mtd"
    assert line =~ "year:YYYY"
    assert line =~ "not yet"
    # --- S32 T1 end ---

    # --- S32 T2 begin ---
    # T2: the stored periods, four endpoints and one tool.
    assert newest["summary"] =~ "Sprint 32, T2: the operator's own periods"

    for endpoint <- ~w(GET POST) |> Enum.map(&(&1 <> " /api/v1/periods")),
        do: assert(endpoint in newest["endpoints"])

    assert "PUT /api/v1/periods/:id" in newest["endpoints"]
    assert "DELETE /api/v1/periods/:id" in newest["endpoints"]
    assert newest["tools"] == ["portfolixir.periods.put"]
    # --- S32 T2 end ---

    # --- S32 T3 begin ---
    # T3: the quick choice, two endpoints on the same tool.
    assert newest["summary"] =~ "Sprint 32, T3: the quick choice"
    assert "GET /api/v1/periods/quick" in newest["endpoints"]
    assert "PUT /api/v1/periods/quick" in newest["endpoints"]
    # --- S32 T3 end ---

    # --- S32 T5 begin ---
    assert newest["summary"] =~ "Sprint 32, T5: a dashboard item's pin may name an own period"
    assert Enum.any?(newest["parameters"], &(&1 =~ "unknown_period"))
    # --- S32 T5 end ---

    # --- S32 W1 begin ---
    # W1 (I57): the sections of Wealth's tab Holdings as widget kinds, the
    # size row for performance and the starter template holdings; no
    # endpoint or tool. The S32 closing act found the entry missing.
    assert newest["summary"] =~ "Sprint 32, W1 (I57; ADR-0062's amendment of 2026-11-25"

    assert [kinds] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(
                 &1,
                 "GET /api/v1/widgets (portfolixir.dashboards.list), added: the kinds " <>
                   "wealth_key_figures"
               )
             )

    for kind <- ~w(wealth_key_figures data_notes contribution positions cash_accounts),
        do: assert(kinds =~ kind)

    assert kinds =~ "performance takes the size row"

    assert Enum.any?(
             newest["parameters"],
             &(&1 =~ "added: the template holdings, group starter, not in_menu")
           )

    # --- S32 W1 end ---

    # The security review's fixes of 2026-11 (version 32, one PR), found by
    # version from Sprint 32 on. Dated strictly after entry 31, so
    # since=2026-11-21 still returns it. Each row appends its own items
    # between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 32))
    assert newest["version"] == 32
    assert newest["date"] == "2026-11-24"
    assert newest["endpoints"] == []
    assert newest["tools"] == []

    # --- N-07 begin ---
    # N-07 (decision D-4): a DELETE refuses a parameter its route does not
    # take; no endpoint or tool.
    assert newest["summary"] =~ "N-07 (decision D-4): every DELETE under /api/v1 answers 422"

    assert [delete_rule] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "every DELETE /api/v1/... route: ")
             )

    for part <- [
          "is unknown: this request takes no parameters",
          "is unknown: this delete takes only <its parameters>",
          "DELETE /api/v1/dashboards/:id",
          "DELETE /api/v1/securities_accounts/:id/former_names",
          "dry_run=true asked of one of them is refused, not carried out"
        ],
        do: assert(delete_rule =~ part, part)

    # --- N-07 end ---

    # --- N-10 begin ---
    # N-10 (ADR-0054 §4): the bands basis names records by kind and id.
    assert newest["summary"] =~ "N-10 (ADR-0054 §4): the bands reads name a category"

    assert [bands_basis] =
             Enum.filter(newest["parameters"], &String.starts_with?(&1, "bands reads (GET "))

    for part <- [
          "portfolixir.portfolios.bands, portfolixir.views.bands",
          ~s("category <id>"),
          ~s("classification <id>"),
          "data.category.name",
          "no figure moves"
        ],
        do: assert(bands_basis =~ part, part)

    # --- N-10 end ---

    # --- R-019 begin ---
    # R-019 (#1301's rule): three reads refuse a filter they cannot use.
    assert newest["summary"] =~ "R-019 (#1301's rule): the holdings read and the tax reads"

    for {read, part} <- [
          {"GET /api/v1/portfolios/:portfolio_id/holdings (portfolixir.holdings.list",
           "securities_account_id that is not a positive integer id answers 422"},
          {"GET /api/v1/tax/statement_snapshots and GET /api/v1/tax/allowance_orders",
           "a tax_year that is not a whole year from 1 to 9999 answers 422"},
          {"GET /api/v1/tax/trim_budget (portfolixir.tax_snapshots.trim_budget",
           ~s(an absent or empty tax_year keeps ["is required"])}
        ] do
      assert [line] = Enum.filter(newest["parameters"], &String.starts_with?(&1, read)), read
      assert line =~ part, part
    end

    # --- R-019 end ---

    # --- R-018 begin ---
    # R-018 (decision AD-9): the risk read's closed caps and its echo.
    assert newest["summary"] =~ "R-018 (decision AD-9): the risk read refuses a cap"

    assert [risk_caps] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/risk ")
             )

    for part <- [
          "not one of the 16 asset class codes answers 422",
          "etf_thresholds (warn)",
          "data.asset_class_caps states the caps applied"
        ],
        do: assert(risk_caps =~ part, part)

    # --- R-018 end ---

    # --- N-13 begin ---
    assert newest["summary"] =~ "N-13 (ADR-0056 F3):"

    assert ("GET /api/v1/news/health (portfolixir.news.health), changed: a feed's dropped " <>
              "and blocked counts of the day stay exact while the feed drops up to 1,000 " <>
              "different items that day and run ahead for one that drops more; no field is " <>
              "added or removed") in newest["parameters"]

    # --- N-13 end ---

    # --- N-15 begin ---
    assert newest["summary"] =~ "N-15 (ADR-0056 F5):"

    assert ("GET /api/v1/news/health (portfolixir.news.health), added: unfiled, the count " <>
              "of assigned items in no story that entered their scope more than 120 seconds " <>
              "ago (0 when every item is filed)") in newest["parameters"]

    assert ("GET /api/v1/news/stories and GET /api/v1/news/digest (portfolixir.news.list, " <>
              "portfolixir.news.digest), changed: an item filed into a story after its first " <>
              "sight enters its scope at the filing, so since and a consumer's position read " <>
              "it as new then") in newest["parameters"]

    # --- N-15 end ---

    # --- N-18 begin ---
    assert newest["summary"] =~ "N-18 (ADR-0056 F8, decision D-5):"

    assert ("POST /api/v1/securities/:security_id/notes with note.cluster_id " <>
              "(portfolixir.notes.append), changed: source_quality counts a rated source by " <>
              "its row of the tier table and one feed's claims once, so it answers unverified " <>
              "where it answered secondary_multi for one row under two host names or for two " <>
              "domains named by one feed; an entry already written keeps its grade") in newest[
             "parameters"
           ]

    # --- N-18 end ---

    # --- N-19 begin ---
    assert newest["summary"] =~ "N-19 (ADR-0056 F9, decision D-5):"

    assert ("GET /api/v1/news/stories, GET /api/v1/news/stories/:id, GET " <>
              "/api/v1/news/digest and POST /api/v1/securities/:security_id/notes with " <>
              "note.cluster_id (portfolixir.news.list, portfolixir.news.get, " <>
              "portfolixir.news.digest, portfolixir.notes.append), changed: a story's title, " <>
              "url, at and an entry's headline, source_url and as_of are those of the member " <>
              "of the best tier first seen, not of the one with the earliest claimed " <>
              "publication") in newest["parameters"]

    # --- N-19 end ---

    # Sprint 31's sprint PR (version 31), found by version from the
    # 2026-11 security fixes on. Dated strictly after entry 30, so
    # since=2026-11-15 still returns it. Each story appends its own items
    # between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 31))
    assert newest["version"] == 31
    assert newest["date"] == "2026-11-21"

    # --- S31 D2 begin ---
    # D2 (FR-60, ADR-0062 §8): the widget catalogue and the dashboards, seven
    # routes.
    assert newest["summary"] =~ "Sprint 31, D2 (FR-60; ADR-0062 §8): "

    for endpoint <- [
          "GET /api/v1/widgets",
          "GET /api/v1/dashboards",
          "POST /api/v1/dashboards",
          "GET /api/v1/dashboards/:id",
          "PUT /api/v1/dashboards/:id",
          "PATCH /api/v1/dashboards/:id",
          "DELETE /api/v1/dashboards/:id"
        ],
        do: assert(endpoint in newest["endpoints"], endpoint)

    for part <- [
          "template:<key>",
          "lock_version",
          "409 with errors.stored",
          "errors.layout_item {index, field, reason}",
          "too_many_dashboards",
          "dry_run=true"
        ],
        do: assert(newest["summary"] =~ part, part)

    for tool <- ~w(portfolixir.dashboards.list portfolixir.dashboards.get
                   portfolixir.dashboards.put portfolixir.dashboards.delete),
        do: assert(tool in newest["tools"], tool)

    assert newest["summary"] =~ "the dashboards and the catalogue in one call"
    assert newest["summary"] =~ "portfolixir.dashboards.delete, with dry_run, is admin"

    # --- S31 D2 end ---

    # --- S31 Z begin ---
    # Lane Z (#1473): a stored close of 0 or below is no price; no endpoint
    # or tool, the moved reads under parameters.
    assert newest["summary"] =~ "Sprint 31, Lane Z (#1473; ADR-0051's amendment of 2026-11-21): "

    assert ("contribution, performance and bands reads: a stored close of 0 or below is no " <>
              "price for the walk; the last positive close carries (#1473; computation " <>
              "versions moved)") in newest["parameters"]

    assert ("live valuation and quote change reads: the latest close is the last positive " <>
              "one (#1473)") in newest["parameters"]

    # The closing act's A3: every read the rule moved is named, not only
    # the walk's three (git log 01542f7..f9b1607e on portfolios, catalog).
    for read <- [
          "benchmark comparison, movers, risk metrics and policy findings reads",
          "snapshot comparison read",
          "sale review (hindsight) read"
        ] do
      assert Enum.any?(newest["parameters"], &String.starts_with?(&1, read <> ": ")), read
    end

    # --- S31 Z end ---

    # Sprint 30's sprint PR (version 30), found by version from Sprint 31
    # on. Dated strictly after entry 29, so since=2026-11-12 still returns
    # it. Each story appends its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 30))
    assert newest["version"] == 30
    assert newest["date"] == "2026-11-15"

    # --- S30 A1 begin ---
    # A1 (I45): the crash rankings' slim default and projection=full; no new
    # endpoint or tool.
    assert newest["summary"] =~ "Sprint 30, A1 (I45): "

    assert [projection] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(
                 &1,
                 "GET /api/v1/crashes/:key/rankings (portfolixir.crashes.rankings) takes projection"
               )
             )

    for part <- [
          "slim, the default",
          "benchmark_return",
          "reference.return",
          "computation_basis.projection",
          "byte for byte",
          "is invalid: slim or full"
        ],
        do: assert(projection =~ part, part)

    # --- S30 A1 end ---

    # --- S30 T2 begin ---
    # T2 (FR-59, ADR-0061 §9): the tops and flops, two routes and one tool.
    assert newest["summary"] =~ "Sprint 30, T2 (FR-59, #1465; ADR-0061 §9): "

    for endpoint <- ["GET /api/v1/views/:view_id/movers", "GET /api/v1/movers"],
        do: assert(endpoint in newest["endpoints"], endpoint)

    assert "portfolixir.views.movers" in newest["tools"]
    assert newest["summary"] =~ "portfolixir.views.movers calls them, a read in every profile"

    for part <- ["price_return", "contribution", "highest and lowest", "422 naming it"],
        do: assert(newest["summary"] =~ part, part)

    # --- S30 T2 end ---

    # --- S30 A2 begin ---
    # A2 (#1356, the news lines): names that read apart, news.get's capped
    # note_ids, news.health's backoff; no new endpoint or tool.
    assert newest["summary"] =~ "Sprint 30, A2 (#1356, the news lines): "

    news_lines =
      Enum.filter(newest["parameters"], &String.contains?(&1, "portfolixir.news."))

    for part <- [
          "ticker, else its WKN, cut at 10",
          "note_ids_truncated: true",
          "failures",
          "retry_at",
          "url_not_allowed:<reason>:<host>",
          "does not store them twice"
        ],
        do: assert(Enum.any?(news_lines, &(&1 =~ part)), part)

    # --- S30 A2 end ---

    # --- S30 A3 begin ---
    # A3 (#1356): the API and MCP polish pass; no new endpoint or tool.
    assert newest["summary"] =~ "Sprint 30, A3 (#1356, the API and MCP polish pass): "

    a3_item = fn prefix ->
      assert [item] = Enum.filter(newest["parameters"], &String.starts_with?(&1, prefix)), prefix
      item
    end

    assert a3_item.("GET /api/v1/notes/unreviewed (portfolixir.notes.unreviewed)") =~
             "ascending security id"

    assert a3_item.("GET /api/v1/portfolios/:portfolio_id/performance/benchmark") =~
             "at most 15 decimal places"

    assert a3_item.("Every /api/v1 route's 401") =~ "errors.expected_token"

    assert a3_item.("PATCH /api/v1/securities/:id (portfolixir.securities.update)") =~
             "this write takes its fields under security"

    assert a3_item.("The MCP write tools of every G02 note and description") =~
             "carry the API's cap as maxLength"

    # --- S30 A3 end ---

    # Sprint 29's sprint PRs (version 29), found by version from Sprint 30
    # on. Dated strictly after entry 28, so since=2026-11-09 still returns
    # it. Each story appends its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 29))
    assert newest["version"] == 29
    assert newest["date"] == "2026-11-12"

    # --- S29 N1 begin ---
    # N1 (ADR-0056 E1): a rating re-rates the stored items it covers; no new
    # endpoint or tool, sources_put's description says so.
    assert newest["summary"] =~ "Sprint 29, N1 (ADR-0056 E1, #1444): "

    assert [rating] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "PUT /api/v1/news/sources (portfolixir.news.sources_put)")
             )

    for part <- ~w(re-rates promoted blocked items_rerated items_removed items_kept_promoted) do
      assert rating =~ part, part
    end

    # --- S29 N1 end ---

    # --- S29 N2 begin ---
    # N2 (ADR-0056 E2, #1443): an entry's and an event's source_url hold
    # 2,048 characters; the two D6 refusals read 2,048.
    assert newest["summary"] =~ "Sprint 29, N2 (ADR-0056 E2, #1443): "

    assert [notes, events] =
             Enum.filter(
               newest["parameters"],
               &(String.starts_with?(&1, "POST /api/v1/securities/:security_id/notes") or
                   String.starts_with?(&1, "POST /api/v1/securities/:security_id/events"))
             )

    for part <- ["source_url", "2,048 characters", "cluster_id"], do: assert(notes =~ part, part)
    for part <- ["source_url", "2,048 characters", "news_id"], do: assert(events =~ part, part)
    # --- S29 N2 end ---

    # --- S29 B1 begin ---
    # B1 (#1416; ADR-0046's amendment of 2026-11-07): benchmark=security:<id>
    # takes any security with a stored quote, flagged or not, on every read
    # that takes it; no endpoint or tool is added.
    assert newest["summary"] =~ "Sprint 29, B1 (#1416; ADR-0046's amendment of 2026-11-07): "

    assert [any_security] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/performance/benchmark,"
               )
             )

    for part <- [
          "GET /api/v1/views/:id/performance/benchmark",
          "GET /api/v1/performance/benchmark",
          "GET /api/v1/sales/hindsight",
          "POST /api/v1/predictions",
          "portfolixir.predictions.create",
          "any security with at least one stored quote",
          "has no stored quote",
          "merged_into",
          "benchmark_security",
          "flagged, held",
          "unheld"
        ] do
      assert any_security =~ part, part
    end

    # --- S29 B1 end ---

    # --- S29 D1 begin ---
    # D1 (#1414, the owner's answer to OQ-1): implausible_quote over every
    # security with a priced booking, held or not, each finding with held;
    # no new endpoint or tool, securities.list's description says so.
    assert newest["summary"] =~ "Sprint 29, D1 (#1414): "

    assert [implausible] =
             Enum.filter(
               newest["parameters"],
               &(String.starts_with?(&1, "GET /api/v1/securities (portfolixir.securities.list") and
                   &1 =~ "data_quality=implausible_quote")
             )

    for part <- ["held or not", "held true or false", "holding_status", "computation_basis"] do
      assert implausible =~ part, part
    end

    # --- S29 D1 end ---

    # --- S29 D3 begin ---
    # D3 (#1413): the three logo tools reach the logo endpoints that were
    # there; a new tool is a contract change, no endpoint is.
    assert newest["summary"] =~ "Sprint 29, D3 (#1413): "

    for tool <- [
          "portfolixir.securities.logo_put",
          "portfolixir.securities.logo_delete",
          "portfolixir.securities.logo_discover"
        ] do
      assert tool in newest["tools"], tool
      assert newest["summary"] =~ tool, tool
    end

    # Entry 29 carries C1's and C5's endpoints; D3 adds none of its own.
    refute Enum.any?(newest["endpoints"], &(&1 =~ "/logo")), "D3 adds no endpoint"
    assert newest["summary"] =~ "https and a public address only"
    assert newest["summary"] =~ "the full profile alone"
    # PR 2 closing act: discover answers no_source for a locked logo and for
    # a security no discovery source covers, as the companion says.
    assert newest["summary"] =~
             "a locked logo, or a security no discovery source covers, answers result no_source"

    # --- S29 D3 end ---

    # --- S29 H1 begin ---
    # H1 (ADR-0059 §2, §4; ADR-0048's amendment of 2026-11-12): the binding
    # on the security's update, the event kind halving with its height and
    # its refusals, the rebinding's count and the merge's dropped halvings;
    # no endpoint or tool is added.
    assert newest["summary"] =~ "Sprint 29, H1 (ADR-0059 §2, §4; FR-58): "

    h1 = fn prefix ->
      assert [entry] = Enum.filter(newest["parameters"], &String.starts_with?(&1, prefix))
      entry
    end

    binding = h1.("PATCH /api/v1/securities/:id (portfolixir.securities.update), changed")
    halving = h1.("PATCH /api/v1/security_events/:id (portfolixir.events.update), POST")
    merge = h1.("GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview)")

    for part <- ~w(halving_chain bitcoin_cash litecoin merged_into halving_events_deleted),
        do: assert(binding =~ part, part)

    for part <- ~w(chain_height no_halving_chain halving_from_chain errors.chain confirmed),
        do: assert(halving =~ part, part)

    for part <- ~w(dropped height_held chain_differs security_events.dropped),
        do: assert(merge =~ part, part)

    # --- S29 H1 end ---

    # Sprint 28's sprint PR (version 28), found by version from Sprint 29 on.
    # Dated strictly after entry 27, so since=2026-11-08 still returns it.
    # Each story appends its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 28))
    assert newest["version"] == 28
    assert newest["date"] == "2026-11-09"

    # --- Sprint 28 Q begin ---
    # Q (#1410): the quote sync's stop at a MANUAL or NONE feed and, in the
    # full run, at a retired security, on the sync's answer and the two
    # tools' descriptions.
    assert newest["summary"] =~ "Sprint 28, Q (#1410, #1411): "
    assert newest["summary"] =~ "portfolixir.quotes.sync and portfolixir.securities.update"

    assert [sync, mismatch] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "POST /api/v1/securities/:security_id/sync_quotes")
             )

    for part <- ["MANUAL or NONE", ~s("manual_feed"), ~s("retired"), "sync_adapter false"] do
      assert sync =~ part, part
    end

    # Q2 (#1411): an answer in another currency stores nothing.
    for part <- [~s("currency_mismatch"), "GBp is not GBP", "(#1411)"] do
      assert mismatch =~ part, part
    end

    # Q3 (#1415): the data-quality set over the stored provider currency.
    assert [set] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "GET /api/v1/securities (portfolixir.securities.list")
             )

    for part <- ["data_quality=currency_mismatch", "provider_currency_at", "computation_basis"] do
      assert set =~ part, part
    end

    # --- Sprint 28 Q end ---

    # --- S28 N1 begin ---
    # N1 (ADR-0056 §7): the labeller's write, closed and journaled.
    assert newest["summary"] =~ "Sprint 28, N1 (ADR-0056 §7): "
    assert "PUT /api/v1/news/labels" in newest["endpoints"]
    assert newest["summary"] =~ "PUT /api/v1/news/labels"
    assert newest["summary"] =~ "answers 422 naming it"
    assert newest["summary"] =~ "a confidence sent as a number"
    assert newest["summary"] =~ "replaces the label in place"
    assert "GET /api/v1/news/unlabeled" in newest["endpoints"]
    assert newest["summary"] =~ "GET /api/v1/news/unlabeled"

    for tool <- ~w(portfolixir.news.label_put portfolixir.news.unlabeled) do
      assert tool in newest["tools"], tool
      assert newest["summary"] =~ tool, tool
    end

    assert newest["summary"] =~ "label profile (PORTFOLIXIR_MCP_PROFILE=label) only"
    # --- S28 N1 end ---

    # --- S28 N2 begin ---
    # N2 (ADR-0056 §7, §9): the labels in the agent's reads.
    assert newest["summary"] =~ "Sprint 28, N2 (ADR-0056 §7, §9, §14 items 7 and 8): "
    assert newest["summary"] =~ "never hides an issuer's or a regulator's"
    assert newest["summary"] =~ "min_materiality (0 to 3, default 2)"
    assert newest["summary"] =~ "cut at 50 characters (was 100)"
    assert newest["summary"] =~ "No read takes tone: it answers 422 naming it"

    assert Enum.any?(
             newest["parameters"],
             &(&1 =~ "portfolixir.news.list" and &1 =~ "portfolixir.news.digest" and
                 &1 =~ "min_materiality and prompt_version")
           )

    # --- S28 N2 end ---

    # --- S28 N3 begin ---
    # N3 (ADR-0056 §9): the digest's consumer cursor, at least once.
    assert newest["summary"] =~ "Sprint 28, N3 (ADR-0056 §9): "
    assert newest["summary"] =~ "a call without ack_cursor reads again"
    assert newest["summary"] =~ "a cursor older than the stored position changes nothing"
    assert newest["summary"] =~ "not issued to that consumer answers 422 naming ack_cursor"
    assert newest["summary"] =~ "at most 32 consumers"
    assert newest["summary"] =~ "its label of the read's prompt version was written after the"
    assert newest["summary"] =~ "A consumer's truncated answer is paged"
    assert newest["summary"] =~ "only the last page carries the cursor"

    assert Enum.any?(
             newest["parameters"],
             &(&1 =~ "GET /api/v1/news/digest (portfolixir.news.digest) takes page with consumer")
           )

    assert Enum.any?(
             newest["parameters"],
             &(&1 =~
                 "GET /api/v1/news/digest (portfolixir.news.digest) takes consumer and " <>
                   "ack_cursor")
           )

    # --- S28 N3 end ---

    # --- S28 N4 begin ---
    # N4 (ADR-0056 §9, #1424): news.assign, closed and journaled.
    assert newest["summary"] =~ "Sprint 28, N4 (ADR-0056 §9, #1424): "
    assert "PUT /api/v1/news/items/:id/assignment" in newest["endpoints"]
    assert newest["summary"] =~ "PUT /api/v1/news/items/:id/assignment"
    assert "portfolixir.news.assign" in newest["tools"]
    assert newest["summary"] =~ "portfolixir.news.assign"
    assert newest["summary"] =~ "security_id null gives it back to the matcher"
    assert newest["summary"] =~ "reclustered in the write's transaction"
    assert newest["summary"] =~ "suggested_security_id assigns nothing"
    # --- S28 N4 end ---

    # --- S28 N5 begin ---
    # N5 (ADR-0056 §8, A2): from story to knowledge.
    assert newest["summary"] =~ "Sprint 28, N5 (ADR-0056 §8, A2; ADR-0044's amendment of "
    assert newest["summary"] =~ "a story becomes knowledge only by a confirmed write"
    assert newest["summary"] =~ "takes note.cluster_id"
    assert newest["summary"] =~ "beside cluster_id answers 422 naming it"
    assert newest["summary"] =~ "takes event.news_id"

    assert Enum.any?(
             newest["parameters"],
             &(&1 =~ "portfolixir.notes.append" and &1 =~ "note.cluster_id, headline")
           )

    assert Enum.any?(newest["parameters"], &(&1 =~ "event.news_id"))
    # --- S28 N5 end ---

    # --- S28 N2 yield begin ---
    # N2's yield half (ADR-0056 A3, C4), built once promotion exists.
    assert newest["summary"] =~ "Sprint 28, N2's yield (ADR-0056 A3, answering C4): "
    assert newest["summary"] =~ "low_yield, true at 50 items or more with none promoted"
    assert newest["summary"] =~ "not_measured_until_promotion is gone"
    assert Enum.any?(newest["parameters"], &(&1 =~ "answers yield_30d and low_yield"))
    # --- S28 N2 yield end ---

    # --- S28 N6 begin ---
    # N6 (ADR-0056 §9): the dossier's news block.
    assert newest["summary"] =~ "Sprint 28, N6 (ADR-0056 §9): "
    assert newest["summary"] =~ "adds the part news: count_7d"
    assert newest["summary"] =~ "the companion now answers the dossier as compact JSON"
    assert Enum.any?(newest["parameters"], &(&1 =~ "answers the part news and parts.news"))
    # --- S28 N6 end ---

    # --- S28 N7 begin ---
    # N7's coverage (ADR-0056 §10): the registry the news page shows.
    assert newest["summary"] =~ "Sprint 28, N7 (ADR-0056 §10, the coverage rule): "
    assert "GET /api/v1/news/registry" in newest["endpoints"]
    assert "portfolixir.news.registry" in newest["tools"]
    assert newest["summary"] =~ "portfolixir.news.registry, every profile but label"
    assert newest["summary"] =~ "url cut at 300 characters"
    assert newest["summary"] =~ "a truncated page carries cursor"
    # --- S28 N7 end ---

    # --- S28 N8 begin ---
    # N8 (ADR-0056 §10): a story row's domain under fields=std.
    assert Enum.any?(
             newest["parameters"],
             &(&1 =~ "with fields=std answers a story row's domain" and &1 =~ "S28 N8")
           )

    # --- S28 N8 end ---

    # --- S28 N3 OQ2 begin ---
    assert newest["summary"] =~ "deletes a digest consumer whose last confirmation, or creation"
    # --- S28 N3 OQ2 end ---

    # --- Sprint 28 V1 begin ---
    # V1 (FR-55): the version read and its tool.
    assert newest["summary"] =~ "Sprint 28, V1 (FR-55): "
    assert "GET /api/v1/version" in newest["endpoints"]
    assert "portfolixir.version" in newest["tools"]
    assert newest["summary"] =~ "GET /api/v1/version"
    assert newest["summary"] =~ "portfolixir.version"
    assert newest["summary"] =~ "never a guess"
    # --- Sprint 28 V1 end ---

    # --- Sprint 28 S begin ---
    # S1 (FR-56): category_id a filter at every level of the bands read,
    # the unclassified remainder included; no new endpoint or tool.
    assert newest["summary"] =~ "Sprint 28, S1 (FR-56): "

    assert [filter] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "GET .../performance/bands (portfolixir.portfolios.bands")
             )

    for part <- ~w(category_id unclassified direct category_id=unclassified level=total) do
      assert filter =~ part, part
    end

    assert filter =~ "without level answers category, as before"

    # S3 (FR-57): scale=ttwror on the bands read, each band's own TTWROR as
    # a line; no new endpoint or tool.
    assert newest["summary"] =~ "Sprint 28, S3 (FR-57): "

    assert [scale] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "GET .../performance/bands,")
             )

    for part <- ~w(scale=ttwror value returns ttwror parent portfolixir.views.bands 422) do
      assert scale =~ part, part
    end

    # --- Sprint 28 S end ---

    # Sprint 27's sprint PR (version 27), found by version from Sprint 28 on.
    # Dated strictly after entry 26, so since=2026-11-07 still returns it.
    # Each story appends its own items between its own markers.
    newest = Enum.find(data["entries"], &(&1["version"] == 27))
    assert newest["version"] == 27
    assert newest["date"] == "2026-11-08"

    # --- Sprint 27 S2 begin ---
    # S2 (I23, FR-53): the bands read in the performance family's three
    # forms, and its two tools.
    assert newest["summary"] =~ "Sprint 27, S2 (I23, FR-53): "

    for endpoint <- [
          "GET /api/v1/portfolios/:portfolio_id/performance/bands",
          "GET /api/v1/views/:view_id/performance/bands",
          "GET /api/v1/performance/bands"
        ] do
      assert endpoint in newest["endpoints"], endpoint
    end

    assert "portfolixir.portfolios.bands" in newest["tools"]
    assert "portfolixir.views.bands" in newest["tools"]
    assert newest["summary"] =~ "portfolixir.portfolios.bands and portfolixir.views.bands"
    assert newest["summary"] =~ "take base_currency= (a supported code, default EUR"
    # --- Sprint 27 S2 end ---

    # --- Sprint 27 N8 begin ---
    # N8 (ADR-0056 §9, B1): the news layer's upkeep writes, their three
    # tools, and the news identity on the security's update.
    assert newest["summary"] =~ "Sprint 27, N8 (ADR-0056 §9, B1): "

    for endpoint <- [
          "PUT /api/v1/news/feeds",
          "DELETE /api/v1/news/feeds/:id",
          "PUT /api/v1/news/sources"
        ] do
      assert endpoint in newest["endpoints"], endpoint
      assert newest["summary"] =~ endpoint, endpoint
    end

    for tool <- ~w(portfolixir.news.feeds_put portfolixir.news.feeds_delete
                   portfolixir.news.sources_put) do
      assert tool in newest["tools"], tool
      assert newest["summary"] =~ tool, tool
    end

    assert newest["summary"] =~ "unknown field answers 422 naming it"
    assert newest["summary"] =~ "name resolution at once (B2)"

    assert [identity] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(
                 &1,
                 "PATCH /api/v1/securities/:id (portfolixir.securities.update)"
               )
             )

    for part <- ~w(news_identity news_watch cik aliases token context case news_cik news_aliases) do
      assert identity =~ part, part
    end

    assert identity =~ "a key of news_identity not sent keeps its value"
    # --- Sprint 27 N8 end ---

    # --- Sprint 27 N7 begin ---
    # N7 (ADR-0056 §9, §11): the news layer's reads, closed and compact.
    assert newest["summary"] =~ "Sprint 27, N7 (ADR-0056 §9, §11): "

    for endpoint <- [
          "GET /api/v1/news/stories",
          "GET /api/v1/news/stories/:id",
          "GET /api/v1/news/items/:id",
          "GET /api/v1/news/health",
          "GET /api/v1/news/digest"
        ] do
      assert endpoint in newest["endpoints"], endpoint
      assert newest["summary"] =~ endpoint, endpoint
    end

    assert newest["summary"] =~ "an unknown parameter answers 422 naming it"
    assert newest["summary"] =~ "since by first sight"
    assert newest["summary"] =~ "without labels and without a consumer cursor"

    for tool <- ~w(portfolixir.news.list portfolixir.news.get portfolixir.news.health
                   portfolixir.news.digest) do
      assert tool in newest["tools"], tool
      assert newest["summary"] =~ tool, tool
    end

    # --- Sprint 27 N7 end ---

    # Sprint 26's sprint PR (version 26), found by version from Sprint 27 on.
    # Dated strictly after entry 25, so since=2026-11-06 still returns it.
    # Each story appends its own items between its own markers, each found
    # by its decision.
    newest = Enum.find(data["entries"], &(&1["version"] == 26))
    assert newest["version"] == 26
    assert newest["date"] == "2026-11-07"

    # --- Sprint 26 R2 begin ---
    # R2 (ADR-0057 §4): what a switch cost, one parameter on the sale
    # hindsight read and its tool; no route or tool is added.
    assert newest["summary"] =~ "Sprint 26, R2 (ADR-0057 §4): "
    refute "GET /api/v1/sales/hindsight" in newest["endpoints"]
    refute "portfolixir.sales.hindsight" in newest["tools"]

    assert [switch] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "GET /api/v1/sales/hindsight?include=reinvestment")
             )

    for part <- ~w(reinvestment no_match no_buy_within_30_days proceeds_taken_by_earlier_sale
                   no_cash_account buy_id amount_taken share_of_buy days_to_first_buy
                   share_of_proceeds_matched unallocated kept switched difference fees_inside
                   taxes_apart income_apart pending incomplete computation_basis
                   fungible_money transfers errors.include) do
      assert switch =~ part, part
    end

    assert switch =~ "30 calendar days"
    assert switch =~ "before tax"
    # The closing act's A2: the response echoes the include it applied, and
    # what a misspelling refuses is the value, not the key.
    assert switch =~ "data.include echoes"
    assert switch =~ "a misspelled include value"
    assert switch =~ "an unknown key is ignored"
    assert switch =~ "price only"
    assert switch =~ ~s(kept "1100", switched "1050" and difference "-50")
    assert switch =~ "include=reinvestmnt"
    assert switch =~ "(I18 mode 3; ADR-0057 §4)"
    # --- Sprint 26 R2 end ---

    # Sprint 25's sprint PR (version 25), found by version from Sprint 26 on.
    # Dated strictly after entry 24, so since=2026-11-05 still returns it.
    # Each story appends its own items; each is found by its decision, so a
    # later story's item does not move another's.
    newest = Enum.find(data["entries"], &(&1["version"] == 25))
    assert newest["version"] == 25
    assert newest["date"] == "2026-11-06"

    by_decision = fn marker ->
      Enum.filter(newest["parameters"], &String.contains?(&1, marker))
    end

    # F1 (ADR-0055 §2): a prediction names its security and its benchmark,
    # and neither can be merged away or deleted beneath it. No route or
    # tool; one item on the merge, one on the delete.
    assert newest["summary"] =~ "Sprint 25, F1 (ADR-0055 §2): "
    assert [merge, delete] = by_decision.("ADR-0055 §2)")
    assert String.starts_with?(merge, "GET /api/v1/securities/:id/merge_preview?target_id=")
    assert merge =~ "errors.code predictions"
    assert String.starts_with?(delete, "DELETE /api/v1/securities/:id")
    assert delete =~ ~s(errors.referenced_by {"predictions": n})
    assert delete =~ "errors.remedy retire"

    # S2 (FR-50; I18 modes 1 and 2, plan D-3): what a sale missed, one route
    # and, with its MCP tool, one tool; one item naming the row, the spans,
    # the statuses and their reasons, the optional benchmark and the basis.
    assert newest["summary"] =~ "Sprint 25, S2 (FR-50): "
    assert "GET /api/v1/sales/hindsight" in newest["endpoints"]
    assert "portfolixir.sales.hindsight" in newest["tools"]
    assert newest["summary"] =~ "2,302 bytes per profile"

    assert [hindsight] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "GET /api/v1/sales/hindsight")
             )

    for part <- ~w(portfolio_id security_id from to limit benchmark is_benchmark start spans
                   end_on pending incomplete no_start_close no_end_close no_fx_rate
                   no_benchmark_close difference computation_basis) do
      assert hindsight =~ part, part
    end

    assert hindsight =~ "an orphan sell included and an outbound delivery not"
    assert hindsight =~ ~s(a 1m return of "0.1")
    assert hindsight =~ "a dividend payer's miss is understated"
    assert hindsight =~ "(FR-50; plan D-3)"

    # F4 (ADR-0055 §5): the predictions over the API, the write and its
    # reads, each item found by its marker; every one says what is the
    # server's and that nothing edits, withdraws or deletes a prediction.
    assert newest["summary"] =~ "Sprint 25, F4 (ADR-0055 §5): "
    assert newest["summary"] =~ "Nothing edits, withdraws or deletes a prediction."

    for endpoint <- [
          "POST /api/v1/predictions",
          "GET /api/v1/predictions",
          "GET /api/v1/predictions/calibration",
          "GET /api/v1/predictions/:id"
        ] do
      assert endpoint in newest["endpoints"], endpoint
    end

    assert [write] = by_decision.("(ADR-0055 §5, write)")

    assert String.starts_with?(
             write,
             "POST /api/v1/predictions (portfolixir.predictions.create, "
           )

    assert write =~ ~s(from "0.50" to "0.99")
    assert write =~ "a JSON number is refused"
    assert write =~ "made_at, author and actor are the server's"
    assert write =~ "journaled as prediction / create under the token"

    assert [read] = by_decision.("(ADR-0055 §5, read)")
    assert String.starts_with?(read, "GET /api/v1/predictions/:id (portfolixir.predictions.get, ")

    for part <-
          ~w(resolution permanence_note computation_basis outcome no_start_close no_end_close
                   no_benchmark_close no_fx_rate stands_for fx_rate eur_value excess) do
      assert read =~ part, part
    end

    assert [listed] = by_decision.("(ADR-0055 §5, list)")
    assert String.starts_with?(listed, "GET /api/v1/predictions (portfolixir.predictions.list, ")

    for part <- ~w(security_id status author model due_before limit truncated computation_basis) do
      assert listed =~ part, part
    end

    assert listed =~ "open predictions whose resolves_on is on or before the date"

    assert [calibration] = by_decision.("(ADR-0055 §4, calibration)")

    assert String.starts_with?(
             calibration,
             "GET /api/v1/predictions/calibration (portfolixir.predictions.calibration, "
           )

    for part <- ~w(author model from to counts brier standard_error sharpness hit_rate bands
                   groups too_few computation_basis no_resolved one_resolved) do
      assert calibration =~ part, part
    end

    assert calibration =~ ~s(reference "0.25")
    assert newest["summary"] =~ "bands shown from 20 resolved calls (too_few below)"

    for tool <- ~w(portfolixir.predictions.create portfolixir.predictions.list
                   portfolixir.predictions.get portfolixir.predictions.calibration) do
      assert tool in newest["tools"], tool
    end

    assert write =~ "a write in the book and full profiles"

    assert newest["summary"] =~
             "the schema ceilings grow by the four tools' own bytes and no more"

    # F5 (ADR-0055 §5; idea F32): the prompt that asks for predictions, MCP
    # only, with one item naming the tools it walks and its framing.
    assert newest["summary"] =~ "Sprint 25, F5 (ADR-0055 §5; idea F32): "
    assert Enum.find(Contract.entries(), &(&1.version == 25)).prompts == ["position_review"]
    assert [review] = by_decision.("(ADR-0055 §5; idea F32)")
    assert String.starts_with?(review, "The MCP prompt position_review (prompts/get; MCP only")

    for part <- ~w(security_id portfolixir.securities.dossier portfolixir.notes.list
                   portfolixir.events.list portfolixir.predictions.list
                   portfolixir.predictions.create note_id) do
      assert review =~ part, part
    end

    assert review =~ "a recorded call, never a trade, no order and no size"

    # The Sprint 25 closing act (ADR-0055 amendment of 2026-11-05): the
    # start close, the wait for the end close and the rate as a fraction are
    # stated where an agent reads the write, the read, the list and the
    # prompt.
    assert newest["summary"] =~ "Sprint 25 closing act (ADR-0055 amendment of 2026-11-05): "
    assert write =~ "rate:0.02 is 2 % a year"
    assert write =~ "a rate above 1 answers 422 naming the fraction form"

    assert read =~
             "start_on (the UTC day made: the start close is the last close on or before it)"

    assert read =~ "until each priced side has a stored close dated on or after resolves_on"
    assert listed =~ "a call waiting for its end close included"
    assert review =~ "which of two matching catalogue rows to keep"
    assert review =~ "a stored close in the last 7 days"

    # N1 (idea I13; plan D-5): the news convention, one item on notes.append
    # that adds no parameter.
    assert newest["summary"] =~ "Sprint 25, N1 (idea I13; plan D-5): "
    assert [news] = by_decision.("(idea I13; plan D-5)")

    assert String.starts_with?(
             news,
             "POST /api/v1/securities/:security_id/notes (portfolixir.notes.append), no parameter added"
           )

    for part <- [
          "kind evidence",
          "as_of the day it became public",
          "source_url the article",
          "source_quality as judged",
          "never the article",
          "portfolixir.predictions.create",
          "note_id",
          "counts for portfolixir.notes.unreviewed",
          "last_reviewed_at"
        ] do
      assert news =~ part, part
    end

    # X1 (#894, idea F21; plan D-4): the three cascading deletes take
    # dry_run. No route, tool or prompt; one item for the three routes.
    assert newest["summary"] =~ "Sprint 25, X1: "
    assert newest["summary"] =~ "(#894)"

    assert [dry_run] =
             Enum.filter(newest["parameters"], &String.contains?(&1, "(#894; plan D-4)"))

    assert String.starts_with?(
             dry_run,
             "DELETE /api/v1/classifications/:id, " <>
               "DELETE /api/v1/classifications/:classification_id/categories/:id and " <>
               "DELETE /api/v1/views/:id (portfolixir.classifications.delete, " <>
               "portfolixir.classifications.categories.delete and portfolixir.views.delete"
           )

    assert dry_run =~ "dry_run added"
    assert dry_run =~ "always rolls back"
    assert dry_run =~ ~s("would_remove")
    assert dry_run =~ "the same status and body"
    assert dry_run =~ ~s(errors.dry_run ["is invalid"])
    assert dry_run =~ "the audit journal included"
    # The closing act: an empty dry_run and a misspelled key are refused.
    assert dry_run =~ "Absent or false is the delete as before"
    refute dry_run =~ "empty or false"
    assert dry_run =~ "an empty dry_run= included"
    assert dry_run =~ "any other query parameter (dryRun, dry-run, dryrun) answers 422 naming it"
    assert dry_run =~ "a misspelled key"
    assert dry_run =~ "REPEATABLE READ"
    assert dry_run =~ ~s(409 errors.code "concurrent_change")

    # Sprint 24's sprint PR (version 24), found by version from Sprint 25 on.
    # Dated strictly after entry 23, so since=2026-11-04 still returns it.
    newest = Enum.find(data["entries"], &(&1["version"] == 24))
    assert newest["version"] == 24
    assert newest["date"] == "2026-11-05"
    params = newest["parameters"]
    by_issue = fn marker -> Enum.filter(params, &String.contains?(&1, marker)) end

    # J1 (#1378; ADR-0017, amendment of 2026-11-04): a delete's after is
    # null. No route, tool or prompt; one item, on the journal read.
    assert newest["summary"] =~ "Sprint 24, J1: "
    assert newest["summary"] =~ "2026.11.8"
    assert newest["summary"] =~ "(#1378)"
    assert [delete_after] = by_issue.("(#1378")
    assert String.starts_with?(delete_after, "GET /api/v1/journal (portfolixir.journal.list")
    assert delete_after =~ "carries after null"
    assert delete_after =~ ~s({"security_id": 42, "quotes": []})
    assert delete_after =~ "release 2026.11.8 and earlier are not rewritten"
    assert delete_after =~ "(#1378; ADR-0017, amendment of 2026-11-04)"

    # J2 (I16, rides #416; decision D-4): the journal's since=, the
    # family's paged delta. No route or tool; one item, on the journal read.
    assert newest["summary"] =~ "Sprint 24, J2: "
    assert [journal_since] = by_issue.("(I16, #416")
    assert String.starts_with?(journal_since, "GET /api/v1/journal (portfolixir.journal.list")
    assert journal_since =~ "since added"
    assert journal_since =~ "oldest first"
    assert journal_since =~ "2026-10-28T09:15:02.250000Z~48"
    assert journal_since =~ "Without since the read is unchanged"
    # Closing act (J2, the agent's lens): a walk reaches every entry at least
    # once and skips none; a page at the in-flight bound answers an as_of
    # with no ~id, and the next read may re-deliver entries (the delta_note).
    assert journal_since =~ "every entry at least once, none skipped"
    assert journal_since =~ "an as_of with no ~id"
    assert journal_since =~ "may re-deliver entries already read"
    refute journal_since =~ "each once"
    assert newest["summary"] =~ "reaches every entry at least once and skips none"
    refute newest["summary"] =~ "reaches every entry once"

    # D1 (FR-49; plan D-2): the position dossier, one route, its item naming
    # every part and the read it mirrors.
    assert newest["summary"] =~ "Sprint 24, D1 (FR-49): "
    assert "GET /api/v1/securities/:id/dossier" in newest["endpoints"]
    assert "portfolixir.securities.dossier" in newest["tools"]
    assert newest["summary"] =~ "1,423 bytes per profile"
    assert Enum.find(Contract.entries(), &(&1.version == 24)).prompts == []

    assert [dossier] =
             Enum.filter(
               newest["parameters"],
               &String.starts_with?(&1, "GET /api/v1/securities/:id/dossier")
             )

    for part <- ~w(security holdings metrics research events categories targets) do
      assert dossier =~ part
    end

    assert dossier =~ "total.quantity reads \"15\""
    # Closing act (D1, the agent's lens): holdings.rows is one row per depot,
    # not per portfolio, so a portfolio with two depots holding it has two.
    assert dossier =~ "one per depot (securities account) holding it, across portfolios"
    refute dossier =~ "for every portfolio holding it"
    assert dossier =~ "errors.merged_into"
    assert dossier =~ "(FR-49)"

    # B1 (I17, ADR-0046 amended 2026-11-04): every benchmark comparison
    # carries costs_paid, one item for the three reads.
    assert newest["summary"] =~ "Sprint 24, B1: "
    assert newest["summary"] =~ "costs_paid"
    assert newest["summary"] =~ "schema budget"

    assert [costs_paid] =
             Enum.filter(newest["parameters"], &String.contains?(&1, "(I17; ADR-0046"))

    assert String.starts_with?(
             costs_paid,
             "GET /api/v1/portfolios/:portfolio_id/performance/benchmark, " <>
               "GET /api/v1/views/:view_id/performance/benchmark and " <>
               "GET /api/v1/performance/benchmark"
           )

    assert costs_paid =~ "costs_paid {fees, taxes, window, excluded, computation_basis}"
    assert costs_paid =~ "the cash account that paid it"
    assert costs_paid =~ ~s(read fees "5", taxes "8")
    assert costs_paid =~ "not subtracted from end_value_delta"
    refute costs_paid =~ ~r/selection and timing/i

    # Sprint 23, M1 (version 23; #1115): the MCP companion moves to the MCP
    # SDK v2. Dated strictly after entry 22, so since=2026-11-03 still
    # returns it. No route, tool or prompt: what an agent sees change is two
    # protocol-level refusals and the stdio transport's read cap, one item
    # each, against the stdio capture the companion's tests hold. Found by
    # version from Sprint 24 on.
    s23 = Enum.find(data["entries"], &(&1["version"] == 23))
    assert s23["version"] == 23
    assert s23["date"] == "2026-11-04"
    assert String.starts_with?(s23["summary"], "Sprint 23, M1: ")
    assert s23["summary"] =~ "@modelcontextprotocol/server 2.4.0"
    assert s23["summary"] =~ "2025-11-25"
    assert s23["summary"] =~ "(#1115)"
    assert Enum.find(Contract.entries(), &(&1.version == 23)).prompts == []

    # Each story of the sprint appends its own items; each is found by its
    # issue, so a later story's item does not move another's.
    params = s23["parameters"]
    by_issue = fn marker -> Enum.filter(params, &String.contains?(&1, marker)) end
    assert [unknown_prompt, no_params] = by_issue.("(#1115)")
    assert String.starts_with?(unknown_prompt, "prompts/get ")
    assert unknown_prompt =~ ~s("Prompt no_such_prompt not found")
    assert unknown_prompt =~ ~s(where it read "MCP error -32602: Prompt no_such_prompt not found")
    assert String.starts_with?(no_params, "tools/call sent without its params object")
    assert no_params =~ "-32602 (invalid params)"
    assert no_params =~ "where it was -32603 (internal error)"

    # The closing act (the dependency lens, verified against a v1 build):
    # arguments that are not an object are refused the new way too, and a
    # missing arguments key is answered as before; the stdio transport's
    # 10 MB read cap was the v1 SDK's too, so no item claims it is new.
    assert no_params =~ "or with arguments that are not an object (null or a list)"
    assert no_params =~ "A tools/call whose params lack the arguments key"
    refute s23["summary"] =~ "message cap"

    for item <- [unknown_prompt, no_params], do: assert(item =~ "(#1115)")

    # Sprint 23, R2 (version 23; #1371; ADR-0053, amendment of 2026-11-02):
    # the read-only cash check, one item, and the summary says so.
    assert s23["summary"] =~ "R2 (#1371"
    assert s23["endpoints"] == ["GET /api/v1/transactions/cash_mismatch"]
    assert s23["tools"] == ["portfolixir.transactions.cash_mismatch"]
    assert s23["summary"] =~ "schema budget"
    assert [cash_mismatch, stated_cash] = by_issue.("(#1371")

    assert String.starts_with?(
             cash_mismatch,
             "GET /api/v1/transactions/cash_mismatch (portfolixir.transactions.cash_mismatch"
           )

    assert cash_mismatch =~ "stored_cash 806, derived_cash 816, difference -10"
    assert cash_mismatch =~ "(#1371)"

    # The PATCH's new 422, the rule the read lists the old rows of.
    assert String.starts_with?(stated_cash, "PATCH /api/v1/transactions/:id ")
    assert s23["summary"] =~ "does not state gross_amount"

    assert stated_cash =~
             "is required when quantity, price, fees, taxes or buy/sell change on a " <>
               "booking that stores its cash"

    assert stated_cash =~ ~s(expected <amount>"], 816.00 in the example)
    assert stated_cash =~ "(#1371; ADR-0053, amendment of 2026-11-02)"
    assert stated_cash =~ "turns a buy into a sell or back"

    assert stated_cash =~
             ~s(alone, no figure changed, answers 422 errors.gross_amount ["can't be blank"])

    # Sprint 23, R3 (#1368): the category result prices a member without a
    # quote at its last own trade price, as the valuation does, and names it.
    assert s23["summary"] =~ "Sprint 23, R3: "
    assert s23["summary"] =~ "(#1368)"
    assert [category_prices] = by_issue.("(#1368")
    assert String.starts_with?(category_prices, "GET /api/v1/category-results, ")
    assert category_prices =~ "GET /api/v1/views/:view_id/category-results"
    assert category_prices =~ "price_source"
    assert category_prices =~ "price_date"
    assert category_prices =~ "no_usable_price"
    assert category_prices =~ "(#1368; ADR-0010)"

    # Sprint 23, R4 (#1369): the open lots of the trades read name the
    # price they are valued at, the holdings read's rule. Its own item.
    assert s23["summary"] =~ "Sprint 23, R4: "
    assert s23["summary"] =~ "(#1369)"
    assert [open_lots] = by_issue.("(#1369)")
    assert String.starts_with?(open_lots, "GET /api/v1/securities/:security_id/trades")
    assert open_lots =~ "price_source"
    assert open_lots =~ "price_date"
    assert open_lots =~ "computation_basis.latest_price"

    # Every item belongs to one of the entry's stories: M1 two, R2 two,
    # R3 one, R4 one.
    assert length(params) == 2 + 2 + 1 + 1

    # Sprint 22's stacked PR, A1 (version 22; #1254): every capped list read
    # outside K17's five delta reads echoes its limit and truncated. Dated
    # strictly after entry 21, so since=2026-11-02 still returns it. No
    # route, tool or prompt; two items, one per place the fields sit. Found
    # by version from Sprint 23 on.
    a1 = Enum.find(data["entries"], &(&1["version"] == 22))
    assert a1["version"] == 22
    assert a1["date"] == "2026-11-03"
    assert String.starts_with?(a1["summary"], "Sprint 22's stacked PR, A1: ")
    assert a1["summary"] =~ "(#1254)"
    assert a1["endpoints"] == []
    assert a1["tools"] == []
    assert Enum.find(Contract.entries(), &(&1.version == 22)).prompts == []

    assert [top_level, in_data, targets, views, tie_break, offset_refusal, merge_flows, drawdown] =
             a1["parameters"]

    assert a1["summary"] =~ "U4"
    assert String.starts_with?(drawdown, "GET /api/v1/portfolios/:portfolio_id/risk")
    assert drawdown =~ "(#1343)"

    assert a1["summary"] =~ "A4"
    assert String.starts_with?(merge_flows, "GET /api/v1/securities_accounts/:id/merge_preview")
    assert merge_flows =~ "boundary_removed"
    assert merge_flows =~ "(#957; ADR-0050"

    assert a1["summary"] =~ "A2: "
    assert String.starts_with?(tie_break, "GET /api/v1/securities ")
    assert tie_break =~ "ascending in either direction"
    assert tie_break =~ "(#1294)"

    for endpoint <-
          ~w(/api/v1/transactions /api/v1/securities /api/v1/securities/:security_id/notes /api/v1/securities/:security_id/events /api/v1/portfolios/:portfolio_id/policy_rules) do
      assert offset_refusal =~ ~r/GET #{Regex.escape(endpoint)}[ ,]/, endpoint
    end

    assert offset_refusal =~ ~s(errors.offset ["is not used with a cursor; page by as_of"])
    assert offset_refusal =~ "(#1295)"
    assert a1["summary"] =~ "A3"
    assert String.starts_with?(targets, "GET /api/v1/portfolios/:portfolio_id/targets")
    assert targets =~ "(#1301)"
    assert String.starts_with?(views, "PUT /api/v1/views/:id/buckets")
    assert views =~ "include_all"
    assert views =~ ~s(a top-level include or exclude)
    assert views =~ ~s(["is set with PUT /api/v1/views/:id/buckets"])
    assert views =~ "(#1315)"

    for endpoint <-
          ~w(/api/v1/journal /api/v1/merges /api/v1/exchange_rates /api/v1/securities/:security_id/quotes) do
      assert top_level =~ "GET #{endpoint}", endpoint
    end

    assert top_level =~ "at the top level beside data"
    assert top_level =~ "limit 1, truncated true"
    assert top_level =~ "(#1254)"

    for endpoint <-
          ~w(/quotes/manual /snapshots /realized_gains /external_flows /costs /notes/unreviewed /notes/uncorroborated /notes/expiring /events/upcoming /events/unconfirmed /events/stale) do
      assert in_data =~ endpoint, endpoint
    end

    assert in_data =~ "the years of the annual matrix"
    assert in_data =~ "(#1254)"

    # Sprint 22's R1 (version 21; #1291, ADR-0003 amended 2026-11-01): every
    # write refuses a JSON number in a financial field with a named 422. Dated
    # strictly after entry 20, so since=2026-11-01 still returns it. R1 adds
    # no route, tool or prompt; R6 (#1292, #1290) adds two read-only
    # data-quality reads and their tools, one item each. Found by version
    # from the stacked PR on.
    r1 = Enum.find(data["entries"], &(&1["version"] == 21))
    assert r1["version"] == 21
    assert r1["date"] == "2026-11-02"
    assert r1["summary"] =~ "Sprint 22, R1"
    assert r1["summary"] =~ "#1291"
    assert r1["summary"] =~ "R6"

    assert r1["endpoints"] == [
             "GET /api/v1/splits/incomplete",
             "GET /api/v1/transactions/rate_only"
           ]

    assert r1["tools"] == [
             "portfolixir.splits.incomplete",
             "portfolixir.transactions.rate_only"
           ]

    # The read serves no prompts list; the manifest holds it.
    assert Enum.find(Contract.entries(), &(&1.version == 21)).prompts == []

    assert [refusal, incomplete_splits, rate_only, _income, trades, holdings, income_currency] =
             r1["parameters"]

    # Sprint 22's R9 (#1274, #1293): the income read's per-currency position
    # rows with native and converted figures, and the unconverted year.
    assert r1["summary"] =~ "R9"
    assert String.starts_with?(income_currency, "GET /api/v1/portfolios/:portfolio_id/income")
    assert income_currency =~ "native_gross 180.00, native_tax 36.00, native_net 144.00"
    assert income_currency =~ "excluded_count"
    assert income_currency =~ "interest_count"
    assert income_currency =~ "(#1274, #1293)"

    assert r1["summary"] =~ "R8"
    assert String.starts_with?(holdings, "GET /api/v1/portfolios/:portfolio_id/holdings")
    assert holdings =~ "price_source"
    assert holdings =~ "(#1316, #1332; ADR-0010)"
    assert r1["summary"] =~ "R5"
    assert String.starts_with?(trades, "GET /api/v1/securities/:security_id/trades")
    assert trades =~ "third_currency"
    assert trades =~ "other_account_currency"
    assert trades =~ "zero_amount"
    assert trades =~ "skipped_zero_amount"
    # The sync serves the count only; the rows are listed by the mix task.
    refute trades =~ "skipped_zero_amount_rows"
    assert trades =~ "mix portfolixir.backfill_settlement_legs"
    assert trades =~ "(#1310, #1311, #1317)"
    assert String.starts_with?(incomplete_splits, "GET /api/v1/splits/incomplete")
    assert incomplete_splits =~ "remedy"
    assert incomplete_splits =~ "(#1292)"
    assert String.starts_with?(rate_only, "GET /api/v1/transactions/rate_only")
    assert rate_only =~ "difference -0.008"
    assert rate_only =~ "(#1290)"
    assert String.starts_with?(refusal, "Every POST, PUT, PATCH and DELETE under /api/v1")
    assert refusal =~ ~s(["must be a decimal string"])
    assert refusal =~ "1234567890.12345678"
    assert refusal =~ "ADR-0003, amendment of 2026-11-01"

    for field <- ~w(amount quantity price close fees taxes settlement_fx_rate church_tax_rates) do
      assert refusal =~ field, field
    end

    # Sprint 22's R7 (#1309, the plan's D-5): Income reads the withheld tax
    # on an interest booking as on a dividend; the item quotes the basis the
    # read now serves, from Portfolixir.Portfolios.Income.
    assert r1["summary"] =~ "#1309"

    income =
      Enum.find(
        r1["parameters"],
        &String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/income")
      )

    assert is_binary(income)
    assert income =~ "portfolixir.portfolios.income"
    assert income =~ "gross 100.00, tax 26.38 and net 73.62"
    assert income =~ "the writes keep accepting taxes on interest"

    assert income =~
             "gross is net (gross_amount) plus the withheld tax (taxes), read alike on a " <>
               "dividend and on an interest booking, a bond's coupon included; a booking " <>
               "without taxes has gross equal to net"

    # Sprint 21's UI batch (version 20): stacked PR 2's one entry (the
    # amendment's D-3), #1210's month totals on the Costs read, its one item;
    # the γ stories' screens are named as screens, with the two places where
    # code under a screen moved (#1187's archived-plan rule, #1149's Format)
    # and the stored note #1179 renames. No route, tool or prompt is added or
    # removed. Found by version from Sprint 22 on.
    ui_batch = Enum.find(data["entries"], &(&1["version"] == 20))

    assert ui_batch["date"] == "2026-11-01"
    assert ui_batch["summary"] =~ "Sprint 21, the UI batch"
    assert ui_batch["endpoints"] == []
    assert ui_batch["tools"] == []
    assert Enum.find(Contract.entries(), &(&1.version == 20)).prompts == []
    assert ui_batch["summary"] =~ "γ4"
    assert ui_batch["summary"] =~ "boards 01 to 08"
    assert ui_batch["summary"] =~ "byte-identical"
    assert ui_batch["summary"] =~ "Format"

    for id <-
          ~w(#1210 #1104 #1112 #1114 #1121 #1122 #1123 #1125 #1130 #1138 #1139 #1145 #1147 #1148 #1149 #1150 #1151 #1155 #1157 #1158 #1160 #1161 #1162 #1163 #1165 #1166 #1169 #1171 #1178 #1179 #1180 #1181 #1187 #1191 #1201 #1207 #1208 #1211 #962 H45) do
      assert ui_batch["summary"] =~ id, id
    end

    # γ4 (#1210): each month of the Costs read carries its total, with its
    # basis quoted from Portfolixir.Portfolios.Costs.
    assert [costs] = ui_batch["parameters"]
    assert String.starts_with?(costs, "GET /api/v1/costs (portfolixir.cashflow.costs")
    assert costs =~ "annual[].months"
    assert costs =~ "excluded"
    assert costs =~ "\"-4\""

    assert costs =~
             "each month's total is that month's fees plus its taxes, both after the " <>
               "conversion above; a year's fees_total, taxes_total and total sum its " <>
               "twelve months; an excluded cost is in no total"

    assert costs =~
             "a year/month matrix of fees, taxes and a total per month and per year " <>
               "(computation_basis.totals)"

    assert costs =~ "(#1210"

    # Sprint 21's money stories (version 19): stacked PR 1's one entry, its
    # items named by their issues and its summary grouped by the plan's α and
    # β stories. #1214 is entry 18's (the amendment's D-3). No route, tool or
    # prompt is added or removed.
    money = Enum.find(data["entries"], &(&1["version"] == 19))

    assert money["version"] == 19
    assert money["date"] == "2026-10-31"
    assert money["summary"] =~ "Sprint 21, the money after the first import"
    assert money["endpoints"] == []
    assert money["tools"] == []
    # The read serves no prompts list; the manifest holds it.
    assert Enum.find(Contract.entries(), &(&1.version == 19)).prompts == []
    refute money["summary"] =~ "#1214"

    for story <- ["α1", "α2", "α3", "α4", "α11", "β1", "β2", "β3"] do
      assert money["summary"] =~ story, story
    end

    for id <- ~w(#1199 #1196 #1198 #928 #1212 #1216 #1185 #1186) do
      assert money["summary"] =~ id, id

      assert Enum.any?(
               money["parameters"],
               &(&1 =~ "(#{id}" or &1 =~ "#{id})" or &1 =~ "#{id};" or &1 =~ ", #{id}")
             ),
             id
    end

    # α8, α9 and H53 rewrite the import preview, which has no route or tool.
    assert money["summary"] =~ "the import preview stories change nothing an agent sees"

    # α1 (#1199): a trade priced in a third currency is a 422 naming both.
    assert Enum.any?(
             money["parameters"],
             &(String.starts_with?(&1, "POST /api/v1/transactions and PATCH") and
                 &1 =~ "must be USD (the security's currency) or EUR (the cash account's)" and
                 &1 =~ "security_id" and &1 =~ "(#1199")
           )

    # α2 (#1196): a history run derives the settlement legs and counts them.
    assert Enum.any?(
             money["parameters"],
             &(String.starts_with?(&1, "POST /api/v1/exchange_rates/sync") and
                 &1 =~ "settlement_legs" and &1 =~ "not_run" and
                 &1 =~ "stopped_at_transaction_id" and &1 =~ "skipped_changed" and
                 &1 =~ "settlement_backfill" and &1 =~ "(#1196")
           )

    # α3 (#1198): a closed trade in its sale's currency, or unavailable.
    assert Enum.any?(
             money["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities/:security_id/trades") and
                 &1 =~ "unavailable_reason" and &1 =~ "lots_missing_leg" and
                 &1 =~ "by_reason" and &1 =~ "missing_settlement_leg" and &1 =~ "(#1198")
           )

    assert Enum.any?(
             money["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities/:id/merge_preview") and
                 &1 =~ "unavailable_trades" and &1 =~ "(#1198")
           )

    # α4 (#928): a coupon naming its bond is its income, at version 4.
    assert Enum.any?(
             money["parameters"],
             &(&1 =~ "portfolixir.views.contribution" and
                 &1 =~ "computation version 3 to 4" and &1 =~ "remainder.interest" and
                 &1 =~ "(#928")
           )

    assert Enum.any?(
             money["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/income") and
                 &1 =~ "positions" and &1 =~ "(#928")
           )

    # α11 (#1212): the reads state whether fees and taxes are in a figure.
    assert Enum.any?(
             money["parameters"],
             &(&1 =~ "fees_and_taxes_in_figures" and &1 =~ "basis_note" and
                 &1 =~ "portfolixir.portfolios.category_results" and &1 =~ "(#1212")
           )

    # β1 (#1216): the converter prompt says what the importer reads.
    assert Enum.any?(
             money["parameters"],
             &(&1 =~ "import_converter" and &1 =~ "first_setup" and &1 =~ "\"20\"" and
                 &1 =~ "(#1216)")
           )

    # β2 (#1185): the target reads take a draft's plan_id.
    assert Enum.any?(
             money["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/targets") and
                 &1 =~ "plan_id" and &1 =~ "is a plan of another classification" and
                 &1 =~ "names a draft" and &1 =~ "portfolixir.targets.list_positions" and
                 &1 =~ "(#1185")
           )

    # β3 (#1186): a metric sort sorts the whole list and pages after it.
    assert Enum.any?(
             money["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities?sort=") and
                 &1 =~ "performance_1y" and &1 =~ "pages after" and &1 =~ "(#1186)")
           )

    # Entry 17's #1133 item, corrected in place with entry 19 (#1185): the
    # target reads take plan_id since β2.
    gamma = Enum.find(data["entries"], &(&1["version"] == 17))

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "PUT /api/v1/portfolios/:portfolio_id/targets") and
                 &1 =~ "corrected with entry 19" and
                 not (&1 =~ "The reads take no plan_id and keep following the active plan"))
           )

    # Entry 16's #1108 trades item, corrected in place with entry 19 (#1198):
    # the open decision is decided.
    sprint20 = Enum.find(data["entries"], &(&1["version"] == 16))

    assert Enum.any?(
             sprint20["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities/:security_id/trades") and
                 &1 =~ "#1108" and &1 =~ "decided with entry 19")
           )

    # Sprint 21, the security batch of 2026-10-12 (version 18): Lane S's one
    # entry, its items named by the triage's identifiers and grouped by its
    # lanes. No route, tool or prompt is added or removed.
    lane_s = Enum.find(data["entries"], &(&1["version"] == 18))

    assert lane_s["version"] == 18
    assert lane_s["date"] == "2026-10-29"
    assert lane_s["summary"] =~ "Sprint 21, the security batch of 2026-10-12"
    assert lane_s["endpoints"] == []
    assert lane_s["tools"] == []

    for lane <- ["S1", "S2", "S4", "S6", "S7"] do
      assert lane_s["summary"] =~ lane, lane
    end

    for id <-
          ~w(H03 H20 #1202 K16 H01 H02 H30 H31 H36 H37 K06 H35 K09 K11 K07 K17 #1214 H60 H54 H61 H11 H12 H13 H14 K12) do
      assert lane_s["summary"] =~ id, id

      assert Enum.any?(
               lane_s["parameters"],
               &(&1 =~ "(#{id}" or &1 =~ "#{id})" or &1 =~ "#{id};" or &1 =~ ", #{id}")
             ),
             id
    end

    # The S7 text rows arrived; no placeholder is left in the entry.
    refute Enum.any?(lane_s["parameters"], &(&1 =~ "pending"))

    # S1 (H03): IPv6 per /64, and 429 past the first-failure ceiling.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "Every authenticated /api/v1 route") and
                 &1 =~ "/64" and &1 =~ "429 with Retry-After, where it was answered 401" and
                 &1 =~ "(H03)")
           )

    # S2 (K16): the companion refuses to start beside Node's environment proxy.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "The MCP companion's start") and &1 =~ "NO_PROXY" and
                 &1 =~ "refuses to start" and &1 =~ "(K16)")
           )

    # S4 (H01, H02): the server's own bounds.
    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "2,000,000 bytes is answered 413" and &1 =~ "100 levels" and
                 &1 =~ "multipart" and &1 =~ "(H01, H02)")
           )

    # S4 (H30, H31, H36, H37): a malformed value is a 422 naming its field.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "PUT /api/v1/tax/parameters") and
                 &1 =~ "errors.church_tax_rates" and &1 =~ "(H30)")
           )

    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "portfolixir.classifications.categories.update" and
                 &1 =~ "-2147483648 to 2147483647" and &1 =~ "errors.position" and
                 &1 =~ "(H31)")
           )

    assert Enum.any?(lane_s["parameters"], &(&1 =~ "before any lookup" and &1 =~ "(H36)"))

    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "market_cap_rank must be a whole number" and
                 &1 =~ "sort=attr_market_cap_rank" and &1 =~ "(H37)")
           )

    # S4 (K06): a legacy zero rate is no rate.
    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "GET /api/v1/valuation" and &1 =~ "is no rate" and
                 &1 =~ "portfolixir.exchange_rates.list" and &1 =~ "(K06)")
           )

    # S6 (H35): a cross-currency trade with a rate and neither amount.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "POST /api/v1/transactions and PATCH") and
                 &1 =~ "is required for a cross-currency trade without a settlement amount" and
                 &1 =~ "currency_code, cash_account_id or securities_account_id" and
                 &1 =~ "(H35;")
           )

    # S6 (K09): a split scales the security's whole FIFO queue.
    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "portfolixir.trades.list" and &1 =~ "portfolixir.cashflow.realized_gains" and
                 &1 =~ "every open lot of the security's FIFO queue" and &1 =~ "(K09;")
           )

    # S6 (K11): the security merge preview states the FIFO restatement.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities/:id/merge_preview") and
                 &1 =~ "fifo_realized" and &1 =~ "fifo_basis" and
                 &1 =~ "portfolixir.securities_accounts.merge_preview" and &1 =~ "(K11)")
           )

    # S6 (K07): an unconverted payment is excluded and named.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/income") and
                 &1 =~ "excluded {count, currencies" and &1 =~ "computation_basis" and
                 &1 =~ "null" and &1 =~ "(K07)")
           )

    # S6 (K17): a capped delta read is a page.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/transactions, GET /api/v1/securities") and
                 &1 =~ "truncated" and &1 =~ "has_more" and &1 =~ "<ISO8601 instant>~<id>" and
                 &1 =~ "portfolixir.policy_rules.list" and &1 =~ "(K17)")
           )

    # S6 (#1214): a lost lock cycle is a retryable 409.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "PATCH /api/v1/transactions/:id") and
                 &1 =~ "read it again and retry the update" and &1 =~ "(#1214)")
           )

    # S6 (H60, H54): the writers take turns.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "POST /api/v1/splits") and &1 =~ "take turns" and
                 &1 =~ "(H60, H54)")
           )

    # S6 (H61): the logo writes and the default view name their actor.
    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "PUT /api/v1/settings/default_view" and &1 =~ "logo_source_host" and
                 &1 =~ "resource_type setting" and &1 =~ "(H61;")
           )

    # S7 (H11): merge refusals carry identifiers as data.
    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "portfolixir.securities.merge_preview" and &1 =~ "errors.source_isin" and
                 &1 =~ "errors.isins" and &1 =~ "(H11;")
           )

    # S7 (H12): the text rule covers every default-ignorable character.
    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "Default_Ignorable_Code_Point" and
                 &1 =~ "a variation selector without a base it can vary" and
                 &1 =~ "[U+XXXX]" and &1 =~ "(H12;")
           )

    # S7 (H13): add_version is hinted destructive and held from book.
    assert Enum.any?(
             lane_s["parameters"],
             &(String.starts_with?(&1, "portfolixir.policy_rules.add_version") and
                 &1 =~ "destructiveHint is true" and &1 =~ "PORTFOLIXIR_MCP_PROFILE=book" and
                 &1 =~ "(H13)")
           )

    # S7 (H14, K12): who named a rule, who recorded and corrected a tax row.
    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "name_author" and &1 =~ "rule_name_author" and &1 =~ "(H14)")
           )

    assert Enum.any?(
             lane_s["parameters"],
             &(&1 =~ "corrected_by" and &1 =~ "agent_institutions" and &1 =~ "(K12;")
           )

    # Entry 17's #974 item, corrected in place with entry 18 (H20, #1202): a
    # token generated as documented, not the 32-byte floor, makes a right
    # guess infeasible.
    gamma = Enum.find(data["entries"], &(&1["version"] == 17))

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "Every authenticated /api/v1 route") and
                 &1 =~ "not the 32-byte floor" and
                 not (&1 =~ "which the 32-byte floor makes infeasible"))
           )

    # Entry 8's text-rule items, corrected in place with entry 18 (H12): a
    # lone variation selector passes only after a base it can vary.
    sprint16 = Enum.find(data["entries"], &(&1["version"] == 8))

    assert Enum.any?(
             sprint16["parameters"],
             &(String.starts_with?(&1, "Every write that stores a name") and
                 &1 =~ "only after a base it can vary" and
                 not (&1 =~ "a single variation selector passes"))
           )

    assert Enum.any?(
             sprint16["parameters"],
             &(String.starts_with?(&1, "Every MCP tool's result") and
                 &1 =~ "one without a base it can vary")
           )

    # Sprint 20, commit group γ (version 17; β's 16 sits beneath it once the
    # groups are put in order): the agent's reads and writes, one entry for
    # the group, opened by C2's first surface change and extended by each
    # story after it. No route and no tool is added.
    assert gamma["version"] == 17
    assert gamma["date"] == "2026-10-08"
    assert gamma["summary"] =~ "Sprint 20 γ"
    assert gamma["endpoints"] == []
    assert gamma["tools"] == []

    # #1103: the securities list takes is_retired, and a data_quality set
    # beside a narrowing it contradicts matches nothing.
    assert gamma["summary"] =~ "#1103"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities?is_retired=") and
                 &1 =~ "portfolixir.securities.list" and &1 =~ "is_benchmark=true" and
                 &1 =~ "empty list" and &1 =~ "#1103")
           )

    # #1113: a data_quality set pages after its rule.
    assert gamma["summary"] =~ "#1113"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities?data_quality=&limit=&offset=") and
                 &1 =~ "after the rule" and &1 =~ "#1113")
           )

    # #1133: the target writes take an optional plan_id, and an archived
    # plan is refused.
    assert gamma["summary"] =~ "#1133"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "PUT /api/v1/portfolios/:portfolio_id/targets") and
                 &1 =~ "plan_id" and &1 =~ "is archived" and
                 &1 =~ "portfolixir.targets.delete_position" and &1 =~ "#1133")
           )

    # #1143: a refused target or cash-target weight names its row.
    assert gamma["summary"] =~ "#1143"

    assert Enum.any?(
             gamma["parameters"],
             &(&1 =~ "PUT /api/v1/portfolios/:portfolio_id/cash_target" and &1 =~ "errors.row" and
                 &1 =~ "\"cash\"" and &1 =~ "#1143")
           )

    # #1135: the plan tools' descriptions name position targets.
    assert gamma["summary"] =~ "#1135"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "portfolixir.plans.duplicate and portfolixir.plans.delete") and
                 &1 =~ "position targets" and &1 =~ "#1135")
           )

    # #940 (C3): a parent past the tree's 32nd level is refused on parent_id,
    # and the category tools name the bound.
    assert gamma["summary"] =~ "#940"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(
                 &1,
                 "POST /api/v1/classifications/:classification_id/categories"
               ) and
                 &1 =~ "would put a category on level 33" and
                 &1 =~ "portfolixir.classifications.categories.update" and &1 =~ "#940")
           )

    # #953 (C3): an assignment's entry carries its before-image; a resent set
    # and a clear of an inheriting position leave none.
    assert gamma["summary"] =~ "#953"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/journal (portfolixir.journal.list)") and
                 &1 =~ "position_bucket_override" and
                 &1 =~ "a clear of a position that already inherits leaves no entry" and
                 &1 =~ "#953")
           )

    # #965 (C3): a delete's policy-rule 409 and an account merge's guard
    # name records by their ids.
    assert gamma["summary"] =~ "#965"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "DELETE /api/v1/securities/:id, DELETE /api/v1/views/:id") and
                 &1 =~ "is read by N policy rule(s): #<id> (<status>)" and
                 &1 =~ "portfolixir.cash_accounts.merge_preview" and
                 &1 =~ "security #<id> sits in" and &1 =~ "#965")
           )

    # #965, the γ closing act (security lens): a re-booked split's 422 names
    # its portfolio by id.
    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "POST /api/v1/securities/:security_id/isin-change") and
                 &1 =~ "POST /api/v1/splits (portfolixir.splits.create)" and
                 &1 =~ "for portfolio #<id>" and &1 =~ "#965")
           )

    # #956 (C3) and #1137 (C4): the companion's HTTP listener compares a
    # browser's Origin whole, and binds loopback for an empty host.
    assert gamma["summary"] =~ "#956"
    assert gamma["summary"] =~ "#1137"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "The MCP companion's HTTP listener") and
                 &1 =~ "origin not allowed" and &1 =~ "PORTFOLIXIR_MCP_ALLOWED_HOSTS" and
                 &1 =~ "[::1]" and &1 =~ "#956" and
                 &1 =~ "an empty or blank PORTFOLIXIR_MCP_HOST binds 127.0.0.1" and
                 &1 =~ "#1137")
           )

    # The γ closing act (security lens, SL-F2 and SL-N2): an empty pair of
    # brackets reads as the loopback default, and the allowed hosts compare
    # in lower case.
    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "The MCP companion's HTTP listener") and
                 &1 =~ "and so does an empty pair of brackets ([])" and
                 &1 =~ "compared in lower case" and
                 &1 =~ "where a name with capitals was answered 403 by the SDK's Host check")
           )

    # #974 (C4, the plan's D-11): the bearer checks compare the token first,
    # on the API and on the companion.
    assert gamma["summary"] =~ "#974"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "Every authenticated /api/v1 route") and
                 &1 =~ "the MCP companion's HTTP listener" and
                 &1 =~ "a correct token passes while its source is locked out" and
                 &1 =~ "a wrong token counts against its source, locked or not" and
                 &1 =~ "#974")
           )

    # #974, the γ closing act (security lens): the token compares first only
    # where the 32-byte floor holds; a from-source server reading
    # PORTFOLIXIR_API_TOKEN alone holds it to none and stays lock-first.
    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "Every authenticated /api/v1 route") and
                 &1 =~ "while every configured token meets the 32-byte floor" and
                 &1 =~ "reads PORTFOLIXIR_API_TOKEN alone holds it to none" and
                 &1 =~ "consults the lock first, as before" and
                 not (&1 =~ "every token meets at boot"))
           )

    # #1159 (C5): a security merge records an ISIN choice and its date only
    # where it made the choice; a stored record keeps what it holds.
    assert gamma["summary"] =~ "#1159"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "POST /api/v1/securities/:id/merge") and
                 &1 =~ "portfolixir.merges.list" and
                 &1 =~ "manifest.choices holds identity_choice and isin_changed_on only where" and
                 &1 =~ "A record stored before keeps what it holds" and &1 =~ "#1159")
           )

    # #1159's rule on the collapse choice (D-14): every merge records
    # collapse_key_equal only where it had key-equal pairs.
    assert gamma["summary"] =~ "collapse_key_equal only where it had key-equal pairs"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "POST /api/v1/cash_accounts/:id/merge") and
                 &1 =~ "portfolixir.merges.list" and
                 &1 =~
                   "manifest.choices.collapse_key_equal holds the operator's choice only where" and
                 &1 =~ "a record stored before keeps what it holds" and &1 =~ "#1159")
           )

    # #1127 (C6): a security write that leaves the class empty stores bond
    # for a name with an explicit bond word; a stored class is kept.
    assert gamma["summary"] =~ "#1127"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(&1, "POST /api/v1/securities and PATCH") and
                 &1 =~ "stores bond where the name carries an explicit bond word" and
                 &1 =~ "A class stored before is kept" and &1 =~ "#1127")
           )

    # #1154, the γ closing act (correctness hunter): the contribution
    # analytics' stored rows gained the WKN, so both move to computation
    # version 3; the payload is unchanged.
    assert gamma["summary"] =~ "#1154"

    assert Enum.any?(
             gamma["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/performance/contribution"
               ) and
                 &1 =~ "performance_contribution and performance_view_contribution" and
                 &1 =~ "from computation version 2 to 3" and &1 =~ "carries no wkn" and
                 &1 =~ "#1154")
           )

    # Sprint 20, commit group β (version 16, after Sprint 19 PR β's 15): what
    # the ledger reports about it, the ADR-0015 amendment of 2026-10-07. B1
    # opened the entry (#1108): a cross-currency closed trade's fees and
    # taxes are converted at the trade's own rate; B2 rides it (#1107): the
    # Costs and income reports read them in the cash account's currency. No
    # route, tool or computation version moves; the four reads' figures do,
    # and the entry names them with identities 1 and 2.
    sprint20 = Enum.find(data["entries"], &(&1["version"] == 16))
    # Strictly after Sprint 19 PR β's entry (2026-10-07).
    assert sprint20["date"] == "2026-10-08"
    assert sprint20["summary"] =~ "Sprint 20 β"
    assert sprint20["summary"] =~ "ADR-0015 amendment of 2026-10-07"
    assert sprint20["summary"] =~ "cash account's currency"
    assert sprint20["summary"] =~ "No computation version moves"
    assert sprint20["endpoints"] == []
    assert sprint20["tools"] == []

    for issue <- ["#1108", "#1107", "#1051"] do
      assert sprint20["summary"] =~ issue, issue
    end

    assert Enum.any?(
             sprint20["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities/:security_id/trades") and
                 &1 =~ "portfolixir.trades.list" and &1 =~ "settlement_fx_rate" and
                 &1 =~ "basis 1007.5, proceeds 1196.25, realized_pnl_abs 188.75" and
                 &1 =~ "computation_basis.fees_and_taxes" and &1 =~ "#1108")
           )

    # BCH-1 (closing act): the claim "all in currency_code" holds where the
    # sell and the lots it closes are booked in one currency, and the entry
    # names the case where they are not (#1198, an open decision).
    assert Enum.any?(
             sprint20["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities/:security_id/trades") and
                 &1 =~
                   "all in currency_code where the sell and every lot it closes are " <>
                     "booked in one currency" and &1 =~ "#1198")
           )

    assert Enum.any?(
             sprint20["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/realized_gains") and
                 &1 =~ "portfolixir.cashflow.realized_gains" and
                 &1 =~ "realized_base 151 EUR" and &1 =~ "#1108")
           )

    assert Enum.any?(
             sprint20["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/costs") and
                 &1 =~ "portfolixir.cashflow.costs" and &1 =~ "fees 5, taxes 1, total 6 EUR" and
                 &1 =~ "computation_basis.currency" and &1 =~ "#1107")
           )

    assert Enum.any?(
             sprint20["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/income") and
                 &1 =~ "portfolixir.portfolios.income" and &1 =~ "gross 100, tax 20, net 80" and
                 &1 =~ "security_currency" and &1 =~ "#1107")
           )

    # B3 extends the entry (#1142, plan D-6): a return on no cost basis is
    # null, never "0", with its rule in the payload's computation basis,
    # on each read that serves the percentage, and annualized_return_reason
    # gains no_cost_basis.
    assert sprint20["summary"] =~ "B3, a zero cost basis has no return (#1142)"

    for {read, tool, fragments} <- [
          {"GET /api/v1/securities/:security_id/trades", "portfolixir.trades.list",
           [
             "realized_pnl_pct null",
             "unrealized_pnl_pct null",
             "annualized_return_reason no_cost_basis",
             "computation_basis.realized_pnl_pct",
             "computation_basis.unrealized_pnl_pct"
           ]},
          {"GET /api/v1/realized_gains", "portfolixir.cashflow.realized_gains",
           [
             "realized_pnl_pct null",
             "annualized_return_reason no_cost_basis",
             "computation_basis.realized_pnl_pct"
           ]},
          {"GET /api/v1/portfolios/:portfolio_id/holdings", "portfolixir.holdings.list",
           [
             "unrealized_pnl_pct null",
             "security_id=",
             "fields=",
             "computation_basis.unrealized_pnl_pct"
           ]}
        ] do
      assert Enum.any?(
               sprint20["parameters"],
               &(String.starts_with?(&1, read) and &1 =~ tool and &1 =~ "#1142" and
                   Enum.all?(fragments, fn fragment -> &1 =~ fragment end))
             ),
             read
    end

    # #1142's last sibling (D-14; D-6 answers it): the decomposition's three
    # percentages on a zero base_cost are null too, on a holding and on an
    # open lot, with the rule in computation_basis.decomposition_pct; the
    # B3 line no longer says they are unchanged.
    assert Enum.any?(
             sprint20["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/portfolios/:portfolio_id/holdings") and
                 &1 =~ "portfolixir.holdings.list" and
                 &1 =~ "GET /api/v1/securities/:security_id/trades" and
                 &1 =~ "portfolixir.trades.list" and
                 &1 =~ "price_return_pct, currency_return_pct and total_return_base_pct null" and
                 &1 =~ "base_cost is \"0\"" and
                 &1 =~ "computation_basis.decomposition_pct" and &1 =~ "#1142")
           )

    refute Enum.any?(sprint20["parameters"], &(&1 =~ "of the decomposition are unchanged"))

    # B4 extends the entry (#1101, plan D-7): data_quality takes
    # implausible_quote, the held securities whose quotes contradict their
    # own bookings, with the findings and the computation basis in the
    # envelope; the MCP enum carries it.
    assert Enum.any?(
             sprint20["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities?data_quality=") and
                 &1 =~ "portfolixir.securities.list" and &1 =~ "implausible_quote" and
                 &1 =~ "[1/2, 2]" and &1 =~ "7 days before" and &1 =~ "two_scales" and
                 &1 =~ "findings" and &1 =~ "computation_basis" and &1 =~ "#1101")
           )

    # The deposits-and-withdrawals read, the amendment's point 1 for a
    # deposit's or removal's cash (#1107).
    assert sprint20["summary"] =~ "deposits-and-withdrawals"

    assert Enum.any?(
             sprint20["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/external_flows") and
                 &1 =~ "portfolixir.cashflow.external_flows" and
                 &1 =~ "reads deposits 100 EUR, where it read 80" and
                 &1 =~ "computation_basis.currency" and &1 =~ "#1107")
           )

    # Sprint 19, PR β (version 15, after PR α's 14): a stranger's first run
    # and the agent's reads, one entry for the lane PR. B5 adds the
    # performance family's Everything form and the all-portfolios category
    # result (#1056, #1091's read half, D-7), and names the survivor of a
    # merged-away benchmark security (#959); B2's missing logo file (#933)
    # and B3's companion failure modes (#1043, #1045) ride the entry. Found
    # by version from Sprint 20 on.
    beta = Enum.find(data["entries"], &(&1["version"] == 15))
    # Strictly after α's entry (2026-10-06), which since= compares against.
    assert beta["date"] == "2026-10-07"
    assert beta["summary"] =~ "Sprint 19 PR β"
    assert beta["tools"] == []

    assert beta["endpoints"] == [
             "GET /api/v1/performance",
             "GET /api/v1/performance/benchmark",
             "GET /api/v1/performance/contribution",
             "GET /api/v1/category-results"
           ]

    for issue <- ["#1056", "#1091", "#959", "#933", "#1043", "#1045"] do
      assert beta["summary"] =~ issue, issue
    end

    assert Enum.any?(
             beta["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities/:id/merge_preview") and
                 &1 =~ "identifiers.differences" and &1 =~ "#933")
           )

    # #933, review pass 2: unambiguous about the path, and why MCP adds no tool.
    assert beta["summary"] =~ "its path is never cleared"
    assert beta["summary"] =~ "no logo-status tool"
    assert beta["summary"] =~ "projection=full"
    refute Enum.any?(beta["parameters"], &(&1 =~ "description unchanged"))

    assert Enum.any?(
             beta["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/performance, GET /api/v1/performance/benchmark and GET /api/v1/performance/contribution"
               ) and
                 &1 =~ "EUR" and &1 =~ "first portfolio's base currency" and
                 &1 =~ "computation_basis.input_series" and &1 =~ "#1056")
           )

    assert Enum.any?(
             beta["parameters"],
             &(&1 =~ "portfolixir.views.performance" and &1 =~ "portfolixir.views.benchmark" and
                 &1 =~ "portfolixir.views.contribution" and &1 =~ "id" and &1 =~ "optional" and
                 &1 =~ "#1056")
           )

    assert Enum.any?(
             beta["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/category-results") and &1 =~ "scope" and
                 &1 =~ "all" and &1 =~ "excluded_members" and &1 =~ "native_costs" and
                 &1 =~ "portfolixir.portfolios.category_results" and &1 =~ "#1091")
           )

    assert Enum.any?(
             beta["parameters"],
             &(&1 =~ "benchmark=security:" and &1 =~ "merged_into" and &1 =~ "#959")
           )

    assert Enum.any?(
             beta["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities/:security_id/logo") and
                 &1 =~ "file_missing" and &1 =~ "has_logo" and &1 =~ "#933")
           )

    assert Enum.any?(
             beta["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities?logo_status=") and
                 &1 =~ "data_quality=missing_logo" and &1 =~ "portfolixir.securities.list" and
                 &1 =~ "missing_logo (none and unlocked, or file gone)" and
                 &1 =~ "missing_logo (no stored logo, not locked to none)" and
                 &1 =~ "whatever its lock" and &1 =~ "#933")
           )

    assert Enum.any?(
             beta["parameters"],
             &(&1 =~ "502" and &1 =~ "504" and &1 =~ "outcome unknown" and &1 =~ "#1045")
           )

    assert Enum.any?(beta["parameters"], &(&1 =~ "exits 1" and &1 =~ "#1043"))

    # Sprint 19, PR α (version 14, after PR #1102's 13): the money a
    # stranger checks first, one entry for the lane PR. M3 opened it: the performance and the
    # contribution reads, in both forms, name a cash account that counted
    # zero for want of a rate path (#1055, ADR-0051 §10). No route and no
    # tool is added; M4, M6 and M7 extend the entry. Found by version from
    # PR β on.
    alpha = Enum.find(data["entries"], &(&1["version"] == 14))
    # M4, M6 and M7 extended the entry on 2026-10-06, so its date moved with
    # them: a since=2026-10-05 poller sees them.
    assert alpha["date"] == "2026-10-06"
    assert alpha["summary"] =~ "Sprint 19"
    assert alpha["summary"] =~ "M3"
    assert alpha["endpoints"] == []
    assert alpha["tools"] == []

    # M4 adds no field: a cross-currency trade's fees and taxes are read in
    # its cash account's currency, and the entry says which figures move,
    # a trade with no rate for its price currency included (#1051).
    assert alpha["summary"] =~ "M4"
    assert alpha["summary"] =~ "cash account's currency"
    assert alpha["summary"] =~ "#1051"
    assert alpha["summary"] =~ "a trade with no rate for its price currency"

    # M6 adds a payload field, no schema byte (D-10): every valuation read
    # counts the cash accounts it leaves out of total_cash for want of a
    # rate path, and its note says so (#1081, D-3).
    assert alpha["summary"] =~ "M6"
    assert alpha["summary"] =~ "#1081"
    assert alpha["summary"] =~ "unvalued_cash_count"

    assert Enum.any?(
             alpha["parameters"],
             &(String.starts_with?(
                 &1,
                 "GET /api/v1/portfolios/:portfolio_id/valuation, GET /api/v1/views/:view_id/valuation and GET /api/v1/valuation"
               ) and &1 =~ "portfolixir.portfolios.valuation" and
                 &1 =~ "portfolixir.views.valuation" and &1 =~ "unvalued_cash_count" and
                 &1 =~ "valuation_note" and &1 =~ "include_positions" and &1 =~ "#1081")
           )

    for read <- [
          "GET /api/v1/portfolios/:portfolio_id/performance and GET /api/v1/views/:view_id/performance",
          "GET /api/v1/portfolios/:portfolio_id/performance/contribution and " <>
            "GET /api/v1/views/:view_id/performance/contribution",
          "GET /api/v1/portfolios/:portfolio_id/performance/benchmark and " <>
            "GET /api/v1/views/:view_id/performance/benchmark"
        ] do
      assert Enum.any?(
               alpha["parameters"],
               &(String.starts_with?(&1, read) and &1 =~ "unvalued_cash_accounts" and
                   &1 =~ "first_rate_date" and &1 =~ "#1055")
             ),
             read
    end

    # M7 (#1068, D-15) adds a data_quality value and a reading field, no
    # tool: securities.list's data_quality takes two_scales, and the detail
    # read's bond.two_scales names its direction, the reverse band and the
    # master-data signal.
    assert alpha["summary"] =~ "M7"
    assert alpha["summary"] =~ "#1068"
    assert alpha["summary"] =~ "two_scales"

    assert Enum.any?(
             alpha["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities?data_quality=") and
                 &1 =~ "portfolixir.securities.list" and &1 =~ "two_scales" and
                 &1 =~ "#1068")
           )

    assert Enum.any?(
             alpha["parameters"],
             &(String.starts_with?(&1, "GET /api/v1/securities/:id") and
                 &1 =~ "portfolixir.securities.get" and &1 =~ "direction" and
                 &1 =~ "reverse" and &1 =~ "1/500 to 1/20" and
                 &1 =~ "maturity_date or coupon_rate" and &1 =~ "now carries its figures")
           )

    # #1078 rides M7: the class a create or update stores for some names moves.
    assert alpha["summary"] =~ "#1078"
    refute alpha["summary"] =~ "with no figure changed, names a bond"

    assert Enum.any?(
             alpha["parameters"],
             &(String.starts_with?(&1, "POST /api/v1/securities and PATCH /api/v1/securities/:id") and
                 &1 =~ "Muster Computer Corp" and &1 =~ "#1078")
           )

    # The review round: the day before the window counts, and an account
    # still at zero on the last day says so.
    assert Enum.any?(
             alpha["parameters"],
             &(&1 =~ "the day before the window (the start value) included" and
                 &1 =~ "unvalued_through_end")
           )

    # Retiring over MCP (version 13, after Sprint 18's PR γ; PR #1102): the
    # update tool takes is_retired, the remedy the delete names when research
    # notes or policy-rule versions reference a security, and a retired
    # security leaves the three catalog-hygiene sets. No route or tool is
    # added. Found by version from PR α on.
    retire = Enum.find(data["entries"], &(&1["version"] == 13))
    assert retire["endpoints"] == []
    assert retire["tools"] == []
    assert retire["summary"] =~ "is_retired"

    assert Enum.any?(
             retire["parameters"],
             &(&1 =~ "portfolixir.securities.update" and &1 =~ "is_retired" and
                 &1 =~ "PATCH /api/v1/securities/:id" and &1 =~ "journaled")
           )

    assert Enum.any?(
             retire["parameters"],
             &(&1 =~ "data_quality" and &1 =~ "stale_quote" and &1 =~ "missing_quote" and
                 &1 =~ "missing_logo" and &1 =~ "retired")
           )

    # Sprint 18, PR γ (version 12, after PR β's 11): the screens a stranger
    # meets, one entry for the lane PR. U1 opened it: a split is deleted
    # whole, from any of its rows, in one journaled step (#912, ADR-0028 §1).
    # Found by version from here on.
    sprint18_gamma = Enum.find(data["entries"], &(&1["version"] == 12))
    assert sprint18_gamma["summary"] =~ "U1"
    assert sprint18_gamma["endpoints"] == ["DELETE /api/v1/splits/:transaction_id"]

    # Its MCP twin, an admin tool (the full profile only).
    assert sprint18_gamma["tools"] == ["portfolixir.splits.delete"]

    assert Enum.any?(
             sprint18_gamma["parameters"],
             &(&1 =~ "DELETE /api/v1/splits/:transaction_id" and &1 =~ "#912")
           )

    # U7 extends it: a bond's master data on the securities routes, and the
    # bond reading with each metric's computation basis on the detail read
    # (#330, ADR-0052). No endpoint is added.
    assert sprint18_gamma["summary"] =~ "U7"

    assert Enum.any?(
             sprint18_gamma["parameters"],
             &(&1 =~ "GET /api/v1/securities/:id" and &1 =~ "coupon_rate" and
                 &1 =~ "computation_basis" and &1 =~ "#330")
           )

    # The closing act on U7, finding 9: a yield is a ratio rounded at scale
    # 6, which the JSON then writes without trailing zeros, not a ratio "at
    # scale 6"; the two bond decimals follow the stored-amount rule.
    bond_entry = Enum.find(sprint18_gamma["parameters"], &(&1 =~ "coupon_rate" and &1 =~ "#330"))
    assert bond_entry =~ "rounded half up at scale 6"
    refute bond_entry =~ "a ratio at scale 6"
    assert bond_entry =~ "coupon_rate and face_value keep 6 decimal places"

    # Its MCP half: the two security writes take the fields, the detail tool
    # names the reading; no tool is added.
    assert Enum.any?(
             sprint18_gamma["parameters"],
             &(&1 =~ "portfolixir.securities.update" and &1 =~ "portfolixir.securities.get" and
                 &1 =~ "#330")
           )

    # Sprint 18, PR β (version 11): the operator's money surface, one entry
    # for the lane PR. F4 opened it: the category result takes the view scope
    # in the performance family's two forms (#901). Found by version from
    # here on.
    sprint18_beta = Enum.find(data["entries"], &(&1["version"] == 11))
    assert sprint18_beta["summary"] =~ "F4"
    assert "GET /api/v1/views/:view_id/category-results" in sprint18_beta["endpoints"]

    assert Enum.any?(
             sprint18_beta["parameters"],
             &(&1 =~ "portfolixir.portfolios.category_results" and &1 =~ "view" and
                 &1 =~ "#901")
           )

    # F5 extends it: the total across every portfolio, a read with no view,
    # reached by the view valuation tool without an id (#1007, D-5).
    assert sprint18_beta["summary"] =~ "F5"
    assert "GET /api/v1/valuation" in sprint18_beta["endpoints"]

    assert Enum.any?(
             sprint18_beta["parameters"],
             &(&1 =~ "portfolixir.views.valuation" and &1 =~ "#1007")
           )

    # F2 extends it: which position made how much of a period's result, in
    # the performance family's two forms (FR-41, ADR-0051 §6 and §11).
    assert sprint18_beta["summary"] =~ "F2"

    for endpoint <- [
          "GET /api/v1/portfolios/:portfolio_id/performance/contribution",
          "GET /api/v1/views/:view_id/performance/contribution"
        ] do
      assert endpoint in sprint18_beta["endpoints"]
    end

    assert Enum.any?(
             sprint18_beta["parameters"],
             &(&1 =~ "computation_basis" and &1 =~ "FR-41")
           )

    # Their MCP twins, read tools in every profile.
    assert "portfolixir.portfolios.contribution" in sprint18_beta["tools"]
    assert "portfolixir.views.contribution" in sprint18_beta["tools"]

    # Sprint 17, PR γ (version 10, after PR β's 9): the operator's due
    # surfaces — the annualized return on both closed-trade reads and the
    # unmatched sells (#984), the merge list's removed bookings per reason
    # (ADR-0050 §12), and the new read of a security's manual quotes with its
    # MCP twin (T-9). Found by version from here on.
    sprint17_gamma = Enum.find(data["entries"], &(&1["version"] == 10))

    assert sprint17_gamma["endpoints"] == [
             "GET /api/v1/securities/:security_id/quotes/manual"
           ]

    assert sprint17_gamma["tools"] == ["portfolixir.quotes.manual"]
    assert Enum.any?(sprint17_gamma["parameters"], &(&1 =~ "annualized_return"))
    assert Enum.any?(sprint17_gamma["parameters"], &(&1 =~ "unmatched_sells"))
    assert Enum.any?(sprint17_gamma["parameters"], &(&1 =~ "deleted_by_reason"))

    # Sprint 17's PR β (version 9): the lane's one entry, opened by the MCP
    # companion's tool profiles (A1, #992). It moves no route. Found by
    # version from here on.
    sprint17_beta = Enum.find(data["entries"], &(&1["version"] == 9))
    assert sprint17_beta["endpoints"] == []
    assert Enum.any?(sprint17_beta["parameters"], &(&1 =~ "PORTFOLIXIR_MCP_PROFILE"))
    # A2 (#993): the twin scope tools name each other, extending the entry.
    assert Enum.any?(sprint17_beta["parameters"], &(&1 =~ "Scope twin"))
    # A4 (#983): the two prompts, and why they are MCP only.
    assert Enum.any?(
             sprint17_beta["parameters"],
             &(&1 =~ "first_setup" and &1 =~ "import_converter")
           )

    assert sprint17_beta["summary"] =~ "MCP only"

    # Sprint 16 (version 8): the batch's one entry, opened by the error
    # envelope of the errors the server answers itself (E25 S2, F68). Found by
    # version from here on.
    sprint16 = Enum.find(data["entries"], &(&1["version"] == 8))
    assert Enum.any?(sprint16["parameters"], &(&1 =~ ~s({"errors": {"detail")))
    # ADR-0050 §11 L1: the identity-field freezes answer 422 on the PATCHes
    # that expose a currency, extending the same entry.
    assert Enum.any?(sprint16["parameters"], &(&1 =~ "is frozen once referenced"))

    # Sprint 15 (version 7): the policy-rules family (ADR-0049) — its reads,
    # its writes and their MCP twins. Found by version from here on.
    sprint15 = Enum.find(data["entries"], &(&1["version"] == 7))
    assert "GET /api/v1/portfolios/:portfolio_id/policy_rules" in sprint15["endpoints"]
    assert "POST /api/v1/policy_rules/:id/versions" in sprint15["endpoints"]
    assert "portfolixir.policy_rules.add_version" in sprint15["tools"]

    # Sprint 14 (version 6) moved parameters only: the portfolio metrics on
    # the risk read, `required` on both metric payloads (#838), since= on the
    # row collections (#830). Found by version, like every older entry.
    sprint14 = Enum.find(data["entries"], &(&1["version"] == 6))
    assert Enum.any?(sprint14["parameters"], &(&1 =~ "risk_free_rate"))
    assert Enum.any?(sprint14["parameters"], &(&1 =~ "required"))
    assert Enum.any?(sprint14["parameters"], &(&1 =~ "since="))

    sprint13 = Enum.find(data["entries"], &(&1["version"] == 5))
    assert "GET /api/v1/securities/:security_id/metrics" in sprint13["endpoints"]
    assert "portfolixir.securities.metrics" in sprint13["tools"]
    # Found by version, not by position: a newer entry must not move it.
    sprint9 = Enum.find(data["entries"], &(&1["version"] == 2))
    assert "GET /api/v1/securities/:security_id/notes" in sprint9["endpoints"]
    assert "GET /api/v1/contract" in sprint9["endpoints"]
    assert "portfolixir.notes.append" in sprint9["tools"]
    assert "portfolixir.contract.get" in sprint9["tools"]
    assert Enum.any?(sprint9["parameters"], &(&1 =~ "include_positions"))
    assert Enum.any?(sprint9["parameters"], &(&1 =~ "min_drift"))
    assert Enum.any?(sprint9["parameters"], &(&1 =~ "scope=latest|history"))

    # Strictly after the last change: nothing moved.
    last = Contract.last_changed_at()

    %{"data" => quiet} = get_json(conn, "/api/v1/contract?since=#{Date.to_iso8601(last)}")
    assert quiet["changed"] == false
    assert quiet["entries"] == []
    assert quiet["since"] == Date.to_iso8601(last)

    # The day before: everything dated on the last-changed day is new.
    day_before = Date.add(last, -1)
    %{"data" => moved} = get_json(conn, "/api/v1/contract?since=#{Date.to_iso8601(day_before)}")
    assert moved["changed"] == true
    assert Enum.all?(moved["entries"], &(&1["date"] > Date.to_iso8601(day_before)))

    assert %{"errors" => %{"since" => ["is invalid"]}} =
             get_json(conn, "/api/v1/contract?since=yesterday", 422)
  end

  test "a blank since means the full manifest and a non-string since is a 422", %{conn: conn} do
    assert get_json(conn, "/api/v1/contract?since=")["data"]["since"] == nil

    assert %{"errors" => %{"since" => ["is invalid"]}} =
             get_json(conn, "/api/v1/contract?since[]=x", 422)
  end
end
