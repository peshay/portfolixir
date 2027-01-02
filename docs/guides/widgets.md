---
layout: docs
title: Widget Catalogue
description: Every dashboard widget in every size it takes, light and dark, with what it draws and its source route.
lang: en
lang_en: /guides/widgets.html
lang_de: /de/guides/widgets.html
kind: guide
---

Every widget a dashboard can hold, in every size it takes on the grid —
Apple's families S, M, L and XL, and "Row" — as the app draws it on the
review seed's synthetic data, light and dark (the picture follows your
system's colour scheme). Each widget draws exactly the read its source
route answers, so your agent reads the same figures over the API and MCP
for the same view and period. How a dashboard is arranged, and how the
period and the view reach a widget, is in the
[handbook](/handbook/overview-and-dashboards.html#overview-page).

## What each size shows

A size shows the same at every width (Sprint 34; ADR-0062's amendment of
2026-12-03). Every widget fills the same parts, in this order: its title
line, its figure, the figure's line, its companions (the course in
miniature, or two or three figures side by side), its body (a course or a
list) and its footer, with its scope and a link only where the widget
leads to a form or a worklist (Sprint 41). On the grid the widgets that start
on one row set their title, figure and line on the same lines, and the
widgets that end on one row set their footers on one line.

- **S** is the short form: a figure, its line, the course in miniature or
  one companion. An S never draws a list. "Key figures" has a bar and its
  legend in the figure's place: its answer is what the wealth consists of
  (Sprint 43).
- **M** is the S with its companions, or with a short list under it: the
  three most severe findings, the next three dates, the three largest
  drifts, the three highest and lowest returns.
- **L** and **XL** draw the course, the table or the longer list; an XL
  the full width.
- **Row** draws the section as its screen draws it, as tall as it is.

Off the grid, on a phone or where the dashboard is under 660 px wide, a
size shows the same as on the grid; how it arranges itself there is
under [On a phone](#on-a-phone).

A widget never cuts a text. What does not fit its tile is left out whole:
the scope in the footer first, then a companion, a list's last rows, a
table's last column, never half of one. A note wraps between its words.
Only a name (a security's, a category's, a crash window's) may end in
"…", and its tooltip or its link holds the whole.

Since Sprint 38 the large widgets with a chart, and those of the template
"Overview", draw their whole size: a figure and its companions above the
course, the table or the list, which fills the tile; since Sprint 39
"Distance to high" L and "Risk figures" M do too.

## On a phone

A size is one content at every width (Sprint 39; ADR-0062's amendments
of 2026-12-08 and 2026-12-10). On a phone, or wherever the dashboard is
under 660 px wide, each widget draws what its size draws on the grid —
the same figures, the same rows, every column — and only the arrangement
follows the width, so its tile is longer there:

- Under a 600 px window the widgets stand in one column, in the
  dashboard's order, each as high as its content.
- From a 600 px window until the dashboard is 660 px wide they stand on a
  grid of two units, in the same order: two S that follow one another
  share a row; an S alone and every M, L and XL take the full width.
- A list shows its size's rows. A chart is a little over half as high as
  its tile is wide (160 to 280 px). On a tile under 440 px a table's row
  takes two lines and keeps every figure, and what stands side by side
  stands one under the other, in the order it is read: two halves, a
  column per window, a chart and its legend. A switch in a widget's head
  chooses one list at every width.
- The type is the phone's: text at 15 to 17 px, nothing under 12 px,
  every control at least 44 px.
- A "Row" shows every row, column and figure it shows on the grid
  (Sprint 41). On a tile under 440 px its table becomes rows: each row's
  name and its leading figure (or its status mark) on one line, every
  other column as a pair with the column's name on the lines under it,
  the table's head left out. Nothing in its tile scrolls sideways.

To resize a widget on a phone, open **Edit**: every widget whose kind
takes more than one size shows its size switch under its footer. Tap a
size and the widget changes in place; **Undo** takes it back. **↑** and
**↓** move a widget by one place in the order; the handle that drags a
widget stands on the wide grid only, from a 660 px dashboard. **Done**
stores the order and the sizes, and the wide grid draws them.

## The full size

**Enlarge**, the button of four corners in a widget's head before its ⋯,
shows the widget alone in the dashboard at its full size (Sprint 41):
across the whole width, under the dashboard's period and view. Where the
head has no room for it (an S on the wide grid, a head with a switch on a
touch screen), **Enlarge** is the first entry of the ⋯ menu. A "Row" is
its full size already.

- The full size draws the widget's **full form**: its "Row" where it has
  one, else its largest size; each widget's section below names its sizes,
  and the catalogue's `full_form` names the form. "Performance by
  category" opens its section at the level of the categories, as its tile
  draws it.
- In "Performance" at the levels of the categories and the securities the
  chart runs across the width, a third as high as it is wide on a wide
  screen and a little over half on a phone (160 to 480 px), and its table stands under it, at every width; the XL tile
  on the wide grid keeps its table beside its chart.
- A category you opened in "Allocation and drift" stays open at the full
  size and after it; there every row is drawn (Sprint 43).
- **Shrink**, Esc or the browser's back return to the dashboard. Nothing
  is stored and nothing is written to the audit journal.
- A footer leads only to a form or a worklist: "Edit targets →", "Edit
  rules →", "New snapshot →", "Compare →", "Check securities →", "Edit
  statements →", "Edit transactions →" and "Fetch exchange rates →". A
  link to a form opens its
  page with the form open (Sprint 42): "New snapshot →" the Snapshots
  page's form, "Edit targets →" the plan editor of the classification,
  "Record a statement →" and "Record an allowance order →" the Tax page's
  forms. The rules are in the
  [handbook](/handbook/overview-and-dashboards.html#the-full-size).

## How a chart reads

Every chart a widget draws speaks one language (Sprint 38; ADR-0062's
amendment of 2026-12-08):

- A **course** is one line in your accent colour over an area that fades
  towards its foot, with a dot on its last value; an S draws the same
  line smaller, without an axis or a dot. Its colour never follows the
  period's sign: the figure carries the sign.
- **Parts of a whole** (the categories over time, the allocation's ring)
  are a light wash of each part's colour with an edge in the full colour;
  a swatch or a share bar carries the full colour, and every part has its
  row in a legend.
- A **marked span** (a fall, an analog band) is a wash between an edge at its
  start and one at its end; what is estimated is dashed. The fall you chose
  in the list is the strongest and the one named above the chart; an analog
  band is stronger while it runs.
- The **values** stand beside the chart at round steps and the **dates**
  under it, at 12 px in the interface's type. A chart fills its tile at
  every width, and its type never scales.
- A **signed bar** under a list's rows grows from its zero mark, to the
  right for a plus and to the left for a minus.
- **Bars of months** ("Trading activity") stand on one zero line, one
  amount upwards and one downwards on the same scale. Violet is a buy and
  grey a sell, whatever your accent is; neither is a gain or a loss.
- In the **privacy mode** an axis of amounts keeps its lines and shows no
  value.

The charts changed how they look, not what they show: every figure is the
one its route answers.

## The pictures

The pictures show the English interface at twice the screen's pixels,
each cut to its tile. After a change to a widget they are regenerated
(Sprint 32, plan D-13) with

```bash
mix test test/browser/widget_gallery_test.exs --only gallery
```

## Total value

`total_value` · sizes S, M, L

The total of the widget's view with its currency. **S** the total, the
period's TTWROR under it and the value's course in miniature; **M** the
total and the period's TTWROR, and in three equal columns under them the
period's result, its IRR (under a year the period's MWR) and the cash
quote; **L** the M's figures and, filling its body, the value's course
over the period with its axis, its last point the period's end value. What
the total leaves out stands in the footer in brief words, the whole
sentence in their tooltip; at L the tooltip holds the whole note with the
names; the total itself opens the dashboard Holdings. Amounts are drawn without
cents, the exact one in the amount's tooltip. On a phone every size
shows the same.

**Source:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`
- `GET /api/v1/performance`
- `GET /api/v1/views/:view_id/performance`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/total_value-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/total_value-s-light.png 2x" src="/assets/widgets/total_value-s-light.png" alt="Total value at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/total_value-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/total_value-m-light.png 2x" src="/assets/widgets/total_value-m-light.png" alt="Total value at M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/total_value-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/total_value-l-light.png 2x" src="/assets/widgets/total_value-l-light.png" alt="Total value at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Data quality

`data_quality` · sizes S, M, L

The data findings over the held securities and the ledger's checks. **S**
how many findings there are and the most severe one's short line; **M**
the count, the three most severe as counted lines, each linked to the
list it opens, and how many more the full size has; **L** every finding as a row with
its full sentence, what it does to the total under it, and the severities
in words in the head. Each count is the length of the list its link
opens; "Check securities →" in the footer.

**Source:**

- `GET /api/v1/securities`
- `GET /api/v1/transactions/cash_mismatch`
- `GET /api/v1/transactions/rate_only`
- `GET /api/v1/splits/incomplete`
- `GET /api/v1/transactions/cross_currency_transfer`
- `GET /api/v1/transactions/dated_ahead`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/data_quality-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/data_quality-s-light.png 2x" src="/assets/widgets/data_quality-s-light.png" alt="Data quality at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/data_quality-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/data_quality-m-light.png 2x" src="/assets/widgets/data_quality-m-light.png" alt="Data quality at M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/data_quality-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/data_quality-l-light.png 2x" src="/assets/widgets/data_quality-l-light.png" alt="Data quality at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Due

`due` · sizes S, M

The dated facts about any security in the catalogue, held or not, falling in
the next 30 days. **S** the next date and its security, and how many more
in the footer; **M** the next date, its security and its kind of event,
the next three dates after it with their securities, and how many more in
the footer.

**Source:**

- `GET /api/v1/events/upcoming`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/due-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/due-s-light.png 2x" src="/assets/widgets/due-s-light.png" alt="Due at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/due-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/due-m-light.png 2x" src="/assets/widgets/due-m-light.png" alt="Due at M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

## Off target

`off_target` · sizes S, M, L

The categories ±5 pp or more off their target weight, at every level of the
steering tree. **S** their count and the threshold; **M** their count,
the threshold and the plan, and the three largest drifts in percentage
points; **L** the list, the largest drift first: each with a bar for its
actual weight, a stroke for its target and the drift lighter between the
two, and the drift in percentage points and in money, where a plus is over
the target.

**Source:**

- `GET /api/v1/portfolios/:portfolio_id/allocation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/off_target-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/off_target-s-light.png 2x" src="/assets/widgets/off_target-s-light.png" alt="Off target at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/off_target-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/off_target-m-light.png 2x" src="/assets/widgets/off_target-m-light.png" alt="Off target at M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/off_target-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/off_target-l-light.png 2x" src="/assets/widgets/off_target-l-light.png" alt="Off target at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Performance

`performance` · sizes S, L, XL, Row

The view's time-weighted return over the period. **S** („Return“) the TTWROR,
its basis and the return's course in miniature, ending on it; **L** the TTWROR with its period's
dates, the IRR (under a year the period's MWR), the net inflows and the end value
beside each other, and the return's course in percent from zero filling its body,
its last point the TTWROR ("Total value" at L draws the value's course); **XL**
("Performance by category") what its chart shows, in which unit, and the TTWROR
on its line, and the stacked chart by category at the tile's full height beside
its legend table (under it on a narrow tile), the basis under that; **Row** the whole
section: the TTWROR with the result in money beside it, the chart, and under it
"Data as table".

Over the **Row**'s chart a line says what it shows and in which unit its axis
reads, „million EUR“ where the steps are large, and beside it stands the one
switch that stays in sight: the value or the return. The level (total,
categories, securities) is in the widget's ⋯ menu, and what you choose now and
then, the benchmarks, the classification, the order and the value's axis, is
behind "Benchmark and display" under the chart (Sprint 46).

At the categories and the securities the chart runs across the width, and its
legend under it is a table: each part with its amount, its share and its change,
the units in the head. From 600 px it has the course of each part as well, every
one on its own scale, since a small part's course in the stack is a straight
edge.

With a benchmark picked, the **Row** compares as well (#1620): the lines in
the chart, and under it a card that says for each of up to two how far you are
ahead of the savings plan and sets your return beside the benchmark's, bought
once and as a savings plan, and under them the fees and taxes the period paid.
The choice is kept for the next
visit and is the same in every such section. A benchmark that was merged into
another security is compared as the one it was merged into, and the section
says so. In the value series, and at a level, no benchmark is drawn, which
the section says where you would look for it.

Under the chart stand the period's days and when the series was computed; with
a view, also that its current buckets are applied to the whole history. Right
after a booking the section shows the last known series, named as superseded
with the bookings it holds, until the new one is there. If the new one fails,
the old one stays under an alert that says so.

At the categories a press on a band, a line or a name in the table under the
chart filters the **Row** to that category, or to what is assigned to none
(#1620): its subcategories, its securities at the level of the securities, its
own line at the total. The path above the chart leads back up. The return and
the result over the chart stay those of the whole view, which a line then
names (“View Everything”), and so does the comparison with a
benchmark; the category's own return is the bold row
of the table. The value series at the total has a switch of its axis: the window's
own span, which the mark at its foot says does not start at 0, or from 0, on
the same axis as the stack.

Pressing a switch of the **Row** changes this page only and stores nothing.
To have the section open that way from now on, press **Keep view** in the
⋯ menu (Sprint 43): it stands there while the view differs from
what the section opens with, and the next page, on any device, opens with
the view you kept. That is the series and the level; the filter, the
classification, the order and the axis are for this look. The
[handbook](/handbook/overview-and-dashboards.html#overview-page) has the
rules.

**Source:**

- `GET /api/v1/performance`
- `GET /api/v1/views/:view_id/performance`
- `GET /api/v1/performance/bands`
- `GET /api/v1/performance/benchmark`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/performance-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/performance-s-light.png 2x" src="/assets/widgets/performance-s-light.png" alt="Performance at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/performance-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/performance-l-light.png 2x" src="/assets/widgets/performance-l-light.png" alt="Performance at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/performance-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/performance-xl-light.png 2x" src="/assets/widgets/performance-xl-light.png" alt="Performance at XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/performance-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/performance-row-light.png 2x" src="/assets/widgets/performance-row-light.png" alt="Performance at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Tops and flops

`movers` · sizes S, M, L

Which names moved the view in the period's window. **S** the highest price
return, its name, and the lowest as one row; **M** no figure: the three
highest and the three lowest price returns; **L** the highest and lowest of
the price return or the contribution (the switch over them), seven a half,
or fewer on **Day**, where a row keeps its two dates under its name, and one
line for the rest: "6 more with a price return · 2 without a price return:
…". Each name has its bar under it, from the left edge, all of them on one
scale: the largest figure of either half fills the row. The halves stand
side by side, in a tile under 440 px one under the other.

**Source:**

- `GET /api/v1/movers`
- `GET /api/v1/views/:view_id/movers`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/movers-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/movers-s-light.png 2x" src="/assets/widgets/movers-s-light.png" alt="Tops and flops at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/movers-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/movers-m-light.png 2x" src="/assets/widgets/movers-m-light.png" alt="Tops and flops at M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/movers-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/movers-l-light.png 2x" src="/assets/widgets/movers-l-light.png" alt="Tops and flops at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Monthly returns

`monthly_returns` · sizes L, Row

The return of each calendar month and year, a year a row, the newest
first. The switch over the table, "% · €", turns the months between their
time-weighted return and what they earned in money; nothing of it is
stored. The shade follows the month's return in fixed steps, up to 1, 2,
4, 6 and 10% and above, in either unit. The year's return is the product
of its months, in money it is their sum.

One month is read under the table, its amount to the cent: the newest
whole one, until you press another or go to it with the arrow keys. In a
tile under 600 px twelve figures do not fit beside each other, so the
months are their shades alone there, and the line under them has the
figure; a screen reader reads every month in either form.

Its years are whole, whatever period stands above the dashboard. A month
in which nothing was held reads "–" and is no 0%; one before the first
booking or after today is empty. A line under the table names the months
in part, the first one and the one today stands in. Where a month's
amount has four figures or more, every amount stands in thousands or
millions, as the switch then says, and a cell's tooltip has it to the
cent. In the privacy mode the money is hidden and the per cent stays.

Value that came into the total with a currency's first exchange rate, or
left it for want of one, is in a month's money and in no return, so the
two can have opposite signs. The foot then warns "Not all in the total".

**L** draws the newest six years and counts the others; **Row** and the
full size draw every year.

**Source:**

- `GET /api/v1/performance`
- `GET /api/v1/views/:view_id/performance`

With `calendar=true` both answer the months and years the widget draws.

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/monthly_returns-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/monthly_returns-l-light.png 2x" src="/assets/widgets/monthly_returns-l-light.png" alt="Monthly returns at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/monthly_returns-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/monthly_returns-row-light.png 2x" src="/assets/widgets/monthly_returns-row-light.png" alt="Monthly returns at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Trading activity

`trading_activity` · sizes M, L, Row

What was bought and sold in each month of the period above the dashboard:
the buys upwards, the sells downwards, on one scale, with both sums above
in the bars' colors. The switch turns the bars and the sums between the
volume, quantity times price, and the number of transactions; nothing of
it is stored. A bar's tooltip has both figures of its month.

A trade in another currency counts at the rate of its own day. One without
a rate for that day is in the number and in no sum, and a line says how
many there are and in which currency. Fees and taxes are in neither sum.
Deliveries in and out are counted apart; a split and a transfer between
two depots do not appear.

**M** draws the two sums on one line and the bars. **L** has the sums as
key figures with the fees and the taxes, and with the deliveries where
there were any; a line over the bars says what their axis is in, the
currency or its thousands or millions, beside the switch. Amounts are in
whole units, and their tooltip has them to the cent. **Row** and the full
size hold the months in a table to the cent as well, under "Data as
table": each with a buy or a sell, and a line for how many are left out.
"Edit transactions →" leads to the list where a transaction is corrected.

**Source:**

- `GET /api/v1/trading_activity`
- `GET /api/v1/views/:view_id/trading_activity`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/trading_activity-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/trading_activity-m-light.png 2x" src="/assets/widgets/trading_activity-m-light.png" alt="Trading activity at M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/trading_activity-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/trading_activity-l-light.png 2x" src="/assets/widgets/trading_activity-l-light.png" alt="Trading activity at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/trading_activity-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/trading_activity-row-light.png 2x" src="/assets/widgets/trading_activity-row-light.png" alt="Trading activity at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Snapshots

`snapshots` · sizes S, M

The latest snapshot's date, how many there are and the real TTWROR since
then: **S** leads with the TTWROR since, the date and the count under it,
and its daily line; **M** leads the same way, names the snapshot beside
the date, and under them sets in three equal columns what the frozen
holdings returned, the trading costs booked since and how many securities
the comparison could not value and left out.

**Source:**

- `GET /api/v1/snapshots`
- `GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/snapshots-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/snapshots-s-light.png 2x" src="/assets/widgets/snapshots-s-light.png" alt="Snapshots at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/snapshots-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/snapshots-m-light.png 2x" src="/assets/widgets/snapshots-m-light.png" alt="Snapshots at M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

## Allocation and drift

`allocation_drift` · sizes L

Each top-level category of the steering tree and cash, the widest drift
first, whichever side it is on: actual and target weight, the drift, bold
from ±5 pp on, and in the column "≈ to target" the amount that would close the
gap, without cents, the exact one in its tooltip — arithmetic for display,
never an order. Under each row a bar is the actual weight, the stroke on it
the target, and the lighter part between them the drift. The note under the
rows names the one scale they share, "scale 0 to 50%". Without an active plan
the actual weights stand alone with their bars.

**A category opens in place** (Sprint 43). A name with "›" has something
below it: press it, and the table shows its subcategories and the
securities that stand right in it, down to the last level. The line above
the table names the category with its actual weight and its target and leads
back, one level at a time.

**A security's row** gives its amount to the target like a category's and, on
a line under it, the units that are and what they rest on: the price of one
unit and that price's date. "pro rata" in front marks a security without a
target of its own: its amount is its share, by value, of the category's
drift. Without a price the line says "no price", without the rate to value it
"no exchange rate", and it names no units.

**A category far off target that no row shows** is named under the table,
from ±5 pp on, the widest first, with the count of the others: "Not listed
here, at ±5 pp or more: Platforms -9.0 pp · 2 more".

**A plan whose targets add up to more than 100%** says so in the footer's
warning, "Σ target top level 105.0% – over 100%": no portfolio can reach it.

**A tile draws whole rows only**, on every level: up to six categories, or
four securities with their line. What it leaves out it counts, "4 of 12
rows", and **Show all rows** beside it leads to the
[full size](#the-full-size), which draws them all. Cash keeps its row. Which
level is open belongs to the page: it is never stored, and a page opened anew
starts at the top.

**Source:**

- `GET /api/v1/portfolios/:portfolio_id/allocation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/allocation_drift-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/allocation_drift-l-light.png 2x" src="/assets/widgets/allocation_drift-l-light.png" alt="Allocation and drift at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Bitcoin cycle

`bitcoin_cycle` · sizes L, XL, Row

The range the stored cycles give from the current anchors, for the first
security with the cycle view: the day in the cycle as the figure, the
security and its last confirmed halving on the line, and a picture of the
closes since that halving on a log axis, the last one named **today** or by its
day, the next halving as a dashed rule, an estimate, and the next low's and the
next top's analog bands as boxes, a window by a price range. Each is named where
it stands, a band with both ends of its price where that has room; the line
over the picture says the currency and whether it is in thousands. The key figures are the last close, the running
cycle's **low so far**, its fall from the cycle's top with the days between,
and the next halving, an estimate; **L** has the two of the low. The low so far
is not final until the next halving, and it counts also when it came after the
band's window.

**L** and **XL** say each band in short: both ends of its price and of its
window, the number of cycles behind it and its state; the ⓘ names each way into
a band with its own n. **XL** gives the picture the whole width; **L** has it
beside the figures, on a narrow tile under them.

**Row** gives the picture the whole width and more height. Under it stand the
two bands as a table: **Price from** and
**Price to**, rounded to three digits with the exact price in the tooltip,
**Time from** and **Time to**, **Cycles (n)**, the number of cycles behind it,
and the state. A band joins several ways, each with its own n; the table names
the least and the most, and **The ways of the bands** opens every one. On a
phone the table turns, a band a column.

Once the stored closes reach past the next low's window, the next top is
also reckoned from the low so far (Sprint 43). Its state then carries the
mark "provisional", its name on the picture too where that has room: a lower
close moves the low so far, and with it one way into that
band. Until the next low's window is past, and after the halving has made
the low final, the mark is not there. The next low's band does not move with
the low so far. Not a forecast, no price target.

**Source:**

- `GET /api/v1/securities/:security_id/cycles`
- `GET /api/v1/securities/:security_id/quotes`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/bitcoin_cycle-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/bitcoin_cycle-l-light.png 2x" src="/assets/widgets/bitcoin_cycle-l-light.png" alt="Bitcoin cycle at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/bitcoin_cycle-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/bitcoin_cycle-xl-light.png 2x" src="/assets/widgets/bitcoin_cycle-xl-light.png" alt="Bitcoin cycle at XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/bitcoin_cycle-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/bitcoin_cycle-row-light.png 2x" src="/assets/widgets/bitcoin_cycle-row-light.png" alt="Bitcoin cycle at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Sale review

`sale_review` · sizes L, Row

The five most recently closed trades, FIFO across every depot: each with the
day it was sold and the days it was held, its gain in EUR and in percent, and
its return a year (**p. a.**), which stands only from 365 days of holding. A
trade leads to its security's tab Trades. What the list leaves out stands as
one line in the footer:
at **L** in brief words, each reason's count in their tooltip and the
whole note for a screen reader, which names where a missing rate is
fetched: under Accounts & depots, "Exchange rates". **Row** draws the same list across the full
width, the whole note in its footer.

**Source:**

- `GET /api/v1/realized_gains`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/sale_review-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/sale_review-l-light.png 2x" src="/assets/widgets/sale_review-l-light.png" alt="Sale review at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/sale_review-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/sale_review-row-light.png 2x" src="/assets/widgets/sale_review-row-light.png" alt="Sale review at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Distance to high

`distance_to_high` · sizes L, XL

The held securities by their distance to their 52-week high, the farthest
below first. **L** nine rows: each name on one line (whole in its
tooltip), the distance with a bar drawn from zero, the 52-week high and
the largest drawdown; a security with no 52-week high stands last with
"—". The footer counts the rest and names the currency where every listed
high is in one: "26 more in the list · prices in EUR". **XL** eight rows
with the same columns, its bars longer. Where a bar beside the distance
would take the names' room, an L draws it under the distance. On a phone
each row takes two lines: the name and the distance, then the high and the
drawdown.

**Source:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`
- `GET /api/v1/securities/:security_id/metrics`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/distance_to_high-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/distance_to_high-l-light.png 2x" src="/assets/widgets/distance_to_high-l-light.png" alt="Distance to high at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/distance_to_high-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/distance_to_high-xl-light.png 2x" src="/assets/widgets/distance_to_high-xl-light.png" alt="Distance to high at XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

## Dips and crashes

`crash_chart` · sizes L, XL, Row

The crash benchmark's falls in the period, the newest first: a crash from
10 % below the last high, a dip from 5 %. Each says what it is called, how
deep it went, how long it took from the high to the low and from there back to
the old high, as a bar in two parts on one scale for the list, and the dates of
the high, the low and the recovery. One that still runs says so and has no
recovery. Above them how far the benchmark is below its high today, how many
falls there are, the deepest and the longest, and the closes as a course with
every fall marked; press a fall and the course marks and names that one. A
fall without a name reads "Dip from 2026-03", and **Give a name** opens the
Risk page's form for it. The switch "From 5% · From 10%" leaves the dips out.
**Row** the newest five over the whole width, the older ones one press away;
**L** and **XL** as many as fit whole, and how many more there are. On a phone
the same, a fall's three dates side by side under its bar.

**Source:**

- `GET /api/v1/crashes`
- `GET /api/v1/securities/:security_id/quotes`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/crash_chart-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/crash_chart-l-light.png 2x" src="/assets/widgets/crash_chart-l-light.png" alt="Dips and crashes at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/crash_chart-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/crash_chart-xl-light.png 2x" src="/assets/widgets/crash_chart-xl-light.png" alt="Dips and crashes at XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/crash_chart-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/crash_chart-row-light.png 2x" src="/assets/widgets/crash_chart-row-light.png" alt="Dips and crashes at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Dips compared

`dips` · sizes L, XL

The newest falls of the crash benchmark side by side: a column per fall, a
row per security, the benchmark's own row first. "Fell" draws the price
return in EUR from a fall's high to its low, "Recovered" the rise from the
security's own low over three months and under it the days until its old
price was back, or "not yet". The last column counts in how many finished
falls the security fell less than the benchmark, or was back before it: "4
of 5". A cell's shade follows its figure. A column's head sorts. **XL**
draws the six newest falls, **L** the three newest; both count over the
same six. The switches: fell or recovered, falls from 5 % or from 10 %, held
today or the whole catalogue; an L keeps the last two in its ⋯ menu. On a
phone each security's name has a line to itself, over its figures and its
count, and the falls stand three at a time under one head: **Newer** and
**Older**, or a swipe to the side, turn to the other three of an XL. A count of past falls says nothing about the
next one; survivorship is named behind ⓘ.

**Source:**

- `GET /api/v1/crashes/comparison`
- `GET /api/v1/views/:view_id/valuation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/dips-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/dips-l-light.png 2x" src="/assets/widgets/dips-l-light.png" alt="Dips compared at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/dips-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/dips-xl-light.png 2x" src="/assets/widgets/dips-xl-light.png" alt="Dips compared at XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

## Allocation

`allocation` · sizes Row

The actual weights beside the target plan: tree or positions, the
sunburst with its legend (a table of the top-level categories by size, each
with its share and its amount, and their sum), the drift table (each category's value, actual
and target weight and its drift, a category opening its securities), the
drift chips and the choice of the tree. The hints beside a drift ("Sell ≈
3.20 units") are arithmetic at the valuation's price, display only, never
an order (ADR-0023). The controls change only this widget, for as long as
the page is open; nothing is stored. The targets are edited on the
Classifications page, which the plan line links. **Row** draws the section
across the full width; on a phone it shows the same, its tables as rows.

**Source:**

- `GET /api/v1/portfolios/:portfolio_id/allocation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/allocation-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/allocation-row-light.png 2x" src="/assets/widgets/allocation-row-light.png" alt="Allocation at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

<!-- S32 W2 end -->

<!-- S32 W3 begin -->

## Comparison against a snapshot

`snapshot_comparison` · sizes Row

The comparison with a frozen snapshot (ADR-0027): the real TTWROR
since the as-of date against the frozen holdings' buy-and-hold return,
the return before transaction costs and the costs since and whether they
were earned back (only when trades cost something), the positions left
out, both series as a chart with its table, and what the frozen holdings
were worth on the date and are today. The figures stand in equal columns,
two by two on a phone. It compares the newest snapshot until a name in
"Snapshot list" picks another; the footer names the snapshot, its scope
and its date. **Row** draws the section across the full width; on a phone
it shows the same, its table as rows.

**Source:**

- `GET /api/v1/snapshots`
- `GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/snapshot_comparison-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/snapshot_comparison-row-light.png 2x" src="/assets/widgets/snapshot_comparison-row-light.png" alt="Comparison against a snapshot at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Snapshot list

`snapshot_list` · sizes Row

Every snapshot, newest as-of date first, with its scope and as-of date;
the one compared is marked "In comparison", and a name picks the one the
dashboard compares, while the page is open, nothing stored. A snapshot is
made and deleted on the Snapshots page: **New snapshot →** in the footer
opens it with that form open and its first field focused.

**Source:**

- `GET /api/v1/snapshots`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/snapshot_list-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/snapshot_list-row-light.png 2x" src="/assets/widgets/snapshot_list-row-light.png" alt="Snapshot list at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

<!-- S32 W3 end -->

<!-- S32 W4 begin -->

## Own rules

`own_rules` · sizes Row

Your own rules and their findings for the widget's view:
breached and undetermined first, each with the measured value and its line
in two columns and as a bar with a stroke; the counts head the widget; scheduled rules,
and the retired ones behind a disclosure. A finding says which side of the
line a figure is on, not what to do. Rules are made and changed in the Risk
page's dialog: **Edit rules →** leads there.

**Source:**

- `GET /api/v1/portfolios/:portfolio_id/policy_findings`
- `GET /api/v1/portfolios/:portfolio_id/policy_rules`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/own_rules-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/own_rules-row-light.png 2x" src="/assets/widgets/own_rules-row-light.png" alt="Own rules at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Risk figures

`key_figures` · sizes M, Row

The risk figures over one year: the annualized
volatility, the maximum drawdown with its dates, the risk-adjusted return
and the highest correlation of the largest positions; below its minimum a
metric says what it had and needed, never a number. **M** the volatility as its
figure, its basis on the line ("Volatility p. a. · daily returns · 1Y"),
and the maximum drawdown and the risk-adjusted return beside each other
under it; **Row** all four with the basis line.

**Source:**

- `GET /api/v1/portfolios/:portfolio_id/risk`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/key_figures-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/key_figures-m-light.png 2x" src="/assets/widgets/key_figures-m-light.png" alt="Risk figures at M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/key_figures-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/key_figures-row-light.png 2x" src="/assets/widgets/key_figures-row-light.png" alt="Risk figures at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Crashes

`crash_section` · sizes Row

The Risk page's whole section "Crashes": the window (the newest until you
pick another), the list — losers, winners or rebounders — and the
securities, in the depot or the whole catalogue, the window line and the
ranked list, each as the rankings read answers it. The window is the one
choice in the widget; the list and the securities are in its ⋯ menu, and
the list's head names them: "Losers in depot". Your choice stays in the widget while the page is open. The crash benchmark and the windows
are set on the Risk page, linked. "Dips compared" (`dips`) is its
compact relative.

**Source:**

- `GET /api/v1/crashes`
- `GET /api/v1/crashes/:key/rankings`
- `GET /api/v1/views/:view_id/performance`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/crash_section-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/crash_section-row-light.png 2x" src="/assets/widgets/crash_section-row-light.png" alt="Crashes at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Largest single names

`top_holdings` · sizes Row

The lens's largest single names on the steerable basis: each with its
asset class, value and weight, and the weight as a bar with a stroke at the
generic threshold it is above or below — generic thresholds, not your own
rules.

**Source:**

- `GET /api/v1/portfolios/:portfolio_id/risk`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/top_holdings-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/top_holdings-row-light.png 2x" src="/assets/widgets/top_holdings-row-light.png" alt="Largest single names at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Concentration risk

`concentration` · sizes S, Row

The Herfindahl index of the single names' weights, 0 to 10,000, with its
band (low, moderate, concentrated) on its track. **S** the figure, its band
and the track; **Row** with the scale line.

**Source:**

- `GET /api/v1/portfolios/:portfolio_id/risk`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/concentration-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/concentration-s-light.png 2x" src="/assets/widgets/concentration-s-light.png" alt="Concentration risk at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/concentration-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/concentration-row-light.png 2x" src="/assets/widgets/concentration-row-light.png" alt="Concentration risk at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Asset-class caps

`asset_class_limits` · sizes Row

The asset-class caps — the screen configures none, so there is nothing
to exceed: caps are set per request over the API, and a limit of your own
is a rule, which **Edit rules →** leads to — and the correlations of the
largest positions behind a disclosure.

**Source:**

- `GET /api/v1/portfolios/:portfolio_id/risk`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/asset_class_limits-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/asset_class_limits-row-light.png 2x" src="/assets/widgets/asset_class_limits-row-light.png" alt="Asset-class caps at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

<!-- S32 W4 end -->

## Key figures

`wealth_key_figures` · sizes S, M, Row

What the wealth consists of and what the period made of it. Every size
draws one bar: a part per asset class, the largest first, and the cash at
its end, each in the colour its class has in "Allocation", with a legend of
the shares under it (Sprint 43).

- **S** draws the bar and its legend: four classes, or the three largest
  and one line for the others together, and the cash.
- **M** lists up to seven classes, or six and the rest, and under them,
  beside each other, the period's result, TTWROR and IRR.
- **Row** has the total incl. cash with the period's result, TTWROR and IRR
  under it, and the way from the start to today as a small waterfall: start
  + net flows + result = today, then the multiple. Beside them, on a phone
  under them, the bar stands over a table of every class with its amount and
  its share, the securities as their sum, and the cash; the cash quote, which
  counts deployable cash only, stands under it (Sprint 46).

**One line.** In its ⋯ menu a Row also takes the form "One line": the total
incl. cash, the cash quote and the period's TTWROR, and the way to all key
figures on Holdings. "Keep view" in the same menu stores the form. It heads
the dashboard "Allocation & targets", whose classes the allocation shows
anyway, and it took the place of the widget "Key figures line"
(`summary_line`, until Sprint 46).

Amounts are drawn without cents; the exact one is the amount's tooltip. For a
period that has ended, the waterfall ends on its last day, named by its date,
and is not set against today's total. Its figures are the performance read's
own at the cent; where the rounded cents do not add up, the gap is shown,
never moved into a figure.

S and M do not state the total: "Total value" does. A share is a part of the
total including cash. Securities without an asset class are the part
"Unclassified"; positions without a value are in no share, and the footer
counts them as a warning. A part below zero, an overdrawn account for
example, has its line in the legend and no part of the bar, and where the
total is not above zero no shares are stated.

**Source:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`
- `GET /api/v1/performance`
- `GET /api/v1/views/:view_id/performance`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/wealth_key_figures-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/wealth_key_figures-s-light.png 2x" src="/assets/widgets/wealth_key_figures-s-light.png" alt="Key figures at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/wealth_key_figures-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/wealth_key_figures-m-light.png 2x" src="/assets/widgets/wealth_key_figures-m-light.png" alt="Key figures at M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/wealth_key_figures-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/wealth_key_figures-row-light.png 2x" src="/assets/widgets/wealth_key_figures-row-light.png" alt="Key figures at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Data notes

`data_notes` · sizes Row

Why a total can differ from what is expected —
positions without a price or a rate, at a trade price or an old quote,
cash without a rate, negative holdings, bonds on two scales, quotes that
contradict their bookings, bookings dated before 1970. Drawn only while a
note exists; a missing rate leads to **Exchange rates** on Accounts & depots,
which fetches it. **Row** only.

**Source:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`
- `GET /api/v1/performance`
- `GET /api/v1/holdings/negative`
- `GET /api/v1/securities`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/data_notes-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/data_notes-row-light.png 2x" src="/assets/widgets/data_notes-row-light.png" alt="Data notes at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Contribution by position

`contribution` · sizes L, XL, Row

Which position made how much of the period's result (end value − start
value − flows + income − costs). **Row** is the whole list: the ten
largest, the contribution first and then what it is made of, "Show all",
the remainder not attributed to a position and the sum, which is the
period's result. It is a table where its columns fit, from a tile of 600 px
at the earliest; on a narrower one and on a phone a position is its name and
its contribution, and **a press on it opens the rest**. **L** shows the period's result
as its figure, "Result of the period · sum of all contributions" under
it, and the six largest contributions with their bar, one line counting
the rest; **XL** the eight largest in two columns, with their start and
end value. Amounts are drawn without cents; the exact one is the amount's
tooltip and stands in an opened entry.

**Source:**

- `GET /api/v1/performance/contribution`
- `GET /api/v1/views/:view_id/performance/contribution`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/contribution-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/contribution-l-light.png 2x" src="/assets/widgets/contribution-l-light.png" alt="Contribution by position at L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/contribution-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/contribution-xl-light.png 2x" src="/assets/widgets/contribution-xl-light.png" alt="Contribution by position at XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/contribution-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/contribution-row-light.png 2x" src="/assets/widgets/contribution-row-light.png" alt="Contribution by position at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Positions

`positions` · sizes Row

Every position, one per depot and security, the largest first: its value in
the base currency, as the total sums it, its share, then the quantity and the
result. The column picker adds the holdings projection's other fields; the
columns picked once hold for every dashboard. It is a table where its columns
fit, from a tile of 600 px at the earliest; on a narrower one and on a phone a
position is its name and its value, and **a press on it opens the rest**.
**Row** only.

**Source:**

- `GET /api/v1/portfolios/:portfolio_id/holdings`
- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/positions-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/positions-row-light.png 2x" src="/assets/widgets/positions-row-light.png" alt="Positions at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Cash accounts

`cash_accounts` · sizes S, Row

Each cash account of the view with its balance in its own currency; a
reserve or a credit line muted, outside the cash quote. Setting a balance
stays on Accounts & depots, linked. **S** draws the
valuation's cash, every valued account with reserves and credit lines
included, and a row each for how many valued accounts it sums and for the
cash quote (which counts only the deployable share); **Row** the table, its
head naming the currency where every account is in one.

**Source:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/cash_accounts-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/cash_accounts-s-light.png 2x" src="/assets/widgets/cash_accounts-s-light.png" alt="Cash accounts at S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/cash_accounts-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/cash_accounts-row-light.png 2x" src="/assets/widgets/cash_accounts-row-light.png" alt="Cash accounts at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

<!-- S42 begin -->

## Tax-free trim budget

`tax_budget` · sizes Row

The budget section of the Tax page: how much you could realise in gains
this tax year without tax, read from the recorded statements of one
taxpayer and one tax year — the budget as a meter with the allowance used
of granted, the as-of date and the institutions it covers, and beside it
its composition: the equities loss pot, the general loss pot ("Loss pot,
other"), the remaining allowance, the budget and the statutory ceiling. It
is recorded from a bank's statement, not derived, and it is a figure with its terms, not a recommendation to
sell. **The taxpayer and the tax year are the widget's own switches** in
its head: it opens where the Tax page opens (the first taxpayer with a
statement and last year), a switch is kept while the page is open and
never stored, and the footer names the year and the taxpayer. It takes no
period and no view. A stale budget says so in a note whose **Record a new
statement →** opens the Tax page with the statement form open. **Row**
only; on a phone the meter stands over its composition.

**Source:**

- `GET /api/v1/tax/trim_budget`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/tax_budget-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/tax_budget-row-light.png 2x" src="/assets/widgets/tax_budget-row-light.png" alt="Tax-free trim budget at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Recorded statements

`tax_statements` · sizes Row

The statements recorded for the taxpayer and tax year its own switches
choose, as on "Tax-free trim budget", newest statement date first: the
institution, the loss pots for equities and for the rest, the withholding
tax and the allowance used, each to the cent with the sign the statement
prints, and the statement's date. A statement opens its other figures, the
institution's own budget, the tax year and the source; what does not add
up stands under it as a note, open or not. **Record a statement →** and
**Record an allowance order →** under its head open the Tax page with that
form open for the same taxpayer and year; **Edit statements →** in the
footer leads to the Tax page, where a statement is corrected and deleted
and the stored allowance orders are listed. It takes no period and no
view. **Row** only; on a phone a statement is its institution and the loss
pot for equities, and opens the rest.

**Source:**

- `GET /api/v1/tax/statement_snapshots`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/tax_statements-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/tax_statements-row-light.png 2x" src="/assets/widgets/tax_statements-row-light.png" alt="Recorded statements at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Calibration

`prediction_calibration` · sizes Row

How your recorded predictions scored, over every security: the Brier score
with its standard error, the sharpness, the hit rate with its standard
error and the mean stated probability under it, and how many are resolved;
then the bands by stated probability and an entry per author and model,
which opens its standard errors. Its ⓘ says what each figure is and what
it is held against, the reference of always saying 50 % among it; the line
under the figures states the basis. **Author** and **Model** are the
widget's own filters, kept while the page is open and never stored. A
prediction belongs to no view and the report reads no period, as the
footer says. A score says how calls scored, not which to follow. **Row**
only; on a phone the four figures stand two by two, and a band and a model
are each one figure that opens the rest. The picture shows dashes: the
review seed holds two open predictions and none resolved.

**Source:**

- `GET /api/v1/predictions/calibration`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/prediction_calibration-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/prediction_calibration-row-light.png 2x" src="/assets/widgets/prediction_calibration-row-light.png" alt="Calibration at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## All predictions

`prediction_list` · sizes Row

Every prediction, newest first: the security (a link to its Predictions
tab) with the claim and its author under it, the probability, the status,
the excess in percentage points once it is resolved, and the day it was
made. The list opens with its newest hundred; **Load 100 more** adds the
next. The status chips count All, Open, Due, Resolved and Not resolved;
**Author** and **Model** narrow the list as on the Predictions page. All
three are the widget's own filters, kept while the page is open and never
stored. It takes no period and no view. **Row** only; on a phone the
filters stand behind one button, which says how many are set, and each
call is its security, its claim and its probability and opens the rest.

**Source:**

- `GET /api/v1/predictions`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/prediction_list-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/prediction_list-row-light.png 2x" src="/assets/widgets/prediction_list-row-light.png" alt="All predictions at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

<!-- S42 end -->

## Income

`income` · sizes Row

Every dividend and interest payment of every portfolio, a row per year,
the newest first: dividends, interest and their total, before withheld
tax. On a phone a year is its total alone. Amounts stand without cents; an
opened year shows them to the cent. **A year opens its twelve months**
under it; a month without a payment shows a dash, not a zero. The plot
draws the same rows, dividends and interest as one bar per year, and the
months while a year is open. Under the years stands one list of what each
security paid over all years, the one that paid most first: gross,
withheld tax, net, the number of payments and the day of the last one, ten
rows, then **Show all**. A security that paid in another currency opens
what it paid in each. Amounts are in the base currency, converted at the
rate stored on the day of the payment or the newest before it. A payment
without such a rate is in no figure; the footer names it, and **Fetch
exchange rates →** leads to where rates are fetched. It takes no period
and no view: every year stands there, as the footer says. **Row** only; on
a phone the plot stands over the years, and a security is its name and its
gross, which opens the rest.

**Source:**

- `GET /api/v1/income`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/income-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/income-row-light.png 2x" src="/assets/widgets/income-row-light.png" alt="Income at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Deposits & withdrawals

`external_flows` · sizes Row

What was paid into the portfolios and taken out of them, a row per year:
deposits, withdrawals and the net of the two. Money only: securities
delivered in or out are in neither, and a transfer between two accounts of
your own is neither. In the plot deposits rise from the zero line and
withdrawals fall below it, and a mark shows the net. On a phone a year
keeps its three figures. **A year opens its twelve months** under it.
Amounts, a missing rate, the period and the view are as on "Income".
**Row** only; on a phone the plot stands over the years.

**Source:**

- `GET /api/v1/external_flows`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/external_flows-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/external_flows-row-light.png 2x" src="/assets/widgets/external_flows-row-light.png" alt="Deposits & withdrawals at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Costs

`costs` · sizes Row

The fees and taxes inside any booking and the fee and tax bookings of
their own, a row per year: fees, taxes and their total. A tax refund is
taken off the taxes, so a month can read below zero. On a phone a year
keeps its three figures. **A year opens its twelve months** under it.
Amounts, a missing rate, the period and the view are as on "Income".
**Row** only; on a phone the plot stands over the years.

**Source:**

- `GET /api/v1/costs`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/costs-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/costs-row-light.png 2x" src="/assets/widgets/costs-row-light.png" alt="Costs at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## Trades

`realized_gains` · sizes Row

What the closed trades of every depot made: the realized total, the hit
rate with the number of trades it is over and the average holding period;
the realized result per year, where **a year opens its twelve months**;
and the trades, the newest first, each with the day of its sale, its gain
in the base currency and in percent, its return a year and its days. **A
press on a trade opens it**: the day of the buy, the quantity, the cost
and the proceeds in the trade's own currency, and the link to the
security's Trades tab. A return a year stands only from 365 days of
holding, otherwise a dash with its reason. Ten trades, then **Show all**. A sale no rate
converts is in no figure, and the footer names its security and the
reason; **Fetch exchange rates →** stands there only where a rate brings
one in. A quantity sold without a matched buy is named above it. It takes
no period and no view. **Row** only; on a phone a trade is its name and
its gain until it is opened. The five newest trades alone are "Sale review".

**Source:**

- `GET /api/v1/realized_gains`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/realized_gains-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/realized_gains-row-light.png 2x" src="/assets/widgets/realized_gains-row-light.png" alt="Trades at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>

## After the sale

`sale_hindsight` · sizes Row

How each sold security moved after its sale, an entry per sale of every
portfolio, the newest first: the move after 1, 3 and 12 months and to date,
and the day of the sale. **What the moves are compared
with is the widget's own choice**: nothing, a fixed rate a year, a
security, or the follow-on purchase, the buys the money went into. Under
a comparison each span is the difference, for two returns in percentage
points (pp), and every amount is in EUR. **A press on a sale opens it**: the
quantity, the booked price, the close it starts from, and the two moves
behind each difference. The choice is kept while the page is
open, never stored and not in the address, and two widgets side by side can
compare with two things. It opens with the first security marked as a
benchmark, or with nothing.
Ten sales, then **Show all**. A span that has not ended is a dash, and the
opened sale says until when it runs; without a price on the day of the sale
or in the 7 days before it says "no start close" instead. No sum and no ranking: a move after a sale is a figure,
not a verdict. It takes no period and no view. **Row** only; on a phone
a sale is its name and the move after 3 months until it is opened.

**Source:**

- `GET /api/v1/sales/hindsight`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/sale_hindsight-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/sale_hindsight-row-light.png 2x" src="/assets/widgets/sale_hindsight-row-light.png" alt="After the sale at Row" loading="lazy">
</picture>
<figcaption>Row</figcaption>
</figure>
