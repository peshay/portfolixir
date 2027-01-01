import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  assertRefused,
  assertSays,
  assertSent,
  description,
  type RefusedRow,
  type Says,
  type SentRow
} from "./support/calls.js";

// The classification trees and what is steered on them: the categories and
// their securities, the target weights, the plan versions, the cash target and
// the drift against them, each tool calling the public JSON API only
// (ADR-0002). What a delete removes, how its preview is asked for and how a
// delta read pages stand in descriptions.test.ts, a category's result in
// tools-figures.test.ts, what holds for every tool in published.test.ts,
// profiles.test.ts and closed-arguments.test.ts.
const TREES = "portfolixir.classifications.list";
const TREE_CREATE = "portfolixir.classifications.create";
const TREE_UPDATE = "portfolixir.classifications.update";
const TREE_DELETE = "portfolixir.classifications.delete";
const CATEGORY_CREATE = "portfolixir.classifications.categories.create";
const CATEGORY_UPDATE = "portfolixir.classifications.categories.update";
const CATEGORY_DELETE = "portfolixir.classifications.categories.delete";
const ASSIGN = "portfolixir.classifications.assign";
const ASSIGN_BULK = "portfolixir.classifications.assign_bulk";
const UNASSIGN = "portfolixir.classifications.unassign";

const TARGETS = "portfolixir.targets.list";
const TARGETS_SET = "portfolixir.targets.set";
const TARGET_DELETE = "portfolixir.targets.delete";
const POSITION_TARGETS = "portfolixir.targets.list_positions";
const POSITION_TARGET_DELETE = "portfolixir.targets.delete_position";
const CASH_TARGET = "portfolixir.portfolios.cash_target";
const CASH_TARGET_SET = "portfolixir.portfolios.set_cash_target";
const ALLOCATION = "portfolixir.portfolios.allocation";

const PLANS = "portfolixir.plans.list";
const PLAN_DUPLICATE = "portfolixir.plans.duplicate";
const PLAN_ACTIVATE = "portfolixir.plans.activate";
const PLAN_RENAME = "portfolixir.plans.rename";
const PLAN_DELETE = "portfolixir.plans.delete";

const SINCE = "2026-06-01T00:00:00Z";
const SINCE_QUERY = "since=2026-06-01T00%3A00%3A00Z";

const TREE = { portfolio_id: 3, classification_id: 5 };
const WEIGHT = { category_id: 9, target_weight: "0.25" };
const POSITION_WEIGHT = { category_id: 9, security_id: 12, target_weight: "0.25" };

describe("the classification, target and plan tools", () => {
  // User story (ADR-0002; #894):
  // As the operator's agent keeping the classification trees,
  // I want each tree, each category and each assignment to reach its one
  // route with what I gave it,
  // so that a security lands in the category I named and a cascade can be
  // asked for before it runs.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request: the ids in the path, the record
  //   in the body under its own name.
  // - A tree's and a category's position is sent up to both ends of the four
  //   bytes its column holds.
  // - dry_run is sent on the delete itself; without it the delete is sent.
  it("send each tree's, category's and assignment's call to its route", async () => {
    const tree = { name: "Satellite", position: 2_147_483_647, description: "Beside the core" };
    const category = { name: "Edge", parent_id: 8, position: 0 };
    const restyled = { description: "Core equity", color: "#2563eb" };

    await assertSent([
      ["the trees", TREES, {}, "GET /api/v1/classifications?assignments=count"],
      ["the trees and every assignment", TREES, { assignments: "all" }, "GET /api/v1/classifications?assignments=all"],
      ["a new tree", TREE_CREATE, { classification: tree }, "POST /api/v1/classifications", { classification: tree }],
      [
        "a tree's place",
        TREE_UPDATE,
        { id: 3, classification: { position: -2_147_483_648 } },
        "PATCH /api/v1/classifications/3",
        { classification: { position: -2_147_483_648 } }
      ],
      ["a tree removed", TREE_DELETE, { id: 4 }, "DELETE /api/v1/classifications/4"],
      [
        "what a tree's delete would remove",
        TREE_DELETE,
        { id: 4, dry_run: true },
        "DELETE /api/v1/classifications/4?dry_run=true"
      ],
      [
        "a new category",
        CATEGORY_CREATE,
        { classification_id: 3, category },
        "POST /api/v1/classifications/3/categories",
        { category }
      ],
      [
        "a category's text and color",
        CATEGORY_UPDATE,
        { classification_id: 3, id: 5, category: restyled },
        "PATCH /api/v1/classifications/3/categories/5",
        { category: restyled }
      ],
      [
        "a category removed",
        CATEGORY_DELETE,
        { classification_id: 3, id: 5 },
        "DELETE /api/v1/classifications/3/categories/5"
      ],
      [
        "what a category's delete would remove",
        CATEGORY_DELETE,
        { classification_id: 3, id: 5, dry_run: true },
        "DELETE /api/v1/classifications/3/categories/5?dry_run=true"
      ],
      [
        "a security's category",
        ASSIGN,
        { classification_id: 3, security_id: 7, category_id: 9 },
        "PUT /api/v1/classifications/3/assignments",
        { security_id: 7, category_id: 9 }
      ],
      [
        "several securities' category",
        ASSIGN_BULK,
        { classification_id: 3, category_id: 9, security_ids: [1, 2, 7] },
        "PUT /api/v1/classifications/3/assignments/bulk",
        { category_id: 9, security_ids: [1, 2, 7] }
      ],
      [
        "a security's category cleared",
        UNASSIGN,
        { classification_id: 3, security_id: 7 },
        "DELETE /api/v1/classifications/3/assignments/7"
      ]
    ]);
  });

  // User story (ADR-0020; ADR-0027 with #1133 and #1185; ADR-0030, #481;
  // FR-37 and FR-38, #665, #667, #740 and #830; E25 S4, #889):
  // As the operator's agent restructuring a plan,
  // I want the target weights, the cash target, the plan versions and the
  // drift read and written per view and per plan version,
  // so that I edit a draft between its copy and its activation, read it back
  // before I activate it, and never need the screen.
  //
  // Acceptance criteria:
  // - A read and a delete carry the view and the plan version in the query, a
  //   write in the body; without them neither is sent.
  // - A position's target is written by the same call as a category's, with
  //   its security; one call carries up to 10,000 rows.
  // - A null clears the cash target and is sent as null.
  it("send each target's, plan's and drift's call to its route", async () => {
    const batch = Array.from({ length: 10_000 }, () => WEIGHT);

    const rows: SentRow[] = [
      ["a portfolio's targets", TARGETS, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/targets"],
      [
        "a tree's targets in a view",
        TARGETS,
        { ...TREE, view: 7 },
        "GET /api/v1/portfolios/3/targets?classification_id=5&view=7"
      ],
      [
        "a draft's targets since a run",
        TARGETS,
        { portfolio_id: 3, plan_id: 21, since: SINCE },
        `GET /api/v1/portfolios/3/targets?plan_id=21&${SINCE_QUERY}`
      ],
      [
        "a category's target",
        TARGETS_SET,
        { ...TREE, targets: [WEIGHT] },
        "PUT /api/v1/portfolios/3/targets",
        { classification_id: 5, targets: [WEIGHT] }
      ],
      [
        "a view's target",
        TARGETS_SET,
        { ...TREE, view: 7, targets: [WEIGHT] },
        "PUT /api/v1/portfolios/3/targets",
        { classification_id: 5, view: 7, targets: [WEIGHT] }
      ],
      [
        "a position's target in a draft",
        TARGETS_SET,
        { ...TREE, plan_id: 21, targets: [POSITION_WEIGHT] },
        "PUT /api/v1/portfolios/3/targets",
        { classification_id: 5, plan_id: 21, targets: [POSITION_WEIGHT] }
      ],
      [
        "the longest batch",
        TARGETS_SET,
        { ...TREE, targets: batch },
        "PUT /api/v1/portfolios/3/targets",
        { classification_id: 5, targets: batch }
      ],
      [
        "a target removed",
        TARGET_DELETE,
        { portfolio_id: 3, category_id: 9 },
        "DELETE /api/v1/portfolios/3/targets/9"
      ],
      [
        "a view's draft target removed",
        TARGET_DELETE,
        { portfolio_id: 3, category_id: 9, view: 7, plan_id: 21 },
        "DELETE /api/v1/portfolios/3/targets/9?view=7&plan_id=21"
      ],
      ["the position targets", POSITION_TARGETS, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/position_targets"],
      [
        "a draft's drifting positions",
        POSITION_TARGETS,
        { ...TREE, plan_id: 21, min_drift: "0.02" },
        "GET /api/v1/portfolios/3/position_targets?classification_id=5&min_drift=0.02&plan_id=21"
      ],
      [
        "a view's position targets since a run",
        POSITION_TARGETS,
        { portfolio_id: 3, view: 7, since: SINCE },
        `GET /api/v1/portfolios/3/position_targets?view=7&${SINCE_QUERY}`
      ],
      [
        "a position's target removed",
        POSITION_TARGET_DELETE,
        { portfolio_id: 3, category_id: 9, security_id: 12 },
        "DELETE /api/v1/portfolios/3/position_targets/9/12"
      ],
      [
        "a view's draft position target removed",
        POSITION_TARGET_DELETE,
        { portfolio_id: 3, category_id: 9, security_id: 12, view: 7, plan_id: 21 },
        "DELETE /api/v1/portfolios/3/position_targets/9/12?view=7&plan_id=21"
      ],

      ["the cash target", CASH_TARGET, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/cash_target"],
      [
        "a view's cash target",
        CASH_TARGET,
        { portfolio_id: 3, view: 7 },
        "GET /api/v1/portfolios/3/cash_target?view=7"
      ],
      [
        "a new cash target",
        CASH_TARGET_SET,
        { portfolio_id: 3, cash_target_weight: "0.05" },
        "PUT /api/v1/portfolios/3/cash_target",
        { cash_target_weight: "0.05" }
      ],
      [
        "a view's new cash target",
        CASH_TARGET_SET,
        { portfolio_id: 3, view: 7, cash_target_weight: "0.2" },
        "PUT /api/v1/portfolios/3/cash_target",
        { view: 7, cash_target_weight: "0.2" }
      ],
      [
        "the cash target cleared",
        CASH_TARGET_SET,
        { portfolio_id: 3, cash_target_weight: null },
        "PUT /api/v1/portfolios/3/cash_target",
        { cash_target_weight: null }
      ],

      ["a tree's drift", ALLOCATION, TREE, "GET /api/v1/portfolios/3/allocation?classification_id=5&basis=short"],
      [
        "a view's drift with the year's tax budgets",
        ALLOCATION,
        { ...TREE, view: 7, tax_context: true },
        "GET /api/v1/portfolios/3/allocation?classification_id=5&view=7&tax_context=true&basis=short"
      ],
      [
        "the drifting categories alone",
        ALLOCATION,
        { ...TREE, include_positions: false, min_drift: "0.05" },
        "GET /api/v1/portfolios/3/allocation?classification_id=5&include_positions=false&min_drift=0.05&basis=short"
      ],

      ["a portfolio's plans", PLANS, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/plans"],
      ["a tree's plans", PLANS, TREE, "GET /api/v1/portfolios/3/plans?classification_id=5"],
      [
        "a plan's copy",
        PLAN_DUPLICATE,
        { plan_id: 4, name: "Plan 2027" },
        "POST /api/v1/plans/4/duplicate",
        { name: "Plan 2027" }
      ],
      ["a plan's copy without a name", PLAN_DUPLICATE, { plan_id: 4 }, "POST /api/v1/plans/4/duplicate", {}],
      ["a plan put in force", PLAN_ACTIVATE, { plan_id: 12 }, "POST /api/v1/plans/12/activate", {}],
      [
        "a plan's name",
        PLAN_RENAME,
        { plan_id: 12, name: "Plan 2027" },
        "PATCH /api/v1/plans/12",
        { name: "Plan 2027" }
      ],
      ["a plan removed", PLAN_DELETE, { plan_id: 12 }, "DELETE /api/v1/plans/12"]
    ];

    await assertSent(rows);
  });

  // Acceptance criteria:
  // - A plan version that is no id, a cash target that names no weight, a
  //   bulk assignment without a security and a batch without a row or past
  //   the API's 10,000 are refused before any request, so a forgotten
  //   argument clears no target and writes no other plan.
  it("refuse a plan, a weight or a batch the API does not take, before any request", async () => {
    const batch = (length: number) => ({ ...TREE, targets: Array.from({ length }, () => WEIGHT) });
    const target = { portfolio_id: 3, category_id: 9 };

    const rows: RefusedRow[] = [
      ["a cash target without its weight", CASH_TARGET_SET, { portfolio_id: 3 }, /"cash_target_weight"/],
      ["a batch without a row", TARGETS_SET, batch(0), /"targets"/],
      ["a batch a row too long", TARGETS_SET, batch(10_001), /"targets"/],
      [
        "several securities that are none",
        ASSIGN_BULK,
        { classification_id: 3, category_id: 9, security_ids: [] },
        /"security_ids"/
      ]
    ];

    for (const [tool, args] of [
      [TARGETS, { portfolio_id: 3 }],
      [POSITION_TARGETS, { portfolio_id: 3 }],
      [TARGETS_SET, batch(1)],
      [TARGET_DELETE, target],
      [POSITION_TARGET_DELETE, { ...target, security_id: 12 }]
    ] as const) {
      rows.push(
        [`${tool} of plan 0`, tool, { ...args, plan_id: 0 }, /"plan_id"/],
        [`${tool} of a plan in words`, tool, { ...args, plan_id: "21" }, /"plan_id"/]
      );
    }

    await assertRefused(rows);
  });

  // User story (#831's lesson: agents read descriptions, not pages; ADR-0023,
  // ADR-0027 and ADR-0040, each with its amendment of 2026-12-05; ADR-0030;
  // #889, #940, #1135, #1531, #1532):
  // As the operator's agent about to steer by a plan,
  // I want each tool to say what a target counts for, what a drift is
  // measured against and what a plan version holds,
  // so that my arithmetic reproduces every drift, a weight lands on the plan I
  // meant, and a copy or a delete does what I expect of it.
  //
  // Acceptance criteria:
  // - The writes say the weight's scale and places, that no sum is enforced
  //   and which plan version they write; the reads, which one they read.
  // - The drift read names each target's source, the target a drift was
  //   measured against with the formula and its two exceptions, and what a
  //   row without a target has none of.
  // - It names the price a quantity was divided by, that price's day, and
  //   whether the hint is the security's own or a share (ADR-0062, amendment
  //   of 2026-12-31).
  // - A plan version carries no cash target: it is the view's, and it stays
  //   when a version is copied or deleted.
  // - The category writes say which parent is refused.
  const says: Says = {
    [CATEGORY_UPDATE]: { "which parent makes a loop": /neither the category itself nor one of its descendants/ },

    [TARGETS]: {
      "which plan it reads": /plan_id reads that plan version/,
      "which plan it refuses": /422 on plan_id when archived or of another portfolio, classification or view/
    },
    [TARGETS_SET]: {
      "that a built-in tree is steered here":
        /A built-in tree \(asset class, currency\) takes its plan here; no screen edits one\./,
      "a weight's scale": /a string fraction in \[0,1\] with at most 6 decimal places/,
      "how often a row is named": /each category row is named once per batch/,
      "how long a batch is": /10000 at most/,
      "that no sum is enforced": /Weight sums are not enforced/,
      "which plan it writes": /plan_id writes that plan version/,
      "which plan it refuses":
        /an archived plan, or one of another portfolio, classification or view, answers 422 on plan_id/
    },
    [POSITION_TARGETS]: {
      "a weight's scale": /string fraction in \[0,1\]/,
      "that no sum is enforced": /Sums are not enforced/,
      "whose row it is": /security_id, security_name and stale/,
      "what a stale row is": /true when its security no longer sits under the stored category/,
      "which plan it reads": [/plan_id: as on portfolixir\.targets\.list/, /drift_basis names a draft/],
      "what min_drift keeps": /only position rows whose \|drift_weight\| meets it/,
      "what a drift is measured against": [
        /minus its position target, renormalised for a short plan/,
        /kept rows carry drift_weight and drift_target_weight \(that renormalised target\)/
      ],
      "when it carries no drift": /Without min_drift the rows carry neither/
    },
    [CASH_TARGET_SET]: { "how to clear it": /clear with null/ },
    [ALLOCATION]: {
      "where the raw position targets are": /portfolixir\.targets\.list_positions/,
      "that a target is the effective one": /Category targets are EFFECTIVE/,
      "a target's three sources": [
        /the sum of its position SOLL rows, else its own weight, else its children's sum/,
        /target_source says which \(positions, own, children; null: no target\)/
      ],
      "what a target disagrees with": [/conflict flags a diverging explicit weight/, /has_stale a stale position row/],
      "what a drift was measured against": [
        /drift_target_weight is the target a drift was measured against \(null: none\)/,
        /target \* \(1 - cash target\) \/ \(sum - cash target\)/,
        /the cash target is never scaled/
      ],
      "the formula's two exceptions":
        /\(cash target 0 on the currency tree, whose cash is distributed; an unassigned security's position target is compared as stored\)/,
      "what a row without a target has":
        /has_target \(rows, cash\) is false without a target: drift_weight and drift_value then null and its positions carry no category-share hint; a stored 0 is a target/,
      "that min_drift leaves it out": /targetless categories drop out/,
      "what the top level sums to":
        /top_level_target_sum is the roots' targets plus the cash target \(not on the currency tree\)/,
      "what is steered and not held": /A SOLL > 0 position not yet held appears with IST 0/,
      "what a hint was computed with": [
        /unit_price \(base currency\) is what that quantity was divided by, of price_date/,
        /not held: the latest quote, of quote_date/,
        /hint_basis own_target or category_share \(no own SOLL: its share by value\)/
      ],
      "when it has no hint": /both null without a quantity, as at value 0/,
      "where its basis is": /computation_basis \(with positions\): the hints' basis and null gaps/
    },

    [PLANS]: {
      "where the cash target is": /no cash target: it is the view's/,
      "that the cash target's row is no version": /its row \(null classification_id\) is no version/
    },
    [PLAN_DUPLICATE]: {
      "what the copy carries": /its category and position targets, not the view's cash target/
    },
    [PLAN_DELETE]: {
      "that it is one version": /^Delete one plan version /,
      "what keeps steering": /the view's cash target stays and keeps steering/,
      "how that is cleared": /portfolixir\.portfolios\.set_cash_target, null/
    }
  };

  for (const tool of [CATEGORY_CREATE, CATEGORY_UPDATE]) {
    says[tool] = {
      ...says[tool],
      "which parent it takes": /must name a category of the same classification/,
      "how deep a tree is": /a tree has at most 32 levels; any other parent answers 422/
    };
  }

  for (const tool of [TARGET_DELETE, POSITION_TARGET_DELETE]) {
    says[tool] = { "which plan it writes": /plan_id: as on portfolixir\.targets\.set/ };
  }

  it("say what a target counts for, what a drift is measured against and what a version holds", () => {
    assertSays(says);

    // The read profile lists the read and not the write: the read names its
    // refusals itself.
    assert.doesNotMatch(description(TARGETS), /portfolixir\.targets\.set/);
  });
});
