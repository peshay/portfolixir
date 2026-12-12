# Sprint 40 Retrospective — a page shows the context's figure (2026-12-12)

ADR-0026 step 5 for Sprint 40, written by the implementation session as the
last commits of the sprint PR #1605 (sprint workflow §5). The plan,
`sprint-plan-2026-12-12-sprint40.md`, was adopted by its planning PR's
merge; the close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR, branch `claude/lucid-goodall-lbzebt`, 36 commits with the two
records, against D-3's about 44: 26 build commits, eight in the closing
act and the two records. No shrink: every lane was built when the closing act
began. Built by one session (Claude Code on the web) with story, lens and
fix agents, each in a worktree of its own. With it step 3 of the
architecture triage is built, and #1539 is closed.

- **M:** bandit 1.16.0 with websock 0.5.4, mint 1.12.0 (six advisories
  published during the sprint, one critical; the final gate run named
  them), actions/setup-node 7.2.0
  (Dependabot's #1600 becomes empty), the rebuilt digest of
  postgres:18.7-alpine3.24.
- **S1–S3:** a security without a close inside the window has no 1M or
  1Y return, in the list, the tile and the API's sort (#1525); the
  chart's moving averages come from the engine on every range, and a range
  that ends before the n-th close says so (#1529); a security's total is
  `Ledger.security_holdings/2`'s on both tabs, naming a depot it leaves
  out (#1528).
- **V1–V2:** the performance table's benchmark cell is the row's return,
  and the tooltip prints the benchmark's return since its first close, on
  „Vermögen“ and the dashboard section (#1526, #1527).
- **G1–G2:** a deleted view leaves no figure behind, on „Vermögen“ and on
  a dashboard (#1530, #1602).
- **F1:** the merge preview's basis names both paths of the realized-gains
  read, and the franc world is a permanent test (#1523).
- **P1–P3:** `page_figures_have_a_twin_test.exs` registers every figure
  the web layer computes, with its twin and its pin (98 functions); the
  performance read gains `result`, which the three surfaces read (#1603,
  #1604; P3 pinned the 15 figures P1 left awaiting).
- **D1:** DESIGN.md's amendments, the handbook's securities and wealth
  pages in both languages.
- **The first slice** (D-4) was posted on the PR as a look that asks
  nothing.
- **Closing act:** a correctness and an edge-case hunter per risk class (S
  with V and F; G; P), the figure pass (none differs), the gate lens, a
  design critic at 390, 834 and 1200 px, and the persona's walk of `main`
  and the head (`uat-sprint40-2026-12-12/`): `main` fails all five of its steps, the
  head none. No S1.

## Open

- **#1606:** `render_async`'s 2-second limit fails under the full suite's
  load now and then (the class of #1587); reruns pass.
- **#1607, #1608, #1609:** older S2 the P3 pins and the design critic
  found (the merge preview's amount column, the settlement form's
  prefilled rate, the Wealth card's coverage day).
- The older S3 the lenses met are lines on #1365, #1366 and #1357; the
  persona's older S2, a dashboard's narrow „Wertentwicklung“ without its
  benchmark, is a case on #1598.
- Next (D-2): the pass that adds widgets, then step 4 of the triage
  (#1540).

## Version check: declined

- `decimal` 3.2, until #1583 has its rule.
- BMAD 7.2.1: a major version that reinstalls `_bmad`; it wants a session
  of its own.
- Playwright 1.66.0: the walks were re-measured this sprint; a browser
  change wants its own head.
- Elixir 1.20 and OTP 28: majors, each its own change.
- PostgreSQL 18.8 does not exist; the image takes 18.7's rebuilt digest.

## Regressions the sprint introduced, counted apart

Fourteen: eight S2 and six S3, no S1. All were fixed on the branch, each
with a test that failed first. Two S3 on the sprint's surfaces were kept
as the plan and its boards decided and are polish lines: a disabled
average's reason only in its `title` (#1365), and a late benchmark's line
anchored at the portfolio's level beside the return its tooltip prints
(#1366, board 01's tooltip A).

| Severity | Story | Regression | Now |
|---|---|---|---|
| S2 | P1 | The twin gate missed the root web module, `require … as:` and `defdelegate`, indirect calls, template expressions and float conversions. | fixed (5) |
| S2 | G1 | An allocation read started under the view landed after the fall-back to Everything. | fixed |
| S2 | G2 | A dashboard noticed a deleted view only at the next address. | fixed |
| S2 | V2 | The dashboard section's ⓘ said the benchmarks are bought at the period's start. | fixed |
| S3 | G1 | The view switcher still offered the deleted view. | fixed |
| S3 | S2 | A range ending before the n-th close left the MA pill pressed with nothing drawn. | fixed |
| S3 | S3 | With no price, the tiles read „0 von 3 Depots“, and the handbook described a partial value that cannot occur. | fixed (2) |
| S3 | V2 | Wealth's card ⓘ said the benchmark is held throughout. | fixed |
| S3 | P2 | `result`'s basis was silent on a held position without a price. | fixed |

## Process findings

1. **Every cherry-pick moved the gettext references.** Story agents
   commit in worktrees and the session cherry-picks; each pick onto a
   branch that had moved shifted the line references of `default.pot`,
   and four fixups did nothing else. *Change:* the session runs
   `mix gettext.extract --merge` once after a lane's picks and commits it
   with the lane, not after each pick.
2. **A seed step moved two pinned figures.** S3's two-depot world in the
   review seed changed the 1Y result and IRR a dashboard test pins; the
   full gate run, not the story's tests, found it. *Change:* a change to
   `priv/demo/finding_surfaces_seed.exs` runs the tests that load that
   seed before its commit (`grep -l finding_surfaces_seed test/`).
3. **The `render_async` flake returned under load** (#1606), and it cost
   two full gate runs. *Change:* the flake's issue names a fix before the
   next sprint's plan is written, rather than another rerun.
