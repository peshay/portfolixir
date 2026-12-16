# Sprint 41 Retrospective — a widget shows everything, on every display and in place (2026-12-16)

ADR-0026 step 5 for Sprint 41, written by the implementation session as the
last commits of the sprint PR #1615 (sprint workflow §5). The plan,
`sprint-plan-2026-12-13-sprint41.md`, was adopted by #1610's merge and
recut by #1613's; the close-out entry with every criterion is in
`sprint-status.yaml`.

## What shipped

One PR, branch `claude/upbeat-mccarthy-ieweqq`, against D-3's about 43
commits: 59, of them 24 build commits, 27 in the closing act (the first
slice's fix and the browser job's limit included), three gettext merges after the lanes' picks, two picture
records and the two records. No shrink: every lane was built when the
closing act began, so D-3's shrink order had nothing left to save. Built
by one session (Claude Code on the web) with story, lens and fix agents,
each in a worktree of its own.

- **M:** Hex patches (phoenix 1.8.19, phoenix_live_view 1.2.18, postgrex
  0.23.1, plug 1.20.6 and five transitive ones; the live_view and postgrex
  bumps answer advisories published the day the sprint began), tsx
  4.23.16, the companion's image on Node 26.15.0, codecov-action 7.1.1 and
  PostgreSQL 18.7's rebuilt digests (M1); `ReviewSeedBoard`, one wait sized
  to the review seed, and an invariant that refuses any other (M2, #1606).
- **N1–N5:** a section shows on a phone every row, column and figure it
  shows at the desk: a table becomes rows under a 440 px tile (CSS over
  `data-rows`, `data-lead`, `data-label`; „Beitrag je Position“ under
  820 px, „Positionen“ by its picked columns), nothing scrolls sideways,
  the short forms are gone; the width walk holds every section of the
  five starters (#1598).
- **F1–F5:** the catalogue names each kind's `full_form` (contract 39);
  „Vergrößern“ opens a widget's full size in the dashboard (`?full=`),
  nothing stored; a plot runs across the width with its table under it;
  the foot's 20 links to other screens are gone, five to a form stay,
  registered with their reasons; the walk opens every full size.
- **K1:** a pinned period's mark is the stroke set's pin; no pictograph
  emoji is left in the web layer.
- **D1:** DESIGN.md's and EXPERIENCE.md's amendments of 2026-12-16, the
  handbook, the widgets guide and the API page in both languages.
- **The first slice** (D-4) was posted on the PR as a look that asks
  nothing; its first try opened the full size at the wrong level, which
  the slice found before the pictures were taken.
- **Closing act:** a correctness and an edge-case hunter for N and for F
  with K, the reach pass (no content is reached by no way), a gate lens
  that attacked N1 and F5 with CSS mutations, a design critic at 390,
  700, 834 and 1200 px in both fonts and themes, and the persona's walk
  of `main` and the head (`uat-sprint41-2026-12-16/`): `main` fails step
  1, the head none. No S1.

## Open

- **CI's browser job's limit is 40 minutes, from 35.** The sprint's new
  walks (a section's and a full size's, with their attacks, and the row
  form's) add about six minutes; the job was cancelled at 35 on
  `ca4adf3`. Each row-form attack now walks only its victim's starter
  (237 s to 155 s); the sections attack, which walks every section for
  five victims, is the next to narrow.

- Polish lines on #1358 from the lenses and the walk, each older or a
  recorded deviation: Allokation's sunburst arcs and category cells under
  44 px at 393 px; an L head with a switch on two lines at 834 and
  1024 px; „Ziele bearbeiten →“ leads to a tab without the target form;
  „Neuer Snapshot →“ lands far above its form; a benchmark in „Wert
  (EUR)“ draws no line and says nothing; the TTWROR lines' 108 px at
  393 px; a dead „Details →“ link; the size walk's floor and transforms.
- Next (D-2): Sprint 42, the last three tabs as dashboards and the pages
  (#1611), then Sprint 43's figures (#1563).

## Version check: declined

- `decimal` 3.2, until #1583 has its rule.
- saxy 1.7.1: the news parser's hostile-input reader is pinned exactly,
  and 1.7.1 rewrites its stream loops for speed and fixes nothing; it
  waits for the maintenance lane's audit.
- BMAD 7.2.1 (with TEA 4.10.3 and BMB 2.2.2, which follow it): a major
  version that reinstalls `_bmad`; it wants a session of its own.
- Playwright 1.66.0: this sprint re-measured every walk; a browser change
  wants its own head.
- Elixir 1.20 and OTP 28: majors, each its own change.

## Regressions the sprint introduced, counted apart

Thirty-one: nine S2 and twenty-two S3, no S1. All were fixed on the
branch, each with a test that failed first, except that eight lines
above are older or recorded and stay on #1358.

| Severity | Story | Regression | Now |
|---|---|---|---|
| S2 | N1/N2 | Under 440 px the hidden table head took the flat worklist's sort and the drift's ⓘ with it. | fixed |
| S2 | N2 | A position's price note left its tile in the row form. | fixed |
| S2 | N2 | „Positionen“ with many columns scrolled sideways at 700 px. | fixed |
| S2 | F2 | Applying a benchmark at the full size left it for the grid. | fixed |
| S2 | F2 | `?edit=…&full=…` crashed the page (two patches in one mount). | fixed |
| S2 | F3 | The full size of „Wertentwicklung nach Kategorien“ opened at „Gesamt“ (the first slice). | fixed |
| S2 | N1/F5 | The width walk had no vertical cut for sections, held only one arrangement and counted markup, not drawn text (gate lens 1–3). | fixed (3) |
| S3 | N2–N4 | Pairs did not wrap, lost their unit, drew empty or lone-dash cells; signed figures lost their colour; names broke inside a word; a sticky seam showed. | fixed (7) |
| S3 | F3/F4 | Full sizes side by side at 700 px, names cut with „…“, two notes pointing at removed links, a passable foot-link gate, dead code. | fixed (6) |
| S3 | N1/F5 | The walk's floor ignored transforms; `words()` read hidden text; the anatomy walk counted a screen reader's head as cut. | fixed (3) |
| S3 | N/F | The critic's smaller lines: the agent mark, the cycle's link, the switch's place, the swatch, the focus after a late read, the 9 px axis on a phone. | fixed (6) |

## Process findings

1. **A gate script that went on after a failure overlapped its rerun.**
   The coveralls step failed, the script went on into the browser walks,
   and the rerun's coveralls started beside them on the same test
   database: 89 and then 36 tests failed on `query_canceled`, two runs of
   most of an hour lost. *Change:* the local gate run stops after the
   test step fails, and a rerun starts only when no run of the session's
   uses the shared test database (`pgrep` before it starts).
2. **The lenses found the gate checking less than it said, again.** N1's
   and F5's walks passed every attack the stories wrote, all with
   `display: none` or geometry, and the gate lens passed seventeen others
   (transparent text, `clip-path`, a capped tile). *Change:* a walk's
   attack cases include a hidden-but-present case (opacity, colour,
   clip) beside a removed one, whenever the walk counts what is shown.
3. **The closing act cost 27 commits against D-3's 17.** The lenses ran
   after every lane was built, on a 4-core machine shared by up to four
   agents, and each batch of fixes changed what the next lens saw.
   *Change:* the plan's closing-act estimate counts one commit per
   expected finding (about five per lens), not 0.7 per build commit, and
   names its lenses' order, so the gate lens runs before the design
   critic and the persona.
