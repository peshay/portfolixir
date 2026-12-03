# Sprint 33 — the figures are right: one price, one day, one cost rule, and the money rules at the write

**Status: ADOPTED by the merge of the Sprint 33 planning PR.**
The merge is the signature (ADR-0026 step 1, as amended on 2026-10-08). It
signs the decisions below, five ADR amendments of 2026-12-03 that write down
decisions the owner already took with the audit's triages (ADR-0004,
ADR-0010, ADR-0027 with one sentence in ADR-0051, ADR-0049, ADR-0039), and
the I63 boards in
`design-language/mockups/ux-design-2026-12-03-sprint33-i63/`, which Sprint
34 builds. A fresh implementation session builds the sprint as **one sprint
PR** on the branch its environment assigns, or `agent/<provider>/sprint-33`.
Every lane is risk tier (ADR-0036): its own commit group, its own
verification pass, its own callout in the briefing.

## What you need to do

1. **Merge, to adopt the plan.** It answers your message of 2026-12-03
   („Wichtig, dass wir das Widget-Problem endlich lösen … Doku ordentlich
   machen für Menschen … es sei denn, es sind dringendere Issues da seit
   dem letzten Security- und Architecture-Review“) and your pick in the
   session the same day, **„Zahlen zuerst“**:
   - **Yes, there were more urgent issues.** Twelve S1 from the 2026-11
     audit are open, all still reproducible on `c9161b7` (verification
     basis below): three from the security review of 2026-11-11 (#1490 to
     #1492) and nine from the architecture review of 2026-11-24 (#1508 to
     #1516). Each is a figure that can be wrong with nothing on the screen
     saying so. Sprint 32's plan had already put them after the widgets
     once (its D-2).
   - **Sprint 33 fixes eight of the twelve**: the ones every read serves
     (the Wealth total against the walk, a booking dated ahead, a view's
     trade costs, two stored answers that go stale) and the three money
     rules at the write (a cross-currency transfer, the CSV number reader,
     the church-tax rate). The other four (two merge previews, the chart's
     cost line, the performance table's first row) are narrower and come
     in Sprint 35 (D-2).
   - **The widget problem is Sprint 34**, built from the boards on this PR
     (item 2), so its planning needs no second board round.
   - **The documentation for humans is Sprint 36** (D-3).
2. **Pick on the I63 boards** (`ux-design-2026-12-03-sprint33-i63/`, boards
   01 to 04): which content each widget shows at S, M and L, and how a
   row's tiles line up. *Silence adopts the recommendation*; a comment
   naming another option flips it. D-9 states the recommendation.
3. **Nothing else.** The money decisions this sprint builds on are already
   yours and signed: AD-1 (a), AD-2 (a) and AD-6 of the architecture
   triage, D-2 and D-3 of the security triage, all adopted by the merge of
   #1487 on 2026-11-24. The ADR amendments on this PR only write them into
   the records the triages name, so the implementation session builds
   against signed text (D-5).

**Not asked:** everything else; each decision names its flip phrase.
**Not raised:** the compact type on a real phone (Sprint 31's
carry-forward 1, still yours when a phone is at hand); the bridge's rounding
cent (Sprint 32's carry-forward 8, still yours: „Ergebnis schließt die
Brücke“).

**Verification basis:**

- **`main` on 2026-12-03** is at `c9161b7`. Since Sprint 32's close-out
  (#1564 merged 2026-11-26, #1565 the same day): the process PR #1571 (the
  fix lane, sprints of one theme, the gate list once per push), #1572 (a
  test fixture), and the fix-lane PR #1573 (the dashboard grid follows its
  width, ADR-0062's amendment of 2026-12-02), merged 2026-12-03.
- **The open-issue list of 2026-12-03:** 88 open. Among them the twelve S1
  of the audit (#1490 to #1492, #1508 to #1516); the S1 candidate #1484
  and its verbatim copy #1485 (filed ten seconds later; R-003's defect,
  which waits for the plan family, step 2); the audit's 32 open S2 (#1493 to
  #1507 from the security review, #1517 to #1533 from the architecture
  review); eight audit trackers (#1534 to #1541);
  #1567 (rename and delete a dashboard on a screen); #1563 (I60); the
  polish lists. Four Dependabot PRs are open: #1477 (Playwright 1.65.1 in
  `test/browser`), #1568 (`phoenix_live_view` 1.2.15), #1569 (the
  PostgreSQL image digest), #1570 (`lazy_html` 0.1.15).
- **Every S1 read again on `c9161b7`**, by a read-only agent on
  2026-12-03, each against today's code. Six were reproduced by scratch
  tests in a throwaway worktree (6 tests, 0 failures):
  - N-02: a cash transfer from a USD account to a EUR account with a
    settlement rate is accepted; the balances move +100 and −100 in two
    currencies (`ledger/transaction.ex:140`, `:197-205`);
  - N-03: `Imports.Decimals.parse_de/1` reads „1,234.56“ as 1.23456,
    „1.5“ as 15, „12.34“ as 1234 (`imports/decimals.ex:22-35`); the
    converter prompt still says a dot is „ALWAYS read as“ a thousands
    separator (`mcp-server/src/prompts.ts:191`);
  - N-04: with a liable profile at 0.09, an explicit rate of 0 is stored as
    0.0900, and 0 with 72 church tax withheld is accepted
    (`tax/statement_snapshot.ex:203-210`, `tax.ex:674`);
  - N-05, N-06 (the S2 of the security batch's ledger lane) and R-010 (the
    table's first row: start 10,000, flows 10,000, end 10,100 for a window
    that opens on a deposit of 10,000).

  The other S1 (R-001, R-002, R-004 to R-009) were read: the code that
  makes each is unchanged since the audit's re-run on `a1e54b18`. **One
  moved:** R-010's code now lives in
  `dashboard/widgets/performance_section.ex:708` and has three callers, so
  the dashboard's performance widget shows it too (Sprint 32 moved it).
- **No ADR amendment for these findings existed on `c9161b7`**; the five
  on this PR are new.

## State of play, in five lines

1. **Sprint 32 and a fix-lane PR are on `main`**: Apple's sizes, the
   others make room, Wealth's four tabs as starters, the periods, the grid
   by the dashboard's width.
2. **You looked at the widgets again on 2026-12-02 and 2026-12-03**: the
   content is „zusammen gebröselt“; I63 says what to do about it.
3. **The 2026-11 audit is triaged and adopted** (#1487); its held rows are
   fixed (#1488, #1489); its twelve S1 are open.
4. **The figures on Wealth disagree with each other for some bookings**:
   the total and the walk price a position by two rules (R-001) and count a
   booking dated ahead differently (R-002).
5. **The user documentation is one 60,000-word page per language**, plus
   the README and the features page; I36, I37 and I52 are triaged.

## Why this cut

- **One theme: the figures every read serves, and the rules every write
  must hold.** Step 1 of the architecture triage (one owner per figure in
  the domain) and the three S1 of the security triage's Batch 1, ledger
  lane. They share nothing in code but everything in purpose, and both are
  risk tier.
- **Eight S1, not twelve.** All twelve with their tests come to about 66
  build commits and 72 with the closing act (the agent's estimate, D-4),
  near twice a sprint's 40. The four left out (R-005, R-006, R-009, R-010)
  are the narrowest: a merge preview is read only when a merge is prepared,
  and the chart's cost line and the table's first row stand on one page
  beside the right figure. They must also come after R-002's cut, which
  their folds have to use (ADR-0050 invariant 12). Sprint 35 takes them.
- **Left out, and why** (each flips by naming it): N-03's preview amounts,
  a layout change that needs a board (Sprint 35, with the merge previews'
  form); the S2 of the ledger lane (N-05, N-06, N-22; Sprint 35); R-035's
  pins (Sprint 35, with the folds they pin); the plan family (#1484, R-003,
  AD-3; step 2); #1567 (Sprint 34, the dashboard pass); the widget polish
  lines of Sprint 32's carry-forward 7 (Sprint 34).

## Lanes (one PR: M, L, D)

**Lane M, maintenance (first).**

| Story | Source | What it does | Commits |
|---|---|---|---|
| M0 | the advisories gate, red since 2026-12-03 | **first commit of the sprint:** `cross-spawn` above 7.0.6 in `mcp-server`'s lockfile (GHSA-ghv9-86vm-4v8m, critical), which turned `npm audit --audit-level=high --prefix mcp-server` red on every branch with nobody pushing (seen on this planning PR's CI); the gate's exit read directly before and after | 1 |
| M1 | standing rule; #1477, #1568, #1569, #1570 | the version check: Hex (`phoenix_live_view` 1.2.15, `lazy_html` 0.1.15), npm (Playwright 1.65.1 in `test/browser`), the PostgreSQL image digest, Elixir/OTP, BMAD core and the external modules; each bump its own commit, what is declined with its reason in the retrospective; the Dependabot PRs closed by hand as superseded where the bump landed here | 1–3 |

**Lane L, money rules at the write** (the security triage of 2026-11-11,
Batch 1, Lane L's S1; D-2 and D-3 of that triage, adopted by #1487; risk
tier).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| L1 | #1490 (N-02) | **a cash transfer across two currencies is refused**: in the pure validator that create, update and the importers share (`Ledger.Transaction`), a field error on the source account when the two accounts' currencies differ, with no settlement-rate escape; trades keep ADR-0015's escape. A **read-only check „transfers across two currencies“** in the ledger checks' pattern (domain report, API read, MCP tool, the `?dq=` filter and the Overview's data-quality count), so a stored row is found and corrected by you, never rewritten. Red first: the USD to EUR transfer of the verification run; the importer's case; the check over a stored row. Contract entry, docs (English and German), release note | 4–5 |
| L2 | #1491 (N-03) | **the CSV reader refuses a number that is not German notation**: a cell matches `-?(\d{1,3}(\.\d{3})+|\d+)(,\d+)?` or is the existing row error `invalid_decimal` naming the cell; the converter prompt and its pin say „is refused“ instead of „is read as“. Red first: the three cells of the verification run as row errors, and every PP CSV fixture (159 number cells) still read as before. The release note says that a file which imported before may now show row errors, which is the point (D-3). The cell valid in both notations („1.500“) stays as D-3 names it; the preview amounts that answer it are Sprint 35's | 3–4 |
| L3 | #1492 (N-04) | **an explicit church-tax rate of 0 is kept**: „supplied“ decided from the caller's attributes at both sites, not from the changeset's changes; the refusal of withheld church tax at a rate of 0 then fires. Red first: the two cases of the verification run. Contract entry and release note | 2–3 |

**Lane D, one owner per figure in the domain** (the architecture triage of
2026-11-24, step 1, tracker #1537; AD-1 (a), AD-2 (a), AD-6, adopted by
#1487; the ADR amendments of 2026-12-03 on this PR; risk tier throughout).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| D1 | #1513 (R-007) | **the policy findings keyed under every basis the valuation reads** (ADR-0049's amendment of 2026-12-03): the global basis with the rules counter. Red first: a trade in a second portfolio and a rate write each leave the served finding equal to its rebuild | 2 |
| D2 | #1514 (R-008) | **an exchange-rate write reaches a walk that converts in a booking's own currency** (ADR-0039's amendment of 2026-12-03): the third set in `BlastRadius.for_exchange_rate/0`, its doc corrected, the widening gate reads the arity-0 resolver. Red first: the radius test's booking case (served 800 against rebuilt 500 today) | 2 |
| D3 | #1510 (R-004) | **a view's trade costs by its shares** (ADR-0027's amendment of 2026-12-03, ADR-0051 §1's sentence): `trade_cost_in_scope?` asks whether the trade's quantity leg is in the view; the contribution's costs follow the same rule; `Costs.paid/4` unchanged (ADR-0046). Red first: the audit's runs A, B and C as tests with exact `Decimal` expectations, and a pin that the positions' costs sum to the walk's trade costs. `performance_view_analysis` 5 → 6 and `performance_view_contribution` 7 → 8; release note | 4 |
| D4 | #1509 (R-002), with R-093 | **a booking counts from its date** (ADR-0004's amendment of 2026-12-03): one „counts as of“ cut in the Ledger, `Clock.today/0` by default, seeded from `filter_up_to/2`, called by the cash balances, the positions, the holdings, the held set (its SQL too), the FIFO match, the cost lots, the trade-price fallback and the tax staleness count (R-093); the check „bookings dated after today“ with API, MCP and the data-quality count. Red first: a new `dated_ahead_test.exs` that pins the valuation's `total_with_cash` equal to the walk's `end_value` for a deposit and for a buy dated ahead; the tax count; the check. `policy_findings` version moved; contract entry; the release note names the `TZ` consequence | 6–7 |
| D5 | #1508 (R-001), with R-138 | **one price on a day** (ADR-0010's amendment of 2026-12-03): one function takes the observations dated up to D (a close above 0, a priced buy or sell, a priced delivery) and lets the newest win, a close winning on the same day, with „whose bookings“ as an argument (the whole instance for the valuation, the walked portfolio for the walk); the valuation reads it for today, the walk for each day; `Ledger.latest_trade_prices/1` removed; the basis sentences in the performance and contribution payloads corrected. Red first: shape (a), a buy after the last close, and shape (b), a priced delivery with no close, each with the Wealth total equal to the walk's end value; the walk's existing `trade_price_basis_test.exs` unchanged and green, which proves its history does not move. `policy_findings` version moved; contract entry; release note | 7–8 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **For the same bookings, the Wealth total equals the walk's end value**,
   pinned for a buy after the last close, a priced delivery without a close,
   a deposit dated ahead and a buy dated ahead (D4, D5).
2. **A booking dated after today counts from its date on every current
   read**, and one read names every such booking, over the API, MCP and on
   the screen.
3. **A view-bound snapshot comparison takes out a fee exactly when it
   lowered the view's return**, and the positions' costs sum to the walk's
   trade costs.
4. **No stored answer outlives a write that moves its input**: the policy
   findings after a trade elsewhere or a rate write, the walk after a rate
   write in a booking's own currency.
5. **A transfer across two currencies, a CSV number in another notation and
   a stated church-tax rate of 0 can no longer land as a wrong figure**;
   what is already stored is listed, never rewritten.
6. **Every gate by registration; the regressions the sprint introduced
   counted apart, none an S1 at promotion**; every served figure that
   moves is named in the PR body and the release notes, with its
   computation version where one is registered.

### D-2: Sprint 34 the widgets, Sprint 35 the rest of the S1 (recommended)

Sprint 34 builds I63 from this PR's boards, with #1567 (rename and delete a
dashboard on a screen, boarded on Sprint 34's planning PR) and the widget
polish lines of Sprint 32's carry-forward 7. Sprint 35 takes the four S1
left (R-005, R-006 with the merge previews' form; R-009, R-010, which ride
R-002's cut), N-03's preview amounts, the ledger lane's S2 (N-05, N-06,
N-22) and R-035's pins: the triage's step 3 for the previews and pages,
about 25 to 30 commits with its boards. *Why widgets before the last four:*
you asked for the widgets twice, and the four left are the narrowest S1.
*Why not later still:* they are S1. **To flip:** „erst alle S1“ (Sprint 34
becomes the S1 remainder, the widgets Sprint 35).

### D-3: the documentation for humans is Sprint 36 (recommended)

Your second priority, after the S1 remainder by your own rule („es sei
denn, es sind dringendere Issues da“). Its planning PR works it out with a
board: the features grouped with one screenshot each on the site and in
the README (I36, with your intake of 2026-11-18), the screenshots in the
reader's theme (I37), the product documentation cut from one 60,000-word
page per language into pages a person reads in a sitting, and perhaps the
prompt walkthrough (I52). It comes after the widgets on purpose: its
screenshots then show the screens as they stay. **To flip:** „Doku vor den
restlichen S1“ (Sprint 35 and 36 swap).

### D-4: one PR, about 45 commits (recommended)

Build commits: M 1–3, L 9–12, D 21–23, so about 33. The closing act on
domain fixes without a new surface: about 0.3 per build commit (Sprint 32
measured 0.7 on new surfaces and 1.8 on moved code; these fixes move no
screen), so about 10. The close-out and the retrospective: 2. **About 45**,
a little above the theme's 40; no stack. **Shrink order** if the count
passes 50 at the closing act (cut from the top, name the cut in the
briefing): M's declined bumps wait; D5 shrinks to the valuation's side
(the walk keeps its own copy of the rule, the shared function and R-138
follow in Sprint 35); nothing else. **Never cut** L1, L2's reader, L3, D1,
D2, D3 or D4. **To flip:** „alle zwölf S1 jetzt“ (Sprint 35's four join
as a second stacked PR, about 75 in all).

### D-5: the ADR texts are signed with the plan, not with the fix (recommended)

The triages say the amendments „land with the fix“; the sprint workflow
says semantics-changing risk-tier work needs its ADR signed before the
sprint (Risk-tier attention, point 4). The decisions are signed (#1487), so
this PR writes the texts: ADR-0004 (a booking counts from its date),
ADR-0010 (one price on a day), ADR-0027 with ADR-0051 §1 (a view's trade
costs), ADR-0049 (the findings' basis), ADR-0039 (the rate radius). *Why:*
the implementation session then builds against signed text, a fresh
session finds the rule where the code will point to it, and about five
commits leave the sprint. A story that finds the text wrong stops and says
so on the PR; it does not change the text in code (AGENTS.md, „Do not
silently change architecture decisions“).

### D-6: every moved figure is announced (recommended)

D3, D4 and D5 move served figures (the view comparison's costs and
pre-cost return; balances, holdings and the Wealth total for bookings
dated ahead; the valuation for positions traded after their last close and
for priced deliveries without a close). Each moves the computation version
of every registered analytic that reads it, gets a contract entry with the
fields it changes, and a line in the calendar release's notes that names
the figure and why. L1, L2 and L3 refuse writes that were accepted: each
gets a contract entry and a release note line, L2's saying that a file
which imported before may now show row errors. *Why:* the agent caches and
compares figures; a figure that moves without a version and a note looks
like a regression (ADR-0039; ADR-0044 §8).

### D-7: the order of the work (recommended)

M first. Then L and D beside each other, at most two story agents running
tests at once (Sprint 30's carry-forward 3). L in the order L1, L2, L3. D
in the order D1, D2, D3, D4, D5: D3 before D5 because both change
`performance.ex` and the diffs stay readable; **D4 before D5** because the
price on a day must not take a trade dated after the day. D1, D4 and D5
each move `policy_findings`' version in their own commit group, so each
group stays revertable alone. The closing act after both lanes, then the
close-out. Every story commit names the test it saw red first and the
reason (Sprint 32's carry-forward 5); the orchestrator runs `mix
gettext.extract --check-up-to-date` after combining any two streams
(carry-forward 3); no gate ships with a baseline or an exemption.

### D-8: the closing act and the UAT (recommended)

Per lane: a correctness hunter and an edge-case hunter, each with exact
`Decimal` expectations in its reproductions, and a **dedicated verification
pass on the invariant at stake** (L: no write lands a wrong amount; D: the
valuation and the walk agree, and every derived value equals its rebuild).
No design critic: the only visible changes are two data-quality counts and
their lists, which follow an existing pattern and get before and after
screenshots. The UAT persona walks the review seed with a booking dated
ahead, a buy after the last close and a priced delivery, at 1200 px and
393 px (Sprint 32's carry-forward 6), and reads the Wealth total, the walk's
end value, the API and MCP figures side by side.

### D-9: I63, the content per size and a row's lines (your pick on boards 01 to 04; recommended)

Drawn on 2026-12-03 from the running app on the synthetic review seed
(`c9161b7`) and against the old Overview of the Sprint 30 UAT; the
README beside the boards has the full table.

- **What drawing it found** (board 01): the old strip was aligned because
  every cell filled the same three parts (label, figure, line) on three
  shared lines. Today only the title shares a line: two S tiles show a
  figure, two a list; the footers stand at three heights; under an L the
  body ends wherever its content ends (176 px empty under „Allokation und
  Drift“); and what a tile draws depends on the width, not its size.
- **Recommended, A: one content table per size** (board 02). Every kind
  fills named slots: the title line, the figure, its line, the companions
  (at S the course in miniature), the course or list, the footer. S is a
  figure, one line, the miniature course or one companion and one link,
  **at every width**; M adds the companions or a list of three; L adds the
  course or a list; XL a larger one. Four kinds gain an M (Datenqualität,
  Fällig, Abseits des Ziels, Tops und Flops), Snapshots M gains three
  companions, no size is removed. The template „Überblick“ starts with
  Gesamtwert M beside Datenqualität S and Abseits des Ziels S, with no
  empty cell; your stored copy is not migrated (the gallery gives a new
  one).
- **Recommended, A: a row's tiles share their lines** (board 03): each 7rem
  grid row carries the tracks title, figure, line and companions, and a
  tile is a CSS subgrid over the rows it spans, so tiles that start on one
  row share their title, figure and line, and tiles that end on one row
  share their footer, also when a title wraps on the narrower grid. *Why
  not B (fixed offsets per tile):* it holds only while every slot keeps its
  planned height; at 760 px one wrapped title breaks the row (board 03 ③).
  „Zeile“ stays as it is; on a phone each tile places its own slots in the
  same order.
- **Left out, never cut** (board 05): a part or a companion that does not
  fit drops whole, a table drops a column; a name may end in „…“, a figure,
  a title or a link never. The browser walk measures it at 1200, 834, 760
  and 393 px, in Inter and DejaVu Sans: equal lines (±1 px) across a row,
  no cut end, every slot whole or gone.
- **Board 04** shows „Überblick“ and „Rücksetzer“ today and as
  recommended, at the desk and at 390 px.

Sprint 34's planning PR writes ADR-0062's amendment from your pick (it
generalises the amendment of 2026-12-02, point 5, to every width) and
estimates about 8 to 10 test-first stories with #1567. **To flip:**
„feste Abstände“ (B), „kein Verlauf in S“, „Überblick-Kopie umstellen“
(migrate your stored copy), or a comment on any row of the content table.

### D-10: Sprint 32's carry-forwards

1 (the compact type on a phone): yours, unchanged. 2 (#1567): Sprint 34,
boarded on its planning PR beside I63. 3 (gettext after every
integration) and 5 (test-first evidence): D-7. 4 (an early merge of a
stacked PR): this sprint does not stack. 6 (the persona's widths): D-8.
7 (the recorded S3s): Sprint 34. 8 (the bridge's cent): yours, unchanged.
9 (the audit's step 1 as Sprint 33): this plan; #1484 and #1485 stay with
step 2. 10 (the next widget pass: Cashflow, Steuer, Prognosen, I60):
after Sprint 36, unless you name it earlier. 11 (the closing act's
estimate): D-4.

### D-11: bookkeeping after the merge (the planning session)

- **#1485** closed by hand as a duplicate of #1484, with the link.
- **#1534 and #1537** get a comment naming this plan as the sprint that
  builds their S1 (and, for #1534, that N-05, N-06, N-22 and N-03's
  preview amounts are Sprint 35's).
- The idea rows: I38 and I40 `planned` (step 1 and Batch 1's S1, this
  sprint), I63 `planned` (Sprint 34, the boards on this PR); on this PR.
- No new issue: every story has its issue.
