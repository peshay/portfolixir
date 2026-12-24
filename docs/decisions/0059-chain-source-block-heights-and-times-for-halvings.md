---
layout: docs
title: "ADR-0059: The chain source — block heights and block times read from the chain, for halvings and nothing else"
description: "Portfolixir reads the Bitcoin chain's tip height and single blocks' timestamps from public block explorers or the operator's own instance. Past halvings become confirmed events, the next one an estimated window. Nothing else is read."
---

# ADR-0059: The chain source — block heights and block times read from the chain, for halvings and nothing else

- **Status:** Accepted. It opens gate B3.3 for this one chain source only.
- **Date:** 2026-11-12, made more precise on 2026-11-13
- **Amends:** ADR-0048, which gains the event kind `halving`
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0059-chain-source-block-heights-and-times-for-halvings.md)

## Context

Bitcoin's price chart is to be aligned on its halvings, the past ones as facts
and the next one as an estimate. The reward for a block halves every 210,000
blocks, so a halving's height is known in advance and only its date is not.
The operator wanted the chain itself as the source, because websites change or
vanish.

Gate B3.3 holds back all data acquisition beyond quotes and exchange rates
until a decision names the sources, the failure behavior, the retention, and
how a dead collector shows within a day. A chain fits this well, because every
node holds the same blocks and a buried block no longer changes.

## Decision

### 1. What the app reads, and what it does not

The app reads the height of the chain's newest block, called the tip, and for
single blocks their hash, height and timestamp. Transactions, fees, addresses,
prices and every other figure of a block explorer are not read, nor is
anything that needs a key or a wallet. *Why:* every further figure brings its
own sources, failures and retention, so each needs its own record.

### 2. Chains are registered protocol constants, never detected

A closed list in the code names each chain with its halving interval and its
target time between blocks: Bitcoin, Bitcoin Cash and Litecoin. A halving is
the block at a multiple of the interval, and any other height is refused, also
for a halving entered by hand. *Why:* no API states these constants in a form
the app can read, and one mistyped digit in a stored row would give a wrong
cycle that nothing notices. A chain is added by an amendment that names its
constants and where they come from. Zcash stays out, because its interval once
changed and one constant does not describe it.

Only Bitcoin has a source. A security can be bound to the other two, but their
halvings are written by hand or by an agent. *Why:* both public sources serve
Bitcoin only.

### 3. The source: the Esplora REST API, two public hosts, or one of the operator's

- **Two public hosts.** The app asks mempool.space first. It asks
  blockstream.info, which another operator runs, only when the first one
  fails, and never to confirm its answer. *Why:* both serve the same blocks,
  so a second read only doubles the requests. §13 names the risk that this
  leaves.
- **The operator's own instance.** An address set in the environment, which
  the app never writes, replaces both hosts and has no fallback. It passes the
  same URL policy as every other source: https, no user name or password,
  public addresses only. It is checked with name resolution before every run,
  not at boot, so a refused address shows as the reason in the chain's health
  (§8) and does not keep the app from starting. *Why no exception for a
  private address:* the policy is the one guard against request forgery that
  all outbound requests share.
- **The path of the own address is never stored** (precision of 2026-11-13).
  The link kept with a halving names the host without the path. *Why:* the
  path may hold an access key.

### 4. A security is bound to a chain by the operator or an agent, never by a guess

The binding is an optional, journaled field of the security that takes only a
registered chain. Nothing sets or suggests it by itself. *Why:* an
exchange-traded product or a wrapped token looks like Bitcoin by its name too.
Naming the chain is the caller's own statement, so it needs no preview and
confirmation.

Any security may be bound, held or not, except one that a merge took away.
Several may be bound to one chain, and each gets its own halving events.
Unbinding or rebinding deletes the security's halving events in the same
write, journaled, and the screen asks first when there are any. *Why:* a
halving is a fact about the security as bound to that chain, so without the
binding it is a wrong fact.

### 5. Past halvings: read from the chain, confirmed, `primary`

A past halving is stored as an exact, confirmed event of source quality
`primary`, and not marked as machine-generated. *Why:* `primary` stands for
the issuer's own statement, and for a halving the chain is the issuer. The
marker is for data extracted from an unstructured source.

- **Six confirmations.** A halving is confirmed only when at least five more
  blocks follow its own. Until then its event has the block's date but is
  unconfirmed and `unverified`. *Why:* a block near the tip can still be
  replaced, and six is the depth that is conventionally taken as final. A
  halving above the fourth also needs an earlier run (§7).
- **The date is the UTC date of the block**, and no time zone conversion is
  ever applied. *Why:* a block mined near midnight falls on different days in
  different zones.
- **A confirmed halving is never read again.** *Why:* its block is buried, so
  a later answer that disagrees is the source's error and not the chain's.

### 6. The next halving: a window between the recent block time and the target, refreshed daily

Each security bound to a chain with a source has one event for the next
halving, unconfirmed and `unverified`. Its window runs between two UTC dates.
Both count the blocks still to come from the newest block's time, one at the
mean block time of the last 2,016 blocks and the other at the protocol's
target. *Why:* over 2,016 blocks the protocol measures its own block time and
then pulls it back toward the target, so the date lies between the two unless
the chain's computing power changes sharply. The event's note keeps the
calculation, and ADR-0060's read states it in full.

The estimate is written at most once a day. *Why:* it moves by about a day a
week, and an estimate that nobody has refreshed shows a dead source a second
time, in ADR-0048's list of stale events. The estimate is stored, although
ADR-0004 stores nothing derived, because nothing else in the app keeps the
figures it was computed from.

When the block is mined, the same event becomes the fact of §5, and a new
estimate is written for the halving after it. Until the mined block has its
six confirmations, both events are unconfirmed, and the mined one still counts
as the next halving.

### 7. Failure behavior

- **Every answer is checked before it is used.** A block must repeat the hash
  and the height asked for, and its time may not lie before the first block or
  more than two hours after the clock. A source that does not answer or fails
  one check is dropped for this run, and the next source is read from the
  start, so one reading always comes from one source alone. Requests only
  read, are limited in size and time, and follow no redirect.
- **When every source fails, nothing stored changes** except the recorded
  error and the time of the try. A write that the events refuse rolls back the
  whole run. Neither is tried again before the next run.
- **A failing chain stops nothing else.** The reader is a process of its own,
  apart from the quote sync and the news.
- **The hash of the first block must be Bitcoin's.** This is checked once a
  day for each source, also for one that takes over from another on the same
  day. *Why:* an own instance on a test network could pass the other checks
  with the wrong chain's figures.

A tip that is too high is the dangerous lie, because it can confirm a halving
that has not happened. Three rules bound the tip, and all of them hold at
once:

- **Precision of 2026-11-12, the attack lens.** The tip may not lie below the
  fourth halving, block 840,000 of 2024-04-20, nor more than 10 % above the
  height that one block every ten minutes since the first would give. Of two
  blocks at least 2,016 heights apart, the higher one must be the later one.
  *Why:* the chain never loses a height it has passed, at the fourth halving
  it was less than 5 % ahead of that pace, and a block's time never runs two
  weeks behind.
- **Precision of 2026-11-13, the stored tip.** A new tip may lie at most six
  blocks below the stored one, and above it only by the blocks that the time
  since the stored block allows, with the same 10 % and 36 blocks on top.
  *Why:* a source further behind lags or serves another chain. The margin
  since the first block grows with the chain's age and alone would let a false
  tip pass the fifth halving more than a year too early. The 36 blocks, six
  hours' worth, allow for a block time ahead of the clock and for a burst of
  blocks.
- **Precision of 2026-11-13, the re-check.** Without a stored tip, that bound
  counts from the fourth halving. A halving above the fourth is confirmed only
  by a run that began with a tip stored by an earlier successful run. *Why:* a
  single false first answer can then confirm nothing.

### 8. Health: a dead collector is visibly dead within a day

A chain is stale after 24 hours without a successful run. This and the last
error show wherever the chain or its cycles are read, in the chart's cycle
bar, and in the security's form, because a security whose source never
answered has no cycle bar. *Why:* a quiet chain and a dead source must look
different.

### 9. Retention

Halving events are kept as long as the security stays bound. The reader keeps
one state row for each chain with a source, which every run overwrites. The
row never goes backwards: a lower tip does not replace a higher one, and a
reading that is stored after a newer one leaves the newer one's tip, times and
error. The row is not journaled. *Why:* the journal records the facts that the
reader wrote, not its polling. No answer is stored beyond what §5 and §6 use,
so nothing here can become an archive.

### 10. Where it runs, and its registrations

The reader runs by itself wherever the quote sync runs: first shortly after
boot, then every 6 hours. *Why:* a daily estimate needs no more, and one bad
hour does not make the source stale. A bound security is the opt-in: while
none is bound to a chain with a source, no host is asked. *Why:* a second
switch would be one more setting to forget. On a chain with a source, only the
reader writes halvings (ADR-0048's amendment of 2026-11-12). The scope
invariants register the hosts (B2) and the scheduled process (B5). Tests open
no connection.

### 11. Surfaces

The API, the MCP companion and the screen offer the binding, the chain's
health and a read on demand. That read is allowed once every 10 minutes for
each chain, and the try is recorded before any host is asked. *Why:* two
requests sent together then start one read and not two.

### 12. The gate's sentence and the PRD

`AGENTS.md`, the PRD and the gate registry test name this chain source beside
ADR-0056's news feeds as what gate B3.3 lets through. That sentence changed
together with the code, never ahead of it.

### 13. What a source, an order or a merge can change

Items 1, 4, 8 and 9 are left out, because they repeat other sections.

- **Item 2.** The order of answers cannot change a date, because all figures
  of a run come from one source.
- **Item 3.** A lying source can still write a false date that passes §7's
  checks. If it tells the same lie in the app's first two successful runs, it
  can confirm a halving that has not happened. A false tip within the bounds
  is stored, and honest sources are then refused until the chain has caught
  up. The remedy is an own instance, or a later decision that both hosts must
  agree. A wrong source is corrected at the source, never by editing the
  event.
- **Item 5.** A reorganization deeper than six blocks is not defended against.
- **Item 6.** A security holds each halving height once.
- **Item 7.** A security merge duplicates no halving. The target keeps its own
  event for a height that both hold, and takes none from a chain it is not
  bound to. Every dropped event is journaled.

### 14. The asks, answered and deferred (ADR-0043)

The gate's four asks are answered in §3, §7, §8 and §9. Put off are:

- **An own instance on a private or loopback address, or Bitcoin Core's own
  interface.** Reopened by a record that amends the URL policy for sources
  that the operator sets.
- **A source for Bitcoin Cash or Litecoin.** Reopened by an amendment that
  names a host and its failure behavior.
- **Aligning a security on the halvings of another chain.** See ADR-0060, §14.

## Consequences

- An own node must be reachable over https at a public address, which is a
  real limit for a node on a home network.
