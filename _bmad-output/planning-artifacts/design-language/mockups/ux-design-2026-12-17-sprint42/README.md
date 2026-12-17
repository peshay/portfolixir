# Planning board: Sprint 42 — forms and filters

Drawn on 2026-12-17 for the Sprint 42 planning PR. Sprint 42 builds
„Steuern“ and „Prognosen“ as starter dashboards, as board 03 of
`../ux-design-2026-12-13-sprint41/` draws them and without the link
„Ganze Ansicht →“ (board 04 there). This board puts the two choices
before the owner that those boards left open or drew differently from
the page, and it writes ADR-0062's amendment of 2026-12-17 (points 3
and 4).

The board's prose is German and addressed to the owner, and the drawn
tiles carry the app's DE labels. Everything else is English.

| File | What it is |
|---|---|
| `01-formulare-und-filter.html` → `--light.png`, `--dark.png` | **① „Alle Prognosen“**: the list carries status, author and model (A, recommended) or the status alone (B, as board 03 drew it), at 1200 and 393 px. **② A link to a form**: where „Neuer Snapshot →“ and „Ziele bearbeiten →“ land today (two photographs); the choice: the form stays on its page and the link opens it there (A, recommended; two photographs of the pages at the place the link will open them) or the form opens over the dashboard (B, drawn). **③ The two tax widgets with their foot**, no choice: no „Ganze Ansicht →“, and „Abrechnungen bearbeiten →“ in the foot of „Erfasste Abrechnungen“. |
| `photos/` | The four photographs, each light and dark, from the running app (`main`, `6f1242a`) on the synthetic review seed (`priv/demo/finding_surfaces_seed.exs`), DE locale, 393 px wide, the window's first 852 px, at 1x, reduced to 256 colours. |
| `board.css` | The board's stylesheet: Sprint 41's sheet, plus a form drawn over a dashboard. |
| `build.js` | Builds the page (`node build.js`). |
| `render.js` | Renders it light and dark at 1300 px and 1x (`node render.js`; Playwright's Chromium), reduced to 256 colours with Pillow. It first names every drawn tile whose content leaves its box and every photograph that did not load, and exits non-zero on one. |

## The measurement

A local instance of `main` (`6f1242a`) on the review seed, opened at 393
and 1200 px.

| Link | Where it lands today | What is there |
|---|---|---|
| „Neuer Snapshot →“ (`snapshot_list`, and `snapshots` with no snapshot yet) | `/snapshots`, at the top | the form's disclosure starts 1,283 px down at 393 px and 1,161 px down at 1200 px, in a window 900 px high, and it is closed |
| „Ziele bearbeiten →“ (`allocation_drift`) | `/portfolio?tab=allocation` | the allocation's plot and its drift table; one form, the classification picker. Targets are edited in the plan editor („Soll-Plan“) on the classification's page |
| „Regeln bearbeiten →“, „Vergleichen →“, „Wertpapiere prüfen →“ | `/risk`, `/snapshots?snapshot=…`, the securities list filtered to the held ones | what the link names: the own rules stand first on Risk, „Regel anlegen“ 179 px down at 393 px; the comparison is the first section of Snapshots; the list is a worklist. These stay as they are |

The form „Abrechnung erfassen“ on `/tax` has 16 fields; open, it is
1,171 px high at 393 px and 552 px at 1200 px. „Freistellungsauftrag
hinterlegen“ has two.

## The recommendation

### ① A: status, author and model

Flip phrase: „Liste nur mit Status“ (B).

*Why A:* the page filters both of its sections with one bar of author
and model above them, and the handbook documents the filtered list as a
link. On a dashboard each widget stands for itself (the addition of
2026-12-15), so the two widgets share no bar; with B the list could not
be narrowed to an author there. The list's read takes all three
(`GET /api/v1/predictions`: `author`, `model`, `status`).

### ② A: the form stays on its page, and the link opens it

Flip phrase: „Formulare im Dashboard“ (B; it needs a decision of its own
and a new plan).

The address names the form (`/tax?form=statement`, `/tax?form=order`,
`/snapshots?form=new`), and the page opens with that form open and in
view; opening writes nothing. „Ziele bearbeiten →“ leads to the plan's
editor on the classification's page, for the tree and the view the
widget measures.

*Why A:* a dashboard is a reading screen (ADR-0022, amendment of
2026-11-21, point 3) and a widget is one read (ADR-0062 §1). The
statement form is longer than a phone's window, and while its page
stays, B would keep the same form in two places.

## How it was drawn

The photographs of ② are the running app. The tiles of ①, ③ and
option B of ② are drawn by hand: a tile uses the board's own classes on
the app's tokens (`priv/static/app.css`). The two photographs under A
show the pages as they are today at the place the link will open them:
the tax form after a click on „Abrechnung erfassen“, the plan editor
after the way over „Klassifizierungen“.

## Synthetic data only

Every name and figure on a drawn tile is invented (`build.js`). The
photographs show the review seed, which is synthetic. No portfolio data,
no machine detail.

## Rebuilding

```bash
node build.js && node render.js
```

Run from this directory. `render.js` needs Playwright's Chromium (set
`PLAYWRIGHT_CHROMIUM_EXECUTABLE` for another browser). The photographs
under `photos/` are not rebuilt by these scripts; they were taken from a
local review instance.
