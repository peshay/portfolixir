"use strict";
// Shared helpers of the Sprint 37 UAT capture scripts.
const { chromium } = require("playwright");

async function settle(page) {
  await page.waitForFunction(() => document.querySelector("[data-phx-main].phx-connected") !== null);
  await page.waitForFunction(
    () => document.querySelector("[aria-busy='true'], .phx-loading, .value-slot-pending") === null,
    null, { timeout: 30000 }
  ).catch(() => {});
  await page.waitForTimeout(500);
}

async function open(width) {
  const options = process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE
    ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {};
  const browser = await chromium.launch(options);
  const phone = width < 600;
  const context = await browser.newContext({
    viewport: phone ? { width: 393, height: 852 } : { width: 1200, height: 900 },
    deviceScaleFactor: 2, hasTouch: phone, isMobile: phone,
    locale: "de-DE", timezoneId: "UTC"
  });
  const page = await context.newPage();
  page.dialogs = [];
  page.on("dialog", async (dialog) => { page.dialogs.push(dialog.message()); await dialog.accept(); });
  return { browser, context, page };
}

// A picture of one element with a margin; the viewport grows to the page
// first, so the phone's fixed bars stand clear of the section.
async function shot(page, selector, file, opts = {}) {
  const size = page.viewportSize();
  const tall = await page.evaluate(() => document.documentElement.scrollHeight);
  await page.setViewportSize({ width: size.width, height: Math.max(size.height, tall + 200) });
  await page.waitForTimeout(300);
  const loc = page.locator(selector).first();
  const box = await loc.boundingBox();
  const pad = 12;
  const left = Math.max(0, box.x - pad);
  await page.screenshot({
    path: file,
    clip: { x: left, y: Math.max(0, box.y - pad),
            width: Math.min(size.width - left, box.width + 2 * pad),
            height: Math.min(opts.maxHeight || 1e6, box.height + 2 * pad) }
  });
  await page.setViewportSize(size);
}

const text = async (page, selector) =>
  (await page.locator(selector).allInnerTexts()).map((s) => s.replace(/\s+/g, " ").trim());

module.exports = { settle, open, shot, text };
