# Sprint 46 — every widget on one set of rules, seen before it is added

**Status: ADOPTED by the owner's order in the session of 2027-01-01.** The owner
read a draft of all 39 widgets, answered it in three rounds (the ring stays; the
falls as a list with names, durations and recoveries; the Bitcoin cycle wide,
with its chart) and agreed to „erst die sieben Fehler als kleinen PR und den Rest
danach als Sprint“. By ADR-0026's amendment of the same day the order signs, so
this plan and its records are the first commits of the sprint PR:

- the decisions below;
- ADR-0062's third amendment of 2027-01-01;
- the board `design-language/mockups/ux-design-2027-01-01-sprint46/`.

## What you need to do

1. **Look at the three pages of the board.** Every choice is made, with its
   reason and a phrase that flips it. *Silence adopts each.*
2. **Say whether the finished PR is to be merged by the session.** The order did
   not name the merge.
3. **After the release, set your stored widgets to the new sizes if you like
   them.** No stored dashboard is rearranged (D-7).

## Where this comes from

- The owner saw figures that do not stand under each other on a folding phone,
  and asked which widgets need another design, whether a picture would tell a
  figure better, and for a preview when a widget is added.
- The look at the 39 kinds on a synthetic copy, at 348, 683 and 831 px: 9 to
  rebuild, 17 to correct, 11 fine, 2 without data to judge.
- Six plain defects went first, on the fix lane (#1734). The seventh, the phone
  layout on an open folding phone, changes ADR-0062 §6 and is here.
- Found while fixing them: „Nach dem Verkauf“ is 897 px wide in a box of 886 at
  1200 px in German, and „pp“ and „Pp“ both stand on German screens.

## The lanes

| Lane | What | Commits |
|---|---|---|
| **F** Foundation | the grid from 660 px; one spelling (true minus, „%“ with its space, „Pp“); amounts without cents; the shared components: key figures in an even grid, a list that is a table or opens its entries, a value against a target; the walk that measures every kind's edges | 8 |
| **V** Preview | a sentence, a sign and a recommended size per kind, in the registry, the API and the companion; the preview; the dialog in the edit mode and on „Alle Widgets“; the button at the foot; what stands there without data | 8 |
| **C** Falls and cycle | „Dips und Crashes“ as a named list, „Bitcoin-Zyklus“ wide, both with a „Zeile“ | 7 |
| **W** The large ones | „Kennzahlen“ with the line as its form and the migration, „Wertentwicklung“, „Allokation“ (the legend), „Allokation und Drift“, „Tops und Flops“, „Rendite je Monat“, „Handelsaktivität“ | 9 |
| **P** Positions and risk | „Positionen“, „Verrechnungskonten“, „Beitrag je Position“, „Gesamtwert“, „Abseits des Ziels“, „Fällig“, „Datenqualität“, both snapshot widgets, „Eigene Regeln“, „Risiko-Kennzahlen“, „Crashes“, „Größte Einzelpositionen“, the caps, „Dips im Vergleich“, „Abstand zum Hoch“ | 9 |
| **G** Gains, predictions, taxes | „Erträge“, „Ein- & Auszahlungen“, „Kosten“, „Trades“, „Nach dem Verkauf“, „Verkaufsrückblick“, „Erfasste Abrechnungen“, both prediction widgets | 7 |
| **D** Documents | `DESIGN.md`, the handbook, the widget guide and its pictures, both languages | 4 |
| Closing act | correctness, edges, design against the board, the operator's walk, the agent's walk; the close-out | 14 |

About 66. **If the count is passed, the first to go is „Wertentwicklung“'s small
course per category**, then the folding of the filters in „Alle Prognosen“.

Each lane also takes the open lines of #1358 on the widgets it rebuilds.

## Decisions

- **D-1 Exit criteria.** In every kind and size at 348, 683 and 1200 px, in both
  fonts and languages, the figures of a group end at one edge, and the walk's
  list of exceptions is empty; no figure on a dashboard carries a hyphen for a
  minus; a dashboard of 683 px draws twelve columns; from the edit mode on a
  phone a widget is found, seen and added without leaving the dialog; every kind
  previews in every size and the preview writes nothing; the cycle's chart spans
  the tile and is at least 400 px high at 1200 and 230 at 683; every fall states
  its depth, its two durations and its three dates, or that it still runs; no
  section scrolls sideways at 348 px; every gate green.
- **D-2 The foundation lands first, the other lanes after it.** V may start at
  once, because it touches no widget. *Why:* a widget rebuilt before the shared
  components exist would be rebuilt twice.
- **D-3 The preview is the dashboard's own view with one unstored item**, run
  apart from the dashboard under it, and ended when the dialog closes. *Why:*
  the same code draws both, so a preview cannot differ from the widget.
- **D-4 A drawn sign per form in the list, no small photograph.** *Why:* 39
  photographs in two themes and two languages age with every change. *Flip:*
  „Fotos in der Liste“.
- **D-5 The months are colours without figures under 600 px.** A tap
  reads one, and a screen reader hears all. *Flip:* „Zahlen auch auf dem
  Telefon“ brings back two rows per year.
- **D-6 „Namen geben“ leads to the form on Risk**, as ADR-0062 says of every
  form, and not to a field inside the tile as the draft drew it. *Flip:* „Namen
  direkt im Widget“; that needs its own decision on forms in tiles.
- **D-7 No stored dashboard is rearranged.** A widget keeps its kind, place and
  size; only `summary_line` turns into „Kennzahlen“ as a line, at its place.
  *Why:* a dashboard is the operator's.
- **D-8 A figure copied from a screen carries the true minus**, which a
  spreadsheet may read as text. The API and the exports keep the hyphen. *Flip:*
  „Bindestrich als Minus“.
- **D-9 Sort by what the list is about**: drift by its size, falls by date,
  categories by weight, positions by value.

## What stays out

- New figures. Every one drawn here is in today's reads; a fall's two durations
  are differences of its dates.
- Gauges, radar charts, further rings.
- The architecture steps of the audit (#1537, #1538, #1540, #1541), the ideas,
  `needs-decision`, the open dependency PRs.

## How it is built

One session integrates; each lane is an agent in its own worktree, container and
test database, cut from the sprint branch, with the board and its rules in its
brief. F first and V beside it, then C, W, P and G side by side, each in its own
widget files and its own block of the stylesheet. Catalogues, the contract's
entry and the guide's pictures are written once, by the session. By Sprint 45's
findings the suite runs once on another date, and a criterion on time is measured
in a base that is not the euro too. The branch stands on #1734 until that is
merged, and is rebased onto `main` then.
