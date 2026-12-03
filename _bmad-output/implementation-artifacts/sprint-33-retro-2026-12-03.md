# Sprint 33 Retrospective — money rules at the write, one owner per figure (2026-12-03)

ADR-0026 step 5 for Sprint 33, written by the implementation session as the
last commits of the sprint PR #1575 (sprint workflow §5). The plan,
`sprint-plan-2026-12-03-sprint33.md`, was adopted by the merge of #1574;
the close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR, branch `claude/jolly-newton-rozoo6`, 65 commits against D-4's
about 45: 37 build commits, 25 in the closing act, one flaky test and the
two records. Built by one session (Claude Code on the web) with story,
review and fix agents in worktrees.

- **Lane M:**
  - `cross-spawn` 7.1.2 in the companion (M0).
  - `lazy_html` 0.1.16, `phoenix_live_view` 1.2.15 with `websock_adapter` 0.7.2, and the PostgreSQL image digest (M1).
  - Declined:
    - `ecto_sql` 3.15. It is a minor of the database layer, under a sprint of money writes; its changelog gets read in its own commit next sprint.
    - BMAD 7.1. It is the v7 major, the owner's to take.
  - Playwright 1.65.1 was already on `main`.
- **Lane L** (#1490, #1491, #1492):
  - A cash transfer across two currencies is refused, and a read-only check lists the stored ones, with their settlement amount.
  - The CSV reader refuses a number that is not in German notation.
  - A stated church-tax rate of 0 is kept.
- **Lane D** (#1513, #1514, #1510, #1509, #1508):
  - The policy findings are kept under every basis.
  - A rate write reaches a walk in a booking's own currency.
  - A view's trade costs are counted by its shares.
  - A booking counts from its date, and a read-only check names the ones dated ahead.
  - There is one price on a day for the valuation and the walk.
- **Closing act:** per lane, a correctness hunter, an edge-case hunter and an invariant pass; then the UAT persona on the review seed at 1200 and 393 px (`uat-sprint33-2026-12-03/`). On `main` the Demo Depot's Wealth total and its walk were 310.00 apart; on the tip they agree to the cent on screen, over the API and over MCP.
- **The owner's decision mid-sprint** (#1576, ADR-0010's amendment of 2026-12-03): a buy or an inbound delivery at 0 is no price, while a write-off at 0 still is.

## Open

- #1577 (S2): the Transactions summary adds a stored cross-currency transfer's two currencies.
- Thirteen S3 lines on the polish lists #1356, #1358, #1360, #1365 and #1366.
- The plan's D-7 says D1 moves `policy_findings`' version, but ADR-0049's amendment says it does not. D1 was built by the ADR: version 3 stays 3.

## Regressions the sprint introduced, counted apart

Seven: two S1, two S2 and three S3, all found by the closing act and fixed on the branch. Six more S3 are recorded on the polish lists.

| Severity | Story | Regression |
|---|---|---|
| S1 | L2 | A leading zero group read "0.125" as 125. |
| S1 | D5 | A buy at 0 valued the position at 0. |
| S2 | L3 | A blank church-tax rate was stored as 0. |
| S2 | D4 with D5 | A split dated ahead halved the Wealth total. |
| S3 | D4 | The split remedy text did not work. |
| S3 | L1 | The phone row broke the booking kind. |
| S3 | L1 | The check row lacked the settlement amount. |

The older findings are counted apart:
- **Fixed on the branch:**
  - an S1: a correction with an empty church-tax rate reset the frozen rate;
  - two S2: a rate dated tomorrow moved the valuation, and a flaky edit-mode test.
- **Filed:** #1577 (S2).
- **Recorded:** seven S3, on the polish lists.

## Process findings

1. **A signed amendment contradicted its own ADR twice.**
   - What happened: ADR-0010's amendment says "the newest wins" for every priced booking, and also that "the walk's history does not move". The earlier delivery seed rule and the residuals' "no zero-price special case" made those two sentences incompatible.
   - The delivery case was built by point 2 and recorded. The case of a booking at 0 needed the owner mid-sprint.
   - *Change:* a risk-tier amendment names the earlier sentences of its ADR that it narrows or keeps, and the planning session checks its claims against the tests that pin them.
2. **The closing act ran at about 0.7 fix commits per build commit, against D-4's 0.3.**
   - It found both S1s the build introduced. The story tests had passed on both, and only the edge-case hunter reached them.
   - *Change:* plan risk-tier domain work at about 0.6, and keep the edge-case lens on every risk-tier lane.
3. **A walk of `main` cannot compile against the sprint's dependencies.**
   - The worktrees share one `deps`. After Lane M's bumps, the UAT's checkout of `main` refused every mix task until it borrowed the sprint's lock for the "before" half.
   - *Change:* the persona's "before" walk gets its own `deps` (`mix deps.get` in its checkout), or runs before Lane M lands.
