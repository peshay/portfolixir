# Sprint 34 UAT persona on the review seed (2026-12-04)

The closing act's walk of the Sprint 34 plan
(`sprint-plan-2026-12-03-sprint34.md`, D-5: "the UAT persona walks the
review seed at 1200, 834, 760 and 393 px: it opens a fresh „Überblick“
from the gallery; it renames and deletes a starter; it reads every S and
M against its row"), against D-1's exit criteria 1 to 4. Every figure is
from the synthetic review seed (`priv/demo/finding_surfaces_seed.exs`);
nothing describes a real person or portfolio.

`first-slice/` and `lane-e/` are the implementation session's pictures
(D-4's first slice, and Lane E); this README covers the `before-*` and
`after-*` pictures and `uat.js`.

## How the walk ran

- **Two databases, two builds.**
  - "Before" is `main` at `6631c32` (the planning merge, before the
    sprint), in a checkout with its own `deps` (`mix deps.get` there;
    Sprint 33's process finding 3) and its own development database,
    seeded with the review seed (`PORTFOLIXIR_BACKGROUND_FETCH=off`).
  - "After" is the sprint branch at `5fd5312`, with the closing act's
    fixes, on a fresh database seeded the same way. A fresh database
    stores the starters of its own release, so the starter „Überblick“
    differs between the two; step 1 reads a copy made from the gallery
    on each.
- **The browser:** Playwright's `chromium-headless-shell`, German, light
  theme, device scale 2, UTC; the app's day was Friday 04.12.2026. At
  1200 × 900, 834 × 1112 and 760 × 580 the pictures are full pages (no
  bar is fixed at the bottom there); at 393 × 852 they are screen by
  screen while scrolling, because the bottom navigation is fixed. The
  images here are reduced to 256 colours to keep the repository small.
  The before set's phone screens overlap by 80 px, which leaves a strip of
  a few lines under the sticky top bar at each seam; the after set steps
  by what is visible under the bar.
- **`uat.js`** made every picture and measured every tile in the browser:
  the tops of title, figure and line of the tiles that start on one row,
  the footers of the tiles that end on one, the links and lists of an S,
  and any text that is clipped or ends in „…“. Run it against a server on
  the seed: `node uat.js http://127.0.0.1:<port> <before|after> <dir>`
  (`STEPS=1,2,3`; step 2 renames and deletes the starter `STARTER`, by
  default „Risiko“).
- **The steps:**
  1. „Neues Dashboard“ → „Überblick“ → „Anlegen“ („Überblick (2)“, since the
     starter exists), at the four widths.
  2. On a starter: „Bearbeiten“, the name field, an empty name and a
     61-character name sent with „Fertig“, a rename stored with „Fertig“,
     „Dashboard löschen …“ cancelled at each width, then confirmed at
     393 px, a reload, and a restart of the server (the starters' boot
     step runs again). After walked it on „Risiko“ and then on
     „Snapshots“ (renamed to „Snapshots und Vergleich“, the pictures').
  3. „Neues Dashboard“ → „Rücksetzer“, at the four widths.

## Exit criteria (D-1)

| Criterion | `main` (6631c32) | Sprint (5fd5312) |
|---|---|---|
| 1. A row's tiles share their lines (±1 px), at 1200, 834 and 760 | „Überblick“'s first row: footers 22 px apart at 1200, 41 px at 834, 40 px at 760; at 834 and 760 figures 25 and 44 px, lines 67 and 87 px apart. „Rücksetzer“: titles within 3 px, footers equal | **passed**: every row of both boards at all three widths, titles, figures, lines and footers at 0 px |
| 2. Nothing but a name is cut, at the three widths and 393 | cut: Gesamtwert S's warning („Nicht in der Su…“, in the edit mode „N…“), Datenqualität S's findings („3 Anleihen auf zwei Preiss…“), Fällig S's footer, Allokation's plan line, Verkaufsrückblick's warning and scope | **passed**: what does not fit is left out whole (Allokation's plan line, Crashes' benchmark, Verkaufsrückblick's scope, Erholer's basis at 760); only names end in „…“ |
| 3. A size means one content at every width | Datenqualität S is a list at 1200 and a figure narrower; Snapshots S is figure + course at 1200 and a two-row list narrower; Fällig S is a list | **passed**: Datenqualität S and Abseits des Ziels S show figure, line and one link at every width; Gesamtwert M, Fällig M and Snapshots M carry the same companions from 1200 to 393 |
| 4. A dashboard is renamed and deleted on the screen; a deleted starter stays deleted; both journaled | not possible: the edit bar is „Widget hinzufügen · Zurücksetzen · Fertig“ | **passed**, with one S3 (finding 1): name field, refusals („Der Name darf nicht leer sein.“, „Der Name darf höchstens 60 Zeichen lang sein.“) with nothing stored, the rename stored („Dashboard gespeichert.“, top bar and menu), the dialog (name, „2 Widgets · Start-Dashboard „Snapshots““), cancel returns the focus to „Dashboard löschen …“, the delete opens „Überblick“ with „Dashboard „Snapshots und Vergleich“ gelöscht.“; after a reload and after a server restart the starter is not in the menu; the audit journal holds `update` (Snapshots → Snapshots und Vergleich) and `delete`, by `owner_ui`, and no write for the refusals |

## Findings

| # | Severity | New in this sprint? | Finding |
|---|---|---|---|
| 1 | S3 | yes (E1) | **A refused name moves the buttons.** The error stands under the field, but it grows the bar: at 1200, 834 and 760 „Dashboard löschen …“ (on the bar's second line) moves down by 21 px for the empty name and by 38 px for the 61-character one, whose sentence wraps to two lines under the field at 1200; at 393 „Zurücksetzen“, „Fertig“ and „Dashboard löschen …“ all move down by 21 px. Pictures: `after-2-name-61-1200.png`, `after-2-name-61-760.png`, `after-2-name-empty-393.png` against `after-2-edit-bar-*`. **Fixed on the branch after this walk** (commit „fix(dashboard): a refused name fills a line kept under the field, so no button of the edit bar moves“): the error's line is kept under the field while it is silent, and the edit bar's walk refuses both names at the four widths with every control held to ±1 px. |
| 2 | S3 | yes, by G1's shared title track | **One wrapped head pushes its whole row** (a line on the polish list #1358). At 834 and 760 the ⓘ or the period mark of „Abseits des Ziels“, „Tops und Flops“ and „Crashes im Vergleich“ still wraps under the title (as on `main`). With the shared lines, every tile of that row now gets the taller title track: Gesamtwert's figure at 760 and „Crash-Chart 📌 1M“'s security line in „Rücksetzer“ at 760 stand under an empty band. The lines agree, as D-1 asks; the space is the cost. Pictures: `after-1-ueberblick-760.png`, `after-3-ruecksetzer-760.png`. |
| 3 | S3 | no (on `main` too) | **Wertentwicklung's axis labels sit on the bands at 834 and 760**: „50.000“, „25.000“ and „0“ are drawn inside the chart with a blue box behind them. Pictures: `before-1-ueberblick-834.png`, `after-1-ueberblick-760.png`. Wertentwicklung L/XL is in the deferred widget pass. |
| 4 | S3 | no (pre-existing; reachable more often now) | **A deleted dashboard's address opens „/“ without a word** (a line on #1358). `/dashboards/<id>` of the deleted starter navigates to the start page silently, as any unknown id did before; with delete on the screen, a bookmark leads there more often. |

**Seen and not counted:**
- The empty space under Wertentwicklung XL's and Allokation und Drift L's content, at every width: the fuller L and XL contents wait for the next widget pass (plan, "Why this cut").
- „Tops und Flops 📌 1W“ and „📌 1M“ in „Rücksetzer“ show the same figures, before and after. The page's own 1W and „lfd. Monat“ give them too, and the 1M crash chart draws a straight line, so the seed holds no close inside the last month for these securities. This is the seed, not the widget.
- „Widget hinzufügen“ shows in the edit bar only from 1000 to 1400 px, before and after. Narrower the catalogue stands open below, by design.
- Names cut with „…“ (securities in Tops und Flops, Fällig, Erholer; a long dashboard name in the menu and the phone's top bar) are allowed by D-1.

## The images

| Before | After | Shows |
|---|---|---|
| `before-1-ueberblick-1200.png` | `after-1-ueberblick-1200.png` | a fresh „Überblick“ at the desk: the old four S against Gesamtwert M with Datenqualität S and Abseits des Ziels S; Fällig M and Snapshots M last |
| `before-1-ueberblick-834.png` | `after-1-ueberblick-834.png` | the tablet: the first row's figures, lines and footers |
| `before-1-ueberblick-760.png` | `after-1-ueberblick-760.png` | the narrow grid (findings 2 and 3) |
| `before-1-ueberblick-393-01.png`, `-02` | `after-1-ueberblick-393-01.png`, `-02`, `-07` | the phone, screen by screen: Gesamtwert, Datenqualität, Abseits des Ziels (before: the stray „· Ansicht Alles · Plan …“ above its figure); after `-07`: Fällig M and Snapshots M |
| `before-2-edit-bar-1200.png`, `-393` | `after-2-edit-bar-1200.png`, `-393` | the edit bar: without and with „Name“ and „Dashboard löschen …“ |
| | `after-2-name-empty-393.png`, `after-2-name-61-1200.png`, `after-2-name-61-760.png` | the refused names (finding 1) |
| | `after-2-renamed-1200.png` | the rename after „Fertig“ and a reload: top bar and menu |
| | `after-2-delete-dialog-1200.png`, `-393` | the delete dialog |
| | `after-2-deleted-393.png` | the page the delete opens, with „Dashboard „Snapshots und Vergleich“ gelöscht.“ |
| | `after-2-reload-menu-393.png`, `after-2-reload-1200.png` | after a reload: neither deleted starter is in the menu |
| `before-3-ruecksetzer-1200.png`, `-760` | `after-3-ruecksetzer-1200.png`, `-760` | „Rücksetzer“ |
