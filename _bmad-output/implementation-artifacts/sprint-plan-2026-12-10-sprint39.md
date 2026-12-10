# Sprint 39 — a size is one content on every display

**Status: ADOPTED by the merge of the Sprint 39 planning PR.** The merge is
the signature (ADR-0026 step 1, as amended on 2026-10-08). It signs:

- the decisions below;
- ADR-0062's amendment of 2026-12-10: how a size arranges itself in the
  two narrow classes (a list's count, a plot's height, a table as rows,
  halves one under the other, a lone S, the sections left for later);
- boards 01 and 02 of
  `design-language/mockups/ux-design-2026-12-10-sprint39/`;
- one wording in the story workflow, for Sprint 38's three process
  findings (D-8).

A fresh implementation session builds the sprint as **one sprint PR**, on
the branch its environment assigns, or `agent/<provider>/sprint-39`. No
lane is risk tier beyond Lane M's bumps (ADR-0036): no figure is computed
anew and nothing stored changes (D-6).

## What you need to do

1. **Merge, to adopt the plan.** Every choice below is decided, with its
   reason and a phrase that flips it. *Silence adopts each.*
2. **Look at board 02**, the narrow arrangement
   (`ux-design-2026-12-10-sprint39/02-schmale-anordnung--dark.png`). It
   holds the one real choice of this plan:
   - *Adopted:* A. A list shows on a phone the rows it shows on the grid:
     „Tops und Flops“ L is seven and seven, one half under the other. A
     large tile is long on a phone.
   - „am Telefon kürzen“ flips to B (three and three, the rest behind the
     link), which board 04 of 2026-12-08 had sketched in a margin note.
     *Why not B:* a folding phone would again show another content when
     it is opened, which is what you asked to end.
   - Three smaller choices on the same board flip by „Lücke lassen“,
     „Diagramm flacher“ or „Diagramm höher“, or a sentence on a tile.
3. **Board 01 is to read, not to decide**
   (`01-heute-und-prototyp--dark.png`): the planning session tried
   variant A on the running app before planning it, and the board shows
   what already works and the eleven tiles that do not.

**Nothing is asked during the sprint.** The first slice is shown as a
look (D-4). **One look only you can take:** the slice on your own folding
phone, in its three postures. The sprint PR names it; it does not wait
for it.

**Not raised:**
- **Sprint 37's open decision** on #1362 (a built-in tree's page has no
  plan section and so no cash row). It is still yours, unchanged.
- The hyphen-minus in tabular figures (#1357) and decimal 3.2 (#1583).
- BMAD 7. Your silence keeps 6.12.4.

## The verification basis

- **`main` on 2026-12-10** is at `fd8c802`, Sprint 38's retrospective
  (#1595). The calendar release `2026.12.7` was made on 2026-12-09.
  - CI on that commit: pre-commit, test, quality, advisories, browser,
    build, compose-smoke, migration-roundtrip, docs-site and
    human-accountability passed. The run took 35 minutes, which is the
    browser job (M2).
  - No pull request is open. 65 issues are open, none an S1.
- **Variant A was tried on the running app**, not assumed: a throwaway
  instance on the review seed (`priv/demo/finding_surfaces_seed.exs`),
  four throwaway dashboards holding every kind in every grid size, and a
  stylesheet injected in the browser that draws the grid's form under a
  720 px dashboard, one column under a 600 px window and two units above.
  Photographed and measured at 360, 393 and 700 px, DE, light and dark,
  with the five starter dashboards. The stylesheet is in the boards'
  README; no file of the app was changed.
- **Measured** (board 01's table): of 39 sized tiles, 28 stand whole
  inside their tile at 393 px and 36 at 700 px. Every S and every M does,
  and so does every large tile Sprint 38 laid out by its own width,
  except its courses. Eleven do not at 393 px: „Gesamtwert“ L,
  „Wertentwicklung“ L, „Tops und Flops“ L, „Abstand zum Hoch“ L and XL,
  „Erholer nach Crashes“ L and XL, „Beitrag je Position“ XL,
  „Crash-Chart“ L and XL and „Bitcoin-Zyklus“ XL. The page scrolls
  sideways at no width.
- **The four causes** (board 01, ① to ⑤): a plot has no height where its
  tile has none; a switch that works on the grid alone draws both its
  bodies; a table is cut after its first column; halves side by side
  squeeze their names.
- **The sections do not come along for free:** on „Bestände“ four of six
  „Zeile“ sections leave their tile at 393 px in the grid's form. They
  are left out (below).
- **Read in the code:** `widget.ex` renders both forms of every item and
  CSS shows one (`.widget__wide`, `.widget__compact`); 21 of the 22
  widget modules name a compact form; `app.css` sets the grid's rows to a
  fixed `7rem` from a 720 px dashboard only, which is why a plot has a
  height on the grid alone. Eleven LiveView tests and three browser
  walks select the compact form by its class or `data-form`.
- **The page sections' axis** (board 01, last section): the return chart
  of the section „Wertentwicklung“ sets its values in monospace on the
  plot, and at 393 px two of them and a date overlap at the origin.
- **Not measured: the phone's type step on the grid's form.** The trial
  drew the grid's type (13 to 14 px). The drawn tiles of board 02 are set
  at the phone's step, and W1 measures the built ones.

## State of play, in five lines

1. **Sprint 38 is on `main`**: one chart language, and the large tiles of
   „Überblick“ filled and laid out by their own width.
2. **Under a 720 px dashboard a stored size still counts for nothing**:
   every kind draws its second design, the compact form.
3. **Three tiles of board 03 are as they were**: „Abstand zum Hoch“ L,
   „Erholer nach Crashes“ L and XL, „Kennzahlen des Portfolios“ M.
4. **The browser job runs at its limit**: 26 to 33 minutes on `main`, 40
   allowed since Sprint 38, and one walk takes 21 of them.
5. **The decision is made** (ADR-0062, 2026-12-08, point 3; board 04 A).
   This plan adds how, not whether.

## Why this cut

- **One theme: a size is one content on every display.** The two narrow
  classes draw each tile's one form, and the three tiles board 03 still
  owes are built for all three classes at once.
- **About 44 commits** (D-3), one PR, no stack.
- **The rest of board 03 rides along** because each of the three would
  otherwise be built twice: once for the grid and once for a phone.
- **Left out, and why** (each flips by naming it):
  - **The sections („Zeile“, „ganze Breite“).** A section has no size
    that decides its content, and its narrow form is its table as a
    list. Four of six on „Bestände“ need work of their own (board 01,
    ⑥). With them the sprint passes 60 commits. They go with the pass
    that adds widgets (ADR-0062's amendment of 2026-12-10, point 7).
    „Sektionen gleich mit“ cuts this sprint in two.
  - **A second, phone-only order** (#1481, answered on 2026-12-08).
  - **Idea I66** (choosing the security „Bitcoin-Zyklus“ draws). Triaged
    on this PR; it needs a setting per tile and goes with the pass that
    adds widgets.
  - **The second half of architecture-triage step 3** stays Sprint 40's
    (D-2).
  - **The colour system** (idea I48) and **the cycle page** (idea I51).

## Lanes (one PR: M, W, R, A, then the docs)

**Lane M, maintenance (first; risk tier for its bumps, ADR-0036).**

| Story | What it does | Commits |
|---|---|---|
| M1 | **The version check**: Hex, npm, Elixir/OTP, the PostgreSQL image, BMAD core and the external modules. Each bump is its own commit; what is declined goes into the retrospective with its reason. `decimal` 3.2 stays declined until #1583 has its rule | 1–2 |
| M2 | **The browser job's time.** Sprint 38 raised its limit from 35 to 40 minutes with the cause half found: the privacy walk takes about 21 minutes alone (1,257 s on the branch, 1,259 s on `main`; Sprint 38 retrospective). The story times every walk of the job once and writes the table into its commit body, finds why the privacy walk takes what it takes, and shortens it with the same coverage: every page and state it visits today, and its attack mode naming every leak it names today. The chart-language walk went from 125 s to 72 s that way. **Exit:** the job under 30 minutes on the PR's head with this sprint's walks in it, and the limit back at 35. If the cause cannot be removed without losing coverage, the limit stays at 40, the story says why, and nothing is cut. First, because every later story runs walks | 2 |

**Lane W, the width classes** (ADR-0062's amendments of 2026-12-08,
point 3, and 2026-12-10; board 02).

| Story | What it does | Commits |
|---|---|---|
| W1 | **The classes and the gate.** Under a 720 px dashboard a sized tile (S, M, L, XL) draws its one form: one column under a 600 px window, a grid of two units from there, each tile as high as its content, in the stored reading order. An S with no S beside it takes both units; the pairing is a pure function of the layout's order in `Widget` (`data-units`), never read from the device. Both narrow classes carry the phone's step of the type tokens. The frame draws no compact form for a sized item; a section („Zeile“, „ganze Breite“) keeps its own. **The gate:** `dashboard_widths.js` is rewritten. At 375, 393 and 440 px: one column, the grid's form visible on every sized tile, nothing outside its tile, no text under 12 px, targets of 44 px, no sideways scroll. At 640 and 700 px, and at 960 px beside the sidebar: two units, two S paired, a lone S whole. **One content:** for every sized tile on the starters and the four size dashboards of the walk, the slots (`data-slot`), the figure's text and the count of rows are the same at 393, 700 and 1200 px, and the walk says how many tiles it compared. In Inter and DejaVu Sans. **Red first:** the walk on today's page names the compact forms and, with the form switched, the eleven tiles of board 01; its attack hides a slot at one width, drops a row and moves a tile out of order, and sees each named | 3 |
| W2 | **A plot off the grid** (the amendment, point 2). `ChartPlot`'s slot is 56 % of its tile's width high, 160 to 280 px, where its tile has no fixed height; on the grid nothing changes. „Gesamtwert“ L, „Wertentwicklung“ L and XL, „Crash-Chart“ L and XL, „Bitcoin-Zyklus“ L and XL. `chart_language.js` measures every plot at 393 and 700 px as well: the height rule, the type, nothing across a rule, in both fonts and themes. **Red first:** the plot's height at 393 px (today an axis and no course); the cycle XL's width | 2 |
| W3 | **Lists and halves** (points 1 and 4). „Tops und Flops“ M and L: the switch „Kursrendite · Beitrag“ chooses one body in every class; under 440 px of tile the halves stand one under the other with the size's count; a name on one line. „Beitrag je Position“ L and XL: one column under 440 px, the value's course on the second line. „Verkaufsrückblick“ L, „Datenqualität“ L and „Abseits des Ziels“ L are checked and keep what works. **Red first:** one body per switch position at 393 px; seven and seven at 393, 700 and 1200 px where the seed has them; no name cell under 120 px wide; fewer rows than the count | 2–3 |
| W4 | **Tables as rows** (point 3). „Allokation und Drift“ L keeps its amount „≈ zum Soll“ under 440 px, on the row's second line; „Crashes im Vergleich“ L is checked against the rule. **Red first:** every column the tile shows at 1200 px has its figure at 393 px | 1 |
| W5 | **The edit mode in every class** (ADR-0062 §7 as amended on 2026-12-08). The size switch is offered on every sized tile at every width and changes the tile in place; „nach oben“ and „nach unten“ move it in the two narrow classes; the handle drags on the 12-column grid only. `dashboard_edit.js` at 393 and 700 px. **Red first:** a tile set from S to L at 393 px shows the L's slots without a reload; the switch is absent today | 2 |
| W6 | **The compact forms go.** The compact slots of the sized kinds, the rules in `app.css` that only they used (`.widget__compact` and its descendants for those kinds, the switch „Höchste · Niedrigste“), the gettext entries left without a caller. A test that pinned a compact form is rewritten to pin the same behaviour on the one form, or deleted with the story it told named in the commit. `widget.ex`'s moduledoc says what a form is now. One commit per group of kinds. **Red first:** a source test that no sized kind passes a compact slot, and that no rule in `app.css` selects a compact form inside a sized tile | 3 |

**Lane R, the rest of board 03** (ADR-0062's amendment of 2026-12-08,
point 2; board 03 of that set). Each is built for the three classes at
once and checked at 462 px, at the narrower grid's width and at 288 px.

| Story | What it does | Commits |
|---|---|---|
| R1 | **„Abstand zum Hoch“ L**: each name on one line, the distance with a bar from zero, the high and the largest fall on the second line under 440 px, as many rows as fit whole on the grid (nine in Inter; the smaller of both fonts) and one line for the rest. XL keeps its table and follows point 3 under 440 px. **Red first:** no name cell taller than one line at 462 px in both fonts; the count; a security with no 52-week high; the distance equals the API's | 1–2 |
| R2 | **„Erholer nach Crashes“ L and XL**: a column per window that has an answer, sharing the full width; up to seven a window, three where an L holds three windows; under 440 px the windows one under the other. The ranking is asked for seven rows where it asked for five. **Red first:** one, two and three windows at L and XL; a window without an answer draws no column; each figure equals the ranking's; `metrics_carry_no_verdict_test.exs` still holds the payload | 2 |
| R3 | **„Kennzahlen des Portfolios“ M**: the volatility as the figure with its basis on the line, the maximum drawdown and the risk-adjusted return as companions, on the lines its row neighbours share. **Red first:** the slots by `data-slot`; each figure equals the API's for the same view and period; a period too short for a volatility draws the existing empty state | 1 |

**Lane A, the page sections' axes** (#1594; a correction, shown before
and after).

| Story | What it does | Commits |
|---|---|---|
| A1 | The return chart of the section „Wertentwicklung“ and the snapshot comparison take the chart language's type: the interface's type at 12 px, the values in a gutter beside the plot, no value on the plot. `chart_language.js` measures both sections on „Bestände“ and „Snapshots“. **Red first:** the walk names the monospace type and the two values that overlap at 393 px | 1–2 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | **`DESIGN.md`** gains the three width classes as built, the six rules of board 02 and the three tiles' cells of the content table, and loses what it says of compact forms for sized tiles. **The widget guide** in English and German says what a size shows on a phone and how to resize there, and its gallery is regenerated for the three tiles (`widget_gallery.js`). The release notes say that a dashboard on a phone now shows each tile's size, that tiles are longer there, and that no figure moved. The lines of #1358 the stories fixed are ticked, each named without a closing keyword | 2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **One form per sized tile.** No sized kind carries a compact form; the
   source test pins it.
2. **One content at every width.** On every starter and the walk's size
   dashboards, each sized tile shows the same slots, the same figure and
   the same count of rows at 393, 700 and 1200 px;
   `dashboard_widths.js` pins it and says how many tiles it compared.
3. **Nothing leaves its tile** at 375, 393, 440, 640 and 700 px, in
   Inter and in DejaVu Sans, and no text is under 12 px.
4. **A plot has its height in every class**, and `chart_language.js`
   passes at 393 and 700 px as it does at 1200, 834 and 760 px.
5. **The order is the stored one** in both narrow classes, and a lone S
   leaves no hole.
6. **A size can be changed at every width**, and the tile changes in
   place.
7. **The three tiles of board 03 are built**, each figure the API's.
8. **The browser job is under 30 minutes** on the head, or M2 says why
   not.
9. **Every gate passes by registration.** The regressions the sprint
   introduced are counted apart, and none is an S1 at promotion.

### D-2: the order of the sprints (unchanged from Sprint 38's D-2)

- **Sprint 39, this one.**
- **Sprint 40:** the second half of architecture-triage step 3 (the page
  S2 R-021 to R-026 with their three boards, R-048's parity pin, R-017).
- **Then the pass that adds widgets** (idea I60 with ADR-0063, #1563;
  the Cash flow, Tax and Predictions starters; „Kennzahlen“'s overlap,
  #1579's ask 2), which now also takes the sections' narrow forms and
  idea I66.

**To flip:** „erst die Widgets“ puts that pass before step 3.

### D-3: one PR, about 44 commits (recommended)

The count:
- **Build commits:** M 3–4, W 13–14, R 4–5, A 1–2 and D 2, so about 25.
- **The closing act:** about 0.7 per build commit, so about 17. Sprint
  38's took 22 for 28.
- **The close-out and the retrospective:** 2.

That makes **about 44**. It is over the rule's about 40 by the three
tiles of Lane R, which would cost more built apart (Why this cut).

**Shrink order** if the count passes 50 at the closing act (cut from the
top, and name the cut in the briefing):
1. A1 waits for Sprint 40.
2. R3 waits for the pass that adds widgets.
3. R2's XL keeps today's body in the new arrangement.

**Never cut** W1 to W6 or M2: half a change of classes leaves two designs
per kind again.

### D-4: the order of the work, and the first slice (recommended)

1. M first.
2. Then W1, then W2. Each later story stands on W1's classes and gate.
3. Then W3, W4 and W5, and beside them R1, R2 and R3. At most two story
   agents run tests at once (Sprint 30's carry-forward 3).
4. Then W6, when no story still reads a compact form.
5. Then A1, D1, the closing act and the close-out.

**The first slice is W1 with W2**: „Überblick“ on the review seed at 393
and 700 px, DE locale, light and dark, from a commit the required checks
have passed. The session posts the screenshots on the PR and names them
under „What you need to do“ **as a look that asks nothing**, with one
line for the owner's own look on the folding phone (front display,
unfolded upright, unfolded wide). The work goes on, and promotion does
not wait.

**What the session decides without asking**, each with its reason in the
PR body:
- a tile whose arrangement board 02 did not draw, by the six rules;
- a count that fits one row fewer in DejaVu Sans on the grid;
- where exactly a tile changes its arrangement, if 440 px breaks a tile
  board 02 did not measure; the rule stands, the width may move per kind;
- a wording the boards do not carry. The boards' strings are the
  default.

Every story commit names the test it saw red first and the reason. A
story that changes a tile runs `dashboard_widths.js`,
`dashboard_lines.js`, `widget_anatomy.js` and `chart_language.js` before
it commits. A commit that changes a walk runs that walk green first and
records its time (D-8). The orchestrator runs `mix gettext.extract
--check-up-to-date` after combining any two streams. No gate ships with
a baseline or an exemption.

### D-5: the closing act and the UAT (recommended)

**The lenses**, each with at most five findings (sprint workflow §3):
- **Per lane (W, and R with A):** a correctness hunter and an edge-case
  hunter. Their cases: a dashboard of S tiles only, of one XL only, an
  odd count of S, a „Zeile“ between two S, an empty series, a list
  shorter than its count, a name of 60 characters, a window resized
  across 600 and across 720 px with the edit mode open.
- **A figure pass:** every figure on a tile of Lane R, and on three
  tiles of Lane W at each of 393, 700 and 1200 px, is held against the
  API's answer for the same view and period. No figure may differ; the
  sprint moves none (D-6).
- **A design critic** against board 02, board 03 of 2026-12-08 and
  `DESIGN.md`, at 360, 393, 700, 760 and 1200 px, in both fonts and both
  themes.
- **An accessibility pass:** the reading order a screen reader meets in
  each class, the size switch and the move buttons by keyboard, targets
  of 44 px, forced colours, privacy mode.

**The UAT persona** walks the review seed at 393 px, at 700 px and at
1200 px, light and dark:
- it opens „Überblick“ and „Risiko“ and reads each tile at 393 px
  against the same tile at 1200 px;
- it resizes the window from 393 to 700 to 1200 px and back with a
  dashboard open, as a folding phone does;
- it sets a tile from S to L and to XL at 393 px, moves it up, and finds
  it in the same place at 1200 px;
- it turns privacy mode on.

Its „before“ walk of `main` and every lens agent that runs the app do so
from a worktree of their own.

### D-6: the money semantics, and what moves for a reader (recommended)

**Nothing stored changes, no migration, and no figure is computed
anew.** A width class is not stored. Every figure on a tile of Lane R is
one its kind's read already answers; „Erholer nach Crashes“ asks its
existing ranking for seven rows.

**The API and the MCP companion do not change**: no kind, no size, no
field. So there is no contract entry, and the coverage rule has nothing
to cover: no function is added, only arranged.

**What a reader sees move:** on a phone and on an unfolded phone held
upright, every tile shows what its size shows on a desktop, and a large
tile is longer; three tiles look different at every width; two page
sections' axes read in the interface's type. The release notes say so,
and that no figure moved.

**No tile says what to do.** `metrics_carry_no_verdict_test.exs` keeps
holding the payloads.

### D-7: the carry-forwards

- **Sprint 38's open items:** the five S3 on #1358 stay on their list;
  the stories that touch their tiles take the lines they meet (the
  deeper rows' amount column is W4's). Idea I66 is triaged on this PR.
- **Sprint 38's process findings 1 to 3:** D-8. Finding 3's subject, the
  browser job's time, is M2.
- **Sprint 31's carry-forward 1** (the compact type on a real phone): the
  owner's look at the first slice (D-4).
- **#1579:** ask 1 is finished by this sprint's Lane R; ask 2 waits for
  the pass that adds widgets.
- **Sprint 37's open decision** on #1362 is listed under „Not raised“.

### D-8: the process change this PR carries (recommended)

Sprint 38's retrospective named three changes. This PR writes them as
the story workflow's ninth rule, with their reasons:

- a commit that changes a browser walk runs that walk green before it
  commits, and a red run is read for the assertion it fails on (finding
  1);
- a walk's check names how many elements it measured, and none fails
  where its attack shows it can measure one (finding 2);
- a story that adds or widens a walk records the walk's time in its
  commit body (finding 3).

`workflow_docs_test.exs` pins the rule and was seen red first.

**How this planning kept the first-slice rule:** nothing is left to ask.
The one choice a slice could have asked, how many rows a list shows on a
phone, is on board 02 with its flip.

### D-9: bookkeeping after the merge (the planning session)

- **#1594** gets a comment naming this plan. The sprint PR closes it by
  its keyword.
- **#1579** gets a comment: ask 1 is finished by Sprint 39's Lane R, ask
  2 stays open. The sprint PR refers to it without a closing keyword.
- **One new issue**, a thin pointer for the pass that adds widgets: „the
  sections' narrow forms“ (ADR-0062's amendment of 2026-12-10, point 7;
  board 01, ⑥).
- **The idea rows:** I65 names this plan; I66 is set to `triaged` on
  this PR.
- **The sprint PR's keywords close** #1594 and nothing else.
