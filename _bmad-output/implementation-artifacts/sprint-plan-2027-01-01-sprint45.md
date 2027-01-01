# Sprint 45 — everything that was waiting: 17 open defects, an agent's surface that costs half, „Cashflow“ as a dashboard, two pages gone, two new widgets

**Status: ADOPTED by the owner's order in the session of 2027-01-01** („Also
arbeite an allem“, and up to about 80 commits in one sprint). ADR-0026's
amendment of the same day makes such an order the signature, so this plan and
its records are the first commits of the sprint PR:

- the decisions below;
- ADR-0026's amendment: an order signs, about 80 commits, a merge on the
  owner's word;
- ADR-0054's amendment: an answer sends what is new in it;
- ADR-0062's second amendment of 2027-01-01: „Cashflow“ is a dashboard, and two
  pages go;
- ADR-0063: returns per calendar month, and the trading activity;
- ADR-0050's amendment for a merge's dropped costs (Lane M writes it, as D-6 of
  the security triage of 2026-11-11 signed it).

## What you need to do

1. **Look at the pictures on the PR.** Every choice is made, with its reason and
   a phrase that flips it. *Silence adopts each.*
2. **Say whether the finished PR is to be merged by the session.** The order did
   not name the merge.
3. **Set `PORTFOLIXIR_MCP_PROFILE=read` or `book`** on your companion if your
   agent does not need everything; Lane A makes `full` cheaper, a narrower
   profile halves it again.

## Where this comes from

- The owner asked on 2027-01-01 why the open work was three sprints and not one,
  and named the audit's fixes, the companion's analysis and the pages.
- The 17 open S2 issues: twelve of the audit of 2026-11, five of closing acts.
- The companion, measured that day from the agent's side on synthetic data
  (the line on #1356).
- „Cashflow“ (#1611), the pages (#1620) and the heatmap (#1563) were moved by
  the plans of Sprints 41, 42 and 43.
- The line on #1358: a dashboard without a connection is grey and wordless.

## The lanes

| Lane | What | Commits |
|---|---|---|
| **R** Rules | the scan for invisible Unicode in 5 s in place of 55; ADR-0026's amendment; `scripts/gates.sh`, the list of AGENTS.md in parallel parts | 4 |
| **N** News | #1496, #1497, #1498, #1499 | 5 |
| **J** Journal, logos | #1503, #1504, #1500, #1501 | 5 |
| **M** Merges, amounts (risk tier) | #1506 with ADR-0050's amendment, #1607, #1608, #1694 | 5 |
| **U** Silent screens | #1729, #1609, the line without a connection, a reason under a dash | 5 |
| **P** Long lists | #1517, the history 100 rows at a time; #1505, the predictions | 7 |
| **A** The agent's surface | #1524 and ADR-0054's amendment | 8 |
| **C** „Cashflow“ | #1611: five sections, the starter, income for every portfolio | 8 |
| **H** Two widgets | #1563: „Rendite je Monat“, „Handelsaktivität“ | 7 |
| **O** The pages | #1620: Wealth and the cash flow page go, their addresses lead on | 6 |
| **D** Documents | the guide, the handbook, the API page, both languages | 3 |
| Closing act | a lens per group when it is done: correctness, edges, design, the operator's walk, the agent's walk | 15 |

About 78. **If the count is passed, the first to go is O's last story** (the
doubled sections of the four form pages), then the gates script.

## Decisions

- **D-1 Exit criteria.** All 17 issues closed or shown not to stand; the full
  profile's list under 200,000 bytes (from 245,843) and a performance answer
  under 2,000 characters; the history opens with 12,000 bookings in under two
  seconds and under 100 MiB of memory; no table of the dashboard „Cashflow“
  scrolls sideways at 393 px; `/portfolio` and `/cashflow` with each of their
  tabs lead to the widget that draws it; every gate green.
- **D-2 One sprint, not two.** The lanes share few files, and each is reviewed
  when it is done. *Flip:* „zwei PRs“ cuts after Lane A.
- **D-3 The history grows by 100 rows on a button**, not by pages. *Why:* an
  operator scans back in time and narrows with the filters. *Flip:* „mit
  Seitenzahlen“.
- **D-4 A year opens its months in place** (ADR-0062, point 2). *Flip:* „Monate
  nebeneinander“ keeps the wide table where it fits.
- **D-5 No stored dashboard is changed.** „Cashflow“ joins the menu once, as a
  starter does; the two new widgets wait in the gallery. *Why:* a dashboard is
  the operator's.
- **D-6 The heatmap shows whole years**, the newest four at L and every year in
  its full size, whatever period stands above. *Why:* half a year in a grid of
  twelve months reads like a loss of data. *Flip:* „Heatmap folgt dem Zeitraum“.
- **D-7 The companion asks for less by default; the API is unchanged** (ADR-0054,
  point 1). *Flip:* „MCP wie bisher“ sets each default back.
- **D-8 The profile `full` stays the default of the companion.** *Why:* an
  update must not take a tool from a running agent in silence; the first-setup
  prompt and the guide name the choice.

## What stays out

- The architecture steps of the audit (#1537, #1538, #1540, #1541, 76 points):
  nothing an operator meets, and they would collide with Lanes P and O. Lane P
  takes the parts of the Transactions split it needs.
- #1177 and #1220 (`needs-decision`), the ideas I66, I68 to I70.
- The five open dependency PRs beyond what the maintenance check takes.

## How it is built

One session integrates; each lane is an agent in its own worktree, container and
test database, cut from the sprint branch. Lanes N, J, M, U and P fix defects
with a written answer and started before this plan was done. Lanes C and H draw
their board first (`design-language/mockups/ux-design-2027-01-01-sprint45/`). O
starts when C, H and U are in. Catalogues and the contract's entry are written
once, by the session.
