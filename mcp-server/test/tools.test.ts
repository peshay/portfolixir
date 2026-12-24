import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { createApiClient } from "../src/api-client.js";
import { callTool, listTools } from "../src/tools.js";
import { assertRefused, assertSent } from "./support/calls.js";
import { createRecordingClient } from "./support/recording-client.js";

describe("Portfolixir MCP tools", () => {
  it("say what the performance, benchmark, target and allocation figures are", () => {
    const tools = listTools();
    const performance = tools.find((tool) => tool.name === "portfolixir.portfolios.performance");
    assert.match(performance?.description ?? "", /irr/i);

    // #568 (ADR-0034): both performance tools document the money-weighted
    // companions riding the response — invested capital, wealth multiple
    // (null when net invested is not positive) and the period MWR.
    for (const name of ["portfolixir.portfolios.performance", "portfolixir.views.performance"]) {
      const description = tools.find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /invested_capital/);
      assert.match(description, /wealth_multiple/);
      assert.match(description, /mwr/);
      // ADR-0039 C4 (I4): freshness and the computation basis ride every
      // performance payload; the tool descriptions must say so, so the agent
      // reads as_of/stale instead of assuming a just-computed figure.
      assert.match(description, /as_of/);
      assert.match(description, /stale/);
      assert.match(description, /computation_basis/);
      // S40 P2 (#1604): the period's money result rides the payload, so the
      // agent reads it instead of subtracting it.
      assert.match(description, /\bresult\b/);
    }

    // ADR-0034 §2: the agent reads from the tool why a figure is null. irr has
    // none above 1000 (100,000 % a year) although the flows have a rate, as
    // in a window of a few days, and mwr then has none only where the window
    // had a day without money, as computation_basis.gaps says.
    assert.match(
      performance?.description ?? "",
      /null \(no sign change, no convergence, above 1000: 100,000 % a year\)/
    );
    assert.match(
      performance?.description ?? "",
      /mwr, the same rate not annualized: .*above irr's 1000 it is null only if a day held no money/
    );

    // S40 P2 (#1604): the portfolio tool says what result is and that it is
    // the contribution read's totals.result.
    assert.match(
      performance?.description ?? "",
      /result \(end_value - start_value - net_external_flows; contribution's totals\.result\)/
    );

    // ADR-0046 (#572): the two benchmark tools require the benchmark selector
    // and document both comparisons, the excluded flows, the freshness pair,
    // the computation basis and the frictionless assumption.
    for (const name of ["portfolixir.portfolios.benchmark", "portfolixir.views.benchmark"]) {
      const benchmarkTool = tools.find((tool) => tool.name === name);
      const description = benchmarkTool?.description ?? "";
      assert.ok(benchmarkTool?.inputSchema.required.includes("benchmark"), name);
      assert.equal(benchmarkTool?.inputSchema.properties.benchmark.type, "string");
      assert.match(description, /bought_once/);
      assert.match(description, /savings_plan/);
      assert.match(description, /end_value_delta/);
      assert.match(description, /excluded_flows/);
      assert.match(description, /rebase_day/);
      assert.match(description, /benchmark_mwr/);
      assert.match(description, /frictionless/);
      assert.match(description, /as_of/);
      assert.match(description, /stale/);
      assert.match(description, /computation_basis/);
      // Sprint 24 B1 (ADR-0046, amended 2026-11-04): the fees and taxes the
      // real portfolio booked in the window ride beside the gap, never in it.
      assert.match(description, /costs_paid/);
    }

    // ADR-0020: the target read/write tools and the per-plan cash-target tools
    // expose an integer `view` scope and a string cash_target_weight.
    const targetsList = tools.find((tool) => tool.name === "portfolixir.targets.list");
    assert.equal(targetsList?.inputSchema.properties.view.type, "integer");
    const targetsSet = tools.find((tool) => tool.name === "portfolixir.targets.set");
    assert.equal(targetsSet?.inputSchema.properties.view.type, "integer");
    const targetsDelete = tools.find((tool) => tool.name === "portfolixir.targets.delete");
    assert.equal(targetsDelete?.inputSchema.properties.view.type, "integer");

    // #481 fix round: the position-target tool descriptions state the [0,1]
    // string-fraction weight, that per-category/per-level sums are NOT enforced
    // in this slice, and the stale flag so an operating LLM reacts to it.
    const listPositions = tools.find(
      (tool) => tool.name === "portfolixir.targets.list_positions"
    );
    assert.match(listPositions?.description ?? "", /string fraction in \[0, ?1\]/);
    assert.match(listPositions?.description ?? "", /not enforced/i);
    assert.match(listPositions?.description ?? "", /stale/);
    assert.match(targetsSet?.description ?? "", /not enforced/i);

    // UAT polish round: each position row names its security.
    assert.match(listPositions?.description ?? "", /security_name/);
    // Sprint 37 closing act, A (ADR-0040, amendment of 2026-12-05, point 6):
    // with min_drift a row's drift comes with the target it was measured
    // against.
    assert.match(
      listPositions?.description ?? "",
      /kept rows carry drift_weight and drift_target_weight \(that renormalised target\)/
    );
    assert.match(listPositions?.description ?? "", /Without min_drift the rows carry neither/);

    // #481 slice 2a: the allocation reports the EFFECTIVE targets (ADR-0030)
    // including per-position SOLL/drift and the not-yet-held rows, so the
    // slice-1 "explicit category rows" breadcrumb must be gone; the pointer
    // to targets.list_positions stays for the maintenance view.
    const allocation = tools.find((tool) => tool.name === "portfolixir.portfolios.allocation");
    assert.match(allocation?.description ?? "", /targets\.list_positions/);
    assert.match(allocation?.description ?? "", /effective/i);
    assert.match(allocation?.description ?? "", /conflict/);
    assert.match(allocation?.description ?? "", /has_stale/);
    // Sprint 37 A1 (ADR-0040, amendment of 2026-12-05): a category's target
    // has three sources and the row names the one it read; the top-level sum
    // rolls a blank parent up, so no sentence explains a 0% top level.
    assert.match(allocation?.description ?? "", /target_source says which \(positions, own, children; null: no target\)/);
    assert.match(allocation?.description ?? "", /else its own weight, else its children's sum/);
    assert.match(allocation?.description ?? "", /top_level_target_sum is the roots' targets plus the cash target/);
    assert.doesNotMatch(allocation?.description ?? "", /untargeted top level/);
    // Sprint 37 A2 (ADR-0040, amendment of 2026-12-05, points 4 to 6): each
    // drift names the target it was measured against, the cash target is
    // never scaled, and no sentence says every target is renormalised.
    assert.match(allocation?.description ?? "", /drift_target_weight is the target a drift was measured against \(null: none\)/);
    assert.match(allocation?.description ?? "", /target \* \(1 - cash target\) \/ \(sum - cash target\)/);
    assert.match(allocation?.description ?? "", /the cash target is never scaled/);
    // Sprint 37 closing act, A: the formula's two exceptions, as contract
    // entry 37 states them, so the stated arithmetic reproduces every
    // drift_target_weight.
    assert.match(
      allocation?.description ?? "",
      /\(cash target 0 on the currency tree, whose cash is distributed; an unassigned security's position target is compared as stored\)/
    );
    assert.match(
      allocation?.description ?? "",
      /top_level_target_sum is the roots' targets plus the cash target \(not on the currency tree\)/
    );
    // Sprint 37 A3 (ADR-0023, amendment of 2026-12-05): the read says
    // whether a row has a target; without one it has no drift and no hint,
    // and a stored 0 is a target.
    assert.match(
      allocation?.description ?? "",
      /has_target \(rows, cash\) is false without a target: drift_weight and drift_value then null and its positions carry no category-share hint; a stored 0 is a target/
    );
    assert.match(allocation?.description ?? "", /targetless categories drop out/);
    assert.doesNotMatch(allocation?.description ?? "", /targets renormalised to the allocated share/);
    assert.match(allocation?.description ?? "", /not yet held/i);
    assert.doesNotMatch(allocation?.description ?? "", /explicit category rows/);

    const cashTargetGet = tools.find((tool) => tool.name === "portfolixir.portfolios.cash_target");
    assert.equal(cashTargetGet?.inputSchema.properties.view.type, "integer");
    const setCashTarget = tools.find(
      (tool) => tool.name === "portfolixir.portfolios.set_cash_target"
    );
    assert.deepEqual(setCashTarget?.inputSchema.properties.cash_target_weight.type, [
      "string",
      "null"
    ]);
    assert.deepEqual(setCashTarget?.inputSchema.required, ["portfolio_id", "cash_target_weight"]);
    assert.equal(setCashTarget?.inputSchema.properties.view.type, "integer");
  });

  // User story (#1135):
  // As the operator's agent about to duplicate or delete a plan version,
  // I want the tool descriptions to say that position targets go with it,
  // so that I do not take a delete for one that leaves the position rows,
  // or a copy for one that drops them.
  //
  // Acceptance criteria:
  // - portfolixir.plans.duplicate and portfolixir.plans.delete name the
  //   category and the position targets, as Targets.targets_of_plan/1
  //   copies and deletes both; neither says "category targets" alone.
  it("names position targets on the plan duplicate and delete (#1135)", () => {
    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";

    for (const name of ["portfolixir.plans.duplicate", "portfolixir.plans.delete"]) {
      assert.match(describe(name), /category and position targets/, name);
      assert.doesNotMatch(describe(name), /its category target(s| weights)/, name);
    }
  });

  // User story (Sprint 37 L1, #1531 and R-136; ADR-0027, note of 2026-12-05):
  // As an agent that lists, copies or deletes a plan version,
  // I want the tool descriptions to say that the cash target is the view's,
  // so that I do not look for it on a version, and do not take a delete for
  // one that leaves the scope actual-only while a cash target still steers.
  //
  // Acceptance criteria:
  // - portfolixir.plans.list promises no cash target on a version.
  // - portfolixir.plans.duplicate says the copy carries no cash target.
  // - portfolixir.plans.delete says the view's cash target stays and keeps
  //   steering, names the call that clears it, and no longer promises
  //   actual-only.
  it("says the cash target is the view's on the plan tools (S37 L1)", () => {
    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";

    assert.doesNotMatch(describe("portfolixir.plans.list"), /and the cash target weight/);
    assert.match(describe("portfolixir.plans.list"), /no cash target: it is the view's/);
    assert.match(describe("portfolixir.plans.duplicate"), /not the view's cash target/);
    assert.doesNotMatch(describe("portfolixir.plans.duplicate"), /targets and cash target\)/);
    assert.match(describe("portfolixir.plans.delete"), /view's cash target stays and keeps steering/);
    assert.match(describe("portfolixir.plans.delete"), /portfolixir\.portfolios\.set_cash_target/);
    assert.doesNotMatch(describe("portfolixir.plans.delete"), /actual-only/);
  });

  // User story (Sprint 37 closing act, L; ADR-0027, note of 2026-12-05):
  // As an agent that takes a plan id from portfolixir.plans.list,
  // I want the list to say that the row a view's cash target is stored on
  // is no version,
  // so that I do not hand its id to the delete, the copy, the activation
  // or the rename, which answer 404 for it.
  //
  // Acceptance criteria:
  // - portfolixir.plans.list names that row by its null classification_id
  //   and says it is no version.
  // - portfolixir.plans.delete still deletes "one plan version".
  it("says the cash target's row is no version on the plans list (S37 closing act)", () => {
    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";

    assert.match(describe("portfolixir.plans.list"), /its row \(null classification_id\) is no version/);
    assert.match(describe("portfolixir.plans.delete"), /^Delete one plan version /);
  });

  // User story (ADR-0027):
  // As the operator's agent,
  // I want depot snapshots to take and compare as the plan versions are to
  // copy and put in force, at parity with the API (FR-14, AR-11),
  // so that a restructuring (duplicate the plan, freeze the state, compare
  // later) never needs the screen.
  it("routes snapshot tools to the snapshots API with decimal-string output", async () => {
    const snapshot = { name: "Before restructuring", as_of: "2026-02-15" };

    await assertSent([
      ["everything", "portfolixir.snapshots.create", snapshot, "POST /api/v1/snapshots", snapshot],
      [
        "a view",
        "portfolixir.snapshots.create",
        { ...snapshot, view_id: 5 },
        "POST /api/v1/snapshots",
        { ...snapshot, view_id: 5 }
      ],
      [
        "a portfolio beside a snapshot",
        "portfolixir.snapshots.comparison",
        { portfolio_id: 1, snapshot_id: 3 },
        "GET /api/v1/portfolios/1/snapshots/3/comparison"
      ]
    ]);

    const tools = listTools();
    const comparison = tools.find((tool) => tool.name === "portfolixir.snapshots.comparison");
    assert.ok(comparison?.description.includes("string"));
  });

  it("issues a GET to /valuation for portfolixir.portfolios.valuation", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        total_value: "2000",
        unvalued_count: 0,
        positions: [{ security_id: 9, market_value: "1000", weight: "0.5", valued: true }]
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.valuation", { portfolio_id: 3 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/valuation");
    assert.equal(requests[0].token, "Bearer api-token");
    assert.match(result.content[0].text, /0\.5/);
  });

  // User story (FR-37, issue #665):
  // As the operating LLM agent,
  // I want roll-up-only aggregates and the drift threshold available over MCP
  // exactly as over the API,
  // so that the read-ergonomics win reaches the surface I actually use.
  //
  // Acceptance criteria:
  // - portfolios.valuation / portfolios.allocation forward include_positions;
  //   allocation also forwards min_drift (a Decimal string).
  it("forwards include_positions and min_drift", async () => {
    await assertSent([
      [
        "a valuation without its positions",
        "portfolixir.portfolios.valuation",
        { portfolio_id: 3, include_positions: false },
        "GET /api/v1/portfolios/3/valuation?include_positions=false"
      ],
      [
        "the drifts of the categories alone",
        "portfolixir.portfolios.allocation",
        { portfolio_id: 3, classification_id: 2, include_positions: false, min_drift: "0.05" },
        "GET /api/v1/portfolios/3/allocation?classification_id=2&include_positions=false&min_drift=0.05"
      ]
    ]);
  });

  // User story (issue #667):
  // As the operating LLM agent deciding a trim from the allocation drift,
  // I want tax_context=true on the allocation tool and the activity-aware
  // staleness named in the tax tool descriptions,
  // so that the tax headroom and its freshness are readable where the
  // decision is made.
  //
  // Acceptance criteria:
  // - portfolios.allocation forwards tax_context.
  // - The tax_snapshots.list and trim_budget descriptions name the
  //   staleness object and its activity condition.
  it("forwards tax_context and documents the staleness assessment (#667)", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.portfolios.allocation", {
      portfolio_id: 3,
      classification_id: 2,
      tax_context: true
    });
    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/allocation?classification_id=2&tax_context=true"
    );

    const tools = listTools();
    const snapshotList = tools.find((tool) => tool.name === "portfolixir.tax_snapshots.list");
    assert.match(String(snapshotList?.description), /staleness/);
    assert.match(String(snapshotList?.description), /activity_since_count/);

    const trimBudget = tools.find(
      (tool) => tool.name === "portfolixir.tax_snapshots.trim_budget"
    );
    assert.match(String(trimBudget?.description), /staleness/);
    assert.match(String(trimBudget?.description), /activity_since_count/);
  });

  // User story (FR-38, issue #830, Sprint 14 D-5):
  // As the operating LLM agent on a scheduled run,
  // I want since= on the category and position target reads,
  // so that every read of the family is a delta read, not a full re-read.
  it("forwards since= on the target reads", async () => {
    const since = "2026-06-01T00:00:00Z";

    await assertSent([
      [
        "the category targets since a run",
        "portfolixir.targets.list",
        { portfolio_id: 3, since },
        "GET /api/v1/portfolios/3/targets?since=2026-06-01T00%3A00%3A00Z"
      ],
      [
        "the position targets since a run",
        "portfolixir.targets.list_positions",
        { portfolio_id: 3, since },
        "GET /api/v1/portfolios/3/position_targets?since=2026-06-01T00%3A00%3A00Z"
      ]
    ]);
  });

  // User story (Sprint 24 J2, I16; decision D-4):
  // As the agent reading the audit journal,
  // I want journal.list to take since= as the family's paged delta,
  // so that a walk from any date reaches every entry once, past the newest
  // 1000 a plain read stops at.
  it("forwards since= on journal.list", async () => {
    await assertSent([
      [
        "the deletes after a cursor",
        "portfolixir.journal.list",
        { since: "2026-10-28T09:15:02.250000Z~48", operation: "delete" },
        "GET /api/v1/journal?operation=delete&since=2026-10-28T09%3A15%3A02.250000Z%7E48"
      ]
    ]);
  });

  // User story (#406):
  // As the operating LLM agent,
  // I want the valuation tools to teach me the honest unvalued
  // states (no_price vs missing_fx with the native price kept visible),
  // so that I can tell an import gap from a missing exchange rate instead of
  // reporting "no price at all" for a priced position.
  it("documents the unvalued_reason fields on both valuations", () => {
    const valuation = listTools().find((tool) => tool.name === "portfolixir.portfolios.valuation");
    assert.match(valuation?.description ?? "", /unvalued_reason/);

    const viewValuation = listTools().find((tool) => tool.name === "portfolixir.views.valuation");
    assert.match(viewValuation?.description ?? "", /unvalued_reason/);
  });

  it("issues a GET to /income for portfolixir.portfolios.income", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        base_currency: "EUR",
        annual: [{ year: 2025, dividends_total: "200", interest_total: "15", total: "215" }],
        positions: [{ security_id: 9, gross: "200", tax: "30", net: "170" }],
        transactions: []
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.income", { portfolio_id: 3 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/income");
    assert.equal(requests[0].token, "Bearer api-token");
    assert.match(result.content[0].text, /170/);
  });

  // User story (security review 2026-10-12, K07):
  // As the agent reading the income report,
  // I want its description to say how a payment with no rate path to the
  // base currency is treated,
  // so that I never read a total as converted when part of it could not be.
  //
  // Acceptance criteria:
  // - The description says such a payment is excluded from every total and
  //   named in excluded, and names computation_basis.
  it("states that the income report excludes and names a payment with no rate", () => {
    const description =
      listTools().find((tool) => tool.name === "portfolixir.portfolios.income")?.description ?? "";
    assert.match(description, /on or before/);
    assert.match(description, /excluded from every total/);
    assert.match(description, /excluded \(count, currencies/);
    assert.match(description, /computation_basis/);
    // #1274, #1293: a position row per payment currency, native and
    // converted; a year of excluded payments keeps its row and its count.
    assert.match(description, /a row per security and payment currency/);
    assert.match(description, /excluded_count/);
  });

  // User story (Sprint 25 X1, #894; plan D-4):
  // As the operating LLM agent about to run a cascading delete,
  // I want each of the three cascading delete tools to take dry_run and say
  // what it answers,
  // so that I can tell the operator what goes before anything goes.
  //
  // Acceptance criteria:
  // - The classification, category and view delete tools' schemas carry an
  //   optional boolean dry_run, and their descriptions name it, that it
  //   deletes nothing, that it answers would_remove per kind with the count
  //   and the ids, or the refusal the delete would answer.
  // - dry_run true is sent as dry_run=true on the DELETE; without it the
  //   DELETE is sent as before; a dry_run that is not a boolean is refused
  //   before any request.
  const dryRunDeletes: Array<[string, Record<string, unknown>, string]> = [
    ["portfolixir.classifications.delete", { id: 4 }, "/api/v1/classifications/4"],
    [
      "portfolixir.classifications.categories.delete",
      { classification_id: 3, id: 5 },
      "/api/v1/classifications/3/categories/5"
    ],
    ["portfolixir.views.delete", { id: 2 }, "/api/v1/views/2"]
  ];

  it("names dry_run on the three cascading delete tools", () => {
    for (const [name] of dryRunDeletes) {
      const tool = listTools().find((entry) => entry.name === name);
      const description = tool?.description ?? "";

      assert.deepEqual(tool?.inputSchema.properties?.dry_run, { type: "boolean" }, name);
      assert.ok(!tool?.inputSchema.required?.includes("dry_run"), name);
      assert.match(description, /dry_run true deletes nothing/, name);
      assert.match(description, /would_remove/, name);
      assert.match(description, /count and ids/, name);
      assert.match(description, /refusal/, name);
    }
  });

  it("sends dry_run=true on the three cascading deletes", async () => {
    for (const [name, args, path] of dryRunDeletes) {
      const { client, requests } = createRecordingClient({ data: { dry_run: true, would_remove: {} } });

      await callTool(client, name, { ...args, dry_run: true });
      await callTool(client, name, args);

      assert.equal(requests[0].method, "DELETE", name);
      assert.equal(requests[0].path, `${path}?dry_run=true`, name);
      assert.equal(requests[1].method, "DELETE", name);
      assert.equal(requests[1].path, path, name);

      await assert.rejects(callTool(client, name, { ...args, dry_run: "yes" }), name);
      assert.equal(requests.length, 2, name);
    }
  });

  // User story (Sprint 25 closing act, X1, #894):
  // As the operating LLM agent asking a cascading delete what it would remove,
  // I want a misspelled dry_run refused before any request,
  // so that a typo in the question never runs the real delete.
  //
  // Acceptance criteria:
  // - dryRun, dry-run and dryrun (each true) are refused by the three delete
  //   tools, naming the key, and no request is sent.
  it("refuses a misspelled dry_run on the three cascading deletes before any request", async () => {
    for (const [name, args] of dryRunDeletes) {
      const { client, requests } = createRecordingClient({ data: { deleted: true } });

      for (const key of ["dryRun", "dry-run", "dryrun"]) {
        await assert.rejects(callTool(client, name, { ...args, [key]: true }), new RegExp(key), `${name} ${key}`);
      }

      assert.equal(requests.length, 0, name);
    }
  });

  // E25 S6, F45 and T-10: view-definition writes are journaled with the sets
  // before and after, and a bucket delete rewrites every owner through its
  // journaled writer, an emptied override staying explicit-empty.
  it("states the journaled view writes and the bucket delete's explicit-empty rule", () => {
    const description = (name: string) =>
      listTools().find((tool) => tool.name === name)?.description ?? "";

    for (const name of ["portfolixir.views.update", "portfolixir.views.set_buckets"]) {
      assert.match(description(name), /journaled/i);
      assert.match(description(name), /before and after/);
    }

    assert.match(description("portfolixir.views.delete"), /journaled/);

    const bucketDelete = description("portfolixir.buckets.delete");
    assert.match(bucketDelete, /journaled/);
    assert.match(bucketDelete, /explicit-empty/);
    assert.match(bucketDelete, /does not inherit/);
  });

  // E25 S6, F20: a tax statement's source is the system's to state.
  it("offers no source on the tax statement write tools", () => {
    for (const name of ["portfolixir.tax_snapshots.create", "portfolixir.tax_snapshots.update"]) {
      const tool = listTools().find((candidate) => candidate.name === name);
      assert.equal(tool?.inputSchema.properties.source, undefined, name);
    }
  });

  // #919 (#831's lesson: agents read descriptions, not docs): the two position
  // override writers hold the depot, then the security, and say that either
  // one deleted meanwhile answers 404.
  it("states that a vanished depot or security answers 404 on the override writers", () => {
    const tools = listTools();
    const describe = (name: string) => tools.find((tool) => tool.name === name)?.description ?? "";

    for (const name of [
      "portfolixir.securities_accounts.set_position_buckets",
      "portfolixir.securities_accounts.clear_position_buckets",
    ]) {
      assert.match(describe(name), /a depot or security deleted meanwhile answers 404/);
    }
  });

  it("routes target weight tools to the portfolio targets endpoints", async () => {
    const { client, requests } = createRecordingClient({ data: { targets: [] } });

    await callTool(client, "portfolixir.targets.list", { portfolio_id: 3, classification_id: 5 });
    await callTool(client, "portfolixir.targets.set", {
      portfolio_id: 3,
      classification_id: 5,
      targets: [{ category_id: 9, target_weight: "0.25" }]
    });
    await callTool(client, "portfolixir.targets.delete", { portfolio_id: 3, category_id: 9 });

    assert.deepEqual(requests[0], {
      method: "GET",
      path: "/api/v1/portfolios/3/targets?classification_id=5",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[1], {
      method: "PUT",
      path: "/api/v1/portfolios/3/targets",
      body: { classification_id: 5, targets: [{ category_id: 9, target_weight: "0.25" }] },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[2], {
      method: "DELETE",
      path: "/api/v1/portfolios/3/targets/9",
      body: undefined,
      token: "Bearer api-token"
    });
  });

  it("forwards the view scope through the target weight tools (ADR-0020)", async () => {
    const { client, requests } = createRecordingClient({ data: { targets: [] } });

    await callTool(client, "portfolixir.targets.list", {
      portfolio_id: 3,
      classification_id: 5,
      view: 7
    });
    await callTool(client, "portfolixir.targets.set", {
      portfolio_id: 3,
      classification_id: 5,
      view: 7,
      targets: [{ category_id: 9, target_weight: "0.25" }]
    });
    await callTool(client, "portfolixir.targets.delete", {
      portfolio_id: 3,
      category_id: 9,
      view: 7
    });

    // GET/DELETE carry the view as a query param; PUT carries it in the body.
    assert.equal(requests[0].path, "/api/v1/portfolios/3/targets?classification_id=5&view=7");
    assert.deepEqual(requests[1].body, {
      classification_id: 5,
      view: 7,
      targets: [{ category_id: 9, target_weight: "0.25" }]
    });
    assert.equal(requests[2].path, "/api/v1/portfolios/3/targets/9?view=7");
  });

  // User story (#1133, answered by the Sprint 20 decision pass):
  // As the operator's agent restructuring a plan (ADR-0027),
  // I want the target writes to take the plan version they write,
  // so that I can edit a draft between portfolixir.plans.duplicate and
  // portfolixir.plans.activate.
  //
  // Acceptance criteria:
  // - portfolixir.targets.set carries plan_id in the PUT body; the two
  //   deletes carry it as a query parameter; without it nothing changes.
  // - plan_id is a positive integer in all three schemas; anything else is
  //   refused before a request is sent.
  // - targets.set's description says what plan_id writes and that an
  //   archived plan is refused; the deletes point to it.
  it("forwards plan_id through the target writes (#1133)", async () => {
    const { client, requests } = createRecordingClient({ data: { targets: [], deleted: 0 } });

    await callTool(client, "portfolixir.targets.set", {
      portfolio_id: 3,
      classification_id: 5,
      plan_id: 21,
      targets: [{ category_id: 9, security_id: 12, target_weight: "0.25" }]
    });
    await callTool(client, "portfolixir.targets.delete", { portfolio_id: 3, category_id: 9, plan_id: 21 });
    await callTool(client, "portfolixir.targets.delete_position", {
      portfolio_id: 3,
      category_id: 9,
      security_id: 12,
      plan_id: 21
    });

    assert.deepEqual(requests[0].body, {
      classification_id: 5,
      plan_id: 21,
      targets: [{ category_id: 9, security_id: 12, target_weight: "0.25" }]
    });
    assert.equal(requests[1].path, "/api/v1/portfolios/3/targets/9?plan_id=21");
    assert.equal(requests[2].path, "/api/v1/portfolios/3/position_targets/9/12?plan_id=21");

    for (const [name, args] of [
      ["portfolixir.targets.set", { portfolio_id: 3, classification_id: 5, targets: [{ category_id: 9, target_weight: "0.1" }] }],
      ["portfolixir.targets.delete", { portfolio_id: 3, category_id: 9 }],
      ["portfolixir.targets.delete_position", { portfolio_id: 3, category_id: 9, security_id: 12 }]
    ] as const) {
      await assert.rejects(callTool(client, name, { ...args, plan_id: "21" }));
      await assert.rejects(callTool(client, name, { ...args, plan_id: 0 }));

      const schema = listTools().find((tool) => tool.name === name)!.inputSchema as any;
      assert.deepEqual(schema.properties.plan_id, { type: "integer", minimum: 1 }, name);
    }

    assert.equal(requests.length, 3, "a refused plan_id sends nothing");

    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";
    assert.match(describe("portfolixir.targets.set"), /plan_id writes that plan version/);
    assert.match(describe("portfolixir.targets.set"), /archived/);
    // Sprint 37 L3 (#1532, R-028): a built-in tree has no plan editor on
    // any screen, so the tool that writes its plan says so.
    assert.match(
      describe("portfolixir.targets.set"),
      /A built-in tree \(asset class, currency\) takes its plan here; no screen edits one\./
    );
    assert.match(describe("portfolixir.targets.delete"), /plan_id/);
    assert.match(describe("portfolixir.targets.delete_position"), /plan_id/);
  });

  // User story (#1185, Sprint 21 β2):
  // As the operator's agent editing a draft plan (ADR-0027),
  // I want portfolixir.targets.list and portfolixir.targets.list_positions to
  // take the plan_id the writes take,
  // so that I can read the draft's targets back before I activate it.
  //
  // Acceptance criteria:
  // - Both reads carry plan_id as a query parameter; without it nothing
  //   changes.
  // - plan_id is a positive integer in both schemas, as on the writes;
  //   anything else is refused before a request is sent.
  // - Both descriptions say what plan_id reads; targets.list names the
  //   refusals inline (422 on plan_id when archived or of another portfolio,
  //   classification or view), since the read profile does not list
  //   targets.set, and list_positions points to targets.list; list_positions
  //   says its drift basis names a draft, and that a short plan's position
  //   targets are renormalised (ADR-0040), as its drift_basis says.
  it("forwards plan_id through the target reads (#1185)", async () => {
    const { client, requests } = createRecordingClient({ data: { targets: [], position_targets: [] } });

    await callTool(client, "portfolixir.targets.list", { portfolio_id: 3, plan_id: 21 });
    await callTool(client, "portfolixir.targets.list_positions", {
      portfolio_id: 3,
      classification_id: 5,
      plan_id: 21,
      min_drift: "0.02"
    });
    await callTool(client, "portfolixir.targets.list", { portfolio_id: 3 });

    assert.equal(requests[0].path, "/api/v1/portfolios/3/targets?plan_id=21");
    assert.equal(
      requests[1].path,
      "/api/v1/portfolios/3/position_targets?classification_id=5&min_drift=0.02&plan_id=21"
    );
    assert.equal(requests[2].path, "/api/v1/portfolios/3/targets");

    for (const name of ["portfolixir.targets.list", "portfolixir.targets.list_positions"]) {
      await assert.rejects(callTool(client, name, { portfolio_id: 3, plan_id: "21" }));
      await assert.rejects(callTool(client, name, { portfolio_id: 3, plan_id: 0 }));

      const schema = listTools().find((tool) => tool.name === name)!.inputSchema as any;
      assert.deepEqual(schema.properties.plan_id, { type: "integer", minimum: 1 }, name);
    }

    assert.equal(requests.length, 3, "a refused plan_id sends nothing");

    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";
    assert.match(describe("portfolixir.targets.list"), /plan_id reads that plan version/);
    assert.doesNotMatch(describe("portfolixir.targets.list"), /portfolixir\.targets\.set/);
    assert.match(
      describe("portfolixir.targets.list"),
      /422 on plan_id when archived or of another portfolio, classification or view/
    );
    assert.match(describe("portfolixir.targets.list_positions"), /plan_id: as on portfolixir\.targets\.list/);
    assert.match(describe("portfolixir.targets.list_positions"), /drift_basis names a draft/);
    assert.match(
      describe("portfolixir.targets.list_positions"),
      /minus its position target, renormalised for a short plan \(ADR-0040\)/
    );
  });

  // User story (#1143, #945's API half):
  // As the operator's agent writing a batch of targets over MCP,
  // I want the refused row the API names to reach me,
  // so that I can tell which row of the batch to correct.
  //
  // Acceptance criteria:
  // - A 422 from PUT /targets or PUT /cash_target that carries errors.row
  //   surfaces with the row's ids, or "cash", in the tool's failure.
  it("passes a refused target's errors.row through to the agent (#1143)", async () => {
    const answering = (errors: unknown) =>
      createApiClient({
        baseUrl: "http://portfolixir.test",
        token: "api-token",
        fetch: async () =>
          new Response(JSON.stringify({ errors }), {
            status: 422,
            headers: { "content-type": "application/json" }
          })
      });

    await assert.rejects(
      callTool(
        answering({ target_weight: ["must be less than or equal to 1"], row: { category_id: 9, security_id: 12 } }),
        "portfolixir.targets.set",
        { portfolio_id: 3, classification_id: 5, targets: [{ category_id: 9, security_id: 12, target_weight: "1.5" }] }
      ),
      /"row":\{"category_id":9,"security_id":12\}/
    );

    await assert.rejects(
      callTool(
        answering({ cash_target_weight: ["must be less than or equal to 1"], row: "cash" }),
        "portfolixir.portfolios.set_cash_target",
        { portfolio_id: 3, cash_target_weight: "1.5" }
      ),
      /"row":"cash"/
    );
  });

  it("routes position target tools and forwards a position security_id (ADR-0030, #481)", async () => {
    const { client, requests } = createRecordingClient({
      data: { position_targets: [], effective_targets: [] }
    });

    await callTool(client, "portfolixir.targets.set", {
      portfolio_id: 3,
      classification_id: 5,
      targets: [{ category_id: 9, security_id: 12, target_weight: "0.25" }]
    });
    await callTool(client, "portfolixir.targets.list_positions", {
      portfolio_id: 3,
      classification_id: 5
    });
    await callTool(client, "portfolixir.targets.delete_position", {
      portfolio_id: 3,
      category_id: 9,
      security_id: 12
    });

    // A position target flows through the same set endpoint, carrying security_id.
    assert.deepEqual(requests[0], {
      method: "PUT",
      path: "/api/v1/portfolios/3/targets",
      body: {
        classification_id: 5,
        targets: [{ category_id: 9, security_id: 12, target_weight: "0.25" }]
      },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[1], {
      method: "GET",
      path: "/api/v1/portfolios/3/position_targets?classification_id=5",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[2], {
      method: "DELETE",
      path: "/api/v1/portfolios/3/position_targets/9/12",
      body: undefined,
      token: "Bearer api-token"
    });
  });

  // User story:
  // As the operating LLM agent steering a cash quote per view (ADR-0020),
  // I want to read, set and clear a cash target, and a set that names no
  // weight refused, so that a forgotten argument never clears the target.
  it("routes cash_target read/write to the /cash_target endpoint with a view scope", async () => {
    const { client, requests } = createRecordingClient({
      data: { cash_target_weight: "0.05" }
    });

    await callTool(client, "portfolixir.portfolios.cash_target", { portfolio_id: 3 });
    await callTool(client, "portfolixir.portfolios.cash_target", { portfolio_id: 3, view: 7 });
    await callTool(client, "portfolixir.portfolios.set_cash_target", {
      portfolio_id: 3,
      cash_target_weight: "0.05"
    });
    await callTool(client, "portfolixir.portfolios.set_cash_target", {
      portfolio_id: 3,
      view: 7,
      cash_target_weight: "0.2"
    });
    // Null clears the cash target; a call that names no weight is refused.
    await callTool(client, "portfolixir.portfolios.set_cash_target", {
      portfolio_id: 3,
      cash_target_weight: null
    });
    await assert.rejects(
      callTool(client, "portfolixir.portfolios.set_cash_target", { portfolio_id: 3 }),
      /cash_target_weight/
    );

    assert.deepEqual(requests[0], {
      method: "GET",
      path: "/api/v1/portfolios/3/cash_target",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.equal(requests[1].path, "/api/v1/portfolios/3/cash_target?view=7");

    assert.deepEqual(requests[2], {
      method: "PUT",
      path: "/api/v1/portfolios/3/cash_target",
      body: { cash_target_weight: "0.05" },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[3].body, { view: 7, cash_target_weight: "0.2" });
    assert.deepEqual(requests[4].body, { cash_target_weight: null });
    assert.equal(requests.length, 5);
  });

  it("issues a GET to /allocation for portfolixir.portfolios.allocation", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        classification_id: 5,
        categories: [
          // drift_weight = actual - target (positive = overweight, ADR-0023).
          { category_id: 9, actual_weight: "0.4", target_weight: "0.25", drift_weight: "0.15" }
        ]
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.allocation", {
      portfolio_id: 3,
      classification_id: 5
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/allocation?classification_id=5");
    assert.match(result.content[0].text, /0\.15/);
  });

  it("issues a GET to /risk for portfolixir.portfolios.risk", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        steerable_basis: "1000",
        top_holdings: [{ security_id: 9, weight: "60", severity: "hard" }],
        hhi: { value: "4382", band: "concentrated" },
        asset_class_violations: []
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.risk", { portfolio_id: 3 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/risk");
    assert.equal(requests[0].token, "Bearer api-token");
    assert.match(result.content[0].text, /concentrated/);
    assert.match(result.content[0].text, /hard/);
  });

  it("encodes risk overrides (top_n, caps, bands) as bracketed query params", async () => {
    const { client, requests } = createRecordingClient({ data: { top_holdings: [] } });

    await callTool(client, "portfolixir.portfolios.risk", {
      portfolio_id: 3,
      top_n: 5,
      asset_class_caps: { equity: "50", etf: "30" },
      hhi_bands: { low: "1500", high: "5000" },
      etf_thresholds: { warn: "25" }
    });

    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/risk?top_n=5&asset_class_caps%5Bequity%5D=50" +
        "&asset_class_caps%5Betf%5D=30&hhi_bands%5Blow%5D=1500&hhi_bands%5Bhigh%5D=5000" +
        "&etf_thresholds%5Bwarn%5D=25"
    );
  });

  it("issues a GET to /performance for portfolixir.portfolios.performance", async () => {
    const { client, requests } = createRecordingClient({
      data: { portfolio_id: 3, period: "ytd", ttwror: "0.0825", irr: "0.0791" }
    });

    const result = await callTool(client, "portfolixir.portfolios.performance", {
      portfolio_id: 3,
      period: "ytd",
      series: true
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/performance?period=ytd&series=true");
    assert.match(result.content[0].text, /0\.0825/);
    // The money-weighted IRR is surfaced alongside TTWROR, unchanged.
    assert.match(result.content[0].text, /0\.0791/);
    assert.equal((result.structuredContent as any).data.irr, "0.0791");
  });

  // ADR-0046 (#572): the benchmark twins forward the selector and the period
  // parameters to the two benchmark reads; a malformed selector never leaves
  // the companion.
  it("issues a GET to /performance/benchmark for the two benchmark tools", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        period: "ytd",
        savings_plan: { end_value_delta: "200", benchmark_end_value: "1500" }
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.benchmark", {
      portfolio_id: 3,
      benchmark: "rate:0.02",
      period: "ytd",
      series: true,
      view: 5
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/performance/benchmark?benchmark=rate%3A0.02&period=ytd&series=true&view=5"
    );
    assert.equal((result.structuredContent as any).data.savings_plan.end_value_delta, "200");

    await callTool(client, "portfolixir.views.benchmark", {
      id: 2,
      benchmark: "security:7",
      year: 2025
    });

    assert.equal(requests[1].method, "GET");
    assert.equal(requests[1].path, "/api/v1/views/2/performance/benchmark?benchmark=security%3A7&year=2025");

    await assert.rejects(
      callTool(client, "portfolixir.portfolios.benchmark", { portfolio_id: 3, benchmark: "index:7" })
    );
    assert.equal(requests.length, 2);
  });

  it("issues a GET to /journal with filters for portfolixir.journal.list", async () => {
    const { client, requests } = createRecordingClient({
      data: [
        { id: 1, resource_type: "security", operation: "create", actor_type: "owner_ui" }
      ],
      meta: { as_of: "2026-06-14T00:00:00Z", order: "inserted_at:desc,id:desc", count: 1 }
    });

    const result = await callTool(client, "portfolixir.journal.list", {
      resource_type: "security",
      operation: "create",
      limit: 50
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(
      requests[0].path,
      "/api/v1/journal?resource_type=security&operation=create&limit=50"
    );
    assert.equal((result.structuredContent as any).data[0].resource_type, "security");
  });

  // User story (ADR-0050 §12, L5a, #328):
  // As the agent auditing what happened to a household's accounts,
  // I want the merge records as a read-only tool,
  // so that I can explain a missing account or a former name.
  //
  // Acceptance criteria:
  // - portfolixir.merges.list routes to GET /api/v1/merges with limit.
  // - It is read-only, and its description says what each record carries,
  //   that the manifest is summarized as counts — the removed bookings also
  //   per reason (deleted_by_reason) —, that there is no unmerge, and where
  //   the operator reads the same list (Sprint 17 V1: Accounts & depots).
  it("routes portfolixir.merges.list to GET /api/v1/merges and says what it answers", async () => {
    const { client, requests } = createRecordingClient({ data: [], meta: { count: 0 } });

    await callTool(client, "portfolixir.merges.list", {});
    await callTool(client, "portfolixir.merges.list", { limit: 5 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/merges");
    assert.equal(requests[1].path, "/api/v1/merges?limit=5");
    await assert.rejects(callTool(client, "portfolixir.merges.list", { limit: 0 }), /limit/);

    const tool = listTools().find((entry) => entry.name === "portfolixir.merges.list");
    assert.equal(tool?.annotations.readOnlyHint, true);
    assert.match(tool?.description ?? "", /newest first/);
    assert.match(tool?.description ?? "", /manifest_summary/);
    // Sprint 17 V1: the removed bookings per reason, beside the total.
    assert.match(tool?.description ?? "", /deleted_by_reason/);
    assert.match(tool?.description ?? "", /internal_transfer, collapsed_duplicate, folded_anchor, collapsed_split/);
    assert.match(tool?.description ?? "", /merged_into/);
    // It names where a merged-away id answers so (L3–L5 review, SF-1).
    assert.match(tool?.description ?? "", /every route under a security/);
    assert.doesNotMatch(tool?.description ?? "", /elsewhere/);
    assert.match(tool?.description ?? "", /no unmerge/);
    assert.match(tool?.description ?? "", /Merges section at the end of Accounts & depots/);
    assert.doesNotMatch(tool?.description ?? "", /lands no later than/);
  });

  it("forwards the view scope param on the analytics tools", async () => {
    const { client, requests } = createRecordingClient({ data: { portfolio_id: 3 } });

    await callTool(client, "portfolixir.portfolios.valuation", { portfolio_id: 3, view: 5 });
    await callTool(client, "portfolixir.portfolios.allocation", {
      portfolio_id: 3,
      classification_id: 7,
      view: 5
    });
    await callTool(client, "portfolixir.portfolios.performance", {
      portfolio_id: 3,
      period: "ytd",
      view: 5
    });
    await callTool(client, "portfolixir.portfolios.risk", { portfolio_id: 3, view: 5, top_n: 4 });

    assert.equal(requests[0].path, "/api/v1/portfolios/3/valuation?view=5");
    assert.equal(requests[1].path, "/api/v1/portfolios/3/allocation?classification_id=7&view=5");
    assert.equal(requests[2].path, "/api/v1/portfolios/3/performance?period=ytd&view=5");
    assert.equal(requests[3].path, "/api/v1/portfolios/3/risk?view=5&top_n=4");
  });

  it("routes bucket CRUD tools to the /buckets endpoints", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1, name: "Retirement" } });

    await callTool(client, "portfolixir.buckets.list", {});
    await callTool(client, "portfolixir.buckets.get", { id: 1 });
    await callTool(client, "portfolixir.buckets.create", { bucket: { name: "Retirement" } });
    await callTool(client, "portfolixir.buckets.update", { id: 1, bucket: { color: "#0f766e" } });
    await callTool(client, "portfolixir.buckets.delete", { id: 1 });

    assert.deepEqual(requests[0], {
      method: "GET",
      path: "/api/v1/buckets",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.equal(requests[1].path, "/api/v1/buckets/1");
    assert.deepEqual(requests[2], {
      method: "POST",
      path: "/api/v1/buckets",
      body: { bucket: { name: "Retirement" } },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[3], {
      method: "PATCH",
      path: "/api/v1/buckets/1",
      body: { bucket: { color: "#0f766e" } },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[4], {
      method: "DELETE",
      path: "/api/v1/buckets/1",
      body: undefined,
      token: "Bearer api-token"
    });
  });

  // User story (ADR-0024, epic story 2): as an MCP client I want the bucket
  // dimension on create, so that the LLM can distinguish the exclusive scope
  // dimension from free overlapping tags.
  it("passes the bucket dimension through on create and rejects unknown values", async () => {
    const { client, requests } = createRecordingClient({
      data: { id: 1, name: "Main", dimension: "scope" }
    });

    await callTool(client, "portfolixir.buckets.create", {
      bucket: { name: "Main", dimension: "scope" }
    });

    assert.deepEqual(requests[0].body, { bucket: { name: "Main", dimension: "scope" } });

    // The zod validator (enforced by the MCP server layer) pins the closed
    // dimension taxonomy.
    const create = listTools().find((tool) => tool.name === "portfolixir.buckets.create");
    assert.ok(create?.zodSchema.safeParse({ bucket: { name: "Main", dimension: "scope" } }).success);
    assert.ok(!create?.zodSchema.safeParse({ bucket: { name: "Bad", dimension: "layer" } }).success);
  });

  it("routes view CRUD and set_buckets to the /views endpoints", async () => {
    await assertSent([
      ["the views", "portfolixir.views.list", {}, "GET /api/v1/views"],
      ["a view", "portfolixir.views.get", { id: 2 }, "GET /api/v1/views/2"],
      [
        "a new view",
        "portfolixir.views.create",
        { view: { name: "Liquid" } },
        "POST /api/v1/views",
        { view: { name: "Liquid" } }
      ],
      [
        "a view's rule",
        "portfolixir.views.update",
        { id: 2, view: { include_all: false } },
        "PATCH /api/v1/views/2",
        { view: { include_all: false } }
      ],
      [
        "a view's buckets",
        "portfolixir.views.set_buckets",
        { id: 2, include: [3, 4], exclude: [9] },
        "PUT /api/v1/views/2/buckets",
        { include: [3, 4], exclude: [9] }
      ],
      ["a view removed", "portfolixir.views.delete", { id: 2 }, "DELETE /api/v1/views/2"]
    ]);
  });

  // User story: as an MCP client I want one tool for a view's cross-portfolio
  // total wealth, so that the LLM never has to sum portfolio valuations itself.
  it("issues a GET to /views/:id/valuation for portfolixir.views.valuation", async () => {
    const { client, requests } = createRecordingClient({
      data: { view_id: 2, total_with_cash: "750", overlap: { overlapping: false } }
    });

    const result = await callTool(client, "portfolixir.views.valuation", { id: 2 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/views/2/valuation");
    assert.equal((result.structuredContent as any).data.total_with_cash, "750");
  });

  // User story (#1007; Sprint 18 plan D-5):
  // As the agent meeting a fresh instance, which has no view,
  // I want the total across every portfolio from the view valuation tool
  // with no id,
  // so that my first figure costs one read, not a catch-all view created
  // first or a sum of portfolios.
  //
  // Acceptance criteria:
  // - Without id the tool reads GET /api/v1/valuation, include_positions
  //   passed on as on the view read; with an id it is unchanged.
  // - The schema requires nothing, and the description says what an omitted
  //   id reads.
  // - It claims the dashboard's figure only under the conditions that make
  //   it true (PR β review): the dashboard values its card in the first
  //   portfolio's base currency and follows the default view.
  it("reads the total across every portfolio when views.valuation has no id", async () => {
    const { client, requests } = createRecordingClient({ data: { view_id: null } });

    await callTool(client, "portfolixir.views.valuation", {});
    await callTool(client, "portfolixir.views.valuation", { include_positions: false });
    await callTool(client, "portfolixir.views.valuation", { id: 2 });

    assert.deepEqual(
      requests.map((request) => request.path),
      ["/api/v1/valuation", "/api/v1/valuation?include_positions=false", "/api/v1/views/2/valuation"]
    );

    const tool = listTools().find((candidate) => candidate.name === "portfolixir.views.valuation");
    assert.equal(tool?.inputSchema.required, undefined);
    assert.equal(tool?.inputSchema.properties.id.type, "integer");
    assert.match(tool?.description ?? "", /Omit id for the total of every account/);
    assert.match(
      tool?.description ?? "",
      /the dashboard's total if the first portfolio is in EUR and no default view is set/
    );
    assert.doesNotMatch(tool?.description ?? "", /Gesamt/);
  });

  // User story (#1056; Sprint 19 plan D-7):
  // As the agent asked how everything did, with no view picked,
  // I want the view performance, benchmark and contribution tools to read
  // every account when I give them no id,
  // so that the operator's Everything scope costs one read, not a catch-all
  // view created first or a sum of portfolios.
  //
  // Acceptance criteria:
  // - Without id each tool reads its view-less route (GET /api/v1/performance,
  //   /performance/benchmark, /performance/contribution) with the same query
  //   parameters; with an id each is unchanged.
  // - id is optional in each schema; the benchmark tool still requires
  //   benchmark, and a call without it never leaves the companion.
  // - Each description says what an omitted id reads: every account, in EUR.
  it("reads every account when the view performance family has no id", async () => {
    const { client, requests } = createRecordingClient({ data: { view_id: null } });

    await callTool(client, "portfolixir.views.performance", {});
    await callTool(client, "portfolixir.views.performance", { period: "ytd", series: true });
    await callTool(client, "portfolixir.views.benchmark", { benchmark: "security:7", year: 2025 });
    await callTool(client, "portfolixir.views.contribution", { from: "2025-01-01", to: "2025-06-30" });
    await callTool(client, "portfolixir.views.performance", { id: 3 });
    await callTool(client, "portfolixir.views.benchmark", { id: 3, benchmark: "rate:0" });
    await callTool(client, "portfolixir.views.contribution", { id: 3 });

    assert.deepEqual(
      requests.map((request) => [request.method, request.path]),
      [
        ["GET", "/api/v1/performance"],
        ["GET", "/api/v1/performance?period=ytd&series=true"],
        ["GET", "/api/v1/performance/benchmark?benchmark=security%3A7&year=2025"],
        ["GET", "/api/v1/performance/contribution?from=2025-01-01&to=2025-06-30"],
        ["GET", "/api/v1/views/3/performance"],
        ["GET", "/api/v1/views/3/performance/benchmark?benchmark=rate%3A0"],
        ["GET", "/api/v1/views/3/performance/contribution"]
      ]
    );

    // The refusal names the missing field.
    await assert.rejects(
      callTool(client, "portfolixir.views.benchmark", {}),
      /"path": \[\s*"benchmark"\s*\]/
    );
    assert.equal(requests.length, 7);

    const tools = listTools();
    for (const name of ["portfolixir.views.performance", "portfolixir.views.contribution"]) {
      const tool = tools.find((candidate) => candidate.name === name);
      assert.equal(tool?.inputSchema.required, undefined, name);
      assert.equal(tool?.inputSchema.properties.id.type, "integer", name);
      assert.match(tool?.description ?? "", /with no id, every account in EUR/, name);
    }

    const benchmark = tools.find((candidate) => candidate.name === "portfolixir.views.benchmark");
    assert.deepEqual(benchmark?.inputSchema.required, ["benchmark"]);
    assert.equal(benchmark?.inputSchema.properties.id.type, "integer");
    assert.match(benchmark?.description ?? "", /with no id, every account in EUR/);
  });

  // User story (#577): as an MCP client I want a view's cross-portfolio
  // TTWROR/IRR from one tool, so that the performance figures cover exactly
  // the accounts the view valuation covers.
  it("issues a GET to /views/:id/performance for portfolixir.views.performance", async () => {
    const { client, requests } = createRecordingClient({
      data: { view_id: 2, ttwror: "0.15", irr: "0.12" }
    });

    const result = await callTool(client, "portfolixir.views.performance", {
      id: 2,
      period: "ytd",
      series: true
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/views/2/performance?period=ytd&series=true");
    assert.equal((result.structuredContent as any).data.ttwror, "0.15");
  });

  // User story (#563): as an MCP client I want a previous year or a custom
  // from/to range as the performance period, matching the UI's period picker.
  // User story (FR-41, ADR-0051 §6 and §11):
  // As the operator's agent asking which position made how much of a
  // period's result,
  // I want one read-only tool per scope, twins of each other,
  // so that the answer comes from the API's contribution reads and states
  // its fields and its basis where I read the tool.
  //
  // Acceptance criteria:
  // - portfolixir.portfolios.contribution routes to GET
  //   /portfolios/:portfolio_id/performance/contribution with view, period,
  //   year and from/to; portfolixir.views.contribution to GET
  //   /views/:id/performance/contribution with period, year and from/to.
  // - Both are reads (readOnlyHint), so every profile lists them.
  // - Their schemas take no series and no financial value; the portfolio
  //   tool requires portfolio_id, the view tool id.
  // - The descriptions name the definition, the row fields, the remainder
  //   lines, the totals identity, the empty window, Decimal strings, as_of,
  //   stale and computation_basis.
  // - A period outside the enum never leaves the companion.
  it("issues a GET to /performance/contribution for the two contribution tools", async () => {
    const { client, requests } = createRecordingClient({
      data: { portfolio_id: 3, totals: { result: "371", positions: "366", remainder: "5" } }
    });

    const result = await callTool(client, "portfolixir.portfolios.contribution", {
      portfolio_id: 3,
      period: "ytd",
      view: 5
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/performance/contribution?period=ytd&view=5"
    );
    assert.equal((result.structuredContent as any).data.totals.result, "371");

    await callTool(client, "portfolixir.portfolios.contribution", {
      portfolio_id: 3,
      from: "2025-01-01",
      to: "2025-06-30"
    });
    // The contribution has no series: one passed is refused by name (N-08),
    // and nothing is sent.
    await assert.rejects(
      callTool(client, "portfolixir.views.contribution", { id: 2, year: 2025, series: true }),
      /"series"/
    );
    assert.equal(requests.length, 2);
    await callTool(client, "portfolixir.views.contribution", { id: 2, year: 2025 });

    assert.equal(
      requests[1].path,
      "/api/v1/portfolios/3/performance/contribution?from=2025-01-01&to=2025-06-30"
    );
    assert.equal(requests[2].method, "GET");
    assert.equal(requests[2].path, "/api/v1/views/2/performance/contribution?year=2025");

    await assert.rejects(
      callTool(client, "portfolixir.portfolios.contribution", { portfolio_id: 3, period: "2w" })
    );
    assert.equal(requests.length, 3);

    const tools = listTools();
    const portfolioTool = tools.find((tool) => tool.name === "portfolixir.portfolios.contribution");
    const viewTool = tools.find((tool) => tool.name === "portfolixir.views.contribution");

    assert.deepEqual(portfolioTool?.inputSchema.required, ["portfolio_id"]);
    // #1056: with no id the view tool reads every account.
    assert.equal(viewTool?.inputSchema.required, undefined);
    assert.deepEqual(Object.keys(portfolioTool?.inputSchema.properties ?? {}).sort(), [
      "from",
      "period",
      "portfolio_id",
      "to",
      "view",
      "year"
    ]);
    assert.deepEqual(Object.keys(viewTool?.inputSchema.properties ?? {}).sort(), [
      "from",
      "id",
      "period",
      "to",
      "year"
    ]);

    for (const tool of [portfolioTool, viewTool]) {
      assert.equal(tool?.annotations.readOnlyHint, true, tool?.name);
      assert.equal(tool?.annotations.destructiveHint, false, tool?.name);

      for (const profile of ["read", "book", "full"] as const) {
        assert.ok(
          listTools({ profile }).some((listed) => listed.name === tool?.name),
          `${tool?.name} in ${profile}`
        );
      }
    }

    const portfolioText = portfolioTool?.description ?? "";
    for (const fragment of [
      /end_value - start_value - net_flows \+ income - costs/,
      /currency move included/,
      /held_at_start/,
      /unvalued_days/,
      /no_price\|no_rate/,
      /counts zero/,
      /largest first/,
      /interest, standalone_fees_and_taxes and cash_currency_effect/,
      /totals\.positions \+ totals\.remainder = totals\.result/,
      /start_date null/,
      /Decimal strings/,
      /as_of/,
      /stale/,
      /computation_basis/
    ]) {
      assert.match(portfolioText, fragment);
    }

    const viewText = viewTool?.description ?? "";
    assert.match(viewText, /portfolixir\.portfolios\.contribution shape/);
    assert.match(viewText, /portfolio_id null/);
    assert.match(viewText, /Decimal strings/);
  });

  // --- Sprint 28 S1 begin ---
  // User story (FR-56, Sprint 28 S1):
  // As the operator's agent reading a category the way the chart filters it,
  // I want category_id to take a category's id or "unclassified" at every
  // level, through both bands tools,
  // so that I read the same parts of a category the operator sees.
  //
  // Acceptance criteria:
  // - category_id "unclassified" passes through as the query parameter,
  //   with level category or total; an id with level category too.
  // - Any other string never leaves the companion.
  // - The descriptions name the filter, the direct band and that a call
  //   without level answers category.
  it("passes category_id as a filter at every level, unclassified included", async () => {
    const { client, requests } = createRecordingClient({ data: { bands: [] } });

    await callTool(client, "portfolixir.portfolios.bands", {
      portfolio_id: 3,
      level: "category",
      category_id: "unclassified"
    });

    await callTool(client, "portfolixir.views.bands", { id: 2, level: "category", category_id: 7 });
    await callTool(client, "portfolixir.views.bands", { level: "total", category_id: "unclassified" });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/portfolios/3/performance/bands?level=category&category_id=unclassified",
        "/api/v1/views/2/performance/bands?level=category&category_id=7",
        "/api/v1/performance/bands?level=total&category_id=unclassified"
      ]
    );

    await assert.rejects(callTool(client, "portfolixir.views.bands", { category_id: "none" }));
    await assert.rejects(callTool(client, "portfolixir.views.bands", { category_id: 0 }));
    assert.equal(requests.length, 3);

    const text = listTools().find((tool) => tool.name === "portfolixir.portfolios.bands")?.description ?? "";
    for (const fragment of [/category_id filters every level/, /kind direct/, /unclassified/, /category \(default/]) {
      assert.match(text, fragment);
    }
  });
  // --- Sprint 28 S1 end ---

  // --- Sprint 28 S3 begin ---
  // User story (FR-57, Sprint 28 S3; coverage rule):
  // As the operator's agent comparing how the parts of a view did,
  // I want both bands tools to take scale=ttwror,
  // so that I read each band's own TTWROR line the chart's TTWROR mode draws.
  //
  // Acceptance criteria:
  // - scale "ttwror" and "value" pass through as the query parameter, in
  //   both tools; any other value never leaves the companion.
  // - The schema lists scale as the enum value, ttwror; the descriptions
  //   name the line's returns, its flows, its 0 % start and parent.
  it("passes scale=ttwror through both bands tools", async () => {
    const { client, requests } = createRecordingClient({ data: { bands: [] } });

    await callTool(client, "portfolixir.portfolios.bands", { portfolio_id: 3, scale: "ttwror" });
    await callTool(client, "portfolixir.views.bands", { id: 2, level: "security", scale: "value" });
    await callTool(client, "portfolixir.views.bands", { scale: "ttwror", category_id: 7 });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/portfolios/3/performance/bands?scale=ttwror",
        "/api/v1/views/2/performance/bands?level=security&scale=value",
        "/api/v1/performance/bands?category_id=7&scale=ttwror"
      ]
    );

    await assert.rejects(callTool(client, "portfolixir.views.bands", { scale: "percent" }));
    await assert.rejects(callTool(client, "portfolixir.portfolios.bands", { portfolio_id: 3, scale: "TTWROR" }));
    assert.equal(requests.length, 3);

    for (const name of ["portfolixir.portfolios.bands", "portfolixir.views.bands"]) {
      const tool = listTools().find((candidate) => candidate.name === name);
      const scale = (tool?.inputSchema as { properties: Record<string, { enum?: string[] }> }).properties
        .scale;
      assert.deepEqual(scale?.enum, ["value", "ttwror"], name);
    }

    const text = listTools().find((tool) => tool.name === "portfolixir.portfolios.bands")?.description ?? "";
    for (const fragment of [/scale=ttwror/, /returns/, /buys, sells, deliveries/, /0 %/, /parent/]) {
      assert.match(text, fragment);
    }
  });
  // --- Sprint 28 S3 end ---

  // User story (I23, FR-53; coverage rule):
  // As the operator's agent asking what a scope's wealth is made of,
  // I want one read-only tool per scope, twins of each other, that answers
  // the value series split into bands,
  // so that I read the same bands the stacked chart draws, from the API.
  //
  // Acceptance criteria:
  // - portfolixir.portfolios.bands routes to GET
  //   /portfolios/:portfolio_id/performance/bands with view, period, year,
  //   from/to, level, classification_id, category_id and sort;
  //   portfolixir.views.bands to GET /views/:id/performance/bands, or with
  //   no id to GET /performance/bands, without view.
  // - Both are reads (readOnlyHint), so every profile lists them.
  // - level and sort are enums; a value outside them never leaves the
  //   companion.
  // - The descriptions name the levels, the band fields, the merge into
  //   other, the change, Decimal strings and computation_basis.
  // - portfolixir.views.bands passes base_currency (three capital letters,
  //   the closing act's money lens, M1), so the agent reads the figures the
  //   screen draws in its base currency; a malformed code never leaves the
  //   companion.
  it("issues a GET to /performance/bands for the two bands tools", async () => {
    const { client, requests } = createRecordingClient({
      data: { portfolio_id: 3, level: "category", bands: [] }
    });

    const result = await callTool(client, "portfolixir.portfolios.bands", {
      portfolio_id: 3,
      period: "ytd",
      view: 5,
      level: "security",
      category_id: 7,
      sort: "change"
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/performance/bands?period=ytd&view=5&level=security&category_id=7&sort=change"
    );
    assert.equal((result.structuredContent as any).data.level, "category");

    await callTool(client, "portfolixir.views.bands", { id: 2, year: 2025, classification_id: 4 });
    await callTool(client, "portfolixir.views.bands", { from: "2025-01-01", to: "2025-06-30" });

    assert.equal(requests[1].path, "/api/v1/views/2/performance/bands?year=2025&classification_id=4");
    assert.equal(requests[2].path, "/api/v1/performance/bands?from=2025-01-01&to=2025-06-30");

    await callTool(client, "portfolixir.views.bands", { period: "1y", base_currency: "USD" });
    assert.equal(requests[3].path, "/api/v1/performance/bands?period=1y&base_currency=USD");

    await assert.rejects(callTool(client, "portfolixir.portfolios.bands", { portfolio_id: 3, level: "sector" }));
    await assert.rejects(callTool(client, "portfolixir.views.bands", { sort: "name" }));
    await assert.rejects(callTool(client, "portfolixir.views.bands", { base_currency: "usd" }));
    assert.equal(requests.length, 4);

    const tools = listTools();
    const portfolioTool = tools.find((tool) => tool.name === "portfolixir.portfolios.bands");
    const viewTool = tools.find((tool) => tool.name === "portfolixir.views.bands");

    assert.deepEqual(portfolioTool?.inputSchema.required, ["portfolio_id"]);
    assert.equal(viewTool?.inputSchema.required, undefined);
    assert.deepEqual(Object.keys(portfolioTool?.inputSchema.properties ?? {}).sort(), [
      "category_id",
      "classification_id",
      "from",
      "level",
      "period",
      "portfolio_id",
      "scale",
      "sort",
      "to",
      "view",
      "year"
    ]);
    assert.deepEqual(Object.keys(viewTool?.inputSchema.properties ?? {}).sort(), [
      "base_currency",
      "category_id",
      "classification_id",
      "from",
      "id",
      "level",
      "period",
      "scale",
      "sort",
      "to",
      "year"
    ]);

    for (const tool of [portfolioTool, viewTool]) {
      assert.equal(tool?.annotations.readOnlyHint, true, tool?.name);
      assert.equal(tool?.annotations.destructiveHint, false, tool?.name);

      for (const profile of ["read", "book", "full"] as const) {
        assert.ok(
          listTools({ profile }).some((listed) => listed.name === tool?.name),
          `${tool?.name} in ${profile}`
        );
      }
    }

    const portfolioText = portfolioTool?.description ?? "";
    for (const fragment of [
      /sum to it exactly on every date/,
      /total/,
      /unclassified/,
      /category_id/,
      /color/,
      /share/,
      /\(end_value - start_value - net_flows\) \/ start_value/,
      /other/,
      /ties by name/,
      /category of today/,
      /counts zero/,
      /Decimal strings/,
      /computation_basis/
    ]) {
      assert.match(portfolioText, fragment);
    }

    const viewText = viewTool?.description ?? "";
    assert.match(viewText, /portfolixir\.portfolios\.bands shape/);
    assert.match(viewText, /portfolio_id null/);
  });

  it("forwards year and from/to period params on the performance tools", async () => {
    const { client, requests } = createRecordingClient({
      data: { portfolio_id: 1, ttwror: "0.1" }
    });

    await callTool(client, "portfolixir.portfolios.performance", {
      portfolio_id: 1,
      year: 2025
    });
    await callTool(client, "portfolixir.portfolios.performance", {
      portfolio_id: 1,
      from: "2025-01-01",
      to: "2025-12-31"
    });
    await callTool(client, "portfolixir.views.performance", {
      id: 2,
      year: 2025
    });

    assert.equal(requests[0].path, "/api/v1/portfolios/1/performance?year=2025");
    assert.equal(
      requests[1].path,
      "/api/v1/portfolios/1/performance?from=2025-01-01&to=2025-12-31"
    );
    assert.equal(requests[2].path, "/api/v1/views/2/performance?year=2025");
  });

  it("defaults omitted view bucket sets to empty arrays", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 2 } });

    await callTool(client, "portfolixir.views.set_buckets", { id: 2 });

    assert.deepEqual(requests[0].body, { include: [], exclude: [] });
  });

  // #1315: set_buckets saves include_all with both sets, as the bucket picker
  // does, so a view created with "all" included narrows in one call; omitted,
  // the flag is not sent and stays as it is.
  it("forwards include_all on views.set_buckets only when given", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 2 } });

    await callTool(client, "portfolixir.views.set_buckets", {
      id: 2,
      include: [3],
      include_all: false
    });

    assert.deepEqual(requests[0].body, { include: [3], exclude: [], include_all: false });

    const description =
      listTools().find((tool) => tool.name === "portfolixir.views.set_buckets")?.description ?? "";
    assert.match(description, /include_all/);
    assert.match(description, /left as it is/);
  });

  it("routes bucket assignment tools to the depot/cash/position endpoints", async () => {
    const { client, requests } = createRecordingClient({ data: { bucket_ids: [3] } });

    await callTool(client, "portfolixir.securities_accounts.set_buckets", {
      id: 1,
      bucket_ids: [3, 4]
    });
    await callTool(client, "portfolixir.cash_accounts.set_buckets", { id: 2, bucket_ids: [5] });
    await callTool(client, "portfolixir.securities_accounts.set_position_buckets", {
      id: 1,
      security_id: 7,
      bucket_ids: [3]
    });
    await callTool(client, "portfolixir.securities_accounts.clear_position_buckets", {
      id: 1,
      security_id: 7
    });

    assert.deepEqual(requests[0], {
      method: "PUT",
      path: "/api/v1/securities_accounts/1/buckets",
      body: { bucket_ids: [3, 4] },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[1], {
      method: "PUT",
      path: "/api/v1/cash_accounts/2/buckets",
      body: { bucket_ids: [5] },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[2], {
      method: "PUT",
      path: "/api/v1/securities_accounts/1/positions/7/buckets",
      body: { bucket_ids: [3] },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[3], {
      method: "DELETE",
      path: "/api/v1/securities_accounts/1/positions/7/buckets",
      body: undefined,
      token: "Bearer api-token"
    });
  });

  // User story: as an MCP client I want to read and set the default view
  // (ADR-0024), so that the Wealth page / dashboard scope is scriptable.
  // No financial decimals are involved in this preference.
  it("routes the default-view preference tools to /settings/default_view", async () => {
    const { client, requests } = createRecordingClient({
      data: { view_id: 2, view: { id: 2, name: "Mine" } }
    });

    const result = await callTool(client, "portfolixir.settings.get_default_view", {});
    await callTool(client, "portfolixir.settings.set_default_view", { view_id: 2 });
    // Omitted view_id clears back to Everything (view_id null).
    await callTool(client, "portfolixir.settings.set_default_view", {});

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/settings/default_view");
    assert.equal((result.structuredContent as any).data.view.name, "Mine");
    assert.deepEqual(requests[1], {
      method: "PUT",
      path: "/api/v1/settings/default_view",
      body: { view_id: 2 },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[2].body, { view_id: null });
  });

  it("records the explicit-empty position override with an empty bucket_ids array", async () => {
    const { client, requests } = createRecordingClient({ data: { override: "explicit_empty" } });

    await callTool(client, "portfolixir.securities_accounts.set_position_buckets", {
      id: 1,
      security_id: 7
    });

    assert.deepEqual(requests[0].body, { bucket_ids: [] });
  });

  // User story:
  // As the operating LLM agent,
  // I want the profile tools to say that a taxpayer liable for church tax
  // needs the rate, so that I send it instead of meeting the API's refusal.
  it("the tax profile tools say that a liable profile needs its church-tax rate", () => {
    const tool = (name: string) => listTools().find((candidate) => candidate.name === name);
    const create = tool("portfolixir.tax_profiles.create");
    const rate = (create?.inputSchema.properties as Record<string, { description?: string }>)
      .church_tax_rate;

    assert.match(create?.description ?? "", /must be above 0 on a liable profile and 0 otherwise/);
    assert.match(rate.description ?? "", /required when liable/);
    assert.match(
      tool("portfolixir.tax_profiles.update")?.description ?? "",
      /A liable profile needs church_tax_rate above 0/
    );
  });

  // User story (2026-07-25, ADR-0031, story 19.5):
  // As the operating LLM agent,
  // I want the recorded tax snapshots and the trim budget over MCP,
  // so that I can size a trim without scraping PDFs.
  it("routes the tax configuration tools to their /tax endpoints", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.tax_parameters.list", { jurisdiction: "DE" });
    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/tax/parameters?jurisdiction=DE");

    await callTool(client, "portfolixir.tax_parameters.upsert", {
      tax_year: 2027,
      capital_gains_tax_rate: "0.25",
      solidarity_surcharge_rate: "0.055",
      saver_allowance_single: "1100.00",
      saver_allowance_joint: "2200.00"
    });
    assert.equal(requests[1].method, "PUT");
    assert.equal(requests[1].path, "/api/v1/tax/parameters");
    assert.equal(requests[1].body.parameters.jurisdiction, "DE");
    assert.equal(requests[1].body.parameters.saver_allowance_single, "1100.00");

    await callTool(client, "portfolixir.tax_profiles.create", {
      holder: "Owner",
      valid_from: "2024-01-01"
    });
    assert.equal(requests[2].method, "POST");
    assert.equal(requests[2].path, "/api/v1/tax/profiles");
    assert.deepEqual(requests[2].body, {
      profile: { holder: "Owner", valid_from: "2024-01-01" }
    });

    await callTool(client, "portfolixir.tax_profiles.update", {
      profile_id: 4,
      church_tax_liable: true,
      church_tax_rate: "0.09"
    });
    assert.equal(requests[3].method, "PATCH");
    assert.equal(requests[3].path, "/api/v1/tax/profiles/4");
    // The path id does not ride along in the body.
    assert.deepEqual(requests[3].body, {
      profile: { church_tax_liable: true, church_tax_rate: "0.09" }
    });

    await callTool(client, "portfolixir.allowance_orders.put", {
      holder: "Owner",
      institution: "Example Bank",
      tax_year: 2025,
      amount_granted: "1000.00"
    });
    assert.equal(requests[4].method, "PUT");
    assert.equal(requests[4].path, "/api/v1/tax/allowance_orders");
    assert.equal(requests[4].body.allowance_order.amount_granted, "1000.00");

    await callTool(client, "portfolixir.allowance_orders.delete", { allowance_order_id: 9 });
    assert.equal(requests[5].method, "DELETE");
    assert.equal(requests[5].path, "/api/v1/tax/allowance_orders/9");
  });

  it("routes the tax snapshot tools and exposes every money field as a string", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.tax_snapshots.list", { holder: "Owner", tax_year: 2025 });
    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/tax/statement_snapshots?holder=Owner&tax_year=2025");

    await callTool(client, "portfolixir.tax_snapshots.create", {
      institution: "Example Bank",
      holder: "Owner",
      tax_year: 2025,
      as_of: "2025-12-31",
      loss_pot_equities: "2500.00"
    });
    assert.equal(requests[1].method, "POST");
    assert.equal(requests[1].path, "/api/v1/tax/statement_snapshots");
    assert.equal(requests[1].body.statement_snapshot.loss_pot_equities, "2500.00");

    await callTool(client, "portfolixir.tax_snapshots.update", {
      snapshot_id: 3,
      allowance_used: "400.00"
    });
    assert.equal(requests[2].method, "PATCH");
    assert.equal(requests[2].path, "/api/v1/tax/statement_snapshots/3");
    assert.deepEqual(requests[2].body, { statement_snapshot: { allowance_used: "400.00" } });

    await callTool(client, "portfolixir.tax_snapshots.trim_budget", {
      holder: "Owner",
      tax_year: 2025
    });
    assert.equal(requests[3].method, "GET");
    assert.equal(requests[3].path, "/api/v1/tax/trim_budget?holder=Owner&tax_year=2025");

    const tools = listTools();
    const create = tools.find((tool) => tool.name === "portfolixir.tax_snapshots.create");

    for (const field of [
      "taxable_income",
      "allowance_granted",
      "allowance_used",
      "loss_pot_equities",
      "loss_pot_other",
      "loss_carryforward_prior_years",
      "withholding_tax_pot",
      "withholding_tax_credited",
      "capital_gains_tax_withheld",
      "solidarity_surcharge_withheld",
      "church_tax_withheld"
    ]) {
      assert.equal(create?.inputSchema.properties[field].type, "string", field);
    }
  });

  // The agent must not try to reconstruct the pots from holdings: average cost
  // vs. mandated FIFO makes a derived pot wrong and invisibly so.
  it("tells the agent the tax pots are recorded, not derived, and why", async () => {
    const tools = listTools();
    const list = tools.find((tool) => tool.name === "portfolixir.tax_snapshots.list");

    assert.ok(list?.description.includes("RECORDED, NOT DERIVED"));
    assert.ok(list?.description.includes("FIFO"));

    const budget = tools.find((tool) => tool.name === "portfolixir.tax_snapshots.trim_budget");
    assert.ok(budget?.description.includes("as_of"));
    assert.ok(budget?.description.includes("DECISION INPUT"));
  });

  it("rejects a tax snapshot without its identity before any API request", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await assert.rejects(
      callTool(client, "portfolixir.tax_snapshots.create", { institution: "Example Bank" })
    );

    assert.equal(requests.length, 0);
  });

  // FR-40 (ADR-0047 §3 and §9): the portfolio and view figures ride the
  // existing risk read, additively. risk_free_rate is passed through as a
  // Decimal string, and the description states the invariant (flow-adjusted
  // factors, never the value series), the conversion of the matrix, and that
  // nothing here is a verdict.
  it("passes risk_free_rate to the risk read and describes the portfolio metrics", async () => {
    const { client, requests } = createRecordingClient({ data: { metrics: {} } });

    await callTool(client, "portfolixir.portfolios.risk", {
      portfolio_id: 3,
      view: 5,
      risk_free_rate: "0.02"
    });

    assert.equal(requests[0].path, "/api/v1/portfolios/3/risk?view=5&risk_free_rate=0.02");

    const risk = listTools().find((tool) => tool.name === "portfolixir.portfolios.risk");
    const description = risk?.description ?? "";
    assert.match(description, /flow-adjusted/);
    assert.match(description, /square root of 365/);
    assert.match(description, /risk_free_rate/);
    assert.match(description, /converted to the base currency/);
    assert.match(description, /required/);
    assert.match(description, /no signal, recommendation, rating, score or action/);
    assert.equal(
      (risk?.inputSchema as any).properties.risk_free_rate.type,
      "string"
    );
  });

  // Test review C-31: the description names one scale for the HHI. It put the
  // index on 0-10000 and, two sentences on, on the weights' 0-100.
  it("puts the risk read's weights and caps on 0-100 and its HHI on 0-10000", () => {
    const risk = listTools().find((tool) => tool.name === "portfolixir.portfolios.risk");
    assert.match(
      risk?.description ?? "",
      /Weights and caps are 0-100 percentages, the HHI 0-10000, all Decimal strings\./
    );
    assert.doesNotMatch(risk?.description ?? "", /HHI are 0-100/);
  });

  // ADR-0049 (FR-43): policy rules as versioned objects. The agent reads the
  // operator's standard from the instance instead of restating it from a
  // prompt, and an edit is a new version, never an overwrite.
  it("wraps the policy-rules surface: list, show, create, add a version, retire, delete", async () => {
    const rule = {
      name: "Single name at most 10 %",
      version: {
        subject_type: "security",
        security_id: 7,
        measure: "weight",
        kind: "cap",
        threshold: "10",
        severity: "hard"
      }
    };
    const version = {
      subject_type: "basis",
      measure: "volatility",
      window: "90d",
      kind: "cap",
      threshold: "15",
      severity: "warn",
      valid_from: "2026-10-01"
    };

    await assertSent([
      [
        "a view's rules on a day",
        "portfolixir.policy_rules.list",
        {
          portfolio_id: 3,
          view: 5,
          as_of: "2026-09-01",
          include_retired: true,
          since: "2026-09-01T00:00:00Z",
          limit: 20
        },
        "GET /api/v1/portfolios/3/policy_rules?view=5&as_of=2026-09-01&include_retired=true" +
          "&since=2026-09-01T00%3A00%3A00Z&limit=20"
      ],
      ["a rule", "portfolixir.policy_rules.get", { id: 9 }, "GET /api/v1/policy_rules/9"],
      [
        "a new rule",
        "portfolixir.policy_rules.create",
        { portfolio_id: 3, rule },
        "POST /api/v1/portfolios/3/policy_rules",
        { rule }
      ],
      [
        "a rule's new version",
        "portfolixir.policy_rules.add_version",
        { id: 9, version },
        "POST /api/v1/policy_rules/9/versions",
        { version }
      ],
      ["a rule's end today", "portfolixir.policy_rules.retire", { id: 9 }, "POST /api/v1/policy_rules/9/retire", {}],
      [
        "a rule's end on a day",
        "portfolixir.policy_rules.retire",
        { id: 9, valid_until: "2026-12-31" },
        "POST /api/v1/policy_rules/9/retire",
        { valid_until: "2026-12-31" }
      ],
      ["a rule removed", "portfolixir.policy_rules.delete", { id: 9 }, "DELETE /api/v1/policy_rules/9"]
    ]);

    const create = listTools().find((tool) => tool.name === "portfolixir.policy_rules.create");
    const published = (create?.inputSchema as any).properties.rule.properties.version;
    assert.equal(published.properties.threshold.type, "string");
    assert.equal(published.properties.lower.type, "string");
    assert.equal(published.properties.upper.type, "string");
    assert.deepEqual(published.properties.measure.enum, [
      "weight",
      "drift",
      "hhi",
      "volatility",
      "max_drawdown"
    ]);

    const addVersion = listTools().find(
      (tool) => tool.name === "portfolixir.policy_rules.add_version"
    );
    assert.match(addVersion?.description ?? "", /new version/);
    assert.match(addVersion?.description ?? "", /never changed or deleted/);

    // The validator agrees with the schema: a create without its version's
    // required fields fails before the round trip, and a decimal passed as a
    // number is refused rather than silently floated.
    await assertRefused([
      [
        "a rule without its version",
        "portfolixir.policy_rules.create",
        { portfolio_id: 3, rule: { name: "x", version: {} } },
        /"subject_type"/
      ],
      [
        "a threshold that is a number",
        "portfolixir.policy_rules.add_version",
        {
          id: 9,
          version: { subject_type: "basis", measure: "hhi", kind: "cap", threshold: 2500, severity: "warn" }
        },
        /"threshold"/
      ]
    ]);

    const retire = listTools().find((tool) => tool.name === "portfolixir.policy_rules.retire");
    assert.match(retire?.description ?? "", /stay readable/);

    // ADR-0049 §8 and #831's lesson: the re-import guarantee lives where the
    // agent reads — in the descriptions of the reads it protects.
    for (const name of [
      "portfolixir.policy_rules.list",
      "portfolixir.policy_rules.get",
      "portfolixir.portfolios.policy_findings"
    ]) {
      const description = listTools().find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /re-import does not destroy the policy rules/, name);
    }
  });

  // #872 (ADR-0049 §4 and §8 as amended by the Sprint 16 plan D-6): the name
  // is the operator's label, so a rename is a rule-level edit outside the
  // versioning, and the description says so where the agent reads it.
  it("wraps the rename of a policy rule: the name only, no version", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 9 } });

    await callTool(client, "portfolixir.policy_rules.rename", {
      id: 9,
      name: "Cash at least 2 %"
    });

    assert.equal(requests.length, 1);
    assert.equal(requests[0].method, "PATCH");
    assert.equal(requests[0].path, "/api/v1/policy_rules/9");
    assert.deepEqual(requests[0].body, { name: "Cash at least 2 %" });

    const rename = listTools().find((tool) => tool.name === "portfolixir.policy_rules.rename");
    const description = rename?.description ?? "";
    assert.match(description, /creates NO version/);
    assert.match(description, /versions do not change/);
    assert.match(description, /journal/i);
    assert.match(description, /retired/);
    assert.match(description, /portfolixir\.policy_rules\.add_version/);
    assert.deepEqual((rename?.inputSchema as any).required, ["id", "name"]);
    assert.equal((rename?.inputSchema as any).additionalProperties, false);
    assert.equal((rename?.inputSchema as any).properties.name.maxLength, 255);

    // The validator agrees with the schema: an empty name and a predicate
    // field are refused before the round trip.
    await assert.rejects(callTool(client, "portfolixir.policy_rules.rename", { id: 9, name: "" }));
    await assert.rejects(
      callTool(client, "portfolixir.policy_rules.rename", { id: 9, name: "x", threshold: "12" })
    );
    assert.equal(requests.length, 1);
  });

  // ADR-0049 §5: the findings read — did anything cross a line? — as one
  // call, with status=breached as the pull-only alarm list.
  it("wraps the findings read: status narrows, view scopes, no action", async () => {
    const { client, requests } = createRecordingClient({ data: { findings: [] } });

    await callTool(client, "portfolixir.portfolios.policy_findings", { portfolio_id: 3 });
    await callTool(client, "portfolixir.portfolios.policy_findings", {
      portfolio_id: 3,
      view: 5,
      status: "breached,undetermined"
    });

    assert.deepEqual(
      requests.map((request) => `${request.method} ${request.path}`),
      [
        "GET /api/v1/portfolios/3/policy_findings",
        "GET /api/v1/portfolios/3/policy_findings?view=5&status=breached%2Cundetermined"
      ]
    );

    const findings = listTools().find(
      (tool) => tool.name === "portfolixir.portfolios.policy_findings"
    );
    const description = findings?.description ?? "";
    assert.match(description, /undetermined/);
    assert.match(description, /NEVER a pass/);
    assert.match(description, /PULL ONLY/);
    assert.match(description, /no action/);
    assert.deepEqual(
      Object.keys((findings?.inputSchema as any).properties).sort(),
      ["portfolio_id", "status", "view"]
    );
  });

  // User story (issue #740): FR-37's read-ergonomics parameters on the two
  // reads that skipped them — the view-scoped valuation and the
  // position-target listing — with the spelling the shipped tools use.
  it("passes include_positions to views.valuation and min_drift to targets.list_positions", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.views.valuation", { id: 2, include_positions: false });
    await callTool(client, "portfolixir.views.valuation", { id: 2 });
    await callTool(client, "portfolixir.targets.list_positions", {
      portfolio_id: 3,
      min_drift: "0.02"
    });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/views/2/valuation?include_positions=false",
        "/api/v1/views/2/valuation",
        "/api/v1/portfolios/3/position_targets?min_drift=0.02"
      ]
    );

    const positions = listTools().find((tool) => tool.name === "portfolixir.targets.list_positions");
    assert.equal(positions?.inputSchema.properties.min_drift.type, "string");
    assert.match(positions?.description ?? "", /min_drift/);

    const viewValuation = listTools().find((tool) => tool.name === "portfolixir.views.valuation");
    assert.equal(viewValuation?.inputSchema.properties.include_positions.type, "boolean");
    assert.match(viewValuation?.description ?? "", /positions_included/);
  });

  // User story (#901; ADR-0051 §6; #1091's read half):
  // As the agent asked for a category's result at the operator's scope,
  // I want the category-result tool to take the view scope in the API's two
  // forms, and no scope for every portfolio,
  // so that a view's figure, or the classification screen's, is one call,
  // whether the view narrows one portfolio or spans every portfolio.
  //
  // Acceptance criteria:
  // - portfolio_id alone reads the shipped route unchanged; with view, the
  //   same route narrowed with view=.
  // - view without portfolio_id reads /views/:view_id/category-results.
  // - Neither reads /category-results, every portfolio in EUR (#1091); it
  //   is no longer refused.
  // - The schema requires only classification_id, types view as an id, and
  //   the description states the three scopes and where the payload names
  //   its own.
  it("routes category_results to the portfolio, the view or the every-portfolio form", async () => {
    const { client, requests } = createRecordingClient({ data: {} });
    const name = "portfolixir.portfolios.category_results";

    await callTool(client, name, { portfolio_id: 3, classification_id: 5 });
    await callTool(client, name, { portfolio_id: 3, classification_id: 5, view: 7 });
    await callTool(client, name, { classification_id: 5, view: 7 });
    await callTool(client, name, { classification_id: 5 });
    await assert.rejects(
      callTool(client, name, { portfolio_id: 3 }),
      /"path": \[\s*"classification_id"\s*\]/
    );

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/portfolios/3/category-results?classification_id=5",
        "/api/v1/portfolios/3/category-results?classification_id=5&view=7",
        "/api/v1/views/7/category-results?classification_id=5",
        "/api/v1/category-results?classification_id=5"
      ]
    );

    const tool = listTools().find((candidate) => candidate.name === name);
    assert.deepEqual(tool?.inputSchema.required, ["classification_id"]);
    assert.equal(tool?.inputSchema.properties.view.type, "integer");
    assert.match(tool?.description ?? "", /view narrowing within/);
    assert.match(tool?.description ?? "", /across EVERY portfolio, each account counted once, in EUR/);
    assert.match(tool?.description ?? "", /missing_base_cost/);
    assert.match(tool?.description ?? "", /scope, view_id and base_currency/);
    assert.match(tool?.description ?? "", /neither: every portfolio, in EUR/);
  });

  // User story (#1368; plan R3 and D-4, ADR-0010):
  // As the agent reading a category's result,
  // I want the tool to say that a member without a quote is valued at its
  // last own trade price, as the valuation is, and where each member names
  // it,
  // so that I neither take a trade-priced member for a gap nor expect the
  // roll-up to disagree with the valuation's total.
  //
  // Acceptance criteria: the description names the price rule (since
  // ADR-0010's amendment of 2026-12-03, #1508, the newer of the latest
  // quote and the last own booked price), price_source
  // on each position, and that only a member with neither price is
  // no_usable_price.
  it("category_results names the price rule its members are valued by (#1368)", () => {
    const tool = listTools().find(
      (candidate) => candidate.name === "portfolixir.portfolios.category_results"
    );
    const text = tool?.description ?? "";

    assert.match(text, /newer of latest quote and last own booked price/);
    assert.match(text, /price_source \(quote \| trade\)/);
    assert.match(text, /neither quote nor trade price/);
  });

  // User story (ADR-0044 §8, issue #752): the contract-version read as a tool,
  // so an agent that cached the tool list can notice the surface moved.
  it("issues a GET to /contract for portfolixir.contract.get, with since=", async () => {
    const { client, requests } = createRecordingClient({
      data: { version: 2, last_changed_at: "2026-09-03", changed: true, entries: [] }
    });

    const result = await callTool(client, "portfolixir.contract.get", {});
    await callTool(client, "portfolixir.contract.get", { since: "2026-09-01" });

    assert.deepEqual(
      requests.map((request) => [request.method, request.path]),
      [
        ["GET", "/api/v1/contract"],
        ["GET", "/api/v1/contract?since=2026-09-01"]
      ]
    );
    assert.equal((result.structuredContent as any).data.version, 2);

    const contract = listTools().find((tool) => tool.name === "portfolixir.contract.get");
    assert.match(contract?.description ?? "", /last_changed_at/);
    assert.match(contract?.description ?? "", /re-read the tool list/);
  });

  // --- Sprint 28 V1 begin ---
  // User story (FR-55, #1429):
  // As the agent the operator runs,
  // I want a tool that names the version the instance was built from,
  // so that I know which release I am talking to.
  //
  // Acceptance criteria:
  // - portfolixir.version takes no argument (an unknown one is refused) and
  //   sends GET /api/v1/version; it is a read in every profile.
  // - Its description names the three kinds and that the app requests
  //   nothing.
  it("issues a GET to /version for portfolixir.version, and takes no argument", async () => {
    const { client, requests } = createRecordingClient({
      data: { kind: "release", value: "2026.11.12", url: null }
    });

    const result = await callTool(client, "portfolixir.version", {});
    await assert.rejects(callTool(client, "portfolixir.version", { since: "2026-11-01" }));

    assert.deepEqual(
      requests.map((request) => [request.method, request.path]),
      [["GET", "/api/v1/version"]]
    );
    assert.equal((result.structuredContent as any).data.value, "2026.11.12");

    const version = listTools().find((tool) => tool.name === "portfolixir.version");
    assert.equal(version?.annotations.readOnlyHint, true);
    assert.deepEqual(version?.inputSchema.properties, {});
    for (const part of ["release", "build", "unknown", "never a guess", "requests nothing"]) {
      assert.match(version?.description ?? "", new RegExp(part));
    }
  });
  // --- Sprint 28 V1 end ---

  // E25 S4, G11 (#889): a target batch is bounded, and the schema says so
  // with the API's fixed maximum.
  it("caps the target batch at the API's maximum", async () => {
    const setTool = listTools().find((tool) => tool.name === "portfolixir.targets.set");
    assert.equal(setTool?.inputSchema.properties.targets.maxItems, 10000);
    assert.match(setTool?.description ?? "", /once per batch/);

    const { client } = createRecordingClient();
    const row = { category_id: 1, target_weight: "0.1" };

    await assert.rejects(
      callTool(client, "portfolixir.targets.set", {
        portfolio_id: 1,
        classification_id: 1,
        targets: Array.from({ length: 10001 }, () => row)
      })
    );
  });

  // E25 S4, G14 (#889): the weight scale and the zero-value gap are stated
  // where the agent reads the tools.
  it("states the weight scale and the zero-value drift gap", () => {
    const describe = (name: string) =>
      listTools().find((tool) => tool.name === name)?.description ?? "";

    assert.match(describe("portfolixir.targets.set"), /at most 6 decimal places/);
    assert.match(describe("portfolixir.portfolios.allocation"), /valued at 0/);
    assert.match(describe("portfolixir.portfolios.allocation"), /computation_basis/);
  });

  // E25 S4, F11 (#889): a parent that loops the tree or sits in another
  // classification is refused; the category tools say so. #940: so is a
  // parent that would put a category below the tree's last level, and the
  // tools name the bound, so an agent meets it in the description before the
  // API's 422 names the level.
  it("states the parent rule on the category write tools", () => {
    for (const name of [
      "portfolixir.classifications.categories.create",
      "portfolixir.classifications.categories.update"
    ]) {
      const description = listTools().find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /same classification/, name);
      assert.match(description, /a tree has at most 32 levels; any other parent answers 422/, name);
    }

    const update =
      listTools().find((tool) => tool.name === "portfolixir.classifications.categories.update")
        ?.description ?? "";
    assert.match(update, /nor one of its descendants/);
  });

  // E25 S4, F72 (#889): the risk read's top_n has a maximum, and the
  // correlation matrix covers a bounded number of leading names.
  it("bounds the risk read's top_n and states the correlation bound", async () => {
    const risk = listTools().find((tool) => tool.name === "portfolixir.portfolios.risk");
    assert.equal(risk?.inputSchema.properties.top_n.maximum, 1000);
    assert.match(risk?.description ?? "", /capped at 1000/);
    assert.match(risk?.description ?? "", /at most the 20 leading names/);
    assert.match(risk?.description ?? "", /leading_names/);

    const { client } = createRecordingClient();
    await assert.rejects(
      callTool(client, "portfolixir.portfolios.risk", { portfolio_id: 1, top_n: 1001 })
    );
  });

  // User story (ADR-0002):
  // As the operator's agent keeping classifications, accounts, plans and tax
  // records through the companion,
  // I want each call to reach the one route the API serves it under, with
  // what I gave it,
  // so that a read answers what I asked and a write changes the record I
  // named.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request: the ids in the path, the filters
  //   in the query, the record in the body under its own name.
  // - A classification's and a category's position is sent up to both ends of
  //   the four bytes its column holds.
  it("sends each classification read and write to its route", async () => {
    const tree = { name: "Satellite", position: 2_147_483_647 };
    const category = { name: "Edge", parent_id: 8, position: 0 };

    await assertSent([
      ["the trees", "portfolixir.classifications.list", {}, "GET /api/v1/classifications"],
      [
        "a new tree",
        "portfolixir.classifications.create",
        { classification: tree },
        "POST /api/v1/classifications",
        { classification: tree }
      ],
      [
        "a tree's place",
        "portfolixir.classifications.update",
        { id: 3, classification: { position: -2_147_483_648 } },
        "PATCH /api/v1/classifications/3",
        { classification: { position: -2_147_483_648 } }
      ],
      ["a tree removed", "portfolixir.classifications.delete", { id: 4 }, "DELETE /api/v1/classifications/4"],
      [
        "a new category",
        "portfolixir.classifications.categories.create",
        { classification_id: 3, category },
        "POST /api/v1/classifications/3/categories",
        { category }
      ],
      [
        "a category's text and color",
        "portfolixir.classifications.categories.update",
        { classification_id: 3, id: 5, category: { description: "Core equity", color: "#2563eb" } },
        "PATCH /api/v1/classifications/3/categories/5",
        { category: { description: "Core equity", color: "#2563eb" } }
      ],
      [
        "a security's category",
        "portfolixir.classifications.assign",
        { classification_id: 3, security_id: 7, category_id: 9 },
        "PUT /api/v1/classifications/3/assignments",
        { security_id: 7, category_id: 9 }
      ],
      [
        "several securities' category",
        "portfolixir.classifications.assign_bulk",
        { classification_id: 3, category_id: 9, security_ids: [1, 2, 7] },
        "PUT /api/v1/classifications/3/assignments/bulk",
        { category_id: 9, security_ids: [1, 2, 7] }
      ],
      [
        "a security's category cleared",
        "portfolixir.classifications.unassign",
        { classification_id: 3, security_id: 7 },
        "DELETE /api/v1/classifications/3/assignments/7"
      ]
    ]);
  });

  it("sends each plan, snapshot and tax record's call to its route", async () => {
    await assertSent([
      ["a portfolio's plans", "portfolixir.plans.list", { portfolio_id: 1 }, "GET /api/v1/portfolios/1/plans"],
      [
        "a tree's plans",
        "portfolixir.plans.list",
        { portfolio_id: 1, classification_id: 3 },
        "GET /api/v1/portfolios/1/plans?classification_id=3"
      ],
      [
        "a plan's copy",
        "portfolixir.plans.duplicate",
        { plan_id: 4, name: "Plan 2027" },
        "POST /api/v1/plans/4/duplicate",
        { name: "Plan 2027" }
      ],
      [
        "a plan's copy without a name",
        "portfolixir.plans.duplicate",
        { plan_id: 4 },
        "POST /api/v1/plans/4/duplicate",
        {}
      ],
      ["a plan put in force", "portfolixir.plans.activate", { plan_id: 12 }, "POST /api/v1/plans/12/activate", {}],
      [
        "a plan's name",
        "portfolixir.plans.rename",
        { plan_id: 12, name: "Plan 2027" },
        "PATCH /api/v1/plans/12",
        { name: "Plan 2027" }
      ],
      ["a plan removed", "portfolixir.plans.delete", { plan_id: 12 }, "DELETE /api/v1/plans/12"],
      ["the newest depot snapshots", "portfolixir.snapshots.list", { limit: 2 }, "GET /api/v1/snapshots?limit=2"],
      ["a depot snapshot removed", "portfolixir.snapshots.delete", { snapshot_id: 3 }, "DELETE /api/v1/snapshots/3"],

      [
        "a holder's tax profiles",
        "portfolixir.tax_profiles.list",
        { holder: "Owner" },
        "GET /api/v1/tax/profiles?holder=Owner"
      ],
      ["a tax profile removed", "portfolixir.tax_profiles.delete", { profile_id: 4 }, "DELETE /api/v1/tax/profiles/4"],
      ["the allowance orders", "portfolixir.allowance_orders.list", {}, "GET /api/v1/tax/allowance_orders"],
      [
        "a bank's allowance order of a year",
        "portfolixir.allowance_orders.list",
        { holder: "Owner", institution: "Example Bank", tax_year: 2025 },
        "GET /api/v1/tax/allowance_orders?holder=Owner&institution=Example+Bank&tax_year=2025"
      ],
      [
        "a tax statement",
        "portfolixir.tax_snapshots.get",
        { snapshot_id: 3 },
        "GET /api/v1/tax/statement_snapshots/3"
      ],
      [
        "a tax statement removed",
        "portfolixir.tax_snapshots.delete",
        { snapshot_id: 3 },
        "DELETE /api/v1/tax/statement_snapshots/3"
      ]
    ]);
  });
});
