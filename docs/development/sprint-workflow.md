---
layout: docs
title: Sprint Workflow
description: How a Portfolixir sprint runs — a signed plan, one sprint PR, the closing act and the close-out — with the reason for each rule.
---

# Sprint Workflow

This page holds the procedures behind `AGENTS.md` at the repository root,
which stays short because it loads into every agent session. Read the part
that applies when you reach it. Every rule names its reason (*Why*) and where
the reason is recorded. When a reason no longer holds, propose changing the
rule instead of following it blindly. Plans, retrospectives and the
close-out log (`sprint-status.yaml`) are in the repository's
`_bmad-output/implementation-artifacts/`.

**The shape, in one line:** a plan the owner signs, one sprint PR that builds
it, and the owner's merge. The signature is the merge of a planning PR or the
owner's order in the session. *Why:* two owner touchpoints per sprint instead
of five ([ADR-0026, amendments of 2026-10-08 and
2027-01-01](../decisions/0026-epic-batch-workflow.html)).

**A sprint is for new work. A correction goes on [the fix lane](#the-fix-lane)**,
which has no plan and no close-out.

## 1. Planning: the planning session and the planning PR

- **A decision gate comes before the build.** An ADR or spec with
  acceptance criteria is signed before the sprint that builds it.
  *Why:* blockers are cheap to resolve in a document and expensive as rework
  in code
  ([ADR-0026](../decisions/0026-epic-batch-workflow.html) step 1;
  E17–E19 retrospective §5).
- **A gate-closing ADR names its asks**, each answered or deferred with a
  reason, and a deferred ask is filed as an issue in the same pass.
  *Why:* one gate's half fell out between the gate and its ADR and survived
  the batch, the closing act and the close-out
  ([ADR-0043](../decisions/0043-a-gate-closing-adr-names-its-asks.html)).
- **A flaky test that cost a gate run has its fix named in its issue
  before the next plan is written**, and that plan schedules the fix for
  the whole class of the flake, not for the one file that failed.
  *Why:* rerunning is not a fix; Sprint 40's `render_async` flake (#1606)
  was the class of #1587 and #1273, each fixed one file at a time, and it
  cost two full gate runs (Sprint 40 retrospective, process finding 3).
- **The merge is the signature.** A planning PR is written as adopted, its
  status naming the PR whose merge adopts it, and opens ready for review.
  The owner merges to adopt or comments to change; a rejected decision is
  removed on the PR before the merge, never merged as "proposed".
  *Why:* a "draft, then edit the status, then merge" round trip was paperwork
  around a decision already made
  ([ADR-0026, amendment of 2026-09-07](../decisions/0026-epic-batch-workflow.html)).
- **An order in the session signs as well.** When the owner orders the work
  ("build it"), the plan and its ADRs are the first commits of the sprint PR,
  written before the first line of code that depends on them, and no planning
  PR is opened. A defect with a written answer needs no decision, so its lane
  may start before the plan is done.
  *Why:* Sprints 43 and 44 were ordered in one sentence, and their two
  planning PRs then waited for nothing but CI; the decisions are read on the
  sprint PR just as well
  ([ADR-0026, amendment of 2027-01-01](../decisions/0026-epic-batch-workflow.html)).
- **The plan opens with "What you need to do"**: the asks only the owner can
  answer, which may be nothing but the merge. Every other choice is made in
  the plan with its reason and flips by a comment.
  *Why:* the owner's attention is the scarcest resource; a decision listed as
  a question costs a read even when silence adopts it
  ([ADR-0038](../decisions/0038-continuous-feedback-and-design-authority.html);
  ADR-0026, amendment of 2026-10-08).
- **A sprint has about 80 commits at most**, the closing act's fixes counted
  in. The plan estimates the count and says which lane goes first if it is
  passed; a plan that expects more is two sprints. Lanes that share no file
  may differ in theme. A stack of PRs (at most 90 commits in each, branches
  named `<its branch>-<lane group>`; `AGENTS.md`, Branches) is the exception
  the plan argues.
  *Why:* GitHub refuses to rebase-merge more than 100 commits, and twenty are
  kept for the closing act and CI. The cap of 40 (ADR-0026, amendment of
  2026-11-30) answered Sprint 31, whose closing act took 58 commits because
  every lens ran after every lane; the lenses run per lane since. What the cap
  did from then on was to cut one area into sprints: „Cashflow“ and the pages
  it replaces were moved by three plans in a row
  ([ADR-0026, amendment of 2027-01-01](../decisions/0026-epic-batch-workflow.html)).
- **A plan that removes a page lists what the page draws and who else reads
  what the page sets**, and the guides that lead through it change in the
  commit that removes it.
  *Why:* Sprint 45's inventory named a widget for every figure of Wealth and
  not that Risk showed the view which only that page could set; a link to a
  new rule would have landed in another view (Sprint 45 retrospective,
  process finding 1).
- **A criterion on time names a portfolio whose base currency is not the
  euro, and a sprint that adds a figure per day, month or year runs the suite
  once on another date.**
  *Why:* „Cashflow“ met its time in euro and took 3.0 s in Swiss francs, and
  one test was right on the day it was written only (Sprint 45 retrospective,
  process findings 2 and 3).
- **The plan counts the closing act by its lenses**: one commit per
  expected finding, about five a lens, and it names the lenses in the
  order they run, a gate lens before the design critic and the UAT
  persona.
  *Why:* Sprint 41's plan counted 0.7 closing-act commits per build
  commit and expected 17; the closing act took 27, because its lenses ran
  after every lane was built and each batch of fixes changed what the
  next lens saw (Sprint 41 retrospective, process finding 3).
- **A surface a decision places is mocked on the planning PR** (see
  [UI changes are mocked first](#ui-changes-are-mocked-first)).
- **After the merge, the planning session does the plan's registry
  bookkeeping** (closures by hand, relabels, filings) **and ends.**
  *Why:* the implementation runs in a fresh session; see below.

## 2. Implementation: one sprint PR

- **A fresh session executes the plan of a planning PR.** It reads the plan
  and the documents the plan names, and nothing from the planning session. On
  an order in the session the same session goes on, and the fresh eyes are the
  agents': each story's brief is written from the plan alone.
  *Why:* "once the spec is complete, start a fresh session to execute it" —
  a filling context degrades the work, and a gap the planning session carries
  in memory only shows in a session that does not
  ([Claude Code best practices](https://code.claude.com/docs/en/best-practices);
  ADR-0026, amendment of 2026-10-08).
- **One branch per PR.** `agent/<provider>/sprint-<N>` (or the branch the
  environment assigns, and for a stack `<it>-<lane group>`), each opened as
  a draft with its first commit. The plan's lanes are commit groups in the plan's
  order; one commit or a small commit group per issue.
  *Why:* a branch without a PR is invisible to the owner and CI does not run
  on it; per-issue commits keep `git bisect` and `git revert` at the issue
  ([ADR-0026](../decisions/0026-epic-batch-workflow.html) step 2 and the
  merge-method amendment).
- **The whole gate list runs once before each push; a commit runs the tests
  its change touches**, and a story adds `test/invariants` and the sweeps
  (Story Workflow). CI runs every gate on every push.
  *Why:* one run of the list takes most of half an hour (the suite about
  ten minutes, the browser job about fifteen), so "every commit passes the
  local gates" was a rule no sprint of ninety commits kept: Sprint 30's
  retrospective records that only the tip was proven. A rule that is not
  kept protects nothing, and the push is where CI checks the same list
  (ADR-0026, amendment of 2026-11-30).
- **The local gate run stops at its first failing step, and a rerun
  starts only when no run of the session's still uses the shared test
  database** (`pgrep` for the session's own `mix` runs before it starts).
  *Why:* in Sprint 41 a gate script went on after its coveralls step had
  failed, into the browser walks, and the rerun's coveralls started
  beside them on the same test database: 89 and then 36 tests failed on
  `query_canceled`, and two runs of most of an hour were lost (Sprint 41
  retrospective, process finding 1).
- **User-visible work is shown running after its first slice, and the
  look asks nothing.** When the first surface of a new screen or layout
  works end to end, the session posts screenshots of the running app on
  the PR (desktop and 390 px, DE locale), names them under "What you need
  to do" as a look, and goes on with all of the work. A comment changes
  the surface, silence adopts it, and promotion does not wait for it.
  Where the build departs from the board (a closing-act correction, a case
  the board did not draw), the session decides with its reason in the PR
  body, beside a before and after. The planning settles what a slice
  could ask: a choice is on the board with its flip phrase, and a fact
  only the owner knows is asked before the plan is written. A question
  that still comes up mid-sprint is one of those `AGENTS.md` reserves for
  the owner; it blocks promotion, and the retrospective names it as one
  the planning missed. The slice is photographed from a commit the
  required checks have passed.
  *Why:* a board shows a picture, not behaviour. The widget dashboards were
  boarded, built and reviewed by four lenses, and the owner's first look at
  the running result came after Sprint 31; Sprint 32 was largely its answer
  (ADR-0062, amendment of 2026-11-25). Sprint 35 then put its slice as a
  question, and the finished PR waited for the answer, which the owner
  judged poor planning (Sprint 35 retrospective, process finding 1;
  [ADR-0026, amendment of 2026-12-05](../decisions/0026-epic-batch-workflow.html)).
  Sprint 37's slice showed a row the layout gate then refused, and its
  pictures were taken twice (Sprint 37 retrospective, process finding 2).
- **The session orchestrates.** Each story goes to a subagent with a fresh
  context and a brief that names its base commit; the session reviews and
  commits the result. Its state lives in the plan and the PR's checklist.
  *Why:* the files survive a compaction and the conversation does not; agent
  worktrees start from `main`, not from the branch, and four Sprint 18 agents
  opened on the wrong base (Sprint 18 retrospective).
- **After a lane's cherry-picks, the session runs `mix gettext.extract
  --merge` once** and commits the result with the lane, not after each
  pick. *Why:* each pick onto a branch that had moved shifted the line
  references of `default.pot`, and four of Sprint 40's fixups did nothing
  else (Sprint 40 retrospective, process finding 1).
- **A lane that changes a shared part looks for its readers.** Before it
  hands over a changed component, class or sentence that other screens use,
  it searches `test/`, `test/browser/` and the stylesheet for the old text
  and class and runs the suite of the web layer.
  *Why:* each of Sprint 46's lanes ran its own tests, and thirteen tests
  elsewhere still read the text or the class a lane had changed; two lanes
  had also given a class the same name (Sprint 46 retrospective, process
  finding 3).
- **Read a gate's exit status directly**, never through a pipe.
  *Why:* three Sprint 19 commits carried stale gettext references because a
  failing check was piped into `tail` (Sprint 19 retrospective).
- **Rebase onto `main` before each closing act and before promotion.**
  *Why:* GitHub sends no event when `main` moves under an open PR (ADR-0026,
  amendment of 2026-10-08).
- **The Story Workflow applies to every story**: the nine test-first steps in
  [Story Workflow](story-workflow.html).

## 3. The closing act

- **Each risk class gets its closing act when its commit group is done**:
  at minimum a correctness hunter, an edge-case hunter and, for user-visible
  work, a design critic against the board and the living spec; a UAT persona
  walks the result on seeded synthetic data at the end.
  *Why:* PR #557 merged cleaner after a multi-role review than stacked small
  PRs did, and visual drift passed every review until a role looked for it
  ([ADR-0026](../decisions/0026-epic-batch-workflow.html) step 3;
  [ADR-0038](../decisions/0038-continuous-feedback-and-design-authority.html)).
- **A closing-act agent that runs the app runs it from a worktree of its
  own**, with its own build directory, as the UAT persona does.
  *Why:* a lens agent's server shared the build directory of the session's
  gate run and answered 500 while the run recompiled it (Sprint 37
  retrospective, process finding 3).
- **After each lens the session checks that no server is left from that
  lens's worktree**, and stops one it finds by its process id.
  *Why:* a lens agent reported its server stopped; an hour and a half
  later the server still held its port and cost the UAT persona's walk a
  port and a database (Sprint 39 retrospective, process finding 3).
- **A closing act reviews its diff and what the diff changes.** Each lens
  reports at most five findings, ranked by severity (below); a re-check
  verifies the S1 and S2 fixes and files nothing new unless it finds an S1,
  and an S3 fix stands on its own test. An audit
  of older code is a lane a plan schedules, with its scope and budget.
  *Why:* the lenses read everything around the diff, so every sprint
  audited the code it passed, with no budget and no end; of Sprint 21's 86
  open filings, 30 said outright that they predate the sprint
  ([ADR-0026, amendment of 2026-11-01](../decisions/0026-epic-batch-workflow.html)).
- **A finding on a surface the PR already changes, small and with its answer
  in the spec, is fixed on the branch**, at any severity. Off the PR's
  surface, the severity decides where it is recorded, never whether:
  - **S1** (a figure, booking, stored record or derivation can be wrong; a
    security boundary can be crossed; a gate silently checks nothing):
    filed as an issue at once, older than the sprint included;
  - **S2** (a defect the operator or the agent meets in normal use: a crash,
    a flow that cannot be completed, a figure contradicted between two
    surfaces, an API answer that misleads, a flaky test): filed as an issue
    when the diff's code reaches it, otherwise a line on its screen's polish
    list;
  - **S3** (polish: wording, formatting, spacing, focus, layout at some
    widths, an accessibility refinement that blocks no task, dead code): a
    line on its screen's polish list.

  One that needs a choice is filed with its recommended answer. Nothing is
  withheld to make a count.
  *Why:* "confirmed findings fixed on the branch" is the closing act's
  point, and filing what the PR could fix grew the backlog by 51 in Sprint 18
  (Sprint 19 plan D-14); filing every finding as its own story made Sprint
  21 file 96 and close 76, while the same reviews found the defects that
  mattered (#1291, #1269, #1292) (ADR-0026, amendment of 2026-11-01).
- **A polish list is one `tracking` issue per screen** ("Polish: \<screen>"),
  a checklist with one line per finding and its source. A story that
  touches the screen fixes the list's lines on its branch; a planned polish
  pass takes one screen at a time as one test-first story, one functional
  test per screen pinning every line it fixes, written first and seen
  failing for each line's reason. An S2 keeps a red test of its own.
  A commit or a PR that fixes a line names the list without a closing
  keyword before its number ("the line „…“ of #1358", never "Fixes
  #1358's …"); the list is closed by hand when its last line is ticked.
  *Why:* a closed record does not remove a defect, so polish is kept, but a
  screen is read, tested and reviewed once instead of once per line
  (ADR-0026, amendment of 2026-11-01). GitHub reads the keyword and not
  the sentence: on 2026-12-04 a commit that fixed one line closed #1358
  with 35 lines open.
- **The close-out counts the regressions the sprint introduced** apart from
  the older findings, and no exit criterion counts open issues. *Why:* a
  count that a sprint's own honest filings can break rewards withholding
  them (Sprint 21 retrospective).
- **The reviewer briefing** says what is new, what changed, where to look and
  which trade-offs are deliberate, with screenshots for UI work.
  *Why:* the owner reviews behavior against the briefing, not lines
  (ADR-0026 steps 3–4).

## 4. Promotion and merge

- **Promote the PR yourself once all four hold** — do not ask:
  1. the closing act has run and every confirmed finding is fixed;
  2. every CI job is green on the head commit, whether or not branch
     protection requires it;
  3. every question put to the owner is answered;
  4. the branch is current with `main`, conflict-free, and you judge it
     mergeable.

  Leave one short comment saying what changed since the draft opened.
  *Why:* the four conditions are the owner's permission, so asking adds a
  round trip on a decision already made; a red required check once sat on
  `main` for a week unnoticed (E17–E19 retrospective §3), and on 2026-11-12
  `main`'s branch protection listed no required check at all, so "required"
  alone would check nothing (the rule review of 2026-11-12). The comment's
  reason is inferred, not recorded: it saves the owner a diff read.
- **A question the work records** (an `OQ-n`, a named follow-up) **does not
  block promotion; a question put to the owner and unanswered does.**
  *Why:* blocking on recorded questions would mean never shipping a document
  honest about what it does not know.
- **Do not flip the status back and forth.** A red check after promotion is
  fixed on the branch; return to draft only when the work needs an owner
  decision, and say why on the PR. Ready for review is not a merge request.
  *Why (inferred, not recorded):* the status is the signal the owner reads;
  flapping turns it into noise.
- **History cleanup before promotion:** mechanical fix-ups fold into the
  commits that caused them; a closing-act fix inside one story's own code
  may fold into that story's commit, since the briefing lists the finding;
  a fix across stories stays a commit of its own; the final tree is
  byte-identical to a backup ref; force-push only with
  `--force-with-lease`. The gates prove the tip.
  *Why:* `main` gets meaningful per-issue commits with unchanged content
  ([ADR-0026, merge-method amendment](../decisions/0026-epic-batch-workflow.html);
  Sprint 18 retrospective). Proving every rebuilt commit was tried in
  Sprint 30 and abandoned; an empty diff against the backup ref is the
  cheap proof that the rebuild changed nothing (ADR-0026, amendment of
  2026-11-30).
- **The owner merges, or says so** — a sprint PR by rebase-merge, a small
  single-concern PR by squash. An agent merges only a PR or a sprint the owner
  named for it in the session, with every check green on the head commit, and
  the PR's "What you need to do" says that it will.
  *Why:* the merge is the owner's acceptance (ADR-0026 step 4), and the word
  can come before the work, as for Sprints 42 to 44; squashing a
  sprint would make `git bisect` land on "the sprint" and break risk-tier
  revertability (merge-method amendment).

## 5. The close-out and the retrospective (inside the sprint PR)

The close-out records are the sprint PR's **last commits before
promotion**, written by the session that did the work. *Why:* everything
after the merge belonged to nobody — trackers outlived their children, the
status file went stale, retrospectives were skipped (E17–E19 retrospective
§3); the session that built the sprint remembers what went wrong (ADR-0026,
amendment of 2026-10-08).

- **Records:** `sprint-status.yaml` (the close-out entry), the
  retrospective, `epics.md`'s FR Coverage Map and Tracker Index where the
  sprint changed them (never a story row), and any readiness summary the
  plan asks for. *Why:* the registry and the work ledger stopped competing
  under [ADR-0042](../decisions/0042-one-planning-structure.html).
- **The records are short.** The retrospective is at most one page: what
  shipped, what is open, the regressions counted, and at most three process
  findings, each with the change it asks for. The close-out entry is at
  most twenty lines (the PRs, their merge, what is carried forward); when
  `sprint-status.yaml` passes 600 lines, its oldest entries move to
  `sprint-status-archive.yaml` beside it. `epics.md` gets a dated
  reconciliation only when the sprint changed a requirement's coverage.
  *Why:* every planning session reads these files. The retrospective grew
  from 1,572 words (Sprint 26) to 5,097 (Sprint 32), and the status file
  to 69,500 words of which 2,900 were data; a finding nobody can find in
  five pages changes no rule (ADR-0026, amendment of 2026-11-30).
- **Issues:** the ones the merge's keywords will close are named in the PR
  body; the ones a keyword cannot reach (invalidated work, trackers) are
  closed by hand with their reason.
- **Two-way coverage check:** an agent-only capability from an earlier
  sprint whose human view has not landed by the end of the next sprint is a
  finding recorded here. *Why:* it gives the coverage deadline in
  `AGENTS.md` a place to be enforced instead of a place to be intended
  (brief addendum, "API and MCP Coverage becomes symmetric").
- **Surface check:** when a read-ergonomics parameter lands
  (`include_positions`, `min_drift`, `fields=`, `since=`, or a successor),
  name every endpoint of its family and which of them carry it. *Why:* FR-37
  shipped on the portfolio scope and skipped the view scope the operator
  uses (#740; feedback triage of 2026-08-27, §0.3).
- **Maintenance lane.** Every sprint reviews available updates for Hex, npm,
  Elixir/OTP, PostgreSQL, BMAD and the external BMAD modules, applies what
  passes the gates as commits of their own, and reports what it deliberately
  did not update, with the reason, in the retrospective (a
  `version-report-*` file only when the list is longer than the page
  allows). It also
  corrects a rule's facts the sprint found wrong — a count, a source, a
  path — each with its evidence (`AGENTS.md`, preamble). *Why:* BMAD
  went two months without an update because nobody owned the question, and a
  habit depends on someone remembering (feedback triage of 2026-08-12, Q1;
  [ADR-0036](../decisions/0036-risk-tier-rides-the-batch.html) item 1 for
  the separate commits).
- **After the merge:** the merge wakes the session; it confirms the merge's
  CI run on `main` and the calendar release the Release workflow made, and
  tells the owner in one line. **A red `main` is reported to the owner at
  once**, with what fails; no merge waits behind it unannounced. The next planning PR records both in its
  verification basis. Every push to `main` that touches shipped code gets a
  `YYYY.M.N` release (annotated tag plus GitHub Release, one job; Sprint 17
  plan D-11); docs-only, test-only and planning pushes make none. If that
  job fails, the owner's fallback is an annotated tag the owner creates by
  hand, which still triggers the Release workflow's tag job. A release is a
  rollback point and a changelog, never an installable artifact.
  *Why:* `0.<sprint>.0` depended on a tag push the agent's credential cannot
  make
  ([ADR-0026, calendar-version amendment](../decisions/0026-epic-batch-workflow.html)).

## Owning a PR

A PR you open is yours until it is merged or closed.

- **Watch it from the moment it exists**, with the event subscription your
  tool provides (Claude Code: `subscribe_pr_activity`); never offer to watch
  and wait for a yes, and never poll with `sleep` or a timer. Unsubscribe
  when the PR is merged or closed, or when the owner says stop.
  *Why:* a session's own timer check-in disabled itself and the watch lapsed
  silently (Sprint 10 retrospective); an offer declined by silence leaves the
  PR unwatched.
- **Every CI failure gets a visible outcome**: a pushed fix, or one comment
  saying exactly what fails and why it is not fixed here. Keep going until
  the checks are green, then say so once. Skip silently only an event that
  echoes your own comment or duplicates one you handled.
  *Why (inferred, not recorded):* a silent event looks exactly like an
  unwatched PR.
- **Resolve conflicts and stale bases** by rebasing or merging `main` and
  re-running the gates; ask only when both sides changed the same logic and
  either choice loses behavior. *Why:* `main` requires a linear, current
  branch, and GitHub does not announce that `main` moved.
- **A failure that reproduces on the base branch is not silently yours:** say
  so once, port a fix that exists, and act when the base recovers. *Why:* an
  advisory published since the last push turns an audit gate red with nobody
  pushing, and a gate that is always red trains everyone to ignore red
  (Sprint 13 retrospective).
- **Never weaken a quality gate** — no lowered threshold, added ignore,
  skipped test or baselined finding. **A time or performance bound** (a
  job's time limit, a test's time bound) **is loosened only after its cause
  is found:** the commit that made it slower is named (timed per commit or
  bisected), an optimisation is tried and its result recorded, and only then
  is the loosening named under "What you need to do" with that evidence.
  Coverage thresholds, ignores, skips and baselines are never loosened.
  *Why:* the gates are the compensating controls that replaced the human
  read ([ADR-0026](../decisions/0026-epic-batch-workflow.html),
  "Compensating controls"; ADR-0036); Sprints 27 and 28 loosened two time
  bounds as "named" under a rule that said never, and the browser job's
  cause was found only afterwards (owner, 2026-11-12: "never" is a strong
  word, but the cause comes first).
- **Never fix outside the PR's scope**; say so on the PR and file it.
  *Why:* every change stays reviewable against its decision (ADR-0022,
  Context).
- **Losing an approval by pushing a fix is an accepted cost.** *Why
  (inferred, not recorded):* a held fix keeps the PR red; an approval is
  given again in one click.

## UI changes are mocked first

A story that adds a surface, changes a layout or puts a genuine choice of
design before the owner gets a **mockup board before the code**. A
correction to a surface that exists (a fix-lane PR, a polish line, a
conformance repair) shows **before and after as screenshots of the running
app** on its PR instead. *Why:* `DESIGN.md` described the `.num` defect in
words for two sprints and it shipped twice anyway, because words about
alignment do not show a reader two columns of proportional digits (Sprint
14 plan D-10, D-11); a picture is still required for every rendered
change. A drawn board for a repair cost more than the repair, and seven
sprints wrote about 124,000 lines of board HTML (ADR-0026, amendment of
2026-11-30).

1. **Options.** A genuine choice shows at least two argued variants with
   one recommended.
2. **Before the code**: a surface a decision record places goes on the
   planning PR; one discovered mid-sprint is boarded before its story.
3. **The recommendation is the default**; a comment naming another option
   changes it; silence adopts it. The story that builds it writes the
   anatomy into `DESIGN.md`, so spec and screen do not drift apart.
4. **A board** is an HTML artboard under
   `_bmad-output/planning-artifacts/design-language/mockups/<pass>/` that
   links the real `priv/static/app.css`, rendered to PNG, with synthetic data
   only. *Why:* it shows the shipped tokens, not an approximation; PNG is what
   a PR comment renders (inferred).
5. **Neither board nor screenshots:** a change with no rendered
   difference — an ARIA attribute that was absent and is now correct, a
   test-only change. "Too small to show" is not the exception; "identical
   picture" is.

The design critic reviews the built surface against its board; a rendered
change that landed with neither a board nor its screenshots is a close-out
finding.

## The fix lane

A defect, or a surface that behaves differently from what was decided or
from how it behaved before, is corrected outside a sprint: the owner (or an
issue, or a polish list) names it to a free session, and the session
answers with one small PR.

- **What it keeps:** the failing test first, seen failing for the defect's
  reason (Story Workflow steps 1 to 4); the whole list of Required Local
  Checks once before the push, and CI green; API, MCP and user docs
  reviewed when the visible behaviour changes; every Hard Rule of
  `AGENTS.md`; the owner's merge, by squash.
- **What it leaves out:** the planning PR, the board (before/after
  screenshots of the running app instead), the closing act's lenses, the
  retrospective and every registry entry. The PR body is the record: what
  was wrong, the test that pins it, the screenshots, the issues it closes.
- **What it may not carry:** a new feature or capability; a database
  migration; risk-tier work (ledger and money math, import idempotency,
  projection semantics, security, dependency updates); a change of a
  decision an ADR records. Any of these is a sprint's, or the plan cuts it
  into an early PR as ADR-0026 already allows.
- **Its size:** one theme (one screen, or one defect across screens) and
  about 15 commits. A fix that grows past that stops and says so; the rest
  is planned.
- **Several fixes on one screen are one PR**, and the session reads the
  screen's polish list first and takes the lines its change touches.

*Why:* no path existed for a correction. A one-rule repair owed the plan,
the board, the nine steps and the close-out of a sprint, so corrections
waited for the next sprint or rode one, and a fix the owner could describe
in a sentence took two days. The gates and the failing test are what stand
in for the human read (ADR-0026, "Compensating controls"), and the lane
keeps both; what it drops is the paperwork that sizes a sprint
([ADR-0026, amendment of 2026-11-30](../decisions/0026-epic-batch-workflow.html)).

## Risk-tier attention

Ledger and money math, import idempotency, projection semantics,
security-relevant changes and dependency updates ride the sprint like
everything else, and get:

1. their own commit or commit group, independently readable and revertable;
2. a dedicated verification pass on the invariant at stake;
3. an explicit callout in the briefing: what changed, which invariant
   protects it, which test pins it;
4. the decision gate unchanged: semantics-changing risk-tier work needs its
   ADR signed before the sprint.

*Why:* with one reviewer, separate risk-tier PRs became a queue of unread
micro-PRs, and a silent money or idempotency error is invisible in a
walkthrough
([ADR-0036](../decisions/0036-risk-tier-rides-the-batch.html)). TDD with
exact `Decimal` expectations and every gate green are blocking, not
aspirational.

## Ideas

- **An idea is recorded, not built.** When the owner says "Idee:" or
  "Idea:", or raises something not yet worked out, the session writes it
  into the idea list (`_bmad-output/planning-artifacts/ideas.md`) as said,
  with status `captured`, and touches no code. *Why:* ideas built as an
  agent read them, before their details, screen or kind were settled, were
  built worse than they would have been after one conversation (owner,
  2026-10-27; [ADR-0042, amendment of
  2026-10-27](../decisions/0042-one-planning-structure.html)).
- **Triage is the agent's job, not the owner's.** Before an idea is
  discussed, an agent searches where it is already described (planning
  artifacts, plans, issues), checks it against the ADRs, the scope ladder
  and the non-goals, names its kind (feature, UI, docs, app page, process,
  data), merges duplicates into one row, and sets `triaged`. *Why:* the
  owner's attention is the scarcest resource (ADR-0038), and the
  conversation is shorter when the homework is done.
- **One idea per session goes deep.** A planning session proposes at most
  one `triaged` idea to work through with the owner, and leaves with it
  `worked-out` or with the open question written into its row. A UI idea
  is worked out against a board, as any UI change is. *Why (inferred):* an
  idea discussed between other work is half-discussed.
- **A `no-brainer` skips the conversation.** A triaged idea with one
  obvious answer, inside scope and touching no money semantics, may go
  straight into a plan, which names it as such. *Why:* not every idea needs
  a meeting, and the owner can still flip it on the planning PR.
- **A worked-out idea leaves the list.** It moves into `epics.md` or an
  issue, its row becomes a pointer, and the close-out marks it `built` when
  its sprint builds it. *Why:* the list must never become a second registry
  (ADR-0042).
- **The list is public.** No instance facts, figures or names; an idea is
  stated generically. *Why:* the privacy rules of `AGENTS.md`.

## Issues and the registry

- **Issues are thin pointers**: a title, a one-paragraph scope, links to the
  authoritative ADR or `epics.md` section, and dependencies. Acceptance
  criteria are never copied in. *Why:* copies drift
  ([ADR-0042](../decisions/0042-one-planning-structure.html)).
- **What owns what:** `epics.md` is the requirement registry (inventory, FR
  Coverage Map, Tracker Index, dated reconciliations); the GitHub tracker set
  is the work ledger; `sprint-status.yaml` is the close-out and
  retrospective log; the sprint plan is the execution artifact. *Why:* two
  structures claiming the same job drifted apart (ADR-0042).
- **Filing an issue is bookkeeping, not communication.** What the owner needs
  to know goes in an ADR, a triage document, the plan or the briefing. A
  third party's report is triaged into the next triage document or plan.
  *Why:* the owner does not read the tracker, and a channel that ends in an
  unread place is a defect (ADR-0042, "Who reads what").
- **One topic = one issue.** The issue plus the artifacts it points at are
  the complete specification; a session must not need context from earlier
  sessions. Findings made while working are recorded immediately by their
  severity (see "The closing act"): an issue with its area tracker as
  parent (#416–#420), after searching the open titles, or a line on its
  screen's polish list; an
  idea that is not yet worked out goes into the idea list instead (see
  "Ideas"). *Why:*
  a session's memory ends with it; an issue does not (#321's working
  agreement; Sprint 19 retrospective for the parent and the title search).
- **A `needs-decision` issue carries its recommended answer** and what would
  reopen it if closed. *Why:* the next decision pass is then a table, not
  research (Sprint 20 plan D-4).
- **Name the issues the diff closes with a GitHub closing keyword** and a real
  number — `Closes #675` — so the merge closes them. If the diff closes
  nothing, say so in one clause and why. An issue the diff invalidates rather
  than implements is closed by hand with the evidence; a keyword is only for
  issues this diff finishes. Before opening, ask whether the diff finishes
  something already on the backlog (an ADR or a docs change often does).
  *Why:* issues and trackers stayed open after their PRs merged, and a
  keyword on invalidated work would record "done" for work that never
  existed (E17–E19 retrospective §3).
- **Labels:** `agentic` = implementable autonomously, merged by the owner;
  `needs-uat` = needs the owner's check on real data; `needs-decision` =
  waits for an answer; `tracking` = a tracker with no PR of its own.

## Tool notes

- **Claude Code** reads `AGENTS.md` directly from v2.1.277 on, and only
  while no `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` exists in
  the working directory or above it; a personal `~/.claude/CLAUDE.md` does
  not count. An interactive session confirms it with "no CLAUDE.md found;
  AGENTS.md loaded", and `/context` lists the file. An older version reads
  nothing from the repository: update it. Its PR tools:
  `subscribe_pr_activity` and `unsubscribe_pr_activity` for the watch;
  `update_pull_request` with `draft: false` to promote.
- **Codex** reads `AGENTS.md` directly and stops at 32 KiB. *Why this
  matters:* `AGENTS.md` once grew past that, and Codex never saw its
  security and authorship sections; keep it short.
