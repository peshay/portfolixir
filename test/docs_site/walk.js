// The browser walk of the built documentation site (Sprint 36 S3, S4, S5,
// S6). CI's `docs-site` job builds the site with Jekyll into `_site` and
// runs `node test/docs_site/walk.js _site`; locally the same after a
// `jekyll build -s docs -d _site`.
//
// The walk serves the built site itself (a small static server on
// 127.0.0.1, on DOCS_SITE_PORT or a free port), launches the Chromium every
// browser walk runs in (test/browser/launch.js, the pinned Playwright's
// chromium-headless-shell), and reads each page at 1200 and 390 px wide, in
// the light and the dark scheme. It fails, naming every finding, unless:
//
// - the page template (board 03) is there on a guide and on a look-up page,
//   in English and German: the breadcrumb is the page's area and its title
//   in the navigation; the kind and the reading time, which says it is one,
//   stand under the title;
//   „Auf dieser Seite“ lists the page's h2s, as a right column at desk
//   width and as a fold-out above the text on the phone; back and next are
//   the page's neighbours in the navigation; the guide shows its numbered
//   steps and its note box; after a jump from „Auf dieser Seite“ the jumped-to
//   section is the marked one; the contents' heading and the search's
//   placeholder reach 4.5:1 against what they stand on, the search field's
//   border 3:1; on the phone the menu button shows its icon and its entries
//   are not staggered;
// - at desk width the sidebar opens with the current page's link in view,
//   on a page far down the navigation too, without scrolling the page;
// - the search (S4) finds a page by a word of its text: „Zielgewicht“ typed
//   into the German site's field, in the sidebar at desk width and behind
//   the top bar's search button on the phone, lists the look-up page
//   „Klassifizierungen und Ziele“ as a link in a list with an accessible
//   name; the arrow key reaches the result and Escape clears the field and
//   the list; the empty status line stays rendered as a live region; on the
//   phone Escape in the empty field closes the search panel and returns to
//   its button, and the panel closes once the focus leaves it; the index the
//   build writes (/search.json) holds every page of both languages as HTML
//   text, no Markdown;
// - the start page (S5, board 02 A), in English and German, is wide and
//   has no sidebar: a top bar with the logo, the main entries, the search
//   (behind the menu on the phone) and EN/DE; the headline, two buttons to
//   the install guide and the features, one large picture that loads; the
//   six feature groups, each with its picture and its link; and what
//   Portfolixir is not, with its link; its search finds „Zielgewicht“ too;
// - a look-up page (R2, board 03 A) folds the rules under „So wird
//   gerechnet“ / "How it is calculated", one fold per section, closed, with
//   a marker that is not read out; where the rules are one section with
//   subsections, the subsections fold beside it; an old link of the
//   single-page handbook (its #anchor, umlauts kept) lands on the look-up
//   page with the folds around its heading open and the heading in view;
// - every picture of those pages is the one of the page's language and of the
//   scheme the reader's system shows, loads lazily, at the size the page
//   keeps free for it, and has its alt text (the start page's six groups,
//   whose text says it, an empty one) and, on a guide or a look-up page, its
//   caption;
// - the words around the text -- the menus and their names, the breadcrumb,
//   the pager, the search, the contents, the language switch, the footer --
//   are the page's language's: none is empty, none of a German page reads as
//   its English twin's does; the phone's menu lists what the sidebar does,
//   and the language switch leads from each page to its twin;
// - no page is wider than the phone's screen;
// - the scheme the browser asks for is the scheme the page draws.
//
// It reads only the built files: no page calls outside the site.
"use strict";

const fs = require("fs");
const http = require("http");
const path = require("path");
const { launchChromium } = require("../browser/launch");

const SITE = path.resolve(process.argv[2] || "_site");
const PORT = Number(process.env.DOCS_SITE_PORT || 0);
const WIDTHS = [1200, 390];
const SCHEMES = ["light", "dark"];

const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".gif": "image/gif",
  ".webp": "image/webp",
  ".txt": "text/plain; charset=utf-8",
  ".woff2": "font/woff2",
};

// The pages the template is walked on, with what each must show.
const TEMPLATE_PAGES = [
  { url: "/de/guides/first-import.html", kind: "Anleitung", time: /^etwa \d+ Minuten? Lesezeit$/, steps: "Gut zu wissen" },
  { url: "/guides/first-import.html", kind: "Guide", time: /^about \d+ minutes? to read$/, steps: "Good to know" },
  // A look-up page's reading time is its open part's: the folded rules are
  // read one at a time, when wanted.
  { url: "/de/handbook/imports.html", kind: "Nachschlagen", time: /^etwa [1-5] Minuten? Lesezeit$/ },
  { url: "/handbook/imports.html", kind: "Look up", time: /^about [1-5] minutes? to read$/ },
];

// Pages far down the navigation: at desk width the sidebar opens with the
// page's own link in view.
const SIDEBAR_PAGES = ["/handbook/audit-journal.html", "/development/story-workflow.html"];

// The search walk (S4): the query, where it is typed, and the page it must
// list.
const SEARCH = {
  url: "/de/handbook/imports.html",
  query: "Zielgewicht",
  expect: { path: "/de/handbook/classifications-and-targets.html", title: "Klassifizierungen und Ziele" },
};

// Old links of the single-page handbook whose heading now sits in a fold
// inside a fold, and the look-up page each lands on.
const FOLDS = [
  {
    url: "/de/product-documentation.html#isin-wechsel-früher-isin-aliasse",
    path: "/de/handbook/securities.html",
    id: "isin-wechsel-früher-isin-aliasse",
    depth: 2,
  },
  {
    url: "/product-documentation.html#asset-class-inference",
    path: "/handbook/securities.html",
    id: "asset-class-inference",
    depth: 2,
  },
  // A page whose rules are one section folds its subsections beside the
  // section's opening rules, not inside one fold that repeats the title.
  {
    url: "/de/product-documentation.html#was-eine-portfolio-performance-csv-voraussetzt",
    path: "/de/handbook/imports.html",
    id: "was-eine-portfolio-performance-csv-voraussetzt",
    depth: 1,
  },
];

// The start page in each language, and where its links lead.
const START_PAGES = [
  {
    url: "/de/index.html",
    install: "/de/guides/install.html",
    features: "/de/features.html",
    not: "/de/features.html#was-portfolixir-nicht-ist",
    search: true,
  },
  {
    url: "/index.html",
    install: "/guides/install.html",
    features: "/features.html",
    not: "/features.html#what-portfolixir-is-not",
  },
];

const langOf = (url) => (url.startsWith("/de/") ? "de" : "en");

// A file of the built site for a request path, or null; never a file
// outside the site.
function fileFor(root, pathname) {
  let rel = decodeURIComponent(pathname);
  if (rel.endsWith("/")) rel += "index.html";
  const file = path.resolve(root, "." + rel);
  if (file !== root && !file.startsWith(root + path.sep)) return null;
  try {
    return fs.statSync(file).isFile() ? file : null;
  } catch (_error) {
    return null;
  }
}

function serve(root) {
  const server = http.createServer((request, response) => {
    const file = fileFor(root, new URL(request.url, "http://site").pathname);
    if (!file) {
      response.writeHead(404, { "content-type": "text/plain" });
      response.end("not found");
      return;
    }
    response.writeHead(200, { "content-type": TYPES[path.extname(file)] || "application/octet-stream" });
    fs.createReadStream(file).pipe(response);
  });
  return new Promise((resolve) => {
    server.listen(PORT, "127.0.0.1", () => resolve({ server, base: `http://127.0.0.1:${server.address().port}` }));
  });
}

// What the page shows of the template, read in the page.
function readTemplate(page) {
  return page.evaluate(() => {
    const shown = (el) => !!el && el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden";
    const text = (el) => (el ? el.textContent.replace(/\s+/g, " ").trim() : null);
    const here = location.pathname;

    // The navigation as the page has it (the sidebar's, drawn or not).
    const navLinks = [...document.querySelectorAll(".docs-nav .docs-nav-link")].map((a) => ({
      path: new URL(a.href).pathname,
      title: text(a),
      group: text(a.closest(".docs-nav-group").querySelector(".docs-nav-heading")),
    }));
    const at = navLinks.findIndex((link) => link.path === here);

    const article = document.querySelector(".doc-article");
    const h2s = article
      ? [...article.querySelectorAll("h2[id]")].filter((h) => !h.closest(".doc-toc-fold, .doc-pager"))
      : [];
    const aside = document.querySelector("aside.doc-toc");
    const fold = document.querySelector("details.doc-toc-fold");
    const tocOf = (el) => (el ? [...el.querySelectorAll("a")].map((a) => a.getAttribute("href")) : []);
    const pagerLink = (rel) => {
      const a = document.querySelector(`.doc-pager a[rel="${rel}"]`);
      return a ? { path: new URL(a.href).pathname, title: text(a.querySelector(".doc-pager-title")) } : null;
    };
    const steps = [...document.querySelectorAll("ol.doc-steps > li")];
    const callout = document.querySelector(".doc-callout");

    return {
      expected: {
        crumbs: at >= 0 ? [navLinks[at].group, navLinks[at].title] : null,
        prev: at > 0 ? navLinks[at - 1] : null,
        next: at >= 0 && at < navLinks.length - 1 ? navLinks[at + 1] : null,
      },
      crumbs: [...document.querySelectorAll(".doc-crumbs li")].map(text),
      titleAfterCrumbs: !!document.querySelector(".doc-crumbs + h1"),
      kind: text(document.querySelector(".doc-meta .is-kind")),
      time: text(document.querySelector(".doc-meta .doc-reading")),
      h2s: h2s.map((h) => "#" + h.id),
      firstH2Top: h2s.length ? h2s[0].getBoundingClientRect().top : null,
      aside: { shown: shown(aside), heading: text(aside && aside.querySelector(".doc-toc-title")), links: tocOf(aside) },
      fold: {
        shown: shown(fold),
        summary: text(fold && fold.querySelector("summary")),
        links: tocOf(fold),
        top: fold ? fold.getBoundingClientRect().top : null,
      },
      prev: pagerLink("prev"),
      next: pagerLink("next"),
      steps: steps.length,
      stepNumbers: steps.map((li) => getComputedStyle(li, "::before").content),
      callout: text(callout && callout.querySelector(".doc-callout-title")),
      contrast: contrasts(),
      menu: (() => {
        const nav = document.querySelector(".docs-mobile-nav");
        if (!shown(nav)) return null;
        const second = nav.querySelector(".docs-mobile-list li + li");
        return {
          icon: !!nav.querySelector("summary svg"),
          staggered: second ? parseFloat(getComputedStyle(second).marginTop) : 0,
        };
      })(),
    };

    // The contrast of the search's and the contents' small text (4.5:1) and
    // of the search field's border (3:1) against what they stand on.
    function contrasts() {
      const rgb = (value) => {
        const m = value.match(/rgba?\(([^)]+)\)/);
        if (m) {
          const [r, g, b, a = 1] = m[1].split(/[ ,/]+/).filter(Boolean).map(Number);
          return [r / 255, g / 255, b / 255, a];
        }
        const c = value.match(/color\(srgb ([^)]+)\)/);
        if (c) {
          const [r, g, b, a = 1] = c[1].split(/[ /]+/).filter(Boolean).map(Number);
          return [r, g, b, a];
        }
        return null;
      };
      const behind = (el) => {
        for (let node = el; node; node = node.parentElement) {
          const c = rgb(getComputedStyle(node).backgroundColor);
          if (c && c[3] > 0.5) return c;
        }
        return rgb(getComputedStyle(document.body).backgroundColor);
      };
      const lum = ([r, g, b]) => {
        const f = (v) => (v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
        return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
      };
      const ratio = (a, b) => {
        const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p);
        return (x + 0.05) / (y + 0.05);
      };
      const out = [];
      const field = [...document.querySelectorAll(".doc-search-input")].find(shown);
      const pick = (selector) => [...document.querySelectorAll(selector)].find(shown);
      for (const [name, el, pseudo, prop, need] of [
        ["the contents' heading", pick(".doc-toc .doc-toc-title"), null, "color", 4.5],
        ["the search placeholder", field, "::placeholder", "color", 4.5],
        ["the search field's border", field, null, "borderTopColor", 3],
      ]) {
        if (!el) continue;
        const fg = rgb(getComputedStyle(el, pseudo)[prop]);
        const bg = behind(prop === "borderTopColor" ? el.parentElement : el);
        if (fg && bg) out.push({ name, ratio: Math.round(ratio(fg, bg) * 100) / 100, need });
      }
      return out;
    }
  });
}

// Every picture of the page's text once it has loaded: the file that is
// drawn, the size the page keeps free for it, its own size, and its words.
async function readFigures(page) {
  const images = page.locator("main .doc-figure img");
  const count = await images.count();
  const figures = [];
  for (let at = 0; at < count; at++) {
    const image = images.nth(at);
    await image.scrollIntoViewIfNeeded();
    figures.push(
      await image.evaluate(async (img) => {
        const loaded = new Promise((done) => {
          img.addEventListener("load", done);
          img.addEventListener("error", done);
          setTimeout(done, 10000);
        });
        if (!img.naturalWidth) await loaded;
        const caption = img.closest("figure").querySelector("figcaption");
        return {
          file: new URL(img.currentSrc || img.src).pathname,
          stated: [img.getAttribute("width"), img.getAttribute("height")].map(Number),
          own: [img.naturalWidth, img.naturalHeight],
          lazy: img.loading === "lazy",
          alt: img.getAttribute("alt"),
          caption: caption ? caption.textContent.trim() : "",
          group: !!img.closest(".home-group"),
          start: !!img.closest(".home-main"),
        };
      }),
    );
  }
  return figures;
}

function checkFigures(figures, lang, scheme, fail) {
  if (figures.length === 0) fail("the page shows no picture");
  const variant = new RegExp(`^/screenshots/[a-z0-9-]+\\.${lang}\\.${scheme}\\.png$`);
  for (const figure of figures) {
    if (!variant.test(figure.file)) fail(`shows ${figure.file}, not its ${lang} ${scheme} picture`);
    if (JSON.stringify(figure.own) !== JSON.stringify(figure.stated))
      fail(`keeps ${figure.stated.join(" x ")} free for ${figure.file}, which is ${figure.own.join(" x ")}`);
    if (!figure.lazy) fail(`${figure.file} does not load lazily`);
    if (figure.alt === null || (figure.alt === "") !== figure.group) fail(`${figure.file} has the alt text ${JSON.stringify(figure.alt)}`);
    if (!figure.start && !figure.caption) fail(`${figure.file} has no caption`);
  }
}

// The words around the page's text, each under a name, and the headings and
// entries of its menus.
function readChrome(page) {
  return page.evaluate(() => {
    const words = {};
    const put = (name, selector, read) => {
      const el = document.querySelector(selector);
      if (el) words[name] = (read(el) || "").replace(/\s+/g, " ").trim();
    };
    const label = (el) => el.getAttribute("aria-label");
    const text = (el) => el.textContent;
    put("the sidebar's name", ".docs-sidebar", label);
    put("the menu's name", ".docs-nav, .home-menu-nav", label);
    put("the phone menu's name", ".docs-mobile-nav", label);
    put("the phone menu's button", ".docs-mobile-nav summary, .home-menu > summary", (el) => text(el).trim() || label(el));
    put("the main entries' name", ".home-nav", label);
    put("the language switch's name", ".docs-lang-switch", label);
    put("the breadcrumb's name", ".doc-crumbs", label);
    put("the kind of page", ".doc-meta .is-kind", text);
    put("the reading time", ".doc-meta .doc-reading", text);
    put("the contents' heading", ".doc-toc-title", text);
    put("the contents' fold-out", ".doc-toc-fold > summary", text);
    put("the pager's name", ".doc-pager", label);
    put("the way back", ".doc-pager-prev small", text);
    put("the way on", ".doc-pager-next small", text);
    put("the search button's name", ".docs-search-toggle > summary", label);
    put("the search field's label", ".doc-search-label", text);
    put("the search field's placeholder", ".doc-search-input", (el) => el.placeholder);
    put("the result list's name", ".doc-search-results", label);
    put("the search's empty answer", ".doc-search-input", (el) => el.dataset.none);
    put("the search's count", ".doc-search-input", (el) => el.dataset.count);
    put("the footer", ".docs-footer", text);

    const menu = (heading, link) =>
      [...document.querySelectorAll(`${heading}, ${link}`)].map((el) => (el.matches("a") ? "  " : "") + el.textContent.replace(/\s+/g, " ").trim());
    // Where every switch on the page leads, the phone's included.
    const twin = (lang) =>
      [...new Set([...document.querySelectorAll(`.docs-lang-link[data-lang="${lang}"]`)].map((link) => new URL(link.href).pathname))].join(" or ");
    return {
      words,
      twins: [twin("en"), twin("de")],
      entries: [...document.querySelectorAll(".home-nav a")].map((a) => a.textContent.trim()),
      sidebar: menu(".docs-nav-heading", ".docs-nav-link"),
      phone: menu(".docs-mobile-heading", ".docs-mobile-link"),
    };
  });
}

// A German page's words beside its English twin's.
function checkChrome(english, german, twins, fail) {
  const names = Object.keys(english.words);
  const expected = german.sidebar.length ? 20 : 10;
  if (names.length !== expected) fail(`${names.length} words around the text are read, not ${expected}`);
  if (JSON.stringify(names) !== JSON.stringify(Object.keys(german.words))) fail("its words around the text are not its English twin's");
  for (const name of names) {
    if (!english.words[name] || !german.words[name]) fail(`${name} is empty`);
    else if (english.words[name] === german.words[name]) fail(`${name} is English: ${german.words[name]}`);
  }
  const headings = (menu) => menu.filter((entry) => !entry.startsWith("  "));
  if (headings(german.phone).length !== 7) fail(`the menu has ${headings(german.phone).length} areas, not seven`);
  for (const title of headings(german.phone)) if (headings(english.phone).includes(title)) fail(`the menu's area ${title} is English`);
  for (const title of german.entries) if (english.entries.includes(title)) fail(`the main entry ${title} is English`);
  for (const page of [english, german]) {
    if (JSON.stringify(page.twins) !== JSON.stringify(twins)) fail(`the language switch leads to ${page.twins.join(" and ")}, not ${twins.join(" and ")}`);
    if (page.sidebar.length && JSON.stringify(page.sidebar) !== JSON.stringify(page.phone)) fail("the phone's menu does not list what the sidebar does");
  }
}

// Where the sidebar's link of the page stands once the page has loaded.
function readSidebar(page) {
  return page.evaluate(() => {
    const bar = document.querySelector(".docs-sidebar");
    const active = bar && bar.querySelector(".docs-nav-link.is-active");
    if (!bar || !active) return null;
    const box = bar.getBoundingClientRect();
    const link = active.getBoundingClientRect();
    return { inView: link.top >= box.top && link.bottom <= box.bottom, pageScrolled: window.scrollY };
  });
}

// After a jump to the page's second h2 from „Auf dieser Seite“, the
// contents mark that section.
async function checkToc(page, fail) {
  const target = await page.evaluate(() => {
    const links = [...document.querySelectorAll("aside.doc-toc a")];
    return links.length > 1 ? links[1].getAttribute("href") : null;
  });
  if (!target) return;
  await page.locator(`aside.doc-toc a[href="${target}"]`).click();
  await page.waitForTimeout(400);
  const marked = await page.evaluate(() => [...document.querySelectorAll("aside.doc-toc a.is-active")].map((a) => a.getAttribute("href")));
  if (marked.length !== 1 || marked[0] !== target) fail(`after a jump to ${target} the contents mark ${JSON.stringify(marked)}`);
}

// The page's width against its screen, and the scheme it draws.
function readFrame(page) {
  return page.evaluate(() => {
    const [r, g, b] = getComputedStyle(document.body).backgroundColor.match(/\d+/g).map(Number);
    return {
      overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth,
      dark: matchMedia("(prefers-color-scheme: dark)").matches,
      backgroundLight: r + g + b > 382,
    };
  });
}

function checkFrame(frame, scheme, fail) {
  if (frame.overflow > 0) fail(`the page is ${frame.overflow} px wider than its screen`);
  if (frame.dark !== (scheme === "dark")) fail(`the browser does not ask for the ${scheme} scheme`);
  if (frame.backgroundLight === (scheme === "dark")) fail(`the page does not draw the ${scheme} scheme`);
}

function checkTemplate(spec, shown, width, fail) {
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

  if (!shown.expected.crumbs) fail("the page is in no navigation");
  else if (!same(shown.crumbs, shown.expected.crumbs))
    fail(`breadcrumb ${JSON.stringify(shown.crumbs)}, not ${JSON.stringify(shown.expected.crumbs)}`);
  if (!shown.titleAfterCrumbs) fail("the title does not follow the breadcrumb");

  if (shown.kind !== spec.kind) fail(`kind ${JSON.stringify(shown.kind)}, not ${spec.kind}`);
  if (!spec.time.test(shown.time || "")) fail(`reading time ${JSON.stringify(shown.time)}`);

  if (shown.h2s.length === 0) fail("the page has no h2 for „Auf dieser Seite“");
  if (width >= 1200) {
    if (!shown.aside.shown) fail("„Auf dieser Seite“ is not shown beside the text");
    if (shown.fold.shown) fail("the fold-out shows at desk width");
    if (!same(shown.aside.links, shown.h2s)) fail(`the contents list ${shown.aside.links}, not the h2s ${shown.h2s}`);
    if (!shown.aside.heading) fail("„Auf dieser Seite“ has no heading");
  } else {
    if (shown.aside.shown) fail("the right column shows on the phone");
    if (!shown.fold.shown) fail("the fold-out does not show on the phone");
    if (!same(shown.fold.links, shown.h2s)) fail(`the fold-out lists ${shown.fold.links}, not the h2s ${shown.h2s}`);
    if (!(shown.fold.top < shown.firstH2Top)) fail("the fold-out is not above the text");
    if (!shown.fold.summary) fail("the fold-out has no label");
  }

  for (const rel of ["prev", "next"]) {
    const want = shown.expected[rel];
    const got = shown[rel];
    if (!same(got && { path: got.path, title: got.title }, want && { path: want.path, title: want.title }))
      fail(`${rel} is ${JSON.stringify(got)}, not ${JSON.stringify(want && { path: want.path, title: want.title })}`);
  }

  for (const c of shown.contrast) {
    if (c.ratio < c.need) fail(`${c.name} has a contrast of ${c.ratio}:1, under ${c.need}:1`);
  }
  if (width < 1200 && shown.menu) {
    if (!shown.menu.icon) fail("the menu button shows no menu icon");
    if (shown.menu.staggered !== 0) fail(`the menu's entries are staggered by ${shown.menu.staggered} px`);
  }

  if (spec.steps) {
    if (shown.steps < 2) fail(`${shown.steps} numbered steps`);
    if (shown.stepNumbers.some((content) => content === "none" || content === "normal"))
      fail("a step shows no number");
    if (shown.callout !== spec.steps) fail(`the note box is titled ${JSON.stringify(shown.callout)}`);
  }
}

// Types the query into the page's search field (the sidebar's at desk
// width; on the phone the one behind the top bar's search button) and reads
// what it lists, then what the arrow key and Escape do.
async function checkSearch(page, width, fail, where = ".docs-sidebar") {
  let field;
  if (width >= 1200) {
    field = page.locator(`${where} .doc-search-input`);
  } else {
    const toggle = page.locator(".docs-topbar .docs-search-toggle > summary");
    if ((await toggle.count()) !== 1 || !(await toggle.isVisible())) return fail("no search button in the top bar");
    await toggle.click();
    field = page.locator(".docs-topbar .doc-search-input");
  }
  if ((await field.count()) !== 1 || !(await field.isVisible())) return fail("no search field to type into");
  const label = await field.evaluate((input) => (input.labels[0] ? input.labels[0].textContent.trim() : input.getAttribute("aria-label")));
  if (!label) fail("the search field has no label");

  await field.fill(SEARCH.query);
  const list = page.locator(`#${await field.getAttribute("aria-controls")}`);
  const hit = list.locator(`a[href^="${SEARCH.expect.path}"]`);
  try {
    await hit.first().waitFor({ state: "visible", timeout: 5000 });
  } catch (_error) {
    return fail(`„${SEARCH.query}“ lists no link to ${SEARCH.expect.path}`);
  }
  const listName = await list.getAttribute("aria-label");
  if (!listName) fail("the result list has no accessible name");
  const hitText = (await hit.first().textContent()).replace(/\s+/g, " ");
  if (!hitText.includes(SEARCH.expect.title)) fail(`the result reads ${JSON.stringify(hitText)}, not ${SEARCH.expect.title}`);

  await field.press("ArrowDown");
  const focusedResult = await page.evaluate(() => !!document.activeElement.closest(".doc-search-results a"));
  if (!focusedResult) fail("the arrow key does not reach the results");

  await page.keyboard.press("Escape");
  const after = await field.evaluate((input) => ({
    value: input.value,
    listed: document.getElementById(input.getAttribute("aria-controls")).querySelectorAll("a").length,
    shown: !document.getElementById(input.getAttribute("aria-controls")).hidden,
    focused: document.activeElement === input,
  }));
  if (after.value !== "" || after.listed !== 0 || after.shown) fail(`Escape leaves ${JSON.stringify(after)}`);
  if (!after.focused) fail("Escape does not return to the search field");

  // The status line is a live region: an empty one stays rendered, so the
  // count written into it is heard.
  const status = await field.evaluate((input) => getComputedStyle(document.getElementById(input.getAttribute("aria-describedby"))).display);
  if (status === "none") fail("the empty search status is not rendered, so its count is not heard");

  if (width < 1200) {
    // The panel covers the page under it: Escape in the empty field closes
    // it and returns to its button, and leaving it closes it too.
    await page.keyboard.press("Escape");
    const closed = await page.evaluate(() => {
      const toggle = document.querySelector(".docs-topbar .docs-search-toggle");
      return { open: toggle.open, button: document.activeElement === toggle.querySelector("summary") };
    });
    if (closed.open) fail("Escape in the empty field leaves the search panel open");
    if (!closed.button) fail("Escape does not return to the search button");
    await page.evaluate(() => {
      const toggle = document.querySelector(".docs-topbar .docs-search-toggle");
      toggle.open = true;
      toggle.querySelector(".doc-search-input").focus();
    });
    await page.keyboard.press("Tab");
    const left = await page.evaluate(() => document.querySelector(".docs-topbar .docs-search-toggle").open);
    if (left) fail("the search panel stays open once the focus has left it");
  }
}

// What the start page shows (board 02 A).
function readStart(page) {
  return page.evaluate(() => {
    const shown = (el) => !!el && el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden";
    const href = (a) => (a ? new URL(a.href).pathname + new URL(a.href).hash : null);
    const top = document.querySelector(".home-top");
    const hero = document.querySelector(".home-hero img");
    return {
      sidebar: !!document.querySelector(".docs-sidebar"),
      top: shown(top),
      logo: shown(top && top.querySelector(".docs-logo")),
      entries: top ? [...top.querySelectorAll(".home-nav a")].filter(shown).length : 0,
      search: shown(top && top.querySelector(".home-search .doc-search-input")),
      menu: shown(top && top.querySelector(".home-menu > summary")),
      lang: shown(top && top.querySelector(".docs-lang-switch")),
      h1: !!document.querySelector(".home-hero h1"),
      buttons: [...document.querySelectorAll(".home-cta a")].map(href),
      hero: !!hero && hero.complete && hero.naturalWidth > 0,
      groups: [...document.querySelectorAll(".home-group")].map((group) => ({
        picture: !!group.querySelector("img"),
        title: !!group.querySelector("h3"),
        link: !!group.querySelector("a[href]"),
      })),
      not: href(document.querySelector(".home-not a")),
    };
  });
}

function checkStart(spec, shown, width, fail) {
  if (shown.sidebar) fail("the start page has a sidebar");
  if (!shown.top || !shown.logo || !shown.lang) fail("the top bar lacks the logo or EN/DE");
  if (width >= 1200) {
    if (shown.entries < 5) fail(`the top bar shows ${shown.entries} main entries`);
    if (!shown.search) fail("the top bar shows no search field");
  } else if (!shown.menu) {
    fail("the phone's top bar has no menu");
  }
  if (!shown.h1) fail("no headline");
  if (JSON.stringify(shown.buttons) !== JSON.stringify([spec.install, spec.features]))
    fail(`the buttons lead to ${JSON.stringify(shown.buttons)}`);
  if (!shown.hero) fail("the large picture does not load");
  if (shown.groups.length !== 6) fail(`${shown.groups.length} feature groups, not six`);
  shown.groups.forEach((group, at) => {
    if (!group.picture || !group.title || !group.link) fail(`feature group ${at + 1} lacks its picture, title or link`);
  });
  if (shown.not !== spec.not) fail(`„not“ links to ${shown.not}, not ${spec.not}`);
}

// Where an old link landed: the folds of the page, and the ones around the
// heading the link names.
async function readFold(page, id) {
  await page.waitForFunction((target) => {
    const el = document.getElementById(target);
    return el && el.closest("details.doc-fold");
  }, id, { timeout: 10000 }).catch(() => {});
  return page.evaluate((target) => {
    const el = document.getElementById(target);
    const folds = Array.from(document.querySelectorAll("main details.doc-fold"));
    const around = [];
    for (let node = el && el.parentElement; node; node = node.parentElement) {
      if (node.matches("details.doc-fold")) around.push(node.open);
    }
    const box = el && el.getBoundingClientRect();
    // What the reader sees at the heading's first line: the heading, not a
    // bar that stays on top of the page.
    const seen = box && document.elementFromPoint(box.left + 4, box.top + Math.min(box.height, 20) / 2);
    return {
      found: Boolean(el),
      folds: folds.length,
      closed: folds.filter((fold) => !fold.open).length,
      inSummary: Boolean(el && el.parentElement && el.parentElement.tagName === "SUMMARY"),
      // The fold's marker is drawn, not read out: its text has an empty
      // alternative.
      marker: el && el.parentElement ? getComputedStyle(el.parentElement, "::before").content : null,
      around,
      // A heading scrolled to the top can sit a fraction of a pixel above it.
      inView: Boolean(box && box.top > -1 && box.top < window.innerHeight),
      covered: Boolean(seen && !el.contains(seen)),
    };
  }, id);
}

function checkFold(shown, depth, fail) {
  if (!shown.found) return fail("the heading the link names is not on the page");
  if (shown.folds < 3) fail(`${shown.folds} folds under the rules`);
  if (shown.closed === 0) fail("no fold is closed");
  if (!shown.inSummary) fail("the heading is not the summary of its fold");
  else if (!/\/\s*""$/.test(shown.marker || "")) fail(`the fold's marker ${shown.marker} is read out`);
  if (shown.around.length !== depth) fail(`the heading sits in ${shown.around.length} fold(s), not ${depth}`);
  if (!shown.around.every(Boolean)) fail("a fold around the heading stays closed");
  if (!shown.inView) fail("the heading is not in view");
  else if (shown.covered) fail("the heading is covered by what stays on top of the page");
}

// The index the build writes: every page of the navigation of both
// languages, as text.
async function checkIndex(base, findings) {
  let index;
  try {
    index = await (await fetch(base + "/search.json")).json();
  } catch (error) {
    return findings.push(`/search.json is no JSON: ${error.message}`);
  }
  for (const lang of ["en", "de"]) {
    const pages = index.filter((entry) => entry.lang === lang);
    if (pages.length < 25) findings.push(`/search.json holds ${pages.length} ${lang} pages`);
  }
  for (const entry of index) {
    const text = JSON.stringify(entry);
    if (!entry.title || !entry.url) findings.push(`/search.json: an entry without title or url: ${text.slice(0, 80)}`);
    if (/(^|\s)##\s|\]\(|\{%|\{\{/.test(text)) findings.push(`/search.json: Markdown or Liquid in ${entry.url}`);
  }
}

async function main() {
  if (!fs.existsSync(path.join(SITE, "index.html"))) {
    console.error(`walk.js: no built site at ${SITE} (run jekyll build -s docs -d ${SITE} first)`);
    process.exit(2);
  }
  const { server, base } = await serve(SITE);
  const browser = await launchChromium();
  const findings = [];
  let checks = 0;
  await checkIndex(base, findings);

  try {
    for (const scheme of SCHEMES) {
      for (const width of WIDTHS) {
        const context = await browser.newContext({
          viewport: { width, height: 900 },
          deviceScaleFactor: 1,
          colorScheme: scheme,
        });
        // The site sends a reader to the language they chose or their
        // browser speaks; the walk reads each page in its own.
        await context.addInitScript(() => {
          try {
            const lang = location.pathname.startsWith("/de/") ? "de" : "en";
            window.localStorage.setItem("portfolixir-docs-lang", lang);
          } catch (_error) {
            /* no storage: the page stays where it is for an English browser */
          }
        });
        const page = await context.newPage();
        const outside = [];
        const chrome = {};
        page.on("request", (request) => {
          if (!request.url().startsWith(base) && !request.url().startsWith("data:")) outside.push(request.url());
        });

        for (const spec of TEMPLATE_PAGES) {
          const label = `${scheme} ${width}px ${spec.url}`;
          const fail = (message) => findings.push(`${label}: ${message}`);
          const response = await page.goto(base + spec.url, { waitUntil: "load" });
          checks++;
          if (!response || response.status() !== 200) {
            fail(`answers ${response && response.status()}`);
            continue;
          }
          if (new URL(page.url()).pathname !== spec.url) {
            fail(`the page sent the reader on to ${page.url()}`);
            continue;
          }
          checkFrame(await readFrame(page), scheme, fail);
          checkTemplate(spec, await readTemplate(page), width, fail);
          chrome[spec.url] = await readChrome(page);
          if (width >= 1200) await checkToc(page, fail);
          checkFigures(await readFigures(page), langOf(spec.url), scheme, fail);
        }

        if (width >= 1200) {
          for (const url of SIDEBAR_PAGES) {
            const fail = (message) => findings.push(`${scheme} ${width}px ${url}: ${message}`);
            await page.goto(base + url, { waitUntil: "load" });
            checks++;
            const sidebar = await readSidebar(page);
            if (!sidebar) fail("the sidebar marks no current page");
            else {
              if (!sidebar.inView) fail("the sidebar opens without the current page's link in view");
              if (sidebar.pageScrolled !== 0) fail("bringing the sidebar's link into view scrolled the page");
            }
          }
        }

        for (const spec of START_PAGES) {
          const fail = (message) => findings.push(`${scheme} ${width}px ${spec.url}: ${message}`);
          const response = await page.goto(base + spec.url, { waitUntil: "load" });
          checks++;
          if (!response || response.status() !== 200) {
            fail(`answers ${response && response.status()}`);
            continue;
          }
          checkFrame(await readFrame(page), scheme, fail);
          // The large picture is in view, so it loads even as a lazy one.
          await page
            .waitForFunction(() => {
              const img = document.querySelector(".home-hero img");
              return !img || (img.complete && img.naturalWidth > 0);
            }, null, { timeout: 10000 })
            .catch(() => {});
          checkStart(spec, await readStart(page), width, fail);
          chrome[spec.url] = await readChrome(page);
          if (spec.search && width >= 1200) await checkSearch(page, width, fail, ".home-top .home-search");
          checkFigures(await readFigures(page), langOf(spec.url), scheme, fail);
        }

        for (const { url } of [...TEMPLATE_PAGES, ...START_PAGES].filter((spec) => langOf(spec.url) === "de")) {
          const twin = url.replace("/de/", "/");
          if (chrome[url] && chrome[twin]) checkChrome(chrome[twin], chrome[url], [twin, url], (message) => findings.push(`${scheme} ${width}px ${url}: ${message}`));
          else findings.push(`${scheme} ${width}px ${url}: its words were not read beside its English twin's`);
        }

        for (const spec of FOLDS) {
          const fail = (message) => findings.push(`${scheme} ${width}px ${spec.url}: ${message}`);
          await page.goto(base + encodeURI(spec.url), { waitUntil: "load" });
          checks++;
          await page.waitForURL((url) => url.pathname === spec.path, { timeout: 10000 }).catch(() => {});
          if (new URL(page.url()).pathname !== spec.path) {
            fail(`lands on ${page.url()}, not ${spec.path}`);
            continue;
          }
          checkFold(await readFold(page, spec.id), spec.depth, fail);
        }

        {
          const fail = (message) => findings.push(`${scheme} ${width}px search on ${SEARCH.url}: ${message}`);
          await page.goto(base + SEARCH.url, { waitUntil: "load" });
          checks++;
          await checkSearch(page, width, fail);
        }

        for (const url of outside) findings.push(`${scheme} ${width}px: a request leaves the site: ${url}`);
        await context.close();
      }
    }
  } finally {
    await browser.close();
    server.close();
  }

  if (findings.length) {
    console.error(`walk.js: ${findings.length} finding(s) on ${checks} page reads:\n  ` + findings.join("\n  "));
    process.exit(1);
  }
  console.log(`walk.js: ${checks} page reads, the template, the widths and the schemes hold`);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
