# Sprint 44 Retrospective — dips compared (2027-01-01)

ADR-0026 step 5 for Sprint 44, written by the implementation session as the
last commits of the sprint PR (sprint workflow §5). The plan,
`sprint-plan-2027-01-01-sprint44.md`, was adopted by #1726's merge; the
close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR from the branch `agent/claude/sprint-44`, 21 commits against about 38.
No shrink. Built on the operator's Mac by one session (Claude Code, desktop
app) with a story agent for the widget and a lens agent a lens, each in a
worktree, a container and a test database of its own.

- **M:** the version check found one thing since Sprint 43's: the Debian
  bookworm of 2026-12-18 under the build and runtime images.
- **E:** the crash rule takes a second threshold and every window names its
  depth; a comparison answers up to twenty falls for every security, each cell
  the figure the rankings answer, with two counts that carry their n; the route
  and the tool (contract 49).
- **C:** the crash chart is „Dips und Crashes“, draws both, and says how far the
  last close is below the high while one runs.
- **W:** „Dips im Vergleich“ at L and XL, at its full size and on the tab Risk;
  it keeps its table and its depth; two widget kinds are gone and a migration
  (risk tier) moves their tiles on stored dashboards.
- **D1:** the widgets guide with its pictures, the handbook, the API page, the
  upgrade note, DESIGN.md, EXPERIENCE.md.
- **The closing act:** four lenses in the planned order, each lens's fixes
  before the next.

## Open

- #1729 (S2, older than the sprint): the form that names a crash window opens
  out of sight and does not say which window it names.
- Lines on #1358 (the two tiles after a merge took the benchmark away; a named
  fall without words on the chart at L; a fall without a name called two ways;
  a head cut in DejaVu Sans; a foot that looks like a link) and on #1693 (five
  walks that measure a phone's overflow against `innerWidth`).
- The idea list: I70 (a dip inside a crash that has not recovered, a sector's
  own falls) waits for the operator's first weeks with the comparison; I69
  (real estate beside the portfolio) for the operator.
- Next, as the Sprint 43 plan ordered it: „Cashflow“, the pages, the heatmap.
  Each needs a planning session.

## Version check: declined

As in Sprint 43, nothing new in between: Playwright 1.66.1 (#1685), `decimal`
3.2.1 (#1617) until #1583 has its rule, saxy 1.7.1 (#1618) until an audit,
codecov-action 7.2.0 with the next bump of the actions, BMAD 7.3 and its
modules' majors, Elixir 1.20 and OTP 28.

## Regressions the sprint introduced, counted apart

Twelve, six S2 and six S3, none of them a wrong figure, all fixed on the branch
before the next lens looked:

- **Correctness (three S3):** „zu jung“ said of a security that was priced at
  the high; „no security is held“ with only the benchmark held; two equal
  figures in two shades.
- **Edge cases (three S2, one S3):** the memory cap with 230 securities; „zu
  jung“ said of a security whose closes had stopped; an L in the order of a fall
  it does not draw; a name written from the right cut at its beginning.
- **Design (three S2, one S3):** an L that hid its filter; a window drawn by
  hand that read as a crash; the full table's heads gone after one screen; „34
  T“.
- **The persona (one S3):** a loss beside the days until back, unexplained.

## Process findings

1. **A plan's criterion stood against the machine's limit.** D-1 asked for a
   number of queries that stays constant, and the first build met it by reading
   every close of every security at once. That is right for 40 securities and
   passes the cap of 512 MiB a process for 230 over twelve years: lens 2 tried
   it. The criterion measured the time and the queries, not the memory.
   *Change:* a plan that asks for one read over many securities names the
   memory too, with the largest depot it has to hold. Here the closes come
   twenty securities at a time, one query more for each further twenty.
2. **The joined lanes needed a fix no lane could see.** Sprint 43 let a saved
   edit forget the switches of „Wertentwicklung“; the widget's lane, cut before
   that merge, kept its own switches, and a tile that took a removed one's place
   opened with them. *Kept:* the integrator reads what the base gained since the
   lane was cut, and writes the failing test before the join's commit.
3. **A walk that could not fail.** Five older walks measure a phone's overflow
   against `innerWidth`, which grows with whatever sticks out; the new widget's
   walk did the same and passed while the page scrolled sideways by 449 px. Its
   own is repaired. *Open:* the other five are a line on #1693.
4. **A walk's exception is a rule, and it met its limit.** The width walk let one
   named region scroll sideways. When lens 3's fix let the region scroll down as
   well, the walk named 240 cut parts, rightly. *Kept:* the exception was
   widened by reading the region scrolled both ways, and a new attack (the
   region sealed in its height) shows that a cut one is still named.
