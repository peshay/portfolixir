---
layout: docs
title: Using the interface
description: "Look-up page of the Portfolixir handbook: Using the interface."
lang: en
lang_en: /handbook/interface.html
lang_de: /de/handbook/interface.html
kind: lookup
order: 21
---

## What you see here

This page is about the frame every screen shares. On a wide window the menu at the side has three groups: Dashboards, with your dashboards and New dashboard; Discover, with Wealth, Securities, News and All widgets; and the quieter Maintenance at the foot. On a phone held upright it becomes a tab bar with Dashboards, Securities, News and More. The top bar holds the page's title, the eye that hides every amount, the menus for theme and accent colour, and EN and DE for the language. The result of an action appears in the page beside its control and stays until you move on. Notes are cut to two lines, with more to read the rest, and the ⓘ beside a heading says how its figures are computed.

{% include screenshot.html name="dashboard" width="1440" height="2160" alt="A dashboard with the menu at the side and the top bar above it." caption="The menu's three groups on the left; the eye, theme, accent colour and language at the top right." %}

## What you can do

- [Find your way through the menu, on a wide window and on a phone](#interface-behavior)
- [Choose the theme, the accent colour and the language](#interface-behavior)
- [Hide every amount on the screen](#privacy-mode)
- [Read how a figure is computed behind its ⓘ](#interface-behavior)
- [Enter dates and numbers the way your language writes them](#interface-behavior)
- [Add a widget to a dashboard or start a new one](/guides/widgets.html)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Interface behavior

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
- A page loads its figures over a live connection to the server. Where that
  connection has not come up after about five seconds, or was lost and has not
  come back, one line under the top bar says so: "No connection to the server.
  The figures load once it is back." It stays in sight while you scroll and goes
  by itself once the page is connected again; until then the page's controls do
  nothing.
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
  - **Dashboards**: your dashboards in the order you gave them (**Place in
    the menu**, in a dashboard's edit mode), each
    opening `/dashboards/<id>`; with none stored, the shipped template
    **Overview**, marked **Template**, which opens `/`. Last comes **New
    dashboard**.
  - **Discover**: **Wealth** (with its tabs, until its sections become
    widgets), **Securities**, **News** and **All widgets**.
  - **Maintenance**, quieter, at the foot: **Transactions** (with its Import
    tab), **Accounts & depots**, **Views**, **Classifications** and the
    **Audit journal**.

  The entry of the page you are on is marked, as before. The menu lists
  only what exists — no disabled roadmap placeholders. Import is a tab
  of Transactions, not a menu entry of its own.
  Buckets have no menu entry (ADR-0024): they are managed as chips on the
  Accounts & depots rows and on the Views page, which the view switcher's
  **Views** link opens. **Every address of the earlier menu still answers**
  (`/snapshots`, `/tax`, `/risk`, `/predictions`, `/securities`, `/news`,
  `/transactions`, `/imports`, `/portfolios`, `/buckets`,
  `/classifications`, `/journal`), so a bookmark or a link in these pages
  keeps working; `/portfolio`, `/cashflow` and `/income`, whose pages are
  gone, lead to the dashboard that draws what the page drew
  ([Cash flow](/handbook/wealth.html#cash-flow) names where each address of
  the latter two lands).
- **All widgets** (`/widgets`, ADR-0062 §1) is the catalogue as a page:
  every widget the app has, by topic (Overview, Performance, Allocation,
  Risk, Analyses, Taxes), each with the sizes it takes as chips (S, M, L, XL,
  and **Full**, the widget's full size, which opens in place on its
  dashboard) and **add ›**. **Search …** keeps the
  widgets whose name holds what you type. **add ›** asks which of your
  dashboards: the widget goes there at its smallest size, at the first free
  place of the grid (row by row, left to right), as one write in the audit
  journal; the page then says where it went and links the dashboard. If
  that dashboard was changed since the list was read (another tab, your
  agent), nothing is added: the list shows the dashboards as they are now,
  and you choose again. A dashboard holding 40 widgets, the most it takes,
  is refused. With no dashboard stored yet, the choice offers to copy the
  template **Overview** with the widget, or to start a **New dashboard**.
  The widgets a later rework brings stand **dashed**, with "comes with its
  screen's rework" (since Sprint 45 Predictions as a tile and, under
  **Income and tax**, Tax allowance): they are shown so you know they are
  coming, and cannot be added yet; the API refuses them in a layout as
  unknown kinds too.
- **New dashboard** (`/dashboards/new`, Sprint 32) opens a gallery:
  **Start empty**, then **Like today's pages · the starter dashboards**
  (Overview, and each screen of Wealth as its pass lands), then
  **Themes**: **Performance** (the return pinned to 1M, YTD, 3Y and Max,
  its course over the dashboard's period, the monthly returns, tops and
  flops and the contribution by position), **Crypto Lover** (the Bitcoin
  cycle, performance, tops and flops, distance to high and dips compared;
  it asks for your crypto view), **Pullbacks** (dips and crashes over the
  year and pinned to 1M, dips compared, tops and flops pinned to 1W and to
  1M, and dips compared once more, by the recoveries) and **Income & tax**
  (income, costs, the tax-free trim budget and the trading activity).
  Each card shows its grid in miniature, how many widgets it
  holds and which; a template whose widgets are not all built is not
  shown. A click opens a dialog with the name, suggested from the
  template's title and, where a dashboard of yours already has it, as
  "… (2)"; a theme that asks for one also asks for its **view**, the
  dashboard's own (none follows the bar's). **Create** stores it, one write
  in the audit journal, and opens it (Start empty in the edit mode with the
  catalogue open); it joins the end of the menu. A name that is empty, longer than 60 characters or carries a
  control character is refused at the field; with 50 dashboards stored,
  the most an instance keeps, a new one is refused with that reason. An
  address can name a template (`/dashboards/new?template=risk`) and opens its
  dialog, without storing anything.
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

{% include screenshot.html name="dashboard" alt="The menu on a wide window: Dashboards with the template Overview, Discover with Wealth, Securities, News and All widgets, Maintenance at the foot, beside the Overview dashboard" width="1440" height="2160" %}

{% include screenshot.html name="widgets" alt="All widgets: the widgets by topic with their size chips and add, the later ones dashed" width="1440" height="1771" %}

{% include screenshot.html name="new-dashboard" alt="New dashboard: Start empty beside the templates, like today's pages and by theme, and over them the Empty dashboard dialog with its name and Create" %}

| A phone upright: the tab bar | More opened | A phone sideways: the rail |
|---|---|---|
| {% include screenshot.html name="phone-tabbar" alt="The Overview at 393 px with the tab bar Dashboards, Securities, News, More at the foot" width="393" height="852" %} | {% include screenshot.html name="phone-more" alt="The More sheet above the tab bar: Wealth and All widgets under Discover, the five Maintenance pages" width="393" height="852" %} | {% include screenshot.html name="phone-rail" alt="The Overview at 844 × 390 with the four entries as a rail at the side" width="844" height="390" %} |

*The screens on the synthetic demo dataset (`priv/demo`).*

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
  computed sits behind the **ⓘ beside the section's heading**: the contribution's formula, the p. a. rule of the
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

#### Privacy mode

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
  parts** and on the dashboard widget **Bitcoin cycle** are bars; days,
  changes, factors and n stay, and **Aligned** keeps its index axis.
- **Forms keep their values.** A form that edits a stored figure (the
  booking drawer, a statement, a manual quote) opens with the real value,
  because a correction typed blind could book a wrong amount.
- **Not a lock.** Anyone at the keyboard can switch it off; it keeps figures
  off a screen others can see. The JSON API and the MCP companion are not
  affected: a presentation mode is no capability of the data.
