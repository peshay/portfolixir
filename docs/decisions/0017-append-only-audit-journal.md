---
layout: docs
title: "ADR-0017: Append-only audit journal for financial writes"
description: Every financial write leaves one entry with its actor and the record before and after it, saved in the same database transaction. The database refuses a write that names no actor, and no entry can be changed or deleted.
---

# ADR-0017: Append-only audit journal for financial writes

- **Status:** Accepted
- **Date:** 2026-06-14
- **Amended:** three times in Sprint 16, once in Sprint 21, on 2026-11-04, on
  2026-12-24 and on 2027-01-01. The sections below state the rules as amended.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0017-append-only-audit-journal.md)

## Context

An agent may write financial data through the API and the MCP companion. A
wrong edit or deletion must then be found, traced to its author and put right.
The figures are derived from the transactions (ADR-0004), but nothing recorded
who had changed or deleted one, when, or what stood there before.

Writes come from the pages, the API and the import, through many contexts. A
rule to remember the journal is not enough while people and agents keep adding
ways to write.

## Decision

Every committed financial write leaves one entry in the table
`audit_journal`. It says who did what to which record, and how the record
stood before and after.

### One entry point, one transaction

`Journal.record/3` is the only function that writes an entry. The one
exception is the frozen code of old migrations. The business write and its
entry are saved in one database transaction, both or neither. *Why:* one
without the other is a false record.

A calculation or a read never writes an entry. *Why:* calculations stay pure
functions over the data they are given (ADR-0011).

### What the database enforces

**The journal is append-only.** Triggers refuse every UPDATE, DELETE and
TRUNCATE of it. *Why:* the application owns the table, so taking rights away
from it would not hold.

**No write without an actor.** A guard on each journaled table refuses a write
while the transaction has no actor set, or an empty one. Only
`Journal.record/3` and those old migrations set the actor, and it is cleared
after the write. *Why:* a new way to write that forgets the journal fails at
once and leaves no silent gap.

Only a data-only restore, into tables that already stand, and a deliberate
data-fix migration may switch these triggers off, and they must do so openly
with `session_replication_role = replica`. Nothing else in the application may.
A restore of a full dump needs no switch, because it creates the triggers after
the rows. A database superuser can still get around them, and that risk is
accepted.

### Who the actor is

Every public function that writes takes an `Actor` as its first argument,
never through the process dictionary. A test lists the few exceptions, such as
background jobs, with their reasons.

The kinds of actor are a closed list: the operator on the pages, an API token
that may write, a read-only token, an import, and a job of the system. No
token is read-only today (ADR-0054 §1). A new kind needs an amendment of this
record. A later sync with outside providers is expected to add one for each
provider.

A change that a person or a token makes carries their actor, and what an
import creates carries the import's. The system's actor is for what the system
does by itself, such as creating the built-in classification trees once.

### What is journaled

- **Committed writes only.** A refused write leaves no entry.
- **One request that leaves the instance.** A logo fetched from a web address
  that someone gives is recorded before the request goes out (amendment of
  2027-01-01).
- **Imports and category assignments one by one.** An imported booking leaves
  its own `create` entry under the import's actor. A bulk assignment of
  categories leaves one entry per security, and all of it is saved or none.
- **Four operations:** `create`, `update`, `delete`, and `upsert` for a write
  that cannot say whether it inserted or replaced.
- **A closed list of fixed codes for the kinds of record,** never module
  names. *Why:* older entries stay readable when a module is renamed.
- **What-if writes, once there are any.** The column `scenario_id` is reserved
  to mark them, and the journal leaves marked entries out unless asked.
- **Nothing from before.** Writes made before a table was journaled have no
  entry, and none was added later.

### What `before` and `after` hold

- `before` is the stored row, read again under the lock that the write itself
  takes, and the write starts from that row. *Why:* two writers who had read
  the same older state would otherwise both claim it.
- `after` of an update is the stored row, read again after the write.
- `after` of a delete is null. The deleted record is in `before`.
- An update or a delete of a row that is gone answers "not found" and writes
  nothing. An upsert whose earlier row is gone inserts it afresh, with no
  `before`.
- An update that changes nothing writes no entry, whoever the writer is, and
  marks no derived figure as outdated.
- A create whose insert yielded to a row that another writer had stored first
  wrote nothing, so it leaves no entry.
- Decimals are stored as text, never as floats (ADR-0003). A value of an
  unknown type raises an error. *Why:* a new field must not go missing from
  the journal unnoticed.

### What is not journaled

Quotes and exchange rates that the sync fetches are not journaled. *Why:* they
are market data taken from a source, not records that a person or an agent
wrote.

The exemption belongs to the writer, not to the table. When the operator or
the agent writes a quote, it is stored as manual and journaled with the close
it replaced. Releasing manual quotes back to the provider's data is journaled
too. The only other writer that may store quotes without an entry is the
security merge, which lists the quotes it moved or dropped in its own
append-only record (ADR-0050 §13).

The quote table therefore has no guard, and a test holds which code may use
the exempt writers. The tables that only say what a view covers have no guard
either, and ADR-0018 §5 says which of their writes are journaled. The tables
without a journal and the tables without a guard are two closed lists, which
grow only by a decision in a record.

If the API ever stores idempotency keys, to recognize a repeated request, they
are not journaled either. *Why:* they are operating state.

### Reading the journal

The journal can be read through the API, the MCP companion and a page
(ADR-0022). All three read one page of it, bounded in entries and in bytes. An
entry whose values do not fit stays on the page and says their size. *Why:* a
few dozen large entries stopped the page and the API (#1503).

### Rollout status

Complete: every context that writes financial data is journaled.

## Amendments

### Before-images under the write's lock, and no entry for no change (Sprint 16, F49, G02)

- **F49:** `before` is read under the write's own lock.
- **G02:** an update that changes nothing writes no entry.

### Two resource codes for the lifecycle merges (ADR-0050 §13)

A merge leaves an entry with the code `merge_record`, and each import hash it
retires leaves one with the code `retired_import_hash`. Their tables are
append-only and guarded as well.

### The quote exemption covers the sync writers only (Sprint 16, T-9)

See "What is not journaled".

### A logo write someone asked for, and the default view, name their actor (Sprint 21, H61, T-16)

- **Logos:** setting, removing or searching a logo again on request carries
  the actor of whoever asked. *Why:* setting a logo by its web address sends
  the server to a host that the caller chose, and the entry names that host.
  The background search and the check at startup carry the system's actor.
- **The default view** is journaled under whoever sets it. It is a preference,
  so a change marks no derived figure of a portfolio or a security as
  outdated. Its table has no guard, because the system keeps settings of its
  own there without an actor.

### Amendment (2026-11-04): a delete's `after` is null

1. **The rule:** `after` means what stands after the write, so it is null for
   every delete.
2. **The cut-over:** entries written before the release that brought this rule
   are never rewritten. Their `after` repeats the deleted record or shows an
   emptied set. The deleted record is read from `before` in both cases.
3. **One place:** `Journal.record/3` sets it for every writer.
4. **Agent-visible:** the API reference describes the rule and the two older
   shapes.

### Amendment (2026-12-24): which restore needs a switch, and a create that yielded

The record had said that every restore switches the triggers off ("What the
database enforces"). A create that stored nothing leaves no entry ("What `before`
and `after` hold").

### Amendment (2027-01-01): a logo request is recorded before it leaves, and a page is bounded in bytes

1. **Logo requests (#1501):** setting a logo by its web address leaves an entry
   with the code `logo_fetch` under whoever asked, filed under the security. It
   is saved on its own before the request goes out, so it stays when no image
   is stored. *Why:* only the stored logo named the host, so a request that
   brought no image left no trace, although the host had heard from the server.
2. **The host alone:** the entry never holds the address. *Why:* a path or a
   query can carry a credential, and no entry can be deleted.
3. **What counts as leaving:** the lookup of the host's name does. An address
   that is refused without one leaves no entry, because nothing left.
4. **No figure moves:** the entry marks no derived figure as outdated.
5. **Reading (#1503):** see "Reading the journal".

## Consequences

- A wrong edit or deletion is put right by hand from its entry. Nothing is
  undone automatically.
- The journal grows without limit. How long entries are kept is not decided
  and needs a record of its own.
