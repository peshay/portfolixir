# Sprint 35 — what a preview or a page shows is what the ledger books

**Status: ADOPTED by the merge of the Sprint 35 planning PR.**
The merge is the signature (ADR-0026 step 1, as amended on 2026-10-08). It
signs the decisions below, two dated notes that change no decision
(ADR-0028 §3 for R-009; ADR-0050, "what invariants 9 and 12 ask of the
account merges' previews", for R-005, R-006 and R-016), and board 01 of
`design-language/mockups/ux-design-2026-12-04-sprint35/`. A fresh
implementation session builds the sprint as **one sprint PR** on the
branch its environment assigns, or `agent/<provider>/sprint-35`. Lanes P,
L and F1 are risk tier (ADR-0036): each gets its own commit group, its own
verification pass and its own callout in the briefing.

## What you need to do

1. **Merge, to adopt the plan.** It follows the D-2 of Sprint 33 and of
   Sprint 34: Sprint 35 takes the audit's last four S1, Sprint 36 the
   documentation for humans.
   - **The four S1:** #1511, #1512, #1515 and #1516.
   - **Also in this sprint:** the import preview's amounts (N-03), the S2
     of the ledger lane (#1493, #1494, #1495), #1577, and the pins of
     R-035.
   - **Nothing more urgent has come up.** No S1 has been filed since the
     audit's, and `main` is green. Every finding was read again on
     today's `main`, and each still stands (verification basis below).
2. **Pick on board 01**
   (`ux-design-2026-12-04-sprint35/01-vorschau-betraege--light.png`): how
   the import preview shows the amounts the confirm books.
   - *Silence adopts A.* The chips „Anzahl nach Art“ become a table „Was
     die Bestätigung bucht“: per kind and currency, the count, the sum and
     the largest single amount. Each cash account's mapping row also says
     by how much its balance moves.
   - „Beträge nur an den Chips“ flips it to B.
3. **Optional: AD-3 of the architecture triage** (what a plan sums to when
   a parent category is blank). It is the one decision of the audit still
   unanswered, and the plan family waits for it (step 2: #1484, R-003,
   R-014, R-057). It does not block this sprint, and nothing comes due
   before Sprint 37 (D-2).
   - *Recommended: (a).* A blank parent counts with the sum of its
     children's targets, on every surface.
   - „AD-3 (a)“ or „AD-3 (b)“ answers it, here or later. Silence leaves it
     open.

**Not raised:**
- The compact type on a real phone (Sprint 31's carry-forward 1). It is
  still yours when a phone is at hand.
- The bridge's rounding cent (Sprint 32's carry-forward 8). It is still
  yours: „Ergebnis schließt die Brücke“.
- BMAD 7. Your silence kept 6.12.4 in Sprint 34. M1 reports it again, and
  „BMAD 7 nehmen“ still makes it M1's last commit.

**Verification basis:**

- **`main` on 2026-12-04** is at `3b5beca`, Sprint 34's close-out (#1580,
  rebase-merged 2026-12-04). The calendar release `2026.12.3` was made the
  same day.
  - Every CI job on that commit passed: pre-commit, test, quality,
    advisories, browser, build, compose-smoke, migration-roundtrip and
    human-accountability.
  - No PR is open, including no Dependabot PR.
- **The open-issue list of 2026-12-04:** 79 open.
  - The S1 among them are the audit's four (#1511 R-005, #1512 R-006,
    #1515 R-009, #1516 R-010) and the candidate #1484. The candidate waits
    for AD-3.
  - The newest issue is #1579, filed by Sprint 34's bookkeeping.
- **Every finding of this plan was read again on `3b5beca`**, by a
  read-only agent on 2026-12-04, against today's code. It reproduced three
  with scratch tests in a throwaway worktree, since removed:
  - **R-005:** after a transfer from a third depot, the holdings read gives
    a cost basis of 400 where the preview gives 0, before and after.
  - **R-006:** after a 2:1 split, a collapsed sale takes the holding from
    12 to 6, while the preview's `quantity_change` says −3.
  - **R-010:** a window that opens on a deposit of 10,000 gives a first
    row with start 10,000 and flows 10,000. The opening-value card says 0.
  - **The rest were read**, and the code that makes each is in place:
    - R-009: `cost_basis_series` in `securities_live.ex`, with its
      catch-all;
    - R-016: `cash_merge.ex`'s own `flow_changes`;
    - R-035: no test compares either pair;
    - N-05: `StatedCash.applies?`;
    - N-06: `Catalog.set_asset_class`'s `update_all`;
    - N-22: the discard has no `disabled`;
    - #1577: the summary's `money_currency/1`.
- **Sprint 33's „counts as of“ cut landed** (`Ledger.counts_as_of/2`), and
  the holdings reads apply it. `Ledger.position_costs/1` does not cut, so
  the two account merges and the chart fold bookings dated after today
  that the holdings read leaves out. That is a second gap under invariant
  12, which P1, P2 and F1 close with the same function (D-6).
  R-010 does not depend on the cut, because the walk already stops at
  today. The earlier plans' „ride R-002's cut“ holds for R-009 alone.
- **No registered computation version moves.** None of these figures is in
  `Derived.Registry`. F2 keeps the table's slices out of the payload, so
  `performance_analysis` and `performance_view_analysis` stay at 6.

## State of play, in five lines

1. **Sprint 34 is on `main`**: the widgets line up, one content per size,
   and a dashboard is renamed and deleted on the screen.
2. **The domain answers each figure once since Sprint 33**: one price on a
   day, a booking counts from its date, a view's trade costs by its shares.
3. **Four places still fold their own figure beside the domain's**: two
   merge previews, the chart's cost line and the performance table's first
   row. Each stands beside the right figure with no note.
4. **The import preview counts but shows no amount**, so a cell read at a
   thousand times its value lands unseen.
5. **Three write rules of the money lane** still hold on one path and not
   on its neighbour (N-05, N-06, N-22).

## Why this cut

- **One theme: a figure shown before or beside a write is the figure the
  ledger books.** Step 3 of the architecture triage (the previews and the
  pages) for its four S1, the import preview's amounts, and the S2 that
  Batch 1 of the security triage left in its ledger lane. All of it is
  money, and most of it is risk tier.
- **About 45 commits** (D-3), Sprint 33's and 34's planned size, with no
  stack.
- **Rides because it shares code:** R-016 (#1522) changes the same cash
  merge function as R-006, through `MergeFigures`, the module the fix
  creates.
- **Left out, and why** (each flips by naming it):
  - **R-017 (#1523):** a sentence in the security merge's basis, in
    another module. It goes with the second half of step 3.
  - **N-29 (#1506):** the fees and taxes a merge drops. It belongs to
    Batch 3, Lane M of the security triage, after that batch's lock-order
    lane, and it needs ADR-0050 §5's amendment (the triage's D-6), which
    is not written yet.
  - **The second half of step 3:** the S2 on pages (R-021 to R-026) and
    the parity pin for page figures (R-048). That is about seven
    agent-days, and three of them need boards.
  - **The plan family:** #1484, R-003, R-014, R-057 and R-012 to R-015. It
    waits for AD-3 (item 3).
  - **#1579:** the widgets' fuller L and XL contents, for the next widget
    pass (D-2).

## Lanes (one PR: M, P, L, F, then the docs)

**Lane M, maintenance (first; risk tier for its bumps, ADR-0036).**

| Story | Source | What it does | Commits |
|---|---|---|---|
| M1 | the standing rule; Sprint 34's retrospective | **The version check**: Hex, npm, Elixir/OTP, the PostgreSQL image, BMAD core and the external modules. **`decimal` 3.2** lands here in a commit of its own, with its changelog read. Sprint 34 declined it as „a minor of the money type belongs to a sprint that moves money“, and this sprint is that sprint. Its verification pass is the whole suite's exact `Decimal` expectations. BMAD 7 only on „BMAD 7 nehmen“. Each bump is its own commit, and what is declined goes into the retrospective with its reason | 1–3 |

**Lane P, the previews state what the apply does** (architecture triage
step 3, the merge-preview half; the security triage's N-03; risk tier;
ADR-0050's note of 2026-12-04 on this PR).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| P1 | #1511 (R-005) | **One Ledger function for the merge's position figures.** It folds every booking of the affected securities in the portfolio (every depot, through the portfolio's splits), cut at today by `counts_as_of`, and answers the per-depot cost, average cost, realized result and quantity. The depot merge's before and after call it instead of handing `position_costs/1` the two depots' rows (`depot_merge.ex:405-416`, `:483`, `:622`). The plan digest covers the rows it reads (`:883`). `position_costs/1`'s `@doc` is corrected for a transfer. **Red first:** the third-depot transfer as a context test (preview cost 0 against the holdings read's 400 today); invariant 12 at the API for that shape and for a booking dated ahead; a digest that answers `plan_changed` after an edit to the third depot's row. Contract entry for `GET /securities_accounts/:id/merge_preview` and its tool | 4 |
| P2 | #1512 (R-006), #1522 (R-016) | **The cash merge folds through `MergeFigures`.** The depot merge's `third_depot_lines` (`depot_merge.ex:630-700`) moves into `MergeFigures` on P1's function, and both merges call it. The cash merge's `positions/1` (`cash_merge.ex:802-818`) goes away. Its `flow_changes` (`:706-746`) calls `MergeFigures.collapse_flow_effects`, as the other two merges do, with a `cash_transfer` clause. The cash shape in `merge_json.ex` gains `view_id`. **Red first:** a collapsed sale after a 2:1 split (−3 today against the holding's −6); the audit's two view-boundary runs (880 to 440 and 200 to 100, with `flow_changes` empty today). Contract entry | 3–4 |
| P3 | N-03 (triage D-3; #1491's second half) | **The import preview shows what the confirm books**, as board 01 A draws it. The dry run returns, besides each row's outcome, the projection's cash of the rows it would write (`Applier`, `simulated_row`). `count_row` adds per kind and currency the sum and the largest single amount, and per resolved cash account the net cash. „Anzahl nach Art“ becomes the table „Was die Bestätigung bucht“, and each cash mapping row gains „Saldo bewegt sich um …“. Both dim with the recount, and privacy mode masks them. The done page is unchanged. **Red first:** a LiveView test on a synthetic CSV with a „1.500.000,00“ deposit asserting the table's rows and the account's line; a pin that the preview's sums equal the ledger's cash moved by the confirm, per account and currency; the browser walk at 1200 and 390 px in both fonts with a long account name and a 13-digit amount (Sprint 34's process finding 1). `DESIGN.md` takes the table's anatomy | 4 |

**Lane L, the money lane's last write rules** (security triage Batch 1,
Lane L's S2; #1577 from Sprint 33's UAT; risk tier for L1 and L2).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| L1 | #1493 (N-05) | **The stated-cash rule scoped by the three currencies.** `StatedCash.applies?` (`ledger/stated_cash.ex:88-92`) asks whether the trade, its cash account and its security share one currency, not whether a settlement amount was sent. `validate` and `report/0` use the same test, so the cash-mismatch check (`?dq=cash_mismatch`) lists rows stored before the fix. **Red first:** an update over the API that sets a settlement amount on a same-currency trade and passes today; the check over such a stored row. Contract entry and release note | 3 |
| L2 | #1494 (N-06) | **A security moves only onto a class.** `Classifications.reclassify_securities` refuses a target category that is not an asset class, with a named error, and the classifications page says it as a sentence under the move. `Catalog.set_asset_class` checks the codes before its `update_all`. A read-only check, „securities with an asset class outside the set“, follows Sprint 33's L1 pattern (domain report, API read, MCP tool, `?dq=` filter, the data-quality count). **Red first:** the move onto a group node; the setter with a group key; the check over a stored row. The page test asserts the sentence and where the focus stands (Sprint 34's process finding 2). Contract entry | 3–4 |
| L3 | #1495 (N-22) | **„Verwerfen“ waits for a running import.** The button is disabled while `applying`, and `handle_event("reset")` is ignored then. **Red first:** a LiveView test that presses discard during a held apply and finds the done page with its counts | 1–2 |
| L4 | #1577 | **The Transactions summary never adds two currencies.** A stored transfer across two currencies is left out of the per-currency sums. The line says how many were left out and links to `?dq=cross_currency_transfer`, where each is corrected (Sprint 33's L1: listed, never rewritten). **Red first:** the UAT's 600 EUR and 475 CHF row; before and after screenshots on the PR | 2 |

**Lane F, the pages show the context's figure** (architecture triage step
3, the pages half; F1 risk tier; ADR-0028's note of 2026-12-04 on this PR).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| F1 | #1515 (R-009) | **The chart's cost-basis line from the Ledger's fold.** The Ledger answers a dated series of the security's average cost from its moving-average fold, over every depot the Holdings tab sums and every kind the fold names (deliveries included), cut at today. The page keeps only the display's rebasing (`display_basis_point`). `cost_basis_series` and its catch-all (`securities_live.ex:4221-4358`) go away. **Red first:** a security with a priced delivery and one held in two depots, asserting the line's last point equal to the Holdings tab's average cost to the cent (the line differs today) | 3–4 |
| F2 | #1516 (R-010) | **The table's first row starts where the summary starts.** `table_summary/2` takes the walk's `start_value` and opens the first slice with it, at all three callers (`portfolio_live.ex:2323`, `performance_section.ex:834` and `:866`). The rule moves into `Performance` as a function, not a payload field, so no computation version moves. **Red first:** the window that opens on a deposit of 10,000 (start 0, flows 10,000); `performance_table_summary_test.exs`'s ambiguous assertion at `:52` made exact | 2 |
| F3 | R-035 (S3, pins) | **The Ledger's twin rules held together.** (a) The cash a trade books: `SettlementGuard.booked_cash` against the projection's `buy_cost` and `sell_proceeds`, over the kinds, fees, taxes and a settlement amount. (b) FIFO consumption: `Ledger.sell_consumption_preview` against the lots `TradeMatcher` consumes once the sale is booked, after a split and on an over-sell. Both are properties in `ledger_property_test.exs`. A pin cannot fail first, so each commit names the mutation it was seen red against (Story Workflow step 3) | 2 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | **The product documentation** in English and German says what the import preview's table and account line show, that the merge previews fold every depot, and that a stored transfer across two currencies is left out of the history's sums. `docs/integration/api-and-mcp.md` names the changed merge-preview fields and the new check. **The release note** names every served figure that moves (D-6) | 1–2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **A merge preview equals the reads after the apply** (ADR-0050 §16
   invariant 12). This is pinned for shares that arrived from a third
   depot, for a position change after a split, and for a booking dated
   ahead. The cash merge lists a flow across a view's boundary by the same
   rule as the other two merges (invariant 9).
2. **A page shows the context's figure.** The chart's cost-basis line ends
   at the Holdings tab's average cost for a delivery and for two depots.
   The performance table's first row starts at the opening-value card.
3. **The import preview shows what the confirm books**, per kind and
   currency and per cash account. Its sums equal the ledger's cash moved
   by the confirm.
4. **Three write rules hold on every path:**
   - no write passes the stated-cash rule;
   - no move stores a group's key as an asset class;
   - no discard lifts a running import's guard.
   What is already stored is listed, never rewritten.
5. **No sum on the history adds two currencies.**
6. **The Ledger's twin rules are pinned to each other**, and each pin was
   seen failing against a mutation.
7. **Every gate passes by registration.** The regressions the sprint
   introduced are counted apart, and none is an S1 at promotion. Every
   served figure that moves is named in the PR body and the release notes.
   The first slice is shown running before the closing act (D-4).

### D-2: after this sprint (recommended)

- **Sprint 36:** the documentation for humans, as Sprint 33's D-3 placed
  it. It is planned in `sprint-plan-2026-12-04-sprint36.md`, which this
  PR carries with its boards (`ux-design-2026-12-04-sprint36-docs/`), on
  the owner's word of 2026-12-04 („Sollen wir uns auch mal der Doku
  widmen … Weil das ist menschen unbenutzbar“). Its session starts after
  this sprint's PR has merged, because this sprint's D1 writes into the
  handbook that Sprint 36 cuts into pages.
- **Sprint 37:** the plan family (step 2) if AD-3 is answered by then
  (item 3). Otherwise the second half of step 3 (the page S2 with their
  three boards, R-048's parity pin, R-017).
- **The next widget pass** (#1579, Cashflow, Steuer, Prognosen, I60) comes
  after those, unless you name it earlier.

**To flip:** „erst die Doku“ (Sprint 35 and 36 swap), or „Widgets vor dem
Planbereich“.

### D-3: one PR, about 45 commits (recommended)

The count:
- **Build commits:** M 1–3, P 11–12, L 9–11, F 7–8 and D 1–2, so about 32.
- **The closing act:** about 0.3 per build commit on domain fixes and 0.7
  on P3's new surface (Sprint 33's and 32's measures), so about 11.
- **The close-out and the retrospective:** 2.

That makes **about 45**, and no stack.

**Shrink order** if the count passes 50 at the closing act (cut from the
top, and name the cut in the briefing):
1. L4 (#1577) waits; the rows it sums are listed already.
2. R-016's half of P2 waits; R-006's half stays.
3. L2's check over stored rows waits; the refusal stays.

**Never cut** P1, R-006's half of P2, P3, L1, L3, F1 or F2. **To flip:**
„zweite Hälfte von Schritt 3 jetzt“ (the page S2 join as a second stacked
PR, about 75 in all, with their boards first).

### D-4: the order of the work, and the first slice (recommended)

1. M first.
2. Then P and L side by side, at most two story agents running tests at
   once (Sprint 30's carry-forward 3).
   - P runs in the order P1, P2, P3. P2 builds on P1's function.
   - L runs in the order L1, L2, L3, L4.
3. Then F1, F2 and F3.
4. Then D1, the closing act and the close-out.

**The first slice is P3.** When the preview's table and account line run,
the session posts screenshots of the preview on the PR:
- of a synthetic CSV with a misread deposit;
- at 1200 and 390 px, DE locale, light and dark.

It names them under „What you need to do“. Everything else goes on,
because no other story depends on the answer.

Every story commit names the test it saw red first and the reason (Sprint
32's carry-forward 5). The orchestrator runs `mix gettext.extract
--check-up-to-date` after combining any two streams. Before it merges a
fix, it reads the fix's red test against the finding's own words, and a
bound in the test never allows what the finding names (Sprint 34's process
finding 3). No gate ships with a baseline or an exemption.

### D-5: the closing act and the UAT (recommended)

**The lenses.**
- **Per lane:** a correctness hunter and an edge-case hunter, with exact
  `Decimal` expectations in their reproductions.
- **A dedicated verification pass on the invariant at stake** (ADR-0036):
  - P: invariant 12 for every merge-preview figure against the reads
    after the apply, and invariant 9;
  - P3: the preview's sums against the confirm's bookings;
  - F1: the line against the Holdings tab;
  - L1 and L2: no write path lands the refused value.
- **A design critic** on the import preview, against board 01 and
  `DESIGN.md`, at 1200, 834 and 390 px, in both fonts and both themes.
- **An accessibility pass** on the new table (its headers, the
  currency-repeat rows read by a screen reader), L2's refusal sentence
  and L3's disabled button.

**The UAT persona** walks the review seed at 1200 and 393 px:
- it merges two depots after a transfer from a third and two cash
  accounts after a split;
- it imports a synthetic CSV with a misread deposit and reads the
  preview;
- it reads the chart's cost line beside the Holdings tab and Wealth's
  table beside its card.

It holds the API and MCP figures beside the screens. **Its „before“
walk** of `main` runs in a checkout with its own `deps`, or before Lane M
lands (Sprint 33's process finding 3).

### D-6: the money semantics, and the cut the merges and the chart adopt (recommended)

**No booking rule changes.** Each fix makes a preview or a page answer by
the rule the domain already holds:
- invariant 12 and ADR-0004's amendment of 2026-12-03 for P1 and P2;
- ADR-0028 §3's fold for F1;
- ADR-0051's baseline for F2.

The two notes on this PR say so and change no decision.

**What moves for a reader:**
- the depot merge preview's cost, average cost and realized result for
  the shapes above;
- the cash merge preview's quantity change and its flow list;
- the cash-mismatch check's list (L1);
- a new check (L2).

Each gets a contract entry and a release-note line. **Refused from now
on:** an update past the stated-cash rule (L1) and a move onto a group
(L2). Each gets a contract entry and a release-note line.

*Why the cut belongs here:* invariant 12 compares the preview with the
holdings read, and that read cuts at today since Sprint 33. A preview
folded without the cut is a second instance of R-005's defect.

### D-7: the carry-forwards (Sprint 32's list, Sprint 34's findings)

- **Sprint 32's carry-forwards:**
  - 1 and 8: still yours, unchanged.
  - 3 and 5: D-4.
  - 6 (the persona's widths): D-5.
- **Sprint 34's open items:**
  - „Kennzahlen“ M's three figures, and the head that wraps at 834 and
    760 px (#1358): the next widget pass, with #1579.
  - Migration `20260517100000` cannot be rolled back: older than Sprint
    34 and outside this theme. It stays on the retrospective's open list.
- **Sprint 34's process findings:**
  - 1 (the walks seed long names): P3's walk.
  - 2 (an action's test asserts its sentence and focus): L2, L3 and L4.
  - 3 (a fix's test read against its finding): D-4.

### D-8: bookkeeping after the merge (the planning session)

- **#1534 and #1539** each get a comment naming this plan as the sprint
  that builds their rows: N-05, N-06, N-22 and N-03's amounts; R-005,
  R-006, R-009, R-010 and R-016.
- **The sprint PR's keywords close** #1511, #1512, #1515, #1516, #1522,
  #1493, #1494, #1495 and #1577.
- **The idea rows** I38 and I40 name this plan; they are updated on this
  PR.
- **No new issue.** Every story has its source: N-03's amounts are the
  security triage's row and board 01, and R-035 is the architecture
  triage's row.
