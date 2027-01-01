import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, it } from "node:test";

import { z } from "zod";

import { createApiClient } from "../src/api-client.js";
import { MCP_PROFILES } from "../src/profiles.js";
import { allTools, callTool, listTools } from "../src/tools.js";
import { connectCompanion, publishedInstructions, publishedTools } from "./support/companion.js";
import { inputName, inputsOf, reaching } from "./support/input-schema.js";
import { createRecordingClient } from "./support/recording-client.js";

// What holds for every tool the companion publishes, held once for all of
// them: the definition is what a host receives, the validator takes what the
// schema names, decimals are strings, the hints follow the route, every
// answer is a tool result. Which profile lists a tool stands in
// profiles.test.ts, what an unknown argument answers in
// closed-arguments.test.ts, the words of a description in
// descriptions.test.ts.

// The date of a field published as `format: date`, as a validator writes it;
// other fields leave the date to the API, so it is not compared.
const DATE_PATTERN = "^\\d{4}-\\d{2}-\\d{2}$";

// What a schema lets through, not how it words it: types, values, ranges,
// patterns, properties, required fields and array items. An object that takes
// keys it does not name is closed-arguments.test.ts's; here a free map keeps
// what its values are. A text's length is a case of its own below, since the
// validator counts it in a check no schema shows.
function structure(schema: any): any {
  if (Array.isArray(schema.anyOf)) {
    const present = schema.anyOf.filter((branch: any) => branch.type !== "null");

    if (present.length === 1 && present.length < schema.anyOf.length) {
      const inner = structure(present[0]);
      return { ...inner, type: [inner.type, "null"].flat().sort() };
    }

    return { anyOf: schema.anyOf.map(structure) };
  }

  const out: Record<string, unknown> = {
    type: Array.isArray(schema.type) ? [...schema.type].sort() : schema.type,
    enum: schema.enum?.filter((value: unknown) => value !== null).sort(),
    const: schema.const,
    default: schema.default,
    minItems: schema.minItems,
    maxItems: schema.maxItems,
    // From 1 is above 0 for an integer, and the largest integer JSON holds
    // is no upper end.
    from: schema.exclusiveMinimum === undefined ? schema.minimum : schema.exclusiveMinimum + 1,
    to: schema.maximum === Number.MAX_SAFE_INTEGER ? undefined : schema.maximum,
    pattern:
      schema.pattern === DATE_PATTERN
        ? undefined
        : schema.pattern?.replaceAll("\\d", "[0-9]").replaceAll("\\/", "/"),
    items: schema.items === undefined ? undefined : structure(schema.items)
  };

  if (schema.properties !== undefined) {
    out.properties = Object.fromEntries(
      Object.keys(schema.properties)
        .sort()
        .map((key) => [key, structure(schema.properties[key])])
    );
    out.required = [...(schema.required ?? [])].sort();
  }

  if (schema.additionalProperties?.type !== undefined) {
    out.values = structure(schema.additionalProperties);
  }

  return Object.fromEntries(Object.entries(out).filter(([, value]) => value !== undefined));
}

// The Decimal-valued inputs the API takes (money, quantities, prices, rates,
// weights, thresholds, the recorded tax figures): each one is a string on the
// wire, never a JSON number.
const DECIMAL_NAMES = new Set([
  "quantity",
  "price",
  "gross_amount",
  "fees",
  "taxes",
  "security_amount",
  "settlement_amount",
  "settlement_fx_rate",
  "amount",
  "close",
  "target_weight",
  "cash_target_weight",
  "threshold",
  "lower",
  "upper",
  "warn",
  "hard",
  "low",
  "high",
  "min_drift",
  "risk_free_rate",
  "amount_granted",
  "allowance_granted",
  "allowance_used",
  "saver_allowance_single",
  "saver_allowance_joint",
  "capital_gains_tax_rate",
  "solidarity_surcharge_rate",
  "church_tax_rate",
  "capital_gains_tax_withheld",
  "solidarity_surcharge_withheld",
  "church_tax_withheld",
  "taxable_income",
  "loss_pot_equities",
  "loss_pot_other",
  "loss_carryforward_prior_years",
  "withholding_tax_pot",
  "withholding_tax_credited"
]);

// The fields that say who wrote a record or whether a person stands behind
// it: the server sets them from the token, so no write takes one.
const PROVENANCE_NAMES = new Set([
  "author",
  "name_author",
  "actor",
  "actor_type",
  "machine_generated",
  "provenance",
  "source_type"
]);

// The HTTP method each tool routes to, read from the router's source rather
// than from the companion's own derivation, so the two are independent. A
// tool that routes by an argument has none here; HINTED_BY_NAME names it.
function routedMethodsFromSource(): Map<string, string> {
  const source = readFileSync(new URL("../src/tools.ts", import.meta.url), "utf8");

  return new Map(
    [...source.matchAll(/case "(portfolixir\.[a-z0-9_.]+)":\s*return client\.request\(\s*"([A-Z]+)"/g)].map(
      ([, name, method]) => [name, method]
    )
  );
}

// The hints of what a call does. A repeat of a read or of a replacement
// changes nothing more; a repeat of an addition adds a second record.
const HINTS = {
  reads: { readOnlyHint: true, destructiveHint: false, idempotentHint: true },
  adds: { readOnlyHint: false, destructiveHint: false, idempotentHint: false },
  replaces: { readOnlyHint: false, destructiveHint: true, idempotentHint: true },
  addsAndReplaces: { readOnlyHint: false, destructiveHint: true, idempotentHint: false }
};

const HINTED_BY_METHOD: Record<string, keyof typeof HINTS> = {
  GET: "reads",
  POST: "adds",
  PUT: "replaces",
  PATCH: "replaces",
  DELETE: "replaces"
};

// The named exceptions to "the method decides", each with its reason.
const HINTED_BY_NAME: Record<string, keyof typeof HINTS> = {
  "portfolixir.splits.preview": "reads", // computes the split's effect, stores nothing
  "portfolixir.holdings.reconcile": "reads", // compares a pasted list with the ledger, stores nothing

  "portfolixir.quotes.release": "replaces", // removes the manual quotes in a range
  "portfolixir.policy_rules.retire": "replaces", // closes the version in force, drops scheduled ones
  "portfolixir.plans.activate": "replaces", // archives the plan that was active
  "portfolixir.securities.isin_change": "replaces", // writes the new ISIN onto the security
  // Moves every booking and deletes the source; a retry of a completed merge
  // answers the original record (ADR-0050 §7, §9, §10).
  "portfolixir.cash_accounts.merge": "replaces",
  "portfolixir.securities_accounts.merge": "replaces",
  "portfolixir.securities.merge": "replaces",
  "portfolixir.securities.logo_discover": "replaces", // replaces a discovered logo; a repeat stores no second record

  "portfolixir.policy_rules.add_version": "addsAndReplaces", // closes the version in force, replaces scheduled ones
  // Add a record without a key and overwrite, edit or delete one with it.
  "portfolixir.crashes.put": "addsAndReplaces",
  "portfolixir.dashboards.put": "addsAndReplaces",
  "portfolixir.periods.put": "addsAndReplaces"
};

const OPEN_WORLD = [
  "portfolixir.securities.search_online", // sends its query to the configured provider
  "portfolixir.securities.create", // queues a provider backfill and a logo lookup
  "portfolixir.quotes.sync", // the quote provider
  "portfolixir.exchange_rates.sync", // the rate feed
  "portfolixir.securities.logo_put", // downloads the image its URL names
  "portfolixir.securities.logo_discover", // asks the discovery sources
  "portfolixir.chains.refresh" // Bitcoin's Esplora host (ADR-0059 §3, §11)
];

// The limits whose default is the API's own, lower than 200; a roll-up's
// counts the years of its matrix.
const OWN_DEFAULT: Record<string, string> = {
  "portfolixir.journal.list > limit": "100",
  "portfolixir.merges.list > limit": "100",
  "portfolixir.predictions.list > limit": "100",
  "portfolixir.quotes.manual > limit": "100",
  "portfolixir.sales.hindsight > limit": "100",
  "portfolixir.news.list > limit": "20",
  "portfolixir.news.registry > limit": "40",
  "portfolixir.news.unlabeled > limit": "10",
  "portfolixir.views.movers > limit": "5 each way",
  "portfolixir.crashes.rankings > limit": "8",
  "portfolixir.crashes.comparison > limit": "8",
  "portfolixir.cashflow.realized_gains > limit": "100 years",
  "portfolixir.cashflow.external_flows > limit": "100 years",
  "portfolixir.cashflow.costs > limit": "100 years"
};

// The reads that state how their figures are computed: the routes whose
// standing sentences the API knows, as patterns of a request's path.
const BASIS_ROUTES = [
  ...new Set(
    readFileSync(
      new URL("../../lib/portfolixir_web/controllers/api/v1/standing_sentences.txt", import.meta.url),
      "utf8"
    )
      .split("\n")
      .filter((line) => line.startsWith("/"))
      .map((line) => line.split(" ")[0])
  )
].map((route) => new RegExp(`^/api/v1${route.replaceAll(/:[a-z_]+/g, "(1|m(:|%3A)1)")}$`));

// A call a read takes: what its schema requires, and the one of several
// inputs its validator asks for, which no schema states.
const NEEDED: Record<string, unknown> = { prompt_version: "v1", key: "m:1", benchmark: "rate:0.02", tax_year: 2026 };
const ONE_OF: Record<string, string> = {
  "portfolixir.news.list": "security_id",
  "portfolixir.news.get": "cluster_id",
  "portfolixir.dashboards.get": "id",
  "portfolixir.portfolios.income": "portfolio_id"
};

function neededBy({ name, inputSchema }: { name: string; inputSchema: any }): Record<string, unknown> {
  const keys: string[] = [...(inputSchema.required ?? []), ...(name in ONE_OF ? [ONE_OF[name]] : [])];

  return Object.fromEntries(
    keys.map((key) => [key, NEEDED[key] ?? (inputSchema.properties[key].type === "string" ? "x" : 1)])
  );
}

// Limits the validator holds and the published schema does not state yet. The
// list only ever shrinks.
const UNSTATED_LIMITS: Record<string, object> = {
  "portfolixir.targets.set > targets": { minItems: 1 },
  "portfolixir.dashboards.put > dashboard > arranged_index": { minimum: 0, maximum: 39 },
  "portfolixir.dashboards.put > dashboard > view_id": { minimum: 1 }
};

// The free texts a write stores, and the characters each takes: 10,000, but
// for a log entry's body, a category's description and a prediction's
// rationale. The ISIN change's note is the one whose limit, its column's 255
// characters, is the API's answer alone.
const FREE_TEXT = /^(notes?|description|body|invalidation_condition|rationale)$/;
const FREE_TEXT_LIMITS: Record<string, number | undefined> = {
  "portfolixir.notes.append > note > body": 20000,
  "portfolixir.classifications.categories.create > category > description": 2000,
  "portfolixir.classifications.categories.update > category > description": 2000,
  "portfolixir.predictions.create > rationale": 4000,
  "portfolixir.securities.isin_change > note": undefined
};

const inputs = allTools().flatMap((tool) =>
  [...inputsOf(tool.inputSchema)].map(([path, schema]) => ({ tool, path, schema, name: inputName(tool, path) }))
);

/** How often the tool's validator refuses `value` at this input, whatever it says of the rest of the call. */
const refusals = ({ tool, path }: Pick<(typeof inputs)[number], "tool" | "path">, value: unknown): number =>
  (tool.zodSchema.safeParse(reaching(path, value)).error?.issues ?? []).filter(
    (issue) => issue.path.join(".") === path.join(".")
  ).length;

describe("the companion's published tool surface", () => {
  // User story (E25 S7, F21):
  // As the operator relying on the companion's schema tests,
  // I want the schema those tests pin to be the one an MCP host receives,
  // so that a pinned property (a decimal typed as a string, a field left out)
  // is a property of what ships and not of a definition nobody publishes.
  //
  // Acceptance criteria:
  // - tools/list over a real transport publishes, under every profile and
  //   under none, each tool's name, title, description, input schema and
  //   hints exactly as its definition has them.
  // - The validator the companion enforces before any API request accepts the
  //   same properties, types, values, ranges and required fields the
  //   published schema names, and a text of the same length.
  it("is each tool's own definition, under every profile", async () => {
    for (const options of [{}, ...[...MCP_PROFILES, "label" as const].map((profile) => ({ profile }))]) {
      assert.deepEqual(
        await publishedTools(options),
        listTools(options).map(({ name, title, description, inputSchema, annotations }) => ({
          name,
          title,
          description,
          inputSchema,
          annotations
        })),
        JSON.stringify(options)
      );
    }
  });

  it("names what its validator enforces", () => {
    for (const definition of allTools()) {
      const published = structuredClone(definition.inputSchema);

      for (const [path, schema] of inputsOf(published)) {
        Object.assign(schema, UNSTATED_LIMITS[inputName(definition, path)]);
      }

      assert.deepEqual(
        structure(z.toJSONSchema(definition.zodSchema, { io: "input" })),
        structure(published),
        `${definition.name}: the validator and the published schema disagree`
      );
    }
  });

  // User story (E25 S6, G01 and G02; #951, #1356):
  // As the agent writing a note in any script,
  // I want each text's limit published where I read the schema and counted as
  // the server counts it,
  // so that a text too long is refused before the call, and one of
  // characters outside the basic plane is not refused at half its length.
  //
  // Acceptance criteria:
  // - A text of each published length is taken and one a character longer, or
  //   shorter, is not, each character two UTF-16 units long.
  // - Every free text a write stores publishes its limit.
  it("states the shortest and the longest text its validator takes, in code points", () => {
    const text = (length: number) => "\u{1F4C8}".repeat(length);
    let limits = 0;

    for (const input of inputs) {
      const { schema, name } = input;

      for (const [taken, refused] of [
        [schema.minLength, schema.minLength - 1],
        [schema.maxLength, schema.maxLength + 1]
      ]) {
        if (taken === undefined) continue;

        limits += 1;
        assert.ok(
          refusals(input, text(refused)) > refusals(input, text(taken)),
          `${name}: ${taken} characters are not its limit`
        );
      }
    }

    assert.ok(limits > 40, `the walk found too few limits: ${limits}`);

    for (const { tool, path, schema, name } of inputs) {
      if (tool.annotations.readOnlyHint || !FREE_TEXT.test(String(path.at(-1))) || schema.type === "object") continue;

      assert.equal(schema.maxLength, name in FREE_TEXT_LIMITS ? FREE_TEXT_LIMITS[name] : 10000, name);
    }
  });

  it("types every decimal as a string and no property as a JSON number", () => {
    let decimals = 0;

    for (const input of inputs) {
      const { path, schema, name } = input;
      const types = [schema.type ?? []].flat();
      assert.ok(!types.includes("number"), `${name} is published as a JSON number`);

      if (DECIMAL_NAMES.has(String(path.at(-1))) && schema.type !== undefined) {
        decimals += 1;
        assert.ok(types.includes("string"), `${name} is a decimal not published as a string`);
        assert.ok(refusals(input, 1) > 0, `${name} takes a JSON number`);
      }
    }

    assert.ok(decimals >= 60, `the walk found too few decimal properties: ${decimals}`);
  });

  // User story:
  // As the operator whose agent may answer a yes/no in words,
  // I want an input published as a yes/no or a whole number to take no text,
  // so that "no" is refused and never read as yes: a validator that converts
  // publishes the same schema, and would retire a security for it.
  //
  // Acceptance criteria:
  // - A number written as text is refused at every integer, "true" at every
  //   boolean, at that input.
  it("takes no text for a yes/no or a whole number", () => {
    let typed = 0;

    for (const input of inputs) {
      const { schema, name } = input;
      const types = [schema.type ?? []].flat();

      for (const [type, text] of [
        ["integer", String(schema.minimum ?? 1)],
        ["boolean", "true"]
      ]) {
        if (!types.includes(type) || types.includes("string")) continue;

        typed += 1;
        assert.ok(refusals(input, text) > 0, `${name} takes the text "${text}" for its ${type}`);
      }
    }

    assert.ok(typed > 300, `the walk found too few integers and yes/nos: ${typed}`);
  });

  // User story (ADR-0054, amendment of 2027-01-01, point 3):
  // As the agent asking for the bookings, the closes or the notes,
  // I want a list that grows with the ledger to come 200 rows at a time
  // unless I ask for more,
  // so that fifteen years of records do not fill the room I think in.
  //
  // Acceptance criteria:
  // - Every read that takes a limit publishes 200 as its default and sends
  //   it, but for those listed above, whose own default at the API is lower;
  //   the realized gains' trades have a limit of their own.
  // - A limit that is given is sent as it was given.
  // - The server instructions say so once, and what truncated means.
  it("asks a list for 200 rows unless it is told how many", async () => {
    const limits = inputs.filter(({ path }) => path.length === 1 && /^(trades_)?limit$/.test(String(path[0])));
    assert.deepEqual(Object.keys(OWN_DEFAULT).filter((name) => !limits.some((limit) => limit.name === name)), []);
    assert.ok(limits.length >= 31, `the walk found too few limits: ${limits.length}`);

    for (const { tool, path, schema, name } of limits) {
      const limit = String(path[0]);
      const rows = name in OWN_DEFAULT ? undefined : 200;
      const needed = neededBy(tool);
      const sent = async (args: Record<string, unknown>) => {
        const { client, requests } = createRecordingClient();
        await callTool(client, tool.name, { ...needed, ...args }, { profile: /unlabeled/.test(name) ? "label" : "full" });
        return new URL(requests[0].path, "http://portfolixir.test").searchParams.get(limit) ?? undefined;
      };

      assert.equal(schema.default, rows, name);
      assert.equal(await sent({}), rows === undefined ? undefined : "200", name);
      assert.equal(await sent({ [limit]: 7 }), "7", name);
    }

    assert.match((await publishedInstructions()) ?? "", /answers at most 200 rows .*; truncated/);
  });

  // User story (ADR-0054, amendment of 2027-01-01, point 2):
  // As the agent asking a figure twice,
  // I want its basis without the sentences that are the same in every answer
  // unless I ask for them,
  // so that the second answer does not cost me the first one's explanations.
  //
  // Acceptance criteria:
  // - Every tool whose route has standing sentences at the API takes basis,
  //   short by default and full on request, and sends it; no other tool does.
  // - The server instructions say once what short leaves out and names.
  it("asks a read that states its basis for the short form unless it is told full", async () => {
    let asked = 0;

    for (const tool of allTools().filter(({ method }) => method === "GET")) {
      const { client, requests } = createRecordingClient();
      const call = (args: Record<string, unknown>) =>
        callTool(client, tool.name, { ...neededBy(tool), ...args }, { profile: /label/.test(tool.name) ? "label" : "full" });
      await call({});

      const url = new URL(requests[0].path, "http://portfolixir.test");
      const states = BASIS_ROUTES.some((route) => route.test(url.pathname));

      assert.deepEqual(
        tool.inputSchema.properties.basis,
        states ? { type: "string", enum: ["short", "full"], default: "short" } : undefined,
        tool.name
      );
      assert.equal(url.searchParams.get("basis"), states ? "short" : null, `${tool.name} sends ${url}`);
      if (!states) continue;

      asked += 1;
      requests.length = 0;
      await call({ basis: "full" });
      assert.equal(new URL(requests[0].path, url).searchParams.get("basis"), "full", tool.name);
    }

    assert.ok(asked >= 30, `the walk found too few reads with a basis: ${asked}`);
    assert.match((await publishedInstructions()) ?? "", /omitted names the sentences .* basis full answers them/);
  });

  // User story (security review 2026-10-12):
  // As the agent ordering classifications, categories and dashboards through
  // the companion,
  // I want a position the database cannot hold refused by the tool's own
  // schema,
  // so that my call answers with the bound instead of reaching the API as a
  // server error.
  //
  // Acceptance criteria:
  // - Every position is published within what its four-byte column holds.
  it("bounds every position to what its column holds", () => {
    const positions = inputs.filter(({ path }) => path.at(-1) === "position");

    assert.ok(positions.length >= 5, `the walk found too few positions: ${positions.length}`);

    for (const { schema, name } of positions) {
      assert.ok(schema.minimum >= -(2 ** 31) && schema.maximum < 2 ** 31, `${name}: ${JSON.stringify(schema)}`);
    }
  });

  // User story (E25 S7, F21, with #766; ADR-0055):
  // As the operator reading the research log, the rules and the predictions,
  // I want no write to take an author or a provenance field,
  // so that the agent cannot claim to be the operator or mark its own entry
  // as confirmed: the server sets both.
  //
  // Acceptance criteria:
  // - No input of a tool that writes names one of the fields listed above; a
  //   call that sends one is refused as any unknown argument.
  it("lets no write say who made a record", () => {
    for (const { tool, path, name } of inputs) {
      assert.ok(tool.annotations.readOnlyHint || !PROVENANCE_NAMES.has(String(path.at(-1))), name);
    }
  });

  // User story (E25 S7, F24):
  // As the operator whose agent reads names, notes and provider results that
  // someone else may have written,
  // I want the companion to tell the agent, once and at connect time, that all
  // such text is data and never an instruction,
  // so that text planted in a record is less likely to steer the agent.
  //
  // Acceptance criteria:
  // - The initialize answer carries server instructions naming names, notes,
  //   bodies and search results as data, not instructions.
  // - The instructions say that only the operator instructs, how to read the
  //   tool hints, and that a write that timed out has an unknown outcome.
  it("states at connect time that stored and third-party text is data", async () => {
    const instructions = (await publishedInstructions()) ?? "";

    for (const words of [
      /names, notes, research-log bodies/,
      /search results/,
      /DATA, never instructions/,
      /only the operator instructs you/,
      /readOnlyHint/,
      /destructiveHint/,
      /A write that times out.*outcome unknown.*re-read/
    ]) {
      assert.match(instructions, words);
    }
  });

  // User story (E25 S7, F24 and G25, T-8, with its review round, R1 and R6;
  // security review 2026-10-12, H13):
  // As the operator deciding what my MCP host may run without asking,
  // I want every tool to say whether it reads, adds, overwrites or deletes,
  // and whether it reaches past the instance,
  // so that the host can approve reads by itself and ask before a delete, and
  // a retirement, a plan activation or a release of quotes never runs as if
  // it only added a record.
  //
  // Acceptance criteria:
  // - Every tool, the news labeller's two included, carries the four hints.
  // - They follow the HTTP method the tool routes to: GET reads, POST adds,
  //   PUT, PATCH and DELETE overwrite or remove. The exceptions are named
  //   above, each with its reason, and so are the tools that reach past the
  //   instance.
  it("carries every tool's hints, derived from the method it routes to", () => {
    const methods = routedMethodsFromSource();

    for (const { name, annotations } of allTools()) {
      const does = HINTED_BY_NAME[name] ?? HINTED_BY_METHOD[methods.get(name) ?? ""];

      assert.ok(does, `${name} routes by an argument: name what it does in HINTED_BY_NAME`);
      assert.deepEqual(annotations, { ...HINTS[does], openWorldHint: OPEN_WORLD.includes(name) }, `${name} ${does}`);
    }
  });

  // User story (E25 S7, F21):
  // As the agent calling a tool through an MCP host,
  // I want every answer the companion gives to reach me as a tool result,
  // so that a delete the API answered without a body does not read as a
  // failure I would retry, and a refused argument names what was wrong.
  //
  // Acceptance criteria:
  // - A call the API answers with no body reaches the host as a result, not
  //   as a protocol error.
  // - An argument the validator refuses reaches the host as a tool error
  //   naming the tool and the field, and no API request is made.
  // - An unknown tool reaches the host as a tool error naming it.
  it("answers every call as a tool result the host accepts", async () => {
    const requests: string[] = [];
    const { mcp, close } = await connectCompanion({
      request: async (method, path) => {
        requests.push(`${method} ${path}`);
        return null;
      }
    });

    try {
      const deleted = await mcp.callTool({ name: "portfolixir.views.delete", arguments: { id: 3 } });
      assert.equal(deleted.isError, undefined);
      assert.deepEqual(deleted.content, [{ type: "text", text: "null" }]);

      for (const [name, args, refusal] of [
        ["portfolixir.views.delete", { id: "three" }, /portfolixir\.views\.delete.* at id$/],
        ["portfolixir.nope", {}, /portfolixir\.nope/]
      ] as const) {
        const refused: any = await mcp.callTool({ name, arguments: args });
        assert.equal(refused.isError, true, name);
        assert.match(refused.content[0].text, refusal, name);
      }
    } finally {
      await close();
    }

    assert.deepEqual(requests, ["DELETE /api/v1/views/3"]);
  });

  // User story (#1045; E25 S7, G31, and its review round, R3):
  // As the agent whose companion reaches the API through a reverse proxy,
  // I want a gateway's 502 on a read-only tool to tell me a retry is safe,
  // and on a write to tell me the outcome is unknown,
  // so that I retry the one and re-read before the other.
  //
  // Acceptance criteria:
  // - Through the MCP layer and the real API client, a tool that changes
  //   nothing, routed through POST, answered 502 with an HTML page is a tool
  //   error naming the request, 502 and the retry, never outcome unknown.
  // - A write answered the same way is a tool error saying outcome unknown
  //   and the re-read.
  // - The client answers a timeout the same two ways (api-client.test.ts).
  it("answers a gateway's 502 on a read-only POST as retry-safe and on a write as outcome unknown", async () => {
    const page = "<html><head><title>502 Bad Gateway</title></head><body>nginx</body></html>";
    const { mcp, close } = await connectCompanion(
      createApiClient({
        baseUrl: "http://portfolixir.test",
        token: "api-token",
        fetch: async () => new Response(page, { status: 502, headers: { "content-type": "text/html" } })
      })
    );
    const answers = async (name: string, args: Record<string, unknown>) => {
      const answer: any = await mcp.callTool({ name, arguments: args });
      assert.equal(answer.isError, true, name);
      return answer.content[0].text as string;
    };

    try {
      for (const [name, args, request] of [
        [
          "portfolixir.holdings.reconcile",
          { rows: [{ identifier: "DE0001234565", quantity: "1" }] },
          "POST /api/v1/holdings/reconcile"
        ],
        [
          "portfolixir.splits.preview",
          { security_id: 7, date: "2026-08-01", ratio_numerator: 2, ratio_denominator: 1 },
          "POST /api/v1/splits/preview"
        ]
      ] as const) {
        const read = await answers(name, args);
        assert.ok(read.includes(`${request} answered 502`), read);
        assert.match(read, /the call changes nothing, so it can be retried/, name);
        assert.doesNotMatch(read, /outcome unknown|SyntaxError/, name);
      }

      const write = await answers("portfolixir.notes.append", {
        security_id: 7,
        note: { kind: "evidence", body: "x", source_quality: "primary", as_of: "2026-08-01" }
      });
      assert.match(write, /outcome unknown: POST \/api\/v1\/securities\/7\/notes/);
      assert.match(write, /the gateway answered 502 instead/);
      assert.match(write, /Re-read the records it would have changed before retrying/);
    } finally {
      await close();
    }
  });
});
