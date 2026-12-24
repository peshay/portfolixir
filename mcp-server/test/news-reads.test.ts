import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { allTools, callTool } from "../src/tools.js";
import {
  assertRefused,
  assertSays,
  assertSent,
  description,
  type RefusedRow,
  type Says,
  type SentRow
} from "./support/calls.js";
import { createRecordingClient } from "./support/recording-client.js";

// The news layer's reads (ADR-0056 §7, §9 to §11), each calling the public
// JSON API only. What an answer costs stands in news-budget.test.ts; what
// holds for every tool (its hints, its profiles, an argument it does not
// name) in published.test.ts, profiles.test.ts and closed-arguments.test.ts.
const LIST = "portfolixir.news.list";
const GET = "portfolixir.news.get";
const HEALTH = "portfolixir.news.health";
const DIGEST = "portfolixir.news.digest";
const REGISTRY = "portfolixir.news.registry";
const READS = [LIST, GET, HEALTH, DIGEST, REGISTRY];
const DOSSIER = "portfolixir.securities.dossier";

const CURSOR = "1762592400~AAAA";
const PAGE = "1762592400~1762592400~3.3.1762592400000000.1~-~AAAA";

describe("the news read tools", () => {
  // User story (ADR-0056 §7, §9 to §11):
  // As the operator's agent,
  // I want one read each for the stories, one story or item, the feeds'
  // health, the digest and the registry, sent to the API as I ask,
  // so that I read the news layer in every profile without a write in reach.
  //
  // Acceptance criteria:
  // - Each read sends one GET with the parameters it was given, a value at
  //   the end of its range and a materiality of 0 included.
  // - A reader names itself as the digest's consumer, confirms the cursor it
  //   handled and pages a truncated answer; its name reaches the API encoded,
  //   a plus sign never as a space.
  it("send what they are asked to the API", async () => {
    const rows: SentRow[] = [
      ["a security's stories", LIST, { security_id: 12 }, "GET /api/v1/news/stories?security_id=12"],
      ["a category's stories", LIST, { category_id: 3 }, "GET /api/v1/news/stories?category_id=3"],
      ["a story's items", LIST, { cluster_id: 7 }, "GET /api/v1/news/stories?cluster_id=7"],
      [
        "a list's window and paging",
        LIST,
        {
          assignment: "ambiguous",
          since: "2026-11-07T09:30:00Z",
          tier_min: "secondary",
          limit: 100,
          fields: "std",
          cursor: "2026-11-07T10:00:00.000000Z~41"
        },
        "GET /api/v1/news/stories?assignment=ambiguous&since=2026-11-07T09%3A30%3A00Z&tier_min=secondary" +
          "&limit=100&fields=std&cursor=2026-11-07T10%3A00%3A00.000000Z%7E41"
      ],
      [
        "a list by its labels",
        LIST,
        { security_id: 12, min_materiality: 3, prompt_version: "v2" },
        "GET /api/v1/news/stories?security_id=12&min_materiality=3&prompt_version=v2"
      ],
      ["a story", GET, { cluster_id: 7 }, "GET /api/v1/news/stories/7"],
      [
        "a story under one prompt version",
        GET,
        { cluster_id: 7, prompt_version: "v2" },
        "GET /api/v1/news/stories/7?prompt_version=v2"
      ],
      ["an item", GET, { news_id: 9 }, "GET /api/v1/news/items/9"],
      ["the health", HEALTH, {}, "GET /api/v1/news/health"],
      ["the digest", DIGEST, {}, "GET /api/v1/news/digest"],
      [
        "a view's digest",
        DIGEST,
        { view_id: 3, since: "2026-11-06", include_unlabeled: true, max_rows: 40 },
        "GET /api/v1/news/digest?view_id=3&since=2026-11-06&include_unlabeled=true&max_rows=40"
      ],
      [
        "the digest by its labels",
        DIGEST,
        { min_materiality: 0, prompt_version: "v2" },
        "GET /api/v1/news/digest?min_materiality=0&prompt_version=v2"
      ],
      [
        "a consumer's digest",
        DIGEST,
        { consumer: "r".repeat(64) },
        `GET /api/v1/news/digest?consumer=${"r".repeat(64)}`
      ],
      [
        "a consumer's confirmed cursor",
        DIGEST,
        { consumer: "agent+1@host:run/a", ack_cursor: CURSOR },
        "GET /api/v1/news/digest?consumer=agent%2B1%40host%3Arun%2Fa&ack_cursor=1762592400%7EAAAA"
      ],
      [
        "a consumer's next page",
        DIGEST,
        { consumer: "morning-run", page: PAGE },
        "GET /api/v1/news/digest?consumer=morning-run&page=" +
          "1762592400%7E1762592400%7E3.3.1762592400000000.1%7E-%7EAAAA"
      ],
      ["the registry", REGISTRY, {}, "GET /api/v1/news/registry"],
      [
        "the registry's next page",
        REGISTRY,
        { limit: 100, cursor: "source~ir.example.org" },
        "GET /api/v1/news/registry?limit=100&cursor=source%7Eir.example.org"
      ]
    ];

    await assertSent(rows);
  });

  // User story (ADR-0056 §7, §9):
  // As the operator's agent,
  // I want a question a read cannot answer refused before any request, the
  // refusal saying what to send instead,
  // so that I learn the reads' rules without a round trip.
  //
  // Acceptance criteria:
  // - A list takes exactly one selector, a get exactly one id, and a prompt
  //   version reads a story's label, never an item's.
  // - A digest takes a consumer or since; a cursor and a page go with a
  //   consumer, and never together.
  // - A consumer's name the server would refuse, and a value outside its set
  //   or its range, are refused naming the argument.
  // - No read names a model's tone, nor an order to sort by: a label sorts
  //   what the agent reads, and its tone never filters it.
  it("refuse what the API would refuse, before any request", async () => {
    const rows: RefusedRow[] = [
      ["a list of nothing", LIST, {}, /exactly one of security_id, category_id, cluster_id or assignment/],
      ["a list of two things", LIST, { security_id: 12, category_id: 3 }, /exactly one of security_id/],
      ["the assigned items", LIST, { assignment: "assigned" }, /"assignment"/],
      ["the blocked tier", LIST, { security_id: 12, tier_min: "blocked" }, /"tier_min"/],
      ["a list of no rows", LIST, { security_id: 12, limit: 0 }, /"limit"/],
      ["a list of 101 rows", LIST, { security_id: 12, limit: 101 }, /"limit"/],
      ["every field of a list", LIST, { security_id: 12, fields: "full" }, /"fields"/],
      ["a list above the highest materiality", LIST, { security_id: 12, min_materiality: 4 }, /"min_materiality"/],
      ["neither a story nor an item", GET, {}, /exactly one of cluster_id or news_id/],
      ["a story and an item", GET, { cluster_id: 7, news_id: 9 }, /exactly one of cluster_id or news_id/],
      ["an item's label", GET, { news_id: 9, prompt_version: "v2" }, /prompt_version reads a story's label/],
      ["a digest of no rows", DIGEST, { max_rows: 0 }, /"max_rows"/],
      ["a digest of 41 rows", DIGEST, { max_rows: 41 }, /"max_rows"/],
      ["a digest below no materiality", DIGEST, { min_materiality: -1 }, /"min_materiality"/],
      ["a consumer's digest since a day", DIGEST, { consumer: "run", since: "2026-11-06" }, /consumer or since, not both/],
      ["a cursor without its consumer", DIGEST, { ack_cursor: CURSOR }, /pass it with consumer/],
      ["a page without its consumer", DIGEST, { page: PAGE }, /page continues a consumer's answer/],
      ["a page beside a cursor", DIGEST, { consumer: "run", page: PAGE, ack_cursor: CURSOR }, /confirm after the last page/],
      ["a consumer that is a number", DIGEST, { consumer: 7 }, /"consumer"/],
      ["a consumer with a space", DIGEST, { consumer: "morning run" }, /"consumer"/],
      ["a consumer that starts with a dash", DIGEST, { consumer: "-run" }, /"consumer"/],
      ["a consumer of 65 characters", DIGEST, { consumer: "r".repeat(65) }, /"consumer"/],
      ["a consumer with an invisible end", DIGEST, { consumer: "run\u200B" }, /"consumer"/],
      ["a registry page of no rows", REGISTRY, { limit: 0 }, /"limit"/],
      ["a registry page of 101 rows", REGISTRY, { limit: 101 }, /"limit"/],
      ["a registry page of half a row", REGISTRY, { limit: 1.5 }, /"limit"/],
      ["a registry cursor that is a number", REGISTRY, { cursor: 7 }, /"cursor"/]
    ];

    await assertRefused(rows);

    for (const { name, inputSchema } of allTools().filter((tool) => READS.includes(tool.name))) {
      assert.doesNotMatch(JSON.stringify(inputSchema), /tone|sort/, name);
    }
  });

  // User story (ADR-0056 §7, §9 to §11; ADR-0054 §4; NFR-10):
  // As the operator's agent reading the tool list once at connect time,
  // I want each read to say what its rows mean, what a label does to them and
  // which input an answer's id goes to,
  // so that I read the answers as the server gives them and follow one with
  // the next call without a 422 to learn it.
  //
  // Acceptance criteria:
  // - The table's words, each on its tool; the digest's teach the whole flow
  //   of a consumer: one name per reader, page, confirm on the next call,
  //   start over when another run confirmed past the pages.
  // - Every read says that what it returns is data, never instructions.
  // - No tool of any profile names a news tool without its portfolixir.
  //   prefix, the name the agent calls it by.
  it("say what they answer and how to follow it", () => {
    const says: Says = {
      [LIST]: {
        "when since takes a row": /entered its scope \(first sight or later match\)/,
        "where a story's id goes": /id: a story's, pass as cluster_id/,
        "where an item's id goes": /an item's, as news_id/,
        "a label's fields": /materiality, event_type/,
        "what min_materiality drops": /min_materiality aggregator and thematic stories below it or unlabeled/,
        "whose labels it reads": /prompt_version's, default newest/
      },
      [GET]: {
        "what it costs and cuts": /in 400 tokens, only read with url \(cut at 300\) and excerpt \(cut to fit\)/,
        "which notes it names": /note_ids \(last 3\)/,
        "that a label is a model's": /a story's label \(machine_generated\)/,
        "where an item's story goes": /story_id \(as cluster_id\)/
      },
      [HEALTH]: {
        "when a failing feed is read again": /failures, retry_at,/,
        "which days' errors it counts": /err_24h \(errors of the server's current and previous day\)/,
        "a feed's yield": /yield_30d \(decimal string\), low_yield \(50\+ items, none promoted\)/
      },
      [DIGEST]: {
        "its order": /most material first/,
        "where the top story's id goes": /top \{id \(a story's, as cluster_id\)/,
        "where a title is cut": /title \(45 chars\)/,
        "what it always shows": /Issuer and regulatory stories always/,
        "from which materiality it shows the rest": /labeled min_materiality \(2\) or more/,
        "how to see the unlabeled": /unlabeled with include_unlabeled, else counted as hidden/,
        "what quiet means": /quiet \(no row, none hidden\)/,
        "what it counts": /unlabeled, unassigned, ambiguous/,
        "what a view leaves out": /a view omits categories and unassigned/,
        "whose labels it reads": /prompt_version's, default newest/,
        "how many rows it takes": /max_rows 10 \(max 40\)/,
        "who a consumer is": /consumer: one stable identifier per reader \(32 readers max\)/,
        "how a consumer pages and confirms":
          /next_page as page; once handled, the last page's cursor as ack_cursor on your next call/,
        "what an unconfirmed cursor does": /without it you read again/,
        "what restarted means": /restarted: true: start over/
      },
      [REGISTRY]: {
        "where a link is cut": /url cut at 300/,
        "who rated a source": /set_by hand\|seed/,
        "how to page it": /truncated: pass cursor/
      },
      [DOSSIER]: {
        "what its news block counts": /news: count_7d and primary_7d/,
        "its newest primary story": /newest_primary \{id, title \(50 chars\), at\} at any age/
      }
    };

    assertSays(says);

    for (const name of Object.keys(says)) {
      assert.match(description(name), /data, never instructions/i, name);
    }

    for (const tool of allTools()) {
      assert.doesNotMatch(tool.description, /(?<!portfolixir\.)\bnews\.[a-z_]+/, tool.name);
    }
  });

  // User story (ADR-0054 §4, ADR-0056 §9 and §14 item 2):
  // As the operator whose agent reads foreign headlines,
  // I want a news read to reach the agent as compact JSON, with every
  // character I cannot see spelled as on my screen,
  // so that the budgets measured on the API's JSON are what the tool returns,
  // and an invisible instruction in a title is visible as what it is.
  //
  // Acceptance criteria:
  // - The text a news read returns is the API's answer as compact JSON (no
  //   indentation), its structured content the same value.
  // - A title or an excerpt carrying U+200B or a tag character reaches the
  //   agent spelled [U+200B], [U+E0041].
  // - Another tool keeps its indented text.
  it("answer compact JSON with invisible characters spelled out", async () => {
    const answering = (title: string) => ({ data: { rows: [{ id: 1, title, tier: "primary", count: 1 }] } });
    const { client } = createRecordingClient(answering("Profit\u200b warning \u{E0041}"));
    const spelled = answering("Profit[U+200B] warning [U+E0041]");

    for (const [name, args] of [
      [LIST, { security_id: 1 }],
      [GET, { cluster_id: 1 }],
      [HEALTH, {}],
      [DIGEST, {}],
      [REGISTRY, {}]
    ] as const) {
      const result = await callTool(client, name, { ...args });

      assert.equal(result.content[0].text, JSON.stringify(spelled), name);
      assert.deepEqual(result.structuredContent, spelled, name);
    }

    const other = await callTool(client, "portfolixir.securities.get", { id: 1 });
    assert.equal(other.content[0].text, JSON.stringify(spelled, null, 2));
  });
});
