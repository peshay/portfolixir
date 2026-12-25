// The polish pass on "Securities and the security page" (#1365), driven in
// a real Chromium by test/browser/securities_polish_test.exs, which boots
// the endpoint, seeds the world and passes one JSON argument: the base URL
// and the ids of the booked security, its depot and a Buckets view.
//
// Checks, at 1200 px and at 390 px, that a row menu answers the keys of a
// menu (#858) and that a dialog opened from it gives the focus back to the
// row's kebab (#1340), at 1200 px the thesis
// card's label break and the Termine entry's meta line, and at 390 px that
// the filter sheet stays open over the server's answer. Every check runs and
// each failure is named, so one run shows every line's state.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false,
// "errors": [...]}; the exit status is 0 either way unless the browser
// itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;
const errors = [];

async function connected(page, url) {
  await visit(page, base + url);
  await page.waitForSelector("[data-phx-main].phx-connected");
}

// The first of the selectors whose element is on the page and visible: the
// table's kebab on the desktop, the card's on the phone.
async function visibleId(page, selectors) {
  return page.evaluate((list) => {
    for (const sel of list) {
      for (const el of document.querySelectorAll(sel)) {
        if (el.getClientRects().length > 0) return el.id;
      }
    }
    return null;
  }, selectors);
}

async function activeDescription(page) {
  return page.evaluate(() => {
    const a = document.activeElement;
    if (!a || a === document.body) return "<body>";
    return a.tagName.toLowerCase() + (a.id ? "#" + a.id : "") +
      (a.className ? "." + String(a.className).split(" ").join(".") : "");
  });
}

// A row menu by the keyboard alone: opened with Enter it holds the focus on
// its first item in use, the arrows walk round those in use, Home and End jump,
// and Escape and Tab close it onto the kebab that opened it, the phone row's
// own as well.
async function menuKeys(page, width) {
  await connected(page, SECURITY_ROW.url);
  const kebab = await visibleId(page, SECURITY_ROW.kebabs);
  const menu = "#row-menu-" + args.security_id;
  const count = await openMenu(page, kebab, menu);
  if (count < 3) errors.push("row menu (" + width + " px): " + count + " items in use");
  if (!(await page.locator(menu + " [role='menuitem'][disabled]").count())) errors.push("row menu (" + width + " px): no item out of use");
  const last = count - 1;
  const at = () => page.evaluate((selector) =>
    [...document.querySelectorAll(selector + " [role='menuitem']:not([disabled])")].indexOf(document.activeElement), menu);
  const down = Array.from({ length: last }, (_, i) => ["ArrowDown", i + 1]);
  const steps = [["Enter", 0], ...down, ["ArrowDown", 0], ["ArrowUp", last], ["ArrowUp", last - 1], ["Home", 0], ["End", last]];
  for (const [key, wanted] of steps) {
    if (key !== "Enter") await page.keyboard.press(key);
    const found = await at();
    if (found !== wanted) {
      errors.push("row menu (" + width + " px): " + key + " leads to " +
        (found < 0 ? await activeDescription(page) : "item " + found) + ", not to item " + wanted);
    }
  }
  for (const key of ["Escape", "Tab"]) {
    if (key === "Tab") await openMenu(page, kebab, menu);
    await page.keyboard.press(key);
    try {
      await page.waitForSelector(menu, { state: "detached", timeout: 5000 });
      await page.waitForFunction((id) => document.activeElement && document.activeElement.id === id, kebab,
        { timeout: 2000, polling: "raf" });
    } catch (_) {
      errors.push("row menu (" + width + " px): " + key + " leaves " +
        ((await page.locator(menu).count()) ? "the menu open and " : "") + "the focus on " +
        (await activeDescription(page)) + ", not on #" + kebab);
    }
  }
}

// Opens the menu from its kebab with Enter; answers how many items it has in
// use.
async function openMenu(page, kebab, menu) {
  await page.focus("#" + kebab);
  await page.keyboard.press("Enter");
  await page.waitForSelector(menu, { state: "visible" });
  return page.locator(menu + " [role='menuitem']:not([disabled])").count();
}

// Opens the dialog from the row menu, closes it the way `close` says, and
// expects the focus on the kebab that opened the menu.
async function dialogReturnsFocus(page, spec, close, width) {
  const label = spec.name + " (" + close + ", " + width + " px)";
  const kebab = await visibleId(page, spec.kebabs);
  if (!kebab) {
    errors.push(label + ": no visible kebab among " + spec.kebabs.join(", "));
    return;
  }
  // The keyboard path: the kebab takes the focus and Enter opens the menu.
  await page.focus("#" + kebab);
  await page.keyboard.press("Enter");
  await page.waitForSelector(spec.item, { state: "visible" });
  await page.click(spec.item);
  try {
    await page.waitForSelector(spec.dialog + "[open]", { timeout: 5000 });
  } catch (_) {
    errors.push(label + ": the dialog " + spec.dialog + " did not open");
    return;
  }
  if (close === "Escape") {
    await page.keyboard.press("Escape");
  } else {
    await page.click(spec.dialog + " " + spec.closers[close]);
  }
  await page.waitForSelector(spec.dialog, { state: "detached" });
  try {
    // The hook returns the focus as the dialog leaves the page.
    await page.waitForFunction((id) => document.activeElement &&
      document.activeElement.id === id, kebab, { timeout: 2000, polling: "raf" });
  } catch (_) {
    errors.push(label + ": the focus is on " + (await activeDescription(page)) +
      ", not on #" + kebab);
  }
}

const SECURITY_ROW = {
  url: "/securities",
  kebabs: ["#row-kebab-" + args.security_id, "#phone-kebab-" + args.security_id]
};

const DIALOGS = [
  Object.assign({}, SECURITY_ROW, {
    name: "Securities: Cannot delete",
    item: "#row-menu-" + args.security_id + " [phx-value-action='delete']",
    dialog: "#delete-blocked-dialog",
    // "Retire instead" toggles the flag and keeps the row (a retired row
    // stays listed), so the kebab is still there to take the focus.
    closes: ["Escape", "x", "Cancel", "Retire"],
    closers: {
      x: ".modal-head .icon-button",
      Cancel: ".modal-footer .button-ghost",
      Retire: ".modal-footer .button-primary"
    }
  }),
  Object.assign({}, SECURITY_ROW, {
    name: "Securities: Manage logo",
    item: "#row-menu-" + args.security_id + " [phx-value-action='manage_logo']",
    dialog: "#logo-override-dialog",
    closes: ["Escape", "x"],
    closers: { x: ".modal-head .icon-button" }
  }),
  {
    name: "Accounts: Cannot delete",
    url: "/portfolios",
    kebabs: ["#account-kebab-" + args.depot_id],
    item: "#account-row-menu-" + args.depot_id + " [data-role='menu-delete']",
    dialog: "#delete-blocked-dialog",
    closes: ["Escape", "x", "Cancel"],
    closers: { x: ".modal-head .icon-button", Cancel: ".modal-footer .button-ghost" }
  },
  {
    name: "Buckets: Edit buckets",
    url: "/buckets",
    kebabs: ["#view-kebab-" + args.view_id],
    item: "#view-row-menu-" + args.view_id + " [phx-click='edit_view_buckets']",
    dialog: "#view-bucket-modal",
    closes: ["Escape", "x"],
    closers: { x: ".modal-head .icon-button" }
  }
];

// The thesis card at 1200 px: its longest label breaks at a syllable, which
// `hyphens: auto` asks of the browser under the page's language.
async function thesisLabel(page) {
  await connected(page, "/securities/" + args.security_id + "?tab=research");
  const found = await page.evaluate(() => {
    const dt = Array.from(document.querySelectorAll(".research-thesis__facts dt"))
      .find((el) => el.textContent.trim() === "Invalidierungsbedingung");
    if (!dt) return null;
    return { hyphens: getComputedStyle(dt).hyphens, lang: document.documentElement.lang };
  });
  if (!found) {
    errors.push("thesis card: no label „Invalidierungsbedingung“");
    return;
  }
  if (!/^de\b/.test(found.lang)) errors.push("thesis card: the page's lang is " + found.lang);
  if (found.hyphens !== "auto") {
    errors.push("thesis card: „Invalidierungsbedingung“ has hyphens: " + found.hyphens +
      ", so it breaks anywhere, not at a syllable");
  }
}

// A Termine entry's meta line: no paragraph margins, and its two facts
// separated as every meta line in the app separates them.
async function eventMeta(page) {
  await connected(page, "/securities/" + args.security_id + "?tab=events");
  const meta = await page.evaluate(() => {
    const p = document.querySelector("[data-role='event-entry'] .research-entry__meta");
    if (!p) return null;
    const style = getComputedStyle(p);
    return {
      top: style.marginTop,
      bottom: style.marginBottom,
      text: p.innerText.replace(/\s+/g, " ").trim()
    };
  });
  if (!meta) {
    errors.push("Termine: no meta line in the event entry");
    return;
  }
  if (meta.top !== "0px" || meta.bottom !== "0px") {
    errors.push("Termine: the meta line keeps margins " + meta.top + " / " + meta.bottom);
  }
  if (meta.text !== "Quelle · Zuletzt geprüft 04.11.2026") {
    errors.push("Termine: the meta line reads " + JSON.stringify(meta.text));
  }
}

// The server never renders a dialog's `open`, so its answer to a chip takes
// the attribute off the sheet the chip stands in; the ModalDialog hook opens
// it again, modally.
async function sheetStaysOpen(page) {
  await connected(page, "/securities");
  await page.click("#filter-sheet-toggle");
  await page.waitForSelector("#securities-filter-sheet[open]");
  await page.click("#securities-filter-sheet #sheet-chip-held");
  await page.waitForSelector("#sheet-chip-held[aria-pressed='true']", { state: "attached" });
  const open = await page.evaluate(() => {
    const sheet = document.querySelector("#securities-filter-sheet");
    return sheet.open && sheet.matches(":modal");
  });
  if (!open) errors.push("Securities: the filter sheet closed when the server answered its chip");
}

async function run() {
  const browser = await launchChromium();
  try {
    for (const width of [1200, 390]) {
      const context = await browser.newContext({
        viewport: { width, height: 900 },
        locale: "de-DE"
      });
      const page = await context.newPage();
      const before = errors.length;
      // The row menu's Delete asks first (data-confirm): yes.
      page.on("dialog", (dialog) => dialog.accept());
      await menuKeys(page, width);
      // One page answers for all its dialogs, opened anew after a failure.
      let clean = errors.length === before;
      for (const spec of DIALOGS) {
        for (const close of spec.closes) {
          const failures = errors.length;
          if (!clean || page.url() !== base + spec.url) await connected(page, spec.url);
          await dialogReturnsFocus(page, spec, close, width);
          clean = errors.length === failures;
        }
      }
      if (width === 1200) {
        await thesisLabel(page);
        await eventMeta(page);
      } else {
        await sheetStaysOpen(page);
      }
      await leave(context);
    }
  } finally {
    await leave(browser);
  }
  console.log(JSON.stringify(errors.length ? { ok: false, errors } : { ok: true }));
}

run().catch((error) => {
  console.error(error && error.stack ? error.stack : String(error));
  process.exit(1);
});
