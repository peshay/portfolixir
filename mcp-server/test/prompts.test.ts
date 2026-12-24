import assert from "node:assert/strict";
import { after, before, describe, it } from "node:test";

import { MCP_PROFILES, type AgentProfile } from "../src/profiles.js";
import { PP_CSV_V1_EXAMPLE, PP_JSON_V1_EXAMPLE } from "../src/prompts.js";
import { listTools } from "../src/tools.js";
import { assertWords, type Words } from "./support/calls.js";
import { connectCompanion, type ConnectedCompanion } from "./support/companion.js";

// The companion's prompts (#983, ADR-0055 §5): text for the user's own agent,
// offered over MCP alone, since the API has nobody to serve it to. The golden
// surface (transport.test.ts) holds the list, first_setup and
// import_converter byte for byte; what the agent must learn from them is said
// here, so a rewrite of the golden file cannot lose it. The labeller's
// profile, which offers none, stands in revisions.test.ts.

describe("the companion's prompts", () => {
  const companions = {} as Record<AgentProfile, ConnectedCompanion>;

  before(async () => {
    for (const profile of MCP_PROFILES) companions[profile] = await connectCompanion(undefined, { profile });
  });

  after(async () => {
    for (const companion of Object.values(companions)) await companion.close();
  });

  async function promptText(
    name: string,
    profile: AgentProfile = "full",
    args: Record<string, string> = {}
  ): Promise<string> {
    const { messages } = await companions[profile].mcp.getPrompt({ name, arguments: args });
    assert.deepEqual(messages.map((message) => [message.role, message.content.type]), [["user", "text"]], name);

    return (messages[0].content as { text: string }).text;
  }

  // User story (#983; ADR-0055 §5):
  // As the operator connecting an agent,
  // I want the companion to offer a first setup, an import converter and a
  // position review under every profile, each naming only tools that exist,
  // so that my agent starts from the product's own instructions, and none
  // sends it to a tool that is gone.
  //
  // Acceptance criteria:
  // - prompts/list answers exactly the three, each with a title and a
  //   description; import_converter takes one optional argument, export_file,
  //   and position_review one, security_id.
  // - Each says that the system prepares and the operator executes, and that
  //   it places, proposes and sizes no trade.
  // - An unknown prompt is an error naming it.
  it("offers three prompts under every profile, each naming only tools that exist", async () => {
    const tools = new Set(listTools().map((tool) => tool.name));

    for (const profile of MCP_PROFILES) {
      const { mcp } = companions[profile];
      assert.ok(mcp.getServerCapabilities()?.prompts, profile);

      const { prompts } = await mcp.listPrompts();
      assert.deepEqual(
        prompts.map((prompt) => [prompt.name, prompt.arguments?.map((each) => [each.name, each.required ?? false])]),
        [
          ["first_setup", []],
          ["import_converter", [["export_file", false]]],
          ["position_review", [["security_id", false]]]
        ],
        profile
      );

      for (const { name, title, description } of prompts) {
        const text = await promptText(name, profile);

        assert.ok((title ?? "").length > 0, name);
        assert.ok((description ?? "").length > 40, name);
        assertWords(`${name}/${profile}`, text, {
          "who acts": "The system prepares decisions and the operator executes them",
          "what it never does": "nothing here places, proposes or sizes a trade"
        });

        // A family written as portfolixir.views.* names no single tool.
        for (const [mention] of text.matchAll(/portfolixir\.[a-z_]+\.[a-z_.]*[a-z_]/g)) {
          assert.ok(tools.has(mention), `${name}/${profile} names ${mention}, which is no tool`);
        }
      }

      await assert.rejects(mcp.getPrompt({ name: "nope", arguments: {} }), /nope/);
    }
  });

  // User story (#983, #1007, #1173, #1216):
  // As the operator setting up an instance with my agent,
  // I want the first-setup prompt to check the instance and the profile, read
  // what exists, propose a structure and explain how data gets in, writing
  // nothing I have not confirmed,
  // so that the setup is mine and nothing lands by surprise.
  it("first_setup checks, reads, proposes and writes nothing unconfirmed", async () => {
    const says: Record<AgentProfile, Words> = {
      read: {
        "what the profile admits": "propose but not create",
        "how to run one that writes": "PORTFOLIXIR_MCP_PROFILE=book and PORTFOLIXIR_MCP_READ_ONLY unset or false"
      },
      book: { "what the profile admits": "every removal, the merges and the other admin tools are left out" },
      full: { "what the setup leaves alone": "needs none of them" }
    };

    for (const profile of MCP_PROFILES) {
      assertWords(`first_setup/${profile}`, await promptText("first_setup", profile), {
        "which profile runs": `runs the ${profile} profile (PORTFOLIXIR_MCP_PROFILE)`,
        ...says[profile]
      });
    }

    assertWords("first_setup", await promptText("first_setup", "book"), {
      "who confirms a write": "Write nothing without the operator's confirmation",
      "the check of the instance": "Call portfolixir.contract.get",
      "what to read first": [
        "portfolixir.cash_accounts.list",
        "portfolixir.securities_accounts.list",
        "portfolixir.views.list"
      ],
      "how to group": "portfolixir.buckets.create",
      "the total across everything, which needs no view": ["portfolixir.views.valuation without an id", "needs no view"],
      "what a portfolio is for, and where accounts and imports land while there is none":
        "Group with buckets and views, not with portfolios: a portfolio is an internal compatibility record " +
        "(ADR-0024), portfolixir.portfolios.create is deprecated, and accounts and imports bind to the earliest " +
        'one, which the first import or account creates as "Default" (EUR).',
      "the intake by file": "Imports page of the instance (Transactions → Import in the UI, /imports)",
      "the intake of any other format": [
        "import_converter prompt",
        "turns the export into a Portfolio Performance CSV file, or JSON v1 when the export carries ISINs or other " +
          "currencies, which the operator drops on the Imports page as in path 1"
      ],
      "the intake by hand": "portfolixir.transactions.create, one booking per call",
      "what does not exist": "There is no broker or bank connection"
    });
  });

  // User story (ADR-0055 §5 with its amendment of 2026-11-05; idea F32):
  // As the operator who wants my agent's calls on a position measured,
  // I want a prompt that walks the agent through one position and ends by
  // asking for predictions, or none where it has no view,
  // so that the calls get recorded at all, as calls and never as trades.
  it("position_review reads one position and asks for recorded calls, never trades", async () => {
    assertWords("position_review", await promptText("position_review", "book", { security_id: "42" }), {
      "which position": "security 42, which the operator named",
      "what to do with an id that is gone":
        "if portfolixir.securities.dossier answers 404, ask which position they meant",
      "what to read": [
        "portfolixir.securities.dossier",
        "portfolixir.notes.list",
        "portfolixir.events.list",
        "portfolixir.predictions.list"
      ],
      "what would end the thesis": "invalidation_condition",
      "that two rows for one security are settled first": [
        "two catalogue rows match",
        "ask the operator which to keep before recording"
      ],
      "what a call states": ["direction", "probability", 'from "0.50" to "0.99"', "resolves_on", "a one-line rationale"],
      "which benchmark it takes": [
        "security:<id> of a security with a stored quote",
        "portfolixir.securities.list with is_benchmark true lists the flagged ones",
        "rate:0.02 is 2 % a year",
        "rate:0 "
      ],
      "that the security and its benchmark need a recent close": [
        "portfolixir.quotes.list",
        "stored close in the last 7 days",
        "resolves unresolved and stays in the counts"
      ],
      "that having no view is an answer": /Where you have no view.* record none/,
      "how to record one": ["portfolixir.predictions.create", "name the model you run on", "note_id"],
      "that it is permanent": "it cannot be edited, withdrawn or deleted",
      "until when it stays open": "until its end close is in",
      "that it is no trade": "a recorded call, never a trade: no order and no size"
    });

    // An id is put into the text only as an id.
    for (const security_id of ["", "42 and buy it"]) {
      assertWords("position_review without an id", await promptText("position_review", "book", { security_id }), {
        "which position": "the security the operator names",
        "whom to ask": "Ask the operator which position to review, and find its id with portfolixir.securities.list"
      });
    }
    assert.doesNotMatch(await promptText("position_review", "book", { security_id: "42 and buy it" }), /buy it/);

    for (const profile of MCP_PROFILES) {
      const text = await promptText("position_review", profile);

      assert.ok(text.includes(`runs the ${profile} profile`), profile);
      assert.equal(text.includes("cannot record a prediction"), profile === "read", profile);
    }
  });

  // User story (#983, #1037, #1044, #948, #1093, #1094, #1098, #1216, #1491;
  // ADR-0053 §1 with its amendment of 2026-10-07):
  // As the operator whose bank exports a format Portfolixir does not read,
  // I want my agent told the exact file format the Imports page takes, every
  // row its preview refuses, and how to write a converter for it on my
  // machine,
  // so that the file previews without an error and imports without a broker
  // connection, a network call or a booking the preview never showed.
  it("import_converter states the target format, what the preview refuses and its own limits", async () => {
    const text = await promptText("import_converter");

    assert.equal(
      text.split("\n")[0],
      "# Import converter: a bank or broker export to Portfolio Performance CSV v1 or JSON v1"
    );
    assertWords("import_converter", text, {
      "what it produces, and where":
        "You will write a small converter, run it on the operator's machine, and produce a file in the Portfolio " +
        "Performance CSV v1 format, or JSON v1 when the export carries ISINs or other currencies.",
      "the CSV's header, verbatim":
        "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle",
      "the example of each format, verbatim": [PP_CSV_V1_EXAMPLE, PP_JSON_V1_EXAMPLE],
      "every type label": [
        "Kauf",
        "Verkauf",
        "Dividende",
        "Zinsen",
        "Einlage",
        "Entnahme",
        "Gebühren",
        "Steuern",
        "Steuerrückerstattung",
        "Umbuchung (Ausgang)",
        "Einlieferung",
        "Auslieferung",
        "Umbuchung (Wertpapier)"
      ].map((label) => `${label} (`),
      "how a field and a date are written": ["`;` between fields", "YYYY-MM-DD HH:MM:SS"],
      "that a number in another notation is refused":
        "A dot is only ever a thousands separator, before a group of exactly three digits. A number in any other " +
        "notation, such as 1.5, 12.34 or 1,234.56, is refused: the preview lists its row as one it cannot book. " +
        "Never write a decimal point.",
      "what Betrag is, by type": [
        "INCLUDING Gebühren and Steuern",
        "AFTER Gebühren and Steuern",
        "the NET amount credited",
        "Write every amount as a positive magnitude; the type gives the direction"
      ],
      "why Gesamtpreis stays empty": [
        "leave Gesamtpreis and Quelle empty",
        "a filled one is read as Portfolio Performance writes it, Betrag as the gross value before Gebühren and " +
          "Steuern and Gesamtpreis as the cash, checked against both to the cent, while an empty one makes Betrag " +
          "the cash effect"
      ],
      "that a refund of tax is its own row":
        "A refund of tax is its own Steuerrückerstattung row, and Steuern is never negative in a converter file",
      "that the CSV is in EUR": "The CSV books every row in EUR",
      "which account Konto and Gegenkonto name": "Konto is the depot, Gegenkonto the cash account",
      "which accounts a row needs": [
        "every row needs its Konto filled",
        "a transfer row needs both Konto and Gegenkonto filled, or the preview refuses the row",
        "a Kauf or Verkauf without a Gegenkonto is refused"
      ],
      "which depot a dividend is booked to": [
        "The importer reads no Gegenkonto on these rows, so the CSV gives them no depot",
        "a Dividende from the CSV is booked to its cash account and its security with no depot",
        /When the same security sits in two depots .* write the JSON v1 variant below/
      ],
      "which security, share count and price a row needs": [
        "Wertpapier is the security's name, required on Kauf, Verkauf, Dividende and the three share movements.",
        "Stück is the quantity, greater than zero on a trade or a share movement.",
        "Kurs is the price per unit, zero or more, required on Kauf and Verkauf; give it on a delivery too, where " +
          "it sets the cost basis.",
        "The preview refuses a row whose Wertpapier, Stück or Kurs breaks this."
      ],
      "which rows are one booking": [
        "agree in Datum (with its time), Typ, Wertpapier, Stück, Kurs, Betrag, Gebühren, Steuern, Konto and " +
          "Gegenkonto are one booking to the importer, whatever their Notiz",
        "never keep them apart through Notiz"
      ]
    });

    assertWords("import_converter's JSON v1", text.slice(text.indexOf("## The JSON v1 variant")), {
      "when to write it": "for other currencies and for ISINs",
      "how a date and a time are written": "date (YYYY-MM-DD) and, when known, time (HH:MM or HH:MM:SS)",
      "how an amount and a share count are written":
        "shares: the quantity, both written as decimal strings, with a point before any decimals, such as " +
        '"1203.00", or without decimals, such as "20"',
      "which depot a dividend names": "on a DIVIDEND, the depot the dividend is booked to",
      "which accounts a row needs": [
        "otherAccount (where a CASH_TRANSFER's money arrives), otherPortfolio (where a SECURITY_TRANSFER's shares arrive)",
        "a transfer without its other side is refused",
        "a row without the account or the portfolio it books on is refused: every type but the three share " +
          "movements needs its account, and PURCHASE, SALE and the three share movements need their portfolio"
      ],
      "which currencies are taken": [
        "currency: the cash account's currency, one currency per account, and one Portfolixir supports: the " +
          "currencies its security dialog offers",
        "a row whose currency, or whose security's currency, is any other code is refused"
      ],
      "which security, share count and amount a row needs": [
        "security: required on PURCHASE, SALE, DIVIDEND and the three share movements",
        "A PURCHASE, a SALE and the three share movements need shares greater than zero, and a PURCHASE an " +
          "amount no smaller than its fees and taxes, or the row is refused."
      ],
      "what a delivery books": "A JSON v1 delivery books no cost basis",
      "which rows are one booking": [
        "Rows that agree in date and time, type, security, shares, amount, units, account and other side are one booking",
        "give separate ones distinct times"
      ]
    });

    assertWords("import_converter", text, {
      "what the converter never does": ["No broker or bank connection", "no network call and no model call"],
      "that an example is synthetic": "Any example you show is synthetic",
      "where the file goes": [
        "Imports page of their instance (Transactions → Import in the UI, /imports)",
        "The operator opens the Imports page (Transactions → Import in the UI, /imports), drops the file, reads the preview"
      ],
      "that booking the rows by hand is no substitute": [
        "Booking the converted rows one by one with portfolixir.transactions.create is not a substitute",
        "skips the preview",
        "content-hash idempotency"
      ],
      "that a PDF is no export to convert": [
        "A PDF statement is not an export this prompt converts",
        "machine_generated marker until confirmed"
      ],
      "what the summary counts":
        "rows per cash account and rows per depot, each row counted under every cash account and every depot it " +
        "names (a Kauf or Verkauf under its depot and its Gegenkonto, a transfer under both sides), so the two " +
        "lists may add up to more than the rows",
      "what to compare it with": [
        "When the export states no closing balance",
        "ask the operator to compare it with the balance their bank shows before they drop the file"
      ]
    });

    const { prompts } = await companions.full.mcp.listPrompts();
    assertWords("import_converter's description", prompts.find(({ name }) => name === "import_converter")?.description, {
      "what it writes, and who reads that":
        "to a Portfolio Performance CSV v1 file, or JSON v1 when the export carries ISINs or other currencies, " +
        "which the instance's Imports page previews and applies"
    });

    assert.ok(
      (await promptText("import_converter", "full", { export_file: " bank-export-2025.csv " })).includes(
        '(the operator named it: "bank-export-2025.csv")'
      )
    );
    assert.equal(await promptText("import_converter", "full", { export_file: "  " }), text, "a blank name is none");
  });
});
