---
layout: docs
title: Audit journal
description: "Look-up page of the Portfolixir handbook: Audit journal."
lang: en
lang_en: /handbook/audit-journal.html
lang_de: /de/handbook/audit-journal.html
kind: lookup
order: 22
---

## What you see here

The Audit journal lists every change made to your financial data, newest first. Each row says when it happened, in UTC to the second; who made it, Operator, Agent with the token's name beneath, Import or System; the operation, Created, Changed, Deleted or Created or replaced; and the entry it touched, linked to its page where it has one. The Change column says in one line per field what stood before and what stands now, with the stored values folded beneath. Chips for actor and operation, a select for the kind, a "Since" date and a box for what-if scenarios narrow the list, and a link your agent hands you opens exactly the rows it read. The page only reads: nothing on it changes the journal.

{% include screenshot.html name="lookup-audit-journal" alt="The Audit journal with its filters above a list of entries, the newest first." caption="Each row says when, who, what was done and to which entry; the Change column says what changed." %}

## What you can do

- [See who changed what, and when](#audit-journal)
- [Narrow the list by actor, operation, kind or date](#audit-journal)
- [Follow the whole history of one entry](#audit-journal)
- [Open the rows your agent read from the link it hands you](#audit-journal)
- [Load older entries, a page at a time](#audit-journal)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Audit Journal

Every change to financial data is recorded in an append-only audit journal in the
same database transaction as the change itself, so any create, edit, or deletion
stays attributable (who and when) and reversible by inspection (before/after
values) — the safety net for letting an agent write data through the API/MCP.
Market-data sync (quotes and exchange rates) is operational and is not journaled.
The journal is queryable through `GET /api/v1/journal` and the matching
`portfolixir.journal.list` MCP tool (see
[API and MCP](/integration/api-and-mcp.html)). It covers every area that writes
financial data: securities and the quotes someone enters, portfolios, cash
accounts and depots, bookings (an import's included), classifications and SOLL
plans, tax records, research notes and events, policy rules, merges, and
buckets and views, and the default view the pages open on. A logo someone
sets, removes or searches again names who did; only the background logo
discovery is journaled as a system job. A logo an agent sets by its web address
leaves an entry of its own, "Logo fetch", before the request goes out: it names
the agent and the host, and it stays when no image comes back.

**The Audit journal page** (`/journal`, the last entry of the menu's
Maintenance group) shows the same journal on screen. It lists every
entry newest first: the time in UTC to the second, who made the change
(Operator, Agent with the token's name beneath, Import or System), the
operation (Created, Changed, Deleted, Created or replaced) and the entry —
its kind, its id and its name — as a link to the page it is read on where
it has one (a booking, which has no page of its own, links the history).
The Change column says each changed field in one line, "name: ~~Festgeld~~ →
Festgeld Plus", with the stored before and after values folded beneath
under "Stored values", reduced to the fields that changed; a created entry
folds every stored value, and a deletion reads "deleted, with every value"
and folds every value the record held. Chips filter by actor and by
operation, a select by kind, a date field "Since" beside it keeps the
entries written after that day began (UTC), and a checkbox includes
persisted what-if writes; "Only this entry" beside a row lists that one
entry's history.
These are exactly the API's filters, and each is written into the address
(`/journal?actor_type=api_token_rw&operation=delete`), so a link an agent
hands over opens the rows it read, and the page and the API list the same
entries. A cut the agent hands over opens as itself, a date
(`/journal?since=2026-10-28`) or an instant, its cursor included; the page
lists that slice newest first, where the API answers it oldest first. The
basis line restates the order, the cut ("since 2026-10-28 (UTC)"), the
count, the filters and that times are UTC. The page shows the newest 100;
"Show older entries" adds a page at a time, within the cut, up to the API's
maximum of 1000, beyond which a filter or a later "Since" reaches older
entries. The stored values of one page are at most 4 MiB together; of a larger
page the largest entries say "Stored values left out for their size" with the
size before and after, and "Only this entry" gives them a page with less
beside them. On a phone each entry is a two-line row. The page
only reads; nothing on it changes the journal.

Deleting a cash account, a depot or a security never takes anything with it
silently (ADR-0050 §11). A row that bookings still reference — or, for a
security, quotes, research notes or events — is not deleted at all: merge it
into the one you keep instead. An unreferenced row's bucket links, position
overrides and category assignments are removed first, each through its own
journaled writer, so the journal shows every membership the deletion ended.
A delete that meets a change another write is making at the same moment
keeps the row and says so on the page — "\<name> changed while it was being
deleted; nothing was deleted. Try again." — and trying again decides; over
the API it is a `409` with nothing deleted.
