import { describe, it } from "node:test";

import { assertRefused, assertSays, assertSent, type RefusedRow, type Says, type SentRow } from "./support/calls.js";

// The catalog: a security's reads, writes, identity and merge, its quotes and
// the exchange rates, each tool calling the public JSON API only (ADR-0002).
// What the delta and the capped reads, the merges and the deletes say in the
// same words stands in descriptions.test.ts, the crash, cycle and logo tools
// in their own files, what holds for every tool in published.test.ts,
// profiles.test.ts and closed-arguments.test.ts.
const LIST = "portfolixir.securities.list";
const GET = "portfolixir.securities.get";
const CREATE = "portfolixir.securities.create";
const UPDATE = "portfolixir.securities.update";
const DELETE = "portfolixir.securities.delete";
const ISIN_CHANGE = "portfolixir.securities.isin_change";
const MERGE = "portfolixir.securities.merge";
const MERGE_PREVIEW = "portfolixir.securities.merge_preview";
const METRICS = "portfolixir.securities.metrics";
const DOSSIER = "portfolixir.securities.dossier";

const QUOTES_SYNC = "portfolixir.quotes.sync";
const QUOTES_LIST = "portfolixir.quotes.list";
const QUOTES_UPSERT = "portfolixir.quotes.upsert";
const QUOTES_RELEASE = "portfolixir.quotes.release";
const QUOTES_MANUAL = "portfolixir.quotes.manual";
const RATES_LIST = "portfolixir.exchange_rates.list";
const RATES_SYNC = "portfolixir.exchange_rates.sync";

// A bond's master data (ADR-0052): what a statement states of it.
const BOND = {
  coupon_rate: "2.5",
  coupon_frequency: "annual",
  maturity_date: "2031-06-15",
  issue_date: "2021-06-15",
  face_value: "1000",
  face_value_currency_code: "EUR"
};

describe("the security tools", () => {
  // User story (FR-37, FR-38, #705, #732, #1103; ADR-0046):
  // As the agent maintaining the catalog,
  // I want the list to take every filter the API takes, and the data-quality
  // sets the dashboard counts by name,
  // so that I work the sets, find what I retired and read the fields I need
  // without the whole catalog.
  //
  // Acceptance criteria:
  // - Each filter reaches the API as it was given; none is applied here.
  // - fields takes the fields of the full projection, the thesis state and a
  //   bond's data among them.
  it("read the catalog through its filters", async () => {
    const fields = ["id", "exchange_code", "note", "attributes", "updated_at", "thesis_state", ...Object.keys(BOND), "bond"];
    const sets = [
      "stale_quote",
      "missing_quote",
      "missing_logo",
      "missing_fx",
      "two_scales",
      "implausible_quote",
      "currency_mismatch",
      "asset_class_outside_set"
    ];

    const rows: SentRow[] = [
      ["the catalog", LIST, {}, "GET /api/v1/securities?limit=200"],
      [
        "a sorted search",
        LIST,
        { query: "syn", sort: "name", direction: "asc" },
        "GET /api/v1/securities?query=syn&sort=name&direction=asc&limit=200"
      ],
      ["a page", LIST, { query: "etf", limit: 50, offset: 100 }, "GET /api/v1/securities?query=etf&limit=50&offset=100"],
      ...["held", "not_held", "all"].map(
        (holding_status): SentRow => [
          `the securities that are ${holding_status}`,
          LIST,
          { holding_status },
          `GET /api/v1/securities?holding_status=${holding_status}&limit=200`
        ]
      ),
      ...sets.map(
        (data_quality): SentRow => [
          `the ${data_quality} set`,
          LIST,
          { data_quality },
          `GET /api/v1/securities?data_quality=${data_quality}&limit=200`
        ]
      ),
      ["the benchmarks", LIST, { is_benchmark: true }, "GET /api/v1/securities?is_benchmark=true&limit=200"],
      ["the retired", LIST, { is_retired: true }, "GET /api/v1/securities?is_retired=true&limit=200"],
      [
        "neither benchmarks nor retired",
        LIST,
        { is_benchmark: false, is_retired: false },
        "GET /api/v1/securities?is_benchmark=false&is_retired=false&limit=200"
      ],
      ["the full projection", LIST, { projection: "full" }, "GET /api/v1/securities?projection=full&limit=200"],
      ["chosen fields", LIST, { fields }, `GET /api/v1/securities?fields=${fields.join("%2C")}&limit=200`],
      [
        "what changed since",
        LIST,
        { since: "2026-06-01T00:00:00Z" },
        "GET /api/v1/securities?limit=200&since=2026-06-01T00%3A00%3A00Z"
      ]
    ];

    await assertSent(rows);
  });

  // User story (ADR-0002; #330 with ADR-0052, ADR-0028 §2, ADR-0029 §3,
  // ADR-0046, ADR-0050 §7; FR-39, FR-49):
  // As the agent keeping a security through the companion,
  // I want each read, each change and each step of a merge to reach its one
  // route with what I gave it,
  // so that what I set is what the operator sees and a merge does what the
  // operator approved.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request; a choice left out of a merge is
  //   not sent as an answer.
  // - An update takes null to clear a bond's field.
  it("send each security's read and write to its route", async () => {
    const security = { name: "Musterland Anleihe 2031", currency_code: "EUR", asset_class: "government_bond", ...BOND };
    const benchmark = { name: "World Index ETF", currency_code: "EUR", is_benchmark: true };
    const change = { new_isin: "DE0007654321", changed_on: "2026-07-01", note: "merger rename" };
    const approved = { target_id: 9, plan_digest: "sha256:ghi" };
    const choices = { collapse_key_equal: true, identity_choice: "adopt_source_isin", isin_changed_on: "2025-05-01" };

    const updates: Array<[what: string, security: Record<string, unknown>]> = [
      ["a security's note", { note: "x" }],
      ["a bond's data", BOND],
      ["a bond's data cleared", { coupon_rate: null, issue_date: null }],
      ["quotes kept as traded", { treat_quotes_as_raw: true }],
      ["a security no longer a benchmark", { is_benchmark: false }],
      ["a security retired", { is_retired: true }],
      ["a security restored", { is_retired: false }]
    ];

    const rows: SentRow[] = [
      ["a security", GET, { id: 7 }, "GET /api/v1/securities/7?basis=short"],
      ["a new bond", CREATE, { security }, "POST /api/v1/securities", { security }],
      ["a new benchmark", CREATE, { security: benchmark }, "POST /api/v1/securities", { security: benchmark }],
      ...updates.map(
        ([what, given]): SentRow => [
          what,
          UPDATE,
          { id: 9, security: given },
          "PATCH /api/v1/securities/9",
          { security: given }
        ]
      ),
      ["a security removed", DELETE, { id: 3 }, "DELETE /api/v1/securities/3"],
      [
        "an ISIN changed on a day",
        ISIN_CHANGE,
        { security_id: 7, ...change },
        "POST /api/v1/securities/7/isin-change",
        { isin_change: change }
      ],
      [
        "an ISIN changed today",
        ISIN_CHANGE,
        { security_id: 7, new_isin: "DE0007654321" },
        "POST /api/v1/securities/7/isin-change",
        { isin_change: { new_isin: "DE0007654321" } }
      ],
      [
        "a former ISIN removed",
        "portfolixir.securities.delete_isin_alias",
        { security_id: 7, alias_id: 3 },
        "DELETE /api/v1/securities/7/identifier_aliases/3"
      ],
      ["a merge's preview", MERGE_PREVIEW, { id: 7, target_id: 9 }, "GET /api/v1/securities/7/merge_preview?target_id=9"],
      ["a merge", MERGE, { id: 7, ...approved }, "POST /api/v1/securities/7/merge", approved],
      [
        "a merge with its choices",
        MERGE,
        { id: 7, ...approved, ...choices },
        "POST /api/v1/securities/7/merge",
        { ...approved, ...choices }
      ],
      [
        "a provider's securities",
        "portfolixir.securities.search_online",
        { query: "synthetic coin", type: "crypto" },
        "GET /api/v1/securities/search?query=synthetic+coin&type=crypto"
      ],
      ["the metrics today", METRICS, { security_id: 7 }, "GET /api/v1/securities/7/metrics?basis=short"],
      [
        "the metrics on a day",
        METRICS,
        { security_id: 7, as_of: "2026-09-19" },
        "GET /api/v1/securities/7/metrics?as_of=2026-09-19&basis=short"
      ],
      ["the dossier", DOSSIER, { id: 7 }, "GET /api/v1/securities/7/dossier?basis=short"]
    ];

    await assertSent(rows);
  });

  // Acceptance criteria:
  // - A change without its ISIN, a merge without the digest of the preview the
  //   operator approved, a choice that is none of the preview's and a bond's
  //   figure that is no string are refused before any request.
  it("refuse a call that leaves out what the operator decides, before any request", async () => {
    const merge = { id: 7, target_id: 9, plan_digest: "sha256:ghi" };

    const rows: RefusedRow[] = [
      ["a change to no ISIN", ISIN_CHANGE, { security_id: 7 }, /"new_isin"/],
      ["a merge without its preview's digest", MERGE, { id: 7, target_id: 9 }, /"plan_digest"/],
      ["a merge that keeps both ISINs", MERGE, { ...merge, identity_choice: "keep_both" }, /"identity_choice"/],
      ["a merge's answer in words", MERGE, { ...merge, collapse_key_equal: "yes" }, /"collapse_key_equal"/],
      ["a monthly coupon", UPDATE, { id: 7, security: { coupon_frequency: "monthly" } }, /"coupon_frequency"/],
      ["a coupon that is a number", UPDATE, { id: 7, security: { coupon_rate: 2.5 } }, /"coupon_rate"/]
    ];

    await assertRefused(rows);
  });

  // User story (#831's lesson: agents read descriptions, not pages; #705,
  // #933, #1068, #1101, #1414, #1415, #1494; ADR-0050 §7 to §12, ADR-0052):
  // As the agent about to read, change or merge a security,
  // I want each tool to say what its answer holds and what the API refuses,
  // so that I take no set for another, read a 422 as a rule and show the
  // operator what a merge carries before anything moves.
  //
  // Acceptance criteria:
  // - The list says what each data-quality set holds and which securities it
  //   leaves out; the record, what its bond reading and its thesis state are.
  // - The writes say which identifiers the catalog refuses and when the
  //   currency freezes; the delete, what removes a referenced security from
  //   sight and what goes with an unreferenced one.
  // - The preview says what a merge restates, and the merge what each choice
  //   does and which identities resolve afterwards.
  const catalog: Says = {
    [LIST]: {
      "when a quote is stale": /stale_quote \(no quote newer than 7 days, INCLUDING never-priced\)/,
      "which logos are missing": /missing_logo \(none and unlocked, or file gone\)/,
      "whom these three leave out": /none of these three holds a benchmark or a retired security/,
      "when a security is on two scales": /two_scales \(/,
      "which quotes are implausible": /implausible_quote \(held or not: see findings' held;/,
      "what a currency mismatch is": /currency_mismatch \(the provider's stated currency differs/,
      "whom these two leave out": /both no benchmark, retired if held/,
      "what these two add": /findings and computation_basis/,
      "what an asset class outside the set adds":
        /asset_class_outside_set \(stored asset_class not a class\) adds note, remedy/,
      "that fields wins over projection": /supersedes projection/,
      "what is_retired lists": /is_retired=true lists only the retired securities, false leaves them out/
    },
    [GET]: {
      "the thesis derived from the log": /thesis_state/,
      "where a merged security went": /merged_into/,
      "which securities have a bond reading": [/bond, for/, /maturity or coupon/],
      "what a bond's nominal is": /nominal_held \(quantity × 100, a unit being a hundredth of the face amount\)/,
      "a bond's figures and their basis": [
        /remaining_term/,
        /current_yield/,
        /yield_to_maturity/,
        /computation_basis/
      ],
      "which way two scales differ": /two_scales, .* direction forward .* or reverse/
    },
    [CREATE]: { "the text rule of attributes": /Every key of attributes, at any depth/ },
    [UPDATE]: {
      "the text rule of attributes": /Every key of attributes, at any depth/,
      "when the currency freezes": /currency_code freezes once the security has a transaction or a quote/,
      "what stops its quote sync": /feed MANUAL or NONE stops its quote sync/,
      "which identifiers it refuses, and how":
        /422 naming the field: an isin whose check digit agrees, a WKN of six letters or digits, a ticker_symbol of printable ASCII/,
      "what a name loses": /format characters/
    },
    [`${UPDATE} > security > currency_code`]: {
      "when it freezes": /Frozen once the security has a transaction or a quote/
    },
    [`${UPDATE} > security > is_retired`]: {
      "the checks a retired security leaves": [/stale_quote/, /missing_quote/, /missing_logo/, /scheduled quote sync/],
      "the way back": /false restores/,
      "what it does to the performance": [/TTWROR/, /#610/]
    },
    [DELETE]: {
      "which rule keeps it": /policy_rules/,
      "what to do when no merge carries what refers to it": /retire.*portfolixir\.securities\.update with is_retired true/,
      "what goes with it": /category assignments, position targets, position bucket overrides/,
      "that nothing goes unnamed": /no cascade/
    },
    [ISIN_CHANGE]: { "which ISIN it refuses": /check digit/ },
    [MERGE]: {
      "when it needs a choice of ISIN": /identity_choice is required when both securities carry an ISIN/,
      "whose choice it is": /never preselected/,
      "what each choice does": [/keep_target_isin keeps the target's ISIN/, /adopt_source_isin gives the target the source's/],
      "whose quote stays": /target's quote wins/,
      "what moves": /category assignments, position targets/,
      "which identities resolve": [
        /every identity the merge checks resolves to the target/,
        /securities merged into either before/
      ],
      "that it leaves none unresolved": /identity_unresolvable/
    },
    [MERGE_PREVIEW]: {
      "the outcome of each choice": /after_by_identity_choice/,
      "the quotes typed by hand that collide": /manual_collisions/,
      "the provider's currency a target without one takes":
        /provider_currency if it differs, carried to a target with none/,
      "how the pooled lots restate the gains": [/fifo_realized/, /close year/, /open_lots/, /fifo_basis/],
      "the trades without a gain": /unavailable_trades/,
      "what an unchanged total leaves open": /no realized amount and no open cost moves; which lot a sale closes/,
      "the external flows that move": [/flow_changes/, /boundary_removed/, /flow_basis/],
      "whose average its result is": /moving-average/
    }
  };

  for (const tool of [CREATE, UPDATE]) {
    catalog[`${tool} > security > coupon_rate`] = { "its scale": /percent of face/ };
    catalog[`${tool} > security > face_value_currency_code`] = { "which codes it takes": [/ISO 4217/, /currency_code/] };
  }

  it("say what a security's answer holds and what a change or a merge does", () => {
    assertSays(catalog);
  });

  // User story (FR-39 with ADR-0047 §6 and §7, #838; FR-49):
  // As the agent preparing a decision about one position,
  // I want the metrics to say where each one's minimum stands and that they
  // carry no verdict, and the dossier which read each of its parts mirrors,
  // so that I take a gap for a gap, look for what is left out where it is,
  // and never conclude "no target" from the one plan the dossier reads.
  it("say what a metric's gap is and which read each part of the dossier mirrors", () => {
    assertSays({
      [METRICS]: {
        "whose currency it is in": /own currency/,
        "what a metric below its minimum answers": [/insufficient_data/, /NOT a reason to retry/],
        "where the minimum stands": [/required, the minimum it needs/, /window null/],
        "that it carries no verdict": /no signal, recommendation, rating, score or action/
      },
      [DOSSIER]: {
        "the read of each part": [
          /\bsecurity: portfolixir\.securities\.get/,
          /\bholdings: .*portfolixir\.holdings\.list.*portfolixir\.holdings\.by_security/,
          /\bmetrics: portfolixir\.securities\.metrics/,
          /\bresearch: .*portfolixir\.notes\.list/,
          /\bevents: .*portfolixir\.events\.list/,
          /\bcategories: .*portfolixir\.classifications\.list/
        ],
        "what a row of its holdings is":
          /holdings: rows, one per depot \(securities account\) holding it, across portfolios/,
        "which plan its targets are from": /targets: [^.]*each portfolio's active plan of the unscoped view/,
        "where a view's plan is": /a view's plan: portfolixir\.targets\.list_positions view=/,
        "where the drift is": /targets\.drift names the drift read/,
        "what is left out": /quotes, trades, lots and transactions/,
        "where a merged security went": /errors\.merged_into/,
        "its basis": /computation_basis/
      }
    });
  });
});

describe("the quote and exchange-rate tools", () => {
  // User story (ADR-0002; #737, #771; decision T-9 on manual quotes):
  // As the agent keeping prices and rates current,
  // I want each sync, read and write of them to reach its one route,
  // so that a close I type is stored as mine, a release hands back the range
  // the operator means and a backfill runs only when I ask for one.
  //
  // Acceptance criteria:
  // - A quote names its source as manual or not at all.
  // - A sync of the rates sends its scope only when it was given one.
  it("send each quote's and each rate's call to its route", async () => {
    const quotes = [
      { date: "2026-02-02", close: "101.25" },
      { date: "2026-02-03", close: "101.50", source: "manual" }
    ];
    const range = { from: "2026-02-01", to: "2026-02-28" };

    const rows: SentRow[] = [
      ["a security's sync", QUOTES_SYNC, { security_id: 42 }, "POST /api/v1/securities/42/sync_quotes", {}],
      [
        "a security's newest quotes of a range",
        QUOTES_LIST,
        { security_id: 3, ...range, limit: 7 },
        "GET /api/v1/securities/3/quotes?from=2026-02-01&to=2026-02-28&limit=7"
      ],
      ["quotes by hand", QUOTES_UPSERT, { security_id: 7, quotes }, "PUT /api/v1/securities/7/quotes", { quotes }],
      [
        "a range released",
        QUOTES_RELEASE,
        { security_id: 42, ...range },
        "POST /api/v1/securities/42/quotes/release",
        range
      ],
      ["the manual quotes", QUOTES_MANUAL, { security_id: 42 }, "GET /api/v1/securities/42/quotes/manual"],
      [
        "the manual quotes of a range",
        QUOTES_MANUAL,
        { security_id: 42, ...range, limit: 5 },
        "GET /api/v1/securities/42/quotes/manual?from=2026-02-01&to=2026-02-28&limit=5"
      ],
      ["the newest rates", RATES_LIST, { limit: 5 }, "GET /api/v1/exchange_rates?limit=5"],
      ["the rates' daily sync", RATES_SYNC, {}, "POST /api/v1/exchange_rates/sync", {}],
      ["today's rates", RATES_SYNC, { scope: "latest" }, "POST /api/v1/exchange_rates/sync", { scope: "latest" }],
      ["the backfill", RATES_SYNC, { scope: "history" }, "POST /api/v1/exchange_rates/sync", { scope: "history" }]
    ];

    await assertSent(rows);
  });

  // Acceptance criteria (#508, decision T-9):
  // - A quote that names a provider as its source, or no day or no close, a
  //   release of an open range and a scope the feed has not are refused before
  //   any request.
  it("refuse a quote that is not the agent's own and a range left open, before any request", async () => {
    const quote = { date: "2026-06-19", close: "100.00" };
    const upsert = (row: Record<string, unknown>) => ({ security_id: 1, quotes: [row] });

    const rows: RefusedRow[] = [
      ...["e2e", "auto", "coingecko", "portfolio_performance"].map(
        (source): RefusedRow => [`a quote of ${source}`, QUOTES_UPSERT, upsert({ ...quote, source }), /"source"/]
      ),
      ["a quote of no day", QUOTES_UPSERT, upsert({ close: "100.00" }), /"date"/],
      ["a quote without its close", QUOTES_UPSERT, upsert({ date: "2026-06-19" }), /"close"/],
      ["a release without its end", QUOTES_RELEASE, { security_id: 42, from: "2026-02-01" }, /"to"/],
      ["a release without its start", QUOTES_RELEASE, { security_id: 42, to: "2026-02-28" }, /"from"/],
      ["a scope of its own", RATES_SYNC, { scope: "everything" }, /"scope"/]
    ];

    await assertRefused(rows);
  });

  // User story (ADR-0028 §2, #590; #1196, #1311, #1410, #1411; ADR-0015,
  // amendment of 2026-10-09, point 6):
  // As the agent asked why a price or a rate is what it is,
  // I want the sync to say when it stores nothing, the manual quotes how they
  // are pinned and released, and the backfill what it derives,
  // so that I release the range the operator means and know whether an
  // import's trades now carry their settlement legs.
  it("say what stops a sync, what pins a quote and what a backfill derives", () => {
    assertSays({
      [QUOTES_SYNC]: {
        "what stops every sync": /manual_feed \(feed MANUAL or NONE: every sync stops\)/,
        "when a retired security syncs": /retired security syncs here; the scheduled and full runs skip it/,
        "when it stores nothing":
          /currency_mismatch or invalid_currency \(another or no currency code stated: nothing stored\)/
      },
      [QUOTES_LIST]: { "the adjusted close and a row's basis": [/adjusted_close/, /provider_mirror/] },
      [QUOTES_UPSERT]: { "whose quotes they become": /stored as manual/, "what it replaced": /replaced/ },
      [QUOTES_RELEASE]: {
        "what the journal keeps": /journaled under your token/,
        "what a released date holds next":
          /The next quote sync .* stores the provider's close for a released date where sync_adapter is true/,
        "what to read first": /portfolixir\.quotes\.manual/,
        "where the operator does it": /Quotes tab/
      },
      [QUOTES_MANUAL]: {
        "the runs of manual quotes": /stretch/,
        "whether a sync refills a day": /sync_adapter/,
        "what a range's release removes": /range \{from, to, count\}/,
        "what releases them": /portfolixir\.quotes\.release/
      },
      [RATES_SYNC]: {
        "what history is": /BACKFILL/,
        "what a day without a rate stays": /stays excluded/,
        "the settlement legs it derives, and each reason it skipped one":
          /settlement_legs: .*derived, skipped_no_rate, skipped_changed, skipped_zero_amount/,
        "that the daily sync derives none": /latest derives none/
      }
    });
  });
});
