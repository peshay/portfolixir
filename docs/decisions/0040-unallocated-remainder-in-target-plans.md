---
layout: docs
title: "ADR-0040: a target plan states its unallocated remainder"
description: A plan whose weights deliberately sum to less than 100% is a legitimate strategy, not an error. The remainder becomes an explicit, named part of the plan; drift is computed against the allocated portion so an intentionally unused category cannot smear a phantom deviation across its siblings; and the warning is reserved for the two states that really are wrong - a sum above 100% and a position-vs-category conflict.
---

# ADR-0040: a target plan states its unallocated remainder

- **Status:** Accepted (owner decision 2026-08-15, recorded in
  `_bmad-output/planning-artifacts/feedback-triage-2026-08-15.md` Round 2/A2;
  decision gate per [ADR-0026](0026-epic-batch-workflow.html))
  **Amended on 2026-12-05** (the Sprint 37 planning PR; the owner's answer
  to AD-3 of the architecture triage: a blank parent counts with its
  children, and a cash target is measured against the whole portfolio).
- **Date:** 2026-08-15

## Context

The plan editor treats any weight sum other than 100 % as a mismatch: the Σ row
gains `is-target-mismatch`, a warning colour and a red ✗. That rule assumes
every plan intends to allocate everything.

The owner's plan does not, and the reason is ordinary strategy rather than an
oversight: one satellite category is deliberately not fully used, so the
top level is set a little short on purpose. The system has no way to express
that. It can only be silent (leave the gap and live with a standing red mark)
or lie (inflate a weight the owner does not intend).

Two further defects follow from the same missing concept, and they are worse
than the visual one:

1. **Drift is computed against a plan that does not add up.** Every category's
   actual weight is measured against a target set whose total is below 100 %, so
   the unallocated share is silently distributed as apparent overweight across
   the categories that *do* carry a target. The "Needs attention" card on the
   Overview ([ADR-0022](0022-task-oriented-information-architecture.html)) then
   surfaces deviations that are an artifact of the gap, not of the portfolio.
2. **An agent reading the plan sees weights that do not sum to 100 % and has to
   guess.** Under the two-audience identity (#663) that is a payload defect: the
   plan omits a fact the reader needs, so the reader invents one.

Nothing in [ADR-0020](0020-view-bound-soll-plans.html) (plans belong to a view),
[ADR-0027](0027-plan-versions-and-depot-snapshots.html) (plans are named and
versioned) or [ADR-0030](0030-position-level-soll-targets.html) (positions steer,
categories roll up) decided what a short sum *means*. It was implemented as an
error because that was the only unambiguous reading available at the time.

## Decision

### 1. The remainder is part of the plan, stated on purpose

A plan carries an **unallocated remainder**: `100 % − Σ(top-level effective
weights)`, surfaced as a named row rather than derived silently by each reader.
It is a first-class part of the plan's meaning — "this share is deliberately not
steered" — not a rounding artifact and not an error.

The remainder is **computed, never stored**. Storing it would create a second
number that can disagree with the weights it is derived from, which is the
failure [ADR-0004](0004-holdings-derived-from-transactions.html) exists to
prevent. It is materialized only where every other derived value is, under
[ADR-0039](0039-durable-derived-values.html)'s rules.

### 2. Drift is computed against the allocated portion

Where a plan carries a remainder, per-category drift compares each category's
actual weight against its target **within the allocated portion**, so the
unallocated share is not distributed across the targeted categories as phantom
deviation. The drift sign convention of
[ADR-0023](0023-drift-sign-and-display-only-rebalancing-hints.html) (positive =
overweight) is unchanged; only the base of the comparison is stated.

The alternative — leaving drift against the full 100 % — would mean the Overview
card keeps reporting deviations nobody can act on, which is the same "alarm
without an address" defect this feedback round found elsewhere.

### 3. The warning is reserved for the two states that really are wrong

The mismatch cue (`is-target-mismatch`, the ✗, the warning colour) applies to:

- **a sum above 100 %** — over-allocation is unsatisfiable by construction, so
  it is genuinely an error;
- **a position-vs-category conflict** — the explicit/position-sum divergence
  [ADR-0030](0030-position-level-soll-targets.html) §2 already stores and
  surfaces, whose `conflict` flag stays exactly as decided there.

A sum **below** 100 % is neither. It renders as the remainder row, at ordinary
weight, with no warning colouring.

The badge microcopy is in scope for the design engagement (#707): "Σ conflict"
is jargon and does not say which of the two conflicts it means.

### 4. It is in the payload, both directions

The plan read endpoint and its MCP tool carry the remainder alongside the
weights, as a Decimal string like every other financial value, with the same
allocated-portion basis stated for the drift figures that accompany it. An agent
must not have to subtract to discover that a plan is short on purpose, and must
not be able to read drift without knowing what it is drift against.

## Consequences

- Positive: a deliberate strategy becomes expressible; the Overview card stops
  reporting artifacts; the plan payload becomes self-describing; the warning
  regains meaning by firing only on real errors.
- Negative / accepted: two plans with identical weights but different intent are
  still indistinguishable — the remainder says *how much* is unsteered, not
  *why*. A reason field was considered and rejected as prose nobody maintains.
- Risk-tier attention ([ADR-0036](0036-risk-tier-rides-the-batch.html)): the
  drift-base change alters a number the operator steers by. Its own commit
  group, a verification pass on the drift arithmetic, and an explicit callout in
  the reviewer briefing. Existing drift tests pin the full-allocation case and
  must keep passing unchanged — a plan summing to 100 % has a zero remainder and
  is therefore untouched by §2 by construction.
- Migration: none. Existing plans that sum to 100 % gain a zero remainder and
  behave exactly as before; plans that are short stop being flagged.

## References

- [ADR-0020](0020-view-bound-soll-plans.html) — plans belong to a view
- [ADR-0023](0023-drift-sign-and-display-only-rebalancing-hints.html) — drift sign
- [ADR-0027](0027-plan-versions-and-depot-snapshots.html) — named plan versions
- [ADR-0030](0030-position-level-soll-targets.html) — position-level targets and
  the conflict rule this decision leaves intact
- [ADR-0039](0039-durable-derived-values.html) — how a derived value is kept
- Owner feedback triage 2026-08-15, Round 2/A2 (the decision), Part 2/D3 (the
  observation that led to it)

## Amendment: a blank parent counts with its children, and the cash target is a share of the whole (2026-12-05, owner decision; the Sprint 37 planning PR)

**Why.**

- **One plan had three sums.** §1 says "top-level effective weights" and
  does not say what a top-level category without a weight of its own is
  worth. The plan editor rolled such a parent up from its children. The
  engine counted only the roots that carry a weight themselves, and kept
  the rolled-up figure as a third number (`deep_target_sum`,
  [ADR-0030](0030-position-level-soll-targets.html) §4's fix round) that
  no drift used. For "Core 60 %, Satellite blank, its children 25 % and
  15 %" the editor read "100 % ✓". Wealth, the Overview, the API and the
  MCP tools read 60 % with 40 % unallocated and divided every target by
  0.6. A portfolio held exactly on that plan was reported 40.0, 16.7 and
  10.0 pp below target (the architecture review of 2026-11-24, R-003;
  run again on `main` at `094735a` on 2026-12-05).
- **The cash target was divided by the sum it helped make.** With "Core
  50 % and Satellite 10 % under a blank parent, cash 40 %" the top-level
  sum was the cash target alone, so every target was divided by 0.4 and
  the cash row read 60 pp below target on a portfolio held on plan
  (#1484). With a cash target of 5 % and no category target, cash held
  at 8 % read "92 pp below target" (R-027).
- **The owner decided both on 2026-12-05** (AD-3 of
  `architecture-review-triage-2026-11-24.md`, put again in the Sprint 37
  planning session): option (a) for the blank parent, and "measured
  against the whole portfolio" for the cash target.

**What changes.**

1. **A category's effective target has three sources, in this order.**
   The sum of its position rows where it has any
   ([ADR-0030](0030-position-level-soll-targets.html) §2, unchanged);
   else its own weight where one is stored, an explicit 0 included; else
   the sum of its children's effective targets where at least one child
   has one. A category with none of the three has no target. The row
   says which source it read (`target_source`: `positions`, `own`,
   `children`, or null), and `has_target` is true for all three.
2. **The plan's sum is the sum of the root categories' effective
   targets, plus the cash target.** This is what §1's "top-level
   effective weights" means from now on, on every surface: the plan
   editor, Wealth, the Overview, the policy read, the API and the MCP
   tools. One function in the Portfolios context computes it, and the
   editor and the engine both call it. The remainder of §1 is 100 % minus
   this sum. The currency tree keeps its rule: cash is inside its
   categories there, so its cash target is not added (#407).
3. **`top_level_target_sum` carries this sum.** `deep_target_sum` stays
   in the payload for readers of the old shape and equals it minus the
   cash target, as today. The line "targets deeper in the tree" goes: no
   plan reads 0 % at the top while it steers below.
4. **The cash target is a share of the whole portfolio and is never
   scaled.** The cash row's drift is its actual weight minus its target,
   in every plan. A view that steers by a cash target alone stays in
   target mode, as built and documented: its cash row drifts against the
   stored target, and its categories have no target and so no drift
   ([ADR-0023](0023-drift-sign-and-display-only-rebalancing-hints.html),
   amendment of 2026-12-05).
5. **§2's allocated portion is the part beside the cash target.** Where
   the sum `S` is above 0 and below 100 % and the categories carry
   `S − c` of it (`c` the cash target, 0 where none is stored or cash is
   distributed), a category's or a position's target `t` is compared as
   `t × (1 − c) / (S − c)`: the targeted categories fill what the cash
   target leaves. Without a cash target this is §2's `t / S`, unchanged.
   At a sum of 100 % it is `t`, unchanged. Above 100 % nothing is scaled
   (§3, unchanged).
6. **Each drift names the target it was measured against** (§4). A row
   and a position entry with a target carry `drift_target_weight`, the
   scaled target as a Decimal string, beside `target_weight`. An agent
   does not divide to check a drift. `drift_basis` keeps its two values.

**Worked examples** (weights of the whole portfolio; every figure exact):

| Plan | Held | Before | From now on |
|---|---|---|---|
| Core 60, Satellite blank over 25 and 15 | 60 / 25 / 15 | sum 60, remainder 40; drifts −40.0, −16.7, −10.0 pp | sum 100, remainder 0; Satellite's target 40 from its children; every drift 0 |
| Blank parent over Core 50 and Satellite 10; cash 40 | 50 / 10 / cash 40 | sum 40; Core −75.0, Satellite −15.0, cash −60.0 pp | sum 100; every drift 0 |
| Cash 5, no category target | one category 92, cash 8 | cash −92.0 pp; the category +92.0 pp | cash +3.0 pp; the category has no drift |
| Core 55, cash 5 (remainder 40) | Core 95, cash 5 | Core 95 − 55/0.6 = +3.3 pp; cash 5 − 5/0.6 = −3.3 pp | Core 95 − 55 × 0.95/0.55 = 0; cash 0 |
| A 30, B 30 (remainder 40), no cash | 50 / 50 | 0 and 0 | unchanged |

**What does not change:** the remainder is computed and never stored
(§1); a sum below 100 % is no error and a sum above it is (§3); a plan
that sums to 100 % is untouched by the scaling, by construction; the sign
convention of ADR-0023; what a plan stores. No migration.

**Consequences.**

- **Served figures move** for three shapes of plan: a blank parent over
  targeted children, a plan short of 100 % that carries a cash target,
  and a cash target alone. For every other plan each figure is the one
  served before. The sprint that builds this names the moved figures in
  its release notes and bumps every registered computation version whose
  stored answer depends on them.
- **One reading decided in ADR-0030's fix round moves:** a plan with no
  weight at the top level read 0 % there, with "targets deeper in the
  tree" beside it. It now reads its children's sum, and where that sum is
  below 100 % its drifts are measured within the allocated portion.
- **A parent whose own weight and whose children's sum disagree** keeps
  today's reading: its own weight counts, and `child_target_sum` shows
  the other figure beside it.
- Risk tier ([ADR-0036](0036-risk-tier-rides-the-batch.html)): the base
  of a figure the operator steers by. Its own commit group, a
  verification pass on the drift arithmetic with exact `Decimal`
  expectations, and a callout in the briefing.
