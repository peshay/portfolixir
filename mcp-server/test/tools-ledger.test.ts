import { describe, it } from "node:test";

import { assertRefused, assertSays, assertSent, type RefusedRow, type Says, type SentRow } from "./support/calls.js";

// The ledger and what is read from it: the bookings and the splits, the
// holdings, the matched trades, the cash flows and what a sale missed, each
// tool calling the public JSON API only (ADR-0002). What fees and taxes a
// figure carries, what a capped or a delta read answers and to which scale an
// amount is rounded stand in descriptions.test.ts, what holds for every tool
// in published.test.ts, profiles.test.ts and closed-arguments.test.ts.
const LIST = "portfolixir.transactions.list";
const CREATE = "portfolixir.transactions.create";
const UPDATE = "portfolixir.transactions.update";
const DELETE = "portfolixir.transactions.delete";
const CASH_MISMATCH = "portfolixir.transactions.cash_mismatch";

const SPLIT_PREVIEW = "portfolixir.splits.preview";
const SPLIT_CREATE = "portfolixir.splits.create";
const SPLIT_DELETE = "portfolixir.splits.delete";

const HOLDINGS = "portfolixir.holdings.list";
const BY_SECURITY = "portfolixir.holdings.by_security";
const RECONCILE = "portfolixir.holdings.reconcile";

const TRADES = "portfolixir.trades.list";
const GAINS = "portfolixir.cashflow.realized_gains";
const FLOWS = "portfolixir.cashflow.external_flows";
const COSTS = "portfolixir.cashflow.costs";
const ACTIVITY = "portfolixir.cashflow.trading_activity";
const HINDSIGHT = "portfolixir.sales.hindsight";

const SPLIT = { security_id: 9, date: "2026-02-02", ratio_numerator: 10, ratio_denominator: 5 };

describe("the transaction tools", () => {
  // A booking of each kind, with the fields its kind needs.
  const booking = { portfolio_id: 3, date: "2026-05-11", currency_code: "EUR" };
  const cash = { ...booking, cash_account_id: 4, gross_amount: "12.34" };
  const position = { ...booking, securities_account_id: 7, security_id: 9, quantity: "615" };
  const BOOKINGS: Record<string, Record<string, unknown>> = {
    buy: { ...position, price: "20.5", fees: "1", taxes: "0" },
    sell: { ...position, price: "21", fees: "1", taxes: "3.2" },
    dividend: { ...cash, security_id: 9, taxes: "2" },
    interest: { ...cash, security_id: 9 },
    deposit: cash,
    removal: cash,
    fee: cash,
    tax: cash,
    tax_refund: cash,
    cash_transfer: { ...cash, counter_cash_account_id: 5 },
    inbound_delivery: { ...position, price: "20.5" },
    // Its price is left out: the fold removes cost at the running average.
    outbound_delivery: position,
    security_transfer: { ...position, counter_securities_account_id: 8 }
  };

  // User story (ADR-0002; FR-31, FR-37, FR-38; ADR-0015, #388; #414, #1290,
  // #1371, #1490, #1509):
  // As the agent keeping the ledger through the companion,
  // I want every kind of booking, every correction and every read of what is
  // wrong with the stored ones to reach its one route,
  // so that I book what happened under its own kind and work the bookings the
  // API names without a console.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request: every kind is booked by the one
  //   create, its body as it was given.
  // - Each filter of the list reaches the API as it was given; none is
  //   applied here.
  it("send every kind of booking, each correction and each read to its route", async () => {
    const foreign = {
      ...BOOKINGS.buy,
      gross_amount: "2004.9",
      security_amount: "2050",
      settlement_amount: "2003.9",
      settlement_fx_rate: "0.9775"
    };
    const reads = ["rate_only", "cross_currency_transfer", "dated_ahead", "cash_mismatch"];

    const rows: SentRow[] = [
      ...Object.entries(BOOKINGS).map(([type, fields]): SentRow => {
        const transaction = { type, ...fields };
        return [`a booking of kind ${type}`, CREATE, { transaction }, "POST /api/v1/transactions", { transaction }];
      }),
      [
        "a trade settled in another currency",
        CREATE,
        { transaction: { type: "buy", ...foreign } },
        "POST /api/v1/transactions",
        { transaction: { type: "buy", ...foreign } }
      ],
      [
        "a corrected note",
        UPDATE,
        { id: 7, transaction: { notes: "corrected" } },
        "PATCH /api/v1/transactions/7",
        { transaction: { notes: "corrected" } }
      ],
      ["a booking removed", DELETE, { id: 7 }, "DELETE /api/v1/transactions/7"],
      ["the bookings", LIST, {}, "GET /api/v1/transactions?limit=200"],
      [
        "a depot's bookings of a quarter",
        LIST,
        { from: "2026-01-01", to: "2026-03-31", portfolio_id: 3, security_id: 9, securities_account_id: 7 },
        "GET /api/v1/transactions?from=2026-01-01&to=2026-03-31&portfolio_id=3&security_id=9&securities_account_id=7&limit=200"
      ],
      [
        "chosen fields of the newest",
        LIST,
        { fields: ["id", "type", "date", "gross_amount"], limit: 9 },
        "GET /api/v1/transactions?fields=id%2Ctype%2Cdate%2Cgross_amount&limit=9"
      ],
      [
        "what changed since a run",
        LIST,
        { since: "2026-06-01T00:00:00Z" },
        "GET /api/v1/transactions?since=2026-06-01T00%3A00%3A00Z&limit=200"
      ],
      [
        "an account's balance after each booking",
        LIST,
        { from: "2026-02-01", running_balance_for: 7 },
        "GET /api/v1/transactions?from=2026-02-01&running_balance_for=7&limit=200"
      ],
      ...reads.map(
        (read): SentRow => [
          `the bookings of ${read}`,
          `portfolixir.transactions.${read}`,
          {},
          `GET /api/v1/transactions/${read}`
        ]
      )
    ];

    await assertSent(rows);
  });

  // Acceptance criteria (FR-31, the cost-basis guard):
  // - An inbound delivery without its price, booked or made of another
  //   booking, is refused before any request: the API takes it, and it enters
  //   the cost basis at zero.
  // - A trade without its quantity or its price and a kind the ledger books
  //   by another tool are refused there too.
  it("refuse a booking that would distort the cost basis, before any request", async () => {
    const without = (type: string, field: string) => ({ transaction: { type, ...BOOKINGS[type], [field]: undefined } });

    const rows: RefusedRow[] = [
      ["a delivery without its price", CREATE, without("inbound_delivery", "price"), /"price"/],
      [
        "a booking made a delivery without a price",
        UPDATE,
        { id: 7, transaction: { type: "inbound_delivery", quantity: "50" } },
        /"price"/
      ],
      ...["buy", "sell"].flatMap((type) =>
        ["quantity", "price"].map(
          (field): RefusedRow => [`a ${type} without its ${field}`, CREATE, without(type, field), new RegExp(`"${field}"`)]
        )
      ),
      ["a split", CREATE, { transaction: { type: "split", ...position } }, /"type"/],
      ["a balance", CREATE, { transaction: { type: "balance_adjustment", ...cash } }, /"type"/]
    ];

    await assertRefused(rows);
  });

  // User story (#831's lesson: agents read descriptions, not pages; FR-32;
  // ADR-0015 with #395, #1198, #1310; ADR-0053, amendment of 2026-11-02 and
  // third one of 2026-12-24; #414, #686, #928, #1214, #1493, #1698 to #1700):
  // As the agent about to book or to correct,
  // I want the traps of a booking written where I read the tool,
  // so that I book correctly the first time instead of learning from a 422,
  // or from a figure that is wrong.
  //
  // Acceptance criteria:
  // - Both writes say that a dividend's gross_amount is the net cash and that
  //   an unpriced delivery costs nothing.
  // - The create says which way each kind moves the cash, where a refunded
  //   tax goes, and which figures of a trade in two currencies must agree.
  // - The update says which changes check that again, which state the cash
  //   alone and which the settlement with it, and what a lost race answers.
  // - Both say that a rate the two settlement amounts contradict is refused.
  // - The list says that a running balance is folded over the whole history,
  //   the cash-mismatch read which of a trade's two amounts it compares and at
  //   which rate.
  const writes: Says = {
    [CREATE]: {
      "what an unpriced delivery costs": /price, without which it would enter the cost basis at zero/,
      "that an amount has no sign": /Amounts are positive, the type gives the direction/,
      "what a negative tax is booked as": /a refunded tax is a tax_refund, never negative taxes/,
      "whose coupon an interest is": /interest may name the security whose coupon it is/,
      "what a buy's and a sell's settlement agree with": /settlement_amount plus fees and taxes on a buy, less them on a sell/,
      "what the cash is without gross_amount":
        /Left out, gross_amount is quantity × price plus fees and taxes, less them on a sell/,
      "what the trade is in the security's currency": /security_amount \(quantity × price\)/,
      "which currency it takes": /currency_code is the security's or the account's/,
      "which rate it takes": /derived when omitted/
    },
    [UPDATE]: {
      "what an inbound delivery needs": /an inbound delivery needs its price/,
      "when it asks for new amounts":
        /to an account or a security of another currency: send its amounts in that currency, nothing is converted/,
      "when a figure's change states the cash": /A trade's gross_amount goes with quantity, price, fees, taxes or buy\/sell and is quantity × price ± fees and taxes/,
      "when it states the settlement too": /all three with quantity, price, currency_code or security_amount, gross_amount alone with fees, taxes or buy\/sell/,
      "how a wrong split is corrected": /portfolixir\.splits\.delete/
    },
    [LIST]: {
      "what a running balance is folded over": /whole history/,
      "a row that does not move it": /null on a row that does not move it/
    },
    [CASH_MISMATCH]: {
      "which amounts it compares": [/gross_amount misses quantity × price ± fees and taxes \(or that at its settlement_fx_rate\)/, /or security_amount misses quantity × price/],
      "how a row is corrected": /Fix: portfolixir\.transactions\.update/
    }
  };

  it("say what a booking's amounts mean and what the ledger checks", () => {
    assertSays(writes);

    for (const write of [CREATE, UPDATE]) {
      assertSays({ [write]: { "that a dividend is net": /gross_amount is the NET cash/ } });
    }
  });
});

describe("the split tools", () => {
  // User story (ADR-0028 §1 and §5, #589, #912, #1292):
  // As the agent booking a corporate action without a screen,
  // I want to preview a split, book it, delete it whole and read the ones
  // that miss a portfolio,
  // so that a split is one fact in the ledger and never half booked.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request, the ratio as two integers up to
  //   the four bytes its columns hold.
  // - A ratio that is no positive integer, or larger, a split without one of
  //   its fields and a delete without the row's id are refused before any
  //   request.
  it("preview, book and delete a split whole, and refuse a ratio no column holds", async () => {
    const reverse = { ...SPLIT, ratio_numerator: 1, ratio_denominator: 2147483647 };
    const sent: SentRow[] = [
      ["a split's preview", SPLIT_PREVIEW, SPLIT, "POST /api/v1/splits/preview", SPLIT],
      ["a split", SPLIT_CREATE, SPLIT, "POST /api/v1/splits", SPLIT],
      ["the largest part's preview", SPLIT_PREVIEW, reverse, "POST /api/v1/splits/preview", reverse],
      ["the largest part", SPLIT_CREATE, reverse, "POST /api/v1/splits", reverse],
      ["a split removed", SPLIT_DELETE, { transaction_id: 7 }, "DELETE /api/v1/splits/7"],
      ["the splits missing a portfolio", "portfolixir.splits.incomplete", {}, "GET /api/v1/splits/incomplete"]
    ];
    const refused: RefusedRow[] = [
      ["a delete without the row", SPLIT_DELETE, {}, /"transaction_id"/],
      ["a delete of a row in words", SPLIT_DELETE, { transaction_id: "7" }, /"transaction_id"/],
      ["a delete of no row", SPLIT_DELETE, { transaction_id: 0 }, /"transaction_id"/]
    ];

    for (const tool of [SPLIT_PREVIEW, SPLIT_CREATE]) {
      for (const part of ["ratio_numerator", "ratio_denominator"]) {
        refused.push(
          ...[0, 1.5, 3000000000, "10"].map(
            (value): RefusedRow => [`${tool} with a ${part} of ${value}`, tool, { ...SPLIT, [part]: value }, new RegExp(`"${part}"`)]
          )
        );
      }
      refused.push(
        ...Object.keys(SPLIT).map(
          (field): RefusedRow => [`${tool} without its ${field}`, tool, { ...SPLIT, [field]: undefined }, new RegExp(`"${field}"`)]
        )
      );
    }

    await assertSent(sent);
    await assertRefused(refused);
  });

  // Acceptance criteria (ADR-0028 §1, §2, §5, #590, #1292):
  // - The preview says when the history may be split already, when the quotes
  //   contradict their basis and which rows a booking creates; both say how
  //   large the splits of one security may get together.
  // - The create says that one call books every portfolio and that a second
  //   split of the day is refused; the delete, that it removes them all.
  it("say when a split is already in the history, and that one call books every portfolio", () => {
    assertSays({
      [SPLIT_PREVIEW]: {
        "when the history is already split": [/effective_date_before_history/, /the position already looks split/],
        "whether the quotes agree with their basis": [/treat_quotes_as_raw/, /quote_basis_contradiction/],
        "which rows a booking creates": /bookable \(false: nothing held that day\)/
      },
      [SPLIT_CREATE]: {
        "that one call books every portfolio": /ONE call books it in every portfolio that held the security/,
        "that a day has one": /A security has one split a day/,
        "what to read first": /Check portfolixir\.splits\.preview first/
      },
      [SPLIT_DELETE]: {
        "that every portfolio's row goes": /every portfolio's row of the event goes in one step/,
        "what can be booked then": /portfolixir\.splits\.create/,
        "what the other delete removes": /portfolixir\.transactions\.delete removes one row/,
        "what it answers": /every portfolio's row of the event goes in one step/
      }
    });
  });
});

describe("the holdings tools", () => {
  // User story (ADR-0029 §6 with FR-35; FR-37, #406, #570):
  // As the agent checking the ledger's positions against a broker's list,
  // I want the holdings, the negative ones and the comparison from their one
  // route each,
  // so that a difference is found against the ledger and nothing is stored by
  // looking.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request; the list goes in the body with
  //   the scope it is compared in.
  // - An empty list, more than 10000 rows, a row without its identifier or
  //   its quantity and a quantity with a comma are refused before any
  //   request.
  it("read the positions, and compare a list of them, by their routes", async () => {
    const list = [
      { identifier: "DE0007100000", quantity: "12.5" },
      { identifier: "BTC", quantity: "-0.25", currency: "EUR", security_id: 4 }
    ];
    const row = list[0];
    const most = Array.from({ length: 10000 }, () => row);

    await assertSent([
      [
        "a security's holdings, in chosen fields",
        HOLDINGS,
        { portfolio_id: 3, security_id: 9, securities_account_id: 7, fields: ["security_id", "quantity"] },
        "GET /api/v1/portfolios/3/holdings?security_id=9&securities_account_id=7&fields=security_id%2Cquantity&basis=short"
      ],
      ["a portfolio's holdings", HOLDINGS, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/holdings?basis=short"],
      ["the holdings of every portfolio", BY_SECURITY, {}, "GET /api/v1/holdings/by_security"],
      ["the negative holdings", "portfolixir.holdings.negative", {}, "GET /api/v1/holdings/negative"],
      [
        "a list against a portfolio",
        RECONCILE,
        { rows: list, portfolio_id: 3 },
        "POST /api/v1/holdings/reconcile",
        { rows: list, portfolio_id: 3 }
      ],
      [
        "a list against a view",
        RECONCILE,
        { rows: list, view: 2 },
        "POST /api/v1/holdings/reconcile",
        { rows: list, view: 2 }
      ],
      ["the longest list", RECONCILE, { rows: most }, "POST /api/v1/holdings/reconcile", { rows: most }]
    ]);

    await assertRefused([
      ["an empty list", RECONCILE, { rows: [] }, /"rows"/],
      ["a list of 10001 rows", RECONCILE, { rows: [...most, row] }, /"rows"/],
      ["a row without its identifier", RECONCILE, { rows: [{ quantity: "12.5" }] }, /"identifier"/],
      ["a row without its quantity", RECONCILE, { rows: [{ identifier: "BTC" }] }, /"quantity"/],
      ["a quantity with a comma", RECONCILE, { rows: [{ ...row, quantity: "12,5" }] }, /"quantity"/]
    ]);
  });

  // Acceptance criteria (FR-35, #406, #686):
  // - A position without a value says why: no price at all, or a price
  //   without a rate.
  // - The comparison says to book what is missing, and what distorts the
  //   cost instead.
  it("say why a position has no value and how a difference is resolved", () => {
    assertSays({
      [BY_SECURITY]: { "why a position has no value": [/unvalued_reason/, /missing_fx/] },
      [RECONCILE]: {
        "that it stores nothing": /nothing is stored/,
        "how a difference is resolved": /booking what is missing/,
        "what distorts the cost": /a balance snapshot or an unpriced delivery distorts the cost basis/,
        "what a weak match needs": /Confirm a match by ticker or name first/
      }
    });
  });
});

describe("the trade and cash-flow tools", () => {
  // User story (ADR-0002; #724, #725, #726, #771, #776; FR-50 with ADR-0057
  // §4):
  // As the agent asked what was earned, paid in, paid and missed,
  // I want the matched trades, the three roll-ups and what a sale missed from
  // their one route each,
  // so that the figure I reason over is the one the operator reads.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request, with the filters it was given
  //   and no other but the 200 rows a list is asked for; the gains' own limit
  //   is the years of their matrix, trades_limit the trades beside it.
  // - What a sale missed takes one block to include, and no other word.
  it("send each roll-up's filters to its route", async () => {
    const everything = {
      portfolio_id: 3,
      security_id: 9,
      from: "2025-01-01",
      to: "2025-12-31",
      benchmark: "security:12",
      limit: 50,
      include: "reinvestment"
    };

    await assertSent([
      ["a security's trades", TRADES, { security_id: 42 }, "GET /api/v1/securities/42/trades?limit=200&basis=short"],
      [
        "a security's trades of a year",
        TRADES,
        { security_id: 42, from: "2026-01-01", to: "2026-12-31" },
        "GET /api/v1/securities/42/trades?from=2026-01-01&to=2026-12-31&limit=200&basis=short"
      ],
      ["the realized gains", GAINS, {}, "GET /api/v1/realized_gains?trades_limit=200&basis=short"],
      [
        "the realized gains of the newest year, with every trade",
        GAINS,
        { limit: 1, trades_limit: 10000 },
        "GET /api/v1/realized_gains?limit=1&trades_limit=10000&basis=short"
      ],
      ...[
        [FLOWS, "external_flows"],
        [COSTS, "costs"]
      ].flatMap(([tool, route]): SentRow[] => [
        [`the ${route}`, tool, {}, `GET /api/v1/${route}?basis=short`],
        [`the ${route} of the newest year`, tool, { limit: 1 }, `GET /api/v1/${route}?limit=1&basis=short`]
      ]),
      ["every month's buys and sells", ACTIVITY, {}, "GET /api/v1/trading_activity?basis=short"],
      [
        "a view's buys and sells this year",
        ACTIVITY,
        { view: 7, period: "ytd" },
        "GET /api/v1/views/7/trading_activity?period=ytd&basis=short"
      ],
      [
        "the buys and sells in a view's part of a portfolio",
        ACTIVITY,
        { portfolio_id: 3, view: 7, from: "2025-01-01", to: "2025-06-30" },
        "GET /api/v1/portfolios/3/trading_activity?from=2025-01-01&to=2025-06-30&view=7&basis=short"
      ],
      ["what the sales missed", HINDSIGHT, {}, "GET /api/v1/sales/hindsight?basis=short"],
      [
        "what a security's sales missed against a fund, and what the switch cost",
        HINDSIGHT,
        everything,
        "GET /api/v1/sales/hindsight?portfolio_id=3&security_id=9&from=2025-01-01&to=2025-12-31" +
          "&benchmark=security%3A12&limit=50&include=reinvestment&basis=short"
      ],
      [
        "what the sales missed against a rate",
        HINDSIGHT,
        { benchmark: "rate:0.02" },
        "GET /api/v1/sales/hindsight?benchmark=rate%3A0.02&basis=short"
      ]
    ]);

    await assertRefused([
      ["the buys and sells of two weeks", ACTIVITY, { period: "2w" }, /"period"/],
      ["no trades", TRADES, { security_id: 42, limit: 0 }, /"limit"/],
      ["another block", HINDSIGHT, { include: "reinvestmnt" }, /"include"/],
      ["no block", HINDSIGHT, { include: "" }, /"include"/]
    ]);
  });

  // User story (#831's lesson; #724, #725, #726, #984, #1198, #1199, #1210,
  // #1310; ADR-0015, amendment of 2026-10-09; FR-50, ADR-0057 §4, I18):
  // As the agent handing over a figure of what was earned, paid or missed,
  // I want each tool to say on which rate it converts, what it leaves out and
  // by which name, and that it judges no sale,
  // so that I never sum a trade that has no result, nor present a total as
  // covering what it excludes.
  //
  // Acceptance criteria:
  // - The gains say the two ways a sale reaches the base currency, every
  //   reason it is excluded for, and the sells no buy was matched to.
  // - The trades say in which currency one is and what a lot without its leg
  //   does to it; both say when a trade has no annualized return.
  // - The buys and sells say what stands beside their sums.
  // - The flows say what sets them apart from the invested capital, the costs
  //   what they add up.
  // - What a sale missed names its spans, its statuses and their reasons, and
  //   the rule its switch's buys are found by.
  const says: Says = {
    [ACTIVITY]: {
      "what it adds up": /quantity times price, each at its own day's rate/,
      "where the costs are": /fees and taxes stand apart, in neither sum/,
      "what it leaves out": /deliveries are only counted, splits and transfers left out/,
      "a trade without a rate": /in the counts and in no sum \(excluded_count\)/,
      "its three scopes": /portfolio_id: that portfolio in its base currency; view alone, or neither: every portfolio, in EUR/
    },
    [GAINS]: {
      "when a sale converts": /at its own day's rate/,
      "each reason it leaves a sale out":
        /in excluded with its reason/,
      "the sells no buy was matched to": [/unmatched_sells/, /in no figure/, /those no buy was found for, in no figure/]
    },
    [TRADES]: {
      "which currency a trade is in": /a lot has no amount in the sell's currency/,
      "why one has no result":
        /Cost and result are null with unavailable_reason/
    },
    [FLOWS]: {
      "from when a booking counts": /up to today/,
      "what it is not": /invested_capital/,
      "when a flow converts": /at each booking day's rate/,
      "that one without a rate is left out": /excluded/
    },
    [COSTS]: {
      "from when a booking counts": /up to today/,
      "what it adds up": [/the fees and taxes of every booking/, /Gross amounts are never summed/],
      "when a cost converts": /at each booking day's rate/,
      "that one without a rate is left out": /excluded/
    },
    [HINDSIGHT]: {
      "what a row is": /One row per sale/,
      "its spans": /1m, 3m and 12m after it and up to its latest close/,
      "its statuses and their reasons":
        /complete, pending \(ends after today\) or incomplete with its reason/,
      "what a benchmark adds": [/difference = security - benchmark/, /adds difference = security - benchmark/],
      "that it leaves dividends out": /dividend payer's miss is understated/,
      "how a switch's buys are found": [/same cash account within 30 days/, /include=reinvestment/, /found by rule, oldest first/],
      "its two sides": [/\bkept\b/, /\bswitched\b/],
      "what is in them and what is beside them": [/BEFORE TAX/, /fees_inside/, /taxes_apart/, /PRICE ONLY/, /income_apart is never added/]
    },
    [`${HINDSIGHT} > benchmark`]: { "a rate's scale": /rate:0\.02 \(2 % a year\)/ }
  };

  it("say which rate a figure uses, what it leaves out and why", () => {
    assertSays(says);

    for (const tool of [GAINS, TRADES]) {
      assertSays({
        [tool]: {
          "a trade's annualized return, and why one has none": [/annualized_return\b/, /annualized_return_reason/],
          "when there is none": [/under 365 days/, /no rate up to 1000/],
          "which currency it is in": /trade currency/
        }
      });
    }
  });
});
