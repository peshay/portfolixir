# Sprint 38 Retrospective — one chart language, and the large tiles filled (2026-12-09)

ADR-0026 step 5 for Sprint 38, written by the implementation session as the
last commits of the sprint PR #1595 (sprint workflow §5). The plan,
`sprint-plan-2026-12-08-sprint38.md`, was adopted by its planning PR's
merge; the close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR, branch `claude/youthful-brahmagupta-nsk6ed`, 52 commits with
the two records, against the plan's about 40: 28 build commits and 22
in the closing act. The build kept its size; the closing act's 22
(fixes, each test first, the walks, the UAT, the gallery, the browser
job's limit)
made the overrun, as in Sprint 31. The shrink order was not needed.
Built by one session (Claude Code on the web) with story agents and lens
agents.

- **Lane M:** four flaky tests made deterministic (#1587, #1593);
  phoenix_ecto 4.7.1, the MCP SDK 2.5.0, and phoenix_live_view 1.2.16 for
  the advisory published during the sprint.
- **K1:** the chart language's tokens, one shared plot (`ChartPlot`) and
  its gates: a source test that refuses a literal colour or opacity in a
  plot's rule, and a browser walk that measures every plot of the starters
  and the gallery at 1200, 834 and 760 px, in Inter and DejaVu Sans.
- **K2–K5:** „Gesamtwert“ L draws the value's course and „Wertentwicklung“
  L the return's; the S miniature; Wealth's stacked chart and the
  allocation ring as washes with edges; the crash chart; „Bitcoin-Zyklus“
  with its own picture.
- **C1–C3:** „Allokation und Drift“ L with share bars and the deeper
  drifts as rows; „Crashes im Vergleich“ L; „Tops und Flops“ L and
  „Beitrag je Position“ L filled.
- **D1:** DESIGN.md, the widget guide in both languages, the gallery.
- **The first slice** (D-4) was posted on the PR as a look that asks
  nothing; the pictures caught a cut dot before they were posted.
- **Closing act:** a correctness and an edge-case hunter per lane (K and
  C), the figure pass (done by both hunters: every figure and every
  course's last point against the API), a design critic at 1200, 834, 760
  and 393 px in both fonts, both themes and three accents, an
  accessibility pass, and the persona's walk of `main` and the head
  (`uat-sprint38-2026-12-09/`). No S1 at promotion.

## Open

- **The browser job's time:** it ran at its 35-minute limit on the
  branch (one run cancelled). Timed on one machine, the privacy walk
  takes as long on the branch as on `main` (1257 s and 1259 s); the
  sprint's own walks add the rest, the chart-language walk above all.
  That walk now measures both themes on one open page: 125 s before,
  72 s after, with the same coverage. It was not enough: `main` itself
  takes 26 to 33 minutes, and the head's run was cancelled at 35 again,
  so the limit is 40, named in the PR with this evidence.
- Every S3 the sprint introduced and did not fix, and the older ones the
  lenses met, are lines on the polish lists #1358, #1362 and #1366. Idea
  I66 (choosing the security „Bitcoin-Zyklus“ draws) is captured.
- Sprint 39 takes the page sections' charts (Wealth's TTWROR lines, the
  snapshot chart), the width classes and the rest of board 03.

## Version check: declined

- `decimal` 3.2, until #1583 has its rule (the plan, M1).
- BMAD 7 (7.2.1 against the installed 6.12.4): a major version that
  reinstalls `_bmad`, declined as in Sprint 37; it wants a session of its
  own.

## Regressions the sprint introduced, counted apart

Twenty-six: one S1, three S2 and twenty-two S3. Twenty-one were fixed on
the branch, five S3 are recorded.

| Severity | Story | Regression | Now |
|---|---|---|---|
| S1 | K5 | The anatomy walk's check of the cycle chart's text measured an element K5 removed, so it passed on nothing (a gate that checks nothing). | fixed |
| S2 | K1, K4 | „Crash-Chart“ at „Max“ squeezed its closes against the right edge under eleven overlapping decades. | fixed |
| S2 | K1, K5 | „Bitcoin-Zyklus“ L's legend, and „Crash-Chart“ L's, fell below a short body; rule 8 measured a plot against its own slot and said nothing. | fixed |
| S2 | K2 | „Wertentwicklung“ on the phone and at S drew the value's course under the TTWROR figure (the UAT). | fixed |
| S3 | K1–K3 | A cut dot; a flat or narrow axis that repeated its text; `--chart-zero` defined twice; the walk left the row items' plots out. | fixed (4) |
| S3 | K2, K4, K5 | A no-day line „TTWROR · — – today“; an unbounded crash legend; the cycle card's dead attributes; „n = 3“ broken inside; a box name's wide hyphen; the day's mark at 1.2:1; marks lost under forced colours. | fixed (7) |
| S3 | C1–C3 | A name over its figure; a marked row taller than counted; „Erholt“ counting manual windows; deeper rows left out unsaid; the count line cut; no currency on „Beitrag“. | fixed (6) |
| S3 | C1, K3, K4, K5 | The deeper rows' amount column; a box name 3.8 px from a mark; Performance XL's legend under 600 px; the empty band above Crash-Chart L at 834 px; the cycle's registry source. | #1358 (5) |

Not counted, caught by the session's own runs before a push: a credo
alias on the first push (CI's quality job), and the row items' old charts
that the widened walk named before its first green run. One older finding
was fixed on the way: „Beitrag je Position“ scaled its bars by a Decimal's
fields, not its value (Sprint 36's code).

## Process findings

1. **A walk widened in the closing act was committed without its own
   green run.** The chart-language walk was made to measure „Zeile“ items
   and committed; it failed on the starters' older row charts, which the
   next fix's red/green run found. The anatomy walk, widened to every
   chart's SVG, and a guide a docs test pins went the same way; the full
   gates before the push found both. The same session's red check counted
   failures, not which assertion failed: one UAT fix was red on its
   refutation, for the wrong reason, and its green run caught it before
   a commit. *Change:* a commit that changes a walk runs that walk green
   before it commits, and a red run is read for the assertion it fails
   on, not for a count.
2. **A check whose selector a story removed passed on nothing.** The
   anatomy walk still looked for the cycle card's chart after K5 drew its
   own, and passed. *Change:* a walk's check names how many elements it
   measured, and none, where its attack shows it can measure one, fails.
3. **A sprint's new walk is timed when it lands, not when the job
   hits its limit.** The chart-language walk grew with every story
   that gave it plots, and the browser job, already at 26–31 minutes
   on `main`, reached its 35-minute limit in the closing act, where
   finding the cause cost a side-by-side timing of both branches.
   *Change:* a story that adds or widens a browser walk records the
   walk's time in its commit body, so the job's growth has an owner
   before it reaches the limit.
