# Sprint 42 Retrospective — „Steuern“ and „Prognosen“ as dashboards, a link to a form opens it, the companion speaks MCP 2026-07-28 (2026-12-19)

ADR-0026 step 5 for Sprint 42, written by the implementation session as the
last commits of the second PR (sprint workflow §5). The plan,
`sprint-plan-2026-12-17-sprint42.md`, was adopted by #1616's merge; the
close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

A stack of two PRs (D-3), against about 50 commits: #1621 (Lanes M and R,
branch `claude/loving-clarke-9vjamg`, 10 commits against about 11, merged
on 2026-12-19, release `2026.12.11`) and #1622 (Lanes T, P, L, D, branch
`claude/loving-clarke-9vjamg-pr2`, 46 commits against about 39). No
shrink: every lane was built when the closing act began. Built by one
session (Claude Code on the web) with story, lens and fix agents, each in a
worktree and on a test database of its own.

- **M:** the MCP SDK (server and client 2.6.0, node 2.1.3) first,
  TypeScript 7.1.2, PostgreSQL 18.7-alpine's rebuilt digest, lazy_html
  0.1.17 (M1); the sections attack walks „Bestände“ alone (M2, 69.7 →
  50.5 s), and at PR 2's head the full sizes' attack walks „Überblick“
  alone (36.5 → 25.3 s).
- **R1–R4:** the companion speaks 2026-07-28 to a client that negotiates
  it and the handshake of 2025-11-25 to one that opens with it, over stdio
  and HTTP, from one definition (`serveStdio`, `createMcpHandler`); the
  gate answers both alike and is attacked guard by guard; `GET`/`DELETE
  /mcp` answer 405; the lists say they hold five minutes, privately
  (contract 40).
- **T1–T3, P1–P2:** four section kinds with their own switches and filters,
  the pages drawn with their components, the starters „Steuern“ and
  „Prognosen“ after „Risiko“, the tab bar leading to them (contract 41).
- **L1–L3:** `/tax?form=statement|order`, `/snapshots?form=new` and
  `/classifications/<id>?view=…&form=plan` open the form or the editor in
  the window, focused; a walk follows every registered link at two widths
  in both fonts, with an ink check by pixels.
- **D1:** DESIGN.md's and EXPERIENCE.md's amendments of 2026-12-18, the
  widgets guide with eight pictures, the handbook and the API page in both
  languages.
- **The first slice** (D-4) was posted on #1622 as a look that asks
  nothing; it found two corrections before it was taken.
- **Closing acts:** PR 1's security pass (three findings); PR 2's five
  lenses in the planned order, each lens's fixes committed before the
  next, and the persona's walk of `main` and the head
  (`uat-sprint42-2026-12-19/`: `main` fails two steps, the head none).

## Open

- **CI's browser job:** 39:12 on `main` before the sprint, 37:56 after M2,
  29:07 on PR 1's head, 30:27 and 34:09–35:45 on PR 2's heads (the runner's
  speed varies by minutes); and the head's time is in #1622's body. The
  limit stays 40 minutes. The page walks (`privacy_leak` 577 s,
  `control_bar` 430 s locally) are the job's bulk, not the attacks.
- **„Wechselkurse auf Vermögen abrufen →“** reaches Wealth, not its
  remedy: the plan defers the link and the remedies to the pages' sprint.
- Lines added to the polish lists, each older or awaiting a decision: the
  tax widgets open on the alphabetically first taxpayer even when that
  subject is empty (#1366); `/predictions`' groups table scrolls sideways
  at 700–1024 px and a long model chip leaves the bar at 393 px (#1366);
  the allocation warning's „Plan … kürzen“ still opens the tree list
  (#1358); a 70-character taxpayer overflows the segmented switch, a long
  title orphans its ⓘ at 390 px (#1357). Nothing in the app links to
  `/predictions` any more; whether a widget may, is the deferred ask of
  the pages (ADR-0062, amendment of 2026-12-17, point 7).
- Next (D-2): Sprint 43, „Cashflow“ as a dashboard and „Vermögen“ leaving
  the menu (#1611).

## Version check: declined

- `decimal` 3.2.1 (#1617), until #1583 has its rule.
- saxy 1.7.1 (#1618): the hostile-input reader is pinned exactly; 1.7.1
  fixes nothing; it waits for an audit.
- Playwright 1.66 (#1619): this sprint timed the walks before and after;
  a browser change wants its own head.
- sobelow 0.20.0: it replaces the scan engine by default, and its scan is
  partial at eleven controllers; its cutover guide asks for a side-by-side
  comparison of the engines, a change of its own.
- BMAD 7 (the owner's silence keeps 6.12.4); Elixir 1.20 and OTP 28,
  majors. The protocol's newest revision, 2026-07-28, is served.

## Regressions the sprint introduced, counted apart

Twenty-five: two S1, seven S2 and sixteen S3, all fixed on the branch,
each with a test that failed first or, for a colour or a spacing, a
before and after.

| Severity | Story | Regression | Now |
|---|---|---|---|
| S1 | M2 | The narrowed sections attack's 393 px column check passed with its attack switched off (victims filed by id; another attack's side effect matched). | fixed, with a switched-off meta case |
| S1 | L3 | The links walk passed a form drawn with `filter: opacity(0)`, a mask, an overlay that lets the pointer through, or a pseudo-element over it. | fixed (ink by pixels) |
| S2 | R | A failure inside the SDK handler was answered 500 and logged nowhere. | fixed |
| S2 | P1 | The predictions chips were dead in a browser (`phx-value-value`, which LiveView's client overwrites); the invariant read one spelling. | fixed, a browser walk and the invariant |
| S2 | P1 | A widget showed the old filter's figures under a newly pressed chip while it read. | fixed |
| S2 | T3/P2 | With no booking, the tabs led to a dashboard that showed only the wizard. | fixed |
| S2 | L3 | The walk checked the label's and heading's box, not their text; it trusted the target, the address and the register's reader. | fixed (2) |
| S2 | T2 | The allowance-order form opened by its link named neither taxpayer nor year. | fixed |
| S3 | R | Listen streams held open up to 1024; a 413 in two shapes. | fixed (2) |
| S3 | T/L | The slice: a form's label under the top bar, the form links in the text colour. | fixed (2) |
| S3 | T/L | A tax switch shrank while it read; a weak figure check; the snapshot form stayed open after a save; `form=order` stayed in the address; the built-in tree's plan link; back after a save reopened the form. | fixed (6) |
| S3 | P/T/L | The design critic's five: a lone dash, a status pill on two lines, a ring on the note below, the browser's focus ring on the new links, two colours. | fixed (5) |
| S3 | L3 | The links walk reached each attack's arrival again by a reload, which brought the attack before's scroll back, at times after the form was focused: the final gate run failed once. | fixed (a blank page between) |

## Process findings

1. **Narrowing an attack's entries blinded one of its checks.** M2 cut the
   sections attack to „Bestände“; its 393 px victims were filed by id, and
   on one starter the other attacks' side effects matched the id, so the
   column check passed with its attack switched off. PR 1 merged with it;
   the gate lens found it. *Change:* a commit that narrows a walk's
   entries runs the walk's switched-off meta case (since lens 3, „the
   sections attack fails for each 393 px attack left out“) or, for a walk
   without one, each attack switched off once, and records that each
   still fails.
2. **LiveViewTest passed controls that were dead in a browser.** The
   predictions widgets' chips sent `phx-value-value`, which LiveView's
   client overwrites with the button's own value; `render_click` reads the
   markup, so every test passed and no chip worked. *Change:* a story that
   adds a control a widget or page handles (a switch, a chip, a filter)
   presses it once in a browser walk and asserts its effect, beside its
   LiveView test.
3. **Parallel story agents started on a branch pointer the session had not
   moved.** `scripts/worktree.sh add <path> <branch>` without a branch
   argument makes a detached worktree, so the PR 2 branch stayed at PR 1's
   head while the integration moved on; two agents reset their own
   branches to the right commit by reading another worktree, and one
   integration applied a patch with fuzz that placed a hunk inside another
   function. *Change:* the session integrates on the sprint branch itself
   (checked out in its integration worktree), names the base commit in
   every brief, and resolves a cherry-pick conflict by hand, never by a
   fuzzy patch.
