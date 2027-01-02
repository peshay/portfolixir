// How the pages lie on a phone and on a desktop, measured in a real browser
// and driven by test/browser/page_layout_test.exs, which boots the endpoint
// on the review seed and passes the base URL, the signed locale cookie and
// the ids it needs as JSON in the only argument. LiveViewTest applies no
// CSS, so no other test sees which of two layouts shows, what wraps or what
// leaves the window.
//
// One walk in German, whose words are the longest. Each page is opened once
// at 1200 px, measured, and measured again at each narrower width; a finding
// is filed under the question it answers wrongly (`measuring`, measure.js).
//
// Prints one JSON object on stdout: a list of findings per question, all
// empty when everything holds, and how many rows each question measured.
"use strict";

const { settle } = require("./settle");
const { PHONE, DESKTOP, measuring } = require("./measure");
// A window whose tiles still draw a table in columns; in a phone's a row is
// lines.
const NARROW = 500;

const { before_seed: beforeSeed, ids, lists, routes, export: statement, open: arrive, resize: narrow, row, style, survey } = measuring([
  "gutters",
  "width",
  "shown",
  "phone_rows",
  "names",
  "one_line",
  "tabs",
  "category",
  "drawer",
  "placed",
  "small",
  "title",
  "dates",
  "alike"
]);

// Opens a page and reads its dates and its shared parts, those once more when
// it is made as narrow as a phone; `reached` keeps the pages for the row that
// asks after all of them.
const reached = new Set();
async function open(page, path) {
  await arrive(page, path);
  reached.add(path.split("?")[0]);
  await dates(page, path);
  await alike(page, path);
}

async function resize(page, width, height) {
  await narrow(page, width, height);
  if (width === PHONE) await alike(page, new URL(page.url()).pathname);
}

// A German page writes a date as 24.12.2026: in its text, drawn or in a part
// that is closed, and in what a pointer or a screen reader is told. The
// journal alone shows a changed field's value as it is stored.
function dates(page, label) {
  return row(page, "dates", label, () => {
    const iso = /(?<!\d)\d{4}-(?:0[1-9]|1[0-2])-\d{2}(?!\d)/;
    const told = (el) => ["title", "aria-label", "alt"].map((name) => el.getAttribute(name) || "");
    const read = (el) => [...Array.from(el.childNodes, (node) => (node.nodeType === Node.TEXT_NODE ? node.data : "")), ...told(el)];
    const seen = Array.from(document.body.querySelectorAll(":not(script, style, .journal-change *)")).flatMap((el) => read(el).filter((words) => iso.test(words)).map((words) => [el, words]));
    return seen.map(([el, words]) => {
      const holder = el.closest("[id]");
      return "„" + words.trim().replace(/\s+/g, " ").slice(0, 80) + "“ in " + el.tagName.toLowerCase() + (holder ? " of #" + holder.id : "");
    });
  });
}

// The parts one rule draws for every page, also where they are still closed: a
// sign's colour, a table that leaves the scrolling to its frame, the column it
// is read for and the summary of a disclosure. Each figure of a table is asked
// as a loss, so a table without one today is measured as well; the cells left
// out say why there is no figure, stand muted beside one or draw a course.
// `all` asks for a page that has every part.
function alike(page, label, all = false) {
  return row(page, "alike", label, (all) => {
    const every = (selector) => Array.from(document.querySelectorAll(selector));
    const kinds = {
      "a gain": [every(".is-positive"), { color: "var(--color-positive)" }],
      "a loss": [every(".is-negative"), { color: "var(--color-danger)" }],
      "a figure as a loss": [every("td.num:not(.is-positive, .is-negative, .trade-pa--na, .hs-span--open, .crash-pp, [data-role='stack-course'])"), { color: "var(--color-danger)" }],
      "a table in its frame": [every(".data-table-wrapper > table"), { overflow: "visible" }],
      // In a tile as narrow as a phone a row is lines, and has no column.
      "the column it is read for": [every(".col-subject").filter((el) => getComputedStyle(el).display === "table-cell"), { position: "sticky", right: "0px" }],
      "a summary": [every(".disclosure-summary:not(:hover)"), { color: "var(--color-text-muted)", fontSize: "12px", fontWeight: "500", letterSpacing: "0.48px" }]
    };
    const asked = kinds["a figure as a loss"][0];
    asked.forEach((el) => el.classList.add("is-negative"));
    const findings = Object.entries(kinds).flatMap(([kind, [els, wanted]]) => {
      if (all && els.length === 0) return ["it has no " + kind];
      const named = (el) => kind + " „" + layout.words(el) + "“ in " + (el.closest("[id]") ? "#" + el.closest("[id]").id : el.className);
      return els.flatMap((el) => layout.differs(el, wanted).map((finding) => named(el) + ": " + finding)).slice(0, 3);
    });
    asked.forEach((el) => el.classList.remove("is-negative"));
    return findings;
  }, all);
}

// What this walk reads for its dates alone: the pages it measures nothing
// else of, a bond, a security with a forecast, each tab of a security with
// notes and dates to come, and a rule with its versions.
async function read(page) {
  const own = ["/dashboards", "/dashboards/new", "/dashboards/" + ids.dashboard, "/widgets", "/buckets", "/classifications", "/classifications/new"];
  for (const path of [...own, "/securities/" + ids.bond, "/securities/" + ids.predicted + "?tab=predictions"]) await open(page, path);
  const [path, tabs] = ["/securities/" + ids.noted, ".detail-pane-tabs [role='tab']"];
  await open(page, path);
  const count = await page.locator(tabs).count();
  await row(page, "dates", path + "'s tabs", (count) => (count > 1 ? [] : ["none is found to press"]), count);
  for (let tab = 1; tab < count; tab += 1) {
    await page.locator(tabs).nth(tab).click();
    await page.waitForFunction(([tabs, tab]) => document.querySelectorAll(tabs)[tab].classList.contains("is-active"), [tabs, tab]);
    await settle(page);
    await dates(page, path + ", tab " + (tab + 1));
    await alike(page, path + ", tab " + (tab + 1));
  }
  await open(page, "/risk");
  await page.locator("#policy-rules [phx-click='edit_rule']").first().click();
  await page.waitForSelector("#policy-rule-versions");
  await settle(page);
  await dates(page, "a rule's versions");
  await alike(page, "a rule's versions");
}

// Every page the router has was opened.
function everyPage(page) {
  const left = routes.filter((route) => !Array.from(reached).some((path) => new RegExp("^" + route.replace(/:\w+/g, "\\d+") + "$").test(path)));
  return row(page, "dates", "the router's pages", (left) => left.map((route) => "no page of this walk is " + route), left);
}

// Which of two forms shows: every selector of `shown` is drawn, none of
// `hidden` is.
function shows(page, label, shown, hidden) {
  return row(page, "shown", label, ({ shown, hidden }) => [
    ...shown.filter((s) => !layout.one(s)).map((s) => s + " is not shown"),
    ...hidden.filter((s) => layout.one(s)).map((s) => s + " is shown"),
    ...hidden.filter((s) => !document.querySelector(s)).map((s) => s + " is not on the page")
  ], { shown, hidden });
}

// The lists the page has for a phone, each beside the table it stands for:
// at 390 px the list is drawn and the table is not, at 1200 px the other way
// round. `met` keeps the page's lists for the row that asks after all of them.
const met = { [PHONE]: new Set(), [DESKTOP]: new Set() };
async function forms(page, label) {
  await row(page, "shown", label + ", list or table", (phone) => {
    const seen = Array.from(document.querySelectorAll(".phone-rows")).filter((el) => layout.drawn(el.parentElement));
    if (seen.length === 0) return ["there is no list for a phone"];
    return seen.flatMap((list) => {
      const named = list.id ? "#" + list.id : "." + Array.from(list.classList).pop();
      let table = list.previousElementSibling;
      while (table && !table.matches("table, :has(table)")) table = table.previousElementSibling;
      if (!table) return [named + " stands beside no table"];
      const drawn = [layout.drawn(list), layout.drawn(table)];
      return drawn[0] === phone && drawn[1] === !phone ? [] : [named + (drawn[0] ? " is" : " is not") + " drawn, its table" + (drawn[1] ? " is" : " is not")];
    });
  }, page.viewportSize().width === PHONE);
  const here = await page.evaluate((lists) => lists.filter((s) => Array.from(document.querySelectorAll(s)).some((el) => layout.drawn(el.parentElement))), lists);
  for (const list of here) met[page.viewportSize().width].add(list);
}

// Every list a template draws for a phone was measured, at both widths.
function everyList(page) {
  const left = lists.length === 0 ? ["the templates draw none"] : Object.keys(met).flatMap((width) => lists.filter((list) => !met[width].has(list)).map((list) => "no page of this walk shows " + list + " at " + width + " px"));
  return row(page, "shown", "the templates' lists", (left) => left, left);
}

// The page is as wide as the window, and `inside` stand in it.
function fits(page, label, inside = []) {
  return row(page, "width", label, (inside) => {
    const wide = document.scrollingElement.scrollWidth - document.scrollingElement.clientWidth;
    return [
      ...(wide > 0 ? ["the page scrolls " + wide + " px sideways"] : []),
      ...inside.flatMap((s) => {
        const seen = layout.all(s);
        if (seen.length === 0) return [s + " is not shown"];
        return seen.filter((el) => layout.box(el).right > window.innerWidth + 0.5 || layout.box(el).left < -0.5).map(() => s + " leaves the window");
      })
    ];
  }, inside);
}

// A phone list's rows: the last part stands at the row's end, on the line
// the first one starts on, and nothing leaves the row.
function tracks(page, label, selector, parts) {
  return row(page, "phone_rows", label, ({ selector, parts }) => {
    const rows = layout.all(selector).slice(0, 20);
    if (rows.length === 0) return ["no row is shown"];
    return rows.flatMap((el, i) => {
      const boxes = layout.all(":scope > *", el).map(layout.box);
      const last = boxes[boxes.length - 1];
      const style = getComputedStyle(el);
      const end = layout.box(el).right - parseFloat(style.paddingRight);
      const findings = [];
      if (boxes.length !== parts) findings.push("row " + i + " has " + boxes.length + " parts, not " + parts);
      if (Math.abs(last.right - end) > 1) findings.push("row " + i + " ends " + (end - last.right).toFixed(1) + " px before its edge");
      if (last.top >= boxes[0].bottom) findings.push("row " + i + "'s last part dropped under the first");
      if (boxes.some((b, k) => k > 0 && b.left < boxes[k - 1].right - 0.5)) findings.push("row " + i + "'s parts overlap or wrapped");
      return findings;
    });
  }, { selector, parts });
}

// A text stands on one line and inside its box.
function oneLine(page, label, selector) {
  return row(page, "one_line", label, (selector) => {
    const seen = layout.all(selector);
    if (seen.length === 0) return ["none is shown"];
    return seen.flatMap((el) => {
      const words = el.textContent.trim().replace(/\s+/g, " ").slice(0, 40);
      const findings = [];
      if (layout.lines(el) > 1) findings.push("„" + words + "“ stands on " + layout.lines(el) + " lines");
      if (layout.text(el).width > layout.box(el).width + 0.5) findings.push("„" + words + "“ runs " + (layout.text(el).width - layout.box(el).width).toFixed(1) + " px past its box");
      return findings;
    });
  }, selector);
}

// A long name wraps inside `holder`; `most` caps the width the words
// may take.
function wraps(page, label, selector, { holder, most, least = 2 } = {}) {
  return row(page, "names", label, ({ selector, holder, most, least }) => {
    const seen = layout.all(selector);
    if (seen.length === 0) return ["none is shown"];
    return seen.flatMap((el) => {
      const around = layout.box(holder ? el.closest(holder) : el);
      const words = layout.text(el);
      const findings = [];
      if (words.right > around.right + 0.5) findings.push("it runs " + (words.right - around.right).toFixed(1) + " px past its place");
      if (layout.lines(el) < least) findings.push("it stands on " + layout.lines(el) + " line");
      const s = getComputedStyle(el);
      const taken = layout.box(el).width - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight);
      if (most && taken > most + 1) findings.push("it takes " + taken.toFixed(1) + " px, over " + most);
      return findings;
    });
  }, { selector, holder, most, least });
}

// The gutter between the page's edges and what stands in it: a band that
// spans the page keeps it as its own padding, a block stands inside it.
function gutter(page, label, selector, least) {
  return row(page, "gutters", label, ({ selector, least }) => {
    const seen = layout.all(selector);
    if (seen.length === 0) return ["none is shown"];
    const main = layout.box(document.querySelector(".workspace-page") || document.body);
    return seen.flatMap((el) => {
      const s = getComputedStyle(el);
      const outer = [layout.box(el).left - main.left, main.right - layout.box(el).right];
      const band = outer[0] < 1 && outer[1] < 1;
      const [left, right] = band ? [parseFloat(s.paddingLeft), parseFloat(s.paddingRight)] : outer;
      const named = el.id ? "#" + el.id : el.tagName.toLowerCase() + "." + (el.classList[0] || "");
      return Math.abs(left - least) > 1 || right < least - 1 ? [named + " stands " + left.toFixed(1) + " and " + right.toFixed(1) + " px from the edges"] : [];
    });
  }, { selector, least });
}

// What stands directly in the page keeps a phone's 16 px from its edges: a
// band that spans the page as its padding, anything else by its place. A
// wrapper without a padding is no band, and what stands in it is asked. Two
// keep a measure of their own: the securities' toolbar, the narrow end of its
// clamp, and the import's drop zone, whose frame is dashed and centred. A row
// of tabs scrolls under the edge; an answer not yet given has no height.
const KEPT = { ".workspace-panel > .toolbar": 10, ".import-drop-zone": 24 };
function blocks(page, label) {
  return row(page, "gutters", label + "'s blocks", (kept) => {
    const main = layout.box(layout.one(".workspace-page, .workspace-panel"));
    const asked = (el) => {
      if (el.matches(".area-tabs, .detail-pane-tabs, dialog") || layout.box(el).height === 0) return [];
      const s = getComputedStyle(el);
      const outer = [layout.box(el).left - main.left, main.right - layout.box(el).right];
      const padding = [s.paddingLeft, s.paddingRight].map(parseFloat);
      const parts = layout.all(":scope > *", el);
      if ([...outer, ...padding].every((gap) => gap < 1) && parts.length > 0) return parts.flatMap(asked);
      const [left, right] = outer.map((gap, side) => (gap < 1 ? padding[side] : gap));
      const named = el.id ? "#" + el.id : el.tagName.toLowerCase() + "." + Array.from(el.classList).join(".");
      const own = Object.keys(kept).find((selector) => el.matches(selector));
      const side = own ? kept[own] : 16;
      return Math.abs(left - side) > 1 || right < side - 1 ? [named + " keeps " + left.toFixed(1) + " and " + right.toFixed(1) + " px from the edges"] : [];
    };
    const seen = layout.all(".workspace-page > *, .workspace-panel > *");
    return seen.length === 0 ? ["none is shown"] : seen.flatMap(asked);
  }, KEPT);
}

// A row of tabs: as much of it as fits, the rest behind a fade at each side
// tabs lie beyond, coming to rest on a tab's start, with one line under it.
async function tabRow(page, label, selector, overflows, wide = PHONE) {
  // The row fits its end to the width it has when the window changes; coming
  // from 1200 px, that is before the menu beside it has gone.
  if (page.viewportSize().width < DESKTOP || overflows) for (const width of [wide + 1, wide]) await resize(page, width);
  await row(page, "tabs", label, async ({ selector, overflows }) => {
    const el = layout.one(selector);
    if (!el) return ["it is not shown"];
    const findings = [];
    const s = getComputedStyle(el);
    const tabs = Array.from(el.children);
    const rest = (left) => new Promise((done) => {
      el.scrollTo({ left, behavior: "instant" });
      setTimeout(done, 150);
    });
    const starts = () => Math.min(...tabs.map((tab) => Math.abs(tab.getBoundingClientRect().left - el.getBoundingClientRect().left - parseFloat(s.paddingLeft))));
    const fade = () => {
      const mask = getComputedStyle(el).maskImage;
      if (mask === "none") return "none";
      return [/transparent 0|rgba\(0, 0, 0, 0\) 0|transparent, |rgba\(0, 0, 0, 0\), /.test(mask) && "left", /calc\(100% - 40px\)/.test(mask) && "right"].filter(Boolean).join(" and ");
    };
    const farthest = el.scrollWidth - el.clientWidth;
    if ((farthest > 0) !== overflows) findings.push(overflows ? "it does not scroll" : "it scrolls " + farthest + " px");
    if (s.overflowY !== "hidden") findings.push("it scrolls up and down");
    if (s.scrollbarWidth !== "none") findings.push("it shows a scrollbar");
    if (s.borderBottomWidth !== "0px" || !/inset/.test(s.boxShadow)) findings.push("the line under it is not drawn inside it");
    if (tabs.some((tab) => tab.scrollWidth > tab.clientWidth + 1 || layout.lines(tab) > 1)) findings.push("a tab is cut or wraps");
    if (!overflows) return fade() === "none" ? findings : [...findings, "it fades " + fade() + " and hides nothing"];
    await rest(0);
    if (fade() !== "right") findings.push("at its start it fades " + (fade() || "nowhere"));
    const second = tabs[1].offsetLeft - tabs[0].offsetLeft;
    await rest(second - 7);
    if (starts() > 1) findings.push("it comes to rest " + starts().toFixed(1) + " px from a tab's start");
    // The end of the news' row is its second tab: nothing lies between.
    if (fade() !== (second < farthest - 2 ? "left and right" : "left")) findings.push("on its second tab it fades " + (fade() || "nowhere"));
    await rest(farthest);
    if (starts() > 1) findings.push("its end stands " + starts().toFixed(1) + " px from a tab's start");
    if (fade() !== "left") findings.push("at its end it fades " + (fade() || "nowhere"));
    return findings;
  }, { selector, overflows });
}

async function securities(page) {
  const [table, rows] = [["#securities-table", "#securities-filter-chips", "#toggle-column-popover"], ["#securities-phone-rows", "#filter-sheet-toggle"]];
  await open(page, "/securities");
  await shows(page, "the securities", table, rows);
  await forms(page, "the securities");
  await page.click("#toggle-column-popover");
  await page.waitForSelector("#column-picker");
  await resize(page, 561);
  await shows(page, "the securities", ["#securities-table", "#column-picker"], rows);
  for (const width of [560, PHONE]) {
    await resize(page, width);
    await shows(page, "the securities", rows, [...table, "#column-picker"]);
  }
  await forms(page, "the securities");
  await blocks(page, "the securities");
  await fits(page, "the securities");
  await row(page, "gutters", "a security's row", () => {
    const rows = layout.all("#securities-phone-rows .phone-row").slice(0, 20);
    if (rows.length === 0) return ["none is shown"];
    return rows.flatMap((el) => {
      const parts = layout.all(":scope > *", el).map(layout.box);
      const gaps = [parts[0].left - layout.box(el).left, layout.box(el).right - parts[parts.length - 1].right];
      return gaps.every((gap) => Math.abs(gap - 16) <= 1) ? [] : ["it keeps " + gaps.map((g) => g.toFixed(1)).join(" and ") + " px from its edges"];
    });
  });
}

// A security whose name is one word of 80 letters.
async function security(page) {
  const path = "/securities/" + ids.long_security;
  const actions = [".detail-pane-head__actions > *"];
  const figures = (columns) => row(page, "placed", "the overview's figures", (columns) => {
    const lefts = new Set(layout.all(".overview-reading .overview-metrics > *").map((el) => Math.round(layout.box(el).left)));
    return lefts.size === columns ? [] : ["they stand in " + lefts.size + " columns, not " + columns];
  }, columns);

  await open(page, path);
  await figures(3);
  for (const width of [DESKTOP, 1024, 768, PHONE]) {
    await resize(page, width);
    await fits(page, "a security of one long word", actions);
  }
  await figures(2);
  await wraps(page, "a security's name", ".detail-pane-head h2", { holder: ".detail-pane-head__title" });
  await tabRow(page, "a security's tabs", ".detail-pane-tabs", true);
  await resize(page, DESKTOP);
  await tabRow(page, "a security's tabs", ".detail-pane-tabs", false);

  await open(page, path + "?tab=chart");
  for (const width of [DESKTOP, 1024, 768]) {
    await resize(page, width);
    await fits(page, "a security's chart", [".chart-toggle", ".range-button"]);
  }
  await popover(page, "a chart's own range", "#detail-period-custom", ".range-buttons");

  await open(page, path + "?tab=trades");
  await oneLine(page, "a labelled tip", ".metric-tooltip--labelled summary");
  await forms(page, "a security's trades");
  await resize(page, PHONE);
  await forms(page, "a security's trades");

  await open(page, path + "?tab=news");
  await forms(page, "a security's stories");
  await resize(page, PHONE);
  await forms(page, "a security's stories");

  await open(page, path + "?tab=quotes");
  await forms(page, "a security's quotes");
  await resize(page, PHONE);
  await forms(page, "a security's quotes");
  await tracks(page, "a quote's row", "#quote-phone-rows .phone-row", 2);
}

// The popover of a range of one's own opens under its trigger, and nothing
// under it moves.
async function popover(page, label, details, below) {
  await row(page, "placed", label, async ({ details, below }) => {
    const el = document.querySelector(details);
    const before = layout.box(layout.one(below)).top;
    el.open = true;
    await new Promise((done) => requestAnimationFrame(done));
    const [trigger, body] = [layout.box(el.querySelector("summary")), layout.box(el.querySelector(".period-popover"))];
    const findings = [];
    if (layout.box(layout.one(below)).top !== before) findings.push("the page moves by " + (layout.box(layout.one(below)).top - before) + " px");
    if (Math.abs(body.top - trigger.bottom - 6) > 1.5) findings.push("it opens " + (body.top - trigger.bottom).toFixed(1) + " px under its trigger");
    if (Math.abs(body.right - trigger.right) > 1.5 && Math.abs(body.left - trigger.left) > 1.5) findings.push("it stands on neither edge of its trigger");
    el.open = false;
    return findings;
  }, { details, below });
}

// The starters whose widgets stand on no other page: the holdings, and the
// allocation with its tree and its list.
async function starters(page) {
  await open(page, ids.holdings);
  await style(page, "small", "a twin's identifier", ".twin-id:not(.twin-id--portfolio)", {
    fontSize: "12px",
    fontWeight: "400",
    fontFamily: "var(--font-mono)",
    color: "var(--color-text-muted)",
    whiteSpace: "nowrap",
    marginLeft: "2px"
  });
  await resize(page, PHONE);
  await oneLine(page, "a key figure", "#dashboard-wealth-key-figures :is(.widget-figure__value, [data-figure])");
  await blocks(page, "the holdings");
  await fits(page, "the holdings");

  await open(page, ids.allocation);
  await page.click("details:has(.drift-table) > summary");
  const closed = page.locator("[data-role='toggle-positions'][aria-expanded='false']");
  while (await closed.count()) {
    await closed.first().click();
    await settle(page);
  }
  await page.waitForSelector(".drift-table tr.is-position");
  await settle(page);
  await resize(page, NARROW);
  await wraps(page, "a position in the tree", ".drift-table tr.is-position td:first-child", { most: NARROW / 2, least: 1 });
  await resize(page, PHONE);
  await wraps(page, "a position in the tree", ".drift-table tr.is-position td:first-child", { holder: "tr", least: 1 });
  await resize(page, DESKTOP);
  await page.click("[data-role='allocation-mode-flat']");
  await page.waitForSelector("[data-role='flat-positions']");
  await settle(page);
  await row(page, "one_line", "a rebalancing hint", () => {
    const hints = layout.all(".rebalance-hint");
    if (hints.length === 0) return ["none is shown"];
    return hints.flatMap((el) => {
      const [verb, approx] = Array.from(el.children);
      return layout.text(verb).right > layout.text(approx).left + 0.5 ? ["„" + verb.textContent.trim() + "“ runs into the ≈"] : [];
    });
  });
  await resize(page, NARROW);
  await wraps(page, "a position in the list", ".drift-table[data-role='flat-positions'] td:first-child", { most: NARROW / 2, least: 1 });
  await resize(page, PHONE);
  await wraps(page, "a position in the list", ".drift-table[data-role='flat-positions'] td:first-child", { holder: "tr", least: 1 });
  await blocks(page, "the allocation");
  await fits(page, "the allocation");
}

async function accounts(page) {
  await open(page, "/portfolios");
  await page.click("#merge-records-disclosure > summary");
  await forms(page, "the merges");
  await oneLine(page, "a balance's date", ".cash-balance__asof");
  await style(page, "small", "a twin's portfolio", ".twin-id--portfolio", { fontSize: "12px", whiteSpace: "nowrap" });
  await row(page, "small", "a twin's portfolio", () => {
    const tag = layout.one(".twin-id--portfolio");
    return getComputedStyle(tag).fontFamily === getComputedStyle(document.body).fontFamily ? [] : ["it is set in " + getComputedStyle(tag).fontFamily];
  });
  // Where the table's head names the role, the field's own label would name
  // it twice; in the card nothing else does.
  for (const width of [DESKTOP, 1024, 768, 641, PHONE]) {
    await resize(page, width);
    await row(page, "shown", "a role's label", () => {
      const fields = layout.all(".liquidity-role-field");
      const head = layout.one(".accounts-table thead");
      const seen = fields.map((el) => layout.box(el.querySelector(".liquidity-role-field__label")).width > 2);
      if (fields.length === 0) return ["no role is shown"];
      return seen.every((label) => label !== Boolean(head && layout.box(head).width > 2)) ? [] : ["the label is " + (seen[0] ? "shown beside" : "missing without") + " the table's head"];
    });
  }
  await forms(page, "the merges");
  await blocks(page, "the accounts");
  await fits(page, "the accounts");
  // Up to 420 px the title takes a second line instead of an ellipsis.
  for (const [width, lines] of [[480, 1], [PHONE, 2]]) {
    await resize(page, width);
    await row(page, "title", "a title too long for its bar", (lines) => {
      const el = document.querySelector(".topbar-page h1");
      const kept = el.textContent;
      el.textContent = lines === 1 ? "Übersicht über Konten, Depots und Verrechnungskonten ".repeat(3) : "Übersicht der Konten und Depots";
      const [title, bar, s] = [layout.box(el), layout.box(el.parentElement), getComputedStyle(el)];
      const findings = [];
      if (title.right > bar.right + 0.5) findings.push("it runs past its bar");
      if (layout.lines(el) !== lines) findings.push("it stands on " + layout.lines(el) + " line(s)");
      if (lines === 1 && (el.scrollWidth <= el.clientWidth || s.textOverflow !== "ellipsis" || s.overflowX === "visible")) findings.push("it is cut without an ellipsis");
      if (lines === 2 && layout.text(el).right > title.right + 0.5) findings.push("a line of it is cut");
      if (lines === 1 && parseFloat(s.lineHeight) < 1.3 * parseFloat(s.fontSize) - 0.01) findings.push("its line is " + s.lineHeight + " high, under 1.3 of its size, and cuts an umlaut");
      if (s.overflowY !== "visible" || getComputedStyle(el.parentElement).overflowY !== "visible") findings.push("its lines are cut above and below");
      el.textContent = kept;
      return findings;
    }, lines);
  }
}

async function bookings(page) {
  await open(page, "/transactions");
  const hidden = ["#transaction-phone-rows", "#transaction-filter-sheet-toggle"];
  const shown = ["#transaction-table-wrapper", "#transaction-chips", "#transaction-more-filters", ".column-picker-bar"];
  await shows(page, "the history", shown, hidden);
  await forms(page, "the history");
  await oneLine(page, "a booking's day, kind and figures", "#transaction-list td:is(.cell-date, .cell-kind, .num)");
  // The table is no wider than its words need, on every width it is drawn
  // on, and its names break between words. One of a single long word would
  // widen it.
  await page.evaluate(() => {
    for (const cell of layout.all("#transaction-list .cell-name")) if (/\S{30}/.test(cell.textContent)) cell.textContent = "Nordmeer Schifffahrt und Logistik Beteiligungsgesellschaft mbH";
  });
  for (const width of [561, 768, 1024, 1100, DESKTOP]) {
    await resize(page, width);
    await row(page, "width", "the history's table", () => {
      const [table, box] = [layout.one("#transaction-list"), layout.one("#transaction-table-wrapper").clientWidth];
      const taken = layout.box(table).width;
      const kept = table.style.cssText;
      table.style.cssText = "width: min-content !important; min-width: 0 !important";
      const needed = Math.max(box, layout.box(table).width);
      table.style.cssText = kept;
      return taken > needed + 1 ? ["it takes " + taken.toFixed(0) + " px, where " + needed.toFixed(0) + " hold it"] : [];
    });
    await style(page, "names", "a booking's security", "#transaction-list .cell-name", { overflowWrap: "break-word", wordBreak: "normal", hyphens: "auto" });
    await wraps(page, "a booking's security", "#transaction-list tr[data-transaction='" + ids.booking + "'] .cell-name");
  }
  await drawer(page);

  await resize(page, PHONE);
  await shows(page, "the history", hidden, shown);
  await forms(page, "the history");
  await blocks(page, "the history");
  await tracks(page, "a booking's row", "#transaction-phone-rows .phone-row", 3);
  await wraps(page, "a booking's account", "#transaction-phone-rows .phone-row:has(#tx-phone-kebab-" + ids.booking + ") .phone-row__ids");
  await fits(page, "the history", ["#transaction-phone-rows .phone-row"]);

  await page.click("#tx-phone-kebab-" + ids.booking);
  await page.waitForSelector("[role='menu']");
  // Wherever the line ends, the separator goes with the kind behind it.
  await row(page, "one_line", "a menu's caption", () => {
    const [caption, kind] = [layout.one(".row-context-menu__caption"), layout.one(".row-context-menu__kind")];
    const findings = [];
    for (let width = layout.box(caption).width; width > 120 && findings.length === 0; width -= 4) {
      caption.style.width = width + "px";
      if (layout.lines(kind) !== 1) findings.push("the kind stands on " + layout.lines(kind) + " lines of " + width + " px");
    }
    caption.style.width = "";
    return findings;
  });
  await page.click("[role='menu'] [phx-click='ask_delete']");
  await page.waitForSelector("#booking-delete-dialog[open]");
  await settle(page);
  await wraps(page, "a deleted booking's names", ".booking-delete-dialog .hint, .booking-delete__subject .phone-row__ids > span", { holder: ".modal-body", least: 1 });
  await dates(page, "the dialog that deletes");
  await row(page, "width", "the dialog that deletes", () => {
    const el = document.querySelector("#booking-delete-dialog");
    const body = el.querySelector(".modal-body");
    return [el, body].filter((e) => e.scrollWidth > e.clientWidth).map((e) => e.className + " scrolls " + (e.scrollWidth - e.clientWidth) + " px sideways");
  });
  await page.click("#booking-delete-confirm");
  await page.waitForSelector("#booking-delete-dialog", { state: "detached" });
  await page.waitForSelector("#transactions-result .data-note");
  await settle(page);
  for (const [width, least] of [[PHONE, 16], [DESKTOP, 28]]) {
    await resize(page, width);
    await gutter(page, "a page's result", "#transactions-result", least);
    await row(page, "gutters", "a page's result", () => {
      const el = document.querySelector("#transactions-result");
      const gap = layout.box(el.querySelector(".data-note")).top - layout.box(el).top;
      return Math.abs(gap - 12) > 1 ? ["it stands " + gap.toFixed(1) + " px under what is above it"] : [];
    });
  }
}

// The booking drawer: beside the history and in view while it scrolls on a
// desktop, a sheet at the window's foot on a phone, its buttons in view.
async function drawer(page) {
  const book = async () => {
    await page.click("#open-booking");
    await page.waitForSelector("dialog.booking-drawer .form-grid");
    await settle(page);
  };
  const cancel = async () => {
    await page.click("#booking-cancel");
    await page.waitForSelector("dialog.booking-drawer", { state: "detached" });
  };
  await book();
  await row(page, "drawer", "the drawer", async () => {
    const [el, history, bar] = ["dialog.booking-drawer", "#transaction-table-wrapper", ".topbar"].map((s) => layout.one(s));
    const findings = [];
    if (layout.box(el).left < layout.box(history).right) findings.push("it stands over the history");
    window.scrollTo(0, 900);
    await new Promise((done) => requestAnimationFrame(done));
    const gap = layout.box(el).top - layout.box(bar).bottom;
    if (gap < 0 || gap > 24) findings.push("after a scroll it stands " + gap.toFixed(0) + " px under the top bar");
    window.scrollTo(0, 0);
    return findings;
  });
  await cancel();
  await resize(page, PHONE, 500);
  await book();
  await page.selectOption("dialog.booking-drawer [name='transaction[type]']", "fee");
  await settle(page);
  await row(page, "drawer", "the sheet", () => {
    window.scrollTo(0, 600);
    const el = layout.one("dialog.booking-drawer");
    const foot = el.querySelector(".booking-drawer__foot");
    const findings = [];
    const a = layout.box(el);
    if (Math.abs(a.bottom - window.innerHeight) > 1 || a.left > 0.5 || Math.abs(a.right - window.innerWidth) > 0.5) findings.push("it is no sheet at the window's foot");
    if (layout.box(layout.one("#transaction-phone-rows")).width < 0.8 * window.innerWidth) findings.push("it keeps a column of its own beside the history");
    el.scrollTop = 0;
    if (el.scrollHeight - el.clientHeight < 40) findings.push("its form does not scroll");
    if (Math.abs(layout.box(foot).bottom - a.bottom) > 1) findings.push("its buttons stand " + (a.bottom - layout.box(foot).bottom).toFixed(1) + " px over its edge");
    const ground = getComputedStyle(foot).backgroundColor;
    if (ground === "rgba(0, 0, 0, 0)" || ground !== getComputedStyle(el).backgroundColor) findings.push("its buttons stand on " + ground);
    return findings;
  });
  await row(page, "drawer", "a lone amount", () => {
    const grid = layout.one("dialog.booking-drawer .form-grid");
    const labels = layout.all(":scope > label", grid);
    const last = labels[labels.length - 1];
    const findings = labels.length === 5 ? [] : ["the kind has " + labels.length + " fields"];
    if (Math.abs(layout.box(last).width - layout.box(grid).width) > 1) findings.push("it takes " + layout.box(last).width.toFixed(0) + " of " + layout.box(grid).width.toFixed(0) + " px");
    return findings;
  });
  await cancel();
}

async function classification(page) {
  await open(page, "/classifications/" + ids.tree);
  await page.click("[phx-click='edit_category'][phx-value-id='" + ids.category + "']");
  await page.waitForSelector(".cat-edit-form select");
  await settle(page);
  const inside = ".classifications-detail > :not(.workspace-section):not(dialog)";
  for (const [width, side, above] of [[DESKTOP, 28, 28], [PHONE, 16, 18]]) {
    await resize(page, width);
    await gutter(page, "a classification's parts", inside, side);
    await row(page, "gutters", "a classification's first and last block", (above) => {
      const last = Array.from(document.querySelectorAll(".classifications-detail > :not(dialog)")).pop();
      const gaps = [getComputedStyle(document.querySelector(".classifications-detail > .detail-head")).marginTop, getComputedStyle(last).marginBottom].map(parseFloat);
      return gaps.every((gap) => Math.abs(gap - above) <= 1) ? [] : ["they keep " + gaps.join(" and ") + " px, not " + above];
    }, above);
    await row(page, "placed", "a category's parent", () => {
      const el = layout.one(".cat-edit-form select[name='category[parent_id]']");
      const width = layout.box(el).width;
      return width > 256.5 ? ["its field is " + width.toFixed(0) + " px wide"] : [];
    });
  }
  // The page's own width decides: beside the open menu a window of 920 px
  // leaves the tree under 720.
  for (const [width, lines] of [[DESKTOP, 1], [920, 2], [700, 2], [PHONE, 2]]) {
    await resize(page, width);
    await row(page, "category", "a category's row", (lines) => {
      const findings = [];
      for (const el of layout.all(".cat-summary")) {
        const part = (name) => layout.one("." + name, el);
        const at = (name) => part(name) && layout.box(part(name));
        const said = "„" + part("cat-name__text").textContent.trim() + "“";
        const two = at("cat-value").top >= at("cat-name").bottom - 1;
        if (two !== (lines === 2)) findings.push(said + " lies on " + (two ? 2 : 1) + " line(s)");
        if (lines === 2 && layout.text(part("cat-name__text")).right > layout.box(part("cat-name")).right + 0.5) findings.push(said + " is cut");
        if (layout.lines(part("cat-name__text")) > 1 && at("cat-without-holdings") && at("cat-without-holdings").top < at("cat-name__text").bottom - 1) findings.push(said + " wraps beside its count");
        if (at("cat-actions") && at("cat-actions").top > at("cat-name").bottom) findings.push(said + ": its actions leave the first line");
        if (at("cat-swatch") && Math.abs(at("cat-swatch").width - at("cat-swatch").height) > 0.5) findings.push(said + ": its colour is squeezed to " + at("cat-swatch").width.toFixed(1) + " px");
        if (lines === 2 && (part("cat-positions") || part("cat-invested"))) findings.push(said + " keeps its positions and cost");
      }
      return findings;
    }, lines);
    await row(page, "category", "a category's figures", () => {
      const [, value, , result] = document.querySelectorAll(".tree-head__num");
      return [["cat-value", value], ["cat-result", result]].flatMap(([name, head]) => {
        const off = layout.text(layout.one("." + name)).right - layout.text(head).right;
        return Math.abs(off) > 2 ? [name + " ends " + off.toFixed(1) + " px from its head „" + head.textContent.trim() + "“"] : [];
      });
    });
  }
  await blocks(page, "a classification");
  await fits(page, "a classification");
}

async function risk(page) {
  await open(page, "/risk");
  await page.click("details:has(#crash-windows-table-wrapper) > summary");
  await forms(page, "the crash windows");
  await resize(page, PHONE);
  await forms(page, "the crash windows");
  await blocks(page, "the risk page");
  await style(page, "small", "a risk card's figure", ".stat--compact strong", { fontSize: "22px" });
  await fits(page, "the risk page");
}

// The pages of this walk that are measured for their lists and their edges
// alone, the cash flow and the last three without one of a phone's own (the
// predictions are one list at every width, which figure_parts.js measures);
// before them the one that has every part one rule draws for all.
async function others(page) {
  await open(page, "/dashboards/" + ids.every_part);
  await alike(page, "a page that has them all", true);
  for (const [path, label, listed = true] of [
    ["/dashboards/" + ids.cashflow, "the cash flow", false],
    ["/news", "the news"],
    ["/news?tab=feeds", "the feeds"],
    ["/news?tab=sources", "the sources"],
    ["/journal", "the journal"],
    ["/predictions", "the predictions", false],
    ["/tax", "the taxes", false],
    ["/", "the overview", false]
  ]) {
    await open(page, path);
    if (listed) await forms(page, label);
    await resize(page, PHONE);
    if (listed) await forms(page, label);
    await blocks(page, label);
    await fits(page, label);
    if (label !== "the news") continue;
    await tabRow(page, "the news' tabs", ".area-tabs", false);
    await tabRow(page, "the news' tabs", ".area-tabs", true, 320);
  }
}

// A table that scrolls holds the hidden words of its own head, which would
// widen the page otherwise.
async function snapshots(page) {
  await open(page, "/snapshots");
  await row(page, "placed", "the comparison's legend", () => {
    const tops = Array.from(document.querySelectorAll("[data-role='comparison-legend'] > li"), (el) => Math.round(el.getBoundingClientRect().top));
    return tops.length === 2 && tops[0] === tops[1] ? [] : ["its entries stand at " + (tops.join(" and ") || "no") + " px"];
  });
  await resize(page, PHONE);
  await row(page, "width", "a table's hidden words", () => {
    const words = Array.from(document.querySelectorAll(".data-table-wrapper :is(.visually-hidden, .sr-only)")).filter((el) => getComputedStyle(el).position === "absolute");
    if (words.length === 0) return ["there are none"];
    return words.filter((el) => !el.closest(".data-table-wrapper").contains(el.offsetParent) && el.offsetParent !== el.closest(".data-table-wrapper")).map((el) => "„" + el.textContent.trim() + "“ hangs on the page");
  });
  await blocks(page, "the snapshots");
  await fits(page, "the snapshots");
}

async function imports(page) {
  await open(page, "/imports");
  for (const width of [DESKTOP, PHONE]) {
    await resize(page, width);
    await row(page, "placed", "the import's button", () => {
      const [el, zone] = [layout.box(layout.one(".import-drop-zone > .button-primary")), layout.box(layout.one(".import-drop-zone"))];
      const off = (el.left + el.right - zone.left - zone.right) / 2;
      return Math.abs(off) > 1 ? ["it stands " + off.toFixed(1) + " px off the middle"] : [];
    });
  }
  await blocks(page, "the import");
  await page.setInputFiles("#pp-import-form input[type=file]", { name: "export.csv", mimeType: "text/csv", buffer: Buffer.from(statement) });
  await page.waitForSelector("#import-correction");
  await settle(page);
  await forms(page, "a correction");
  await blocks(page, "a preview");
  // A label no soft hyphen helps, as any language may bring one.
  await page.$$eval(".import-stat-card .label", (els) => els.forEach((el) => (el.textContent = "Verrechnungskontenzusammenfassung")));
  await wraps(page, "a summary card's label", ".import-stat-card .label", { holder: ".import-stat-card" });
  await resize(page, DESKTOP);
  await forms(page, "a correction");
}

// The first steps, which a dashboard shows until a booking is stored: what
// stands under the counts keeps the page's gutter, and its links say by more
// than their colour that they are links.
async function firstSteps(page) {
  const line = "[data-role='without-bookings']";
  await arrive(page, "/");
  await gutter(page, "the first steps' line", line, 28);
  await resize(page, PHONE);
  await blocks(page, "the first steps");
  await style(page, "small", "a link of the first steps", line + " a", { textDecorationLine: "underline" });
}

// The language's two links, on the desktop and on the phone.
async function language(page) {
  for (const width of [DESKTOP, PHONE]) {
    await resize(page, width);
    await row(page, "small", "a language's link", () => {
      const sizes = Array.from(document.querySelectorAll(".locale-link")).map((el) => parseFloat(getComputedStyle(el).fontSize));
      return sizes.length > 0 && sizes.every((size) => size >= 11) ? [] : ["it is " + sizes.join(" and ") + " px"];
    });
  }
}

if (beforeSeed) survey([firstSteps], []);
else survey([read, others, securities, security, starters, accounts, classification, risk, snapshots, imports], [language, bookings, everyList, everyPage]);
