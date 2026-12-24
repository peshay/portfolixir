---
layout: docs
title: "ADR-0055: Predictions — permanent records of a stated call, resolved against stored quotes and scored for calibration"
description: "A prediction is a permanent record that a security will outperform or underperform a benchmark by a date, with a stated probability and an author. It is resolved at read from stored closes in EUR, and a calibration report scores the resolved ones."
---

# ADR-0055: Predictions — permanent records of a stated call, resolved against stored quotes and scored for calibration

- **Status:** Accepted on 2026-11-05, amended on the same day.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0055-predictions-scored-for-calibration.md)
- **Answers:** gate B4.2, FR-46 and FR-47, idea F1

## Context

The operator's LLM agent states views on securities. Such models forecast
prices poorly and tend to state more confidence than their hit rate earns. The
operator wants to know in figures how much weight the agent's calls deserve,
with the operator's own calls beside them. The purpose is to measure, not to
trade better.

A private investor makes few calls. Ten resolved predictions, spread over five
bands of stated probability, leave two in each band, and a hit rate over two
calls says nothing.

## Decision

### 1. A prediction is one call on one security

A prediction, or call, says that a security will outperform or underperform a
benchmark by an end date, and how probable its author thinks that is. A
decision to keep a position and an assessment of a news item are predictions
too, recorded in the same form. *Why:* the sample then grows faster than the
trades.

- **End date:** 7 to 1,830 days after the UTC day on which the call was made.
- **Benchmark:** a security with at least one stored quote, flagged as a
  benchmark or not (ADR-0046), or a fixed rate a year. The rate 0 asks only
  whether the price rises or falls. A fixed rate is a fraction of at most 1, so
  `rate:0.02` is 2 % a year. *Why:* `rate:5`, meant as 5 %, would stand as
  500 % on a record that nobody can correct.
- **Probability:** 0.50 to 0.99 in steps of 0.01. *Why:* a call below 50 % is
  the opposite call above it, and the bands need one spelling per belief.
- **Time and author:** the server sets the time of the call and derives the
  author, operator or agent, from the credential. It accepts neither from the
  caller. *Why:* a call dated in the past is made with its outcome in view.
- **Model:** an agent must name the model it runs on, and an operator must not
  name one. *Why:* the model behind one token can change.
- **Link:** a prediction may point at an entry in the same security's research
  log. The thesis and what would invalidate it stay there. *Why:* a second copy
  would drift from the first.

### 2. Permanent: nothing edits, withdraws or deletes a prediction

No function changes or removes a prediction, and the database refuses it as
well. A corrected prediction is a new one, and both count. *Why:* any way to
remove a call before it resolves is a way to remove the losing calls.

A security that a prediction names, as its subject or as its benchmark, can be
neither deleted nor merged into another. *Why:* a scored record can neither
move nor vanish.

### 3. Resolution happens at read, from stored closes, in EUR

The outcome is derived at every read and never stored, and the answer names the
closes it used. *Why:* a quote that is corrected later then changes the outcome
visibly.

- **Start:** the last close on or before the UTC day on which the call was
  made. *Why:* a window from an earlier close would score a move that the
  caller had already seen.
- **End:** the last close on or before the end date.
- **Waiting:** after the end date, a call stays open until the security and a
  benchmark security each have a close from that date or later, but for at most
  7 days. A close from a later date only shows that the data is in and is not
  measured. *Why:* a close that arrives late could otherwise turn a reported
  hit into a miss.
- **Staleness:** a close more than 7 calendar days older than the date it
  stands for counts as no close. A call that still lacks a close or an exchange
  rate after the wait is unresolved, and the answer names the reason. Nothing
  is estimated.
- **Currency:** each close is converted to EUR at the stored rate for its own
  date, as the valuation does. *Why:* the call is then measured on what the
  operator holds, whatever currency a security is quoted in.
- **Benchmark return:** a benchmark security follows the same rule for the same
  two dates. A fixed rate compounds daily from the day of the call to the end
  date.
- **Price only:** distributions count on neither side.
- **Outcome:** a call hits when the security's return minus the benchmark's
  points in its direction. A difference of exactly 0 is a miss in both
  directions.

### 4. The calibration report

The report covers the predictions on every security. It depends on no
portfolio view and no chosen period; its only filters are the author, the model
and a range of end dates. Open and unresolved predictions are counted but enter
no score.

- **Headline:** one Brier score over all resolved predictions. It is the mean
  squared difference between the stated probability and the outcome (1 for a
  hit, 0 for a miss). Beside it stand its standard error and 0.25, the score of
  saying 50 % to everything.
- **Sharpness:** how far the stated probabilities lie from 50 % on average.
  *Why:* whoever says 50 % to everything can be perfectly calibrated and still
  says nothing.
- **Hit rate:** with its standard error, beside the mean stated probability.
- **Bands:** five bands of stated probability. A band shows its hit rate only
  from 20 resolved predictions on, and until then says that there are too few.

The same figures are given for each author and each model, and the answer
states its computation basis.

### 5. Surfaces, agent first

Predictions are recorded through the API and the MCP companion. The write is
journaled under its token, and only the companion's `book` and `full` profiles
offer it. The due query returns the open predictions whose end date is on or
before a given day. The pages show the same figures as the API.

The MCP prompt `position_review` leads the agent through a position and ends by
asking for predictions, or for none where the agent has no view. It treats them
as recorded calls and never as trades. *Why:* without a prompt that asks, none
would be recorded.

### 6. What it does not do

The app calls no model and gives no advice. It proposes no trade and stores no
order, size or limit with a prediction. No rule is replayed over past prices: a
prediction is scored only against prices that came after it. That makes this an
evaluation of decisions, level (c) of the scope ladder in `AGENTS.md`, and not
backtesting.

### 7. The amended requirements

FR-46 (predictions) and FR-47 (the report) are narrowed to §1 to §5.

### 8. Gate

This record closes gate B4.2, which had held predictions back.

### 9. What was put off, and what reopens it (ADR-0043)

No condition was named that reopens these. Each would change this record, so
it takes an amendment.

- **Calibration per news source:** a source is not an author, and splitting a
  small sample further would show too few calls everywhere.
- **An action plan on the prediction:** it belongs in the research log. On a
  scored record it would sit one field away from an order.
- **A note on the outcome:** it belongs in the research log too, because the
  prediction stays as it was made.

## Consequences

- Most bands will say "too few" for a long time, the honest answer for a small
  sample. The headline with its standard error means something from the first
  resolutions on.
- A typing mistake costs one bad score for good.
- One function computes a security's return over a window, here and in the
  reports on past sales, crash windows and tops and flops. A change to it
  changes them all.

## Amendment of 2026-11-05 (the Sprint 25 closing act)

1. The start close is the last one on or before the day on which the call was
   made, and no longer the last one before that day (§3).
2. A resolution waits for its end close, for at most 7 days (§3).
3. A fixed rate above 1 is refused, by the database too (§1). The benchmark
   comparison keeps its own wider range (ADR-0046).
