// The widget „Dips und Crashes“ (Sprint 46 C2; board
// ux-design-2027-01-01-sprint46/01 ⑥), driven in a real Chromium by
// test/browser/dashboard_crash_chart_test.exs, which boots the endpoint, seeds
// the synthetic falls and a dashboard with the widget as „Zeile“, XL and twice
// L, and passes the base URL, the dashboard's path and the keys of two falls as
// JSON in the only argument. It measures what the stylesheet decides:
//
// - how many falls a tile lists: „Zeile“ five and the others behind its
//   button, which keeps its state when a fall is pressed; L and XL as many as
//   stand whole, their link counting the rest. On the grid a tile whose plot
//   could give room to one more, or keeps less than LEAST_PLOT, is named, and
//   one whose key figures reach into its falls;
// - that the days of the falls stand under each other, and that a bar is as
//   long as its days on the scale of the longest fall drawn;
// - the chosen fall's name: whole or ending in an ellipsis, over its wash,
//   above the plot and inside it, for the newest fall and the oldest, and its
//   wash the strongest, a dip's the palest;
// - „Namen geben“: the page Risk with the cursor in the name's field, in view;
// - off the grid, every control under the title a target of TAP px.
//
// Each at every window of WINDOWS and in both fonts. Before the page is
// measured the walk breaks it in the ways above (`attacks`) and fails unless
// each is named.
//
// With DASHBOARD_CRASH_CHART_SHOTS naming a directory, it also saves each
// window there.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "..."}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const path = require("path");
const { eachFont } = require("./fonts");
const { launchChromium } = require("./launch");
const { settle, visit, follow, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const shots = process.env.DASHBOARD_CRASH_CHART_SHOTS;
const WINDOWS = [
  { width: 390, height: 844 },
  { width: 951, height: 900 },
  // The iPhone Duo open: a finger's switch takes a line of its own there.
  { width: 951, height: 537, touch: true },
  { width: 1200, height: 900 },
  { width: 1468, height: 1000 }
];
// ADR-0062 §6's floor, in CSS px.
const FLOOR = 12;
// The least a plot with its dates and its name keeps on the grid, in CSS px.
const LEAST_PLOT = 96;
// The least height a thumb gets, in CSS px.
const TAP = 44;
const TILE = "[data-widget-kind='crash_chart']";

// The rules of the tiles as they stand; answers the breaks in words.
function measure(page) {
  return page.evaluate(
    ({ TILE, FLOOR, LEAST_PLOT, TAP }) => {
      const broken = [];
      const shown = (e) => !!e && e.getClientRects().length > 0 && e.checkVisibility({ visibilityProperty: true });
      const box = (e) => e.getBoundingClientRect();
      for (const tile of document.querySelectorAll(TILE)) {
        const size = tile.dataset.size;
        const say = (words) => broken.push("#" + tile.id + " (" + size + ", " + Math.round(box(tile).width) + " px): " + words);
        const all = [...tile.querySelectorAll(".fall")];
        const falls = all.filter(shown);
        if (falls.length === 0) {
          say("lists no fall");
          continue;
        }
        const body = box(tile.querySelector("[data-slot='body']"));
        const fixed = getComputedStyle(tile.querySelector("[data-slot='body']")).containerType === "size";

        // Off the grid, under a thumb. A fall's own button is its whole entry.
        if (window.innerWidth < 660) {
          for (const control of [...tile.querySelectorAll("[data-slot='body'] :is(a, button, summary)")].filter(shown)) {
            const target = box(control.matches(".fall__name > button") ? control.closest(".fall") : control);
            if (target.height < TAP - 0.5)
              say("„" + control.textContent.trim().replace(/\s+/g, " ").slice(0, 40) + "“ is " + Math.round(target.height) + " px under a thumb");
          }
        }

        // How many, each whole, the rest counted.
        for (const part of [...falls, ...tile.querySelectorAll(".falls__more, .falls__legend, .crash-falls__plot, .figure-grid")].filter(shown)) {
          const r = box(part);
          if (r.bottom > body.bottom + 0.5 || r.top < body.top - 0.5 || r.right > body.right + 0.5 || r.left < body.left - 0.5)
            say("„" + part.textContent.trim().replace(/\s+/g, " ").slice(0, 40) + "“ leaves the tile's body");
        }
        if (size !== "row") {
          const more = [...tile.querySelectorAll("[data-role='falls-more']")].filter(shown);
          // The detected falls, and after the „·“ of the line under them the
          // windows drawn by hand, which the list has too.
          const cell = tile.querySelector(".figure-grid__cell:nth-child(2)");
          const total = Number(cell.querySelector("[data-figure]").textContent) + Number((cell.textContent.match(/· (\d+)/) || [0, 0])[1]);
          const counted = more.length === 1 ? Number(more[0].textContent.match(/\d+/)[0]) : 0;
          if (more.length > 1) say("says how many more there are " + more.length + " times");
          if (falls.length + counted !== total) say("lists " + falls.length + " falls and counts " + counted + " more of " + total);
        }
        const plot = box(tile.querySelector(".crash-falls__plot"));
        if (fixed) {
          const figures = box(tile.querySelector(".figure-grid"));
          const least = figures.right <= plot.left ? Math.max(LEAST_PLOT, figures.height) : LEAST_PLOT;
          if (plot.height < LEAST_PLOT - 0.5) say("its plot is " + Math.round(plot.height) + " px high");
          if (figures.bottom > box(tile.querySelector(".falls")).top || figures.top < box(tile.querySelector(".crash-falls__basis")).bottom)
            say("its key figures, " + Math.round(figures.height) + " px high, stand on its falls");
          if (falls.length < all.length && plot.height - box(falls[0]).height > least + 8)
            say("its plot, " + Math.round(plot.height) + " px high, has room for one more fall");
        }

        // The days under each other, the bars on one scale.
        const days = falls.map((fall) => [...fall.querySelectorAll(".fall__dates > div")].map((day) => Math.round(box(day).left)));
        const longest = days.reduce((a, b) => (b.length > a.length ? b : a));
        for (const row of days)
          if (row.some((left, i) => Math.abs(left - longest[i]) > 1)) say("its days stand at " + row + " px, others at " + longest);
        const tracks = falls.map((fall) => {
          const bar = fall.querySelector(".fall__bar");
          const parts = [...bar.children];
          const percent = parts.reduce((sum, part) => sum + parseFloat(part.style.width), 0);
          const drawn = box(parts[parts.length - 1]).right - box(parts[0]).left;
          return { name: fall.querySelector(".fall__name").textContent.trim(), percent, drawn, track: box(bar).width };
        });
        for (const t of tracks)
          if (Math.abs(t.drawn - (t.track * t.percent) / 100) > 3)
            say("the bar of „" + t.name + "“ is " + Math.round(t.drawn) + " px long, its days " + Math.round((t.track * t.percent) / 100));
        const widths = tracks.map((t) => Math.round(t.track));
        if (size === "row" && falls.length > 1 && box(tile).width > 900 && Math.max(...widths) - Math.min(...widths) > 1)
          say("its bars have tracks of " + widths + " px");

        // The one named over the plot, and the washes.
        const pressed = all.filter((fall) => fall.querySelector("button[aria-pressed='true']"));
        const label = tile.querySelector("[data-role='plot-span-label']");
        const wash = (span) => parseFloat(getComputedStyle(span.querySelector("rect")).fillOpacity);
        const spans = [...tile.querySelectorAll("[data-role='plot-span']")];
        const chosen = spans.filter((span) => span.classList.contains("is-chosen"));
        if (chosen.length !== 1 || !label || label.dataset.key !== chosen[0].dataset.key) {
          say("names no chosen fall over its plot");
          continue;
        }
        if (pressed.some((fall) => fall.dataset.key !== label.dataset.key)) say("names another fall than the one pressed");
        const words = box(label);
        const area = box(tile.querySelector(".chart-plot__area"));
        const marked = box(chosen[0].querySelector("rect"));
        const middle = (marked.left + marked.right) / 2;
        if (words.left < area.left - 0.5 || words.right > area.right + 0.5) say("„" + label.textContent + "“ leaves its plot");
        if (words.bottom > area.top + 0.5) say("„" + label.textContent + "“ stands on its plot");
        if (middle < words.left - 1 || middle > words.right + 1) say("„" + label.textContent + "“ stands beside its fall");
        if (parseFloat(getComputedStyle(label).fontSize) < FLOOR - 0.05) say("„" + label.textContent + "“ is too small");
        const figure = label.lastElementChild;
        if (figure.scrollWidth > figure.clientWidth + 1 && !figure.matches("[data-name-slot]")) say("its chosen fall's figure is cut");
        for (const span of spans) {
          if (span !== chosen[0] && !(wash(span) < wash(chosen[0]))) say("another fall is washed as strong as the chosen one");
          for (const other of spans)
            if (span.classList.contains("is-pale") && !other.classList.contains("is-pale") && span !== chosen[0] && !(wash(span) < wash(other)))
              say("a dip is washed as strong as a crash");
        }
      }
      return [...new Set(broken)];
    },
    { TILE, FLOOR, LEAST_PLOT, TAP }
  );
}

// The breaks the walk must name, each a stylesheet that makes one, at 1200 px or
// at the width it says.
const ATTACKS = [
  ["has room for one more fall", ".crash-falls--fit .fall:nth-child(n + 2) { display: none !important; }"],
  ["leaves the tile's body", ".crash-falls--fit .fall { display: grid !important; }"],
  ["and counts", ".crash-falls--fit .falls__more { display: none !important; }"],
  ["stand on its falls", ".crash-falls--fit > .figure-grid { padding-block: 45px !important; }"],
  ["its days stand at", ".fall:nth-child(2) .fall__dates { padding-left: 9px; }"],
  ["px long, its days", ".fall__bar > i { flex: 1 1 auto !important; }"],
  ["stands beside its fall", ".chart-plot__labels::before { flex: 0 0 0 !important; }"],
  ["leaves its plot", ".chart-plot__labels { margin-right: -60px; justify-content: flex-end; } .chart-plot__labels::after { flex: 0 0 0 !important; }"],
  ["washed as strong", ":root { --chart-span-chosen-wash: 0.12 !important; }"],
  ["a dip is washed", ":root { --chart-span-pale-wash: 0.12 !important; }"],
  ["px under a thumb", ".fall__name > a { min-height: 0 !important; }", 390]
];

async function attacks(page, width) {
  const missed = [];
  for (const [words, css, at = 1200] of ATTACKS) {
    if (at !== width) continue;
    const style = await page.addStyleTag({ content: css });
    const named = await measure(page);
    if (!named.some((one) => one.includes(words))) missed.push("„" + css + "“ is not named as „" + words + "“ (" + named.join("; ") + ")");
    await style.evaluate((node) => node.remove());
  }
  return missed;
}

const pressedIn = (page, tile) =>
  page.$eval(tile, (t) => {
    const button = t.querySelector(".fall button[aria-pressed='true']");
    return button && button.closest(".fall").dataset.key;
  });

(async () => {
  const browser = await launchChromium();
  const broken = [];
  try {
    for (const { touch = false, ...viewport } of WINDOWS) {
      const ctx = await browser.newContext({ viewport, hasTouch: touch || viewport.width < 600, isMobile: touch });
      const page = await ctx.newPage();
      const errors = [];
      page.on("pageerror", (error) => errors.push(String(error && error.message)));
      await visit(page, args.base_url + args.path + "?locale=de");
      const state = await settle(page);
      if (!state.connected || !state.settled) throw new Error("the dashboard did not settle: " + JSON.stringify(state));
      await page.waitForFunction((tile) => document.querySelectorAll(tile + " .fall").length >= 4 * 4, TILE, { timeout: 20000 });

      const at = (words) => viewport.width + " px: " + words;
      const read = async (when) => {
        const found = await eachFont(page, async (font) => (await measure(page)).map((one) => font.name + ", " + when + ": " + one));
        broken.push(...found.flat().map(at));
      };
      broken.push(...(await attacks(page, viewport.width)).map(at));
      await read("as loaded");

      // „Zeile“: five, then all, which a press leaves open.
      const row = "#dashboard-crash-chart ";
      const count = () => page.$$eval(row + ".fall", (all) => all.filter((one) => one.getClientRects().length > 0).length);
      const total = await page.$$eval(row + ".fall", (all) => all.length);
      if ((await count()) !== 5) broken.push(at("„Zeile“ draws " + (await count()) + " falls before its button, not 5"));
      await page.click(row + "[data-role='falls-older']");
      if ((await count()) !== total) broken.push(at("„Zeile“ draws " + (await count()) + " of " + total + " falls once opened"));
      await page.click(row + ".fall[data-key='" + args.oldest + "'] button");
      await page.waitForFunction(([tile, key]) => document.querySelector(tile + "[data-role='plot-span-label']").dataset.key === key, [row, args.oldest], {
        timeout: 15000
      });
      if ((await pressedIn(page, row)) !== args.oldest) broken.push(at("the press on the oldest fall is not marked"));
      if ((await count()) !== total) broken.push(at("a press on a fall closes the list"));
      await read("the oldest fall pressed");
      if (shots) await page.screenshot({ path: path.join(shots, "crash-chart-" + viewport.width + ".png"), fullPage: true });

      // „Namen geben“: into the field, in view.
      await follow(page, () => page.click(row + ".fall[data-key='" + args.unnamed + "'] a"));
      await page.waitForSelector("#crash-window-edit-form", { timeout: 20000 });
      await page
        .waitForFunction(() => document.activeElement && document.activeElement.matches("#crash-window-edit-form input[name='window[name]']"), null, { timeout: 15000 })
        .catch(() => broken.push(at("„Namen geben“ does not put the cursor in the name's field")));
      await settle(page);
      const field = await page.$eval("#crash-window-edit-form input[name='window[name]']", (input) => {
        const r = input.getBoundingClientRect();
        return { top: Math.round(r.top), bottom: Math.round(r.bottom), window: window.innerHeight };
      });
      if (field.top < 0 || field.bottom > field.window) broken.push(at("„Namen geben“ leaves the field out of view: " + JSON.stringify(field)));

      if (errors.length > 0) broken.push(at("a script error: " + errors.join(" | ")));
      await leave(ctx);
    }
    process.stdout.write(JSON.stringify(broken.length === 0 ? { ok: true } : { ok: false, error: broken.join("\n") }) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: [...broken, String(error && error.message)].join("\n") }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
