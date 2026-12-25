---
layout: docs
title: "ADR-0051: contribution analysis — which position made how much of a period's result"
description: "A money contribution per position over any period of the performance walk, for a portfolio, a view or every account. With four itemized remainder lines, the positions sum exactly to the period's money result. No share, no currency split and no grouping by category."
---

# ADR-0051: contribution analysis — which position made how much of a period's result

- **Status:** Accepted
- **Date:** 2026-09-25
- **Amended:** 2026-10-03, 2026-10-09, 2026-10-28, 2026-11-19, 2026-11-21,
  2026-12-03 and 2026-12-24. The sections below state the rules as amended.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0051-contribution-analysis.md)

## Context

The operator wants to know which position produced how much of a period's
result. The category result (ADR-0041) cannot answer this, because it has no
period, no sold positions and no flows. The performance walk (ADR-0010) goes
through the bookings day by day, values every position each day and has all of
these, but it adds the positions up and keeps only the sums.

The performance screen already shows two figures for a period: the
time-weighted return (TTWROR) and the money result, which is end value minus
start value minus net external flows. A contribution table has to agree
exactly with one of them, or nobody can reconcile it.

## Decision

### 1. The method: a money contribution

For each position, in the base currency and over the period:

`contribution = end value − start value − net flows + income − costs`

*Why:* every term can be traced to bookings and to two valuation days, so the
operator can check it by hand.

- **Net flows** are purchases minus sales, at price times quantity. A delivery
  in or out counts at its booked price, or else at the day's price, as in the
  walk.
- **Income** is the position's dividends, and the interest bookings that name
  its security, such as a bond's coupon. Each counts as credited, so net of
  the tax recorded on it.
- **Costs** are the fees and taxes of the position's own trades, read in the
  currency of the trade's cash account, in which they are recorded. In a view
  they count when the shares are in the view, wherever the cash account is
  (amended 2026-12-03, ADR-0027).

Every booking is converted at its own day's exchange rate.

Percentage points that add up to the TTWROR are deferred until someone asks
for them. They rest on a convention for linking the days that the reader
cannot see, and an unrelated earlier day would change them. Whoever builds
them uses multiplicative linking, which needs no floating-point numbers.

### 2. No share of the total

The table shows money, and a bar shows the size. A share of the result is
rejected, because it is undefined near a zero result and passes 100 % or
changes its sign whenever positions pull in opposite directions. A share of
the gross movement is rejected too, because the reader holds nothing it is a
share of.

Percentage points of invested capital are deferred. They would be a third
return beside the time-weighted and the money-weighted one, and whoever
reopens this has to state how it differs from both.

### 3. The sum and the remainder

The positions plus four remainder lines sum exactly to the money result,
which is end value minus start value minus net external flows. They do not sum
to the TTWROR. The lines are:

- **Interest:** the interest bookings that name no security.
- **Standalone fees and taxes:** fee, tax and tax refund bookings that no
  trade carries, even when one names a security.
- **Currency effect on cash:** the revaluation of foreign-currency cash, what
  a transfer between own accounts in two currencies leaves, and the difference
  between a trade's cash and its price times quantity plus costs, which can
  also arise in a single currency.
- **Value without an exchange rate:** what entered the total less what left it
  because a currency had no rate to the base currency yet (ADR-0010, amendment
  of 2026-12-24). *Why:* the money result contains it, no position earned it,
  and it is no currency gain.

Deposits, removals, deliveries and the jump of a balance snapshot are external
flows. The money result never contains them, so no line holds them.

No line is ever computed as "the result minus the rest". *Why:* a balancing
line would hide an error instead of showing it.

### 4. Periods and the start value

The periods are those of the performance read. The start value is the value at
the close of the day before the period, called the baseline day here. It is 0
when the position was not held then. A position sold inside the period ends at
0 and stays in the table. A period that holds no day of the walk, such as a
future year, gives an empty table, never a table of zeros.

### 5. What the walk keeps per position

The walk keeps each position's start value, end value, net flows, income and
costs apart inside the period. Keeping them may not change a digit of anything
else the walk gives out. *Why:* the TTWROR and the money result come from the
same walk.

- A split and a transfer between two depots inside the scope are no flow.
- A security without quotes is valued at its last trade price. The jump when a
  new price replaces it (the basis step of ADR-0010) belongs to the
  contribution, because the money result contains it.
- A position whose currency has no exchange rate yet has no flows. It starts
  with the first rate: its value on that day is a flow into it, so its
  contribution is what it made from then on. What a trade paid for it before
  is in the line of §3, and the trade's fees and taxes are its costs. *Why:*
  the position counts zero until then, so a flow at the cash paid would show
  the purchase as its loss, and none at the first rate would credit it with
  its whole value.
- A trade priced in a currency without a rate, of a position that has a value,
  enters the net flows at the cash it moved before fees and taxes.
- A read of the contribution starts its walk at the baseline day (§4), not at
  the first booking, and gives the same figures as the full walk. *Why:* a
  short period over a long history would otherwise load all of it and run out
  of memory.

### 6. Scope

The contribution is read for a portfolio, optionally narrowed by a view, for a
view across all portfolios, or for every account, as the performance read is.
The category result (ADR-0041) is read for the same scopes.

In a view, a booking that crosses its edge is a flow there (ADR-0019). A
transfer to a depot outside the view leaves the position at the moved value,
so the position is not charged with the move. Income counts only when the
account that received it is in the view, wherever the position is.

### 7. Currency

The currency move is part of a position's contribution, and the payload says
so. A split into price and currency is deferred. It needs a definition of the
currency return of money that flows in during the period, and ADR-0033 gives
none.

### 8. No grouping by category

The table lists positions only and never appears in the classification tree.
Grouping is deferred, because it would lay today's categories over a past
period. It belongs with a record of past membership (ADR-0041 §6). If the
owner wants it earlier, its basis has to say that it groups by today's tree,
and that a position which changed its category takes its whole contribution
along.

### 9. The category result stays separate

Realized results and income by category belong to the category result
(ADR-0041 §5), and the contribution does not take their place. *Why:* the
category result speaks about today's composition and the contribution about a
period, so a merged figure would give one of the readers the wrong basis.

### 10. Missing data counts zero and is named

A position without a price, or without an exchange rate to the base currency,
counts zero on that day, as in the walk. It stays in the sum and is named with
the number of such days and the reason. *Why:* leaving it out would break the
sum in §3. The category result does leave such positions out (ADR-0041 §4),
because no second figure has to agree with it.

- The baseline day is counted as well as the days of the period. *Why:* when
  the first price or rate arrives on the period's first day, the whole value
  reads as the contribution, and nothing would mark it.
- When a price was missing on some days and a rate on others, the stated
  reason is `no_price`. A holding whose price comes from a booking at 0 gets
  that reason too.
- A stored close of 0 or below is no price, here and in every price read of
  the app. The last positive close is carried over it, as over a day without a
  close, and such a day counts as valued. *Why:* a stored 0 is a feed's
  placeholder. A total loss is the booking that removes the holding at 0,
  never a quote.
- A cash account that held money before its currency's first rate counts zero
  and is named in the same way, also in the performance and benchmark reads.
  The first rate then brings its whole balance into the line "Value without an
  exchange rate". The currency effect on cash starts the day after.

### 11. The payload

It states its computation basis and carries decimals as strings. The positions
are sorted by contribution, largest first, but there is no rank, no label and
no verdict. *Why:* it decomposes a result that happened, and the operator
decides what it means.

### 12. Storage and screen

Nothing is persisted. The table is a derived value of its own, one per scope
and period. It is kept in memory only (the lifetime `:request` of ADR-0039),
and a custom range is not kept at all. *Why:* inside the stored walk, figures
per security and day would make every other read of it heavier. A measurement
(ADR-0039) decides any longer lifetime.

The table stands under the performance chart in Wealth and follows its period
and view. It is never a column of the positions table, where a sold position
has no row.

## The identities

Tests hold them, and code cites them by number.

- **I1:** The sum of §3 is exact for every period and scope, as long as every
  division by an exchange rate has a finite decimal result. Otherwise it holds
  to the precision of `Decimal`, and nothing balances the difference.
- **I2:** When no price and no rate moves in the period and only deposits and
  removals are booked, every contribution and every line is 0.
- **I3:** A position in the base currency, bought and sold inside the period
  without a quote in between, contributes its trade result less costs.
- **I4:** A deposit or a removal is kept in no contribution and no line. The
  foreign-currency balance it changes is revalued from the next day on.
- **I5:** A split changes no contribution, except for ADR-0028's rounding of
  the quantity.
- **I6:** A transfer between two depots inside the scope changes no
  contribution. In a view that holds only one of them, the moved value is a
  flow of the position (§6).
- **I7** is §10, **I8** is §11, and **I9** is §5's rule that nothing else the
  walk gives out changes.
- **I10** and **I11** are points 1 and 4 of the amendment of 2026-10-09.
- **I12** is §1's income and §3's interest line, on an invented bond history
  from 2026-01-01 to 2026-06-30.
- **I13** is §6's income rule on the same history.

## Amendment (2026-10-03): what the first build left open

See §5 for a trade without an exchange rate, §1 for the currency of the costs,
§10 for cash accounts without a rate, and I1, I4 and I5 for the limits of the
exact sum.

## Amendment (2026-10-09): a coupon is its bond's income

1. The import keeps the security that an interest row names. It stores no
   depot, because the walk reads none for income.
2. Only what the stored booking names decides, whether the API or an import
   wrote it.
3. The rule is in §1, §3 and §6.
4. The content hash of a row reads the security as the file writes it, so no
   stored hash changes. The key that recognizes a booking by its figures reads
   the stored security. For an interest row that names one, the import
   therefore also looks for the booking without it, under each reading of the
   cash that ADR-0053 §4 allows. *Why:* earlier imports dropped the security,
   and the coupon would be booked twice. In doubt the row counts as already
   booked, and the result names it. Equal coupons of two bonds in one file are
   two bookings.
5. A coupon stored without its bond stays in the interest line, and the basis
   and the table say so. No import and no correction adds the bond; the
   operator can name it on the booking.
6. The income read puts a coupon on its bond's row too.

## Note (2026-10-28): the walk starts at the baseline day

See the last rule of §5.

## Amendment (2026-11-19): the baseline day is counted

See the first rule of §10.

## Amendment (2026-11-21): a close of 0 or below is no price

1. One rule for every price read in the app, stated in §10. It changes only
   what is read: it deletes and rewrites no stored close.

## Amendment (2026-12-24): value without an exchange rate has its own line (#1690)

1. The value that enters or leaves the total for want of an exchange rate is
   the fourth remainder line (§3). It was part of the currency effect on cash,
   of a position's contribution or of its flows before.
2. A position starts with its currency's first rate (§5), and so does the
   currency effect on a balance (§10).
3. A position in a currency that never gets a rate contributes its fees and
   taxes only. What its trades moved is in the line, a realized gain included.

## Consequences

- The tops and flops (ADR-0061) and the bands of the stacked chart build on
  these terms, so they change with them.
- Attribution against a benchmark stays out. It needs the benchmark's
  composition, and acquiring such data has its own gate. This record brings no
  attribution by factor, sector or region either.
