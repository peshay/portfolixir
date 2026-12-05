---
layout: docs
title: Product Documentation
description: Portfolixir app handbook for current local portfolio tracking behavior.
lang: en
lang_en: /product-documentation.html
lang_de: /de/product-documentation.html
---

# Product Documentation

## Overview

Portfolixir is a self-hosted, local-first Phoenix application for managing a
single portfolio workflow. It is intentionally narrow:

- Manual creation of securities, portfolio, accounts, and transactions.
- Bulk import of Portfolio Performance CSV/JSON v1 transaction exports through
  a preview-and-apply workflow.
- Holdings are derived from transaction history, with cost basis and unrealized
  profit/loss.
- Classification trees organise securities; per-category target weights drive a
  target/actual allocation breakdown with drift.
- Multi-currency portfolios are valued through stored exchange rates.
- Security prices are stored as quote history and shown in a security detail chart.
- Supported functions are available through the UI, JSON API, and MCP companion.
- No broker sync, bank sync, trading engine, payment flow, order flow, rebalancing,
  document ingestion, or AI-assisted behavior.

## Product Modules

The codebase is split into local domain modules plus the web layer:

- `Portfolixir.Catalog`
  - Securities and quote entities
  - Security metadata and quote records
- `Portfolixir.Portfolios`
  - Portfolios
  - Cash accounts
  - Depots
  - Target weights and target/actual allocation
- `Portfolixir.Ledger`
  - Manual buy/sell transactions
  - Holdings calculation from immutable history
- `Portfolixir.Classifications`
  - Custom and built-in classification trees and assignments
- `Portfolixir.Fx`
  - Exchange rates and multi-currency conversion
- `PortfolixirWeb`
  - Routes, pages, LiveViews, and JSON API
- `mcp-server/`
  - TypeScript MCP companion that wraps the JSON API

Integration details for `/api/v1` and `mcp-server/` are documented separately in
[API and MCP](integration/api-and-mcp.html).

## Core Workflow

1. Create one or more securities with basic identifying data.
2. Create one cash account and one depot, and link them (no portfolio
   decision anywhere — see below).
3. Record manual buy and sell transactions with Decimal-based quantity and price values.
4. Optionally import a Portfolio Performance transaction export through
   Imports, review the preview, map missing accounts, then apply atomically
   (the internal Default portfolio a first import creates stays even when the
   import fails).
5. Open the holdings view to verify current position per security.
6. Record security quotes over time and keep history for reproducible charts.
7. Review current holdings and quote chart behavior directly in the app.

## Securities

Each security is a first-class object with stable identity fields and market metadata.
They are the basis for all transaction and holdings calculations.

### Asset class inference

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

#### Finding and fixing unclassified securities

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

### Deep-linkable filters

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
row reloads the list instead of doing nothing, closes a detail pane open on
it, and says why the row went: "“…” was deleted meanwhile; the list is
reloaded." or "“…” was merged into … meanwhile; the list is reloaded.", the
security that now carries the history linked. The note is brought to the top
of the window and takes the keyboard focus, since the menu that had it went
with the row. The new-security dialog answers the same way (issue #1072): when
the security its search matched ("This security already exists") was deleted
or merged away before **Merge online fields** or **Update existing** was
pressed, the dialog closes, the list reloads, and the same note names the
match.

### Classification columns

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

#### Letter-spaced names from Portfolio Performance

Portfolio Performance sometimes exports names with a space between every
character — e.g. `I b e r d r o l a S . A . A c c i o n e s`. The JSON
parser detects this pattern (majority of whitespace-separated tokens are
single characters, minimum four tokens) and collapses the tokens before
heuristics run, so legal-form suffixes are reliably detected even from such
exports.

### ISIN changes (former-ISIN aliases)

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

### Merging a duplicate security (ADR-0050 §9)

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
depot's position of both securities before and after, counted as Wealth's
holdings count it (since Sprint 35, issue #1584: a booking dated after today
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
benchmark, retired, or another quote basis. The second step previews exactly
that pair, starting with two cards — the names are often equal, so each shows
its ISIN, its bookings and the day it was created. The ISIN choice follows as
two options, each saying which ISIN becomes the former one; neither is
preselected, and *Adopt* asks for the day of the change. Then the holdings in
shares before and after (and after removing the equal bookings), the counts,
the equal bookings with their own choice, the closes you typed by hand that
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
Wealth page's comparison to that security, with the same note under the
performance heading. There is no unmerge; the merge record and the audit
journal show what it did.

### Identity fields that freeze (ADR-0050 §11)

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

### Derived metrics on the chart tab (issue #814's sibling, ADR-0047)

The detail pane's **Chart** tab carries the security's derived metrics under
the price history they describe: **SMA-50** and **SMA-200** with the latest
close's distance to each — drawn as the chart's second and third series, so a
crossing is visible and not something to be reconstructed from two numbers —
plus **volatility**, the **maximum drawdown**, **momentum** and the distance
to the **52-week** high and low.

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

### Halving cycles on the chart (ADR-0059, ADR-0060)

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
no fallback ([Home Deployment](home-deployment.html)). It must use `https`,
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
  stands where it covers no other, inside the plot), each cycle's top ▲ and low ▼ with its date and
  close, and the two bands. **Segments** switches the lines between them:
  **Top ↔ low** is on, **Top – top** and **Low – low** can be added. Each
  segment carries its days and its change; a line never runs past the last
  top or low, it continues from there as a cone into its part of the band.
- **Aligned** lays the cycles over each other from their halving, each
  indexed to its halving day's close on a log scale, the running cycle
  drawn strong, with the next low's band in cycle days.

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
it. Its low is only "so far" until the cycle closes at the next halving.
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
low; the next top from the next halving, from the last top and, once the
running cycle's low is final, from that low). A part's time runs from its
starting point plus the shortest to plus the longest such interval in the
stored cycles. Its price runs from the last cycle's factor ("the shrinking
stops") to that factor shrunk once more at the same rate ("it goes on as
last time"). The band is the **hull** of its parts, and where the parts'
price ranges overlap, the chart shades **both ways**. A part needs at least
two past observations; with only one, a band would be a point. The
disclosure **Bands and their parts** lists each band and each part with
where it is read from, its n, its window, its price range, **Where the ways
agree** and its state, or why a part is missing ("waits until the open
window's top anchors (a fall of 20 %)"). A state is read from the stored
closes: **open** before the window starts, **running** while it has started
and no close has entered the band, **reached** once one has, **missed** when
the window ended without one.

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

**The cycle card on the Overview.** Every security with the view gets a
card "‹Name› cycle" (for example **Bitcoin cycle**) on the Overview, ordered
by name: the **Next low** and the **Next top** with their windows, price
ranges, states and their parts' n, under the sentence that the range is
not a forecast. **Open in chart** opens the security's chart with cycles on
and the range **Cycle** in one click.

**Privacy mode** hides the prices, because a price is an amount: the chart stays in its percent view
as every security chart does, a top's or a low's label names its month and
no close, a band's label its kind, dates, agreement and state, and the price
ranges in the disclosure and on the Overview card are bars. Days, changes,
factors, n and states stay, and **Aligned** keeps its index axis.

The same cycles reach an agent over the API and MCP
([API and MCP](integration/api-and-mcp.html#halving-cycles-and-the-chain-source-fr-58-adr-0059-adr-0060)):
`GET /api/v1/securities/:security_id/cycles` and
`portfolixir.securities.cycles`, with every rule in the payload.

### Bonds: master data and key metrics (ADR-0052)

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

**No yield from a price per unit.** While no quote is stored and the last
own trade price is **at most 5**, both yields read *not computable* with
the reason "trade price … per unit, not percent of face": a bond bought at
0.984 per unit was booked with its nominal as the quantity, and 2.5 ÷ 0.984
would read as a yield of 254 %. The limit is the two-scales band below
mirrored, 100 ÷ 20. A stored quote is a percent price at any level and is
always used.

**Priced on two scales.** If an export booked a bond's nominal as its
quantity, every money figure of the bond — value, gain, weight — is a
hundred times too high from the first quote on, and the TTWROR cannot show
it. A bond whose latest stored quote is 20 to 500 times a booked price
per unit — a buy's, or a priced inbound delivery's — (quotes near 100,
bookings near 1) is therefore named in a **problem** note at the top of its
Overview, with the quote, the booking and a link to its **Transactions**
tab, where the quantity is checked against the nominal on the statement;
and in the **data-quality** panel of Wealth → Holdings, where the total it
inflates is read. Nothing is converted: the
figures stay as booked until the bookings are corrected.

The **reverse case** is named too (issue #1068): stored quotes near 1
beside bookings near 100 — a latest quote 1/500 to 1/20 of a booked price
per unit, and itself at most 5. The quotes are then not percent of face,
and the bond counts a hundred times **too low** in every total. Wealth names
it in a problem note of its own, each name linking to the security's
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

### Dates tab (the security's calendar, ADR-0048)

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

### Research tab (the security research log)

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
characters is never printed in full (ADR-0056 E2).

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
open the Overview's line at all, issue #1417), and a retired holding leaves the Wealth page's data-quality rows
for a stale quote, a trade price and no price at all, because its stopped
feed is expected. The *Missing FX* reminder keeps it, because a missing rate
still breaks the valuation. The performance figure no longer counts its
stale quote as a market observation, so a later booking restates the basis
instead of reporting the gap as return, which can change past TTWROR figures
(#610). **Reactivate** in the same menu undoes it. Your agent retires a
security with `portfolixir.securities.update` and `is_retired`.

### Predictions tab (the security's recorded calls, ADR-0055)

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
them among what blocks. How all calls score together is on
**Wealth → Predictions**.

## Accounts and Depots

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
Anleihen (Coupon-Cash)") and in Wealth's cash table. An account whose name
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
cash account together. Every change is written through the audit-journaled
bucket context; trying to add a second scope bucket is rejected with an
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
steering — see the [Buckets & Views Guide](guides/buckets-and-views.html).

### Rename, merge and delete (ADR-0050 §4, §7, §8, §10)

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
   both balances and their sum, the bookings that move, the transfers
   between the two that are dropped (they cancel out once the two are one),
   the linked depots that move, and the set balances that are adjusted —
   each with its date and its value afterwards — or dropped. For depots it
   shows each affected position's quantity, average cost and *Realized
   (moving avg.)* — the depot's result by moving average — before and after,
   and a split whose rounding differs once both histories are combined.
   These figures fold every booking of the security in every depot of the
   portfolio, as Wealth's holdings do (since Sprint 35, issue #1511): shares
   transferred in from a third depot carry the cost they had there, where
   they used to stand at a cost of 0, and a booking dated after today is not
   in the figure until its date. Every other depot whose position the
   merge changes is listed as well, *security in depot* with its quantity
   and average cost before and after: shares a third depot received by a
   transfer from either depot carry that depot's average cost, which the
   merge restates, and removing a duplicate transfer changes the third
   depot's holding. A booking of such a security changed in
   any depot while the preview is open stops the merge, as a change to the
   two accounts does (below). The
   realized gains by FIFO (Cash flow → Trades, a security's Trades tab) do not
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
cause it — and one whose set balance still carries an import hash from
before the import-hash check: the dialog names each set balance and booking
by account, date and number, and says what to change. There is no unmerge; the merge
record and the audit journal show what a merge did, and **Merges** below
lists every merge.

**Delete** removes an account only when nothing references it — no booking,
and for a cash account no linked depot — and asks once, naming the account.
An account with bookings is not deleted: *Cannot delete* says what it still
has and offers **Merge into…** instead, which is how an account with history
goes away. A delete that meets a change made at the same moment deletes
nothing and says so; try again.

### Merges (ADR-0050 §12)

After the table of depots and cash accounts, **Merges** lists every merge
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
  dropped*, *split collapsed*), set balances, former names, quotes,
  classifications, position buckets and the like — then the choice you made
  for equal bookings and, for a security, the ISIN where the source
  carried one (#1067), and the check the merge
  passed (*Balance confirmed on 211 days*; *nothing to check* for a merge
  whose source moved nothing, whatever its kind);
- **by**: *Operator* for a merge made on these pages, *Agent* for one an API
  or MCP token made.

[![The Merges list opened: six merges of depots, cash accounts and a security, a target deleted since and a target now in a later merge's survivor, and a security merge's result opened into its bookings, ISIN, choice and check](screenshots/merges.png)](screenshots/merges.png)

*Merges on the synthetic demo dataset, in the German interface.*

The date in a survivor's *merged from … · date* line, and in a security's
*merged on … from …* basis line, opens the list at that merge's result; a
merge older than the newest 100 is said to be past the list. The
list is read-only: there is no unmerge, and nothing in it writes. With no
merge yet, it says where one starts — **Merge into…** in the row menu of
every account, depot and security. On a phone each merge is two lines,
*source → target* over *date · kind · by*, with the result beneath.

Your agent reads the same records with `GET /api/v1/merges` (MCP
`portfolixir.merges.list`), including the removed bookings per reason.

### Portfolio records (compatibility)

Portfolios remain in the schema, the JSON API, and the import path as
**internal compatibility records** only. The **Accounts & depots** page in the
Maintenance group carries a collapsed, read-only **Portfolio records
(compatibility)** panel listing every record — name, base currency, creation
date, source (UI, API, Import, or Seeded, derived from the audit journal) and
the count of bound depots and cash accounts — so records created over the
API/MCP can never become invisible. There is no create or edit UI; the API
write endpoints are deprecated (see
[API and MCP](integration/api-and-mcp.html)) and a follow-up story merges the
records into buckets and views after two releases without external portfolio
writes.

## Transactions and Holdings

### Manual Transactions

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
records the change." This is the human view of a capability the API and the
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
kind stored in another currency than its account's (booked over the API
with its rate, which the form does not carry) opens the drawer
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

[![The delete confirmation for a buy over the transaction history: the booking's date, kind, security, depot and signed amount, the sentence saying the depot holds 10 fewer units and the cash account has 240.00 EUR more, the journal sentence, Cancel and Delete transaction](screenshots/booking-delete.png)](screenshots/booking-delete.png)

*Deleting a booking on the synthetic demo dataset, in the German interface.*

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
An entered quantity larger than the open lots is flagged with the uncovered
shortfall.

### Reading the History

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
with *more* ("Filtered: 1 buy or sell whose cash misses its quantity × price,
fees and taxes — so the cash balance and the cost read different amounts.
State the cash in the booking form (Edit): …. Nothing is changed
automatically."); its actions hold **Show all bookings** and, for splits of
one security, **Record split** on that security. The split note names each
portfolio the split misses and the shares it held before the date.
`?dq=cash_mismatch` lists every buy or sell that stores its cash and either
carries no settlement amount or is booked in one currency — the trade's, its
cash account's and its security's — whose cash misses quantity × price with
its fees and taxes. Since Sprint 35 (issue #1493) a settlement amount takes
such a one-currency trade neither off the list nor past the rule when it is
corrected: it exempts only a trade across currencies, which *The cash and
the settlement agree* (below) checks. Editing a trade across currencies so
that it is booked in one currency — another security or cash account —
shows the amount field with its stored cash; the save checks it against
the figures and drops the trade's settlement figures. Each row's
amount gets a second line with the figure the check compares: *from its
figures: 816.00* (quantity × price with fees and taxes, beside a stored cash
of 806.00) or *settlement amount at its own rate 0.93: 1,860.00 EUR* (the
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
with issue #803: it duplicated Wealth → Holdings. Its column picker moved
with the holdings, to **Wealth → Holdings → Positions** (issue #814).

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

### Holdings Calculation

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
moves quantity at zero cost, since no own purchase cost is known for it.

**A booking counts from its date** (#1509; ADR-0004, amendment of
2026-12-03). A booking dated after today — a value-dated deposit, a buy
that settles next week, or a mistyped year — is stored and imported as
before, but no balance, holding, cost basis or total shows it until its
day, exactly as the performance chart applies it only on its day. So the
Wealth page's total with cash and the chart's last value state one amount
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
the amount; a note, a fee or a date changes neither. Both are prefilled from the stored exchange rates on or before the
booking date and say so — a suggestion, the broker statement wins; with no
stored rate the block says that too and waits for the statement's figure. The
price is entered in the security's currency, fees and taxes in the account's.
Saved, the booking is in the security's currency, and its cash amount is
computed from the settlement, fees and taxes, so the form never produces a
booking the rule below refuses. A trade worth nothing (a free allotment at
price 0) books without a cash amount. Editing such a booking to a security in
the account's currency removes its settlement figures and lets the cash follow
the new quantity, price and fees. Before Sprint 15 the form booked such a trade
in the account's currency, reading the security's price as if it were in
euros.

**Correcting a trade stored without its legs** (issue #1335). An import made
before the history backfill could derive settlement legs may have stored a
buy or sell of a USD security, paid from a EUR account, in EUR with no
settlement figures. The drawer opens such a row in the currency it is stored
in: "Price (EUR)", no settlement block, "Currency: EUR", and a note that says
the booking has no figure in the security's currency yet. Saving corrects the
quantity, price, fees, taxes, date and note in EUR and never re-books the row
as USD. Where the backfill can derive the figure, the note names it:
**Backfill historical rates** under Cash flow → *Trades*. Once the legs are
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

## Classifications, Targets, and Allocation

The **Classifications index** (`/classifications`, issue #808) is one row
per tree, and each row says what that tree holds: how many categories and how
many levels it uses, how many of your securities are assigned in it — with the
unassigned count called out beside it — and the target plan it carries, whose
name reads under the tree's name and whose status is the short word in the
row's right-hand slot. The row itself opens the tree; the kebab at its end
carries Open and, for a custom tree, Delete; **+** in the heading creates a
new one. With no trees at all the index says so rather than rendering an
empty list.

**Deleting a classification, a category or a view says what goes with it**
(issue #894). **Delete classification** in the tree's head (or **Delete** in
the index row's menu), the **×** on a category's row, and **Delete** in a
view's row menu on the Views page each open one dialog, the booking delete's,
instead of the browser's own question. The dialog names what you chose — a
tree with its categories and levels, a category with its classification and
positions, a view with its rule, positions and accounts — and lists what the
delete removes, read from the delete's own dry run, one line per kind with its
count: *The delete removes: 6 categories, 9 security assignments, 2 target
plans, 18 target weights* (a category counts the ones below it: *“Stability”
and 1 category below it*; a view its plans, targets and snapshots). A kind
with nothing in it gets no line, and a delete that takes nothing else says
*Nothing else is removed with it.* Below that: what stays (the securities, and
their bookings and quotes) and that the audit journal records each deletion
with every value, none of which can be restored. **Cancel** (or Escape) closes
it; the red button deletes. The button deletes only what the dialog listed:
if something changed while the dialog was open — a security assigned in the
meantime, a plan or a snapshot added — nothing is deleted, a note says so,
and the dialog shows the new list to confirm again. When a policy rule reads
what you chose, the dialog says so before you click anything: it is titled
**Cannot delete**, names each rule with its status and view, and offers only
**Close**. Your agent asks the same question with `dry_run=true` on the
delete (see [API and MCP](integration/api-and-mcp.html)).

Securities can be organised into **classification trees**. Custom trees are
free-form folders with colours; built-in trees for **asset class** and
**currency** are derived from each security and always present. Built-in
tree names display through the locale (issue #729 — DE *Anlageklasse* /
*Währung*), keyed on the tree's stable key; your own trees keep the name you
gave them in every language. The asset-class
tree is an editable taxonomy: a security's class is seeded from an inferred
default and corrected by dragging it between categories. A security moves
only onto a class, never onto a group of classes (issue #1494): *Leverage
products* and *Investment products* group classes and are none themselves,
so a move onto one is refused, nothing is stored, and the page says why in
its result line, which takes the focus: "Not moved: “Leverage products”
groups asset classes and is none itself. Pick one of its classes: Warrant,
Knock-out product, Factor certificate." A security a move stored with a
group's key before this refusal is listed, never rewritten, by the
data-quality set *Asset class outside the set* (see *Deep-linkable
filters*).

A tree has at most 32 levels. **Add** under a category on level 32 is
refused at the top of the page, naming the parent you picked, the level the
new category would have taken and the bound; the form keeps what you typed
(issue #940). The API refuses the same for a category it would create or move
below level 32.

To **move** a category, open its edit form (✎) and pick another **Parent**
(*Übergeordnet*), or "— Top level —"; the category takes its sub-categories
and assignments with it (issue #1211). The list leaves out the category itself
and everything below it. The page answers where the category now sits and
opens the new parent's branch; a move whose sub-tree would reach past level 32
is refused the same way **Add** is.

Each portfolio can store a **target weight** per category (a fraction of the
portfolio, for example 25%). The **allocation** breakdown then compares, per
category, the actual weight (its share of the valued positions) against the
stored target and reports the **drift** — actual minus target (positive =
overweight, negative = underweight; ADR-0023), both as a weight and as a
base-currency amount, i.e. how much to sell (positive) or buy (negative) to
reach the target. Securities held but not
assigned in the chosen tree are summed into an unassigned bucket. Only the
targets are stored; the actual side is derived from the live valuation on read.

A plan does **not** have to add up to 100%. Leaving it short on purpose — say,
because one satellite category is deliberately not fully used — is a legitimate
plan, and the gap is shown as an **unallocated remainder**: a named part of the
plan meaning "this share is deliberately not steered", not a mistake. Drift is
then measured against the portion you actually steer, so the unallocated share
is not spread across the categories that do carry a target as deviations you
cannot act on. A warning is reserved for the two states that really are wrong:
a plan summing to **more** than 100%, and a position-vs-category conflict.

Each category on the **Classifications** page also states what it **cost**, what
it is **worth** now and what it has **made** — in euro and as a percentage. The
percentage is money-weighted: the sum of the results divided by the sum
invested, never the average of the members' own percentages, which would let a
tiny position at +300 % dominate a category that is flat in money.

Read the basis, stated once above the tree: these figures cover **the positions
filed in the category today**. They are a statement about the current
composition, not a period return — moving a security between categories moves
its whole result with it. A position whose result cannot be derived (no usable
price, or no exchange rate to your base currency) is left out of **both** sides
of the sum and counted in the "covered of total" marker, rather than counted as
zero, which would quietly understate the category. **Cost** is what the shares
cost without the buys' fees and taxes, so the result is before them; a closed
trade's cost on a security's Trades tab includes them (issue #1212). The
basis line's ⓘ says so.

A position is valued the way **Wealth** values it: at the newer of its
latest quote and its last own booked price (issue #1368; #1508). A security
row valued at its trade price says "at trade price" beside its value, and the
basis line ends on the rule ("prices: the newer of the latest quote and the
last own booked price"), so a category's cost, value and result add up to what Wealth shows
for the same positions. Only a position with neither a quote nor a trade of
its own has no usable price. Such a position is left out of the category's
**Value**, not counted as zero: the value is the sum of the priced positions,
with how many it leaves out beneath ("without 1 position"), as the category
result's read leaves it out of its `current_value` (#1362). Only a category
with no priced position shows "—".

The figures follow the tree as you edit it (issue #1110): creating or deleting
a category, assigning, unassigning or moving a security, or moving a category
under another parent computes them again, so a deleted category's securities
no longer count in its parent and the note on left-out positions no longer
names a security that is no longer filed. Searching the tree or switching **Current positions
only** narrows the rows and computes nothing; neither does renaming or
recolouring a category.

The figures are **in EUR**, and the basis line says so first ("in EUR · Result:
today's composition, …"). A position held in a portfolio whose base currency is
not EUR was not paid for in EUR, so it has no EUR cost to add: it is left out of
**Cost** and **Result**, and its cost is never converted, which would state a
cost nobody paid. A note between the basis line and the tree names it with the
category it is filed under and the cost it was paid, in its own currency — "1
position is not included in “Cost” and “Result” because its cost was not paid
in EUR: Harborline Freight Inc (Platforms), cost 1,500.00 USD. It is included in
“Value”." The last sentence appears only when the **Value** column can value
the position. A security held in a EUR portfolio and in one outside EUR is left
out whole, with both costs ("cost 1,000.00 EUR + 1,500.00 USD"). The same note
names every other position the figures leave out, with its reason in words; past
one position it gives the count and lists them behind a disclosure. When nothing
is left out there is no note. Over the API, the screen's read across every
portfolio is `GET /api/v1/category-results`, and the view read (`GET
/api/v1/views/:view_id/category-results`) applies the same EUR rule (#1091).
Every form of the read lists each excluded position per category with its
reason, and once per tree in `excluded_members`, with the category it is filed
under and, when only its currency keeps it out, its cost in the currency it
was paid in — the list this note shows.

**The figures follow the view you pick** (#1091). Under the tree's name sits
the view switcher Wealth has — **Everything**, one chip per view, and
**Views** — and it is the screen's one scope. Pick a view and every figure of
a category row reads it: **Positions** and **Value** count only the positions
the view holds, and **Cost** and **Result** are that view's result across
every portfolio, in EUR, under the same rule — the read `GET
/api/v1/views/:view_id/category-results` answers, so the screen and the agent
never disagree. The basis line names the view first ("View Long-term · in EUR
· Result: …"; "View Everything" with no view picked), the note above names
only what the view's figures leave out, and the plan editor below edits that
view's plan. A member of a category that the view holds none of — held in an
account outside the view, or no longer held at all — is hidden with the
"current positions only" toggle and counted beside the category's name as
**+N not in the view**, where Everything counts **+N without holdings**.
**Unsorted** follows the view the same way: it counts and values the unsorted
positions the view holds and counts the rest beside its name. Like the
categories, it follows the "current positions only" toggle in every scope:
under Everything it counts and values the unsorted positions still held and
counts the others beside its name as **+N without holdings**; with the
toggle off it lists every unsorted security. A view whose buckets
match no account says so above the tree, in Wealth's words, instead of
leaving every row at "—". A chip is a navigation, as on Wealth: the view you
pick here is the active view on Wealth too, and the other way round. A dot on
a chip marks a view that carries a plan for this tree — the plan the editor
below shows, active or draft; a cash target alone is not a plan of this tree
(Wealth's chips keep their own rule, below). If the view is deleted while the
page is open (in another tab, or over the API), saving, creating or deleting
a plan writes nothing: the page falls back to Everything and says so, and the
answer at the top of the page names the view and says that nothing was saved
(created, deleted).

> **Per-position targets (ADR-0030, #481).** Target weights can now be set down
> to an **individual position** (a security under a category), not just per
> category. Positions are the source of truth: a category's *effective* target
> rolls up from its positions (their sum), and if a category also carries its own
> explicit weight the mismatch is surfaced rather than silently dropped. This
> first slice ships the data model and the **API/MCP** surface — set a
> position target by adding a `security_id` to a target entry, read the position
> rows and category roll-up via the position-targets endpoint/tool (see the
> integration guide). If a security is later reclassified or unassigned, its
> position target keeps counting under the category it was filed under and is
> flagged as *stale* in the position-targets read — re-file it to move the
> weight. Since slice 2a the **allocation view displays** position SOLL/drift —
> including positions not yet held (IST 0, *not held* marker) — and the
> category rows steer by the effective roll-up. Since Sprint 15 the plan editor
> on the Classifications page takes position targets as well (see "Position
> targets in the plan editor" below); an even-split auto-distribution is not
> planned.

### Editing a target plan on the Classifications page

Target weights are not global: a **target plan belongs to a view** (see ADR-0020).
A plan is edited on the **Classifications page**, in the **Target plan**
section of a custom tree's detail pane. It edits the plan of the view the
screen reads — the one picked in the view switcher under the tree's name —
and its head says which ("for view Long-term" beside **Target plan** / German *für
Ansicht Langfrist*; "for view Everything" with no view picked, the
portfolio-wide plan that behaves like a single global target set). Since
#1091 the section has no selector of its own: picking another chip loads that
`(view, classification)` plan's stored weights and cash target — Everything
and each named view carry **independent** plans, so the same tree can hold a
different 100% plan per view, or none.

The states are:

- **No plan yet.** The section shows an empty state with **Create plan**
  (*Plan anlegen*) and, when another view already has a plan for this tree, a
  **Copy from another view…** (*Aus anderer Ansicht übernehmen…*) picker that
  prefills the editor from that source plan; the no-view plan is listed as
  **Everything**. Nothing is written until the plan is saved.
- **A plan exists.** Each category gets a **Target %** input and there is a
  **Cash** target input below them; **Save plan** writes the whole
  `(view, classification)` plan at once. A live **Σ** footer sums the category
  weights plus the cash target, updating on input: a ✓ at exactly 100%, a ✗
  with the yellow mismatch cue above 100%. A plan under 100% is a choice, not
  an error (ADR-0040): the Σ carries no mark, and a muted last row **Not
  allocated** (*Nicht verteilt*) shows what the plan leaves unallocated. A
  parent category whose
  children carry weights shows their sum beside its name (**children Σ**),
  in the mismatch colour when it disagrees with the parent's own weight; it
  follows every input as the Σ footer does (a child that follows its position
  targets counts with their sum), and it never blocks saving.
- **Delete plan** (*Plan löschen*) removes the view's plan; the Wealth page
  then falls back to **actual-only** (no target, no drift) for that view.

Weights are entered and shown as **percentages** (e.g. `60`), stored as
fractions in `[0, 1]`. Inputs are labelled and keyboard-focusable, and the same
plan is equally reachable over the API/MCP target endpoints with a `view`
parameter.

**Position targets in the plan editor** (issue #481, Sprint 15). Each category
with assigned securities offers **Positions (n)** beside its name; it opens the
category's securities as rows of the same table, each with its own **Target %**
input — the same form, one **Save plan**, one live **Σ**. A category opens by
itself when any of its positions carries a target. Once a position under a
category carries a target, the category's own field turns into a dashed,
read-only **Σ positions** figure: the category *is* the sum of its positions
(ADR-0030 §2), and the Σ footer counts that sum in its place. Saving writes the
category's own weight to that sum too, so the Wealth page's "position targets
and category weight disagree" note is resolved by saving here. **An empty
position field means "no position target"** — never zero: clearing a stored
position's field and saving deletes that target and hands the steering back to
the category, while `0` is a target of zero and is kept. Closing a category's
positions only hides the rows; their values still save.

A save is **one transaction**: a refused save — a target above 100 %, a
security filed under a category it no longer sits in — changes nothing, the
clears included. A target more precise than four decimal places in percent,
or outside 0–100 %, is refused with its row named first — "Position target of
“…” under “…”: at most four decimal places in percent", "Target of “…”: must
lie between 0 and 100 %", "Cash target: …" (issue #945) — and the inputs set
no range or step of their own: the store, not the browser, decides, so the
refusal on screen is the one that names the row. The answer to a save
stands at the top of the page. A refusal is brought into view and takes the
focus, and the input it names is marked as invalid until the next answer;
dismissing the refusal returns the focus to that input. "Plan saved" shows
there without moving the page. When a save
clears a category's **last** position target and no weight is typed for the
category, the category's weight that only followed
their sum is removed with them, so the category is left without a target rather
than holding a figure nobody typed. A **stale** position row (its security was
moved to another category since) still shows where it was filed; sent back
unchanged it is left as it is, and changing it is refused with the reason —
clear it there instead. **Copying a plan from another view** copies its position
targets as well.

### Plan versions: duplicate, draft, activate

Since ADR-0027 a plan is a **named version** with a status — *active*, *draft*
or *archived* — and a scope carries at most one active plan. This is how a
strategy is restructured without losing the old plan:

- **Duplicate plan** (*Plan duplizieren*) copies the current plan (category
  and position target weights and cash target) into a **draft**; the editor
  switches to it and a
  **plan version picker** takes the plan's name's place in the editor's
  version row, beside **Duplicate plan**, once a scope has more than one
  version.
- Editing and saving a **draft** never touches the active plan — the Wealth
  page keeps following the active plan, and a hint in the editor says so. The
  **cash target** row shows the active steering value (counted into the Σ
  check) but is locked while a version is edited, with a visible note: the
  cash quote stays with the active steering until the switch (v1).
- **Activate this plan** (*Diesen Plan aktivieren*) swaps the draft in; the
  previously active plan is archived in the same transaction, so old and new
  plan stay side by side for reference.
- An **archived** version is **read-only**: it steers nothing, so its target
  inputs are disabled and **Save plan** and **Copy from another view…** are not
  offered. A note says so and carries the two ways back: **Activate**
  (*Aktivieren*) makes it the active plan again, **Duplicate as draft** (*Als
  Entwurf duplizieren*) copies it into a draft to edit. The API refuses the
  same write ("is archived: activate it, or duplicate it into a draft"), by
  the same rule.
- **Rename** (*Umbenennen*) renames the selected version — e.g. to drop a
  "(Entwurf)" suffix after activation.
- **Delete plan** on a draft or archived version removes just that version,
  with its category and position targets; on the active plan it keeps its
  ADR-0020 meaning (the scope falls back to actual-only).

Every plan write is recorded in the audit journal.

> **Migration note (ADR-0020).** The move to per-view plans is **loss-free**:
> any pre-existing target weights and the former portfolio-wide cash target
> become the **Gesamt** plan (`view = null`). Nothing changes in behaviour —
> the existing setup simply appears under *Gesamt*, and the Wealth page reads
> it under the **Total** view exactly as before. Named views start with **no
> plan** until one is created or copied. *(Since #1091 every screen calls
> this no-view scope **Everything**, German **Alles**.)*

To keep a position **out of the allocation steering basis** while it still counts
toward total wealth — for example a Bitcoin held as a long-term store of
value rather than part of the steered mix — tag the security with a **bucket** and
**exclude that bucket from the strategy view**, then read allocation under
that view. The position then falls outside the view's scope: it disappears from
the 100% and the drift table, raising every other category's actual percentage
consistently, while total value, holdings, and performance (read without the
view) are unchanged. (This replaces the former per-security "excluded from
allocation targets" flag; see ADR-0013/ADR-0018.)

Classification trees are **hierarchical**, and the allocation rolls them up: a
position assigned to a sub-category counts toward that sub-category **and every
parent above it**. So if *Growth* holds a 50% target and holdings are assigned
only to its sub-categories (*Tech*, *Emerging*, …), *Growth*'s actual
weight is their sum — not 0% — and its drift is measured against that sum. The
drift table lists categories in tree order with sub-categories indented under
their parent; because each parent already includes its children, the displayed
actual percentages add up to 100% only across the leaves (plus unassigned),
not across every level.

Targets stay **loose on purpose**: a weight can be set at the top level and at
sub-levels without the app forcing them to add up. To keep that freedom while
making divergence visible, the Wealth page shows two **advisory consistency
hints** — read-only, never blocking a save:

- A subtle line under each parent that has child targets reads
  *subcategories: X% of Y%*, where X is the sum of the direct children's
  targets and Y is the parent's own target. It turns **yellow** when X and Y
  differ.
- The allocation header shows *Σ target top level: Z%* — the sum of the
  top-level categories' targets **plus the cash target** — highlighted when Z is
  not 100%.

Equality is checked exactly (to the stored weight precision), so a hint only
highlights when the numbers genuinely differ. The hints are guidance only; the
target save path is unchanged and never rejects freely chosen weights.

**Cash is part of the allocation.** A portfolio can store a **cash target**
(`cash_target_weight`, e.g. 5%) — the target share of cash inside the same 100%
basis as the categories. With a cash target set, the allocation's 100% basis is
**securities (within the active view) + the deployable cash** (free-cash accounts
with a non-negative balance). The drift table then shows
a dedicated **Cash** row in its own neutral colour with the cash actual, target
and drift, the sunburst gains a cash segment, and every category percentage
shrinks accordingly once cash joins the basis. Set the cash target in the plan
editor's **Cash** input on the Classifications page (per view), or over the API
(`PATCH /api/v1/portfolios/:id`) or MCP (`portfolixir.portfolios.set_cash_target`),
or clear it with `null` to stop steering a cash quote.

**Currency allocation: cash by currency.** When the active classification is
the built-in **Currency** tree, each cash account's balance is attributed to its
own currency bucket instead of appearing as a separate "Cash" lump: EUR cash
flows into the EUR category, USD cash into USD, and so on. Foreign-currency
balances are converted to the base currency via the EUR hub before being added,
so the percentages stay in the portfolio base currency. The total basis
(securities + deployable cash) is unchanged — only the *attribution* of cash to
a currency category changes. This gives a complete view of currency exposure
including cash without a separate row. The asset-class view is unaffected:
it keeps cash as its own **Cash** steering row.

## Exchange Rates and Valuation

Portfolios can hold securities and cash in several currencies. Exchange rates are
stored against a EUR hub (with European Central Bank sync), and other pairs are
triangulated through it. The live portfolio valuation converts each position's
market value and each cash balance into the portfolio base currency.

**The historical rates arrive by themselves** (issue #1120). The scheduled
sync fetches the day's rates only. When a booking, a cash account or a
held security in another currency is dated before that currency's earliest
stored rate — typically a history imported from Portfolio Performance,
including a dollar share bought from a euro account — the instance
fetches the ECB's historical series by itself, once, in the background:
after it starts (right after the day's rates) and after an import. Nothing
has to be pressed, and the import does not wait for it. Once it has run, the
history is valued from its first day, and no first rate lands in the result
as a jump. It cannot when there is no network, when background fetches are
off (`PORTFOLIXIR_BACKGROUND_FETCH=off`), for a currency the ECB does not
publish, or for a booking before 1999, where the ECB's series begins. Such a
balance then counts zero until its currency's first rate and is named under
the contribution table (see *Contribution by position*). A currency the ECB
does not publish, and a booking before 1999, are fetched for once; the
instance does not try again on every start. Without a network it tries
again at the next start or import. By hand, **Backfill historical rates** in
Cash flow's exclusion notes, or `scope=history` on the exchange-rate sync
endpoint and MCP tool, fetches the same series.

**A first import's trades get their settlement legs from the same run**
(issue #1196, ADR-0015). An import stores the two legs of a dollar share
bought from a euro account (800.00 EUR and 1,000.00 USD at 1 EUR = 1.25 USD,
rate 0.800000) only when the rate for its date is already stored; on a fresh
instance it is not yet. Once the history backfill, by itself or by hand, has
stored rates, the same run derives the legs of every buy and sell booked in
its account's currency with none of them stored. The trade amount is read
off the cash the booking moved (for a buy, that cash less its fees and
taxes; for a sale, plus them), or is quantity × price where no cash amount
is recorded, and is converted at the stored rate of its date: exactly what
the import stores when the rate is there. Each derived booking is journaled
under the system actor `settlement_backfill`. A booking that already
carries a leg, or is priced in a third currency, is not touched, and
neither is one that gains a leg or is deleted while the run works; a
booking whose date still has no rate keeps none and is counted. Two cases
keep a trade without its legs until the next backfill by hand or the task:
an import applied while the backfill is storing its rates, and rates that
arrive through the daily sync, which derives no legs. A booking the ledger
refuses stops the derivation; the rates stay stored. After the automatic
run has stopped, it does not try again by itself (its currencies count as
fetched), so the rest is derived by a backfill by hand or by
`mix portfolixir.backfill_settlement_legs`. Such a trade then reads
unavailable, never wrong.

Every held position is valued at its **price on today**, the one rule the
performance chart also reads for each day (ADR-0010, amendment of
2026-12-03; issue #1508): the **newest observation** dated up to today wins
— a stored close, an own buy or sell at its price **in any portfolio**, or a
delivery booked at a price where nothing priced the security before it —
and on one day a close wins over a booking's price. A buy or an inbound
delivery booked at 0 — a free allotment, a spin-off — is no price, as a close
of 0 is none: the position keeps its close, or stays unvalued without one. A
sale or an outbound delivery at 0, a write-off, still prices what is left. A
buy or sell is a price
observation, exactly how Portfolio Performance seeds prices from bookings,
so a freshly imported portfolio is not valued at zero while quotes are still
being fetched, and a position bought or sold after its last close is valued
at that trade's price until the next close. The bookings are deliberately
those of every portfolio: the portfolio totals and the security detail
resolve prices with the same semantics, so the two screens can never
disagree about whether a price exists. Because the valuation and the
performance chart read the same rule, Wealth's total and the chart's value
for today agree. Positions priced by a booking carry `price_source: "trade"`
in the API and are counted in `trade_priced_count`; the Wealth page flags
them as a data-quality hint and the security detail states the price it is
valued at.

A quoted position whose feed has stopped is the quieter case: its last close
keeps valuing it as if it were today's. Every position therefore carries the
date its price is from (`price_date` in the API), the valuation counts the
held positions whose quote is older than the data-quality threshold
(`stale_priced_count`), and the Wealth page's data-quality section names
them with that date and the remedy: mark the security **retired** if its
listing ended, or sync its quotes — and once retired, the holding leaves the
count and the finding, because its stale close is then expected. The same
threshold marks the price wherever it is read: a quote older than it renders
"stale · date" under the price in the securities list row and in the
security's header, and beside the value in the Wealth positions table, in
attention tone with the glyph and the word, and the day change reads "—"
rather than a change computed from a stale close. The retired flag is also what the
performance figure keys on — a retired position's stale quote no longer
counts as a market observation, so a later booking restates the basis
instead of reporting the gap as return (ADR-0010, amendment of 2026-09-15).
A delivery that carries a booked price is valued at that price in the
performance walk, so a total loss booked out at 0 shows as the loss it is.

A position with neither a quote nor a trade price, or with no rate path to
the base currency, is reported as unvalued, so a missing price or rate never
silently distorts the total or the weights. The two cases are reported
honestly and separately (`unvalued_reason` in the API): **no price at all**
(nothing resolves — no quote and no own trade), or **price known but no
exchange rate stored** — the native price is still shown with its currency,
and syncing exchange rates brings the position into the totals. A position
with a price but no exchange rate counts as *not valued* in base-currency
totals. The security detail shows the matching status line ("Not counted in
the portfolio totals — …"), so both surfaces explain a missing value the
same way.

## Cash and cash quote

Cash is part of the portfolio, not an afterthought. Each portfolio has one or
more cash accounts, and the live valuation reports the **total cash**, the
**total including cash**, and the **cash quote** — cash as a share of the whole
portfolio — liquidity and dry powder at a glance, converted
into the portfolio base currency.

A depot's settlement cash stays up to date on its own: buys, sells, dividends,
interest, fees and taxes move it as those transactions are recorded, so the
cash that belongs to investing needs no separate upkeep.

For external accounts (a current account, savings, a business account), the goal
is visibility without bookkeeping. Instead of mirroring every booking, an
account's **balance is set directly** — the figure the banking app shows,
entered as a dated **snapshot** (the per-row **Set balance** dialog on
Accounts & depots, `POST /api/v1/cash_accounts/:id/balance`, or the
`cash_accounts.set_balance` MCP tool). The balance then anchors to that amount,
and only bookings dated strictly after the snapshot change it; so moving money
between own accounts needs no transfer entry — each balance is simply restated
now and then. The amount may be negative (an overdraft), and the same
snapshot can later be filled automatically over the API (a script or a read-only
bank export) — without turning Portfolixir into a banking app. This follows the
design recorded in
[ADR-0009](decisions/0009-cash-as-balance-snapshots.html).

Each cash account carries a **liquidity role** (the selector sits next to the
account on the Accounts & depots page, and the ⓘ on its column head — in
the card layout, where the head is hidden, the label *Liquidity role* stands
beside the selector with the ⓘ next to it (#1085, #1145) — says in one sentence how each role
counts; the API/MCP field is `liquidity_role`). It is
one of three values: **free cash** (the default — genuine deployable cash),
**credit line** (an overdraft or Lombard facility, whose negative balance is a
liability and whose unused headroom is never liquidity), or **reserve** (a
visible but excluded bucket, e.g. a business account). Only free-cash accounts
with a non-negative balance count as deployable cash and enter the cash quote;
a credit line never counts (even when its balance is positive — type beats
sign), and a reserve is always excluded. Every account still shows in the total
cash, so a drawn credit line correctly reduces net worth, but the quote is
computed over deployable cash only and never reports fake liquidity. The
Wealth page mutes non-deployable rows and labels them with their role.

## Overview Page

The first entry of the menu's **Dashboards** group (the start page, `/`) is
a **dashboard** (ADR-0062, Sprint 31): its cards are **widgets**, each one
existing read drawn in a frame — its title, an ⓘ with the read's
computation basis, its period mark, a ⋯ menu (the widget's own period),
the figures, and a footer naming the view it reads and the way to the full
screen. The [Widget Catalogue](/guides/widgets.html) shows every widget in
every size it takes, light and dark, with what it draws and its source
route. Since Sprint 32 the dashboard is **one surface**: one rounded
frame with the widgets separated by thin lines instead of gaps, and every
widget built the same way — its head on one line on a wide screen (the
title, ⓘ, the period mark, the widget's own switch, ⋯), its headline
figure as a small label over the figure, coloured only for a gain or a
loss, a warning as one line rather than a box, and a footer of one line.

- **The starters are stored once** (Sprint 32). On the first start of a
  release that brings a starter dashboard, the instance stores it once as
  a dashboard of yours, recorded in the audit journal under the system
  ("dashboard_starters"): this release brings **Overview**,
  **Allocation & targets**, **Snapshots** and **Risk**, Wealth's tabs (each
  stored
  under its English
  name, which you can rename). From then on
  it is yours to rename, change, reorder or delete, and one you deleted is
  never stored again. An instance that already stores a dashboard of yours
  gets no second Overview: it counts as seeded; the other starters are
  stored beside yours.
- **Reading never writes.** With no dashboard of your own (you deleted
  them all), `/` shows the shipped template **Overview** read-only, under the banner
  "Template · shipped, read-only" with **Customize**: that copies the
  template into a dashboard of yours (one journaled write) and opens it at
  `/dashboards/<id>`. Reading the page never writes. With dashboards of your
  own, `/` opens the first in the menu's order and `/dashboards/<id>` the
  one named; an unknown id opens `/`.
- **The scope.** Above the widgets, **Everything ▾** names the view the
  dashboard reads: your default view, else Everything, as the Overview
  always read it. Picking another puts it in the address only
  (`/?scope=<view id>`, `/?scope=total`); your default and the view Wealth
  remembers stay as they are. A widget of a stored dashboard may read a view
  of its own; where that view has since been deleted, the widget reads the
  dashboard's scope and its footer says "Its view no longer exists · reads …".
- **A dashboard's own view** (Sprint 32). A dashboard may hold a view of
  its own, chosen when it is made from a template that asks for one (or
  set by your agent): then every widget on it reads that view wherever you
  open it from, the bar names it with "this dashboard's view" and offers
  no scope menu, and a widget with a view of its own still reads that one.
  Where that view has since been deleted, the dashboard reads your default
  view, the bar says "This dashboard's own view no longer exists · reads
  …" and offers the menu again, and the dashboard's next save forgets it.
- **One period above every dashboard** (ADR-0062 §5, amended 2026-11-25).
  Beside the scope stands your **quick choice** — **1W · this month · YTD
  · 1Y · Max** until you change it — and one button, **Period ▾**, that
  opens the menu with every period: **rolling to today** (1D, 1W, 1M, 3M,
  6M, 1Y, 3Y, 5Y, Max), **calendar** (this month, last month, this
  quarter, last quarter, Q1 to Q4 of this year, YTD, last year), your
  **own periods** and the **years** (this one and the five before). A
  quarter that has not begun is shown but cannot be picked. The period you
  pick is the one every widget that takes one reads; **1Y** is the
  default, as on Wealth. The button names the active period where no chip
  of the quick choice does, and an own period always, with its dates
  beside it. **★** beside a period in the menu puts it into the quick
  choice or takes it out (up to six); the quick choice is stored on the
  server, so every device shows the same bar. **Create own period …**
  opens a dialog: a name (up to 40 characters), a first day, and the last
  day or "today", which grows with every day; **Save and apply** stores
  it and applies it, and its ⋯ in the menu changes or deletes it. Own
  periods are stored on the server and journaled (up to 50), and your
  agent reads and writes them too (`/api/v1/periods`). Escape or a pick
  closes the menu; under 600 px it is a sheet from the bottom edge. The
  address carries the active period when it is not 1Y (`/?period=3m`) and
  takes every key of the period vocabulary, the
  calendar ones too (`/?period=prev_quarter`, "Last quarter"; see "The
  period vocabulary" in the API reference), so a link opens a dashboard on
  its period; a value that is no period, or a quarter or year that has not
  begun, opens 1Y. Your pick is remembered in this browser (as Wealth's
  period and the theme are; the active period is not stored on the
  server, so a phone and a desk can show different ones) and stays when
  you open another dashboard. Under 600 px the quick choice is a strip of
  its own that you swipe sideways.
- **Each widget says which period it shows**, as a small mark on its
  title's line: **3M** while it follows the bar (a screen reader and the
  mark's tooltip say **follows · 3M**); no mark for a widget whose read has
  none (Data quality, Due, Off target, Crashes compared, Bitcoin cycle,
  Sale review, Snapshots), whose ⋯ menu says so; **Total value** follows it too,
  its small size's change line being the period's; and where the widget
  reads its nearest own window instead, both: **Tops and flops** reads
  1D as Day, 1W as Week, 1M as Month, 3M and 6M as Quarter, YTD as YTD,
  and 1Y, 3Y, 5Y and Max as 1Y; this month and last month as Month, this
  quarter, last quarter and Q1 to Q4 as Quarter, last year and a year as
  1Y — so at 3M it says **3M → Quarter**.
- **A widget may pin its own period.** Its ⋯ menu offers **Pin a period
  …**, which opens the same period menu as the bar, for that widget; the
  period you pick there is the pin. An own period is pinned by reference,
  so a change to it reaches every widget pinned to it; where it is
  deleted, the widget reads the bar's period and its footer says **own
  period deleted · follows 1Y**, and the next save of the dashboard lets
  the pin go. The pin is stored in the widget's item
  of the layout (`settings.period`, one journaled write, as an agent's
  `PUT /api/v1/dashboards/<id>` would store it) and drawn in the accent,
  **📌 Max**, so a pinned figure is never read as the bar's. **Follows
  the dashboard (…)** in the same menu removes the pin. The template is
  read-only: its menu offers **Customize** instead. Where the dashboard was
  changed elsewhere since the page read it (another tab, your agent), the
  pin is not written: the page shows the dashboard as stored and says so.
- **Edit** (ADR-0062 §7) on a dashboard of your own switches it into the
  edit mode; the template has none (**Customize** copies it first). Each
  widget gets a handle, a size switch with the sizes its kind takes and
  **×**, and the catalogue **Add widget** opens beside the grid: a tap
  adds the widget at the first free place in its smallest size. Drag a
  handle on the wide grid, or focus it and use the arrow keys (one column
  or row per press) and Delete. **The others make room** (Sprint 32): a
  resize, a move or an add lands where you put it; every widget it would
  cover moves on to the next free place after its own, in reading order,
  and then every widget floats up until no gap is left (a removal closes
  its gap too). The widgets that moved are outlined until your next step.
  Each step is said under the widget you acted on, and to a screen
  reader, with how many made room ("Total value set to size M, column 1,
  row 1 · 7 widgets made room") and **Undo** beside it, which takes back
  that one step, as **Ctrl+Z** (⌘Z) does. Only a step off the grid, the
  41st widget and a widget with no place up to row 200 are refused, said
  at the widget (an add at the catalogue). Where the dashboard draws no
  grid (a phone, a window whose dashboard is under 720 px wide) the edit
  mode offers **up**, **down** and **×** only, since a handle or a size
  would change nothing there; the sizes are set where the grid shows
  them: a reorder swaps the widget's place
  with its neighbour's, or lays the grid out again in the new order where
  their sizes differ. **Reset** discards the unsaved edit; **Done** stores
  it as one write, one journal entry, whatever the number of steps. Where
  the dashboard was changed elsewhere meanwhile (another tab, your agent's
  `PUT`), **Done** writes nothing and shows the stored layout with **Load
  the stored version** and **Keep editing** (the next **Done** then
  replaces the stored version).
- **Rename and delete** (Sprint 34). In the edit mode of a dashboard of
  your own the bar carries the field **Name**, filled with the dashboard's
  name: type another and **Done** stores it with the layout, as one write
  and one journal entry; **Reset** brings back the stored name with the
  layout. A name has 1 to 60 characters, without control characters; a
  name that is refused is said under the field, and nothing is stored.
  The top bar and the menu then show the new name. **Delete dashboard …**,
  the bar's last button, opens the delete dialog the app uses for a view
  or a classification. It names the dashboard, its number of widgets and,
  for a copy, the template or starter it came from; it says that nothing
  else is deleted (bookings, quotes, views, snapshots and saved periods
  stay) and that the audit journal records the deletion. **Delete
  dashboard** in it deletes exactly what it showed: where the dashboard
  was changed meanwhile (another tab, your agent), nothing is deleted and
  the dialog shows it as stored. Afterwards the page opens the first
  dashboard in the menu, or the template **Overview** when none is left;
  a starter you delete does not come back on its own, and **New
  dashboard** makes a new one from the gallery. The template has neither
  control. Your agent renames and deletes over `PUT` or `PATCH` and
  `DELETE /api/v1/dashboards/<id>` (`?dry_run=true` first) and the
  companion's `portfolixir.dashboards.put` and
  `portfolixir.dashboards.delete`.
- **The width decides the layout, never the device.** Once the dashboard
  itself is 720 px wide (an unfolded phone or a tablet, and from about
  1000 px beside the sidebar) the widgets stand on a 12-column grid at the
  places and sizes the layout gives them; narrower, from a 600 px window,
  they stand in two columns, in the layout's reading order (row, then
  column); under 600 px in one column, each the full width. Off the grid an
  **S** and an **M** show what they show on the grid, their parts one
  under the other; an **L**, an **XL** and a "Row" show their **compact
  form**: phone type, one name and one figure per row, rows at least
  44 px tall to tap.
- **The template's widgets**, in its reading order: **Total value**,
  **Data quality**, **Off target**, **Performance**, **Allocation and
  drift**, **Tops and flops**, **Crashes compared**, **Bitcoin cycle**,
  **Sale review**, **Due** and **Snapshots**. The first row is **Total
  value** at M beside **Data quality** and **Off target** at S; **Due**
  and **Snapshots** stand at M, one over the other, beside **Sale
  review**, so no cell stays empty (Sprint 34). An Overview stored before
  keeps the layout it was stored with; **New dashboard** gives this one.
  A widget with nothing to say — no
  finding, no due date, no closed trade, no security with the cycle view,
  no snapshot — keeps its place with one quiet line ("No open points.",
  "Nothing due in the next 30 days.", "No closed sales booked yet.").
- **Distance to high** (Sprint 32, L and XL; for the theme Krypto Lover)
  lists the securities the dashboard's view holds today with their
  distance to the 52-week high, their 52-week high and their largest
  drawdown over 365 days, the farthest below its high first; one whose
  closes do not reach back far enough reads "—" and stands last. Its
  figures are the per-security metrics read (`GET
  /api/v1/securities/<id>/metrics`), in each security's own currency, and
  its ⓘ states how they are measured. It says where a price stands and
  nothing about what to do.
- **Crash chart** (Sprint 32, L and XL; for the theme Pullbacks) draws the
  crash benchmark's stored closes over the widget's period with every
  crash window that falls into it shaded in red and named with its
  decline, the running one stronger ("running −11.2%"); under it the
  period's first and last close, its low and its high. It follows the
  dashboard's period, so a copy pinned to 1M is the zoom. Its windows are
  `GET /api/v1/crashes`'s, its line the quotes route's adjusted closes.
- **Rebounders after crashes** (Sprint 32, L and XL; for the theme
  Pullbacks) shows the rebounders' lists of the last three crash windows
  whose fall has ended side by side, over the dashboard's holdings
  ("In depot", its view's) or the whole catalogue: each security's rise
  from its own low in the window to three months after the window's low,
  highest first, as `GET /api/v1/crashes/<key>/rankings?list=rebounders`
  answers it. A name in more than one list is marked "several" by its
  name only: nothing is added up or ranked across the crashes. Its ⓘ
  names survivorship: what failed and was removed is in no list.
- **The sections of Wealth's tab Allocation & targets as widgets**
  (Sprint 32 W2), each drawn with the code Wealth draws it with, from the
  same read, in the size "Row": **Key figures line** is the line that
  heads the tab — the total incl. cash, the cash quote and the period's
  TTWROR, with the way to all key figures on Holdings; it follows the
  dashboard's period. **Allocation** is the tab's section: tree or
  positions, the sunburst, the drift table with its display-only hints
  ("Sell ≈ 3.20 units", arithmetic, never an order), the drift chips and
  the choice of the tree. Its controls change only that widget while the
  page is open, and nothing is stored; the targets are edited on the
  Classifications page, linked from the plan line. The starter dashboard
  **Allocation & targets** holds the two, in the tab's order.
- **The sections of Wealth's tab Snapshots as widgets** (Sprint 32 W3),
  in the size "Row": **Comparison against a snapshot** is the tab's
  comparison — the real TTWROR since the as-of date against the frozen
  holdings' buy-and-hold, the transaction costs where trades cost
  something, the chart and its table — for the newest snapshot until the
  list picks another. **Snapshot list** lists every snapshot with its
  scope and as-of date; a name picks the one the dashboard compares, while
  the page is open, nothing stored. A snapshot is made and deleted on the
  Snapshots page: **New snapshot →** leads there. The starter dashboard
  **Snapshots** holds the two, in the tab's order.
- **The sections of Wealth's tab Risk as widgets** (Sprint 32 W4), each
  drawn with the code the tab draws it with, in the size "Row": **Own
  rules** (the findings, breached and undetermined first; rules are made
  and changed in the tab's dialog, **Edit rules →**), **Portfolio
  metrics** (also M, the volatility, the drawdown and the risk-adjusted
  return), **Crashes** (the tab's whole section, its window, list and
  securities chosen in the widget; the crash benchmark and the windows set
  on the tab), **Largest single names**, **Concentration risk** (also S,
  the HHI and its track) and **Asset-class caps** with the correlations. A
  threshold or a band is the lens's arithmetic, never advice. The starter
  dashboard **Risk** holds the six, in the tab's order.
- **The starter dashboard "Holdings"** (Sprint 32 W1) is Wealth's tab
  Holdings as a dashboard: its six sections as widgets of the size "Row",
  in the tab's order — key figures, data notes, performance, contribution
  by position, positions, cash accounts. It is stored once, on the first
  start of the release, beside "Overview" (also on an instance that
  already holds dashboards), and is yours from then on; deleted, it is not
  stored again. **In the menu the starters follow "Overview"**: Overview,
  Holdings, Allocation & targets, Snapshots, Risk, then the dashboards you
  made (Sprint 32 W5). **Wealth's tab bar** leads Holdings, Allocation &
  targets, Snapshots and Risk to their dashboards once they are stored;
  Cash flow, Tax and Predictions keep their pages, and Wealth stays under
  Discover as the full view, which each section widget's "Full view →"
  opens.

  [![The starter Holdings beside the menu: Overview, Holdings, Allocation & targets, Snapshots and Risk under Dashboards; the key figures with the value bridge and the data notes](screenshots/starters.png)](screenshots/starters.png)
- **The sections of Wealth's tab Holdings as widgets** (Sprint 32 W1):
  each draws its section with the code Wealth draws it with, from the same
  read, in the size "Row" (the full width, as tall as its content).
  **Key figures** is the total with its split into securities and cash,
  the period's result, TTWROR and IRR on one line, and the value bridge
  start + net flows + result = today with the multiple; the bridge's
  figures are the performance read's own, and where their rounded cents do
  not add up the gap is shown, never moved into a figure (also S and M).
  **Performance** as a Row is Wealth's section: the % or value series and
  the level switch on the widget, for this page only; the benchmark picker
  sets the same benchmarks Wealth uses. **Data notes** stands only while a
  note exists; syncing exchange rates
  stays on Wealth, linked. **Contribution by position** is Wealth's table
  (also L and XL, the largest contributions with their bar). **Positions**
  keeps its column picker, the columns picked once for Wealth and every
  dashboard. **Cash accounts** lists each balance (also S, the cash). Each
  follows the dashboard's period where it has one; an own period stands
  where Wealth offered its custom range.
- **Crashes compared** lists the running fall first, then the others
  newest first, and since Sprint 32 says for each recovered window after
  how many days from its low the benchmark was back at its high
  ("Recovered: after 94 days"); a running or manual window reads "—".
- **The sizes are Apple's widget families** (Sprint 32; ADR-0062's
  amendment of 2026-11-25, point 3): **S** (3 columns by 2 rows), **M**
  (6 × 2), **L** (6 × 4) and **XL** (12 × 4, the full width), each a
  multiple of S. On the grid every row is a fixed 7rem: no row grows with
  its content, so a widget shows what fits its tile and the grid reads as
  calm rows. Where the dashboard is under 900 px wide (an unfolded phone,
  a tablet, a smaller window beside the sidebar) the rows grow with their
  content from 7rem instead, so nothing in a narrower tile is cut. Under 600 px every size takes the full width (two S side by
  side were too narrow on a folded phone; 2026-12-02). A dashboard stored
  before Sprint 32 is read on the families (S stays S, W becomes M, M and
  T become L, L becomes XL, the rows doubled) and arranged as the edit mode
  arranges, and stored so on its next save.
- **"Row"** (Sprint 32) is one more size, for a section of a screen
  placed as a widget: the full width and as tall as its content, every
  widget after it starting below it; on a narrow window it draws its
  compact form, across both columns where the dashboard has two. **Sale
  review** takes it first; the sections of Wealth follow.
- **One content per size** (Sprint 34; ADR-0062's amendment of
  2026-12-03). A size shows the same at every width: the width no longer
  decides what a widget shows. Every widget fills the same parts in the
  same order — its title line, its figure, the figure's line, its
  companions (the course in miniature, or figures side by side), its body
  (a course or a list) and its footer — and on the grid the widgets that
  start on one row set their title, figure and line on the same lines,
  as the widgets that end on one row set their footers. **S** is the
  short form: a figure, its line, the course in miniature or one
  companion, and one link, never a list. **M** adds its companions or a
  short list: **Total value** the period's result, IRR and cash quote;
  **Data quality**, **Due**, **Off target** and **Tops and flops**, each
  with an M since Sprint 34, the three most severe findings, the next
  three dates, the three largest drifts, and the three highest and three
  lowest price returns; **Snapshots** the frozen holdings' return, the
  trading costs since and what it left out; **Key figures** the period's
  result, TTWROR and IRR. **L** and **XL** draw the course, the table or
  the longer list. What does not fit a tile is left out whole — the
  footer's scope first, then a companion, a list's last rows, a table's
  last column —, a note wraps between its words, and only a name may end
  in "…". What each widget shows at each size, with its pictures, is in
  the [Widget Catalogue](/guides/widgets.html).
- **The four widgets from Wealth's sections.** **Performance** at S shows
  the period's TTWROR and a line of the period's daily value, at L the
  value line with its lowest and highest value and its dates, at XL (the
  template's) Wealth's stacked chart by category; "Full view →" opens
  Wealth's chart on the same period. **Allocation and drift** shows each
  top-level category of the steering tree and cash with its actual and
  target weight, its drift with a bar, and, for the categories beyond
  ±5 pp, the amount that would close each gap in the column "≈ to
  target" (deeper levels on the line under the table, "display only, no
  order"): the drift in money with its sign turned (ADR-0023), never an
  order; the plan it measures against is the footer's line; "Edit
  targets →" opens Wealth's allocation tab. **Snapshots** shows the latest snapshot's date, how many there are
  and the real TTWROR since that date, with its daily line; "Compare →"
  opens its comparison. **Crashes compared** shows the crash windows,
  newest first (eight, at L, its one size), each with the crash benchmark's
  return over it and the lowest return among the securities held today
  ("In depot") or in the whole catalogue ("Catalogue"), the figures the
  windows' rankings answer (`GET /api/v1/crashes/:key/rankings`); "All
  windows →" opens the Risk tab.

Each widget draws exactly the figures its read answers, which your agent
reads over the API for the same scope and period. The widgets of today's
Overview read as follows.

It answers "did anything change, does
anything need me?" (ADR-0022). With an empty database it is the onboarding
wizard (the ordered workflow path, shown until the first depot with its
cash account exists, plus entity counts). Once transactions
exist **Total value** shows one **value card scoped to the dashboard's view** — **Everything**
when none is set (ADR-0024: views, not portfolios, are what the dashboard
aggregates over) — with the total incl. cash and the TTWROR since the start
of the year as the change signal, said in words on the card ("year to date";
German *seit Jahresbeginn*), since the card is one link and has no room for
an ⓘ. The total counts only what can be valued, and **under the card a
note names what it leaves out** (issue #1081, UX-DR25): the cash
accounts whose currency has no exchange rate to the base currency, each with
its balance in its own currency, the held positions with no price, and the
held positions with a price but no exchange rate, each with its price in its
own currency and labelled as the price ("Harborline Freight (price 12.40
USD)") — "Not in the total: 2 cash accounts with no exchange rate to
EUR — USD Settlement (1,850.00 USD), US Broker (60.00 USD) · 1 held position
with no price — Placeholder Anleihe 2031 3,25%. Details in Wealth →". Each
group names at most six, then "+N"; an account with a zero balance leaves
nothing out and is not named; the link opens Wealth, whose data-quality
section offers **Sync exchange rates**. The link and the card itself open
Wealth on the card's period, year to date (`/portfolio?period=ytd`, read on
arrival; a plain visit opens at the period you last picked in this browser,
else 1Y), and on the
view you last picked there: where that view is not the one the card counts,
the note says so before the link ("Wealth is currently scoped to the view
“Nur Neuzugang”; this total counts “Everything”."), and nothing is chosen
for you (issue #1122). When the total leaves nothing out, there is no note;
where Wealth remembers another view all the same, one quiet line under the
total says so (issue #1222). Two securities of one name in the note are
each named with what tells them apart, "Twin Fonds · ISIN DE0000000201"
(issue #1320). The wide widget no longer carries the **key-figure strip**
of issue #798 (TTWROR with IRR, cash quote, last booking, quote
freshness): since Sprint 32 each size shows more of the total, not four
other answers in its frame (board ux-design-2026-11-25-sprint32/01 ④);
nor, since Sprint 32's closing act, does its compact form on a phone,
which shows the total and its change as the wide S does — the **Sale review** widget, today's
**Closed trades** card (UX-DR2 as amended
2026-10-01, issue #984): the five most recently closed round-trips, newest first, each
with the date it was sold and how long it was held, its realised result in
the base currency in its sign colour, and under it the return — **per year**
("p. a.") from 365 days of holding and where a rate solves the flows,
**over the whole holding period** ("total") otherwise, as the basis line
says — each row linking to that security's Trades tab, with
**All trades →** in the widget's footer leading to the Trades facet. Its basis
line says it covers **every depot, whatever the view**: the rest of the
Overview follows the selected view, the trades do not. It lists results, not
activity, and is absent where no trade has closed; a sale whose close-date
rate is missing is named on the card, with the backfill under All trades,
that pointer ending the note after the sentences it helps with; two
securities of one name are each named with their ISIN (issue #1320) —
an **Off target** list (issue #718 — the
card is named for what it contains, per UX-DR21) — every targeted category whose
allocation drift exceeds **±5 percentage points** (ADR-0023 sign: positive =
overweight), worst first, each row carrying a decorative drift bar around
zero beside its text and linking into the Wealth area's Allocation & targets
tab, under a basis line naming the view, classification tree and
active plan the drift steers against (or that several plans are active, or
none) — and the **data-quality line**: one note listing the **held**
securities without a recent quote, asset class, or logo, the held bonds
priced on two scales, and the held securities whose quotes do not match
their own bookings ("19 held securities without a quote in 7 days (26 in
the catalog) · 4 without an asset class · 35 without a logo (47 in the
catalog) · one held bond priced on two scales · 2 held securities whose
quotes do not match their bookings"). **Each set of securities is counted
over the held ones first** (issue #1417, reversing the catalog-wide count
of issue #1081): its count links to the securities list pre-filtered to
exactly that set with the *Held* chip set (`holding=held`), and where the
whole catalogue holds more, "(n in the catalog)" follows it as its own
link to the list without the chip, so a sold security you have not
retired no longer keeps the line open. A count of N opens a list of N:
the stale-quote and logo counts and their lists leave out benchmarks and
retired securities, the asset-class count and its list leave out retired
securities and keep benchmarks, and the two-scales set (issue #1068) is
catalog-wide on purpose and keeps both, sold-out bonds included, because
such a bond's booked history — its past values and its realized result —
is a hundredfold off whether it is held or not; the line counts its held
bonds, the catalogue's count in parentheses. The set of securities whose
quotes do not match their bookings (issue #1101) holds sold securities too
(issue #1414), leaves out benchmarks and keeps a held security that is
retired. These two findings also say, after their link, what they do to
the total above it (issue #1121): "— it counts a hundredfold too high or
too low in the total above" and "— so their value in the total above, or
their cost, is wrong"; each counted security is held, so in the total.
The value card itself stays silent, since such a row is in the total, not
left out of it. After them (issue #1415) the line counts the held
securities whose quote provider reports another currency than their own
("2 held securities whose provider reports another currency than their
own — their quotes may be stored in the wrong currency, so their value in
the total above is wrong"), linking to `?dq=currency_mismatch&holding=held`;
the set leaves out benchmarks and retired securities, except a retired one
still held, and a security no sync has read a currency for is not yet
known, never counted. Since Sprint 35 (issue #1494) it then counts the held
securities stored with an asset class outside the set ("one held security
whose stored asset class is none of the classes — the allocation by asset
class files it under no class"), linking to
`?dq=asset_class_outside_set&holding=held`, with the catalogue's count
beside it. A clause appears only while its held count is above
zero: with every held count at 0 the line names no security, even when
the catalogue still holds sold or never-held ones; those stay on
**Securities** behind the data-quality chips (*Stale quote*, *No price*,
*Missing FX*, *Currency mismatch*, *Unclassified*) and `?dq=missing_logo`,
`?dq=two_scales`, `?dq=implausible_quote` or `?dq=asset_class_outside_set`,
and for your agent over
`GET /api/v1/securities?data_quality=…` (`holding_status=held` gives the
Overview's count). Five findings from the ledger close the line
(Sprint 23), each only when its count is above zero and each linking to the
transaction history filtered to exactly its rows (`?dq=`, described under
the history): "one booking whose cash misses its quantity × price, fees and
taxes — so the cash balance and the cost read different amounts", "one
cross-currency buy or sell with a rate and no cash amount — it books
quantity × price to the account unconverted", "one split missing a
portfolio that held the security — there the lots are split and the holding
is not", since #1490 "one cash transfer between accounts of two
currencies — it moves one amount in two currencies" and, since #1509, "one
booking dated after today — it counts from its date". Each count is the
number of rows the matching API read returns
(`GET /api/v1/transactions/cash_mismatch`, `…/rate_only`,
`GET /api/v1/splits/incomplete`, `…/cross_currency_transfer`,
`…/dated_ahead`); they count bookings, not securities, and
are not narrowed to the held ones. Whichever finding
opens the line carries the noun ("4 held securities without an asset
class").
The note takes the highest severity present: a problem while a bond is
priced on two scales, a held security's quotes do not match its
bookings, a provider reports another currency or any of the four ledger
findings other than a booking dated ahead stands, attention while a
quote is stale, a held security's asset class is outside the set or a
booking is dated ahead, otherwise a note, each following the held counts. The line
renders only when at least one count is non-zero; clean holdings and a clean
ledger show nothing (no all-clear badge). The **Due**
card's dates follow the interface language (15.10.2026 in German). There is
deliberately no activity feed: the audit journal owns the forensic detail,
and the Closed trades card shows what a sale realised, never the booking
itself.

The **Tops and flops** widget (FR-59, ADR-0061) answers "what moved, and what did it mean for
me?" for the same scope as the value card — the default view, else
**Everything**. Its window — **Day**, **Week**, **Month**, **Quarter**,
**YTD** or **1Y**, each to today — is the dashboard's period (or the
widget's pin) by the rule above: 1D is Day, 1W Week, 1M Month, 3M and 6M
Quarter, YTD YTD, and 1Y, 3Y, 5Y and Max are 1Y, a calendar period its
month, quarter or year; the widget has no period chips of its
own (Sprint 31, ADR-0062 §5). Two columns stand
side by side where the widget is wide enough (stacked otherwise), each with
its **Highest** over its **Lowest**, five each (under ten the list splits,
no name stands in both halves, and two securities equal on every key stand
in the same half): **Price return**,
each security the scope holds today by its return in EUR from its stored
closes — on **Day** since each security's previous close, at most 7 days
before its latest one, the two dates under its name ("Thu 2026-11-12 → Fri
2026-11-13"), elsewhere "last close
…" where that close is before today — and **Contribution**, each position
by what it added or cost in EUR over the window, as **Contribution by
position** on Wealth counts it, a position sold in the window included and
marked **sold**. Under each list stands what has no figure: "2 without a
price return: 1 without a close at the start, 1 without an exchange rate",
"1 position not valued on any day of the period" and "1 position without a
contribution in the period" (on **Day**, "on its day"): a contribution
of exactly 0.00, such as a fund with no stored quote valued at its trade
price every day, stands in neither half, so such funds do not fill
**Lowest**; nothing is ranked as a zero it does not have. A position that
had no price on some days of the window counts zero on those days, as in
Wealth, and stays ranked with the mark "3 days at zero" — a gain made of
such days can stand in **Highest**, marked. The ⓘ names the view, the window and its
dates, and the method. The switch **Price return · Contribution** stands in
the widget's head, and every row of both rankings carries a bar, centred on
zero and scaled so the largest listed fills 45 %; at S the widget shows the
two highest and the two lowest price returns with their bars. Each name
opens its security; **In Wealth →** opens Wealth with the contribution's window as a custom
range (`/portfolio?from=…&to=…`), in the view Wealth last showed: the link
does not change it. Where that view is not the card's, a sentence under the
ⓘ names both ("Wealth is currently scoped to the view “…”; this
card shows “Everything”."), as the note under the value card does. In the
compact form a switch shows **Highest** or **Lowest**, the price returns over
the contributions. In the privacy mode every
contribution is hidden, its sign colour, order and bar kept; the percentages
stay. The card reads in the
background, with its skeleton while it loads; a view that holds nothing keeps
the bar and says "No holdings in this view.". Your agent reads the same
rankings over
[the API and MCP](integration/api-and-mcp.html#tops-and-flops-per-calendar-window-adr-0061)
(`GET /api/v1/views/:view_id/movers`, `GET /api/v1/movers`,
`portfolixir.views.movers`); the card's figures are theirs for the same
window. A ranking orders figures; it does not say what to buy or sell.

[![The Overview: the total value card, the key-figure strip, the Closed trades card with four round-trips, the Off target list, the due dates and the data-quality line](screenshots/dashboard.png)](screenshots/dashboard.png)

*The Overview on the synthetic demo dataset, in the German interface. Every
screenshot in this handbook comes from that dataset (`priv/demo`), never from
a real instance.*

## Wealth Page

The **Wealth** entry in the navigation opens the wealth overview, organised
into tabs (ADR-0022): **Holdings** (value, performance, positions, data
quality, cash),
**Allocation & targets** (the sunburst and drift table), and **Cash flow**
(the received dividends and interest report); **Snapshots**, **Tax**,
**Risk** and **Predictions** follow, each described in its own section
below. The Holdings tab opens with
the **key-figure band in two tiers** (issue #797): three lead figures at
full size — the total value including cash with its securities/cash
composition, the TTWROR with the period's absolute result, and the
money-weighted **IRR** with its basis line — over four supporting figures
at half height: the securities value, the cash quote with the cash amount,
the opening value with the net flows, and the wealth multiple. The currency
is a small suffix after the digits, so no value wraps. The return figures
cover a selectable period (year-to-date, one/three/five years, or since the
first transaction; one year is the default) with the cumulative performance
chart. The Allocation & targets tab does not repeat the band: it carries one
summary line — total, cash quote, TTWROR — with a link back to Holdings.
Among the supporting figures sit the **invested capital** —
always two labeled numbers, the value at the period start and the net
external flows (deposits minus withdrawals, deliveries at transaction
value), never one merged figure — and the **wealth multiple**: end value ÷
invested capital, the honest "what the money put in has become". When net
invested capital is zero or negative the multiple reads `n/a` — never a
negative multiple. For windows shorter than a year the money-weighted KPI
is labeled **MWR** and shows the period figure instead of an annualized
one, which would explode a short window (ADR-0034).

**Positions** (issue #814) lists the holdings projection this instance
serves over the API — one row per depot and security, valued at the newer
of the latest stored close and the last own booked price, as the line under
the heading says (issue #1332; #1508) — with a **Columns**
picker over that projection's own fields: beyond the default depot,
security and quantity it offers ISIN, WKN,
currency, average cost, latest price, market value and the unrealised result
in money and percent. The rows follow the page's scope, as every figure on
the page does (issue #1124): under **Everything** they are the holdings of
every portfolio, under a view the positions that view holds, so a holding
the totals and the notes count is a row here. These are the same fields an agent selects with the
holdings API's `fields=` sparse fieldset, read from the same projection, so
a figure here is the figure there — with your locale's separators, and with
the row's currency after every money figure, so a market value states its
currency even when the Currency column is switched off. The figures read as
the rest of the app reads them (issue #1125): the market value and the P&L
as money, two places ("2,569.68 EUR"), the P&L signed and in its gain or
loss colour; the average cost and the latest price as the history prints a
stored price, every digit up to four places ("128.4838 EUR", an average of
100 ÷ 3 as "33.3333"); the quantity with its own digits. The API and MCP
serve every digit. A position valued at its last trade price shows that
price with "Trade price · date" under it, its market value and its P&L,
and a position with no price at all reads "no price · not in the total";
one with a price but no exchange rate to the base currency reads "no
exchange rate · not in the total" under its market value.
The **market value** is in the portfolio's base currency, the figure the
total sums — a USD position converted at the latest stored rate — so the
rows add up to the total above them; the price, the average cost and the
P&L stay in the security's own currency, each with its suffix. The choice is stored
in the browser and survives a reload; clearing every box falls back to the
defaults rather than leaving a table with no columns. The picker sits above
the table, and appears only when there is a table to configure. On a phone
(under 560 px) the positions read as two-line rows instead of the table:
the security's name over its depot, the quantity on the right ("18 units"),
so nothing has to be swiped sideways; the rows show the default fields, and
the **Columns** picker is hidden there because it would change nothing. When
two different securities carry the same name — a duplicate awaiting a
merge, for instance — each row shows what tells them apart after the name,
in a smaller muted font: the ISIN where both have one and they differ, else
the WKN on the same terms, else the record's number ("no. 42"). This holds
in one depot or across two, because two depots' names can read alike and
the Depot column can be switched off. A name that occurs only once stays
bare, and so does one security held in two depots. The same rule tags a
twin in the transaction history (the table and its phone rows, decided over
the whole history, so a filter never adds or removes a tag), in Cash flow →
closed trades, in the allocation's position rows and flat positions, and in
the Overview's "Closed trades" card (#1155).

Beside the fixed buttons, a year dropdown chains any single calendar year
with data, and a from/to date range chains a custom span — both are pure
re-chains of the already-computed series, clamped honestly to the available
history (a backwards range is refused with a short note). On the
**Allocation & targets** tab, the **allocation sunburst**
shows the classification as concentric rings — the inner ring is the top-level
categories, each outer ring breaks one level down with sub-category arcs nested
inside their parent, and the **outermost ring shows the individual positions**
as shaded arcs of their category's colour (the Portfolio Performance style) —
with a grey slice for unassigned holdings. Categories without a chosen
colour are assigned distinct palette colours automatically, so an unstyled
tree stays readable. Like PP the slices carry no
in-chart text: the chart's **centre** carries the reference value (the
allocated total) or, on hover or tap, the touched slice's name, value and
actual share against its target — the touch device's tooltip — while a
pointer also gets an **instant custom tooltip** that follows it (no browser
hover delay). The legend shows each share's value next to its percentage,
and the chart's basis line names the plan, the top-level Σ of its targets,
the view and the as-of date. With JavaScript disabled the slices fall back
to the native browser tooltip. The chart scales to the available width. Pick
any classification tree from the selector. The drift table beneath it sits
behind the **Data as table** disclosure every chart carries and lists every category in tree
order with **sub-categories indented** under their parent, comparing the
rolled-up actual weight against the stored target and restating the drift in
the base currency. The tree starts collapsed at the
top level; every row with children carries a **toggle (▸)** — the whole
category-name cell is clickable — that reveals its direct children —
subcategories and positions alike (the grey *Unassigned* bucket expands the
same way into its member securities) — and a single **Expand all / Collapse
all** toggle above the table opens or folds the whole tree down to the single
position. Beside it sit the **drift-threshold chips** — *Deviating by ≥ 1 pp
/ ≥ 2 pp / ≥ 5 pp*: picking one narrows the table to the categories that
actually deviate by at least that much, in either direction, and clicking the
active chip clears it again. Three things are worth knowing. The 5 pp step is
the same threshold the dashboard's attention list uses, so the alerts and this
table agree on what needs attention. A filtered table is **flat** — a kept
category shows even when its parent is under the threshold and therefore gone
— and it always keeps the *Cash* and *Unassigned* rows, which the line above
the table states along with how many of how many categories are showing.
Finally, the threshold rides the URL (`?drift=5`), so a bookmarked or shared
link reopens the same filtered view; it is the same filter the API and MCP
offer as `min_drift=` (a weight fraction there: 5 pp is `min_drift=0.05`).

What the pp is measured against matters when a plan deliberately does not sum
to 100 %: the chips use the **same drift** as the Drift column and the
dashboard's attention list, which under ADR-0040 is measured against the plan
renormalised to the allocated portion — not against the raw Target column. So
with a plan summing to 83 %, a category at 21.2 % actual against a stored 55 %
target is 45 pp off, not 34, and the chips, the Drift column, the dashboard
and `min_drift=` all agree on that number. The basis line says so where the
figure is read: behind the plan's top-level Σ it adds **"— drift against the
allocated portion"** whenever the plan allocates less than 100 %, and it shows
that Σ in the warning colour only when the plan allocates **more** than 100 %
— a plan with a deliberate remainder is not a mistake (issue #875). The Drift
column's ⓘ says it too and works one figure through: in a plan allocating
80 %, a 40 % target counts as 50 % (issue #911).
A **Tree | Positions** switch — a segmented control whose active option is
filled — swaps the hierarchy for a flat
rebalancing worklist: one row per security (cash included) with its category
as context, sorted by signed drift by default (most overweight first, most
underweight last) and re-sortable via the column heads (value, drift, or
category). Each row's drift carries its rebalancing hint beneath it, in one
cell that stays pinned at the right edge of the table when the list scrolls
sideways on a narrow screen (issue #911). The cash row's category reads "—":
cash has its own target and is never "Unassigned". A category with directly assigned securities expands into its member securities, each with its value,
weight, its share of the category drift, and a display-only **rebalancing
hint**: the indicative number of units to sell (positive drift) or buy
(negative) at the valuation's price to close the gap (ADR-0023). A hint that
rounds to zero units at two decimals is not shown; the drift stays. The hint
models no fees or taxes, and there is deliberately no order button behind it —
acting on it stays entirely manual.

**Position targets show in the plan (ADR-0030 slice 2a).** When the active
plan carries per-position SOLL weights, each such position row shows its own
target and its own drift (actual weight minus its target), and a position with
a SOLL set but **no holdings yet** still appears — with IST 0, a *not
held* marker (inside a named view it reads *not held in this view*, since the
view says nothing about the whole depot), the full underweight drift, and a
buy hint priced at the latest stored quote — the hint's tooltip names the
quote date it is priced at. Without any quote a *no quote* chip explains the
missing unit hint (add a price to get one). "Held" means the position is held
at all: a held security whose price cannot be determined keeps its
data-quality hints and is never re-labelled *not held*. A position row is
hidden only when its SOLL is 0 or absent **and** its holdings are zero. The
category's Target column then shows the **effective** target — the sum of its
position targets (positions are the source of truth); if the stored category
weight disagrees, or a position target has gone stale (its security was moved
or unassigned), a **data note above the table** states it and names the
categories (issue #719 — findings render as notes, never as pills inside
data cells; a conflict at problem severity, a stale target at attention),
and the affected position row itself carries a *stale target* chip. A
held-but-unassigned security with a (stale) position target shows that target
on its row in the *Unassigned* bucket too. When no top-level category carries
a target but deeper categories do, the Σ header adds the deeper targets'
sum ("targets deeper in the tree") instead of showing a bare 0%. The cash
section lists each account's balance read-only and links to **Accounts &
depots**, where each cash-account row shows its balance with the date of
its last booking (*last booking 2026-03-31*: the balance is today's, the date
is when a booking last moved it, #1085) and opens a small **Set balance**
dialog with the account already chosen:
enter the balance the bank shows and the snapshot is recorded without
booking individual transactions.

**The page scopes to a view (ADR-0024).** The header totals and the cash
section follow the **active view across all portfolios** — **Everything**
(German *Alles*) is the built-in default and shows every holding, each account
counted exactly once. Pick a view in the **view switcher** at the top of the
page — its **Views** link (issue #720: renamed from "Manage…", ellipsis
dropped because it navigates rather than opening a dialog) opens the Views
page where views and their buckets are edited. That page reads list-first:
each view's row says what it does (its include/exclude buckets as chips) and
what it covers (the scoped total, positions and accounts), with the built-in
**Everything** row marked as the default; each bucket's row carries its
colour and where it is used (the accounts it is the default on, the
positions inheriting it, the positions tagged directly). Row actions sit in
the row menu, the create forms open from **+**, the two-step explanation is
the ⓘ on each heading, and default buckets are set on the account row of
Accounts & depots, which the buckets section's basis line links to.
**Set as default** (*Als Standard festlegen*) remembers the choice
server-side, so the Wealth page and the Overview page open on that view
whenever no other view has been explicitly picked (an explicit pick — including
Everything — always wins). A view, a benchmark or a language that arrives in a
link from another site applies to the page that link opens and is not
remembered (E25): only a choice made on the instance itself, or typed into the
address bar, changes what the next page shows. Reached over plain HTTP at a
LAN name or address, where the browser does not say where a request came
from, the instance remembers only a choice made on its own pages, and a typed
one applies to that page (H41). That page's own links (the
language switch, the tabs) do not pass the foreign view on, and a login in
between drops the view, benchmark and language from the address it returns
to. When the active view's buckets share an account, a
badge next to the total — *Overlapping buckets — accounts counted once* —
states that per-bucket figures overlap and must not be summed; the total
itself is already deduplicated. View-scoped performance series carry the label
*Composition as of today* (*Zusammensetzung per heute*): the view's current
bucket membership applies retroactively to the whole history, and bucket
changes are recorded in the audit journal. After the one-time ADR-0024
migration that turned each portfolio into a bucket and a view of the same
name, the page shows a **dismissible notice** listing the seeded views; the
dismissal is remembered. (Migrated an empty database and restored data
afterwards? Run `mix portfolixir.seed_scope_buckets` once to seed the
missing bucket/view pairs — it is idempotent.) The default view is also readable and settable over
the API (`GET`/`PUT /api/v1/settings/default_view`) and the MCP tools
`portfolixir.settings.get_default_view` / `set_default_view`. Worked
click-by-click setups (household split, strategy views, PP-migration habits)
are in the [Buckets & Views Guide](guides/buckets-and-views.html).

**The target side follows the active view (ADR-0020).** The drift table's
Target, Drift and *Σ target top level* columns reflect the **active view's plan**
for the selected classification — actual and target always move together. Switch the
**view switcher** at the top of the page and both sides swap to that view's plan
at once, so two plans are never mixed into a >100% Σ or a ghost row. The
built-in **Everything** view (formerly labelled *Total*) reads the
portfolio-wide plan, the one with no view. A subtle dot on
a view-switcher chip marks the views that already carry a plan for the current
classification, so steered views and actual-only ones are distinguishable at a
glance.

**No plan for the active view?** When the active view has no plan for the
selected classification, the allocation stays **actual-only**: the sunburst and the
Value/Actual columns still show the actual allocation, but there are no Target,
Drift or Σ columns. In their place a hint — *No target plan for this view*
(German *Kein Soll-Plan für diese Ansicht*) — explains the empty target side and
**deep-links into the Classifications plan editor with that view and
classification already selected** (`/classifications/<id>?view=<view>`, the
view switcher's own parameter), so the plan can be created without re-picking
either. The cash row's target likewise comes from the active view's plan cash
target (or shows a dash when none is set).

The page paints immediately and computes its figures **asynchronously**; each
section fills in when its data is ready. The expensive daily performance walk
runs once and is cached on the page — switching the period re-chains the
cached series, so the period control responds instantly. The period tokens
(YTD, 1Y, 3Y, 5Y, Max) and the %/value series toggle render as segmented
controls; a from/to custom range (ISO dates, `YYYY-MM-DD`) and the walked
calendar years sit behind the **Custom range…** control next to them. Opening
it shows a small popover on the control itself (issue #801): the from/to pair
on one row, one chip per year with data, **Cancel** and **Apply** — the
section heading and the chart stay where they are. A year chip applies on
click; Esc or Cancel closes the popover and returns focus to the control. The
range pair is labelled and validates as a range (issue #721): a backwards or
unparsable entry is refused with the message on the field that can fix it,
and the popover stays open until it is corrected; an applied range or year
closes it and shows itself as an active chip carrying the resolved dates (or
the year) in the period control — the control always answers "what am I
looking at". The security detail chart's custom range behaves the same way.
The period you pick rides the page's address (issue #1432): `period=` for a
token, `year=` for a calendar year, `from=` and `to=` for a custom range, so
the privacy and language switches, a view chip, the Holdings and Allocation &
targets tabs, the stacked chart's links and a reload keep it, and a link
handed over opens it. A period in an address that is no period, or that lies
outside the walked history (a year without data, a range before the first
booking), opens at 1Y with one line saying so. Your last pick is also
remembered in this browser, never on the server, so returning to Wealth
through the sidebar reopens it; where the browser keeps nothing, Wealth opens
at 1Y.
The chart is
downsampled to a bounded number of points, so a decade of daily history stays
light in the browser. The chart's **Data as table** disclosure holds
insight-level summary rows — one per year, or per month for periods up to a
year — with the start and end value, the slice's own TTWROR and its net
external flows, instead of a daily dump. Each row starts at the close of the
day before it, so the first row starts at the *Opening value* card's figure
(since Sprint 35, issue #1516): a deposit on the period's first day appears
once, under the first row's net flows, and not in its start value as
well. Money and percentages follow the chosen language
(German `1.234.567,89`, English `1,234,567.89`; money always with two
decimals).

A **data-quality panel** appears above the chart when something would
otherwise silently skew the figures: positions valued at their last trade
price because no quote exists yet, positions with no price at all (excluded
from the totals, listed by name), positions whose price is known but that
lack an exchange rate to the base currency (excluded from the totals; listed
with their native price, showing what a rate sync would bring in),
securities whose derived holding quantity is **negative** — impossible for a
real holding, usually import debris from an unmodeled corporate action —
listed per depot with the security's total across all depots and linked to
the security's transactions so the history can be repaired (nothing is
repaired automatically; the split wizard remains the only guided repair),
bookings with implausible dates (before 1970) that were applied on the
first plausible day instead, and bonds **priced on two scales** — quotes near
100 beside booked unit prices near 1, so they count a hundred times too high,
each linked to its transactions; and, in a note of their own, quotes near 1
beside booked unit prices near 100, so they count a hundred times too low,
each linked to its quotes (see *Bonds* under Securities); and positions
whose quotes do not match their own bookings — the quote of a booking's day
below half or above twice its price per unit — each named with that booking
and the quote of its day, "Wrenfield Gardens AG (buy 2026-05-12 at 48.2 EUR
· quote 2026-05-12: 4.87 EUR, 0.10 times that)", and linked to its quotes
(see *A quote that does not match the bookings* under Quotes and Charts). A
bond named there without an asset class — brought under the guard by its
maturity or coupon — is marked *no asset class*. Each finding is a note at
its own severity — a hint for the trade-price fallback, attention for
excluded and stale positions, a problem for negative holdings, for two
scales and for quotes that do not match their bookings — and carries its
remedy inside
the note: the **Sync exchange rates** control sits in the missing-rate
finding, and a cash account left out for want of a rate is named with its
balance in its own currency — "USD Settlement (1,850.00 USD)" — and also
marked *no exchange rate* in the cash table. Negative-quantity positions are also marked
with a "negative quantity" chip wherever they appear: in the allocation
table, in the classification tree and on the security's holdings tab.

## Performance (TTWROR)

Portfolixir reports the **true time-weighted rate of return** the way Portfolio
Performance does: the portfolio is valued every day from the first transaction
onward, money put in or taken out (deposits, removals, deliveries, and
balance-snapshot jumps) is neutralised, and the daily returns are chained. The
result measures how well the **investments** performed, regardless of when cash
moved — dividends, interest, fees and taxes count as part of the return.

**Holdings without quote history** are valued at their own last trade price
(the same fallback the data-quality panel lists). Such a position sits flat
between trades, and the day a new trade sets a different price the whole
previously-held quantity would re-price in one step. That step is a change of
valuation basis, not a market move, so it is neutralised the same way a deposit
is and does not enter the return — otherwise those steps compound into a
percentage no market ever produced. What still counts: **selling**. A sale turns
the position into real cash, so its gain against the price the position was
carried at stays in the return and is never swallowed. Everything else the day
re-prices — the quantity still held, the quantity bought, the quantity delivered
out — is basis. This applies to a position with **no quote at all**. Once a
quote has landed the position is measured: later gaps in the feed are just gaps,
and the trades filling them count as return again. The **first** quote for a
previously unquoted position is itself a basis step, not a one-day jump —
loading history that only covers recent dates would otherwise report years of
accumulated drift as a single day of return. Value, net external flows and the €
gain beside the percentage are unaffected — they keep reporting the money as
booked, so a trade-price-valued portfolio can show a substantial € gain next to
a near-zero TTWROR.

Next to it Portfolixir shows the **money-weighted return (IRR)** — the single
annualised rate that discounts the period's dated deposits, withdrawals and the
terminal value back to zero, the figure Portfolio Performance shows beside
TTWROR. Where TTWROR ignores the timing of cash flows, the IRR reflects it, so
the two read differently when money moved at good or bad moments. The IRR shows
`—` when there is no rate to compute (no flows of both signs, or the solver does
not converge).

Because a max-period TTWROR in the thousands is *not* a wealth multiple (it
says what one unit from day one would have become, not what the actual money
did), the same summary also carries the money-weighted companions
([ADR-0034](decisions/0034-money-weighted-metrics.html)): **invested
capital** (period opening value plus net external flows), the **wealth
multiple** (end value ÷ invested capital; `n/a` at zero or negative net
invested — never a negative multiple) and the **period MWR**, the
non-annualized form of the IRR that short windows display. Exactly four
transaction kinds count as external flows — deposit, removal, inbound and
outbound delivery (at full transaction value) — plus the balance
adjustment's jump; everything else (dividends, interest, fees, taxes,
buys/sells, internal transfers) is performance, not flow. Multi-currency
flows convert at the flow date's stored rate through the EUR hub, so the
result is the EUR-investor's return including currency effects. The API
response and both performance MCP tools expose `invested_capital`,
`wealth_multiple` and `mwr` as Decimal strings alongside `ttwror` and
`irr`.

Performance is shown on the Wealth page and available per period —
year-to-date, one, three, or five years, since the first transaction, a
single calendar year (`year=YYYY`), or a custom `from`/`to` date range —
over the API
(`GET /api/v1/portfolios/:id/performance`) and the
`portfolixir.portfolios.performance` MCP tool, optionally with the full daily
valuation series for charting. The method and its trade-offs are recorded in
[ADR-0010](decisions/0010-ttwror-performance-series.html).

### While a series recomputes

The daily performance series is remembered between page loads and recomputed
when data changes (a booking, a quote, an exchange rate). While that
recomputation runs, the page shows the **last computed series** instead of a
loading skeleton — always labelled with exactly what it contains: how many
bookings, through which date, computed when, as of which day. The label is the
contract: a superseded number never appears without it, the swap to the fresh
series happens in one update, and if the recomputation fails the label becomes
an error instead of letting the old number stand. The overview page's wealth
card serves its last known "year to date" figure the same way. (ADR-0032.)

**Benchmark comparison**
([ADR-0046](decisions/0046-benchmark-comparison.html), FR-9) — *was the
effort worth it?* Under **Benchmark…** in the performance section, pick up
to two benchmarks: a security from the picker's two groups —
**Benchmarks**, the securities marked as a benchmark on the Securities page
(an index proxied by an ETF, gold by an ETC, quoted through the ordinary
sync), then **In holdings**, the securities held today in any depot, each
by name and only with a stored quote; a security marked as a benchmark and
also held is listed once, under Benchmarks — or a fixed annual rate typed as
a percentage (the savings-account alternative; in this version also how
inflation is expressed). A link may name any other security with a stored
quote, as the API accepts it; it is then shown ticked under **Other**. The choice
rides in the URL and is remembered like the active view; a rate is kept
only when the comparison can use it exactly (between −99.9999 % and 1000 %
p.a., with at most 15 decimal places as a fraction), and a remembered rate
that no longer meets that is dropped on the next visit. Two comparisons
appear, both the ones Portfolio Performance shows. **Bought once** — the
benchmark rebased to the period start, drawn as a dashed overlay on the
TTWROR chart with its own legend and in the chart tooltip — answers whether
the selection beat the index. **Savings plan** — the period's opening value
and every deposit or withdrawal invested into the benchmark on the same day
at that day's price, without fees or taxes — gives an end value; the
comparison block next to TTWROR/IRR shows the real end value minus it as the
figure, beside the bought-once pair and the two IRRs on identical flows. A
flow dated before the benchmark's first quote is left out and the block
names the covered window. The synthetic portfolio is frictionless, which
biases the comparison against the real portfolio — the conservative
direction. One line under the rows says how large that bias was: "Paid in
the period: fees … · taxes …; the benchmark pays none." — the fees and taxes
the portfolio (or the view) booked in the same period, by the cost report's
rule and in the base currency, the same figures as the payload's
`costs_paid`. A cost with no stored rate on its booking day is in neither
sum, and the line names it ("1 cost in USD has no stored rate on its booking
day and is not included."). The sums are not subtracted from the figure and no rest is named:
a fee paid early would have compounded until the period's end, which the
booked amount leaves out (the amendment of 2026-11-04). Nothing is stored: both comparisons are derived on read, per
period and per view, and available over the API
(`…/performance/benchmark`) and the MCP tools
`portfolixir.portfolios.benchmark` and `portfolixir.views.benchmark`.

### The value chart by category

In the **Value** series of the performance chart on **Wealth → Holdings**, a
bar above the chart stacks the value by what it is made of (I23, FR-53):

- **Level**: *Total* is the one value line, unchanged; *Categories*, the
  default (FR-56), stacks one band per top-level category of the
  classification, plus cash and the unassigned rest as bands of their own; *Securities* one band per security,
  plus cash.
- **Classification**: the tree the categories come from. By default the
  one your allocation targets use, else the first tree of your own, else
  the asset classes.
- **Sort**: *Size* puts the largest band on the window's last day at the
  bottom; *Change* the band with the largest change without deposits and
  withdrawals.
- **Axis** (at *Total* without a filter; I43): *Window*, the default,
  spans the axis from the window's lowest value to its highest, so a small
  dent fills the chart; *From 0* draws the line from 0 on the stack's own
  axis, in its round steps, so it runs exactly along the top edge of the
  stack at *Categories* for the same window. Where a band of the stack
  dips below 0 (an overdrawn cash account), the axis reaches one round
  step below 0 as the stack's does, and on those days the line runs that
  band's depth below the top edge, since the total is the bands above 0
  less the one below. The shaded area under the line stands on 0, not on
  the axis' foot, so it is shaded below 0 only where the line is. The
  choice is on the address
  (`axis=zero`) and kept by the bar's links and the period; the
  % (TTWROR) series and the privacy mode have no such switch.

Wherever an axis in an amount does not start at 0 (the value line at
*Window*, a security's price chart, the percent axis of the privacy mode)
a small double zigzag (≈) at the foot of the axis says so, and the chart's
spoken name adds "axis from ‹lowest value›, not from 0". An axis that
starts at 0 or below, the logarithmic scale and a return series carry none.
The axis is how a figure is drawn, not a figure, so the API and the MCP
tools are unchanged.

The legend beside the chart is a table that reads like the stack, the top
band first: each band's value on the window's last day, its share and its
change. A click on a category's band, or on its name in the legend,
**filters** the stack to that category and keeps the level (FR-56): at
*Categories* its direct sub-categories become the bands, each over its
whole subtree, plus "‹name› (direct)" for the securities filed in the
category itself; at *Securities* the securities of its whole subtree; at
*Total* its own line. Cash and the unassigned rest leave the chart, and the
bands add up to the category's band one level up. "Unassigned" is a filter
too, so you see which securities still miss a category; cash and "Other"
are not. The path above the chart ("All categories › Equities › World")
leads up one level at a time, and a level chosen with a filter keeps it.
More than eight bands merge the smallest
into "Other", which always sits on top of the stack. A category wears the colour the allocation sunburst gives it;
under a filter the sub-categories and the securities take the palette's
colours in order of size, "‹name› (direct)" the next one after them, cash
its own blue, the unassigned rest grey, "Other" a neutral grey. A band that
is negative on some days, such as a cash account overdrawn for a day or
two, is drawn as two areas, above and below the zero line, the lower one a
little lighter; a band that changes sign sits next to the zero line, so it
never crosses the other bands. The axis then reaches one round step below
zero, labelled, so even a dip shallower than one step reads against a
value. One line under the chart says what it shows,
the window and when it was computed; its ⓘ holds how it is computed.

Every choice is on the address, the filter included, so a link reopens the same stack. The bands
add up to the value line on every day, and a buy shows as a step in its
band, because the bands are market values. A security that moved between
categories is drawn in its category of today for the whole window: a
classification is stored as it is now. In the **privacy mode** the stack
keeps its shape, the same picture as without the mode (issue #1433): the
axis reads in percent of the bands' total on the window's first day (100 %;
with a filter, the filtered bands' total), as every axis in a currency does
in the mode. Where that total is not above zero (a buy booked before the
money that pays it), the axis reads in percent of the first day it is, and
the ⓘ names that day; where no day's total is above zero, the axis has no
labels. The legend keeps share (the API's net share) and change but no
value, and no tooltip names an amount. Your agent reads the same bands over
`…/performance/bands` and the MCP tools `portfolixir.portfolios.bands` and
`portfolixir.views.bands` ([API and MCP](integration/api-and-mcp.html)).

In the **% (TTWROR)** series the same bar stands above the chart and keeps
the level, the filter, the classification and the sort when you switch
series (FR-57). At *Total* without a filter the chart is the TTWROR line you
know, with its benchmarks; Wealth opens there. At every other level each
band is a **line**, its own time-weighted return over the period, not
stacked, because returns do not add up: its flows are its buys, sells and
deliveries (an inflow counts at the day's start, an outflow at its end), and
dividends and interest are no flow and in no line, so a line is the return
of the band's market value. The **bold** line is the view's own TTWROR, the
figure above the chart, or under a filter the filtered category's line.
The view's line counts every flow at the day's start, the bands count a
sale at the day's end, so a band that holds the whole view can differ from
the bold line on a day with a sale. A
band that gains its first value inside the period, a first buy into a new
category, starts at 0 % on that day, marked by a dot, and its legend row
says from when. A day on which a band opens at or below zero, a short sold
inside the period, adds no return: its line waits until the band is above
zero again, so covering the short never wipes out what the band earned
before. At most eight lines are drawn, the largest by value at the
period's end; cash and the unassigned rest have none. The legend lists the
bold line first, then each line's TTWROR, and no amount, so the privacy
mode leaves it as it is. A click on a line or a legend row filters as in
the Value series. The series is on the address too (`scale=ttwror`), and
your agent reads the same lines with `scale=ttwror` on the bands read and
tools.

### Contribution by position

Directly under the performance chart on **Wealth → Holdings**, a table
answers which position made how much of the period's result
([ADR-0051](decisions/0051-contribution-analysis.html), FR-41). It follows
the section's period control and the page's view, like the badge above it.
Per position, in the base currency and with the currency move included, the
contribution is end value − start value − flows + income − costs: the value
at the end of the period, minus the value at the close of the day before it,
minus what was bought and plus what was sold (each at its booking day's
rate), plus the dividends and the bond coupons that name it, as credited,
minus the fees and taxes of the position's own trades. A cross-currency
trade's fees and taxes count in its cash account's currency, the currency
the broker charges them in. Each row shows those five figures beside the
contribution, so every number can be checked by hand; the rows are sorted by
contribution, largest first, and a bar under each figure shows its size
against the largest. A position held for only part of the period has its
row too, with a marker under its name: "not held at the start" when it was
bought during the period, "no longer held at the end" when it was sold during
it, and "held at neither end" when it was bought and sold inside the period.

What no position owns is listed apart, under "Not attributed to a position":
interest that names no security (account interest, and a coupon stored
without its bond, which its note says), standalone fees and taxes, and the
currency effect on cash (the
revaluation of foreign-currency balances and the settlement differences of
buys and sells). Each line is summed from its own bookings, and none is a
balancing figure. The positions and those three lines add up exactly to the
period's money result, so the sum row equals the money figure in the badge
("+x EUR in the period") beside the TTWROR. Deposits and removals are no
result and appear nowhere.

With more than ten positions, the table shows the ten largest by absolute
amount and a **Show all N** control; the sum row always covers every
position. A position that counted zero on some days of the period, because
no price or no exchange rate was stored, keeps its place in the table and in
the sum, carries the number of those days on its row, and is named in a note
under the table. The day before the period counts among those days, since
its close is the start value: a position whose first price or exchange rate
came on the period's first day starts at zero, and its whole value is its
contribution, so its row says so. A period with nothing in it shows a sentence instead of a
table of zeros, and on a phone, or wherever the window leaves the table too
little room for its columns, the table becomes two-line rows. There a
row's flow names its side — "inflow into the position 2,000.00", "outflow
from the position 1,420.00" — because the flow is the position's own: money
paid into it by buying, or taken out of it by selling, not money leaving the
portfolio. The row also names the position's costs where they are not zero,
"costs 10.00", the desktop Costs column's figure, so a phone row reconciles
as the table does (issue #1123).
Two different securities with the same name each show what tells them apart
after the name, in the table and in the phone rows: the ISIN where both
have one and they differ, else the WKN on the same terms, else the record's
number ("no. 42"), as on the Positions table. The table
has one row per security, whichever depot holds it, so such securities are
told apart here even when they sit in different depots; and the check
covers every position, the ones behind **Show all N** included.

A cash account in a foreign currency counts zero, too, on every day it holds
money while its currency has no stored exchange rate to the base currency.
The day the first rate arrives, its whole balance enters the period's result
and the currency effect on cash at once: money that became visible, not a
currency gain (for an overdraft, not a currency loss). The note under the
table names such an account the way it names a position — its balance in its
own currency, the days it counted zero (the day before the period, whose
close is the start value, included) and the reason — and, when the first
rate arrived inside the period while the account still held money, says on
which day the balance entered the currency effect; that line carries the
account's marker ("Tagesgeld CHF: 18 days at zero"). An account still
without a rate on the period's last day is said to count zero until the end
of the period. Pick a period that starts after the first rate's day and the
account, like the jump, is gone from the table and the note. Since the
historical rates arrive by themselves (see *Exchange Rates and Valuation*),
such an account is left only where they could not: a currency the ECB does
not publish, money held before 1999, or an instance that has not fetched
them yet (no network, background fetches off).

[![Contribution by position over one year: start value, flows, income, costs, end value and contribution for the ten largest positions with their bars, Show all 34, the three lines not attributed to a position, the sum row, and a note naming the positions that counted zero on some days](screenshots/contribution.png)](screenshots/contribution.png)

*Contribution by position on the synthetic demo dataset, in the German
interface.*

## Cash flow

The **Cash flow** area (`/cashflow`) is where money movements are read
retrospectively. It exists as an area rather than a single "income" page
because three of the analyses that belong here are not income at all —
realized gains from sales, deposits and withdrawals, and costs — and putting
them under one label reproduces exactly the ambiguity this app was built to
avoid. Each analysis is its own named facet, and a facet appears only once its
data exists; nothing renders as an empty shell. **Income** is the default
facet, and `/income` still resolves — it redirects here, so older links
and bookmarks keep working. Since issue #724 the area carries a second-level
facet switcher.

**Trades** (`/cashflow?tab=realized`, issues #724, #807 and #984) answers
"what did selling actually make — and was the trade worth it". Since issue
#807 it **is the Trades view**, and since issue #984 its switch says so (the
address is unchanged, so links and bookmarks hold). Since issue #1082 the
top bar is titled **Trades** while the facet is open — on a phone, where the
subtitle is hidden, too — and reads **Cash flow** on the other three facets.
The facet opens with
three figures — the realised total, signed and in its gain or loss colour,
the **hit
rate** (the share of closed trades that realised a gain; a break-even trade
counts as a miss) and the **average holding period** — followed by the closed
round-trips themselves, newest close first, each row naming the security
(linked to its Trades tab), bought → sold, how long it was held, the quantity,
the cost, the proceeds, the **p. a.** column and the result in both money
and percent. Every result, percent and p. a. figure in the list, on the
table and on its phone rows, carries its sign as well as its colour — a gain
reads "+420.00 EUR", "+42.0%", "+17.8%" — so a gain does not depend on
telling green from red (issue #1089); a figure that reads zero ("0.00",
"0.0%") carries neither. **p. a.** (issue #984) is
the trade's annualized return: the money-weighted return per year of the
trade's own money — each bought lot at the date it was bought, the sale at
the date it was sold — in the trade's own currency, like the percent under
the result. It appears **from 365 days of holding** (the Holding period
cell of the same row); below that the cell is a muted dash whose reason is
its tooltip ("Not annualized under one year of holding"), because a short
trade annualized reads absurdly — 5 % in 14 days would be about 257 % a
year — and its percent over the holding period already says what it made.
A line under the list states the rules: deliveries open no lot, fees and
taxes are in the cost and the proceeds, income received while a trade was
open is not included, and p. a. only from 365 days of holding and only where
a rate solves the flows. The
matcher's scope — FIFO per security across all depots — is in the facet's
opening line. On a phone the table gives way to two-line rows: the name
over bought → sold and the days, the result over its percent and, from a
year of holding, the p. a. figure; a trade without one — held under a year,
or a total loss no rate solves — ends its percent in **total**
("-38.9% total"), the word the Overview card uses. **A trade on no cost has
no return** (issue #1142): bonus shares booked as a buy at 0 and sold later
made "+330.00 EUR" on nothing, and a percentage of nothing is not 0 % but
undefined. Its percent is the muted dash with the reason "No return: no cost
basis" as its tooltip, its p. a. dash names the same reason before any
other, and on a phone the row, like the Overview card, reads "— no cost
basis" where the percent stood. The year × month matrix the facet used to open with
keeps every number, now under **Realized per period** behind a **Year and
month matrix** disclosure beneath the list. Where a sale could not be
converted, the note saying how many and which leads the section — above the
three figures it qualifies, with its backfill control — rather than sitting
under the numbers it is about.

With no closed trades the hit rate and the average holding period read as
absent rather than as 0 % and 0 days — the average of nothing is not zero.
All three figures are derived from FIFO-matched realized P&L across all
securities, grouped by each sale's **close date**. The FX
basis is stated on the surface and travels in the API payload (decision D-1):
each sale converts through the EUR hub at the rate stored on **its own close
date**, because a realized figure is a historical fact tied to its date. A
sale with **no** stored rate for that day is **excluded from every total and
named** in an attention note (count and securities) — never converted at a
neighbouring date's rate, never silently dropped. The daily rate sync fetches
*current* rates and cannot fill a past date, so the note carries the remedy
that can: **Backfill historical rates** fetches the historical ECB series
once, stores every published day, derives from it the settlement legs
imported buys and sells lack (issue #1196), and re-reads the facet — the
excluded sale
converts at its own close-date rate the moment that date has one (issue
#737). The limit that remains is stated next to the control: a day the ECB
did not publish (a weekend, a currency it does not list) stays excluded and
named. The same backfill is `scope=history` on the exchange-rate sync
endpoint and MCP tool; the deposits-and-withdrawals and costs facets carry
the same control in their exclusion notes.

**A trade across currencies is in one currency** (issue #1108, the
ADR-0015 amendment of 2026-10-07). A USD security bought and sold through a
EUR account has its price in dollars and its fees and taxes in euros, the
currency of the cash they were charged to. Before they enter the cost and
the proceeds they are converted into dollars at the trade's own rate — the
one its settlement records, the rate the broker applied to that trade —
never at the day's hub rate, which would convert the same euros a second,
different time. So the cost, the proceeds and the result of such a trade
are all in dollars, and its result in euros is the cash the round trip
moved whenever the broker's rate and the hub's agree: 10 shares bought at
100 USD for 800.00 EUR plus 6.00 EUR in fees and taxes, and sold at 120 USD
for 960.00 EUR less 3.00 EUR in fees, cost 1,007.50 USD, bring 1,196.25 USD
and realise 188.75 USD — 151.00 EUR, the 957.00 EUR received less the
806.00 EUR paid. A trade imported from Portfolio Performance is booked in
the account's currency, its fees with it, and needs no conversion.

**A closed trade is in its sale's currency, whatever booked its lots**
(issue #1198, the ADR-0015 amendment of 2026-10-09). A purchase imported
from Portfolio Performance is booked in euros with its dollar figure stored
beside it; sold through the booking form in dollars, it enters the trade at
that dollar figure, its fees and taxes converted at its own rate: the same
10 shares imported for 806.00 EUR and sold for 957.00 EUR realise 188.75 USD
— 151.00 EUR, the cash the two bookings moved. The reverse pair works the
other way round: a dollar purchase sold through a euro import enters at the
euros it cost. A purchase whose dollar figure is missing — imported before
any rate was stored for its day — cannot be converted, so its trade is
**not convertible**: the security's Trades tab keeps the row with a reason
dash where the cost and the result would be, and a note names the purchase
and the remedy (a rate for its day, which the rate backfill stores and
derives the figure from, or the figure on the booking); the Trades facet
and the Overview card leave it out of every total and name it in their
exclusion note, apart from a sale with no rate on its close date. A buy or
sell priced in neither its security's currency nor its account's is
refused (issue #1199).

**Sells with no matched buy** are named too (issue #984). The matcher pairs
each sell with earlier **buys** of the same security, first in, first out,
in one queue across every depot, and an inbound delivery opens no lot — so
selling shares that arrived by a delivery, typical of an imported history,
leaves a sell with nothing to pair, and a sell larger than the shares bought
leaves its remainder. That unmatched quantity is no closed trade and is in
none of the three figures, the list or the matrix; the matched part of the
same sell is a trade like any other. An attention note after the currency
note says how many sells have such a quantity, and its disclosure lists each
as security · date · unmatched quantity ("1.0000 unit", "15.0000 units"). It carries no control, because nothing on the page can supply the
missing buy.

[![The Trades facet of Cash flow: the note on a sale with no rate on its close date and its backfill control, the note on sells with no matched buy, the realised total, hit rate and average holding period, and four closed round-trips with their p. a. column](screenshots/income.png)](screenshots/income.png)

*Cash flow → Trades on the synthetic demo dataset, in the German interface.*

**After the sale** (Sprint 26, FR-50) follows the trades list: how each
sold security moved afterwards, one row per **sale booking** — not per FIFO round trip, so a
sale of delivered-in shares or one that closed two lots is one row. Each
row shows the sale (date, quantity × booked price), the start close in EUR
(the close of the sale day or the last one before it, at most 7 days
older; the booked price enters no figure) and four spans from the sale
day: **1M**, **3M**, **12M** and **To date** (up to the latest close). The
**Comparison** chooser picks what a span is set against: **None** shows the
sold security's own price return; **Fixed rate** takes a rate in % p.a.
(typed with a point or a comma, from -99.9999 to 1000; anything else is
named under the field and not computed) and shows the difference to it;
**Security** compares with a security chosen in the select — under
**Benchmarks** the ones flagged as a benchmark on the Securities page, the
first of them the default, then under **In holdings** the ones held today,
each with a stored quote (a link naming another quoted security shows it
under **Other**) — and shows the difference, with "security vs. benchmark"
under it. A span that ends after today reads "running" with its end date; a
span without a close or a rate reads its reason ("no start close", "no
exchange rate", …) and is never estimated. The chooser is part of the
address, so a link opens the same comparison. The figures are those of
`GET /api/v1/sales/hindsight` and the MCP tool `portfolixir.sales.hindsight`
for the same comparison; the ⓘ states their basis. They are price returns:
distributions after the sale are not included. The section says nothing
about whether a sale was right — it shows what the price did.

The chooser's fourth option, **Follow-on purchase** (Sprint 26, ADR-0057),
sets each sale against the buys its money went into. Nobody picks them: the
buys from the sale's cash account on the sale day or up to 30 days after it
take the proceeds in date order, the last one pro rata. The third column
then reads **Invested** — what those buys took, and its share of the
proceeds — and each span reads the difference **switched − kept** in EUR,
with **kept** (the sold position scaled to the part invested) and
**switched** (the bought position; money not yet spent counts as cash)
under it. The booked fees of the sale and the buys are inside the
difference; the sale's taxes are added back to the switched side and shown
as "taxes added back", because the tax the kept position would owe one day
is not known, so both sides are before tax. Under each sale a line names
the buys (date, days after the sale, amount, "pro rata" for a buy the sale
paid in part) and the costs of its latest measured span: the fees inside
the difference, the sale's taxes, and the bought positions' income, which
is named but not added. A sale with no follow-on purchase says why ("no buy
from the sale's cash account within 30 days of the sale day", "paid from an
earlier sale's proceeds", "no cash account"). A missing close names the
side it is missing on. The figures are those of `GET /api/v1/sales/hindsight`
with `include=reinvestment`; the address carries `hindsight=reinvestment`.
There is no verdict and no total over all switches.

**The security's own Trades tab** (issue #1029) is where every row of the
facet and of the Overview card leads, and since Sprint 18 it shows the same
figure: its **Closed trades (FIFO)** table carries the **p. a.** column
between **Days** and **Realised P&L** — the trade's annualized return,
signed, from 365 days of holding, and below that the same muted dash with
its reason as a tooltip. A trade held longer whose flows no rate solves (a
total loss) carries the dash too, with that reason. Sells of delivered-in
shares are named at the head of the section in the same attention note,
with each sell as date · unmatched quantity — the security is the page's
own — instead of the former "may indicate missing data" warning; when such
sells are all there is, the note stands alone, without a table. A line
under the list states its basis: across every depot, fees and taxes are in
the realised P&L but not in the average buy and sell prices, and income
received while a trade was open is not included. The ⓘ beside *Closed
trades (FIFO)* holds the rules: deliveries open no lot, and p. a. only from
365 days of holding and only where a rate solves the flows. Under the
closed trades the tab carries **After the sale** for this security's sales
alone, with the same chooser and spans as on Cash flow → Trades. The
realised P&L and its fees and taxes are in the trade's currency, a trade
across currencies converting them at its own rate, as on the facet (issue
#1108), and **Realised P&L** names that currency at every width ("+188.75
USD", issue #1213). On the **Transactions** tab a row booked in another
currency than its cash account names each figure's currency: its fees and
taxes are in the account's ("5.00 EUR"), its price and gross in the
booking's ("1,000.00 USD"), except a gross stored without a price, which
is cash and in the account's; a missing figure is a bare dash, and a row in
one currency stays as it is. A dividend's or an interest payment's
**Gross** there is the gross the Income facet reads, the cash credited plus
the tax withheld: 7.50 credited with 1.98 withheld reads 9.48 (issue
#1331). The security's **Holdings** tab values a position the way the
portfolio total does (issue #1316): at the latest quote or, with none, at
the last own trade price, with "at trade price" under the figure, so its
rows add up to its **Total**. A position with no price at all reads "—"
with "no price known", the total reads "—" rather than 0.00, and a note under
the table names the rows the total leaves out. The Trades tab's **Open
positions (FIFO)** take the same price (issue #1369): a lot of a security
without a quote reads its last own trade price under **Latest** with
"Trade price · 2025-03-14" beneath it, and its unrealised P&L and returns
are computed against it. An open lot or a closed trade on no cost shows
the dash with "No return: no cost basis" in its "%" column, and so do the
security's **Holdings** tab and Wealth's optional **P&L %** column for
shares delivered in at no cost, such as a spin-off (issue #1142); a holding
with no price keeps the plain dash. On a
phone the table gives way to two-line rows: opened → closed over the
quantity and the days, the result over its percent and, from a year of
holding, the p. a. figure. Since issue #1060 the
tab's dates — of the open lots, the closed trades, the unmatched sells and
the phone rows — are in the interface language's form (14.03.2024 in
German), and both **%** columns read one decimal with their sign and the
percent sign glued on ("+27.1%"), like the p. a. column beside them. On a
touch screen the **ⓘ Price & currency return** pill above the open lots shows
its whole label (issue #1059).

[![A security's Trades tab under the securities list: one closed trade held 780 days, with its average buy and sell prices, its p. a. return and its realised P&L, and the rules line under it](screenshots/trades-tab.png)](screenshots/trades-tab.png)

*A security's Trades tab on the synthetic demo dataset, in the German
interface.*

**Deposits & withdrawals** (`/cashflow?tab=flows`, issue #725) is the
owner's "Ersparnis": what was put in and taken out, per period, as two
series with a yearly net — separate from what the portfolio earned. It
counts the **booked** deposits and removals only, and says so: securities
delivered in or out and balance-snapshot jumps are not in this number, while
the performance's invested-capital figure does count them — the surface
states that difference instead of leaving two disagreeing figures to be
discovered. Same FX basis and the same excluded-and-named rule as the
sibling facets, with unconvertible flows named by their cash account. A
flow is read in the currency of the cash account it was booked to: a deposit
booked in dollars into a EUR account, its rate stored, is the euros that
arrived (issue #1107).

**Costs** (`/cashflow?tab=costs`, issue #726) is what the portfolio cost to
run: fees and taxes per period, as two series with a total row that prints
each month's fees plus taxes and the year's sum (issue #1210) — at
**overview level only**, deliberately not a per-transaction cost ledger. It
sums the fee and tax **legs** riding any transaction plus the standalone fee
and tax bookings, and nets tax refunds against taxes; it never sums gross
amounts, whose fee-inclusiveness differs between buys (inclusive) and sells
(net) — the surface states that rule in its composition line. Same FX basis
and the same excluded-and-named rule as the sibling facets. Each fee and tax
is read in the currency of the cash account it was charged to — euros for a
USD security bought through a EUR account — and converted from it at the
rate of its booking date, as the performance's trade costs are, so the two
read one figure (issue #1107); an unconvertible cost is named by that
currency.

A month whose sum reads zero is a quiet "–" in every matrix of the area —
Income, Trades, Deposits & withdrawals and Costs — while the totals stay
figures, and a figure that rounds to zero carries no sign and no gain or loss
colour anywhere in the app: "0.00", never "-0.00" (issue #1149).

Every figure on the area says what it contains: the Income facet states that it
covers *dividends and interest* and that it **excludes** realized gains,
deposits and withdrawals, and costs. That is not decoration — those omissions
are the reason the other facets exist, and a reader who does not know them
reads the page as "all the money that came in".

### Income (dividends and interest)

The **Income** facet is the retrospective income report: the dividends and
interest already booked in the ledger, with no external data or forecast. It
shows an **annual overview** — a year × month matrix split into a *Dividends* and
an *Interest* series, each year with a totals column — and a **per-position
table** with, for each security and payment currency, the gross paid, the
withheld tax and the net in that currency, the net in the base currency, the
number of payments and the date of the last one. A security paid into
accounts in two currencies has one row per currency. A dividend's **gross** is the
net cash credited plus the withheld tax recorded on the transaction. Interest
(Portfolio Performance INTEREST: account interest or bond coupons) is read the
same way — an interest payment booked with withheld tax shows gross = net +
tax, one booked without tax shows gross equal to net — and is tracked as its
own series next to dividends. A coupon that
names its bond, as an import of a Portfolio Performance file now stores it,
is that bond's row in the per-position table and in "Top contributors"
(which ranks each security once, its currencies summed in the base
currency);
interest that names no security shares the row "Interest". The matrix, the
bars and the totals split by kind and stay the same. Clicking a year
opens the per-transaction detail for that year.

The year bars above the matrix are **stacked**, not summed: dividends and
interest are two segments, so the chart and the table can never disagree about
what the number is. A legend names the two series and a segment tall enough
carries its value as text; every year between the first and the last booking
has its slot, an empty one drawn as a baseline tick with "–"; zero cells in
the matrix read as a quiet "–" so the non-zero cells are what the eye finds;
and both the matrix and a drilled year's payments sit behind the **Data as
table** disclosure every chart carries. Drilling a year adds an **accumulated** series across its
months — the running total, so a quiet month reads as a plateau rather than as
a gap, and the shape answers "where did the year stand by April" instead of
"what came in in April".

The totals, the matrix and the bars are in the portfolio's base currency. A
payment is read in the currency of the account it was credited to: a USD
security's dividend credited to a EUR account is the euros that arrived (the
ADR-0015 amendment of 2026-10-07). A drilled year's payments and the
per-position rows print **Gross**, **Tax** and **Net** in that payment
currency, the one the **Currency** column names, and the converted net beside
them under **Net (EUR)** (the base currency's code), the figure the totals sum
(#1274): a USD dividend of 100.00 net and 25.00 tax reads 125.00 / 25.00 /
100.00 USD and, at 1 EUR = 1.25 USD on its date, 80.00 EUR. The conversion methodology (EUR hub at the most
recent stored rate on or before each booking date — the same conversion the
valuation uses) sits behind the ⓘ affordance next to the currency line. A
payment with no such rate — a currency the rate source does not publish, or
a date before the first stored rate — is in no figure: an attention note
above the annual overview names how many, their currency and security, and
offers the historical backfill; the drilled year's payments still list it in
its own currency, with "—" and "not convertible" under the converted net. A
year whose payments all lack a rate keeps its year, labelled "—" with the
count of its unconverted payments, so it can be drilled (#1293), and
"Per position" then says the payments could not be converted instead of
"nothing booked"; the note names an interest payment that names no security
as "Interest". The report is also
available over the API (`GET /api/v1/portfolios/:id/income`) and the
`portfolixir.portfolios.income` MCP tool.

## Snapshots (what if I had kept it?)

The **Snapshots** tab of the Wealth area freezes "the holdings I have right
now" as a named marker and later answers: **would I have done better keeping
exactly those holdings?** Create a snapshot before restructuring a strategy,
trade on, and come back to compare.

A snapshot is a pure **ledger marker** — a name, a scope (a bucket view or
*Everything*) and an as-of date. It copies **no** transactions, quantities or
prices: the state it represents is derived from the transaction ledger on
demand, so a snapshot can never drift from the data, and deleting one never
touches a transaction. Names are unique per scope and the as-of date cannot
lie in the future.

**The comparison is the surface.** With at least one snapshot the page opens
on the newest one's comparison; the list beneath selects which snapshot is
compared (the row in comparison is marked, and the URL carries
`?snapshot=`). The comparison shows the counterfactual:

- **Real (TTWROR since the as-of date)** vs. **Frozen (hold)** — the real
  time-weighted performance since the as-of date against the frozen set's
  price return; the frozen figure carries the snapshot's position set valued
  at the as-of date and valued today, buy-and-hold over the real stored quote
  history (daily closes, EUR-hub exchange rates of each day). TTWROR
  neutralises deposits and withdrawals, so fresh money does not distort the
  comparison.
- The shared chart with both series as **percent change since the as-of
  date** (solid = frozen, dashed = real) with its legend, a basis line
  stating what is compared and on what basis, and the same data behind the
  **Data as table** disclosure.

**The two sides are not measured on one basis, and the page says so.** The
frozen side takes no trades and no flows: it pays nothing, ever. The real side
is TTWROR, which treats fees and taxes as part of the return — so every trading
cost since the as-of date depresses it, and the frozen side wins by default for
as long as those costs are unrecovered. That is precisely the window in which
this comparison is usually read.

So when trades actually cost something, three more figures appear together:

- **Real TTWROR before transaction costs** — the same daily walk with the
  window's trade fees and taxes reclassified as money leaving rather than as a
  loss;
- **Transaction costs** — their total, in the base currency;
- **Earned back?** — *yes* when the real return is already ahead of the frozen
  one; *not yet*, with the remaining gap, when it is ahead before costs but not
  after; and *behind even before costs* when the costs are not the reason and
  the changes have not paid off on their own merits.

They are always shown together and never the pre-cost figure alone — on its own
it is a number that flatters. **Transaction costs** means the fees and taxes
booked *on a trade*; a cross-currency trade's count in its cash account's
currency, the currency the broker charges them in. For a snapshot bound to a
view, a trade's fees and taxes count when the shares it bought or sold are in
the view, wherever the cash account that paid is: that is exactly when they
lowered the view's return. Topping up a position of the view from an account
outside it costs the view the fee; buying into a depot outside the view from
the view's account does not, because the fee left the view with the money.
The benchmark comparison's "Paid in the period" line follows the cash account
instead, so for such a trade the two can differ. Standalone fee and tax
bookings stay inside the return on
both sides, because a custody charge is not caused by a trade and the frozen
holder would have paid it too; dividend withholding stays in as well, since it
belongs to the dividend gap below rather than to this one.

The comparison renders first and large, the snapshot list beneath it with
**Delete** in each row's menu, the create form behind the closed **New
snapshot** disclosure and the explanation behind the ⓘ on the heading. The
comparison is **gross and price-return only** in
v1 — dividends the frozen positions would have paid are not yet included; the
page states this, and which costs count as transaction costs, behind the ⓘ
beside the comparison's heading. Securities without a usable quote or
exchange rate at the as-of date are **excluded and listed** in an attention
note that leads with their count, rather than silently valued at zero. The same comparison is
available over the [API and MCP](integration/api-and-mcp.html).

## Tax (recorded broker statements)

The **Tax** tab of the Wealth area records the tax block of a broker statement
— the `Verlustverrechnungstöpfe` / `Freistellungsauftrag` section of an annual
`Steuerreport` or `Erträgnisaufstellung` — and reads the **tax-free trim
budget** off it: how much realised equity gain is still free of
Kapitalertragsteuer at that institution.

**These numbers are recorded, never derived.** Portfolixir cannot compute the
German tax pots from the ledger, and does not try — but not for the obvious
reason. Portfolixir *does* match lots **FIFO**, the method German
capital-gains taxation mandates: the [trade
list](integration/api-and-mcp.html) reports which stock each sale consumed and
at what cost. (Holdings valuation separately uses a running average, because
"what did my position cost on average" is a different question; ADR-0004 /
ADR-0011.)

What FIFO yields is a **gross gain** — and a gross gain is not a tax pot.
Four things stand between them, and none is in the transaction data:
Teilfreistellung (the partial exemption by fund type), Vorabpauschale, the
chronological order in which the allowance was consumed across *all* income at
that bank, and certified loss carry-forward from years before the first
recorded booking. On top of that, the pots are kept by the bank per
**tax-reporting institution**, and Portfolixir models depots, not institutions.
A derived pot would therefore be wrong, and invisibly so — so the statement is
transcribed instead. **The recorded statement remains the authority, and none
of this is tax advice.**

What is recorded, per institution, taxpayer, tax year and statement date: the
taxable investment income, the allowance granted and used, the equity and other
loss pots, the certified loss carry-forward, the foreign-withholding pot and
the amount credited, and the withheld Kapitalertragsteuer, Solidaritätszuschlag
and Kirchensteuer.

**Enter every amount without its sign.** A loss pot is stored as the *volume of
loss available for offsetting*, not as the negative number the statement
prints. A negative input is rejected with a message saying so rather than
silently flipped — silent sign normalisation is how a transcription error
becomes a permanently wrong number. The statement list then renders the pots
with the statement's printed sign, so a recorded row stays visually comparable
to the paper.

**The page is a budget dashboard plus a check list.** Taxpayer and tax year
are segmented controls (the scope is in the URL, `?holder=…&year=…`). A
taxpayer or institution is one identity however it was typed: the name is
stored composed, without invisible characters and with single spaces, and
matched without regard to case, so "Anna Muster" and "ANNA MUSTER" are one
entry in the taxpayer control with one budget, and a bank recorded as
"Bank Eins" and as "bank eins" is one institution in it (E25 S6). Names
recorded before that rule are stored the same way by the upgrade, each change
in the audit journal; a name that would then equal another record of the same
key is left as it was and named in the upgrade's log, for you to correct or
remove one of the two on this page. The budget renders as a meter: the remaining amount as the value, the allowance
utilisation as a fill level with no threshold colouring, the as-of date and
the covered institutions on the basis line, and the composition — equity loss
pot, remaining allowance, the statutory ceiling — beside it with an ⓘ for the
recorded-not-derived rule. A stale or incomplete budget is a data note beside
the meter with its remedy inside ("Record a new statement"). The recorded
statements are a list; each consistency finding is a data note on its row
with the check control inside, and "Correct" and "Delete" sit in the row
menu. Both entry forms open from a disclosure and are closed by default; the
sign convention is field help on the amount inputs, and the configured
Freistellungsaufträge sit behind a disclosure that states their purpose.
What your agent wrote with its token is marked with the word "Agent" (K12):
a statement it recorded reads "recorded · Agent" instead of "recorded
manually", one you recorded and it corrected last reads "recorded manually ·
corrected · Agent", an allowance order it put carries "· Agent", and the
basis line names "(Agent)" after each institution whose counted statement is
the agent's. Your own entries carry no word.

**The trim budget** is the equity loss pot plus the remaining allowance
(`granted − used`). It is always shown **with its as-of date** and warns
**stale** only when the staleness is substantiated: when tax-relevant
bookings dated after the statement consume pots or allowance, or when the
statement is more than 90 days old. The badge names its reason — a quiet
ledger keeps an older statement usable instead of permanently flagged.
Across institutions it rolls up per taxpayer and year — always naming which
institutions it covers, quoting the as-of of its **oldest** component, and
marking itself **incomplete** when an institution has a configured
Freistellungsauftrag but no recorded statement for the year. It is a **decision
input, never an instruction**: Portfolixir does not place, store or transmit
orders.

**Self-checking transcription.** Withholding follows the closed formula of
§ 32d Abs. 1 EStG, so a recorded statement can check its own arithmetic. Two
contradictions **block the save**: allowance used above allowance granted, and
church tax withheld while the church-tax rate is zero. Everything else is an
**advisory** that never blocks anything — the withheld tax, surcharge and
church tax reconstructed from the statement, year-to-date figures that fall
between two statements of the same year, a recorded allowance that disagrees
with the configured Freistellungsauftrag, and configured orders exceeding the
year's statutory ceiling. An advisory names the two numbers and the gap; it
never proposes a "corrected" value. A tolerance band of `max(1.00, 0.05 %)`
absorbs the cents that legitimately accumulate from per-settlement rounding.

**Configuration behind it.** The statutory rates and Sparer-Pauschbetrag
ceilings are **year-scoped data**, seeded for 2009–2026 — the allowance changed
from 801/1.602 € to 1.000/2.000 € in 2023, so an older statement is checked
against the law that actually applied to it. A year with no data is reported as
missing rather than approximated from a neighbouring year. The personal
situation is an **effective-dated profile** per taxpayer: church-tax liability (defaulting
to *not liable*) and single or joint assessment. A snapshot freezes the
church-tax rate in force at its statement date, so editing the profile later
changes future entries and never rewrites a recorded one. A rate recorded over
the API or MCP is kept as sent, a rate of 0 included, so a statement that
prints no church tax is not given the profile's rate, and church tax withheld
beside a rate of 0 is refused.

Everything on this page is available over the
[API and MCP](integration/api-and-mcp.html).

## Risk (concentration and movement)

The **Risk** tab of the Wealth area shows two things that answer one question
— how concentrated is the portfolio, and how much does it move — over the
**steerable basis** of the active view (the view is named in the header).

- **Own rules** at the top: the operator's caps, floors and bands (ADR-0049)
  with their findings, breached and undetermined first. A rule's **name is a
  link** that opens its dialog, the one place where the rule is changed (a new
  version from a date; the previous one stays readable), **renamed** or
  retired. A rename changes only the label: it creates no version, the new
  name reads for the rule with all its versions, and the audit journal keeps
  the previous name. A retired rule is renamed the same way from the list of
  retired rules. A rule on a security you have since retired still names that
  security in its words (issue #944); where an active security carries the
  same name, every rule's words tell the two apart by their ISIN. A new rule
  cannot pick a retired security. Risk shows the rules of the active view, so a rule that
  applies in another view is found in that view: when deleting a view, a
  category, a classification or a security is refused because rules read it,
  the refusal names the rules with their status and view, and each name links
  to Risk in the view the rule applies in; for a view, a category or a
  classification the delete dialog shows that refusal as soon as it opens,
  before any delete is clicked. A rule whose line in force the
  agent wrote with its API token ends its words with **"Agent"** — scheduled
  and retired rules too — and the dialog's version list names the author of
  every version, "Operator" or "Agent" (E25). A rule the agent named last
  carries "Agent" after its name too (H14). Your own rules carry no word.
  The agent's rules are in force like yours; the word only says who drew the
  line. How to write, read, change and end a rule, step by step, is in the
  [Own Rules Guide](guides/own-rules.html).
- **Portfolio metrics**, one year: the annualized **volatility**, the
  **maximum drawdown** with the day it started, its low and the day it
  recovered, the **risk-adjusted return** (at a risk-free rate of 0 it is
  return per unit of risk), and the highest **correlation** among the largest
  positions. These are measured over the flow-adjusted daily returns of the
  TTWROR chain, so a deposit or a withdrawal never counts as movement: a saver
  and a holder on the same prices read the same risk. A figure without enough
  history says **"not computable"** with how many observations it had and how
  many it needs, instead of showing a number it cannot stand behind.
- **Crashes**, after the portfolio metrics: the market crashes a benchmark
  of your choice went through, and for each the securities that fell
  furthest, rose and recovered best; described under [Crashes](#crashes)
  below.
- **Largest single names**, with each weight and the threshold it is above or
  below — above 10 % for a single stock (7 % is the first line), above 25 %
  for an ETF. The threshold is named, not judged.
- **Concentration (HHI)** on its 0–10,000 scale with its band (low below
  1,500, concentrated from 2,500).
- **Asset-class caps**, where a cap is set over the API.
- **Correlations** of the largest positions behind a disclosure, converted to
  the base currency first and computed only on days both securities closed.
  The basis line, and the line above the pairs, name how many of the largest
  positions they run over: the matrix covers at most the 20 largest, however
  long the list.

The page reports; it does not recommend. The same figures are on
`GET /api/v1/portfolios/:portfolio_id/risk` and the MCP tool
`portfolixir.portfolios.risk`, with all three windows.

### Crashes

The **Crashes** section answers, for one market crash, which securities fell
furthest, which rose, and which recovered best afterwards, each beside the
market's own line (FR-54,
[ADR-0058](decisions/0058-crash-windows-detected-by-rule-ranked-by-price.html)).
It compares prices and gives no advice: no list says what to buy in the next
crash.

**How a window is found.** A crash window is read from the closes of one
security you choose, the **crash benchmark** (an index ETF, say). A window
opens once the crash benchmark closes 10 % or more below its high so far; it
starts on the last day at the high and its low is the lowest close before
the benchmark is back at that high, the earliest of equal lows. It has
recovered on the first close at or above the high, and the next window can
only start after that, so a fall in several legs without a recovery in
between is one window. The rule reads the benchmark in its own currency with
splits adjusted, so a split is not a fall, and it skips a day without a
close. Nothing about the window is stored: it is found again whenever the
page or an agent reads it, so both always see the same windows, and a
corrected quote can move a window or make it disappear. A window that has
not recovered yet is **provisional**: its low is the lowest close so far and
moves, with every list, while the benchmark falls further.

**Choosing what to see.** One bar of controls leads the section:

- **Window**, every window newest first, each with its name, its dates (or
  "ongoing") and "manual" where a person drew it;
- **List**: **Losers**, **Winners** or **Rebounders**;
- **Securities**: **In depot**, the securities the active view holds today
  (with no view chosen, Everything: the securities held today in any
  depot), or **Whole catalogue**, every security in the catalogue.
  Securities marked as a benchmark are in no list, and neither is the crash
  benchmark itself.

The section opens on the newest window, the losers and **In depot**. The
choice is kept in the address, so a link reopens the same list.

**The window line** names the window (or "Unnamed"), whether it is
**detected** or **manual**, its high and its low, the crash benchmark's fall
in its own currency and the day it recovered. **View in holdings** opens
Wealth's Holdings with the window as a custom range, from the high to the
low (to today while it is ongoing), on the view the page's address names. A window that ends before the first
booking of this view shows no link and one line instead, "The view begins on
…: there was no depot in this window", because Holdings would open a
different period than the link names; a view without any booking says so.

**The list** shows eight securities, each as a bar of its figure in EUR
against a dashed line, the crash benchmark measured the same way, with the
figure in percent and its difference from the benchmark in percentage
points:

- **Losers** and **Winners**: each security's price return in EUR from the
  window's high to its low, lowest or highest first. When few securities
  rose, the winners keep their minus signs.
- **Rebounders**: each security's rise from its own low (its lowest close
  between the window's high and low) to three calendar months after the
  window's low, highest first. **Days to pre-crash close** counts the
  calendar days from its own low until it first closed again at or above its
  close on the day of the high, or reads **not yet**. While those three
  months have not passed, the list is measured to the last close, marked
  provisional, with the day it completes.

In the whole catalogue, a security a depot holds today carries **in depot**.
The price for a day is the last close on or before it, at most 7 days old,
converted to EUR at that day's exchange rate. A security without a close at
the window's start or end, or without an exchange rate, has no answer: it is
never shown as a zero, the line under the list counts it per reason, and
"show" lists it. Equal figures are ordered by name, then ISIN. The basis line
under the list says what was measured, names the dashed line "crash
benchmark" (its name heads the column of differences), and ends with the
securities it read: "only securities in the catalogue" at *Whole catalogue*,
"only securities held today" at *In depot*, or "only securities the view
holds today" at *In depot* in a view. A security that failed and was removed
is in no list, and at *In depot* neither is one sold before today, so the
lists, and the rebounders most of all, read better than the market did.

**Crash windows**, the disclosure under the list, holds everything that
changes the windows:

- **The rule and the crash benchmark**, with **Change** beside it. Without
  one, a note at the top of the section says "No crash benchmark chosen: the
  rule detects no windows, manual ones still apply", with **Choose crash
  benchmark**. The choice is a select with the groups **Benchmarks** and
  **In holdings**, the same as the performance section's benchmark picker,
  and is saved there, in the section; there is no settings page. It applies
  to this page and every agent alike, and the change is in the audit
  journal. The names you gave stay with the former crash benchmark and come
  back when it is chosen again.
- **Every window** with its name, high, low, decline, recovery, the longest
  gap between two closes in days, and its kind. A detected window is named
  with **Name**, renamed with **Rename**, and its name removed with **Delete
  name**; a name never moves its dates, which stay the rule's.
- **Add window** draws a **manual** window: a name (at most 80 characters),
  a high and a low, the low after the high, neither in the future. It may
  overlap a detected window or another manual one, such as the first weeks
  of a war inside a longer bear market that the rule reads as one window.
  Its dates were chosen by a person, who may have known what came after, so
  it reads "manual" wherever it is shown. It is changed with **Edit** and
  removed with **Delete**. Without a crash benchmark its lists carry no
  dashed line and no difference; the order is the same.
- **Names without a window**: when the closes change (a re-sync, a manual
  quote, a split booked later), a detected window may start on another day
  or vanish. Its name is then never moved to another window by a guess: it
  is listed here with the benchmark it was given for. A name given while
  another crash benchmark was chosen is listed too, in a table of its own
  under the sentence that it is hidden and returns once its benchmark is
  the crash benchmark again. **Make a manual window …** keeps its start and
  asks for the low, which was never stored; **Delete** removes the name.

On a phone the windows are rows: the name over its high and low, the kind
and the actions under them, the decline and the recovery on the right.

**Without a portfolio** the Risk page has no holdings to measure, but the
Crashes section is still there under its empty line, over the whole
catalogue: the windows, their lists and the crash benchmark's choice, with
no "Securities" choice and no "View in holdings".

**Privacy mode** changes nothing in this section: it holds percentages, dates
and day counts only.

The same windows and lists are `GET /api/v1/crashes` and
`GET /api/v1/crashes/:key/rankings`, and the MCP tools
`portfolixir.crashes.list` and `portfolixir.crashes.rankings`; names, manual
windows and the crash benchmark are written through the API and the
companion as well, under the token's name, as described in
[API and MCP](integration/api-and-mcp.html#crash-windows-adr-0058).

## Predictions (how the recorded calls have scored)

The **Predictions** tab of the Wealth area (`/predictions`) is the
calibration report of ADR-0055: how well the recorded predictions — the
agent's and your own — have scored, **across all securities and
independent of the active view**, which its subtitle says. It measures
how much weight a call deserves; it recommends nothing.

- **Author and model** chips at the top narrow the whole page: *All*,
  *Operator* or *Agent*, and each model an agent has named (a second click
  on a model clears it). The filters live in the address, so a filtered
  report can be linked: `/predictions?author=agent&model=…`.
- **Calibration**, with how many calls are resolved, open and not
  resolved: the **Brier score** with its standard error beside the
  reference 0.25 (the score of always saying 50 %; lower is better), the
  **sharpness** (how far from 50 % the calls are stated: saying 50 % to
  everything is perfectly calibrated and says nothing), the **hit rate**
  with its standard error beside the mean stated probability, which a
  calibrated author's hit rate matches, and the resolved count. Open and
  unresolved calls count in no score; they are counted. The **ⓘ** gives
  every formula.
- **By probability**, the five bands 0.50–0.59 to 0.90–0.99. A band shows
  its hit rate only from **20 resolved calls in it**; until one does, a
  sentence says why and one line counts the calls per band, and the Brier
  score with its standard error carries the finding. Expect that for a
  long time: it is the honest answer for a small sample.
- **By author and model**: the same figures for the operator, the agent
  over all its models, and each model, so a change of model shows.
- **All predictions** across securities, newest first: the day made and
  the author, the security (a link to its Predictions tab) and the claim,
  the probability, the status (a call not resolved names its reason) and
  the excess once resolved. The chips *All*, *Open*, *Due*, *Resolved*
  and *Not resolved* carry their counts; **Due** lists the open calls
  whose resolution day has come, the API's `due_before` query. On a phone
  the groups and the list are two-line rows.

The same report is `GET /api/v1/predictions/calibration` (with `author`,
`model`, `from` and `to`) and the MCP tool
`portfolixir.predictions.calibration`; the list is
`GET /api/v1/predictions` and `portfolixir.predictions.list`. The page
shows the figures those reads answer.

## News

Portfolixir fetches news feeds that you or your agent register, and keeps
what they bring as short records, never as articles (ADR-0056). The agent
reads it all through its tools; you read the same on the **News** page and
on each security's **News** tab, and what you decide to keep becomes a
research-log entry drawn on the security's chart.

- **Feeds and sources are registered by the agent** (or by you over the
  API): an issuer's newsroom or a filing feed bound to a security, a theme
  feed bound to a category, or a news search feed bound to nothing, and a
  tier for a source's domain. They are registered, changed and removed
  through the API and the companion; the page shows them and edits
  neither. A security's news identity — the names and symbols that stand
  for it — is set on the security, and a security you do not hold can be
  watched.
- **Fetched** on each feed's interval, each feed on its own: a feed that
  fails never stops another, and a feed's URL is checked before every fetch
  so it never reaches a private address.
- **Matched**: an issuer's or a regulator's item belongs to its security by
  construction; an item from a news search lands on the one security it
  names, and one that names none, or several, waits as unassigned or
  ambiguous until you or the agent assign it. Nothing is guessed.
- **Deduplicated** into stories: the same release from several sites, in one
  language, is one story. Its representative is chosen by the source's
  tier and, within a tier, is the item the server saw first: never by a
  publication date an item claims.
- **Labelled from outside, if you want:** a model you run outside the app
  can give a story an event type, a materiality from 0 to 3 and a tone
  (see "Running a labeller" below). A label is a machine's proposal: it
  sorts the stories and leaves out search and theme stories below the
  agent's threshold, and it never hides what an issuer or a regulator
  said. Without a labeller everything works; only the count of unlabelled
  stories grows.
- **Health**: each feed's last successful fetch, its errors, its yield
  (the stories kept in the research log over its items of 30 days) and
  `stale` once it has had no success for 24 hours, so a dead feed reads
  differently from a quiet security.

Items are kept 90 days, excerpts at most 600 characters; a story kept in
the research log keeps its items. The agent's tools — the digest of what
is new per security, a security's stories, one story with its link, the
health, the registry of feeds and sources, the assignment — are described
in [API and MCP](integration/api-and-mcp.html#news-reads-adr-0056).

A filing feed on `sec.gov` needs your contact in the user agent the fetcher
sends, as the SEC asks: set `PORTFOLIXIR_NEWS_USER_AGENT` as
[Home Deployment](home-deployment.html#secrets-and-settings) describes. Until
it is set, such a feed makes no request and reads `user_agent_missing`. It is
sent to `sec.gov` and its subdomains only; every other feed's host receives
the application's own user agent.

### The News page

**News**, in the main navigation after Securities, answers two questions
at once: what is new, and is the collector alive. It has no logic of its
own: each part reads what the agent's tool reads for the same request,
with the tool's defaults, so the two never disagree. A line on top of
every tab sums up the feeds' health: how many feeds, how many stale or of
low yield, the errors of today and yesterday, the items of 24 hours,
today's unassigned and ambiguous items, and what was dropped.

- **Reports** (`/news`) holds two parts. **To assign** lists the search
  items no security, or several, claim — ambiguous ones first, each with
  its candidates — and a picker with the candidates first and then every
  security of the news universe. **Assign** files the item under the
  security chosen, as the agent's `news.assign` does: its stories are
  regrouped at once and the audit journal records you as its author. It
  is the page's only write. **New per security** is the agent's digest of
  the last 24 hours, one row per security with its new stories, its top
  story and its label, then what the digest left out (securities without
  news, search and theme stories hidden by the threshold). It is read
  without a reader of its own, so opening the page moves no agent's
  position, and it reads the whole news universe, not the selected view.
- **Feeds** (`/news?tab=feeds`) lists every feed in the order it was
  registered: its URL with the last error, its class, what it is bound to
  and its language, the last good fetch, the counts of 24 hours and 30
  days, how many stories were kept, its yield, and its state — *ok*,
  *paused*, *stale*, *low yield* (at least 50 items in 30 days and none
  kept) or *last fetch failed*. Nothing switches a feed off by itself: you
  decide, through the agent or the API.
- **Sources** (`/news?tab=sources`) lists every rated domain with its tier
  and whether it was set by hand or is a default; a domain without a row
  counts as `awareness`, and a blocked one's items are dropped when they
  are fetched. A rating reaches what is already stored: changing a
  domain's tier re-rates its stored items at once, and each story's
  representative follows; blocking it removes its stored items. An item
  already kept in a research-log entry keeps the tier it was kept at
  (ADR-0056 E1).

Titles, domains and links are a feed's text, shown with every invisible
character spelled `[U+XXXX]`. A label's event type reads in words, and the
label carries the chip **machine-made**; a story without one reads **no
label**. On a phone every table becomes two-line rows. The privacy mode
changes nothing here: the page shows no amount.

### The security's News tab

The security's **News** tab, after Research, lists the stories the news
layer keeps for that security, newest first, as the agent's `news.list`
reads them: the title (and how many sources carried the same story), the
source's domain and tier, the time and the label, with the week's count of
stories, primary ones and the highest materiality on top. A story already
in the research log reads **kept**.

**To the research log** opens the entry form pre-filled from the story,
exactly as the agent's `notes.append` with the story fills it: the kind
(evidence, or event result), the headline cut from the title at 80
characters, the event type and the tone from the story's label, and, shown
but not offered, the date, the source link and the source quality, which
are the story's. You write the entry's text and may change the kind, the
headline, the event type and the tone. Opening the form writes nothing;
only **Save to the research log** does, as you, and the story then reads
**kept**. It stores what the form shows: a field you cleared stays empty,
and a label the outside model writes while the form is open is not taken.
Should the story's date, source link or source quality change meanwhile,
nothing is written and the form shows the story anew with a line saying
so. A title with an invisible character cannot be a headline: the form
shows the character spelled, such as `[U+202E]`, says so, and you type
your own. Keeping the same story a second time is the API's. The tab's
times are in UTC.

### Notes on the chart

A research-log entry with a headline — one kept from a story, or one the
agent wrote with a headline — is drawn on the security's chart as a pin at
the top edge, at the entry's date, over a dashed line to that day's close.
Its colour and its sign are the tone: plus for positive, minus for
negative, none for neutral or no tone. Several entries on one day are one
pin with their count. The tooltip reads each headline over its event type,
tone and date. An entry a later one supersedes, and every story or item
that was never kept, is not drawn. **Show notes**, beside **Show
transactions** on the Chart tab, switches the pins off and on; the
Overview's small chart has the same toggle under it once there is a note
to draw. The privacy mode keeps the pins: they name no amount. The Research
tab shows each entry with the same two lines, its headline over its event
type and tone.

### Running a labeller

A labeller is a small script of your own that hands the unlabelled stories
to a model and writes back what the model returns, on your machine. It
holds its own named token, and the model never holds the token: the model
returns JSON to the script, and the script writes labels and nothing else
(ADR-0056 §7).

1. Give the labeller a token of its own: add an entry to
   `PORTFOLIXIR_API_TOKENS` such as `labeller=<token>` (made with `openssl
   rand -base64 48`) and restart the application. Every label it writes is
   journaled under that name.
2. Let the script read the stories without a label of its prompt version
   (`GET /api/v1/news/unlabeled?prompt_version=…`), hand them to the model
   as data, and write each label it gets back (`PUT /api/v1/news/labels`).
   The write is closed: any field outside the label's schema is refused,
   so a label cannot assign, hide or change anything else.
3. Or run the MCP companion for it over stdio with
   `PORTFOLIXIR_MCP_PROFILE=label` and that token as
   `PORTFOLIXIR_API_TOKEN`: the `label` profile lists only those two tools.
   Leave your agent's companion on `read`, `book` or `full`, which do not
   list them.
4. Change the prompt, change `prompt_version`: the reads follow the version
   of the label created last, and the new version's stories come back as
   unlabelled until it has labelled them. Run one prompt version at a time:
   two labellers on different versions make every read follow whichever
   wrote last (an open question of ADR-0056's amendment of 2026-11-09, D10).

The details of both calls are in
[API and MCP](integration/api-and-mcp.html#news-labels-adr-0056-7).

## Imports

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

### What a Portfolio Performance CSV requires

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

### A negative tax inside a row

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
currencies takes the Gesamtpreis as its settlement amount; any other booking
takes it as its cash.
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

### Files and rows the preview refuses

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
- **A JSON row of a kind that books on a security, without one** (issue
  #1305): a `DIVIDEND`, `PURCHASE`, `SALE`, `INBOUND_DELIVERY`,
  `OUTBOUND_DELIVERY` or `SECURITY_TRANSFER` with no `security`, *dividend
  without a security — row not imported*, each kind in its own words.
  Before, such a row previewed clean and the confirm then refused the whole
  file. An interest payment, a fee or a tax books with or without a
  security.
- **A JSON row that moves cash with a negative `amount`** (issue #1307):
  Portfolio Performance writes the amount without its sign, and the kind
  carries it. *removal with a negative amount (-10.00): give the magnitude;
  the kind carries the sign — row not imported*, each kind in its own words.
  Write `10.00` and drop the file again. It is named before the reasons
  above.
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

### Transfers in a Portfolio Performance CSV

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

### What a re-import preserves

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
[API and MCP](integration/api-and-mcp.html) reference so an agent reads it
where it reads the endpoints.

### What a re-import checks first (ADR-0050)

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
[Accounts and Depots](#accounts-and-depots)). A rename keeps the previous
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

### Bookings already imported, with a different amount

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
with the same date, security, quantity and figures is still found. Like the
import, the correction is an operator action with no API route and no MCP
tool; an agent reads the corrected bookings through every existing read.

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
  cash, price, quantity, fees or taxes you or an agent changed after the
  import, as the audit journal records it: it stays as you made it, and the
  line names what the file states. A settlement leg a backfill wrote, a
  merge's re-pointing and a note are not such a change. A booking you or an
  agent entered by hand, which a row's figures match, counts as made by hand
  too, with the date of its entry.
- **N stored bookings match** — a row found by its figures that two stored
  bookings match (two equal sales on one day): correct the right one by hand.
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

### Security matching and the mapping step

Securities in the file resolve against existing records through a
deterministic **stable-identity ladder** (ADR-0029): ISIN first — current
ISINs, then recorded former-ISIN aliases —, then WKN, then ticker+currency,
then name+currency. Each tier only applies when the identifier is present on
both sides, and only when it selects exactly one candidate. Matching never
changes the matched security's master data: a rename in the export updates
nothing implicitly. A security the import creates for an earlier row of the
file is matched by the later rows as a stored one is: the preview resolves
each row in file order, counting the securities the import will create on
the rows before it, so it shows a later row as the import will book it
(matched onto that creation, or a decision when its identifiers point
elsewhere). A security you choose to create on a decision row is not
counted until you confirm.

The preview's **Securities from the export** panel shows the outcome:

- **Matches** are summarized in a collapsible list, each labeled with the
  tier that matched it (for example *matched via former ISIN* after a
  recorded ISIN change).
- **Plain new securities** stay collapsed as a summary; expand the list to
  remap any of them onto an existing security instead. Each row reads
  *Created as new: \<name>*; **Map elsewhere…** opens a search in the row
  (name, ISIN, WKN or ticker; nothing is suggested before you search), and
  the hits are cards with the security's currency, ISIN, creation date and
  bookings. A pick reads *Mapped to: \<name>* with **Change…**, and the
  summary counts only the securities still to be created.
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

## Quotes and Charts

### Quote History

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

#### A quote that does not match the bookings (issue #1101)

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
cost is. Wealth → Holdings names each position of its
scope with the booking and the quote of its day, linking to the security's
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

#### Releasing manual quotes (T-9)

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

[![The Release manual quotes dialog over a security's Quotes tab: From and To, the All chip and the five newest stretches with their counts, the line saying there are seven stretches, the sentence on what happens, and the confirm naming 13 manual quotes](screenshots/quote-release.png)](screenshots/quote-release.png)

*Releasing manual quotes on the synthetic demo dataset, in the German
interface.*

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

### Security Detail Chart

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
- A *Log scale* toggle (logarithmic Y-axis).
- A *Show transactions* toggle that overlays buy/sell markers from the
  ledger — shape-coded triangles (▲ buy, ▼ sell), so the direction is
  readable without colour.
- A *Show notes* toggle that draws the research-log entries with a headline
  as pins at the chart's top edge (see [Notes on the chart](#notes-on-the-chart)).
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

**Recording a split.** The detail pane's **Record split** button opens a
guided wizard: enter the ratio as new:old shares (2:1 doubles the share
count, 1:10 is a reverse split) and the effective date, and the dialog
previews the effect live — quantity before and after the effective date plus
the resulting current position, one row per affected portfolio — together
with every warning before anything is written: an effective date that
predates the imported history (the quantities may already be post-split), and
the quote-basis check on the stored closes around the effective date
(contradiction or too few quotes to verify). Confirming books the same
first-class split ledger event the API and MCP tools create — one journaled
transaction per positioned portfolio, atomically — and the chart, holdings
and transactions refresh immediately. Invalid input (a 1:1 ratio, a future
date, no held position, or a second split on the same day, which is rejected
naming the already-booked event) stays inline in the dialog.

## Interface behavior

- The active page title and short context line live in the top bar. Page content
  starts directly with a full-width workspace, so every active menu route uses
  the available space without a repeated page-level heading or outer page
  gutters.
- The securities list uses a full-width workspace instead of generic panel
  chrome; the toolbar remains pinned to the workspace top and the table uses
  the full horizontal width below it.
- Action feedback is **inline, not a floating toast**: while a background
  action runs (price sync, logo lookup) the triggering control shows a busy
  state, and the result appears in the page flow near the controls — success
  as a note, a failure as a problem note with the reason. A result stays
  visible until the next action, a navigation, or its explicit dismiss
  control; nothing disappears on a timer.
- In a classification tree, categories are collapsed by default (click a
  category to expand it); searching expands the matching categories. Long
  security names are truncated to one line with the full name on hover, and the
  ticker is shown next to the name.
- Each assigned security shows its **current quantity** (summed across every
  securities account of every portfolio) and its **current market value** in
  the EUR hub, valued from the latest quote (falling back to the latest own
  trade price, like the portfolio valuation). Holdings and values are loaded
  **once** for the whole tree after the page connects, so a large tree never
  triggers a query per row.
- A **Current positions only** toggle is on by default. It hides securities no
  longer held (zero current quantity) so legacy or fully sold assignments do
  not clutter the tree. Nothing is silently dropped: each category shows a
  **+N without holdings** counter for the hidden securities (**+N not in the
  view** under a view, counting what the view holds none of), and turning the
  toggle off reveals them again.
- Each category row aggregates the **value** and the **position count** of the
  securities currently visible in it and its sub-categories, so the totals
  follow the toggle. Since issue #805 (the 2026-09-12 review's C8, variant A)
  the figures stand in named, right-aligned columns under one head —
  **Positions · Value · Cost · Result** — an empty category prints 0
  positions and a quiet "—" for its value, cost and result instead of a row
  of zeros (a count is always a number; the dash, muted, says there is no
  figure to state), the result's percentage reads "+13.7%", the
  hidden-positions count is a
  muted suffix of the category name, and the result's basis ("today's
  composition, not a period return") is a basis line with an ⓘ; on the phone
  the row keeps the value and the result, on two lines: the category's name
  (wrapped rather than cut) with its hidden-positions count first, the value
  and the result under their column heads below it.
- **The menu has three groups** (ADR-0022's amendment of 2026-11-21,
  ADR-0062 §9, Sprint 31):
  - **Dashboards**: your dashboards in the order you gave them, each
    opening `/dashboards/<id>`; with none stored, the shipped template
    **Overview**, marked **Template**, which opens `/`. Last comes **New
    dashboard**.
  - **Discover**: **Wealth** (with its tabs, until its sections become
    widgets), **Securities**, **News** and **All widgets**.
  - **Maintenance**, quieter, at the foot: **Transactions** (with its Import
    tab), **Accounts & depots**, **Views**, **Classifications** and the
    **Audit journal**.

  The entry of the page you are on is marked, as before. The menu lists
  only what exists — no disabled roadmap placeholders. Cash flow is a tab of
  Wealth and Import a tab of Transactions, not menu entries of their own.
  Buckets have no menu entry (ADR-0024): they are managed as chips on the
  Accounts & depots rows and on the Views page, which the view switcher's
  **Views** link opens. **Every address of the earlier menu still answers**
  (`/portfolio`, `/cashflow`, `/snapshots`, `/tax`, `/risk`,
  `/predictions`, `/securities`, `/news`, `/transactions`, `/imports`,
  `/portfolios`, `/buckets`, `/classifications`, `/journal`; `/income`
  still leads to `/cashflow`), so a bookmark or a link in these pages
  keeps working.
- **All widgets** (`/widgets`, ADR-0062 §1) is the catalogue as a page:
  every widget the app has, by topic (Overview, Performance, Allocation,
  Risk, Analyses), each with the sizes it takes as chips (S, M, L, XL,
  and **Full** for its own page) and **add ›**. **Search …** keeps the
  widgets whose name holds what you type. **add ›** asks which of your
  dashboards: the widget goes there at its smallest size, at the first free
  place of the grid (row by row, left to right), as one write in the audit
  journal; the page then says where it went and links the dashboard. If
  that dashboard was changed since the list was read (another tab, your
  agent), nothing is added: the list shows the dashboards as they are now,
  and you choose again. A dashboard holding 40 widgets, the most it takes,
  is refused. With no dashboard stored yet, the choice offers to copy the
  template **Overview** with the widget, or to start a **New dashboard**.
  The widgets each later screen's rework brings stand **dashed**, with
  "comes with its screen's rework" (Contribution by position, Predictions,
  and under **Income and tax** Income, Fees and taxes, Tax allowance): they are
  shown so you know they are coming, and cannot be added yet — the API
  refuses them in a layout as unknown kinds too.
- **New dashboard** (`/dashboards/new`, Sprint 32) opens a gallery:
  **Start empty**, then **Like today's pages · the starter dashboards**
  (Overview, and each screen of Wealth as its pass lands), then
  **Themes**: **Crypto Lover** (the Bitcoin cycle, performance, tops and
  flops, distance to high and crashes compared; it asks for your crypto
  view) and **Pullbacks** (the crash chart over the year and pinned to 1M,
  crashes compared, tops and flops pinned to 1W and to 1M, and the
  rebounders after the last crashes).
  Each card shows its grid in miniature, how many widgets it
  holds and which; a template whose widgets are not all built is not
  shown. A click opens a dialog with the name, suggested from the
  template's title and, where a dashboard of yours already has it, as
  "… (2)"; a theme that asks for one also asks for its **view**, the
  dashboard's own (none follows the bar's). **Create** stores it, one write
  in the audit journal, and opens it (Start empty in the edit mode with the
  catalogue open); it joins the end of the menu. A name that is empty, longer than 60 characters or carries a
  control character is refused at the field; with 50 dashboards stored,
  the most an instance keeps, a new one is refused with that reason.
- **On a narrow window** (under 600 px, a phone held upright) the menu is a
  **tab bar at the foot**: **Dashboards**, **Securities**, **News** and
  **More**. **More** opens a sheet with the rest of Discover (Wealth, All
  widgets) and all of Maintenance; Esc or a tap outside closes it. On a
  dashboard the title is the **dashboard switcher**: "Overview ▾" lists your
  dashboards and **New dashboard**. **On a short window wider than tall**
  (a phone turned sideways, under 900 px wide) the same four entries stand
  as a **rail at the side**, so the page keeps its height. From 900 px the
  sidebar is the menu, collapsible to its rail as before. Which layout shows
  depends on the window's width and height only, never on the device. Every
  tab and every row of a sheet is at least 44 px tall to tap.

[![The menu on a wide window: Dashboards with the template Overview, Discover with Wealth, Securities, News and All widgets, Maintenance at the foot, beside the Overview dashboard](screenshots/dashboard.png)](screenshots/dashboard.png)

[![All widgets: the widgets by topic with their size chips and add, the later ones dashed](screenshots/widgets.png)](screenshots/widgets.png)

[![New dashboard: the name, Start empty or From a template, and Create](screenshots/new-dashboard.png)](screenshots/new-dashboard.png)

| A phone upright: the tab bar | More opened | A phone sideways: the rail |
|---|---|---|
| [![The Overview at 393 px with the tab bar Dashboards, Securities, News, More at the foot](screenshots/phone-tabbar.png)](screenshots/phone-tabbar.png) | [![The More sheet above the tab bar: Wealth and All widgets under Discover, the five Maintenance pages](screenshots/phone-more.png)](screenshots/phone-more.png) | [![The Overview at 844 × 390 with the four entries as a rail at the side](screenshots/phone-rail.png)](screenshots/phone-rail.png) |

*The screens on the synthetic demo dataset (`priv/demo`), in the German
interface.*

- On a phone, a section's tab row (Wealth, Transactions) scrolls sideways
  instead of wrapping: the tab you are on is in view when a page opens, a fade
  marks each side beyond which more tabs lie, and the row always comes to rest
  with a whole tab at its left edge — also at its end, where a little empty
  space follows the last tab.
- **On an iPhone's home screen** ("Add to Home Screen" in Safari's share
  menu) the shortcut shows the Portfolixir logo on its light background,
  labelled with the page title. iOS stores the icon when the shortcut is
  made and never fetches it again, so after an upgrade that changes the
  icon — and once after the upgrade that brought it, if the shortcut still
  shows a letter "P" — remove the shortcut from the home screen and add it
  again.
- Theme: system, light, and dark modes are supported (the menu is
  *Erscheinungsbild* in German).
- Accent: violet, teal, and coral logo accent choices are supported. The
  accent marks controls — links, tabs, buttons, the selection and the focus
  ring — never a figure: a gain is always teal and a loss always coral,
  whichever accent is set.
- Language: first load follows the browser language when it is English or
  German. Explicit EN/DE links override the browser language and persist that
  choice.
- Theme, accent, and language are user preferences and do not affect stored
  financial values.
- Date fields accept and display ISO dates (`YYYY-MM-DD`); the browser's
  locale date picker is not used. Every date the page only shows follows the
  page's language: `DD.MM.YYYY` on a German page, ISO on an English one; a
  month alone reads `10.2026` / `2026-10`. The API, MCP and every file the
  app reads or writes keep ISO.
- Chart axes follow it too: the first and last date, the values with the
  page's separators (`12.500` / `12,500`) and a percentage as `+10,4%` /
  `+10.4%`. The axis labels keep one size, 9 px, at every chart width; on a
  narrow chart (up to about 760 px, as on a phone), or where a value is
  wider than the space beside the plot, the values sit inside the plot on
  their grid lines. The chart's hover readout and its trade markers read the
  page's language too: the date, the price with its currency, and a trade
  as "Kauf 12 zu 41,12 USD" / "Buy 12 at 41.12 USD" (#1163).
- Number fields (quantity, price, fees and taxes, the settlement amount and
  rate, a rule's line, the Tax figures, a cash balance) show and accept figures
  in the page's language: a decimal comma on a German page (`1664,40`), a
  point on an English one. They never show a thousands separator, and they
  stand right-aligned in tabular digits. The other language's separator is
  accepted too (`45.60` on a German page, `45,60` on an English one) — except
  when the figure could be a thousands group (`1.664` on a German page,
  `1,664` on an English one): such a figure reads two ways and is refused on
  its field with the request to enter it without a thousands separator, as is
  a figure with two separators (`1.664,40`) or one grouped with a space or an
  apostrophe (`1 664,40`, `1'664.40`, as bank pages and PDFs print figures). A
  refused figure saves nothing, and what you typed stays as you typed it.
- While values compute, the affected slot shows a placeholder plus a
  "computing" cue instead of a loading message. A computed headline value
  appears at once as the figure it is; it counts briefly only from one
  figure to the next, when a value already shown is re-valued in place (on
  Wealth after "Sync exchange rates"). Under a reduced-motion system
  preference all decorative motion is off and final values render
  immediately.
- Expensive figures are recomputed by the write that invalidated them, not by
  the next page you open: after a booking, an import or a quote update they
  are refreshed in the background, so the cue above is normally something you
  see once rather than after every change. A burst of writes — an import of a
  whole export — costs one refresh, not one per row. Until the refresh lands,
  the previous value is shown, labelled with the time it was computed.
- Signed key figures (TTWROR, IRR/MWR, net flows, the Overview change
  signal) carry an explicit sign and gain/loss colour at every level — teal
  for a gain, coral for a loss, whatever the accent; unsigned magnitudes are
  in the text colour.
- **Explanations stay out of the way** (#1351; on Wealth's Holdings tab,
  the Overview and Cash flow, the other pages follow). Under a figure the
  page keeps its **basis**: the view, the period, the currency, the as-of
  date, gross or net, the set of rows and a threshold. How a figure is
  computed sits behind the **ⓘ beside the section's heading** (on Cash
  flow, the facet's ⓘ): the contribution's formula, the p. a. rule of the
  closed trades, the rule that makes a dated range due. Every ⓘ opens where
  it can be read — below its mark when there is no room above, and never
  past the screen's edge, also on a phone — and **Escape** closes it and
  returns to it (#1336, #1342). The view switcher's ⓘ is such a panel too
  (#1350). **Only one ⓘ is open at a time:** opening another closes it,
  and a click or a tap anywhere but inside its panel closes it too, while
  the click still does what it was aimed at (Sprint 23).
- **Data notes are cut to two lines** (three on a phone), with **more**
  where the text is cut and **less** to cut it again. A note's remedy — a
  sync or backfill button, a link, a list of rows — stays in view under the
  cut. A **problem** always leads its block. A note that says what a total
  **leaves out** keeps every count in its first line — with two or more
  groups, a lead names all their counts first — and never folds. Two
  or more of the other notes in one block fold into one line with their
  counts, for example "1 Attention · 1 Note — Show details"; opened, the
  line reads "Hide details".
- The import's security picker announces how many securities a search
  found, or that none did, to a screen reader (#1342).

### Privacy mode

The eye in the top bar, beside the appearance menu, hides every amount
("Hide amounts"). While it is pressed, every figure in a currency and every
quantity — values, cash, cost, gains in a currency, net flows, prices and
buy-in prices, quantities — shows as one soft bar of a fixed width, in the
figure's own colour. What stays: percentages (returns, shares, allocation,
drift), dates, day counts, counts of positions and ratios such as the wealth
multiplier.

- **The figure never reaches the page.** The server replaces it before the
  page is sent, so it is not in the page source, a copied selection or a
  screen reader's output (which reads "hidden"), and every bar has the same
  width, whatever the figure's length.
- **Charts:** an axis in a currency switches to percent of the window's
  start; where the window opens at zero or below (a buy booked before its
  money), of the first day it is above zero, and where no day is, the axis
  has no labels, as the line under Wealth's value series then says.
  Wealth's value series reads "Value (%)", and a line under it says
  that deposits and withdrawals count in it, so it is no return (the return
  is TTWROR). Its stacked chart keeps its shape, its axis in percent of the
  bands' total on the window's first day. A security's chart is held in its
  "Percent" view, pressed and locked; a trade's tooltip keeps its kind and
  hides its quantity and price. Cash flow's bars keep their heights and lose
  their amounts; their tooltips keep the year and the series.
- **Per browser.** The choice is kept in a cookie of this browser and
  survives a reload; another browser or device has its own. Nothing about it
  is stored on the server, and a link from another site can hide figures on
  the page it opens but never show them.
- **The Audit journal** hides the stored figures too: in a change line and
  under "Stored values" a price, a quantity, fees, taxes, an amount and a
  stored tax figure are bars, inside a stored list as well (a quote write's
  closes). The entry's ids, dates, kinds and texts stay, and so do its
  stored ratios (a probability, a target weight, an exchange rate, a tax
  rate), as stored. The page offers no download; the journal over the API
  is not affected.
- **The import preview** hides the file's figures in its parser warnings
  ("Row 5: Gesamtpreis [bar] does not match Betrag [bar] …") and in an
  "already booked" line. The copy button copies the warnings with each
  hidden figure as "••••": the clipboard holds text only, and the pasted
  warning still names the row and the column to fix.
- **Risk's Crashes section** stays as it is: it holds percentages, dates
  and day counts only.
- **The halving cycles** on a security's chart keep their shape: a top's
  or a low's label names its month and no close, a band's label its kind,
  dates, agreement and state, and the band prices in **Bands and their
  parts** and on the Overview's cycle card are bars; days, changes, factors
  and n stay, and **Aligned** keeps its index axis.
- **Forms keep their values.** A form that edits a stored figure (the
  booking drawer, a statement, a manual quote) opens with the real value,
  because a correction typed blind could book a wrong amount.
- **Not a lock.** Anyone at the keyboard can switch it off; it keeps figures
  off a screen others can see. The JSON API and the MCP companion are not
  affected: a presentation mode is no capability of the data.

## Audit Journal

Every change to financial data is recorded in an append-only audit journal in the
same database transaction as the change itself, so any create, edit, or deletion
stays attributable (who and when) and reversible by inspection (before/after
values) — the safety net for letting an agent write data through the API/MCP.
Market-data sync (quotes and exchange rates) is operational and is not journaled.
The journal is queryable through `GET /api/v1/journal` and the matching
`portfolixir.journal.list` MCP tool (see
[API and MCP](integration/api-and-mcp.html)). It covers every area that writes
financial data: securities and the quotes someone enters, portfolios, cash
accounts and depots, bookings (an import's included), classifications and SOLL
plans, tax records, research notes and events, policy rules, merges, and
buckets and views, and the default view the pages open on. A logo someone
sets, removes or searches again names who did; only the background logo
discovery is journaled as a system job.

**The Audit journal page** (`/journal`, the last entry of the menu's
Maintenance group) shows the same journal on screen. It lists every
entry newest first: the time in UTC to the second, who made the change
(Operator, Agent with the token's name beneath, Import or System), the
operation (Created, Changed, Deleted, Created or replaced) and the entry —
its kind, its id and its name — as a link to the page it is read on where
it has one (a booking, which has no page of its own, links the history).
The Change column says each changed field in one line, "name: ~~Festgeld~~ →
Festgeld Plus", with the stored before and after values folded beneath
under "Stored values", reduced to the fields that changed; a created entry
folds every stored value, and a deletion reads "deleted, with every value"
and folds every value the record held. Chips filter by actor and by
operation, a select by kind, a date field "Since" beside it keeps the
entries written after that day began (UTC), and a checkbox includes
persisted what-if writes; "Only this entry" beside a row lists that one
entry's history.
These are exactly the API's filters, and each is written into the address
(`/journal?actor_type=api_token_rw&operation=delete`), so a link an agent
hands over opens the rows it read, and the page and the API list the same
entries. A cut the agent hands over opens as itself, a date
(`/journal?since=2026-10-28`) or an instant, its cursor included; the page
lists that slice newest first, where the API answers it oldest first. The
basis line restates the order, the cut ("since 2026-10-28 (UTC)"), the
count, the filters and that times are UTC. The page shows the newest 100;
"Show older entries" adds a page at a time, within the cut, up to the API's
maximum of 1000, beyond which a filter or a later "Since" reaches older
entries. On a phone each entry is a two-line row. The page
only reads; nothing on it changes the journal.

Deleting a cash account, a depot or a security never takes anything with it
silently (ADR-0050 §11). A row that bookings still reference — or, for a
security, quotes, research notes or events — is not deleted at all: merge it
into the one you keep instead. An unreferenced row's bucket links, position
overrides and category assignments are removed first, each through its own
journaled writer, so the journal shows every membership the deletion ended.
A delete that meets a change another write is making at the same moment
keeps the row and says so on the page — "\<name> changed while it was being
deleted; nothing was deleted. Try again." — and trying again decides; over
the API it is a `409` with nothing deleted.

## Non-goals today

- No automatic trading or order execution.
- No bank, broker, or wallet integrations.
- No payment scheduling or settlement workflows.
- No broker PDFs, binary Portfolio Performance workspaces, bank sync, broker
  sync, or document intake beyond the Portfolio Performance CSV/JSON v1
  transaction export workflow.

Savings plans are deliberately not supported. A savings plan only describes an
*intended* recurring contribution, and its target values inevitably diverge from
the real executions a broker performs — typically by cent-level differences in
price, fee, and quantity. Portfolixir treats the imported, real transactions as
the single source of truth for holdings and performance, so modelling separate
savings-plan targets would add a parallel set of numbers that never quite
matches reality. Recurring contributions are therefore captured simply as the
transactions they actually produced.
