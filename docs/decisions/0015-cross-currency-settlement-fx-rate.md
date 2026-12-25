---
layout: docs
title: "ADR-0015: Cross-currency transaction settlement with a stored FX rate"
description: A trade may be paid from an account in another currency than its security's. It stores its amount in both currencies and the rate between them. Costs and closed trades use these stored figures. Where one is missing, the result is unavailable.
---

# ADR-0015: Cross-currency transaction settlement with a stored FX rate

- **Status:** Accepted
- **Date:** 2026-06-14
- **Amended:** 2026-10-07, 2026-10-09, 2026-11-01 and 2026-12-24 (twice), each
  folded into its section.
- **Supersedes:** the rule of issue #343, which refused every booking whose
  currency differs from its cash account's.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/0ec6b4ceccd26c421be36aa92b70d6f0b6ee220a/docs/decisions/0015-cross-currency-settlement-fx-rate.md)

## Context

Many brokers settle every trade in the account's currency. A dollar share
bought through a euro account has its price in dollars, while the account is
debited in euros at the broker's own exchange rate.

The ledger refused such a booking. Forced into euros, its cost in euros was
compared with a price in dollars, and the position showed a gain on the first
day. A cash account for each currency would avoid this, but these brokers do
not offer one.

## Decision

### 1. A trade stores both amounts and the rate between them

A buy or sell of a security in another currency than its cash account stores
three linked decimal figures. These are its settlement figures, which the code
calls legs:

- the **security amount**, the trade in the security's currency,
- the **settlement amount**, the same trade in the account's currency, before
  fees and taxes,
- the **settlement rate**, the units of the account's currency for one unit of
  the security's, at six decimal places.

*Why:* the broker states both amounts, and only stored figures can be
reproduced later. The cost of a position and a closed trade are computed from
the figures on the trades, and no rate is looked up for them (ADR-0033). Only
the public functions of the ledger and the import write the three figures. A
trade in one currency needs none of them.

**Two forms.** The booking form books such a trade in the security's currency.
The Portfolio Performance import books it in the account's, as the export
writes it (ADR-0033). The API takes both.

**Cost and cash.** The cost and the result of a position are in the security's
currency, and the cash moves in the account's. *Why:* the position then shows a
gain only when its price has moved. Its value in the base currency still uses
the stored euro rates (ADR-0007), not the settlement rate.

### 2. Where the rate comes from

- **The broker's rate comes first.** Where both amounts are known, the rate is
  the settlement amount divided by the security amount, also after an edit of
  one of them. *Why:* it is the rate at which the cash really moved. A rate
  stated beside both has to be theirs, within its rounding (ADR-0053 §9).
- **Otherwise the stored euro rate of the trade's day,** or the last one before
  it, gives the missing amount, as in an import, which knows one side only. The
  code calls it the hub rate (ADR-0007). Two other currencies are converted
  through the euro. A direct rate between them is neither stored nor computed.
- **Without a rate, nothing is guessed.** The figures stay empty, and what
  needs them is shown as unavailable, never as a wrong number.

The booking form suggests the settlement from the stored rate, and the
operator's figure wins. Without a stored rate, it does not save before one is
entered.

### 3. What a write refuses

- **A missing rate.** A booking in another currency than its cash account's is
  accepted with a rate and refused without one. The import's preview names the
  refused row. A cash transfer between two currencies is refused even with a
  rate, because it carries only one amount.
- **Cash that does not fit.** The cash of a buy is its settlement amount plus
  fees and taxes, and that of a sell is its settlement amount less both. A
  difference of more than a cent is refused. *Why:* the cash balance and the
  cost would contradict each other. A trade booked in another currency than its
  account's that states a rate, but neither its cash nor its settlement amount,
  is refused as well, because nothing says what the account paid. One that
  states its cash and lacks one of the two amounts has the cash held against
  quantity × price at that rate (ADR-0053 §9).
- **A security amount that does not fit.** On a buy or a sell priced in its
  security's currency it is quantity × price, within the roundings of a
  statement (ADR-0053 §9). *Why:* the cost of the position reads quantity ×
  price, and the closed trade converts its fees at the rate that the two
  amounts give. With a security amount of another size, they read two trades.
- **A third currency.** A new buy or sell is priced in its security's currency
  or in its cash account's. Any other is refused, and the refusal names both.
  *Why:* no stored figure converts a third currency.

The checks of the amounts and of the third currency run on every new trade,
whichever way it is written, and on an edit of something they read, such as an
amount, a currency or the account. An edit of a note or a date passes, even on
a stored trade that they would refuse today. *Why:* a rule that came later must
not block it.

### 4. Fees and taxes are in the cash account's currency

The fees, the taxes and the cash of a booking are in its cash account's
currency, whatever currency the booking is in. *Why:* fees and taxes are part
of the cash that moved.

- **A figure in the security's currency** converts them at the trade's own
  settlement rate, never at a rate looked up. *Why:* this cash was already
  converted once, at that rate.
- **A figure in the base currency**, as in the reports on costs, income,
  deposits and withdrawals, converts them from the account's currency at the
  stored euro rate of the booking's day. A cost that cannot be converted is
  left out of the totals and named by the account's currency.

### 5. A closed trade is in the currency of its sale

Each security has one queue of open lots, the purchases not yet sold, across
all depots and portfolios. A sale closes the oldest first (FIFO), and these can
be booked in another currency than the sale. The closed trade is in the
currency that the sale is booked in, and each lot is brought into it. *Why:*
the sale is what realizes the result.

- **A lot booked in the sale's currency** enters at its booked price.
- **Any other lot** enters through its own settlement figures: at its security
  amount if the sale is in the security's currency, and at its settlement
  amount if the sale is in the currency of the lot's own cash account. *Why:*
  these figures hold the cash that moved. A rate looked up would convert it a
  second time.
- **Its fees and taxes** follow §4. In its account's currency they enter as
  recorded, and in the security's currency at the lot's own settlement rate.
- **Nothing is rounded** in this computation (ADR-0016).
- **A split** scales every open lot of the security once, whatever portfolio
  the lot belongs to (ADR-0028).
- **The preview of a planned sale** brings its lots into the sale's currency by
  the same rule. It shows the gain before fees.

**Unavailable rather than wrong.** If a lot lacks the figure that it needs, the
trade has no result and is in no total. It keeps the sale's own figures and
names the lot and the reason, apart from a sale that only lacks the euro rate
of its day, because the remedy differs. A missing settlement figure can be
added later, from a rate or by hand. In three other cases a rate does not help,
and each is named as its own reason:

- The sale is neither in the security's currency nor in that of the account
  that paid for the lot.
- The lot has an amount of zero.
- The lot or the sale was priced in a third currency before that was refused,
  even if both share it, because their fees are in the account's. Such a sale
  does not state its proceeds either.

**Not taken:** all trades in the security's currency (it would change results
that are right) or in the account's (it contradicts §1); no result for a trade
in mixed currencies (the stored figures give it exactly); one queue for each
currency (a sale could find no lot although shares are held).

### 6. The result of a closed trade in the base currency

The trade's result is converted at the euro rate stored for the day of the
sale, never at the rate of another day. If that day has no rate, the trade is
left out of the totals and named.

There is one exception: the sale closes a lot booked in another currency, and
the sale and all its lots moved cash in the base currency and store their
amounts in it. The result is then the cash that moved, the sale's less the
lots', and no rate is looked up. *Why:* where the rate moved between purchase
and sale, the rate of the sale's day would misstate what the purchase had cost.

Every other trade keeps the conversion. Each trade says which of the two ways
made its figure, and the preview of a security merge names both. Whether a
trade in one currency should also read the cash that moved is put off until the
owner decides it.

### 7. Missing settlement figures are derived later

On a new instance, the first import finds no rates for its trades, so they have
no settlement figures. A history backfill that stores rates therefore derives
them in the same run, as an import would have stored them. The settlement
amount follows from the cash (§3), or is quantity × price where no cash is
stored.

- Only a buy or sell in its account's currency, with none of the three figures,
  is completed. A stored figure is never overwritten.
- Each change is journaled under the system actor `settlement_backfill`.
- A trade for which §2 finds no rate stays as it is and is counted. If the
  ledger refuses a trade, the derivation stops and names it, and the rates stay
  stored.
- Only one backfill runs at a time. A `mix` task runs the derivation alone.
  Trades of an import that overlaps the run can stay incomplete, and their
  results unavailable, until the next backfill by hand or that task.
- The check for repeated imports reads none of the three figures, neither in
  the content hash nor in the economic key. *Why:* a trade that was completed
  later would be booked a second time.

### 8. How a stored booking is corrected

- **The amounts follow the figures.** An edit that changes what a trade or a
  delivery is worth also states the amounts stored beside it, or it is refused
  on each one left out. ADR-0053 §9 holds the full rule for both forms of §1.
  *Why:* the check of the cash (§3) reads neither the quantity nor the price,
  so the money would keep the size of the old trade.
- **A trade that lacks its settlement figures**, although its security has
  another currency than its account, is corrected in the currency it is stored
  in. The booking form offers no settlement fields for it, names the backfill
  as the remedy and never moves it into the security's currency. *Why:* 80
  euros would become 80 dollars without anyone having decided it.
- **A booking moved to an account in another currency** states every amount
  anew that is stored in the old currency, **and one that gets a security in
  another currency** its security amount. If one is left out, the edit is
  refused and names it. *Why:* no rate converts a stored amount.

## Consequences

- An imported trade carries the stored euro rate of its day. If the broker
  settled at another rate, its security amount differs from the statement until
  someone corrects it.

## Amendments

**2026-10-07,** fees and taxes (§4): (1) they are in the account's currency,
(2) a figure in the security's currency uses the trade's own rate, (3) one in
the base currency the rate of the day, (4) the API states these rules with the
figures. Its identities, which tests name: while the broker's rate and the
stored one are equal and do not move, a closed trade's result in the base
currency is the cash that moved (identity 1). The costs report shows a
purchase's fees and taxes as its cash less its settlement amount (identity 2).
If the two rates differ, the trade's own converts the fees (identity 3). A
trade in one currency reads as before (identity 4).

**2026-10-09,** a closed trade is in one currency: (1) a third currency is
refused (§3), (2) a closed trade is in its sale's currency (§5), (3) a lot
without the figure it needs makes its trade unavailable (§5), (4) a trade in
one currency reads as before, unless point 3 applies, (5) the API states points
2 to 4 with the figures, (6) a history backfill derives missing settlement
figures (§7). A note of 2026-10-28 says what a split scales (§5), and one of
2026-10-31 adds the result that reads the cash moved (§6). Identities 1 and 2
are the cash that moved, for an imported purchase sold through the booking form
(1), for a sale of lots of both forms (2a) and for a lot of the booking form in
an imported sale (2b). Identities 3 to 6 are points 3, 4, 1 and 6.

**2026-11-01,** a trade without its settlement figures: (1) the booking form
opens it in its stored currency, (2) a correction keeps that currency, (3) once
the figures exist, it opens as any other (§8).

**2026-12-24:** an edit of a trade booked in its account's currency states its
settlement with its cash (§8). **Second amendment of 2026-12-24:** the security
amount is quantity × price in the security's currency (§3), and the amounts of
such a trade and of a delivery follow an edit too (§8).
