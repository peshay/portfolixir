---
layout: docs
title: "ADR-0053: a Portfolio Performance CSV books its Gesamtpreis — read as PP writes it, hashed as before, corrected by a separate confirm"
description: "A Portfolio Performance CSV row books its Gesamtpreis as cash, and a row that contradicts itself is refused. No stored import hash changes, so nothing is booked twice. Wrong stored cash is corrected only by a separate confirm. An edited trade states its amounts."
---

# ADR-0053: a Portfolio Performance CSV books its Gesamtpreis — read as PP writes it, hashed as before, corrected by a separate confirm

- **Status:** Accepted on 2026-10-04
- **Amended:** 2026-10-07, 2026-10-09, 2026-11-02 and 2026-12-24 (three times),
  with notes between 2026-10-05 and 2026-12-22, each folded into its section.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/0ec6b4ceccd26c421be36aa92b70d6f0b6ee220a/docs/decisions/0053-a-pp-csv-books-its-gesamtpreis.md)
- **Builds on:** ADR-0029, ADR-0050

## Context

In a CSV that Portfolio Performance exports, `Betrag` is a booking's gross
value and `Gesamtpreis` is the cash that moved. The importer booked the
`Betrag` as cash, so every row with a fee or a tax was wrong. Only a CSV
converted from another source was right, because it has the cash in `Betrag`
and an empty `Gesamtpreis`. The JSON import booked a tax refund inside a row
twice.

The constraint is the content hash of a row's figures, by which a repeated
import knows a row again. If it read the corrected cash, every imported row
with a fee or a tax would look new and book a second time.

## Decision

Code and tests cite some of these rules by the labels A1 to A12, which stand in
brackets behind them.

### 1. A row with a Gesamtpreis books it; a row without one books its Betrag

The cash of a row is called its cash cell here. In a CSV it is the
`Gesamtpreis` or, where that is empty, the `Betrag`. In a JSON file it is the
`amount`. *Why:* Portfolio Performance always fills in the `Gesamtpreis`, so an
empty one marks a converted file.

- `Kurs`, `Gebühren` and `Steuern` stay the price, the fees and the taxes of a
  CSV row. For deliveries and security transfers no cash is read, as they move
  none.
- A JSON file states no price. It is derived as the `amount` less fees and
  taxes for a purchase, and plus both for a sale, divided by the shares. The
  taxes count with their sign (A2). *Why:* a sale's result would otherwise
  contain a tax refund, which is income of its own.
- A CSV row is booked in EUR, and a money cell that names a currency is
  refused. A JSON row without a currency counts as EUR.

### 2. Both readings must agree, to the cent, or the row is refused

On a CSV row with both cells, `Gesamtpreis` is `Betrag` plus fees and taxes
where money goes out, and `Betrag` less them where it comes in. Both sides are
rounded to two places and must then be equal. A fee counts without its sign, as
the ledger books it. A tax counts with it, because a negative tax is a refund.
A row that does not agree is an error that names both readings, because the
importer cannot know which cell is wrong.

**Other rows that are refused.** Each is an error in the preview with its
reason, and the rest of the file books. *Why:* one of them would otherwise stop
the file or be booked wrongly. In both formats:

- A row of an unknown type, with a number too large for its column or, in JSON,
  with a currency the catalog does not list.
- A row with a time that cannot be read. *Why:* the hash reads the time, so two
  such rows of one day could pass for one. A blank time counts as none. `HH:MM`
  in a CSV was never read, and reading it now would change stored hashes.
- A row without the account or depot that its kind books on, or without a
  security where its kind needs one. A transfer needs both its sides.
- A purchase, a sale, a delivery or a security transfer without a quantity
  above 0. In a CSV, a trade also needs a `Kurs` of at least 0. A delivery may
  have none, but not one below 0.
- A row that brings money in and whose own booking would be 0 or less (A5).
- A delivery, a security transfer or a cash transfer with a tax refund (A8).
  *Why:* no single cash account could take the refund.

In a JSON file also:

- A row that moves cash and has a negative `amount`. *Why:* the kind already
  says in which direction the money goes.
- A row with any fee below 0, even if its fees add up to more than 0 (A9).
  *Why:* the ledger has no kind for a refunded fee, and in the sum no figure
  would show it.
- A purchase of less than its own fees and taxes, whose price would be below 0.

**The first fault found names the row,** and a cell is checked before a figure
derived from it. A figure is judged as the ledger would store it, rounded to
the decimal places of its column. An incoming amount that rounds to 0 falls
under A5, and any other row whose cash does is skipped and named. A negative
tax or fee that rounds to 0 is no refund.

**A refused row that is already booked** says so instead of its remedy, "book
it by hand", which would book it twice. A row refused under A5, A8 or A9 is
looked up by its hash, and under A8 and A9 also by the figures that its remedy
keeps. Under A5 the remedy books a cash which the file does not state, so such
a match could be another booking of the day.

### 3. The content hash keeps reading Betrag

The hash of a CSV row reads the `Betrag`, not the booked cash. The hash of a
JSON row reads the `amount` and, for a trade with a tax refund, the price as it
was derived before, from the taxes above 0 alone (A3). No decision here changes
a hash. *Why:* a file that was already imported must book nothing when it is
dropped again (ADR-0050 §2).

### 4. The economic key is checked under both readings

The economic key recognizes a booking by its figures when its hash no longer
matches, as when a new export moved the time. The import looks for the figures
it books now and for those of the older reading, which are the ones the hash
reads (A4). If either is found, the row counts as already booked, and the
result names it. *Why:* nothing is booked twice.

### 5. A negative tax split into a companion: the row still sums to its Gesamtpreis

A negative tax is booked beside its row as a tax refund of its own, the
companion (ADR-0029). The cash cell already contains the refund. The row's own
booking is therefore the cash cell less the refund where money comes in, and
plus the refund where money goes out. Together the two move exactly the cash
cell, in every format (A1). Only a row whose own booking moves cash on one
account is split (A8). The prompt that tells an agent how to convert a file
asks for a tax refund as a row of its own (A7).

### 6. Bookings made under the old reading are corrected by a separate confirm

The app keeps no imported file, so the database alone does not show the wrong
cash. The operator drops the file or a fresh export again, and the preview
lists each stored booking whose cash differs from what its row books now (A6).
A JSON trade is also listed when only its price differs (A11).

**What is written.** The import itself never changes a stored booking. The
correction, with a confirm of its own, writes the cash, for a JSON trade the
price, and for a trade across currencies its settlement figures (ADR-0015), at
the stored reference rate that an import would use or, where there is none, the
trade's own. It changes nothing else and never deletes a booking. Each change
is journaled as the operator's import correction.

**How a booking is found.** By its hash, or else by its economic key under the
older reading (A12). This includes every key the import itself looks up, so a
coupon stored without its bond is found too. Its cash is corrected, and the
bond is not added.

**Listed without a confirm,** with the stored figures beside those of the file:

- A booking whose row is refused now, with what to do by hand (A10). It is
  found by its hash alone, and listed only when its cash, counted with the
  refund beside it, differs from the file's. *Why:* the ledger stores no cash
  of 0 or less, and the correction removes no refund.
- A booking edited by hand since its import, or entered by hand (A11). An edit
  is a change of the cash, price, quantity, fees, taxes, settlement amount,
  security amount, rate or booking currency that the journal records for anyone
  but the importer and the correction. A note is no edit, nor is a merge, nor a
  settlement that a system job fills in. *Why:* a correction never overwrites a
  figure the operator made. Such a booking keeps its cash as well, because the
  file's cash converted at the operator's rate is an amount that nobody stated.
- A booking found by its figures, unless it is the only match and no other row
  of the file claims it (A12). A row claims the booking that holds its hash, or
  else every booking that one of its keys finds. *Why:* equal bookings of one
  day cannot be told apart.

A row with a tax refund is listed only while that refund is still stored, and
one stored refund counts for one row only. *Why:* the correction takes the
refund out of the row's own cash, so without it the balance would be too low.
Where nothing tells which refund is gone, none of the rows is listed.

**The confirm** judges every line again under the import's locks and waits for
another writer. It writes only lines that its dialog offered and that still
carry a confirm, all of them or none, so that nothing is written that the
operator was not shown. While the search by figures is still running, there is
no confirm. Neither the correction nor the import has an API route or an MCP
tool, because both are actions of the operator (ADR-0029).

### 7. The fixture becomes a faithful PP export, and the parity stays

The test file `sample.csv` has the shape that Portfolio Performance writes for
the history in `sample.json`, and both must book the same cash and positions. A
test file in a foreign format is checked against that format's source, because
tests on an impossible row had passed on wrong cash.

### 8. The handbook says what the columns mean

It says, in English and in German, which column is the cash, what the
correction writes, and how to book a refused sale.

### 9. A later change of a booking states its amounts

§2 keeps a trade's cash and its figures together at import, and this section
keeps them together afterwards. *Why:* the cash balance reads the stored cash,
while the open lots and the realized result read quantity and price.

**What an update states.** The app never works a stored amount out anew without
asking. An update that leaves one out, empties it or states one that does not
fit is refused on that field. *Why:* the amount is the broker's figure, and
correcting a typo in another field must not overwrite it.

- **A trade booked in its account's currency:** a change of the quantity, the
  price, the fees, the taxes or between buy and sell states the cash. If the
  security has another currency, as after an import, it states the settlement
  amount and the security amount too, and so does a change of the cash alone.
- **A trade priced in its security's currency:** a change of the quantity, the
  price, the booking currency or the security amount states the cash and both
  amounts. A changed fee moves only the cash, which ADR-0015 §3 checks.
- **A delivery** that stores a settlement states its amounts when its quantity,
  price or currency changes. It moves no cash, so they are not compared, and
  one stated as empty goes.
- **Any booking** whose security changes to one in another currency states its
  security amount anew. An interest whose security is taken off loses it.
- **An update that brings a booking into one of these forms** is held to its
  rule in the same write. A trade only converted into its account's currency
  keeps its two amounts.
- **A note, a date or an account** asks for no amount, but an account in
  another currency falls under ADR-0015 §8.

Only amounts that the booking stores are asked for. The booking form fills in
what the new figures give at the booking's own rate, with the stored amount
beside it, and the operator may overwrite each.

**What the amounts are held against.** The cash is quantity × price plus fees
and taxes on a buy, and less them on a sell. On a trade priced in its
security's currency, a new one too, the security amount is quantity × price,
and a rate stated beside both amounts is the one they give. Where one of the
two is missing, the cash is held against quantity × price at the rate.

**The roundings of a statement are allowed.** *Why:* the check is there to
catch the amounts of other figures and typing errors, and a right statement
refused is worse than a cent that slips through. Allowed is the sum of:

- one cent, and half a unit more in a currency without decimals, like the yen;
- the quantity times half a unit of the price's last digit, read at two to six
  places, or from the whole unit in such a currency. A price that an edit sets
  is exact for the cash, except one that the correction of §6 writes;
- for a fraction of a share, the price times one unit of the quantity's last
  digit, read at three to six places, because fund houses round units down.
  This part is at most 0.50, or 50 in a currency without decimals. *Why:* that
  is less than any fee a person forgets.

A cash held at a rate has all of this at the rate, the cent of its own
currency, and the rounding of a rate printed to four places, either way round,
but at most a thousandth of the amount. *Why:* the four places of a yen rate
would excuse a forgotten fee. With such a rate, both amounts are stated, and it
has its whole rounding beside them.

**Stored trades are listed, never rewritten.** A read over the API and MCP
lists every stored buy and sell whose cash or security amount misses its
figures, with a remedy, and the Overview links to them. It allows the rounding
of every stored price, so an import that nobody edited is never listed.

### What was put off, and what reopens it (ADR-0043)

- **Finding wrong bookings without the file:** figures alone can mislead.
- **Refunded fees and interest charges** (A9): ledger kinds for them
  (ADR-0028).
- **A tax refund in the cost of a delivery:** a real export that needs it.
- **A sale whose cash would be 0 or less** (A5): a record of its own.
- **Letting the file win over an edit by hand:** an operator who asks for it.
- **Restating many trades at once:** a list under §9 too long to edit by hand.

## The identities

Tests hold them, and code cites them by number: **K1** the two samples of §7,
**K2, K10, K25** the hashes stored before this record and before its first two
amendments (§3), **K3, K11** a file imported under an older reading and dropped
again, also with a time moved (§3, §4), **K4** a converted CSV without a
negative tax (§1), **K5** readings that contradict each other (§2), **K6, K9,
K13** a row and its refund in a Portfolio Performance CSV, in JSON and in a
converted CSV (§5), **K7, K15, K26** what the correction writes, whatever file
feeds it (§6), **K8** an import whose rows are all stored (§6), **K12** a JSON
sale's realized result (§1), **K14** A5 in both formats, **K16, K17** A8 on a
delivery and on a cash transfer, **K18** A9, **K19, K20** A10 on a sale that A5
refuses and on a transfer that A8 refuses, **K21** A11 on a dividend edited by
hand and on a sale whose settlement a system job filled in, **K22** A11 on a
sale of which only the price differs, **K23, K24** A12 on a row whose time
moved and on two equal sales.

## Consequences

- A history imported before this record keeps its wrong cash until its export
  is dropped again and the correction is confirmed.
- A change to what a parser reads needs a list of the hashes taken before it,
  to prove that they stay the same.
- Under §9, amounts that agree with each other at a wrong rate are on no list,
  nor is a wrong security amount of a trade booked in its account's currency. A
  fund above 500 a unit whose units are cut off can miss by more than 0.50 and
  is refused.

## Amendments

- **2026-10-07:** A1 and A7 (§5), A2 (§1), A3 (§3), A4 (§4), A5 (§2), A6 (§6).
- **2026-10-09:** A8 and A9 (§2), A10 to A12 (§6). **Notes of 2026-10-31**
  (§6): bookings entered by hand, one refund for one row, and what the confirm
  may write.
- **Notes of 2026-11-01, 2026-11-02 and 2026-12-22:** more refused rows, among
  them the unreadable time in a CSV, which the requirement registry calls R1,
  and the refused row that is already booked (§2). A12 reads every key the
  import looks up (§6).
- **2026-11-02,** an edit of a trade's figures states its cash (§9): (1) the
  rule and its rounding, (2) every way to edit, (3) trades across currencies,
  (4) stored trades are listed.
- **2026-12-24:** a settlement figure changed by hand is an edit (A11, §6).
  **Second amendment of 2026-12-24:** a trade in its account's currency (§9).
  **Third amendment of 2026-12-24** (§9): (1) a trade priced in its security's
  currency, (2) a delivery and a changed security, (3) a cash held at a rate,
  (4) the roundings of a statement.
