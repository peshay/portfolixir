# Sprint 36 — the documentation for humans: three ways in, one page per question, pictures in the reader's theme

**Status: ADOPTED by the merge of the Sprint 35 planning PR (#1581)**,
which carries this plan beside Sprint 35's. The merge signs the decisions
below and boards 01 to 03 of
`design-language/mockups/ux-design-2026-12-04-sprint36-docs/`.

A fresh implementation session builds the sprint as **one sprint PR**,
after Sprint 35's PR has merged. It runs on the branch its environment
assigns, or `agent/<provider>/sprint-36`. *Why after:* Sprint 35's D1
writes into `docs/product-documentation.md`, which this sprint cuts into
pages; built side by side, the two would conflict on every section.

No lane is risk tier: no figure, booking, route or tool changes.

## What you need to do

1. **Pick on the three boards**
   (`ux-design-2026-12-04-sprint36-docs/0{1,2,3}-*--light.png`). *Silence
   adopts A on each*; the flip phrases are on the boards and in D-2.
   - **01, the site map:** three ways in by what the reader wants. They
     are *Entdecken* (what it can do, with pictures), *Loslegen and
     Anleitungen* (one task per page) and *Nachschlagen* (one page per
     screen). Operations, the agent and API reference, and contributing
     get their own area.
   - **02, the start page:** one sentence, two buttons and one large
     picture, then the six feature groups, each with its picture.
   - **03, one page:** a German sidebar with search, „Auf dieser Seite“,
     back and next, numbered steps with captioned pictures. A look-up page
     has three fixed parts, and the rules are folded under „So wird
     gerechnet“.
2. **Optional: say what makes the documentation unusable for you**, in a
   sentence, on #1581. The boards answer what was measured on 2026-12-04
   (D-1), and your words may name something no measure shows. A comment
   before the sprint PR changes the boards; silence builds them as drawn.

**Not raised:**
- I52 (the prompt walkthrough). Its MCP prompt is a feature, and its
  guide is best written once this sprint's guides stand (D-3).
- I48 (the app's colour system). It is the app's look, not the
  documentation's, and it is still `discussing`.

## The verification basis

Taken on `3b5beca` on 2026-12-04, with the site built locally by Jekyll
from `docs/` and measured with Playwright:

- **The handbook is one page.** `docs/product-documentation.md` has
  61,268 words in 23 sections (the German one 57,938). The built page is
  119,739 px tall at 1300 px and 229,880 px at 390 px.
  - The longest sections: Securities 9,230 words, Imports 8,368,
    Overview Page 6,084, Transactions and Holdings 4,796, Cash flow 4,025,
    Classifications 4,005.
- **The navigation points into that page.** Eleven of the fifteen „App
  Handbook“ entries are anchors into it. Cash flow, Tax, Risk,
  Predictions, News, Snapshots and Interface behavior are in no menu.
- **The navigation is English on both languages**: there is one
  `docs/_data/navigation.yml`.
- **Pictures are rare.** The handbook shows 10 in 61,000 words. The start
  page and the features page show none. The 20 screenshots are in one
  theme and in English, and the tour GIF is in the README only.
- **The handbook reads as a specification.** It opens with the code's
  module names and quotes function names and issue numbers in running
  text.
- **The docs tests read the handbook's file.** `test/portfolixir/docs_test.exs`
  and four sibling `*_docs_test.exs` files read
  `docs/product-documentation.md` for their sentences. They move with the
  text (S1).
- **GitHub Pages builds the site** (its own build and deploy checks); no
  CI job builds or walks it.

## Why this cut

- **One theme: a person can find, read and follow the documentation.**
  That is the owner's request of 2026-12-04, I36 and I37, and the intake
  of 2026-11-18 (O4 to O7, O14). Sprint 33's D-3 placed it here.
- **The content is moved, not rewritten.** Every rule of today's handbook
  goes, unshortened, into its look-up page's „So wird gerechnet“. What is
  new is written for people:
  - the start page;
  - the features page;
  - each look-up page's first two parts;
  - four guides.

  *Why:* the rules are what the agent and the docs tests read, and
  rewriting 120,000 words in one sprint would be a sprint of its own
  with no reviewer.
- **About 45 commits** (D-4), and no stack.
- **Left out, and why** (each flips by naming it):
  - I52: its prompt is a feature, and its guide comes after this sprint's.
  - The API and MCP reference keeps its shape; it is read by agents and
    developers.
  - The ADR index and the development pages keep theirs.
  - A shortened rewrite of the rules waits for a reader who asks for it.

## Lanes (one PR: M, S, R, G, F, then the gates)

**Lane M, maintenance (first).**

| Story | What it does | Commits |
|---|---|---|
| M1 | The standing version check (Hex, npm, Elixir/OTP, the PostgreSQL image, BMAD and its modules). Each bump is its own commit, and what is declined goes into the retrospective with its reason | 1–2 |

**Lane S, the site's shell** (boards 02 and 03).

| Story | What it does | Commits |
|---|---|---|
| S1 | **The tests follow the text first.** A helper in the docs tests reads the handbook as the set of its pages (`docs/handbook/*.md`, `docs/de/handbook/*.md`), and every test that reads `product-documentation.md` reads it through the helper. **Red first:** the helper's own test, with one sentence moved to a second page; the suite stays green on today's single file | 1 |
| S2 | **One navigation per language, in the board's order**: `_data/navigation.yml` and `_data/navigation_de.yml`, Entdecken, Loslegen, Anleitungen, Nachschlagen, Betrieb, Agent und API, Mitwirken. The layout picks by `page.lang`. **Red first:** a docs test that every page of a language is in its navigation, and every German label differs from the English one or is listed as the same word | 1–2 |
| S3 | **The page template** (board 03): the breadcrumb from the navigation; `kind` (Anleitung, Nachschlagen) and the reading time from the word count, in the front matter; „Auf dieser Seite“ from the page's `h2`s by a small script, a fold-out on the phone; back and next from the navigation's order; the steps (`ol.doc-steps`), the note box and the captioned figure as includes. **Red first:** a browser walk on the built site (S6) that finds each part on a guide and on a look-up page | 3 |
| S4 | **Search**: a `search.json` the build writes (title, URL, headings, the first sentences of each section, per language), and a field in the sidebar and the start page's top bar that filters it on the page. No outside call, no third-party script. **Red first:** the walk types „Zielgewicht“ on the German site and finds the look-up page „Klassifizierungen und Ziele“ | 2 |
| S5 | **The start page** (board 02), wide, without the sidebar, in English and German, written for people. The technical facts it holds today (the variable, the loopback bind, ADR-0045) move to „Installieren“. **Red first:** a docs test that the start page names no ADR, no environment variable and no module | 2 |
| S6 | **A CI job builds and walks the site**: `jekyll build` with the `github-pages` gem's versions; a link check over the built HTML (every internal link and anchor resolves); the browser walk of S3 and S4 at 1200 and 390 px in both schemes. A new gate, so it lands red-first on a broken link | 2 |

**Lane R, look-up: the handbook cut into one page per screen** (board 01
A, column 3; board 03's look-up page).

| Story | What it does | Commits |
|---|---|---|
| R1 | **The cut, mechanical.** Each of the 23 sections moves, word for word, to its page under `docs/handbook/` and `docs/de/handbook/`, as board 01 groups them: Übersicht und Dashboards, Vermögen (Wealth, Performance, Cash flow, Snapshots), Wertpapiere und Kurse, Transaktionen, Konten und Depots, Klassifizierungen und Ziele, Wechselkurse und Bewertung (with cash quote), Steuern, Risiko, Prognosen, Nachrichten, Importe, Bedienung and Journal. The opening sections (Overview, Product Modules, Core Workflow, Non-goals) go to the start, to Funktionen and to the architecture page. `product-documentation.html` becomes an index whose script sends an old anchor to its new page. **The proof:** the words of every page together equal the words of the old file, per language, minus the headings that moved; S1's tests stay green with no sentence changed | 2–3 |
| R2 | **Each look-up page in three parts.** It gets „Was du hier siehst“ (a short paragraph for people and a captioned screenshot) and „Was du tun kannst“ (the tasks, linked to their guides). The moved text becomes „So wird gerechnet“, folded by section (`<details markdown="1">`), including what the agent calls. Function names and issue numbers in running text go into a closing „Für Prüfer“ line of their section where no ADR carries them. **Red first:** a docs test that every look-up page has the three parts in order and that its first two name no function and no issue | 6–8 (two or three pages a commit, both languages) |

**Lane G, the guides** (board 01 A, column 2; board 03's guide).

| Story | What it does | Commits |
|---|---|---|
| G1 | **„Installieren und das erste Mal öffnen“**: from the home deployment guide's quick path, in steps, with the login and the first screen. The deployment guide stays the full reference | 1–2 |
| G2 | **„Den ersten Export importieren“**: from Portfolio Performance to the confirmed import. It includes the preview's amounts as Sprint 35 builds them, the mapping, and what a second import of the same file does | 1–2 |
| G3 | **„Ziele setzen und die Abweichung lesen“**: a tree, a plan, the drift and the indicative corrections (ADR-0023). Its wording keeps to arithmetic, never „buy“ or „sell“ as advice | 1–2 |
| G4 | **„Den Agenten verbinden“, reworked** into the guide's form: the token, the companion, a first question to the agent. The reference part stays in `connect-an-agent` | 1 |

Every guide is written in both languages, at 800 to 1,500 words, with a
picture per step that changes the screen. A docs test pins each guide's
steps against the app's labels (the gettext catalogue), so a renamed
button turns it red.

**Lane F, the features and the pictures** (board 02; I36, I37).

| Story | What it does | Commits |
|---|---|---|
| F1 | **Pictures in the reader's theme and language** (I37). `priv/demo/screenshots.mjs` runs once per theme and per locale (`<name>.<lang>.<theme>.png`), and every PNG is reduced to 256 colours. An include writes a `<picture>` with a `prefers-color-scheme` source, as the logo does. The README uses `<picture>` with `media` for the English pair. The new shots are the guides' steps and the look-up pages' first pictures. The tour GIF stays one file | 2–3 |
| F2 | **„Funktionen“** in the six groups of board 02, each with two or three pictures and links into look-up and the guides. The claims of today's page (each with the page that shows it) stay | 2 |
| F3 | **The README** (intake O4, O5): the badges at the very top, one intro instead of two, and the six groups in place of „What works today“, each with one picture and a link to the site. **Red first:** the README tests that pin its first screen are rewritten to the new order, their old expectations named in the commit | 1 |

**Lane W, how the documentation is written from now on.**

| Story | What it does | Commits |
|---|---|---|
| W1 | `docs/development/writing-docs.md`: who reads which part (a person reads the start, the features, the guides and the first two parts of a look-up page; the agent and the reviewer read „So wird gerechnet“ and the API reference), the page template, the picture rule, and that a story documenting a new rule puts it under „So wird gerechnet“ of its screen's page. The story workflow's documentation step points to it | 1 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **No page is longer than about 4,000 words**, and a guide 800 to 1,500.
   The longest page and the median are reported in the PR body.
2. **Every screen of the app has its look-up page** in both languages, in
   the three parts. Every rule of today's handbook stands, word for word,
   under „So wird gerechnet“ of one of them.
3. **The German site is German**, the navigation and every heading
   included.
4. **A newcomer reaches a first import from the start page in three
   clicks**, by the buttons and the guides. The UAT persona proves it at
   1200 and 390 px (D-5).
5. **Every page shows its pictures in the reader's theme and language.**
6. **A link of the old handbook still lands on its text.**
7. **The site is built and walked on every push** (S6), and every gate
   passes by registration.

### D-2: the boards (recommended; silence adopts A)

- **01 A:** three ways in by what the reader wants. To flip: „Doku nur
  zerschneiden“ (B). That drops Lane G and R2's first two parts, about 15
  commits.
- **02 A:** the start page wide, with no sidebar, and search in the top
  bar. To flip: „Startseite mit Seitenleiste“; „ohne Suche“ drops S4.
- **03 A:** one template; the rules folded under „So wird gerechnet“. To
  flip: „Regeln offen lassen“.

### D-3: after this sprint (recommended)

- **Sprint 37:** the plan family if AD-3 is answered (Sprint 35's plan,
  item 3). Otherwise the second half of the audit's step 3.
- **I52**, the prompt walkthrough, as a guide with its MCP prompt, when a
  sprint has room. It builds on G3.

### D-4: one PR, about 45 commits (recommended)

The count:
- **Build commits:** M 1–2, S 11–12, R 8–11, G 4–7, F 5–6 and W 1, so
  about 33.
- **The closing act:** about 0.3 per build commit, Sprint 33's measure for
  work that moves no figure. This sprint's surfaces are text and pictures,
  so about 10.
- **The close-out and the retrospective:** 2.

That makes **about 45**.

**Shrink order** if the count passes 50 at the closing act (cut from the
top, and name the cut in the briefing):
1. G4 waits; today's `connect-an-agent` stays.
2. F1's German pictures wait; the German pages show the English ones in
   the reader's theme.
3. S4, the search, waits.

**Never cut** S1, S2, S3, R1, R2, G1, G2 or S6.

### D-5: the order, the first slice, the closing act (recommended)

**The order:**
1. M first.
2. Then S1 (the tests follow the text) and R1 (the cut). Before any word
   moves, R1 is proven to lose none.
3. Then S2, S3 and S6.

**The first slice:** when the start page, one guide (G2) and one look-up
page (Importe) run in the new template, the session posts them on the PR.
That means screenshots at 1200 and 390 px, German, light and dark, named
under „What you need to do“. It goes on with R2 and the other guides,
whose form does not depend on the answer.

**The closing act:**
- a design critic against boards 01 to 03 at 1200, 834 and 390 px, in
  both schemes and both fonts;
- an accessibility pass over the search, the fold-outs and „Auf dieser
  Seite“;
- a correctness hunter that holds every guide's steps against the running
  app on the demo seed.

**The UAT persona is a newcomer** who has never seen Portfolixir:
- it starts on the German start page and installs by G1;
- it imports the demo's Portfolio Performance file by G2;
- it sets a target by G3;
- then it looks up one figure of the Wealth page.

Every place it stops or guesses is a finding.

### D-6: what does not change (recommended)

- **No ADR changes.** The documentation's structure is a docs decision,
  written down in W1.
- **The API and MCP reference keeps its page**, because the agent's
  contract is unchanged.
- **The rule that a metric states its computation basis in its payload**
  (AGENTS.md) is untouched: no payload moves.
- **No figure, route, tool or migration changes**, so no lane is risk tier.

### D-7: bookkeeping after the merge of #1581 (the planning session)

- **The idea rows** I36 and I37 name this plan and are `planned`; they are
  updated on #1581.
- **No new issue.** Every story has its source: the boards, I36, I37 and
  the intake's O4 to O7 and O14.
