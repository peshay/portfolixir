---
layout: docs
title: "ADR-0010: Daily valuation series and TTWROR"
description: The portfolio is valued on every day, external money and value without an exchange rate are neutralized, and the daily returns are chained into the true time-weighted return. One rule gives a security's price on a day. A new booked price of a security without quotes is not return.
---

# ADR-0010: Daily valuation series and TTWROR

- **Status:** Accepted
- **Date:** 2026-06-09
- **Amended:** 2026-06-10, 2026-06-13, 2026-07-24, 2026-09-15, 2026-12-03
  (twice), 2026-12-24 and 2026-12-25, each folded into its section.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/0ec6b4ceccd26c421be36aa92b70d6f0b6ee220a/docs/decisions/0010-ttwror-performance-series.md)

## Context

Portfolixir could value a portfolio today, but not say how it had performed.
Operators know the true time-weighted rate of return (TTWROR) from Portfolio
Performance: the return of the investments themselves, whatever the timing of
deposits and withdrawals. The figure must be reproducible from the stored
records (ADR-0004). In imported histories some securities have no quotes, some
dates are mistyped, some quote feeds stop and some exchange rates begin late.
Each of these can produce a return that no market ever made.

## Decision

### 1. Every day is valued, and the daily returns are chained

The portfolio is valued on every day from its first booking to today. This
calculation is called the walk. A day's value is the positions at that day's
price (§3) plus cash, converted at the newest exchange rate up to that day.

    r_d = (V_d + out_d + L_d) / (V_{d−1} + in_d + B_d + E_d) − 1
    TTWROR = ∏(1 + r_d) − 1

`V` is the value at the end of the day. `in` and `out` are the day's external
money (§2), `B` is its basis step (§4), and `E` and `L` are what enters and
leaves for want of an exchange rate (§5). Rounding is left to the display.

- **No return base.** A day whose divisor is zero or negative adds no return.
  Neither does a day that opens below zero (V_{d−1} + B_d + E_d < 0), whatever
  comes in on it. *Why:* what comes in pays the debt first, and what is left of
  it does not measure what was at work. A day that opens at zero keeps its
  return, as the first day does.
- **No price or no exchange rate.** The walk counts a position without a price,
  and a position or cash without an exchange rate, as zero. The valuation of
  today names them as unvalued. A deposit, a removal or a delivery whose own
  amount has no price or no rate is external money of zero. Neither the first
  price (§4) nor the first exchange rate (§5) makes a return.
- **Implausible dates.** A booking dated before 1970 counts on the day of the
  first booking dated 1970 or later, and its own date is reported. *Why:* one
  mistyped year would make the walk cross centuries of empty days. The
  importers refuse a row dated before 1900 or after the last day the ledger
  accepts. One from 1900 to 1969 can be true, so it is imported and then
  reported.

### 2. What is external, at what value, and when it counts

Deposits, removals and security deliveries in and out are external. So is the
jump that a stated cash balance makes (ADR-0009), because no other booking
records that money. Dividends, interest, fees and taxes are part of the return.
Buys, sells and transfers between own accounts or depots only move money inside
the portfolio. In a view, what crosses its edge is external as well (ADR-0019).

A delivery carrying a booked price is valued at that price, also when it is 0.
One without is valued at the day's price. *Why:* a failed holding is usually
booked out by a delivery. At the last old quote its total loss would look like
a withdrawal.

**Money that comes in counts at the start of the day, money that goes out at
its end,** as Portfolio Performance does it
([its manual](https://help.portfolio-performance.info/en/concepts/performance/time-weighted/)).
*Why:* money that leaves was there until it left. In a view of a depot without
its cash account a sale is such money, and shares sold a tenth below their last
price read −10 % there, as in the whole portfolio, and not −100 %.

**The two are netted first:**

    in_d = max(0, I_d − H_d)        out_d = in_d − (I_d − O_d)

`I` is all that comes in on the day, `O` all that goes out, and `H` what goes
out except for units that came in the same day. *Why:* money that a sale
releases and a purchase spends on one day was at work once. Counted twice, it
would thin the return. But a sale of units bought the same day cannot have paid
for their purchase. These units are, for each depot and security, those that go
out beyond what was held when the day began, at most as many as came in, at
their share of what goes out. Units bought with the figure's own cash came in
as well. Two depots between which the security moved that day count as one.

`E` and `L` are not netted with them, because what they stand for was there
when the day began or is still there at its end.

### 3. One rule for the price of a security on a day

The valuation of today and each day of the walk take the price from one
function. *Why:* with two rules, the wealth total and the walk's last value
differed.

The newest observation dated on or before the day wins, and on one day a close
wins over a booking's price. These are the observations:

- **A stored close above 0.**
- **The price of a buy or a sell.** *Why:* without it, buying a security that
  has no quotes would look like a total loss.
- **The price of a delivery,** but only if nothing has priced the security
  before, or if the security is marked as retired and has no later close (§4).
  *Why:* the units would otherwise be worth nothing and look like a loss. In
  every other case a delivery changes no price.

A buy or an inbound delivery at 0 is no price, because it says what the units
cost and not what they are worth. A sell or an outbound delivery at 0 is one,
because a write-off says that the security is worth nothing. A close, an
exchange rate or a split dated after today changes nothing today.

A position valued at a booking's price is marked and counted, never silent. An
old close stays the price, but the valuation states the date of every price and
counts the held positions whose quote is stale, except securities marked as
retired. *Why:* this tells the operator which securities to mark (§4).

**Whose bookings count.** The valuation takes booked prices from the whole
instance, the walk only from the portfolio it walks. Which of the two both
should read is the owner's decision, put off until a second portfolio matters.

### 4. A new booked price of an unquoted security is a basis step, not return

A security without quotes stays at its last booked price until another booking
sets a new one. The whole position then changes its value, although no market
was observed. This change is the basis step `B`. It is neutralized like
external money, because such steps would multiply over the years to a return of
thousands of percent.

- **Which securities.** Only one that has no quote from an earlier day. Its
  first quote ever is a basis step too. *Why:* it would otherwise turn years of
  drift into the return of one day. After that, booked prices that fill a gap
  in the quotes are return.
- **Retired securities.** If a security is marked as retired and no newer quote
  exists, its old quote is no measurement, and a booked price after it makes a
  basis step. A newer quote ends this, also for the bookings between the two
  quotes. The operator's mark decides, never a number of days.
- **Which units.** The step covers the units held at the end of the day and the
  units delivered out that day without a booked price. For each of them it is
  the day's price less the price the unit was carried or acquired at. For units
  sold, that difference is return, because it became real money. A delivery
  with a booked price is treated like a buy or a sell at that price, so a total
  loss booked out at 0 is return.
- **Several bookings on one day.** Units that leave are taken first from those
  acquired last, so what a day buys and sells again cancels out.
- **Currency.** The step is converted at the previous day's exchange rates,
  because it restates that day's value. A currency move of the same day thus
  stays return. For units bought on the day their currency gets its first rate,
  that day's rate is used. Units held before it make no step, they enter (§5).
- **Splits.** A split alone makes no basis step. It rescales price and quantity
  before the day's other bookings (ADR-0028).
- **Money figures.** The step enters only the chained return. Values, external
  flows and the gain in money stay as booked, or the gain would understate what
  a sale really earned.

### 5. What has no exchange rate stands outside the return

Money in a currency without a rate to the base currency counts zero until the
first rate comes. The border between the currencies with a rate and those
without one is an edge of the return, as a view's edge is (ADR-0019). What
crosses it is neither a gain nor a loss. *Why:* the missing rate is a gap in
the stored data, and nobody earned or lost anything on the day it ends.

- **The first rate.** All that is held in the currency, shares and cash, enters
  (`E`) at that day's price and rate, and its return starts there. A later gap
  in the rates is no such case, because the last rate is carried over it.
- **A booking across the border.** A trade, a transfer or a delivery with one
  side in a currency without a rate enters or leaves at the value it was booked
  at. The fees and taxes of a trade stay in the return.
- **A share whose price comes to be stated** in a currency without a rate
  leaves (`L`) at its value of the day before.
- **A dividend, interest, a fee or a tax** crosses nothing. It is return.

The values and the external flows stay as booked, so the gain in money contains
what entered less what left. This amount is stated beside it as
`unrated_value`, and the contribution analysis gives it a line of its own
(ADR-0051 §3). The money-weighted figures and the benchmark comparison read it
as money put in or taken out (ADR-0034, ADR-0046).

Correcting only a day on which the first rate meets a price step was rejected,
because beside other money what enters would still read as a gain.

### 6. Known residuals

These effects follow from the rules above and are accepted.

- If a quote feed has stopped and nobody has marked the security as retired,
  new booked prices count as return.
- On the day of a security's first quote, the change on units bought that same
  day is neutralized too, because it cannot be told from the drift before.
- A partial write-off and a full one report different percentages, because the
  units kept only get a basis step.
- If a security without quotes is bought and sold on one day, the order in
  which the bookings were recorded decides what is return.
- Money that buys, sells and buys again on one day stands in the day's base
  more than once, so a loss on it reads smaller.
- Money paid in, traded and paid out again on one day is netted, so its result
  is measured against what else the portfolio holds.
- What a share in a currency without a rate gains before the first rate is in
  no return. It is in `unrated_value`.

### 7. Periods and the money-weighted return

A period chains only its own days, from the value just before it. The periods
are the year to date, the last one, three or five years counted back from
today, everything, one calendar year, and a chosen range.

The money-weighted return (IRR), one yearly rate, uses the same series and the
same external money, and counts the start value as paid in and the end value as
taken out. ADR-0034 decides its method, the one step in it that uses floats,
and when there is no rate. The answer is then empty and never an error.

## Consequences

- A portfolio without any quotes can show a TTWROR near 0 % beside a large gain
  in money and a large IRR. No market return was observed, but the cash from
  its sales is there. Loading quotes is the remedy.
- Every figure built on the daily return follows these rules: the return bands
  of the stacked chart, the risk metrics and the comparison with a depot
  snapshot (ADR-0027). Only a band adds no return on a day it opens at zero.
- The series is derived from the ledger and never kept as a running total.
  Results may be stored under ADR-0039. A change to §1 to §5 then needs a new
  computation version, or old results would still be served.

## Amendments

- **2026-06-10:** prices from own bookings (§3), implausible dates and days
  without a return base (§1).
- **2026-06-13:** the money-weighted return on the same series (§7).
- **2026-07-24:** a trade-price basis step is not return, and neither is the
  first quote ever (§4).
- **2026-09-15:** a delivery's booked price is its value (§2) and may price a
  security that has no other price (§3). The old quote of a retired security is
  no measurement (§4).
- **2026-12-03:** (1) one function gives the price; (2) only the valuation's
  figures moved; (3) whose bookings give a price stays open; (4) a stale close
  still counts as stale (all §3).
- **2026-12-03, part 2:** (1) and (2) which bookings at 0 are a price (§3); (3)
  a delivery at 0 still enters the external money at 0 (§2); (4) the walk's
  past values moved only for a position still held after such a booking.
- **2026-12-24** (#1690), what has no exchange rate stands outside the return
  (§5): (1) what enters counts at the start of the day, what leaves at its end;
  (2) the first rate; (3) a booking across the border; (4) a share repriced
  without a rate; (5) income and costs cross nothing; (6) a later gap; (7) a
  deposit without a rate (§1).
- **2026-12-25** (#1706, #1710): what comes in counts at the start of the day
  and what goes out at its end (§2). A day that opens below zero has no return
  (§1).
