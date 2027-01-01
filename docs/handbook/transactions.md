---
layout: docs
title: Transactions and holdings
description: "Look-up page of the Portfolixir handbook: Transactions and holdings."
lang: en
lang_en: /handbook/transactions.html
lang_de: /de/handbook/transactions.html
kind: lookup
order: 6
---

## What you see here

Transactions, in the menu's Maintenance group, holds every booking across
your cash accounts and depots, of every kind, in sections by month with
each month's count. Chips above the table narrow it to a cash account or a
kind of booking; More filters adds a security, a date range and a free-text
search, and the Changed since chips show what was entered or changed
lately. Narrowed to one account, the table gains a Balance column. Each
row's Amount is the cash the booking moved, signed by its direction, and
the summary above the table adds up the cash per kind, with one total per
currency. The list opens with your newest 100 bookings; *Load 100 more*
under it brings the next ones.

Holdings are never typed in: they follow from these bookings. Record
transaction opens a drawer for a new booking, each row's menu offers Edit
and Delete…, and the Import tab brings in a Portfolio Performance export.

{% include screenshot.html name="lookup-transactions" alt="The transaction history: the account and kind chips above a table sectioned by month, with Record transaction in its head" caption="The chips narrow the history; the summary above the table adds up the cash per kind and currency." %}

## What you can do

- [Record a buy, a sell or a cash booking](#manual-transactions)
- [Correct or delete a booking](#manual-transactions)
- [See which purchase lots a sale would use](#manual-transactions)
- [Filter the history and follow an account's balance](#reading-the-history)
- [Import a Portfolio Performance export](/guides/first-import.html)
- [See how your holdings follow from the bookings](#holdings-calculation)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Transactions and Holdings

#### Manual Transactions

Transactions are explicit and auditable. A transaction defines:

- date
- security
- direction (buy/sell)
- quantity (Decimal)
- unit price (Decimal)
- optional taxes, fees, and notes

A transaction is booked in the currency of its linked cash account. Its
currency must match that cash account's currency (and, for a cash transfer,
the counter cash account's currency too); a mismatched booking is rejected
rather than silently converted. Record the booking against a cash account in
the same currency, or add one. No exchange-rate conversion of stored amounts
happens here — exchange rates are only applied when valuing a portfolio in its
base currency.

A **cash transfer** moves one amount between two accounts of **one**
currency (#1490). One between a USD and a EUR account is refused, through
the API, by your agent and in a Portfolio Performance import alike, even
when it carries an exchange rate: the ledger would move the one amount out
in dollars and in in euros, and the total would change with nothing paid
in or out. Money you exchanged can be recorded as a removal from the one
account and a deposit into the other, each in its account's currency (both
count as money paid in or out). A transfer of this kind stored before the
refusal is listed by the data-quality check *transfers across two
currencies* (below, under the history's `?dq=`) and stays as it is until
you correct it; editing its note still works.

**Recording a booking** (issue #803; the 2026-09-12 review's C6, variant C):
the page opens on the history, and **Record transaction** in the history's
head opens a side drawer in the securities detail pane's shape — the type,
the date, the depot the booking **books to** (its cash account sets the
currency), the security, quantity and price, costs and note behind one
disclosure, the sell-lot preview beneath — a bottom sheet on the phone.
Recording closes the drawer and shows the result above the history; Cancel
or Esc discards the draft and returns focus to the control.

**Correcting a booking** (issue #809): every row of the history carries a
kebab, and **Edit** in it opens that same drawer pre-filled with the booking
— the same fields, the same validation, the same sell-lot preview. Saving
corrects the row **in place**: no second booking is created, the derived
holdings follow, and the change is recorded in the audit journal with the
previous values as its before-image — the drawer says so under its title:
"Corrects the booking in place; the derived holdings follow, and the journal
records the change." A buy or sell moved to another depot under **Books to
depot** takes that depot's cash account with it, as a new booking does, so
both balances follow; while the depot stays, so does the cash account the
booking is stored with, also one an import paired with another depot. This is
the human view of a capability the API and the
MCP companion have had since before the two-way coverage
rule; nothing new was added to either.

**The cash kinds** (issues #1052 and #1206, Sprint 21): the drawer also
books and corrects the seven one-amount cash kinds — dividend, interest,
deposit, removal, fee, tax and tax refund. Choosing one of them as the type
turns the form into the cash form: the date, the **cash account** (it sets
the currency, as a depot does for a trade), a security where the kind names
one (required for a dividend; "No security" for interest, a fee, a tax or a
tax refund; none for a deposit or a removal), the **amount** in the
account's currency — beside the withheld **taxes** for a dividend or
interest — and the note. No sign is typed: one line under the amount says
which way the cash moves ("Credited to Test-Cash." or "Debited from
Test-Cash."). It is the import's remedy for a refused row, finished on a
screen: a sale, a fee and a tax refund become three drawer bookings. The
drawer writes through the same ledger functions the API uses, so a booking
or a correction here is the same write as over the API. **Edit** on such a
booking opens the same form, prefilled; its **kind and its cash account are
fixed** — a booking of the wrong kind or on the wrong account is deleted and
recorded again — and the date, the amount, the taxes, the security and the
note are corrected in place; the balance moves by the difference, and the
audit journal records the edit. A booking an import brought in says so on
the form: the same file does not book it again, and once its amount or
taxes are changed here, the import's correction names it as edited by hand
instead of rewriting it (a changed date, security or note is not such an
edit). On a phone the form is
taller than the sheet, so the sheet's **Save changes** and **Cancel** stay
at its bottom edge while the fields scroll above them.

**Without a depot** (issue #1299, Sprint 22): **Record transaction** shows
whenever a cash account exists, not only once a depot does. On an instance
with cash accounts and no depot, the drawer opens on the cash form with
**Deposit** chosen, and its type list holds only what a cash account books
alone — interest, deposit, removal, fee, tax and tax refund; buys, sells
and dividends need a depot and a security, so they are absent. The line
above the history says so: "Buys and sells need a depot. Deposits,
removals, interest, fees, taxes and tax refunds book on a cash account
alone."

**The kinds the drawer does not book** (issue #912): the drawer records and
corrects buys, sells and the cash kinds above. **Edit** on any other
booking — a transfer, a delivery, a set balance, a split — and on a cash
kind stored in another currency than its account's, or with an amount in its
security's currency (booked over the API; the form carries neither the rate
nor that amount), opens the drawer
**notes-only**: the booking's own facts are shown and fixed (the type, the
date and whatever the kind stores — the security, the cash account or both
accounts of a transfer, the depot, the amount, the taxes, the quantity and
price, each figure with the digits it was stored with), and only its
**note** is editable (**Save note**; the audit journal records the change
like every other). One help line says how such a booking is corrected: in
place over the API or the MCP companion, or by deleting it and importing it
again — for a booking an import brought in; one booked over the API or MCP
is deleted and booked again there, and a set balance is set again under
**Accounts & depots** — and carries **Delete…**, which closes the drawer
and opens the delete confirmation below. Closing the drawer — **Cancel**,
Esc, the close button or **Save note** — returns the focus to the row's
menu button, with "Booking note saved" in view.

**A booked split** is notes-only too (E25 S6): a split is a fact about the
security, booked through **Record split** on the security, whose checks
(the effective date, the positions, a conflicting ratio on the same day)
an ordinary edit would pass by. Its drawer shows the split's type,
effective date, security and ratio, fixed. A wrong split is not corrected
in place: it is deleted — **Delete split…** in that help line — and
recorded again with **Record split**. The API and MCP answer a change to
anything but the note of a split row with `422`.

**Deleting a booking** (issue #912): the kebab of every row carries
**Delete…** after **Edit**, in red. It opens one confirmation that names the
booking the way the history's phone row does — the date and the kind over
the security and the depot (or the account), the signed amount over its
size — and says what changes: for example "Afterwards Depot 1 holds 40 fewer
units of Global Equity ETF, and Checking has 2,504.90 EUR more.", that
holdings, balances, returns and trades are recomputed without the booking,
and that the audit journal records the deletion with every value, while the
booking itself cannot be restored. The confirmation is built from the booking
as it is stored when **Delete…** is chosen. A quantity is stated at today's
count: a buy of 10 before a 2:1 split reads "20 fewer units", which is what
the holdings lose. Where a later set balance anchors that cash account, the
clause says until when the account changes and the next sentence from when
it stays as set: "… and Checking has 2,504.90 EUR more until 2026-09-30.
From the balance set on 2026-10-01 on, the balance of Checking stays
unchanged."; a balance set on the booking's own day means the account's
balance stays as set. A security whose name another security also carries
is named with its ISIN, as the row's menu names it. **Delete transaction**
deletes it; **Cancel**, Esc or the close button change nothing and return
the focus to the row's menu button. The row disappears, the month's count
follows, and the result above the history reads, as a *Note*, "Transaction
deleted: Buy · Global Equity ETF · 2026-09-22."; a booking deleted
meanwhile (by the agent, or in another tab) reads, as a *Problem*, "That
transaction no longer exists." — the one refusal the API knows. Each
result carries its word and its glyph, not only a colour, and its × clears
it (#1064). Accounts & depots, Views, Classifications and Risk answer their
actions the same way. The × gives the focus back to the control that
produced the result, or, when that control is gone, to the section's
heading (#1166). Nothing is checked beyond that, as over the API: deleting a
buy whose shares a later sale consumed leaves that sale without its
purchase.

{% include screenshot.html name="booking-delete" alt="The delete confirmation for a buy over the transaction history: the booking's date, kind, security, depot and signed amount, the sentence saying the depot holds 10 fewer units and the cash account has 240.00 EUR more, the journal sentence, Cancel and Delete transaction" %}

*Deleting a booking on the synthetic demo dataset.*

- **An imported booking** says so: once deleted, the import no longer knows
  it, so importing the same file again books it again. Only merging an
  account, depot or security retires that record.
- **A split** is deleted the way it was booked, as one fact: **Delete…** on
  any of its rows opens **Delete split**, naming the ratio, the number of
  rows and the portfolios whose rows go — "Delete split (2 rows)" deletes
  them all in one step, and the audit journal records the deletion; a split
  in one portfolio is named without a row count. The confirm deletes the
  rows the confirmation listed: one of them deleted meanwhile, the rest
  still go; a row added meanwhile (a
  re-book in another portfolio) deletes nothing, and the confirmation shows
  the split as it now is — "The split changed while this dialog was open.
  Nothing was deleted; the dialog now shows the new state." — to be
  confirmed again. Afterwards the holdings count without the split from its
  date, the chart's price series is computed without it, and stored quotes
  stay as they are; **Record split** then accepts the corrected ratio. **Record split** itself leads here: where a split with
  another ratio is already booked on the day, its warning names that ratio
  and carries **Delete the booked split…**, which opens the same
  confirmation on the security's page. While that split stands, the
  preview's **Quantity after (at date)** and **Resulting position (today)**
  read "—" (a screen reader reads "no quantity after: a different ratio is
  booked on this day" instead), and the warning says the preview shows no
  quantity after it (issue #1066): booking is refused until the
  booked split is deleted, so no figure after it would come true.

The API and MCP companion have the same two deletes:
`DELETE /api/v1/transactions/:id` (`portfolixir.transactions.delete`) for
one booking, and `DELETE /api/v1/splits/:transaction_id`
(`portfolixir.splits.delete`, an admin tool) for a split as a whole.

While entering a **sell**, the form previews which FIFO purchase tranches
(lots) the sale would consume and the resulting **gross gain** per tranche
and in total — sale proceeds minus the FIFO purchase cost of the consumed
lots, before fees, priced at the entered price (or, until one is typed, at
the price the holdings use: the latest stored price or, with none, the last
own trade price, which the preview names, "Priced at the last own trade
price: 19.20 (2025-03-14).", issue #1369). The figure is indicative and not a net figure; booking
the sale changes nothing about how the cost basis is stored (holdings keep
their moving-average basis, the trades tab keeps the FIFO matching). Lots
are matched first-in, first-out across all depots, split-scaled like the
trades view, and cross-currency tranches carry the same price/currency
decomposition as the holdings — or an honest dash when it cannot be derived.
Its rate is the sale's own: the settlement amount over the sale's value in
the security's currency or, while neither figure is typed, the rate stored on
or before the sale's date. A rate that moved since the sale changes nothing.
The lots are those open **on the sale's own date** (today while no date is
typed), after the bookings before it: a sale entered late, before one
already stored, takes the older lot. While you correct a stored sell, that
sell is left out of its own match, so the preview names the lots its closed
trade has on the Trades tab once you save, and it is in that trade's
currency: an imported sale of a dollar security, booked in euros, shows its
lots' prices and its gain in euros. A lot with no figure in the sale's
currency shows a dash that says why, and so does the total. A sale dated
before a split is previewed in the shares of its day: its lots, and the
stored price where none is typed, which the line above the lots then says
("Priced at the latest stored price, in the shares of the sale's day:
110.00."). An entered quantity larger than the open lots is flagged with the
uncovered shortfall, also when no lot is open on the date.

#### Reading the History

The history holds every booking across accounts and depots, of every kind,
as the page's subtitle says. It is filtered with **chips** above the table: one per
cash account, and one per transaction kind actually present. Chips are
toggles. Two chips of the same family mean "either of these" — two accounts
show both accounts' bookings; a chip from each family narrows to their
overlap. The less common conditions — security, date range, free-text search —
live behind **More filters**, which carries a count whenever it holds an active
condition, so a demoted control never hides what is filtering the list.

Narrowing to **exactly one account** adds a **Balance** column: the balance
that account stood at after each booking, in the account's own currency. Two
properties of that column are worth knowing:

- it is the same arithmetic as the account balance itself, so the most recent
  row equals what the accounts page shows;
- it is computed over the account's **whole** history, not over the rows on
  screen. Narrowing the dates changes which rows you see, never what the
  balance was.

A row that does not move the selected account — a delivery, a split — shows a
dash rather than repeating the previous row's figure.

Each row's **Amount** is the cash the booking moved in its cash account,
in that account's currency (issue #1209): a buy's fees and taxes are in it,
a sell's are taken off it, however the booking was entered, so the amounts
of one account add up to its balance's change. What leaves the account
carries a "-", what arrives an explicit "+" ("+12.40" a tax refund, "-4.90"
a fee; issue #1147), and neither is coloured: the sign is a direction, not
a gain or a loss. A zero carries no sign, and a set balance shows the level
it set with its stored sign: unsigned when positive, "-12.50" for an
overdraft. A booking that moves no cash — a delivery, a security
transfer — shows its quantity × price in the booking's currency, unsigned.
A **cash transfer** moves two accounts, so its sign is the one in view's:
while the chips select its receiving account and not its sender it reads
as money arriving ("+200.00", as the Balance beside it rises by 200);
otherwise it reads from the sender ("-200.00").

The summary above the table states the counts and the cash moved per kind, the
same figure as the Amount column, with **one total per currency**. Each kind
is summed in its own direction — a buy's cash out, a sale's cash in — so a
sale whose fees and taxes exceed its proceeds, a worthless write-off, lowers
the sales' total and can take it below zero. Amounts are never converted or added across currencies; converting them would make them a
different figure needing its own rate basis. The rows are sectioned by month,
and each month head carries the month and its **count** alone — *September
2026*, *6 transactions* (issue #1083): a sum across buys, deposits, sales and
a set balance would be neither a cash flow nor a turnover, so the sums stay in
the summary, where its basis line says what they add. A cash transfer
between accounts of two currencies, stored before such a transfer was
refused (#1490), moved one amount in two currencies, so no currency's sum
can hold it (since Sprint 35, issue #1577): the summary counts it under its
kind, leaves it out of every sum, and says how many it left out for the
current filter, "*1 transfer across two currencies not summed*", linking to
`?dq=cross_currency_transfer`, where each is listed with its remedy. A kind
whose every booking is left out shows "—" for its sums.

The history opens with the newest 100 bookings the filter keeps (since Sprint
45, issue #1517). Under a longer list stands how much of it you see — *100 of
1,302 transactions* — with the button **Load 100 more**, which adds the next
ones below and moves the focus to the first of them. There are no page
numbers: a filter reaches an old booking directly, in the whole ledger and
not only in the rows loaded. Nothing else depends on how much is loaded: the
count, the summary, each month's count and the Balance column always stand on
every booking, and after you save or delete a booking the rows you loaded are
still there. Another filter starts with its own newest 100.

Beside the account and type chips sit the **Changed since** chips (*Today /
7 days / 30 days*, issue #731): they narrow the history to transactions
created or changed strictly after the cut — **by record change, not booking
date**, so an edited old booking shows up while an untouched recent one drops
out. The note under the chips states the cut and the property that makes a
delta honest: **deletions are not shown**. The cut rides the URL as
`?since=<ISO8601>` — the same parameter, forms and semantics as the API's
delta read, so a link the agent hands over opens exactly the slice it read; a
garbled value degrades to the full history. The Balance column is unaffected
by this filter, like by every other: it is always computed over the account's
whole history.

The history's second URL filter is **`?dq=`**, which the Overview's
data-quality line links to (Sprint 23): `?dq=cash_mismatch`, `?dq=rate_only`,
`?dq=incomplete_split`, since #1490 `?dq=cross_currency_transfer` and, since
#1509, `?dq=dated_ahead` show exactly the rows of the API's five ledger
checks — `GET /api/v1/transactions/cash_mismatch`,
`GET /api/v1/transactions/rate_only`, `GET /api/v1/splits/incomplete`
(for a split, the event's booked rows),
`GET /api/v1/transactions/cross_currency_transfer` and
`GET /api/v1/transactions/dated_ahead` — read by the same functions, so the
count on the Overview, the rows here and the agent's read are one set; any
other value is ignored. Above the rows a **problem** note says what the check
finds, what it does to the figures and the remedy, in a few lines that open
with *more* ("Filtered: 1 buy or sell whose amount misses its quantity × price,
fees and taxes — so the cash balance and the cost read different amounts.
State the amount in the booking form (Edit): …. Nothing is changed
automatically."); its actions hold **Show all bookings** and, for splits of
one security, **Record split** on that security. The split note names each
portfolio the split misses and the shares it held before the date.
`?dq=cash_mismatch` lists every buy or sell that stores its cash and either
carries no settlement amount or is booked in its cash account's currency,
whose cash misses quantity × price with its fees and taxes. A trade booked in
its account's currency is listed also when its security has another one, such
as an imported one whose quantity was once corrected without its cash (issue
#1669). A settlement amount exempts only the cash of a trade priced in its
security's currency, which *The cash and the settlement agree* (below) checks.
Such a trade is listed when its settlement amount in the security's currency
misses quantity × price (issue #1698), as after a quantity once corrected
alone. One that stores its cash and its rate and lacks one or both settlement
amounts, as one booked over the API may, is compared at that rate (issue
#1700): 10 at 200.00 USD at 0.90909 are 1,818.18 EUR. No booking is listed for
the rounding of a statement, which prints a rounded price, rounded units and,
in yen, a whole total: a fund bought for 100.00 USD as 0.533 units at 187.54 is
right, though the two give 99.96. Editing a
trade across currencies so that it is booked in one currency — another security or cash account —
shows the amount field with its stored cash; the save checks it against
the figures and drops the trade's settlement figures. Each row's
amount gets a second line with the figure the check compares: *from its
figures: 816.00* (quantity × price with fees and taxes, beside a stored cash
of 806.00; at the trade's own rate it names the account's currency, *909.09
EUR*), *settlement amount from its figures: 1,000.00 USD* (5 × 200.00
USD, beside a stored 2,000.00) or *settlement amount at its own rate 0.93:
1,860.00 EUR* (the
settlement amount the booking's own rate gives in the account's currency,
before fees and taxes, beside the unconverted amount the ledger books). That
figure goes into the booking form's **Settlement amount** field, which opens
with the stored rate; the form adds the fees and taxes on a buy (deducts them
on a sale) and books the cash. A transfer across two currencies reads *leaves
in USD, arrives in EUR*; its note says to delete it and record what happened,
for example a removal and a deposit, each in its account's currency. A
booking dated after today reads *counts from 2026-12-08*; its note, at
**attention** rather than problem severity, says that it counts from its
date, that a value-dated booking is correct as it stands and that a
mistyped date is corrected in the booking form (Edit); where a split is
listed, it adds that a split refuses the edit and is deleted whole (Delete
split) and recorded again with its date (Record split). Once a booking is corrected it leaves the list; a check with
no rows left says so in a plain note. A **Changed since** chip keeps the
`dq` filter, and **Reset** clears it.

The default columns are **Date, Type, Security, Account, Quantity, Price and
Amount**. **Account** (issue #1084) names the cash account the amount moved
through — the account whose view the amount is, by the same name its chip
carries; a cash transfer names both, sender first ("Checking → Savings"),
and a security transfer names both of its depots the same way ("Depot 1 →
Depot 2"); a booking with no cash account, such as a delivery, names its
depot; a split names none. **Price** names the price's own currency, the
booking's ("100.00 USD" beside an amount of "-806.00 EUR" for a dollar
security bought through a euro account; issue #1148), and a booking with
no price reads a bare dash. It shows a price with the digits it was
stored with, up to four decimal places: 41.1234 stays 41.1234, 24 reads
24.00, and a price an import derived as amount ÷ shares, stored as
72.621176, reads 72.6212 — as it does on the security's **Transactions**
tab (issue #1073). A price under 1 keeps at least three significant
digits, so it never reads as zero: 0.000045 stays 0.000045, and 0.001234
reads 0.00123. The security and account names wrap between words
rather than widening the table, so at a desktop width the whole row stays
in view, the price and the amount included; the dates and the figures never
wrap.

**Columns** (issue #732) opens the history's column picker — the human half
of the API's `fields=` sparse fieldset. Beyond the default set it offers the
fields every booking already carries but the table never showed: currency,
fees, taxes and notes. A column choice made before Account existed is kept;
Account is then one tick away in the picker's *Booking* group. The choice is
stored in the browser and survives a reload. The
Balance column is deliberately not in the picker: it stays governed by its
own rule — it appears exactly when the chips narrow to one account — because
a picker that could summon it outside that narrowing would show a
meaningless figure. The former **Current holdings** panel left this page
with issue #803: it duplicated the positions. Its column picker moved with
them, to the section **Positions** of the dashboard Holdings (issue #814).

**On the phone** (issue #799, UX-DR27): under 560 px the history gives way
to two-line rows under the same month heads — the date and the kind over the
security or account the booking touched (both accounts of a cash transfer,
sender first, as the Account column names them), the signed amount with its
currency over the size (quantity × price, the price with its stored digits
and its currency, "8 × 100.00 USD"; the quantity alone; a split's ratio)
on the right, the running balance beneath it while the chips narrow to one
account — so nothing scrolls sideways, and a long name with no space wraps
inside its row (issue #1073); the column picker keeps its meaning above
560 px.

#### Holdings Calculation

Current holdings are not entered manually. They are derived from all
transactions over time, so the state is reproducible and traceable. Held
quantities move with buys and sells, with inbound/outbound **deliveries**
(shares entering or leaving without a cash leg, e.g. a depot transfer from
another bank), and with **security transfers** between own depots. Each
holding also carries a moving-average cost basis and the unrealized
profit/loss (absolute and percentage) against the latest stored price, in the
security's own currency. The cost basis follows the shares: buys (and inbound
deliveries recorded with a price) add cost, sells and outbound deliveries take
it out at the running average, and a security transfer carries the cost of the
moved shares into the receiving depot. A delivery recorded without a price
moves quantity at zero cost, in whatever currency it is booked, since no own
purchase cost is known for it.

**A booking counts from its date** (#1509; ADR-0004, amendments of
2026-12-03 and 2026-12-24). A booking dated after today — a value-dated deposit, a buy
that settles next week, or a mistyped year — is stored and imported as
before, but no balance, holding, cost basis or total shows it until its
day, exactly as the performance chart applies it only on its day, and since
issue #1689 neither do the Cash flow reports, nor the balances the preview of
an account merge states. So the total of **Key figures** and the chart's
last value state one amount
for today. "Today" is the server's day in its time zone (`TZ`); with `TZ`
left empty that is UTC, so east of UTC a booking typed with the local date
just after local midnight counts only from midnight UTC. Setting `TZ` to
your time zone removes that case. A split dated after today changes
neither the quantity nor the price before its day, and an exchange rate
stored for tomorrow converts no figure of today. The data-quality check *bookings dated
after today* (below, under the history's `?dq=`) names every such booking.

For a security quoted in another currency than the money that paid for it,
each holding additionally splits its base-currency gain or loss into two
named parts (ADR-0033): the **price return** — the change of the security's
own price, converted at today's rate — and the **currency return** — the
effect of the exchange rate on the amount originally invested. Together they
equal the position's total gain or loss in the base currency, exactly. For
positions in the base currency the currency return is exactly zero. A
position whose split cannot be derived from the recorded bookings (for
example an imported cross-currency trade with no stored rate at its booking
date) shows a dash instead of a guessed number. The history backfill
derives the missing legs once it has stored the rates for the booking dates
(see *Exchange Rates and Valuation*), and the
`mix portfolixir.backfill_settlement_legs` task does the same by hand.

**Booking one in the form** (issue #395). When the security's currency
differs from the currency of the chosen depot's cash account, the booking
drawer shows a block "Settlement in EUR" (named after the account's currency)
with two linked fields: the settlement amount in the account's currency and
the rate — account units per one unit of the security's currency. Typing one
derives the other, and the one typed last stays as typed: after the amount
from the broker statement, a changed quantity or price adjusts the rate, never
the amount; a note, a fee or a date changes neither. Both are prefilled from
the stored exchange rates on or before the booking date and say so — a
suggestion, the broker statement wins; with no stored rate the block says that
too and waits for the statement's figure. The suggested amount is worked out at
the unrounded rate and rounded once, to the cent (since Sprint 45, issue
#1608): 100,000 USD at 1.10 USD per euro is 90,909.09 EUR, while the rate field
shows six decimal places. The rate itself is not saved from its field: it
follows from the two amounts, as the note below the fields says. The price is
entered in the security's currency, fees and taxes in the account's. Choosing a depot whose account is in another currency empties the settlement
and suggests it in that currency, since an amount settled in euros is none in
pounds; the fees and taxes stay as typed, so check them against the statement.
Saved, the booking is in the security's currency, and its cash amount is
computed from the settlement, fees and taxes, so the form never produces a
booking the rule below refuses. A trade worth nothing (a free allotment at
price 0) books without a cash amount. Editing such a booking to a security in
the account's currency removes its settlement figures and lets the cash follow
the new quantity, price and fees. Before Sprint 15 the form booked such a trade
in the account's currency, reading the security's price as if it were in
euros.

**Correcting a trade priced in the security's currency** (issue #1698). The
drawer opens such a booking with both sides of its settlement, **Settlement
amount (EUR)** and **Settlement amount (USD)**, and its rate. A changed
quantity or price fills in both amounts at the booking's own rate, which the
note below them names, not at the exchange rate of the day. Changed back, the
stored amounts are back. Example: 10 shares at 200.00 USD, 1,818.18 EUR for
2,000.00 USD. Corrected to 5 shares, the drawer fills in 909.09 EUR and
1,000.00 USD at the rate 0.90909. It names beside each amount it changed the
stored one: *Stored: 1,818.18 EUR.* Where that is the statement's figure, type
it back.

Where the statement differs, type its figures over them, the quantity and the
price first:

- Euros you type stay, also when a figure changes next, and the rate follows
  them.
- Dollars you type move the rate, or the euros where you typed a rate. They are
  worked out anew from quantity × price as soon as one of the two changes, and
  the euros with them: 2,000.04 USD typed and then 5 shares gives 1,000.00 USD
  and 909.09 EUR. In a booking whose stored dollars miss its quantity × price,
  as the check *cash mismatch* lists one, they move the euros too: 5 shares at
  200.00 USD beside 2,000.00 USD and 1,818.18 EUR, put right with 1,000.00 USD,
  get 909.09 EUR.
- A rate you type moves the euros and stays; one that only puts right the rate
  stored beside right amounts is saved too. Emptied, it is the booking's own
  again, and euros you typed stay as they are.

The amount in USD must agree with quantity × price, within the rounding of the
statement's price and units, or the save is refused on that field. Accrued
interest of a bond stands under **Fees** or as a booking of its own, never
inside the amount in USD. Saving a
note alone changes no amount. A trade that stores its cash and its rate and
lacks a settlement amount (issue #1700) opens the same way: its settlement
amount is the cash before fees and taxes, and a changed quantity or price
follows the rate it stores. So does a trade booked at price 0 whose price you
correct. One that stores no rate, or 0, opens with the rate its amounts give,
and any save stores that rate. Where the stored cash misses the settlement, the
form names both: *Cash amount: 1,823.18 EUR. Stored: 1,900.00 EUR.* Another
depot, another security or an amount you type, also the same one again, saves
the first; a note or a date leaves the stored one. A security in another currency takes a new settlement, suggested as on
a new booking. A trade keeps the cash account it was paid from, and its
settlement that account's currency, when its depot is given another account
later.

Before this rule (ADR-0053) such a correction kept the euros of all 10 shares
and moved the rate; check the settlement of a trade whose quantity or price you
corrected in the drawer before. The data-quality check *cash mismatch* lists a
trade only when its three figures contradict each other.

**Correcting an imported trade across currencies.** The Portfolio Performance
import books a USD security bought from a EUR account in EUR, with the
settlement figures beside it. The drawer keeps such a booking in its currency
("Currency: EUR") and can move it to another EUR depot. A depot whose account
is in another currency is refused with the currencies the trade could be booked
in, because the price and the cash would become pounds or dollars unchanged:
delete the booking and record it on that depot with its statement's figures.

Beside the cash, **Amount (EUR)**, the drawer shows both sides of the
settlement: **Settlement amount (EUR)**, the trade before fees and taxes, and
**Settlement amount (USD)**, the same trade in the security's currency. A
changed quantity, price, fee, tax or type fills in all three with what the new
figures give at the booking's own rate, and a note names that rate. A changed
amount fills in the other two. Saving takes what the fields state, so enter
the statement's figures where they differ. Example: 10 shares at 181.818 EUR,
1,818.18 EUR for 2,000.00 USD. Corrected to 5 shares, the drawer fills in
909.09 EUR, 909.09 EUR and 1,000.00 USD. A save that leaves one of them empty
is refused on that field, and so is an amount that does not fit the figures.
A booking an older import stored without its cash shows an empty **Amount
(EUR)** beside the two; a changed figure fills in all three. A security in a
third currency, such as GBP, leaves **Settlement amount (GBP)** empty: the
stored amount is in USD, so enter the statement's figure.
Before this rule (issue #1669, ADR-0053) such a correction kept the money of
all 10 shares; the data-quality check *cash mismatch* lists those bookings.

**Correcting a trade stored without its legs** (issue #1335). An import made
before the history backfill could derive settlement legs may have stored a
buy or sell of a USD security, paid from a EUR account, in EUR with no
settlement figures. The drawer opens such a row in the currency it is stored
in: "Price (EUR)", no settlement block, "Currency: EUR", and a note that says
the booking has no figure in the security's currency yet. Saving corrects the
quantity, price, fees, taxes, date and note in EUR and never re-books the row
as USD. Where the backfill can derive the figure, the note names it:
**Fetch historical rates** under Accounts & depots → [*Exchange
rates*](/handbook/accounts-and-depots.html#exchange-rates-1620). Once the legs are
stored, the row opens like any other imported cross-currency trade
(ADR-0015, amendment of 2026-11-01).

**The cash and the settlement agree** (issue #395). A cross-currency buy
records the cash it moved (`gross_amount`, fees and taxes included) beside
the trade value in the account's currency (`settlement_amount`); a sell
records the cash it brought in, net of fees and taxes. Since Sprint 15 a
booking is refused when the two disagree by more than one cent — a buy's cash
must be the settlement plus fees and taxes, a sell's the settlement less
them — and the message names the amount the settlement implies. The check
runs when a booking is recorded and when an edit changes one of those amounts
or the kind; editing the note or the date of an older booking is never
refused because of it. To list older bookings that miss the rule — read-only,
nothing is changed — run this against the instance's database:

```bash
docker compose exec db psql -U portfolixir portfolixir_prod -c "
SELECT id, date, type, gross_amount, settlement_amount, fees, taxes
FROM transactions
WHERE type IN ('buy', 'sell')
  AND settlement_amount IS NOT NULL AND gross_amount IS NOT NULL
  AND abs(gross_amount - CASE type
        WHEN 'buy' THEN settlement_amount + coalesce(fees, 0) + coalesce(taxes, 0)
        ELSE settlement_amount - coalesce(fees, 0) - coalesce(taxes, 0)
      END) > 0.01
ORDER BY date, id;"
```

Correcting a listed booking is a decision about your own records: edit its
amounts on the transaction history or through the API.
