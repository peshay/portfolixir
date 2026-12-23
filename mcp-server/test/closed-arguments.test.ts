import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { allTools, listTools } from "../src/tools.js";
import { connectCompanion } from "./support/companion.js";
import { inputName, inputsOf, reaching } from "./support/input-schema.js";
import { createRecordingClient } from "./support/recording-client.js";

// A name no tool takes, at any depth.
const STRAY = "zz_not_an_argument";

// The create and update bodies whose published schema names its properties
// and leaves additionalProperties out. The validator closes them like every
// other object: a key such a body does not name is refused. Stating the
// keyword costs 29 bytes of the schema budget a body, which the budget does
// not hold today. The list only ever shrinks: a body that states the keyword
// leaves it, and a new object states the keyword.
const BODIES_WITHOUT_THE_KEYWORD = [
  "portfolixir.buckets.create > bucket",
  "portfolixir.buckets.update > bucket",
  "portfolixir.cash_accounts.create > cash_account",
  "portfolixir.cash_accounts.update > cash_account",
  "portfolixir.classifications.categories.create > category",
  "portfolixir.classifications.categories.update > category",
  "portfolixir.classifications.create > classification",
  "portfolixir.classifications.update > classification",
  "portfolixir.portfolios.create > portfolio",
  "portfolixir.securities.create > security",
  "portfolixir.securities.update > security",
  "portfolixir.securities_accounts.create > securities_account",
  "portfolixir.securities_accounts.update > securities_account",
  "portfolixir.transactions.create > transaction",
  "portfolixir.transactions.update > transaction",
  "portfolixir.views.create > view",
  "portfolixir.views.update > view"
];

// The free maps: objects whose keys are data, so their schema names none.
const FREE_MAPS = [
  "portfolixir.portfolios.risk > asset_class_caps",
  "portfolixir.securities.create > security > attributes",
  "portfolixir.securities.update > security > attributes"
];

const isObject = (schema: any) => schema.properties !== undefined || [schema.type].flat().includes("object");

describe("an argument a tool does not take", () => {
  // User story (security review 2026-11, N-08; architecture review 2026-11,
  // R-098, its closure half; decision D-4):
  // As the operating LLM agent calling a tool,
  // I want an argument the tool does not take refused with its name, before
  // any request,
  // so that a question the tool cannot answer, or a filter or scope it does
  // not know, is never answered by running the call without it, and a
  // misspelled amount never books without it.
  //
  // Acceptance criteria, for every tool the companion declares, the agent's
  // and the news labeller's, and for every object of its input: the input
  // itself, a resource's body, a row of a list, a nested setting:
  // - An unknown key is answered through the server an MCP host talks to as a
  //   tool error naming the tool, the key and the object it stands in, and no
  //   request reaches the API.
  // - The published schema says so (additionalProperties: false); the only
  //   exceptions are the bodies listed above.
  // - The free maps, whose keys are data, are the only objects that take a
  //   key their schema does not name, and they are the three listed above;
  //   each says what its values are.
  it("is refused by every tool at every depth of its input, before any request", async () => {
    const withoutTheKeyword: string[] = [];
    const freeMaps: string[] = [];

    for (const profile of ["full", "label"] as const) {
      const { client, requests } = createRecordingClient();
      const { mcp, close } = await connectCompanion(client, { profile });

      try {
        for (const tool of listTools({ profile })) {
          for (const [path, object] of inputsOf(tool.inputSchema)) {
            if (!isObject(object)) continue;

            const name = inputName(tool, path);
            const answer: any = await mcp.callTool({ name: tool.name, arguments: reaching(path, { [STRAY]: "1" }) });
            const text = String(answer.content[0].text);
            const refusal = `Unrecognized key: "${STRAY}"${path.length > 0 ? ` at ${path.join(".")}` : ""}`;

            if (object.properties === undefined) {
              freeMaps.push(name);
              assert.ok(object.additionalProperties, `${name} does not say what its values are`);
              assert.ok(!text.includes(refusal), `${name} is a free map and refuses a key`);
              continue;
            }

            if (object.additionalProperties === undefined) withoutTheKeyword.push(name);
            else assert.equal(object.additionalProperties, false, `${name}: its schema is not closed`);

            assert.equal(answer.isError, true, `${name} takes an argument it does not name`);
            assert.ok(text.includes(`Invalid arguments for tool ${tool.name}: `), `${name}: ${text}`);
            assert.ok(text.includes(refusal), `${name}: ${text}`);
            assert.deepEqual(requests, [], `${name}: a request was made`);
          }
        }
      } finally {
        await close();
      }
    }

    assert.deepEqual(withoutTheKeyword.sort(), BODIES_WITHOUT_THE_KEYWORD);
    assert.deepEqual(freeMaps.sort(), FREE_MAPS);
  });

  // User story (security review 2026-11, N-08; decision D-4):
  // As the operating LLM agent that learned dry_run on the three cascading
  // deletes and a view named view_id on the rule and snapshot tools,
  // I want a tool that takes neither to say so,
  // so that I never read a delete's or a plan write's answer as the answer
  // to the question I asked.
  //
  // Acceptance criteria:
  // - The deletes listed here are the only tools that take dry_run, and the
  //   target tools, which name the view `view`, take no view_id; any other
  //   delete, release or plan write refuses them as any unknown key.
  it("is dry_run on a write that has no preview, and view_id on a target", () => {
    const taking = (key: string) =>
      allTools()
        .filter((tool) => [...inputsOf(tool.inputSchema)].some(([path]) => path.at(-1) === key))
        .map((tool) => tool.name)
        .sort();

    assert.deepEqual(taking("dry_run"), [
      "portfolixir.classifications.categories.delete",
      "portfolixir.classifications.delete",
      "portfolixir.dashboards.delete",
      "portfolixir.views.delete"
    ]);
    assert.deepEqual(taking("view_id").filter((name) => /target/.test(name)), []);
  });

  // Acceptance criteria:
  // - A free map keeps taking keys its schema does not name: a security's
  //   attributes reach the API as they were sent.
  it("is any key but a free map's, which reaches the API as it was sent", async () => {
    const { client, requests } = createRecordingClient();
    const { mcp, close } = await connectCompanion(client);
    const security = { attributes: { region: "synthetic", [STRAY]: "kept" } };

    try {
      await mcp.callTool({ name: "portfolixir.securities.update", arguments: { id: 7, security } });
    } finally {
      await close();
    }

    assert.deepEqual(requests.map((request) => request.body), [{ security }]);
  });
});
