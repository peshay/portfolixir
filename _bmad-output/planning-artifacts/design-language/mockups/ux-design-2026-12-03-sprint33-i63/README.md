# Planning boards: Sprint 33, I63 — one content table per size, lines across a row

Drawn on 2026-12-03 for idea I63: the owner found the old Overview cards
„besser aligned“ than today's „Überblick“. The boards compare the two,
name the slots every kind fills in each grid size, draw two ways to keep
those slots on shared lines across a row, and show the template
„Überblick“ and the theme „Rücksetzer“ as recommended. They build on
ADR-0062 and its amendments of 2026-11-25 (Apple's sizes S 3×2, M 6×2,
L 6×4, XL 12×4, fixed 7rem rows, „Zeile“ 12×1 at its content's height;
„each size shows more of the same“) and 2026-12-02 (the grid drawn from a
720 px dashboard, 720–900 px the narrower grid where rows grow, one column
under 600 px; titles wrap and are never cut; an S on the narrower grid
draws its short form).

UI labels are German, as the app's DE locale shows them; everything else
is English.

| File | What it is |
|---|---|
| `01-vorher-heute.html` → `01-vorher-heute--light.png`, `--dark.png` | The old Overview (the total card, the warning box and the KPI strip, photographed in the Sprint 30 UAT, light only) against today's „Überblick“ at the desk (1164 px), on the narrower grid (827 px) and further down the page, with guide lines at the first tile's title, figure, line and footer, and ten numbered findings. |
| `02-inhalt-je-groesse.html` → `02-inhalt-je-groesse--light.png`, `--dark.png` | The content table: every kind in every grid size it offers, drawn with its slots marked (① title line, ② figure, ③ its line, ④ companions or the course in miniature, ⑤ course or list, ⑥ footer), each size with its slot sentence, and which sizes are added (+ M for four kinds) and why. The kinds drawn only at „Zeile“ are listed at the end. |
| `03-linien-ueber-die-reihe.html` → `03-linien-ueber-die-reihe--light.png`, `--dark.png` | The two ways to keep the slots on one line across a row: A, CSS subgrid over five tracks per 7rem row (recommended), and B, fixed offsets per tile. The rows S S M and M over S S beside L, at the desk, on the narrower grid (where a title wraps) and at 390 px, light and dark; guide lines follow the first tile of each row. |
| `04-ueberblick-ruecksetzer.html` → `04-ueberblick-ruecksetzer--light.png`, `--dark.png` | The template „Überblick“ and the theme „Rücksetzer“ today (photographs) and as recommended, at the desk (at 50 %) and at 390 px (1 : 1, the start of the page). |
| `05-weglassen.html` → `05-weglassen--light.png`, `--dark.png` | Rule (3), „left out, never cut“: one example per size (S, M, L, XL), today's breaking or cutting on the left, the recommendation on the right with what was left out labelled; how it works (wrap-and-clip for parts and companions, container queries for whole slots and table columns) and what the width walk measures. |
| `heute-ueberblick-1440-*.png`, `heute-ueberblick-1100-*.png`, `heute-ueberblick-390-*.png`, `heute-ruecksetzer-1440-*.png`, `heute-ruecksetzer-390-*.png` | The running app (commit `c9161b7`) on the synthetic review seed, light and dark, each cut to the dashboard grid: „Überblick“ at windows of 1440, 1100 and 390 px, the theme „Rücksetzer“ at 1440 and 390 px. |
| `vorher-uebersicht-2026-11-19.png` | The old Overview, cut from the Sprint 30 UAT photograph `../../../../implementation-artifacts/uat-sprint30-2026-11-19/01-light-overview-own-inter-no-inter-installed.png` and halved. |
| `real-app/today.js`, `real-app/today.json` | Photographs the dashboards (walking the page down first, so every widget below the fold has drawn its body) and records the measured boxes of each tile's title, figure, line and footer, which board 01's findings quote. |
| `kinds.js` | The 19 kinds: their German titles, today's and the recommended sizes, the slots each size fills (the drawing and the English sentence of the content table), and the synthetic series. |
| `build.js` | Writes the five boards; `node build.js --table` prints the content table below. |
| `render.js` | Renders the boards to PNG at 1x, light and dark, reduced to 256 colours. |
| `board.css` | The shared `mock-*` rules, then the slot colours and markings, the two surfaces (A and B), the wrap-and-clip rules and the photograph frames. |

## What drawing it found

* **The old strip was aligned because every cell filled the same three
  parts.** Label, figure and line stood on three shared lines; the total
  card had the same three parts, larger. Today only the title shares a
  line: below it, two S tiles show a figure, two show a list, and footers
  stand at three heights (161, 183 and 183 px at the desk; 171, 194 and
  212 px on the narrower grid).
* **The width decides the content today, not the size.** The same S
  shows a list at the desk and its short form on the narrower grid
  (12-02, point 5). The content table makes the short form the S
  everywhere and gives the list to a new M, so a size means one content at
  every width; the phone draws the size's own slots in one column.
* **Four kinds need an M, none loses a size.** Datenqualität, Fällig,
  Abseits des Ziels and Tops und Flops get an M (the list today's desk S
  crams in); Snapshots M gains companions, because today it only adds a
  name, a size that adds nothing.
* **Text is cut where it should be left out.** „Nicht in der Summe:
  3 V…“, „5 bei ±5 pp od…“ and the sale review's warning stand half
  there; on the narrower grid „EUR“ slides under the figure and lines take
  three lines. Rule (3) as drawn: parts of a line and companions wrap away
  whole, whole slots and table columns drop by container query in the
  order the table names, and only a name may end in „…“.
* **Subgrid holds what fixed offsets only promise.** At the desk A and B
  look the same; once a title wraps (the narrower grid, DejaVu Sans, a
  warning line in a footer), B moves that one tile and the row falls
  apart, A moves the whole row.
* **Kennzahlen overlaps Gesamtwert.** `wealth_key_figures` S and M show
  the total and its companions as `total_value` S and M do. Recorded, not
  changed: removing Kennzahlen S is not part of the minimal change.

## The content table

Compact: which sizes each kind offers (● kept, **+** added; no size is
removed).

| Kind | S | M | L | XL | Zeile |
|---|:-:|:-:|:-:|:-:|:-:|
| Gesamtwert | ● | ● | ● |  |  |
| Datenqualität | ● | **+** | ● |  |  |
| Fällig | ● | **+** |  |  |  |
| Abseits des Ziels | ● | **+** | ● |  |  |
| Wertentwicklung | ● |  | ● | ● | ● |
| Tops und Flops | ● | **+** | ● |  |  |
| Snapshots | ● | ● |  |  |  |
| Allokation und Drift |  |  | ● |  |  |
| Crashes im Vergleich |  |  | ● |  |  |
| Bitcoin-Zyklus |  |  | ● | ● |  |
| Verkaufsrückblick |  |  | ● |  | ● |
| Abstand zum Hoch |  |  | ● | ● |  |
| Crash-Chart |  |  | ● | ● |  |
| Erholer nach Crashes |  |  | ● | ● |  |
| Kennzahlen des Portfolios |  | ● |  |  | ● |
| Klumpenrisiko | ● |  |  |  | ● |
| Kennzahlen | ● | ● |  |  | ● |
| Beitrag je Position |  |  | ● | ● | ● |
| Verrechnungskonten | ● |  |  |  | ● |

Drawn only at „Zeile“, unchanged: summary_line, allocation,
snapshot_comparison, snapshot_list, own_rules, crash_section,
top_holdings, asset_class_limits, data_notes, positions.

The slots per size (h title line, f figure, l its line, c companions or
the course in miniature, b course or list, ft footer; every size also has
h):

| Kind (`key`) | Today | Recommended | S | M | L | XL |
|---|---|---|---|---|---|---|
| Gesamtwert (`total_value`) | S M L | S M L | f the total and its currency · l the period's TTWROR · c the value's course in miniature (no axis) · ft the warning line, „In Vermögen“ | S, and c three companions: the period's result, IRR, cash quote (the old strip's cells) | M, and b the value's course over the period with its axis | — |
| Datenqualität (`data_quality`) | S L | S M L | f the count of findings · l the most severe finding, short · ft „Prüfen“ | S with l the counts by severity, and c the three most severe as counted lines (today's desk S) **(new)** | M, and b every finding with its sentence, what it does to the total under it | — |
| Fällig (`due`) | S | S M | f the next date · l its security (a name, the one text that may end in „…“) · ft „+n weitere“ | S with l its kind of event, and c the next three dates, each with its security **(new)** | — | — |
| Abseits des Ziels (`off_target`) | S L | S M L | f the count of categories · l the threshold · ft „In Vermögen“ | S with the plan in l, and c the three largest drifts in pp **(new)** | M, and b every category with its drift as a bar and in money | — |
| Wertentwicklung (`performance`) | S L XL (+ Zeile) | S L XL (+ Zeile) | f the period's TTWROR · l its basis (TTWROR, the view) · c the course in miniature · ft „Ganze Ansicht“ | — | S, and c lowest value, highest value, IRR · b the value's course with its axis | L, and b the course stacked by category with its legend table (Wert, Anteil, Veränd.) |
| Tops und Flops (`movers`) | S L | S M L | f the highest price return · l its name · c the lowest as one row · ft „In Vermögen“ | no figure: b from the figure's line, the three highest and the three lowest price returns with their bars **(new)** | M with the switch Kursrendite / Beitrag in h, five and five, and what is left out as a line | — |
| Snapshots (`snapshots`) | S M | S M | f the real TTWROR since the latest snapshot · l its date and how many · c the course in miniature · ft „Vergleichen“ | S with the snapshot's name in l, and c the frozen holdings' return, the costs since, what is left out (today M only adds the name: a size that adds nothing) | — | — |
| Allokation und Drift (`allocation_drift`) | L | L | — | — | no figure: b from the figure's line, the top level's table (Ist, Soll, Drift, ≈ zum Soll) · ft the plan, „Ziele bearbeiten“ | — |
| Crashes im Vergleich (`crashes`) | L | L | — | — | f the newest window's fall · l its name, start and state · c the lowest held return over it, recovered · b the windows' table · ft the benchmark, „Alle Fenster“ | — |
| Bitcoin-Zyklus (`bitcoin_cycle`) | L XL | L XL | — | — | f the next low's window, both ends · l its price range, n and state · c the next top's window and range · ft „Ganze Ansicht“ | L, and b the cycle chart with the halvings and both bands |
| Verkaufsrückblick (`sale_review`) | L (+ Zeile) | L (+ Zeile) | — | — | no figure: b from the figure's line, the five newest closed trades · ft the warning line, „Alle Trades“ | — |
| Abstand zum Hoch (`distance_to_high`) | L XL | L XL | — | — | no figure: b the held securities by their distance to the 52-week high, with the largest drawdown | L with more rows and the names whole |
| Crash-Chart (`crash_chart`) | L XL | L XL | — | — | f the last close · l the benchmark and its date · c the first, lowest and highest close · b the closes with the windows shaded | L, and b each window named on the chart |
| Erholer nach Crashes (`rebounders`) | L XL | L XL | — | — | no figure: b the last three ended windows side by side, three rebounders each with their bars | L with five each |
| Kennzahlen des Portfolios (`key_figures`) | M (+ Zeile) | M (+ Zeile) | — | f the volatility · l its basis · c the maximum drawdown and the risk-adjusted return · ft „Risiko“ | — | — |
| Klumpenrisiko (`concentration`) | S (+ Zeile) | S (+ Zeile) | f the HHI · l its band · c the band's track · ft „Risiko“ | — | — | — |
| Kennzahlen (`wealth_key_figures`) | S M (+ Zeile) | S M (+ Zeile) | f the total incl. cash · l its split into securities and cash · ft „Vermögen“ | S, and c the period's result, TTWROR and IRR | — | — |
| Beitrag je Position (`contribution`) | L XL (+ Zeile) | L XL (+ Zeile) | — | — | f the period's result (the table's sum row) · l its basis · b the five largest contributions with their bars | L with eight in two columns, each with its start and end value |
| Verrechnungskonten (`cash_accounts`) | S (+ Zeile) | S (+ Zeile) | h headed „Cash“ (as today) · f the view's cash · l how many accounts and the cash quote · ft „Konten“ | — | — | — |

## The recommendation

**Variant A, CSS subgrid** (flip: „feste Abstände“, variant B). Each 7rem
unit row of the grid carries five named tracks (`h`, `f`, `l`, `c`, and a
flexible rest); a tile is a subgrid over the tracks of the rows it spans,
so tiles that start on the same row share their title, figure and line,
and tiles that end on the same row share their footer. It keeps the lines
when a title wraps, in any font and with a warning line, which B only
does while every slot has its planned height. Subgrid runs in every
current browser (Chromium 117, Safari 16, Firefox 71).

Its limits, as board 03 states them: the 7rem rows hold from a 900 px
dashboard because the content table keeps each head to one line, which the
width walk measures; on the narrower grid (720–900 px) a row grows with
its head, as rows there grow already; „Zeile“ is no subgrid and keeps its
content's height; a body that spans tracks must not size them
(`contain: size`); under 720 px there is no grid and each tile places its
own slots with the same track names.

The template „Überblick“ (flip: „Überblick-Raster wie bisher“):
Gesamtwert S → M, Fällig S → M and Snapshots S → M, so no cell stays empty
and the first row (Gesamtwert M, Datenqualität S, Abseits des Ziels S)
reads like the old strip. „Rücksetzer“ keeps its layout.

## Synthetic data only

The photographs show the running app on the synthetic review seed
(`priv/demo/`), with the two theme dashboards stored in a throwaway review
database; the old Overview is the Sprint 30 UAT photograph of the same
seed. Every other name and figure on the boards is invented: generic or
invented security names, seeded random walks, invented windows and dates.
No portfolio figure, name or machine detail appears. The colours, type and
tokens are today's (`app.css`, linked by relative path).

## Rebuilding

```bash
node real-app/today.js 1 6   # only to re-photograph: needs the review seed at port 4003
node build.js
node render.js               # or: node render.js 04 05
```

`today.js` takes the dashboard ids of „Überblick“ and „Rücksetzer“ on the
local review instance (`priv/demo/README.md`) and blocks every request to
another host. `render.js` needs Playwright's Chromium; it reduces the PNGs
to 256 colours when python3 with Pillow is available.
