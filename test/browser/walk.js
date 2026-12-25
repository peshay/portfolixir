// What a walk that files its findings by case shares: a window of a width
// with the language chosen, a page opened and waited for, and a step whose
// findings stand under the case they break. It launches no browser and is no
// walk of its own.
//
//     const { context, open, step } = walk(args, found);
//
// `args` are the walk's own (`base_url`, and `locales`, the language cookie's
// value for each language); `found` holds a list of findings per case.
// `token(page, name)` reads a colour of the page's theme; `drawn(page)` waits
// for the transitions a change started, `resize(page, width)` for those of
// another window width.
"use strict";

const { settle, visit } = require("./settle");

function walk({ base_url: base, locales }, found) {
  // A window `width` px wide, under 600 px a phone with a touch screen.
  async function context(browser, width, locale = "en", options = {}) {
    const phone = width < 600;
    const ctx = await browser.newContext({
      viewport: { width, height: phone ? 844 : 900 },
      hasTouch: phone,
      isMobile: phone,
      ...options
    });
    const domain = new URL(base).hostname;
    await ctx.addCookies([{ name: "portfolixir_locale", value: locales[locale], domain, path: "/" }]);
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

  return { context, open, step };
}

// The colour a token of the page's theme computes to.
function token(page, name) {
  return page.evaluate((token) => {
    const probe = document.createElement("span");
    probe.style.color = "var(" + token + ")";
    document.body.appendChild(probe);
    const { color } = getComputedStyle(probe);
    probe.remove();
    return color;
  }, name);
}

// Every hover, change of state and slide drawn to its end.
function drawn(page) {
  return page.evaluate(async () => {
    await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
    const running = document.getAnimations().filter((a) => a instanceof CSSTransition);
    await Promise.all(running.map((a) => a.finished.catch(() => {})));
  });
}

// The window `width` px wide, once the sidebar has slid to its place there.
async function resize(page, width) {
  await page.setViewportSize({ width, height: 900 });
  await drawn(page);
}

module.exports = { walk, token, drawn, resize };
