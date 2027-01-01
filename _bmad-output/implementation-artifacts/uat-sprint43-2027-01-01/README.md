# Sprint 43 closing act — UAT walk (the operator), 2027-01-01

The operator's walk of plan D-5, lens 4 (`sprint-plan-2026-12-31-sprint43.md`),
on the synthetic review seed with a coin whose next low's band is past. The
head is the branch after lens 3's fixes; Playwright's Chromium, locale `de-DE`,
1200 x 900 and 393 x 852. Synthetic data only. Pictures at 64 colours.

| Step | 1200 px | 393 px |
|---|---|---|
| 1. Build a dashboard, make it the first in the menu | **PASS**, 13 clicks after creating it | **PASS with a finding** (F-5), 16 taps |
| 2. Is a figure told twice? | **PASS**: the total stands once; TTWROR stands on three widgets | the same |
| 3. Keep value by category, reload, open a second browser, undo | **PASS**, 3 clicks; a switch alone stores nothing | **PASS** |
| 4. How many units close the drift | **PASS with findings** (F-1, F-2), 2 clicks | **PASS with a finding** (F-2), 2 taps |
| 5. Say what the cycle's two bands rest on | **PASS with a finding** (F-4) | the same |
| 6. The same figures over the API | **PASS with a finding** (F-3): total, class shares, weights, unit prices and bands agree, the classes and the cash add up to the cent | – |

## Findings

| | Severity | What | What became of it |
|---|---|---|---|
| F-1 | S2 | One category has two shares on one page: „Wertentwicklung“ reads every portfolio, the drift one, and its footer left that out at 1200 px | the portfolio stands first in the footer |
| F-2 | S2 | A category and its subcategories point opposite ways where the plan's targets do not add up, and the tile says nothing | the open level names both sums, from the read |
| F-3 | S2 | The API's units carry the drift's sign, the screen the opposite one; the payload and the handbook did not say so | the computation basis and the handbook say it |
| F-4 | S3 | The cycle tile does not say what „vorläufig“ means, nor that the ways to the next top disagree | its ⓘ says both |
| F-5 | S3, older | An empty dashboard in the edit mode on a phone has no way to add a widget and no hint | a line on #1358; the handbook names the way |

**As the operator:** two clicks to a quantity with its price and its date, and
the line that names a category far off target one level down, are what was
missing. Still much: TTWROR on three widgets of this dashboard, and six
decimals on a quantity.

| Files | Step |
|---|---|
| `1-*`, `1b-393` | the dashboard built; its empty start on the phone |
| `2-*` | „Kennzahlen“ beside „Gesamtwert“ |
| `3-*` | the whole dashboard with the kept view |
| `4-*`, `4b-1200` | a security's units; the level above them |
| `5-*` | the cycle tile |
