---
layout: docs
title: "ADR-0052: bond master data in dedicated columns, read with display-only metrics"
description: "A bond's coupon, payment frequency, maturity, issue date and denomination are typed, optional columns. Its nominal, remaining term and yields are computed at every read and only displayed. A security whose quotes contradict its bookings is named, and nothing is converted."
---

# ADR-0052: bond master data in dedicated columns, read with display-only metrics

- **Status:** Accepted: a story-level decision, recorded by #330's story
  (Sprint 18 PR γ, U7, as rescoped by the Sprint 17 plan's D-13) and
  adopted by the merge of Sprint 18's PR γ (#1054). Not risk-tier: nothing
  here changes how a position is valued.
- **Date:** 2026-10-03, with notes of 2026-10-06, 2026-10-09 and 2026-11-12
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0052-bond-master-data-in-dedicated-columns.md)

## Context

A bond imported from a Portfolio Performance export had no coupon, maturity or
denomination. The question was whether this master data gets columns of its own
or goes into `attributes`, the free-form map of every security.

How a bond is valued was settled before. The export books the quantity of a
percent-quoted bond as a hundredth of its face amount, so quantity × quote is
already the market value. So no field has to say how a quote is meant.

## Decision

### 1. Six typed columns, none of them required

The coupon, its payment frequency, the maturity, the issue date, the
denomination and its currency are optional, typed columns of a security. A value
that no bond can have is refused on its own field. The coupon is a percentage of
the face amount per year, from 0 to 100, both ends allowed. *Why:* a column is
checked on every write, and a list can later filter and sort by it. The map
takes any key from any writer, so a read could meet a value that nobody checked.
A schema inside the map was rejected too, because it gives neither.

The values are kept when the asset class changes, but they are read only while
the security counts as a bond. It does when its class, set or inferred, is
`bond` or `government_bond`, **or** when it has no asset class as shown, neither
set nor inferred, and carries a maturity date or a coupon rate, under a name the
inference does not read as a structured product's. *Why:* a bond whose class
nobody has set would otherwise escape the guard of §4. A wider rule would name
an unclassed share that rose twentyfold, or a certificate whose expiry is stored
as a maturity date.

### 2. One unit is a hundredth of the face amount

The nominal held is quantity × 100. It is in the currency of the denomination,
and in the security's only when none is set. The screen and the API both say so.

### 3. The figures are computed at every read and only displayed

Each states its computation basis, and none is stored.

- **Remaining term:** calendar days from today to the maturity, in years of
  365 days.
- **Current yield:** coupon ÷ price.
- **Yield to maturity:** the linear approximation (coupon + (100 − price) ÷
  remaining years) ÷ price, without compounding.

The price is the one the valuation uses (ADR-0010). The yields are ratios,
rounded to six places. Accrued interest, fees and taxes are left out. A matured
bond has no yield, and where an input is missing, the answer names it.

A bond also has no yield while its price comes from one of its own bookings and
is at most 5, which is 100 ÷ 20, the lower end of the first range in §4. *Why:*
a booking that recorded the nominal as the quantity has such a price. It is not
a percentage of the face amount, and without a quote the guard of §4 cannot name
it. A stored quote is used at any level.

### 4. The two-scales guard names, and converts nothing

The guard `two_scales` compares a bond's latest stored quote with the price per
unit of its buys and its priced inbound deliveries. It names two cases, and both
ends of each range count:

- **Forward:** the quote is 20 to 500 times a booked price, so near 100 beside
  a booking near 1. The export then booked the nominal as the quantity. Every
  money figure of the bond is a hundred times too high, and the time-weighted
  return does not show it.
- **Reverse:** the quote is near 1 beside a booking near 100, so it is not a
  percentage of the face amount. A bond whose latest stored quote is 1/500 to
  1/20 of a booked price per unit counts a hundred times too low in every total.
  The quote itself must be on the unit scale, at most 5 as in §3. *Why:* a quote
  of 98.5 beside a booking at 4,925 is in the range too, but there the quote is
  right and the denomination was booked per piece.

Where a bond has bookings in both ranges, the forward case is reported. Both
cases are shown as a problem. The first is corrected in the bookings, the second
in the stored quotes. The set is **catalog-wide on purpose**: a bond that was
sold out, was retired or serves as a benchmark stays in it. *Why:* its past
values and its realized result stay wrong until the correction is made.

### 5. A quote that contradicts a booking is named in any asset class

**`implausible_quote`.** For each buy, sell and priced inbound delivery, this
guard takes the stored quote of the booking's date or, where that date has none,
the latest within 7 days before it. The security is named when that quote falls
outside [1/2, 2] of the price booked per unit, so below half of it or above
twice. A booking at a price of 0, or without a quote in that window, is not
compared. This finds a ticker mapped to another listing, pence taken for pounds
or a mistyped price. A share that rose twentyfold since is not named, because
each booking is compared with the quote of its own time.

As in §4, nothing is converted, and the finding is shown as a problem. *Why:*
the booked price and the quote are two stored facts about one day, and one of
them is wrong.

- **One basis.** Both prices are read in the security's currency and on the
  split basis of the booking's date (ADR-0028 §2). So a recorded split is not
  named. An unrecorded one is, and the remedy is to record it.
- **No double count.** A security `two_scales` names is not counted again,
  because that finding names the cause more precisely. A bond of a 1,000
  denomination booked per piece beside percent quotes is outside both ranges of
  §4, so it is named here.
- **Whom it covers.** The guard applies to every security with a priced booking,
  **held or not**, but the set leaves out a benchmark, and a retired security
  unless it is held. *Why:* the quotes of a sold security still feed the
  snapshot comparison, the hindsight on its sale (ADR-0057) and the returns over
  its holding period. The Overview and Wealth count only the held ones.

## Consequences

- The database has no constraint on the columns, so no stored row can stop an
  upgrade.
- A bond without a class and master data, under a name the inference does not
  recognize, still escapes the guard of §4.
- The refusal of a yield (§3) and the guard of §4 can be wrong. Both rules read
  a price, not the intent behind it, and each has a known false positive. A
  distressed bond legitimately booked at about 3 % of par and quoted at 65 is
  named as priced on two scales. Before its first quote, its own trade price is
  at most 5, so both yields read *not computable*. A bond booked near par and
  quoted at under 5 % of it is named in reverse. No threshold prevents this,
  because only the broker's statement tells such a bond from a wrong booking.
  Nothing is converted, so a wrong finding costs one check of that statement.

What was put off:

- **A quotation type**, the field that says how a quote is meant: an export that
  is proven to book the face amount itself as the quantity reopens it.
- **A coupon schedule, accrued interest, an exact yield, yield curves and
  automatic sourcing of master data** are out of scope.
- **Naming the finding of §5 beside the returns and comparisons** it makes wrong
  is a later step.

## Notes

> **Note 2026-10-06 (#1068, Sprint 19 plan D-15):** the merge of the Sprint
> 19 planning PR adopted D-15, which reverses two statements of the
> Consequences above, as they were first signed. The reverse case is named
> (§4), and a bond without a class can count as one (§1). With it, the
> Overview's data-quality line now counts the bonds priced on two scales. The
> note also said of the reverse case: "The security's own Overview does not
> name it yet (#1112)". It names it now.

> **Note 2026-10-09 (#1101, Sprint 20 plan D-7):** the guard of §5 was added:
> what is added sits beside §4 and, like it, names and converts nothing.

> **Note 2026-11-12 (#1414, Sprint 29 D1):** the guard of §5, first for held
> securities only, was widened to sold ones.
