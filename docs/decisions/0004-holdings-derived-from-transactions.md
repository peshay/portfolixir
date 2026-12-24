---
layout: docs
title: "ADR-0004: Holdings derived from transaction history"
description: Decision to derive holdings and trades from immutable transactions.
---

# ADR-0004: Holdings and trades derived from transaction history

- **Status:** Accepted
- **Date:** 2026-05-23
- **Amended:** 2026-12-03, a booking counts from its date: every current read
  folds the bookings dated up to today (R-002; see "Amendment: a booking
  counts from its date" below).
- **Amended:** 2026-12-24, the reports over the bookings and a merge
  preview's balances take the same cut (#1689; at the end).

## Context

A portfolio's current position can either be stored as mutable running state or
recomputed from the transaction history. Stored running balances can drift out
of sync with the underlying records and are hard to audit after edits.

## Decision

Treat the manual transaction history as the immutable source of truth. Current
holdings (`Portfolixir.Ledger.Positions`) and FIFO-matched trades
(`Portfolixir.Ledger.TradeMatcher`) are derived from transactions on read, not
stored or entered manually.

## Consequences

- Holdings and realised P&L are always reproducible and traceable back to the
  transactions that produced them.
- Correcting a position means correcting its transactions, which keeps the
  audit trail honest.
- Derivation happens at read time; if data volume ever makes this expensive,
  caching or materialised views would be a future decision (new ADR).

## Amendment: a booking counts from its date (2026-12-03, Sprint 33 planning; the audit of 2026-11, R-002)

Adopted by the merge of the Sprint 33 planning PR. The decision itself is
the owner's: AD-1, option (a), of the architecture review triage of
2026-11-24, adopted with the triage by the merge of #1487. This amendment
writes it into the record the triage names.

**What was missing.** "Current holdings" never said which bookings count
today. A booking's date is bounded only by 1900 and 2999, so a booking dated
after today is stored, and the reads then disagreed: the cash balances, the
positions, the holdings, the held set and the valuation folded every stored
row, while the performance walk
([ADR-0010](0010-ttwror-performance-series.html)) stops at today and applied
the row on no day. The Wealth total and the walk's end value stated two
amounts for one day, and no read named the booking (R-002).

1. **One "counts as of" cut in the Ledger.** Every current read (the cash
   balances, the positions, the holdings, the held set, the FIFO match, the
   cost lots, the trade-price fallback and every read built on them: the
   valuation, the allocation, the risk lens, the policy findings) folds the
   bookings dated up to the day it reads as of, by default today
   (`Clock.today/0`). The walk already reads that way, so the two agree by
   construction. The cut is one function in the Ledger, which every such
   read calls; a read that needs another day passes it.
2. **A booking dated ahead is named, not refused.** A data-quality check
   lists every booking dated after today, in the pattern of the other
   ledger checks: a domain report, an API read and its MCP tool, and a
   count on the screen that links to the list. A value-dated booking is
   then correct as it stands, and a mistyped year is visible instead of
   silent.
3. **Nothing stored is refused or migrated.** A writer may still store a
   date ahead, an import file with one still loads, and the row counts from
   its day on. (Splits keep their own refusal of a date after today,
   [ADR-0028](0028-corporate-actions-as-ledger-events.html).)
4. **What "today" is.** The server's day in its configured time zone. With
   `TZ` left empty that is UTC, so east of UTC a booking typed with the local
   date just after local midnight counts only from midnight UTC; the check
   of point 2 names it in that hour, and setting `TZ` removes the case. The
   release note says so.

*Consequences.* A balance, a holding and the Wealth total no longer show a
booking dated ahead until its day; the served figures move for exactly those
rows, and the computation version of every registered analytic that reads
them (`policy_findings` among them) moves with the fix. The tax statement's
staleness count, whose basis already says "up to today", takes the same cut
(R-093). Rejected: (b) every stored booking counts at once and the walk stays
the exception (the two figures would still differ, only marked), and (c) the
writers refuse a date ahead (the one option that changes how data is booked,
and stored rows and import files would remain to decide).

## Amendment (2026-12-24): a report over the bookings counts them from their date too (#1689)

1. **Every read that states a total over bookings takes the one cut** of the
   amendment above, by default today: the income, the costs, the deposits
   and withdrawals, with everything they derive (years, months, rows, the
   list of payments, what they name as left out for want of a rate), and an
   account's balance before and after a merge.
2. **A list of the bookings themselves shows every one**, a booking dated
   ahead included, so that it is seen and corrected. The sums per kind and
   the running balance beside its rows count such a booking too.

*Why.* The Cash flow reports and the merge preview folded every stored
booking, so a report opened a year that had not begun while no balance held
its money. The reports explain how the money moved; a payment that has not
arrived explains no balance.

*Consequences.* The figures move for exactly those bookings, and nothing
stored is touched. No computation version moves, because none of the reports
is a registered analytic. A merge still checks its own arithmetic at every
date a booking has, the ones ahead included.
