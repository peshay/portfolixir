---
stepsCompleted: [1, 2, 3, 4]
inputDocuments:
  - '_bmad-output/planning-artifacts/prds/prd-portfolixir-2026-06-12/prd.md'
  - '_bmad-output/planning-artifacts/architecture.md'
  - '_bmad-output/planning-artifacts/ux-designs/ux-portfolixir-2026-06-12/DESIGN.md'
  - '_bmad-output/planning-artifacts/ux-designs/ux-portfolixir-2026-06-12/EXPERIENCE.md'
amendments:
  - date: '2026-07-18'
    source: 'MCP field feedback (owner LLM agent), code-verified; owner-confirmed FR-30..FR-35'
    stepsCompleted: [1, 2, 3, 4]
    elicitation: 'inversion analysis + stakeholder round table (subagents); findings applied with owner approval'
  - date: '2026-07-22'
    source: 'owner decisions (FR-29 rescope) + ADR-0029 review-hardening + backlog hygiene'
    stepsCompleted: [1, 2, 3, 4]
    elicitation: 'three-method adversarial review of ADR-0029 (red team vs blue team, pre-mortem, edge-case walk; subagents)'
  - date: '2026-07-25'
    source: 'owner design conversation on German capital-gains tax pots; captured as FR-36 + Epic 19, decision gate ADR-0031 (proposed, sign-off pending)'
    stepsCompleted: [1, 2, 3, 4]
    elicitation: 'derivability analysis (FIFO vs. average cost; missing-input inventory) and internal-reconstruction check against the closed § 32d Abs. 1 EStG formula'
---

# Portfolixir - Epic Breakdown

## Overview

This document provides the complete epic and story breakdown for Portfolixir, decomposing the requirements from the PRD, UX Design, and Architecture into implementable stories.

**Brownfield note:** Portfolixir is an existing Elixir/Phoenix modular monolith — there is NO greenfield/starter-template story. Epic 1 builds on the established codebase (ledger projection, imports, JSON API, MCP companion). The architecture defines a delta tree of *additions* to existing contexts, not a new scaffold.

## Requirements Inventory

### Functional Requirements

**A. Ledger & data integrity**
- FR-1: All financial state derives from the transaction ledger (13 PP kinds + balance adjustments); holdings, balances, performance are projections of it. **Reworded 2026-08-12 (identity gate B3.1)** — previously ended "never stored", which forbade keeping any derived value and is stricter than auditability requires. A derived value may be materialized provided it stays a materialization of the single truth: **rebuildable** from transactions alone (drop-and-rebuild supported and tested), **versioned** against the data-version counter, **never silent about freshness** (`as_of` plus an explicit stale marker, in the UI *and* the API/MCP payload), and **never authoritative for a write** (no booking, import decision or consistency finding reads it instead of the ledger). Which values are materialized is decided by the derived-value ADR (gate B3.2), which must supersede or amend ADR-0032 and argue explicitly against ADR-0035. **Settled 2026-08-12: ADR-0039 is accepted** — one mechanism with a lifetime per analytic (`:none`/`:request`/`:durable`), every registered analytic eligible, activation decided by measurement; it supersedes ADR-0032 (whose memo becomes the `:request` lifetime) and inherits ADR-0035 as the first line of defence. Risk-tier: projection semantics.
- FR-2: The system rejects inconsistent records: currency mismatches (#343), invalid kinds, signed amounts where magnitudes are required.
- FR-3: A written rounding policy governs every Decimal operation (#344); all money math is Decimal-exact end to end.
- FR-4: Portfolios partition the wealth space; every view/analytic can be scoped to one portfolio (UJ-6). Depots and cash accounts merge/rename/delete with transaction reassignment (#328). Moving them between portfolios (#327) is out of scope since ADR-0024 made portfolios internal (ADR-0050 §14).
- FR-28: Every write to financial data (UI/API/MCP) is recorded in an append-only audit journal: actor, timestamp, operation, before/after. Queryable via API and MCP; deletions remain traceable.

**B. Import & reconciliation**
- FR-5: PP exports import losslessly: CSV/JSON v1 (shipped) and XML with classifications, quote history, master data (#333). **Scope gate:** XML intake requires AGENTS.md amendment + ADR.
- FR-6: Imports are previewed, idempotent (content-hash; re-import no-op), and atomic.
- FR-7: Import gaps are surfaced, not silently defaulted: unclassified securities, missing logos (#326), unknown kinds.
- FR-29: Documented backup/restore + full PP-compatible export (roundtrip Portfolixir → PP → Portfolixir), via UI and MCP. Ships before/with the workflows it replaces. **Rescoped 2026-07-22 (owner decision):** the PP-compatible export is dropped — Portfolixir is a one-way import destination; backup/restore = documented `pg_dump` (which also restores strategy configuration wholesale); data egress for external consumers = the JSON API (#354).

**C. Analytics engine**
- FR-8: Performance: TTWROR (shipped) and IRR/money-weighted (#316) per portfolio, depot, security, over selectable periods.
- FR-9: Benchmark comparison vs. configurable alternative (fixed-rate baseline or index/security series), with after-cost/after-tax dimension (Abgeltungsteuer, Vorabpauschale, Teilfreistellung; depth OQ-9). Index scenarios "bought once" and "savings plan". Fixed-rate first, index second (OQ-3).
- FR-10: Income analytics: dividends and interest, gross/net, per year and position (#331).
- FR-11: Allocation: classification trees with target weights, SOLL/IST drift (shipped), target-consistency hints (#318), cash in the 100% basis (#335), per-security exclusion flags (#329).
- FR-12: Rebalancing guidance, both directions (where new cash goes / where needed cash comes from), ranked by drift. Guidance only, never executable orders. **Scope gate:** AGENTS.md amendment clarifies guidance vs. action.

**D. LLM/MCP surface**
- FR-13: Every analytic is exposed via JSON API and MCP (#349); responses self-describing (method, as-of date, currency, conversion basis); financial values as strings.
- FR-14: MCP tools cover data maintenance (create/update) as well as reads, within the same validation, every write captured by FR-28.
- FR-15: Tool descriptions written for LLM tool-choice; paging/limits keep responses small.
- FR-16: MCP companion stays a thin wrapper over the public JSON API (ADR-0002); API/MCP parity reviewed every PR.

**E. Read-only sync (Phase 3, behind scope ADR)**
- FR-17: comdirect depot positions/transactions via official REST API; reconciliation + preview before apply.
- FR-18: bunq account balances/transactions for cash accounts.
- FR-19: bitcoin.de executed trades into the ledger — conditional on OQ-4 spike.
- FR-20: Watch-only crypto balance tracking for offline-wallet addresses/xpubs; private keys permanently out of scope.
- FR-21: Sync is read-only as implemented/audited; credentials stored locally + encrypted; residual risk documented; same validation/idempotency as imports (FR-2, FR-6) + audit journal (FR-28).

**F. Product-type modeling (Phase 4 — each FR preceded by a discovery story)**
- FR-22: Product types carry their own data, math, AND representations (bonds: coupon, maturity, face value, percent-of-nominal, yield — #330 first case).
- FR-23: Corporate actions as guided manual wizards: split, rename/ISIN change, merger/spin-off (#338); history reproducible.
- FR-24: German statutory pension: Rentenpunkte as tracked asset with projected payout.
- FR-25: Private pension/insurance policies: payout options modeled (lump-sum vs. monthly, eligibility ages), comparable against depot withdrawal.

**G. Planning & simulation (Phase 5)**
- FR-26: Retirement projection: wealth-at-age and sustainable-withdrawal curves under named scenario parameter sets (discovery story fixes AC; backs Success Metric 3).
- FR-27: What-if simulator: virtual trade scenarios as overlay timelines vs. real quote history, incl. blind-follow series + aggregate per-source verdict; strictly separated from the real ledger (#332).

**H. LLM-DX & data resilience (added 2026-07-18, source: MCP field feedback from the owner's LLM agent, each claim code-verified; confirmed by the owner and re-reviewed by the reporting agent)**
- FR-30: Holdings payloads (JSON API + MCP) carry the stable security identifiers ISIN/WKN, so external reconciliation needs no client-side join over `securities_list`. (Verified gap: `Api.V1.JSON.holding/2` serializes id/name only.)
- FR-31: The MCP `transactions_create` tool accepts all 13 ledger kinds at parity with the JSON API. Acceptance criteria MUST name `inbound_delivery`/`outbound_delivery` explicitly — together with the holdings-quantity fix (see 2026-07-18 reconciliation) this completes the minimal phantom-position workflow over MCP: book the delivery, holdings are right. FR-23 events/wizards are the comfort layer on top. (Verified gap: create schema allows `buy`/`sell` only while update allows all 13 — forcing a create-as-buy→update-to-dividend detour.) **Delivery cost-basis guard (inversion finding #1):** the schema validates deliveries WITHOUT a price, and an unpriced delivery enters the cost fold at zero — so (a) the MCP tool description must state "a delivery without a price enters the cost basis at zero; supply the price for a correct cost basis", and (b) MCP create REQUIRES a price for `inbound_delivery` (deliberately stricter than the API, which keeps PP-import compatibility). Refined 2026-07-19 after the PR-review UAT round: `outbound_delivery` is exempt — the cost fold removes cost at the running average and ignores its price, so forcing one would persist a fabricated number; the type-change bypass on update is guarded the same way.
- FR-32: Booking semantics are documented where the LLM reads them (MCP tool/schema descriptions + API docs): `gross_amount` on a dividend is the NET cash credited (withheld taxes ride separately; the income report reconstructs gross). Explicitly NOT a field rename — that would be breaking.
- FR-33: Response-size control for token economy: a slim default projection or FIXED field whitelist for `securities_list` so logos/timestamps don't ride along on every listing. Scope lock: `securities_list` ONLY — explicitly no generic field-selection framework across endpoints. Extends FR-15.
- FR-34: Strategy configuration (classifications, target plans, cash target) survives a PP re-import. Decision gate ADR: stable external identity (ISIN-keyed matching at import) vs. strategy-config export/import. Mandatory ADR questions: identity fallback for ISIN-less securities (crypto/watch-only — ISIN is optional and only unique-when-present, so ISIN-only matching silently orphans exactly those positions), and the ISIN-changed case (cross-reference the E17 rename slice). Epic AC: a golden-path round-trip DataCase test (import fixture → attach classification/target/cash-target → re-import mutated fixture → exact-Decimal equality of surviving strategy config). Dependency: E16's journal arming for Targets/Plans completes before E18 write paths land. Touches import idempotency → **risk-tier** (dedicated small PRs, real human review).
- FR-35: Read-only holdings reconciliation against an external position list (preview-style compare, no write-back). Boundary pinned NOW, not deferred to the ADR: the external list arrives ONLY as user-supplied paste/file content — no network acquisition, no credential storage, the external list is never persisted (NFR-4). The reconcile response embeds resolution guidance ("resolve a difference by booking the missing transaction of the correct kind; balance snapshots and unpriced deliveries are last resorts that distort cost basis") so the operating LLM is steered away from the fix-it hammer at the moment of temptation; FR-32's doc story extends the same warning into the `set_balance` and delivery tool descriptions. The decision rides as a SECTION of the FR-34 ADR (one owner decision session, not a separate gate) and must explicitly re-evaluate whether FR-30 plus the established agent reconcile procedure already covers the need — "close as documented procedure, no feature" is an acceptable outcome.

**I. Tax position recording (added 2026-07-25, source: owner design conversation; decision gate ADR-0031)**
- FR-36: The broker's German capital-gains tax block — the loss pots (Aktien / Sonstige), the certified prior-year carry-forward, the Freistellungsauftrag granted/used, the Quellensteuertopf and credited foreign withholding, and the withheld Kapitalertragsteuer / Solidaritätszuschlag / Kirchensteuer — is **recorded** as a dated snapshot per (institution, holder, tax year, as-of), never derived. **The derivation is structurally impossible and the ADR must say so:** Portfolixir folds cost basis as a running average while German taxation mandates strict FIFO, so any multi-tranche position that was partially sold yields a systematically wrong — and invisibly wrong — pot; and Teilfreistellung, Vorabpauschale, chronological allowance consumption, and prior-year carry-forward are not present in transaction data at all. Each recorded snapshot is validated at read time against the closed § 32d Abs. 1 EStG withholding formula `(e − 4q)/(4 + k)` plus the Soli and church-tax ratios, as an **advisory** transcription-error check inside a `max(1.00, 0.05 %)` band that never blocks a save (Teilfreistellung applied at source and mid-year allowance changes legitimately break the identity). **Nothing statutory is hardcoded and nothing personal is assumed:** rates and the Sparer-Pauschbetrag ceilings live in a seeded, operator-editable `tax_parameters` table keyed by `(jurisdiction, tax_year)` — the allowance was 801/1.602 € through 2022 and 1.000/2.000 € from 2023, so a hardcoded ceiling cannot even validate a pre-2023 statement; the taxpayer's own situation lives in an **effective-dated** `tax_profiles` table keyed by `(holder, valid_from)` carrying church-tax liability (**default: not liable**), the rate (8 % in Bavaria and Baden-Württemberg, 9 % elsewhere) and single/joint assessment, so that moving state, marrying, or joining/leaving a church takes effect from a date and never retroactively rewrites what a past statement reconstructs to — the snapshot freezes the resolved rate on its own row. The Freistellungsauftrag is **configured**, not only observed: an `allowance_orders` table per `(holder, institution, tax_year)` records what the taxpayer instructed each bank, which the checks compare against what the bank reports it applied (C7) and against the year's statutory ceiling across all banks (C8). Derived and displayed with its as-of date and staleness: `tax_free_trim_budget = loss_pot_equities + loss_pot_other + (allowance_granted − allowance_used)` (the general pot since ADR-0031's amendment of 2026-12-24) — the volume of realised equity gain still free of Kapitalertragsteuer, which is decision input only and stays inside the ADR-0023 display-only boundary. The `holder` key exists so a second taxpayer's depot can be compared for allowance optimisation. **Deferred to its own gate:** forward projection from the last snapshot and the `tax_bucket` security attribute (`equity`/`other`/`tax_free`) it needs — a projection may never be labelled as a pot balance, only as an estimate with its drift basis stated. Scope lock: no tax-lot/FIFO tracking, no liability computation, nothing filed or transmitted, not tax advice.

**FR-23 sharpened (no new FR):** corporate actions are **ledger events first, wizard second** (reframed 2026-07-18 after stakeholder round table + inversion analysis: a UI wizard is unreachable for the MCP-first operator, and the event representation IS projection semantics). The E17 ADR must decide the event representation (first-class kind vs. composed existing kinds), its projection semantics, and quote-history continuity as APPEND-ONLY adjustment factors (never mutated history — NFR-2), and mandates API/MCP booking + read parity (AR-11) in the acceptance criteria. The guided wizard (split, rename/ISIN change, merger/spin-off) is the subsequent UI layer. Scope lock: splits ONLY in the first ADR slice; rename/ISIN-change (cross-referenced by the FR-34 ADR) and merger/spin-off are follow-on slices. Priority raised from "later" to "next": a split silently distorts every chart and holdings figure, and no delivery pair can compensate for that. The phantom-holdings defect formerly motivating urgency here was a projection bug, not a missing feature — fixed 2026-07-18 (see reconciliation below), NOT part of this feature scope.

**J. Agent-native capabilities (added 2026-08-12, source: product brief 2026-08-12 / identity gate B3.1; the PRD describes these as families in its section 5H, this section is the registry entry)**

Cross-cutting rule for FR-39 through FR-42, FR-47 and FR-48, from the identity gate: **every metric ships with its computation basis in its API and MCP payload** — input series, window, reference series or benchmark where one exists, and the treatment of gaps. This is an acceptance criterion on each of those requirements, not a documentation task: a metric whose basis is unstated cannot be reviewed, because there is nothing to check the implementation against. The existing risk and concentration endpoint is the precedent.

- FR-37: Read ergonomics — per-endpoint **field selection and projections**, **roll-up-only aggregates** that omit the position rows, and **server-side threshold filters** so a caller receives the deviating rows rather than all of them. **Constraint is part of the requirement:** field selection is a validated per-endpoint whitelist — never a passthrough to a query builder, and never an atom created from input (`String.to_existing_atom/1` at the boundary). Generalizes FR-33, whose scope lock confined slim projections to `securities_list`; that lock is superseded for this family and only for it. Acceptance attaches to the agent-side success criteria in the PRD (−70 % response volume on the four heaviest reads, with a field inventory proving nothing load-bearing was cut). Issue #665.
- FR-38: **`?since=` delta reads** — a caller asks what changed since a timestamp or version instead of re-reading full state. The push half (outbound delivery to a configured endpoint) stays gated at B3.7 and must not be scoped into the same story. Issue #666.
- FR-39: **Derived metrics per security** (ladder level (a)): moving averages, realized volatility, drawdown, momentum, distance to extremes.
- FR-40: **Derived metrics per portfolio or view** (ladder level (a)): volatility, risk-adjusted return, maximum drawdown with its window, correlation among the largest positions. Extends the existing risk and concentration endpoint rather than replacing it.
- FR-41: **Contribution analysis** (ladder level (b)): which position produced how much of the return, over a selectable period, scoped to a view.
- FR-42 *(retired 2026-09-23, backlog triage §3.6: sector/region is the classification allocation, factor exposure is out of scope)*: **Exposure decomposition** (ladder level (b)): factor, sector and region exposure. Benchmark comparison is FR-9 and is not restated here. **Boundary against the still-forbidden advanced classifications** (`CONTRIBUTING.md`: splitting one security across categories with partial weights): this requirement *reports* a breakdown from data the catalog already holds. If a decomposition can only be computed by introducing stored partial-weight assignments, it is an advanced classification wearing a report's clothes and needs its own decision — the ladder released the analytics half of the old rule, not the classification half.
- FR-43: **Policy rules as first-class objects** (gate B3.6): type (cap / floor / warning band / protected / budget), scope (category, bucket, security), threshold, severity, validity period, and history so a changed rule is visible after the fact. Caps and floors live today as prose inside scheduled prompts, which is exactly where the observed drift came from. Evaluated server-side into structured findings; a violated rule is the retrievable alarm list, which is the pull half of B3.7. **Needs its own ADR** — it introduces a rules engine whose output drives warnings, and rule history is a data-retention decision.
- FR-44: **Security events as first-class objects** (gate B3.4): security, type, date, timing qualifier, confirmed flag, source, source quality, checked-at, note. **Two boundaries are structural, not technical:** events are tracked for **every security in the catalog, not only held positions** — a purchase candidate with zero holdings is precisely the security whose upcoming dates matter most — and they are **distinct from corporate actions** (ADR-0028, shipped), which are ledger events that change a position; these are calendar facts that book nothing. Sharing a table would be a shortcut that costs later. Manual and agent entry only; *automatic* population is gate B3.3.
- FR-45: **Thesis and conviction as first-class objects**: thesis text, status, conviction tier, invalidation condition, time stop, last reviewed and by whom, with history so a flip is visible afterwards. The free-text `note` field is a better home than a local file but cannot be queried, which is the gap. **Three queries are the acceptance criteria in disguise:** theses unreviewed for 90+ days, positions whose thesis is damaged, and time stops falling due in the next 30 days.
- FR-46: **Predictions as first-class objects**: thesis, stated probability, check date, invalidation, action if right, action if wrong, outcome, resolved-at, resolution note, plus a query for due check dates. **Narrowed by ADR-0055 (gate B4.2, signed by the merge of the Sprint 25 planning PR):** a prediction as a permanent record of one call on one security against a benchmark, with a stated probability from 0.50, a resolution date, its author and the model an agent names, optionally linked to a research-log entry; resolved at read from stored closes in EUR; with a query for due predictions. Thesis and invalidation are reached through the link; action plans and resolution notes stay in the research log (ADR-0055 §9). **Amended by ADR-0055's amendment of 2026-11-05** (the Sprint 25 closing act): a prediction is measured from the security's last close on or before the day it is made, and a fixed-rate benchmark is a fraction up to 1 (`rate:0.02` is 2 % a year).
- FR-47: **Prediction calibration report** (ladder level (c)): hit rate per stated-probability band against the stated probability. Depends on FR-46. Acceptance: available without manual work after ten resolved predictions. This is the honest failure mode the system should have more of — a number that can embarrass its author. **Narrowed by ADR-0055 §4:** a Brier score with its standard error over all resolved predictions from the first resolution on, sharpness beside it, and a hit rate per band shown only above 20 resolved predictions per band, split by author and model; per-source calibration deferred. **Amended by ADR-0055's amendment of 2026-11-05:** a resolved prediction is final, because it stays open until each priced side has a close dated on or after its resolution date, at most 7 days, so a late close cannot move the score.
- FR-48: **Rule evaluation and signal quality** (ladder level (c)): whether the policy rules of FR-43 are producing findings that turn out to matter. Depends on FR-43.
- FR-49: **The position dossier** (idea I7, the owner's answer A of 2026-11-03): one agent read per security, `GET /api/v1/securities/:id/dossier` and its MCP tool, carrying the security's record, its holdings per portfolio and in total, its derived metrics, the newest research-log entries, its upcoming and recent events, its categories and its position targets, each part built by the function its own read uses and carrying that read's computation basis. Its human view is the security page for every part but the targets, whose view is the Classifications page; no new screen. The field list is the Sprint 24 plan's D-2.
- FR-50: **What a sale missed** (idea I18, ladder level (c)): for every sale booking, the sold security's price return in EUR over 1, 3 and 12 months after the sale and to the latest close, beside an optional comparison chosen per request (ADR-0046's fixed rate or flagged benchmark security) and the difference, a span not yet reached or without closes named, never estimated; no verdict. The shape is the Sprint 25 plan's D-3. A third comparison, the trade the sale's money went into with its booked costs, needs its own decision. **Decided by [ADR-0057](../../docs/decisions/0057-what-a-switch-cost-the-purchase-the-money-went-into.md)** (signed by the merge of the Sprint 26 planning PR): the purchases a sale's money went into are found by rule (the buys from the same cash account within 30 days take the proceeds, oldest first), never chosen by hand; per span the kept side beside the switched side, fees inside the difference, the sale's booked taxes apart, price only, before tax, no total; read with `include=reinvestment`. **Amended by ADR-0057's amendment of 2026-11-06** (the Sprint 26 closing act): sales and buys of one day share pro rata, never by booking id, and a refund booked on the sale's day attaches to that day's sales of the security, so a delete and an unchanged rebook cannot move a figure; the taxes are added back at face value, a bias the basis names.
- FR-51: **A privacy mode for showing the screen** (idea I22): one switch per browser hides every figure in a currency and every quantity behind one constant placeholder of a fixed width (look C, the soft bar, picked by the owner on 2026-11-06), masked on the server so the figure is not in the page; percentages, dates, counts and ratios stay; charts in a currency switch to a percent axis. A presentation mode, not a capability: no API or MCP coverage (the Sprint 26 plan's D-4).
- FR-52: **A news layer** (ideas I21 and F12, gate B3.3 for news only): registered feeds fetched, matched to a security by construction or a deterministic alias grammar, clustered into stories and rated by a hand-kept source tier, kept 90 days as a staging area; an outside model labels stories through one closed write; only a story an agent promotes becomes a research note with a headline, an event type and a tone, and only such notes are drawn on the chart. The decision is [ADR-0056](../../docs/decisions/0056-news-layer-fetched-matched-stored-labelled-outside.md) with its amendment of 2026-11-06; built in Sprints 27 and 28. **Amended by ADR-0056's amendments of 2026-11-07** (B1 to B8, signed by the merge of the Sprint 27 planning PR) **and of 2026-11-08** (C1 to C7, the Sprint 27 closing act, adopted by the sprint PR's merge): a primary story is anchored, so no chain of lower-tier items joins two of them, and a merge's survivor is chosen by tier first; `since` reads `scope_at`, the moment an item entered its scope; yield is not answered before promotion exists; the digest counts the stories it hid and defaults to 12 rows; the operator's user agent goes to the SEC only; `err_24h` counts the server's current and previous day. **Amended by ADR-0056's amendment of 2026-11-09** (D1 to D10, the Sprint 28 build, adopted by the sprint PR's merge): a label is replaced in place and checked without a foreign key; the reads follow one prompt version and its active labels; the consumer cursor confirms only what a reader was handed, a truncated answer paged; `news.assign` takes an aggregator item only; a story becomes a note through `notes.append` with its `cluster_id`; two open questions recorded (no suggestion reaches the queue; which prompt version the reads follow). **Built by Sprints 27 and 28** (#1405, #1420).
- FR-53: **A stacked value chart** (idea I23, worked out by the owner on 2026-11-07): the view's value chart split into market-value bands per category of a classification (plus cash and the unclassified remainder) or per security, a category drilled into its securities, sorted by size or by change without flows, colours as the allocation sunburst's, a 100 % stack in the privacy mode (idea board 01, A). The bands sum exactly to the value line. Ladder (b), with its computation basis. Planned for Sprint 27 (plan D-4, D-5); **built by Sprint 27** (#1419). **Amended 2026-11-08** (the owner; Sprint 28 plan amendment D-A2, #1433): in the privacy mode the stack keeps its absolute shape, its axis in percent of the window's first-day total, no amount anywhere; the 100 % stack retires. **Built by Sprint 28** (#1433), with a window that opens at zero or below reading in percent of its first day above zero (#1438).
- FR-54: **Crash rankings** (idea I24, worked out by the owner on 2026-11-07): for a crash window, price only and per security, ranked lists of the securities that fell furthest, rose, and recovered best afterwards, over the whole catalogue or the view's holdings, against the benchmark, in a "Crashes" section on Wealth's Risk tab (idea board 03). A window is detected by a rule (peak to trough of one benchmark's stored closes at 10 % or more) and named by the operator, or made by hand through the API and marked manual. Ladder (a) and (b), with its computation basis, survivorship named. Its decision record is [ADR-0058](../../docs/decisions/0058-crash-windows-detected-by-rule-ranked-by-price.md), signed by the merge of the Sprint 28 planning PR (the rule reads one benchmark the operator chooses in a setting, no default; detected windows derived at read, names keyed to the benchmark and the peak date); **Built by Sprint 29** (#1421, with #1416 as its benchmark prerequisite): the setting `crash_benchmark`, the rule `peak_trough_v1`, names and manual windows (a name without a window made one by its trough, `POST /api/v1/crashes`), losers, winners and rebounders from `WindowReturn`, the universe `held` for „Im Depot“ without a view, full ties by ticker, WKN and currency (ADR-0058, closing-act amendment), and the Crashes section on Wealth's Risk tab. **Extended by Sprint 44** (idea I55; ADR-0058, amendment of 2027-01-01): a second fixed threshold finds dips, falls from 5 % to under 10 %, and a comparison puts up to twenty falls side by side, a row per security with two counts that name their n, over `GET /api/v1/crashes/comparison`, its tool, the Risk tab and the widget „Dips im Vergleich“.
- FR-55: **The running instance's version** (idea I27, worked out by the owner on 2026-11-08): the version the instance was built from — the calendar release tag when the build is exactly at one, else the branch, short commit hash and date, else "unknown", never a guess — at the foot of the sidebar (on a phone, at the bottom of the menu sheet, not in the tab bar), as a link to the release notes on GitHub (a link the operator follows; the app requests nothing), and in a small API read with its MCP tool. **Built by Sprint 28** (#1429): `GET /api/v1/version` and `portfolixir.version`, the release image taking the version as build arguments.
- FR-56: **The stacked chart's filter, and levels through sub-categories** (idea I29, worked out by the owner on 2026-11-08; changes FR-53's drill and the Sprint 27 plan's D-4): a click on a category sets a filter and keeps the level; on „Kategorien“ the filter's direct sub-categories are the bands, each rolled up over its subtree, with one band „‹name› (direkt)“ for the securities held in the category itself; a category without sub-categories stays one band; „Wertpapiere“ keeps the filter and shows its securities; with a filter set, cash and the unclassified remainder leave the chart and „Gesamt“ draws the filtered category's line; **„Nicht zugeordnet“ is a filter too** (the owner, 2026-11-08): a click on its band or legend row filters to the securities without a category in the tree, so „Wertpapiere“ lists what is missing, and the API takes it as `category_id=unclassified` (reconciled 2026-11-10: the API built the key its bands already carry, not `none`); cash and „Sonstige“ stay without a filter (cash is accounts, not securities; „Sonstige“ changes with the window and the sort); the breadcrumb alone shows the depth and leads back one level at a time. **The default level becomes „Kategorien“** (the owner, 2026-11-08: „Gesamt“ should not be the default), with the classification chosen as today (the one the allocation targets use, else the first custom tree, else the built-in asset classes; the owner's suggestion of the asset classes was answered: they are instrument types, so an ETF portfolio would read as one block). The API's `category_id` becomes a filter valid at every level. A band that changes sign is drawn next to the zero line, positive and negative parts apart (#1426). Ladder (b), with its computation basis. **Built by Sprint 28** (#1427, #1426), board 01 redrawn for a two-level tree on its planning PR; the API's default level was already `category`, so the read answers as before.
- FR-57: **The stacked chart's levels in the TTWROR mode** (idea I28, worked out by the owner on 2026-11-08): in „% (TTWROR)“ the level bar and FR-56's filter apply, drawn as one line per band — each band's own time-weighted return over the window, its buys and sells as its own flows (ADR-0051's net flows of a position) — not stacked, because returns do not add up; the view's line bold among them; at most eight lines by value at the window's end, without „Sonstige“, cash and the unclassified remainder; a band that gains value inside the window starts its line at 0 % on that day. A per-band return in the performance walk with its computation basis in the API and MCP payload. Ladder (b). **Built by Sprint 28** (#1428): `scale=ttwror` on the bands read and both tools; a band's inflow counts at the day's start and its outflow at the day's end, dividends are not flows (a price return of the band's market value), and a day whose opening value is not positive adds no return, each stated in the basis.
- FR-58: **A four-year cycle chart for Bitcoin, aligned on its halvings** (idea I12, worked out by the owner on 2026-11-10 over six rounds; idea boards [`ux-design-2026-11-10-idea-i12`](design-language/mockups/ux-design-2026-11-10-idea-i12/README.md), every recommendation adopted): the past halvings read from the block chain itself, over the read-only Esplora REST API (mempool.space, blockstream.info as an independent fallback, or one base URL the operator sets), as confirmed security events of a new kind `halving` with source quality `primary`, and the next one as an unconfirmed window between the last 2,016 blocks' mean block time and the protocol's target, refreshed daily, a source silent for 24 hours shown as stale; a security bound to a registered chain by the operator or an agent, the halving interval a protocol constant (Bitcoin and Bitcoin Cash 210,000 blocks, Litecoin 840,000), never detected. Per halving window, the top and the low are the peak and the trough of the window's maximum drawdown in the stored closes, in the security's own currency, not the highest close, which picks March 2024 over November 2021 in 2020–2024; the intervals halving → top, top → low, low → top, top → top, low → low and low → next halving with days and change and their n (ladder (b)); the next low and the next top each as one **analog band**, the hull of one part per relation (time: the minimum to the maximum of the past intervals; price: from the last cycle's factor to that factor shrunk once more at its last rate on the logarithm), applied to the current anchors, with the overlap of the parts' price ranges marked „beide Wege“, n and both ends always shown, a band's state (open, running, reached, missed) read from the stored closes, and no point forecast; scoring the band rule on past cycles stays level (d). On the screen: a „Zyklen“ toggle on the security chart for a security with at least two confirmed halvings, with the modes „Zeitachse“ and „Ausgerichtet“, the interval table, three line switches („Top ↔ Tief“ on) that continue as cones into their own relation's band, the range „Zyklus“ reaching past today, and a dashboard card that opens it in one click. For the agent: `GET /api/v1/securities/:security_id/cycles` and `portfolixir.securities.cycles`, computed at every read and never stored, with the computation basis in every payload. The stored series holds two complete cycles and one partial one (Yahoo's BTC-USD begins in September 2014), and the view states that count. The decision records are [ADR-0059](../../docs/decisions/0059-chain-source-block-heights-and-times-for-halvings.md) (the chain source, opening gate B3.3 for it, with [ADR-0048's amendment of 2026-11-12](../../docs/decisions/0048-security-events-as-first-class-objects.md), which adds the kind `halving`) and [ADR-0060](../../docs/decisions/0060-halving-cycles-tops-and-lows-by-drawdown-projected-as-a-band.md) (the cycles read, and the scope ladder's analog-band entry), both signed by the merge of the Sprint 29 planning PR; **Built by Sprint 29**, its third stacked PR (#1450): the chain registry and a security's `halving_chain`, the Esplora adapter registered with B2, the chain reader's 6-hour run with its state row and `GET /api/v1/chains` with a throttled refresh, the cycles read and its three tools, the „Zyklen“ chart, the range „Zyklus“, the dashboard card and the form's „Halving-Kette“; a stored tip bounds the next one (ADR-0059 §7, as the closing act found).
- FR-59: **Tops and flops per calendar window** (idea I32, put into Sprint 30 by the owner on 2026-11-15 with the plan's recommendation on its open question): for a view or everything, per to-date window (Tag, Woche, Monat, Quartal, YTD, 1J), two rankings side by side over the same window: each security held at the window's end by its EUR price return from stored closes (`WindowReturn`, as the crash rankings), and each position by its money contribution (ADR-0051, positions sold inside the window included, marked); the highest and the lowest of each, never one name in both halves, ties by ADR-0058 G1's full order; „Tag“ is each security's last close against the one before; derived at every read, never stored, the computation basis in every payload, no verdict key. For the agent: `GET /api/v1/views/:view_id/movers`, `GET /api/v1/movers` and `portfolixir.views.movers`; on the screen, a card „Tops und Flops“ on the Overview (board 04 of the Sprint 30 planning PR). The decision record is [ADR-0061](../../docs/decisions/0061-tops-and-flops-per-calendar-window.md), signed by the merge of the Sprint 30 planning PR; **Built by Sprint 30**, Lane T, the sprint PR #1471 (#1465): `Performance.Movers.read/3` with both rankings, the halves, the unanswered by reason (`zero_contribution` beside `no_valuation`, the closing act's precision) and the basis; the two routes and `portfolixir.views.movers`; the Overview's card „Tops und Flops“ with its window chips kept in the address as `?movers_period=`; ADR-0061 amended 2026-11-19 (the money side's day `D` bounded; §9's `id`; a contribution of exactly 0 in neither half).
- FR-60: **Every function a widget, dashboards composed from widgets** (idea I56, the owner, 2026-11-21, with I35's reorganisation and I47's "the screen is a view"): every user-visible function is a registered widget kind (one existing read, fixed sizes S, W, M, T, L and a full page, its computation basis behind its ⓘ, a compact form for narrow screens); the operator composes dashboards from widgets, stored on the server and journaled, so the agent can compose one too; curated templates ship read-only and are copied to change; one period above every dashboard, remembered per browser, which a widget follows until it pins its own; the available width picks the compact, medium or wide layout, never the device; the menu lists the dashboards, then „Entdecken“, then „Pflege“ (ADR-0022, amendment of 2026-11-21). For the agent: `GET /api/v1/widgets`, `/api/v1/dashboards` (list, get, create or copy a template, replace with `lock_version`, rename, delete with `dry_run`) and `portfolixir.dashboards.list`, `.get`, `.put`, `.delete`. The decision record is [ADR-0062](../../docs/decisions/0062-widgets-and-composed-dashboards.md), signed by the merge of the Sprint 31 planning PR; the boards are `design-language/mockups/ux-design-2026-11-21-idea-i56/` (01 to 06) and `ux-design-2026-11-21-sprint31/01`. **Sprint 31 builds the first slice** (ADR-0062 §12): the Overview's widgets and the four the owner named, the template „Überblick“; the other screens follow screen by screen. **First slice built by Sprint 31** (Lane D, the stacked PR #1486, closes **#1480**): the registry of eleven kinds and `GET /api/v1/widgets`, the stored and journaled dashboards with `lock_version` and their API and MCP tools, the template „Überblick“, the dashboard page at `/` in the compact, medium and wide classes and the short-wide rail, the Overview's cards and Wertentwicklung, Allokation und Drift, Snapshots and Crashes im Vergleich as widgets, one period above every dashboard with pinned widgets, the edit mode, and the menu of Dashboards, Entdecken and Pflege; ADR-0062 §13's deferred asks are #1481 and #1482. **Amended on 2026-11-25** by the Sprint 32 planning PR (ideas I57 to I59 and I61, the owner's review of the first slice; boards `ux-design-2026-11-25-sprint32` 01 to 05): the others make room on a resize or a move, the size „Zeile“ for section widgets and the rule that each size shows more of the same, Wealth's tabs as starter dashboards stored once, the gallery of templates with two themes, a dashboard's own scope, and the period vocabulary with own periods and a quick choice stored on the server (answering #1482); Sprint 32 builds it with Bestände, Allokation & Ziele, Snapshots and Risiko (`sprint-plan-2026-11-25-sprint32.md`). **Second slice built by Sprint 32** (the stacked PRs #1564, merged on 2026-11-26, and #1565, which closes **#1562**): `Portfolixir.Dashboards.Arrange`, so the others make room in the edit mode (with „Rückgängig“) and on `PUT` with `arrange: "push"`; Apple's families S, M, L and XL on rows of a fixed height, and the size „Zeile“; one period vocabulary over all twelve period routes, own periods (`/api/v1/periods`) and the quick choice (`/api/v1/periods/quick`, `portfolixir.periods.put`), pins by reference; a dashboard's own view and its template; the starters stored once at boot; the gallery „Neues Dashboard“ with the themes „Krypto Lover“ and „Rücksetzer“ and three new kinds; one look for every widget on one surface with hairlines, and the widget catalogue in the docs; Bestände, Allokation & Ziele, Snapshots and Risiko as starter dashboards, their 15 section kinds drawn by Wealth's tabs too, 29 kinds in all. Cashflow, Steuer and Prognosen, the heatmap and the trading activity (I60, #1563) follow in the next widget pass; #1567 (no screen renames or deletes a dashboard) is filed. **Extended by Sprint 45** (2027-01-01; ADR-0062's second amendment of that day and ADR-0063): „Cashflow“ is a starter dashboard of five sections (income, deposits & withdrawals, costs, trades, after the sale) over every portfolio, a year opening its twelve months in place; the kinds `monthly_returns` and `trading_activity` (I60) draw the return and the result of every calendar month and what was bought and sold in it; and the pages Wealth and Cashflow are gone, each of their addresses leading to the widget that draws what it named. **Extended by Sprint 46** (2027-01-01; ADR-0062's third amendment of that day; I72): every kind draws its figures by one set of rules (DESIGN.md → Figures), on twelve columns from a dashboard 660 px wide; the falls are a list with names, durations and dates, the Bitcoin cycle and the falls take the size „Zeile“, and the line of key figures is a form of „Kennzahlen“; and a widget is looked at with the operator's own data, in every size, before it is added. The catalogue says what each kind shows, in which size it reads best and what a new item begins with (contract 51).

**The asserted sequencing dependency on FR-43 through FR-46 does not exist — verified against the code 2026-08-12.** The product brief's addendum states that the audit-journal rollout (FR-28) is incomplete (Catalog and FX armed; Portfolios, Classifications, Ledger and Imports unjournaled; MCP write tools blocked behind it) and concludes that #677 is a prerequisite for the knowledge objects. Every part of that premise is false: ADR-0017 carries a "Rollout complete" section; `test/write_actor_test.exs` pins `@grandfathered MapSet.new([])` on a shrink-only list where a stale entry fails the gate; `Journal.record/3` is called from `portfolios.ex`, `classifications.ex`, `ledger.ex` and `imports/applier.ex`; MCP `create`/`update`/`delete` tools ship today; and FX is not armed but deliberately allowlisted as never-journaled market data. The claim is a copy of the superseded 2026-06-18 reconciliation. **FR-43..FR-46 are not blocked by #677**, and #677 needs rescoping or closing — its body repeats the same premise. The requirement underneath survives and is already met: agent-written objects need attribution, and FR-28 supplies it.

**Deliberately excluded from this section:** limit-price suggestions (order preparation rather than allocation guidance; needs an explicit ADR-0023 amendment on its own merits) and estimated per-trade tax (needs a documented method first; ADR-0031 covers *recorded* snapshots and deferred forward projection to its own gate). Both were cut from the rebalancing digest's first version. Ladder level (d), rule backtesting, stays gated.

### NonFunctional Requirements

- NFR-1: Correctness over features — Decimal-only persistence, exact-value tests, invariant meta-tests, quality-gate roadmap are release-blocking.
- NFR-2: Auditability — every number reproducible from immutable inputs; editing allowed, hidden state not; enforced by FR-28.
- NFR-3: AI-agentic development guards — CI gates incl. invisible-Unicode/Trojan-Source rejection (#350); scope changes only via ADR + AGENTS.md amendment.
- NFR-4: Security boundaries — no in-app LLM calls; no trading/payment/order; read-only sync only; API/MCP via local bearer tokens; no secrets in source; web UI unauthenticated by default, authenticated by one variable (`PORTFOLIXIR_UI_PASSWORD`); loopback by default; Host-validated (ADR-0045 answered OQ-8, 2026-09-05).
- NFR-5: Self-hosted operations — docker-compose, PostgreSQL only store, always-on; MCP companion installable separately.
- NFR-6: Single-user tenancy — one instance, one operator; portfolio-scoped filtered views.
- NFR-7: Localization — UI de/en via gettext; repository artifacts in English.
- NFR-8: Performance — interactive views and MCP analytics p95 < 2 s at realistic scale (hundreds of securities, tens of thousands of transactions). Still **aspirational**: no instrument measures it. FR-1's durable derived layer is the structural answer to the felt version of this NFR; it does not supply the missing instrument.
- NFR-9: Mechanical scope backstop — the hard gates **must be** backed by meta-tests in the invariant suite, each removable only in the same PR as its ADR and `AGENTS.md` amendment. *(Entered the PRD on 2026-07-25 via #615 and was missing from this inventory until 2026-08-12; recorded here to close the drift.)* Since the identity gate the guarded set is Phase 3 sync, FR-5 XML intake, the permanent non-goals and the level-(d) backtesting gate, in place of the retired blanket analytics gate — a gate that lifts *partially* is exactly the kind a reader mistakes for lifted entirely. **Unbuilt:** of the three backstops the PRD names, only `mcp_dependency_allowlist_test` (ADR-0002) exists; there is no credential-schema test, no bank-domain-HTTP test and no non-goal test. This is a requirement, not an inventory. Its issue is **#885** (Sprint 16 Lane N, under #420).
- NFR-10: Machine-extracted data is a proposal until confirmed (added 2026-08-12) — anything extracted from an unstructured source carries its source link and a `machine_generated` marker and lands only after a human or an agent confirms it. The preview-then-apply shape the PP import already uses, applied to every future intake path (ADR-0021 PDF extraction, and whatever gates B3.3/B3.4 collect). Standing rule, independent of whether a local model is ever adopted.

### Additional Requirements

(Technical requirements from Architecture that shape stories — D = decision, P = pattern)

- AR-1 (D1): Audit-journal write happens in the SAME DB transaction as the financial write (`Ecto.Multi`), in the context shell; engines never journal. Actor taxonomy: UI session vs. API/MCP token.
- AR-2 (D2/P3/P4): Analytics are pure engines + loaders — engines compute, the shell reads/writes/journals. No Repo/clock/config inside engines.
- AR-3 (D10/P3): Decimal discipline admits a **contained float "island"** for the operations `Decimal` does not have, and **only for those, each one named here**; every boundary converts back to `Decimal` (`Decimal.from_float/1` then `Decimal.round/2` at the analytic's declared scale — 6 in the IRR solver) and nothing float is ever persisted. Each must be encoded as an explicit, tested exception, not a loophole. **Amended 2026-09-19 (ADR-0047 §4):** the requirement said "the single named exception" while the code already had two — `:math.pow/2` in the IRR solver (Newton's method, `irr.ex`) and `:math.pow/2` for the daily compounding factor of a fixed-rate benchmark (ADR-0046, `benchmark.ex:480`). ADR-0047 adds the third and last one for now: `:math.sqrt/1`, for the standard deviation and correlation of FR-39/FR-40. Widening this list needs an ADR; widening it silently is the loophole this requirement exists to prevent. **Amended 2026-11-12 (ADR-0060 §4):** the fourth named operation is `:math.log/1`, for the price side of an analog band (the logarithm of a cycle's factor, stepped once more by `:math.pow/2`, which is already named). Decimals go in, and `Decimal.from_float/1` then `Decimal.round/2` at scale 6 come out, for factors and prices. Nothing float is persisted.
- AR-4 (D6): API/MCP analytics use an additive gap-marker refusal contract (HTTP 200 + explicit gap markers) layered on the existing `Api.V1.JSON` shape — no existing consumer breaks.
- AR-5 (D11): Idempotency-keys table is operational state — NOT journaled, NOT under the P1 journal-allowlist guard.
- AR-6 (D4/D1/D11): Portfolio scoping, actor taxonomy, and idempotency form one write-safety refactor and ride together.
- AR-7 (Invariant gates): meta-tests enforce no-float persistence, MCP dependency allowlist (ADR-0002), context boundaries (web/MCP never touch Repo), `Ledger.Projection.effects/1` no-catch-all, migration immutability, exemplar-existence (routing table stays valid).
- AR-8 (P5): What-if scenario isolation — `scenario_*` tables / overlay responses, strictly never the real ledger.
- AR-9: Gated boundaries `sync/` and `pensions/` are declared planned-but-empty until their scope ADR lands (no premature scaffolding).
- AR-10: No new technology versions introduced anywhere; version truth stays in `mix.lock`/`package-lock.json`/CI. Dependencies only via dedicated update PRs.
- AR-11 (FR-13/FR-14 parity): every new API endpoint requires a matching MCP tool (or an explicit n/a note in the PR).

### UX Design Requirements

**Defined in the living design-language spec, not here** (ADR-0038, 2026-08-05).

Authoritative source:

- [`design-language/EXPERIENCE.md` → Design Rules](design-language/EXPERIENCE.md) — the complete DR1..DR20 index and the full text of every behavioral rule.
- [`design-language/DESIGN.md`](design-language/DESIGN.md) — the full text of the visual rules (DR5 motion, DR8 contrast, DR14 spacing and heading ramp, DR16 selected-state appearance, DR18 width-reserved active states, DR19 native-control appearance).

Until 2026-08-05 this section carried the definitions while the spines carried
the design language, so 33 files — `app.css`, eight LiveViews, ADR-0027/0028/0038
and `test/invariants/css_spacing_scale_test.exs` — cited rule numbers that the
spec they derive from did not own. The rules moved into the spec; this section
became a pointer. Where this pointer and the spec disagree, **the spec wins**.

Changes made when the rules moved, so nobody reads a stale number here:

- **DR2 was rewritten** to the Overview as built (value + change, "Needs
  attention", data quality). The four metric cards confirmed on 2026-06-13 were
  never built, and the rule had contradicted the app since June. **Amended
  2026-09-14** by the owner's pick C2-B of the 2026-09-12 UX review: the
  Overview also carries a four-cell KPI strip (three of the 2026-06-13 metrics
  return under a new shape, plus quote freshness); built by #798. **Amended
  2026-10-01** by pick G1-A of the Sprint 17 design pass (adopted by that
  planning PR's merge; built by #984): a fifth block, "Closed trades", under
  the strip — the five most recently closed round-trips with their result
  and return, "All trades →" to the Trades facet, a basis line saying it
  covers every depot whatever the view. It lists **results, not activity**:
  ADR-0022 §7 dropped "the raw recent-activity feed", and a sale appears
  there for what it realised, never as a booking among bookings.
- **DR4 was rewritten** from "which Soon items are hidden" to "which shipped
  surfaces are reachable only by a path the sidebar does not show".
- **DR5's mechanism note is corrected:** the `@property` count-up it named
  cannot render locale-formatted money (`counter()` yields `250000`, never
  `250.000,00`). An inline LiveView hook drives the count instead.
- **DR10, DR11, DR12 were extended** — one uniform chart-data disclosure with a
  stated purpose; prose is not the fallback for what the design did not solve,
  and the 2026-07-23 impersonal-voice rule is part of DR11 now; DR12
  cross-references the new scroll-container rule.
- **DR15..DR20 are new**, from the 2026-08-05 live-surface survey and design
  critique: every wide block owns its scroller (the verified root cause of
  #560); three selected-state classes; three data-note severities;
  width-reserved active states; native controls inherit the design language;
  pending and settling are different states.

### FR Coverage Map

Each requirement maps to a GitHub issue (the executable story unit — "one issue = one chat = one PR"). The PRD/epics are authoritative; issues track implementation. `shipped` = already in the codebase; `gated` = needs ADR + AGENTS.md amendment first; `future` = later phase, discovery-first.

| Req | Issue(s) | Notes |
|---|---|---|
| FR-1 | — | shipped (ledger projection, ADR-0011) |
| FR-2 | #343 | currency consistency **Sprint 21 planning (2026-10-09):** the **ADR-0015 amendment of 2026-10-09** (risk-tier, signed by the merge of the Sprint 21 planning PR): a closed trade is in its sell's currency, whatever booked its lots — a lot booked in another currency enters through its own stored legs, and a lot without them makes the trade unavailable and never summed (#1198); a new buy or sell priced in a third currency is refused (#1199); the history backfill derives the legs its rates make derivable (#1196). Built in Sprint 21's α **Built by Sprint 21's stacked PR 1 #1318 (2026-11-01 close-out; it merges after the sprint PR #1296):** α1 to α3, ADR-0015's identities 1–6 pinned, each seen failing first, with mutation checks. A closed trade is in one currency; a lot without stored legs makes it unavailable and named, outside the totals; a buy or sell priced in a third currency is refused (#1199); the backfill derives the legs, journaled (#1196; an instance with an earlier cross-currency import runs `mix portfolixir.backfill_settlement_legs` once, or the Trades tab's rate backfill). #1198, #1199 and #1196 close by keyword at #1318's merge **Sprint 22 (2026-11-02 close-out; it merges with the sprint PR #1367):** the **ADR-0015 amendment of 2026-11-01** (risk-tier, signed by the merge of the Sprint 22 planning PR) is built in R10: a cross-currency row stored without its legs is corrected in the currency it is stored in, identity L1 pinned and seen failing first (#1335, with #1337). #1335 and #1337 close by keyword at #1367's merge |
| FR-3 | #344 | rounding-policy ADR (needs-decision) |
| FR-4 | #327, #328, #608, #884 (L2); deferred by ADR-0050 §15: #902–#906 | portfolio switcher; merge/rename/delete. **Design gate: [ADR-0050](../../docs/decisions/0050-lifecycle-merges-under-a-reimport-contract.md)** (lifecycle merges under a post-merge re-import contract, risk-tier), signed by the merge of the Sprint 16 planning PR and built in Sprint 16's Lane L. #608, the security merge, is the same mechanism and carries FR-34's identity ladder across a merge (ADR-0050 §9). The "move between portfolios" clause of FR-4 is out of scope since ADR-0024 made portfolios internal (ADR-0050 §14). **Filed at branch opening (2026-09-24, Sprint 16 Lane Z), all under #417:** #884, the importer half (L2: hash first, retired hashes, lazy account creation, former names), which closes today's rename hazard on its own; and ADR-0050 §15's deferrals, each needing a decision — #902 (a tombstone for a source that research notes or rule versions name), #903 (generalized identifier aliases with remembered security remaps, for ISIN-less merges), #904 (a fail-closed probe for account identities the database never saw), #905 (one-to-one matching on the pre-import #533 layer) and #906 (unmerge). The sixth deferral, merger and spin-off, is #907 on FR-23's row. **Shipped 2026-09-29 (Sprint 16, PR #914, fast-forwarded onto `main` at `daeab17`)**: L1 (merge records and retired import hashes, append-only and journal-armed; a disposition for every foreign key onto accounts, depots and securities; hardened deletes answering 409 with the reference and a remedy, or 409 with nothing deleted when they lose a race; identity freezes), L2 (#884, the re-import contract with former names behind one name guard), L3 (cash and depot merge under a plan digest, Decimal-exact), L4 (#608, the security merge carrying FR-34's identity ladder) and L5 (the screens on picks G1–G4, G4b and G13.1). #884 and #608 closed by keyword. **#328 stays open under `needs-uat`**: its API, MCP and screen shipped and the UAT persona ran its five-step plan on the synthetic seed; the owner's run on real data is the remaining step. **Agent-first, due in Sprint 17:** the merge-record list view for `GET /api/v1/merges` (ADR-0050 §12). **Shipped 2026-10-02 (Sprint 17 PR γ, #1035, `main` at `e06bd4fd`)**: the list at the end of Accounts & depots (pick G2-A), every kind in one collapsed read-only list with each result's counts per table, the survivor's date and a security's basis line linking its entry; `deleted_by_reason` added to the read. The deadline is met. **Sprint 20 (2026-10-09):** of ADR-0050 §15's deferrals, **#904 is built** by the sprint PR #1184 (see FR-6) and closed by its keyword, and #902, #903, #905 and #906 were closed as not planned at the planning merge (the plan's D-4), each with what reopens it. The stacked PR #1215 carries ADR-0050's amendment of 2026-10-08 (§7 keeps the three merge refusals by name; #972), and closes #1159 and #1167 (a merge record names its ISIN and collapse choices only where it made one, and an adopted ISIN once) and #1152 (pickers group twins by how names print, the guard staying exact) |
| FR-5 | #333 | XML import **gated**; CSV/JSON shipped. **#333 closed 2026-09-23** by the backlog triage (§3.4, adopted by the Sprint 15 planning PR): classifications are Portfolixir-owned and survive a re-import (E18), quote history has an API (`PUT /api/v1/securities/:security_id/quotes`), master data is maintained here; XML intake stays forbidden by the hard rule **#1076 (Sprint 19 planning, 2026-10-04):** the CSV path booked Portfolio Performance's gross `Betrag` as the cash. **Design gate: [ADR-0053](../../docs/decisions/0053-a-pp-csv-books-its-gesamtpreis.md)** (risk-tier, signed by the merge of the Sprint 19 planning PR): a row with a `Gesamtpreis` books it, checked to the cent; a converter-written row (empty `Gesamtpreis`) books its `Betrag` as before; the content hash keeps reading `Betrag`, so a re-drop books nothing (FR-6 holds); bookings made under the old reading are corrected by a separate, journaled confirm fed by a re-dropped PP CSV. Built in Sprint 19's PR α. **Built 2026-10-06 by PR α #1100** (§1–§5, §7, §8; K1–K6 pinned, each seen failing first, with mutation checks): a PP CSV row books its `Gesamtpreis`, the hash keeps reading `Betrag`, and every stored hash is byte-identical. **§6, the correction, was cut** by the owner's answer "JSON" to the plan's D-2, so it stays decided and unbuilt; the handbooks say that a PP CSV imported before 2026.10.10 keeps PP's gross value as its cash. ADR-0053's two deferrals are #1097 and #1098. **Sprint 20 planning (2026-10-07):** #1098 is confirmed against PP's source — the JSON path books a split-off negative tax twice, and a converter CSV with a negative Steuern does the same. The **ADR-0053 amendment of 2026-10-07** (risk-tier, signed by the merge of the Sprint 20 planning PR) books the cash cell minus the refund in every format, derives a JSON price from the gross, keeps every stored hash, refuses a credit row that nets to nothing (#1118), and builds §6's correction for JSON and converter files (K9–K15), in Sprint 20's PR α. #1097 closes as not planned (the plan's D-4). **Built 2026-10-09 by the sprint PR #1184** (α A1 and A2; K9–K15 pinned, each seen failing first, with mutation checks): a row with a split-off tax refund books its cash cell less the refund on a credit, plus it on a debit, in every format; a JSON trade is priced from its gross value with signed taxes; the content hash keeps reading the file's amount and the price derived before; a credit that would book 0 or less is a preview row error in both parsers. **§6, the correction, is built**: a re-dropped PP CSV, converter CSV or JSON whose rows hit stored hashes with a different cash lists them under a confirm of its own, which writes through `Ledger.update_transaction/3` with the journal's before-image. It finds bookings by content hash only, so a re-export whose hashed fields drifted is not listed (#1205, needs-decision). #1098 and #1118 closed by keyword. The other open decisions on this surface: #1188, #1193 and #1194 **Sprint 21 planning (2026-10-09):** the **ADR-0053 amendment of 2026-10-09** (risk-tier; A8–A12, K16–K26): a refund the row's own cash leg cannot carry is a row error in both parsers (#1188), a negative FEE unit in a JSON file is one (#1177's fee half; its two PP types stay open), and the correction lists a stored refusal without a confirm (#1193), names a booking edited since its import (#1194) and matches a drifted re-export by its figures (#1205). Built in Sprint 21's α **Built by Sprint 21's stacked PR 1 #1318 (2026-11-01 close-out):** α5 and α7, A8–A12 and K16–K26 pinned, each seen failing first, with mutation checks. A refund the row's cash leg cannot carry is a row error in both parsers, and so is a negative FEE unit in a JSON file; the correction lists a stored refusal without a confirm, names a booking edited by hand and keeps it, and matches a drifted re-export by its figures with a confirm. Every stored hash stays byte-identical. #1188, #1193, #1194, #1205 and #1197 (the correction's balance claim) close by keyword at #1318's merge; #1177 stays open, `needs-decision`, for its two PP types. Whether a booking made by hand may be corrected by a figure match is the owner's question on #1318 (decision 1) **Sprint 23 (2026-11-03 close-out; merged with the sprint PR #1377, release 2026.11.6):** the **ADR-0053 amendment of 2026-11-02** (risk-tier, answer (b) of #1371, signed by the merge of the Sprint 23 planning PR) is built in R2: an edit of a stored-cash trade's quantity, price, fees or taxes states the cash, checked against §2 (`PATCH /api/v1/transactions/:id` answers 422 without it; the drawer prefills it), and the rows edited before are listed by the read-only check `GET /api/v1/transactions/cash_mismatch`, never rewritten; the identity, 806.00 stored against 816.00 derived, pinned at the API and in the drawer, seen failing first. R1 adds ADR-0053's dated note for the CSV row: an unreadable time is a named row error at preview, and every time read before keeps its hash (#1370). #1370 and #1371 closed by #1377's keywords |
| FR-6 | — | shipped (preview/idempotent/atomic). **Sprint 20 planning (2026-10-07):** the **ADR-0050 amendment of 2026-10-07** (risk-tier) builds §2's deferred fail-closed probe (#904): a file name with no hash hit in a file that otherwise overlaps the stored history gets no prefill, so a Portfolio Performance-side rename can no longer book an account's history twice behind one default; built in Sprint 20's PR α. **Built 2026-10-09 by the sprint PR #1184** (α A3; P1–P5 pinned, with mutation checks): a file's cash-account or depot name none of whose rows hits a stored hash (live or retired), while another name of the file does, gets no prefill and Apply waits; mapped onto its old account, the drop books nothing and remembers the name. It is a preview rule only: no hash, key or apply condition changes. #904 closed by keyword. Open: #1195 (needs-decision), the probe asking on every re-drop when the rows' hashes drifted **Sprint 21 planning (2026-10-09):** the **ADR-0050 amendment of 2026-10-09** (risk-tier): the probe releases a name whose rows the dry run finds all booked on its resolution, and withholds until then; a former name alone counts for nothing (#1195). Built in Sprint 21's α **Built by Sprint 21's stacked PR 1 #1318 (2026-11-01 close-out):** α8 and α9, P6–P10 pinned, each seen failing first, with mutation checks: the probe releases a name the dry run finds all booked and withholds until it answers; a former name alone counts for nothing; the dry run itself is read-only and lock-free (H53, with the ISIN write locks taken once, #1287). #1195 closes by keyword at #1318's merge. Open: #1313 (`Decide:`), a file imported into another portfolio is not recognised by the Imports page, which books into the default portfolio **Sprint 22 (2026-11-02 close-out; it merges with the sprint PR #1367):** the **ADR-0050 amendment of 2026-11-01** (risk-tier, Q2=A) is built in R4: the preview reads the content hashes of every portfolio, names a row already imported into another portfolio and holds it back by default, identities X1 to X3 pinned and seen failing first. #1313 closes by keyword at #1367's merge |
| FR-7 | #326 | import gaps surfaced (logos) |
| FR-8 | #316, #577, #563, #568 (ADR-0034) | IRR; TTWROR shipped. **#577 shipped 2026-08-04** — TTWROR/IRR for a bucket view now cover the deduplicated account union across all portfolios, so the header total and the return always speak about the same accounts; the multi-portfolio scope disclaimer is gone. **#563 shipped** — previous-year/any-year and custom from-to periods, pure re-chains. #568 (net invested, wealth multiple, XIRR) has its design note in ADR-0034 but is **not implemented**. **Sprint 11 Lane X (PR #810, merged 2026-09-15; #779 and #610 closed; D-3, risk-tier):** a priced delivery enters F_d and the lot queue at its booked price and seeds an unpriced security's price, a retired security's stale quote is not a measurement (its next own trade restates the basis), `price_date` per position and `stale_priced_count` on the valuation with the Wealth page naming the holdings to retire; ADR-0010 amended 2026-09-15, registry computation version 3 |
| FR-9 | #572 (ADR-0046) | **Shipped 2026-09-15 (Sprint 11 Lane B, PR #810; #572 closed)** — ADR-0046 executed as signed (gate Accepted 2026-09-07 by the merge of PR #780): two benchmark kinds (a fixed effective annual rate compounding daily Act/365, or an `is_benchmark` security through the existing sync — OQ-3 answered: no new quote source), two comparisons ("bought once" rebased next to TTWROR, "savings plan" replay of ADR-0034 §1's flows with an end-value delta, two IRRs and the period MWR pair), portfolio-wide and per view, on `GET /portfolios/:id/performance/benchmark` and `GET /views/:id/performance/benchmark` with their MCP tools first and the Wealth page's picker, overlays and comparison block in the same batch (DE and EN). The three identities of ADR-0046 are pinned by exact-Decimal tests; the computation basis is in the payload (metric-basis rule). **Ungated 2026-08-12** — the scope ladder released it as level (b). Deferred by ADR-0046 §6: a dated CPI table, the after-tax dimension (OQ-9), a stored per-view default **Sprint 24** (2026-11-05 close-out; #1388, B1 and B2, closes #1387): every comparison carries `costs_paid`, the fees and taxes the real portfolio booked in the comparison's window and scope by the cost facet's series rule, never subtracted from the gap (ADR-0046, amended 2026-11-04), and Wealth's Performance block states it once under the rows |
| FR-10 | #331 | income report |
| FR-11 | #318, #329, #335, #334, #709 (ADR-0040), #712 (ADR-0041); #1485 (S1 candidate, older, `needs-decision`, filed by Sprint 31 under #416) | target hints, exclude flag, cash basis, classification view. **#709 shipped 2026-08-19 (Sprint 7, PR #716)** — a target plan states its unallocated remainder explicitly and drift is measured against the allocated portion (ADR-0040); the payload names its `drift_basis`. **#712 shipped 2026-08-19 (Sprint 7, PR #716)** — the per-category money-weighted result (ADR-0041 slice one), on the classifications tree, the API and MCP; a statement about the *current composition*, underivable rows excluded and named. **Sprint 31's money lens** filed **#1485**: a plan whose targets sit only on subcategories under an untargeted parent is renormalised by the top-level sum alone, so its drift and its display-only arithmetic overstate; the recommended answer amends ADR-0040 §2 |
| FR-12 | ADR-0023 | **partially landed** — display-only rebalancing hints (per-position drift share + indicative buy/sell quantity) shipped with the drift drill-down; the guidance-vs-action boundary is drawn in ADR-0023 + AGENTS.md. Ranked both-directions cash guidance remains open |
| FR-13 | #349 | analytics over API/MCP |
| FR-14 | **#355** | MCP data maintenance (new) |
| FR-15 | #355, #349 | LLM tool-choice descriptions |
| FR-16 | — | convention (API/MCP parity, PR review) |
| FR-17–21 | — | **gated** (Phase 3 sync, B3.3). The former tracker #320 is **closed 2026-09-23** as superseded item by item (backlog triage §3.2); the external-agent route (read-only tooling outside the app, booking through MCP) is the working answer and keeps credentials out of the product |
| FR-22 | #330 | bonds (Phase 4, discovery-first) |
| FR-23 | #338 (#588–#591); follow-on #907 | corporate actions — ADR-0028 accepted 2026-07-19; #338 repurposed as the E17 tracker. #588–#591 shipped; #338 closed 2026-07-31. **Follow-on filed 2026-09-24 (Sprint 16 branch opening) as #907**, needing a decision: merger and spin-off as ledger events with a ratio, ADR-0028 §4's follow-on, which ADR-0050 §15 deferred because they are not an identity repair. It has no parent, because the tracker that held the question (#338) is closed |
| FR-24, FR-25 | #340 | pension modeling (Phase 4, parked/discovery) |
| FR-26 | — | **future** (Phase 5 retirement projection). **Outside the scope ladder** — it projects forward rather than reporting the past, so the 2026-08-12 gate neither released nor gated it; open as PRD OQ-13. Not blocking: no issue, Phase 5 not started |
| FR-27 | #332 | what-if simulator. **Still gated after 2026-08-12**, on new grounds: blind-follow backtesting is ladder level (d), which is out for now and reopens after the policy-rules work (gate B3.6). OQ-11 (quotes for never-held securities) remains an independent blocker underneath | **Retired 2026-09-23** by the backlog triage (§3.3, adopted by the Sprint 15 planning PR): its differentiating half is ladder level (d) and its simple half is answered by ADR-0027's snapshot counterfactual and ADR-0046's benchmark; #332 closed by hand. A future simulator needs a new gate |
| FR-28 | **#353** | audit journal (new) **The human view landed in Sprint 23** (2026-11-03 close-out; the stacked PR #1379's V3, idea U2): the audit journal page `/journal`, newest first, with the actor, the entity linked, the change with its before and after in a fold, filters by entity type and actor, paged like the API (board `ux-design-2026-11-02-sprint23/03`, variant A). The journal read had been agent-only since before Sprint 19. Open: #1378 (S2), a `delete` entry's `after` repeats the deleted record, which needs an ADR-0017 amendment **Sprint 24** (2026-11-05 close-out; #1388): a delete's `after` is null for every writer from the release that ships it (ADR-0017, amended 2026-11-04; J1, closes #1378), and the read, its MCP tool and the page take `since=` (I16, J2 and J3): the paged delta, oldest first with a cursor on the API, newest first within the cut on the page, so entries past the newest 1000 are reachable |
| FR-29 | #354 | **rescoped 2026-07-22**: documented `pg_dump` backup/restore only; PP export dropped. **The procedure shipped 2026-09-24 (Sprint 15, PR #867)**: backup, restore and the restore check in `docs/home-deployment.md` (EN/DE), verified end to end with Docker on the demo seed. #354 stays open under `needs-uat` for the owner's restore on the real instance |
| NFR-1 | #347, #348, #314, #344 | correctness suites + gates. **#314 closes with Sprint 20's stacked PR #1215** (γ C7): Credo's complexity ceiling 13 → 12, `map_asset_class/2` a table with its 38 cases pinned first |
| NFR-2 | #353 | auditability = audit journal |
| NFR-3 | #346, #347, #350 | AI-agentic guards |
| NFR-4–6 | **#757** (E21 tracker; #758–#772), gate **ADR-0045** Accepted 2026-09-05 | foundational (security, self-hosted, single-user). **NFR-4's perimeter shipped with E21** (Sprint 10, PR #773 merged 2026-09-06, #758–#771 closed): Host guard answering 421, loopback by default with a startup warning, session cookie attributes and derived salts, opt-in `PHX_FORCE_SSL`, a production release image with no secret defaults, the deny-by-default URL policy and bounded HTTP client on every outbound fetch, constant-time token comparison with a per-source throttle, system-set provenance, and the optional built-in UI authentication of ADR-0045 (OQ-8 answered). **The family closed with Sprint 11 (PR #810, merged 2026-09-15):** #772 (Bandit serves the endpoint, cowlib and its three advisories out of the tree, the Hex pin gone from CI, every Action pinned to a SHA), #382 (the per-request CSP nonce, no inline handler left, `force_ssl` off by default and opt-in through `PHX_FORCE_SSL` — D-2 — so Sobelow runs with no ignore) and #776 (`limit` on the nine remaining collection reads and their MCP tools; the journal read's own parser is #811). Nothing in the family stays open. **Sprint 20's stacked PR #1215 (γ C3, C4):** the API's and the companion's bearer checks compare a token before its source's lock while every configured token meets the 32-byte floor, so a correct token passes a locked source and a wrong one still counts (#974, plan D-11, ADR-0045 §1's note of 2026-10-08); the companion compares a browser's Origin whole (#956) and binds an IPv6 or an empty host safely (#1137); [ADR-0054](../../docs/decisions/0054-the-agents-surface-one-authority-named-principals-escaped-text.md) records the agent-surface posture and supersedes the architecture's D4. One decision is open in the family again: #1202 (the token floor checks length only) |
| NFR-7 | #313 | localization / docs site |
| NFR-8 | #562 (ADR-0032), #619 (ADR-0035) | cross-cutting perf; watch in perf-sensitive stories. ADR-0032 accepted 2026-07-29 — the daily TTWROR walk is memoized in volatile memory with warm-up, targeted invalidation and a labelled stale-serve. **#619 shipped 2026-08-04** (ADR-0035): the redundancy was removed rather than cached — market data is preloaded once per read and threaded through every valuation and allocation, replacing six re-derivations and hundreds of per-row lookups. Measured A/B: the warm dashboard block 1,105 ms → 265 ms and 2,614 → 115 queries, output identical. Nothing is memoized by this change; ADR-0032's memo is untouched |
| UX-DR1–20 | **#356** (tracker) + #414, #672 open, plus #701–#704, #707 filed 2026-08-15; #412, #491, #560, #565, #566 shipped | UX/a11y tracker. Rules are defined in `design-language/EXPERIENCE.md` and `DESIGN.md`, not in this document (ADR-0038). **Sprint 7 (PR #716, merged 2026-08-19) closed #414, #672, #701–#704, #706 and #707**; the 2026-08-18 design engagement filed #717–#721 and #723, and the Sprint-7 walkthrough filed #729 and #730 — all attach here. **Sprint 8 (PR #735, merged 2026-08-22) closed all eight** (#717–#721, #723, #729, #730) and added UX-DR25 (an excluded row is named where the total is read) and UX-DR26 (a deliberate limit is stated on the surface that lacks it) to the living spec. #336, #337, #339, #319 and #606 are closed. **#606 shipped 2026-08-04** — the impersonal microcopy voice rule, applied retroactively to all pre-rule UI strings and the EN/DE docs, and now part of DR11 rather than only an agent rule. DR15–DR20 were added by the 2026-08-05 design session; the alignment stories are cut from the spec. **Sprint 12 (PR #813, rebase-merged 2026-09-15, `main` at `5ea57ea3`) shipped the second E11 alignment pass and closed all twenty-two of its issues, #784–#805 contiguous** — cut from the 2026-09-12 whole-surface review (`planning-artifacts/ux-review-2026-09-12.md`), which filed #784–#808 with #809 following on 2026-09-14, across Lanes F (defect sweep), N (data notes and freshness), S (Tax, Snapshots, Views, sunburst, income chart), K (Wealth KPI band, Overview strip), P (phone rows, filter sheet), T (booking drawer) and D (detail pane, tree rows, custom range). UX-DR27 (phone list rows) was added by the 2026-09-12 spine amendment and UX-DR2 amended 2026-09-14 for the Overview strip (#798-B); `DESIGN.md` names all eight owner picks (C1-A, C2-B, C3-A, C4-B, C5-A, C6-C, C7-A, C8-A). **Still open under #356:** #806, #807, #808, #809 (Sprint 13 candidates declared by D-3 before the batch started) and the closing act's three findings #815 (the `/classifications` index is a bare bullet list), #816 (the transaction history needs the phone filter sheet the securities list got) and #817 (the detail pane's tab row is held to none of the D6 shipped form). **E11 CLOSED 2026-09-19 (Sprint 13, PR #832, `main` at `6e7de6ef`)**: all six shipped — #806 (the bucket cell saying what a set applies to, variant A), #807 (the Realized-gains facet as the Trades view), #808 (the Classifications index as rows), #809 (edit a booking from the history), #816 (the history's filter sheet under 560 px) and #817 (the tab row on the D6 form, now measured by `test/browser/page_layout_test.exs`) — with #815 closed by hand as #808's duplicate and **tracker #356 closed with the evidence**. The design-critic review of this batch added `bucket-list`, `bucket-cell`, `security-metric-grid`, `security-events-tab` and `due-card` to DESIGN.md and restated the D6 tab-row paragraph as a rule. Its findings that fell outside the PR's scope are filed rather than widened: #833 (`.num` has no generic rule), #834 (the kebab's focus ring and coarse-pointer floor), #835 (two column-picker treatments), #836 (`aria-pressed`/`aria-expanded` as bare booleans), #837 (the tablist's roving tabindex) and #842 (the `+N` chip's `title`). **E11 does not reopen** — further UX work is held against the living spec by the standing design-critic gate (ADR-0038), not by a tracker. **The Sprint 16 design pass's Scope Lock observations** (`ux-design-2026-09-24-sprint16.md` Part 13) were filed at branch opening (2026-09-24) without a parent, since no open tracker holds UI debt, and no Sprint 16 lane schedules them: #908 (light-mode link text below `DESIGN.md`'s contrast bar, with the contrast table to re-check), #909 (the German summary-card label on the import result runs past its card), #910 (the rule dialog's version list numbers each entry twice), #911 (Allocation → Positions: the pinned column does not pin, the basis line has no style, the drift ⓘ omits the allocated portion), #912 (deleting a split has no screen, the missing human view of an existing API and MCP capability) and #913 (the history's split-ratio cell sits left in a right-aligned column without `.num`) |
| FR-30 | #582 | ISIN/WKN in holdings payloads (E6 DX batch, story 2) |
| FR-31 | #581 | MCP create: all 13 kinds, deliveries + price guard in AC (E6 DX batch, story 1) |
| FR-32 | #583 | booking-semantics docs incl. fix-it-hammer warnings (E6 DX batch, story 3) |
| FR-33 | #584 | slim `securities_list` projection, scope-locked (E6 DX batch, story 4) |
| FR-34 | #600, #601 | ADR-0029 accepted 2026-07-22 — identity ladder + alias record, risk-tier |
| FR-35 | #602 | ADR-0029 §6 verdict: build the read-only reconcile endpoint |
| FR-36 | #612 (gate), #621–#625 | recorded tax-statement snapshots — ADR-0031 accepted 2026-07-25. Stories 19.2–19.6 shipped: configuration layer, snapshot table, consistency engine, API/MCP parity, entry surface + EN/DE docs. Forward projection and `tax_bucket` (19.7) are deferred behind a separate gate |
| FR-37 | #665 | read ergonomics — sparse fieldsets, roll-up-only aggregates, server-side threshold filters. **Shipped 2026-08-14 (Sprint 6, PR #688)** with the −70 % volume cut pinned by test. Supersedes FR-33's scope lock for this family only. Human-view status after Sprint 7 (PR #716): the **threshold half is discharged** — drift-threshold chips on the allocation table share one predicate (`Allocation.drift_at_least?/2`) with the API's `min_drift=`; the **roll-up half is discharged by #712** (shipped). The last obligation — the `fields=` column picker on the transactions and holdings lists (#732) — **shipped 2026-08-22 (Sprint 8, PR #735)**: key-scoped pickers on both tables, `fields=` on `GET /api/v1/securities` and the MCP tool, a sparse fieldset superseding `projection`. FR-37 is fully discharged in both directions on the endpoints it reached — and the 2026-08-27 agent round found that it did not reach all of them: `views.valuation` takes no `include_positions` in either half, and `targets.list_positions` has no threshold filter (**#740**). The requirement is done; its surface is not, which is the same shape as the human-view debt on a second axis. **#740 shipped 2026-09-03 (Sprint 9, PR #754)**: `include_positions` on `GET /views/:id/valuation` and `min_drift` on `GET /portfolios/:id/position_targets`, both halves, through one parser and the allocation's own drift predicate; the close-out's surface check names every endpoint of both families as carrying its parameter. FR-37 is discharged on every read it applies to |
| FR-38 | #666 | `?since=` delta reads. **Shipped 2026-08-14 (Sprint 6, PR #688)**, pull-only with the B3.7 boundary pinned by test; the push half stays gated at B3.7. The human view (#731) **shipped 2026-08-22 (Sprint 8, PR #735)**: `?since=` on the transactions and securities lists with one-tap windows, sharing the API's own `SinceParam`, the deletions clause stated on the surface. FR-38's pull half is discharged in both directions; the push half stays gated at B3.7. **Scheduled Sprint 14 as #830** (2026-09-19 agent round, the parameter's surface rather than the parameter): the plan's D-5 splits the complaint into three shapes and only one of them is this parameter's. `?since=` is a **row delta** over `updated_at`, so it extends to the row-collection reads a scheduled run polls. It does **not** extend to the **derived projections** — valuation, allocation, performance, risk have no rows, and "has this changed since I last read it" is a basis-version question ADR-0039's `DataVersion.portfolio_basis/1` already answers internally, so exposing it is a conditional-read decision, filed rather than built. And it must **not** extend to the **time-derived queues** (`/notes/unreviewed`, `/notes/expiring`, `/notes/uncorroborated`, `/events/upcoming`, `/events/stale`, `/events/unconfirmed`), whose membership changes because time passes with no row changing: a `?since=` there would silently drop the note that became unreviewed overnight without being touched. The close-out's surface check names all three sets — the same shape as Sprint 13's deliberate absence of `days=` from `/events/unconfirmed`. **In the Sprint 14 batch (2026-09-23, PR #846):** #830 carries `?since=` on the per-security notes read (cut on `inserted_at`, the log being append-only), the per-security events read, and the targets and position-targets reads (a row counts as changed when it **or its plan** changed, so a plan activation is not missed); the six time-derived queues deliberately ignore it; the derived projections' conditional read is **filed as #849** (needs a decision). The configuration collections, quotes and the journal are named in the close-out's surface sentence with their reasons. **#830 shipped 2026-09-23 (Sprint 14, PR #846, `main` at `c0746222`)** in exactly that scope; the close-out's surface sentence names the family in full (sprint-status.yaml, Sprint 14 entry) |
| FR-39, FR-40 | #821 (tracker), #823, #824, #825, #838, #847, #848; mechanism: #710, #711 | derived metrics per security / per view (ladder (a)). **Ungated by the ladder**, no issue yet — depended on the derived-value ADR (gate B3.2) for where the values live; ADR-0039 accepted 2026-08-12 supplies that home, and **the mechanism landed 2026-08-14 (C1–C5, Sprint 6, PR #688)** — these are issue-ready now. **#710 and #711 shipped 2026-08-19 (Sprint 7, PR #716)** — the refresh now runs on the invalidating write, coalesced (one refresh per basis on an import, mutation-verified), and the cross-portfolio walk is activated `:durable` on measured figures (recorded in ADR-0039). These were the mechanism, not the metrics. **The decision landed 2026-09-19: [ADR-0047](../../docs/decisions/0047-derived-metrics-per-security-and-per-view.md), signed by the merge of the Sprint 13 planning PR** — two input series that are never mixed (a security's split-adjusted closes in its own currency; the portfolio's daily valuation walk in the base currency), the portfolio figures read off the TTWROR chain's flow-adjusted factors so an external flow cannot read as a return, a gap producing no observation rather than a zero, a stated minimum below which a metric refuses with a gap marker, the float island widened by exactly `:math.sqrt/1` (AR-3 amended in the same PR), and no signal, rating or action in either payload (pinned by a key-set meta-test). The metrics are E22 and are scheduled as Sprint 13's Lane A; **the story issues were filed at branch opening, after the signature**: #823 (the per-security engine, its `GET /api/v1/securities/:security_id/metrics` read and `portfolixir.securities.metrics`), #824 (the human view on the chart tab, design pick D1-A) and #825 (the per-security invalidation basis of §8, filed and not built). **Lane A2 — the portfolio and view figures — moved to Sprint 14 by the plan's D-7**, together with identity I1, to make room for the security-events lane; ADR-0047 stays signed whole and only the build order moved. **Lane A1 shipped 2026-09-19 (Sprint 13, PR #832, rebase-merged, `main` at `6e7de6ef`)**: `Portfolixir.Engines.PriceMetrics` as a pure engine over an injected close series, its shell `Catalog.SecurityMetrics` loading the split-adjusted series in the security's own currency, `GET /api/v1/securities/:security_id/metrics`, `portfolixir.securities.metrics` and the metric strip under the price chart (#823, #824 closed). Identities I2, I5, I6 and I7 are pinned by tests; the risk-tier pass found **two of them unpinned when it started** — I2's *at scale 6* clause (the helper compared with `Decimal.equal?/2`, which ignores scale) and the I6 meta-test's blind spot (it deleted `computation_basis` before walking, although it collects keys and never values) — both mutation-verified red, then fixed. **§6 was amended in the same batch** on the owner's decision of 2026-09-19 (#838): a computed metric carries the span it measured, a refused one carries what it had and, as `required`, what it needed, with `window` `null` where the metric is defined over a count of closes. The wording is adopted; the payload half rides A2. **Still open under E22:** Lane A2 with I1 and I4's portfolio half, #825, and #838's payload half. **Sprint 14 (planned 2026-09-20) closes E22** on Lane A2 with #838 and #825, and its plan's **D-2 corrects §9 against the code**: the record places the portfolio figures "on the Wealth risk surface" and **there is none**. `Portfolixir.Portfolios.Risk` is referenced by `risk_controller.ex`, the route and `mix portfolixir.derived.measure`, and by nothing in `lib/portfolixir_web/live/**`; the only strings naming concentration, HHI or a cap violation are `risk.ex`'s moduledoc and `json.ex`'s basis prose, neither of them UI copy. So FR-8/FR-9/FR-10's concentration lens has been **agent-only since it shipped** — which predates the two-way coverage rule of 2026-08-12, so no deadline was ever missed and nothing is in breach; it is the older debt the rule exists to stop accumulating, sitting under an ADR clause that assumed it had been paid. The plan's recommended option **A** is a sixth Wealth tab carrying the existing lens together with A1's four figures (the area tab row already carries the D6 scroll-snap form #817 copied from, so a sixth tab costs a list entry); B leaves the lens agent-only, C defers both with the coverage deadline recorded. The design pass for that surface runs at branch opening, before the view is built. **Sprint 14's story issues, filed at branch opening (2026-09-23, Lane Z):** #847 (the portfolio and view figures on the risk read, I1/I3/I4/I7, A3 riding it) and #848 (the human view: design pick **E1-A**, a sixth Wealth tab "Risk" carrying the concentration lens and the four figures). #838 and #825 keep their numbers and ride the same batch. **Shipped 2026-09-23 (Sprint 14, PR #846, rebase-merged, `main` at `c0746222`) — E22 DONE; FR-39 and FR-40 are discharged in both directions.** #847: volatility, max drawdown and risk-adjusted return over 30d/90d/365d on the one risk read, over the TTWROR chain's flow-adjusted factors (each factor rounded at 15 places so Decimal division residue is not a return), `risk_free_rate=` defaulting to 0, and the Top-N correlation matrix converted to the base currency first; `portfolio_metrics` registered at `:request` under the portfolio basis. #838: `required` on every metric of both payloads in both states. #848: the Wealth **Risk** tab (E1-A) — the concentration lens's first human view together with the four figures. #825: `DataVersion.security_basis/1`, with `security_metrics` left at `:none` and the C3 measurement available, not taken. I1, I3, I4 and I7 are pinned end to end and were mutation-verified by the lane and again by the closing act's correctness hunter, which also found I1 broken through currency conversion (residue) and fixed it on the branch. Tracker #821 closed by hand |
| FR-41, FR-42 | FR-41's side findings: #900, #901; #1472 (S1, closed by Sprint 30); #1473 (answered by the Sprint 31 plan's D-5, closed by Sprint 31) | contribution analysis; factor/sector/region exposure (ladder (b)). **Ungated by the ladder**, no issue yet. **FR-41:** checked against ADR-0041 at Sprint 16's planning (plan D-7): **not** a thin extension — the category result has no period, no closed positions, no flows and no built view scope, and the engine that has them is the performance walk. It gets its own design-gate record in the shape of ADR-0047, written in Sprint 16 and signed by the merge of Sprint 17's planning PR (plan D-7). **The check's two side findings were filed at branch opening (2026-09-24), under #418:** #900 (ADR-0041 §5's slice two, realized result and income per category, had no issue) and #901 (ADR-0041's promised view scope for the category result was never built on the API and MCP side). Neither is FR-41's own issue, which follows its record. **The record was written in Sprint 16 (Lane R, PR #914, `main` at `daeab17`)**: the record with its board `design-language/mockups/fr41-2026-09-25/`, in the shape of ADR-0047; it was not signed by that merge. **Signed 2026-10-01 as [ADR-0051](../../docs/decisions/0051-contribution-analysis.md)** by the merge of the Sprint 17 planning PR, which moved it into the decision records as its opening commit; its board's pick A is adopted with it. **Build: Sprint 18** (Sprint 17 plan D-4: capacity, the operator's sprint, and the research's top-ranked parity item, a calculation breakdown), **as PR β's Lane F** of the Sprint 18 plan (`sprint-plan-2026-10-02-sprint18.md`), with #901 beside it; FR-41's own issues are filed at β's branch opening. **Shipped 2026-10-03 by PR β #1049** (engine with I1–I9 pinned and mutation-verified, the per-portfolio and per-view reads and tools, the table on Wealth → Holdings on board pick A); its own issues were never filed at β's opening, so the PR is the row's reference (Sprint 18 close-out). **#900 moves out of Sprint 18** (that plan's D-2): ADR-0051 §9 keeps it its own story, after the launch. ADR-0051's four deferrals were filed right after the signing merge (2026-10-01, `needs-decision`): #987 (percentage points linked to the TTWROR, §1), #988 (percentage points of invested capital, §2), #989 (the price and currency split, §7), #990 (grouping by today's classification, §8). **FR-42 retired 2026-09-23** (backlog triage §3.6): sector and region exposure is the allocation breakdown over a classification tree (goals 10 and 12, shipped); factor exposure needs partial-weight assignments (advanced classifications, out of scope) or external factor data (B3.3). Nothing is left that is both allowed and new **Sprint 21 planning (2026-10-09):** the **ADR-0051 amendment of 2026-10-09** (risk-tier, #928, answered by Sprint 20's D-4): an imported interest booking keeps its security, and a security-linked interest booking is that position's income; the contribution analytics move to computation version 4. Built in Sprint 21's α **Built by Sprint 21's stacked PR 1 #1318 (2026-11-01 close-out):** α4, I10–I13 pinned, each seen failing first, with mutation checks: a coupon naming its bond is the bond's income, at computation version 4; the round trip read the bond 525,00 EUR, the interest line 1,10 EUR and the result 526,10 EUR. #928 closes by keyword at #1318's merge. **Amended 2026-11-19 and fixed by Sprint 30** (the sprint PR #1471, closes **#1472**, an older S1 T1's attack lens found): an unvalued baseline day counts in `unvalued_days` with its reason, and a stored close of 0 or below counts as no price for the count, at computation version 6; every figure of the walk stays. Whether the walk itself keeps reading such a close as a price is #1473's decision. **Amended 2026-11-21 and built by Sprint 31** (Lane Z, the stacked PR #1483, closes **#1473**): the walk reads a stored close of 0 or below as no price, the last positive close carrying, and every analytic derived from it moves one computation version (contribution 7); the attack lens carried the rule into the live valuation, the change tiles, the snapshot comparison, the benchmark seed and sale hindsight's span, and a booked price of 0 keeps its `no_price` mark (ADR-0051's note "Built (Sprint 31, Lane Z)") |
| FR-43 | ADR-0049; E24 #861 (#862 rules and versions, #863 findings, #864 identity and survival, #865 the operator's view; flow rules deferred as #866) | policy rules as objects. **Gate B3.6 CLOSED 2026-09-23** by [ADR-0049](../../docs/decisions/0049-policy-rules-as-first-class-objects.md), signed by the merge of the Sprint 15 planning PR: a rule is a stored predicate (cap / floor / band, severity warn / hard) over one named measure an existing read already produces (weight, drift, HHI, portfolio volatility, max drawdown), in a context (portfolio, view) on a subject (basis, security, category, view, cash); versioned and effective-dated so the standard in force on a date is a read, a version in force immutable, versions never overlapping; evaluated at read into findings with three states where `undetermined` never passes; findings carry a computation basis and no action (key-set meta-test). The bucket scope is answered through the `view` subject. **Deferred with reasons (ADR-0043):** `protected` and `budget` (predicates over flows, filed as #866), rules over events, rules over `risk_adjusted_return` / correlations / per-security metrics, historical findings (FR-48's input), the lens defaulting its caps from rules. B3.5, B3.7 and level (d) stay shut. Scheduled as Sprint 15 Lane A. **Shipped 2026-09-24 (Sprint 15, PR #867, rebase-merged, `main` at `096b80e5`) — E24 DONE; FR-43 is discharged in both directions for caps, floors and bands.** #862: `PolicyRule` and `PolicyRuleVersion`, journaled, a version in force immutable and versions never overlapping (a context guard plus a DB trigger and an exclusion constraint), six `/api/v1` routes and six `portfolixir.policy_rules.*` tools. #863: the findings read (`GET /portfolios/:portfolio_id/policy_findings`, `portfolixir.portfolios.policy_findings`), `undetermined` never a pass and always with its reason (`unvalued` added by the closing act for a subject held but not valued), a drift finding's `drift_basis` in its computation basis, and the key-set meta-test for no action. #864: a delete of anything a rule reads answers 409 by name, and rules survive a Portfolio Performance re-import. #865: the operator's view on Wealth → **Risk** (pick F1-A) — findings, scheduled rules, retired rules, one dialog for create and edit. Contract version 7. The mutation passes found M4 and M6 unpinned at first and both are now pinned; M7 is layered behind the DB constraint by design. Tracker #861 closed by hand; the flow rules stay #866 |
| FR-44 | ADR-0048; #822 (tracker), #826, #827, #828, #829 | security events as objects. **Gate B3.4 CLOSED 2026-09-19** by [ADR-0048](../../docs/decisions/0048-security-events-as-first-class-objects.md), signed by the merge of the Sprint 13 planning PR, on the 2026-09-19 agent round's P0-4 — the agent's calendar is built out of the holdings, so a security not yet owned has nowhere to keep a date, and a purchase candidate's reporting date came close to being missed. The decision: a dated calendar fact in its own table that books nothing (never a ledger effect, distinct from ADR-0028), keyed on `security_id` alone so the **catalog is the default scope and `held_only` is the opt-in**, a four-value timing qualifier so a guess is never stored as a filing, **mutable and journaled rather than append-only** (a fact's history is an audit trail, and ADR-0017 is the audit trail — the argued difference from ADR-0044), `source_quality` reusing ADR-0044's vocabulary, four reads as the acceptance criteria, and the re-import guarantee extended in the same batch. **Automatic population stays at B3.3**, alerting and push at B3.7, rules over events at B3.6 — §8 names each. Scheduled as Sprint 13 Lane E; **the issues were filed at branch opening**: #826 (the journaled table, its enum boundary and its timing qualifier), #827 (the four reads plus the three writes on API and MCP), #828 (the "Termine" tab — design pick D2-B — and the "Fällig" Overview card — D3-A) and #829 (the re-import preservation guarantee). Both human surfaces landed **in the same batch**, so the Consequences' deferred-view clause did not have to fire. **Shipped whole 2026-09-19 (Sprint 13, PR #832, `main` at `6e7de6ef`)** — #826, #827, #828 and #829 closed: the journaled table with its closed sets cast by hand so an unknown value is `"is invalid"` and never a new atom, the four reads and three writes on API and MCP with the catalog as the default scope, the Dates tab and the Fällig card. The closing act's confirmed findings on this family were fixed before the merge: deleting a security that carries an event answers **409** rather than raising (the new `:restrict` FK had no `foreign_key_constraint`), `held_only` counts every kind the canonical projection moves quantity with rather than buys and sells alone — which is §2's own failure one layer down, a delivered depot reported as unheld — `days=` is capped at ten years and echoed capped, an over-long `source_url` is a 422, and a write to a vanished row is a 404. **FR-44 is discharged in both directions; E22 and E23 are the batch, and only E22 stays open** |
| FR-45, FR-46 | **#747** (E20 tracker; #748–#752), gate **ADR-0044** Accepted | thesis/conviction (**B4.1**) and prediction (**B4.2**) objects. Decided in principle by the identity gate. **FR-45's gate is signed**: ADR-0044 (2026-08-27, owner sign-off 2026-09-03) decides the thesis state and the append-only research log behind it as one object family — the log is the truth, the state is its projection, a retraction is an entry rather than a deletion. **Shipped 2026-09-03 (Sprint 9, PR #754, E20 done)**: #748 the `security_notes` table and context, journal-armed at creation; #749 the thesis state as a projection in the security read; #750 API and MCP append plus the four reads; #751 the research timeline on the security detail pane (the signed same-batch clause); #752 the contract-version read. FR-46 stays at B4.2, adjacent and deliberately separate |
| FR-46, FR-47 | ADR-0055 (gate B4.2) | **Gate B4.2 CLOSED 2026-11-05** by [ADR-0055](../../docs/decisions/0055-predictions-scored-for-calibration.md), signed by the merge of the Sprint 25 planning PR, after the owner's yes to "measure the agent" (2026-11-05): permanent predictions resolved at read against stored closes in EUR, a Brier score with its standard error, sharpness, bands above 20, split by author and model. **Shipped by Sprint 25, agent first** (2026-11-05 close-out; the sprint PR #1398, F1 to F5, closes **#1395** by keyword, under #419): the `predictions` table, append-only by a statement trigger (UPDATE, DELETE and TRUNCATE refused, pinned) and journal-armed, its security and benchmark locked against merge and delete; resolution at read through Lane S's one window-return function; the calibration report with its `computation_basis`; `POST`/`GET /api/v1/predictions`, `/:id` and `/calibration`, four MCP tools and the `position_review` prompt. **Amended by the closing act** ([ADR-0055, amendment of 2026-11-05](../../docs/decisions/0055-predictions-scored-for-calibration.md#amendment-of-2026-11-05-the-sprint-25-closing-act)): the start close on or before the day made, a resolution that waits for its end close, the rate a fraction up to 1. Per-source calibration deferred (§9) as **#1396**. Two-way coverage: agent-only with the reason stated; **the human view shipped by Sprint 26** (the sprint PR #1406, V1 and V2, closes **#1401**): the security page's tab „Prognosen“ and Wealth's tab „Prognosen“ with the calibration report, read through the same functions as the API |
| FR-48 | — | rule evaluation (needs FR-43; FR-47 moved to the FR-46, FR-47 row above). Ladder (c) — scores what was recorded before the outcome was known, never a replayed counterfactual, which is level (d) |
| FR-49 | #1386 (under #419) | **Shipped by Sprint 24** (2026-11-05 close-out; the sprint PR #1388, D1, closes #1386 by keyword): `GET /api/v1/securities/:id/dossier` and `portfolixir.securities.dossier`, read-only in every profile, the field list of `sprint-plan-2026-11-04-sprint24.md` D-2, each part built by the function its own read uses and equal to that read on the seed (a test per part); the targets part reads each portfolio's active plan of the unscoped view and names the read for a view's plan and for the drift; the schema ceilings grew by the tool's own 1,423 bytes per profile, a rule `schema-budget.ts` now enforces for every raise. Moved from the idea list (I7). Two-way coverage: the security page and the Classifications page are its human view |
| FR-50 | **#1397** (under #418) | what a sale missed (idea I18), modes 1 and 2. **Shipped by Sprint 25, agent first** (2026-11-05 close-out; the sprint PR #1398, S1 and S2, closes #1397 by keyword): `GET /api/v1/sales/hindsight` and `portfolixir.sales.hindsight`, read-only in every profile, one row per sale booking (`sale_id`; orphan sells included, outbound deliveries not), the spans 1m, 3m, 12m and latest, each with the security's return in EUR, the optional benchmark's and the difference, or `pending` / `incomplete` with its reason, and its `computation_basis`; each span's figures equal a hand computation in the test for no benchmark, a rate and a security. The window return is one function shared with FR-46's resolution (S1). Two-way coverage: agent-only with the reason stated; **the human view shipped by Sprint 26** (the sprint PR #1406, V3, closes **#1402** with mode 3): "After the sale" on Cash flow → Trades and on a security's Trades tab, read through the same function as the API |
| FR-50, mode 3 | ADR-0057 | the purchases a sale's money went into, by rule (ADR-0057, signed by the merge of the Sprint 26 planning PR). **Shipped by Sprint 26** (the sprint PR #1406, R1 to R3, closes **#1402**): no stored link, no migration, `include=reinvestment` on the hindsight read and its tool, its fourth comparison „Anschlusskauf“ on the screen; every pinned case recomputed independently by the closing act's money lens, the rule's id-independence attacked over 400 random ledgers. **Amended by the closing act** ([ADR-0057, amendment of 2026-11-06](../../docs/decisions/0057-what-a-switch-cost-the-purchase-the-money-went-into.md)) |
| FR-51 | **#1404** (under #418) | the privacy mode (idea I22), board 01 of Sprint 26, pick C. **Shipped by Sprint 26** (the sprint PR #1406, P1 to P3, closes #1404): the switch, the server-side mask, the charts in percent, the journal's stored figures, the dialogs, drawers and import preview; a leak walk over every shell page and its open states and a backstop without a browser. An opened edit form keeps its real values ("I22 Formulare verbergen" flips it). No API or MCP coverage, with its reason (the Sprint 26 plan's D-4) |
| FR-52 | **#1405** (first half, Sprint 27), **#1420** (second half, Sprint 28), both under #416 | the news layer (ideas I21, F12; gate B3.3 for news only), ADR-0056 signed by #1399, confirmed with its amendment of 2026-11-06 by the merge of the Sprint 26 planning PR and amended 2026-11-07 by the merge of the Sprint 27 planning PR (B1: the upkeep writes move into the first half). **First half shipped by Sprint 27, agent first** (2026-11-08 close-out; the sprint PR #1422, N1 to N9, closes **#1405** by keyword): the feed parser for RSS 2.0 and Atom 1.0 on `saxy` 1.7.0 (pinned exactly), with A1's attack fixtures written first and each refused (an entity-expansion bomb, external entities naming a file and a URL, 10,000 levels, a body over the cap, 5,001 items, a truncated document, 1,000 invented names with the atom count unchanged); the tables `news_feeds`, `news_sources`, `news_items` and `news_clusters` with their day counters, and a security's `news_identity` and `news_watch`; the fetcher and its scheduler where the quote sync runs, a feed's URL checked with name resolution at registration and before every fetch, the fetcher's public functions a registered chokepoint (B2), `sec.gov` paced and over IPv4, the 200-item daily cap; the matcher by the alias grammar over the universe, with the 7-day re-match; the tier table, an aggregator's item at most `secondary`, stories as connected components, pinned by a shuffle test of 50 orders; retention by `first_seen_at` and the health read; the reads `GET /api/v1/news/stories`, `/stories/:id`, `/items/:id`, `/health` and `/digest` with `portfolixir.news.list`, `.get`, `.health` and `.digest`, their token budgets as tests through the companion's text; the writes `PUT /api/v1/news/feeds`, `DELETE /news/feeds/:id`, `PUT /news/sources` with `portfolixir.news.feeds_put`, `.feeds_delete` and `.sources_put`, and a security's news keys on `securities.update` (and on the API's create), each journaled; contract entry 27's news part. **Amended by the closing act** ([ADR-0056, amendment of 2026-11-08](../../docs/decisions/0056-news-layer-fetched-matched-stored-labelled-outside.md#amendment-of-2026-11-08-what-the-closing-act-found), C1 to C7). Two-way coverage: agent-only by ADR-0056 §11, with the reason stated; **its human view (§10) is due by the end of Sprint 28** (#1420). **Second half shipped by Sprint 28** (2026-11-10 close-out; the sprint PR #1436, N1 to N10, closes **#1420** and #1424 by keyword): §7's labels through `PUT /api/v1/news/labels` and `news.unlabeled` under a `label` profile no agent profile lists, journaled under the token that wrote them; the reads sorting by one prompt version's active labels (`min_materiality`, `prompt_version`), never hiding an issuer's or a regulator's story; the digest's per-consumer cursor (`consumer`, `ack_cursor`), a truncated answer paged with only its last page confirming, idle consumers retired after 90 days; `PUT /api/v1/news/items/:id/assignment` with `portfolixir.news.assign`; promotion through `notes.append` with a story's `cluster_id` (headline, event type, tone on the note) and `events.create` with an item's `news_id`; each feed's `yield_30d` and `low_yield` in `news.health`; the dossier's news block; `GET /api/v1/news/registry` with `portfolixir.news.registry`. **Human view (§10) delivered on time:** the page „Nachrichten“ (health, the queue with „Zuordnen“, the digest per security, feeds and sources), a security's tab „Nachrichten“ with „Ins Research-Log“, and the note pins on its chart. **Amended by the build** ([ADR-0056, amendment of 2026-11-09](../../docs/decisions/0056-news-layer-fetched-matched-stored-labelled-outside.md#amendment-of-2026-11-09-what-the-second-sprint-decided), D1 to D10). **FR-52 complete.** Two-way coverage: the Research tab does not show a note's headline, event type and tone yet, a finding with its view in Sprint 29 (board first) |
| FR-53 | **#1419** (under #418); **#1433** (the privacy mode's stack, shipped by Sprint 28); **#1466** (I43, where the axis starts, shipped by Sprint 30) | the stacked value chart (idea I23), worked out 2026-11-07. **Shipped by Sprint 27** (2026-11-08 close-out; the sprint PR #1422, S1 to S3, closes **#1419** by keyword): the performance walk keeps each day's security values and cash apart without moving any of its other outputs (pinned byte-identical); the bands by level `total`, `category` (plus `cash` and `unclassified`) and `security`, more than eight merged into „Sonstige“ by value on the window's last day, ties by name, always the top band; on every day of every pinned case the bands sum exactly to the series' value (a category stack within one unit in the 34th digit when FX does not terminate, the bound stated); the read `GET /api/v1/portfolios/:id/performance/bands`, `/views/:id/performance/bands` and `/performance/bands` (with `base_currency` on the view and unscoped forms) and `portfolixir.portfolios.bands` and `portfolixir.views.bands`, with their `computation_basis`, contract entry 27's bands part; Wealth's value chart stacked under one bar (Ebene, Klassifikation, Sortieren) on board 01, A, a category drilled into its securities, a 100 % stack in the privacy mode, the screen equal to the API for the same request. Two-way coverage: read, tools and screen in the same sprint. **Amended 2026-11-08 and shipped by Sprint 28** (the sprint PR #1436, S6, closes **#1433**; the S6 lens's older S1 **#1438** closed with it): in the privacy mode the stack keeps its shape, its axis in percent of the first day's total, a window opening at zero or below indexed to its first day above zero. **Sprint 30, W1** (the sprint PR #1471, closes **#1466**, idea I43, board 01's answer C): the shared line chart draws an axis-break mark wherever an amount axis does not start at 0, on Wealth and on a security's chart, and Wealth's Total in „Wert“ gains „Achse: Ausschnitt · ab 0“ (`axis=zero`), „ab 0“ drawing the line on the stack's own axis; no API or MCP change, an axis is not a figure. **Sprint 31, Lane P** (idea I34's step 2; ADR-0039's amendment of 2026-11-21): the default period's bands and 1-year contribution table are warmed for everything and each view, and a memo hit draws the chart without the skeleton; no figure changes |
| FR-54 | **#1421** (under #418); #1416 rides with it | crash rankings (idea I24), worked out 2026-11-07. Its decision record ADR-0058 is signed by the merge of the Sprint 28 planning PR (Sprint 27 plan D-9) and amended 2026-11-12 by the Sprint 29 planning PR and by the closing act (the full tie's order, the universe `held`). **Shipped by Sprint 29** (2026-11-13 close-out; PR 1 #1458, B1, B2 and C1 to C7, closes **#1421** and **#1416**): any security with a stored quote as a benchmark, one rule for every read and setting; the crash benchmark setting; the rule `peak_trough_v1` with every §7 case pinned; names and manual windows; the three lists, each figure `WindowReturn`'s, split factors kept exact; `GET/PUT/POST/DELETE /api/v1/crashes…` and `PUT /api/v1/settings/crash_benchmark` with `portfolixir.crashes.list`, `.rankings`, `.put`, `.delete` and `.benchmark_put`; the Crashes section on Wealth › Risk (board 01). **FR-54 complete.** Two-way coverage: read, tools and screen together |
| FR-55 | **#1429** (under #420) | the running instance's version (idea I27), worked out 2026-11-08. **Shipped by Sprint 28** (2026-11-10 close-out; the sprint PR #1436, V1 and V2, closes **#1429**): the version read once at compile time from the git checkout or the release image's build arguments (a release tag, else branch, short hash and date, else unknown), `GET /api/v1/version` and `portfolixir.version`, the sidebar's foot linking to the release notes or the commit. Two-way coverage: read, tool and screen together |
| FR-56 | **#1427** (under #418); #1426 rides with it | the stacked chart's filter and levels through sub-categories, „Kategorien“ the default (idea I29), worked out 2026-11-08; changes FR-53's drill (Sprint 27 plan D-4). **Shipped by Sprint 28** (2026-11-10 close-out; the sprint PR #1436, S1 and S2, closes **#1427** and **#1426**; with S5 #1432, the period kept across the switches): `category_id` a filter at every level of the bands read (`unclassified` for the remainder), its sub-categories and „(direkt)“ summing to its band; the screen at „Kategorien“ by default, a click filtering and keeping the level, the breadcrumb, a sign-changing band at the zero line. Two-way coverage: read, tools and screen together |
| FR-57 | **#1428** (under #418) | the stacked chart's levels in the TTWROR mode, one line per band (idea I28), worked out 2026-11-08. **Shipped by Sprint 28** (2026-11-10 close-out; the sprint PR #1436, S3 and S4, closes **#1428**): each band's own TTWROR in the walk with its computation basis, `scale=ttwror` and `parent` on the bands read and both tools; the TTWROR series on Wealth one line per band, the view's bold. Two-way coverage: read, tools and screen together |
| FR-58 | **#1450** (under #418); the deferred asks #1451 to #1456 | the Bitcoin four-year cycle chart (idea I12), worked out 2026-11-10. Its decision records ADR-0059 (the chain source, opening B3.3 for it, with ADR-0048's amendment of 2026-11-12: the kind `halving`) and ADR-0060 (the cycles read and the scope ladder's analog-band entry) are signed by the merge of the Sprint 29 planning PR, with the build's precisions (ADR-0059 §4, §6 and §7; ADR-0060 §4). **Shipped by Sprint 29** (2026-11-13 close-out; PR 3 #1462, H1 to H9, closes **#1450**): the chain registry and a security's `halving_chain`; the event kind `halving` and its one writer; the Esplora adapter, every answer checked and a stored tip bounding the next; the reader's 6-hour run and `GET /api/v1/chains` with its throttled refresh; `GET /api/v1/securities/:security_id/cycles` with its basis, no `as_of`, never stored; `portfolixir.chains.list`, `.refresh` and `portfolixir.securities.cycles`; the „Zyklen“ chart in „Zeitachse“ and „Ausgerichtet“, the interval table, the bands and their parts, the range „Zyklus“, the dashboard card and the form's „Halving-Kette“. **FR-58 complete with PR 3.** The deferred asks of ADR-0059 §14 and ADR-0060 §14 stay open as #1451 to #1456 (ADR-0043). Two-way coverage: read, tools and screen together |
| FR-59 | **#1465** (under #418) | tops and flops per calendar window (idea I32). Its decision record ADR-0061 is signed by the merge of the Sprint 30 planning PR and amended 2026-11-19 by the build and the closing act (day `D` no older than `E` may be; §9 names the tool's `id`; a contribution of exactly 0 stands in neither half; §6 item 7 narrowed). **Shipped by Sprint 30** (2026-11-19 close-out; the sprint PR #1471, T1 to T3, closes **#1465**): `Performance.Movers.read/3` over `WindowReturn` and ADR-0051's contribution, every figure equal to sale hindsight's and to Wealth's table to the last digit; `GET /api/v1/views/:view_id/movers` and `GET /api/v1/movers`, an unknown `window` or field refused with 422; `portfolixir.views.movers`; contract entry 30's T part; the Overview's card „Tops und Flops“ (board 04, A and A1), every figure equal to the API's. **FR-59 complete.** Two-way coverage: read, tool and screen together |
| FR-60 | **#1480** (under #418); **#1562** (the second slice, Sprint 32; in #418's area without a parent, #418 being full); **#1481** and **#1482** (ADR-0062 §13's deferred asks, `needs-decision`, under #418; #1482 closed by hand on 2026-11-25, answered by the amendment's point 6); **#1563** (I60's widgets, behind ADR-0063) and **#1567** (S2, older, filed by Sprint 32), both without a parent | every function a widget, dashboards composed from widgets (idea I56). Its decision record ADR-0062 is signed by the merge of the Sprint 31 planning PR. **First slice shipped by Sprint 31** (2026-11-23 close-out; Lane D, D1 to D8, on the stacked PR #1486, which closes **#1480**): `Portfolixir.Dashboards` with the registry of eleven kinds, the template „Überblick“ and every §2 refusal; `GET /api/v1/widgets`, `/api/v1/dashboards` (list, get, create or copy, replace with `lock_version` and 409, rename, delete with `dry_run`) and `portfolixir.dashboards.list`, `.get`, `.put`, `.delete`; the page at `/` with the Overview's seven cards and the four widgets the owner named, every figure equal to its route's; one period above every dashboard; the edit mode; the menu (ADR-0022's amendment of 2026-11-21) and the width walks. The other screens' widgets follow pass by pass, so FR-60 stays open beyond its first slice. Two-way coverage: the catalogue and the dashboards over API and MCP, the dashboards on the screen, in the same PR. **Second slice shipped by Sprint 32** (2026-11-26 close-out; Lanes E, T and S on the stacked PR #1564, merged on 2026-11-26, release 2026.11.27; Lanes L and W on #1565, which closes **#1562**): the others make room (`Dashboards.Arrange`, the edit mode, `arrange: "push"` on the API and the MCP put); Apple's families on fixed rows and the size „Zeile“; the period vocabulary on the eight `PeriodParam` controllers and their twelve routes, own periods and the quick choice over API and MCP, pins by reference; a dashboard's own view and template; the starters stored once; the gallery and its two themes; one look for every widget; Bestände, Allokation & Ziele, Snapshots and Risiko as starter dashboards, every figure equal to its route's and to the tab's (ADR-0062's amendment of 2026-11-25 and its note of the same day). Two-way coverage: every new capability over API and MCP, its view in the same PRs. FR-60 stays open for Cashflow, Steuer and Prognosen and I60. **Third pass shipped by Sprint 34** (2026-12-04 close-out, #1580, which closes **#1567**): one content per size at every width, a row's shared lines, M for four more kinds over API and MCP (contract entry 35), rename and delete on the screen (ADR-0062's amendment of 2026-12-03). **Completed for the old pages by Sprint 45** (2027-01-01 close-out; #1732, which closes **#1563**, **#1611** and **#1620**): `GET /api/v1/performance` with `calendar=true` and the trading activity's route with `portfolixir.cashflow.trading_activity` beside the two kinds (ADR-0063), „Cashflow“ as a starter, the exchange rates on Accounts & depots and the default view on Views & buckets. Two-way coverage: every new read over API and MCP in the same PR (contract entry 50). **Seen before it is added, by Sprint 46** (2027-01-02 close-out; #1735, no issue): the preview and one set of rules for figures (ADR-0062's third amendment of 2027-01-01). Two-way coverage: the catalogue's sentence, size and settings over API and MCP (contract entry 51); the preview itself is a picture and has no API |
| NFR-9 | #885 | mechanical scope backstop — guarded set revised 2026-08-12. **Unbuilt requirement, not inventory:** only `mcp_dependency_allowlist_test` exists of the three named backstops. **Scheduled: Sprint 16 Lane N** (seven invariant files B1–B7, tests only), filed at branch opening (2026-09-24) as **#885** under #420. **Built 2026-09-29 (Sprint 16, PR #914, `main` at `daeab17`)**: `scope_b1`…`scope_b7` under `test/invariants/` (stored credentials, the outbound chokepoint, dependency classes, non-goal names, system writers and schedulers, intake formats, and the gate registry tying every hard-gate sentence in AGENTS.md to its backstops in both directions), each with a matcher self-test; the review round closed vacuity gaps in the tokenizer and in B1 and B3–B7 before the merge. The PRD's NFR-9 records it as built. #885 closed by keyword |
| NFR-10 | — | machine-extracted data is a proposal until confirmed; first binding use is ADR-0021 PDF intake |

### Backlog beyond the FR set — the 2026-08-15 triage (reconciled 2026-08-17)

The owner feedback round of 2026-08-15 (`feedback-triage-2026-08-15.md`) produced
thirteen issues and four accepted decisions. It is best read as **the acceptance
round for Sprint 6's design lane** rather than as new backlog: five of the six
design issues filed on 2026-08-12 had shipped days earlier, and the owner was
looking at exactly those surfaces. Under ADR-0026 step 4 and ADR-0038 that
day-to-day observation *is* the acceptance channel.

Most of these carry **no FR number**, and none is invented here — they attach to
the GitHub trackers instead. Whether this family should gain FR numbers and an
epic row is part of the standing structural finding (F2/F7 in
`sprint-status.yaml`), which is an owner decision and still open.

| Issue | What | Attaches to | Basis |
|---|---|---|---|
| #700 | asset class: stored vs. effective, and the dead quick-assign affordance | #417 | triage F1 — the dashboard counts `asset_class IS NULL` while the list renders an *inferred* class, so the count says "unclassified", every row says "Equity", and the remediation dropdown (built by #561) never renders. The fix loop is dead on arrival |
| #701 | securities table headers bypass gettext, stay English on a DE instance | #356 | triage F2 |
| #702 | Wealth tab row clips on a phone and cannot be scrolled | #356 | triage F3 — regression from #668 |
| #703 | "no current quote" withholds its positions; Overview/Wealth say it twice | #356 | triage F4 — `trade_priced` is the one data-quality row that states a count and stops |
| #704 | an internal ADR identifier is printed in user-facing copy on Snapshots | #356 | triage F5 |
| #705 | data-quality predicates over the filter builder, API and MCP | #419 | triage F6 — **depends on #700**: the predicate must mean what the count means |
| #706 | design-critic and UAT walkthroughs run under conditions that hide the defects they exist to catch | #420 | triage 0.2 — the pass ran at desktop width, in EN, against data that triggered no finding surface; four of six defects were invisible under exactly those conditions |
| #707 | the design engagement: control vocabulary, card naming, and the two surfaces that predate the design language | #356 | triage Part 2 + Part 4 (D1–D6, Transactions, Income). **#414 and #471 should follow its output** rather than land on the pre-design-language screen |
| #708 | snapshot comparison states its transaction costs, and whether they are earned back | E16 | **ADR-0027 amendment**, Accepted 2026-08-15 |
| #709 | target plans: explicit unallocated remainder, drift against the allocated portion | FR-11 / E15 | **ADR-0040**, Accepted 2026-08-15 |
| #710 | derived values refresh on the invalidating write, coalesced | NFR-8 | **ADR-0039 amendment** §§1–3, Accepted 2026-08-15. **Risk-tier** |
| #711 | measure and activate the figures the operator actually waits on | NFR-8 | ADR-0039 §2 + amendment §4 |
| #712 | category result: money-weighted roll-up on the category row, expandable | FR-11 | **ADR-0041**, Accepted 2026-08-15 |

**Filed deliberately late, and why it matters.** The three decision items were
held back from Round 3 and filed only once their ADRs were signed off, so no
issue ever carried a title with no spec behind it. That is the issue convention
working as designed, and it is why all four decisions below are gate-complete
for scheduling purposes.

**Not filed, on purpose:** the **Trades view**, which must first be reconciled
against the "how well did I sell" cash-flow facet from the 2026-08-12 round, so
one table is specified once rather than twice under two names.

**The finding worth carrying:** *generalising a request before satisfying it
manufactures its own difficulties.* The category figure was asked for as a table
column and first built as a return series; every hard question it raised — the
membership-over-time basis, the restatement marker — came from that framing, and
none of them survived building what was actually asked for. Both are recorded in
ADR-0041 as **withdrawn, not deferred**.

### Backlog beyond the FR set — the 2026-08-27 agent round

The owner's portfolio agent submitted the **second edition** of its requirements
document (`feedback-triage-2026-08-27.md`). Most of it is the 2026-08-11 round
unchanged, and the pipeline had moved under it: P0-1 and the pull half of P1-6
shipped as FR-37/FR-38 on 2026-08-14, the tax-staleness warning as #667, the
"how well did I sell" surface as Sprint 8's Cash-flow facets — none of which the
agent knew.

| Issue | What | Attaches to | Basis |
|---|---|---|---|
| #740 | the read-ergonomics parameters skipped the view-scoped reads | FR-37 / #419 | triage §0.3 — `views.valuation` has no `include_positions` in API or MCP while its portfolio-scoped twin does, and `targets.list_positions` has no threshold filter. Two of the four reads the agent measures |
| #741 | the re-import preservation guarantee exists only as a test | FR-34/FR-35 / #470 | triage Part 4 — #664 refuted the destroys-classification claim on 2026-08-14 and pinned it, but nothing outside the test file says so, which is why the refuted claim survived into a second edition |

**The finding worth carrying:** *a coverage rule stated per requirement lets a
requirement be done while its surface is half-done.* FR-37 was rolled out
endpoint by endpoint and its row in the map above said "fully discharged in both
directions" while two of the agent's four heaviest reads still cost full price.
The proposed remedy is a surface check at the close-out — when a
read-ergonomics parameter lands, the close-out names every endpoint of that
family and states which ones carry it — rather than a second rule.

**Decided in the triage rather than asked of the owner** (Part 5): limit-price
suggestions stay out, already answered by ADR-0023 and the permanent non-goals;
agent discoverability is a product defect this system owns and rides ADR-0044 §8
as a contract-version read. **One item is the owner's alone:** the signature on
ADR-0044.

### Backlog beyond the FR set — the 2026-09-19 agent round

The owner's portfolio agent submitted the **third edition** of its
requirements document (`feedback-triage-2026-09-19.md`), reading Contract v4
against its own list of 2026-08-27. Five shipped items are correctly ticked
off. What is left sorts by **what stands between the request and the work**,
which is the only ordering a plan can act on — and on that reading only one
item needed anything from this round.

| Item | What | Attaches to | Verdict |
|---|---|---|---|
| P0-4 | security events as objects — the agent's calendar is built out of the holdings, so an unheld purchase candidate has nowhere to keep a date | FR-44 / E23 | **Gate closed here.** [ADR-0048](../../docs/decisions/0048-security-events-as-first-class-objects.md) signed 2026-09-19; Sprint 13 Lane E builds it. The agent's own ranking — the only gap that hides risk rather than costing tokens — is adopted |
| P1-6 (delta half) | `?since=` delta reads | FR-38 / #419 | **Half refuted, half filed.** `?since=` shipped 2026-08-14; it exists on `GET /securities` and `GET /transactions` only (verified: `SinceParam` is aliased in those two controllers and nowhere else). The complaint is really that it is missing from the reads a scheduled run polls — **the #740 shape again**, filed as the FR-38 surface gap, Sprint 14 candidate |
| P1-6 (trigger half) | threshold alarms | FR-43 / B3.7 | **Gated.** A retrievable alarm list is FR-43's output (B3.6); outbound delivery is B3.7 |
| P0-2 | rebalancing digest | B3.5 | **Gated**, and additionally dependent on the policy rules having something to evaluate |
| P0-3 | policy rules — caps and floors live as prose in scheduled prompts, and the agent reports observed drift | FR-43 / B3.6 | **Gated.** The round supplies a *second independent observation* of the drift FR-43 already names, which is the strongest argument yet for opening B3.6 — recorded as evidence for Sprint 14 planning, not opened here. Two gates in one planning PR is the limit of what an owner reads and signs in one sitting |
| P1-5 | derived metrics and indicators | FR-39/FR-40 / E22 | **Already in flight** — ADR-0047 signed on the same PR; Sprint 13 builds the per-security half. The agent's list and the pipeline moved past each other again |
| P1-2 | prediction calibration | FR-47 / B4.2 | **Gated** behind FR-46: calibration with no recorded predictions has nothing to score |
| P1-3 | collector / signals | B3.3 | **Gated** — acquisition beyond quotes and FX |
| P2-2 | backtesting | ladder (d) | **Out** — a boundary, not a backlog item |
| Appendix B, Q1 | "does the research log survive a PP re-import?" | — | **Refuted, third consecutive edition.** It survives, identical and mutated, pinned by `reimport_preservation_test.exs` (which asserts the research-log snapshot, the note count and the derived `thesis_state`) and documented in `docs/integration/api-and-mcp.md` → Imports, which names the research log and closes with "an agent that observes otherwise has found a defect, not a documented limitation". #664 refuted the classification/targets half on 2026-08-14; #741 documented it |

**The finding worth carrying:** *a machine-readable "what changed" is not the
same as a machine-read "what is guaranteed".* The contract-version read of
ADR-0044 §8 was built after the 2026-08-27 round found an agent had no way to
learn the surface changed, and it works — this edition cites Contract v4 and
ticks off five shipped items. Yet the document's most expensive claim is
false for the third time, because the agent re-derives its list from its own
previous edition rather than from the integration documentation. A guarantee
a consumer must not get wrong belongs **where the consumer reads by
construction** — in the tool description or the payload — which is the same
rule the metric-basis requirement already states for metrics ("a doc page
does not satisfy it"). Filed as a Sprint 14 candidate: the re-import
preservation guarantee gains a sentence in the MCP tool descriptions of the
reads it protects.

## Implementation Status — reconciled with code (2026-06-18)

> The sections above are the **authoritative planning intent** as captured on
> 2026-06-12 (issues referenced up to #356). The codebase has since advanced to
> ~#442. This section reconciles the plan with what is **actually in `main`**, so
> downstream agentic work is steered by reality, not a stale map. It is additive
> — it corrects status, it does not rewrite the original requirements.
>
> Ground truth at time of writing: `mix compile --warnings-as-errors` clean;
> **735 tests, 0 failures**; gated boundaries (`sync/`, `pensions/`) empty as
> designed (AR-9 ✓); Decimal discipline intact, IRR float-island the only
> exception (AR-3 ✓).

### Shipped beyond the 2026-06-12 doc (status: DONE)

These were `now`/`next` and are delivered with code **and** tests:

- **FR-1/2/3** ledger projection, currency-consistency validation (#362), rounding
  policy ADR-0016 (#394).
- **FR-6** import preview / idempotent / atomic.
- **FR-8** TTWROR **and** IRR (`portfolios/performance/irr.ex`, #364).
- **FR-10** income analytics (`portfolios/income.ex`, #374).
- **FR-11** allocation: target hints, exclusion flags, cash-in-basis, classification
  value view (#365/#367/#371/#372).
- **FR-13/15/16** self-describing analytics over API/MCP (#384/#386); risk &
  concentration endpoint (`portfolios/risk.ex`, #391); FX-correct cross-currency
  settlement (#393).
- **NFR-1/3** invariant meta-tests live (`test/invariants/*`), CI gates green.
- **NFR-7 / E12** bilingual docs site (#380) + gettext de/en (`localization_test`).

### In-flight by design — the main source of "half-finished" feel (status: PARTIAL)

- **FR-28 / FR-14 — Audit journal (ADR-0017, sequenced slice rollout).**
  - Slice 0 (infra) ✓ and Slice 1 (Catalog/Fx armed, actor-first) ✓.
  - **Not yet:** Portfolios/Classifications → Ledger → Imports. Writes in those
    contexts run **unjournaled** today, so the FR-28/NFR-2 "every write is
    auditable" guarantee is **not yet actually met**.
  - **MCP data-maintenance writes (FR-14)** are blocked behind this: arming MCP
    write tools before the journal rollout completes would let an agent edit
    transactions/accounts/classifications **without an audit trail**. Finish the
    rollout *before* enabling agent writes.
  - Note: the `scenario_id` column on `audit_journal` is an **intentional**
    forward-index for FR-27 (documented in ADR-0017), not stray scaffolding.

### Genuine open gaps (status: MISSING / not started)

- **FR-29 — Backup/restore + PP-compatible export.** No code, no tracking issue
  in-repo. PRD requires it to ship *before* external copies are retired →
  data-safety gap. Needs a conscious "plan now" vs. "explicitly later" decision.
- **FR-4 — Depot/cash move + merge/rename/delete (#327/#328).** Portfolio
  scoping exists; the lifecycle ops are **not implemented** (no `move_*`/`merge_*`
  functions in `portfolios.ex`). Decide if still wanted.
- **AR-11 minor parity gap:** generic `portfolio.update` API write has no MCP
  counterpart.

### Correctly gated — no code, as designed (status: GATED, do not "fix")

FR-5 (XML import), FR-9 (benchmark), FR-12 (rebalancing), FR-17–21 (sync),
FR-22–26 (product types, pensions, retirement). Each still needs its scope
ADR + AGENTS.md amendment (and, for FR-22–26, a discovery story) before code.

## Implementation Status — reconciled with code (2026-07-16)

> Second additive reconciliation (the 2026-06-18 section above stays as the
> historical record). Ground truth: `main` at #576 (buckets & views replace
> portfolios in the UI, ADR-0024); 1122 tests + 6 properties, 0 failures.

### Newly shipped since 2026-06-18 (status: DONE)

- **E13 — Buckets & views (ADR-0018)**: complete, including the ADR-0024
  follow-through that replaced portfolios as the user-facing grouping (#576)
  and view-scoped performance boundary flows (ADR-0019).
- **E15 — View-bound SOLL plans (ADR-0020)**: complete (`TargetPlan` with
  `view_id`, Gesamt plan, per-view cash target).
- **E14 — CSS consistency**: complete — raw-hex ratchet is at **0**, the 4px
  spacing scale + heading ramp landed (UX-DR14), both guarded by invariant
  meta-tests.
- **E2 (partial → mostly done) — audit journal (ADR-0017)**: rollout now covers
  Catalog/Fx, **Ledger, Portfolios, Imports**. Open slice: **Targets/Plans**
  (noted in `TargetPlan`'s moduledoc) — rides with E16.
- **E6 — LLM/MCP surface**: MCP data-maintenance writes (FR-14/#355) are
  broadly shipped (securities/accounts/transactions/classifications/targets
  create-update-delete), unblocked by the journal rollout above.
- **E7 (partial)**: display-only rebalancing hints + drift drill-down
  (ADR-0023); ADR-0021 PDF intake and ADR-0022 IA landed alongside.

### Remaining genuine gaps (status: MISSING)

- **FR-29 — backup/restore + PP-compatible export**: still no code. PM
  recommendation 2026-07-16 (owner confirmation pending): keep `pg_dump` as
  the operational backup (documented, docker-compose sidecar) and build the
  application-level piece as the lossless PP-compatible export that
  round-trips through the existing idempotent import (restore = re-import).
- **E7 rest**: ranked both-direction cash guidance (needs its scope decision).
- **E16 — plan versions & depot snapshots (ADR-0027)**: new, decision gate
  signed off by the owner 2026-07-16 — in implementation on
  `agent/claude/plan-snapshots-adr`.

## Implementation Status — reconciled with code (2026-07-18)

> Third additive reconciliation. Trigger: MCP field feedback from the owner's
> LLM agent surfaced a wrong-number defect and four DX gaps; all claims were
> verified against the code before planning.

- **Phantom-holdings defect: FIXED on branch, pending owner merge.** The
  moving-average holdings views (`holdings_for_portfolio/2`,
  `holdings_for_security/2`) derived quantities from the `buy`/`sell` stream
  only, so positions exited via `inbound_delivery`/`outbound_delivery`/
  `security_transfer` lingered with stale quantities (an FR-1 violation — the
  canonical `Positions` fold already counted these kinds; the two views did
  not). Fixed fast-lane, no ADR gate, on
  `claude/portfolixir-holdings-calculation-zfcqeh`:
  - `e6508aa` — holdings quantities now come from the canonical
    `Ledger.Positions` fold (deliveries + transfers move them); a synthetic
    takeover case (buy, then takeover booked as outbound delivery)
    is a committed regression test.
  - `5ed3f13` — follow-up from the mandatory adversarial review (3 agents:
    correctness, edge-case, UAT persona): the cost basis now follows the
    shares (transfers carry cost into the counter depot, removals take cost
    out at the running average, unpriced deliveries enter at zero cost, P&L
    percentage can no longer sign-flip on negative positions). Docs EN/DE
    updated.
  - **Owner actions:** review + merge the branch (ledger math = risk-tier,
    agents never merge), then have the reporting LLM agent re-verify live
    over MCP (ledger quantity vs. holdings for the affected ISINs) as UAT
    evidence. Until merge, the running instance still shows the phantom.
- Import applier note (feeds E17/E18 design): the PP CSV parser reads a
  `Kurs` for deliveries but the applier persists only `quantity` — imported
  deliveries therefore carry no price and enter the cost fold at zero cost.
  Carrying the price through is a candidate story in the E6 DX batch or E17.

## Owner decisions and review round — 2026-07-22

- **FR-29 rescoped (owner decision):** the PP-compatible export is dropped.
  Portfolixir is a one-way import destination; whoever needs data out builds
  their own exporter against the JSON API. Remaining #354 scope: a
  documented, verified `pg_dump` backup/restore for the compose deployment —
  which also covers fresh-database restore of strategy configuration
  (ADR-0029's former "FR-29 native export" references were amended
  accordingly). Success Metric 1 is now backed by pg_dump plus the E18
  re-import survival work, not an export roundtrip.
- **ADR-0029 review-hardened:** the three-method adversarial review (red
  team vs blue team, pre-mortem, edge-case walk) ran; all six decisions
  survived. Confirmed findings amended into the ADR: the ADR-0030
  position-target class was missing from the §4 survival contract
  (blocker), a stronger-identifier veto for weaker ladder tiers (blocker),
  a bidirectional alias-uniqueness guard shipping in the same PR as the
  alias-consulting tier (blocker), the wrong-ordering double-insert repair
  path (blocker), preview→apply revalidation, a pre-apply inverse check for
  signal-free renames, identifier normalization, and a hardened reconcile
  request/response contract. The ADR awaits owner sign-off.
- **UAT-label audit:** `needs-uat` kept on #328, #330, #332, #333, #354,
  #412, #564 (owner judgment or risk-tier); #414, #561, #563, #565, #566
  relabeled `agentic` (objective acceptance criteria, agent UAT-persona
  walkthrough suffices); #471 de-labeled (parked pending its ADR-0024
  re-cut). Backlog trackers (#321, #338, #417–#419, #481, #398) reconciled
  with the real issue states; #399 closed as complete.

## Implementation Status — reconciled with code (2026-07-31)

> Fourth additive reconciliation. Trigger: a status check before Sprint 2
> planning found the planning artifacts describing a state two weeks behind
> `main`. Verified against the merge commit, the closed-issue list and the
> (empty) open-PR list — the lesson from the 2026-07-25 plan revision, applied.

Ground truth: `main` at `02dde3b`.

- **Sprint 1 landed in full — all three lanes, not only the epic batch.**
  Lane A: E19 stories 19.2–19.6 (`#621`–`#625`), ADR-0031 flipped to
  *Accepted*, `Portfolixir.Tax` amended into the AGENTS.md Active
  Architecture. Lane B: `#607` (scoped leftover check) and `#609` (local date
  boundary, reconcile response ordering, name-differs hint). Lane C: `#562`,
  the memoized daily walk.
- **ADR-0032 is new and had no home in this document.** Accepted 2026-07-29:
  the daily TTWROR walk is memoized in volatile memory with warm-up, targeted
  invalidation on writes and a labelled stale-while-revalidate serve. It is
  cross-cutting performance work, so it is recorded against NFR-8 rather than
  given an epic of its own. Two follow-ups were opened deliberately *before*
  measuring, so the findings do not get lost: `#619` (the dashboard's other
  three mount computations) and `#620` (show which FIFO lots a sale consumes).
- **E17/E18 trackers closed.** `#338` and `#603` had all children merged and
  their review debt cleared; both closed 2026-07-31.
- **The commit-authorship gate has been red on `main` since 2026-07-24.** Not
  a flake and not an author problem: a squash-merge through the GitHub UI sets
  the *committer* to `GitHub <noreply@github.com>`, which
  `scripts/check-commit-authorship.sh` rejects. The author is correct on every
  commit. ADR-0026 prescribes owner squash-merge, so the policy and its
  enforcement currently contradict each other by construction. Owner decision
  pending: exempt GitHub's merge committer, or move merges local. Left open
  here rather than silently patched — weakening a quality gate to make a batch
  pass is a review reject (ADR-0026), and so is weakening one to make a merge
  button work.
- **Still open, unchanged from the 2026-07-25 standing findings:** `epics.md`
  defines E1–E19 while GitHub carries a separate tracker set (`#416`–`#420`,
  `#470`, `#398`, `#356`), and roughly twenty open issues hang off neither —
  now including `#619` and `#620`. `#321` (roadmap index) is stale. One
  reconciliation pass is still owed; it is Sprint 2 work, not a side effect of
  this one.

## Implementation Status — reconciled with code (2026-08-01)

> Fifth additive reconciliation, part of the Sprint 2 Lane A bookkeeping
> close-out (the closing-act step added by the combined E17–E19 retro).

Ground truth: `main` at `ba6a046`.

- **Sprint 2 Lane A merged (`ba6a046`, PR #629).** `#406` — the "no price"
  warning now distinguishes two honest states ("no price at all" vs. "price
  available, no exchange rate to the base currency stored"), and securities
  detail and portfolio totals unify on the same price-resolution semantics
  (global trade-price fallback on both surfaces). `#570` — negative holdings
  are listed in the data-quality report per depot and total, link to the
  security's transactions, and are visibly marked on allocation, valuation and
  classification surfaces. Shipped as one combined PR per the owner override
  recorded in the sprint plan; UAT persona walkthrough archived under
  `implementation-artifacts/uat-sprint2-lane-a-2026-08-01/`. Tracker `#398`
  closed with both sub-issues complete.
- **ADR-0033 accepted (2026-08-01, `58c90f5`).** Per-position P&L decomposes
  into price return and currency return over a security-currency cost basis
  (Option A). Unblocks the `#569` implementation and `#620` — both Sprint 3,
  each risk-tier.
- **The commit-authorship gate is green again.** `ee51260` accepts GitHub's
  web-flow merge committer for the committer role only, and only when the
  author is allowlisted. The first squash-merge after the fix (`ba6a046`)
  passed on 2026-08-01 — the policy-vs-enforcement contradiction recorded in
  the 2026-07-31 reconciliation is resolved.

## Implementation Status — reconciled with code (2026-08-04)

> Sixth additive reconciliation, part of the Sprint 3 bookkeeping close-out
> (ADR-0026 step 5).

Ground truth: `main` at `1903913` (PR #631, squash-merged 2026-08-04).

- **Sprint 3 shipped as one bundle.** `#569` (per-position P&L decomposed into
  price return and currency return per ADR-0033, with the cost fold carrying a
  native/base pair, settlement legs persisted on import and an auditable
  backfill for existing rows), `#620` (the FIFO tranches a sale consumes, shown
  where the sale is decided — gross gain, never a tax figure), `#577`
  (cross-portfolio performance walk), `#563` (period picker), `#606` (microcopy
  voice sweep) and `#619` (one pricing pass per read). All six issues closed.
- **Four ADRs accepted.** ADR-0034 (money-weighted metrics — design note for
  `#568`, no implementation), ADR-0035 (one pricing pass per read),
  ADR-0036 (risk-tier work rides the batch — amends ADR-0026), ADR-0037
  (Phoenix 1.8 / LiveView 1.x as a security upgrade).
- **The risk-tier delivery rule was withdrawn mid-sprint (ADR-0036).** The
  ADR-0026 exception requiring ledger/money math, security changes and
  dependency updates to ship as dedicated small PRs with real human review did
  not survive contact with a single reviewer: it was deviated from three times
  in two days on this one branch. Risk-tier is now an attention label
  governing review depth, not PR granularity, and the compensating controls
  (TDD-first with exact `Decimal` expectations, every gate green) became
  blocking. ADR-0028, -0029 and -0030 carried undelivered follow-on slices
  still citing the withdrawn clause; their delivery bullets are annotated in
  place.
- **Dependency security was in a materially worse state than anyone knew.**
  An advisory-aware `mix hex.audit` reported **15 advisories on `main`, five
  HIGH** (mint, hpax, cowlib, phoenix) that **neither CI audit gate caught**:
  `hex.audit` runs pinned to Hex 2.4.1 by deliberate design (2.5's advisory
  gating has no ignore mechanism), making it retirement-only, and
  `mix deps.audit`'s database does not carry them. The batch closed 13 of 15
  — the tree is down to two cowlib entries, neither HIGH, both without an
  upstream fix and already documented as tolerated in `ci.yml`.
- **Phoenix 1.8 cost almost nothing, against expectation.** The last HIGH
  (`EEF-CVE-2026-56811`) had no fix in the 1.7 line, so the upgrade was
  unavoidable. It changed **no application code** — the codebase already used
  the idioms LiveView 1.x requires — and needed only `lazy_html` as a test
  dependency plus unlocking an orphaned `castore`. Because `ConnTest` and
  `LiveViewTest` bypass the HTTP server and never run JavaScript, acceptance
  included a real Chromium session confirming the LiveView client connects on
  four routes with no console errors.
- **CI gained the gates it was documented to have.** The MCP companion's
  `npm test` / `npm run build` had been required by AGENTS.md but never run in
  CI; they run now, with `--ignore-scripts` on the install. Both workflows
  declare least-privilege `permissions`.
- **Structural finding, unchanged and now overdue.** The two parallel epic
  structures (`epics.md` E1–E19 vs. the GitHub tracker set) were partly
  reconciled during this sprint — 17 previously unattached issues were
  attached to their trackers — but the structural decision itself (cross-
  reference the two, or dissolve one) is still the owner's and still open.
  `#321` (roadmap index) remains stale; closing it needs its "working
  agreement" section preserved somewhere first.
## Implementation Status — reconciled with code (2026-08-19, Sprint 7 close-out)

Verification basis: the merge commits on `main` (bb3d728..80d3e7e, PR #716
rebase-merged), the post-merge open-issue list, and the remote tag list.

**Shipped by Sprint 7** — sixteen issues closed by the merge's keywords:
the review conditions (#706), the five-defect UI set (#700–#704), the design
engagement spec (#707), the transaction history rework (#414), the
`/cashflow` parent (#672), the data-quality predicates (#705), refresh-on-
write for derived values (#710, #711), the three signed decisions (#708,
#709, #712), and the PerformanceTest flake (#722). #471 was closed by hand as
invalidated (ADR-0024), #321 by hand as superseded (ADR-0042). Tag `0.7.0`
(annotated) on `80d3e7e`.

**The FR Coverage Map above is updated in this pass** (FR-11, FR-37, FR-38,
FR-39/40, UX-DR row): the two-way-rule debt that survives Sprint 7 is exactly
#731 (`?since=` human view) and #732 (`fields=` column picker), both due by
the end of the next batch. The Sprint-7 walkthrough findings #729 and #730
and the design-engagement issues #717–#721/#723 attach to #356.

Retrospective: `sprint-7-retro-2026-08-19.md`. Close-out ledger and the
process findings live there and in `sprint-status.yaml`'s log; this section
records only what changed in the requirement registry.

## Implementation Status — reconciled with code (2026-12-04, Sprint 34 close-out)

Verification basis: the plan `sprint-plan-2026-12-03-sprint34.md`,
adopted by the merge of its planning PR, which signed ADR-0062's amendment
of 2026-12-03 (FR-60's third pass, idea I63); `main` at `6631c32` when the
build began; one sprint PR, #1580, not merged at this record. The next
planning PR records its merge.

**Shipped by Sprint 34.**

- **One content per size** (Lanes C and G): every S the same short form
  at every width; M for `data_quality`, `due`, `off_target` and `movers`
  (contract entry 35) and M companions for „Gesamtwert“, „Snapshots“ and
  „Kennzahlen“, each from its kind's existing read; a row's tiles share
  their title, figure, line and footer lines; what does not fit is left
  out whole; the template „Überblick“'s new layout.
- **Rename and delete on the screen** (Lane E, **#1567**): the edit bar's
  „Name“ field stored with the layout by „Fertig“, and „Dashboard löschen
  …“ through the app's delete dialog held to its dry run, both journaled
  as the API's are.

**The records amended by the build:** DESIGN.md's content table and the
handbook in English and German; no migration, no computation version.
FR-60's row carries one clause. The exit criteria (plan D-1) are in
`sprint-status.yaml`'s Sprint 34 entry and the Sprint 34 retrospective.

## Implementation Status — reconciled with code (2026-11-26, Sprint 32 close-out)

Verification basis: the plan `sprint-plan-2026-11-25-sprint32.md`, adopted
by the merge of its planning PR #1559, which signed ADR-0062's amendment of
2026-11-25 (FR-60's second slice; ideas I57 to I59 and I61, with I62);
`main` at `dd10782` when the build began; two stacked PRs under the plan's
D-9: #1564, merged by the owner's rebase at 06:43 UTC on 2026-11-26
(main's CI run 2128 green on `08cc1b59`, release 2026.11.27), and #1565,
rebased onto `main` after it and not merged at this record. The next
planning PR records #1565's merge, its CI run and its calendar release.

**Shipped by Sprint 32.**

- **Maintenance** (Lane M): `version-report-2026-11-25-sprint32.md`; OTP
  27.3.4.20 and Debian bookworm 20261123 in every pinned place; postgrex
  0.23.0.
- **The others make room** (Lane E, idea I58): the arrangement as a pure
  function, the edit mode's note at the widget with „Rückgängig“,
  `arrange: "push"` on the API and the MCP put, Apple's families S, M, L
  and XL on rows of a fixed height.
- **The periods** (Lane T, idea I59): one vocabulary on every period
  route, own periods and the quick choice stored and journaled over API
  and MCP, the period menu, pins by reference.
- **Starters, the gallery, „Zeile“** (Lane S, ideas I57 and I61): a
  dashboard's own view and its template, the size „Zeile“, the starters
  stored once at boot, the gallery „Neues Dashboard“ and the themes
  „Krypto Lover“ and „Rücksetzer“ with three new kinds.
- **One look for every widget** (Lane L, idea I62): one surface with
  hairlines, the anatomy as shared components, every kind on it, the
  widget catalogue in the docs with its gallery.
- **Wealth's tabs as starter dashboards** (Lane W, idea I57): Bestände,
  Allokation & Ziele, Snapshots and Risiko, their sections moved into 15
  section kinds that Wealth's tabs draw with too, no figure changed
  (D-7); Wealth's polish lines (#1366) fixed in the moved code.

**The records amended by the build:** ADR-0062's note of 2026-11-25 (the
arrangement follows board 01 ②); four migrations (the dashboards' grid,
the stored periods, a dashboard's view and template, the starters' seed
table), none re-deriving a stored figure; lock table rows 31 and 32, rows
27 and 30 amended. FR-60 above carries one clause on its inventory line
and one on its row.

**The exit criteria (plan D-1)** are recorded with their evidence in
`sprint-status.yaml`'s Sprint 32 entry and in the Sprint 32 retrospective.
Criterion 6 passes with one clause narrowed: the UAT persona walked four of
Sprint 31's seven window sizes. No real phone was at hand.

**Registry rows this batch moves:**

- **FR-60:** its second slice shipped (#1562, closed by #1565); FR-60 stays
  open for Cashflow, Steuer and Prognosen and for I60's widgets (#1563,
  behind ADR-0063); #1482 was closed by hand at the planning merge,
  answered by the amendment's point 6, and #1481 stays open; #1567 (S2,
  older: no screen renames or deletes a dashboard) is filed. Its row and
  its inventory line above.
- **The Tracker Index:** no epic's scope moved; E5's line records that
  #1562, #1563 and #1567 sit in #418's area without a parent, because
  #418 holds GitHub's 100 sub-issues.

No other row's issue column names an issue this sprint closed, and no
other row's status moved.

**Two-way coverage.** Every new capability ships over the API and the
companion with its view in the same PRs: the periods (`/api/v1/periods`,
`/periods/quick`, `portfolixir.periods.put`, `dashboards.list`), the
arrangement (the `PUT` and the MCP put), a dashboard's `view_id` and
`template` (the API and the MCP put) and the widget kinds (the API's
catalogue; the companion has no kind list by design). No agent-only
capability is open.

**The idea list:** I57 (four of Wealth's seven tabs), I58, I59, I61 and
I62 are built; I60 waits for ADR-0063; I56's other screens follow pass by
pass.

## Implementation Status — reconciled with code (2026-11-23, Sprint 31 close-out)

Verification basis: the plan `sprint-plan-2026-11-21-sprint31.md`, adopted
by the merge of its planning PR #1478, which signed ADR-0062 (FR-60),
ADR-0022's and ADR-0051's amendments of 2026-11-21 and I46's identity
sentence; `main` at `01542f7` when the build began; two stacked PRs under
the plan's D-9, #1483 and #1486 (based on #1483), neither merged at this
record. The next planning PR records their merges, their CI runs and their
calendar releases.

**Shipped by Sprint 31.**

- **Maintenance** (Lane M): `version-report-2026-11-21-sprint31.md`;
  phoenix 1.8.17, bandit 1.15.0 (#1476) and Playwright 1.65.1 in
  `test/browser` (#1477); the walks launch the pinned release's headless
  shell by default (M2); every test database collates in `C.UTF-8`
  (#1475, M3); a worktree's `deps` cannot change the main checkout's (M4);
  the privacy walk at its cause, the 60 s bound unmoved (#1474, M5).
- **One lock order** (Lane K, risk tier stored data; #1470): a news scope's
  lock takes its security or category first; a security's delete takes
  its items' heirs before them (lock table rows 28 and 29).
- **A close of 0 or below is no price** (Lane Z, risk tier money math;
  #1473): the walk and every price read skip it; six analytics moved a
  computation version.
- **Faster charts, step 2** (Lane P, idea I34): the default period warmed,
  a memo hit drawn without the skeleton.
- **Every function a widget, the first slice** (Lane D, FR-60, #1480): the
  catalogue, the stored dashboards and their API and MCP tools, the
  dashboard page at `/` with the Overview's cards and four more widgets,
  one period above it, the edit mode and the menu; the Overview's polish
  lines (#1358) fixed in its widgets.

**The records amended by the build:** ADR-0051's note "Built (Sprint 31,
Lane Z)"; ADR-0039's amendment of 2026-11-21 (P1's warm-up); ADR-0061's
amendment of 2026-11-21 („Tag“'s `P` within 7 days; twins in one half).
FR-41, FR-53 and FR-60 above each carry one clause pointing at them. The
dashboards table is new; no stored row is re-derived.

**The exit criteria (plan D-1)** are recorded with their evidence in
`sprint-status.yaml`'s Sprint 31 entry and in the Sprint 31 retrospective.
Criterion 4's real-phone check is open: no phone was at hand.

**Registry rows this batch moves:**

- **FR-60:** its first slice shipped (#1480, closed by #1486); FR-60 stays
  open for the other screens' passes; ADR-0062 §13's deferred asks are
  #1481 and #1482 (`needs-decision`), its row and its inventory line
  above.
- **FR-41:** unchanged and complete; #1473 is answered (D-5) and closed by
  #1483, a clause on its row.
- **FR-53:** unchanged and complete; its chart is warmed and drawn from the
  memo without the skeleton (Lane P), a clause on its row.
- **FR-11:** gains **#1485**, an older S1 candidate the money lens filed
  (`needs-decision`; ADR-0040 §2).
- **The Tracker Index:** no epic's scope moved; E5's line records that
  #418 carries #1480, #1481 and #1482 and holds GitHub's 100 sub-issues,
  so the filing #1485 sits under #416, beside #1470; #1473 sits under
  #418, and #1474 and #1475 under #420.

No other row's issue column names an issue this sprint closed, and no
other row's status moved.

**Two-way coverage.** FR-60 ships its catalogue and dashboards over the
API and the companion with the page at `/`, in the same PR. Lane Z
changes figures the existing reads already serve; Lanes M and P add no
capability. No agent-only capability is open.

**The idea list:** I56's first slice, I34's step 2, I46 and I47's rule are
built; I56's other screens and I47's moving of the forms follow pass by
pass.

## Implementation Status — reconciled with code (2026-11-19, Sprint 30 close-out)

Verification basis: the plan `sprint-plan-2026-11-15-sprint30.md`, adopted
by the merge of its planning PR, which signed ADR-0061 (FR-59) and the
story workflow's two added rules; `main` at `8ec5723` when the build began;
one sprint PR under the plan's D-8, #1471, not merged at this record. The
next planning PR records its merge, its CI run and its calendar release.

**Shipped by Sprint 30.**

- **Maintenance** (Lane M): `version-report-2026-11-19-sprint30.md`;
  Playwright 1.65.0 in `test/browser` (#1463), PostgreSQL 18.7 in Compose
  and CI, `sobelow` 0.19.0 (dev and test only); the project-wide sweeps
  carry one tag, held by an invariant (M2); the worktree helper registers
  the gettext merge driver (M3); #1460's flaky scheduler test and the
  cascade test's timeout (#1467) fixed at their causes (M4, M5); the Wealth
  chart's first paint and period switch measured
  (`perf-2026-11-19-wealth-chart.md`, M6, I34's step 2).
- **One lock order** (Lane K, risk tier stored data; #1457): a news fetch,
  a feed's write, the matcher, a promotion and a label write take the
  securities (or the category) before any news row, as a security merge
  does.
- **The shipped Inter and the Shell pass** (Lane F): the app serves its own
  variable Inter with its licence, and the walks require it (F1, #1221);
  six lines of #1357 (F2).
- **The API and MCP pass** (Lane A, #1356): `crashes.rankings` slim by
  default with `projection=full` (A1, idea I45); the news lines (A2); the
  rest the list could lose without a decision (A3, with #951 and #1258);
  the database refuses negative taxes (A4, risk tier stored data).
- **Tops and flops per calendar window** (Lane T, risk tier money math;
  FR-59, #1465): T1 to T3.
- **Where the axis starts, and the Wealth pass** (Lane W): the axis-break
  mark and „Achse: Ausschnitt · ab 0“ (W1, idea I43, #1466); twelve lines
  of #1366 and the review seed's two cases (W2).

**The records amended by the build:** ADR-0058's amendment H1 (the slim
default); ADR-0051's amendment of 2026-11-19 (an unvalued baseline day and
a close of 0 or below counted, computation version 6; #1472, an older S1);
ADR-0061's amendment of 2026-11-19 (the money side's day `D` bounded; §9's
`id`; a contribution of exactly 0 in neither half; §6 item 7 narrowed);
ADR-0056 §5, §9 and E2's wording. FR-41, FR-53 and FR-59 above each carry
one clause pointing at them. A4's CHECK changes no stored row; no stored
row is re-derived.

**The exit criteria (plan D-1)** are recorded with their evidence in
`sprint-status.yaml`'s Sprint 30 entry and in the Sprint 30 retrospective.
No criterion counts open issues.

**Registry rows this batch moves:**

- **FR-59:** shipped (#1465); FR-59 is complete, its row and its inventory
  line above.
- **FR-53:** unchanged and complete; its chart gains the axis-break mark
  and the axis switch (#1466, I43), a clause on its row.
- **FR-41:** unchanged and complete; ADR-0051's amendment fixes #1472 and
  leaves #1473 (`needs-decision`) on its row.
- **The Tracker Index:** no epic's scope moved; #1457 and the filing #1470
  sit under #416, #1465, #1466 and the filings #1472 and #1473 under #418,
  and #1460, #1467 and the filings #1474 and #1475 under #420.

No other row's issue column names an issue this sprint closed, and no
other row's status moved.

**Two-way coverage.** FR-59 ships read, routes, tool and the Overview's
card together. W1 changes how a figure is drawn, not a figure, so the API
and the companion are untouched. A1 and A2 change only agent-facing reads.
No agent-only capability is open.

**The idea list:** I32, I43 and I45 are built; I34's step 2 is measured
and waits to be planned with its numbers.

## Implementation Status — reconciled with code (2026-11-13, Sprint 29 close-out)

Verification basis: the plan `sprint-plan-2026-11-12-sprint29.md`, adopted
by the merge of its planning PR #1449, which signed ADR-0059 and ADR-0060
(FR-58), ADR-0048's amendment of 2026-11-12 and the amendments of ADR-0056
and ADR-0058 of 2026-11-12; `main` at `55f08ce` when the build began; three
stacked PRs under the plan's D-10: PR 1 #1458 and PR 2 #1461, merged in
order on 2026-11-13 (CI runs 2010 and 2011 green, releases 2026.11.16 and
2026.11.17), `main` at `69b3b87`; PR 3 #1462, not merged at this record.
The next planning PR records its merge, its CI run and its calendar release.

**Shipped by Sprint 29.**

- **Maintenance** (Lane M): `version-report-2026-11-12-sprint29.md`;
  `dialyxir` 1.4.9 (dev and test only); the companion image on Node
  26.13.1; one settle helper for every browser walk, asserted (M2); the
  heap-cap flake (M3, #1440) and the S1 it found, two import tests setting
  the heap cap under a key nothing reads (#1459); blocked site storage no
  longer stops the page from connecting (M4, #1439).
- **The news layer's first-fill fixes** (Lane N, risk tier stored data): a
  rating re-rates the unpromoted items it covers (N1, #1444); an entry's
  and an event's link hold 2,048 characters (N2, #1443); the Research tab
  shows and its form writes an entry's headline, event type and tone (N3,
  N4), the view Sprint 28's close-out found owed.
- **Any security with a stored quote as a benchmark** (Lane B, #1416): one
  rule for every read and setting (B1), both pickers grouped (B2).
- **The crash rankings** (Lane C, risk tier money math; FR-54, #1421): C1 to
  C7.
- **The data-quality pair and the logo tools** (Lane D): `implausible_quote`
  over every security with a priced booking, each finding with `held` (D1,
  #1414); the Overview counts held findings first (D2, #1417);
  `portfolixir.securities.logo_put`, `logo_discover` and `logo_delete`
  (D3, #1413).
- **The stack faster and lighter** (Lane P): the bands read memoised per
  fixed period and request (P1, I34's step 1); translucent bands (P2,
  I33).
- **The layout gate** (Lane L, #1435): one shared control bar, the seven
  bars that broke the edge rule moved onto it, a walk over every page
  measuring every labelled bar in Inter and in DejaVu Sans, a static check,
  and the open-prose rule.
- **The Bitcoin cycles** (Lane H, risk tier outbound caller; FR-58, #1450),
  on PR 3: H1 to H9.

**The records amended by the build:** ADR-0056 E1 and E2 (a block's removal
stands; a new entry reads the members' current tiers; E2's 422 key);
ADR-0058's closing-act amendment (the full tie's order, the universe
`held`); ADR-0052's dated note for #1414; ADR-0059 §4, §6 and §7 and
ADR-0060 §4 (a stored tip bounds the next; the own URL's path is never
stored). FR-54 and FR-58 above each carry one clause pointing at them. N1
re-rates stored unpromoted news items in the rating's transaction, as E1
signs; no other stored row is re-derived.

**The exit criteria (plan D-1)** are recorded with their evidence in
`sprint-status.yaml`'s Sprint 29 entry and in the Sprint 29 retrospective.
No criterion counts open issues.

**Registry rows this batch moves:**

- **FR-54:** shipped (#1421, with #1416); FR-54 is complete, its row and its
  inventory line above.
- **FR-58:** shipped with PR 3 (#1450); complete once PR 3 merges, its row
  and its inventory line above. Its deferred asks #1451 to #1456 stay open.
- **FR-52:** unchanged and complete; the Research tab's view, Sprint 28's
  coverage finding, shipped (N3, N4).
- **The Tracker Index:** no epic's scope moved; #1414, #1443, #1444 and the
  filing #1457 sit under #416, #1416, #1417, #1421 and #1450 under #418,
  #1413 under #419, and #1435, #1439, #1440 and the filings #1459 and
  #1460 under #420.

No other row's issue column names an issue this sprint closed, and no
other row's status moved.

**Two-way coverage.** The Research tab's view, due by the end of this
sprint, shipped. FR-54 and FR-58 ship read, tools and screen together; D3
gives the agent the logo actions the screen already had. No agent-only
capability is open.

**The idea list:** I12, I24 and I33 are built, and I34's step 1; I34's
step 2 stays open; I45 is captured.

## Implementation Status — reconciled with code (2026-11-10, Sprint 28 close-out)

Verification basis: the plan `sprint-plan-2026-11-08-sprint28.md` and its
amendment `sprint-plan-2026-11-08-sprint28-amendment.md`, each adopted by
the merge of its planning PR, which signed ADR-0058 (FR-54, built in
Sprint 29), the amendment's D-A1 (#1432) and D-A2 (#1433, FR-53 amended);
`main` at `05cefb1` (the planning merges and the owner's idea-list
commits, docs only) after the branch's rebase; and the sprint PR #1436,
one PR under the plan's D-10, not merged at this record. The next
planning PR records its merge, its CI run and its calendar release.

**Shipped by Sprint 28.**

- **Maintenance** (Lane M): `version-report-2026-11-09-sprint28.md`;
  `floki` 0.38.5, test only (Dependabot #1392); the log-noise check's two
  sources quiet under load (M2, #1425).
- **The quote sync's three gaps** (Lane Q): a "Manual" or "None" feed and
  a retired security skipped by the full sync (Q1, #1410); an answer in
  another currency than the security's refused and stored nowhere (Q2,
  #1411); the provider's stated currency kept on the security and listed
  in `currency_mismatch` over API, MCP and the Overview (Q3, #1415).
- **The news layer's second half** (Lane N, risk tier security; FR-52,
  #1420; the flaky #1424 fixed with it): labels (N1), labels in the reads (N2), the consumer
  cursor (N3), `news.assign` (N4), promotion to a note (N5), the dossier's
  news block (N6), the page „Nachrichten“ with the registry read (N7),
  the security's tab (N8), the note pins (N9), the documentation and
  ADR-0056's amendment (N10).
- **The version** (Lane V; FR-55, #1429): the read and its tool (V1), the
  sidebar's foot (V2).
- **The stacked chart, second round** (Lane S): the filter in the bands
  (S1; FR-56, #1427), the screen with its sign-changing band (S2, #1426,
  three lines of #1366), the period kept in the address and the browser
  (S5, #1432), the privacy mode's shape-keeping stack (S6, #1433), the
  per-band return (S3; FR-57, #1428) and the TTWROR lines (S4). The plan's
  cut line (D-10) did not apply: the PR stood under 70 commits when Lane S
  reached S3.

**ADR-0056 was amended on 2026-11-09 by the build** (D1 to D10), adopted
by the sprint PR's merge; FR-52 above carries one clause pointing at it.
The labels, consumers and promotion columns are new, so no stored row is
re-derived; the migration on `security_notes` adds four nullable columns.

**The exit criteria (plan D-1)** are recorded with their evidence in
`sprint-status.yaml`'s Sprint 28 entry and in the Sprint 28 retrospective.
No criterion counts open issues.

**Registry rows this batch moves:**

- **FR-52:** its second half shipped (#1420); FR-52 is complete, its row
  and its inventory line above.
- **FR-53:** its privacy amendment shipped (#1433), with the older S1
  #1438.
- **FR-55, FR-56, FR-57:** shipped (#1429; #1427 with #1426; #1428), their
  rows and inventory lines above. FR-56's line is reconciled: the API's
  filter for the unclassified remainder is `category_id=unclassified`, the
  key its bands already carried, not `none`.
- **FR-54:** unchanged, planned for Sprint 29 (#1421).
- **The Tracker Index:** no epic's scope moved; #1410, #1411, #1415 and
  #1420 sit under #416, #1426, #1427, #1428, #1432, #1433 and #1438 under
  #418, #1424, #1425, #1429 and the close-out's filings #1439 and #1440
  under #420.

No other row's issue column names an issue this sprint closed, and no
other row's status moved.

**Two-way coverage.** FR-52's human view, due by the end of this sprint,
shipped (the page, the tab, the pins). One gap remains and is this
close-out's finding: a promoted note's headline, event type and tone are
written over API and MCP and drawn on the chart, but the Research tab does
not show them; its view is Sprint 29's, with a board first. FR-55, FR-56
and FR-57 ship read, tools and screen together.

**The idea list:** I21, I27, I28 and I29 are built.

## Implementation Status — reconciled with code (2026-11-08, Sprint 27 close-out)

Verification basis: the plan `sprint-plan-2026-11-07-sprint27.md`, adopted
by the merge of its planning PR, which signed
[ADR-0056's amendment of 2026-11-07](../../docs/decisions/0056-news-layer-fetched-matched-stored-labelled-outside.md#amendment-of-2026-11-07-what-the-first-sprint-needs-and-nothing-decided-by-order)
(B1 to B8), I23's decisions D-4 and D-5 and the `AGENTS.md` corrections of
2026-11-07; `main` at `6a336d7` (the planning merge and the owner's triage
of 2026-11-07, docs only) when the branch was cut, unmoved at this record;
and the sprint PR #1422, one PR under the plan's D-10, not merged at this
record. The next planning PR records its merge, its CI run and its
calendar release.

**Shipped by Sprint 27.**

- **Maintenance** (Lane M): `version-report-2026-11-07-sprint27.md`;
  `saxy` 1.7.0, new, taken by N1 for the news parser, audited and pinned
  exactly, and registered in the dependency-class backstop. No other
  version moved.
- **The news layer's first half** (Lane N, risk tier security; FR-52,
  #1405): the parser with its attack fixtures first (N1), the tables and
  a security's news identity (N2), the fetcher and the scheduler (N3),
  identity and the matcher (N4), sources, tiers and stories (N5),
  retention and health (N6), the reads and their budgets (N7), the writes
  (N8), the documentation (N9). Agent-only by ADR-0056 §11.
- **The stacked chart** (Lane S; FR-53, #1419): the bands in the walk
  (S1), their read in the performance family's three forms and two tools
  (S2), the chart on Wealth on board 01, A (S3).

**ADR-0056 was amended on 2026-11-08 by the closing act**, adopted by the
sprint PR's merge: C1, a primary story is anchored; C2, a merge's survivor
is chosen by tier first; C3, `since` reads `scope_at`; C4, yield is not
answered before promotion; C5, the digest counts what it hid and defaults
to 12 rows; C6, the operator's user agent goes to the SEC only; C7, what
`err_24h` counts. FR-52 above carries one clause pointing at it. The news
tables hold nothing on an instance before the merge, so no stored row is
re-derived; `scope_at`'s migration backfills it from `first_seen_at`.

**The exit criteria (plan D-1)** are recorded with their evidence in
`sprint-status.yaml`'s Sprint 27 entry and in
`sprint-27-retro-2026-11-08.md`. No criterion counts open issues.

**Registry rows this batch moves:**

- **FR-52:** its first half shipped (#1405), the second half's issue
  named (#1420), its row and its inventory line above.
- **FR-53:** shipped (#1419), its row and its inventory line above.
- **FR-54:** its issue named (#1421); planned for Sprint 28, unchanged.
- **The Tracker Index:** no epic's scope moved; #1405 and #1420 sit under
  #416, #1419 and #1421 under #418, and the re-check's #1423 under #420.

No other row's issue column names an issue this sprint closed, and no
other row's status moved.

**Two-way coverage.** Nothing earlier is overdue: Sprint 26 left nothing
agent-only. From this sprint, FR-52's first half is agent-only by
ADR-0056 §11, with its reason stated; its human view (§10: the feeds and
their health, a security's stories, the unassigned and ambiguous queue)
is due by the end of Sprint 28 (#1420), and a missing view then is that
close-out's finding. FR-53 ships its read, its tools and its screen
together.

**The idea list:** I23 is built; I21's row records that the first half
is built and the second is Sprint 28's.

## Implementation Status — reconciled with code (2026-11-06, Sprint 26 close-out)

Verification basis: the plan `sprint-plan-2026-11-06-sprint26.md`, adopted
by the merge of its planning PR, which signed
[ADR-0057](../../docs/decisions/0057-what-a-switch-cost-the-purchase-the-money-went-into.md)
(I18 mode 3) and the amendments of ADR-0056 and ADR-0044 of 2026-11-06;
`main` at `ef4c35d` when the branch was cut, unmoved at this record; and
the sprint PR #1406 (`agent/claude/sprint-26`), one PR under the plan's
D-9, not merged at this record. The next planning PR records its merge,
its CI run and its calendar release.

**Shipped by Sprint 26.**

- **Maintenance** (Lane M): `render_cell`'s four clauses as HEEx and
  `sobelow` 0.16.0 → 0.18.1 with no skip added (M1, #1365's line; it
  supersedes Dependabot #1391); `lazy_html` 0.1.14 (test only) and
  `version-report-2026-11-06-sprint26.md` (M2).
- **The screens Sprint 25 owed** (Lane V): the security page's tab
  „Prognosen“ (V1) and Wealth's „Prognosen“ with the calibration report
  (V2), #1401; "After the sale" on Cash flow → Trades and a security's
  Trades tab (V3), #1402; the three cascading deletes confirming in the
  app's own dialog from the dry run (V4), #1403.
- **What a switch cost** (Lane R): ADR-0057's rule as one pure function
  (R1), `include=reinvestment` on the read and its tool with contract entry
  26 (R2), the fourth comparison on the screen (R3), #1402.
- **The privacy mode** (Lane P): FR-51, #1404 (P1 to P3).

**ADR-0057 was amended on 2026-11-06 by the closing act**, adopted by the
sprint PR's merge: same-day ties are split pro rata, never by booking id;
a refund on the sale's day attaches to that day's sales; amounts are exact
fractions until shown; the taxes' face-value bias is named. FR-50 above
carries one clause pointing at it. Nothing is stored, so every read
re-derives under the amended rule.

**The exit criteria (plan D-1)** are recorded with their evidence in
`sprint-status.yaml`'s Sprint 26 entry and in
`sprint-26-retro-2026-11-06.md`. No criterion counts open issues.

**Registry rows this batch moves:**

- **FR-46, FR-47:** their human view shipped (#1401), their row above.
- **FR-50 and its mode 3:** the view and mode 3 shipped (#1402), their
  rows above.
- **FR-51:** shipped (#1404), its row above.
- **The Tracker Index:** no epic's scope moved; #1403 sits under #417.

No other row's issue column names an issue this sprint closed, and no
other row's status moved.

**Two-way coverage.** Nothing agent-only is overdue: Sprint 25's three
deadlines (F1, I18, F21) are met by Lane V. Two notes: the predictions'
model chips and the benchmark-unflag count read two small context
functions with no API route of their own, both derivable from
`GET /api/v1/predictions`; the screen's delete holds the dry run's answer
while the API's delete does not (a line on #1356 with its recommended
answer). FR-51 has no API or MCP coverage by its plan's D-4.

**The idea list:** I18 (mode 3 and the view) and I22 are built; F1's and
F21's views are recorded on their rows.

## Implementation Status — reconciled with code (2026-11-05, Sprint 25 close-out)

Verification basis: the plan `sprint-plan-2026-11-05-sprint25.md`, adopted
by the merge of its planning PR #1394, which signed
[ADR-0055](../../docs/decisions/0055-predictions-scored-for-calibration.md)
(gate B4.2, idea F1); `main` at `79d37c4` when the branch was cut (it has
since moved by the docs-only `f36f29f`, ADR-0056 proposed); and the sprint
PR #1398 (`agent/claude/sprint-25`), one PR under the plan's D-9, not
merged at this record. The next planning PR records its merge, its CI run
and its calendar release.

**Shipped by Sprint 25.**

- **Maintenance** (Lane M): Elixir 1.18.6 → 1.19.7 on OTP 27.3.4.19 (M1,
  #1390, which the planning PR's keyword had already closed); the sync
  re-arm flake's cause named, the test's own race, fixed in the test (M2,
  #1365's line); `version-report-2026-11-05-sprint25.md` and Debian
  bookworm 20261104 in both images (M3).
- **The home-screen icon** (Lane W): an opaque 180 × 180
  `apple-touch-icon.png` from the shipped icon in the light palette
  (board 01, A), linked in the root layout and served without a session
  (W1, the owner's report of 2026-11-05; #1357's comment line).
- **What a sale missed** (Lane S): one window-return function in EUR (S1)
  and FR-50 over API and MCP (S2, #1397).
- **Predictions and calibration** (Lane F): FR-46 and FR-47 as ADR-0055
  narrows them, over API and MCP, with the `position_review` prompt (F1 to
  F5, #1395).
- **The news convention** (Lane N): idea I13's date is a note's `as_of`,
  written into `notes.append` and `docs/integration` (N1; no field).
- **Dry-run deletes** (Lane X): `dry_run` on the three cascading deletes,
  the real delete rolled back (X1, #894, idea F21).

**ADR-0055 was amended on 2026-11-05 by the closing act**, adopted by the
sprint PR's merge: the start close is the last close on or before the day
made, a resolution waits for its end close, and a prediction's fixed rate
is a fraction up to 1. FR-46 and FR-47 above each carry one clause
pointing at it. Nothing is stored, so every prediction re-resolves under
the amended rules at its next read.

**The exit criteria (plan D-1)** are recorded with their evidence in
`sprint-status.yaml`'s Sprint 25 entry and in
`sprint-25-retro-2026-11-05.md`. No criterion counts open issues.

**Registry rows this batch moves:**

- **FR-46, FR-47:** shipped agent first (#1395), their row above; gate
  B4.2's only follow-ups are per-source calibration (#1396) and the human
  view (Sprint 26).
- **FR-50:** shipped agent first (#1397), its row above; mode 3 needs its
  own decision.
- **The Tracker Index:** E20's line records that FR-46 left gate B4.2,
  and E25's that #894, one of its triage's follow-ups, closes. No epic's
  scope moved.

No other row's issue column names an issue this sprint closed, and no
other row's status moved.

**Two-way coverage.** Agent-only by the plan's D-7, with its reason (data
that accumulates comes first, screens second), and due by the end of
Sprint 26: FR-46 and FR-47 (a security's predictions on its page; the
calibration block), FR-50 (the sale rows with their spans) and F21 (delete
confirmations that name what a delete removes). Nothing from an earlier
sprint is overdue.

**The idea list:** F1, F21, I18's modes 1 and 2 and I13's convention are
built; I18's mode 3 stays `worked-out`, its ADR owed by Sprint 26's
planning PR; F32's first prompt, `position_review`, is built.

## Implementation Status — reconciled with code (2026-11-05, Sprint 24 close-out)

Verification basis: the plan `sprint-plan-2026-11-04-sprint24.md`, adopted
by the merge of its planning PR, which signed ADR-0017's amendment of
2026-11-04 (#1378, answer (a)) and ADR-0046's amendment of 2026-11-04
(I17); `main` at `a1fd4da`; and the sprint PR #1388
(`agent/claude/sprint-24`), one PR under the plan's D-6, not merged at this
record. The next planning PR records its merge, its CI run and its calendar
release.

**Shipped by Sprint 24.**

- **Maintenance** (Lane M): the browser tests run in CI on a Playwright
  pinned in `test/browser`'s own lockfile, a `browser` job beside the
  others, audited in `advisories` (M1); BMAD tea re-pinned to v1.27.3 and
  v3 declined with bmb's read (it needs the unreleased BMAD v7 core, M2);
  `version-report-2026-11-05-sprint24.md` (M3); Elixir 1.19.7 green in CI
  on a scratch branch but not the mechanical bump, so filed as #1390 (M4).
- **The journal** (Lane J): a delete's `after` is null (J1, #1378); the
  read and its tool take `since=`, the family's paged delta (J2); the page
  takes it in its URL and in the field „Seit“ (J3).
- **The position dossier** (Lane D): FR-49 (D1, #1386).
- **The costs beside the benchmark gap** (Lane B): `costs_paid` on every
  comparison (B1, #1387) and its line on Wealth (B2).
- **The owner's screen reports** (Lane P): Wealth's sunburst returns to
  its total, „Beitrag je Position“ takes its rows where its columns stop
  fitting, the holdings table's name column gets #1145's anatomy (P1,
  #1366's three lines, under one board commit); the rail's collapsed
  state survives a full load and a live redirect (P2, #1357's line).

**The exit criteria (plan D-1)** are recorded with their evidence in
`sprint-status.yaml`'s Sprint 24 entry and in
`sprint-24-retro-2026-11-05.md`. No criterion counts open issues.

**Registry rows this batch moves:**

- **FR-49:** shipped (#1386), its row above.
- **FR-28:** a delete's `after` is null (#1378) and the journal takes
  `since=` on all three of its surfaces.
- **FR-9:** the comparison carries `costs_paid` and its screen line
  (#1387).
- **The Tracker Index:** unchanged; I16 rides #416, and no epic's scope
  moved.

No other row's issue column names an issue this sprint closed, and no
other row's status moved.

**Two-way coverage.** Nothing is recorded: the dossier's parts each have
their screen (the security page; the Classifications page for the
targets), the journal's `since` its field, `costs_paid` its line.

**The idea list:** I7, I16 and I17 are built; F1 stays `discussing` with
the owner's question (D-10) in its row.

## Implementation Status — reconciled with code (2026-11-03, Sprint 23 close-out)

Verification basis: the plan `sprint-plan-2026-11-02-sprint23.md`, adopted
by the merge of its planning PR, which signed ADR-0053's amendment of
2026-11-02 (#1371, answer (b)); `main` at `6687a5a` after the sprint PR's
merge, CI green in every job; and the stacked PR's branch, not merged at
this record. Under the plan's D-6, Sprint 23 runs as two PRs, each under 90
commits and each merged by the owner's button, in order:

- the sprint PR #1377 (Lanes E, M and R and their closing act): 42
  commits, merged by rebase at 06:11 UTC on 2026-11-03, release
  **2026.11.6**; its keywords closed #1370, #1371, #1368, #1369 and #1115;
- the stacked PR #1379 (Lanes V, C and I, their closing act and this
  close-out): rebased onto `main` after #1377's merge and retargeted to
  `main` before the owner's merge was asked for (D-6's new step);
  49 commits, its keywords closing #1375 (C1) and #1376 (C2).

The next planning PR records #1379's merge, its CI run and its calendar
release.

**Shipped by Sprint 23.** The two S1s and two S2s Sprint 22 filed, the
human views the agent got first, the MCP SDK move and I1's later pages.

- **The worktree build** (Lane E, in #1377): the gate-script test no
  longer flips `core.bare` in a linked worktree (#1364's line), a gettext
  merge tool, and a pre-commit hook that refuses a commit tracking a
  symlink. Every commit of the sprint ran its hooks.
- **The S1s and S2s** (Lane R, in #1377): ADR-0053 amended, an edit of a
  stored-cash trade's figures states its cash and the rows edited before
  are listed by `GET /api/v1/transactions/cash_mismatch` (#1371); the CSV
  parser refuses an unreadable time, ADR-0053's dated note (#1370); the
  category result (#1368) and the Trades tab's open lots and sell preview
  (#1369) price by ADR-0010 and name `price_source`.
- **Maintenance** (Lane M, in #1377): the companion on
  `@modelcontextprotocol/server` 2.4 (#1115), every tool byte-identical
  but two protocol refusals, which contract entry 23 states; Elixir
  1.18.6; Sobelow 0.18 (#1346) and `decimal` 3.2.0 declined
  (`version-report-2026-11-02-sprint23.md`).
- **The views the agent got first** (Lane V, in #1379): the Overview's
  three ledger findings and the history filtered by `dq=` (R6's two reads
  and R2's check, V1); the flow list in both merge previews (#957's view,
  V2); the audit journal page (U2, V3).
- **The owner's two reports** (Lane C, in #1379): the ⓘ panels close one
  another and on a click elsewhere (C1); board 04's number colours, rule
  C (C2).
- **I1's later pages** (Lane I, in #1379): Wealth's Allocation tab, Income,
  Snapshots, the security page, Tax, Views, Risk, Classifications and
  Imports, under one board commit. Nothing was cut.

**The seven exit criteria (plan D-1):** 1 and 2 pass (the four issues
closed by #1377's keywords, each identity pinned and seen failing first); 3
passes, every agent-only read has its screen; 4 passes (the schema budget
measured 102,874 / 171,927 / 206,482 bytes after Lane R, under the
unchanged ceilings; 102,874 / 171,929 / 206,484 on #1379's final head); 5
passes with the note that C1's browser test runs outside CI, which
installs no browser; 6 passes, no `--no-verify`; 7 passes, no S1 at
promotion and no re-run. No criterion counts open issues. The records, with
the two counts by severity, are in `sprint-status.yaml`'s Sprint 23 entry
and in `sprint-23-retro-2026-11-03.md`.

**Registry rows this batch moves:**

- **FR-5:** the ADR-0053 amendment of 2026-11-02 is built (#1371), and
  R1's dated note (#1370).
- **FR-28:** the audit journal has its human view (V3); #1378 (S2) is
  open beside it.
- **The Tracker Index:** E26's line records Sprint 23's build; the epic's
  scope did not change.

#1368 and #1369 have no row of their own: they bring two surfaces onto
ADR-0010's one valuation rule, which no row's issue column names. #1115 is
a dependency move with no requirement row. No other row's issue column
names an issue this sprint closed, and no other row's status moved.

**Two-way coverage.** Nothing is recorded, for the first time since Sprint
19: R6's two reads and R2's check (V1), A4's flow list (V2) and the audit
journal (V3) each have their screen, and no new capability is agent-only.

**The idea list:** I1 is built (Sprint 22's three pages and Sprint 23's
nine), U2 is built (V3), I7 stays `discussing` with the owner's question in
its row, and I16 stays `triaged`.

## Implementation Status — reconciled with code (2026-11-02, Sprint 22 close-out)

Verification basis: the plan `sprint-plan-2026-11-01-sprint22.md`, adopted
by #1354's merge, and the two PR branches, neither merged at this record.
Under the plan's D-7, Sprint 22 runs as two PRs, each under 90 commits and
each merged by the owner's button, in order:

- the sprint PR #1367 (Lane F, Lane M, Lane R and their closing act): 60
  commits, head `d715e76`, promoted 2026-11-02, CI green;
- the stacked PR #1372 (Lanes A, U and I, their closing act and this
  close-out): 37 commits on `d715e76` before these records, draft.

The next planning PR records the merges, their CI runs and their calendar
releases.

**Shipped by Sprint 22, once the two merge.** Every S1 and every S2 of the
severity pass, and I1 on its first three pages.

- **The flake** (Lane F, in #1367): #1345, #1268 and #1273; Lane F's head
  went green three times in a row with no re-run.
- **The S1s and S2s on money, imports and gates** (Lane R, in #1367): a
  write refuses a JSON number in a financial field (ADR-0003, amended;
  #1291); the write-actor gate reads all 62 writers (#1269, with #1272 and
  #1271); a row already imported into another portfolio is held back
  (ADR-0050, amended; #1313); a legless row is corrected in its stored
  currency (ADR-0015, amended; #1335, with #1337); Income reads the tax
  withheld on interest (D-5; #1309); and #1306, #1305, #1307, #1219,
  #1310, #1311, #1317, #1292, #1290, #1316, #1332, #1331, #1274 and #1293.
- **The API and the shell** (Lanes A and U, in #1372): every capped list
  read says its limit and whether it was cut (#1254); ties break by id and
  a delta read refuses offset beside a cursor (#1294, #1295); #1301,
  #1315; the merge previews list the flows they remove (#957); #1299,
  #1333, #1330, #1343.
- **I1 on board 01** (Lane I, in #1372): method sentences behind a
  section's ⓘ and data notes clamped, on Wealth Holdings, the Overview and
  Cash flow (#1351, #1350, #1336, #1342). **Cut** by the shrink order's
  item 3: the later pages follow in Sprint 23 under the same board.
- **Maintenance** (Lane M, in #1367): BMAD 6.12.4, pre-commit-hooks 6.0.0,
  `@types/node` 26.6.6, OTP 27.3.4.19 and Debian bookworm 20261027; Sobelow
  0.18 declined with its findings (`version-report-2026-11-01-sprint22.md`).

**The five exit criteria (plan D-1):** 1 and 2 pass once the two merge (the
11 S1s are in #1367's Closes lines, the 20 S2s in the two PRs'); 3, the
screens against boards 01 to 03, is pending on the stacked PR's design
critic; 4 passes on #1367 (8 regressions, none an S1) and is pending on the
stacked PR; 5 passes on #1367 and is pending on the stacked PR's head. No
criterion counts open issues. The records, with the two counts by severity,
are in `sprint-status.yaml`'s Sprint 22 entry and in
`sprint-22-retro-2026-11-02.md`.

Criterion 3 passed after the stacked PR's closing act fixed board 01's
one deviation (a note naming several excluded groups now opens with all its
counts); criterion 4: the stacked PR introduced 6 regressions (1 S2, 5 S3),
none an S1, all fixed; criterion 5: every head of both PRs went green with no
re-run.

**Registry rows this batch moves:**

- **FR-2:** the ADR-0015 amendment of 2026-11-01 is built (#1335).
- **FR-6:** the ADR-0050 amendment of 2026-11-01 is built (#1313).
- **The Tracker Index:** E26's line records Sprint 22's build; the epic's
  scope did not change.

The ADR-0003 amendment (#1291) has no row of its own: it is a rule of the
API boundary, and no row's issue column names it. No other row's issue
column names an issue this sprint closed, and no other row's status moved.

**Two-way coverage.**

- **Due by the end of Sprint 23:** the human view of R6's two reads
  (`GET /splits/incomplete`, `GET /transactions/rate_only`) and of A4's
  flow list in the merge previews, both agent-only at this record.
- **Standing:** U2, the audit journal viewer.

**The idea list:** I14 (the severity rule) is built, and I1 (#1351) is
built for Wealth Holdings, the Overview and Cash flow, its later pages in
Sprint 23.

## Implementation Status — reconciled with code (2026-11-01, Sprint 21 close-out)

Verification basis: `main` at `28f25e9` (the amendment's planning PR #1240,
merged 2026-10-27, CI and Commit authorship green) and the three PR branches,
none merged at this record. Under the amendment's D-3, Sprint 21 ran as three
PRs, each merged by the owner in order after the one below:

- the sprint PR #1296 (Lane M, Lane S, S's closing act): 319 commits on
  `28f25e9`, head `20f333b`, every check green;
- stacked PR 1 #1318 (α without α10, H53 in α9; β without β4, β6 and β7;
  their closing acts): 217 commits on `20f333b`, head `50a6d49`, every check
  green;
- stacked PR 2 (γ1 to γ8, H45 in γ7; γ's closing act; this close-out): 124
  commits on `50a6d49` before these records.

Each is above the 100 commits at which GitHub refuses "Rebase and merge", so
each lands as Sprint 16's #914 did, by a fast-forward. The next planning PR
records the merges, their CI runs and their calendar releases. The basis also
includes the issue list read through the API on 2026-11-01.

**Merged 2026-11-01 (addendum by the retro PR):** all three were fast-forwarded
in order on the owner's explicit go, by the agent's push, because the owner had
no merge button (each PR above the rebase limit, `main` with a linear-history
rule): #1296 as release 2026.11.1, #1318 as 2026.11.2 and stacked PR 2, #1344,
as 2026.11.3; `main` is at `4cd6641`. Twelve of #1296's keyword closes did not
land, because a comma list links only its first issue, and were closed by hand
with a note. The Lane Z pass ran the same day. 112 issues are open after it.

**Shipped by Sprint 21, once the three merge.** The money after the first
import, the security review's fix batch, and the screens that waited for their
boards.

- **The security batch** (Lane S, in #1296): 73 of the 2026-10-12 review's
  rows shipped, H53 in #1318's α9 and H45 in γ7, 4 no action; the per-row
  record is the triage's Part 7, and `SECURITY.md` names the third hardening
  baseline. #1214, #1202, #1204, #1189 and #1218 moved into it (the
  amendment's D-4).
- **The money after the first import** (α, in #1318), under the four
  amendments of 2026-10-09, each identity pinned, seen failing first and
  mutation-checked:
  - a closed trade is in one currency, a lot without stored legs makes it
    unavailable and named, a third currency is refused, and the history
    derives the missing legs (ADR-0015; #1198, #1199, #1196);
  - a bond's coupon is its position's income, at computation version 4
    (ADR-0051; #928);
  - a refund the row cannot carry is a row error, and the correction lists a
    stored refusal, names a hand edit and matches a drifted re-export by its
    figures (ADR-0053; #1188, #1193, #1194, #1205, with #1197's balance
    claim);
  - the rename probe releases a name the dry run finds all booked
    (ADR-0050; #1195), and the preview resolves a security as the apply
    will, on H53's lock-free dry run (#1203, #1287);
  - the booking drawer books and corrects the one-amount cash kinds (#1052,
    #1206), and the history and the trades say what they count (#1209,
    #1212, #1213).
- **Nothing a screen shows changes** (β, in #1318): #1216, #1185, #1186,
  #1192, #1200, and #971's measurement, posted on its issue.
- **The UI batch** (γ, in stacked PR 2, boards 01 to 08): 39 issues across
  the Overview, the securities pages, the history, Wealth, Income and Cash
  flow, Accounts, Classifications, Imports and the shared components, with
  #1169 (N1 B) and #1210's month total on the Costs read.
- **Maintenance** (Lane M, in #1296): eleven Dependabot PRs, Node 26.13.0
  (the LTS release), bandit 1.14.1 and phoenix_html 4.4.0 for advisories;
  `decimal` 3.2.0 declined with its reason
  (`version-report-2026-10-31-sprint21.md`).

**The four exit criteria (plan D-1): 1 to 3 pass once the three merge; 4
fails.**

1. **Every money issue closes by keyword: pass, at the merges of
   2026-11-01.** #1214 is in #1296's Closes lines, the other twelve in
   #1318's; all thirteen are closed.
2. **The round trips: pass**, on synthetic data in the German UI. Import then
   sell read 188,75 CAD = 151,00 EUR (CAD stands in for USD: the review seed
   stores no USD rate on purpose), the lot without legs unavailable and
   named. The coupon read 525,00 / 1,10 / 526,10 EUR; its second drop books
   nothing through the default portfolio, which is where the Imports page
   books (#1313). The re-export read 1.099,23, 1.099,30 and 1.074,30 EUR, the
   25,07 named. The delivery named its one row error and booked the rest. The
   dividend's correction moved the balance and the journal by +2,50.
3. **The UI batch matches its boards: pass, with the fixes named.** The
   design critics found every built surface matching its board; the UAT
   persona passed the seven screens, Classifications and Imports after their
   two blockers were fixed; a browser re-check confirmed the fixes.
4. **Fewer than 60 open issues: fail, at the filing step.** 187 were open at
   this record; the three PRs' keywords close 76 (14, 22 and about 40), which
   leaves about 111. The sprint filed 96 since the amendment's planning merge,
   against the 34 the plan's arithmetic allowed, each finding beside a story
   as a thin pointer. Every `needs-decision` issue now carries its
   recommended answer (the close-out's registry pass). After the merges: 112
   open, because twelve of #1296's keyword closes landed by hand (a comma
   list links only its first issue) and #1345 was filed by #1344's CI; the
   Lane Z pass ran the same day, so every filing since #1241 carries
   `agentic` and its area parent.

The records are in `sprint-status.yaml`'s Sprint 21 entry and in the "Since
version 3" section of `launch-readiness-2026-10-09-sprint20.md`.

**Registry rows this batch moves:**

- **FR-2:** the ADR-0015 amendment of 2026-10-09 is built (#1198, #1199,
  #1196).
- **FR-5:** the ADR-0053 amendment of 2026-10-09 is built (#1188, #1193,
  #1194, #1205, #1177's fee half); #1177's two PP types stay open.
- **FR-6:** the ADR-0050 amendment of 2026-10-09 is built (#1195).
- **FR-41:** the ADR-0051 amendment of 2026-10-09 is built (#928).
- **The Tracker Index:** E26's line records Sprint 21's build; the epic's
  scope did not change.

No other row's issue column names an issue this sprint closed, and no other
row's status moved.

**Two-way coverage.**

- **Paid:** Sprint 19's #1052, with #1206, closes with #1318; #1185 gives
  Sprint 20's #1133 its read half.
- **Standing:** U2, the audit journal viewer, is still the one agent-only
  capability without a human view (recorded since Sprint 19, on the idea
  list).
- **Nothing new became agent-only without its view:** β2's `plan_id` reads
  are agent-only by design, and the SOLL editor's version picker is their
  human view.

**Surface check (the 2026-09-03 owner decision):**

- **β2's `plan_id`:** the target reads (`GET …/targets`,
  `GET …/position_targets`) take it beside the writes that already did, and
  so do `targets.list` and `targets.list_positions`.
- **β3's metric sort:** the plain securities list and the `data_quality`
  lists, both paging after the sort; a delta read keeps change order.
- **#1210's month total:** `GET /api/v1/costs`, `cashflow.costs` and the
  Costs matrix's Total row.
- **α3's unavailable state:** the trades read, `realized_gains`
  (`by_reason`), Income's Trades facet, the Overview's card and the merge
  preview (`unavailable_trades`).

**Schema budget:** the ceilings went down twice, from read 103,261, book
176,275 and full 206,672 bytes to 102,986, 172,005 and 206,560 on #1296, and
to 102,911, 171,982 and 206,537 on #1318. γ raised none.

**The idea list:** I4, the list itself, is built; D6 was captured this
sprint.

## Implementation Status — reconciled with code (2026-10-09, Sprint 20 close-out)

Verification basis: the commits on `main` (`979340d6..86c577ec`, linear, zero
merge commits) and the stacked PR's branch. Under ADR-0026's two-PR amendment
of 2026-10-08, the sprint was one sprint PR, with γ split off as a stacked PR
because the commit count passed 90 (plan D-9: 81 + 65):

- the sprint PR #1184 (Lane M, α, β): 81 commits, rebase-merged 2026-10-09
  05:04 UTC, `main` at `86c577ec`;
- the stacked PR #1215 (γ and this close-out): 70 commits on `86c577ec`
  before these records. It merges by rebase after #1184, and the next
  planning PR records its merge and release.

#1184's merged tree is identical to the head CI tested on the PR. The Actions
runs on its merge push are green (CI, compose-smoke included, and Commit
authorship), and the Release workflow's calendar job made **2026.10.13**, API
contract version 16. #1215 was green in CI and in all fifteen local gates
(4,734 tests, coverage 94.3 %) at the tree the launch test ran on; it
carries contract version 17. Before the
sprint PR, `main` took the planning PR and ADR-0026's two-PR amendment
(`34521a68..979340d6`). The basis also includes the issue list read after
#1184's merge.

**Shipped by Sprint 20.** The numbers a switcher's import books, with no
screen lane. Nothing was shrunk: the owner's D-2 count went unanswered, so
silence built the correction.

- **What the importer books** (α, in #1184):
  - a negative tax books once, in every format, under ADR-0053's amendment
    (#1098, #1118), and §6's correction for a re-dropped PP CSV, converter
    CSV or JSON;
  - a renamed account is not booked twice: the fail-closed probe under
    ADR-0050's amendment (#904);
  - the historical exchange rates arrive by themselves (#1120, D-5);
  - the import preview's own surface (#1168, #1140, #1128, #1173, #1174).
- **What the ledger reports about it** (β, in #1184):
  - a cross-currency trade's fees and taxes enter a lot's basis and a
    closed trade's proceeds at the trade's own rate, under ADR-0015's
    amendment (#1108), and the Costs, income and deposits-and-withdrawals
    reports read them in the cash account's currency (#1107);
  - a return on a zero cost basis is `null`, with its reason (#1142);
  - `implausible_quote` names a held security whose quote lies far from its
    own booking price (#1101, D-7);
  - Wealth's positions follow the page's scope (#1124), the category result
    computes again after any tree edit (#1110), and the same-currency check
    reads under a key-share lock (#922).
- **Maintenance** (Lane M, in #1184): BMAD 6.12.1, `phoenix_pubsub` 2.4.1,
  the images' Debian date, and #1136 (the build CA leaves the store after
  its step).
- **Nothing a screen shows changes** (γ, in #1215, 34 issues):
  - a stranger's install (#1132, #1172, #898);
  - the agent's reads and writes (#1103, #1133, #1143, #1113, #1135,
    #1154);
  - E25's nine follow-ups (#937, #938, #940, #941 with #1058, #942, #953,
    #956, #965, #967, the last as ADR-0054);
  - two security fixes (#974, #1137);
  - merge records and names (#1159, #1167, #1146, #1152, #972);
  - classes and live regions (#1127, #1119);
  - tests and tooling (#1131, #1126, #1116, #314, #926, #1170).

**The four exit criteria (plan D-1): all four pass once #1215 merges.**

1. **Every H issue closed by keyword: pass once #1215 merges.** Nine closed
   with #1184; #1132 and #1172 close with #1215.
2. **The switcher's round trips: pass**, on synthetic data in the German UI.
   - The negative tax: Test-Cash read 181,49 EUR, the sale and its PP CSV
     twin 1.120,00 EUR, and a second drop booked nothing. An older import read 181,50 and
     1.145,00 EUR, and 181,49 and 1.120,00 EUR after the correction.
   - The rename: no prefill, Apply waits, and the drop mapped onto the old
     account booked nothing.
   - The rates: pass by the integration test with the fake provider. The
     ECB's host answers 403 from this session, so the live fetch is
     unproven here.
   - The cross-currency trade: 151,00 EUR.
3. **The build route: pass.** CI's `compose-smoke` builds and boots the
   release images on every change that can change them, and was green on
   `main` after #1184's merge. The agent's launch test passed from source
   against #1215's tree; its three answers (13,659.20, +200.75 and 2,297.75
   EUR) were exact. No CI job tests the upgrade of an existing volume.
4. **Fewer than 100 open issues: pass once #1215 merges.** 118 were open
   after #1184's merge, and #1215 closes 34, which leaves 84.

The records are in `sprint-status.yaml`'s Sprint 20 entry and in
`launch-readiness-2026-10-09-sprint20.md`.

**Registry rows this batch moves:**

- **FR-5:** ADR-0053's amendment is built, §6's correction included.
- **FR-6:** ADR-0050's fail-closed probe (#904) is built.
- **FR-4:** #904 is built; #902, #903, #905 and #906 were closed as not
  planned at the planning merge.
- **NFR-1:** #314 closes with #1215.
- **NFR-4–6:** a correct token passes a locked source while every token
  meets the 32-byte floor (#974); #1202 opens a decision in the family.
- **The Tracker Index:** E3's line (#904 built, the other deferrals closed)
  and E26's line (Sprint 20, the area trackers, #991 full).

No other row's issue column names an issue this sprint closed, and no other
row's status moved.

**Two-way coverage.**

- **Due this batch:** #1143, the API half of #945's refusal, closes with
  #1215, so #945 holds both ways.
- **#1052 stays missed on purpose** (Sprint 19's D-6, kept by D-13): the
  screen still cannot correct a dividend's, a deposit's or a fee's facts in
  place.
- **Screen-only by decision:** the correction and the rename probe have no
  API route and no MCP tool, because the import is an operator action
  (ADR-0029). Every corrected value is visible through the existing reads.
- **Found and filed:** no screen books a tax refund or a fee, which a
  refused sale's remedy asks for; a one-row CSV, the API and the companion
  can (#1206, the UI batch).

**Surface check (the 2026-09-03 owner decision):**

- **`implausible_quote` (#1101):** the Overview's line, Wealth's notes, the
  securities filter and the data-quality read carry it, with findings and
  basis.
- **#1142's `null` return:** the trades, realized-gains, holdings, lot and
  decomposition reads, each with its reason in the computation basis.
- **#1103's `is_retired`:** `portfolixir.securities.list` and its route.
- **#1133's `plan_id`:** the target writes take it; the target reads do not,
  filed as #1185.

**Schema budget (D-10):** the ceilings went down in every profile, from read
103,454, book 176,536 and full 206,884 bytes to 103,375, 176,457 and 206,805
after β, and to 103,261, 176,275 and 206,672 after γ.

**Filed and not built (Scope Lock), 37:**

- at the planning merge: six, ADR-0053's amendment's deferral and the design
  pass's five findings;
- by the build and the closing acts: #1185–#1214;
- by this close-out's launch test: #1216.

The 31 since the planning merge each have their area parent: #416 (15),
#417 (3), #418 (6), #419 (3) and #420 (4). Nine wait on a decision: #1188,
#1193, #1194, #1195, #1196, #1198, #1202, #1204 and #1205.

**Closed: 85** once #1215 merges: 33 by hand and #973 by keyword at the
planning merge, 17 by #1184's keywords and 34 by #1215's.

## Implementation Status — reconciled with code (2026-10-07, Sprint 19 close-out)

Verification basis: the commits on `main` (`bfc61010..95bc398e`, linear, zero
merge commits). Three lane PRs merged in order (plan D-9):

- PR α #1100: 49 commits, rebase-merged 2026-10-06 19:18 UTC, `main` at
  `6b69b576`;
- PR β #1129: 27 commits, 2026-10-07 05:45 UTC, `bb028e11`;
- PR γ #1144: 14 commits, 18:34 UTC, `95bc398e`.

Each merged tree is identical to the head CI tested on its PR. The Actions
runs on the merge pushes are green: Commit authorship, CI, and the Release
workflow's calendar job. The calendar releases are **2026.10.10**,
**2026.10.11** and **2026.10.12**, with API contract versions 14, 15 and 15.
Before α, #1095, #1096, #1099, #1106 and #1102 merged outside the lanes
(2026.10.8 and 2026.10.9). The basis also includes the post-merge issue list.

**Shipped by Sprint 19.** It was trust work, with no new feature. One item
was shrunk, by the owner's answer.

- **The money a stranger checks first** (PR α):
  - a Portfolio Performance CSV row books its `Gesamtpreis` under ADR-0053,
    and every stored hash stays byte-identical (#1076, #1094);
  - foreign cash held before its first rate is named (#1055);
  - a cross-currency trade's fees and taxes are read in the cash account's
    currency (#1051);
  - the classification screen's category result adds EUR only and names
    what it leaves out (#1048);
  - the Overview's total names what it leaves out (#1081);
  - the two-scales guard catches the reverse case and an unclassed bond
    (#1068, D-15);
  - the asset-class inference matches whole words (#1078).

  **M2, the correction (ADR-0053 §6), was cut.** The owner answered "JSON" to
  D-2, the shrink order's first step.
- **A stranger's first run, and the agent's reads** (PR β):
  - four more migrations frozen or pinned (#1042);
  - the release build takes a CA bundle and named Debian mirrors (#1092,
    #1093);
  - the companion's failure modes (#1043, #1045);
  - row errors at parse time, and the import hash's retirement guard (#1044,
    #948, #923, #917);
  - the Everything reads and the category-result roll-up (#1056, #1091's
    read), and a merged-away benchmark that names its survivor (#959);
  - the German API reference made level with the English one (#1077);
  - test isolation (#1046, #1047);
  - the SSL warning and the missing logo file (#930, #933).
- **The screens a stranger meets, second pass** (PR γ, picks J3–J8 and J10):
  - the history's month head (#1083);
  - the Trades title and signs (#1082);
  - dates and chart axes through `Format` (#1061, #1087, #1088);
  - Wealth at 390 px and twin names (#1065, #1057);
  - the touch, focus and colour floor (#1062 and five more);
  - copy and dialog states (#1090, #944, #945 and three more);
  - #1091's screen;
  - the documentation screenshots.

**The four exit criteria (plan D-1).**

1. **Every H issue closed: pass.**
2. **The operator's first-look test: pass** at γ's closing act. The four
   figures were exact, every "is this everything?" was answered from the
   screen, and the PP CSV round trip read 4.017,68 EUR. The re-drop booked
   nothing.
3. **The agent's launch test on the documented build route: not proven on
   that route.** The Docker build needs a Debian mirror this machine cannot
   reach, and no file stood in for it. On the README's from-source route, the
   agent's three answers were exact.
4. **Fewer than 100 open issues: fail.** 132 are open, against 117 at the
   planning. The sprint closed 56 (52 by keyword, 4 by hand) and filed 71,
   of which 62 came from the three lane PRs' reviews.

The records are in `sprint-status.yaml`'s Sprint 19 entry and in
`launch-readiness-2026-10-07-sprint19.md`.

**Registry rows this batch moves:**

- **FR-5:** ADR-0053 is built as signed, except §6, the correction, which the
  owner's "JSON" cut.
- **The Tracker Index's E26 line** records Sprint 19. The epic stays in
  progress: criterion 4 failed, criterion 3 is unproven on its route, and the
  announcement stays the owner's decision.

**Two-way coverage.**

- **Due this sprint:**
  - #1091 landed both ways: the read in β, the screen in γ.
  - #1052 was **missed on purpose** (D-6). The screen still cannot correct a
    dividend's, a deposit's or a fee's facts in place. It returns as the
    first design pass after the announcement decision.
- **New and screen-first:** #945's refusal names its row on the plan editor,
  but the API's refusal does not. That API half is #1143, due by the end of
  the next batch.

**Surface check (the 2026-09-03 owner decision):**

- **`unvalued_cash_count` (α M6):** the portfolio, view and view-less
  valuation reads all carry it.
- **The performance family's Everything forms (#1056):**
  - `GET /api/v1/performance`, `/performance/benchmark` and
    `/performance/contribution` answer as an include-all view does, key for
    key, in EUR.
  - The screen's Everything is in the first portfolio's base currency (D-7).
- **The category-result roll-up (#1091):** `GET /api/v1/category-results` sits
  beside the portfolio form (with `view=`) and the view form. Every form
  serves `excluded_members`.

**Schema budget (D-10):** the ceilings went down in every profile, from read
103,991, book 177,085 and full 207,448 bytes to 103,454, 176,536 and 206,884.

**Filed and not built (Scope Lock), 71:**

- at the planning merge: #1097 and #1098;
- outside the lanes: #1101 and #1103–#1105;
- from PR α: #1107, #1108 and #1110–#1127;
- from PR β: #1128 and #1130–#1141;
- from PR γ: #1142, #1143 and #1145–#1171;
- from this close-out's launch test: #1172–#1174.

Two of them were closed at this close-out as duplicates (#1134, #1105), and γ
closed #1164 itself. Sixteen wait on a decision.

**61 open issues filed during this sprint have no parent.** PR α's findings
were never attached, and tracker #991 then reached GitHub's maximum of 100
sub-issues. Sprint 20's plan decides where they go.

## Implementation Status — reconciled with code (2026-10-04, Sprint 18 close-out)

Verification basis: the commits on `main` (`fabe8e73..64b65923`, linear, zero
merge commits) from four lane PRs merged in order (plan D-9): PR α #1040 (24
commits, rebase-merged 2026-10-03 17:23 UTC, `main` at `ac4b7f18`), PR β #1049
(28 commits, 17:28 UTC, `a81a632e`), PR γ #1054 (83 commits, 2026-10-04 06:45
UTC, `7f4306cb`) and PR δ #1075 (15 commits, 2026-10-04 08:55 UTC, `64b65923`).
Each merged tree is identical to the head CI tested on its PR. The Actions runs
on the merge pushes (Commit authorship, CI and the Release workflow's calendar
job) are green. The calendar releases are **2026.10.4**, **2026.10.5**,
**2026.10.6** and **2026.10.7**. The basis also includes the post-merge
issue list.

**Shipped by Sprint 18** — the operator's half of E26, in full; nothing was
taken from the shrink order.

- **The two money bugs and upgrade safety** (PR α):
  - a two-sided Portfolio Performance cash transfer is booked once, in the
    right direction (#1023);
  - the XIRR solver scales large flows before testing its tolerance (#1031,
    the ADR-0034 amendment);
  - migrations no longer call today's application code, and the
    seeded-upgrade rule is widened (#1015, #1016);
  - an unknown write outcome is reported as one (#955);
  - the release honours `PORTFOLIXIR_BACKGROUND_FETCH=off`, and the build
    takes a proxy CA (#1026);
  - the hygiene and maintenance lanes.
- **FR-41, the calculation breakdown** (PR β, ADR-0051, board pick A):
  - the contribution engine with I1–I9 pinned and mutation-verified;
  - the per-portfolio and per-view reads with their tools;
  - the table under the performance chart on Wealth → Holdings.

  Beside it: #901 (the category result's view scope), #1007 (the view-less
  total, D-5), #1029 (the Trades tab's p. a. figure) and #1030.
- **The screens a stranger meets** (PR γ, picks H2–H8):
  - deleting a booking from the screen, with a split deleted whole (#912);
  - the tables, light-mode contrast, touch and focus, the phone at 390 px,
    and dialogs and copy (#908–#1033);
  - bond master data with display-only metrics (#330, ADR-0052);
  - `EXPERIENCE.md`'s dates following the screens (#1014).
- **The human documentation** (PR δ):
  - a features page;
  - the first run made safe and complete (#1017, #1037, #1024's asks 1
    and 3);
  - the screenshots regenerated from the synthetic seed, with the new
    surfaces (#1034);
  - the filed gaps (#952, #960, #929, #943).
- **Both exit tests passed.**
  - The operator's first-look test (D-1, #1041) at δ's closing act: four
    figures exact at 1440 and 390 px, and the correction made from the screen.
  - The agent's launch test at this close-out: three answers exact, through a
    machine-local build again. The records are in `sprint-status.yaml`'s
    Sprint 18 entry.

**Registry rows this batch moves:**

- **FR-41** is shipped (β #1049). Its own issues were never filed at β's
  opening, so the row names the PR.
- The Tracker Index's **E26** line records both halves as shipped. The epic
  stays in progress for the owner's announcement decision, with
  `launch-readiness-2026-10-04-sprint18.md` as its input.

**Two-way coverage.**

- **Due this sprint, both landed:** #1029 (β) and #912 (γ).
- **New and agent-first:** #901's view scope has no screen, and the
  all-portfolios roll-up the classification screen shows has no read. Both
  are #1091, due by the end of the next batch.
- **Still open from γ's opening:** #1052, the screen cannot correct
  non-trade facts the API corrects.

**Surface check (the 2026-09-03 owner decision):**

- **FR-41's family:** the per-portfolio read (with `view=`) and the per-view
  read carry it. The Everything scope that Wealth shows by default has no
  read without a view id (#1056).
- **#901's `view` scope:** the portfolio category-result read and
  `GET /api/v1/views/:view_id/category-results` carry it. The all-portfolios
  roll-up has no read (#1091).
- **D-5's view-less valuation:** `GET /api/v1/valuation` carries it.
  Performance and benchmark exist at portfolio and view scope only (#1056).

**Filed and not built (Scope Lock):**

- from PR α: #1041–#1047;
- from PR β: #1048, #1051 and #1055–#1060;
- from PR γ: #1052 and #1061–#1074;
- from PR δ: #1076–#1090;
- from this close-out: #1091–#1094.

Six of them wait on a decision: #1076 (a PP CSV export's `Betrag` is read as
the cash effect, a money defect), #1079, #1080, #1081 (the Overview's total
leaves out what it cannot value), #1082 and #1083.

## Implementation Status — reconciled with code (2026-10-02, Sprint 17 close-out)

Verification basis: the commits on `main` (`bbe3ca52..e06bd4fd`, linear, zero
merge commits) from three lane PRs (plan D-12): PR α #1005 (31 commits,
rebase-merged 06:13 UTC, `main` at `1940a21d`), PR β #1008 (13 commits, 06:14
UTC, `7ceb0427`) and PR γ #1035 (15 commits, 07:35 UTC, `e06bd4fd`, its tree
identical to the PR head CI tested). The Actions runs on the three merge
pushes (Commit authorship, CI, and the Release workflow's calendar job); the
three calendar releases **2026.10.1**, **2026.10.2** and **2026.10.3**; and the
post-merge issue list. **#1028**, γ's first PR, was merged into its base branch
`agent/claude/sprint-17-alpha` instead of `main`: GitHub did not retarget the
stacked PR after α merged. The same commits reached `main` through #1035,
replayed with contract entry 10 and the schema-budget trims.

**Shipped by Sprint 17** — the agent's half of E26 (plan D-2), in full; nothing
was taken from the shrink order.

- **Lane A, the agent's first contact** (PR β): MCP tool profiles `read`,
  `book` and `full` (#992), the twin scope tools steered both ways (#993), a
  schema budget per profile as a ceiling that only moves down (#994), the MCP
  prompts `first_setup` and `import_converter` (#983), the LLM-facing entry
  `docs/llms.txt` with a Connect an agent page (#982), and the README's first
  screen (#981). Contract version 9.
- **Lane T, trades reached and annualized** (PR γ, #984 rescoped by D-7): the
  facet reads "Trades", an "Abgeschlossene Trades" card on the Overview,
  `annualized_return` per closed trade on both trade reads (XIRR over each
  lot's own flow, `null` under 365 days of holding), and `unmatched_sells`
  named on the realized read and the facet. Contract version 10.
- **Lane V, the two human views due by this sprint's end** (PR γ): the
  merge-record list at the end of Accounts & depots (ADR-0050 §12) and the
  release of manual quotes from a security's Quotes tab (T-9), with the read it
  stands on (`GET /api/v1/securities/:security_id/quotes/manual`,
  `portfolixir.quotes.manual`).
- **Lanes G, P, D, M** (PR α): the seeded-upgrade harness (#995) and the
  two-connection lock-order harness (#996); calendar versions made by the
  Release workflow on pushes to `main` that touch shipped code (#997, D-11);
  the first-run debt; the maintenance lane
  (`version-report-2026-10-01-sprint17.md`).
- **The launch test** (D-1, #998) passed twice: at PR β's closing act and at
  this close-out, against `main`, with all three answers exact both times.
  Both runs needed a machine-local build, because the test container's egress
  denies the Debian mirrors. The record is in `sprint-status.yaml`'s Sprint 17
  entry.

**Registry rows this batch moves:** **FR-4** records ADR-0050 §12's list view
as shipped, so the agent-first deadline is met. The Tracker Index's **E26**
line records Sprint 17's half as shipped; the epic stays in progress for
Sprint 18's half (FR-41, the UI polish lane, the human documentation).

**Two-way coverage.** Both capabilities due by the end of Sprint 17 have their
human views: the merge-record list (V1) and the release of manual quotes (V2).
**New and agent-first:** `annualized_return` on the per-security trades read
(`GET /api/v1/securities/:security_id/trades`, `portfolixir.trades.list`) has
no human view on the security's Trades tab yet. The figure is on screen on
the Trades facet and the Overview card, from the same computation, but not on
the per-security surface. It is due by the end of Sprint 18 (#1029). The MCP
profiles and prompts configure the companion; they have no data surface of
their own to show.

**Surface check (the 2026-09-03 owner decision):**
- `annualized_return`'s family is the two closed-trade reads, and both carry
  it with its reason and `computation_basis.annualized_return`.
- `unmatched_sells` is on the realized read. The per-security trades read
  already carries the same sells as `orphan_sells`, unchanged and not
  renamed.
- `limit=` gained one endpoint: `GET /api/v1/securities/:security_id/quotes/manual`
  takes it through the shared `ListLimit` bound (default 100, capped at 1000)
  and bounds the stretches, not the counts. `from`/`to` there add a range
  count, not a row filter.
- `PORTFOLIXIR_MCP_PROFILE` reaches every tool: each of the 140 tools is in
  exactly the profiles its annotations and the admin list put it in.

**Filed and not built (Scope Lock):**
- From PR α: #1006 and #1015–#1022.
- From PR β: #1007 (the view-less all-portfolio read, found while writing the
  launch test) and #1023–#1027.
- The design pass's Part 4 observations: #1009–#1014.
- From PR γ's closing act: #1029–#1034.
- From the close-out's launch-test run: #1037 (the agent entry points' gaps)
  and #1038 (a parse-only check of a converted file, needs a decision).

Seven of them wait on a decision: #1007, #1014, #1016, #1020, #1025, #1026
and #1038.

## Implementation Status — reconciled with code (2026-09-29, Sprint 16 close-out)

Verification basis: the commits on `main` (`fa2a3c1..daeab17`, PR #914,
336 commits linear, zero merge commits), which the owner **fast-forwarded**
onto `main` because GitHub's "Rebase and merge" stops at 100 commits, so
`main`'s SHAs are the branch's own and the merged tree is the tree CI tested;
the Actions runs on the merge push (Commit authorship 635 and CI 1621 green,
every job that runs on a push); and the post-merge issue list.

**Shipped by Sprint 16** — twenty-two issues closed by the merge's keywords
under the plan adopted by the merge of the Sprint 16 planning PR; nothing was
taken from the shrink order. **E25 closes; E3 moves on #328's owner run.**

- **E25** (#886–#893, #868 folded into S4) — the second security pass: 103 of
  the triage's 108 items shipped (F77 by the Lane H hotfix before the batch),
  F15 partial with its context half as #950, none deferred. The per-item
  record is the triage's Part 7. Tracker #883 closed by hand.
- **ADR-0050, the lifecycle merges** (#884, #608; #328 shipped, open under
  `needs-uat`) — L1 to L5, plus two findings on this batch's own writers built
  here: #954 (the security delete takes the merge's lock order, and a delete
  that loses a lock cycle answers 409 with nothing deleted) and #919 (a
  position override written or cleared for a security deleted meanwhile
  answers 404). Contract version 8.
- **NFR-9** (#885) — the seven backstops B1–B7, tests only; the PRD records it
  as built.
- **The E24 remainder** (#870, #871, #872) — named row kebabs, the view rule
  reachable from its refusal (pick G6-A; the issue's shape half declined), and
  the policy-rule rename (D-6).
- **Design conformance** (#869 numeric half, #873–#876).
- **Lane R** — #330's characterization test and verdict (it waits on the
  owner's one fact, OQ-2), and the FR-41 design-gate record for Sprint 17's
  planning.

**Registry rows this batch moves:** **FR-4** records L1–L5 as shipped and
#328's `needs-uat` step; **NFR-9** records the backstops as built; **FR-41**
records its design-gate record, unsigned. The Tracker Index's **E25** line is
marked done and **E3**'s line records the lifecycle merges.

**Two-way coverage — two capabilities are agent-first, due in Sprint 17:**
the merge-record list (`GET /api/v1/merges`, `portfolixir.merges.list`; the
list view per ADR-0050 §12) and the release of manual quotes back to provider
data (`POST /api/v1/securities/:security_id/quotes/release`,
`portfolixir.quotes.release`; T-9, the control on the security's quotes,
boarded at Sprint 17's planning). Missing either by the end of Sprint 17 is a
close-out finding.

**Surface check (the 2026-09-03 owner decision):** no new read-ergonomics
parameter landed; the `limit=` family gained one endpoint.
`GET /api/v1/merges` takes `limit=` only, through the shared `ListLimit` bound
(#776's family), and carries no `since=`: merge
records are append-only and few, and a delta read on them is not asked for.
`min_drift=` keeps its two endpoints (the allocation read and the
position-target listing) and only gained a finiteness check: NaN and infinity
answer 422 instead of 500 (S4, G15).

**Filed and not built (Scope Lock):** the batch's own observations #915–#968
(less #919 and #954, built here), and from the reviewer briefing #969–#974;
#970, #972, #973 and #974 need a decision. Filed at the close-out: #978 (merge
refusal details print bucket-id lists through `inspect/1`, so printable ids
read as a charlist), found by the value audit after the merge.

## Implementation Status — reconciled with code (2026-09-24, Sprint 15 close-out)

Verification basis: the commits on `main` (`165dfec..096b80e`, PR #867
rebase-merged, 31 commits linear, zero merge commits), the Actions runs on the
merge push (Commit authorship 607 green; CI 1593's pre-commit, quality and
migration jobs green when this entry was written, its test job confirmed on the
close-out PR before promotion), the post-merge issue list, and the diff of the merged tree
against the pre-merge head `0607a78e` (empty).

**Shipped by Sprint 15** — fourteen issues closed by the merge's keywords under
the plan adopted by the merge of the Sprint 15 planning PR; nothing was taken
from the shrink order. **E24 closes.**

- **E24** (#862, #863, #864, #865) — policy rules as versioned,
  effective-dated objects, the findings read with `undetermined` never a pass,
  delete protection by name and re-import survival, and the operator's view on
  Wealth → Risk. Contract version 7.
- **The correctness debt** (#851, #853, #855, #856) — the invalidation radius
  as the union of both images, a wrapped body that is not an object refused,
  no id past the bigint range reaching the database from a page, `offset` and
  `days` bounded.
- **The operator floor** (#854, #857, #858, #850) — one disclosure marker, the
  active area tab in view on arrival, the row menu reachable by keyboard, one
  grouped column-picker popover on every table.
- **The surfaces the records assumed** — position-level SOLL entry in the plan
  editor (#481, pick F2-A; settable only over the API since 2026-07-21) and the
  settlement inputs of a cross-currency trade in the booking form with the
  cash/settlement guard (#395, pick F3-A, risk-tier; ADR-0015's guard on the
  owner's 2026-07-19 decision). The closing act moved the Portfolio Performance
  importer and the settlement backfill onto the guard's inverse, so imported
  and backfilled rows meet it by construction.
- **FR-29** — the backup and restore procedure (#354), verified; the issue
  stays open under `needs-uat` for the owner's restore.

**Registry rows this batch moves:** **FR-43** records E24 as done and
discharged in both directions; **FR-29** records the verified procedure. The
Tracker Index's **E24** line is marked done.

**Two-way coverage:** every capability this batch added reached a screen in
the same batch, and two older debts are paid — position-level SOLL and the
cross-currency booking, each API-only before. No deadline carries into
Sprint 16.

**Surface check (the 2026-09-03 owner decision):** `since=` now also carries
on the policy-rules list (a rule changed when its row or any version changed)
and is **deliberately absent** from the findings read, a derived projection
(#849). `status=` on the findings read and `as_of=` / `include_retired=` on
the rules list are families of one endpoint each.

**Closing-act findings filed (Scope Lock):** #868–#876; #872 needs a decision.

## Implementation Status — reconciled with code (2026-09-23, Sprint 14 close-out)

Verification basis: the commits on `main` (`d085572..c074622`, PR #846
rebase-merged, 30 commits linear, zero merge commits), the Actions runs on the
merge push (Commit authorship 585 and CI 1571, verified green before this entry
was written), the post-merge issue list, and the diff of the merged tree
against the pre-merge head `67abe49` (empty).

**Shipped by Sprint 14** — sixteen issues closed by the merge's keywords under
the plan adopted by the merge of the Sprint 14 planning PR; nothing was taken
from the shrink order. **E22 closes.**

- **E22's remainder** (#847, #838, #848, #825) — the portfolio and view
  figures on the risk read, `required` on both metric payloads, the Wealth
  **Risk** tab (the concentration lens's first human view), and the
  per-security invalidation basis.
- **The error contract** (#840, #841, #839, #852) — one id parser and a range
  guard on `/api/v1`, `source_url` bounded in codepoints, one "is it held?"
  predicate that answers a security with a split from the canonical fold.
- **Design conformance** (#833, #834, #836, #842, #837, #844) — the generic
  `.num` rule, the kebab focus ring and coarse floor, ARIA states as strings,
  the `+N` chip as an in-place disclosure, the detail pane's tablist, eight ADR
  front matters quoted (four more than filed had been publishing truncated).
- **The agent's surface** (#830, #831) — `?since=` on the row collections a
  scheduled run polls, the re-import guarantee in the tool descriptions.
- **Contract version 6**, one bump for the sprint.

**Decided and filed, not built:** #835 is decided (D-4 / E3, `.popover`) and
closed by hand; its convergence is #850. The derived-projection delta read is
#849 (needs a decision).

**Registry rows this batch moves:** **FR-39/FR-40** records E22 as done and
discharged in both directions; **FR-38** records #830 in the scope D-5 set. The
Tracker Index's **E22** line is marked done.

**Two-way coverage:** every figure this batch added reached a screen in the
same batch, and the older debt D-2 found — the concentration lens, agent-only
since it shipped — is paid. No deadline carries into Sprint 15.

**Surface check (the 2026-09-03 owner decision):** `risk_free_rate=` lands on
a family of exactly one endpoint (the view is `view=`, ADR-0047 §9).
`since=` is carried by the securities, transactions, per-security notes and
events, targets and position-targets reads; it is **deliberately absent** from
the six time-derived queues, whose membership changes because time passes;
the derived projections need a basis-version read (#849); the configuration
collections, quotes and the journal do not carry it, each for a stated reason.

**Closing-act findings filed (Scope Lock):** #851, #853–#858.

## Implementation Status — reconciled with code (2026-09-19, Sprint 13 close-out)

Verification basis: the commits on `main` (`2131fe0..6e7de6e`, PR #832
rebase-merged, 23 commits linear, zero merge commits), the Actions runs on the
merge push (CI 1552 and Commit authorship 566, verified green before this entry
was written), the post-merge issue list, and the diff of the merged tree
against the pre-merge head `aa5e7db` (empty). The rebase replayed the commits,
so `main`'s SHAs differ from the branch's; tree equality is the check that
holds.

**Shipped by Sprint 13** — fourteen issues closed by the merge's keywords,
under the plan adopted by the merge of the Sprint 13 planning PR and its eight
decisions. Two object families and an epic close:

- **E22, Lane A1** (#823, #824) — `Portfolixir.Engines.PriceMetrics` as a pure
  engine over an injected close series: SMA-50/200 with the distance to each,
  realized volatility, maximum drawdown with peak/trough/recovery dates,
  3M/6M/12M momentum, distance to the 52-week extremes. Its shell loads the
  split-adjusted series in the security's own currency and attaches the
  computation basis; `GET /api/v1/securities/:security_id/metrics`,
  `portfolixir.securities.metrics`, and the metric strip under the price chart.
- **E23, whole** (#826–#829) — the journaled `security_events` table with its
  closed sets cast by hand, the four reads and three writes on API and MCP with
  the catalog as the default scope, the Dates tab, the Fällig card, and the
  re-import guarantee extended.
- **E11's remainder** (#806–#809, #816, #817) — the accounts bucket cell, the
  Realized-gains facet as the Trades view, the Classifications index as rows,
  editing a booking from the history, the history's filter sheet under 560 px,
  and the detail pane's tab row on the D6 shipped form.
- **Lane B** (#814) — the holdings projection's own positions on Wealth with a
  column picker over its fields.
- **Lane D** (#811) — the journal read onto the shared `ListLimit` parser.

**Registry rows this batch moves:** **FR-39/FR-40** records Lane A1 as shipped
and names what stays open under E22; **FR-44** is discharged in both
directions; the **UX-DR1–20** row records the third alignment pass and E11's
close. The Tracker Index's **E11** and **E23** lines are marked done; **E22**
stays open on Lane A2.

**Two-way coverage — the deadline Sprint 12 set was met.** That close-out
recorded #803 removing the Transactions holdings panel, and with it the column
picker that was the human half of the holdings API's `fields=` sparse fieldset,
with the human view due in the same or the **next** epic batch. This is the
next batch and **#814 shipped in it**. The rule fired, was tracked across a
sprint boundary, and was discharged on time — the first time the deadline has
been exercised end to end. Nothing in this batch is agent-only: E23's two human
surfaces landed in the same batch as its reads, and E22's human view landed
with its engine.

**Surface check (the 2026-09-03 owner decision):** one new bounded parameter
landed, `days=` on the events family, and the family is named in full. Its
three horizon-capable reads are `GET /api/v1/events/upcoming`, `/stale` and
`/unconfirmed`; `days=` is carried by the first two and is **deliberately
absent from `unconfirmed`**, because that queue has no horizon — every
unconfirmed past date belongs in it however old it is. The absence is what the
check is for: the MCP tool advertised `days=` on `unconfirmed` anyway, the
correctness hunter caught it, and the tool now has its own schema with a test
pinning the property set. `limit=` became uniform in the same batch (#811), so
the bounded-list family has one parser and no second copy to drift.

**An owner decision was taken inside the batch (#838).** ADR-0047 §6 said both
halves of a metric's basis are required, and a refused count-based metric
renders `window: null`. The owner chose variant C on 2026-09-19 and §6 is
amended: a computed metric carries the span it measured; a refused one carries
what it had and, as `required`, what it needed, with `window` the requested
span where the metric is defined over a date range and `null` where it is
defined over a count of closes. The amendment also names the wider gap the same
review exposed — **no refusal states its threshold today** — and one limit it
will not paper over: where the requirement is a coverage rule rather than a
count (`momentum`, `distance_to_extremes`), `required` carries the floor only.
The wording is adopted; the payload half rides Lane A2 into Sprint 14, so the
surface takes one contract bump instead of two.

## Implementation Status — reconciled with code (2026-09-15, Sprint 12 close-out)

Verification basis: the merge commits on `main` (d6466f7d..5ea57ea3, PR #813
rebase-merged, 28 commits linear, no merge commits), the Actions runs on the
merge push (CI 1525 and Commit authorship 539, verified green), the post-merge
issue list (30 open, each of the batch's twenty-two verified closed/completed),
and the diff of the merged tree against the pre-merge head `ceef8665` (empty).
The rebase-merge replayed the commits, so `main`'s SHAs differ from the
branch's; tree equality is the check that holds.

**Shipped by Sprint 12** — twenty-two issues closed by the merge's keywords,
`#784`–`#805` contiguous, under the Sprint 12 plan adopted by the merge of PR
#783 and its five decisions. E11's **second alignment pass**, cut from the
2026-09-12 whole-surface UX review: the defect sweep (Lane F — the top bar's
diacritics, one localized label per transaction kind with no raw-value
fallback, the history's numbers under the locale, the UX-DR15 scroller tail,
the layout sweep, sixteen strings that stopped addressing the reader), data
notes and freshness (Lane N — Wealth's data quality as data notes with the
remedy inside, a stale quote marked at all three call sites where a price is
read, every Cash-flow facet naming itself), the four specified surfaces and
both chart gaps (Lane S — Tax as a budget meter plus check list, Snapshots
where the comparison *is* the surface, Views list-first, the allocation
sunburst's basis line and readable centre, the income chart's legend and direct
labels), and the six picked variants: the Wealth two-tier KPI band and the
Overview key-figure strip (Lane K, picks A and B, `newest_quote_date` joining
both valuation reads on the API and in MCP), two-line phone rows and the filter
bottom sheet under 560 px (Lane P, picks A and B, UX-DR27), Transactions
opening on its history with the booking form as a side drawer (Lane T, pick C),
and the detail pane's reading surface, the tree's column rows and the custom
range popover (Lane D, picks A, A, A).

**Registry rows this batch moves:** the **UX-DR1–20** row records the second
alignment pass as shipped and names what remains under #356. No FR or NFR row
changes state — every issue in the batch is a UX-DR alignment item, which is
why the FR Coverage Map is otherwise untouched.

**Two-way coverage — the rule fired for the first time, on this batch's own
removal.** #803 removed the Transactions "Current holdings" panel as a
duplicate of Wealth → Holdings; that panel carried the column picker #732 added
as the human half of the holdings API's `fields=` sparse fieldset. The
projection's valuation fields are now readable over the API and MCP with no
human view. That is allowed for the batch that creates the gap provided the PR
says why (#813's briefing does), with the human view due in the same or the
next epic batch. This batch is the "same"; **Sprint 13 is the "next", and its
close-out must find #814 shipped or record a finding.** #814 was filed the day
the gap was created. Nothing else in the batch is agent-only: #798's
`newest_quote_date` shipped with its human view in the same commit.

**Surface check:** no new read-ergonomics parameter landed, so there is no
parameter family to enumerate. The one payload field added passes on both
scopes rather than one — `newest_quote_date` is on the portfolio scope and the
view scope, in the API and in both MCP tools. That is the same family FR-37
shipped half of (portfolio scope only, which became #740); not repeated here.
The surface gap the batch did leave is human and filed: the phone filter sheet
landed on the securities list (#800) and not on the transaction history
(#816).

**Filed by the batch, open:** #814 (the `fields=` human half, due Sprint 13),
#815 (the `/classifications` index is still a bare bullet list), #816 (the
transaction history needs the phone filter sheet), #817 (the detail pane's tab
row is held to none of the D6 shipped form). **Declared out by D-3 before the
batch started:** #806, #807, #808, #809 — Sprint 13 candidates.

E11's tracker **#356 stays open**: the review's remainder and the closing act's
three findings attach to it, so the epic is not finished.

Retrospective: `sprint-12-retro-2026-09-15.md`. Close-out ledger and the
process findings live there and in `sprint-status.yaml`'s log; this section
records only what changed in the requirement registry.

## Implementation Status — reconciled with code (2026-09-15, Sprint 11 close-out)

Verification basis: the merge commits on `main` (cc70b9f..c2164f54, PR #810
rebase-merged, 23 commits linear), the Actions runs on the merge push (CI 1506
and Commit authorship 520, verified green), and the post-merge open-issue list
(48 open).

**Shipped by Sprint 11** — six issues closed by the merge's keywords, under
the Sprint 11 plan adopted by the merge of PR #780 and its four decisions:
E21's remainder (#772 Bandit serves the endpoint, cowlib and its three
advisories leave the tree, CI installs the current Hex with `mix deps.audit`
unignored, every Action pinned to a SHA; #382 a per-request CSP nonce with no
inline handler left in any template and `connect-src` naming the validated
Host's socket, the HTTPS posture configured and opt-in — D-2 — so Sobelow runs
with no ignore; #776 `limit` on the nine remaining collection reads and their
MCP tools, every bounded payload echoing the limit it applied), the walk on
retired securities (#779 a priced delivery enters F_d and the lot queue at its
booked price and seeds an unpriced security's price; #610 a retired security's
stale quote is not a measurement, `price_date` per position and
`stale_priced_count` on the valuation, the Wealth page naming the holdings to
retire — D-3, risk-tier, ADR-0010 amended 2026-09-15, registry computation
version 3), and the founding question (#572 the benchmark comparison per
ADR-0046 — D-1, risk-tier, executed as signed: the `is_benchmark` flag, the
engine with its three identities pinned by exact-Decimal tests, the two API
reads with their MCP tools and the contract manifest v4 entry, the Wealth
page's picker, overlays and comparison block, DE and EN). Lane M's report
(`version-report-2026-09-15.md`) applied the Bandit swap's dependency moves,
mint 1.10.0, phoenix 1.8.14, dialyxir 1.4.8 and the MCP lockfile, and left the
toolchain, the Node image, the Hex image pin, PostgreSQL and BMAD with reasons.
No tracker to close by hand: the sprint had no epic of its own.

**The FR Coverage Map above is updated in this pass** (FR-9 row: shipped;
FR-8 row: Lane X; NFR-4–6 row: the family closed; Tracker Index E10 and E21
lines). The two-way-coverage ledger stays **empty**: Lane B shipped API and
MCP first and the human view in the same batch, Lane X's fields ship with the
Wealth finding that names them, and Lane W's bounds are a machine-read
parameter with no human view by nature (as #771 was treated at the Sprint 10
close-out). Deliberately not closed: #727 (both toolchain halves blocked
upstream; triggers re-checked 2026-09-15, none fired; #775 closed with the
reason), #811 (filed by the surface check, a Sprint 13 candidate), #314 (the
ratchet rides every batch: patch coverage 96.7 % on the merged head).

**The surface check, third use, names the `limit` family complete but for one
read.** Carried by `GET /transactions`, `/securities`, `/exchange_rates`,
`/securities/:id/quotes` (Sprint 10) and `/securities/:security_id/notes`,
`/notes/unreviewed`, `/notes/uncorroborated`, `/notes/expiring`, `/snapshots`,
`/realized_gains`, `/external_flows`, `/costs` (this batch), MCP twins alike;
`/securities/:security_id/trades` is bounded by `from`/`to` and says so in its
basis; `/journal` parses its own `limit` and clamps where `ListLimit` refuses —
filed as **#811**, checked against the route table rather than the briefing.

**One finding of the close-out's own:** the Codecov report on the promoted
head listed 45 changed lines without a test, above the 90 % patch target and
therefore no red gate — and half of them were documented behaviour paths,
several in risk-tier code (the engine's GBX pricing through GBP, its unpriced
days before the first stored FX rate, the year period, the covered-window note
on the page), that the four review roles had not asked for. Pinned in one
tests-only commit before the merge (`c2164f54`); the closing act's inputs gain
the patch-coverage listing (retrospective).

Retrospective: `sprint-11-retro-2026-09-15.md`. Close-out ledger and process
findings live there and in `sprint-status.yaml`'s log; this section records
only what changed in the requirement registry.

## Implementation Status — reconciled with code (2026-09-06, Sprint 10 close-out)

Verification basis: the merge commits on `main` (22913af..b701613a, PR #773
rebase-merged, 25 commits linear), the Actions runs on the merge push (CI 1483
and Commit authorship 497, verified green), and the post-merge open-issue list.

**Shipped by Sprint 10** — fourteen issues closed by the merge's keywords, the
E21 hardening batch under ADR-0045 and the 2026-09-05 security-review triage:
the perimeter (#758 Host guard, loopback by default, exposure warning; #759
session cookie attributes, per-installation derived salts, opt-in force_ssl;
#760 the production Compose file and release image with no secret defaults;
#761 bearer-token hygiene on API and companion), egress (#762 a deny-by-default
URL policy before every server-side fetch of a caller- or provider-supplied
URL, with per-source host lists and every redirect hop re-checked; #763 a
single bounded HTTP client — streamed byte cap, connect timeout, request
deadline — plus magic-byte checks on stored images), provenance (#766 the
import hash, note author and logo bookkeeping are system-set and refused from
a request; #767 the unarmed tables as one closed named list), imports (#768
parser robustness, a row cap and a bounded preview store; #769 the skipped-row
report), web/API hygiene (#770 generic errors and input validation; #771
`limit` on four list reads, an upsert cap, and a per-source auth throttle), and
authentication (#764 the optional single-password UI login; #765 confirmations
on the four bare destructive controls). Tracker #757 closed by hand.

**The FR Coverage Map above is updated in this pass** (NFR-4–6 row: the
perimeter shipped, with what is still open named). The two-way-coverage ledger
stays **empty**: the batch's agent-visible capabilities shipped on API and MCP
together, and its human-only surfaces (the login, the confirmations, the
imports skip report) are human-only by nature. Deliberately not closed: #382
(CSP) and #772 (Bandit — the swap that removes cowlib and its three
advisories), both the next batch by the triage's own ruling; #727 (both
toolchain halves blocked upstream, triggers re-checked, none fired).

**The surface check caught its first gap.** `limit` reached
`GET /transactions`, `/securities`, `/exchange_rates` and
`/securities/:id/quotes` with their four MCP tools, and `/journal` has an
older bound of its own — but `/securities/:id/notes`, the three note-hygiene
reads, `/securities/:id/trades`, `/realized_gains`, `/snapshots`,
`/external_flows` and `/costs` grow with the ledger and carry none. The PR
briefing claimed the family was complete; checked against `mix phx.routes` at
close-out it was not. Filed as **#776** — the second read-ergonomics family to
ship half-done after FR-37 (#740), which is the pattern the clause was added
to catch.

Retrospective: `sprint-10-retro-2026-09-06.md`. Close-out ledger and process
findings live there and in `sprint-status.yaml`'s log; this section records
only what changed in the requirement registry.

## Implementation Status — reconciled with code (2026-09-03, Sprint 9 close-out)

Verification basis: the merge commits on `main` (8771702..6de32ff, PR #754
rebase-merged, 17 commits linear), the Actions runs on the merge push
(verified green), and the post-merge open-issue list.

**Shipped by Sprint 9** — ten issues closed by the merge's keywords: the
E20 knowledge batch under ADR-0044 (#748 the append-only `security_notes`
log journal-armed at creation, #749 the thesis state as a projection in the
security read, #750 append and the four reads over API and MCP, #751 the
Research tab on the detail pane in the same batch, #752 the contract-version
read with its inventory meta-test; tracker #747), the agent-round debt (#740
FR-37 on the view and position scopes, #741 the re-import guarantee
documented, #738 the README levelled), and the historical FX gap (#737, D-1:
the ECB series as a one-shot backfill, `scope=history`, a live control in the
Cash-flow exclusion notes). Sprint 9's Lane Z added the **surface check**
clause to AGENTS.md step 5 and `Portfolixir.Knowledge` to the architecture.

**The FR Coverage Map above is updated in this pass** (FR-37 row: #740
shipped, the family discharged on every read; FR-45 row: shipped, E20 done).
The two-way-coverage ledger stays **empty**: every agent-visible capability
of the batch shipped with its human view. Deliberately not closed: #727
(both toolchain halves blocked upstream; triggers re-checked, none fired).
FR-46 stays at gate B4.2; FR-39/FR-40 remain issue-ready and unfiled — the
research log now gives derived metrics a place to be cited from.

Retrospective: `sprint-9-retro-2026-09-03.md`. Close-out ledger and process
findings live there and in `sprint-status.yaml`'s log; this section records
only what changed in the requirement registry.

## Implementation Status — reconciled with code (2026-08-22, Sprint 8 close-out)

Verification basis: the merge commits on `main` (5fe43f6..125d656, PR #735
rebase-merged, 24 commits linear), the Actions run on the merge push
(verified green), and the post-merge open-issue list.

**Shipped by Sprint 8** — fourteen issues closed by the merge's keywords:
the two-way-rule debt (#731 `?since=` human view, #732 `fields=` column
picker — **discharged inside the deadline Sprint 7 set**), the #707
design-language execution (#717 filter chips as primary filter, #718 drift
card named, #719 Σ-pill retired for data notes, #720 view switcher named,
#721 custom range validation, #723 the earned computing cue), the Sprint-7
walkthrough findings (#729 locale-spoken built-in trees, #730 the reachable
subject column), the three Cash-flow facets (#724 realized gains under
decision D-1, #725 deposits & withdrawals, #726 costs at overview level by
requirement), and the Node pin (#728, with the `@types/node` major declined
and recorded). Sprint 8's closing act added **UX-DR25** and **UX-DR26** to
the living spec.

**The FR Coverage Map above is updated in this pass** (FR-37, FR-38, UX-DR
row): the two-way-coverage ledger is **empty** — no agent-only capability
awaits a human view, because the batch's new agent surfaces (three facet
endpoints and tools, `fields=` on securities) shipped with their views in the
same batch. Deliberately not closed: #727, now carrying **both** toolchain
halves blocked upstream — the OTP move on dialyzer opaqueness, and the
Elixir 1.20.3 move reverted mid-batch because `:cover` cannot instrument its
BEAMs, so the coverage gate cannot run (evidence and re-check triggers on
the issue). Filed from the batch: #737 (no path to store a historical FX
rate) and #738 (README predates Snapshots/Tax/performance).

Retrospective: `sprint-8-retro-2026-08-22.md`. Close-out ledger and process
findings live there and in `sprint-status.yaml`'s log; this section records
only what changed in the requirement registry.

## Implementation Status — structural migration (2026-08-18)

**ADR-0042 executed (Sprint 7, Lane Z).** This document stops being a work
breakdown and becomes the requirement registry.

- **Removed:** the Epic List table, all Epic Detail sections, and every
  `##### Story` row (E6's DX batch, E17, E18, E19 — 19 rows in total, which were
  the whole of this document's story breakdown across four of nineteen epics).
- **Added:** the Tracker Index below, condensing each epic's intent paragraph
  into one line with its tracker issue.
- **Kept unchanged:** the Requirements Inventory (FR/NFR/UX-DR), the FR Coverage
  Map, the scope-ladder boundaries, and every dated Implementation Status
  reconciliation above — the sections every review actually reads.
- **Elsewhere in the same pass:** `sprint-status.yaml` lost its story rows and
  now validates (`valid: true`, from `valid: false` on five schema-invalid keys);
  #321's working agreement moved into `AGENTS.md`; ADR-0027/0028/0029/0031 and
  `docs/development/pr-review-checklist.md` were repointed off the deleted
  sections; ADR-0039 gained its gate-B3.2 ask list per ADR-0043.

The standing two-parallel-structures finding — recorded at every reconciliation
from 2026-07-25 (F2, later F7) onward — is closed by this pass. #321 is closed
by hand with the reason: it was invalidated rather than implemented, so no
closing keyword applies to it.

## Tracker Index

**This section replaces the former Epic List and Epic Detail sections**
(ADR-0042, Accepted 2026-08-17). One line per epic: its name, its tracker issue
where one exists, and its intent. It is deliberately **not** a work breakdown —
that is the GitHub tracker set's job, and the two competing with each other is
the drift this decision removed. Requirement-to-work traceability lives in one
place, the FR Coverage Map's issue column above.

Ordering follows the PRD's five phases plus cross-cutting concerns, by the
maintainer priority: **data completeness & correctness first, LLM-first
consumption second, UI/sync/modeling later.**

Epic *status* is not carried here. It lives in `development_status` in
`_bmad-output/implementation-artifacts/sprint-status.yaml`, verified against
issue state and the merge commits on `main`.

- **E1 — Correctness & invariant foundations** — *phase 1, now.* No single
  tracker (issue list: #343, #344, #346, #347, #348, #350, #314). Harden the
  money/ledger core and the mechanical guards that protect everything else: the
  owner does not read code, so the gates are load-bearing. FR-1/2/3, NFR-1/3.
- **E2 — Auditability & data safety** — *phase 1, now.* No single tracker (#353
  FR-28, #354 FR-29). The two foundational gaps from the PRD review: an
  append-only journal intercepting every write path in the same DB transaction
  (architecture D1), and backup/restore plus a lossless PP-compatible roundtrip
  export so external copies can be retired safely. FR-28/29, NFR-2. #353
  sequences before #355 — MCP writes must be journaled.
- **E3 — Account & portfolio lifecycle** — *phase 1, now.* Tracker **#417**
  (portfolio structure). Multiple portfolios usable end to end: switcher
  (#327; moving depots/accounts between portfolios is out of scope per
  ADR-0050 §14), merge/rename/delete with transaction reassignment (#328),
  import data quality and logos (#326). FR-4, FR-7.
  **Sprint 16:** the lifecycle merges (#328, and #608 for securities) under
  [ADR-0050](../../docs/decisions/0050-lifecycle-merges-under-a-reimport-contract.md),
  signed by the merge of the Sprint 16 planning PR; the importer half closes a
  live rename hazard on its own. Filed at branch opening (2026-09-24, Sprint 16
  Lane Z) under #417, where #328 and #608 already sat: the L2 issue **#884**
  (the re-import contract), and ADR-0050 §15's deferrals, each needing a
  decision — #902 (a tombstone for a source that notes or rule versions name),
  #903 (generalized identifier aliases for ISIN-less merges), #904 (a
  fail-closed probe for never-seen account identities), #905 (one-to-one
  matching on the pre-import #533 layer) and #906 (unmerge). The sixth,
  merger and spin-off, is #907 on FR-23's row. **Shipped 2026-09-29
  (Sprint 16, PR #914, `main` at `daeab17`)**: the whole of ADR-0050's build
  order, L1 to L5; #884 and #608 closed by keyword. **E3 stays open** on #328,
  which carries `needs-uat` for the owner's run on real data, and on the §15
  deferrals #902–#906, each needing a decision. **Sprint 20:** #904 is built
  by the sprint PR #1184 (FR-6), and #902, #903, #905 and #906 were closed as
  not planned at the planning merge (D-4), so of those reasons #328 remains.
  Since that merge #417 is also the area parent of open issues on portfolio
  structure and instrument lifecycle (D-14); Sprint 20 filed #1187, #1191 and
  #1211 under it.
- **E4 — Import completeness** — *phase 1, XML gated.* No tracker since the
  Sprint 16 planning: **#470** (transactions/imports UX) is closed by hand with
  all seven sub-issues done, and the gated item #333 was closed by the
  2026-09-23 triage. Lossless PP XML import stays **scope-gated**: it requires
  the AGENTS.md amendment plus an ADR before any implementation, and NFR-9's
  B6 backstop makes that mechanical. CSV/JSON v1 is shipped. FR-5.
- **E5 — Analytics engine** — *phase 2, next.* Tracker **#418** (analytics). The
  read models the agent consumes: IRR alongside TTWROR (#316), income report
  (#331), and the allocation mechanics — target-consistency hints (#318),
  per-security exclusion (#329), cash in the 100 % basis (#335), classification
  value view (#334). FR-8/10/11.
  **Sprint 31:** #418 also carries FR-60's first slice (#1480) and
  ADR-0062 §13's two deferred asks (#1481, #1482). It has reached GitHub's
  100 sub-issues, so the money lens's FR-11 filing **#1485** sits under
  #416.
  **Sprint 32:** FR-60's second slice (**#1562**, closed by #1565), I60's
  widgets (**#1563**) and the UAT's **#1567** are filed in #418's area
  without a parent, because #418 holds GitHub's 100 sub-issues.
- **E6 — LLM/MCP surface** — *phase 2, next.* Tracker **#419** (LLM/MCP). Make
  Portfolixir fully agent-operable: precomputed analytics over API and MCP (#349,
  FR-13) and data-maintenance tools at API parity (#355, FR-14) so an agent
  replaces manual entry — gated by the audit journal (#353). The 2026-07-18 DX
  batch (FR-30..33: all 13 kinds bookable, stable holding identifiers,
  booking semantics documented at the point of use, slim securities listing)
  shipped and closed. Its agent-native successors are FR-37/FR-38 in section J.
  FR-13/14/15/16.
- **E7 — Rebalancing guidance (gated)** — *phase 2, gated.* **No tracker and no
  issue** — it needs the guidance-vs-action scope decision first. FR-12,
  both-direction guidance ranked by drift. The binding constraint on any future
  issue: **it must never place or prepare orders.** ADR-0023 permits
  display-only corrective quantities beside the drift figure and nothing beyond.
- **E8 — Read-only sync (gated)** — *phase 3, gated/later.* No tracker (the former
  umbrella #320 closed 2026-09-23 as superseded, backlog triage §3.2).
  comdirect / bunq / bitcoin.de / watch-only acquisition (FR-17–21). **Hard
  scope gate B3.3:** AGENTS.md forbids broker/bank sync, and entering this epic
  requires an ADR plus an AGENTS.md amendment limited to *read-only* acquisition
  — the permanent non-goal is a connection that can act. OQ-4 (bitcoin.de) and
  OQ-6 (unattended-sync feasibility) are open.
- **E9 — Product-type modeling** — *phase 4, later, discovery-first.* No single
  tracker (#330 bonds, #340 pension parking lot). Per the PRD, **each modeling
  FR is preceded by its own discovery story** that fixes acceptance criteria
  before implementation. FR-22/24/25. Corporate actions (FR-23) moved to E17 on
  2026-07-18 — no double-tracking.
- **E10 — Planning & simulation** — *phase 5, later.* No single tracker (#332).
  What-if simulator (FR-27, gated at ladder level (d) since 2026-08-12),
  benchmark comparison (FR-9 — the founding "was it worth it?" question,
  ungated 2026-08-12 as ladder level (b), filed as #572; **its first shipped
  item**: the benchmark comparison, ADR-0046 signed 2026-09-07 and executed
  as signed in Sprint 11 — PR #810 merged 2026-09-15, #572 closed), retirement
  projection (FR-26, backs Success Metric 3, discovery-first).
- **E11 — UX & accessibility** — *cross-cutting, priority 3.* Tracker **#356**.
  Held against the living design-language spec (`design-language/DESIGN.md` +
  `EXPERIENCE.md`), which since ADR-0038 is the authority the design-critic
  review holds every user-visible batch against. UX-DR1–20; DR15–DR20 name the
  drift families the alignment stories are cut from. The first alignment pass
  was Sprints 7–8; **the second shipped with Sprint 12 (PR #813, merged
  2026-09-15), closing #784–#805**, cut from the 2026-09-12 whole-surface review
  (`planning-artifacts/ux-review-2026-09-12.md`, #784–#809 under this tracker).
  **The third pass closed the epic: Sprint 13 (PR #832, rebase-merged
  2026-09-19, `main` at `6e7de6ef`) shipped all six of the remainder** —
  #806–#809 plus the Sprint 12 closing act's #815–#817 — with #815 closed by
  hand as #808's duplicate and **tracker #356 closed with the evidence**.
  E11 does not reopen: further UX work is held against the living spec by the
  standing design-critic gate every user-visible batch passes (ADR-0038), not
  by a tracker, and this batch's own design findings that fell outside its
  scope are filed as #833–#837 and #842.
- **E12 — Localization & docs** — *cross-cutting.* No tracker (#313, closed).
  Multilingual docs site (NFR-7); the UI's de/en gettext coverage is shipped and
  enforced by `localization_test.exs`.
- **E13 — Buckets & views** — *now.* Tracker **#448**; decision in **ADR-0018**.
  Tag-based wealth scoping: separates **total wealth** (everything, counted
  once) from **per-view subsets** (strategy, rebalancing, per-person) with one
  primitive — overlapping **buckets** on holdings, consumed by named **views**
  whose totals are single-count and **never** the sum of buckets. Supersedes
  ADR-0013's per-security exclude flag.
- **E14 — CSS consistency & design-system hardening** — *priority 3.* Tracker
  **#451**. The UI read as inconsistent not because the design system was
  missing but because it existed and was neither enforced nor complete: tokens
  present alongside 57 hard-coded hex colours, no spacing scale, no heading
  ramp (UX-DR14). Enforcement is live —
  `test/invariants/css_token_discipline_test.exs` ratchets raw hex downward and
  fails the build on any new hard-coded colour.
- **E15 — View-bound SOLL plans** — *phase 2, next.* Tracker **#463**; decision
  in **ADR-0020**. A target **plan belongs to a view**: targets keyed by
  `(view, classification, category)` with `view_id NULL` as the portfolio-wide
  Gesamt plan, and the cash target moved into the plan. This fixes by
  construction the incoherence where two strategy views collided to ~200 % and a
  category with a target but no in-scope value rendered as a ghost row. Extends
  FR-11; API/MCP parity per AR-11.
- **E16 — Plan versions & depot snapshots** — *phase 2/5 bridge, next.* No
  tracker; decision in **ADR-0027** (signed off 2026-07-16, amended 2026-08-15
  for transaction costs → #708). Three decisions: a **snapshot is a ledger
  marker** (name, view scope, as-of date, no copied data — holdings derive by
  projecting the ledger, which ADR-0004 makes near-free); the **v1
  counterfactual is buy-and-hold** of the snapshot positions over real quote
  history against the view's real TTWROR since the as-of date; and **plans are
  named, versioned entities** (active/draft/archived, at most one active plan
  per ADR-0020 scope). Explicitly not in scope: old-plan rebalancing simulation
  and fictitious trades — that is FR-27.
- **E17 — Corporate actions as ledger events** — *phase 2/4 bridge.* Tracker
  **#338** (closed 2026-07-31); decision in **ADR-0028**. **Ledger events first,
  wizard second** — the daily operator is an MCP agent that cannot reach a UI
  wizard, and the event representation *is* projection semantics. Quote-history
  continuity is append-only adjustment factors, never mutated history (NFR-2).
  FR-23. Merger and spin-off, ADR-0028 §4's follow-on, are filed as #907
  (2026-09-24, deferred by ADR-0050 §15, needs a decision) without a parent.
- **E18 — Stable identities & reconciliation** — *phase 2.* Tracker **#603**
  (closed 2026-07-31); decision in **ADR-0029**. A fresh PP import re-rolled IDs
  and orphaned the accumulated E13/E15/E16 strategy configuration. The epic makes
  that configuration survive a re-import, with the ISIN-less case (crypto,
  watch-only) and the ISIN-changed case settled in the same ADR. FR-34/35;
  import idempotency is risk-tier.
- **E19 — Recorded tax-statement snapshots** — *phase 2.* No tracker; decision in
  **ADR-0031** (gate #612 signed off 2026-07-25). The number a trim decision
  hangs on — how much realised equity gain is still free of
  Kapitalertragsteuer this year — **cannot be derived**: Portfolixir folds cost
  basis as a running average, German taxation mandates strict FIFO, and
  Teilfreistellung, Vorabpauschale, chronological allowance consumption and
  prior-year carry-forward are not in the transaction data at all. A derived pot
  would be wrong, and invisibly so. The epic therefore **records** the statement
  block as a dated snapshot and validates it against the closed § 32d Abs. 1
  EStG formula — a self-checking transcription. Forward projection and the
  `tax_bucket` attribute it needs sit behind their own gate. FR-36.
- **E20 — Security knowledge log** — *phase 3 (agent-first).* Tracker **#747**
  (#748–#752); decision in **ADR-0044** (signed 2026-09-03), scheduled by the
  Sprint 9 plan as Lane A. What an agent knows about a security is recorded as
  an **append-only** research log — dated, sourced, typed entries that are
  never updated and never deleted; a refuted finding is withdrawn by a
  retraction that supersedes it and both stay readable — and the B4.1 thesis
  state (thesis, status, conviction, invalidation condition, time stop, last
  reviewed) is a **projection** over that log, never maintained beside it.
  Four reads are the acceptance criteria (a security's log, positions
  unreviewed for N days, uncorroborated entries, blocks expiring within N
  days), the human timeline lands in the same batch, the table is journaled
  from its first migration, and the surface gains a contract-version read so
  an agent can notice the contract changed. FR-45 (FR-46 stays at B4.2).
  **Sprint 25:** gate B4.2 closed by ADR-0055, and FR-46 and FR-47 shipped
  agent first as their own table beside the log (#1395, under #419): a
  prediction links to its thesis entry by `note_id`, and neither the log
  nor its projection changed.
- **E23 — Security events** — *phase 3 (agent-first), now.* Tracker **#822**,
  filed at branch opening (Sprint 13 Lane Z), with stories #826 (the journaled
  table), #827 (the four reads on API and MCP), #828 (the "Termine" tab and the
  "Fällig" card) and #829 (the re-import guarantee); decision in **ADR-0048** (gate B3.4,
  signed 2026-09-19 by the merge of the Sprint 13 planning PR), scheduled by
  the Sprint 13 plan as Lane E. A dated calendar fact about a security —
  earnings, ex-dividend and payment dates, lockup expiries, index reviews,
  shareholder meetings, regulatory decisions, guidance — that **books
  nothing**, and is therefore its own table rather than a ledger event
  (ADR-0028 is the other thing: a split changes a position). Two boundaries
  are structural: it covers **every security in the catalog by default**,
  because a purchase candidate with zero holdings is exactly the security
  whose dates matter, and entry is **manual or agent only** — nothing fetches
  a calendar (B3.3 stays shut), nothing alerts (B3.7) and nothing evaluates
  rules over it (B3.6). Four reads are the acceptance criteria; the table is
  journaled from its first migration and survives a PP re-import, pinned in
  the same batch. FR-44. **Done 2026-09-19 (PR #832, `main` at `6e7de6ef`)**:
  all four stories shipped with both human surfaces in the same batch, so
  ADR-0048's deferred-view clause never had to fire.
- **E22 — Derived metrics per security and per view** — *phase 2, done.* Tracker
  **#821**, filed at branch opening (Sprint 13 Lane Z), with stories #823 (the
  per-security engine, its read and its MCP tool) and #824 (the human view on
  the chart tab); #825 files the per-security invalidation basis that ADR-0047
  §8 names as the prerequisite for ever caching `security_metrics`; decision in **ADR-0047**
  (signed 2026-09-19 by the merge of the Sprint 13 planning PR), scheduled by
  the Sprint 13 plan as Lane A. Scope-ladder **level (a)**: moving averages,
  realized volatility, drawdown, momentum and distance to extremes per
  security; volatility, risk-adjusted return, maximum drawdown with its window
  and correlation among the largest positions per portfolio or view, added to
  the existing risk read rather than a second endpoint. The ladder released
  this level on 2026-08-12 and the derived-value mechanism landed in Sprint 7;
  what was missing for four sprints was a decision on **what a metric is
  measured over**, which is what the ADR settles — including the one invariant
  the epic exists for, that a deposit is not a return. Risk-tier. FR-39, FR-40;
  FR-41 and FR-42 are level (b) and stay unfiled, each needing its own
  argument. **Done 2026-09-23 (PR #846, `main` at `c0746222`)**: the per-
  security half shipped in Sprint 13, the portfolio and view half (#847),
  `required` (#838), the Risk tab (#848) and the per-security basis (#825) in
  Sprint 14; tracker #821 closed by hand.
- **E21 — Security hardening: perimeter, egress, provenance** — *cross-cutting,
  now.* Tracker **#757** (#758–#772); decisions in **ADR-0045** (signed
  2026-09-05) and the 2026-09-05 security review triage (D-3, D-4), scheduled
  by the Sprint 10 plan. The 2026-09-03 whole-system review found the system
  sound inside its trust boundary and the boundary itself unenforced: prod
  binds every interface, the documented deployment is the development
  configuration, nothing validates the request's Host, and an operator-supplied
  URL is fetched unchecked. The epic makes the perimeter real (Host guard,
  loopback by default, hardened session, production Compose, optional
  single-password UI authentication), bounds every outbound request, makes
  provenance fields system-set, and hardens the import parsers. CSP (#382),
  the Bandit swap (#772) and the `limit` surface (#776) shipped in Sprint 11
  (PR #810, merged 2026-09-15); the family is closed. NFR-4, NFR-2, NFR-10.
- **E24 — Policy rules** — *phase 3 (agent-first), done.* Tracker **#861**,
  filed at branch opening (Sprint 15 Lane Z) under area #418; decision in **ADR-0049** (gate
  B3.6, signed by the merge of the Sprint 15 planning PR), scheduled by the
  Sprint 15 plan as Lane A. The operator's caps, floors and bands stop living
  as prose in scheduled prompts: a rule is a stored predicate over a figure the
  product already serves, **versioned and effective-dated** so the standard in
  force on a date is a read rather than journal forensics, and evaluated at
  read into findings whose `undetermined` state never passes. A finding names
  the rule and the measured value and **carries no action** (key-set
  meta-test); the lens's generic thresholds and the operator's rules stay two
  mechanisms that never read each other. The operator's view lands in the same
  batch (pick F1). Flow rules (`protected`, `budget`) are deferred and filed;
  the rebalancing digest (B3.5), push delivery (B3.7) and replay (level (d))
  stay shut. FR-43; FR-48 becomes reachable without a findings store. **Done
  2026-09-24 (PR #867, `main` at `096b80e5`)**: all four stories shipped with
  the operator's view in the same batch as the API and MCP reads.
- **E25 — Security hardening, second pass** — *cross-cutting, done.* The
  2026-09-24 whole-system review (`security-review-triage-2026-09-24.md`,
  adopted by the merge of the Sprint 16 planning PR), scheduled by the
  Sprint 16 plan as Lane H and Lane S. Tracker **#883**, filed at branch
  opening (2026-09-24, Sprint 16 Lane Z) with its eight group issues: #886
  (S1 credentials and sessions), #887 (S2 deployment and logging), #888 (S3
  outbound requests and provider data), #889 (S4 input bounds and cost, #868
  folded in), #890 (S5 import robustness), #891 (S6 the audit trail and
  integrity), #892 (S7 browser and agent-surface hygiene) and #893 (S8 CI
  supply chain). The follow-ups the triage names inside its rows are filed
  under the tracker and not in the batch's scope: #894 (dry-run deletes,
  G28), #895 (a Compose network split, F62), #899 (the architecture's
  Idempotency-Key, G31, for Sprint 17), and three that need a decision —
  #896 (a per-portfolio rule cap, F74), #897 (commit-ordered delta cursors,
  G06) and #898 (the database-role migration, T-6). The hotfix's issue (S0)
  is #879, closed by PR #880 ahead of the batch. The triage names each
  weakness in public from the moment the planning branch is pushed, so the
  public window runs from that push to the batch's merge (plan D-4). The
  review found the trust boundary E21 built still standing, and one runtime defect outside every gate: the
  release image's frozen base tag shipped an Erlang/OTP with published TLS
  client advisories, fixed by the hotfix of plan D-2 ahead of the batch. The
  rest is hardening with reach labels: credentials and sessions, the
  deployment files and log level, provider redirects and plausibility, input
  bounds and cost, import robustness, the audit trail's remaining silent
  paths, browser and agent-surface hygiene, and the CI supply chain. NFR-4,
  NFR-2, NFR-10. NFR-9 is Lane N's #885, under #420; S3's redirect fix lands
  first so that its B2 backstop pins the corrected chokepoint. **Done
  2026-09-29 (PR #914, `main` at `daeab17`)**: 103 of the triage's 108 items
  shipped (F77 by the hotfix before the batch), one partial (F15, its context
  half filed as #950), none deferred; the per-item record is the triage's
  Part 7. The eight group issues closed by keyword, the tracker #883 by hand.
  The triage's follow-ups #894–#899 stay open under their own reasons.
  **Sprint 25:** #894 (dry-run deletes, G28) is built by the sprint PR
  #1398 (X1, idea F21) and closes by its keyword.

- **E26 — Launch readiness: the agent's first contact and the operator's
  first look** — *cross-cutting, now.* Opened by the owner's launch path of
  2026-10-01 (`feedback-triage-2026-10-01.md`), which supersedes the
  2026-09-23 runway's "maintenance mode after Sprint 18": polish, then
  announce to a small group of self-hosters who run LLM agents, then widen.
  Its exit criterion is the **launch test** of the Sprint 17 plan's D-1 (a
  fresh agent, given only the README and `llms.txt`, installs an instance,
  converts a synthetic bank export through the `import_converter` prompt and
  answers three questions with known answers exactly); passing it is
  necessary for the announcement and not sufficient, the owner decides.
  **Sprint 17** carries the agent's half (Sprint 17 plan D-2): MCP tool
  profiles (#992), steering between the duplicate scope tools (#993), a
  schema budget (#994), MCP prompts (#983), the LLM-facing entry (#982), the
  README (#981), and the trades' reach with an annualized figure and the
  unmatched sells named (#984, rescoped by D-7: the portfolio-wide list
  already existed as Cash-flow → Realized); beside it the two harnesses the
  Sprint 16 retrospective asked for (#995 seeded upgrades, #996 lock order),
  calendar versions made by the Release workflow (#997), and the launch test
  itself (#998). **Sprint 18** carries the operator's half: FR-41 as the
  calculation breakdown (ADR-0051), the UI polish lane, the human
  documentation and its screenshots from the synthetic seed. Tracker
  **#991**, filed at PR α's branch opening (2026-10-01, Sprint 17 Lane Z);
  #981–#984, filed that morning without a parent, moved under it. The
  follow-ups the plan's decisions name sit under the tracker and are not
  Sprint 17's scope: #999 (scoped API tokens, D-5), #1000 (income inside a
  trade, D-7 and OQ-6), #1001 (the matcher's lot scope, D-7), and the
  Sprint 18 candidates of D-8: #1002 (excess return per trade), #1003 (a
  returns heatmap), #1004 (a presenter mode). **Sprint 17's half shipped
  2026-10-02** in three lane PRs: α #1005, β #1008, and γ through #1035
  (#1028 went to α's branch instead of `main`). `main` is at `e06bd4fd`, with
  the calendar releases 2026.10.1–2026.10.3. #981–#984 and #992–#997 closed by
  keyword. #998, the launch test, closed at the close-out with its record. The
  epic stays in progress for Sprint 18's half. **Sprint 18 planned
  2026-10-02** (`sprint-plan-2026-10-02-sprint18.md`, adopted by the merge
  of its planning PR, which signs the ADR-0034 amendment for #1031): four
  lane PRs. α carries the two money bugs (#1023, #1031) and upgrade safety;
  β carries FR-41 with #901, a view-less total read (#1007) and the Trades
  tab's p. a. figure (#1029); γ carries the polish lane with deleting a
  booking from the screen (#912) and #330; δ carries the human
  documentation. A second exit criterion is added: the operator's
  first-look test (that plan's D-1). Out of Sprint 18 by its D-2: #1002 to
  #1004, #899 and #900. **Sprint 18's half shipped 2026-10-04** in four
  lane PRs merged in order: α #1040, β #1049, γ #1054, δ #1075 (`main` at
  `64b65923`, releases 2026.10.4–2026.10.7). Both exit tests passed:
  the operator's first-look test (#1041, closed with its record) and the
  agent's launch test. The epic stays in progress for the owner's
  announcement decision; #1076 and #1081 (needs-decision) touch the launch
  path, and `launch-readiness-2026-10-04-sprint18.md` is the input. **Sprint 19 planned 2026-10-04**
  (`sprint-plan-2026-10-04-sprint19.md`, adopted by the merge of its
  planning PR, which signs ADR-0053 for #1076): trust before the
  announcement, in three lane PRs and with no new feature. α carries the
  money a stranger checks first (#1076 under ADR-0053 with its correction,
  #1055, #1051, #1048, #1081, #1068, #1078, #1094); β the first run behind a
  firewall and the agent's reads of what the operator sees (#1042, #1092,
  #1093, #930, #933, #1043, #1045, #1044, #948, #923, #917, #1056, #1091's
  read, #959, #1077, #1046, #1047); γ the screens' second conformance pass
  (#1083, #1082 and 25 more, #1091's screen). Four exit criteria (the plan's
  D-1): every H issue closed, the first-look test again with "is this
  everything?" per figure and a PP CSV round trip, the agent's launch test
  on the documented build route, and fewer than 100 open issues at the
  close-out. #1079 and #1080 close as not planned (D-5); #1052's two-way
  deadline is missed on purpose and recorded (D-6). **Sprint 19 shipped 2026-10-07** in
  three lane PRs merged in order: α #1100, β #1129, γ #1144 (`main` at
  `95bc398e`, releases 2026.10.10–2026.10.12). M2, ADR-0053's correction, was
  cut by the owner's answer "JSON" (D-2). Every H issue closed, and the
  first-look test passed. The launch test's build route is not proven on a
  machine that reaches no Debian mirror; the agent's part passed on the
  from-source route. 132 open issues failed the fewer-than-100 criterion.
  The epic stays in progress: the failed criteria become Sprint 20's plan,
  and `launch-readiness-2026-10-07-sprint19.md` is the owner's input.
  **Sprint 20 planned 2026-10-07** (`sprint-plan-2026-10-07-sprint20.md`,
  adopted by the merge of its planning PR, which signs three risk-tier
  amendments: ADR-0053 for #1098 and #1118, ADR-0015 for #1108 and #1107,
  ADR-0050 for #904 and #973): the numbers a switcher's import books, in
  three lane PRs with no screen lane. α carries what the importer books
  (#1098 with the correction, #1118, #904, #1120, #1168, #1140, #1128,
  #1173, #1174); β what the ledger reports about it (#1108, #1107, #1142,
  #1101, #1124, #1110, #922); γ 34 issues with no rendered change. A
  decision pass answers all 46 needs-decision issues (D-4: 27 not planned,
  each with what reopens it). The build route of the launch test moves to
  the owner's host (D-3). Four exit criteria: every H issue closed, the
  switcher's round trips, the build route in two halves, and fewer than
  100 open issues with every open question answered. **Sprint 20 built
  2026-10-09**, under ADR-0026's two-PR amendment of 2026-10-08: the sprint
  PR #1184 (Lane M, α, β) merged (`main` at `86c577ec`, release
  2026.10.13), and the stacked PR #1215 (γ and the close-out) merges after
  it. Nothing was shrunk; silence on D-2 built the correction. All four exit
  criteria pass once #1215 merges: every H issue closed by keyword; the four
  round trips (the rates by their integration test, since the ECB's host
  answers 403 from this session); the build route, by CI's `compose-smoke`
  for the build and the agent's launch test from source for its part, with
  three exact answers; and 84 open issues. **#991 is full** at GitHub's 100
  sub-issues and closes with the announcement decision. Since the planning
  merge every open issue has its area tracker (D-14): #416 data, import,
  export and audit; #417 portfolio structure and instrument lifecycle; #418
  analytics, dashboard and charts; #419 LLM and MCP; #420 engineering
  quality and process. The sprint's 31 filings sit under them (15, 3, 6, 3
  and 4). The epic stays in progress for the owner's announcement decision
  alone, and `launch-readiness-2026-10-09-sprint20.md` is its input.

  **Sprint 21 planned 2026-10-09** (`sprint-plan-2026-10-09-sprint21.md`,
  adopted by the merge of its planning PR, which signs four risk-tier
  amendments: ADR-0015 for #1198, #1199 and #1196, ADR-0053 for #1188,
  #1193, #1194 and #1205, ADR-0050 for #1195, ADR-0051 for #928). It is
  not E26's scope: the money after the first import and the UI batch on
  nine boards, under the area trackers, as one sprint PR and one stacked
  PR. E26 stays in progress for the owner's announcement decision alone.
  **Sprint 21 amended 2026-10-27**
  (`sprint-plan-2026-10-27-sprint21-amendment.md`): the security review's
  fix batch builds first, as Lane S, and the sprint runs as three PRs.
  **Sprint 21 built and merged 2026-11-01**: the sprint PR #1296 (Lane M,
  Lane S; release 2026.11.1), stacked PR 1 #1318 (α, β; 2026.11.2) and
  stacked PR 2 #1344 (γ and the close-out; 2026.11.3), fast-forwarded in
  order on the owner's go. The four amendments are built as signed. D-1's
  criteria 1 to 3 pass; the fourth, fewer than 60 open issues, fails (112
  after the merges, because the sprint filed 96). Still not E26's scope: the epic stays in
  progress for the owner's announcement decision alone, and
  `launch-readiness-2026-10-09-sprint20.md`, with its "Since version 3"
  section, is the input.

  **Sprint 22 planned 2026-11-01** (`sprint-plan-2026-11-01-sprint22.md`,
  adopted by the merge of its planning PR, which signs ADR-0026's severity
  amendment and four risk-tier decisions: ADR-0003 for #1291, ADR-0050 for
  #1313, ADR-0015 for #1335 and the plan's D-5 for #1309). A severity pass
  over every open issue sorts the backlog: every S1 and S2 builds, with I1
  (#1351); the S3s move onto twelve per-screen polish trackers under the
  area trackers. Not E26's scope: the epic stays in progress for the
  owner's announcement decision alone.
  **Sprint 22 built 2026-11-02, not merged at its close-out**: the sprint
  PR #1367 (Lanes F, M and R) and the stacked PR #1372 (Lanes A, U and I),
  each to be merged by the owner's button. Every S1 and S2 of the severity
  pass closes by keyword, and I1 lands on Wealth Holdings, the Overview
  and Cash flow; its later pages follow in Sprint 23. Still not E26's
  scope: the epic stays in progress for the owner's announcement decision
  alone.
  **Sprint 23 built 2026-11-03** (`sprint-plan-2026-11-02-sprint23.md`,
  adopted by the merge of its planning PR, which signs ADR-0053's
  amendment of 2026-11-02 for #1371): the sprint PR #1377 (Lanes E, M and
  R) merged, release 2026.11.6, and the stacked PR #1379 (Lanes V, C and
  I) retargeted to `main` for the owner's merge. Both S1s and both S2s
  Sprint 22 filed close by keyword, #1115 moves the companion to the MCP
  SDK v2, every agent-only read has its screen, and I1 lands on its nine
  later pages. Still not E26's scope: the epic stays in progress for the
  owner's announcement decision alone.
