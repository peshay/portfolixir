// „Dips im Vergleich“ (Sprint 44 W1; board 01 ① of
// `ux-design-2027-01-01-sprint44/`), driven in a real Chromium by
// test/browser/dashboard_dips_test.exs, which boots the endpoint, seeds a
// synthetic index with seven falls and securities with long names, and a
// dashboard with the widget at L and at XL, and passes the base URL, the
// dashboard's path and the language cookies as JSON in the only argument.
// LiveViewTest lays nothing out and keeps no focus, so what stands in the
// tile and where a press leaves the operator is measured here.
//
// Both tiles are walked at 1440, 1200, 951 and, under a finger, 834 px beside
// the sidebar (the grid), 690 (two units) and 393 px (one column), in Inter
// and in DejaVu Sans (fonts.js), in German, whose words are the longer.
// Findings are filed by case:
//
// - `whole`: in both views every row, head and figure stands whole inside the
//   tile, over the footer; a name alone may be cut, never under 48 px, and is
//   whole in its tooltip; no figure leaves its cell; the page does not scroll
//   sideways; a head is 24 px high, and 44 px under a finger, as a phone's
//   switch is.
// - `form`: the falls and the rows a tile draws: six falls at XL, the three
//   newest at L, as many securities as the view has rows, and the foot counts
//   the rest; a phone sets each security's cells under its name, which has the
//   line to itself, and three falls at a time under one head. Every other
//   window, the unfolded phone's beside its menu too, has them in columns on
//   the name's line, and an L's name is never cut under 70 px.
// - `page`: on a phone the XL's other three falls stand one page away, turned to
//   by „Ältere“ and „Neuere“ and by a swipe to the left and to the right, under
//   their own heads and with no row moved; a swipe down the page turns nothing;
//   the page stays when the table is drawn anew; no other window has the
//   buttons.
// - `press`: each switch and each head does what it says: „Erholt“ draws the
//   days, „Ab 10 %“ leaves the dips out, „Katalog“ adds the securities not held,
//   a head sorts its column and says so, the other tile as it was.
// - `keep`: „Ansicht merken“ stands beside an XL's switches and, where their
//   line has no room for it, in the ⋯ menu, as at L; a press says what was
//   kept, leaves the focus beside it, and the page opens with that view.
// - `full`: „Vergrößern“ of the L draws every fall and every security; the
//   page does not scroll, the falls do, by the arrow keys too, a phone's third
//   cut at the edge; the names stay and are whole, as the count does where
//   there is room; a head that takes the focus is not hidden under what stays;
//   the last fall sorts; and „Verkleinern“ leads back.
// - `risk`: the same table on the Risk tab (`args.risk`), over the lists of
//   one window: every switch, a head, „Alle … zeigen“ and a dip chosen in the
//   select, each pressed and seen to do what it says, in both fonts whole, and
//   the page never scrolls sideways.
// - `keyboard`: Tab reaches the heads in the order they are read, Enter sorts,
//   the focus stays on the head pressed with its ring; an entry of the ⋯ menu
//   sends it back to ⋯.
// - `shade`: each figure over its shade holds 4.5:1, light and dark, and a
//   deeper fall is never the paler.
//
// `attack` is the walk's own check: a row too high for the tile, a name column
// too narrow, a shade too strong, a pressed head that loses the focus and a page
// whose cells are not those of its heads, each drawn on the page and seen named.
//
// With DASHBOARD_DIPS_SHOTS naming a directory, the walk saves the tiles there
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
const shots = process.env.DASHBOARD_DIPS_SHOTS;
const CASES = ["whole", "form", "page", "press", "keep", "full", "risk", "keyboard", "shade"];
const found = { rows: {}, attack: {} };
for (const name of CASES) {
  found[name] = [];
  found.rows[name] = 0;
}
const { context, open } = walk(args, found);

const LARGE = "#dashboard-dips";
const EXTRA = "#dashboard-dips-2";
const TILES = [
  ["L", LARGE],
  ["XL", EXTRA]
];
const WINDOWS = [
  { width: 1440, height: 900 },
  { width: 1200, height: 900 },
  { width: 951, height: 537 },
  { width: 834, height: 1112, hasTouch: true },
  { width: 690, height: 900 },
  { width: 393, height: 852 }
];

const file = (name, at, findings) => {
  found.rows[name] += 1;
  found[name].push(...findings.map((finding) => at + ": " + finding));
};
const option = (tile, field, value) => tile + " [data-role='dips-" + field + "'] [phx-value-to='" + value + "']";
const head = (tile, n) => tile + " [data-role='dips-head']:nth-child(" + n + ") button";

// What a tile does not draw whole.
function whole(page, tile) {
  return page.evaluate((selector) => {
    const tile = document.querySelector(selector);
    const findings = [];
    const said = (el) => el.textContent.replace(/\s+/g, " ").trim().slice(0, 50);
    const box = tile.getBoundingClientRect();
    const foot = tile.querySelector(".widget__foot").getBoundingClientRect();
    const rows = [...tile.querySelectorAll(".dips-table tr")].filter((row) => row.checkVisibility());
    for (const row of rows) {
      const r = row.getBoundingClientRect();
      if (r.bottom > foot.top + 0.5) findings.push("a row over the footer by " + Math.round(r.bottom - foot.top) + " px: " + said(row));
    }
    const cells = rows.flatMap((row) => [...row.children]).filter((cell) => cell.checkVisibility());
    for (const cell of cells) {
      const c = cell.getBoundingClientRect();
      if (c.left < box.left - 0.5 || c.right > box.right + 0.5) findings.push("a cell leaves the tile: " + said(cell));
      const texts = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT);
      while (texts.nextNode()) {
        const el = texts.currentNode.parentElement;
        if (!texts.currentNode.data.trim() || el.closest(".visually-hidden")) continue;
        const range = document.createRange();
        range.selectNodeContents(texts.currentNode);
        const t = range.getBoundingClientRect();
        const slot = el.closest("[data-name-slot]");
        if (slot) {
          const titled = slot.title || (slot.closest("[title]") || { title: "" }).title;
          if (t.right > slot.getBoundingClientRect().right + 0.5 && !titled.includes(slot.textContent.trim())) findings.push("a cut name without its tooltip: " + said(slot));
          // A name that stands whole may be short; one cut is never cut to a
          // few letters.
          if (cell.scope === "row" && (slot.scrollWidth > slot.clientWidth + 1 || slot.scrollHeight > slot.clientHeight + 1) && slot.clientWidth < 70) findings.push("a name cut to " + slot.clientWidth + " px: " + said(slot));
          continue;
        }
        if (t.left < c.left - 0.5 || t.right > c.right + 0.5 || t.bottom > c.bottom + 1 || t.top < c.top - 1) findings.push("„" + texts.currentNode.data.trim() + "“ leaves its cell");
      }
    }
    for (const el of tile.querySelectorAll(".widget__head h2, .widget__switch button, .widget__foot-line > * > span")) {
      if (!el.checkVisibility()) continue;
      const r = el.getBoundingClientRect();
      if (r.left < box.left - 0.5 || r.right > box.right + 0.5) findings.push("„" + said(el) + "“ leaves the tile");
    }
    const title = tile.querySelector(".widget__head h2");
    if (title.clientWidth < 60) findings.push("the title is cut to " + title.clientWidth + " px");
    const finger = matchMedia("(pointer: coarse)").matches;
    const grid = document.querySelector("[data-role='dashboard-grid']").clientWidth >= 658;
    for (const el of tile.querySelectorAll(".widget__switch button, .dips-sort")) {
      const r = el.getBoundingClientRect();
      const least = finger && (el.matches(".dips-sort") || !grid) ? 43.5 : 23.5;
      if (el.checkVisibility() && r.height < least) findings.push("a target " + Math.round(r.height) + " px high: " + said(el));
    }
    if (document.documentElement.scrollWidth > document.documentElement.clientWidth) findings.push("the page scrolls sideways");
    return { cells: cells.length, findings };
  }, tile);
}

// What a tile draws: its falls, its securities, its foot and the body's width.
function form(page, tile) {
  return page.evaluate((selector) => {
    const tile = document.querySelector(selector);
    const seen = (query) => [...tile.querySelectorAll(query)].filter((el) => el.checkVisibility());
    return {
      body: tile.querySelector("[data-slot='body']").clientWidth,
      width: tile.clientWidth,
      grid: document.querySelector("[data-role='dashboard-grid']").clientWidth,
      falls: seen("thead [data-key]").length,
      pager: seen("[data-role='dips-pager'] button").map((el) => el.textContent.trim()),
      line: new Set(seen("tbody tr:first-child [data-role='dips-cell']").map((el) => Math.round(el.getBoundingClientRect().left))).size,
      beside: seen("[data-role='dips-row'] th").every((el) => el.getBoundingClientRect().bottom > el.nextElementSibling.getBoundingClientRect().top + 1),
      names: seen("[data-role='dips-row'] [data-name-slot]").map((el) => el.textContent.trim()),
      sorted: seen("th[aria-sort]").map((el) => el.getAttribute("aria-sort") + " " + (el.dataset.key || el.querySelector("button").getAttribute("phx-value-by"))),
      first: tile.querySelector("tbody tr").dataset.role,
      days: seen("[data-role='dips-cell'] small").length,
      foot: seen("[data-role='dips-foot'] > span").map((el) => el.textContent.trim()),
      status: tile.querySelector("[data-role='dips-status']").textContent.trim()
    };
  }, tile);
}

// Each figure's contrast over its shade on the tile's ground, and the shades
// of the falls by their depth.
function shades(page, tile) {
  return page.evaluate((selector) => {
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
    const tile = document.querySelector(selector);
    const grounds = [];
    for (let up = tile; up; up = up.parentElement) grounds.unshift(getComputedStyle(up).backgroundColor);
    const ground = over("white", ...grounds);
    const findings = [];
    const cells = [...tile.querySelectorAll("[data-step]")].filter((el) => el.checkVisibility());
    const steps = {};
    for (const cell of cells) {
      const shade = over("rgb(" + ground.join(",") + ")", getComputedStyle(cell).backgroundColor);
      for (const el of [cell, ...cell.querySelectorAll("span, small")]) {
        const held = ratio(over("rgb(" + shade.join(",") + ")", getComputedStyle(el).color), shade);
        if (held < 4.5) findings.push("„" + el.textContent.trim() + "“ holds " + held.toFixed(2) + ":1 at " + cell.dataset.step);
      }
      steps[cell.dataset.step] = ratio(shade, ground);
    }
    for (const sign of ["fall", "rise"]) {
      const names = Object.keys(steps).filter((step) => step.startsWith(sign)).sort();
      names.forEach((name, n) => n > 0 && steps[name] <= steps[names[n - 1]] && findings.push(name + " is no stronger than " + names[n - 1]));
    }
    return { cells: cells.length, steps: Object.keys(steps).length, findings };
  }, tile);
}

async function press(page, target) {
  await page.locator(target).scrollIntoViewIfNeeded();
  await page.locator(target).click();
  await settle(page);
  await drawn(page);
}

// An entry of the ⋯ menu: the menu opened, then the entry.
async function entry(page, tile, field, value) {
  await page.locator(tile + " [data-role='widget-menu'] > summary").click();
  await press(page, option(tile, field, value));
}

function focused(page) {
  return page.evaluate(() => {
    const el = document.activeElement;
    const s = getComputedStyle(el);
    const r = el.getBoundingClientRect();
    const reach = parseFloat(s.outlineWidth) + parseFloat(s.outlineOffset);
    const body = el.parentElement.closest("[data-role='dips-scroll'], [data-slot='body']");
    const clip = body && body.getBoundingClientRect();
    return {
      clipped: Boolean(clip) && (r.left - reach < clip.left - 0.5 || r.right + reach > clip.right + 0.5 || r.top - reach < clip.top - 0.5),
      id: el.id,
      role: el.getAttribute("role"),
      by: el.getAttribute("phx-value-by"),
      item: el.getAttribute("phx-value-item"),
      ring: (s.outlineStyle !== "none" && parseFloat(s.outlineWidth) >= 2) || s.boxShadow !== "none"
    };
  });
}

async function measure(page, at, font, width) {
  for (const [size, tile] of TILES) {
    for (const mode of ["fall", "recovery"]) {
      const here = at + ", " + size + " " + mode;
      if (await page.locator(option(tile, "mode", mode)).getAttribute("aria-pressed") !== "true") await press(page, option(tile, "mode", mode));
      const { cells, findings } = await whole(page, tile);
      file("whole", here, cells > 11 ? findings : [...findings, "measured only " + cells + " cells"]);
      const drew = await form(page, tile);
      // A phone draws three falls at a time.
      const paged = size === "XL" && drew.grid < 658 && drew.body < 404;
      const falls = size === "XL" && !paged ? 6 : 3;
      const rows = Math.min(mode === "fall" ? 8 : 6, args.securities);
      const line = falls;
      file("form", here, [
        ...(drew.pager.join() === (paged ? "Neuere,Ältere" : "") ? [] : ["offers the pages „" + drew.pager.join() + "“"]),
        ...(drew.falls === falls ? [] : ["draws " + drew.falls + " falls, not " + falls]),
        ...(drew.names.length === rows ? [] : ["draws " + drew.names.length + " securities, not " + rows]),
        ...(drew.line === line ? [] : ["draws " + drew.line + " falls on a line, not " + line]),
        ...(drew.beside === drew.grid >= 658 ? [] : ["draws the figures " + (drew.beside ? "beside" : "under") + " their name"]),
        ...(drew.foot[0] === args.securities - rows + " weitere · in voller Größe" ? [] : ["the foot says „" + drew.foot.join(" · ") + "“"])
      ]);
      if (shots && font === "Inter") await page.locator(tile).screenshot({ path: path.join(shots, "dips-" + width + "-" + size + "-" + mode + ".png") });
    }
    await press(page, option(tile, "mode", "fall"));
  }
}

// The page of falls a tile shows: its heads, its cells, each under its head,
// and where its rows stand.
function shownPage(page, tile) {
  return page.evaluate((selector) => {
    const tile = document.querySelector(selector);
    const seen = (root, query) => [...root.querySelectorAll(query)].filter((el) => el.checkVisibility());
    const left = (el) => Math.round(el.getBoundingClientRect().left);
    const heads = seen(tile, "thead [data-key]");
    const findings = [];
    const rows = seen(tile, "tbody tr");
    for (const row of rows) {
      const cells = seen(row, "[data-role='dips-cell']");
      if (cells.map(left).join() !== heads.map(left).join()) findings.push("cells at " + cells.map(left).join() + " px under heads at " + heads.map(left).join());
      if (cells.map((el) => el.dataset.pageOf).join() !== heads.map((el) => el.dataset.pageOf).join()) findings.push("the cells of page " + cells.map((el) => el.dataset.pageOf).join() + " under the heads of page " + heads.map((el) => el.dataset.pageOf).join());
    }
    return {
      findings: [...new Set(findings)],
      keys: heads.map((el) => el.dataset.key),
      pressed: seen(tile, "[data-role='dips-pager'] button").filter((el) => el.getAttribute("aria-pressed") === "true").map((el) => el.textContent.trim()).join(),
      tops: rows.map((el) => Math.round(el.getBoundingClientRect().top - tile.getBoundingClientRect().top)).join(),
      low: seen(tile, "[data-role='dips-pager'] button").some((el) => el.getBoundingClientRect().height < (matchMedia("(pointer: coarse)").matches ? 43.5 : 23.5))
    };
  }, tile);
}

// A finger drawn over the table by `x` and `y` px.
function swipe(page, tile, x, y) {
  return page.evaluate(([selector, x, y]) => {
    const el = document.querySelector(selector + " tbody [data-role='dips-row'] [data-role='dips-cell']");
    const touch = (dx, dy) => new Touch({ identifier: 1, target: el, clientX: 200 + dx, clientY: 300 + dy });
    const send = (type, at, held) => el.dispatchEvent(new TouchEvent(type, { bubbles: true, cancelable: true, touches: held ? [at] : [], targetTouches: held ? [at] : [], changedTouches: [at] }));
    send("touchstart", touch(0, 0), true);
    send("touchmove", touch(x / 2, y / 2), true);
    send("touchend", touch(x, y), false);
  }, [tile, x, y]);
}

async function pages(page, at) {
  const first = await shownPage(page, EXTRA);
  // Another order has other names on two lines, so its rows may stand elsewhere.
  const step = async (what, words, keys, order = "the same") => {
    await drawn(page);
    const now = await shownPage(page, EXTRA);
    file("page", at + ", " + what, [
      ...now.findings,
      ...(now.low ? ["a button of the pages is too low a target"] : []),
      ...(now.keys.length === 3 && keys(now.keys) ? [] : ["draws the falls " + now.keys.join()]),
      ...(now.pressed === words ? [] : ["„" + now.pressed + "“ is pressed, not „" + words + "“"]),
      ...(now.tops === first.tops || order === "another" ? [] : ["the rows moved from " + first.tops + " to " + now.tops])
    ]);
  };
  const newer = (keys) => keys.join() === first.keys.join();
  const older = (keys) => keys.every((key) => !first.keys.includes(key));
  const button = (n) => EXTRA + " [data-role='dips-pager'] button:nth-child(" + n + ")";
  await step("opened", "Neuere", newer);
  await page.locator(button(2)).click();
  await step("„Ältere“", "Ältere", older);
  await press(page, EXTRA + " .dips-table__name button");
  await step("sorted on the second page", "Ältere", older, "another");
  await press(page, EXTRA + " .dips-table__count button");
  await page.locator(button(1)).click();
  await step("„Neuere“", "Neuere", newer);
  await swipe(page, EXTRA, -120, 10);
  await step("a swipe to the left", "Ältere", older);
  await swipe(page, EXTRA, -120, 10);
  await step("a swipe past the last page", "Ältere", older);
  await swipe(page, EXTRA, 60, 200);
  await step("a finger down the page", "Ältere", older);
  await press(page, option(EXTRA, "depth", "crash"));
  const three = await shownPage(page, EXTRA);
  file("page", at + ", three falls", three.keys.length === 3 && three.pressed === "" ? three.findings : ["draws " + three.keys.length + " falls and the pages „" + three.pressed + "“"]);
  await press(page, option(EXTRA, "depth", "dip"));
  await step("six falls again", "Neuere", newer);
  await swipe(page, EXTRA, -120, 0);
  await swipe(page, EXTRA, 120, 0);
  await step("a swipe to the right", "Neuere", newer);
  found.attack.page = await undone(page, async () => {
    await page.addStyleTag({ content: EXTRA + " tbody [data-page-of='1'] { display: none !important; } " + EXTRA + " tbody [data-page-of='2'] { display: block !important; }" });
    return (await shownPage(page, EXTRA)).findings;
  });
}

// Each control of both tiles pressed once, and what it then draws.
async function presses(page, at) {
  const both = async () => [await form(page, LARGE), await form(page, EXTRA)];
  const [large, extra] = await both();
  const said = async (what, tile, wrong) => {
    const now = await form(page, tile);
    const other = await form(page, tile === LARGE ? EXTRA : LARGE);
    const before = tile === LARGE ? extra : large;
    file("press", at + ", " + what, [
      ...wrong(now),
      ...(now.first === "dips-reference" ? [] : ["the first row is not the benchmark's"]),
      ...(JSON.stringify(other.names) === JSON.stringify(before.names) && JSON.stringify(other.sorted) === JSON.stringify(before.sorted) ? [] : ["the other tile changed"])
    ]);
  };

  await press(page, head(EXTRA, 1));
  await said("the name's head", EXTRA, (now) => [
    ...(now.sorted.join() === "ascending name" ? [] : ["sorted " + now.sorted.join()]),
    ...(now.status === "Sortiert nach Name." ? [] : ["says „" + now.status + "“"])
  ]);
  await press(page, head(EXTRA, 3));
  await said("a fall's head", EXTRA, (now) => [
    ...(/^descending d:/.test(now.sorted.join()) ? [] : ["sorted " + now.sorted.join()]),
    ...(now.status.includes("die höchste Rendite zuerst") ? [] : ["says „" + now.status + "“"])
  ]);
  await press(page, option(EXTRA, "mode", "recovery"));
  await said("„Erholt“", EXTRA, (now) => (now.days > 0 ? [] : ["draws no days"]));
  await press(page, head(EXTRA, 3));
  await said("a fall's head again", EXTRA, (now) => (/^ascending d:/.test(now.sorted.join()) && now.status.includes("die wenigsten Tage") ? [] : ["sorted " + now.sorted.join() + ", says „" + now.status + "“"]));
  await press(page, EXTRA + " .dips-table__count button");
  await said("the count's head", EXTRA, (now) => (now.sorted.join() === "descending count" ? [] : ["sorted " + now.sorted.join()]));
  await press(page, option(EXTRA, "mode", "fall"));
  await press(page, option(EXTRA, "depth", "crash"));
  await said("„Ab 10 %“ in the head", EXTRA, (now) => (now.falls === 3 ? [] : ["draws " + now.falls + " falls"]));
  await press(page, option(EXTRA, "depth", "dip"));
  await press(page, option(EXTRA, "universe", "catalogue"));
  await said("„Katalog“ in the head", EXTRA, (now) => (now.foot.includes("heutiger Katalog") || now.foot[0].startsWith(args.catalogue - now.names.length + " ") ? [] : ["the foot says „" + now.foot.join(" · ") + "“"]));
  await press(page, option(EXTRA, "universe", "held"));

  await entry(page, LARGE, "universe", "catalogue");
  await said("„Katalog“ in the menu", LARGE, (now) => (now.foot[0] === "heutiger Katalog" && now.foot[1].startsWith(args.catalogue - now.names.length + " ") ? [] : ["the foot says „" + now.foot.join(" · ") + "“"]));
  await entry(page, LARGE, "universe", "held");
  await entry(page, LARGE, "depth", "crash");
  await said("„Ab 10 %“ in the menu", LARGE, (now) => (now.falls === 3 && JSON.stringify(now.sorted) === JSON.stringify(large.sorted) ? [] : ["draws " + now.falls + " falls"]));
  await entry(page, LARGE, "depth", "dip");
}

// Where a tile offers „Ansicht merken“: in its head, its ⋯ menu, or nowhere.
function offered(page, tile) {
  return page.evaluate((selector) => {
    const shown = (query) => [...document.querySelectorAll(selector + query + " [data-role='keep-view']")].some((el) => getComputedStyle(el).display !== "none");
    return [shown(" .widget__switch") && "head", shown(" .widget__menu") && "menu"].filter(Boolean).join(" and ") || "nowhere";
  }, tile);
}

// „Ansicht merken“ of both tiles pressed, the page opened again, and the usual
// view kept again the same way.
async function keeps(page, at, width) {
  for (const [mode, words] of [["recovery", "Erholt"], ["fall", "Gefallen"]]) {
    for (const [size, tile] of TILES) {
      const here = at + ", " + size + " kept in „" + words + "“";
      const place = size === "L" || (width > 693 && width < 1200) ? "menu" : "head";
      const findings = [];
      if ((await offered(page, tile)) !== "nowhere") findings.push("„Ansicht merken“ stands on the view it opens with");
      const switches = () => page.evaluate((selector) => [...document.querySelectorAll(selector + " .dips-switch > .segmented-control")].map((el) => Math.round(el.getBoundingClientRect().left)), tile);
      // The title's height, and the head's where the button is in the menu.
      const head = () =>
        page.evaluate(
          ({ selector, menu }) => [" .section-title", ...(menu ? [" > .widget__head"] : [])].map((part) => Math.round(document.querySelector(selector + part).getBoundingClientRect().height)).join(" and "),
          { selector: tile, menu: place === "menu" }
        );
      const stood = await switches();
      const high = await head();
      await press(page, option(tile, "mode", mode));
      const moved = await switches();
      const grown = await head();
      if (grown !== high) findings.push("the title (and the head) stand " + grown + " px high beside „Ansicht merken“, " + high + " without it");
      if (JSON.stringify(moved) !== JSON.stringify(stood)) findings.push("the switches stand at " + moved + " px beside „Ansicht merken“, at " + stood + " without it");
      const stands = await offered(page, tile);
      if (stands !== place) findings.push("„Ansicht merken“ stands in the " + stands + ", not the " + place);
      if (place === "menu") await page.locator(tile + " [data-role='widget-menu'] > summary").click();
      await press(page, tile + (place === "menu" ? " .widget__menu" : " .widget__switch") + " [data-role='keep-view']");
      const said = await page.locator(tile + " [data-role='keep-view-status']").textContent();
      if (said.trim() !== "Ansicht gemerkt: Das Widget öffnet mit „" + words + "“, „Ab 5\u00a0%“.") findings.push("says „" + said.trim() + "“");
      const uid = tile === LARGE ? "" : "-2";
      const back = await focused(page);
      if (back.id !== (place === "menu" ? "widget-menu-dips" : "dashboard-dips-mode-" + mode) + uid) findings.push("the focus stands on „" + back.id + "“");
      if ((await offered(page, tile)) !== "nowhere") findings.push("„Ansicht merken“ stands after the press");
      file("keep", here, findings);
    }
    await open(page, args.path);
    for (const [size, tile] of TILES) {
      const days = (await form(page, tile)).days;
      file("keep", at + ", " + size + " opened again", days > 0 === (mode === "recovery") ? [] : ["does not open with „" + words + "“"]);
    }
  }
}

// The whole table in its region: where its names and its count stand, and
// whether a shade shows through them.
function region(page, root = LARGE) {
  return page.evaluate((selector) => {
    const scroll = document.querySelector(selector + " [data-role='dips-scroll']");
    const box = scroll.getBoundingClientRect();
    const findings = [];
    const sits = (el) => Math.round(el.getBoundingClientRect().left - box.left);
    const names = [...scroll.querySelectorAll("th.dips-table__name")];
    for (const name of names) {
      const r = name.getBoundingClientRect();
      const slot = name.querySelector("[data-name-slot]");
      if (slot && (slot.scrollWidth > slot.clientWidth + 1 || slot.getBoundingClientRect().bottom > r.bottom + 1)) findings.push("a name is cut: " + slot.textContent);
      const ground = getComputedStyle(name).backgroundColor;
      if (/^rgba\(.*, 0(\.\d+)?\)$|^transparent$/.test(ground)) findings.push("a name stands on no ground of its own");
    }
    const counts = [...scroll.querySelectorAll(".dips-table__count")];
    return {
      findings,
      falls: scroll.querySelectorAll("thead [data-key]").length,
      rows: names.length - 2,
      days: scroll.querySelectorAll("[data-role='dips-cell'] small").length,
      sorted: [...scroll.querySelectorAll("th[aria-sort]")].map((el) => el.getAttribute("aria-sort") + " " + (el.dataset.key || "")).join(),
      low: [...document.querySelectorAll(selector + " button")].filter((el) => el.checkVisibility() && el.getBoundingClientRect().height < (matchMedia("(pointer: coarse)").matches ? 43.5 : 23.5)).map((el) => el.textContent.trim()),
      stands: names.map(sits),
      counts: counts.map(sits),
      width: box.width,
      more: scroll.scrollWidth - scroll.clientWidth,
      at: Math.round(scroll.scrollLeft),
      cut: [...scroll.querySelectorAll("thead [data-key]")].some((el) => el.getBoundingClientRect().left < box.right - 12 && el.getBoundingClientRect().right > box.right + 12),
      // Not innerWidth: a phone's grows with what sticks out.
      page: document.documentElement.scrollWidth - document.documentElement.clientWidth
    };
  }, root);
}

// Scrolls the region to its last row and says what does not stay: each head
// stands at the region's top, over the rows, and the region within the window.
// A browser may hold a head the table's row spacing below the top; the rows
// then show above it unless its own shade fills that gap.
async function pinned(page, root) {
  await page.evaluate((selector) => {
    const scroll = document.querySelector(selector + " [data-role='dips-scroll']");
    scroll.scrollIntoView({ block: "center" });
    scroll.scrollTop = scroll.scrollHeight;
  }, root);
  await drawn(page);
  return page.evaluate((selector) => {
    const scroll = document.querySelector(selector + " [data-role='dips-scroll']");
    const box = scroll.getBoundingClientRect();
    const findings = [];
    if (box.height > document.documentElement.clientHeight) findings.push("the table is " + Math.round(box.height) + " px high, so its heads leave the window");
    if (scroll.scrollHeight - scroll.clientHeight > 1 && scroll.scrollTop === 0) findings.push("the rows do not scroll");
    for (const head of scroll.querySelectorAll("thead th")) {
      const r = head.getBoundingClientRect();
      const words = head.textContent.replace(/\s+/g, " ").trim();
      if (r.top < box.top - 1 || r.bottom > box.bottom) findings.push("the head „" + words + "“ has left");
      const shade = getComputedStyle(head).boxShadow.match(/0px (-\d+(?:\.\d+)?)px 0px 0px/);
      if (r.top - box.top > (shade ? -parseFloat(shade[1]) : 0) + 0.5) findings.push("a row shows above the head „" + words + "“");
      const x = r.left + r.width / 2;
      if (x > box.left && x < box.right && !document.elementFromPoint(x, r.top + r.height / 2)?.closest("thead")) findings.push("a row stands over the head „" + words + "“");
    }
    scroll.scrollTop = 0;
    return findings;
  }, root);
}

async function full(page, at, width) {
  const step = async (what, wrong) => file("full", at + ", " + what, wrong);
  // Under a finger on the grid the icon yields to the ⋯ menu's entry.
  const icon = await page.locator("#widget-full-open-dips").isVisible();
  if (!icon) await page.locator(LARGE + " [data-role='widget-menu'] > summary").click();
  await press(page, icon ? "#widget-full-open-dips" : "#widget-full-menu-dips");
  await page.waitForSelector(LARGE + " [data-role='dips-scroll']");
  const before = await region(page);
  await step("opened", [
    ...before.findings,
    ...(before.falls === 7 ? [] : ["draws " + before.falls + " falls"]),
    ...(before.rows === args.securities ? [] : ["draws " + before.rows + " securities of " + args.securities]),
    ...(before.page > 0 ? ["the page scrolls sideways by " + before.page + " px"] : []),
    ...(width < 1000 && before.more <= 0 ? ["the falls do not scroll"] : []),
    ...(width < 480 && !before.cut ? ["no fall is cut at the edge, so nothing shows that more follow"] : [])
  ]);

  await page.locator(head(LARGE, 1)).focus();
  await page.keyboard.press("Shift+Tab");
  const ring = await focused(page);
  for (let n = 0; n < 30; n += 1) await page.keyboard.press("ArrowRight");
  await page.waitForFunction((selector) => {
    const el = document.querySelector(selector + " [data-role='dips-scroll']");
    return el.scrollLeft >= el.scrollWidth - el.clientWidth - 1;
  }, LARGE);
  const after = await region(page);
  await step("scrolled by the arrow keys", [
    ...(ring.role === "region" && ring.ring ? [] : ["Shift+Tab from the first head shows no ring around the region"]),
    ...(JSON.stringify(after.stands.map((x) => Math.abs(x - before.stands[0]) <= 1)).includes("false") ? ["the names moved"] : []),
    ...(before.width >= 640 && Math.abs(after.counts[1] - before.counts[1]) > 1 ? ["the count moved"] : []),
    ...(before.more > 0 && after.at === 0 ? ["nothing scrolled"] : [])
  ]);

  const down = await pinned(page, LARGE);
  await step("scrolled to the last security", down);

  const last = LARGE + " thead [data-key]:nth-last-child(2) button";
  const first = LARGE + " thead [data-key]:nth-child(2) button";
  for (const target of [first, last]) {
    // The page's own bars out of the way: what hides a head here is its table's.
    await page.evaluate((selector) => document.querySelector(selector + " thead").scrollIntoView({ block: "center" }), LARGE);
    await page.locator(target).focus();
    await drawn(page);
    const hidden = await page.evaluate(([selector, head]) => {
      const el = document.querySelector(head);
      const r = el.getBoundingClientRect();
      const over = [r.left + 2, r.left + r.width / 2, r.right - 2].map((x) => document.elementFromPoint(x, r.top + r.height / 2));
      return over.some((hit) => el.contains(hit)) ? null : el.textContent.replace(/\s+/g, " ").trim();
    }, [LARGE, target]);
    await step("a head focused", hidden ? ["„" + hidden + "“ stands under what stays"] : []);
  }
  await press(page, last);
  const sorted = await form(page, LARGE);
  await step("the last fall pressed", /^descending d:/.test(sorted.sorted.join()) && sorted.names.length === args.securities ? [] : ["sorted " + sorted.sorted.join()]);
  if (shots) await page.locator(LARGE).screenshot({ path: path.join(shots, "dips-" + width + "-full.png") });

  await press(page, "#widget-full-close-dips");
  const back = await form(page, LARGE);
  await step("„Verkleinern“", back.falls === 3 && back.sorted.join() === "descending count" ? [] : ["draws " + back.falls + " falls, sorted " + back.sorted.join()]);
}

// The Risk tab's section: its comparison, then the lists of one window.
async function risk(page, at, width) {
  const root = "[data-role='dips-section']";
  await open(page, args.risk);
  await page.waitForSelector(root + " [data-role='dips-table']");
  const step = async (what, wrong) => {
    const now = await region(page, root);
    file("risk", at + ", " + what, [
      ...now.findings,
      ...now.low.map((label) => "„" + label + "“ is too low a target"),
      ...(now.page > 0 ? ["the page scrolls sideways by " + now.page + " px"] : []),
      ...wrong(now)
    ]);
  };
  await eachFont(page, (font) => step("opened in " + font.name, (now) => (now.falls === 7 && now.rows === 10 ? [] : ["draws " + now.falls + " falls and " + now.rows + " securities"])));
  if (shots) await page.locator("#risk-crashes").screenshot({ path: path.join(shots, "risk-" + width + ".png") });
  await press(page, option(root, "mode", "recovery"));
  await step("„Erholt“", (now) => (now.days > 0 ? [] : ["draws no days"]));
  await press(page, option(root, "depth", "crash"));
  await step("„Ab 10 %“", (now) => (now.falls === 3 ? [] : ["draws " + now.falls + " falls"]));
  await press(page, root + " thead [data-key]:nth-child(2) button");
  await step("a fall's head", (now) => (/^descending d:/.test(now.sorted) ? [] : ["sorted " + now.sorted]));
  await press(page, option(root, "universe", "catalogue"));
  const all = root + " [data-role='dips-all']";
  await step("„Katalog“", () => []);
  const offers = (await page.locator(all).textContent()).trim();
  await press(page, all);
  await step("„" + offers + "“", (now) => (offers === "Alle " + args.catalogue + " Wertpapiere zeigen" && now.rows === args.catalogue ? [] : ["draws " + now.rows + " securities"]));
  const down = await pinned(page, root);
  await step("scrolled to the last security", () => down);
  const line = "[data-role='crash-window']";
  const before = await page.locator(line).textContent();
  const dip = await page.locator("#crash-window optgroup option").first().getAttribute("value");
  await page.locator("#crash-window").selectOption(dip);
  await settle(page);
  await drawn(page);
  const after = await page.locator(line).textContent();
  file("risk", at + ", a dip chosen", !/\bDip\b/.test(before) && /\bDip\b/.test(after) ? [] : ["the window's line says „" + after.replace(/\s+/g, " ").trim() + "“"]);
}

async function keyboard(page, at) {
  const key = "dips-2";
  await page.locator(EXTRA + " [data-role='widget-menu'] > summary").focus();
  const order = [];
  const clipped = [];
  const heads = (await form(page, EXTRA)).falls + 2;
  for (let n = 0; n < heads; n += 1) {
    await page.keyboard.press("Tab");
    const at = await focused(page);
    if (at.item === key && at.by) order.push(at.by);
    if (at.clipped) clipped.push("the ring of " + at.by + " is clipped");
  }
  file("keyboard", at + ", Tab", [...(order.length === heads && order[0] === "name" && order[heads - 1] === "count" ? [] : ["reaches " + order.join(", ")]), ...clipped]);
  await page.locator(head(EXTRA, 1)).focus();
  await page.keyboard.press("Tab");
  await page.keyboard.press("Enter");
  await settle(page);
  const sorted = (await form(page, EXTRA)).sorted.join();
  const stands = await focused(page);
  file("keyboard", at + ", Enter on a fall", [
    ...(sorted === "descending " + stands.by ? [] : ["sorted " + sorted]),
    ...(stands.item === key ? [] : ["the focus stands on „" + stands.id + "“"]),
    ...(stands.ring ? [] : ["the head draws no focus ring"])
  ]);
  await press(page, EXTRA + " .dips-table__count button");

  await page.locator(LARGE + " [data-role='widget-menu'] > summary").focus();
  await page.keyboard.press("Enter");
  await page.locator(option(LARGE, "depth", "crash")).focus();
  await page.keyboard.press("Enter");
  await settle(page);
  const back = await focused(page);
  file("keyboard", at + ", an entry of ⋯", back.id === "widget-menu-dips" ? [] : ["the focus stands on „" + back.id + "“"]);
  await entry(page, LARGE, "depth", "dip");
}

async function shade(page, at) {
  for (const scheme of ["light", "dark"]) {
    await page.emulateMedia({ colorScheme: scheme });
    await drawn(page);
    for (const [size, tile] of TILES) {
      const { steps, findings } = await shades(page, tile);
      file("shade", at + ", " + scheme + ", " + size, steps > 2 ? findings : [...findings, "measured only " + steps + " shades"]);
    }
  }
  await page.emulateMedia({ colorScheme: "light" });
}

async function attack(page) {
  const styled = (css, run) =>
    undone(page, async () => {
      await page.addStyleTag({ content: css });
      return run();
    });
  const wholes = async () => (await whole(page, EXTRA)).findings;
  found.attack.high = await styled(EXTRA + " tbody tr > * { height: 60px !important; }", wholes);
  found.attack.narrow = await styled(EXTRA + " .dips-table__name { width: 30px !important; }", wholes);
  found.attack.shade = await styled(EXTRA + " [data-step] { background: " + "var(--color-text) !important; }", async () => (await shades(page, EXTRA)).findings);
  await page.locator(head(EXTRA, 2)).focus();
  await page.evaluate(() => document.activeElement.blur());
  found.attack.focus = (await focused(page)).item === null ? ["the focus stands on the page"] : [];
}

(async () => {
  const browser = await launchChromium();
  try {
    for (const { hasTouch = false, ...size } of WINDOWS) {
      const at = size.width + " px";
      const ctx = await context(browser, size.width, "de", { viewport: size, ...(hasTouch ? { hasTouch } : {}) });
      const page = await ctx.newPage();
      try {
        await open(page, args.path);
        await eachFont(page, (font) => measure(page, at + " in " + font.name, font.name, size.width));
        if (size.width === 1200 || size.width === 393) await presses(page, at);
        if (size.width === 393) await pages(page, at);
        if (size.width === 1200 || size.width === 951 || size.width === 393) await keeps(page, at, size.width);
        if (size.width === 1200 || size.width === 834 || size.width === 393) await full(page, at, size.width);
        if (size.width === 1200) {
          await keyboard(page, at);
          await shade(page, at);
          await attack(page);
        }
        if (size.width === 1200 || size.width === 834 || size.width === 393) await risk(page, at, size.width);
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
