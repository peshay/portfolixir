import assert from "node:assert/strict";
import { once } from "node:events";
import { createServer, request as httpRequest } from "node:http";
import type { AddressInfo } from "node:net";
import { describe, it } from "node:test";

import express from "express";

import {
  allowedHostsFor,
  allowedOriginsFor,
  createHttpApp,
  mcpGate,
  type GateStep
} from "../src/http.js";
import { createPortfolixirMcpServer } from "../src/server.js";

// THE GATE IN FRONT OF THE COMPANION, FOR BOTH REVISIONS (Sprint 42 R2;
// ADR-0002's amendment of 2026-12-18, points 2 and 3). The Host guard, the
// Origin guard and the token gate with its throttle answer a request of the
// older handshake and one of the current revision alike, before its body
// is read and before a server is made for it; GET and DELETE on /mcp answer
// 405. Every request here is raw, so the test sets the Host itself, and
// none reaches the API.

const token = "gate-test-mcp-bearer-5b9e2d7a1c4f8063";
const unreachableApi = {
  request: async () => {
    throw new Error("the API is not reached by these requests");
  }
};

interface Answer {
  status: number;
  body: string;
}

function raw(port: number, method: string, headers: Record<string, string>, body?: string): Promise<Answer> {
  return new Promise((resolve, reject) => {
    const request = httpRequest({ host: "127.0.0.1", port, path: "/mcp", method, headers }, (response) => {
      let text = "";
      response.setEncoding("utf8");
      response.on("data", (chunk: string) => (text += chunk));
      response.on("end", () => resolve({ status: response.statusCode ?? 0, body: text }));
    });
    request.setTimeout(5_000, () => request.destroy(new Error(`${method} /mcp: nothing within 5 s`)));
    request.on("error", reject);
    request.end(body);
  });
}

// One request of each revision, as the SDK's clients send them.
const revisions = {
  handshake: {
    headers: {} as Record<string, string>,
    body: JSON.stringify({
      jsonrpc: "2.0",
      id: 1,
      method: "initialize",
      params: {
        protocolVersion: "2025-11-25",
        capabilities: {},
        clientInfo: { name: "portfolixir-gate-test", version: "0.0.0" }
      }
    })
  },
  current: {
    headers: { "mcp-method": "tools/list", "mcp-protocol-version": "2026-07-28" } as Record<string, string>,
    body: JSON.stringify({
      jsonrpc: "2.0",
      id: 1,
      method: "tools/list",
      params: {
        _meta: {
          "io.modelcontextprotocol/protocolVersion": "2026-07-28",
          "io.modelcontextprotocol/clientInfo": { name: "portfolixir-gate-test", version: "0.0.0" },
          "io.modelcontextprotocol/clientCapabilities": {}
        }
      }
    })
  }
} as const;

type Revision = keyof typeof revisions;

interface App {
  port: number;
  servers(): number;
  close(): Promise<void>;
}

// The companion's app on a loopback port, counting the servers it makes;
// `gate` rebuilds the gate's steps for an attack.
async function startApp(gate?: (steps: GateStep[], makeServer: () => void) => GateStep[]): Promise<App> {
  const listener = createServer();
  listener.listen(0, "127.0.0.1");
  await once(listener, "listening");
  const port = (listener.address() as AddressInfo).port;
  let servers = 0;
  const serverFactory = () => {
    servers += 1;
    return createPortfolixirMcpServer(unreachableApi);
  };
  const options = {
    client: unreachableApi,
    token,
    allowedHosts: allowedHostsFor("127.0.0.1", port),
    allowedOrigins: allowedOriginsFor("127.0.0.1", port),
    serverFactory
  };
  const steps = mcpGate(options);
  listener.on(
    "request",
    createHttpApp(options, gate ? gate(steps, () => void serverFactory()) : steps)
  );

  return {
    port,
    servers: () => servers,
    close: async () => {
      listener.closeAllConnections();
      listener.close();
      await once(listener, "close");
    }
  };
}

// What the gate must answer, for each revision; each line names the step
// that answered otherwise. An empty list is a gate that holds.
async function gateFindings(app: App): Promise<string[]> {
  const findings: string[] = [];
  const host = `127.0.0.1:${app.port}`;
  const bearer = `Bearer ${token}`;
  const base = { "content-type": "application/json", accept: "application/json, text/event-stream" };
  const oversized = JSON.stringify({ padding: "a".repeat(2 * 1024 * 1024) });

  const expect = async (
    what: string,
    step: string,
    status: number,
    headers: Record<string, string>,
    body: string
  ): Promise<void> => {
    const before = app.servers();
    const answer = await raw(app.port, "POST", headers, body);

    if (answer.status !== status) {
      findings.push(`${step}: ${what} was answered ${answer.status}, not ${status}`);
    }

    if (app.servers() !== before) {
      findings.push(`servers: ${what} made ${app.servers() - before} server(s) before it was refused`);
    }
  };

  for (const revision of Object.keys(revisions) as Revision[]) {
    const { headers, body } = revisions[revision];
    const sent = { ...base, ...headers };

    await expect(`a foreign Host (${revision})`, "host", 403, { ...sent, host: "rebound.example", authorization: bearer }, body);
    await expect(
      `a foreign Origin (${revision})`,
      "origin",
      403,
      { ...sent, host, origin: "http://rebound.example", authorization: bearer },
      body
    );
    await expect(`no token (${revision})`, "token", 401, { ...sent, host }, body);
    await expect(`a wrong token (${revision})`, "token", 401, { ...sent, host, authorization: `Bearer ${"w".repeat(token.length)}` }, body);
    // The body is not read before the token: a malformed one without a
    // token is the token's refusal, not the parser's.
    await expect(`a malformed body without a token (${revision})`, "token", 401, { ...sent, host }, "{");
    await expect(`a body over the limit (${revision})`, "body", 413, { ...sent, host, authorization: bearer }, oversized);
  }

  // A source the throttle has locked: a wrong token is answered 429 in
  // either revision, before a server is made.
  for (let attempt = 0; attempt < 10; attempt += 1) {
    await raw(app.port, "POST", { ...base, host, authorization: "Bearer wrong" }, revisions.handshake.body);
  }

  for (const revision of Object.keys(revisions) as Revision[]) {
    const { headers, body } = revisions[revision];
    await expect(
      `a wrong token from a locked source (${revision})`,
      "token",
      429,
      { ...base, ...headers, host, authorization: "Bearer wrong" },
      body
    );
  }

  // The right request of each revision passes, and makes its server: the
  // count above counts.
  for (const revision of Object.keys(revisions) as Revision[]) {
    const { headers, body } = revisions[revision];
    const before = app.servers();
    const answer = await raw(app.port, "POST", { ...base, ...headers, host, authorization: bearer }, body);

    if (answer.status !== 200) {
      findings.push(`pass: the right request (${revision}) was answered ${answer.status}: ${answer.body}`);
    }

    if (app.servers() === before) {
      findings.push(`pass: the right request (${revision}) made no server`);
    }
  }

  return findings;
}

describe("the gate in front of the companion", () => {
  // User story (Sprint 42 R2; ADR-0002's amendment of 2026-12-18, point 3):
  // As an MCP client of either revision,
  // I want GET and DELETE on /mcp answered 405,
  // so that no stream is held open that never carries a message, and no
  // session is ended that never existed.
  //
  // Acceptance criteria:
  // - GET /mcp and DELETE /mcp with the token are answered 405 at once.
  it("answers GET and DELETE on /mcp with 405", async () => {
    const app = await startApp();

    try {
      for (const method of ["GET", "DELETE"]) {
        const answer = await raw(app.port, method, {
          host: `127.0.0.1:${app.port}`,
          accept: "text/event-stream",
          authorization: `Bearer ${token}`
        });
        assert.equal(answer.status, 405, `${method}: ${answer.body}`);
      }
    } finally {
      await app.close();
    }
  });

  // User story (Sprint 42 R2; ADR-0002's amendment of 2026-12-18, point 2):
  // As the operator whose companion listens over HTTP,
  // I want the Host guard, the Origin guard and the token gate with its
  // throttle to answer a request of the current revision as they answer
  // one of the older handshake, before its body is read and before a
  // server is made,
  // so that the revision a client speaks opens no way around the gate.
  //
  // Acceptance criteria:
  // - In each revision: a foreign Host 403, a foreign Origin 403, no token
  //   and a wrong token 401, a malformed body without a token 401, a body
  //   over the limit 413, a wrong token from a locked source 429; none of
  //   them makes a server.
  // - The right request of each revision is answered 200 and makes its
  //   server.
  it("refuses a request of either revision before a body is read or a server is made", async () => {
    const app = await startApp();

    try {
      assert.deepEqual(await gateFindings(app), []);
    } finally {
      await app.close();
    }
  });

  // The test's own attack (story workflow, the fifth rule): each guard
  // removed in turn, the body's limit lifted, and a server made ahead of
  // the gate; each is named.
  const attacks: Array<[string, (steps: GateStep[], makeServer: () => void) => GateStep[], RegExp]> = [
    ["the Host guard removed", (steps) => steps.filter((step) => step.name !== "host"), /^host: a foreign Host/],
    ["the Origin guard removed", (steps) => steps.filter((step) => step.name !== "origin"), /^origin: a foreign Origin/],
    ["the token gate removed", (steps) => steps.filter((step) => step.name !== "token"), /^token: no token/],
    [
      "the body's limit lifted",
      (steps) =>
        steps.map((step) =>
          step.name === "body" ? { name: "body", handler: express.json({ limit: "100mb" }) } : step
        ),
      /^body: a body over the limit/
    ],
    [
      "a server made ahead of the gate",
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

  for (const [attack, rebuild, named] of attacks) {
    it(`names ${attack}`, async () => {
      const app = await startApp(rebuild);

      try {
        const findings = await gateFindings(app);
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
