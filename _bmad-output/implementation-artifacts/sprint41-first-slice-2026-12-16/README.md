# Sprint 41's first slice: the full size of „Wertentwicklung nach Kategorien“

The pictures the plan asks of the first slice (Sprint 41 plan, D-4): the
full size of „Wertentwicklung nach Kategorien“ (F1 to F3), opened from
its tile on „Überblick“ with „Vergrößern“, at 1200 and 390 px, DE locale,
light and dark; beside it N2's „Beitrag je Position“ at 390 px, before
and after. **A look that asks nothing**: a comment changes the surface,
silence adopts it, and promotion does not wait for it.

- **Before:** `main` at `22003ba`.
- **After:** the sprint branch at `49b3a5e`, every lane and the closing
  act's fixes built (retaken there: the first pictures, from `d5c3e89`,
  showed the row form before the closing act gave a signed pair its
  colour back).
- **Instance:** each commit run from source on a database of its own,
  seeded with the synthetic review seed
  (`priv/demo/finding_surfaces_seed.exs`), background fetch off; the five
  starters stored by the boot. „Gesamtwert“ on „Überblick“ carries a
  pinned period (K1's pictures), which nothing here shows.
- **Browser:** Playwright's `chromium-headless-shell`, locale `de-DE`,
  device scale 2, a window tall enough that no fixed bar covers the
  widget. Each picture is the widget's tile. Reduced to 256 colours.

| File | Shows |
|---|---|
| `tile-1200-light.png`, `tile-1200-dark.png` | The XL tile on „Überblick“ at 1200 px, its table beside its plot as before („XL auch“ flips that); its head with „Vergrößern“ before ⋯, its foot without „Ganze Ansicht →“ |
| `full-1200-light.png`, `full-1200-dark.png` | Its full size at 1200 px (`/dashboards/1?full=performance`): the section „Wertentwicklung“ at the level „Kategorien“ and the series „Wert (EUR)“, the plot across the width (310 px high), the table under it, „Verkleinern“ in the head |
| `tile-390-light.png`, `tile-390-dark.png` | The same tile at 390 px: its one content |
| `full-390-light.png`, `full-390-dark.png` | Its full size at 390 px: the same content, the table as rows (name and value, then „Anteil“ and „Veränd.“ as pairs) |
| `beitrag-before-390-light.png`, `beitrag-before-390-dark.png` | „Beitrag je Position“ on „Bestände“ at 390 px on `main`: five rows with a bar, no column, „Ganze Ansicht →“ |
| `beitrag-after-390-light.png`, `beitrag-after-390-dark.png` | The same after N2: the ten rows the desk shows, each with its name and contribution, its bar, and Anfang, Flüsse, Erträge, Kosten and Ende as pairs; „Alle 42 anzeigen“; the rows no position owns and the sum; the warning whole |

The full size opened at „Gesamt“ and „% (TTWROR)“ on the first try,
which the plan's F3 rules out (the owner's example opens at
„Kategorien“); `820a361` fixed it before these pictures were taken.

Every figure and name is synthetic.
