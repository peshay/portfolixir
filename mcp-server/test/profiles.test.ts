import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  ADMIN_TOOLS,
  BOOK_KEPT_DESTRUCTIVE,
  LABEL_TOOLS,
  MCP_PROFILES,
  profileSwitch
} from "../src/profiles.js";
import { listTools } from "../src/tools.js";
import { assertRefused, assertSent } from "./support/calls.js";
import { connectCompanion, publishedInstructions } from "./support/companion.js";
import { createRecordingClient } from "./support/recording-client.js";

// The agent's three profiles: one companion, one switch with three levels.
// The admin set is the list `book` leaves out, and every tool that can
// overwrite or remove has to be placed. The fourth profile, the news
// labeller's, stands in news-labels.test.ts; that a host receives the list
// its profile has, in published.test.ts.

describe("the companion's tool profiles", () => {
  // User story (A1, #992):
  // As the operator configuring the companion,
  // I want one variable with three levels, the old read-only switch still
  // honoured, and a conflicting pair refused at boot,
  // so that an upgrade changes nothing and a contradiction never runs.
  //
  // Acceptance criteria:
  // - PORTFOLIXIR_MCP_PROFILE takes read, book or full (any case, trimmed);
  //   unset or empty is full.
  // - PORTFOLIXIR_MCP_READ_ONLY=true alone is read; beside PROFILE=read it
  //   agrees; beside PROFILE=book or full it stops the companion with both
  //   variables named.
  // - READ_ONLY=false (the shipped default) only means the switch is off, so
  //   it never conflicts with a profile.
  // - An unknown profile, or an unreadable READ_ONLY, stops the companion with
  //   its variable named.
  it("reads the profile and the read-only switch together, strictly", () => {
    assert.deepEqual([...MCP_PROFILES], ["read", "book", "full"]);

    for (const readOnly of [undefined, "", "0", "false", " FALSE "]) {
      assert.equal(profileSwitch(undefined, readOnly), "full", String(readOnly));
      assert.equal(profileSwitch("", readOnly), "full", String(readOnly));
      assert.equal(profileSwitch("read", readOnly), "read", String(readOnly));
      assert.equal(profileSwitch(" Book ", readOnly), "book", String(readOnly));
      assert.equal(profileSwitch("FULL", readOnly), "full", String(readOnly));
    }

    for (const readOnly of ["1", "true", " TRUE "]) {
      assert.equal(profileSwitch(undefined, readOnly), "read", readOnly);
      assert.equal(profileSwitch("", readOnly), "read", readOnly);
      assert.equal(profileSwitch("read", readOnly), "read", readOnly);

      for (const profile of ["book", "full"]) {
        assert.throws(
          () => profileSwitch(profile, readOnly),
          (error: Error) =>
            /PORTFOLIXIR_MCP_PROFILE/.test(error.message) &&
            /PORTFOLIXIR_MCP_READ_ONLY/.test(error.message) &&
            error.message.includes(profile),
          `${profile} beside READ_ONLY=${readOnly}`
        );
      }
    }

    for (const profile of ["admin", "write", "readonly", "true", "ful"]) {
      assert.throws(
        () => profileSwitch(profile, undefined),
        /PORTFOLIXIR_MCP_PROFILE must be read, book or full/,
        profile
      );
    }

    for (const readOnly of ["yes", "on", "2", "readonly"]) {
      for (const profile of [undefined, "read", "book"]) {
        assert.throws(
          () => profileSwitch(profile, readOnly),
          /PORTFOLIXIR_MCP_READ_ONLY must be true or false/,
          `${profile} beside READ_ONLY=${readOnly}`
        );
      }
    }
  });

  // User story (A1, #992; D-5's principle; security review 2026-10-12, H13):
  // As the operator who lets an agent book unattended,
  // I want every tool that can overwrite or remove to be placed on purpose,
  // either in the admin set the book profile leaves out or in the list of
  // overwrites it keeps, each with its reason,
  // so that a new destructive tool cannot reach a book run by default.
  //
  // Acceptance criteria:
  // - Every tool with destructiveHint sits in exactly one of the two lists,
  //   and no other tool in either, so book has every create.
  // - Every entry carries a one-line reason.
  // - Every tool that removes, and every merge, is admin, and so are the ISIN
  //   change and a rule's retirement and new version, which both close the
  //   version in force. A write that the previous value sent again undoes is
  //   kept: a plan's activation, the crash benchmark, a dashboard, a logo, a
  //   news feed, a news source's rating, an item's assignment.
  it("places every destructive tool in exactly one list, with its reason", () => {
    const tools = listTools();
    const names = (kept: typeof tools) => kept.map((tool) => tool.name).sort();

    assert.deepEqual(
      [...ADMIN_TOOLS.keys(), ...BOOK_KEPT_DESTRUCTIVE.keys()].sort(),
      names(tools.filter((tool) => tool.annotations.destructiveHint)),
      "each tool that carries destructiveHint stands in ADMIN_TOOLS or in BOOK_KEPT_DESTRUCTIVE (src/profiles.ts)"
    );

    for (const [name, reason] of [...ADMIN_TOOLS, ...BOOK_KEPT_DESTRUCTIVE]) {
      assert.match(reason, /^\S.{10,}$/, `${name} needs its reason, in one line`);
    }

    for (const name of [
      ...names(tools.filter((tool) => tool.method === "DELETE" || tool.name.endsWith(".merge"))),
      "portfolixir.securities.isin_change",
      "portfolixir.policy_rules.add_version",
      "portfolixir.policy_rules.retire",
      "portfolixir.quotes.release"
    ]) {
      assert.ok(ADMIN_TOOLS.has(name), `${name} removes, merges or cannot be undone: it is admin`);
    }

    for (const name of [
      "portfolixir.plans.activate",
      "portfolixir.crashes.benchmark_put",
      "portfolixir.dashboards.put",
      "portfolixir.securities.logo_put",
      "portfolixir.securities.logo_discover",
      "portfolixir.news.feeds_put",
      "portfolixir.news.sources_put",
      "portfolixir.news.assign"
    ]) {
      assert.ok(BOOK_KEPT_DESTRUCTIVE.has(name), `${name} can be put back: book keeps it`);
    }
  });

  // User story (A1, #992; ADR-0056 §9; #1421):
  // As the operator reading why a tool sits where it does,
  // I want each reason to be true of the code, the residues a kept write
  // leaves named where they occur,
  // so that "book can undo it" never promises more than the inverse does.
  //
  // Acceptance criteria:
  // - The former-name removals say that a rename records one, and so why a
  //   rename round trip is no single inverse write.
  // - The logo's delete says that its image comes back only by its address.
  // - The two account updates say that a rename back keeps the in-between
  //   name as a former name, which only the admin removal clears.
  // - The quote upsert says that a provider date it replaced stays manual
  //   until the admin release.
  // - A crash name turned into a manual window says that it cannot be put
  //   back while its window is not detected.
  // - A source's rating says that what a block removed returns only when a
  //   feed lists it again.
  it("states the residues of the kept writes truthfully", () => {
    for (const [list, name, words] of [
      [ADMIN_TOOLS, "portfolixir.cash_accounts.remove_former_name", /a rename records/],
      [ADMIN_TOOLS, "portfolixir.securities_accounts.remove_former_name", /a rename records/],
      [ADMIN_TOOLS, "portfolixir.securities.logo_delete", /Deletes the stored image.*comes back only by putting its URL/],
      [
        BOOK_KEPT_DESTRUCTIVE,
        "portfolixir.cash_accounts.update",
        /keeps the in-between name as a former name.*remove_former_name \(admin\)/
      ],
      [
        BOOK_KEPT_DESTRUCTIVE,
        "portfolixir.securities_accounts.update",
        /keeps the in-between name as a former name.*remove_former_name \(admin\)/
      ],
      [
        BOOK_KEPT_DESTRUCTIVE,
        "portfolixir.quotes.upsert",
        /stays manual until portfolixir\.quotes\.release \(admin\)/
      ],
      [
        BOOK_KEPT_DESTRUCTIVE,
        "portfolixir.crashes.put",
        /from_name.*cannot be put back while its window is not detected/
      ],
      [
        BOOK_KEPT_DESTRUCTIVE,
        "portfolixir.news.sources_put",
        /items a block removed return only when a feed lists them again/
      ]
    ] as const) {
      assert.match(list.get(name) ?? "", words, name);
    }
  });

  // User story (A1, #992; E25 S7, G26, T-8):
  // As the operator choosing a profile,
  // I want each profile to list exactly its tools to the host,
  // so that the agent only sees what it may call, and an agent I let only
  // read finds no write.
  //
  // Acceptance criteria:
  // - read lists exactly the tools with readOnlyHint, those routed through
  //   POST or reaching a provider among them.
  // - book lists every tool but the admin set: the reads, every create, and
  //   the overwrites it keeps.
  // - full, and no profile at all, list every tool but the news labeller's
  //   two.
  it("lists exactly each profile's tools", () => {
    const all = listTools();
    const names = (tools: typeof all) => tools.map((tool) => tool.name);
    const listed = (profile: "read" | "book" | "full") => names(listTools({ profile }));

    assert.deepEqual(listed("read"), names(all.filter((tool) => tool.annotations.readOnlyHint)));
    assert.ok(listed("read").includes("portfolixir.securities.search_online"));
    assert.ok(listed("read").includes("portfolixir.splits.preview"));

    assert.deepEqual(listed("book"), names(all.filter((tool) => !ADMIN_TOOLS.has(tool.name))));

    assert.deepEqual(listed("full"), names(all));
    assert.ok(!names(all).some((name) => LABEL_TOOLS.has(name)));
  });

  // User story (A1, #992; D-14's security lens; E25 S7, G26):
  // As the operator whose agent may call a tool it guessed or cached,
  // I want a tool its profile leaves out refused at the call itself, before
  // any request, with the profile and the variable named,
  // so that the listing is not the only line of defence.
  //
  // Acceptance criteria:
  // - Under read, every write, and under book, every admin tool is refused
  //   through the server as a tool error naming the tool, the profile and the
  //   variable that chose it, read's older one too; book's says why it leaves
  //   the tool out and which profile has it. No API request is made.
  // - Under read, a read, and under book, a create and a kept overwrite reach
  //   the API.
  it("refuses every tool its profile leaves out at the call, before any request", async () => {
    for (const [profile, refusal] of [
      ["read", /the read profile, read-only \(PORTFOLIXIR_MCP_PROFILE=read, or PORTFOLIXIR_MCP_READ_ONLY=true\)/],
      ["book", /the book profile \(PORTFOLIXIR_MCP_PROFILE=book\).* under the full profile/]
    ] as const) {
      const { client, requests } = createRecordingClient();
      const { mcp, close } = await connectCompanion(client, { profile });
      const listed = listTools({ profile });

      try {
        for (const { name } of listTools().filter((tool) => !listed.includes(tool))) {
          const answer: any = await mcp.callTool({ name, arguments: {} });
          const text = answer.content[0].text;

          assert.equal(answer.isError, true, `${profile}: ${name}`);
          assert.ok(text.startsWith(`${name} is not available`), `${profile}: ${text}`);
          assert.match(text, refusal, `${profile}: ${name}`);
          if (profile === "book") assert.ok(text.includes(`(this one: ${ADMIN_TOOLS.get(name)})`), text);
        }
      } finally {
        await close();
      }

      assert.deepEqual(requests, [], `${profile}: a refused call reached the API`);
    }
  });

  it("sends what its profile lists, and nothing for a name no tool has", async () => {
    const split = { security_id: 7, date: "2026-08-01", ratio_numerator: 2, ratio_denominator: 1 };

    await assertSent(
      [
        ["a read", "portfolixir.securities.get", { id: 7 }, "GET /api/v1/securities/7?basis=short"],
        ["a read routed through POST", "portfolixir.splits.preview", split, "POST /api/v1/splits/preview", split]
      ],
      { profile: "read" }
    );

    const transaction = { notes: "corrected" };
    const view = { name: "Everything" };

    await assertSent(
      [
        [
          "a kept overwrite",
          "portfolixir.transactions.update",
          { id: 9, transaction },
          "PATCH /api/v1/transactions/9",
          { transaction }
        ],
        ["a create", "portfolixir.views.create", { view }, "POST /api/v1/views", { view }]
      ],
      { profile: "book" }
    );

    await assertRefused([
      ["a name no tool has", "portfolixir.unknown", {}, /Unknown Portfolixir MCP tool: portfolixir\.unknown/]
    ]);
  });

  // User story (A1, #992):
  // As the agent connecting to the companion,
  // I want the server instructions to say which profile runs,
  // so that a tool I do not see is not a mystery.
  //
  // Acceptance criteria:
  // - The instructions name the active profile, the variable and what the
  //   profile lists, in one clause.
  // - The admin set leaves out the ISIN change, not "identity changes":
  //   securities.update still rewrites an identifier reversibly.
  it("names the active profile in the server instructions", async () => {
    for (const [profile, scope] of [
      ["read", /it lists only the tools that change nothing/],
      ["book", /leaves out the admin tools \(every removal, the merges, the ISIN change/],
      ["full", /it lists every tool but the news labeller's two/]
    ] as const) {
      const instructions = (await publishedInstructions({ profile })) ?? "";

      assert.ok(instructions.includes(`runs the ${profile} profile (PORTFOLIXIR_MCP_PROFILE)`), profile);
      assert.match(instructions, scope, profile);
      assert.doesNotMatch(instructions, /identity change/, profile);
    }
  });
});
