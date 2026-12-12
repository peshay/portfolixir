# Planning boards: Sprint 40 — a page shows the context's figure

Drawn on 2026-12-12 for the Sprint 40 planning PR. The architecture
review of 2026-11-24 named three page figures whose fix changes what a
reader sees (R-022, R-023, R-024) and asked for a board before each
(`../../../architecture-review-triage-2026-11-24.md`, section 11, step 3).
R-022 and R-023 are one surface, so the set is two boards. Board 01
writes ADR-0046's amendment of 2026-12-12.

The boards' prose is German and addressed to the owner, and the drawn
surfaces carry the app's DE labels. Everything else is English.

| File | What it is |
|---|---|
| `01-vergleich-diagramm-und-tabelle.html` → `--light.png`, `--dark.png` | **The comparison in the chart and in the table** (R-022, R-023): the „Wertentwicklung“ chart with a benchmark, on „Vermögen“ and as the section on „Bestände“. The table under the chart today, per row (A, recommended) and cumulative with its basis in the head (B); the tooltip of a benchmark whose quotes begin inside the period today, with the benchmark's return and its date (A, recommended) and with the drawn level named a level (B). |
| `02-depot-ohne-einstand.html` → PNGs | **A depot without a cost** (R-024): a security's „Bestände“ tab and its „Übersicht“ tile today, with the partial sum and a note naming the depot left out (A, recommended), and with a dash and its reason (B). |
| `board.css` | The boards' chrome. The tables, the notes and the Overview's tiles are the app's own classes (`data-table`, `data-note`, `overview-metrics`) from `priv/static/app.css`, which each page links. |
| `build.js` | Builds the two pages (`node build.js`). Every name and figure is invented there. |
| `render.js` | Renders each page light and dark at 1300 px and 1x (`node render.js`; Playwright's Chromium), reduced to 256 colours with Pillow. |

## What was run

Nothing on a board is assumed. Each "Heute" was reproduced on `main`
(`91370f2`) on 2026-12-12 by a scratch LiveView test on synthetic
fixtures, removed afterwards; the boards repeat the figures those runs
printed.

- **Table (R-023):** a portfolio whose only holding is its benchmark,
  +10 % in each of two months. The rows read `+10.0%` beside `+10.0%`
  and then `+10.0%` beside `+21.0%`.
- **Tooltip (R-022):** a holding at +5 % on the benchmark's first close,
  the benchmark +10 % after it. The tooltip reads `+17.9% · 1,740.00 EUR
  · <benchmark> +15.5%`; the card and both API routes answer `0.1`.
- **Two depots (R-024):** a USD security, one depot with a cost of
  1,000, one with a EUR-priced acquisition that carries no security
  amount. „Bestände“ reads a total of `2,200.00 USD` and `+100.00`;
  „Übersicht“ reads `Unrealised —`. No note stands in the panel.

The markup of the „Bestände“ table and of the Overview's tiles was read
off the running app on the synthetic review seed
(`priv/demo/finding_surfaces_seed.exs`, DE locale) and redrawn with
invented depots and figures. No photograph of the app is on a board:
the seed holds neither case.

## The recommendation

Flip phrases: „seit Beginn“ (the table by B), „Niveau nennen“ (the
tooltip by B), „Strich“ (the security's total by B).

1. **The table's benchmark column is per row**, by the rule of the
   TTWROR column beside it. A row before the benchmark's first close
   shows „—“; the first row a late benchmark reaches says „ab <date>“.
2. **The tooltip prints the benchmark's return**, the figure the card
   and the API state, with „seit <date>“ when the benchmark begins
   later than the period. The line stays where it is drawn.
3. **A security's unrealised total counts the depots that have a
   cost** and names the others beside the figure, on both tabs.

All data on the boards is synthetic.
