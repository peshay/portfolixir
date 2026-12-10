# Planning boards: Sprint 39 — a size is one content on every display

Drawn on 2026-12-10 for the Sprint 39 planning PR. ADR-0062's amendment
of 2026-12-08 (point 3; board 04, variant A, of
`../ux-design-2026-12-08-sprint38/`) decided that a size is one content in
every width class and left the build to Sprint 39. These boards answer
what that decision left open: how a large tile arranges itself at 288 to
440 px. They write ADR-0062's amendment of 2026-12-10.

The boards' prose is German and addressed to the owner, and the drawn
tiles carry the app's DE labels. Everything else is English.

| File | What it is |
|---|---|
| `01-heute-und-prototyp.html` → `--light.png`, `--dark.png` | **Today and the trial.** The planning session tried variant A on the running app before planning it. „Überblick“ at 393 and 700 px, today beside the trial; the measurement; what works unchanged; seven numbered findings, each with its pair of photographs; the three tiles board 03 of 2026-12-08 still owes, as they are; the page section's axis. Nothing to pick. |
| `02-schmale-anordnung.html` → PNGs | **The narrow arrangement**: six rules, each drawn on a tile at 359 px in the phone's type. Rule 1 holds the one real choice: a list shows its size's count at every width (A, recommended) or is shortened on a phone (B). |
| `photos/` | The photographs board 01 shows, from the running app on the synthetic review seed (`priv/demo/finding_surfaces_seed.exs`), DE locale, light and dark, at 1x. `heute-*` is the app as it is; `prototyp-*` is the app with the trial's stylesheet below. Long pages are cut at 1,500 px, tall tiles at 900 px. The fixed tab bar at the foot is hidden. |
| `board.css` | The boards' stylesheet: their chrome, and a tile drawn on the widget anatomy, as high as its content. |
| `build.js` | Builds the two pages (`node build.js`). The drawn course comes from a seeded generator. |
| `render.js` | Renders each page light and dark at 1300 px and 1x (`node render.js`; Playwright's Chromium), reduced to 256 colours with Pillow. It first names every drawn tile whose content leaves its box and every photograph that did not load, and exits non-zero on one. |

## The trial

A throwaway instance on the review seed, with four throwaway dashboards
holding every registered kind in every grid size (39 tiles) beside the
five starters. In the browser only, this stylesheet was added to the
page; no file of the app was changed:

```css
@container dashboard (width < 720px) {
  .widget__wide { display: grid !important; }
  .widget__compact { display: none !important; }
  .dashboard-grid { columns: auto !important; display: grid !important; grid-template-columns: 1fr !important; gap: 0; }
}
@media (min-width: 600px) {
  @container dashboard (width < 720px) {
    .dashboard-grid { grid-template-columns: 1fr 1fr !important; }
    .dashboard-grid > .dashboard-widget { grid-column: span 2; }
    .dashboard-grid > .dashboard-widget.widget--s { grid-column: span 1; }
  }
}
```

Each dashboard was opened at 360, 393 and 700 px, and each tile was
measured: whether any element of its body stands outside the tile's box,
whether the tile scrolls sideways, and whether any text is drawn under
12 px.

| Window | Stand whole inside their tile | Something leaves the tile | Text under 12 px |
|---|---|---|---|
| 393 px, one column | 28 of 39 | 11: „Gesamtwert“ L, „Wertentwicklung“ L, „Tops und Flops“ L, „Abstand zum Hoch“ L and XL, „Erholer nach Crashes“ L and XL, „Beitrag je Position“ XL, „Crash-Chart“ L and XL, „Bitcoin-Zyklus“ XL | „Tops und Flops“ L |
| 700 px, two units | 36 of 39 | 3: „Gesamtwert“ L, „Wertentwicklung“ L, „Beitrag je Position“ XL | „Tops und Flops“ L, „Allokation und Drift“ L |
| 393 px, „Bestände“ (six sections) | 2 of 6 | 4: „Wertentwicklung“, „Beitrag je Position“, „Positionen“, „Verrechnungskonten“ | „Beitrag je Position“ |

**What the trial does not show:** the phone's step of the type tokens.
The grid's form is drawn in the grid's type (13 to 14 px); both narrow
classes keep 15 to 17 px, so a built tile holds fewer characters a line
than its photograph. The drawn tiles of board 02 are set at the phone's
step.

## The recommendation

### Board 02: as drawn, lists by A

Flip phrases: „am Telefon kürzen“ (lists by B), „Lücke lassen“,
„Diagramm flacher“, „Diagramm höher“, or a sentence on a tile.

1. **A list shows its size's count at every width.** „Tops und Flops“ L
   is seven and seven, one half under the other.
2. **A plot off the grid has a height of its own**: 56 % of its tile's
   width, at least 160 and at most 280 px, for every plot of an L or an
   XL.
3. **A table becomes rows**: the name on one line, the leading figure
   beside it, the others on a second line. No column is dropped.
4. **What stands side by side stands one under the other under a tile
   width of 440 px.** A switch a kind keeps chooses one body at every
   width.
5. **On the grid of two units a lone S takes both.**
6. **The phone's type stays** in both narrow classes.

*Why A and not B for lists:* B makes a list's length follow the width,
so an L shows less on a phone than on the grid, and a folding phone
changes the content when it is opened and not only the arrangement. That
is what the decision of 2026-12-08 removes. Board 04 of that day sketched
three and three in a margin note; the amendment of 2026-12-10 withdraws
the note.

*Why 56 %:* at a tile of 359 px it gives a plot of 200 px, the height the
course has on the grid's L within a few pixels, and at the unfolded
phone's 660 px it stops at 280 px, so a course does not fill the screen.

**The sections („Zeile“, „ganze Breite“) are not part of this.** A
section has no size that decides its content; its narrow form is its
table as a list, and four of six need work of their own.

## How they were drawn

Board 01 is photographs. Board 02 is drawn by hand: a tile uses the
board's own classes on the app's tokens (`priv/static/app.css`: the
colours, the type, the `--chart-*` tokens Sprint 38 added). The tile
„Prototyp · ohne die Regel“ under rule 2 is drawn broken on purpose.

## Synthetic data only

Every name, figure and series on a drawn tile is invented (`build.js`).
The photographs show the review seed, which is synthetic. No portfolio
data, no machine detail.

## Rebuilding

```bash
node build.js && node render.js
```

Run from this directory. `render.js` needs Playwright's Chromium (set
`PLAYWRIGHT_CHROMIUM_EXECUTABLE` for another browser). The photographs
under `photos/` are not rebuilt by these scripts; they were taken by hand
from a local review instance.
