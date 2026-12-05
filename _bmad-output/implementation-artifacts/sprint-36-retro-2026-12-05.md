# Sprint 36 Retrospective — the documentation for humans (2026-12-05)

ADR-0026 step 5 for Sprint 36, written by the implementation session as the
last commits of the sprint PR #1589 (sprint workflow §5). The plan,
`sprint-plan-2026-12-04-sprint36.md`, was adopted by the merge of #1581; the
close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR, branch `claude/inspiring-davinci-bzwkru`, 30 commits with the two
records, against D-4's about 45: 24 build commits, 4 in the closing act and
the two records. The shrink order was not needed. The closing act's 22
findings went into four commits, one per kind of surface (the chrome, the
pictures, the guides, the report), each with its tests. Built by one session (Claude Code on the web) with lens
agents for the closing act.

- **Lane M:** the PostgreSQL 18.7 service image's digest followed its
  rebuild. Declined: decimal 3.2.0 (#1583, as in Sprint 35) and BMAD 7.2.0
  (the owner's silence keeps 6.12.4).
- **Lanes S and R:** the docs tests read the handbook as a set of pages
  (S1); the handbook cut into a look-up page per screen, word for word
  (R1), each in three parts with its rules folded (R2); one navigation per
  language (S2); the page template (S3); a search on the site alone (S4);
  the start pages (S5); a CI job that builds, link-checks and walks the
  site (S6). Every old link lands on its text through a redirect map.
- **Lanes G, F, W:** four guides from installing to the agent (G1–G4);
  every picture in two languages and two themes at 256 colours (F1); the
  features page in the start page's six groups (F2); the README with its
  badges first, one intro and the six groups (F3); a page on writing the
  documentation (W1).
- **The first slice** (D-5) was posted on the PR as a look, not a
  question, as Sprint 35's process finding 1 asked.
- **Closing act:** an accessibility walk, a design critic at 1200, 834 and
  390 px in both schemes and fonts, a correctness hunter that did every
  guide step on a running app, and the German newcomer
  (`uat-sprint36-2026-12-05/`).

## Open

- The app's S1s the hunter met through the targets guide are decided and
  built by Sprint 37: a blank parent's target (#1484, A1) and the view's
  cash target (#1531, A2, L1); the emptied target a save keeps is #1520
  (W1). The guide says what the app does today.
- The older app findings are on the polish lists #1355, #1362 and #1366;
  the site's own on the new #1590.
- Three pages pass D-1's 4,000 words: the API reference (D-6 keeps it),
  the home deployment (G1's full reference) and the sprint workflow.

## Regressions the sprint introduced, counted apart

Twenty-two, all found by the closing act on pages and chrome this sprint
wrote: one S1, fourteen S2 and seven S3. Twenty-one were fixed on the
branch, and one S3 is recorded (#1590).

| Severity | Story | Regression | Now |
|---|---|---|---|
| S1 | G2 | The renamed-account line promised "Decide…" and nothing booked twice; with every row renamed the preview offers "+ Create new" and books the history again. | fixed |
| S2 | G3 | Step 2 said a parent's weight is its children's sum; Wealth gives an empty parent no target. | fixed |
| S2 | G3 | The troubleshooting missed a cash target on a tree without a plan. | fixed |
| S2 | G3 | Step 7 promised the drift as a weight and an amount. | fixed |
| S2 | G3 | Only the drag was named; the tap route was not. | fixed |
| S2 | G1 | No route without Docker. | fixed |
| S2 | R2 | The wealth multiple was findable only in the folded rules. | fixed |
| S2 | S4 | The phone's search panel hid the focus and ignored Escape. | fixed |
| S2 | S3 | "On this page" marked the wrong section after a jump. | fixed |
| S2 | S3, S4 | Small text under 4.5:1; the field's border 1.6:1. | fixed |
| S2 | S4 | The empty status was not rendered, so its count was not heard. | fixed |
| S2 | F1 | The Imports pictures showed a repeat import under captions about amounts. | fixed |
| S2 | S2 | The sidebar opened without the current page in view. | fixed |
| S2 | S2 | The phone menu's chips were staggered; the button looked like a field. | fixed |
| S2 | R1 | The handbook's opening spec text sat on the features page. | fixed |
| S3 | R2 | A fold's marker was read out. | fixed |
| S3 | R2 | One fold around a single-section page; „Imports“ in German. | fixed |
| S3 | G2 | Not every refusal carries the remedy the guide promised. | fixed |
| S3 | G3 | The Allocation tab opens a dashboard the guide did not name. | fixed |
| S3 | G1 | "Sidebar" on a phone, where „Pflege“ is under „Mehr“. | fixed |
| S3 | S3 | The reading time read as the task's duration. | fixed |
| S3 | S2 | "Guides" in the top bar opens one guide, not a list. | #1590 |

Two more were caught by the build session before the closing act and are
not counted: a linked heading under the phone's sticky bar, and a look-up
page's reading time of 45 minutes that counted its folded rules.

## Process findings

1. **The session edited a test file while the gate run read the tree.**
   `docs_test.exs` changed under coveralls; the run passed, but a gate
   result that may not describe the pushed tree is no gate. The edit went
   back and the rest of the sprint drafted in the scratchpad until the run
   ended. *Change:* while a gate run is on, the session writes only
   outside the working tree, or runs the gates on a copy of the commit.
2. **Guides written from the handbook said what the code is meant to do,
   not what the screen does.** The hunter found the renamed-account and
   parent-target sentences by doing the steps; no reading had. *Change:* a
   guide story does its steps and its troubleshooting lines on the demo
   seed before its commit, and the closing act's hunter checks the rest.
3. **D-1's word budget named no method.** "No page longer than about 4,000
   words" counted two ways in this sprint (Markdown or the built page's
   text; with or without the ADRs and the folded rules) gave medians of
   about 250 and 1,100. *Change:* a plan's measure names how it is taken,
   as W1's page does for the reading time (a look-up page's open part).
