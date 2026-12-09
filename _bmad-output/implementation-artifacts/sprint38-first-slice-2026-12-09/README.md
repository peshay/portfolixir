# Sprint 38's first slice: „Gesamtwert“ L and „Wertentwicklung“ L (K2)

The pictures the plan asks of the first slice (Sprint 38 plan, "The first
slice"): the two course tiles at L, drawn in the chart language, from the
sprint branch at `30aee25`, the commit CI passed.

- **Instance:** run from source on a throwaway database seeded with the
  synthetic review seed (`priv/demo/finding_surfaces_seed.exs`), background
  fetch off. A throwaway dashboard holds the two tiles side by side.
- **Browser:** Playwright's `chromium-headless-shell`, locale `de-DE`,
  device scale 2, at 1200 and 834 px, light and dark.
- **Periods:** „1J“, whose return is in the plus (+8,0 %), and „1M“, in
  the minus (−0,2 %).
- File names: `k2-l-tiles-<width>-<theme>-<plus|minus>.png`.

The deep dip in „Gesamtwert“'s „1J“ course is the seed's own: its step 25
overdraws the cash account 45 days back and pays it back two days later
(`priv/demo/README.md`, "A day of negative cash"). Every figure and name is
synthetic.
