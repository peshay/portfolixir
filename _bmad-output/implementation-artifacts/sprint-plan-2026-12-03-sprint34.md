# Sprint 34 — the widgets line up: one content per size, a row's lines shared, a dashboard managed on the screen

**Status: ADOPTED by the merge of the Sprint 34 planning PR.**
The merge is the signature (ADR-0026 step 1, as amended on 2026-10-08). It
signs the decisions below, ADR-0062's amendment of 2026-12-03 (I63's
content per size, the shared lines, „left out, never cut“, and #1567's
rename and delete), and board 01 of
`design-language/mockups/ux-design-2026-12-03-sprint34/`. A fresh
implementation session builds the sprint as **one sprint PR** on the
branch its environment assigns, or `agent/<provider>/sprint-34`.

## What you need to do

1. **Merge, to adopt the plan.** It answers your pick in this session on
   2026-12-03 („Widgets“) and follows the Sprint 33 plan's D-2: Sprint 34
   the widgets, Sprint 35 the four S1 left, Sprint 36 the documentation
   for humans.
   - **Since the last security and architecture review, nothing more
     urgent has come up.** No S1 has been filed after the audit's. The
     four left (#1511, #1512, #1515, #1516) are the ones Sprint 33's D-2
     deliberately put after the widgets. #1484 (a candidate) waits for
     the plan family. Verification basis below.
   - **Your I63 pick stands as recommended**, because #1574 had no
     comment on the boards before its merge:
     - A, one content table per size;
     - A, a row's tiles share their lines;
     - your stored „Überblick“ is not migrated.

     The ADR amendment on this PR writes it down.
2. **Pick on board 01** (`ux-design-2026-12-03-sprint34/01-umbenennen-loeschen--light.png`):
   where rename and delete stand. *Silence adopts A*: both in the edit
   bar, the name stored with „Fertig“, the delete in the app's delete
   dialog. „Umbenennen im Menü oben“ flips it to B.
3. **Look at the first slice when the PR asks** (D-4). Once the shared
   lines and the S per kind run on „Überblick“, the implementation session
   posts screenshots at the desk and at 390 px and names them here. It
   builds only what does not depend on your answer until you reply.
4. **Optional: BMAD 7.** Sprint 33 declined BMAD 7.1 as „the v7 major,
   yours to take“; the repository is on 6.12.4. *Silence keeps 6.x for
   another sprint.* „BMAD 7 nehmen“ makes it M1's last commit, with the
   migration notes read first.

**Not raised:** the compact type on a real phone (Sprint 31's
carry-forward 1, still yours when a phone is at hand); the bridge's
rounding cent (Sprint 32's carry-forward 8, still yours: „Ergebnis
schließt die Brücke“).

**Verification basis:**

- **`main` on 2026-12-03** is at `4e5c9a1`, Sprint 33's close-out (#1575,
  rebase-merged). The calendar release `2026.12.2` was made the same day.
  No PR is open.
- **The open-issue list of 2026-12-03:** 80 open. The S1 among them are
  the audit's four (#1511 R-005, #1512 R-006, #1515 R-009, #1516 R-010)
  and the candidate #1484. The newest issue is #1577 (S2, Sprint 33's
  closing act). No issue has been opened since then.
- **The I63 boards** are in `ux-design-2026-12-03-sprint33-i63/`, and their
  README carries the full content table per kind and size. #1574 merged
  with no review comment on them.
- **#1567** is unchanged since 2026-11-26: rename and delete exist over
  `PUT`/`PATCH`/`DELETE /api/v1/dashboards/:id` and the companion, and no
  screen offers them. `Dashboards.replace_dashboard/3` already takes
  `name` and `layout` with `lock_version` in one write.
  `Dashboards.dry_run_delete_dashboard/2` exists. With no dashboard
  stored, `/` already draws the template „Überblick“ (`dashboard_live.ex`,
  `board/2`).

## State of play, in five lines

1. **Sprint 33 is on `main`**: one price on a day, a booking counts from
   its date, a view's trade costs by its shares, and the three money rules
   at the write.
2. **The widgets work but do not line up**: the footers stand at three
   heights, and the width decides what an S shows (I63, board 01).
3. **The content per kind and size is drawn and picked** (I63, boards 02
   to 05).
4. **A dashboard can be renamed or deleted only over the API**, while the
   boot stores four starters (#1567).
5. **The audit's step 1 is done**; four narrower S1 and the S2 of the
   ledger lane wait for Sprint 35.

## Why this cut

- **One theme: the dashboard reads like the old cards and is the
  operator's to manage.** I63 and #1567 touch the same page, the same
  frame and the same edit mode, and both are layout, not money: a layout
  holds no figure (ADR-0062 §2).
- **About 45 commits, not the whole content table** (D-3). The slots, the
  shared lines and „left out, never cut“ come for every kind, as do every
  S and every M. **The fuller L and XL contents wait** for the next widget
  pass, ADR-0062's amendment's deferred ask:
  - Gesamtwert L's axis;
  - Wertentwicklung L's companions;
  - Tops und Flops L's switch;
  - Beitrag je Position XL's two columns;
  - the longer XL lists of Abstand zum Hoch and Erholer nach Crashes;
  - Bitcoin-Zyklus XL's chart in the tile's size.

  Those tiles still take the shared title and footer lines from the frame
  in G1. *Why this half:* the S and M tiles are the rows that look
  „zusammen gebröselt“ (the first rows of „Überblick“); an L stands alone
  in its rows.
- **Left out, and why** (each flips by naming it):
  - the four S1 and the ledger lane's S2 with #1577: Sprint 35, by Sprint
    33's D-2;
  - „Kennzahlen“ overlapping „Gesamtwert“: the next widget pass, because
    removing a size needs a stored-item migration;
  - the widget polish lines no story here touches (Crashes im Vergleich's
    English head, the gallery's theme cards, the snapshot comparison's
    help text, Wertentwicklung „Zeile“'s SVG text): they stay on #1358.

## Lanes (one PR: M, G, C, E, then the docs)

**Lane M, maintenance (first; risk tier for its bumps, ADR-0036).**

| Story | Source | What it does | Commits |
|---|---|---|---|
| M1 | the standing rule; Sprint 33's retrospective | **the version check**: Hex, npm, Elixir/OTP, the PostgreSQL image, BMAD core and the external modules. `ecto_sql` 3.15 gets its changelog read and lands in a commit of its own, or is declined with the reason. BMAD 7 only on „BMAD 7 nehmen“ (item 4). Each bump is its own commit; what is declined goes into the retrospective with its reason | 1–3 |

**Lane G, the grid's lines** (ADR-0062's amendment of 2026-12-03, points 2
and 3; boards 03 and 05 of the I63 set).

| Story | What it does | Commits |
|---|---|---|
| G1 | **a row's tiles share their lines.** Each 7rem grid row carries the tracks title, figure, line, companions and rest. A grid tile (`Widget.frame`) is a subgrid over its rows' tracks, and its parts carry `data-slot` (title, figure, line, companions, body, footer), so tiles that start on one row share their title, figure and line, and tiles that end on one row share their footer. A body does not size the tracks (`contain: size`). „Zeile“ is untouched; under 720 px each tile places its own slots in the same order. **Red first:** a new browser walk `test/browser/dashboard_lines.js` on the review seed's „Überblick“ and „Rücksetzer“. At 1200, 834 and 760 px, in Inter and DejaVu Sans, it measures the tops of the title, figure and line of the tiles that start on a row, and the footers of the tiles that end on one, to ±1 px. Today it fails on the footers (board 01: 161, 183 and 183 px) | 3–4 |
| G2 | **left out, never cut.** Parts of a line and companions wrap away whole, and whole slots and table columns drop by container query in the content table's order. `text-overflow: ellipsis` is allowed only on a name slot. **Red first:** the same walk at the three widths and at 393 px fails any element outside a name slot whose text is clipped or ends in „…“, which today's „Nicht in der Summe: 3 V…“ does. #1358's „Gesamtwert L and M at 393 px: the footer note is clamped“ is fixed here and pinned | 2–3 |

**Lane C, the content per size** (the amendment's points 1, 4 and 6; board
02 and its README's table, which `DESIGN.md` takes over in Lane D).

| Story | What it does | Commits |
|---|---|---|
| C1 | **the four new M's in the registry**: `data_quality`, `due`, `off_target` and `movers` take `M`, and the catalogue (`GET /api/v1/widgets`) lists it. Contract entry; the companion's text is unchanged, because it names the families, not each kind's sizes. **Red first:** the catalogue test for the four kinds | 1 |
| C2 | **S at every width**, for every kind with an S (Gesamtwert, Datenqualität, Fällig, Abseits des Ziels, Wertentwicklung, Tops und Flops, Snapshots, Klumpenrisiko, Kennzahlen, Verrechnungskonten): the figure, its line, the miniature course or one companion, and one link, as the table names them, at 1200 px as at 760 px. The width-dependent branches of the amendment of 2026-12-02, point 5, go away: this amendment generalises that point. **Red first:** one LiveView test per kind asserting its S slots and that no list renders in an S; the walk's S at 1200 shows the short form | 3 |
| C3 | **the new M's drawn**: Datenqualität M (the counts by severity, the three most severe as counted lines, and „Prüfen“ linking to the list, which fixes #1358's „Hidden finding“); Fällig M (the next three dates with their securities); Abseits des Ziels M (the plan, and the three largest drifts in pp); Tops und Flops M (the three highest and three lowest price returns with their bars). Every figure comes from the read the kind already makes (ADR-0062, Ladder). **Red first:** a LiveView test per kind and size on the review seed's figures | 3–4 |
| C4 | **M companions**: Gesamtwert M takes the period's result, IRR and cash quote, which the overview read already serves (the old strip's cells). Snapshots M takes the frozen holdings' return, the costs since, and what is left out. Kennzahlen M places its figures in the slots, which fixes #1358's „cuts its TTWROR and IRR figures at the tile's bottom“. If a companion is not in the kind's read, the story stops and says so on the PR: a widget adds no figure. **Red first:** the figures asserted per tile; the walk catches the cut at the bottom | 2 |
| C5 | **the template „Überblick“** as the amendment's point 4 sets it: Gesamtwert M with Datenqualität S and Abseits des Ziels S, and Fällig M and Snapshots M. A stored copy is unchanged; the gallery gives the new layout. **Red first:** the template's layout test, and a test that a stored „Überblick“ keeps its items after the release's boot | 1 |

**Lane E, the dashboard managed on the screen** (#1567; the amendment's
point 5; board 01 A).

| Story | What it does | Commits |
|---|---|---|
| E1 | **rename in the edit mode**: a „Name“ field in the edit bar of a stored dashboard, prefilled. „Fertig“ sends name and layout in one `replace_dashboard/3` with the edit's lock_version, and the stale path stays as it is. „Zurücksetzen“ restores the name. A refused name is a field error, and nothing is stored. The top bar and the menu show the new name. **Red first:** a LiveView test that renames and saves, one that resets, one with a 61-character name, and one where a stale save keeps the typed name | 2 |
| E2 | **delete with the app's delete dialog**: „Dashboard löschen …“ is the bar's last button (danger). `DeletePreviewDialog` gains the kind `:dashboard`, whose subject is the name, the count of widgets and, where one is recorded, the template's name. The dialog reads the dry run, and the delete is held to it. Afterwards the page navigates to the menu's first dashboard, or to `/`. A template shows neither button. **Red first:** a LiveView test that deletes a starter and finds it neither in the menu nor back after the boot task runs again; the dialog's lines; the held delete refusing a changed answer; the focus on cancel | 2–3 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | **`DESIGN.md`** takes over the content table, the slots, the shared lines, „left out, never cut“, and the edit bar's name field and delete. The I63 boards' README is then a pointer. **The product documentation** in English and German says what each size shows and how a dashboard is renamed and deleted. The release note names the catalogue's new M | 1–2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **A row's tiles share their lines.** On the review seed's „Überblick“
   (a fresh copy from the gallery) and „Rücksetzer“, at 1200, 834 and
   760 px, in Inter and DejaVu Sans:
   - the title, figure and line of the tiles that start on one row stand
     within ±1 px;
   - the footers of the tiles that end on one row stand within ±1 px.
2. **Nothing but a name is cut**, at those widths and at 393 px.
3. **A size means one content at every width.** Every kind's S shows its
   table's slots at the desk as on the narrower grid, and the four new M's
   and the M companions draw from their kinds' existing reads.
4. **A dashboard is renamed and deleted on the screen.** A deleted starter
   stays deleted, and both actions are journaled as the API's are.
5. **No figure moves**, and no computation version or migration is needed;
   the catalogue's contract entry is the only API change.
6. **Every gate by registration; the regressions the sprint introduced are
   counted apart, and none is an S1 at promotion.** The first slice is
   shown running before the rest is built on it (D-4).

### D-2: after this sprint (recommended, unchanged from Sprint 33's D-2 and D-3)

- **Sprint 35:** the four S1 (R-005, R-006 with the merge previews' form;
  R-009, R-010 on R-002's cut), N-03's preview amounts, the ledger lane's
  S2 (N-05, N-06, N-22), #1577 and R-035's pins: the audit's step 3.
- **Sprint 36:** the documentation for humans (I36, I37, the product
  documentation cut into pages, perhaps I52). Its screenshots then show
  the widgets as they stay.
- **The next widget pass after that** gets this amendment's deferred L and
  XL contents, „Kennzahlen“'s overlap, Cashflow, Steuer and Prognosen
  (Sprint 32's carry-forward 10), and I60 behind ADR-0063.

**To flip:** „erst die restlichen S1“ (Sprint 34 becomes the S1 remainder
and this plan moves to Sprint 35), or „Doku vor den S1“.

### D-3: one PR, about 45 commits (recommended)

Build commits: M 1–3, G 5–7, C 10–11, E 4–5, D 1–2, so about 25. The
closing act runs at about 0.7 per build commit on new surfaces, which is
Sprint 32's measure, so about 18. The close-out and the retrospective add
2. That makes **about 45**, Sprint 33's planned size, and no stack.

**Shrink order** if the count passes 50 at the closing act (cut from the
top, and name the cut in the briefing):
1. Tops und Flops M waits.
2. Snapshots M's companions wait.

**Never cut** G1, G2, C2, C5, E1 or E2. **To flip:** „alles aus der
Tabelle jetzt“ (the deferred L and XL contents join as a second stacked
PR, about 70 in all).

### D-4: the order of the work, and the first slice (recommended)

1. M first.
2. Then G1, C1 and C2 on „Überblick“: this is **the first slice**. When
   it runs, the session posts screenshots of „Überblick“ and
   „Rücksetzer“ on the PR, at 1200 and 390 px, DE locale, light and dark,
   names them under „What you need to do“, and goes on only with what
   does not depend on the answer: E1 and E2, which share no code with the
   tiles' content, and G2.
3. Then C3, C4 and C5.
4. Then D1.
5. Then the closing act and the close-out.

At most two story agents run tests at once (Sprint 30's carry-forward
3). Every story commit names the test it saw red first and the reason
(Sprint 32's carry-forward 5). The orchestrator runs `mix gettext.extract
--check-up-to-date` after combining any two streams (carry-forward 3), and
no gate ships with a baseline or an exemption.

### D-5: the closing act and the UAT (recommended)

**The lenses.** A correctness hunter and an edge-case hunter over G, C and
E. A **design critic** against boards 02 to 05 of the I63 set, board 01
of this set and `DESIGN.md`, at the four widths, in both fonts and both
themes. An accessibility pass over E: the field's label and error, the
dialog's focus, and the live region's sentences. M's bumps get their own
verification pass (ADR-0036).

**The UAT persona** walks the review seed at 1200, 834, 760 and 393 px:
- it opens a fresh „Überblick“ from the gallery;
- it renames and deletes a starter;
- it reads every S and M against its row.

**Its „before“ walk** of `main` runs in a checkout with its own `deps`
(`mix deps.get` there), or before Lane M lands. *Why:* this is Sprint
33's process finding 3, where the before-walk could not compile against
the sprint's lock.

### D-6: no money semantics, so no risk-tier lane beyond M (recommended)

**No figure, booking or computation version moves.** A widget draws a
read that already exists (ADR-0062, Ladder), and C4 stops rather than add
a figure.

**The amendment names the sentences it narrows**, which is Sprint 33's
process finding 1:
- point 3 of the amendment of 2026-11-25 („each size shows more of the
  same“) becomes a table;
- point 5 of the amendment of 2026-12-02 (the short form on the narrower
  grid) becomes the S at every width.

The tests that pin those two sentences today are rewritten in C2, and
their old expectations are named in the commit.

### D-7: the carry-forwards (Sprint 32's list and Sprint 33's findings)

- **Sprint 32's carry-forwards:**
  - 1 and 8: still yours, unchanged.
  - 2 (#1567): Lane E.
  - 3 and 5: D-4.
  - 6 (the persona's widths): D-5.
  - 7 (the recorded S3s): the #1358 lines C3, C4 and G2 touch; the rest
    stay listed (Why this cut).
  - 10: D-2.
- **Sprint 33's process findings:**
  - 1 (an amendment names what it narrows): D-6.
  - 2 (the closing act's ratio): D-3 uses 0.7, the measure for new
    surfaces.
  - 3 (the before-walk's `deps`): D-5.

### D-8: bookkeeping after the merge (the planning session)

- **#1567** gets a comment naming this plan and board 01, and is closed
  by the sprint PR's keyword.
- **The idea row I63** points at ADR-0062's amendment of 2026-12-03 and
  stays `planned` (Sprint 34); it is updated on this PR.
- **One issue for the amendment's two deferred asks** (the fuller L and
  XL contents; „Kennzahlen“'s overlap), with the area tracker #418 as its
  parent where GitHub's 100 sub-issues allow it, filed in the same pass
  (ADR-0043).
- No other new issue: every story has its source.
