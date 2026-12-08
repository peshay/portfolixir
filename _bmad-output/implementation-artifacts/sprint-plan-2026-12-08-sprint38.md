# Sprint 38 — one chart language, and the large tiles filled

**Status: ADOPTED by the merge of the Sprint 38 planning PR.** The merge is
the signature (ADR-0026 step 1, as amended on 2026-10-08). It signs:

- the decisions below;
- ADR-0062's amendment of 2026-12-08: one chart language, the contents of
  the large tiles, a size is one content in every width class, native
  apps not now;
- boards 01 to 04 of
  `design-language/mockups/ux-design-2026-12-08-sprint38/`;
- four wordings in the sprint workflow and the story workflow, for
  Sprint 37's three process findings and for a polish list a commit
  closed by its keyword (D-8).

A fresh implementation session builds the sprint as **one sprint PR**, on
the branch its environment assigns, or `agent/<provider>/sprint-38`. No
lane is risk tier beyond Lane M's bumps (ADR-0036): no figure is computed
anew and nothing stored changes (D-6).

## What you need to do

1. **Merge, to adopt the plan.** You asked on 2026-12-08 for the plan
   without further questions, so every choice below is decided, with its
   reason and a phrase that flips it. *Silence adopts each.*
2. **Look at board 02**, the chart language
   (`ux-design-2026-12-08-sprint38/02-chart-sprache--dark.png`).
   - *Adopted:* A. Every course is one line in the accent colour with a
     fading area; the categories' areas are a wash at 45 % with the full
     colour as their edge; a crash window is a wash, never a block.
   - „Verlauf nach Vorzeichen färben“ flips the course to B. „Kategorien
     kräftig wie heute“ or „Kategorien zarter, 25 %“ changes the wash.
3. **Look at board 03**, what each large tile shows
   (`03-inhalt-l-xl--dark.png`).
   - *Adopted:* as drawn. Three choices you may not expect: „Gesamtwert“
     L says its note in brief, as S and M do; „Wertentwicklung“ L draws
     the return in percent, so it no longer repeats „Gesamtwert“ L;
     „Bitcoin-Zyklus“ L gets a small picture of the cycle.
   - A sentence on any tile changes it („Wertentwicklung L als
     Wertverlauf“, „Gesamtwert L mit ganzem Hinweis“, „Bitcoin-Zyklus L
     ohne Bild“).
4. **Read board 04**, the display formats (`04-bildschirmformate--dark.png`):
   the answer to your question about the folding phone and a native app.
   - *Adopted:* A. A size keeps its content at every width, and only the
     arrangement changes; in the browser, no native app now. **Sprint 39
     builds it.** It also answers #1481: one stored layout, read in its
     order.
   - „Kompaktformen behalten“ flips to B, „Native App zuerst“ to C,
     „eigene Reihenfolge am Telefon“ reopens #1481.

**Nothing is asked during the sprint.** The first slice is shown as a
look (D-4), and what the build decides beside the boards is in the PR
body.

**Not raised:**
- **Sprint 37's open decision** on #1362: a built-in tree's page has no
  plan section and so no cash row. It is still yours, unchanged.
- The compact type on a real phone (Sprint 31's carry-forward 1). Sprint
  39 touches the phone's classes and names it again.
- The hyphen-minus in tabular figures (#1357) and decimal 3.2 (#1583).
- BMAD 7. Your silence keeps 6.12.4.

## The verification basis

- **`main` on 2026-12-08** is at `5150a56`, Sprint 37's retrospective
  (#1591). The calendar release `2026.12.6` was made on 2026-12-06.
  - CI on that commit: pre-commit, test, quality, advisories, browser,
    build, compose-smoke, migration-roundtrip, docs-site and
    human-accountability passed.
  - No pull request is open. 65 issues are open, none an S1. The newest
    are #1590 (Polish: Documentation site) and #1587 (a flaky dashboard
    test, which M2 takes).
  - **#1593 was filed from this planning PR's own CI run**: the `test`
    job failed on a diff without code, on two flaky tests (the journal's
    privacy test matched a timestamp's seconds; a dashboard edit test
    left its async reads running). A third met the local checks of this
    PR: `ImportsDetachedTextCellsTest`'s uploads run close to
    `render_async`'s two-second default and passed it in one full
    coverage run. The causes are in the issue, and M2 takes it.
- **Every widget kind was looked at in every size**, on a throwaway
  instance with the review seed (`priv/demo/finding_surfaces_seed.exs`),
  DE and EN, light and dark, and the starter dashboards at windows of
  1440, 1200, 1024, 900, 820, 760, 700, 620, 430, 393 and 360 px. Board
  01 carries the photographs and nine findings; board 04 the measured
  width classes.
- **Measured in `priv/static/app.css` and the chart components:** fill
  opacities from 0.04 to 0.8; course lines from 1.2 to 2.2 px; a tile's
  course a fixed 180 px high (`.widget-line`); the cycle a fixed
  960 × 320 view box; axis type from 9 px monospace to 12 px.
- **The category palette was run through a colour-distance check** on
  both surfaces: it passes at full strength and fails as a flat wash at
  65, 55 and 45 %. The numbers are in the boards' README.
- **Read, not assumed:** `Performance.for_view/2` already answers the
  cumulative TTWROR of each day, the IRR, the net external flows and the
  end value, which is all „Wertentwicklung“ L needs. No tile on board 03
  needs a read its kind does not make today.
- **One thing that looks like a defect and is not:** the one-day drop in
  the seed's value course. The seed books an outflow on 2026-10-24 and
  the same inflow on 2026-10-26; the cumulative TTWROR does not move.
- **#1358** (Polish: Overview) was closed on 2026-12-04 by the keyword in
  commit `0baad51d` („Fixes #1358's „Hidden finding““) with 35 lines
  open. D-9 reopens it and D-8 writes the rule.

## State of play, in five lines

1. **Sprint 37 is on `main`**: a plan reads the same on every surface.
2. **Every chart on a tile has its own idiom**: a line without an area,
   a line on opaque blocks, opaque bands. You named it on 2026-12-08.
3. **The large tiles are half empty or cut**: a fixed-height course, a
   tile of words, names on four lines, a note that takes a third.
4. **Off the grid a stored size counts for nothing**, so a folding phone
   shows three different contents as it is folded and turned.
5. **The fuller L and XL contents were deferred twice** (#1579): by
   Sprint 34 and by Sprint 37's order.

## Why this cut

- **One theme: what a tile draws.** One chart language for every plot,
  and the large tiles of the dashboards you open first drawn to fill
  their size.
- **About 40 commits** (D-3), one PR, no stack.
- **The chart language is built whole**, because half of it would leave
  two idioms again.
- **Of the tiles without a plot, the template „Überblick“'s come
  first**: „Allokation und Drift“, „Tops und Flops“ and „Crashes im
  Vergleich“, with „Beitrag je Position“ L, which shares the list's
  code.
- **Left out, and why** (each flips by naming it):
  - **The width classes** (ADR-0062's amendment, point 3). They are
    Sprint 39's. Changing what a tile draws and where it stands in one
    sprint would pass 60 commits, and the first makes the second cheap:
    every L and XL built here is laid out by its tile's own width.
  - **„Abstand zum Hoch“ L, „Erholer nach Crashes“ L and XL and
    „Kennzahlen des Portfolios“ M.** They draw no plot and stand on no
    starter dashboard at these sizes (the themes „Krypto Lover“ and
    „Rücksetzer“ and the gallery offer them), and go with Sprint 39.
  - **The page sections' axis type** (the return chart, the snapshot
    comparison). Their idiom is already the language's; only their type
    is small. Sprint 39.
  - **The second half of architecture-triage step 3** (R-021 to R-026,
    R-048, R-017), which Sprint 37's plan placed here. It moves to
    Sprint 40 (D-2).
  - **New widgets** (idea I60, #1563) and **„Kennzahlen“'s overlap with
    „Gesamtwert“** (#1579, ask 2). The pass that adds widgets takes
    both.
  - **The colour system** (idea I48) and **the cycle page** (idea I51).
    The language's tokens are what I48 will change.

## Lanes (one PR: M, K, C, then the docs)

**Lane M, maintenance (first; risk tier for its bumps, ADR-0036).**

| Story | What it does | Commits |
|---|---|---|
| M1 | **The version check**: Hex, npm, Elixir/OTP, the PostgreSQL image, BMAD core and the external modules. Each bump is its own commit; what is declined goes into the retrospective with its reason. `decimal` 3.2 stays declined until #1583 has its rule | 1–2 |
| M2 | **#1587**: `DashboardAnatomyKindsTest` runs close to `render_async`'s two-second default. The cause is recorded first (the board fixture's size), then the fixture is made smaller or the timeout is sized to it with its reason, as #1273 did. This lane takes it because every story below runs that file. **#1593**, the flaky tests this planning PR met, two in CI: `JournalPrivacyLiveTest` refutes its figures anywhere in the page and so matches a stored timestamp's seconds (`…:17.5…`), and a `DashboardEditTest` test ends while its dashboards' async reads still run, which fails the log-noise check. A third met this PR's local checks: `ImportsDetachedTextCellsTest`'s 2,000-row uploads run close to the same two-second default as #1587. Each is made deterministic as the issue's fix shape says (the figures checked where a figure can stand; `render_async/1` before the test ends; the upload's wait sized to its fixture with its reason), with no wider allowance and no retry | 2 |

**Lane K, the chart language** (ADR-0062's amendment of 2026-12-08,
point 1; board 02 A).

| Story | What it does | Commits |
|---|---|---|
| K1 | **The tokens, the shared plot and the gate.** `app.css` gains the `--chart-*` tokens of board 02 (the course, its area, a part's wash, a span's wash, the track), light and dark, between markers. One shared plot component draws a course at its slot's size: the geometry stretches to the slot with non-scaling strokes, and the values and dates are text in the interface's type in a gutter beside and under it, so the type never scales and a value never stands on the plot. Round ticks come from one pure function. In privacy mode an axis of amounts shows no value. **The gate:** a source test that every plot rule in `app.css` names a token and no literal colour or opacity, and a browser walk `chart_language.js` on the review seed that measures every plot on the starter dashboards and the gallery: text at least 12 px in the interface's type, inside its plot and across no rule; a plot at least 95 % of its body slot's height; one line weight per role; in Inter and DejaVu Sans, light and dark, at 1200, 834 and 760 px. **Red first:** the walk on today's tiles names the 180 px course, the cycle's type and the crash chart's blocks; its attack mode shrinks a label to 10 px, moves one across a rule and sees each named | 2–3 |
| K2 | **The course**, on K1's plot. The S miniature gains the area (`line.ex`). **„Gesamtwert“ L** as board 03: the M's three companions, the value's course with its axis filling the body, the note in brief in the footer with the whole note in the tooltip and for a screen reader. **„Wertentwicklung“ L**: the TTWROR as the figure, the IRR, the net inflows and the end value as companions, and the cumulative TTWROR's course in percent from zero. **Red first:** each tile's slots by `data-slot`; the last point of each course equals the figure above it and the API's answer for the same view and period; the footer's note is brief at L; a period with one point and one with none draw the empty state, not a broken path | 3 |
| K3 | **Parts of a whole.** The stacked chart (`stacked_chart.ex`) draws each band as a wash with its full-colour upper edge, its values in a gutter outside the plot, and in „Wertentwicklung nach Kategorien“ XL fills the tile's height beside the legend table, with the basis under the table. The ring of „Allokation“ (its sunburst, `allocation_sunburst` in `allocation.ex`) draws its pieces the same way. Legend swatches and share bars carry the full colour. The page section that draws the same chart changes with it; its before and after are in the PR. **Red first:** the walk's fill-opacity and edge per band; no value's box on a band at 1200, 834 and 760 px, which is the open line of #1358; the XL plot's height against its slot | 3–4 |
| K4 | **The crash chart** (`crash_chart.ex`), L and XL: the last close as the figure, the benchmark and its date on the line, the first, lowest and highest close as companions (XL: and the windows in the period), the course on K1's plot with each window a wash and an edge, and a legend line that names every window whole. A window's name stands on the plot only where it fits inside its window. **Red first:** two overlapping windows, one running; a name longer than its window is absent from the plot and whole in the legend; no opaque block in either theme | 2 |
| K5 | **„Bitcoin-Zyklus“ draws its own picture**, L and XL, on K1's plot: the closes since the last halving on a logarithmic axis, the halvings as rules (an estimated one dashed), the two analog bands as a window in time by a range in price. L: the day in the cycle as the figure, the two bands as companions with both ends, their window and their n (ADR-0060), the picture under them. XL: the bands at the left, the picture at the tile's size, each band's name in free room beside it. XL no longer embeds the page's chart; `cycle_chart.ex` and its page are not touched. **Red first:** both ends and n of each band in the tile's text at L and XL; no label across a rule in both fonts; a security with no confirmed halving, with one band only, and with no closes draws its empty state; `metrics_carry_no_verdict_test.exs` still holds the payload | 2–3 |

**Lane C, the large tiles without a plot** (the amendment, point 2;
board 03).

| Story | What it does | Commits |
|---|---|---|
| C1 | **„Allokation und Drift“ L**: actual and target as two share bars above the table; the top level's table; the largest drifts one level down as rows (today a sentence in the note); the note on one line. **Red first:** the bars' parts sum to the table's weights; a plan without a second level draws no second block; no plan draws the existing empty state; the rows carry no order and no verdict word (ADR-0023) | 1–2 |
| C2 | **„Crashes im Vergleich“ L**: the benchmark's fall in the newest window as the figure, the benchmark and the window on the line, three companions, and a table whose window and security names take one line each with the dates and the figure on a second. **Red first:** no name cell taller than two lines at 462 px in both fonts; the figure equals the first row's; one window and none | 1–2 |
| C3 | **„Tops und Flops“ L and „Beitrag je Position“ L.** Tops und Flops: as many a half as fit whole (seven in Inter; the smaller of both fonts) and one line for the rest and for what has no return. Beitrag: the period's result as the figure, its basis on the line, six contributions. **Red first:** the counts at 462 × 448 px in both fonts; the contribution figure equals the contribution read's sum and the API's; fewer rows than the count | 2 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | **`DESIGN.md`** gains the chart language (the eight rules, the tokens, the plot's anatomy) and the content table's changed cells, and loses the lines K1 to K5 replace (the 180 px course, the crash chart's blocks, the stack's opacity). **The widget guide** in English and German says what each rebuilt tile shows, and its gallery is regenerated (`widget_gallery.js`). The release notes say that the tiles look different and that no figure moved. The lines of #1358, #1362 and #1366 the stories fixed are ticked, each named without a closing keyword | 2–3 |

Every tile a story rebuilds is laid out **by its own width** (a
container query on the tile, from 288 px), so Sprint 39 changes the
classes and not these tiles again. A story checks its tile at 462 px, at
the narrower grid's width and at 288 px.

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **One idiom per job.** On every starter dashboard and every gallery
   tile, `chart_language.js` passes: a course is the accent line with
   its area, a part is a wash with its edge, a span is a wash with its
   edges, in both themes.
2. **No literal colour or opacity in a plot's rule**; the source test
   pins it.
3. **Type in a plot** is at least 12 px in the interface's type, inside
   its plot and across no rule, in Inter and in DejaVu Sans, at 1200,
   834 and 760 px.
4. **A plot fills its slot** (at least 95 % of its body slot's height),
   and a list draws its size's count where the data has that many.
5. **Two tiles no longer draw one picture**: „Gesamtwert“ L draws the
   value's course and „Wertentwicklung“ L the return's, and each
   course's last point is the figure above it and the API's answer.
6. **Nothing is cut.** `dashboard_lines.js` still passes on every tile:
   shared lines across a row, and what does not fit left out whole.
7. **Privacy mode shows no amount** on an axis or in a tile's text.
8. **Every gate passes by registration.** The regressions the sprint
   introduced are counted apart, and none is an S1 at promotion.

### D-2: the order of the sprints (recommended)

- **Sprint 38, this one:** the chart language and the large tiles.
- **Sprint 39:** a size is one content in every width class (ADR-0062's
  amendment, point 3; board 04 A), with the rest of board 03 („Abstand
  zum Hoch“ L, „Erholer nach Crashes“ L and XL, „Kennzahlen des
  Portfolios“ M) and the page sections' axis type. Its planning PR draws
  its boards from this sprint's running tiles.
- **Sprint 40:** the second half of architecture-triage step 3 (the page
  S2 R-021 to R-026 with their three boards, R-048's parity pin, R-017).
- **Then the pass that adds widgets** (idea I60 with ADR-0063, #1563; the
  Cash flow, Tax and Predictions starters; „Kennzahlen“'s overlap).

*Why the widgets before step 3:* you said on 2026-12-08 that many
widgets displease you and some show display errors, and the dashboards
are what the app opens on. Step 3's six S2 are on pages, older than
Sprint 31, and none is an S1.

**To flip:** „erst Schritt 3“. Sprint 38 is then Sprint 37's D-2 (step
3's second half) and this plan becomes Sprint 39's, unchanged.

### D-3: one PR, about 40 commits (recommended)

The count:
- **Build commits:** M 3–4, K 12–15, C 4–6 and D 2–3, so about 24.
- **The closing act:** about 0.7 per build commit, the measure of the
  screen sprints 32 and 35, so about 17.
- **The close-out and the retrospective:** 2.

That makes **about 43**, and no stack.

**Shrink order** if the count passes 50 at the closing act (cut from the
top, and name the cut in the briefing):
1. C3's „Beitrag je Position“ half waits for Sprint 39.
2. C2 waits for Sprint 39.
3. K4's XL keeps today's body with the new wash only.

**Never cut** K1, K2, K3, K5's L or C1.

### D-4: the order of the work, and the first slice (recommended)

1. M first.
2. Then K1, then K2. Each later story stands on K1's plot.
3. Then K3, K4 and K5, and beside them C1, C2 and C3. At most two story
   agents run tests at once (Sprint 30's carry-forward 3).
4. Then D1, the closing act and the close-out.

**The first slice is K2**: „Gesamtwert“ at S, M and L and
„Wertentwicklung“ at S and L on a dashboard of the review seed. The
session posts screenshots on the PR, at 1200 and 834 px, DE locale,
light and dark, with a period in the plus and one in the minus, taken
from a commit the required checks have passed (D-8). It names them under
„What you need to do“ **as a look that asks nothing**. The work goes on,
and promotion does not wait.

**What the session decides without asking**, each with its reason in the
PR body:
- a state a board did not draw (an empty series, one point, a flat
  course, a security without a halving);
- a count that fits one row fewer in DejaVu Sans;
- the technique behind rule 8, if K1's (a stretched geometry with
  non-scaling strokes and text beside it) does not hold in a browser the
  walks launch; the rule stands, the technique may change;
- a wording the boards do not carry. The boards' strings are the
  default.

Every story commit names the test it saw red first and the reason. A
story that changes a tile runs `dashboard_lines.js`, `widget_anatomy.js`
and `chart_language.js` before it commits (the story workflow's eighth
rule, D-8). The orchestrator runs `mix gettext.extract
--check-up-to-date` after combining any two streams. No gate ships with
a baseline or an exemption.

### D-5: the closing act and the UAT (recommended)

**The lenses.**
- **Per lane:** a correctness hunter and an edge-case hunter. Their
  cases: an empty series, one point, equal values, a course below zero
  throughout, a period that starts before the first booking, a view
  without a plan, a benchmark without a window, a category with a
  colour of the operator's own.
- **A figure pass:** every figure and every course's last point on a
  rebuilt tile is held against the API's answer for the same view and
  period. No figure may differ; the sprint moves none (D-6).
- **A design critic** against boards 02 and 03 and `DESIGN.md`, at 1200,
  834, 760 and 393 px, in both fonts and both themes, **and in each of
  the three accents**: with teal or coral a course shares a colour with
  gain or loss, which ADR-0062's amendment records as I48's to resolve;
  the critic reports where a tile becomes unreadable, not that the clash
  exists.
- **An accessibility pass:** each plot's accessible name, the contrast
  of 12 px axis type on both surfaces, a legend row for every part and
  every span (no name by colour alone), forced colours, and privacy
  mode.

**The UAT persona** walks the review seed at 1200 and 393 px, light and
dark:
- it opens „Überblick“ and „Risiko“ and makes a dashboard from each of
  the themes „Rücksetzer“ and „Krypto Lover“, and reads each rebuilt
  tile against the page its link opens;
- it switches the period to one in the minus and back;
- it sets each tile it can to L and to XL in the edit mode;
- it turns privacy mode on.

Its „before“ walk of `main` and every lens agent that runs the app do so
from a worktree of their own (D-8).

### D-6: the money semantics, and what moves for a reader (recommended)

**Nothing stored changes, no migration, and no figure is computed
anew.** Every figure on a rebuilt tile is one its kind's read already
answers; „Wertentwicklung“ L draws the cumulative TTWROR the read
carries per day.

**The API and the MCP companion do not change**: no kind, no size, no
field (the amendment, point 5). So there is no contract entry, and the
coverage rule has nothing to cover: no function is added, only drawn
differently.

**What a reader sees move:** every tile with a plot looks different;
„Wertentwicklung“ L shows the return's course where it showed the
value's; „Gesamtwert“ L shows its note in brief. The release notes say
so, and that no figure moved.

**No tile says what to do.** The cycle's bands stay ADR-0060's analog
bands with both ends and n, never a point; the drift rows stay
arithmetic beside a figure (ADR-0023); `metrics_carry_no_verdict_test.exs`
keeps holding the payloads.

### D-7: the carry-forwards

- **Sprint 37's open items:** the owner's decision on #1362 (a cash row
  on a built-in tree) is listed under „Not raised“. The eight S3 on
  #1362, #1366 and #1357 stay on their lists; none is a tile's.
- **Sprint 37's process findings 1 to 3:** D-8.
- **Sprint 34's deferred asks** (#1579): ask 1 is this sprint's and
  Sprint 39's; ask 2 waits for the pass that adds widgets.
- **#1587 and #1593** (the suite's flaky tests) are M2.
- **#1358's open lines** that a story's tile carries ride that story
  (sprint workflow, „a story that touches the screen fixes the list's
  lines“): the stacked chart's values on its bands (K3) and the cycle's
  chart in the tile's size (K5).

### D-8: the process changes this PR carries (recommended)

Sprint 37's retrospective named three changes, and this planning found a
fourth. This PR writes them, each with its reason:

- **The story workflow's eighth rule:** a story that adds, moves or
  resizes a control or a tile on a screen runs the browser walks that
  measure that screen before it commits (finding 1).
- **The sprint workflow, section 2:** a first slice is photographed from
  a commit the required checks have passed (finding 2).
- **The sprint workflow, section 3:** a closing-act agent that runs the
  app runs it from a worktree of its own (finding 3).
- **The sprint workflow, the polish list:** a commit or a PR that fixes
  a line names the list without a closing keyword before its number.
  *Why:* GitHub reads the keyword and not the sentence, and #1358 was
  closed with 35 lines open.
- `workflow_docs_test.exs` pins the four, and was seen red first.

**How this planning kept the first-slice rule:** nothing is left to ask.
The owner's two questions of 2026-12-08 (the designs and charts; the
display formats and a native app) are answered on the boards with their
flips.

### D-9: bookkeeping after the merge (the planning session)

- **#1579** gets a comment naming this plan: ask 1 is built by Sprints
  38 and 39, ask 2 stays open. The sprint PR refers to it without a
  closing keyword.
- **#1358** is reopened, with a comment that says why (D-8).
- **#1481** gets a comment with the amendment's answer and is closed as
  answered, unless the owner flipped it.
- **One new issue**, a thin pointer for Sprint 39: „a size is one
  content in every width class“ (ADR-0062's amendment of 2026-12-08,
  point 3; board 04 A), with the three tiles and the axis type that go
  with it.
- **FR-60's row** in `epics.md` gains a clause naming this plan.
- **The idea rows** I64 and I65 are new on this PR; I48, I51, I53, I60
  and I63 name it, and I63 is set to `built`, which Sprint 34's
  close-out had left at `planned`.
- **The sprint PR's keywords close** #1587 and #1593 and nothing else.
