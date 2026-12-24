import assert from "node:assert/strict";

import { allTools, callTool, type ToolPolicy, type ToolResult } from "../../src/tools.js";
import { createRecordingClient } from "./recording-client.js";

export type Args = Record<string, unknown>;

/** A call and the one request it makes: what it is, the tool, its arguments, "METHOD path" and the body. */
export type SentRow = [what: string, tool: string, args: Args, request: string, body?: unknown];

/** A call refused before any request: what it is, the tool, its arguments and what the refusal says. */
export type RefusedRow = [what: string, tool: string, args: Args, refusal: RegExp];

/** What a text says: what the agent learns from it, and the words that say it. */
export type Words = Record<string, RegExp | string | ReadonlyArray<RegExp | string>>;

/**
 * What a description says, by the tool, or by the input whose own it is
 * ("portfolixir.notes.append > note > as_of").
 */
export type Says = Record<string, Words>;

/** Each row's call makes its request and no other, and hands the API's answer on as it came. */
export async function assertSent(rows: readonly SentRow[], policy: ToolPolicy = {}): Promise<void> {
  for (const [what, tool, args, request, body] of rows) {
    const data = { answers: what, amount: "1.50", none: null };
    const { client, requests } = createRecordingClient({ data });
    let result: ToolResult | undefined;

    await assert.doesNotReject(async () => void (result = await callTool(client, tool, args, policy)), what);
    assert.deepEqual(
      requests.map((sent) => [`${sent.method} ${sent.path}`, sent.body]),
      [[request, body]],
      what
    );
    assert.deepEqual(result?.structuredContent, { data }, `${what}: the API's answer`);
    assert.deepEqual(JSON.parse(result?.content[0].text ?? ""), { data }, `${what}: the API's answer as text`);
  }
}

/** Each row's call is refused as the row says, and makes no request. */
export async function assertRefused(rows: readonly RefusedRow[], policy: ToolPolicy = {}): Promise<void> {
  for (const [what, tool, args, refusal] of rows) {
    const { client, requests } = createRecordingClient();

    await assert.rejects(callTool(client, tool, args, policy), refusal, `${what}: refused with ${refusal}`);
    assert.deepEqual(requests, [], `${what}: no request is made`);
  }
}

/** What a tool publishes for one of its inputs: "portfolixir.quotes.upsert > quotes > [] > close". */
export function input(name: string): any {
  const [tool, ...path] = name.split(" > ");
  const schema = path.reduce<any>(
    (inner, step) => (step === "[]" ? inner?.items : inner?.properties?.[step]),
    allTools().find((candidate) => candidate.name === tool)?.inputSchema
  );

  assert.ok(schema, `no tool publishes ${name}`);
  return schema;
}

/** The description of a tool, whichever profile lists it, or of the input a name gives. */
export function description(name: string): string {
  if (name.includes(" > ")) return input(name).description ?? "";

  const tool = allTools().find((candidate) => candidate.name === name);
  assert.ok(tool, `no tool is named ${name}`);
  return tool.description;
}

/** The text says each of its rows, a string word for word. */
export function assertWords(name: string, text: string | undefined, words: Words): void {
  for (const [what, says] of Object.entries(words)) {
    for (const said of [says].flat()) {
      const found = typeof said === "string" ? text?.includes(said) : said.test(text ?? "");
      assert.ok(found, `${name} says ${what}: ${said}`);
    }
  }
}

/** Each description says each of its rows. */
export function assertSays(says: Says): void {
  for (const [name, words] of Object.entries(says)) {
    assertWords(name, description(name), words);
  }
}
