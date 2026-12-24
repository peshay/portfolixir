---
layout: docs
title: "ADR-0030: position-level SOLL targets — positions as the source of truth, categories as a derived roll-up"
description: "A target weight can be set for a single security as well as for a category. Where a category has position targets, their sum is its target. A category weight that disagrees with that sum stays stored, and the conflict is shown."
---

# ADR-0030: position-level SOLL targets — positions as the source of truth, categories as a derived roll-up

- **Status:** Accepted. [ADR-0036](0036-risk-tier-rides-the-batch.html)
  withdrew the separate small pull requests that this record had asked for.
  The owner's review of the behavior stays.
- **Date:** 2026-07-20
- **Amended:** 2026-12-05. The sections below state the rules as amended.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0030-position-level-soll-targets.md)

## Context

A target weight (SOLL) says which share of the portfolio something should
have. It could be set only for a category of a classification (ADR-0008,
ADR-0020). The operator, however, steers by single positions: the question is
which one to trim or top up. Plans that set targets for categories alone had
to go on working as before.

## Decision

### 1. Data model: a target row names a category, or a position in it

A target row of a plan always names a category and can also name a security.
Without a security it is the category's own weight. With one it is a position
row, the target of that single position.

- The security has to be assigned to the named category or to a category below
  it. Any other security is refused.
- A plan has at most one own weight for each category and one position row for
  each security. Filing a security under a second category is refused. A write
  that names the same row twice is refused too, instead of letting the last
  entry win.
- **The positions are the source of truth.** A category that has position rows
  has their sum as its target. Without any, its own weight counts, and without
  that the sum of its children (ADR-0040). *Why:* the operator decides on
  positions, and the category's figure follows without being kept by hand.

Every write of a position row is recorded in the audit journal (ADR-0017), and
so is its removal when the security is deleted.

### 2. Conflict rule: both weights stay stored, and the positions win

A category's own weight and the sum of its position rows can both be stored
and disagree. Nothing blocks the write that causes this, and neither figure is
dropped or overwritten because of it. The sum of the positions is the
category's target, and the category is marked as in conflict. *Why:* nothing
that was entered is lost, and the operator sees the mismatch and decides.

The same holds for a **stale** position row, whose security was moved to
another category or is no longer assigned. The row stays and goes on counting
in the category it was filed under. The row and that category are marked as
stale. *Why:* a new assignment must not change a plan's figures silently.
Filing the row again is up to the operator. Duplicating a plan version copies
stale rows as they are, without checking them again, and the copy marks them
as stale too.

### 3. Two ways to write a plan: a single entry, and the editor's save

**An entry over the API or an MCP tool** stores exactly the rows it names. It
clears nothing and changes no other row.

**A save in the plan editor** compares a whole form with the stored rows. Its
rules are in the context (`Portfolixir.Portfolios.Targets`) and not in the
editor's page. *Why:* while only the page knew them, the page and the API
wrote one plan by different rules, and a save without any change rewrote what
the API had stored. The rules are:

- **A category with position rows takes no weight from the form.** When the
  save changes one of its position rows, the category's own row is written
  equal to their sum, so the category's target is that sum. Otherwise its own
  row stays as it is, also where it disagrees with the sum.
- **A category whose last position row is cleared** loses its own row too,
  unless the same save carries a weight for it.
- **A blank category field clears the stored row.** A field that the form did
  not carry leaves its row alone. A blank field without a stored row writes
  nothing, so a blank parent stays blank.
- **A stale position row that the save did not change** stays as it is.
- **A save that changes nothing** writes nothing and journals nothing.

**A copy from another view replaces the plan.** It stores the rows of the
source and clears the rows that the source does not have, in one transaction.
Before the save the page says how many rows go. *Why:* a copy that only added
rows left a mixture of two plans.

### 4. The allocation shows a position that is held or has a target

A position is shown when it is held in the view, or when it has a target above
0 in the view's active plan. It is hidden only when neither is so. A position
with a target that is not held shows a weight of 0 and its full distance below
the target. *Why:* such a row says what needs buying, which is the point of a
target on a single position.

- A position with a target has its own drift, and its own hint of how much to
  buy or sell. The hint is only shown and never becomes an order (ADR-0023).
- For a position that is not held, the hint uses the latest stored quote and
  names its date. Without a quote there is no hint.
- A position counts as held when it has a quantity, even without a price. One
  without a price is never shown as not held and gets no hint, because the
  price would be invented.
- A held security shows its target on its own row, wherever the target was
  filed, and also when the security is assigned to no category.

The allocation's categories show the target of §1 and the marks of §2, so the
allocation and the plan steer by the same figure. Code and guides cite this
section as slice 2a.

### Put off

The first real complaint reopens either of these:

- distributing a category's weight over its positions;
- requiring every level to add up to 100%.

## Consequences

- Both kinds of rows are in one table. Code that reads the categories' own
  weights has to leave the position rows out.
- An entry does not make a category's own weight follow its positions. An
  agent that wants no conflict there deletes the category's own row.

## Amendment (2026-12-05): what a plan save writes is the context's rule

1. The context has every rule of a save, and an entry applies none (§3).
2. The rules are the five in §3, in that order. The first one is corrected
   here to what the code does. The text as signed said that a save writes no
   weight for such a category.
3. A copy over an existing plan replaces it (§3).
4. Two explicit writes that disagree are both kept (§2). Apart from a copy, a
   save changes only rows whose field its form carried, and the own row of a
   category whose positions it changed.

The plan's sum without the cash target (`deep_target_sum`) is no longer a
figure of its own, because ADR-0040 now defines the sum of a plan.
