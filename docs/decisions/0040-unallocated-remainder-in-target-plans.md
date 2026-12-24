---
layout: docs
title: "ADR-0040: a target plan states its unallocated remainder"
description: "A target plan may add up to less than 100 % on purpose. The missing share is computed and shown as its unallocated remainder, and drift is measured against the allocated share. Only a sum above 100 % or a conflicting category weight is wrong."
---

# ADR-0040: a target plan states its unallocated remainder

- **Status:** Accepted (owner decision, A2 in the feedback triage of
  2026-08-15)
- **Date:** 2026-08-15
- **Amended:** 2026-12-05. The sections below state the rules as amended.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0040-unallocated-remainder-in-target-plans.md)

## Context

The plan editor marked every plan whose weights did not add up to 100 % as an
error. A plan can be short on purpose, when one category is deliberately not
filled. The operator could then only live with the warning or enter a weight
that was not meant.

The figures were wrong too. Each category was compared with a plan that did
not add up, so the missing share appeared as overweight in the categories that
had a target. An agent that read the plan had to guess what the gap meant. No
earlier record had decided what a short sum means.

## Decision

### 1. The remainder is part of the plan, stated on purpose

The unallocated remainder is 100 % minus the plan's sum, and 0 where the sum is
higher. It is the share that the plan deliberately does not steer, shown as a
named part of the plan. It is computed from the weights and never stored with
them. *Why:* a stored remainder could disagree with the weights it comes from.
Only a cached result may hold it, under the rules of ADR-0039.

**The plan's sum** is the targets of the top-level categories plus the cash
target. One function computes it for the plan editor, the other screens, the
operator's policy rules, the API and the MCP tools. *Why:* the editor once
counted differently from the rest, so a plan could be complete in the editor
and short everywhere else.

**A category's target** comes from the first of these sources that exists:

1. the sum of the targets of its positions (ADR-0030 §2);
2. its own stored weight, and a stored 0 counts as a weight;
3. the sum of its children's targets.

A category with none of the three has no target. *Why:* a parent left blank
over children with targets once counted as nothing, so a portfolio held
exactly on plan was reported as off target. Where a parent's own weight and its
children's sum differ, its own weight counts and the other figure is shown
beside it.

### 2. Drift is computed against the allocated portion

Drift stays the actual weight minus the target (ADR-0023). In a plan with a sum
below 100 %, the targets of the categories and positions are first scaled up,
so that the top-level targets together make up all that the cash target leaves.
The actual weights are never scaled. *Why:* otherwise the missing share would
be reported as deviations that nobody can act on.

With `S` as the plan's sum and `c` as the cash target, a target `t` is compared
as `t × (1 − c) / (S − c)`. Without a cash target this is `t / S`. Nothing is
scaled at a sum of 100 % or above, or where the categories carry no weight.

There is one exception. A held security that is no longer assigned to a
category is compared with its target as stored, although that target still
counts in the category it was set under. *Why:* the security stands outside
every category, and so outside the allocated portion.

**The cash target is a share of the whole portfolio and is never scaled.** The
drift of cash is its actual weight minus its target in every plan. *Why:* it
was once divided by a sum that it helped to make, so cash held on plan was
reported far below its target. A view may steer by its cash target alone. Its
categories then have no target, and so no drift (ADR-0023).

**The currency classification differs,** because its categories already contain
the cash. The cash target is not added to the plan's sum there, and a target in
a short plan is compared as `t / S`.

### 3. The warning is reserved for the two states that really are wrong

- **A sum above 100 %.** No portfolio can satisfy such a plan. It is not scaled
  either, because scaling would make it look as if one could.
- **A category whose own weight differs from the sum of its positions.** Both
  are kept and the conflict is shown, as ADR-0030 §2 decides.

A sum below 100 % is a choice and not an error. Its remainder is shown as a
quiet row without a warning color.

### 4. It is in the payload, both directions

The API and the MCP tools give the remainder next to the weights. They say
whether targets were scaled, and beside each drift they give the target it was
measured against. *Why:* an agent must not have to subtract to learn that a
plan is short on purpose, or read a drift without knowing its base. The
screens name that base too.

## Consequences

- The remainder says how much is not steered, but not why. A field for the
  reason was rejected, because nobody would maintain it.
- Nothing about a stored plan changed. The rules decide only how it is read.

## Amendment (2026-12-05): a blank parent counts with its children, and the cash target is a share of the whole

1. A category's target has three sources in a fixed order, and each row names
   the one it used (§1).
2. The plan's sum is the top-level targets plus the cash target (§1).
3. In the API, `top_level_target_sum` is this sum. `deep_target_sum` is the
   sum without the cash target and stays only for readers of the old shape.
4. The cash target is never scaled (§2).
5. The allocated portion is the part beside the cash target (§2).
6. Each drift names the target it was measured against (§4).

Served figures moved for three kinds of plan: one with a blank parent over
children with targets, one below 100 % with a cash target, and one with only a
cash target. For every other plan they stayed the same.
