import { describe, it } from "node:test";

import { assertRefused, assertSays, assertSent } from "./support/calls.js";

// What the instance says of itself: the surface it offers, the version it was
// built from, what its journal keeps and which records were merged, each tool
// calling the public JSON API only (ADR-0002). How a delta read pages and what
// a delete leaves in the journal stand in descriptions.test.ts, what holds for
// every tool in published.test.ts, profiles.test.ts and
// closed-arguments.test.ts.
const CONTRACT = "portfolixir.contract.get";
const VERSION = "portfolixir.version";
const JOURNAL = "portfolixir.journal.list";
const MERGES = "portfolixir.merges.list";

describe("the instance's own tools", () => {
  // User story (ADR-0044 §8, #752; FR-55, #1429; I16; ADR-0050 §12, #328):
  // As the agent the operator runs,
  // I want the surface's contract, the instance's version, its journal and
  // its merges read over the companion,
  // so that I notice that a tool changed after I connected, know which
  // release I talk to, and can explain who wrote a figure or where an account
  // went.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request; every filter of the journal
  //   reaches it as it was given, a cursor of its delta with them.
  it("send each read to its route", async () => {
    await assertSent([
      ["the contract", CONTRACT, {}, "GET /api/v1/contract"],
      ["what moved since a day", CONTRACT, { since: "2026-09-01" }, "GET /api/v1/contract?since=2026-09-01"],
      ["every change there was", CONTRACT, { entries: "all" }, "GET /api/v1/contract?entries=all"],
      ["the version", VERSION, {}, "GET /api/v1/version"],
      ["the journal", JOURNAL, {}, "GET /api/v1/journal"],
      [
        "an agent's changes of one security, scenarios among them",
        JOURNAL,
        {
          resource_type: "security",
          resource_id: "7",
          actor_type: "api_token_rw",
          operation: "update",
          include_scenarios: true,
          limit: 50
        },
        "GET /api/v1/journal?resource_type=security&resource_id=7&actor_type=api_token_rw&operation=update" +
          "&include_scenarios=true&limit=50"
      ],
      [
        "the deletes after a cursor",
        JOURNAL,
        { since: "2026-10-28T09:15:02.250000Z~48", operation: "delete" },
        "GET /api/v1/journal?operation=delete&since=2026-10-28T09%3A15%3A02.250000Z%7E48"
      ],
      ["the merges", MERGES, {}, "GET /api/v1/merges"],
      ["the newest merges", MERGES, { limit: 5 }, "GET /api/v1/merges?limit=5"]
    ]);
  });

  // Acceptance criteria:
  // - An actor or an operation the journal does not know, a version since a
  //   day and a form of the contract it does not have are refused before any
  //   request.
  it("refuse a filter they do not have, before any request", async () => {
    await assertRefused([
      ["the journal of another actor", JOURNAL, { actor_type: "agent" }, /"actor_type"/],
      ["the journal of another operation", JOURNAL, { operation: "merge" }, /"operation"/],
      ["the contract in another form", CONTRACT, { entries: "full" }, /"entries"/],
      ["the version since a day", VERSION, { since: "2026-11-01" }, /"since"/]
    ]);
  });

  // Acceptance criteria:
  // - The contract says when to read the tool list again, and what all of it
  //   costs (#1524); the version, its three kinds and that the app requests
  //   nothing for it.
  // - The merges say what a record holds, the removed bookings per reason,
  //   what a merged-away id answers, that there is no way back, and where the
  //   operator reads the same list.
  it("say what a change means to the agent and what a merge left behind", () => {
    assertSays({
      [CONTRACT]: {
        "what to store": /since=<the last_changed_at you stored>/,
        "what a change asks for": /re-read the tool list and descriptions/,
        "what it answers by itself": /the newest ten changes in one line each/,
        "what all of them cost": /entries=all answers every change .* hundreds of thousands of characters/
      },
      [VERSION]: {
        "its three kinds": [/kind release/, /build \(value branch/, /or unknown/],
        "that it is read, not guessed": /never a guess/,
        "that it asks nobody": /the app requests nothing/
      },
      [MERGES]: {
        "its order": /newest first/,
        "what a record counts": /manifest_summary: the merge's manifest with every list replaced by its count/,
        "why a booking went":
          /deleted_by_reason \(internal_transfer, collapsed_duplicate, folded_anchor, collapsed_split; only those present\)/,
        "what the dropped transfers had cost":
          /internal_transfer_costs \(what left the cost report with them, per currency; null: not recorded\)/,
        "where a target went later": /the id a later merge moved it into, followed to the live end/,
        "what a merged-away id answers": /every route under a security .* answers 404 with errors\.merged_into/,
        "that there is no way back": /There is no unmerge/,
        "where the operator reads it": /Merges section at the end of Accounts & depots/
      }
    });
  });
});
