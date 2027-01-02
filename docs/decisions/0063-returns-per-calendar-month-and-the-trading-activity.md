---
layout: docs
title: "ADR-0063: Returns per calendar month, and what was bought and sold in it"
description: "Two derived figures for the dashboards, the API and the agent. The return of each calendar month comes from the same daily walk as the performance, and a year is the product of its months. The trading activity sums the buys and the sells of a month at their booking value, without a verdict."
---

# ADR-0063: Returns per calendar month, and what was bought and sold in it

- **Status:** Accepted on 2027-01-01 (the Sprint 45 plan, on the owner's order in
  the session).
- **Builds on:** 0004, 0062. Idea I60.

## Context

The operator knows two pictures from Portfolio Performance: a grid that colors
each month by its return, and bars that show when they bought and sold. Both are
figures the app does not answer yet, and ADR-0062 §10 asks for a record before a
widget may draw a new figure.

## Decision

### 1. The return of a calendar month

- A month's return is the time-weighted return of the daily walk from the close
  before the month's first day to the close of its last day. It is the walk
  „Wertentwicklung“ draws, so the two cannot disagree.
- **A year's return is the product of its months**, never their sum, and equals
  the walk's return for the same span.
- **A month without holdings is a gap**, never 0. A month that the walk covers
  only in part, the first one and the running one, is marked as partial with its
  days.
- The same grid can show the month's **result in money**: the value at its end,
  less the value at its start and the net of what was paid in and out. A year's
  result is the sum of its months.
- A cell's shade follows its figure in fixed steps, and the figure always stands
  in the cell *(where twelve fit side by side, since the amendment below)*.
  *Why:* a shade alone cannot be read by everyone, and a scale fitted to the data
  would color a calm year like a wild one.

### 2. The trading activity

- **Buys and sells are summed per calendar month at their booking value**,
  quantity times price, converted to EUR at the rate of the booking's day. Fees
  and taxes are stated beside them and are in neither. One portfolio's own read
  converts to that portfolio's base currency, as its performance does.
- **Deliveries in and out are counted apart** and are no trade. Splits and
  transfers between the operator's own depots do not appear.
- A booking without a rate for its day is left out of the sums and counted.
- The number of bookings per month is the second figure of the same read.

### 3. The interface

- Both follow the view they are asked for. The months are an addition to the
  reads of the performance (`calendar=true`), not a route of their own. *Why:*
  they are the same walk, and another tool costs every agent room. The trading
  activity is a read of its own, in the API and in the companion.
- Both state their computation basis: the series, the span, the time zone of a
  day, the rates, the partial months and the gaps.

### What stays out

- **No average per month of the year** („im Mai fällt die Börse“) and no count of
  good months. *Why:* a handful of years support no such sentence, and it reads
  as advice.
- **No word on whether much or little was traded.** The bars are a sum of
  bookings.

## Consequences

- Two widgets, „Rendite je Monat“ and „Handelsaktivität“, join the catalog, and
  the themes that waited for them can be built.
- The first month of a portfolio is partial by nature and will look smaller or
  larger than a whole one. The mark says so.

## Amendment: a year is one row at every width (2027-01-01)

Sprint 46 W7, on the board `ux-design-2027-01-01-sprint46/01` ⑦, which the owner
adopted with the sprint's plan.

1. **A year is one row of twelve months at every width.** Until now it broke into
   two rows of six where twelve figures had no room. *Why:* two rows a year made
   the widget about 1,000 px high on a phone, and no year could be held against
   the next.
2. **Under a tile width of 600 px a month shows its shade alone**, under its
   letter. Twelve figures of 12 px do not fit beside each other in 348 px, and
   smaller type cannot be read. The reason of §1 stands, so no figure is lost:
   one month is always read in words under the table, the newest whole one until
   another is pressed or reached with the arrows; a screen reader meets every
   month's figure in its cell; and the year's figure stands in its column.
3. **The months in part are named in a line under the table**, not by a mark in
   their cells. *Why:* a cell without a figure has no place for a mark, and the
   line says which months they are.
