# Sprint 37 closing act: the UAT persona's walk (2026-12-06)

The UAT of the Sprint 37 plan (`sprint-plan-2026-12-05-sprint37.md`, D-5):
a German-speaking operator who keeps a plan per view and wants it to read
the same on every surface. The persona walked the app before (`main` at
`13092db`) and after (the sprint branch at `3cca6c4`), took pictures, and
held every figure of a screen against the API's answer for the same view
and tree. It fixed nothing and edited no code.

`first-slice/` is the implementation session's picture of L1's row and is
not part of this walk.

## Setup

- **Two instances run from source**, each with a dev database of its own:
  a scratch checkout of `main` (before) and a worktree of the sprint
  branch (after). Background fetch off, a local API token, no UI password.
- **Browser:** Playwright's `chromium-headless-shell`, locale `de-DE`,
  device scale 2, at 1200 × 900 and at 393 × 852 (touch, mobile).
- **The whole walk ran four times:** after at 1200 and at 393 px, before
  at 1200 and at 393 px. The walk puts the instance back first (it deletes
  the plans of its three trees and clears the view's cash target), so each
  run types every plan again. The readings of the two widths were equal on
  both instances, string for string.
- **The editor was driven as an operator drives it:** click into a field,
  type, Tab or Enter, click „Plan speichern“ or „Cash-Ziel speichern“,
  accept the confirm dialog.
- **The API was used** to read, to build the three trees and to order
  them. The Overview's drift card follows the first custom tree, and the
  page offers no way to choose another (U7).
- **The MCP companion** of the after checkout was built and run over
  stdio (Node 22; the package declares 26) against the after instance.
- **Scripts:** `setup-trees.py` (the trees), `walk.js` with `lib.js` (the
  walk and its pictures), `mcp-compare.mjs` (the MCP tools against the
  API), `extra-cash-clear.js` (a side check of step 3).

## Data

Every name and amount is the synthetic review seed
(`priv/demo/finding_surfaces_seed.exs`) or a row the persona made. Nothing
describes a real person or portfolio.

- **Portfolio** „Demo Depot“, **view** „Ohne Krypto“. Its steering basis
  is 72.465,44 EUR, of which cash is 16.176,65 EUR (22,3 %). The view had
  no plan and no cash target at the start.
- **Three custom trees**, built over the API from the seed's securities:

| Tree | Categories (share of the view held) | For |
|---|---|---|
| Planprobe | Kern 34,6 %; Satellit (19,5 %) over Wachstum 12,9 % and Dividende 6,6 %; Anleihen 6,7 %; 16,8 % not assigned | R-003's shape |
| Strategy | Core 34,6 %; Satellite 17,7 %; Legacy 6,7 %; Loose 3,5 %; 15,1 % not assigned | A3's before and after |
| Auf Plan | Kern 34,6 %; Satellit (43,0 %) over Wachstum 12,9 % and Dividende 30,1 %; nothing unassigned | a view held on its plan |

The plan asked for holdings of about 46 / 38 / 8 / 8 % on „Strategy“. The
seed's view holds 22,3 % cash, so the four categories came out at 34,6 /
17,7 / 6,7 / 3,5 %.

## The exit criteria the walk could read

| D-1 | Result | Figures |
|---|---|---|
| 1. One sum | **PASS** | Editor „100% ✓“, Wealth „Σ Soll oberste Ebene: 100,0%“, API and MCP `top_level_target_sum` `"1"`, remainder `"0"`. Also 55 % / `"0.55"` with 45 % / `"0.45"`, and 105 % / `"1.05"`. Before: editor „100% ✓“ against `"0.6"` and „60,0%“ |
| 2. Held on plan drifts by 0 | **PASS** on screen, API and MCP; the policy read was not walked | Tree „Auf Plan“: every row „0,0 pp“ on the Overview, at most 0,05 EUR on Wealth, `drift_weight` at most 0.00000065 (the plan was typed to four places). Before: Kern −26,2 pp, cash −16,9 pp |
| 3. Cash against the whole | **PASS** | 22,3 % held against 5 %: Overview „+17,3 pp“, Wealth „12.553,38 EUR“, API `"0.1732326494…"`, with a plan, on a tree without one, and after „Plan löschen“. Before: +14,0 pp with the plan, −77,7 pp without one |
| 4. „Has a target“ decided once | **PASS** for what a screen shows; the source pin is a test's | Legacy (0 %): Soll „0,0%“, drift „4.862,50 EUR“ / „+6,7 pp“, „Verkauf ≈ 50,00 Stück“, `has_target: true`. Loose (blank): dashes, no hint, `has_target: false`, `drift_weight: null` |
| 5. A save writes what the form shows | **PASS** | The blanked row is gone from `GET …/targets`; a second save answers „Keine Änderungen zu speichern.“; the copy left 2 rows where `main` left 4 |
| 6. „Plan löschen“ says what stays | **PASS** for the confirm and what steers; L2's race needs a second writer and was not walked | „Plan dieser Ansicht löschen? Das Cash-Ziel der Ansicht (5 %) bleibt und steuert weiter.“ |

## The walk

### 1. R-003's plan: a blank parent over two targeted children

**Did.** On „Planprobe“ in the view: „Plan anlegen“, typed Kern 55,
Wachstum 25, Dividende 15, Anleihen 5, left Satellit blank, saved.
**Expected.** One sum on every surface.

| Surface | Before | After |
|---|---|---|
| Editor Σ | 100% ✓, „Kinder Σ 40%“ | 100% ✓, „Σ Kategorien 100 %“, „Kinder Σ 40%“ |
| Wealth, basis line | Σ Soll oberste Ebene: 60,0% — Abweichung gegen den verteilten Anteil | Σ Soll oberste Ebene: 100,0% |
| Wealth, Satellit | Soll —, drift — | Soll 40,0%, drift -14.861,48 EUR |
| Wealth, Kern | 55,0%, -41.329,15 EUR | 55,0%, -14.758,49 EUR |
| Wealth, Anleihen | 5,0%, -1.176,29 EUR | 5,0%, 1.239,23 EUR |
| Overview, Kern | Soll 91,7%, −57,0 pp | Soll 55,0%, −20,4 pp |
| Overview, Satellit | — — | Soll 40,0%, −20,5 pp |
| Overview, Anleihen | Soll 8,3%, −1,6 pp | Soll 5,0%, +1,7 pp |
| Overview, card | 3 Kategorien außerhalb ±5 pp | 4 Kategorien außerhalb ±5 pp |
| API `top_level_target_sum` / `unallocated_remainder` | `"0.6"` / `"0.4"` | `"1"` / `"0"` |
| API Satellit | `target_weight "0"`, `drift_weight "0.1949…"` | `target_weight "0.4"`, `target_source "children"`, `has_target true`, `drift_target_weight "0.4"`, `drift_weight "-0.2050836…"` |
| API Kern `drift_weight` | `"-0.5703291…"` | `"-0.2036624…"`, `drift_target_weight "0.55"` |
| API `drift_basis` | `allocated_portion` | `full_plan` |
| `GET …/targets` | 4 rows, none for Satellit | the same 4 rows |
| `GET …/position_targets` | no rows | no rows |
| MCP `portfolios.allocation`, `targets.list`, `targets.list_positions`, `plans.list`, `portfolios.cash_target` | not run | each equal to the API's answer, field for field |

On `main` the sums disagree (#1484): the editor says 100 %, every other
surface 60 %. After, they agree. Pictures:
`before/1-editor-r003-plan-1200.png`, `before/1-wealth-r003-plan-1200.png`,
`before/1-overview-drift-r003-plan-1200.png`; the same three names under
`after/`, at 1200 and at 393 px.

**The same shape held on its plan** (the amendment's first two examples).
On „Auf Plan“ the persona typed what the view holds: Kern 34,6338,
Wachstum 12,9183, Dividende 30,1247, Satellit blank, cash target 22,3232.

| Surface | Before | After |
|---|---|---|
| Editor Σ | 100% ✓ | 100% ✓, „Σ Kategorien 77,6768 % + Cash-Ziel 22,3232 %“ |
| Wealth | Σ 57,0%; Kern -18.966,51 EUR; cash -12.224,78 EUR | Σ 100,0%; Kern -0,04 EUR; Satellit -0,01 EUR; cash 0,05 EUR |
| Overview | Kern Soll 60,8%, −26,2 pp; Satellit — —; cash Soll 39,2%, −16,9 pp; 4 Kategorien außerhalb | Kern 0,0 pp; Satellit 0,0 pp; cash 0,0 pp; 0 Kategorien außerhalb |
| API sum | `"0.56957"` | `"1"` |
| API cash `drift_weight` | `"-0.1686981…"` | `"0.00000064944…"` |

Pictures: `before/1b-overview-held-on-plan-1200.png`,
`after/1b-overview-held-on-plan-1200.png`,
`after/1b-editor-held-on-plan-1200.png`.

### 2. An explicit 0 % beside a blank (A3)

**Did.** On „Strategy“: Core 50, Satellite 50, Legacy 0, Loose left
blank, saved with Enter. **Expected.** Legacy has a target, a drift and a
hint; Loose has none of the three.

| Surface | Before | After |
|---|---|---|
| Wealth, Legacy | Soll —, drift —, no hint | Soll 0,0%, drift 4.862,50 EUR, „Verkauf ≈ 50,00 Stück“ |
| Wealth, Loose | Soll —, drift —, no hint | Soll —, drift —, no hint |
| Overview, Legacy | 6,7% — — | 6,7% 0,0% +6,7 pp, „Legacy ≈ -4.862,50 EUR“ |
| Overview, Loose | 3,5% — — | 3,5% — — |
| Overview, card | 2 Kategorien | 3 Kategorien |
| API Legacy | `target_weight "0"`, `drift_weight "0.0671009…"`, position `rebalance_quantity "50"` | the same, with `target_source "own"`, `has_target true` |
| API Loose | `target_weight "0"`, `drift_weight "0.0352471…"`, `drift_value "2554.2"`, positions `rebalance_quantity "30"` and `"30"` | `target_weight "0"`, `target_source null`, `has_target false`, `drift_weight null`, `drift_value null`, positions `rebalance_quantity null` |
| API cash row (no cash target) | `drift_weight "0.2232326…"` | `has_target false`, `drift_weight null` |

On `main` the two screens showed both rows alike, and the API served
both with a full drift and a quantity that sells all of it. After, the
screens and the API tell the two apart, and agree. Pictures:
`before/2-wealth-zero-and-blank-1200.png`,
`before/2-overview-drift-zero-and-blank-1200.png`, the same names under
`after/`, and both at 393 px under `after/`.

### 3. The view's cash target, and „Plan löschen“

**Did, after.** On „Planprobe“ typed 5 into „Cash-Ziel der Ansicht“ and
pressed „Cash-Ziel speichern“. The flash said „Cash-Ziel der Ansicht
gespeichert: 5 %.“, the plan gained the row „Cash-Ziel der Ansicht — oben
geändert, zählt hier mit — 5%“, and the Σ read „Σ Kategorien 100 % +
Cash-Ziel 5 %“, „105% ✗“ (`after/3-editor-cash-row-105-1200.png`). The
persona lowered Kern to 50 and saved: „100% ✓“.
**Did, before.** The cash field was the last row of the plan table and
was saved with the plan (`before/3-editor-cash-target-with-plan-1200.png`
and `-393.png`).

| Cash row, held 22,3 % against 5 % | Before | After |
|---|---|---|
| Wealth, „Planprobe“ (with the plan) | Soll 5,0%, 10.137,87 EUR | Soll 5,0%, 12.553,38 EUR |
| Overview, „Planprobe“ | Soll 8,3%, +14,0 pp | Soll 5,0%, +17,3 pp |
| API, „Planprobe“ | `drift_weight "0.1398993…"`, sum `"0.6"` | `drift_weight "0.1732326494…"`, `drift_target_weight "0.05"`, sum `"1"` |
| Wealth, „Anlageklasse“ (no plan) | Soll 5,0%, -56.288,79 EUR | Soll 5,0%, 12.553,38 EUR |
| API, „Anlageklasse“ | `drift_weight "-0.7767673…"`; every category a full drift | `drift_weight "0.1732326494…"`; every category `has_target false`, `drift_weight null` |

**„Plan löschen“.**

| | Before | After |
|---|---|---|
| Confirm | Plan dieser Ansicht löschen? Die Vermögensseite zeigt dann nur noch IST. | Plan dieser Ansicht löschen? Das Cash-Ziel der Ansicht (5 %) bleibt und steuert weiter. |
| The section afterwards | „Kein Plan für diese Ansicht.“ and „Plan anlegen“; no cash field | the cash row with 5; „Kein Plan für diese Ansicht. Die Kategorien haben kein Ziel. Cash wird am Cash-Ziel der Ansicht gemessen: 5 %.“ |
| Wealth afterwards | not IST only: target mode, cash Soll 5,0%, -56.288,79 EUR | categories — —; cash Soll 5,0%, 12.553,38 EUR |
| Overview afterwards | cash Soll 100,0%, −77,7 pp, „≈ +56.288,79 EUR“ | categories — —; cash 5,0%, +17,3 pp; „Ziele auf Planprobe“ |
| API afterwards | cash target `"0.05"` stays; cash `drift_weight "-0.7767673…"` | cash target `"0.05"` stays; cash `drift_weight "0.1732326494…"`; no category target |

After, the confirm says what happens, and the screen shows it.
Pictures: `after/3-wealth-cash-row-with-plan-1200.png`,
`after/3-wealth-cash-row-tree-without-plan-1200.png`,
`after/3-editor-after-plan-loeschen-1200.png` (and `-393.png`),
`after/3-overview-after-plan-loeschen-1200.png`,
`after/3-editor-cash-target-with-plan-393.png`; under `before/` the
tree without a plan, the section and the Overview after the delete.

**A side check, after only:** the cash field emptied and saved with Enter
answered „Cash-Ziel der Ansicht gelöscht.“; the API read `null`, the Σ lost
the cash row and read 77,6768 % with 22,3232 % not allocated.

### 4. A blank weight, a save without a change, a copy over a plan

**Did.** On „Strategy“ (Core 50, Satellite 50, Legacy 0, cash 5 %):
emptied Legacy and saved; saved again; made a second plan of the tree in
the scope „Alles“ (Core 40, Loose 10; its cash target is the seed's
20 %); back in the view chose „Alles“ under „Aus anderer Ansicht
übernehmen…“ and saved.

| | Before | After |
|---|---|---|
| Legacy after the reload | still 0 | blank |
| `GET …/targets` after the blank | Core, Satellite, Legacy `"0"` | Core, Satellite |
| The second save | „Plan gespeichert“ | „Keine Änderungen zu speichern.“ |
| Note before the copy's save | none; the form shows cash 20 | „Speichern ersetzt diesen Plan durch die Kopie: 1 gespeicherte Zeile wird entfernt.“; the cash row stays 5% |
| Editor after the copy | Core 40, Satellite 50, Legacy 0, Loose 10, cash 20: „120% ✗“ | Core 40, Loose 10, cash 5 %: „55%“, „Nicht verteilt 45%“ |
| `GET …/targets` after the copy | 4 rows | Core `"0.4"`, Loose `"0.1"` |
| The view's cash target after the copy | `"0.2"`, overwritten with the source's | `"0.05"`, untouched |
| API sum after the copy | `"1.2"` | `"0.55"`, remainder `"0.45"`, `drift_basis allocated_portion`; Core `drift_target_weight "0.76"` (0,4 × 0,95 ÷ 0,5) |
| Wealth after the copy | „Σ Soll oberste Ebene: 120,0%“ and the overshoot warning | „Σ Soll oberste Ebene: 55,0% — Abweichung gegen den verteilten Anteil“ |

Pictures: `after/4-editor-save-without-change-1200.png`,
`after/4-editor-copy-preview-1200.png` (and `-393.png`),
`after/4-editor-copy-result-1200.png`,
`before/4-editor-copy-result-1200.png`.

### 5. A built-in tree from Wealth's hint (L3, #1532)

Walked first, while the view had neither a plan nor a cash target.
**Did.** On Wealth chose „Anlageklasse“; read the hint; went to the tree.

| | Before | After |
|---|---|---|
| Wealth's hint | „Kein Soll-Plan für diese Ansicht — es wird nur die Ist-Aufteilung gezeigt. Plan für diese Ansicht anlegen“, a link | the first sentence, then „Ein Soll-Plan auf einem vordefinierten Baum wird über die API oder vom Agenten geschrieben (portfolixir.targets.set).“; no link |
| The same widget on the dashboard „Allokation & Ziele“ | the same link | the same sentence, no link |
| Where the link leads | the tree's page, which has no plan section and no word about it | there is nothing to follow; the tree's page, opened by hand, says the same sentence under the view chips |

Pictures: `before/5-wealth-builtin-hint-1200.png`,
`before/5-tree-page-builtin-1200.png`, the same names under `after/`,
and `after/5-wealth-builtin-hint-393.png`.

### 6. Figures, format and copy throughout

- **Every figure read on a screen was the API's, rounded:** the weights
  to one place (0.3463375… as „34,6%“), the amounts to the cent
  (`-14758.4917…` as „-14.758,49 EUR“), the hints to two places
  (`-22.1839…` as „Kauf ≈ 22,18 Stück“). No figure of the after instance
  was contradicted between two surfaces, in any step, at either width.
- **The MCP tools answered what the API answered,** compared as whole
  JSON documents in the state of step 1.
- **The German copy** of the new row, the flashes, the confirm and the
  built-in note read naturally. What would slow this operator down is in
  the findings below.
- **A reading the operator has to learn:** a cash target is the view's,
  so setting 5 % turned the 100 % plan of every tree of the view into
  „105% ✗“ until room was made. The row's note says so („Gilt für jeden
  Baum und jede Plan-Version dieser Ansicht“), and the Σ line shows the
  two parts.
- **A reading the agent has to learn**, and the reference states it: a
  row without a target still carries `target_weight "0"`, and
  `has_target` tells it from a stored 0 %.

## Findings

No S1 and no S2. Seven S3.

| # | Sev | Surface | What | Evidence | Introduced by | On the diff |
|---|---|---|---|---|---|---|
| U1 | S3 | Wealth and dashboard allocation widget | Where only the view's cash target steers (after „Plan löschen“, or on a tree that never had a plan) the basis line says „Plan auf Planprobe · Σ Soll oberste Ebene: 5,0%“ and each category's dash reads „Der Plan setzt kein Soll“. The editor says „Kein Plan für diese Ansicht“ and the Overview „Ziele auf Planprobe“ | `after/3-wealth-cash-row-tree-without-plan-1200.png` beside `after/3-editor-after-plan-loeschen-1200.png` and `after/3-overview-after-plan-loeschen-1200.png` | Older (`main` words it so); the „Der Plan setzt kein Soll“ text is Sprint 37's | Yes (the widget, and L1's empty state beside it) |
| U2 | S3 | Plan section | A percent is written three ways in one table: „Σ Kategorien 95 % + Cash-Ziel 5 %“ with a space, „100%“, „5%“ and „Kinder Σ 40%“ without, and the flash „5 %“ with | `after/3-editor-cash-target-with-plan-393.png`, `after/4-editor-copy-preview-1200.png` | Sprint 37 (the Σ line's parts and the cash row are new) | Yes |
| U3 | S3 | Plan section, the copy | After a view is chosen the select falls back to „— Ansicht wählen —“, so the screen no longer names the plan standing in the form. The note about the replacement stands under the two buttons, after „Plan speichern“, and counts the rows removed, not the rows overwritten | `after/4-editor-copy-preview-1200.png`, `-393.png` | The note is Sprint 37's; the select's reset is older | Yes |
| U4 | S3 | Classifications, a built-in tree | The page of a built-in tree has no plan section, so „Cash-Ziel der Ansicht“ cannot be set there; an operator reaches it only on a custom tree's page. The new sentence sits directly on the warning under it, without a gap. Needs a choice; recommended: show the cash row on a built-in tree's page too | `after/5-tree-page-builtin-1200.png` | Sprint 37 (L1's row, L3's note) | Yes |
| U5 | S3 | Wealth, the drift column | The drift is an amount only, without percentage points, with a hyphen for minus and no plus sign („1.239,23 EUR“ beside the Overview's „+1,7 pp“). D-1.3's „+3.0 pp on Wealth“ can be read there as an amount only | `after/3-wealth-cash-row-with-plan-1200.png` beside `after/3-overview-after-plan-loeschen-1200.png` | Older (#1366, #1357) | The widget is; the column's format is not |
| U6 | S3 | Wealth at 393 px | The table shows Kategorie and Drift; in the row „Nicht zugeordnet“ the value stands under the Drift heading, and „Unterkategorien Σ 40,0% (kein eigenes Gewicht)“ is cut | `after/1-wealth-r003-plan-393.png` | Older (the same on `main`) | No |
| U7 | S3 | Overview | The drift card reads the first custom tree and offers no choice, so a plan on any other tree never shows there. „Abseits des Ziels“ counts child categories the table beside it does not list (5 counted, 3 rows beyond ±5 pp) | `after/1-overview-drift-r003-plan-1200.png` | Older | No |

## Not walked, and why

- **The policy read** of D-1.2: the three trees carry no policy rule, and
  none was written.
- **L2's race** („Plan löschen“ after another writer activated a
  successor): it needs a second writer at the click.
- **A plan on a built-in tree written over the API**, and how its page
  shows it.
- **A comma typed into a weight.** The test browser's number fields
  follow its own language, not the page's, and drop the comma („22,3232“
  became 223232, which the store refused with „muss zwischen 0 und 100 %
  liegen“). A German browser takes the comma; this walk typed a point.
- **Dark theme and the 834 px width:** the design critic's.
- **The companion on Node 26:** it ran on Node 22.
