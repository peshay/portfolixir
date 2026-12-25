---
layout: docs
title: "ADR-0029: stable identities and re-import survival — an identity ladder with ISIN-change aliases"
description: "An import finds each stored security by ISIN, former ISIN, WKN, ticker or name and asks when in doubt, so that categories and targets survive a repeated import. A read-only comparison checks holdings against a list from outside."
---

# ADR-0029: stable identities and re-import survival — an identity ladder with ISIN-change aliases

- **Status:** Accepted on 2026-07-22 (requirements FR-34 and FR-35, epic E18)
- **Date:** 2026-07-19
- **Amended:** 2026-09-24 by ADR-0050, 2026-09-25, and by notes of 2026-10-04,
  2026-10-08, 2026-10-31 and 2026-12-22. Each is folded into the section it
  changes.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/0ec6b4ceccd26c421be36aa92b70d6f0b6ee220a/docs/decisions/0029-stable-identities-and-reimport-survival.md)

## Context

The categories a security is assigned to and its own target weights are stored
under its row in the database. If an import from Portfolio Performance does
not recognize a security, it creates a second row. The new bookings go there,
and the categories and targets stay behind on the old row, unnoticed.

Two cases lead there. Some securities, such as cryptocurrencies, have no ISIN,
and their name can be changed in Portfolio Performance. And a security can get
a new ISIN that its stored row does not know yet. A match can rest only on
what the files carry, and they carry no id of Portfolixir.

## Decision

### 1. The import recognizes securities; no configuration is exported

Categories and targets stay on their security, and the import has to find that
security again (§2). Exporting them and importing them after the bookings was
rejected. *Why:* that would still have to decide which security an entry
belongs to. An empty database gets them back from a database backup, which
keeps every id.

### 2. The identity ladder: how a security is found

An import looks for the stored security by one identifier after the other, the
strongest first. Each is one tier of the ladder:

1. ISIN, first among the current ones, then among the former ones (§3)
2. WKN
3. ticker and currency
4. name and currency

A tier counts only where both the file and the stored security carry the
identifier. A tier that finds nothing passes on to the next, and the first one
that finds exactly one security decides, unless there is doubt (see below). If
none finds any, the import creates the security, and the later rows of the
file find it like a stored one.

**Doubt is the operator's decision.** The row waits for a choice in the
preview when

- a tier finds more than one security. The search then does not go on to a
  weaker one.
- a stronger identifier that both sides carry contradicts the match, for
  example when the WKN fits and the ISIN differs.
- a weaker tier finds another security than the one that matched.

*Why:* a wrong match that nobody sees is worse than a question. Two other ways
were rejected: matching by ISIN alone loses every security without one, and
the result of matching by similar names cannot be foreseen.

**How values are compared.** Spaces around a value never count, nor does the
case of an ISIN, a WKN or a ticker. A name in which most words are single
characters counts as the same with and without its spaces, like "V + S AG" and
"V+SAG". *Why:* the JSON import used to store such names without them. Today
it drops the spaces only if every word is a single character, and keeps any
other name as the file has it. A row without a currency does not use tiers 3
and 4.

**A match changes nothing.** The stored security keeps its data. If the file
has another name for it, the preview only shows that.

**A new security that resembles a stored one with categories or targets,** by
its name or its ticker in whatever currency, is flagged. It is created only
after the operator has confirmed that row.

**What the file leaves out.** Before applying, the preview lists the booked
securities with categories or targets that the file does not name. *Why:* if
name, WKN and ISIN all changed, nothing else points to the old row. If the
file is only a part of the history and the list would be long, the preview
says so and shows none.

**Mapping by hand.** The operator can map a row onto a stored security. If the
file has another ISIN than that security, the same step can record it as the
new one (§3), so that later imports find it. If it is a former ISIN of that
security, the current one stays.

**The approval must still hold.** Applying looks every security up again
inside its transaction. If one no longer resolves as the preview showed it,
nothing at all is written. *Why:* a preview can stay open for hours.

**Two rows for one booking.** If a file lists one booking twice, under the old
and the new ISIN of a security, it books once, and the result says so. Rows
with different times of day, or from different accounts of the file, are
different bookings (ADR-0050 §6).

**Imports without the page.** An import is the operator's action on the
imports page, and no API route or MCP tool runs one. If one is ever built, it
reports every row in doubt and every flagged new security as unresolved, and
only an explicit choice in the request resolves it.

Accounts and depots are found by their current and former names (ADR-0050 §4).

### 3. A changed ISIN is recorded on the security

Recording an ISIN change writes the new ISIN onto the security and keeps the
old one as a former ISIN (an alias), both in one journaled transaction. It can
be done on the screen, over the API and over the MCP companion alike.
Bookings, quotes, categories and targets stay with the security. When a row
matched through a former ISIN, the preview says so, and the result counts such
rows. A changed name is a plain edit of the security.

*Why no booking of its own kind, like a split:* it moves no quantity and no
cash, so every calculation would have to learn a booking that does nothing.

- **An ISIN belongs to one security, as its current or as a former one.**
  Every way to write a security's ISIN, the import included, refuses one that
  is recorded as a former ISIN, and names the security that has it. An ISIN
  that is current on any security, the same one included, is refused as the
  new ISIN of a change and as a corrected former ISIN. The check runs inside
  the writing transaction, and two writes of one ISIN wait for each other.
  *Why:* no database index covers current and former ISINs together.
- **Several changes, and a way back.** A security can have several former
  ISINs. The one exception to the rule above is an ISIN change back to one of
  its own: it is allowed and takes that one off the list.
- **Mistakes can be corrected.** A wrong former ISIN can be deleted or given
  to another security, again on the screen, over the API and over the
  companion. That is journaled and does not rewrite earlier imports. A deleted
  security takes its former ISINs with it, journaled too.
- **The wrong order.** If a file with the new ISIN arrives before the change
  is recorded, §2 shows it: the row waits for the operator, or the stored
  security is listed as left out. If a duplicate exists all the same, the
  repair is the security merge (ADR-0050 §9). It shipped in Sprint 16 over the
  API and MCP (`POST /api/v1/securities/:id/merge`,
  `portfolixir.securities.merge`) and, for the operator, as **Merge into…** in
  the securities row menu. In the merge, the operator gives the original the
  new ISIN, keeps the old one as a former ISIN and removes the double
  bookings, which no later import brings back.

### 4. What a repeated import must leave alone

An import never changes or deletes

- the operator's own classifications, their categories and the securities
  assigned to them;
- any version of a target plan, draft, active or archived, with its name,
  status and weights. *Why every version:* the history is what versions are
  for;
- the cash target of any plan;
- the target weight of a single position.

The rows and their ids stay the same. Importing the same export again writes
nothing at all. A later export with a new name or a new ISIN adds only its new
bookings, once the change is recorded or the row is mapped. What the import
cannot match, and what a full export leaves out, is shown (§2) and never
deleted or reassigned by itself.

### 5. When a row counts as already booked

Two checks keep a repeated import from booking twice. Neither may be weakened,
and a change to them or to the matching in §2 is risk-tier work (ADR-0036).

- **The content hash** covers the row as the file has it, and the portfolio.
  It is looked up before any security or account is resolved, also among the
  hashes that a merge retired (ADR-0050 §3). A row found this way creates
  nothing and is reported as skipped.
- **The economic key** covers what the row would book: the kind, the date, the
  stored security, the accounts and the figures as the ledger stores them. It
  is compared with the bookings from before the import, and recognizes a row
  whose numbers a later export writes in another format.

After a recorded ISIN change, neither an export with the new ISIN nor an older
one with the former ISIN may book anything twice.

**Rows that differ never share a hash, and a stored hash stays valid.** If the
way a hash is formed changes, rows are looked up under the older form, the
legacy hash, as well. Two different rows can have the same legacy hash. A row
found by it still counts as already booked, and the result names it. *Why:*
nothing may book twice.

The same holds where the import now reads a file differently:

- **Amount and price.** The hash of a CSV row reads the file's gross value
  (Betrag), although the row books the total (Gesamtpreis, ADR-0053). The hash
  of a JSON purchase or sale with a negative tax reads the price as it was
  derived before ADR-0053 changed it. The economic key is checked under both
  readings.
- **Interest.** An interest row keeps the security it names (ADR-0051).
  Earlier ones were stored without it, so the key is also checked without a
  security. Equal coupons of two bonds in one file both book.
- **Names.** Without an ISIN, the hash reads the name that the import keeps.
  If that name has two forms (§2), the row is looked up under both, as the
  file writes it and without its spaces. One history imported as CSV and as
  JSON therefore books once.

**A tax refund inside a row** books as a refund of its own, the companion of
its row, and its hash includes the hash of that row. Equal refunds of two rows
therefore both book. A companion is judged by itself:

- One that is already stored is skipped, even if its row was deleted by hand
  and books again. One that was added to an imported row books on the next
  import.
- If its row cannot be imported or waits for a decision, it does not book
  either, and the result names it.
- Two gaps are accepted. A refund that was once skipped because another row
  had an equal one stays unbooked, as does one that equals a refund stored as
  a row of its own. And a refund whose amount was corrected in the file books
  beside the old one.

**Repeats inside one file.** A row that repeats an earlier one exactly books
once, with its refund, even if both stand for a real booking. *Why:* nothing
in the file tells them apart. The result names the row left out, so that the
operator can book it by hand.

**The preview's own keys.** In a preview, each security of the file has a key
that ties the operator's choice to its rows. If one key stands for two
securities, the whole file is refused. *Why:* one choice would otherwise
decide about both.

### 6. Comparing the holdings with a list from outside

Over the API or the companion, a caller can send a list of positions, such as
a broker's statement, and gets the differences to the holdings in the ledger.
*Why a function and not a written procedure:* an agent should not do exact
arithmetic in its head, and the way to resolve a difference has to stand
beside it.

- **It only reads.** The list arrives in the request and is never stored or
  logged, and nothing is booked. Nothing is fetched from outside, and no
  credential is stored.
- **The same ladder** as in §2 finds the securities, so that there is only one
  way to recognize them. A valid ISIN matches only as an ISIN, current or
  former. Any other identifier is tried as WKN, ticker and name together, and
  is ambiguous if it finds more than one security. A ticker or a name without
  a currency does not match. A row that gives the id of the security skips the
  ladder.
- **No row disappears.** The answer lists unmatched rows, ambiguous rows with
  their candidates, and holdings that the list lacks. Rows for one security
  are added up, and the answer says so. A match by ticker or name asks the
  reader to confirm the security before booking.
- **Quantities** are plain decimal strings with a dot. Any other format
  refuses the request and names the row. *Why:* the server does not guess how
  a number was written. An empty list is refused too.
- **Scope.** The comparison covers the whole instance, one portfolio or only
  the positions of one view, and the answer says which.
- **Resolving a difference.** The answer says to book the missing transaction
  of the correct kind. A balance snapshot or a delivery without a price comes
  last, because it distorts the cost basis.

## Consequences

- A security with neither ISIN nor WKN that gets a new name and a new ticker
  is shown as new. If its stored row has categories or targets, a full export
  shows that row as left out. The operator has to map it. That is accepted,
  because the alternative is a silent guess.

## Amendment of 2026-09-25: injective identity keys, and a refund books with its row

- **F36:** Rows that differ never share a hash, and no key stands for two
  securities (§5).
- **F37:** The hash of a tax refund includes that of its row, and the refund is
  judged by itself (§5).

## Notes of 2026-10-04, 2026-10-08, 2026-10-31 and 2026-12-22

- **2026-10-04:** The hash of a CSV row reads the file's Betrag (§5).
- **2026-10-08:** The hash of a JSON trade can read another price than the
  booked one (§5, and A3 in ADR-0053).
- **2026-10-31:** The key of an interest row is read without a security too
  (§5).
- **2026-12-22:** When the JSON import drops the spaces of a name, and how a
  name stored without them is still found (§2, §5).
