---
layout: docs
title: Overview and dashboards
description: "Look-up page of the Portfolixir handbook: Overview and dashboards."
lang: en
lang_en: /handbook/overview-and-dashboards.html
lang_de: /de/handbook/overview-and-dashboards.html
kind: lookup
order: 10
---

## What you see here

The start page is a dashboard: one surface of widgets, each a small card
with one reading of your data — its title, an ⓘ that says how its figures
are computed, a mark for the period it shows, the figures, and a footer
that names the view it reads. The enlarge button in its head shows a
widget alone at its full size, and the button in its place leads back.
The shipped
template Overview holds Total value, Data quality, Off target, Performance,
Allocation and drift, Tops and flops, Dips compared, Bitcoin cycle, Sale
review, Due and Snapshots. Above the widgets, the scope menu (Everything ▾)
names the view the dashboard reads, and the period bar, your quick choice
beside Period ▾, sets the period every widget follows.

The menu's Dashboards group lists Overview and the starters Holdings,
Allocation & targets, Snapshots, Risk, Taxes, Predictions and Cash flow,
then the dashboards you made. A
widget with nothing to report keeps its place with one quiet line.

{% include screenshot.html name="lookup-overview-and-dashboards" alt="The Overview dashboard: the scope and period bar above a grid of widgets, Total value, Data quality and Off target at the top, the performance by category under them, then Allocation and drift and Tops and flops" caption="The bar at the top sets the view and the period that every widget reads." %}

## What you can do

- [Choose the view and the period a dashboard reads](#overview-page)
- [Copy the shipped template into a dashboard of your own, rename, reorder or delete one](#overview-page)
- [Add, move, resize and remove widgets](/guides/widgets.html)
- [Pin a period on a single widget, keep a performance section's view, or create an own period](#overview-page)
- [Show a widget at its full size, or open the form it links to, and back](#the-full-size)
- [Follow a data-quality count to the securities or bookings it names](#overview-page)
- [Ask your agent for the same figures](/guides/connect-agent.html)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Overview Page

The first entry of the menu's **Dashboards** group (the start page, `/`) is
a **dashboard** (ADR-0062, Sprint 31): its cards are **widgets**, each one
existing read drawn in a frame — its title, an ⓘ with the read's
computation basis, its period mark, **Enlarge** (its [full
size](#the-full-size)), a ⋯ menu (the widget's own period), the figures,
and a footer naming the view it reads, with a link only where the widget
leads to a form (Sprint 41). The [Widget Catalogue](/guides/widgets.html) shows every widget in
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
  **Allocation & targets**, **Snapshots** and **Risk** (each stored under
  its English name, which you can rename). From then on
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
  (`/?scope=<view id>`, `/?scope=total`); your default stays as it is. Where
  the view the address names has since
  been deleted (in another tab, or before a link to it was followed), every
  widget reads your default view instead, and the bar says "The selected
  view no longer exists · reads …". Where the view matches no account,
  because its buckets were deleted or sit on none any more, every figure is
  0 and the bar says why, with a link to the views. A widget of a stored dashboard may read a view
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
  pick is the one every widget that takes one reads; **1Y** is the default.
  The button names the active period where no chip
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
  begun, opens 1Y. Your pick is remembered in this browser (as the theme is;
  the active period is not stored on the
  server, so a phone and a desk can show different ones) and stays when
  you open another dashboard. Under 600 px the quick choice is a strip of
  its own that you swipe sideways.
- **Each widget says which period it shows**, as a small mark on its
  title's line: **3M** while it follows the bar (a screen reader and the
  mark's tooltip say **follows · 3M**); no mark for a widget whose read has
  none (Data quality, Due, Off target, Dips compared, Bitcoin cycle,
  Sale review, Snapshots), whose ⋯ menu says so; **Total value** follows it too,
  its small size's change line being the period's; and where the widget
  reads its nearest own window instead, both: **Tops and flops** reads
  1D as Day, 1W as Week, 1M as Month, 3M and 6M as Quarter, YTD as YTD,
  and 1Y, 3Y, 5Y and Max as 1Y; this month and last month as Month, this
  quarter, last quarter and Q1 to Q4 as Quarter, last year and a year as
  1Y — so at 3M its mark says **Quarter**, and its tooltip **3M, read as
  Quarter**.
- **A widget may pin its own period.** Its ⋯ menu offers **Pin a period
  …**, which opens the same period menu as the bar, for that widget; the
  period you pick there is the pin. An own period is pinned by reference,
  so a change to it reaches every widget pinned to it; where it is
  deleted, the widget reads the bar's period and its footer says **own
  period deleted · follows 1Y**, and the next save of the dashboard lets
  the pin go. The pin is stored in the widget's item
  of the layout (`settings.period`, one journaled write, as an agent's
  `PUT /api/v1/dashboards/<id>` would store it) and drawn in the accent,
  **Max** after a small pin, so a pinned figure is never read as the bar's. **Follows
  the dashboard (…)** in the same menu removes the pin. The template is
  read-only: its menu offers **Customize** instead. Where the dashboard was
  changed elsewhere since the page read it (another tab, your agent), the
  pin is not written: the page shows the dashboard as stored and says so.
- **A performance section keeps its view** (Sprint 43; ADR-0062's amendment
  of 2026-12-31, point 3), and since Sprint 44 **Dips compared** its table and
  its depth, in the same way. What **Performance** as a "Row" shows, the value
  or the return by the switch beside its chart and the level by its ⋯ menu,
  changes this page only: a look at the value stores
  nothing. While it differs from what the section opens with, **Keep
  view** stands in the same menu. Press it, and the section opens that way from
  now on, on every device; the button goes, since there is nothing left to
  keep. Two sections on one dashboard keep a view each, so one can open on
  the return and the other on the value by category. To let a kept view go,
  choose **% (TTWROR)** and **Total** and press **Keep view** again. It is
  one write and one journal entry, in the widget's item of the layout
  (`settings.mode` and `settings.level`), which your agent can set too. A
  template offers no **Keep view**, nor does the edit mode or a tile's full
  size, which has no view to keep. A new size in the edit mode drops the
  kept view, since only a "Row" has one, and **Undo** brings it back. Where
  the dashboard was changed elsewhere since the page read it, nothing is
  written: the page shows the dashboard as stored and says that the view
  was not kept.
- **Edit** (ADR-0062 §7) on a dashboard of your own switches it into the
  edit mode; the template has none (**Customize** copies it first). Each
  widget gets a handle, a size switch with the sizes its kind takes and
  **×**. A bar at the foot of the window, on a phone too, holds **Add widget**
  and **Done** wherever you have scrolled to. **Add widget** opens a dialog in
  which you see a widget before you add it: every kind with what it shows, by
  topic, and the widget itself with your own figures, in the dashboard's view
  and period, in each of its sizes, as wide as it would stand on the dashboard
  (a strip of twelve fields shows how much of it the size takes). **Dips and
  crashes** as a Row or an XL begins with its own period, **Max**, so that it
  lists every fall; the dialog says so beside the size. Looking
  stores nothing. **Add** puts the widget, in the size you look at, at the
  first free place, says where and offers **Undo**; the dialog stays open for
  the next one. Drag a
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
  at the widget (an add in its dialog). Where the dashboard draws no
  12-column grid (a phone, a window whose dashboard is under 660 px wide)
  the edit mode offers **up**, **down**, the size switch under each
  widget's footer and **×**, but no handle, which drags on the grid only.
  A size changes the widget in place there too, since a size shows the
  same content at every width, and leaves every other widget in the order
  you see (Sprint 39). Where that order would leave holes on the grid, the
  sized widget moves ahead of the one it covers, as it does on the grid. A
  reorder swaps the widget's place with its neighbour's, or lays the grid
  out again in the new order where their sizes differ; then the gaps
  close. **Reset** discards the unsaved edit; **Done** stores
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
- **The order of the menu.** With two or more dashboards stored, the edit
  mode's bar carries **Place in the menu** beside the name: a list from 1
  to the number of your dashboards, showing where this one stands. Choose
  another place and **Done** stores it with the name and the layout, all
  or nothing; the dashboards between the two places move up or down by
  one, and the menu shows the new order at once. The first dashboard in the
  menu is the one `/` opens. **Reset** brings back the place as stored. The
  journal gets one entry for this dashboard and one for each other whose
  stored position changed. Where the dashboard was changed elsewhere
  meanwhile, **Done** moves nothing, as it stores nothing else, and **Keep
  editing** keeps the place you chose. A dashboard that made room counts as
  changed too: an edit of it still open in another tab is told so at its
  **Done**. A starter that a later release brings stands directly after
  Overview.
- **The width decides the layout, never the device.** Once the dashboard
  itself is 660 px wide (an unfolded phone or a tablet, and from about
  930 px beside the sidebar) the widgets stand on a 12-column grid at the
  places and sizes the layout gives them; narrower, from a 600 px window,
  they stand on a grid of two units, in the layout's reading order (row,
  then column), two S that follow one another side by side and every
  other widget across both; under 600 px in one column, each the full
  width. **Off the grid every widget shows what it shows on the grid** —
  every size since Sprint 39, every "Row" since Sprint 41: every row,
  column and figure, at phone type, every control at least 44 px to tap,
  and nothing in a tile scrolls sideways. A section's table on a tile
  narrower than 440 px becomes rows: each row's name and its leading
  figure (or its status mark) on one line, every other column as a pair
  with the column's name on the lines under it, the table's head left
  out since each pair names its column; **Contribution by position**,
  whose six columns need more room, becomes rows under 856 px. A dash a
  row has nothing for is left out. **Performance** at the levels
  Categories and Securities sets its table under its chart at every
  width.
- **The template's widgets**, in its reading order: **Total value**,
  **Data quality**, **Off target**, **Performance**, **Allocation and
  drift**, **Tops and flops**, **Dips compared**, **Bitcoin cycle**,
  **Sale review**, **Due** and **Snapshots**. The first row is **Total
  value** at M beside **Data quality** and **Off target** at S; **Due**
  and **Snapshots** stand at M, one over the other, beside **Sale
  review**, so no cell stays empty (Sprint 34). An Overview stored before
  keeps the layout it was stored with; **New dashboard** gives this one.
  A widget with nothing to say — no
  finding, no due date, no closed trade, no security with the cycle view,
  no snapshot — keeps its place with one quiet line ("No open points.",
  "Nothing due in the next 30 days.", "No closed sales booked yet."). Where
  what is missing is entered on a screen, a link leads there (Sprint 46):
  **Record transaction →**, **Choose crash benchmark →**, **Edit targets →**
  for an **Off target** without a plan. The preview in **Add widget** says the
  same, and before the first booking, when a dashboard shows its first steps
  in place of widgets, it says that and links the import.
- **Distance to high** (Sprint 32, L and XL; for the theme Krypto Lover)
  lists the securities the dashboard's view holds today with their
  distance to the 52-week high, their 52-week high and their largest
  drawdown over 365 days, the farthest below its high first; one whose
  closes do not reach back far enough reads "—" and stands last. Its
  figures are the per-security metrics read (`GET
  /api/v1/securities/<id>/metrics`), in each security's own currency, and
  its ⓘ states how they are measured. It says where a price stands and
  nothing about what to do.
- **Dips and crashes** (Sprint 32, L, XL and Row; for the theme Pullbacks;
  until Sprint 44 "Crash chart") lists the falls of the crash benchmark that
  lie in the widget's period, the newest first: a crash from 10 % below the
  last high, a dip from 5 %. Each says how deep it went, how long it took from
  the high to the low and from the low back to the old high, and on which days
  that was; the bars of a list share one scale. A fall that still runs says so
  and has no recovery yet; a window you drew by hand says "manual". Over the
  list stand today's distance to the high, the number of falls, the deepest
  and the longest, and the stored closes with every fall shaded in red, a dip
  paler. **Press a fall** and the chart marks it strongest and names it. A
  fall nobody named reads "Dip from 2026-03" or "Crash from 2026-03"; its link
  **Give a name** opens the form on the [Risk page](/handbook/risk.html#crashes)
  with that fall in it, and nothing is stored before you save there. The
  durations count calendar days between the stored dates, in months of 30.44
  days from two months on. The switch "From 5% · From 10%"
  leaves the dips out; the page keeps it until you load it again. A dip inside a crash that has not recovered is not a
  window of its own, since the high is the same one. Added from **Add widget**
  as a Row or an XL, it begins pinned to **Max** and lists every stored fall;
  **Follows the dashboard** in its ⋯ menu removes that pin. Otherwise it
  follows the dashboard's period, and a copy pinned to 1M is the zoom. Its
  windows are
  `GET /api/v1/crashes?min_depth=dip`'s, its line the quotes route's
  adjusted closes.
- **Dips compared** (Sprint 44, L and XL) puts the crash benchmark's falls
  side by side, a column each, the newest first, and a row per security, the
  benchmark's own row on top. "Fell" draws the price return in EUR from a
  fall's high to its low, "Recovered" the rise from the security's own low
  over three months and the days until its old price was back. The last
  column counts in how many finished falls the security fell less than the
  benchmark, or was back before it: "4 of 5". **XL** draws the six newest
  falls, **L** the three newest, and both count over the same six; the full
  size draws every security and up to twenty falls and counts over those. Its
  switches choose the table, the falls from 5 % or from 10 % and the
  securities, held today (the dashboard's view) or the whole catalogue; at L
  the last two stand in the ⋯ menu, and its foot begins with what you chose
  there. **Keep view** stores the table and the depth. A column's head sorts. The same table stands on the
  [Risk page](/handbook/risk.html#crashes), which says what each cell and the
  count mean; an agent reads it as `GET /api/v1/crashes/comparison`.
  It took the place of **Crashes compared** and **Rebounders after crashes**:
  a dashboard that held one of them holds this widget in the same place and
  size since the upgrade, the second opening on "Recovered". The lists of one
  fall are on the Risk page, as before.
- **The sections of "Allocation & targets"** (Sprint 32 W2), in the size
  "Row": **Key figures** in their form **One line** head the dashboard — the
  total incl. cash, the cash quote and the period's
  TTWROR, with the way to all key figures on Holdings; they follow the
  dashboard's period. The widget's ⋯ menu offers both forms, **In full** and
  **One line**, and **Keep view** there stores the one you chose. Until
  Sprint 46 the line was a widget of its own, **Key figures line**; the
  upgrade turned each stored one into this form, where it stood.
  **Allocation** is tree or positions, the sunburst, the
  drift table with its display-only hints
  ("Sell ≈ 3.20 units", arithmetic, never an order), the drift chips and
  the choice of the tree. Its controls change only that widget while the
  page is open, and nothing is stored; the targets are edited on the
  Classifications page, linked from the plan line. The starter dashboard
  **Allocation & targets** holds the two.
- **The sections of "Snapshots"** (Sprint 32 W3), in the size "Row":
  **Comparison against a snapshot** is the real TTWROR since the as-of date
  against the frozen
  holdings' buy-and-hold, the transaction costs where trades cost
  something, the chart and its table, for the newest snapshot until the
  list picks another. **Snapshot list** lists every snapshot with its
  scope and as-of date; a name picks the one the dashboard compares, while
  the page is open, nothing stored. A snapshot is made and deleted on the
  Snapshots page: **New snapshot →** opens it with that form open and its
  first field focused (`/snapshots?form=new`). The starter dashboard
  **Snapshots** holds the two.
- **The sections of "Risk"** (Sprint 32 W4), each drawn with the code the
  Risk page draws it with, in the size "Row": **Own
  rules** (the findings, breached and undetermined first; rules are made and
  changed in that page's dialog, **Edit rules →**), **Portfolio
  metrics** (also M, the volatility, the drawdown and the risk-adjusted
  return), **Crashes** (that page's whole section, its window, list and
  securities chosen in the widget; the crash benchmark and the windows set
  on the page), **Largest single names**, **Concentration risk** (also S,
  the HHI and its track) and **Asset-class caps** with the correlations. A
  threshold or a band is the lens's arithmetic, never advice. The starter
  dashboard **Risk** holds the six, in the page's order.
- **The starter dashboard "Holdings"** (Sprint 32 W1) holds six sections as
  widgets of the size "Row": key figures, data notes, performance,
  contribution by position, positions, cash accounts. It is stored once, on
  the first
  start of the release, beside "Overview" (also on an instance that
  already holds dashboards), and is yours from then on; deleted, it is not
  stored again. **In the menu the starters follow "Overview"**: Overview,
  Holdings, Allocation & targets, Snapshots, Risk, Taxes, Predictions
  (Sprint 42), Cash flow (Sprint 45), then the dashboards you made
  (Sprint 32 W5). The pages **Snapshots**, **Risk**, **Tax** and
  **Predictions** stay for their forms and their addresses; each leads back
  to the dashboard of its name in its first line. The pages Wealth and Cash
  flow are gone since Sprint 45, and their addresses open the dashboards
  ([Wealth's](/handbook/wealth.html#holdings-and-allocation), [Cash
  flow's](/handbook/wealth.html#cash-flow)).

  {% include screenshot.html name="lookup-wealth" alt="The starter Holdings beside the menu: the eight dashboards an instance starts with under Dashboards; the key figures with the value bridge and the data notes" %}
- **The sections of "Holdings"** (Sprint 32 W1), in the size "Row" (the full
  width, as tall as its content).
  **Key figures** is the total over a bar of what it consists of, a part
  per asset class and the cash, with the securities, the cash and the cash
  quote under it; where the view's buckets share an account, a line says
  that each account is counted once; the period's result, TTWROR and IRR beside it; and the
  value bridge start + net flows + result = today with the multiple. The
  bridge's figures are the performance read's own, and where their rounded
  cents do not add up the gap is shown, never moved into a figure. At S and
  M it is the bar and its shares without the total
  ([below](#what-the-wealth-consists-of)).
  **Performance** as a Row is the whole section: the value or the return by
  the switch beside its chart, the level in its ⋯ menu, for this page only until
  you press **Keep view** there; **Benchmark and display** under the chart sets
  the same benchmarks for every dashboard.
  **Data
  notes** stands only while a
  note exists; a missing exchange rate leads to Accounts & depots, where
  **Exchange rates** fetches it. **Contribution by position** is the table
  of every position (also L and XL, the largest contributions with their
  bar). **Positions**
  keeps its column picker, the columns picked once for every dashboard.
  **Cash accounts** lists each balance (also S, the cash). Each
  follows the dashboard's period where it has one; a range of days is an own
  period.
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
  widget after it starting below it; on a narrow window it draws the same
  content across the dashboard's whole width (Sprint 41). **Sale review**
  took it first; every section has it.
- **One content per size** (Sprint 34; ADR-0062's amendment of
  2026-12-03). A size shows the same at every width: the width no longer
  decides what a widget shows. Every widget fills the same parts in the
  same order — its title line, its figure, the figure's line, its
  companions (the course in miniature, or figures side by side), its body
  (a course or a list) and its footer — and on the grid the widgets that
  start on one row set their title, figure and line on the same lines,
  as the widgets that end on one row set their footers. **S** is the
  short form: a figure, its line, the course in miniature or one
  companion, never a list. **M** adds its companions or a
  short list: **Total value** the period's result, IRR and cash quote;
  **Data quality**, **Due**, **Off target** and **Tops and flops**, each
  with an M since Sprint 34, the three most severe findings, the next
  three dates, the three largest drifts, and the three highest and three
  lowest price returns; **Snapshots** the frozen holdings' return, the
  trading costs since and what it left out; **Key figures**, whose S is a
  bar and a legend in place of a figure, the period's result, TTWROR and
  IRR. **L** and **XL** draw the course, the table or
  the longer list. What does not fit a tile is left out whole — the
  footer's scope first, then a companion, a list's last rows, a table's
  last column —, a note wraps between its words, and only a name may end
  in "…". What each widget shows at each size, with its pictures, is in
  the [Widget Catalogue](/guides/widgets.html).
- **Performance, Allocation and drift, and Snapshots at their smaller
  sizes.** **Performance** at S shows
  the period's TTWROR and the return's course in miniature, at L the TTWROR
  with the IRR, the net inflows and the end value beside it and the
  return's course in percent under them, at XL (the template's) the stacked
  chart by category, whose full size opens the section at the level
  Categories in value. **Allocation and drift** lists each
  top-level category of the steering tree and cash, the widest drift first,
  with its actual and target weight, its drift, bold from ±5 pp on, and, in
  the column "≈ to target", the amount that would close the gap ("Display
  only, no order."): the drift in money with its sign turned (ADR-0023),
  never an order; under each a bar for the actual weight, with a stroke at
  the target and the drift as the lighter part between them; a category opens in place, down to its securities
  ([below](#a-category-opened-in-place)); the plan it measures against is
  the footer's line;
  "Edit targets →" opens the plan editor on the classification's page,
  for the tree and the view the widget measures, where the first plan is
  made too. **Snapshots** shows the latest snapshot's date, how many there are
  and the real TTWROR since that date, with its daily line; "Compare →"
  opens its comparison.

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
with no price — Placeholder Anleihe 2031 3,25%." Each
group names at most six, then "+N"; an account with a zero balance leaves
nothing out and is not named; the section **Data notes** of Holdings leads
to where the rates are fetched. The card itself opens the dashboard
**Holdings** on the card's view and period (issue #1122). When the total
leaves nothing out, there is no note. Two securities of one name in the note
are
each named with what tells them apart, "Twin Fonds · ISIN DE0000000201"
(issue #1320). Since Sprint 38 every size says the note in brief on the
footer's line, "Not all in the total"; the whole note, as quoted above, is
its tooltip and what a screen reader reads (ADR-0062's amendment of
2026-12-08, point 2); since Sprint 41 the footer carries no link, and the
total itself opens the dashboard Holdings on the widget's view and period.
The wide widget no longer carries the **key-figure strip**
of issue #798 (TTWROR with IRR, cash quote, last booking, quote
freshness): since Sprint 32 each size shows more of the total, not four
other answers in its frame (board ux-design-2026-11-25-sprint32/01 ④);
nor does it on a phone, where every size shows what it shows on the grid
— the **Sale review** widget, once the card
**Closed trades** (UX-DR2 as amended
2026-10-01, issue #984): the five most recently closed round-trips, newest first, each
with the date it was sold and how long it was held, and in columns its gain in
the base currency and in percent, in its sign colour, and the return **per
year** ("p. a.") from 365 days of holding and where a rate solves the flows,
else a dash with its reason — each row linking to that security's Trades tab;
since Sprint 41 its footer leads to no other screen; every closed trade is in the section
Trades of the dashboard Cash flow. Its basis
line says it covers **every depot, whatever the view**: the rest of the
Overview follows the selected view, the trades do not. It lists results, not
activity, and is absent where no trade has closed; a sale whose close-date
rate is missing is named on the card, the note ending with where
historical rates are fetched, "under Accounts & depots → “Exchange rates”",
after the sentences it helps with; two
securities of one name are each named with their ISIN (issue #1320) —
an **Off target** list (issue #718 — the
card is named for what it contains, per UX-DR21) — every targeted category,
and the cash row where the view has a cash target, whose
allocation drift is at least **±5 percentage points** (ADR-0023 sign: positive =
overweight), worst first, each row carrying a decorative drift bar around
zero beside its text and linking to the dashboard Allocation & targets,
under a basis line naming the view, classification tree and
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
the history): "one booking whose amount misses its quantity × price, fees and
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
and **Sale review** shows what a sale realised, never the booking itself.

The **Tops and flops** widget (FR-59, ADR-0061) answers "what moved, and what did it mean for
me?" for the same scope as the value card — the default view, else
**Everything**. Its window — **Day**, **Week**, **Month**, **Quarter**,
**YTD** or **1Y**, each to today — is the dashboard's period (or the
widget's pin) by the rule above: 1D is Day, 1W Week, 1M Month, 3M and 6M
Quarter, YTD YTD, and 1Y, 3Y, 5Y and Max are 1Y, a calendar period its
month, quarter or year; the widget has no period chips of its
own (Sprint 31, ADR-0062 §5). Two columns stand
side by side where the widget is wide enough (stacked otherwise), each with
its **Highest** over its **Lowest**, up to seven each (under fourteen the
list splits, no name stands in both halves, and two securities equal on
every key stand in the same half; at L the switch shows one ranking, its
**Highest** beside its **Lowest**, as many rows as the tile holds whole,
and one line under them counts the rest, "6 more with a price return"): **Price return**,
each security the scope holds today by its return in EUR from its stored
closes — on **Day** since each security's previous close, at most 7 days
before its latest one, the two dates under its name ("Thu 2026-11-12 → Fri
2026-11-13"; at L without the weekdays), elsewhere "last close
…" where that close is before today — and **Contribution**, each position
by what it added or cost in EUR over the window, as **Contribution by
position** counts it, a position sold in the window included and
marked **sold**. Under each list stands what has no figure: "2 without a
price return: 1 without a close at the start, 1 without an exchange rate",
"1 position not valued on any day of the period" and "1 position without a
contribution in the period" (on **Day**, "on its day"): a contribution
of exactly 0.00, such as a fund with no stored quote valued at its trade
price every day, stands in neither half, so such funds do not fill
**Lowest**; nothing is ranked as a zero it does not have. A position that
had no price on some days of the window counts zero on those days, as in
that table, and stays ranked with the mark "3 days at zero" — a gain made of
such days can stand in **Highest**, marked. The ⓘ names the view, the window and its
dates, and the method. The switch **Price return · Contribution** stands in
the widget's head, and every row of both rankings carries a bar, centred on
zero and scaled so the largest listed fills 45 %; at S the widget shows the
two highest and the two lowest price returns with their bars. Each name
opens its security; since Sprint 41 its footer leads to no other screen,
and its full size shows the L across the dashboard. On a phone it shows what
its size shows on the
grid, its two halves one under the other. In the privacy mode every
contribution is hidden, its sign colour, order and bar kept; the percentages
stay. The card reads in the
background, with its skeleton while it loads; a view that holds nothing keeps
the bar and says "No holdings in this view.". Your agent reads the same
rankings over
[the API and MCP](/integration/api-and-mcp.html#tops-and-flops-per-calendar-window-adr-0061)
(`GET /api/v1/views/:view_id/movers`, `GET /api/v1/movers`,
`portfolixir.views.movers`); the card's figures are theirs for the same
window. A ranking orders figures; it does not say what to buy or sell.

{% include screenshot.html name="dashboard" alt="The Overview at full length: Total value, Data quality, Off target, Performance by category, Allocation and drift, Tops and flops, Dips compared, Bitcoin cycle, Sale review, Due and Snapshots" width="1440" height="2160" %}

*The Overview on the synthetic demo dataset. Every
screenshot in this handbook comes from that dataset (`priv/demo`), never from
a real instance.*

### What the wealth consists of

**Key figures** (Sprint 43; ADR-0062's amendment of 2026-12-31) says what
your wealth is made of: one bar, a part per asset class and one for all
cash, and under it a legend with each part's share. The classes come largest
first, the cash last, each in the colour it has in **Allocation**.

- **S** names four classes, or the three largest and one line for the
  others together. **M** names seven, or the six largest and one line for
  the others, and under them the period's result, TTWROR and IRR. Neither
  repeats the total, which **Total value** shows. The "Row" names every
  class and has the total over the bar, since its value bridge adds up to
  it.
- **A share** is the part's value ÷ the total including cash, at today's
  valuation, so the shares add up to 100 %, but for the last rounded digit.
  A security's class is the one it has in the tree **Asset class**; the
  securities without one are the part **Unclassified**. A house, or anything
  else that is neither a security nor a cash account here, is no part.
- **A position without a value**, or a cash account without an exchange
  rate, is in no share. The footer counts them in its warning, "4 positions,
  1 cash account without a value", so a bar that leaves something out says
  so. The S says "Not all in the total", as **Total value** does, with the
  counts in the tooltip.
- **A part below zero**, an overdrawn cash account for example, has its line
  with its sign and no piece of the bar. Where the total itself is not
  above zero, the widget says "No shares: the total is not above zero."
- **Privacy mode** leaves the shares, which are no amounts.

Your agent reads the same parts as `by_asset_class` on
`GET /api/v1/valuation` and `GET /api/v1/views/:view_id/valuation`.

### A category opened in place

**Allocation and drift** answers what a drift is made of without leaving
the dashboard (Sprint 43; ADR-0062's amendment of 2026-12-31, point 4).

- **Open.** A category's name with "›" has something below it. Press it, and
  the table shows its subcategories, then the securities filed right in it;
  a subcategory opens the same way. The line over the table names the open
  category with its actual and target weight.
- **Back.** "‹ All", or "‹" with the category above, leads up one level. The
  page stands where it stood, with the focus on the category you left.
- **A security's row** gives in "≈ to target" the amount that would close the
  gap, and under it the units that are and what they rest on: the price of one
  unit in the base currency and the date of that price. A plus is under the target,
  a minus over it. Units × price is the amount, but for rounding. With
  **pro rata** in front, the security has no target of its own, and the
  amount is its share, by value, of the category's drift. Without a price
  the line says "no price", with a quote that no exchange rate values "no
  exchange rate", and no units are named; a row the plan gives no
  drift names neither. A level the plan sets no target in, as below a plan
  for the top level alone, says so in a line of its own.
- **A security without a value** has no row, since no weight can be said of
  it. The footer's warning counts those in the open category and under it,
  "1 position without a value".
- **What is off target and not listed is named.** Two categories under one
  name can cancel each other out. So a line under the table names the category
  furthest off target, from ±5 pp on, that no row of the open level shows, and
  how many more there are: "Not listed here, at ±5 pp or more: Platforms
  -9.0 pp · 2 more". The tooltip names them all.
- **Targets that do not add up are named.** Where the targets of an open
  category's subcategories add up to another figure than its own, a line says
  both: "In the plan the subcategories' targets add up to 43.0%, not to
  33.0%". Their amounts can then point the other way than the category's; the plan's editor
  is the place to settle it.
- **It stays a display** (ADR-0023). Every level with a drift says "display
  only, no order". Nothing on it creates, stores or sends one, and no fees or taxes
  are in it.
- **What a tile has no room for is counted.** A tile draws whole rows only,
  up to six categories or four securities with their line: "4 of 12 rows",
  and **Show all rows** opens the [full size](#the-full-size) with every
  row. At the top level cash always keeps its row. The footer counts the rows at ±5 pp or more on every level of the
  tree, whichever level is open.
- **Nothing is remembered.** Which level is open is never stored: a page
  opened anew starts at the top, and two of the widget on one dashboard open
  each for itself.
- **Privacy mode** hides units, amounts and prices; weights and drift stay.

Your agent reads each position's `rebalance_quantity`, `unit_price`,
`price_date` and `hint_basis` on
`GET /api/v1/portfolios/:portfolio_id/allocation`. **Its sign is the other
way round**: `rebalance_quantity` carries the drift's, so "+5 units" here is
`-5` there, and above 0 is units to sell.

### The full size

**Enlarge**, the button of four corners in a widget's head just before
its ⋯, shows that widget alone in the dashboard at its full size (Sprint
41; ADR-0062's addition of 2026-12-15, point 6): across the grid's whole
width, under the dashboard's period and view, a pinned period still
pinned. Where the head has no room for the button — a small (S) widget on
the wide grid, and a head with a switch on a touch screen — **Enlarge**
is the first entry of the ⋯ menu instead. A "Row" has none: it is its
full size already.

- **What it shows** is the widget's full form, which the catalogue names
  for each widget (`full_form` in `GET /api/v1/widgets`): its "Row" where
  it has one, else its largest size. **Performance**, **Sale review**,
  **Contribution by position**, **Risk figures**, **Concentration
  risk**, **Key figures**, **Cash accounts**, **Dips and crashes** and
  **Bitcoin cycle** open their section;
  **Total value**, **Data quality**, **Off target**, **Tops and flops** and
  **Allocation and drift** their L; **Distance to high**
  and **Dips compared** their XL; **Due** and **Snapshots** their M. The template's
  **Performance by category** (Performance at XL) opens its section at
  the level Categories in value, as its tile draws it; a level or a series
  you pick there is kept while it is open, never stored. A category you
  opened in **Allocation and drift** stays open there and when you come
  back, and every one of its rows is drawn.
- **A chart runs across the width with its table under it.**
  **Performance** at the levels Categories and Securities, at its full
  size and as a "Row" on any dashboard, draws its chart across the width —
  a third as high as it is wide on a wide screen, a little over half on a
  phone, at least 160 px and at most 480 px — and its table under it, at
  every width; on a tile under 440 px the table is rows. The XL
  tile on the grid keeps its table beside its chart.
- **Back.** **Shrink**, the button in the same place, Esc or the browser's
  back return to the dashboard, and the focus goes back to the widget's
  **Enlarge**. The address carries the full size (`?full=performance`,
  `?full=performance-2` for a second one), so a link or a bookmark opens
  it. Naming a **Row**, which is its full size already, it opens the
  dashboard at that section (#1620); naming a widget the dashboard does not
  hold, it opens the dashboard as it is.
- **Nothing is stored.** Opening and leaving the full size write nothing
  and add no entry to the audit journal. It is not offered in the edit
  mode, and **Edit** at the full size opens the edit mode over every
  widget. The read-only template opens a full size too.
- **A footer leads only to a form.** Since Sprint 41 no widget's footer
  leads to another screen's view of what the widget shows: the links to the
  full view, to the Risk page's windows, to the trades and to
  the securities are gone. A link stays where it leads to what a widget
  cannot do, named for what is done there: "Edit targets →" (Allocation
  and drift), "Edit rules →" (Own rules), "New snapshot →" (Snapshot
  list, and Snapshots while none exists), "Compare →" (Snapshots),
  "Check securities →" (Data quality), "Edit statements →" (Recorded
  statements), "Edit transactions →" (Trading activity) and "Fetch
  exchange rates →" (the four sections of Cash flow
  a missing rate leaves something out of). Since Sprint 42 a link to a form opens that form on its
  page, ready to fill in ([below](#the-dashboards-taxes-and-predictions-and-a-link-to-a-form)).
  A row's name still opens its
  security, Bitcoin cycle's line names its security as a link to its
  chart, and every dashboard stands in the menu.

### The dashboard Cash flow

Sprint 45 ships one more starter (ADR-0062's second amendment of
2027-01-01): what came in, what was paid in and out, what it cost and what
the sales made, one section under the other. The first start of the release
stores it once, after "Predictions" in the menu, journaled under the system
actor; deleted, it is not stored again.

- **Five sections**, each a "Row" and each a widget any dashboard can hold:
  **Income**, **Deposits & withdrawals**, **Costs**, **Trades** and **After
  the sale**. The [widget catalogue](/guides/widgets.html#income) shows them
  and says what each counts.
- **A row per year, and a year opens.** Income, deposits, costs and the
  realized result stand as one row per year, the newest first; a press on a
  year opens its twelve months under it, and the plot beside the table
  shows that year's months instead of the years. One year is open at a
  time. A month in which nothing was booked shows a dash, not 0.00. In the
  privacy mode the amounts are hidden and the plot's axis shows no value.
- **Every year, every portfolio.** None of the five follows the
  dashboard's period or view, and the footer says so: "All years · all
  portfolios · EUR".
- **After the sale chooses its own comparison** in its head: nothing, a
  fixed rate, a security or the follow-on purchase. The choice is the
  widget's alone, kept while the dashboard is open, never stored and not in
  the address.
- **A missing exchange rate** leaves a booking out of every figure of its
  section, and the footer names what is left out. **Fetch exchange rates →**
  beside it leads to the section "Exchange rates" of Accounts & depots; it
  stands only where a rate brings something in.
- **Your agent** reads the same figures at `GET /api/v1/income`,
  `GET /api/v1/external_flows`, `GET /api/v1/costs`,
  `GET /api/v1/realized_gains` and `GET /api/v1/sales/hindsight`, and the
  template under the key `cashflow`; see [API and
  MCP](/integration/api-and-mcp.html#dashboards-and-widgets-adr-0062).

### The dashboards Taxes and Predictions, and a link to a form

Sprint 42 ships two more starters (ADR-0062's amendments of 2026-12-13,
point 2, and of 2026-12-17): the pages Tax and Predictions as dashboards.
The first start of the release stores each once, after
"Risk" in the menu (Overview, Holdings, Allocation & targets, Snapshots,
Risk, Taxes, Predictions, then yours), journaled under the system actor;
deleted, it is not stored again. While no booking is recorded a dashboard
shows only the first steps, which name the pages. A dashboard holds no
figure: nothing stored, no
booking and no read changes with them.

- **Taxes** holds **Tax-free trim budget** and **Recorded statements**,
  **Predictions** holds **Calibration** and **All predictions**, each a
  "Row" in the page's order, drawn with the page's own code from the same
  read, so its figures are the page's. Each can stand on any dashboard;
  the [widget catalogue](/guides/widgets.html#tax-free-trim-budget) shows
  them.
- **A widget's own switches and filters.** The two tax widgets each carry
  a taxpayer and a tax year in their head, opening where the Tax page
  opens; the predictions widgets carry their filters — **Author** and
  **Model** on Calibration, the status chips, **Author** and **Model** on
  All predictions. A choice changes that widget alone, is kept while the
  dashboard is open, and is never stored and not in the dashboard's
  address. None of the four follows the dashboard's period or view: a tax
  year is a statement's year, and a prediction belongs to no view; the
  footer says so. The rules are on [Tax](/handbook/tax.html#the-dashboard-taxes-and-a-forms-address)
  and [Predictions](/handbook/predictions.html#the-dashboard-predictions-and-the-pages-address).
- **No page goes.** The Tax page stays for its forms and the stored
  allowance orders, the Snapshots page for its form, and the Predictions
  page for its address: the link `/predictions?author=agent&model=…` still
  opens the report filtered, which a dashboard's address cannot carry.
  `/tax` and `/predictions` answer as before.
- **A link to a form opens it.** A dashboard is a reading screen and
  holds no form, so the widget's link opens the form's page with that
  form open:

  | Link | Widget | Opens |
  |---|---|---|
  | "New snapshot →" | Snapshot list; Snapshots with no snapshot yet | `/snapshots?form=new`: "New snapshot" unfolded, the name field focused |
  | "Edit targets →" | Allocation and drift | `/classifications/<tree>?view=<view>&form=plan` (`view=total` for Everything): the editor "Target plan" for the widget's tree and view, its heading focused; with no plan yet it offers "Create plan"; on a built-in tree, which has no editor, the note that a plan on it is written over the API or by the agent, focused |
  | "Record a statement →", "Record a new statement →" | Recorded statements; Tax-free trim budget's stale note | `/tax?form=statement&holder=…&year=…`: "Record a statement" unfolded for the widget's taxpayer and year, its first field focused |
  | "Record an allowance order →" | Recorded statements | `/tax?form=order&holder=…&year=…`: "Record an allowance order" unfolded, its first field focused |
  | "Edit statements →" | Recorded statements | `/tax?holder=…&year=…`, where a statement is corrected or deleted from its row's menu |

  On arrival the page brings the field, or the editor's heading, to the
  top of the window below the top bar and focuses it, so the keyboard
  starts in the form. Opening writes nothing; any other value of `form`
  opens the page as it is.
- **Back.** The browser's back returns to the dashboard, which reads
  again, so what you just saved shows; a widget's own switch or filter
  starts again where it starts, a performance section with the view you
  kept. After a save the page stays where the
  form is, as before: a statement saved shows its list (the first back
  then reopens the empty form, the next returns to the dashboard), and a
  snapshot made opens its comparison. The menu leads back too.
- **Your agent** reads the same: the catalogue (`GET /api/v1/widgets`,
  and in `portfolixir.dashboards.list`) lists the four kinds `tax_budget`,
  `tax_statements` (group `tax`), `prediction_calibration` and
  `prediction_list` (group `analyses`), and the templates `taxes` and
  `predictions`; see [API and MCP](/integration/api-and-mcp.html#dashboards-and-widgets-adr-0062).
