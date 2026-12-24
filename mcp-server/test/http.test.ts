import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { Server } from "node:net";
import { describe, it } from "node:test";

import type { NextFunction, Request, Response } from "express";

import {
  allowedHostsFor,
  allowedOriginsFor,
  createFailureThrottle,
  isAllowedOrigin,
  isAuthorizedMcpRequest,
  mcpAuthMiddleware,
  mcpErrorHandler,
  mcpHost,
  mcpTokenWarning,
  mcpUrl,
  requireMcpPort,
  requireMcpToken,
  startHttpServer
} from "../src/http.js";

// What the companion's HTTP side decides without a request on a socket: the
// token it takes, the lock on wrong ones, the names it answers to, the
// address it binds, what an error reads as. The app that asks it stands in gate.test.ts, the started
// companion in transport.test.ts.

const soundToken = "k".repeat(32);

interface FakeResponse {
  statusCode: number;
  headers: Record<string, string>;
  body: unknown;
  nextCalled: boolean;
}

// A response that only notes what it is told, and whether the next handler
// was called.
function answered(): { outcome: FakeResponse; res: Response; next: NextFunction } {
  const outcome: FakeResponse = { statusCode: 200, headers: {}, body: undefined, nextCalled: false };

  const res = {
    status(code: number) {
      outcome.statusCode = code;
      return this;
    },
    set(name: string, value: string) {
      outcome.headers[name.toLowerCase()] = value;
      return this;
    },
    json(body: unknown) {
      outcome.body = body;
      return this;
    }
  } as unknown as Response;

  return { outcome, res, next: () => void (outcome.nextCalled = true) };
}

// One request through the auth middleware, with the peer address and the
// authorization header given; no socket is opened.
function authenticate(
  middleware: ReturnType<typeof mcpAuthMiddleware>,
  authorization: string | undefined,
  remoteAddress: string
): FakeResponse {
  const headers: Record<string, string | undefined> = { authorization };
  const { outcome, res, next } = answered();

  middleware(
    { get: (name: string) => headers[name.toLowerCase()], socket: { remoteAddress } } as unknown as Request,
    res,
    next
  );

  return outcome;
}

// Starts the listener on a listen that binds nothing: it notes what it is
// handed and fails as `fail` says. Answers with that and the refusal's line.
async function startUnbound(
  options: { host?: string; port?: number },
  fail: (server: Server) => void = (server) =>
    process.nextTick(() => server.emit("error", Object.assign(new Error("captured"), { code: "EACCES" })))
): Promise<{ bound: unknown[]; line: string }> {
  const original = Server.prototype.listen;
  let bound: unknown[] = [];

  Server.prototype.listen = function (this: Server, ...args: unknown[]) {
    bound = args.slice(0, 2);
    fail(this);
    return this;
  } as typeof Server.prototype.listen;

  try {
    await startHttpServer({ client: { request: async () => null }, token: soundToken, ...options });
  } catch (error) {
    return { bound, line: (error as Error).message };
  } finally {
    Server.prototype.listen = original;
  }

  throw new Error("the listener started");
}

describe("the companion's own token over HTTP", () => {
  // The comparison is length-guarded and constant-time (#761), so a header
  // that shares a prefix with the token is refused exactly like one that does
  // not, and a header of another length never reaches the compare.
  it("takes the configured bearer token whole, and nothing else", () => {
    assert.equal(isAuthorizedMcpRequest("Bearer mcp-token", "mcp-token"), true);
    assert.equal(isAuthorizedMcpRequest("Bearer mcp-token", " mcp-token\n"), true, "the setting is trimmed");

    for (const [sent, configured] of [
      ["Bearer wrong", "mcp-token"],
      ["Bearer mcp-tokem", "mcp-token"],
      ["Bearer mcp-tok", "mcp-token"],
      ["Bearer mcp-token-x", "mcp-token"],
      ["bearer mcp-token", "mcp-token"],
      ["Bearer  mcp-token", "mcp-token"],
      ["mcp-token", "mcp-token"],
      [undefined, "mcp-token"],
      [undefined, undefined],
      [undefined, ""],
      ["Bearer ", ""]
    ]) {
      assert.equal(isAuthorizedMcpRequest(sent, configured), false, `${sent} for ${configured}`);
    }
  });

  // User story (#761):
  // As an operator starting the companion over HTTP,
  // I want a missing, short or placeholder MCP token refused at start with the
  // variable named,
  // so that the companion holds its token to the same policy as the API token,
  // and never listens only to answer 401 forever.
  //
  // Acceptance criteria:
  // - A token shorter than the API token's 32-byte floor is refused.
  // - The value .env.example ships, read from the file, starts nothing, and the
  //   placeholders are refused whatever their length.
  // - No refusal carries the token, which the companion's log would keep.
  // - A sound token is returned, trimmed and otherwise unchanged.
  it("refuses a missing, a short or a placeholder token at start, never repeating it", () => {
    assert.equal(requireMcpToken(`  ${soundToken} `), soundToken);

    const short = "Zq7Lm2Xv9Kp4Wd6Hs8Jt3Rb5Nf1Gc0Y";
    const example = readFileSync(new URL("../../.env.example", import.meta.url), "utf8");
    const shipped = [...example.matchAll(/^PORTFOLIXIR_MCP_TOKEN=(.*)$/gm)].map((line) => line[1]);
    assert.equal(shipped.length, 1);

    const rows: Array<[token: string | undefined, refusal: RegExp]> = [
      [undefined, /^PORTFOLIXIR_MCP_TOKEN is required/],
      ["   ", /^PORTFOLIXIR_MCP_TOKEN is required/],
      [short, /^PORTFOLIXIR_MCP_TOKEN must be at least 32 bytes \(got 31\)/],
      [`replace-me-${short}`, /^PORTFOLIXIR_MCP_TOKEN is a placeholder/],
      [shipped[0], /^PORTFOLIXIR_MCP_TOKEN is (a placeholder|required)/],
      ...[
        "dev-api-token",
        "dev-mcp-token",
        "test-api-token",
        "replace-with-openssl-rand-base64-48",
        "changeme",
        "secret",
        "token",
        "password",
        "Example-token"
      ].map((placeholder): [string, RegExp] => [placeholder.padEnd(40, "0"), /^PORTFOLIXIR_MCP_TOKEN is a placeholder/])
    ];

    for (const [token, refusal] of rows) {
      assert.throws(
        () => requireMcpToken(token),
        (error: Error) => refusal.test(error.message) && !error.message.includes(short),
        String(token)
      );
    }
  });

  // User story (#1202):
  // As an operator whose companion listens over HTTP,
  // I want a token with few distinct characters named in a warning at start,
  // so that a hand-typed token the length floor accepts does not pass for a
  // random one: the lock on wrong tokens slows no guess.
  //
  // Acceptance criteria:
  // - A token of fewer than twelve distinct characters meets the floor, and
  //   the warning names PORTFOLIXIR_MCP_TOKEN, says how to generate one and
  //   never carries the token.
  // - A token generated as documented gets no warning.
  it("names a token with few distinct characters in a warning, never the token", () => {
    const random = Buffer.from(Array.from({ length: 48 }, (_, i) => ((i + 1) * 53 + 7) % 256)).toString("base64");

    for (const weak of ["a".repeat(32), "0123456789".repeat(3) + "01", "abcdefghijk".repeat(3)]) {
      assert.equal(requireMcpToken(weak), weak);
      const warning = mcpTokenWarning(weak);
      assert.ok(warning, weak);
      assert.match(warning, /PORTFOLIXIR_MCP_TOKEN/);
      assert.match(warning, /openssl rand -base64 48/);
      assert.ok(!warning.includes(weak));
    }

    for (const passes of [random, "abcdefghijkl".repeat(3)]) {
      assert.equal(mcpTokenWarning(passes), undefined, passes);
    }
  });
});

describe("the lock on a source of wrong tokens", () => {
  const source = "10.0.0.5";

  // Fails `source` as often as asked, at one moment.
  function failures(throttle: ReturnType<typeof createFailureThrottle>, count: number, now: number): void {
    for (let attempt = 0; attempt < count; attempt += 1) throttle.failure(source, now);
  }

  // Acceptance criteria:
  // - From the tenth failure on, a source is locked for two seconds, doubling
  //   with each further failure up to five minutes, the arithmetic of the
  //   API's own throttle.
  it("locks from the tenth failure for two seconds, doubling up to five minutes", () => {
    for (const [count, seconds] of [
      [9, undefined],
      [10, 2],
      [11, 4],
      [13, 16],
      [17, 256],
      [18, 300],
      [60, 300]
    ] as const) {
      const throttle = createFailureThrottle();
      failures(throttle, count, 1_000);

      assert.deepEqual(
        throttle.check(source, 1_000),
        seconds === undefined ? { locked: false } : { locked: true, retryAfter: seconds },
        `${count} failures`
      );
      assert.equal(throttle.check("10.0.0.6", 1_000).locked, false, "another source is unaffected");
    }
  });

  // User story:
  // As the operator whose MCP token someone guesses slowly,
  // I want a source's failure count kept for an hour after its last failure,
  // well past the longest lock,
  // so that waiting out a lock never resets the escalation, while a source
  // that stays quiet for over an hour starts afresh.
  it("keeps a source's failure count for an hour after its last failure", () => {
    let now = 10_000;
    const throttle = createFailureThrottle();
    failures(throttle, 10, now);

    now += 50 * 60;
    assert.equal(throttle.check(source, now).locked, false);
    failures(throttle, 1, now);
    assert.deepEqual(throttle.check(source, now), { locked: true, retryAfter: 4 }, "the eleventh, fifty minutes later");

    now += 61 * 60;
    failures(throttle, 9, now);
    assert.equal(throttle.check(source, now).locked, false, "the count starts afresh");
    failures(throttle, 1, now);
    assert.deepEqual(throttle.check(source, now), { locked: true, retryAfter: 2 });
  });

  // User story (#974):
  // As an operator whose host clients all reach the companion's published
  // port from one address,
  // I want repeated wrong tokens from a source answered 429, and my agent's
  // correct token let through while that address is locked,
  // so that guessing the MCP token is bounded the way guessing the API token
  // is, and a stale client sending an old token after a rotation never locks
  // my agent out.
  //
  // Acceptance criteria:
  // - Wrong tokens are answered 401 and counted; from a locked source 429 with
  //   Retry-After, and counted too, the lock in force or not.
  // - The right token reaches the next handler from a locked source, and the
  //   lock stays as it was.
  // - Once the lock has run out the right token clears the count.
  it("answers a locked source's wrong token with 429, and lets the correct one through", () => {
    let now = 1_000;
    const throttle = createFailureThrottle();
    const auth = mcpAuthMiddleware(soundToken, throttle, () => now);
    const wrong = () => authenticate(auth, "Bearer wrong", source);
    const right = () => authenticate(auth, `Bearer ${soundToken}`, source);

    for (let attempt = 1; attempt <= 10; attempt += 1) {
      assert.equal(wrong().statusCode, 401, `attempt ${attempt}`);
    }

    assert.equal(right().nextCalled, true);
    assert.deepEqual(throttle.check(source, now), { locked: true, retryAfter: 2 }, "the lock stays as it was");
    assert.deepEqual(wrong(), {
      statusCode: 429,
      headers: { "retry-after": "4" },
      body: { errors: { detail: "too many failed attempts; retry later" } },
      nextCalled: false
    });

    now += 4;
    assert.equal(wrong().statusCode, 401, "the lock has run out, and the failure counts");
    assert.equal(wrong().headers["retry-after"], "16");

    now += 16;
    assert.equal(right().nextCalled, true);
    assert.equal(wrong().statusCode, 401);
    assert.equal(throttle.check(source, now).locked, false, "the right token cleared the count");
  });

  // User story:
  // As an operator whose companion listens over HTTP,
  // I want the failed-token throttle to remember a bounded number of sources,
  // so that wrong tokens from many addresses cannot grow the companion's
  // memory for the whole retention hour.
  //
  // Acceptance criteria:
  // - After failures from more distinct sources than the cap, each in its own
  //   IPv6 /64, the throttle holds no more records than its cap, and a source
  //   locked before the flood is still locked after it.
  // - Every one of those wrong tokens is still answered 401.
  it("remembers a bounded number of failing sources and keeps a lock through a flood", () => {
    const now = 1_000;
    const throttle = createFailureThrottle();
    const auth = mcpAuthMiddleware(soundToken, throttle, () => now);
    failures(throttle, 10, now);

    for (let i = 1; i <= throttle.maxRecords + 5; i += 1) {
      const { statusCode } = authenticate(auth, "Bearer wrong", `2001:db8:0:${i.toString(16)}::1`);
      assert.equal(statusCode, 401, `source ${i}`);
    }

    assert.equal(throttle.maxRecords, 10_000);
    assert.equal(throttle.size(), throttle.maxRecords);
    assert.equal(throttle.check(source, now).locked, true);
  });
});

describe("the names and the address the companion answers under", () => {
  // User story (#956, #1137):
  // As an operator whose companion listens over HTTP,
  // I want a request's Host and a browser's Origin compared whole, name and
  // port, against the addresses the companion answers under,
  // so that a page served from another loopback port cannot drive it, while
  // the IPv6 loopback, a proxy name and a browser client I name still can.
  //
  // Acceptance criteria:
  // - The loopback names and the bound address, an IPv6 one in brackets as a
  //   Host header writes it, carry the listener's port only; a wildcard bind
  //   is no name a client sends.
  // - A name in PORTFOLIXIR_MCP_ALLOWED_HOSTS is listed with the port and
  //   without it (a proxy on 443 passes it bare), and an entry that carries
  //   its own port as it is. Capitals are written in lower case, as a browser
  //   sends them; a blank entry is none.
  it("lists the Hosts it answers under", () => {
    const loopback = ["127.0.0.1:4001", "localhost:4001", "[::1]:4001"];

    for (const [bound, extra, beside] of [
      ["127.0.0.1", [], []],
      ["::1", [], []],
      ["0.0.0.0", [], []],
      ["::", [], []],
      ["192.0.2.10", [], ["192.0.2.10:4001"]],
      ["fd00::7", [], ["[fd00::7]:4001"]],
      ["0.0.0.0", ["mcp.lan", "127.0.0.1:14001"], ["mcp.lan:4001", "mcp.lan", "127.0.0.1:14001"]],
      ["127.0.0.1", ["fd00::9", " ", ""], ["[fd00::9]:4001", "[fd00::9]"]],
      [
        "MyBox.LAN",
        [" MCP.Example.LAN ", "LocalHost:6274"],
        ["mybox.lan:4001", "mcp.example.lan:4001", "mcp.example.lan", "localhost:6274"]
      ]
    ] as const) {
      assert.deepEqual(allowedHostsFor(bound, 4001, ...extra), [...loopback, ...beside], `${bound}, ${extra}`);
    }
  });

  // Acceptance criteria:
  // - A request without an Origin (a non-browser client) passes.
  // - The names above pass over http, a name the operator added over https
  //   too; under another port, no port, or https they are refused, and so is
  //   a foreign or opaque origin and one not written as a browser writes it.
  it("admits an Origin only under a name and port it answers under", () => {
    const loopback = allowedOriginsFor("127.0.0.1", 4001);
    const named = allowedOriginsFor("0.0.0.0", 4001, " mcp.lan ", "localhost:6274", "");

    for (const [allowed, origins] of [
      [loopback, [undefined, "http://127.0.0.1:4001", "http://localhost:4001", "http://[::1]:4001"]],
      [
        named,
        ["https://mcp.lan", "http://mcp.lan", "http://mcp.lan:4001", "http://localhost:6274", "http://localhost:4001"]
      ],
      [allowedOriginsFor("fd00::7", 4001), ["http://[fd00::7]:4001"]]
    ] as const) {
      for (const origin of origins) assert.equal(isAllowedOrigin(origin, allowed), true, String(origin));
    }

    for (const [allowed, origins] of [
      [
        loopback,
        [
          "http://localhost:4002",
          "http://127.0.0.1:6274",
          "http://[::1]:5173",
          "http://localhost",
          "https://localhost:4001",
          "http://LOCALHOST:4001/",
          "https://example.com",
          "http://rebound.example:4001",
          "null",
          "file://"
        ]
      ],
      [named, ["https://mcp.lan:8443", "http://localhost:6275", "http://0.0.0.0:4001"]]
    ] as const) {
      for (const origin of origins) assert.equal(isAllowedOrigin(origin, allowed), false, origin);
    }
  });

  // User story (#1137):
  // As an operator who writes PORTFOLIXIR_MCP_HOST as a URL holds it
  // (`[::1]`), or leaves it blank or an empty pair of brackets,
  // I want the companion to bind the address I meant, the loopback default
  // where I named none, and to print a URL it answers under,
  // so that a blank value never opens the listener on every interface, which
  // is where Node binds an empty address, and a client that follows the URL is
  // not refused by the companion's own guard.
  it("binds the address its host names, loopback for none, and prints a URL it answers under", async () => {
    for (const [given, address, url] of [
      [undefined, "127.0.0.1", "http://127.0.0.1:4001/mcp"],
      ["", "127.0.0.1", "http://127.0.0.1:4001/mcp"],
      [" \t ", "127.0.0.1", "http://127.0.0.1:4001/mcp"],
      ["[]", "127.0.0.1", "http://127.0.0.1:4001/mcp"],
      [" [] ", "127.0.0.1", "http://127.0.0.1:4001/mcp"],
      ["[ ]", "127.0.0.1", "http://127.0.0.1:4001/mcp"],
      ["::1", "::1", "http://[::1]:4001/mcp"],
      ["[::1]", "::1", "http://[::1]:4001/mcp"],
      ["[ ::1 ]", "::1", "http://[::1]:4001/mcp"],
      ["fd00::7", "fd00::7", "http://[fd00::7]:4001/mcp"],
      ["localhost", "localhost", "http://localhost:4001/mcp"],
      [" 192.0.2.10 ", "192.0.2.10", "http://192.0.2.10:4001/mcp"]
    ] as const) {
      const what = JSON.stringify(given);
      const { bound, line } = await startUnbound({ host: given });

      assert.equal(mcpHost(given), address, what);
      assert.deepEqual(bound, [4001, address], what);
      assert.match(line, /^Portfolixir MCP server could not listen on /, what);
      assert.ok(line.includes(` ${url}: `), `${what}: ${line}`);
      assert.equal(mcpUrl(address, 4001), url, what);

      const { host, origin } = new URL(url);
      assert.ok(allowedHostsFor(address, 4001).includes(host), `${what}: ${host}`);
      assert.ok(allowedOriginsFor(address, 4001).includes(origin), `${what}: ${origin}`);
    }

    // An address given in brackets already is bracketed once.
    assert.equal(mcpUrl("[fd00::7]", 4002), "http://[fd00::7]:4002/mcp");
    assert.ok(allowedHostsFor("[fd00::7]", 4001).includes("[fd00::7]:4001"));
  });

  // User story (#1043):
  // As an operator who sets PORTFOLIXIR_MCP_PORT to something that is not a
  // port,
  // I want the companion to stop with a line naming the variable and the
  // value I set,
  // so that it neither listens on a port I did not choose nor reports NaN.
  it("reads a whole number from 1 to 65535 as the port, and names any other value", () => {
    for (const [value, port] of [
      [undefined, 4001],
      ["", 4001],
      ["  ", 4001],
      ["1", 1],
      [" 4002 ", 4002],
      ["65535", 65535]
    ] as const) {
      assert.equal(requireMcpPort(value), port, JSON.stringify(value));
    }

    for (const value of ["abc", "4001x", "0", "65536", "70000", "-1", "40.5", "4e3", "0x10"]) {
      assert.throws(
        () => requireMcpPort(value),
        {
          message:
            "PORTFOLIXIR_MCP_PORT must be a whole number from 1 to 65535, or unset (4001); " +
            `it is set to "${value}"`
        },
        value
      );
    }
  });

  // Acceptance criteria (#1043):
  // - A listen that fails, or that throws before it tries, rejects with one
  //   line naming the address and the cause: its code, with what it means
  //   where an operator meets it often, or its message where it has no code.
  it("names the address and the cause of a listen that fails", async () => {
    const coded = (code: string) => Object.assign(new Error("captured"), { code });

    for (const [error, cause] of [
      [coded("EADDRINUSE"), "EADDRINUSE (the port is in use)"],
      [coded("EACCES"), "EACCES (no permission to listen on the port)"],
      [coded("EADDRNOTAVAIL"), "EADDRNOTAVAIL (the host is not an address of this machine)"],
      [coded("ENOTFOUND"), "ENOTFOUND (the host name does not resolve)"],
      [coded("EPERM"), "EPERM"],
      [new Error("no code"), "no code"]
    ] as const) {
      const fails: Array<(server: Server) => void> = [
        (server) => process.nextTick(() => server.emit("error", error)),
        () => {
          throw error;
        }
      ];

      for (const fail of fails) {
        const { line } = await startUnbound({ host: "127.0.0.1", port: 4002 }, fail);
        assert.equal(line, `Portfolixir MCP server could not listen on http://127.0.0.1:4002/mcp: ${cause}`);
      }
    }
  });
});

describe("an error that reaches the companion's last handler", () => {
  // User story:
  // As the operator who reads the companion's log, and as the agent it
  // answers,
  // I want every error answered as its status's own words, and only the
  // companion's own failures logged,
  // so that no answer carries a message, a stack or a path, and a 500 always
  // leaves a trace.
  it("answers its status in the API's shape, and logs a 5xx by its stack", (t) => {
    const logged = t.mock.method(console, "error", () => undefined);
    const failed = new Error("failed at /nowhere/http.ts");

    const rows: Array<[error: unknown, status: number, detail: string, log?: unknown]> = [
      [{ status: 400 }, 400, "Bad Request"],
      [{ statusCode: 404 }, 404, "Not Found"],
      [{ status: 499 }, 499, "Error"],
      [Object.assign(failed, { status: 599 }), 599, "Error", failed.stack],
      [new Error("no status"), 500, "Internal Server Error", /no status/],
      [{ status: 399 }, 500, "Internal Server Error", "unexpected non-error thrown"],
      [{ status: 600 }, 500, "Internal Server Error", "unexpected non-error thrown"],
      [{ status: "404" }, 500, "Internal Server Error", "unexpected non-error thrown"],
      ["text", 500, "Internal Server Error", "unexpected non-error thrown"],
      [null, 500, "Internal Server Error", "unexpected non-error thrown"]
    ];

    for (const [error, status, detail, log] of rows) {
      const what = JSON.stringify(error);
      const answer = answered();
      logged.mock.resetCalls();
      mcpErrorHandler(error, {} as Request, answer.res, answer.next);

      assert.deepEqual(answer.outcome, { ...answered().outcome, statusCode: status, body: { errors: { detail } } }, what);
      const lines = logged.mock.calls.map((call) => String(call.arguments));
      assert.equal(lines.length, log === undefined ? 0 : 1, what);
      if (log instanceof RegExp) assert.match(lines[0], log);
      else if (log !== undefined) assert.equal(lines[0], log, what);
    }

    // An answer already begun is Express's to end.
    const begun = answered();
    Object.assign(begun.res, { headersSent: true });
    mcpErrorHandler(failed, {} as Request, begun.res, begun.next);
    assert.deepEqual(begun.outcome, { ...answered().outcome, nextCalled: true });
  });
});
