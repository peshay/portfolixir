# Sprint 46 Retrospective — every widget on one set of rules (2027-01-02)

ADR-0026 step 5 for Sprint 46, written by the implementation session as the
last commits of the sprint PR (sprint workflow §5). The plan,
`sprint-plan-2027-01-01-sprint46.md`, was signed by the operator's order in the
session; the close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR from the branch `agent/claude/sprint-46`, 80 commits against about 66.
Built on the operator's Mac by one session (Claude Code, desktop app) with an
agent a lane and a lens, each in a worktree, a container and a test database of
its own.

- **One set of rules for figures** (DESIGN.md → Figures), on twelve columns from
  a dashboard 660 px wide: a group of figures ends at one edge, a list says its
  unit in the head, an amount has no cents and its exact one within reach, a
  loss carries the true minus, „%“ and „Pp“ are spelled one way everywhere.
- **Every one of the 38 kinds** drawn by them: key figures in an even grid, a
  list whose entries unfold, a value against its target, limit or threshold.
- **A widget is seen before it is added**, with the operator's own data, in
  every size, in the edit mode and on „Alle Widgets“; on a phone without leaving
  the dialog. Adding and saving stand at the foot of the window.
- **The falls are a list** with names, depth, two durations and three dates, and
  **the Bitcoin cycle** is as wide as the dashboard; both take the size „Zeile“.
- **The catalogue** tells an agent what a kind shows, in which size it reads best
  and what a new item begins with (contract 51).
- **The closing act:** two lenses on correctness, one on the preview, one on the
  design, one on the large widgets, the agent's walk and the operator's walk
  (`uat-sprint46-2027-01-02/`).

## Open

- **Nothing was cut.** The two pieces the plan named first to go, „Wertentwicklung“'s
  small course per category and the folded filters of „Alle Prognosen“, are in.
- **#1736:** a link pressed in the edit mode loses what is not stored (older).
- Lines on #1358 (the closing act's S3) and #1356 (the agent's walk).
- „Anlageklassen-Obergrenzen“ can show only its empty state, since no screen
  and no form enters a limit; a question to the operator.
- The architecture steps of the audit (#1537, #1538, #1540, #1541).

## Regressions the sprint introduced, counted apart

One S1, 18 S2 and about 15 S3, each fixed on the branch:

- **S1:** „Abseits des Ziels“ headed its drift „EUR“ over rows in dollars.
- **Correctness (5 S2):** a copied amount that was not the one drawn; a sum of
  rounded rows; a count that took a fall from before its „seit“, and one that
  took a window drawn by hand; a depth just short of 10 % that read 10.
- **Design (9 S2):** names of 75 to 106 px in half a tile, a fifth category left
  out without a word, a table with three right edges, a „Dips im Vergleich“
  taller than the window, two plots as flat as a line under a finger.
- **Preview and edit mode (4 S2):** a chart read where it was not drawn; a note
  over „Fertig“; a sentence that said „this year“ of last year's figures; rules
  whose names had 75 px on the phone.
- **Integration (S3):** a security's page that scrolled sideways, labels that
  overlapped, three percentages the privacy checks took for amounts.

The operator's walk found four S2 that are older: three were in widgets this
sprint had redrawn.

## Process findings

1. **A layout can cost quadratic time.** Between 660 and 900 px a tile's rows
   grow with its content, and the browser asks a tile's height once per height it
   tries. Content that asks its own content again multiplies that: a resize took
   seconds, and the first sign was a walk that timed out. *Changed:*
   `dashboard_layout_cost_test.exs` holds the dashboard under 800 ms of the
   browser's own time, and DESIGN.md says what a tile may not do there.
2. **The walk measured with a mouse what the operator does with a finger.** A
   switch is 44 px high under a finger and takes a line, and two plots lost
   their height to it; every test at that width had a mouse. *Changed:* the
   walks of edges, falls and months open 951 px under a finger too.
3. **A lane that changes a shared part tests only its own.** Thirteen tests read
   the old text or class of a component another lane had changed, and three class
   names were used twice. *Changed:* the sprint workflow asks a lane that
   changes a shared component to search the tests and the stylesheet for its
   text and class, and to run the suite of the web layer before it hands over.
4. **A live page inside a dialog has reads of its own.** A walk that pressed the
   next size while the last preview still loaded killed its read, and with it
   the test's one database connection. *Changed:* `settle` between two presses,
   named in the development guide's part on walks.
5. **A rule for figures is a rule for the checks that read them.** When „%“
   moved from the figures into the head, the privacy checks could no longer tell
   a percentage from an amount. CI said so, no lens did. *Changed:* a figure
   without its unit carries `data-label` with it, and DESIGN.md says so beside
   the rule.
6. **The operator's walk found what five lenses had passed,** because it asked
   what a number means to somebody: „2“ falls over a list with one, a day nobody
   announced, two totals under one name. *Kept:* the walk stays the last look,
   and the walker reads each figure aloud against the list beside it.
