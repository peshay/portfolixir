# Sprint 38 closing act: the UAT persona's walk (2026-12-09)

The UAT of the Sprint 38 plan (`sprint-plan-2026-12-08-sprint38.md`, D-5):
an operator who reads German and opens the dashboards daily. The persona
walked the app before (`main` at `900dbd5`) and after (the sprint branch
at its closing act's head, before the persona's own findings were fixed),
held each rebuilt tile against the page its link opens and the API, and
took pictures. It fixed nothing and edited no code.

## Setup

- **Two instances run from source**, each from a worktree of its own with
  a database of its own, both seeded with the review seed
  (`priv/demo/finding_surfaces_seed.exs`). Background fetch off, a local
  API token, no UI password.
- **Browser:** Playwright's Chromium, locale `de-DE`, device scale 1, at
  1200 × 900 and at 393 × 852, light and dark.
- **Screens:** „Überblick“, „Risiko“, a dashboard from each of the themes
  „Rücksetzer“ and „Krypto Lover“, and two dashboards of every rebuilt
  kind at L and at XL, set in the edit mode; at the periods 1J, 1M (the
  minus period: TTWROR −0,2 % with net inflows of +1.500 EUR), Max and
  1W; and in the privacy mode.

## Findings and what became of them

| # | Severity | Finding | Now |
|---|---|---|---|
| 1 | S2 | „Wertentwicklung“ L and XL on the phone, and S, drew the value's course under the TTWROR figure: at 1M the line climbed with a deposit under „−0,2 %“ (`before/` and `after/krypto1m-perf-*.png`). | fixed: the return's course |
| 2 | S3 | „Beitrag je Position“ L at 1200 px cut its line „35 weitere in der Liste“ below the body (`after/contrib-L.png`). | fixed: the count on the footer's line |
| 3 | S3 | „Tops und Flops“ L under „Beitrag“ named no currency on the tile (`before/` and `after/movers-beitrag-L-1200-light.png`). | fixed: „Höchste · in EUR“ |
| 4 | S3, older | „Allokation und Drift“ L says nothing of a plan whose targets sum to 105 %. | polish #1358 |
| 5 | S3, older | „Crash-Chart“ compact dates the running window as ended today (`after/pullbacks393-light-0.png`). | polish #1358 |

Below the cut, older: „Crashes im Vergleich“ L cuts its footer „Preise,
ohne Urteil“ at 1200 px (polish #1358).

## Verdicts, before → after

- **Überblick:** better. The crash, cycle and drift tiles carry a figure
  with its companions, „Tops und Flops“ lists rows, the cycle draws its
  picture; no figure moved (`before/` and `after/overview-1200-light.png`).
- **Risiko:** same (no rebuilt tile).
- **Rücksetzer:** better. The crash chart gains a figure, axes and a
  legend.
- **Krypto Lover:** better at 1200 px; the phone was finding 1.
- **L and XL in the edit mode:** better (`after/uatL-1200-light.png`,
  `after/uatXL-1200-light.png`); finding 2 at L.
- **The minus period and back:** better at 1200 px; the tile text is
  identical once back on 1J.
- **Privacy mode:** better. No amount in any tile's text at either width;
  on `main` the cycle's XL axis showed a percentage of the price.

## Checked against the page and the API

Every rebuilt tile's figures and its course's last point: „Gesamtwert“
and „Wertentwicklung“ (TTWROR, IRR or MWR, net inflows, end value) against
Wealth and `GET /api/v1/performance` at 1J, 1M, Max and 1W; the crash
chart's closes, low, high and running fall against the benchmark's stored
closes; „Crashes im Vergleich“ against the risk page; „Bitcoin-Zyklus“
(day, bands, every n, halvings, last close) against the security's cycle
page; „Beitrag je Position“ against Wealth's „Summe = Ergebnis“. No
console error on any walk.

## Not walked

834 and 760 px, DejaVu Sans and the other accents (the design critic's);
privacy mode in dark; an operator's own category colour and a view
without a plan (not on these dashboards).

## Data

Every name and amount is the synthetic review seed or a dashboard the
persona made. Nothing comes from a real portfolio.
