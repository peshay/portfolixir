---
layout: docs
title: "ADR-0062: Every function a widget — dashboards composed from widgets, one period above them"
description: "Decision for idea I56 (FR-60). Every user-visible function becomes a registered widget: one existing read, drawn in fixed sizes, with its computation basis behind its ⓘ. The operator composes dashboards from widgets, stored on the server and journaled, so the agent can compose one too; curated templates ship read-only. One period above every dashboard, remembered per browser, which a widget follows until it pins its own. The available width picks one of three layouts, never the device. Built screen by screen, the Overview first."
---

# ADR-0062: Every function a widget — dashboards composed from widgets, one period above them

- **Status:** Accepted. Adopted by the merge of the Sprint 31 planning PR
  (ADR-0026 step 1, as amended on 2026-10-08: the merge is the signature).
  Amended on 2026-11-25 by the Sprint 32 planning PR (resize makes room,
  the tabs ship as starter dashboards, the periods; see the amendment at
  the end). Amended on 2026-12-02 by the owner's word (the grid follows
  the dashboard's width; one column on a phone; no control without an
  effect; see that amendment). Amended on 2026-12-03 by the Sprint 34
  planning PR (one content per size at every width, a row's tiles share
  their lines, left out and never cut, a dashboard renamed and deleted on
  the screen; see that amendment). Amended on 2026-12-08 by the Sprint 38
  planning PR (one chart language, the large tiles' contents, a size is
  one content in every width class, native apps not now; see that
  amendment). Amended on 2026-12-10 by the Sprint 39 planning PR (how a
  size arranges itself in the two narrow classes; see that amendment).
  Amended on 2026-12-13 by the Sprint 41 planning PR (a section is one
  content in every width class; the starters „Steuern“ and „Prognosen“;
  with its additions of 2026-12-15: a widget's full size opens in place
  and its foot leads to no other screen; see that amendment). Amended on
  2026-12-17 by the Sprint 42 planning PR (what each page holds that no
  widget draws; a form lives on its page and a widget's link opens it;
  „Cashflow“ a sprint after „Steuern“ and „Prognosen“; see the last
  amendment).
  To be built from Sprint 31, Lane D, the Overview first (the Sprint 31
  plan, D-4); the other screens follow screen by screen.
- **Date:** 2026-11-21
- **Answers:** FR-60 (`epics.md`); idea I56
  (`_bmad-output/planning-artifacts/ideas.md`, the owner, 2026-11-21:
  „Ich denke das wir alle funktionen auf widget basis umstellen brauche
  … dann kann jeder sich auch sein Dashboard zusammenstellen. Wir können
  bestimmte Dashboards zusammenstellen und vorschlagen.“), which gives I35
  (the app's organisation) its shape and answers I47's open question (the
  screen is a view; how its layout is edited); the owner's picks on the
  idea board `design-language/mockups/ux-design-2026-11-21-idea-i56/`:
  navigation A (board 02, „Ja A finde ich super“), the period A (board 05,
  „Ja“), the width classes and compact forms (board 06).
- **Builds on:** [ADR-0001](0001-modular-phoenix-monolith.html) (one
  context per domain, the web layer apart);
  [ADR-0002](0002-thin-mcp-over-json-api.html) (one integration contract);
  [ADR-0017](0017-append-only-audit-journal.html) (every stored write journaled);
  [ADR-0022](0022-task-oriented-information-architecture.html) (the
  navigation, amended on the same PR for this record); the existing reads
  each widget draws, and the computation basis every metric payload
  already carries (`AGENTS.md`, "Every metric … must state its computation
  basis").
- **Ladder:** none. A widget draws an answer the app already gives; it
  computes no new figure. A widget that would need a new figure needs that
  figure's own decision first.
- Following [ADR-0043](0043-a-gate-closing-adr-names-its-asks.html), §13
  lists each ask as answered or deferred.

## Context

The owner found the app overloaded (I35, 2026-11-10): Wealth carries seven
tabs and its Holdings tab nine sections, and functions the owner values sit
where they are not found — the drift table in the second tab, snapshots in
the fourth, the crash comparison in the sixth (2026-11-21). Moving them
inside today's structure would hide something else. The owner's answer was
a change of structure: every function a widget, and the screens composed
from widgets, by the project as curated dashboards and by the operator as
their own. The same unit should later carry into native widgets on a phone,
a desktop or a wall (I53, step 3), so it must not depend on the browser.

Each function already has a read: the API and MCP give an agent every
figure a screen shows (`AGENTS.md`, "Coverage runs both ways"). What is
missing is a shared unit for the screen, a stored arrangement of those
units, and a rule for how the arrangement adapts to the screen it is on.

## Decision

### 1. A widget is one registered read, drawn in fixed sizes

A **widget kind** is registered once, in code, in a context
(`Portfolixir.Dashboards`, the name the context's conventions give), and
holds:

- `kind`: a stable string key (`"total_value"`, `"performance"`,
  `"movers"`, …). Keys are matched against the registered list as strings;
  **no atom is ever made from a stored or sent key** (`AGENTS.md`).
- `title` (translated on the screen), `group` (the catalogue's topic,
  board 01's table).
- `sizes`: the subset of **S** (3 columns × 1 row), **W** (6 × 1), **M**
  (6 × 2), **T** (4 × 3), **L** (8 × 3) and **full** (its own page, reached
  through „Ganze Ansicht“) it supports.
- `source`: the **one existing read** it draws — its `/api/v1` route and the
  context function behind it. The widget shows that read's figures; a test
  per kind compares every figure the widget draws with the route's answer
  for the same scope and period.
- `period`: `none`, or the periods it supports and how a period it does not
  support is translated (§5).
- `scope`: whether it takes a view (all of today's portfolio reads do).

The widget's **basis** is the source's basis: its ⓘ shows the payload's
computation basis, as every metric's ⓘ does today. A widget carries no
figure of its own and no verdict word (`metrics_carry_no_verdict_test.exs`
walks the widget catalogue's payload too).

Every widget has a **compact form** for the compact width class (§6): its
own narrow layout at phone type, not the wide widget made narrower (board
06; the first draw of board 04 showed why). A kind is registered only with
its compact form.

**The catalogue** is the registry read: `GET /api/v1/widgets` lists every
kind with its title key, group, sizes, source route, period rule and scope,
so an agent can compose a dashboard without reading the code (§8).

### 2. A dashboard is a stored layout, journaled

A **dashboard** is a row: `name` (1 to 60 characters, trimmed, no control
characters), `position` (its place in the menu), `layout`, `lock_version`.
The `layout` is an ordered list of at most **40 items**; each item names a
registered `kind`, a supported `size`, its `col` (1 to 12) and `row`
(1 or more) on the wide grid, and optional `settings`: `view_id` (a view
that exists, overriding the dashboard's scope for this widget) and
`period` (a pin, §5). At most **50 dashboards**.

- **Validated on write**, refused with 422 naming the first bad item: an
  unknown kind, a size the kind lacks, a position off the grid, two items
  overlapping, a `view_id` that does not exist, a pinned period the kind
  does not take. Nothing is repaired silently.
- **Journaled** (ADR-0017): one entry per stored write (create, replace,
  rename, reorder, delete) with the actor, as every write is. The edit mode
  (§7) saves once, on „Fertig“, so a drag is not a journal entry.
- **Concurrent writes**: a replace carries the `lock_version` it read; a
  stale one is refused with 409 and the stored layout, so neither the
  operator's edit nor the agent's is lost unseen.
- A deleted view leaves an item's `view_id` dangling: the widget then reads
  the dashboard's scope and says so on its footer; the next save drops the
  stale id. No cascade rewrites a layout.
- A dashboard holds **no figure**: it is arrangement, not data. It is not
  part of the ledger, not exported with it, and no money read depends on it.

### 3. Curated templates ship read-only

The project ships **templates**, defined in code and versioned with the
release: „Überblick“, „Performance“, „Allokation & Drift“, „Risiko &
Crashes“, „Einkommen & Steuer“ (board 03), each a layout over registered
kinds. A template is never stored and never edited; „Anpassen“ copies it
into a stored dashboard, which is then the operator's. A template names
only kinds that exist in its release; a template whose kinds are not all
built yet is not offered (Sprint 31 ships „Überblick“ only, §12).

**A fresh instance stores nothing.** With no stored dashboard, the first
menu entry shows the template „Überblick“ read-only, with „Anpassen“; a
read never writes.

### 4. The grid

The wide grid has **12 columns** and a row unit (board 03). Items are placed
by their `col` and `row`; the server stores what it was sent and refuses an
overlap (§2) rather than moving anything. The **reading order** of a layout
is by `row`, then `col`: it is the order the compact and medium layouts use
(§6) and the order a screen reader meets the widgets.

### 5. One period above every dashboard; a widget may pin its own

- **One period selector** in the dashboard's top bar (1T, 1W, 1M, 3M, YTD,
  1J, 3J, Max), applying to every widget that takes a period. It is
  **remembered per browser**, as the theme and Wealth's period are today,
  and it **stays when the operator switches dashboards** (board 05). The
  address carries it as `period=` when it is not the default, so a link can
  open a dashboard on a period. The default is today's Wealth default, 1J.
- A widget **follows** the selector and says so quietly („folgt · 3M“).
- A widget may **pin** its own period in its ⋯ menu; the pin is stored in
  the item's `settings`. A pinned widget is marked in the accent („📌
  eigener: Max“) so a pinned figure is never read as the selector's.
- A widget that **lacks** the selected period shows its nearest supported
  one, by a rule its kind states, and says so („3M → Quartal“): tops and
  flops (ADR-0061's windows) map 1T to Tag, 1W to Woche, 1M to Monat, 3M to
  Quartal, YTD to YTD, 1J, 3J and Max to 1J. A widget with no period says
  „ohne Zeitraum“ (the cycle chart, the crash list, data quality).
- *Why not a period per widget only (B):* a period change would be one
  click per widget, and dashboards would drift apart; *why not one per
  dashboard (C):* switching dashboards would jump the period, which the
  owner asked not to happen (2026-11-21).

### 6. The available width picks the layout, never the device

| Class | Available width | Layout |
|---|---|---|
| **compact** | under 600 pt | one column of compact forms in reading order; a bottom tab bar; the period as a swipeable strip |
| **medium** | 600 to 1000 pt | two columns of compact forms, the reading order filled column by column; a chart may span two cards' height |
| **wide** | from 1000 pt | the 12-column grid of §4 with the sidebar |

A window wider than tall whose height is short (an unfolded folding phone,
a phone turned sideways, a split tablet screen) turns the bottom tab bar
into a side rail and moves the period strip into the top bar (the owner's
question of 2026-11-21). The class is chosen in CSS from the window's width
and height; **no device or user agent is ever detected**. A new device
falls into a class by its size. Type in the compact forms: text 15 to 17
pt, figures 22 to 30 pt, nothing under 12 pt, tap rows at least 44 pt; the
owner found board 06's type large, which is taken for a drawing effect and
checked on a real phone in the UAT, not fixed on the board.

### 7. The edit mode

„Bearbeiten“ switches the dashboard into its edit mode (board 03): each
widget has a handle, a size switch with the sizes its kind supports, and ×;
the catalogue opens beside the grid to add a widget; „Zurücksetzen“
discards the unsaved edit, „Fertig“ saves it as one write (§2). Every
action has a keyboard path (move with the arrow keys, size with the
switch's buttons, remove with Delete), announced to a screen reader. The
edit mode is available in the wide and medium classes; in the compact class
it offers reorder, size and remove, not placement on the grid. A template
has no edit mode; „Anpassen“ copies it first.

### 8. API and MCP

- `GET /api/v1/widgets`: the catalogue (§1).
- `GET /api/v1/dashboards` (the stored dashboards and the offered
  templates, each marked), `GET /api/v1/dashboards/:id`,
  `POST /api/v1/dashboards` (create, or copy a template by its key),
  `PUT /api/v1/dashboards/:id` (replace name and layout, with
  `lock_version`), `PATCH /api/v1/dashboards/:id` (rename, reposition),
  `DELETE /api/v1/dashboards/:id` (with `dry_run`, as the cascading deletes
  have: a dashboard deletes nothing else, and the dry run says so).
- MCP: `portfolixir.dashboards.list`, `portfolixir.dashboards.get` (the
  layout with each item's source route, so the agent can read what a widget
  shows), `portfolixir.dashboards.put` (create or replace) and
  `portfolixir.dashboards.delete`, within the companion's schema budget;
  the catalogue is part of `list`'s answer, not a fifth tool.
- **The agent composes, the operator looks** (I47): „stell mir ein
  Dashboard für kurzfristige Bewegungen zusammen“ is one `put`. A dashboard
  an agent wrote is journaled under its token's actor and is the operator's
  like any other.

### 9. Navigation

ADR-0022's areas give way to dashboards (its amendment of 2026-11-21, on
this PR): the menu lists the dashboards first, then „Entdecken“, then
„Pflege“. A screen whose sections are not yet widgets stays a page under
„Entdecken“ until its pass turns it into widgets; it then leaves the menu
and stays reachable as the full view of its widgets.

### 10. Not this record

- **Native apps and native widgets** (I53, step 3): the widget contract and
  the API are what they would read; building them is a plan's decision and
  a repository of its own.
- **Live updates** of a widget between reads: a widget reads when the page
  loads, when the period or scope changes, and when the operator returns to
  the tab, as the cards do today.
- **Free placement** beyond the grid: rejected (board 01), so a layout
  adapts to every width.
- **A new figure** for a widget: each needs its own record.

### 11. Security

The layout is input from the screen and from the API: bounded (§2), its
keys matched as strings, its `name` escaped wherever it is drawn, never
interpreted as HTML or as a route. A widget's `source` is the registry's,
never the layout's: a stored layout cannot make the server read an
arbitrary route. The dashboard routes take the API's bearer token like every
write.

### 12. The first slice (Sprint 31)

The dashboard page, the registry, the storage, the API and MCP, the period
selector with its pins, the edit mode, the three width classes and the
transitional menu; the widgets of today's Overview (Gesamtwert,
Datenqualität, Fällig, Abseits des Ziels, Tops und Flops, Bitcoin-Zyklus,
Verkaufsrückblick) and the four the owner named hidden or most read
(Wertentwicklung, Allokation und Drift, Snapshots, Crashes im Vergleich);
the template „Überblick“. The Overview's route `/` becomes the first
dashboard. Wealth, Securities, Cash flow, Tax, Risk, Predictions and News
stay pages under „Entdecken“ until their passes.

### 13. The asks, answered and deferred (ADR-0043)

| Ask | Answer |
|---|---|
| Navigation: dashboards as the menu, or beside today's areas | **Answered**: dashboards as the menu (board 02 A, the owner) |
| The period per widget, per dashboard or above all | **Answered**: above all, a widget may pin (§5; board 05 A, the owner) |
| Phone layout | **Answered**: compact forms, chosen by width (§6; board 06) |
| Where a layout is stored | **Answered**: on the server, journaled (§2), so it follows the operator and the agent can write it |
| Edit as an area or a mode (I47's open question) | **Answered**: a mode (§7) |
| Which templates ship | **Answered**: five, each offered once its kinds exist (§3) |
| One layout per device class | **Deferred**: one layout, adapted by width (§6); reopens if a compact order is wanted that differs from the wide one, filed as its own issue after the merge |
| The period stored on the server, so it follows across devices | **Deferred**: per browser, as the theme (§5); reopens on the owner's ask, filed after the merge |
| Native widgets and apps | **Deferred** to I53 step 3, its own plan decision (§10) |
| A data-quality hint for stored closes of 0 or below (#1473's companion) | **Deferred** to the Datenqualität widget's pass in Sprint 32, so the hint is drawn once, in the widget |

## Consequences

- The screens are rebuilt screen by screen, each pass boarded first and
  each turning one screen's sections into widgets; no screen is redesigned
  twice, because the widget is the unit from the first pass on.
- A new user-visible function lands as a widget kind with its compact form
  and its source read; "where does it go" is answered by the templates and
  the operator's own dashboards, not by a new menu entry.
- The coverage rule holds as written: the source read is the agent's, the
  widget the human's view of it.
- The docs' screenshots and the user documentation follow the passes (I36,
  I37, I52), after the screens settle.

## Choices and how to flip them

| Choice | Flip phrase |
|---|---|
| Dashboards are the menu (§9) | „Bereiche behalten“ (board 02 B) |
| One period above all, pins allowed (§5) | „Zeitraum je Widget“ (B) or „Zeitraum je Dashboard“ (C) |
| The period remembered per browser | „Zeitraum auf dem Server“ |
| The grid of fixed sizes (§4) | „Freie Anordnung“ (reopens §10) |
| Width classes at 600 and 1000 pt (§6) | the two numbers, named |
| Templates read-only, copied to change (§3) | „Vorlagen bearbeitbar“ |
| Edit in the compact class without placement (§7) | „Bearbeiten nur am großen Bildschirm“ |

## Amendment: the others make room, the tabs ship as dashboards, the periods are the operator's (2026-11-25, Sprint 32 planning; ideas I57 to I59, I61)

Adopted by the merge of the Sprint 32 planning PR. It answers the owner's
review of the first slice (2026-11-25): a resize that is refused with a
message far from the click („was muss ich machen, die löschen? Das ist doch
quatsch“), a „Gesamtwert“ at M that reads cluttered, a first dashboard that
does not look like the screens it replaces („das sieht scheiße aus. Total
unübersichtlich“), a „Neues Dashboard“ with nothing to choose from, and
periods too few and too fixed. The boards are
`design-language/mockups/ux-design-2026-11-25-sprint32/` 01 to 05.

1. **§7, the edit mode: the others make room** (I58; board 01 A). A resize,
   a move or an add always succeeds while the layout holds fewer than 40
   widgets and a place exists up to row 200. The widget acted on keeps the
   place it was given; every widget it would cover moves down to the first
   row below it, in reading order, and so on for every widget that one
   move covers; then every widget, in reading order, floats up as far as
   no other widget stops it. The arrangement is a pure function of the
   layout and the action, computed by the context
   (`Portfolixir.Dashboards`), so the screen, a test and an agent get the
   same answer. **Feedback stands at the widget acted on**, announced to a
   screen reader, with „Rückgängig“ for that one step (and Ctrl+Z);
   „Zurücksetzen“ still discards the whole edit. The two refusals left (the
   41st widget, no row left) stand there too. *Why:* the operator expects
   to tidy up after a change, not to delete something first; a message at
   the top of a long page answers a click the operator can no longer see.
   *Note of 2026-11-25 (Sprint 32, E1): the wording above and board 01 ②
   differ, and the board is built.* „Moves down to the first row below it“
   would put „Datenqualität“, „Fällig“ and „Abseits“ under the grown
   „Gesamtwert“; the board, signed with this amendment, moves them into the
   free cells beside it. `Portfolixir.Dashboards.Arrange` follows the board:
   a covered widget moves to the first free place after its own in reading
   order (on along its row, then the rows below), and so on; then the gaps
   close. Every other clause stands. *Why the board:* it is the picture the
   owner chose, and it leaves fewer widgets moved. Flipped by „nur nach
   unten schieben“.
2. **§2, the API stays strict.** A stored write is still refused with 422
   on an overlap and nothing is repaired silently; the edit mode sends a
   layout it has already arranged. An agent that wants the arrangement
   sends `arrange: "push"` with the item it changed on `PUT`, and the
   server applies rule 1 before it validates; without it, an overlap is
   still refused. *Why:* a write that moves what it was not asked to move
   would surprise an agent that composed a layout on purpose.
3. **§1, sizes: one more, and one rule** (I57, I58; boards 01 ④, 02 ③).
   - **„Zeile“** (`row`): the full width, as tall as its content. It is
     12 columns by 1 row in the stored grid, so validation, the
     arrangement of rule 1 and the API treat it as any item; it is drawn
     at its content's height, and every row after it starts below it. It
     is the size of a **section widget**: a widget that draws one section
     of today's screens as the screen draws it, from the read that section
     reads today (§1's one existing read). Its compact form is the narrow
     layout that section already has.
   - **The grid sizes are Apple's widget families** (WidgetKit; board 09,
     the owner's question of 2026-11-25): one square unit, every size a
     multiple of it, **every size of a fixed height**: **S** (small, 3
     columns × 2 rows, about 240 × 236 px at the wide class), **M** (medium,
     6 × 2), **L** (large, 6 × 4), **XL** (extra large, 12 × 4). A row is a
     fixed 7 rem; no row grows with its content, so a widget draws its own
     layout per size and shows what fits (the top rows, „Alle anzeigen“),
     as Apple asks of a widget. Stored layouts are read with S as S, W as M,
     M as L, T as L, L as XL, the rows doubled, and are arranged by rule 1
     on their next save. In the compact class two S stand side by side and
     M, L and XL take the full width, as on a phone's home screen; native
     widgets (I53) take the same families. *Why:* today's sizes follow the
     pattern only half (S is not square, L and T are no multiple of S, no
     size has a fixed height), which leaves empty columns, ragged rows and
     an S widget 593 px tall (boards 08, 09).
   - **Each size shows more of the same, never something else.** S one
     figure, M the figure with two or three companions, L the figure with
     its course, XL the figure, its course and a breakdown. A size that
     adds nothing readable is not offered. „Gesamtwert“ takes S, M and L
     by this rule (board 01 ④ draws them as S, W and M, today's names);
     Sprint 32 checks every registered kind against it.
4. **§2, a dashboard may hold a scope of its own** (I61; board 03 ②):
   an optional `view_id`, validated as an item's is, read before the
   address's scope and the default view, overridden by an item's own. A
   deleted view leaves it dangling as an item's does, read as the default
   and said in the top bar. A dashboard also records the `template_key` it
   was copied from, if any, which reads nothing and only answers „where
   did this come from“.
5. **§3, the starter dashboards and the gallery** (I57, I61; boards 02 A,
   03). The paragraph „A fresh instance stores nothing“ is replaced:
   - **Each template marked as a starter is stored once**, on the first
     start of the release that brings it, by a boot task under the system
     actor (`Actor.system_job/1`), journaled, and recorded in a seed table
     by its key, so a starter the operator deleted is never stored again.
     From then on it is a dashboard like any other: renamed, changed,
     reordered, deleted. An instance that already stores a dashboard counts
     „Überblick“ as seeded. A read still never writes.
   - The starters are today's screens: „Überblick“ and, as their passes
     land, „Bestände“, „Allokation & Ziele“, „Snapshots“, „Risiko“
     (Sprint 32), „Cashflow“, „Steuer“, „Prognosen“ (the next widget pass), each its
     screen's sections as section widgets in the screen's order.
   - **„Neues Dashboard“ opens a gallery**: „Leer“, the starters, then the
     themes, each with its grid in miniature and its widgets; a click asks
     for the name and, for a template that names one, a scope. The themes
     in Sprint 32 are „Krypto Lover“ and the template for falls (its name
     the owner's answer: „Buy The Dip“ or another; its two new kinds draw
     ADR-0058's windows, rankings and the stored closes, no new figure); „Performance“ and
     „Einkommen & Steuer“ follow with their widgets. A template is
     offered only when all its kinds exist, as before.
   - *Why:* the owner wants the screens kept as they are, as dashboards
     that can be changed piece by piece, and to start a new one from
     something; a starter shown but not stored (board 02 B) would need a
     second memory for „deleted“.
6. **§5, the periods** (I59; board 04 A).
   - **The vocabulary** is one module (`Portfolixir.Periods`), resolved
     against `Clock.today()` into the terms the reads already take (a
     fixed key or `{:range, from, to}`): rolling `1d 1w 1m 3m 6m 1y 3y 5y
     max`; calendar `mtd` (this month), `prev_month`, `qtd` (this quarter),
     `prev_quarter`, `q1` to `q4` of the current year (a quarter not yet
     begun is refused, not read as empty), `ytd`, `prev_year`, `year:YYYY`;
     and `saved:<id>`, a stored period by reference. Every route that takes
     `period=` through `PeriodParam` accepts the same keys; `from` and `to`
     keep their precedence.
   - **Saved periods are stored on the server**: a name (1 to 40
     characters, trimmed, no control characters), `from`, and `to` or
     „until today“; at most 50; journaled; read and written over
     `/api/v1/periods` and the MCP companion. A pin may name one by
     reference, so a change to the period reaches every widget pinned to
     it; a deleted one leaves the pin dangling, read as the top bar's
     period and said in the widget's footer, as a deleted view is.
   - **The quick choice** in the top bar is the operator's: up to six keys,
     stored on the server, defaulting to `1w mtd ytd 1y max`; the rest sits
     behind one button that opens the menu (rolling, calendar, year, own).
   - **The active period stays per browser** and in the address, as
     before; what follows across devices is the vocabulary the operator
     built. This answers #1482 („the period stored on the server“) in that
     shape.
   - A widget that lacks a calendar period translates it by its stated
     rule (tops and flops: `mtd` and `prev_month` to Monat, `qtd`,
     `prev_quarter` and `q1` to `q4` to Quartal, `prev_year` and
     `year:YYYY` to 1J) and says so, as §5 already orders.
7. **§9, Wealth leaves the menu** when all seven of its tabs are starters
   (the next widget pass); until then the tabs not yet passed stay pages under
   „Entdecken“. A section's write form does not move into its widget: the
   widget links to the page that holds it (ADR-0022's amendment of
   2026-11-21, point 3).
8. **The asks** (ADR-0043):

   | Ask | Answer |
   |---|---|
   | Refuse an overlap, push down, or push down and close the gaps | **Answered**: push down and close the gaps (1), the API strict unless asked (2) |
   | Where a refusal stands | **Answered**: at the widget (1) |
   | How a section of today's screens becomes a widget | **Answered**: a section widget in the size „Zeile“ (3) |
   | Do the sizes follow Apple's recommendations | **Answered**: they become Apple's families S, M, L, XL with fixed heights (3; board 09) |
   | Starters stored once, or shown until changed | **Answered**: stored once, with a seed record (5) |
   | Which periods, and in what menu | **Answered**: the vocabulary, the quick choice and the menu (6) |
   | The period on the server (#1482) | **Answered** in the shape of 6: own periods and the quick choice on the server, the active period per browser |
   | The name of the theme „Buy The Dip“ | **The owner's**: a shipped name that says „buy“ may read as advice (`AGENTS.md`, permanent non-goals). Recommended „Rücksetzer“; flipped by „Buy The Dip heißt Buy The Dip“ |
   | The monthly-return heatmap and the trading activity (I60) | **Deferred** to the next widget pass's planning PR: both are new figures (§10), each with its decision record (ADR-0063) |

**Choices and how to flip them** (added to the table above):

| Choice | Flip phrase |
|---|---|
| The others make room, gaps closed (1) | „Lücken stehen lassen“ (board 01 B) or „Überlappung verweigern“ |
| The API arranges only when asked (2) | „API ordnet immer“ |
| Starters stored once (5) | „Start-Dashboards erst beim Ändern speichern“ (board 02 B) |
| A quick choice and a menu (6) | „alle Tasten zeigen“ (board 04 B) |
| Apple's families with fixed heights (3) | „Größen wie bisher“ |
| The active period per browser (6) | „aktiver Zeitraum auf dem Server“ |
| „Rücksetzer“ (8) | „Buy The Dip heißt Buy The Dip“ |

## Amendment: the grid follows the dashboard's width, a phone shows one column, every edit control has an effect (2026-12-02, the owner's word)

The owner, from a folding phone, on 2026-12-02: folded, „zwei widgets
nebeneinander gequetscht“; unfolded, the dashboard drew two columns of
compact forms, the edit mode showed a handle that dragged nothing and a
size switch whose note said the others made room while nothing on the
page changed („Das widget ist nicht größer oder kleiner und bewegt hat
sich irgendwie auch nichts“). Measured on the review seed: unfolded with
the burger (820 px) the dashboard is 781 px wide, more than at a 1000 px
window beside the sidebar (732 px), where the grid has been drawn since
Sprint 31. The medium class of §6 drew no place and no size, and §7 still
offered both there.

1. **§6, the classes.** The grid is drawn once **the dashboard itself is
   720 px wide** (a CSS container query on the dashboard, never the
   window's width and never the device): an unfolded phone, an upright
   tablet, and from about 1000 px beside the sidebar. Narrower, from a
   600 px window, the two columns of compact forms stay; under 600 px the
   one column. On the **narrower grid** (a dashboard 720 to 900 px wide)
   the rows grow with their content from 7rem; from 900 px every row
   stays the fixed 7rem of the amendment of 2026-11-25, point 3. *Why:*
   the grid needs the dashboard's room, not the window's; the window's
   width ignored the sidebar on one side and the burger on the other. A
   tile up to a fifth narrower than at the desk wraps its names, and a
   fixed row cut its last line (measured at 834 px).
2. **Point 3 of the amendment of 2026-11-25, the compact class.** Under
   600 px **every size takes the full width**; two S no longer stand side
   by side. *Why:* half a phone's width squeezed an S (the owner's word
   above). The lone-S rule of the S32 closing act goes with it.
3. **§7, the edit mode.** Where the dashboard draws no grid (the compact
   and medium classes) it offers **up, down and ×**; no handle and no size
   switch, since neither changes anything those classes draw. On the grid
   it offers the handle (a pointer or a finger drags it), the sizes and ×,
   as before. *Why:* a control without a visible effect is what the owner
   found broken.
4. **On the grid a title wraps where its tile is too narrow** instead of
   being cut with an ellipsis, and „Crashes im Vergleich“ narrows its
   window column, so „Benchmark“ and „Erholt“ stay whole in a 324 px
   table. Both were cut at a 1000 px window already, unmeasured; the width
   walk now measures the grid at 760 and 834 px too.

5. **On the narrower grid an S draws its short form**, the one its
   compact class draws (one figure and a line, the rest behind its
   link), and cuts nothing with an ellipsis: what does not fit is left
   out. The owner, the same day, of the four S at the top unfolded:
   „zu schmal, für die information die sie darstellen sollen … wenn man
   widgets kleiner macht, dann muss man den inhalt auch verringern“. An
   S there is about 194 px wide, as narrow as an S beside another on a
   phone was, and it cut eight texts to „Ansic…“, „Nicht in …“ or a
   name's first word. „Gesamtwert“'s note says „Nicht alles in der
   Summe“ there, its sentence kept for a screen reader and the tooltip;
   „Abseits des Ziels“ keeps the count and its threshold, the plan and
   the tree behind ⓘ and its link. *Why:* §3's rule of the amendment of
   2026-11-25, „S one figure“, held at the desk's 240 px only by cutting;
   the short form already says what an S says at that width.

**Choices and how to flip them** (added):

| Choice | Flip phrase |
|---|---|
| The grid from 720 px of dashboard (1) | the number, named |
| Rows that grow under 900 px of dashboard (1) | „feste Zeilen überall“ |
| One column under 600 px (2) | „zwei S nebeneinander“ |
| No handle and no sizes off the grid (3) | „Größen auch am Telefon“ |
| The short form for an S on the narrower grid (5) | „S wie am Schreibtisch“ |

Not in this amendment: the navigation's three forms (the bar at the foot
under 600 px, the burger up to 900 px, the sidebar beyond, the rail on a
short-wide window), which the owner asked about the same day, and the
look of the dashboard before the widgets, which the owner prefers; each
is answered in its own conversation before anything is built.

## Amendment: one content per size, a row's lines shared, left out and never cut, a dashboard managed on the screen (2026-12-03, Sprint 34 planning; idea I63, #1567)

Adopted by the merge of the Sprint 34 planning PR. It writes down the
owner's pick on the I63 boards of the Sprint 33 planning PR
(`design-language/mockups/ux-design-2026-12-03-sprint33-i63/`, boards 01
to 05; no comment on #1574 before its merge, so the recommendations
stand, as that plan's D-9 said) and answers #1567 with board 01 A of
`design-language/mockups/ux-design-2026-12-03-sprint34/`. The owner, on
2026-12-03: „der viel geilere look kam daher, dass der content einfach
besser alligned war auf den cards. Jetzt auf den widgets ist alles
zusammen gebröselt“; „Das sollte mit im design bedacht werden welcher
content bei einem widget in size S oder size M oder size L drauf kommt“.

1. **§1, a size is one content at every width** (board 02). Point 3 of the
   amendment of 2026-11-25 („each size shows more of the same“) becomes a
   table per kind: which slots each size fills, written into `DESIGN.md`
   from the board's README, which is its source until then. The slots are
   ① the title line, ② the figure, ③ its line, ④ the companions or the
   course in miniature, ⑤ the course or a list, ⑥ the footer.
   - **S is the short form at every width**: a figure, its line, the
     miniature course or one companion, and one link. This generalises
     point 5 of the amendment of 2026-12-02 from the narrower grid to every
     width, so the width no longer decides what an S shows.
   - **Four kinds gain an M**: „Datenqualität“, „Fällig“, „Abseits des
     Ziels“ and „Tops und Flops“. Each takes the list that today's desk S
     crams in. „Snapshots“ M gains three companions, because today it only
     adds a name, and a size that adds nothing is not offered. No size is
     removed, so no stored item changes size.
   - **„Kennzahlen“** (`wealth_key_figures`) overlaps „Gesamtwert“ at S
     and M. This is recorded, not changed.
   - *Why:* the old Overview's strip was aligned because every cell filled
     the same three parts on three shared lines (board 01). The widgets
     drew whatever their width allowed, so the same S showed a list at the
     desk and a figure on the narrower grid.
2. **§4, the grid: a row's tiles share their lines** (board 03, variant
   A). Each 7rem unit row carries five named tracks: title, figure, line,
   companions, and a flexible rest. A grid tile is a CSS subgrid over the
   tracks of the rows it spans, so:
   - tiles that start on the same row share their title, figure and line;
   - tiles that end on the same row share their footer;
   - this holds when a title wraps, in Inter or DejaVu Sans, and with a
     warning line in a footer.

   A body that spans tracks does not size them (`contain: size`). On the
   narrower grid (a dashboard 720 to 900 px wide) a row still grows with
   its head, as the amendment of 2026-12-02 point 1 says. „Zeile“ is no
   subgrid and keeps its content's height. Under 720 px there is no grid,
   and each tile places its own slots in the same order. *Why not fixed
   offsets per tile (variant B):* they hold only while every slot keeps
   its planned height, and at 760 px one wrapped title breaks the row
   (board 03 ③).
3. **Left out, never cut** (board 05). Parts of a line and companions that
   do not fit wrap away whole. Whole slots and a table's columns drop by
   container query, in the order the content table names. Only a name (a
   security's, a view's, a dashboard's) may end in „…“; a figure, a title,
   a link or a footer never does. The browser walk measures it at 1200,
   834, 760 and 393 px, in Inter and in DejaVu Sans:
   - equal lines (±1 px) across a row;
   - no cut end;
   - every slot whole or gone.

   *Why:* „Nicht in der Summe: 3 V…“ and „5 bei ±5 pp od…“ stood half
   there on the shipped Overview (board 01).
4. **§3, the template „Überblick“** (board 04): „Gesamtwert“ becomes M,
   with „Datenqualität“ S and „Abseits des Ziels“ S beside it in the first
   row; „Fällig“ and „Snapshots“ become M, so no cell stays empty.
   - **A stored copy is not migrated.** The starter the boot stored is
     the operator's dashboard (the amendment of 2026-11-25, point 5); the
     gallery gives a new one in the new layout.
   - „Rücksetzer“ keeps its layout.
5. **§7, the edit mode renames and deletes** (#1567; board 01 A of
   `ux-design-2026-12-03-sprint34/`).
   - **Renaming:** on a stored dashboard the edit bar carries a „Name“
     field, prefilled with the stored name. „Fertig“ stores the name and
     the layout in one write, with the lock_version the edit read
     (`Dashboards.replace_dashboard/3`). „Zurücksetzen“ discards both. The
     name's rules are the API's (1 to 60 characters, trimmed, no control
     characters), and a refused name is said at the field while nothing is
     stored.
   - **Deleting:** „Dashboard löschen …“ is the bar's last button, in the
     danger style. It opens the app's delete dialog
     (`PortfolixirWeb.DeletePreviewDialog`), which reads the dry run
     `DELETE …?dry_run=true` answers with and deletes held to that answer.
     The dialog says that nothing else is removed and what stays. For a
     starter it also says that a deleted starter does not come back on its
     own and that „Neues Dashboard“ makes a new one from the gallery.
   - **After the delete** the page opens the menu's first dashboard, or
     the template „Überblick“ when none is left, as `/` already does.
   - A template has neither control.
   - *Why:* since Sprint 32 the boot stores four starters beside
     „Überblick“, and an operator who does not want one could remove it
     only over the API (Sprint 32 UAT, finding 1). One place with one
     „Fertig“ and one „Zurücksetzen“ keeps every change to a dashboard
     together; the switcher at the top stays a list of links (board 01 B).
6. **The API and MCP.** The catalogue (`GET /api/v1/widgets`, the
   companion's dashboards tool) lists the four kinds' new M. That is a
   contract entry. Nothing else in the API changes: rename and delete
   already exist there (§8). The content table is the screen's; an agent
   reads the same figures from the reads each widget names.
7. **The asks** (ADR-0043):

   | Ask | Answer |
   |---|---|
   | Which content each kind shows at S, M, L and XL | **Answered**: the content table (1), board 02 |
   | How a row's tiles line up | **Answered**: a subgrid over named tracks (2), board 03 A |
   | What happens to what does not fit | **Answered**: left out, never cut (3), board 05 |
   | Whether the operator's stored „Überblick“ is migrated | **Answered**: no (4) |
   | Where rename and delete stand on the screen (#1567) | **Answered**: in the edit bar (5), board 01 A |
   | „Kennzahlen“ S and M overlapping „Gesamtwert“ | **Deferred** to the next widget pass: removing a size from a kind needs a migration of stored items, which this amendment avoids |
   | The XL content of the L and XL kinds beyond the slots (Gesamtwert L's axis, Wertentwicklung L's companions, Tops und Flops L's switch, Beitrag je Position XL's two columns, the longer lists of Abstand zum Hoch and Erholer nach Crashes at XL, Bitcoin-Zyklus XL's chart in the tile's size) | **Deferred** to the next widget pass (the Sprint 34 plan, D-2): those tiles take the shared lines of (2) and the rule of (3) now, and their fuller L and XL contents come with that pass |

**Choices and how to flip them** (added):

| Choice | Flip phrase |
|---|---|
| A subgrid over named tracks (2) | „feste Abstände“ (board 03 B) |
| The miniature course in an S (1) | „kein Verlauf in S“ |
| The stored „Überblick“ not migrated (4) | „Überblick-Kopie umstellen“ |
| The template „Überblick“'s new layout (4) | „Überblick-Raster wie bisher“ |
| Rename and delete in the edit bar (5) | „Umbenennen im Menü oben“ (board 01 B) |

## Amendment: one chart language, the large tiles filled, a size at every width (2026-12-08, Sprint 38 planning; ideas I64 and I65, #1579)

Adopted by the merge of the Sprint 38 planning PR. It answers the first
of the two asks the amendment of 2026-12-03 deferred (the fuller L and XL
contents, #1579) and two things the owner said on 2026-12-08:

- of the widgets: „die Designs aktuell inkonsistent und die Charts
  könnten hübscher sein und vor allem weniger unterschiedlich, mal ist es
  ein Strich in weiß, mal eine einfarbige Fläche, mal die
  Typen/Allokationen mit kräftigen Farben ohne Transparenz“;
- of a folding phone: the large widgets look small on the front display,
  take the full width unfolded and wide, and are small again unfolded and
  upright; „Kann man das überhaupt sauber auf allen supporten oder
  sollten wir das lieber auf iOS native App schieben?“

The owner asked the planning session to look at every kind's large sizes
itself. What it found is on board 01 of
`design-language/mockups/ux-design-2026-12-08-sprint38/`; boards 02 to 04
carry the choices, and the set's README the reasons at length.

1. **§1, one chart language** (board 02, variant A). Every plot a widget
   draws, at any size and as „Zeile“, follows eight rules:
   1. **A course** is one line in the accent colour, 2 px, over an area
      that fades from 24 % at the line to nothing at the plot's foot,
      with a dot on its last value. An S's miniature is the same drawing
      at 1.5 px, without an axis and without the dot.
   2. **Parts of a whole** (categories over time, the allocation's
      ring): a large area is a wash of the part's colour at one strength, 45 %, and its
      upper or outer edge is the full colour. A small mark (a share bar,
      a legend's swatch) carries the full colour. A colour never stands
      alone for a name: every area has its row in a legend.
   3. **A marked span of time** (a crash window, an analog band) is a
      wash, never an opaque block: 12 %, a running one 20 %, with an
      edge at its start and its end. Its name stands on the plot only
      where it fits whole and crosses no rule; a line under the plot
      names every span. What is estimated is dashed, and nothing else
      is.
   4. **Horizontal hairlines at round values**, solid. Their values
      stand outside the plot, never on a line or an area.
   5. **Type in a plot** is the interface's type at 12 px with tabular
      figures, in a text colour: nothing under 12 px, no monospace, no
      text in a line's colour.
   6. **A signed bar** is 6 px high on a track with one zero mark, drawn
      from zero, its free end round. The gain and loss colours belong to
      figures and to these bars, never to a course.
   7. **One role, one token.** The course, its area, a part's wash, a
      span's wash and the track each have a named colour token
      (`--chart-series` and its siblings). A rule that draws a plot
      names a token, never a literal colour or opacity.
   8. **A plot fills its slot, and its type never scales.** It is drawn
      at its tile's size, not at a fixed size and stretched.

   *Why:* measured on the shipped tiles, the fill opacities ran from
   0.04 to 0.8 and the course lines from 1.2 to 2.2 px; the value course
   was a line without an area, the crash chart a line in the text colour
   on opaque blocks, the categories opaque areas, and the page sections
   already a line over a faint area. One idiom per job is what makes
   them read as one product.
   *Why the accent colour and not the period's sign (variant B):* a
   whole dashboard would change colour when a period falls below zero,
   one tile would read red at one month and green at one year, and red
   is already the crash windows' colour.
   *Why a wash with a full-colour edge:* the eight category colours pass
   a colour-distance check at full strength on both surfaces, and fail
   it as a flat wash at 65, 55 and 45 % (blue and teal come too close).
   The edge carries the identity; the area is a wash. The numbers are in
   the boards' README.
   **Not this point:** the colours' values (idea I48 changes them, and
   rule 7 is what lets it), the security page's price chart and the
   cycle page (idea I51), and a pointer's tooltip on a tile's plot. A
   tile's plot stays a picture with an accessible name, its values
   behind the tile's link and in the API. **A clash this point does not
   resolve:** the accent is the operator's choice of three, and with
   teal or coral a course takes a colour that also means gain or loss.
   That is the accent choice's own clash and I48's to resolve; rule 7
   confines it to one token.
2. **§1, the content table's L and XL** (board 03). The table of the
   amendment of 2026-12-03 keeps its S and M and changes these cells;
   `DESIGN.md` takes each over when its sprint builds it (Sprint 38 the
   tiles with a plot and those of the template „Überblick“, Sprint 39
   the rest; the Sprint 38 plan, D-2). Every figure is the kind's own
   read (Ladder); no tile computes a new one.

   | Kind | Size | Figure · line | Companions | Body |
   |---|---|---|---|---|
   | Gesamtwert | L | the total · the period's TTWROR | the M's three | the value's course with its axis, filling the body |
   | Wertentwicklung | L | the TTWROR · its period | the IRR, the net inflows, the end value | **the return's course in percent, from zero** |
   | Wertentwicklung | XL | none · the level and the TTWROR | — | the bands at the tile's full height; the legend as a table, the basis under it |
   | Allokation und Drift | L | — | — | actual and target as two share bars; the top level's table; the largest drifts one level down as rows; a one-line note |
   | Tops und Flops | L | — | — | the head keeps its switch „Kursrendite · Beitrag“; as many a half as fit whole (seven), and one line for what is left out |
   | Beitrag je Position | L | the period's result · its basis | — | as many contributions as fit whole (six) |
   | Crashes im Vergleich | L | the benchmark's fall in the newest window · the benchmark and the window | the windows, the lowest in the depot, how many recovered | the table, a name and its dates on a line each |
   | Crash-Chart | L · XL | the last close · the benchmark and its date | the first, lowest and highest close; at XL also the windows in the period | the course with its axis and washed windows, and the windows' legend |
   | Bitcoin-Zyklus | L | the day in the cycle · the security and the halving | the two bands, each with both ends, its window and its n | the cycle in miniature |
   | Bitcoin-Zyklus | XL | as L, and the last close on the line | — | the bands at the left; the cycle at the tile's size |
   | Abstand zum Hoch | L | — | — | each name on one line, the distance with a bar, as many rows as fit whole (nine) |
   | Erholer nach Crashes | L · XL | — | — | a column per window that has an answer, sharing the full width; up to seven a window, three where an L holds three windows |
   | Kennzahlen des Portfolios | M | the volatility · its basis | the maximum drawdown, the risk-adjusted return | — |

   - **Two tiles no longer draw one picture**: „Gesamtwert“ L keeps the
     value's course and „Wertentwicklung“ L draws the return's.
   - **„Gesamtwert“ L says its note in brief**, as its S and M do; the
     whole note stays in the tooltip, for a screen reader and behind
     „In Vermögen →“. This replaces the content table's cell for its
     footer, „the whole note with its names“ (`DESIGN.md`, the amendment
     of 2026-12-03). *Why:* the note took a third of the tile and
     pressed the course into a strip.
   - **A list in a large tile shows as many rows as fit whole**, where a
     size named a count before. The counts in the table are what fits a
     462 × 448 px tile in Inter; the build takes the smaller of Inter's
     and DejaVu Sans's.
   - **„Bitcoin-Zyklus“ draws its own small picture** at L and XL: the
     closes since the last halving on a logarithmic axis, the halvings
     as rules and the two analog bands, each a window in time by a range
     in price, with both ends and its n in the tile (ADR-0060). XL no
     longer embeds the page's chart, which keeps its rework for idea
     I51.
   - Unchanged: „Verkaufsrückblick“ L, „Datenqualität“ L, „Abseits des
     Ziels“ L, „Beitrag je Position“ XL and „Abstand zum Hoch“ XL.
3. **§6, a size is one content in every width class** (board 04,
   variant A). **To be built by Sprint 39**; until then the classes of
   the amendment of 2026-12-02 and their compact forms stand.
   - **The size decides the content, the width only the arrangement.**
     An XL shows its chart and its legend in every class: side by side
     where there is room, one under the other where there is not. A
     kind's separate compact form goes.
   - **Under a 600 px window: one column**, each tile as high as its
     content, in the dashboard's reading order.
   - **From a 600 px window to a 720 px dashboard: a grid of two
     units.** An S is one unit wide; an M, an L and an XL are two. The
     reading order stays, and rows grow with their content.
   - **From a 720 px dashboard: the 12-column grid**, as the amendments
     of 2026-12-02 and 2026-12-03 left it.
   - **§7:** the size switch is offered in every class, since a size has
     an effect in each. A handle drags on the 12-column grid only; the
     other classes keep up and down.
   - **§6's type scale for the narrowest class stays** (text 15 to 17
     pt): it is a step of the type tokens, not another content.
   - So a tile is designed for a range of widths: S 180 to 360 px, M and
     L 288 to 720 px, XL from 288 px to the dashboard's width. **Each L
     and XL of point 2 is laid out by its tile's own width from the
     start** (a container query on the tile), so the change of classes
     does not redraw a tile Sprint 38 built.
   - **One stored layout stays** (#1481): the two narrower classes read
     it in its reading order. A second, phone-only order is not stored;
     a dashboard made for the phone gives another arrangement.

   *Why:* measured on the review seed, a window of 700 px drew two
   columns of compact forms and one of 393 px a single column, and in
   both the stored size counted for nothing: an XL „Wertentwicklung nach
   Kategorien“ drew a miniature line without its categories. A folding
   phone therefore shows three different contents as it is folded and
   turned. That follows from two rules of this record (a size does not
   count off the grid; a middle class of two free columns), not from the
   device.
   *Why not keep the compact forms (variant B):* two designs per kind,
   each new kind needs both, the size switch stays without an effect on
   a phone, and turning the device changes the content.
4. **§10, native apps: still not this record, and not now** (board 04,
   variant C). The display formats are answered in the browser by
   point 3. A native app would need the same table per size first, is a
   second codebase with its own repository, release and sign-in beside a
   web interface that stays, and shows no more on a narrow display than
   its width allows. *What reopens it:* something a phone needs that a
   browser cannot give, such as a widget on the home screen, a
   notification or work without a connection (idea I53, whose row says
   the same).
5. **§8, the API and MCP: nothing changes.** No kind, no size and no
   figure is added, so the catalogue and every read stay as they are.
   „Erholer nach Crashes“ asks its existing ranking for seven rows where
   it asked for five.
6. **The asks** (ADR-0043):

   | Ask | Answer |
   |---|---|
   | How a widget's plots are drawn | **Answered**: the chart language (1), board 02 A |
   | What each kind shows at L and XL (#1579, ask 1) | **Answered**: the table (2), board 03 |
   | How a dashboard behaves across display formats | **Answered**: a size is one content in every class (3), board 04 A; built by Sprint 39 |
   | Whether the widgets move to a native app | **Answered**: not now (4) |
   | One layout per device class (#1481) | **Answered**: one layout, read in its order (3) |
   | „Kennzahlen“ S and M overlapping „Gesamtwert“ (#1579, ask 2) | **Deferred** to the pass that adds widgets (I60): removing a size needs a migration of stored items |
   | A tooltip on a tile's plot | **Deferred**, recorded in idea I64's row: no tile has one today, and the page a tile links to has |
   | The chart language on the security page's chart and the cycle page | **Deferred** to their own passes (ideas I48 and I51) |

**Choices and how to flip them** (added):

| Choice | Flip phrase |
|---|---|
| A course in the accent colour (1) | „Verlauf nach Vorzeichen färben“ (board 02 B) |
| A part's wash at 45 % with a full-colour edge (1) | „Kategorien kräftig wie heute“, or „Kategorien zarter, 25 %“ |
| „Wertentwicklung“ L draws the return's course (2) | „Wertentwicklung L als Wertverlauf“ |
| „Gesamtwert“ L's note in brief (2) | „Gesamtwert L mit ganzem Hinweis“ |
| „Bitcoin-Zyklus“ L with a picture (2) | „Bitcoin-Zyklus L ohne Bild“ |
| A size is one content in every class (3) | „Kompaktformen behalten“ (board 04 B) |
| One stored layout (3, #1481) | „eigene Reihenfolge am Telefon“ |
| No native app now (4) | „Native App zuerst“ (board 04 C) |

## Amendment: how a size arranges itself in the narrow classes (2026-12-10, Sprint 39 planning; idea I65, #1594)

Adopted by the merge of the Sprint 39 planning PR. The amendment of
2026-12-08, point 3, decided that a size is one content in every width
class and left the build to Sprint 39. It said what the classes are, not
how a large tile arranges itself at 288 to 440 px. The planning session
tried the decision on the running app: a stylesheet that draws the grid's
form in the two narrow classes, on the review seed, at 360, 393 and
700 px. Board 01 of
`design-language/mockups/ux-design-2026-12-10-sprint39/` carries the
photographs and the measurement, board 02 the rules below, drawn.

*What the trial measured:* of 39 sized tiles (every kind in every size),
28 stand whole inside their tile at 393 px and 36 at 700 px, among them
every S and M and what Sprint 38 laid out by its tile's own width. Eleven
do not: a course has no height where its tile has none, a switch that
works on the grid alone draws both its bodies, a table is cut after its
first column, and halves side by side squeeze their names to four
letters.

These points make point 3 precise. They change none of it.

1. **§1, a list's count belongs to its size, in every class** (board 02,
   rule 1, variant A). A list shows on a phone the rows it shows on the
   grid: „Tops und Flops“ L seven and seven, one half under the other.
   Board 04 of 2026-12-08 sketched three and three in a margin note; that
   note is withdrawn.
   *Why:* a count that follows the width is a content that follows the
   width, which is what point 3 removes; a folding phone would again show
   another content when it is opened. A tile stored as large is large on
   a phone too.
2. **§1 and the chart language's rule 8, a plot's height off the grid.**
   On the 12-column grid a plot fills its tile's fixed height. Where a
   tile is as high as its content, the plot of an L or an XL is 56 % of
   its tile's width high, at least 160 px and at most 280 px. An S's and
   an M's miniature keep their height.
   *Why:* „fills its slot“ has no meaning where the slot has no height;
   the trial drew an axis and no course.
3. **§1, a table in a tile under 440 px is rows**: the name on one line,
   the leading figure beside it, the other figures on a second line. No
   column a size shows on the grid is dropped in another class.
   *Why:* „Crashes im Vergleich“ L already does so (Sprint 38), and
   „Allokation und Drift“ L drops its amount column under that width,
   which is a content that follows the width.
4. **§1, what stands side by side stands one under the other under a
   tile width of 440 px**, in the order it is read: two halves, a column
   per window, a plot beside its legend, the bands beside the cycle. A
   switch a kind keeps („Kursrendite · Beitrag“, „Im Depot · Katalog“)
   chooses one body in every class.
5. **§6, the grid of two units: an S with no S beside it takes both
   units.** Two S that follow one another in the reading order share a
   row; one alone would leave a hole. The reading order stays in every
   case. The pairing is computed from the stored layout's order, not read
   from the device.
6. **§6, both narrow classes keep the phone's step of the type tokens**
   (text 15 to 17 px, figures 22 to 30 px, nothing under 12 px, targets
   of 44 px), now on a tile's one form.
7. **Point 3 is for the sizes S, M, L and XL.** A section („Zeile“,
   „ganze Breite“) has no size that decides its content, and its narrow
   form is its table as a list. The trial drew four of the six sections
   of „Bestände“ past their tile's edge in the grid's form, so a section
   keeps its narrow form until the pass that adds widgets (idea I60)
   reworks the sections.
8. **§8, the API and MCP: nothing changes.** A width class is not stored
   and no payload names one.
9. **The asks** (ADR-0043):

   | Ask | Answer |
   |---|---|
   | How many rows a list shows off the grid | **Answered**: its size's count (1), board 02 A |
   | How high a plot is off the grid | **Answered**: 56 % of the tile's width, 160 to 280 px (2) |
   | What a table and two halves do under 440 px | **Answered**: rows, and one under the other (3, 4) |
   | A lone S on the grid of two units | **Answered**: both units (5) |
   | The sections' narrow forms | **Deferred** to the pass that adds widgets (I60), filed as an issue after the merge (the Sprint 39 plan, D-9): a section's content is not a size's |
   | The compact type on a real phone (Sprint 31's carry-forward 1) | **Deferred** to the owner's look at the sprint PR's first slice; no session can hold a phone |

**Choices and how to flip them** (added):

| Choice | Flip phrase |
|---|---|
| A list's count is its size's in every class (1) | „am Telefon kürzen“ (board 02 B) |
| A plot 56 % of its tile's width high (2) | „Diagramm flacher“, or „Diagramm höher“ |
| A lone S takes both units (5) | „Lücke lassen“ |
| The sections keep their narrow forms for now (7) | „Sektionen gleich mit“ (the sprint is then cut in two) |

## Amendment: a section is one content in every width class, and two more tabs ship as starters (2026-12-13, Sprint 41 planning; #1598, idea I57)

Adopted by the merge of the Sprint 41 planning PR. The amendment of
2026-12-10, point 7, left the sections („Zeile“, „ganze Breite“) out of
the rule that a size is one content in every width class and deferred
their narrow form (#1598). The planning session measured the sixteen
sections of the five starters on `main` at 393 and 1200 px: four show
less on a phone than at the desk („Beitrag je Position“ five of its rows
and none of its columns, „Größte Einzelpositionen“ three of five columns,
„Eigene Regeln“ three of four, „Kennzahlen“ its value bridge without
the result),
four scroll a table sideways inside their tile, and eight are one
content already, „Crashes“ with its table as rows. Board 01 of
`design-language/mockups/ux-design-2026-12-13-sprint41/` carries the
measurement and the photographs, board 02 the rule below, board 03 the
two starters.

1. **Point 7 of 2026-12-10 is replaced: a section is one content in
   every width class** (board 02, variant A). Under a 720 px dashboard a
   section draws the content it draws on the grid, arranged by points 2
   to 4 of 2026-12-10: a table in a tile under 440 px is rows (the name
   and its leading figure, or its status mark, on one line; the other
   columns as pairs on the second); a list shows the rows it shows on
   the grid, and „Alle n anzeigen“ acts the same in every class; „Daten
   als Tabelle“ is rows as well once it is opened; a section's switches
   wrap under its title, and a switch chooses one body; a plot takes
   point 2's height. No column, row or figure a section shows on the
   grid is left out in another class, and nothing in a tile scrolls
   sideways. A section draws no compact form.
   *Why:* with a short form the same dashboard shows other figures on a
   phone than at the desk, and a folding phone changes its content when
   it is opened, which the amendment of 2026-12-08 removed for the
   sizes; a section's content not being a size's does not make it
   right there. „Crashes“ already draws its table as rows.
2. **§3 and point 5 of 2026-11-25, two more starters** (board 03):
   - **„Steuern“** (`taxes`): „Steuerfreier Verkaufsspielraum“
     (`tax_budget`, the read `GET /api/v1/tax/trim_budget`) and
     „Erfasste Abrechnungen“ (`tax_statements`,
     `GET /api/v1/tax/statement_snapshots`), each a „Zeile“, in the
     tab's order. The stored allowance orders, which the page lists
     under its statements, stay on the page; the widget links to them. The tax year and the tax subject are each widget's own
     switches, as on the page, not stored, starting where the page
     starts (variant A); a tax widget takes no period and no view
     (`period: none`, `scope: none`), and its footer names the year and
     the subject. The two entry forms stay on `/tax`; the widget links
     „Abrechnung erfassen →“ and „Freistellungsauftrag hinterlegen →“ to
     the page with that form open, and editing and deleting a statement
     stay there too (ADR-0022's amendment of 2026-11-21, point 3).
     *Why A:* a tax year is the year of a bank's statement, issued after
     the year ends; read from the top bar's period, the default „1J“ on
     13.12.2026 ends in a year with no statement yet, and the widgets
     would open empty. A tax year is not a return's window.
   - **„Prognosen“** (`predictions`): „Kalibrierung“
     (`prediction_calibration`, `GET /api/v1/predictions/calibration`)
     and „Alle Prognosen“ (`prediction_list`, `GET /api/v1/predictions`),
     each a „Zeile“. The page's filters stand in the widget that reads
     them (author and model in „Kalibrierung“, the status in „Alle
     Prognosen“), not stored. Both take no period and no view, as the
     page does (ADR-0055 §4); their footer says so. The read's
     `from`/`to` stays the agent's refinement.
     *Why two widgets:* §1, one widget is one registered read.
   - **The tab bar** links „Steuern“ and „Prognosen“ to their stored
     starters, as it links the four before them. „Cashflow“ stays a page
     until its pass (Sprint 42 by the plan's order), and with it
     „Vermögen“ stays under „Entdecken“ (point 7 of 2026-11-25).
3. **§8, the API and MCP.** The catalogue (`GET /api/v1/widgets` and its
   tool) lists the four kinds with their sources, period rule and scope;
   a layout may name them. No route and no payload changes: each kind
   draws a read the agent already has.
4. **The asks** (ADR-0043):

   | Ask | Answer |
   |---|---|
   | The sections' narrow forms (#1598) | **Answered**: one content, arranged by the rules of 2026-12-10 (1), board 02 A |
   | Where a tax widget's year comes from | **Answered**: its own switch, as the page (2), board 03 A |
   | One widget or two for „Prognosen“ | **Answered**: two, one read each (2) |
   | Whether the predictions widgets follow the top bar's period | **Answered**: no, as the page; the read's `from`/`to` stays the agent's (2) |
   | „Cashflow“ as a starter, and „Vermögen“ leaving the menu | **Deferred** to the Sprint 42 planning PR, with the heatmap and the trading activity (I60, ADR-0063): its four facets are four reads, and the theme „Einkommen & Steuer“ is drawn from them |

**Choices and how to flip them** (added):

| Choice | Flip phrase |
|---|---|
| A section is one content in every class (1) | „Kurzform behalten“ (board 02 B) |
| The tax year is the widget's own switch (2) | „Steuerjahr aus dem Zeitraum“ (board 03 B) |
| Two widgets for „Prognosen“ (2) | „Prognosen als ein Widget“ |

The flip phrase of 2026-12-10 for point 7, „Sektionen gleich mit“, is
spent: this amendment takes the sections.

### Additions of 2026-12-15, at the owner's word (the recut of the Sprint 41 plan; idea I67)

The owner said three things on 2026-12-15, after this amendment was
merged: the emoji on a pinned widget's mark does not fit the design; a
widget should stand for itself, with no „Ganze Ansicht →“ that leads to
another screen, and show more by taking its full size in place; and the
old pages are nearly obsolete, unless one holds a purpose a widget
cannot replace. Measured on `main` (`f4ce542`) on the review seed: 27
widgets stand on the five starters, 25 carry a link in their foot, and
20 of those lead to another screen's view of content a widget draws
(board 04 ① of `ux-design-2026-12-13-sprint41/`).

5. **§5: a pinned widget's mark is a drawn pin.** The mark keeps its
   accent and its words, and its glyph is a pin in the app's icon set
   (`AppShell.icon/1`), not the emoji 📌. *Why:* the emoji is drawn by
   the operating system's colour font, so it looks different on every
   machine, and it is the one glyph on a dashboard the app's stroke set
   does not draw.
6. **A widget's full size opens in place** (board 04, variant A; this
   replaces what §1's registry and §9 say of the size `full`).
   - Every kind has a **full form**, which the registry names: its
     „Zeile“ where it registers one, else its largest size. The
     catalogue (`GET /api/v1/widgets` and its tool) names it per kind in
     an added field. `full` is no longer „its own page“; a layout still
     refuses it for an item.
   - **„Vergrößern“** in the head of every item that is not a „Zeile“
     opens that item alone in the dashboard: over the grid's whole
     width, as high as its content, in its full form, under the
     dashboard's period and view. The address carries it, so back and a
     link reach it. Nothing is stored and nothing is journaled: a read
     still never writes, and the full size is a look, not a layout.
   - **A plot runs across the width and its table stands under it**, in
     the full size and in a section, in every width class. The plot is
     35 % of its width high, at least the height of point 2 of
     2026-12-10 and at most 480 px. The XL tile on the grid keeps its
     table beside its plot.
   *Why in place:* a look at more must not rebuild the dashboard, and on
   a phone, where every tile is as wide as the window, a larger size
   would show nothing more.
7. **A widget's foot leads to no other screen's view.** The links
   „Ganze Ansicht →“, „In Vermögen →“, „Alle Fenster →“, „Alle Trades →“
   and „Wertpapiere →“ go. A link stays where it leads to what a widget
   cannot do, a form or a worklist, and is named for what is done there
   („Ziele bearbeiten →“, „Regeln bearbeiten →“, „Neuer Snapshot →“,
   „Vergleichen →“, „Wertpapiere prüfen →“); each is registered with its
   reason. A row keeps its link to its security. *Why:* §1 makes a
   widget one read, and a read never writes, so a form is the one thing
   a page holds that a widget cannot.
8. **§9's last sentence is replaced.** A screen whose sections are
   widgets „stays reachable as the full view of its widgets“ no longer:
   a widget's full view is its own full size (6). Such a screen stays
   for what no widget draws, reached through the links of point 7 and,
   until its pass, through the menu. **No page goes by this addition.**
   Which page holds nothing more, and where its forms live once it
   goes, is listed per page on the Sprint 42 planning PR before one
   goes (I67's second half).
9. **The starters „Steuern“ and „Prognosen“ (point 2) are built in
   Sprint 42**, with „Cashflow“, not in Sprint 41: their four kinds are
   then built without a foot's link and with their full form. The
   heatmap and the trading activity (I60, ADR-0063) follow in Sprint 43.

| Ask | Answer |
|---|---|
| The emoji on the pinned mark | **Answered**: a drawn pin (5) |
| A widget that stands for itself, its full size in place (I67) | **Answered**: (6) and (7), board 04 A |
| The old pages as obsolete (I67) | **Deferred** to the Sprint 42 planning PR: the list per page comes first (8) |

| Choice | Flip phrase |
|---|---|
| A drawn pin on the pinned mark (5) | „ohne Symbol“ (no glyph; the accent and the tooltip mark the pin) |
| „Vergrößern“ opens the full size in place (6) | „ohne Vergrößern“ (board 04 B: the link goes with nothing in its place) |
| The XL tile keeps its table beside its plot (6) | „XL auch“ |
| „Steuern“ and „Prognosen“ in Sprint 42 (9) | „beides“ (they stay in Sprint 41, as a second stacked PR) |

## Amendment: the pages listed, a form on its page, „Cashflow“ a sprint later (2026-12-17, Sprint 42 planning; idea I67, #1611)

Adopted by the merge of the Sprint 42 planning PR. Point 8 of 2026-12-15
asked for a list, per page, of what it holds that no widget draws, before
one goes. The planning session read the seven tabs of „Vermögen“ on
`main` (`6f1242a`, Sprint 41 merged) and opened each on the review seed
at 393 and 1200 px. Board 01 of
`design-language/mockups/ux-design-2026-12-17-sprint42/` draws points 3
and 4.

1. **The list.** A page holds three things a widget does not: a form or
   another write, a remedy (a button that fetches and stores exchange
   rates), and an address that carries a state, so that a link opens it.

   | Page | Its sections | What it holds that no widget draws | So |
   |---|---|---|---|
   | `/portfolio`, „Bestände“ | six, each a widget kind; three the page still draws with its own markup (the key figures, „Performance“, the contribution table) | the remedy „Wechselkurse synchronisieren“, the view switcher's „Als Standard festlegen“ and the dismissal of the one-time migration notice; its address carries the period, the chart's level, tree and category, the benchmark and the view | goes, once each has a place and the address an answer |
   | `/portfolio?tab=allocation` | two, both widget kinds | no write: targets are edited on the classification's page; its address carries the classification, the mode and the drift threshold | goes with „Bestände“, one page in the code |
   | `/snapshots` | two, both widget kinds | the form „Neuer Snapshot“ and a snapshot's deletion; `snapshot` in its address | stays, as the form's page |
   | `/risk` | six, all widget kinds | the rule dialog (create, a new version, rename, retire, delete), the crash benchmark, the crash windows (name, add, edit, delete); `crash`, `crash_list` and `crash_universe` in its address | stays, as the forms' page |
   | `/tax` | two, widget kinds with Sprint 42 | the statement form (record, correct, delete), the allowance order (store, delete) and the list of stored orders; `holder` and `year` in its address | stays, as the forms' page |
   | `/predictions` | two, widget kinds with Sprint 42 | no write; `author`, `model` and `status` in its address, a link the handbook documents | goes, once its address has an answer |
   | `/cashflow` | eight in four facets, over five reads; none is a widget kind (`sale_review` draws the newest five trades of one of them) | the remedy „Historische Wechselkurse nachladen“ in its four exclusion notes; `tab` and the chooser of „Nach dem Verkauf“ in its address | goes after Sprint 43, once the remedy has a place and the address an answer |

   The suite opens these pages from 76, 15, 25, 14, 6 and 29 test files
   (`/portfolio` with both tabs first, then in the table's order); a file
   may open several.
2. **A page goes when it holds none of the three**: each section is a
   widget, each write has its place, and its address has an answer. No
   page does today, and **none goes with Sprint 42**. A page with a form
   stays, as that form's page (3). `/predictions` holds no write once
   its sections are widgets, and stays all the same: its filters are in
   its address, the handbook documents the link
   (`/predictions?author=agent&model=…`), and a widget's switch is
   neither stored nor in a dashboard's address (point 2 of 2026-12-13),
   so the link would open the report unfiltered.
3. **A form lives on its page, and a widget's link opens it** (board
   01 ②). ADR-0022's amendment of 2026-11-21, point 3, stands: a
   dashboard is a reading screen and holds no form. The address names
   the form, from a closed list: `/tax?form=statement`,
   `/tax?form=order` and `/snapshots?form=new` open the page with that
   form open and in view; opening writes nothing. „Ziele bearbeiten →“
   leads to the plan's editor on the classification's page, for the tree
   and the view the widget measures: Wealth's allocation tab, where
   point 7 of 2026-12-15 sent it, holds no target form. „Regeln
   bearbeiten →“ and „Vergleichen →“ arrive today and stay: the own
   rules stand first on Risk, with „Regel anlegen“ 179 px down at
   393 px, and the comparison is the first section of Snapshots.
   „Erfasste Abrechnungen“ carries a link in its foot to the page for
   its subject and year, where a statement is corrected and deleted and
   the stored orders are listed.
   *Why on the page:* a widget is one read (§1), and a form over a
   dashboard would make a reading screen write, which needs a decision
   of its own.
4. **Point 2 of 2026-12-13: „Alle Prognosen“ carries the three filters
   its read takes** (board 01 ①): the status, the author and the model,
   each the widget's own and not stored, as „Kalibrierung“ carries
   author and model. *Why:* the page filters both sections with one bar
   above them; a widget stands for itself (points 6 and 7 of
   2026-12-15), and with the status alone the list could not be
   narrowed to an author as the page's can.
5. **Point 9 of 2026-12-15 is replaced: „Steuern“ and „Prognosen“ are
   built in Sprint 42, „Cashflow“ in Sprint 43**, and with „Cashflow“
   „Vermögen“ leaves the menu (#1611). *Why:* counted by its lenses, as
   the sprint workflow asks since this PR, the three tabs together come
   to about 48 commits against the rule's about 40. And „Cashflow“ is
   larger than #1611 says: five reads, not four („Nach dem Verkauf“ is
   its own read, and `sale_review` draws only the newest five trades of
   the realized read), eight sections, and a matrix of years by months in
   four of them. On the review seed each of the four scrolls sideways in
   its box at 393 px, and „Ein- und Auszahlungen je Periode“ at 1200 px
   too (1,000 px of table in 922 px); „Je Position“, a table of eight
   columns, scrolls at both. A section may not (point 1 of 2026-12-13),
   so the matrix needs its board, which the Sprint 43 planning PR draws.
6. **§8, the API and MCP.** Nothing beyond point 3 of 2026-12-13: the
   catalogue lists the four kinds and the two templates. No route and no
   payload changes.
7. **The asks** (ADR-0043):

   | Ask | Answer |
   |---|---|
   | The list per page (I67's second half; point 8 of 2026-12-15) | **Answered**: (1) |
   | Where a form lives once its page's sections are widgets | **Answered**: on its page, opened by its address (3), board 01 ② |
   | Which page goes | **Answered** by the rule (2): none with Sprint 42 |
   | What a gone page's address answers, and whether a widget's switch can be named in a dashboard's address | **Deferred** to the planning PR of the sprint that removes the first page (Sprint 44 by the plan's order); filed as one issue after the merge, with the two asks below |
   | Where the exchange-rate remedies and the default view live once „Vermögen“ and „Cashflow“ are gone | **Deferred**, the same issue |
   | What a form's page sheds once its other sections are widgets | **Deferred**, the same issue; boarded before it is built |
   | „Cashflow“ as a starter, and „Vermögen“ leaving the menu (#1611) | **Deferred** once more, to the Sprint 43 planning PR (5); the Sprint 42 plan carries the measurement |

**Choices and how to flip them** (added):

| Choice | Flip phrase |
|---|---|
| A form stays on its page, opened by its address (3) | „Formulare im Dashboard“ (a form opens over the dashboard; it needs a decision of its own and a plan) |
| „Alle Prognosen“ with status, author and model (4) | „Liste nur mit Status“ (board 03 of 2026-12-13 as drawn) |
| „Cashflow“ in Sprint 43 (5) | „alle drei“ (it stays in Sprint 42 as a second stacked PR, after a recut of the plan with its board) |
| No page goes before its address has an answer (2) | „Prognosen-Seite weg“ (`/predictions` answers with the dashboard from Sprint 42 on, its filters dropped) |

The flip phrase of 2026-12-15 for point 9, „beides“, is spent.
