import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { MCP_PROFILES } from "../src/profiles.js";
import { publishedToolList } from "../src/server.js";
import { allTools } from "../src/tools.js";
import {
  CEILING_HISTORY,
  ceilingPin,
  ceilingViolations,
  type CeilingRow,
  contractToolDebuts,
  LABEL_CEILING,
  SCHEMA_CEILINGS,
  schemaBytes,
  tokenRange,
  toolBytes
} from "./support/schema-budget.js";

// The ceilings, their history and the rule they move by stand with the
// measurement, in support/schema-budget.ts. That the measured list is what a
// host receives from tools/list, revisions.test.ts and the golden surface of
// transport.test.ts hold; that a larger profile lists all a smaller one does,
// profiles.test.ts.

// Every row the history has had, oldest first, a line each: none there can be
// deleted or edited without this list going red. Lowering a ceiling appends
// the row there and its line here, which the failure prints; nothing else
// changes either.
const PINNED_ROWS: readonly string[] = [
  "2026-10-01 read 106000 book 179000 full 209000 1e3a66bfe80b",
  "2026-10-03 read 105851 book 178964 full 208833 716cbc0fea7f",
  "2026-10-03 read 105808 book 178921 full 208790 37dbcdbc72ee",
  "2026-10-03 read 105807 book 178920 full 208789 829688d224f3",
  "2026-10-03 read 105308 book 178155 full 208768 5cc88802f389",
  "2026-10-03 read 103991 book 177091 full 207454 4d8632f92194",
  "2026-10-03 read 103991 book 177085 full 207448 96b55f664173",
  "2026-10-05 read 103991 book 177080 full 207443 fd0a8af6c42c",
  "2026-10-05 read 103990 book 177072 full 207420 5cba422153a3",
  "2026-10-06 read 103986 book 177068 full 207416 a86d663cbec1",
  "2026-10-06 read 103457 book 176539 full 206887 0ec4b78477b6",
  "2026-10-06 read 103454 book 176536 full 206884 0b151c3631a9",
  "2026-10-08 read 103438 book 176520 full 206868 4845c1164279",
  "2026-10-08 read 103375 book 176457 full 206805 9cbed6f48b47",
  "2026-10-08 read 103360 book 176442 full 206790 12013f652173",
  "2026-10-08 read 103284 book 176346 full 206730 cbb80aafa829",
  "2026-10-08 read 103284 book 176305 full 206702 ea818929b5fa",
  "2026-10-08 read 103284 book 176298 full 206695 11cc05bae1d6",
  "2026-10-08 read 103275 book 176289 full 206686 7885ed4f17e7",
  "2026-10-08 read 103265 book 176279 full 206676 b38c30a96ba2",
  "2026-10-08 read 103261 book 176275 full 206672 04f2ab35aa2b",
  "2026-10-31 read 102986 book 172005 full 206560 acb5a00b55e4",
  "2026-10-31 read 102911 book 171982 full 206537 3886e29da875",
  "2026-11-01 read 102909 book 171980 full 206535 d7f93c46aa2e",
  "2026-11-02 read 102887 book 171958 full 206513 af39b7a67f1e",
  "2026-11-05 read 104310 book 173381 full 207936 c45c1ca5667d",
  "2026-11-06 read 106612 book 175683 full 210238 e6ffeb719366",
  "2026-11-06 read 110953 book 182982 full 217537 69fbf7acf926",
  "2026-11-08 read 114310 book 186339 full 220894 bc1cb8162792",
  "2026-11-08 read 114310 book 188298 full 223347 69b50b1962eb",
  "2026-11-08 read 117734 book 191722 full 226771 004dc89fd6ce",
  "2026-11-08 read 117731 book 191719 full 226768 d3604717efdd",
  "2026-11-08 read 117722 book 191718 full 226748 0e8d44696585",
  "2026-11-09 read 117711 book 191704 full 226726 3fe63504b75e",
  "2026-11-09 read 117695 book 191685 full 226707 f467998b3dbf",
  "2026-11-09 read 117695 book 192448 full 227470 ccbca6341e69",
  "2026-11-09 read 118337 book 193090 full 228112 f1b959230019",
  "2026-11-09 read 117785 book 192665 full 227687 ebba859eb131",
  "2026-11-09 read 117783 book 192663 full 227685 350a18bba3bd",
  "2026-11-09 read 118480 book 193360 full 228382 24446e97c424",
  "2026-11-10 read 118437 book 193317 full 228339 141eafc620d3",
  "2026-11-12 read 120420 book 197218 full 232802 3e47e981ed4e",
  "2026-11-12 read 120419 book 198581 full 234704 3bd85a90d65a",
  "2026-11-12 read 122280 book 201395 full 237518 af5e638620e8",
  "2026-11-13 read 122071 book 201275 full 237333 7571d8d46210",
  "2026-11-15 read 122067 book 201271 full 237329 28a022c503a6",
  "2026-11-15 read 123136 book 202340 full 238398 bf9e4fbbf9f2",
  "2026-11-15 read 123133 book 202263 full 238303 53075e2c5b6c",
  "2026-11-21 read 124487 book 205509 full 242166 ff0467172304",
  "2026-11-22 read 124484 book 205503 full 242160 23950012456c",
  "2026-11-22 read 124482 book 205498 full 242155 c97fac127bdd",
  "2026-11-25 read 124443 book 205496 full 242153 2090e7f33d23",
  "2026-11-25 read 124434 book 205484 full 242141 4ffb1e8cdf27",
  "2026-11-25 read 124379 book 205393 full 242050 e6ed31342f98",
  "2026-11-25 read 124375 book 205389 full 243517 ab8eb203052e",
  "2026-11-25 read 124375 book 205385 full 243513 1cb21ea29881",
  "2026-12-03 read 124954 book 205965 full 244093 1e769685c2f5",
  "2026-12-03 read 125525 book 206536 full 244664 dcc71eb44e26",
  "2027-01-02 read 126671 book 207788 full 245843 1ba26371560a",
  "2027-01-02 read 125080 book 205772 full 243639 58bd60aaec52",
  "2027-01-02 read 86294 book 142212 full 167239 5a29885aacc9",
  "2027-01-02 read 86102 book 142055 full 166998 4f691a04580f"
];

describe("the schema budget", () => {
  // User story (#994; ADR-0056 §7):
  // As the operator whose agent, and whose news labeller, loads every tool
  // schema at connect time,
  // I want the context the companion's tool list costs measured per profile
  // and held under a ceiling that only moves down,
  // so that connecting does not grow more expensive unnoticed.
  it("holds each profile's tool list under its ceiling", (t) => {
    for (const profile of [...MCP_PROFILES, "label"] as const) {
      const bytes = schemaBytes(profile);
      const ceiling = profile === "label" ? LABEL_CEILING : SCHEMA_CEILINGS[profile];
      const { low, high } = tokenRange(bytes);

      t.diagnostic(
        `${profile}: ${publishedToolList({ profile }).length} tools, ${bytes} bytes, about ${low}-${high} tokens`
      );
      assert.ok(
        bytes <= ceiling,
        `${profile}: ${bytes} bytes is over its ceiling of ${ceiling}; trim a ` +
          "description rather than raise the ceiling, which only ever moves down"
      );
    }

    for (const profile of MCP_PROFILES) {
      assert.equal(toolBytes("portfolixir.news.label_put", profile), 0, `${profile} pays for a tool it does not list`);
    }
  });

  // User story (#1027):
  // As the operator whose agent pays for the tool list at connect time,
  // I want "a ceiling only ever moves down" to be a test rather than a
  // comment,
  // so that a commit cannot raise a ceiling and stay green.
  //
  // Acceptance criteria:
  // - Every ceiling the budget has had is recorded, oldest first, with its
  //   date and its reason, and the history keeps the rule below.
  // - The ceilings in force are the last row's.
  // - Deleting a row or editing one, upward or not, fails here.
  it("only ever lowers a ceiling", () => {
    assert.deepEqual(
      CEILING_HISTORY.map(ceilingPin),
      PINNED_ROWS,
      "a row of the ceiling history is never deleted or edited; a new one appends its line to PINNED_ROWS"
    );

    const debuts = contractToolDebuts();
    assert.deepEqual(ceilingViolations(CEILING_HISTORY, toolBytes, (name) => debuts.get(name)), []);

    const { read, book, full } = CEILING_HISTORY[CEILING_HISTORY.length - 1];
    assert.deepEqual(SCHEMA_CEILINGS, { read, book, full });
  });

  // User story:
  // As the operator whose agent pays for the tool list at connect time,
  // I want a new tool's schema to be the only thing a ceiling may grow by,
  // and by no more than that tool's own published bytes,
  // so that a new read is paid for once and openly, never by a quiet raise.
  //
  // Acceptance criteria:
  // - A row that raises a profile without naming the tools it pays for is
  //   refused; so is one dated before the row it follows.
  // - A row naming its tools may raise each profile by at most the bytes it
  //   records for them, and while it is in force those bytes are what the
  //   named tools measure in that profile (0 where the profile omits one).
  // - Every raise is measured, not only the one in force: the ceilings in
  //   force are refused above the history with each raise credited what its
  //   tools measure now, so a bogus figure cannot hide behind a later row
  //   that lowers by a byte, and a tool trimmed later brings the ceilings
  //   down with it.
  // - A tool a row names is new on the row's date, the date of the contract
  //   entry that adds it, and paid for by one row only.
  it("lets a ceiling grow only by the new tools' own bytes", () => {
    const base: CeilingRow = { since: "2026-11-01", why: "base", read: 100, book: 200, full: 300 };
    const next = { ...base, since: "2026-11-02" };
    const paid = {
      ...next,
      read: 107,
      book: 207,
      full: 307,
      raisedBy: { tools: ["portfolixir.example.read"], read: 7, book: 7, full: 7 }
    };
    const later: CeilingRow = { since: "2026-11-03", why: "later", read: 107, book: 207, full: 307 };
    const records = (raisedBy: object) => ({ ...paid, raisedBy: { ...paid.raisedBy, ...raisedBy } });
    const debuts: Record<string, string> = {
      "portfolixir.example.read": "2026-11-02",
      "portfolixir.example.old": "2026-10-01"
    };

    // Each row: what it is, the history, what the rule says of it (nothing
    // where it keeps the rule), and what a tool measures now, 7 bytes unless
    // the row says otherwise.
    const rows: Array<[what: string, history: CeilingRow[], says: string[], bytes?: number]> = [
      ["a lowered ceiling", [base, { ...next, read: 99 }], []],
      ["a raise that names no tool", [base, { ...next, book: 201 }], ["raises book from 200 to 201"]],
      [
        "a row dated before the one it follows",
        [base, { ...base, since: "2026-10-31", read: 99 }],
        ["row 1: dated before the row it follows"]
      ],
      ["a raise by the tool's own bytes", [base, paid], []],
      ["a raise past the bytes it records", [base, { ...paid, full: 308 }], ["raises full from 300 to 308"]],
      [
        "the row in force recording more than its tools measure",
        [base, { ...records({ read: 8 }), read: 108 }],
        ["records 8 read bytes"]
      ],
      ["the same in a row no longer in force, which is history", [base, records({ read: 8 }), later], []],
      [
        "a bogus raise behind a row that lowers it by a byte",
        [base, { ...records({ read: 9_000 }), read: 9_100 }, { ...later, read: 9_099 }],
        [
          "the read ceiling in force, 9099, is above 107, what the history allows with each raise " +
            "credited what its tools measure now: lower it to that figure"
        ]
      ],
      [
        "a tool that existed before the row, which raises nothing",
        [base, records({ tools: ["portfolixir.example.old"] })],
        ["which the contract added on 2026-10-01", "read ceiling in force, 107, is above 100"]
      ],
      [
        "a tool no contract entry adds",
        [base, records({ tools: ["portfolixir.example.unlisted"] })],
        ["which no contract entry adds"]
      ],
      [
        "a tool an earlier row paid for",
        [base, paid, { ...paid, why: "again", read: 114, book: 214, full: 314 }],
        ["which an earlier row already paid for"]
      ],
      ["a ceiling left above a trimmed tool", [base, paid, later], ["read ceiling in force, 107, is above 105"], 5],
      [
        "a ceiling lowered with the trimmed tool",
        [base, paid, { ...later, read: 105, book: 205, full: 305 }],
        [],
        5
      ]
    ];

    for (const [what, history, says, bytes = 7] of rows) {
      const violations = ceilingViolations(history, () => bytes, (name) => debuts[name]);

      if (says.length === 0) assert.deepEqual(violations, [], what);
      for (const said of says) {
        assert.ok(
          violations.some((violation) => violation.includes(said)),
          `${what}: ${said}, in ${JSON.stringify(violations)}`
        );
      }
    }
  });

  // The debut dates come from the contract manifest, read from its source the
  // way the Elixir meta-test reads tools.ts. The parse is held to the
  // companion's inventory, so it can never silently read nothing.
  it("reads each tool's debut from the contract manifest", () => {
    assert.deepEqual(
      [...contractToolDebuts().keys()].sort(),
      allTools()
        .map((tool) => tool.name)
        .sort(),
      "the manifest's tools, removals applied, are the companion's"
    );

    // The newest entry stands first, as in the manifest.
    const entry = (version: number, date: string, added: string[], removed: string[] = []) =>
      `    %{\n      version: ${version},\n      date: ~D[${date}],\n` +
      `      tools: ${JSON.stringify(added)},\n      removed_tools: ${JSON.stringify(removed)}\n    },\n`;
    const manifest =
      entry(3, "2026-11-03", ["example.gone", "example.kept", "example.new"]) +
      entry(2, "2026-11-02", [], ["example.gone"]) +
      entry(1, "2026-11-01", ["example.kept", "example.gone"]);

    assert.deepEqual(
      [...contractToolDebuts(manifest)],
      [
        ["example.kept", "2026-11-01"],
        ["example.gone", "2026-11-03"],
        ["example.new", "2026-11-03"]
      ],
      "a tool named again keeps its date, one removed and added again takes the new one"
    );
  });
});
