---
layout: docs
title: "ADR-0018: Buckets — tag-based wealth scoping with view filters"
description: "A bucket is a label on holdings, and a holding can carry several. A view is a saved filter over buckets that limits a figure to the holdings it selects. Every total counts each holding once and is never a sum of buckets."
---

# ADR-0018: Buckets — tag-based wealth scoping with view filters

- **Status:** Accepted; supersedes
  [ADR-0013](0013-exclude-securities-from-allocation-targets.html)
- **Date:** 2026-06-18
- **Amended:** in Sprint 16. The sections below state the rules as amended.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0018-buckets-tag-based-wealth-scoping.md)

## Context

Everything the operator holds must count once in total wealth, but some
analyses need only a part of it. A very volatile asset should stay in the
total without distorting the investment strategy. A second person's holdings
in the operator's depot should be viewable on their own.

Three mechanisms each covered a part of this. Portfolios split the wealth and
gave no total across all of them. The flag of ADR-0013 kept a security out of
the allocation only, and could not differ by purpose. Classifications
(ADR-0006) sort securities but leave nothing out. One general tool was wanted,
not a special concept for owners.

## Decision

### Buckets

A **bucket** is a label that the operator names, such as `Core` or `Family`. A
holding can carry none, one or several. *Why:* the same holding can be both
crypto and speculative, and exclusive groups would force a choice. ADR-0024
later added one exclusive kind of bucket beside these.

A depot has a default set of buckets. A **position**, which is one security in
one depot, inherits that set until it gets a set of its own. Its own set
replaces the default and does not add to it. It may also be empty on purpose,
which must stay distinct from inheriting. *Why:* otherwise a position could
not be kept out of its depot's buckets.

### Deleting a bucket

A bucket can always be deleted, even when a policy rule, one of the operator's
stored limits (ADR-0049), reads it through a view. The delete takes it out of
every view and every assignment, and each of these changes gets its own
journal entry. A position whose own set loses its last bucket keeps an empty
set and does not go back to inheriting. *Why:* it would otherwise enter views
that it was not in before.

### Views

A **view** is a named, saved filter over buckets. Valuation, allocation,
performance and risk can be computed for a view. The answer is then the figure
of that view's holdings, and never the figure of the whole portfolio under the
view's name. Without a view everything is in scope, which is total wealth. A
request for a deleted view is answered with "not found", not with the figures
for everything.

### Totals

Every total, of all wealth or of a view, counts each holding once, even when
the holding carries several of the view's buckets. A total is never the sum of
buckets. *Why:* buckets overlap, so their sum can be higher than what is held.

A breakdown by bucket names a holding under each of its buckets. Wherever one
is shown, it must be marked as overlapping, and its parts are never added up.
No screen, endpoint or tool shows such a breakdown yet.

### What buckets do not do

A bucket never removes anything. Taking out holdings that are not the
operator's wealth at all means deleting them with their transactions, and that
stays a separate operation. This record does not open rebalancing either;
ADR-0023 says how much of it is allowed.

## Resolved parameters

These five choices are part of the decision. Code and other records cite them
by number, such as §5.

1. **What a view selects.** A view includes either everything or the holdings
   that carry at least one of the buckets it names. It can also name buckets
   to exclude, and exclusion wins over inclusion.
2. **Views are global.** A view reaches across all portfolios. *Why:* only
   then can one total cover the whole household. Limiting a figure to one
   portfolio is a separate filter.
3. **Cash accounts have buckets too.** A cash account carries its own set and
   inherits from no depot. *Why:* a person's cash can then be in the same view
   as that person's holdings.
4. **The flag of ADR-0013 was removed, and nothing converted it.** A bucket on
   the holding and a view that excludes this bucket now do its job. Setting
   them up was left to the operator, by hand.
5. **What is journaled.** Creating, changing and deleting a bucket is
   journaled (ADR-0017), and so is every change of the buckets that a depot,
   a cash account or a position carries. *Why:* these writes change which
   figures a holding counts in.

   Changing or deleting a view is journaled with the view's whole definition.
   *Why:* a policy rule can read the view, so a changed definition can change
   what the rule reports, and the cause must be traceable. Creating a view is
   not journaled, because no rule can read it yet, and its first change
   records how it was created. Saving again what is already stored leaves no
   entry.

   The tables of views and bucket assignments do not have the database guard
   of ADR-0017, which refuses a write without a named actor. *Why:* they say
   what a view covers and are not financial records. That their changes are
   journaled rests only on the code that writes them, `Portfolixir.Buckets`.
   The table of the buckets themselves has the guard.

## Consequences

- Portfolios stayed as a second, strict way to separate holdings, until
  ADR-0024 took them off the screens as a grouping.

## Amendment: view definitions and bucket deletes are journaled (Sprint 16, T-10, F45)

- Changing or deleting a view is journaled (§5). Before the amendment no write
  to a view was journaled, and some older code comments that cite §5 still say
  so.
- Deleting a bucket journals every change it makes, and a position whose own
  set is emptied by it does not inherit ("Deleting a bucket").
