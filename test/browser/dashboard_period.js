// The dashboard's period, remembered per browser and kept across
// dashboards (ADR-0062 §5, §6; idea board ux-design-2026-11-21-idea-i56
// 05, A; Sprint 31 D5), driven in a real Chromium by
// test/browser/dashboard_period_test.exs, which boots the endpoint, seeds
// three stored dashboards and passes the base URL and their paths as JSON in
// the only argument. LiveViewTest runs no client script, so this is where
// the PeriodMemory hook's storage under `dashboard.period` is read, and
// where the compact class's period strip is measured. The view a section
// „Wertentwicklung“ keeps is pressed here too (Sprint 43 V2): the other
// thing a dashboard opens with, on a third stored dashboard.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "..."}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;
const [alpha, beta, kept] = args.paths;
const DESKTOP = { width: 1200, height: 800 };
const PHONE = { width: 393, height: 852 };
const KEY = "dashboard.period";

function check(condition, message) {
  if (!condition) throw new Error(message);
}

// Every read and write of the period's key throws, as in a browser whose
// site data is blocked; only that key, so the LiveView client still connects.
function blockStorage() {
  const getItem = Storage.prototype.getItem;
  const setItem = Storage.prototype.setItem;
  Storage.prototype.getItem = function (key) {
    if (key === "dashboard.period") throw new DOMException("blocked", "SecurityError");
    return getItem.call(this, key);
  };
  Storage.prototype.setItem = function (key, value) {
    if (key === "dashboard.period") throw new DOMException("blocked", "SecurityError");
    return setItem.call(this, key, value);
  };
}

// Opens `path` as a fresh page (a new LiveView mount) and waits until it is
// connected and its loads have landed: a kept period the page asked for has been
// answered by then, so one that is not to come shows its absence.
async function open(page, path) {
  await visit(page, base + path);
  await settle(page);
}

// The active period as the bar names it (Sprint 32 T4: a chip of the
// quick choice is pressed only for a period the quick choice holds).
function pressed(page) {
  return page.evaluate(() => document.querySelector("[data-role='period-menu-root']").dataset.activePeriod);
}

// Waits until the address names `period` (none for 1J), the bar names
// it and the performance widget follows it.
async function onPeriod(page, path, period, tag) {
  try {
    await page.waitForFunction(
      ([p, period, tag]) => {
        const named = new URLSearchParams(location.search).get("period");
        const root = document.querySelector("[data-role='period-menu-root']");
        const perf = document.querySelector("[data-widget-kind='performance'] [data-role='widget-period']");
        return (
          location.pathname === p &&
          named === (period === "1y" ? null : period) &&
          root !== null &&
          root.dataset.activePeriod === period &&
          perf !== null &&
          perf.textContent.trim() === tag
        );
      },
      [path, period, tag],
      { timeout: 10000 }
    );
  } catch (_) {
    const at = await page.evaluate(() => location.href);
    throw new Error(path + " did not show the period " + period + ": at " + at + ", pressed " + (await pressed(page)));
  }
}

// A chip of the quick choice where the bar shows one, else the menu's
// button and the period in the menu (Sprint 32 T4).
async function pick(page, period) {
  const chip = "[data-role='dashboard-period'] button[data-period='" + period + "']";
  if ((await page.$(chip)) !== null) {
    await page.click(chip);
  } else {
    await page.click("[data-role='period-menu-toggle']");
    await page.click("[data-role='period-option'][data-period='" + period + "']");
  }
}

// --- S43 V2 begin ---
// The view a section „Wertentwicklung“ keeps („Ansicht merken“; ADR-0062's
// amendment of 2026-12-31, point 3), pressed: LiveViewTest sends what the
// markup says, so only here is a control that a browser cannot press seen.
const SECTION = "#dashboard-performance-section";
const KEEP = "[data-role='keep-view']";

// The figure and the level the section `id` shows pressed.
function shown(page, id) {
  return page.evaluate((id) => {
    const of = (role) => document.querySelector(id + " [data-role='" + role + "'] [aria-pressed='true']");
    return of("chart-series").getAttribute("phx-value-mode") + " " + of("performance-level").getAttribute("phx-value-to");
  }, id);
}

// The value or the return beside the chart, then the level in the ⋯ menu,
// which closes with the press: „Ansicht merken“ is in it when it opens again.
async function switchTo(page, id, mode, level) {
  await page.click(id + " [data-role='chart-series'] button[phx-value-mode='" + mode + "']");
  await settle(page);
  await openMenu(page, id);
  await page.click(id + " [data-role='performance-level'] button[phx-value-to='" + level + "']");
  await page.waitForSelector(id + " " + KEEP, { timeout: 10000, state: "attached" });
  await settle(page);
}

async function openMenu(page, id) {
  await page.click(id + " .widget__menu > summary");
  await page.waitForSelector(id + " .widget__menu[open] .widget__menu-panel");
}

// Presses „Ansicht merken“ of the section `id` with `press` and waits until
// the button has left and its status line has said what was kept.
async function keep(page, id, press, said) {
  await press();
  await page.waitForFunction(
    ([id, keep]) =>
      document.querySelector(id + " " + keep) === null &&
      document.querySelector(id + " [data-role='keep-view-status']").textContent.trim() !== "",
    [id, KEEP],
    { timeout: 10000 }
  );
  await settle(page);
  const after = await page.evaluate(
    (id) => ({
      said: document.querySelector(id + " [data-role='keep-view-status']").textContent.trim(),
      focus: document.activeElement.id
    }),
    id
  );
  check(after.said === said, id + " said „" + after.said + "“ for „" + said + "“");
  return after.focus;
}

// „Ansicht merken“ in the open ⋯ menu: whole inside the section, as high as
// `least`, its words on one line, nothing over it, and the page no wider than
// the window; the one switch in sight stays inside the section too.
async function keepStands(page, id, least, where) {
  await openMenu(page, id);
  const m = await page.evaluate(
    ([id, keep]) => {
      const box = (el) => {
        const { left, right, top, bottom, height } = el.getBoundingClientRect();
        return { left, right, top, bottom, height };
      };
      const section = document.querySelector(id);
      const button = section.querySelector(keep);
      button.scrollIntoView({ block: "center" });
      const range = document.createRange();
      range.selectNodeContents(button);
      const b = box(button);
      const top = document.elementFromPoint((b.left + b.right) / 2, (b.top + b.bottom) / 2);
      return {
        section: box(section),
        button: b,
        words: range.getClientRects().length,
        reached: top === button,
        series: box(section.querySelector("[data-role='chart-series']")),
        page: document.documentElement.scrollWidth - document.documentElement.clientWidth
      };
    },
    [id, KEEP]
  );
  console.error("„Ansicht merken“ " + where + ": " + JSON.stringify(m));
  check(m.page <= 0, where + ": the page scrolls sideways by " + m.page + " px");
  check(m.button.height >= least, where + ": the button is " + m.button.height + " px high, under " + least);
  check(m.words === 1, where + ": the button's words stand on " + m.words + " lines");
  check(m.reached, where + ": something covers the button");
  for (const [what, o] of [["the button", m.button], ["the switch", m.series]])
    check(o.left >= m.section.left && o.right <= m.section.right, where + ": " + what + " leaves its section");
  await page.click(id + " .widget__menu > summary");
}

async function keptViews(browser, errors) {
  const second = SECTION + "-2";
  const context = await browser.newContext({ viewport: DESKTOP });
  const page = await context.newPage();
  page.on("pageerror", (error) => errors.push(String(error && error.message)));
  await open(page, kept);
  check((await page.$(KEEP)) === null, "the button stands before a switch was pressed");

  // A switch alone stores nothing: the page opens again as before.
  await switchTo(page, SECTION, "value", "category");
  await open(page, kept);
  check((await shown(page, SECTION)) === "ttwror total", "a switch alone was stored: " + (await shown(page, SECTION)));

  // Pressed with the pointer.
  await switchTo(page, SECTION, "value", "category");
  await keepStands(page, SECTION, 24, DESKTOP.width + " px");
  await keep(
    page,
    SECTION,
    async () => {
      await openMenu(page, SECTION);
      await page.click(SECTION + " " + KEEP);
    },
    "View kept: the section opens with Value (EUR), Categories."
  );

  // Pressed with the keyboard, the next stop after the last level; the
  // focus goes back to the menu's button.
  await switchTo(page, second, "ttwror", "security");
  await page.focus(second + " .widget__menu > summary");
  await page.keyboard.press("Enter");
  await page.waitForSelector(second + " .widget__menu[open]");
  await page.focus(second + " [data-role='performance-level'] button:last-child");
  await page.keyboard.press("Tab");
  const reached = await page.evaluate(() => document.activeElement.dataset.role);
  check(reached === "keep-view", "Tab after the levels reached " + reached + ", not the button");
  const focus = await keep(
    page,
    second,
    () => page.keyboard.press("Enter"),
    "View kept: the section opens with % (TTWROR), Securities."
  );
  check(focus === "widget-menu-performance-2", "after the button left, the focus is on #" + focus);
  await leave(context);

  // Another device: each section opens with its own view, and the
  // figure drawn is the kept level's.
  const phone = await browser.newContext({ viewport: PHONE, hasTouch: true });
  const other = await phone.newPage();
  other.on("pageerror", (error) => errors.push(String(error && error.message)));
  await open(other, kept);
  check((await shown(other, SECTION)) === "value category", "the first section opens with " + (await shown(other, SECTION)));
  check((await shown(other, second)) === "ttwror security", "the second section opens with " + (await shown(other, second)));
  check((await other.$(SECTION + " figure[data-level='category']")) !== null, "the kept level's figure is not drawn");
  check((await other.$(KEEP)) === null, "the button stands on a page that shows the kept views");

  // In German, whose words are the longer ones, at the widths the head
  // changes its form at; 1000 px leaves the grid its narrowest section.
  await open(other, kept + "?locale=de");
  await switchTo(other, SECTION, "value", "security");
  const label = await other.textContent(SECTION + " " + KEEP);
  check(label.trim() === "Ansicht merken", "the button reads „" + label.trim() + "“");
  for (const [width, least] of [[393, 44], [600, 44], [834, 24], [1000, 24], [1024, 24]]) {
    await other.setViewportSize({ width, height: 852 });
    await settle(other);
    await keepStands(other, SECTION, least, width + " px");
  }
  await leave(phone);
}
// --- S43 V2 end ---

(async () => {
  const browser = await launchChromium();
  try {
    const errors = [];

    // A pick is remembered and kept on another dashboard opened fresh.
    const context = await browser.newContext({ viewport: DESKTOP });
    const page = await context.newPage();
    page.on("pageerror", (error) => errors.push(String(error && error.message)));

    await open(page, alpha);
    await onPeriod(page, alpha, "1y", "follows · 1Y");
    await pick(page, "3m");
    await onPeriod(page, alpha, "3m", "follows · 3M");
    const stored = await page.evaluate((key) => window.localStorage.getItem(key), KEY);
    check(stored === JSON.stringify({ period: "3m" }), "the pick was not kept under " + KEY + ": " + stored);

    await open(page, beta);
    await onPeriod(page, beta, "3m", "follows · 3M");
    // The pinned widget keeps its own period whatever the top bar says.
    const pinned = await page.evaluate(
      () => document.querySelector("[data-widget-kind='movers'] [data-role='widget-period']").textContent.trim()
    );
    check(pinned === "own: Max → 1Y", "the pinned widget reads „" + pinned + "“");

    // 1J picked is kept too: the next dashboard opens on 1J, its address
    // naming none.
    await pick(page, "1y");
    await onPeriod(page, beta, "1y", "follows · 1Y");
    await open(page, alpha);
    await onPeriod(page, alpha, "1y", "follows · 1Y");

    // A link that names a period wins over the kept one.
    await pick(page, "1w");
    await onPeriod(page, alpha, "1w", "follows · 1W");
    await open(page, beta + "?period=ytd");
    await onPeriod(page, beta, "ytd", "follows · YTD");
    await leave(context);

    // The compact class: the period is a strip of its own row that the
    // thumb swipes sideways, its chips tap-sized; the page never scrolls
    // sideways.
    const phone = await browser.newContext({ viewport: PHONE, hasTouch: true });
    const page3 = await phone.newPage();
    page3.on("pageerror", (error) => errors.push(String(error && error.message)));
    await open(page3, alpha + "?period=3m");
    await onPeriod(page3, alpha, "3m", "follows · 3M");
    const strip = await page3.evaluate(() => {
      const strip = document.querySelector("[data-role='dashboard-period-strip']");
      const chips = [...strip.querySelectorAll("button")];
      const before = strip.getBoundingClientRect();
      strip.scrollLeft = strip.scrollWidth;
      const last = chips[chips.length - 1].getBoundingClientRect();
      return {
        overflow: getComputedStyle(strip).overflowX,
        stripRight: before.right,
        stripWidth: before.width,
        lastRight: last.right,
        minChip: Math.min(...chips.map((c) => c.getBoundingClientRect().height)),
        page: document.documentElement.scrollWidth - document.documentElement.clientWidth
      };
    });
    console.error("compact strip: " + JSON.stringify(strip));
    check(strip.overflow === "auto", "the compact period strip does not scroll: " + JSON.stringify(strip));
    check(strip.page <= 0, "the page scrolls sideways by " + strip.page + " px at 393 px");
    check(strip.minChip >= 44, "a compact period chip is " + strip.minChip + " px tall, under 44");
    check(strip.lastRight <= strip.stripRight + 1, "„Max“ is not reachable in the strip: " + JSON.stringify(strip));
    await pick(page3, "max");
    await onPeriod(page3, alpha, "max", "follows · Max");
    await leave(phone);

    // Blocked storage: 1J, a pick that works, 1J again on a fresh page, and
    // no script error.
    const blocked = await browser.newContext({ viewport: DESKTOP });
    await blocked.addInitScript(blockStorage);
    const page2 = await blocked.newPage();
    page2.on("pageerror", (error) => errors.push(String(error && error.message)));
    await open(page2, alpha);
    await onPeriod(page2, alpha, "1y", "follows · 1Y");
    await pick(page2, "3m");
    await onPeriod(page2, alpha, "3m", "follows · 3M");
    await open(page2, beta);
    await onPeriod(page2, beta, "1y", "follows · 1Y");
    await leave(blocked);

    await keptViews(browser, errors);

    check(errors.length === 0, "the page raised a script error: " + errors.join(" | "));
    process.stdout.write(JSON.stringify({ ok: true }) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
