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
