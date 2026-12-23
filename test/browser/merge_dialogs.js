// Where a link to a merge lands on the page, driven in a real Chromium by
// test/browser/merge_dialogs_test.exs, which boots the endpoint and passes
// the base URL, the case and the id of the merge it linked as JSON in the
// only argument.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "errors":
// ["..."]}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);

function check(condition, message, measured) {
  if (!condition) throw new Error(message + " " + JSON.stringify(measured));
}

// D8: the linked entry stands below the top bar, its result focused. Opened
// without the link's fragment, so that the hook alone scrolls: with it
// LiveView scrolls to the section's head too, at times after the hook.
async function record(browser, width) {
  const page = await browser.newPage({ viewport: { width, height: 640 } });
  await visit(page, `${args.base_url}/portfolios?merge=${args.merge_id}`);
  await settle(page);
  const measured = await page.evaluate((id) => {
    const focused = document.activeElement;
    const entry = focused.closest("[data-merge]");
    return {
      bar: document.querySelector(".topbar").getBoundingClientRect().bottom,
      entry: entry && entry.getAttribute("data-merge") === String(id) && entry.getBoundingClientRect().top,
      focused: focused.tagName + (focused.closest("details.merge-manifest[open]") ? " in an open result" : ""),
      window: window.innerHeight
    };
  }, args.merge_id);
  const at = `the linked merge at ${width} px`;
  check(measured.focused === "SUMMARY in an open result", at + ": its result is not focused", measured);
  check(measured.entry >= measured.bar && measured.entry < measured.window / 2, at + ": not brought below the top bar", measured);
  await leave(page);
}

const cases = {
  record: [(b) => record(b, 1280), (b) => record(b, 390)]
};

// Every run of the case is measured, so a failure names each box.
(async () => {
  const browser = await launchChromium();
  const errors = [];
  try {
    for (const run of cases[args.case]) {
      try {
        await run(browser);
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
