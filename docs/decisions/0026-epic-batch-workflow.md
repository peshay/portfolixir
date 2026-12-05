---
layout: docs
title: "ADR-0026: Epic-batch workflow — humans review decisions and behavior, agents review code"
description: Feature trees are worked agentically on a single epic branch and accepted in one behavior-level review; per-story human review is reserved for high-risk changes.
---

# ADR-0026: Epic-batch workflow — humans review decisions and behavior, agents review code

- **Status:** Accepted; **amended by [ADR-0036](0036-risk-tier-rides-the-batch.html)**
  (2026-08-04 — the "Risk-tier exceptions" clause below is withdrawn; risk-tier
  work now rides the batch and the label governs review depth, not delivery
  mode) **and by the merge-method amendment below** (2026-08-14, owner decision
  on PR #688 — batch PRs are rebase-merged after an agent history cleanup;
  small PRs stay squash-merged), **by the signature-and-tag amendment below**
  (2026-09-07, PR #780) **and by the calendar-version amendment below**
  (2026-10-01, Sprint 17 plan D-11 — step 5's tag is made by the Release
  workflow, not by the owner) **and by the two-PR amendment below**
  (2026-10-08 — a sprint is one planning PR and one sprint PR; lanes become
  commit groups; the close-out rides the sprint PR; the owner is asked only
  what only the owner knows) **and by the severity amendment below**
  (2026-11-01 — a closing act reviews its diff, every finding carries a
  severity, and an S3 or an older S2 goes to its screen's polish list)
  **and by the fix-lane amendment below** (2026-11-30 — a correction is one
  small PR outside a sprint, a sprint has one theme and about 40 commits,
  the gate list runs once per push) **and by the first-slice amendment
  below** (2026-12-05 — a first slice is shown as a look and asks nothing).
  Everything else here stands.
- **Date:** 2026-07-12

## Context

The issue-driven per-story workflow assumed the maintainer reviews every PR.
With current frontier models that assumption inverts the economics: code
generation is cheap, verification is the bottleneck, and the maintainer's
attention is the most expensive verification resource. The project has direct
evidence for both failure and cure:

- June 2026: individually clean, individually reviewed stories accumulated
  into a scattered UI ("no artifact owned the whole"); scope lock even forbade
  agents from fixing cross-cutting issues (context of ADR-0022).
- July 2026: the reconsolidation branch (PR #557) bundled an entire feature
  tree, closed with a multi-agent adversarial review, a synthetic-data UAT
  persona pass, and one owner walkthrough — and merged cleaner than any of
  the stacked small PRs would have.

Issue #315 (spec-driven development) asked for exactly this decision.

## Decision

Feature work runs in **epic batches** by default:

1. **Decision gate (human, minutes not hours).** Before the batch: an ADR or
   spec with acceptance criteria, signed off by the owner. Direction is
   reviewed here — not in the diff later.
2. **Batch (agentic).** Agents work the feature tree on ONE epic branch
   (`agent/<provider>/<epic-slug>`): one commit (or small commit group) per
   issue for traceability and bisection, every commit passing the local
   gates, the branch rebased onto `main` at least daily. Epic branches live
   days, not weeks. Story-level TDD discipline (AGENTS.md) applies unchanged
   inside the batch — what changes is who reads the result.
3. **Agentic review closing act (mandatory, before the human sees it).**
   Multi-role adversarial review (at minimum: correctness hunter, edge-case
   hunter, UAT persona walkthrough on seeded synthetic data) with confirmed
   findings fixed on the branch, plus a **reviewer briefing** on the PR: what
   is new, what got better, what changed, where to look, which trade-offs
   were made deliberately — with screenshots for UI work.
4. **Acceptance (human, behavior-level).** The owner reviews behavior — a
   walkthrough against the briefing — not lines. Feedback becomes a UAT fix
   round on the same branch. The maintainer squash-merges; agents never merge.

**Risk-tier exceptions — these keep dedicated small PRs with real human
review:** ledger/money-domain math and domain invariants, security-relevant
changes, dependency updates, and anything touching the import idempotency or
projection semantics. A silent error there is expensive and invisible in a
walkthrough.

**Compensating controls** (the review budget moves into automation): the
invariant meta-tests and quality gates (#420, #314), the golden-master import
corpus, and property tests on money invariants are prerequisites this
workflow leans on; weakening a gate to make a batch pass is a review reject.

## Consequences

- The maintainer's touchpoints per epic drop to two: decision sign-off and
  behavior acceptance. Issues stay small (agent work units), PRs get big
  (human review units).
- AGENTS.md gains an "Epic-Batch Workflow" section; the story workflow
  remains binding inside batches and for the risk-tier exceptions.
- Revert unit = one squash-merged epic; inside-branch issue commits keep
  bisection possible before the squash.
- #315 is resolved by this ADR; #420 tracks the compensating-control work.
- First application: the ADR-0024 restructure tree (gate: spike #574, then
  the epic batch under #448).

## Amendment: batch PRs are rebase-merged (2026-08-14, owner decision on PR #688)

Squash-merging a whole sprint collapses 40+ per-issue commits into one
multi-thousand-line commit on `main`, which destroys exactly what ADR-0036
demands of risk-tier work — independent readability and revertability. A
later `git bisect` or `git blame` lands on "the sprint", never on the issue.
The sprint rollback point that squash provided is carried by the per-sprint
`vX.Y.Z` tag either way.

Therefore:

1. **Epic-batch PRs are rebase-merged.** The per-issue commits land on
   `main` as they were reviewed. Small, single-concern PRs stay
   squash-merged — one commit is the right unit there.
2. **The agent cleans the branch history before promotion.** Mechanical
   fix-ups (style passes, formatting, catalog reconciliation, CI-appeasement
   commits) are folded into the commits that caused them; substantive
   review-round commits stay, because they document what the closing act
   changed. The result must satisfy: one commit or small commit group per
   issue, every commit message meaningful on `main`, the final tree
   byte-identical to the pre-cleanup tree (verified by an empty
   `git diff` against a backup ref before force-pushing).
3. **Force-push discipline:** history rewrites on the agent branch use
   `--force-with-lease`, happen before promotion or with a note on the PR
   when later, and never after the owner has started reviewing commits
   individually without saying so on the PR.

The "Revert unit = one squash-merged epic" consequence above is superseded:
the revert unit is the per-issue commit, and the sprint rollback point is
the tag.

## Amendment: the merge is the signature, and the tag is the owner's (2026-09-07, owner decision on PR #780)

Two touchpoints had grown a round trip each that the workflow never asked
for.

1. **Step 1 — the merge is the signature.** Planning PRs were written with a
   `DRAFT` / `Proposed` status and opened as GitHub drafts, so adoption took
   three moves: the owner says "passt", the agent edits the status and
   promotes the PR, the owner merges. The decision was already made at
   "passt"; the other two moves were paperwork. From now on a planning PR —
   the sprint plan, a gate-closing ADR, the decisions it carries — is written
   as adopted, its status naming the PR whose merge adopts it, and is opened
   ready for review. The owner merges to adopt or comments to change; a
   rejected decision is removed on the PR, never merged as "proposed". The
   promotion conditions in AGENTS.md ("You own the PR") do not apply to a
   planning PR, which has no closing act.
2. **Step 5 — the tag is an owner action.** The session credential has
   refused every tag push since 0.8.0 and the owner has run the prepared
   command every time. Step 5 now reads that way: the close-out prepares the
   annotated-tag command, the owner runs it. Reversible the day the
   credential gains tag-push rights.

Both are recorded in AGENTS.md at the step they change.

## Amendment: calendar versions made by the Release workflow (2026-10-01, Sprint 17 plan D-11)

`0.<sprint>.0` coupled the number to the sprint, never left 0.x, and depended
on an owner action the agent's credential cannot perform: three tags were
outstanding when the Sprint 17 plan was written.

Therefore:

1. **The version is the calendar's: `YYYY.M.N`.** `N` counts up within the
   month and starts at 1. The number says when a build shipped, not how
   compatible it is; compatibility is the API contract version
   (`GET /api/v1/contract`, ADR-0044 §8), which every release names.
2. **The Release workflow makes it.** Every push to `main` that touches
   shipped paths (what the release image, the companion's image and the
   operator's Compose file are built from) creates the next number as an
   annotated tag through the API and the GitHub Release in the same job,
   with notes generated from the previous release. The release must be made
   in that job, because a tag the workflow token creates triggers no other
   workflow. Docs-only, test-only, planning and CI pushes make no release.
3. **A merge is a release.** With batches cut into lane PRs (the Sprint 16
   retrospective), each lane PR's merge is a rollback point, which is the
   granularity a self-hoster wants.
4. **The tag-push trigger stays.** A tag pushed by hand still becomes a
   release, so the owner keeps a fallback if the workflow's tag write is
   refused, and the old `X.Y.Z` tags keep their releases.
5. **Step 5 changes accordingly.** The close-out names the release the merge
   produced instead of preparing a tag command. The three `0.x` tags left
   outstanding by Sprints 15 and 16 are not created; the first calendar
   release's notes start from `0.14.0`, so nothing drops out of the
   changelog.

Recorded in AGENTS.md at step 5.

## Amendment: a sprint is two PRs, a planning PR and a sprint PR (2026-10-08, owner decision on the PR that carries this amendment)

**Why.**

- **The owner's touchpoints had crept from two to five.** This record
  promised two per epic: the decision sign-off and the behavior acceptance.
  Sprints 17–19 asked for five: the planning merge, one merge per lane PR
  (each followed by the agent moving the next PR's base and pushing again),
  and a close-out PR. Lanes run in parallel rebase onto each other's merges;
  lanes run in sequence wait for the owner between them. The owner's
  attention is the binding constraint this record was written around.
- **The lanes were a repair, not a principle.** This record's batch was one
  branch and one PR. The Sprint 16 batch reached 336 commits, and GitHub
  refuses "Rebase and merge" beyond 100 commits (GitHub Docs, "Repository
  limits": "Merging a pull request using the 'Rebase and merge' option is
  limited to 100 commits"). `main` requires a linear history, so a merge
  commit is not an option, and squash would undo the merge-method
  amendment above. The Sprint 16 retrospective therefore cut batches into
  lane PRs. Sprint 19 landed 90 commits across its three lanes: a cleaned
  sprint fits under the limit.
- **A fresh session executes a finished plan better than the session that
  wrote it.** Claude Code's best-practice guide: "Once the spec is complete,
  start a fresh session to execute it", because performance degrades as the
  context fills. A fresh session also tests whether the plan is complete:
  the planning session would not notice a gap it carries in its memory.
- **A question the agent could answer still costs the owner a read.** The
  Sprint 20 plan listed fifteen decisions; two of them needed the owner.

**What changes.**

1. **Two PRs per sprint.**
   - **The planning PR**, written by a planning session: the plan, its gate
     ADRs, its boards and the registry edits. Opened ready for review; the
     merge is the signature (unchanged). The planning session carries out
     the plan's registry bookkeeping after the merge and ends there.
   - **The sprint PR**, written by a fresh implementation session on one
     branch, `agent/<provider>/sprint-<N>`. The plan's lanes become commit
     groups in the plan's order. It opens as a draft with its first commit.
     Each risk class's closing act runs when its commit group is done, so
     findings are fixed on the branch while the context is fresh; the UAT
     persona runs at the end. The retrospective and the close-out records
     (`sprint-status.yaml`, the epics registry, any readiness summary) are
     its last commits before promotion. It is promoted under the four
     conditions and rebase-merged by the owner.
2. **A commit budget of 90.** The cleaned history of a sprint PR stays at or
   under 90 commits, ten under GitHub's limit to leave room for review
   rounds. The plan estimates the count. A plan that expects more cuts the
   sprint into a stack of PRs, merged as one operation where GitHub's
   stacked pull requests are available, and says why.
3. **Post-merge facts move to the next planning PR.** The merge's CI run on
   `main` and the calendar release it made are confirmed by the
   implementation session when the merge wakes it, reported to the owner in
   one line, and recorded in the next planning PR's verification basis. No
   separate close-out PR.
4. **The owner is asked only what only the owner knows:** a fact on the
   owner's own instance; a change to how stored money data is booked or
   corrected (signed by the planning merge, as before); scope, non-goals and
   the announcement. Everything else the agent decides and records with its
   reason, flippable by a comment. A plan's and a PR's body opens with
   "What you need to do", which may be nothing but the merge.
5. **The implementation session orchestrates.** It gives each story to a
   subagent with a fresh context and a brief that names its base commit,
   reviews and commits the result, and keeps its state in the plan and the
   PR's checklist, which survive a compaction.

**What does not change:** the decision gate before risk-tier semantics; the
closing act and its lenses; the promotion conditions; rebase-merge for a
batch and squash for a small single-concern PR; agents never merge.

**Consequences.**

- **Two owner touchpoints per sprint**, the two this record started with.
- **A money fix reaches the owner's instance at the sprint's end**, not
  after its lane: up to three or four days later. A fix the owner's instance
  needs sooner is cut by the plan into an early PR, with that reason.
- **One unfinished story blocks the merge.** The shrink order applies; a
  story that cannot be finished is reverted out of the branch as its commit
  group and filed, never waited on.
- **One release per sprint.** Item 3 of the calendar-version amendment
  above ("each lane PR's merge is a rollback point") now reads "each sprint
  PR's merge". The revert unit stays the commit group.
- **GitHub sends no event when `main` moves under an open PR.** The
  implementation session rebases onto `main` before each closing act and
  before promotion.
- **The lane-PR carry-forwards are superseded where they assume lane PRs**
  (the Sprint 16 retrospective's cut, the Sprint 18 and 19 stacking rules).
  Their invariants — move a stacked PR's base to `main` before pushing its
  head; every commit passes the gates — still bind a stack.
- **The Sprint 20 plan's D-9** carries a dated note: its three lanes are
  one sprint PR.

## Amendment: a closing act reviews its diff, and every finding carries a severity (2026-11-01, the Sprint 22 planning PR; idea I14)

**Why.**

- **The closing acts filed more than the sprints closed.** Sprint 18's
  filings grew the backlog by 51 (Sprint 19 plan D-14). Sprint 21 filed 96
  and closed 76, and its count criterion failed at the filing step, not
  the closing step (Sprint 21 retrospective, "the count criterion measured
  filings").
- **Most filings were older than the sprint.** Of Sprint 21's 86 open
  filings, 30 say outright that they predate the sprint, and most of the
  rest name older code beside a story. The lenses read the diff and
  everything around it, so every sprint became an audit of the code it
  passed, with no budget and no end.
- **Every filing cost a full story.** A filed finding became a test-first
  story with its own review, and that review read further older code. A
  missing space before a currency cost the same pipeline as a wrong FIFO
  lot, and the pipeline fed itself.
- **The reviews still find what matters.** The same closing acts found a
  float crossing the API's money boundary (#1291), a gate that checks
  almost nothing (#1269), a split that scales lots but not holdings
  (#1292), and the cross-currency realized base that ADR-0015's identities
  could not see (Sprint 21, #1318's decision 8). A bound must not lose
  these.

**What changes.**

1. **Every finding carries a severity.**
   - **S1:** a figure, booking, stored record or ledger derivation can be
     wrong; a security boundary can be crossed; or a quality gate silently
     does not check what it claims.
   - **S2:** a defect the operator or the agent meets in normal use: a
     crash, a refusal that leaves them unable to act, a flow that cannot be
     completed, a figure missing or contradicted between two surfaces, an
     API answer that misleads a client, a flaky test that turns CI red.
   - **S3:** polish: wording, formatting, spacing, focus, layout at some
     widths, accessibility refinements that do not block a task, dead code.
2. **A closing act reviews its diff and what the diff changes.** A lens
   reports at most five findings, ranked by severity. A re-check verifies
   the fixes and files nothing new, unless it finds an S1.
3. **Where a finding goes depends on its severity, not on whether it is
   recorded.** Nothing is withheld.
   - **On the PR's surface,** small and with its answer in the spec: fixed
     on the branch, at any severity (unchanged).
   - **S1 anywhere,** older than the sprint included: filed as an issue at
     once.
   - **S2** in code the diff reaches: filed as an issue. **S2** in older
     code the lens merely passed: one line on its screen's polish list.
   - **S3** off the PR's surface: one line on its screen's polish list.
4. **A polish list is one `tracking` issue per screen** ("Polish:
   \<screen>"), a checklist of one line per finding. It is in the work
   ledger, not the idea list (ADR-0042). A story that touches the screen
   fixes the list's lines on its branch. A planned polish pass takes one
   screen at a time, under one test-first story: one functional test per
   screen pins every line it fixes, written first and seen failing for each
   line's reason. An S2 keeps a red test of its own.
5. **An audit of older code is planned, not incidental.** A sprint that
   wants one plans it as its own lane, with a scope and a budget.
6. **A sprint measures the regressions it introduced.** The close-out
   counts the findings whose cause is in the sprint's own diff apart from
   the older ones. No exit criterion counts open issues, because a sprint's
   own honest filings could break it.

**What does not change:** the closing act is mandatory, with its lenses and
its UAT persona; the risk tier's own verification pass (ADR-0036); the
test-first rule; filing at once, so a session's memory is never the record.

**Consequences.**

- The backlog stops growing from its own reviews, and a sprint's count of
  filings says something about its own code.
- An S2 in older code waits on its polish list until a story or a polish
  pass reaches its screen. That is the accepted cost: it was invisible
  before the lens passed it, and it is recorded now.
- `AGENTS.md`'s "Stay in scope" and the sprint workflow's §3 say this in
  their own words, with this amendment as their source.

## Amendment: a fix lane, smaller sprints, the gates once per push (2026-11-30, owner decision on the PR that carries this amendment)

**Why.**

- **A correction had no path of its own.** Every change, a one-rule CSS
  repair included, owed a plan, a board, the nine story steps and a
  close-out. The owner, 2026-11-30: a fix that could be explained to a free
  session in a sentence took two days and a sprint. Small PRs happened
  anyway (the T-11 hotfix of October, the review batch of 2026-11-24)
  under no written rule.
- **The size of a sprint made its rework.** Sprint 31's closing act took 58
  commits against about 35 planned and pushed the sprint past GitHub's
  limit; Sprint 32's second PR took 27 fix commits for 15 build commits.
  Both retrospectives count the regressions the sprint introduced itself
  by the dozen. The closing act found them, which is its job; a smaller
  diff introduces fewer.
- **The owner's read came last.** The widget dashboards (ADR-0062) were
  boarded, built and reviewed, and the owner first saw them running after
  Sprint 31's merge; ADR-0062's amendment of 2026-11-25 and most of Sprint
  32 answer that read. A board shows a picture and no behaviour.
- **A rule nobody keeps protects nothing.** "Every commit passes the local
  gates" asks for a run of most of half an hour per commit; Sprint 30's
  retrospective records that only the tip was proven, and that proving a
  rebuilt history was tried and abandoned.
- **The records outgrew their readers.** The retrospective went from 1,572
  words (Sprint 26) to 5,097 (Sprint 32); `sprint-status.yaml` reached
  about 69,500 words, 2,900 of them data, and every planning session reads
  it. Across Sprints 26 to 32 the process text written was about four
  fifths of the product code written, counted in words.

**What changes.**

1. **The fix lane.** A defect, or a surface that behaves differently from
   what was decided or from before, is corrected by a free session in one
   small PR: the failing test first, the Required Local Checks once before
   the push, before/after screenshots of the running app, squash-merged by
   the owner. No planning PR, board, closing-act lenses, retrospective or
   registry entry. It may not carry a new feature, a migration, risk-tier
   work or a change to a recorded decision, and it stops at one theme and
   about 15 commits.
2. **A sprint has one theme and about 40 commits**, the closing act
   included. A plan that expects more cuts the work into two sprints. The
   commit budget of 90 (amendment of 2026-10-08, item 2) becomes the bound
   of a single PR in the exceptional stack, which the plan argues. This
   withdraws the owner's word of 2026-11-12 against a lower cap, with the
   two sprints above as the reason.
3. **The gate list runs once before each push.** Between pushes a commit
   runs the tests its change touches, and a story its invariants and
   sweeps. CI runs every gate on every push, unchanged. A history cleanup
   is proven by an empty diff against its backup ref and by the gates on
   the tip.
4. **User-visible work is shown running after its first slice**, as
   screenshots on the PR and a line under "What you need to do". A board
   is for a new surface, a new layout or a genuine choice; a correction
   shows before and after as screenshots.
5. **The records are bounded.** A retrospective is one page with at most
   three process findings; a close-out entry at most twenty lines;
   `sprint-status.yaml` keeps its newest entries and its history moves to
   `sprint-status-archive.yaml`; `epics.md` is reconciled only when
   coverage changed; the version report is a paragraph of the
   retrospective unless it needs more.
6. **A re-check verifies S1 and S2 fixes.** An S3 fix stands on its own
   test.

**What does not change:** test first; every gate in CI and none weakened;
the decision gate; the closing act, its lenses and its UAT persona for a
sprint; the risk tier's verification pass (ADR-0036); filing at once by
severity; the promotion conditions; the owner's merge; agents never merge.

**Consequences.**

- **More, smaller merges.** A fix-lane PR is a merge of its own, so the
  owner's touchpoints rise with the number of corrections. That is the
  accepted cost: each is small, squashed and readable from its
  screenshots.
- **A fix can reach `main` on the day it is named**, and a release follows
  it, since every push that touches shipped code makes one.
- **A bug between two pushes is found at the push**, not at its commit.
  `git bisect` still lands on a per-issue commit; a commit that was red on
  a gate nobody ran for it is possible, and the tip is not.
- **A theme larger than forty commits takes two sprints**, so two planning
  PRs. The second plan is written knowing how the first half landed.
- `AGENTS.md` ("How Work Is Done", "Required Local Checks") and the sprint
  workflow say this in their own words, with this amendment as their
  source.

## Amendment: the first slice is a look, not a question (2026-12-05, the Sprint 37 planning PR)

**Why.**

- **A finished sprint PR waited on the owner.** Sprint 35's plan (D-4)
  planned the first slice as a look that holds nothing up. The session
  posted it as a question with a flip, about an account line its closing
  act had changed. A question put to the owner blocks promotion (sprint
  workflow, section 4), so the PR stood finished and unpromoted until the
  owner answered. The owner judged that as poor planning (2026-12-05;
  Sprint 35 retrospective, process finding 1).
- **The rule invited it.** Point 4 of the amendment of 2026-11-30 put the
  slice under "What you need to do", and the sprint workflow told the
  session to build on "only what does not depend on the answer". Both
  read as a question with an answer to wait for.
- **What the owner alone knows is known at planning time.** Whether a
  screen is what the owner wanted is asked on the board, before the code.
  A choice that first appears in the build is a design or engineering
  choice, which the session decides with its reason (ADR-0038).

**What changes.**

1. **The planning settles what a first slice could ask.** Every choice a
   surface holds is on the plan's board or in its decisions, with the
   phrase that flips it. A fact only the owner knows is asked on the
   planning PR, or in the planning session before the plan is written.
2. **The first slice is shown and asks nothing.** The session posts the
   screenshots of the running app on the PR and names them under "What
   you need to do" as a look. It goes on with all of the work. A comment
   changes the surface; silence adopts it; promotion does not wait for it.
3. **Where the build departs from the board, the session decides.** A
   correction from the closing act, or a case the board did not draw, is
   decided with its reason in the PR body, beside a before and after, and
   flips by a comment.
4. **A question stays possible, and stays rare.** A fact about the owner's
   own instance, a change to how stored money data is booked or corrected,
   scope and non-goals (`AGENTS.md`, "Ask the owner only what only the
   owner knows") are still asked when they come up, and still block
   promotion. The retrospective then names the question as one the
   planning missed.

**What does not change:** the board before the code; the screenshots after
the first slice; the four promotion conditions; the owner's merge.

**Consequences.**

- **A planning PR carries more.** A plan asks its owner questions before
  it is written and draws the states a slice would otherwise ask about.
- **The owner's look can come after the build went on.** A comment on the
  slice then costs a fix commit, where a held build would have cost a
  wait. That is the accepted cost: Sprint 35's wait bought no change.
- The sprint workflow (section 2) says this in its own words, with this
  amendment as its source.
