---
layout: docs
title: "ADR-0058: Crash windows — detected by one rule on one benchmark, named by hand, ranked by price"
description: "A crash is a fall of 10 % or more in the closes of one chosen benchmark, a dip one of 5 % or more. One rule fixes their dates at every read. Other windows are drawn by hand and marked. Lists rank securities by price, without a verdict."
---

# ADR-0058: Crash windows — detected by one rule on one benchmark, named by hand, ranked by price

- **Status:** Accepted on 2026-11-08, amended on 2026-11-12 (twice),
  2026-11-19 and 2027-01-01.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0058-crash-windows-detected-by-rule-ranked-by-price.md)
- **Builds on:** ADR-0046 (as amended on 2026-11-07), ADR-0054

## Context

The operator wants to see, for one market crash, which securities fell
furthest, which rose and which recovered best. The closes for this are already
stored. What was missing is the window: nothing said from which day to which
day a crash ran. If everyone drew it by hand, two agents asked about the same
crash would use different dates, and a window could be drawn afterwards to make
a holding look good.

## Decision

### 1. The crash benchmark: one setting, chosen by the operator or an agent

One setting for the whole instance names the crash benchmark, the security
whose closes the rule reads. *Why:* with a parameter on each request, two
agents would read different windows for the same crash. Any security with a
stored quote can be chosen, held or not, flagged as a benchmark or not. One
that was merged into another security is refused. As long as none is chosen,
the rule detects nothing and the answer says why. No default is guessed,
because the app cannot know which index stands for the market.

### 2. The detection rule

The rule reads the benchmark's positive closes in its own currency, adjusted
for splits. *Why:* neither an exchange rate nor a split may look like a fall. A
day without a close is skipped, never filled.

1. The peak is the highest close so far, and among equal ones the latest.
2. A window opens on the first close that is at least 10 % below the peak. Its
   start is the day of the peak. The threshold is fixed, not a setting. A
   second fixed threshold, 5 %, names a dip (the amendment of 2027-01-01).
3. Its trough is the lowest close before the series is back at the peak, and
   among equal ones the earliest.
4. The window closes on the first close at or above the peak. That close is the
   next peak, so detected windows never overlap.
5. A fall that has not recovered yet is one provisional window. Its trough
   moves as long as prices fall further.

A fall in several legs without a recovery in between is one window. *Why the
latest peak and the earliest trough:* they give the shortest span that holds
the whole fall, and a date decides, never an id.

Detected windows are computed at every read and never stored. *Why:* the same
closes give the same windows, so nothing can get out of step. The benchmark and
the start together identify a detected window.

### 3. Names, and what happens when the closes change

The operator or an agent can name a detected window. Only the name is stored,
under that benchmark and start, and it never moves a date.

When the closes change, by a corrected quote or by a split that is booked
later, a window can get another start or vanish. Its name is then listed as
unmatched and never attached to another window, because the nearest one would
be a guess that nobody sees. On the screen and through the API, such a name
can be deleted or turned into a manual window. That window takes the stored
start, and the caller must give its trough. *Why:* the trough was never stored,
and the changed closes cannot be trusted to give the old one.

### 4. Manual windows

A window that the rule does not give, such as a sell-off of two days inside a
longer fall, is drawn by hand and stored, with a record of who drew it. It
needs a name of at most 80 characters, the same limit as for a detected window.
Its trough lies after its start, and neither lies in the future. It can be
changed and deleted, and it needs no crash benchmark. It may overlap any other
window, because it is meant for a span that the rule counts into a longer one.
Every read marks it as manual. *Why:* whoever chose its dates may have known
the outcome.

### 5. The rankings

Every window, detected or manual, has the same three lists.

- **Losers and winners** rank each security's price return in EUR from the
  start to the trough. The closes are adjusted for splits, each is converted at
  the exchange rate of its own day, and distributions are not counted. A return
  is rounded only once, in its one division, so that equal moves give equal
  returns. The figures on past sales (sale hindsight) and the predictions use
  the same function.
- **Rebounders** rank the rise in EUR from each security's own low to three
  calendar months after the window's trough, the same span for every window. If
  that month lacks the day, its last day counts. The own low is the lowest
  close from the window's start to its trough, never one before or after. Each
  entry also says how many calendar days after its low the security was back at
  its close at the start, or that it is not back yet. *Why calendar days:*
  trading days differ between exchanges.
- **Which securities:** The whole catalog, which is the API's default,
  everything held in any depot, or what one view holds. Held means held today,
  not at the time of the crash. Securities flagged as benchmarks and the crash
  benchmark are left out, because they are references and not choices.
- **Reference:** The crash benchmark is measured in the same way, and each
  entry shows its difference to it in percentage points. Without a crash
  benchmark, a manual window's lists keep their order, have no reference and
  say why. *Why:* ranking securities inside a chosen span needs no benchmark.
- **Ties:** Equal returns are ordered by name without regard to case, ISIN,
  ticker, WKN and currency, and a missing value comes last. Entries equal in
  all of these share a rank, the security created first on top. An id never
  decides a rank, because that would be an accident of the catalog.
- **Not final, or not known:** A list is provisional while its window is, and a
  list of rebounders also until its three months are over. For a day without a
  close, the last one before it counts if it is at most 7 days old. A security
  without such a close or without an exchange rate is counted under its reason
  and never shown as zero.

### 6. The computation basis, in every payload

Every answer states what its figures rest on. This includes survivorship: a
security that failed and was removed from the catalog is in no list, so the
lists, and the rebounders most of all, look better than the market was.

A ranking leaves out the closes behind each return unless the caller asks for
them with `projection=full`. *Why:* they made up most of the answer. The other
figures are the same in both.

### 7. The adversarial pass: order, ties and after-the-fact choice

1. The order in which closes are read never changes a window.
2. Two securities never swap places by their id (§5).
3. Only a manual window can be chosen after the outcome is known (§4).
4. A corrected close may make a window appear or vanish, because a window is a
   property of the closes. Its name never slides to another window (§3).
5. The trough of an ongoing crash can move, so the window and its lists are
   provisional.
6. After a switch of the benchmark, the names given for the former one are
   listed as unmatched. They return when it is chosen again.
7. A fall of exactly 10 % opens a window, and one of 9.99 % does not. The
   comparison is exact, without rounding, also across a split.
8. A fall inside a gap in the closes shows on the first close after it. Each
   detected window states its longest gap.
9. An exchange rate never moves a detected window (§2). The lists are in EUR,
   like the operator's other returns.

### 8. Not level (d), not advice

The rule finds falls in a stored series, and the lists compare prices inside
them. These are levels (a) and (b) of the scope ladder in `AGENTS.md`, derived
figures and comparisons. Level (d), backtesting, would replay a rule as if
someone had followed it. A window is a recorded range of dates, not a forecast
or a signal. No answer says what to buy in the next crash, no figure scores a
decision, and nothing is added up to a score across crashes. A count over
several windows is allowed only as the amendment of 2027-01-01 words it.

### 9. Surfaces

- The API, the MCP companion and the section "Crashes" on the Risk tab give the
  same answers. The section shows eight entries per list.
- An unknown field in a write is refused and named. Every write, the choice of
  the benchmark included, is journaled under the caller's token.
- The section links to the holdings with the window as their period. For a
  window that ends before the view's first booking, one line says why there is
  no link. *Why:* the holdings would open on another period.

### 10. What was put off, and what reopens it (ADR-0043)

- **A news item that proposes a window.** A decision that lets the news layer
  propose objects reopens it. Until then, an agent draws a manual window.
- **One weighted figure for the whole portfolio in a crash.** The performance
  over a chosen period and the contribution table already show how the holdings
  did. It is put off for now, without a condition that reopens it.

## Consequences

- A crash return and the sale-hindsight return over the same dates agree to the
  last digit.
- ADR-0060 uses the rules for equal closes in §2, and ADR-0061 the order of ties
  in §5.

## Amendment of 2026-11-12: what drawing the screen found

- **F1:** The caller gives the trough when a name becomes a manual window (§3).
- **F2:** Without a crash benchmark, the lists have no reference (§5).
- **F3:** The days back are calendar days (§5).
- **F4:** The holdings are linked only where they can show the window (§9).
- **F5:** The performance and sale-hindsight screens accept every security with
  a stored quote as a benchmark, as the API does. *Why:* otherwise a security
  that was picked would be dropped in silence.

## Amendment of 2026-11-12, part 2 — what the closing act found

- **G1:** The full order of ties, with a shared rank at its end (§5).
- **G2:** The lists over everything held in any depot, for when no view is
  chosen (§5).

## Amendment of 2026-11-19 — the lists answer slim by default

- **H1:** The closes behind each return come only on request (§6).

## Amendment of 2027-01-01 — dips, and several windows side by side

The operator asked for more such moments than the rule finds, for the
securities that hold in them and for the ones that come back soon. At 10 % a
broad index has one window every few years, too few to see either. On the
closes of one public world index the rule finds three windows at 10 % and
seven at 5 %.

- **J1: a second fixed threshold.** A fall of at least 10 % from its peak to
  its trough stays a crash. One of at least 5 % and under 10 % is a **dip**.
  Everything else in §2 is unchanged. *Why every stored name keeps its
  window:* the start is the peak and the end is the recovery, and neither
  depends on the threshold. A lower threshold only adds windows between the
  known ones. A dip that falls on becomes a crash under the same key.
- **J2: asked for, never by surprise.** Every answer carries a window's depth,
  `crash` or `dip`. The API and the companion list crashes alone unless the
  caller asks for falls from 5 %. *Why:* a caller of today gets the same
  windows as before. Two values and no free one, because of §1's reason: two
  agents must not read different windows. A dip can be named like a crash, and
  its name never appears as unmatched because the caller asked for crashes.
- **J3: several windows in one answer.** For each security and each of the
  newest windows, the answer holds the return of the losers' list and the rise,
  the days back and the open state of the rebounders' list. They are the same
  figures from the same functions, digit for digit, next to the benchmark's.
  A security without a close or a rate states its reason in that window's
  place.
- **J4: two counts, each with its n.** Over the finished windows in which both
  could be measured, a security states in how many it fell less than the
  benchmark, and in how many it was back at its close at the start on an
  earlier day than the benchmark. A window that still runs is shown and not
  counted, because its trough can move. *Why a count and no more:* it repeats
  what the row already shows and can be checked by eye. An average, a grade or
  a weight would turn a handful of unlike falls into one figure, and that
  stays out (§8). A manual window is shown on request and not counted, because
  its dates may have been chosen after the outcome (§7).
- **J5: an order is chosen, not awarded.** The rows can be sorted by the name,
  by any window and by either count. Two counts compare by their share, then by
  the larger n, then by §5's order of ties. No answer carries a rank across
  windows.
- **J6: what stays out.** A dip inside a crash that has not recovered is not a
  window of its own, because there is one peak. A rule for fast falls (at least
  X % within N days) would find it, and is a rule of its own with two more
  numbers to defend. A sector's falls need a benchmark per sector. Both stay
  ideas (I55, I70).
