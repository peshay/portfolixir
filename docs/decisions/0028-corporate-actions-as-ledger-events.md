---
layout: docs
title: "ADR-0028: corporate actions as ledger events — splits as a first-class kind"
description: A split is a ledger booking of its own kind that stores a ratio and a day. It scales quantities and leaves the total cost alone. Stored quotes are never changed. Prices as traded before a split are adjusted when they are read.
---

# ADR-0028: corporate actions as ledger events — splits as a first-class kind

- **Status:** Accepted (requirement FR-23, epic E17)
- **Date:** 2026-07-19
- **Amended:** 2026-07-22, 2026-10-28 and 2026-12-04, each folded into its
  section.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0028-corporate-actions-as-ledger-events.md)

## Context

A stock split changes the number of shares and the price of each. Without a
record of it, the security's charts and holdings are wrong. The workaround, a
delivery out and a delivery in, loses the cost basis, counts as money leaving
and entering the portfolio, and names no ratio by which older quotes could be
adjusted.

### Prior art: Portfolio Performance rewrites its history

Portfolio Performance multiplies every older share count and divides every
older quote in place. This was rejected. A rewritten booking no longer matches
the broker's record, nor the hash that keeps a repeated import from booking it
twice. The next quote sync would overwrite rewritten closing prices, and a
wrong ratio could not be taken back.

## Decision

### 1. A split is a transaction kind of its own

A split is never booked as a delivery out and in. A `split` stores the
security, the effective date and the ratio, and no quantity, price or cash.
The ratio is a pair of positive whole numbers in lowest terms, and 1:1 is
refused. *Why:* a 1:3 reverse split has no exact decimal ratio.

**One row per portfolio.** The operator books a split once per security. It is
stored as one row for each portfolio that held the security when the day
began, and either all of these rows are written or none. *Why:* every booking
belongs to one portfolio. If no portfolio held the security, the split is
refused. Rows with the same security, date and ratio are one event.

**What a row scales.** A row scales only its own portfolio's positions. The
FIFO queue of open lots belongs to the security across all portfolios
(ADR-0015), so there a split scales every open lot, once per event (note of
2026-10-28). If an event lacks the row of a portfolio that held the security,
that portfolio's lots are scaled and its holdings are not.

**No repeat.** A portfolio has at most one split per security and day, and all
portfolios share one ratio on that day. Booking the same split again adds only
missing rows. If there are none, the refusal names the existing event. *Why:*
a request repeated after a timeout must not multiply twice.

**One way in.** The general transaction write refuses a split. To correct its
day or ratio, the operator deletes the split and books it again. That deletion
removes the rows of all portfolios or none, and every figure is then as it was
before.

**Effect.** A split multiplies quantities and is no external flow. In the
projection, the one place that states what each kind does to cash and
quantities (ADR-0011), its effect has a shape of its own. *Why:* code that was
not taught to scale must fail loudly and not skip the split.

**Preview.** Before booking, a preview shows each portfolio's quantity before
and after the split. It warns when the effective date lies before the
security's first booking. *Why:* Portfolio Performance may already have
rewritten an imported history.

**No export.** Portfolixir only imports from Portfolio Performance, whose
files know no split. The plan to export one as a marked pair of deliveries,
and to recognize that pair on import, was dropped (note of 2026-07-22). The
full text as signed keeps it, should an export return.

### 2. Stored quotes stay as they are and are adjusted when read

No split changes a stored quote. A read serves each close in today's shares,
the display basis, and the stored close stays readable beside it. The factor
between the two is never stored. It is derived from the split events and from
the basis of each price:

- **Raw:** a manual close or the price of a trade, as traded that day. It is
  divided by the ratios of all splits effective after its date. A close of the
  effective date itself already counts in the shares after the split.
- **Provider-adjusted:** a synced close. It gets no factor. *Why:* the
  provider has already adjusted the history that each sync fetches again, and
  a second factor would adjust it twice.

Every quote source has a declared basis. An unknown one raises an error, so
that no basis is guessed. As an escape hatch for a provider that does not
adjust its history, a flag on the security makes its synced closes count as
raw.

**A manual close wins over the sync,** which leaves it alone and reports how
many it skipped. *Why:* a manual close is an auditable input, while synced
closes mirror their source and may be overwritten.

**One day, one basis.** A day before a split is valued as raw close times the
quantity held then, or as provider-adjusted close times that quantity and the
ratios of all later splits. *Why:* the valuation, the performance series and
the comparison with a frozen depot snapshot must not jump at a split.

**Every read of stored closes goes through this adjustment,** or states why it
needs none. That includes the correlations of the risk metrics, the benchmark
comparison, the indicative buy quantity of a target nobody holds yet, and the
lines that the crash and the cycle widget draw. All rows of one event together
adjust a price once. The security's chart and its table say whether the closes
are split-adjusted, provider-adjusted or mixed.

**Guard against a wrong basis.** In the closes around the effective date, a
jump points to raw closes and a continuous series to adjusted ones. The
preview warns when this contradicts the declared basis, and says so when there
are too few closes to tell.

### 3. The quantity is multiplied and the total cost stays

A split multiplies the quantity and leaves the total cost unchanged, so the
cost per share is divided. The same holds for each open FIFO lot.

**One exception to the rounding policy** (ADR-0016): the scaled quantity is
rounded once, half up, to six decimal places. Costs and prices are not rounded
here. *Why:* a later sale of the quantity the broker states then closes the
position exactly. Each lot is rounded by itself. The lots can therefore sum to
slightly less or more than the position, and a lot's cost shifts by the value
of what its rounding changed (note of 2026-10-28).

**A split applies before all other bookings of its day,** in one order that
every calculation shares. *Why:* brokers state that day's trades in the shares
after the split, and multiplying before or after adding gives different
results.

**Calculations outside the projection are taught by hand.** These are the
moving-average cost, the FIFO matcher and the snapshot comparison. The
projection's loud failure does not protect them, so the moving-average cost
must name every transaction kind. The cost line in the security's chart is
read from it (note of 2026-12-04).

### 4. Splits only

This record decides splits and reverse splits. Any other corporate action, and
any wizard for one, needs an amendment first.

- **A changed name or ISIN** is decided in ADR-0029.
- **Merger and spin-off** were put off. The first booking or export that
  carries one reopens the question whether a delivery pair is enough.

### 5. What must hold for every split

- Preview, booking and deletion work alike over the JSON API and the MCP
  companion, with whole numbers for the ratio and decimal strings for
  quantities. *Why:* the daily operator is often an agent without a screen.
- Every written and every deleted row is journaled (ADR-0017).
- A split dated after today is refused.
- Tests cover every quote basis, a reverse split and a deleted one. A change
  here is risk-tier work (ADR-0036).

## Consequences

- A synced security's history is wrong until its split is booked, because the
  provider divides the old closes while the booked quantities stay.
- If the sync stops just after a real split, the stored closes stay on the old
  basis until the next successful sync.
- A reverse split can leave a fraction of a share. If the broker pays cash for
  it, the operator books that as a separate transaction.
