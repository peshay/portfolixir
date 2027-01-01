---
layout: docs
title: Securities and quotes
description: "Look-up page of the Portfolixir handbook: Securities and quotes."
lang: en
lang_en: /handbook/securities.html
lang_de: /de/handbook/securities.html
kind: lookup
order: 4
---

## What you see here

Securities, under Discover in the menu, is the catalogue of every security
you track. The list shows each one with its identifiers, its asset class
and its latest price. The chips above it narrow the list — Held, Not held,
Unclassified, Stale quote, No price, Missing FX and Currency mismatch, then
one chip per currency and per asset class in use — and More filters holds
the rest. The + button adds a new security, and Sync prices fetches the
latest quotes.

A click on a row opens the security below the list. It opens on Overview:
the latest price, the day change, the one-year price return, the quantity
you hold, the position's value and its unrealised result. Its other tabs
are Chart, Transactions, Trades, Quotes, Holdings, Classifications,
Research, News, Predictions and Dates.

{% include screenshot.html name="lookup-securities" alt="The securities list with its filter chips, and below it one security open on its Overview tab with its six figures and a small price chart" caption="The chips above the list narrow it; a row opens its security underneath." %}

## What you can do

- [Search for a security and add it](#quote-history)
- [Import your securities from Portfolio Performance](/guides/first-import.html)
- [Filter the list by holding, currency, asset class or data quality](#deep-linkable-filters)
- [Find securities without an asset class and set one](#finding-and-fixing-unclassified-securities)
- [Read the price chart with your buys, sells and cost basis](#security-detail-chart)
- [Record a stock split](#security-detail-chart)
- [Merge a security that was created twice](#merging-a-duplicate-security-adr-0050-9)
- [Keep a research log for a security](#research-tab-the-security-research-log)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Securities

Each security is a first-class object with stable identity fields and market metadata.
They are the basis for all transaction and holdings calculations.

#### Asset class inference

Every security has an **asset class**. A class stored on the security always
wins: `Security.effective_asset_class/1` returns it as it is. Only a security
with no stored class gets one inferred, when it is read, from its **name** and,
for crypto, its **ticker**. The ISIN is not one of the signals: the structure
of an ISIN alone does not say what kind of instrument it is (#408), so the
inference ignores it except in the last rule below. The rules run in this
order, and the first that matches decides:

1. **government_bond** — the name says it is a sovereign bond: Bundesrepublik,
   Bundesanleihe, Bundesobligation, Bundesschatz, Staatsanleihe, Treasury
   Note, Treasury Bond, Treasury Bill, Government Bond, Sovereign Bond,
   "Republic of", "Kingdom of", or "Anleihe" at the start followed by a
   country (Australien, Belgien, Deutschland, Frankreich, Italien, Kanada,
   Niederlande, Norwegen, Österreich, Singapur, Spanien, USA, Vereinigte
   Staaten, United States).
2. **etf** — the name carries ETF, UCITS ETF, U.ETF, UETF, ETC, ETN or ETP as
   a word.
3. **crypto** — the whole name is a known coin (Bitcoin, Ethereum, Ether,
   Solana, Cardano, Polkadot, Litecoin, Chainlink, Ripple, XRP, Dogecoin,
   Avalanche, Tron), or the ticker is a known symbol (BTC, ETH, SOL, ADA,
   DOT, LTC, LINK, XRP, DOGE, AVAX, TRX), alone or with a currency after a
   dash or a dot (`BTC-EUR`).
4. **commodity** — a physically backed precious-metal product (EUWAX Gold,
   Xetra-Gold, Physical Gold, Physical Silver, Physical Platinum, Physical
   Palladium, Gold Bullion), or a name that is only a metal: Gold, Silber,
   Silver, Platin or Platinum. A company with a metal in its name ("Muster
   Gold Corp") is not matched here and goes on to the equity rule.
5. A **structured or leverage product**, as its own class. These come before
   equity because their names often carry an issuer's legal form as well:
   - **knock_out** — Turbo, alone or with one letter after it (TurboC,
     TurboP), Knock-Out, KO, Mini Future, O.End, Open End Turbo, WAVE,
     Unlimited Turbo;
   - **discount_certificate** — DiscC, DiscP, Discount-Zertifikat, Discount
     Cap;
   - **warrant** — Optionsschein, Warrant;
   - **factor_certificate** — Faktor;
   - **reverse_convertible** — Aktienanleihe, Reverse Convertible;
   - **bonus_certificate** — Bonus-Zertifikat, Bonus Cap;
   - **express_certificate** — Express-Zertifikat;
   - and last, a bare Call or Put, which brokers use as shorthand for a
     warrant, so it is a **warrant** too ("Turbo Call" stays a knock-out).

   There is no generic derivative class: a certificate that matches none of
   these words (an index certificate, say) stays unclassified.
6. **bond** (#1127) — the name says it is a bond: Anleihe,
   Schuldverschreibung or Pfandbrief, also as the last part of a compound
   (Unternehmensanleihe, Inhaberschuldverschreibung, Hypothekenpfandbrief,
   but not Anleihenfonds), or Notes, Obligation or Obligationen as a word —
   **and** no structured-product word (rule 7's exclusions; a certificate is
   legally a Schuldverschreibung too). It comes before equity because a
   bond's name often carries its issuer's legal form ("Muster SE Anleihe
   2030"). "Bond" is not one of the words, because company names use it,
   and neither is a bare coupon and year ("Muster AG 4,10% 2028/2033"),
   which shares and funds carry too; Aktienanleihe, Bundesanleihe and a
   name with an ETF token are decided by the rules above.
7. **equity** — the name carries a share or legal-form marker — Registered
   Shares, Reg. Shares, Registered Part. Shares, Inhaber-Aktien,
   Namens-Aktien, Vorzugsaktien, Actions, Aandelen, Common Stock, Inc., Corp.,
   Corporation, Company, Co., Ltd., AG, SE, PLC, S.p.A., S.A. or SA, S.A.S. or
   SAS, SA/NV,
   Aktiengesellschaft, A/S, ASA, KGaA, Azioni, Acciones, Aktier — or a
   depositary-receipt marker (ADR, Sp.ADR, GDR, Depos. Receipts) or INH.ON,
   **and** no structured-product word (Turbo, Disc, Discount, Call, Put,
   Optionsschein, Zertifikat, O.End, Em.-u.Handelsg.mbH).
8. **fund** — the name carries a fund issuer (iShares, Vanguard, Lyxor,
   Amundi, AIS-AM, Xtrackers, SPDR, Invesco, WisdomTree, VanEck, Fidelity,
   Deka) and none of the rules above matched; a name that also carries a
   legal form is equity by rule 7, which runs first.
9. **equity, from the logo** (#408) — a security none of the rules resolved
   that has an ISIN **and** a stored company logo is read as equity: the logo
   lookup already decided it is a company, and the ISIN marks a listed
   instrument.
10. Otherwise the security has no class: it is unclassified.

The rules ignore case, and most of them match whole words. Since issue
#1078 that includes the legal forms "S.A.", "SA", "S.A.S.", "SAS",
"Actions" and "Aandelen", so a name that merely contains the letters "sa",
"actions" or "aandelen" ("Global Transactions Group", "Muster
Aandelenfonds") is not read as equity; and the short exclusion words
(Turbo, Disc, Discount, Call or Calls, Put or Puts, O.End,
Em.-u.Handelsg.mbH), so a company whose name merely contains "put" or
"disc" ("Muster Computer Corp") is read as equity. Some markers still match
as written, even inside a longer token: the equity markers Registered
Shares, Reg. Shares, Registered Part. Shares, Inhaber-Aktien,
Namens-Aktien, Vorzugsaktien, Common Stock, S.p.A., SA/NV and Depos.
Receipts, and the exclusions Optionsschein and Zertifikat, so an
"Indexzertifikat" or "Optionsscheine" stays excluded. A shorthand that
fuses a product word into another, such as "TurboCall" or "CallOS", is not
recognised: such a name is read by its other words, and a legal form in it
makes it equity. Setting the class by hand settles any case the rules get
wrong.

**When a class is stored.** The class is not only inferred at read time. Each
create or update of a security's master data — in the app, over the API or
MCP, or by an import — stores the class rules 1–8 give when no class is stored
yet (the logo rule runs at read time only), and saving a security's form
stores the class the form shows, inferred or not. A stored class, whoever
stored it, is returned as it is, so a later improvement to a rule does **not**
reach that security. An improved rule reaches only the securities that store
no class: those no name rule matched at their last write (the logo rule may
still resolve them when they are read), and those reset to automatic with
**Unassign** on the built-in asset-class tree (Classifications), which clears
the stored class without inferring one.

##### Finding and fixing unclassified securities

A search or filter combination that matches nothing shows a *no matches*
state naming the query or the active filters, with the controls still
visible; the "no securities yet" onboarding hint appears only when the
database holds no securities at all.

The securities list accepts an **"is unclassified"** filter on the asset-class
column (`operator: :is_nil`), the same condition as the **Unclassified** chip:
it matches every security with **no stored class**, whether or not a rule
infers one, because an inferred class is a guess and not a stated fact
(#700). Such a row shows its inferred class, marked as derived (≈), or nothing
when no rule fired, and either way an inline **quick-assign** dropdown, so the
class can be set directly from the list without opening the security detail
page. A row with a stored class shows it as a plain badge.

A stored class is a permanent override: once set it is returned by
`effective_asset_class` regardless of what the heuristics would produce, so the
quick-assign choice survives any future heuristic changes.

#### Deep-linkable filters

The securities list's filter state lives in the URL, so any filtered view can
be bookmarked or linked to:

- `?q=…` — the search query.
- `?holding=held|not_held` — the holding status (the *Held* / *Not held*
  chips).
- `?filter[]=column:operator[:value]` — one or more column filters, e.g.
  `?filter[]=asset_class:is_nil` (unclassified securities) or
  `?filter[]=currency_code:eq:USD`. Operators match the filter popover's
  set; unknown columns or operators are dropped.
- `?cur[]=EUR&cur[]=USD` — the currency chips; several compose as
  either/or.
- `?class[]=etf` — the asset-class chips, keyed on the **effective** class
  (stored or inferred), so they select what the list displays.
- `?since=<ISO8601>` — the **Changed since** cut (see below); the *Today /
  7 days / 30 days* chips write a concrete ISO date here, so the link keeps
  meaning what it meant when it was shared.
- `?dq=stale_quote|missing_quote|missing_logo|missing_fx|two_scales|implausible_quote|currency_mismatch|asset_class_outside_set`
  — the data-quality shortcut filters: no quote in the last 7 days
  (including none at all); no quote at all; no stored logo; *Missing FX*
  (issue #717): priced, but with no stored rate from its currency to the
  base currency, so storing the rate empties the set; *Priced on two
  scales* (issue #1068): the bonds the two-scales guard names, in either
  direction (see *Bonds* below), the list the Overview's two-scales count
  opens; and *Quote does not match bookings* (issue #1101): the
  securities, held or not, whose stored quotes contradict their own
  bookings (see *A
  quote that does not match the bookings* under Quotes and Charts), the
  list the Overview's count of them opens; and *Currency mismatch* (issue
  #1415): the securities whose quote provider stated another currency than
  their own at the sync that stored it (see *An answer in another currency
  is refused* under Quotes and Charts), the list the Overview's count of
  them opens. The first
  three, and *Currency mismatch*, leave a benchmark and a retired security
  alone: a sold-out or delisted security you retire leaves them, and the
  Overview's catalogue counts drop with it; reactivated, it is back in those it
  matches. *Currency mismatch* keeps a retired security you still hold, as
  *Quote does not match bookings* does: its value in the total is as wrong
  as before. *Asset class outside the set* (issue #1494) lists the
  securities whose stored asset class is none of the classes: the key of a
  group of the asset-class tree (*Leverage products*, *Investment
  products*) that a move stored before such a move was refused (see
  *Classifications* below), or any other code. The asset-class allocation
  files such a security under no class. The list says so above its rows,
  with the remedy: set each one's class yourself, under **Edit** or by a
  move in the *Asset class* tree; nothing is changed automatically. It
  keeps a benchmark and a retired security, and the Overview's count of the
  held ones opens it. The same
  conditions can be picked in the filter control under **Data quality** —
  the dashboard link is a shortcut to them, not the only way in. The
  Overview's counts open each list with `holding=held` (the *Held* chip),
  and its "(n in the catalog)" opens it without (issue #1417). The agent
  asks for the identical sets over
  `GET /api/v1/securities?data_quality=…` and the `portfolixir.securities.list`
  tool; all of them are one definition, so a count of N always addresses a list
  of N.

**The common filters are one-tap chips** (issue #717): a fixed, named row
above the table — *Held · Not held · Unclassified · Stale quote · No price ·
Missing FX · Currency mismatch*, then one chip per currency and per asset
class in use. Chips
are toggles; different families combine as AND, several chips within the
currency or class family combine as either/or. Two of them encode a
deliberate distinction: **Unclassified** is keyed on the *stored* class (a
row whose class is merely inferred still counts as unclassified, because an
inference is a guess, not a stated fact), while the **asset-class chips**
are keyed on the *effective* class, so they select exactly what the list
displays. The generic column/operator/value builder is demoted behind
**More filters** at the end of the row; it still expresses everything it
could before, and it carries a count whenever it holds conditions the chips
cannot express — a demoted control never hides active state.

Searching, toggling a chip, or applying a filter updates the URL in place,
and selecting a security keeps the active filters. The Overview data-quality
line links here with the matching filter pre-applied.

**Changed since** (issue #731) answers "what moved lately?" from the same cut
the agent polls with: the chips narrow the list to securities created or
changed strictly after the cut, judged by the record's change instant. The
page states the property that makes such a delta honest — **deletions are not
shown**; clear the filter for the complete list. The URL parameter is the
API's `?since=` with the same accepted forms, so an agent's link opens
exactly the slice it read; an unparseable value degrades to the unfiltered
list rather than silently narrowing it.

**On the phone** (issue #799, UX-DR27; issue #800): under 560 px the table
gives way to two-line rows — the name over its ticker, ISIN and asset class
(the assign-class control where the class is missing), the latest price over
the day change on the right, the stale marker under the price, "no price"
where nothing prices the row — so nothing scrolls sideways; the row still
opens the detail, its kebab still opens the row menu, and the column picker
keeps its meaning above 560 px. The chip families move behind one
**Filter (n)** control that carries the count of active chips and opens a
bottom sheet — a dialog with the families stacked under their names, the
More-filters builder, **Reset** and **Done**; a chip in the sheet applies at
once, exactly as in the row.

**A row whose security went elsewhere.** When the agent, the API or another
tab deleted or merged a security after the list loaded, a row action on its
row, or an asset class picked in it, reloads the list instead of doing
nothing, closes a detail pane open on it, and says why the row went: "“…” was
deleted meanwhile; the list is reloaded." or "“…” was merged into … meanwhile;
the list is reloaded.", the security that now carries the history linked. A
picked class is not carried over to that security. The note is brought to the
top of the window and takes the keyboard focus, since the menu or the select
that had it went with the row. The new-security dialog answers the same way
(issue #1072): when the security its search matched ("This security already
exists") was deleted or merged away before **Merge online fields** or **Update
existing** was pressed, the dialog closes, the list reloads, and the same note
names the match.

#### Classification columns

Next to the attribute and price columns, the securities list's column picker
offers one entry per classification tree **and level** — custom trees and the
built-in asset-class and currency trees alike, matching Portfolio
Performance's classification columns. An enabled column shows each security's
assigned category on that level: a security assigned to a deeper category
shows its ancestor on the chosen level, one assigned above the level (or not
assigned at all) stays blank. Classification columns sort like any other
column, with unassigned securities always last, and persist in the browser
together with the rest of the column choice. They are display columns only —
filters stay on the attribute columns.

##### Letter-spaced names from Portfolio Performance

Portfolio Performance sometimes exports names with a space between every
character — e.g. `I b e r d r o l a S . A . A c c i o n e s`. The JSON
parser detects this pattern (every whitespace-separated token is a single
character, minimum four tokens) and collapses the tokens before heuristics
run, so legal-form suffixes are reliably detected even from such exports. A
name with a longer word in it stays as the file writes it, however many
initials and signs it holds: `V + S AG` keeps its spaces and is read as an
equity by its `AG`.

An earlier version collapsed such a name too, when more than half of its
tokens were single characters, so a JSON import may have stored `V + S AG` as
`V+SAG`. Nothing renames it by itself; rename it on the security. Every
import treats the two forms as one name, so neither the old name nor the
corrected one makes it book anything twice or create a second security. Where
a CSV and a JSON import left one security under each form, merge one into the
other (see
[Merging a duplicate security](#merging-a-duplicate-security-adr-0050-9)).

#### ISIN changes (former-ISIN aliases)

When a corporate action gives a security a new ISIN (a merger rename, a
re-domiciliation), record the change instead of editing the ISIN in place:
`POST /api/v1/securities/:security_id/isin-change` (or the
`portfolixir.securities.isin_change` MCP tool) moves the current ISIN into a
journaled **former-ISIN alias** and writes the new ISIN onto the same
security. Imports then keep matching in both directions: an old export still
carrying the former ISIN resolves through the alias, and a new export with
the new ISIN resolves through the current ISIN — no duplicate security, no
duplicate bookings (the import marks such rows as "matched via former ISIN").
Aliases are correctable: they are listed on the security detail
(`GET /api/v1/securities/:id`) and can be deleted (journaled) when recorded
by mistake. A plain rename needs no ISIN change — it is just a name edit.
The new ISIN must be a valid ISIN, check digit included, and so must an ISIN,
a WKN (six letters or digits) or a ticker (printable ASCII) edited on an
existing security: a lookalike never replaces the identifier your exports
carry. A security's name is stored without invisible format characters.

#### Merging a duplicate security (ADR-0050 §9)

When one instrument exists twice — an export carrying a newer ISIN was
imported before the ISIN change was recorded and created a second copy with
a second copy of the history, or a security created by hand was created again
by the next import — merge the duplicate into the security you keep:
**Merge into…** in the duplicate's row menu on the securities page, or the
same button in the *Cannot delete* dialog when bookings, quotes or events are
what block the delete. That dialog counts what still references the security
("“…” still has 12 bookings, 840 quotes and 3 research entries.") and says
why its way out is what it is: research entries are never removed and no
merge carries them, so a security with research entries is retired instead.
Your agent has the same merge
(`GET /api/v1/securities/:id/merge_preview` and
`POST /api/v1/securities/:id/merge`, or the
`portfolixir.securities.merge_preview` and `portfolixir.securities.merge` MCP
tools), and both read the same preview.

The preview shows everything the merge does before anything is written: each
depot's position of both securities before and after, counted as the section
**Positions** counts it (since Sprint 35, issue #1584: a booking dated after
today
is not in the figure until its date), the realized gains
(FIFO) per close year and the cost still open, before and after, the
bookings that appear on both (you decide whether they are duplicates —
nothing is preselected), the splits that coincide, the quotes, the
classification and plan rows, the calendar events and the identifiers. What
the merge does:

- **Bookings** move onto the security you keep, in every depot; a booking you
  confirm as a duplicate is deleted, and a split both carry on the same day is
  kept once. Every day's quantity in every depot is checked against both
  histories.
- **Realized gains** are matched first-in, first-out over one queue per
  security, across every depot. Once the two securities are one, a sale can
  close the other's older lot, so the realized gains of a close year, and
  the cost still open, can change; the preview's *Realized gains (FIFO)*
  block states them per close year, or says in one line that no realized
  amount and no open cost moves (which lot a sale closes, and with it
  holding periods and annualized returns, may still change).
- **External flows**: removing equal bookings as duplicates can drop a flow
  the time-weighted return reads, and the preview lists it under *External
  flows — with “remove as duplicates”*, exactly as for depots (below).
- **Quotes** fill the gaps of the security you keep; on a day both have a
  quote, the kept security's wins. A close you typed by hand that would be
  dropped this way is listed first. The dropped closes stay in the merge
  record.
- **Classification and plans**: an assignment moves where the kept security
  has none in that classification, otherwise the kept one's stays; a
  position target moves, unless the plan already has one for the kept
  security or it would no longer sit under the kept security's category —
  then it is removed, and the preview says why.
- **Events** move; two of the same kind on the same day are listed as a
  possible duplicate for you to clean up.
- **Identifiers**: when both carry an ISIN you choose, without a default,
  which one the kept security answers to — keep its own (the duplicate's ISIN
  becomes a former ISIN) or take the duplicate's (its own becomes the former
  ISIN; this repairs the duplicate an export with the newer ISIN created
  before the change was recorded), optionally with the day the ISIN changed. A WKN, ticker or quote feed the kept security
  lacks is taken over — unless it breaks the rule a changed identifier must
  meet (a WKN of six letters or digits, a ticker of plain ASCII characters),
  which the master data then show as not adopted; its name, asset class and
  logo stay. The currency the duplicate's quote provider stated (see *An
  answer in another currency is refused*) goes with its quotes onto a kept
  security that has none, so a currency mismatch is not lost in the merge;
  the master data show it whenever it differs from the kept security's
  currency or from the one its own provider stated, which it keeps.

**In the dialog**, the first step searches the security to keep by name,
ISIN, WKN or ticker. A match that cannot take the duplicate's history stays in
the list, disabled, with its reason: another currency, only one of the two a
benchmark, retired, or another quote basis. At most 25 matches are listed, the
first by name; where more match, the step says so and chooses none for you, and
a narrower search finds the rest. The second step previews exactly
that pair, starting with two cards — the names are often equal, so each shows
its ISIN, its bookings and the day it was created. The ISIN choice follows as
two options, each saying which ISIN becomes the former one; neither is
preselected, and *Adopt* asks for the day of the change. Then the holdings in
shares before and after (and after removing the equal bookings), the counts,
the equal bookings with their own choice, each with the gross its security's
*Transactions* tab prints (since Sprint 45, issue #1607: quantity × price, for
a dividend the cash credited plus the tax), the closes you typed by hand that
the kept security's quotes replace, the settings that move or are dropped, the
events that stand on both, and the master data that differ. **Merge into …**
stays disabled, with the missing choice named beside it, until every choice
the pair needs is made. After the merge the security you kept opens with the result above
the table, and its overview line names the former ISIN and the merge
(*merged on 2026-09-26 from “…” (then …)*).

The merge is refused, with the reason, where it cannot keep everything exact:
different currencies, one a benchmark and the other not, research notes or a
policy rule on the duplicate (merge the other way if that passes, or keep
both), positions in different views, splits that disagree (two ratios on one
day: delete the split with the wrong ratio), a split of the duplicate that
still carries an import hash from before the import-hash check (the dialog
names it: change its kind back, or delete it), an ISIN of the duplicate
whose check digit fails (correct or clear it in its master data first), or
an identifier of either
security — as stored, as its Portfolio Performance import recorded it, a
former ISIN, or that of a security merged into either before — that would no
longer find the kept security. The dialog
names every reason at once, each rule by name, and offers **Merge the other
way** where that direction passes; where it is refused as well, both reasons
stand and nothing else is offered. That last
check is what makes the next import safe: after a merge, re-importing any
export already applied creates nothing, whichever ISIN it carries, and new
rows under the duplicate's identifiers are booked once, on the security you
kept. A read of the duplicate's id afterwards answers with the security it
now lives on, and so does the screen: a link or bookmark to the duplicate's
page opens the security it was merged into, with a note saying so and the
day of the merge, and a benchmark that named the duplicate switches the
comparison of **Performance** to that security, with the same note in that
section. There is no unmerge; the merge record and the audit
journal show what it did.

#### Identity fields that freeze (ADR-0050 §11)

A security's **currency freezes once it has a transaction or a quote**: its
bookings and its price history are stated in that currency, so changing it
would silently re-denominate them. Every path refuses the change with a field
error that counts what froze it — *is frozen once referenced (120 quotes,
3 transactions)* — and writes nothing: the edit form (under the currency
select), the search dialog's **Merge online fields** and **Update existing**
when the picked listing trades in another currency (a Xetra listing in EUR of
a security booked in USD is a different price series, not a correction), and
`PATCH /api/v1/securities/:id` with the MCP tool over it (`422`). The other
fields stay editable, and a security with neither bookings nor quotes still
changes currency. The same rule holds for accounts, see *Accounts and
Depots* below.

#### Derived metrics on the chart tab (issue #814's sibling, ADR-0047)

The detail pane's **Chart** tab carries the security's derived metrics under
the price history they describe: **SMA-50** and **SMA-200** with the latest
close's distance to each — drawn as the chart's second and third series, so a
crossing is visible and not something to be reconstructed from two numbers —
plus **volatility**, the **maximum drawdown**, **momentum** and the distance
to the **52-week** high and low.

**The moving averages on every range** (since Sprint 40, issue #1529). The
pills **MA30**, **MA50** and **MA200** above the chart draw, on each drawn
day, the average of the newest 30, 50 or 200 stored closes up to that day,
computed over the security's whole stored history and only then cut to the
range shown, so a **1M** chart carries MA200 too and its last point is the
SMA-200 cell's figure, the one your agent reads. Where the stored history
starts inside the range, a line starts on its 30th, 50th or 200th close. A
security with fewer stored closes than a window has that line on no range:
its pill is not pressed, cannot be pressed, and its tooltip says why ("Not
drawn: 200 closes needed, 120 closes stored.").

One period control: the metrics follow the chart's own range buttons. The
stored windows are 30, 90 and 365 days, so a range snaps to the nearest at or
below it and **each cell names the window it was measured over** together with
its **observation count**. Below its minimum a metric reads *not computable*
and still shows how many observations it had — the average of too little data
is not a small number, it is no number.

The figures are over this security's **own** split-adjusted closes, in its
**own** currency, never converted: a price metric is a statement about the
instrument. A day without a stored close produces no return observation, so
nothing is carried forward and then differenced. **The block reports; it does
not evaluate** — there is no signal, rating or recommendation anywhere in it.

#### Halving cycles on the chart (ADR-0059, ADR-0060)

A coin whose block reward halves at fixed block heights — Bitcoin, Bitcoin
Cash, Litecoin — has a cycle from one halving to the next. Once a security
is bound to its chain and has two confirmed halvings, its chart can show
those cycles: each cycle's top and low, the days and the change between
them, and where the stored cycles put the next low and the next top, as a
band with its n and both ends.

**Binding a chain.** The security's **Edit** dialog has a **Halving chain**
choice below the master data: **None**, Bitcoin, Bitcoin Cash or Litecoin.
Choose the chain the security stands for: the coin's own listing in USD or
EUR, or a product that tracks it. Nothing binds a security by itself,
because an exchange-traded product, a wrapped token and a coin with "bit" in
its name all look like Bitcoin. Several securities may be bound to one
chain; each gets its own halvings.

- **Bitcoin** is read from the chain itself. After the binding is saved,
  the next read (every 6 hours, or **Read now**) writes the past halvings
  as confirmed events of the kind **Halving** on the **Dates** tab, each
  with its block's date in UTC, and the next halving as an estimate: a
  window from "as fast as the blocks came lately" to "at the protocol's ten
  minutes a block", refreshed once a day.
- **Bitcoin Cash** and **Litecoin** are not read: their halvings are written
  as events of the kind **Halving** through the API, by an agent or by you
  (`POST /api/v1/securities/:security_id/events`), and the app checks each
  block height against the chain's interval.

Below the choice the form says how many confirmed halvings the security
has ("1 of 2 confirmed halvings · cycles appear in the chart from the
second"), and once a Bitcoin binding is saved, the chain source's health
line with **Read now**.

**Rebinding deletes.** A halving event is a fact about the security *as
bound to that chain*. Choosing **None** or another chain for a security that
has halving events therefore deletes its halving events with the save: the
form names how many and which ("Without a halving chain, 5 halving events
are deleted. They hold for this security only as bound to Bitcoin: 4
confirmed halvings (2012, 2016, 2020, 2024) · 1 estimate …"), says "The
journal keeps every deleted row. The cycles disappear from the chart.", and
the button becomes **Save and delete 5 events**, so one click confirms it.
The note after the save repeats the count. Binding the same chain again
lets the next read write Bitcoin's halvings anew.

**The chain source's health line** stands in the edit dialog and in the
chart's cycle bar. It names the host that last answered and how long ago
("Chain source: mempool.space · read 2 h ago"), the fallback as such
("blockstream.info (fallback)"), a failed last attempt with its reason, and
for a source that has not answered for 24 hours "Chain source without an
answer for 30 h · last mempool.space, … · halving estimate from then", so a
quiet chain and a dead source look different. For Bitcoin Cash and Litecoin
it reads "Halvings entered by hand · no chain source for Litecoin".
**Read now** reads the chain at once instead of waiting for the next
scheduled read, and is offered once per 10 minutes per chain, the
scheduled reads counted: until then it is greyed out with "read less than
10 minutes ago · again in 7 min". An agent has the same read
(`portfolixir.chains.refresh`).

**Your own instance.** By default the app asks `mempool.space`, and
`blockstream.info` only when the first fails. Set
`PORTFOLIXIR_BITCOIN_ESPLORA_URL` to the base URL of your own mempool or
Esplora instance (`https://node.example.com/api`) and it replaces both, with
no fallback ([Home Deployment](/home-deployment.html)). It must use `https`,
carry no user name, password, query or fragment, and name a host that
resolves to public addresses only. It is read when the application starts
and never written by the app or its screens. A URL that fails these rules
asks no host: the health line reads "Own chain source refused:
node.example.com resolves to a private address · nothing read yet", and the
edit dialog adds "No halvings are written." with the rules. **An instance on
your home network or on loopback is therefore refused**: the address rule
guards every outbound request of the app, and opening it for one variable
would need its own decision. The app reads only the tip's height and the
times of single blocks, never transactions, fees, addresses or prices, and
it reads nothing while no security is bound to Bitcoin.

**Turning the cycles on.** On the **Chart** tab, a **Cycles** toggle
appears beside the chart's toggles where the view exists: the security is
bound, has two confirmed halvings and stored closes inside a cycle.
Pressed, it shows the cycle bar under the toolbar, with two modes:

- **Timeline** draws the cycles on the price chart: each halving as a
  vertical line, the next one as a dashed window ("Halving ≈ ‹from› –
  ‹to› (estimate)", one date when both ends fall on one day; its label
  stands where it covers no other, inside the plot), each cycle's top and
  low with its month and close under a small triangle that points at it, and
  the two bands. The running cycle's low so far has a hollow triangle and
  the word "provisional". A new high above its top has a hollow triangle
  too, "High so far, day 723"; it is no top yet. **Segments** switches the
  lines between them:
  **Top ↔ low** is on, **Top – top** and **Low – low** can be added. Each
  segment carries its days and its change; a line never runs past the last
  top or low, it continues from there as a cone into its part of the band.
- **Aligned** lays the cycles over each other from their halving, each
  indexed to its halving day's close on a log scale, the running cycle
  drawn strong, with the next low's band in cycle days and the running
  cycle's low so far and high so far by their day.

While cycles are on, a range **Cycle** joins **1M** to **Max**. It runs from
three months before the last confirmed halving to four months after the
later end of the two bands, so it reaches past today: right of the
**today** line the axis holds only the next halving's window, the bands and
the cones into them, and the price line is not continued. Choosing
**Cycle** turns the **Log scale** on, since the low band lies at a fraction
of the top's price; the toggle turns it off again. While the bands are
drawn on the timeline, a line under the chart states their basis in one
sentence (the stored closes in the security's currency, the windows, where
the bands come from) ending "not a forecast"; its ⓘ holds the method: on
**Cycle** the range's dates, the gaps, how a top and a low are chosen and
anchored, and the band's rule.

**A cycle's top and low.** Between two halvings, the top and the low are
the peak and the trough of the cycle's **maximum drawdown**, the high from
which its fall began and where the fall ended, not its highest and lowest
close: in 2020–2024 a rally in March 2024 closed above the November 2021
top, after the cycle's low, and the highest close would have picked it. The
running cycle's top is **provisional** and counts as an anchor once a close
after it has been 20 % below it; a higher top that falls further replaces
it. Until then a close above the top is named for what it is, the **high so
far**, with its day in the cycle: it becomes the top once a fall of 20 %
follows it and that fall is the cycle's deepest. It moves no band. The
running cycle's low is only "so far" until the cycle closes at the next
halving.
Under the chart a line counts the cycles ("Cycles: 2 complete, 1 partial,
1 open · closes from 09/2014"): stored Bitcoin closes from the usual quote
provider begin in September 2014, so the 2012 cycle is partial, with its
low and no top. The interval table below lists, per relation (**Halving →
top**, **Top → low**, **Low → top**, **Top → top**, **Low → low**, **Low →
next halving**), each cycle's days and change or factor, its n and its
marks (provisional, from the partial cycle).

**Reading the band.** Each coming event, the **Next low** and the **Next
top**, has one band. It is put together from parts, one per relation that
aims at the event (the next low from the top before it and from the last
low; the next top from the next halving, from the last top and from the
running cycle's low, [provisionally at
first](#the-next-tops-band-can-still-move)). A part's time runs from its
starting point plus the shortest to plus the longest such interval in the
stored cycles. Its price runs from the last cycle's factor ("the shrinking
stops") to that factor shrunk once more at the same rate ("it goes on as
last time"). The band is the **hull** of its parts, and where the parts'
price ranges overlap, the chart shades **both ways**. A part needs at least
two past observations; with only one, a band would be a point. The
disclosure **Bands and their parts** lists each band and each part with
where it is read from, its n, its window, its price range, **Where the ways
agree** and its state, or why a part is missing ("waits until the open
window's top anchors (a fall of 20 %)"). Two rows at its end name the
running cycle's **Low so far**, with its fall from the top and its days
after it, and, where there is one, its **High so far**. A state is read
from the stored closes: **open** before the window starts, **running** while
it has started
and no close has entered the band, **reached** once one has, **missed** when
the window ended without one. "no state: an input lies after its window"
stands where a close the band is built from is not older than its window:
such a band cannot be read against those closes.

##### The next top's band can still move

The next low has a band with an end. As long as stored closes reach no
further than that end, the running cycle's low may still be coming, and the
part **Low → top** "waits for the end of the next low's band, then starts
from the low so far". From the first stored close after it, the part starts
from the low so far, and everything that rests on it says **provisional**:
the next top's state ("open · provisional"), its band's label on the chart,
the low itself and the part, "from the low so far of 2026-08". On the
timeline the cone of **Top ↔ low** goes on from that low into the part.

- **What can change.** A lower close becomes the low so far and moves the
  part, and with it the next top's band, where the ways agree and its
  state. The state is missing once the new low is not older than the band's
  window. At the next halving the low is final and the mark goes.
- **What does not.** The part is one more way to the same event, so it can
  only widen the next top's band, never narrow it. The next low's band does
  not move for a lower low, and the interval table takes none of it: a low
  that is not final is no observation.

The band is **not a forecast**. It is arithmetic on two or three stored
cycles, applied to today's starting points, with its n and both ends shown:
**never a single date or price**, nothing fitted and nothing averaged.
With so few cycles, any single figure would be a curve through two or three
points; the band shows how little they support. It gives no advice, and
nothing on the screen says buy, sell, hold or wait. Whoever wants to stand
behind one date records it as a prediction on the security's **Predictions**
tab, where it is scored. What a band said yesterday is not kept, and the
app never computes what a band would have said in an earlier cycle: that
would replay the rule on a history it was not there for (level (d) of the
scope ladder).

**On a dashboard.** The widget **Bitcoin cycle** draws the first security
with the view, by name: the day in the cycle, the **Next low** and the
**Next top** with their windows, price ranges, states and their parts' n,
the low so far, and the closes since the last halving under both bands. Its
"provisional" is the chart's ([the widget
guide](/guides/widgets.html#bitcoin-cycle)). Before your first booking,
while the Overview still shows the first steps, every security with the view
has a card "‹Name› cycle" there instead, ordered by name, with the same two
bands; **Open in chart** opens the security's chart with cycles on and the
range **Cycle** in one click.

**Privacy mode** hides the prices, because a price is an amount: the chart stays in its percent view
as every security chart does, a top's or a low's label names its month and
no close, a band's label its kind, dates, agreement and state, and the price
ranges in the disclosure, on the widget and on the card are bars. Days, changes,
factors, n and states stay, and **Aligned** keeps its index axis.

The same cycles reach an agent over the API and MCP
([API and MCP](/integration/api-and-mcp.html#halving-cycles-and-the-chain-source-fr-58-adr-0059-adr-0060)):
`GET /api/v1/securities/:security_id/cycles` and
`portfolixir.securities.cycles`, with every rule in the payload.

#### Bonds: master data and key metrics (ADR-0052)

A security whose asset class is **Bond** or **Government bond** — set, or
inferred from its name — carries its master data in the security dialog
behind **Edit**: the section *Bond data* appears while the asset class
reads one of the two, when creating and when editing. Its fields are the
**coupon p. a. in percent** (2.5, not 0.025), the **interest payment**
(annual or semi-annual), the **maturity** and an optional **issue date**
(ISO dates, the maturity after the issue date), and the **denomination**
(face value) with its **currency**, which starts on the security's and is
stored only with a denomination: a save without one stores no currency, and
the nominal then reads in the security's. Nothing is required; while editing, an emptied field clears its value, and the
values are kept if the asset class changes away from a bond. When a search
finds a security the catalog already holds, **Update existing** and **Merge
online fields** write only the bond fields that are filled in: a blank field
leaves the stored value alone. A value no bond carries — a coupon above
100 %, a maturity on the issue date, a grouped figure — is refused on its
own field, and every refusal of one save shows at once.

**The quantity convention.** A Portfolio Performance export books a
percent-quoted bond's quantity as **a hundredth of its face amount**: 100
units are a nominal of 10,000, and a quote of 97.25 is both 97.25 % of face
and the price per unit. So quantity × quote is already the market value,
and **the nominal held is quantity × 100**. Every place the face amount is
derived says so.

The bond's **Overview** shows one more block under the six figures, headed
*Bond*: the maturity with the issue date, the coupon with its payment, and
the **nominal held** ("100 units × 100 EUR", the denomination beside it),
then what follows from them —

- **remaining term**: calendar days from today to the maturity, in years of
  365 days and in whole years and months; *matured* on and after the
  maturity date;
- **current yield** = coupon ÷ price;
- **yield to maturity**, linearly approximated: (coupon + (100 − price) ÷
  remaining term in years) ÷ price, without compounding.

The price is the one the valuation uses, its price on today: the latest
stored quote, or an own booked price newer than it or where there is none,
and the figure says which. Accrued
interest, fees and taxes are not included; the figures are **reported, not
evaluated**. A figure whose input is missing reads *not entered* or *not
computable* with the reason, never a number. With no master data at all,
one sentence says what is missing and **Enter bond data…** opens the dialog.

**No yield from a price per unit.** While the price is an own booked price
of **at most 5**, both yields read *not computable* with the reason
"trade price … per unit, not percent of face": a bond bought at
0.984 per unit was booked with its nominal as the quantity, and 2.5 ÷ 0.984
would read as a yield of 254 %. The limit is the two-scales band below
mirrored, 100 ÷ 20. A stored quote is a percent price at any level: while
it is the price, it is always used.

**Priced on two scales.** If an export booked a bond's nominal as its
quantity, every money figure of the bond — value, gain, weight — is a
hundred times too high from the first quote on, and the TTWROR cannot show
it. A bond whose latest stored quote is 20 to 500 times a booked price
per unit — a buy's, or a priced inbound delivery's — (quotes near 100,
bookings near 1) is therefore named in a **problem** note at the top of its
Overview, with the quote, the booking and a link to its **Transactions**
tab, where the quantity is checked against the nominal on the statement;
and in the section **Data notes** of the dashboard Holdings, where the total
it
inflates is read. Both keep naming it when a booking newer than that quote
is the price on today. Nothing is converted: the figures stay as booked
until the bookings are corrected.

The **reverse case** is named too (issue #1068): stored quotes near 1
beside bookings near 100 — a latest quote 1/500 to 1/20 of a booked price
per unit, and itself at most 5. The quotes are then not percent of face,
and the bond counts a hundred times **too low** in every total. **Data
notes** names it in a problem note of its own, each name linking to the
security's
**Quotes** tab, where the stored quotes are checked; again nothing is
converted. The security's own Overview names it too, in a problem note at
the top with the latest quote, the booking and a link to its **Quotes** tab
(#1112).

**A quote that does not match the bookings.** A held security whose stored
quote on a booking's day — or the latest within seven days before it — is
below half or above twice the booked price per unit is named in a problem
note at the top of its Overview (#1112): the booking, the quote of its day
and the ratio ("Sell 2026-04-03 at 61.4 USD · quote 2026-04-02: 618.9 USD,
10.08 times that"; with several, how many and the latest), that the value
or the cost of the position is therefore wrong, and links to its **Quotes**
and **Transactions** tabs — the quote source first, then the booking. A
bond on two scales carries only its two-scales note.

**Which securities the guard reads.** A security is read as a bond — its
Overview shows the bond block, and the guard reads it — when its asset class
is Bond or Government bond — set, or inferred from its name — **or** when it
shows **no** asset class (none set, none inferred) and carries bond master
data: a maturity or a coupon. The name inference recognises government-bond
names and, since issue #1127, the explicit bond words of rule 6 (Anleihe,
Schuldverschreibung, Pfandbrief, Notes, Obligation), so a corporate bond
whose name carries none of them and that has no class is brought under the
guard by entering its maturity or coupon (or by setting its class); the
dialog shows its *Bond data* while the class reads blank, so the data can be
corrected there. A bond whose name carries its issuer's legal form but no
bond word ("Muster AG 4,10% 2028/2033") is stored as Equity when it is
created, and so is one with a bond word created before issue #1127, whose
stored class is kept; the master data alone does not change that: set its
class to Bond (or Government bond).
A security with neither class nor master data — an unclassed share that
rose twentyfold, say — is never named; nor is a name the inference reads as
a structured product, whose expiry may be stored as a maturity; and a
security shown under any other class is no bond, whatever master data it
still carries. A bond named without a class is marked *no asset class* in
the note. The Overview's data-quality line counts every held bond priced on
two scales, in either direction ("one held bond priced on two scales"), and
links to the list of exactly those; where the catalogue holds more, sold or
never-held bonds included, their count follows in parentheses, linking to
the catalog-wide list.
That list opens on a problem note per direction (issue #1121): the bonds
counting a hundred times too high, each linking to its **Transactions**
tab, then those counting a hundred times too low, each linking to its
**Quotes** tab, with the quote and the booked price per unit beside each
name. Because the list is catalog-wide, the notes say the bond counts
wrongly *wherever it is valued* — a held bond's total, a sold bond's past
values, a benchmark's comparison — and they name exactly the rows below.

#### Dates tab (the security's calendar, ADR-0048)

The **Dates** tab (German: *Termine*) lists the dated calendar facts recorded
for the security
— an earnings report, an ex-dividend or payment date, a lockup expiry, an
index review, a shareholder meeting, a regulatory decision, a guidance update
— in the research timeline's shape. Each row says how well the date is known
(*announced*, *estimated*, *within a period*, *month known, day not*), where
it came from with the research log's own source-quality vocabulary, whether
it *took place*, and the day it was last re-read.

Those last two are different facts and the labels keep them apart on purpose.
*Announced* says a source set this day; *took place* says the thing actually
happened. A reporting date can be announced months ahead and still be waiting
to happen, and a date nobody announced can pass all the same — which is why
the Dates tab can show an *announced* row with no *took place* badge, and
why that is not a contradiction.

An event **books nothing**: when a dividend is actually paid it is booked
through the ledger as always and the event is marked as having taken place.
It is never converted into a transaction.

What is due across the **whole catalog** — held securities and purchase
candidates alike — appears as the **Due** card on the Overview, beside *Off
target* and the data-quality line. A security with no position is marked
*no position* rather than filtered out: a calendar built from the position
list cannot hold a date for something not yet owned, which is exactly the
date worth not missing. A date given as a range or a month counts as due when
any day it could fall on is inside the horizon.

#### Research tab (the security research log)

The detail pane's **Research** tab is the human view of the security
research log (ADR-0044): what the operator or the agent knows about a
security, as dated, sourced entries that are **never edited and never
removed**. The tab shows the derived **thesis state** on top — status
(*None*, *Intact*, *Retracted*), the current thesis text, conviction tier,
invalidation condition, time stop, when it was last reviewed and by whom, and
the entry it derives from — then the timeline **newest first**. Every entry
shows its kind (thesis, evidence, invalidation check, event result, risk,
retraction, decision), its source quality (primary source, several secondary
sources, awareness, unverified), its as-of date and its author (operator,
agent or local model; a machine-generated proposal is marked as such).

**Headline, event type and tone.** An evidence or event-result entry with a
headline — one kept from a story, or one the agent wrote with a headline —
opens with that headline in bold, behind the sign its pin carries on the
chart (plus for positive, minus for negative, none for neutral or no tone).
Under it stand the event type and the tone in words (*Earnings · positive*),
the second line of the pin's tooltip. *machine-made* follows where the event
type and the tone were taken from a model's label of the story it was kept
from (the entry's `news_label_id` over the API); an entry a local model
proposed keeps its own mark, *machine-generated proposal*. An entry with a
headline that a later one supersedes adds *not on the chart, as it is
superseded*, since the chart draws only entries no later one supersedes. An
entry without a headline, event type or tone looks as before. The privacy
mode keeps these lines: they name no amount.

**The source link** reads the link's domain only (`ir.example`) and opens
the full link in a new tab: an aggregator's link of several hundred
characters is never printed in full (ADR-0056 E2). A link whose domain a
browser would spell otherwise, such as one holding `%2E` or an accented letter
instead of its `xn--` form, reads "link".

A wrong finding is withdrawn by appending a **retraction** that supersedes
it: the retraction reads "Retracts #n" with the reason, the superseded entry
stays in the list marked "Superseded by #n", and a retracted thesis is called
out above the timeline with the retraction's reason. Nothing on the surface
edits or deletes an entry, by design — the record of having been wrong is the
point of the log.

The **Append an entry** form writes an entry as the operator: choose the
kind, state the source quality (it is set, never guessed), give the as-of
date (the statement's cut-off, not today's date, when they differ), and
optionally the source link, a *valid until* date for a dated block, and the
entry it supersedes. Choosing the *Thesis* kind reveals the thesis fields
(conviction, invalidation condition, time stop). An *Evidence* or *Event
result* entry also takes an optional **Headline** (at most 80 characters,
one line), an **Event type** and a **Tone** (positive, neutral, negative),
as the agent may write them with `notes.append`; only an entry with a
headline is drawn as a pin on the chart. Every other kind shows none of the
three. A headline that is too long, or carries a line break or an invisible
character, is refused in the form's error list ("Headline: should be at
most 80 character(s)") with the field marked and what was typed kept. The same log is readable and
writable over the API and MCP (`/api/v1/securities/:id/notes` and the
`portfolixir.notes.*` tools), including the three hygiene reads — held
positions with no entry for N days, entries that still need corroboration,
and dated blocks expiring within N days.

**Invisible characters** (E25). No text is stored any more with a character
that renders as nothing — a zero-width space, a direction control, a tag
character, a Hangul filler, a variation selector with nothing to vary: every
form, the API, MCP and the import refuse it, naming it (`U+200B`). An emoji built from several joined by
a zero-width joiner (a person at a laptop, the rainbow flag) is stored, since
the joiner renders as the emoji; the England, Scotland and Wales flags, built
from tag characters, and the zero-width non-joiner some scripts use are
refused. A text stored before carries an
**Attention** note where it is shown — "The text contains 2 invisible
characters." (a name: "The name contains …") — with what to do about it
and, behind *Text with the characters made visible*, the text spelled the
way the agent receives it (`Auftrags[U+200B]bestand`). In the research log
the remedy is **Append an entry that supersedes #n**, which preselects the
entry in the form; a security's name is corrected with **Edit master data**;
a booking's notes, a rule's name and note, and the names of views, buckets,
categories, cash accounts and depots carry the note where they are edited,
and a clean retype removes it. Because the retyped name keeps the old
spelling as a former name, the rename dialog of a cash account or a depot
also marks its former names — "A former name contains 1 invisible
character. An import that writes it exactly so keeps booking to this
depot." — so removing that entry is a choice made seeing it.

**Benchmark securities.** A security can be marked as a benchmark from its
row menu ("Mark as benchmark"): a reference series the portfolio is compared
against — an index proxied by an ETF, gold by an ETC — fed by the ordinary
quote sync, so there is no second quote source. A benchmark is never offered
in a booking form and the catalog's data-quality reminders (stale or missing
quote, missing logo) leave it alone; it may still be held, and then it is
simply both. The API lists benchmarks with `is_benchmark=true`. The flag is
not needed to compare against a security: any security with a stored quote
can be the benchmark of a comparison, of sale hindsight or of a prediction,
so a fund you hold stays bookable and checked while it is your reference,
and the comparison's basis says whether it read a flagged, a held or an
unheld security. On the screen the two benchmark pickers offer the flagged
securities under **Benchmarks** and then the securities held today under
**In holdings**; over the API and MCP any quoted security is accepted. What the comparison shows is
described under Performance. Removing the flag (**Unmark benchmark**)
changes no recorded prediction: where recorded predictions measure against
it, the note says how many keep doing so.

**Retired securities.** A security you no longer hold and whose listing has
ended — sold out or delisted — stays in the catalog because its bookings do.
**Retire** in its row menu marks it so: it leaves the catalog's data-quality
reminders (stale or missing quote, missing logo) and the catalogue counts
the Overview shows in parentheses (a security you no longer hold does not
open the Overview's line at all, issue #1417), and a retired holding leaves
the data notes for a stale quote, a trade price and no price at all, because
its stopped
feed is expected. The *Missing FX* reminder keeps it, because a missing rate
still breaks the valuation. The performance figure no longer counts its
stale quote as a market observation, so a later booking restates the basis
instead of reporting the gap as return, which can change past TTWROR figures
(#610). **Reactivate** in the same menu undoes it. Your agent retires a
security with `portfolixir.securities.update` and `is_retired`.

#### Predictions tab (the security's recorded calls, ADR-0055)

The **Predictions** tab, after Research, lists the predictions recorded on
the security — a call that it outperforms or underperforms a benchmark by
a date, with a stated probability — **newest first**. Each entry shows its
status, its number, the day it was made, its author (*Operator*, or
*Agent* with the model the agent named) and the claim in one sentence
beside its probability: "Outperforms *Index* by 31.03.2027", "Rises by
…" for an absolute call (`rate:0`), "Outperforms 2.0 % a year by …" for a
fixed rate. The status is one of:

- **open · *n* days left**, or **open · waiting for the close** once the
  resolution day has passed and the close that settles it is not in yet
  (at most 7 days; the line under the claim names the last day);
- **hit** or **missed** once resolved, with the figures: the security's
  return, the benchmark's return, the **excess** in percentage points
  (each with two decimals, so the three add up) and the dates of the two
  closes used. A miss is muted, not red: it is an
  expected outcome, not a fault. The excess carries no gain or loss
  colour: the badge says the outcome, the sign says the direction;
- **not resolved**, with its reason as a word and a sentence (no start
  close, no end close, no benchmark close, no exchange rate). It is never
  estimated.

The rationale and the research entry the call belongs to (a link into the
Research tab) follow. The line's **ⓘ** states how a call is scored: at
read from stored closes, both sides in EUR, price return only, with the
7-day staleness bound. **Nothing on the tab writes**: a prediction is
recorded over the API or MCP (`POST /api/v1/predictions`,
`portfolixir.predictions.create`) and is never changed, withdrawn or
deleted; a corrected call is a new one, and both count. The tab shows the
same figures `GET /api/v1/predictions?security_id=` answers. A security
with predictions cannot be deleted, and the delete confirmation names
them among what blocks. How all calls score together is on the dashboard
**Predictions**.

### Quotes and Charts

#### Quote History

Each quote entry captures a date and a Decimal close. Price history is
persisted so security detail charts are built from local records.

Two ways quotes enter the system:

- **Automatic sync**: a background scheduler ticks every six hours
  (configurable in `config :portfolixir, Portfolixir.Catalog.QuoteSync`)
  and pulls daily closes from each security's configured provider.
- **Sync now**: the toolbar's *Sync prices* button (and the per-security
  button on the detail page) triggers an immediate sync without waiting
  for the next tick.

Quote sources in this iteration:

- Search step (which catalog the security came from) uses Portfolio
  Performance for stocks/ETFs/funds and CoinGecko for crypto. The creation
  dialog also offers **Manual entry** (also linked from the search step) for
  instruments no provider knows — straight to the details form, saved with
  the `manual` provider marker. When a found security trades on several
  markets, the **recommended market** (XETR, else the first EUR market) is
  offered first by its human exchange name; the remaining markets sit behind
  a *More markets* disclosure.
- New securities start background quote/logo enrichment when configured.
  Logo discovery runs through a single background queue, scans missing
  logo candidates on startup, is also triggered after imports, and runs a
  periodic rescan, so large imports fill in over time. The queue is throttled
  (one request every few hundred ms) to stay under the upstream rate limits
  instead of firing a burst that mostly fails. Per security, sources are tried in order: CoinGecko
  (crypto), Wikipedia/Wikidata (equities/ETFs/funds), then companieslogo.com
  as a fallback.
  ETF logo discovery tries known issuer names before the individual fund name
  (for example iShares, Vanguard, Lyxor, Amundi, Xtrackers, SPDR, Invesco).
  Structured/leverage products (warrants, knock-outs, certificates) carry no
  own logo but show their issuer's logo (BNP Paribas, Morgan Stanley, Société
  Générale, …) when the issuer is recognizable. A manual override always
  wins and locks the security against background discovery: on the page an
  image file uploaded in the Manage-logo dialog (PNG, JPEG or WebP, at most
  256 KB), over the API an image URL under the outbound policy.
  Government bonds use the `government_bond` asset class for ISIN country flag fallbacks.
- Quote-history fetch uses Yahoo Finance for both. Two reasons:
  - PP's own API exposes only search, no price history.
  - CoinGecko's free public API caps history at 365 days
    (`error_code 10012`); Yahoo returns the full daily series for
    crypto via the `<TICKER>-<CURRENCY>` symbol form (e.g. `BTC-USD`).
- Portfolio Performance search can provide symbols for some bonds and leveraged products.
  Yahoo remains usable when a suitable symbol exists and is stored on the
  security.
- Ariva is not used as a quote adapter. Its historical endpoint for leveraged
  products is currently blocked for this local default use case.
- Bundesbank is relevant for German federal securities and yield data, not a general ISIN quote provider.
- No API-key-based providers and no unofficial scraping dependency are used as
  default quote sources.
- No new bond or leveraged-product quote adapter is implemented in this batch.

Yahoo is queried with `period1=0` and `period2=<now>` so it returns the
full available daily history — `range=max` silently downsamples to
monthly for long-history tickers.

**An answer in another currency is refused** (#1411). Yahoo states the
currency of the listing it answered for; when that is not the security's
own currency — a ticker that resolves to a dollar line of a euro share, or
to its ADR — the sync stores none of its closes and reports that security
as failed (`currency_mismatch` over the API), while the others sync. The
currencies are compared as written, so a London listing quoted in pence
(`GBp`) is refused for a security in pounds (`GBP`), and so are the other
minor units Yahoo uses (`ZAc`, `ILA`). An answer that states no currency is
stored as before. Fix the ticker (or the exchange) and sync again. A stated
value that is no currency code at all (not three letters) is refused the
same way, as `invalid_currency`, and the provider currency an earlier sync
kept stands.

Each sync that reads the provider's currency keeps it on the security, a
refused one's too (#1415), together with the time it was read; it is
written only when it changes, and the audit journal records each change
under the system job `quote_sync`. A security whose stored provider
currency differs from its own is in the data-quality set *Currency
mismatch*, counted on the Overview and one chip away on the securities
page: that includes a series stored before this check, which the sync
never rewrites. A security synced before the upgrade that added the column
is not yet known until its next sync, never a mismatch. What to do stays
yours: fix the ticker, sync again, then release or correct the old quotes.

Securities whose provider has no quote adapter, or whose adapter cannot run
because required fields such as ticker are missing, are reported as skipped
with a reason. Failed adapter calls are reported separately from successful
syncs.

**A quote feed of *Manual* or *None* stops the sync** (#1410). Set in the
security's master data (*Quote feed*), it keeps every sync away from the
security: the six-hourly run, the toolbar's *Sync prices* and the row menu's
*Sync prices* skip it and ask no provider, and the row menu's answer reads
"No quote provider fetches this security." So the quotes you keep by hand
are the only ones it gets. **A retired security** is skipped by the
six-hourly run and the toolbar's *Sync prices* too; the row menu's *Sync
prices* still fetches it, for when you want its history refilled. Both are
counted as skipped in the sync's answer.

Hand-entered quotes win over synced ones: the sync never overwrites a stored
row whose source is `manual`, even when the provider history covers the same
date. Each sync reports how many manual rows it left untouched and logs a
warning when that count is above zero. Editing a quote by hand still
overwrites whatever is stored, including previously synced values.

##### A quote that does not match the bookings (issue #1101)

A ticker or online id that points at another listing stores fresh quotes
from the wrong instrument. The holding is valued at them, and because the
quote is current, nothing else marks it. So each security's stored quotes
are compared with its own bookings, held or not (issue #1414): for each
buy, sell or priced inbound delivery, the stored quote on the booking's
date, or the latest within 7 days before it, is compared with the
booking's price per unit in the security's currency (a booking in another
currency at its security-currency leg). The security is named when, for at least one
booking, that quote is below half or above twice the booking's price per
unit. A share that rose twentyfold is never named, because each of its
bookings matched the quote of its own day; a ticker mapped wrong from the
first day is, and so is a pence/pound slip. A sold security is compared
too: its stored quotes still feed the snapshot comparison, the sale
hindsight and every TTWROR window over its holding period, so a provider
series split-adjusted backwards after the sale, against bookings in the old
units, is named. A benchmark is left out, and a retired security unless it
is held, as with the other sets.

- A booking at a price of 0 — bonus shares, a delivery at no cost — has no
  ratio and is skipped, and a booking with no quote in its window is not
  compared.
- Quotes and prices are compared on one split basis: a provider's
  back-adjusted quotes are read as traded on the booking's day, so a
  recorded split is not named. A split that is not recorded is named: record
  the split (the split wizard on the security's page), and the finding
  clears.
- A bond the two-scales guard names (see *Bonds*) is not counted again
  here. A bond of a 1,000 denomination booked per piece beside percent
  quotes, about a tenth of its booked price, is outside both two-scales
  bands and is named here; its fix is the booked quantity.

The finding is a **problem**: the booked price and the quote are two stored
facts about one day, more than a factor of two apart, so either the value
(a wrong quote) or the cost and result (a wrong booking) in the totals is
wrong. The Overview's data-quality line counts the held securities it names
("2 held securities whose quotes do not match their bookings") and links to
`?dq=implausible_quote&holding=held`, where they are listed under the
removable chip *Quote does not match bookings*; without the *Held* chip
the list holds the sold ones too — the line's "(n in the catalog)" links
there where the two differ (issue #1417) — and a sold one's page carries
the note too, saying that its comparison after the sale and its returns
over the holding period are wrong, where a held one's says its value or
cost is. The section **Data notes** names each position of its view with the
booking and the quote of its day, linking to the security's
**Quotes** tab. The agent reads the same set, with the booking each
security contradicts, whether it is held, and the rule, over
`GET /api/v1/securities?data_quality=implausible_quote`. Nothing is
converted.

**What clears it.** Check the quote source first (ticker, exchange), then
the booking. The Yahoo adapter fetches the whole series on every sync, so
the first sync after the mapping is fixed rewrites the quotes on the
booking dates. A day the new listing does not trade keeps the old quote,
and a manual quote is not overwritten until it is released (see *Releasing
manual quotes* below) or corrected by hand.

##### Releasing manual quotes (T-9)

Every quote written over the API or by your agent is stored as **manual**, and
a manual quote wins over the provider's. To hand days back to the provider,
open the security's **Quotes** tab. When the security has manual quotes, a
note above the table counts them over the **whole stored history** — not only
the range the table shows — with the first and last date (*7 manual quotes in
the stored history, from 2026-06-30 to 2026-09-16.*; *every stored quote is
manual* when that is so). Its **Release…** opens a dialog titled with the
security:

- **From** and **To** are prefilled with the first and last manual date;
  both are included. Chips below fill the pair: **All** and each stretch of
  manual quotes (a run with no provider quote between them, the five newest),
  each with its count; with more than five, a line under the chips says how
  many there are, and **All** covers every one.
- One sentence says what happens: the manual closes in the range are removed
  and kept in the audit journal with their values, the provider's quotes in
  the range stay, and the next quote sync stores the provider's close for
  those days — until then they have no quote. Where the quote sync cannot
  fetch the security — no adapter for its provider, or a provider that needs
  a ticker the security does not have — an attention note says the released
  days stay without a quote.
- The confirm names how many manual quotes the range holds (*Release 7
  manual quotes*), and only the confirm releases: pressing Enter in a date
  field re-counts and checks the pair, nothing more. A range without a manual
  quote leaves the confirm disabled with the reason beside it; a *To* before
  its *From*, or a field that is no date, is named at the field, and nothing
  is written. If the range holds another number of manual quotes by the time
  you confirm (your agent wrote or released one meanwhile), nothing is
  written either: the dialog says the new count and asks you to confirm
  again.

{% include screenshot.html name="quote-release" alt="The Release manual quotes dialog over a security's Quotes tab: From and To, the All chip and the five newest stretches with their counts, the line saying there are seven stretches, the sentence on what happens, and the confirm naming 13 manual quotes" %}

*Releasing manual quotes on the synthetic demo dataset.*

After the release the tab says how many quotes were released from when to
when, with **Sync prices** as the next step where a sync can help — it syncs
this security only — until you dismiss it or move on. Nothing on the page
restores a released quote; the journal keeps it. On a phone the dialog opens
as a sheet from the bottom.

A sync's result says how many manual quotes it left standing where the
provider returned a close for the same day (*2 manual quotes were left
standing where the provider returned a close.*); a sync that skipped a
security says why in words. On a phone the Quotes tab shows each quote as a
two-line row — the date over its source, the close on the right, and the
stored value under it where a split adjusted the close — so the source of
every quote is readable without swiping the table. The price-basis line
above the table or the rows says the basis once; the ⓘ that ends it says
what the table's Stored column and the line under a phone row's close show.
Your agent reads the same summary with
`GET /api/v1/securities/:security_id/quotes/manual` (MCP
`portfolixir.quotes.manual`) and releases with
`portfolixir.quotes.release`.

#### Security Detail Chart

With no selected security, the securities list fills the page workspace.
Clicking a row opens `/securities/:id` in a vertical split workspace: the list
stays in the upper scrollable pane and the selected detail pane opens below it.
The horizontal separator can be dragged or adjusted with the keyboard on
desktop; mobile uses a stacked layout.

The detail pane's tab row is a single keyboard stop: **Tab** lands on the
selected tab, **Arrow Left/Right** move to the previous or next tab (wrapping
at the ends), **Home** and **End** jump to the first and last, and the tab
that receives focus opens its panel. When the page opens on a tab — from a link, a
reload, back or forward, or a shared URL — the row scrolls that tab into
view, which matters on a phone, where the eleven tabs do not fit.

The detail pane shows a server-rendered SVG price chart with:

- Time-range buttons (1M / 3M / 6M / YTD / 1Y / 3Y / 5Y / Max; in German
  1J / 3J / 5J). The Quotes tab names the same range.
  **Custom range…** beside them takes a from and a to date (`YYYY-MM-DD`) in
  a small popover on the control: a backwards or unreadable entry is refused
  at the field that can fix it, and the range applied stands beside the
  buttons as a chip with its dates until one of them replaces it.
- A *Log scale* toggle (logarithmic Y-axis).
- A *Show transactions* toggle that overlays buy/sell markers from the
  ledger — shape-coded triangles (▲ buy, ▼ sell), so the direction is
  readable without colour.
- A *Show notes* toggle that draws the research-log entries with a headline
  as pins at the chart's top edge (see [Notes on the chart](/handbook/news.html#notes-on-the-chart)).
- A **Cost basis** toggle that draws the average cost the security's
  **Holdings** tab states, day by day (since Sprint 35, issue #1515): the
  moving-average cost across every depot, which deliveries and transfers
  move as they move the holding, on the chart's split basis. A
  booking dated after today is left out until its date, and the line ends
  at the last quote at the figure the Holdings tab shows. While nothing is
  held there is no average cost, so the line stops on the day a position
  closes and starts again at the next buy. The line covers the range
  shown: a position bought before the range starts at the range's first
  day with the average cost in effect then. It steps on the day a booking
  changes the average cost, and the price axis widens so that a cost
  below or above every quote stays on the chart.
- A *Sync prices for this security* button.

**Stock splits and the price basis (ADR-0028).** After a split is booked, the
chart and the Quotes tab show a **split-adjusted** series derived at read
time: manually entered (raw, as-traded) closes from before the effective date
are divided by the cumulative ratio of all later splits, while provider-synced
rows — already back-adjusted by the provider — pass through unchanged, so
nothing is ever adjusted twice. The basis in effect ("split-adjusted",
"provider-adjusted", or mixed) is stated under the chart and on the Quotes
tab, whose table keeps a *Stored* column with the unmodified values — stored
quote history is never mutated, and deleting a mistakenly booked split
restores every chart and figure exactly. Holdings, valuations, performance
series, snapshot comparisons and the securities-list metrics all price
through the same basis-aware engine, so a stale pre-split close (or the
latest-own-trade-price fallback) never values a post-split position at the
unsplit price. For providers that never back-adjust their history, the
security's master data (behind **Edit** in the detail header) offers a
**Treat synced quotes as raw** toggle that forces the raw basis for its
synced rows. A security's splits, each counted by its own magnitude (2:1
and 1:2 both count 2), multiply to at most 10^12: the split wizard refuses
a ratio past that and books nothing, since no real share history comes near
it.

**The Overview tab reads; Edit writes.** The detail pane opens on
**Overview**, a reading surface (issue #801's sibling, issue #804): six
figures — latest price with its date or stale marker, day change, the
one-year price return, the held quantity with the depot holding it, the
position's value and the unrealised result with its percentage against the
average cost — then the price history as a small chart, then a basis line
naming the quote feed, the asset class, the assigned category of a custom
classification tree and the WKN and exchange the header does not carry. The
thesis state derived from the research log (ADR-0044) and the personal note
stand beside them as cards; the thesis card leads to the Research tab, and
the note shows a field only after **Add** or **Edit** is used. No input
renders on the tab before that. The master data — name, identifiers,
currency, exchange, asset class, quote feed and its URL, the raw-quotes
toggle and the note — lives in the dialog the header's **Edit** button
opens, the same dialog the list's row menu opens.

**No return without a recent close** (since Sprint 40, issue #1525). The
one-year price return on the Overview, and the list's columns **1M
performance** and **1Y performance** (in the column picker), need a close
after the window's start, 30 or 365 days back: a security whose newest
close is older shows "—" there, never 0.0 %, the same dash a security with
less than a year of closes shows. A sort by either column sorts it last in
either direction, among the securities without the figure, in the list and
for your agent. A security with a recent close keeps its figure as before.

**A position's total, and a depot it leaves out** (since Sprint 40, issue
#1528). The Overview's **Holding**, **Value** and **Unrealised** and the
**Total** row of the **Holdings** tab read one total for the security, so
they show the same total on both tabs. The value counts the depots with a
price; the unrealised result and its percent count the depots with a price
and a cost in the security's currency. A depot whose cost cannot be stated
in that currency — shares bought through a euro account for a dollar
security, with no dollar amount on the booking and no stored rate for its
day — keeps its row with "—" for its cost and result, and the total leaves
it out and says so: under the **Holdings** table a note names it ("1
position is missing from the unrealised result — no cost in USD can be
derived for it: Depot South."), and under the Overview's figure, after its
percent and in place of "against average cost", a line says what the figure
counts: "1 of 2 depots, without Depot South". No such line stands under
**Value**: a security has one price for all its depots, so the value counts
every depot or, with no price known, reads "—". Without a price the
unrealised result reads "—" too, with no depot line, and the **Holdings**
tab's note says that no price is known for the security. More than three
depots are named as three and counted ("Depot A, Depot B, Depot C and 2 more"). The **Total** row now
also shows the total's percent in its "%" column, or the dash "No return:
no cost basis" where the result stands on no cost. With no depot that has
a cost, the result reads "—" and the note still names the depots.

**Recording a split.** The detail pane's **Record split** button opens a
guided wizard: enter the ratio as new:old shares (2:1 doubles the share
count, 1:10 is a reverse split) and the effective date, and the dialog
previews the effect live — quantity before and after the effective date plus
the resulting current position (a trade dated after today counts from its
day), one row per affected portfolio — together with every warning before
anything is written: an effective date that predates the imported history
(the quantities may already be post-split), and
the quote-basis check on the stored closes around the effective date
(contradiction or too few quotes to verify). Confirming books the same
first-class split ledger event the API and MCP tools create — one journaled
transaction per positioned portfolio, atomically — and the chart, holdings
and transactions refresh immediately. Invalid input (a 1:1 ratio, a future
date, no held position, or a second split on the same day, which is rejected
naming the already-booked event) stays inline in the dialog.
