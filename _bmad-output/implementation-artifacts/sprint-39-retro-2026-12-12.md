# Sprint 39 Retrospective — a size is one content on every display (2026-12-12)

ADR-0026 step 5 for Sprint 39, written by the implementation session as the
last commits of the sprint PR #1599 (sprint workflow §5). The plan,
`sprint-plan-2026-12-10-sprint39.md`, was adopted by its planning PR's
merge; the close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR, branch `claude/nice-mayer-49vom8`, 59 commits with the two
records, against D-3's about 44: 31 build commits, 24 in the closing act,
hpax's security release, the browser job's limit and the two records. The
build kept its size; the closing act's 24 (each fix test first) made the
overrun, as in Sprints 31
and 38. The shrink order did not apply: A1, R2 and R3 were built when the
closing act began. Built by one session (Claude Code on the web) with
story, lens and fix agents, each in a worktree of its own.

- **M:** OTP 27.3.4.21, phoenix 1.8.18 with plug 1.20.5, nimble_csv
  1.3.1 and hpax 1.1.1 (security releases; hpax's came out during the
  sprint and the final gate run named it), @types/node 26.6.12. The privacy walk reads
  both themes on one open page: 1,095 s to 687 s with the same coverage;
  the browser job's limit is back at 35.
- **W1–W6:** under a 720 px dashboard every sized tile draws its one form:
  one column under 600 px, a grid of two units up to 720 px of dashboard
  (`data-units`), the phone's type, plots 56 % of their tile, lists,
  halves and tables arranged by the tile's own width, the size switch in
  every class. The compact forms of every sized kind are gone; a source
  test keeps them out. `dashboard_widths.js` compares 48 tiles at 393, 700
  and 1200 px.
- **R1–R3:** „Abstand zum Hoch“ L, „Erholer nach Crashes“ L and XL,
  „Kennzahlen des Portfolios“ M, each figure its read's.
- **A1:** the page sections' axes in the interface's type, in a gutter
  beside the plot (#1594).
- **D1:** DESIGN.md's amendment of 2026-12-11, the widget guide in both
  languages, the gallery.
- **The first slice** (D-4) was posted on the PR as a look that asks
  nothing.
- **Closing act:** a correctness and an edge-case hunter per lane (W, and
  R with A), the figure pass (819 figures, none differs from the API), a
  design critic at 360 to 1200 px in both fonts and themes, an
  accessibility pass, and the persona's walk of `main` and the head
  (`uat-sprint39-2026-12-11/`): `main` fails two of its four steps, the
  head none. No S1.

## Open

- **The browser job:** every head of the PR ran it in 21.5 to 29.5
  minutes; the closing act widened three walks by about two minutes. The
  limit is 35, and the final head's run is read against it before
  promotion.
- The older S3 the lenses met, and the dashboard bar's controls under
  44 px in the two units, are lines on the polish list #1358.
- Sprint 40 takes architecture-triage step 3's second half (D-2).

## Version check: declined

- `decimal` 3.2, until #1583 has its rule.
- BMAD 7.2.1: a major version that reinstalls `_bmad`; it wants a session
  of its own, as in Sprints 37 and 38.
- Playwright 1.66.0: not during a sprint that rewrites the walks.
- Elixir 1.20 and OTP 28: majors, each its own change.
- PostgreSQL 18.8: its existence could not be checked (Docker Hub's rate
  limit); the image stays on 18.7, whose digest is CI's.

## Regressions the sprint introduced, counted apart

Seventeen: three S2 and fourteen S3, no S1. All seventeen were fixed on
the branch, each with a test that failed first.

| Severity | Story | Regression | Now |
|---|---|---|---|
| S2 | R2 | „Erholer nach Crashes“ said „3 Monate ab dem eigenen Tief“, a span the ranking does not measure. | fixed |
| S2 | R2 | With three windows, a name marked „mehrfach“ shrank to one letter. | fixed |
| S2 | R2 | The widget catalogue's source note still said `limit=5`. | fixed |
| S3 | R1, R3, W4 | A refused drawdown lost its reason; „Abstand zum Hoch“ L took the phone's rows on the narrow grid; its rows read out of their drawn order. | fixed (3) |
| S3 | W1, W3, W6 | Row links and a tile's targets under 44 px off the grid; lists without the phone's type; the movers switch a full-width bar with its words at the top; „Abseits des Ziels“ L cut at 600 × 390. | fixed (6) |
| S3 | W5 | A size off the grid reordered other tiles, and a step off the grid left holes in the grid. | fixed (2) |
| S3 | A1 | The gutter's values stood 2 px apart at 393 px and overlapped at 360. | fixed |
| S3 | W1, W6 | A CSS rule that matched nothing; the catalogue's `compact` worded as a second design. | fixed (2) |

Fixed on the way, older: „Abseits des Ziels“ L cut on the narrow
12-column grid (S2), two notes drawn over their tile's line, the head
switch at 24 px, the chosen size and the drift bar lost in forced
colours. Eight older S3 are recorded on #1358.

## Process findings

1. **A docs-only edit moved the gettext references.** A moduledoc
   reworded in a file that holds `gettext` calls shifted their line
   numbers; the full gate run had started a commit earlier, so CI's
   quality job was the first to see it, and the fix came two commits
   later. *Change:* any edit to a file with `gettext` calls runs
   `mix gettext.extract --check-up-to-date` before its commit, a
   docs-only one too.
2. **The walks measured the narrow classes, not their edges.** Five of
   the seventeen regressions lived where a rule keyed on a tile's width
   met the 12-column grid's narrowest dashboards (721 to 880 px), in the
   two-unit class where the walks checked no target, or in a short wide
   window; the lenses found them, the gates did not. *Change:* a rule keyed on a tile's own width
   is measured on the grid at its narrowest (834 px, and 1024 px beside
   the sidebar) as well as off it, and a rule the decision states for
   both narrow classes is checked in both.
3. **A lens left its server running.** One lens agent reported its server
   stopped; an hour and a half later its server still held its port and
   cost the persona's walk a port and a database. *Change:* after each
   lens the session checks that no server is left from that lens's
   worktree, and stops one it finds by its PID.
