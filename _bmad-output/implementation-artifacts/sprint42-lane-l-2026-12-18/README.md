# Sprint 42, Lane L: before and after

Corrections L1 and L2 of the Sprint 42 plan (ADR-0062's amendment of
2026-12-17, point 3; board `ux-design-2026-12-17-sprint42/01` ②). Each
picture is the window as the link opens the page, on the review seed
(`priv/demo/finding_surfaces_seed.exs`, synthetic data only), German, at
393 px (852 px high) and 1200 px (900 px high), device scale factor 2,
in the chromium-headless-shell the browser walks launch. "After" follows
the widget's link from a dashboard, as the operator does.

## L1: „Neuer Snapshot →“ opens the form

- `l1-before-393.png`, `l1-before-1200.png`: `/snapshots`, where the link
  led until now. The window shows the comparison; the disclosure „Neuer
  Snapshot“ is closed, its first field 1,346 px down at 393 px (1,224 px
  at 1200 px).
- `l1-after-393.png`, `l1-after-1200.png`: `/snapshots?form=new`, reached
  by „Neuer Snapshot →“ of „Snapshot-Liste“. The disclosure is open and
  the field „Name“ has the focus, inside the window, below the top bar and
  above the tab bar (at 393 px its top is at 515 px, the tab bar starts at
  796 px; at 1200 px at 730 of 900 px). The page is scrolled as far as it
  goes, so the field stands lower than the top bar's edge.

## L2: „Ziele bearbeiten →“ leads to the plan's editor

- `l2-before-393.png`, `l2-before-1200.png`: `/portfolio?tab=allocation`,
  where the link led until now: Wealth's „Allokation & Ziele“, the drift
  again, and no form that changes a target.
- `l2-after-393.png`, `l2-after-1200.png`: the address „Ziele bearbeiten
  →“ of „Allokation und Drift“ leads to on the seed,
  `/classifications/<the steering tree>?view=total&form=plan` (the widget
  reads the tree „Strategies“ in the view „Alles“). The editor „Soll-Plan“
  stands at the window's top: its heading has the focus, at 64 to 87 px,
  below the 52 px top bar, at both widths, with the plan's rows under it.
