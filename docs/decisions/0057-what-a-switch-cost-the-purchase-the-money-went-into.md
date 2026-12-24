---
layout: docs
title: "ADR-0057: What a switch cost — a sale compared with the purchases its money went into, found by rule"
description: "A sale is compared with the buys its money paid for. A fixed rule finds them: buys from the same cash account within 30 days. Fees are inside the difference, the sale's taxes stand apart. Nothing is stored, and there is no verdict."
---

# ADR-0057: What a switch cost — a sale compared with the purchases its money went into, found by rule

- **Status:** Accepted on 2026-11-06, amended on the same day.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0057-what-a-switch-cost-the-purchase-the-money-went-into.md)

## Context

The sale hindsight is the report that shows how a sold security moved after its
sale, alone or against a fixed rate or a benchmark. The operator also asks
whether the switch was worth it: did the money do better in what it bought than
it would have done in what was sold, with the costs counted?

For that, something must say which buys the sale's money paid for, and a link
set by hand would be set after the outcome is known. The costs differ as well:
the kept position would have been spared the fees, but it would owe its tax
later.

## Decision

### 1. The purchases are found by rule, never chosen

Neither the operator nor an agent links a buy to a sale. *Why:* whoever already
sees the outcome could pick the buy that looks best.

1. **Proceeds** are the cash that the sale booked on its cash account, after
   its fees and taxes, in that account's currency. A tax refund for the sold
   security on the sale's date and cash account belongs to the sale, whichever
   was booked first. It raises the proceeds and lowers the taxes. Several sales
   of that security on that day share it in proportion to the cash each one
   booked, and equally if none booked any. A refund on another date does not
   belong to the sale.
2. **Candidates** are buys of another security that debit the same cash
   account, from the sale's date to 30 calendar days after it, both days
   included. A buy that costs no cash, such as one at a price of zero, is none.
3. **Order:** Buys take their money in the order of their dates, and from the
   oldest proceeds first. On one date the sales come before the buys. A buy
   takes at most its own cash debit. Sales of one day give, and buys of one day
   take, in proportion to what each has left. *Why:* a booking that is deleted
   and entered again gets a new id, and that must not move a figure. A buy never
   takes from a sale of its own security. If other securities were sold on that
   day too, it takes from those sales, and the split repeats until no more money
   can move.
4. **What no buy took** is unallocated and stays out of the comparison, because
   money that waited is not money that switched.

The rule has three limits. It assumes that sale proceeds are spent first,
although a deposit or a dividend may have paid for the buy. Bookings carry a
date and no time, so a buy on the sale's date counts even if it came before the
sale. And money that was transferred to another account is not followed.

### 2. The two sides, per span

The spans are those of the sale hindsight: 1, 3 and 12 calendar months after
the sale, and up to the latest close. Both sides are valued in EUR at the end
of the span. `a` is the share of the proceeds that the buys took.

- **Kept side:** `a` times the sold quantity, at the sold security's close.
- **Switched side:** the part of each buy that this sale paid for, at the
  bought security's close. Money for a buy after the end of the span counts as
  cash in its account's currency. It earns nothing, which counts against the
  switch.
- **Difference:** the switched side, plus the sale's taxes (§3), minus the kept
  side.

Both sides follow the price rules of the sale hindsight: a close may be up to 7
days older than the date it stands for, and the exchange rates are the stored
ones. Closes are adjusted for splits, so a split is not a move. A span that has
not ended is pending. One that cannot be measured is incomplete and names the
side and the reason. A span is also incomplete if the sold security has no close
for the sale's date, even though the kept side is valued only at the end.

Figures are calculated exactly and rounded once, when they are shown. An even
switch therefore has a difference of exactly 0 at any exchange rate. Only an
uneven split, such as 3:1, can leave a rest in the last digit.

### 3. Costs: fees inside, taxes apart

Of the sale's fees and taxes the share `a` counts, and of a buy's fees the part
that this sale paid for.

- **Fees** of the sale and of the buys are inside the difference, because they
  were paid out of the money that switched. One figure names them. A buy's own
  taxes are inside too, but not in that figure.
- **The sale's taxes** are named apart, a refund as negative, and added back to
  the switched side as cash at face value. *Why:* the kept position would owe
  tax too when it is sold, but that tax is not booked. To count only the
  switch's tax would make every switch look worse than it was. This is still not
  a full comparison before tax, because the money that went into the tax would
  have been invested too. But to let it grow would set it against a tax of the
  kept side that is not known.
- **Distributions** count on neither side, because those of the sold security
  after the sale are not booked. Those of the bought positions, the interest of
  a bond included, are named apart and never added. Never more is named than was
  paid. This understates the side that paid more.

### 4. Where it is read

The comparison is an optional block of the sale hindsight in the API and the
MCP tool (`include=reinvestment`). It is independent of the benchmark, because
the two answer different questions. A sale without a match says why: there was no
candidate, earlier proceeds paid for the candidates, or the sale brought in no
cash, as a write-off does. The computation basis states the rule with its 30
days and its limits (§1), and that the figures are before tax and by price only.

### 5. No verdict and no total

Neither the answer nor the page says that a switch was right, wrong or too
early. No total over all switches is reported. *Why:* it would read as a score
of the operator's switching.

### 6. The human view

The screen shows the switch as a comparison of its own, beside the fixed rate
and the benchmark, with the API's figures.

### 7. The adversarial pass

The operator or an agent can influence the comparison only through bookings,
which are journaled. A buy from another account, or money sent through a
transfer, can only leave a switch out, never make it look better. A booking that
is added or corrected later changes the matches, as a journaled correction.

### 8. What it does not do

It stores and books nothing: every read derives the matches from the ledger as
it stands. It derives no tax. It compares what was done with what was held
before and replays no rule against past prices. That makes it an evaluation of
decisions, level (c) of the scope ladder in `AGENTS.md`, and not backtesting.

### 9. What was put off, and what reopens it (ADR-0043)

- **A link set by hand:** an amendment of this record. The link then carries the
  time it was set and is journaled. One set more than 7 days after its buy is
  shown apart and never counted with the rule's matches.
- **Following a transfer to another account:** an amendment of this record.
- **A total over all switches:** an amendment that first examines how the total
  could mislead.
- **The kept position's tax, and letting the sale's tax grow with the bought
  security:** the tax forward projection, which has its own gate.

## Consequences

- In the first 30 days after a sale its figures can still change, because a
  later buy can take proceeds that are left.

## Amendment of 2026-11-06: same-day ties without ids (closing act)

1. Bookings of one day share in proportion, and no id decides (§1).
2. The sale's taxes are added back at face value (§3).
3. A buy's own taxes are inside the difference (§3), and a write-off brings in
   no cash (§4).
