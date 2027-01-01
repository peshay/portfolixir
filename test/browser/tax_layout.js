// The Tax page in a real Chromium, driven by test/browser/tax_layout_test.exs,
// which boots the endpoint, seeds two allowance orders and passes the base URL
// as JSON in the only argument.
//
// The page is loaded once, in German, whose headings are the longer ones, on a
// phone, and measured in Inter and in the fallback font (fonts.js). Prints one
// JSON object on stdout: per question what breaks it, [] each when all hold;
// the exit status is 0 either way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { token } = require("./walk");

const args = JSON.parse(process.argv[2]);
const PHONE = 375;

// Gives the page what the questions share: whether an element is drawn, its
// words' boxes (without the words only a screen reader is given), and how many
// lines they stand on (boxes on one line share its middle).
function readers() {
  window.drawn = (el) => el !== null && el.getClientRects().length > 0;
  window.words = (el) => {
    const boxes = [];
    const texts = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
    while (texts.nextNode()) {
      const text = texts.currentNode;
      if (text.data.trim() === "" || text.parentElement.closest(".visually-hidden")) continue;
      const range = document.createRange();
      range.setStart(text, text.data.search(/\S/));
      range.setEnd(text, text.data.trimEnd().length);
      boxes.push(...range.getClientRects());
    }
    return boxes;
  };
  window.lines = (el) => {
    let [count, bottom] = [0, -Infinity];
    for (const r of words(el).sort((a, b) => a.top - b.top)) {
      if ((r.top + r.bottom) / 2 < bottom) continue;
      count += 1;
      bottom = r.bottom;
    }
    return count;
  };
  window.color = (el) => getComputedStyle(el).color;
  window.label = (el) => el.textContent.trim().replace(/\s+/g, " ");
}

// What of `selectors` (each with the token its colour is) is drawn in another
// colour, or not at all.
async function colours(page, where, selectors) {
  const errors = [];
  for (const [selector, name] of Object.entries(selectors)) {
    const wanted = await token(page, name);
    const found = await page.$$eval(selector, (els) => els.filter(drawn).map((el) => [label(el), color(el)]));
    if (found.length === 0) errors.push(where + ": no " + selector + " is drawn");
    for (const [words, got] of found) if (got !== wanted) errors.push(where + ": „" + words + "“ is " + got + ", not " + name);
  }
  return errors;
}

// --- The allowance orders (security review 2026-10-12, K12) ----------------

async function tax(page) {
  await visit(page, args.base_url + "/tax?holder=Owner&year=2025&locale=de");
  await settle(page);
  await page.click("[data-role='orders'] > summary");
  const errors = await colours(page, "an agent's mark", { "[data-role='tax-author']": "--color-text-muted" });
  await eachFont(page, async (font) => {
    const m = await page.evaluate(() => {
      const mark = document.querySelector(".tax-orders li [data-role='tax-author']");
      const bank = mark.parentElement;
      return { lines: lines(bank), alike: color(bank) === color(mark), text: label(bank) };
    });
    const at = "„" + m.text + "“ in " + font.name + ": ";
    if (m.lines !== 1) errors.push(at + "the mark is not on its bank's line");
    if (m.alike) errors.push(at + "the mark has the bank's colour");
  });
  return errors;
}

(async () => {
  const browser = await launchChromium();
  const broken = {};
  try {
    const page = await browser.newPage({ viewport: { width: PHONE, height: 900 } });
    await page.addInitScript(readers);
    broken.tax = await tax(page).catch((error) => [String(error && error.message)]);
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(broken) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
