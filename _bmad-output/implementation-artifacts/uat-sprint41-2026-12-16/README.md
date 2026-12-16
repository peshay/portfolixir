# Sprint 41 closing act — UAT walk (the operator), 2026-12-16

The operator's walk of plan D-5 (`sprint-plan-2026-12-13-sprint41.md`),
on the synthetic review seed (`priv/demo/finding_surfaces_seed.exs`), first
on `main`, then on the sprint's head. Synthetic data only.

## Instances

| | Commit | Database | How |
|---|---|---|---|
| **main (before)** | `22003ba` | its own review database, seeded earlier; „Gesamtwert“ on „Überblick“ carries a pinned period („Max“) | its own worktree, `PORTFOLIXIR_BACKGROUND_FETCH=off mix phx.server` |
| **head (after)** | `57981f8` | a fresh database, migrated and seeded with the review seed for this walk | its own worktree, the same command |

Browser: Playwright's Chromium (headless shell), locale `de-DE`,
`?locale=de`, colour schemes light and dark, device scale 1 for the
measurements and 2 for the pictures kept here. Widths 393 and 1200 px,
700 px for the fold and the middle class. Both servers were stopped after
the walk.

**How counted.** Per section, at each width: the figures with decimals
(every visible German decimal number outside a plot's SVG, as a multiset,
so a figure missing at one width is named), the visible table rows, and
the columns that hold at least one visible cell (the board 01 count). A
section is also checked for an element that scrolls sideways
(`overflow-x` with `scrollWidth > clientWidth`), for an element leaving
its tile, and for text cut with an ellipsis. Each walk ran once with the
disclosures closed and once with „Daten als Tabelle“ opened and every
„Alle n anzeigen“ pressed.

Pictures reduced to 256 colours.

## Summary

| Step | main | head |
|---|---|---|
| 1. Sections on the phone and at the desk, light and dark, fold 393 → 700 → 393 | **FAIL** (board 01's findings reproduce) | **PASS** (one older S3 kept, see F-4) |
| 2. Full size of every „Überblick“ tile, and back | **n/a** (no full size; the foot links led away, back worked) | **PASS** |
| 3. The five links that stayed, to the form and back | **PASS with a finding** (F-2, F-3) | **PASS with a finding** (F-2, F-3: older, the same on main) |
| 4. Pin a period, read the mark | **PASS** (the emoji 📌) | **PASS** (a drawn pin) |
| Also: benchmark at the full size | — | **PASS with a finding** (F-5) |
| Also: keyboard alone through a full size | — | **PASS** |
| Also: „Positionen“ with every column picked, 393/700/1200 | FAIL at 1200 (scrolls sideways), compact form at 393 and 700 | **FAIL** at 700 and 1200 (F-1) |

## Step 1 — every section on the phone and at the desk

Counts are figures with decimals / rows / columns at 393 · 700 · 1200 px,
disclosures closed („Beitrag je Position“ also expanded).

| Starter · section | main | head |
|---|---|---|
| Bestände · Kennzahlen | 11 · 11 · 12 figures — „Ergebnis“ (+6.548,65) missing on the phone and at 700 | 12 · 12 · 12 |
| Bestände · Datenhinweise | 20 · 20 · 20 | 20 · 20 · 20 |
| Bestände · Wertentwicklung | 63 figures each; „Daten als Tabelle“ scrolls sideways at 393 (467 in 323 px) | 63 each; nothing scrolls |
| Bestände · Beitrag je Position | 6 · 6 · 75 figures, 0 · 0 · 16 rows, 0 · 0 · 7 columns (expanded: 6 against 271 figures, 0 against 48 rows); names cut with „…“ on the phone | 75 · 75 · 75, 16 rows, 7 columns each (expanded: 271 figures, 48 rows each) |
| Bestände · Positionen | 0 · 0 · 40 rows (compact form: 7 figures), names cut with „…“ | 40 rows, 3 columns, 7 figures each |
| Bestände · Verrechnungskonten | 22 figures; 0 · 0 · 22 rows | 22 figures, 22 rows, 2 columns each |
| Allokation & Ziele · Kennzahlen-Zeile | 3 each | 3 each |
| Allokation & Ziele · Allokation (tree) | 37 figures, 5 rows each; drift table scrolls sideways at 393 (539 in 323 px) | 37 figures, 5 rows, 5 columns each; nothing scrolls |
| Allokation & Ziele · flat worklist, sorted by Kategorie, Wert, Drift | 83 figures, 32 rows, 5 columns at both widths; scrolls sideways at 393 (643 in 323 px); sort controls 17 px high | 83 figures, 32 rows, 5 columns at both widths, each sort the same order at both; nothing scrolls; sort controls 44 px on the phone |
| Snapshots · Vergleich gegen einen Snapshot | 53 figures, 14 rows; scrolls sideways at 393 (468 in 323 px) | 53, 14 rows, 4 columns each; nothing scrolls |
| Snapshots · Snapshot-Liste | 1 row, 3 columns; scrolls sideways at 393 (439 in 323 px) | 1 row, 3 columns; nothing scrolls |
| Risiko · Eigene Regeln | 17 figures, 7 rows; 3 · 3 · 4 columns | 17, 7 rows, 4 columns each |
| Risiko · Kennzahlen des Portfolios | 4 each | 4 each |
| Risiko · Crashes | 14 figures; 6 · 8 · 8 rows; the window table scrolls sideways at 700; names cut with „…“ on the phone | 14 figures, 8 rows each; nothing scrolls; names still cut with „…“ on the phone (F-4) |
| Risiko · Größte Einzelpositionen | 12 · 12 · 22 figures (the value missing), 3 · 3 · 5 columns | 22 figures, 10 rows, 5 columns each |
| Risiko · Klumpenrisiko | 0 decimals each | 0 decimals each |
| Risiko · Anlageklassen-Obergrenzen | 18 figures, 45 rows each | 18 figures, 45 rows each |

**The fold 393 → 700 → 393**, in one page on each of the five starters:
on head the figures and rows at 393 are the same before and after the
fold, and no page and no section scrolls sideways at any of the three;
on main the four tables above scroll sideways at 393 before and after,
and „Crashes“' window table at 700.

**Dark theme:** the same counts; read in the pictures, nothing lost
contrast (`1-393-dark-head.png`, `1-393-dark-head-top-holdings.png`).

main **FAIL**, head **PASS**. Pictures: `1-393-light-main.png` against
`1-393-light-head.png` („Beitrag je Position“),
`1-393-light-main-top-holdings.png` against
`1-393-dark-head-top-holdings.png`, `1-393-light-head-worklist.png` (the
flat worklist sorted, its strip of sort controls).

## Step 2 — the full size of every tile on „Überblick“

**main:** no tile has a full size. The foot links, each followed and
come back from with the browser's back at 393 and 1200 px:

| Tile | Link on main | Led to |
|---|---|---|
| Gesamtwert | „In Vermögen →“ | Vermögen, period Max |
| Abseits des Ziels | „In Vermögen →“ | Vermögen, tab Allokation |
| Wertentwicklung nach Kategorien | „Ganze Ansicht →“ | Vermögen, level Kategorien |
| Tops und Flops | „In Vermögen →“ | Vermögen, the tile's dates |
| Crashes im Vergleich | „Alle Fenster →“ | Risiko (page) |
| Bitcoin-Zyklus | „Ganze Ansicht →“ | the security's chart, cycles on |
| Verkaufsrückblick | „Alle Trades →“ | Cashflow, tab Realisiert |
| Bestände (6 sections), Allokation & Ziele, Snapshots, Risiko (5 sections) | „Ganze Ansicht →“ | Vermögen, its allocation tab, Snapshots, Risiko |

„Wertpapiere →“ stands on no starter on main.

**head:** all eleven tiles open their full size, at 393 and 1200 px:
the address gains `full=<kind>`, the page holds exactly one widget, the
focus lands on „‹Titel› verkleinern“; „Verkleinern“, Esc and the browser's
back each return to the grid (eleven widgets, `full` gone) with the focus
on that tile's „Vergrößern“ — or on its ⋯ for the two S tiles at 1200 px,
where „Vergrößern“ is the menu's first entry. Targets: 44 × 44 px on the
phone, 24 × 24 px at the desk (as `DESIGN.md` draws them). The figures at
the full size are the same at 393 and 1200 px for every tile; nothing
scrolls sideways and nothing leaves the tile. „Wertentwicklung nach
Kategorien“ opens the section „Wertentwicklung“ at „Kategorien“, its
table under its plot at both widths. A pinned period stays pinned at the
full size („Gesamtwert“, `Max`), and the figure's link carries it.

**Reach of the links that went** — each content is reached on head:

| Link on main | Reached on head by |
|---|---|
| „In Vermögen →“ (Gesamtwert) | the figure „Alles … EUR“, which opens Vermögen on the tile's period |
| „In Vermögen →“ (Abseits des Ziels) | „Ziele bearbeiten →“ on „Allokation und Drift“ (same target), the menu: Vermögen |
| „Ganze Ansicht →“ (Wertentwicklung) | the full size (the section at „Kategorien“); „Bestände“ |
| „In Vermögen →“ (Tops und Flops) | the full size; the menu: Vermögen |
| „Alle Fenster →“ | „Risiko“'s section „Crashes“ (every window in its picker); the Risiko page through „Regeln bearbeiten →“ |
| „Ganze Ansicht →“ (Bitcoin-Zyklus) | the security's name, same address |
| „Alle Trades →“ | the menu: Vermögen → tab Cashflow → Realisiert (two steps; the full size shows the same five trades as the tile) |
| „Ganze Ansicht →“ on the sections | the menu: Vermögen; the Risiko and Snapshots pages through the links that stayed |

Nothing that a foot reached on main is unreachable on head.

main **n/a**, head **PASS**. Pictures: `2-1200-light-main.png` (the tile
with its foot link), `2-1200-light-head.png`, `2-1200-dark-head.png`,
`2-393-light-head.png`, `2-393-dark-head.png` (the full size of
„Wertentwicklung nach Kategorien“), `2-1200-light-head-crashes-full.png`.

## Step 3 — the five links that stayed

Followed at 393 and 1200 px on both instances, each back with the
browser's back to the starter it came from:

| Link | Leads to | Form there |
|---|---|---|
| „Ziele bearbeiten →“ (Allokation und Drift) | Vermögen, tab Allokation | **no target form**: the same allocation tree as the starter; the target plan is edited on Klassifizierungen → „Strategies“ (F-2) |
| „Regeln bearbeiten →“ (Eigene Regeln) | Risiko page | „Regel anlegen“ at the top |
| „Neuer Snapshot →“ (Snapshot-Liste) | Snapshots page | the form folded under „Neuer Snapshot“ at the page's foot (F-3) |
| „Vergleichen →“ (Snapshots) | Snapshots, compared against „Vor Umschichtung“ | the comparison at the top |
| „Wertpapiere prüfen →“ (Datenqualität) | Wertpapiere, held | the worklist |

The same on main and head. main **PASS with a finding**, head **PASS
with a finding** (older). Pictures: `3-393-light-head-ziele-bearbeiten.png`,
`3-393-light-head-neuer-snapshot.png`.

## Step 4 — a pinned period's mark

Pinned on head through ⋯ → „Zeitraum festpinnen …“ → „Max“ on
„Gesamtwert“ (main had it pinned already).

- **main:** „📌 Max“ — the emoji, hidden from a screen reader, the words
  „eigener:“ for a screen reader and in the tooltip; 57 px wide.
- **head:** a drawn pin (the icon set's `pin`, 12 px, stroke in the
  accent), „Max“, the same tooltip and hidden words; 54 px wide. The head's
  line keeps its room at 393 px in both themes.

main **PASS**, head **PASS**. Pictures: `4-<393|1200>-<light|dark>-<main|head>.png`.

## Also tried on head

- **A benchmark at the full size of „Wertentwicklung nach Kategorien“**:
  „Benchmark…“ → „Nordlicht Welt ETF“ → „Anwenden“ keeps the full size
  (`full` stays in the address) at 393 and 1200 px. The full size opens in
  „Wert (EUR)“, where no benchmark line is drawn, yet the benchmark's chip
  stands above the plot with nothing saying why (F-5). Switched to
  „% (TTWROR)“, the dashed line is drawn at both widths. Picture:
  `x-1200-light-head-benchmark-wert.png`.
- **The keyboard alone**: „„Wertentwicklung nach Kategorien“ vergrößern“
  is reached with Tab (43 presses from the page's top at 1200 px), Enter
  opens the full size with the focus on „Verkleinern“; Tab goes on to ⋯,
  „Benchmark…“ and the section's ⓘ, then leaves the widget; Esc returns
  to the grid with the focus on the same „Vergrößern“. The head's switches
  stand before „Verkleinern“ and are reached with Shift+Tab.
- **„Positionen“ with every column picked** (11 of 11): at 393 px the
  rows carry all 195 figures and 11 columns; at **700 and 1200 px the table
  scrolls sideways inside its tile** (1172 in 628 px, 1164 in 886 px)
  (F-1). Pictures: `x-700-light-head-all-columns.png`,
  `x-1200-light-head-all-columns.png`, `x-1200-light-main-all-columns.png`.

## Findings

| # | Sev. | Where | What | main? | Picture |
|---|---|---|---|---|---|
| F-1 | S2 | Bestände · „Positionen“, the column picker with every column on, 700 and 1200 px | The table scrolls sideways inside its tile (five of eleven columns out of sight at 700 px). D-1 point 1 and `DESIGN.md` (2026-12-16: „from 440 px a section's table is a table again and fits its tile“) say nothing in a section scrolls sideways; the gates measure the default columns only. | Older at 1200 px (main scrolls too); at 700 px main hid the columns in its compact form, head now shows them and scrolls | `x-700-light-head-all-columns.png`, `x-1200-light-head-all-columns.png`, `x-1200-light-main-all-columns.png` |
| F-2 | S3 | „Allokation und Drift“ · „Ziele bearbeiten →“ | The link named for a form opens Vermögen's allocation tab, which holds no target form (the same tree as the starter); the target plan is edited on Klassifizierungen → „Strategies“, linked from that tab only in the over-100 % warning. The sprint registers it as a link to a form. | Older (same address on main) | `3-393-light-head-ziele-bearbeiten.png` |
| F-3 | S3 | Snapshot-Liste · „Neuer Snapshot →“ | Lands at the top of Snapshots; the form is folded under „Neuer Snapshot“ at the page's foot (about 1300 px down on the phone). | Older | `3-393-light-head-neuer-snapshot.png` |
| F-4 | S3 | Risiko · „Crashes“ on the phone; „Crashes im Vergleich“ at the full size, 1200 px | Security names cut with „…“ („Allianz SE vinkulierte Namen…“, „iShares Core MSCI World US…“), at the full size with room to spare in the other columns. | Older on the phone; the full size is new | `1-393-light-head-crash-names.png`, `1-393-light-main-crash-names.png`, `2-1200-light-head-crashes-full.png` |
| F-5 | S3 | Full size of „Wertentwicklung nach Kategorien“ · „Benchmark…“ | Opens in „Wert (EUR)“; a chosen benchmark shows its chip but draws no line, and nothing says it needs „% (TTWROR)“. | Older (the section in „Wert (EUR)“ on main does the same); the full size makes it the first thing met | `x-1200-light-head-benchmark-wert.png` |

No S1. No regression found in the walk except F-1's middle width, where a
hidden content became a sideways scroll.
