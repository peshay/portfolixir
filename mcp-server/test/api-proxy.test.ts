import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { apiProxyDecision, runtimeEnvProxy } from "../src/api-proxy.js";

// Every proxy address and credential here is synthetic; nothing is contacted.
// That this Node goes through a proxy for each way of writing its switch, and
// that a companion started with it stops, stands in transport.test.ts.
const base = "http://127.0.0.1:4000";
const secure = "https://portfolio.example.test";
const proxy = "http://synthetic-user:synthetic-pass@proxy.example.test:3128";

/** What it is, the API's base URL, the environment, Node's own options, and whether the runtime says its proxy is on. */
type Row = [what: string, base: string, env: NodeJS.ProcessEnv, execArgv?: string[], runtime?: boolean];

const decide = ([, url, env, execArgv = [], runtime = false]: Row) => apiProxyDecision(url, env, execArgv, runtime);

function assertDirect(rows: Row[]): void {
  for (const row of rows) assert.deepEqual(decide(row), { kind: "direct" }, row[0]);
}

// A refusal names NO_PROXY and the API's host, never the proxy's address.
function assertRefuses(rows: Row[]): void {
  for (const row of rows) {
    const decision = decide(row);

    assert.equal(decision.kind, "refuse", row[0]);
    assert.ok(decision.kind === "refuse" && decision.message.includes(`Add ${new URL(row[1]).hostname} to NO_PROXY`), row[0]);
    assert.doesNotMatch(decision.message, /synthetic|proxy\.example\.test/, row[0]);
  }
}

describe("the companion's API client and Node's environment proxy", () => {
  // User story:
  // As the operator running the companion in an environment where Node's
  // proxy is switched on,
  // I want the companion to refuse to start, naming NO_PROXY, whenever that
  // proxy would carry its API calls,
  // so that no proxy ever reads my API token or my records.
  //
  // Acceptance criteria:
  // - The proxy is on when the runtime says so, whatever the environment and
  //   Node's own options read: with the switch written a way the companion
  //   does not read itself, or written in neither (a configuration file).
  // - The companion's own reading of the three common spellings is a second
  //   vote: it can add a refusal, never take one away.
  // - With the proxy on and a proxy for the API's scheme (an https base falls
  //   back to HTTP_PROXY), and NO_PROXY not naming the API host, the companion
  //   refuses; NO_PROXY=localhost does not cover 127.0.0.1.
  // - With the switch off, no proxy for the scheme, or a NO_PROXY (or
  //   no_proxy) that names the host, or *, it starts.
  it("refuses to start naming NO_PROXY whenever the environment proxy would carry its API calls", () => {
    const set = { HTTP_PROXY: proxy, NO_PROXY: "localhost" };

    assertRefuses([
      ["the variable", base, { ...set, NODE_USE_ENV_PROXY: "1" }],
      ["the flag in NODE_OPTIONS", base, { http_proxy: proxy, NODE_OPTIONS: "--max-old-space-size=256 --use-env-proxy" }],
      ["the flag on the command line", base, set, ["--use-env-proxy"]],
      ["the runtime's word, the switch written nowhere", base, set, [], true],
      ["the runtime's word, the switch written another way", base, { ...set, NODE_OPTIONS: "--use_env_proxy" }, [], true],
      ["an https base, which falls back to HTTP_PROXY", secure, { NODE_USE_ENV_PROXY: "1", HTTP_PROXY: proxy }],
      ["an https base's own proxy", secure, { NODE_USE_ENV_PROXY: "1", HTTPS_PROXY: proxy }]
    ]);

    assertDirect([
      ["the switch absent", base, { HTTP_PROXY: proxy }],
      ["the switch 0", base, { HTTP_PROXY: proxy, NODE_USE_ENV_PROXY: "0" }],
      ["no proxy", base, { NODE_USE_ENV_PROXY: "1" }],
      ["no proxy, the runtime's word", base, {}, [], true],
      ["an https proxy and a plain-http base", base, { NODE_USE_ENV_PROXY: "1", HTTPS_PROXY: proxy }],
      ["an https proxy and a plain-http base, the runtime's word", base, { HTTPS_PROXY: proxy }, [], true],
      ["NO_PROXY names the host, the runtime's word", base, { HTTP_PROXY: proxy, NO_PROXY: "127.0.0.1" }, [], true]
    ]);
  });

  // User story:
  // As the operator who names hosts in NO_PROXY,
  // I want the companion to read NO_PROXY exactly as Node's fetch reads it,
  // so that it never starts while the proxy would still carry its API calls.
  //
  // Acceptance criteria:
  // - A plain entry covers that host only, never its subdomains.
  // - An entry starting with "." or "*." covers subdomains only, never the
  //   domain itself; "*" covers everything.
  // - The lower-case no_proxy wins over NO_PROXY even when it is blank.
  // - An entry with a port covers that port only; entries split on commas
  //   and on spaces.
  it("reads NO_PROXY the way Node's fetch does", () => {
    const on = { NODE_USE_ENV_PROXY: "1", HTTP_PROXY: proxy };
    const domain = "http://home.invalid:4000";
    const subdomain = "http://api.home.invalid:4000";

    assertRefuses([
      ["the domain, for its subdomain", subdomain, { ...on, NO_PROXY: "home.invalid" }],
      [".domain, for the domain", domain, { ...on, NO_PROXY: ".home.invalid" }],
      ["*.domain, for the domain", domain, { ...on, NO_PROXY: "*.home.invalid" }],
      ["a blank no_proxy beside NO_PROXY", domain, { ...on, no_proxy: "", NO_PROXY: "home.invalid" }],
      ["another port", base, { ...on, NO_PROXY: "127.0.0.1:5000" }]
    ]);

    assertDirect([
      ["the domain, for itself", domain, { ...on, NO_PROXY: "home.invalid" }],
      [".domain, for a subdomain", subdomain, { ...on, NO_PROXY: ".home.invalid" }],
      ["*.domain, for a subdomain", subdomain, { ...on, NO_PROXY: "*.home.invalid" }],
      ["no_proxy beside a blank NO_PROXY", domain, { ...on, no_proxy: "home.invalid", NO_PROXY: "" }],
      ["a list split on commas", "http://app:4000", { ...on, NO_PROXY: "127.0.0.1,localhost,app" }],
      ["a list split on a comma and a space", base, { ...on, no_proxy: "localhost, 127.0.0.1" }],
      ["a list split on spaces", base, { ...on, NO_PROXY: "localhost 127.0.0.1" }],
      ["the API's port", base, { ...on, NO_PROXY: "127.0.0.1:4000" }],
      ["the port an https base leaves out", secure, { ...on, NO_PROXY: "portfolio.example.test:443" }],
      ["the port a plain-http base leaves out", "http://home.invalid", { ...on, NO_PROXY: "home.invalid:80" }],
      ["everything", base, { ...on, NO_PROXY: "*" }]
    ]);
  });

  // The runtime's word is read off Node's global agent: Node builds it with
  // `proxyEnv` exactly when the switch is on.
  it("reads the runtime's word off the global agent Node built", () => {
    assert.equal(runtimeEnvProxy({ options: { proxyEnv: { HTTP_PROXY: proxy } } }), true);
    assert.equal(runtimeEnvProxy({ options: { proxyEnv: {} } }), true);
    assert.equal(runtimeEnvProxy({ options: { keepAlive: true } }), false);
    assert.equal(runtimeEnvProxy({ options: { proxyEnv: undefined } }), false);
    assert.equal(runtimeEnvProxy({}), false);
    assert.equal(typeof runtimeEnvProxy(), "boolean", "this process's own agent is readable");
  });
});
