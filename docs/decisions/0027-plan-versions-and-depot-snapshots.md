---
layout: docs
title: "ADR-0027: named plan versions and ledger-marker depot snapshots"
description: "A target plan is a named version, and only the active one steers. A depot snapshot marks a past day and copies nothing. Its holdings, kept unchanged, are compared with the real return, and the costs of the trades since then stand beside it."
---

# ADR-0027: named plan versions and ledger-marker depot snapshots

- **Status:** Accepted (epic E16)
- **Date:** 2026-07-16
- **Amended:** 2026-08-15, 2026-10-06, 2026-10-08, 2026-10-31, 2026-12-03 and
  2026-12-05. The sections below state the rules as amended.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0027-plan-versions-and-depot-snapshots.md)

## Context

The operator wants to rework an allocation plan while the old one stays
visible, and to learn later whether keeping the old holdings would have done
better. Two facts stood in the way. A portfolio could have only one target
plan for each view and classification (ADR-0020), without a name or a status.
And holdings are never stored but derived from the transactions (ADR-0004), so
a saved copy of past holdings would be a second source of truth.

## Decision

### 1. A depot snapshot is a ledger marker, not a copy

A snapshot is a name, a view and a date, the as-of date. It copies no
transaction, quantity or price. Its holdings are derived from the ledger up to
that date whenever they are read. *Why:* the ledger can reproduce any past
day, so a snapshot costs almost nothing and can never disagree with it.

A snapshot bound to a view freezes only the positions inside that view, and
one without a view freezes all of them. The as-of date is never in the future,
and a name is used once per view. Snapshots are journaled, and deleting a view
deletes its snapshots.

### 2. The comparison: the frozen holdings against the real return

The comparison answers whether changing nothing would have done better.

- **Frozen side:** the positions held on the as-of date, kept without any
  trade, deposit or withdrawal and valued at the stored quotes up to today.
- **Real side:** the time-weighted return (TTWROR, ADR-0010) of the same view
  since then, after all fees and taxes. *Why:* deposits and withdrawals do not
  move it, so nobody has to tell fresh money from reinvested money.

A security without a stored quote or exchange rate on or before the as-of date
is left out and named as a gap. It is never valued at 0. On a later day
without a quote the last stored one goes on counting, and nothing is
interpolated.

**The frozen side counts price changes only,** without dividends or costs, and
every place that shows the comparison says so. Two things are put off:

- **The dividends the frozen positions would have paid.** They wait until the
  app has a history of distributions for each security, and not only the
  operator's own bookings.
- **Rebalancing as the old plan would have asked for.** This is the work of a
  what-if simulator, which would add invented trades on top of a snapshot. It
  replays a rule over past prices and needs a decision gate of its own.

**The transaction costs stand beside the two returns.** *Why:* the frozen side
never pays anything. The real side therefore looks worse until its trades have
paid for themselves, and the two returns alone do not show that.

Transaction costs are the fees and taxes on the buys and sells after the as-of
date. They are converted into the base currency from the currency of the
trade's cash account, because a trade records them in that currency
(ADR-0015).

- A fee or tax booked on its own is no transaction cost, because the holder of
  the frozen positions would have paid it too.
- Neither is the tax on dividends and interest. It belongs with the missing
  dividends, and removing it alone would correct half of that gap.
- In a view, a trade's costs count when the shares it bought or sold are in
  the view, wherever its cash account is. *Why:* exactly then they lowered the
  view's return.
- They are not called restructuring costs, because the calculation cannot know
  why a trade was made.

**The real return before transaction costs** comes from the same daily
calculation as the real return, with these costs treated like a withdrawal.
There is no second engine, and no figure is stored for it.

**Whether the costs are earned back** has three answers:

- **Recovered:** the real return is at least as high as the frozen one.
- **Partly recovered:** only the return before costs is as high. The gap that
  remains is stated.
- **Not recovered:** the return before costs is lower too, so the costs are
  not the reason.

*Why:* whether the changes were right and whether they have paid for
themselves are two questions, and one number cannot answer both.

If nothing the view held on the as-of date can be valued, there is no frozen
return and none of these answers, and the comparison says so.

**The return before costs never stands alone.** Wherever the screen, the API
or an MCP tool gives it, it gives the costs and whether they are earned back
with it. *Why:* on its own it flatters.

### 3. Target plans are named versions

A version of a plan has a name and is active, draft or archived. A portfolio
has at most one active version for each view and classification, and any
number of the others. Only the active one steers: the drift, which is the
distance between holdings and targets, is measured against it. *Why:* the old
and the new plan can then stand side by side, and it is always clear which one
counts.

A version is copied with its targets into a draft, which can be changed while
the active one goes on steering. Activating a version archives the one that
was active. The targets of an archived version cannot be changed. It is used
again by activating it or by copying it into a draft.

Over the API and MCP, targets are read and written in the active version
unless the request names a draft, so an agent can check a draft before
activating it. An archived version is refused there. A draft's drift is
measured as if the draft were active in its view, and the answer says so.

**The cash target belongs to the view and not to a version.** It is stored
once for each portfolio and view (ADR-0020) and applies to every
classification and version. A copy therefore carries none. *Why:* every
calculation reads it from the view, so one kept on a version would steer
nothing.

**A delete removes the version that the screen or the caller names,** and
never another one that became active in the meantime. The screen's delete is
refused when the version's status has changed since it was shown. The view's
cash target stays and goes on steering, and the confirmation says so.

### 4. Every write to a plan is journaled

A write to a plan or its targets goes through the audit journal (ADR-0017),
and a write that goes around the journal is refused. *Why:* copying,
activating and archiving are further ways to change what steers, and without
the journal they would leave no trace.

## Consequences

- A transaction that is added or corrected later, with a date up to the as-of
  date, also changes the holdings of the snapshot.
- The frozen side understates an old plan that would have been rebalanced with
  discipline, or whose holdings paid dividends. This is accepted.

## Amendment (2026-08-15): the comparison states its transaction costs

1. What counts as transaction costs, and their name (§2).
2. The four figures: both returns, the real return before costs, and the costs
   (§2).
3. Whether the costs are earned back (§2).
4. The return before costs never stands alone (§2).
5. The comparison states its computation basis: the dates, the base currency,
   which costs were taken out and which were not, and that the frozen side
   counts price changes only.
6. The frozen side did not change (§2).

## Notes (2026-10-08 and 2026-10-31): a request may name a plan version

A write of targets may name a version since the first date, and a read since
the second. Both refuse an archived one (§3).

## Amendment (2026-12-03): in a view, a trade's costs count when its shares are in the view

1. The shares decide, not the cash account (§2). Without a view, every trade
   counts.
2. The costs in the contribution analysis (ADR-0051 §1) follow the same rule,
   so those of the positions add up to the transaction costs.
3. The benchmark comparison goes by the cash account instead (ADR-0046). For a
   trade with only its shares or only its cash account in the view, the two
   comparisons therefore name different costs. One rule for both would amend
   ADR-0046 too, and is the owner's to ask for.
4. A result that was calculated and kept under the older rule is not served
   again but calculated anew.

## Note (2026-12-05): the cash target is the view's, not a version's

No version carries a cash target, and deleting a version leaves the view's
cash target in place (§3).
