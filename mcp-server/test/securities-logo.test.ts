import { describe, it } from "node:test";

import {
  assertRefused,
  assertSays,
  assertSent,
  type RefusedRow,
  type Says,
  type SentRow
} from "./support/calls.js";

// The three writes of a security's logo, each calling the public JSON API
// only (ADR-0002). What holds for every tool (its hints, its profiles, an
// argument it does not name) stands in published.test.ts, profiles.test.ts
// and closed-arguments.test.ts.
const PUT = "portfolixir.securities.logo_put";
const DELETE = "portfolixir.securities.logo_delete";
const DISCOVER = "portfolixir.securities.logo_discover";

const IMAGE = "https://example.test/logo.png";

describe("the security logo tools", () => {
  // User story (#1413):
  // As the operator's agent connected through the companion,
  // I want to set, remove and search again for a security's logo, as the
  // operator can on the security's page and the API can over HTTP,
  // so that a logo write is a flow the agent can complete.
  //
  // Acceptance criteria:
  // - logo_put sends the address the server downloads; the delete and the
  //   discovery name the security alone.
  // - logo_put takes an https address only: any other scheme, however it is
  //   spelled, an empty and a missing one are refused before any request.
  it("send each write to its route", async () => {
    const rows: SentRow[] = [
      ["a logo set", PUT, { security_id: 7, url: IMAGE }, "PUT /api/v1/securities/7/logo", { logo: { url: IMAGE } }],
      ["a logo removed", DELETE, { security_id: 7 }, "DELETE /api/v1/securities/7/logo"],
      ["a logo searched again", DISCOVER, { security_id: 7 }, "POST /api/v1/securities/7/logo/discover"]
    ];

    await assertSent(rows);
  });

  it("refuse what the API would refuse, before any request", async () => {
    const rows: RefusedRow[] = [
      ["a plain address", PUT, { security_id: 7, url: "http://example.test/logo.png" }, /"url"/],
      ["a plain address in capitals", PUT, { security_id: 7, url: "HTTP://example.test/logo.png" }, /"url"/],
      ["another scheme", PUT, { security_id: 7, url: "ftp://example.test/logo.png" }, /"url"/],
      ["https behind another scheme", PUT, { security_id: 7, url: `file:${IMAGE}` }, /"url"/],
      ["an empty address", PUT, { security_id: 7, url: "" }, /"url"/],
      ["no address", PUT, { security_id: 7 }, /"url"/],
      ["a logo of no security", PUT, { url: IMAGE }, /"security_id"/],
      ["a logo of security 0", PUT, { security_id: 0, url: IMAGE }, /"security_id"/],
      ["a delete of no logo", DELETE, {}, /"security_id"/],
      ["a delete of security 0's", DELETE, { security_id: 0 }, /"security_id"/],
      ["a search for no security", DISCOVER, {}, /"security_id"/],
      ["a search for security 0", DISCOVER, { security_id: 0 }, /"security_id"/]
    ];

    await assertRefused(rows);
  });

  // User story (#1413):
  // As the agent choosing among the three,
  // I want each description to say what the server does, what it refuses
  // and what it answers,
  // so that I need not read the API reference to call them.
  //
  // Acceptance criteria:
  // - The table's words, each on its tool; each says that the write is
  //   journaled under the token and that it returns the logo status.
  it("say what each write does, refuses and answers", () => {
    const write = {
      "whose write it is": /Journaled under your token/,
      "what it returns": /Returns the logo status/
    };
    const says: Says = {
      [PUT]: {
        ...write,
        "which addresses it takes": /https and a public address only, else 422/,
        "which images it stores": /png, jpeg or webp, at most 256 KiB/,
        "that discovery leaves it": /locks it against discovery/
      },
      [DELETE]: {
        ...write,
        "what it removes": /deletes the stored image/,
        "that discovery leaves it": /locks the logo as "no logo"/,
        "how to set one again": /logo_put sets one again/
      },
      [DISCOVER]: {
        ...write,
        "when it finds no source":
          /A locked logo .*, or a security no discovery source covers, answers result no_source/,
        "what else it answers": /updated or failed/
      }
    };

    assertSays(says);
  });
});
