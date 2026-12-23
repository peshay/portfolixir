import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, it } from "node:test";

import { callTool, type ToolPolicy } from "../src/tools.js";
import type { Args } from "./support/calls.js";
import { createRecordingClient } from "./support/recording-client.js";

// ADR-0056 §9, §14 item 2 and the amendment of 2026-11-08, C5: what a news
// read costs is measured on the text the tool returns, where every character
// an operator cannot see is spelled [U+XXXX] (ADR-0054 §4). The answers are
// the server's to its own worst cases, every id, count and tier at its widest;
// the tests that write them (PortfolixirWeb.CompanionBudget) say what each
// holds, and fail when it no longer matches what the server answers.
const FIXTURES = new URL("./fixtures/news-budget/", import.meta.url);
const server = (name: string) => JSON.parse(readFileSync(new URL(`${name}.json`, FIXTURES), "utf8"));

// Characters / 4, counted in code points, of the text the agent receives.
const tokens = (text: string) => Array.from(text).length / 4;

const LIST = "portfolixir.news.list";
const GET = "portfolixir.news.get";
const DIGEST = "portfolixir.news.digest";
const REGISTRY = "portfolixir.news.registry";
const UNLABELED = "portfolixir.news.unlabeled";
const DOSSIER = "portfolixir.securities.dossier";

// How the text spells the characters the server's worst titles are made of.
const HYPHEN = "[U+00AD]";
const TAG = "[U+E0041]";

interface Cost {
  what: string;
  tool: string;
  args?: Args;
  policy?: ToolPolicy;
  answer: { data: unknown };
  /** The most the text may cost, or the named part of its data where one is named. */
  tokens: number;
  part?: string;
  /** The most one of its rows may cost. */
  rowTokens?: number;
  /** An invisible character of the answer, as the text spells it. */
  spelled?: string;
}

describe("what a news read costs, as the tool returns it", () => {
  // User story (ADR-0056 §7, §9, §14 item 2; the amendment of 2026-11-08, C5):
  // As the operator whose agent and labeller pay for every token they read,
  // I want each news read to hold its budget on the text it returns, soft
  // hyphens and tag characters spelled out,
  // so that a feed that fills its titles with invisible characters, its links
  // or its domains cannot make a read cost ten times its budget, and a quiet
  // day costs almost nothing.
  //
  // Acceptance criteria:
  // - Each read's answer is compact JSON, its structured content the same.
  // - The digest at its default max_rows, and each page of a consumer's, at
  //   most 800 tokens; a consumer's with nothing new at most 100.
  // - 20 slim rows at most 1,500 and 60 a row; 20 std rows with their links at
  //   most 3,200 and 155 a row; one story at most 400.
  // - A page of the registry at most 4,500; the labeller's batch of 10, its
  //   ids of nine digits, at most 6,000; the dossier's news block about 50.
  it("holds its budget with invisible characters spelled out", async () => {
    const costs: Cost[] = [
      { what: "the digest", tool: DIGEST, answer: server("digest-soft-hyphens"), tokens: 800, spelled: HYPHEN },
      {
        what: "a consumer's first page",
        tool: DIGEST,
        args: { consumer: "budget-run" },
        answer: server("digest-cursor-soft-hyphens"),
        tokens: 800,
        spelled: HYPHEN
      },
      {
        what: "a consumer's last page",
        tool: DIGEST,
        args: { consumer: "budget-run", page: "1762592400~1762592400~3.3.1762592400000000.1~-~AAAA" },
        answer: server("digest-cursor-last-page"),
        tokens: 800,
        spelled: TAG
      },
      {
        what: "a view with nothing new for a consumer",
        tool: DIGEST,
        args: { consumer: "quiet-run", view_id: 3 },
        answer: server("digest-nothing-new-view"),
        tokens: 100
      },
      {
        what: "the universe with nothing new for a consumer",
        tool: DIGEST,
        args: { consumer: "quiet-run" },
        answer: server("digest-nothing-new-universe"),
        tokens: 100
      },
      {
        what: "20 slim rows",
        tool: LIST,
        args: { security_id: 1 },
        answer: server("list-tag-characters"),
        tokens: 1_500,
        rowTokens: 60,
        spelled: TAG
      },
      {
        what: "20 std rows",
        tool: LIST,
        args: { security_id: 1, fields: "std" },
        answer: server("list-std-long-links"),
        tokens: 3_200,
        rowTokens: 155,
        spelled: TAG
      },
      {
        what: "a story with a long link",
        tool: GET,
        args: { cluster_id: 1 },
        answer: server("get-tag-characters"),
        tokens: 400,
        spelled: TAG
      },
      {
        what: "a story whose domains are long too",
        tool: GET,
        args: { cluster_id: 1 },
        answer: server("get-worst-case"),
        tokens: 400,
        spelled: TAG
      },
      { what: "a registry page of feeds", tool: REGISTRY, answer: server("registry-worst-case")[0], tokens: 4_500 },
      { what: "a registry page of sources", tool: REGISTRY, answer: server("registry-worst-case")[1], tokens: 4_500 },
      {
        what: "the labeller's batch",
        tool: UNLABELED,
        args: { prompt_version: "v1" },
        policy: { profile: "label" },
        answer: server("unlabeled-worst-case"),
        tokens: 6_000,
        spelled: TAG
      },
      {
        what: "the dossier's news block",
        tool: DOSSIER,
        args: { id: 1 },
        answer: server("dossier-news"),
        part: "news",
        tokens: 50,
        spelled: TAG
      }
    ];

    for (const cost of costs) {
      const { client } = createRecordingClient(cost.answer);
      const result = await callTool(client, cost.tool, cost.args ?? {}, cost.policy);
      const text = result.content[0].text;
      const { data } = result.structuredContent as { data: Record<string, any> };
      const measured = tokens(cost.part === undefined ? text : JSON.stringify(data[cost.part]));

      assert.equal(text, JSON.stringify(result.structuredContent), `${cost.what} is compact JSON`);
      assert.ok(text.includes(cost.spelled ?? ""), `${cost.what} spells ${cost.spelled}`);
      assert.ok(measured <= cost.tokens, `${cost.what}: ${measured} tokens of ${cost.tokens}`);

      for (const row of cost.rowTokens === undefined ? [] : data.rows) {
        const one = tokens(JSON.stringify(row));
        assert.ok(one <= cost.rowTokens!, `a row of ${cost.what}: ${one} tokens of ${cost.rowTokens}`);
      }
    }
  });
});
