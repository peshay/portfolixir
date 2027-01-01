// The form that names or edits a crash window (#1729), at 1200 and 393 px,
// driven in a real Chromium by test/browser/crash_section_layout_test.exs,
// which boots the endpoint, stores nine windows and passes the page's URL and
// the keys of the windows it opens as one JSON argument.
//
// The form stands over the windows' list, so the button of a lower row opens
// it out of sight. Each button is pressed with its row just under the top bar
// and the list's top over it (`press` fails where it is not), and the walk
// reads where the focus is, what the form calls the window, and whether the
// form lies in the page's free part: under the top bar and over the compact
// window's tab bar.
//
// Prints one JSON object on stdout: {"errors": [...], "opened": n}.
"use strict";

const { launchChromium } = require("./launch");
const { visit, settle, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const FORM = "#crash-window-edit-form";

// The button of a window that shows: the table's, or on a phone its row's.
const button = (page, key) =>
  page.locator(`[data-key="${key}"] :is([data-role=crash-name-open], [data-role=crash-manual-edit])`).filter({ visible: true });

// Where the focus is and what the page shows of the form.
const read = (page) =>
  page.evaluate((selector) => {
    const box = (node) => node && (({ top, bottom }) => ({ top, bottom }))(node.getBoundingClientRect());
    const active = document.activeElement;
    const form = document.querySelector(selector);
    const tabs = document.getElementById("app-tabbar");
    const row = active.closest("[data-key]");
    return {
      tag: active.tagName.toLowerCase(),
      field: active.name || null,
      role: active.getAttribute("data-role"),
      key: row && row.getAttribute("data-key"),
      focus: box(active),
      form: box(form),
      words: form && form.innerText,
      fields: form && Math.max(...[...form.querySelectorAll("label")].map((label) => box(label).bottom)),
      buttons: form && [...form.querySelectorAll("button")].map(box),
      top: document.querySelector(".topbar").getBoundingClientRect().bottom,
      bottom: tabs && tabs.getClientRects().length ? tabs.getBoundingClientRect().top : window.innerHeight
    };
  }, FORM);

const errors = [];
let opened = 0;

const inside = (box, seen) => box && box.top >= seen.top && box.bottom <= seen.bottom;

async function press(page, key) {
  const hidden = await button(page, key).evaluate((node) => {
    const bar = document.querySelector(".topbar").getBoundingClientRect().bottom;
    window.scrollBy(0, node.getBoundingClientRect().top - bar - 8);
    node.focus({ preventScroll: true });
    return node.closest("table, ul").getBoundingClientRect().top < bar;
  });
  if (!hidden) errors.push(key + ": the list's top is in sight when the button is pressed, so the walk measures nothing");
  // By the key: Playwright's own click scrolls the button to the middle first.
  await page.keyboard.press("Enter");
  await page.waitForSelector(FORM, { state: "attached" });
  await settle(page);
}

async function run(browser) {
  for (const width of [1200, 393]) {
    const phone = width < 600;
    const context = await browser.newContext({ viewport: { width, height: 852 }, hasTouch: phone, isMobile: phone, locale: "de-DE" });
    const page = await context.newPage();
    await visit(page, args.url);
    await settle(page);
    await page.evaluate(() => {
      document.getElementById("crash-windows").open = true;
      // Room to scroll the last row under the top bar, as a longer page has.
      document.body.style.paddingBottom = "100vh";
      // Chromium's scroll anchoring moves the page under a patch and brought
      // the form into sight by chance; Safari has none.
      document.documentElement.style.overflowAnchor = "none";
    });

    const opens = async (key, title) => {
      const seen = await read(page);
      const at = `${width} px, ${key}: `;
      opened += 1;
      if (seen.field !== "window[name]") errors.push(at + "the focus is on " + (seen.field || seen.role || seen.tag) + ", not in the name's field");
      if (!inside(seen.form, seen)) errors.push(at + "the form is at " + JSON.stringify(seen.form) + ", outside " + seen.top + " to " + seen.bottom);
      const [save, cancel] = seen.buttons;
      if (save.top !== cancel.top) errors.push(at + "the two buttons stand on two lines");
      if (phone && save.top < seen.fields) errors.push(at + "the buttons stand beside a field");
      if (!seen.words.includes(title)) errors.push(at + "the form reads „" + seen.words + "“, not „" + title + "“");
    };
    const returns = async (key, role, after) => {
      await page.waitForSelector(FORM, { state: "detached", timeout: 5000 });
      await settle(page);
      const seen = await read(page);
      const at = `${width} px, ${key}, after ${after}: `;
      if (seen.key !== key || seen.role !== role) errors.push(at + "the focus is on " + [seen.tag, seen.role, seen.key].join(" ") + ", not on the button");
      else if (!inside(seen.focus, seen)) errors.push(at + "the button is at " + JSON.stringify(seen.focus) + ", outside " + seen.top + " to " + seen.bottom);
    };

    for (const { key, role, title } of args.windows) {
      await press(page, key);
      await opens(key, title);
      await page.click(FORM + " [phx-click=crash_cancel]");
      await returns(key, role, "Abbrechen");

      await press(page, key);
      await page.keyboard.press("End");
      await page.keyboard.type(" " + width);
      await page.keyboard.press("Enter");
      await returns(key, role, "saving");
    }

    // A second button pressed while the form stands: it is the other
    // window's form then.
    const [first, second] = args.windows;
    await press(page, first.key);
    await press(page, second.key);
    await opens(second.key, second.title);
    await page.click(FORM + " [phx-click=crash_cancel]");
    await returns(second.key, second.role, "the second button");
    await leave(context);
  }
}

(async () => {
  const browser = await launchChromium();
  try {
    await run(browser);
  } catch (error) {
    errors.push(String(error && error.message));
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify({ errors, opened }) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
