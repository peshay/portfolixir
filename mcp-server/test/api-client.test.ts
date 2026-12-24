import assert from "node:assert/strict";
import { once } from "node:events";
import { createServer, type RequestListener } from "node:http";
import type { AddressInfo } from "node:net";
import { describe, it } from "node:test";

import {
  type ApiClient,
  ApiOutcomeUnknownError,
  ApiReadTimeoutError,
  ApiRedirectError,
  createApiClient,
  type FetchLike,
  type RequestOptions
} from "../src/api-client.js";

// The companion's one way to the API: what it sends, and what the agent reads
// when no answer, a gateway's or an unreadable one comes back. Most cases run
// on a faked fetch; what only a socket can show runs on 127.0.0.1.

const path = "/api/v1/transactions/9";

/** Every method that writes. */
const writes = ["POST", "PUT", "PATCH", "DELETE"];

/** The two ways to read: a GET, and a tool that changes nothing routed through POST. */
const reads: Array<[method: string, options?: RequestOptions]> = [["GET"], ["POST", { readOnly: true }]];

const clientOf = (fetch: FetchLike, token = "api-token"): ApiClient =>
  createApiClient({ baseUrl: "http://portfolixir.test", token, timeoutMs: 20, fetch });

/** A client whose every request is answered so. */
const answering = (status: number, body: string | null, token?: string): ApiClient =>
  clientOf(async () => new Response(body, { status }), token);

/** A client whose every request fails so. */
const failing = (error: unknown): ApiClient =>
  clientOf(async () => {
    throw error;
  });

/** What a request raises; it is never a bare parse failure. */
async function raised(client: ApiClient, method: string, options?: RequestOptions, at = path): Promise<Error> {
  try {
    await client.request(method, at, method === "GET" ? undefined : {}, options);
  } catch (error) {
    assert.ok(error instanceof Error && !(error instanceof SyntaxError), String(error));
    return error;
  }

  throw new Error(`${method} ${at} was answered`);
}

/** A write's unknown outcome: it names the request, says why nobody knows, and tells the agent to re-read first. */
function assertOutcomeUnknown(error: Error, method: string, why: string, what: string): void {
  assert.ok(error instanceof ApiOutcomeUnknownError, `${what}: ${error}`);
  assert.equal(error.name, "ApiOutcomeUnknownError", what);
  assert.ok(
    error.message.startsWith(
      `Portfolixir API outcome unknown: ${method} ${path} ${why}, and the server may still have committed it. ` +
        "Re-read the records it would have changed before retrying: a blind retry can store a duplicate."
    ),
    `${what}: ${error.message}`
  );
}

/** The part of the answer a message quotes, as written and as it reads. */
function excerptOf(message: string): { quoted: string; excerpt: string } {
  const match = /: ("(?:[^"\\]|\\.)*")/.exec(message);
  assert.ok(match, `no quoted excerpt in: ${message}`);
  return { quoted: match[1].slice(1, -1), excerpt: JSON.parse(match[1]) as string };
}

/** Runs against a real server on 127.0.0.1. */
async function withServer(listener: RequestListener, run: (baseUrl: string) => Promise<void>): Promise<void> {
  const server = createServer(listener);
  server.listen(0, "127.0.0.1");
  await once(server, "listening");

  try {
    await run(`http://127.0.0.1:${(server.address() as AddressInfo).port}`);
  } finally {
    server.close();
    await once(server, "close");
  }
}

describe("the companion's API client", () => {
  it("sends one request with the token, JSON both ways, below the base URL", async () => {
    const sent: Array<[string, RequestInit | undefined]> = [];
    const client = createApiClient({
      baseUrl: "http://portfolixir.test/base//",
      token: "api-token",
      fetch: async (url, init) => {
        sent.push([url, init]);
        return new Response('{"data":{"id":9}}');
      }
    });

    assert.deepEqual(await client.request("PUT", path, { amount: "1.10" }), { data: { id: 9 } });
    await client.request("GET", path);

    const headers = {
      accept: "application/json",
      "content-type": "application/json",
      authorization: "Bearer api-token"
    };
    assert.deepEqual(
      sent.map(([url, init]) => [url, init?.method, init?.headers, init?.body, init?.redirect]),
      [
        [`http://portfolixir.test/base${path}`, "PUT", headers, '{"amount":"1.10"}', "manual"],
        [`http://portfolixir.test/base${path}`, "GET", headers, undefined, "manual"]
      ]
    );
  });

  // User story:
  // As an operator whose API answers the companion with a redirect (forced
  // TLS in front of the internal address, a moved base URL),
  // I want the companion to stop at the redirect with an error that says so,
  // so that a write's body and the bearer token are never resent to wherever
  // the redirect points.
  //
  // Acceptance criteria:
  // - Any 3xx answer is refused with ApiRedirectError, naming the status, the
  //   request and the variable to correct, never the redirect's target.
  // - Against a real listener, the redirect's target is never contacted.
  it("refuses any redirect by name", async () => {
    for (const status of [300, 301, 302, 303, 307, 308]) {
      const error = await raised(
        clientOf(
          async () => new Response(null, { status, headers: { location: "http://elsewhere.test/api/v1/transactions" } })
        ),
        "POST"
      );

      assert.ok(error instanceof ApiRedirectError, `${status}: ${error}`);
      assert.equal(error.name, "ApiRedirectError");
      assert.equal(error.status, status);
      assert.equal(
        error.message,
        `Portfolixir API redirect refused: POST ${path} answered ${status}. The companion follows no redirect; ` +
          "point PORTFOLIXIR_API_BASE_URL at the address the API answers on directly."
      );
    }
  });

  it("never contacts a redirect's target", async () => {
    const reached: string[] = [];

    await withServer(
      (req, res) => {
        reached.push(`${req.method} ${req.url} ${req.headers.authorization ?? ""}`);
        res.writeHead(200, { "content-type": "application/json" }).end("{}");
      },
      (target) =>
        withServer(
          (req, res) => void res.writeHead(307, { location: `${target}${req.url}` }).end(),
          async (baseUrl) => {
            const client = createApiClient({ baseUrl, token: "api-token" });

            for (const method of ["POST", "GET"]) {
              assert.ok((await raised(client, method)) instanceof ApiRedirectError, method);
            }
          }
        )
    );

    assert.deepEqual(reached, []);
  });

  // User story (#761):
  // As the agent whose write got no answer in time,
  // I want the companion to tell me the outcome is unknown and to re-read
  // before retrying,
  // so that a retry does not leave a permanent duplicate the server had
  // already committed.
  //
  // Acceptance criteria:
  // - A POST, PUT, PATCH or DELETE that times out or is aborted answers
  //   ApiOutcomeUnknownError, naming the request, the unknown outcome and the
  //   re-read.
  // - A read that times out, a read-only tool's POST among them, says that it
  //   changes nothing and can be retried.
  it("answers a write that got no answer in time as outcome unknown, a read as safe to retry", async () => {
    const hanging = clientOf(
      (_url, init) =>
        new Promise<Response>((_resolve, reject) => {
          // The deadline's own timer does not hold the event loop open; this
          // one does, and fails the test if the deadline never fires.
          const guard = setTimeout(() => reject(new Error("the deadline never fired")), 5_000);
          init?.signal?.addEventListener("abort", () => {
            clearTimeout(guard);
            reject(init.signal?.reason);
          });
        })
    );

    for (const method of writes) {
      assertOutcomeUnknown(await raised(hanging, method), method, "got no answer within 0.02 s", method);
    }

    const aborted = failing(new DOMException("aborted", "AbortError"));
    assertOutcomeUnknown(await raised(aborted, "POST"), "POST", "got no answer within 0.02 s", "aborted");

    for (const [method, options] of reads) {
      const error = await raised(hanging, method, options);

      assert.ok(error instanceof ApiReadTimeoutError, `${method}: ${error}`);
      assert.equal(error.name, "ApiReadTimeoutError");
      assert.equal(
        error.message,
        `Portfolixir API timeout: ${method} ${path} got no answer within 0.02 s. ` +
          "The call changes nothing, so it can be retried."
      );
    }
  });

  // User story (#955):
  // As the agent whose write lost its connection after the request had left
  // the companion,
  // I want the companion to tell me the outcome is unknown, as it does for a
  // timeout,
  // so that I re-read before retrying instead of storing a duplicate the
  // server had already committed.
  describe("a lost connection", () => {
    const coded = (code?: string) => Object.assign(new Error(code ?? "no code"), { code });
    const fetchFailed = (cause?: unknown) => new TypeError("fetch failed", { cause });

    // What undici raises when Node's happy eyeballs (autoSelectFamily) fails
    // on every address a name resolves to: one AggregateError, one member per
    // address tried, whose own code Node copies from the first member only.
    const everyAddress = (...codes: Array<string | undefined>) =>
      Object.assign(new AggregateError(codes.map(coded)), { code: codes[0] });

    // The failures that may have carried the request, and how each is named.
    const maySent: Array<[error: Error, named: string]> = [
      [fetchFailed(coded("ECONNRESET")), "ECONNRESET"],
      [fetchFailed(coded("UND_ERR_SOCKET")), "UND_ERR_SOCKET"],
      [fetchFailed(coded("EPIPE")), "EPIPE"],
      [fetchFailed(coded("ETIMEDOUT")), "ETIMEDOUT"],
      [new TypeError("terminated", { cause: coded("UND_ERR_SOCKET") }), "UND_ERR_SOCKET"],
      [fetchFailed(coded("ERR_SSL_WRONG_VERSION_NUMBER")), "ERR_SSL_WRONG_VERSION_NUMBER"],
      [fetchFailed(coded()), "unknown"],
      [fetchFailed(), "unknown"],
      // One address that may have carried it is enough.
      [fetchFailed(everyAddress("EAFNOSUPPORT", "ECONNRESET")), "EAFNOSUPPORT, ECONNRESET"],
      [fetchFailed(everyAddress("ECONNREFUSED", "ETIMEDOUT")), "ECONNREFUSED, ETIMEDOUT"],
      [fetchFailed(everyAddress("ECONNREFUSED", undefined)), "ECONNREFUSED, unknown"],
      // No member proves nothing about any address.
      [fetchFailed(new AggregateError([])), "unknown"]
    ];

    // Acceptance criteria:
    // - A write whose connection fails in any way the request cannot be shown
    //   to have missed the server by answers ApiOutcomeUnknownError, naming
    //   the request, every code, that the request may have been sent, never
    //   that it was, and the re-read.
    // - A read's failure stays a plain error, whatever its cause: a read
    //   changes nothing.
    it("answers a write that may have been sent as outcome unknown, a read as the plain failure", async () => {
      for (const [error, named] of maySent) {
        for (const method of writes) {
          const why = `got no complete answer (${named}); the request may have been sent`;
          assertOutcomeUnknown(await raised(failing(error), method), method, why, `${method}, ${named}`);
        }

        for (const [method, options] of reads) {
          assert.equal(await raised(failing(error), method, options), error, `${method}, ${named}`);
        }
      }
    });

    // Acceptance criteria:
    // - A failure that proves the request never reached the server, on every
    //   address tried where a name has several, stays the plain error, which
    //   is safe to retry; the aggregate as fetch wraps it, and thrown bare.
    it("keeps a write's failure that never reached the server a plain, retryable error", async () => {
      const everyOne = [
        everyAddress("EAFNOSUPPORT", "ECONNREFUSED"),
        everyAddress("EADDRNOTAVAIL", "ECONNREFUSED"),
        everyAddress("ECONNREFUSED", "ECONNREFUSED"),
        everyAddress("ENETUNREACH", "EHOSTUNREACH")
      ];

      for (const error of [
        ...[
          "ECONNREFUSED",
          "ENOTFOUND",
          "EAI_AGAIN",
          "EHOSTUNREACH",
          "ENETUNREACH",
          "EAFNOSUPPORT",
          "EADDRNOTAVAIL",
          "UND_ERR_CONNECT_TIMEOUT",
          "ERR_INVALID_URL"
        ].map((code) => fetchFailed(coded(code))),
        ...everyOne.map(fetchFailed),
        ...everyOne
      ]) {
        assert.equal(await raised(failing(error), "POST"), error, JSON.stringify(error.cause ?? error));
      }
    });

    it("reads a real socket the same way", async () => {
      const received: string[] = [];

      await withServer(
        (req, res) => {
          received.push(`${req.method} ${req.url}`);
          req.resume();

          if (req.url === "/dropped-mid-answer") {
            res.writeHead(201, { "content-type": "application/json" });
            res.write('{"data": {"id"');
            setTimeout(() => res.socket?.destroy(), 10);
          } else if (req.url === "/dropped-before-an-answer") {
            req.on("end", () => req.socket.destroy());
          } else {
            req.on("end", () => res.writeHead(502, { "content-type": "text/html" }).end("<h1>502 Bad Gateway</h1>"));
          }
        },
        async (baseUrl) => {
          const client = createApiClient({ baseUrl, token: "t" });
          const paths = ["/dropped-before-an-answer", "/dropped-mid-answer", "/answered-by-a-gateway"];

          for (const at of paths) {
            const error = await raised(client, "POST", undefined, at);
            assert.ok(error instanceof ApiOutcomeUnknownError, `${at}: ${error}`);
          }

          assert.deepEqual(received, paths.map((at) => `POST ${at}`), "each request is made once");
        }
      );

      // A port nothing listens on any more, and a base that is no URL, which
      // fails before any connect is tried.
      let closed = "";
      await withServer(() => undefined, async (baseUrl) => void (closed = baseUrl));

      for (const [baseUrl, code] of [
        [closed, "ECONNREFUSED"],
        ["not a url", "ERR_INVALID_URL"]
      ]) {
        const error = await raised(createApiClient({ baseUrl, token: "t" }), "POST");

        assert.ok(!(error instanceof ApiOutcomeUnknownError), `${baseUrl}: ${error}`);
        assert.equal((error.cause as { code?: unknown }).code, code);
      }
    });
  });

  // User story (#1045):
  // As the agent whose companion reaches the API through a reverse proxy,
  // I want a write the proxy answered in the server's place to read as outcome
  // unknown, and any answer whose body is not JSON to name its status and
  // quote it,
  // so that I re-read before retrying a write the server may have committed,
  // and never meet a bare parse failure that hides what answered.
  describe("an answer that is not the API's", () => {
    // A reverse proxy's error page, the shape nginx answers with, and the
    // excerpt a message quotes of it.
    const gatewayPage =
      "<html>\r\n<head><title>Bad Gateway</title></head>\r\n<body>\r\n" +
      "<center><h1>Bad Gateway</h1></center>\r\n<hr><center>nginx</center>\r\n</body>\r\n</html>\r\n";
    const quotedPage =
      '"<html> <head><title>Bad Gateway</title></head> <body> <center><h1>Bad Gateway</h1></center> ' +
      '<hr><center>nginx</center> …" (cut from 142 bytes)';

    // A gateway's answer: `write` is what a write's error says after the
    // unknown outcome, `read` what a read's says of the request before the
    // retry.
    async function assertGateway(
      status: number,
      body: string | null,
      write: string,
      read: (request: string) => string
    ): Promise<void> {
      for (const method of writes) {
        const what = `${method} answered ${status} ${body}`;
        const error = await raised(answering(status, body), method);

        assertOutcomeUnknown(
          error,
          method,
          `was not answered by the server: the gateway answered ${status} instead`,
          what
        );
        assert.ok(error.message.endsWith(`can store a duplicate.${write}`), `${what}: ${error.message}`);
      }

      for (const [method, options] of reads) {
        const what = `${method}, a read, answered ${status} ${body}`;
        const error = await raised(answering(status, body), method, options);

        assert.ok(!(error instanceof ApiOutcomeUnknownError), what);
        assert.equal(
          error.message,
          `Portfolixir API request failed: ${read(`${method} ${path}`)}. ` +
            `The gateway answered ${status} instead of the server; the call changes nothing, so it can be retried.`,
          what
        );
      }
    }

    // Acceptance criteria:
    // - A write answered 502, 504, or Cloudflare's 520 or 524, each of which
    //   has forwarded the request, answers ApiOutcomeUnknownError whatever the
    //   body, naming the status, that the gateway answered instead of the
    //   server, and the re-read, and quoting the body where there is one.
    // - A read answered so is a plain error that names the status and says a
    //   retry is safe.
    it("answers a write a gateway answered as outcome unknown, a read as safe to retry", async () => {
      for (const status of [502, 504, 520, 524]) {
        await assertGateway(
          status,
          gatewayPage,
          ` The gateway's answer: ${quotedPage}.`,
          (request) => `${request} answered ${status} with a body that is not JSON: ${quotedPage}`
        );
        await assertGateway(status, null, "", (request) => `${request} answered ${status} with no body`);
        await assertGateway(status, " \r\n", "", (request) => `${request} answered ${status} with no body`);
        await assertGateway(
          status,
          '{"message":"timed out"}',
          ` The gateway's answer: "{\\"message\\":\\"timed out\\"}".`,
          () => `${status} {"message":"timed out"}`
        );
      }
    });

    // Acceptance criteria:
    // - Only a 502 whose body has exactly one key, `errors`, holding a
    //   non-empty object is the API's own answer (the case below); any other
    //   JSON is a gateway's. The API answers no 504, so one in that shape is a
    //   gateway's too.
    it("takes JSON for the API's own answer only in the API's envelope, on a 502", async () => {
      for (const [status, body] of [
        [504, '{"errors":{"detail":"upstream unavailable"}}'],
        [520, '{"errors":{"detail":"upstream unavailable"}}'],
        [524, '{"errors":{"detail":"upstream unavailable"}}'],
        [502, '{"errors":"upstream timed out"}'],
        [502, '{"errors":["upstream timed out"]}'],
        [502, '{"errors":null}'],
        [502, '[{"errors":{"detail":"upstream unavailable"}}]'],
        [502, "null"],
        [502, '{"errors":{}}'],
        [502, '{"errors":{"detail":"upstream unavailable"},"message":"Bad Gateway"}'],
        [502, '{"message":"Bad Gateway","errors":{"detail":"upstream unavailable"}}']
      ] as const) {
        await assertGateway(
          status,
          body,
          ` The gateway's answer: ${JSON.stringify(body)}.`,
          () => `${status} ${body}`
        );
      }
    });

    // Acceptance criteria:
    // - An error the server answered as JSON is a plain error with that JSON:
    //   a refusal with the row it names, by which the agent corrects a batch
    //   (#1143); its 502 when the rate provider fails, which stored nothing
    //   and which a read may retry; a 503.
    // - A page answered with a status that is no gateway's is a plain error
    //   naming the request, the status and the page: a proxy's 413, and its
    //   503, which it usually answers without forwarding the request.
    it("keeps an error the server answered, and a page of another status, a plain error", async () => {
      const refusal = '{"errors":{"target_weight":["must be at most 1"],"row":{"category_id":9,"security_id":12}}}';
      const provider = '{"errors":{"detail":"the rate provider could not be reached"}}';
      const unavailable = '{"errors":{"detail":"Service Unavailable"}}';

      for (const [status, body, write, read] of [
        [422, refusal, `422 ${refusal}`, `422 ${refusal}`],
        [502, provider, `502 ${provider}`, `502 ${provider}. The call changes nothing, so it can be retried.`],
        [503, unavailable, `503 ${unavailable}`, `503 ${unavailable}`]
      ] as const) {
        for (const method of writes) {
          const error = await raised(answering(status, body), method);
          assert.ok(!(error instanceof ApiOutcomeUnknownError), `${method}: ${error}`);
          assert.equal(error.message, `Portfolixir API request failed: ${write}`);
        }

        for (const [method, options] of reads) {
          const error = await raised(answering(status, body), method, options);
          assert.equal(error.message, `Portfolixir API request failed: ${read}`);
        }
      }

      for (const [status, body, excerpt] of [
        [413, "<h1>413  Too Large</h1>", "<h1>413 Too Large</h1>"],
        [503, "<h1>503</h1>", "<h1>503</h1>"]
      ] as const) {
        for (const [method, options] of [...writes.map((method) => [method] as const), ...reads]) {
          const error = await raised(answering(status, body), method, options);
          assert.ok(!(error instanceof ApiOutcomeUnknownError), `${method}: ${error}`);
          assert.equal(
            error.message,
            `Portfolixir API request failed: ${method} ${path} answered ${status} with a body that is not JSON: "${excerpt}".`
          );
        }
      }
    });

    // Acceptance criteria:
    // - A write answered 2xx with a body that is not JSON answers
    //   ApiOutcomeUnknownError: the server may have committed it, and its
    //   answer cannot be read. A read is a plain error.
    // - An empty body, or one of JSON's whitespace, is null; one of other
    //   blank characters is a body that is not JSON.
    it("answers a write answered 2xx with no JSON as outcome unknown, and an empty body as null", async () => {
      for (const [body, excerpt] of [
        ["<html><body>Welcome</body></html>", "<html><body>Welcome</body></html>"],
        ["\u00A0\u3000", "[U+00A0][U+3000]"]
      ]) {
        for (const status of [200, 201]) {
          for (const method of writes) {
            const error = await raised(answering(status, body), method);

            assertOutcomeUnknown(error, method, `was answered ${status} with a body that is not JSON`, method);
            assert.equal(excerptOf(error.message).excerpt, excerpt);
          }

          for (const [method, options] of reads) {
            assert.equal(
              (await raised(answering(status, body), method, options)).message,
              `Portfolixir API request failed: ${method} ${path} answered ${status} with a body that is not JSON: "${excerpt}".`
            );
          }
        }
      }

      for (const method of ["GET", ...writes]) {
        assert.equal(await answering(204, null).request(method, path), null, method);
        assert.equal(await answering(200, " \r\n\t ").request(method, path), null, method);
      }
    });

    // Acceptance criteria:
    // - A body is quoted with its whitespace collapsed and every character the
    //   operator cannot see spelled out: the invisible ones, DEL and the C1
    //   controls, and every blank one but JSON's whitespace, so that a body of
    //   them never quotes as empty.
    // - At most 120 characters are quoted, JSON's escapes counted, never cut
    //   inside an escape, and a cut one says how many bytes the body has.
    // - Only the start of a large body is read for it.
    it("quotes at most 120 characters of a body, what cannot be seen spelled out", async () => {
      const rows: Array<[what: string, body: string, excerpt: string]> = [
        ["whitespace collapsed", "  <p>\n\tdown for\r\n maintenance</p>  \n", "<p> down for maintenance</p>"],
        ["invisible characters", "<p>down\u200Bfor\u202Eit</p>", "<p>down[U+200B]for[U+202E]it</p>"],
        ["DEL and the C1 controls", "<p>a\u009B31mred\u007Fb\u0085c</p>", "<p>a[U+009B]31mred[U+007F]b[U+0085]c</p>"],
        ["spaces that are not JSON's", "\u00A0\u3000", "[U+00A0][U+3000]"],
        ["one beside JSON's whitespace", " \u00A0 \r\n", "[U+00A0]"],
        ["a form feed and a vertical tab", "\f\u000B", "[U+000C][U+000B]"],
        ["separators and a narrow space", "\u2028\u2029\u202F", "[U+2028][U+2029][U+202F]"],
        ["one inside a text", "<p>a\u00A0b  c</p>", "<p>a[U+00A0]b c</p>"],
        ["exactly 120", "a".repeat(120), "a".repeat(120)],
        ["one more", "a".repeat(121), `${"a".repeat(119)}…`],
        ["characters of several bytes", `${"€".repeat(5)}${"a".repeat(400)}`, `${"€".repeat(5)}${"a".repeat(114)}…`],
        ["characters of two code units", "\u{1F4C8}".repeat(200), `${"\u{1F4C8}".repeat(119)}…`],
        ["an escape past the limit", `${"a".repeat(115)}\u200B${"b".repeat(400)}`, `${"a".repeat(115)}…`],
        ["one cut after [U+", `${"a".repeat(116)}\u200B${"b".repeat(400)}`, `${"a".repeat(116)}…`],
        ["one cut after [U", `${"a".repeat(117)}\u200B${"b".repeat(400)}`, `${"a".repeat(117)}…`],
        ["one cut after [", `${"a".repeat(118)}\u200B${"b".repeat(400)}`, `${"a".repeat(118)}…`],
        ["one that fits", `${"a".repeat(100)}\u200B${"b".repeat(400)}`, `${"a".repeat(100)}[U+200B]${"b".repeat(11)}…`],
        // JSON-quoting writes a C0 control as six characters, a quote or a
        // backslash as two.
        ["controls that fit", "\u0001".repeat(20), "\u0001".repeat(20)],
        ["controls", "\u0001".repeat(500), `${"\u0001".repeat(19)}…`],
        ["quotes", '"'.repeat(500), `${'"'.repeat(59)}…`],
        ["backslashes", "\\".repeat(500), `${"\\".repeat(59)}…`],
        ["a control at the limit", `${"a".repeat(117)}\u0001${"b".repeat(10)}`, `${"a".repeat(117)}…`],
        ["a pair the reading would part", `${" ".repeat(4_095)}\u{1F4C8} and more`, "…"],
        ["words past what is read", `${" ".repeat(10_000)}words past the scan`, "…"],
        ["a large body", `<html>${"x".repeat(2_000_000)}</html>`, `<html>${"x".repeat(113)}…`]
      ];

      for (const [what, body, expected] of rows) {
        const { message } = await raised(answering(500, body), "GET");
        const { quoted, excerpt } = excerptOf(message);
        const cut = expected.endsWith("…") ? ` (cut from ${Buffer.byteLength(body, "utf8")} bytes)` : "";

        assert.equal(excerpt, expected, what);
        assert.ok(Array.from(quoted).length <= 120, `${what}: ${Array.from(quoted).length} characters`);
        assert.ok(message.endsWith(`"${cut}.`), `${what}: ${message.slice(-80)}`);
      }
    });

    // A proxy's page can echo the request's headers, the companion's own
    // `Authorization: Bearer …` among them. Quoted to the agent, it would hand
    // a read-only profile the token that writes.
    it("never quotes the companion's API token or any bearer credential", async () => {
      const token = "s3cr3t-companion-token-0123456789";
      const echo =
        `<pre>Authorization: Bearer ${token}\r\nX-Token: ${token}\r\n` +
        "Proxy-Authorization: bearer other.credential_value~42</pre>";
      const page =
        '"<pre>Authorization: Bearer [redacted] X-Token: [redacted] Proxy-Authorization: bearer [redacted]</pre>"';
      const json = JSON.stringify({
        message: "upstream refused",
        headers: { authorization: `Bearer ${token}`, "x-token": token }
      });
      const redacted =
        '{"message":"upstream refused","headers":{"authorization":"Bearer [redacted]","x-token":"[redacted]"}}';

      for (const [status, method, body, said] of [
        [502, "POST", echo, page],
        [502, "GET", echo, page],
        [200, "POST", echo, page],
        [400, "GET", json, redacted],
        [502, "GET", json, redacted],
        // A token the 120 characters would cut through is not quoted in part.
        [500, "GET", `${"x".repeat(100)} X-Token: ${token} ${"y".repeat(400)}`, `"${"x".repeat(100)} X-Token: [`]
      ] as const) {
        const { message } = await raised(answering(status, body, token), method);

        assert.ok(message.includes(said), message);
        assert.doesNotMatch(message, /s3cr3t|other\.credential_value/);
      }

      // A token that JSON writes with an escape is found in a JSON answer too.
      const quoted = 'a"b\\c-companion-token';
      const { message } = await raised(answering(400, JSON.stringify({ echo: quoted }), quoted), "GET");
      assert.equal(message, 'Portfolixir API request failed: 400 {"echo":"[redacted]"}');
    });
  });
});
