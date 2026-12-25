// Cash flow and Tax in a real Chromium, driven by
// test/browser/cashflow_tax_layout_test.exs, which boots the endpoint, seeds
// ten years of income, four closed trades and two allowance orders, and
// passes the base URL as JSON in the only argument.
//
// Each page is loaded once, in German, whose headings are the longer ones;
// the window's width changes under it. Every width is measured in Inter and
// in the fallback font (fonts.js). Prints one JSON object on stdout: per
// question what breaks it, [] each when all hold; the exit status is 0 either
// way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, follow, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { token } = require("./walk");

const args = JSON.parse(process.argv[2]);
const [LAPTOP, PHONE] = [1280, 375];

// Gives the page what the questions share: whether an element is drawn, its
// words' boxes (without the words only a screen reader is given), and how many
// lines they stand on (boxes on one line share its middle, so a figure's small
// currency counts with its figure).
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

// The window at another width, once the sidebar has slid to its place there.
async function width(page, width) {
  await page.setViewportSize({ width, height: 900 });
  await page.evaluate(async () => {
    await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
    const sliding = document.getAnimations().filter((a) => a instanceof CSSTransition);
    await Promise.all(sliding.map((a) => a.finished.catch(() => {})));
  });
}

const pageIsWider = (page) => page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);

// --- The income charts (issue 560) -----------------------------------------

// The chart `id`: how far it reaches past its frame, whether the operator can
// scroll that, the first and the last label if no scrolling brings them into
// the frame, the labels that do not stand under their bar, and the frame's
// line and corners.
function chart(page, id) {
  return page.evaluate((id) => {
    const frame = document.getElementById(id);
    const labels = [...frame.querySelectorAll(".income-bar-label")];
    const plot = frame.querySelector("svg.income-bars").getBoundingClientRect();
    const slot = plot.width / labels.length;
    const cut = (el) => {
      const [box, edge] = [el.getBoundingClientRect(), frame.getBoundingClientRect()];
      return box.left < edge.left - 0.5 || box.right > edge.right + 0.5;
    };
    const off = labels
      .filter((el, index) => {
        const box = el.getBoundingClientRect();
        return Math.abs((box.left + box.right) / 2 - plot.left - slot * (index + 0.5)) > slot / 2;
      })
      .map(label);
    const [first, last] = [labels[0], labels[labels.length - 1]];
    frame.scrollLeft = 0;
    const unreached = cut(first) ? [label(first)] : [];
    frame.scrollLeft = frame.scrollWidth;
    if (cut(last)) unreached.push(label(last));
    frame.scrollLeft = 0;
    const style = getComputedStyle(frame);
    const line = [style.borderTopStyle, style.borderTopWidth, style.borderTopColor].join(" ");
    return {
      past: frame.scrollWidth - frame.clientWidth,
      byHand: ["auto", "scroll"].includes(style.overflowX),
      unreached,
      off,
      line,
      round: parseFloat(style.borderTopLeftRadius) > 0
    };
  }, id);
}

async function charts(page) {
  const errors = [];
  const line = "solid 1px " + (await token(page, "--color-border"));
  // Ten years do not fit a phone; twelve months' names may.
  const read = (id, where, scrolls = null) =>
    eachFont(page, async (font) => {
      const [m, wider] = [await chart(page, id), await pageIsWider(page)];
      const at = where + " in " + font.name + ": ";
      if (scrolls !== null && m.past > 0 !== scrolls) errors.push(at + "the chart is " + m.past + " px wider than its frame");
      if (!m.byHand) errors.push(at + "the frame cannot be scrolled by hand");
      if (m.unreached.length > 0) errors.push(at + "out of reach: " + m.unreached.join(" | "));
      if (m.off.length > 0) errors.push(at + "not under its bar: " + m.off.join(" | "));
      if (m.line !== line || !m.round) errors.push(at + "the frame is drawn " + m.line + (m.round ? "" : ", its corners square"));
      if (wider > 0) errors.push(at + "the page is " + wider + " px wider than the window");
    });

  await width(page, LAPTOP);
  await read("income-chart", "the years on a laptop", false);
  await width(page, PHONE);
  await read("income-chart", "the years on a phone", true);
  await page.click("#income-chart button[data-year='2025']");
  await page.waitForSelector("#income-month-chart");
  await read("income-month-chart", "a year's months on a phone");
  return errors;
}

// --- The trades (issue 984) ------------------------------------------------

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

async function trades(page) {
  const errors = [];
  await follow(page, () => page.click("[data-role='cashflow-facets'] a[href*='tab=realized']"));
  await page.waitForSelector("#realized-trades-table", { state: "attached" });
  await settle(page);

  await width(page, LAPTOP);
  await eachFont(page, async (font) => {
    const m = await page.evaluate(() => {
      const table = document.querySelector("#realized-trades-table");
      const frame = table.closest(".data-table-wrapper");
      const figures = [...table.querySelectorAll("th.num, td.num")];
      return {
        rows: drawn(document.querySelector("#realized-trades-phone-rows")),
        past: frame.scrollWidth - frame.clientWidth,
        broken: figures.filter((el) => lines(el) > 1).map(label),
        wrapped: [...table.querySelectorAll("[data-role='trade-name']")].filter((el) => lines(el) > 1).length
      };
    });
    const at = "on a laptop in " + font.name + ": ";
    if (m.rows) errors.push(at + "the phone's rows stand beside the table");
    if (m.past > 0) errors.push(at + "the table reaches " + m.past + " px past its frame");
    if (m.broken.length > 0) errors.push(at + "broken over two lines: " + m.broken.join(" | "));
    if (m.wrapped === 0) errors.push(at + "no name wraps, so nothing is shown to make room");
  });
  errors.push(
    ...(await colours(page, "on a laptop", {
      "#realized-trades-table td.is-positive": "--color-positive",
      "#realized-trades-table td.is-negative": "--color-danger",
      "#realized-trades-table .trade-pa--na": "--color-text-muted",
      "#realized-trades > .summary-basis": "--color-text-muted"
    }))
  );
  const size = await page.$eval("#realized-trades > .summary-basis", (el) => getComputedStyle(el).fontSize);
  if (size !== "12px") errors.push("the basis line is " + size + " high");

  await width(page, PHONE);
  await eachFont(page, async (font) => {
    const m = await page.evaluate(() => {
      const rows = [...document.querySelectorAll("#realized-trades-phone-rows .phone-row")].filter(drawn);
      return {
        table: drawn(document.querySelector("#realized-trades-table")),
        rows: rows.length,
        astray: rows
          .filter((row) => {
            const [body, figures] = [...row.children].map(words);
            const side = (boxes, edge) => Math.max(...boxes.map((r) => r[edge]));
            const start = Math.min(...figures.map((r) => r.left));
            const off = row.getBoundingClientRect().right - side(figures, "right");
            return Math.abs(off) > 1 || side(body, "right") > start || figures[0].top > body[0].bottom;
          })
          .map(label)
      };
    });
    const wider = await pageIsWider(page);
    const at = "on a phone in " + font.name + ": ";
    if (m.table) errors.push(at + "the table does not give way to the rows");
    if (m.rows !== 4) errors.push(at + m.rows + " of 4 rows are drawn");
    if (m.astray.length > 0) errors.push(at + "the figures are not at the row's end beside the name: " + m.astray.join(" | "));
    if (wider > 0) errors.push(at + "the page is " + wider + " px wider than the window");
  });
  errors.push(
    ...(await colours(page, "on a phone", {
      "#realized-trades-phone-rows .is-positive": "--color-positive",
      "#realized-trades-phone-rows .is-negative": "--color-danger"
    }))
  );
  return errors;
}

// --- The allowance orders (security review 2026-10-12, K12) ----------------

async function tax(page) {
  await width(page, PHONE);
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
    const page = await browser.newPage({ viewport: { width: LAPTOP, height: 900 } });
    await page.addInitScript(readers);
    await visit(page, args.base_url + "/cashflow?locale=de");
    await settle(page);
    for (const [name, ask] of Object.entries({ charts, trades, tax })) {
      broken[name] = await ask(page).catch((error) => [String(error && error.message)]);
    }
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(broken) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
