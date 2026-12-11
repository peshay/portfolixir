# Sprint 39's first slice: „Überblick“ in the two narrow classes (W1 with W2)

The pictures the plan asks of the first slice (Sprint 39 plan, D-4): the
template „Überblick“ at 393 px (one column) and 700 px (the grid of two
units), DE locale, light and dark, from the sprint branch at `e987947`,
the commit with W1 and W2 that CI passed.

- **Instance:** run from source on a throwaway database seeded with the
  synthetic review seed (`priv/demo/finding_surfaces_seed.exs`),
  background fetch off.
- **Browser:** Playwright's `chromium-headless-shell`, locale `de-DE`,
  device scale 2, the whole page; the tab bar at the foot is set static
  so it does not cover a tile. Reduced to 256 colours.
- File names: `ueberblick-<width>-<theme>.png`.

What the slice shows: every tile in its one form, at its stored size, in
the stored order; the two S tiles „Datenqualität“ and „Abseits des
Ziels“ side by side at 700 px and one under the other at 393 px; the
plots of the L and XL tiles at 56 % of their tile's width. „Tops und
Flops“ L still draws both bodies of its switch: that is W3's, the next
story, as are the other tiles the gate's pending list names.

Every figure and name is synthetic.
