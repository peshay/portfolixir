---
layout: docs
title: Risk
description: "Look-up page of the Portfolixir handbook: Risk."
lang: en
lang_en: /handbook/risk.html
lang_de: /de/handbook/risk.html
kind: lookup
order: 16
---

## What you see here

The **Risk** tab of Wealth answers one question: how concentrated is the
portfolio, and how much does it move? It measures the active view, which
the header names, and it reports without recommending.

At the top are your **Own rules** — the caps, floors and bands you set —
with what they find, breached and undetermined ones first. Below come the
**Portfolio metrics** over one year (volatility, maximum drawdown,
risk-adjusted return, the highest correlation), then **Crashes**: the
market's falls side by side with your securities in them, and for one fall
the securities that fell furthest, rose or recovered best, beside a crash
benchmark of your choice. Then follow the **Largest single names** with
their thresholds, the **Concentration (HHI)** with its band, any
**Asset-class caps**, and, behind a disclosure, the **Correlations** of the
largest positions.

{% include screenshot.html name="lookup-risk" alt="The Risk tab with the own rules and their findings above the portfolio metrics and the Crashes section." caption="Breached and undetermined rules come first; a rule's name opens its dialog." %}

## What you can do

- [Write a cap, floor or band of your own](/guides/own-rules.html#writing-a-rule)
- [See which rules are breached or undetermined](/guides/own-rules.html#reading-the-findings)
- [Change, rename or retire a rule](/guides/own-rules.html#changing-a-rule-a-new-version-from-a-date)
- [Read how much the portfolio moves and how concentrated it is](#risk-concentration-and-movement)
- [Compare the market's falls: which securities fell less, and which were back first](#crashes)
- [Pick a market crash or a dip and see which securities fell, rose or recovered best](#crashes)
- [Choose the crash benchmark, name a window or draw one by hand](#crashes)
- [Open a crash window in Holdings](#crashes)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Risk (concentration and movement)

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
  [Own Rules Guide](/guides/own-rules.html).
- **Portfolio metrics**, one year: the annualized **volatility**, the
  **maximum drawdown** with the day it started, its low and the day it
  recovered, the **risk-adjusted return** (at a risk-free rate of 0 it is
  return per unit of risk), and the highest **correlation** among the largest
  positions. These are measured over the flow-adjusted daily returns of the
  TTWROR chain, so a deposit or a withdrawal never counts as movement: a saver
  and a holder on the same prices read the same risk. A figure without enough
  history says **"not computable"** with how many observations it had and how
  many it needs, instead of showing a number it cannot stand behind.
- **Crashes**, after the portfolio metrics: the dips and crashes a benchmark
  of your choice went through, compared in one table, and for each the
  securities that fell furthest, rose and recovered best; described under
  [Crashes](#crashes) below.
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

#### Crashes

The **Crashes** section answers how your securities went through the market's
falls: first over all of them at once, then, for one of them, which
securities fell furthest, which rose, and which recovered best afterwards,
each beside the market's own line (FR-54,
[ADR-0058](/decisions/0058-crash-windows-detected-by-rule-ranked-by-price.html)).
It compares prices and gives no advice: no list and no count says what to
buy in the next fall.

**How a window is found.** A window is read from the closes of one
security you choose, the **crash benchmark** (an index ETF, say). It opens
once the crash benchmark closes 5 % or more below its high so far: a
**dip**, and at 10 % or more a **crash** (Sprint 44; before, only crashes
were shown). A dip that falls on becomes a crash and stays the same window, with
the name you gave it. A window starts on the last day at the high and its
low is the lowest close before the benchmark is back at that high, the
earliest of equal lows. It has recovered on the first close at or above the
high, and the next window can only start after that, so a fall in several
legs without a recovery in between is one window, and a dip inside a crash
that has not recovered is no window of its own. The rule reads the benchmark in its own currency with
splits adjusted, so a split is not a fall, and it skips a day without a
close. Nothing about the window is stored: it is found again whenever the
page or an agent reads it, so both always see the same windows, and a
corrected quote can move a window or make it disappear. A window that has
not recovered yet is **provisional**: its low is the lowest close so far and
moves, with every list, while the benchmark falls further.

**Dips compared** (Sprint 44) leads the section: a column per fall of the
crash benchmark, the newest first, up to twenty, and a row per security, the
benchmark's own row on top. It is the table of the
[widget](/guides/widgets.html#dips-compared) of the same name, at its full
size.

- **Fell** shows each security's price return in EUR from the fall's high to
  its low. **Recovered** shows its rise from its own low over three months
  and under it the days from that low until it closed at its old price again,
  or **not yet**. A minus there is no mistake: at the end of the three months,
  or today, the security stands below that low, also where its old price was
  back in between. **0 days** is one that never fell below its old price.
- **From 5%** takes dips and crashes, **From 10%** crashes only; **In depot**
  and **Catalogue** choose the securities.
- **The last column counts.** "Fell less" says in how many falls the security
  fell less than the benchmark, "Back first" in how many it was back at its
  old price before the benchmark, each with the number of falls counted: "4
  of 5". A running fall is not counted, because it can still go deeper; a
  fall in which one of the two has no price is in neither number; an equal
  figure is not better.
- **A cell without a figure says why**: **too young** where the security had
  no close yet when the fall began, **running** where the fall's last day has
  no close yet, **no price** or **no EUR price**. A cell's shade follows its
  figure, which always stands in it.
- **A column's head sorts**: a fall by its return, the highest first, in
  "Recovered" by the rise and, pressed again, by the days until back; the
  last column by its count, the first by name. The benchmark stays on top.

The table shows ten securities; **Show all … securities** opens the rest.
Where it is wider than the page it scrolls sideways under the names. Its
choices are the page's and start anew when you load it. A count of past
falls says nothing about the next one, and it reads better than the past
was: a security that failed and was removed is in no row.

**Choosing one fall.** Under the table one bar of controls chooses what the
rest of the section shows:

- **Window**, every crash and every manual window newest first, each with its
  name, its dates (or "ongoing") and "manual" where a person drew it, and
  under them the dips in a group of their own;
- **List**: **Losers**, **Winners** or **Rebounders**;
- **Securities**: **In depot**, the securities the active view holds today
  (with no view chosen, Everything: the securities held today in any
  depot), or **Whole catalogue**, every security in the catalogue.
  Securities marked as a benchmark are in no list, and neither is the crash
  benchmark itself.

These lists open on the newest window that is no dip, the losers and **In
depot**. This choice is kept in the address, so a link reopens the same
list.

**The window line** names the window (or "Unnamed"), whether it is
**detected** or **manual**, and a **Dip** where it is one, its high and its
low, the crash benchmark's fall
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
  name**; a name never moves its dates, which stay the rule's. The form opens
  above the list with the cursor in it and says which window it is for, such
  as "Name for the decline from 2026-03-07"; after **Save** or **Cancel** you
  are back at the window's button.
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

The same windows, table and lists are `GET /api/v1/crashes` (with
`min_depth=dip` for the dips), `GET /api/v1/crashes/comparison` and
`GET /api/v1/crashes/:key/rankings`, and the MCP tools
`portfolixir.crashes.list`, `portfolixir.crashes.comparison` and
`portfolixir.crashes.rankings`; names, manual windows and the crash benchmark
are written through the API and the companion as well, under the token's
name, as described in
[API and MCP](/integration/api-and-mcp.html#crash-windows-adr-0058).
