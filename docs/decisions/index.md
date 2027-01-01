---
layout: docs
title: Architecture Decisions
description: Lightweight ADR log for Portfolixir architecture decisions.
---

# Architecture Decisions

This is the Architecture Decision Record (ADR) log for Portfolixir. Each ADR
captures one decision, the context that forced it, and its consequences.
[`AGENTS.md`](https://github.com/peshay/portfolixir/blob/main/AGENTS.md)
requires that architecture decisions not change silently: a changed decision
is an amendment with its date in the record, or a new record that supersedes
the old one.

A record states **what was decided, why, and what follows from it**, and
nothing else. *Why:* by December 2026 the records held about 195,000 words and
more than a thousand single points, most of them details that a test or the
API reference states as well, so nobody could read what had been decided (the
owner, 2026-12-24). The long records were shortened then. Each of them links
to its full text as it was signed.

## How to add an ADR

1. Copy [the template](0000-adr-template.html) to
   `docs/decisions/NNNN-short-title.md` with the next number.
2. Fill in context, decision, and consequences on one to two pages. Leave out
   what the code, a test or the API reference says: endpoints, field names,
   limits, layouts, measurements, and which sprint or issue brought it.
3. Set the status to `Accepted` and add it to the list below.
4. To change a decision, write the new rule into its section and add a dated
   line under "Amendments" that says what changed and why. To reverse one, add
   a new ADR and set the old one's status to `Superseded by ADR-NNNN`.
5. A record needs no test of its own. A rule about money, stored data, access
   or a wrong answer is tested where the code is; a decision about technology,
   design or how we work is not.

## Records

| ADR | Title | Status |
| --- | --- | --- |
| [0001](0001-modular-phoenix-monolith.html) | Modular Phoenix monolith with bounded contexts | Accepted |
| [0002](0002-thin-mcp-over-json-api.html) | Thin MCP companion over the JSON API only | Accepted, amended 2026-12-18 |
| [0003](0003-decimal-for-money.html) | Decimal for all financial values | Accepted, amended 2026-11-01 |
| [0004](0004-holdings-derived-from-transactions.html) | Holdings and trades derived from transaction history | Accepted, amended 2026-12-24 |
| [0005](0005-quote-provider-split.html) | Split quote providers: search vs. history | Accepted |
| [0006](0006-classifications-with-target-weights.html) | Classifications (taxonomies) with built-in derived trees | Accepted |
| [0007](0007-currency-conversion-with-exchange-rates.html) | Currency conversion with exchange rates | Accepted |
| [0008](0008-target-weights-and-allocation.html) | Target weights and target/actual allocation | Accepted |
| [0009](0009-cash-as-balance-snapshots.html) | Cash as balance snapshots, not a mirrored ledger | Accepted, amended 2026-12-24 |
| [0010](0010-ttwror-performance-series.html) | Daily valuation series and TTWROR | Accepted, last amended 2026-12-25 |
| [0011](0011-unified-ledger-projection.html) | Unified ledger projection (single per-kind reducer) | Accepted, amended 2026-12-24 |
| [0012](0012-asset-class-inference-at-read-time.html) | Asset class inference at read time | Accepted, corrected 2026-10-03 and 2026-10-08 |
| [0013](0013-exclude-securities-from-allocation-targets.html) | Exclude flagged securities from the allocation steering basis | Superseded by [0018](0018-buckets-tag-based-wealth-scoping.html) |
| [0014](0014-bilingual-docs-site.html) | Bilingual docs site (EN baseline, DE alongside) without a custom Pages build | Accepted |
| [0015](0015-cross-currency-settlement-fx-rate.html) | Cross-currency transaction settlement with a stored FX rate | Accepted, last amended 2026-12-24 |
| [0016](0016-rounding-policy.html) | Rounding policy — full precision in compute, round only at the human display | Accepted, amended 2026-12-24 |
| [0017](0017-append-only-audit-journal.html) | Append-only audit journal for financial writes | Accepted, last amended 2026-12-24 |
| [0018](0018-buckets-tag-based-wealth-scoping.html) | Buckets — tag-based wealth scoping with view filters | Accepted, amended; supersedes 0013 |
| [0019](0019-view-scoped-performance-boundary-flows.html) | View-scoped performance treats boundary transfers as external flows | Accepted |
| [0020](0020-view-bound-soll-plans.html) | target plans belong to a view | Accepted |
| [0021](0021-pdf-transaction-intake.html) | In-app broker-PDF transaction intake (sandboxed, text-only) | Accepted |
| [0022](0022-task-oriented-information-architecture.html) | Task-oriented UI information architecture | Accepted, last amended 2026-11-21 |
| [0023](0023-drift-sign-and-display-only-rebalancing-hints.html) | Drift sign convention and display-only rebalancing hints | Accepted, amended 2026-12-05 |
| [0024](0024-buckets-and-views-replace-portfolios-in-the-ui.html) | Buckets and views replace portfolios as the user-facing grouping | Accepted |
| [0025](0025-automation-recipes-boundary.html) | Automation recipes — docs in the repo, broker scripts outside | Accepted |
| [0026](0026-epic-batch-workflow.html) | Epic-batch workflow — humans review decisions and behavior | Accepted; amended by 0036, 0038 and 0043; two-PR amendment 2026-10-08, severity amendment 2026-11-01, fix-lane amendment 2026-11-30, first-slice amendment 2026-12-05, order and size amendment 2027-01-01 |
| [0027](0027-plan-versions-and-depot-snapshots.html) | Named plan versions and ledger-marker depot snapshots | Accepted, last amended 2026-12-05 |
| [0028](0028-corporate-actions-as-ledger-events.html) | Corporate actions as ledger events — splits as a first-class kind | Accepted, last amended 2026-12-04 |
| [0029](0029-stable-identities-and-reimport-survival.html) | Stable identities and re-import survival — identity ladder with ISIN-change aliases | Accepted, amended by 0050, noted by 0053 |
| [0030](0030-position-level-soll-targets.html) | Position-level SOLL targets — positions as source of truth, categories as derived roll-up | Accepted, amended 2026-12-05 |
| [0031](0031-recorded-tax-statement-snapshots.html) | Recorded tax-statement snapshots — capture the broker's tax pots, never derive them | Accepted, amended 2026-12-24 |
| [0032](0032-derived-series-memoization.html) | Memoized derived series — cache the daily TTWROR walk in volatile memory | Superseded by 0039 |
| [0033](0033-per-position-pnl-fx-decomposition.html) | Per-position P&L decomposed — price return and currency return over a security-currency cost basis | Accepted |
| [0034](0034-money-weighted-metrics.html) | Money-weighted metrics — net invested capital, wealth multiple, hand-rolled XIRR next to TTWROR | Accepted, amended 2026-10-02, 2026-12-24 and 2026-12-25 |
| [0035](0035-one-pricing-pass-per-read.html) | One pricing pass per read — shared preloaded market data instead of six re-derivations | Accepted |
| [0036](0036-risk-tier-rides-the-batch.html) | Risk-tier work rides the batch — the dedicated-small-PR exception is withdrawn | Accepted, amends 0026 |
| [0037](0037-phoenix-18-liveview-1x.html) | Phoenix 1.8 and LiveView 1.x — taken as a security upgrade, verified in a real browser | Accepted |
| [0038](0038-continuous-feedback-and-design-authority.html) | Continuous owner feedback loop and a standing design authority | Accepted, amends 0026 |
| [0039](0039-durable-derived-values.html) | Durable derived values — one memoization mechanism with a lifetime per analytic | Accepted, last amended 2026-12-03; supersedes 0032 |
| [0040](0040-unallocated-remainder-in-target-plans.html) | A target plan states its unallocated remainder | Accepted, amended 2026-12-05 |
| [0041](0041-per-category-performance.html) | Category result — the positions in a category, rolled up and decomposable | Accepted, amended 2026-10-06 |
| [0042](0042-one-planning-structure.html) | One planning structure — the requirement registry and the work breakdown stop competing | Accepted, amended 2026-10-27 |
| [0043](0043-a-gate-closing-adr-names-its-asks.html) | A gate-closing ADR names the asks it answers — and the ones it does not | Accepted, amended 2026-12-24; amends 0026 |
| [0044](0044-security-knowledge-as-an-append-only-log.html) | Security knowledge as an append-only log — the thesis state is its projection, retractions never vanish | Accepted, amended 2026-11-06 |
| [0045](0045-optional-built-in-authentication.html) | Optional built-in authentication for the web UI, and the deployment contract that goes with it — one password by one variable, loopback and Host-validated by default | Accepted, last amended 2026-10-28 |
| [0046](0046-benchmark-comparison.html) | Benchmark comparison — a fixed rate or a catalog security, replayed "bought once" and as the portfolio's own savings plan | Accepted, last amended 2026-12-12 |
| [0047](0047-derived-metrics-per-security-and-per-view.html) | Derived metrics — a metric names the series it describes, and carries no verdict | Accepted, last amended 2026-12-12 |
| [0048](0048-security-events-as-first-class-objects.html) | Security events as first-class objects — calendar facts about the whole catalog, entered by hand or by an agent, fetched by nobody | Accepted, amended 2026-11-12 |
| [0049](0049-policy-rules-as-first-class-objects.html) | Policy rules as first-class objects — a rule is a standard in force over a period, evaluated at read into findings that carry no action | Accepted, last amended 2026-12-03 |
| [0050](0050-lifecycle-merges-under-a-reimport-contract.html) | Lifecycle merges — rename, merge and delete for cash accounts and depots, and merge for duplicate securities, under a post-merge re-import contract | Accepted, last amended 2026-11-01; amends 0029 |
| [0051](0051-contribution-analysis.html) | Contribution analysis — which position made how much of a period's result, summing exactly to the period's money result | Accepted, last amended 2026-12-03 |
| [0052](0052-bond-master-data-in-dedicated-columns.html) | Bond master data in dedicated columns, read with display-only metrics | Accepted |
| [0053](0053-a-pp-csv-books-its-gesamtpreis.html) | A Portfolio Performance CSV books its Gesamtpreis — read as PP writes it, hashed as before, corrected by a separate confirm | Accepted, last amended 2026-12-24; notes 0029 |
| [0054](0054-the-agents-surface-one-authority-named-principals-escaped-text.html) | The agent's surface — one authority for every token, the journal names the credential, and the companion spells what the operator cannot see | Accepted, last amended 2027-01-01 |
| [0055](0055-predictions-scored-for-calibration.html) | Predictions — permanent records of a stated call, resolved against stored quotes and scored for calibration | Accepted, amended 2026-11-05 |
| [0056](0056-news-layer-fetched-matched-stored-labelled-outside.html) | The news layer — feeds fetched, matched and deduplicated by rule inside the app, labelled by a model outside it | Accepted, last amended 2026-11-24 |
| [0057](0057-what-a-switch-cost-the-purchase-the-money-went-into.html) | What a switch cost — a sale compared with the purchases its money went into, found by rule | Accepted, amended 2026-11-06 |
| [0058](0058-crash-windows-detected-by-rule-ranked-by-price.html) | Crash windows — detected by one rule on one benchmark, named by hand, ranked by price | Accepted, last amended 2027-01-01 |
| [0059](0059-chain-source-block-heights-and-times-for-halvings.html) | The chain source — block heights and block times read from the chain, for halvings and nothing else | Accepted; amends 0048 |
| [0060](0060-halving-cycles-tops-and-lows-by-drawdown-projected-as-a-band.html) | Halving cycles — tops and lows by each window's maximum drawdown, the next ones as an analog band, never a point | Accepted, last amended 2026-12-31 |
| [0061](0061-tops-and-flops-per-calendar-window.html) | Tops and flops — per calendar window, by price return and by money contribution, side by side | Accepted, last amended 2026-11-21 |
| [0062](0062-widgets-and-composed-dashboards.html) | Every function a widget — dashboards composed from widgets, one period above them | Accepted, last amended 2027-01-01 |
| [0063](0063-returns-per-calendar-month-and-the-trading-activity.html) | Returns per calendar month, and what was bought and sold in it | Accepted |
