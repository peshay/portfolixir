# Sprint 41 — a widget shows everything, on every display and in place

**Status: ADOPTED by the merge of the Sprint 41 planning PR (#1610,
2026-12-14), and RECUT on 2026-12-15 at the owner's word.** The merge of
the recut's PR signs it (ADR-0026 step 1, as amended on 2026-10-08). The
two merges together sign:

- the decisions below;
- ADR-0062's amendment of 2026-12-13: a section is one content in every
  width class, and the starters „Steuern“ and „Prognosen“ (#1598,
  idea I57);
- that amendment's additions of 2026-12-15: a widget's full size opens
  in place and its foot leads nowhere else (idea I67), and a pinned
  widget's mark is a drawn pin;
- boards 01 to 04 of
  `design-language/mockups/ux-design-2026-12-13-sprint41/`;
- one rule in the story workflow and two in the sprint workflow, for
  Sprint 40's three process findings (D-8).

**What the recut of 2026-12-15 changed**, each at the owner's word of
that day:

1. **A correction.** The plan named #1579's ask 1 (the fuller L and XL
   contents) for the third widget pass. Sprint 39's Lane R had finished
   it (`sprint-status.yaml`, the close-out of 2026-12-12).
2. **Lane K, added.** „Das Pin-Emoji am Widget ist hässlich und passt
   nicht zum Design“: a widget with its own period marks it with a pin
   drawn in the app's icon set, not with the emoji 📌.
3. **Lane F, added** (idea I67, board 04). A widget should stand for
   itself: no „Ganze Ansicht →“ that leads to another screen, and to see
   more, the widget's full size in place. The owner asked to plan it
   into this sprint.
4. **Lanes T and P, moved to Sprint 42.** „Steuern“ and „Prognosen“ as
   starter dashboards stay decided (the amendment's point 2, board 03)
   and are built one sprint later, with „Cashflow“. *Why:* with Lane F
   the sprint would pass 50 commits, and the rule of about 40 is there
   because the size made the rework (Sprint 31: 58 against 35). Built
   after Lane F, the two tabs are built once, without the foot's link
   and with their full size. „beides“ keeps them here, as a second
   stacked PR.

A fresh implementation session builds the sprint as **one sprint PR**, on
the branch its environment assigns, or `agent/<provider>/sprint-41`. No
lane is risk tier: no figure is computed anew, nothing stored changes,
and the only bump is Lane M's (ADR-0036).

## What you need to do

1. **Merge the recut's PR, to adopt it.** Every choice below is decided,
   with its reason and a phrase that flips it. *Silence adopts each.*
2. **Look at board 04**
   (`ux-design-2026-12-13-sprint41/04-widget-fuer-sich--dark.png`): a
   widget that stands for itself.
   - *Adopted:* A. The foot's link elsewhere goes; „Vergrößern“ in the
     widget's head opens its full size in the dashboard, the plot across
     the width and its table under it. „ohne Vergrößern“ flips to B (the
     link goes with nothing in its place). „XL auch“ sets the XL tile's
     table under its plot too.
3. **Know what moved:** „Steuern“ and „Prognosen“ become dashboards in
   Sprint 42, not in this sprint. „beides“ keeps them here, as a second
   stacked PR.
4. **Board 02** (a section on a phone) stands as you adopted it with
   #1610: a section shows on a phone every row, column and figure it
   shows at the desk. „Kurzform behalten“ still flips it. **Board 03**
   stands for Sprint 42, without the link „Ganze Ansicht →“ in the feet
   it draws.

**No dashboard appears or disappears with this sprint, and no page
goes.** „Vermögen“, „Risiko“ and „Snapshots“ stay reachable through the
menu and through the links that lead to their forms.

**Nothing is asked during the sprint.** The first slice is shown as a look
(D-4).

**Not raised:**
- **Sprint 37's open decision** on #1362 (a built-in tree's page has no
  plan section and so no cash row). It is still yours, unchanged.
- **Three older S2 from Sprint 40's pins**, each for the fix lane: #1607
  (the merge preview's amount column), #1608 (the settlement form's
  prefill off by a cent), #1609 (a late benchmark's start named with two
  dates; its issue carries the recommended wording). Name one to a free
  session to have it fixed outside a sprint.
- The hyphen-minus in tabular figures (#1357) and decimal 3.2 (#1583).
- BMAD 7. Your silence keeps 6.12.4.

## The verification basis

- **`main` on 2026-12-13** is at `a3107aa`, Sprint 40's retrospective
  (#1605, merged on 2026-12-12). The calendar release `2026.12.9` was
  made that day.
  - CI on that commit: pre-commit, test, quality, advisories, browser,
    build, compose-smoke, migration-roundtrip, docs-site and
    human-accountability passed; the Release workflow passed.
  - No pull request is open (Dependabot's #1600 was emptied by Sprint
    40's M1 and closed). 61 issues are open; none is labelled S1.
- **Every finding of this plan was run on `a3107aa`**: a local instance
  on the review seed, its five starters stored by the boot, each section
  measured at 393 and 1200 px (board 01, its README):
  - **Four sections show less on a phone** than at the desk: „Beitrag je
    Position“ (5 rows and no column against 10 rows with six columns and
    the rows no position owns: 6 figures against 75), „Größte
    Einzelpositionen“ (3 of 5 columns; „Gewicht“ breaks over three
    lines), „Eigene Regeln“ (3 of 4 columns), „Kennzahlen“ (its value
    bridge without the term „Ergebnis“: 11 of 12 figures).
  - **Four scroll a table sideways inside their tile:** „Wertentwicklung“
    (its „Daten als Tabelle“), „Allokation“ (the drift table),
    „Vergleich gegen einen Snapshot“, „Snapshot-Liste“.
  - **Eight are one content already**, „Crashes“ with its table as rows.
    No section leaves its tile and no page scrolls sideways: that is the
    short form's work, which hides the four above.
  - **„Steuern“** has two sections, „Steuerfreier Verkaufsspielraum“ and
    „Erfasste Abrechnungen“, a tax subject and a tax year above them
    (the seed: „Owner“, 2025 and 2026, opening on 2025), and two entry
    forms behind disclosures. Its reads exist:
    `GET /api/v1/tax/trim_budget` (`holder`, `tax_year`) and
    `GET /api/v1/tax/statement_snapshots`.
  - **„Prognosen“** has two sections, „Kalibrierung“ (with its bands and
    its author and model table) and „Alle Prognosen“, the author and
    model filters above the page and the status filter above the list;
    no write. Its reads exist: `GET /api/v1/predictions/calibration`
    (`author`, `model`, `from`, `to`) and `GET /api/v1/predictions`.
  - **#1606** reproduces as its issue says: the three files that load
    the review seed per test and render a board wait with
    `render_async`'s default of two seconds
    (`dashboard_s_slots_test.exs`, `dashboard_m_companions_test.exs`,
    `dashboard_new_m_sizes_test.exs`); the fourth,
    `dashboard_anatomy_kinds_test.exs`, was given ten seconds with its
    reason for #1587. 123 test files call `render_async(view)` with the
    default; three of them load the seed.
- **For the recut, run on `f4ce542`** (`main` on 2026-12-15, this plan's
  first merge) on the same seed, at 1200 px (board 04 ①, its README):
  - **27 widgets stand on the five starters, and 25 carry a link in
    their foot**, under nine labels. 20 lead to another screen's view:
    „Ganze Ansicht →“ (15), „In Vermögen →“ (3), „Alle Fenster →“ (1),
    „Alle Trades →“ (1). Five lead to a form or a worklist: „Ziele
    bearbeiten →“, „Regeln bearbeiten →“, „Neuer Snapshot →“,
    „Vergleichen →“, „Wertpapiere prüfen →“.
  - **What the target pages hold beyond their sections** is forms:
    Risk's rules and crash windows, Snapshots' „Stand einfrieren“,
    Wealth's targets. Every section of Wealth's „Bestände“,
    „Allokation“, „Snapshots“ and of Risk is a widget kind.
  - **„Wertentwicklung nach Kategorien“** (`performance` at XL) and the
    section „Wertentwicklung“ set the table beside the plot from a tile
    width of 600 px and under it below (`app.css`, `.performance-xl`).
  - **The registry knows a size `full`** for two kinds (`performance`,
    `bitcoin_cycle`): „its own page, reached through „Ganze Ansicht“,
    and never a size a layout item may take“ (`dashboards/widgets.ex`).
  - **The icon set holds `:maximize` and `:minimize`**; the security
    page's chart uses them (`securities_live.ex`).
- **Not run:** the boards' options. Board 01 and board 04's ① are
  photographs of the app; every other tile on boards 02 to 04 is drawn.

## State of play, in six lines

1. **Sprint 40 is on `main`**: a page shows the context's figure, and
   step 3 of the architecture triage is built.
2. **Four of Wealth's seven tabs are dashboards** since Sprint 32;
   „Cashflow“, „Steuern“ and „Prognosen“ are still pages.
3. **A size is one content in every width class** since Sprint 39; a
   section is not, and four sections show less on a phone (#1598).
4. **A widget sends its reader elsewhere**: 20 of the 27 widgets on the
   starters end in a link to another screen that shows the same content
   again, and the owner wants the widget to stand for itself (I67).
5. **The pass that adds widgets** (Sprint 40's D-2) holds more than one
   sprint, and it now follows the two sprints that finish the tabs (D-2).
6. **One flake** (#1606) cost Sprint 40 two gate runs; it is the third
   of its class.

## Why this cut

- **One theme: a widget shows everything, on every display and in
  place.** Lane N makes a section one content on a phone; Lane F lets a
  widget show its full size where it stands, so its foot need not lead
  elsewhere. Both remove a place where a widget showed less than it has.
- **About 43 commits** (D-3), one PR, no stack. Sprints 39 and 40 were
  planned at about 44.
- **Cut, and where** (the rule of about 40): Lanes T and P, „Steuern“
  and „Prognosen“ as dashboards, go to Sprint 42 with „Cashflow“. With
  them and Lane F the sprint would pass 50 commits. They stay worked
  out at the end of this plan, and they gain by waiting: built after
  Lane F, their four kinds are built once, with no link to remove.
- **Left out, and why** (each flips by naming it):
  - **„Steuern“ and „Prognosen“ as starters**: Sprint 42 (D-2).
    „beides“ keeps them here, as a second stacked PR.
  - **„Cashflow“ as a starter, and „Vermögen“ leaving the menu**
    (#1611): Sprint 42.
  - **The pages themselves** (I67's second half): no page goes in this
    sprint. Sprint 42's planning lists per page what it holds that no
    widget draws, before one goes.
  - **The heatmap and the trading activity** (I60, #1563) with their
    decision record ADR-0063, and the themes „Performance“ and
    „Einkommen & Steuer“: Sprint 43 (D-2).
  - **„Kennzahlen“'s overlap with „Gesamtwert“** (#1579, ask 2) and a
    security per „Bitcoin-Zyklus“ tile (I66): with Sprint 43 if its count
    allows, else the third widget pass (D-2).
  - **The three older S2 of Sprint 40's pins** (#1607 to #1609): the fix
    lane.

## Lanes (one PR: M, N, F, K, then the docs)

**Lane M, maintenance (first; risk tier for its bumps, ADR-0036).**

| Story | What it does | Commits |
|---|---|---|
| M1 | **The version check**: Hex, npm, GitHub Actions, Elixir/OTP, the PostgreSQL image, BMAD core and the external modules. Each bump is its own commit; what is declined goes into the retrospective with its reason. `decimal` 3.2 stays declined until #1583 has its rule | 1–2 |
| M2 | **The `render_async` flake, as a class** (#1606; the sprint workflow's new planning rule, D-8). One helper in `test/support/` waits for a board loaded from the review seed with a time sized to that fixture, its reason in its doc (#1587's measurement: 0.42 to 0.68 s a board alone, fifteen times the worst); the four files that load the seed and render a board use it, `dashboard_anatomy_kinds_test.exs`'s own constant included. **Red first:** a source test in `test/invariants/` that refuses a test file which loads `finding_surfaces_seed` and calls `render_async/1` with the default; it names the three files today. No time bound is loosened beyond the measured reason | 1 |

**Lane N, a section on a phone** (ADR-0062's amendment of 2026-12-13,
point 1; board 02 A). Each story is built for the three classes at once
and checked at 393, 700 and 1200 px, and at 834 px on the grid.

| Story | What it does | Commits |
|---|---|---|
| N1 | **The gate.** `dashboard_widths.js` holds the sections as it holds the sizes: on the five starters, every section shows the same slots, the same figures, the same rows and the same cells per table column at 393, 700 and 1200 px, in both fonts; nothing in a section's tile scrolls sideways and nothing leaves it; the text floor and the 44 px targets hold. The walk says how many sections and cells it compared. **Red first:** today's page, on which the walk names the eight sections of board 01; its attack hides a column at 393 px, drops a row and gives a table `overflow-x: auto`, and sees each named. No section is excused for a later story (the walks carry no baseline) | 2 |
| N2 | **Tables as rows** (rule 1). „Beitrag je Position“ (the section) draws every row and column it draws at the desk, its rows no position owns too: the name and the contribution on one line, the bar under it, Anfang, Flüsse, Erträge, Kosten and Ende as pairs on the second; „Alle n anzeigen“ as at the desk. „Größte Einzelpositionen“: the weight beside the name, asset class, value and the threshold mark on the second line. „Eigene Regeln“: the state mark beside the name, measured and limit as two pairs, the rule's description under them. **Red first:** at 393 px each section's figures and rows equal those at 1200 px (today 6 of 75 for the first); no head word breaks; the screen's figures equal the API's for the same view and period | 2–3 |
| N3 | **No table scrolls sideways** (rules 1 and 3). „Daten als Tabelle“ of „Wertentwicklung“, the drift table of „Allokation“, „Vergleich gegen einen Snapshot“ and „Snapshot-Liste“ set their tables as rows under a tile width of 440 px. With it the narrow „Wertentwicklung“ draws its benchmark picker and its line as at the desk (#1598's case, the persona's older S2 of Sprint 40). **Red first:** no element in the four sections scrolls sideways at 393 px, each column's cells are there; the benchmark line is drawn at 393 px with a benchmark chosen | 2 |
| N4 | **The rest of the sections.** „Kennzahlen“ (Bestände) draws its value bridge whole at 393 px, „Ergebnis“ included (Anfang + Nettoflüsse + Ergebnis = heute); the eight sections board 01 found one content are walked and keep what works; „Kennzahlen des Portfolios“ colours a percent by its displayed value (#1358's line). **Red first:** the bridge's four terms at 393 px, equal to those at 1200 px and to the reads' figures (today the result is missing) | 1 |
| N5 | **The short forms go.** The compact slots of the section kinds, the rules in `app.css` only they used, the gettext entries left without a caller; a test that pinned a short form is rewritten to pin the same behaviour on the one form, or deleted with the story it told named in the commit. `widget.ex`'s moduledoc says that no kind draws a compact form now. **Red first:** a source test that no section kind passes a compact slot and that no rule in `app.css` selects a compact form inside a section | 2 |

**Lane F, a widget stands for itself** (idea I67; ADR-0062's amendment
of 2026-12-13, the addition of 2026-12-15; board 04 A). F3 follows N3,
which touches the same section.

| Story | What it does | Commits |
|---|---|---|
| F1 | **What a kind's full size draws.** The registry answers it for every kind (`Widgets.full_form/1`): its „Zeile“ where it registers one („Wertentwicklung“, „Beitrag je Position“, „Kennzahlen“, „Verkaufsrückblick“, and the others with a section), else its largest size. `GET /api/v1/widgets` and its MCP tool name it per kind in an added field, and the contract records the entry. The size key `full` of `performance` and `bitcoin_cycle` stays in `sizes` as the catalogue answers it today; its doc says it is the full size, no longer a page. A layout still refuses `full` for an item. **Red first:** every kind has a full form and it is one of its registered sizes; the catalogue's payload and the tool's schema name it | 1–2 |
| F2 | **The full size, in place.** „Vergrößern“ (the icon set's `:maximize`, a 44 px target, named for its widget) stands in the head of every item that is not a „Zeile“, before ⋯. It opens the address of the dashboard with that item named (`?full=`), and the dashboard draws that item alone: over the grid's whole width, as high as its content, in its full form, under the dashboard's own period and view, which apply as they do to the tile (a pinned period stays pinned). „Verkleinern“ (`:minimize`), Esc and the browser's back return to the dashboard at that item, the focus on its „Vergrößern“. Nothing is stored and nothing is journaled: the full size is a look, not a layout. It is not offered while the dashboard is edited. An address that names an item the layout does not hold opens the dashboard as it is. **Red first:** the click opens the address and the page holds exactly one widget, in its kind's full form; the layout and the journal are unchanged after it; back restores the dashboard; the figures at the full size equal the route's for the tile's period and view; a „Zeile“ shows no control | 2–3 |
| F3 | **A plot across the width, its table under it.** The section „Wertentwicklung“ at the levels „Kategorien“ and „Wertpapiere“ sets its table under its plot in every class; today the table stands beside the plot from a tile width of 600 px. So the full size of „Wertentwicklung nach Kategorien“ is the owner's example: it opens the section at the level „Kategorien“. The plot is 35 % of its width high, at least the height of the narrow rule of 2026-12-10 and at most 480 px. The table is a table from 440 px and rows under it (Lane N's rule 1). A full form that is a size's content (a kind with no section) is arranged as that size is in the one-column class, its plot at the full size's height. The XL tile on the grid stays as it is („XL auch“ flips that). **Red first:** at 1200 px the table's top lies under the plot's bottom and both span the tile's inner width (today they stand side by side); at 393 px the same content as rows; the figures equal the bands read's | 2 |
| F4 | **The foot leads nowhere else.** „Ganze Ansicht →“, „In Vermögen →“, „Alle Fenster →“, „Alle Trades →“ and „Wertpapiere →“ go from every kind (25 places pass a foot link today: 20 of the 22 widget modules, `movers_card.ex`, and `dashboard_live.ex` for the four tiles it draws itself). A link stays where it leads to a form or a worklist, named for what is done there: „Ziele bearbeiten →“ (`allocation_drift`), „Regeln bearbeiten →“ (`own_rules`), „Neuer Snapshot →“ (`snapshot_list`), „Vergleichen →“ (`snapshots`), „Wertpapiere prüfen →“ (`data_quality`). A row keeps its link to its security; „Bitcoin-Zyklus“, whose foot was its only way to its security, links the security's name. `Widget.frame/1`'s `full_href` is renamed for what it now carries, and the gettext entries left without a caller go. **Red first:** a source test in `test/invariants/` that a widget module passes a foot link only if it is registered there with its reason, as the boundary test registers its exceptions; it names every place that passes an unregistered one today. A test that pinned a removed link is rewritten to pin the full size, or deleted with the story it told named in the commit | 2 |
| F5 | **The gate holds the full size.** `dashboard_widths.js` opens the full size of every item on the five starters that offers one, at 393, 700 and 1200 px, in both fonts: nothing leaves the tile or scrolls sideways, the same slots and figures at the three widths, a plot's table under it, the text floor, the 44 px targets („Vergrößern“ and „Verkleinern“ too). The walk says how many full sizes it opened. **Red first:** its attack sets a table beside its plot and drops a figure at one width, and sees each named | 1 |

**Lane K, the pinned period's mark** (the owner, 2026-12-15; ADR-0062's
amendment of 2026-12-13, the addition of 2026-12-15). A correction: it
shows before and after as screenshots, light and dark.

| Story | What it does | Commits |
|---|---|---|
| K1 | **A drawn pin, not the emoji.** A widget with its own period shows „📌 Max“ today, the only pictograph emoji in the web layer (`widget.ex`, the period mark); every other glyph is the stroke set of `AppShell.icon/1`. The mark draws a `:pin` added to that set, 12 px, in the mark's own colour (the accent), hidden from a screen reader as the emoji was; the words „eigener:“ stay for a screen reader and in the tooltip, and the pill, its accent and its weight stay as they are. The mark's width is measured again in the head's line at 393 px. **Red first:** the pinned mark holds the set's `svg` and its text is „Max“ without the emoji; a source test in `test/invariants/` that no file under `lib/portfolixir_web/` holds a pictograph emoji (U+1F300 to U+1FAFF), which names `widget.ex` today. The commit lists the callers of the old text: `dashboard_anatomy_test.exs`, `dashboard_period_test.exs`, `dashboard_saved_period_test.exs`, `dashboard_theme_kinds_test.exs`, `test/browser/dashboard_period.js` | 1 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | **`DESIGN.md`**: a section's anatomy in the narrow classes (rows, pairs, the status mark, no short form); the head's „Vergrößern“, the full size and what it draws, a plot with its table under it, the foot without a way elsewhere, the pin of K1. **`EXPERIENCE.md`**: opening and leaving the full size, and where a link to a form stays. **The user documentation** in English and German: the dashboards page of the handbook (a section on a phone; the full size; every place that says „Ganze Ansicht“ or writes „📌“), the API and MCP page (the catalogue's full form). **The release notes**: what a section shows on a phone, the full size in place, the links that went. The lines of #1366 and #1358 the stories fixed are ticked, each named without a closing keyword | 2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **A section shows on a phone what it shows at the desk**: every row,
   column and figure, its table as rows, nothing scrolling sideways, no
   short form; `dashboard_widths.js` holds every section on the five
   starters with its attack cases and names how many it compared.
2. **A widget's foot leads nowhere else**: no kind links to another
   screen's view, and the links that stay lead to a form or a worklist,
   each registered with its reason.
3. **A widget's full size opens in place**: from every item that is not
   a „Zeile“, in the form its kind registers, with the tile's period and
   view, and nothing is stored; the gate opens each at three widths.
4. **A plot runs across the width with its table under it**, in the
   full size and in the section „Wertentwicklung“, in every class.
5. **A pinned widget's mark is drawn in the app's icon set**, and no
   file of the web layer holds a pictograph emoji.
6. **The `render_async` flake's class is closed**: one helper, sized to
   its fixture, and a source test that refuses the default where the seed
   is loaded.
7. **Every gate passes by registration.** The regressions the sprint
   introduced are counted apart, and none is an S1 at promotion.

### D-2: the order of the sprints (recut on 2026-12-15)

- **Sprint 41, this one.**
- **Sprint 42: the last three tabs become dashboards, and the pages
  go.** „Steuern“ and „Prognosen“ (Lanes T and P at the end of this
  plan), „Cashflow“ as a starter (its four facets as four section
  widgets, boarded on that planning PR), „Vermögen“ leaving the menu
  (ADR-0062 §9, #1611), and I67's second half: its planning lists per
  page what it holds that no widget draws (the forms, editing and
  deleting, the flows of several steps) and says where that lives once
  the page goes, before one goes.
- **Sprint 43: the figures of the pass that adds widgets**: the heatmap
  and the trading activity with their record ADR-0063 (I60, #1563), and
  the themes „Performance“ and „Einkommen & Steuer“. „Kennzahlen“'s
  overlap (#1579, ask 2) and I66 ride if its count allows.
- **Then step 4 of the triage** (the seams written down and gated,
  #1540), as Sprint 40's D-2 recommended, before the first split of
  step 5.
- **Then the third widget pass**: what Sprint 43 left of #1579's ask 2
  and of I66. #1579's ask 1, the fuller L and XL contents, is not in it:
  Sprint 39's Lane R finished it.

*Why the tabs before the figures:* the owner named the pages as nearly
obsolete, and every kind Sprint 43 adds is then built on the finished
anatomy.

**To flip:** „erst die Nähte“ puts step 4 before Sprint 42; „beides“
keeps Lanes T and P in this sprint, as a second stacked PR; „erst die
Heatmap“ puts Sprint 43's figures before Sprint 42's tabs. The phrase
„Cashflow jetzt“ of 2026-12-13 is spent.

### D-3: one PR, about 43 commits (recommended)

The count:
- **Build commits:** M 2–3, N 9–10, F 8–10, K 1 and D 2, so about 24.
- **The closing act:** about 0.7 per build commit, so about 17. Sprint
  40's took 8 for 26, Sprint 39's 24 for 31.
- **The close-out and the retrospective:** 2.

That makes **about 43**, three over the rule's about 40 and one under
what Sprints 39 and 40 were planned at.

**Shrink order** if the count passes 50 at the closing act (cut from the
top, and name the cut in the briefing):
1. N4's polish line on „Kennzahlen des Portfolios“ waits on #1358.
2. K1 waits for the fix lane.
3. F1's field in the catalogue and its tool waits for Sprint 42; the
   registry's function stays, and the briefing names the missing
   coverage as that sprint's.

**Never cut** N1, N2, N3, N5, F2, F3 or F4: each is a rule itself or its
gate. F4 is never built without F2: a link goes only where the full size
stands.

### D-4: the order of the work, and the first slice (recommended)

1. M first (M2 before any story runs the dashboard tests).
2. Then N1, red on today's page.
3. Then N2 and N3, and beside them F1 and F2. At most two story agents
   run tests at once (Sprint 30's carry-forward 3).
4. Then N4, F3, F4 and K1, then N5 once every section draws its one
   form, then F5.
5. Then D1, the closing act and the close-out.

**The first slice is the full size of „Wertentwicklung nach
Kategorien“** (F1 to F3), opened from the tile on „Überblick“, at 1200
and 390 px, DE locale, light and dark, from a commit the required checks
have passed, beside N2's „Beitrag je Position“ at 390 px before and
after. The session posts the screenshots on the PR and names them under
„What you need to do“ **as a look that asks nothing**. The work goes on,
and promotion does not wait.

**What the session decides without asking**, each with its reason in the
PR body:
- a wording the boards do not carry; the boards' strings are the default;
- the order of the pairs on a row's second line, where the board draws
  none (the table's column order is the default);
- where a section with many columns („Positionen“ with its picker) puts
  a third line;
- how the address names the item at its full size, and another name for
  the parameter if `full` collides with an existing one;
- a plot's exact height inside F3's rule, shown on the first slice;
- the pin's drawing in the icon set, as the set's other glyphs are drawn
  (24 px box, stroke 1.6).

Every story commit names the test it saw red first and the reason. A
story that adopts a rule lists every caller of the old one in its commit
body (the story workflow's seventh rule); N5 removes what every section
kind read, and F4 what every kind's foot passed. A change to the review
seed runs the tests that load it before its commit, and the session runs
the gettext merge once after a lane's picks (D-8). No gate ships with a
baseline or an exemption.

### D-5: the closing act and the UAT (recommended)

**The lenses**, each with at most five findings (sprint workflow §3):
- **Per group (N; F with K):** a correctness hunter and an edge-case
  hunter. Their cases: a section with one row and with none; a table with
  every column of „Positionen“'s picker on; a name longer than the tile;
  a figure of seven digits in the narrowest pair; a full size opened on a
  widget with a pinned period, with no data, and with an address that
  names an item the layout does not hold; a steering tree with one
  category and with twenty under the plot; the full size asked for while
  the dashboard is edited; back and forward through two full sizes; a
  curated template's dashboard, which is read-only; the keyboard alone.
- **A figure pass:** every figure a full size prints is held against the
  route's answer for the tile's period and view; every figure Lane N
  moves into a row is held against the same section at 1200 px.
- **A reach pass for F4:** for each link that went, the lens names where
  its content is reached now (the widget's full size, another widget, the
  menu) and reports any content that is reached by no way.
- **A design critic** against boards 02 and 04 and `DESIGN.md`, at 390,
  700, 834 and 1200 px, in both fonts and both themes.
- **A gate lens for N1 and F5:** it tries to hide a column, a row or a
  figure at one width, and to set a table beside its plot, without the
  walk seeing it, and reports what passed.

**The UAT persona** walks the review seed at 393 and 1200 px, light and
dark, and folds 393 → 700 → 393:
- it reads every section of „Bestände“, „Allokation & Ziele“,
  „Snapshots“ and „Risiko“ on the phone and at the desk, and names any
  figure it finds on one and not the other;
- it opens the full size of every tile on „Überblick“, on the phone and
  at the desk, returns each time, and names anything it reached through
  a foot's link on `main` and cannot reach now;
- it follows each of the five links that stayed to its form and comes
  back;
- it pins a period on a widget and reads its mark.

Its „before“ walk of `main` and every lens agent that runs the app do so
from a worktree of their own, and the session checks after each lens
that no server is left from it.

### D-6: the money semantics, and what moves for a reader (recommended)

**Nothing stored changes and there is no migration.** No booking, quote,
plan or derived value is written differently; no read changes its
answer. The full size is not stored: it is an address, and opening it
writes nothing and journals nothing. The boot stores nothing new.

**What a reader sees move**, each named in the release notes:
- on a phone, a section shows every row, column and figure it shows at
  the desk, its table as rows;
- a widget's foot no longer links to „Vermögen“, „Risiko“, „Snapshots“
  or „Cashflow“; the links to forms stay;
- „Vergrößern“ in a widget's head opens its full size in the dashboard;
- „Wertentwicklung“ sets its table under its plot at every width;
- a widget with its own period marks it with a drawn pin, not the emoji.

**The API and the MCP companion:** the widget catalogue names per kind
the form its full size draws (a contract entry: additive). No route
changes, and no payload loses a field.

**The coverage rule:** no capability is added. The full size is the
human's view of a form the catalogue already lists, and the agent reads
which one in the added field.

**No surface says what to do.** `metrics_carry_no_verdict_test.exs`
walks the catalogue's payload, the added field included.

### D-7: the carry-forwards

- **Sprint 40's open items:** #1606 is M2; #1607, #1608 and #1609 are
  named for the fix lane under „Not raised“; the older S3 on #1365,
  #1366 and #1357 are fixed where a story here touches their surface;
  #1598's case of a narrow „Wertentwicklung“ without its benchmark is
  N3's.
- **Sprint 40's process findings 1 to 3:** D-8.
- **Sprint 40's version check, declined:** `decimal` 3.2 (#1583), BMAD
  7.2.1, Playwright 1.66.0, Elixir 1.20 and OTP 28. M1 checks each
  again.
- **Sprint 37's open decision** on #1362 is listed under „Not raised“.

### D-8: the process change this PR carries (recommended)

Sprint 40's retrospective named three changes. This PR writes them with
their reasons:

- the sprint workflow's orchestration: after a lane's cherry-picks, the
  session runs `mix gettext.extract --merge` once and commits it with
  the lane, not after each pick (finding 1);
- the story workflow's twelfth rule: a change to the review seed runs
  every test that loads it before its commit (finding 2);
- the sprint workflow's planning: a flaky test that cost a gate run has
  its fix named in its issue before the next plan is written, and the
  plan schedules the fix for the whole class (finding 3). This plan does
  so with M2, and the bookkeeping writes the fix into #1606 (D-9).

`workflow_docs_test.exs` pins the three and was seen red first.

**How this planning kept the first-slice rule:** nothing is left to ask.
The choices a slice could have asked are on boards 02 to 04 with their
flips, and boards 01 and 04 ① were measured on the running app, not
assumed.

### D-9: bookkeeping after the merge (the planning session)

**Done on 2026-12-14, after #1610's merge:** comments on #1598, #1606,
#1563 and #1579 (the last with the correction of ask 1), and the thin
issue #1611 („Cashflow“ as a starter and „Vermögen“ leaving the menu).

**After the recut's merge:**
- **#1611** gets a comment: Sprint 42 also takes „Steuern“ and
  „Prognosen“ (Lanes T and P of this plan) and I67's second half, the
  pages.
- **#1563** gets a comment: the heatmap, the trading activity and
  ADR-0063 are Sprint 43's by D-2, after the tabs.
- **#1598 and #1606** stand as commented; the sprint PR's keywords close
  them.

## Moved to Sprint 42: Lanes T and P, as worked out

„Steuern“ and „Prognosen“ as starter dashboards stay decided (ADR-0062's
amendment of 2026-12-13, point 2; board 03). The recut of 2026-12-15
moves their building to Sprint 42, whose planning takes these stories as
they stand, with two changes Lane F brings: a kind's foot carries no
„Ganze Ansicht →“, and each kind registers its full form. The links
„Abrechnung erfassen →“ and „Freistellungsauftrag hinterlegen →“ lead to
forms and stay.

**Lane T, „Steuern“ as a dashboard** (the amendment, point 2; board 03).

| Story | What it does | Commits |
|---|---|---|
| T1 | **„Steuerfreier Verkaufsspielraum“** (`tax_budget`, „Zeile“): the page's budget section as a widget over `Tax.holder_summary/2`, the read behind `GET /api/v1/tax/trim_budget`. The tax subject and the tax year are the widget's own switches, not stored, opening where the page opens; `period: none`, `scope: none`; the footer names the year and the subject. The stale warning links „Neue Abrechnung erfassen →“ to `/tax` with the statement form open. One content in every class (Lane N's rules). **Red first:** every figure the widget prints equals the route's for the same subject and year (the test §1 asks for per kind); a switch to 2026 changes the figures to the route's for 2026; the widget at 393 px shows the figures it shows at 1200 px | 1–2 |
| T2 | **„Erfasste Abrechnungen“** (`tax_statements`, „Zeile“): the statements of the subject and year as rows, over the read behind `GET /api/v1/tax/statement_snapshots`; „Abrechnung erfassen →“ and „Freistellungsauftrag hinterlegen →“ link to `/tax` with that form open (`/tax?form=statement`, `/tax?form=order`, read by `TaxLive` as the disclosure's state), editing and deleting stay on the page, the stored allowance orders are linked. **Red first:** each statement's figures equal the route's; the two links open the page with the form open (today no address opens it) | 1–2 |
| T3 | **The starter „Steuern“** (`taxes`), its two widgets in the tab's order; the tab bar's „Steuern“ leads to it (`@starter_tabs`); the catalogue lists both kinds with their sources. **Red first:** a fresh boot stores „Steuern“ after „Risiko“ and records it; a second boot stores nothing; one deleted is not stored again; the tab links to the dashboard | 1 |

**Lane P, „Prognosen“ as a dashboard** (the amendment, point 2; board 03).

| Story | What it does | Commits |
|---|---|---|
| P1 | **„Kalibrierung“** (`prediction_calibration`, „Zeile“) over the read behind `GET /api/v1/predictions/calibration`, with the author and model filters inside, not stored; its bands and its author and model table as rows under 440 px. **„Alle Prognosen“** (`prediction_list`, „Zeile“) over the read behind `GET /api/v1/predictions`, with the status filter inside. Both `period: none`, `scope: none`, their footer saying so. **Red first:** each widget's figures and rows equal the route's for the same filter; a filter changes both to the route's answer for it; one content at 393 and 1200 px | 1–2 |
| P2 | **The starter „Prognosen“** (`predictions`), after „Steuern“; the tab bar's „Prognosen“ leads to it; the catalogue lists both kinds. **Red first:** as T3 | 1 |
