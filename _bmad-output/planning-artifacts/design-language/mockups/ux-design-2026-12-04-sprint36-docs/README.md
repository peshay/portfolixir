# Planning boards: Sprint 36, the documentation for humans

Drawn on 2026-12-04 and carried by the Sprint 35 planning PR (#1581), which
also carries the Sprint 36 plan (`sprint-plan-2026-12-04-sprint36.md`). The
owner asked the same day for a new design of the documentation, because it
is unusable for people. The boards answer I36 (the features grouped and
shown), I37 (screenshots in the reader's theme) and the owner's intake of
2026-11-18 (O4 to O7, O14).

The board texts are German, as the German site would show them; everything
else is English.

| File | What it is |
|---|---|
| `01-aufbau.html` → `01-aufbau--light.png`, `--dark.png` | The site map: today, measured on the site built on 2026-12-04. Variant A (recommended) has three ways in by what the reader wants (discover; get started and guides; look up), plus operations, the agent and API reference, and contributing. Variant B only cuts the handbook into pages. |
| `02-startseite.html` → `02-startseite--light.png`, `--dark.png` | The start page, variant A: wide, no sidebar. One sentence, two buttons and one large picture; the six feature groups, each with a picture; what Portfolixir is not; search in the top bar. At the desk and at 390 px. |
| `03-seite.html` → `03-seite--light.png`, `--dark.png` | The page template, variant A: German sidebar with search, breadcrumb, the page's kind and reading time, numbered steps with captioned pictures, a „Gut zu wissen“ box, „Auf dieser Seite“, back and next. A look-up page in its three fixed parts, the last folded. The guide at 390 px. |
| `board.css` | The boards' frame. Everything inside a frame uses `docs/styles.css`; the rules a story adds are in each board's `<style>` block, marked „Proposal rules“. |
| `render.js` | Renders the boards to PNG at 1x with the system's light and dark scheme, which the site follows (`node render.js`; Playwright's Chromium). The PNGs were then reduced to 256 colours with Pillow. |

## What was measured

The site was built locally with Jekyll from `docs/` at `3b5beca` and
measured with Playwright:

- `product-documentation.html` is one page of about 61,000 words (the
  German one about 58,000), in 23 sections. It is 119,739 px tall at
  1300 px wide and 229,880 px at 390 px.
- Eleven of the fifteen „App Handbook“ entries are anchors into that page.
- Seven sections are in no menu: Cash flow, Tax, Risk, Predictions, News,
  Snapshots and Interface behavior.
- There is one navigation, in English, for both languages.
- The handbook opens with the code's module names. It quotes function
  names and issue numbers in running text, and its rules are complete
  lists. That is right for a check and wrong for a first read.

## The recommendation

**A on all three boards.** Flips: „Doku nur zerschneiden“ (board 01, B),
„Startseite mit Seitenleiste“ and „ohne Suche“ (board 02), „Regeln offen
lassen“ (board 03).

- **Nothing the handbook says is lost.** Every rule moves, unshortened, into
  its look-up page's „So wird gerechnet“, where the agent and the docs
  tests read it. What is new is written for people: what the screen shows,
  what one can do there, and a guide per task.
- **The shell stays** (`docs/styles.css`, the logo, the colours). The
  search, the breadcrumb, „Auf dieser Seite“, back and next, the steps and
  the note box are new.
- **The search makes no outside call.** Jekyll writes an index, and a small
  script on the page reads it.

## Synthetic data only

The screenshots are the committed `docs/screenshots/*.png`, made by
`priv/demo/screenshots.mjs` from the synthetic demo seed. The page texts
are drafts; no figure, name or machine detail of a real instance.
