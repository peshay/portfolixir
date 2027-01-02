// The widgets of calendar months (ADR-0063; board
// `ux-design-2027-01-01-sprint46/01` ⑦ and ⑧), driven in a real Chromium by
// test/browser/dashboard_months_test.exs, which boots the endpoint, seeds
// synthetic depots whose months have amounts of up to four, six and seven
// figures, a dashboard with „Rendite je Monat“ at L and „Zeile“ over each and
// one with „Handelsaktivität“ at M, L and „Zeile“ over the last, each M and L
// but the last M beside a „Gesamtwert“ of its size, whose lines its row shares,
// and passes the base URL, the dashboards' paths and the language cookies as
// JSON in the only argument. LiveViewTest lays nothing out, so what stands in a
// tile is measured here.
//
// Every tile is walked at 1440, 1200 and, under a finger, 951 and 834 px beside
// the sidebar (the grid), 690 (two units) and 393 px (one column), in Inter and
// in DejaVu Sans (fonts.js), in German. Findings are filed by case:
//
// - `whole`: every cell stands whole inside the tile, over the footer, in both
//   units, and so do the month that is read and the months in part; no text that
//   is seen leaves its cell or is under 12 px; the page does not scroll sideways;
//   the switch is 24 px high, off the grid 44.
// - `form`: the years a tile draws and the months they hold, the same at every
//   width, a year on one row; a tile of 600 px and more draws each figure under
//   its month's name, a narrower one the shades under a letter, and a screen
//   reader still meets every figure.
// - `pick`: a month pressed by mouse or finger, or reached by the arrows, is the
//   one marked cell and is read under the table as its cell says; the table is
//   one stop of the Tab key; the switch keeps the month and turns its figure;
//   a hidden amount is read as the bar.
// - `press`: the switch turns its own tile, and no cell of it moves; the focus
//   stays on it with its ring, by pointer and by keyboard.
// - `shade`: each figure over its shade holds 4.5:1, light and dark, and a
//   higher step is never the paler.
// - `trades`: „Handelsaktivität“ draws the same bars at every width, its figures,
//   its plot of a height that reads, its values beside it and its table whole
//   in the tile, in both units; the switch moves nothing and is 24 px high, off
//   the grid 44; a bar holds 3:1 on the tile, light and dark.
//
// `attack` is the walk's own check: rows too high for the tile, type too large
// and too small, a year on two rows, figures kept from a screen reader, a month
// that cannot be reached, a shade too strong, a plot too flat and its values too
// large, each drawn on the page and seen named.
//
// With DASHBOARD_MONTHS_SHOTS naming a directory, the walk saves the tiles there
// at each window, in the page's own font.
//
// Prints one JSON object on stdout: the findings per case, how many steps each
// case measured (`rows`) and what the attack caught.
"use strict";

const path = require("path");
const { launchChromium } = require("./launch");
const { settle, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { walk, undone, drawn } = require("./walk");

const args = JSON.parse(process.argv[2]);
const shots = process.env.DASHBOARD_MONTHS_SHOTS;
const CASES = ["whole", "form", "press", "pick", "shade", "trades"];
const found = { rows: {}, attack: {} };
for (const name of CASES) {
  found[name] = [];
  found.rows[name] = 0;
}
const { context, open } = walk(args, found);

const TILES = ["four", "six", "seven"].flatMap((figures, n) =>
  ["L", "row"].map((size, m) => ({ figures, size, tile: "#dashboard-monthly-returns" + (2 * n + m ? "-" + (2 * n + m + 1) : "") }))
);
const [LARGE, ROW] = TILES.map(({ tile }) => tile);
// The second M has no trade without a rate, so no warning's line in its foot; the
// third has it, a period of its own and no neighbour whose height its row takes.
const TRADES = ["M", "L", "row", "M", "M"].map((size, n) => ({ size, tile: "#dashboard-trading-activity" + (n ? "-" + (n + 1) : "") }));
const WINDOWS = [
  { width: 1440, height: 900 },
  { width: 1200, height: 900 },
  { width: 951, height: 537, hasTouch: true },
  { width: 834, height: 1112, hasTouch: true },
  { width: 690, height: 900 },
  { width: 393, height: 852 }
];

const file = (name, at, findings) => {
  found.rows[name] += 1;
  found[name].push(...findings.map((finding) => at + ": " + finding));
};
const option = (tile, value) => tile + " [data-role='tile-switch'] [phx-value-to='" + value + "']";

async function press(page, target) {
  await page.locator(target).scrollIntoViewIfNeeded();
  await page.locator(target).click();
  await settle(page);
  await drawn(page);
}

// What a tile does not draw whole.
function whole(page, tile) {
  return page.evaluate((selector) => {
    const tile = document.querySelector(selector);
    const findings = [];
    const said = (el) => el.textContent.replace(/\s+/g, " ").trim().slice(0, 50);
    const box = tile.getBoundingClientRect();
    const foot = tile.querySelector(".widget__foot").getBoundingClientRect();
    const cells = [...tile.querySelectorAll(".months-table :is(th, td), .months-reading, .months-partial")];
    let texts = 0;
    for (const cell of cells) {
      const c = cell.getBoundingClientRect();
      if (c.left < box.left - 0.5 || c.right > box.right + 0.5) findings.push("a cell leaves the tile: " + said(cell));
      if (c.bottom > foot.top + 0.5) findings.push("a cell over the footer by " + Math.round(c.bottom - foot.top) + " px: " + said(cell));
      const walker = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT);
      while (walker.nextNode()) {
        const el = walker.currentNode.parentElement;
        const text = walker.currentNode.data.trim();
        if (!text || el.closest(".visually-hidden") || getComputedStyle(el).clipPath !== "none" || !el.checkVisibility()) continue;
        texts += 1;
        const range = document.createRange();
        range.selectNodeContents(walker.currentNode);
        const t = range.getBoundingClientRect();
        if (t.left < c.left - 0.5 || t.right > c.right + 0.5 || t.top < c.top - 1 || t.bottom > c.bottom + 1) findings.push("„" + text + "“ leaves its cell");
        const size = parseFloat(getComputedStyle(el).fontSize);
        if (size < 12) findings.push("„" + text + "“ stands in " + size + " px type");
      }
    }
    for (const el of tile.querySelectorAll(".widget__head h2, .chart-view > *, [data-role='months-foot'] > span")) {
      const r = el.getBoundingClientRect();
      if (r.left < box.left - 0.5 || r.right > box.right + 0.5 || r.bottom > box.bottom + 0.5) findings.push("„" + said(el) + "“ leaves the tile");
    }
    const title = tile.querySelector(".widget__head h2");
    if (title.scrollWidth > title.clientWidth + 1) findings.push("the title is cut to " + title.clientWidth + " px");
    const grid = document.querySelector("[data-role='dashboard-grid']").clientWidth >= 658;
    for (const el of tile.querySelectorAll("[data-role='tile-switch'] button")) {
      const { height } = el.getBoundingClientRect();
      if (height < (grid ? 23.5 : 43.5)) findings.push("a target " + Math.round(height) + " px high: " + said(el));
    }
    if (document.documentElement.scrollWidth > document.documentElement.clientWidth) findings.push("the page scrolls sideways");
    return { texts, findings };
  }, tile);
}

// What a tile draws: per year its months, whether they are one row and where
// each cell stands, and whether its figures are seen.
function form(page, tile) {
  return page.evaluate((selector) => {
    const tile = document.querySelector(selector);
    const body = tile.querySelector(".months");
    const words = (el) => el.textContent.replace(/\s+/g, " ").trim();
    const seen = (query) => {
      const shown = [...tile.querySelectorAll(query)].map((el) => el.checkVisibility() && getComputedStyle(el).clipPath === "none");
      return shown.every(Boolean) ? "all" : shown.some(Boolean) ? "some" : "none";
    };
    const spot = (el) => {
      const r = el.getBoundingClientRect();
      const b = body.getBoundingClientRect();
      return [r.left - b.left, r.top - b.top, r.width, r.height].map(Math.round).join(" ");
    };
    return {
      width: tile.offsetWidth,
      months: seen(".months-table__month"),
      letters: seen(".months-table__letter"),
      figures: seen("[data-role='months-figure']"),
      head: words(tile.querySelector("[data-role='months-total-head']")),
      years: [...tile.querySelectorAll("tbody tr")].map((row) => {
        const cells = [...row.querySelectorAll("[data-role='months-cell']")];
        return {
          year: words(row.querySelector("[data-role='months-year']")),
          figures: cells.map((cell) => words(cell.querySelector("[data-role='months-figure']"))).filter(Boolean),
          lines: new Set(cells.map((cell) => Math.round(cell.getBoundingClientRect().top))).size,
          cells: cells.length
        };
      }),
      total: [...tile.querySelectorAll("[data-role='months-total']")].map(words),
      spots: [...tile.querySelectorAll("[data-role='months-cell']")].map(spot)
    };
  }, tile);
}

// The figures a screen reader does not meet in the table.
async function unheard(page, tile, years) {
  const heard = await page.locator(tile + " .months-table").ariaSnapshot();
  return years.flatMap(({ figures }) => figures).filter((figure) => !heard.includes(figure));
}

// The month that is read, the cells that are marked and the ones Tab stops at.
function reading(page, tile) {
  return page.evaluate((selector) => {
    const body = document.querySelector(selector + " .months");
    const said = (part) => body.querySelector("[data-role='months-reading'] [data-read='" + part + "']").textContent.trim();
    const cells = [...body.querySelectorAll("td[data-name]")];
    const named = (wanted) => cells.filter(wanted).map((cell) => cell.dataset.name).join(", ");
    const at = document.activeElement;
    const ring = getComputedStyle(at);
    return {
      name: said("name"),
      figure: said("figure"),
      marked: named((cell) => cell.ariaSelected === "true"),
      stops: named((cell) => cell.tabIndex === 0),
      focus: at.dataset.name || at.getAttribute("phx-value-to") || at.tagName,
      ring: ring.outlineStyle !== "none" && parseFloat(ring.outlineWidth) >= 2
    };
  }, tile);
}

// Gives the page what both contrast questions ask: the color one over the other
// leaves, the contrast of two, and the ground a tile stands on.
function colors(page) {
  return page.evaluate(() => {
    const canvas = document.createElement("canvas").getContext("2d", { willReadFrequently: true });
    const over = (...colors) => {
      canvas.clearRect(0, 0, 1, 1);
      for (const color of colors) {
        canvas.fillStyle = color;
        canvas.fillRect(0, 0, 1, 1);
      }
      return [...canvas.getImageData(0, 0, 1, 1).data].slice(0, 3);
    };
    const light = (rgb) => {
      const [r, g, b] = rgb.map((v) => (v / 255 <= 0.03928 ? v / 255 / 12.92 : ((v / 255 + 0.055) / 1.055) ** 2.4));
      return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    };
    const ratio = (a, b) => {
      const [high, low] = [light(a), light(b)].sort((x, y) => y - x);
      return (high + 0.05) / (low + 0.05);
    };
    const ground = (tile) => {
      const grounds = [];
      for (let up = tile; up; up = up.parentElement) grounds.unshift(getComputedStyle(up).backgroundColor);
      return over("white", ...grounds);
    };
    window.__monthsColors = { over, ratio, ground };
  });
}

// Each figure's contrast over its shade on the tile's ground, and the shades by
// their step.
function shades(page, tile) {
  return page.evaluate((selector) => {
    const { over, ratio, ground: under } = window.__monthsColors;
    const tile = document.querySelector(selector);
    const ground = under(tile);
    const findings = [];
    const steps = {};
    for (const cell of tile.querySelectorAll(":is([data-role='months-cell'], [data-role='months-total'], [data-role='months-year'])")) {
      if (!cell.checkVisibility()) continue;
      const shade = over("rgb(" + ground.join(",") + ")", getComputedStyle(cell).backgroundColor);
      for (const el of [cell, ...cell.querySelectorAll("span")]) {
        const held = ratio(over("rgb(" + shade.join(",") + ")", getComputedStyle(el).color), shade);
        if (held < 4.5) findings.push("„" + el.textContent.trim() + "“ holds " + held.toFixed(2) + ":1 at " + (cell.dataset.step || "no step"));
      }
      if (cell.dataset.step) steps[cell.dataset.step] = ratio(shade, ground);
    }
    for (const sign of ["fall", "rise"]) {
      const names = Object.keys(steps).filter((step) => step.startsWith(sign)).sort();
      names.forEach((name, n) => n > 0 && steps[name] <= steps[names[n - 1]] && findings.push(name + " is no stronger than " + names[n - 1]));
    }
    return { steps: Object.keys(steps).length, findings };
  }, tile);
}

const drawnYears = {};

async function measure(page, at, font, width) {
  for (const { figures, size, tile } of TILES) {
    const here = at + ", " + size + " with " + figures + " figures";
    for (const unit of ["money", "percent"]) {
      await press(page, option(tile, unit));
      const { texts, findings } = await whole(page, tile);
      file("whole", here + " in " + unit, texts > 24 ? findings : [...findings, "measured only " + texts + " texts"]);
      if (shots && font === "Inter") await page.locator(tile).screenshot({ path: path.join(shots, "months-" + width + "-" + size + "-" + figures + "-" + unit + ".png") });
    }
    const drew = await form(page, tile);
    const years = JSON.stringify(drew.years.map(({ year, figures }) => [year, figures]));
    drawnYears[tile] = drawnYears[tile] || years;
    const wrong = formed(drew, size);
    if (drawnYears[tile] !== years) wrong.push("draws other figures than in the first window");
    const missed = await unheard(page, tile, drew.years);
    if (missed.length) wrong.push("a screen reader misses " + missed.slice(0, 4).join(", "));
    file("form", here, wrong);
  }
}

// What of a tile is not the form its size and its width have.
function formed(drew, size) {
  const wrong = [];
  if (drew.years.length !== (size === "L" ? 6 : 7)) wrong.push("draws " + drew.years.length + " years");
  for (const { year, lines, cells } of drew.years) {
    if (lines !== 1 || cells !== 12) wrong.push(year + " draws " + cells + " months on " + lines + " rows");
  }
  const [seen, letters] = drew.width >= 600 ? ["all", "none"] : ["none", "all"];
  if (drew.figures !== seen || drew.months !== seen || drew.letters !== letters) {
    wrong.push("shows " + drew.figures + " of its figures, " + drew.months + " of its months' names and " + drew.letters + " of their letters in " + drew.width + " px");
  }
  return wrong;
}

async function presses(page, at) {
  for (const { figures, size, tile } of TILES) {
    const here = at + ", " + size + " with " + figures + " figures";
    const other = tile === LARGE ? ROW : LARGE;
    const [before, beside] = [await form(page, tile), await form(page, other)];
    const findings = [];
    await press(page, option(tile, "money"));
    const money = await form(page, tile);
    if (money.total[1] === before.total[1] || money.head.includes("%")) findings.push("„€“ draws " + money.total[1] + " under „" + money.head + "“");
    if (money.spots.join() !== before.spots.join()) findings.push("the switch moves a cell");
    if (JSON.stringify(await form(page, other)) !== JSON.stringify(beside)) findings.push("the other tile changed");
    await page.keyboard.press("Shift+Tab");
    await page.keyboard.press("Enter");
    await settle(page);
    const back = await form(page, tile);
    if (back.total[1] !== before.total[1]) findings.push("Enter on „%“ draws " + back.total[1]);
    const stands = await page.evaluate(() => {
      const el = document.activeElement;
      const s = getComputedStyle(el);
      return { to: el.getAttribute("phx-value-to"), pressed: el.getAttribute("aria-pressed"), ring: (s.outlineStyle !== "none" && parseFloat(s.outlineWidth) >= 2) || s.boxShadow !== "none" };
    });
    if (stands.to !== "percent" || stands.pressed !== "true") findings.push("the focus stands on „" + stands.to + "“");
    if (!stands.ring) findings.push("the switch draws no focus ring");
    file("press", here, findings);
  }
}

// Presses a month, walks on from it and turns the switch.
async function pick(page, tile, touch) {
  const findings = [];
  const body = tile + " .months";
  const cells = await page.evaluate((body) => [...document.querySelectorAll(body + " td[data-name]")].map(({ dataset }) => [dataset.name, dataset.read]), body);
  const months = cells.map(([name]) => name);
  const is = async (what, name, figure) => {
    const { name: read, figure: amount, marked, stops, focus, ring } = await reading(page, tile);
    if (read !== name || (figure && amount !== figure)) findings.push(what + " reads „" + read + "“, „" + amount + "“, not „" + name + "“, „" + figure + "“");
    if (marked !== name || stops !== name) findings.push(what + " marks „" + marked + "“ and stops at „" + stops + "“, not „" + name + "“");
    if (what !== "the page" && focus !== name) findings.push(what + " has the focus on „" + focus + "“");
    if (what.startsWith("Arrow") && !ring) findings.push(what + " draws no focus ring");
  };
  // The newest month that is no part of one, which says its days.
  const key = (name) => Number(name.slice(4, 8)) * 12 + ["Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"].indexOf(name.slice(0, 3));
  const [newest] = cells.filter(([name]) => !name.includes(",")).sort(([a], [b]) => key(b) - key(a));
  await is("the page", ...newest);

  // The second year's May, in the middle of its neighbours.
  const at = months.findIndex((name) => name.startsWith("Mai")) + 12;
  const cell = page.locator(body + " td[data-name]").nth(at);
  await cell.scrollIntoViewIfNeeded();
  await (touch ? cell.tap() : cell.click());
  await is("a press", ...cells[at]);
  for (const [key, to] of [["ArrowRight", at + 1], ["ArrowDown", at + 13], ["ArrowLeft", at + 12], ["ArrowUp", at], ["Home", at - 4], ["End", at + 7]]) {
    await page.keyboard.press(key);
    await is(key, ...cells[to]);
  }

  // The table is left with one Tab and met again at the month that was read.
  await page.keyboard.press("Tab");
  if (months.includes((await reading(page, tile)).focus)) findings.push("Tab stays in the table");
  await page.keyboard.press("Shift+Tab");
  await is("Shift+Tab", ...cells[at + 7]);

  const before = (await reading(page, tile)).figure;
  await press(page, option(tile, "money"));
  const turned = await reading(page, tile);
  if (turned.name !== months[at + 7] || turned.marked !== turned.name || turned.figure === before || !turned.figure.endsWith(" EUR")) findings.push("the switch reads „" + turned.name + "“, „" + turned.figure + "“");
  await press(page, option(tile, "percent"));

  // A month whose amount the privacy mode hides, as its cell then carries it.
  const hidden = await page.evaluate((body) => {
    const cell = document.querySelector(body + " td[data-name]:not([aria-selected='true'])");
    cell.dataset.read = "•••• EUR";
    cell.focus();
    const read = document.querySelector(body + " [data-read='figure']");
    return { text: read.textContent.trim(), bars: read.querySelectorAll(".pf-mask[role='img'][aria-label]").length };
  }, body);
  if (hidden.text !== "EUR" || hidden.bars !== 1) findings.push("a hidden amount is read as „" + hidden.text + "“ with " + hidden.bars + " bars");
  return findings;
}

async function shade(page, at) {
  for (const scheme of ["light", "dark"]) {
    await page.emulateMedia({ colorScheme: scheme });
    await drawn(page);
    for (const unit of ["money", "percent"]) {
      await press(page, option(ROW, unit));
      const { steps, findings } = await shades(page, ROW);
      file("shade", at + ", " + scheme + ", " + unit, steps === 12 ? findings : [...findings, "measured " + steps + " shades, not 12"]);
    }
  }
  await page.emulateMedia({ colorScheme: "light" });
}

// What „Handelsaktivität“ draws, and what of it does not stand whole.
function traded(page, tile, least) {
  return page.evaluate(({ selector, least }) => {
    const tile = document.querySelector(selector);
    const findings = [];
    const said = (el) => el.textContent.replace(/\s+/g, " ").trim().slice(0, 50);
    const box = tile.getBoundingClientRect();
    const foot = tile.querySelector(".widget__foot").getBoundingClientRect();
    const shown = (query) => [...tile.querySelectorAll(query)].filter((el) => el.checkVisibility());
    const plot = tile.querySelector(".trading__plot").getBoundingClientRect();
    for (const el of shown(".trading__plot span")) {
      const r = el.getBoundingClientRect();
      if (r.right > plot.right + 0.5 || r.top < plot.top - 8) findings.push("„" + said(el) + "“ leaves the plot");
    }
    const texts = shown(".trading__sum, .figure-grid :is(dt, dd), .chart-view__shows, [data-role='trading-ways'], [data-role='plot-value'], .chart-plot__date, [data-role='trading-excluded'], [data-role='trading-table'] :is(th, td)").filter((el) => !el.closest("thead") || getComputedStyle(el.closest("thead")).position !== "absolute");
    // What is seen of a text: an amount holds the exact one for a screen reader,
    // and a list's entry its name once more, which is not drawn.
    const ink = (el) => {
      const range = document.createRange();
      const seen = document.createTreeWalker(el, NodeFilter.SHOW_TEXT, (node) => (node.parentElement.closest(".visually-hidden") || !node.data.trim() ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT));
      const boxes = [];
      while (seen.nextNode()) {
        range.selectNodeContents(seen.currentNode);
        const text = range.getBoundingClientRect();
        if (text.width) boxes.push(text);
      }
      const reach = (pick, side) => pick(...boxes.map((b) => b[side]));
      return boxes.length && { left: reach(Math.min, "left"), right: reach(Math.max, "right"), bottom: reach(Math.max, "bottom") };
    };
    for (const el of texts) {
      const t = ink(el);
      if (!t) continue;
      if (t.left < box.left - 0.5 || t.right > box.right + 0.5) findings.push("„" + said(el) + "“ leaves the tile");
      if (!el.closest(".widget__foot") && t.bottom > foot.top + 0.5) findings.push("„" + said(el) + "“ stands over the footer");
      const size = parseFloat(getComputedStyle(el).fontSize);
      if (size < 12) findings.push("„" + said(el) + "“ stands in " + size + " px type");
    }
    const apart = (query, near, far) => {
      const boxes = shown(query).map((el) => el.getBoundingClientRect()).sort((a, b) => a[near] - b[near]);
      boxes.forEach((b, n) => n > 0 && b[near] < boxes[n - 1][far] - 0.5 && findings.push("two of " + query + " lie over each other"));
    };
    apart("[data-role='plot-value']", "top", "bottom");
    apart(".chart-plot__date", "left", "right");
    const area = tile.querySelector(".chart-plot__area").getBoundingClientRect();
    if (area.height < least) findings.push("the plot is " + Math.round(area.height) + " px high");
    if (area.bottom > foot.top + 0.5) findings.push("the plot stands over the footer");
    const title = tile.querySelector(".widget__head h2");
    if (title.scrollWidth > title.clientWidth + 1) findings.push("the title is cut to " + title.clientWidth + " px");
    if (document.documentElement.scrollWidth > document.documentElement.clientWidth) findings.push("the page scrolls sideways");
    const bars = shown("[data-role='plot-bar']");
    for (const bar of bars) {
      const r = bar.getBoundingClientRect();
      if (r.width < 1 || (r.height < 0.5 && getComputedStyle(bar).stroke === "none")) findings.push("a bar of " + r.width.toFixed(1) + " by " + r.height.toFixed(1) + " px");
    }
    const spot = (el) => {
      const r = el.getBoundingClientRect();
      return [r.left - box.left, r.top - box.top, r.width, r.height].map(Math.round).join(" ");
    };
    return {
      texts: texts.length,
      findings,
      bars: bars.map((bar) => bar.parentElement.dataset.month + " " + bar.dataset.side).join(),
      heights: bars.map((bar) => bar.getAttribute("height")).join(),
      lines: new Set(shown("[data-role='trading-sum']").map((el) => Math.round(el.getBoundingClientRect().top))).size,
      low: shown(".segmented-control__option").map((el) => Math.round(el.getBoundingClientRect().height * 10) / 10).sort((a, b) => a - b)[0],
      places: shown(".trading__plot, .figure-grid, .chart-view, [data-role='trading-table']").map(spot).join()
    };
  }, { selector: tile, least });
}

// The contrast of each side's bar on the tile.
function barContrast(page, tile) {
  return page.evaluate((selector) => {
    const { over, ratio, ground } = window.__monthsColors;
    const tile = document.querySelector(selector);
    return ["up", "down"].flatMap((side) => {
      const held = ratio(over(getComputedStyle(tile.querySelector("[data-side='" + side + "']")).fill), ground(tile));
      return held < 3 ? ["a bar " + side + " holds " + held.toFixed(2) + ":1"] : [];
    });
  }, tile);
}

const drawnBars = {};
// The plot's height a size holds at every width: an M is two units of a head, a
// line of sums and the foot, in the first with a warning's line in it, around it;
// where its head takes two lines as well it draws the bars without their values.
const PLOT = { M: 20, L: 100, row: 120 };

async function trades(page, at, font, { width, hasTouch }) {
  for (const { size, tile } of TRADES) {
    const places = {};
    if (size === "row") await page.evaluate((tile) => (document.querySelector(tile + " .perf-table-disclosure").open = true), tile);
    for (const shown of ["count", "volume"]) {
      await press(page, option(tile, shown));
      // Each month's other figures, which a phone's list folds away.
      await page.evaluate((tile) => document.querySelectorAll(tile + " .entries__toggle").forEach((month) => month.setAttribute("aria-expanded", "true")), tile);
      const { texts, findings, bars, heights, lines, low, places: stand } = await traded(page, tile, PLOT[size]);
      if (low < (hasTouch || width < 800 ? 44 : 24)) findings.push("the switch is " + low + " px high");
      const least = { M: 2, L: 18, row: 100 }[size];
      if (texts < least) findings.push("measured only " + texts + " texts");
      drawnBars[tile + shown] = drawnBars[tile + shown] || bars + heights;
      if (drawnBars[tile + shown] !== bars + heights) findings.push("draws other bars than in the first window");
      if (bars.split(",").length < 20) findings.push("draws only " + bars);
      // Amounts of seven figures may take a second line, which counts do not.
      places[lines] = places[lines] || stand;
      if (places[lines] !== stand) findings.push("the switch moves " + places[lines] + " to " + stand);
      if (font === "Inter") {
        for (const scheme of ["dark", "light"]) {
          await page.emulateMedia({ colorScheme: scheme });
          await drawn(page);
          findings.push(...(await barContrast(page, tile)).map((finding) => scheme + ": " + finding));
          if (shots) await page.locator(tile).screenshot({ path: path.join(shots, "trades-" + width + "-" + size + "-" + shown + "-" + scheme + ".png") });
        }
      }
      file("trades", at + ", " + size + " by " + shown, findings);
    }
  }
}

async function attack(page) {
  const styled = (css, run) =>
    undone(page, async () => {
      await page.addStyleTag({ content: css });
      return run();
    });
  const wholes = async () => (await whole(page, LARGE)).findings;
  found.attack.high = await styled(LARGE + " .months-cell { height: 90px !important; }", wholes);
  const row = async () => (await whole(page, ROW)).findings;
  found.attack.large = await styled(ROW + " .months-cell__figure { font-size: 40px !important; }", row);
  found.attack.small = await styled(ROW + " .months-cell__figure { font-size: 10px !important; }", row);
  found.attack.halves = await styled(ROW + " tbody tr { display: flex; flex-wrap: wrap; } " + ROW + " .months-cell { flex: 0 0 14%; }", async () => formed(await form(page, ROW), "row"));
  found.attack.seen = await styled(LARGE + " .months-cell__figure { position: static !important; clip-path: none !important; }", async () => formed(await form(page, LARGE), "L"));
  const { years } = await form(page, LARGE);
  found.attack.unheard = await styled(LARGE + " .months-cell__figure { display: none !important; }", async () => {
    await page.evaluate((tile) => document.querySelectorAll(tile + " .months-cell").forEach((cell) => cell.removeAttribute("title")), LARGE);
    return unheard(page, LARGE, years);
  });
  found.attack.pick = await undone(page, async () => {
    await page.evaluate((tile) => document.querySelector(tile + " .months").addEventListener("focusin", (e) => e.stopImmediatePropagation(), true), LARGE);
    return pick(page, LARGE, false);
  });
  found.attack.shade = await styled(ROW + " [data-step] { background: var(--color-text) !important; }", async () => (await shades(page, ROW)).findings);
}

async function attackTrades(page) {
  const [, { tile }] = TRADES;
  for (const [name, css] of [
    ["flat", " .trading > .trading__plot { flex: none !important; height: 60px !important; min-height: 0 !important; }"],
    ["values", " [data-role='plot-value'] { font-size: 90px !important; }"],
    ["pale", " [data-role='plot-bar'] { fill: var(--color-border) !important; }"]
  ]) {
    found.attack[name] = await undone(page, async () => {
      await page.addStyleTag({ content: tile + css });
      return [...(await traded(page, tile, PLOT.L)).findings, ...(await barContrast(page, tile))];
    });
  }
}

(async () => {
  const browser = await launchChromium();
  try {
    for (const { hasTouch = false, ...size } of WINDOWS) {
      const at = size.width + " px";
      const ctx = await context(browser, size.width, "de", { viewport: size, ...(hasTouch ? { hasTouch } : {}) });
      const page = await ctx.newPage();
      try {
        await open(page, args.months);
        await colors(page);
        await eachFont(page, (font) => measure(page, at + " in " + font.name, font.name, size.width));
        if (size.width === 1200 || size.width === 393) await presses(page, at);
        if (size.width === 1200 || size.width === 834 || size.width === 393) {
          for (const tile of [LARGE, ROW]) file("pick", at + ", " + tile, await pick(page, tile, hasTouch));
        }
        if (size.width === 1200 || size.width === 393) await shade(page, at);
        if (size.width === 1200) await attack(page);
        await open(page, args.trades);
        await colors(page);
        await eachFont(page, (font) => trades(page, at + " in " + font.name, font.name, { width: size.width, hasTouch }));
        if (size.width === 1200) await attackTrades(page);
      } catch (error) {
        found.press.push(at + ": " + String(error && error.message).split("\n").slice(0, 12).join(" "));
      }
      await leave(ctx);
    }
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(found) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
