---
layout: docs
title: "ADR-0044: security knowledge as an append-only log, with the thesis state as its projection"
description: "What is known about a security is a log of entries that are never changed and never deleted. The state of its thesis is derived from the log. A refuted finding stays visible with the reason why it was withdrawn."
---

# ADR-0044: security knowledge as an append-only log, with the thesis state as its projection

- **Status:** Accepted on 2026-09-03, amended on 2026-11-06. It closes
  decision gate B4.1 for requirement FR-45.
- **Date:** 2026-08-27
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0044-security-knowledge-as-an-append-only-log.md)

## Context

A security had one free-text field, its note, and every write replaced the
text before it. The operator's agent kept theses, checks and warnings there,
and each one overwrote the last. Such a field cannot answer which positions
nobody has reviewed for 90 days.

The worst loss was the record of having been wrong. The agent raised the same
premise in several weekly runs and refuted it each time. The refutation had no
place next to the position, so the next run started from nothing.

## Decision

### 1. The log is the truth, and the thesis state is derived from it

Each security has a log of entries. An entry is never changed and never
deleted, and the database itself refuses both. *Why:* the value lies in what
was believed at the time, and a field that is overwritten destroys that.

The state of the thesis is worked out from the log at every read and stored
nowhere. It says whether the current thesis is intact or retracted, and when
and by whom it was last reviewed. *Why:* a stored state cannot say why it
changed, and a log alone leaves every reader to judge for itself whether the
thesis still holds. If the state is ever stored for speed, it must be
rebuildable from the log alone, and no write may rely on it (ADR-0039).

Conviction, the condition that would invalidate the thesis and its time limit
are fields of a `thesis` entry. Every other kind of entry refuses them.

### 2. The entry

- **The author** is the operator or the agent. A local model is reserved as a
  third author, but none may write here before gate B3.8, the one for local
  models, is decided.
- **The kind**, the event type and the quality of the source come from fixed
  lists. An unknown value is refused and never becomes an atom.
- **The quality of the source** is `primary`, `secondary_multi`, `awareness`
  or `unverified`. The writer states it, and nothing guesses it. Where a
  program derives it, the derivation must be traceable and open to correction,
  and a later run never overwrites a correction made by hand.
- **The day an entry speaks for** is stored apart from the day it was written.
  *Why:* an entry written today about last quarter is not fresh information.
- **An entry may supersede** an earlier entry of the same security. The
  superseded entry stays visible.
- **An entry may have an end day**, for example the last day of a buying block
  that the operator has set.
- **A headline, an event type and a tone** are optional on `evidence` and
  `event_result` entries, and every other kind refuses them. The chart draws
  only entries that have a headline. The news label `noise` is not among the
  event types. *Why:* an entry is what was judged worth keeping.
- **The tone** is the writer's reading of the news for the security, as -1, 0
  or +1, and not a computed figure. It is never a filter, a sort key or a
  signal. *Why:* the app gives no advice.

### 3. A retraction is an entry, not a deletion

A refuted finding is withdrawn by a new entry of the kind `retraction`, which
names the entry it withdraws and gives the reason. Both stay readable. *Why:*
a log that drops refuted findings lets the same premise be investigated again.

Anything that lets an entry vanish, a cleanup of superseded entries included,
is a change of this decision and not a detail of the code. A security that has
entries can therefore be neither deleted nor merged into another one
(ADR-0050).

### 4. Who wrote it, and what a machine extracted

The server takes the author from the credential of the request, never from its
body. The marker for machine-generated entries is reserved, and no caller can
set it.

An entry that a program extracts from a text is a proposal until someone
confirms it (NFR-10). It carries the marker and must name its source. Nothing
writes such an entry today, so there is no step to confirm one, and the thesis
state does not look at the marker. A path that writes such entries has to
bring the confirmation, and must keep an unconfirmed thesis out of the state.

When an entry is written from a news story, the server proposes the headline,
the event type and the tone (ADR-0056). The writer may change them, and the
write is the confirmation. The entry keeps the id of the news label that the
event type and the tone came from.

### 5. Every entry is journaled

The database refuses an entry that is written past the audit journal
(ADR-0017), and has done so since the migration that created the table. *Why:*
an agent writes most of the log. The journal does not replace the log. It
records that a write happened and who made it, and the log records what is
believed and on what evidence.

### 6. The operator sees the same log

The page of a security shows the entries as a timeline, newest first, each
with its kind and the quality of its source. The operator can add entries
there. Superseded, retracted and proposed entries are marked as such and never
hidden.

### 7. The four reads

The API and the MCP companion offer the same four reads with the same
parameters.

1. **All entries of one security**, newest first by the day they speak for,
   then by the time they were written. When a finding and its retraction speak
   for the same day, the retraction therefore comes first.
2. **Held securities that nobody has reviewed**: those with no entry for more
   than a given number of days, or with none at all. The days count from the
   day the newest entry speaks for, not from the day it was written.
3. **Entries that need a better source**: those whose source is not `primary`.
4. **Entries that are about to end**: those whose end day lies between today
   and a given number of days ahead, both days included.

### 8. The interface says when it changed

The API and the MCP companion have a read that lists what they offer and what
changed on which day, under a version number that rises with the changes. An
agent can ask it for the changes after a day. The list must match the router
and the companion's tools. *Why:* an agent reads the description of a tool
once, when it connects. Functions built for the agent stayed unknown to it,
and it asked for them again. ADR-0054's amendment of 2027-01-01 (point 4)
narrows this: asked for nothing more, the read answers a summary.

### What stays out

- **No booking, no import decision and no consistency check reads an entry.**
  Entries inform the operator and the agent.
- **Nothing fills the log by itself** from filings, feeds or company pages.
  That stays behind gate B3.3, the one for new data sources.
- **Predictions** are not part of the log. ADR-0055 decides them.
- **Full-text search across all entries** is put off, because it has a cost of
  its own. It reopens as a separate piece of work.

## Consequences

- The log only grows, and a repeated import leaves it untouched.
- The old note of a security stays as it is and is not turned into entries.
  *Why:* nobody can say for which day its text was true.

## Amendment of 2026-11-06: a headline, an event type and a tone on an entry

An `evidence` or `event_result` entry may carry the three, so that a chart has
something short to draw. §2 holds the rules, and §4 says what an entry takes
from a news story.
