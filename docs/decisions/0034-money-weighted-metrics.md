---
layout: docs
title: "ADR-0034: money-weighted metrics — net invested capital, wealth multiple, and a hand-rolled XIRR next to TTWROR"
description: "Invested capital, the wealth multiple and the money-weighted return stand beside the time-weighted return. Deposits, removals, deliveries and balance adjustments are external flows. Floats stay inside one solver. A window under a year is never annualized, and no rate is invented."
---

# ADR-0034: money-weighted metrics — net invested capital, wealth multiple, and a hand-rolled XIRR next to TTWROR

- **Status:** Accepted on 2026-07-12, recorded on 2026-08-02
- **Amended:** 2026-10-02, 2026-12-24 (twice) and 2026-12-25, each folded into
  its section.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/0ec6b4ceccd26c421be36aa92b70d6f0b6ee220a/docs/decisions/0034-money-weighted-metrics.md)

## Context

The time-weighted return (TTWROR, ADR-0010) says how the investments performed,
as if deposits and withdrawals had never happened. If most of the money came
late, it is easily misread as the growth of that money: a TTWROR in the
thousands of percent can stand beside a portfolio worth only a few times what
was paid in. Portfolio Performance shows a second figure beside it, the
internal rate of return (IRR, or XIRR for irregular dates). This yearly rate
counts when money came and went.

## Decision

Three figures stand beside TTWROR: the net invested capital, the wealth
multiple and the money-weighted return. TTWROR keeps its definition. The page
explains what TTWROR and the money-weighted return each answer. The API and the
MCP companion give the figures as decimal strings and say why a rate is
missing.

### 1. Flow definition: as in Portfolio Performance, with the scope as a parameter

Exactly four transaction kinds bring money or securities into a portfolio or
out of it, and are its external flows: `deposit`, `removal`, `inbound_delivery`
and `outbound_delivery`. A delivery counts with its full transaction value. A
`balance_adjustment` counts as an external flow too, with its sign, because no
other booking balances the value it adds or removes.

Everything else is internal. Dividends and interest raise the return, and fees
and taxes lower it. Buys, sells and transfers between the operator's own
accounts net to zero. For a single view, value that crosses the view's edge is
a flow as well (ADR-0019).

**Value without an exchange rate.** What enters the total with a currency's
first rate counts as money put in on that day, and what leaves the total for
want of a rate as money taken out (ADR-0010 §5). It is no external flow, and
those stay as booked. *Why:* each figure here says what became of the money
that was there. Otherwise a portfolio that earned nothing would show a gain on
the day a rate appears.

**An opening value below zero,** such as an overdraft, is money received on the
first day, as one above zero is money put in. *Why:* left out, a period that
made a gain could show a loss.

The classification exists once, takes the scope as a parameter and also serves
the benchmark comparison (ADR-0046). *Why:* every figure then reads the same
flows, and none brings a definition of its own.

**Put off: the return of a single security.** There, buys, sells and dividends
would turn from internal into external flows, and taxes would drop out, as in
Portfolio Performance. This scope is not built, and no condition is set that
reopens it. If it comes, it uses this classification and not a second one.

### 2. XIRR: hand-rolled, with float64 only inside the solver

**The solver is our own.** *Why:* the existing Elixir packages for XIRR are
float-based and not maintained. It uses Newton's method from a guess of 10 %,
and if that fails, bisection between −99.9999 % and 1,000 %. A year has 365
days (Act/365).

**One exception to `Decimal`** (ADR-0003). Flows, invested capital and the
wealth multiple are `Decimal` throughout. Only the solver computes in float64.
Its result comes back as a `Decimal` rounded to six places and is never stored.
*Why:* the solver is correct when it matches Excel and Portfolio Performance,
which both use float64. Pure `Decimal` would be more complex and only improve
digits that are never shown.

**No rate is invented.** If all flows have the same sign, or the solver finds
no rate, none is given. A yearly rate above 100,000 % is not given either. No
rate is ever at or below −1, a loss of 100 %. One that rounds there reads
−0.999999.

**Large flows are scaled first.** If the largest flow is above one million, all
flows are multiplied, in `Decimal`, so that the largest is one million. Up to
that amount nothing is scaled. *Why:* the solver's tolerance is an absolute
amount, `1e-7` to agree with Excel, which floats cannot reach for very large
flows, and scaling does not change the rate. A relative tolerance was rejected,
because it could also move the figures of small portfolios.

**A window shorter than a year is not annualized.** It shows the money-weighted
return of the period itself (MWR) instead of the IRR. Shorter than a year means
fewer than 365 days, the first and the last one counted. *Why:* a few good
days, stretched to a year, give an absurd rate. For the same reason, a closed
trade held for under 365 days has no yearly return.

**No MWR over days without money.** In a window shorter than a year, the MWR is
null when the window held no money on more than one in twenty of its days.

- A day without money is one at whose end the value is zero or below. Here the
  window's last day counts neither as an empty day nor as a day of the window,
  because money that leaves on it was there on every day that the return
  covers.
- The reason, `days_without_money`, stands beside the empty figure, and the
  page says it in words.
- Where the yearly rate lies beyond the solver's range, above 100,000 % or
  below −99.9999 %, a window can still have an MWR. The same limit applies to
  it there, however long the window is.
- The rule takes no IRR away, with one exception. A window of any length that
  opens below zero and has that many days without money has neither figure.
  *Why:* the rate of those days is the rate of the debt. An overdraft that only
  grows by its interest would read as a gain.
- The yearly return of a single trade is not affected.

*Why:* the MWR is the yearly rate compounded over every day of the window. If
the money came in three days before the end, the rate of those days would be
stretched over the empty ones and show a return that nobody made. The result
and the TTWROR beside it say what those days made. *Why a share of the days:*
one empty day hardly changes the return of a window of 355 days, but it doubles
that of a window of two. *Why one in twenty:* the day before the year's first
deposit, or a day between a sale and the next purchase, must not take the
figure away. Counting only the days with money was rejected, because two
windows of one portfolio would no longer compare. So was keeping the stretched
figure with a note, because it says nothing.

**In the benchmark comparison** (ADR-0046) each side is asked about its own
money, so a portfolio that lost everything leaves the benchmark's plan its MWR.
Where the portfolio has none for days without money, the plan has none either.
*Why:* the same payment took the plan's money out, and what is left in it is
only the difference between the two. A comparison that covers no day has no MWR
on either side.

### 3. The denominator, and when a figure reads "n/a"

- **Net invested capital** is the value at the start of the period plus the net
  external flows, plus what entered less what left for want of an exchange rate
  (§1). It is shown as these labeled numbers, the third only where it is not
  zero. *Why:* a single merged figure confuses the users of Portfolio
  Performance.
- **The wealth multiple** is the value at the end of the period divided by the
  net invested capital. It is never a negative or infinite number: if that
  capital is zero or below, or the value at the end is below zero, it reads
  "n/a". The same holds for a gain in percent of the invested capital, which is
  not built.
- **Several currencies:** Each flow is converted through EUR at the exchange
  rate of its own day (ADR-0007). The money-weighted return is therefore that
  of an investor who counts in euros, with all currency moves included, and the
  surface says so.

## Consequences

- The rule on days without money asks whether money was there, not how much. A
  window that held a tiny amount until a large deposit came in near its end
  still shows a stretched MWR.

## Amendments

- **2026-10-02:** the solver scales all flows, for every caller, when the
  largest is above one million, and no rate is at or below −1 (§2).
- **2026-12-24:** the MWR is null when more than one day in twenty held no
  money, and the reason stands beside it (§2).
- **2026-12-24** (#1690): (1) value that enters or leaves for want of an
  exchange rate counts as money put in or taken out (§1); (2) it is part of the
  invested capital and so of the wealth multiple (§3).
- **2026-12-25** (#1710): an opening value below zero is money received (§1).
  Such a period with too many days without money has no IRR either (§2).
