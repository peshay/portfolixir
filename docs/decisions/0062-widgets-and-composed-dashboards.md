---
layout: docs
title: "ADR-0062: Every function a widget — dashboards composed from widgets, one period above them"
description: "Every user-visible function becomes a registered widget that draws one existing read. Dashboards are composed from widgets, stored and journaled on the server, so an agent can compose one too. One period stands above them, and the available width, never the device, picks the layout."
---

# ADR-0062: Every function a widget — dashboards composed from widgets, one period above them

- **Status:** Accepted. Amended on 2026-11-25, 2026-12-02, 2026-12-03,
  2026-12-08, 2026-12-10, 2026-12-13, 2026-12-15, 2026-12-17, 2026-12-31 and
  three times on 2027-01-01.
- **Date:** 2026-11-21
- **Builds on:** 0002, 0017, 0022.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0062-widgets-and-composed-dashboards.md)

## Context

The app had become overloaded. The area Wealth alone carried seven tabs, and
functions the owner valued sat where nobody found them. Moving them inside the
same structure would only have hidden something else.

Every figure on a screen already had a read that the API and the MCP companion
give an agent. Three things were missing: a shared unit for the screens, a
stored arrangement of those units that the operator and the agent can both
change, and a rule for how one arrangement adapts to a phone and to a desk.

## Decision

### 1. A widget is one registered read, drawn in fixed sizes

A widget kind is registered once, in code, with its sizes, its rules for the
period and the view, and its source: the one existing read whose figures it
draws. A widget computes no figure of its own, shows the computation basis of
its read, and carries no verdict. *Why:* the operator and the agent then read
the same figures. The registered kinds are the catalog, which the page „Alle
Widgets“ (all widgets) shows and the API answers.

The grid sizes are S (3 columns by 2 rows), M (6 by 2), L (6 by 4) and XL (12
by 4), after Apple's widget families: every size is a multiple of one square
unit and has a fixed height. *Why:* the first sizes, which had neither, left
empty columns and ragged rows. A section of a former page takes a „Zeile“
(row) instead: the full width, as high as its content.

The size decides what a widget shows, and the width only how that is arranged.
*Why:* otherwise the same dashboard would show other figures on a phone than
at the desk. A size that adds nothing readable is not offered.

### 2. A dashboard is a stored layout, journaled

A dashboard is an arrangement, not data: it holds no figure, it is not
exported with the ledger, and no money read depends on it. It is stored on the
server, so it follows the operator from device to device and the agent can
write it. An instance stores at most 50 dashboards of at most 40 widgets each.

- **A layout is validated whole.** A bad one is refused, and the answer names
  the first bad item. Nothing is repaired silently. The one exception is what
  went stale after it was stored: a deleted view, a deleted stored period or a
  retired kind is dropped with the next save, so it cannot lock the dashboard.
- **Every write is one journal entry** under its actor. A replace names the
  version it read, and a stale one is refused with the stored dashboard, so
  neither the operator's edit nor the agent's is lost unseen.
- **The view** a widget reads is its own, else the dashboard's, else the one
  in the address, else the default view. Where a named view was deleted, the
  next one in this order counts, and the screen says so.

### 3. Templates, starters and the gallery

Templates are layouts defined in code. They are read-only, and changing one
means copying it into a stored dashboard. A template is offered only when all
its kinds exist. A template's name must not read as advice, so the one for
falling prices is „Rücksetzer“ (pullbacks) and not „Buy The Dip“.

The former pages ship as **starters**. The first start of the release that
brings a starter stores it once, as the system actor, and records its key, so
a starter the operator deleted never comes back. A stored copy is the
operator's, and no release rewrites it. *Why:* the operator keeps the familiar
screens and can change them piece by piece. A starter that is only shown
would need a second memory of the ones the operator deleted.

A new dashboard starts empty, from a starter or from a theme, which is a
template that is never stored on its own. While no dashboard is stored, the
menu shows the template „Überblick“ (overview). A read never writes.

### 4. The grid

The grid has 12 columns, and each widget has a place on it. The reading order
is by row, then by column. The narrower layouts and a screen reader follow it.

### 5. One period above every dashboard; a widget may pin its own

One period applies to every widget that takes one. It stands in the address,
is remembered per browser, starts at one year, and stays when the operator
switches dashboards. *Why:* a period per widget would take a click for each of
them, and a period per dashboard would jump with every switch.

- **A pin** keeps a widget on its own period. It is stored with the widget and
  marked, so nobody reads its figures as those of the common period.
- **A widget that lacks the chosen period** reads the nearest one its kind
  names, and says so. One that takes no period says that.
- **All performance reads share one vocabulary** of rolling, calendar and
  stored periods. A given start and end date win over it. A period that has
  not begun is refused, not answered as empty.
- **The operator's own periods**, at most 50, are stored on the server and
  journaled. A pin refers to one, so a change reaches every widget pinned to
  it. Where the period was deleted, the widget reads the common one and says
  so. The quick choice of at most six periods is stored there too.

### 6. The available width picks the layout, never the device

| Where | Layout |
|---|---|
| In a window under 600 px | one column |
| In a wider window, while the dashboard is under 720 px | a grid of two units: an S takes one, every other size two |
| From a dashboard 720 px wide | the 12-column grid |

Off the 12-column grid a widget's tile is as high as its content. The window's
size also picks the navigation: a bar at the foot, a rail at the side of a
short, wide window, or the sidebar. No user agent is read. *Why:* a new device
falls into a class by its size. The grid goes by the dashboard's width because
the window's does not say how much room the sidebar leaves.

All layouts read the one stored arrangement, and no second order is stored for
a phone. An operator who wants another order there makes a second dashboard.

### 7. The edit mode

Editing is a mode of the dashboard. The whole edit is saved as one write or
discarded, and its last step can be taken back.

**The others make room.** A widget that is resized, moved or added keeps the
place it was given. What it covers moves to the next free place in reading
order, and then every gap closes upwards. A step is refused only for a 41st
widget or when no row is left, and the refusal stands at the widget. *Why:*
the operator expects to tidy up after a change, not to delete something first.
The arrangement is computed from the layout and the step alone, so the screen
and an agent get the same answer.

A widget is dragged on the 12-column grid only; elsewhere it moves up or down.
Its size can be changed in every layout, and every action has a keyboard path.
The edit mode also renames and deletes the dashboard. A deletion is carried
out only if what its dialog showed still holds.

### 8. API and MCP

The agent composes, and the operator looks. An agent therefore reads the
catalog of widgets and reads and writes dashboards and periods, through the
API and the MCP companion. A dashboard the agent wrote is the operator's like
any other. Deleting a dashboard deletes nothing else.

The API makes room only when the request asks for it; otherwise it refuses an
overlap. *Why:* a silent move would surprise an agent that composed a layout
on purpose.

### 9. Navigation

The dashboards replace the menu's former areas (ADR-0022). The menu lists them
first, then „Entdecken“ (discover), then „Pflege“ (maintenance). A page stands
under „Entdecken“ until its sections are widgets. Then it leaves the menu, and
it is removed only when it holds nothing a widget cannot do (the amendment of
2026-12-17, points 1 and 2).

### 10. Not this record

- **Native apps and widgets: not now.** The browser answers every display
  format (§6), and an app would be a second codebase with its own release and
  sign-in. What reopens it is something a phone needs and a browser cannot
  give, such as a widget on the home screen, a notification or work without a
  connection.
- **Live updates between reads.** A widget reads when the page loads, when the
  period or the view changes, and when the operator returns to the tab.
- **Free placement** beyond the grid is rejected, so that a layout adapts to
  every width.
- **A new figure** for a widget needs its own decision first.

### 11. Security

A layout is untrusted input. It is bounded, its keys are compared as strings
and never made into atoms, and its texts are never read as HTML or as an
address. The route a widget reads comes from the registry, so a stored layout
cannot make the server read anything else. Every route takes the bearer token.

### 12. The first slice

The first widgets are the cards of the former Overview and four functions that
were much read or hidden: performance, allocation and drift, snapshots, and
crashes compared. Each draws the read its card or section already drew. The
Overview's address `/` opens the first dashboard.

### 13. What was put off, and what reopens it

- **Cash flow as a starter, and Wealth leaving the menu with it:** needs a
  design for its tables of years by months, which scroll sideways on a phone.
- **A heatmap of monthly returns and the trading activity:** new figures, each
  of which needs its own decision first. The themes „Performance“ and
  „Einkommen & Steuer“ (income and tax) wait for the widgets they lack.
- **What the address of a removed page answers**, whether a dashboard's
  address can name a widget's switch, where the buttons for missing exchange
  rates and the choice of the default view go, and what a page with a form
  sheds: decided with the plan that removes the first page.
- **The overlap of the key figures with the total value at S and M:** decided
  by the amendment of 2026-12-31, point 1. No stored item had to move.
- **The chart language on a security's page and the cycle page:** decided when
  those are reworked.
- **A tooltip on a tile's plot:** kept as an idea. Until then a plot is a
  picture with an accessible name, and the API gives its values.
- **An accent color that is also a gain's or a loss's:** the operator may
  choose teal or coral as the accent, and a line then has that color. This is
  decided together with the app's color system.
- **A hint for stored closes of zero or below:** comes with the next rework of
  the data-quality widget.

## Consequences

- A new user-visible function lands as a widget kind, not as a new menu entry.
- Until a page is removed, it and its dashboard show the same figures.
- Every kind needs a design for each of its sizes that holds at every width.
- Taking a size away from a kind needs a migration of the stored items.
- A better template does not reach a stored copy; the operator makes a new one.

## Amendment: the others make room, the tabs ship as dashboards, the periods are the operator's (2026-11-25)

1. A resize, a move or an added widget makes the others give way (§7).
2. The API stays strict and makes room only on request (§8).
3. The sizes became those of §1. In a stored layout a „Zeile“ counts as 12
   columns by 1 row. A layout stored with the earlier sizes is read on the new
   ones and stored so with its next save.
4. A dashboard may hold a view of its own (§2). It also records the template
   it was copied from, which no read depends on.
5. The starters are stored once, and a new dashboard begins in a gallery (§3).
   An instance that already held a dashboard counts „Überblick“ as stored.
6. The vocabulary of periods, the operator's own periods and the quick choice
   came in (§5).
7. Wealth leaves the menu when all seven of its tabs are starters. Until then
   each tab that is one leads to its dashboard. A section's form does not move
   into its widget (the amendment of 2026-12-17, point 3).

## Amendment: the grid follows the dashboard's width, a phone shows one column, every edit control has an effect (2026-12-02)

1. The grid is drawn from a dashboard 720 px wide (§6). Under 900 px its rows
   grow with their content; from there their height is fixed.
2. In the one column every size takes the full width, because half a phone's
   width squeezes an S.
3. No handle is offered where dragging would change nothing (§7), because a
   control without an effect looks broken.
4. On the grid a title wraps where its tile is too narrow.
5. An S shows its short form and leaves out what does not fit (the amendment
   of 2026-12-03, point 1).

## Amendment: one content per size, a row's lines shared, left out and never cut, a dashboard managed on the screen (2026-12-03)

1. What each kind shows at each size is one table in the design language
   (`DESIGN.md`). An S is the short form at every width: one figure, its line,
   and a small plot or one companion figure. An M adds companions or a short
   list, an L a plot or a list, and an XL a breakdown.
2. Tiles in one row of the grid share the lines of their title, figure,
   companions and footer, also when a title wraps. Fixed offsets were
   rejected, because one wrapped title breaks them.
3. What does not fit is left out whole and never cut. Only a name may end in
   an ellipsis.
4. The template „Überblick“ got a new layout, and stored copies kept theirs
   (§3).
5. The edit mode renames and deletes a dashboard (§7).
6. In the API only the size M that four kinds gained is new.

## Amendment: one chart language, the large tiles filled, a size at every width (2026-12-08)

1. Every plot a widget draws follows one chart language. *Why:* one way of
   drawing per job makes the widgets read as one product. Its eight rules:
   1. A figure over time is one line in the accent color, above an area that
      fades from 24 % to nothing. It is never colored by its sign, or a whole
      dashboard would change color when a period turns negative.
   2. A part of a whole is a translucent wash of its color at 45 % with an
      edge in the full color, and a legend names it. The washes alone are too
      alike.
   3. A marked span of time is a wash of 12 %, or of 20 % while it is still
      running, with an edge at its start and its end. Only what is estimated
      is dashed.
   4. Gridlines are solid hairlines at round values, and the values stand
      outside the plot.
   5. Text in a plot is the interface's type at 12 px, in a text color.
   6. A signed bar starts at one zero mark. The colors of gain and loss belong
      to figures and to these bars.
   7. Each role has one color token, and no plot uses a literal color.
   8. A plot fills its slot, and its type never scales with it.
2. The large tiles have their contents in the same table. The total value at L
   draws the value over time and the performance at L the return over time, so
   no two tiles draw one picture. The total value's note is brief there, and
   the whole note stands in its tooltip and for a screen reader. The cycle
   widget draws a picture of its own instead of the cycle page's chart. A large
   list has as many rows as fit whole on the grid.
3. A size is one content at every width, and one stored layout serves them all
   (§1, §6). The size can therefore be changed in every layout (§7).
4. Native apps are not built now (§10).
5. The API gained no kind, size or figure. The widget on recoveries after a
   crash asks its existing ranking for more rows.

## Amendment: how a size arranges itself in the narrow classes (2026-12-10)

1. A list shows the same number of rows at every width, because the width
   decides no content (§1).
2. Where a tile is as high as its content, the plot of an L or an XL is 56 %
   of the tile's width high, at least 160 px and at most 280 px.
3. In a tile under 440 px a table becomes rows, and none of its columns is
   dropped.
4. In a tile under 440 px, what stands side by side stands one under the other
   in reading order. A switch chooses one body at every width.
5. On the grid of two units an S with no S beside it takes both units, so no
   hole is left.
6. Both narrow layouts use the phone's sizes: text of 15 to 17 px, figures of
   22 to 30 px, nothing under 12 px, and touch targets of 44 px.
7. Withdrawn: a „Zeile“ has no shorter form for the narrow layouts any more
   (the amendment of 2026-12-13, point 1).
8. No width is stored, and no payload names one.

## Amendment: a section is one content in every width class, and two more tabs ship as starters (2026-12-13)

1. A „Zeile“ shows the same content at every width too. In a tile under 440 px
   its table becomes rows, nothing is left out, and nothing scrolls sideways.
2. Taxes and predictions ship as starters, each with two sections. None of the
   four takes the common period or a view, and their switches are not stored.
   A tax widget has its own tax year, because a bank issues its statement
   after the year has ended.
3. The API's catalog lists the four kinds; no route changed.

### Additions of 2026-12-15

5. The mark of a pinned period is a drawn pin and not an emoji, which every
   system draws differently.
6. A widget's full size opens in place, through the address: the widget alone
   across the whole width, drawn as the kind's „Zeile“ where there is one, else
   in its largest size. Nothing is stored, and a layout cannot hold the full
   size. A „Zeile“ has none. *Why:* a look at more must not rebuild the
   dashboard. In the full size and in a „Zeile“ a table stands under its plot,
   and the plot is 35 % of the width high, at most 480 px, and never lower than
   in a narrow layout.
7. A widget's foot leads only to a form or a worklist, because a widget only
   reads and cannot replace them. It never leads to another screen's view of
   what the widget draws. A row still links to its security.
8. A screen whose sections are widgets stays only for what no widget draws
   (§9).
9. Withdrawn: when the starters for taxes and predictions come (the amendment
   of 2026-12-17, point 5).

## Amendment: the pages listed, a form on its page, „Cashflow“ a sprint later (2026-12-17)

1. A page can hold three things a widget does not: a form or another write, a
   button that fetches missing exchange rates, and an address that carries a
   state, so that a link opens the page in it.
2. A page is removed only when it holds none of the three. No page was removed
   with this amendment. Snapshots, risk and taxes stay as the pages of their
   forms. The predictions page has no form. It stays for its filters, which a
   link to it can name and a link to a dashboard cannot.
3. A form lives on its page. A widget's link opens it there, through an
   address from a closed list, and opening writes nothing. *Why:* a dashboard
   is a reading screen, and a form over it would need its own decision.
4. The list of predictions has its own filters for status, author and model.
   They are not stored.
5. Taxes and predictions came first as starters. Cash flow follows, and with
   it Wealth leaves the menu (§13).
6. The API gained the four kinds and the two templates, and no route.
7. What a removed page's address answers and where its buttons go is put off
   (§13).

## Amendment: one number once, a kept view, a category opened in place (2026-12-31)

1. **The key figures at S and M show what the wealth consists of, not its
   total.** The total value has a widget of its own, and a dashboard that
   holds both told one number twice. The bar stays and is divided by asset
   class, cash last. The „Zeile“ keeps the total, because its bridge adds up
   to it. *Why no migration:* a layout stores the kind and the size, never the
   content.
2. **The composition is one read.** The valuation answers the value and the
   share per asset class, as the catalog holds the class of each security, and
   all cash as one more part. The shares are parts of the same total, so the
   bar and its legend cannot disagree. A part below zero is listed with its
   sign and draws no segment. A position without a value is counted beside the
   parts and stands in none.
3. **The performance section keeps its view.** The figure (return or value)
   and the level (total, categories, securities) can be stored with the item,
   through „Ansicht merken“ or the API. A switch alone stores nothing. *Why:*
   a look at the return for a moment must not change what the dashboard opens
   with. The other sections' switches stay unstored.
4. **The drift widget opens a category in place**, level by level, down to its
   securities, and leads back. Which level is open is not stored. On the last
   level each hint states its quantity, its amount, the unit price it was
   computed with and that price's date, and says where it is a share of the
   category's drift and not the security's own target. It stays a display
   (ADR-0023): nothing is stored, sent or ordered.
5. **Real estate stays outside the composition.** It has no asset class of its
   own and no daily price. *Why:* its value changes in steps when somebody
   estimates it, which would shrink every other weight and distort the return
   of every view that holds it. A widget for the net worth beside the
   portfolio is an idea (I69), not a part of this record.
6. The API gains the composition on the valuation, the unit price and the
   hint's basis on the allocation, and the two settings of the performance
   item. No route is added.

## Amendment: two crash widgets become one (2027-01-01)

1. **„Dips im Vergleich“ (`dips`) replaces two kinds**, the crashes compared
   (`crashes`) and the rebounders after crashes (`rebounders`). It shows a row
   per security and a column per fall (ADR-0058's amendment of 2027-01-01). *Why
   one:* the first showed one figure per fall, the second three lists beside
   each other, and both are cells of the same table. Four kinds on one subject
   made the gallery ask the operator which of them answers a question.
2. **A stored item moves, it is not dropped.** One migration turns each of the
   two kinds into `dips` at its place, in its size and with its view. The
   rebounders open in the view „Erholt“. This departs from the rule that a
   retired kind is dropped with the next save. *Why:* that rule is for a kind
   without a successor.
3. **An item of the kind can keep its view:** what it shows (`mode`: `fall` or
   `recovery`) and from which depth (`depth`: `dip` or `crash`), as the
   performance section keeps its own (the amendment of 2026-12-31, point 3).
4. **A layout sent with one of the two old kinds is refused** and names the new
   one, so that an agent's stored layout does not lose a tile in silence.
5. The crash chart keeps its kind and draws the dips too, paler than the
   crashes and named in words.

## Amendment: „Cashflow“ is a dashboard, and two pages go (2027-01-01, second)

It answers the points of §13 on cash flow, on a removed page's address and on
the buttons for exchange rates, and the heatmap and the trading activity have
their record (ADR-0063).

1. **Five sections carry the cash flow:** income, deposits and withdrawals, fees
   and taxes, trades, and what happened after a sale. They form the starter
   „Cashflow“. Each is one content at every width.
2. **A table of years by months is a table of years, and a year opens its
   months in place.** A row is a year or a month, a column is a series. *Why:*
   twelve months and a sum beside each other need 800 to 1,000 px and had to
   scroll sideways in their box, on a phone always and for two of them on a
   desktop too. Turned around, the same figures need three or four columns.
   Beside the table, or above it in a narrow tile, a plot draws the same rows.
   Which year is open is not stored.
3. **Income is read for every portfolio**, as the four other reads are. *Why:*
   the page showed the first portfolio's income beside the costs of all. The
   read for one portfolio stays.
4. **The page of cash flow and the page Wealth are removed**, and Wealth leaves
   the menu. They held no form any more. What they still held moves:
   - **fetching exchange rates**, today's and the historical ones, to a section
     „Wechselkurse“ on the page of accounts and depots, whose currencies they
     are. A widget that leaves something out for want of a rate links there;
   - **the default view** to the page of views.
5. **The address of a removed page leads on.** It answers a redirect to the
   dashboard that took its place: to the stored starter, or to its template
   where the operator has deleted or never had it. A tab leads to the widget
   that draws it, in its full size. A period and a view in the address go along.
   *Why:* links in notes, in an agent's memory and in the browser's history
   stay good.
6. **The address of a dashboard does not name a widget's switch.** *Why:* a
   dashboard can hold two items of a kind, and the kept view answers the wish to
   find a switch as it was left.
7. **The pages of snapshots, risk, taxes and predictions stay** for their forms,
   worklists and filters, and are reached from the widgets. A section on them
   that a widget draws goes from the page, so that one figure has one place.

## Amendment: a widget seen before it is added, one set of rules for figures, a list entry that opens (2027-01-01, third)

Every registered widget was read at the widths of a folding phone, closed and
open. Of 39 kinds, 9 wanted a rebuild and 17 a correction, most of them for one
reason: each widget had set its figures its own way.

1. **The 12-column grid begins at a dashboard 660 px wide** (§6, until now 720).
   *Why:* a folding phone opened beside the unfolded menu leaves the dashboard
   683 px, and it drew the phone's layout there for want of 37 px. An S is
   165 px wide at the new edge and was 180 at the old one; what does not fit it
   is left out as before.
2. **Figures follow one set of rules** in every widget, as plots follow one chart
   language (the amendment of 2026-12-08): the name on the left and the figure on
   the right, the figures of a group at one edge, the unit once in the head, no
   cents in an overview, a true minus, one scale per list, even grids and one
   spelling. `DESIGN.md` holds them, shared components draw them, and a walk
   measures the edges of every kind in every size. *Why components:* a rule
   every widget keeps by itself is broken by the next one. The exact amount
   stays within reach: in the table under a plot, in an opened entry, in the
   figure's tooltip. The API's figures are unchanged (ADR-0003).
3. **In a tile under 600 px a list entry shows its name and one figure, and
   opens its other figures in place.** From 600 px the list is a table. This
   replaces „nothing is left out“ for the „Zeile“ (the amendment of 2026-12-13,
   point 1) and point 3 of 2026-12-10: every figure is still there at every
   width, and on a phone some are one tap away. *Why:* written out, six figures
   per entry made a list of 18 positions 1,700 px high and set each figure at an
   edge of its own. Which entries are open is not stored.
4. **A widget is seen before it is added.** The choice of a widget shows a sign
   of its form, one sentence, and then the widget itself with the instance's
   figures in each of its sizes. It is one dialog, in the edit mode and on „Alle
   Widgets“, and the edit mode has its button at the foot of the window at every
   width (§7). A preview reads and never writes, and its item is in no layout.
   *Why:* a title and „S M L“ did not say what a widget shows, so it had to be
   added to be seen. In one column the edit mode offered no way to add at all.
5. **The registry holds the sentence and a recommended size** of each kind, and
   the API's catalog answers both. *Why:* an agent that composes a dashboard has
   the same question as the operator. The dialog opens in the recommended size.
6. **„Dips und Crashes“ lists the falls by name**: how deep, how long down and
   how long back up, with the dates of the high, the low and the recovery. The
   course stays above the list, and choosing a fall marks it there. A fall
   without a name links to the form that gives one (the amendment of 2026-12-17,
   point 3). *Why:* the tile's largest figure was the index's level, and a fall's
   duration stood nowhere.
7. **„Dips und Crashes“ and „Bitcoin-Zyklus“ gain the „Zeile“**, which is the
   recommended size of both. *Why:* from 900 px an XL is 496 px high, which holds
   a large plot or the table under it, not both.
8. **„Kennzahlen-Zeile“ (`summary_line`) becomes a form of „Kennzahlen“** in the
   size „Zeile“ (`form`: `full` or `line`), because it repeated three of its
   figures. One migration turns the stored items, as it did for the crash
   widgets (the amendment of 2027-01-01, points 2 and 4), and a layout sent with
   the old kind is refused and names the new one.
9. **„Kennzahlen des Portfolios“ is called „Risiko-Kennzahlen“.** The kind keeps
   its key. *Why:* beside „Kennzahlen“ nobody could tell the two apart.
10. **„Positionen“ shows value and share from the start**, with the quantity as
    a further column. A choice of columns the operator has stored stays.
