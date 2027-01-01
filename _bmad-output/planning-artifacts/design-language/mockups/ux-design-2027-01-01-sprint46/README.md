# Board: Sprint 46, the widgets on one set of rules

Drawn on 2027-01-01, after the owner went through a draft of every widget and
answered it the same day: the ring stays, the falls are a list with names, the
Bitcoin cycle is wanted wide with its chart, the rest as drafted. ADR-0062's
third amendment of 2027-01-01 decides what changes; this board decides the
form. Its prose and labels are German, every name and figure is synthetic.

| File | What it is |
|---|---|
| `01-widgets.html` → `--light.png`, `--dark.png` | The widgets of a full dashboard at 348 px (a phone, a folding phone closed) and at 683 px (the folding phone open beside the menu; half tiles at 341 px). |
| `02-hinzufuegen.html` → … | „Widget hinzufügen“ with a preview, on a phone and from 900 px, and without data. |
| `03-zeilen.html` → … | The sections that write several values per entry: a table from 600 px, an entry that opens below it. And a value against a limit. |
| `01-widgets.js`, `data.js`, `board.css` | The drawn widgets, their synthetic data, the styles on the app's tokens. |
| `render.js` | Renders the pages (`node render.js [page]`; Playwright's Chromium). It names every drawn thing that leaves its widget and every table column whose figures end at different edges, and exits non-zero on one. |

## The eight rules

1. **Name left, figure right.** The figures of a group end at one edge.
2. **No figures in running text.** Two values are two columns or two rows.
3. **The unit once**, in the head, not behind every figure. A single large
   figure keeps its own.
4. **An overview shows no cents.** The exact amount stands in „Daten als
   Tabelle“, in the opened entry and in the figure's tooltip.
5. **A true minus** („−“), as wide as the plus.
6. **One scale per list**, and every bar starts at the same place.
7. **Even grids:** two, three or four equal columns; no single value alone in a
   second line.
8. **One spelling:** „+9,0 %“ with its space, „Pp“ in German, „pp“ in English.

## What it decides beyond the rules

- **01 ⑥ and ⑨ take a „Zeile“.** From 900 px an XL is 496 px high, which holds a
  large plot or a table, not both. L and XL keep the key figures and the plot.
- **01 ⑦, one row per year at every width.** Under 600 px a cell carries its
  colour alone and the tapped month is read under the grid. *Why:* twelve
  figures of 12 px do not fit 348 px, and two rows per year made the widget
  about 1,000 px high. This replaces the two rows of six of Sprint 45's board.
- **02, a drawn sign per form and not a small photograph.** *Why:* a photograph
  ages with every change of its widget, in two themes and two languages.
- **03, the entry opens in place**, one at a time or several, with the keyboard
  too; the phone's one figure is the one the list is sorted by.

Not taken: gauges, radar charts, a second ring, a sideways scroll on a phone.
