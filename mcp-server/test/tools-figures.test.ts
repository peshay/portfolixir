import { describe, it } from "node:test";

import { assertRefused, assertSays, assertSent, type RefusedRow, type Says, type SentRow } from "./support/calls.js";

// The figures of a portfolio and of a view: the value, the return, the
// benchmark, the contribution, the value bands, the risk lens, the income and
// a category's result, each tool calling the public JSON API only (ADR-0002).
// The drift against a plan stands in tools-targets.test.ts. How two scopes of
// one figure name each other, whose fees and taxes a figure carries and which
// security may be the benchmark stand in descriptions.test.ts, what holds for
// every tool in published.test.ts, profiles.test.ts and
// closed-arguments.test.ts.
const VALUATION = "portfolixir.portfolios.valuation";
const VIEW_VALUATION = "portfolixir.views.valuation";
const PERFORMANCE = "portfolixir.portfolios.performance";
const VIEW_PERFORMANCE = "portfolixir.views.performance";
const BENCHMARK = "portfolixir.portfolios.benchmark";
const VIEW_BENCHMARK = "portfolixir.views.benchmark";
const CONTRIBUTION = "portfolixir.portfolios.contribution";
const VIEW_CONTRIBUTION = "portfolixir.views.contribution";
const BANDS = "portfolixir.portfolios.bands";
const VIEW_BANDS = "portfolixir.views.bands";
const RISK = "portfolixir.portfolios.risk";
const INCOME = "portfolixir.portfolios.income";
const CATEGORY_RESULTS = "portfolixir.portfolios.category_results";

// What several of these descriptions say in the same words. A portfolio's
// valuation and a view's bands leave the form of their figures to the twin
// that states it.
const FRESHNESS = { "how fresh it is": [/\bas_of\b/, /\bstale\b/] };
const COMPARISONS = {
  "its two comparisons": [/bought_once/, /savings_plan/, /end_value_delta/, /benchmark_mwr/],
  "that the synthetic portfolio pays nothing": /frictionless: true/
};

describe("the tools of a portfolio's and a view's figures", () => {
  // User story (ADR-0002; FR-37, #665 and #740; FR-41 with ADR-0051 §6 and
  // §11; ADR-0046, #572; FR-53, FR-56 and FR-57; ADR-0047; #563, #577, #901
  // with #1091, #1007, #1056):
  // As the agent asked how the operator's holdings did,
  // I want each figure read for one portfolio, for a view or for every
  // account, over the period I name,
  // so that the answer costs one read and is the API's own, never a sum I
  // made.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request: a view's id in the path, or no
  //   id for every account; a view beside a portfolio narrows it in the
  //   query.
  // - Every choice reaches the API as it was given, false too.
  it("send each figure's read to its scope's route", async () => {
    const rows: SentRow[] = [
      ["a portfolio's performance", PERFORMANCE, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/performance?basis=short"],
      [
        "a view's part of a portfolio's daily returns, this year",
        PERFORMANCE,
        { portfolio_id: 3, period: "ytd", series: true, view: 5 },
        "GET /api/v1/portfolios/3/performance?period=ytd&series=true&view=5&basis=short"
      ],
      [
        "a portfolio's performance of a year",
        PERFORMANCE,
        { portfolio_id: 3, year: 2025 },
        "GET /api/v1/portfolios/3/performance?year=2025&basis=short"
      ],
      [
        "a portfolio's performance between two days",
        PERFORMANCE,
        { portfolio_id: 3, from: "2025-01-01", to: "2025-06-30" },
        "GET /api/v1/portfolios/3/performance?from=2025-01-01&to=2025-06-30&basis=short"
      ],

      ["a view's performance", VIEW_PERFORMANCE, { id: 2 }, "GET /api/v1/views/2/performance?basis=short"],
      [
        "a view's daily returns",
        VIEW_PERFORMANCE,
        { id: 2, series: true },
        "GET /api/v1/views/2/performance?series=true&basis=short"
      ],
      [
        "a view's performance of a period the operator saved",
        VIEW_PERFORMANCE,
        { id: 2, period: "saved:7" },
        "GET /api/v1/views/2/performance?period=saved%3A7&basis=short"
      ],
      ["every account's performance", VIEW_PERFORMANCE, {}, "GET /api/v1/performance?basis=short"],
      ["every account's performance of a year", VIEW_PERFORMANCE, { year: 2025 }, "GET /api/v1/performance?year=2025&basis=short"],
      [
        "every account's performance between two days",
        VIEW_PERFORMANCE,
        { from: "2025-01-01", to: "2025-06-30" },
        "GET /api/v1/performance?from=2025-01-01&to=2025-06-30&basis=short"
      ],

      [
        "a portfolio beside a security",
        BENCHMARK,
        { portfolio_id: 3, benchmark: "security:7" },
        "GET /api/v1/portfolios/3/performance/benchmark?benchmark=security%3A7&basis=short"
      ],
      [
        "a view's part of a portfolio beside a fixed rate, daily, this year",
        BENCHMARK,
        { portfolio_id: 3, benchmark: "rate:0.02", period: "ytd", series: true, view: 5 },
        "GET /api/v1/portfolios/3/performance/benchmark?benchmark=rate%3A0.02&period=ytd&series=true&view=5&basis=short"
      ],
      [
        "a portfolio beside a security over a year",
        BENCHMARK,
        { portfolio_id: 3, benchmark: "security:7", year: 2025 },
        "GET /api/v1/portfolios/3/performance/benchmark?benchmark=security%3A7&year=2025&basis=short"
      ],
      [
        "a portfolio beside a security between two days",
        BENCHMARK,
        { portfolio_id: 3, benchmark: "security:7", from: "2025-01-01", to: "2025-06-30" },
        "GET /api/v1/portfolios/3/performance/benchmark?benchmark=security%3A7&from=2025-01-01&to=2025-06-30&basis=short"
      ],

      [
        "a view beside a security",
        VIEW_BENCHMARK,
        { id: 2, benchmark: "security:7" },
        "GET /api/v1/views/2/performance/benchmark?benchmark=security%3A7&basis=short"
      ],
      [
        "a view beside a rate of nothing, daily, this year",
        VIEW_BENCHMARK,
        { id: 2, benchmark: "rate:0", period: "ytd", series: true },
        "GET /api/v1/views/2/performance/benchmark?benchmark=rate%3A0&period=ytd&series=true&basis=short"
      ],
      [
        "every account beside a security",
        VIEW_BENCHMARK,
        { benchmark: "security:7" },
        "GET /api/v1/performance/benchmark?benchmark=security%3A7&basis=short"
      ],
      [
        "every account beside a security over a year",
        VIEW_BENCHMARK,
        { benchmark: "security:7", year: 2025 },
        "GET /api/v1/performance/benchmark?benchmark=security%3A7&year=2025&basis=short"
      ],
      [
        "every account beside a security between two days",
        VIEW_BENCHMARK,
        { benchmark: "security:7", from: "2025-01-01", to: "2025-06-30" },
        "GET /api/v1/performance/benchmark?benchmark=security%3A7&from=2025-01-01&to=2025-06-30&basis=short"
      ],

      [
        "a portfolio's contribution",
        CONTRIBUTION,
        { portfolio_id: 3 },
        "GET /api/v1/portfolios/3/performance/contribution?basis=short"
      ],
      [
        "a view's part of a portfolio's contribution, this year",
        CONTRIBUTION,
        { portfolio_id: 3, period: "ytd", view: 5 },
        "GET /api/v1/portfolios/3/performance/contribution?period=ytd&view=5&basis=short"
      ],
      [
        "a portfolio's contribution over a year",
        CONTRIBUTION,
        { portfolio_id: 3, year: 2025 },
        "GET /api/v1/portfolios/3/performance/contribution?year=2025&basis=short"
      ],
      [
        "a portfolio's contribution between two days",
        CONTRIBUTION,
        { portfolio_id: 3, from: "2025-01-01", to: "2025-06-30" },
        "GET /api/v1/portfolios/3/performance/contribution?from=2025-01-01&to=2025-06-30&basis=short"
      ],

      ["a view's contribution", VIEW_CONTRIBUTION, { id: 2 }, "GET /api/v1/views/2/performance/contribution?basis=short"],
      [
        "a view's contribution, this year",
        VIEW_CONTRIBUTION,
        { id: 2, period: "ytd" },
        "GET /api/v1/views/2/performance/contribution?period=ytd&basis=short"
      ],
      ["every account's contribution", VIEW_CONTRIBUTION, {}, "GET /api/v1/performance/contribution?basis=short"],
      [
        "every account's contribution over a year",
        VIEW_CONTRIBUTION,
        { year: 2025 },
        "GET /api/v1/performance/contribution?year=2025&basis=short"
      ],
      [
        "every account's contribution between two days",
        VIEW_CONTRIBUTION,
        { from: "2025-01-01", to: "2025-06-30" },
        "GET /api/v1/performance/contribution?from=2025-01-01&to=2025-06-30&basis=short"
      ],

      ["a portfolio's bands", BANDS, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/performance/bands?basis=short"],
      [
        "a portfolio's bands, this year",
        BANDS,
        { portfolio_id: 3, period: "ytd" },
        "GET /api/v1/portfolios/3/performance/bands?period=ytd&basis=short"
      ],
      [
        "a portfolio's bands over a year",
        BANDS,
        { portfolio_id: 3, year: 2025 },
        "GET /api/v1/portfolios/3/performance/bands?year=2025&basis=short"
      ],
      [
        "a portfolio's bands between two days",
        BANDS,
        { portfolio_id: 3, from: "2025-01-01", to: "2025-06-30" },
        "GET /api/v1/portfolios/3/performance/bands?from=2025-01-01&to=2025-06-30&basis=short"
      ],
      [
        "a category's securities in a view, by their change",
        BANDS,
        { portfolio_id: 3, view: 5, level: "security", classification_id: 4, category_id: 7, sort: "change" },
        "GET /api/v1/portfolios/3/performance/bands?view=5&level=security&classification_id=4&category_id=7&sort=change&basis=short"
      ],
      [
        "a portfolio's securities filed nowhere, each its own return",
        BANDS,
        { portfolio_id: 3, level: "category", category_id: "unclassified", scale: "ttwror" },
        "GET /api/v1/portfolios/3/performance/bands?level=category&category_id=unclassified&scale=ttwror&basis=short"
      ],

      ["a view's bands", VIEW_BANDS, { id: 2 }, "GET /api/v1/views/2/performance/bands?basis=short"],
      [
        "a view's bands, this year",
        VIEW_BANDS,
        { id: 2, period: "ytd" },
        "GET /api/v1/views/2/performance/bands?period=ytd&basis=short"
      ],
      ["every account's bands", VIEW_BANDS, {}, "GET /api/v1/performance/bands?basis=short"],
      ["every account's bands over a year", VIEW_BANDS, { year: 2025 }, "GET /api/v1/performance/bands?year=2025&basis=short"],
      [
        "every account's bands between two days",
        VIEW_BANDS,
        { from: "2025-01-01", to: "2025-06-30" },
        "GET /api/v1/performance/bands?from=2025-01-01&to=2025-06-30&basis=short"
      ],
      [
        "a view's category by its size and value",
        VIEW_BANDS,
        { id: 2, level: "category", classification_id: 4, category_id: 7, sort: "size", scale: "value" },
        "GET /api/v1/views/2/performance/bands?level=category&classification_id=4&category_id=7&sort=size&scale=value&basis=short"
      ],
      [
        "the total filed nowhere, in another currency",
        VIEW_BANDS,
        { level: "total", category_id: "unclassified", base_currency: "USD" },
        "GET /api/v1/performance/bands?level=total&category_id=unclassified&base_currency=USD&basis=short"
      ],

      ["a portfolio's value", VALUATION, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/valuation"],
      [
        "a view's part of it, without the positions",
        VALUATION,
        { portfolio_id: 3, view: 5, include_positions: false },
        "GET /api/v1/portfolios/3/valuation?view=5&include_positions=false"
      ],
      ["a view's value", VIEW_VALUATION, { id: 2 }, "GET /api/v1/views/2/valuation?basis=short"],
      [
        "a view's value without the positions",
        VIEW_VALUATION,
        { id: 2, include_positions: false },
        "GET /api/v1/views/2/valuation?include_positions=false&basis=short"
      ],
      ["every account's value", VIEW_VALUATION, {}, "GET /api/v1/valuation?basis=short"],
      [
        "every account's value without the positions",
        VIEW_VALUATION,
        { include_positions: false },
        "GET /api/v1/valuation?include_positions=false&basis=short"
      ],

      ["a portfolio's risk", RISK, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/risk?basis=short"],
      [
        "a view's risk over a rate of its own",
        RISK,
        { portfolio_id: 3, view: 5, top_n: 1000, risk_free_rate: "0.02" },
        "GET /api/v1/portfolios/3/risk?view=5&top_n=1000&risk_free_rate=0.02&basis=short"
      ],
      [
        "a portfolio's risk against caps and bands of its own",
        RISK,
        {
          portfolio_id: 3,
          asset_class_caps: { equity: "50", etf: "30" },
          hhi_bands: { low: "1500", high: "5000" },
          stock_thresholds: { warn: "5", hard: "8" },
          etf_thresholds: { warn: "25" }
        },
        "GET /api/v1/portfolios/3/risk?asset_class_caps%5Bequity%5D=50&asset_class_caps%5Betf%5D=30" +
          "&hhi_bands%5Blow%5D=1500&hhi_bands%5Bhigh%5D=5000" +
          "&stock_thresholds%5Bwarn%5D=5&stock_thresholds%5Bhard%5D=8&etf_thresholds%5Bwarn%5D=25&basis=short"
      ],
      ["a portfolio's income", INCOME, { portfolio_id: 3 }, "GET /api/v1/portfolios/3/income?limit=200&basis=short"],

      [
        "a tree's result in a portfolio",
        CATEGORY_RESULTS,
        { portfolio_id: 3, classification_id: 5 },
        "GET /api/v1/portfolios/3/category-results?classification_id=5&basis=short"
      ],
      [
        "a tree's result in a view's part of a portfolio",
        CATEGORY_RESULTS,
        { portfolio_id: 3, classification_id: 5, view: 7 },
        "GET /api/v1/portfolios/3/category-results?classification_id=5&view=7&basis=short"
      ],
      [
        "a tree's result in a view of every portfolio",
        CATEGORY_RESULTS,
        { classification_id: 5, view: 7 },
        "GET /api/v1/views/7/category-results?classification_id=5&basis=short"
      ],
      [
        "a tree's result in every portfolio",
        CATEGORY_RESULTS,
        { classification_id: 5 },
        "GET /api/v1/category-results?classification_id=5&basis=short"
      ]
    ];

    await assertSent(rows);
  });

  // Acceptance criteria:
  // - A period, a level, an order, a scale, a category or a currency the API
  //   does not know, a comparison that names no benchmark and a scope the
  //   tool does not have are refused before any request.
  it("refuse a period, a benchmark or a band they do not have, before any request", async () => {
    const rows: RefusedRow[] = [
      ["a portfolio's performance of two weeks", PERFORMANCE, { portfolio_id: 3, period: "2w" }, /"period"/],
      ["a view's performance of two weeks", VIEW_PERFORMANCE, { period: "2w" }, /"period"/],
      ["a comparison over two weeks", BENCHMARK, { portfolio_id: 3, benchmark: "rate:0", period: "2w" }, /"period"/],
      ["a view's comparison over two weeks", VIEW_BENCHMARK, { benchmark: "rate:0", period: "2w" }, /"period"/],
      ["a portfolio's contribution over two weeks", CONTRIBUTION, { portfolio_id: 3, period: "2w" }, /"period"/],
      ["a view's contribution over two weeks", VIEW_CONTRIBUTION, { period: "2w" }, /"period"/],
      ["a portfolio's bands over two weeks", BANDS, { portfolio_id: 3, period: "2w" }, /"period"/],
      ["a view's bands over two weeks", VIEW_BANDS, { period: "2w" }, /"period"/],

      ["the performance of no portfolio", PERFORMANCE, {}, /"portfolio_id"/],
      ["the comparison of no portfolio", BENCHMARK, { benchmark: "rate:0" }, /"portfolio_id"/],
      ["the contribution of no portfolio", CONTRIBUTION, {}, /"portfolio_id"/],
      ["the bands of no portfolio", BANDS, {}, /"portfolio_id"/],

      ["a view within a view's performance", VIEW_PERFORMANCE, { id: 2, view: 5 }, /"view"/],
      ["a view within a view's comparison", VIEW_BENCHMARK, { id: 2, benchmark: "rate:0", view: 5 }, /"view"/],
      ["a view within a view's contribution", VIEW_CONTRIBUTION, { id: 2, view: 5 }, /"view"/],
      ["a view within a view's bands", VIEW_BANDS, { id: 2, view: 5 }, /"view"/],

      ["a comparison with nothing", BENCHMARK, { portfolio_id: 3 }, /"benchmark"/],
      ["every account's comparison with nothing", VIEW_BENCHMARK, {}, /"benchmark"/],
      ["an index as the benchmark", BENCHMARK, { portfolio_id: 3, benchmark: "index:7" }, /"benchmark"/],
      ["a view beside an index", VIEW_BENCHMARK, { benchmark: "index:7" }, /"benchmark"/],

      ["a contribution's daily series", CONTRIBUTION, { portfolio_id: 3, series: true }, /"series"/],
      ["a view's contribution day by day", VIEW_CONTRIBUTION, { id: 2, year: 2025, series: true }, /"series"/],

      ["bands of a sector", BANDS, { portfolio_id: 3, level: "sector" }, /"level"/],
      ["bands by name", VIEW_BANDS, { sort: "name" }, /"sort"/],
      ["bands in percent", VIEW_BANDS, { scale: "percent" }, /"scale"/],
      ["a scale in capitals", BANDS, { portfolio_id: 3, scale: "TTWROR" }, /"scale"/],
      ["a category by another word", VIEW_BANDS, { category_id: "none" }, /"category_id"/],
      ["a category that is none", VIEW_BANDS, { category_id: 0 }, /"category_id"/],
      ["a currency in small letters", VIEW_BANDS, { base_currency: "usd" }, /"base_currency"/],
      ["a portfolio's bands in another currency", BANDS, { portfolio_id: 3, base_currency: "USD" }, /"base_currency"/],

      ["more names than the risk lens ranks", RISK, { portfolio_id: 3, top_n: 1001 }, /"top_n"/],
      ["a category result without its tree", CATEGORY_RESULTS, { portfolio_id: 3 }, /"classification_id"/]
    ];

    await assertRefused(rows);
  });

  // User story (#831's lesson: agents read descriptions, not pages; ADR-0034
  // with #568; ADR-0039; ADR-0046; ADR-0047 §3 and §9; ADR-0051; ADR-0041 with
  // ADR-0010; #406, #1274, #1293, #1368):
  // As the agent about to answer with a figure,
  // I want its tool to say how it is computed, what it leaves out and why it
  // is null,
  // so that I neither recompute it nor take a gap for a zero.
  //
  // Acceptance criteria:
  // - A return comes with its companions in money, each with its formula, and
  //   with the reasons a rate is null; a benchmark with both comparisons, the
  //   flows it left out and the costs beside the gap.
  // - What a missing exchange rate kept out of the return is named, and that
  //   the invested capital and the savings plan contain it (#1690).
  // - A contribution states its definition, its remainder and the identity of
  //   its totals; a band, what it holds and that the bands sum to the series.
  // - The risk lens names one scale for each figure, its bounds, and that it
  //   evaluates nothing (ADR-0047).
  // - A payment without a rate, a category's member without a price and a
  //   position without a value are named, never counted as zero.
  // - A view's valuation says where it answers what the total consists of
  //   (ADR-0062, amendment of 2026-12-31).
  // - Each says that its payload carries its computation basis and writes its
  //   figures as decimal strings; a figure over a period, how fresh it is.
  const says: Says = {
    [VALUATION]: {
      "why a position has no value": [/unvalued_reason distinguishes no_price/, /missing_fx \(a native latest_price/],
      "that the positions were left out": /states positions_included/
    },
    [VIEW_VALUATION]: {
      "why a position has no value": /unvalued_reason \(no_price \| missing_fx\)/,
      "that the positions were left out": /states positions_included/,
      "what no id reads": /Omit id for the total of every account/,
      "when that is the dashboard's total":
        /the dashboard's total if the first portfolio is in EUR and no default view is set/,
      "what the total consists of": /by_asset_class: value and share of total_with_cash per asset class/
    },
    [PERFORMANCE]: {
      "its two rates": /Time-weighted \(ttwror\) and money-weighted \(irr\) rate of return/,
      "when irr is null": /null \(no sign change, no convergence, above 1000: 100,000 % a year\)/,
      "when mwr is null":
        /mwr, the same rate not annualized: .*mwr_reason says why it is null: days_without_money if over 1 day in 20 held none/,
      "what was made":
        /result \(end_value - start_value - net_external_flows; contribution's totals\.result\)/,
      "what a missing rate kept out of the return":
        /unrated_value \(its part that entered or left for want of an exchange rate, in no return\)/,
      "what went in": /invested_capital \(start_value \+ net_external_flows \+ unrated_value\)/,
      "when the multiple is null": /wealth_multiple \(end_value \/ invested_capital; null unless that is positive\)/,
      ...FRESHNESS
    },
    [VIEW_PERFORMANCE]: {
      "that it reads as the portfolio's": [
        /result, unrated_value, invested_capital, wealth_multiple, mwr \(read it under a year\), mwr_reason,/,
        /read as in portfolixir\.portfolios\.performance/
      ],
      ...FRESHNESS
    },
    [BENCHMARK]: {
      "that the benchmark is required": /benchmark is required/,
      "what the gap is": /end_value_delta = real minus synthetic/,
      "what the plan invests": /the opening value, every flow and unrated_value bought at the day's price/,
      "when its period rates are null": /portfolio_mwr and benchmark_mwr \(read under a year\), each with its _reason if null/,
      "which close it starts from": /window\.rebase_day the close the benchmark is rebased to/,
      "which flows it left out": /listed in excluded_flows/,
      "that the costs stand beside the gap":
        /costs_paid: the fees and taxes this scope booked .*never subtracted from the gap/,
      ...COMPARISONS,
      ...FRESHNESS
    },
    [VIEW_BENCHMARK]: {
      "that the benchmark is required": /benchmark is required/,
      "that it reads as the portfolio's": /the portfolixir\.portfolios\.benchmark shape keyed by view_id/,
      "which close it starts from": /rebase_day/,
      "which flows it left out": /excluded_flows/,
      "whose costs it names": /costs_paid \(the costs of the view's cash accounts\)/,
      ...COMPARISONS,
      ...FRESHNESS
    },
    [CONTRIBUTION]: {
      "its definition": /contribution = end_value - start_value - net_flows \+ income - costs/,
      "that a currency's move counts": /currency move included/,
      "when a position was held": /held_at_start, held_at_end/,
      "what an unvalued day counts": /unvalued_days and unvalued_reason \(no_price\|no_rate: such a day counts zero/,
      "its order": /largest first/,
      "what no position made":
        /interest, standalone_fees_and_taxes, cash_currency_effect and unrated_value \(the performance read's\)/,
      "that its totals add up": /totals\.positions \+ totals\.remainder = totals\.result/,
      "what an empty window answers": /start_date null/,
      ...FRESHNESS
    },
    [VIEW_CONTRIBUTION]: {
      "that it reads as the portfolio's": /portfolixir\.portfolios\.contribution shape with portfolio_id null/
    },
    [BANDS]: {
      "that the bands are the series": /sum to it exactly on every date/,
      "its levels": /level: total, category \(default: root categories, cash, unclassified\) or security/,
      "what a category's id filters": /category_id filters every level to a category's subtree/,
      "a category's own securities": /kind direct \(own securities\)/,
      "what a band holds": /A band: color, values, share/,
      "how a band changed": /\(end_value - start_value - net_flows\) \/ start_value/,
      "what becomes of the smallest": /the smallest merge into other, ties by name/,
      "what an unpriced day counts": /An unpriced day counts zero/,
      "which category a security is in": /in its category of today/,
      "each band's own return":
        /scale=ttwror: per band its own TTWROR line \(returns; buys, sells, deliveries as flows; 0 %/,
      "the line above it": /parent: the line above/
    },
    [VIEW_BANDS]: {
      "that it reads as the portfolio's": /portfolixir\.portfolios\.bands shape, portfolio_id null/
    },
    [RISK]: {
      "its scales": /Weights and caps are 0-100 percentages, the HHI 0-10000\./,
      "how many names it ranks": /top_n, default 10, capped at 1000/,
      "that a deposit is no return": /flow-adjusted daily return factors/,
      "how a volatility is annualized": /annualized by the square root of 365/,
      "the rate it measures against": /annualized mean daily excess return over risk_free_rate/,
      "how far the matrix reaches": [/at most the 20 leading names/, /correlations\.leading_names states how many/],
      "in which currency it compares": /converted to the base currency/,
      "what a metric needs": /required — the minimum it needs/,
      "that it is no verdict": /no signal, recommendation, rating, score or action/
    },
    [INCOME]: {
      "from when a payment counts": /booked up to today/,
      "which rate converts": /latest stored rate on or before each booking date/,
      "what becomes of a payment without one": [
        /excluded from every total/,
        /named in excluded \(count, currencies; per year excluded_count\)/
      ],
      "whose row a payment is in": /a row per security and payment currency/
    },
    [CATEGORY_RESULTS]: {
      "its three scopes": [
        /portfolio_id in its base currency, a view narrowing within it/,
        /view alone: that view across EVERY portfolio, each account counted once, in EUR/,
        /neither: every portfolio, in EUR/
      ],
      "which scope it answers": /scope, view_id and base_currency state it/,
      "what a cost not paid in EUR does": /excluded as missing_base_cost/,
      "the price of a member": [
        /newer of latest quote and last own booked price/,
        /price_source \(quote \| trade\) per position/
      ],
      "which member it leaves out": /neither quote nor trade price/
    }
  };

  it("say how each figure is computed, what it leaves out and why it is null", () => {
    assertSays(says);
  });
});
