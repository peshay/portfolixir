# UAT, Sprint 40 closing act (2026-12-12)

The operator's walk of plan D-5 on the synthetic review seed
(`priv/demo/finding_surfaces_seed.exs`), DE locale, Inter, light and dark,
at 390 and 1200 px: first on `main` (011d170, the „before“, with the seed
file taken from the sprint head so both instances hold the same data), then
on the sprint head (8099114). Each instance ran from its own worktree on its
own development database, seeded the same day, background fetch off, one
server at a time. Every check was read at device scale 1; the pictures kept
here are device scale 2, reduced to 256 colours, named
`<step>-<width>-<theme>-<main|head>.png` (`1o` Overview, `1c` Chart tab, `1l`
list; `2b` the averages on a second security; `3o` „Übersicht“, `3b`
„Bestände“; `4v` „Vermögen“, `4d` the „Bestände“ dashboard, `t` their
tables; `5v` „Vermögen“, `5d` the dashboard, `5k` the Allocation tab).

Two additions to the seed, identical on both instances:
- **A security whose closes ended over a year ago.** The seed has none: its
  oldest last close is 30.06.2026 (the Larkspur Rail bond, 165 days). A
  throwaway script added „Eiderstedt Werke AG“ (synthetic) with 63 weekly
  closes from 24.08.2024 to 01.11.2025 (406 days before the walk), unheld.
  The seed's own stale securities (Nordic Timber 07.11.2026, Ferncoin
  12.11.2026, Larkspur Rail 30.06.2026, Corvid 03.12.2026) were read in the
  same list.
- **The view deleted in step 5** was a fresh copy of „Ohne Krypto“ (every
  bucket but „Crypto“), „Probe ohne Krypto“, made for each run through the
  JSON API and deleted through it with the instance's development token while
  the first window stayed open (the „second window“). Everything totals
  88.307,02 EUR, the view 85.737,34 EUR, so the two cannot be confused.

## The walk

**1. A security whose quotes ended over a year ago: Overview, Chart tab and
the list** (the list with „Performance 1M“ and „Performance 1J“ switched on
in the column chooser, Ticker, ISIN, class, currency and day change
switched off so the two fit at 1200 px, filter „Kurs veraltet“).
- *main:* the Overview's 1J tile reads „0,0%“ for a security without a close
  in 406 days (`1o-390-light-main.png`). The list reads „0,0%“ in both
  columns for Eiderstedt and „0,0%“ for 1M on Ferncoin, Larkspur Rail and
  Nordic Timber, all four without a close in the last 30 days
  (`1l-1200-light-main.png`). Over the API
  (`GET /api/v1/securities?sort=performance_1y&direction=desc`) Eiderstedt
  stands 11th, among the figures, between Kestrel Anleihe and iShares Core.
- *head:* the tile reads „—“ (`1o-390-light-head.png`); the list reads „—“
  in every stale cell, Ferncoin keeps its 1J +112,8 % and Nordic Timber its
  -1,3 % (`1l-1200-light-head.png`); the API puts Eiderstedt 20th, in the
  group without a figure, in name order. At 390 px the list is a card list
  without the two columns, on both.
- On both, the Overview under the tiles says „Noch keine Kurse gespeichert.“
  and the Chart tab on 1J and 1M „Noch keine Kurshistorie.“, though 63
  closes are stored (`1c-1200-dark-*.png`; finding 3).
- **Verdict:** main *fails* (a return of 0,0 % where none exists, sorted as a
  figure); head *passes with a finding* (finding 3, older).

**2. The chart from 1M to MAX with MA50 and MA200 on.**
- On Eiderstedt (63 closes): *main* draws MA50 from its 50th close on MAX and
  shows MA200 pressed though nothing is drawn (`2-1200-light-main.png`);
  *head* draws the same MA50 and shows MA200 unpressed and disabled, its
  reason only in the pill's `title`: „Nicht gezeichnet: 200 Schlusskurse
  nötig, 63 Schlusskurse gespeichert.“ (`2-1200-light-head.png`; finding 4).
  1M holds no close on either.
- Because a stale security has nothing to show on 1M, the step was repeated
  on „Sable Point Energy ASA“ (140 closes from 25.07.2026, the seed's
  longest): on 1M *main* draws no average at all with both pills pressed
  (`2b1m-390-dark-main.png`); *head* draws MA50 across the whole month from
  the stored history and disables MA200 with its reason
  (`2b1m-390-dark-head.png`). On MAX both draw the same MA50.
- **Verdict:** main *fails* (no average on 1M, a pressed pill that draws
  nothing); head *passes with a finding* (finding 4).

**3. „Northwind Example Inc.“, held in Depot Nord and Depot Süd: both tabs.**
- *main:* „Übersicht“ reads value 2.200,00 USD and unrealised „—“ „gegen den
  Durchschnittseinstand“ (`3o-1200-light-main.png`), „Bestände“ reads the
  total +100,00 beside 2.200,00 USD with an empty percent cell and names no
  depot (`3b-1200-dark-main.png`): two answers to one question.
- *head:* both tabs read +100,00: „Übersicht“ „+10,0 % · 1 von 2 Depots,
  ohne Depot Süd“ (`3o-1200-light-head.png`), „Bestände“ „Gesamt 2.200,00 USD
  +100,00 +10,0 %“ and under it „1 Position fehlt im unrealisierten Ergebnis
  — für sie ist kein Einstand in USD herleitbar: Depot Süd.“
  (`3b-1200-dark-head.png`). Same at 390 px in both themes, where the
  table's result column lies to the right of the screen (the table scrolls,
  as on `main`).
- **Verdict:** main *fails* (the tabs contradict each other); head *passes*.

**4. The late benchmark „Nordlicht Welt ETF“ (first close 14.08.2026) on
„Vermögen“ and on the „Bestände“ dashboard, picked in „Benchmark…“ and
applied; the last day hovered; „Daten als Tabelle“ opened.** Period 1J.
- *main:* the tooltip on 12.12.2026 reads „+8,0% · 88.307,02 EUR · Nordlicht
  Welt ETF +22,7%“ on both pages; the table's benchmark column reads „—“ to
  07.2026, then +8,0 %, +9,4 %, +17,2 %, +19,1 %, +22,7 %, the drawn
  level at each row's end, not the row's return
  (`4v-1200-light-main.png`, `4vt-390-dark-main.png`,
  `4d-1200-dark-main.png`).
- *head:* the tooltip reads „Nordlicht Welt ETF +16,8% seit 14.08.2026“, the
  card's „Einmalanlage +16,8 %“; the column reads „—“ to 07.2026, then „+2,8%
  ab 14.08.2026“, +1,4 %, +7,1 %, +1,6 %, +3,0 %, each row's own return,
  chaining to +16,8 %; the same on „Vermögen“ and the dashboard, both widths
  and themes (`4v-1200-light-head.png`, `4vt-390-dark-head.png`,
  `4d-1200-dark-head.png`). The dashed line still ends at about +22,7 %,
  beside the +23,8 % gridline, under a tooltip that says +16,8 % (finding 2).
- On the dashboard at 390 px (below 720 px), on both, the chip names
  „Nordlicht Welt ETF“ but the section draws no benchmark line, the tooltip
  names no benchmark and the table has no benchmark column
  (`4d-390-light-head.png`; finding 1). „Vermögen“ at 390 px shows all three.
- **Verdict:** main *fails* (the tooltip and the column print a level, not a
  return); head *passes with findings* on „Vermögen“ and the dashboard at
  1200 px; the dashboard at 390 px *fails* on both (finding 1, older).

**5. The active view deleted in a second window; work goes on in the
first.**
- „Vermögen“ (`/portfolio?view=<view>`, then period 3J):
  - *main:* the note „Die gewählte Ansicht existiert nicht mehr — es wird
    Alles angezeigt.“ appears and „Alles“ is marked, but the total stays the
    deleted view's 85.737,34 EUR beside Everything's TTWROR (3J) +10,2 %, and
    the deleted view's chip „Probe ohne Krypto“ stays in the switcher
    (`5v-390-dark-main.png`). On the Allocation tab, after a change of
    classification, the same: the note, and „Gesamt inkl. Cash 85.737,34
    EUR“ (`5k-1200-light-main.png`).
  - *head:* the same note, total 88.307,02 EUR (Wertpapiere 69.128,26, Cash
    19.178,75), TTWROR (3J) +10,2 % and IRR +6,2 %, each equal to
    `GET /api/v1/valuation` and `GET /api/v1/performance?period=3y`; the
    chip is gone (`5v-390-dark-head.png`). The Allocation tab degrades on
    the change of classification and reads 88.307,02 EUR
    (`5k-1200-light-head.png`). Its „Baum“/„Positionen“ switch reads nothing
    new and keeps the deleted view until that next read, as the rule says
    („noticed on the next read“). The tab bar's „Allokation & Ziele“ opens
    the dashboard of that name, on Everything, on both.
- The „Bestände“ dashboard (`?scope=<view>`, then period Max, then
  „Kategorien“ in „Wertentwicklung“):
  - *main:* „Kennzahlen“ turns to Everything's 88.307,02 EUR and +9.525,82
    EUR, but the scope menu still reads „Probe ohne Krypto ▾“ and the
    footer „Ansicht Probe ohne Krypto“, while the contribution's footer
    reads „Ansicht Alles“; no note (`5d-1200-light-main.png`).
  - *head:* the scope menu reads „Alles ▾“ with „Die gewählte Ansicht gibt es
    nicht mehr · liest Alles“ beside it, every footer reads „Ansicht Alles“,
    and the figures (88.307,02 EUR; +9.525,82 EUR; TTWROR +7,3 %; IRR
    +3,8 %) equal the API's for Max; the widget control changes nothing of
    it (`5d-1200-light-head.png`).
- Both themes and both widths alike.
- **Verdict:** main *fails* (a figure of a view that is gone under a note
  that says Everything; footers naming a deleted view); head *passes with a
  finding* (finding 5, older).

## Findings

No S1 found.

1. **S2, older (main too).** *Where:* the „Bestände“ dashboard,
   „Wertentwicklung“ at „Zeile“, any width below 720 px (measured at 390 and
   700 px; 834 px is right), both themes. *Seen:* with „Nordlicht Welt ETF“
   picked and applied, the chip beside „Benchmark…“ names it, but the
   section's narrow form (`widget__compact`) draws no benchmark line and no
   legend, the tooltip on 12.12.2026 reads only „+8,0% · 88.307,02 EUR“ and
   the table has no benchmark column (`4d-390-light-head.png`). „Vermögen“
   at 390 px shows all three for the same pick. *Why wrong:* the operator
   picks a benchmark, is told it is on, and nothing compares; the step D-5
   asks for cannot be completed on the phone. The sections' narrow forms
   are deferred (Sprint 39 amendment, point 7), so this belongs on that
   issue unless the session finds V1's change to the section reaches it.
   *Smallest fix:* pass the overlays and the table's benchmark columns to
   the compact form as the wide form gets them (the line, its legend, the
   tooltip line and the column), or, until then, hide the chip there and say
   „Benchmark in der breiten Ansicht“.
2. **S3, on the sprint's surface (V2).** *Where:* the performance chart with
   a late benchmark, „Vermögen“ and the dashboard, both widths and themes.
   *Seen:* on 12.12.2026 the dashed line ends at about +22,7 %, at the
   +23,8 % gridline, while the tooltip over it reads „Nordlicht Welt ETF
   +16,8% seit 14.08.2026“ (`4d-1200-dark-head.png`,
   `4v-1200-light-head.png`). The line starts at the portfolio's level on
   14.08.2026 (+5,1 %), which nothing on the chart or its legend says.
   *Why wrong:* the figure under the pointer and the line it labels
   disagree by six points; an operator reading the axis takes +22,7 % for
   the benchmark's return. Needs a choice. *Recommended answer:* keep the
   line and say it in the legend: „Nordlicht Welt ETF · Einmalanlage, ab
   Stand des Portfolios am 14.08.2026“, with a dot on the line where it
   starts.
3. **S3, older (main too).** *Where:* a security whose closes all lie before
   the shown window (Eiderstedt, last close 01.11.2025), the Overview under
   its tiles and the Chart tab on 1J and 1M, both widths and themes.
   *Seen:* „Noch keine Kurse gespeichert.“ and „Noch keine Kurshistorie.“
   with 63 closes stored; the header beside them says „Letzter 23,46
   (01.11.2025)“ (`1o-390-light-head.png`, `1c-1200-dark-head.png`).
   *Why wrong:* the operator is told there is no history and looks for an
   import that already happened; the head's new „—“ in the 1J tile now sits
   right above it. *Smallest fix:* when closes exist but none falls in the
   window, say „Kein Kurs im Zeitraum · letzter Kurs am 01.11.2025“ and offer
   „Max“.
4. **S3, on the sprint's surface (S2 lane).** *Where:* the Chart tab's MA200
   pill (and any average the history is too short for, or a range ends
   before), at 390 px, both themes. *Seen:* the pill is greyed and disabled;
   its reason, „Nicht gezeichnet: 200 Schlusskurse nötig, 63 Schlusskurse
   gespeichert.“, is only its `title`, which a touch screen never shows
   (`2b1m-390-dark-head.png`, `2-1200-light-head.png`). *Why wrong:* on the
   phone the operator sees an average switch off with no reason; the SMA 200
   tile further down says „nicht berechenbar“ without saying why the line is
   missing. *Smallest fix:* print the reason as a hint line under the
   toggles while a switched-on average is not drawn, as the chart's other
   hints are printed.
5. **S3, older (main too).** *Where:* „Vermögen“, the note after the active
   view was deleted, 390 and 1200 px, both themes. *Seen:* „Die gewählte
   Ansicht existiert nicht mehr — es wird Alles angezeigt.“ starts at the
   content area's very edge, without the inset the view chips and „Ansichten“
   above it keep (28 px at 1200 px); at 390 px it touches the screen edge
   (`5v-390-dark-head.png`, `5v-390-dark-main.png`). *Why wrong:* the one
   line that explains why the figures changed reads as a stray fragment.
   *Smallest fix:* give the note the page's horizontal padding, or render
   it as the dashboard does, beside the scope, as a data note.

**Verdict: the head passes the walk.** Each of the five steps that fails on
`main` reads right on the head at 390 and 1200 px, light and dark, and every
figure checked against the API agrees. The one step that still fails, the
benchmark on the dashboard below 720 px, fails on `main` alike (finding 1).
Every name and figure in the pictures is synthetic.

## Disposition (the session)

1. Recorded on #1598 (the sections' narrow forms), where the compact form
   is planned; V1 and V2 changed the wide form's table and tooltip, not
   which overlays the compact form receives.
2. Kept as decided: board 01's tooltip A says „Die Linie bleibt, wo sie
   ist“ and flips to B with „Niveau nennen“. The recommended legend and
   start mark are a line on #1366.
3. A line on #1365.
4. Already a line on #1365 from the design critic; the walk is named there.
5. Already a line on #1366 from the design critic; the walk is named there.
