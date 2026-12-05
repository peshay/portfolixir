# Sprint 37 — a plan reads the same on every surface

**Status: ADOPTED by the merge of the Sprint 37 planning PR.** The merge is
the signature (ADR-0026 step 1, as amended on 2026-10-08). It signs:

- the decisions below;
- four records of the plan family: the amendments of 2026-12-05 to
  ADR-0040 (the plan's sum and the cash target), ADR-0023 (no target, no
  drift) and ADR-0030 (what a save writes), and a dated note on ADR-0027
  §3 (the cash target is the view's);
- board 01 of `design-language/mockups/ux-design-2026-12-05-sprint37/`;
- one process change: ADR-0026's amendment of 2026-12-05 (a first slice
  is a look, not a question), with the sprint workflow's and the story
  workflow's wording (D-8).

A fresh implementation session builds the sprint as **one sprint PR**,
after Sprint 36's PR has merged (D-2), on the branch its environment
assigns, or `agent/<provider>/sprint-37`. Lane A is risk tier (ADR-0036):
its own commit group, its own verification pass and its own callout in
the briefing.

## What you need to do

1. **Merge, to adopt the plan.** Your two answers of 2026-12-05 are in it:
   - **AD-3 (a):** a blank parent counts with the sum of its children's
     targets, on every surface.
   - **The cash target** is a share of the whole portfolio and is never
     scaled: 8 % held against 5 % reads 3 pp above target.
2. **Read one consequence of the cash answer** (ADR-0040's amendment,
   point 5, with five worked examples). *Silence adopts it.*
   - In a plan short of 100 % that also has a cash target, the targeted
     categories fill what the cash target leaves. Example: Core 55 %, cash
     5 %, 40 % not allocated, held 95 / 5. Every drift then reads 0, where
     today Core reads +3.3 pp and cash −3.3 pp.
   - „Kategorien wie bisher teilen“ flips it: the categories keep
     today's division by the plan's sum, and only the cash row changes.
3. **Pick on board 01**
   (`ux-design-2026-12-05-sprint37/01-cash-ziel-der-sicht--light.png`):
   where a view's cash target stands.
   - *Silence adopts A.* It leaves the plan form and gets its own row in
     the section's head, „Cash-Ziel der Ansicht“, with its own save. The
     row is there with a plan, without one and on an archived version.
     „Plan löschen“ says what stays.
   - „Cash-Feld im Planformular lassen“ flips it to B.

**Nothing is asked during the sprint.** The first slice is shown as a
look (D-4), and what the build decides beside the board is in the PR body.

**Not raised:**
- The compact type on a real phone (Sprint 31's carry-forward 1) and the
  bridge's rounding cent (Sprint 32's carry-forward 8). Both are still
  yours, unchanged.
- The hyphen-minus in tabular figures (#1357). It is the shell's, and
  this sprint adds no figure that needs it decided.
- BMAD 7. Your silence keeps 6.12.4; „BMAD 7 nehmen“ makes it M1's last
  commit.

## The verification basis

- **`main` on 2026-12-05** is at `094735a`, Sprint 35's close-out (#1586,
  rebase-merged 2026-12-05). The calendar release `2026.12.4` was made the
  same day.
  - CI on that commit: pre-commit, quality, advisories, build,
    compose-smoke, migration-roundtrip and human-accountability passed.
    `test` and `browser` were still running when this plan was written;
    the planning PR's own run shows them.
  - One PR is open: Dependabot's #1582 (the companion's Node image), which
    M1 takes.
- **Sprint 36 is planned and not built.** No sprint PR for it is open.
- **The open-issue list of 2026-12-05:** the plan family's nine issues are
  open (#1484 and #1518 to #1521, #1531 to #1533). The newest issues are
  #1583 (decimal 3.2) and #1587 (a flaky dashboard test), both filed by
  Sprint 35.
- **Four findings were run again on `094735a`**, by an agent with scratch
  tests in a throwaway worktree, since removed:
  - **R-003:** Core 60 %, Satellite blank over 25 % and 15 %, held 600 /
    250 / 150. The engine answers a sum of 0.6, a remainder of 0.4 and
    drifts of −400.00, −166.67 and −100.00. The editor says „100% ✓“.
  - **#1484:** a blank parent over Core 50 % and Satellite 10 %, cash
    40 %, held on plan. The sum is 0.4, and the drifts are −750, −150 and
    −600 for cash.
  - **R-027:** a cash target of 5 % alone, cash held at 8 %. The cash row
    reads −0.92 and −920. After „Plan löschen“ the page shows no cash
    field, and the allocation stays in target mode.
  - **R-014:** a stored weight blanked and saved. The page answers „Plan
    saved“, and the row is still stored.
- **The other five were read** on `094735a`, and the code that makes each
  is in place:
  - R-012 and R-013: `Allocation.row/5` gives a row without a target a
    target of 0 and a full drift. Ten places in
    `dashboard/widgets/allocation.ex` and `targeted?/1` in
    `allocation_drift.ex` decide by `target_weight == 0`.
  - R-015: `reload_composition/1` reloads the tree and not the plan.
  - R-057: `follow_positions/2` and `soll_clears/4` in
    `classifications_live.ex`.
  - R-028: the link in `dashboard/widgets/allocation.ex:404-419`, with
    no test for the tree's kind.
  - R-029: `delete_soll_plan/1` calls `Targets.delete_plan/4`, which
    resolves the active plan at the click.
  - R-136: `duplicate_plan` copies the column, `JSON.plan` serves it, and
    two branches of `set_cash_target` have no caller in `lib/`.
- **Two things moved since the audit.**
  - Wealth's allocation section is a widget
    (`dashboard/widgets/allocation.ex`, Sprint 32), so a dashboard draws
    it too. R-028's link and R-012's rules therefore show on dashboards
    as well.
  - The Overview's predicate is `off_target/1` in `allocation_drift.ex`.
- **One registered computation version moves:** `policy_findings`, from 5
  to 6 (A2). The allocation read is not memoised. The contract manifest
  stands at entry 36.

## State of play, in five lines

1. **Sprint 35 is on `main`**: a preview or a page shows what the ledger
   books.
2. **The plan is the last figure with two owners.** The editor sums a
   plan one way and the engine another, and #1484 is the audit's last S1.
3. **A cash target is divided by the sum it helped make**, so a cash
   target alone reads 92 pp off.
4. **Three screens each decide what „has a target“ means**, and the API
   serves a full drift for a category the plan does not name.
5. **„Plan löschen“ promises more than it does**, and can delete a plan
   the page never showed.

## Why this cut

- **One theme: a plan's sum, its drift and its life cycle are decided
  once, in the Portfolios context, and every surface reads that.** This is
  step 2 of the architecture triage, whole. It waited for AD-3, which you
  answered on 2026-12-05.
- **About 42 commits** (D-3), and no stack.
- **Rides because it shares code:** R-136's code half, with R-027. Both
  change what a version carries and what a delete leaves.
- **Left out, and why** (each flips by naming it):
  - **The second half of step 3** (R-021 to R-026, R-048, R-017). It is
    Sprint 38's (D-2), with its three boards.
  - **A plan editor on a built-in tree** (R-028's option 1). The sprint
    takes the small half: the link goes, and the page says where such a
    plan is written. An editor there is a feature of its own.
  - **The polish list of Classifications (#1362)** beyond the lines the
    stories touch.
  - **A whole-plan write for the agent.** `PUT …/targets` keeps writing
    entries (ADR-0030's amendment, point 1).

## Lanes (one PR: M, A, W, L, then the docs)

**Lane M, maintenance (first; risk tier for its bumps, ADR-0036).**

| Story | What it does | Commits |
|---|---|---|
| M1 | **The version check**: Hex, npm, Elixir/OTP, the PostgreSQL image, BMAD core and the external modules. Dependabot's #1582 lands here or is closed by hand as superseded. `decimal` 3.2 stays declined until #1583 has its rule. Each bump is its own commit, and what is declined goes into the retrospective with its reason | 1–2 |

**Lane A, the plan's sum and its drift have one owner** (risk tier;
ADR-0040's and ADR-0023's amendments of 2026-12-05).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| A1 | #1484, R-003 | **One function sums a plan.** A pure function in the Portfolios context takes the categories, the stored targets, the position sums and the cash target. It answers each category's effective target with its source (`positions`, `own`, `children`), the children sums, the plan's sum and the remainder (the amendment, points 1 to 3). `Allocation.build/5` calls it, and so does the editor, on load and on every input. The editor's own sum (`put_sum/1`, `effective_top_level_sum/3`, `effective_weight/3`) goes. The row gains `target_source`; the line „targets deeper in the tree“ and `deep_targets_below?` go. **Red first:** R-003's plan as a context test (sum 1, remainder 0, Satellite's target 0.40 from its children, every drift 0); a property over generated trees and targets that the editor's Σ equals the allocation read's sum; the same plan over the API. The tests that pin the old reading are rewritten, each named in its commit: `allocation_test.exs:515` and `:1909`, `portfolio_live_test.exs:2426`, `classifications_live_test.exs:872`'s story. Contract entry 37 | 4 |
| A2 | #1484, R-027's arithmetic | **The cash target is a share of the whole.** The cash row's drift is its actual weight minus its target, in every plan (point 4). A category's and a position's target is compared as `t × (1 − c) / (S − c)` where the sum is short (point 5), by one multiplication and one division per target. Every row and position entry with a target carries `drift_target_weight` (point 6). **Every reader of the base is listed in the commit body and moved in this story** (story workflow, the seventh rule): `row/5`, `cash_row/5`, the position entries (`allocation.ex:792`, `:823`), `PolicyFindings.drift_basis/4`, the drift tip and `portion/1` in the two widgets, the serializer, the tool descriptions. `policy_findings` goes to computation version 6. **Red first:** the amendment's five worked examples as exact `Decimal` expectations, of which four fail today; the API's cash-only read (`api_v1_targets_test.exs:212`, which pins the sum and not the drift) gains the drift. Contract entry and release note | 3–4 |
| A3 | #1518 (R-012), #1519 (R-013) | **No target, no drift; an explicit 0 % is a target.** A row without an effective target carries `drift_weight` and `drift_value` as nil, and its positions no category-share hint. The cash row gains `has_target`. The API serves `has_target` on category rows and on the cash row, and null for the two drift fields. The threshold moves beside `drift_at_least?/2` in `Allocation`. The screens ask the row: the ten sites in `dashboard/widgets/allocation.ex`, `targeted?/1` in `allocation_drift.ex` and the Overview's card lose their own rules. The nil clause of `drift_at_least?/2` stays; the position-targets read reaches it. **Red first:** a held category the plan does not name, over the API (drift null, no `rebalance_quantity`); a category with a stored 0 % held at 8 %, on Wealth (a drift, not a dash) and on the Overview (listed). Before and after screenshots of Wealth and the Overview. Contract entry and release note | 3–4 |

**Lane W, what a save writes** (ADR-0030's amendment of 2026-12-05).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| W1 | R-057, #1520 (R-014) | **The save's rules move into `Targets`.** `Targets.edit_plan/5` takes what the form carried and what it sent back, and decides what is written and cleared. `follow_positions/2`, `soll_clears/4` and the stale-row handling leave the page. A blank category field the form carried clears its row. A copy over an existing plan replaces it, and its preview says how many rows go. A save that changes nothing writes and journals nothing. **Red first:** R-014's run with its assertions turned round; the copy over a plan (100 %, not 140 %); R-057's run (two API writes, then a save with no change: no write, no journal entry); context tests of `edit_plan/5` for each rule of the amendment's point 2. The page test asserts the flash's sentence and where the focus stands | 3–4 |
| W2 | #1521 (R-015) | **The editor follows the tree.** After a category is created, moved or deleted, or a security assigned or unassigned on the page, the plan is loaded again with the tree, and what the operator typed and has not saved is kept where its row still exists. **Red first:** a targeted category deleted (the Σ reads 60 %, not „100% ✓“); a weight typed for a category just created counts in the Σ | 1–2 |

**Lane L, a plan's life cycle on the screen** (board 01; ADR-0027's note
of 2026-12-05).

| Story | Issue | What it does | Commits |
|---|---|---|---|
| L1 | #1531 (R-027), R-136 | **The cash target is the view's, and the screen says so**, as board 01 A draws it. The row „Cash-Ziel der Ansicht“ stands in the section's head with its own save (`Targets.set_cash_target/4`); a blank field clears it. The plan form shows the cash target as a row without a field and counts it in the Σ. „Plan speichern“ no longer writes it, and the draft's hint about the cash field goes. The confirm of „Plan löschen“ names what stays, and the empty state says what still steers. **R-136's code half:** the plans read serves no cash target on a version, `duplicate_plan` copies none, and the two branches of `set_cash_target` that only tests reach go with their tests. **Red first:** a page test that deletes a plan beside a stored cash target and finds the row, the sentence and the confirm text; the pin that the page's cash figure equals the allocation read's after the delete (story workflow, the sixth rule); the browser walk at 1200 and 390 px in both fonts with a long view name. The six sentences that promise actual-only are corrected (the handbook in both languages, the API reference, `plans.delete`'s description, `Targets.delete_plan`'s doc). `DESIGN.md` takes the row's anatomy. Contract entry | 4–5 |
| L2 | #1533 (R-029) | **„Plan löschen“ deletes the version on the screen.** The page deletes by id (`Targets.delete_plan_version/2`) and checks in the same transaction that the version still has the status the page loaded. If not, it answers as the save does (the `:plan_archived` refusal and a reload). `Targets.delete_plan/4` loses its last caller in `lib/` and goes with its tests, unless the API's delete still needs it. **Red first:** the audit's run (another writer activates a successor, then the click) with its assertions turned round | 1–2 |
| L3 | #1532 (R-028) | **No link to a page without an editor.** On a built-in tree the no-plan hint drops „Plan anlegen“ and says that such a plan is written over the API or by the agent (`portfolixir.targets.set`). The tree's page says the same where the editor would stand. That hint is in the allocation widget, so a dashboard shows it too. `targets.set`'s description names built-in trees. **Red first:** the hint on a built-in tree (no link, the sentence), on Wealth and on a dashboard. Before and after screenshots | 1 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | **The handbook's pages for plans** („Klassifizierungen und Ziele“ after Sprint 36's cut; today's two sections „Editing a target plan“ and „Plan versions“) in English and German: what a plan sums to, what a blank parent and a cash target count as, with the amendment's examples; what a save writes and clears; what „Plan löschen“ leaves. The sentence „exceeds ±5 pp“ of the Off-target card becomes „at least“, as the code is. `docs/integration/api-and-mcp.md` names `target_source`, `has_target`, `drift_target_weight` and the two nullable fields. **The release note** names every served figure that moves (D-6) | 1–2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **A plan has one sum.** For every tree and plan the tests generate,
   the editor's Σ, the allocation read's `top_level_target_sum` and the
   API's are equal, and the remainder is 100 % minus it.
2. **A portfolio held on plan drifts by 0** in the amendment's first two
   examples, on the screen, over the API and in the policy read.
3. **A cash target is measured against the whole.** 8 % held against 5 %
   reads +3.0 pp on Wealth, on the Overview and over the API, with a plan
   and without one.
4. **„Has a target“ is decided once.** No module under
   `lib/portfolixir_web` compares a target weight with 0 to decide it,
   which a test over the source pins. A row without a target has no
   drift and no hint, and a stored 0 % has both.
5. **A save writes what the form shows.** A blanked weight is gone after
   the save, a copy replaces, and a save with no change writes nothing.
6. **„Plan löschen“ deletes the plan on the screen and says what stays.**
7. **Every gate passes by registration.** The regressions the sprint
   introduced are counted apart, and none is an S1 at promotion. Every
   served figure that moves is named in the PR body and the release
   notes.

### D-2: the order of the sprints (recommended)

- **Sprint 36, the documentation, is built first**, as adopted. Sprint 37
  starts after its PR has merged. *Why:* D1 writes into the handbook that
  Sprint 36 cuts into pages, and the two would conflict side by side.
- **Sprint 38:** the second half of step 3 (the page S2 R-021 to R-026
  with their three boards, R-048's parity pin, R-017).
- **Then the next widget pass** (#1579, I60), unless you name it earlier.

**To flip:** „erst der Planbereich“. Sprint 37 is then built before
Sprint 36, because #1484 is an S1 and the documentation is not. D1 then
writes into today's `product-documentation.md`, and Sprint 36's cut
carries it along. *Why not recommended:* you placed the documentation
first on 2026-12-04, and the S1 has stood since before Sprint 31 with
its figure named on Wealth („drift against the allocated portion“).

### D-3: one PR, about 42 commits (recommended)

The count:
- **Build commits:** M 1–2, A 10–12, W 4–6, L 6–8 and D 1–2, so about 27.
- **The closing act:** about 0.3 per build commit on the domain lanes and
  0.7 on L1's new row (Sprint 33's and 32's measures; Sprint 35 took 0.7
  overall), so about 13.
- **The close-out and the retrospective:** 2.

That makes **about 42**, and no stack.

**Shrink order** if the count passes 50 at the closing act (cut from the
top, and name the cut in the briefing):
1. L3 waits; the link is a dead end, not a wrong figure.
2. W2 waits; a reload corrects the stale tree.
3. R-136's code half of L1 waits; the row and the sentences stay.

**Never cut** A1, A2, A3, W1, L1's row or L2.

### D-4: the order of the work, and the first slice (recommended)

1. M first.
2. Then A1, A2 and A3 in that order. Each builds on the one before.
3. Then W1 and W2, and beside them L2 and L3. At most two story agents
   run tests at once (Sprint 30's carry-forward 3).
4. Then L1, which needs A1's sum for its Σ row and W1's save.
5. Then D1, the closing act and the close-out.

**The first slice is L1's row.** When it runs, the session posts
screenshots of the plan section on the PR: with a plan, without one and
on an archived version, at 1200 and 390 px, DE locale, light and dark. It
names them under „What you need to do“ **as a look that asks nothing**
(sprint workflow, section 2, as this PR words it). The work goes on, and
promotion does not wait.

**What the session decides without asking**, each with its reason in the
PR body: a wording the board does not carry, a state the board did not
draw, and any correction from the closing act. The board's strings are
the default: „Cash-Ziel der Ansicht“, „Cash-Ziel speichern“, „Gilt für
jeden Baum und jede Plan-Version dieser Ansicht. Gemessen am ganzen
Portfolio.“ and „Plan dieser Ansicht löschen? Das Cash-Ziel der Ansicht
(5 %) bleibt und steuert weiter.“

Every story commit names the test it saw red first and the reason. The
orchestrator runs `mix gettext.extract --check-up-to-date` after
combining any two streams. Before it merges a fix, it reads the fix's red
test against the finding's own words. No gate ships with a baseline or an
exemption.

### D-5: the closing act and the UAT (recommended)

**The lenses.**
- **Per lane:** a correctness hunter and an edge-case hunter, with exact
  `Decimal` expectations in their reproductions.
- **A dedicated verification pass on the invariant at stake** (ADR-0036),
  for Lane A: the drift arithmetic of the amendment's points 4 and 5 over
  the shapes the examples do not cover. Those are a sum above 100 %, the
  currency tree with its distributed cash, a position target under a
  blank parent, a cash target of 0 %, and a parent whose own weight and
  whose children's sum disagree.
- **A second pass for the editor and the engine:** every figure the plan
  section shows is held against the allocation read for the same view.
- **A design critic** on the plan section, against board 01 and
  `DESIGN.md`, at 1200, 834 and 390 px, in both fonts and both themes.
- **An accessibility pass** on the new row (its label, its note, the save
  beside the plan's save), the confirm text and the dash where a drift is
  missing.

**The UAT persona** walks the review seed at 1200 and 393 px:
- it types R-003's plan and holds the editor's Σ beside Wealth, the
  Overview, the API and the MCP tool;
- it sets a cash target, deletes the plan and reads what steers;
- it blanks a weight, saves, and copies a plan over another;
- it opens a built-in tree from Wealth's hint.

**Its „before“ walk** of `main` runs in a checkout with its own `deps`,
or before Lane M lands (Sprint 33's process finding 3).

### D-6: the money semantics, and what moves for a reader (recommended)

**Nothing stored changes, and there is no migration.** A plan's rows are
read by another rule; none is rewritten.

**Served figures move for three shapes of plan** (ADR-0040's amendment,
"Consequences"):
- a blank parent over targeted children: its sum, its remainder, every
  drift and every hint;
- a plan short of 100 % with a cash target: the categories' and the cash
  row's drift;
- a cash target alone: the cash row's drift.

For every other plan each figure is the one served before, which A2's
tests pin on the suite's existing plans.

**The agent's contract:**
- new fields: `target_source`, `drift_target_weight`, and `has_target`
  on category rows and the cash row;
- `drift_weight` and `drift_value` are null for a row without a target;
- the plans read serves no cash target on a version.

Each gets a contract entry and a release-note line. The policy findings
are computed again under version 6.

**No hint becomes advice.** A hint stays an indicative quantity beside a
drift (ADR-0023), and `metrics_carry_no_verdict_test.exs` keeps holding
the payloads.

### D-7: the carry-forwards

- **Sprint 35's open items:** #1357 (the hyphen-minus) and #1583
  (decimal 3.2) stay where they are. The S3 on #1362 that touch the plan
  section ride L1 (sprint workflow, „a story that touches the screen
  fixes the list's lines“).
- **Sprint 35's process findings:**
  - 1 (a question mid-sprint): D-8, and D-4's first slice.
  - 2 (a preview pinned to the read after the action): the story
    workflow's sixth rule; L1's pin.
  - 3 (a fix closed one way): the story workflow's seventh rule; A2's
    list of readers.
- **Sprint 34's open items** (the widgets' fuller contents, #1579) wait
  for the widget pass.
- **#1587** (the flaky dashboard test) is a fix-lane PR, not this
  sprint's.

### D-8: the process change this PR carries (recommended)

Sprint 35's retrospective asked the next planning for the wording of its
first process finding. This PR carries it:

- **ADR-0026, amendment of 2026-12-05:** a first slice is a look, not a
  question. The planning settles what a slice could ask; the session
  shows the slice, goes on and promotes without waiting; where the build
  departs from the board it decides with its reason.
- **The sprint workflow, section 2,** says it in its own words.
- **The story workflow gains two rules** for findings 2 and 3: a figure
  that says what an action will do is pinned to the read after the
  action; a story that adopts a rule lists every path into the class and
  every caller of the old one.
- `workflow_docs_test.exs` pins the structure, and was seen red first.

**How this planning kept the rule:** AD-3 and the cash question were
asked in the planning session, before the plan was written. The one
consequence that is yours to read is item 2 above, with its flip.

### D-9: bookkeeping after the merge (the planning session)

- **#1538** (the tracker of step 2) gets a comment naming this plan as
  the sprint that builds its rows.
- **#1484** gets a comment with the owner's answer and the amendment,
  and loses `needs-decision`.
- **The sprint PR's keywords close** #1484, #1518, #1519, #1520, #1521,
  #1531, #1532 and #1533.
- **The idea row** I38 names this plan; it is updated on this PR.
- **No new issue.** Every story has its source in the architecture
  triage and in board 01.
