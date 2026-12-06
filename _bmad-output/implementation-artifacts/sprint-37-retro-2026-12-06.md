# Sprint 37 Retrospective — a plan reads the same on every surface (2026-12-06)

ADR-0026 step 5 for Sprint 37, written by the implementation session as the
last commits of the sprint PR #1591 (sprint workflow §5). The plan,
`sprint-plan-2026-12-05-sprint37.md`, was adopted by the merge of #1588; the
close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR, branch `claude/gallant-hypatia-gbyhor`, 44 commits with the two
records, against D-3's about 42: 23 build commits and 19 in the closing
act. The shrink order was not needed. Built by one session (Claude Code on
the web) with story agents and lens agents.

- **Lane M:** the companion image runs Node 26.14.0 (#1582's bump). Every
  Hex and npm package was current. Declined: decimal 3.2 (#1583) and BMAD 7.
- **Lane A (risk tier):** one function, `PlanSum`, says what a plan sums
  to, and the editor, the allocation read, the API and the MCP tools serve
  that sum (A1, #1484). The cash target is a share of the whole and the
  categories are compared with what it leaves (A2). No target means no
  drift and no hint, and a stored 0 % is a target (A3, #1518, #1519).
- **Lane W:** the save's rules live in `Targets.edit_plan/5`: a blank
  clears, a copy replaces, no change writes nothing (W1, #1520); the editor
  follows the tree (W2, #1521).
- **Lane L:** the view's cash target has a row of its own (L1, #1531,
  R-136); „Plan löschen“ deletes the version on the screen and says what
  stays (L2, #1533); no link to a page without an editor (L3, #1532).
- **Lane D:** the handbook, the targets guide, the API reference and the
  upgrade notes, with contract entry 37.
- **The first slice** (D-4) was posted on the PR as a look that asks
  nothing.
- **Closing act:** a correctness and an edge-case hunter per lane, the
  verification pass on Lane A's arithmetic, the editor held against the
  engine, a design critic and an accessibility pass at 1200, 834 and
  390 px, and the persona's walk of `main` and the head
  (`uat-sprint37-2026-12-05/`). No S1.

## Open

- **A decision for the owner, recorded on #1362:** a built-in tree's page
  has no plan section and so no cash row; a view with only built-in trees
  sets its cash target over the API and MCP alone.
- **A consequence the amendment states:** a blank the form carried clears,
  so a page loaded before an agent's write deletes that write on its next
  save. There is no staleness check.
- The plan versions' cash column stays as dead storage until a migration.
- Eight S3 the sprint introduced and the older ones the lenses met are on
  the polish lists #1362, #1366 and #1357. #1582 closes by hand after the
  merge.

## Regressions the sprint introduced, counted apart

Twenty-one: two S2 and nineteen S3. Thirteen were fixed on the branch,
eight S3 are recorded.

| Severity | Story | Regression | Now |
|---|---|---|---|
| S2 | A2 | The upgrade notes said every other plan „reads as before“ without naming which plans. | fixed |
| S2 | L1 | A duplicate of the row the cash target is stored on could be activated over it. | fixed |
| S3 | A2 | The stated drift formula missed its two exceptions; the notes missed `drift_basis` moving for a cash target alone. | fixed (2) |
| S3 | W1 | A copy left a category row beside unchanged position rows; a copy of an empty plan onto a view without one could not be saved. | fixed (2) |
| S3 | L1, L2 | The delete confirm and its answer named the plan on a draft or an archived version; a dead clause; the read row's figure spaced unlike a cell's. | fixed (4) |
| S3 | L1 | The cash field 34 px high on a phone; its note 20 px off its line; its name without the unit. | fixed (3) |
| S3 | L1, W1, A3 | Percent written three ways in one table; the copy's note under the save and its count of 0; the confirm on a prefilled copy; the read row's small line in its header; a preview read twice; „Der Plan setzt kein Soll“ where only the cash target steers; rows a closed door leaves undeletable; no cash row on a built-in tree. | #1362, #1366 (8) |

Not counted, caught by the session's own gate run before a push: the cash
row outside a labelled bar with a two-sentence note (the layout gate), and
a guide sentence a docs test still pinned. Four older findings were fixed
on the way: a sunburst segment that named a target of 0,0 %, `min_drift`
without its drift target, a save into a version deleted elsewhere, and a
delete of the cash target's row through the plans API.

## Process findings

1. **A screen story's own run did not include the layout walks.** L1's row
   passed its tests and failed `control_bar_test` in the session's full
   run, which cost a rebuild of the row and a second set of first-slice
   pictures. *Change:* a story that adds a control to a screen runs the
   browser walks that measure that screen before it commits.
2. **The first slice was photographed before the gates had seen it.** The
   pictures showed a row the gate then refused. *Change:* the slice is
   taken from a commit the full gate list has passed.
3. **A lens agent's server shared the gate run's build directory** and
   answered 500 while the run recompiled it. *Change:* a closing-act agent
   that runs the app does it from a worktree of its own, as the persona
   did.
