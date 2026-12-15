# Sprint 41 — a section is one content on every display

**Status: ADOPTED by the merge of the Sprint 41 planning PR.** The merge is
the signature (ADR-0026 step 1, as amended on 2026-10-08). It signs:

- the decisions below;
- ADR-0062's amendment of 2026-12-13: a section is one content in every
  width class, and the starters „Steuern“ and „Prognosen“ (#1598,
  idea I57);
- boards 01 to 03 of
  `design-language/mockups/ux-design-2026-12-13-sprint41/`;
- one rule in the story workflow and two in the sprint workflow, for
  Sprint 40's three process findings (D-8).

**Corrected on 2026-12-15**, after the merge, at the owner's word: the
plan named #1579's ask 1 (the fuller L and XL contents) for the third
widget pass, in „Why this cut“ and in D-2. Sprint 39's Lane R had
finished it (`sprint-status.yaml`, the close-out of 2026-12-12). Both
passages now say so.

**Added on 2026-12-15**, at the owner's word („das Pin-Emoji am Widget
ist hässlich und passt nicht zum Design“): Lane K, one story. A widget
with its own period marks it with a pin drawn in the app's icon set, not
with the emoji 📌. It is one commit more (D-3). „ohne Symbol“ flips it
to no glyph at all: the accent and the tooltip alone mark the pin.

A fresh implementation session builds the sprint as **one sprint PR**, on
the branch its environment assigns, or `agent/<provider>/sprint-41`. No
lane is risk tier: no figure is computed anew, nothing stored changes but
the two starters the boot stores, and the only bump is Lane M's
(ADR-0036).

## What you need to do

1. **Merge, to adopt the plan.** Every choice below is decided, with its
   reason and a phrase that flips it. *Silence adopts each.*
2. **Look at board 02**
   (`ux-design-2026-12-13-sprint41/02-schmale-zeile--dark.png`): a
   section on a phone.
   - *Adopted:* A. A section shows on a phone every row, column and
     figure it shows at the desk, its table as rows. „Kurzform behalten“
     flips to B (today's short form stays, as a named exception).
3. **Look at board 03** (`03-steuern-und-prognosen--dark.png`): „Steuern“
   and „Prognosen“ as dashboards.
   - *Adopted:* A. A tax widget keeps the page's switches for the tax
     year and the tax subject. „Steuerjahr aus dem Zeitraum“ flips to B
     (the year follows the top bar's period).
   - *Adopted:* two widgets for „Prognosen“, one read each. „Prognosen
     als ein Widget“ flips it.

**Once the sprint PR is merged, two dashboards appear in the menu** on
the first start of that release: „Steuern“ and „Prognosen“, after
„Risiko“. You can
rename, change or delete them like the four before them; one you delete
is not stored again.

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
- **Not run:** the boards' options. Board 01 is photographs of the app;
  every tile on boards 02 and 03 is drawn.

## State of play, in five lines

1. **Sprint 40 is on `main`**: a page shows the context's figure, and
   step 3 of the architecture triage is built.
2. **Four of Wealth's seven tabs are dashboards** since Sprint 32;
   „Cashflow“, „Steuern“ and „Prognosen“ are still pages.
3. **A size is one content in every width class** since Sprint 39; a
   section is not, and four sections show less on a phone (#1598).
4. **The pass that adds widgets** (Sprint 40's D-2) holds more than one
   sprint: about 48 commits with everything in it (Why this cut).
5. **One flake** (#1606) cost Sprint 40 two gate runs; it is the third
   of its class.

## Why this cut

- **One theme: a section is one content on every display.** The sixteen
  sections of today's starters follow the rule of 2026-12-10, and the
  four sections of „Steuern“ and „Prognosen“ are built by it from their
  first commit. The two tabs ride because they are sections: built now,
  they are built once; built after, they would be built with a short
  form this sprint removes.
- **About 40 commits** (D-3), one PR, no stack.
- **Cut, and where** (the rule of about 40): the pass that adds widgets
  would take about 48 with „Cashflow“, the heatmap and the trading
  activity in it. **Sprint 42 takes „Cashflow“**: its four facets are
  four reads and the largest of the three tabs, and the theme
  „Einkommen & Steuer“ is drawn from them and from the trading activity,
  so they belong together with ADR-0063.
- **Left out, and why** (each flips by naming it):
  - **„Cashflow“ as a starter, and „Vermögen“ leaving the menu**: Sprint
    42 (D-2). „Cashflow jetzt“ puts it here and cuts the sections in two.
  - **The heatmap and the trading activity** (I60, #1563) with their
    decision record ADR-0063, and the themes „Performance“ and
    „Einkommen & Steuer“: Sprint 42.
  - **„Kennzahlen“'s overlap with „Gesamtwert“** (#1579, ask 2) and a
    security per „Bitcoin-Zyklus“ tile (I66): with Sprint 42 if its count
    allows, else the third widget pass (D-2).
  - **The three older S2 of Sprint 40's pins** (#1607 to #1609): the fix
    lane.

## Lanes (one PR: M, N, T, P, K, then the docs)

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
| N1 | **The gate.** `dashboard_widths.js` holds the sections as it holds the sizes: on the five starters and on „Steuern“ and „Prognosen“ once they exist, every section shows the same slots, the same figures, the same rows and the same cells per table column at 393, 700 and 1200 px, in both fonts; nothing in a section's tile scrolls sideways and nothing leaves it; the text floor and the 44 px targets hold. The walk says how many sections and cells it compared. **Red first:** today's page, on which the walk names the eight sections of board 01; its attack hides a column at 393 px, drops a row and gives a table `overflow-x: auto`, and sees each named. No section is excused for a later story (the walks carry no baseline) | 2 |
| N2 | **Tables as rows** (rule 1). „Beitrag je Position“ (the section) draws every row and column it draws at the desk, its rows no position owns too: the name and the contribution on one line, the bar under it, Anfang, Flüsse, Erträge, Kosten and Ende as pairs on the second; „Alle n anzeigen“ as at the desk. „Größte Einzelpositionen“: the weight beside the name, asset class, value and the threshold mark on the second line. „Eigene Regeln“: the state mark beside the name, measured and limit as two pairs, the rule's description under them. **Red first:** at 393 px each section's figures and rows equal those at 1200 px (today 6 of 75 for the first); no head word breaks; the screen's figures equal the API's for the same view and period | 2–3 |
| N3 | **No table scrolls sideways** (rules 1 and 3). „Daten als Tabelle“ of „Wertentwicklung“, the drift table of „Allokation“, „Vergleich gegen einen Snapshot“ and „Snapshot-Liste“ set their tables as rows under a tile width of 440 px. With it the narrow „Wertentwicklung“ draws its benchmark picker and its line as at the desk (#1598's case, the persona's older S2 of Sprint 40). **Red first:** no element in the four sections scrolls sideways at 393 px, each column's cells are there; the benchmark line is drawn at 393 px with a benchmark chosen | 2 |
| N4 | **The rest of the sections.** „Kennzahlen“ (Bestände) draws its value bridge whole at 393 px, „Ergebnis“ included (Anfang + Nettoflüsse + Ergebnis = heute); the eight sections board 01 found one content are walked and keep what works; „Kennzahlen des Portfolios“ colours a percent by its displayed value (#1358's line). **Red first:** the bridge's four terms at 393 px, equal to those at 1200 px and to the reads' figures (today the result is missing) | 1 |
| N5 | **The short forms go.** The compact slots of the section kinds, the rules in `app.css` only they used, the gettext entries left without a caller; a test that pinned a short form is rewritten to pin the same behaviour on the one form, or deleted with the story it told named in the commit. `widget.ex`'s moduledoc says that no kind draws a compact form now. **Red first:** a source test that no section kind passes a compact slot and that no rule in `app.css` selects a compact form inside a section | 2 |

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

**Lane K, the pinned period's mark** (the owner, 2026-12-15; ADR-0062's
amendment of 2026-12-13, the addition of 2026-12-15). A correction: it
shows before and after as screenshots, light and dark.

| Story | What it does | Commits |
|---|---|---|
| K1 | **A drawn pin, not the emoji.** A widget with its own period shows „📌 Max“ today, the only pictograph emoji in the web layer (`widget.ex`, the period mark); every other glyph is the stroke set of `AppShell.icon/1`. The mark draws a `:pin` added to that set, 12 px, in the mark's own colour (the accent), hidden from a screen reader as the emoji was; the words „eigener:“ stay for a screen reader and in the tooltip, and the pill, its accent and its weight stay as they are. The mark's width is measured again in the head's line at 393 px. **Red first:** the pinned mark holds the set's `svg` and its text is „Max“ without the emoji; a source test in `test/invariants/` that no file under `lib/portfolixir_web/` holds a pictograph emoji (U+1F300 to U+1FAFF), which names `widget.ex` today. The commit lists the callers of the old text: `dashboard_anatomy_test.exs`, `dashboard_period_test.exs`, `dashboard_saved_period_test.exs`, `dashboard_theme_kinds_test.exs`, `test/browser/dashboard_period.js` | 1 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | **`DESIGN.md`**: a section's anatomy in the narrow classes (rows, pairs, the status mark, no short form); the four new kinds. **`EXPERIENCE.md`**: the tax widgets' switches. **The user documentation** in English and German: the widgets guide (a section on a phone; the starters „Steuern“ and „Prognosen“ and their widgets), the tax and predictions pages (where their forms are now reached), the API and MCP page (the four kinds in the catalogue). **The release notes**: the two new starters and what a section shows on a phone. K1's mark where `DESIGN.md`, `EXPERIENCE.md` and the dashboards page of the handbook (English and German) write „📌“. The lines of #1366 and #1358 the stories fixed are ticked, each named without a closing keyword | 2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **A section shows on a phone what it shows at the desk**: every row,
   column and figure, its table as rows, nothing scrolling sideways, no
   short form; `dashboard_widths.js` holds every section on the seven
   starters with its attack cases and names how many it compared.
2. **„Steuern“ and „Prognosen“ are starter dashboards**: stored once on
   the boot, linked from the tab bar, their four widgets each equal to
   the route it draws, one content in every class.
3. **The tax widgets keep the page's switches**, and the page's forms are
   reached from the widgets.
4. **The `render_async` flake's class is closed**: one helper, sized to
   its fixture, and a source test that refuses the default where the seed
   is loaded.
5. **A pinned widget's mark is drawn in the app's icon set**, and no
   file of the web layer holds a pictograph emoji.
6. **Every gate passes by registration.** The regressions the sprint
   introduced are counted apart, and none is an S1 at promotion.

### D-2: the order of the sprints (Sprint 40's D-2, cut where it was too large)

- **Sprint 41, this one.**
- **Sprint 42: „Cashflow“ and the figures of the pass that adds widgets**:
  „Cashflow“ as a starter (its four facets as four section widgets,
  boarded on that planning PR), the heatmap and the trading activity
  with their record ADR-0063 (I60, #1563), the themes „Performance“ and
  „Einkommen & Steuer“, and „Vermögen“ leaving the menu (ADR-0062 §9).
  „Kennzahlen“'s overlap (#1579, ask 2) and I66 ride if its count
  allows.
- **Then step 4 of the triage** (the seams written down and gated,
  #1540), as Sprint 40's D-2 recommended, before the first split of
  step 5.
- **Then the third widget pass**: what Sprint 42 left of #1579's ask 2
  and of I66. #1579's ask 1, the fuller L and XL contents, is not in it:
  Sprint 39's Lane R finished it.

**To flip:** „erst die Nähte“ puts step 4 before Sprint 42; „Cashflow
jetzt“ moves „Cashflow“ into this sprint (and Lane N's N3 to N5 into
Sprint 42).

### D-3: one PR, about 40 commits (recommended)

The count:
- **Build commits:** M 2–3, N 9–10, T 3–5, P 2–3, K 1 and D 2, so
  about 23.
- **The closing act:** about 0.7 per build commit, so about 16. Sprint
  40's took 8 for 26.
- **The close-out and the retrospective:** 2.

That makes **about 41** (about 39 before Lane K was added).

**Shrink order** if the count passes 48 at the closing act (cut from the
top, and name the cut in the briefing):
1. N4's polish line on „Kennzahlen des Portfolios“ waits on #1358.
2. P waits for Sprint 42: „Prognosen“ stays a page, its sections keep
   their page form, and the walk holds the sections that exist.
3. T2's form addresses wait; its links open `/tax` at its section.

**Never cut** N1, N2, N3, N5, T1 or T3: each is the rule itself, its
gate, or the first starter built by it.

### D-4: the order of the work, and the first slice (recommended)

1. M first (M2 before any story runs the dashboard tests).
2. Then N1, red on today's page.
3. Then N2 and N3, and beside them T1 to T3. At most two story agents
   run tests at once (Sprint 30's carry-forward 3).
4. Then N4, P1, P2 and K1, then N5 once every section draws its one
   form.
5. Then D1, the closing act and the close-out.

**The first slice is the starter „Steuern“** (T1 to T3) at 1200 and
390 px, DE locale, light and dark, from a commit the required checks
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
- the pin's drawing in the icon set, as the set's other glyphs are drawn
  (24 px box, stroke 1.6);
- the address that opens a form on `/tax`, if `?form=` collides with an
  existing parameter.

Every story commit names the test it saw red first and the reason. A
story that adopts a rule lists every caller of the old one in its commit
body (the story workflow's seventh rule); N5 removes what every section
kind read. A change to the review seed runs the tests that load it before
its commit, and the session runs the gettext merge once after a lane's
picks (D-8). No gate ships with a baseline or an exemption.

### D-5: the closing act and the UAT (recommended)

**The lenses**, each with at most five findings (sprint workflow §3):
- **Per group (N; T with P):** a correctness hunter and an edge-case
  hunter. Their cases: a section with one row and with none; a table with
  every column of „Positionen“'s picker on; a name longer than the tile;
  a figure of seven digits in the narrowest pair; a tax subject with no
  statement in the chosen year, and a year with a statement and no
  profile; a prediction filter that matches nothing; a starter the
  operator deleted before the release that brings „Steuern“; an instance
  at the limit of fifty dashboards.
- **A figure pass:** every figure the four new widgets print is held
  against the route's answer for the same subject, year or filter; every
  figure Lane N moves into a row is held against the same section at
  1200 px.
- **A design critic** against boards 02 and 03 and `DESIGN.md`, at 390,
  700, 834 and 1200 px, in both fonts and both themes.
- **A gate lens for N1:** it tries to hide a column, a row or a figure
  at one width without the walk seeing it, and reports what passed.

**The UAT persona** walks the review seed at 393 and 1200 px, light and
dark, and folds 393 → 700 → 393:
- it reads every section of „Bestände“, „Allokation & Ziele“,
  „Snapshots“ and „Risiko“ on the phone and at the desk, and names any
  figure it finds on one and not the other;
- it opens „Steuern“, switches the year and the subject, and records a
  statement through „Abrechnung erfassen →“;
- it opens „Prognosen“ and filters by author, model and status;
- it deletes „Steuern“ and restarts the instance.

Its „before“ walk of `main` and every lens agent that runs the app do so
from a worktree of their own, and the session checks after each lens
that no server is left from it.

### D-6: the money semantics, and what moves for a reader (recommended)

**Nothing stored changes and there is no migration.** No booking, quote,
plan or derived value is written differently; no read changes its
answer. **What the boot stores:** the two starters, once, by the
mechanism of ADR-0062's amendment of 2026-11-25, point 5 (journaled,
recorded in the seed table, not stored again once deleted, not stored on
an instance at the limit of fifty until there is room).

**What a reader sees move**, each named in the release notes:
- on a phone, a section shows every row, column and figure it shows at
  the desk, its table as rows;
- a widget with its own period marks it with a drawn pin, not the emoji;
- two new dashboards, „Steuern“ and „Prognosen“, after „Risiko“; the
  tab bar's two tabs lead to them; the pages stay as their full view.

**The API and the MCP companion:** the widget catalogue lists four more
kinds, each with its source (a contract entry: additive). No route and no
payload changes.

**The coverage rule:** no capability is added. The four kinds are the
human's view of reads the agent already has.

**No surface says what to do.** `metrics_carry_no_verdict_test.exs`
walks the catalogue's payload, the four kinds included.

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
The three choices a slice could have asked are on boards 02 and 03 with
their flips, and board 01 was measured on the running app, not assumed.

### D-9: bookkeeping after the merge (the planning session)

- **#1598** gets a comment naming this plan and Lane N; the sprint PR's
  keywords close it.
- **#1606** gets a comment with the fix M2 builds (the helper, the four
  files, the source test); the sprint PR's keywords close it.
- **#1563 and #1579** each get a comment: Sprint 42 takes the heatmap,
  the trading activity and ADR-0063, and ask 2 if its count allows (D-2).
- **One new issue** (filed as #1611), a thin pointer for the amendment's
  deferred ask (ADR-0043): „Cashflow“ as a starter and „Vermögen“
  leaving the menu, for Sprint 42, pointing at the amendment's point 4
  and D-2.
- **The sprint PR's keywords close** #1598 and #1606.
