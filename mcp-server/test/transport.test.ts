import assert from "node:assert/strict";
import { execFile, spawn, type ChildProcessWithoutNullStreams } from "node:child_process";
import { once } from "node:events";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { createServer as createNetServer, type AddressInfo, type Socket } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, describe, it } from "node:test";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

import { LATEST_PROTOCOL_VERSION } from "@modelcontextprotocol/server";

import { MCP_PROFILES, type McpProfile } from "../src/profiles.js";
import { publishedToolList } from "../src/server.js";
import { jsonHeaders, send } from "./support/http-app.js";

// The built dist/index.js, started as an operator starts it: what it answers
// over stdin/stdout and over streamable HTTP, what stops it at start, and
// where it sends its API calls. The client side is written out by hand
// (newline-delimited JSON-RPC, a fetch with the protocol's headers) so that
// the SDK under test is not also the SDK that judges it. Nothing leaves
// 127.0.0.1. What a function decides without a process stands beside it:
// http.test.ts, api-proxy.test.ts, api-link.test.ts and profiles.test.ts.

const packageRoot = fileURLToPath(new URL("..", import.meta.url));
const entry = join(packageRoot, "dist", "index.js");
const tsc = join(packageRoot, "node_modules", "typescript", "bin", "tsc");

// Synthetic credentials of a sound length that match no placeholder prefix
// (requireMcpToken). The two differ so the fake API can tell which one the
// companion forwarded.
const apiToken = "spawned-companion-api-bearer-4f1c9a7e2b6d8035";
const mcpToken = "spawned-companion-mcp-bearer-9d3e7b1a5c2f6084";

// One the floor takes and the start names in a warning: long, but no random token.
const plainToken = "spawned-".repeat(5);

// The read the tools/call makes, and the synthetic answer the fake API gives.
const toolName = "portfolixir.contract.get";
const toolArguments = { since: "2026-01-01" };
const apiPath = "/api/v1/contract?since=2026-01-01";
const apiAnswer = {
  data: {
    version: "transport-test-7",
    last_changed_at: "2026-01-02",
    changed: true,
    endpoints_total: 3,
    tools_total: 3,
    entries: [{ date: "2026-01-02", summary: "synthetic entry for the transport test" }]
  }
};

// One deadline per wait, so a silent companion fails the test and its
// cleanup still runs instead of the run hanging on a live child.
const answerDeadlineMs = 10_000;

function within<T>(promise: Promise<T>, ms: number, what: string): Promise<T> {
  let timer: NodeJS.Timeout | undefined;
  const deadline = new Promise<never>((_resolve, reject) => {
    timer = setTimeout(() => reject(new Error(`${what}: nothing within ${ms} ms`)), ms);
  });

  return Promise.race([promise, deadline]).finally(() => clearTimeout(timer));
}

interface ApiHit {
  method: string;
  url: string;
  authorization: string | undefined;
}

interface FakeApi {
  baseUrl: string;
  hits: ApiHit[];
  close(): Promise<void>;
}

// A loopback stand-in for the Portfolixir API: it answers the one read the
// tool makes, answers anything else 404, and records every request it gets.
async function startFakeApi(): Promise<FakeApi> {
  const hits: ApiHit[] = [];
  const server = createServer((req, res) => {
    hits.push({
      method: req.method ?? "",
      url: req.url ?? "",
      authorization: req.headers.authorization
    });
    const found = req.method === "GET" && req.url === apiPath;

    res.writeHead(found ? 200 : 404, { "content-type": "application/json" });
    res.end(JSON.stringify(found ? apiAnswer : { errors: { detail: "Not Found" } }));
  });

  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  const { port } = server.address() as AddressInfo;

  return {
    baseUrl: `http://127.0.0.1:${port}`,
    hits,
    close: async () => {
      server.closeAllConnections();
      server.close();
      await once(server, "close");
    }
  };
}

// A port nothing listens on a moment ago. The companion's listener takes a
// fixed port (port 0 would give it Host names under ":0"), so the test picks
// one the way an operator would, and closes the probe before handing it over.
async function freePort(): Promise<number> {
  const probe = createServer();
  probe.listen(0, "127.0.0.1");
  await once(probe, "listening");
  const { port } = probe.address() as AddressInfo;
  probe.close();
  await once(probe, "close");
  return port;
}

interface ProxyStandIn {
  url: string;
  connections(): number;
  close(): Promise<void>;
}

// A loopback stand-in for an HTTP proxy: it counts the connections it gets,
// refuses each and forwards nothing.
async function startProxyStandIn(): Promise<ProxyStandIn> {
  let connections = 0;
  const sockets = new Set<Socket>();
  const server = createNetServer((socket) => {
    connections += 1;
    sockets.add(socket);
    socket.on("error", () => undefined);
    socket.on("close", () => sockets.delete(socket));
    socket.end("HTTP/1.1 403 Forbidden\r\ncontent-length: 0\r\n\r\n");
  });

  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  const { port } = server.address() as AddressInfo;

  return {
    url: `http://127.0.0.1:${port}`,
    connections: () => connections,
    close: async () => {
      for (const socket of sockets) socket.destroy();
      server.close();
      await once(server, "close");
    }
  };
}

// What Node itself does under one way of writing its proxy switch: whether a
// request this Node makes, with a proxy variable set and a NO_PROXY that does
// not name the target, arrives at the proxy stand-in. The judge of the
// companion's refusal is the runtime, not a list of spellings.
async function nodeSendsThroughProxy(nodeOptions: string[], env: Record<string, string>): Promise<boolean> {
  const api = await startFakeApi();
  const proxy = await startProxyStandIn();
  const child = spawn(
    process.execPath,
    [...nodeOptions, "-e", "fetch(process.argv[1]).catch(() => undefined)", `${api.baseUrl}/probe`],
    { cwd: packageRoot, env: { HTTP_PROXY: proxy.url, NO_PROXY: "localhost", ...env }, stdio: "ignore" }
  );

  try {
    await within(once(child, "close"), 15_000, "Node's own request");

    const throughProxy = proxy.connections() > 0;
    assert.ok(!throughProxy || api.hits.length === 0, "a request went both ways");
    return throughProxy;
  } finally {
    child.kill("SIGKILL");
    await api.close();
    await proxy.close();
  }
}

// A Node configuration file that sets the switch, in a folder of its own.
const nodeConfigFolder = mkdtempSync(join(tmpdir(), "portfolixir-transport-test-"));
const nodeConfigFile = join(nodeConfigFolder, "node.config.json");
writeFileSync(nodeConfigFile, `${JSON.stringify({ nodeOptions: { "use-env-proxy": true } })}\n`);

// Ways of writing Node's proxy switch: a label, Node's own options
// before the entry, the environment beside the proxy variables, and whether
// it is one of the documented three, which a supported Node must honour.
const proxySwitchSpellings: Array<[string, string[], Record<string, string>, boolean]> = [
  ["NODE_USE_ENV_PROXY=1", [], { NODE_USE_ENV_PROXY: "1" }, true],
  ["NODE_OPTIONS=--use-env-proxy", [], { NODE_OPTIONS: "--use-env-proxy" }, true],
  ["node --use-env-proxy", ["--use-env-proxy"], {}, true],
  ["NODE_OPTIONS=--use_env_proxy", [], { NODE_OPTIONS: "--use_env_proxy" }, false],
  ["node --use_env_proxy", ["--use_env_proxy"], {}, false],
  ['NODE_OPTIONS="--use-env-proxy"', [], { NODE_OPTIONS: '"--use-env-proxy"' }, false],
  ['NODE_OPTIONS=--use-env"-"proxy', [], { NODE_OPTIONS: '--use-env"-"proxy' }, false],
  ["NODE_OPTIONS=--use-env-proxy=true", [], { NODE_OPTIONS: "--use-env-proxy=true" }, false],
  ["node --use-env-proxy=true", ["--use-env-proxy=true"], {}, false],
  ["node --use-env-proxy=false", ["--use-env-proxy=false"], {}, false],
  ["a configuration file", [`--experimental-config-file=${nodeConfigFile}`], {}, false]
];

interface SpawnedCompanion {
  child: ChildProcessWithoutNullStreams;
  stderr(): string;
  /** Rejects when the process ends, naming its exit and its stderr. */
  died: Promise<never>;
  stop(): Promise<void>;
}

// The environment of a companion over stdio, and over HTTP on 127.0.0.1.
const stdioEnv = (apiBaseUrl: string): Record<string, string> => ({
  PORTFOLIXIR_API_BASE_URL: apiBaseUrl,
  PORTFOLIXIR_API_TOKEN: apiToken,
  PORTFOLIXIR_MCP_TRANSPORT: "stdio"
});
const httpEnv = (apiBaseUrl: string, port: string | number): Record<string, string> => ({
  ...stdioEnv(apiBaseUrl),
  PORTFOLIXIR_MCP_TRANSPORT: "http",
  PORTFOLIXIR_MCP_TOKEN: mcpToken,
  PORTFOLIXIR_MCP_HOST: "127.0.0.1",
  PORTFOLIXIR_MCP_PORT: String(port)
});

// An API nobody calls: a companion that stops, or is only started, needs none.
const noApi = "http://127.0.0.1:9";

// `node dist/index.js` with exactly the environment given: nothing of the
// developer's own PORTFOLIXIR_* or proxy variables reaches it. `nodeOptions`
// are Node's own, written before the entry as an operator writes them.
function spawnCompanion(env: Record<string, string>, nodeOptions: string[] = []): SpawnedCompanion {
  const child = spawn(process.execPath, [...nodeOptions, entry], { cwd: packageRoot, env, stdio: "pipe" });
  let stderr = "";
  child.stderr.setEncoding("utf8");
  child.stderr.on("data", (chunk: string) => {
    stderr += chunk;
  });

  const closed = new Promise<string>((resolve) => {
    child.once("close", (code, signal) => {
      resolve(`the companion exited (code ${code}, signal ${signal}); stderr: ${stderr || "(empty)"}`);
    });
  });
  const died = closed.then((description): never => {
    throw new Error(description);
  });
  died.catch(() => undefined);

  return {
    child,
    stderr: () => stderr,
    died,
    stop: async () => {
      if (child.exitCode === null && child.signalCode === null) {
        child.kill("SIGTERM");

        try {
          await within(closed, 5_000, "the companion's shutdown");
        } catch {
          child.kill("SIGKILL");
        }
      }

      await closed;
    }
  };
}

// How a start ends: a companion that refuses exits by itself, one over stdio
// that started ends with its input and exits 0, and one that listens over
// HTTP misses the deadline.
async function exitOf(
  env: Record<string, string>,
  nodeOptions: string[] = []
): Promise<{ code: number | null; stderr: string }> {
  const companion = spawnCompanion(env, nodeOptions);
  const exited = once(companion.child, "close");
  companion.child.stdin.end();

  try {
    const [code] = await within(exited, 15_000, "the companion's exit");
    return { code, stderr: companion.stderr() };
  } finally {
    await companion.stop();
  }
}

interface JsonRpcMessage {
  jsonrpc?: unknown;
  id?: unknown;
  method?: unknown;
  result?: any;
  error?: unknown;
}

interface StdioWire {
  /** Every line the companion wrote to stdout that parsed as JSON. */
  received: JsonRpcMessage[];
  /** Every line it wrote to stdout that did not. */
  stray: string[];
  notify(method: string, params?: unknown): void;
  request(id: number, method: string, params?: unknown): Promise<JsonRpcMessage>;
}

// The stdio transport as a host speaks it: one JSON-RPC message per line on
// the child's stdin, one per line back on its stdout.
function stdioWire(companion: SpawnedCompanion): StdioWire {
  const received: JsonRpcMessage[] = [];
  const stray: string[] = [];
  const waiting = new Map<number, (message: JsonRpcMessage) => void>();
  let partial = "";

  companion.child.stdout.setEncoding("utf8");
  companion.child.stdout.on("data", (chunk: string) => {
    partial += chunk;
    let newline = partial.indexOf("\n");

    while (newline >= 0) {
      const line = partial.slice(0, newline);
      partial = partial.slice(newline + 1);
      newline = partial.indexOf("\n");

      let message: JsonRpcMessage;

      try {
        message = JSON.parse(line) as JsonRpcMessage;
      } catch {
        stray.push(line);
        continue;
      }

      received.push(message);

      if (typeof message.id === "number") {
        waiting.get(message.id)?.(message);
      }
    }
  });

  const write = (message: object): void => {
    companion.child.stdin.write(`${JSON.stringify(message)}\n`);
  };

  return {
    received,
    stray,
    notify: (method, params) => write({ jsonrpc: "2.0", method, params }),
    request: (id, method, params) => {
      const answered = new Promise<JsonRpcMessage>((resolve) => waiting.set(id, resolve));
      write({ jsonrpc: "2.0", id, method, params });
      return within(Promise.race([answered, companion.died]), answerDeadlineMs, `${method} over stdio`);
    }
  };
}

interface HttpAnswer {
  status: number;
  contentType: string;
  body: string;
  /** The JSON-RPC messages the body carries, as JSON or as SSE events. */
  messages: JsonRpcMessage[];
}

function sseMessages(body: string): JsonRpcMessage[] {
  return body
    .split(/\r?\n\r?\n/)
    .map((event) =>
      event
        .split(/\r?\n/)
        .filter((line) => line.startsWith("data:"))
        .map((line) => line.slice("data:".length).trimStart())
        .join("\n")
    )
    .filter((data) => data !== "")
    .map((data) => JSON.parse(data) as JsonRpcMessage);
}

// One POST to /mcp with the headers the streamable HTTP transport requires.
async function postMcp(
  base: string,
  message: object,
  headers: Record<string, string>
): Promise<HttpAnswer> {
  const response = await fetch(`${base}/mcp`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      accept: "application/json, text/event-stream",
      ...headers
    },
    body: JSON.stringify(message),
    signal: AbortSignal.timeout(answerDeadlineMs)
  });
  const body = await response.text();
  const contentType = response.headers.get("content-type") ?? "";
  let messages: JsonRpcMessage[] = [];

  if (contentType.startsWith("text/event-stream")) {
    messages = sseMessages(body);
  } else if (contentType.startsWith("application/json") && body !== "") {
    messages = [JSON.parse(body) as JsonRpcMessage];
  }

  return { status: response.status, contentType, body, messages };
}

const initializeParams = {
  protocolVersion: LATEST_PROTOCOL_VERSION,
  capabilities: {},
  clientInfo: { name: "portfolixir-transport-test", version: "0.0.0" }
};

interface Conversation {
  initialize: JsonRpcMessage;
  list: JsonRpcMessage;
  call: JsonRpcMessage;
}

// What both transports must answer alike: the handshake, the tool list the
// source publishes for the profile, and the fake API's payload passed through
// unchanged after one request carrying the API token (never the MCP client's
// token).
function assertConversation(conversation: Conversation, api: FakeApi, transport: string, profile: McpProfile): void {
  const { initialize, list, call } = conversation;

  assert.equal(initialize.jsonrpc, "2.0", transport);
  assert.equal(initialize.error, undefined, transport);
  assert.equal(initialize.result.protocolVersion, LATEST_PROTOCOL_VERSION, transport);
  assert.equal(initialize.result.serverInfo.name, "portfolixir", transport);
  assert.ok(initialize.result.capabilities.tools, transport);

  assert.equal(list.error, undefined, transport);
  const names = (list.result.tools as Array<{ name: string }>).map((tool) => tool.name);
  assert.ok(names.includes(toolName), transport);
  assert.deepEqual(
    names,
    publishedToolList({ profile }).map((tool) => tool.name),
    `${transport}: the built companion lists what the source publishes for ${profile}`
  );

  assert.equal(call.error, undefined, transport);
  assert.notEqual(call.result.isError, true, `${transport}: ${JSON.stringify(call.result)}`);
  assert.deepEqual(call.result.structuredContent, apiAnswer, transport);
  assert.equal(call.result.content[0].type, "text", transport);
  assert.deepEqual(JSON.parse(call.result.content[0].text), apiAnswer, transport);

  assert.deepEqual(
    api.hits,
    [{ method: "GET", url: apiPath, authorization: `Bearer ${apiToken}` }],
    `${transport}: the fake API saw one read, with the API token`
  );
}

// THE STDIO SURFACE, AS A HOST RECEIVES IT (#1115). What the companion says
// over stdio, per profile, captured from the wire into a golden file: the
// handshake, the tool list, the prompt list and the prompts, a read's answer
// and the refusals an agent meets (an invalid argument, an unknown tool, a
// tool its profile leaves out, an unknown prompt, a request without its
// params, a method the companion does not offer). The request asks for the
// protocol version today's hosts send, so a host that changes nothing sees
// nothing change.
//
// The golden file is the agent's view: it changes only together with a
// contract entry saying what an agent sees change. To rewrite it, run the
// suite with PORTFOLIXIR_WRITE_STDIO_SURFACE=1 and read the diff.
const surfaceFile = join(packageRoot, "test", "fixtures", "stdio-surface.json");
const surfaceProtocolVersion = "2025-11-25";

type Exchange = { result?: unknown; error?: unknown };
type ProfileSurface = Record<string, Exchange | string[]>;

// One JSON-RPC answer as the golden file holds it: its result or its error,
// the envelope (jsonrpc, id) left out.
function exchange(message: JsonRpcMessage): Exchange {
  return "error" in message ? { error: message.error } : { result: message.result };
}

// The whole conversation one spawned companion holds under `profile`. The full
// profile answers everything; the narrower two answer the handshake, the names
// they list (each tool's definition is the full profile's, asserted
// separately), their own first-setup prompt and their refusal of a tool they
// leave out.
async function stdioSurface(
  profile: McpProfile,
  api: FakeApi
): Promise<{ surface: ProfileSurface; tools: Array<{ name: string }> }> {
  const companion = spawnCompanion({ ...stdioEnv(api.baseUrl), PORTFOLIXIR_MCP_PROFILE: profile });

  try {
    const wire = stdioWire(companion);
    let id = 0;
    const ask = async (method: string, params?: unknown): Promise<JsonRpcMessage> =>
      wire.request(++id, method, params);
    const surface: ProfileSurface = {};

    surface.initialize = exchange(
      await ask("initialize", { ...initializeParams, protocolVersion: surfaceProtocolVersion })
    );
    wire.notify("notifications/initialized");

    const list = await ask("tools/list", {});
    const tools = list.result.tools as Array<{ name: string }>;
    surface["tools/list names"] = tools.map((tool) => tool.name);
    surface["prompts/get first_setup"] = exchange(await ask("prompts/get", { name: "first_setup" }));

    if (profile !== "full") {
      surface["tools/call a write the profile leaves out"] = exchange(
        await ask("tools/call", {
          name: "portfolixir.securities.delete",
          arguments: { id: "00000000-0000-4000-8000-000000000000" }
        })
      );

      return { surface, tools };
    }

    surface["tools/list"] = exchange(list);
    surface["prompts/list"] = exchange(await ask("prompts/list", {}));
    surface["prompts/get import_converter"] = exchange(
      await ask("prompts/get", { name: "import_converter", arguments: { export_file: "export.csv" } })
    );
    surface["tools/call a read"] = exchange(
      await ask("tools/call", { name: toolName, arguments: toolArguments })
    );
    surface["tools/call an invalid argument"] = exchange(
      await ask("tools/call", { name: toolName, arguments: { since: 20260101 } })
    );
    surface["tools/call an unknown tool"] = exchange(
      await ask("tools/call", { name: "portfolixir.no_such_tool", arguments: {} })
    );
    surface["tools/call without params"] = exchange(await ask("tools/call"));
    surface["prompts/get an unknown prompt"] = exchange(await ask("prompts/get", { name: "no_such_prompt" }));
    surface["resources/list, not offered"] = exchange(await ask("resources/list", {}));
    surface.ping = exchange(await ask("ping"));

    assert.deepEqual(wire.stray, [], `${profile}: stdout carries JSON-RPC only`);
    return { surface, tools };
  } finally {
    await companion.stop();
  }
}

describe("the built companion over its real transports", () => {
  // `npm test` alone is enough: the suite compiles dist/ the way `npm run
  // build` does (CI runs the tests before its build step), so the process
  // these tests start is the current source, never a stale build.
  before(
    async () => {
      await promisify(execFile)(process.execPath, [tsc, "-p", "tsconfig.json"], {
        cwd: packageRoot,
        timeout: 120_000
      });
    },
    { timeout: 150_000 }
  );

  after(() => rmSync(nodeConfigFolder, { recursive: true, force: true }));

  // User story (#1115):
  // As the agent the operator runs, connected over stdio,
  // I want the companion to answer exactly as it did before its MCP SDK moved
  // from v1 to v2,
  // so that a dependency move changes no tool name, schema, description,
  // prompt, answer or refusal I rely on without a contract entry saying so.
  //
  // Acceptance criteria:
  // - Under each profile, the built companion's stdio answers equal the
  //   golden file captured from the v1 build, key order included: the
  //   handshake, the tool names, the first-setup prompt, and the refusal of
  //   a tool the profile leaves out; under full also the whole tool list, the
  //   prompts, a read's answer and each refusal.
  // - Each tool the read and book profiles list is the full profile's tool,
  //   byte for byte.
  it("answers over stdio exactly what the golden surface holds, under every profile", { timeout: 120_000 }, async () => {
    const api = await startFakeApi();
    const actual: Record<string, ProfileSurface> = {};
    const listed: Record<string, Array<{ name: string }>> = {};

    try {
      for (const profile of MCP_PROFILES) {
        ({ surface: actual[profile], tools: listed[profile] } = await stdioSurface(profile, api));
      }
    } finally {
      await api.close();
    }

    const captured = { protocolVersion: surfaceProtocolVersion, profiles: actual };

    if (process.env.PORTFOLIXIR_WRITE_STDIO_SURFACE === "1") {
      writeFileSync(surfaceFile, `${JSON.stringify(captured, null, 2)}\n`);
    }

    const golden = JSON.parse(readFileSync(surfaceFile, "utf8")) as typeof captured;

    assert.equal(golden.protocolVersion, surfaceProtocolVersion);
    assert.deepEqual(Object.keys(golden.profiles), Object.keys(actual));

    for (const profile of MCP_PROFILES) {
      assert.deepEqual(Object.keys(actual[profile]), Object.keys(golden.profiles[profile]), profile);

      for (const [what, answer] of Object.entries(actual[profile])) {
        // Serialised, so a key that moved or a field that appeared fails too.
        assert.equal(
          JSON.stringify(answer, null, 2),
          JSON.stringify(golden.profiles[profile][what], null, 2),
          `${profile}: ${what} differs from the golden surface`
        );
      }
    }

    const fullTools = new Map(listed.full.map((tool) => [tool.name, JSON.stringify(tool)]));

    for (const profile of ["read", "book"] as const) {
      for (const tool of listed[profile]) {
        assert.equal(JSON.stringify(tool), fullTools.get(tool.name), `${profile}: ${tool.name}`);
      }
    }
  });

  // User story (#1021):
  // As an operator whose MCP host starts the companion as a subprocess, in an
  // environment that names a proxy for other programs,
  // I want the built companion to complete the protocol over stdin and stdout
  // and to call the API directly,
  // so that an update of the MCP SDK that breaks the stdio transport fails a
  // test instead of my host, and no other program sees the API token.
  //
  // Acceptance criteria:
  // - `node dist/index.js` with PORTFOLIXIR_MCP_TRANSPORT=stdio answers
  //   initialize, then (after notifications/initialized) tools/list and
  //   tools/call of a read tool, each on stdout as newline-delimited JSON-RPC.
  // - tools/list carries the tools the source publishes; tools/call returns
  //   the fake API's payload, and the fake API saw the API bearer token.
  // - Nothing but JSON-RPC reaches stdout, nothing answers the notification,
  //   and with the API on this machine nothing reaches stderr.
  // - Proxy variables stop nothing while Node's proxy switch is off (absent,
  //   or NODE_USE_ENV_PROXY=0), and the proxy stand-in gets no connection.
  for (const [spelling, env] of [
    ["absent", {}],
    ["NODE_USE_ENV_PROXY=0", { NODE_USE_ENV_PROXY: "0" }]
  ] as Array<[string, Record<string, string>]>) {
    it(
      `answers initialize, tools/list and tools/call over stdio, its API calls direct with Node's proxy switch ${spelling}`,
      { timeout: 60_000 },
      async () => {
        const api = await startFakeApi();
        const proxy = await startProxyStandIn();
        const companion = spawnCompanion({
          ...stdioEnv(api.baseUrl),
          HTTP_PROXY: proxy.url,
          NO_PROXY: "localhost",
          ...env
        });

        try {
          const wire = stdioWire(companion);
          const initialize = await wire.request(1, "initialize", initializeParams);
          wire.notify("notifications/initialized");
          const list = await wire.request(2, "tools/list", {});
          const call = await wire.request(3, "tools/call", { name: toolName, arguments: toolArguments });

          assertConversation({ initialize, list, call }, api, "stdio", "full");
          assert.equal(proxy.connections(), 0, "the proxy stand-in received a connection");
          assert.deepEqual(wire.stray, [], "stdout carries JSON-RPC only");
          assert.deepEqual(
            wire.received.map((message) => [message.jsonrpc, message.id]),
            [
              ["2.0", 1],
              ["2.0", 2],
              ["2.0", 3]
            ],
            "one answer per request, none to the notification"
          );
          assert.equal(companion.stderr(), "");
        } finally {
          await companion.stop();
          await api.close();
          await proxy.close();
        }
      }
    );
  }

  // User story (#1021, #1137, #992, #1202):
  // As an operator whose MCP host reaches the companion over HTTP,
  // I want the built companion to complete the protocol over its streamable
  // HTTP listener, on this machine alone where I left the host blank, with the
  // profile and the names I set, and to refuse a request without its bearer
  // token,
  // so that an update of the MCP SDK or of the listener that breaks either
  // fails a test instead of my host, a blank line in my `.env` never opens the
  // listener on every interface, and a profile I narrowed is narrow here too.
  //
  // Acceptance criteria:
  // - `node dist/index.js` with PORTFOLIXIR_MCP_TRANSPORT=http and a blank
  //   PORTFOLIXIR_MCP_HOST announces `listening on
  //   http://127.0.0.1:<port>/mcp` on stderr and answers there, under its own
  //   Host and under a name PORTFOLIXIR_MCP_ALLOWED_HOSTS adds.
  // - A token that is plainly not random is named in one line before it, which
  //   does not carry the token.
  // - It answers initialize, notifications/initialized (202), tools/list and
  //   tools/call of a read tool, each a POST to /mcp.
  // - tools/list carries the tools the source publishes for the profile that
  //   PORTFOLIXIR_MCP_PROFILE names; tools/call returns the fake API's payload,
  //   and the fake API saw the API bearer token.
  // - A tools/call without the MCP bearer token is answered 401 and never
  //   reaches the API.
  it(
    "answers initialize, tools/list and tools/call over HTTP on 127.0.0.1 with the host left blank, under its profile and its names, and refuses a request without its bearer",
    { timeout: 60_000 },
    async () => {
      const api = await startFakeApi();
      const port = await freePort();
      const companion = spawnCompanion({
        ...httpEnv(api.baseUrl, port),
        PORTFOLIXIR_MCP_HOST: "   ",
        PORTFOLIXIR_MCP_PROFILE: "read",
        PORTFOLIXIR_MCP_ALLOWED_HOSTS: "mcp.example.test",
        PORTFOLIXIR_MCP_TOKEN: plainToken
      });

      try {
        // The listener announces itself on stderr once it is bound.
        const announced = new Promise<string>((resolve) => {
          const heard = (): void => {
            if (companion.stderr().includes("/mcp\n")) {
              companion.child.stderr.off("data", heard);
              resolve(companion.stderr());
            }
          };
          companion.child.stderr.on("data", heard);
          heard();
        });
        const [warning, ...rest] = (
          await within(Promise.race([announced, companion.died]), 15_000, "the HTTP listener")
        ).split("\n");
        assert.match(warning, /^PORTFOLIXIR_MCP_TOKEN has fewer than \d+ distinct characters/);
        assert.ok(!warning.includes(plainToken), "the line carries the token");
        assert.deepEqual(rest, [`Portfolixir MCP server listening on http://127.0.0.1:${port}/mcp`, ""]);

        const base = `http://127.0.0.1:${port}`;
        const call = {
          jsonrpc: "2.0",
          id: 3,
          method: "tools/call",
          params: { name: toolName, arguments: toolArguments }
        };

        const anonymous = await postMcp(base, call, {});
        assert.equal(anonymous.status, 401, anonymous.body);
        assert.deepEqual(JSON.parse(anonymous.body), { errors: { detail: "unauthorized" } });
        assert.deepEqual(api.hits, [], "a refused request never reaches the API");

        const bearer = { authorization: `Bearer ${plainToken}` };
        const initialize = await postMcp(
          base,
          { jsonrpc: "2.0", id: 1, method: "initialize", params: initializeParams },
          bearer
        );
        assert.equal(initialize.status, 200, initialize.body);
        assert.equal(initialize.messages.length, 1, initialize.body);

        const negotiated = { ...bearer, "mcp-protocol-version": LATEST_PROTOCOL_VERSION };
        const initialized = await postMcp(
          base,
          { jsonrpc: "2.0", method: "notifications/initialized" },
          negotiated
        );
        assert.equal(initialized.status, 202, initialized.body);
        assert.deepEqual(initialized.messages, []);

        const list = await postMcp(
          base,
          { jsonrpc: "2.0", id: 2, method: "tools/list", params: {} },
          negotiated
        );
        assert.equal(list.status, 200, list.body);
        assert.equal(list.messages.length, 1, list.body);

        const named = await send(
          { port },
          { ...jsonHeaders, ...negotiated, host: "mcp.example.test" },
          JSON.stringify({ jsonrpc: "2.0", id: 4, method: "tools/list", params: {} })
        );
        assert.equal(named.status, 200, `under a name the operator added: ${named.body}`);

        const answered = await postMcp(base, call, negotiated);
        assert.equal(answered.status, 200, answered.body);
        assert.equal(answered.messages.length, 1, answered.body);

        assertConversation(
          { initialize: initialize.messages[0], list: list.messages[0], call: answered.messages[0] },
          api,
          "streamable HTTP",
          "read"
        );
      } finally {
        await companion.stop();
        await api.close();
      }
    }
  );

  // User story (#761, #992, #1043):
  // As an operator who starts the companion with a setting it cannot run
  // under,
  // I want it to stop with one line naming the variable or the address, and
  // the cause,
  // so that I am not told it listens while it serves nothing, and it runs
  // neither on a port I did not choose nor with more tools than I meant.
  //
  // Acceptance criteria:
  // - `node dist/index.js` exits 1, and stderr is that one line: no
  //   "listening" line, no stack trace, no token.
  it("exits 1 with one line naming what stops it", { timeout: 60_000 }, async () => {
    const holder = createNetServer();
    holder.listen(0, "127.0.0.1");
    await once(holder, "listening");
    const { port } = holder.address() as AddressInfo;

    const stops: Array<[what: string, env: Record<string, string>, line: string]> = [
      ["no API token", { PORTFOLIXIR_MCP_TRANSPORT: "stdio" }, "PORTFOLIXIR_API_TOKEN is required"],
      [
        "a profile beside the read-only switch it contradicts",
        { ...stdioEnv(noApi), PORTFOLIXIR_MCP_PROFILE: "book", PORTFOLIXIR_MCP_READ_ONLY: "true" },
        "PORTFOLIXIR_MCP_PROFILE=book contradicts PORTFOLIXIR_MCP_READ_ONLY=true; unset one of them " +
          "(PORTFOLIXIR_MCP_READ_ONLY=true means PORTFOLIXIR_MCP_PROFILE=read)"
      ],
      [
        "a transport it does not speak",
        { ...stdioEnv(noApi), PORTFOLIXIR_MCP_TRANSPORT: "sse" },
        "Unsupported PORTFOLIXIR_MCP_TRANSPORT: sse"
      ],
      [
        "HTTP without its own token",
        { ...httpEnv(noApi, port), PORTFOLIXIR_MCP_TOKEN: "" },
        "PORTFOLIXIR_MCP_TOKEN is required when PORTFOLIXIR_MCP_TRANSPORT=http"
      ],
      [
        "a port that is no port",
        httpEnv(noApi, "4001x"),
        'PORTFOLIXIR_MCP_PORT must be a whole number from 1 to 65535, or unset (4001); it is set to "4001x"'
      ],
      [
        "a port another listener holds",
        httpEnv(noApi, port),
        `Portfolixir MCP server could not listen on http://127.0.0.1:${port}/mcp: EADDRINUSE (the port is in use)`
      ]
    ];

    try {
      for (const [what, env, line] of stops) {
        assert.deepEqual(await exitOf(env), { code: 1, stderr: `${line}\n` }, what);
      }
    } finally {
      holder.close();
      await once(holder, "close");
    }
  });

  // User story:
  // As the operator who starts the companion against an API on another host
  // over plain http,
  // I want the built companion to say so once on stderr and start all the
  // same,
  // so that the hint stands where I read a start, and nothing I run stops.
  //
  // Acceptance criteria:
  // - With a plain-http base beyond this machine the built companion starts,
  //   over stdio where no transport is named (it ends with its input, exit
  //   0), and stderr is one line naming the variable and the host. The line
  //   does not carry the API token.
  // - Nothing is contacted: the companion calls the API for a tool only.
  //   The address is one reserved for documentation.
  it("warns once at start when the API token would cross a plain-http link, and starts", { timeout: 60_000 }, async () => {
    const { code, stderr } = await exitOf({
      PORTFOLIXIR_API_BASE_URL: "http://192.0.2.10:4000",
      PORTFOLIXIR_API_TOKEN: apiToken
    });

    assert.equal(code, 0, stderr);
    assert.match(stderr, /^PORTFOLIXIR_API_BASE_URL is plain http to 192\.0\.2\.10[^\n]*\n$/);
    assert.ok(!stderr.includes(apiToken), "the line carries the API token");
  });

  // User story:
  // As the operator whose environment switches on Node's proxy for every Node
  // tool, in whatever way of writing,
  // I want the built companion to stop however the switch is written,
  // so that its API calls, and with them the API token and my records, never
  // go through a third process.
  //
  // Acceptance criteria:
  // - For every way of writing the switch (the variable; the flag on the
  //   command line or in NODE_OPTIONS, with hyphens or underscores, in
  //   double quotes, with a value; a configuration file): where this Node
  //   itself sends a request through the proxy, the built companion, given
  //   the same options and variables, does not start. It exits 1 naming
  //   NO_PROXY and the API host, and neither the API nor the proxy stand-in
  //   receives a connection.
  // - The runtime is the judge, so the test names no spelling as on or off
  //   (Node 26.13 reads `=false` after the flag as the flag given). Only the
  //   three documented spellings are held to send through the proxy, on a
  //   Node this package supports.
  describe("where Node sends through the proxy, refuses to start", { concurrency: true }, () => {
    for (const [spelling, nodeOptions, env, documented] of proxySwitchSpellings) {
      it(`with ${spelling}`, { timeout: 60_000 }, async () => {
        const throughProxy = await nodeSendsThroughProxy(nodeOptions, env);

        if (documented && Number(process.versions.node.split(".")[0]) >= 26) {
          assert.equal(throughProxy, true, `Node ${process.version} did not send its own request through the proxy`);
        }

        const api = await startFakeApi();
        const proxy = await startProxyStandIn();

        try {
          const { code, stderr } = await exitOf(
            { ...stdioEnv(api.baseUrl), HTTP_PROXY: proxy.url, NO_PROXY: "localhost", ...env },
            nodeOptions
          );

          assert.deepEqual(api.hits, []);
          assert.equal(proxy.connections(), 0, "the proxy stand-in received a connection");

          if (throughProxy) {
            assert.equal(code, 1, `the companion started; stderr: ${stderr || "(empty)"}`);
            assert.match(stderr, /NO_PROXY/);
            assert.match(stderr, /127\.0\.0\.1/);
            assert.doesNotMatch(stderr, /^\s+at /m, "no stack trace");
          }
        } finally {
          await api.close();
          await proxy.close();
        }
      });
    }
  });
});
