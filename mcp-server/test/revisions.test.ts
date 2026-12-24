import assert from "node:assert/strict";
import { join } from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

import { Client, StreamableHTTPClientTransport } from "@modelcontextprotocol/client";
import { StdioClientTransport } from "@modelcontextprotocol/client/stdio";

import { MCP_PROFILES, type McpProfile } from "../src/profiles.js";
import { publishedToolList, serverInstructions } from "../src/server.js";
import {
  bearer,
  currentMeta,
  currentRevision,
  handshakeRevision,
  type HttpApp,
  jsonHeaders,
  send,
  startHttpApp
} from "./support/http-app.js";

// The two revisions of the protocol (ADR-0002, amendment of 2026-12-18,
// points 1, 4 and 5). The companion speaks the current one to a client that
// negotiates it, and the older handshake to a client that opens with it, from
// one definition of its tools, prompts and instructions. Each case runs the
// SDK's own client twice against one companion, once with negotiation on and
// once without. Nothing leaves 127.0.0.1, and no case reaches the API: a
// refusal is answered before any request.

const packageRoot = fileURLToPath(new URL("..", import.meta.url));
const sourceEntry = join(packageRoot, "src", "index.ts");

type Era = "negotiated" | "handshake";

function newClient(era: Era): Client {
  return new Client(
    { name: "portfolixir-revisions-test", version: "0.0.0" },
    era === "negotiated" ? { versionNegotiation: { mode: "auto" } } : {}
  );
}

interface Reading {
  revision: string | undefined;
  instructions: string | undefined;
  tools: unknown[];
  prompts: unknown[];
  refusal: unknown;
  discover: unknown;
}

// Everything a client reads that the two revisions must agree on.
async function read(client: Client): Promise<Reading> {
  const tools = (await client.listTools()).tools;
  const prompts = client.getServerCapabilities()?.prompts ? (await client.listPrompts()).prompts : [];
  // A write no profile but full lists; the label profile lists none of
  // the agent's tools at all.
  const refusal = await client.callTool({
    name: "portfolixir.securities.delete",
    arguments: { id: "00000000-0000-4000-8000-000000000000" }
  });

  return {
    revision: client.getNegotiatedProtocolVersion(),
    instructions: client.getInstructions(),
    tools,
    prompts,
    refusal,
    discover: client.getDiscoverResult()
  };
}

// The source entry over stdio, its environment given whole.
async function overStdio(profile: McpProfile, era: Era): Promise<Reading> {
  const client = newClient(era);
  await client.connect(
    new StdioClientTransport({
      command: process.execPath,
      args: ["--import", "tsx", sourceEntry],
      cwd: packageRoot,
      env: {
        PATH: process.env.PATH ?? "",
        PORTFOLIXIR_API_BASE_URL: "http://127.0.0.1:9",
        PORTFOLIXIR_API_TOKEN: "revisions-test-api-bearer-6a1d4f8c3e7b2950",
        PORTFOLIXIR_MCP_TRANSPORT: "stdio",
        PORTFOLIXIR_MCP_PROFILE: profile
      },
      stderr: "ignore"
    })
  );

  try {
    return await read(client);
  } finally {
    await client.close();
  }
}

// The app in this process, behind its gate.
async function overHttp(app: HttpApp, era: Era): Promise<Reading> {
  const client = newClient(era);
  await client.connect(new StreamableHTTPClientTransport(app.url, { requestInit: { headers: { authorization: bearer } } }));

  try {
    return await read(client);
  } finally {
    await client.close();
  }
}

function assertBothRevisions(
  negotiated: Reading,
  handshake: Reading,
  profile: McpProfile,
  transport: string
): void {
  const at = `${transport}, ${profile}`;
  const published = JSON.parse(JSON.stringify(publishedToolList({ profile }))) as unknown[];
  const names = (tools: unknown[]): string[] => tools.map((tool) => (tool as { name: string }).name);

  assert.equal(negotiated.revision, currentRevision, `${at}: a negotiating client reads the current revision`);
  assert.equal(handshake.revision, handshakeRevision, `${at}: a client that opens with the handshake reads it`);

  // The profile's tools, in one order and to the definition, and the same
  // prompts and instructions. Compared as values: the current revision's
  // codec writes a schema's keys in an order of its own (`additionalProperties`
  // before `properties`), which JSON does not fix; the older handshake's
  // answer is held byte for byte by the stdio surface's golden file.
  for (const [era, { tools, instructions }] of Object.entries({ negotiated, handshake })) {
    assert.deepEqual(names(tools), names(published), `${at}, ${era}: the tools the source publishes for the profile`);
    tools.forEach((tool, index) => assert.deepEqual(tool, published[index], `${at}, ${era}: ${names([tool])[0]}`));
    assert.equal(instructions, serverInstructions({ profile }), `${at}, ${era}`);
  }
  assert.deepEqual(negotiated.prompts, handshake.prompts, `${at}: both revisions list the same prompts`);
  assert.equal(handshake.prompts.length > 0, profile !== "label", `${at}: the labeller alone is offered no prompt`);

  // A tool its profile leaves out is refused in both, alike.
  if (profile !== "full") {
    assert.equal((handshake.refusal as { isError?: boolean }).isError, true, at);
    // The current revision's result carries the server's identity in its
    // `_meta`, which the revision asks of every result; the refusal itself
    // is the same.
    const { _meta: identity, ...refusal } = negotiated.refusal as { _meta?: Record<string, unknown> };
    assert.deepEqual(refusal, handshake.refusal, `${at}: both revisions refuse alike`);
    assert.deepEqual(Object.keys(identity ?? {}), ["io.modelcontextprotocol/serverInfo"], at);
  }

  // server/discover answers with the revision, the capabilities, the
  // instructions and, in its `_meta`, the server's name.
  const discover = negotiated.discover as {
    supportedVersions?: string[];
    capabilities?: Record<string, unknown>;
    instructions?: string;
    _meta?: Record<string, { name?: string } | undefined>;
  };
  assert.ok(discover, `${at}: the negotiating client read server/discover`);
  assert.ok(discover.supportedVersions?.includes(currentRevision), `${at}: ${JSON.stringify(discover)}`);
  assert.ok(discover.capabilities?.tools, at);
  assert.equal(discover.instructions, serverInstructions({ profile }), at);
  assert.equal(discover._meta?.["io.modelcontextprotocol/serverInfo"]?.name, "portfolixir", at);
  assert.equal(handshake.discover, undefined, at);
}

describe("the companion speaks the protocol's current revision beside the handshake", () => {
  // User story (ADR-0002, amendment of 2026-12-18, points 1 and 5; #992):
  // As the operator whose agent runs in a client that negotiates the
  // protocol's current revision, and as one whose client has not moved,
  // I want the companion to answer each client in the revision it speaks,
  // from one definition of its tools, prompts and instructions,
  // so that a newer client is answered in 2026-07-28 and an older one is
  // never locked out.
  //
  // Acceptance criteria:
  // - The SDK's client with negotiation on reads 2026-07-28, over stdio and
  //   over HTTP; without it, 2025-11-25.
  // - server/discover answers with the revision, the capabilities, the
  //   server's name and the instructions.
  // - Under each profile both revisions list the profile's tools, to the
  //   definition, and the same prompts, and carry the same instructions.
  // - A tool its profile leaves out is refused in both, alike.
  it("answers both revisions alike over HTTP, under every profile", { timeout: 120_000 }, async () => {
    for (const profile of [...MCP_PROFILES, "label"] as const) {
      const app = await startHttpApp({ profile });

      try {
        assertBothRevisions(await overHttp(app, "negotiated"), await overHttp(app, "handshake"), profile, "HTTP");
      } finally {
        await app.close();
      }
    }
  });

  // Over stdio the entry hands the profile on by itself, so a started
  // companion is asked for each: for the agent's three in transport.test.ts,
  // against the golden surface, and for the labeller's here.
  it("answers both revisions alike over stdio, under the labeller's profile", { timeout: 60_000 }, async () => {
    assertBothRevisions(await overStdio("label", "negotiated"), await overStdio("label", "handshake"), "label", "stdio");
  });
});

describe("a list answer says how long it holds", () => {
  // User story (ADR-0002, amendment of 2026-12-18, point 4):
  // As the agent's client, which reads the companion's tool list of about
  // 245 kB at the start of a conversation,
  // I want the list answers of the current revision to say how long they
  // hold and for whom,
  // so that I need not fetch the list twice in one conversation, and do not
  // share a list that stands behind a token.
  //
  // Acceptance criteria:
  // - tools/list and prompts/list of the current revision carry ttlMs
  //   300000 (five minutes) and cacheScope "private".
  // - The older handshake's answers carry neither.
  it("carries ttlMs of five minutes and cacheScope private on the current revision's lists", async () => {
    const app = await startHttpApp();
    const headers = { ...jsonHeaders, host: `127.0.0.1:${app.port}`, authorization: bearer };
    const result = async (own: Record<string, string>, method: string, params: object): Promise<any> => {
      const { body } = await send(
        app,
        { ...headers, ...own },
        JSON.stringify({ jsonrpc: "2.0", id: 1, method, params })
      );
      // JSON, or one SSE event carrying it (the handshake's stateless answer).
      const answer = JSON.parse(/^data: ?(.*)$/m.exec(body)?.[1] ?? body);
      assert.ok(answer.result, `${method}: ${body.slice(0, 300)}`);
      return answer.result;
    };

    try {
      for (const method of ["tools/list", "prompts/list"]) {
        const current = await result(
          { "mcp-method": method, "mcp-protocol-version": currentRevision },
          method,
          { _meta: currentMeta }
        );
        assert.equal(current.ttlMs, 300_000, method);
        assert.equal(current.cacheScope, "private", method);

        const handshake = await result({}, method, {});
        assert.equal("ttlMs" in handshake, false, `${method}: the handshake's answer carries no ttlMs`);
        assert.equal("cacheScope" in handshake, false, `${method}: nor a cacheScope`);
      }
    } finally {
      await app.close();
    }
  });
});
