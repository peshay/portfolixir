# Sprint 36 closing act: the documentation site read four ways (2026-12-05)

The closing act of the Sprint 36 plan (`sprint-plan-2026-12-04-sprint36.md`):
the documentation site built from the sprint branch, read by four lenses,
each in a session of its own, against the app run from source on throwaway
databases (background fetch off, a synthetic UI password and API token).
Every name, amount and date is the synthetic demo dataset of `priv/demo/`
or rows the lenses typed; nothing describes a real person or portfolio.
The databases were dropped at the end.

`../sprint36-first-slice-2026-12-05/` is the implementation session's
picture of the first slice. The pictures here are a selection, reduced to
256 colours: `uat-*` the newcomer's, `hunt-*` the correctness hunter's,
`a11y-*` the keyboard and screen-reader walk's, `fix-*` before (left) and
after (right) of the chrome fixes.

## The lenses

1. **Keyboard and screen reader** (A1–A5): the site at 1200 and 390 px,
   light and dark, by keyboard only, with the accessibility tree.
2. **Design critic** (D1–D5): the site against boards 01–03 of
   `ux-design-2026-12-04-sprint36-docs`.
3. **UAT persona** (U1–U8, the report's F1–F8): a newcomer who reads German
   and follows only the documentation site, from the start page through
   the install, the first import and the targets guide to a Wealth look-up.
4. **Correctness hunter** (C1–C5): every step and troubleshooting line of
   the four new guides, in English and German, done on a running instance;
   the MCP companion run over HTTP and stdio for the agent guide.

## The newcomer's walk, in short

- **Install.** This machine had no Docker daemon, so the Compose steps
  could not run; the app was started as the README's "Run from source"
  says. The login and the empty Overview (four cards at 0) were as written.
- **First import.** Every sentence matched the screen: JSON, 12 / 7 / 1 / 1,
  the „Default“ (EUR) line, the table (Kauf 7, −40.200,00; Einlage
  +50.000,00 …), the balance moving by +12.223,50, 12 created, and the
  second drop booking nothing.
- **Targets.** A tree of three categories, the plan 50 / 25 / 5 with cash
  20 (Σ 100 % ✓); Wealth read Kern 27,4 % against 50,0 %, drift
  −10.711,75 EUR, and Apple „Verkauf ≈ 19,13 Stück“ (3.251,31 ÷ 170).
- **Look-up.** „Vermögens-Multiplikator (1J) ×1,00“ was understood, but
  found only after a search and a fold.
- **Clicks from the German start page to the first-import guide:** 2 at
  1200 px and 2 at 390 px; the plan promised at most 3.

## Findings and what became of them

| # | Sev | Finding | Disposition |
|---|---|---|---|
| A1 | S2 | On the phone the open search panel covers the focus under it, and Escape does not close it (`a11y-phone-en-light-focus-under-search-panel.png`) | Fixed: Escape in the empty field closes it, leaving it closes it; walk check |
| A2 | S2 | "On this page" marks the wrong section after a jump (`a11y-toc-de-crashes-1200.png`) | Fixed: worked out from positions, a jump's target stays marked; walk check |
| A3 | S2 | The contents' heading, the search placeholder, status and result paths under 4.5:1; the field's border 1.6:1 (`a11y-contrast-de-1200-light.png`) | Fixed: the muted grey; the border 3:1; walk check |
| A4 | S2 | The empty search status is `display: none`, so its count is not heard | Fixed; walk check |
| A5 | S3 | A fold's + and − are read out with its heading | Fixed: an empty alternative; walk check |
| D1 | S2 | The Imports pictures show a repeat import („nothing to book“) under captions about the amounts booked | Fixed: the first import everywhere; `lookup-imports` and the orphaned `portfolio` retired; test |
| D2 | S2 | The sidebar opens at its top, the current page's link out of view (`fix-sidebar-1200.png`) | Fixed; walk check |
| D3 | S2 | The phone menu's chips are staggered, and „Menü“ looks like a text field (`fix-menu-390.png`) | Fixed: no stagger, a menu icon; walk check |
| D4 | S2 | The features page still carried the handbook's "Overview" and "Core Workflow" spec text | Fixed: back to the handbook's index, in F2 |
| D5 | S3 | One fold around a single-section page repeats its title; the German heading „Imports“ | Fixed: its subsections fold beside it (`fix-imports-1200.png`); „Importe“; one rest on #1590 |
| U1 / C4 | S2 | The targets guide says the drift shows as a weight and an amount; the column shows the amount only (`uat-crop-drift-tree-1200.png`) | Guide fixed; the app's side (chips on a weight not shown, the Overview card's sign) on #1366 |
| U2 | S2 | The install guide gives no route without Docker (`uat-docs-install-390.png`) | Fixed: run from source linked |
| U3 | S2 | The targets guide names only the drag; a tap route exists (`uat-app-tree-select-390.png`) | Fixed: "Move to category" |
| U4 | S2 | The wealth multiple is found only in the folded rules (`uat-docs-search-multiplikator-1200.png`) | Fixed: the first task names every figure of the band |
| U5 | S3 | Wealth's „Allokation & Ziele“ tab opens a dashboard (`uat-app-wealth-alloc-1200.png`); new categories share one colour | Guide says where it leads; the app's two halves on #1366 and #1362 |
| U6 | S3 | The guides say "sidebar"; on a phone „Pflege“ is under „Mehr“ (`uat-app-mehr-390.png`) | Fixed in the install guide |
| U7 | S3 | English asset-class names on the German Overview (`uat-app-overview-after-1200.png`) | #1362 |
| U8 | S3 | „In 10 Minuten loslegen“ beside a badge „etwa 5 Minuten“; „Anleitungen“ opens one guide; the preview table cut at 390 px (`uat-app-preview-390-full.png`) | The badge says „Lesezeit“; the top bar on #1590; the table on #1355 |
| C1 | S1 | A parent left empty counts as its children's sum in the plan editor but gets no target on Wealth, so every drift is measured against a smaller plan (`hunt-wealth-tree-en-US.png` against `hunt-wealth-tree-growth30-en-US.png`) | Known: #1484 / R-003, decided (AD-3), built by Sprint 37 A1; the guide now says to give the parent its own target |
| C2 | S1 | A renamed account whose every row carries the new name gets „+ Create new“ and the whole history again; "Decide…" only when other names have imported bookings (`hunt-import-renamed-en-US.png`, `hunt-import-decide-en-US.png`) | The guide fixed; the app does what the handbook says |
| C3 | S1 | A view's cash target shows on a tree without a plan, measured as if cash were the whole plan (`hunt-wealth-assetclass-en-US.png`) | Known: R-027 (#1531) and AD-3's cash answer, built by Sprint 37 A2 and L1; the guide names the symptom |
| C5 | S3 | Not every refusal carries a remedy | The guide fixed |

An emptied parent target that "Save plan" keeps (seen by the hunter) is
R-014 (#1520), built by Sprint 37's W1. No new issue was filed: every S1
and S2 the diff reaches was fixed on the branch, and the app's S1s were
already decided.

## What the hunter could not run

No Docker, so the install guide's Compose steps and the agent guide's
Compose route were checked against `docker-compose.yml`, `.env.example`
and the boot checks, not run; the MCP companion ran from its built `dist`
on Node 22 (the package declares 26). Not reached: the 429 lock after ten
failed tokens (the code matches the guide), the *not held* and *no quote*
chips, the Unassigned row, a real mouse drag, and three import bullets
(the English-notation callout, the size limit, an edited booking).
