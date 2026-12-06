# Sprint 37, the first slice: the cash target's row in the plan section (L1)

D-4's first slice of the Sprint 37 plan
(`sprint-plan-2026-12-05-sprint37.md`: "screenshots of the plan section on
the PR: with a plan, without one and on an archived version, at 1200 and
390 px, DE locale, light and dark"), photographed by the implementation
session on 2026-12-06 from the sprint's branch (retaken after the
closing act made the row a bar of labelled controls, its note one sentence
and the table as wide as its frame on a phone), for the owner's look at
the running result beside the board
(`ux-design-2026-12-05-sprint37`, 01 variant A).

- **The data** is synthetic and is what the browser walk's `seed/0` in
  `test/browser/plan_cash_row_test.exs` builds, under a shorter view name:
  a development database of its own with one portfolio, the view
  „Langfristig“, the tree „Strategie“ (Core 60 %, Satellite blank over
  „Sat eins“ 20 % and „Sat zwei“ 15 %), „Plan 2025“ archived beside the
  active „Plan 2026“, the view's cash target 5 %, and the tree „Regionen“
  (one category, „Europa“) with no plan in that view. No securities, no
  bookings. Nothing describes a real person or portfolio.
- **The server** is the app run from source (`mix phx.server`) on a free
  loopback port, with `PORTFOLIXIR_BACKGROUND_FETCH=off`.
- **The browser:** Playwright's `chromium-headless-shell`, device scale 2,
  UTC. German comes from the browser's language (`locale: "de-DE"`, which
  the app reads from `Accept-Language`); the theme from the key the app
  reads before it paints (`localStorage` `portfolixir-theme`, `light` or
  `dark`). Each picture is the section `#soll-editor` with 12 px of the
  page around it, taken in a viewport as tall as the page, so that the
  phone layout's fixed bars stand clear of it. The pictures are as
  Playwright wrote them, not reduced.
- **`first-slice.js`** made the pictures: `node first-slice.js
  http://localhost:<port> <out dir> '{"view": …, "tree": …, "regions": …,
  "archived": …}'`, with the ids of the seeded rows.

| File | What it shows |
|---|---|
| `1-with-plan-1200-light.png`, `-dark.png` | With a plan, at the desk: the row „Cash-Ziel der Ansicht“ in the section's head (label, field, „Cash-Ziel speichern“ on one line, the one-sentence note under them), the active „Plan 2026“, and in its table the cash target as a row without a field above „Σ Kategorien 95 % + Cash-Ziel 5 %“ |
| `1-with-plan-390-light.png`, `-dark.png` | The same on a phone: the label above the field and its save |
| `2-archived-1200-light.png`, `-dark.png` | „Plan 2025“ picked: the archived note, the plan's fields disabled, the row's field and save still open |
| `2-archived-390-light.png`, `-dark.png` | The same on a phone |
| `3-without-plan-1200-light.png`, `-dark.png` | The tree „Regionen“, which has no plan in the view: the row, then the empty state with the sentence that says what cash is measured against |
| `3-without-plan-390-light.png`, `-dark.png` | The same on a phone |
