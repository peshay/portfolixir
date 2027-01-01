---
layout: docs
title: "ADR-0060: Halving cycles — tops and lows by each window's maximum drawdown, the next ones as an analog band, never a point"
description: "Between two halvings, a security's top and low are the peak and the trough of the window's maximum drawdown. The next low and the next top are each one band read from the past cycles, never a point, computed at every read."
---

# ADR-0060: Halving cycles — tops and lows by each window's maximum drawdown, the next ones as an analog band, never a point

- **Status:** Accepted on 2026-11-12, made more precise on 2026-11-13 (§4,
  §11). Amended on 2026-12-31 (§2, §4): the low so far anchors the next top
  once the low's own band is past.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0060-halving-cycles-tops-and-lows-by-drawdown-projected-as-a-band.md)
- **Builds on:** ADR-0047, ADR-0055, ADR-0058, ADR-0059

## Context

The operator wants to read a coin's chart along its halvings, the days on
which the chain halves the reward for a block: each cycle's top and low, the
days and the change between them, and from these the next top and the next
low. ADR-0059 supplies the halvings. Three things needed a decision. The
obvious rule for a top, the highest close between two halvings, picks the
wrong day when a late rally passes the old top, as in March 2024. There are
only two or three past cycles to read from. And a projection stood on no level
of the scope ladder, the list in `AGENTS.md` of the analytics that are
allowed, while the product gives no advice.

## Decision

### 1. The input: stored closes, halving windows, nothing else

- The read uses the security's own stored daily closes, adjusted for splits,
  in its own quote currency, and only positive ones. A day without a close is
  skipped, never filled. *Why:* a price figure describes the instrument, and a
  conversion would mix a currency's path into it.
- A window runs from one confirmed halving up to the day before the next one.
  The last window is open. The first unconfirmed halving is the next halving.
- A close dated on a halving day belongs to the window that starts there.
  *Why:* a daily close is struck at the end of the UTC day, after any block
  mined that day.
- A closed window is complete when the series holds a close within 7 days
  after its start, and partial when the stored series begins later than that.
  An open window is never called partial.
- A security has the cycle view only with at least two confirmed halvings and
  closes in at least one window. Otherwise the read answers no cycles and
  names the reason, and the chart offers no toggle.

### 2. A window's top and low: the peak and the trough of its maximum drawdown

- A window's top and low are the peak and the trough of its deepest fall,
  measured as a ratio to the highest close so far. They are not its highest
  and lowest close. *Why:* a cycle's top is the high from which its bear
  market fell, while the highest close can lie after the low.
- Falls are compared exactly, without rounding. Among equal peaks the latest
  counts, and among equally deep falls the earliest trough, so dates decide
  and never the order of reading.
- A partial window has no top. Its low counts but is marked partial, because a
  lower close may lie before the first stored one.
- The open window's top and low are not final until the next confirmed
  halving. Its top becomes an anchor, the point that a band starts from, once
  a later close is at least 20 % below it. A recovery does not undo that, but
  a deeper fall from a later, higher close replaces the top. *Why:* without a
  threshold, a dip right after a halving would anchor a band. 20 % is the
  common line for a bear market, not a fit to Bitcoin.
- A low becomes an anchor only when its window has closed. *Why:* until then
  every lower close would drag the band along. Waiting costs nothing, because
  a band from the open window's low would aim past the next halving anyway.

### 3. The intervals: ladder (b)

There are six relations: halving to top, top to low, low to the next top, top
to the next top, low to the next low, and low to the next halving. Each states
its days, its number of observations (n), its minimum and its maximum; the
four between tops and lows also state the change in price. An end is a halving,
a final top or low, or the open window's top once it is an anchor. What rests
on that top, or on a partial window, counts and is marked. Nothing is averaged
or fitted. *Why:* this only compares the current cycle with the past ones,
which is level (b) of the ladder.

### 4. The analog band: one part per relation

A part is a range in time and price for one coming event, read from one
relation and applied to its current anchor: the last anchored top, the last
final low, or a halving. Top to low and low to low lead to the next low, which
is the open window's. Halving to top, top to top and low to top lead to the
next top, which belongs to the first window without an anchored top.

- **Time:** the anchor's date plus the minimum to the maximum of the past
  days. *Why:* the days show no trend from cycle to cycle.
- **Price:** the anchor's close times a range of factors. A factor is the
  later close divided by the earlier one. The range runs from the last cycle's
  factor *f*₂ to that factor changed once more as last time, on the logarithm:
  *f*₂^(ln *f*₂ / ln *f*₁), where *f*₁ is the factor before it. *Why:* every
  price factor has shrunk from cycle to cycle, so the past minimum to maximum
  would assume a reversal that never happened. Either the shrinking stops, or
  it goes on as last time. A step that enlarges the factor is taken as it
  comes.
- **No step:** Where one of the two factors is exactly 1, or only one of them
  is above 1, there is no such step. The price side is then the minimum to the
  maximum of all stored factors of the relation, and the part says so with
  `no_log_step`.
- **Minimum data:** A part needs two observations. With fewer it is absent and
  states its n. A part of a single day or a single price is absent too. *Why:*
  it would be a point, which §8 rules out.
- **Halving to top** has no price relation of its own. It borrows the price
  side of top to top, says so, and is absent when that part is. When its
  halving is still an estimate, its time side runs from the estimate's first
  day plus the minimum to its last day plus the maximum, so that the band
  carries the uncertainty of the estimate.
- **Low to top** starts only from a final low that has no top after it yet.
- **Absences are named** (precision of 2026-11-13). Top to low is absent with
  `no_top_yet` until the open window's top is an anchor. From then on, low to
  top is absent with `low_not_final` until that window's low is final, and
  halving to top is absent with `no_next_halving` if no next halving is
  stored. Any other part whose anchor does not exist yet, such as a last final
  low before any window has closed, is absent with `no_anchor`.
- **Floats:** Only the logarithm and its step run in floats, as a named
  exception (AR-3 in `epics.md`). The result becomes a decimal again, rounded
  to six places, and no float is stored.

### 5. One band per event: the hull of its parts, and where they agree

Each event has one band, the hull of its parts: from the earliest start to the
latest end, and from the lowest price to the highest. An event without a part
has no band. Every answer also carries the parts, so that the band can be
traced to them. The price range in which all parts with a price side of their
own overlap is marked as agreement. A borrowed price side does not count,
because it is not a second way to the price. Without an overlap, or with fewer
than two such parts, the read says why there is none. The band is never an
average or an intersection. *Why:* the parts are read from the same few tops
and lows, so together they are no more evidence than one alone, and the hull
shows the whole disagreement.

### 6. Lines and cones: from the last anchor, never past it as a line

The chart can join tops with lows ("Top ↔ Tief"), tops with tops, and lows
with lows. Only the first of these lines is switched on at the start. No line
runs past the last anchor. From there, a line that is switched on continues as
a cone that widens into the part of its own relation. *Why:* a band has no
target point, and a line would point at one. Halving to top has neither a line
nor a cone.

### 7. A band's state, read from the stored closes

- A band or a part is open before its window starts. It is reached once a
  close inside the window lies within the price range, both ends included.
  Until then it is running, and it is missed when the window ends without such
  a close.
- The state is read, never written, and nothing counts states or turns them
  into a hit rate. *Why:* over past cycles, such a count would be the
  backtesting that §8 keeps out.
- A band has no state when a close that went into it lies in its own window.
  *Why:* a band must not be compared with the closes that made it.

### 8. Not a forecast, not advice, not level (d): the ladder's entry

- The band names no single date and no single price, fits no curve, and says
  that it is not a forecast. *Why:* with two or three past cycles, a band
  shows how little the data supports, and a point would hide it.
- No field says buy, sell, hold or wait, and no key of the payload carries a
  word for a verdict. *Why:* the ban on advice is about telling the operator
  what to do, and a band with its basis stated does not. A caller who wants to
  stand behind one figure records a prediction (ADR-0055).
- Scoring the band rule on past cycles is level (d) of the ladder,
  backtesting, and stays out. The read therefore refuses `as_of`, like every
  parameter it does not know, so nobody can ask what the band would have said
  in an earlier cycle.
- The analog band has its own entry in the ladder (`AGENTS.md` and PRD §4).
  *Why:* a projection fits none of the levels (a) to (d). The entry permits
  this one shape, and a point forecast stays outside it.

### 9. The computation basis, in every payload

Every answer carries its own basis, as `AGENTS.md` asks of every metric: what
its figures rest on, the n of each part, and what is not computed.

### 10. Computed at every read, never stored

Nothing about a cycle is stored. *Why:* a stored figure drifts from the closes
it came from, and the input changes every day. What a band said on an earlier
day is kept only where someone recorded a prediction. There is no history of
bands, because over past cycles it would be the replay that §8 keeps out.

### 11. Surfaces

- The API, the MCP companion, the security chart and the dashboard show the
  same read. The chart draws the cycles on the time axis ("Zeitachse") or lays
  them over each other from their halving ("Ausgerichtet"). There, each window
  is indexed to the last close on or before its halving, which may be at most
  7 days old. A window without such a close is left out.
- The chart's range "Zyklus" reaches past today, beyond the later end of the
  two bands. The price line is never continued into it.
- The security dossier carries both bands in one short line, whose basis
  stands in the dossier's list of its parts (precision of 2026-11-13).

### 12. What the stored series holds, and the count stated

The provider's Bitcoin closes begin in September 2014, so the window from 2012
is partial. The view states how many cycles are complete and how many partial.
Nothing here fetches older closes, but closes entered by hand count like any
others. Another coin gets the same read over its own closes and halvings,
without a claim that its prices follow them.

### 13. The adversarial pass: order, ties and after-the-fact choice

The sections above answer the items that are not listed here. ADR-0059 §8
answers item 9, a chain source that has gone silent.

- **Item 2:** One wrong close can become a top, until the stored quote is
  corrected. No filter removes outliers, because a filter would choose which
  closes count.
- **Item 4:** The open window's top can be replaced after it has anchored a
  band. The band and its state then move with it, and the anchor is marked as
  not final for that reason.
- **Items 5 and 12:** No parameter of the read changes a figure, so no band
  can be tuned and no past cycle's band computed (§8).
- **Items 7 and 8:** The step never divides by zero (§4, "No step"). Two
  points are not a trend, so the range's other end is "no further change".

### 14. What was put off, and what reopens it (ADR-0043)

- Predicting a price level or the date of a top or low, which ADR-0055 cannot
  record: an amendment of ADR-0055.
- A page of its own for cycles: a second security that is bound to a chain.
- Aligning a security on another chain's halvings, such as Bitcoin's: an
  amendment of ADR-0059 §4.
- Chart markers for other events and for resolved predictions: an idea of its
  own about markers.

## Consequences

- An analog band for another relation or security follows the same shape:
  parts, hull, n, basis, no point.

## Amendment: the low so far anchors the next top once the low's band is past (2026-12-31)

The operator read the cycle view after the next low's band had ended. The
price had since closed lower than on any day inside the band, and the view
said so nowhere. It named the band as reached and past, and the next top was
still read from the halving and the last top alone.

1. **The low so far is shown.** While the open window has an anchored top, its
   lowest point so far (§2) is named wherever the next low's band is drawn:
   its date, its close, the days since the top, the change from the top and,
   where it lies after the band, the days after the band's end. The dashboard
   tile at L leaves both counts of days out, where they would take a second
   line from the picture; the tile at XL, the card, the dossier and the API
   state them.
2. **It becomes a provisional anchor for the next top.** Once the window of
   the next low's band has ended, the low so far starts the part low to top
   (§4). A lower close moves it, and the band of the next top moves with it.
   The part, the band and the anchor are marked as not final until the next
   confirmed halving. *Why this replaces „a low becomes an anchor only when
   its window has closed“ (§2) for this one part:* waiting does cost
   something. Until the next halving the read would hold a low that is known
   and past its own band, and draw the next top without it.
3. **The next low's band does not move.** It is read from past cycles alone,
   and it keeps its state. *Why:* a band moved to where the price went would
   be measured against the closes that moved it (§7).
4. **It is no observation.** The low so far enters no interval (§3), no
   minimum, no maximum and no factor. *Why:* the current cycle would otherwise
   widen the ranges it is compared with.
5. **A new high is shown, and the threshold decides.** A close above the open
   window's top, or the highest close of a window without an anchored top, is
   named as the high so far with its date and its days. It becomes the top by
   §2 alone: once a later close is at least 20 % below it, and, where the
   window already has a top, once that fall is the deeper one. *Why no second
   rule:* a high has no fall yet that says it was one, while a low that is
   past its band has already been left behind by the price.
6. **Without a band for the next low there is no provisional anchor**, and the
   part stays absent with `low_not_final`.

**What does not change:** the band is a hull and not a forecast (§5, §8), the
read stores nothing (§10), it refuses `as_of`, and it says nothing about what
to do.

**Consequences.** A third part can only widen the hull of the next top, never
narrow it. An agent finds the low so far, the high so far and the
provisional mark in the same payload as the bands, and the basis names the
rule.
