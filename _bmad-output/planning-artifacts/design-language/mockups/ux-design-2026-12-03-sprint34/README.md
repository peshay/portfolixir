# Planning board: Sprint 34, #1567 — a dashboard renamed and deleted on the screen

Drawn on 2026-12-03 for the Sprint 34 planning PR. It answers #1567 (no
screen renames or deletes a dashboard; since Sprint 32 four starters
arrive on their own) and is written into ADR-0062's amendment of
2026-12-03, point 5. The content per size and the shared lines of a row
(I63) were boarded on the Sprint 33 planning PR, in
`../ux-design-2026-12-03-sprint33-i63/`, and are not drawn again.

UI labels are German, as the app's DE locale shows them; everything else
is English.

| File | What it is |
|---|---|
| `01-umbenennen-loeschen.html` → `01-umbenennen-loeschen--light.png`, `--dark.png` | Variant A (recommended): the edit bar today and with a „Name“ field ① and „Dashboard löschen …“ ②, the delete dialog ③ (the app's `DeletePreviewDialog`), and the bar at 390 px. Variant B: both actions in a menu at the dashboard switcher in the top bar. |
| `render.js` | Renders the board to PNG at 1x, light and dark (`node render.js`; Playwright's Chromium). The PNGs were then reduced to 256 colours with Pillow. |

## The recommendation

**A, in the edit bar** (flip: „Umbenennen im Menü oben“, variant B).

- The name is part of the edit. „Fertig“ stores the name and the layout in
  one write (`Dashboards.replace_dashboard/3` takes both, with the
  lock_version the edit read), and „Zurücksetzen“ discards both.
- The delete is the bar's last button. It opens the delete dialog the app
  already uses for a classification, a category and a view: the dry run
  first, then the delete held to its answer.
- After the delete the page opens the menu's first dashboard, or the
  template „Überblick“ when none is left, as `/` does today.

*Why not B:* the switcher is a list of links today. Two actions in it make
a mixed menu, and the rename would need a second dialog beside the edit
mode. B is quicker only for a rename without an edit, which is rare.

## How it was drawn

By hand, not from the running app. Every element inside a frame uses the
app's own classes from `priv/static/app.css` (the dashboard bar, its edit
actions, `.modal.booking-delete-dialog`). The rules a story adds are in
the board's `<style>` block, marked „Proposal rules“. The top bar is a
stand-in: the shell is not changed. The tiles are placeholders that show
only their kind and size.

## Synthetic data only

The names are the starter dashboards' shipped names and one invented name
(„Meine Snapshots“); no figure, no portfolio data, no machine detail.
