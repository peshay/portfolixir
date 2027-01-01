# Sprint 44 — dips compared: more falls, who holds in them, who comes back soon

**Status: ADOPTED by the merge of the Sprint 44 planning PR.** The merge
signs (ADR-0026 step 1, as amended on 2026-10-08):

- the decisions below;
- ADR-0058's amendment of 2027-01-01: a second fixed threshold at 5 %, an
  answer over several windows, and two counts that always name their n;
- ADR-0062's amendment of 2027-01-01: one widget in place of two, and stored
  items that move with it;
- board 01 of `design-language/mockups/ux-design-2027-01-01-sprint44/`.

A fresh implementation session builds the sprint as **one sprint PR** of
about 38 commits, on `agent/<provider>/sprint-44` or the branch its
environment assigns. **Story W3 and the bumps of M1 are risk tier**
(ADR-0036): a migration of stored layouts, and dependencies.

## What you need to do

1. **Merge this PR, to adopt it.** Every choice below is decided, with its
   reason and a phrase that flips it. *Silence adopts each.*
2. **Look at board 01**
   (`ux-design-2027-01-01-sprint44/01-dips-im-vergleich--dark.png`). It
   carries one choice, **①**. *Adopted:* A, the table with a last column that
   counts („4 von 5“). „ohne Zählung“ drops that column.

**Nothing is asked during the sprint.** The first slice is shown as a look
(D-4).

## Where this comes from

The operator uses the crash chart and wrote on 2026-12-31 that it should
become a dip chart: more such moments, which securities hold up in them, and
which ones recover well. The idea I55 held a part of it since 2026-11-21.
The Sprint 43 plan (D-2) gave it this sprint and named what the plan has to
settle: the rule, the cost of the read, the count without a verdict, and the
four crash widgets.

## The verification basis

- **Contract version** at the start of the sprint is the one Sprint 43 leaves.
- **The rule, on public closes.** On one world index the rule finds three
  windows at 10 %, five at 7 % and seven at 5 %. The windows at 10 % are the
  same in all three runs, because a window's start and end do not depend on
  the threshold (`Crashes.PeakTrough`).
- **What the rule cannot see at any threshold:** a dip inside a crash that has
  not recovered. That stays out (D-2).
- **Read in the code:**
  - `Crashes.Rankings` measures one list for one window and reads each
    security's closes on its own: two lookups for a fall, the whole series
    since the window's start for a rebound.
  - „Crashes im Vergleich“ draws eight windows with one figure each,
    „Erholer nach Crashes“ three lists. The second reads the rankings once per
    window.
  - A stored item of a retired kind is dropped with the next save
    (`dashboards/layout.ex`). No kind has been moved to another one so far.
- **The cost, measured** on synthetic closes (41 securities, ten years, seven
  windows, on a machine busy with other test runs): the losers' list 0.1 s and
  the rebounders' list 0.7 to 0.9 s, **per window**; one read of all 41 series
  0.3 s, and the walk over all seven windows in memory 0.3 s. So the
  comparison reads the series once, and it does not call the rankings in a
  loop.

## The cut

- **One theme: the operator sees every fall of the market from 5 %, and how
  each security went through it.**
- **Left out, and why** (each flips by naming it):
  - **Falls inside a crash, and a sector's own falls** (I70): each needs a rule
    or a benchmark that somebody has to choose. The comparison shows first
    whether 5 % is enough.
  - **A free threshold:** two agents would read different windows
    (ADR-0058 §1).
  - **An average or a grade per security:** ADR-0058 §8 keeps it out.
  - **The current distance to the high as a tile of its own:** the chart's
    line for a running dip says it.

## Lanes (one PR: M, E, C, W, D)

**Lane M, maintenance (first; risk tier for its bumps).**

| Story | What it does | Commits |
|---|---|---|
| M1 | **The version check** over Hex, npm, GitHub Actions, Elixir/OTP, the PostgreSQL image, BMAD and the protocol's revision, starting from what Sprint 43's retrospective declined and why | 1–2 |

**Lane E, the rule and the read** (ADR-0058's amendment, J1 to J5).

| Story | What it does | Commits |
|---|---|---|
| E1 | **The second threshold.** `PeakTrough.detect/2` takes `:crash` or `:dip` as the least depth, and every window carries its `depth`. `GET /api/v1/crashes` takes `min_depth=crash|dip`, `crash` when it is missing. A dip's key works wherever a crash's does: the rankings, a name, the holdings' link. **Red first:** the windows at 10 % are equal, key for key, in both reads; a fall of exactly 5 % opens a dip and one of 4.99 % does not, across a split too; a fall of exactly 10 % is a crash; a dip that falls on keeps its key and its name; a dip's name is not listed as unmatched when only crashes are asked for; today's request gets today's answer and the depth | 2 |
| E2 | **The comparison.** `Crashes.comparison/2` answers, for a universe and the newest windows (eight unless asked, at most twenty), a row per security with a cell per window: the return, the rise in three months, the days back, the open state, or the reason why not. Beside the rows stands the benchmark's own row, under each window its depth and whether it still runs, and per row the two counts with their n. One read of the series, one of the splits, one of the rates. **Red first:** every cell equals the rankings' entry for that window and security, digit for digit, over a seed with a foreign currency, a split inside a window, a young security and a day without a close; a running window is in no count; a manual window appears only on request and in no count; equal returns are not „less“; the number of queries does not grow with the windows or the securities | 3 |
| E3 | **The surfaces for the agent.** `GET /api/v1/crashes/comparison` and the tool `portfolixir_crashes_comparison`, with `universe`, `min_depth`, `windows` and `order`; the computation basis, with survivorship named; `min_depth` on the list's tool; the contract entries (additive). **Red first:** unknown values are refused and named; the payload has no word for a verdict and no rank; the tool's schema is the route's | 1–2 |

**Lane C, the chart** (board 01 ②).

| Story | What it does | Commits |
|---|---|---|
| C1 | **„Dips und Crashes“.** The crash chart draws dips paler than crashes, says „Dip“ or „Crash“ in each legend line, and gets the switch „Ab 5 % · Ab 10 %“, at 5 % when it opens. A running dip is drawn to today and says how far the last close is below its high. **Red first:** the wash and the word follow the read's depth; the legend's four lines are the newest of both kinds; at 10 % the picture is today's; in the greyscale test both kinds can still be told apart by the word | 1–2 |

**Lane W, the widget** (ADR-0062's amendment; board 01 ① and ③).

| Story | What it does | Commits |
|---|---|---|
| W1 | **„Dips im Vergleich“ at L and XL**, and its form below 440 px. The switches „Gefallen · Erholt“, „Ab 5 % · Ab 10 %“ and „Im Depot · Katalog“; the benchmark's row first; a cell's shade follows its figure and never stands alone for it; the head of a column sorts. „Ansicht merken“ keeps the first two switches (Sprint 43's setting of an item, now for this kind too). It loads after the page, like the other heavy tiles. **Red first:** the tile's figures are the read's; sorting is reachable by keyboard and announced; a security that is too young says so; no benchmark, no window and an empty universe each say what is missing; the tile fits in Inter and DejaVu | 3 |
| W2 | **The full size and the Risk tab.** Every security and up to twenty falls, scrolled sideways inside the table with the names fixed; the Risk tab's section „Crashes“ gains the same table above the lists of one window, and its choice of a window offers the dips in a group of their own | 1–2 |
| W3 | **Two kinds go, stored items move.** One migration turns `crashes` and `rebounders` into `dips` at the same place, size and view, the second with `mode: recovery`; back again on a rollback. The templates use the new kind. A layout sent with an old kind is refused and names the new one. **Red first:** a stored dashboard with both kinds is migrated and rendered, and no tile is lost or moved; the migration runs twice without a change; a dashboard of the previous release upgrades (`seeded_upgrade`); the journal keeps the old layouts as they were | 2 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | The widgets guide in both languages with the new pictures; the handbook's page on risk; the API and MCP page; `DESIGN.md` (the heat table) and `EXPERIENCE.md`; the release notes, which say that two widgets became one and that stored dashboards moved | 2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **Every fall of the crash benchmark from 5 % is visible and named by its
   depth**, and every window known before keeps its key, its name and its
   figures.
2. **Every cell of the comparison is the figure the rankings answer** for that
   window and security.
3. **No count without its n**, no average, no grade and no rank across windows,
   on any surface.
4. **The comparison answers within a second** for 40 securities and eight
   windows on an otherwise idle development machine, and its number of queries
   is constant.
5. **No stored dashboard loses a tile** through the two retired kinds.
6. **Every gate passes by registration**, and no regression of S1 stands at
   promotion.

### D-2: the rule stays, a second threshold joins it (recommended)

Weighed, as I55 lists them:

| Candidate | What it gives | Why not, or why |
|---|---|---|
| A second fixed threshold at 5 % | Seven windows for three on the measured series; every known window unchanged | **Taken.** One number more, no new rule |
| A fast fall: X % within N days | Falls inside a long crash too | Two numbers to defend, and windows that overlap the known ones. I70 |
| A window ends at its low plus a rebound | Splits a long fall into several | Changes the known windows, and with them stored names |
| A free threshold | Any number of windows | Two agents read different windows |
| A benchmark per sector | A sector's falls | Needs a benchmark that somebody names. I70 |

*Why 5 % and not 7 %:* 7 % adds two windows to three, 5 % adds four. With
fewer than five finished falls „k of n“ says next to nothing. Below 5 % a
fall is an ordinary month.

**To flip:** „ab 7 %“.

### D-3: one PR, about 38 commits (recommended)

- **Build commits:** M 1–2, E 6–7, C 1–2, W 6–7 and D 2, so about 18.
- **The closing act**, one commit per expected finding: the correctness hunter
  with the figure pass 5, the edge-case hunter 4, the design critic 4, the UAT
  persona 3, so about 16. No gate lens: the sprint writes no gate.
- **The records:** the gettext merge, the pictures, the close-out and the
  retrospective, about 4.

**Shrink order** if the count passes 42 at the closing act (cut from the top,
and name the cut in the briefing): the Risk tab's part of W2; then „Ansicht
merken“ for this kind. **Never cut** E2's test that a cell equals the
rankings' figure, or W3's test that no tile is lost.

### D-4: the order of the work, and the first slice (recommended)

M, then E1, E2 and E3, then C1 and W1 side by side, then W2, W3 and D1. W3
comes after W1, because the new kind has to exist before a stored item moves
to it. **The first slice is „Dips im Vergleich“ at L and XL**, at 393 and
1200 px, light and dark, on the review seed. It is posted as a look that asks
nothing, and the work goes on.

**What the session decides without asking**, each with its reason in the PR
body: how many falls fit at L; the shades and where they stop getting darker;
the wording the board does not carry; how the sideways scroll is announced.

### D-5: the closing act and the UAT (recommended)

1. **A correctness hunter, with the figure pass.** Every cell against the
   rankings on one seed; both counts by hand; the windows at 10 % before and
   after; the migration on a stored dashboard of the previous release, there
   and back.
2. **An edge-case hunter.** No benchmark; a benchmark without a fall; one
   window, and it runs; a security with one close; the same return as the
   benchmark; a view that was deleted; twenty windows; a benchmark that is
   held; a security merged into another; two items of the kind; a dashboard
   that held both old kinds.
3. **A design critic** against board 01 and `DESIGN.md`, at 390, 700, 834 and
   1200 px, in both fonts and both themes, and in greyscale.
4. **The UAT persona** finds out which of its securities fell less than the
   market in most falls and which came back first, names a dip, keeps the view
   „Erholt“, reloads, and says in its own words what „4 von 5“ rests on and
   what it does not say.

### D-6: the money semantics, and what moves for a reader (recommended)

**No booking, quote, plan or derived value is written differently.** One
migration changes stored layouts and nothing else. What a reader sees move,
each named in the release notes:

- „Crashes im Vergleich“ and „Erholer nach Crashes“ become „Dips im
  Vergleich“, on stored dashboards too;
- the crash chart opens with the dips;
- for an agent: additive contract entries and a new route, and two widget
  kinds that a layout can no longer name.

**No surface says what to do.** „4 von 5“ is a count of the past. That a
security held in five falls does not say that it holds in the sixth, and the
widget's ⓘ says so. `metrics_carry_no_verdict_test.exs` walks the payloads.

### D-7: bookkeeping after the merge (the planning session)

- **I55** is `planned`; what it held beyond this sprint is I70.
- The order after this sprint stays as the Sprint 43 plan set it (D-2 there):
  „Cashflow“, the pages, the heatmap.
