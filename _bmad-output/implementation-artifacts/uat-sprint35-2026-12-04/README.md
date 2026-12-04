# Sprint 35 UAT persona on the review seed (2026-12-04)

The closing act's walk of the Sprint 35 plan
(`sprint-plan-2026-12-04-sprint35.md`, D-5: "the UAT persona walks the
review seed at 1200 and 393 px: it merges two depots after a transfer
from a third and two cash accounts after a split; it imports a synthetic
CSV with a misread deposit and reads the preview; it reads the chart's
cost line beside the Holdings tab and Wealth's table beside its card. It
holds the API and MCP figures beside the screens"), against D-1's exit
criteria. Every name, amount and date is synthetic: the review seed
(`priv/demo/finding_surfaces_seed.exs`) plus the rows `uat.js` books over
the API; nothing describes a real person or portfolio.

`first-slice/` is the implementation session's picture of D-4's first
slice; this README covers the `before-*` and `after-*` pictures and
`uat.js`.

## How the walk ran

- **Two databases, two builds.**
  - "Before" is `main` at `3bf6061`, before the sprint, in a checkout with
    its own `deps` (`mix deps.get` there; Sprint 33's process finding 3)
    and its own development database, seeded with the review seed
    (`PORTFOLIXIR_BACKGROUND_FETCH=off`).
  - "After" is the sprint branch at `db031a7`, with the closing act's
    fixes, on a fresh database seeded the same way.
  - Each server ran with a synthetic `PORTFOLIXIR_API_TOKEN`; the API
    reads below are `curl` with that token. The MCP companion calls the
    same endpoints, so each figure names its tool and endpoint.
- **The walk's own rows** (`uat.js`, step 0, booked over `/api/v1` on both
  databases, in the seed's portfolio „Demo Depot“):
  1. three depots `UAT Depot A`, `B`, `C`, each with its own cash account.
     C buys 20 „Talmont Werkzeug AG“ at 40,00 (02.02.2026) and transfers
     10 to A (02.03.2026); B buys 10 at 60,00 (01.04.2026); A transfers 4
     back to C (04.05.2026). A and B each buy 5 „Lindqvist Optik AB“ at
     20,00 on 01.06.2026 through B's cash account: an equal pair the merge
     may collapse. (The API books a trade only on the depot's own cash
     account, so the depot is linked to B's account for that booking and
     back.)
  2. one depot `UAT Depot Split` in the bucket „Neuzugang“, which the
     seed's view „Nur Neuzugang“ holds, and two cash accounts `UAT Konto
     Split 1` and `2` in none. The same deposit of 1.000,00 (05.01.2026)
     and the same buy of 3 „Brennholt Energie AG“ at 50,00 (10.02.2026)
     are booked on each account (an import made twice), then a 2:1 split
     on 01.04.2026.
  3. no rows: the import step uploads the first slice's file (embedded in
     `uat.js`), whose first deposit reads 1.500.000,00.
  4. „Ostra Mühlenwerke AG“: a buy of 10 at 100,00 in `UAT Depot Kauf`
     (02.03.2026) and a priced inbound delivery of 10 at 50,00 into `UAT
     Depot Lieferung` (04.05.2026); weekly closes between 88 and 100 over
     the last year.
  5. a view „UAT Wealth“ of one cash account that opens on a deposit:
     10.000,00 on 01.06.2026, 500,00 on 01.09.2026, −200,00 on
     15.10.2026, nothing before.
- **The browser:** Playwright's `chromium-headless-shell` (Chromium 159),
  German, light theme, device scale 2, UTC; the app's day was Friday
  04.12.2026. At 1200 × 900 a page with no fixed bottom bar is a full-page
  picture; a dialog, which scrolls inside itself, is the screen scrolled
  to the part named. At 393 × 852 every picture is a screen, because the
  bottom navigation is fixed. The images here are reduced to 256 colours.
- **`uat.js`** books the rows, reads the API, drives both widths and
  writes `results-<phase>.json` with every text and figure quoted below:
  `PORTFOLIXIR_API_TOKEN=<token> node uat.js http://127.0.0.1:<port>
  <before|after> <dir>` (`STEPS=0,1,2,3,4,5`; `APPLY=0` previews without
  applying). Steps 1 to 3 apply the two merges and the import at 1200 px,
  after the 393 px pictures.
- The before database's first setup run stopped on that cash-account rule
  after seven bookings; they were deleted over the API before the run
  that counts, so its row ids differ from the after database's. Every
  figure below is the same on both until a build's own answer differs.

## Exit criteria (D-1)

| Criterion | `main` (3bf6061) | Sprint (db031a7) |
|---|---|---|
| 1. A merge preview equals the reads after the apply (invariant 12); the cash merge lists a flow across a view's boundary (invariant 9) | **broken.** Depot merge: the preview gives A's Talmont 6 at cost 0, after 16 at 480,00 (Ø 30,00); the holdings read after the apply is 16 at 800,00 (Ø 50,00), and Depot C, restated from 560,00 to 600,00, is not listed. Cash merge: the preview says −3; the holding goes from 12 to 6. Its `flow_changes` lists the removed deposit but not the buy across „Nur Neuzugang“'s boundary, and the dialog shows no flows at all | **passed.** Depot merge: source 6 at 240,00 (Ø 40,00), after 16 at 800,00 (Ø 50,00), Depot C listed 560,00 → 600,00 (Ø 40,00 → 42,86); the holdings read after the apply is exactly that. Cash merge: −6, and the holding goes from 12 to 6. Both flows listed in the API and in the dialog: the deposit −1.000,00 („entfällt“) and the buy −150,00 („entfällt an der Ansichtsgrenze“, view „Nur Neuzugang“) |
| 2. A page shows the context's figure: the cost line ends at the Holdings tab's average cost; the table's first row starts at the opening-value card | the line stays at 100,00 after the delivery; the table's first row starts at 10.000,00 where the card says 0,00 | **passed for the figures, with findings 1 to 3**: the line steps from 100,00 to 75,00 and its last point is at the last quote, at 75,00 = (1.000 + 500) / 20 from the holdings read; but that stretch is drawn below the chart's frame, out of sight, and the tab shows 100,00 and 50,00 per depot with no combined figure. The table's first row starts at 0,00, as the card |
| 3. The import preview shows what the confirm books, per kind and currency and per cash account; its sums equal the ledger's cash moved | not shown: chips „Kauf 2 · Einlage 2 · Entnahme 1“ and „5 Buchungen neu“, no amount | **passed**: „Was die Bestätigung bucht“ names the 1.500.000,00 as the largest deposit; the account line says how the balance moves (+1.499.195,00 on a new account; −2.805,00 with a set balance after the first rows, with the sentence that says why), and the confirm moved the balance read from 1.000,00 to −1.805,00, i.e. by −2.805,00 |
| 4. Three write rules hold on every path | not walked (outside D-5's walk) | not walked |
| 5. No sum on the history adds two currencies | not walked | not walked |
| 6. The twin rules pinned | not a screen | not a screen |
| 7. Every gate passes; regressions counted apart | — | the walk met no regression the sprint introduced; finding 4 is in copy the sprint added |

## What each step showed

### 1. The depot merge after a transfer from a third depot

„Konten & Depots“ → `UAT Depot A` ⋮ → „Zusammenführen in …“ → `UAT Depot
B` → „Weiter“, then „als Duplikate entfernen“ for the equal Lindqvist buy.
The API is `GET /api/v1/securities_accounts/14/merge_preview?target_id=15`
(`portfolixir.securities_accounts.merge_preview`); the read beside it is
`GET /api/v1/portfolios/1/holdings` (`portfolixir.holdings.list`).

| Talmont Werkzeug AG | holdings before | `main` preview | sprint preview | holdings after the apply (both builds) |
|---|---|---|---|---|
| A (source) | 6 · 240,00 · Ø 40,00 | 6 · **0,00 · Ø 0,00** | 6 · 240,00 · Ø 40,00 | merged away |
| B (target) | 10 · 600,00 · Ø 60,00 | 10 · 600,00 · Ø 60,00 | 10 · 600,00 · Ø 60,00 | — |
| B after | — | 16 · **480,00 · Ø 30,00** | 16 · 800,00 · Ø 50,00 | 16 · 800,00 · Ø 50 |
| C (third depot) | 14 · 560,00 · Ø 40,00 | **not listed** | 14 · 560,00 → 600,00 · Ø 40,00 → 42,86 | 14 · 600,00 · Ø 42,857142… |

Lindqvist: 5 + 5 → 5 at Ø 20,00 on both builds once the pair collapses,
and the collapse's line says „Ändert auch: UAT Verrechnung B 4.200,00 →
4.300,00“ on both. The apply answered „UAT Depot A in UAT Depot B
zusammengeführt: 2 Buchungen verschoben, 1 entfernt.“ on both. At 393 the
table becomes one block per position; the sprint's third-depot line reads
„Talmont Werkzeug AG in UAT Depot C · 14 → 14 · Ø Kosten: 40,00 → 42,86“.

### 2. The cash merge after a split

`UAT Konto Split 2` → `UAT Konto Split 1`, „als Duplikate entfernen“ for
both pairs. API: `GET /api/v1/cash_accounts/28/merge_preview?target_id=27`
(`portfolixir.cash_accounts.merge_preview`).

| | `main` | sprint |
|---|---|---|
| „Ändert auch: Brennholt Energie AG in UAT Depot Split …“ / `positions[].quantity_change` | **−3 Stück** / `"-3"` | −6 Stück / `"-6"` |
| holdings read, before → after the apply | 12 → 6 | 12 → 6 |
| `flow_changes` | `removed` −1000 (deposit) | `removed` −1000 (`view_id` null) and `boundary_removed` −150, `view_id` 2 („Nur Neuzugang“) |
| „Externe Zu- und Abflüsse“ in the dialog | **absent** | both rows, „zum gebuchten Wert“ |
| balance after the collapse | 850,00 | 850,00 |

### 3. The import preview of the misread CSV

„Importe“, the file uploaded. No `/api/v1` route previews or applies a
Portfolio Performance import, so there is no API figure for the preview;
the balance read beside it is `GET /api/v1/cash_accounts`
(`portfolixir.cash_accounts.list`).

- **Before:** „Anzahl pro Art: Kauf 2 · Einlage 2 · Entnahme 1“, and
  under the account „5 Buchungen neu“. Nothing says that one deposit is
  1.500.000,00.
- **After, nothing stored under the file's names:** „Was die Bestätigung
  bucht“: Kauf 2 · −2.305,00 EUR · größter −1.502,50 EUR; Einlage 2 ·
  +1.502.000,00 EUR · größter **+1.500.000,00 EUR**; Entnahme 1 · −500,00
  EUR. The account line: „Saldo bewegt sich um +1.499.195,00 EUR“.
- **After, with „Girokonto Beispielbank“ stored first** (over the API,
  with a set balance of 1.000,00 on 10.01.2025, after the two deposits):
  the same table; the account line „Saldo bewegt sich um −2.805,00 EUR“,
  under it „Die neuen Buchungen bewegen +1.499.195,00 EUR. Davon nimmt der
  gesetzte Saldo vom 10.01.2025 +1.502.000,00 EUR auf.“ The confirm
  („Erzeugte Transaktionen: 5“) moved the account's balance read from
  1.000,00 to −1.805,00: −2.805,00, the line's figure. Here the misread
  deposit is absorbed by the set balance, so the line's figure does not
  carry it; the table's largest deposit and the sentence still do.
- The before build booked the same file the same way (1.000,00 →
  −1.805,00); only its preview said nothing about amounts.
- At 393 the table scrolls sideways inside its frame with the kind column
  held, as the first slice shows; „Größter Betrag“ is cut at the frame's
  edge until it is scrolled.

### 4. The chart's cost line beside the Holdings tab (1J)

„Wertpapiere“ → „Ostra Mühlenwerke AG“ → „Diagramm“, „1J“,
„Einstandspreis“ on; then „Bestände“. `uat.js` reads the line back into
prices through the quote line's own scale (a straight line fitted through
each quote point's height against its close).

| | `main` | sprint |
|---|---|---|
| the line's values | 100,00, to the last quote | 100,00, then 75,00 to the last quote |
| its last point | 100,00, at the last quote | **75,00**, at the last quote |
| the Holdings tab | UAT Depot Kauf 10 · Ø 100,00; UAT Depot Lieferung 10 · Ø 50,00; „Gesamt“ 1.760,00 EUR, no Ø | the same |
| the holdings read | 1.000,00 + 500,00 over 20 = Ø 75,00 | the same |

The chart's axis runs from 87,40 to 100,60, the quotes' range: on the
sprint build the line falls from 100,00 on 02.03.2026 to 75,00 on
04.05.2026 as a slope that crosses the date axis, and its 75,00 stretch is
below the frame, so its end cannot be seen (findings 1 and 2).
„Talmont Werkzeug AG“ after step 1 (B 16 · Ø 50,00, C 14 · Ø 42,86): the
line ends at 46,67 = 1.400 / 30 on both builds, since a transfer between
two own depots changes no pooled cost; its 40,00 stretch is below that
frame too.

### 5. Wealth's „Daten als Tabelle“ beside „Anfangswert“

„Vermögen“, view „UAT Wealth“, 01.06.2026 – 04.12.2026. API: `GET
/api/v1/views/3/performance?from=2026-06-01&to=2026-12-04`
(`portfolixir.views.performance`): `start_value` "0", `net_external_flows`
"10300", `end_value` "10300", `ttwror` "0" on both builds. The card
„Anfangswert · Nettoflüsse“ says 0,00 EUR and +10.300,00 EUR on both.

| first row 06.2026 | Startwert | Endwert | Nettoflüsse |
|---|---|---|---|
| `main` | **10.000,00** | 10.000,00 | 10.000,00 |
| sprint | 0,00 | 10.000,00 | 10.000,00 |

The later rows are the same on both and chain (07.2026 starts at
10.000,00, 09.2026 ends at 10.500,00, 10.2026 at 10.300,00).

## Findings

| # | Severity | New in this sprint? | Finding |
|---|---|---|---|
| 1 | S2 | no (on `main`: Talmont's 40,00 stretch); on F1's surface | **The cost-basis line leaves the chart where the average cost lies outside the quotes' range.** The security chart's y-axis is the quotes' range (`overlays_extend_range?` is off on this page), and the line is not clipped to the plot: Ostra's 75,00 and Talmont's 40,00 are drawn below the frame, across the date labels, and the line's last point, the figure D-1's criterion 2 is about, cannot be seen. Repro: step 4's Ostra rows, „1J“, „Einstandspreis“ on. Pictures: `after-4-chart-1200.png`, `after-4-talmont-chart-1200.png`. |
| 2 | S3 | no (the points were joined the same way on `main`) | **A change of average cost is drawn as a slope between two bookings.** The line joins its booking-day points with straight segments, so Ostra's line falls from 100,00 on 02.03.2026 to 75,00 on 04.05.2026 across two months in which the cost stood at 100,00. A step would draw what the fold says. Picture: `after-4-chart-1200.png`. |
| 3 | S3 | no | **The Holdings tab has no combined average cost.** With the security in two depots the tab shows Ø 100,00 and Ø 50,00 and a „Gesamt“ row with value and result only, so the line's 75,00 (Talmont: 46,67 against 50,00 and 42,86) has no figure on the tab to be held against; it can be checked only from the holdings read (1.500 / 20). Picture: `after-4-holdings-1200.png`. |
| 4 | S3 | yes (the closing act's „why“ sentence) | **The absorbed amount breaks between figure and currency** at 1200: „… vom 10.01.2025 +1.502.000,00“ ends one line, „EUR auf.“ opens the next. Picture: `after-3-import-anchored-1200.png`. |
| 5 | S3 | no (on `main` too) | **The depot merge calls two depots „Konten“**: „1 gleiche Buchung in beiden Konten“. Picture: `after-1-depot-merge-1200.png`. |

**What became of them** (the orchestrator, after the walk): findings 1
and 2 are fixed on the branch („fix(chart): the cost-basis line stays on
the chart and steps on the day the average cost changes“, each with a
test seen red first), and finding 4 too („fix(imports): an amount in the
account line's why sentence keeps its figure and its currency on one
line“). Findings 3 and 5 are older and recorded on the polish lists of
the security page (#1365) and of the merge pages (#1363). The pictures
show the build the walk ran on, before those fixes.

**Seen and not counted:**
- At 393 the import table scrolls sideways with „Größter Betrag“ cut at
  the frame's edge: the first slice's design (`first-slice/README.md`).
- With a set balance after the misread deposit, the account line's figure
  (−2.805,00) does not carry the 1.500.000,00; the table and the sentence
  under the line do. That is the line's stated purpose (today's balance
  read), not a defect.
- The FIFO and TTWROR figures of the walk's rows are 0 by construction
  (no sale, a cash-only view); the walk tests where figures start, not
  their returns.

## The images

| Before | After | Shows |
|---|---|---|
| `before-1-depot-merge-1200.png`, `-393` | `after-1-depot-merge-1200.png`, `-393` | the depot merge's positions: Talmont at Ø 0,00 → 30,00 against 40,00 → 50,00, and the third depot's line |
| `before-2-cash-merge-1200.png`, `-393` | `after-2-cash-merge-flows-1200.png`, `-393` | the cash merge: −3 against −6 Stück, and „Externe Zu- und Abflüsse“ |
| `before-3-import-1200.png`, `before-3-import-393-01.png` | `after-3-import-1200.png` | the import preview: the chips against „Was die Bestätigung bucht“ and the account line |
| | `after-3-import-anchored-1200.png`, `after-3-import-anchored-393-01.png`, `-03` | the same file with a set balance stored: the line, its sentence (finding 4) and the table at 393 |
| `before-4-chart-1200.png` | `after-4-chart-1200.png`, `after-4-chart-393.png`, `after-4-holdings-1200.png` | Ostra's cost line (findings 1, 2) and the Holdings tab (finding 3) |
| | `after-4-talmont-chart-1200.png` | Talmont's line after the merge, ending at 46,67 |
| `before-5-wealth-table-1200.png` | `after-5-wealth-table-1200.png`, `after-5-wealth-card-1200.png`, `after-5-wealth-table-393.png` | Wealth's table: the first row's „Startwert“ beside the card's „Anfangswert“ |
