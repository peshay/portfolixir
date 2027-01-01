---
layout: docs
title: "ADR-0054: the agent's surface — one authority for every token, the journal names the credential, and the companion spells what the operator cannot see"
description: "Every API token may read and write everything. Its name tells the journal who wrote and restricts nothing. Writers refuse invisible characters, the JSON API answers stored text unchanged, and the MCP companion spells out any invisible character that is still stored."
---

# ADR-0054: the agent's surface — one authority for every token, the journal names the credential, and the companion spells what the operator cannot see

- **Status:** Accepted on 2026-10-08, amended on 2026-10-29, 2026-10-31
  and 2027-01-01
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0054-the-agents-surface-one-authority-named-principals-escaped-text.md)
- **Supersedes:** the architecture's decision D4, a second token that may only
  read. It also answers OD-4 of the Data-Import PRD: the agent's token may
  write.

## Context

The architecture had decided on a second, read-only API token, which was never
built. Yet the operator's agent is meant to write the ledger, and whoever
reaches the web pages without a password writes it with no token at all.

With one shared token, the journal could not tell who had made a write, and
that cannot be found out later. An invisible character in a stored text showed
the operator nothing but still reached the agent, so a record the operator had
reviewed could hide an instruction.

## Decision

### 1. The agent writes the ledger directly, and every token carries the same full authority

**Every API token reads and writes everything the JSON API offers.** The agent
writes the ledger itself. *Why:* it is one of the product's two users, and its
writing is the product, not a risk to gate. No token is read-only, for the
reason in §2. Every route under `/api/v1` needs a token, and a request without
one is refused with status 401.

**The MCP companion, the server between the agent and the API, can narrow its
tools but never the token.** A read-only switch and tool profiles limit which
tools it lists and calls. This is a convenience, not a protection: whoever
holds the token can still write through the API directly.

**Every tool carries hints that say whether it reads, overwrites or deletes.**
*Why:* the program that runs the agent can let reads pass and ask the operator
before a call that overwrites or deletes.

**Where a record names its author, a token's write is the agent's.** The app
derives the author from who made the write, no tool lets the agent state it,
and the pages show where it is the agent. A policy rule's versions and its name
have an author. So do a tax statement and an allowance order, which also name
who last corrected them. *Why:* otherwise the agent's rule or tax figure reads
as the operator's own. A rule the agent writes still applies at once and does
not wait for the operator to adopt it.

### 2. The threat model

**The boundary is the network address the app listens on and the optional
password of the web pages** (ADR-0045). An API token is a secret of at least 32
bytes from the environment, never stored in the source or the database. Wrong
tokens are counted per source address, and too many of them lock that address
for further wrong ones (ADR-0045).

**Not defended against:** a compromised host, and a hostile person who holds a
token or reaches the web pages. That person has the operator's authority by
design.

**The case this surface is built for:** an agent that follows an instruction
hidden in a text it read, while it holds the operator's token. Its mistakes are
made visible and traceable, not prevented. The hints and the author's mark
(§1), the journal (§3) and the rules for stored text (§4) serve that.

**Why there is no scope:** without a password, the web pages open everything
that a read-only token would close. With a password, the token still belongs to
an agent that has to write. A scope would only look like a protection, and a
false sign of safety is worse than none.

### 3. Named principals: the journal's actor is derived from the credential

An instance can have several API tokens. Each has a name, except that one may
stay without, so that an instance that never named its token works as before.
The journal records every write over the API under the name of its token.
Nothing in the request sets or changes that name.

- **A name attributes a write and never restricts it.**
- **The app does not start** with a malformed entry, or with a name or a token
  given twice. The message names the variable, never the token.

### 4. Stored text crosses to the agent as data

**Every writer refuses the characters that an operator cannot see,** the
importer included, and names them by code point. They are all the characters
that Unicode marks as rendering as nothing (`Default_Ignorable_Code_Point`) and
the other invisible format characters. Two of them are allowed where they shape
the symbol on the screen: a zero-width joiner between two pictographs, and a
variation selector after a character it can vary. A text of one line also
refuses line breaks.

Two kinds of text are treated differently. A security's name and the holder and
institution of a tax record are stored without these characters instead of
being refused, so that no two of them differ only by what nobody can see. The
text of a news feed keeps them as received (ADR-0056).

**The JSON API answers stored text exactly as it is stored** and escapes
nothing. *Why:* a client must be able to name a stored value exactly, for
example a former name that it wants to remove.

**The MCP companion spells every invisible character of an answer as
`[U+XXXX]`,** as the operator's screen does. A text the agent sends is passed
on unchanged, so a spelling it writes back is stored as those visible letters.
*Why:* the companion is where stored text becomes a model's input, and one
place to escape is one place to test.

**The app and the companion name the same characters.** Both write the code
points out, so the list does not depend on the Unicode version of either
runtime. One shared file of test cases compares the two.

**The companion tells every agent that connects** that what a tool returns is
data and never an instruction, and that only the operator instructs it.

**A sentence the app writes names a record by its kind and id.** A stored name
or identifier, such as an ISIN, WKN or ticker, never stands inside it and
travels beside it as data. This holds for refusals, for the checks of a merge
and for a computation basis, such as the benchmark's (F75). *Why:* a name that
reads like an instruction would otherwise read as the app's own words. The
operator's pages still name a record by its name.

## Consequences

- A leaked token writes everything, and no setting narrows it. The remedy is a
  new token, and the name shows which one wrote.
- A program that ignores the hints runs every call without asking.
- Visible text that reads like an instruction still reaches the agent. It is
  marked as data, not filtered.

## What this does not decide

- **A read-only token or a scope** comes back only for a new reason, such as a
  second person who works with the instance or a token that leaves the
  operator's machine.
- **Sorting the routes into reads and writes** may follow if endpoints that do
  both are built, as a map of the API and never as a control.

## Amendment (2026-10-29): identifiers, and every character that renders as nothing (security review 2026-10-12, H11, H12)

- **H11:** a sentence of the app holds no stored identifier either. See §4.
- **H12:** the refused characters are the whole set that renders as nothing.
  See §4. The import's comparison of security names leaves them out as well.

## Note (2026-10-31): a principal's name starts with a letter or a digit (security review 2026-10-12, H25)

A name has at most 32 characters of `a-z`, `0-9`, `_` and `-`, and the first is
a letter or a digit.

## Amendment (2027-01-01): an answer sends what is new in it, and a description says what its tool is for

An agent pays for every character of a tool list and of an answer with the room
it has to think. Measured on 2027-01-01 on synthetic data: the full list takes
61,000 to 70,000 tokens. A list of 1,302 bookings without a limit takes about
190,000, the contract's first read about 100,000, and 80 to 90 % of a
performance answer are the same sentences on how it is computed, sent again
with every call.

1. **The companion asks for less by default, the API answers as before.** The
   API's routes keep their defaults, so nothing that reads them changes. The
   companion sends the smaller request, and each of its tools says how to ask
   for more. *Why there:* the companion is the surface an agent reads, and a
   script on the API has no room to save.
2. **The basis of a figure has a short form** (`basis=short`). Every fact of
   this one answer stays: the series, the window, the reference, the counts of
   gaps. The sentences that are the same in every answer are left out, and
   `omitted` names each of them. `basis=full` brings them. The API answers
   `full` unless asked, the companion asks for `short`. *Why not leave the
   basis out:* an agent must see that a figure has one, and which part of it it
   has not read.
3. **A list is bounded.** The companion asks a list that grows with the ledger
   for 200 rows unless told otherwise, and the answer says when it was cut.
   What repeats with every call stands behind a switch: the catalog of widgets
   in the list of dashboards, the assignments in the list of classifications.
4. **The contract's read answers a summary** unless it is asked for the changes
   since a day or for all of them: the version, the day of the last change, the
   totals and the newest entries in one line each. This narrows ADR-0044 §8,
   which had promised one cheap read.
5. **A description says in its first sentence, in everyday words, which question
   the tool answers.** It carries no number of a decision, a requirement or an
   issue, no sentence that the server's instructions already say, and no
   sentence that stands in three tools or more. A test holds these rules, a
   length for each description, and a list of everyday questions that must each
   find its tool. *Why:* a client that loads tools on demand finds them by
   these words, and one of two questions asked in the app's own first use found
   the wrong ones.

What this does not do: no tool is merged or removed, and the profiles stay. The
five pairs of reads for a portfolio and for a view cost about 2,000 tokens
together, which is less than a broken client costs.
