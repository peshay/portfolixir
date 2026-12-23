import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, it } from "node:test";

import { callTool } from "../src/tools.js";
import { createRecordingClient } from "./support/recording-client.js";

// ADR-0056 §10 and the coverage rule (AGENTS.md "Coverage runs both ways";
// Sprint 28, N7's coverage): news.registry lists the feeds and sources the
// operator's news page shows, calling the API only. Its budget (plan D-8,
// carry-forward 4) is measured on the text the tool returns: the fixture is
// the server's first two pages of the worst case from
// test/portfolixir_web/controllers/api_v1_news_registry_test.exs, ids at the
// widest a bigint is; that test fails when it no longer matches.
const REGISTRY = "portfolixir.news.registry";
const FIXTURE = new URL("./fixtures/news-budget/registry-worst-case.json", import.meta.url);

// The budget of a page at the default limit of 40 rows.
const BUDGET = 4_500;

// Characters / 4, counted in code points, of the text the agent receives.
const tokens = (text: string) => Array.from(text).length / 4;

describe("the news registry tool", () => {
  // User story (plan D-8, carry-forward 4):
  // As the operator whose agent pays for every token it reads,
  // I want each page of the registry to hold its budget on the text my
  // agent receives, however long a feed's link or a domain,
  // so that reading the registry costs what was stated.
  //
  // Acceptance criteria:
  // - The registry answers compact JSON, its structured content the same.
  // - The fixture's pages at the default limit (40 feeds of links 300
  //   characters wide as spelled; 40 sources of 253-character domains),
  //   every id at its widest, are each at most 4,500 tokens.
  it("holds each page of the worst case to its budget on the returned text", async () => {
    const pages = JSON.parse(readFileSync(FIXTURE, "utf8"));
    assert.equal(pages.length, 2);

    for (const page of pages) {
      const { client } = createRecordingClient({ data: page.data });
      const result = await callTool(client, REGISTRY, {});
      const text = result.content[0].text;

      assert.doesNotMatch(text, /\n/, "compact JSON");
      assert.deepEqual(JSON.parse(text), result.structuredContent);
      assert.ok(tokens(text) <= BUDGET, `${tokens(text)} tokens`);
    }
  });
});
