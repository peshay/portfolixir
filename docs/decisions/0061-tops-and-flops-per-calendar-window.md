---
layout: docs
title: "ADR-0061: Tops and flops — per calendar window, by price return and by money contribution, side by side"
description: "What moved most today, this week, month, quarter or year. Two rankings over the same window: held securities by price return in EUR, and positions by the money they made or lost. Computed at every read, without a verdict."
---

# ADR-0061: Tops and flops — per calendar window, by price return and by money contribution, side by side

- **Status:** Accepted on 2026-11-15, amended on 2026-11-19 and 2026-11-21.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0061-tops-and-flops-per-calendar-window.md)

## Context

The operator wants to see at a glance what moved most in the holdings today,
this week or this month. The open question was which figure ranks. The price
return says what the security did, the same for a small and a large position.
The money contribution says what the position did for the operator, and there a
large position outweighs a small one. A ranking by one hides what the other
shows: a small position that doubled leads the first and barely counts in the
second.

## Decision

### 1. Both rankings, side by side, price return first

Every answer carries two rankings over the same window, first by price return
and then by money contribution. *Why:* only both together answer what moved and
what it meant for the operator.

### 2. The scope and the universe

A read covers one view, or everything when no view is named.

- **By price return:** the securities of which the scope holds a positive
  quantity on the window's last day. One that is flagged as a benchmark counts
  like any other. One sold inside the window is left out. *Why:* what it did
  after the sale is the question of sale hindsight (ADR-0057).
- **By contribution:** every position that ADR-0051 lists for the window. One
  sold inside the window is included and marked as sold.

### 3. The windows

Every window ends today, on day `T`, and starts from the close of a day `S`.
For the week, the month, the calendar quarter and the year to date, `S` is the
last day before that period began, and a week begins on Monday. For one year,
`S` is the same date a year ago, and 28 February when today is 29 February. In
these windows:

- **The price return** runs from the close that stands for `S` to the one that
  stands for `T`. That is the last positive close on or before the day, at most
  7 days old. Both are adjusted for splits, and each is converted to EUR at the
  exchange rate of its own date.
- **The contribution** is ADR-0051's figure from `S + 1` to `T`. *Why:* it
  starts from the value at the close of `S`, so both rankings start from the
  same day.

The window of one day has no common `S`:

- **The price return** compares each security's latest close, `E`, with the one
  before it, `P`. `E` lies at most 7 days before `T`, and `P` at most 7 days
  before `E`. *Why:* a share and a coin do not close on the same days, and a
  share that is quoted again after months would show those months as one day's
  move.
- **The contribution** is that of one day, `D`, for the whole scope. `D` is the
  latest day with a stored positive close of any security the scope holds, at
  most 7 days before `T`. *Why the limit:* where only an old close is stored,
  the price ranking has no figure, and this one would show an old move. Without
  such a day, the ranking is empty and says so. On a Monday before the shares
  close, `D` can be the Sunday, when only a coin moved.

The answer names the dates of each entry's two closes, and `D`.

### 4. The rankings

- **Highest and lowest** are cut from one sorted list, so no name stands in
  both. The highest get half of the entries, rounded up, and the lowest the
  rest, each up to a limit.
- **Equal figures** follow the order of ties in ADR-0058 §5, so an id never
  decides a rank. Securities that are also equal in everything this order
  compares stay together in one half, or in none where the limit has no room
  for all of them. *Why:* a cut between them would put one name in both halves.
- **A missing figure** is never ranked as zero. A security without a price
  return, and a position that had a value on no day of the window, are only
  counted, each under its reason.
- **A contribution of exactly zero** is counted and stands in neither half.
  *Why:* a fund without quotes is valued at its trade price every day, and such
  funds would fill the lowest half. A price return of exactly zero is ranked.
- **Single days without a value** count as zero in a contribution (ADR-0051
  §10). The position stays ranked and is marked with their number, even where
  they put a gain among the highest.

### 5. The computation basis, in every payload

Each ranking states its own basis, because the two follow different rules. The
basis also says that nothing is compared with a benchmark.

### 6. The adversarial pass: order, ties and windows

1. The order in which rows are read never changes a rank (§4).
2. No name is both among the highest and among the lowest (§4).
3. The day and the week may disagree around a weekend, because they are
   different windows (§3).
4. A split inside the window does not look like a fall (§3).
5. An exchange rate may move a ranking, because the operator's money is in EUR.
6. A purchase inside the window changes the contribution, but not the price
   return, which belongs to the security.
7. The two rankings may show opposite signs for one name. The price side
   converts a close at the rate of the close's own date, and the money side
   values each day at that day's rate. For a position held through the whole
   window without a booking, this happens only when a close is older than the
   day it stands for and a newer rate is stored.
8. A close that arrives late changes the next answer (§8).

### 7. Not advice, not a verdict

These are levels (a) and (b) of the scope ladder in `AGENTS.md`: a figure
derived for each security, and a money result broken down by position. No rule
is replayed and no decision is scored. The answer speaks of highest and lowest,
never of best, worst or any other rating, and it does not say what to buy or
sell. The name "Tops and flops" describes order, not merit.

### 8. Derived at every read, never stored

No ranking is stored. Every read computes it from the stored closes, exchange
rates and bookings.

### 9. Surfaces

The API, the MCP companion and the widget on the dashboards give the same
answer. A read refuses an unknown window or field and names it, so that a typo
never gets the answer for another window. Which view and which period the
widget reads is decided in ADR-0062 §2 and §5.

### 10. What was put off, and what reopens it (ADR-0043)

- **Moves within the day:** live prices (idea I31) reopen it.
- **A single portfolio as the scope:** a screen that needs it reopens it.
- **A benchmark's return beside each entry:** the operator asking for it
  reopens it.
- **A ranking by category:** the grouping put off in ADR-0051 §8 reopens it.

## Consequences

- A security's return here equals the one in sale hindsight and in the crash
  lists over the same dates to the last digit, because one function computes
  all of them.
- The contribution equals the table on Wealth for the same window.

## Amendment of 2026-11-19 — the money side's `D` is no older than `E` may be

1. `D` lies at most 7 days before `T` (§3).
2. The MCP tool takes the view's id as `id`, like every tool for views.
3. A contribution of exactly zero is counted and not ranked (§4).

## Amendment of 2026-11-21 — the day's `P` is no older than 7 days, and twins stand in one half

1. `P` lies at most 7 days before `E` (§3).
2. Securities equal in everything stay together (§4).
3. A gain made of days without a value stays ranked and marked (§4).
