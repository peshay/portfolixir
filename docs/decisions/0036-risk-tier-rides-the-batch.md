---
layout: docs
title: "ADR-0036: risk-tier work rides the batch — the dedicated-small-PR exception is withdrawn"
description: "Money math, security changes, dependency updates, import idempotency and projections ship in the sprint's pull request like all other work. The risk-tier label asks for a deeper review instead of a separate small PR. Tests and gates replace the human read, so they block."
---

# ADR-0036: risk-tier work rides the batch — the dedicated-small-PR exception is withdrawn

- **Status:** Accepted (owner decision 2026-08-04)
- **Date:** 2026-08-04
- **Amends:** [ADR-0026](0026-epic-batch-workflow.html), only its clause on
  risk-tier exceptions
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0036-risk-tier-rides-the-batch.md)

## Context

[ADR-0026](0026-epic-batch-workflow.html) had moved feature work into one
large pull request (PR), then called a batch and today a sprint PR. The owner
accepts it by its behavior, not by its lines of code. One exception remained:
risk-tier work, where an error can stay silent, was to ship in small PRs of
its own, each read by a human.

The project has one reviewer, whose attention was already the bottleneck, so
those small PRs became a queue that nobody read. The real choice was between a
small PR that is not read and a large one that points at its risky part.

## Decision

### The exception is withdrawn

Risk-tier work ships in the sprint PR, on the same branch as everything else.
*Why:* a queue of its own did not add any review. The same delivery rule in
ADR-0028, ADR-0029, ADR-0030, ADR-0033 and ADR-0035 is withdrawn too, and the
rest of those records stands.

Risk tier is:

- ledger and money math, and the invariants of that domain;
- changes that matter for security;
- dependency updates;
- anything that touches import idempotency (a repeated import books nothing
  twice) or the projection (how holdings and cash are derived from the
  bookings).

### What the label asks for

"Risk tier" is now a label that asks for attention, not a way to deliver. Work
that carries it gets:

1. **Its own commit or group of commits**, never mixed into an unrelated one.
   *Why:* it can then be read, reverted or cherry-picked alone.
2. **A verification pass of its own** in the closing act, the review by agents
   that ends a sprint. The pass checks the invariant at stake, for example
   that money figures still add up or that a repeated import books nothing
   twice. A finding is verified against the code, the tests and the governing
   ADR before it is reported.
3. **A callout in the briefing**, the comment on the PR that tells the owner
   where to look. It names what changed, which invariant protects it and which
   test holds that invariant.
4. **The same decision gate as before.** Work that changes what a figure or a
   rule means needs its ADR signed before the sprint starts (ADR-0026,
   step 1).

### What stands in for the human read

These controls replace the human read, so each of them blocks. ADR-0026 had
only relied on them.

- **The test comes first.** It fails for the expected reason before the code is
  written, and it expects exact `Decimal` values where money is involved.
- **Every gate is green.** `AGENTS.md` lists the gates, and CI runs them on
  every PR, the tests and the build of the MCP companion included. *Why:* a
  claim that a check passed on the author's machine cannot be verified.
- **No gate is weakened to get a PR through.** A change that does so is
  rejected. This covers the coverage floor of 90 percent, for the project and
  for the changed lines. No file switches off a finding of Credo, Sobelow or
  Dialyzer unless a reviewed line says so.
- **The dependency audits block**, the npm ones from severity high on, and a
  red one hides no other gate. An advisory is cleared by an upgrade, not by an
  ignore.
- **Confirmed findings are fixed on the branch before the owner sees the PR.**
  Step 3 of ADR-0026 says which ones are recorded for later instead.

## Consequences

- **Accepted risk:** a silent error in money math or in idempotency does not
  show when the owner walks through the app, and no human reads those lines.
  The project accepts this so that review happens at all.
- **What reopens this record:** a defect of that kind that reaches `main`. The
  retrospective then asks whether the controls or the briefing failed.
- A new major version of a package that comes in only through another one is
  named in the briefing, even when nothing but the lockfile changes.
- The follow-up that this record owed is done: `mix hex.audit` now reports
  open advisories in the Elixir packages, and it blocks.
