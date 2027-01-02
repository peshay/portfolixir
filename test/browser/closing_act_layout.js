// Layout checks from Sprint 26's closing act (the design critic's and the
// UAT persona's findings), driven in a real Chromium by
// test/browser/closing_act_layout_test.exs, which boots the endpoint, seeds
// a synthetic world and passes the base URL, the case to run and the ids it
// seeded as JSON in the only argument. LiveViewTest applies no CSS, so where
// a box lands on the screen is measured here.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "errors":
// ["..."]}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { resize } = require("./walk");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;

function check(condition, message) {
  if (!condition) throw new Error(message);
}

// Goes to `path` once the page before has settled (settle.js): leaving a
// page mid-load stops its LiveView and kills a load task mid-query, which
// the sandbox logs as a dropped connection, and the log noise rule fails
// the run (CI's browser job on #1447).
async function ready(page, path) {
  await visit(page, base + path);
  await page.waitForSelector("[data-phx-main].phx-connected");
}

async function nextFrame(page) {
  await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));
}

// V4: the delete dialog opens centred, not pinned to the page's left gutter.
async function dialogCentred(page, label) {
  await page.waitForSelector("#delete-preview-dialog[open]");
  await nextFrame(page);
  const box = await page.evaluate(() => {
    const r = document.querySelector("#delete-preview-dialog").getBoundingClientRect();
    return { left: r.left, right: document.documentElement.clientWidth - r.right };
  });
  check(
    Math.abs(box.left - box.right) <= 1,
    label + ": the dialog is not centred " + JSON.stringify(box)
  );
  await page.keyboard.press("Escape");
  await page.waitForSelector("#delete-preview-dialog", { state: "detached" });
}

async function deleteDialogs(browser) {
  const page = await browser.newPage({ viewport: { width: 1200, height: 900 } });
  await ready(page, "/classifications/" + args.classification_id);

  await page.click("header.detail-head button.button-danger");
  await dialogCentred(page, "the classification's delete dialog at 1200");

  await page.click(
    "button[phx-click='ask_delete_category'][phx-value-id='" + args.category_id + "']"
  );
  await dialogCentred(page, "the category's delete dialog at 1200");
  await leave(page);
}

// V3: "After the sale"'s list on a security's Trades tab is no scroll box of
// its own, and the legend follows it, in fullscreen too.
async function hindsightList(page, label) {
  await page.waitForSelector(".hs-detail-section [data-role='entries']");
  await nextFrame(page);
  const m = await page.evaluate(() => {
    const list = document.querySelector(".hs-detail-section [data-role='entries']");
    const legend = document.querySelector(".hs-detail-section .hs-legend");
    return {
      gap: legend.getBoundingClientRect().top - list.getBoundingClientRect().bottom,
      down: list.scrollHeight - list.clientHeight,
      aside: list.scrollWidth - list.clientWidth
    };
  });
  check(m.gap <= 16, label + ": the legend is pushed away " + JSON.stringify(m));
  check(m.down <= 1 && m.aside <= 1, label + ": the list scrolls on its own " + JSON.stringify(m));
}

// V1: an ⓘ panel on a short tab in fullscreen opens whole: no box between
// it and the scrolling pane cuts it.
async function tipWhole(page, tipSelector, label) {
  await page.waitForSelector(tipSelector + " > summary");
  await page.click(tipSelector + " > summary");
  await page.waitForFunction((s) => document.querySelector(s).open, tipSelector);
  await nextFrame(page);
  const cut = await page.evaluate((s) => {
    const tip = document.querySelector(s);
    const panel = tip.querySelector("p[role='tooltip']") || tip.querySelector("p");
    const r = panel.getBoundingClientRect();
    const cuts = [];
    for (let el = tip.parentElement; el && el !== document.body; el = el.parentElement) {
      const style = getComputedStyle(el);
      if (style.overflowY === "visible" && style.overflowX === "visible") continue;
      const c = el.getBoundingClientRect();
      const yClipped = style.overflowY !== "visible" && (r.bottom > c.bottom + 0.5 || r.top < c.top - 0.5);
      const xClipped = r.left < c.left - 0.5 || r.right > c.right + 0.5;
      if (yClipped || xClipped) {
        cuts.push({ box: el.className || el.tagName, panel: [r.top, r.bottom], clip: [c.top, c.bottom] });
      }
      if (el.classList.contains("detail-pane")) break;
    }
    return cuts;
  }, tipSelector);
  check(cut.length === 0, label + ": the panel is cut " + JSON.stringify(cut));
}

async function tradesTab(browser) {
  const page = await browser.newPage({ viewport: { width: 1200, height: 900 } });
  await ready(page, "/securities/" + args.security_id + "?tab=trades");
  await hindsightList(page, "the Trades tab at 1200");

  await page.click("#detail-pane-fullscreen-toggle");
  await page.waitForSelector(".detail-pane--fullscreen");
  await hindsightList(page, "the Trades tab in fullscreen");

  await page.click("#detail-tab-predictions");
  await page.waitForSelector("#detail-tab-panel-predictions");
  await tipWhole(
    page,
    "[data-role='predictions-basis'] details.metric-tooltip",
    "the Predictions tab's ⓘ in fullscreen"
  );
  await leave(page);
}

// Under 560 px the journal's entries are rows, one line under the other,
// instead of the table (UX-DR27; ADR-0062); from 561 px they are the table.
// The field "Seit" shows its placeholder and a date whole, in the page's
// font and in the fallback one (Sprint 24's closing act, J3).
async function journal(page) {
  const errors = [];
  for (const [width, table] of [[561, true], [560, false], [390, false]]) {
    await page.setViewportSize({ width, height: 844 });
    await nextFrame(page);
    const m = await page.evaluate(() => {
      const drawn = (selector) => document.querySelector(selector).getClientRects().length > 0;
      const row = document.querySelector(".journal-rows > li[data-entry]");
      const parts = [...row.children].map((part) => part.getBoundingClientRect()).filter((r) => r.height > 0);
      return {
        table: drawn(".journal-table"),
        rows: drawn(".journal-rows"),
        parts: parts.map((r) => [r.left, r.top, r.bottom])
      };
    });
    if (m.table !== table || m.rows === table) {
      errors.push("at " + width + " px the entries are " + JSON.stringify({ table: m.table, rows: m.rows }));
    }
    const stacked = m.parts.every(([left, top], i) => left === m.parts[0][0] && (i === 0 || top >= m.parts[i - 1][2] - 0.5));
    if (!table && !(m.parts.length > 1 && stacked)) {
      errors.push("at " + width + " px an entry's parts stand beside one another " + JSON.stringify(m.parts));
    }
  }
  await eachFont(page, async (font) => {
    const cut = await page.evaluate(() => {
      const input = document.querySelector(".journal-filters__since input");
      const typed = input.value;
      const over = [input.placeholder, "2026-10-20"].filter((text) => {
        input.value = text;
        return input.scrollWidth > input.clientWidth;
      });
      input.value = typed;
      return over;
    });
    if (cut.length > 0) errors.push("in " + font.name + " the field cuts " + cut.join(", "));
  });
  return errors;
}

// A ledger check's line on a phone row of the history stands on a line of
// its own, from the row's start to under the amount, set to the right; it
// wraps where the row is narrower than it. As a figure beside the date and
// the kind it did not, and broke the kind in the middle of the word
// (Sprint 33's closing act).
async function checkLine(page) {
  const m = await page.evaluate(() => {
    const row = document.querySelector("#transaction-phone-rows li[data-transaction]");
    const box = (selector) => row.querySelector(selector).getBoundingClientRect();
    const lines = (selector) => {
      const range = document.createRange();
      range.selectNodeContents(row.querySelector(selector));
      return [...range.getClientRects()].filter((r) => r.width > 0);
    };
    const measure = () => {
      const [note, name, amount] = [".phone-row__note", ".phone-row__name", ".phone-row__figures"].map(box);
      const texts = lines(".phone-row__note");
      return {
        below: note.top >= Math.max(name.bottom, amount.bottom) - 0.5,
        starts: note.left - name.left,
        ends: Math.max(...texts.map((r) => r.right)) - amount.right,
        lines: new Set(texts.map((r) => Math.round(r.top))).size
      };
    };
    const kind = new Set(lines(".phone-row__name").map((r) => Math.round(r.top))).size;
    const wide = measure();
    row.style.width = "200px";
    const narrow = measure();
    row.style.width = "";
    return { kind, wide, narrow };
  });
  const errors = [];
  if (m.kind !== 1) errors.push("the date and the kind take " + m.kind + " lines");
  if (m.narrow.lines < 2) errors.push("in a row of 200 px the check's line does not wrap");
  for (const [where, at] of [["at the page's width", m.wide], ["in a row of 200 px", m.narrow]]) {
    if (!at.below) errors.push(where + " the check's line stands beside the figures");
    if (Math.abs(at.starts) > 1) errors.push(where + " the check's line starts " + at.starts + " px from the row's start");
    if (Math.abs(at.ends) > 1) errors.push(where + " the check's line ends " + at.ends + " px from the amount's end");
  }
  return errors;
}

// P1: at 390 px, beside the privacy switch, the top bar's title shows
// whole on the pages with the longest German titles.
async function topbarTitles(browser) {
  const context = await browser.newContext({ viewport: { width: 390, height: 844 } });
  const host = new URL(base).hostname;
  await context.addCookies(
    args.cookies.map(([name, value]) => ({ name, value, domain: host, path: "/" }))
  );
  const page = await context.newPage();
  const errors = [];
  for (const path of args.paths) {
    await ready(page, path);
    await page.waitForSelector("#privacy-mode");
    const m = await page.evaluate(() => {
      const title = document.querySelector("#app-topbar-title");
      return {
        text: title.textContent.trim(),
        scroll: title.scrollWidth,
        client: title.clientWidth,
        page: document.documentElement.scrollWidth - document.documentElement.clientWidth
      };
    });
    if (m.scroll > m.client || m.page > 0) {
      errors.push(path + ": the title is cut " + JSON.stringify(m));
    }
    // The attack case: a font file that fails to load draws the title in
    // the device's font. A wide monospace font stands in for a wider device
    // font than this machine's; the title must still show whole.
    const wide = await page.evaluate(() => {
      const style = document.createElement("style");
      style.textContent = "#app-topbar-title { font-family: monospace !important; }";
      document.head.appendChild(style);
      const title = document.querySelector("#app-topbar-title");
      const result = {
        text: title.textContent.trim(),
        scroll: title.scrollWidth,
        client: title.clientWidth,
        page: document.documentElement.scrollWidth - document.documentElement.clientWidth
      };
      style.remove();
      return result;
    });
    if (wide.scroll > wide.client || wide.page > 0) {
      errors.push(path + ": in a wide font the title is cut " + JSON.stringify(wide));
    }
    if (path.startsWith("/transactions")) errors.push(...(await checkLine(page)).map((e) => path + ": " + e));
    if (path === "/journal") errors.push(...(await journal(page)).map((e) => path + ": " + e));
  }
  await leave(context);
  check(errors.length === 0, "at 390 px: " + errors.join("; "));
}

// Presses a level of the section „Performance“ in its ⋯ menu and waits for its
// legend, or at „total“ for its line.
async function pressLevel(page, level) {
  const button = "[data-role='performance-level'] button[phx-value-to='" + level + "']";
  // A read that lands draws the section anew, which closes its menu.
  await settle(page);
  for (let tries = 0; !(await page.isVisible(button)) && tries < 5; tries++) {
    await page.click("#dashboard-performance-section .widget__menu > summary");
    await nextFrame(page);
  }
  await page.click(button, { timeout: 5000 });
  await page.waitForSelector(button + "[aria-pressed='true']", { state: "attached" });
  await page.waitForSelector(level === "total" ? "#dashboard-performance-figure" : "#stack-legend-section tbody tr");
  await settle(page);
}

// Sprint 27's closing act on the stacked chart (I23), the design critic's
// D1, D2 and D5: at 390 px, the category stack and a drilled category keep
// every legend figure inside the legend's box and the page, the axis
// labels are 12 CSS px, and a drill leaves the focus on the breadcrumb.
async function stackPhone(browser) {
  const context = await browser.newContext({ viewport: { width: 390, height: 844 } });
  const page = await context.newPage();
  const errors = [];
  const legend = async (at) => {
    await nextFrame(page);
    const m = await page.evaluate(() => {
      const legend = document.querySelector("#stack-legend-section");
      const box = legend.getBoundingClientRect();
      const width = document.documentElement.clientWidth;
      // A column for wide places is not drawn here.
      const drawn = Array.from(legend.querySelectorAll("td.num")).filter((cell) => cell.getClientRects().length > 0);
      const cells = drawn.map((cell) => {
        const r = cell.getBoundingClientRect();
        return { text: cell.textContent.trim(), left: r.left, right: r.right };
      });
      // The axis's values stand in the plot's gutter as HTML in the
      // interface's type (the chart language, rule 5; Sprint 38 K3).
      const label = document.querySelector("#performance-figure-stack-section .chart-plot__value");
      return {
        rows: legend.querySelectorAll("tbody tr").length,
        scroll: legend.scrollWidth - legend.clientWidth,
        page: document.documentElement.scrollWidth - width,
        outside: cells.filter((c) => c.right > Math.min(box.right, width) + 0.5 || c.left < box.left - 0.5),
        axis: label ? parseFloat(window.getComputedStyle(label).fontSize) : null
      };
    });
    console.error(at + " " + JSON.stringify(m));
    if (m.scroll > 0) errors.push(at + ": the legend scrolls " + JSON.stringify(m.scroll));
    if (m.page > 0) errors.push(at + ": the page scrolls sideways by " + m.page);
    if (m.outside.length > 0) errors.push(at + ": figures outside the legend " + JSON.stringify(m.outside));
    if (m.axis === null || Math.abs(m.axis - 12) > 0.25) errors.push(at + ": the axis label is " + m.axis + " px");
    return m.rows;
  };
  await ready(page, args.path);
  await page.waitForSelector("#stack-legend-section tbody tr");
  await settle(page);
  await legend("the categories");
  // D5: a drill by keyboard leaves the focus on the breadcrumb's current
  // item, not on <body>.
  await page.locator("#stack-legend-section .entries__press", { hasText: args.category }).focus();
  await page.keyboard.press("Enter");
  await page.waitForFunction(
    () => document.activeElement && document.activeElement.id === "stack-crumbs-current-section",
    null,
    { timeout: 5000 }
  ).catch(() => {});
  const focused = await page.evaluate(() => document.activeElement && document.activeElement.id);
  if (focused !== "stack-crumbs-current-section") {
    errors.push("after a drill the focus is on " + JSON.stringify(focused));
  }
  await pressLevel(page, "security");
  const listed = await legend("the drilled category's securities");
  if (listed !== args.securities) errors.push("the drilled category lists " + listed + " securities, not its " + args.securities);
  await leave(context);
  check(errors.length === 0, "at 390 px: " + errors.join("; "));
}

// Issue 1366, the line of 2026-11-08 (Sprint 28 plan amendment D-A5,
// board 07 ④; DESIGN.md "Labelled controls start on one edge"): the stacked
// chart's bar is one line while its groups fit, and every control starts on
// one edge when it wraps, the labels in a column beside them (A) or above
// them (B). Measured in English and in German, whose „Klassifizierung“ is
// the longest label.
async function stackBarEdge(browser) {
  const errors = [];
  const host = new URL(base).hostname;
  for (const [locale, width] of [["en", 1200], ["de", 1200], ["en", 390], ["de", 390]]) {
    const context = await browser.newContext({ viewport: { width, height: 900 } });
    await context.addCookies([
      { name: "portfolixir_locale", value: args.locales[locale], domain: host, path: "/" }
    ]);
    const page = await context.newPage();
    await ready(page, args.path);
    await page.waitForSelector("#stack-legend-section tbody tr");
    await settle(page);
    await page.click("[data-role='benchmark-picker'] > summary");
    await page.waitForSelector("[data-role='stack-bar']");
    await nextFrame(page);
    // In Inter and in the fallback font (fonts.js).
    await eachFont(page, async (font) => {
      const m = await page.evaluate(() => {
        const box = (selector) => {
          const r = document.querySelector(selector).getBoundingClientRect();
          return { left: r.left, right: r.right, top: r.top, bottom: r.bottom, mid: (r.top + r.bottom) / 2 };
        };
        return {
          labels: ["label[for='stack-classification-section']", "#stack-sort-label-section"].map(box),
          controls: ["#stack-classification-section", "[data-role='stack-sort']"].map(box),
          bar: box("[data-role='stack-bar']"),
          page: document.documentElement.scrollWidth - document.documentElement.clientWidth
        };
      });
      const label = locale + " at " + width + " px in " + font.name + ": ";
      if (m.page > 0) errors.push(label + "the page scrolls sideways by " + m.page);
      if (m.controls.some((c) => c.right > m.bar.right + 0.5)) {
        errors.push(label + "a control leaves the bar " + JSON.stringify(m.controls));
      }
      if (width === 1200) {
        const mids = m.labels.concat(m.controls).map((r) => r.mid);
        if (Math.max(...mids) - Math.min(...mids) > 3) {
          errors.push(label + "the bar is not one line " + JSON.stringify(mids));
        }
      } else {
        const lefts = m.controls.map((c) => c.left);
        if (Math.max(...lefts) - Math.min(...lefts) > 1) {
          errors.push(label + "the controls start at " + JSON.stringify(lefts));
        }
        // Each label beside its control in one column (A), or above it (B).
        const placed = m.labels.every((l, i) => {
          const c = m.controls[i];
          const beside = l.right <= c.left + 0.5 && l.bottom > c.top && l.top < c.bottom;
          const above = l.bottom <= c.top + 0.5 && Math.abs(l.left - c.left) <= 1;
          return beside || above;
        });
        if (!placed) errors.push(label + "a label is not beside or above its control " + JSON.stringify(m));
        console.error(label + JSON.stringify({ lefts, labels: m.labels.map((l) => [l.left, l.right]) }));
      }
    });
    await leave(context);
  }
  if (errors.length > 0) throw new Error(errors.join("; "));
}

// The owner's report of 2026-11-11: switching the level from Total to
// Categories moved a control of the section under the pointer. Measured at
// every width from the desktop to the phone, in both languages: pressed from
// Total to Categories, the one switch in sight, the value or the return, stays
// where it was, whatever the line beside it says, and so does the title. A
// breadcrumb only exists where it has a step to show: at neither.
async function levelSwitch(browser) {
  const errors = [];
  const widths = [1200, 1100, 1024, 1000, 960, 900, 390];
  const host = new URL(base).hostname;
  for (const locale of ["en", "de"]) {
    const context = await browser.newContext({ viewport: { width: widths[0], height: 900 } });
    await context.addCookies([
      { name: "portfolixir_locale", value: args.locales[locale], domain: host, path: "/" }
    ]);
    const page = await context.newPage();
    await ready(page, args.path);
    // Per width and font (fonts.js), each level's measure.
    const seen = {};
    for (const level of ["total", "category"]) {
      await pressLevel(page, level);
      for (const width of widths) {
        await resize(page, width);
        await eachFont(page, async (font) => {
          const m = await page.evaluate(() => {
            const tile = document.querySelector("#dashboard-performance-section").getBoundingClientRect();
            const control = document.querySelector("[data-role='chart-series']").getBoundingClientRect();
            return {
              left: control.left - tile.left,
              top: control.top - tile.top,
              title: document.querySelector("#dashboard-performance-section > .widget__head .section-title").getBoundingClientRect().height,
              crumbs: document.querySelectorAll("[data-role='stack-crumbs']").length
            };
          });
          const at = locale + " at " + width + " px in " + font.name;
          (seen[at] ||= {})[level] = m;
          if (m.crumbs !== 0) errors.push(at + ", " + level + ": " + m.crumbs + " breadcrumbs are rendered");
        });
      }
    }
    for (const [at, { total, category }] of Object.entries(seen)) {
      for (const edge of ["left", "top"]) {
        if (Math.abs(total[edge] - category[edge]) > 1) errors.push(at + ": the switch moves from " + total[edge] + " to " + category[edge] + " px from the section's " + edge);
      }
      if (Math.abs(total.title - category.title) > 1) errors.push(at + ": the title is " + total.title + " px high at Total, " + category.title + " at Categories");
    }
    console.error(JSON.stringify(seen));
    await leave(context);
  }
  if (errors.length > 0) throw new Error(errors.join("; "));
}

const CASES = {
  delete_dialogs: deleteDialogs,
  trades_tab: tradesTab,
  topbar_titles: topbarTitles,
  stack_phone: stackPhone,
  stack_bar_edge: stackBarEdge,
  level_switch: levelSwitch
};

(async () => {
  const browser = await launchChromium();
  const errors = [];
  try {
    await CASES[args.case](browser);
  } catch (error) {
    errors.push(String(error && error.message));
  } finally {
    await leave(browser);
  }
  const result = errors.length === 0 ? { ok: true } : { ok: false, errors };
  process.stdout.write(JSON.stringify(result) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
