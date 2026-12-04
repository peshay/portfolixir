# Sprint 34 Retrospective — the widgets line up (2026-12-04)

ADR-0026 step 5 for Sprint 34, written by the implementation session as the
last commits of the sprint PR #1580 (sprint workflow §5). The plan,
`sprint-plan-2026-12-03-sprint34.md`, was adopted by its planning PR's
merge; the close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR, branch `claude/optimistic-clarke-eoo73r`, 34 commits against
D-3's about 45: 18 build commits, 14 in the closing act (its fixes, the
re-taken pictures and the UAT) and the two records. The shrink order was
not needed. Built by one session (Claude Code on the web) with story, lens and
fix agents in worktrees.

- **Lane M:** gettext 1.1.0, ecto and ecto_sql 3.15.0 (Sprint 33's
  deferral, its changelog read), Playwright 1.65.2, @types/node 26.6.11; in
  the closing act yaml_elixir 2.13.0 for a new advisory
  (EEF-CVE-2026-140436) that turned CI's advisories job red mid-sprint.
  Declined: decimal 3.2.0 (pinned `~> 3.1.2`, a minor of the money type
  belongs to a sprint that moves money); BMAD 7.1.0 (the owner's silence
  keeps 6.12.4, and its external modules wait with it). The PostgreSQL
  image, Elixir and OTP are current.
- **Lane G:** a row's tiles share their title, figure, line and footer
  lines (subgrid); what does not fit is left out whole, and only a name ends
  in „…“. „Gesamtwert“ M and the sale review L say their warning in brief.
- **Lane C:** M for „Datenqualität“, „Fällig“, „Abseits des Ziels“ and
  „Tops und Flops“ (contract entry 35); every S one content at every width;
  M companions for „Gesamtwert“, „Snapshots“ and „Kennzahlen“; the template
  „Überblick“'s new layout.
- **Lane E** (#1567): rename and delete in the edit bar.
- **Lane D:** DESIGN.md's content table, the handbook and the widget
  catalogue in English and German.
- **The first slice** (D-4) was shown on the PR and answered by the owner
  before C3 to C5 were built on it.
- **Closing act:** a correctness and edge-case hunter over G, C and E, an
  accessibility pass over E, a design critic at four widths in both fonts,
  and the UAT persona before and after (`uat-sprint34-2026-12-03/`).

## Open

- „Kennzahlen des Portfolios“ M keeps its three figures side by side: which
  one is the figure is a content decision, and it goes with the deferred
  „Kennzahlen“ overlap (D-2).
- Twelve S3 lines on the Overview's polish list #1358, among them the
  UAT's: one head that wraps under its title at 834 and 760 px sets the
  whole row's title track, which needs a design answer.
- Migration `20260517100000` cannot be rolled back, under ecto_sql 3.14 and
  3.15 alike (older, not this sprint's; seen by the correctness lens while it checked ecto_sql 3.15).

## Regressions the sprint introduced, counted apart

Nine, none S1: one S2 and eight S3, all found by the closing act and fixed
on the branch. Six more S3 are recorded on #1358.

| Severity | Story | Regression |
|---|---|---|
| S2 | G1 | A long security name wrapped and raised the whole row's line track; „Fällig“ M then left dates out its „+n“ did not count. |
| S3 | C1 | The catalogue's `grid.size_rule` still said „more of the same“. |
| S3 | C4 | „Kennzahlen“ M coloured TTWROR and IRR by the raw fraction. |
| S3 | E1 | A trailing space or the shown title compared raw renamed a starter, or saved nothing while saying „gespeichert“. |
| S3 | E1 | A stale save never showed the name stored elsewhere. |
| S3 | E1 | A refused name widened the form, moved the buttons and was a fragment; the first fix still dropped „Dashboard löschen …“, which the UAT caught. |
| S3 | E2 | A delete said nothing and dropped the focus to the body. |
| S3 | G2 | The footer's scope stood 4 to 5 px above its link. |
| S3 | C2 | „Datenqualität“'s unit stood 11 px from its count. |

The older findings are counted apart: an S2 fixed on the branch („Fällig“
counted its „+n“ from the first eight dates only, since Sprint 31), five
S3 recorded on #1358 (one of them: the README pictures' script stops at
„new-dashboard.png“), and the migration above.

## Process findings

1. **The layout walks seed only short names.** G1 made a line's height a
   row's, so one wrapping name raised every tile beside it, and no walk had
   a name long enough to show it; the correctness hunter found it with a
   61-character ETF. *Change:* a walk that measures shared lines seeds one
   long name for every kind that draws one (done in `dashboard_lines.js`).
2. **An edit action's test checked where it went, not what it said.** E2's
   tests asserted the redirect after a delete; ADR-0062 §7's „every edit
   action is announced“ had no test, and the accessibility pass found the
   empty status and the lost focus. *Change:* every edit action's test
   asserts its status sentence and its focus target.
3. **A fix's test read its finding more loosely than the finding.** The
   design critic said a refused name moved the buttons and dropped
   „Dashboard löschen …“ 25 px; the fix's walk let a control on a later
   line drop „by the error's room“, so it passed while the delete still
   dropped, and only the UAT persona's after-walk caught it. *Change:*
   the orchestrator reads each fix's red test against its finding's own
   words before it merges the fix, and a bound in the test never allows
   what the finding names.
