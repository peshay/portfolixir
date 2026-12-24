// The components every page shares, measured as they are drawn and driven by
// test/browser/shared_components_test.exs, which boots the endpoint and
// passes the base URL, the signed locale cookie and the ids it needs as JSON
// in the only argument. LiveViewTest applies no CSS and runs no client
// script, so no other test sees a dialog's button at the dialog's edge, an
// empty region that takes room, or whether a dismissed question stops a
// delete.
//
// One walk in German, whose words are the longest: each page is opened once
// and asked for its rows of every question (`measuring`, measure.js).
"use strict";

const { settle } = require("./settle");
const { DESKTOP, PHONE, measuring } = require("./measure");

const { ids, open, resize, row, style, survey } = measuring(["footers", "empty", "links", "asks"]);

async function until(page, selector, options) {
  await page.waitForSelector(selector, options);
  await settle(page);
}

// Opens a row's menu and presses its item.
async function choose(page, kebab, item) {
  await page.click(kebab);
  await page.click("[role='menu'] " + item);
}

async function dismiss(page, dialog) {
  await page.keyboard.press("Escape");
  await until(page, dialog, { state: "detached" });
}

// A dialog's buttons at its foot: the outermost stand `right` and `bottom`
// px inside the dialog, and no label breaks.
function footer(page, label, dialog, right, bottom) {
  return row(page, "footers", label, ({ dialog, right, bottom }) => {
    const el = document.querySelector(dialog);
    const buttons = layout.all(".modal-footer button", el);
    if (buttons.length === 0) return ["it has no button"];
    el.scrollTop = el.scrollHeight;
    const boxes = buttons.map(layout.box);
    const [edge, s] = [layout.box(el), getComputedStyle(el)];
    const gaps = [
      edge.right - parseFloat(s.borderRightWidth) - Math.max(...boxes.map((b) => b.right)),
      edge.bottom - parseFloat(s.borderBottomWidth) - Math.max(...boxes.map((b) => b.bottom))
    ];
    return [
      ...(Math.abs(gaps[0] - right) > 1 || Math.abs(gaps[1] - bottom) > 1 ? ["its last button stands " + gaps.map((g) => g.toFixed(1)).join(" and ") + " px from the right and the lower edge, not " + right + " and " + bottom] : []),
      ...(boxes.some((b) => b.left < edge.left + 10) ? ["its first button stands at the left edge"] : []),
      ...buttons.filter((b) => layout.lines(b) > 1).map((b) => "„" + b.textContent.trim() + "“ breaks")
    ];
  }, { dialog, right, bottom });
}

// A dialog whose footer is its own, at both widths.
async function ownFooter(page, label, dialog) {
  for (const width of [PHONE, DESKTOP]) {
    await resize(page, width);
    await footer(page, label, dialog, 18, 18);
  }
}

// A region waiting for its first sentence: a screen reader has it (`role`),
// and nothing on the page stands elsewhere when it, with the slot around it,
// is taken out.
async function empty(page, label, selector, role = "status") {
  const regions = page.locator(selector);
  const heard = await regions.and(page.getByRole(role)).count();
  await row(page, "empty", label, ({ selector, heard }) => {
    const regions = Array.from(document.querySelectorAll(selector));
    if (regions.length === 0) return ["it is not on the page"];
    const findings = regions.some((el) => el.textContent.trim() !== "") ? ["it is not empty"] : [];
    if (heard !== regions.length) findings.push(heard + " of " + regions.length + " are in the accessibility tree");
    const slots = regions.map((el) => el.closest(".inline-result") || el);
    const others = Array.from(document.body.querySelectorAll("*")).filter((el) => layout.drawn(el) && !slots.some((slot) => slot.contains(el)));
    const places = () => others.map((el) => layout.box(el)).map((b) => b.top + " " + b.height);
    const [before, displays] = [places(), slots.map((el) => el.style.display)];
    slots.forEach((el) => (el.style.display = "none"));
    const moved = places().filter((place, i) => place !== before[i]).length;
    slots.forEach((el, i) => (el.style.display = displays[i]));
    return moved > 0 ? [...findings, moved + " elements make room for it"] : findings;
  }, { selector, heard });
}

// A link in the words of a refusal: their own colour, underlined.
function refused(page, label, selector) {
  return row(page, "links", label, (selector) => {
    const el = layout.one(selector);
    if (!el) return ["it is not shown"];
    return layout.differs(el, { color: getComputedStyle(el.parentElement).color, textDecorationLine: "underline", textUnderlineOffset: "2px" });
  }, selector);
}

async function accounts(page) {
  await open(page, "/portfolios");
  await empty(page, "the accounts' result", "#accounts-result .inline-result__region:first-child");
  await empty(page, "the accounts' refusal", "#accounts-result .inline-result__region:last-child", "alert");

  page.once("dialog", (question) => question.accept());
  await choose(page, "#cash-kebab-" + ids.cash, "[data-role='menu-delete']");
  await until(page, "#delete-blocked-dialog[open]");
  await ownFooter(page, "an account that cannot go", "#delete-blocked-dialog");
  await dismiss(page, "#delete-blocked-dialog");

  await choose(page, "#account-kebab-" + ids.depot, "[data-role='menu-merge']");
  await until(page, ".merge-dialog[open] [data-role='merge-continue']:enabled");
  await footer(page, "a merge's first step", ".merge-dialog", 18, 12);
  await page.click(".merge-dialog [data-role='merge-continue']");
  await until(page, ".merge-dialog [data-role='merge-confirm']");
  await empty(page, "a depot merge's note", ".merge-dialog .merge-region[role='status']");
  await empty(page, "a depot merge's refusal", ".merge-dialog .merge-region[role='alert']", "alert");
  await footer(page, "a merge's preview", ".merge-dialog", 18, 12);
  await dismiss(page, ".merge-dialog");

  // An answered change stands 8 px off what is around it.
  const role = page.locator("#accounts-table select").first();
  await role.selectOption(await role.evaluate((el) => Array.from(el.options).find((o) => !o.selected).value));
  await until(page, "#accounts-result .data-note");
  await row(page, "empty", "a result that came", () => {
    const [slot, note] = ["#accounts-result", "#accounts-result .data-note"].map((s) => layout.box(layout.one(s)));
    const gaps = [note.top - slot.top, slot.bottom - note.bottom];
    return gaps.every((gap) => Math.abs(gap - 8) <= 0.5) ? [] : ["it keeps " + gaps.map((g) => g.toFixed(1)).join(" and ") + " px above and below"];
  });
}

async function securities(page) {
  await open(page, "/securities");
  await empty(page, "the securities' result", "#securities-action-result .inline-result__region:first-child");

  page.once("dialog", (question) => question.accept());
  await choose(page, "#row-kebab-" + ids.ruled, "[phx-value-action='delete']");
  await until(page, "#delete-blocked-dialog[open]");
  await ownFooter(page, "a security that cannot go", "#delete-blocked-dialog");
  await refused(page, "a rule that keeps a security", "#delete-blocked-dialog .modal-body a");
  await dismiss(page, "#delete-blocked-dialog");

  await choose(page, "#row-kebab-" + ids.ruled, "[phx-value-action='manage_logo']");
  await until(page, "#logo-override-dialog[open]");
  await ownFooter(page, "a logo's dialog", "#logo-override-dialog");
  await dismiss(page, "#logo-override-dialog");

  await choose(page, "#row-kebab-" + ids.held, "[phx-value-action='merge']");
  await until(page, ".merge-dialog[open] input[type='search']");
  await page.fill(".merge-dialog input[type='search']", "Larkspur");
  await until(page, ".merge-dialog .merge-targets");
  await page.click("[data-role='merge-target'][data-id='" + ids.twin + "']");
  await until(page, ".merge-dialog [data-role='merge-continue']:enabled");
  await page.click(".merge-dialog [data-role='merge-continue']");
  await until(page, ".merge-dialog [data-role='merge-confirm'], .merge-dialog [data-role='merge-back']");
  await empty(page, "a security merge's note", ".merge-dialog .merge-region[role='status']");
  await empty(page, "a security merge's refusal", ".merge-dialog .merge-region[role='alert']", "alert");
  await dismiss(page, ".merge-dialog");
}

async function bookings(page) {
  await open(page, "/transactions");
  await page.click(".column-picker-toggle");
  await until(page, ".column-picker-toggle.is-active");
  await style(page, "links", "an open column picker's button", ".column-picker-toggle.is-active", {
    color: "var(--color-accent)",
    borderTopColor: "var(--color-accent)",
    fontWeight: "700"
  });
  await page.click(".column-picker-toggle");
  await choose(page, "#transaction-list .row-actions__kebab >> nth=0", "[phx-click='ask_delete']");
  await until(page, "#booking-delete-dialog[open]");
  await empty(page, "a booking's delete", "#booking-delete-dialog .booking-delete__region");
  await footer(page, "a booking's delete", "#booking-delete-dialog", 18, 12);
  await dismiss(page, "#booking-delete-dialog");
}

async function risk(page) {
  const cancel = async () => {
    await page.click("#policy-rule-dialog .modal-footer__spacer + button");
    await until(page, "#policy-rule-dialog", { state: "detached" });
  };
  await open(page, "/risk");
  await empty(page, "the rules' result", "#policy-rules-result .inline-result__region:first-child");
  await style(page, "links", "a rule's name", ".policy-rule__name", {
    color: "var(--color-accent)",
    textDecorationLine: "underline",
    fontWeight: "700",
    backgroundColor: "transparent",
    borderTopWidth: "0px",
    borderTopLeftRadius: "0px",
    boxShadow: "none"
  });
  await row(page, "links", "a rule's name", () => {
    const el = layout.one(".policy-rule__name");
    const [height, line] = [layout.box(el).height / layout.lines(el), parseFloat(getComputedStyle(el).lineHeight)];
    return height > line + 0.5 ? ["a line of it is " + height.toFixed(1) + " px high, its words " + line] : [];
  });

  await page.click(".policy-rule__name");
  await until(page, "#policy-rule-dialog[open]");
  await ownFooter(page, "a rule's dialog", "#policy-rule-dialog");
  for (const [width, rows] of [[481, 1], [480, 2], [PHONE, 2]]) {
    await resize(page, width);
    await row(page, "footers", "a rule's dialog", (rows) => {
      const foot = layout.one("#policy-rule-dialog .modal-footer");
      const buttons = layout.all("button", foot);
      const boxes = buttons.map(layout.box);
      const findings = buttons.filter((b) => layout.lines(b) > 1).map((b) => "„" + b.textContent.trim() + "“ breaks");
      if (boxes.length !== 3) return ["it has " + boxes.length + " buttons"];
      if (Math.abs(boxes[0].left - layout.box(foot).left) > 1) findings.push("its first button does not stand at the start");
      if ((boxes[1].top >= boxes[0].bottom) !== (rows === 2)) findings.push("its first button does " + (rows === 2 ? "not " : "") + "have a row of its own");
      if (boxes[1].top !== boxes[2].top) findings.push("the other two do not share a row");
      return findings;
    }, rows);
  }
  await cancel();

  // Without a rule to retire no row stands empty.
  await page.click("[phx-click='new_rule']");
  await until(page, "#policy-rule-dialog[open]");
  await row(page, "footers", "a new rule's dialog", () => {
    const foot = layout.one("#policy-rule-dialog .modal-footer");
    const rows = layout.box(foot).height / layout.box(layout.one("button", foot)).height;
    return rows > 1.2 ? ["its buttons take " + rows.toFixed(1) + " rows"] : [];
  });
  await cancel();
}

async function snapshots(page) {
  await open(page, "/snapshots");
  await empty(page, "the snapshots' result", "#snapshots-action-result .inline-result__region:first-child");
}

async function dashboard(page) {
  await open(page, "/dashboards/" + ids.board);
  await empty(page, "what the total leaves out", ".wealth-card-status");
  await resize(page, PHONE);
  await empty(page, "the period menu's answer", ".dashboard-period-menu__say");
}

async function classification(page) {
  await open(page, "/classifications/" + ids.tree);
  await empty(page, "the classification's result", "#classifications-result .inline-result__region:first-child");
  await empty(page, "what a category's result leaves out", ".category-result-excluded-region");

  await page.click("[phx-click='ask_delete_category'][phx-value-id='" + ids.category + "']");
  await until(page, "#delete-preview-dialog[open]");
  await empty(page, "a category's delete", "#delete-preview-dialog .booking-delete__region");
  await footer(page, "a category's delete", "#delete-preview-dialog", 18, 12);
  await refused(page, "a rule that keeps a category", "#delete-preview-dialog .modal-body a");
  await dismiss(page, "#delete-preview-dialog");

  // The one listener in the root layout asks for every control that carries
  // a question, before LiveView or a hook of the page sees the click.
  const filed = "[data-drag-security='" + ids.ruled + "']";
  const category = "details:has(> summary [phx-value-id='" + ids.category + "'])";
  const asked = [];
  const unassign = async (answer) => {
    page.once("dialog", (question) => {
      asked.push(question.message());
      return answer === "yes" ? question.accept() : question.dismiss();
    });
    await page.click("[data-unassign-selected]");
    await page.waitForTimeout(300);
    await settle(page);
  };
  await page.$eval(category, (el) => (el.open = true));
  await page.click(category + " " + filed);
  await unassign("no");
  const kept = await page.locator(category + " " + filed).count();
  await row(page, "asks", "a question answered no", ({ asked, kept }) => [
    ...(asked.length === 1 && asked[0].length > 0 ? [] : ["it was asked " + asked.length + " times"]),
    ...(kept === 1 ? [] : ["the security left its category all the same"])
  ], { asked, kept });
  await unassign("yes");
  const left = await page.locator(category + " " + filed).count();
  await row(page, "asks", "a question answered yes", ({ asked, left }) => [
    ...(asked.length === 2 ? [] : ["it was asked " + (asked.length - 1) + " times"]),
    ...(left === 0 ? [] : ["the security is still in its category"])
  ], { asked, left });
}

survey([accounts, securities, bookings, risk, snapshots, dashboard, classification]);
