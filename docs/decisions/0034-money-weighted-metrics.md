---
layout: docs
title: "ADR-0034: money-weighted metrics — net invested capital, wealth multiple, and a hand-rolled XIRR next to TTWROR"
description: 'Design decision for issue #568, consolidating the 2026-07-12 design session and the owner sign-off given the same day. Exactly four transaction kinds are external flows (deposit, removal, inbound delivery, outbound delivery, plus balance_adjustment as a signed external flow); the flow classifier is parameterized by scope so the benchmark comparison (#572) can reuse it. XIRR is hand-rolled with float64 confined to the solver and Decimal everywhere else, nothing persisted. Net invested at or below zero renders "n/a", never a negative multiple, and period-scoped invested capital is shown as two labeled numbers.'
---

# ADR-0034: money-weighted metrics — net invested capital, wealth multiple, and a hand-rolled XIRR next to TTWROR

- **Status:** Accepted (owner sign-off 2026-07-12 on
  [#568](https://github.com/peshay/portfolixir/issues/568); this record
  consolidates the design-session memo and that sign-off — decision gate per
  [ADR-0026](0026-epic-batch-workflow.html))
- **Date:** 2026-08-02
- **Amended:**
  - 2026-10-02, §2's tolerance: the solver scales large flows before it
    tests it (see "Amendment (2026-10-02)" below). Adopted by the merge of
    the Sprint 18 planning PR.
  - 2026-12-24, §2's period MWR: a window under a year that had days without
    money states none, and says why (#1670; see "Amendment (2026-12-24)"
    below). Owner, 2026-12-24: the recommended option.
  - 2026-12-24, §1's flows and §3's invested capital: value that enters or
    leaves the total for want of an exchange rate counts as money put in or
    taken out (#1690; see the last amendment).

## Context

The performance surface leads with TTWROR
([ADR-0010](0010-ttwror-performance-series.html)). TTWROR is cashflow-neutral:
it answers "how did the investments perform, as if deposits and withdrawals
never happened". For a portfolio with heavy later contributions, a max-period
TTWROR reads as a wealth multiple it is not — a cumulative percentage in the
thousands can coexist with a real wealth multiple in the single digits.
Portfolio Performance shows TTWROR and IRR side by side; Portfolixir should
too, with a one-line explanation of what each answers.

Issue [#568](https://github.com/peshay/portfolixir/issues/568) asks for three
figures next to TTWROR:

- **Net invested capital** — external inflows minus outflows over the period.
- **Wealth multiple** — current value divided by net invested capital.
- **Money-weighted return (IRR/XIRR)** — per annum for the period.

The engine prerequisite is settled:
[#545](https://github.com/peshay/portfolixir/issues/545) (trade-price
re-pricing inflating long-period TTWROR) was fixed and closed on 2026-07-25,
so the metric set explains numbers that are no longer about to change.

## Decision

Owner-confirmed on 2026-07-12, recorded here verbatim in substance:

### 1. Flow definition — PP-compatible, classifier parameterized by scope

At portfolio scope, exactly **four** transaction kinds are external flows:
`deposit`, `removal`, `inbound_delivery`, `outbound_delivery` — deliveries at
full transaction value, per the Portfolio Performance manual. Everything else
is internal: dividends and interest raise performance, fees and taxes reduce
it, buys/sells and transfers between own accounts net to zero.
`balance_adjustment` is an **external signed flow** — it fabricates value with
no internal counterpart.

The classifier takes the **scope as a parameter**: at per-security scope,
buy/sell/dividend invert their roles and taxes drop out (PP semantics).
Per-security IRR itself is deferred; the parameterization exists so the
benchmark comparison ([#572](https://github.com/peshay/portfolixir/issues/572))
and a later per-security view consume the same classifier instead of forking
the flow definition.

### 2. XIRR — hand-rolled, float64 confined to the solver

Existing Elixir XIRR packages are float-based and unmaintained; the solver is
hand-rolled (on the order of a hundred lines):

- Newton's method from initial guess `0.1` with the analytic derivative,
  falling back to bracketed bisection on `(−0.999999, +10]`.
- Day-count Act/365; convergence tolerance `1e-7` (Excel-compatible);
  iteration cap ~200.
- All flows of one sign → the metric renders "n/a"; no root is invented.
- Windows shorter than one year show the **non-annualized period MWR** —
  annualizing a short window explodes the figure (a known PP complaint).

**Precision policy — the explicit exception:** `Decimal` end-to-end for
flows, net invested capital, and the wealth multiple
([ADR-0003](0003-decimal-for-money.html)); **float64 only inside the XIRR
solver**, whose result returns as a rounded `Decimal` and is never persisted.
Matching Excel and Portfolio Performance (both float64) is the correctness
criterion; a pure-Decimal exp/ln implementation is complexity for
sub-display-precision benefit. The exception is documented in the solver's
module doc and ends at the solver boundary.

### 3. Denominator semantics and honest rendering

- Net invested capital at or below zero → wealth multiple and "% on invested"
  render **"n/a"**, never a negative or infinite multiple.
- Period-scoped invested capital is shown as **two labeled numbers** —
  opening value and net period flows — not one merged figure (PP's combined
  widget confuses its own forum).
- Multi-currency: each flow converts at flow-date FX through the EUR hub
  ([ADR-0007](0007-currency-conversion-with-exchange-rates.html)); the result
  is the EUR-investor IRR including FX, and the surface says so.

### Surface copy

> TTWROR: how well the investments performed, as if deposits and withdrawals
> never happened. IRR: how well the money actually grew, including when it
> was added or removed.

Presented per the microcopy standard (impersonal, terse; explanation in the
ⓘ tooltip, not in the sightline).

## Consequences

- A flow classifier lives in the performance context, parameterized by scope,
  shared by net invested capital, XIRR, and later #572.
- The Wealth view shows net invested capital, wealth multiple, and IRR next
  to TTWROR, each with its tooltip explanation; API and MCP expose the same
  figures as strings (AGENTS.md coverage rule).
- Deterministic `Decimal` test fixtures pin: the flow classification per
  kind, the XIRR solver against Excel-verified synthetic cases, the "n/a"
  paths (net invested ≤ 0, all-same-sign flows), the short-window
  non-annualized rendering, and flow-date FX conversion.
- [ADR-0010](0010-ttwror-performance-series.html) is untouched: TTWROR keeps
  its definition; these metrics are additions beside it.
- Implementation is ledger/money-domain math and therefore **risk-tier**
  ([ADR-0026](0026-epic-batch-workflow.html)): its own small PR with real
  human review.

## Amendment (2026-10-02): the solver scales large flows before it tests its tolerance

**Why.** §2 accepts a root when `|NPV|` is below `1e-7` in absolute terms.
The solver's one float step cannot meet that once the amounts run to about
`1e8`: the closing act of Sprint 17's PR gamma measured no rate for 16 of 80
synthetic trades at about `1e8` and for 48 of 80 at about `1e9`, where a
rate exists. That PR fixed the per-trade figure only, inside
`Ledger.TradeReturn`, by scaling a trade's flows to a cost of one million
before solving (#1031). The two other callers, the portfolio and view
money-weighted return and the benchmark's IRR (both through
`IRR.for_summary/2`), still pass unscaled flows. A large portfolio in a
high-nominal currency (KRW, IDR, HUF, a large JPY book) can therefore read
"n/a" where a rate exists.

**What changes.** One sentence of §2's method:

- Before the float step, if the largest absolute cashflow exceeds
  `1,000,000`, `solve/2` multiplies every cashflow by
  `1,000,000 ÷ that largest absolute amount`, in `Decimal`. The tolerance
  `1e-7` is then tested on the scaled `NPV`. The rate is scale-free, so the
  root is the same root.
- Below that threshold nothing is scaled, so **every figure for flows up to
  a million is byte-identical by construction**, not by measurement.
- `Ledger.TradeReturn`'s own scaling is removed, because the solver now does
  it for every caller.
- `finalize/1` never returns a rate at or below `−1`: a Newton root that
  rounds to `−1.000000` returns `−0.999999`, the bisection bracket's own
  floor. This is unreachable today and becomes a stated property.

**What does not change:** Newton from `0.1`, the bisection bracket
`(−0.999999, +10]`, Act/365, the iteration cap, the six-decimal rounding, the
degenerate reasons, and the float exception's boundary. Scaling happens in
`Decimal` before the boundary; the float exception is not widened.

**Why scaling and not a relative tolerance.** A relative tolerance moves the
acceptance test for small amounts as well, so every stored fixture's
last digit would have to be re-proven. Scaling above a threshold leaves
everything under it untouched, and it is the shape of the fix the
per-trade figure already ships with (that one scales to the trade's cost;
the solver scales to its largest flow, which works for every caller).

**The identities the building story pins** (risk-tier, ADR-0036):

1. Every existing solver, walk, benchmark and trade fixture returns the same
   rate, byte for byte. A trade fixture over a million whose rate moves in
   the sixth decimal (its scale factor changes from cost-based to
   largest-flow-based) is reported as a finding, never re-baselined
   silently.
2. The synthetic trades and portfolios that read "n/a" at about `1e8` and
   `1e9` return the rate the same flows return at one millionth of the
   amounts, within the six-decimal rounding.
3. No rate is ever at or below `−1`.

The mutation check for identity 2: removing the scaling turns the test red.

## Amendment (2026-12-24): a window under a year that had days without money states no MWR

**Status:** adopted. Owner, 2026-12-24: the recommended option, (b), for
#1670. It changes the last point of §2 and leaves the rest of the record.

**The rule.** The money-weighted return (MWR) of a window shorter than a year
is null where the window held no money on more than one in twenty of its days.
Its reason, `days_without_money`, stands beside it in the read, and the page
says it in words.

- A day without money is one at whose end the scope's value is zero or below.
  The window's last day is neither asked nor counted: money that leaves on it
  was there on every day the return is worked out over.
- Up to one day in twenty does not count. The day before the first deposit of
  a year to date and the day between a sale and the next purchase take no
  figure from a window in which the money was there. The share is what counts
  and not the day: one day without money stretches the return of a window of
  355 days from 10.0 % to 10.03 %, that of a window of two days from 10 % to
  21 %. At the limit it reads 10.6 % for 10 %.
- A window is shorter than a year as the pages read it: fewer than 365 days,
  the first and the last one counted.
- #1647 withholds the MWR for the same reason where the yearly rate lies
  beyond the solver's range, in a window of any length. There the same share
  is allowed now, where a single day without money was enough.

**The example** (synthetic). A view's money comes in three days before the end
of a year to date: 1,000.00 on 19 December stand at 1,010.00 on the 22nd. The
result is 10.00 and the TTWROR 1.0 %.

- Before, the MWR beside them read +224.6 %.
- Now it is null: the window held no money on 352 of the 355 days before its
  last.

**The benchmark comparison** (ADR-0046) asks each side about its own money:
the portfolio about its value, the replayed plan about what its units are
worth at the end of the day.

- A portfolio that lost everything leaves the plan its MWR. 1,000.00 paid in
  on 1 January are gone in a fee on the 4th: the plan at 2 % a year still
  holds them and reads 0.49 % on 1 April. The portfolio has no MWR because
  nothing came back, the solver's own case.
- Where the portfolio has none for days without money, the plan has none
  either. The same payment took the plan's money out, and what is left is the
  difference between the two: 200.00 where 1,000.00 fell to 800.00 and were
  paid out. Its rate would be stretched over the empty days as well.
- A comparison that covers no day has no MWR on either side, and says
  `too_few_cashflows`.

**Why.** §2 shows a short window's own rate because annualizing it explodes
the figure. The MWR is the yearly rate compounded over every day of the
window, the days without money among them. Three days at 1 % are 235.6 % a
year, and over 355 days that is the same explosion under the other name, a
return nobody made. The result and the TTWROR beside it say what the three
days made.

**Not taken:** (a), compounding over the days with money alone. The MWR would
have a second meaning, and two windows of one portfolio would no longer
compare. (c), keeping the figure and calling it stretched in the basis. It
would stay on the page where it says nothing.

**What does not change.** Every IRR. The MWR of a window that held money
throughout. A window of a year or more: the pages show its IRR, and its MWR in
the read is worked out as before, apart from the share that #1647's case is
now allowed. The return of a single trade, which has its own rule. Nothing is
stored, so nothing is rewritten.

**A limit.** The rule asks whether money was there, not how much. A window
that held 5.00 until 1,000.00 came in three days before its end keeps its
stretched MWR.

## Amendment (2026-12-24): value that enters without an exchange rate is money put in (#1690)

[ADR-0010](0010-ttwror-performance-series.html)'s amendment of the same day
says which value enters or leaves the total because a currency has no exchange
rate yet, and on which day.

1. **IRR and MWR** read what enters as money put in on that day and what leaves
   as money taken out. The external flows of §1 stay the four kinds, and the
   net external flows stay as booked.
2. **The invested capital** is the opening value plus the net external flows
   plus what entered less what left (`unrated_value`). The wealth multiple is
   the end value divided by it. The page names the third number beside the two
   of §3 where it is not zero.

**Why.** Each of these figures says what became of the money that was there.
1,000.00 EUR and 2,000.00 CHF paid in, the franc first rated two weeks later at
1.25 EUR, end at 3,500.00 EUR with nothing earned. Without the rule they read a
multiple of ×3.5 beside a TTWROR of 0 %.

## Amendment (2026-12-25): a period that opens below zero opens with money received (#1710)

Decided on 2026-12-25 under the owner's standing word to take the recommended
option, here the repair #1710 recommends. The paragraph on days without money
was added while building it.

**What was wrong.** An opening value above zero is the first money put in. One
below zero was left out of the cash flows. A period that opened with an overdraft
of 900.00, was paid 1,792.20 on its first day, 538.70 two days later and 810.00
the day after, its last, and ended at 2,661.92 made 421.02. Its MWR read -24.1 %.

**The rule.** An opening value below zero is money received on the first day, as
one above zero is money put in. The period reads +40.0 %.

**Days without money.** A period that opens below zero has no IRR either where
more than one in twenty of its days before the last ended without money, and no
MWR, whatever its length. *Why:* the rate of those days is the rate of the debt.
An overdraft of 900.00 that interest takes to 950.00 in a year lost 50.00 and
would read +5.6 %.

The benchmark's plan opens with the same value and is asked about its own days.
The invested capital counted such an opening value before, and stays.

## References

- Issue [#568](https://github.com/peshay/portfolixir/issues/568) — problem
  statement, design-session memo, and owner sign-off (2026-07-12)
- `_bmad-output/planning-artifacts/design-session-results-2026-07-12.md`,
  Session B — the underlying research memo
- [#572](https://github.com/peshay/portfolixir/issues/572) — benchmark
  comparison, the second consumer of the flow classifier
- [#545](https://github.com/peshay/portfolixir/issues/545) — the sequencing
  prerequisite, closed 2026-07-25
- [ADR-0003](0003-decimal-for-money.html), [ADR-0007](0007-currency-conversion-with-exchange-rates.html),
  [ADR-0010](0010-ttwror-performance-series.html),
  [ADR-0026](0026-epic-batch-workflow.html)
