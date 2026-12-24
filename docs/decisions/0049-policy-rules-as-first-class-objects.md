---
layout: docs
title: "ADR-0049: policy rules as first-class objects — a rule is a standard in force over a period, evaluated at read into findings that carry no action"
description: "A policy rule is a stored cap, floor or band on a figure the product already serves. Its dated versions are never rewritten. Findings are computed at read, an unreadable figure never passes, and no finding proposes an action."
---

# ADR-0049: policy rules as first-class objects

- **Status:** Accepted (closes decision gate B3.6 for requirement FR-43)
- **Date:** 2026-09-23
- **Amended:** 2026-09-24, twice more in Sprint 16, 2026-10-29 and 2026-12-03
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0049-policy-rules-as-first-class-objects.md)

## Context

The operator's limits, such as "no single name above 10 %", lived as prose in
the prompts of scheduled agent runs. Every caller repeated them, the wording
drifted, and the operator could not set them on a screen. The concentration
lens on the Risk page knew only its own generic limits and those passed with a
request. Two questions were open: what a rule is, and what happens to its
history when it is edited.

## Decision

### 1. A rule is a stored predicate over one measure

A rule says that one measure of one subject, such as the weight of a security,
must stay under a cap, above a floor or inside a band. Its severity is `warn`
or `hard`, as in the lens. It applies in one context: a portfolio, or a view
within it. *Why:* a limit that is stored once cannot drift between prompts.

A cap is breached strictly above its limit, a floor strictly below it, and a
band outside its ends. *Why:* the lens reads its limits this way, and the two
must not disagree about where a line lies.

Every value of a fixed list, such as the measures, is shown with a translated
label and never as its code name.

### 2. The measures are figures the product already serves

A rule computes no figure of its own. It reads one of these for its context:

- from the lens, the weight of a security as a percentage of the valued
  positions, or the concentration index (HHI);
- from the allocation, the weight of a category or of the cash as a percentage
  of the valued positions and the deployable cash;
- from the allocation, the drift of a category or a security: its actual
  weight minus its target in the active plan, in percentage points;
- from the valuation, the weight of a view as a percentage of the context's
  valued positions;
- from the risk metrics (ADR-0047), the annualized volatility or the maximum
  drawdown over the window the rule names, in percent. A drawdown is a
  negative figure.

*Why:* a second calculation would round and treat gaps in its own way. For the
same reason a bucket is limited through a view that selects it (ADR-0018), and
has no weight of its own.

Correlations are no measure, because they are not one value. A floor on the
risk-adjusted return would be a performance target, and a rule over one
security's momentum would be a trading signal.

### 3. Three states, and undetermined never passes

A finding is `ok`, `breached` or `undetermined`. It is undetermined when the
measure cannot be read: a metric refused for too little history, no active
plan or no target, a held subject that cannot be valued, a context that holds
nothing of value, or a subject that no longer exists. A security that is not
held weighs 0 percent. That is a reading, and it can breach a floor.

An undetermined finding never counts as `ok`, is shown by default and carries
its reason. *Why:* a set of rules that looks green because half of its inputs
were missing is worse than no rules.

### 4. A rule is a standard in force over a period

An outdated fact is wrong, but an old limit is not. It was the standard for a
period, and later questions ask about that period. So a rule is neither an
entry in a log (ADR-0044) nor a row edited in place (ADR-0048). It has a fixed
identity and context, and dated versions that hold its predicate.

- An edit adds a version. It starts today at the earliest, and after the start
  of the version in force. The version before it ends on the day before, so
  versions of one rule never overlap.
- A version that has been in force is never deleted or changed. Only its end
  can still be set, by an edit or a retirement, and an end that has passed is
  final. The database refuses anything else, and any overlap.
- A version that has not started can be replaced or dropped, because nothing
  was measured against it.
- Retiring a rule ends the version in force and drops what was scheduled. The
  rule and its past versions stay readable.
- The name is a label on the rule, so a rename adds no version. *Why:* it
  would read as a changed standard. The name and a version's note are never
  parsed.
- Every write is journaled, because an agent makes these writes too.

Judging a version on days inside its period scores a rule that was recorded
then. That is level (c) of the scope ladder in `AGENTS.md`, and allowed.
Judging it on days before its start replays it over a history that did not
have it. That is level (d), and forbidden. The stored start is the line
between the two, so no version is ever backdated.

### 5. Findings are computed at read and never stored

A read evaluates the rules in force today for one context, and each finding
states its computation basis. The breached ones can be read alone, as a list
of alarms to fetch.

A computed answer may be reused (ADR-0039) only for the same portfolio,
context and day, and only until a rule or any input of the valuation changes.
Trades of other portfolios and exchange rates are such inputs, because the
newest trade anywhere prices a security without a close. *Why:* an edited cap
must count on the next read, and a rule that starts tomorrow counts tomorrow.

### 6. A finding carries no action

A finding holds no recommendation, no quantity, nothing shaped like an order
and no urgency beyond the rule's own severity. *Why:* the product gives no
advice. The state is only the stored rule, evaluated. The rebalancing hints of
ADR-0023 are not copied into it.

### 7. The lens and the stored rules do not read each other

The lens keeps its generic limits and those passed with a request. Stored
rules do not feed its severities, and it does not take its limits from them.
*Why:* otherwise the severity of one number would depend on which path
computed it. A weight can carry a mark from each, and those are two separate
statements.

### 8. Writes, limits and what a rule protects

- A rule can be deleted only while none of its versions has been in force.
- A limit must lie on the scale of its measure: a weight between 0 and 100
  percent, a drift between -100 and 100 percentage points, the HHI between 0
  and 10,000, a volatility at 0 or above, a maximum drawdown between -100 and
  0 percent. *Why:* a cap above that scale could never be breached.
- Deleting a security, category, classification or view that a rule reads, or
  the view it applies in, is refused with 409, and the answer names the rules.
  Retiring the rule does not free the object; only deleting a rule that was
  never in force does. *Why:* a version that was in force keeps its subject as
  the record of what the standard was.
- A repeated Portfolio Performance import keeps every rule and version,
  because a rule points at identities that survive it (ADR-0029). The agent's
  tools say so in their descriptions.

### 9. Both users work with the same rules

The agent reads and writes the rules over the API and the MCP companion, and
the operator on the Risk page. Breached and undetermined findings come first,
and the page keeps the lens's generic limits visibly apart.

The list of rules can be read as of a date, so a read and not the journal
answers which standard was in force that day. It also answers what changed
since a moment. The findings do not, because they are computed.

### 10. What stays closed

- **No push.** Sending an alarm to an outside endpoint is gate B3.7.
- **No digest** that turns findings into proposed trades. That is gate B3.5.
- **No findings for a past day**, and no answer to whether the rules mattered.
  Both belong to requirement FR-48. Such a read must refuse a day before the
  version's start (§4).
- **No extracted rules.** The operator or the agent writes a rule. Nothing
  fetches a limit or takes a rule from a document.

### 11. What was put off, and what reopens it

Each of these needs a decision of its own.

- **Rules that protect a holding from sale, and budgets for new money.** They
  judge the bookings of a period and not a state. A request for one, or the
  digest (B3.5), reopens them.
- **Rules over security events.** Their answer changes as the days pass,
  without any row changing. They wait until these rules have been in use.
- **Rules over the figures §2 leaves out.** Each needs its own argument, and
  no caller has asked for one.
- **The lens taking its limits from stored rules.** It would change what an
  existing answer means. A caller who asks for it reopens it.

## Amendment: the views a rule reads are journaled (Sprint 16, F45)

Every change of a view's definition is journaled with the whole definition
before and after (ADR-0018). *Why:* it can move a finding, and the cause of a
moved finding must be in the journal.

## Amendment: every version names its author (Sprint 16, G30, T-8)

Every version records its author, `operator` or `agent`. It follows from who
writes and is never taken from input: a write with a token is the agent's, and
every other write is the operator's. The database refuses a change of it, and
the rules, the findings and the Risk page show it. *Why:* an agent's limit
must not read as the operator's own. An agent's rule is still in force at
once, and does not wait for the operator to adopt it. A version from before
this amendment has the author its journal entry names, or none.

Since 2026-10-29 (H14, T-16) the rule also records who last named it, taken
from the write in the same way. *Why:* a version's author says nothing about
the name.

## Amendment: the findings are kept under every basis the valuation reads (2026-12-03, Sprint 33 planning; the audit of 2026-11, R-007)

A finding is kept only while every input of the valuation stands, on the whole
instance and not only in its own portfolio (§5).

## Consequences

- A security that a rule in force once read can no longer be deleted, only
  retired.
- Whether the rules mattered (FR-48) can later be computed from the versions,
  without stored findings.
