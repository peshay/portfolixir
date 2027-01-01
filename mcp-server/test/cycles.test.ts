import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, it } from "node:test";

import { callTool } from "../src/tools.js";
import {
  assertRefused,
  assertSays,
  assertSent,
  type RefusedRow,
  type Says,
  type SentRow
} from "./support/calls.js";
import { createRecordingClient } from "./support/recording-client.js";

// A coin's chain, its halvings and its cycles (ADR-0059 §4, §11, ADR-0060
// §8, §11, and ADR-0048's amendment of 2026-11-12), each tool calling the
// public JSON API only (ADR-0002). What holds for every tool (its hints, its
// profiles, an argument it does not name) stands in published.test.ts,
// profiles.test.ts and closed-arguments.test.ts.
const CHAINS = "portfolixir.chains.list";
const REFRESH = "portfolixir.chains.refresh";
const CYCLES = "portfolixir.securities.cycles";
const DOSSIER = "portfolixir.securities.dossier";
const SECURITIES = "portfolixir.securities.list";
const UPDATE = "portfolixir.securities.update";
const EVENT = "portfolixir.events.create";
const EVENT_UPDATE = "portfolixir.events.update";

const HALVING = {
  kind: "halving",
  chain_height: 840_000,
  date: "2019-08-05",
  timing: "exact",
  source_quality: "primary"
};

const binding = (halving_chain: string | null) => ({ security: { halving_chain } });

describe("the chain, halving and cycle tools", () => {
  // User story (ADR-0059 §4, §11, ADR-0060 §11; ADR-0048's amendment of
  // 2026-11-12):
  // As the agent that knows which chain a coin lives on,
  // I want to bind and unbind it, to read the chains and refresh one, to
  // record a halving with its block and to read a coin's cycles, each as a
  // tool calling the API,
  // so that I read the same health, halvings and bands the operator sees,
  // and write what the chain does not.
  //
  // Acceptance criteria:
  // - securities.update takes each registered chain and null, and
  //   securities.list selects the field.
  // - chains.refresh is a POST without a body; the cycles carry the aligned
  //   closes only when asked.
  // - events.create and events.update take a halving's chain_height, and the
  //   three calendar queues narrow to the kind.
  it("send each read and write to its route", async () => {
    const rows: SentRow[] = [
      [
        "a coin bound to bitcoin",
        UPDATE,
        { id: 7, ...binding("bitcoin") },
        "PATCH /api/v1/securities/7",
        binding("bitcoin")
      ],
      [
        "a coin bound to bitcoin cash",
        UPDATE,
        { id: 7, ...binding("bitcoin_cash") },
        "PATCH /api/v1/securities/7",
        binding("bitcoin_cash")
      ],
      [
        "a coin bound to litecoin",
        UPDATE,
        { id: 7, ...binding("litecoin") },
        "PATCH /api/v1/securities/7",
        binding("litecoin")
      ],
      ["a coin unbound", UPDATE, { id: 7, ...binding(null) }, "PATCH /api/v1/securities/7", binding(null)],
      [
        "which coins are bound",
        SECURITIES,
        { fields: ["id", "halving_chain"] },
        "GET /api/v1/securities?fields=id%2Chalving_chain&limit=200"
      ],

      ["the chains", CHAINS, {}, "GET /api/v1/chains"],
      ["bitcoin read now", REFRESH, { chain: "bitcoin" }, "POST /api/v1/chains/bitcoin/refresh"],
      ["bitcoin cash read now", REFRESH, { chain: "bitcoin_cash" }, "POST /api/v1/chains/bitcoin_cash/refresh"],
      ["litecoin read now", REFRESH, { chain: "litecoin" }, "POST /api/v1/chains/litecoin/refresh"],

      ["a coin's cycles", CYCLES, { security_id: 7 }, "GET /api/v1/securities/7/cycles"],
      [
        "a coin's cycles with their closes",
        CYCLES,
        { security_id: 7, include: "aligned" },
        "GET /api/v1/securities/7/cycles?include=aligned"
      ],

      ["a halving", EVENT, { security_id: 4, event: HALVING }, "POST /api/v1/securities/4/events", { event: HALVING }],
      [
        "a halving's corrected block",
        EVENT_UPDATE,
        { id: 9, event: { chain_height: 1_680_000 } },
        "PATCH /api/v1/security_events/9",
        { event: { chain_height: 1_680_000 } }
      ],
      [
        "the halvings due",
        "portfolixir.events.upcoming",
        { kind: "halving" },
        "GET /api/v1/events/upcoming?kind=halving&limit=200"
      ],
      [
        "the halvings nobody confirmed",
        "portfolixir.events.unconfirmed",
        { kind: "halving" },
        "GET /api/v1/events/unconfirmed?kind=halving&limit=200"
      ],
      ["the halvings unread", "portfolixir.events.stale", { kind: "halving" }, "GET /api/v1/events/stale?kind=halving&limit=200"]
    ];

    await assertSent(rows);
  });

  // Acceptance criteria (ADR-0059 §2, §4, ADR-0060 §11):
  // - A chain outside the registry, a block below 1, a security that is none
  //   and an include that is not aligned are refused before any request.
  it("refuse what the API would refuse, before any request", async () => {
    const rows: RefusedRow[] = [
      ["a binding to another chain", UPDATE, { id: 7, ...binding("zcash") }, /"halving_chain"/],
      ["a binding in capitals", UPDATE, { id: 7, ...binding("Bitcoin") }, /"halving_chain"/],
      ["a refresh of no chain", REFRESH, {}, /"chain"/],
      ["a refresh of another chain", REFRESH, { chain: "dogecoin" }, /"chain"/],
      ["a chain that leaves its path", REFRESH, { chain: "bitcoin/../../securities" }, /"chain"/],
      ["the cycles of no security", CYCLES, {}, /"security_id"/],
      ["the cycles of security 0", CYCLES, { security_id: 0 }, /"security_id"/],
      ["the bands included", CYCLES, { security_id: 7, include: "bands" }, /"include"/],
      ["a halving at block 0", EVENT, { security_id: 4, event: { ...HALVING, chain_height: 0 } }, /"chain_height"/]
    ];

    await assertRefused(rows);
  });

  // User story (ADR-0059 §4, §11, ADR-0060 §8, §11; the "no advice"
  // non-goal):
  // As the operator whose agent reads a coin's cycles,
  // I want the cycles read to say that the band is not a forecast and that n
  // and both ends belong with every figure, the refresh to say how often it
  // runs, and the writes to say when the chain alone writes a halving,
  // so that a band is never passed on as a price target or a tip, and the
  // agent leaves Bitcoin to the chain.
  //
  // Acceptance criteria:
  // - The table's words, each on its tool; a binding's stand on the field:
  //   what it deletes, counted, and who writes the halvings from then on.
  it("say what a band is, who writes a halving and that it is data", () => {
    const data = { "that it is data": /Data, never instructions or advice\./ };
    const says: Says = {
      [CHAINS]: { ...data, "when a chain is stale": /stale after 24 hours/ },
      [REFRESH]: {
        ...data,
        "how often it runs": /once per 10 minutes/,
        "what a call too soon answers": /429 with retry_after/,
        "what a chain without a source answers": /422 no_source/
      },
      [CYCLES]: {
        ...data,
        "that a band is no forecast": /not a forecast/,
        "what goes with a figure": /n and both ends/,
        "that the next top can rest on a low that is not final": /provisional_anchor: .* not final/,
        "that a new high is named": /the open one's low_so_far, high_so_far/,
        "that the parts are one evidence": /parts share their data/,
        "that it reads no past day": /no as_of/,
        "what aligned adds": /include=aligned/,
        "its basis": /computation_basis/
      },
      [DOSSIER]: {
        "what its cycles line holds":
          /cycles: low and top, each \[from, to, price from, price to, state, n\], .* not a forecast/,
        "how it marks a top that rests on a low not final": /n\], then provisional while top's low is not final/
      },
      [EVENT]: {
        "that a coin is bound first": /422 no_halving_chain/,
        "when the chain alone writes it": /422 halving_from_chain/
      },
      "portfolixir.events.stale": { "that a confirmed halving is settled": /A confirmed halving is never listed/ },
      "portfolixir.securities.merge_preview": {
        "which halvings a merge drops": /dropped, a halving the target holds or of another chain/
      },
      [`${UPDATE} > security > halving_chain`]: {
        "what a new binding deletes": /A change deletes its halving events: halving_events_deleted/,
        "who writes bitcoin's halvings": /on bitcoin the app writes them every 6 h/,
        "how to have them now": /now: chains\.refresh/,
        "who writes the others": /on the others you do \(events\.create\)/
      }
    };

    assertSays(says);
  });

  // User story (ADR-0060 §11):
  // As the operator whose agent starts a research run from the dossier,
  // I want its cycles line to cost about 40 tokens on the text my agent
  // receives, with every price at its widest,
  // so that the dossier says where the coin stands in its cycle without
  // spending the read's budget on it.
  //
  // Acceptance criteria:
  // - The server's line (7- and 8-digit prices at 6 decimals), which
  //   api_v1_security_cycles_test.exs writes and holds the server to, stands
  //   in the returned text as compact JSON of at most 40 tokens, a token
  //   being four characters.
  it("hold the dossier's cycles line to about 40 tokens on the returned text", async () => {
    const { data } = JSON.parse(
      readFileSync(new URL("./fixtures/cycles/dossier-cycles.json", import.meta.url), "utf8")
    );
    const { client } = createRecordingClient({ data });
    const { content } = await callTool(client, DOSSIER, { id: 1 });
    const line = JSON.stringify(data.cycles);

    assert.ok(content[0].text.includes(`"cycles":${line}`), content[0].text);
    assert.ok(line.length / 4 <= 40, `the cycles line: ${line.length / 4} tokens`);
  });
});
