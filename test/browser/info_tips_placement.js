// Where an ⓘ panel opens, driven in a real Chromium by
// test/browser/info_tips_placement_test.exs, which boots the endpoint and
// passes the base URL and the ids it seeded as JSON in the only argument.
// LiveViewTest runs no client script, so the measured placement
// (`window.Portfolixir.placeInfoTip`) is checked here.
//
// Each case opens one ⓘ and asserts its open panel lies inside the box it
// can be read in: the nearest ancestor that clips it (a dialog's scrolling
// body, issue V2 of the stacked PR's closing act), and below the sticky top
// bar outside a dialog (the closing act's Lane I finding), each within the
// viewport.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "errors":
// ["..."]}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function ready(page, path) {
  await visit(page, base + path);
  await page.waitForSelector("[data-phx-main].phx-connected");
}

// Opens the ⓘ, waits for its panel, and returns the panel's rect beside the
// box it must stay inside (half a pixel of rounding allowed).
async function openAndMeasure(page, tipSelector) {
  await page.waitForSelector(tipSelector + " > summary");
  await page.click(tipSelector + " > summary");
  await page.waitForFunction((s) => document.querySelector(s).open, tipSelector);
  // The placement runs on the toggle event; one frame later it has landed.
  await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));

  return page.evaluate((s) => {
    const tip = document.querySelector(s);
    const panel = tip.querySelector("p[role='tooltip']") || tip.querySelector("p");
    const r = panel.getBoundingClientRect();
    const box = {
      top: 0,
      left: 0,
      right: document.documentElement.clientWidth,
      bottom: document.documentElement.clientHeight,
      clip: "viewport"
    };
    for (let el = tip.parentElement; el && el !== document.body; el = el.parentElement) {
      const style = getComputedStyle(el);
      if (style.overflowX !== "visible" || style.overflowY !== "visible") {
        const c = el.getBoundingClientRect();
        box.top = Math.max(box.top, c.top);
        box.left = Math.max(box.left, c.left);
        box.right = Math.min(box.right, c.right);
        box.bottom = Math.min(box.bottom, c.bottom);
        box.clip = el.className || el.tagName;
        break;
      }
    }
    const topbar = document.querySelector(".topbar");
    if (topbar && !tip.closest("dialog")) {
      box.top = Math.max(box.top, topbar.getBoundingClientRect().bottom);
    }
    return {
      panel: { top: r.top, left: r.left, right: r.right, bottom: r.bottom },
      box,
      place: tip.getAttribute("data-place")
    };
  }, tipSelector);
}

function assertInside(label, measured) {
  const { panel, box } = measured;
  const inside =
    panel.top >= box.top - 0.5 &&
    panel.left >= box.left - 0.5 &&
    panel.right <= box.right + 0.5;
  check(inside, label + ": the panel leaves its box " + JSON.stringify(measured));
}

// V2: the external flows' ⓘ inside the depot merge preview's dialog.
// Before it, the accounts table's own two ⓘ, in its head: shown at 1280 px,
// and at 390 px, where the head is hidden from the eye alone and the rows
// carry their own copies, out of the tab order (Sprint 19 U5).
async function mergeDialog(browser) {
  const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
  await ready(page, "/portfolios");
  for (const [width, shown] of [[390, 0], [1280, 2]]) {
    await page.setViewportSize({ width, height: 900 });
    await settle(page);
    const drawn = await page.$$eval("#accounts-table thead details.metric-tooltip", (tips) => tips.filter((tip) => tip.getClientRects().length > 0).length);
    check(drawn === shown, "the accounts table's head at " + width + ": " + drawn + " of its ⓘ are drawn, not " + shown);
  }
  await page.click("#account-kebab-" + args.source_id);
  await page.click("#account-row-menu-" + args.source_id + " [data-role='menu-merge']");
  await page.check("#merge-target-" + args.target_id);
  await page.waitForSelector("#merge-dialog [data-role='merge-continue']:not([disabled])");
  await page.click("#merge-dialog [data-role='merge-continue']");
  await page.waitForSelector("#merge-dialog [data-role='merge-flows']");

  const tip = "#merge-dialog [data-role='merge-flows'] details.metric-tooltip";
  assertInside("the merge dialog's external flows ⓘ at 1280", await openAndMeasure(page, tip));

  // Escape closes the ⓘ alone (#1342): the dialog around it answers its next
  // click, which the server reads after a close the key would have asked for.
  await page.keyboard.press("Escape");
  await page.waitForFunction((s) => !document.querySelector(s).open, tip, { timeout: 5000 }).catch(() => {
    throw new Error("Escape left the merge dialog's ⓘ open");
  });
  await page
    .click("#merge-dialog [data-role='merge-back']", { timeout: 5000 })
    .then(() => page.waitForSelector("#merge-target-" + args.target_id, { timeout: 5000 }))
    .catch(() => {
      throw new Error("Escape on the merge dialog's ⓘ closed the dialog");
    });
  await leave(page);
}

// Lane I: a heading's ⓘ near the top of the page, under the top bar.
async function headingNearTop(browser, path, tip, viewport, label) {
  const page = await browser.newPage({ viewport });
  await ready(page, path);
  assertInside(label, await openAndMeasure(page, tip));
  await leave(page);
}

// A section's ⓘ, on Risk's "Own rules": beside its heading, its panel inside
// a phone's screen and as wide as its rule says where a screen has the room
// (UX-DR11, Sprint 22 U1).
async function sectionHeading(browser) {
  const tip = "#policy-rules .section-title details.metric-tooltip";
  const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
  await ready(page, "/risk");
  assertInside("Risk's Own rules ⓘ at 390", await openAndMeasure(page, tip));
  await page.setViewportSize({ width: 1280, height: 900 });
  await settle(page);
  const wide = await page.$eval(tip, (el) => {
    const heading = el.closest(".section-title").querySelector("h2, h3").getBoundingClientRect();
    const mark = el.querySelector("summary").getBoundingClientRect();
    return {
      beside: mark.left >= heading.right - 0.5 && mark.top < heading.bottom && heading.top < mark.bottom,
      width: el.querySelector("p").getBoundingClientRect().width
    };
  });
  check(wide.beside, "Risk's Own rules ⓘ at 1280: it does not stand beside its heading");
  check(wide.width === 26 * 16, "Risk's Own rules ⓘ at 1280: its panel is " + wide.width + " px wide");
  await leave(page);
}

// PR 2's closing act (board ux-design-2026-11-12-sprint29/06 ⑬): a
// section's ⓘ on its basis line (Wealth's positions at 390 px) opens under
// its line, so it never covers the sentence it explains; where the window
// has no room under the line, it opens above, as every other ⓘ does.
async function basisLine(browser) {
  const tip = "[data-role='positions-basis'] details.metric-tooltip";
  const lineOf = (page) =>
    page.evaluate((s) => {
      const r = document.querySelector(s).closest(".summary-basis").getBoundingClientRect();
      return { top: r.top, bottom: r.bottom, docBottom: r.bottom + window.scrollY };
    }, tip);
  const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
  await ready(page, "/portfolio");
  await page.waitForSelector(tip);
  // The page's figures land after it connects and move the line: placed
  // once they have.
  await settle(page);
  await page.evaluate((s) => document.querySelector(s).scrollIntoView({ block: "center" }), tip);
  await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));
  const open = await openAndMeasure(page, tip);
  const line = await lineOf(page);
  check(
    open.place === "below" && open.panel.top >= line.bottom - 0.5,
    "Wealth's positions ⓘ at 390: the panel does not open under its line " + JSON.stringify({ open, line })
  );
  assertInside("Wealth's positions ⓘ at 390", open);
  await page.click(tip + " > summary");

  // No room under the line: from the page's top, a window whose content
  // ends 12 px under it (scrolling there depends on how long the page
  // below is). Since Sprint 31 D7 the compact window's tab bar covers the
  // foot of the window, so the window is that much taller.
  const tabBar = await page.evaluate(() => document.getElementById("app-tabbar").getBoundingClientRect().height);
  await page.evaluate(() => window.scrollTo(0, 0));
  await page.setViewportSize({ width: 390, height: Math.round(line.docBottom + 12 + tabBar) });
  await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));
  const above = await openAndMeasure(page, tip);
  const lineNow = await lineOf(page);
  check(
    above.place !== "below" && above.panel.bottom <= lineNow.bottom + 0.5,
    "Wealth's positions ⓘ without room below: the panel does not open above " + JSON.stringify({ above, lineNow })
  );
  await leave(page);
}

// Cash flow's ⓘ on a phone, on each of its facets: below the top bar, and at
// least 1 rem off both edges of the screen (#1336).
async function cashFlowFacets(browser) {
  const tip = "details.metric-tooltip[data-role='facet-info']";
  const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
  await ready(page, "/cashflow");
  const facets = await page.$$eval("[data-role='cashflow-facets'] a", (els) => els.map((el) => el.getAttribute("href")));
  check(facets.length === 4, "Cash flow has the facets " + JSON.stringify(facets));
  for (const facet of facets) {
    const link = "[data-role='cashflow-facets'] a[href='" + facet + "']";
    await page.click(link);
    await page.waitForSelector(link + "[aria-current='true']");
    await settle(page);
    const open = await openAndMeasure(page, tip);
    assertInside("the ⓘ of " + facet + " at 390", open);
    check(
      open.panel.left >= 15.5 && open.panel.right <= open.box.right - 15.5,
      "the ⓘ of " + facet + " at 390 touches an edge " + JSON.stringify(open)
    );
    await page.click(tip + " > summary");
  }
  await leave(page);
}

// Every case runs, so a failure names each box an ⓘ leaves.
(async () => {
  const browser = await launchChromium();
  const cases = [
    () => mergeDialog(browser),
    () =>
      headingNearTop(
        browser,
        "/snapshots",
        "[data-role='snapshots-info']",
        { width: 1280, height: 900 },
        "Snapshots' heading ⓘ at 1280"
      ),
    () => sectionHeading(browser),
    () => basisLine(browser),
    () => cashFlowFacets(browser)
  ];
  const errors = [];
  try {
    for (const run of cases) {
      try {
        await run();
      } catch (error) {
        errors.push(String(error && error.message));
      }
    }
  } finally {
    await leave(browser);
  }
  const result = errors.length === 0 ? { ok: true } : { ok: false, errors };
  process.stdout.write(JSON.stringify(result) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
