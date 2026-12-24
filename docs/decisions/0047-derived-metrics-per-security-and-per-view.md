---
layout: docs
title: "ADR-0047: derived metrics — a metric names the series it describes, and carries no verdict"
description: "Each derived metric is measured over one named series: a security's own closes in its own currency, or a portfolio's daily returns without its deposits. A gap is never a zero return, a metric with too little data refuses, and none carries a verdict."
---

# ADR-0047: derived metrics — a metric names the series it describes, and carries no verdict

- **Status:** Accepted
- **Date:** 2026-09-19
- **Amended:** 2026-09-19 and 2026-12-12
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0047-derived-metrics-per-security-and-per-view.md)

## Context

Level (a) of the scope ladder in `AGENTS.md` allows figures derived from one
security or one portfolio, such as volatility and drawdown. What such a figure
is measured over was open. A volatility over the wrong series is not a rough
figure but a confident wrong one, and the operator would act on it. So the
record settles which series a metric reads, what a gap in the data does to it,
and whether a deposit can look like a return.

## Decision

### 1. Two input series, never mixed

- **A security's metrics** read its own stored closes, adjusted so that a
  split is not a price move, in its own currency. *Why:* they describe the
  instrument, and a conversion would mix the path of an exchange rate into
  them.
- **The metrics of a portfolio or a view** read the daily valuation walk of
  ADR-0010 in the base currency, from which the time-weighted return is
  computed.

The two are never combined into one figure. *Why:* a portfolio's volatility is
not the mean of the volatilities of its positions.

### 2. A deposit is not a return

A portfolio's metrics read the daily factors of its time-weighted return,
which leave deposits and withdrawals out, and never the change in its value.
*Why:* otherwise a portfolio would look riskier the more its operator saves.

### 3. The metrics

Per security:

- **Moving averages** over the newest 50 and 200 closes, each with the
  distance of the latest close to it, as a share of the average. The distance
  is positive when the close is above the average.
- **Volatility** over 30, 90 and 365 days: the population standard deviation
  of the simple daily returns, annualized (§4).
- **Maximum drawdown** over the same windows: the largest fall from a peak to
  a later trough, with the days of the peak, the trough and the recovery.
- **Momentum** over 3, 6 and 12 months: the return from the last close on or
  before the start of the period to the latest close.
- **Distance to extremes:** the 52-week high and low with their days, and the
  distance of the latest close to each.

Per portfolio or view, volatility and maximum drawdown cover the same windows
and read the returns of §2, the drawdown over the index into which those
returns chain. Two more metrics exist only here:

- **Risk-adjusted return:** the annualized excess return over a risk-free
  rate, divided by the volatility, and without a value when that is 0. The
  rate comes with the request, is 0 by default, compounds daily as in
  ADR-0046, and is repeated in the answer. A malformed rate or one out of
  bounds is refused. No rate is inferred, fetched or stored. *Why:* a rate the
  reader cannot see would be a hidden input.
- **Correlations** (Pearson) of the daily returns, in pairs, between the
  leading names in the risk read's list of the largest positions (§9). Their
  closes are converted to the base currency first. *Why:* the question is
  whether they move together in the operator's money. A pair reads only the
  days on which both have a close. A security whose currency has no stored
  rate is left out and named.

The windows are fixed here, so a further one changes this record.

### 4. Annualization, the square root and rounding

- Volatility is annualized by the square root of the number of observations
  that its series has in a year: √252 for stored closes, and √365 for the
  walk, which has a value for every calendar day. The answer names the factor.
- Standard deviation and correlation need a square root, which `Decimal`
  lacks. It is one named operation in floating point, `:math.sqrt/1`. The
  result becomes a decimal again, and no float is stored. *Why:* AR-3 in
  `epics.md` allows only float operations that a record names.
- Every computed figure is rounded to six places.

### 5. A gap gives no observation, never a zero

- A day without a stored close gives a security no return, and a close of 0 or
  below is no price. *Why:* a price carried forward would give a return of 0
  and make a thinly quoted security look calm.
- The walk carries prices forward and values every day (ADR-0010), so a day on
  which no price changed counts there as a day without movement. A day whose
  return base, the value the return is measured from, is zero or negative
  gives no return.
- Below its minimum of observations a metric refuses. The request still
  succeeds, and the metric has no value and is marked as short of data. The
  minimum is 20 daily returns for the volatility and the risk-adjusted return,
  60 shared returns for a correlation, 2 values for a drawdown, and *n* closes
  for an average over *n*. Momentum and the distance to extremes need a close
  at each end of their window.

### 6. The answer says what it measured and what it needed

An answer of the API or the MCP companion states once what its metrics share:
the input series, the reference and the treatment of gaps. Each metric states
its window, how many observations it read and how many it requires, also when
it refuses. *Why:* a reader of the answer sees no documentation page and has
to learn how much is missing.

### 7. No verdict

No metric answer carries a signal, a recommendation, a rating, a score or an
action. *Why:* level (a) reports and does not evaluate. To hold a metric
against a standard is the work of a policy rule (ADR-0049, gate B3.6).
Replaying a rule over past prices is level (d) and stays forbidden.

### 8. What is kept, and for how long

No metric is stored in a column. A portfolio's metrics may be reused from
memory, but only for the version of the data they were computed from, so they
never outlive a write.

A security's metrics are computed at every read and have a data version of
their own, which each quote, edit or split of that security moves. *Why:* a
new quote moves the versions of only those portfolios that have ever traded
the security. If none has, a figure kept under them would grow stale
unnoticed. Keeping a security's metrics is deferred until a measurement
speaks for it (ADR-0039).

### 9. Where the figures stand

A security's metrics have a read of their own. A portfolio's metrics extend
the existing risk read, which is one endpoint with the view as a parameter.
*Why:* with one endpoint per scope, a new figure can miss a scope. Both sets
have a screen, which names each window and says when a metric is not
computable.

### 10. What stays out

- Alerts, backtests and new data sources stay behind their own gates.
- Benchmark comparison (ADR-0046), contribution (ADR-0051) and exposure by
  factor, sector or region are not metrics of this record.
- Correlations over all holdings are deferred until a measurement speaks for
  them, because the pairs grow with the square of the holdings.
- Logarithmic returns are deferred until a reader needs returns that add up
  over time. They would need a second float operation for every observation.

### 11. The identities

Tests cite them by number.

- **I1:** With unchanging prices, a portfolio's volatility and maximum
  drawdown are exactly 0, whatever is deposited or withdrawn.
- **I2:** The maximum drawdown of a series that only rises is 0. For one that
  halves and recovers it is −0.5.
- **I3:** A series correlated with itself gives 1, and with its negation −1.
- **I4** is §4's annualization, **I5** is §5's refusal, **I6** is §7, and
  **I7** is the currency rule of §1 and §3.

## Consequences

- A refusal here leaves a policy rule over that metric undetermined
  (ADR-0049).
- The securities list keeps its own returns over one month and one year, also
  over closes adjusted for splits.

## Amendment (2026-09-19): a refusal says what it needed

1. A refused metric names the window it was asked for. A refused moving
   average names none, because its window follows only from the closes it uses.
2. Every metric states the number it requires, computed or refused (§6). For
   momentum and the distance to extremes this is only a count, so the shared
   treatment of gaps also states that they need a close at each end.

## Amendment (2026-12-12): one coverage rule for a trailing return, and averages over the stored history

1. The one-month and one-year returns of the securities list have no value,
   never 0, when the newest close does not lie after the start of the window.
   Such a security sorts last in both directions. The list, the security's
   page and the sort of the API read this one answer. *Why:* momentum refuses
   such a series too (§5).
2. A moving average on the chart follows §3 on every day, over the stored
   history and not only the range shown, so the line ends on the stated
   figure. A day with too few closes before it has no point.
3. The API does not serve that average as a series, because no reader has
   asked for it.
4. Not decided: which close a year is measured from. The stated figures take
   the last one on or before its start, and the chart's percent view takes the
   first one inside it.
