---
layout: docs
title: "ADR-0026: Epic-batch workflow — humans review decisions and behavior, agents review code"
description: A sprint is a signed plan and one sprint PR. The owner signs the decisions, by merging a planning PR or by an order in the session, and accepts the behavior by merging the sprint PR. Agents build, test and review the code. A correction is one small PR of its own.
---

# ADR-0026: Epic-batch workflow — humans review decisions and behavior, agents review code

- **Status:** Accepted, amended on 2026-08-14, 2026-09-07, 2026-10-01,
  2026-10-08, 2026-11-01, 2026-11-30, 2026-12-05 and 2027-01-01
- **Date:** 2026-07-12
- **Also amended by:** ADR-0036 (risk tier), ADR-0038 (feedback and design
  review) and ADR-0043 (the asks of a gate)
- **Full text as signed:**
  [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0026-epic-batch-workflow.md)

## Context

The first workflow assumed that the owner reviews the pull request (PR) of
every story. Agents now write code cheaply, so checking it is the bottleneck,
and the owner's attention is the scarcest resource. Reviewing each story had
not kept the whole together either: stories that were each clean added up to a
scattered interface. One branch with a whole feature, reviewed by several
agents and walked through once by the owner, had merged cleaner than small PRs
would have.

## Decision

Feature work runs in sprints, which older records call epic batches. A sprint
is a signed plan and one sprint PR, and it asks two things of the owner: sign
the decisions, and accept the result. The
[sprint workflow](../development/sprint-workflow.html) holds the procedure for
each of its five steps.

### 1. The decision gate

- The owner signs an ADR or a spec with acceptance criteria before the sprint
  that builds it. The direction is reviewed here, not later in the diff.
- The planning PR carries the plan and its ADRs, written as adopted. It opens
  ready for review and has no closing act. Its merge is the signature, and a
  rejected decision is taken out before the merge.
- When the owner orders the work in the session, that order is the signature.
  The plan and its ADRs are then the first commits of the sprint PR. *Why:* a
  second PR would ask for a yes that was just given.
- The owner is asked only what only the owner knows: a fact about the owner's
  own instance, a change to how stored money data is booked or corrected, the
  scope, the non-goals, and the project's public announcement. The agent
  decides the rest with its reason, and a comment from the owner changes it.
  Each PR opens with what the owner has to do. *Why:* a question that the
  agent could answer still costs the owner a read.

### 2. The sprint PR

- A fresh agent session builds the plan of a planning PR on one branch, test
  first, with one commit or a small group of commits per issue. *Why:* a
  session that did not write the plan finds its gaps. On an order in the
  session the agents of the stories are the fresh readers.
- The session hands each story to an agent with a fresh context and reviews
  the result. It keeps its own state in the plan and the PR, because both
  outlast its memory.
- A sprint has about 80 commits at most, the fixes from its review included.
  A plan that expects more becomes two sprints. *Why:* GitHub refuses to
  rebase-merge more than 100. A larger diff introduces more defects, so each
  lane is reviewed when it is done and not all of them at the end.
- All gates run once before each push, and in CI on every push. Between
  pushes, a commit runs the tests that its change touches, and a story runs
  the tests of the app-wide rules as well. *Why:* a full run is so long that
  nobody kept the rule of one per commit.
- Once the first slice of visible work runs, the session shows screenshots of
  it on the PR and goes on. The slice asks nothing: a comment changes it,
  silence adopts it, and the PR does not wait. *Why:* a design board, which
  draws a screen before its code, shows no behavior, and a finished PR once
  stood still because its slice had been put as a question.

### 3. The closing act

- Before the owner sees the result, agents in several roles must review it: at
  least one looks for wrong results, one for edge cases, and one walks through
  the app as a user on synthetic data. A briefing on the PR tells the owner
  what changed, where to look and which trade-offs are deliberate.
- The review covers the diff and what the diff changes, with at most five
  findings from each role. A second pass checks the fixes of S1 and S2
  findings (defined below) and records nothing new except an S1. The fix of an
  S3 rests on its own test. An audit of older code is planned as work of its
  own. *Why:* the reviews recorded more than the sprints closed, and most of
  it was older than the sprint.
- Every finding carries a severity. A small finding on a surface that the PR
  changes is fixed on the branch, at any severity, when the spec holds the
  answer. Any other is recorded at once, and its severity decides where, never
  whether:
  - **S1:** a figure, a booking, a stored record or a derivation from the
    ledger can be wrong, a security boundary can be crossed, or a gate does
    not check what it claims. It becomes an issue at once, even when it is
    older than the sprint.
  - **S2:** a defect that the operator or the agent meets in normal use, such
    as a crash, a flow that cannot be completed, a flaky test or a figure that
    two surfaces state differently. It becomes an issue when the diff reaches
    that code, and otherwise a line on its screen's polish list.
  - **S3:** polish, such as wording, spacing or dead code. It becomes a line
    on that list.
- A polish list is one issue per screen. A story that touches the screen fixes
  its lines, or a planned pass takes the screen as one story with one test for
  all of its lines. An older S2 waits until then, and its fix has its own
  test. *Why:* a missing space had cost a whole story, like a wrong figure.

### 4. Acceptance

- The owner reviews the behavior against the briefing, not the lines of code,
  and feedback is fixed on the same branch. The merge is the acceptance. An
  agent merges only what the owner told it to merge, with every check green.
- A sprint PR is merged by rebase, a small PR with one concern by squash.
  *Why:* `main` takes no merge commits, and in a squashed sprint no single
  issue can be read, found by `git bisect` or reverted.
- Before the merge, the agent folds mechanical fix-ups into the commits that
  caused them. An empty diff against a backup proves that the content is the
  same, and the gates run on the last commit. The substantive fixes from the
  review stay, because they show what it changed.

### 5. The close-out and the release

- Every sprint ends with a retrospective and its close-out records. They are
  the last commits of the sprint PR, not a PR of their own. They are short,
  the retrospective at most one page, because every planning session reads
  them. The CI run and the release that follow the merge are recorded in the
  next planning PR.
- The defects that the sprint itself introduced are counted apart from older
  ones. No goal of a sprint counts open issues, because honest filing could
  then break it.
- A version is named by its month, `YYYY.M.N`, where `N` counts up within the
  month. It says when a build shipped, not what it is compatible with. For
  that, every release names the version of the API contract.
- A push to `main` that changes what ships makes an annotated tag and a
  release in one job; any other push makes none. *Why:* the agent's credential
  cannot push a tag, so releases had waited for the owner, and a tag that a
  workflow makes starts no second workflow. A version tag that the owner
  pushes by hand still becomes a release.

### The fix lane

A defect, or a surface that behaves differently from what was decided or from
before, does not wait for a sprint. One small PR corrects it, with the failing
test first and all gates, but without a plan, a closing act or a close-out. It
may not carry a new feature, a migration, risk-tier work (see below) or a
change to a recorded decision, and it stops at one theme and about 15 commits.
*Why:* a repair that one sentence could name took two days and a sprint.

### What stands in for the human read

- **Compensating controls:** the quality gates and the tests of the money and
  import rules replace the owner's read of the code. Weakening a gate to get a
  sprint through is a reason to reject it.
- **Risk-tier exceptions:** ledger and money math, security, dependency
  updates, import idempotency and projections were to stay in small PRs with a
  human review, because a walkthrough does not show a silent error there.
  ADR-0036 withdrew that: this work rides the sprint, and the label now asks
  for a deeper review.

## Consequences

- A fix that rides a sprint reaches the owner's instance only at its end. The
  plan cuts one that is needed sooner into an early PR.
- One unfinished story blocks the merge, so it is reverted out of the branch
  and filed, never waited on.
- Each correction costs the owner a merge of its own, and can ship on the day
  it is named.
- A single commit on `main` may be red on a gate that nobody ran for it.

## Amendment: batch PRs are rebase-merged (2026-08-14, owner decision on PR #688)

Step 4 holds it. History is rewritten with `--force-with-lease` only, and once
the PR is offered for the merge, a comment on it names the rewrite.

## Amendment: the merge is the signature, and the tag is the owner's (2026-09-07, owner decision on PR #780)

Step 1 holds the signature. *Why:* a yes, an edit of the status and a merge
had been three moves for one decision. The next amendment replaced the rule on
the tag.

## Amendment: calendar versions made by the Release workflow (2026-10-01, Sprint 17 plan D-11)

Step 5 holds it. Each release is a point to roll back to.

## Amendment: a sprint is two PRs, a planning PR and a sprint PR (2026-10-08, owner decision on the PR that carries this amendment)

Steps 1, 2 and 5 hold it. *Why:* a sprint of several PRs had made the owner
act five times instead of twice. A stack of PRs is an exception that the plan
argues, with at most 90 commits in each, because GitHub refuses to
rebase-merge more than 100. Once the lower PR of a stack is merged, the base
of the next one moves to `main` before its branch is pushed. GitHub does not
say when `main` moves, so the session rebases before each closing act and
before it offers the merge.

## Amendment: a closing act reviews its diff, and every finding carries a severity (2026-11-01, the Sprint 22 planning PR; idea I14)

Step 3 holds it, and step 5 the count of a sprint's own defects.

## Amendment: a fix lane, smaller sprints, the gates once per push (2026-11-30, owner decision on the PR that carries this amendment)

Steps 2, 3 and 5 and the section on the fix lane hold it. The limit of about
40 commits withdraws the owner's word of 2026-11-12 against a lower cap. A
design board is for a new surface, a new layout or a genuine choice. A
correction shows screenshots from before and after instead.

## Amendment: the first slice is a look, not a question (2026-12-05, the Sprint 37 planning PR)

Step 2 holds it. The plan settles beforehand what a slice could ask, and where
the build departs from the board, the session decides. A question that only
the owner can answer still holds the PR back, and the retrospective names it
as one that the planning missed.

## Amendment: an order signs, about 80 commits, a merge on the owner's word (2027-01-01, owner decision in the session that built Sprint 45)

Steps 1, 2 and 4 hold it. It withdraws the limit of about 40 commits of
2026-11-30. *Why:* that limit answered a sprint whose reviews all ran at the
end, and it then cut one area into four sprints. The owner asked why the work
could not be one sprint, and that a rule in an agent's way is named and
changed. The two other points write down what Sprints 42 to 44 had done: the
owner ordered them, and their merge, in one sentence, while the record still
said that agents never merge.
