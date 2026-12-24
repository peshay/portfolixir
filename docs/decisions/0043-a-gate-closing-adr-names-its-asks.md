---
layout: docs
title: "ADR-0043: an ADR that closes a decision gate names the asks it answers — and the ones it does not"
description: 'A decision record that closes a gate lists what the gate was opened for. Each ask is marked answered or deferred, with a reason for every deferral. Otherwise nobody notices a forgotten ask, because every later check holds the work against the record.'
---

# ADR-0043: an ADR that closes a decision gate names the asks it answers — and the ones it does not

- **Status:** Accepted, signed by the owner on 2026-08-18 because it changes
  how the project decides
- **Date:** 2026-08-17
- **Amended:** 2026-12-24
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0043-a-gate-closing-adr-names-its-asks.md)

## Context

A decision gate opens when the owner asks for something, often for several
things at once. An architecture decision record (ADR) closes it later. The
owner signs that record before the work starts
([ADR-0026](0026-epic-batch-workflow.html), step 1), but nothing checked that
it answers everything the gate was opened for.

Gate B3.2 showed the cost. On 2026-08-12 the owner asked for two things:
derived values should be kept, and the write that makes one outdated, or a
schedule, should trigger its recomputation, so that no reader waits for it.
[ADR-0039](0039-durable-derived-values.html) decided the first and did not
mention the second, which nobody had rejected. The build, the review and the
close-out all held the work against the record, so none of them noticed.

## Decision

**An ADR that closes a decision gate carries a short list of the asks that the
gate was opened on. Each ask is marked answered or deferred, and every deferral
has a one-line reason.** *Why:* every other check compares the work with the
record, and only the list says what was asked. Without it, an ask can be
dropped in silence.

1. **The list names its source:** the feedback triage, the section of the
   product brief or the issue that recorded the asks. *Why:* a reader can then
   check the list against what was really asked.
2. **Every ask gets a verdict.** It is *answered by this ADR*, with the
   section, or *deferred*, with the reason and, where there is one, the gate
   or issue that it moves to. Leaving an ask unmentioned is not allowed.
3. **A deferral is written down in the record.** *Why:* the close-out and the
   next planning round can then see it.
4. **The list is checked when the gate is signed, not later.** *Why:* the
   owner who signs is the last person who still remembers what was asked. The
   signature then covers that, and not only whether the record is consistent
   in itself.

### What this is not

- The asks are not acceptance criteria. Those stay with the stories.
- Only an ADR that closes a gate carries the list. A record of a choice that
  nobody gated has no asks to name.
- The rule adds no gate, no step and no document. *Why:* a section in a record
  that is written anyway is cheap enough to last.

### Retroactive application: exactly one

ADR-0039 is the only older record to which the rule was applied, because its
missing half is the reason for the rule. No other record is reopened. *Why:*
checking all of them would cost more than it saves, and the rule is meant to
prevent a dropped ask, not to look for old ones.

## Consequences

- The owner who signs a gate has a list to check the record against. Reading
  it is faster than recalling the asks.
- The rule can be met in name only, because a record can call an ask answered
  when it is not. The rule does not prevent that. It turns a gap that nobody
  sees into a false statement that a reader can find.

## What this does not decide

- Whether a gate should carry only one ask. The rule works either way.
- What may be decided. The scope, the scope ladder and the permanent non-goals
  in `AGENTS.md` are not touched, because this rule is only about how a
  decision is recorded.

## Amendment of 2026-12-24: a shortened record keeps the deferred asks

The list is complete when the gate is signed. A record that is shortened later
keeps the asks that were deferred and links to the text as signed, which holds
the whole list. *Why:* the answered asks have done their work once the owner
has signed, while a deferred one still has to be found.
