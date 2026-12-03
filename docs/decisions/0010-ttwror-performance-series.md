---
layout: docs
title: "ADR-0010: Daily valuation series and TTWROR"
description: Decision to derive a daily portfolio valuation series on read and compute the true time-weighted rate of return the Portfolio Performance way.
---

# ADR-0010: Daily valuation series and TTWROR

- **Status:** Accepted
- **Date:** 2026-06-09

## Context

Portfolixir values the portfolio **now** ([valuation](0007-currency-conversion-with-exchange-rates.html))
but says nothing about how it performed. The figure operators actually use for
that — and the one Portfolio Performance leads with — is the **true
time-weighted rate of return (TTWROR)**: the return of the investments
themselves, with deposits and withdrawals neutralised, so it does not reward or
punish the timing of putting money in. Without it, judging performance still
requires opening Portfolio Performance.

Constraints that apply:

- Derived figures stay reproducible from stored data on read, never persisted
  as running totals ([ADR-0004](0004-holdings-derived-from-transactions.html)).
- Money, rates and returns are `Decimal` ([ADR-0003](0003-decimal-for-money.html));
  rounding is a display concern.
- Multi-currency values convert through the EUR-hub rates
  ([ADR-0007](0007-currency-conversion-with-exchange-rates.html)).
- The MCP companion stays a thin wrapper over `/api/v1`
  ([ADR-0002](0002-thin-mcp-over-json-api.html)).

## Decision

Derive a **daily valuation series** on read and chain **daily returns**
geometrically, the way Portfolio Performance computes TTWROR.

- From the first transaction to the end date, each day's portfolio value is
  positions (quote close on or before the day, converted at that day's rates)
  plus cash, in the base currency.
- Each day's **external flow** is neutralised: deposits and removals, security
  deliveries in and out (valued at their booked price when the delivery
  carries one, else at that day's quote — amendment of 2026-09-15), and the
  residual jump of a cash **balance snapshot**
  ([ADR-0009](0009-cash-as-balance-snapshots.html))
  — stating a balance is money appearing or leaving outside the recorded
  bookings. Dividends, interest, fees and taxes are **internal** (they are
  return); buys, sells, cash transfers and security transfers only move money
  inside the portfolio.
- Daily return and chaining, with flows at the start of the day:

      r_d = V_d / (V_{d−1} + F_d) − 1        TTWROR = ∏(1 + r_d) − 1

  A day with nothing invested contributes no return.
- **Periods**: `ytd`, `1y`, `3y`, `5y`, `max`. A period chains only its own
  days, starting from the value just before the period.
- Surfaces: `GET /api/v1/portfolios/:id/performance` (period and optional
  daily series) and the MCP tool `portfolixir.portfolios.performance`.

## Consequences

- Performance is finally readable from Portfolixir itself, period by period,
  consistent with the Portfolio Performance figure operators already know.
- The series is recomputed on read — auditable and always in sync with the
  ledger, at the cost of walking every day since the first transaction. For a
  personal portfolio this is cheap; a cache can come later without changing
  the contract.
- Accepted trade-offs: a security with no usable quote or rate path
  contributes zero value until one exists, and the later jump counts as
  return; deliveries without a quote enter as zero-valued flows. Both mirror
  how the live valuation treats unpriceable positions.
- The money-weighted return (IRR), which PP shows next to TTWROR, is a natural
  follow-up on the same series and stays out of scope here.

## Amendment (2026-06-10): real-world import hardening

Validating the page against a real-world Portfolio Performance export (several
thousand bookings over many years) surfaced three failure modes; the engine now guards
against all three without changing the method:

- **Trade-price fallback.** A security with no quote was valued at zero, so
  every buy looked like instant value destruction and the chained TTWROR
  exploded to absurd values. A buy or sell *is* a price observation — exactly
  how Portfolio Performance seeds prices from bookings — so the engine (and
  the live valuation) now price quoteless securities at the latest own trade
  price. A quote wins over a trade on the same day; positions valued this way
  are flagged (`price_source: :trade`) and counted, never silent.
- **Implausible dates.** One booking whose year had lost a digit (`02xx`
  instead of `20xx`) made the daily walk span hundreds of thousands of days. Bookings dated before 1970 are now
  applied on the first plausible day and reported as `suspect_dates`; the
  importers additionally reject such rows per-row with a clear message, so
  the fix happens in the source and re-import stays idempotent.
- **Zero-or-negative return base.** `r_d` is only chained when
  `V_{d−1} + F_d > 0`; otherwise the day contributes no return instead of
  dividing by a meaningless base.

Performance work in the same change, contract untouched: the expensive daily
walk (`analysis/2`) is computed once and every period is a pure `summarise/2`
over it; quotes, own trade prices and FX-rate series are preloaded so the walk
issues no per-day queries.

## Amendment (2026-06-13): money-weighted return (IRR)

The IRR follow-up noted above is now implemented on the same series, additive
to the contract. `summarise/2` carries an `irr` field next to `ttwror`: the
single annualised rate solving `NPV(r) = Σ cf/(1+r)^(days/365) = 0` over the
period's dated external flows plus the terminal value, with the initial value
as the first outflow (the cashflow signs follow the series `flow` convention,
where a positive `flow` is money entering the portfolio, i.e. an investor
contribution / negative cashflow). It is surfaced on the performance endpoint,
the MCP tool and the Portfolio page next to TTWROR.

The root-find uses **bisection** on a bracket that must show a sign change of
`NPV`; it is derivative-free and deterministic. Fractional exponentiation is
impractical in pure `Decimal`, so the solver converts the cashflow amounts to
floats **only at its numeric boundary** and returns the rate as a `Decimal`
rounded to six places. This does not violate the Decimal rule (ADR-0003): the
IRR is a derived, displayed ratio, not a persisted financial value, and the
cashflows themselves stay `Decimal`. Degenerate inputs — fewer than two flows,
all flows the same sign, no sign change across the bracket, or non-convergence
within the iteration budget — return `nil` (`null` over the API), never an
error.

## Amendment (2026-07-24): trade-price basis steps are not return

Issue #545. Portfolios holding securities **without quote history** produced an
absurd `max` TTWROR — thousands of percent with no real market move.

A position with no quotes is valued at its own **last trade price**
(`Ledger.latest_trade_prices`). It then sits flat between trades, and on the day
a new trade sets a different price the **entire previously-held quantity
re-prices at once**. Because a buy or a sell is an internal cash↔security move,
that day's external flow is zero, so the formula above scored the whole
re-pricing as a one-day market return — and over a long history those steps
compound geometrically. A synthetic four-year fixture (buys at 100 → 1,000 →
8,000) chained to **+2,567.5 %**.

The re-pricing of an already-held position is a change of valuation **basis**,
not a market move: nothing was observed except the price of the portfolio's own
trade. It is therefore neutralised the way an external flow already is, as a
third component `B_d` of the return base:

    r_d = V_d / (V_{d−1} + F_d + B_d) − 1

`B_d` is decided by **one gate** and then measured by **replaying the day**.
Both work off explicitly threaded price provenance
(`price_source: :trade | :quote`) and the day's actual bookings, never a
re-derived heuristic.

**The gate — is the security measured?** A basis step is emitted only for a
security that carries **no quote from any earlier day**. Such a position is
priced by the portfolio's own bookings alone: every re-pricing of it restates a
fabricated basis, including the arrival of its **first quote ever**. Once a
quote has landed the security is *measured*; from then on gaps in the feed are
just gaps, and the trade prices filling them stay return. That asymmetry is
deliberate: it is what keeps a quoted portfolio's TTWROR byte-identical, and it
stops the documented remedy ("load quote history") from re-creating the very
explosion this amendment removes — a forward-only quote load, the normal shape
when a feed only covers recent dates, would otherwise discharge years of
accumulated drift as a single day of four-digit return.

**The measurement — a lot queue per day.** For each stepping security the day is
replayed as a queue of lots: the sleeve carried in from yesterday at the old
price `from`, plus whatever the day's quantity legs added at their own price (a
buy or sell at its booked price; a delivery or depot transfer at the day's
price, which is what values it in `F_d` or in the counter depot). A disposal
consumes the **most recently acquired** lot first, so what a day buys nets
against what the same day sells and only the residual reaches yesterday's
sleeve. Then

    B_d = Σ  quantity × (to − lot basis)

over every unit that ends the day marked at the day's price **without having
become cash**: the retained sleeve, the quantity acquired today, and the
quantity delivered out. A **sale** contributes nothing — it turned its slice
into real cash, and its gain against the basis it consumed is genuine return
that must not be swallowed. With exactly one trade point on the day this reduces
to `retained × (to − from)`.

Replacing the earlier "net the day's quantity" shortcut fixed four defects found
in review, each reproduced numerically: several trade points on one day (a
same-day sell-and-rebuy read −66.7 % where nothing happened), sign-blind
netting (an oversell into a short read +300 % instead of +100 %, and buying that
short back at a loss reported no loss at all), an outbound delivery being
treated as a realisation (+66.7 % for a removal that produced no cash), and the
first-quote transition above (+4,900 %).

**Currency.** `B_d` restates *yesterday's* closing value into the new price
basis, so it is converted at **yesterday's** rates. Converting it at the day's
rate would cancel the retained sleeve's own exchange-rate move out of the
return: a position whose currency halved on the same day a buy re-priced it read
−47.6 % instead of the correct −50 %. A currency whose rate series starts today
has no carried rate and falls back to today's, so the step is still converted
rather than collapsing to zero on the walk's first day.

`B_d` enters the return chain only. `value`, `start_value`, `end_value` and
`net_external_flows` are untouched, so the money facts and the €-gain derived
from them stay exactly as booked.

**Composition with splits** ([ADR-0028](0028-corporate-actions-as-ledger-events.html) §2):
the carried opening price is captured *after* the day's rank −1 rescale points,
so the opening price and the price replacing it are already in the same
post-split as-traded basis, and a rescaled trade price stays a trade price. A
split replays first within the day (`intra_day_order`), so its scale leg meets a
queue holding only the opening sleeve, already at the rescaled price — the leg
scales lot quantities and leaves lot prices alone. A pure split day emits no
basis step: no price point is consumed, and the rescale and the quantity scale
cancel by construction.

`day_factor/2` is now public and shared: the ADR-0027 snapshot comparison
previously carried a duplicate of the old formula and would otherwise have kept
reporting the uncorrected figure.

**Accepted consequence.** For a purely trade-priced portfolio the TTWROR now
reads near 0 % next to a large positive €-gain and a large IRR. That divergence
is truthful — an unquoted holding has no observed market return, while the cash
from a sale is genuinely there — and it is documented in the user
documentation. Subtracting `B_d` from the €-gain to force reconciliation was
considered and **rejected**: after a real sale it would understate an actual
realised gain. The operational remedy remains loading quote history (goals
#6/#7); this amendment makes the figure degrade gracefully when quotes are
missing instead of exploding.

**Known residuals.** Each is the conservative direction and is tracked as a
follow-up rather than special-cased:

- A security that *was* quoted and later loses its feed keeps booking its
  trade-price steps as return. Forced by the byte-identical guarantee for
  quoted portfolios. *Closed by the amendment of 2026-09-15 for securities
  the operator marks retired; it still holds for a stopped feed nobody has
  marked, by the same guarantee.*
- On the day a security's first quote ever lands, quantity bought that same day
  is marked to the quote and that difference is neutralised with the rest. The
  whole day is the transition from unmeasured to measured, and the day's own
  move cannot be separated from the drift it discharges.
- A partial write-off and a full one do not report the same percentage: selling
  4 of 10 at price 0 reads −28.6 %, selling all 10 reads −50 %. Only the sold
  slice is realised; the retained slice's mark-down restates the base instead of
  counting as loss. This follows directly from treating trade-price marks as
  basis and sales as realisation, so no zero-price special case was added.
- Same-day netting follows the ledger's replay order (`{date, kind, id}`), so a
  day that both buys and sells the same unmeasured security splits its change
  between return and basis according to the order the bookings were recorded in.
  The order is stable and re-import-idempotent, but it is an ordering
  convention, not a law.

## Amendment (2026-09-15): deliveries at their booked price, retired securities unmeasured

Issues #779 and #610, D-3 of the Sprint 11 plan (signed by the merge of
PR #780). Two rules that share one cause — a quote feed that has stopped —
and one signal the catalog already carries.

**A delivery carrying a booked price is valued at that price.** The Decision
above valued a security delivery in or out "at that day's quote", and the
walk did exactly that: the quantity leg entered `F_d` at the carried price,
however old. For the ordinary end of a failed holding — the position booked
out of the depot as an `outbound_delivery` after a bankruptcy or a delisting,
which is how brokers and Portfolio Performance record it — the walk therefore
saw an outflow worth the last stale quote on the day the units left, the
return base absorbed it as a withdrawal, and the total loss never entered
TTWROR. [ADR-0034](0034-money-weighted-metrics.html) §1 already valued
deliveries at full transaction value; the two records disagreed on the same
booking, and for a write-off the disagreement was the whole loss. Now: a
delivery whose row carries a `price` enters `F_d` at `quantity × price` (a
total loss booked out at 0 is an outflow of 0, so `r_d` carries the −100 %),
and the same units leave or join the day's lot queue at that price, like a
sale or a buy would, so `B_d` and `F_d` never disagree about them. A
price-less delivery keeps the day's-quote rule, unchanged. Holdings
themselves are always valued at the day's price, whatever price they arrived
at — with one refinement from the batch's own review round: for a security
that has no price yet, or a retired one whose carried quote is no
measurement (below), the booked price of a delivery **seeds** the price the
walk carries, exactly as the first own trade does; otherwise `V_d` would
value the delivered units at 0 while `F_d` carried them at the booked
price, and the day would read as a loss that never recovers. An already
priced position keeps the day's price. The money-weighted set inherits the
same flow, which is the alignment with ADR-0034 §1.

**A retired security's stale quote is not a measurement.** The gate above
treats a security as measured once any quote has landed, so a holding whose
feed stopped kept booking every later trade-price re-pricing as return — the
#545 pathology on the tail of the series (#610). The rule that closes it is
the catalog's `is_retired` flag, not a day count: while the flag is set and
**no newer quote row exists**, the carried quote is not a measurement, the
trade point that replaces it emits the basis step like a never-quoted
position's would, and a quote row anywhere after it — the feed resumed, or
a manual close entered — keeps the security measured across the gap and
re-latches it. A day count would have to decide how old is stale and would
re-classify legitimate off-quote days in quoted portfolios; the flag is an
operator statement, so an actively quoted portfolio is never reclassified
and the byte-identical guarantee of the 2026-07-24 amendment holds by
construction. A sale still realises: selling a retired position at a price
below its stale quote is a loss on the sold slice, and only the retained
sleeve's mark-down restates the base (the partial-write-off asymmetry above,
unchanged).

**What tells the operator to set the flag.** The valuation names the date of
every position's price (`price_date`) and counts the held positions whose
quote is older than the data-quality staleness threshold
(`stale_priced_count`); the Wealth page lists them in its data-quality
section with the remedy. A holding the operator marks retired stops booking
stale-quote return from the next walk on; nothing is reclassified silently.

Derived performance rows computed before this amendment are superseded by
the computation-version bump of ADR-0039's registry (v3): `flow` and `basis`
moved on stored points, so no v2 row is served again.

## Amendment (2026-12-03): one price on a day, read by the valuation and the walk (Sprint 33 planning; the audit of 2026-11, R-001)

Adopted by the merge of the Sprint 33 planning PR. The decision is the
owner's: AD-2, option (a), of the architecture review triage of 2026-11-24,
adopted with the triage by the merge of #1487.

**What was wrong.** Two engines answered "the price of this security today"
by two rules. The live valuation took any stored close, of any age, before a
trade price, and its trade fallback counted buys and sells only; the walk let
the newest observation win (a close, a priced trade or a priced delivery) and
a close win only on the same day. A position traded after its last close was
valued at the old close in the Wealth total and at the trade price in the
walk; a position that came in by a priced delivery and has no close was
unvalued in one and valued in the other. The sentence of the amendment of
2026-07-24 that says "the engine (and the live valuation) now price quoteless
securities at the latest own trade price" was true of neither in full.

1. **One function answers "the price of security S on day D".** The
   observations that count are the stored closes (a close of 0 or below is
   no price, ADR-0051's amendment of 2026-11-21), the priced buys and sells
   and the priced deliveries, each dated on or before D by
   [ADR-0004](0004-holdings-derived-from-transactions.html)'s cut. **The
   newest by date wins; on one day a close wins over a booking's price.**
   The valuation reads it with D = today, the walk for each walked day, so
   the Wealth total and the walk's end value agree for the same bookings.
2. **The walk's history does not move.** The walk already follows this
   order; it reads the shared function instead of its own copy, and its
   tests that pin the present rule stay green unchanged. The valuation
   moves: a position traded after its last close is valued at the trade
   price until the next close, and a priced delivery with no close is
   valued. The served valuation figures, and every read built on them, move
   for those positions, with a contract entry and a release note.
3. **Whose bookings give a price stays open.** The valuation takes the
   newest trade on the whole instance (#406, on purpose); the walk takes the
   walked portfolio's own. The function takes the set as an argument, each
   engine keeps its own, and the difference is recorded here: it shows only
   when a security is held in one portfolio and traded only in another, and
   with one portfolio on the instance (ADR-0024 made the portfolio a
   compatibility entity no screen creates) the two give the same figure. The
   owner decides between "the whole instance in both" and "the portfolio's
   own in both" the day a second portfolio matters.
4. **A stale close is still flagged.** The valuation keeps naming each
   position's `price_date` and counting the positions whose price is older
   than the staleness threshold; the rule above decides which observation is
   newest, not whether an old one is good enough.

*Note on the record.* `Ledger.latest_trade_prices/1`, whose doc says both
engines fall back to it and which neither calls, is removed with the fix
(R-138).

*Note on the record (2026-12-03, Sprint 33's build and closing act).*
Three facts the build met, recorded as built; none changes the decision.
(1) Point 1's "the newest by date wins" is built with the priced delivery
as the weaker observation of the amendment of 2026-09-15: a delivery's price
prices a security that nothing priced before it, or a retired one whose
close has no later close, and leaves an already priced security's price as
it is. Point 2 (the walk's history does not move) and the walk's pinned
tests require that reading; taken literally, point 1 would let every priced
delivery re-price a quoted position. (2) A split counts from its date in
the current display basis as well (ADR-0004's amendment of the same day):
a split dated after today divides no close today, so the price and the
quantity it multiplies stay in one basis. (3) The valuation converts today's
figure at the newest exchange rate dated on or before today, as the walk
converts each walked day, so a rate stored for tomorrow moves neither engine
before its day.

## Amendment (2026-12-03, Sprint 33's closing act): an acquisition at 0 is no price (#1576)

Decided by the owner on 2026-12-03, answering the Sprint 33 build's question;
found by the sprint's closing act. Under point 1 of the amendment above, a
buy or a delivery booked at a price of 0 was an observation like any
other, so a free allotment booked as a buy at 0 after the last close
valued the whole held position at 0, and a spin-off delivered in at 0 with
no close was valued at 0 instead of being named unvalued. The walk had
done so before; point 1 made the valuation do it too.

1. **A buy or an inbound delivery priced at 0 or below is no price**, as a
   close of 0 or below is not (ADR-0051's amendment of 2026-11-21): it
   says what the units cost, not what they are worth. The valuation and the
   walk read the same function, so they still agree.
2. **A sell or an outbound delivery priced at 0 stays an observation.** A
   write-off at 0 says the security is worth nothing; the partial write-off
   in the residuals above (−28.6 % against −50 %) is unchanged.
3. The flow at a booked price is unchanged (the amendment of 2026-09-15):
   a delivery at 0 still enters `F_d` at 0.
4. The walk's history moves only for a position still held after such a
   booking, which it valued at 0 from that day; point 2 of the amendment
   above ("the walk's history does not move") does not hold for those
   positions. The contract entry and the release note name the move.
