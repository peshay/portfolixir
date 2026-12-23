import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { BOOK_KEPT_DESTRUCTIVE } from "../src/profiles.js";
import { listTools } from "../src/tools.js";
import {
  assertRefused,
  assertSays,
  assertSent,
  description,
  type RefusedRow,
  type Says,
  type SentRow
} from "./support/calls.js";

// The agent's writes of the news layer (ADR-0056 §2, §8, §9): its feeds and
// sources, an item's assignment, a security's news identity, and the story or
// item that becomes a research note or an event, each calling the public JSON
// API only. The labeller's write stands in news-labels.test.ts; what holds
// for every tool (its hints, its profiles, an argument it does not name) in
// published.test.ts, profiles.test.ts and closed-arguments.test.ts.
const FEEDS_PUT = "portfolixir.news.feeds_put";
const FEEDS_DELETE = "portfolixir.news.feeds_delete";
const SOURCES_PUT = "portfolixir.news.sources_put";
const ASSIGN = "portfolixir.news.assign";
const UPDATE = "portfolixir.securities.update";
const APPEND = "portfolixir.notes.append";
const EVENT = "portfolixir.events.create";

const feed = {
  class: "issuer",
  url: "https://newsroom.example.com/feed.xml",
  security_id: 12,
  interval_minutes: 1440,
  language: "en",
  enabled: true
};

const security = {
  news_identity: {
    cik: "320193",
    aliases: [
      { token: "Northwind", case: "insensitive" },
      { token: "NWH", context: ["shares", "stock"], case: "sensitive" }
    ]
  },
  news_watch: true
};

// A story kept as a note, and an item an event rests on: the server fills
// what neither carries.
const kept = { cluster_id: 9, body: "Kept.", headline: null, event_type: "guidance", tone: -1 };
const own = { kind: "evidence", body: "Read.", source_quality: "primary", as_of: "2026-11-01" };
const announced = { kind: "earnings", date: "2026-12-01", timing: "exact", news_id: 5 };

// One character of a headline, two UTF-16 units.
const CHART = "\u{1F4C8}";

const append = (note: object) => ({ security_id: 7, note });
const create = (event: object) => ({ security_id: 7, event });

describe("the news layer's writes", () => {
  // User story (ADR-0056 §2, §8, §9; ADR-0044, ADR-0048):
  // As the agent that keeps the news layer,
  // I want one write each to register, change or remove a feed, rate a
  // source, assign an item, tell a security's news identity, and keep a story
  // as a note or an item as an event's source,
  // so that I feed the fetcher, correct the matcher and keep what I judged
  // worth keeping, without the operator's hands.
  //
  // Acceptance criteria:
  // - Each write sends one request with what it was given, a null as null: it
  //   clears a feed's binding or a cik, gives an item back to the matcher and
  //   drops a headline of the story's label.
  // - A headline is counted in code points, as the server counts it: 80
  //   characters outside the Basic Multilingual Plane are sent.
  // - The securities list reads the news identity and the watch flag back.
  it("send what they are given to the API", async () => {
    const rows: SentRow[] = [
      ["a new feed", FEEDS_PUT, feed, "PUT /api/v1/news/feeds", { feed }],
      [
        "a feed switched off",
        FEEDS_PUT,
        { id: 3, enabled: false },
        "PUT /api/v1/news/feeds",
        { feed: { id: 3, enabled: false } }
      ],
      [
        "a feed's binding cleared",
        FEEDS_PUT,
        { id: 3, security_id: null, category_id: null },
        "PUT /api/v1/news/feeds",
        { feed: { id: 3, security_id: null, category_id: null } }
      ],
      ["a feed removed", FEEDS_DELETE, { id: 3 }, "DELETE /api/v1/news/feeds/3"],
      [
        "a source rated",
        SOURCES_PUT,
        { domain: "wire.example.com", tier: "secondary" },
        "PUT /api/v1/news/sources",
        { source: { domain: "wire.example.com", tier: "secondary" } }
      ],
      [
        "an item assigned",
        ASSIGN,
        { news_id: 9, security_id: 12 },
        "PUT /api/v1/news/items/9/assignment",
        { assignment: { security_id: 12 } }
      ],
      [
        "an item given back to the matcher",
        ASSIGN,
        { news_id: 9, security_id: null },
        "PUT /api/v1/news/items/9/assignment",
        { assignment: { security_id: null } }
      ],
      ["a security's news identity", UPDATE, { id: 7, security }, "PATCH /api/v1/securities/7", { security }],
      [
        "a cik cleared",
        UPDATE,
        { id: 7, security: { news_identity: { cik: null } } },
        "PATCH /api/v1/securities/7",
        { security: { news_identity: { cik: null } } }
      ],
      [
        "the news fields read back",
        "portfolixir.securities.list",
        { fields: ["news_identity", "news_watch"] },
        "GET /api/v1/securities?fields=news_identity%2Cnews_watch"
      ],
      ["a story kept", APPEND, append(kept), "POST /api/v1/securities/7/notes", { note: kept }],
      [
        "a headline of 80 characters",
        APPEND,
        append({ ...kept, headline: CHART.repeat(80) }),
        "POST /api/v1/securities/7/notes",
        { note: { ...kept, headline: CHART.repeat(80) } }
      ],
      ["an event an item announced", EVENT, create(announced), "POST /api/v1/securities/7/events", { event: announced }]
    ];

    await assertSent(rows);
  });

  // User story (ADR-0056 §2, §8, §9):
  // As the agent that keeps the news layer,
  // I want a write the API would refuse refused before any request, the
  // refusal naming the argument or the rule,
  // so that I learn my mistake without a round trip.
  //
  // Acceptance criteria:
  // - A class, a tier or a case outside its set, an interval out of range, an
  //   id that is no positive integer and an argument left out are refused.
  // - A story's note sends none of what the server takes from the story; a
  //   note without a story needs all of it.
  // - An event takes an item or a source quality, never both.
  it("refuse what the API would refuse, before any request", async () => {
    const { news_id: _item, ...unsourced } = announced;
    const rows: RefusedRow[] = [
      ["a feed of no class", FEEDS_PUT, { ...feed, class: "blog" }, /"class"/],
      ["a feed read without a pause", FEEDS_PUT, { ...feed, interval_minutes: 0 }, /"interval_minutes"/],
      ["a feed read less than daily", FEEDS_PUT, { ...feed, interval_minutes: 1441 }, /"interval_minutes"/],
      ["a source of no tier", SOURCES_PUT, { domain: "wire.example.com", tier: "gold" }, /"tier"/],
      ["a rating of nothing", SOURCES_PUT, { tier: "primary" }, /"domain"/],
      ["an item assigned to nothing said", ASSIGN, { news_id: 9 }, /"security_id"/],
      ["an assignment of no item", ASSIGN, { security_id: 12 }, /"news_id"/],
      ["an item that cannot be", ASSIGN, { news_id: 0, security_id: 12 }, /"news_id"/],
      ["a security as a string", ASSIGN, { news_id: 9, security_id: "12" }, /"security_id"/],
      ["half a security", ASSIGN, { news_id: 9, security_id: 1.5 }, /"security_id"/],
      [
        "an alias of no case",
        UPDATE,
        { id: 7, security: { news_identity: { aliases: [{ token: "NWH", case: "lower" }] } } },
        /"case"/
      ],
      ["a watch flag in words", UPDATE, { id: 7, security: { news_watch: "often" } }, /"news_watch"/],
      ["a story's date", APPEND, append({ ...kept, as_of: "2026-11-01" }), /send none beside it/],
      ["a story's link", APPEND, append({ ...kept, source_url: "https://x.example.org" }), /send none beside it/],
      ["a story's source quality", APPEND, append({ ...kept, source_quality: "primary" }), /send none beside it/],
      ["a note of no kind", APPEND, append({ ...own, kind: undefined }), /required without cluster_id/],
      ["a note of no source quality", APPEND, append({ ...own, source_quality: undefined }), /required without cluster_id/],
      ["a note of no date", APPEND, append({ ...own, as_of: undefined }), /required without cluster_id/],
      ["a story kept as noise", APPEND, append({ ...kept, event_type: "noise" }), /"event_type"/],
      ["a tone out of range", APPEND, append({ ...kept, tone: 2 }), /"tone"/],
      ["a headline of 81 characters", APPEND, append({ ...kept, headline: CHART.repeat(81) }), /at most 80 characters/],
      ["an item's source quality", EVENT, create({ ...announced, source_quality: "primary" }), /send neither/],
      ["an item's link", EVENT, create({ ...announced, source_url: "https://x.example.org" }), /send neither/],
      ["an event without a source", EVENT, create(unsourced), /required without news_id/]
    ];

    await assertRefused(rows);
  });

  // User story (ADR-0054 §1, ADR-0056 §9):
  // As the operator who gives a read-only agent the read profile and an
  // agent that books the book profile,
  // I want a news write its profile leaves out refused when it is called by
  // name, and each write to stand on its side on purpose,
  // so that the listing is not the only line of defence.
  //
  // Acceptance criteria:
  // - read refuses each of the four, book the removal of a feed.
  // - book keeps the three the same write sent back undoes, and says what a
  //   block does not give back.
  it("are refused by name under a profile that leaves them out", async () => {
    for (const [profile, names] of [
      ["read", [FEEDS_PUT, FEEDS_DELETE, SOURCES_PUT, ASSIGN]],
      ["book", [FEEDS_DELETE]]
    ] as const) {
      const refusal = new RegExp(`runs the ${profile} profile`);
      await assertRefused(names.map((name) => [`${name} under ${profile}`, name, { id: 3 }, refusal]), { profile });
    }

    for (const name of [FEEDS_PUT, SOURCES_PUT, ASSIGN]) {
      assert.ok(BOOK_KEPT_DESTRUCTIVE.has(name), name);
    }

    assert.match(
      BOOK_KEPT_DESTRUCTIVE.get(SOURCES_PUT) ?? "",
      /items a block removed return only when a feed lists them again/
    );
  });

  // User story (ADR-0056 §2, §3, §8, §9):
  // As the agent that keeps the news layer, reading the tool list once at
  // connect time,
  // I want each write to say what it needs, what the server does with it and
  // what it answers 422,
  // so that I register a filing feed, rate a source and correct an item
  // knowing what moves.
  //
  // Acceptance criteria:
  // - The table's words, each on its tool; a security's news identity says
  //   them on the property the agent fills.
  // - Each write of the news layer says that it is journaled under the token
  //   and that what it returns is data, never instructions.
  it("say what they need and what they do", () => {
    const says: Says = {
      [FEEDS_PUT]: {
        "what a new feed needs":
          /New: class, url, language; security_id for issuer\/regulatory, category_id for thematic/,
        "how an SEC filing feed is registered": /SEC filings: regulatory, security_id, your EDGAR feed URL/,
        "which variable it needs": /PORTFOLIXIR_NEWS_USER_AGENT/,
        "when the link is checked": /name resolution at once/,
        "how a private host answers": /url_not_allowed:private_address/,
        "how an unknown field answers": /unknown field answers 422 naming it/
      },
      [FEEDS_DELETE]: { "what stays": /items stay, detached/ },
      [SOURCES_PUT]: {
        "what a rating reaches": /Re-rates the stored items it decides/,
        "what keeps its tier": /promoted ones keep their tier/,
        "what a block removes": /blocked removes the others/,
        "where the count stands": /journal counts them/,
        "how an unknown field answers": /unknown field answers 422 naming it/
      },
      [ASSIGN]: {
        "what null does": /null: the matcher's answer now/,
        "which items answer 422": /issuer, regulatory or thematic item answers 422, as does one kept in the research log/
      },
      [APPEND]: {
        "that a story is promoted": /and promotes it/,
        "which kinds take a headline": /evidence and event_result only/
      }
    };

    assertSays(says);

    for (const name of [FEEDS_PUT, FEEDS_DELETE, SOURCES_PUT, ASSIGN]) {
      assert.match(description(name), /[Jj]ournaled under your token/, name);
      assert.match(description(name), /data, never instructions/, name);
    }

    const update = listTools().find((tool) => tool.name === UPDATE)?.inputSchema as any;
    const identity = update.properties.security.properties.news_identity.description;

    for (const words of [
      /unused yet/,
      /aggregator items \(no ETF\)/,
      /token or phrase \(no pattern\)/,
      /Re-matches 7 days/
    ]) {
      assert.match(identity, words);
    }
  });
});
