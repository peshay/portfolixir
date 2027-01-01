// The cash-flow sections of a dashboard in a real Chromium, driven by
// test/browser/dashboard_cashflow_test.exs, which boots the endpoint, seeds
// fifteen synthetic years with amounts of seven digits and a security whose
// name is one long word, and passes the base URL, the dashboard's path and the
// language cookies as JSON in the only argument. LiveViewTest lays nothing
// out, so what stands in a section and what leaves it is measured here.
//
// The dashboard is opened in German at 1200, 834 and, under a finger, 393 px,
// in Inter and in DejaVu Sans (fonts.js), then with a year of each section
// open and then with the amounts hidden.
// Findings are filed by case:
//   - figures: a word or a figure of a section that stands past the section;
//   - years: two names under a plot without a gap between them, or one that
//     does not stand under its bar;
//   - more: „Alle … anzeigen“ against its table;
//   - trades: a closed trade's figure, its line and its colour.
"use strict";

const { launchChromium } = require("./launch");
const { follow, leave, settle } = require("./settle");
const { eachFont } = require("./fonts");
const { token, walk } = require("./walk");

const args = JSON.parse(process.argv[2]);
const found = { figures: [], years: [], more: [], trades: [] };
const { context, open, step } = walk(args, found);

// Of each section its name and the words that end right of its text, each
// once with how far; of its plots the gaps between the years' names.
function readSections() {
  // The boxes of the words an element holds itself, not of its parts' words.
  const words = (el) =>
    [...el.childNodes]
      .filter((node) => node.nodeType === Node.TEXT_NODE && node.data.trim())
      .flatMap((node) => {
        const range = document.createRange();
        range.selectNodeContents(node);
        return [...range.getClientRects()].filter((r) => r.width > 1 && r.height > 1);
      });
  // What only a screen reader gets stands in a box of 1 px; a year's name
  // stands on the middle of its bar and may reach past the plot's edge.
  const unseen = (el, section) => el !== section && (el.getBoundingClientRect().width <= 1.5 || unseen(el.parentElement, section));
  return [...document.querySelectorAll(".widget--cashflow")].map((section) => {
    const style = getComputedStyle(section);
    const end = section.getBoundingClientRect().right - parseFloat(style.paddingRight) - parseFloat(style.borderRightWidth);
    const leaves = [...section.querySelectorAll("th, td, li, button, a, span, strong, p, h3")].filter(
      (el) => el.checkVisibility() && !el.closest(".chart-plot__slot") && !unseen(el, section) && words(el).length > 0
    );
    const past = leaves.flatMap((el) => {
      const by = Math.max(...words(el).map((r) => r.right)) - end;
      return by > 0.5 ? ["„" + el.textContent.trim().replace(/\s+/g, " ").slice(0, 24) + "“ by " + by.toFixed(0) + " px"] : [];
    });
    const gaps = [...section.querySelectorAll(".years-plot")].flatMap((plot) => {
      const names = [...plot.querySelectorAll(".chart-plot__slot")].map((el) => words(el)[0]).sort((a, b) => a.left - b.left);
      return names.slice(1).map((name, at) => name.left - names[at].right);
    });
    // How far a year's or a month's name stands off the middle of its bar: a
    // year's bar knows its year, a month's its number.
    const off = [...section.querySelectorAll(".years-plot")].flatMap((plot) =>
      [...plot.querySelectorAll(".chart-plot__slot")].flatMap((slot, index) => {
        const name = slot.textContent.trim();
        const bar = plot.querySelector("rect[data-at='" + (/^\d{4}$/.test(name) ? name : index + 1) + "']");
        if (!bar) return [];
        const box = bar.getBoundingClientRect();
        const shown = slot.getBoundingClientRect();
        return [Math.abs((shown.left + shown.right - box.left - box.right) / 2)];
      })
    );
    const more = [...section.querySelectorAll("[data-role='cashflow-show-all']")].map(
      (button) => button.getBoundingClientRect().top - button.previousElementSibling.getBoundingClientRect().bottom
    );
    return { title: section.querySelector("h2, h3").textContent.trim(), leaves: leaves.length, past: [...new Set(past)], gaps, off, more };
  });
}

// The closed trades: whether they stand as a table or as rows, the figures
// that break over two lines, the results that do not stand at the row's end
// beside their name (under one that takes the whole row), and of each sign
// the colours it is drawn in.
function readTrades() {
  const table = document.querySelector("#dashboard-realized-gains .trade-list");
  const boxes = (el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    return [...range.getClientRects()].filter((r) => r.width > 1 && r.height > 1);
  };
  const said = (el) => el.textContent.trim().replace(/\s+/g, " ").slice(0, 40);
  const head = table.querySelector("thead").getBoundingClientRect().height > 2;
  const results = [...table.querySelectorAll("td[data-lead]")];
  const broken = [...table.querySelectorAll("td.num:not([data-lead])")].filter((el) => {
    const lines = boxes(el).sort((a, b) => a.top - b.top);
    return lines.some((r, at) => at > 0 && r.top >= lines[at - 1].bottom - 1);
  });
  const astray = results.filter((el) => {
    const row = el.closest("tr");
    const name = boxes(row.querySelector("th a"));
    const figure = boxes(el);
    const right = (rects) => Math.max(...rects.map((r) => r.right));
    const edge = Math.max(...results.map((other) => right(boxes(other))));
    const beside = figure[0].top < name[0].bottom && figure[0].left > right(name);
    const under = right(name) > figure[0].left && figure[0].top > name[name.length - 1].bottom - 1;
    return Math.abs(right(figure) - edge) > 1 || !(beside || under);
  });
  const drawn = (selector) => [...new Set([...table.querySelectorAll(selector)].map((el) => getComputedStyle(el).color))];
  return {
    head,
    rows: results.length,
    broken: broken.map(said),
    astray: astray.map((el) => said(el.closest("tr"))),
    colors: { "is-positive": drawn("td.is-positive"), "is-negative": drawn("td.is-negative"), "matrix-zero": drawn("td:not([data-none]) .matrix-zero, tbody .matrix-zero") }
  };
}

const COLORS = { "is-positive": "--color-positive", "is-negative": "--color-danger", "matrix-zero": "--color-text-muted" };

async function trades(page, width, label) {
  const m = await page.evaluate(readTrades);
  await step("trades", label, async (report) => {
    if (m.head !== (width === 1200)) report(m.head ? "they stand as a table" : "they stand as rows");
    if (m.rows !== 10) report(m.rows + " trades are shown, not 10");
    for (const figure of m.broken.slice(0, 4)) report("„" + figure + "“ breaks over two lines");
    for (const row of m.astray.slice(0, 4)) report("the result is not at the row's end beside the name: " + row);
    for (const [sign, name] of Object.entries(COLORS)) {
      const wanted = await token(page, name);
      if (m.colors[sign].join() !== wanted) report(sign + " is drawn " + (m.colors[sign].join(" and ") || "nowhere") + ", not " + name);
    }
  });
}

async function measure(page, label) {
  const sections = await page.evaluate(readSections);
  await step("figures", label, async (report) => {
    if (sections.length !== args.sections) report(sections.length + " sections, not " + args.sections);
    for (const { title, leaves, past } of sections) {
      if (leaves < 20) report(title + " holds " + leaves + " words only");
      for (const word of past.slice(0, 4)) report(title + ": " + word);
    }
  });
  await step("years", label, async (report) => {
    const gaps = sections.flatMap(({ title, gaps }) => gaps.map((gap) => [title, gap]));
    if (gaps.length === 0) report("no plot names two years");
    for (const [title, gap] of gaps) if (gap < 4) report(title + ": two names " + gap.toFixed(1) + " px apart");
    const off = sections.flatMap(({ title, off }) => off.map((by) => [title, by]));
    if (off.length === 0) report("no name stands under a bar");
    for (const [title, by] of off) if (by > 12) report(title + ": a name stands " + by.toFixed(1) + " px off its bar");
  });
  await step("more", label, async (report) => {
    const lists = sections.flatMap(({ title, more }) => more.map((gap) => [title, gap]));
    if (lists.length !== 2) report(lists.length + " lists are cut, not 2");
    for (const [title, gap] of lists) if (gap < 11.5) report(title + ": " + gap.toFixed(0) + " px under its table");
  });
}

(async () => {
  const browser = await launchChromium();
  try {
    for (const width of [1200, 834, 393]) {
      const ctx = await context(browser, width, "de");
      const page = await ctx.newPage();
      await open(page, args.path);
      await eachFont(page, async (font) => {
        await measure(page, width + " px in " + font.name);
        await trades(page, width, width + " px in " + font.name);
      });
      const toggles = page.locator(".widget--cashflow tbody:first-of-type .years-table__toggle[aria-expanded='false']");
      for (let left = await toggles.count(); left > 0; left -= 1) {
        await toggles.first().click();
        await settle(page);
      }
      const opened = await page.locator(".years-table__months").count();
      if (opened !== 4) found.years.push(width + " px: " + opened + " sections have a year open, not 4");
      await eachFont(page, (font) => measure(page, width + " px in " + font.name + ", a year open"));
      await follow(page, () => page.click(".privacy-toggle"));
      await page.waitForSelector(".phx-connected .widget--cashflow .pf-mask");
      await settle(page);
      await eachFont(page, (font) => measure(page, width + " px in " + font.name + ", hidden"));
      await leave(ctx);
    }
    process.stdout.write(JSON.stringify(found) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
