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
  // - The log and the calendar each say that an import leaves them in place,
  //   so that nobody backs them up or writes them again.
  // - The append says what the server sets, what the agent has to, and which
  //   of its fields only a thesis carries.
  // - The calendar's default scope is the catalog, not the holdings; a queue
  //   says what sets it apart from the one beside it.
  const says: Says = {
    [LOG]: {
      "that nothing goes away": /never changed or deleted/,
      "how a finding is withdrawn": /retraction/,
      "that a re-import keeps it": /An import leaves every entry in place/,
      "the thesis derived from it": /thesis_state/
    },
    [APPEND]: {
      "that nobody changes an entry": /nobody can change or delete it/,
      "how a finding is withdrawn": /withdrawn by a retraction \(kind retraction, supersedes_id on it/,
      "who sets the source quality": /source_quality is set, not guessed/,
      "how a news story is kept": /A news story: send cluster_id and body/,
      "what the server takes from the story":
        /the server takes the rest from it/,
      "what the body is": /A summary, never the article/,
      "where a direction goes": /A call to score is portfolixir\.predictions\.create/
    },
    [`${APPEND} > note > as_of`]: { "that it is not in the future": /not after today/ },
    [EVENTS]: {
      "that an event books nothing": /An event books nothing/,
      "that a re-import keeps it":
        /A later Portfolio Performance import leaves events and research notes in place, with their ids/
    },
    [EVENT]: { "what timing is": /timing says how well you know it/ },
    [UPCOMING]: {
      "whose events it lists": /the whole catalog, held or not/,
      "that the holdings are a filter": /held_only=true narrows to what is held and then misses a candidate's dates/,
      "when a window is due": /as soon as any day of it is/,
      "that nothing is pushed": /Nothing is pushed: ask/
    },
    [STALE]: { "that it is not the unconfirmed queue": /future dates included/ }
  };

  for (const field of ["conviction", "invalidation_condition", "time_stop"]) {
    says[`${APPEND} > note > ${field}`] = { "whose field it is": /thesis entries only/i };
  }

  for (const tool of [EVENT, EVENT_UPDATE]) {
    says[`${tool} > event > checked_at`] = { "that it is not in the future": /no later than tomorrow/ };
  }

  it("say what an entry and an event are, and which question each queue answers", () => {
    assertSays(says);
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
  // - The list and the single call say so too, and until when one is open.
  it("say that a call is permanent, how it is measured and when it resolves", () => {
    const reads: Says = {
      [PREDICTIONS]: {
        "until when a call is open": /until resolves_on has passed and its end close is in/,
        "why one stays unresolved": /no_start_close, no_end_close, no_benchmark_close or no_fx_rate/,
        "the due query": /due_before/
      },
      [PREDICTION]: {
        "until when it is open": /open until its end close is in/,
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
        "that it cannot be taken back": /PERMANENT: nobody can change, withdraw or delete it/,
        "what becomes of a mistake": /a mistake counts too/,
        "that it is no order": /never a trade/,
        "what a call below 0.50 is": /below that, record the other direction/,
        "a rate's scale and its bound": /rate:0\.02 for 2 % a year \(at most 1\)/,
        "which close it starts from": /Measured from the last close up to today \(UTC\)/,
        "until when it is open": /a call stays open until its end close is in/,
        "where its thesis stands": /note_id: the research entry behind it/,
        "what it holds in place": /its securities can then never be merged or deleted/
      },
      [`${PREDICT} > model`]: { "whose model to name": /the model you run on/ }
    });

    const write = description(PREDICT);
    assert.ok(write.indexOf("PERMANENT") < write.indexOf("\"0.50\" to"), "permanence stands before the fields");

    for (const read of [PREDICTIONS, PREDICTION]) {
      assertSays({ [read]: { "that a call is permanent": /permanent/i } });
    }
  });
});
