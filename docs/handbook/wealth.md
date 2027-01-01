---
layout: docs
title: Wealth
description: "Look-up page of the Portfolixir handbook: Wealth."
lang: en
lang_en: /handbook/wealth.html
lang_de: /de/handbook/wealth.html
kind: lookup
order: 11
---

## What you see here

Wealth, under Discover in the menu, is the full view of what you own. Its
tabs are Holdings, Allocation & targets, Cash flow, Snapshots, Tax, Risk
and Predictions. Holdings opens with the key figures — the total value
including cash, the time-weighted return (TTWROR) with the period's result,
and the money-weighted IRR — over the performance chart, the table
Contribution by position, the Positions table and the cash accounts. A
data-quality panel appears above the chart when something would
skew the figures, such as a position with no price.

Every figure follows the view in the view switcher at the top
(Everything by default) and the period: YTD, 1Y, 3Y, 5Y, Max, or a year or
a range under Custom range…. Allocation & targets compares the actual
weights with your target plan in a sunburst and a drift table; Cash flow
shows the dividends, interest and closed trades.

{% include screenshot.html name="lookup-wealth" alt="The Holdings tab of Wealth: the key figures over the performance chart, with the view switcher and the period control above them" caption="The three large figures at the top are the total, the TTWROR and the IRR for the chosen period." %}

## What you can do

- [Read the figures at the top for a period: the total, the return, the IRR, the cash quote, the invested capital and the wealth multiple](#wealth-page)
- [Narrow every figure to a view](/guides/buckets-and-views.html)
- [Compare the performance with a benchmark](#performance-ttwror)
- [See which position made how much of the result](#contribution-by-position)
- [Read the allocation and its drift against your targets](/guides/targets.html)
- [Read the dividends, the interest and the closed trades](#cash-flow)
- [Freeze a snapshot and compare against it later](#snapshots-what-if-i-had-kept-it)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Wealth Page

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
value), never one merged figure, and a third, "without an exchange rate",
where money came in with a currency's first rate — and the **wealth multiple**:
end value ÷
invested capital, the honest "what the money put in has become". When net
invested capital is zero or negative the multiple reads `n/a` — never a
negative multiple. For windows shorter than a year the money-weighted KPI
is labeled **MWR** and shows the period figure instead of an annualized
one, which would explode a short window (ADR-0034). Where the period had
days without money it shows `—` and says so; the summary below names the
rule.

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
as arcs of their category's colour (the Portfolio Performance style) —
with a grey slice for unassigned holdings. Each piece is a light wash of its
colour with its outer edge in the full colour, and a narrow gap parts two
neighbours; the legend's swatches carry the full colour. Categories without a chosen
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
the base currency. A category that holds nothing and has no target is left
out. One whose positions with a negative quantity take its value to zero or
below stays, with all its positions; it is no slice of the sunburst and no
entry of the legend. The tree starts collapsed at the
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
dashboard's attention list, which under ADR-0040 is measured against the
allocated portion — each category and position target scaled first, not the
raw Target column. So with a plan summing to 83 % and no cash target, a
category at 21.2 % actual against a stored 55 %
target is 45 pp off, not 34, and the chips, the Drift column, the dashboard
and `min_drift=` all agree on that number. Where the plan carries a cash
target, the targeted categories fill what it leaves: a target is compared as
target × (1 − cash target) / (sum − cash target), and the cash row is
compared with its target as entered, never scaled (the rule, its two
exceptions and worked examples are under
[What a plan sums to](/handbook/classifications-and-targets.html#what-a-plan-sums-to)).
The basis line says so where the
figure is read: behind the plan's top-level Σ it adds **"— drift against the
allocated portion"** whenever a category or position target was scaled — a
plan that allocates less than 100 % and gives a category a target; a view
that steers by a cash target alone scales nothing — and it shows
that Σ in the warning colour only when the plan allocates **more** than 100 %
— a plan with a deliberate remainder is not a mistake (issue #875). The Drift
column's ⓘ says it too and works one figure through: in a plan allocating
80 %, a 40 % target counts as 50 % (issue #911); beside a cash target the
sentence adds that the categories fill what the cash target leaves and that
the cash target is compared as entered.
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
(negative) at the valuation's price to close the gap (ADR-0023). A category
the plan gives no target has no drift — its Target and Drift cells show a
dash, as the cash row's do without a cash target — and so no drift to share:
its securities carry no hint, unless one has a position target of its own.
A target stored as 0 % is a target, and its row drifts by its whole weight.
A hint that
rounds to zero units at two decimals is not shown; the drift stays. The hint
models no fees or taxes, and there is deliberately no order button behind it —
acting on it stays entirely manual. On a dashboard the widget **Allocation
and drift** [opens the same categories in
place](/handbook/overview-and-dashboards.html#a-category-opened-in-place)
and names, under each security's units, the price and its date they rest on.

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
on its row in the *Unassigned* bucket too. A parent category without a
weight of its own counts with the sum of its sub-categories' targets, at
every level: its Target column shows that sum, the line under its name reads
*subcategories Σ 40% (no own weight)*, and the Σ header counts it, so no
plan reads 0% at the top while it steers below. The cash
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
**Set as default** (*Als Standard festlegen*) in a view's row menu there
remembers the choice server-side, so the Wealth page and the Overview page open on that view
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
to. **A view deleted elsewhere** (since Sprint 40, issue #1530): when the
active view is deleted while the page is open — in another tab, or by your
agent — the next time the page reads its figures (a period switch, for
one) every figure falls back to Everything at once: the header's total,
securities and cash, the allocation, the performance with its comparisons,
the contribution, the value chart and the positions, on both tabs. One
notice says so: "The selected view no longer exists — showing Everything."
A dashboard does the same, see [Overview and dashboards](/handbook/overview-and-dashboards.html).
When the active view's buckets share an account, a
badge next to the total — *Overlapping buckets — accounts counted once* —
states that per-bucket figures overlap and must not be summed; the total
itself is already deduplicated. View-scoped performance series carry the label
*Composition as of today* (*Zusammensetzung per heute*): the view's current
bucket membership applies retroactively to the whole history, and bucket
changes are recorded in the audit journal. After the one-time ADR-0024
migration that turned each portfolio into a bucket and a view of the same
name, the Views page shows a **dismissible notice** listing the seeded views; the
dismissal is remembered. (Migrated an empty database and restored data
afterwards? Run `mix portfolixir.seed_scope_buckets` once to seed the
missing bucket/view pairs — it is idempotent.) The default view is also readable and settable over
the API (`GET`/`PUT /api/v1/settings/default_view`) and the MCP tools
`portfolixir.settings.get_default_view` / `set_default_view`. Worked
click-by-click setups (household split, strategy views, PP-migration habits)
are in the [Buckets & Views Guide](/guides/buckets-and-views.html).

**The target side follows the active view (ADR-0020).** The drift table's
Target, Drift and *Σ target top level* columns reflect the **active view's plan**
for the selected classification — actual and target always move together. Switch the
**view switcher** at the top of the page and both sides swap to that view's plan
at once, so two plans are never mixed into a >100% Σ or a ghost row. The
built-in **Everything** view (formerly labelled *Total*) reads the
portfolio-wide plan, the one with no view. A subtle dot on
a view-switcher chip marks the views that already carry a plan for the current
classification or a cash target, so steered views and actual-only ones are
distinguishable at a glance.

**No plan for the active view?** When the active view has neither a plan for
the selected classification nor a cash target, the allocation stays
**actual-only**: the sunburst and the
Value/Actual columns still show the actual allocation, but there are no Target,
Drift or Σ columns. In their place a hint — *No target plan for this view*
(German *Kein Soll-Plan für diese Ansicht*) — explains the empty target side.
On a tree of your own it
**deep-links into the Classifications plan editor with that view and
classification already selected** (`/classifications/<id>?view=<view>`, the
view switcher's own parameter), so the plan can be created without re-picking
either. On a built-in tree (Asset class, Currency), whose page has no plan
editor, the hint carries no link and says where such a plan is written
instead: "A target plan on a built-in tree is written over the API or by the
agent (portfolixir.targets.set)."

**A view with a cash target is never actual-only.** The cash target belongs
to the view and applies to every tree, so without a plan for the selected
tree the Target and Drift columns and the Σ stay: the cash row shows the
view's cash target and its drift against it, and every category shows a dash
for both, because a row without a target has no drift. The cash row's target
is always the active view's cash target, or a dash when none is set.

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
well. With a benchmark chosen, the table has a column per benchmark, here
and in a dashboard's performance section (since Sprint 40, issue #1527):
each row shows the benchmark's return over that row's slice, bought once and
chained by the same rule as the row's own TTWROR, so the two columns
compare the same month or year. A row that ends before the benchmark's
first close shows "—". When the benchmark's quotes begin inside the period,
the first row it reaches counts from its first close and names it under
the figure ("from 2026-11-28"). Money and percentages follow the chosen language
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

### Performance (TTWROR)

Portfolixir reports the **true time-weighted rate of return** the way Portfolio
Performance does: the portfolio is valued every day from the first transaction
onward, money put in or taken out (deposits, removals, deliveries, and
balance-snapshot jumps) is neutralised, and the daily returns are chained. The
result measures how well the **investments** performed, regardless of when cash
moved — dividends, interest, fees and taxes count as part of the return.

**Money that comes in counts at the start of the day, money that goes out at
its end** (issue #1706). What leaves was there while the prices moved. In a view
of a depot without its cash account a sale is money that goes out, a purchase
money that comes in. Ten shares held at 100.00 and all sold at 90.00 read
-10 % there, as in a portfolio that holds nothing else. The flows of one day are
netted first: if the view buys other shares with those proceeds on the same day,
no money came in and none went out. Shares bought and sold again on the same day
cannot have paid for a purchase of that day. They count as money that came in and
went out, so shares bought for 1,000.00 and sold for 900.00 read -10 % in a view
that holds nothing else, also when they were moved to another depot of the view
in between. If the depot held some before, those count as sold first.

**A day that opens below zero has no return** (issue #1710): an overdraft, or
shares sold short in a view of the depot alone. What comes in on it pays the debt
first, and what is left says nothing about what was at work. An overdraft of
900.00 repaid with 905.00, 5.00 of it a fee, therefore adds nothing to the
return. The return goes on with the next day that does not open below zero.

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

**What has no exchange rate stands outside the return** (issue #1690). While
no rate to the base currency is stored for a currency, what is held in it
counts zero in the total. When the first rate comes, the shares and the cash in
that currency come in at that day's price and rate, and their return starts
there. What a purchase or a transfer moves into such a currency goes out at the
amount booked. Neither is a gain or a loss. 1,000.00 USD paid in and spent on
ten shares, with the first dollar rate nine days later, read a TTWROR of 0 % on
the day of that rate, whatever the shares are worth. The money result still
contains what came in, since the total rose by it. The page names that amount
beside the net flows, "without an exchange rate", and the IRR, the wealth
multiple and the savings plan read it as money put in. What the shares made
between the purchase and the first rate is in no return. A gap after the first
rate is different: the last rate is carried over it.

Next to it Portfolixir shows the **money-weighted return (IRR)** — the single
annualised rate that discounts the period's dated deposits, withdrawals and the
terminal value back to zero, the figure Portfolio Performance shows beside
TTWROR. Where TTWROR ignores the timing of cash flows, the IRR reflects it, so
the two read differently when money moved at good or bad moments. The IRR shows
`—` when there is no rate to compute (no flows of both signs, or the solver
settles on none) and when it lies above 100,000 % a year.

Because a max-period TTWROR in the thousands is *not* a wealth multiple (it
says what one unit from day one would have become, not what the actual money
did), the same summary also carries the money-weighted companions
([ADR-0034](/decisions/0034-money-weighted-metrics.html)): **invested
capital** (period opening value plus net external flows, plus what came in
less what went out without an exchange rate), the **wealth
multiple** (end value ÷ invested capital; `n/a` at zero or negative net
invested — never a negative multiple) and the **period MWR**, the
non-annualized form of the IRR that short windows display. A window of a few
days has it too, however large the year's rate would be, as long as money was
in it: a portfolio without flows that gains 2.5 % by 2 January
reads an MWR of 2.5 % for the year to date. In a window under a year the MWR
shows `—` with the words "no figure, days without money" where more than one
in twenty of its days, the last left out, ended without money: before the
first deposit, or between a sale and the next purchase. The MWR is the yearly
rate over the whole window, so the rate of the days with money would be
stretched over the days without. A view whose 1,000.00 came in on
19 December and stand at 1,010.00 on the 22nd reads a result of 10.00 and a
TTWROR of 1 % for the year to date, and no MWR: it would read +224.6 %.
A single day, such as the year to date on 1 January, has no yearly rate: the
MWR shows `—` with "no figure, one day only". Every dashboard tile that shows
the MWR says the same words beside its dash.
A period that opens below zero, with an overdraft, counts that debt as money
received on its first day (issue #1710). It has neither IRR nor MWR where more
than one in twenty of those days ended without money, however long it is, because
the rate of those days is the rate of the debt. Exactly four
transaction kinds count as external flows — deposit, removal, inbound and
outbound delivery (at full transaction value) — plus the balance
adjustment's jump; everything else (dividends, interest, fees, taxes,
buys/sells, internal transfers) is performance, not flow. Multi-currency
flows convert at the flow date's stored rate through the EUR hub, so the
result is the EUR-investor's return including currency effects. The API
response and both performance MCP tools expose `invested_capital`,
`unrated_value`, `wealth_multiple` and `mwr` as Decimal strings alongside
`ttwror` and `irr`.

Performance is shown on the Wealth page and available per period —
year-to-date, one, three, or five years, since the first transaction, a
single calendar year (`year=YYYY`), or a custom `from`/`to` date range —
over the API
(`GET /api/v1/portfolios/:id/performance`) and the
`portfolixir.portfolios.performance` MCP tool, optionally with the full daily
valuation series for charting. The method and its trade-offs are recorded in
[ADR-0010](/decisions/0010-ttwror-performance-series.html).

#### While a series recomputes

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
([ADR-0046](/decisions/0046-benchmark-comparison.html), FR-9) — *was the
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
the selection beat the index. The tooltip names the benchmark's own return
on the hovered day, the figure the comparison block and your agent's read
end on (since Sprint 40, issue #1526). A benchmark whose quotes begin
inside the period is bought once on its first close: its line starts there
at the portfolio's level, so both can be compared from that day, the
tooltip adds the day after the figure, "since 2026-11-28", and the
section's ⓘ says that the benchmark is bought on its first close, later
than the period's start. A benchmark that covers the period names no
date. **Savings plan** — the period's opening value
and every deposit or withdrawal invested into the benchmark on the same day
at that day's price, without fees or taxes, and what came in or went out
without an exchange rate like them — gives an end value; the
comparison block next to TTWROR/IRR shows the real end value minus it as the
figure, beside the bought-once pair and the two IRRs on identical flows,
under a year the two MWRs. Each side is asked about its own days without
money: a portfolio that lost all its money on the tenth day shows `—` beside
the benchmark's own MWR. Where the portfolio's money was paid out, the row
says "no figure, days without money" for both. Where the benchmark's quotes
begin later than the period, the block names its first close, "from its first
close on 2026-11-28: 2 flows until then enter through the opening value": a
flow dated before it is not invested on its own day but is part of the value
the comparison starts with.
The synthetic portfolio is frictionless, which biases the comparison against
the real portfolio — the conservative direction. One line under the rows says
how large that bias was: "Paid in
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

#### The value chart by category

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
its own blue, the unassigned rest grey, "Other" a neutral grey. Each band
is a light wash of its colour with its upper edge drawn in the full colour,
and the legend's swatch is the full colour; the axis values stand in a
column left of the chart at every width, never on a band. A band that
is negative on some days, such as a cash account overdrawn for a day or
two, is drawn as two areas, above and below the zero line, the lower one
with its edge at its foot; a band that changes sign sits next to the zero
line, so it never crosses the other bands. The axis then reaches one round step below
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
`portfolixir.views.bands` ([API and MCP](/integration/api-and-mcp.html)).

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
The view's line counts its flows the same way. A band that holds the whole view
can still differ from the bold line, by two things: the bold line also contains
the fees and taxes of trades, which no band's line does, and it has a return on a
day that opens at zero, when shares are bought again after all were sold. A
band that gains its first value inside the period, a first buy into a new
category, starts at 0 % on that day, marked by a dot, and its legend row
says from when. A day on which a band opens at or below zero, all sold or a short
sold inside the period, adds no return: its line waits until the band is above
zero again, so covering the short never wipes out what the band earned
before. At most eight lines are drawn, the largest by value at the
period's end; cash and the unassigned rest have none. The legend lists the
bold line first, then each line's TTWROR, and no amount, so the privacy
mode leaves it as it is. A click on a line or a legend row filters as in
the Value series. The series is on the address too (`scale=ttwror`), and
your agent reads the same lines with `scale=ttwror` on the bands read and
tools.

#### Contribution by position

Directly under the performance chart on **Wealth → Holdings**, a table
answers which position made how much of the period's result
([ADR-0051](/decisions/0051-contribution-analysis.html), FR-41). It follows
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
buys and sells). Where money came into the total with a currency's first
exchange rate, or left it for a currency without one, a fourth line, "Value
without an exchange rate", holds it: no position earned it, and it is in no
return. Each line is summed from its own bookings, and none is a
balancing figure. The positions and those lines add up exactly to the
period's money result, so the sum row equals the money figure in the badge
("+x EUR in the period") beside the TTWROR. Deposits and removals are no
result and appear nowhere.

With more than ten positions, the table shows the ten largest by absolute
amount and a **Show all N** control; the sum row always covers every
position. A position that counted zero on some days of the period, because
no price or no exchange rate was stored, keeps its place in the table and in
the sum, carries the number of those days on its row, and is named in a note
under the table. The day before the period counts among those days, since
its close is the start value: a position whose first price
came on the period's first day starts at zero, and its whole value is its
contribution, so its row says so. A position whose currency had no exchange
rate starts with the first one: its value of that day is a flow into it, and
its contribution is what it made from then on, less the fees of its
purchase. A period with nothing in it shows a sentence instead of a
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
and the line "Value without an exchange rate" at once: money that became
visible, not a currency gain (for an overdraft, not a currency loss). The
currency effect on cash starts the day after. The note under the
table names such an account the way it names a position — its balance in its
own currency, the days it counted zero (the day before the period, whose
close is the start value, included) and the reason — and, when the first
rate arrived inside the period while the account still held money, says on
which day the balance entered that line, which carries the
account's marker ("Tagesgeld CHF: 18 days at zero"). An account still
without a rate on the period's last day is said to count zero until the end
of the period. Pick a period that starts after the first rate's day and the
account and its line are gone from the table and the note. Since the
historical rates arrive by themselves (see *Exchange Rates and Valuation*),
such an account is left only where they could not: a currency the ECB does
not publish, money held before 1999, or an instance that has not fetched
them yet (no network, background fetches off).

{% include screenshot.html name="contribution" alt="Contribution by position over one year: start value, flows, income, costs, end value and contribution for the ten largest positions with their bars, Show all 34, the three lines not attributed to a position, the sum row, and a note naming the positions that counted zero on some days" width="1220" height="917" %}

*Contribution by position on the synthetic demo dataset.*

### Cash flow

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
same sell is a trade like any other, and it carries the sell's fees and
taxes for its own shares only: of 20 sold with 40.00 EUR in fees and taxes,
5 of them bought, the trade of the 5 bears 10.00 EUR. An attention note
after the currency note says how many sells have such a quantity, and its
disclosure lists each as security · date · unmatched quantity ("1.0000
unit", "15.0000 units"). It carries no control, because nothing on the page
can supply the missing buy.

{% include screenshot.html name="income" alt="The Trades facet of Cash flow: the note on a sale with no rate on its close date and its backfill control, the note on sells with no matched buy, the realised total, hit rate and average holding period, and four closed round-trips with their p. a. column" width="1440" height="1844" %}

*Cash flow → Trades on the synthetic demo dataset.*

**After the sale** (Sprint 26, FR-50) follows the trades list: how each
sold security moved afterwards, one row per **sale booking** — not per FIFO round trip, so a
sale of delivered-in shares or one that closed two lots is one row. A sale
dated after today is listed from its day on
([a booking counts from its date](/handbook/transactions.html)). Each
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
take the proceeds in date order, the last one pro rata. A buy dated after
today takes them only from its day on; until then its money has not
switched. The third column then reads **Invested** — what those buys took,
and its share of the proceeds — and each span reads the difference
**switched − kept** in EUR, with **kept** (the sold position scaled to the
part invested) and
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
the table names the rows the total leaves out. The tab's **Total** row is the
total the security's **Overview** shows, and a depot with no cost in the
security's currency is left out of the unrealised result and named
(see [Securities](/handbook/securities.html#security-detail-chart)). The Trades tab's **Open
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

{% include screenshot.html name="trades-tab" alt="A security's Trades tab under the securities list: one closed trade held 780 days, with its average buy and sell prices, its p. a. return and its realised P&L, and the rules line under it" %}

*A security's Trades tab on the synthetic demo dataset.*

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

All four count a booking from its date (issue #1689), as the balances and the
Wealth total do: a deposit, a payment or a fee dated after today is in no
year, month, row or total here until its day
([a booking counts from its date](/handbook/transactions.html)).

Every figure on the area says what it contains: the Income facet states that it
covers *dividends and interest* and that it **excludes** realized gains,
deposits and withdrawals, and costs. That is not decoration — those omissions
are the reason the other facets exist, and a reader who does not know them
reads the page as "all the money that came in".

#### Income (dividends and interest)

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
available over the API (`GET /api/v1/portfolios/:id/income`, across all
portfolios `GET /api/v1/income`) and the `portfolixir.portfolios.income` MCP
tool.

### Snapshots (what if I had kept it?)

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
  window's trade fees and taxes reclassified as money leaving at the end of the
  day rather than as a loss;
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
available over the [API and MCP](/integration/api-and-mcp.html).

**The form has an address** (Sprint 42): `/snapshots?form=new` opens the
page with the **New snapshot** disclosure open and its name field
brought into view and focused, the comparison still on the newest
snapshot. Opening writes nothing; any other value of `form` opens the
page as it is. A save leaves that address for the new snapshot's,
replacing it in the browser's history, so back leads where the link was
followed from, not to the empty form again. **New snapshot →** on the widgets **Snapshot list** and,
while no snapshot exists, **Snapshots** leads there. Wealth's tab bar
opens the dashboard **Snapshots**, which holds the comparison and the
list as widgets; this page stays, as the form's page (see
[Overview and dashboards](/handbook/overview-and-dashboards.html#the-dashboards-taxes-and-predictions-and-a-link-to-a-form)).
