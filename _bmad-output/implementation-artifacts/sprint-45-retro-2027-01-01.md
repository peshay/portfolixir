# Sprint 45 Retrospective — everything that was waiting (2027-01-01)

ADR-0026 step 5 for Sprint 45, written by the implementation session as the
last commits of the sprint PR (sprint workflow §5). The plan,
`sprint-plan-2027-01-01-sprint45.md`, was signed by the operator's order in the
session; the close-out entry with every criterion is in `sprint-status.yaml`.

## What shipped

One PR from the branch `agent/claude/sprint-45`, 82 commits against
about 78. Built on the operator's Mac by one session (Claude Code, desktop app)
with a story agent a lane and a lens agent a lens, each in a worktree, a
container and a test database of its own.

- **Our rules:** an order in the session signs a sprint, a sprint takes up to
  80 commits, a draft may be pushed before the full local run; one script runs
  every gate; the scan for invisible Unicode takes 5 s in place of 55.
- **17 open S2 defects** in news, journal and logos, merges and amounts, silent
  screens and long lists, all closed.
- **The agent's surface:** the full tool list from 245,843 to 166,998 bytes, a
  figure's basis short by default, each tool opening with its question.
- **„Cashflow“ is a dashboard** of five sections; **„Rendite je Monat“** and
  **„Handelsaktivität“** are new, with the templates „Performance“ and
  „Einkommen & Steuer“; the history and the predictions open with their newest
  hundred.
- **The pages „Vermögen“ and „Cashflow“ are gone.** Their addresses lead to the
  dashboard that draws what they drew.
- **The closing act:** five lenses, each lens's fixes before the next; the walk
  and its pictures are in `uat-sprint45-2027-01-01/`.

## Open

- **Cut, as the plan's order says:** the sections the four form pages draw a
  second time (Snapshots, Risk, Tax, Predictions); a line on #1358.
- Right after a booking on a ledger of 10,000, „Rendite je Monat“ and
  „Überblick“ take 7 to 11 s, until the background has walked the days again;
  a line on #1358.
- Lines on #1356 (one read for „is anything wrong with my data?“, a period
  without `to`, the findings per portfolio, the indentation of an answer, a fee
  on a set balance, a logo's further hosts) and on #1693.
- The architecture steps of the audit (#1537, #1538, #1540, #1541).

## Regressions the sprint introduced, counted apart

Nine S2 and about a dozen S3, each fixed on the branch before the next lens:

- **Lens 1:** a failed fetch of a replaced feed address recorded on the new one.
- **Lens 2:** a share read a hundred times too small (the short basis left out
  that five percent is „0.05“); a wrong sentence on the trades' totals in the
  contract; a check no test held.
- **Lens 4:** the two new widgets lost their body beside a tile with a figure;
  the comparison of a filtered „Performance“ did not say whose figures it
  prints; long names pushed a figure out of its row.
- **Integration:** a crash of the lines at a view nothing is booked in; a link
  to the rules that opened another view.
- **S3:** time in a base that is not the euro, a first rate booked as a
  month's money without a word, switches of 24 px on a tablet, „Ansicht merken“
  that broke a title, tooltips with the privacy mode's dots.

The last lens, the operator's walk, found four S2 that are older or came from
removing Wealth, two of them in typing: of „125“ a booking's form kept „1“.

## Process findings

1. **What leaves with a page is not only what it draws.** The inventory of
   `/portfolio` named a widget for every figure and every control, and „view
   switcher → the dashboard's scope“ was right for the dashboards. Nobody asked
   which *other* page lived on that control: Risk shows the view the browser
   remembers, has no control for it, and its link named no view at Everything.
   A new rule would have landed in the wrong view. It was found by rewriting the
   guide, whose first step led through the page that was gone. *Changed:* the
   sprint workflow asks the inventory of a page to remove for „who else reads
   what it sets“, and the guides change in the same commit.
2. **A test that is right today.** The register of standing sentences held one
   that names a day, and the suite would have turned red on the next morning,
   on `main`. The suite was run with the clock of the app and of the database
   at the end of a March and of an October. *Changed:* a sprint that adds a
   figure per day, month or year runs the suite once on another date.
   The database's container needs the clock too (libfaketime); a deadlock test
   then fails through its timer, which is the method and not the code.
3. **A lens measures what the criterion names, and the criterion named one
   currency.** „Cashflow“ met its time in euro and took 3.0 s in Swiss francs,
   one rate looked up per booking. *Changed:* a criterion on time names a
   base that is not the euro.
4. **A widget in no template is read by nobody.** Four lenses passed „Rendite
   je Monat“ and „Handelsaktivität“; the privacy tests read them on the day a
   template held them, and named both. *Changed:* that test opens every widget
   in every size. It named one more at once.
5. **A form filled by a walk is not a form typed in.** A walk sets a field at
   once, which a focus lost after the first key survives. *Changed:* the walk of
   the history types key after key, in the booking's form and in the filters.
6. **Shared files are written once.** Eight lanes ran side by side; the German
   catalogue and the contract's entry were written by the integrating session
   alone, from a file of pairs each lane handed over. Neither conflicted. The
   conflicts that came were in tests two lanes extended in one setup.
