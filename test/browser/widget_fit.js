// Where a widget's text or bar stood wrong on a real screen, driven in a real
// Chromium by test/browser/widget_fit_test.exs, which boots the endpoint,
// seeds a synthetic world with a total of eight digits and passes the base
// URL, the language cookies and the board's path as JSON in the only
// argument. LiveViewTest lays nothing out, so this is measured here, in
// Inter and in DejaVu Sans (fonts.js), in German, whose words are the longer
// ones:
//
// - `ring`: the amount in the allocation ring's hole keeps clear of the
//   ring, the total and each root category's, which a tap brings there; at
//   375 and 382 px (one column), 951 px beside the sidebar and 1200 px.
// - `bars`: every drift bar of „Allokation und Drift“ starts at one place
//   and is as long as the others, so their fills compare; at 910 px beside
//   the sidebar, where the tile is as wide as the dashboard (642 px).
// - `dates`: no two dates under „Bitcoin-Zyklus“'s picture stand over each
//   other; at every window of the walk.
// - `feet`: the words of a small tile's footer stand whole inside the tile;
//   on the 12-column grid at 834, 951 (the menu unfolded and folded) and
//   1200 px.
// - `chips`: the add panel's sizes stand inside the panel; at 1440 px.
//
// The walk is its own check (`attack`): each rule is broken on the page and
// seen named, then taken back.
//
// Prints one JSON object on stdout: the findings by question, under `rows`
// how many each measured, and under `attack` the breaks nobody named.
"use strict";

const { launchChromium } = require("./launch");
const { settle, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { walk, drawn, undone } = require("./walk");

const args = JSON.parse(process.argv[2]);
const QUESTIONS = ["ring", "bars", "dates", "feet", "chips"];
const found = { rows: {}, attack: [] };
for (const name of QUESTIONS) {
  found[name] = [];
  found.rows[name] = 0;
}
const { context, open, step } = walk(args, found);

// Runs in the page: what is wrong for one question, and how much it measured.
function measure(question) {
  const wrong = [];
  let rows = 0;
  const words = (el) => el.textContent.replace(/\s+/g, " ").trim();
  const box = (el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    return range.getBoundingClientRect();
  };
  const shown = (el) => el.getClientRects().length > 0;

  if (question === "ring") {
    for (const value of document.querySelectorAll(".sunburst-centre__value")) {
      const ring = value.closest(".sunburst-figure").querySelector("svg").getBoundingClientRect();
      const text = box(value);
      // The hole's radius in the drawing's own units (viewBox 140, the
      // innermost ring from 28), and its width at the text's far edge.
      const radius = (28 / 140) * ring.width;
      const middle = ring.top + ring.height / 2;
      const off = Math.max(Math.abs(text.top - middle), Math.abs(text.bottom - middle));
      const room = off < radius ? 2 * Math.sqrt(radius * radius - off * off) : 0;
      rows += 1;
      if (text.width > room) {
        wrong.push(words(value) + " is " + Math.round(text.width) + " px wide in a hole of " + Math.round(room));
      }
    }
  }

  if (question === "bars") {
    for (const table of document.querySelectorAll("[data-widget-kind='allocation_drift'] .widget-drift-table")) {
      const bars = [...table.querySelectorAll(".drift-bar")].filter(shown).map((bar) => bar.getBoundingClientRect());
      rows += bars.length;
      for (const bar of bars) {
        if (Math.abs(bar.left - bars[0].left) > 0.5 || Math.abs(bar.width - bars[0].width) > 0.5) {
          wrong.push("a bar from " + Math.round(bar.left) + ", " + Math.round(bar.width) + " px long, beside one from " +
            Math.round(bars[0].left) + ", " + Math.round(bars[0].width) + " px long");
        }
      }
    }
  }

  if (question === "dates") {
    for (const axis of document.querySelectorAll("[data-widget-kind='bitcoin_cycle'] .chart-plot__x")) {
      const dates = [...axis.querySelectorAll(".chart-plot__date")].filter(shown)
        .map((el) => ({ text: words(el), at: box(el) }))
        .sort((a, b) => a.at.left - b.at.left);
      rows += dates.length;
      for (let i = 1; i < dates.length; i++) {
        const gap = dates[i].at.left - dates[i - 1].at.right;
        if (gap < 4) wrong.push(dates[i - 1].text + " and " + dates[i].text + " stand " + Math.round(gap) + " px apart");
      }
    }
  }

  if (question === "feet") {
    for (const tile of document.querySelectorAll(".dashboard-widget.widget--s")) {
      const inside = tile.getBoundingClientRect();
      for (const part of tile.querySelectorAll(":scope > .widget__foot > span > *, :scope > .widget__foot > a")) {
        if (!shown(part)) continue;
        const text = box(part);
        rows += 1;
        if (text.bottom > inside.bottom - 8 || text.right > inside.right - 8) {
          wrong.push(tile.dataset.widgetKind + "'s „" + words(part) + "“ ends " +
            Math.round(text.bottom - inside.bottom) + " px below and " + Math.round(text.right - inside.right) + " px beside its tile");
        }
      }
    }
  }

  if (question === "chips") {
    for (const panel of document.querySelectorAll(".dashboard-catalogue")) {
      const style = getComputedStyle(panel);
      const edge = panel.getBoundingClientRect().right - parseFloat(style.paddingRight);
      for (const chip of panel.querySelectorAll("[data-role='edit-add-size']")) {
        rows += 1;
        const past = chip.getBoundingClientRect().right - edge;
        if (past > 0.5) wrong.push(words(chip.closest("button")) + ": a size " + Math.round(past) + " px past the panel's edge");
      }
    }
  }

  return { wrong, rows };
}

// Each question's rule broken by a style of the page's: the walk has to name it.
const BREAKS = {
  ring: ".sunburst-centre__value { font-size: 34px !important }",
  bars: ".widget-drift-table tr:nth-child(2) .drift-bar { flex: none !important; width: 31px !important; min-width: 0 !important }",
  dates: ".chart-plot__date { font-size: 60px !important; display: block !important }",
  feet: ".widget--s > .widget__foot > span > * { position: relative; top: 30px }",
  chips: ".dashboard-catalogue__sizes { position: relative; left: 90px }"
};

async function ask(page, label, questions) {
  await eachFont(page, async (font) => {
    for (const question of questions) {
      const { wrong, rows } = await page.evaluate(measure, question);
      found.rows[question] += rows;
      for (const finding of wrong) found[question].push(label + ", " + font.name + ": " + finding);
    }
  });
}

async function attack(page, label, questions) {
  for (const question of questions) {
    await undone(page, async () => {
      await page.addStyleTag({ content: BREAKS[question] });
      await drawn(page);
      const { wrong } = await page.evaluate(measure, question);
      if (wrong.length === 0) found.attack.push(label + ": nobody named the break of „" + question + "“");
    });
  }
}

// The windows: the first two phones in one column; a narrow window beside the
// menu (two units); the unfolded phone with the menu beside the dashboard and
// with the menu folded (the 12-column grid); an upright tablet; the desk.
const WINDOWS = [
  { label: "375", width: 375, asks: ["ring", "dates"] },
  { label: "382", width: 382, asks: ["ring", "dates"], breaks: ["ring", "dates"] },
  { label: "640", width: 640, asks: ["ring", "dates"] },
  { label: "910", width: 910, asks: ["ring", "bars", "dates"], breaks: ["bars"] },
  { label: "951", width: 951, asks: ["ring", "dates", "feet"] },
  { label: "951, the menu folded", width: 951, folded: true, asks: ["ring", "dates", "feet"], breaks: ["feet"] },
  { label: "834", width: 834, asks: ["dates", "feet"] },
  { label: "1200", width: 1200, asks: ["ring", "bars", "dates", "feet"] }
];

async function run() {
  const browser = await launchChromium();
  try {
    await Promise.all(WINDOWS.map(async ({ label, width, folded, asks, breaks = [] }) => {
      const ctx = await context(browser, width, "de");
      const page = await ctx.newPage();
      await step(asks[0], label, async () => {
        await open(page, args.path);
        if (folded) {
          await page.click("label.sidebar-toggle");
          await settle(page);
          await drawn(page);
        }
        await ask(page, label, asks);
        await attack(page, label, breaks);
        if (!asks.includes("ring")) return;
        // Each root category in the centre, as a tap on its piece brings it.
        for (const name of args.roots) {
          await page.locator(`path.sunburst-seg[data-label='${name}']`).first().dispatchEvent("click");
          await page.waitForFunction((name) => document.querySelector("[data-role='sunburst-centre']").dataset.label === name, name);
          await ask(page, label + ", " + name, ["ring"]);
        }
      });
      await leave(ctx);
    }));

    const ctx = await context(browser, 1440, "de");
    const page = await ctx.newPage();
    await step("chips", "1440", async () => {
      await open(page, args.path);
      await page.click("[data-role='edit-start']");
      await page.waitForSelector(".dashboard-catalogue [data-role='edit-add-size']");
      await ask(page, "1440", ["chips"]);
      await attack(page, "1440", ["chips"]);
    });
    await leave(ctx);
  } finally {
    await leave(browser);
  }
}

run()
  .then(() => console.log(JSON.stringify(found)))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
