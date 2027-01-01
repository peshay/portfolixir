---
layout: docs
title: Story Workflow
description: Test-first story workflow for Portfolixir contributors.
---

# Story Workflow

Portfolixir changes are developed as small, reviewed stories. Keep story scope
narrow so code, tests, translations, API contracts, MCP tools, and user
documentation stay consistent.

For every user-visible story, use this order:

1. User Story documented.
2. Functional test written directly below the User Story comment.
3. Test failure confirmed for the expected reason.
4. Smallest implementation code written.
5. API coverage reviewed and updated, or explicitly marked not applicable.
6. MCP coverage reviewed and updated, or explicitly marked not applicable.
7. User documentation reviewed and updated when visible behavior changed
   ([writing the documentation](writing-docs.html) says where each part goes).
8. Security audit performed.
9. Required gates run.

Every user-visible change updates user documentation when behavior changes.
Visible copy stays English-first in code and must include German gettext
translations.

The story comment belongs in the relevant test file immediately above the
functional test:

```elixir
# User story:
# As a local portfolio maintainer,
# I want to record a manual buy transaction,
# so that my holdings are derived from auditable local data.
#
# Acceptance criteria:
# - The transaction is stored with Decimal values.
# - The holdings view includes the bought quantity.
test "records a manual buy transaction and updates holdings" do
  ...
end
```

The first run of the new or changed test must fail for the expected reason. The
implementation should then make the smallest change that fulfills the story and
acceptance criteria.

API and MCP coverage is part of the story contract. When a visible function is
added or changed, update `/api/v1` and `mcp-server/` tests and behavior in the
same story, or document why that surface is not applicable.

## Where a test goes

A test belongs to the thing it tests, not to the story that asked for it. The
rules come from the test review of 2026-12
(`_bmad-output/planning-artifacts/test-review-triage-2026-12-22.md`). The layers,
and what each one pins:

| Layer | Pins | Does not pin |
|---|---|---|
| Domain | every rule with its edges, as a table where only input and result differ | the wording or the place on a page |
| Component | what a widget, dialog or row shows for given data: wording, sign, state, both languages | where the data came from |
| API | per route: the shape, one refusal per parser, who may call it | the edges of the rule behind it |
| Page | events, navigation, and one figure against its source | the variants of a figure or a sentence |
| Browser | what needs layout, focus, a pointer or a script | what the page's HTML already shows |
| Gate | one rule of the source, with a violation it must refuse in its own test | an effect that a walk or a domain test can measure |

- **A story names the test file it extends**: the file of the module, page or
  route it changes. A new file needs a new module, page or route; a file over
  about 800 lines or 60 cases may be cut by behaviour, never by date. *Why:*
  only 198 of 1,119 files carried the name of a module, so the next story did
  not find the case it should extend, built the same world again and stated
  the same rule again (the test review, section 1).
- **A rule is varied once, at the lowest layer that can show it**; each layer
  above proves once that it is wired to it. *Why:* 591 cases stood higher than
  their rule needs, and the median one took four times as long as the median
  domain case (the test review, section 3).
- **No test file is named after a story, a sprint, an issue or a review.** A
  review's finding is a row in the file that owns the rule. *Why:* nobody who
  changes the rule finds such a file. A file whose subject is a sprint's
  stored database (`test/portfolixir/seeded_upgrade/`) keeps its name.
- **A look is measured in the browser**, never matched as text in a stylesheet
  or a script. *Why:* 96 gaps in the gates were a text that was there and did
  nothing, most of them of this kind (the test review, section 5).
- **A table of rows carries one story comment, and each row a name** that shows
  in the failure message. *Why:* a comment above every row repeats the same
  sentence; the name says what the row is for (the test review, D-5).
- **A test that goes shows its rule held**: break the rule once and name the
  test that turns red, in the commit that removes or merges the test. A test
  that runs no code of its own names the reading instead. *Why:* a test that
  failed first stands in for the owner's read
  ([ADR-0036](../decisions/0036-risk-tier-rides-the-batch.html)), and that
  must hold for the test that is left (the test review, D-3).
- **What two files need stands once in `test/support`**, and the table in
  `test/support/README.md` says what is there; a test imports it with `only:`.
  *Why:* file after file had its own copy of the German page, the API
  connection and the stored rate, and every copy is one more place to read and
  to change (the test review, section 3).

## What a story's own tests do not cover

Thirteen rules for the story's own run, before the orchestrating session
integrates it. The first four come from a defect that reached integration
or the closing act in Sprint 24 although every story test was green
(Sprint 24 retrospective, carry-forwards 1 to 4); the first was widened and
the fifth added after Sprint 29 (Sprint 29 retrospective, carry-forwards 1
and 2; Sprint 30 plan D-9); the sixth and seventh were added after
Sprint 35 (Sprint 37 plan D-8), the eighth after Sprint 37 (Sprint 38
plan D-8), the ninth after Sprint 38 (Sprint 39 plan D-8), the tenth
and eleventh after Sprint 39 (Sprint 40 plan D-8), the twelfth after
Sprint 40 (Sprint 41 plan D-8) and the thirteenth after Sprint 41
(Sprint 42 plan D-8).

- **Run `test/invariants` and the project-wide sweeps beside the story's
  own tests**: `mix test test/invariants` and `mix test --only sweep`, the
  sweeps being the modules tagged `@moduletag :sweep`, every test module
  that walks every route, template, schema or `lib/**` file
  (`test/invariants/sweep_tag_test.exs` refuses one left untagged).
  *Why:* the invariants and the sweeps are app-wide rules no single
  story's tests restate; a story that built a native date input passed its
  own tests and turned the suite red at integration on two invariants
  (J3), and in Sprint 29 the full suite found three sweep failures after
  one integration and six after another, each a round the story's own run
  would have saved.
- **Stop only what you started, by its process id**, never by a pattern
  (`pkill -f`, `killall`). *Why:* parallel story agents share one machine;
  in Sprint 29 one agent's `pkill -f "mix test"` killed every other
  agent's run.
- **A story that changes what a writer stores searches the whole suite for
  the shape it changes**, `test/portfolixir/seeded_upgrade/` included, and
  runs every test it finds. *Why:* a test far from the writer still
  expected the old shape, and only the orchestrator's full run found it
  (J1).
- **A screen story's test drives the field as the operator does**: a half
  value, Enter, a resize across a breakpoint, a link handed over. A figure
  on the screen is compared with the API answer for the same request, its
  period stated. *Why:* tests that pinned what was rendered passed while
  the screen failed under use; one compared the screen with an API call
  over a different period and passed only because the fixture's figures
  were recent (B2, J3).
- **A gate a story adds gets an attack case in its self-test**: an input
  the gate must refuse, seen refused. *Why:* a schema-budget rule added in
  Sprint 24 measured only the last row and never asked whether a named tool
  was new; it checked less than it said until the closing act gave it an
  attack case (D1).
- **A figure that says what an action will do is pinned to the read after
  the action**, the one the screen names beside it (the balance, the
  holding, the plan's sum), not to the rows the action writes. *Why:* an
  import preview's account line equalled the sum of the bookings the
  confirm wrote, so its test passed, while a set balance after one of the
  rows left today's balance unmoved; only the lens that compared it with
  the balance read found the S1 (Sprint 35 retrospective, process finding
  2).
- **A story that adopts a rule, a cut or a fold lists every path into the
  class and every caller of the old one in its commit body**, and fixes or
  files each in the same lane. *Why:* the stated-cash rule held on a
  create and on a one-currency update while an update that moved a
  cross-currency trade into one currency still passed, and two more folds
  of one merge each turned up a story later (Sprint 35 retrospective,
  process finding 3).
- **A story that adds, moves or resizes a control or a tile on a screen
  runs the browser walks that measure that screen before it commits**
  (`mix test test/browser --only browser`, or the walks its screen names).
  *Why:* a new row passed its own tests and failed the control-bar walk
  in the session's full run, which cost a rebuild of the row and a second
  set of first-slice pictures (Sprint 37 retrospective, process finding
  1).
- **A commit that changes a browser walk runs that walk green before it
  commits, and a red run is read for the assertion it fails on**, not for
  how many failed. A walk's check names how many elements it measured,
  and where its attack shows it can measure one, none fails. A story that
  adds or widens a walk records the walk's time in its commit body.
  *Why:* a walk widened in Sprint 38's closing act was committed without
  its own run and failed on older charts in the next fix's run, and one
  fix was red for another reason than its own (Sprint 38 retrospective,
  process finding 1); a check whose selector a story had removed passed
  on nothing (Sprint 38 retrospective, process finding 2); and the
  browser job reached its time limit in the closing act, where finding
  which walk had grown cost a timing of two branches side by side
  (Sprint 38 retrospective, process finding 3).
- **An edit to a file that holds `gettext` calls runs `mix gettext.extract
  --check-up-to-date` before its commit**, a docs-only edit too. *Why:*
  the extracted references carry line numbers, so a reworded moduledoc
  above a `gettext` call moves them; in Sprint 39 the full gate run had
  started a commit earlier, CI's quality job was the first to see it, and
  the fix came two commits later (Sprint 39 retrospective, process
  finding 1).
- **A rule keyed on a tile's own width is measured on the grid at its
  narrowest** (a window of 694 px, where it begins, and of 951 x 537
  beside the sidebar)
  **as well as off the grid**, and a rule a decision states for both
  narrow classes is checked in both. *Why:* five of Sprint 39's seventeen
  regressions lived where such a rule met the 12-column grid's then
  narrowest dashboards (721 to 880 px), in the two-unit class where the walks
  checked no target, or in a short wide window; the lenses found them,
  the gates did not (Sprint 39 retrospective, process finding 2).
- **A change to the review seed (`priv/demo/finding_surfaces_seed.exs`)
  runs every test that loads it before its commit**: the files `grep -l
  finding_surfaces_seed test/` names. *Why:* the seed is a shared
  fixture, and a test elsewhere pins figures it produces; in Sprint 40 a
  two-depot world added for one story moved a 1Y result and an IRR that a
  dashboard test pins, and only the full gate run found it (Sprint 40
  retrospective, process finding 2).
- **A walk that counts what is shown is attacked with an element that is
  hidden but present** (transparent, in its ground's colour, clipped
  away) **beside one that is removed**, and names each. *Why:* Sprint
  41's two width walks passed every attack their stories wrote, all of
  them `display: none` or geometry, and the closing act's gate lens then
  passed seventeen others, among them transparent text, a `clip-path` and
  a capped tile: the walks counted markup, not what a reader sees (Sprint
  41 retrospective, process finding 2).

Run the required gates before review: the full list in `AGENTS.md` at the
repository root ("Required Local Checks"). It is CI's `pre-commit`, `test`,
`quality`, `advisories` and `browser` jobs, so a branch that passes it passes CI. The six-command copy
this page carried omitted eight of CI's checks, and a batch that skipped two
of them cost a round (Sprint 13 retrospective).

Review user-facing documentation for every story. Update docs when the story
changes routes, screens, labels, setup, API/MCP usage, or visible behavior. For
background-only work, record that user documentation was reviewed and no update
was needed.
