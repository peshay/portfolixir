---
layout: docs
title: Architecture Decisions
description: Lightweight ADR log for Portfolixir architecture decisions.
---

# Architecture Decisions

This is the Architecture Decision Record (ADR) log for Portfolixir. Each ADR
captures one decision, the context that forced it, and its consequences.
[`AGENTS.md`](https://github.com/peshay/portfolixir/blob/main/AGENTS.md)
requires that architecture decisions not change silently: when a decision
changes, add a new ADR and mark the old one as superseded rather than editing
history.

The records below were written after the fact to document decisions that were
already in force in the codebase.

## How to add an ADR

1. Copy [the template](0000-adr-template.html) to
   `docs/decisions/NNNN-short-title.md` with the next number.
2. Fill in context, decision, and consequences. Keep it short.
3. Set the status to `Accepted` and add it to the list below.
4. To reverse a decision, add a new ADR and set the old one's status to
   `Superseded by ADR-NNNN`.

## Records

| ADR | Title | Status |
| --- | --- | --- |
| [0001](0001-modular-phoenix-monolith.html) | Modular Phoenix monolith with bounded contexts | Accepted |
| [0002](0002-thin-mcp-over-json-api.html) | Thin MCP companion over the JSON API only | Accepted |
| [0003](0003-decimal-for-money.html) | Decimal for all financial values | Accepted |
| [0004](0004-holdings-derived-from-transactions.html) | Holdings and trades derived from transaction history | Accepted |
| [0005](0005-quote-provider-split.html) | Split quote providers: search vs. history | Accepted |
| [0006](0006-classifications-with-target-weights.html) | Classifications (taxonomies) with built-in derived trees | Accepted |
| [0007](0007-currency-conversion-with-exchange-rates.html) | Currency conversion with exchange rates | Accepted |
| [0008](0008-target-weights-and-allocation.html) | Target weights and target/actual allocation | Accepted |
| [0009](0009-cash-as-balance-snapshots.html) | Cash as balance snapshots, not a mirrored ledger | Accepted |
| [0010](0010-ttwror-performance-series.html) | Daily valuation series and TTWROR | Accepted |
| [0011](0011-unified-ledger-projection.html) | Unified ledger projection (single per-kind reducer) | Accepted |
| [0012](0012-asset-class-inference-at-read-time.html) | Asset class inference at read time | Accepted (pipeline summary corrected to the code by the note of 2026-10-03) |
| [0013](0013-exclude-securities-from-allocation-targets.html) | Exclude flagged securities from the allocation steering basis | Superseded by [0018](0018-buckets-tag-based-wealth-scoping.html) |
| [0014](0014-bilingual-docs-site.html) | Bilingual docs site (EN baseline, DE alongside) without a custom Pages build | Accepted |
| [0015](0015-cross-currency-settlement-fx-rate.html) | Cross-currency transaction settlement with a stored FX rate | Accepted (amended 2026-10-07: a cross-currency booking's fees and taxes are in its cash account's currency; amended 2026-10-09: a closed trade is in one currency, whatever booked its lots, a third currency is refused, and the history backfill derives missing legs) |
| [0016](0016-rounding-policy.html) | Rounding policy — full precision in compute, round only at the human display | Accepted |
| [0017](0017-append-only-audit-journal.html) | Append-only audit journal for financial writes | Accepted |
| [0018](0018-buckets-tag-based-wealth-scoping.html) | Buckets — tag-based wealth scoping with view filters | Accepted |
| [0019](0019-view-scoped-performance-boundary-flows.html) | View-scoped performance treats boundary transfers as external flows | Accepted |
| [0020](0020-view-bound-soll-plans.html) | target plans belong to a view | Accepted |
| [0021](0021-pdf-transaction-intake.html) | In-app broker-PDF transaction intake (sandboxed, text-only) | Accepted |
| [0022](0022-task-oriented-information-architecture.html) | Task-oriented UI information architecture | Accepted |
| [0023](0023-drift-sign-and-display-only-rebalancing-hints.html) | Drift sign convention and display-only rebalancing hints | Accepted (amended 2026-12-05: a category without a target has no drift and no hint) |
| [0024](0024-buckets-and-views-replace-portfolios-in-the-ui.html) | Buckets and views replace portfolios as the user-facing grouping | Accepted |
| [0025](0025-automation-recipes-boundary.html) | Automation recipes — docs in the repo, broker scripts outside | Accepted |
| [0026](0026-epic-batch-workflow.html) | Epic-batch workflow — humans review decisions and behavior | Accepted (risk-tier clause amended by 0036; merge-is-signature and owner-tag amendments 2026-09-07; two-PR amendment 2026-10-08: a sprint is a planning PR and one sprint PR; severity amendment 2026-11-01: a closing act reviews its diff, every finding carries a severity; fix-lane amendment 2026-11-30: a correction is one small PR outside a sprint, a sprint has one theme and about 40 commits, the gate list runs once per push; first-slice amendment 2026-12-05: a first slice is shown as a look and asks nothing) |
| [0027](0027-plan-versions-and-depot-snapshots.html) | Named plan versions and ledger-marker depot snapshots | Accepted (transaction-cost amendment 2026-08-15) |
| [0028](0028-corporate-actions-as-ledger-events.html) | Corporate actions as ledger events — splits as a first-class kind | Accepted |
| [0029](0029-stable-identities-and-reimport-survival.html) | Stable identities and re-import survival — identity ladder with ISIN-change aliases | Accepted (amended by 0050: the Context sentence on account renames, hash-first ordering with retired hashes, the scoped in-run key, the former-name tier, §3's repair via the security merge; noted by 0053: a CSV row's hash reads the file's Betrag) |
| [0030](0030-position-level-soll-targets.html) | Position-level SOLL targets — positions as source of truth, categories as derived roll-up | Accepted (amended 2026-12-05: what a plan save writes is the context's rule) |
| [0031](0031-recorded-tax-statement-snapshots.html) | Recorded tax-statement snapshots — capture the broker's tax pots, never derive them | Accepted |
| [0032](0032-derived-series-memoization.html) | Memoized derived series — cache the daily TTWROR walk in volatile memory | Superseded by 0039 |
| [0033](0033-per-position-pnl-fx-decomposition.html) | Per-position P&L decomposed — price return and currency return over a security-currency cost basis | Accepted |
| [0034](0034-money-weighted-metrics.html) | Money-weighted metrics — net invested capital, wealth multiple, hand-rolled XIRR next to TTWROR | Accepted |
| [0035](0035-one-pricing-pass-per-read.html) | One pricing pass per read — shared preloaded market data instead of six re-derivations | Accepted |
| [0036](0036-risk-tier-rides-the-batch.html) | Risk-tier work rides the batch — the dedicated-small-PR exception is withdrawn | Accepted (amends 0026) |
| [0037](0037-phoenix-18-liveview-1x.html) | Phoenix 1.8 and LiveView 1.x — taken as a security upgrade, verified in a real browser | Accepted |
| [0038](0038-continuous-feedback-and-design-authority.html) | Continuous owner feedback loop and a standing design authority | Accepted (amends 0026) |
| [0039](0039-durable-derived-values.html) | Durable derived values — one memoization mechanism with a lifetime per analytic | Accepted (gate B3.2; supersedes 0032) |
| [0040](0040-unallocated-remainder-in-target-plans.html) | A target plan states its unallocated remainder | Accepted (amended 2026-12-05: a blank parent counts with its children, the cash target is a share of the whole) |
| [0041](0041-per-category-performance.html) | Category result — the positions in a category, rolled up and decomposable | Accepted |
| [0042](0042-one-planning-structure.html) | One planning structure — the requirement registry and the work breakdown stop competing | Accepted (amended 2026-10-27: the idea list is the stage before the registry and the fifth owner-facing artifact) |
| [0043](0043-a-gate-closing-adr-names-its-asks.html) | A gate-closing ADR names the asks it answers — and the ones it does not | Accepted (amends 0026) |
| [0044](0044-security-knowledge-as-an-append-only-log.html) | Security knowledge as an append-only log — the thesis state is its projection, retractions never vanish | Accepted (gate B4.1 + P0-6; amended 2026-11-06 by the merge of the Sprint 26 planning PR: an evidence or event-result entry may carry a headline, an event type and a tone; built in Sprint 28) |
| [0045](0045-optional-built-in-authentication.html) | Optional built-in authentication for the web UI, and the deployment contract that goes with it — one password by one variable, loopback and Host-validated by default | Accepted (answers OQ-8) |
| [0046](0046-benchmark-comparison.html) | Benchmark comparison — a fixed rate or a flagged catalog security, replayed "bought once" and as the portfolio's own savings plan | Accepted (owner sign-off = the merge of PR #780) |
| [0047](0047-derived-metrics-per-security-and-per-view.html) | Derived metrics — a metric names the series it describes, and carries no verdict | Accepted (design gate for FR-39/FR-40, ladder level (a); owner sign-off = the merge of the Sprint 13 planning PR) |
| [0048](0048-security-events-as-first-class-objects.html) | Security events as first-class objects — calendar facts about the whole catalog, entered by hand or by an agent, fetched by nobody | Accepted (gate B3.4, FR-44; owner sign-off = the merge of the Sprint 13 planning PR; amended 2026-11-12 by the merge of the Sprint 29 planning PR: a new kind `halving` with its `chain_height`, written by ADR-0059's chain reader alone where the chain has a source; §8's "nothing fetches a calendar" narrowed accordingly; built in Sprint 29) |
| [0049](0049-policy-rules-as-first-class-objects.html) | Policy rules as first-class objects — a rule is a standard in force over a period, evaluated at read into findings that carry no action | Accepted (gate B3.6, FR-43; owner sign-off = the merge of the Sprint 15 planning PR; amended by the Sprint 16 planning PR: renamable name, §8 remedy corrected) |
| [0050](0050-lifecycle-merges-under-a-reimport-contract.html) | Lifecycle merges — rename, merge and delete for cash accounts and depots, and merge for duplicate securities, under a post-merge re-import contract | Accepted (design gate for #328 and #608, risk-tier; owner sign-off = the merge of the Sprint 16 planning PR; amends 0029; amended 2026-10-07: the first limit's fail-closed probe, names compared as exact strings; amended 2026-10-09: the probe reads the dry run) |
| [0051](0051-contribution-analysis.html) | Contribution analysis — which position made how much of a period's result, summing exactly to the period's money result | Accepted (design gate for FR-41, ladder level (b); owner sign-off = the merge of the Sprint 17 planning PR; amended 2026-10-09: a security-linked interest booking is its position's income) |
| [0052](0052-bond-master-data-in-dedicated-columns.html) | Bond master data in dedicated columns, read with display-only metrics | Accepted (a story-level decision recorded by #330's story, Sprint 18 PR γ U7; adopted by the merge of Sprint 18's PR γ, #1054) |
| [0053](0053-a-pp-csv-books-its-gesamtpreis.html) | A Portfolio Performance CSV books its Gesamtpreis — read as PP writes it, hashed as before, corrected by a separate confirm | Accepted (design gate for #1076, risk-tier; owner sign-off = the merge of the Sprint 19 planning PR; notes 0029; amended 2026-10-07: the JSON path's negative tax and a credit row that nets to nothing; amended 2026-10-09: what the parsers refuse, and what the correction lists) |
| [0054](0054-the-agents-surface-one-authority-named-principals-escaped-text.html) | The agent's surface — one authority for every token, the journal names the credential, and the companion spells what the operator cannot see | Accepted (the architecture's FU-6, #967; supersedes the architecture's D4 and closes OD-4; adopted by the merge of the Sprint 20 sprint PR) |
| [0055](0055-predictions-scored-for-calibration.html) | Predictions — permanent records of a stated call, resolved against stored quotes and scored for calibration | Accepted (gate B4.2, FR-46 and FR-47, ladder level (c); owner sign-off = the merge of the Sprint 25 planning PR; amended 2026-11-05 by the Sprint 25 closing act: the start close is the last on or before the day made, a resolution waits for its end close, a prediction's fixed rate is a fraction up to 1) |
| [0056](0056-news-layer-fetched-matched-stored-labelled-outside.html) | The news layer — feeds fetched, matched and deduplicated by rule inside the app, labelled by a model outside it | Accepted (gate B3.3, narrowed to news; ideas F12 and I21; signed by the merge of #1399; amended 2026-11-06 and confirmed by the merge of the Sprint 26 planning PR: a hardened feed parser, a headline, event type and tone on the note a story becomes, a feed's yield and a daily cap, built in Sprints 27 and 28; amended 2026-11-07 by the merge of the Sprint 27 planning PR: the upkeep writes in the first sprint, a feed's URL resolved on every fetch, stories and times that no order or claim decides, an aggregator's item never primary; amended 2026-11-08 by the Sprint 27 closing act: a primary story anchored, the survivor by tier, `since` by the moment an item entered its scope, yield withheld until promotion, the digest's hidden count, the SEC's contact to sec.gov only; amended 2026-11-09 by the Sprint 28 build: a label replaced in place, one prompt version per read, the consumer cursor kept unjournaled and paged when cut, news.assign's lock order, promotion's pre-fill, the registry read, the human view; open: the queue's suggestion and the reads' default prompt version) |
| [0057](0057-what-a-switch-cost-the-purchase-the-money-went-into.html) | What a switch cost — a sale compared with the purchases its money went into, found by rule | Accepted (FR-50's third comparison, idea I18 mode 3, ladder level (c); owner sign-off = the merge of the Sprint 26 planning PR) |
| [0058](0058-crash-windows-detected-by-rule-ranked-by-price.html) | Crash windows — detected by one rule on one benchmark, named by hand, ranked by price | Accepted (FR-54, idea I24, ladder levels (a) and (b); owner sign-off = the merge of the Sprint 28 planning PR; built in Sprint 29) |
| [0059](0059-chain-source-block-heights-and-times-for-halvings.html) | The chain source — block heights and block times read from the chain, for halvings and nothing else | Accepted (gate B3.3, narrowed to one chain source; FR-58, idea I12; amends 0048; owner sign-off = the merge of the Sprint 29 planning PR; built in Sprint 29) |
| [0060](0060-halving-cycles-tops-and-lows-by-drawdown-projected-as-a-band.html) | Halving cycles — tops and lows by each window's maximum drawdown, the next ones as an analog band, never a point | Accepted (FR-58, idea I12, ladder levels (a) and (b), and the scope ladder's analog-band entry; owner sign-off = the merge of the Sprint 29 planning PR; built in Sprint 29) |
| [0061](0061-tops-and-flops-per-calendar-window.html) | Tops and flops — per calendar window, by price return and by money contribution, side by side | Accepted (FR-59, idea I32, ladder levels (a) and (b); owner sign-off = the merge of the Sprint 30 planning PR; to be built in Sprint 30) |
| [0062](0062-widgets-and-composed-dashboards.html) | Every function a widget — dashboards composed from widgets, one period above them | Accepted (FR-60, idea I56, no ladder level; owner sign-off = the merge of the Sprint 31 planning PR; to be built from Sprint 31, the Overview first; amended 2026-11-25 by the Sprint 32 planning PR: the others make room, the tabs ship as starter dashboards, the periods are the operator's, ideas I57 to I59 and I61; amended 2026-12-02 and 2026-12-03: the grid follows the dashboard's width, one content per size; amended 2026-12-08 by the Sprint 38 planning PR: one chart language, the large tiles' contents, a size is one content in every width class, ideas I64 and I65; amended 2026-12-10 by the Sprint 39 planning PR: how a size arranges itself in the narrow classes) |
