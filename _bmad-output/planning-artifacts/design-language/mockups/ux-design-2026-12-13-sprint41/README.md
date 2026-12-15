# Planning boards: Sprint 41 — a section is one content on every display

Drawn on 2026-12-13 for the Sprint 41 planning PR. ADR-0062's amendment
of 2026-12-10 (point 7) left the sections („Zeile“) out of the rule that
a size is one content in every width class, and deferred their narrow
form to the pass that adds widgets (#1598). These boards answer that ask,
and draw the two tabs of „Vermögen“ this sprint turns into starter
dashboards: „Steuern“ and „Prognosen“. They write ADR-0062's amendment of
2026-12-13.

**Board 04 was added on 2026-12-15**, after the plan was merged, at the
owner's word that a widget should stand for itself (idea I67). It
replaces the link „Ganze Ansicht →“ in the foot of the tiles boards 02
and 03 draw; the rest of those boards stands. By the plan as recut that
day, „Steuern“ and „Prognosen“ (board 03) are built in Sprint 42.

The boards' prose is German and addressed to the owner, and the drawn
tiles carry the app's DE labels. Everything else is English.

| File | What it is |
|---|---|
| `01-heute.html` → `--light.png`, `--dark.png` | **Today.** The 16 sections of the five starters, measured at 393 and 1200 px on `main` (`a3107aa`): four show less on a phone, four scroll a table sideways inside their tile, eight are one content already. Photographs of the clearest cases, and of „Steuern“ and „Prognosen“ as they are. Nothing to pick. |
| `02-schmale-zeile.html` → PNGs | **The narrow section.** The one choice: a section is one content in every width (A, recommended) or keeps its short form (B, today), drawn on „Beitrag je Position“ at 359 px in the phone's type; then the six rules of A, drawn on three more sections. |
| `03-steuern-und-prognosen.html` → PNGs | **„Steuern“ and „Prognosen“ as dashboards**, at 1200 px and 393 px. The one choice: where the tax year comes from (A, the widget's own switch, recommended; B, the top bar's period). Two widgets for „Prognosen“, one read each. |
| `04-widget-fuer-sich.html` → PNGs | **A widget stands for itself** (2026-12-15, I67). Today: the 27 widgets of the five starters, 25 with a link in the foot that leads elsewhere, under nine labels, with where each leads; three photographs. The one choice: „Vergrößern“ opens a widget's full size in place (A, recommended) or the link goes with nothing in its place (B). The full size drawn on „Wertentwicklung nach Kategorien“ at 1200 and 393 px: the plot across the width, its table under it. |
| `photos/` | The photographs boards 01 and 04 show, from the running app on the synthetic review seed (`priv/demo/finding_surfaces_seed.exs`), DE locale, light and dark, at 1x. A section is photographed as its tile; a tile taller than 900 px is cut there, a page at 1,500 px. The fixed tab bar at the foot is hidden. |
| `board.css` | The boards' stylesheet: Sprint 39's chrome and tile, plus a section drawn on the grid and the row form of a table. |
| `build.js` | Builds the four pages (`node build.js`). |
| `render.js` | Renders each page light and dark at 1300 px and 1x (`node render.js`; Playwright's Chromium), reduced to 256 colours with Pillow. It first names every drawn tile whose content leaves its box and every photograph that did not load, and exits non-zero on one. |

## The measurement

A local instance of `main` (`a3107aa`) on the review seed, its five
starters stored by the boot. Each section tile was opened at 393 and at
1200 px and counted: the table heads shown, the rows, the figures with
decimals, the words, and whether any element scrolls sideways inside the
tile. Nothing of a section stands outside its tile today and no page
scrolls sideways: that is the short form's work.

| Finding | Sections | 393 px against 1200 px |
|---|---|---|
| Shows less | „Beitrag je Position“ | 5 rows with a bar against 10 with six columns and the rows no position owns; 6 figures against 75 |
| | „Größte Einzelpositionen“ | 3 of 5 columns: asset class and value left out; 12 figures against 22 |
| | „Eigene Regeln“ | 3 of 4 columns, the limit squeezed under the measured figure |
| | „Kennzahlen“ (Bestände) | 11 figures against 12: the value bridge without its „Ergebnis“ |
| A table scrolls sideways in its tile | „Wertentwicklung“ (its table), „Allokation“ (the drift table), „Vergleich gegen einen Snapshot“, „Snapshot-Liste“ | the same content, read only with a swipe |
| One content already | „Crashes“, „Datenhinweise“, „Positionen“, „Verrechnungskonten“, the summary line, „Kennzahlen des Portfolios“, „Klumpenrisiko“, „Anlageklassen-Obergrenzen“ | the same figures and rows; „Crashes“ already sets its table as rows |

## The recommendation

### Board 02: A

Flip phrases: „Kurzform behalten“ (B), or a sentence on a section.

A section is one content in every width class, arranged by the rules of
2026-12-10: a table is rows (the name and its leading figure on one line,
the other columns as pairs on the second, a status mark where the table
leads with one), a list shows the rows it shows on the grid, „Daten als
Tabelle“ is rows too, a section's switches wrap under its title, a plot
takes rule 2's height. The short forms go.

*Why A:* with B, one dashboard shows other figures on a phone than at the
desk, and a folding phone changes its content when it is opened; the
decision of 2026-12-08 removed that for the sizes, and nothing about a
section makes it right there. „Crashes“ shows the rows on the running app
today.

### Board 03: as drawn, the tax year by A

Flip phrases: „Steuerjahr aus dem Zeitraum“ (B), „Prognosen als ein
Widget“, or a sentence on a widget.

*Why A:* a tax year is the year of a bank's statement, issued after the
year ends. On 13.12.2026 the top bar's „1J“ ends in 2026, for which no
statement exists yet, so B would open the widgets empty on the period
nearly every dashboard carries. The page's switches already answer it.

### Board 04: A

Flip phrases: „ohne Vergrößern“ (B), „XL auch“ (the XL tile sets its
table under its plot too), or a sentence on a widget.

Measured on `main` (`f4ce542`) on the review seed, at 1200 px: 27
widgets on the five starters, 25 with a link in the foot.

| Label | Widgets | Leads to | What stands there |
|---|---|---|---|
| „Ganze Ansicht →“ | 15 | Wealth, Risk, Snapshots, the security's page | the same section again |
| „In Vermögen →“ | 3 | Wealth | sections that are widgets |
| „Alle Fenster →“ | 1 on the starters (`crashes`); `crash_chart` and `rebounders` carry it too | Risk | the section „Crashes“, a widget |
| „Alle Trades →“ | 1 | Cash flow | „Nach dem Verkauf“, not a dashboard yet |
| „Ziele bearbeiten →“, „Regeln bearbeiten →“, „Neuer Snapshot →“, „Vergleichen →“, „Wertpapiere prüfen →“ | 5 | a form or a worklist | what a widget cannot do: create, change, delete |

A widget's foot no longer leads elsewhere; „Vergrößern“ in its head
opens its full size in the dashboard, over the whole width and as high
as its content, not stored. The full size draws the kind's section where
it has one, else its largest content. A plot runs across the width with
its table under it, in the full size and in every section. A link stays
where it leads to a form, named for what is done there.

*Why A:* 19 of the 20 links in the first four rows lead to content that
a widget already draws, so the way there is a detour; „Alle Trades →“
leads to Cash flow, which stays in the menu until it is a dashboard
(Sprint 42). The five of the last row lead to what a read cannot do
(ADR-0062 §1). *Why not B:* a look at
more would rebuild the dashboard each time, and on a phone, where every
tile is as wide as the window, „Wertentwicklung“ L would have no way to
its table.

## How they were drawn

Board 01 is photographs, and so is board 04's ①. Boards 02 and 03 and
the rest of board 04 are drawn by hand: a tile uses
the board's own classes on the app's tokens (`priv/static/app.css`).
Option B on board 02 is today's short form, drawn as it is.

## Synthetic data only

Every name and figure on a drawn tile is invented (`build.js`). The
photographs show the review seed, which is synthetic. No portfolio data,
no machine detail.

## Rebuilding

```bash
node build.js && node render.js
```

Run from this directory. `render.js` needs Playwright's Chromium (set
`PLAYWRIGHT_CHROMIUM_EXECUTABLE` for another browser). The photographs
under `photos/` are not rebuilt by these scripts; they were taken from a
local review instance.
