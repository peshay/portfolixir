# Sprint 42 — the first slice (plan D-4), 2026-12-19

The starter „Steuern“ (T1 to T3) and the page `/tax` as „Abrechnung
erfassen →“ opens it. Photographed from `9873775`, the head whose required
checks passed, on the review seed (`priv/demo/finding_surfaces_seed.exs`;
synthetic data), DE locale, at a device scale of 2. A look that asks
nothing.

| File | What it shows |
|---|---|
| `steuern-1200-light.png`, `steuern-1200-dark.png` | „Steuern“ at 1200 px, both themes: „Steuerfreier Verkaufsspielraum“ with its taxpayer and year switches and the stale note's „Neue Abrechnung erfassen →“; „Erfasste Abrechnungen“ with its two links to the forms and „Abrechnungen bearbeiten →“ |
| `steuern-390-light.png`, `steuern-390-dark.png` | the same at 390 px (whole page; the fixed tab bar is drawn where the window ended) |
| `tax-form-statement-390-light.png`, `tax-form-statement-390-dark.png` | `/tax?form=statement&holder=Owner&year=2025`, reached by clicking „Abrechnung erfassen →“ at 390 px: the form open, its first field focused, its label under the top bar no more |

Two corrections came out of the slice before it was taken: a form's
first field stopped with its label behind the top bar (`6c93dd0`), and
the widget's two form links were drawn in the text colour (`cc4aa5f`).
