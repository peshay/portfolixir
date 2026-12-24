---
layout: docs
title: "ADR-0039: Durable derived values — one memoization mechanism with a lifetime per analytic, everything eligible, activation decided by measurement"
description: "A figure computed from the ledger may be kept in memory or in the database if it can be rebuilt, is versioned, shows its freshness and never feeds a write. Measurement decides which figures are kept durably, and writes trigger their refresh."
---

# ADR-0039: Durable derived values — one memoization mechanism with a lifetime per analytic

- **Status:** Accepted. Closes decision gate B3.2 and supersedes
  [ADR-0032](0032-derived-series-memoization.html).
- **Date:** 2026-08-12
- **Amended:** 2026-08-14, 2026-08-15, 2026-08-18, 2026-10-29, 2026-11-21 and
  2026-12-03. The sections below state the rules as amended.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0039-durable-derived-values.md)

## Context

Every financial figure must be reproducible from the transaction ledger
(ADR-0004). This had been built as something stricter: no derived figure was
ever stored. The performance walk, which goes through the bookings day by day,
took seconds, and a second call cost as much as the first. ADR-0032 kept its
result in memory, but only until the next restart.

The gate asked for two things, and both are answered. Derived values should be
kept instead of computed on every visit (§§1 to 6). And the write that makes a
value outdated, or a schedule, should trigger the new computation, so that no
reader waits for it (the amendment of 2026-08-15).

## Decision

### 1. One mechanism, three lifetimes

A derived value is the result of a pure function over a named and versioned
part of the stored data, its basis. The only further question is how long the
result is kept:

- `:none`: it is computed on every read.
- `:request`: it is kept in memory and is gone after a restart. This is
  ADR-0032's cache, which is no longer a mechanism of its own.
- `:durable`: it is kept in a database row and survives a restart exactly.

*Why:* with one mechanism, the rules of §5 are proven once and not again for
every value.

One switch turns the whole layer off, its background work included. Then
nothing is stored, and every read computes its value.

### 2. Every registered value may be kept, and measurement decides which are

The code registers each derived value. A registered value may have any
lifetime, and one that is not registered is refused. Making another value
durable takes a measurement and a setting, never a new mechanism. *Why:*
keeping a value that is quick to compute gains nothing and adds an
invalidation that can be wrong. A fixed list of values that may be kept is
rejected, because §4 applies to every derived value alike and a list would
freeze today's guesses.

The shipped configuration keeps two values durably: the daily walk of one
portfolio and the daily walk across portfolios.

### 3. Removing a repeated computation comes first

A value that is computed more often than necessary is computed once, as
ADR-0035 decided, and not kept. *Why:* a call that is gone costs nothing,
while a kept value has to be invalidated correctly.

### 4. The four binding properties

Every kept value is:

1. **Rebuildable** from the ledger and the inputs recorded beside it, such as
   quotes and exchange rates. Dropping every kept value loses nothing.
2. **Versioned**, so that an outdated value is detected and not suspected.
3. **Never silent about freshness.** The screen and every API and MCP payload
   that the layer touches say when the value was computed and whether it is
   outdated (`as_of` and `stale`).
4. **Never a source for a write.** No booking, import decision or consistency
   finding reads a kept value instead of the ledger.

A figure that cannot have all four is not a derived value and is not kept
here.

Code also cites this record by the labels of its first build: C3 is the
measurement of §2, C4 is property 3, and C5 is the rebuild of §6.

### 5. The invariants

All of them are blocking, and code cites them by number.

- **I1:** A kept value equals the value computed from scratch, for any state
  of the ledger, in exact decimals and without a tolerance.
- **I2:** The same holds after a booking is corrected or deleted.
- **I3:** A booking dated before the last stored day invalidates everything
  stored from its date on.
- **I4:** No read calls a value fresh without checking its version, and no
  payload drops the freshness fields.
- **I5:** Every write raises the version of every basis that it can change,
  and no write path can skip this.
- **I6:** Dropping and rebuilding reproduces the historical figures exactly,
  each day at its own exchange rate.
- **I7:** No write path reads a kept value.

Three rules complete them:

- A changed formula gets a new computation version, and a value of an older
  one is never served as current. *Why:* the version of the data does not
  notice a change in the code.
- Storing a derived value is not a financial write, so the audit journal does
  not record it. The test that guards the journal names the derived tables, so
  that no table is left out silently.
- ADR-0032 §3 still says which portfolios a write reaches, and that a write
  whose reach is not certain reaches all of them. One rule is widened: an
  exchange rate reaches every portfolio with a cash account, an ever-held
  security or a booking in a currency other than its base currency. *Why:* the
  walk converts all three, and a walk that a new rate did not reach would be
  served as fresh.

### 6. One command rebuilds everything, and its runtime is measured

One operator command drops every kept value, computes again the ones that are
held ready (amendment of 2026-11-21), and reports its own runtime. The runtime
is measured on the operator's hardware and recorded here, and no budget is set
beforehand. *Why:* an emergency procedure must have a known runtime, and an
invented budget would be a guess.

## Amendment (2026-08-14): the first measured rebuild

On a small synthetic ledger the command took about four seconds. The first run
on the operator's own hardware will replace this figure.

## Amendment: refresh is triggered by the write, not by the next reader (2026-08-15)

1. A write schedules a refresh in the background, through the same path as a
   request, so that no second computation can disagree with it. Until it is
   done, a page may show the previous value, always marked as outdated.
2. Writes are bundled. A burst of them leads to one refresh of each affected
   basis, a write during a refresh leads to one more, and a stream of writes
   without a pause cannot delay the refresh without limit. *Why:* an import
   would otherwise start a full computation for every row.
3. No figure depends on the refresh for its correctness. A read still computes
   an outdated value anew, so a refresh that fails or is off costs only time.
4. The figures that the operator waits for are measured, and the result is
   recorded in this record, also for a figure that is quick enough to need no
   lifetime.

## Amendment (2026-08-18): which values are durable

Only the two daily walks are, because both took seconds. Every other measured
figure, such as the valuation or the allocation, took less than half a second.
Several of them read the same holdings, so keeping each would store the same
work more than once, and §3 comes first. A waiting cue on such a figure is a
question for the screen and not for its lifetime.

## Amendment (2026-10-29): the version log is compacted while the instance runs

The version of a basis is the highest number in a log to which every write
adds an entry. A write takes its number before it commits, so its entry stays
pending until the version is raised once more after the commit (F47). *Why:*
otherwise a value computed in between, without that write, would pass as
current. The running instance deletes the entries below the newest settled one
of a basis, but never a pending one, so no current version changes.

## Amendment (2026-11-21, P1): the default period is warmed too

The walks are held ready: they are computed ahead at boot, when the day
changes and after a write. The stacked chart's bands and the contribution
table need a walk of their own for each period, and the first page waited for
it. They are held ready too, but only for the default period, for all
portfolios together and for every view. No request waits for this work, and it
stops when the memory store is half full, because a store over its budget is
emptied. Holding every period ready is put off until a measurement shows that
it fits the same budget.

## Amendment (2026-12-03): an exchange rate reaches every portfolio whose walk converts

See the last rule of §5.

## Consequences

- Each kept value needs a correct invalidation, and that is where layers of
  this kind fail. I1 and I3 are therefore tested on generated bookings, which
  is slower than single examples.
- The mechanism has to be right for values that nobody has thought of yet,
  which is harder than one cache for one figure.
- An exchange rate observed on a past day is an observation and not a derived
  value. This record does not decide how it is captured.
