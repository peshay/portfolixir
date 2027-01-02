// Starters against the pages that draw their sections beside a form, in a real
// browser (Sprint 32 W3 and W4; I57; plan D-7; board
// ux-design-2026-11-25-sprint32/02), driven by
// test/browser/starter_pages_test.exs, which boots the endpoint, seeds the
// review seed, stores each starter as the boot does and passes, per starter, its
// dashboard's id, the page's address and its sections in order: the widget's
// kind, the section's root on the page and the parts of it to compare.
//
// Each dashboard and each page is opened once, in German at 1200 px, two starters
// side by side, and once every read has landed answers:
//   - the kinds and the sizes of the dashboard's widgets in the grid's order;
//   - whether the page's section roots stand in the same order;
//   - each part's text, in the widget and in the page's section, its whitespace
//     collapsed (a part found in neither is reported missing). A part is a
//     selector; "all:<selector>" reads every match, in order, and
//     "data:<selector>" the data attributes of each;
//   - the page's parts again with the first one's text changed, so the test sees
//     its comparison name a difference;
//   - at 393 px each finding of „Eigene Regeln“, in the widget and on the
//     page: its line, and every place a reader sees it in;
//   - how far the page's way back to the dashboard stands from the left edge of
//     its first heading, at 1200 and at 393 px;
//   - in a rule's dialog, which only the page opens, the marker and the
//     indent its version list draws.
//
// Prints one JSON object on stdout: {"starters": {...}, "broken": [...]}, what
// was read by the starter's key, and each starter whose walk broke off.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { resize, undone, sideBySide } = require("./walk");

const { base_url: base, starters } = JSON.parse(process.argv[2]);
const VIEWPORT = { width: 1200, height: 900 };
const PHONE = { width: 393, height: 852 };

// Each part's text inside `rootSelector` (the element itself where it
// matches), whitespace collapsed; null where the root or the part is missing.
// `change` changes the first part's text first.
async function read(page, rootSelector, parts, change = false) {
  return page.evaluate(
    ([rootSel, partSels, changeFirst]) => {
      const root = document.querySelector(rootSel);
      if (!root) return { root: false, texts: partSels.map(() => null) };
      const within = (sel) => (root.matches(sel) ? root : root.querySelector(sel));
      // "all:<selector>": every match inside the root, in order.
      const every = (sel) => Array.from(root.querySelectorAll(sel));
      const clean = (node) => node.textContent.replace(/\s+/g, " ").trim();
      if (changeFirst) {
        const first = partSels[0].startsWith("all:") ? every(partSels[0].slice(4))[0] : within(partSels[0]);
        if (first) first.textContent = "0" + first.textContent.replace(/\d/g, (digit) => (Number(digit) + 1) % 10);
      }
      const texts = partSels.map((sel) => {
        if (sel.startsWith("data:")) {
          const rows = every(sel.slice(5)).map((node) => JSON.stringify(Object.entries(node.dataset).sort()));
          return rows.length ? rows.join(" | ") : null;
        }
        if (sel.startsWith("all:")) {
          const nodes = every(sel.slice(4));
          return nodes.length ? nodes.map(clean).join(" | ") : null;
        }
        const node = within(sel);
        return node ? clean(node) : null;
      });
      return { root: true, texts };
    },
    [rootSelector, parts, change]
  );
}

// Whether the roots stand in the document in the order given.
async function inOrder(page, roots) {
  return page.evaluate((sels) => {
    const nodes = sels.map((sel) => document.querySelector(sel));
    if (nodes.some((n) => !n)) return false;
    for (let i = 1; i < nodes.length; i++) {
      if (!(nodes[i - 1].compareDocumentPosition(nodes[i]) & Node.DOCUMENT_POSITION_FOLLOWING)) {
        return false;
      }
    }
    return true;
  }, roots);
}

// Of each finding of „Eigene Regeln“ inside `rootSelector` at a phone's
// width: its line, and the text of every cell of it that is seen.
async function findingLines(page, rootSelector) {
  await resize(page, PHONE);
  const findings = await page.evaluate((rootSel) => {
    const clean = (node) => node.textContent.replace(/\s+/g, " ").trim();
    return Array.from(document.querySelectorAll(rootSel + " .measured tbody tr")).map((row) => ({
      line: clean(row.querySelector(".measured__quiet")),
      seen: Array.from(row.querySelectorAll(".measured__quiet"))
        .filter((node) => node.getClientRects().length > 0)
        .map(clean)
    }));
  }, rootSelector);
  await resize(page, VIEWPORT);
  return findings;
}

// The dialog of the first finding's rule: the marker each version in its
// list computes to, and the list's indent.
async function versionList(page) {
  await page.click("#policy-findings button.policy-rule__name");
  const list = "#policy-rule-dialog[open] ol.policy-rule-versions";
  await page.waitForSelector(list + " li");
  return page.$eval(list, (node) => ({
    markers: Array.from(node.children).map((entry) => getComputedStyle(entry).listStyleType),
    indent: getComputedStyle(node).paddingLeft
  }));
}

// How many pixels the way back to the dashboard stands beside the left edge of
// the page's first heading, at each width.
async function wayBack(page) {
  const beside = [];
  for (const size of [PHONE, VIEWPORT]) {
    await resize(page, size);
    beside.push(
      await page.evaluate(() => {
        const left = (selector) => document.querySelector(selector).getBoundingClientRect().left;
        return Math.round(left("[data-role='dashboard-back']") - left(".workspace-section h2"));
      })
    );
  }
  return beside;
}

async function compare(page, starter) {
  const rules = starter.sections.find((s) => s.kind === "own_rules");
  const lines = {};
  await visit(page, base + "/dashboards/" + starter.id + "?locale=de");
  await settle(page);
  const drawn = await page
    .locator("#dashboard-grid > .dashboard-widget")
    .evaluateAll((nodes) => nodes.map((n) => ({ kind: n.dataset.widgetKind, size: n.dataset.size })));
  const widgets = [];
  for (const section of starter.sections) {
    widgets.push(await read(page, "[data-widget-kind='" + section.kind + "']", section.parts));
  }
  if (rules) lines.widget = await findingLines(page, "[data-widget-kind='own_rules']");

  await visit(page, base + starter.page + "?locale=de");
  await settle(page);
  const ordered = await inOrder(page, starter.sections.map((s) => s.page_root));
  const sections = [];
  for (const section of starter.sections) sections.push(await read(page, section.page_root, section.parts));
  const [first] = starter.sections;
  const changed = await undone(page, () => read(page, first.page_root, first.parts, true));
  if (rules) lines.page = await findingLines(page, rules.page_root);
  const back = await wayBack(page);
  const versions = rules ? await versionList(page) : null;

  return { drawn, ordered, widgets, page: sections, changed, lines, back, versions };
}

(async () => {
  const browser = await launchChromium();
  const answer = { starters: {}, broken: [] };
  try {
    await sideBySide(2, [...starters], async (each) => {
      const context = await browser.newContext({ viewport: VIEWPORT, locale: "de-DE", reducedMotion: "reduce" });
      const page = await context.newPage();
      await each(async (starter) => {
        try {
          answer.starters[starter.key] = await compare(page, starter);
        } catch (error) {
          answer.broken.push(starter.key + ": " + String(error && error.message));
        }
      });
      await leave(context);
    });
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(answer) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
