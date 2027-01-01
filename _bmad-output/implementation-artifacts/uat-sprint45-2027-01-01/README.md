# Sprint 45 closing act — UAT walk (the operator), 2027-01-01

The walk of an operator who finds „Vermögen“ and „Cashflow“ gone from the menu,
on the synthetic review seed and, for step 10, on an empty database. The head is
the sprint's branch with this walk's own repairs; Playwright's Chromium, locale
`de-DE`, 1200 x 900 and 393 x 852. Synthetic data only. Pictures at 256 colours.

| Step | 1200 px | 393 px |
|---|---|---|
| 1. Every old address as a bookmark, with a view and with junk | **PASS**, no click: 33 addresses lead on, and a deleted starter is offered anew | the same |
| 2. Dividends this year by month, and last year | **PASS**, 2 clicks, one more for last year | **PASS**, 3 taps |
| 3. Best and worst month, in per cent and in euro | **PASS**, 4 clicks the first time (the widget comes from „Alle Widgets“), then one; one more for euro | the same |
| 4. Did I trade too much last year | **PASS**, as step 3 | the same |
| 5. The money of a sale against 3 % | **PASS**, 2 clicks and the rate | the same |
| 6. A benchmark, one category alone, and back | **PASS with a finding** (F-3): 4, 3 and 2 clicks | the same |
| 7. A booking of January 2022, „mehr laden“ to the end | **FAIL, repaired** (F-1, F-2), 4 clicks; the end after four loads, the focus on the first new row each time | **FAIL, repaired**, 7 taps |
| 8. A currency without a rate: follow, fetch, come back | **PASS**, 3 clicks; the year's total then holds the two payments | the same |
| 9. Another view as the default | **PASS**, 2 clicks | the same |
| 10. An empty instance, every dashboard and page | **PASS with a finding** (F-4): no error, no overflow | the same |
| 11. Ten seconds without a network | **PASS**: said after 5 s, back by itself; a click made meanwhile is lost | the same |
| 12. A rule for one view, one for Everything, from „Risiko“ | **PASS**: each lands in the view the dashboard showed, and the form names it | the same |
| 13. A snapshot, a tax statement, a prediction, and the way back | **PASS with a finding** (F-5); the prediction was recorded over the API | the same |

## Findings

| | Severity | What | What became of it |
|---|---|---|---|
| F-1 | S2, older | In a dialog whose form answers each key the focus jumps to „Schließen“ after the first one: of 125 a quantity holds 1 | fixed, `transactions_page` types it |
| F-2 | S2, older | „Weitere Filter“ of the history folds shut at the first letter or date | fixed, the same walk |
| F-3 | S2 on the phone | The ⓘ of the benchmark comparison covers the line of costs | fixed, `benchmark_picker_layout` |
| F-4 | S2, older | A fresh instance shows four zeros and never the workflow path, which only an unstored Overview drew | fixed on every dashboard, `starters_menu_test` |
| F-5 | S3 | „← Dashboard Risiko“ and „Ohne Buchung möglich“ touch the edge of a phone | fixed, `starter_pages` |
| F-6 | S3 | „Ansicht merken“ keeps the switches still, but at 1000 px the title beside them breaks into lines | fixed after the walk, `closing_act_layout` |
| F-7 | S3 | „Rendite je Monat“ does not say that an account never had a rate; „Gesamtwert“ does | named |
| F-8 | S3 | With over a hundred calls due, one resolved between two loads reads „hit“ under „Due“ until a reload | named |

**As the operator:** I found everything again, most of it nearer than before. What
stopped me was typing: a booking and a filter took one letter and threw me out.
Too far: „Rendite je Monat“ and „Handelsaktivität“ stand only in „Alle Widgets“
until the template „Performance“ holds them. The browser's way back from
„Wechselkurse“ lands at the top of the section, not at the note I came from.

| Files | Step |
|---|---|
| `2-*` | „Erträge“ with 2026 open, by month |
| `6-*` | „Wertentwicklung“ against a benchmark, the ⓘ beside its title after the repair |
| `7-*` | January 2022 found, both dates typed, after the repair |
| `8-*` | the note on the payments without a rate, and its link |
| `10-*` | the empty instance, led by the workflow path after the repair |
| `12-*` | a rule for „Ohne Krypto“, its view named in the form |
