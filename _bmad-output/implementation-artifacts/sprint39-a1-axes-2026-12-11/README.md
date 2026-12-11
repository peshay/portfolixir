# Sprint 39 A1: the page sections' axes, before and after (#1594)

The pictures a correction owes (the sprint workflow: a correction shows
before and after): the return chart of the section „Wertentwicklung“ on
the starter dashboard „Bestände“ and the snapshot comparison on
„Snapshots“, at 393 and 1200 px, German, dark and light.

- **Before** (`before-*`): the story's base, the sprint branch at
  `67ce90a`. The values and dates are SVG text in 9 px monospace; from
  760 px of chart down they stand on the plot, and at 393 px the lowest
  value and the first date lie over each other at the origin („-0,4%“ and
  „11.12.2025“; „-0,1%“ and „12.09.2026“).
- **After** (`after-*`): the story's change. The interface's type at
  12 px with tabular figures in the chart language's text colour, the
  values in a gutter beside the plot, the dates under it, nothing on the
  plot.
- **Instance:** run from source in the story's worktree on a throwaway
  database seeded with the synthetic review seed
  (`priv/demo/finding_surfaces_seed.exs`), background fetch off; the two
  starter dashboards copied fresh.
- **Browser:** Playwright's `chromium-headless-shell`, locale `de-DE`,
  device scale 1, a window of 393 × 1400 and 1200 × 1400 px. Each picture
  is the section's part from its badge or legend to the line under the
  chart, clipped from the page; reduced to 256 colours with Pillow.
- File names: `<before|after>-<width>-<performance-section|snapshot-comparison>--<theme>.png`.

Every figure, name and date is synthetic. No figure moved: the values
the axis prints are the ticks the SVG printed before.
