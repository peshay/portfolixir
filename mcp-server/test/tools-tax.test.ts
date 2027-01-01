import { describe, it } from "node:test";

import { assertRefused, assertSays, assertSent, type SentRow } from "./support/calls.js";

// The recorded tax side (ADR-0031): the statutory parameters, the taxpayer's
// profiles, the allowance orders and the brokers' statements with the trim
// budget read from them, each tool calling the public JSON API only
// (ADR-0002). To which scale an amount is rounded stands in
// descriptions.test.ts, what holds for every tool in published.test.ts,
// profiles.test.ts and closed-arguments.test.ts.
const PARAMETERS = "portfolixir.tax_parameters.list";
const PARAMETERS_UPSERT = "portfolixir.tax_parameters.upsert";
const PROFILES = "portfolixir.tax_profiles.list";
const PROFILE_CREATE = "portfolixir.tax_profiles.create";
const PROFILE_UPDATE = "portfolixir.tax_profiles.update";
const PROFILE_DELETE = "portfolixir.tax_profiles.delete";
const ORDERS = "portfolixir.allowance_orders.list";
const ORDER_PUT = "portfolixir.allowance_orders.put";
const ORDER_DELETE = "portfolixir.allowance_orders.delete";
const STATEMENTS = "portfolixir.tax_snapshots.list";
const STATEMENT = "portfolixir.tax_snapshots.get";
const STATEMENT_CREATE = "portfolixir.tax_snapshots.create";
const STATEMENT_UPDATE = "portfolixir.tax_snapshots.update";
const STATEMENT_DELETE = "portfolixir.tax_snapshots.delete";
const TRIM_BUDGET = "portfolixir.tax_snapshots.trim_budget";

const IDENTITY = { institution: "Example Bank", holder: "Owner", tax_year: 2025, as_of: "2025-12-31" };

// Every figure a statement's tax block carries.
const FIGURES = {
  taxable_income: "1500.00",
  allowance_granted: "1000.00",
  allowance_used: "400.00",
  loss_pot_equities: "2500.00",
  loss_pot_other: "120.50",
  loss_carryforward_prior_years: "300.00",
  withholding_tax_pot: "12.34",
  withholding_tax_credited: "5.67",
  capital_gains_tax_withheld: "275.00",
  solidarity_surcharge_withheld: "15.12",
  church_tax_withheld: "0.00"
};

describe("the tax tools", () => {
  // User story (#1504, N-27):
  // As the operator's agent writing a year's law,
  // I want the schema to say how many church tax rates a year holds,
  // so that a list the server refuses is refused before it is sent.
  it("refuse more church tax rates than there are states", async () => {
    const parameters = {
      tax_year: 2027,
      capital_gains_tax_rate: "0.25",
      solidarity_surcharge_rate: "0.055",
      saver_allowance_single: "1000.00",
      saver_allowance_joint: "2000.00",
      church_tax_rates: Array(17).fill("0.09")
    };

    await assertRefused([["17 rates", PARAMETERS_UPSERT, parameters, /"church_tax_rates"[^]*16/]]);
  });

  // User story (ADR-0031; #667):
  // As the operator's agent sizing a trim,
  // I want the parameters, the profiles, the allowance orders and the
  // recorded statements read and written over the companion,
  // so that I read the tax-free budget where I decide instead of from a PDF.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request, the record in the body under its
  //   own name; the id a correction names stays in the path.
  // - The parameters are Germany's when no jurisdiction is named.
  it("send each tax record's read and write to its route", async () => {
    const parameters = {
      tax_year: 2027,
      capital_gains_tax_rate: "0.25",
      solidarity_surcharge_rate: "0.055",
      saver_allowance_single: "1100.00",
      saver_allowance_joint: "2200.00"
    };
    const named = { jurisdiction: "DE", ...parameters, church_tax_rates: ["0.08", "0.09"] };
    const profile = { holder: "Owner", valid_from: "2024-01-01" };
    const corrected = { church_tax_liable: true, church_tax_rate: "0.09", assessment_type: "joint" };
    const order = { holder: "Owner", institution: "Example Bank", tax_year: 2025, amount_granted: "1000.00" };
    const statement = { ...IDENTITY, church_tax_rate: "0.09", ...FIGURES };

    const rows: SentRow[] = [
      ["the parameters", PARAMETERS, {}, "GET /api/v1/tax/parameters"],
      ["Germany's parameters", PARAMETERS, { jurisdiction: "DE" }, "GET /api/v1/tax/parameters?jurisdiction=DE"],
      [
        "a year's parameters",
        PARAMETERS_UPSERT,
        parameters,
        "PUT /api/v1/tax/parameters",
        { parameters: { jurisdiction: "DE", ...parameters } }
      ],
      [
        "a year's parameters with the church's rates",
        PARAMETERS_UPSERT,
        named,
        "PUT /api/v1/tax/parameters",
        { parameters: named }
      ],

      ["a holder's profiles", PROFILES, { holder: "Owner" }, "GET /api/v1/tax/profiles?holder=Owner"],
      ["a new profile", PROFILE_CREATE, profile, "POST /api/v1/tax/profiles", { profile }],
      [
        "a corrected profile",
        PROFILE_UPDATE,
        { profile_id: 4, ...corrected },
        "PATCH /api/v1/tax/profiles/4",
        { profile: corrected }
      ],
      ["a profile removed", PROFILE_DELETE, { profile_id: 4 }, "DELETE /api/v1/tax/profiles/4"],

      ["the allowance orders", ORDERS, {}, "GET /api/v1/tax/allowance_orders"],
      [
        "a bank's allowance order of a year",
        ORDERS,
        { holder: "Owner", institution: "Example Bank", tax_year: 2025 },
        "GET /api/v1/tax/allowance_orders?holder=Owner&institution=Example+Bank&tax_year=2025"
      ],
      ["an allowance order", ORDER_PUT, order, "PUT /api/v1/tax/allowance_orders", { allowance_order: order }],
      ["an allowance order removed", ORDER_DELETE, { allowance_order_id: 9 }, "DELETE /api/v1/tax/allowance_orders/9"],

      ["the statements", STATEMENTS, {}, "GET /api/v1/tax/statement_snapshots"],
      [
        "a bank's statements of a year",
        STATEMENTS,
        { holder: "Owner", institution: "Example Bank", tax_year: 2025 },
        "GET /api/v1/tax/statement_snapshots?holder=Owner&institution=Example+Bank&tax_year=2025"
      ],
      ["a statement", STATEMENT, { snapshot_id: 3 }, "GET /api/v1/tax/statement_snapshots/3"],
      [
        "a new statement",
        STATEMENT_CREATE,
        statement,
        "POST /api/v1/tax/statement_snapshots",
        { statement_snapshot: statement }
      ],
      [
        "a corrected statement",
        STATEMENT_UPDATE,
        { snapshot_id: 3, note: "re-issued", ...FIGURES },
        "PATCH /api/v1/tax/statement_snapshots/3",
        { statement_snapshot: { note: "re-issued", ...FIGURES } }
      ],
      ["a statement removed", STATEMENT_DELETE, { snapshot_id: 3 }, "DELETE /api/v1/tax/statement_snapshots/3"],
      [
        "a holder's trim budget",
        TRIM_BUDGET,
        { holder: "Owner", tax_year: 2025 },
        "GET /api/v1/tax/trim_budget?holder=Owner&tax_year=2025&basis=short"
      ]
    ];

    await assertSent(rows);
  });

  // Acceptance criteria:
  // - A statement without whose, which year's or which day's it is, and a
  //   trim budget of no year are refused before any request.
  // - A statement's source is the system's to state, so neither write takes
  //   one.
  it("refuse a statement that is nobody's and one that names its source, before any request", async () => {
    const without = (field: keyof typeof IDENTITY) => ({ ...IDENTITY, [field]: undefined });

    await assertRefused([
      ["a statement of no bank", STATEMENT_CREATE, without("institution"), /"institution"/],
      ["a statement of no holder", STATEMENT_CREATE, without("holder"), /"holder"/],
      ["a statement of no year", STATEMENT_CREATE, without("tax_year"), /"tax_year"/],
      ["a statement of no day", STATEMENT_CREATE, without("as_of"), /"as_of"/],
      ["a trim budget of no year", TRIM_BUDGET, { holder: "Owner" }, /"tax_year"/],
      ["a statement with its source", STATEMENT_CREATE, { ...IDENTITY, source: "manual" }, /"source"/],
      ["a corrected source", STATEMENT_UPDATE, { snapshot_id: 3, source: "manual" }, /"source"/]
    ]);
  });

  // User story (#831's lesson: agents read descriptions, not pages; ADR-0031;
  // #667):
  // As the operator's agent about to size a trim,
  // I want the tools to say that the pots are recorded and why they cannot be
  // derived, and when a statement is stale,
  // so that I neither compute a pot from the holdings nor act on a figure a
  // later dividend has used up.
  //
  // Acceptance criteria:
  // - The statements' and the budget's reads say what the trim budget adds
  //   up: both loss pots and the allowance that is left; the budget's, where
  //   its reason stands and that no tax adviser confirmed it (ADR-0031,
  //   amendment of 2026-12-24).
  // - The statements' and the budget's reads name the staleness object and
  //   its activity condition; the budget, that it is an input and no
  //   instruction.
  // - The profile writes say that a taxpayer liable for church tax needs the
  //   rate.
  it("say that the pots are recorded, when they are stale and what a profile needs", () => {
    assertSays({
      [STATEMENTS]: {
        "that the pots are not derived": /RECORDED, NOT DERIVED/,
        "why a derived one is wrong": /FIFO gives a gross gain, not a tax pot/,
        "what the trim budget adds up": /allowance_remaining, tax_free_trim_budget \(that plus both loss pots\)/,
        "when a statement is stale": [/a staleness object/, /activity_since_count, tax-relevant bookings/]
      },
      [TRIM_BUDGET]: {
        "what it adds up": /both its loss pots plus its remaining allowance/,
        "how sure that is": /computation_basis: why the general pot counts, a reading no tax adviser confirmed/,
        "what to read first": /Always read the as_of and the coverage before acting on it/,
        "when it is stale": [/staleness object sets warning=true/, /activity_since_count tax-relevant bookings/],
        "what it is": /DECISION INPUT, never an instruction/
      },
      [PROFILE_CREATE]: { "what a liable profile needs": /must be above 0 on a liable profile and 0 otherwise/ },
      [`${PROFILE_CREATE} > church_tax_rate`]: { "when it is required": /required when liable/ },
      [PROFILE_UPDATE]: { "what a liable profile needs": /A liable profile needs church_tax_rate above 0/ }
    });
  });
});
