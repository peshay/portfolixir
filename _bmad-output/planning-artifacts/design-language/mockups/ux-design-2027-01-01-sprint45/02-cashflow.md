# Board 02: „Cashflow“ as a dashboard

Drawn on 2027-01-01 for Sprint 45, lane C (ADR-0062's second amendment of that
day; issue #1611). Its prose is German and addressed to the owner, and the
drawn tiles carry the app's DE labels. Every figure is synthetic.

| File | What it is |
|---|---|
| `02-cashflow.html` → `--light.png`, `--dark.png` | The five sections in „Zeile“, each at the 924 px a screen of 1200 leaves and at the 359 px of a phone, in the order of the starter; a year is open in the first two. |
| `02-cashflow.css` | The board's stylesheet on the app's tokens. |
| `02-cashflow.build.js` | Builds the page (`node 02-cashflow.build.js`). |
| `02-cashflow.render.js` | Renders it light and dark and names every tile whose content leaves its box. |

## What it settles

- **A phone draws a year as a row, not as four columns.** Seven-digit amounts
  in four columns fit 325 px only in Inter at 12 px; in the fallback font they
  need 349 px. A row (the year and its sum, the parts under it) is the form
  every other section's table has there (DESIGN.md, the amendment of
  2026-12-13).
- **The months run from January to December under a year, the years from the
  newest down.** The plot beside them reads from left to right, so an open
  year's rows and bars have one order; the running year would otherwise begin
  with its months to come.
- **Withdrawals hang under the zero line** and the net is a stroke across the
  month's two bars: both directions stay comparable and the net is not a third
  bar.
- **The list per position drops from eight columns to six.** Gross, tax and
  net stand in the base currency; a payment in another currency keeps its own
  net under it.

## What is drawn and not decided

- The names, dates and amounts are synthetic, and so is how many rows a list
  shows before „Alle … anzeigen“.
