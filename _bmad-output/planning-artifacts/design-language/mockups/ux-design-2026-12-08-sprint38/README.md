# Planning boards: Sprint 38 — one chart language, the large tiles filled, a size on every screen

Drawn on 2026-12-08 for the Sprint 38 planning PR. The owner, the same
day: the widgets' designs are inconsistent and their charts differ too
much („mal ist es ein Strich in weiß, mal eine einfarbige Fläche, mal die
Typen/Allokationen mit kräftigen Farben ohne Transparenz“); some tiles
show display errors; and on a folding phone the large widgets look small
on the front display, full width unfolded and wide, and small again
unfolded and upright, so whether the web app can serve every format or a
native app should. The owner asked the planning session to look at every
kind's large sizes itself and to decide which information belongs in
which size.

The boards answer ADR-0062's deferred ask of 2026-12-03 (the fuller L and
XL contents, #1579) and write its amendment of 2026-12-08.

The boards' prose is German and addressed to the owner, and the drawn
tiles carry the app's DE labels. The photographs of single tiles are the
documentation's gallery (`docs/assets/widgets/`), which is taken in the
EN locale. Everything else is English.

| File | What it is |
|---|---|
| `01-heute.html` → `01-heute--light.png`, `--dark.png` | **The inventory.** Every kind's L and XL as the running app draws it, with numbered findings: a note that takes a third of a tile, two tiles that draw one picture, half-empty tiles, a tile of words where a picture is expected, four chart idioms, labels cut or across rules, names broken into three and four lines, axes of three kinds, a list without its sum. Nothing to pick. |
| `02-chart-sprache.html` → PNGs | **One chart language**: eight rules, each shown on a tile beside today's photograph. Variant A (recommended): a course is the accent colour with a fading area. Variant B: a course takes its period's sign. The strength of a part's area in three steps (80 % as today, 45 % recommended, 25 %), on the bands and on the ring. |
| `03-inhalt-l-xl.html` → PNGs | **What belongs in L and XL**: every kind drawn in its real size (L 462 × 448, XL 924 × 448 at a 1200 px window) on the six slots, with a table of what changes. |
| `04-bildschirmformate.html` → PNGs | **A size on every screen**: the three width classes as measured, today's „Überblick“ at 393 and 700 px, what a folding phone shows in its three postures, and three variants. A (recommended): a size keeps its content at every width. B: the compact forms stay. C: a native app first. |
| `today/` | The photographs the boards show: the gallery's L and XL of each kind at 1x, and „Überblick“ at 393 and 700 px in the DE locale, all from the running app on the synthetic review seed (`priv/demo/finding_surfaces_seed.exs`), light and dark. The fixed tab bar at the foot is hidden in the 393 px photograph, which is a full page. |
| `board.css` | The boards' stylesheet: the shared `mock-*` chrome, a tile on the anatomy (`tl`, `s-*`), and the chart language's proposal rules (`--chart-*`, `ch-*`, `sbar`, `share`, `sw-*`). |
| `charts.js` | Draws every `.plot[data-chart]` in the page as inline SVG at its box's own size (a course, stacked bands, the cycle), so a plot fills its slot and its type never scales. The gutter is measured from the widest value in the page's own type. |
| `build.js` | Builds the four pages from seeded synthetic series (`node build.js`). |
| `render.js` | Renders each page light and dark at 1300 px and 1x (`node render.js`; Playwright's Chromium), reduced to 256 colours with Pillow. It first names every drawn tile whose content leaves its box and every plot label that leaves its plot, and exits non-zero on one. |

## What looking found

Board 01 carries the photographs. In short:

1. **A note eats the tile.** „Gesamtwert“ L writes its whole note with
   every name: a third of the tile, and the course is pressed into a
   strip.
2. **Two tiles, one picture.** „Gesamtwert“ L and „Wertentwicklung“ L
   draw the same value course.
3. **Half-empty tiles.** A course is a fixed 180 px high and the cycle a
   fixed 960 × 320 drawing, so neither fills its size. „Allokation und
   Drift“, „Bitcoin-Zyklus“, „Erholer nach Crashes“ and „Tops und Flops“
   leave their lower half blank, and „Erholer“ XL uses 40 % of its width.
4. **Words where a picture is expected.** „Bitcoin-Zyklus“ L is a table
   of words; only XL shows the cycle.
5. **Every chart has its own idiom.** The value course is a violet line
   without an area. The crash chart is a line in the text colour on
   opaque red blocks, whose inner block is lighter than the outer one in
   the light theme. The categories are strong opaque areas. The page
   sections (the return chart, the snapshot comparison) already draw a
   line with a faint area. Measured in `app.css`: fill opacities from
   0.04 to 0.8, course lines from 1.2 to 2.2 px.
6. **Labels cut or across rules.** „Synth…“ on the crash chart; on the
   cycle XL the type runs through the halving rules and the bands.
7. **Names broken into three and four lines** in „Crashes im Vergleich“
   and „Abstand zum Hoch“, where two table rows fill half a tile.
8. **Three kinds of axis**: the lowest and highest value inside the
   plot, none at all, and 9 to 10 px monospace.
9. **A list without its sum**: „Beitrag je Position“ L.

**Not a defect:** the one-day drop in the photographs' value course. The
review seed books an outflow on 2026-10-24 and the same inflow on
2026-10-26; the cumulative TTWROR does not move.

## The recommendation

### Board 02, the chart language: A, parts at 45 %

Flip phrases: „Verlauf nach Vorzeichen färben“ (B), „Kategorien kräftig
wie heute“, „Kategorien zarter, 25 %“.

1. **A course** is one line in the accent colour, 2 px, with an area
   under it that fades from 24 % at the line to nothing at the plot's
   foot, and a dot on the last value. An S's miniature is the same
   drawing at 1.5 px, with no axis and no dot.
2. **Parts of a whole** (categories over time, the allocation's ring):
   a large area is a wash of the category's colour at one strength, 45 %, and its
   upper or outer edge is the full colour. Small marks (a share bar, a
   legend's swatch) carry the full colour. A colour never stands alone
   for a name: every area has its row in the legend.
3. **A marked span** (a crash window, an analog band) is a wash, never
   an opaque block: 12 %, a running one 20 %, with an edge at its start
   and its end. Its name stands on the plot only where it fits whole and
   crosses no rule; the line under the plot names every span. What is
   estimated is dashed, and nothing else is.
4. **Horizontal hairlines at round values**, solid. The values stand
   outside the plot, never on the line or the area.
5. **Type in a chart** is the interface's type at 12 px with tabular
   figures, in a text colour. Nothing under 12 px, no monospace, no text
   in a line's colour.
6. **A signed bar** is 6 px high on a track with one zero mark, drawn
   from zero, its free end round. Gain and loss colours belong to
   figures and to these bars, never to a course.
7. **One role, one token**: the course, its area, a part, a span and the
   track each have a named colour (`--chart-series` and its siblings), so
   the colour system (idea I48) later changes values and no drawing.
   While the accent stays the operator's choice of three, a course takes
   it, teal and coral included; that clash with the gain and loss
   colours is I48's to resolve.
8. **A plot fills its slot and its type never scales**: it is drawn at
   its tile's size, not at a fixed size and stretched.

*Why A and not B:* in B a whole dashboard changes colour when a period
falls below zero, and one tile reads red at „1M“ and green at „1J“ though
only the period changed. Red is also the crash windows' colour, so a red
course on a red window cannot be read. In A the colour stays and the sign
is said once, at the figure.

*Why 45 % with an edge:* the app's eight category colours were run
through a colour-distance check on both surfaces (`#ffffff` and
`#131a23`). At full strength every check passes (lightness band, chroma
floor, simulated colour-vision separation, contrast). As a flat wash at
65, 55 or 45 % they fail the chroma floor and the normal-vision floor:
blue and teal come too close. So the full-colour edge carries the
difference and the area is a wash. At 45 % the area still reads as an
area; at 25 % the lines carry almost everything. One note for I48: two
neighbours of the palette separate by only 6.4 under simulated
tritanopia, which is legal only because every part also has its legend
row.

### Board 03, the content of L and XL: as drawn

Flip phrases: „Wertentwicklung L als Wertverlauf“, „Gesamtwert L mit
ganzem Hinweis“, „Bitcoin-Zyklus L ohne Bild“, or a sentence on any tile.

Every figure comes from the read its kind already makes.

| Kind | Size | Figure · line | Companions | Body | Footer |
|---|---|---|---|---|---|
| Gesamtwert | L | the total · the period's TTWROR | the result, the IRR, the cash quote (the M's) | the value's course with its axis, filling the body | the note in brief, the view, „In Vermögen →“ |
| Wertentwicklung | L | the TTWROR · its period | the IRR, the net inflows, the end value | the return's course in percent, from zero | the view, „Ganze Ansicht →“ |
| Wertentwicklung | XL | none · the level and the TTWROR | — | the bands at the tile's full height · the legend as a table, the basis under it | as today |
| Allokation und Drift | L | — | — | actual and target as two share bars · the top level's table · the largest drifts one level down as rows · a one-line note | as today |
| Tops und Flops | L | — | — | the head keeps its switch „Kursrendite · Beitrag“ · seven and seven with their bars · one line for what is left out | as today |
| Beitrag je Position | L | the period's result · its basis | — | the six largest contributions | as today |
| Crashes im Vergleich | L | the benchmark's fall in the newest window · the benchmark and the window | the windows, the lowest in the depot, how many recovered | the table, a name and its dates on a line each | as today |
| Crash-Chart | L · XL | the last close · the benchmark and its date | the first, the lowest and the highest close (XL: and the windows in the period) | the course with its axis and washed windows · the windows' legend | as today |
| Bitcoin-Zyklus | L | the day in the cycle · the security and the halving | the two bands, each with both ends, its window and its n | the cycle in miniature | as today |
| Bitcoin-Zyklus | XL | as L, and the last close | — | the bands at the left · the cycle at the tile's size, its type beside the bands and under the axis | as today |
| Abstand zum Hoch | L | — | — | each name on one line, the distance with a bar, nine rows | as today |
| Erholer nach Crashes | L · XL | — | — | a column per window that has an answer, sharing the full width · up to seven a window (an L with three windows: three) | as today |
| Kennzahlen des Portfolios | M | the volatility · its basis | the maximum drawdown, the risk-adjusted return | — | as today |

Unchanged: „Verkaufsrückblick“ L, „Datenqualität“ L, „Abseits des Ziels“
L, „Beitrag je Position“ XL, „Abstand zum Hoch“ XL, and every S and M
except the miniature's area and „Kennzahlen des Portfolios“ M.

The drawn counts (seven and seven, six, nine) are what fits whole in a
462 × 448 tile in Inter. The build measures them in both fonts and takes
the smaller.

**Which sprint builds what** (the Sprint 38 plan, D-2): Sprint 38 the
chart language and every tile with a plot, and the tiles of the template
„Überblick“ („Allokation und Drift“, „Tops und Flops“, „Crashes im
Vergleich“) with „Beitrag je Position“ L. Sprint 39 the width classes of
board 04, „Abstand zum Hoch“ L, „Erholer nach Crashes“ L and XL,
„Kennzahlen des Portfolios“ M and the axis type of the page sections'
charts.

### Board 04, the display formats: A, in the browser

Flip phrases: „Kompaktformen behalten“ (B), „Native App zuerst“ (C).
**Built by Sprint 39**; decided now, because Sprint 38 already lays out
every L and XL it builds by its tile's own width.

- **A size is one content at every width; the width decides the
  arrangement only.** An XL shows its chart and its legend everywhere:
  side by side where there is room, one under the other where not. A
  kind's separate compact form goes.
- **Under a 600 px window: one column**, each tile as high as its
  content.
- **From a 600 px window to a 720 px dashboard: a grid of two units.** An
  S is one unit wide; an M, an L and an XL are two. The dashboard's order
  stays.
- **From a 720 px dashboard: the 12-column grid, unchanged.**
- **The size switch is offered in every class**, since a size now has an
  effect in each; dragging stays on the 12-column grid.
- So each tile is designed for a range of widths: S 180 to 360 px, M and
  L 288 to 720 px, XL from 288 px to the full width.

*Why not B:* two designs per kind stay, each new kind needs both, the
size switch stays without an effect on a phone, and turning the device
still changes the content and not only the arrangement.

*Why not C now:* the problem is not the browser's. It comes from two
rules of our own (a size does not count off the grid; a middle class of
two free columns), which A removes in CSS. A native app needs the same
table per size first, is a second codebase with its own repository,
release and sign-in, and shows no more on a front display than its width
allows. What reopens it is in idea I53's row.

## How they were drawn

By hand, not from the running app. A drawn tile uses the board's own
classes on the app's tokens (`priv/static/app.css`: the colours, the
type, `--widget-figure-*`, `--surface-radius`); the rules a story adds
are in `board.css` under „the chart language“. The plots are drawn in
the page by `charts.js`.

## Synthetic data only

Every name, figure and series on a drawn tile is invented (`build.js`, a
seeded generator). The photographs show the review seed, which is
synthetic. No portfolio data, no machine detail.

## Rebuilding

```bash
node build.js && node render.js
```

Run from this directory. `render.js` needs Playwright's Chromium (set
`PLAYWRIGHT_CHROMIUM_EXECUTABLE` for another browser); it reduces the PNGs
to 256 colours when python3 with Pillow is available. The photographs
under `today/` are not rebuilt by these scripts: the single tiles are
the gallery's files at half their size, and the two widths of
„Überblick“ were taken by hand from a local review instance.
