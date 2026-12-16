# Sprint 41 K1: a pinned widget's mark is a drawn pin

Before and after the correction (Sprint 41 plan, Lane K; the owner,
2026-12-15). The head of „Gesamtwert“ M on „Überblick“, its period pinned
to „Max“, DE locale, light and dark, at 1200 and 393 px, device scale 2.

- **Before:** `main` at `22003ba`: „📌 Max“, the emoji in the accent pill.
- **After:** the sprint branch with K1: „Max“ after the stroke set's
  `:pin` (`AppShell.icon/1`, 24 px box, stroke 1.6, drawn at 12 px) in
  the mark's own colour. The pill, its accent and its weight are as
  they were; „eigener:“ stays for a screen reader and in the tooltip.
- **Instance:** each commit run from source on a database of its own,
  seeded with the synthetic review seed
  (`priv/demo/finding_surfaces_seed.exs`), background fetch off; the
  widget's period pinned through `Dashboards.replace_dashboard/3`.

| File | Shows |
|---|---|
| `k1-pin-before-1200-light.png`, `k1-pin-after-1200-light.png` | 1200 px, light |
| `k1-pin-before-1200-dark.png`, `k1-pin-after-1200-dark.png` | 1200 px, dark |
| `k1-pin-before-393-light.png`, `k1-pin-after-393-light.png` | 393 px, light |
| `k1-pin-before-393-dark.png`, `k1-pin-after-393-dark.png` | 393 px, dark |

At 393 px the mark keeps its width within a pixel (the glyph's 12 px and
its 3 px gap against the emoji's advance and a space), and the head stays
on one line.

Pictures reduced to 256 colours.

Every figure and name is synthetic.
