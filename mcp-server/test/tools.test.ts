import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { createApiClient } from "../src/api-client.js";
import { callTool, listTools } from "../src/tools.js";
import { assertRefused, assertSent } from "./support/calls.js";
import { createRecordingClient } from "./support/recording-client.js";

describe("Portfolixir MCP tools", () => {
  it("say what the target and allocation figures are", () => {
    const tools = listTools();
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

  // User story (FR-37, issue #665):
  // As the operating LLM agent,
  // I want roll-up-only aggregates and the drift threshold available over MCP
  // exactly as over the API,
  // so that the read-ergonomics win reaches the surface I actually use.
  //
  // Acceptance criteria:
  // - portfolios.allocation forwards include_positions and min_drift (a
  //   Decimal string).
  it("forwards include_positions and min_drift", async () => {
    await assertSent([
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

  it("forwards the view scope param on the allocation", async () => {
    await assertSent([
      [
        "the drift in a view",
        "portfolixir.portfolios.allocation",
        { portfolio_id: 3, classification_id: 7, view: 5 },
        "GET /api/v1/portfolios/3/allocation?classification_id=7&view=5"
      ]
    ]);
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

  // User story (issue #740): FR-37's drift threshold on the position-target
  // listing, with the spelling the shipped tools use.
  it("passes min_drift to targets.list_positions", async () => {
    await assertSent([
      [
        "the drifting positions",
        "portfolixir.targets.list_positions",
        { portfolio_id: 3, min_drift: "0.02" },
        "GET /api/v1/portfolios/3/position_targets?min_drift=0.02"
      ]
    ]);

    const positions = listTools().find((tool) => tool.name === "portfolixir.targets.list_positions");
    assert.match(positions?.description ?? "", /min_drift/);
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
