// Figures in tables and fields, the accounts table and the merge preview in
// a real browser, driven by test/browser/tables_and_merge_preview_test.exs,
// which boots the endpoint on the review seed and passes the base URL, the
// signed locale cookies and the ids it needs as JSON in the only argument.
// LiveViewTest applies no CSS, so where a figure, a line or an operator
// lands is measured here. Each finding is filed under the case it breaks:
//
// - `figures`: every numeric header, cell and field on the pages it opens
//   at 1200 px, right-aligned in tabular digits;
// - `accounts`: the accounts table inside its frame at 1200 and 390 px, its
//   overflow chip in view, and the lines under a name inside their cell;
// - `merge`: the merge's targets, sum and figures at 1200 and 390 px, and
//   the identifiers of two securities.
//
// Prints one JSON object on stdout: a list of findings per case, all empty
// when everything holds.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const { base_url: base, ids } = args;
const found = { figures: [], accounts: [], merge: [] };

async function context(browser, width) {
  const phone = width < 600;
  const ctx = await browser.newContext({
    viewport: { width, height: phone ? 844 : 900 },
    hasTouch: phone,
    isMobile: phone
  });
  const domain = new URL(base).hostname;
  await ctx.addCookies([{ name: "portfolixir_locale", value: args.locales.en, domain, path: "/" }]);
  return ctx;
}

async function open(page, path) {
  await visit(page, base + path);
  await page.waitForSelector("[data-phx-main].phx-connected");
  await settle(page);
}

// Files what `run` reports under `name`; a step that breaks off is a finding
// too, and the other cases still run.
async function step(name, label, run) {
  try {
    await run((finding) => found[name].push(label + ": " + finding));
  } catch (error) {
    found[name].push(label + ": " + String(error && error.message).split("\n")[0]);
  }
}

// The numeric headers, cells and fields in view, by the table (or form)
// they stand in: how many there are, and those not right-aligned in tabular
// digits.
function measureFigures(page) {
  return page.evaluate(() => {
    const seen = {};
    for (const el of document.querySelectorAll("th.num, td.num, input.num")) {
      if (el.getClientRects().length === 0) continue;
      const home = el.closest("table") || el.closest("form");
      const name = home.tagName === "TABLE" ? home.classList[home.classList.length - 1] || "table" : "form";
      const kind = el.tagName.toLowerCase();
      const at = (seen[name + " " + kind] = seen[name + " " + kind] || { count: 0, wrong: [] });
      at.count += 1;
      const s = getComputedStyle(el);
      const right = ["right", "end"].includes(s.textAlign);
      if (!right || !s.fontVariantNumeric.includes("tabular-nums"))
        at.wrong.push((el.textContent || el.name).trim().slice(0, 30) + " (" + s.textAlign + ", " + s.fontVariantNumeric + ")");
    }
    return seen;
  });
}

// Checks the figures in view and that each of `expected` ("table kind") was
// there to check.
async function figures(page, label, expected) {
  await step("figures", label, async (report) => {
    const seen = await measureFigures(page);
    console.error(label + " " + JSON.stringify(Object.fromEntries(Object.entries(seen).map(([k, v]) => [k, v.count]))));
    for (const name of expected) if (!seen[name]) report("no " + name + " in view");
    for (const [name, at] of Object.entries(seen))
      if (at.wrong.length > 0) report(at.wrong.length + " of " + at.count + " in " + name + ": " + at.wrong.slice(0, 3).join(", "));
  });
}

// The pages whose tables carry a rule of their own for their cells, a page
// of the plain table, and a form of figures.
async function figuresOfPages(page) {
  const pages = [
    ["Wealth", "/portfolio", ["perf-data-table", "contribution-table", "cash-table"]],
    ["the snapshots", "/snapshots", ["drift-table"]],
    ["a classification", "/classifications/" + ids.classification, ["soll-table"]]
  ];
  for (const [label, path, tables] of pages) {
    await step("figures", label, () => open(page, path));
    await figures(page, label, tables.flatMap((table) => [table + " th", table + " td"]));
  }

  await step("figures", "a security", () => open(page, "/securities/" + ids.security));
  for (const tab of ["transactions", "trades", "quotes", "holdings"]) {
    const table = "detail-" + tab + "-table";
    await step("figures", tab, async () => {
      await page.click("#detail-tab-" + tab);
      await page.waitForSelector("." + table);
      await settle(page);
    });
    await figures(page, tab, [table + " th", table + " td"]);
  }
  await step("merge", "two securities", (report) => identifiers(page, report));

  await step("figures", "the transactions", async () => {
    await open(page, "/transactions");
    await page.click("#open-booking");
    await page.waitForSelector("#booking-drawer .form-grid");
    await settle(page);
  });
  await figures(page, "the transactions", ["table th", "table td", "form input"]);
}

// Where the accounts table, its chips and the lines under each name land.
function measureAccounts(page) {
  return page.evaluate(() => {
    const table = document.querySelector(".accounts-table");
    const wrapper = table.closest(".data-table-wrapper");
    const box = (el) => el.getBoundingClientRect();
    const text = (el) => {
      const range = document.createRange();
      range.selectNodeContents(el);
      return Array.from(range.getClientRects()).filter((r) => r.width > 0);
    };
    const chip = document.querySelector("[data-role='bucket-overflow']");
    return {
      width: document.documentElement.clientWidth,
      page: document.documentElement.scrollWidth,
      frame: box(wrapper).right,
      table: box(table).right,
      excess: wrapper.scrollWidth - wrapper.clientWidth,
      chip: chip && { left: box(chip).left, right: box(chip).right, height: box(chip).height },
      lines: Array.from(table.querySelectorAll(".account-sub--former, .account-sub--merged")).map((line) => {
        const cell = line.closest("td");
        const pad = parseFloat(getComputedStyle(cell).paddingRight);
        return {
          text: line.textContent.replace(/\s+/g, " ").trim(),
          merged: line.classList.contains("account-sub--merged"),
          right: Math.max(...text(line).map((r) => r.right)),
          edge: box(cell).right - pad,
          rows: new Set(text(line).map((r) => Math.round(r.top))).size
        };
      })
    };
  });
}

async function accountsTable(page, report) {
  const m = await measureAccounts(page);
  if (m.page > m.width) report("the page scrolls sideways by " + (m.page - m.width) + " px");
  if (m.table > m.frame + 1 || m.excess > 1) report("the table is " + m.excess + " px wider than its frame");
  if (!m.chip || m.chip.height === 0) report("no overflow chip in view");
  else if (m.chip.left < 0 || m.chip.right > Math.min(m.frame, m.width)) report("the overflow chip ends at " + m.chip.right + " of " + m.frame);
  if (!m.lines.some((line) => line.merged) || !m.lines.some((line) => !line.merged)) report("no merged-from or no former line");
  if (!m.lines.some((line) => line.rows > 1)) report("no line is long enough to wrap");
  for (const line of m.lines) if (line.right > line.edge + 1) report("„" + line.text + "“ leaves its cell by " + (line.right - line.edge) + " px");
}

// Colour, weight and digits of each element `selectors` names, in the
// theme's own words for the two inks.
function looks(page, selectors) {
  return page.evaluate((selectors) => {
    const ink = (token) => {
      const probe = document.createElement("span");
      probe.style.color = "var(" + token + ")";
      document.body.appendChild(probe);
      const { color } = getComputedStyle(probe);
      probe.remove();
      return color;
    };
    const names = { [ink("--color-text")]: "text", [ink("--color-text-muted")]: "muted" };
    return Object.fromEntries(
      Object.entries(selectors).map(([name, selector]) => {
        const el = Array.from(document.querySelectorAll(selector)).find((node) => node.getClientRects().length > 0);
        if (!el) return [name, null];
        const s = getComputedStyle(el);
        return [name, { ink: names[s.color] || s.color, weight: s.fontWeight, tabular: s.fontVariantNumeric.includes("tabular-nums") }];
      })
    );
  }, selectors);
}

function expectLooks(report, seen, wanted) {
  for (const [name, want] of Object.entries(wanted)) {
    if (!seen[name]) report("no " + name + " in view");
    else
      for (const [key, value] of Object.entries(want))
        if (seen[name][key] !== value) report(name + " has " + key + " " + seen[name][key] + ", not " + value);
  }
}

async function merge(page, report, phone) {
  await page.click("#cash-kebab-" + ids.left);
  await page.click("[role='menu'] [data-role='menu-merge']");
  await page.waitForSelector("#merge-target-form");
  await settle(page);

  const on = "#merge-dialog .merge-target:not(.is-off) ";
  const off = "#merge-dialog .merge-target.is-off ";
  const targets = {
    "a target's name": on + ".merge-target__name",
    "a target's meta line": on + ".merge-target__name small",
    "a target's balance": on + ".merge-target__balance",
    "a disabled target's name": off + ".merge-target__name b",
    "a disabled target's balance": off + ".merge-target__balance",
    "a disabled target's reason": off + ".merge-target__why"
  };
  expectLooks(report, await looks(page, targets), {
    "a target's name": { ink: "text", weight: "400" },
    "a target's meta line": { ink: "muted", weight: "400" },
    "a target's balance": { ink: "text", weight: "400", tabular: true },
    "a disabled target's name": { ink: "muted" },
    "a disabled target's balance": { ink: "muted", tabular: true },
    "a disabled target's reason": { weight: "400" }
  });

  await page.click(".merge-target:has(#merge-target-" + ids.right + ")");
  await page.click("[data-role='merge-continue']");
  await page.waitForSelector("[data-role='merge-identity']");
  await settle(page);
  const figures = { "a term of the sum": ".merge-identity__term b", "the sum's other answer": ".merge-identity__alt" };
  if (phone) figures["a two-line figure"] = ".merge-lines__figure";
  expectLooks(
    report,
    await looks(page, figures),
    Object.fromEntries(Object.keys(figures).map((name) => [name, { tabular: true }]))
  );

  // One operator per place: between the terms while the sum is one line,
  // before the labels where it is a list.
  const sum = await page.$eval("[data-role='merge-identity']", (el) => {
    const shown = (selector) =>
      Array.from(el.querySelectorAll(selector)).filter((node) => node.getClientRects().length > 0).map((node) => node.textContent.trim());
    return { between: shown(".merge-identity__op"), before: shown(".merge-identity__sign") };
  });
  const wanted = phone ? { between: [], before: ["+", "="] } : { between: ["+", "="], before: [] };
  if (JSON.stringify(sum) !== JSON.stringify(wanted)) report("the sum's operators read " + JSON.stringify(sum));

  await page.keyboard.press("Escape");
  await page.waitForSelector("#merge-dialog", { state: "detached" });
}

// The merge of two securities tells them apart by their identifiers.
async function identifiers(page, report) {
  await page.click("#row-kebab-" + ids.security);
  await page.click("[role='menu'] [data-role='menu-merge']");
  await page.fill("[data-role='merge-search'] input", ids.isin);
  const target = "[data-role='merge-target']:not(.is-off)";
  await page.click(target);
  await page.click("[data-role='merge-continue']:enabled");
  await page.waitForSelector("[data-role='merge-pair']");
  await settle(page);
  const faces = await page.$$eval("[data-role='merge-pair'] .mono", (els) => {
    const probe = document.createElement("span");
    probe.style.fontFamily = "var(--font-mono)";
    document.body.appendChild(probe);
    const mono = getComputedStyle(probe).fontFamily;
    probe.remove();
    return els.map((el) => getComputedStyle(el).fontFamily === mono && mono !== getComputedStyle(document.body).fontFamily);
  });
  if (faces.length !== 2) report(faces.length + " identifiers in view");
  if (faces.includes(false)) report("an identifier is not in the monospace face");
}

(async () => {
  const browser = await launchChromium();
  try {
    for (const width of [1200, 390]) {
      const ctx = await context(browser, width);
      const page = await ctx.newPage();
      const label = width + " px";
      await step("accounts", label, async (report) => {
        await open(page, "/portfolios");
        await accountsTable(page, report);
      });
      await step("merge", label, (report) => merge(page, report, width < 600));
      if (width === 1200) await figuresOfPages(page);
      await leave(ctx);
    }
    process.stdout.write(JSON.stringify(found) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
