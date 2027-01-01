import { describe, it } from "node:test";

import { assertRefused, assertSays, assertSent, type Says, type SentRow } from "./support/calls.js";

// The stored policy rules and what crossed one of them (ADR-0049), each tool
// calling the public JSON API only (ADR-0002). That a rule is a stored rule,
// where its author is read and which writes are permanent stand in
// descriptions.test.ts, what holds for every tool in published.test.ts,
// profiles.test.ts and closed-arguments.test.ts.
const LIST = "portfolixir.policy_rules.list";
const GET = "portfolixir.policy_rules.get";
const CREATE = "portfolixir.policy_rules.create";
const ADD_VERSION = "portfolixir.policy_rules.add_version";
const RENAME = "portfolixir.policy_rules.rename";
const RETIRE = "portfolixir.policy_rules.retire";
const DELETE = "portfolixir.policy_rules.delete";
const FINDINGS = "portfolixir.portfolios.policy_findings";

// A line on each measure, the subjects and the kinds spread over them.
const VERSIONS = {
  "a security's weight": { subject_type: "security", security_id: 7, measure: "weight", kind: "cap", threshold: "10" },
  "a category's drift": {
    subject_type: "category",
    classification_id: 5,
    category_id: 9,
    measure: "drift",
    kind: "band",
    lower: "-5",
    upper: "5"
  },
  "a view's weight": { subject_type: "view", subject_view_id: 4, measure: "weight", kind: "cap", threshold: "25" },
  "the cash's weight": { subject_type: "cash", measure: "weight", kind: "floor", threshold: "2", note: "costs" },
  "the concentration": { subject_type: "basis", measure: "hhi", kind: "cap", threshold: "2500" },
  "the volatility of 30 days": {
    subject_type: "basis",
    measure: "volatility",
    window: "30d",
    kind: "cap",
    threshold: "15"
  },
  "the volatility of 90 days": {
    subject_type: "basis",
    measure: "volatility",
    window: "90d",
    kind: "cap",
    threshold: "15",
    valid_from: "2026-10-01"
  },
  "the drawdown of a year": {
    subject_type: "basis",
    measure: "max_drawdown",
    window: "365d",
    kind: "floor",
    threshold: "-20"
  }
};

describe("the policy-rule tools", () => {
  // User story (FR-43, ADR-0049; #872):
  // As the operator's agent asked whether anything crossed a line,
  // I want the rules read, written and measured over the companion as stored
  // objects,
  // so that I take the standard from the instance and not from a prompt, and
  // an edit is a new version, never an overwrite.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request: a line on every measure is sent
  //   as it was given, as a rule's first version and as its next one.
  // - A rename sends the name alone. A retirement without a day sends none.
  // - The findings are one read, narrowed by a view and by states.
  it("send each rule's read and write to its route", async () => {
    const rows: SentRow[] = [
      ["a portfolio's rules", LIST, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/policy_rules?limit=200"],
      [
        "a view's rules on a day",
        LIST,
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
      ["a rule", GET, { id: 9 }, "GET /api/v1/policy_rules/9"]
    ];

    for (const [what, line] of Object.entries(VERSIONS)) {
      const rule = { name: `A line on ${what}`, view_id: 5, version: { ...line, severity: "hard" } };
      const version = { ...line, severity: "warn" };

      rows.push(
        [`a rule on ${what}`, CREATE, { portfolio_id: 3, rule }, "POST /api/v1/portfolios/3/policy_rules", { rule }],
        [`a new line on ${what}`, ADD_VERSION, { id: 9, version }, "POST /api/v1/policy_rules/9/versions", { version }]
      );
    }

    rows.push(
      [
        "a rule's name",
        RENAME,
        { id: 9, name: "Cash at least 2 %" },
        "PATCH /api/v1/policy_rules/9",
        { name: "Cash at least 2 %" }
      ],
      ["a rule's end", RETIRE, { id: 9 }, "POST /api/v1/policy_rules/9/retire", {}],
      [
        "a rule's end on a day",
        RETIRE,
        { id: 9, valid_until: "2026-12-31" },
        "POST /api/v1/policy_rules/9/retire",
        { valid_until: "2026-12-31" }
      ],
      ["a rule removed", DELETE, { id: 9 }, "DELETE /api/v1/policy_rules/9"],

      ["what crossed a line", FINDINGS, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/policy_findings?basis=short"],
      [
        "what crossed a view's line or could not be read",
        FINDINGS,
        { portfolio_id: 3, view: 5, status: "breached,undetermined" },
        "GET /api/v1/portfolios/3/policy_findings?view=5&status=breached%2Cundetermined&basis=short"
      ]
    );

    await assertSent(rows);
  });

  // Acceptance criteria:
  // - A version without its line's fields, a line that is a JSON number, a
  //   subject, a measure, a kind, a window or a severity the API does not
  //   have are refused before any request.
  // - A rename takes a name and nothing of the line; the findings are today's.
  it("refuse a line they cannot measure, before any request", async () => {
    const line = { ...VERSIONS["the volatility of 90 days"], severity: "warn" };
    const lineWith = (wrong: Record<string, unknown>) => ({ id: 9, version: { ...line, ...wrong } });

    await assertRefused([
      ["a rule without its line", CREATE, { portfolio_id: 3, rule: { name: "x", version: {} } }, /"subject_type"/],
      ["a line on a portfolio", ADD_VERSION, lineWith({ subject_type: "portfolio" }), /"subject_type"/],
      ["a line on another measure", ADD_VERSION, lineWith({ measure: "sharpe" }), /"measure"/],
      ["a line of another kind", ADD_VERSION, lineWith({ kind: "limit" }), /"kind"/],
      ["a line over another window", ADD_VERSION, lineWith({ window: "1y" }), /"window"/],
      ["a line of another severity", ADD_VERSION, lineWith({ severity: "soft" }), /"severity"/],
      ["a line that is a number", ADD_VERSION, lineWith({ threshold: 15 }), /"threshold"/],
      ["an empty name", RENAME, { id: 9, name: "" }, /"name"/],
      ["a rename that moves the line", RENAME, { id: 9, name: "x", threshold: "12" }, /"threshold"/],
      ["the findings of another day", FINDINGS, { portfolio_id: 3, as_of: "2026-09-01" }, /"as_of"/]
    ]);
  });

  // User story (#831's lesson: agents read descriptions, not pages; ADR-0049
  // §4, §5 and §8):
  // As the agent about to change a rule or to report a finding,
  // I want each tool to say what stays readable, what a re-import leaves
  // alone and what a finding is not,
  // so that no history is split by a rename, and a figure that could not be
  // read is never reported as a pass.
  const says: Says = {
    [ADD_VERSION]: {
      "that an edit adds": /adds a new version/,
      "what stays as it was": /never changed or deleted/
    },
    [RETIRE]: { "what stays": /the rule and all its versions stay readable/ },
    [RENAME]: {
      "that it is no version": [/creates NO version/, /the versions do not change/],
      "what the journal keeps": /the journal keeps the previous name/,
      "that a retired rule takes it": /Allowed on a retired rule/,
      "where a new line goes": /is a new version \(portfolixir\.policy_rules\.add_version\)/
    },
    [FINDINGS]: {
      "what could not be read": /undetermined — the figure could not be read .*NEVER a pass/,
      "that nothing is pushed": /PULL ONLY/,
      "that it proposes nothing": /carries no action/
    }
  };

  for (const tool of [LIST, GET, FINDINGS]) {
    says[tool] = { ...says[tool], "what a re-import leaves": /re-import does not destroy the policy rules/ };
  }

  it("say what an edit keeps and what a finding is not", () => {
    assertSays(says);
  });
});
