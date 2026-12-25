---
layout: docs
title: "ADR-0053: a Portfolio Performance CSV books its Gesamtpreis — read as PP writes it, hashed as before, corrected by a separate confirm"
description: "Design gate for #1076, risk-tier (money and import idempotency), signed by the merge of the Sprint 19 planning PR. In Portfolio Performance's CSV export, Betrag is the gross value and Gesamtpreis the cash amount; the importer has booked Betrag as the cash. From now on a row with a Gesamtpreis books it, checked to the cent against Betrag, Gebühren and Steuern, and a row without one (a converter-written file) books its Betrag as before. The import hash keeps reading Betrag, so every stored hash stays valid and a re-drop books nothing. Bookings already made under the old reading are corrected by a separate, journaled confirm that a re-dropped PP CSV feeds."
---

# ADR-0053: a Portfolio Performance CSV books its Gesamtpreis — read as PP writes it, hashed as before, corrected by a separate confirm

- **Status:** Accepted. Owner sign-off is the merge of the Sprint 19 planning
  PR (ADR-0026 step 1, as amended on PR #780: the merge is the signature).
- **Date:** 2026-10-04
- **Amended:**
  - 2026-10-07: the JSON path's negative tax, a converter file's negative
    Steuern, and a credit row that nets to nothing (#1098, #1118; see
    "Amendment (2026-10-07)" below). Adopted by the merge of the Sprint 20
    planning PR.
  - 2026-10-09: a refund no cash leg of its row can carry, a negative fee
    unit, and what the correction lists (#1188, #1177 in part, #1193,
    #1194, #1205; see "Amendment (2026-10-09)" below). Adopted by the merge
    of the Sprint 21 planning PR.
  - 2026-11-02: an edit of a trade's figures keeps its stored cash only when
    the edit states it (#1371; see "Amendment (2026-11-02)" below). Adopted
    by the merge of the Sprint 23 planning PR.
  - 2026-12-24: a settlement figure changed by hand is an edit since the
    import, so the correction leaves the booking (A11; see "Amendment
    (2026-12-24)" below). Owner, 2026-12-24: the recommended option.
  - 2026-12-24: an edit of a trade booked in its cash account's currency, of
    a security in another one, states its settlement with its cash (points 1
    and 3 of the amendment of 2026-11-02, #1669; see "Second amendment
    (2026-12-24)" below). Owner, 2026-12-24: the recommended option.
  - 2026-12-24: the same for a trade priced in its security's currency
    (#1698) and for a delivery (#1699), and a cash is compared in its own
    currency (#1700; see "Third amendment (2026-12-24)" below). Decided
    under the owner's standing word of that day to take the recommended
    option.
- **Answers:** #1076, filed by Sprint 18's PR δ while it checked the
  synthetic CSV sample against Portfolio Performance's source (#1024).
- **Risk tier** ([ADR-0036](0036-risk-tier-rides-the-batch.html)): money
  (the cash every balance, valuation and return reads) and import
  idempotency (the content hash and the re-import contract of
  [ADR-0050](0050-lifecycle-merges-under-a-reimport-contract.html) §2).
  Semantics-changing risk-tier work needs its record signed before the batch
  starts; this is that record. Following
  [ADR-0043](0043-a-gate-closing-adr-names-its-asks.html), the closing table
  lists each ask as answered or deferred.

## Context

**What Portfolio Performance writes.** PP's CSV export of its transactions
view is a table dump: `TableViewerCSVExporter` writes each visible column's
header and cell text. The columns come from `TransactionsViewer`, read on
PP's `master` branch on 2026-10-04 (no test reads it; tests make no network
call):

- **Kurs** is `getGrossPricePerShare()`, **Betrag** is `getGrossValue()`,
  **Gebühren** and **Steuern** are the transaction's fee and tax units (blank
  when zero), and **Gesamtpreis** is `getMonetaryAmount()`, the cash that
  moved. German labels: `ColumnAmount = Betrag`, `ColumnNetValue =
  Gesamtpreis` (`messages_de.properties`).
- The gross value is the cash with the units taken out. For a purchase it
  is `amount − fees − taxes`, for a sale `amount + fees + taxes`
  (`PortfolioTransaction.getGrossValueAmount`). For an account transaction
  it is `amount + units` for a credit and `amount − units` for a debit
  (`AccountTransaction.getGrossValueAmount`).
- Every money cell is printed to two places, so
  **Gesamtpreis = Betrag ∓ (Gebühren + Steuern) holds exactly to the cent.**
  PP always writes the Gesamtpreis cell and always writes a time of day in
  Datum.

**What Portfolixir reads.** The CSV parser
(`Imports.PortfolioPerformance.CsvParser`) reads Datum, Stück, Kurs,
**Betrag**, Gebühren and Steuern, and books Betrag as the entry's
`gross_amount`. It never reads Gesamtpreis, which is not a required column.
A negative Steuern is split into a `tax_refund` companion (ADR-0029, the
2026-09-25 amendment).

**What `gross_amount` means downstream.** It is the cash leg, not a gross
value. The projection debits a buy's `gross_amount` as it is and credits a
sale's as it is. Fees and taxes are added or subtracted only when no amount
was recorded (`Ledger.Projection`: "a buy's `gross_amount` is inclusive of
fees/taxes; a sell's is already net"). A dividend's `gross_amount` is its net
credit (the API reference; the income report rebuilds the gross as net plus
tax).

**So on a real PP CSV export, every cash row with fees or taxes books the
wrong cash, by exactly those units, always in the same direction:**

- a buy debits too little;
- a sale, a dividend or an interest payment credits too much;
- an account booking with units (rare) is off by them;
- rows without units are right.

The error reaches every figure built on cash:

- cash balances, the valuation's cash and the total;
- the TTWROR, because a dividend is not an external flow;
- the income report, which then counts a CSV dividend's tax twice;
- the settlement legs of a cross-currency CSV trade, which are derived from
  the same amount.

The JSON v1 path is right. It books PP's `amount`, which is the cash.

**Why the tests stayed green.** The synthetic `sample.csv` takes its Betrag
values from `sample.json`'s cash amounts. Its Kauf row (Kurs 150,25, Betrag
1.502,50, Gebühren 2,50, Gesamtpreis 1.502,50) matches neither reading. The
golden master's CSV-equals-JSON parity (Test-Cash 4017.68) therefore holds
for a file PP would never write.

**Who writes the other kind of CSV.** The companion's `import_converter`
prompt (Sprint 17, #983) tells an agent to write Betrag as the cash effect
and to leave Gesamtpreis empty. Every converter-written file books correctly
today and must keep doing so. An empty Gesamtpreis is the decisive
difference: PP never leaves it empty.

**What the content hash reads.** `ImportHash.parts/2` hashes the entry's
`gross_amount` as a parsed `Decimal`, together with the kind, the date and
time, the security key, the quantity, the price, the fees, the taxes, the
four PP names and the portfolio id. The economic #533 key
(`Imports.DedupKey`) includes `gross_amount` too. Nothing of the file
survives the preview: the ETS preview lives two hours, and no format,
filename or batch is stored on a transaction.

**What a naive fix would do.** If `gross_amount` simply became the
Gesamtpreis, every row with fees or taxes would get a new hash and a new
economic key. The next re-import of the same file would book each of those
rows a second time. That breaks ADR-0050 §2 ("a file already applied is a
no-op") and its obligation O1.

## Decision

### 1. A row with a Gesamtpreis books it; a row without one books its Betrag

The cash effect of a PP CSV row is its **Gesamtpreis** when the cell is not
empty. When it is empty, it is the **Betrag**, as today. That is the shape
the converter prompt writes and the handbook's hand-made files follow.
Nothing else in the row changes meaning:

- Kurs stays the price per share;
- Gebühren and Steuern stay the stored fees and taxes;
- the kinds without cash (deliveries, the security transfer) ignore every
  money cell, as today.

The converter prompt's contract is unchanged. It gains one sentence saying
why Gesamtpreis stays empty.

### 2. Both readings must agree, to the cent, or the row is refused

A row that carries both cells is checked. **U** is Gebühren + Steuern as
written, a negative Steuern included with its sign.

- **Debit kinds** (Kauf, Entnahme, Gebühren, Steuern, Umbuchung (Ausgang)):
  Gesamtpreis = Betrag + U.
- **Credit kinds** (Verkauf, Dividende, Zinsen, Einlage,
  Steuerrückerstattung, Umbuchung (Eingang)): Gesamtpreis = Betrag − U.

A row that fails the check is a **row error** that names both readings (for
example "Gesamtpreis 1.505,00 passt nicht zu Betrag 1.502,50 und Gebühren
2,50"). The rest of the file previews. The importer fails closed: it does
not guess which cell is wrong.

**Note (2026-10-06).** U reads Gebühren as the fee the row books, that is
its magnitude: a Gebühren cell written negative ("-2,50") counts as 2,50,
the fee the ledger stores for it. Steuern keeps its sign, since a negative
Steuern is a refund (§5). Found by PR α's closing act; no decision changes.

### 3. The content hash keeps reading Betrag

The parser carries the file's Betrag on the entry as the **hash's amount
input**, separate from the booked cash. `ImportHash.parts/2` reads that
input instead of `gross_amount`. For a JSON entry the input stays `amount`,
which is also its booked cash.

**Every hash stored before this record stays byte-identical**, so a re-drop
of a PP CSV that was imported under the old reading is all hash hits and
books nothing. ADR-0050 §2 and O1 hold unchanged. No legacy lookup is added,
because no stored hash changes.

The `ImportHash` moduledoc says so, and ADR-0029 gains a note pointing here.

### 4. The economic key is checked under both readings

A CSV row's #533 key is computed with the booked cash and again with the
Betrag reading. A row is a duplicate if either key is already in the
portfolio's pre-import set. This closes the drifted re-import: a booking
stored under the old reading, whose hash no longer matches (for example
because a time of day changed in a re-export), is still recognised and is
not booked twice. The check errs towards "already booked", as ADR-0029's
legacy hash lookup does, and the result names the row it skipped.

### 5. A negative tax split into a companion: the row still sums to its Gesamtpreis

When a row's negative Steuern becomes a `tax_refund` companion (ADR-0029,
the 2026-09-25 amendment), the parent books **Gesamtpreis minus the
refund**. The row's bookings together then equal its Gesamtpreis. The
companion's hash and its judgement with its parent are unchanged.

**Note (2026-10-05).** "Gesamtpreis minus the refund" is meant in signed
cash. On a credit row the parent is credited the Gesamtpreis minus the
refund (G − r); on a debit row the parent is debited the Gesamtpreis plus
the refund (G + r), since the refund credited beside it brings the row's
net debit back to G. Either way parent and companion net to the row's
Gesamtpreis, which is what K6 requires. No decision changes.

### 6. Bookings made under the old reading are corrected by a separate confirm

No stored row records which file format it came from, so an instance cannot
find its wrong cash rows from the database alone:

- a trade can be suspected by arithmetic (its cash is close to quantity ×
  price);
- a dividend or an interest payment cannot.

**The correction is therefore fed by a PP CSV**, the original file or a
fresh re-export from Portfolio Performance, and it works like this:

- **When it appears.** A dropped file may hold rows that carry a
  Gesamtpreis, whose hash matches a stored transaction, and whose stored
  cash differs from what §1 and §5 now book. If it does, the preview lists
  those rows **in a section of their own**, apart from the rows the
  ordinary apply would insert. Each line shows the booking, the stored cash,
  the cash the file states, and the difference.
- **Its confirm.** The section has its own confirm, separate from the
  apply. The ordinary apply is unchanged: **a hash hit still inserts and
  changes nothing** (ADR-0050 §3).
- **What the confirm writes.** For each listed booking it rewrites the cash
  (`gross_amount`). For a cross-currency trade it also rewrites the
  settlement amount, the security amount and the rate in the same write, so
  the settlement guard holds. It never touches the import hash, the
  transaction's id, its fees, its taxes or its price.
- **Journaling and locking.** Each change is journaled as a correction under
  the operator's actor. The confirm holds the same locks as the apply.
- **Idempotent.** A second drop of the same file finds nothing to correct.
- **When nothing differs**, there is no section. There is no all-clear
  badge either (UX-DR2).
- **Not on the API.** It gets no `/api/v1` route and no MCP tool, because
  the import is an operator action
  ([ADR-0029](0029-stable-identities-and-reimport-survival.html), the
  Sprint 18 plan). Every corrected value is visible through every existing
  read, and the agent's view is the corrected ledger.

The screen is drawn on the Sprint 19 board `09-import-correction` (pick J9)
before it is built.

### 7. The fixture becomes a faithful PP export, and the parity stays

`sample.csv` is rewritten to the shape PP writes for `sample.json`'s
history:

| Row | Kurs | Betrag | Gesamtpreis |
|---|---|---|---|
| Kauf | 150,00 | 1.500,00 | 1.502,50 |
| Verkauf | 181,45 | 1.814,50 | 1.800,00 |
| Dividende | — | 11,54 | 9,13 |
| Zinsen | — | 5,75 | 4,55 |

The golden master keeps its CSV-equals-JSON parity at **4017.68**. On
today's code the rewritten fixture gives **4038.29**, and that is the red
test the story starts from. The other test rows that carry the impossible
Kauf shape are corrected in the same commit. The converter's worked example
(5895.56) stays green unchanged.

**Carried forward from the Sprint 18 retrospective:** a fixture that encodes
an external format is checked against that format's source before it is
written or "corrected". The story records the PP source paths it read in
its commit message.

### 8. The handbook says what the columns mean

The English and German import handbooks state that Betrag is PP's gross
value and Gesamtpreis the cash, that Portfolixir books the Gesamtpreis and
checks it, and that a file without a Gesamtpreis is read as a converter
file. Two code comments that call Betrag "the exact cash the broker
settled" are corrected (`Applier`, `applier_settlement_test.exs`).

## What this record does not do

- **No change to the JSON v1 path.** It already books the cash.
- **No heuristic suspect list without a file.** It would be exact for no
  dividend and approximate for trades, and a list that is sometimes wrong
  about money is worse than none. Deferred with that reason and filed at the
  signature.
- **No decision on the JSON path's negative tax.** Whether PP's JSON
  `amount` already includes a refund the parser then splits off again
  (which would make it a double count) is a separate question. It is filed
  at the signature, not decided here. *(Decided by the amendment of
  2026-10-07: it does, and the JSON path is corrected.)*
- **No foreign-currency PP CSV.** The CSV path books EUR, and a cell with a
  currency prefix fails parsing. That is a refused row today, not a wrong
  figure, and it stays as it is.
- **No stored file, no format column, no import route.**

## The identities the building batch pins

| | Identity |
|---|---|
| K1 | For a PP-faithful file, every account's cash after a CSV import equals its cash after the JSON import of the same history, exact in `Decimal` (Test-Cash 4017.68). |
| K2 | Every content hash the parser computes for a CSV row is byte-identical before and after the change. Pinned by a digest list taken from today's code before the first change. |
| K3 | A PP CSV applied under the old reading and then dropped again under the new one inserts nothing: zero transactions, accounts, depots and securities (ADR-0050 §2). |
| K4 | A converter-written file (empty Gesamtpreis) books exactly as before. The worked example's 5895.56 does not move. |
| K5 | A row whose Gesamtpreis contradicts Betrag ∓ (Gebühren + Steuern) is a row error naming both readings, and the file's other rows preview. |
| K6 | A row whose negative Steuern is split off books parent plus companion equal to its Gesamtpreis. |
| K7 | The correction changes only the listed bookings' cash (and a cross-currency trade's settlement legs), keeps every hash and id, journals every change, and a second run finds nothing to correct. |
| K8 | The ordinary apply of a file whose rows are all hash hits changes no stored value, whether or not the correction section is shown. |

## The asks, answered and deferred (ADR-0043)

**Where the asks come from:** #1076's body, its "why it needs a decision"
list, and the Sprint 18 close-out's launch-readiness summary.

| Ask | Source | Verdict |
|---|---|---|
| Which cell is a PP CSV row's cash | #1076 | **Answered.** §1: Gesamtpreis, Betrag only when it is empty |
| A corrected reading must not make imported rows look new | #1076 | **Answered.** §3 and §4: the hash keeps reading Betrag; the economic key is checked under both readings |
| Converter-written files must keep working | #1076 | **Answered.** §1: an empty Gesamtpreis keeps today's reading; K4 pins it |
| The fixture and its golden master | #1076, #1024's second ask | **Answered.** §7: rewritten to PP's shape, parity kept at 4017.68 |
| What an instance that already imported a PP CSV does | the launch-readiness summary | **Answered.** §6: a separate, journaled correction fed by the file |
| Finding affected bookings without the file | follows from §6 | **Deferred, with a reason.** No stored field tells the formats apart, and a list that is sometimes wrong about money is worse than none. Filed at the signature |
| A negative tax under the PP reading | found while writing §5 | **Answered for the CSV path.** §5. **The JSON path's question is deferred**, filed at the signature |
| Whether the owner's own instance is affected | the launch-readiness summary | **Not this record's to answer.** It is the owner's check on the live instance. The Sprint 19 plan asks it, and §6 is the remedy |

## Consequences

- **Risk-tier attention.** The change ships in its own commit group, TDD
  first, with exact `Decimal` fixtures:
  - K2's digest list is the first commit, taken while the code is still
    unchanged;
  - the rewritten fixture's red test comes next;
  - the reading, the check, the keys and the correction follow, each in its
    own commit.

  The verification pass takes K1 to K8 one at a time, K2 and K3 first,
  because they protect every instance that has already imported. The
  reviewer briefing calls them out.
- **ADR-0029** gains a dated note: the hash's amount input for a CSV row is
  the file's Betrag (§3 here). **ADR-0050 §2 and §3 are unchanged**, and
  this record depends on them.
- **The owner's own instance.** If its Portfolio Performance history came in
  as a CSV, its cash balances are off by every fee and tax of those rows
  until §6's correction runs with a re-export. If it came in as JSON,
  nothing is affected. *(Corrected by the amendment of 2026-10-07: a JSON
  history is off on every row that carries a negative tax unit, by that
  unit.)*
- **Registry.** #1076 closes by the keyword of the PR that builds it. The two
  deferred asks are filed under E26's tracker at the signature.
- Nothing here creates, stores or transmits an order. Nothing acquires data
  the instance does not already hold, and nothing calls out.

## Amendment (2026-10-07): the JSON path's negative tax, a converter file's negative Steuern, and a credit row that nets to nothing

**Status:** adopted by the merge of the Sprint 20 planning PR; risk-tier
(money and import idempotency), so it is signed before the batch that builds
it. It answers the JSON question this record deferred (#1098) and #1118.

### Why

**PP's JSON `amount` already holds the refund.** Read on Portfolio
Performance's `master` on 2026-10-07 (no test reads it):

- `JTransaction.from` writes `amount` as the transaction's `getAmount()`,
  the stored cash, and `JTransactionUnit.from` writes each unit's amount
  with its sign.
- A PP account's balance is the signed sum of `getAmount()` alone
  (`Account.getCurrentAmount`). Units never enter it.
- The gross value is derived from the cash: `amount` plus or minus the unit
  sum (`AccountTransaction.getGrossValueAmount`,
  `PortfolioTransaction.getGrossValueAmount`).

So a negative TAX unit −r is already inside `amount`. `JsonParser` books
`amount` as the parent's cash and splits r off as a `tax_refund` companion
beside it, so **every such row books r too much**:

- on a credit the account gains `amount + r`;
- on a debit (a purchase with a negative tax) the parent debits `amount` and
  the companion credits r, so the account again ends r too high.

The repository's own fixture shows it. `sample_with_negative_tax.json` is a
dividend with `amount` 181.49 and tax units 27.00 and −0.01. It books 181.50.
PP's balance is 181.49, and PP's CSV of the same transaction (Steuern 26,99,
nothing split off) books 181.49 under §1. K1 therefore fails by r for every
history with a negative tax unit.

**The derived price carries it too.** `derive_price` adds back the fees and
the positive taxes only:

- a JSON sale's price × shares is `amount + fees + positive taxes`, which
  holds r; the trade matcher's proceeds (q × price − fees − taxes) then equal
  `amount`, and the realized result is r too high;
- a JSON purchase with a negative tax is priced r ÷ shares too low.

**A converter-written CSV does the same.** With an empty Gesamtpreis the
parser books Betrag (§1) and still splits a negative Steuern off. The
`import_converter` prompt defines Betrag as the cash after fees and taxes, so
a converter that writes Steuern −r counts r twice.

**§5 has a hole (#1118).** When a credit row's Gesamtpreis minus its refund
is 0 or less, the applier skips the parent and its companion, because only
positive cash is importable. The sale is never booked, the position stays
held, and the preview showed no error.

**The owner's instance.** This record's Consequences said that a history
imported as JSON was not affected. That is corrected: it is affected on
every row that carries a negative tax unit, by that unit.

### What changes

**A1. One rule for a row with a split-off refund, whatever the format.** A
row's **cash cell** is:

- for a PP CSV, its Gesamtpreis (§1);
- for a converter CSV, its Betrag (§1);
- for JSON, its `amount`.

When a negative tax r is split off into a companion, the parent books the
cash cell minus r on a credit and plus r on a debit, so parent and companion
net to the cash cell. §5 (as noted on 2026-10-05) applied to the Gesamtpreis
only; it now applies to the cash cell of every format.

**A2. A JSON price is derived from the gross value, as PP derives it.**
`derive_price` reads the taxes with their sign:

- a sale is priced `(amount + fees + signed taxes) ÷ shares`;
- a purchase is priced `(amount − fees − signed taxes) ÷ shares`.

The stored `taxes` (the positive units) and the companion are unchanged. A
sale's proceeds then equal its parent's cash, and the realized result leaves
the refund out. The refund is income of its own, the companion.

**A3. The hash keeps reading what it read.** The entry carries the file's
`amount` as the hash's amount input, as today. For a JSON purchase or sale
with a negative tax unit it also carries the price derived the old way as
the hash's **price** input, separate from the booked price, and
`ImportHash.parts/2` reads that input when it is present. **Every stored
JSON hash stays byte-identical.** A converter CSV's hash already reads Betrag
(§3), and its price is Kurs from the file, so nothing changes there.

**A4. The economic key is checked under both readings**, as §4 does: the
booked cash and price, and the old reading (the cash cell as cash, and for
JSON the old derived price). A drifted re-export of a row booked under the
old reading is still recognised and not booked twice.

**A5. A credit row whose parent would book 0 or less is a row error**, in
both parsers, whether or not a refund was split off. The message names the
row and the remedy: book the sale by hand, and the refund as a tax refund of
its own. The rest of the file previews. It fails closed as §2 does, and no
hash changes. The alternative #1118 names, a fee companion that books the
sale at its Betrag, is not taken: the parent's fees would have to stay out of
the costs while the hash keeps reading them, which needs its own record.

**A6. §6's correction is fed by a JSON file and a converter file too, and
it is built.**

- **What it lists.** A re-dropped file whose rows hit stored hashes, and
  whose stored cash differs from what A1 books, is listed in §6's section.
  The condition "rows that carry a Gesamtpreis" becomes "rows whose cash
  under this record differs from the stored cash".
- **What it writes.** For a JSON purchase or sale the confirm rewrites the
  price together with the cash, because a JSON price is derived from the
  cash (A2). A CSV row's price is Kurs from the file and is never touched.
- **Everything else in §6 holds:** a separate confirm, journaled under the
  operator's actor, the apply's locks, idempotent, no API route.
- **Its wording** names the Portfolio Performance file, not its format.

*(Widened by the amendment of 2026-10-09: A10 lists a stored booking whose
row is now refused, A11 names a booking edited since its import and lists a
JSON trade on its price too, and A12 lists a row matched by its figures.)*

**A7. The converter prompt** gains one sentence: a refund of tax is its own
Steuerrückerstattung row, and Steuern is never negative in a converter file.
A1 books a negative Steuern correctly anyway; the sentence keeps new files
simple.

**What does not change:** §1–§4 for a PP CSV row without a negative Steuern;
K1–K8; the converter's worked example (5895.56); the hash of every row; no
format column, no stored file, no import route.

### The identities the building batch pins

| | Identity |
|---|---|
| K9 | For a history with a negative tax unit, every account's cash after the JSON import equals PP's balance and the cash after the PP CSV import of the same history, exact in `Decimal`. `sample_with_negative_tax.json` books **181.49** (today 181.50). A synthetic JSON sale (`amount` 120.00, 10 shares, FEE 5.00, TAX −25.00) into an account holding 1,000.00 leaves **1,120.00** (today 1,145.00): parent 95.00, companion 25.00. Its PP CSV (Betrag 100,00; Gebühren 5,00; Steuern −25,00; Gesamtpreis 120,00) books the same. |
| K10 | Every JSON content hash computed today is byte-identical after the change. Pinned by the digest list `csv_hash_pin_test.exs` already holds for `sample_with_negative_tax.json`, extended by the sale's digest before the first change. |
| K11 | A JSON file applied under the old reading and dropped again inserts nothing (zero transactions, accounts, depots and securities). A drifted re-export of it, with a time of day changed, inserts nothing either. |
| K12 | A JSON sale's realized result leaves the refund out: the synthetic sale is priced **10.00** (today 12.50), and its proceeds equal its parent's cash, 95.00. |
| K13 | A converter CSV row with a negative Steuern books parent plus companion equal to its Betrag. A converter file without one books exactly as before (K4). |
| K14 | A credit row whose parent would book 0 or less is a row error in both parsers. The file's other rows preview, and no hash changes. |
| K15 | The correction, fed by a JSON or a converter file, changes only the listed bookings' cash (and a JSON trade's price, and a cross-currency trade's settlement legs), keeps every hash and id, journals every change, and a second run finds nothing to correct. |

### The asks, answered and deferred (ADR-0043)

| Ask | Source | Verdict |
|---|---|---|
| Does the JSON path count a split-off negative tax twice | this record's deferral, #1098 | **Answered: yes.** A1–A4 |
| Does a JSON sale's realized result carry the refund | found while answering #1098 | **Answered: yes.** A2, K12 |
| A converter file's negative Steuern | found while answering #1098 | **Answered.** A1, A7, K13 |
| A credit row that nets to nothing | #1118 | **Answered.** A5: refused in the preview, with the remedy |
| What an instance that imported JSON does | the owner's D-2 answer of 2026-10-04 | **Answered.** A6: the correction, fed by a re-export. The Sprint 20 plan asks the owner to count the affected rows first |
| PP JSON's `INTEREST_CHARGE` and `FEE_REFUND` types, and a negative FEE unit | found while answering #1098 | **Deferred, with a reason.** The two types are refused rows today, named in the preview. A negative FEE unit is stored as its magnitude, which skews a JSON trade's derived price and the costs; it needs a fee-refund companion of its own, as ADR-0029 made for taxes. Filed at the signature *(The negative FEE unit is answered by the amendment of 2026-10-09, A9: a row error until a fee-refund kind exists. The two types stay deferred, #1177.)* |

### Consequences of the amendment

- **Risk-tier attention.** K10's digest list is the first commit, taken while
  the code is unchanged; K9's red tests come next; the reading, the price,
  the keys, the refusal and the correction follow, each in its own commit.
  The verification pass takes K9–K15 one at a time, K10 and K11 first.
- **ADR-0029** gains a dated note: a JSON trade's hash may carry a price
  input separate from its booked price (A3).
- **The handbooks** (EN, DE) say that a negative tax inside a PP row books as
  a tax refund beside its booking, and that a history imported before the
  release that builds this amendment is corrected by dropping a fresh export
  and confirming the correction section.

## Amendment (2026-10-09): a refund no cash leg can carry, a negative fee unit, and what the correction lists

**Status:** adopted by the merge of the Sprint 21 planning PR; risk-tier
(money and import idempotency), so it is signed before the batch that builds
it. It answers #1188, #1193, #1194 and #1205, and #1177's negative FEE unit.
#1177's two Portfolio Performance types stay deferred. No stored hash
changes.

### Why

**A refund split off a row with no cash leg of its own (#1188).** Both
parsers split a negative tax unit into a `tax_refund` companion for every
kind (`JsonParser`'s units fold, `CsvParser.normalize_fees_taxes/2`), and
the companion books on the row's own cash account. Three kinds have none
that can carry it:

- **A delivery or a security transfer** names no cash account (#1188; the
  CSV parser's account mapping gives these kinds none). The `tax_refund`
  changeset requires one (`Ledger.Transaction`). The apply therefore
  answers `insert_failed` on the companion and rolls back **the whole
  file**, and the same file without the unit imports. Sprint 20's build
  probed the JSON path; the code reads the same for the CSV path.
- **A cash transfer** moves its cash between two accounts.
  `PortfolioPerformance.direction/2` reads a JSON transfer and a CSV sending
  row as a debit. So A1 books the transfer at its cash cell plus r, and the
  refund r on the sender: the sender ends right, and **the receiver ends r
  too high** (synthetic: 105.00 against Portfolio Performance's 100.00).
  Before A1, a JSON transfer booked its `amount` with the refund beside it,
  so the sender ended r too high instead.

Portfolio Performance moves no cash for a delivery. For a transfer it moves
the amount between the two accounts and nothing else
(`Account.getCurrentAmount` sums `getAmount()` alone, as A1's reading
found). A refund booked beside either is a figure PP never shows.

**A negative FEE unit is stored as a positive fee (#1177).** `JsonParser`'s
units fold adds the magnitude of every FEE unit:

- a purchase with FEE 5.00 and FEE −2.00 stores fees 7.00, where PP nets
  3.00;
- A2 then prices it from the cash less 7.00.

The cash is right (the `amount`), but the costs and the price are not, and
no preview line says so. The ledger stores no fee below zero
(`Ledger.Transaction`) and has no fee-refund kind, so an honest booking
needs a kind of its own.

The CSV path differs in both of its cases:

- **A PP CSV's Gebühren** is the sum of the fee units, so it falls below
  zero only when they net below zero. §2's check already refuses such a
  row: PP's Gesamtpreis carries the fee's sign, U reads its magnitude (the
  note of 2026-10-06), and the two never agree.
- **A converter's negative Gebühren** is its fee written with a minus, and
  that note reads it as the fee (`csv_parser_test.exs`, "a row books its
  Gesamtpreis, else its Betrag, and its hash reads the Betrag").

**The correction trusts the hash alone, and the cash alone.**
`Imports.Correction.detect/3`, built in Sprint 20 from §6 and A6, has four
gaps:

- **It lists a row only on a hash hit** (`Applier.row_hashes/2`). A
  re-export can drift in a hashed field: a time of day moves, an ISIN is
  added, an account is renamed. A4's old-reading key then skips the row (the
  applier's `booked_before?` and `old_reading`), so nothing books twice.
  But the booking stored under the old reading is not listed, and it stays
  wrong without a word (#1205). In Sprint 20's UAT a sale's time moved from
  15:30 to 15:31: the stored 120.00 stayed, and the done page described the
  row at 95.00.
- **It decides on the cash alone** (`changes/3`). A JSON trade's price is
  compared only after its cash differs (`put_price`), so a trade whose cash
  agrees keeps its old price. #1194's second case is such a sale:
  - its cash was set to 95.00 by hand;
  - its price is still 12.50;
  - its realized result reads +20.00, where K12 wants −5.00.
- **It reads no history of the booking.** A dividend imported at 9.13 and
  set to 9.20 by hand is listed 9.20 → 9.13, and the confirm rewrites it.
  Only the journal keeps 9.20 (#1194's first case).
- **It never sees a row that A5 refuses.** Such a row is a preview error,
  not an entry. A booking stored under the old reading with its refund
  counted twice therefore keeps its cash r too high.
  `Correction.stored_refusals/2` only changes the row's message to "already
  imported, and it cannot be corrected here", so the operator does not book
  it twice (#1193).

### What changes

**A8. A refund is split off only where the row's own cash leg can carry
it.** A negative tax unit (a JSON TAX unit or a CSV Steuern below zero)
becomes a `tax_refund` companion only on a kind whose own booking moves cash
on one account:

- buy and sell;
- dividend and interest;
- deposit and removal;
- fee, tax and tax refund.

On a **delivery** (inbound or outbound), a **security transfer** or a **cash
transfer** it is a **row error, in both parsers**, named with its remedy.
The rest of the file previews.

- **The message** names the row and its remedy in the shape of A5's
  messages: a CSV row's figures in the file's notation, a JSON row's in the
  reader's.
  - A delivery or a security transfer: "inbound delivery with a tax refund
    of 0,40: a delivery moves no cash to carry it — row not imported. Book
    the delivery by hand without it, and the refund as a tax refund of its
    own if money moved."
  - A cash transfer: "transfer with Gesamtpreis 100,00 and a tax refund of
    5,00: a refund beside a transfer would book on one of its accounts only
    — row not imported. Book the transfer by hand at 100,00, and the refund
    as a tax refund of its own if money moved."

  The board on the Sprint 21 planning PR draws the final text.
- **Its place among the checks** is after `PortfolioPerformance.row_error/1`
  and, on a CSV row, after §2's check, so a value no column holds is still
  named first. It comes before A5, so a receiving transfer row is not
  called a credit that nets to nothing.
- **It fails closed** per row instead of per file, books no cash PP never
  moved, and **changes no hash**. The refused row's would-be entry is built
  exactly as today, with its split-off refund. The preview keeps that entry
  as it keeps a credit that A5 refuses (`refused_credits`), for A10 to read.
- **Not taken:** storing a delivery's taxes with their sign and splitting
  nothing. That changes the delivery's cost basis and needs its own record
  (#1188). It is reopened by a real PP export whose delivery carries a tax
  refund the operator needs in its cost.

**A9. A negative FEE unit is a row error until a fee-refund kind exists.** A
JSON row with a FEE unit below zero is a row error, named with its remedy.
The rest of the file previews.

- **The message:** "buy with a fee refund of 2.00: a refunded fee cannot be
  booked yet — row not imported. Book the buy by hand at the cash Portfolio
  Performance shows, Gesamtpreis 1,003.00." The JSON `amount` is named
  "Gesamtpreis", as the board of 2026-10-07 names it (A5).
- **Its place** is after `row_error/1` and before A8 and A5, so a row with
  a fee refund is named for that first.
- **The hash keeps reading what it read**, as A3 keeps a JSON trade's old
  price. The units fold does not change, so the would-be entry carries the
  fee every stored row was hashed with: the magnitudes summed, 7.00 for
  FEE 5.00 and FEE −2.00. The preview keeps that entry as A8 keeps its
  rows. No row is booked with a fee other than the one its hash reads.
- **Not taken: a signed fold.** It would book a net fee of zero or more
  (3.00 above). But that stored fee would differ from the hash's fee input
  and need an input of its own, and neither the price nor the costs could
  show a refund. That belongs to the fee-refund record, with its kind
  (#1177).
- **The CSV path keeps §2 and the note of 2026-10-06** (see Why). A PP
  CSV's fee units netting below zero already fail §2's check, and a
  converter's negative Gebühren is read as its fee.

**A10. A stored booking whose row is now refused is listed, without a
confirm (#1193).** A row that A5 or A8 refuses may have a would-be booking
that a live transaction holds by its content hash (the lookup
`Correction.stored_refusals/2` makes today). The correction section then
lists that booking in a state of its own: **not correctable here**.

- **What the line shows:**
  - each cash account the row moves, as stored and as the file states it.
    "As stored" is the booking and the refund stored beside it, found by
    the refund's hash with its row. "As the file states it" is the row's
    cash cell, which in Portfolio Performance is all the row moves;
  - their difference;
  - the refusal's remedy, for the stored booking: replace it by hand.
    - A5's sale: delete the stored sale and the refund beside it, then book
      the sale by hand and the refund as a tax refund of its own.
    - A8's transfer: set the transfer's cash to the file's figure, and
      delete the refund beside it unless money moved.
- **No confirm.** The ledger refuses a cash of zero or less, so no
  automatic write exists for A5's booking. A8's transfer could take its
  cash, but the refund beside it would stay. The correction never deletes a
  booking: it writes a cash, a JSON trade's price and a trade's settlement
  legs, and nothing else (§6, A6).
- **The row error keeps saying that the row is already imported**, for A8's
  rows as for A5's (`Imports.row_errors/2`), so no remedy books it twice.
- **A9's rows.** A stored booking with a negative FEE unit holds the cash
  the file states (its `amount`). Its row error says it is already imported
  and names its fee as stored. It is listed here only when a cash account's
  stored figure differs, which takes a negative tax unit on the same row.
  Its fee stays as stored until the fee-refund record (#1177).
- **A hash a merge retired** has no live booking to list. Its row error
  says the row is already imported, as today.

**A11. A booking edited since its import is named, not rewritten; a JSON
trade is listed on its cash or its price (#1194).**

- **The journal decides** (ADR-0017). A booking counts as edited since its
  import when its journal (the `Journal.Entry` rows for the transaction)
  holds an update by an actor other than these two:
  - the importer (`actor_type` `import_session`);
  - the correction (`owner_ui` labelled "import correction",
    `Imports.correction_actor/0`).

  The update counts only when its `before` and `after` differ in a figure
  of the row: the cash, the price, the quantity, the fees or the taxes.
  These updates are not edits of the row's figures:
  - a merge's re-pointing (`Lifecycle.MergeWriter.reassign_transaction/3`);
  - the settlement legs a backfill writes under a system actor
    (`Ledger.SettlementBackfill`);
  - a note.
- **Such a booking is listed in a state of its own: edited since its
  import.** The line shows the booking's stored figures and the file's, and
  carries no confirm. The confirm leaves the booking as the operator made
  it, and the journal keeps both.
- **#1194's two cases:**
  - the dividend set to 9.20 by hand is named with 9.20 and 9.13, and stays
    9.20;
  - the sale whose cash was set to 95.00 by hand is named with its price,
    12.50 stored and 10.00 per the file. The operator sets the price by
    hand.
- **A JSON purchase or sale is listed when its cash or its price differs**
  from what the file books today, each compared at its column's scale. A
  line whose cash agrees shows a difference of 0.00 and its price lines,
  and the confirm writes the price alone. A CSV row's price is Kurs from the
  file, and it is still never compared or written (A6).
- **Not taken:** a per-line choice that lets the file win over a hand edit.
  It is reopened by an operator who asks for one.

**A12. A row matched by its figures is listed too, and has a confirm only
without a twin (#1205).**

- **When:** no stored transaction holds the row's content hash, and the
  economic layer matches the row under A4's old reading. That reading is
  the key of `old_reading`: the hash's amount as the cash and, on a JSON
  trade, the hash's price as the price. The stored booking is listed with
  the line "matched by its figures, not by its import hash". A row that the
  booked reading's key matches is booked as the file reads it, and it is
  not listed.
- **How it is judged:** as the apply's dry run judges it
  (`Applier.reimport_counts/3`, under the preview's prefill, ADR-0050 §4).
  The row's accounts and security are resolved, and a row whose account or
  security does not exist yet matches nothing.
- **Its confirm, only without a twin.** The line carries a confirm only
  when both of these hold:
  - exactly one stored booking of the portfolio holds that key. The
    pre-import set counts its bookings per key, where today
    `load_existing_dedup_keys` keeps a set;
  - no other row of the file claims that booking. A row with a hash hit
    claims the booking it hits, and a row without one claims every booking
    that either of its readings' keys matches.

  Otherwise the line is listed without a confirm and says why: "two stored
  bookings match these figures", or "row N claims this booking". The
  economic key cannot tell two genuine twins on one date apart, and
  correcting the wrong one is worse than correcting none.
- **What its confirm writes** is what §6 and A6 write for a hash hit: the
  cash, a JSON trade's price, and a trade's settlement legs.
  - A11 holds for it.
  - A6's rule on a split-off refund holds too: the refund must be stored
    beside the booking. Here it is found by its own hash or its economic
    key, as the apply finds it (ADR-0029, the 2026-09-25 amendment).
  - The confirm judges each row again under the apply's account-identity
    lock and the bookings' row locks, so it corrects what is stored when it
    runs.

**Note (2026-10-31): a booking made by hand is not the import's.** A12
finds a booking by its figures, so it can find one that has no import hash
and that the operator entered with the figures an old import would have
stored. A11 read only updates, so such a booking was matched and rewritten,
against A11's purpose: a correction never rewrites a figure the operator
made. Decided while building (flippable by the owner's comment): a create
by any actor other than the importer (`import_session`) counts as made by
hand. The line reads edited since its import, with the date of the entry,
and carries no confirm (`Correction.detect/3`, #1205, #1194).

**Note (2026-10-31): where A12's economic keys are read.** Since the
preview's dry run became a lock-free simulation (ADR-0050's note of
2026-10-31, H53), it stops while another writer holds the portfolio's
account-identity lock. Read that way by the confirm, a rename of another
account in flight cut a confirmed correction down to its hash hits without
a word. The confirm now reads the keys inside its own transaction, under
the identity lock it already holds (`Applier.economic_keys_in_transaction/2`),
so it waits for that writer as the apply does. The Imports page takes the
keys from the one background dry run that refines its counts, and does not
simulate the file again in the page's process; until that run answers, the
section lists what the hash lookup found, says it is still comparing by date
and figures, and offers no confirm. The run is made only when a row no
stored hash holds reads otherwise under A4's old reading and the portfolio
holds a booking (`Correction.economic_keys_needed?/2`); otherwise the hash
lookup alone lists the correction (#1205).

**Note (2026-10-31): a stored refund counts for one row.** A6's rule on
A12's path found a refund by its economic key whenever any stored refund
held that key, and it read the refunds of the row itself by a row number a
split-off refund does not carry, so the rule held for every row. Two
same-day sales with equal refunds, one refund deleted by hand, were both
listed with a confirm, and the confirm took 25.00 more out of the cash than
the file states. The twin rule now applies to the refunds too: a refund
found by its key counts only while the stored refunds under that key, less
those a hash hit claims, are at least as many as the file's refunds found
by that key. Otherwise its row is not listed, since the economic key cannot
tell which row's refund is gone (`Correction.detect/3`, #1205, #1193).

**Note (2026-10-31): the confirm writes what its dialog offered.** The
confirm judged every row again under its locks and wrote every line it
then found confirmable, so it could write a line its dialog never offered:
after the page's dry run stopped, the dialog offered the hash hits alone
while the confirm also wrote a row found by its figures; and a twin the
dialog said stays as it is was written once its other twin was deleted
before the confirm. Decided while building (flippable by the owner's
comment): the page sends the lines its dialog offered, each by its file
row and stored booking, and the confirm writes only those that still carry
a confirm under its locks (`Correction.apply_listed/4`). A line found there
that the dialog did not offer is written by no one; the result names it
with the done page's remedy, to drop the same file again (#1205). A line
offered that no longer carries a confirm is still left as it is.

**Everything else in §6 and A6 holds:**

- a separate confirm, which writes only the lines that carry one;
- each change journaled under the operator's actor labelled as the import
  correction, with its before-image;
- the apply's locks;
- a second drop of the same file finds nothing more to correct;
- no `/api/v1` route and no MCP tool;
- a hash hit still inserts and changes nothing (K8);
- no all-clear badge.

**What does not change:**

- the content hash of every row, stored or new;
- §1–§5 and A1–A7, except that A8 narrows A1's split to the kinds it
  names;
- K1–K15, and the converter's worked example (5895.56);
- no format column, no stored file, no import route.

### The identities the building batch pins

Every figure is synthetic, in EUR, on 2026 dates. The names are the cash
accounts Test-Cash and Test-Savings, the depot Test-Depot and the security
Arbolia Inc. (ISIN USEXMPL10014, the fixtures' own). Every figure is exact
in `Decimal`. "The old reading" is what the importer booked before A1: the
cash cell whole, a JSON trade priced the old way, the refund beside it.

| | Identity |
|---|---|
| K16 | A JSON file has three rows: a deposit of 1,000.00 (2026-02-02); an inbound delivery of 10 Arbolia Inc. with a TAX unit of −0.40 (2026-02-03); and a purchase of 5 shares (`amount` 501.00, FEE 1.00, priced 100.00; 2026-02-04). It previews with **one row error**, the delivery's. The other two rows preview and book: Test-Cash **499.00**, and Test-Depot holds 5 shares. Today the apply answers `insert_failed` on the split-off refund and stores nothing. The same history as a PP CSV previews and books the same: an Einlieferung with Steuern −0,40, and the Kauf with Betrag 500,00, Gebühren 1,00 and Gesamtpreis 501,00. Pinned by `json_parser_test.exs` and `csv_parser_test.exs` (the row error; the rest previews) and `negative_tax_booking_test.exs` (the balances). Mutation: drop the deliveries from A8's kinds, and the apply rolls the file back again. |
| K17 | A JSON cash transfer of 100.00 from Test-Cash to Test-Savings with a TAX unit of −5.00 (2026-02-10), after a deposit of 1,000.00, is a row error, and the deposit books: Test-Cash **1,000.00**, and nothing books on Test-Savings. Today the transfer books at 105.00 with the refund on Test-Cash: Test-Cash 900.00 and Test-Savings **105.00**, where PP shows 900.00 and 100.00. Its PP CSV (Umbuchung (Ausgang), Betrag 105,00, Steuern −5,00, Gesamtpreis 100,00) is the same row error; today it books the same 105.00. Pinned by the two parser tests and `negative_tax_booking_test.exs`. Mutation: let A8 split a cash transfer's refund, and Test-Savings reads 105.00. |
| K18 | A JSON purchase of 10 Arbolia Inc. with `amount` 1,003.00 and FEE units 5.00 and −2.00 (2026-03-03), after a deposit of 2,000.00, is a row error, and the deposit books: Test-Cash **2,000.00**. Today the purchase books its cash right, 1,003.00 (Test-Cash 997.00). But it books fees **7.00**, where PP nets 3.00, and a price of **99.60**, where PP's is 100.00. A converter CSV's Gebühren written −2,50 still books a fee of 2,50 (the note of 2026-10-06). Pinned by `json_parser_test.exs`, `negative_tax_booking_test.exs`, and `csv_parser_test.exs`'s "a row books its Gesamtpreis, else its Betrag, and its hash reads the Betrag", unchanged. Mutation: drop A9's check, and the purchase books fees 7.00. |
| K19 | The history: a deposit of 1,000.00 (2026-04-01), a purchase of 10 Arbolia Inc. for 100.00 (2026-04-02), and #1118's sale (`amount` 20.10, 10 shares, FEE 5.00, TAX −25.00; 2026-04-15). It is stored under the old reading: the sale at 20.10, priced 2.51, with the refund 25.00 beside it. Test-Cash reads **945.10**, where PP shows 920.10. A re-drop lists the sale **without a confirm**: Test-Cash +45.10 as stored and +20.10 as the file states, a difference of −25.00, with A5's remedy. Its row error says it is already imported. Nothing writes it: Test-Cash stays 945.10 until the operator replaces the sale by hand. Pinned by `cash_correction_test.exs` and `refused_row_booked_test.exs`. Mutation: give the line a confirm, and the test's "nothing to confirm" fails (the ledger would refuse the −4.90 the confirm writes). |
| K20 | K17's JSON file is imported under Sprint 20's reading (release 2026.10.13): its transfer at 105.00, the refund 5.00 on Test-Cash. Dropped again, the transfer is listed **without a confirm**. Test-Cash reads −100.00 both as stored and as the file states. Test-Savings reads **+105.00** as stored and +100.00 as the file states. The same file stored under the old reading (the transfer at 100.00, with the refund beside it) lists Test-Cash −95.00 as stored against −100.00, and Test-Savings +100.00 on both sides. Nothing is written, and the row error says the row is already imported. Pinned by `cash_correction_test.exs`. Mutation: let the confirm correct the transfer's cash, and Test-Cash ends 905.00 with the refund still beside it. |
| K21 | The history: a deposit of 1,100.00 (2026-03-02), a purchase of 10 Arbolia Inc. for 100.00 (2026-03-03), a dividend of 9.13 (2026-05-15), and a sale of K9's shape (`amount` 120.00, 10 shares, FEE 5.00, TAX −25.00; 2026-06-15, 15:30). It is stored under the old reading: Test-Cash 1,154.13. The dividend is then set to 9.20 by hand (`owner_ui`): Test-Cash 1,154.20. A re-drop lists the sale with a confirm (120.00 → 95.00, price 12.50 → 10.00). It names the dividend as edited since its import (9.20 stored, 9.13 per the file), without a confirm. After the confirm, Test-Cash reads **1,129.20**: PP's 1,129.13, plus the operator's 0.07, kept. Today the confirm rewrites the dividend too, to 1,129.13. A cross-currency sale whose only update since its import is the backfill's legs (`system_job`, "settlement_backfill") is still listed with its confirm. Pinned by `cash_correction_test.exs`. Mutations: ignore the journal, and the dividend reads 9.13; count the backfill's update as an edit, and the cross-currency sale is not corrected. |
| K22 | K21's sale is stored with its import hash at the cash 95.00 and the price 12.50, and its journal holds no other actor's edit (the test stores it so). Today it is not listed, and its realized result reads **+20.00**. After the change it is listed with a confirm: its cash 95.00 on both sides (a difference of 0.00) and its price 12.50 → 10.00. The confirm writes the price alone, and the realized result reads **−5.00**: proceeds of 95.00 against a cost of 100.00, as K12 has it. Pinned by `cash_correction_test.exs`, beside "a JSON sale whose price agrees lists its cash alone". Mutation: compare the price only after the cash (today's `changes/3`), and nothing is listed. |
| K23 | The history: a deposit of 1,100.00, a purchase of 10 Arbolia Inc. for 100.00, and K21's sale. It is stored under the old reading: Test-Cash **1,145.00**. A re-export with the sale's time moved from 15:30 to 15:31 books nothing (K11). It lists the sale as "matched by its figures", with a confirm: 120.00 → 95.00, price 12.50 → 10.00. After the confirm, Test-Cash reads **1,120.00**, PP's balance. Today nothing is listed, and Test-Cash stays 1,145.00. Pinned by `cash_correction_test.exs` and `reimport_older_readings_test.exs`. Mutation: list hash hits only (today's `detect/3`), and nothing is listed. |
| K24 | Twins. The history: a deposit of 1,100.00, a purchase of 20 Arbolia Inc. for 200.00, and two equal sales on 2026-06-15, A at 15:30 and B at 16:10, each of K21's shape. Both are stored under the old reading: Test-Cash **1,190.00**, where PP shows 1,140.00. (i) A re-export that moves both times by a minute lists both sales without a confirm ("two stored bookings match these figures"), and the section offers no confirm. (ii) A re-export that moves only B's time lists A with a confirm (its hash hit) and B without one (two bookings match B's figures). The confirm corrects A: Test-Cash **1,165.00**. A second drop of that file lists B with a confirm (its twin corrected, so one booking matches), and that confirm brings Test-Cash to **1,140.00**. Pinned by `cash_correction_test.exs`. Mutation: test the key's membership instead of counting its bookings, and (i) offers a confirm. |
| K25 | A digest list is taken on unchanged code (`main` at 6f9d7d1) before the first change. It covers every row of the K16–K24 files and every refund split off them. Each digest comes from the row's entry or, for a row the code already refuses (K19's sale, under A5), from the would-be entry the preview keeps. After every commit each row hashes byte-identically, including a row that A8 or A9 now refuses. K2's and K10's lists stay as they are. Pinned by `csv_hash_pin_test.exs`. Mutation: fold the FEE units with their sign in the would-be entry, and K18's purchase hashes over fees 3.00 instead of 7.00 and fails its digest. |
| K26 | Every confirm journals one update per booking it writes, under `owner_ui` labelled "import correction", with its before-image. It writes no line that carries no confirm, and it keeps every `import_hash` and id. A second drop of K21's file after its confirm lists the dividend alone, still edited since its import, and offers no confirm. A second drop of K23's file lists nothing. The ordinary apply of every file above changes no stored value (K8). Pinned by `cash_correction_test.exs` and `imports_correction_live_test.exs` (the section's states, and no confirm button when no line carries one). Mutation: let the confirm write every listed line, and K19's ledger refusal rolls the whole confirm back. |

### The asks, answered and deferred (ADR-0043)

**Where the asks come from:** the bodies and comments of #1188, #1193,
#1194, #1205 and #1177, and the asks table of the amendment of 2026-10-07.

| Ask | Source | Verdict |
|---|---|---|
| A delivery or a security transfer with a negative tax unit rolls back the whole file | #1188 | **Answered.** A8: a row error with its remedy, in both parsers; the rest previews |
| A cash transfer with a negative tax unit books its receiver r too high | #1188, the comment of 2026-10-08 | **Answered.** A8, and A10 for a transfer already stored |
| A negative FEE unit is stored as a positive fee | #1177; the amendment of 2026-10-07, deferred | **Answered for now.** A9: a row error until a fee-refund kind exists. No hash changes |
| PP JSON's `INTEREST_CHARGE` and `FEE_REFUND` types, and how a fee refund books | #1177 | **Deferred, with a reason.** They need two new ledger kinds, `interest_charge` (cash out, a cost) and `fee_refund` (cash in, a negative cost). Those change the data model and the Costs report, so they need an ADR-0028 amendment of their own. Until then the two types are named, refused rows, and A9 refuses a negative FEE unit. #1177 stays open, `needs-decision` |
| How the correction treats a stored booking whose row A5 now refuses | #1193 | **Answered.** A10: listed with its figures and its remedy, without a confirm |
| A booking edited by hand since its import | #1194, the first case | **Answered.** A11: named from the journal, never rewritten |
| A JSON trade whose cash agrees while its price does not | #1194, the second case | **Answered.** A11: listed on its cash or its price |
| A drifted re-export leaves a booking stored under the old reading wrong without a word | #1205 | **Answered.** A12, with the twin rule |
| A refused row whose re-export drifted | found while writing A10 | **Deferred, with a reason.** A refused row is a preview error, and the dry run does not resolve it, so it has no economic key. A10 therefore finds its stored booking by its hash alone, and its row error gives the refusal's remedy, which would book it a second time. The case needs a refused row (rare) whose re-export also drifted (rare), and fixing it means resolving refused rows outside the apply's run. Filed at the signature *(Answered for A8's and A9's rows by the note of 2026-11-01, #1219: the row's names resolve read-only and its booking is matched by its figures; A5's rows keep their remedy.)* |
| A ledger form for a sale whose proceeds are negative | #1193, what would reopen it | **Not taken.** A5 stands: it needs a fee companion that the hash would not read |
| A per-line choice that lets the file win over a hand edit | #1194, what would reopen it | **Not taken.** Reopened by an operator who asks for it |

### Consequences of the amendment

- **Risk-tier attention.** The parsers (A8, A9) and the correction
  (A10–A12) each ship as their own commit group, TDD first, with exact
  `Decimal` fixtures, in this order:
  1. K25's digest list is the first commit, taken while the code is still
     unchanged, with the K16–K24 files as its fixtures;
  2. the red tests come next: K16–K18 at the parsers and the apply, then
     K19–K24 at the correction, each failing for the reason this record
     names;
  3. the parsers come before the correction, because A10 reads the would-be
     entries that A8 and A9 keep: A8 first, then A9;
  4. the correction follows, each step in its own commit: A10; A11 (the
     journal, then the price); A12 (the economic match, then the twin
     rule);
  5. the section's states are built last, against the board.

  The verification pass takes K16–K26 one at a time:
  - K25 and K26 first, because they protect every instance that has
    already imported and every write the confirm makes;
  - then K19, K20, K21 and K24, the four that keep a write from happening;
  - then the rest.

  Each mutation check runs once and is reverted. The reviewer briefing
  calls out each of them.
- **The board.** The Sprint 21 planning PR's board draws these items
  before anything is built:
  - the correction section's three new line states: not correctable here
    (A10); edited since its import (A11); matched by its figures, with a
    confirm and without one (A12);
  - the text of A8's and A9's row errors;
  - the price-only line (A11);
  - the section's heading and finding sentence, which now cover lines
    without a confirm;
  - its confirm, which counts and totals only the lines it writes and is
    absent when no line carries one;
  - its state while the dry run that A12 reads has not answered.
- **Coverage, both ways.** The correction keeps no `/api/v1` route and no
  MCP tool, and the refusals are preview rows, because the import is an
  operator action (ADR-0029; §6). Every corrected value is read through the
  existing reads. The PR says so.
- **ADR-0029 gains no note,** because no hash input changes. ADR-0017's
  journal is read, not changed. The two deferred types wait for their
  ADR-0028 amendment.
- **The handbooks** (EN, DE) gain three things in "A negative tax inside a
  row": a delivery or a transfer with a tax refund, a fee refund, and the
  correction's three new line states.
- **The owner's instance.** Until the release that builds this amendment,
  a correction confirmed on the live instance rewrites a booking edited by
  hand since its import, and misses a drifted row. The Sprint 21 plan asks
  the owner to hold that confirm until then.
- **Registry.** #1188, #1193, #1194 and #1205 close by the keyword of the
  PR that builds this amendment. #1177 stays open for its two types,
  relabelled `needs-decision`. The refused row whose re-export drifted is
  filed at the signature under #416.
- Nothing here creates, stores or transmits an order. Nothing acquires data
  the instance does not already hold, and nothing calls out.

## Note (2026-11-01): the refusal list gains three JSON v1 rows, and a refused row already booked says so

Sprint 22's R3 (the plan of 2026-11-01). The rows the JSON v1 parser
refuses at the preview, each a row error naming its reason while the rest
of the file previews and books, were: an unknown type, a value no column
holds, a currency the catalog does not list (#948), a transfer without its
other side (#1044), A9's negative FEE unit, A8's refund beside a delivery
or a transfer, and A5's credit that nets to nothing. They gain:

- **A `time` the parser cannot read (#1306).** The time is a content-hash
  input (ADR-0029), and reading an unreadable one as no time let two
  same-day rows that differ only in it share one hash: the second counted
  as already imported, and one booking stood for two. Such a row is now
  refused, "unreadable time “9:15 AM”: use HH:MM or HH:MM:SS — row not
  imported". An absent or blank time is still no time, and every value
  read before reads as it did, so no stored hash moves. Its place is with
  the date's checks, before anything else of the row is read.
- **A kind that books on a security, without one (#1305).** A dividend, a
  purchase, a sale, a delivery either way or a security transfer without a
  `security` previewed clean, and the apply then refused the whole file on
  "Security can't be blank". It is now refused at the preview, "dividend
  without a security — row not imported", each kind in its own words. An
  interest payment, a fee or a tax books with or without one and is not
  refused. Its place is after a transfer without its other side and
  before `row_error/1`. No hash changes: such a row was never stored.
- **A negative `amount` on a row that moves cash (#1307).** Portfolio
  Performance writes the amount as a magnitude, the kind carrying the sign.
  A removal of `-10.00` previewed without a word, and the apply skipped it
  as "without an amount", the wrong reason; a credit was called A5's
  booking that nets to nothing. It is now refused at the preview, "removal
  with a negative amount (-10.00): give the magnitude; the kind carries the
  sign — row not imported", each kind in its own words, the figure in the
  reader's notation. Its place is first among the money checks, after
  `row_error/1` and before A9, A8 and A5. No hash changes: a ledger
  booking's cash is above zero, so no such row was ever stored.

**A refused row whose booking already exists (#1219).** A row A8 or A9
refuses carried its remedy, "book it by hand", even when that booking was
already stored: entered by hand after an earlier drop (a hand booking
carries no import hash), or imported from an export whose hashed fields
drifted since (the deferred ask "a refused row whose re-export drifted"
below). The preview now matches the remedy's booking by its figures on the
economic layer and, where it finds it, says "already booked" and names it
instead of the remedy (board ux-design-2026-11-01-sprint22/03 ③;
`Imports.RefusedMatch`, `Imports.row_errors/2`):

- **The match.** The row's names resolve read-only, as the apply's prefill
  resolves them (an account by its live name, then a former one; a
  security by the matching ladder). `DedupKey.of/1` compares the portfolio,
  kind, date, security, the accounts the kind books on and the quantity,
  against every stored booking of the portfolio, imported or by hand. The
  price, fees and taxes are left out, because the remedy changes how the
  row splits its cash among them; the cash itself compares beside the key:
  each account the stored booking moves must move the row's cash cell, the
  cash Portfolio Performance shows and every A8 and A9 remedy books. A
  booking a row of the file holds by its content hash is that row's.
- **Two matches** are both named and neither is chosen, so the row never
  names a booking other than its own.
- **A5's rows are not matched.** Their remedy books a cash the file does
  not state, so a match by the remaining figures could name another booking
  of the same day: #1219's "what would change the answer". They keep their
  remedy.
- **A row whose hash the history holds** keeps A10's message, as before.

No hash, key or apply condition changes, and nothing is written: the match
only changes what the preview says. *To flip by comment:* "word the remedy
'if not booked yet'", #1219's fallback.


## Amendment (2026-11-02): an edit of a trade's figures states its cash

**Status:** adopted by the merge of the Sprint 23 planning PR. Risk tier
(how a stored booking is corrected, ADR-0036), so it is the owner's and is
signed before the batch that builds it. It answers #1371.

**Why.** §1 books a Portfolio Performance row's Gesamtpreis as its cash, and
§2 refuses a row whose cash misses quantity × price ± fees and taxes by more
than a cent. Nothing signed says what happens to that cash when the
operator later corrects the row. Today an edit of the quantity, the price,
the fees or the taxes leaves the stored cash as it was: an imported buy, 10
at 80.00 EUR, fees 5.00, taxes 1.00, cash 806.00, has its price corrected
to 81.00 and keeps cash 806.00. The cash projection and the holding's cost
read 806.00, the lot (realized gains, trade returns) reads 816.00, and the
row is exactly one §2 would have refused at import (Sprint 22's money and
idempotency lens, on `main` before Sprint 22).

Two answers were open: (a) the edit re-derives the cash from the new
figures, as a booking made by hand is derived; (b) the edit is refused
unless it states the cash too. **(b) is adopted**, because the stored cash
of an imported row is the broker's figure: a silent re-derivation would
overwrite it on a typo fix of an unrelated field, and the result would be
the app's guess where the operator or the broker had stated a figure.

**What changes.**

1. **The rule.** A buy or a sell that stores a cash amount (`gross_amount`)
   and no settlement legs keeps the §2 relation on every write: an update
   that changes its quantity, price, fees or taxes must state
   `gross_amount` too, and the stated cash must agree with the new figures
   to the cent, as §2 asks of an imported row. An update that changes none
   of the four (a date, a note, an account) needs no cash and keeps it.
2. **Every write path.** The JSON API's `PATCH /api/v1/transactions/:id`
   refuses such an update with a 422 naming `gross_amount` ("is required
   when quantity, price, fees or taxes change on a booking that stores its
   cash"); the MCP tool says so in its description; the booking drawer
   shows the cash field on such a row, prefilled with the cash the new
   figures derive, and saves only once the operator has seen it (the field
   is part of the submitted form, so a save always states it). Board
   `ux-design-2026-11-02-sprint23/02` ①a.
3. **A cross-currency row with legs** is unchanged: ADR-0015's settlement
   guard already relates its legs and its cash. **A legless cross-currency
   row** that ADR-0015's amendment of 2026-11-01 opens in its stored
   currency follows this rule, so that amendment's point 2 ("corrected as
   on any one-currency row") inherits it.
4. **Nothing stored changes; what is wrong is listed.** Rows already edited
   under the old behaviour are not rewritten. A read-only check lists every
   stored buy or sell whose cash misses its quantity × price ± fees and
   taxes by more than a cent (`GET /api/v1/transactions/cash_mismatch`, with
   its MCP read, the shape of #1290's rate-only read: each row with its
   stored cash, the cash its figures derive, the difference, and a remedy
   sentence). The Overview's data-quality line names their count when it is
   above zero, linking to the history filtered to them (board 01 ①a's
   pattern). The operator states the cash; no figure is re-derived on the
   operator's behalf.

**The identity the building batch pins.** The example above: the PATCH of
price 81.00 alone is refused with the named 422 and the row stays as it
was; the PATCH of price 81.00 with `gross_amount` 816.00 stores both, and
the cash projection, the holding's cost and the lot all read 816.00; with
`gross_amount` 806.00 it is refused by §2's check. The drawer's save of the
same edit sends 816.00 unless the operator changes the field.

**Asks (ADR-0043).**

| Ask | Answer |
|---|---|
| Re-derive or refuse? | Refuse unless stated, (b), above. |
| Which fields trigger it? | Quantity, price, fees, taxes; not the date, the note or the accounts. |
| What about rows already edited? | Not rewritten; listed by a read-only check (point 4). Deferred: a bulk restatement, reopened by a list longer than the operator wants to edit by hand. |

*To flip by comment:* "(a)". The edit then re-derives the cash on every
write path, the drawer shows the derived figure read-only, and point 4's
check still lists the rows edited before.

**Note (2026-11-02, the building batch).** "To the cent, as §2 asks of an
imported row" is read the way §2 reads: both sides rounded to two places,
apart by at most 0.01 **plus the price's own rounding**, |quantity| × half a
unit of the price's last digit, read off the stored price without trailing
zeros at two places at least and six at most. §2 never relates quantity ×
price to the cash: a CSV row stores its Kurs as Portfolio Performance writes
it, a rounded display of Betrag ÷ Stück, and a JSON row its price rounded to
the column's six places. Rows that pass §2 therefore miss quantity × price ±
fees and taxes by more than a cent (synthetic: 7 at 14,29 for a Betrag of
100,00 by 0.03; 1,234 at 12,3457 for 15.234,56 by 0.0338; 123,456.789 shares
for 1,000,000.00 at 8.099960 by 0.047), and a cent alone would list them
untouched and refuse their correction. With the allowance none is listed,
and #1371's identity holds: 806.00 against 816.00 is refused, the tolerance
of 10 at 81.00 being 0.06. **The type** joins the four figures: a buy turned
into a sell, or back, flips the relation's sign, so such an update states
the cash too, point 1's "on every write" (the error's wording is
unchanged). *2026-11-02, the sprint PR's closing act:* a cash stated alone,
different from the stored one, is checked against the stored figures the
same way, since point 1 keeps the relation on every write; without it a
cash-only edit of the row corrected to 81.00 and 816.00 back to 806.00
recreated #1371's two costs. The price's own rounding is allowed on an
edit only while the edit leaves the price as stored: a price the edit sets
is exact, so its tolerance is the cent alone (100,000 shares re-priced to
0.10 would otherwise allow 500.01, 4.99 % of the cash); the read-only check
keeps the allowance for every stored price, so an untouched import is never
listed. Of the identity's readings, the cash projection and the lot read
816.00 while the holding's cost reads 810.00, quantity × price with the fees
and taxes left out as holdings always read it (`Ledger`, ADR-0033), so "all
read 816.00" above holds for the cash and the lot, not for the holding's
cost. The refusal's wording names the kind since the closing act too: "is
required when quantity, price, fees, taxes or buy/sell change on a booking
that stores its cash". No decision changes.

## Note (2026-11-02): the refusal list gains the CSV time row

Sprint 23's R1 (#1370; the plan of 2026-11-02, D-3: a note, not an
amendment). The note of 2026-11-01 made a JSON v1 `time` the parser cannot
read a row error (#1306). The CSV parser had the same defect: the time it
reads from `Datum` after the date ("2025-03-03 09:15:00") was read as no
time whenever it could not be parsed, so two same-day rows differing only
in such a time shared one content hash (ADR-0029), and the second counted
as already imported and was silently not booked.

- **The refusal.** Such a row is now refused at the preview, "unreadable
  time “9:15 AM”: use HH:MM:SS — row not imported" ("Uhrzeit „9:15 AM“
  nicht lesbar: HH:MM:SS angeben — Zeile nicht übernommen"), and the rest
  of the file previews and books. `PortfolioPerformance.csv_time_message/1`
  names the value as `time_message/1` does.
- **Its place** is with the date's checks: after the date (an implausible
  or unreadable date is named first), before anything else of the row is
  read. A row of an unknown type is named for its type, as before.
- **No hash moves.** A `Datum` without a time, or with a blank one, is
  still no time, and so is midnight. Every value read before reads as it
  did: HH:MM:SS, with a fraction, a `T` before it or a zone after it (the
  zone dropped, as before). The time and the digest of every such shape,
  and of every row of the CSV fixtures, were pinned on the code before the
  change (`CsvHashPinTest`).
- **HH:MM stays unread**, and the wording therefore names one form where
  JSON v1's names two. The CSV never read "09:45": it was no time, so a
  row imported from such a file is stored with a hash without one, and
  reading it now would book that row a second time on a re-drop. It is
  refused like any other unreadable time, except midnight: "00:00" reads as
  no time, as "00:00:00" does, since refusing it protects no stored hash
  (the sprint PR's closing act, 2026-11-02). *To flip by comment:* "read
  HH:MM", which moves the hash of every row stored from such a file and so
  needs an amendment of its own.

No booking that was correct changes, nothing is written, and no API or MCP
surface changes: the import is an operator action, its preview without an
`/api/v1` route or a tool (ADR-0029; the amendment of 2026-10-09).

## Note (2026-12-22): the refusal list gains every row without its account or depot

A note, not an amendment (the test review, C-11). The list named a transfer
without one of its sides (#1044) and a CSV buy or sell without its
`Gegenkonto`. Every other row that named no account or depot its kind books
on previewed clean, and the apply then refused the whole file on "Cash
account can't be blank".

- **The refusal.** Such a row is now refused at the preview, and the rest of
  the file previews and books. What a kind books on is what the ledger
  requires of it (`Ledger.Transaction`). A CSV row needs its `Konto`, the
  depot of a buy, a sell or a delivery and the cash account of any other
  row: "deposit without an account — row not imported" ("Einlage ohne Konto
  — Zeile nicht übernommen"), each kind in its own words. A JSON v1 row that
  moves cash needs its `account` and reads the same; a trade or a delivery
  needs its `portfolio`, "buy without a depot — row not imported"; a
  security transfer without its `portfolio` reads "transfer without an
  account", as the CSV's does.
- **Its place** is that of a transfer without its other side, before a kind
  that books on a security without one (#1305) and before `row_error/1`.
- **A CSV row without its security.** #1305 named a JSON v1 row of a kind
  that books on a security, without one; a CSV row of these kinds with a
  blank `Wertpapier` still previewed clean and failed the whole file on
  "Security can't be blank". Both formats now read "dividend without a
  security — row not imported", in the place #1305 gives it.
- **No hash changes:** the ledger refuses such a booking, so no such row was
  ever stored. A name the ledger does not ask for, a dividend's depot or a
  delivery's account, may still be missing.

## Note (2026-12-22): the refusal list gains a row whose quantity or price the ledger refuses

A note, not an amendment (the test review, C-12). A row that moves shares
without a positive number of them, and a trade whose price is missing or
below 0, previewed clean, and the apply then refused the whole file on
"quantity must be greater than 0" or "price must be greater than or equal to
0".

- **The refusal.** Such a row is now refused at the preview, and the rest of
  the file previews and books. The rule is the ledger's
  (`Ledger.Transaction`), read on the value its column keeps, rounded first:
  a buy, a sell, a delivery and a security transfer need a quantity above 0,
  "buy without a quantity above 0 — row not imported" ("Kauf ohne Stückzahl
  über 0 — Zeile nicht übernommen"), in both formats. A CSV buy or sell needs
  a `Kurs` of at least 0, and a CSV delivery may have none, but not one below
  0. A JSON v1 row states no price: a purchase's is its `amount` less its
  fees and taxes, the taxes read with their sign (A2), so an `amount` below
  them is refused with both figures. A sale's price falls below 0 only with
  its cash, which A5 already refuses.
- **Its place:** the quantity is checked in `row_error/1`, before the bounds
  of the columns, so it is named before a price derived from it, and before
  every check of the row's cash. The CSV's `Kurs` follows it, before §2's
  check. The JSON purchase's price follows the fee refund (A9) and the refund
  a row cannot carry (A8), so a row those name keeps their message.
- **The cash is read the same way.** An amount the ledger's six decimals
  round to 0 failed the whole file on "gross amount must be greater than 0".
  It is now the 0 it books: a credit is A5's row error, any other row that
  moves cash is skipped as one without an amount. A negative tax the ledger
  rounds to 0, the residue a converter's binary floats leave (-2.2e-16), is
  no refund, so none is split off (A1) or refused (A8), and such a fee is no
  fee refund (A9). The hash keeps reading the figures it read before, the
  fees by magnitude and the taxes without the residue.
- **A remedy corrected beside it.** A9 names the price for a trade in its
  security's currency and the settlement amount across currencies. A JSON row
  without a `currency` books in EUR, and is now compared as EUR; before, it
  counted as across currencies, whatever its security's.
- **No hash changes.** The ledger, and the database behind it, refuse a
  booking without a quantity above 0 and a trade below a price of 0, so no
  such row was ever stored. A delivery priced below 0 could be stored before
  the ledger bounded its price (#779); dropped again, its row is named here
  instead of being counted as already imported, and nothing books twice.

## Note (2026-12-22): A12 reads every key the pre-import check asks

A note, not an amendment (the test review, C-10). A12 judges a row "as the
apply's dry run judges it", and lists it when the economic layer matches it
under A4's old reading. That layer asks more than A4's key:
[ADR-0051](0051-contribution-analysis.html)'s amendment of 2026-10-09 (point
4) has it ask for an interest row that names a security with no security too,
under each cash reading, because the importer stored a coupon without its bond
before. The correction looked up A4's key alone. A coupon stored at its Betrag
and without its bond, 400.00 where its Gesamtpreis is 300.00, whose time a
re-export moved by a minute, counted as already booked, and nothing said that
its cash is 100.00 too high.

- **The lookup.** The correction now looks up every key the pre-import check
  asks for the row (`Applier.economic_keys/2`, which records those very
  keys): the row with the security it names and, for such a coupon, with none.
  The keys without the bond are left out when one with it finds a booking, so
  a coupon stored with its bond keeps its line and its confirm, whatever
  interest without a security the account was credited that day. As signed, a
  row that a booked reading's key matches is booked as the file reads it, and
  nothing is listed.
- **The twin rule holds as signed**, with every key a row is looked up by: a
  row without a hash hit claims every booking one of them matches. Two bonds'
  equal coupons stored without their bonds are listed without a confirm, and
  so are two rows whose coupons an earlier import collapsed into one booking.
- **The confirm** writes the coupon's cash and never its bond, as ADR-0051's
  amendment states.

## Amendment (2026-12-24): a settlement figure changed by hand is an edit since the import

**Status:** adopted. Owner, 2026-12-24: the recommended option (decision D-8
of the test review, for its finding C-120). Risk tier (how a stored booking
is corrected, ADR-0036). It extends A11 and changes nothing else in it.

**The rule.** A repeated import does not offer to replace settlement figures
that were corrected by hand. A11's list of what counts as an edit since the
import (the cash, the price, the quantity, the fees, the taxes) gains what
the row stores of its settlement under
[ADR-0015](0015-cross-currency-settlement-fx-rate.html):

- the settlement amount (`settlement_amount`), the security amount
  (`security_amount`) and the exchange rate (`settlement_fx_rate`);
- the settlement's currency. The row has no field of its own for it: an
  imported trade's cash and settlement are in the currency it is booked in,
  so a change of `currency_code` counts.

One of them changed is enough, on the page, over the API or over MCP. The
booking is then listed as A11 lists every other: "edited since its import",
its stored figures beside the file's, and no confirm. The confirm judges each
booking again under its locks, so it also leaves one that was edited after
the list was shown.

**What stays no edit.** The settlement figures that a system job writes, as
the settlement backfill does (`Ledger.SettlementBackfill`), and a merge,
which writes none of them. An imported sale whose only update is the
backfill's keeps its confirm (K21).

**The example** (synthetic). A file's sale of 10 shares of a USD security on
a EUR account has a cash of 120.00 EUR, with a fee of 5.00 and a tax refund of
25.00 inside it. It was imported under the old reading: cash 120.00 EUR,
settlement 125.00 EUR = 156.25 USD at the hub's rate of 0.8. The broker's
statement says 150.00 USD, and the operator enters it: 125.00 EUR = 150.00
USD, rate 0.833333. The same file is dropped again; read as today, its row
books a cash of 95.00 EUR.

- Before, the line carried a confirm, which wrote 95.00 EUR and, for the
  settlement, 100.00 EUR = 125.00 USD at 0.8. The broker's rate was gone.
- Now the line names the sale as edited since its import and shows both
  states, 125.00 EUR = 150.00 USD and 100.00 EUR = 125.00 USD. Nothing is
  written.

**Why.** A correction never rewrites a figure the operator made; that is
A11's purpose, and its list left these figures out. The rate of a broker's
statement is the trade's rate (ADR-0015), and a hub rate is only its
substitute where no statement is at hand. A confirm that replaces the one
with the other makes the booking worse, and only the journal keeps what was
there.

**What it costs.** The cash of such a booking stays as stored too, 120.00 EUR
where the row books 95.00 today, until the operator or the agent sets it with
its settlement. The line says so by showing both.

**Not taken:** writing the row's cash and converting it at the operator's
rate, 100.00 EUR = 120.00 USD. It would store a security amount that neither
the operator nor the file stated.

**What does not change.** No stored booking, no content hash, and no line of a
booking whose settlement nobody changed. The correction keeps no `/api/v1`
route and no MCP tool.

## Second amendment (2026-12-24): a trade booked in its cash account's currency states its settlement with its cash

**Status:** adopted. Owner, 2026-12-24: the recommended option, (b), for
#1669. Risk tier (how a stored booking is corrected, ADR-0036). It changes
points 1 and 3 of the amendment of 2026-11-02 and leaves the rest of it.

**The rule.** It covers a buy or a sell booked in its cash account's currency
while its security has another one: the form a Portfolio Performance import
stores ([ADR-0033](0033-per-position-pnl-fx-decomposition.html)). Its price,
its fees, its taxes and its cash are in one currency, so its cash is quantity
× price with the fees and taxes, as on a trade in one currency.

- An update that changes the quantity, the price, the fees or the taxes, or
  turns a buy into a sell or back, states `gross_amount`, `settlement_amount`
  and `security_amount` too, each of them the row stores. One left out, or
  sent as null, is refused on its own field, and nothing is written. An
  update that changes the cash alone states the other two: they follow it. A
  row that stores no cash states the two it stores.
- The same holds where the update books the trade in its security's currency
  in the same write. The amounts keep their currencies, so left as they are
  they still tell of the old size.
- The stated cash agrees with the new figures as point 1 reads agreement,
  its tolerance included. ADR-0015's settlement guard holds the settlement
  amount against that cash, and the rate is what the two amounts give, also
  where the update changes one of them alone and states no rate.
- An update that brings a row into this form, by its booking currency or its
  kind, is held to the same relation in the same write, and states both
  settlement amounts the row stores. A trade that changes only its currency
  and its price keeps them: 10 at 200.00 USD booked as 10 at 181.818 EUR are
  the 1,818.18 EUR and the 2,000.00 USD they were, and the cash says so.
- An update that gives a trade a security in a third currency, neither the
  old security's nor the account's, states the security amount anew. The
  stored one is money of the old security's currency. This holds for a trade
  priced in its security's currency too.
- An update that empties the settlement amount or the security amount alone
  is refused on it: without them the position loses its cost.
- The drawer shows the amounts the row stores, and the cash field also where
  the row stores none. A changed figure fills them in with what the new
  figures give at the row's own rate, its settlement amount over its security
  amount; a changed cash fills in the other two. The operator may overwrite
  each. With a security in a third currency the drawer leaves the security
  amount empty and names no rate: the row's own rate is the old currency's.
- The cash-mismatch read (point 4) lists the stored rows of this form whose
  cash misses their figures. Nothing stored is rewritten.

**The example** (synthetic). An imported buy of a USD security through a EUR
account: 10 at 181.818 EUR, cash and settlement amount 1,818.18 EUR, security
amount 2,000.00 USD. Its quantity is corrected to 5.

- Before, quantity 5 alone was stored. The cash and the settlement amount
  stayed at 1,818.18 EUR and the security amount at 2,000.00 USD, where the
  figures give 909.09 EUR and 1,000.00 USD, and no check listed the row.
- Now it is refused on each of the three amounts. With 909.09, 909.09 and
  1,000.00 stated it is stored, and the drawer has filled in these figures.

**Why.** Point 3 left every cross-currency row with a settlement amount to
the settlement guard. The guard holds the cash against the settlement amount
and reads neither the quantity nor the price, so the two agreed with each
other at the old size of the trade. The cash balance, the cost and the
position's return then read a trade that never took place.

**Not taken:** (a), working the three amounts out from the new figures without
asking. It would replace the broker's figures by the app's, which is why the
amendment of 2026-11-02 refused it for the cash.

**What does not change.** An update of a trade that is and stays priced in
its security's currency (the third amendment takes that up). The import's
correction, which states every amount it keeps; the
price it writes is one the file rounded, so point 1 allows its rounding there
too. The settlement backfill, which changes no figure and no cash. An update
of a note, a date or an account.

**A limit.** The read compares the cash. A row whose cash and settlement
amount were stated over the API while its security amount was left behind, as
an update before this rule could store it, is not on it.

## Third amendment (2026-12-24): the amounts of every settled booking follow its figures

**Status:** adopted on 2026-12-24 under the owner's standing word of that day
to take the recommended option, for #1698, #1699 and #1700. Risk tier (how a
stored booking is corrected, ADR-0036). It carries the second amendment over
to the bookings that one left out.

**1. A trade priced in its security's currency** (#1698), the form the booking
drawer stores: 10 at 200.00 USD, cash and settlement amount 1,818.18 EUR,
security amount 2,000.00 USD.

- An update that changes the quantity, the price, the booking currency or the
  security amount states the cash, the settlement amount and the security
  amount, each of them the row stores, or is refused on each one left out. As
  they stand is a fine answer: 1,000.00 USD put right alone would leave the
  1,818.18 EUR of 2,000.00 USD beside them unseen. A settlement amount or a
  security amount emptied alone is refused, as on a trade booked in its
  account's currency.
- The security amount agrees with quantity × price, within the roundings of a
  statement (point 4). This holds for a new booking too, and for a price the
  update sets: a broker's statement rounds its price and prints the total
  beside it.
- The drawer shows the security amount beside the settlement amount and fills
  in both at the booking's own rate. The operator may overwrite each. A
  settlement amount typed stands when a figure changes next; a security amount
  typed stands until the quantity or the price changes, since it is their
  product. Where the stored security amount misses the stored quantity ×
  price, one typed moves the settlement amount at the booking's rate. Beside
  each amount the form holds in place of a stored one stands the stored one, or
  the stored cash where the row stores no settlement amount,
  so a figure of the statement never gives way unseen. A note saved there
  sends no amount, a rate typed beside the stored amounts is saved. A trade
  that stores no rate, or 0, opens with the one its amounts give, and any save
  stores it: a booking in another currency than its account's states its rate
  (ADR-0015). The form has no field for the cash. Where the stored one misses
  the settlement it names both from its opening, the cash it would book and the
  stored one, and saves the first with another depot, another security or a
  figure stated: a refusal would stand on no field. A note or a date leaves the
  stored one.
- The cash-mismatch read lists the stored trades whose security amount misses
  their figures, with what the figures give.

**2. A delivery, and every booking whose security changes** (#1699).

- An inbound or outbound delivery that stores a settlement states each amount
  it stores when its quantity, its price or its currency changes. The amounts
  are not compared: a delivery moves no cash, and its value is what the
  statement says.
- A booking of any kind that stores a security amount states it anew when its
  security changes to one in another currency. Stated as null, it goes.
- An interest may name no security. When its security is taken off, its
  security amount goes with it: no currency is left to read it in, and a later
  security would have given it one.

**3. A cash is compared in its own currency** (#1700). A trade priced in its
security's currency may store its cash and its rate and lack one of the two
settlement amounts, or both. Its cash is then compared with quantity × price
at that rate, plus the fees and taxes on a buy, less them on a sale: 10 at
200.00 USD at 0.90909 are 1,818.18 EUR. This holds on every write, a new
booking's too. With one amount alone the settlement guard compares the cash
with a figure of the same hand: 5,000.00 EUR beside 5,000.00 EUR agree and say
nothing of 2,000.00 USD. With both amounts each side has its own comparison.
A rate stated beside both is the one the two show, within the rounding of a
printed rate (point 4) and the cent of each, or it is refused naming that one:
1.1 for 1,818.18 EUR = 2,000.00 USD is the dollars per euro. A row that
lacks an amount and stores no rate gives no figure to compare; no write leaves
one so, since a booking in another currency than its account's states its rate
(ADR-0015).

**4. The roundings of a statement.** The check is there to catch the amounts
of other figures and typing errors, never to audit a statement's rounding: a
right statement that is refused is worse than a cent that slips through. A
statement prints rounded units, a rounded price and a total worked out from
neither. The difference allowed between an amount and quantity × price is the
sum of:

- 0.01, the cent of ADR-0016;
- |quantity| × half a unit of the price's last digit, read at two to six
  places (point 1 of the amendment of 2026-11-02), from the whole unit in a
  currency without decimals by ISO 4217, such as the yen;
- |price| × one unit of the quantity's last digit, read at three to six
  places, since a fund house rounds its units down, but at most fifty of the
  currency's smallest units (0.50 EUR, 50 JPY), less than any fee a person
  forgets, and nothing for a whole quantity;
- half a unit in a currency without decimals.

A cash held at a rate (point 3) has all of this at the rate, the cent of its
own currency, and the rate's rounding: |quantity × price| × 0.00005 of the
rate or of its inverse, whichever is more, but at most a thousandth of the
amount at the rate. A statement prints four places of either, and 1.0547
dollars per euro is stored as 0.948137. Four places state any rate between 0.05
and 20 that closely: dollar, franc, pound, zloty, krona. A yen at 0.0061 EUR is
rounded by up to 0.8 per cent, which would excuse a forgotten fee. The refusal
names the rate it used and the way past a rounded one: state both settlement
amounts, which the drawer does itself with a fee or a side. Beside both, the
rate has its whole rounding, since the amounts hold the money.

One rule serves every such comparison, the cash of a trade in one currency
(the amendment of 2026-11-02) included: a statement prints rounded units in
every currency. A price that an edit sets still counts as exact for the cash;
a quantity does not, since a fraction of a share is a rounded figure whoever
types it. How an amount is shown stays as it is (ADR-0016).

- *A fund's units.* 0.533 at 187.54 USD for 100.00 USD. Quantity × price is
  99.96. Allowed are 0.01 + 0.533 × 0.005 + 187.54 × 0.001 = 0.20, so
  100.00 stands and 100.17 is refused. 0.465 at 240.48 USD for 112.04 USD,
  units rounded down, is 111.82 with 0.25 allowed. In one currency, 12.16 at
  411.17 EUR for 5,000.00 EUR is 4,999.83 with 0.48 allowed.
- *The ceiling.* 0.01 at 60,000.00 EUR with a fee of 9.90 is 609.90, and the
  600.00 without the fee is refused: 0.51 allowed, not 60.01. Its limit: a fund
  above 500 a unit whose units are cut off, not rounded, can miss by more. 500.00
  EUR at 1,237.89 for 0.403 units is refused, with the 498.87 expected.
- *A yen total.* 7 at 2,345.5 JPY is 16,418.50. A statement prints 16,418 or
  16,419. Allowed are 0.01 + 7 × 0.05 + 0.5 = 0.86, so both stand and 16,420
  is refused.
- *A yen price.* 100 at 2,359 JPY for 235,886 JPY, an average price printed
  whole: 14 apart, 50.51 allowed.
- *A printed rate.* 40 at 284.39 USD at 1.0547 dollars per euro, with a fee of
  4.95 EUR, for 10,790.99 EUR: 10,790.58 at 0.948137, 0.78 allowed.
- *A yen rate.* 100 at 3,012 JPY at 0.0061 EUR with a fee of 9.90 is 1,847.22
  EUR, and the 1,837.32 without the fee is refused: 2.16 allowed, not 15.38.

**The example** (synthetic). The trade of rule 1, its quantity corrected to 5.

- Before, quantity 5 alone was stored: a holding that cost 1,000.00 USD, an
  account that paid 1,818.18 EUR for it, and no check that listed the row.
- Now it is refused on each of the three amounts. With 909.09 EUR, 909.09 EUR
  and 1,000.00 USD it is stored, and the drawer has filled in these figures.

**Why.** Quantity × price is in the security's currency here, so it says
nothing about the cash. It does say what the security amount is, and nobody
held the two against each other. The other amounts are the same trade's, so
they are as old as it. The reason is the second amendment's; only the
currency the price is in differs. The third rule corrects a comparison that
took a missing settlement amount as the sign of one currency: it called a
right booking wrong, and whoever followed its message booked 1,000.00 EUR
where 909.09 EUR were paid.

**Not taken:** working the amounts out again without asking, for the second
amendment's reason. A rule for the settlement amount against an exchange
rate from outside: the broker's rate is its own.

**What follows.** An agent that corrects such a booking states its amounts
with it. A row that already contradicts itself keeps its note, its date and
its category editable, is on the read, and is corrected by stating its
amounts. Nothing stored is rewritten.

**A limit.** The read cannot tell an odd rate from a wrong one. The drawer
stored a quantity corrected to 5 with a security amount of 1,000.00 USD and
left the settlement amount at 1,818.18 EUR. The three figures of that row
agree with each other at a rate of 1.81818, so it is on no list. A right cash
stored beside a rate in yen printed to four places can miss the figures by more
than a thousandth. It is refused, or listed where it is stored, until it states
both settlement amounts or a finer rate.

## References

- [ADR-0029](0029-stable-identities-and-reimport-survival.html): the identity ladder, the content hash and its 2026-09-25 amendment
- [ADR-0050](0050-lifecycle-merges-under-a-reimport-contract.html): §2, the post-merge re-import contract; §3, hash first
- [ADR-0036](0036-risk-tier-rides-the-batch.html): risk-tier attention
- [ADR-0043](0043-a-gate-closing-adr-names-its-asks.html): the asks table
- Portfolio Performance source (`master`, read 2026-10-04): `name.abuchen.portfolio.ui/.../views/TransactionsViewer.java`, `.../views/AllTransactionsView.java`, `.../util/TableViewerCSVExporter.java`, `.../messages_de.properties`; `name.abuchen.portfolio/.../model/PortfolioTransaction.java`, `.../model/AccountTransaction.java`, `.../json/JTransaction.java`, `.../money/Values.java`
- [ADR-0017](0017-append-only-audit-journal.html): the journal that the amendment of 2026-10-09 reads (A11)
- `Portfolixir.Imports.PortfolioPerformance.CsvParser`, `Portfolixir.Imports.ImportHash`, `Portfolixir.Imports.DedupKey`, `Portfolixir.Ledger.Projection`
- `Portfolixir.Imports.PortfolioPerformance.JsonParser`, `Portfolixir.Imports.Correction`, `Portfolixir.Imports.Applier` (`booked_before?`, `old_reading`, `reimport_counts/3`), `Portfolixir.Journal.Entry`, `Portfolixir.Ledger.SettlementBackfill`, `Portfolixir.Lifecycle.MergeWriter`
- `_bmad-output/implementation-artifacts/sprint-plan-2026-10-04-sprint19.md`, the plan that signs this record
- `_bmad-output/implementation-artifacts/sprint-plan-2026-10-09-sprint21.md`, the plan that signs the amendment of 2026-10-09
