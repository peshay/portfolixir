import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { allTools } from "../src/tools.js";
import {
  assertRefused,
  assertSays,
  assertSent,
  description,
  type RefusedRow,
  type Says,
  type SentRow
} from "./support/calls.js";

// What the agent knows and claims about a security: the research log, the
// calendar of its events and the recorded predictions, each tool calling the
// public JSON API only (ADR-0002). What an entry and an event take from the
// news stands in news-writes.test.ts, a halving in cycles.test.ts, the words
// of every delta and capped read and of every permanent write in
// descriptions.test.ts, what holds for every tool in published.test.ts,
// profiles.test.ts and closed-arguments.test.ts.
const LOG = "portfolixir.notes.list";
const APPEND = "portfolixir.notes.append";
const UNREVIEWED = "portfolixir.notes.unreviewed";
const UNCORROBORATED = "portfolixir.notes.uncorroborated";
const EXPIRING = "portfolixir.notes.expiring";

const EVENTS = "portfolixir.events.list";
const EVENT = "portfolixir.events.create";
const EVENT_UPDATE = "portfolixir.events.update";
const EVENT_DELETE = "portfolixir.events.delete";
const UPCOMING = "portfolixir.events.upcoming";
const UNCONFIRMED = "portfolixir.events.unconfirmed";
const STALE = "portfolixir.events.stale";

const PREDICT = "portfolixir.predictions.create";
const PREDICTIONS = "portfolixir.predictions.list";
const PREDICTION = "portfolixir.predictions.get";
const CALIBRATION = "portfolixir.predictions.calibration";

const SINCE = "2026-06-01T00:00:00Z";
const SINCE_QUERY = "since=2026-06-01T00%3A00%3A00Z";

const NOTE = { body: "checked the 10-Q", source_quality: "primary", as_of: "2026-08-02" };

describe("the research-log and event tools", () => {
  // User story (ADR-0044 §7, #750; ADR-0048 with FR-44; #771, #776, #830):
  // As the agent starting a research run,
  // I want a security's log and calendar, the queues over the catalog and the
  // writes to reach their routes with every filter I give,
  // so that a run starts from one call and works the queue it asked for.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request, the filters in the query, the
  //   entry or the event in the body under its own name.
  // - Every kind of entry is written by the one append, a refuted finding
  //   withdrawn by one that supersedes it; an event's change names only what
  //   changed.
  // - There is no tool to change or delete an entry.
  it("send each read and write to its route", async () => {
    const thesis = { kind: "thesis", ...NOTE, conviction: "high", invalidation_condition: "margin below 20 %" };
    const retraction = { kind: "retraction", ...NOTE, body: "withdrawn", supersedes_id: 41 };
    const event = { kind: "earnings", date: "2026-11-04", timing: "exact", source_quality: "primary" };

    const rows: SentRow[] = [
      ["a security's log", LOG, { security_id: 7 }, "GET /api/v1/securities/7/notes?limit=200"],
      [
        "the log since a run",
        LOG,
        { security_id: 7, limit: 3, since: SINCE },
        `GET /api/v1/securities/7/notes?limit=3&${SINCE_QUERY}`
      ],
      ["a thesis", APPEND, { security_id: 7, note: thesis }, "POST /api/v1/securities/7/notes", { note: thesis }],
      [
        "a finding withdrawn",
        APPEND,
        { security_id: 7, note: retraction },
        "POST /api/v1/securities/7/notes",
        { note: retraction }
      ],
      ...["evidence", "invalidation_check", "event_result", "risk", "decision"].map((kind): SentRow => [
        `an entry of kind ${kind}`,
        APPEND,
        { security_id: 7, note: { kind, ...NOTE } },
        "POST /api/v1/securities/7/notes",
        { note: { kind, ...NOTE } }
      ]),
      ["the positions unreviewed", UNREVIEWED, { days: 90, limit: 4 }, "GET /api/v1/notes/unreviewed?days=90&limit=4"],
      [
        "a security's uncorroborated entries",
        UNCORROBORATED,
        { security_id: 7, include_superseded: true, limit: 6 },
        "GET /api/v1/notes/uncorroborated?security_id=7&include_superseded=true&limit=6"
      ],
      [
        "a security's expiring blocks",
        EXPIRING,
        { days: 7, security_id: 7, limit: 8 },
        "GET /api/v1/notes/expiring?days=7&security_id=7&limit=8"
      ],

      ["a security's events", EVENTS, { security_id: 7 }, "GET /api/v1/securities/7/events?limit=200"],
      [
        "the events changed since a run",
        EVENTS,
        { security_id: 7, limit: 3, since: SINCE },
        `GET /api/v1/securities/7/events?limit=3&${SINCE_QUERY}`
      ],
      ["a new event", EVENT, { security_id: 7, event }, "POST /api/v1/securities/7/events", { event }],
      [
        "an event confirmed",
        EVENT_UPDATE,
        { id: 3, event: { confirmed: true, checked_at: "2026-09-19" } },
        "PATCH /api/v1/security_events/3",
        { event: { confirmed: true, checked_at: "2026-09-19" } }
      ],
      ["an event removed", EVENT_DELETE, { id: 3 }, "DELETE /api/v1/security_events/3"],
      ["the events ahead", UPCOMING, {}, "GET /api/v1/events/upcoming?limit=200"],
      [
        "the earnings ahead of what is held",
        UPCOMING,
        { days: 14, kind: "earnings", held_only: true, limit: 5 },
        "GET /api/v1/events/upcoming?days=14&kind=earnings&held_only=true&limit=5"
      ],
      [
        "a security's events nobody confirmed",
        UNCONFIRMED,
        { security_id: 7, kind: "earnings", held_only: true, limit: 5 },
        "GET /api/v1/events/unconfirmed?security_id=7&kind=earnings&held_only=true&limit=5"
      ],
      [
        "a security's events unread for a quarter",
        STALE,
        { days: 90, security_id: 7, kind: "earnings", held_only: true, limit: 5 },
        "GET /api/v1/events/stale?days=90&security_id=7&kind=earnings&held_only=true&limit=5"
      ]
    ];

    await assertSent(rows);

    assert.deepEqual(
      allTools().filter(({ name }) => /^portfolixir\.notes\./.test(name)).map(({ name }) => name),
      [LOG, APPEND, UNREVIEWED, UNCORROBORATED, EXPIRING]
    );
  });

  // Acceptance criteria (ADR-0044, ADR-0048):
  // - An entry of a kind or a source quality of its own, an entry without its
  //   text, an event without its kind, its day or how well the day is known,
  //   and a horizon for the queue that has none are refused before any
  //   request.
  it("refuse what the log and the calendar cannot hold, before any request", async () => {
    const event = { kind: "earnings", date: "2026-11-04", timing: "exact" };
    const { kind, date, timing } = event;

    const rows: RefusedRow[] = [
      ["a kind of its own", APPEND, { security_id: 7, note: { kind: "hunch", ...NOTE } }, /"kind"/],
      [
        "a quality of its own",
        APPEND,
        { security_id: 7, note: { kind: "evidence", ...NOTE, source_quality: "vibes" } },
        /"source_quality"/
      ],
      ["an entry without its text", APPEND, { security_id: 7, note: { kind: "evidence" } }, /"body"/],
      ["an event without its kind", EVENT, { security_id: 7, event: { date, timing } }, /"kind"/],
      ["an event without its day", EVENT, { security_id: 7, event: { kind, timing } }, /"date"/],
      ["an event that does not say how sure its day is", EVENT, { security_id: 7, event: { kind, date } }, /"timing"/],
      ["a horizon for what is past", UNCONFIRMED, { days: 30 }, /"days"/]
    ];

    await assertRefused(rows);
  });

  // User story (#831's lesson: agents read descriptions, not pages; ADR-0044,
  // ADR-0048 with #831; #749, #766; ADR-0056 §8, idea I13):
  // As the agent that keeps the log and the calendar, or an outside
  // aggregator that appends the news it reads to it,
  // I want each tool to say what its entry is, what never goes away and which
  // question its queue answers,
  // so that a finding is withdrawn and not edited, a news item lands as a
  // summary with its link, and a candidate's date is not missed.
  //
  // Acceptance criteria:
  // - Every read of both says that a Portfolio Performance re-import does not
  //   destroy them.
  // - The append says what the server sets, what the agent has to, and which
  //   of its fields only a thesis carries.
  // - The calendar's default scope is the catalog, not the holdings; a queue
  //   says what sets it apart from the one beside it.
  const says: Says = {
    [LOG]: {
      "that nothing goes away": /NEVER vanish/,
      "how a finding is withdrawn": /retraction/,
      "the thesis derived from it": /thesis_state/
    },
    [APPEND]: {
      "that nobody changes an entry": /never updated or deleted, by anyone/,
      "how a finding is withdrawn": /kind=retraction with supersedes_id/,
      "who sets the source quality": /SET, not guessed/,
      "which day as_of is": /as_of is the statement's cut-off date/,
      "what valid_until is for": /valid_until carries a dated block/,
      "how a news story is kept": /A news story: cluster_id and body/,
      "what the server takes from the story":
        /the server sets kind evidence \(or send event_result\), as_of, source_url, source_quality \(send none\)/,
      "what the body is": /A summary, never the article/,
      "where a direction goes": /portfolixir\.predictions\.create with note_id/,
      "what it counts for": /counts for portfolixir\.notes\.unreviewed/,
      "what a thesis's review is": /last_reviewed_at \(thesis and invalidation_check entries\)/,
      "whose entry it is": [
        /derived from the credential/,
        /machine_generated is reserved for a local-model path/,
        /journaled under the API token/
      ]
    },
    [`${APPEND} > note > as_of`]: { "that it is not in the future": /not after today/ },
    [EVENTS]: { "that an event books nothing": /never converted into a transaction/ },
    [EVENT]: { "what timing is": /HOW WELL YOU KNOW THE DATE/ },
    [UPCOMING]: {
      "whose events it lists": /WHOLE CATALOG/,
      "that the holdings are a filter": /NEVER the default/,
      "when a window is due": /ANY day it could fall on/,
      "that nothing is pushed": /PULL ONLY/
    },
    [STALE]: { "that it is not the unconfirmed queue": /a different read from portfolixir\.events\.unconfirmed/ }
  };

  for (const field of ["conviction", "invalidation_condition", "time_stop"]) {
    says[`${APPEND} > note > ${field}`] = { "whose field it is": /thesis entries only/i };
  }

  for (const tool of [EVENT, EVENT_UPDATE]) {
    says[`${tool} > event > checked_at`] = { "that it is not in the future": /no later than tomorrow/ };
  }

  it("say what an entry and an event are, and which question each queue answers", () => {
    assertSays(says);

    for (const read of [LOG, UNREVIEWED, UNCORROBORATED, EXPIRING, EVENTS, UPCOMING, UNCONFIRMED, STALE]) {
      assertSays({
        [read]: {
          "that a re-import keeps it":
            /A Portfolio Performance re-import does not destroy the research log or the security events/
        }
      });
    }
  });
});

describe("the prediction tools", () => {
  const call = {
    security_id: 12,
    direction: "outperform",
    probability: "0.65",
    benchmark: "security:7",
    resolves_on: "2027-05-03",
    model: "example-model-1"
  };

  // User story (ADR-0055 §5):
  // As the agent with a view on a position,
  // I want one write that records a call and three reads that resolve and
  // score the calls,
  // so that how much weight my calls deserve is a figure, not a memory.
  //
  // Acceptance criteria:
  // - The call is sent as it was given, its probability a string from "0.50"
  //   to "0.99"; each read sends the filters it was given and no other.
  it("send a call, and what resolves and scores the calls, to its route", async () => {
    const argued = { ...call, note_id: 41, rationale: "The thesis entry's ramp-up." };
    const least = { ...call, direction: "underperform", probability: "0.50", benchmark: "rate:0.02" };
    const most = { ...call, probability: "0.99" };

    const rows: SentRow[] = [
      ["a call with its thesis", PREDICT, argued, "POST /api/v1/predictions", { prediction: argued }],
      ["the least sure call, against a rate", PREDICT, least, "POST /api/v1/predictions", { prediction: least }],
      ["the surest call", PREDICT, most, "POST /api/v1/predictions", { prediction: most }],
      ["the calls", PREDICTIONS, {}, "GET /api/v1/predictions?basis=short"],
      [
        "a model's open calls due on a security",
        PREDICTIONS,
        {
          security_id: 12,
          status: "open",
          author: "agent",
          model: "example-model-1",
          due_before: "2027-01-01",
          limit: 20
        },
        "GET /api/v1/predictions?security_id=12&status=open&author=agent&model=example-model-1" +
          "&due_before=2027-01-01&limit=20&basis=short"
      ],
      ["a call", PREDICTION, { id: 5 }, "GET /api/v1/predictions/5?basis=short"],
      ["the calibration", CALIBRATION, {}, "GET /api/v1/predictions/calibration?basis=short"],
      [
        "a model's calibration over a year",
        CALIBRATION,
        { author: "agent", model: "example-model-1", from: "2026-01-01", to: "2026-12-31" },
        "GET /api/v1/predictions/calibration?author=agent&model=example-model-1&from=2026-01-01&to=2026-12-31&basis=short"
      ]
    ];

    await assertSent(rows);
  });

  // Acceptance criteria (ADR-0055):
  // - A probability that is a number, below 0.50, certain or of one place, a
  //   call that leaves out one of its fields and a day it was made on are
  //   refused before any request.
  it("refuse a call that could not be scored, before any request", async () => {
    const rows: RefusedRow[] = [
      ["a probability that is a number", PREDICT, { ...call, probability: 0.65 }, /"probability"/],
      ["a call for the other direction", PREDICT, { ...call, probability: "0.49" }, /"probability"/],
      ["a certain call", PREDICT, { ...call, probability: "1.00" }, /"probability"/],
      ["a probability of one place", PREDICT, { ...call, probability: "0.7" }, /"probability"/],
      ...Object.keys(call).map(
        (field): RefusedRow => [`a call without its ${field}`, PREDICT, { ...call, [field]: undefined }, new RegExp(`"${field}"`)]
      ),
      ["the day it was made", PREDICT, { ...call, made_at: "2020-01-01T00:00:00Z" }, /"made_at"/]
    ];

    await assertRefused(rows);
  });

  // User story (ADR-0055 with its amendment of 2026-11-05):
  // As the agent about to record a permanent call,
  // I want the descriptions to say that it cannot be taken back and what the
  // server will do with it,
  // so that I learn it before the first write, send no call that is refused
  // and do not wonder why one past its date still reads open.
  //
  // Acceptance criteria:
  // - The write says that a call is permanent before it names a field.
  // - The reads say so too, and until when a call is open.
  it("say that a call is permanent, how it is measured and when it resolves", () => {
    const reads: Says = {
      [PREDICTIONS]: {
        "until when a call is open": /until resolves_on has passed and its end close is in/,
        "why one stays unresolved": /no_start_close, no_end_close, no_benchmark_close or no_fx_rate/,
        "the due query": /due_before/
      },
      [PREDICTION]: {
        "which close it starts from": /the last on or before that day/,
        "until when it is open": /open after it until its end close is in/,
        "the figure it is scored by": /excess/
      },
      [CALIBRATION]: {
        "the score, its error and its reference": [/Brier/, /standard_error/, /0\.25/],
        "how bold the calls were": /sharpness/,
        "what a thin band answers": /"too_few" under 20/,
        "whose calls it tells apart": /per author and per model/
      }
    };

    assertSays({
      ...reads,
      [PREDICT]: {
        "that it cannot be taken back": /PERMANENT: it cannot be edited, withdrawn or deleted/,
        "what becomes of a mistake": [/a mistaken one stays and counts/, /a correction is a new prediction/],
        "that it is no order": /never a trade/,
        "what a call below 0.50 is": /0\.49 is refused before any request; record the other direction at 0\.51/,
        "a rate's scale and its bound": /rate:0\.02 is 2 % a year, above 1 is refused/,
        "which close it starts from": /the last close on or before the UTC day made/,
        "until when it is open": /stays open after resolves_on until its end close is in \(at most 7 days\)/,
        "whose model to name": /name the model you run on/,
        "where its thesis stands": /portfolixir\.notes\.append/,
        "what the server sets": /made_at/,
        "what it holds in place": /from ever being merged or deleted \(retire only\)/
      },
      [`${PREDICT} > model`]: { "whose model to name": /the model you run on/ }
    });

    const write = description(PREDICT);
    assert.ok(write.indexOf("PERMANENT") < write.indexOf("probability is"), "permanence stands before the fields");

    for (const read of Object.keys(reads)) {
      assertSays({ [read]: { "that a call is permanent": /permanent/i } });
    }
  });
});
