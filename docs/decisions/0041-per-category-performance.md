---
layout: docs
title: "ADR-0041: category result — the positions in a category, rolled up and decomposable"
description: "A category shows what the positions filed under it today cost, are worth and have made, and lists them. The percentage is money-weighted. A position without a derivable result is left out and named. A category's return over a period needs its own decision."
---

# ADR-0041: category result — the positions in a category, rolled up and decomposable

- **Status:** Accepted
- **Date:** 2026-08-15
- **Amended:** 2026-10-06 (the currency of a sum, in §4). The sections below
  state the rules as amended.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0041-per-category-performance.md)

## Context

A classification tree showed for each category its share, its target weight
and its drift (ADR-0020, ADR-0023). It did not show what the positions in the
category had gained or lost. The operator asked for that figure, and for a
way to see which position made how much of it.

Every position already has a cost, a value and a result (ADR-0033), so these
figures only had to be grouped. A category's return over a period would need
more. It would have to know which securities the category held on each day,
but the operator reorganizes the tree, and the tree knows only today's filing.

## Decision

### 1. A category carries a result, defined as a roll-up of its members

For each category of a tree, the result adds up the positions that are filed
under it today, in one portfolio, in a view or in all portfolios. It states
what they cost, what they are worth, and the difference as an amount and as a
percentage of the cost. The cost is the amount paid for them in the base
currency (ADR-0033).

The figure covers no period, and every place that shows it says so. *Why:* a
statement about today stays true however often the tree is reorganized, so
nobody has to decide which past membership counts.

Two ideas are withdrawn, not deferred: a choice between today's and past
membership, and a marker on figures that a reorganization changed. *Why:*
without a period there is no membership to choose, and the marker would be
false, because this figure never restates anything.

### 2. Money-weighted, never an average of percentages

The category's percentage is the sum of the results divided by the sum of the
costs. It is never the mean of the positions' percentages. *Why:* in a mean, a
tiny position with a large gain outweighs a category that is flat in money,
and the wrong figure looks plausible.

A parent category adds up the positions filed in it and below it in the same
way, so its result can be rebuilt from the level below it.

### 3. Expandable to the rows that produced it

A category opens to its positions, and each one shows its own contribution to
the category's figure. The figure is never offered without this list. *Why:*
nobody can check a sum whose parts are hidden.

The classification page does not meet this rule yet. It lists the positions
without their results, which only the API and the MCP tools give.

### 4. Rows that cannot be derived are excluded and named

A position is left out of the sums when it has no usable price, or when
ADR-0033 gives it no result in the base currency. It is listed with its
reason and never counted as zero, and the category says how many positions it
has and how many of them the figure covers. *Why:* a position counted as zero
would understate the category without anyone noticing.

A security is never added in part. If one of its holdings has to be left out,
the whole security is.

A sum adds one currency. A read of one portfolio is in that portfolio's base
currency. A read across portfolios is in EUR, and a position held in a
portfolio with another base currency has no cost in EUR there. It is left out
and named once, with its cost in the currency in which it was paid. That cost
is never converted into EUR. *Why:* a converted cost is one that nobody paid.

### 5. Realized results and income: same shape, own slice

The category result comes in two slices. The first, which is built, covers
only what is still held. The second is decided but not built yet. It adds the
realized results of sales and the income, under the category in which the
security is filed today, so the figure stays a statement about today. The
category then says which of the three parts its figure contains: the result of
what is still held, the realized results and the income. *Why:* a total must
not change its meaning from one screen to the next unnoticed.

### 6. A time-weighted per-category series is not part of this decision — and not rejected

**Refused:** booking a change of category in the ledger. The same holds for a
change of buckets or views. *Why:* the ledger accepts a closed set of booking
kinds (ADR-0011), and how the operator sorts securities is not a booking.

**Put off:** a separate, append-only record of which category held a security
between which dates, and a return per category over time that is built on it.
It would touch no booking. It needs its own decision, and §1's result stays
beside it unchanged.

**What reopens it:** the recorded changes cover a period that a reader would
ask about. Waiting loses nothing, because the audit journal records every
change of a security's category together with the category before it.

### 7. Payload and coverage

The API and the MCP tools give the result together with its computation basis,
the number of positions covered and in total, and the positions left out with
their reasons. Amounts and percentages are decimal strings. The result is
computed at each read and not stored, unless a measurement shows the need
(ADR-0039). *Why:* it only groups figures that the read already loads.

## Consequences

- The figure cannot say how a category did last year. What each position
  contributed over a period is a different figure, decided in ADR-0051.
- A position that moves to another category takes its whole result with it.
  That surprises a reader who takes the figure for a return over a period, so
  the stated basis is not optional.
- A mistake in §2 or §4 gives a plausible wrong figure, so a change there is
  risk-tier work (ADR-0036) and needs tests with exact decimal figures.
