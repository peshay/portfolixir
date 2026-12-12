# Sprint 40 — a page shows the context's figure

**Status: ADOPTED by the merge of the Sprint 40 planning PR.** The merge is
the signature (ADR-0026 step 1, as amended on 2026-10-08). It signs:

- the decisions below;
- ADR-0046's amendment of 2026-12-12: which figure stands beside a
  benchmark's name, and how a late benchmark is drawn (R-022, R-023);
- ADR-0047's amendment of 2026-12-12: one coverage rule for a trailing
  return, and moving averages over the stored history (R-021, R-025);
- boards 01 and 02 of
  `design-language/mockups/ux-design-2026-12-12-sprint40/`;
- two rules in the story workflow and one in the sprint workflow, for
  Sprint 39's three process findings (D-8).

A fresh implementation session builds the sprint as **one sprint PR**, on
the branch its environment assigns, or `agent/<provider>/sprint-40`. Lanes
S, V and F are risk tier (ADR-0036): each moves a figure a reader sees or
the sentence that states its basis. Nothing stored changes.

## What you need to do

1. **Merge, to adopt the plan.** Every choice below is decided, with its
   reason and a phrase that flips it. *Silence adopts each.*
2. **Look at board 01**
   (`ux-design-2026-12-12-sprint40/01-vergleich-diagramm-und-tabelle--dark.png`):
   the „Wertentwicklung“ chart with a benchmark.
   - *Adopted, the table:* A. The benchmark's column shows its return in
     the row, as the TTWROR column beside it does. „seit Beginn“ flips to
     B (the cumulative figure stays, the head says its basis).
   - *Adopted, the tooltip:* A. It prints the benchmark's return, the
     figure the card and the API state, with „seit <Datum>“ when the
     benchmark's quotes begin inside the period. „Niveau nennen“ flips to
     B.
3. **Look at board 02** (`02-depot-ohne-einstand--dark.png`): a security
   held in two depots, one without a derivable cost.
   - *Adopted:* A. The unrealised total counts the depots that have a
     cost and names the others beside the figure, on „Bestände“ and on
     „Übersicht“. „Strich“ flips to B (no total, with its reason).

**Nothing is asked during the sprint.** The first slice is shown as a look
(D-4).

**Not raised:**
- **Sprint 37's open decision** on #1362 (a built-in tree's page has no
  plan section and so no cash row). It is still yours, unchanged.
- The hyphen-minus in tabular figures (#1357) and decimal 3.2 (#1583).
- BMAD 7. Your silence keeps 6.12.4.
- **Dependabot's #1600** (`actions/setup-node` 7.2.0) is open. Lane M
  takes the bump; you may also merge #1600 yourself, and M1 then finds
  nothing to do.

## The verification basis

- **`main` on 2026-12-12** is at `91370f2`, Sprint 39's retrospective
  (#1599, merged on 2026-12-12). The calendar release `2026.12.8` was
  made that day.
  - CI on that commit: pre-commit, test, quality, advisories, browser,
    build, compose-smoke, migration-roundtrip, docs-site and
    human-accountability passed.
  - One pull request is open, Dependabot's #1600. 66 issues are open,
    one of them labelled S1: #1597 (`mix hex.audit` red on two
    advisories). Sprint 39's M1 took both fixed releases and the
    advisories job is green on `91370f2`, so #1597 is closed by hand
    (D-9).
- **Every finding of this sprint was run again on `91370f2`**, not read
  off the audit of 2026-11-24: one scratch test per finding on synthetic
  fixtures, removed afterwards. All eight stand. What moved since the
  audit:
  - **The chart and its table left the Wealth page's module.** They are
    `dashboard/widgets/performance_section.ex` now, and R-022 and R-023
    show on two surfaces: „Vermögen“ and the „Wertentwicklung“ section
    of the starter „Bestände“ (any dashboard that holds it at „Zeile“).
    The S to XL tile draws no benchmark and is clear.
  - **R-022:** the tooltip reads `+15.5%` under the benchmark's name
    where the card and both API routes answer `0.1`. The first row of a
    late benchmark's column now prints the portfolio's own `+5.0%`
    where the audit read „—“. The section's help text says „from the
    period's start“, which is false for a late benchmark.
  - **R-023:** rows `+10.0%` beside `+10.0%`, then `+10.0%` beside
    `+21.0%`. `Performance.table_slices/2` slices per month up to 366
    days and per year above; its `slice_ttwror/2` is private.
  - **R-021:** a security whose newest close is 400 days old reads
    „1Y 0.0%“ on the Overview and `0.0%` in both list columns, beside
    „Momentum not computable“; `sort=performance_1y` ranks it at 0
    between a gainer and a loser. `Quotes.performance/2` has no caller
    under `lib/`. No widget reads either figure.
  - **R-024:** the trigger is narrower than the audit's title: a
    priceless delivery in the security's own currency has a known cost
    of 0 and both tabs agree. It is an acquisition in another currency
    with no security amount and no stored rate. Then „Bestände“ reads a
    total of `+100.00` beside the value of both depots, „Übersicht“
    reads „—“, and no note stands in the panel.
  - **R-025:** on 600 daily closes the default 1Y draws 167 of 366
    points of the 200-day average, 6M and shorter none, 1M no average at
    all; both pills stay pressed and the grid states „SMA 200“. The
    aligned and „Zyklus“ modes draw no average and need nothing.
  - **R-026:** stands on both tabs of „Vermögen“ (a total of `220.00`
    where Everything's is `520.00`). **It is wider than written:** a
    dashboard opened on a view by its address keeps that view's name in
    every footer after the view is deleted, its period-keyed reads
    silently become Everything's, the others stay the deleted view's,
    and no notice is shown. A dashboard with a view of its own handles
    the same case correctly.
  - **R-017:** the preview's franc figure is right (`153.39` equals the
    trades read). The basis sentence sends a reader to `161.46 EUR`
    where the realized-gains read answers `150.90`. The sentence stands
    in three places (`merge_json.ex`, `contract.ex`, the `@moduledoc` of
    `merge_fifo.ex`); the companion relays it and the docs do not
    repeat it.
  - **R-048:** counted anew: 108 calls of `Decimal.add`, `sub`, `mult`
    and `div` in 31 files of the web layer, in about 75 functions. About
    27 of those functions state a figure a reader could check; three
    are pinned to a twin today, nine have no twin by their nature (a
    sum over what the page lists), and about thirteen pins are missing.
    The period result (end − start − flows) is written out three times
    (`key_figures.ex`, `performance_section.ex`, `dashboard_live.ex`)
    and the performance read does not answer it.
- **Not run:** the boards' options. Each „Heute“ on a board is a run;
  each A and B is drawn.

## State of play, in five lines

1. **Sprint 39 is on `main`**: a size is one content on every display.
2. **Step 3 of the architecture triage is half built** (Sprint 35: the
   merge previews and the two page S1). Its second half has waited since
   2026-12-04, behind three widget sprints.
3. **Six S2 stand on pages**, each a figure the page computes or keeps on
   its own: #1525 to #1530.
4. **One sentence misstates a basis** to the agent (#1523).
5. **No gate holds a page's own arithmetic** against the context's
   answer (R-048), which is how the six came to be.

## Why this cut

- **One theme: a page shows the context's figure.** Six figures move to
  the function that owns them, one sentence is corrected, and a gate
  keeps the next one from arriving.
- **About 44 commits** (D-3), one PR, no stack.
- **Rides because it is the same defect:** the dashboards' own form of
  R-026 (Lane G's G2), found by this planning's run. Fixed apart, the
  two surfaces would answer a deleted view in two ways for a sprint.
- **Left out, and why** (each flips by naming it):
  - **The base-currency result in the security-merge preview** (R-017's
    larger shape). It is a new figure: it would make the plan digest
    depend on stored rates, so a rate stored between preview and apply
    would refuse the apply, and the dialog would gain a column. The
    sprint corrects the sentence (F1). „Basisergebnis in die Vorschau“
    makes it a story of a later sprint with its own decision.
  - **The SMA series over the API** (ADR-0047's amendment, point 3).
  - **The two anchors under „1Y“** (R-049, an S3 on #1365).
  - **Moving the page-only sums into their reads** (the contribution
    table's column sums, a month's income total, a booking's gross):
    each adds a field to a read. P3 pins them where they are; the
    splits of step 5 move them with their page.
  - **The pass that adds widgets**, the colour system (idea I48) and the
    cycle page (idea I51) keep their place (D-2).

## Lanes (one PR: M, S, V, G, F, P, then the docs)

**Lane M, maintenance (first; risk tier for its bumps, ADR-0036).**

| Story | What it does | Commits |
|---|---|---|
| M1 | **The version check**: Hex, npm, GitHub Actions (`actions/setup-node` 7.2.0, #1600, unless merged), Elixir/OTP, the PostgreSQL image, BMAD core and the external modules. Each bump is its own commit; what is declined goes into the retrospective with its reason. `decimal` 3.2 stays declined until #1583 has its rule | 1–2 |

**Lane S, the security page** (ADR-0047's amendment of 2026-12-12; board
02; risk tier: S1 and S3 move a figure).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| S1 | #1525 (R-021) | **One coverage rule for the trailing return.** `Quotes.attach_metrics/1` answers no figure for `performance_1m` and `performance_1y` when the newest close does not lie after the window's cutoff (the SQL already returns `latest_date`). `Quotes.performance/2` and its two tests go; it has no caller. The Overview's 1Y tile and the list's two cells print the dash every missing figure prints (the list's 1Y cell is empty today for a security with no year of closes: one form for both). **Red first:** a security whose newest close is 400 days old has no 1Y figure from `attach_metrics`, on the tile and in the list, where each reads 0 today; one 40 days old has no 1M; `GET /api/v1/securities?sort=performance_1y` puts both last in both directions; a security with a close yesterday keeps its figure to the last digit. The commit body lists every reader of `attach_metrics` (the list, the API index, `data_quality.ex`, the pane, `mix portfolixir.derived.measure`) and what each now reads | 1–2 |
| S2 | #1529 (R-025) | **The averages from the engine, over the stored history.** `Engines.PriceMetrics` answers the SMA series of a window over a security's adjusted closes in decimals, by the rule of its `sma_n` figure; `Catalog.SecurityMetrics` exposes it beside `for_security/2`; the chart tab cuts it to the shown range and converts to floats at the chart's edge only. `moving_average/2` in the page goes. The lookback's closes never enter `@detail_quotes`, which also feeds the price line, the percent view, the Overview's chart and the Quotes tab. **Red first:** on 600 daily closes every range from 1M to MAX draws one point of MA50 and of MA200 per drawn close (today 0 on 1M, 3M and 6M for MA200); the last drawn point equals the grid's `sma_200` and the API's; a security with 120 closes draws no MA200 and its pill says why; a history that starts inside the range starts its average n closes in, as today. Before and after as screenshots at 6M and 1Y | 2 |
| S3 | #1528 (R-024) | **The security's total from the Ledger.** A function beside `Ledger.holdings_for_security/2` answers the rows and a total: quantity, value, cost, unrealised result and its percent, and for each figure the depots left out of it. Both tabs print it; `position_summary/1`, `sum_known/2` and `sum_or_nil/2` in the page go. Board 02 A: the total counts the depots that have a cost; a note under the „Bestände“ table names the depots without one beside the result, in the form of the existing note for rows without a price (count and names, UX-DR25); the Overview's tile prints the same total with „n von m Depots, ohne …“. The merge dialog's own sum (`merge_dialog.ex`) reads the same total. **Red first:** the world of board 02 (a USD security, one depot with a cost, one bought in EUR with no security amount and no rate): both tabs print the same result and percent, and the note names the depot; the control (a priceless delivery in the security's currency) keeps its figures; a security with no depot that has a cost prints the dash with the note; each printed figure equals the Ledger's | 2–3 |

**Lane V, the comparison in the chart and the table** (ADR-0046's
amendment of 2026-12-12; board 01; risk tier). Both surfaces at once:
„Vermögen“ and the section on „Bestände“.

| Story | Issue | What it does | Commits |
|---|---|---|---|
| V1 | #1527 (R-023), #1526 (R-022, the table) | **The benchmark's column per row.** `Performance.table_slices` takes the comparison's series, or a public slice function stands beside it, so that the row's TTWROR and the benchmark's return are chained by one rule. A row that ends before the benchmark's first close prints „—“; the first row a late benchmark reaches counts from its first close and says „ab <Datum>“ under the figure. `overlay_cell/2` reads the context's answer. **Red first:** board 01's two worlds: with the benchmark as the only holding every row reads the same figure in both columns (today `+10.0%` beside `+21.0%`); for a late benchmark the row before its first close prints no figure (today the portfolio's `+5.0%`) and the last row its own slice; yearly rows above 366 days by the same rule; on both surfaces. `performance_table_slices_test.exs` holds the rule, a LiveView test a printed cell | 2 |
| V2 | #1526 (R-022, the tooltip) | **The tooltip prints the benchmark's return.** An overlay's point carries the drawn level and the comparison's `cumulative_return`; the line reads the first, the tooltip the second, with „seit <Datum>“ for a late benchmark. The section's help text names the benchmark's first close where it is later than the period's start, in both languages. `portfolio_benchmark_live_test.exs`'s late-benchmark test gets a fixture in which the portfolio has moved before the benchmark's first quote. **Red first:** the tooltip's figure on the last day equals the card's and the API's `benchmark_return` (today `+15.5%` against `+10.0%`); a benchmark that covers the period names no date; the drawn line's points are unchanged, compared before and after | 1–2 |

**Lane G, a view deleted elsewhere.**

| Story | Issue | What it does | Commits |
|---|---|---|---|
| G1 | #1530 (R-026) | **„Vermögen“ degrades once, for every read.** `degrade_to_everything/1` restarts every view-scoped load (the overview with its allocation, the performance, the contribution, the bands, the positions), guarded against its own re-entry, and the five branches stop appending a load of their own. **Red first:** the view is deleted in a second session and the period switched: the header's total, securities and cash, the summary line of the second tab and the positions are Everything's (today the total stays the deleted view's), on both tabs, and the notice shows once. `wealth_positions_scope_test.exs` and `view_scope_test.exs` gain the totals | 1 |
| G2 | new (D-9) | **A dashboard whose address names a deleted view.** `DashboardLive` reads the views again in `handle_params` before it resolves the scope, so a vanished address scope falls to the dashboard's default, every widget reloads, the footers name what they read, and one notice says that the view no longer exists. A dashboard's own view and an item's own view keep the handling they have. **Red first:** a starter opened with `?scope=<view>`, the view deleted, the period switched: every footer names Everything and every figure is Everything's (today five footers name the deleted view and the figures are mixed), and the notice stands | 1–2 |

**Lane F, the merge preview's basis** (risk tier: a stated basis).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| F1 | #1523 (R-017) | **The sentence says what the read does**, in its three places (`@fifo_basis`, the contract entry, the `@moduledoc` of `merge_fifo.ex`): the realized-gains read converts at each close date or, where a sale closes a lot booked in another currency, reads the base-currency cash its bookings moved, and names which in `realized_base_source`. The two API pages (English and German) and the companion's tool description gain the pointer to that field. ADR-0015's note of 2026-10-31 gains a dated line naming the preview as a reader of the rule. **Red first:** the franc world of `closed_trade_currency_test.exs` on a duplicate security, kept in `merge_fifo_restatement_test.exs`: the preview's after-figure equals the trades read after the apply, the realized-gains row reads `settlement_legs`, and the basis names both paths (today it names one). No figure changes | 1 |

**Lane P, the parity pin** (R-048; the triage's step 3, last item).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| P1 | new (D-9) | **The gate.** `test/invariants/page_figures_have_a_twin_test.exs`, in the shape of `context_web_boundary_test.exs`: it parses every file under `lib/portfolixir_web/` and collects each call of `Decimal.add`, `sub`, `mult` and `div` with its enclosing function. A registry names every such function with its kind: `:figure`, `:geometry`, `:unit` or `:input`. A `:figure` row names its twin (the context function or API field that answers the same figure) and the test that holds the page against it, or says why no twin exists (a sum over what the page lists). Three tests: every function found is registered; every row still occurs; every pin's file exists and names the row. **Red first:** an unregistered `Decimal.add` in a scratch module under the web layer is refused, a row whose function is gone is refused, a row whose pin file is missing is refused (the attack cases stay in the test). The registry lands with the rows that have a pin or need none; P2 and P3 add the rest, and the gate is green only when they have | 1 |
| P2 | new (D-9) | **The period result has one owner.** `Performance.summarise/2` answers `result` (end − start − net flows, the quantity the contribution read calls `totals.result`), and the performance payload and the companion's tool carry it as a decimal string with its basis. The three copies in `key_figures.ex`, `performance_section.ex` and `dashboard_live.ex` read it. A contract entry; the API reference in both languages. **Red first:** the API's `result` equals the contribution read's `totals.result` for the same view and period, and each of the three surfaces prints it; the source test of P1 no longer finds the three subtractions | 2 |
| P3 | new (D-9) | **The missing pins**, about eleven after S3 and P2 took theirs: the contribution table's column sums, a month's income total, a booking's gross on its three surfaces, the two merge previews' totals and differences, the plan editor's category sum and the visible category value, the import correction's total per account, the settlement form's rate. Each pin is one world, one page, one API read and one equality, the period stated; pins share a world where they share a page. A pin that finds a difference files it by its severity and the row says so; the sprint does not fix what it finds here beyond an S1. One commit per group of pages | 3 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | **`DESIGN.md`**: the „Bestände“ tab's anatomy gains the row without a cost and its note, the Overview's tile its partial form; the performance section's table and tooltip as board 01 A. **The user documentation** in English and German: the securities page (no 1Y figure without a recent close; the averages on every range; the total with a depot left out), the performance chart (what the benchmark's column and tooltip state), the API reference (`result`; the sort's order for a security without the figure). **The release notes** name each figure a reader sees move (D-6). The lines of #1365 and #1366 the stories fixed are ticked, each named without a closing keyword | 2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **No trailing return without a recent close.** The tile, the list and
   the API's sort read one answer; S1's tests pin it.
2. **A moving average is drawn on every range** its history covers, and
   its last point is the grid's and the API's `sma_n`.
3. **A security's total is the Ledger's**, the same on both tabs, and a
   depot left out is named beside the figure.
4. **The figure beside a benchmark's name is its return**: per row in the
   table, since its first close in the tooltip, on both surfaces, each
   equal to what the comparison read answers.
5. **A deleted view leaves no figure behind**, on „Vermögen“ and on a
   dashboard opened on it.
6. **The merge preview's basis names both paths** of the realized-gains
   read, and the franc world is a permanent test.
7. **Every figure the web layer computes is registered**, with its twin
   and its pin or the reason it has none;
   `page_figures_have_a_twin_test.exs` passes with its three attack
   cases, and names how many functions it read.
8. **Every gate passes by registration.** The regressions the sprint
   introduced are counted apart, and none is an S1 at promotion.

### D-2: the order of the sprints (Sprint 39's D-2, with one line added)

- **Sprint 40, this one.** With it step 3 of the architecture triage is
  built, and #1539 is closed by hand at the close-out.
- **Then the pass that adds widgets** (idea I60 with ADR-0063, #1563;
  the Cash flow, Tax and Predictions starters; „Kennzahlen“'s overlap,
  #1579's ask 2; the sections' narrow forms, #1598; idea I66).
- **Added, recommended: then step 4 of the triage** (the seams written
  down and gated, #1540), before the first split of step 5. The triage's
  order of work puts the seams before the splits; nothing has scheduled
  them yet.

**To flip:** „erst die Nähte“ puts step 4 before the widgets.

### D-3: one PR, about 44 commits (recommended)

The count:
- **Build commits:** M 1–2, S 5–7, V 3–4, G 2–3, F 1, P 6 and D 2, so
  about 25.
- **The closing act:** about 0.7 per build commit, so about 17. Sprint
  39's took 24 for 31.
- **The close-out and the retrospective:** 2.

That makes **about 44**. It is over the rule's about 40 by Lane G's G2,
which this planning found and which would leave two answers to one case
if it waited (Why this cut).

**Shrink order** if the count passes 50 at the closing act (cut from the
top, and name the cut in the briefing):
1. P2 waits; the three copies keep the two pins they have and gain the
   third in P3.
2. G2 waits for the pass that adds widgets; its issue stays open.
3. S2 takes the smaller shape: the range's quotes read with a lookback
   of the largest window, averaged in the page, cut after. The
   amendment's point 2 then waits with it, and the briefing says so.

**Never cut** S1, S3, V1, V2, G1 or P1: each is the finding itself, or
the gate that keeps the class from returning.

### D-4: the order of the work, and the first slice (recommended)

1. M first.
2. Then V1 and V2, and beside them S1. At most two story agents run
   tests at once (Sprint 30's carry-forward 3).
3. Then S3 and S2, and beside them G1, G2 and F1.
4. Then P1, P2 and P3, when the figures the lanes move have moved: the
   registry is written once.
5. Then D1, the closing act and the close-out.

**The first slice is V1 with V2**: the „Wertentwicklung“ chart on
„Vermögen“ with a late benchmark, its tooltip and its table, before and
after, at 1200 and 390 px, DE locale, from a commit the required checks
have passed. The review seed holds no late benchmark; the session adds
one to `priv/demo/finding_surfaces_seed.exs` (and the two-depot world of
board 02 for S3), synthetic as the rest. The session posts the
screenshots on the PR and names them under „What you need to do“ **as a
look that asks nothing**. S3's two tabs follow the same way when S3 is
built. The work goes on, and promotion does not wait.

**What the session decides without asking**, each with its reason in the
PR body:
- a wording the boards do not carry; the boards' strings are the
  default;
- where „ab <Datum>“ stands in a narrow table's cell;
- the note's form when several depots are left out (count and names, as
  the existing note; more than three names as „und n weitere“);
- a registry row's kind where a function both states a figure and
  places it; the stricter kind holds.

Every story commit names the test it saw red first and the reason. A
story that adopts a rule lists every caller of the old one in its commit
body (the story workflow's seventh rule); S1, S3 and V1 each replace a
function others read. An edit to a file that holds `gettext` calls runs
the gettext check before its commit (D-8). No gate ships with a baseline
or an exemption.

### D-5: the closing act and the UAT (recommended)

**The lenses**, each with at most five findings (sprint workflow §3):
- **Per risk class (S with V and F; G; P):** a correctness hunter and an
  edge-case hunter. Their cases: a security with one close, with none,
  with a close today and nothing before; a benchmark with a single
  close, one that begins on the period's last day, two benchmarks of
  which one is late; a period of one day and one above 366 days; a
  security in three depots of which two have no cost; a view deleted
  while a load is in flight; a dashboard opened on a view that never
  existed.
- **A figure pass:** every figure the lanes S, V and G print is held
  against the API's answer for the same request, its period stated. For
  the figures no payload carries (the table's benchmark cell, the
  security's total) the pass recomputes from the payload's series and
  the Ledger's rows.
- **A design critic** against boards 01 and 02 and `DESIGN.md`, at 390,
  834 and 1200 px, in both fonts and both themes.
- **A gate lens for P1:** it tries to add a figure the gate does not
  see (a `Decimal` call behind an alias, a float sum, arithmetic in a
  template) and reports what passed.

**The UAT persona** walks the review seed at 390 and 1200 px, light and
dark:
- it opens a security whose quotes ended over a year ago and reads the
  Overview, the Chart tab and the list;
- it switches the chart from 1M to MAX with both averages on;
- it opens the security held in two depots and reads both tabs;
- it picks a late benchmark on „Vermögen“ and on „Bestände“, hovers the
  chart and opens the table;
- it deletes the active view in a second window and goes on working in
  the first, on „Vermögen“ and on a dashboard.

Its „before“ walk of `main` and every lens agent that runs the app do so
from a worktree of their own, and the session checks after each lens
that no server is left from it (D-8).

### D-6: the money semantics, and what moves for a reader (recommended)

**Nothing stored changes and there is no migration.** No booking, no
quote, no plan and no derived value is written differently. The stored
derived values need no new version: none of the reads the sprint changes
is stored.

**What a reader sees move**, each named in the release notes:
- a security without a close inside the window shows no 1M or 1Y return
  where it showed `0.0%`, and sorts last by that column, in the list and
  over the API;
- the chart's moving averages are drawn on every range;
- a security's unrealised total is the same on both tabs and names a
  depot it leaves out;
- the benchmark's column in the performance table shows the row's
  return, and the tooltip the benchmark's return since its first close;
- „Vermögen“ and a dashboard show Everything's figures, all of them,
  once their view is gone.

**The API and the MCP companion:**
- `GET /api/v1/securities?sort=performance_1m|performance_1y` orders a
  security without the figure last (a contract entry: behaviour);
- the performance read and its tool gain `result` (a contract entry:
  additive);
- `fifo_basis` and its contract entry are reworded; no field changes.

**The coverage rule** has one new agent-visible field, `result`, and the
screens already show it. No user-visible function is added.

**No surface says what to do.** `metrics_carry_no_verdict_test.exs`
keeps holding the payloads.

### D-7: the carry-forwards

- **Sprint 39's open items:** the older S3 and the dashboard bar's
  controls stay on #1358; no story here touches „Überblick“.
- **Sprint 39's process findings 1 to 3:** D-8.
- **Sprint 39's version check, declined:** `decimal` 3.2 (#1583), BMAD
  7.2.1, Playwright 1.66.0, Elixir 1.20 and OTP 28, PostgreSQL 18.8
  (unchecked then). M1 checks each again.
- **Step 3's tracker #1539** is closed by hand at the close-out, with
  the issues of both halves named.
- **Sprint 37's open decision** on #1362 is listed under „Not raised“.

### D-8: the process change this PR carries (recommended)

Sprint 39's retrospective named three changes. This PR writes them with
their reasons:

- the story workflow's tenth rule: an edit to a file that holds
  `gettext` calls runs `mix gettext.extract --check-up-to-date` before
  its commit, a docs-only edit too (finding 1);
- its eleventh: a rule keyed on a tile's own width is measured on the
  grid at its narrowest (834 px, and 1024 px beside the sidebar) as
  well as off it, and a rule stated for both narrow classes in both
  (finding 2);
- the sprint workflow's closing act: after each lens the session checks
  that no server is left from that lens's worktree, and stops one it
  finds by its process id (finding 3).

`workflow_docs_test.exs` pins the three and was seen red first.

**How this planning kept the first-slice rule:** nothing is left to ask.
The three choices a slice could have asked are on boards 01 and 02 with
their flips, and each „Heute“ on a board was run, not assumed.

### D-9: bookkeeping after the merge (the planning session)

- **#1597** is closed by hand: Sprint 39's M1 took `nimble_csv` 1.3.1
  and `phoenix` 1.8.18, and the advisories job is green on `91370f2`.
- **Three new issues**, thin pointers under #1539: the dashboards' form
  of R-026 (G2, an S2 the diff's code reaches); the parity gate with
  its registry and pins (P1, P3; R-048); the period result's one owner
  (P2).
- **#1523, #1525 to #1530** each get a comment naming this plan and its
  story. **#1526** names both V1 and V2.
- **#1539** gets a comment: Sprint 40 builds the second half.
- **The sprint PR's keywords close** #1523, #1525, #1526, #1527, #1528,
  #1529, #1530 and the three new issues. #1539 is closed by hand at the
  close-out.
