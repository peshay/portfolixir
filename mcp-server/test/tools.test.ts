import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { createApiClient } from "../src/api-client.js";
import { callTool, listTools } from "../src/tools.js";
import { assertSent } from "./support/calls.js";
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
  // I want tax_context=true on the allocation tool,
  // so that the tax headroom is readable where the decision is made.
  it("forwards tax_context (#667)", async () => {
    await assertSent([
      [
        "the drift with the year's tax budgets",
        "portfolixir.portfolios.allocation",
        { portfolio_id: 3, classification_id: 2, tax_context: true },
        "GET /api/v1/portfolios/3/allocation?classification_id=2&tax_context=true"
      ]
    ]);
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

  it("sends each plan's call to its route", async () => {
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
      ["a plan removed", "portfolixir.plans.delete", { plan_id: 12 }, "DELETE /api/v1/plans/12"]
    ]);
  });
});
