// The cash-flow sections of a dashboard in a real Chromium, driven by
// test/browser/dashboard_cashflow_test.exs, which boots the endpoint, seeds
// fifteen synthetic years with amounts of seven digits and a security whose
// name is one long word, and passes the base URL, the dashboard's path and the
// language cookies as JSON in the only argument. LiveViewTest lays nothing
// out, so what stands in a section and what leaves it is measured here.
//
// The dashboard is opened in German at 1200, 834 and, under a finger, 393 px,
// in Inter and in DejaVu Sans (fonts.js), then with the amounts hidden. Findings are filed by case:
//   - figures: a word or a figure of a section that stands past the section;
//   - years: two names under a plot without a gap between them;
//   - more: „Alle … anzeigen“ against its table.
"use strict";

const { launchChromium } = require("./launch");
const { follow, leave, settle } = require("./settle");
const { eachFont } = require("./fonts");
const { walk } = require("./walk");

const args = JSON.parse(process.argv[2]);
const found = { figures: [], years: [], more: [] };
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
    const more = [...section.querySelectorAll("[data-role='cashflow-show-all']")].map(
      (button) => button.getBoundingClientRect().top - button.previousElementSibling.getBoundingClientRect().bottom
    );
    return { title: section.querySelector("h2, h3").textContent.trim(), leaves: leaves.length, past: [...new Set(past)], gaps, more };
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
    for (const [title, gap] of gaps) if (gap < 4) report(title + ": two years " + gap.toFixed(1) + " px apart");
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
      await eachFont(page, (font) => measure(page, width + " px in " + font.name));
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
