# Sprint 44 closing act — UAT walk (the operator), 2027-01-01

The operator's walk of plan D-5, lens 4 (`sprint-plan-2027-01-01-sprint44.md`),
on the synthetic review seed with a crash benchmark of eight falls and a window
drawn by hand. The head is the branch after lens 3's fixes; Playwright's
Chromium, locale `de-DE`, 1200 x 900 and 393 x 852. Synthetic data only.
Pictures at 256 colours.

| Step | 1200 px | 393 px |
|---|---|---|
| 1. „Dips im Vergleich“ (XL) and the crash chart on a new dashboard | **PASS**, 7 clicks | **PASS**, about 14 taps; the way leads through „Alle Widgets“, as the empty dashboard says |
| 2. Which fell less in most falls, which came back first | **PASS**, no click for the first, one for the second | the same |
| 3. Name a dip, find the name in the widget and the chart | **PASS with a finding** (F-3), 3 clicks on the tab | **PASS with a finding** (F-1) |
| 4. Keep „Erholt“, reload, open a second browser | **PASS**, 2 clicks | the same |
| 5. Say what „5 von 5“ rests on | **PASS**, one click on the ⓘ | the same |
| 6. Is the market in a dip now | **PASS**, no click: since when, how deep, how far below the high today | the same |
| 7. The same facts over the API | **PASS**: 2,178 cells, their counts and the order of the rows agree; 13 catalogue rows were not compared | – |

Step 5 in the persona's words: of the newest six falls, five are finished and
have both prices, and in all of them the security fell less than the benchmark;
it does not say by how much, nor anything about the next fall, and securities
that failed are missing. The seed holds no „4 von 5“.

## Findings

| | Severity | What | What became of it |
|---|---|---|---|
| F-1 | S2, older | The form that names a window opens out of sight and does not say which window it names | #1729 |
| F-2 | S3 | „−5,0% / 7 Tage“ under „Erholt“ reads as a recovery; both are right, and nothing says how they go together | the ⓘ and the handbook say it |
| F-3 | S3, older | A fall that is given a name loses its words on the chart at L where the name does not fit | a line on #1358 |

**As the operator:** the answer stands there without a click, holding up and
coming back are plainly two lists, and the phone's tile reads as well as the
desk's. Too much: at full size on the phone the count starts beyond the right
edge, and „39 weitere · in voller Größe“ looks like a link. The wish, which
securities hold in a dip and which recover well, is answered; the page does not
say what to buy, and should not.

| Files | Step |
|---|---|
| `1-*` | the new dashboard with both widgets |
| `2-*` | „Erholt“, sorted by who was back first |
| `3-*` | the chart and the widget after a dip was named; the Risk tab on the phone after the form opened |
| `4-*` | the kept view after the reload |
| `5-*` | the ⓘ |
| `6-*` | the chart with the running dip, at full size on the desk |
