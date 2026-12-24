---
layout: docs
title: "ADR-0056: the news layer — feeds fetched, matched and deduplicated by rule inside the app, labelled by a model outside it"
description: "Portfolixir fetches registered news feeds, files each item by rule, groups duplicates into stories and serves short lists to the agent. No model runs in the app: an outside labeller writes proposals. Items leave after 90 days; what lasts is a confirmed research entry."
---

# ADR-0056: the news layer — feeds fetched, matched and deduplicated by rule inside the app, labelled by a model outside it

- **Status:** Accepted, amended on 2026-11-06, 2026-11-07, 2026-11-08,
  2026-11-09, 2026-11-12 and 2026-11-24
- **Date:** 2026-11-05
- **Answers:** gate B3.3 (data acquisition), for news feeds only
- **Builds on:** ADR-0002, ADR-0003, ADR-0044, ADR-0048, ADR-0054
- **Full text as signed:**
  [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0056-news-layer-fetched-matched-stored-labelled-outside.md)

## Context

The operator's agent read each morning's news in full. Most of it was
duplicates, items about another company with a similar name, and sources the
agent then discounted. Every run repeated that work, and nobody saw a dead
feed, because a quiet morning looked the same.

Fetching news inside the app is data acquisition, and gate B3.3 kept that
closed until a decision covered sources, failures, retention and health. Four
things were fixed before the choice: the app runs and calls no model, it keeps
no raw news archive, extracted data is a proposal until someone confirms it
(NFR-10), and every API token carries the same authority (ADR-0054).

## Decision

### 1. What the app does, and what it does not

The app fetches the feeds that the operator or the agent registered, files
each item under a security or a category by rule, groups duplicates into
stories and serves the stories. The store is a staging area: only what someone
judged relevant becomes lasting knowledge (§8). The app runs no model (gate
B3.8 stays closed), scores no source, ranks nothing by sentiment, delivers
nothing and guesses no assignment. *Why:* fetching, filing and grouping need
no judgment, and the judgment stays outside, where it can be replaced.

### 2. Feed classes and identity

- An `issuer` or `regulatory` feed belongs to a security, a `thematic` feed to
  a category. Its items land there, whatever their titles say.
- An `aggregator` feed belongs to nothing, so a matcher reads its items. An
  item that names one security is assigned to it, one that names none stays
  `unassigned`, and one that names several stays `ambiguous`. The matcher
  never guesses.
- The matcher knows a security by its ISIN, its WKN and its aliases. An alias
  is a literal name that may ask for another word in the same sentence; a
  regular expression is refused. *Why:* a pattern from input, run against
  foreign text, can stop the server, and nobody can review it.
- When any of these names change, the open items of the last 7 days are
  matched again.
- The news universe is every security that is held, has a target weight above
  zero or carries the watch flag, so that one can be followed before it is
  held. Exchange-traded funds are not matched, because their names also fit
  news that is not about the fund.
- An aggregator's item must name its publisher, else it is dropped and
  counted, because it could not be rated. No redirect is followed to find the
  publisher, because the app would then request a host it did not choose.

### 3. Sources and their tier

A domain is rated `primary`, `secondary`, `awareness` or `blocked`. A rating
covers the subdomains too, and the closest rating decides. An unknown domain
is `awareness`, and items of a blocked one are dropped and counted. A later
import or seed never overwrites a rating by hand. A new rating also reaches
the items already stored (E1).

An item of an issuer or regulatory feed is `primary` whatever its domain's
rating, unless the domain is blocked. Every other item is at most `secondary`.
*Why:* the first comes from the source itself, while an aggregator's item only
claims its publisher.

The items of a story give a research entry its source quality: a primary item
gives `primary`; two different secondary sources that came through two
different feeds give `secondary_multi`; any other secondary item gives
`unverified`; the rest give `awareness`. A name and its subdomain count as one
source when one rating covers both. *Why:* a single feed cannot corroborate
itself by naming two publishers.

### 4. Data model

- An item keeps a title, a link and an excerpt of at most 600 characters,
  never the article.
- Two items under one security or category and in one language are linked when
  their titles are equal or similar, and both their publication times and the
  times the server first saw them lie within 72 hours. Titles are similar when
  at least 0.8 of the distinct words of the two titles stand in both. A story
  is everything linked, directly or through others. Both numbers are settings,
  and the stored stories are grouped by them.
- Lower-tier items never join two primary stories into one, because a chain of
  similar headlines could then hide an issuer's newer story. A group of them
  that is linked to several primary stories joins exactly one, the one seen
  first.
- When stories merge, the id of the story with the best tier survives, then
  the id of the one seen first. *Why:* the agent knows a story by its id, and
  foreign items must not make a primary story's id vanish.
- One item gives the story its title, link and time: the one of the best tier,
  then the one the server saw first, then the earliest published. *Why:* the
  publication time is only the feed's claim.
- What is still equal is decided by the link, never by an id, so the same
  items always give the same stories.

### 5. Fetching and failure

- Without an enabled feed the news layer sends no request.
- A fetch on demand, from the screen and by the agent, is decided and not
  built yet.
- A feed's URL is https, holds no login and leads to a public address. Its
  host name is resolved and checked at registration and before every fetch,
  and only a redirect on the same host is followed. *Why:* the URL is input,
  so a feed could otherwise make the app request an internal host. One gap
  stays: a name that changes between the check and the connection can pass.
- A feed that fails never stops another.
- The operator's contact address comes from the environment and goes only to
  `sec.gov` and its subdomains, because the SEC asks for one and every other
  host would learn who the operator is. Without it, no feed there is fetched.
  They share a limit of ten requests a second.
- A publication time in the future counts as the time the server first saw the
  item. An item older than the retention window is not stored, only counted.
- A feed stores at most 200 items in 24 hours, in its own order. The rest are
  counted as dropped.

### 6. Health: a dead collector is visibly dead within a day

A feed without a successful fetch for 24 hours reads `stale`. The health read
also counts items that were dropped, that found no security or that still lack
a story. A feed with at least 50 items in 30 days and none kept as a research
entry is flagged for its low yield. Nothing disables a feed by itself: the
operator decides.

The health read is also to give the number of unlabelled stories and the time
of the last label, so that a labeller that stopped shows. That is not built
yet.

### 7. Labels: written from outside, never required, never hiding a primary story

- An outside model labels a story with the kind of event or as `noise`, with
  its weight (materiality, 0 to 3), its tone and the model's confidence. The
  label is a proposal (NFR-10): it is marked as machine-generated and names
  its model and prompt version.
- The one write is closed: a field outside its schema is refused by name, so
  it can write nothing but a label. *Why:* the schema is the hard limit on
  what the labeller's model can change.
- **A label may sort, but it never hides what is certain.** Issuer and
  regulatory stories appear whatever their label says; a filter by materiality
  acts on the others only. Tone is never a filter or a sort key, and a
  suggested security never moves an item.
- Without any label, every read still works.
- A read uses one prompt version: the one the caller names, else that of the
  label **created** last. *Why:* two prompts do not share one scale, and
  correcting an old label must not switch every read back. Within that version
  the label written last counts, then the one with the smallest model name.
- The labeller has its own named token with the same authority as every other
  one (ADR-0054). Its profile in the MCP companion lists only its two tools;
  that narrows the tools, not the token. No scope was added, because the model
  never holds the token: it answers a script on the operator's machine, and
  the script writes labels only.

### 8. From story to knowledge

- A story becomes knowledge only when the agent or the operator writes a
  research entry from it. The news layer writes no entry, event or prediction
  by itself.
- An outside agent may still write an `evidence` entry from news it read
  itself (convention N1). From a story, the server fills the entry in (D6) and
  the caller writes its text. The caller may change the kind, headline, event
  type and tone. The date, the link and the source quality belong to the
  story, and sending one is refused. *Why:* a write must not claim a better
  source than the story has.
- The entry's date is the publication day on the instance's calendar, not the
  UTC day.
- Every item of a kept story outlives retention. Keeping it again appends a
  second entry, because the log is append-only.
- A story or an item that is not filed under that same security is refused.
- An event may name one item as its source and takes its link and source
  quality. Either of them sent beside the item is refused, never dropped in
  silence. The event does not keep the item from retention; only a research
  entry does.

### 9. The agent's surface

- The agent reads a digest of what is new, a list of stories or a single
  story. By default the digest may cost 800 tokens (100 when nothing is new),
  a list page of 20 rows 1,500 and a single story 400, because the agent pays
  for every token. So a list row carries no excerpt, and an answer that was
  cut says so.
- Every read and write of the news layer refuses, by name, a parameter or
  field it does not take, so that nothing the caller sent is dropped in
  silence.
- The digest has one row per security with something new. The row gives the
  highest materiality, at most two event types, the most material first, and
  one top story: the one of the best tier, and only then the newest.
- Unless the caller asks for more, the digest leaves out a story from an
  aggregator or a thematic feed that has no label or a materiality below 2. It
  counts what it hid apart from what was quiet, so that hidden news does not
  read as calm.
- `news.list` takes an optional filter by event type. That is not built yet,
  so the parameter is still refused.
- What is new since a given time is read from when an item entered its
  security or category, so an item matched late is not missed. The time a read
  gives as its own position lies behind the server's clock by as long as a
  fetch may take. *Why:* an item stored late is then read twice rather than
  never.
- **The digest's cursor is at-least-once.** The server keeps one confirmed
  position per named consumer. Reading moves nothing; only a cursor issued to
  that consumer moves it, and only forward, so a run that broke off reads
  again.
- `news.assign` files an aggregator's item by hand or gives it back to the
  matcher. An item that its feed binds or that a research entry keeps is
  refused.
- The security's dossier names its newest primary story at any age, so that a
  quiet security does not look like a dead feed.
- Titles and excerpts are foreign text. Markup and control characters are
  removed before they are stored, and an invisible character is kept and
  spelled out. The tools return them as data, never as instructions
  (ADR-0054).

### 10. The human view

A News page and a tab on the security's page show what the agent sees, through
the same reads. Opening the page moves no consumer's position. Its one write
files an item from the queue; feeds and sources are only shown. The queue
shows the first 20 items of each kind and says so when there are more. The
page is also to show the count of items that lack a story, which is not built
yet.

The chart pins only research entries with a headline, never a story or an
item.

### 11. Two sprints

The first half brought the feeds, stories, health and a digest without labels
or a cursor, for the agent only. The second brought labels, the cursor, the
way into the research log and the human view.

### 12. Retention

- An item leaves 90 days after the server first saw it, unless a research
  entry keeps it. The items of a removed feed stay as long. A story follows
  its items. Labels are kept without limit.
- Feeds, sources and a security's aliases and watch flag are master data and
  journaled, and so are labels and an assignment by hand. Fetched items,
  stories and what is kept beside them (counters, hashes, the consumers'
  positions) are not. *Why:* they come and go by themselves and record no
  decision.

### 13. The asks, answered and deferred (ADR-0043)

Gate B3.3 asked for sources (§2, §3), failures (§5), health (§6) and retention
(§12). The rest waits, each part for a decision of its own:

- following an aggregator's redirect to the publisher (§2);
- one story across languages, which would need a translation or a model;
- the two open questions D5 and D10;
- a scope on the labeller's token: only a new reason in the sense of ADR-0054
  reopens it;
- every other kind of data, such as bank, broker and wallet sync (idea F13) or
  price indexes: this record leaves gate B3.3 closed for them.

### 14. Acceptance

The tests cite these by number.

1. The class or the matcher files every item (§2).
2. The digest, the list and a single story hold their budgets (§9, C5).
3. Duplicates in one language become one story (§4).
4. An item shows within its feed's interval plus 5 minutes.
5. A silent feed reads `stale` (§6).
6. The label's write is closed, and the journal names the token (§7).
7. No label hides an issuer or regulatory story (§7).
8. Every read answers without labels (§7).
9. Excerpts stay short, and expired items are gone (§12).

## Consequences

- The app sends requests to the hosts of registered feeds. A feed that is set
  up wrongly shows in the health read.
- A label can be wrong. It can sort an issuer's story low but never hide it;
  it can hide an aggregator's story until the caller asks for more.
- Two publishers under one rated domain count as one source, so the source
  quality can be too low but never too high.

## Amendment of 2026-11-06: the owner's shape

The store is a staging area, and only what is relevant lasts (§1).

- **A1.** A feed is XML from a host the operator does not control. The parser
  reads RSS 2.0 and Atom 1.0 only, makes no atom from a name, refuses a
  document type declaration, resolves no declared entity, and caps bytes,
  depth, items and time.
- **A2.** What lasts is a research entry with a headline, an event type and a
  tone (§8). Only that is drawn on the chart (§10).
- **A3.** A feed's yield is visible (§6), and a flooding feed is capped (§5).
- **A4.** The layer was built in two halves (§11).

## Amendment of 2026-11-07: what the first sprint needs, and nothing decided by order

- **B1.** The writes for feeds, ratings, aliases and the watch flag came with
  the first half (§11), because a fetcher needs feeds. Each refuses a field it
  does not know.
- **B2.** A feed's URL is checked with name resolution, every time (§5).
- **B3.** The same items give the same stories, in any order (§4). Only the
  caps on a flood depend on an order (§5, F2).
- **B4.** The server's clock decides what is new and what expires, never the
  feed's claim (§5, §9, §12).
- **B5.** An aggregator's item is never primary (§3).
- **B6.** The scheduler runs where the quote sync runs and has no switch of
  its own: an enabled feed is the switch (§5). *Why:* a second switch would be
  one more setting to forget.
- **B7.** Items and stories are not journaled; master data and hand writes are
  (§12).
- **B8.** This record opens B3.3 for news feeds only. The one registered
  fetcher may reach only the stored feed's own host. The gate's sentence in
  `AGENTS.md` changes together with the code, never ahead of it.

## Amendment of 2026-11-08: what the closing act found

- **C1.** Lower-tier items cannot chain two primary stories together (§4).
- **C2.** A merged story keeps the id of the best tier (§4).
- **C3.** What is new is read from when an item entered its security or
  category (§9).
- **C4.** A feed's yield was left out until a story could be kept (D7).
- **C5.** The digest says what it left out, and its default fits its budget
  (§9). A budget is measured on the text the companion returns, with every
  invisible character spelled out.
- **C6.** The operator's contact goes to the SEC only (§5).
- **C7.** The error count covers the server's current and previous day, so it
  can reach back 48 hours.

## Amendment of 2026-11-09: what the second sprint decided

### D1. The label's write

A second label of the same story, model and prompt version replaces the first,
and the journal keeps the old one. No foreign key holds what a label names,
because labels outlive stories and must never block the merge or removal of a
security (§7). The confidence is a decimal string, and one with too many
places is refused, never rounded.

### D2. One prompt version per read

See §7. The digest cannot be cut at a lowest tier, because its count of hidden
stories would miss what that left out.

### D3. The consumer's cursor

See §9. A long digest is paged, and only its last page carries the cursor. A
cursor is signed with a key derived from the server's secret, so no key is
stored. A story labelled after the confirmed position is new to that consumer;
a read since a given time does not bring it back. The number of consumers is
capped, because an agent could name a new one on every run, and one not
confirmed for 90 days is dropped. A new consumer starts 24 hours back, as a
digest without a given time does. A name is a bookmark, not a principal: every
token may use it.

### D4. An assignment by hand

See §9. When an item leaves and its story splits, the label stays with the
part that keeps the id. Every news write locks its securities before any news
row, as a merge of securities does, because writes that lock in different
orders would block each other.

### D5. An open question: no suggestion reaches the queue

A label belongs to a story, and an unassigned or ambiguous item is in none, so
the security a label suggests cannot show beside it. Two answers are open: the
labeller labels such items directly, or they form stories of their own.

### D6. From story to knowledge (§8, A2)

The server proposes the kind `evidence`, the story's title as the headline,
and the event type and the tone of the story's label; `noise` gives no event
type. The caller may choose `event_result` instead, but no other kind, because
a story is a finding or an outcome, never a thesis. Only these two kinds carry
a headline, an event type and a tone.

### D7. Yield, the dossier and the registry

A feed's yield (§6) is its kept stories over its items of 30 days, rounded
half up to four places; without items there is none. The dossier has a news
block (§9). One more read lists the feeds and rated sources, because the page
showed them and the agent could not read them.

### D8. The human view

See §10. A pin on the chart stands for one day, with a count when several
entries share it. An entry that a later one replaced is not drawn. The privacy
mode keeps the pins, because they name no amount.

### D9. The asks after the second sprint

See §13.

### D10. An open question: which prompt version the reads follow

With two labellers on different prompt versions, the reads flip to whichever
created a label last. Either a setting names the version, or a read that names
none uses no label. Until that is decided, run one prompt version at a time or
name it on every read.

## Amendment of 2026-11-12: what the first fill found

### E1. A rating re-rates the stored items it covers

A write that changes a domain's tier, by hand or by a seed, re-rates the
stored items in the same transaction. *Why:* a source rated down too late
would otherwise still give the append-only log its old, better quality.
Reading the tier at query time would change stories without a journaled write.

1. It reaches the items this rating decides. A subdomain with its own rating
   keeps its items.
2. The new tier is the one a fetch would give now (§3).
3. A blocked domain's items are removed, unless a research entry keeps them. A
   later rating does not restore them; they come back only when a feed lists
   them again.
4. Each touched story is built again, so it may split or be represented by
   another member. The rule on primary stories (C1) is read again too. Labels
   are kept.
5. An item that an entry keeps also keeps its tier, as the source of what was
   written. A new entry or event reads today's tiers, leaves out a blocked
   item, and is refused when none is left.
6. The journal names how many items were re-rated, removed and left alone.

A rating and any other write to the same items wait for each other, so no item
ends at the wrong tier.

### E2. An entry's link holds what the parser accepts

A research entry and an event store a link of up to 2,048 characters, as an
item does, so a long link never keeps a story out of the log. A screen shows
the link's domain, not the whole link.

### E3. The asks of the first fill

E1 and E2 answer them.

## Amendment of 2026-11-24: bounds behind the parser, and failures that stay their own

- **F1.** One feed's answer causes only bounded work: a host longer than a
  domain name is refused, a fetch takes a capped number of locks, and one that
  outgrows its memory is stopped.
- **F2.** The 72 hours are read on the server's clock too, because a feed
  chooses the dates it claims (§4). An item is compared with a capped number
  of others, so a flood can leave similar items apart.
- **F3.** The record of a day's drops is capped per feed. Past the cap, a drop
  counts again at every fetch.
- **F4.** Retention finishes for every security or category but the one that
  failed, which is tried again.
- **F5.** An assigned item whose story could not be written is filed by the
  next scheduler run and reads as new from then on. Until then the health read
  counts it (§6).
- **F6.** An item's link holds no backslash. A browser reads one as a slash
  and the app does not, so one link would name two hosts.
- **F7.** Three more tables stay out of the journal: a feed's daily counters
  and the hashes of removed and of dropped items (§12). A removed item's hash
  lasts 90 days, so that the item is not stored again as new. The list of such
  tables grows only by an amendment of a record.
- **F8.** Source quality counts sources, and one feed's claims count once
  (§3). The items of removed feeds count as one feed's.
- **F9.** Within a tier, the item the server saw first stands for the story,
  before the claimed time decides (§4).
