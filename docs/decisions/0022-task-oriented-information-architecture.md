---
layout: docs
title: "ADR-0022: Task-oriented UI information architecture"
description: "The menu follows what the user wants to do. It has three groups: the dashboards, what there is to discover, and maintenance. A new function lands as a widget, a new menu entry is discussed first, and no new form lands on a reading screen."
---

# ADR-0022: Task-oriented UI information architecture

- **Status:** Accepted. The sections below state the rules as amended.
- **Date:** 2026-07-03
- **Amended:** 2026-11-02, 2026-11-09 and 2026-11-21.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0022-task-oriented-information-architecture.md)

## Context

The web UI grew story by story, and each function landed where it was easiest
to add. Agents kept to the scope of their story, as they should, and for that
very reason nobody ever designed or reviewed the whole. The menu had nine
entries, grouped by developers' terms such as "Master data" and "Tools".

This record first drew five areas by task: Overview, Wealth, Securities,
Transactions and Administration. When Wealth had grown to seven tabs,
functions the owner valued were hidden again.

## Decision

### The menu has three groups

| Group | What it holds |
|---|---|
| **Dashboards** | the stored dashboards in their order, or the template „Überblick“ (overview) while none is stored |
| **Discover** („Entdecken“) | Securities, News, the catalog of all widgets, and Wealth with its tabs until those are widgets |
| **Maintenance** („Pflege“), at the foot | Transactions, Accounts & depots, Views, Classifications, and the audit journal |

The menu follows the user's tasks, not the way the data is stored. *Why:* a
dashboard puts a function where its reader looks, and the maintenance pages,
whose work the agent mostly does, no longer take the top. Keeping the areas,
with their tabs as fixed dashboards, was the rejected alternative.

### A new function is a widget, not a menu entry

A story that adds a function for the user names its kind of widget, and the
template it joins, if any (ADR-0062). A page of its own needs a reason why the
function cannot be a widget. A new menu entry is a signal to discuss this
record first. *Why:* the old menu came about because every story chose its own
place.

### Seven rules for what stands where

1. **No two names that can be confused.** The page about what one owns is
   Wealth („Vermögen“), and the page that keeps the accounts is Accounts &
   depots („Konten & Depots“). They were called "Portfolio" and "Portfolios".
2. **Analysis stands together.** Income and the drift from the targets belong
   to Wealth, as tabs of it, and not to the Classifications pages. *Why:* they
   had been scattered over the app. A group for reports returns only for a
   report that is not about wealth.
3. **The import is a tab of Transactions.** *Why:* it is the bulk way to record
   transactions, not a tool of its own.
4. **Buckets and classifications stay two concepts.** Buckets may overlap. A
   classification divides the holdings into separate parts and can have
   targets. Neither buckets (ADR-0024) nor single classifications have a menu
   entry.
5. **The menu lists only what exists,** never a planned function as a disabled
   entry.
6. **One shared chart component** draws a security's price and the
   portfolio's value over time. *Why:* there had been two, one visibly weaker.
   The plots of widgets follow the chart language of ADR-0062.
7. **The overview answers "did anything change, does anything need me?"** It
   shows the current value and its change, the quality of the data, and what
   needs attention, such as a drift beyond its threshold. It shows no feed of
   recent activity. *Why:* a feed repeats the audit journal and does not say
   whether something needs attention.

## Consequences

- A page that moves in the menu keeps its address, so links and bookmarks go
  on working.
- A change of the menu changes nothing in the API or the MCP companion.

## Amendment: the audit journal joins the maintenance pages (2026-11-02)

The journal (ADR-0017) got a page of its own beside the other record-keeping
pages. *Why:* as a tab of Transactions it would seem to cover bookings only,
while it holds every kind of stored change.

## Amendment: News gets a menu entry of its own (2026-11-09)

ADR-0056 §10 says what the page shows. The news of one security stands on that
security's page. *Why:* "what is new, and is the collector still running" is
one question, which the agent answers with one call. Spread over a maintenance
page and a filter on the securities list, the answer would have no place on
the screen.

## Amendment: dashboards become the menu, maintenance moves to one quiet group (2026-11-21)

The three groups replaced the five areas (the first section of the decision).

1. **A page leaves „Entdecken“** when its sections have become widgets. It then
   has no menu entry but still opens, and ADR-0062 §9 says when it is removed.
   Wealth goes last, because most widgets come from it.
2. **A new function is a widget** (the second section of the decision).
3. **No new form that writes data lands on a reading screen.** *Why:* the agent
   maintains the data, and the screen shows it. The forms that reading screens
   still hold move to „Pflege“ as those screens are reworked. Until a form has
   moved, it stays on its page, and the widget links to it there (ADR-0062,
   amendment of 2026-12-17, point 3). What a person must still do on a screen
   stays there: choose the file for an import, confirm a machine's proposal,
   log in, and change the settings. Arranging a dashboard is not writing data,
   so it happens on the dashboard.
4. **Rule 7 still holds.** The template „Überblick“ answers its question with
   widgets.
5. **In a narrow window** (ADR-0062 §6) the menu is a bar with Dashboards,
   Securities, News and „Mehr“ (more), which holds the rest. The title of a
   dashboard switches to another one.
