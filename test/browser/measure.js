// What the walks that measure how the app is drawn share: a page opened at
// desktop width and measured again at narrower ones, each finding filed under
// the question it answers wrongly.
//
//   const { ids, open, resize, row, style, survey } = measuring(["links"]);
//   survey([accounts, risk]);
//
// - `measuring(questions)` reads the walk's only argument (the base URL, the
//   signed locale cookie and what else the test hands over) and answers the
//   functions below.
// - `open(page, path)` goes to a page at 1200 px; `resize(page, width)`
//   changes the window. Both wait until the page has settled.
// - `row(page, question, label, run, argument)` runs one row: `run` answers
//   its findings, in the page, where `layout` offers what a measurement asks
//   of an element. A row that breaks off is a finding too, and the next one
//   runs.
// - `style(page, question, label, selector, wanted)` compares computed values;
//   a wanted one may be a design token ("var(--color-accent)").
// - `survey(walks, after)` starts the browser, runs `walks` in three windows
//   side by side and then each of `after` in turn, and prints one JSON object:
//   the findings per question, all empty when everything holds, and how many
//   rows each question measured. A walk that changes what others read, or reads
//   what they met, belongs into `after`.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { sideBySide } = require("./walk");

const PHONE = 390;
const DESKTOP = 1200;
const HEIGHT = 844;
const WINDOWS = 3;

// In the page: what a measurement asks of an element.
function helpers() {
  // What a closed <details> holds has boxes, but is not drawn.
  const drawn = (el) => el.getClientRects().length > 0 && el.checkVisibility({ visibilityProperty: true });
  const all = (selector, root = document) => Array.from(root.querySelectorAll(selector)).filter(drawn);
  const box = (el) => el.getBoundingClientRect();
  // The lines the text of an element stands on.
  const lines = (el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    const tops = Array.from(range.getClientRects()).filter((r) => r.width > 0).map((r) => r.bottom);
    return tops.sort((a, b) => a - b).filter((top, i) => i === 0 || top - tops[i - 1] > 6).length;
  };
  // The box of an element's text, which overflows a box too small for it. What
  // stands there for a screen reader alone (an overview's exact amount) is laid
  // out in a box of 1 px and is not seen.
  const text = (el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    if (!el.querySelector(".visually-hidden")) return range.getBoundingClientRect();
    const texts = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
    const rects = [];
    while (texts.nextNode()) {
      if (texts.currentNode.parentElement.closest(".visually-hidden")) continue;
      range.selectNodeContents(texts.currentNode);
      rects.push(...range.getClientRects());
    }
    const [left, right] = [Math.min(...rects.map((r) => r.left)), Math.max(...rects.map((r) => r.right))];
    const [top, bottom] = [Math.min(...rects.map((r) => r.top)), Math.max(...rects.map((r) => r.bottom))];
    return new DOMRect(left, top, right - left, bottom - top);
  };
  // The words of an element, as many as it takes to name it in a finding.
  const words = (el) => el.textContent.trim().replace(/\s+/g, " ").slice(0, 30);
  // The computed values of `el` that differ from `wanted`, each spelled as
  // the page computes it: a token becomes its colour or its length.
  const differs = (el, wanted) => {
    const probe = document.createElement("span");
    Object.assign(probe.style, wanted);
    document.body.append(probe);
    const [has, should] = [getComputedStyle(el), getComputedStyle(probe)];
    const findings = Object.keys(wanted).filter((name) => has[name] !== should[name]).map((name) => name + " is " + has[name] + ", not " + should[name]);
    probe.remove();
    return findings;
  };
  // The colour that is painted where `layers` lie on one another.
  const painted = (layers) => {
    const pen = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d");
    for (const layer of layers) {
      pen.fillStyle = layer;
      pen.fillRect(0, 0, 1, 1);
    }
    return Array.from(pen.getImageData(0, 0, 1, 1).data);
  };
  // What is behind the words of `el`, its background over those of the
  // elements around it, as "r, g, b"; and whether its own hides the rest.
  const ground = (el) => {
    const layers = [];
    for (let at = el; at; at = at.parentElement) layers.unshift(getComputedStyle(at).backgroundColor);
    return painted(["white", ...layers]).slice(0, 3).join(", ");
  };
  const opaque = (el) => painted([getComputedStyle(el).backgroundColor])[3] === 255;
  window.layout = { drawn, all, box, lines, text, words, differs, painted, ground, opaque, one: (selector, root) => all(selector, root)[0] };
}

// An error's first lines, which name the element a step waited for.
function said(error) {
  return String(error && error.message).split("\n").slice(0, 4).join(" ");
}

function measuring(questions) {
  const args = JSON.parse(process.argv[2]);
  const found = { rows: {} };
  for (const question of questions) [found[question], found.rows[question]] = [[], 0];

  async function open(page, path) {
    await page.setViewportSize({ width: DESKTOP, height: HEIGHT });
    await visit(page, args.base_url + path);
    await page.waitForSelector("[data-phx-main].phx-connected");
    await settle(page);
  }

  async function resize(page, width, height = HEIGHT) {
    await page.setViewportSize({ width, height });
    await page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
    await settle(page);
  }

  async function row(page, question, label, run, argument) {
    found.rows[question] += 1;
    const name = label + " at " + page.viewportSize().width + " px";
    try {
      for (const finding of new Set(await page.evaluate(run, argument))) found[question].push(name + ": " + finding);
    } catch (error) {
      found[question].push(name + ": " + said(error));
    }
  }

  function style(page, question, label, selector, wanted) {
    return row(page, question, label, ({ selector, wanted }) => {
      const el = layout.one(selector);
      return el ? layout.differs(el, wanted) : ["it is not shown"];
    }, { selector, wanted });
  }

  async function survey(walks, after) {
    const browser = await launchChromium();
    try {
      const run = async (page, walk) => {
        try {
          await walk(page);
        } catch (error) {
          for (const question of questions) found[question].push(walk.name + " broke off: " + said(error));
        }
      };
      const pages = [];
      await sideBySide(WINDOWS, [...walks], async (each) => {
        const ctx = await browser.newContext({ viewport: { width: DESKTOP, height: HEIGHT } });
        const domain = new URL(args.base_url).hostname;
        await ctx.addCookies([{ name: "portfolixir_locale", value: args.locale, domain, path: "/" }]);
        await ctx.addInitScript(helpers);
        const page = await ctx.newPage();
        await each((walk) => run(page, walk));
        pages.push(page);
      });
      for (const walk of after) await run(pages[0], walk);
      process.stdout.write(JSON.stringify(found) + "\n");
    } finally {
      await leave(browser);
    }
  }

  return {
    ...args,
    open,
    resize,
    row,
    style,
    survey: (walks, after = []) =>
      survey(walks, after).catch((error) => {
        process.stderr.write(String(error && error.stack) + "\n");
        process.exit(2);
      })
  };
}

module.exports = { PHONE, DESKTOP, HEIGHT, measuring };
