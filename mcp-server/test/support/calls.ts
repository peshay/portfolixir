import assert from "node:assert/strict";

import { allTools, callTool, type ToolPolicy } from "../../src/tools.js";
import { createRecordingClient } from "./recording-client.js";

export type Args = Record<string, unknown>;

/** A call and the one request it makes: what it is, the tool, its arguments, "METHOD path" and the body. */
export type SentRow = [what: string, tool: string, args: Args, request: string, body?: unknown];

/** A call refused before any request: what it is, the tool, its arguments and what the refusal says. */
export type RefusedRow = [what: string, tool: string, args: Args, refusal: RegExp];

/** What a tool's description says, by tool: what the agent learns from it, and the words that say it. */
export type Says = Record<string, Record<string, RegExp>>;

/** Each row's call makes its request and no other. */
export async function assertSent(rows: readonly SentRow[], policy: ToolPolicy = {}): Promise<void> {
  for (const [what, tool, args, request, body] of rows) {
    const { client, requests } = createRecordingClient();

    await assert.doesNotReject(callTool(client, tool, args, policy), what);
    assert.deepEqual(
      requests.map((sent) => [`${sent.method} ${sent.path}`, sent.body]),
      [[request, body]],
      what
    );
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

/** The description of a tool, whichever profile lists it. */
export function description(name: string): string {
  return allTools().find((tool) => tool.name === name)?.description ?? "";
}

/** Each tool's description says each of its rows. */
export function assertSays(says: Says): void {
  for (const [tool, rows] of Object.entries(says)) {
    for (const [what, words] of Object.entries(rows)) {
      assert.match(description(tool), words, `${tool} says ${what}`);
    }
  }
}
