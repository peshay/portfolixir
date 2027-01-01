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
      "that an amount has no sign": /positive magnitudes/i,
      "which kinds credit": /deposit\/dividend\/interest\/tax_refund credit/,
      "what a negative tax is booked as": /never send negative values:.*?tax_refund/,
      "whose coupon an interest is": /An interest booking may name the security whose coupon it is/,
      "what a buy's and a sell's settlement agree with": [
        /settlement_amount \+ fees \+ taxes/,
        /settlement_amount - fees - taxes/
      ],
      "what the cash is without gross_amount":
        /books quantity × price plus fees and taxes \(less on a sell\) as the account's cash/,
      "what the trade is in the security's currency": /security_amount \(quantity × price\)/,
      "which currency it takes": /currency_code: the security's or the account's, else 422/,
      "which rate it takes": /derived from the two amounts when omitted, 422 where they contradict it/
    },
    [UPDATE]: {
      "which changes check the settlement again": [
        /currency_code, security_id, cash_account_id/,
        /re-checks the settlement and the trade's currency/
      ],
      "which changes do not": /notes or date don't/,
      "when it asks for new amounts":
        /A patch onto an account or a security in another currency restates the amounts in it \(else 422\)/,
      "when a figure's change states the cash": [
        /The amounts a row stores are restated with its figures, else 422: a trade's gross_amount with quantity, price, fees, taxes or buy\/sell/,
        /equal to quantity × price ± fees\/taxes \(at settlement_fx_rate without both amounts\) within rounding \(a new price has none\)/
      ],
      "when it states the settlement too": [
        /settlement_amount and security_amount with these or gross_amount\. A delivery's: with quantity, price or currency_code/,
        /Priced in the security's currency: all three with quantity, price, currency_code or security_amount, gross_amount alone with fees, taxes or buy\/sell/
      ],
      "which rate it takes": /A settlement_fx_rate that contradicts both amounts: 422/,
      "how a wrong split is corrected": /portfolixir\.splits\.delete/,
      "what a lost race answers": /409, errors\.detail alone, nothing saved; re-read, retry/
    },
    [LIST]: {
      "what a running balance is folded over": /whole history/,
      "a row that does not move it": /null on a row not moving it/
    },
    [CASH_MISMATCH]: {
      "which amounts it compares": [
        /gross_amount misses quantity × price ± fees\/taxes \(or at its settlement_fx_rate\)/,
        /or security_amount quantity × price/
      ],
      "how a row is corrected": /Fix: transactions\.update/
    }
  };

  it("say what a booking's amounts mean and what the ledger checks", () => {
    assertSays(writes);

    for (const write of [CREATE, UPDATE]) {
      assertSays({
        [write]: {
          "that a dividend is net": /gross_amount is the NET cash credited/,
          "what an unpriced delivery costs": /unpriced inbound delivery enters the cost basis at zero/
        }
      });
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
    const bound = { "how large a security's splits get": /10\^12/ };

    assertSays({
      [SPLIT_PREVIEW]: {
        ...bound,
        "when the history is already split": [/effective_date_before_history/, /may already be post-split/],
        "whether the quotes agree with their basis": [/quote_basis_check/, /treat_quotes_as_raw/],
        "which rows a booking creates": [/bookable flag/, /no_position_at_effective_date/]
      },
      [SPLIT_CREATE]: {
        ...bound,
        "that one call books every portfolio": /all portfolios holding a position/,
        "that a day has one": /second same-day split for the same security is rejected/,
        "what to read first": /Check portfolixir\.splits\.preview first/
      },
      [SPLIT_DELETE]: {
        "that every portfolio's row goes": /every portfolio's row of the event goes in one step/,
        "what can be booked then": /portfolixir\.splits\.create/,
        "what the other delete removes": /portfolixir\.transactions\.delete removes one row/,
        "what it answers": /the removed rows/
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
        "that it stores nothing": /read-only/,
        "how a difference is resolved": /booking the missing transaction of the correct kind/,
        "where a refunded tax goes": /tax_refund/,
        "what distorts the cost": /balance snapshots \(set_balance\) and unpriced deliveries are last resorts that distort cost basis/,
        "what a weak match needs": /confirm the security/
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
  // - The flows say what sets them apart from the invested capital, the costs
  //   what they add up.
  // - What a sale missed names its spans, its statuses and their reasons, and
  //   the rule its switch's buys are found by.
  const says: Says = {
    [GAINS]: {
      "when a sale converts": /EUR hub rate of ITS OWN close date/,
      "the other way it reaches the base": [/cash its bookings moved/, /realized_base_source/],
      "each reason it leaves a sale out":
        /excluded \(by_reason: no_rate, missing_settlement_leg, third_currency, other_account_currency, zero_amount\)/,
      "the sells no buy was matched to": [
        /unmatched_sells/,
        /security, date and quantity/,
        /inbound delivery opens no lot/,
        /in no figure/
      ]
    },
    [TRADES]: {
      "which currency a trade is in": /in its sell's currency_code, each lot entering through its own settlement legs/,
      "why one has no result":
        /unavailable_reason is missing_settlement_leg, third_currency \(a sell's proceeds null too\), other_account_currency or zero_amount/,
      "which lots have no leg": /lots_missing_leg names each lot with its reason/,
      "which rows it keeps": /limit keeps the newest rows of each, echoed with truncated and totals/
    },
    [FLOWS]: {
      "from when a booking counts": /booking date up to today/,
      "what it is not": /invested_capital/,
      "when a flow converts": /EUR hub/,
      "that one without a rate is left out": /excluded/
    },
    [COSTS]: {
      "from when a booking counts": /booking date up to today/,
      "what it adds up": [/LEGS/, /gross amounts are never summed/],
      "why it adds no gross": /a buy's gross includes its legs while a sell's is net of them/,
      "when a cost converts": /EUR hub/,
      "that one without a rate is left out": /excluded/,
      "its totals and their basis": [/total per month and per year/, /computation_basis\.totals/]
    },
    [HINDSIGHT]: {
      "what a row is": /one row per sale booking/,
      "its spans": /1m, 3m, 12m \(calendar months\) and latest/,
      "its statuses and their reasons":
        /pending \(ends after today\) or incomplete with reason no_start_close, no_end_close, no_fx_rate or no_benchmark_close/,
      "what a benchmark adds": [/rate:<decimal>/, /difference = security - benchmark/],
      "that it leaves dividends out": /dividend payer's miss is understated/,
      "that it judges nothing": /IT SCORES NOTHING AND GIVES NO VERDICT/,
      "how a switch's buys are found": [
        /include reinvestment/,
        /FOUND BY RULE/,
        /same cash account within 30 days/,
        /proceeds oldest first/
      ],
      "what of the proceeds they take": [/share_of_proceeds_matched/, /unallocated/, /no_match/],
      "its two sides": [/\bkept\b/, /\bswitched\b/],
      "what is in them and what is beside them": [
        /BEFORE TAX/,
        /fees_inside/,
        /taxes_apart/,
        /PRICE ONLY/,
        /income_apart, never added/
      ]
    },
    [`${HINDSIGHT} > benchmark`]: { "a rate's scale": /rate:0\.02 = 2 % p\.a\./ }
  };

  it("say which rate a figure uses, what it leaves out and why", () => {
    assertSays(says);

    for (const tool of [GAINS, TRADES]) {
      assertSays({
        [tool]: {
          "a trade's annualized return, and why one has none": [/annualized_return\b/, /annualized_return_reason/],
          "when there is none": [/under 365 days held/, /no rate up to 1000/],
          "which currency it is in": /trade currency/
        }
      });
    }
  });
});
