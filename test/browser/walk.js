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
// another window width; `checkboxes(page)` reads every checkbox the page draws;
// `undone(page, attempt)` takes back what an attempt changed on the page;
// `touch(page)` puts the loaded page under a finger; `sideBySide(count, queue,
// window)` opens a queue's pages in several windows at once.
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
    const running = document.getAnimations().filter((a) => a.playState === "running" && Number.isFinite(a.effect.getComputedTiming().endTime));
    await Promise.all(running.map((a) => a.finished.catch(() => {})));
  });
}

// The window at `size`, a width in px or {width, height}, once the sidebar has
// slid to its place there.
async function resize(page, size) {
  await page.setViewportSize(typeof size === "number" ? { width: size, height: 900 } : size);
  await drawn(page);
}

// Runs `attempt` and takes back every change it made to the page: a style
// added, a node moved or dropped, an attribute set, the scroll, the address, the
// focus. A defect drawn on a loaded page, or a box narrowed, leaves the page as
// it was for the next question, without loading it again. What changes no
// document (a box checked) is not taken back.
async function undone(page, attempt) {
  await page.evaluate(() => {
    const changes = [];
    const observer = new MutationObserver((list) => changes.push(...list));
    observer.observe(document, { subtree: true, childList: true, attributes: true, attributeOldValue: true, characterData: true, characterDataOldValue: true });
    const { scrollX, scrollY } = window;
    const { state } = history;
    const { href } = location;
    const focused = document.activeElement;
    window.__walkTakeBack = () => {
      changes.push(...observer.takeRecords());
      observer.disconnect();
      for (const { type, target, attributeName, oldValue, addedNodes, removedNodes, nextSibling } of changes.reverse()) {
        if (type === "characterData") target.data = oldValue;
        else if (type === "attributes" && oldValue === null) target.removeAttribute(attributeName);
        else if (type === "attributes") target.setAttribute(attributeName, oldValue);
        else {
          for (const node of addedNodes) node.remove();
          for (const node of removedNodes) target.insertBefore(node, nextSibling);
        }
      }
      if (location.href !== href) history.replaceState(state, "", href);
      window.scrollTo({ left: scrollX, top: scrollY, behavior: "instant" });
      if (focused !== document.activeElement) {
        document.activeElement.blur();
        focused.focus({ preventScroll: true });
      }
    };
  });
  try {
    return await attempt();
  } finally {
    await page.evaluate(() => window.__walkTakeBack());
  }
}

// The loaded page under a finger from here on, as a context opened with
// `hasTouch` has it: `pointer: coarse` holds, `hover` does not. Ask what a mouse
// sees first, since Chromium does not give the hover back.
async function touch(page) {
  const session = await page.context().newCDPSession(page);
  await session.send("Emulation.setTouchEmulationEnabled", { enabled: true });
}

// Runs `window(each)` `count` times at once over one `queue`. `each(run)` hands
// `run` the entries this window takes, and ends once the queue is empty and no
// window runs an entry that may still add to it.
async function sideBySide(count, queue, window) {
  let running = 0;
  const each = async (run) => {
    while (queue.length > 0 || running > 0) {
      if (queue.length === 0) {
        await new Promise((done) => setTimeout(done, 20));
        continue;
      }
      running += 1;
      await run(queue.shift()).finally(() => (running -= 1));
    }
  };
  await Promise.all(Array.from({ length: count }, () => window(each)));
}

// A checkbox and its words are one control: the box before the words, on one
// line with them, 14 px on a side and in the app's colour. Answers how many
// the page draws as it stands, and what breaks this, each named by its words.
async function checkboxes(page) {
  const accent = await token(page, "--color-accent");
  return page.evaluate((accent) => {
    const wordsOf = (label) => {
      const range = document.createRange();
      const texts = document.createTreeWalker(label, NodeFilter.SHOW_TEXT);
      const rects = [];
      while (texts.nextNode()) {
        range.selectNodeContents(texts.currentNode);
        rects.push(...Array.from(range.getClientRects()).filter((r) => r.width > 2 && r.height > 2));
      }
      if (rects.length === 0) return null;
      const [tops, bottoms] = [rects.map((r) => r.top), rects.map((r) => r.bottom)];
      return { left: Math.min(...rects.map((r) => r.left)), middle: (Math.min(...tops) + Math.max(...bottoms)) / 2 };
    };
    const drawn = Array.from(document.querySelectorAll("label input[type='checkbox']")).filter((el) => el.getClientRects().length > 0);
    const findings = drawn.flatMap((input) => {
      const label = input.closest("label");
      const [box, words] = [input.getBoundingClientRect(), wordsOf(label)];
      const drawnIn = getComputedStyle(input).accentColor;
      const breaks = [];
      if (!words) breaks.push("has no words drawn");
      else if (box.right > words.left || Math.abs((box.top + box.bottom) / 2 - words.middle) > 2) breaks.push("does not stand beside its words");
      if (Math.abs(box.width - 14) > 0.5 || Math.abs(box.height - 14) > 0.5) breaks.push("is " + box.width + " x " + box.height + " px");
      if (drawnIn !== accent) breaks.push("is drawn in " + drawnIn);
      return breaks.map((what) => "the box of „" + label.textContent.trim().replace(/\s+/g, " ") + "“ " + what);
    });
    return { drawn: drawn.length, findings };
  }, accent);
}

module.exports = { walk, token, drawn, resize, undone, touch, sideBySide, checkboxes };
