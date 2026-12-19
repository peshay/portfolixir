# Sprint 42 closing act — UAT walk (the operator), 2026-12-19

The operator's walk of plan D-5, lens 5 (`sprint-plan-2026-12-17-sprint42.md`),
on the synthetic review seed (`priv/demo/finding_surfaces_seed.exs`) with the
boot's starters (`Portfolixir.Dashboards.Starters.seed/0`), first on `main`,
then on PR 2's head. Synthetic data only; every figure typed in the walk is
invented.

## Instances

| | Commit | Database | How |
|---|---|---|---|
| **main (before)** | `2af596f` | its own test database, migrated, seeded with the review seed and the starters (five dashboards) | its own worktree; a scratch browser test (never committed) served the endpoint with Bandit and held it open for the walk |
| **head (after)** | `cff88ae` | its own test database, the same seed and starters (seven dashboards: „Steuern“ and „Prognosen“ stored after „Risiko“) | its own worktree, the same scratch test |

Browser: Playwright's Chromium (headless shell, Playwright 1.65.2), locale
`de-DE`, `?locale=de`, colour schemes light and dark, device scale 2 for
the pictures. Widths 393 × 852 and 1200 × 900. Both servers were stopped
after the walk. A full-page picture at 393 px shows the fixed bottom bar
where the viewport ended; that is the picture, not the page.

**How counted.** Step 1 compares, per page and width, every visible German
decimal number in `main` as a multiset (main's page against head's
dashboard), and checks for an element that scrolls sideways
(`overflow-x` with `scrollWidth > clientWidth`) and for text cut with an
ellipsis. Step 3 records where a link lands, whether the form is open and
in view with the focus in its first field, and how many presses of the
browser's back lead to the dashboard again.

Pictures reduced to 64 colours and to half their size (a device scale of 1) for the record.

## Summary

| Step | main | head |
|---|---|---|
| 1. „Steuern“ and „Prognosen“ on the phone and at the desk, light and dark | **PASS** (the pages) | **PASS** (the dashboards; the same 34 and 12 decimals at both widths; F-2's default subject met later) |
| 2a. Switch the tax year | **PASS** (page, one switch, in the address) | **PASS** (each widget for itself) |
| 2b. Switch the taxpayer | **PASS** | **PASS with a finding** (F-2) |
| 2c. Filter the predictions to one author | **PASS** (page-wide) | **PASS** (each widget for itself) |
| 3. „Abrechnung erfassen →“ | **n/a** (no dashboard holds it; the page's disclosure works) | **PASS with a finding** (F-1 for the order form beside it, F-3) |
| 3. „Freistellungsauftrag hinterlegen →“ | **n/a** | **FAIL** (F-1) |
| 3. „Abrechnungen bearbeiten →“ | **n/a** | **PASS with a finding** (F-2, F-3) |
| 3. „Neue Abrechnung erfassen →“ | **n/a** | **PASS with a finding** (F-3) |
| 3. „Neuer Snapshot →“ | **FAIL** (lands at the top; the form is folded about 1300 px down) | **PASS with a finding** (F-3) |
| 3. „Ziele bearbeiten →“ | **FAIL** (Vermögen's allocation tab, no target form) | **PASS** (F-4 on the sibling link) |
| 4. The handbook's predictions link | **PASS** | **PASS with a finding** (F-5) |

## Step 1 — „Steuern“ and „Prognosen“ on the phone and at the desk

Reached through Vermögen's tab bar at 393 and 1200 px, light and dark.

- **main:** „Steuern“ → `/tax`, „Prognosen“ → `/predictions`.
- **head:** „Steuern“ → `/dashboards/6`, „Prognosen“ → `/dashboards/7`.

| Page | Decimals main (page) | Decimals head (dashboard) | Only on main's page | Only on head's dashboard |
|---|---|---|---|---|
| Steuern, Owner · 2025 | 34 at each width and theme | 34 at each width and theme, the same multiset | „Gegen die Abrechnung prüfen“ at the finding; „Hinterlegte Freistellungsaufträge“ with their amounts (the dashboard shows none, see step 3) | each widget's footer „Steuerjahr 2025 · Owner · unabhängig von der Ansicht“ |
| Prognosen | 12 at each | 12 at each, the same multiset | — | a second author/model filter on „Alle Prognosen“ |

No figure differs between the page and the dashboard. Nothing scrolls
sideways inside either dashboard; on main only the page's tab bar does
at 393 px (its strip, by design). No text is cut with „…“. On the phone
the predictions list carries no „Überrendite“ on either side (it is „—“
for open predictions at the desk).

The dashboards open on the period bar („Alles ▾ · 1W … Max · Zeitraum ▾“,
„1J“ pressed), about 280 px of the phone before the first figure, though
none of the four widgets takes a period (their footers say so).

main **PASS**, head **PASS**. Pictures: `1-<393|1200>-<light|dark>-<main|head>-<steuern|prognosen>.png`.

## Step 2 — switch the year, the taxpayer, the author

**Tax year.** main: „2026“ on the page's switch → `/tax?holder=Owner&year=2026`,
both sections follow. head: „2026“ in „Steuerfreier Verkaufsspielraum“
changes that widget only; „Erfasste Abrechnungen“ stays on 2025 until its
own „2026“ is pressed. A reload opens both on Owner · 2025 again, as the
handbook says (never stored). For 2026, with no statement, both sides
print „Steuerfreier Verkaufsspielraum 0,00 EUR“ above „Für dieses Jahr ist
keine Abrechnung erfasst.“ (older, the same on main).

**Taxpayer.** The seed has one taxpayer, so the switch was tried after
step 3 recorded a statement for „Guest“ (2026). main: one switch on the
page, the address carries it. head: each widget switches for itself; with
„Owner“ in the budget and „Guest“ in the statements, each footer names its
own subject (`2-1200-dark-head-taxpayer-split.png`). But from then on
**both widgets open on „Guest · 2025“** — an empty combination — on every
visit (F-2).

**Author.** main: „Agent“ filters the whole page (`?author=agent`); the
table „Nach Urheber und Modell“ keeps only the agent's rows. head: „Agent“
in „Kalibrierung“ gives „0 aufgelöst · 1 offen“ and the agent's rows only,
while „Alle Prognosen“ keeps both predictions; its own „Agent“ leaves one.
The address stays `/dashboards/7`.

main **PASS**, head **PASS** (2b with F-2). Pictures: `2-<w>-<theme>-<side>-year.png`,
`2-<w>-<theme>-<side>-author.png`, `2-393-light-head-taxpayer-guest.png`,
`2-<w>-<theme>-head-taxpayer-split.png`, `2-<w>-<theme>-main-taxpayer.png`.

## Step 3 — each link to a form, a record, back, read it

| Link (widget) | head: lands on | Form on arrival | Recorded (invented) | Back to the dashboard | Read on the dashboard |
|---|---|---|---|---|---|
| „Abrechnung erfassen →“ (Erfasste Abrechnungen), 393 light | `/tax?form=statement&holder=Owner&year=2025` | open, at the top, focus in „Steuerpflichtige Person“ | Guest · 2026 · „Musterbank Nord“ · 30.11.2026, Erträge 1520,40, FSA 1000/1000, KapESt 130,10, Soli 7,16 (commas accepted) | 2 presses; the first reopens the empty form (F-3) | the widgets open on Guest · **2025**, so neither the new statement nor Owner's shows until both are switched (F-2) |
| „Freistellungsauftrag hinterlegen →“, 1200 light and 393 | `/tax?form=order&holder=Guest&year=2025` | open, focus in „Institut“; **neither the taxpayer nor the year is named in the form**, and at 393 px the page's switch is 290 px above the screen | „Musterbank Nord“ 801,00; „Musterbank Süd“ 199,00 — both stored for Guest · 2025, the dashboard's default, not chosen (F-1) | 2 presses (F-3) | the amounts are not on the dashboard; only „Unvollständig: für Musterbank Nord ist keine Abrechnung erfasst.“ for Guest · 2025 |
| „Abrechnungen bearbeiten →“, 1200 dark (after switching both widgets to Owner) | `/tax?holder=Owner&year=2025` | the list; ⋯ → „Korrigieren“ opens the form, half above the screen (older) | Example Bank: KapESt 800,00 → 878,00, Soli 44,00 → 48,29 | 2 presses | the finding „Abweichung 78,00“ is gone — once Owner is pressed in both widgets again (F-2) |
| „Neue Abrechnung erfassen →“ (Verkaufsspielraum, under „Veraltet“), 393 dark | `/tax?form=statement&holder=Owner&year=2025` | open, at the top, focus in its first field | Example Bank · 2025 · 15.01.2026 (figures invented; the app's own check flags „Abweichung 90,00“ on them) | 2 presses (F-3) | budget 2.300,00 for Owner · 2025, after switching (F-2) |
| „Neuer Snapshot →“ (Snapshot-Liste), 393 light | `/snapshots?form=new` | open, scrolled into view, focus in „Name“ | „UAT Jahresende head“, Stichtag 2026-12-19, Alles | 2 presses; the first is `/snapshots?form=new` again (F-3) | the list's first row, „Im Vergleich“ |
| „Ziele bearbeiten →“ (Allokation und Drift, „Überblick“), 1200 light | `/classifications/1?view=total&form=plan` | the Soll-Plan editor, focus on its heading | Stability 18, Quality 18, Growth 62, Global Core 32 („Plan gespeichert“) | 1 press | Stability 18,0 % / −8,7 pp, Growth 62,0 % / −26,9 pp, Global Core −15,8 pp |

**main:** no dashboard holds a tax link (all five checked); the page's
disclosure „Abrechnung erfassen“ opens the form about 950 px down at
393 px and records the same Guest statement. „Neuer Snapshot →“ lands at
the top of `/snapshots` with the form folded at y ≈ 1309; after opening it
by hand the snapshot saves and shows on the dashboard (2 presses back).
„Ziele bearbeiten →“ lands on Vermögen's allocation tab: no target form.

„Ziele bearbeiten →“ stands on „Überblick“ only; „Allokation & Ziele“
holds no such link, and its warning's „Plan auf der Klassifizierungsseite
kürzen“ still opens the classification list (F-4).

Pictures (head): `3-393-light-head-statement-{arrived,filled,saved,dashboard}.png`,
`3-1200-light-head-order-{arrived,saved,dashboard}.png`,
`3-393-<light|dark>-head-order-{widget-scope,arrived}.png`,
`3-393-light-head-back-after-save.png`, `3-1200-dark-head-edit-{arrived,filled,saved,dashboard}.png`,
`3-393-dark-head-newstmt-{arrived,filled,saved,dashboard}.png`,
`3-<w>-<theme>-head-snapshot-arrived.png`, `3-393-light-head-snapshot-{saved,dashboard}.png`,
`3-<w>-<theme>-head-ziele-arrived.png`, `3-1200-light-head-ziele-{filled,saved,dashboard}.png`,
`3-393-light-head-plan-kuerzen.png`. main: `3-393-light-main-statement-{opened,saved}.png`,
`3-<w>-<theme>-main-snapshot-arrived.png`, `3-393-light-main-snapshot-{saved,dashboard}.png`,
`3-<w>-<theme>-main-ziele-arrived.png`, `3-393-light-main-plan-kuerzen.png`.

## Step 4 — the handbook's predictions link

`/predictions?author=agent&model=model-synthetic-1` (the form
`docs/handbook/predictions.md` and `docs/de/handbook/predictions.md`
document) on both sides, 393 and 1200, light and dark: „Agent“ and
„model-synthetic-1“ pressed, „Kalibrierung · 0 aufgelöst · 1 offen · 0
nicht aufgelöst“, only the agent's rows, one prediction („Nordic Timber
Holdings AB, Fällt bis 19.03.2027 · 55 %“). With `&status=resolved` both
say „Keine Prognose passt zu diesem Filter.“ The page reads the same on
main and head; on head its tab „Prognosen“ is marked current and leads to
the dashboard, and nothing in the app leads to this page (F-5).

main **PASS**, head **PASS with a finding**. Pictures: `4-<393|1200>-<light|dark>-<main|head>.png`.

## Findings

| # | Sev. | Where | What | main? | Picture |
|---|---|---|---|---|---|
| F-1 | S2 | „Freistellungsauftrag hinterlegen →“ on „Erfasste Abrechnungen“, 393 px (both themes) | The order form asks only „Institut“ and „Betrag“; it stores under the taxpayer and year of the address, which come from the widget's current — at first default — subject. On the phone the page lands with the scope switch 290 px above the screen, so nothing in view says for whom or for which year. Followed from the dashboard as it opens, it stored two orders for Guest · 2025 without either being chosen or shown. Expected: the form names both (as the statement form does with its two prefilled fields), or shows the scope beside its button. | The form is older (same fields); main opened it in the page under the visible switch. The arrival scrolled past the switch is new. | `3-393-light-head-order-widget-scope.png`, `3-393-light-head-order-arrived.png`, `3-393-dark-head-order-arrived.png` |
| F-2 | S3 | „Steuern“ dashboard, both widgets, every width | Each widget opens on the alphabetically first taxpayer with a statement and the year before today's. Once „Guest“ (2026 only) exists, every visit, and every return from a form, opens both widgets on „Guest · 2025“: „0,00 EUR“ and „keine Abrechnung erfasst“ twice; the statement just recorded and Owner's figures need four presses to read. main had the same default but one switch, kept in the address. Suggested: open on the subject of the latest recorded statement, or let the widget's settings hold a taxpayer. | Older default; the per-visit cost is new | `3-393-light-head-statement-dashboard.png`, `3-1200-dark-head-edit-dashboard.png`, `2-393-light-head-taxpayer-guest.png` |
| F-3 | S3 | Back after a save from a form opened by its address (`form=statement`, `form=order`, `/snapshots?form=new`), 393 and 1200 | The save patches the address with a new history entry, so the first back reopens the same form, empty, focused; the second reaches the dashboard. Easy to read as „not saved“ and record twice. Suggested: replace the history entry on save (`push_patch(replace: true)`). | main had no such links; the snapshot page's back after a save also took 2 presses | `3-393-light-head-back-after-save.png` |
| F-4 | S3 | „Allokation & Ziele“ dashboard, the allocation widget's warning (plan at 105,0 %) | „Plan auf der Klassifizierungsseite kürzen“ still leads to `/classifications` (the list), while L2 now opens the editor at `/classifications/1?view=total&form=plan` from „Ziele bearbeiten →“; and the dashboard named „Allokation & Ziele“ holds no „Ziele bearbeiten →“ (only „Überblick“ does). Suggested: point the warning's link at the plan editor's address. | Older (same link on main) | `3-393-light-head-plan-kuerzen.png`, `3-393-light-main-plan-kuerzen.png` |
| F-5 | S3 | „Prognosen“ dashboard and `/predictions` | The page, the one place whose filter can be linked (D-6, handbook), is reachable on head only by typing its address: the tab bar, the menu and both widgets (whose only links lead to the security) lead elsewhere. On main it was the tab. Suggested: a foot link „Als Bericht öffnen →“ on „Kalibrierung“ carrying the widget's author and model. | New (main reached it by its tab) | `1-1200-light-head-prognosen.png`, `4-1200-light-head.png` |

No S1 met. Also noticed, not counted: the period bar on „Steuern“ and
„Prognosen“, whose widgets take no period (step 1); the stored allowance
orders show on the page only (as the handbook says); for a year without a
statement the budget prints „0,00 EUR“ as its figure, on both sides.

## After the walk

F-1 and F-3 were fixed on the branch before promotion (`fix(tax): the
allowance-order form names its taxpayer and tax year`, `fix(web): a save
from a form's address replaces it in the history`), each with a test seen
red first; the links walk (`widget_links_arrive`) now holds the order
form's „Für … · Steuerjahr …“ line in the window. F-2 and F-4 are lines
on the polish lists (#1366, #1358); F-5 is the pages' deferred ask
(ADR-0062, amendment of 2026-12-17, point 7). The pictures above are of
`cff88ae`, before those fixes.
