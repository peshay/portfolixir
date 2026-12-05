---
layout: docs
title: "ADR-0023: Drift sign convention and display-only rebalancing hints"
description: Flip allocation drift to positive-means-overweight, add a per-security drill-down, and allow display-only rebalancing hints as a reviewed scope clarification.
---

# ADR-0023: Drift sign convention and display-only rebalancing hints

- **Status:** Accepted; **amended on 2026-12-05** (the Sprint 37 planning
  PR: a category without a target has no drift and no hint)
- **Date:** 2026-07-03

## Context

`Portfolixir.Portfolios.Allocation` computes category drift as
`target_weight − actual_weight`: a category holding **more** than its target
shows a **negative** drift. The owner reads drift the other way around —
positive means overweight ("too much in it"), matching the common
overweight/underweight convention and their pre-Portfolixir bookkeeping.

The allocation breakdown also stops at category level. For rebalancing, the
owner needs to open a category and see the member securities, each with its
contribution to the drift, and ideally what a corrective trade would look like
at the latest stored quote.

That last part collides with a standing rule: AGENTS.md forbids implementing
"rebalance" functionality unless a reviewed story changes scope. As with
broker-PDF intake (ADR-0021), the owner reviewed this and decided to draw the
boundary explicitly rather than leave it implicit.

## Decision

1. **Flip the drift sign convention** to `actual_weight − target_weight`
   everywhere: positive = overweight, negative = underweight. This applies
   uniformly to `drift_weight` and `drift_value` in the Allocation module, the
   UI, the JSON API, the MCP tool schemas, and the documentation. It is a
   **breaking API change**, shipped once, documented in the API docs and
   changelog — not a UI-only presentation flip, so no surface ever disagrees
   with another.
2. **Add a category drill-down:** expanding a category lists its member
   securities with actual weight/value and each security's share of the
   category drift.
3. **Allow display-only rebalancing hints** as a reviewed scope
   clarification: alongside the drift, the UI/API may show the quantity to
   buy or sell **at the latest stored quote** that would close the gap
   (rounded per ADR-0016). Constraints, mirroring ADR-0021's pattern:
   - Hints are **derived display data** — never persisted as orders, plans,
     or pending actions.
   - **No order generation, no execution, no broker/bank connectivity.** The
     "no automatic trading" security boundary is untouched.
   - Hints carry no fee/tax modelling; they are stated as indicative
     quantities, not advice. Fee/tax-aware suggestions are out of scope.

## Consequences

- One PR for the sign flip (module + UI + API + MCP + docs share files;
  stacked PRs would mis-merge). API/MCP consumers must adapt — acceptable for
  a self-hosted app with few consumers; the changelog entry states the flip.
- Drill-down and hints follow as separate stories with exact-`Decimal` test
  expectations and API/MCP coverage.
- AGENTS.md's "no rebalance" rule is **narrowed, not removed**: computation
  and display of indicative corrective quantities are in scope; anything that
  creates, stores, or transmits an order remains forbidden.

## Amendment: a category without a target has no drift and no hint (2026-12-05, the Sprint 37 planning PR)

**Why.** The decision above defines drift as `actual_weight −
target_weight` and does not say what a row without a target is. The
engine answered with a target of 0: a held category the plan does not
name carried its whole weight as drift, and each of its positions an
indicative quantity that sells all of it. The threshold predicate's own
documentation says such a row has `drift_weight: nil`. Wealth, the
Overview and the policy read each hid the figure by a rule of its own,
and the API and the MCP tools served it. Two of those rules asked
`target_weight == 0` and so also hid a category whose target the
operator typed as 0 % (the architecture review of 2026-11-24, R-012 and
R-013).

**What changes.**

1. **No target, no drift.** A category row without an effective target
   ([ADR-0040](0040-unallocated-remainder-in-target-plans.html),
   amendment of 2026-12-05, point 1) carries `drift_weight` and
   `drift_value` as null, and its positions carry no category-share
   hint. A position with a target of its own keeps its own drift and
   hint ([ADR-0030](0030-position-level-soll-targets.html) §4).
2. **An explicit 0 % is a target.** The row has `has_target: true`, its
   drift is its actual weight, and every surface shows and counts it.
3. **The cash row follows the same rule.** It carries `has_target`: true
   where a cash target is stored, a stored 0 included. Without one its
   drift is null.
4. **The engine decides once.** `has_target` is served on every category
   row and on the cash row, over the API and in the MCP schemas. The
   screens, the Overview's card, the drift widget and the policy read
   ask the row, through `Allocation.drift_at_least?/2` where a threshold
   is involved, and keep no rule of their own.

**What does not change:** the sign convention; that a hint is display
data, never an order, and never advice; the price a hint is stated at.

**Consequences.**

- `drift_weight` and `drift_value` become nullable for a row without a
  target, where they were a number before. The sprint that builds this
  writes the contract entry and the release note, and an agent that
  summed drifts over all rows reads null where it read the row's weight.
- A screen prints a dash where the row has no drift, and nothing where
  it has no hint.
