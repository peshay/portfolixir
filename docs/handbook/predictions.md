---
layout: docs
title: Predictions
description: "Look-up page of the Portfolixir handbook: Predictions."
lang: en
lang_en: /handbook/predictions.html
lang_de: /de/handbook/predictions.html
kind: lookup
order: 17
---

## What you see here

The **Predictions** page shows how well the recorded predictions —
your agent's and your own — have scored, across all securities and
regardless of the active view. It measures how much weight a call deserves;
it recommends nothing. Predictions are recorded over the API or MCP, not on
this page.

Chips at the top narrow the whole page by author and model.
**Calibration** gives the Brier score beside the reference of 0.25, the
sharpness, and the hit rate beside the mean stated probability. **By
probability** splits the calls into five bands, **By author and model** sets
the operator, the agent and each model side by side, and **All predictions**
lists every call, newest first, with chips for its status.

The dashboard **Predictions**, in the menu under Dashboards, shows
the calibration and the list as two widgets, each with its own filters.
This page stays, so that a link to a filtered report keeps working.

{% include screenshot.html name="lookup-predictions" alt="The Predictions page with the author and model chips above the calibration figures and the list of all predictions." caption="The Brier score stands beside the reference 0.25; lower is better." %}

## What you can do

- [Narrow the report to one author or one model](#predictions-how-the-recorded-calls-have-scored)
- [Read how well the calls are calibrated](#predictions-how-the-recorded-calls-have-scored)
- [Compare the calls band by band of stated probability](#predictions-how-the-recorded-calls-have-scored)
- [Compare the operator, the agent and each model](#predictions-how-the-recorded-calls-have-scored)
- [Find the open calls whose resolution day has come](#predictions-how-the-recorded-calls-have-scored)
- [Open a call's security on its Predictions tab](#predictions-how-the-recorded-calls-have-scored)
- [Keep the calibration and the list on the dashboard Predictions](#the-dashboard-predictions-and-the-pages-address)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Predictions (how the recorded calls have scored)

The page **Predictions** (`/predictions`) is the
calibration report of ADR-0055: how well the recorded predictions — the
agent's and your own — have scored, **across all securities and
independent of the active view**, which its subtitle says. It measures
how much weight a call deserves; it recommends nothing.

- **Author and model** chips at the top narrow the whole page: *All*,
  *Operator* or *Agent*, and each model an agent has named (a second click
  on a model clears it). The filters live in the address, so a filtered
  report can be linked: `/predictions?author=agent&model=…`.
- **Calibration**, with how many calls are resolved, open and not
  resolved: the **Brier score** with its standard error (lower is better;
  always saying 50 % scores 0.25), the **sharpness** (how far from 50 %
  the calls are stated: saying 50 % to everything is perfectly calibrated
  and says nothing), the **hit rate** with its standard error and under it
  the mean stated probability, which a calibrated author's hit rate
  matches, and the resolved count. Open and unresolved calls count in no
  score; they are counted. The **ⓘ** gives every formula and says what
  each figure is held against.
- **By probability**, the five bands 0.50–0.59 to 0.90–0.99. A band shows
  its hit rate only from **20 resolved calls in it**; until one does, a
  sentence says why, the bands show how many calls each holds and their
  mean stated probability, and the Brier score with its standard error
  carries the finding. Expect that for a long time: it is the honest
  answer for a small sample.
- **By author and model**: the same figures for the operator, the agent
  over all its models, and each model, so a change of model shows. An
  entry opens the standard errors of its Brier score and its hit rate.
- **All predictions** across securities, newest first: the security (a
  link to its Predictions tab) with the claim and its author under it, a
  call not resolved with its reason, the probability, the status, the
  excess once resolved and the day made. The chips *All*, *Open*, *Due*,
  *Resolved* and *Not resolved* carry their counts; **Due** lists the open
  calls whose resolution day has come, the API's `due_before` query. The
  list opens with its newest hundred (since Sprint 45, issue #1505). Under
  a longer list stands how much of it is shown, *100 of 1,302
  predictions*, counted for the pressed chips, with the button **Load 100
  more**. On a phone a call is its security, its claim and its probability
  and opens the rest; on a dashboard the chips stand behind the button
  **Filter**, which says how many are set.

The page opens at once and reads the predictions beside its frame, each
one resolved once for both sections. Press another author or model, and
the figures of the filter before stay, marked as such, until the new ones
are read.

The same report is `GET /api/v1/predictions/calibration` (with `author`,
`model`, `from` and `to`) and the MCP tool
`portfolixir.predictions.calibration`; the list is
`GET /api/v1/predictions` and `portfolixir.predictions.list`. The page
shows the figures those reads answer.

### The dashboard Predictions, and the page's address

The starter dashboard **Predictions** (`predictions`) is the way in from the
menu (Sprint 42), and this page's first line leads back to it. While no
booking is recorded a dashboard shows only the first steps, which name this
page. The first start of the release
stores it once, after "Taxes" in the menu's Dashboards group, journaled;
deleted, it is not stored again. It holds two widgets, each a "Row" drawn
with this page's own code, so their figures are this page's:
**Calibration** (`prediction_calibration`, the read
`GET /api/v1/predictions/calibration`, its ⓘ and basis line the page's)
and **All predictions** (`prediction_list`, `GET /api/v1/predictions`).
They can stand on any dashboard (see the [widget
catalogue](/guides/widgets.html#calibration)).

- **Each widget has its own filters**, where this page has one bar above
  both sections: **Calibration** carries **Author** and **Model**, **All
  predictions** its status chips, **Author** and **Model**. A choice
  changes that widget alone, is kept while the dashboard is open, and is
  never stored and not in the dashboard's address; the dashboard opens
  each widget on every author, model and status. Both take no period and
  no view, as this page; their footer says "all securities · independent
  of the view". The reads' `from` and `to` stay the agent's refinement.
- **This page stays**, with its one bar and its address. The filters are
  in the address, so the link `/predictions?author=agent&model=…` (with
  `status=open`, `due`, `resolved` or `unresolved` for the list) still
  opens the report filtered; a dashboard's address cannot carry a
  widget's filter. The page writes nothing, as before.
