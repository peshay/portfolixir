---
layout: docs
title: Accounts and depots
description: "Look-up page of the Portfolixir handbook: Accounts and depots."
lang: en
lang_en: /handbook/accounts-and-depots.html
lang_de: /de/handbook/accounts-and-depots.html
kind: lookup
order: 5
---

## What you see here

Accounts & depots, in the menu's Maintenance group, is where your cash
accounts and depots live. One table shows one of them per row: each depot
with its linked cash account indented beneath it, the account's currency,
its balance with the date of its last booking, and its liquidity role —
Free cash, Credit line or Reserve. A cash account that no depot links to
has a row of its own. The Buckets column shows each row's buckets as
chips: the tags a view picks to narrow every figure to its accounts.

Add depot & account creates a depot and its cash account in one go, and
each row's ⋮ menu offers Rename, Merge into… and Delete. After the table,
Exchange rates says what is stored of each currency you use and fetches more,
and Merges lists every merge made so far. On a narrow screen each depot and its
cash account stack into a card.

{% include screenshot.html name="lookup-accounts-and-depots" alt="The Accounts & depots table: depots with their cash accounts indented beneath them, each with its currency, balance, liquidity role and bucket chips" caption="A cash account sits indented under the depot it is linked to." %}

## What you can do

- [Add a depot and its cash account](#accounts-and-depots)
- [Tag a depot or a cash account with buckets](/guides/buckets-and-views.html)
- [Set a cash account's balance to what the bank
  shows](/handbook/wealth.html#holdings-and-allocation)
- [Rename an account and keep its former name](#rename-merge-and-delete-adr-0050-4-7-8-10)
- [Merge two accounts that are really one, or delete an unused one](#rename-merge-and-delete-adr-0050-4-7-8-10)
- [Fetch today's exchange rates, or the historical ones](#exchange-rates-1620)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Accounts and Depots

The bookkeeping entities are cash accounts and depots:

- cash account: tracks available liquidity context
- depot/account: stores security positions linked to that cash account

The **Accounts & depots** page (Maintenance group) shows both in **one
table, one entity per row**: each depot renders as a row with its linked
cash account indented directly beneath it, carrying the account currency and
the labeled per-account **liquidity role** selector (free cash, credit line,
reserve); a cash account no depot links to gets its own row. A cash account
shared by several depots carries its controls under its first depot only —
later rows read *shared — managed above*. Wherever the table does not fit
its column — on a phone, on a tablet, or in a narrow window with the sidebar
open — each depot and its cash account stack into a card, so no column is
cut off (#1145); the balance and *Set balance* stay on one line each.

Account names are unique within a portfolio, not across portfolios: after a
file is imported into two portfolios, both may hold a "Coupon-Cash" and a
"Coupon-Depot". Where another portfolio has an account of the same kind and
the same name, the account shows its portfolio's name after its own, in a
smaller muted font — on this page, in the transaction history's account
chips, in the booking drawer's depot and cash account lists ("Coupon-Depot ·
Anleihen (Coupon-Cash)") and in the section **Cash accounts** of a
dashboard. An account whose name
no other portfolio uses stays bare (#1333).

**Bucket chips (#559).** Each row shows its bucket memberships as chips —
the exclusive **scope** bucket as a filled chip, free **tags** as outline
chips, tinted with the bucket's color when one is set. When a depot and its
cash account carry the same buckets, the pair shows **one merged chip group**
spanning both rows. Since issue #806 every group states its **scope** as a
sub-line under the chips — *applies to depot and cash account*, *applies to
the depot*, *applies to the cash account* — so a cell can be read without
touching it, and an empty set reads as the words *no bucket* rather than as a
blank cell. The **Buckets** column head carries an ⓘ that says what a
bucket is — a tag on depots and cash accounts that a view picks to narrow
every figure to its accounts — and wherever the table shows as cards (see
above), where the head is hidden, each chip group opens with the word
**Buckets** and the same ⓘ beside it (issues #1090, #1162). **Tag
separately** moved out of the cell into the row's **kebab menu**, which
splits the group so each side can be tagged on its own
(differing sets always render split). At most four chips are shown per group — further chips
collapse into a **+2 more** control; pressing it expands the cell in place to
show every bucket, and **Show fewer** collapses it again. The picker carries
the full set as well. Long names
(for example a long bucket tag set at an import) are truncated; hovering a
chip reveals the full name. The chips are the grouping UI: the **+**
affordance opens a
small picker popover with the remaining buckets plus an inline **New tag**
field that creates and assigns a tag in one step, and the **×** on a chip
removes that membership. On a touch screen the **×** and the **+** are
44-pixel targets (#1085). Edits on a merged group apply to the depot and the
cash account together: the one bucket is added to, or taken from, the set each
of the two stores at that moment, or neither changes. A bucket your agent put
on one of them since the page was drawn stays there, and the two groups then
show apart (since Sprint 45, issue #1694). Every change is written through the
audit-journaled bucket context; trying to add a second scope bucket is rejected with an
inline message, because the scope dimension stays exclusive (ADR-0024).

**One creation dialog (#491).** The **Add depot & account** button opens a
modal that creates a depot together with its linked cash account in one flow
— or a cash account alone, or a depot linked to an existing account. The
dialog optionally applies **initial buckets**: check existing buckets and/or
type one new tag, and every record the dialog creates starts out with that
membership.

**No portfolio decision is required anywhere** (ADR-0024): grouping happens
exclusively through buckets and views. When a depot or cash account is
created — in the dialog or over the API/MCP — its internal binding resolves
to one deterministic default portfolio (the earliest record, or a freshly
created "Default"), without asking.

**Currency and binding freeze once referenced** (ADR-0050 §11). A cash
account's currency, and its internal portfolio binding, freeze once a
transaction references the account through either leg or a depot links to
it; a depot's binding freezes once a transaction references it. A change is
refused with a field error that counts the references and writes nothing —
booked history is never re-denominated or moved. Name, notes and liquidity
role stay editable. The API never moves an account or a depot to another
portfolio at all.

**Names and former names** (ADR-0050 §4). Two cash accounts never share a
name, and neither do two depots: a name another account of the kind carries,
as its name or as one of its former names, is refused when an account is
created or renamed, because a Portfolio Performance import that names it
already books to that account. A renamed account keeps its previous name as a
**former name**, so an export that still names the old account books onto the
renamed one; renaming back to a former name takes it back. While another
account of the kind still carries the old name as its name, the old name is
not kept, and an import naming it books to that other account. Accounts that
already shared a name before this rule stay as they are; renaming one of them
ends the ambiguity. The former names are listed on the API and MCP payloads
(`former_names`) and can be removed there; an import that still names a
removed name then creates a new account. On this page both live in the row
menu, see *Rename, merge and delete* below.

For worked examples — a household split, strategy views with their own target
plans, translating Portfolio Performance habits, and excluding a position from
steering — see the [Buckets & Views Guide](/guides/buckets-and-views.html).

#### Rename, merge and delete (ADR-0050 §4, §7, §8, §10)

Every row — a depot, the cash account under it, a cash account on its own —
has its own **⋮** menu, named for its row (*Actions for Savings*): **Rename**,
**Tag separately** (on a depot tagged together with its cash account),
**Merge into…** and **Delete**, in that order. On a narrow screen the menu
opens as a sheet from the bottom and names its row at the top.

**Rename** changes the name only; currency and portfolio binding freeze as
described above, and role and buckets stay in the row. Before you save, the
dialog says what happens to the current name: it stays a **former name** of
the account, so an import that still names it keeps booking here — or, while
another account of the kind is still called that, it is not kept, and such an
import books to that other account. A name another account answers to, as its
name or as a former name, is refused at the field together with the account
that holds it, and nothing is written. The row changing is the confirmation.

The same dialog lists the account's **former names**; a name that arrived with
a merge says on which day. **Remove** takes one away after a confirmation
that says what it costs: *An import that still names 'Savings 2019' will then
create a new account.* Under the account's name the row shows the newest
former name (*former: …*) and, on an account others were merged into, the
newest merge (*merged from Savings (old) · date*), each with *+N* when there
are more. The date of the merge is a link to its entry in **Merges** at the
end of the page.

**Merge into…** joins two accounts that are really one — typically an
account an import created a second time under another name. The account you
merge (the source) goes away; the account you pick (the target) keeps
everything. It takes two steps in one dialog:

1. **Target.** The source is named with its currency, liquidity role,
   buckets, bookings and balance, and every other account of the kind is
   listed. Only an account with the same currency, the same liquidity role
   and the same buckets can be picked — for a depot, the same default
   buckets. The others are listed under *Not selectable*, each with its
   reason, so it is clear what to align first. Two accounts of the same
   name are told apart the way the import tells them apart: a cash account
   by its linked depots ("· at Depot 1"), a depot by its cash account
   ("· with Giro").
2. **Preview.** Nothing is written yet. For cash accounts the preview shows
   both balances and their sum, each as the page shows it (a booking dated
   after today is in none of them until its date, issue #1689), the bookings
   that move, the transfers
   between the two that are dropped (they cancel out once the two are one),
   the linked depots that move, and the set balances that are adjusted —
   each with its date and its value afterwards — or dropped. A dropped
   transfer that had cost a fee or a tax is listed with both, for cash
   accounts and depots alike, and their sum stands below: they leave the
   section *Costs* of the dashboard Cash flow with the transfer, and nothing is booked in their place
   (since Sprint 45, issue #1506). No balance changes by them, since a
   transfer moves its amount alone. For depots the preview shows each
   affected position's quantity, average cost and *Realized
   (moving avg.)* — the depot's result by moving average — before and after,
   and a split whose rounding differs once both histories are combined.
   These figures fold every booking of the security in every depot of the
   portfolio, as the section **Positions** does (since Sprint 35, issue
   #1511): shares
   transferred in from a third depot carry the cost they had there, where
   they used to stand at a cost of 0, and a booking dated after today is not
   in the figure until its date. The realized result reads a dash where a
   sale took out more shares than the depot then held, or shares a transfer
   had brought in that the sending depot did not hold (a transfer dated before
   the buy, say), since those shares have no purchase cost. Every other depot whose position the
   merge changes is listed as well, *security in depot* with its quantity
   and average cost before and after: shares a third depot received by a
   transfer from either depot carry that depot's average cost, which the
   merge restates, and removing a duplicate transfer changes the third
   depot's holding. A booking of such a security changed in
   any depot while the preview is open stops the merge, as a change to the
   two accounts does (below). The
   realized gains by FIFO (the section *Trades*, a security's Trades tab) do not
   change unless equal bookings are removed as duplicates, which takes them out
   of the queue: their queue belongs to the security, not the depot. **Bookings that are equal in both accounts** —
   same day, same kind, same amounts, typically one import that landed twice
   — are listed with two choices, *remove as duplicates* or *keep both*,
   each with the balance it leads to (for cash accounts); *remove as
   duplicates* also names what it changes outside the two, such as another
   account's balance or a position's quantity. A position's change is the
   one the holdings will show (since Sprint 35, issue #1512), through the
   portfolio's splits: removing a buy of 3 shares booked before a 2:1 split
   changes the position by -6 shares, not -3, and one dated after today
   changes nothing today, so it is not listed. Neither is preselected, and
   the **Merge into …** button stays disabled, with the reason beside it,
   until you choose. For every merge — depots, cash accounts and
   securities — the section
   **External flows — with “remove as duplicates”** follows the choice: one
   row per external flow of the time-weighted return that removing the
   duplicates drops or moves, with its date, its effect, the booking, where
   it sits, the units and the amount with what it is valued at. A removed
   inbound or outbound delivery *is removed* (at the booked price, or at the
   day's price without one); a transfer, buy or sell with exactly one leg in
   a view *is removed at the view boundary* of that view (at the booked
   value, or at the day's price for a transfer); the cash a later set balance
   takes in reads *absorbed by the set balance*. The ⓘ beside the heading
   explains each and why the preview lists the flows rather than a
   recomputed return; on a phone each flow is a two-line row. When nothing
   moves, one line says so: *External flows: none is removed or moved; the
   return reads the same flows.* The API serves the same list as
   `flow_changes` with its `flow_basis`. For cash accounts a removed
   deposit or removal *is removed*, named with its cash account, and, by
   the same rule as the other merges (since Sprint 35, issue #1522), a
   removed buy, sell or cash transfer with exactly one leg in a view *is
   removed at the view boundary* of that view.

Confirming applies exactly the plan the preview showed: the bookings, the
linked depots and the adjusted set balances move to the target, the source's
names become former names of the target — so the next import under the old
name books onto the target — and the source is deleted. The result is
reported above the table (*Merged Savings (old) into Savings: 151 bookings
moved, 2 removed.*). If either account changed while the preview was open,
nothing is merged: the dialog shows the new preview, says what changed, and
asks for the choice again. A merge that cannot keep every position in its
views — two depots holding one security in different buckets, say — is
refused in the preview with the reason and the remedy; **Check again**
re-reads it after you have aligned the two. So is a cash merge that would
have to store a set balance with more decimal places than an amount holds —
a buy or sell booked without its amount, whose cash is quantity × price, can
cause it — or with more than 14 digits before the decimal point, because the
two balances add up, and one whose set balance still carries an import hash
from before the import-hash check: the dialog names each set balance, and
each booking whose fraction it would take in, by account, date and number,
and says what to change. There is no unmerge; the merge
record and the audit journal show what a merge did, and **Merges** below
lists every merge.

**Delete** removes an account only when nothing references it — no booking,
and for a cash account no linked depot — and asks once, naming the account.
An account with bookings is not deleted: *Cannot delete* says what it still
has and offers **Merge into…** instead, which is how an account with history
goes away. A delete that meets a change made at the same moment deletes
nothing and says so; try again.

#### Exchange rates (#1620)

**Exchange rates** has one row for each currency of an account, a booking or a
booked security; the euro has none, since every rate is stored against it, and
prices in pence read the pound's. A row names the **newest day** a rate is
stored for, that rate, and the day the stored rates **begin**. Where a booking
is older than that day, the row also names the **first booking**: figures that
convert at a booking's own day leave it out until the historical rates are
there. A currency nothing is stored for reads *no rate stored*.

Two buttons fetch more; each says while it runs, and then how many rates came
and when, or that the provider did not answer, in which case nothing is stored:

- **Fetch today's rates** asks for the newest day. They also arrive twice a day
  by themselves, unless background fetches are off.
- **Fetch historical rates** asks once for every day the ECB has published
  since 1999. An imported buy or sell that lacks its settlement gets it from
  them. After an import that needs them the instance fetches them by itself;
  while it does, the button says so instead of asking a second time. A day or a
  currency the ECB did not publish stays without a rate.

A widget that leaves something out for want of a rate names what it leaves out
and leads here (*Fetch exchange rates →*, `/portfolios#exchange-rates`).

Your agent reads the same rows as `coverage` of `GET /api/v1/exchange_rates`
(MCP `portfolixir.exchange_rates.list`) and fetches with
`POST /api/v1/exchange_rates/sync`, `scope=latest` or `scope=history`. How a
rate is used is described under
[Exchange rates and valuation](/handbook/exchange-rates.html).

#### Merges (ADR-0050 §12)

After the exchange rates, **Merges** lists every merge
this instance recorded — of cash accounts, of depots and of securities —
newest first. The list starts collapsed under a line that counts it
(*5 entries · latest 2026-09-30*); with more than a hundred merges it says
*the newest 100*. Each row reads:

- the **date** and the **kind** (cash account, depot or security);
- **source → target**: the source in grey, because it no longer exists — its
  name lives on as a former name of the target — and the target as a link to
  its row on this page, or to the security's page. A target that a later
  merge took away reads *now in …* with a link to where the bookings live
  today; a target deleted since reads *a depot (cash account, security)
  deleted since*;
- the **result** in the words the confirmation used (*142 bookings moved,
  6 removed*; for a security also the duplicates removed, the splits
  collapsed with the target's, the quotes added and the settings dropped).
  It opens into one line per table the merge
  changed — bookings moved and removed, each removal with its reason
  (*duplicate removed*, *internal transfer dropped*, *same-day set balance
  dropped*, *split collapsed*), the fees and taxes that left the costs with
  dropped transfers (*not recorded* for a merge older than Sprint 45), set
  balances, former names, quotes,
  classifications, position buckets and the like — then the choice you made
  for equal bookings and, for a security, the ISIN where the source
  carried one (#1067), and the check the merge
  passed (*Balance confirmed on 211 days*; *nothing to check* for a merge
  whose source moved nothing, whatever its kind);
- **by**: *Operator* for a merge made on these pages, *Agent* for one an API
  or MCP token made.

{% include screenshot.html name="merges" alt="The Merges list opened: six merges of depots, cash accounts and a security, a target deleted since and a target now in a later merge's survivor, and a security merge's result opened into its bookings, ISIN, choice and check" width="1220" height="569" %}

*Merges on the synthetic demo dataset.*

The date in a survivor's *merged from … · date* line, and in a security's
*merged on … from …* basis line, opens the list at that merge's result; a
merge older than the newest 100 is said to be past the list. The
list is read-only: there is no unmerge, and nothing in it writes. With no
merge yet, it says where one starts — **Merge into…** in the row menu of
every account, depot and security. On a phone each merge is two lines,
*source → target* over *date · kind · by*, with the result beneath.

Your agent reads the same records with `GET /api/v1/merges` (MCP
`portfolixir.merges.list`), including the removed bookings per reason.

#### Portfolio records (compatibility)

Portfolios remain in the schema, the JSON API, and the import path as
**internal compatibility records** only. The **Accounts & depots** page in the
Maintenance group carries a collapsed, read-only **Portfolio records
(compatibility)** panel listing every record — name, base currency, creation
date, source (UI, API, Import, or Seeded, derived from the audit journal) and
the count of bound depots and cash accounts — so records created over the
API/MCP can never become invisible. There is no create or edit UI; the API
write endpoints are deprecated (see
[API and MCP](/integration/api-and-mcp.html)) and a follow-up story merges the
records into buckets and views after two releases without external portfolio
writes.
