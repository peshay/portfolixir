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
| `build.js` | Writes the five boards; `node build.js --table` prints the content table as drawn. |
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

Moved to `DESIGN.md` once Sprint 34 built it: its amendment of
2026-12-03, „One content per size, a row's shared lines, left out and
never cut, a dashboard renamed and deleted“
([`../../DESIGN.md`](../../DESIGN.md)), carries the table for every kind
the registry offers, the slots, the shared lines and the rule „left out,
never cut“, and lists where the build still differs from board 02. The
boards stay the record of the decision; `node build.js --table` still
prints the table as it was drawn, from `kinds.js`.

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
