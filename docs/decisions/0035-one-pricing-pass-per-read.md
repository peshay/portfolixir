---
layout: docs
title: "ADR-0035: one pricing pass per read — shared preloaded market data instead of six re-derivations"
description: "A page that shows a total and its drift loads the securities, prices and exchange rates once and hands them to every valuation and allocation of that read. Nothing is kept afterwards, and every figure is the same as without the shared data."
---

# ADR-0035: one pricing pass per read — shared preloaded market data instead of six re-derivations

- **Status:** Accepted
- **Date:** 2026-08-03
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0035-one-pricing-pass-per-read.md)

## Context

The dashboard shows the total value of a view and, for each portfolio, how far
it has drifted from its target weights. The drift comes from an allocation,
and every allocation needs a valuation of its own. With five portfolios, one
visit therefore priced the same holdings six times: once for the view and once
for each portfolio. Each time, the database was asked again for every
position's security, price and exchange rate. Nearly all of the page's loading
time went into this.

Holdings and valuations are derived on every read and never stored (ADR-0004).
ADR-0032 kept the daily performance walk in memory and left open whether
valuations should be cached as well. This record answers that.

## Decision

### The repeated work is removed, not cached

A read is the work that computes one set of figures for a page or an API
answer. It loads its market data once and hands it to every valuation and
allocation inside it. *Why:* the six passes were the same work done six times,
and data that is thrown away after the read cannot become outdated.

Two alternatives were not chosen:

- **Caching valuations and allocations, as ADR-0032 did for the walk.** A
  cache would keep the repetition and hide it. It would also have to notice
  every changed booking, price, exchange rate, split and view. One missed
  change would show a wrong total, the figure that this app must never get
  wrong. The cache is put off and not ruled out, and a measurement reopens it
  (ADR-0039 §2). The repetition had to go first: once cached, it would never
  be removed, while a single pricing pass is easier to cache later.
- **Loading the page in parts, so that the quick ones appear first.** This
  changes when a figure appears and not how much work the app does. It stays
  possible as a change of its own.

### The pricing context

The loaded data is called the pricing context. It holds the securities, their
prices and the exchange rates that the read needs. Where several valuations
share them, it also holds the positions, the cash accounts and their balances.
Each kind of data is loaded for all securities or currencies together and not
one by one.

A caller passes the context as an option. Without it, the valuation builds one
for that call alone.

### The dashboard and the Wealth page load their market data once per read

On each page, the total value and the drift from the target weights use the
same context. No test counts the queries of these pages. If one of them loaded
the market data once per portfolio again, every figure would stay right, and
only a reader of the code would notice.

## Hard requirements

Code and tests cite these by number.

1. **Equal figures.** Every read that takes the context returns exactly the
   same decimals with a shared one and without: valuations, allocations, the
   holdings by security and the status of a security. Exchange rates that are
   loaded together equal the ones looked up one by one. Tests prove this.
2. **Nothing is stored.** The context lives for one read. It is not kept in a
   process, a cache or the database, and two requests never share one.
3. **Loading and calculating stay apart.** The functions that add up the
   bookings and the valuation arithmetic receive their data as arguments
   (ADR-0011, ADR-0015).
4. **A gap is reported, and only a real one.** The context records which
   securities and currencies it was loaded for. For these, a missing price or
   rate is a true answer, and the position is reported as not valued, with the
   reason. Anything else is looked up in the database. *Why:* otherwise a
   position whose price was never loaded would look like one that has no
   price, and it would be missing from the total. The source named for a price
   and the split of a gain into price and currency (ADR-0033) do not depend on
   the context either.
5. **A gain in speed is measured.** It is claimed only with a recorded
   measurement before and after the change, taken in the same way.

## Consequences

- The daily performance walk does not use the context. How long its result is
  kept is ADR-0039's decision.
