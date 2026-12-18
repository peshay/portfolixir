# Sprint 42 — „Steuern“ and „Prognosen“ become dashboards, a link to a form opens it, and the companion speaks MCP 2026-07-28

**Status: ADOPTED by the merge of the Sprint 42 planning PR.** The merge
signs (ADR-0026 step 1, as amended on 2026-10-08):

- the decisions below;
- ADR-0062's amendment of 2026-12-17: what each page holds that no widget
  draws, the rule a page goes by, a form on its page that a widget's link
  opens, the filters of „Alle Prognosen“, and „Cashflow“ a sprint later
  (idea I67's second half, idea I57, #1611);
- ADR-0002's amendment of 2026-12-18: the protocol revisions the MCP
  companion serves, the gate in front of it, and what of the newer
  protocol is not adopted (the owner's ask of 2026-12-18, idea I68);
- board 01 of `design-language/mockups/ux-design-2026-12-17-sprint42/`;
- one rule in the story workflow and two in the sprint workflow, for
  Sprint 41's three process findings (D-8).

A fresh implementation session builds the sprint as **a stack of two
PRs** (D-3): first Lanes M and R, on the branch its environment assigns
or `agent/<provider>/sprint-42`; then Lanes T, P, L and D, on
`<its branch>-pr2`, based on the first. **Lanes M and R are risk tier**
(ADR-0036): M's bumps are dependency updates, and R changes what stands
behind the companion's HTTP door. No figure is computed anew, and no
booking is written differently.

## What you need to do

1. **Merge this PR, to adopt it.** Every choice below is decided, with
   its reason and a phrase that flips it. *Silence adopts each.*
2. **Look at board 01**
   (`ux-design-2026-12-17-sprint42/01-formulare-und-filter--dark.png`).
   It carries the sprint's two choices of design:
   - **① The list „Alle Prognosen“.** *Adopted:* A. The list carries the
     status, the author and the model, each its own and not stored; board
     03 of 2026-12-13 drew the status alone. „Liste nur mit Status“
     flips to B.
   - **② A link to a form.** *Adopted:* A. The form stays on its page,
     and the link opens the page with the form open and in the window.
     „Formulare im Dashboard“ flips to B, a form over the dashboard; that
     needs a decision of its own and a new plan.
3. **Know what moved:** „Cashflow“ becomes a dashboard in Sprint 43, not
   in this sprint, and „Vermögen“ leaves the menu with it. The pages
   (I67's second half) follow in Sprint 44 and the heatmap in Sprint 45
   (D-2). „alle drei“ keeps „Cashflow“ here, as a further stacked PR
   after a recut of this plan with its board.
4. **Know what came in on 2026-12-18, at your word:** Lane R. The MCP
   companion speaks the protocol's current revision, 2026-07-28, beside
   the older handshake it speaks today (ADR-0002's amendment). The sprint
   becomes a stack of two PRs, merged in order: the first is small, the
   maintenance and Lane R in about 11 commits, and the second is the
   dashboards (D-3). „ein PR“ rides Lane R in one sprint PR of about 50
   commits; „Revision später“ takes the lane out of this sprint.

**Two dashboards appear with this sprint:** „Steuern“ and „Prognosen“.
The first start of the release stores each once, after „Risiko“ in the
menu; one you delete stays deleted. **No page goes.** `/tax` and
`/predictions` stay, and the amendment's point 1 lists per page why.

**For an agent nothing moves** unless its client negotiates the
protocol's revision. A client that opens with the handshake reads the
answers it reads today, to the byte; only its `GET` for a stream, which
never carried a message, is answered 405.

**Nothing is asked during the sprint.** The first slice is shown as a look
(D-4).

**Not raised:**
- **Sprint 37's open decision** on #1362 (a built-in tree's page has no
  plan section and so no cash row). It is still yours, unchanged.
- **Three older S2 from Sprint 40's pins**, each for the fix lane: #1607
  (the merge preview's amount column), #1608 (the settlement form's
  prefill off by a cent), #1609 (a late benchmark's start named with two
  dates). Name one to a free session to have it fixed outside a sprint.
- The hyphen-minus in tabular figures (#1357) and decimal 3.2 (#1583).
- BMAD 7. Your silence keeps 6.12.4.
- The test review's pilot (I39, `test-review-plan-2026-12-15.md`): a
  session of its own, not this sprint's.

## The verification basis

- **`main` on 2026-12-17** is at `6f1242a`, Sprint 41's retrospective
  (#1615, merged that day). The calendar release `2026.12.10` was made
  that day.
  - CI on that commit: pre-commit, test, quality, advisories, browser,
    build, compose-smoke, migration-roundtrip, docs-site, deploy,
    human-accountability and calendar-release passed.
  - **On 2026-12-18 one test failed on `main`, by the calendar day**:
    „Fällig“ at M (`dashboard_new_m_sizes_test.exs`), in the local run
    and in CI on the three pull requests opened that day. This PR pins it
    in the test alone (D-7), because no PR passes CI without it.
  - No pull request was open that day. On 2026-12-18 Dependabot opened
    three, each a bump M1 weighs: #1617 (decimal 3.2.1), #1618 (saxy
    1.7.1) and #1619 (Playwright 1.66.0). 61 issues are open. One is
    labelled S1,
    #1614 (two dependency advisories): Sprint 41's M1 fixed it
    (`mix.lock` holds phoenix_live_view 1.2.18 and postgrex 0.23.1, and
    the advisories job is green on `6f1242a`), and nothing closed it
    (D-9).
  - Nobody commented on Sprint 41's first slice.
- **Every finding of this plan was run on `6f1242a`**: a local instance
  on the review seed, its five starters stored by the boot, opened at 393
  and 1200 px, DE locale.
  - **The menu** lists five dashboards („Überblick“, „Bestände“,
    „Allokation & Ziele“, „Snapshots“, „Risiko“). The tab bar of
    „Vermögen“ leads four tabs to their dashboards and three to pages:
    `/cashflow`, `/tax`, `/predictions`.
  - **„Steuern“** has two sections, „Steuerfreier Verkaufsspielraum“ and
    „Erfasste Abrechnungen“, a tax subject and a tax year above them, and
    two forms behind buttons. „Abrechnung erfassen“ has 16 fields; open,
    it is 1,171 px high at 393 px and 552 px at 1200 px.
    „Freistellungsauftrag hinterlegen“ has two. Its reads exist:
    `GET /api/v1/tax/trim_budget` and
    `GET /api/v1/tax/statement_snapshots`. The tax figures are recorded
    from a bank's statement, not derived.
  - **„Prognosen“** has two sections, „Kalibrierung“ and „Alle
    Prognosen“; one bar of author and model filters both, the status
    filters the list; no write. The three filters are in the page's
    address, and the handbook documents the link
    (`docs/handbook/predictions.md`). Its reads exist:
    `GET /api/v1/predictions/calibration` and `GET /api/v1/predictions`,
    which takes `author`, `model` and `status`.
  - **No page opens a form from its address.** „Neuer Snapshot →“ opens
    `/snapshots` at its top; the form's disclosure starts 1,283 px down
    at 393 px and 1,161 px down at 1200 px, in a window 900 px high, and
    is closed. „Ziele bearbeiten →“ opens Wealth's tab „Allokation &
    Ziele“, which holds no target form: targets are edited in the plan
    editor on the classification's page. „Regeln bearbeiten →“ and
    „Vergleichen →“ arrive: the own rules stand first on Risk („Regel
    anlegen“ 179 px down at 393 px), and the comparison is the first
    section of Snapshots.
  - **„Cashflow“** has eight sections in four facets over five reads:
    income, realized gains, „Nach dem Verkauf“ (its own read), external
    flows and costs. Four sections hold a matrix of years by months, and
    each scrolls sideways in its box at 393 px (the appendix has the
    figures). No section is a widget kind; `sale_review` draws the newest
    five trades of the realized read.
  - **The suite opens the pages** from 76 test files (`/portfolio`), 29
    (`/cashflow`), 25 (`/risk`), 15 (`/snapshots`), 14 (`/tax`) and 6
    (`/predictions`).
- **The companion was measured on 2026-12-18**, on `6f1242a`, with the
  SDK's own client and with raw requests, the API's address a closed
  local port:
  - **It answers the older handshake only.** It runs on the SDK's v2
    (`@modelcontextprotocol/server` 2.5.0, `node` 2.1.2). Asked for
    2026-07-28 it answers 2025-11-25; `server/discover` is "Method not
    found"; a client with negotiation on falls back to the handshake,
    over stdio and over HTTP. The full profile lists 183 tools (about
    245 kB) and three prompts.
  - **Its gate answers before the transport:** no token and a wrong
    token 401, a foreign Origin 403. A `GET /mcp` with the token holds
    an event stream open, and a `DELETE /mcp` answers 200.
  - **A copy with two entry points changed speaks both revisions**, on
    the SDK as `main` locks it: the stdio entry made with the SDK's
    `serveStdio`, the HTTP entry with `createMcpHandler` under
    `toNodeHandler`, 10 lines in and 18 out. A
    negotiating client read 2026-07-28 over both transports, with the
    183 tools, the three prompts and the instructions; a client opening
    with the handshake read 2025-11-25 as before; the gate answered as
    before; `GET` and `DELETE` answered 405; the list answers carried
    `ttlMs: 0` and `cacheScope: private`, the SDK's default. The
    companion's 384 tests passed unchanged on the copy, so none holds
    the revision yet.
  - **The SDK's newest release** (`server` and `client` 2.6.0, `node`
    2.1.3, of 2026-12-17) built, passed the 384 tests and `npm audit` on
    a copy. Dependabot has not proposed it yet.
  - **What the revision changes** is read from its changelog as search
    results quote it, from the protocol's blog and release pages, and
    from the documentation in the SDK's installed package. The
    specification's own site did not answer from the planning session.
- **The process change's test was seen red first**:
  `workflow_docs_test.exs` failed on the story workflow's missing
  thirteenth rule, then passed with the three rules written.
- **Not run:** option B of board 01's ② (a form over a dashboard), which
  is drawn; the two photographs under A show today's pages at the place a
  link will open them, reached by hand. For Lane R: the Elixir suite and
  the compose smoke test against the copy, and any client but the SDK's
  own.

## State of play, in seven lines

1. **Sprint 41 is on `main`**: a section is one content on every display,
   a widget's full size opens in place, and its foot leads to a form or
   a worklist only.
2. **Four of Wealth's seven tabs are dashboards** since Sprint 32;
   „Steuern“, „Prognosen“ and „Cashflow“ are still pages.
3. **„Steuern“ and „Prognosen“ are decided and drawn** (ADR-0062's
   amendment of 2026-12-13, point 2; board 03), and their stories were
   worked out in the Sprint 41 plan.
4. **Two of the five links that stayed do not arrive**: „Neuer
   Snapshot →“ lands far above its closed form, „Ziele bearbeiten →“ on
   a tab without one (two lines on #1358).
5. **I67's second half asked for a list per page** before one goes. The
   amendment of 2026-12-17 carries it: no page can go yet.
6. **CI's browser job runs close to its limit of 40 minutes** (38 min
   34 s on this planning PR), and this sprint adds two starters to its
   walks.
7. **The companion answers the older handshake only**, on an SDK that
   serves the protocol's current revision too.

## Why this cut

- **One theme: the tabs whose forms stay on a page.** „Steuern“ and
  „Prognosen“ become dashboards, and a widget that links to a form opens
  it. The second is what the first needs: the tax widgets are the first
  whose page keeps a form of 16 fields behind them.
- **A second, small theme, at the owner's word of 2026-12-18: the
  companion speaks the protocol's current revision** (Lane R). It shares
  no file with the first and serves the other user, the agent.
- **About 50 commits, in a stack of two PRs** (D-3): about 11 for the
  maintenance and Lane R, about 39 for the dashboards. The stack is the
  exception the rule of about 40 allows, and D-3 argues it.
- **Cut, and where** (the rule of about 40): „Cashflow“ as a starter and
  „Vermögen“ leaving the menu go to Sprint 43. *Why:* counted by its
  lenses, as the sprint workflow asks since this PR (D-8), the three tabs
  together come to about 48 commits. And „Cashflow“ is larger than #1611
  says: five reads, eight sections, and four matrices that scroll
  sideways on a phone, which a section may not. That needs a board
  before it is built, and the Sprint 43 planning PR draws it. The
  measurement stands at the end of this plan.
- **Left out, and why** (each flips by naming it):
  - **„Cashflow“ as a starter, and „Vermögen“ leaving the menu**
    (#1611): Sprint 43. „alle drei“ keeps them here, as a second stacked
    PR after a recut with the board.
  - **The pages themselves** (I67's second half): Sprint 44. No page
    holds none of the three things the amendment lists, and what a gone
    page's address answers is that sprint's planning.
  - **A form over a dashboard**: not built. „Formulare im Dashboard“
    asks for it; it needs a decision of its own.
  - **The heatmap and the trading activity** (I60, #1563) with ADR-0063,
    and the themes „Performance“ and „Einkommen & Steuer“: Sprint 45.
  - **„Kennzahlen“'s overlap with „Gesamtwert“** (#1579, ask 2) and a
    security per „Bitcoin-Zyklus“ tile (I66): with Sprint 45 if its count
    allows, else the third widget pass.
  - **The link „Wechselkurse auf Vermögen abrufen →“** of
    „Datenhinweise“ and the two exchange-rate remedies: with the pages
    (the amendment's deferred ask).
  - **The three older S2 of Sprint 40's pins** (#1607 to #1609): the fix
    lane.
  - **The protocol's newer parts beyond the revision** (a question to
    the operator inside a call, long calls as tasks, events, skills, a
    widget in the agent's window, a server card): idea I68, none built
    (ADR-0002's amendment, point 6).

## Lanes (PR 1: M, then R; PR 2: T, P, L, then the docs)

**Lane M, maintenance (first; risk tier for its bumps, ADR-0036).**

| Story | What it does | Commits |
|---|---|---|
| M1 | **The version check**: Hex, npm, GitHub Actions, Elixir/OTP, the PostgreSQL image, BMAD core and the external modules, and from this sprint on the protocol's newest revision beside the one the companion serves (ADR-0002's amendment, point 7). Each bump is its own commit; what is declined goes into the retrospective with its reason. **The MCP SDK's bump comes first** (`@modelcontextprotocol/server` and `client` 2.6.0, `node` 2.1.3), because Lane R builds on it. `decimal` 3.2 stays declined until #1583 has its rule; Dependabot's #1617 to #1619 are weighed here | 2–3 |
| M2 | **The browser job's time** (Sprint 41's retrospective, „Open“). The sections attack of `dashboard_widths.js` walks every section for each of its victims; it walks only the starter that holds the victim, as the row-form attacks do since Sprint 41 (237 s to 155 s there). No assertion of the attack's test changes, and each victim is still named in both fonts. The commit records the walk's time before and after, PR 1's body the browser job's time on CI before the sprint and after M2, and PR 2's body its time at the head. The limit of 40 minutes is not raised: if the job passes 36 minutes at the head, the session narrows the next widest attack the same way and says which. **Red first:** none to see, a walk's speed has no failing test; the attack's own test is the proof, unchanged and green | 1 |

**Lane R, the companion speaks the protocol's revision 2026-07-28**
(ADR-0002's amendment of 2026-12-18). Risk tier: its own commit group,
the verification pass of D-5 and a callout in PR 1's briefing (what
changed, the invariant, the test that pins it). No board: nothing a
person sees is drawn anew.

| Story | What it does | Commits |
|---|---|---|
| R1 | **Both revisions from one definition** (the amendment's points 1 and 5). The stdio entry is made with the SDK's `serveStdio` and the HTTP entry with `createMcpHandler` under `toNodeHandler`, both from the one factory `createPortfolixirMcpServer`; the per-request transport goes, and its own host check with it. A client that negotiates reads 2026-07-28, and a client that opens with the handshake reads what it reads today. The contract's manifest records the move (version 40, no endpoint and no tool, as entry 23 did). **Red first:** the SDK's client with negotiation on reads the current revision over stdio and over HTTP (today the older one on both); `server/discover` answers with the revision, the capabilities and the instructions (today "Method not found"); under each profile both revisions list the same tools, to the definition, and the same prompts; a tool its profile leaves out is refused in both; `stdio-surface.json` is unchanged | 1–2 |
| R2 | **The gate holds for both revisions** (points 2 and 3). The Host guard, the Origin guard, the token gate and its throttle answer a request of either revision as they answer today, before the body is read and before the factory runs. `GET /mcp` and `DELETE /mcp` answer 405. **Red first:** `GET /mcp` and `DELETE /mcp` with the token (today a held stream and 200). The guards' half passes at first sight, because the guards do not move, so **its attack** is its proof: each guard removed in turn, the body's limit lifted, the factory run ahead of the gate, each named by the test | 1 |
| R3 | **A list answer says how long it holds** (point 4): `ttlMs` 300000 and `cacheScope: private` on `tools/list` and `prompts/list` of the current revision. **Red first:** both answers carry the hint (after R1 they carry the SDK's default, 0); the older handshake's answers carry none; two reads list the tools in one order | 1 |
| R4 | **The lane's documentation**, in PR 1 because the dashboards' is PR 2's: `docs/integration/connect-an-agent.md` and its German page (the revisions the companion speaks, that it holds no session, what a `GET` answers) and the release notes' line: a client that negotiates is answered in the current revision, and nothing else moves for an agent | 1 |

**Lane T, „Steuern“ as a dashboard** (ADR-0062's amendment of
2026-12-13, point 2, and of 2026-12-17, point 3; board 03 of 2026-12-13
and board 01 ② and ③ of 2026-12-17). The two kinds are sections
(„Zeile“): their full form is the row, so they show no „Vergrößern“, and
their foot leads to no other view (the additions of 2026-12-15). Both
stand in a new catalogue group „Steuern“ (`tax`).

| Story | What it does | Commits |
|---|---|---|
| T1 | **„Steuerfreier Verkaufsspielraum“** (`tax_budget`, „Zeile“): the page's budget section as a widget over `Tax.holder_summary/2`, the read behind `GET /api/v1/tax/trim_budget`. The tax subject and the tax year are the widget's own switches in its head, not stored, opening where the page opens; `period: none`, `scope: none`; the foot names the year and the subject and says that no view applies. The stale warning's „Neue Abrechnung erfassen →“ leads to `/tax?form=statement` for that subject and year. One content in every class (Sprint 41's rules for a section). The page draws the section with the widget's component, as the four tabs of Sprint 32 do. **Red first:** every figure the widget prints equals the route's for the same subject and year (the test ADR-0062 §1 asks for per kind); a switch to another year changes the figures to the route's for it; two items of the kind on one dashboard keep their own switches; the widget at 393 px shows the figures it shows at 1200 px | 1–2 |
| T2 | **„Erfasste Abrechnungen“** (`tax_statements`, „Zeile“): the statements of the subject and year as rows, over the read behind `GET /api/v1/tax/statement_snapshots`, with the same two switches. „Abrechnung erfassen →“ and „Freistellungsauftrag hinterlegen →“ lead to `/tax?form=statement` and `/tax?form=order`: `TaxLive` reads `form` from its address, from the closed list of its two forms, and opens the page with that form open, its first field focused and in the window; opening writes nothing, and a value outside the list opens the page as it is. The foot's „Abrechnungen bearbeiten →“ leads to `/tax` for the widget's subject and year, where a statement is corrected and deleted and the stored orders stand. Each link is registered with its reason (`widget_foot_links_test.exs`; a link in a widget's body is held to the same register, which the story extends if the scan does not read it yet). **Red first:** each statement's figures equal the route's; each of the three addresses opens the page as described (today no address opens a form); an unknown `form` changes nothing; the register names the three links | 2 |
| T3 | **The starter „Steuern“** (`taxes`), its two widgets in the tab's order; the tab bar's „Steuern“ leads to it (`@starter_tabs`); the catalogue lists both kinds with their sources and the group, and the contract records the entry (version 41, additive; Lane R's is 40). The lists that name every kind, group or starter follow (the tests of `dashboards/`, the starters' race test, `wealth_starters_menu_test.exs`, the dashboard controller's and the contract's), and the walks, which find their starters through `Templates.starters/0`, hold the new one. **Red first:** a fresh boot stores „Steuern“ after „Risiko“ and records it; a second boot stores nothing; one deleted is not stored again; an instance that stores dashboards already gets it at „Überblick“'s position, after the starters before it; the tab links to the dashboard | 1 |

**Lane P, „Prognosen“ as a dashboard** (the amendment of 2026-12-13,
point 2, and of 2026-12-17, point 4; board 03 and board 01 ①). Both
kinds are sections and stand in the group „Analysen“ (`analyses`).

| Story | What it does | Commits |
|---|---|---|
| P1 | **„Kalibrierung“** (`prediction_calibration`, „Zeile“) over the read behind `GET /api/v1/predictions/calibration`, with the author and model filters inside, not stored; its bands and its author and model table as rows under 440 px; its computation basis as the page prints it. **„Alle Prognosen“** (`prediction_list`, „Zeile“) over the read behind `GET /api/v1/predictions`, with the status, the author and the model inside (board 01 ① A), each widget's filters its own. Both `period: none`, `scope: none`, their foot saying so; a row links to its security. The page draws both sections with the widgets' components and keeps its one bar and its address. **Red first:** each widget's figures and rows equal the route's for the same filters; a filter on the list changes the list to the route's answer and leaves „Kalibrierung“ as it was; one content at 393 and 1200 px | 2 |
| P2 | **The starter „Prognosen“** (`predictions`), after „Steuern“; the tab bar's „Prognosen“ leads to it; the catalogue lists both kinds (the same contract entry as T3 if it is still open, else its own). **Red first:** as T3 | 1 |

**Lane L, a link to a form opens it** (the amendment of 2026-12-17,
point 3; board 01 ②). L1 and L2 are corrections: each shows before and
after as screenshots, at 393 and 1200 px.

| Story | What it does | Commits |
|---|---|---|
| L1 | **„Neuer Snapshot →“ opens the form.** `snapshot_list`'s link, and `snapshots`' while no snapshot exists, lead to `/snapshots?form=new`; `SnapshotsLive` reads `form` and opens the page with the disclosure „Neuer Snapshot“ open, its first field focused and in the window. Opening writes nothing. **Red first:** the address opens the disclosure (today it is closed, 1,283 px down at 393 px); the widgets' links carry the address; the line „Neuer Snapshot →“ of #1358 is ticked, named without a closing keyword | 1 |
| L2 | **„Ziele bearbeiten →“ leads to the plan's editor**: the classification's page for the tree the widget measures, in the widget's view, at the editor „Soll-Plan“. With no plan yet it leads to the same place, where the first is made. The register's reason for the link is corrected: it named „Wealth's target editor“, which does not exist. **Red first:** the link's address is the classification's page for the item's tree and view, and that page holds the plan editor (today it is `/portfolio?tab=allocation`, which holds none); the line „Ziele bearbeiten →“ of #1358 is ticked | 1 |
| L3 | **The gate.** A browser walk follows every link the register excuses, from a dashboard that holds its widget, at 393 and 1200 px, in both fonts. Where the link names a form („Abrechnung erfassen →“, „Freistellungsauftrag hinterlegen →“, „Neue Abrechnung erfassen →“, „Neuer Snapshot →“), the form is open, its first field lies inside the window, is not covered by the fixed bars and has the focus. Where it leads to an editor or a list („Ziele bearbeiten →“, „Regeln bearbeiten →“, „Vergleichen →“, „Abrechnungen bearbeiten →“, „Wertpapiere prüfen →“), the heading of what its registered reason names lies inside the window. The walk says how many links it followed. **Red first:** `main`'s two links, which it names. **Its attack** (the story workflow's thirteenth rule, D-8): the disclosure closed again, the form removed, and the form present but not shown (transparent, clipped away, behind the tab bar), each named | 1 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | **`DESIGN.md`**: the four kinds in the content table, a widget's own switches for a subject and a year, a link to a form and what its page does on arrival. **`EXPERIENCE.md`**: from a widget to its form and back. **The user documentation** in English and German: the widgets guide (`docs/guides/widgets.md` and `de/`) with the four kinds and their gallery pictures (`docs/assets/widgets/<key>-row-<light\|dark>.png`), the handbook's pages on taxes, predictions, dashboards and snapshots (the two dashboards; the addresses that open a form; the documented link `/predictions?author=…` stays), the API and MCP page (the catalogue's four kinds and two templates). **The release notes**: two dashboards appear, the tab bar leads to them, a link to a form opens it | 2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **„Steuern“ is a dashboard**: two section kinds, each figure equal to
   its route's for the widget's subject and year, the switches the
   widget's own; stored once at boot, and the tab leads to it.
2. **„Prognosen“ is a dashboard**: two section kinds, each row and
   figure equal to its route's for the widget's filters; stored once at
   boot, and the tab leads to it.
3. **Every one of the four kinds is one content** at 393, 700 and
   1200 px: the width walk holds the two new starters as it holds the
   five, with nothing excused.
4. **A link to a form opens it**: every link the register excuses
   lands where its reason says, a form open, in the window and focused,
   or the editor or list it names in the window, and L3's walk holds
   each with its attack.
5. **No page went, and no address stopped answering**: `/tax` and
   `/predictions` answer as before, the documented predictions link
   included.
6. **The browser job ends inside its limit of 40 minutes** at each PR's
   head, with its time before and after in the PR bodies.
7. **The companion speaks both revisions**: a client that negotiates
   reads 2026-07-28 over stdio and over HTTP, a client that opens with
   the handshake reads what it read before, and both are offered the same
   tools and prompts under every profile.
8. **The gate in front of the companion answers as before**, for a
   request of either revision, before a body is read and before a server
   is made; the test that holds it names each guard when it is removed.
9. **Every gate passes by registration.** The regressions the sprint
   introduced are counted apart, and none is an S1 at promotion.

### D-2: the order of the sprints (recommended)

- **Sprint 42, this one.**
- **Sprint 43: „Cashflow“ becomes a dashboard, and „Vermögen“ leaves the
  menu** (ADR-0062 §9, #1611). Its planning PR boards the matrix of
  years by months on a phone and cuts the eight sections into kinds over
  the five reads; the appendix here is its measurement.
- **Sprint 44: the pages** (I67's second half). Its planning answers the
  amendment's three deferred asks: what a gone page's address answers
  and whether a widget's switch can stand in a dashboard's address,
  where the exchange-rate remedies and the default view live, and what a
  form's page sheds. Then the pages that hold none of the three things
  go.
- **Sprint 45: the figures of the pass that adds widgets**: the heatmap
  and the trading activity with their record ADR-0063 (I60, #1563), and
  the themes „Performance“ and „Einkommen & Steuer“.
- **Then step 4 of the triage** (the seams written down and gated,
  #1540), before the first split of step 5.
- **Then the third widget pass**: #1579's ask 2 and I66, if Sprint 45
  left them.

*Why the pages before the figures:* the owner named the pages as nearly
obsolete (I67), „Vermögen“ leaves the menu in Sprint 43, and a page that
is out of the menu and still answers is a state to keep short.

**To flip:** „alle drei“ keeps „Cashflow“ in this sprint, as a second
stacked PR; „erst die Heatmap“ puts Sprint 45's figures before Sprint
43; „erst die Nähte“ puts step 4 before Sprint 43; „Revision später“
takes Lane R out of this sprint, the SDK's bump staying with M1. The
phrase „beides“ of 2026-12-15 is spent.

### D-3: a stack of two PRs, about 50 commits (recommended)

The count, by the sprint workflow's rule since this PR (D-8).

**PR 1, the maintenance and the companion, about 11 commits:**
- **Build commits:** M 3–4 and R 4–5, so about 8.
- **Its closing act** is one lens, the security pass on the companion's
  door (D-5), counted at three: the lane moves two entry points.

**PR 2, the dashboards, about 39 commits:**
- **Build commits:** T 4–5, P 3, L 3 and D 2, so about 13.
- **The closing act**, one commit per expected finding, the lenses in
  the order they run (D-5): the correctness hunter with the figure pass
  5, the edge-case hunter 5, the gate lens 3, the design critic 5, the
  UAT persona 3, so about 21. The gate lens and the persona are counted
  at three: the sprint writes one walk, and the persona walks two
  dashboards and six links.
- **The records:** a gettext merge after each of Lanes T, P and L, the
  picture record, the close-out and the retrospective, so about 5. The
  close-out and the retrospective cover both PRs.

That makes **about 50**.

**Why a stack and not one PR.** One PR would hold about 50 commits, and
this plan cut „Cashflow“ because three tabs came to 48: the size made
the rework (the rule's reason). Lane R cannot be cut into the dashboards'
theme, with which it shares no file, and the owner asked for it in this
sprint. So each PR keeps one theme, and the first holds all of the
sprint's risk-tier work, where its verification pass reads a diff of
about 11 commits. *Why M rides the first:* M2 has to stand before a
story adds a starter to the walks, and the SDK's bump before Lane R.
*Why this is not the small risk-tier PR that ADR-0036 withdrew:* that
was a queue of unread PRs behind one reviewer; a stack is merged in
order, in one sitting.

**How the stack runs** (sprint workflow §2; `AGENTS.md`, Branches). PR 2
is opened as a draft with its first commit, based on PR 1's branch. The
session promotes PR 1 once its lens is through, and PR 2 after its
closing act. After PR 1's merge the session rebases PR 2 onto `main` and
sets its base. The owner merges both in one sitting, or PR 1 earlier.

**Shrink order for PR 2** if its count passes 46 at the closing act (cut
from the top, and name the cut in the briefing):
1. L2 waits for the fix lane; its line stays on #1358.
2. L1 likewise. L3 then holds the tax links alone.
3. The page's sections drawn with the widgets' components (T1, P1) wait
   for Sprint 44, where the pages are cut; the figure tests of both
   stay.

**Shrink order for PR 1** if its count passes 16: R3 waits, and a list
answer keeps the SDK's default; then R4's page waits for PR 2's Lane D.

**Never cut** T1 to T3, P1, P2 or L3: the first five are the theme, and
T2's links are never built without L3, which holds that they arrive. R1
is never built without R2: the entries do not move without the test that
holds the gate. M2 is never cut while the browser job is within four
minutes of its limit.

**To flip:** „ein PR“ rides Lane R in one sprint PR as its own commit
group, at about 50 commits; the shrink order then starts at 57.

### D-4: the order of the work, and the first slice (recommended)

1. **PR 1:** M first (the SDK's bump before Lane R, M2 before any story
   adds a starter to the walks), then R1, R2, R3 and R4, then its lens
   (D-5) and its promotion.
2. **PR 2**, started once M2 stands in its base: T1 and T2, and beside
   them P1. At most two story agents run tests at once (Sprint 30's
   carry-forward 3).
3. Then T3 and P2, one after the other: both edit the same lists.
4. Then L1 and L2, then L3 once every link leads where it will.
5. Then D1, the closing act and the close-out.

**The first slice is the starter „Steuern“** (T1 to T3), at 1200 and
390 px, DE locale, light and dark, from a commit the required checks
have passed, beside the page `/tax` as „Abrechnung erfassen →“ opens it
at 390 px. The session posts the screenshots on PR 2 and names them
under „What you need to do“ **as a look that asks nothing**. PR 1 has no
slice: it draws nothing. The work
goes on, and promotion does not wait.

**What the session decides without asking**, each with its reason in the
PR body:
- a wording the boards do not carry; the boards' strings are the default;
- where the tax year opens while the subject has no statement (as the
  page does), and where a widget's switches wrap in its head at 393 px;
- another name for the parameter if `form` collides with an existing
  one, and how the classification's address names the view for L2;
- the order of the pairs on a row's second line where the boards draw
  none (the page's column order is the default);
- how a widget keeps its switches in the page's state (by the item's
  id, as „Wertentwicklung“ keeps its level);
- whether a seed row is added for a case the review seed lacks (a stale
  statement, a resolved prediction): the story workflow's twelfth rule
  then applies;
- for Lane R, while the amendment's seven points hold: how the handler
  is mounted behind the gate, what the answer to a revision the companion
  does not speak names, and where the SDK's own log lines go on stdio,
  where stdout carries the protocol alone.

Every story commit names the test it saw red first and the reason. A
story that adopts a rule lists every caller of the old one in its commit
body (the story workflow's seventh rule). The session runs the gettext
merge once after a lane's picks, stops a local gate run at its first
failing step, and starts a rerun only when no run of its own still uses
the test database (D-8). No gate ships with a baseline or an exemption.
Every screenshot is taken on the review seed: the tax figures of a real
instance never appear on a PR.

### D-5: the closing act and the UAT (recommended)

**PR 1's closing act is one lens, the security pass on the companion's
door**: ADR-0036's verification pass on the invariant at stake, with at
most five findings. The invariant: nothing reaches a tool that has not
passed the Host guard, the Origin guard and the token gate, and a client
of either revision is offered the same tools. Its cases:
- a request of each revision with a foreign Host, a foreign Origin, no
  token, a wrong token, and from a source the throttle has locked;
- a body over the limit, in each revision;
- a request of the current revision whose headers name one method and
  whose body another; a batch that mixes the revisions; a revision the
  companion does not speak;
- listen streams held open up to the SDK's limit by a caller with the
  token;
- what reaches stdout on stdio beside the protocol's own lines;
- a tool its profile leaves out, called in each revision;
- an error's text: no stack trace and no path.

**PR 2's closing act** runs after Lane D. **Its lenses, in the order
they run**, each with at most five findings (sprint workflow §3); the
fixes of one lens are committed before the next starts:

1. **A correctness hunter, with the figure pass.** Every figure the four
   kinds print is held against its route's answer for the same subject,
   year and filters, and against the page's section. Its cases: two
   items of one kind with different switches; a switch while a read is
   still loading; the starters on an instance that already stores
   dashboards, and on one at the limit of 50.
2. **An edge-case hunter.** A subject with no statement; two subjects; a
   year with a statement at one bank and none at another; an allowance
   order with no statement; a statement recorded by the agent; no
   prediction at all; a filter that matches none; a list longer than the
   page shows; a name longer than the tile; `?form=` with an unknown
   value, with `holder` and `year` beside it, and while a statement is
   being corrected; `/snapshots?form=new` after a refused save; a plan
   editor's link for a tree with no plan; a curated or read-only
   dashboard; the keyboard alone.
3. **A gate lens for L3 and M2.** It tries to land a form outside the
   window, covered or not shown without L3's walk seeing it, and to drop
   a victim from the narrowed sections attack unseen, and reports what
   passed. M2 stands in PR 2's base by then; a finding on it is fixed in
   PR 2.
4. **A design critic** against board 03 of 2026-12-13 as boards 04 and
   01 (2026-12-17) change it, and `DESIGN.md`, at 390, 700, 834 and
   1200 px, in both fonts and both themes.
5. **The UAT persona** walks the review seed at 393 and 1200 px, light
   and dark:
   - it reads „Steuern“ and „Prognosen“ on the phone and at the desk,
     and names any figure it finds on the dashboard and not on the page,
     or the other way round;
   - it switches the tax year and the subject, and filters the list to
     one author;
   - it follows each link to a form („Abrechnung erfassen →“,
     „Freistellungsauftrag hinterlegen →“, „Abrechnungen bearbeiten →“,
     „Neue Abrechnung erfassen →“, „Neuer Snapshot →“, „Ziele
     bearbeiten →“), records a statement with invented figures, returns
     and reads it on the dashboard;
   - it opens the handbook's predictions link and reads the filtered
     page.

Its „before“ walk of `main` and every lens agent that runs the app do so
from a worktree of their own, and the session checks after each lens
that no server is left from it.

### D-6: the money semantics, and what moves for a reader (recommended)

**No booking, quote, plan, statement or derived value is written
differently, and there is no migration.** The first start of the release
stores two dashboards, „Steuern“ and „Prognosen“, and records each in
the seed table, journaled under the system actor, as Sprint 32's four
were. A dashboard holds no figure. No read changes its answer. Opening a
form by its address writes nothing; a form writes what it writes today.

**What a reader sees move**, each named in the release notes:
- two dashboards more in the menu, „Steuern“ and „Prognosen“, after
  „Risiko“;
- the tab bar of „Vermögen“ leads „Steuern“ and „Prognosen“ to their
  dashboards; the pages stay reachable through the widgets' links and
  their addresses;
- on the dashboard, the list of predictions and the calibration are
  filtered each for itself;
- „Neuer Snapshot →“ opens the form, and „Ziele bearbeiten →“ leads to
  the plan's editor;
- for an agent: a client that negotiates the protocol's revision is
  answered in it, and nothing else moves.

**The API and the MCP companion:** the widget catalogue lists four more
kinds and a group, and two more templates (a contract entry: additive).
No route changes, and no payload loses a field.

**The companion's protocol** (Lane R; a contract entry of its own). No
tool's name, schema, hint or answer changes. A client that opens with
the handshake reads what it read before. A client that negotiates is
answered in the revision 2026-07-28, and the two list answers tell it
they hold for five minutes. `GET /mcp` and `DELETE /mcp` answer 405,
where a `GET` held a silent stream open and a `DELETE` answered 200.
The gate in front is unchanged.

**The coverage rule:** no capability is added. The four kinds draw reads
the API and the companion already serve, and an agent can put each on a
dashboard through the catalogue.

**The computation basis:** „Kalibrierung“ prints its route's basis, as
the page does. The tax figures are recorded from a statement, and the
budget's sum is shown with its terms, as the page shows it.

**No surface says what to do.** `metrics_carry_no_verdict_test.exs`
walks the catalogue's payload, the four kinds included; „Steuerfreier
Verkaufsspielraum“ is a figure with its terms, not a recommendation to
sell.

### D-7: the carry-forwards

- **Sprint 41's open items:** the browser job's limit is M2; of the
  eight polish lines on #1358, „Ziele bearbeiten →“ and „Neuer
  Snapshot →“ are L2 and L1, and the other six stay there and are fixed
  where a story touches their surface.
- **Sprint 41's process findings 1 to 3:** D-8.
- **Sprint 41's version check, declined:** `decimal` 3.2 (#1583), saxy
  1.7.1, BMAD 7.2.1, Playwright 1.66.0, Elixir 1.20 and OTP 28. M1
  checks each again.
- **The review seed's month-dated event is due on some days only**
  (found on 2026-12-18). It stands 45 days ahead, and the calendar read
  counts a month's event while its month reaches into the next 30 days:
  the catalogue holds four due dates on about every second day of a year
  and three on the others. The test of „Fällig“ at M is pinned by this
  PR; the seed is unchanged. A story that counts due dates on the seed
  pins the event as that test does.
- **Dependabot's three PRs of 2026-12-18** (#1617 to #1619) name bumps
  Sprint 41 declined; M1 weighs each again, and what it declines stays
  declined with its reason.
- **#1614** is fixed on `main` and still open; D-9 closes it by hand.
- **Sprint 37's open decision** on #1362 is listed under „Not raised“.

### D-8: the process change this PR carries (recommended)

Sprint 41's retrospective named three changes. This PR writes them with
their reasons:

- the sprint workflow's implementation rules: the local gate run stops
  at its first failing step, and a rerun starts only when no run of the
  session's still uses the shared test database (finding 1);
- the story workflow's thirteenth rule: a walk that counts what is shown
  is attacked with an element that is hidden but present, beside one
  that is removed (finding 2). L3 is the first story under it;
- the sprint workflow's planning: the plan counts the closing act by its
  lenses, one commit per expected finding and about five a lens, and
  names the lenses in the order they run, a gate lens before the design
  critic and the persona (finding 3). D-3 and D-5 do so.

`workflow_docs_test.exs` pins the three and was seen red first.

**How this planning kept the first-slice rule:** nothing is left to ask.
The two choices a slice could have asked are on board 01 with their
flips, and the board's facts were measured on the running app: where the
two links land today, and how long the statement form is.

### D-9: bookkeeping after the merge (the planning session)

- **#1614** is closed by hand, with its evidence: `mix.lock` on `main`
  holds phoenix_live_view 1.2.18 and postgrex 0.23.1 (Sprint 41's M1),
  and the advisories job passed on `6f1242a`.
- **#1611** gets a comment: „Cashflow“ as a starter and „Vermögen“
  leaving the menu are Sprint 43's, boarded on its planning PR; the
  measurement is this plan's appendix (five reads, not four).
- **#1563** gets a comment: the heatmap, the trading activity and
  ADR-0063 are Sprint 45's by D-2, after the pages.
- **A thin issue is filed** for the amendment's three deferred asks (the
  pages after their sections are widgets), pointing at the amendment's
  point 7 and at D-2.
- **#1358** gets a comment naming its two lines that L1 and L2 take; PR 2
  ticks them.

## Moved to Sprint 43: „Cashflow“, as measured

„Cashflow“ as a starter stays decided in principle (ADR-0062 §9; the
amendment of 2026-12-17, point 5) and is planned by the Sprint 43
planning PR, which draws its board. What this planning measured on
`6f1242a`, on the review seed, is kept here for it.

**The page reads five things**, none of which takes the view or the
period above a dashboard:

| Facet | Sections | Read | Route |
|---|---|---|---|
| Erträge | „Jahresübersicht“ (a chart; its table of 15 columns behind „Daten als Tabelle“), „Top-Beiträge“, „Je Position“ (8 columns) | `Income.for_portfolio/1`, for the first portfolio | `GET /api/v1/portfolios/:portfolio_id/income` |
| Trades (`tab=realized`) | the trades (figures and a table of 8 columns), „Realisiert je Periode“ (14 columns) | `RealizedGains.report/0` | `GET /api/v1/realized_gains` |
| Trades | „Nach dem Verkauf“ (9 columns), its chooser in the address (`hindsight`, `hindsight_rate`, `hindsight_benchmark`) | `SaleHindsight.report/1` | `GET /api/v1/sales/hindsight` |
| Ein- & Auszahlungen | „Ein- und Auszahlungen je Periode“ (15 columns) | `ExternalFlows.report/0` | `GET /api/v1/external_flows` |
| Kosten | „Gebühren und Steuern je Periode“ (15 columns) | `Costs.report/0` | `GET /api/v1/costs` |

**What scrolls sideways inside its section** (no page scrolls as a
document):

| Section | 393 px (359 px of tile) | 1200 px (922 px of section) |
|---|---|---|
| „Jahresübersicht“, its table | 797 px | fits |
| „Je Position“ | 928 px | 928 px |
| „Realisiert je Periode“ | 780 px | fits |
| „Ein- und Auszahlungen je Periode“ | 1,000 px | 1,000 px |
| „Gebühren und Steuern je Periode“ | 770 px | fits |

**What the page holds that no widget draws:** one write, „Historische
Wechselkurse nachladen“ in its four exclusion notes (an outbound fetch
of ECB rates that stores them; its API twin is
`POST /api/v1/exchange_rates/sync` with the scope `history`), and its
address (`tab`, and the chooser of „Nach dem Verkauf“). Every section is
markup of the page itself (`income_live.ex`, 1,811 lines, and
`sale_hindsight_section.ex`); none is a component a widget could draw
with today.

**What Sprint 43's planning has to decide**, so that nothing is found
late: how a matrix of twelve months and a sum stands in a tile of 359 px
(Sprint 41's row form gives each row 14 pairs); whether income stays
read for the first portfolio or follows the dashboard's view; whether
„Nach dem Verkauf“ joins `sale_review` or is a kind of its own; and
where the backfill of exchange rates lives.
