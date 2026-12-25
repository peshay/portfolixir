// The states of the shared controls in a real browser, driven by
// test/browser/control_states_test.exs, which boots the endpoint on the
// review seed and passes the base URL, the signed locale cookies and the ids
// it needs as JSON in the only argument. LiveViewTest applies no CSS and
// runs no client script, so a focus ring, a touch size, a disabled look, a
// form row's heights and where the focus goes are measured here.
//
// One walk over the pages that show them, at 1200 px with a mouse and at
// 390 px on a touch screen; each finding is filed under the case it breaks:
//
// - `controls`: each control's focus ring by keyboard, and its touch size;
// - `looks`: a disabled button and a link that look like what they are;
// - `forms`: a form row's heights and gaps, the checkboxes of the forms and
//   lists behind a button, and the error page's gutter;
// - `dismissed`: where the focus goes when an answer is dismissed.
//
// Prints one JSON object on stdout: a list of findings per case, all empty
// when everything holds.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { walk, token, drawn, checkboxes } = require("./walk");

const args = JSON.parse(process.argv[2]);
const { base_url: base, ids } = args;
const found = { controls: [], looks: [], forms: [], dismissed: [] };
const { context, open, step } = walk(args, found);

const RING = "2px solid";
const TOUCH = 44;
const CONTROL = 34;

// The ring `drawer` draws while `control` holds the focus from the keyboard.
async function ring(page, report, name, control, { drawer = control, inset = false } = {}) {
  await page.keyboard.press("Shift");
  await page.locator(control).first().focus();
  await drawn(page);
  const accent = await token(page, "--color-accent");
  const seen = await page.locator(drawer).first().evaluate((el) => {
    const s = getComputedStyle(el);
    return { line: s.outlineWidth + " " + s.outlineStyle, color: s.outlineColor, offset: parseFloat(s.outlineOffset) };
  });
  if (seen.line !== RING || seen.color !== accent) report(name + " draws " + seen.line + " " + seen.color + ", not the accent ring");
  if (inset ? seen.offset >= 0 : seen.offset !== 2) report(name + "'s ring stands at " + seen.offset + " px");
}

async function touch(page, report, name, control, { width = 0, height = TOUCH } = {}) {
  const box = await page.locator(control).first().boundingBox();
  if (!box) return report(name + " is not on the page");
  if (box.width < width || box.height < height) report(name + " is " + box.width + " x " + box.height + " px under a thumb");
}

// The accounts page's controls, at either width: the row's kebab and menu,
// the bucket chip, and the merge's targets and options.
async function accountControls(page, report, phone) {
  const kebab = "#cash-kebab-" + ids.left;
  const item = "[role='menu'] [data-role='menu-merge']";
  const chip = "[data-role='bucket-overflow']";
  const target = "#merge-target-" + ids.right;
  const card = ".merge-target:has(" + target + ")";
  const option = "[data-role='collapse-true']";

  await ring(page, report, "the row's kebab", kebab);
  await ring(page, report, "the overflow chip", chip);
  if (phone) await touch(page, report, "the row's kebab", kebab, { width: TOUCH });
  if (phone) await touch(page, report, "the overflow chip", chip);

  await page.click(kebab);
  await page.waitForSelector(item);
  await ring(page, report, "a row menu's item", item);
  if (phone) await touch(page, report, "a row menu's item", item);

  await page.click(item);
  await page.waitForSelector(target);
  await ring(page, report, "a merge target", target, { drawer: card });
  if (phone) await touch(page, report, "a merge target", card);
  await page.click(card);
  await page.click("[data-role='merge-continue']");
  await page.waitForSelector(option);
  await ring(page, report, "a merge option", option + " input", { drawer: option });
  if (phone) await touch(page, report, "a merge option", option);
  await page.keyboard.press("Escape");
  await page.waitForSelector("#merge-dialog", { state: "detached" });
}

// Opens the form or list `drawer` behind `buttons`, pressed one after the
// other, reads its checkboxes and closes it again.
async function choices(page, report, buttons, drawer) {
  for (const button of buttons) await page.click(button);
  await page.waitForSelector(drawer + " label input[type='checkbox']");
  await settle(page);
  (await checkboxes(page)).findings.forEach(report);
  await page.keyboard.press("Escape");
  await page.waitForSelector(drawer, { state: "detached" });
}

const newAccount = (page, report) => choices(page, report, ["#add-account-button", "[phx-value-mode='depot']"], "#account-dialog-form");

function focused(page) {
  return page.evaluate(() => {
    const el = document.activeElement;
    return el.id ? "#" + el.id : el.tagName.toLowerCase();
  });
}

// Dismisses the answer in `slot` by keyboard and answers what has the focus.
async function dismiss(page, slot) {
  const button = slot + " [data-role='result-dismiss']";
  await page.waitForSelector(button);
  await settle(page);
  await page.focus(button);
  await page.keyboard.press("Enter");
  await page.waitForSelector(button, { state: "detached" });
  await settle(page);
  return focused(page);
}

async function changeRole(page, id) {
  const select = "#liquidity-role-" + id;
  await page.focus(select);
  const next = await page.$eval(select, (el) => Array.from(el.options).find((o) => !o.selected).value);
  await page.selectOption(select, next);
  await page.waitForSelector("#accounts-result [data-role='result-dismiss']");
  await settle(page);
}

function answer(page, slot) {
  return page.$eval(slot, (el) => el.textContent);
}

async function deleteAccount(page, id) {
  await pickFromMenu(page, "#cash-kebab-" + id, "[data-role='menu-delete']");
  await page.waitForSelector("#cash-kebab-" + id, { state: "detached" });
}

async function pickFromMenu(page, kebab, item) {
  await page.click(kebab);
  await page.click("[role='menu'] " + item);
  await page.waitForSelector("[role='menu']", { state: "detached" });
}

function expectFocus(report, seen, wanted) {
  if (seen !== wanted) report("the focus went to " + seen + ", not to " + wanted);
}

async function accounts(browser) {
  const ctx = await context(browser, 1200);
  const page = await ctx.newPage();
  page.on("dialog", (dialog) => dialog.accept());
  await open(page, "/portfolios");

  await step("controls", "the accounts", (report) => accountControls(page, report, false));
  await step("forms", "a new account's buckets", (report) => newAccount(page, report));
  await step("dismissed", "one answer", async (report) => {
    await changeRole(page, ids.left);
    expectFocus(report, await dismiss(page, "#accounts-result"), "#liquidity-role-" + ids.left);
  });
  await step("dismissed", "a second answer in the same words", async (report) => {
    await changeRole(page, ids.left);
    await changeRole(page, ids.right);
    // A click on the note's own words asks for nothing and moves no focus.
    await page.click("#accounts-result .data-note__word");
    expectFocus(report, await focused(page), "body");
    expectFocus(report, await dismiss(page, "#accounts-result"), "#liquidity-role-" + ids.right);
  });
  await step("dismissed", "the answer of a row that is gone", async (report) => {
    await deleteAccount(page, ids.free);
    expectFocus(report, await dismiss(page, "#accounts-result"), "#accounts-heading");
  });
  await step("dismissed", "an answer in other words, the focus moved on before it", async (report) => {
    await deleteAccount(page, ids.spare);
    const shown = await answer(page, "#accounts-result");
    const [asked, moved] = [ids.left, ids.right].map((id) => "#liquidity-role-" + id);
    await page.focus(asked);
    // One task, so the answer cannot come before the focus has left.
    await page.evaluate(
      ([asked, moved]) => {
        const select = document.querySelector(asked);
        select.selectedIndex = Array.from(select.options).findIndex((o) => !o.selected);
        select.dispatchEvent(new Event("change", { bubbles: true }));
        document.querySelector(moved).focus();
      },
      [asked, moved]
    );
    await page.waitForFunction(([slot, shown]) => document.querySelector(slot).textContent !== shown, ["#accounts-result", shown]);
    expectFocus(report, await dismiss(page, "#accounts-result"), moved);
  });
  await leave(ctx);
}

// The securities' split page: its tabs, and two answers from row menus.
async function securities(browser) {
  const ctx = await context(browser, 1200);
  const page = await ctx.newPage();
  await open(page, "/securities/" + ids.security);

  await step("controls", "a security", (report) =>
    ring(page, report, "a tab", ".detail-pane-tab", { inset: true })
  );
  await step("forms", "a security's quotes taken as they are", (report) => choices(page, report, ["#detail-edit"], "dialog[open]"));
  await step("dismissed", "the answers of two row menus", async (report) => {
    const [first, second] = ids.with_isin.map((id) => "#row-kebab-" + id);
    await pickFromMenu(page, first, "[phx-value-action='copy_isin']");
    await pickFromMenu(page, second, "[phx-value-action='copy_isin']");
    expectFocus(report, await dismiss(page, "#securities-action-result"), second);
  });
  await leave(ctx);
}

// A plan's editor, whose refusal names the field to return to: the target of
// one position, in a row its category folds away.
async function plan(browser) {
  const ctx = await context(browser, 1200);
  const page = await ctx.newPage();
  await open(page, "/classifications/" + ids.plan.classification);
  const slot = "#classifications-result";
  const field = "#soll-position-" + ids.plan.category + "-" + ids.plan.security;
  const fold = "#soll-positions-toggle-" + ids.plan.category;
  const refuse = async () => {
    await page.fill(field, "150");
    await page.click("#soll-plan-form button[type='submit']");
    await page.waitForSelector(slot + " [data-role='result-dismiss']");
    await settle(page);
  };

  await step("dismissed", "a refused field", async (report) => {
    await refuse();
    expectFocus(report, await dismiss(page, slot), field);
  });
  await step("dismissed", "a refused field in a row folded away since", async (report) => {
    await refuse();
    await page.click(fold);
    await page.waitForSelector(field, { state: "hidden" });
    expectFocus(report, await dismiss(page, slot), fold);
  });
  await leave(ctx);
}

// The controls of `form` as they stand: each one's box, and its label's.
function measureForm(page, form) {
  return page.$eval(form, (el) => {
    const box = (node) => {
      const r = node.getBoundingClientRect();
      return { left: r.left, right: r.right, top: r.top, bottom: r.bottom, height: Math.round(r.height * 100) / 100 };
    };
    const shown = (node) => node.getClientRects().length > 0;
    return {
      labels: Array.from(el.querySelectorAll("label"))
        .filter((label) => shown(label) && label.querySelector("input:not([type=checkbox]), select, textarea"))
        .map((label) => {
          const control = label.querySelector("input, select, textarea");
          return {
            name: control.name,
            tag: control.tagName.toLowerCase(),
            label: box(label),
            caption: box(label.querySelector("span")),
            control: box(control)
          };
        }),
      buttons: Array.from(el.querySelectorAll("button")).filter(shown).map(box)
    };
  });
}

function near(a, b) {
  return Math.abs(a - b) <= 0.5;
}

async function booking(page, report) {
  await page.click("#open-booking");
  await page.waitForSelector("#booking-drawer .form-grid");
  await settle(page);
  const grid = "#booking-drawer .form-grid";
  const field = (m, name) => m.labels.find((l) => l.name.endsWith("[" + name + "]"));

  const before = await measureForm(page, grid);
  for (const l of before.labels) {
    if (l.tag !== "textarea" && l.control.height !== CONTROL) report(l.name + " is " + l.control.height + " px tall");
    if (!near(l.control.top - l.caption.bottom, 4)) report(l.name + " stands " + (l.control.top - l.caption.bottom) + " px under its label");
  }
  const [quantity, price] = [field(before, "quantity"), field(before, "price")];
  if (!near(price.label.left - quantity.label.right, 16)) report("quantity and price stand " + (price.label.left - quantity.label.right) + " px apart");

  // A refused quantity says so under its field; the price beside it keeps
  // its height.
  const named = (name) => grid + " [name$='[" + name + "]']";
  for (const name of ["securities_account_id", "security_id"]) await page.selectOption(named(name), { index: 1 });
  for (const [name, value] of [["date", "2026-01-05"], ["quantity", "abc"], ["price", "10"]]) await page.fill(named(name), value);
  await settle(page);
  await page.click("#booking-drawer button[type='submit']");
  await page.waitForSelector("#booking-drawer .form-grid .field-error");
  await settle(page);
  const after = await measureForm(page, grid);
  const [refused, beside] = [field(after, "quantity"), field(after, "price")];
  if (refused.label.bottom - refused.control.bottom < 10) report("the refused quantity shows no error under it");
  if (beside.control.height !== CONTROL) report("beside a refused quantity the price is " + beside.control.height + " px tall");
  await page.keyboard.press("Escape");
  await page.waitForSelector("#booking-drawer", { state: "detached" });
}

// Saves a row's note through the drawer its menu opens.
async function edit(page, kebab) {
  await pickFromMenu(page, kebab, "[id^='tx-edit-']");
  await page.waitForSelector("#booking-drawer [name='transaction[notes]']");
  await page.fill("#booking-drawer [name='transaction[notes]']", "checked at " + kebab);
  await page.click("#booking-drawer button[type='submit']");
  await page.waitForSelector("#booking-drawer", { state: "detached" });
  await page.waitForSelector("#transactions-result [data-role='result-dismiss']");
  await settle(page);
}

async function transactions(browser) {
  const ctx = await context(browser, 1200);
  const page = await ctx.newPage();
  await open(page, "/transactions");
  const link = "[data-role='summary-left-out']";

  await step("controls", "the transactions", (report) => ring(page, report, "the left-out link", link));
  await step("looks", "the left-out link", async (report) => {
    const seen = await page.$eval(link, (el) => {
      const s = getComputedStyle(el);
      return { color: s.color, line: s.textDecorationLine, around: getComputedStyle(el.parentElement).color };
    });
    if (seen.color !== (await token(page, "--color-accent")) || seen.color === seen.around) report("it is drawn in " + seen.color);
    if (seen.line !== "underline") report("it is not underlined");
  });
  await step("forms", "the booking form", (report) => booking(page, report));
  await step("forms", "the history's columns", (report) => choices(page, report, ["#tx-column-toggle"], ".column-picker"));
  await step("dismissed", "the answers of two rows edited in the drawer", async (report) => {
    const [first, second] = ids.booked.map((id) => "#tx-kebab-" + id);
    for (const kebab of [first, second]) await edit(page, kebab);
    expectFocus(report, await dismiss(page, "#transactions-result"), second);
  });
  await leave(ctx);
}

// The buckets' forms: one inline row of fields and buttons, and a button of
// no class, disabled the way a page disables it while its action runs.
async function buckets(browser) {
  const ctx = await context(browser, 1200);
  const page = await ctx.newPage();
  await open(page, "/buckets");

  await step("forms", "the bucket form", async (report) => {
    await page.click("button[aria-controls='bucket-form-panel']");
    await page.waitForSelector("#bucket-form", { state: "visible" });
    await settle(page);
    const { labels, buttons } = await measureForm(page, "#bucket-form");
    const [name, color] = labels;
    const [add] = buttons;
    for (const [what, box] of [["the name", name.control], ["the colour", color.control], ["the button", add]]) {
      if (box.height !== CONTROL) report(what + " is " + box.height + " px tall");
      if (!near(box.bottom, name.control.bottom)) report(what + " does not end on the row's lower edge");
    }
    if (!near(color.label.left - name.label.right, 8)) report("the fields stand " + (color.label.left - name.label.right) + " px apart");
    if (!near(name.control.top - name.caption.bottom, 4)) report("the label stands " + (name.control.top - name.caption.bottom) + " px over its field");
  });
  await step("forms", "a view's buckets", (report) =>
    choices(page, report, ["[id^='view-kebab-']", "[role='menu'] [phx-click='edit_view_buckets']"], "#view-bucket-form")
  );
  await step("looks", "a disabled button", async (report) => {
    const button = "#bucket-form button[type='submit']:not([class])";
    const look = () =>
      page.$eval(button, (el) => {
        const s = getComputedStyle(el);
        return { ink: s.color, cursor: s.cursor, shadow: s.boxShadow, ground: s.backgroundColor, border: s.borderTopColor };
      });
    await page.mouse.move(0, 0);
    await drawn(page);
    const enabled = await look();
    await page.$eval(button, (el) => (el.disabled = true));
    await drawn(page);
    const resting = await look();
    const box = await page.locator(button).boundingBox();
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
    await drawn(page);
    const hovered = await look();
    const muted = await token(page, "--color-text-muted");
    for (const [when, seen] of [["at rest", resting], ["under the pointer", hovered]]) {
      if (seen.ink !== muted || seen.ink === enabled.ink) report("its text is " + seen.ink + " " + when);
      if (seen.cursor !== "not-allowed") report("its cursor is " + seen.cursor + " " + when);
      if (seen.shadow !== "none") report("it casts a shadow " + when);
      if (seen.ground !== (await token(page, "--color-bg-elevated"))) report("its ground is " + seen.ground + " " + when);
      if (seen.border !== (await token(page, "--color-border"))) report("its border is " + seen.border + " " + when);
    }
  });
  await leave(ctx);
}

async function phone(browser) {
  const ctx = await context(browser, 390);
  const page = await ctx.newPage();
  await open(page, "/portfolios");
  await step("controls", "the accounts on a touch screen", (report) => accountControls(page, report, true));
  await step("forms", "a new account's buckets on a touch screen", (report) => newAccount(page, report));

  await step("forms", "the error page", async (report) => {
    const answer = await visit(page, base + "/no-such-page");
    if (answer.status() !== 404) report("it answered " + answer.status());
    const gutter = await page.$eval(".error-page", (el) => {
      const range = document.createRange();
      range.selectNodeContents(el);
      const text = range.getBoundingClientRect();
      return { left: text.left, top: parseFloat(getComputedStyle(el).paddingTop) };
    });
    if (!near(gutter.left, 16) || gutter.top !== 16) report("its line stands " + JSON.stringify(gutter) + " from the edges");
  });
  await leave(ctx);
}

(async () => {
  const browser = await launchChromium();
  try {
    // The phone comes first: the accounts' own walk changes and deletes some.
    for (const [name, run] of [["controls", phone], ["controls", accounts], ["controls", securities], ["dismissed", plan], ["looks", transactions], ["forms", buckets]]) {
      await step(name, run.name, () => run(browser));
    }
    process.stdout.write(JSON.stringify(found) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
