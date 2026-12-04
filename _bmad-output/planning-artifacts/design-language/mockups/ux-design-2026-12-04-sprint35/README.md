# Planning board: Sprint 35, N-03 — the import preview shows the amounts it books

Drawn on 2026-12-04 for the Sprint 35 planning PR. It answers the second
half of N-03 (security review triage of 2026-11-11, D-3, adopted by #1487):
"the preview shows the amounts it will book". The first half, the CSV
reader that refuses a cell in another notation, shipped in Sprint 33 (L2,
#1491). A cell valid in both notations („1.500“) is still read as German.
These amounts are the second line of defence that D-3 names for it.

UI labels are German, as the app's DE locale shows them; everything else
is English.

| File | What it is |
|---|---|
| `01-vorschau-betraege.html` → `01-vorschau-betraege--light.png`, `--dark.png` | Today's preview. Variant A (recommended): „Was die Bestätigung bucht“, a table per kind and currency with the count, the sum and the largest single amount ②, and each cash account's mapping row with the amount its balance moves by ①, at the desk and at 390 px. Variant B: the kind chips gain their sum. |
| `render.js` | Renders the board to PNG at 1x, light and dark (`node render.js`; Playwright's Chromium). The PNGs were then reduced to 256 colours with Pillow. |

## The recommendation

**A** (flip: „Beträge nur an den Chips“, variant B).

- **The table replaces the chips** „Anzahl nach Art“. One row per kind and
  currency gives the count, the sum and the largest single amount, signed
  as the booking moves the account. Amounts are never added across
  currencies.
- **A cash account's mapping row** says by how much its balance moves,
  under its count line. The operator holds that figure against the bank
  statement.
- **The figures are the dry run's.** Only the rows the confirm writes
  count, under the operator's mapping: not the ones already imported, not
  the held-back ones, not the internal transfers. The applier already
  builds those rows (`simulated_row`); its projection gives the cash. A
  change of mapping recounts them, and they dim with the counts.
- **Privacy mode** hides the amounts as it hides every figure
  (`Format.figures_in`).
- **Depots get no amount.** A quantity per security would be a second
  table, and a buy at a misread price already shows in its amount.

*Why not B:* the chips count every entry of the file, the ones already
imported included, so a sum beside them would state more than the confirm
books. A sum alone hides one misread booking among many, and no account
says what its balance does.

## How it was drawn

By hand, not from the running app. Every element inside a frame uses the
app's own classes from `priv/static/app.css` (`.import-stats`,
`.kind-chips`, `.mapping-row`, `.data-table`). The rules a story adds are in
the board's `<style>` block, marked „Proposal rules“. The select in a
mapping row is a stand-in.

## Synthetic data only

The account name („Girokonto Beispielbank“) and every amount are invented;
no portfolio data, no machine detail.
