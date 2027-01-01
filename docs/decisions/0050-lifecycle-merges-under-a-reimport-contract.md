---
layout: docs
title: "ADR-0050: lifecycle merges — rename, merge and delete for cash accounts and depots, and merge for duplicate securities, under a post-merge re-import contract"
description: "A merge moves everything from one cash account, depot or security to another of its kind and remembers the old name or ISIN. A repeated import then books nothing twice. What a merge cannot keep exact is refused by name, never guessed."
---

# ADR-0050: lifecycle merges under a post-merge re-import contract

- **Status:** Accepted
- **Date:** 2026-09-24
- **Amended:** 2026-10-07, 2026-10-09 and 2026-11-01, with notes of
  2026-10-06, 2026-10-31 and 2026-12-04, each folded into its section.
- **Amended:** 2026-10-08: §7 keeps by name the three refusals the Sprint 16
  build added, and its compound-split sentence is corrected (#972).
- **Amended:** 2027-01-01: a merge states the fees and taxes that leave the
  cost report with the transfers it drops (§5, #1506).
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/0ec6b4ceccd26c421be36aa92b70d6f0b6ee220a/docs/decisions/0050-lifecycle-merges-under-a-reimport-contract.md)
- **Amends:** ADR-0017 and ADR-0029 (§13)

## Context

The operator wants to rename an account or a depot, to move the history of an
old one into another, and to clean up a security that was created twice. This
has to survive the next import from Portfolio Performance, and it did not. The
importer found accounts by their exact name and remembered nothing. After a
rename, a file with the old name created an empty account, and if its rows had
changed slightly, the whole history was booked a second time. Records could
not be merged at all.

## Decision

In a merge, S is the source, which goes away, and T the target, which stays.
Two terms describe a row of an import file (ADR-0029). Its **content hash**
covers what the file says, account names included, and the portfolio. Its
**economic key** covers the kind, the date, the quantity, the price, the
amounts, and the accounts and the security that the row resolves to. It holds
neither the time nor a name.

### 1. One mechanism for three entities

S and T are two cash accounts, two depots or two securities. A merge re-points
every reference from S to T. What S was known by becomes a remembered identity
of T: a former name for an account or a depot, a former ISIN or an adopted
identifier for a security. Then S is deleted. A rename is the smallest merge:
nothing moves, and the old name becomes a former name. *Why:* one mechanism
needs one argument for a safe re-import, not three.

A merge removes only these bookings, and the preview lists each one:

- a transfer between S and T, which has become void (§5);
- a booking of S that the operator calls a duplicate of one of T (§8);
- a balance anchor (a booking that states the balance of a day) when another
  one absorbs it (§7), or a split that T already has (§9).

Anchors and splits are never imported, so the database refuses a new one with
an import hash.

### 2. The post-merge re-import contract

An import books a row only if its content hash is new (§3), its accounts and
its security resolve without an open question, no booking from before the
import has its economic key, it is no internal transfer (§5), and it repeats
no row of the same run (§6). Every merge keeps three obligations:

- **O1, hashes:** A hash once held is never forgotten. A moved booking keeps
  it, and a removed one leaves it behind as a retired hash.
- **O2, identities:** Everything by which S was found leads to T, and nothing
  else resolves differently.
- **O3, keys:** Every economic key is still known once S is replaced by T in
  it, or its booking has become an internal transfer.

Hence a file already applied is a no-op after any sequence of renames and
merges, and new rows of a later file that name S are booked on T. Three limits
are accepted, and the operator is shown each case.

**First limit: a name the database never saw.** Renaming an account or a depot
in Portfolio Performance gives every row under it a new hash, so one
confirmation could book its whole history twice. Such a name gets no prefill
in the preview, whatever account it would resolve to, and the import refuses
it until the operator maps it to an account or has one created.

- A name is unknown when no row under it has a live or retired hash, while
  another name of the file has one in the same portfolio.
- A dry run, which simulates the import, releases a name if every importable
  row under it is already booked on the account it resolves to. An internal
  transfer (§5) does not count as booked. *Why:* the prefill then books
  nothing.
- A former name vouches for nothing on its own. *Why:* the list does not say
  who recorded it, and Portfolio Performance may now use the name for another
  account.

**Second limit: equal keys are not counted.** One booking with an economic key
stands for every row with that key. After a merge, a new row of S that equals
a booking of T is therefore skipped, and reported as such. *Why:* counting
them one by one would change the most sensitive part of the duplicate check.

**Third limit: a restated anchor absorbs later rows.** A later row dated on or
before an anchor that a merge restated (§7) is booked and reported, but does
not change the balance from that anchor on.

### 3. The importer checks the hash first, and retired hashes count

- The hash is checked before anything is resolved or created. If a booking or
  a retired hash holds it, the row is reported as a duplicate and does
  nothing.
- A decision made in the preview, such as a changed ISIN, takes effect even if
  all its rows are duplicates.
- Only a merge retires a hash. The entry says why, is journaled and never
  changes, and the database refuses a new booking with that hash. *Why:* the
  next import would book a removed row again.
- A row already imported into another portfolio is named in the preview and
  held back, unless the operator includes that portfolio's rows. *Why:* the
  hash covers the portfolio, so the row would look new.

### 4. Accounts are created lazily, and remember their former names

- **Creation:** An account or a depot is created with the first row booked on
  it, never before.
- **Former names:** Accounts and depots keep a list of them. Every change to
  it is journaled, and the operator or the agent can remove a name.
- **Older renames** were added from the journal by the same rules. One that
  the journal does not show falls under the first limit (§2).
- **What records a former name:** A rename records the old name, and renaming
  back removes it. A merge gives T all names of S. A name that the operator
  maps to a differently named account in the preview is remembered unless
  switched off, and leaves the list of any other account. The live name of
  another account is never recorded, because it already leads there.
- **Resolution:** The preview and the import look for the exact live name
  first, then for a former name. If two accounts match at the same step,
  nothing is prefilled, and the import refuses until the operator chooses.
- **Name guard:** Within one portfolio and kind, a live name may equal neither
  another live name nor a former name, and no two accounts share a former
  name. Every writer of a name passes this guard, under one lock per
  portfolio. *Why:* a new account under a former name would attract the old
  file's rows and double the history. Older duplicates stay, so there can be
  no unique index, and the guard alone keeps names apart.
- **Exact names:** Names compare as exact strings, without the spaces around
  them. Letter case, spaces inside and the Unicode form make two names, as in
  Portfolio Performance.

### 5. Internal transfers are void

A transfer whose two sides lead to one account is never booked. The import
skips and lists it every time. A merge deletes the transfers between S and T
and retires their hashes. *Why:* such a transfer moves nothing, and the
database refuses equal sides, so one of them would stop the whole import.

Such a transfer may have cost a fee or a tax, which the cost report counts
and loses with it. The merge states that cost per transfer and in sum, and
books nothing in its place (amended 2027-01-01).

### 6. The in-run collapse key is scoped by the file's account names

Within one import, two rows are the same booking only if their economic key,
their time and all four account names in the file agree: the depot, the cash
account and their counterparts in a transfer. One booking under an old and a
new ISIN still counts once. *Why:* after a merge, both accounts may live on in
Portfolio Performance, and each can have the same fee on the same day.

### 7. Cash-account and depot merge

**Cash guards.** The merge is refused, and nothing is written, unless both
accounts exist, are different, and have the same portfolio, currency,
liquidity role and view buckets (ADR-0024). An anchor that cannot be restated
or moved refuses it too (amendment of 2026-10-08).

**Cash steps:**

1. The plan is computed again and compared with the preview (§10).
2. The transfers between S and T are deleted (§5).
3. Equal bookings are handled as the operator chose (§8). An anchor never
   counts as one. The **kept bookings** of a side are all it had before the
   merge, without the duplicates deleted here. The transfers between S and T
   still count.
4. The anchors of both sides are restated. Each becomes its own amount plus
   the other side's balance at the end of that day, computed from that side's
   kept bookings, never from a derived value. If both sides have anchors on
   one day, T's last one holds the sum of both last ones, and the others of
   that day are deleted. *Why:* an anchor moved unchanged would erase the
   other side's history.
5. All other bookings of S, and the depots linked to it, are re-pointed to T.
6. For every date, the balance of T must equal exactly what the kept bookings
   of both sides gave before. Otherwise everything is rolled back. That would
   be a defect, never an expected answer.
7. S is deleted (§11), its names go to T (§4), and the merge record is written
   (§12).

**Depot guards.** The depots must exist, be different, and share the portfolio
and the default view buckets. Every position must also stay in its views.
Where both depots have bookings of a security, their buckets for it must
agree, or the merge is refused and names the position. Where only S has them,
its buckets move along. If S has buckets of its own for a security it has no
bookings of, they are dropped, never carried onto a position of T. *Why:*
buckets apply to the past as well, so carried ones would move T's own history
between views.

**Depot steps** follow the cash steps. T keeps its own linked cash account.
For every date, the quantity in T must equal that of both depots' kept
bookings taken as one depot. A split scales that combined position once, so it
is rounded once and can differ from the sum of two positions rounded apart.
This record first put the difference at one unit of the last stored decimal
place per split. *(Corrected by the amendment of 2026-10-08: one unit per
split holds for a single split, not for splits that compound.)* The difference
is expected and listed, and never stops the merge. The average cost and the
realized results change as well, because lots combine.

### 8. Key-equal pairs are collapsed only by explicit choice

A booking of S, other than an anchor or a split, forms a pair with a booking
of T that has the same economic key once S is replaced by T. Pairs are made
one to one, lowest id first, so a booking without a twin of its own is never
offered. If there are pairs, the operator must say whether they are
duplicates, with one answer for all of them. Nothing is preselected, and
without an answer the merge is refused. If they are, each booking of S in a
pair is deleted, and its retired hash names the booking of T that stands for
it. If not, they move like the others. *Why:* this deletes bookings, so
nothing is assumed.

### 9. Security merge

**Guards.** The merge is refused, and nothing is written, if

- both are the same security, or one no longer exists;
- the currency or the benchmark flag differs;
- T is retired and S is not. Two retired securities can be merged;
- S has quotes and the flag that treats synced quotes as raw differs
  (ADR-0028);
- a position would change its views (§7);
- a research note, a policy rule or a prediction names S. *Why:* these records
  are permanent and can neither move nor vanish;
- a split that would have to move still carries an import hash (amendment of
  2026-10-08).

If merging the other way round would pass, the refusal names that as the
remedy, and only then.

**Splits** never form pairs (§8), because the economic key has no ratio. If
both securities have the same split on the same day in one portfolio, that of
S is always removed. Two different ratios refuse the merge, and so does a
split that would rescale the other security's bookings. The quantity must be
exact for every date, as in §7.

**Split events.** The splits of a security in all portfolios adjust its prices
(ADR-0028). The merge is refused if one security lacks a split of the other
that is dated after a booking or quote of its own, if one split stands on two
dates, or if one day has two ratios. *Why:* the quantities would stay right
while the prices changed unnoticed.

**Quotes** of S fill the days that T lacks and keep their source. On a day
that both have, T's quote stays, and the merge record keeps the other.

**Settings.** A category assignment moves if T has none in that
classification; otherwise T's stays. A position target then moves too, in
plans of every status. It is deleted and listed if T already has one in that
plan or if it no longer fits T's category. Security events, news and former
ISINs move to T. Only the halving of a blockchain is deleted and listed
instead, unless T follows the same chain and lacks it (ADR-0048).

**Identifiers.** If both have an ISIN, the operator must choose which one
stays, and nothing is preselected. The other becomes a former ISIN of T, dated
as the operator says or on the day of the merge. WKN, ticker and quote feed
are adopted only where T has none, and T's name, asset class and logo stay. An
ISIN that only S has goes to T. What T adopts must pass the catalog's own
checks (security review E25): a WKN or ticker that fails is left out, and an
ISIN with a wrong check digit refuses the merge.

**Both must still be found.** After the merge, the importer must find T for
both securities and for every security merged into one of them before: by the
stored identity, by the one it was imported with, and by each former ISIN.
Otherwise the merge is refused. A security that no import created is checked
by its stored identity alone. *Why:* a file carries the identifiers it was
written with, not those added since. Two securities without an ISIN whose
identifiers cannot lead to T are therefore refused (§15).

### 10. Consent, locking and staleness

- The preview only reads. It states the result of every possible choice and
  returns a digest that covers all it shows, S and T themselves and every
  booking behind its figures.
- A merge needs this digest and the required choices, or it is refused. It
  computes the plan again under its locks. If anything has changed, an edit of
  S or T itself included, it writes nothing and returns the new preview.
  *Why:* what is written must be what was approved.
- Repeating a completed merge returns its record and writes nothing. If S went
  into another target, the merge is refused.
- Locks are taken in one fixed order, depots before securities. A merge or an
  import that loses a race writes nothing and gets a clean refusal. An import
  mapped to an account or a security that was merged away since writes nothing
  and names the survivor.

### 11. Rename is name-only, identity fields freeze, deletes stop cascading

- **Frozen fields:** The currency of a cash account or a security, and the
  portfolio of an account or a depot, can no longer change once bookings, a
  linked depot or quotes depend on them. This holds for every writer. *Why:* a
  changed currency would silently restate booked history and get around the
  guards of a merge.
- **Delete:** An account, a depot or a security that a booking, a linked
  depot or another record refers to is not deleted; the answer names the merge
  as the way out, where one is possible. Only its own settings, such as bucket
  links, overrides and category assignments, go with it. They are removed
  first and journaled, never by a silent cascade.

### 12. The merge record, and what a merged-away id answers

- Every merge writes one record: S as it was, T, every row it touched, the
  quotes it dropped and the choices. It is journaled with its author and never
  changes. The operator and the agent can both list the records.
- A read of a merged-away id finds nothing and names the survivor, also after
  further merges. If the last survivor was deleted since, the answer names
  that row as deleted and gives no survivor. Old links on the screen lead to
  the survivor.
- There is no unmerge. The record and the journal show what a merge did.

### 13. Journal, derived values, and the records this amends

- A merge is one database transaction: all of it is written or nothing. Each
  booking, assignment, target or event it changes gets one journal entry, and
  bucket changes get one per account or position. Quotes get none (ADR-0017):
  the merge record is their audit trail.
- Re-pointing a booking skips its usual validation. This is safe only because
  the guards keep the portfolio and the currency the same, so it is for merges
  alone. The merge checks this again for the columns it writes, and also that
  a transfer keeps two different sides.
- The derived values of every portfolio concerned become invalid.
- **ADR-0029** changes in §3, §4 and §6 of this record, and the merge replaces
  its manual repair of a duplicate security. **ADR-0017** gains two journal
  codes, for merge records and retired hashes.

### 14. Foreign-key completeness, and what stays out

Every foreign key to a security, a cash account or a depot declares what
happens to it in a merge and in a delete, or the build fails. *Why:* a later
table would otherwise block every merge or lose data silently.

Out of scope:

- moving or merging accounts between portfolios. *Why:* bookings are bound to
  their portfolio, and portfolios are internal (ADR-0024);
- merging across currencies, and any conversion of stored amounts;
- suggested or automatic merges, and several sources in one merge;
- merging portfolios, views, buckets, categories or classifications;
- an import over the API. One that is built later must follow ADR-0029 §2;
- a choice of the portfolio on the Imports page.

### 15. What was put off, and what reopens it (ADR-0043)

The first five need a decision of their own. No other condition was set.

- **A source with notes, rules or predictions:** a marker left in its place
  could allow the merge.
- **Securities without an ISIN:** remembered names, WKNs and tickers could
  allow merges that §9 refuses.
- **Counting equal keys one by one** (§2).
- **Unmerge:** it would have to separate duplicates and anchors again.
- **Merger and spin-off:** events with a ratio, not a repair of an identity
  (ADR-0028 §4).
- **Trusting a former name that the preview recorded** (§2): reopened when an
  operator reports being asked for it again and again.
- **The release by the dry run** (§2): reopened by a case in which booking
  nothing on the wrong account does harm.
- **Holding back another portfolio's rows** (§3): reopened by an operator who
  keeps one history in two portfolios on purpose.

### 16. The invariants written first

Each was written as a test before the code. Code and tests cite them by
number.

1. A file applied again after any rename or merge creates nothing (§2).
2. A row with a known hash does nothing (§3).
3. An account is created only with a row booked on it (§4).
4. No merge loses a hash, and no hash is both live and retired. The database
   refuses to book a retired hash and to retire one that a booking holds (note
   of 2026-10-06). One lock serves all hashes: bookings share it, and a
   retirement holds it alone. *Why:* one lock per hash would use up the lock
   table in a large import.
5. After a merge, a file whose rows changed slightly also creates nothing.
6. New rows under a former name or former ISIN are booked once, on T.
7. An internal transfer is skipped and listed (§5).
8. Equal rows from different accounts of a file are both booked (§6).
9. **Cash identity:** The merged balance is exact for every date (§7). The
   external flows of each day and the total value change by the removed
   duplicates alone. The preview of every merge lists each flow that this
   removes or moves, also one across the border of a view.
10. The merged quantities are exact for every date (§7, §9).
11. Every change to a row of a journaled table has exactly one journal entry,
    a bucket change one per account or position (§13). Every moved or dropped
    quote is in the merge record, and no cascade removes a row. Notes, policy
    rules in force, the journal, merge records and retired hashes never
    change.
12. The preview's figures for after the merge are those the API returns right
    after it. Both use one calculation over the same bookings: all of the
    security in the portfolio, a third depot's included, through its splits,
    up to today.
13. A refusal writes nothing (§10).
14. Both identities of a merged security lead to T (§9).
15. Frozen fields hold for every writer (§11).
16. Every foreign key has its declared outcome (§14).

## Consequences

- Some merges are refused, each with a named reason and a remedy. That is the
  price of never guessing.
- Code and tests name the parts of the build: L1 the records, freezes and
  deletes, L2 the importer, L3 the account merges, L4 the security merge, L5
  the screens.

## Amendment (2026-10-07): the first limit's probe, and names as exact strings

1. When a name is unknown (§2, first limit).
2. An unknown name gets no prefill, and the import refuses it unmapped (§2).
3. Picking the account it was renamed from books nothing twice.
4. A first import asks nothing. A new account in a file that otherwise matches
   the stored history costs one choice.
5. This is a rule of the preview. It changes no hash, no key and no condition
   under which the import books a row (§2).
6. Names compare as exact strings (§4). Lists and dialogs tell twins apart.

The tests cite these cases:

- **P1 and P5:** An account (P1) or a depot (P5) renamed in Portfolio
  Performance waits for a choice, and its old one, once chosen, books nothing
  twice.
- **P2:** Having a new account created books what a prefill would have booked.
  Only the default is stopped, never a choice.
- **P3 and P4:** A file in which no name (P3) or every name (P4) has a known
  hash is prefilled as without this rule.

## Amendment (2026-10-08): the build's three refusals by name, and the split rounding §7 lists

1. **`legacy_hashed_anchor` and `legacy_hashed_split`.** An imported booking
   that was turned into an anchor or a split before the database refused that
   (§1) can still carry its import hash, and the database refuses any edit of
   it. A merge that would have to change or move it is refused. One that only
   deletes it retires the hash. The remedy is to turn it back into its first
   kind or to delete it.
2. **`unstorable_anchor`.** A restated anchor can need more digits than a
   stored amount has, for example if a trade was booked without its amount.
   The merge is refused and names the anchor, and the trade if one causes it.
   The remedy is to record the amount.

So the three are kept as refusals by name. *Why:* rounding the anchor would
make the cash identity inexact for every merge, and storing more digits would
change the column of every booking, both to serve a rare case.

**Rounding at splits:** The preview **lists the difference between the
combined and the separate positions** per position and split date and enforces
no bound per split. *Why:* a later split also scales what an earlier one left.

## Amendment (2026-10-09): the probe reads the dry run

1. The dry run releases a name whose rows are all booked already (§2).
2. Nothing is prefilled before it answers. Its answer never withholds a name,
   and a choice the operator has made stands.
3. A former name vouches for nothing on its own (§2).

The tests cite these cases:

- **P6:** A changed time, a remembered name and a rename made in both programs
  ask nothing once the dry run has answered.
- **P7:** A remembered former name asks once more for a new booking.
- **P8:** Rows that only changed slightly get their prefill with the answer.
- **P9:** A real rename stays withheld, even if only one of its rows is new.
- **P10:** Nothing is prefilled before the answer. One ambiguous name stops
  the dry run for the whole file, which then releases nothing.

### Note (2026-10-31): the dry run holds no lock another writer waits for

The dry run only reads and keeps in memory what the import would create
(security review H53). If a writer is changing the portfolio's account names,
it stops at once and releases nothing. *Why:* a preview that is only looked at
must not hold up a write. It cannot see what only the database checks, so a
booking refused there counts as new.

The import itself takes one lock for each ISIN in the file, all at once and in
a fixed order. *Why:* two imports that took them one by one could block each
other. It keeps its locks until it ends, so a rename, a merge or a change of
one of these ISINs waits for it. This is accepted, because the operator
confirmed the import.

## Amendment (2026-11-01): a row already imported into another portfolio is held back

1. The preview looks up the hashes of every portfolio (§3).
2. A row found in another one is held back until the operator includes it
   (§3).
3. The import looks again under its locks.

The tests cite these cases:

- **X1:** A file imported into another portfolio is held back as a whole.
- **X2:** Included rows are booked once, and a further import books nothing.
- **X3:** Of a file half imported elsewhere, only the new half is booked.

## Note (2026-12-04): what invariants 9 and 12 ask of the account merges' previews

Invariant 9 covers flows across the border of a view in all three merges, and
invariant 12 covers bookings in a third depot (§16). The digest covers these
bookings as well (§10).

## Amendment (2027-01-01): a dropped transfer's cost is stated

A cash or depot merge deletes the transfers between S and T as void (§5). The
cost report (`GET /api/v1/costs`, Cash flow → Costs) counts the fees and taxes
of every booking, a transfer's too, so its figures of past years fell with the
merge, and neither the preview nor the record said so (N-29, #1506).

**What holds.** Internal transfers stay void. Each transfer a merge drops
carries its fees and its taxes in the currency the cost report reads them in,
and their sum per currency stands beside them: in the preview, on the page, in
the API's and the companion's answer, and in the record. The plan digest
covers the figures, so a cost corrected after the preview refuses the merge
with `plan_changed`. A record written before this amendment holds no such
figure: it is said as not recorded, never as 0.

**What was not chosen.** To book the cost again, as a fee of T on the
transfer's day, would keep the report's total. It would also add a booking no
file and no person ever made, which the next import does not know, and which
would take money from T: a transfer moves its amount alone, so its fee never
changed a balance. The signed decision (D-6 of the 2026-11-11 triage) is to
state what a merge drops, as §9 does for a security's fields.

A collapsed duplicate (§8) takes its cost along too. That is the operator's
explicit answer that the booking was counted twice, and the one that stays
keeps the cost, so the record names no cost for it.
