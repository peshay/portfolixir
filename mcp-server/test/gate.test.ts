import assert from "node:assert/strict";
import { STATUS_CODES } from "node:http";
import { describe, it } from "node:test";

import express from "express";

import { createHttpApp, MCP_MAX_LISTEN_STREAMS, type GateStep } from "../src/http.js";
import { createPortfolixirMcpServer } from "../src/server.js";
import {
  bearer,
  currentMeta,
  currentRevision,
  handshakeRevision,
  type HttpApp,
  type HttpAppSetup,
  jsonHeaders,
  send,
  startHttpApp
} from "./support/http-app.js";
import { unreachableApi } from "./support/recording-client.js";

// The companion's HTTP app on a loopback port: the gate in front of it (the
// Host guard, the Origin guard, the token with its throttle, the body's
// limit), what it answers past the gate, and what it logs. Every request is
// raw, so the test sets the Host itself. The names, the tokens and the locks
// the gate compares with stand in http.test.ts; what an agent reads through
// it, in revisions.test.ts and transport.test.ts.

// One request of each revision, as the SDK's clients send them.
const revisions = {
  handshake: {
    headers: jsonHeaders as Record<string, string>,
    body: JSON.stringify({
      jsonrpc: "2.0",
      id: 1,
      method: "initialize",
      params: {
        protocolVersion: handshakeRevision,
        capabilities: {},
        clientInfo: { name: "portfolixir-gate-test", version: "0.0.0" }
      }
    })
  },
  current: {
    headers: { ...jsonHeaders, "mcp-method": "tools/list", "mcp-protocol-version": currentRevision },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/list", params: { _meta: currentMeta } })
  }
};

interface CountingApp extends HttpApp {
  /** How many servers were made. */
  servers(): number;
}

// The app, counting the servers it makes; `gate` rebuilds the gate's steps
// for an attack.
async function startCountingApp(
  setup: HttpAppSetup = {},
  gate?: (steps: GateStep[], makeServer: () => void) => GateStep[]
): Promise<CountingApp> {
  let servers = 0;
  const serverFactory = () => {
    servers += 1;
    return createPortfolixirMcpServer(unreachableApi);
  };
  const app = await startHttpApp({
    ...setup,
    serverFactory,
    gate: gate && ((steps) => gate(steps, serverFactory))
  });

  return { ...app, servers: () => servers };
}

const wrong = `Bearer ${"w".repeat(bearer.length - "Bearer ".length)}`;
const oversized = JSON.stringify({ padding: "a".repeat(2 * 1024 * 1024) });

/** What is sent, the status and the detail it is answered, what it sets beside its revision's headers, and its body. */
type Refusal = [what: string, status: number, detail: string, headers: Record<string, string>, body?: string];

// What each step of the gate refuses, in the order the gate asks. A request
// carries every fault a later step would name, so the answer says which step
// gave it. Each of the first two steps refuses at least ten wrong tokens over
// both revisions: were one counted as a failed attempt, the token's rows
// after them would be answered 429.
function refusals(port: number): Record<GateStep["name"], Refusal[]> {
  const host = `127.0.0.1:${port}`;
  const foreignHosts = [
    "rebound.example",
    `rebound.example:${port}`,
    "127.0.0.1:1",
    `localhost:${port + 1}`,
    // A loopback name without the port is port 80, not the listener's.
    "127.0.0.1",
    "localhost"
  ];
  const foreignOrigins = [
    "https://rebound.example",
    `http://rebound.example:${port}`,
    `http://localhost:${port + 1}`,
    `http://127.0.0.1:${port + 1}`,
    "http://localhost"
  ];

  return {
    host: [
      ["a foreign Host with the token", 403, "host not allowed", { host: "rebound.example", authorization: bearer }],
      ...foreignHosts.map(
        (foreign): Refusal => [
          `the foreign Host ${foreign}`,
          403,
          "host not allowed",
          { host: foreign, origin: "https://rebound.example", authorization: wrong },
          "{"
        ]
      )
    ],
    origin: [
      ...foreignOrigins.map(
        (origin): Refusal => [
          `the foreign Origin ${origin} with the token`,
          403,
          "origin not allowed",
          { host, origin, authorization: bearer }
        ]
      ),
      ...foreignOrigins.map(
        (origin): Refusal => [
          `the foreign Origin ${origin}`,
          403,
          "origin not allowed",
          { host, origin, authorization: wrong },
          "{"
        ]
      )
    ],
    token: [
      ["no token", 401, "unauthorized", { host: `localhost:${port}` }],
      ["a wrong token", 401, "unauthorized", { host, authorization: wrong }],
      // The body is not read before the token: neither is the parser's refusal.
      ["a malformed body without a token", 401, "unauthorized", { host }, "{"],
      ["a body over the limit without a token", 401, "unauthorized", { host }, oversized]
    ],
    body: [
      ["a malformed body", 400, STATUS_CODES[400]!, { host, authorization: bearer }, "{"],
      ["a body over the limit", 413, STATUS_CODES[413]!, { host, authorization: bearer }, oversized]
    ]
  };
}

// What the named steps answer otherwise than they must, for each revision,
// each line led by its step. An empty list is a gate that holds.
async function gateFindings(
  app: CountingApp,
  steps: Array<GateStep["name"]> = ["host", "origin", "token", "body"]
): Promise<string[]> {
  const findings: string[] = [];

  for (const step of steps) {
    for (const [revision, { headers, body }] of Object.entries(revisions)) {
      for (const [what, status, detail, own, sent = body] of refusals(app.port)[step]) {
        const before = app.servers();
        const answer = await send(app, { ...headers, ...own }, sent);

        // The whole answer: no message, no stack trace and no path beside it.
        if (answer.status !== status || answer.body !== JSON.stringify({ errors: { detail } })) {
          findings.push(`${step}: ${what} (${revision}) was answered ${answer.status} ${answer.body.slice(0, 200)}`);
        }

        if (!answer.headers["content-type"]?.startsWith("application/json")) {
          findings.push(`${step}: ${what} (${revision}) was answered ${answer.headers["content-type"]}`);
        }

        if (app.servers() !== before) {
          findings.push(`servers: ${what} (${revision}) made ${app.servers() - before} server(s) before it was refused`);
        }
      }
    }
  }

  return findings;
}

describe("the gate in front of the companion", () => {
  // User story (ADR-0002, amendment of 2026-12-18, point 2; #956):
  // As the operator whose companion listens over HTTP,
  // I want a request's Host, then its Origin, then its token checked before
  // its body is read and before a server is made, in either revision of the
  // protocol, and every refusal answered as a short JSON error,
  // so that a page that rebinds its own name onto my loopback, a page on
  // another port of it and a caller without the token cannot drive the
  // companion, whatever revision they speak, and no answer carries a stack
  // trace or a local path.
  //
  // Acceptance criteria:
  // - In each revision: a foreign Host and a foreign Origin 403, no token and
  //   a wrong token 401, a malformed body 400 and one over the limit 413, but
  //   401 without the token; each as {"errors": {"detail": …}} and nothing
  //   else, and none of them makes a server.
  // - A loopback name under another port than the listener's, or under none,
  //   is foreign, as Host and as Origin.
  // - A refused Host or Origin counts no failed token attempt.
  it("refuses a request of either revision before a body is read or a server is made", async () => {
    const app = await startCountingApp();

    try {
      assert.deepEqual(await gateFindings(app), []);
    } finally {
      await app.close();
    }
  });

  // Acceptance criteria:
  // - From the tenth wrong token of a source on, a wrong token is answered
  //   429 with Retry-After in either revision, and no server is made.
  it("answers a wrong token from a locked source with 429 in either revision", async () => {
    const app = await startCountingApp();
    const host = `127.0.0.1:${app.port}`;

    try {
      for (let attempt = 0; attempt < 10; attempt += 1) {
        assert.equal((await send(app, { ...jsonHeaders, host, authorization: wrong }, "{}")).status, 401);
      }

      for (const [revision, { headers, body }] of Object.entries(revisions)) {
        const answer = await send(app, { ...headers, host, authorization: wrong }, body);
        assert.equal(answer.status, 429, revision);
        assert.match(answer.headers["retry-after"] ?? "", /^\d+$/, revision);
      }

      assert.equal(app.servers(), 0);
    } finally {
      await app.close();
    }
  });

  // User story (#956, #1137):
  // As an operator who binds the companion to a name or an IPv6 address, or
  // reaches it under a name I added,
  // I want a request under the Host of the URL the companion prints, or under
  // the name as a browser writes it, to reach the MCP server,
  // so that the companion's own guard does not refuse it.
  //
  // Acceptance criteria:
  // - The loopback names with the listener's port pass, each as Host and as
  //   Origin, and a request without an Origin does; each makes a server.
  // - Under an IPv6 bind `[address]:port` passes, the bare form is refused.
  // - A name configured with capitals passes in lower case, with the
  //   listener's port, without one, or under the port it carries itself.
  it("lets the right request of either revision through, under each name the companion answers to", async () => {
    const rows: Array<[what: string, setup: HttpAppSetup, passes: (port: number) => string[]]> = [
      ["on loopback", {}, (port) => [`127.0.0.1:${port}`, `localhost:${port}`, `[::1]:${port}`]],
      ["bound to an IPv6 address", { boundHost: "fd00::7" }, (port) => [`[fd00::7]:${port}`]],
      [
        "with capitals in its names",
        { boundHost: "MyBox.LAN", extraHosts: ["MCP.Example.LAN", "LocalHost:6274"] },
        (port) => [`mybox.lan:${port}`, `mcp.example.lan:${port}`, "mcp.example.lan", "localhost:6274"]
      ]
    ];

    for (const [what, setup, passes] of rows) {
      const app = await startCountingApp(setup);

      try {
        for (const [revision, { headers, body }] of Object.entries(revisions)) {
          for (const host of passes(app.port)) {
            for (const origin of [{}, { origin: `http://${host}` }] as Array<Record<string, string>>) {
              const before = app.servers();
              const answer = await send(app, { ...headers, ...origin, host, authorization: bearer }, body);

              assert.equal(answer.status, 200, `${what}, ${host} (${revision}): ${answer.body}`);
              assert.match(answer.body, /"name":"portfolixir[."]/, `${what}, ${host} (${revision})`);
              assert.equal(app.servers(), before + 1, `${what}, ${host} (${revision}): the servers made`);
            }
          }
        }

        const bare = await send(app, { ...jsonHeaders, host: `fd00::7:${app.port}`, authorization: bearer }, "{}");
        assert.equal(bare.status, 403, `${what}: ${bare.body}`);
      } finally {
        await app.close();
      }
    }
  });

  // The gate's own attack: each guard removed in turn, the body's limit
  // lifted, and a server made ahead of the gate; the rows of that step name
  // it.
  const attacks: Array<
    [string, GateStep["name"], (steps: GateStep[], makeServer: () => void) => GateStep[], RegExp]
  > = [
    ["the Host guard removed", "host", (steps) => steps.filter((step) => step.name !== "host"), /^host: a foreign Host/],
    [
      "the Origin guard removed",
      "origin",
      (steps) => steps.filter((step) => step.name !== "origin"),
      /^origin: the foreign Origin/
    ],
    ["the token gate removed", "token", (steps) => steps.filter((step) => step.name !== "token"), /^token: no token/],
    [
      "the body's limit lifted",
      "body",
      (steps) =>
        steps.map((step) =>
          step.name === "body" ? { name: "body", handler: express.json({ limit: "100mb" }) } : step
        ),
      /^body: a body over the limit/
    ],
    [
      "a server made ahead of the gate",
      "host",
      (steps, makeServer) => [
        {
          name: "host",
          handler: (_req, _res, next) => {
            makeServer();
            next();
          }
        },
        ...steps
      ],
      /^servers: a foreign Host/
    ]
  ];

  for (const [attack, step, rebuild, named] of attacks) {
    it(`names ${attack}`, async () => {
      const app = await startCountingApp({}, rebuild);

      try {
        const findings = await gateFindings(app, [step]);
        assert.ok(
          findings.some((finding) => named.test(finding)),
          `${attack}: ${JSON.stringify(findings)}`
        );
      } finally {
        await app.close();
      }
    });
  }
});

describe("the companion's app, past the gate", () => {
  // User story (ADR-0002, amendment of 2026-12-18, point 3):
  // As an MCP client of either revision, or one pointed at the wrong path,
  // I want GET and DELETE on /mcp answered 405, and any other path 404 in the
  // same short JSON as the companion's other errors,
  // so that no stream is held open that never carries a message, no session
  // is ended that never existed, and no answer is Express's HTML page.
  //
  // Acceptance criteria:
  // - GET /mcp and DELETE /mcp with the token are answered 405 at once.
  // - Any method on another path is answered 404 {"errors": {"detail": "Not
  //   Found"}} as JSON, and 401 without the token.
  it("answers GET and DELETE on /mcp with 405 and another path with a JSON 404", async () => {
    const app = await startHttpApp();
    const host = `127.0.0.1:${app.port}`;

    try {
      for (const method of ["GET", "DELETE"]) {
        const headers = { host, accept: "text/event-stream", authorization: bearer };
        const answer = await send(app, headers, undefined, { method });
        assert.equal(answer.status, 405, `${method}: ${answer.body}`);
      }

      for (const method of ["GET", "POST"]) {
        const answer = await send(app, { host, authorization: bearer }, undefined, { method, path: "/elsewhere" });
        assert.equal(answer.status, 404, method);
        assert.match(answer.headers["content-type"] ?? "", /^application\/json/, method);
        assert.equal(answer.body, JSON.stringify({ errors: { detail: "Not Found" } }), method);
      }

      assert.equal((await send(app, { host }, undefined, { method: "GET", path: "/elsewhere" })).status, 401);
    } finally {
      await app.close();
    }
  });

  // Express's own last-resort handler renders a stack trace in any other mode.
  it("runs in Express's production mode whatever NODE_ENV says", () => {
    const app = createHttpApp({ client: unreachableApi, token: "t", allowedHosts: [], allowedOrigins: [] });

    assert.equal(app.get("env"), "production");
  });

  // Every line written to stderr while `run` runs.
  async function stderrOf(run: () => Promise<void>): Promise<string[]> {
    const lines: string[] = [];
    const original = console.error;
    console.error = (...args: unknown[]) => void lines.push(args.map(String).join(" "));

    try {
      await run();
    } finally {
      console.error = original;
    }

    return lines;
  }

  // User story:
  // As the operator who reads the companion's log,
  // I want a failure while a server is made or a request is served logged
  // by its stack, and a client's refused request not logged,
  // so that a 500 is never answered without a trace, and the log holds no
  // noise a client causes.
  //
  // Acceptance criteria:
  // - A factory that throws: each revision's request is answered 500
  //   without the error's text, and stderr carries the error's message.
  // - GET /mcp (405) and a revision the companion does not speak (-32022)
  //   write nothing to stderr.
  it("logs a failure inside the handler by its stack, and no refused request", async () => {
    let failing = true;
    const app = await startHttpApp({
      serverFactory: () => {
        if (failing) throw new Error("the factory failed for the test at /nowhere/factory.ts");
        return createPortfolixirMcpServer(unreachableApi);
      }
    });
    const passed = { host: `127.0.0.1:${app.port}`, authorization: bearer };

    try {
      for (const [revision, { headers, body }] of Object.entries(revisions)) {
        const logged = await stderrOf(async () => {
          const answer = await send(app, { ...headers, ...passed }, body);

          assert.equal(answer.status, 500, `${revision}: ${answer.body}`);
          assert.doesNotMatch(answer.body, /factory failed|nowhere/, revision);
        });

        assert.ok(
          logged.some((line) => line.includes("the factory failed for the test")),
          `${revision}: nothing logged: ${JSON.stringify(logged)}`
        );
      }

      failing = false;
      const refusals = await stderrOf(async () => {
        assert.equal((await send(app, passed, undefined, { method: "GET" })).status, 405);

        const { headers, body } = revisions.current;
        const unknown = await send(
          app,
          { ...headers, ...passed, "mcp-protocol-version": "2099-01-01" },
          body.replaceAll(currentRevision, "2099-01-01")
        );
        assert.equal(unknown.status, 400, unknown.body);
      });
      assert.deepEqual(refusals, [], "a refused request is not logged");
    } finally {
      await app.close();
    }
  });

  // User story (ADR-0002, amendment of 2026-12-18, point 3):
  // As the operator whose companion holds no stream of its own,
  // I want the current revision's listen streams, which never carry a
  // message here, bounded to a few,
  // so that a caller with the token cannot hold a thousand of them open.
  //
  // Acceptance criteria:
  // - MCP_MAX_LISTEN_STREAMS streams open; the next is refused with
  //   "Subscription limit reached".
  it("holds at most MCP_MAX_LISTEN_STREAMS listen streams open", async () => {
    const app = await startHttpApp();
    const opened: AbortController[] = [];
    const listen = () => {
      const abort = new AbortController();
      opened.push(abort);

      return fetch(app.url, {
        method: "POST",
        signal: abort.signal,
        headers: {
          ...revisions.current.headers,
          authorization: bearer,
          "mcp-method": "subscriptions/listen"
        },
        body: JSON.stringify({
          jsonrpc: "2.0",
          id: 1,
          method: "subscriptions/listen",
          params: { notifications: { toolsListChanged: true }, _meta: currentMeta }
        })
      });
    };

    try {
      for (let n = 0; n < MCP_MAX_LISTEN_STREAMS; n += 1) {
        const answer = await listen();
        assert.equal(answer.status, 200);
        assert.match(answer.headers.get("content-type") ?? "", /^text\/event-stream/);
      }

      assert.match(await (await listen()).text(), /Subscription limit reached/);
    } finally {
      for (const abort of opened) abort.abort();
      await app.close();
    }
  });
});
