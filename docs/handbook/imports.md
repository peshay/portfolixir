---
layout: docs
title: Imports
description: "Look-up page of the Portfolixir handbook: Imports."
lang: en
lang_en: /handbook/imports.html
lang_de: /de/handbook/imports.html
kind: lookup
order: 19
---

## What you see here

Imports, the Import tab of Transactions, brings your bookings over from Portfolio Performance. You drop an export, CSV or JSON v1, on "Drop a Portfolio Performance export here" or pick it with "Choose file", and nothing is saved yet: the page first shows a preview. It counts the entries, securities, cash accounts and depots, and the table "What the confirm books" gives the count and the amounts per kind and currency, so a misread figure is seen before it lands. Below, each cash account, depot and security from the export is mapped to one you already have or created new; what the import cannot decide alone waits for your choice. Confirm import books the file, Discard leaves it. Dropping the same export again books nothing twice.

{% include screenshot.html name="guide-import-preview" alt="The preview of a Portfolio Performance export, with its counts and the table of what the confirm books." caption="The table shows the amounts the confirm will book, per kind and currency, before anything is saved." %}

## What you can do

- [Import a Portfolio Performance export](/guides/first-import.html)
- [Map the export's accounts, depots and securities to yours](#security-matching-and-the-mapping-step)
- [Find out why a file or a row was refused](#files-and-rows-the-preview-refuses)
- [Import the same export again without booking twice](#what-a-re-import-preserves)
- [Correct bookings imported with a different amount](#bookings-already-imported-with-a-different-amount)
- [Check what a Portfolio Performance CSV must look like](#what-a-portfolio-performance-csv-requires)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Imports

The Imports page accepts Portfolio Performance transaction exports in CSV or
JSON v1 format. Files are parsed into a preview before any records are saved.
The preview shows translated transaction-kind labels, the records that would be
created, and account/depot mappings for missing targets.

Instead of asking for a target portfolio, the preview offers an optional
**bucket tag** for the accounts the import will create: *Optional: a bucket
tag for the accounts this import creates.* The field starts empty, and left
empty the new accounts stay untagged and no bucket is created. Type a name,
such as `PP Import`, to find the imported accounts later, or the name of an
existing bucket to reuse it. Accounts mapped to existing records keep their
current tags, and an import that creates no new accounts creates no bucket; a
file with nothing new does not show the field at all. The internal portfolio
binding happens automatically and never needs a choice (see the Portfolios
section). On an instance that holds no portfolio record yet, the preview says
so under the source format: *No portfolio record yet: the import creates
“Default” (EUR) and books into it.* The record then shows under **Portfolio
records (compatibility)** on Accounts & depots, and the result after the
import names it once more: *The import created the portfolio record “Default”
(EUR) and booked into it.*

**What the confirm books** (since Sprint 35, issue #1491): under the counts
of entries, securities, cash accounts and depots, the preview states what
**Confirm import** will book, so a misread figure is seen before it lands:
a deposit the file states as 1,500,000.00 where 1,500.00 was meant stands
in its row's sum and largest amount. The table has one row per kind and
currency, with the columns *Kind*, *Count*, *Sum* and *Largest amount*.
Each amount is signed
as the booking moves its account — a deposit or a sale brings cash in, a
buy or a removal takes it out — and a transfer is shown as its sending
leg. A kind that moves no cash, such as a delivery or a security transfer,
has its count and "—" for its amounts. Amounts are never added across
currencies: a kind booked in two currencies has two rows, the second with
its kind cell empty on screen (a screen reader still names the kind). The
line under the table says what is counted: *Only the new bookings, under
the current mapping. Already imported, held-back and internal transfers are
not in it. Amounts as they move the account.* The figures come from the
same dry run that counts the mapping rows, so they follow the mapping: a
changed choice counts them again, the table and every account line dim
while that runs, and after half a second the table reads *counted before
the choice · recomputing*. Before the first count has answered only
*counting the amounts · recomputing* stands; a dry run that stopped (an
account still to decide, or another change in progress) shows no amount
and says so; a file with nothing new reads *Nothing: the confirm books no
new booking.* As everywhere, the privacy mode hides every amount; the kinds
and the counts stay. On a phone the table scrolls inside its own
frame, its kind column staying at the left edge.

The parsed preview and account mapping are preserved in memory across language
switches. Switching the UI language while reviewing an import returns to the
confirmation step with the mapping intact — no re-upload required.

Parser warnings appear in one **Attention** note under the table *What the
confirm books*,
with a scrollable list of the rows and a copy button. The copied text uses
stable `Row N: message` lines so the diagnostics can be kept with the source
export. In a CSV file, *Row N* is the row a spreadsheet shows, the header
being row 1, so the first booking is row 2; every list of the preview and of
the result names a CSV row the same way. A JSON export has no rows a
spreadsheet shows: it numbers its bookings by their place in its
`transactions` list, so a JSON preview and its result say *Entry N* instead
(*Entry N: message*, *— entry not imported*). Applying the import is atomic and uses content hashes to skip
duplicates on re-run. One record is the exception: on a fresh instance the
first import creates the internal Default portfolio and commits it before it
books the file, so that every other write resolving the default meanwhile
finds the same one; that record stays even when the import fails.
**Discard** leaves the preview without importing. **Discard** is disabled
while a confirmed import runs (since Sprint 35, issue #1495): it can neither
stop the import nor hide it, so the page waits and then shows the import's
result.

#### What a Portfolio Performance CSV requires

The CSV path reads Portfolio Performance's German export. It has two
requirements, and two assumptions that stand for what the CSV cannot say:

- **German column names and type labels only.** The header names the columns
  in German (`Datum`, `Typ`, `Wertpapier`, `Stück`, `Kurs`, `Betrag`,
  `Gebühren`, `Steuern`, `Konto`), each row carries a German type label
  (`Kauf`, `Verkauf`, `Dividende` and so on), and numbers are written the
  German way (`1.234,56`). An export from Portfolio Performance running in
  English names its columns in English and is refused as a whole, with the
  columns it lacks named (*CSV missing columns: Datum, Typ, …*): switch
  Portfolio Performance to German and export again.
- **Numbers in German notation only** (issue #1491). A number cell (`Stück`,
  `Kurs`, `Betrag`, `Gebühren`, `Steuern`, `Gesamtpreis`) is read when it is
  digits with a dot between each group of three (`1.234.567`) or no dot at
  all (`1234567`), then optionally a comma and the decimals (`1.234,56`,
  `0,40`), with an optional leading minus; a number grouped by dots never
  starts with a zero group, as German never writes one. Any other cell is
  refused, never guessed: `1,234.56`, `1.5`, `12.34` and `0.125` each make
  their row a row error,
  *number 1,234.56 cannot be read or is out of range*, naming the cell as the
  file wrote it, and the rest of the file previews. Until Sprint 33 the import
  deleted every dot and read every comma as the decimal sign, so those three
  were booked as 1.23456, 15 and 1234 (and `0.125` as 125); a file that
  imported before may
  therefore now show row errors, which is the point: write the file in German
  notation and drop it again. A cell that is valid in both notations, such as
  `1.500`, is read the German way, as one thousand five hundred.
- **Every row in EUR.** The CSV has no currency column: every amount is read
  as euros, and the cash accounts and securities the import creates from it
  are EUR.
- **Securities by name only.** The CSV carries no ISIN, WKN or ticker, so the
  import matches a security by its name alone, the last tier of the matching
  ladder (see "Security matching and the mapping step" below). A security
  renamed in Portfolio Performance is not found and is offered as a new one,
  which you can remap in the preview; two securities of one name are a
  decision the preview asks you to make.

**Betrag is the gross value, Gesamtpreis the cash.** Portfolio Performance
writes a row's `Betrag` before its fees and taxes, and its `Gesamtpreis` as
the cash that moved. For the kinds that take money out of the account
(*Kauf*, *Entnahme*, *Gebühren*, *Steuern*, *Umbuchung (Ausgang)*) the
Gesamtpreis is the Betrag plus `Gebühren` and `Steuern`; for the kinds that
bring money in (*Verkauf*, *Dividende*, *Zinsen*, *Einlage*,
*Steuerrückerstattung*, *Umbuchung (Eingang)*) it is the Betrag minus both. A
negative Steuern counts with its sign. The import books the Gesamtpreis and
checks it against Betrag, Gebühren and Steuern to the cent. A row where they
disagree is left out with a parser warning that quotes the cells as the file
wrote them and the Gesamtpreis they give, in the file's notation — for a
*Kauf*: *Gesamtpreis 1.510,00 does not match Betrag 1.502,50 and Gebühren
2,50 (expected 1.505,00) — row not imported*; the import does not guess which
cell is wrong. A
row with an empty Gesamtpreis, and every row of a file without that column,
is read as a converter-written file and books its Betrag as the cash: that is
the shape the `import_converter` prompt teaches. A tax refund a negative
`Steuern` splits off is booked beside its row, and the two together move the
Gesamtpreis, or a converter row's Betrag (see "A negative tax inside a row"
below).

An export imported before Portfolixir read the Gesamtpreis keeps its content
hashes, so dropping it again books nothing. Its rows keep Portfolio
Performance's gross value as their cash: each row with fees or taxes is off
by exactly those, and its cash account with it. Dropping the same file again
lists those rows in the preview, and confirming that list corrects them (see
[Bookings already imported, with a different amount](#bookings-already-imported-with-a-different-amount)
below).

For other currencies and for matching by ISIN, export **JSON v1** instead: it
carries a currency per row and each security's ISIN, WKN and ticker.

#### A negative tax inside a row

Portfolio Performance can record a refund of tax inside a booking, as a
negative tax: a sale whose loss refunds tax, or a dividend whose withheld tax
was corrected. The import books it as a **tax refund beside its booking**, in
every format. The row's cash already holds the refund (a JSON row's `amount`,
a CSV row's `Gesamtpreis`, a converter-written row's `Betrag`), so the
booking itself is credited that cash less the refund, or on a purchase
debited it plus the refund. The two together move exactly the row's cash,
and every account ends at the balance Portfolio Performance shows. A JSON
trade is priced from its gross value, as Portfolio Performance prices it, so
a sale's realised result leaves the refund out: the refund is income of its
own.

A credit that would book nothing or less once the refund is taken out (a
worthless position sold at a nominal price, its loss refunding tax) is left
out with a parser warning, described below, whose remedy reads: book the
sale by hand, and the refund as a tax refund of its own. A sale's own cash
must be above zero, so "by hand" means three bookings: the sale at its
`Betrag`, without fees or taxes; its `Gebühren` as a fee booking; and the
refund as a tax refund. Together they move the row's `Gesamtpreis`. For a
row with Betrag 7,50, Gebühren 9,90, Steuern -12,40 and Gesamtpreis 10,00,
that is the sale credited 7,50, the fee debited 9,90 and the refund credited
12,40: 7,50 - 9,90 + 12,40 = 10,00.

No screen books a fee or a tax refund yet (issue #1206). Book them as rows of
a CSV in the export's German shape, one row each, or over the API
(`POST /api/v1/transactions` with the types `sell`, `fee` and `tax_refund`)
or the MCP companion (`portfolixir.transactions.create`):

```text
Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
2024-06-14 15:30:00;Verkauf;Arbolia Inc.;750;0,01;7,50;;;7,50;Test-Depot;Test-Cash;;
2024-06-14 15:30:00;Gebühren;;;;9,90;;;9,90;Test-Cash;;;
2024-06-14 15:30:00;Steuerrückerstattung;;;;12,40;;;12,40;Test-Cash;;;
```

Give the rows the refused row's date, security, shares and accounts, drop the
file like an export, and map its depot and cash account onto the ones the sale
books on. If such a row was imported before Portfolixir refused it, its
warning says instead that it is already imported and points to its line under
"Already imported, with a different amount", where its figures and the remedy
by hand stand (see below): do not enter it again.

**A delivery or a transfer with a tax refund.** A negative tax on an inbound
or outbound delivery, a security transfer or a cash transfer is left out with
a parser warning, in every format, and the rest of the file imports. A
delivery or a security transfer moves no cash, so the refund would have no
account; a cash transfer moves its cash between two accounts, and a refund
split off it would land on one side only, leaving the receiving account too
high by the refund. Portfolio Performance moves no cash for a delivery, and
for a transfer only its amount. The warning names the row and its remedy: book
the delivery or the transfer by hand without the refund (a transfer at the
amount Portfolio Performance shows as moved, a CSV row's `Gesamtpreis` or a
JSON row's `amount`), and, only if money did move, book that as a tax refund
of its own. Before, such a delivery made the whole file fail when the import
was confirmed. A transfer imported that way earlier says instead that it is
already imported and points to its line under "Already imported, with a
different amount": do not book it again.

**A fee refund.** A JSON row with a negative fee unit is left out with a
parser warning until Portfolixir has a kind for a refunded fee (issue #1177).
The warning names the refunded fee and the fees less the refund, which is the
net fee Portfolio Performance shows: book the row by hand with that net fee,
at the cash Portfolio Performance shows. When the refund is larger than the
fees, the net fee would be below zero, which the ledger refuses: the warning
then says what to enter to book the `amount`, the Gesamtpreis, without a fee.
The booking drawer books a buy or sell in its security's currency as quantity
× price, so the warning names the price, the Gesamtpreis divided by the
quantity (1,003.00 for 10 shares: the price 100.30); a buy or sell across
currencies, a row without a `currency` counting as EUR, takes the Gesamtpreis
as its settlement amount; any other booking takes it as its cash.
Before, the import added the refunded fee to the fees: such a purchase booked
its cash right, but too high a fee and too low a price. A row imported that
way earlier says it is already imported, naming its fees as stored, which stay
as they are for now. Only when the same row also carries a negative tax does
an account's stored figure differ: the row is then listed under "Already
imported, with a different amount", its warning points there, and its remedy
sets the booking's cash by hand and keeps its fees. A CSV is not affected:
Portfolio Performance's `Gebühren` nets the fee units, so a row whose units
net below zero fails the `Gesamtpreis` check above, and a converter's negative
`Gebühren` is read as its fee.

**A figure that rounds to 0.** The ledger keeps money to six decimals, and the
import reads each figure as the ledger keeps it. The residue a converter's
binary floats leave in a tax or a fee (`-2.2e-16`) is therefore no refund, and
an amount that rounds to 0 is an amount of 0: a purchase, a removal, a fee, a
tax or a transfer with such an amount is skipped and listed in the result, and
any other row that moves cash is left out as a credit that would book nothing
(see below). Before, such a row previewed clean and the confirm then refused
the whole file.

**A refused row you already booked** (issue #1219). Once you have followed a
warning's remedy and booked the delivery, the transfer or the row with a fee
refund by hand, dropping the same export again finds that booking by its
figures: its date, kind, security, accounts, quantity and the cash
Portfolio Performance shows. The warning then keeps its reason and says, in
place of the remedy, *— already booked: Buy of 2026-03-03, Arbolia Inc., 10
shares, -1,003.00 EUR on Test-Cash, entered by hand. Do not enter the
booking again.* A booking imported from an earlier export that has drifted
since (a time of day, an added ISIN) is found the same way and reads
*imported*. Two bookings with the same figures are both named and neither is
chosen; check which one is the row's. A credit that would book nothing or
less keeps its remedy, because its booking by hand moves a cash the file
does not state.

A history imported before Portfolixir took the refund out of its booking
counted such a refund twice, beside a booking that already held it, and
priced a JSON sale with it. Dropping the same export again books nothing
twice. To correct those bookings, drop the export again, or a fresh export of
the same history from Portfolio Performance, and confirm the correction
section its preview shows (see
[Bookings already imported, with a different amount](#bookings-already-imported-with-a-different-amount)
below).

#### Files and rows the preview refuses

A file the preview cannot hold safely is refused as a whole, before anything
is kept for the next visit. The reason appears with its remedy in the error
band above the drop zone, and the drop zone takes the next file at once:

- **A file that is not UTF-8 encoded**, which is what a spreadsheet often
  leaves behind after re-saving an export: export it again from Portfolio
  Performance and drop the file without opening it in a spreadsheet first.
- **A file that names too many different accounts, depots or securities** for
  one preview, far more than an ordinary export carries: create smaller
  exports in Portfolio Performance, for example one per account or depot, and
  import them one after another.
- **A file that expands into more entries than the import is sized for**,
  counting each row and every tax refund a row splits off: split the export
  in Portfolio Performance, for example by year.

A single row the import could never book is a parser warning instead: it is
listed with its row number, left out of the entries, and the rest of the file
previews and imports. A security entry that names nothing (no name, ISIN, WKN
or ticker) is such a row: *security without a name and without an ISIN — row
not imported*. So is a row with a value no ledger column can hold (an
amount, fee, tax, split-off tax refund or derived price with more digits
before the decimal point than its column keeps, after rounding to the
column's decimals), a number the parser cannot read, a CSV row whose
Gesamtpreis contradicts its Betrag, Gebühren and Steuern (see above), and a
transaction with more fee and tax units than one booking carries: each is
named with the field and its row, and never fails the import after you
confirm. These rows are left out the same way, each named with its row:

- **A row whose ISIN is not a valid ISIN** (its shape or its check digit, a
  letter from another script included), so a lookalike never becomes a second
  security. An entry with only a WKN or only a ticker is a security like any
  other and resolves through the matching ladder below.
- **A transfer that names no account to book on.** In a CSV, a transfer row
  needs both `Konto` and `Gegenkonto`, cash or shares, either side:
  *transfer without a counter account — row not imported*, *transfer
  without an account — row not imported*. In JSON v1, a `CASH_TRANSFER`
  without `otherAccount` or a `SECURITY_TRANSFER` without `otherPortfolio`
  is the first of these. A transfer that names the same account on both
  sides is no such row: it is an internal transfer, skipped and listed as
  described below.
- **A CSV *Kauf* or *Verkauf* with an empty `Gegenkonto`**, the cash account
  the trade settles against: *buy without a counter account — row not
  imported*, or *sell …*.
- **Any other row that leaves out the account or the depot it books on.** A
  CSV row of any kind needs its `Konto`, the depot of a *Kauf*, a *Verkauf*
  or a delivery and the cash account of every other row: *deposit without an
  account — row not imported*, each kind in its own words. In JSON v1, a row
  that moves cash needs its `account` and reads the same; a `PURCHASE`, a
  `SALE` and a delivery need their `portfolio`, the depot: *buy without a
  depot — row not imported*. A `CASH_TRANSFER` without its `account` or a
  `SECURITY_TRANSFER` without its `portfolio` is a *transfer without an
  account*. A name the booking does not need, such as a dividend's
  `portfolio` or a delivery's `account`, may be missing. Before, such a row
  previewed clean and the confirm then refused the whole file.
- **A credit that would book nothing or less**: a sale, dividend, interest
  payment, deposit or tax refund whose cash is 0 or less once the tax refund
  split off it is taken out (see "A negative tax inside a row" above), or on
  its own. The import only books a positive amount, so it would otherwise
  skip the row, and a sale's position would stay held: *sell with
  Gesamtpreis 20,10 and a tax refund of 25,00: -4,90 would remain for the
  sale — row not imported. Book the sale by hand, and the refund as a tax
  refund of its own.*, or without a refund *sell with Gesamtpreis -4,90:
  nothing would remain for the sale — row not imported. Book the sale by
  hand.* Any other credit reads *booking* where a sale reads *sale* (*booking
  with Gesamtpreis 0,00: nothing would remain for the booking — row not
  imported. Enter the booking by hand.*). A converter row names its
  `Betrag`; a JSON row names its `amount` as the Gesamtpreis, its figures in
  the page's notation (*20.10*, or *20,10* in German), while a CSV row's
  read as the file wrote them.
- **A delivery or a transfer with a tax refund** (see "A negative tax inside
  a row" above), in every format: *inbound delivery with a tax refund of
  0,40: an inbound delivery moves no cash, so the refund would have no
  account — row not imported. Book the inbound delivery by hand without it;
  if money did move, book that as a tax refund of its own.* An outbound
  delivery and a security transfer read the same in their own words; a cash
  transfer, either side, reads *transfer with a tax refund of 5,00: a
  transfer moves cash between two accounts, and a refund split off it would
  land on one side only — row not imported. Book the transfer by hand
  without it; if money did move, book that as a tax refund of its own.*
- **A JSON row with a negative fee unit**, a fee refund: *booking with a
  negative fee (-2.00): the import does not book a fee refund yet — row not
  imported. Enter the booking by hand, with its fees less the refund
  (3.00).* A sale reads *sell … Book the sale by hand, …*. It is named before
  the reasons above.
- **A row of a kind that books on a security, without one** (issue #1305):
  a *Dividende*, a *Kauf*, a *Verkauf*, a delivery or an *Umbuchung
  (Wertpapier)* with an empty `Wertpapier`, in JSON v1 a `DIVIDEND`,
  `PURCHASE`, `SALE`, `INBOUND_DELIVERY`, `OUTBOUND_DELIVERY` or
  `SECURITY_TRANSFER` with no `security`: *dividend without a security — row
  not imported*, each kind in its own words. Before, such a row previewed
  clean and the confirm then refused the whole file. An interest payment, a
  fee or a tax books with or without a security.
- **A JSON row that moves cash with a negative `amount`** (issue #1307):
  Portfolio Performance writes the amount without its sign, and the kind
  carries it. *removal with a negative amount (-10.00): give the magnitude;
  the kind carries the sign — row not imported*, each kind in its own words.
  Write `10.00` and drop the file again. It is named before the reasons
  above.
- **A row that moves shares without a positive number of them.** A *Kauf*, a
  *Verkauf*, a delivery and a transfer of a security need a `Stück` above 0,
  in JSON v1 `shares` above 0: *buy without a quantity above 0 — row not
  imported*, each kind in its own words. A dividend may leave its shares out.
- **A trade whose price would be missing or below 0.** In a CSV, a *Kauf* or
  a *Verkauf* needs its `Kurs`: *buy without a Kurs of at least 0 — row not
  imported*; a delivery may leave it out, and one below 0 is *inbound
  delivery with a Kurs below 0 — row not imported*. In JSON v1 a purchase's
  price comes from its `amount`, the cash paid with its fees and taxes
  inside, so an `amount` below them is refused: *purchase with an amount of
  5.00, less than its fees and taxes of 9.90: the amount is the cash paid,
  fees and taxes included — row not imported*. A price of 0, a free allotment
  or a worthless write-off, imports. Before, a row with either fault
  previewed clean and the confirm then refused the whole file.
- **A JSON row whose `time` the parser cannot read** (issue #1306): *unreadable
  time “9:15 AM”: use HH:MM or HH:MM:SS — row not imported*. The time of day
  is part of what tells two bookings apart, so a time read as none would let
  two same-day rows that differ only in it count as one booking. Write it as
  `09:15` or `09:15:00` and drop the file again; a row without a time, or
  with a blank one, imports as before.
- **A CSV row whose time in `Datum` the parser cannot read** (issue #1370):
  *unreadable time “9:15 AM”: use HH:MM:SS — row not imported*, for the
  same reason. Write `Datum` as Portfolio Performance does,
  `2025-03-03 09:15:00`, and drop the file again; a `Datum` without a time,
  or with a blank one, imports as before, and so does every time the import
  read before. A time without seconds, `09:15`, is refused too: the import
  used to read it as no time, so a row imported from it earlier was stored
  without one, and reading it now would book that row a second time.
- **A JSON row whose currency Portfolixir does not support**, named as the
  file wrote it, in capitals: *currency “EURO” is not supported — row not
  imported* for the booking's currency, and *security currency “XEU” is not
  supported — row not imported* on every row that names a security in such a
  currency. Portfolixir supports the currencies the security dialog offers
  under *Currency* (EUR, USD, GBP, CHF, the other ISO codes listed there, and
  GBX for pence). A real code outside that list, such as THB, is refused like
  a misspelt one, because nothing in the instance could value it: check the
  code against that list, and expect such rows to stay out while the rest of
  the file imports. A row without a currency, or with a blank one, still books
  in the default, EUR; a lower-case code such as `usd` is read as `USD`. A CSV
  row books in EUR and is never refused for its currency.

A JSON security whose ticker the catalog would refuse (a space, `/`, `?`,
`#`, `%`, only dots, or more than 64 characters) is imported without it: one
parser warning names the security, every row of the file imports, and the
ticker can be recorded on the security afterwards.

A preview is kept for your next visit (a language switch, a reload) only once
it has been shown, and only while it is not too large to keep: the preview of
a very large file is not kept, and the next visit shows the drop zone again.
A kept preview comes back as it was computed when the file was dropped, with
the corrections made since; confirming checks it against the current data
again.

#### Transfers in a Portfolio Performance CSV

Portfolio Performance names a transfer by its side: *Umbuchung (Ausgang)* is
the side the money or the shares leave, *Umbuchung (Eingang)* the side they
reach. `Konto` is always the row's own account or depot and `Gegenkonto` the
other one. A transfer row that names a security moves shares between two
depots; one without moves money between two cash accounts. The import books
each transfer once, in the direction it moved:

- Portfolio Performance's **All transactions** export writes the sending side
  only, one row per transfer. It is the export to use.
- An account's or a security's own transaction list in Portfolio Performance
  writes the receiving side as well. A file that carries only that side books
  the transfer from `Gegenkonto` to `Konto`.
- A file that carries **both sides** of one transfer, for example two
  accounts' lists put together, books it once, from the sending row. The
  receiving row is listed among the parser warnings with the row it was
  booked from. Two sides pair only when date, time, security, shares, amount
  and both names agree, so two different transfers never merge. A transfer
  between accounts in two currencies carries two different amounts and does
  not pair; the CSV import books in EUR only, and JSON v1 is the format for
  other currencies.

**Imports made with release 2026.10.3 or earlier read transfers
differently.** Three kinds of booking they made are wrong:

1. **A transfer between two depots** from the All transactions export was
   booked as a cash transfer between two cash accounts named after the
   depots, and the shares stayed in the sending depot. A cash account that
   carries a depot's name, on the Accounts page, is the sign.
2. **A receiving side on its own** was booked in the opposite direction.
3. **Both sides of one transfer** were booked twice, once in each direction.
   The two cancel, so neither balance shows the transfer. In the transaction
   history, filter by the type *Cash transfer*: two transfers on one date,
   with one amount, between the same two accounts in opposite directions are
   such a pair.

To check a file imported before, drop it on the Imports page again. A file
already imported previews as *nothing to create*, so a row the preview now
counts as new is a transfer the earlier import read differently (cases 1 and
2, and case 3 between two depots). Remove the wrong booking before you apply:
delete it with **Delete…** in its row menu in the history, or through the API
or the MCP companion (`DELETE /api/v1/transactions/:id`,
`portfolixir.transactions.delete`), then apply the file, which books the
transfer as it moved. A cash account named after a depot holds nothing else
once its transfer is gone and can be deleted. Case 3 between two cash accounts
needs no re-import: delete the booking whose direction is wrong, and the file's
sending row stays the one already imported. Case 3 between two depots booked
both sides as cash transfers of the kind case 1 describes: delete both, then
apply the file, which books one security transfer. Nothing in Portfolixir tells whether an instance has such
bookings; the check above is the operator's.

#### What a re-import preserves

Re-applying the **same** Portfolio Performance export is a **content-hash
no-op**: every transaction row that already exists is skipped as a duplicate,
no security is created twice, and nothing that was maintained in Portfolixir
after the first import is touched. Verified on synthetic fixtures and pinned
as a permanent regression test, the following survive a re-import unchanged,
with the same ids and exact values:

- classification assignments (custom trees and the categories a security sits
  in);
- every target plan version with its category and position target weights,
  and the cash target;
- each security's note and its attributes, including custom attribute keys;
- the security research log (the Research tab's entries and the thesis state
  derived from them);
- security ids and their `updated_at` — nothing is silently rewritten.

A **mutated** re-import (a renamed security, a recorded ISIN change) keeps the
same guarantee for the matched securities; the one genuinely new booking
lands, nothing else changes. The one thing this guarantee does **not** cover
is a booking that changed in the source: an edited transaction hashes
differently and is imported as a new row next to the old one — remove or
correct the old booking by hand. The same statement lives in the
[API and MCP](/integration/api-and-mcp.html) reference so an agent reads it
where it reads the endpoints.

#### What a re-import checks first (ADR-0050)

Each row's content hash is checked **before anything is resolved or
created**. A row the database already holds is listed among the records
already booked and creates nothing: no security, no account, no transaction.
The same holds for a row a merge removed: its hash is kept as a **retired
content hash**, and the result names it as such.

Cash accounts and depots are created **with their first imported booking**,
never up front. An account mapped to *+ Create new* whose rows are all
already booked, or all skipped for another reason, is not created, and the
bucket tag lands on exactly the accounts the import created. Renaming an
imported account and dropping the same export again therefore creates no
empty account under the old name.

**Accounts are found by name, then by former name.** The preview prefills
each cash account and depot of the file with the account of that exact name,
and otherwise with the account that carries it as a former name (see
[Accounts and Depots](/handbook/accounts-and-depots.html#accounts-and-depots)). A rename keeps the previous
name, so a re-export that changed inside Portfolio Performance (a different
decimal precision, an edited booking) finds the renamed account as well and
books nothing twice. A name two accounts carry is prefilled with nothing:
the select reads *Decide…*, and the import waits until you pick the account;
it never guesses. Changing a prefilled choice to an account with a different
name **remembers** the mapping by default: the name becomes a former name of
that account, which an import maps by itself once a booking under the name
has been imported (see *A name no booking was imported under* below). A
prefill you leave as it is remembers nothing. When the name is another account's name, the
choice holds for this import only. When it is another account's former name,
remembering **moves** it, and the row says so before you confirm (*“X”
becomes a former name of A and is then no longer a former name of B*). The
row's **Remember this mapping** box — ticked, and shown only where you changed
a prefill — keeps the mapping to this import when you untick it. An account
mapped in a preview that is merged or deleted before you confirm stops the
import before it writes anything, and the account mapping is refreshed.

**A name no booking was imported under.** Account and depot names are part
of each row's content hash, so after you rename an account or a depot in
Portfolio Performance and export again, no row under the new name matches a
stored booking. When none of a name's rows matches one while the file's
other names do, the preview does not guess where that name belongs: its
select reads *Decide…*, whatever the name would have been prefilled with —
*+ Create new*, or an account that carries it as its name or a former name
— and the row says *No booking under this name has been imported yet,
though the file's other names have. If the account was renamed in Portfolio
Performance, choose the existing account here; otherwise “+ Create new”.*
(for a depot, *the existing depot*). **Confirm import** waits until you
choose, and the still-to-map line above it names the row. Choose the account
it was renamed from: its earlier bookings are recognised as already booked,
nothing is booked twice, and **Remember this mapping** (ticked) keeps the new
name as a former name of that account, which an import maps by itself once a
booking under the new name has been imported. A former name alone vouches for
nothing: a later file that brings a new booking under the new name asks once
more, and choosing the same account again still books nothing twice. *+ Create
new* books the rows on a new account; choose it only for an account that
really is new. A first import, and a file in which no name or every name
matches stored bookings, is prefilled as before.

The preview counts first by content hash, then in the background the way the
import will run. Until that answer arrives, such a row is withheld and its
count reads *provisional · recomputing*. When every booking under the name
turns out to be already booked on the account the name leads to (a
re-export whose times drifted, an account renamed in Portfolixir and in
Portfolio Performance alike, or the same file again after you remembered the
mapping), the row is prefilled with that account once the counts are refined,
unless you have chosen already. If the counting stops, for example on a name
two accounts share, or because a rename, a merge or another import in the
portfolio is under way, every such row stays withheld.

**A file already imported into another portfolio.** The Imports page books
into your default portfolio, and the import recognises a booking by its
content within one portfolio. A file whose bookings another portfolio
already holds — imported there by an agent, a script, or before your default
changed — would therefore book a second time. The preview reads every
portfolio and holds such bookings back: at its head, one note per portfolio
reads, for example, *Already imported into portfolio “Anleihen”: 4 entries —
not taken over*, and opens to list them (date, kind, account and security,
amount). The mapping rows count them as *4 bookings imported into
“Anleihen”*, and a row with nothing else asks for no choice. **Confirm
import** books none of them, and the done page names them again. If you keep
the history in both portfolios on purpose, switch on *Take over anyway* under
the note: it books the whole group a second time, into your default
portfolio, and the other portfolio keeps its own. Each booking is still
booked once there; dropping the file again finds them already imported.

**What each row of the mapping step says.** Every cash account and depot of
the file counts its bookings: how many are **already imported**, how many
**internal transfers are dropped**, and how many are new, or *nothing to
create* when none is. The count is what the import will do under the
prefill: a booking is already imported when its content matches one stored
before, or when a booking with the same day, kind and amounts already stands
on the account the name leads to — the case of an export saved again after
you merged two of its accounts — and a transfer between two names that now
lead to one account is dropped. When you change a choice (another account, a
depot's cash account, a security), the preview counts again under your
choices, so the row says what the import will then skip and book: a renamed
account mapped onto the account it came from reads, for example, *12 bookings
already imported · 1 new*. While that count runs, the row's figure dims, and
after half a second it reads *counted before the choice · recomputing*.
Under its count, each cash account the confirm books on says by how much
today's balance of that account moves once you confirm, one figure per
currency (since Sprint 35, issue #1491): *Balance moves by +1,499,195.00
EUR*. It is the balance the Accounts page reads today after the confirm,
less the one it reads before, a transfer counted on both of its accounts;
it dims with the table while a recount runs, and a depot shows no amount.
Where it differs from the cash the new bookings move, a second line says
why: *The new bookings move +100.00 EUR. Of that, the set balance of
\<date> absorbs +100.00 EUR.* — a set balance dated on or after a booking
takes it in — or *Of that, +250.00 EUR is dated after today and counts
only from its date.* The table above still sums the bookings' own cash. A
row you changed keeps its choice even when nothing on it is new. A prefill found
through a former name says so under the select. A row none of whose bookings
is new shows no choice at all: it says *No mapping needed: the import books
nothing under this name*, keeps the account it was matched to, and never
holds up **Confirm import**. Two rows keep their choice anyway: a name the
stored history never saw (above), and a cash account that a depot with new
bookings settles against. A file with nothing new at all says so at the head
of the preview, shows no bucket tag, and its confirm books nothing. Two
accounts of the same name are
told apart in the list by what differs — a cash account's linked depots, else
its currency, else the day it was created; a depot's cash account — and an
ambiguous row names its candidates the same way. Names that print the same
count as one name there, such as one written with a doubled space, although
the import matches a file's names exactly. *+ Create new* for a name
the import may not create (another account's name, another account's former
name, or the name of several accounts) stays in the list, disabled, with the
reason, so nothing you pick fails the import at the end.

Renames made before this release are remembered too: the upgrade replays the
renames the audit journal holds. A name a newer account already carries (an
empty account an earlier import created under the old name, say) is logged by
the upgrade and left alone; merging that account into the renamed one repairs
it. A rename older than the accounts' audit journal left no trace, and its
old name is mapped by hand once.

A **transfer whose two sides lead to the same account or depot** (two
Portfolio Performance accounts mapped onto one Portfolixir account, say) is
void. It is skipped and listed under the internal transfers with its row,
kind, date and both names from the file, and the rest of the file imports; it
no longer fails the whole import.

A file that books nothing new but whose bookings the correction section
below corrects says so at the end of the note at the head of the preview,
with a link to that section, so *the import creates nothing* does not read as
*nothing to do*. After the import, **the rows the preview refused come first
in the result**, each with its remedy as the parser warnings said it, so a
refused booking you still have to enter by hand is not forgotten. Beside the
records matched through a former ISIN, the result counts the bookings that
reached an account or a depot through one of its former names, per name
(*“Tagesgeld Extra”, now Tagesgeld · 1 booking*).

The result lists every record it skipped, grouped by the check that skipped
it: an identical row imported before (stored content hash; the expected mass
of a re-import, so its group stays collapsed), a row a merge removed (retired
content hash), or an existing booking with the same date, security, quantity
and amount. It also lists the names it remembered (and, for a moved name, the
account it left), and every booking dated on or before a set balance a merge
adjusted: that booking is imported, and that balance absorbs its amount, so
the account's balance stays where the set balance puts it.

A **tax refund split off a row** (a negative tax on a sale, say) is hashed
with that row and checked on its own: two equal refunds of two different sales
both book, and re-importing the file books neither twice. A sale you deleted by
hand books again without its refund booking a second time, and a refund you
added in Portfolio Performance to a sale already imported books on the next
import. A refund whose row is not imported is skipped with it. Within one file,
a row that repeats an earlier row exactly books once, and the repeat is listed
as already booked.

#### Bookings already imported, with a different amount

A booking keeps the content hash it was imported with, so dropping the same
export again books nothing, and the hash also finds that booking again. Two
readings of a Portfolio Performance row changed after the first releases
(ADR-0053 and its amendment of 2026-10-07):

- a CSV row books its `Gesamtpreis`, where it used to book Portfolio
  Performance's gross value, the `Betrag`;
- a row with a negative tax books its cash less the refund booked beside it,
  where it used to book its whole cash and the refund again (a JSON row's
  `amount`, a converter-written row's `Betrag`), and a JSON purchase or sale
  is priced from its gross value.

When a dropped file (a Portfolio Performance CSV, a converter-written CSV or
a JSON v1 export) holds rows whose content hash a stored booking carries, and
that booking's cash differs from what the row books today, the preview lists
them in a section of its own, **Already imported, with a different amount**,
before the account mapping. Each line names the row, the date and the
booking (its kind, security and account), and its cash **as booked**,
**corrected** (what the correction writes, the cash the row books today) and
the **difference**, signed as the account sees them (a debit is negative). A
cross-currency trade also shows its settlement before and after, and a JSON
trade its price. Under the list stand the total per account and **Correct N
bookings…**.

The correction is **a step of its own**, apart from **Confirm import**:
confirming the import never changes a booking it finds already imported,
whether or not the section is shown. **Correct N bookings…** opens a dialog
that says how each account changes and what changes with a trade. Its confirm
then rewrites, for each listed booking, its cash; for a JSON purchase or sale
also its price; and for a cross-currency trade also its settlement amount,
security amount and rate, in the same write. Nothing else changes: not the
booking's id, its content hash, its fees or taxes, nor a CSV row's price (its
`Kurs`). Each change is recorded in the audit journal under the operator,
labelled *import correction*, with the values it replaced; balances,
valuation, returns and income are recalculated from the corrected bookings. A
line where the section stood then says how many bookings were corrected and
what each account moved.

Because the content hashes stay as they are, dropping the same file again
books nothing and shows no section: nothing is left to correct. When every
stored booking agrees with the file, there is no section at all. If you
confirm the import first, its result says how many bookings stayed
uncorrected; drop the same file again to correct them.

The correction needs the file, because no stored booking records which
format it came from. It finds a booking by the content hash its row still
carries and, since Sprint 21, also by its figures: a row that changed in
Portfolio Performance since (a moved time of day, an added ISIN, a renamed
account) matches no stored hash, but a booking stored under the old reading
with the same date, security, quantity and figures is still found. So is a
bond's coupon that an earlier import stored without its bond (it kept no
security on an interest booking), when no booking that names the bond matches:
its cash is corrected, and it still names no bond. Like the import, the
correction is an operator action with no API route and no MCP tool; an agent
reads the corrected bookings through every existing read.

**Lines the correction leaves as they are** (ADR-0053's amendment of
2026-10-09, #1193, #1194, #1205). Every listed booking is a line of the one
table, in file order. A line the confirm does not write reads **kept** in
its *Corrected* column and says why under its booking:

- **Not corrected automatically** — a stored booking whose row the preview
  now refuses (a sale that nets to nothing once its tax refund is split off,
  a transfer or a delivery with a tax refund, a fee refund beside a tax
  refund): the line shows, per cash account, the booking and the refund
  beside it as stored against what the file moves, and the remedy by hand in
  the history, the one for the reason the row is refused (a fee refund's
  keeps its fees as stored). The ledger cannot store what the row would
  book, and the correction never deletes a booking. A refused booking on
  whose every account the stored figure agrees with the file is not listed.
- **Changed by hand since its import** (with the date) — a booking whose
  cash, price, quantity, fees, taxes or settlement (its settlement amount,
  security amount, rate or currency) you or an agent changed after the
  import, as the audit journal records it: it stays as you made it, and the
  line names what the file states and, for a cross-currency trade, both
  settlements. A rate from your broker's statement thus never gives way to a
  stored exchange rate. A settlement leg a backfill wrote, a merge's
  re-pointing and a note are not such a change. A booking you or an agent
  entered by hand, which a row's figures match, counts as made by hand too,
  with the date of its entry.
- **N stored bookings match** — a row found by its figures that two stored
  bookings match (two equal sales on one day, or two bonds' equal coupons
  stored without their bonds): correct the right one by hand.
  A row whose booking another row of the file claims says so too.

A line found by its figures that exactly one booking matches keeps its
confirm and says "Found by its date and figures". A JSON purchase or sale is
listed when its cash or its price differs, so a sale whose cash agrees but
whose price does not is corrected on its price alone. The total, **Correct N
bookings…** and the dialog count only the lines the confirm writes; when every
line stays, the section has no confirm. When an account has a set balance
dated on or after a corrected booking, the dialog says that the set balance
absorbs the change (or which part of it), and the result names it.

A row found by its figures needs the import's own dry run, which the page
makes once, in the background, for its counts and for this section. Until it
answers, the section lists what the import hash found, says "comparing by
date and figures", and offers no confirm; then the rest of the list appears.
The confirm reads the figures again under the import's lock, so an account
renamed meanwhile is waited for, not skipped. It writes only the lines its
dialog offered: a line it finds confirmable only then (a row found by its
figures after the comparison stopped, or a twin whose other twin was
deleted meanwhile) is not written, and the result names it; drop the same
file again to correct it.

#### Security matching and the mapping step

Securities in the file resolve against existing records through a
deterministic **stable-identity ladder** (ADR-0029): ISIN first — current
ISINs, then recorded former-ISIN aliases —, then WKN, then ticker+currency,
then name+currency. Each tier only applies when the identifier is present on
both sides, and only when it selects exactly one candidate. A name made mostly
of one-character words and the same name without its spaces (`V + S AG`,
`V+SAG`) count as one name, because a JSON import may have stored either (see
[Letter-spaced names](/handbook/securities.html#letter-spaced-names-from-portfolio-performance)).
Matching never changes the matched security's master data: a rename in the
export updates nothing implicitly. A security the import creates for an
earlier row of the file is matched by the later rows as a stored one is: the
preview resolves each row in file order, counting the securities the import
will create on the rows before it, so it shows a later row as the import will
book it (matched onto that creation, or a decision when its identifiers point
elsewhere). A security you choose to create on a decision row is not counted
until you confirm.

The preview's **Securities from the export** panel shows the outcome:

- **Matches** are summarized in a collapsible list, each labeled with the
  tier that matched it (for example *matched via former ISIN* after a
  recorded ISIN change).
- **Plain new securities** stay collapsed as a summary; expand the list to
  remap any of them onto an existing security instead. Each row reads
  *Created as new: \<name>*; **Map elsewhere…** opens a search in the row
  (name, ISIN, WKN or ticker; nothing is suggested before you search), and
  the hits are cards with the security's currency, ISIN, creation date and
  bookings. At most 25 are shown, the first by name; where more match, the
  picker says so, and a narrower search finds the rest. A pick reads
  *Mapped to: \<name>* with **Change…**, and the summary counts only the
  securities still to be created.
- **Decisions** are surfaced prominently and block the import until
  resolved: an ambiguous identifier (two securities share a WKN or a
  name+currency), or a candidate that contradicts a stronger identifier —
  the typical shape of an ISIN change that has not been recorded yet. The
  import never picks silently in these cases. The candidates are the row's
  choices, with *+ Create new* beside them and nothing preselected; **Search
  for another security…** opens the same search for the rare case that is
  neither.
- **Configuration-at-risk warnings**: when a to-be-created security
  near-matches an existing one that carries category assignments or position
  targets, the row requires its own explicit confirmation — a duplicate
  would strand that configuration on a position-less row. A name that only
  looks like a stored one (invisible characters, lookalike letters from
  another script, a different case or spacing) is such a near-match, and the
  matching itself ignores invisible characters in names.
- **No decision where nothing would be booked**: when every booking of a
  security that asks for a decision or a confirmation is already imported —
  its content matches a stored booking, a booking a merge removed, or an
  earlier row of the same file — or is a line the import skips anyway (a
  zero amount), the row says *N bookings already imported · nothing to
  create* and that no decision is needed, and it no longer blocks the
  import; nor is such a security counted among the new securities. The
  import checks a booking's content before it resolves its security, so a
  choice there would never be used: only an ISIN change you record on the
  row still takes effect. A security with one new booking still needs its
  decision, and two securities of the file that cannot be told apart still
  refuse the import.

When an entry is remapped and its ISIN differs from the chosen security's
current ISIN, the preview offers to **record the difference as an ISIN
change** in the same step, so the decision persists for future imports
instead of being repeated every time.

A second panel lists every **configured security the import does not
touch**: securities carrying assignments or position targets that match no
entry in the file — likely a rename or ISIN change in Portfolio
Performance. Remedy: record the ISIN change on the security (or, without an
ISIN, rename it in-app to match, or remap it in the preview), then re-run
the import.

Two more safeguards run at apply time: the matching is **re-checked inside
the import transaction** and the apply aborts back to the preview if
anything resolved differently than the approved set (previews can sit open
for a while); and rows that resolve to the **same booking on the same
security** — an export listing one paper under both its old and its new
ISIN — are collapsed to a single transaction and reported, never
double-imported. Only rows of the same Portfolio Performance account collapse
this way: two equal bookings from two different accounts of the file that map
onto one account (twin fees, say) are both imported.

Inbound and outbound **delivery** rows keep their parsed per-share price (the
CSV `Kurs` column), so a priced inbound delivery enters the holdings cost
basis with its real cost. A delivery row without a price still imports and
moves quantity at zero cost, as described under Holdings Calculation.

Rows with **implausible dates** (before 1900, e.g. a `0219-03-07` typo for
2019) are rejected per row with a clear message instead of poisoning every
derived metric — fix the booking in the source and re-import; the content
hashes keep the re-run free of duplicates. After an import, quote and logo
enrichment for the created securities runs as one throttled background job,
so the app stays responsive while hundreds of securities are synced.
