import assert from "node:assert/strict";
import { once } from "node:events";
import { createServer, request as httpRequest } from "node:http";
import type { AddressInfo } from "node:net";
import { join } from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

import { Client, StreamableHTTPClientTransport } from "@modelcontextprotocol/client";
import { StdioClientTransport } from "@modelcontextprotocol/client/stdio";

import { allowedHostsFor, allowedOriginsFor, createHttpApp } from "../src/http.js";
import { MCP_PROFILES, type McpProfile } from "../src/profiles.js";
import { serverInstructions } from "../src/server.js";

// THE TWO REVISIONS (Sprint 42 R1; ADR-0002's amendment of 2026-12-18,
// points 1 and 5). The companion speaks the protocol's current revision,
// 2026-07-28, to a client that negotiates it, and the older handshake to a
// client that opens with it, from one definition of its tools, prompts and
// instructions. Each case runs the SDK's own client twice against one
// companion, once with negotiation on and once without, over stdio (the
// source entry, started as a process) and over HTTP (the app in this
// process, behind its gate). Nothing leaves 127.0.0.1, and no case reaches
// the API: a refusal is answered before any request.

const packageRoot = fileURLToPath(new URL("..", import.meta.url));
const sourceEntry = join(packageRoot, "src", "index.ts");
const currentRevision = "2026-07-28";
const handshakeRevision = "2025-11-25";
const apiToken = "revisions-test-api-bearer-6a1d4f8c3e7b2950";
const mcpToken = "revisions-test-mcp-bearer-3c8e1a7f5d2b9046";
const profiles: readonly McpProfile[] = [...MCP_PROFILES, "label"];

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
function stdioTransport(profile: McpProfile): StdioClientTransport {
  return new StdioClientTransport({
    command: process.execPath,
    args: ["--import", "tsx", sourceEntry],
    cwd: packageRoot,
    env: {
      PATH: process.env.PATH ?? "",
      PORTFOLIXIR_API_BASE_URL: "http://127.0.0.1:9",
      PORTFOLIXIR_API_TOKEN: apiToken,
      PORTFOLIXIR_MCP_TRANSPORT: "stdio",
      PORTFOLIXIR_MCP_PROFILE: profile
    },
    stderr: "ignore"
  });
}

async function overStdio(profile: McpProfile, era: Era): Promise<Reading> {
  const client = newClient(era);
  await client.connect(stdioTransport(profile));

  try {
    return await read(client);
  } finally {
    await client.close();
  }
}

// The HTTP app on a loopback port the OS picks, behind its own gate.
async function withHttp<T>(profile: McpProfile, run: (url: URL) => Promise<T>): Promise<T> {
  const server = createServer();
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  const port = (server.address() as AddressInfo).port;
  server.on(
    "request",
    createHttpApp({
      client: {
        request: async () => {
          throw new Error("the API is not reached by these requests");
        }
      },
      token: mcpToken,
      allowedHosts: allowedHostsFor("127.0.0.1", port),
      allowedOrigins: allowedOriginsFor("127.0.0.1", port),
      profile
    })
  );

  try {
    return await run(new URL(`http://127.0.0.1:${port}/mcp`));
  } finally {
    server.closeAllConnections();
    server.close();
    await once(server, "close");
  }
}

async function overHttp(url: URL, era: Era): Promise<Reading> {
  const client = newClient(era);
  await client.connect(
    new StreamableHTTPClientTransport(url, {
      requestInit: { headers: { authorization: `Bearer ${mcpToken}` } }
    })
  );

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

  assert.equal(negotiated.revision, currentRevision, `${at}: a negotiating client reads the current revision`);
  assert.equal(handshake.revision, handshakeRevision, `${at}: a client that opens with the handshake reads it`);

  // The same tools, in one order and to the definition, and the same
  // prompts and instructions. Compared as values: the current revision's
  // codec writes a schema's keys in an order of its own (`additionalProperties`
  // before `properties`), which JSON does not fix; the older handshake's
  // answer is held byte for byte by the stdio surface's golden file.
  const names = (tools: unknown[]): string[] => tools.map((tool) => (tool as { name: string }).name);
  assert.deepEqual(names(negotiated.tools), names(handshake.tools), `${at}: both revisions list the same tools`);
  assert.ok(handshake.tools.length > 0 || profile === "label", at);

  negotiated.tools.forEach((tool, index) => {
    assert.deepEqual(tool, handshake.tools[index], `${at}: ${names([tool])[0]} has one definition in both revisions`);
  });
  assert.deepEqual(negotiated.prompts, handshake.prompts, `${at}: both revisions list the same prompts`);
  assert.ok(handshake.prompts.length > 0 || profile === "label", at);
  assert.equal(negotiated.instructions, serverInstructions({ profile }), at);
  assert.equal(handshake.instructions, serverInstructions({ profile }), at);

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
  // User story (Sprint 42 R1; ADR-0002's amendment of 2026-12-18, points 1
  // and 5):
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
  // - Under each profile both revisions list the same tools, to the
  //   definition, and the same prompts, and carry the same instructions.
  // - A tool its profile leaves out is refused in both, alike.
  it("answers both revisions alike over stdio, under every profile", { timeout: 180_000 }, async () => {
    for (const profile of profiles) {
      const negotiated = await overStdio(profile, "negotiated");
      const handshake = await overStdio(profile, "handshake");

      assertBothRevisions(negotiated, handshake, profile, "stdio");
    }
  });

  it("answers both revisions alike over HTTP, under every profile", { timeout: 120_000 }, async () => {
    for (const profile of profiles) {
      await withHttp(profile, async (url) => {
        const negotiated = await overHttp(url, "negotiated");
        const handshake = await overHttp(url, "handshake");

        assertBothRevisions(negotiated, handshake, profile, "HTTP");
      });
    }
  });
});

// One raw POST to the app's /mcp with the token, its JSON answer parsed.
function rawPost(url: URL, headers: Record<string, string>, body: object): Promise<any> {
  return new Promise((resolve, reject) => {
    const request = httpRequest(
      {
        host: url.hostname,
        port: url.port,
        path: url.pathname,
        method: "POST",
        headers: {
          "content-type": "application/json",
          accept: "application/json, text/event-stream",
          authorization: `Bearer ${mcpToken}`,
          ...headers
        }
      },
      (response) => {
        let text = "";
        response.setEncoding("utf8");
        response.on("data", (chunk: string) => (text += chunk));
        // A JSON body, or one SSE event carrying it (the handshake's
        // stateless answer).
        response.on("end", () => {
          const data = (response.headers["content-type"] ?? "").startsWith("text/event-stream")
            ? text
                .split(/\r?\n/)
                .filter((line) => line.startsWith("data:"))
                .map((line) => line.slice("data:".length).trimStart())
                .join("\n")
            : text;

          try {
            resolve(JSON.parse(data));
          } catch {
            reject(new Error(`${response.statusCode}: ${text}`));
          }
        });
      }
    );
    request.on("error", reject);
    request.end(JSON.stringify(body));
  });
}

const currentMeta = {
  "io.modelcontextprotocol/protocolVersion": currentRevision,
  "io.modelcontextprotocol/clientInfo": { name: "portfolixir-revisions-test", version: "0.0.0" },
  "io.modelcontextprotocol/clientCapabilities": {}
};

describe("a list answer says how long it holds", () => {
  // User story (Sprint 42 R3; ADR-0002's amendment of 2026-12-18, point 4):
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
  // - Two reads list the tools in one order.
  it("carries ttlMs of five minutes and cacheScope private on the current revision's lists", async () => {
    await withHttp("full", async (url) => {
      for (const method of ["tools/list", "prompts/list"]) {
        const current = await rawPost(
          url,
          { "mcp-method": method, "mcp-protocol-version": currentRevision },
          { jsonrpc: "2.0", id: 1, method, params: { _meta: currentMeta } }
        );
        assert.equal(current.result?.ttlMs, 300_000, `${method}: ${JSON.stringify(current).slice(0, 300)}`);
        assert.equal(current.result?.cacheScope, "private", method);

        const handshake = await rawPost(url, {}, { jsonrpc: "2.0", id: 1, method, params: {} });
        assert.ok(handshake.result, `${method}: ${JSON.stringify(handshake).slice(0, 300)}`);
        assert.equal("ttlMs" in handshake.result, false, `${method}: the handshake's answer carries no ttlMs`);
        assert.equal("cacheScope" in handshake.result, false, `${method}: nor a cacheScope`);
      }

      const order = async () =>
        (
          await rawPost(
            url,
            { "mcp-method": "tools/list", "mcp-protocol-version": currentRevision },
            { jsonrpc: "2.0", id: 2, method: "tools/list", params: { _meta: currentMeta } }
          )
        ).result.tools.map((tool: { name: string }) => tool.name);
      assert.deepEqual(await order(), await order(), "two reads list the tools in one order");
    });
  });
});
