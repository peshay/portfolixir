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
//   - cents: which amounts of the years are drawn to the cent;
//   - trades: a closed trade's figure, its line and its colour.
"use strict";

const { launchChromium } = require("./launch");
const { follow, leave, settle } = require("./settle");
const { eachFont } = require("./fonts");
const { token, walk } = require("./walk");

const args = JSON.parse(process.argv[2]);
const found = { figures: [], years: [], more: [], cents: [], trades: [] };
const { context, open, step } = walk(args, found);

// Of each section its name and the words that end right of its text, each
// once with how far; of its plots the gaps between the years' names.
function readSections() {
  // The boxes of the words an element holds itself, not of its parts' words; of
  // a name that ends in an ellipsis the box that cuts it.
  const words = (el) => getComputedStyle(el).textOverflow === "ellipsis" ? [el.getBoundingClientRect()] :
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

// The closed trades: whether they stand as a table, how many figures each
// draws, those that break over two lines, the gains that do not stand on one
// edge beside their name, and of each sign the colours it is drawn in.
function readTrades() {
  const list = document.querySelector("#dashboard-realized-gains .entries");
  const shown = (el) => el.getClientRects().length > 0;
  const boxes = (el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    return [...range.getClientRects()].filter((r) => r.width > 1 && r.height > 1);
  };
  const said = (el) => el.textContent.trim().replace(/\s+/g, " ").slice(0, 40);
  const figures = [...list.querySelectorAll("tbody td.num")].filter(shown);
  const broken = figures.filter((el) => {
    const lines = boxes(el).sort((a, b) => a.top - b.top);
    return lines.some((r, at) => at > 0 && r.top >= lines[at - 1].bottom - 1);
  });
  const gains = figures.filter((el) => el.hasAttribute("data-lead"));
  const edge = Math.max(...gains.map((el) => el.getBoundingClientRect().right));
  const astray = gains.filter((el) => {
    const gain = el.getBoundingClientRect();
    const name = [...el.closest("tr").querySelectorAll(".entries__name")].find(shown).getBoundingClientRect();
    return Math.abs(gain.right - edge) > 1 || name.right > gain.left || gain.top >= name.bottom || gain.bottom <= name.top;
  });
  const drawn = (selector) => [...new Set([...list.querySelectorAll(selector)].map((el) => getComputedStyle(el).color))];
  return {
    table: shown(list.querySelector("thead")),
    figures: figures.length / gains.length,
    rows: gains.length,
    broken: broken.map(said),
    astray: astray.map((el) => said(el.closest("tr"))),
    colors: { "is-positive": drawn("td.is-positive"), "is-negative": drawn("td.is-negative"), "matrix-zero": drawn(".matrix-zero") }
  };
}

// The years' tables: of each whether it holds an amount of a million, and of the
// amounts drawn in its open year and its months, and of those in its other
// years, how many have their cents and how many do not.
function readYears() {
  return [...document.querySelectorAll(".years-table")].map((table) => {
    const count = (rows) => {
      const amounts = [...table.querySelectorAll(rows)].filter((el) => el.checkVisibility());
      const exact = amounts.filter((el) => el.querySelector(".whole-amount__exact")?.getBoundingClientRect().width > 2);
      const whole = amounts.filter((el) => el.querySelector(".whole-amount__brief")?.checkVisibility());
      return { exact: exact.length, whole: whole.length, all: amounts.length };
    };
    return {
      title: table.closest(".widget--cashflow").querySelector("h2, h3").textContent.trim(),
      long: table.hasAttribute("data-long"),
      open: count("tr:is(.is-open, [data-month]) .whole-amount"),
      closed: count("tr[data-year]:not(.is-open) .whole-amount")
    };
  });
}

async function cents(page, width, label) {
  const tables = await page.evaluate(readYears);
  await step("cents", label, async (report) => {
    if (tables.filter(({ long }) => long).length !== 1) report("not one table holds a million");
    for (const { title, long, open, closed } of tables) {
      const drawn = long && width === 393 ? { exact: 0, whole: open.all } : { exact: open.all, whole: 0 };
      if (open.all === 0 || open.exact !== drawn.exact || open.whole !== drawn.whole) report(title + ", open: " + JSON.stringify(open));
      if (closed.all === 0 || closed.exact !== 0 || closed.whole !== closed.all) report(title + ", closed: " + JSON.stringify(closed));
    }
  });
}

const COLORS = { "is-positive": "--color-positive", "is-negative": "--color-danger", "matrix-zero": "--color-text-muted" };

async function trades(page, width, label) {
  const m = await page.evaluate(readTrades);
  await step("trades", label, async (report) => {
    if (m.table !== width > 393) report(m.table ? "they stand as a table" : "they stand as names with a figure");
    if (m.figures !== (width > 393 ? 5 : 1)) report(m.figures + " figures a trade");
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
      await cents(page, width, width + " px");
      await eachFont(page, (font) => measure(page, width + " px in " + font.name + ", a year open"));
      await follow(page, () => page.click(".privacy-toggle"));
      await page.waitForSelector(".phx-connected .widget--cashflow .pf-mask:visible");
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
