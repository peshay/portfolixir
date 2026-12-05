# Sprint 35 Retrospective — what a preview or a page shows is what the ledger books (2026-12-04)

ADR-0026 step 5 for Sprint 35, written by the implementation session as the
last commits of the sprint PR #1586 (sprint workflow §5). The plan,
`sprint-plan-2026-12-04-sprint35.md`, was adopted by its planning PR's
merge; the close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR, branch `claude/blissful-meitner-jwstp5`, 47 commits against
D-3's about 45: 26 build commits, 19 in the closing act (its fixes,
the coverage tests and the UAT) and the two records. The shrink order was
not needed. Built by one session (Claude Code on the web) with story, lens
and fix agents in worktrees.

- **Lane M:** no update applied. Declined: decimal 3.2.0, whose
  `Decimal.round/3` raises at three sites the suite reaches (#1583);
  BMAD 7 (the owner's silence keeps 6.12.4).
- **Lane P** (risk tier): the depot, cash and security merge previews fold
  what the holdings read folds — every depot, the splits, the cut at today
  — and equal the reads after the apply (#1511, #1512, #1584, #1585); the
  cash merge lists a flow across a view's boundary (#1522); the import
  preview shows what the confirm books, per kind and currency, and each
  account line how today's balance read moves.
- **Lane L:** the stated-cash rule on every write path (#1493), no group
  node as an asset class (#1494), Discard waits for a running import
  (#1495), no history sum across two currencies (#1577).
- **Lane F:** the chart's cost line is the Holdings tab's average cost
  (#1515); Wealth's table starts at its card (#1516); the Ledger's twin
  rules pinned to each other (F3).
- **Lane D:** the handbook and the API page, in English and German.
- **The first slice** (D-4) was shown on the PR before the closing act;
  the owner kept it as built („passt“, 2026-12-05), after the promotion
  had waited for the answer (process finding 1).
- **Closing act:** a correctness and edge-case hunter per lane, the
  invariant passes of D-5, a design critic and an accessibility pass on the
  import preview, and the UAT persona before and after
  (`uat-sprint35-2026-12-04/`).

## Open

- The hyphen-minus floats in Inter's tabular figures across the app; the
  recommended U+2212 on screen contradicts DESIGN.md's F30 and waits for
  the owner (#1357).
- decimal 3.2 needs a rule for what a rounding past the exponent does
  (#1583).
- The older S3 the sprint met are recorded on the polish lists #1355,
  #1356, #1357, #1360, #1362, #1363 and #1365.

## Regressions the sprint introduced, counted apart

Thirteen: one S1, one S2 and eleven S3. Eleven were fixed on the branch, and
two S3 are recorded.

| Severity | Story | Regression | Now |
|---|---|---|---|
| S1 | P3 | The account line summed the bookings' cash; a set balance after a row, or a row dated ahead, left today's balance unmoved. | fixed |
| S2 | P2 | The cash merge served the view-boundary flows over the API only; its dialog showed none. | fixed |
| S3 | P2 | A collapsed trade dated ahead listed a position change of 0. | fixed |
| S3 | L4 | The not-summed link dropped the `since` cut its count used. | fixed |
| S3 | L3, L4 | No focus target after a discard's import landed or the link was followed. | fixed |
| S3 | P3 | The zebra split a kind's two currency rows into two bands. | fixed |
| S3 | P3 | The table had no accessible name. | fixed |
| S3 | P3 | No visually hidden stale marker while the preview recounts. | #1355 |
| S3 | L3 | A disabled Discard looked enabled. | fixed |
| S3 | L4 | The not-summed link looked like text. | fixed |
| S3 | L2 | The refusal names the classes in German; the select lists them in English. | #1362 |
| S3 | closing act | The figure ran into the „why“ sentence for a screen reader. | fixed |
| S3 | closing act | An amount broke between figure and currency. | fixed |

The older findings are counted apart. Fixed on the branch: three S1 (the
security merge preview's position cut #1584 and its FIFO cut #1585, and an
update that books a cross-currency trade in one currency past the
stated-cash rule) and three S2 (the depot merge restated a third depot's
cost unlisted; the cost line drew nothing on 1Y without a booking in the
range; it left the plot when the cost lay outside the quotes). The other
older findings are on the polish lists above.

## Process findings

1. **The owner had to confirm something mid-sprint, and judged it poor
   planning** (the owner, 2026-12-05). D-4 planned the first slice as a
   look that holds nothing up. The session put it as a question with a
   flip, the account line the closing act had changed. An unanswered
   question blocks promotion (§4), so the finished PR waited on the owner.
   *Change:* the planning settles everything a first slice could still
   ask. The session shows the slice without a question, and decides a
   closing-act correction with its reason in the PR body. The next
   planning proposes the sprint workflow's wording for it.
2. **A preview's test compared the preview with the rows it books, not
   with the read the operator holds it against.** P3's sums equalled the
   confirm's bookings, so its test passed while the account line misread
   today's balance; the lens compared with the balance read and found the
   S1. *Change:* a figure that says what an action does is pinned to the
   read after the action, the one the screen names, not to the action's
   own rows.
3. **A fix closed one way and left its siblings open.** L1 held the
   stated-cash rule on a create and a one-currency update, while an update
   that moved a cross-currency trade into one currency still passed; P1
   and P2 adopted the cut at today, and the security merge's position fold
   (#1584) and its FIFO restatement (#1585) each turned up after the story
   before. *Change:* a story that adopts a rule, a cut or a fold lists
   every path into the class and every caller of the old fold in its
   commit body, and fixes or files each in the same lane.
