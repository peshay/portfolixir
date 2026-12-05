# Planning board: Sprint 37, R-027 — the view's cash target has one place

Drawn on 2026-12-05 for the Sprint 37 planning PR. It answers R-027 (#1531)
of the architecture review triage of 2026-11-24, step 2, together with
R-136: the cash target is the view's (ADR-0020), not a plan version's.
Today its only field sits inside the plan form, „Plan löschen“ promises
„nur noch IST“ and leaves the cash target stored, and after the delete no
screen shows or changes the figure that still steers.

UI labels are German, as the app's DE locale shows them („Soll-Plan“,
„Ansicht“, „IST“); everything else is English.

| File | What it is |
|---|---|
| `01-cash-ziel-der-sicht.html` → `01-cash-ziel-der-sicht--light.png`, `--dark.png` | Today's editor with a plan and after the delete. Variant A (recommended): a row „Cash-Ziel der Ansicht“ in the section's head with its own save ①, the delete's confirm text that says what stays ②, and the empty state that says what still steers ③; with a plan, without one, on an archived version and at 390 px. Variant B: the field stays in the plan form and the empty state gains the same field. |
| `render.js` | Renders the board to PNG at 1x, light and dark (`node render.js`; Playwright's Chromium). The PNGs were then reduced to 256 colours with Pillow. |

## The recommendation

**A** (flip: „Cash-Feld im Planformular lassen“, variant B).

- **The cash target leaves the plan form.** It gets its own row in the
  section's head, „Cash-Ziel der Ansicht“, with its input and its own
  button „Cash-Ziel speichern“. „Plan speichern“ no longer writes it. A
  blank field clears it.
- **The row is always there**: with a plan, without one, and on an
  archived version, where the plan's fields are disabled and this row is
  not. A draft's hint „Folgt dem aktiven Plan, bis diese Version aktiviert
  wird“ goes, because the field it explained is no longer in the version's
  form.
- **Its note says whose it is:** „Gilt für jeden Baum und jede
  Plan-Version dieser Ansicht. Gemessen am ganzen Portfolio.“
- **The plan's table shows it as a row without a field**, and the sum
  names both parts: „Σ Kategorien 95 % + Cash-Ziel 5 %“. The blank parent
  counts with its children's sum (AD-3 a).
- **The delete's confirm text says what stays:** „Plan dieser Ansicht
  löschen? Das Cash-Ziel der Ansicht (5 %) bleibt und steuert weiter.“
  With no cash target stored it keeps today's sentence, which is then
  true.
- **The empty state says what still steers:** „Die Kategorien haben kein
  Ziel. Cash wird am Cash-Ziel der Ansicht gemessen: 5 %.“

*Why not B:* it changes less, but it keeps two places for one figure. A
field inside a version's form reads as that version's target, which is
the confusion R-136 describes, and on a draft or an archived version the
field stays locked. A is one place whether or not a plan exists.

## How it was drawn

By hand, not from the running app. Every element inside a frame uses the
app's own classes from `priv/static/app.css` (`.soll-editor__head`,
`.soll-plan-versions`, `.soll-table`, `.soll-row--sum`,
`.soll-editor__actions`, `.soll-empty`, `.data-note`). The rules a story
adds are in the board's `<style>` block, marked „Proposal rules“
(`.soll-view-cash`, `.soll-row--cash-read`, `.soll-empty__steers`). The
number inputs are stand-ins, and the browser's confirm dialog is drawn as
a box under its frame.

## Synthetic data only

The view („Langfristig“), the tree („Strategie“), its categories and every
weight are invented; no portfolio data, no machine detail.
