---
layout: docs
title: "ADR-0042: one planning structure — the requirement registry and the work breakdown stop competing"
description: 'A registry holds the requirements, GitHub issues hold the work, and the sprint plan says what is built next. The owner reads five named kinds of document, and issues are not among them. An idea stays in its own list until it is worked out.'
---

# ADR-0042: one planning structure — the requirement registry and the work breakdown stop competing

- **Status:** Accepted on 2026-08-17, amended on 2026-10-27
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0042-one-planning-structure.md)

## Context

Two structures claimed to organize the work: a list of 19 epics, the large
themes of the work, in `_bmad-output/planning-artifacts/epics.md`, and a set
of GitHub tracker issues, each the parent of the issues of one area. They
drifted apart. Most epics listed no stories, while every open issue sat under
a tracker. The planning tool, which reads the epics, recommended a story that
had been put off on purpose.

### Who reads what

The owner does not read the issues, so a result that ends in one never
reaches the owner. That is a defect of the process, not a matter of taste. The
agent reads everything. A report from outside arrives in the public issues.

## Decision

Each structure gets one job: `epics.md` holds the requirements, the issues
hold the work, and the sprint plan says what is built next. Keeping both
structures and only noting their drift was rejected, because it had been noted
five times and nothing had changed.

### 1. `epics.md` is the requirement registry, and stops being a work breakdown

The file is authoritative for the inventory of requirements, the scope
boundaries, the dated notes on what is implemented, and the FR Coverage Map.
The map lists the issues of each functional requirement (FR), and no other
place links a requirement to its work. *Why the file stays:* every review
reads the inventory and the map.

It holds no stories and no detail section for an epic. *Why:* work is filed as
issues, and a copy in the file, kept by hand, would drift again.

A Tracker Index in the file keeps one line for each epic: its name, its
tracker where it has one, and its intent. *Why not in the tracker:* an issue
is never the authoritative text, and some epics have no tracker.

### 2. The GitHub tracker set is the work ledger — an agent artifact, kept on its merits

A unit of work is an issue, and its parent is a tracker. An issue is a thin
pointer: the specification stands in an ADR or in `epics.md`, never in the
issue.

Giving up issues for internal work was rejected, although the owner does not
read them. *Why:* a merge closes an issue through a keyword in the pull
request, commits can refer to it, and a file in the repository cannot take in
a report from outside.

Filing an issue is the agent's bookkeeping and never counts as telling the
owner. What the owner needs to know is written out in a document of section
2a, because an issue number alone does not say it. The agent takes a report
from outside into the next triage document or sprint plan. *Why:* otherwise it
ends where the owner never looks.

### 2a. The owner-facing artifacts are named, so they stop being inferred

There are five, and the list is closed:

- **The triage or analysis document:** the owner confirms or corrects where
  each piece of feedback goes (ADR-0038). Only then are issues filed.
- **The ADRs:** decisions that need a signature.
- **The sprint plan:** what a sprint will do.
- **The briefing on the pull request:** what a sprint did.
- **The idea list:** where an idea stands.

### 3. The sprint lane plan is the execution artifact

Each sprint has one plan. It names the lanes (the sprint's groups of work),
the issues in each, the order they need, the risk-tier work (ADR-0036) and the
questions the sprint must answer. What to build next is read from the plan,
not from the registry or a tool. *Why:* such plans already steered the
sprints, but no record described them.

### 4. `sprint-status.yaml` is retired as a story tracker

The file stays as the log of close-outs and retrospectives, and it has no
story rows. The status of a story is the state of its issue, checked against
the merge commits on `main`. The status of an epic is the state of its
tracker.

The keys `epic-N` and `epic-N-retrospective` stay. *Why:* the format check and
the status view of the planning tool (`bmad-sprint-planning`) fail without
them, and the second key records that the retrospective ADR-0026 requires was
held. The tool is still used for its status view and for its check that the
planning is complete. Its generator is no longer used, because it reads the
epic sections that are gone.

### 5. `#321` closes

That issue was the roadmap index. It is closed by hand with the reason,
because it was overtaken, not implemented. Its working agreement lives on in
the [sprint workflow](../development/sprint-workflow.html) and in `AGENTS.md`.

## Consequences

- Checking the status of a story needs GitHub. Without it, the sprint plan and
  the close-out log are the source, because both record the checked state in
  the repository.
- Tools that look for stories in `epics.md` find only epics. That is accepted,
  because the epic is the unit they need here.
- This record decides where work is written down, not which work is allowed.

## Amendment (2026-10-27): the idea list, the stage before the registry

An idea used to become an issue, which the owner does not read, or was built
as an agent first understood it. Several would have been built better after one
conversation.

1. `_bmad-output/planning-artifacts/ideas.md` is the idea list. It holds every
   idea that is not yet worked out enough to build, one row for each.
2. An idea has one status from a closed list, which the file explains:
   `captured`, `triaged`, `discussing`, `worked-out`, `planned`, `built`,
   `dropped` (with its reason) or `gated` (behind a named decision). An idea
   is triaged once an agent has checked what it touches, where it is already
   described, and what in the ADRs and the non-goals stands against it. The
   mark `no-brainer` on a triaged idea says that it needs no conversation and
   may go straight into a plan.
3. An idea that is `worked-out` moves to `epics.md` or to an issue, and its
   row becomes a pointer. Acceptance criteria are never written in the list.
   *Why:* an idea without a shape is not a requirement yet, and two documents
   with one job would drift apart again.
4. The list is the fifth document that the owner reads (section 2a).
5. The list is public, so it holds no account, record, figure or name from the
   owner's instance. An idea that came with such facts is stated without them.

A planning session proposes at most one idea to work through with the owner.
The close-out of a sprint marks the ideas it built, and a stale row is a
finding there.
