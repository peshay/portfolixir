// „Allokation und Drift“ opened in place (Sprint 43 A2; board 01 ③ of
// `ux-design-2026-12-31-sprint43/`), driven in a real Chromium by
// test/browser/dashboard_drift_test.exs, which boots the endpoint, seeds a
// synthetic tree of three levels, with more rows than a tile holds, and a dashboard with the widget twice, and
// passes the base URL, the dashboard's path and the language cookies as JSON
// in the only argument. LiveViewTest draws no layout, keeps no focus and
// scrolls nothing, so what an operator meets after the press is measured here.
//
// The second of the two widgets is walked, so the page has scrolled to it: at
// 1200 x 900, 834 x 1112 and 951 x 537 beside the sidebar (the grid), 690 x
// 900 (two units) and 393 x 852 (one column), in Inter and in DejaVu Sans
// (fonts.js); and once more in German at 1200 px, whose words are longer and
// whose tile has one height. Findings are filed by case:
//
// - `opens`: a press on a category draws its level in place of the rows and
//   leaves the other widget alone; the focus stands on the way back, in the
//   window and under nothing.
// - `whole`: on every level each row, the line that names the level, the note
//   and the line that counts the rest stand whole inside the tile, over the
//   footer; no figure is cut or leaves its row; nothing is hidden by its
//   color or its opacity; off the grid each button is 44 px each way.
// - `back`: each way back leads to where the page stood when the category was
//   pressed, the focus on that category.
// - `keyboard`: Tab reaches each category in the order it is read and Enter
//   opens it, down to the last level and back, each step with the focus ring.
// - `reader`: a screen reader is told each step: the button by the category's
//   name, the way back by where it leads and described by where it stands, the
//   table by the level's name.
//
// `attack` is the walk's own check: rows too high for the tile, a line under a
// security made transparent, two weights that changed columns, a page that is
// not put back and a level that keeps the focus on the body, each drawn on
// the page and seen named.
//
// With DASHBOARD_DRIFT_SHOTS naming a directory, the walk saves the tile there
// on each level at each window, in the page's own font.
//
// Prints one JSON object on stdout: the findings per case, how many steps each
// case measured (`rows`) and what the attack caught.
"use strict";

const path = require("path");
const { launchChromium } = require("./launch");
const { settle, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { walk, undone } = require("./walk");

const args = JSON.parse(process.argv[2]);
const shots = process.env.DASHBOARD_DRIFT_SHOTS;
const CASES = ["opens", "whole", "back", "keyboard", "reader"];
const found = { rows: {}, attack: {} };
for (const name of CASES) {
  found[name] = [];
  found.rows[name] = 0;
}
const { context, open } = walk(args, found);

const TILE = "#dashboard-allocation-drift-2";
const OTHER = "#dashboard-allocation-drift";
const BACK = TILE + " [data-role='allocation-drift-back']";
const BACK_ID = "dashboard-allocation-drift-back-2";
const WINDOWS = [
  { width: 1200, height: 900 },
  { width: 834, height: 1112 },
  { width: 951, height: 537 },
  { width: 690, height: 900 },
  { width: 393, height: 852 }
];

const opener = (name) => TILE + " [data-role='allocation-drift-open'][title='" + name + "']";
const file = (name, at, findings) => {
  found.rows[name] += 1;
  found[name].push(...findings.map((finding) => at + ": " + finding));
};

// What the two widgets show: the level each names and its rows.
function levels(page) {
  return page.evaluate(
    (tiles) =>
      tiles.map((tile) => {
        const here = document.querySelector(tile + " [data-role='allocation-drift-here'] strong");
        const rows = [...document.querySelectorAll(tile + " [data-role='allocation-drift-row']")];
        return (here ? here.textContent : "top") + ": " + rows.map((row) => row.dataset.name).join(", ");
      }),
    [TILE, OTHER]
  );
}

// Where the focus is: its id, and whether it stands whole in the window with
// nothing over it, and draws a ring.
function focus(page) {
  return page.evaluate(() => {
    const el = document.activeElement;
    const r = el.getBoundingClientRect();
    const at = document.elementFromPoint(r.left + Math.min(r.width / 2, 12), r.top + r.height / 2);
    const s = getComputedStyle(el);
    return {
      id: el.id,
      name: el.title || el.textContent.trim(),
      seen: r.top >= 0 && r.bottom <= innerHeight && at !== null && (el === at || el.contains(at)),
      ring: (s.outlineStyle !== "none" && parseFloat(s.outlineWidth) >= 2) || s.boxShadow !== "none"
    };
  });
}

// What of the tile does not stand whole.
function whole(page) {
  return page.evaluate((selector) => {
    const tile = document.querySelector(selector);
    const wide = tile.querySelector(":scope > .widget__wide");
    const findings = [];
    const foot = tile.querySelector(".widget__foot").getBoundingClientRect();
    const box = tile.getBoundingClientRect();
    const said = (el) => el.textContent.replace(/\s+/g, " ").trim().slice(0, 60);
    const parts = wide.querySelectorAll(
      "[data-role='allocation-drift-level'], tbody > tr, [data-role='allocation-drift-rest'], [data-role='allocation-drift-unlisted'], [data-role='allocation-drift-untargeted'], [data-role='allocation-drift-split'], [data-role='allocation-drift-note']"
    );
    for (const part of parts) {
      const r = part.getBoundingClientRect();
      if (r.height < 1 || !part.checkVisibility({ opacityProperty: true, visibilityProperty: true })) findings.push("not drawn: " + said(part));
      else if (r.bottom > foot.top + 0.5 || r.left < box.left - 0.5 || r.right > box.right + 0.5) {
        findings.push("cut or over the footer by " + Math.round(r.bottom - foot.top) + " px: " + said(part));
      }
      // Each text of the part: whole in the part, inside every box that clips
      // it unless it is a name, and drawn in a color.
      const texts = document.createTreeWalker(part, NodeFilter.SHOW_TEXT);
      while (texts.nextNode()) {
        const el = texts.currentNode.parentElement;
        if (!texts.currentNode.data.trim() || el.closest(".visually-hidden") || !el.checkVisibility()) continue;
        const range = document.createRange();
        range.selectNodeContents(texts.currentNode);
        const t = range.getBoundingClientRect();
        for (let up = el, faint = 1; up !== tile; up = up.parentElement) {
          const s = getComputedStyle(up);
          faint *= Number(s.opacity);
          if (faint < 0.5) findings.push("faint: " + said(part));
          if (faint < 0.5) break;
        }
        if (/rgba\(.*, 0\)|transparent/.test(getComputedStyle(el).color)) findings.push("transparent: " + said(part));
        if (el.closest("[data-name-slot]")) continue;
        if (t.left < r.left - 0.5 || t.right > r.right + 0.5) findings.push("„" + texts.currentNode.data.trim() + "“ leaves its row: " + said(part));
        const holder = el.closest("td, th, button, p, a");
        const h = holder.getBoundingClientRect();
        if (t.right > h.right + 0.5 || t.left < h.left - 0.5) findings.push("„" + texts.currentNode.data.trim() + "“ leaves its cell: " + said(part));
      }
    }
    if (document.querySelector("[data-role='dashboard-grid']").clientWidth < 658) {
      for (const el of wide.querySelectorAll("button, a[href]")) {
        const r = el.getBoundingClientRect();
        if (r.width < 43.5 || r.height < 43.5) findings.push("a target of " + Math.round(r.width) + " x " + Math.round(r.height) + " px: " + said(el));
      }
    }
    // A weight and a drift end where their head ends, on each row.
    const heads = [...wide.querySelectorAll("thead th")];
    for (const row of wide.querySelectorAll("[data-role='allocation-drift-row']")) {
      for (const n of [1, 2, 3, 4]) {
        const [head, cell] = [heads[n], row.children[n]].map((el) => el.getBoundingClientRect().right);
        if (row.children[n].checkVisibility() && Math.abs(head - cell) > 1) findings.push("„" + said(row.children[n]) + "“ stands " + Math.round(head - cell) + " px off „" + said(heads[n]) + "“");
      }
    }
    const cut = [...wide.querySelectorAll("tbody [data-name-slot]")].filter((el) => el.scrollWidth > el.clientWidth + 1 && el.clientWidth < 48);
    if (cut.length > 0) findings.push("a name cut to " + cut.map((el) => el.clientWidth + " px: " + said(el)).join(", "));
    const broken = [...wide.querySelectorAll("tbody [data-name-slot]")].filter((el) => !el.textContent.trim().includes(" ") && el.getBoundingClientRect().height > 1.6 * parseFloat(getComputedStyle(el).lineHeight));
    if (broken.length > 0) findings.push("a word broken: " + broken.map(said).join(", "));
    if (document.documentElement.scrollWidth > innerWidth) findings.push("the page scrolls sideways");
    return { parts: parts.length, findings };
  }, TILE);
}

async function wholeAt(page, at) {
  const { parts, findings } = await whole(page);
  file("whole", at, parts > 2 ? findings : [...findings, "measured only " + parts + " parts"]);
}

async function shot(page, name, width) {
  if (!shots) return;
  await page.locator(TILE).screenshot({ path: path.join(shots, "drift-" + width + "-" + name + ".png") });
}

// Presses `target` where a person sees it and waits for the answer.
async function press(page, target) {
  await page.locator(target).scrollIntoViewIfNeeded();
  const at = await page.evaluate(() => window.scrollY);
  await page.locator(target).click();
  await settle(page);
  return at;
}

// The walk with a pointer through Core and Global, and through Satellite and
// Broad, whose levels hold more securities and more categories than a tile.
async function pointer(page, at, font, width) {
  const [top, other] = await levels(page);
  await wholeAt(page, at + ", top");
  if (font === "Inter") await shot(page, "0-top", width);
  const stood = [];
  for (const [name, level] of [
    ["Core", "Core: Regional, Global"],
    ["Global", "Global: "]
  ]) {
    stood.push([name, await press(page, opener(name))]);
    const [now, beside] = await levels(page);
    const stands = await focus(page);
    file("opens", at + ", " + name, [
      ...(now.startsWith(level) ? [] : ["shows „" + now + "“"]),
      ...(beside === other ? [] : ["the other widget shows „" + beside + "“"]),
      ...(stands.id === BACK_ID ? [] : ["the focus stands on „" + stands.id + "“"]),
      ...(stands.seen ? [] : ["the way back is not seen"])
    ]);
    await wholeAt(page, at + ", " + name);
    if (font === "Inter") await shot(page, name, width);
  }
  for (const [name, scroll] of stood.reverse()) file("back", at + ", " + name, await wayBack(page, name, scroll));
  const [again] = await levels(page);
  file("back", at + ", the top level", again === top ? [] : ["shows „" + again + "“"]);
  for (const name of ["Satellite", "Broad Markets of Emerging and Frontier Regions in One"]) {
    const scroll = await press(page, opener(name));
    await wholeAt(page, at + ", " + name);
    if (font === "Inter") await shot(page, name, width);
    file("back", at + ", " + name, await wayBack(page, name, scroll));
  }
}

// One way back: the focus on the category that was left, the page where it
// stood.
async function wayBack(page, name, scroll) {
  await press(page, BACK);
  return stoodAgain(page, name, scroll);
}

async function stoodAgain(page, name, scroll) {
  const stands = await focus(page);
  const now = await page.evaluate(() => window.scrollY);
  return [
    ...(stands.name === name ? [] : ["the focus stands on „" + (stands.id || "the page") + "“"]),
    ...(Math.abs(now - scroll) <= 1 ? [] : ["the page stands at " + now + ", it stood at " + scroll])
  ];
}

// The same with the keyboard alone: Tab from the tile's head to the category,
// Enter, and Enter again on the way back.
async function keyboard(page, at) {
  await page.locator(TILE + " [data-role='widget-menu'] > summary").focus();
  const reach = async (name) => {
    for (let n = 0; n < 6; n += 1) {
      await page.keyboard.press("Tab");
      if ((await focus(page)).name === name) return true;
    }
    return false;
  };
  for (const name of ["Core", "Global"]) {
    const reached = await reach(name);
    const ring = (await focus(page)).ring;
    await page.keyboard.press("Enter");
    await settle(page);
    const [now] = await levels(page);
    const stands = await focus(page);
    file("keyboard", at + ", " + name, [
      ...(reached ? [] : ["Tab does not reach it"]),
      ...(ring ? [] : ["it draws no focus ring"]),
      ...(now.startsWith(name + ": ") ? [] : ["Enter shows „" + now + "“"]),
      ...(stands.ring ? [] : ["the way back draws no focus ring"])
    ]);
  }
  // The way back stands before the rows: it has the focus on the last level,
  // and is a Shift+Tab per category away once the focus came back to one: to
  // Global, the second by its drift.
  for (const name of ["Global", "Core"]) {
    for (let n = 0; n < 2 && (await focus(page)).id !== BACK_ID; n += 1) await page.keyboard.press("Shift+Tab");
    await page.keyboard.press("Enter");
    await settle(page);
    const stands = await focus(page);
    file("keyboard", at + ", back to " + name, [
      ...(stands.name === name ? [] : ["the focus stands on „" + stands.id + "“"]),
      ...(stands.ring ? [] : ["it draws no focus ring"])
    ]);
  }
}

// What a screen reader is told, by role, name and description.
async function reader(page, at) {
  const tile = page.locator(TILE);
  const findings = [];
  const one = async (what, locator) => {
    const count = await locator.count();
    if (count !== 1) findings.push(count + " of " + what);
  };
  await one("a button „Core“", tile.getByRole("button", { name: "Core", exact: true }));
  await press(page, opener("Core"));
  const back = tile.getByRole("button", { name: "Back to all categories" });
  await one("a way back named by where it leads", back);
  const described = await back.evaluate((el) => (document.getElementById(el.getAttribute("aria-describedby")) || { textContent: "" }).textContent.replace(/\s+/g, " ").trim());
  if (!/^Core · Actual \d[\d.]*% · Target \d[\d.]*%$/.test(described)) findings.push("the way back is described as „" + described + "“");
  await one("a table „Core“", tile.getByRole("table", { name: "Core" }));
  await one("a row headed by the category", tile.getByRole("rowheader", { name: "Global" }));
  await press(page, BACK);
  file("reader", at, findings);
}

// Each rule broken on the page, and what the walk then says.
async function attack(page, width) {
  const styled = async (css, measure) =>
    undone(page, async () => {
      await page.addStyleTag({ content: css });
      return measure();
    });
  const wholes = async () => (await whole(page)).findings;
  const scroll = await press(page, opener("Satellite"));
  if (width === 1200) {
    found.attack.high = await styled(TILE + " tbody tr { height: 90px !important; }", wholes);
    return;
  }
  found.attack.transparent = await styled(TILE + " .drift-hint, " + TILE + " .drift-hint * { color: transparent !important; }", wholes);
  found.attack.column = await styled(TILE + " [data-kind='security'] > td:nth-child(2) { grid-column: 3 !important; } " + TILE + " [data-kind='security'] > td:nth-child(3) { grid-column: 2 !important; }", wholes);
  await page.evaluate(() => {
    window.__scrollTo = window.scrollTo;
    window.scrollTo = () => {};
  });
  await page.evaluate(() => window.__scrollTo({ top: 0, behavior: "instant" }));
  await page.locator(BACK).evaluate((el) => el.click());
  await settle(page);
  found.attack.scroll = await stoodAgain(page, "Satellite", scroll);
  await page.evaluate(() => {
    window.scrollTo = window.__scrollTo;
    document.activeElement.blur();
  });
  found.attack.focus = await stoodAgain(page, "Satellite", 0);
}

(async () => {
  const browser = await launchChromium();
  try {
    for (const size of WINDOWS) {
      const at = size.width + " px";
      const ctx = await context(browser, size.width, "en", { viewport: size });
      const page = await ctx.newPage();
      try {
        await open(page, args.path);
        await eachFont(page, (font) => pointer(page, at + " in " + font.name, font.name, size.width));
        if (size.width === 1200 || size.width === 393) {
          await keyboard(page, at);
          await reader(page, at);
        }
        if (size.width === 1200 || size.width === 393) await attack(page, size.width);
      } catch (error) {
        found.opens.push(at + ": " + String(error && error.message).split("\n").slice(0, 12).join(" "));
      }
      await leave(ctx);
    }
    const ctx = await context(browser, 1200, "de", { viewport: WINDOWS[0] });
    const page = await ctx.newPage();
    try {
      await open(page, args.path);
      await eachFont(page, (font) => pointer(page, "German, 1200 px in " + font.name, font.name, "de"));
    } catch (error) {
      found.opens.push("German: " + String(error && error.message).split("\n").slice(0, 12).join(" "));
    }
    await leave(ctx);
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(found) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
