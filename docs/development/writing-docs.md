---
layout: docs
title: Writing the documentation
description: "Who reads which part of the Portfolixir documentation, the page template, the picture rule, and where a new rule is written."
---

# Writing the documentation

The documentation site has two readers, as the app has two users: a person
who wants to use Portfolixir, and the agent or reviewer who checks what it
does. Since Sprint 36 every page knows which of them it is written for. This
page says who reads which part, what a page looks like, how pictures are
made, and where a story writes what it changes. The
[story workflow](story-workflow.html)'s documentation step points here.

## Who reads which part

| Part | Reader | Written as |
| --- | --- | --- |
| The start page (`docs/index.md`, `docs/de/index.md`) | a person deciding whether Portfolixir fits | a headline, two buttons, the six feature groups with a picture each, and what Portfolixir is not |
| Features (`docs/features.md`) | the same person, a step further | the six groups, two or three pictures each, every claim linked to the page that shows it |
| The guides (`docs/guides/`) | a person doing one task for the first time | numbered steps, each opening with its action in bold, with the screen's own labels |
| A look-up page's first two parts, "What you see here" and "What you can do" | a person who wants to understand one screen | plain sentences and a captioned picture, then three to seven tasks, each a link |
| A look-up page's third part, "How it is calculated" | the agent and a reviewer | the full rules, word for word what the code does, folded one section at a time |
| The API reference (`docs/integration/`) and the ADRs | the agent, a reviewer, a contributor | routes, payloads, decisions |

What a person reads names no code: no function or module, no API route or
MCP tool, no environment variable, no issue, ADR or sprint number.
`docs_lookup_pages_test.exs` holds this for the first two parts of every
look-up page. Everything the agent calls, and every reason a reviewer
checks, belongs in "How it is calculated" or the API reference, where the
person does not have to read past it.

## The page template

Every page under `docs/` uses `layout: docs`, a `title`, a quoted
`description` (a colon in an unquoted one breaks the front matter and the
page builds without its layout) and, where it has a German twin, `lang`,
`lang_en` and `lang_de`. Two kinds of page get the template of board 03:

- `kind: guide` — a guide;
- `kind: lookup` — a look-up page, with `order:` giving its place in the
  handbook's reading order (`Portfolixir.DocsHandbook` joins the pages in
  that order for the docs tests).

The layout writes the title (no `# Title` line in the body), the breadcrumb
from the navigation, the kind and the reading time, "On this page" from the
page's h2s, and back and next. A look-up page's reading time counts its
open part only.

A look-up page has exactly three h2s, in this order and with no other h2:

1. **What you see here** / **Was du hier siehst** — what the screen is for
   and what is on it, in 60 to 150 words, then the screen's picture with a
   caption that says what to look at;
2. **What you can do** / **Was du tun kannst** — three to seven tasks, each a
   short phrase linked to the guide that explains it or to the rule under
   the third part;
3. **How it is calculated** / **So wird gerechnet** — one line saying the
   rules follow, then every rule of the screen as `###` sections and `####`
   subsections. `docs/assets/docs-fold.js` folds them in the browser; the
   source stays plain Markdown, so every heading keeps its id and a link to
   it, an old one included, still lands on it with its folds opened.

A guide has a lead paragraph, then "What you need", the steps, one note,
"If something does not fit" and "What comes next". The steps are one
numbered list followed by `{: .doc-steps}`; each step opens with its action
in bold. A label a step quotes is written exactly as the screen shows it,
"…" in English and „…“ in German, and `docs_guides_test.exs` holds every
such label, on every page of the guides, to the app's translation catalogue.
The older guides buckets-and-views and own-rules work through use cases and
questions and name their controls in bold instead; in their lists bold is a
control's name, or the sentence that opens a bullet, and nothing else, and
the same test holds those. A new guide takes the numbered list. The note is
`{% raw %}{% include callout.html text="…" %}{% endraw %}`.

The navigation (`docs/_data/navigation.yml` and `navigation_de.yml`) lists
every page, the two item for item; `docs_site_test.exs` holds them in step.
A new page gets its entry in both.

## English and German

English is the source and German its translation, page for page, under
`docs/de/`. The German speaks to the reader as "du", like the app's
guides and start page; the screen's labels are the German ones from
`priv/gettext/de/LC_MESSAGES/default.po`. The ADRs and the development pages
are English only.

## Pictures

A picture of the app comes from the synthetic demo dataset in `priv/demo/`
and from nowhere else: no real instance, no real figure.
`priv/demo/screenshots.mjs` takes each one four times,
`<name>.<lang>.<theme>.png` in `docs/screenshots/`, English and German,
light and dark, reduced to 256 colours. A page shows it with

```liquid
{% raw %}{% include screenshot.html name="guide-import-preview" alt="…" caption="…" %}{% endraw %}
```

which picks the page's language and the reader's theme. The alt text says
what the picture shows, in one sentence of the page's language; the caption
says what to look at. A picture that is not 1440 × 900 names its `width`
and `height`. The README cannot run an include, so it writes the
`<picture>` with its dark source itself, in English. The tour GIF is the one
picture with a single file.

When a screen changes, its pictures are taken again, and every alt text and
caption that names what is on them is read against the new picture.

## Where a story writes what it changes

A story that changes what a screen does writes the new rule under "How it is
calculated" of that screen's look-up page, in both languages, in the section
the rule belongs to, or a new `###` section. If the change is something a
person does, it also gets its task under "What you can do", and the guide
that walks through it gets its step. A new agent capability goes into the
API reference as well. A rule is not written into the first two parts, the
guides or the start page; they link to it.

Before a push, the site is built and checked as CI does:

```bash
jekyll build -s docs -d _site
python3 scripts/check_docs_links.py _site
node test/docs_site/walk.js _site
```

The link check fails on any internal link or `#anchor` that does not
resolve; the walk reads the template, the search, the start page and the
folds at 1200 and 390 px in both themes.
