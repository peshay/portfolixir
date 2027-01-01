# Sprint 43 Retrospective — the dashboard answers the question it raises (2027-01-01)

ADR-0026 step 5 for Sprint 43, written by the implementation session as the
last commits of the sprint PR (sprint workflow §5). The plan,
`sprint-plan-2026-12-31-sprint43.md`, was adopted by #1725's merge; the
close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR from the branch `agent/claude/sprint-43`, 21 commits against about 24.
No shrink. Built on the operator's Mac by one session (Claude Code, desktop
app) with a story agent a lane (K, V, A, B, D) and a lens agent a lens, each in
a worktree, a container and a test database of its own. Before it, on the fix
lane: #1723 (a place in the menu, the amount to target in every row, the
cycle's low so far), #1724 (mint 1.12.2) and #1727 (five tests that failed on
the first days of a year).

- **M:** the companion's image on Node 26.15.1, hono and tsx (M1a); sobelow
  0.20.0 after its two engines were compared on this code (M1b).
- **K:** the valuation read says which asset classes and how much cash the
  total consists of (`by_asset_class`), and „Kennzahlen“ draws it at S and M in
  place of the total „Gesamtwert“ shows; „Zeile“ has every class in its bar.
- **V:** „Wertentwicklung“ at „Zeile“ keeps the view it opens with, by „Ansicht
  merken“, over the API too; a switch alone stores nothing.
- **A:** a category of „Allokation und Drift“ opens in place, down to a
  security's units with the price, that price's date and what the hint rests
  on (`unit_price`, `price_date`, `hint_basis`).
- **B:** once the next low's band is past, the low so far anchors the next top,
  marked as not final on every surface; a high so far above the top is named.
- **D1:** DESIGN.md, EXPERIENCE.md, the widgets guide with its pictures, the
  handbook, the API page, the upgrade note.
- **Contract 48**, one entry, additive. No migration, nothing stored changes.
- **The closing act:** four lenses in the planned order, each lens's fixes
  before the next.

## Open

- Lines added to the polish lists, each older or a matter of taste: on #1358
  the empty dashboard's edit mode on a phone (no catalogue, no hint), „Zeile“
  at 834 px (the result's currency touches the TTWROR), the legend's „n weitere
  Klassen“ cut on a narrow tile, the cycle chart's band labels on a phone and at
  700 px; on #1357 the shared colour of cash and „Express-Zertifikat“.
- The idea list: I69 (real estate beside the portfolio) and I70 (a dip inside a
  crash that has not recovered) wait for the operator.
- Next: Sprint 44, dips compared (#1726, adopted).

## Version check: declined

- Playwright 1.66.1 (#1685): a browser change wants its own head, with the
  walks timed before and after.
- `decimal` 3.2.1 (#1617), until #1583 has its rule.
- saxy 1.7.1 (#1618): the hostile-input reader is pinned exactly; it waits for
  an audit.
- codecov-action 7.2.0 (2026-12-23): nothing this repository uses changed; it
  comes with the next bump of the actions.
- BMAD 7.3, TEA 5.0 and the builder 2.2.2, majors of the planning tools (the
  owner's silence keeps 6.12.4); Elixir 1.20 and OTP 28, majors.

## Regressions the sprint introduced, counted apart

Twenty, all fixed on the branch: ten S2, ten S3, no S1. What was older was
fixed on the way or is one of the lines above.

- **Lens 1, correctness with the figure pass** (two S2, four S3, one of them
  seen on the first slice) and **lens 2, edge cases** (two S2, three S3): the
  drift tile's bars left out the rows it hid, a long category name pushed a
  phone's page sideways, an open level moved to another widget once one was
  removed.
- **Lens 3, design** (three S2, two S3): the low so far lay under its band's
  label; the top level read calm while a subcategory was 11 points off; „kein
  Kurs“ where only the exchange rate was missing.
- **Lens 4, the persona** (three S2, one S3): the portfolio a tile reads was the
  first part its footer dropped; targets that do not add up had no word; the
  sign of `rebalance_quantity` stood in no payload.

## Process findings

1. **Five tests held only while the year was old.** On 2027-01-01 `main` was
   red with nobody pushing: fixtures a few weeks back fell into the last tax
   year, and two walks read „this year“ as if it had days. CI runs on the day
   of a push, so nothing sees such a test before its day. *Change proposed:*
   the suite runs once a week at a fixed clock on the calendar's edges (1
   January, 29 February, a month's last day), see the follow-up.
2. **The lanes met in three files.** Each lane wrote its own contract entry,
   its own DESIGN.md amendment and its own catalogue messages, and the
   integration resolved each by hand, one of them twice. *Change:* the brief
   names one contract entry for the sprint, opened by the first lane, and the
   integrator alone runs `gettext.extract --merge` after a lane's commits.
3. **A fix made the next lens's finding.** Lens 3 split the drift tile's footer
   into parts and put the portfolio last; lens 4 met it cut off. *Kept:* a lens
   judges the last one's fixes, which is why each is committed first.
4. **A hook reads the whole repository twice a commit.** The scan for
   invisible Unicode walks every tracked file (6,200, 350 MB with the
   pictures) at `pre-commit` and again at `commit-msg`, two to five minutes
   each on a loaded machine; a sprint of this size spends hours in it. *Change
   proposed:* the hook reads the staged files and CI the whole tree, a change
   to a gate and so the owner's to accept, see the follow-up.
