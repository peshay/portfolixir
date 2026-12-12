# Sprint 40's first slice: a late benchmark on „Vermögen“ (V1 with V2)

The pictures the plan asks of the first slice (Sprint 40 plan, D-4): the
performance chart on „Vermögen“ with a late benchmark — one whose stored
quotes begin inside the default period (1 year) — its crosshair tooltip
on the chart's last day and its table, before and after, at 1200 px and
390 px, DE locale.

- **Before:** `main` at `011d170`, with the review seed taken from the
  sprint branch at `1c7ae46`, so both instances hold the same data.
- **After:** the sprint branch at `1c7ae46`, the commit the required
  checks passed.
- **Instance:** each commit run from source on a throwaway database of
  its own, seeded with the synthetic review seed
  (`priv/demo/finding_surfaces_seed.exs`, which loads the `priv/demo`
  dataset first), background fetch off, as the seed's header says. Its
  step 26 adds „Nordlicht Welt ETF“, flagged a benchmark, weekly closes
  from 120 days back (first close 14.08.2026, the seeding day being
  12.12.2026). Both instances were seeded the same day, from the same
  seed file.
- **Page:** `/portfolio?locale=de&benchmark[]=security:<id>` with that
  benchmark chosen, period „1J“ (12.12.2025 – 12.12.2026), level
  „Gesamt“, chart mode „% (TTWROR)“, „Daten als Tabelle“ opened.
- **Browser:** Playwright's `chromium-headless-shell`, locale `de-DE`,
  device scale 2. The tooltip is shown by moving the pointer to the
  chart's right edge, the last day (12.12.2026). Section clips: the
  performance section from its heading to the end of its table.
  Reduced to 256 colours.

The section's heading reads „Performance“ in the DE locale; the table's
caption is „Wertentwicklung nach Zeitraum“.

## The pictures

| File | Shows |
|---|---|
| `wertentwicklung-before-1200.png` | Before, 1200 px: chart with tooltip on 12.12.2026, and the table |
| `wertentwicklung-after-1200.png` | After, 1200 px: the same |
| `wertentwicklung-before-390.png` | Before, 390 px: chart with tooltip, and the table's left columns |
| `wertentwicklung-after-390.png` | After, 390 px: the same |
| `wertentwicklung-before-390-table.png` | Before, 390 px: the table scrolled to its right edge, the benchmark column |
| `wertentwicklung-after-390-table.png` | After, 390 px: the same |
| `benchmark-card-info-before-1200.png` | Before, 1200 px: Wealth's „Benchmark-Vergleich (1J)“ card with its ⓘ open |
| `benchmark-card-info-after-1200.png` | After, 1200 px: the same |

At 390 px the table is wider than the screen and scrolls sideways, so
the benchmark column is outside the section picture; the `-table`
pictures show it. At 390 px the tooltip wraps onto three lines and
covers most of the small chart.

## Before (`011d170`)

- **Tooltip** on 12.12.2026: „+8,0% · 88.307,02 EUR · Nordlicht Welt
  ETF +22,7%“. +22,7 % is the drawn line's level, re-based to where the
  portfolio stood on the benchmark's first close (about +5,1 %), not the
  benchmark's return: the card beside it reads „Einmalanlage: +2,8% vs.
  +16,8%“. No date says when the benchmark starts.
- **Table, column „Nordlicht Welt ETF“:** „—“ for 12.2025 to 07.2026,
  then +8,0 %, +9,4 %, +17,2 %, +19,1 %, +22,7 % for 08.2026 to 12.2026.
  Each figure is the drawn, re-based cumulative level at the row's end,
  not the row's own return: the column reads differently from the
  TTWROR column beside it (one row's return each), and its last row
  repeats the tooltip's +22,7 %. Nothing marks the first row the
  benchmark reaches.
- **Card ⓘ:** the general text (savings plan, bought once, costs);
  no line about the benchmark's first close.

## After (`1c7ae46`)

- **Tooltip** on 12.12.2026: „+8,0% · 88.307,02 EUR · Nordlicht Welt
  ETF +16,8% seit 14.08.2026“: the benchmark's own return, the card's
  „+16,8%“, with the close it counts from. The drawn line is unchanged
  from before (same shape and height in both pictures).
- **Table, column „Nordlicht Welt ETF“:** each row counts its own
  slice. 12.2025 to 07.2026, which end before the first close, read
  „—“. 08.2026, the first row the benchmark reaches, reads „+2,8%“ with
  „ab 14.08.2026“ on its own smaller, muted line under the figure; it
  counts from the first close (50,00 on 14.08) to the month's last close
  (51,40 on 28.08). The later rows read +1,4 %, +7,1 %, +1,6 %, +3,0 %,
  which chain to the tooltip's +16,8 %. At 390 px the figure and „ab
  14.08.2026“ stay on two lines inside the narrow cell.
- **Card ⓘ:** the general text, then a new line: „Nordlicht Welt ETF
  wird einmal zu seinem ersten Kurs am 14.08.2026 gekauft, später als
  der Beginn des Zeitraums.“

The card ⓘ's first sentence still says the benchmark is „durchgehend
gehalten“ in the after picture; the sprint branch changed it after
`1c7ae46` to „gehalten ab Beginn des Zeitraums oder ab ihrem ersten
Kurs, wenn der später liegt“, so it no longer contradicts the new line.

The card's coverage line reads „ab 15.08.2026 — 2 frühere Flüsse gehen
über den Anfangswert ein“ in both states, a day after the first close
the tooltip, the table and the ⓘ name.

Every figure and name is synthetic.
