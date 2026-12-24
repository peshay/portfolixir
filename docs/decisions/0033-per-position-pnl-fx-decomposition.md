---
layout: docs
title: "ADR-0033: per-position P&L decomposed — price return and currency return over a security-currency cost basis"
description: "A position's result in the base currency is split into a price return and a currency return that add up to it exactly. Each position carries its cost in the security's currency and the amount paid. Where a part is unknown, there is no split."
---

# ADR-0033: per-position P&L decomposed — price return and currency return over a security-currency cost basis

- **Status:** Accepted on 2026-07-31.
  [ADR-0036](0036-risk-tier-rides-the-batch.html) withdrew the separate small
  PR with human review that this record had asked for.
- **Date:** 2026-07-31
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0033-per-position-pnl-fx-decomposition.md)

## Context

A dollar share bought through a euro account has its price in one currency and
its payment in another. The booking form stores such a trade in the security's
currency, with the payment beside it (ADR-0015). The Portfolio Performance
import stored it in the account's currency alone, as the export writes it.

The ledger then compared a cost in euros with a market value in dollars. It
showed a gain on the day of the purchase, when nothing had moved. It also
added purchases paid in different currencies into a cost that is in no
currency at all. The portfolio's total was right, and the results of its
positions did not explain it.

## Hard requirements

A solution has to meet all six, which code and tests cite by number.

1. **The rows add up.** The results of the positions sum exactly, at full
   precision, to the portfolio's result over them in its base currency.
2. **A figure says what it is.** The page and the API say what each figure is
   and what it is not, and the currency they state is the true one.
3. **Decimals only.** Every figure is an exact decimal, the API and the MCP
   tools send it as a string, and only the display rounds.
4. **Unavailable rather than wrong.** Where a figure cannot be computed, the
   position says so with the reason and never shows a guess.
5. **No cost in two currencies.** Every cost is in one named currency by
   construction. Amounts in different currencies are never summed or compared.
6. **Held by tests.** This calculation is risk-tier, so tests with fixed
   synthetic figures in more than one currency hold it.

## Decision

### The result is split into a price return and a currency return

The main figure stays the total result (P&L) in the base currency, because
that is what happened to the owner's money. It is split into two parts:

```text
price return    = (market value - cost) x current rate
currency return = cost x current rate - amount paid
total           = price return + currency return
```

Market value and cost are in the security's currency, and the amount paid is
in the base currency. The current rate is the one that the portfolio's
valuation uses. The price return is the move of the security's own price. The
currency return is the effect of the exchange rate on the money invested, and
is exactly zero for a security in the base currency. All three percentages are
taken of the amount paid, so they add up too.

For example, ten shares are bought at 100 dollars on 2026-01-15 for 800 euros.
Later the price is 110 dollars, and a dollar is worth 0.90 euros. The price
return is 90 euros, the currency return 100 euros and the total 190 euros.

A mirrored split, which takes the price return at the rate of the purchase,
would be just as exact. The two must never be mixed.

**Rejected: the result in the security's currency alone.** It is simpler, with
one figure per position. But the currency effect would be missing from every
row, and the portfolio would need an extra line for it (requirement 1). A
position could also show a gain while the owner had lost money on it. The
chosen split loses nothing, because its price return is that same result at
the current rate.

### Each position carries two costs

A position carries its cost in the security's currency and the amount paid for
it, both without fees and taxes.

- A sale or a delivery out takes the same part of both costs, at the
  position's running average.
- A transfer between depots hands the same part of both on to the receiving
  depot.
- A stock split leaves both as they were, in the holding and in each open lot.
- Shares that came at no cost add zero to both, not an unknown cost.
- A position that was not paid for in the base currency alone has no result in
  that currency and so no split (requirement 4). Its result in the security's
  currency stays.

The cost fold, which adds these costs up booking by booking, reads no exchange
rate. It uses only what the bookings store, and the current rate enters when a
holding is read. *Why:* the rate of a trade is part of its booking (ADR-0015).

### The import stores the missing cost

When an import books a trade in its account's currency and the security has
another, it converts the amount paid into the security's currency. It uses the
euro rates stored for the day of the booking, or else the last ones before it
(ADR-0007). It never uses a later rate, because the cost would then contain a
move of the currency. The result is stored with the booking, in the settlement
fields of ADR-0015. Without a rate nothing is stored, and requirement 4
applies.

Such trades that were imported without these fields get them from a repair,
which can run again when more rates are stored. It names the bookings that it
could not complete, never overwrites a stored field, and records each change in
the audit journal.

### Every place that shows a cost follows this record

These places are the holdings, the open lots, the cost line over the
security's chart, and the API with its MCP tools. They change together, so
that no two disagree. The cost line is drawn in the security's currency, or
the page says that it is unavailable.

Open lots are matched across portfolios, so their split is in euros. The
preview of a sale splits the lots that the sale would use up in the same way,
at the exchange rate of the sale. Its gain is a gross gain and never a tax
figure (ADR-0031).

## Consequences

- A position whose cost in the security's currency is unknown shows its market
  value and no result, until that cost is stored with the booking.
- The record covers the unrealized result since the purchase. The
  time-weighted return (ADR-0010) is another measure and stays as it is.
  Splitting a result over a period needs its own definition (ADR-0051 §7).
