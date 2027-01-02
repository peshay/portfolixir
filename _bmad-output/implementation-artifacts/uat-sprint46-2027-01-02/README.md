# Sprint 46 closing act — UAT walk (the operator), 2027-01-02

The walk of an operator who builds a dashboard on the closed iPhone Duo, goes on
with it opened, and looks at every starter dashboard at home, on synthetic data
and, for step 10, on an empty database. The head is 858b06767, before this
walk's own repairs; Playwright's Chromium, German, 382 x 580, 951 x 537 (a
finger) and 1470 x 830. Synthetic data only. Pictures at 256 colours.

| Step | 382 px | 951 px | 1470 px |
|---|---|---|---|
| 1. A new dashboard with three widgets, each looked at in two sizes | **PASS**, 22 taps; **FAIL, repaired** (F-1) | not walked | not walked |
| 2. Four widgets on an existing one, the cycle and the falls as a „Zeile“ | not walked | **PASS**, 25 taps | **PASS**, 25 clicks |
| 3. An older fall found and named | **PASS**, 3 taps and back | **PASS** to the form, not saved | as 951 |
| 4. A widget from „Alle Widgets“ onto a dashboard | **PASS**, 6 | **PASS**, 5 | **PASS**, 4 |
| 5. Ten widgets looked at, nothing added, the stored layouts the same | **PASS**, 21 | **PASS**, 12 | **PASS**, 12 |
| 6. The eight starter dashboards | **FAIL, repaired** (F-3, F-5 to F-7) | **FAIL, repaired** (F-3, F-5, F-6) | the same |
| 7. Folded, opened and turned with an entry or the dialog open | **PASS** | **PASS** | **PASS** |
| 8. The privacy mode: every dashboard and all 38 previews, read and copied | **PASS** | **PASS**, dashboards only | **PASS** |
| 9. The dark theme and English | **PASS** | **PASS** | **PASS**, English by a scan of the text |
| 10. An empty instance: every preview says the same true sentence and leads on | **PASS** | not walked | **PASS** |
| 11. „Kennzahlen“ as a „Zeile“ | **PASS** | **PASS** | **PASS** |

## Findings

| | Severity | What | What became of it |
|---|---|---|---|
| F-1 | S2 | On the closed phone the note „… hinzugefügt / Rückgängig“ lies on „Widget hinzufügen“ and „Fertig“ | fixed, `dashboard_edit` and `widget_preview` |
| F-2 | S2, older | A link pressed in the edit mode leaves at once, and what was not stored is gone | #1736 |
| F-3 | S2 | „Dips und Crashes“ counts a window drawn by hand, which „Tiefster“ and „Längster“ leave out: „Ab 10 %“ says 2 where one fall is that deep | fixed, `crash_chart_test` |
| F-4 | S2, older | „Fällig“ prints a month as its first day and a period as a day | fixed, `dashboard_upcoming_test` |
| F-5 | S2, older | „Verrechnungskonten“: a balance without a rate ends 128 px left of the others | fixed, `cash_accounts_test` |
| F-6 | S2, older | „Allokation & Ziele“ shows one portfolio's total under the total of all, both „Ansicht Alles“ | fixed, `allocation_test` |
| F-7 | S2 | „Eigene Regeln“: a name has 75 px on the phone, seven rules take 1,300 px | fixed, `figure_edges` |
| F-8 | S3 | Names cut in „Positionen“, „Beitrag je Position“, „Tops und Flops“ and „Dips im Vergleich“ | the first two fixed after the walk's head; lines on #1358 |
| F-9 | S3 | Links that do not look like links; three ways that stop short of their place | lines on #1358 |
| F-10 | S3 | „Zurücksetzen“ discards, and stands at the page's top and not in the bar with „Fertig“ | a line on #1358 |

**As the operator:** I can finally see what a widget shows before I take it, with
my own figures, and what I get is what I saw. The falls have names, depths and
dates, I named one in three taps, and the Bitcoin cycle is wide enough to read.
What stopped me: on the phone a black note sat on the two buttons I needed, and
once my new widget was gone because I tapped the menu. I stopped trusting
„Anzahl“ when it said two and I saw one, and „Fällig“ when it gave a day nobody
has announced. Too much: „Bestände“ never ends on the phone.

| Files | Step |
|---|---|
| `1-382-before`, `1-382-after` | the note over „Fertig“ (F-1), and over the bar after the repair |
| `2-951`, `2-1470` | the cycle and the falls as a „Zeile“, looked at and then on the dashboard |
| `3-382` | an older fall, its name just given |
| `6-382-before`, `6-382-after` | „Eigene Regeln“ (F-7), and after the repair |
| `8-1470` | the privacy mode over a dashboard |
| `10-382` | the preview of a widget on the empty instance |
