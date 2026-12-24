---
layout: docs
title: "ADR-0032: memoized derived series — cache the daily TTWROR walk in volatile memory, warm it at boot, and never make the maintainer wait on a skeleton"
description: "The daily performance walk is kept in memory by portfolio, view, end date and data version, and computed ahead at boot. A write outdates every portfolio it may reach, and an outdated walk is shown only with a label. Superseded by ADR-0039."
---

# ADR-0032: memoized derived series — cache the daily TTWROR walk in volatile memory, warm it at boot, and never make the maintainer wait on a skeleton

- **Status:** Accepted, then superseded by
  [ADR-0039](0039-durable-derived-values.html) on 2026-08-12. ADR-0039 lets
  the walk also be stored in the database and has a write start the new
  computation. The other rules below carry on there, and code and tests cite
  them by number.
- **Date:** 2026-07-29
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0032-derived-series-memoization.md)

## Context

The return (TTWROR, the true time-weighted rate of return) is read from a
daily walk, which prices the holdings of every day of a portfolio's history.
Every visit to the Wealth page or the dashboard computed it anew, which took
seconds.

Keeping the result touches ADR-0004: holdings are derived from the bookings
and never stored, so that no second copy of the truth can drift.

There were three waits: the repeated one (§§1 to 4), the first one after a
restart (§5), and the one right after a write, which can only be covered with
the last known series (§6).

## Decision

### 1. A memo, not a store

The walk is a pure function of the stored bookings, quotes, exchange rates and
view definitions, and of its end date. The cache holds its result in memory
and is never a source of truth: dropping it at any moment costs time and
changes no figure. *Why:* this leaves ADR-0004 intact, because a computation
is only remembered until its inputs change.

An outdated walk is computed from the start and never extended by the new
days. *Why:* a back-dated booking, a late quote or a corrected rate changes
days that were already computed, and a wrongly extended series looks right.
Extending a walk needs its own record, with a proof that the safe case can be
told apart.

### 2. Key

A walk is kept per portfolio, view (or none), end date and version of the
portfolio's data (§3). The walk across all portfolios is kept in the same way,
its end date included, and a write that reaches any portfolio outdates it.
*Why:* with the end date in the key, a new day is never answered with
yesterday's walk. With the version in it, an outdated walk is never read as
current.

One outdated generation stays readable for §6 until a fresh one replaces it.

### 3. Invalidation: targeted, and wide whenever the reach is uncertain

A write outdates only the walks of the portfolios that it can reach. One
shared counter was rejected, because every write would then make every
portfolio compute again. If the reach were taken too narrowly, an outdated
series would pass as current and nothing on the screen would show it. When in
doubt, the rules below therefore compute again.

#### 3.1 One version per portfolio

Each portfolio has its own data version.

#### 3.2 Which portfolios a write reaches

The series is historical, so the question is which portfolios *ever*
transacted a security, not which hold it now.

- A booking other than a split reaches its own portfolio and no other. Both
  sides of a transfer lie in one portfolio, so a transfer reaches no second
  one.
- A quote or a split reaches every portfolio that ever transacted the
  security, even if it had sold all of it before the quote or the split came.
- An exchange rate reaches every portfolio with a cash account, an ever-held
  security or, since ADR-0039, a booking in a currency other than its base
  currency.
- A change to a cash account, a depot or a portfolio reaches that one
  portfolio.

#### 3.3 Anything unlisted reaches every portfolio

§3.2 is a list of narrow cases. A kind of write that is not on the list, such
as a changed view, reaches all portfolios, and so does a listed one whose
record cannot be resolved. The list may also say that a kind of record, such
as a news label, reaches none. That is always an explicit entry and never the
default. *Why:* a forgotten entry then costs a computation and never leaves a
wrong figure on the screen.

#### 3.4 Where the version is raised

The version is raised inside the writing transaction, at the audit journal
(ADR-0017), which every write to financial data has to pass. Synced quotes and
exchange rates are market data that the journal does not record, so their
writers raise it themselves. *Why:* a new write path cannot skip this without
also skipping the journal, and the database refuses that.

### 4. What a read may answer

No read answers with an outdated walk as if it were current. It computes the
walk again, and the labeled series of §6 is the only exception. An expiry time
was rejected, because it shows outdated figures for a while without saying so.

The app runs on a single node. Several nodes would need a new record.

### 5. The walks are computed ahead at boot

After the app has started, and again when the local day changes, a background
task computes the walks that the pages open with: each portfolio and all
portfolios together, both without a view and with the default view. It calls
the same functions as a request, so no second computation can disagree. A walk
that fails is skipped, and the app goes on serving. The walks of other views
wait until someone opens them, so that this work stays bounded.

### 6. The last known series is shown while the fresh one is computed

While a new walk is computed, the Wealth chart and the dashboard's return
figure show the last known series, if there is one, instead of an empty
placeholder. Four rules bind this:

- It is always labeled. The label says as of which day the series stands,
  which bookings it contains and that a new one is being computed.
- The fresh series replaces it in one update, so old and new figures never
  mix.
- If the new computation fails, the label becomes an error. The old figure
  never stands there as if it had been confirmed.
- A place too small for the label waits for the fresh series.

*Why:* an old figure is honest only while it says that it is old and is being
replaced. A figure that a decision is sized with on the spot, such as the tax
trim budget, is not served this way and states its own date.

### 7. What has to be proven

The proof is equal figures and not a speed measurement. Tests have to show
that:

1. A kept walk equals the computed one at every point, in exact decimals.
2. A read after a write at each place of §3.4 answers with the new series.
3. One switch turns off the cache and the computing ahead, and the whole test
   suite passes with it off. *Why:* only this proves that dropping the cache
   costs nothing but time.
4. A walk computed ahead equals the one that a request would have kept.
5. The label and the error of §6 appear on the page itself.
6. Every case of §3.2 outdates the walks it reaches, the historical ones
   included.
7. The default of §3.3 reaches all portfolios. The test reads this from the
   source code, so that a later default cannot narrow it unnoticed.

## Consequences

- Whoever adds a new kind of write has to decide its reach (§3.2). Until then
  each such write makes every portfolio compute again.
- Showing the last known state for figures other than the performance series
  is put off. Each such figure needs its own decision.
