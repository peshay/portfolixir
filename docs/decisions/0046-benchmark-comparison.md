---
layout: docs
title: "ADR-0046: benchmark comparison — a benchmark is a price series the portfolio's own flows are replayed into"
description: "A portfolio, a view or every account is compared with a fixed rate or any quoted security, in two ways: the benchmark bought once, and the portfolio's own deposits and withdrawals invested in it. The benchmark pays no costs."
---

# ADR-0046: benchmark comparison — a benchmark is a price series the portfolio's own flows are replayed into

- **Status:** Accepted on 2026-09-07, amended on 2026-11-04, 2026-11-07,
  2026-12-12 and 2026-12-24
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0046-benchmark-comparison.md)

## Context

The operator asks whether the effort of investing was worth it. The
time-weighted return (TTWROR, ADR-0010) says how the investments did, as if
the money had always been there. The money-weighted return (IRR, ADR-0034)
says what the operator's own money earned. Neither says compared to what: to
the same money put into a broad index on the same days, or left in a savings
account. Requirement FR-9 left open where a benchmark's prices come from and
which comparison is meant.

## Decision

### 1. Two benchmark kinds behind one interface

A benchmark is anything that has a price in the base currency for every day
that is compared.

- **A fixed rate** is a constant effective yearly rate that compounds daily,
  such as that of a savings account. Inflation is entered as such a rate too.
- **A security of the catalog** needs at least one stored quote above zero. An
  index is represented by a fund that tracks it. *Why:* the quotes arrive
  through the existing quote sync, so no new data source is needed.

Such a security is accepted wherever a benchmark is named: in the comparisons,
beside a past sale and in a prediction. A security without a quote is refused,
and so is one that was merged into another. A security that a prediction uses
as its benchmark can be neither merged away nor deleted.

The flag `is_benchmark` marks a security that serves only as a reference. A
flagged security is never offered for a booking, and the catalog's checks of
logos and quotes leave it out. A benchmark need not carry the flag. *Why:* a
fund that the operator holds can then be one and still be booked and checked.

### 2. Two comparisons, both Portfolio Performance's

Portfolio Performance shows both, and its users expect them.

- **Bought once:** the benchmark is bought when the period starts, and its
  return stands beside the portfolio's TTWROR. *Why:* deposits and withdrawals
  move neither figure, so the pair shows whether the operator's selection beat
  the index.
- **Savings plan:** the portfolio's value at the start of the period and every
  external flow after it are invested in the benchmark at that day's price.
  ADR-0034 §1 says what an external flow is for the scope that is compared.
  Value that enters or leaves the portfolio's total for want of an exchange
  rate is invested or taken out on its day like a flow (ADR-0010, amendment of
  2026-12-24).
  The result is the gap, which is the real end value minus the benchmark's, and
  the IRR of each side. *Why:* the same money on the same days is what the
  operator's question is about.

**Missing prices:** a day without a close uses the last one before it, as the
portfolio's own valuation does. If the benchmark's first quote lies inside the
period, both sides cover only the days after that quote, and the answer states
them. Flows before that quote are excluded and named. Their money counts only
in the value at which the covered days begin.

**The benchmark pays no fees and no taxes,** and the answer says so. *Why:* the
error then runs against the real portfolio, which is the cautious direction.

**What the portfolio paid** stands beside the gap (`costs_paid`): one sum for
the fees and one for the taxes booked in the requested period, by the rule of
the cost overview. *Why:* the reader would otherwise learn that the comparison
favors the benchmark, but not how much the portfolio paid. Only recorded taxes
count, and refunds are subtracted. A cost without an exchange rate for its
booking date is left out and named. The comparison lists no costs per security.

A cost counts where the cash account that paid it counts. If a view holds the
depot of a purchase but not the cash account, the fee stays outside the view.
*Why:* the cash that paid it is outside the view too.

The costs are never subtracted from the gap, and no remainder is reported as
the result of selection or timing. *Why:* a fee paid early would have grown
until the end of the period, and excluded flows and taxes settled later move
the gap too, so the figures do not support such a split.

### 3. Scope and period

A comparison covers one portfolio, one view across all portfolios, or every
account, over the period of the figures beside it. *Why:* whether the strategy
behind one view was worth it is a different question from whether the whole
was. A view can also narrow the comparison of one portfolio, and the benchmark
then receives the flows of that view only.

### 4. Surfaces, agent first

The API and the MCP tools serve both comparisons with their computation basis,
which also says whether a benchmark security is flagged, held or not held.
Each request names its benchmark, as `security:<id>` or `rate:<decimal>`. The
performance chart takes at most two, and the browser remembers the last choice.

**A figure beside a benchmark's name is the benchmark's own return,** never
the height of its line in the chart. *Why:* a reader takes a figure beside a
bare name for that return. The chart's tooltip shows the return up to the day
it points at, which is the figure the API serves. Each row of the table under
the chart shows the return over the row's own month or year, by the rule that
the row's TTWROR uses.

**A benchmark whose quotes begin inside the period** is drawn from the height
that the portfolio's line has on the day of the first quote. *Why:* the two
lines can then be compared from that day on. The benchmark's figures name the
day from which they count, and a row that ends before that day shows none.

### 5. What the engine does not do

The comparison is derived when it is read, memoized under ADR-0039, and never
stored as a record. It mixes no benchmarks, gives no position a benchmark of
its own, and does not estimate what a real savings plan would have cost.

### 6. The asks, answered and deferred (ADR-0043)

Three asks are put off:

- **Inflation as a dated series:** until one constant rate proves too coarse.
- **A benchmark after costs and taxes:** needs its own decision gate, because
  the tax on a fund would have to be modeled. The app records taxes and never
  derives them (ADR-0031).
- **A stored default benchmark for each view:** until the choice proves stable
  enough to be stored.

## Consequences

Three identities hold the arithmetic, and the tests cite them by number:

1. A savings plan at a rate of 0 % ends at exactly the net invested capital of
   ADR-0034.
2. A benchmark that is the portfolio's only holding, with the same flows, gives
   a gap of zero and equal IRRs.
3. A flow before the benchmark's first quote is excluded and named.

## Amendment (2026-11-04): the costs the real portfolio paid, beside the gap

1. Every benchmark of one request carries the same fees and taxes (§2).
2. The rule of the cost overview says what counts as a cost (§2).
3. A cost counts where the cash account that paid it counts (§2).
4. The costs are not subtracted from the gap, and no remainder is named (§2).

The tests cite four identities of this amendment by number. First, a period
without a cost reads 0. Second, a fee from the day before the period does not
count. Third, a tax refund is subtracted. Fourth, a cost without a rate is left
out and named.

## Amendment (2026-11-07): any security with quotes can be the benchmark

1. Any security with a stored quote can be the benchmark (§1).
2. The flag only marks a reference (§1).
3. The pages offer the flagged securities first and then the held ones.
4. The computation basis says which kind of security it read (§4).

## Amendment (2026-12-12): the figure beside a benchmark's name is the benchmark's return

1. A benchmark with late quotes is drawn from the portfolio's level (§4).
2. The tooltip prints the benchmark's own return (§4).
3. The table prints the benchmark's return for each row (§4).
4. The API does not carry the drawn height. If it ever carries the table, the
   benchmark's return for each row goes with it.
5. The help text says that the benchmark is bought on the period's first day,
   or on its own first close when that is later.

## Amendment (2026-12-24): value without an exchange rate is replayed as a flow (#1690)

1. The savings plan invests what enters and takes out what leaves (§2). *Why:*
   the gap would else hold money that no one earned.
2. The net invested capital of the first identity contains that value
   (ADR-0034, amendment of the same day), so the identity holds as it stands.
3. What entered before the benchmark's first quote counts in the value at which
   the covered days begin, as the excluded flows do. It is no external flow, so
   the list of those does not name it.
