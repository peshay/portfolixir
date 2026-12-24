---
layout: docs
title: "ADR-0048: security events as first-class objects — calendar facts about the whole catalog, entered by hand or by an agent, fetched by nobody"
description: "A security event is a dated fact about any security in the catalog, held or not. It books nothing. A new date replaces the old one, and the journal keeps the history. Nothing fetches a calendar, except that halvings are read from their chain."
---

# ADR-0048: security events as first-class objects

- **Status:** Accepted on 2026-09-19, amended on 2026-11-12. It closes
  decision gate B3.4 (requirement FR-44) and opens no other.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0048-security-events-as-first-class-objects.md)

## Context

The date of an earnings report matters most before a purchase. The operator's
agent kept such dates in files that it built from the holdings. A security not
yet owned had no place there, and one such date was nearly missed. A lost
figure can be computed again, a missed date cannot.

A calendar feed, alerts and rules over events have decision gates of their
own. This record settles only what an event is and how events are read.

## Decision

### 1. An event is a calendar fact, and it books nothing

A security event says that something will happen, or has happened, to a
security on a date, such as an earnings report, an ex-dividend date or a
shareholder meeting. Events have their own table. The ledger never reads it,
and an event changes no figure of any portfolio. *Why:* a split changes a
position and is therefore a booking (ADR-0028). An earnings date changes
nothing until the price moves, and a price move is already a quote.

When a dividend is paid, the operator or the agent books it in the ledger as
always and marks its event as confirmed. The event never turns into a booking,
and nothing matches the two by itself (§9).

### 2. The catalog, not the holdings

An event belongs to a security and to no portfolio, depot or view. The reads
across the catalog (§5) cover every security by default and say so in the
answer. A filter narrows them to the held securities. A security is held when
the ledger has a quantity of it, whichever kind of booking moved the shares.
The dashboard marks a security that is not held and does not hide it. *Why:* a
calendar of the holdings has no place for a purchase candidate, and a default
that someone must remember to change would bring that gap back.

### 3. A date says how well it is known

Every event says how well its date is known. It is `exact` when a source has
set the day, `estimated` when the day comes from an estimate rather than an
announcement, `window` when it lies between two days, both included, and
`month` when only the month is known. A window must have an end that does not
lie before its start, and the other three must not have one. *Why:* a guess
stored as a plain date cannot be told from an announcement.

`exact` does not mean confirmed. An event is confirmed once it has happened,
and the page shows the two differently.

An event counts as due when any day it could fall on lies in the period asked
for. *Why:* what this record must prevent is a missed date, not an early
warning.

### 4. One row per event, changed in place and journaled

A new date replaces the old one, and an event can be deleted. The audit
journal (ADR-0017) keeps every change and deletion, and the database refuses a
write that is not journaled. *Why the journal:* an agent writes events too.
*Why not a log that is never rewritten, like the research log (ADR-0044):* the
history of an argument is part of its meaning, but an event is a fact about
the world. When a report is postponed, its old date is wrong, and two rows
would leave open which one is current.

### 5. The four reads

1. **One security's events**, past and future, by date with the oldest first.
2. **What is due** within a number of days, across the catalog. An event whose
   last possible day has passed is not listed.
3. **What nobody has confirmed**, although its last possible day has passed. A
   window that is still open or a month that is still running is not listed.
4. **What nobody has checked** against its source for a number of days. An
   event keeps the day of its last check, and one never checked is listed too.
   *Why:* a future date that nobody has checked for months is a different risk
   from a past one that nobody has resolved.

Reads 2 to 4 can be narrowed to one kind or to the held securities, and reads
3 and 4 also to one security. They then list only what matches.

### 6. What an event may hold

- The kind, the certainty of the date and the quality of the source come from
  fixed lists, and an unknown value is refused. Every kind and certainty has a
  label, so that no page shows its code.
- The quality of the source has the four values of the research log
  (ADR-0044). *Why:* with a second scale, the two could not be compared.
- A link to the source must be an http or https address.
- The marker for machine-generated events is reserved, and no request can set
  it. An event that a model extracts from a text would be a proposal until
  someone confirms it (NFR-10), and it must name its source.
- An event carries no money (§9).

### 7. Events survive a repeated import

An import from Portfolio Performance leaves every event as it is. *Why:* a
calendar that vanishes at the next import is worth nothing. Deleting a
security that has events is refused.

### 8. What stays out

- **No calendar is fetched.** The one exception is halvings, which ADR-0059's
  chain reader takes from the chain. The operator or an agent enters every
  other kind, and automatic entry of those stays behind gate B3.3.
- **No alert and no push.** A reader asks for the due events. Delivery to the
  outside is gate B3.7.
- **No rule over events.** ADR-0049, which holds the policy rules, defers it.
- **No score of whether events foretold anything.** That is level (c) of the
  scope ladder in `AGENTS.md` and needs recorded predictions first. Replaying
  a rule over past events is level (d) and stays out.

### 9. What was put off

- **An expected dividend amount.** It would turn the calendar into a forecast.
  It reopens when someone needs it and the treatment of tax and exchange
  rates is decided.
- **A link from a confirmed event to its booking.** It reopens with a rule
  that matches the two, even when a dividend is paid three days late in
  another currency.

## Consequences

- Apart from halvings, the calendar is only as current as its entries, because
  no feed corrects them. Read 4 of §5 shows which ones nobody has checked.

## Amendment of 2026-11-12: a halving is an event, and the chain writes it

1. The kind `halving` is the block at which the reward for a block halves on a
   chain. It belongs to a security that is bound to that chain (ADR-0059).
2. A halving carries its block height, and no other kind does. The height must
   be a positive multiple of the chain's halving interval, also when it is
   typed by hand, and a security holds each height once. *Why:* the estimated
   date moves daily, and the height identifies the halving.
3. A halving for a security that is bound to no chain is refused.
4. On a chain with a source, only the chain reader writes halvings, and a
   request to create, change or delete one is refused. *Why:* the chain is the
   source, and an entry by hand would repeat or contradict it. On a chain
   without a source, halvings are entered like other events.
5. §8 names this exception to the rule that no calendar is fetched.
6. Read 4 of §5 leaves out confirmed halvings, because a block deep in the
   chain no longer changes. The next halving, still unconfirmed, stays in, so
   a source that has stopped answering shows there.
7. Unbinding a security, or binding it to another chain, deletes its halvings
   in the same write, journaled.
8. When two securities are merged, the events move to the one that stays
   (ADR-0050). A halving moves only when both are bound to the same chain and
   the one that stays has no halving at this height. Otherwise it is deleted,
   journaled, and listed in the preview of the merge. *Why:* moving it would
   double a height or put a fact about one chain on a security of another.
9. §7 holds for halvings too, and no import creates one.
