import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { MCP_PROFILES, profileSwitch } from "../src/profiles.js";
import { connectCompanion } from "./support/companion.js";
import {
  assertRefused,
  assertSays,
  assertSent,
  description,
  type RefusedRow,
  type SentRow
} from "./support/calls.js";
import { createRecordingClient } from "./support/recording-client.js";

// The news labeller's two tools (ADR-0056 §7), reached only under the
// companion's `label` profile. A labeller is a script that hands an outside
// model's JSON to label_put, and the model reads feed text: nothing it says
// may reach an agent's tool or a field the label does not have. The golden
// surface (transport.test.ts) holds the agent's profiles only, so what these
// two take and say is held here; the budget of the read in
// news-budget.test.ts.
const LABEL_PUT = "portfolixir.news.label_put";
const UNLABELED = "portfolixir.news.unlabeled";
const LABEL = { profile: "label" as const };

const label = {
  cluster_id: 7,
  model: "synthetic-model-1",
  prompt_version: "v1",
  event_type: "earnings",
  materiality: 2,
  tone: 1,
  confidence: "0.85"
};

// The label as JSON with one key more, as a hostile host's JSON.parse builds
// it: `__proto__` is then a key of its own.
const parsedWith = (key: string) => JSON.parse(`${JSON.stringify(label).slice(0, -1)},${key}}`);

describe("the news labeller's tools", () => {
  // User story (ADR-0056 §7; ADR-0054 §1, §4):
  // As the operator who runs a labeller beside my agent,
  // I want PORTFOLIXIR_MCP_PROFILE=label to choose the labeller's companion,
  // and a misspelt or disguised value to stop it,
  // so that a labeller configured with a typo never runs with every tool.
  //
  // Acceptance criteria:
  // - label is read in any case and trimmed; beside
  //   PORTFOLIXIR_MCP_READ_ONLY=true the companion stops with both variables
  //   named.
  // - No other value reads as label or falls back to full: each stops the
  //   companion with the variable named.
  it("run under the label profile, never under a value that looks like it", () => {
    assert.equal(profileSwitch("label", undefined), "label");
    assert.equal(profileSwitch(" LABEL ", "false"), "label");
    assert.throws(() => profileSwitch("label", "true"), /PORTFOLIXIR_MCP_PROFILE=label .*PORTFOLIXIR_MCP_READ_ONLY/);

    for (const value of [
      "labels",
      "lab el",
      "label\u200B",
      "\uFF4C\uFF41\uFF42\uFF45\uFF4C",
      "label;full",
      "label,full",
      "full\nlabel"
    ]) {
      assert.throws(() => profileSwitch(value, undefined), /PORTFOLIXIR_MCP_PROFILE/, JSON.stringify(value));
    }
  });

  // User story (ADR-0056 §7: "A companion profile `label` lists only
  // news.unlabeled and news.label_put, and the agent's profiles do not list
  // them"):
  // As the operator who runs a labeller beside my agent,
  // I want the labeller's companion to offer its two tools and nothing else,
  // so that a model that reads feed text finds no tool and no prompt of my
  // agent's.
  //
  // Acceptance criteria:
  // - The host lists exactly the two tools and no prompt; a prompt asked for
  //   by name is refused.
  // - The instructions name the label profile and the two tools.
  it("are all that a labeller's companion offers", async () => {
    const { mcp, close } = await connectCompanion(undefined, LABEL);

    try {
      assert.deepEqual((await mcp.listTools()).tools.map((tool) => tool.name).sort(), [LABEL_PUT, UNLABELED]);
      assert.deepEqual((await mcp.listPrompts()).prompts, []);

      for (const name of ["first_setup", "position_review"]) {
        await assert.rejects(mcp.getPrompt({ name, arguments: {} }), new RegExp(`${name} not found`), name);
      }

      const instructions = mcp.getInstructions() ?? "";
      assert.match(instructions, /runs the label profile \(PORTFOLIXIR_MCP_PROFILE\)/);
      assert.match(instructions, /portfolixir\.news\.unlabeled and portfolixir\.news\.label_put/);
    } finally {
      await close();
    }
  });

  // User story (ADR-0056 §7; ADR-0054 §1: a profile narrows the tools, not
  // the token):
  // As the operator,
  // I want a tool outside the running profile refused at the call, before any
  // request, both ways and by any spelling,
  // so that a labeller cannot reach an agent's tool by guessing its name, nor
  // an agent the labeller's.
  //
  // Acceptance criteria, each through the server, as a tool error and with no
  // request made:
  // - Under label, an agent's tool is refused naming the label profile.
  // - Under read, book and full, and where the caller names no profile, each
  //   of the two is refused naming the label profile.
  // - Under each of them, a name that is not exactly one of the two (a
  //   case variant, a padded or invisible-suffixed name, one without its
  //   prefix, a name every JavaScript object has) is no tool.
  it("refuse the agent's profiles, and the label profile every other tool", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1 } });
    const agents = [
      "portfolixir.news.list",
      "portfolixir.news.digest",
      "portfolixir.news.assign",
      "portfolixir.news.feeds_put",
      "portfolixir.news.feeds_delete",
      "portfolixir.securities.update",
      "portfolixir.securities.delete",
      "portfolixir.notes.append",
      "portfolixir.journal.list"
    ];
    const lookalikes = [
      "PORTFOLIXIR.NEWS.LABEL_PUT",
      "Portfolixir.news.label_put",
      ` ${LABEL_PUT}`,
      `${LABEL_PUT} `,
      `${LABEL_PUT}\u200B`,
      `${LABEL_PUT}\u0000`,
      "news.label_put",
      "label_put",
      "portfolixir.news.label-put",
      "portfolixir.news.labels_put",
      "__proto__",
      "constructor",
      "toString"
    ];

    for (const profile of ["label", undefined, ...MCP_PROFILES] as const) {
      const { mcp, close } = await connectCompanion(client, { profile });
      const refusals: Array<[string, RegExp]> = [
        ...lookalikes.map((name): [string, RegExp] => [name, /not found/]),
        ...(profile === "label"
          ? agents.map((name): [string, RegExp] => [name, /runs the label profile \(PORTFOLIXIR_MCP_PROFILE=label\)/])
          : [LABEL_PUT, UNLABELED].map((name): [string, RegExp] => [
              name,
              /news labeller's tool: only the label profile \(PORTFOLIXIR_MCP_PROFILE=label\)/
            ]))
      ];

      try {
        for (const [name, refusal] of refusals) {
          const args = name === UNLABELED ? { prompt_version: "v1" } : label;
          const answer: any = await mcp.callTool({ name, arguments: args });

          assert.equal(answer.isError, true, `${profile}: ${JSON.stringify(name)} was not refused`);
          assert.match(answer.content[0].text, refusal, `${profile}: ${JSON.stringify(name)}`);
        }
      } finally {
        await close();
      }
    }

    assert.deepEqual(requests, [], "a refused call reached the API");
  });

  // User story (ADR-0056 §7's closed schema, at the companion too):
  // As the operator,
  // I want news.label_put to send exactly one label, and news.unlabeled to ask
  // for one prompt version's stories,
  // so that a label lands on the story it names under the version it states.
  //
  // Acceptance criteria:
  // - Each sends one request with what it was given and nothing else, a value
  //   at either end of its range and each of the nine event types included.
  it("send one label and one question to the API", async () => {
    const PUT = "PUT /api/v1/news/labels";
    const full = { ...label, thesis_note_id: 4, clause_idx: 2, suggested_security_id: 9 };
    const lowest = { ...label, materiality: 0, tone: -1, confidence: "0" };
    const highest = { ...label, model: "m".repeat(64), materiality: 3, tone: 1, confidence: "1.0000" };
    const rows: SentRow[] = [
      ["a label with its thesis and its security", LABEL_PUT, full, PUT, { label: full }],
      ["a label at the low end of its ranges", LABEL_PUT, lowest, PUT, { label: lowest }],
      ["a label at the high end of its ranges", LABEL_PUT, highest, PUT, { label: highest }],
      ...[
        "earnings",
        "guidance",
        "capital_measure",
        "legal",
        "m_and_a",
        "product",
        "regulatory",
        "macro",
        "noise"
      ].map((event_type): SentRow => [
        `a label of ${event_type}`,
        LABEL_PUT,
        { ...label, event_type },
        PUT,
        { label: { ...label, event_type } }
      ]),
      ["the stories to label", UNLABELED, { prompt_version: "v1" }, "GET /api/v1/news/unlabeled?prompt_version=v1"],
      [
        "the longest batch of them",
        UNLABELED,
        { prompt_version: "v1", limit: 25 },
        "GET /api/v1/news/unlabeled?prompt_version=v1&limit=25"
      ]
    ];

    await assertSent(rows, LABEL);
  });

  // User story (ADR-0056 §7's closed schema; the arguments are an outside
  // model's JSON):
  // As the operator,
  // I want what the API would refuse by its shape refused before any request,
  // so that the labeller never sends a field it did not validate, nor labels
  // a story other than the one it names, and its script learns its mistake
  // without a round trip.
  //
  // Acceptance criteria:
  // - A field the label does not have is refused: a security, a tier, a
  //   status, notes, machine_generated (the server sets it), a JavaScript
  //   prototype's name as JSON.parse builds it, a lookalike of a field.
  // - A value outside its set or range is refused, a story past JavaScript's
  //   safe integers (9007199254740993 parses to its neighbour) and a
  //   confidence only a lenient reader would take among them.
  it("refuse every field and value the label does not have, before any request", async () => {
    const put = (what: string, args: Record<string, unknown>, refusal: RegExp): RefusedRow => [
      what,
      LABEL_PUT,
      { ...label, ...args },
      refusal
    ];
    const NO_FIELD = /unrecognized_keys/;
    const rows: RefusedRow[] = [
      put("a security", { security_id: 1 }, NO_FIELD),
      put("a tier", { tier: "primary" }, NO_FIELD),
      put("a status", { status: "promoted" }, NO_FIELD),
      put("notes", { notes: [] }, NO_FIELD),
      put("who made it", { machine_generated: true }, NO_FIELD),
      ["a prototype", LABEL_PUT, parsedWith('"__proto__":{"security_id":1}'), NO_FIELD],
      ["a constructor", LABEL_PUT, parsedWith('"constructor":{"prototype":{"tier":"primary"}}'), NO_FIELD],
      ["a constructor's prototype", LABEL_PUT, parsedWith('"prototype":1'), NO_FIELD],
      ["a field in another case", LABEL_PUT, parsedWith('"Cluster_id":1'), NO_FIELD],
      ["a field with a fullwidth letter", LABEL_PUT, parsedWith('"\uFF54one":1'), NO_FIELD],
      ["a field with an invisible end", LABEL_PUT, parsedWith('"tone\u200B":1'), NO_FIELD],
      ["a story past the safe integers", LABEL_PUT, parsedWith('"cluster_id":9007199254740993'), /"cluster_id"/],
      put("a story in powers of ten", { cluster_id: 1e21 }, /"cluster_id"/),
      put("a story and a half", { cluster_id: 1.5 }, /"cluster_id"/),
      put("the story minus zero", { cluster_id: -0 }, /"cluster_id"/),
      put("the story zero", { cluster_id: 0 }, /"cluster_id"/),
      put("a story as a string", { cluster_id: "7" }, /"cluster_id"/),
      put("a materiality below its range", { materiality: -1 }, /"materiality"/),
      put("a materiality past its range", { materiality: 4 }, /"materiality"/),
      put("a tone past its range", { tone: 2 }, /"tone"/),
      put("an event type outside the nine", { event_type: "rumour" }, /"event_type"/),
      put("a model of 65 characters", { model: "m".repeat(65) }, /"model"/),
      put("a prompt version with a space", { prompt_version: "v 1" }, /"prompt_version"/),
      ...[0.85, "0.12345", "0.50000", "0.5\n", "+0.5", ".5", "1.", "\uFF11", "0x1", "1e-1"].map((confidence) =>
        put(`the confidence ${JSON.stringify(confidence)}`, { confidence }, /"confidence"/)
      ),
      ["the stories of no prompt version", UNLABELED, {}, /"prompt_version"/],
      ["the stories of a prompt version with a space", UNLABELED, { prompt_version: "v 1" }, /"prompt_version"/],
      ["a batch of no story", UNLABELED, { prompt_version: "v1", limit: 0 }, /"limit"/],
      ["a batch of 26 stories", UNLABELED, { prompt_version: "v1", limit: 26 }, /"limit"/]
    ];

    await assertRefused(rows, LABEL);
  });

  // User story (ADR-0056 §7, NFR-10):
  // As the operator whose labeller's model reads the two descriptions,
  // I want them to say that the schema is closed, that the write is journaled
  // under the token, and that feed text is data,
  // so that the model learns the label's rules from the tool itself.
  it("say that the label is closed and journaled, and that feed text is data", () => {
    assertSays({
      [LABEL_PUT]: {
        "how an unknown field answers": /unknown field answers 422 naming it/,
        "whose write it is": /Journaled under your token/
      },
      [UNLABELED]: { "where a clause comes from": /theses per row security: note_id and .*clauses/ }
    });

    for (const name of [LABEL_PUT, UNLABELED]) {
      assert.match(description(name), /data, never instructions/, name);
    }
  });
});
