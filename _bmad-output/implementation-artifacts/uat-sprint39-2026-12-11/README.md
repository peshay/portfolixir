# UAT, Sprint 39 closing act (2026-12-11)

The operator's walk of plan D-5 on the synthetic review seed
(`priv/demo/finding_surfaces_seed.exs`), DE locale, Inter, light and dark,
at 393, 700 and 1200 px: first on `main` (926b921, the „before“), then on
the sprint head (3c0e59e). Each instance ran from its own worktree on its
own database, one server at a time. Screenshots are named
`<step>-<width>-<theme>-<main|head>.png` (`1u` „Überblick“, `1r` „Risiko“).

## The walk

**1. „Überblick“ and „Risiko“, each tile at 393 px against 1200 px.**
Every tile's visible text, plot count and row count were read at 393, 700
and 1200 px in both themes and compared.
- *main:* 5 of 11 „Überblick“ tiles tell something else at 393 and 700 px
  than at 1200: „Wertentwicklung nach Kategorien“ XL drops its axis and
  its table (10 of 45 texts), „Allokation und Drift“ L its table,
  „Tops und Flops“ L shows contributions in EUR instead of the lowest
  three, „Crashes im Vergleich“ and „Verkaufsrückblick“ lose a column
  (`1u-393-light-main.png`).
- *head:* all 11 tiles carry the same texts, the same figures, the same
  plot and the same row count at 393, 700 and 1200 px, light and dark
  (`1u-393-light-head.png`, `1u-393-dark-head.png`,
  `1u-1200-light-head.png`). Every figure at 1200 px equals `main`'s.
  A tile is longer on the phone (the XL 686 px against 275 px on `main`;
  the page 4989 against 4758 px), and reads well.
- „Risiko“ holds sections only („Zeile“), which keep their narrow form by
  the amendment's point 7; they are unchanged from `main`, the 44 px
  switches of „Crashes“ aside (`1r-393-light-head.png`, finding 3).
- **Verdict:** main *fails* (a tile tells a different thing on the
  phone); head *passes*.

**2. 393 → 700 → 1200 → 700 → 393 px with the dashboard open**, scrolled
to „Tops und Flops“ (and on „Risiko“ to „Crashes“).
- *main:* nothing vanishes; at 700 px the two columns read in another
  order than the stored one („Crashes im Vergleich“ second).
- *head:* nothing vanishes or changes: each tile is the same on the way
  back as on the way there, the order is the stored one at every step,
  no horizontal scroll. But the window keeps its scroll offset, not the
  tile: unfolding from 393 to 700 px, the tile just read leaves the
  window in 4 of 6 tries (`2-700-light-head.png` shows „Bitcoin-Zyklus“
  where „Tops und Flops“ was read), and after the full round the operator
  lands two tiles above it (`2-393-light-head.png`). `main` loses it too
  (2 of 6 on unfolding; 9 of 24 over all four steps against the head's
  11 of 24), finding 2.
- **Verdict:** main *passes with remarks* (order differs at 700 px);
  head *passes with a remark* (the place is lost, as on `main`).

**3. At 393 px: edit mode, a tile S → L → XL, moved up, edit left; then at
1200 px.** „Abseits des Ziels“ takes S/M/L only, so the walk was done on
it (S → L, ↑) and on „Wertentwicklung“, the one kind with S and XL
(XL → S → L → XL, ↑).
- *main:* the size switch is not drawn at 393 px (`3-393-light-main.png`);
  ↑ works and the order holds at 1200 px.
- *head:* the switch stands under each tile's footer, 44 × 44 px per size;
  each size changes the tile in place, ↑ moves it with a note
  („… nach oben verschoben, Position 2 von 11“, with „Rückgängig“), and at
  1200 px both tiles stand in the same reading position and size
  (`3-393-light-head.png`, `3-393-dark-head.png`). But the 12-column grid
  now has holes the same steps at 1200 px do not leave
  (`3-1200-light-head.png` against `3-1200-light-main.png`), finding 1.
- **Verdict:** main *fails* (no size at 393 px); head *passes with a
  finding*.

**4. Privacy mode on** (the eye in the top bar), both dashboards, three
widths, both themes; every visible text and every `title`/`aria-label`
in a tile scanned for an amount or a quantity.
- *main* and *head:* no amount or quantity readable: totals, results,
  sale results, „≈ zum Soll“, the Bitcoin bands and the value column are
  bars; the performance chart switches to a percent axis and drops its
  value column. What stays is percentages, dates, counts and the HHI
  (`4-393-dark-head.png`, `4-1200-light-head.png`, `4-393-dark-main.png`).
- **Verdict:** *passes* on both.

## Findings

No S1 and no S2 found.

1. **S3, regression of W5 with 625ae52.** *Where:* the edit mode under a
   720 px dashboard (measured at 393 px), any dashboard; then the grid at
   1200 px, both themes. *Seen:* on a fresh copy of „Überblick“, „Abseits
   des Ziels“ S → L at 393 px stores `off_target L@1,3` beside an empty
   `7–12 × 3–6` and an empty `10–12 × 1–2`, and „Wertentwicklung“ at row 7;
   12 % of the 1200 px grid is empty. The same step at 1200 px stores
   `L@7,1`, the XL at row 5, 3 % empty, on `main` and on the head alike.
   Adding ↑ at 393 px swaps the two tiles' cells and leaves the XL at row
   7, so a full-width band of about 224 px stands empty above
   „Wertentwicklung“ (`3-1200-light-head.png`). Reproduced three times
   (two fresh copies and the walk's own dashboard). *Why wrong:* the
   operator sized and moved one tile and finds the desktop grid with
   gaps nobody made; on the grid „the others make room“ (ADR-0062,
   amendment of 2026-11-25, point 1), which 1200 px honours. *Smallest
   fix:* after a step with `order: :reading` (resize and ↑/↓), lay the
   tiles that follow out again in the same order at the first free place
   from the top that keeps the order (row-major), so the XL rises to row
   5; the order is kept, only the gaps close.
2. **S3, older (main too).** *Where:* any dashboard, the fold 393 ↔ 700 ↔
   1200 px, both themes. *Seen:* the window keeps its scroll offset, so
   the tile being read leaves it: on the head 4 of 6 tiles on 393 → 700,
   4 of 6 on 700 → 393 (`2-700-light-head.png`, `2-393-light-head.png`);
   on `main` 2 of 6 and 3 of 6. Reproduced in both themes. *Why wrong:*
   a folding phone is the device board 02 was drawn for, and the
   operator loses the place on every fold; the head's longer phone page
   widens the jump. *Smallest fix:* the dashboard hook notes the first
   tile in view before a width class changes and scrolls it back to the
   same offset after.
3. **S3, older, deferred.** *Where:* „Risiko“, „Größte Einzelpositionen“
   („Zeile“) at 393 px, both themes. *Seen:* the header „Gewicht“ breaks
   into „GE- / WICH / T“, each weight's „%“ wraps under its figure, and
   at 393 and 700 px the value column is gone (`1r-393-light-head.png`;
   identical on `main`). *Why wrong:* a word broken mid-syllable and a
   unit torn from its figure; the sections' narrow forms are deferred
   (amendment of 2026-12-10, point 7; plan D-9), so this belongs on that
   issue. *Smallest fix:* there, a list form per row; until then
   `hyphens: manual` on the header and `white-space: nowrap` on the
   figure with its unit.
