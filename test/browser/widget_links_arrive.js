// Every link a widget may lead elsewhere by, followed (Sprint 42 L3; plan
// D-1, point 4; ADR-0062's amendment of 2026-12-17, point 3; board
// ux-design-2026-12-17-sprint42/01 ②), driven in a real Chromium by
// test/browser/widget_links_arrive_test.exs, which seeds the review seed,
// stores the starters as the boot stores them and passes the base URL and
// the links as JSON in the only argument.
//
// The register test/invariants/widget_foot_links_test.exs excuses a link
// only for where it leads: a form, or the editor or list that does what a
// widget cannot. This walk holds that it arrives there. Each link is
// clicked on a dashboard that holds its widget, at 393 x 852 (the tab bar
// at the foot) and 1200 x 900 (the sidebar), in the page's own Inter and in
// DejaVu Sans (fonts.js), and on the page it opens:
//
// - a link that names a form: the form's first field is on the page, has a
//   box, lies inside the window and clear of the fixed bars (the sticky top
//   bar `.topbar`, and under 600 px the tab bar `#app-tabbar`), is the
//   element `document.elementFromPoint` hits at its centre, is drawn
//   (no `display: none` or `visibility: hidden`, no opacity near 0 along
//   its ancestors, no `clip-path` or `clip`, not clipped by an ancestor's
//   overflow, its text neither transparent nor in its ground's colour) and
//   has the focus; its label's text holds the same, focus aside (the first
//   slice of 2026-12-18 found „Steuerpflichtige Person“ behind the top bar);
// - a link to an editor or a list: the heading (or the first element) of
//   what its registered reason names holds the same, focus only where the
//   page gives it.
//
// A link not found on its dashboard fails too: a registered link nobody can
// follow is a stale excuse.
//
// `mode: "attack"` is the walk's own check (the story workflow's rules 5
// and 13): on the arrived page it closes the disclosure again, removes the
// form, makes it transparent, draws it in its ground's colour, clips it
// away, pushes it under the top bar and under the tab bar, pushes the
// label under the top bar (scroll-margin-top back to the bar's height
// alone), takes the focus away, and strips a link from its dashboard, each
// on a freshly loaded page, and answers what the walk named for each.
//
// Prints one JSON object as its last line: {"ok": true, ...} or {"ok":
// false, "error": "..."}; the exit status is 0 either way unless the
// browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, follow, leave } = require("./settle");
const { FONTS, checkFonts } = require("./fonts");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;
const WIDTHS = [
  { name: "393", width: 393, height: 852 },
  { name: "1200", width: 1200, height: 900 }
];
const FONT_KEY = "walk-links-font";

// The page's own font, or DejaVu Sans forced on every document the tab
// loads from here on: written at the document's start, before the page
// lays out and before its arrival scrolls a field into view.
function fontInit(key) {
  try {
    const stack = window.sessionStorage.getItem(key);
    if (!stack) return;
    const style = document.createElement("style");
    style.id = "walk-font";
    style.textContent = ":root, :root[data-theme] { --font-sans: " + stack + " !important; }";
    // At the document's start the root may not exist yet: the style goes
    // in as soon as it does.
    if (document.documentElement) {
      document.documentElement.appendChild(style);
    } else {
      const watch = new MutationObserver(() => {
        if (!document.documentElement) return;
        watch.disconnect();
        document.documentElement.appendChild(style);
      });
      watch.observe(document, { childList: true });
    }
  } catch (_) {
    // A document without storage (about:blank) keeps its font.
  }
}

async function useFont(page, font) {
  await page.evaluate(
    ({ key, stack }) => (stack ? window.sessionStorage.setItem(key, stack) : window.sessionStorage.removeItem(key)),
    { key: FONT_KEY, stack: font.stack }
  );
}

async function open(page, path) {
  await visit(page, base + path + (path.includes("?") ? "&" : "?") + "locale=de");
  await settle(page);
}

// The link on its dashboard: an <a> inside the widget of its kind whose
// text is the label, drawn. `strip` (the attack) removes it first.
async function findLink(page, link, strip) {
  return page.evaluate(
    ({ kind, name, strip }) => {
      const found = [...document.querySelectorAll(`[data-widget-kind="${kind}"] a[href]`)].filter(
        (a) => a.textContent.replace(/\s+/g, " ").trim() === name && a.getClientRects().length > 0
      );
      if (strip) found.forEach((a) => a.remove());
      if (strip || found.length === 0) return null;
      document.querySelectorAll("[data-walk-link]").forEach((a) => a.removeAttribute("data-walk-link"));
      found[0].setAttribute("data-walk-link", "");
      return found[0].getAttribute("href");
    },
    { kind: link.kind, name: link.name, strip: !!strip }
  );
}

// What the page shows of the link's target, as a list of named problems
// (none where it arrived). Runs in the page.
function measure({ target, form, focus }) {
  const problems = [];
  const vw = window.innerWidth;
  const vh = window.innerHeight;
  const describe = (node) => {
    if (!node) return "nothing";
    if (node.nodeType !== 1) node = node.parentElement;
    const role = node.getAttribute("data-role");
    return (
      node.tagName.toLowerCase() +
      (node.id ? "#" + node.id : "") +
      (role ? `[data-role=${role}]` : "") +
      (!node.id && !role && node.classList.length ? "." + [...node.classList].slice(0, 2).join(".") : "")
    );
  };
  const rgba = (text) => {
    const m = text.match(/rgba?\(([^)]+)\)/);
    if (!m) return null;
    const parts = m[1].split(/[ ,/]+/).filter(Boolean).map(Number);
    return { r: parts[0], g: parts[1], b: parts[2], a: parts.length > 3 ? parts[3] : 1 };
  };
  const shownBar = (bar) => {
    if (!bar) return null;
    const cs = getComputedStyle(bar);
    const r = bar.getBoundingClientRect();
    if (cs.display === "none" || cs.visibility === "hidden" || r.height === 0 || r.bottom <= 0 || r.top >= vh) return null;
    return r;
  };
  const top = shownBar(document.querySelector(".topbar"));
  const tab = shownBar(document.getElementById("app-tabbar"));
  const topLimit = top ? top.bottom : 0;
  const bottomLimit = tab ? tab.top : vh;

  // One drawn thing: `rect` its box, `node` the element that draws it.
  const check = (name, rect, node) => {
    const found = [];
    for (let n = node; n && n.nodeType === 1; n = n.parentElement) {
      const cs = getComputedStyle(n);
      const at = n === node ? "" : " at " + describe(n);
      if (cs.display === "none") {
        found.push(`${name} is not drawn (display: none${at})`);
        return found;
      }
      // A closed <details> keeps its content's box but draws none of it.
      if (n !== node && n.tagName === "DETAILS" && !n.open && !node.closest("summary")) {
        found.push(`${name} is not drawn (inside the closed disclosure ${describe(n)})`);
        return found;
      }
      if (cs.clipPath && cs.clipPath !== "none") found.push(`${name} is clipped away (clip-path${at})`);
      if (cs.clip && cs.clip !== "auto" && /absolute|fixed/.test(cs.position)) found.push(`${name} is clipped away (clip${at})`);
      if (n !== node && /hidden|clip|auto|scroll/.test(cs.overflowX + cs.overflowY)) {
        const box = n.getBoundingClientRect();
        if (rect.width > 0 && (rect.top < box.top - 1 || rect.bottom > box.bottom + 1 || rect.left < box.left - 1 || rect.right > box.right + 1)) {
          found.push(`${name} is clipped by the overflow of ${describe(n)}`);
        }
      }
    }
    if (rect.width < 1 || rect.height < 1) {
      found.push(`${name} has no box (closed or empty)`);
      return found;
    }
    const cs = getComputedStyle(node);
    if (cs.visibility !== "visible") found.push(`${name} is not drawn (visibility: ${cs.visibility})`);
    let opacity = 1;
    for (let n = node; n && n.nodeType === 1; n = n.parentElement) opacity *= Number(getComputedStyle(n).opacity);
    if (opacity < 0.1) found.push(`${name} is transparent (opacity ${opacity.toFixed(2)} along its ancestors)`);
    const ink = rgba(cs.webkitTextFillColor || cs.color) || rgba(cs.color);
    if (ink && ink.a < 0.1) found.push(`${name} is transparent (its text colour)`);
    let ground = null;
    for (let n = node; n && n.nodeType === 1 && !ground; n = n.parentElement) {
      const bg = rgba(getComputedStyle(n).backgroundColor);
      if (bg && bg.a > 0.5) ground = bg;
    }
    if (ink && ground && ink.a >= 0.1 && Math.abs(ink.r - ground.r) + Math.abs(ink.g - ground.g) + Math.abs(ink.b - ground.b) < 24) {
      found.push(`${name} is drawn in its ground's colour (rgb(${ground.r}, ${ground.g}, ${ground.b}))`);
    }
    const where = `top ${Math.round(rect.top)}, bottom ${Math.round(rect.bottom)} of ${vh}`;
    if (rect.bottom <= 0 || rect.top >= vh || rect.right <= 0 || rect.left >= vw) {
      found.push(`${name} lies outside the window (${where})`);
      return found;
    }
    if (rect.top < -0.5 || rect.bottom > vh + 0.5 || rect.left < -0.5 || rect.right > vw + 0.5) {
      found.push(`${name} lies partly outside the window (${where})`);
    }
    if (top && rect.top < topLimit - 0.5) found.push(`${name} lies under the top bar (${where}; the bar ends at ${Math.round(topLimit)})`);
    if (tab && rect.bottom > bottomLimit + 0.5) found.push(`${name} lies under the tab bar (${where}; the bar starts at ${Math.round(bottomLimit)})`);
    const x = Math.min(Math.max(rect.left + rect.width / 2, 0), vw - 1);
    const y = Math.min(Math.max(rect.top + rect.height / 2, 0), vh - 1);
    const hit = document.elementFromPoint(x, y);
    if (!hit || !(hit === node || node.contains(hit))) found.push(`${name} is covered by ${describe(hit)} at its centre`);
    return found;
  };

  const el = document.querySelector(target);
  if (!el) return { problems: [`${target} is not on the page`], font: null };
  problems.push(...check(target, el.getBoundingClientRect(), el));
  if ((form || focus) && document.activeElement !== el) {
    problems.push(`${target} does not have the focus (it is on ${describe(document.activeElement)})`);
  }
  if (form) {
    const label = el.labels && el.labels[0];
    if (!label) {
      problems.push(`${target} has no label`);
    } else {
      const walker = document.createTreeWalker(label, NodeFilter.SHOW_TEXT, {
        acceptNode: (t) => (t.textContent.trim() && !el.contains(t) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT)
      });
      const text = walker.nextNode();
      if (!text) {
        problems.push(`${target}'s label holds no text`);
      } else {
        const range = document.createRange();
        range.selectNodeContents(text);
        problems.push(...check(`its label „${text.textContent.trim()}“`, range.getBoundingClientRect(), label));
      }
    }
  }
  return { problems, font: getComputedStyle(document.body).fontFamily.split(",")[0].replace(/["']/g, "").trim() };
}

// Follows the link from its dashboard and answers what the walk names.
async function followLink(page, link, { strip = false } = {}) {
  await open(page, link.dashboard);
  const href = await findLink(page, link, strip);
  if (href === null) return { arrived: null, problems: [`„${link.name}“ is not found on its dashboard ${link.dashboard}`] };
  const before = page.url();
  try {
    await follow(page, () =>
      Promise.all([
        page.waitForURL((url) => url.href !== before, { waitUntil: "load", timeout: 20000 }),
        page.click("[data-walk-link]", { timeout: 10000 })
      ])
    );
  } catch (error) {
    const first = String(error && error.message).split("\n")[0];
    return { arrived: null, problems: [`„${link.name}“ (${href}) could not be followed: ${first}`] };
  }
  return arrive(page, link);
}

// The arrived page once its loads have landed and its arrival has run
// (the layout's phx:focus-into-view waits for the next task).
async function arrive(page, link) {
  const state = await settle(page);
  if (!state.connected || !state.settled) {
    return { arrived: page.url(), problems: [`${page.url()} did not settle (${state.pending.join(", ")})`] };
  }
  await page.waitForTimeout(150);
  const read = await page.evaluate(measure, link);
  return { arrived: page.url(), problems: read.problems, font: read.font };
}

// The attacks, each applied to the arrived page; `form` says which apply
// to a form's field, `heading` which to a heading, `wide` which run at
// 1200 px as well as at 393 px (the tab bar's only at 393 px).
const ATTACKS = [
  {
    name: "closed",
    form: true,
    run: (target) => {
      const el = document.querySelector(target);
      const details = el.closest("details");
      if (details) {
        details.open = false;
        return;
      }
      for (let n = el.parentElement; n; n = n.parentElement) {
        if (n.id && document.querySelector(`[aria-controls="${n.id}"]`)) {
          n.hidden = true;
          return;
        }
      }
      throw new Error("no disclosure holds " + target);
    }
  },
  { name: "removed", form: true, heading: true, run: (target) => { const el = document.querySelector(target); (el.closest("form") || el).remove(); } },
  { name: "transparent", form: true, heading: true, run: (target) => { const el = document.querySelector(target); (el.closest("form") || el).style.opacity = "0"; } },
  {
    name: "ground colour",
    form: true,
    heading: true,
    run: (target) => {
      const el = document.querySelector(target);
      // The ground as the walk reads it: the nearest background that is
      // more than half opaque.
      for (let n = el; n; n = n.parentElement) {
        const bg = getComputedStyle(n).backgroundColor;
        const m = bg.match(/rgba?\(([^)]+)\)/);
        const parts = m ? m[1].split(/[ ,/]+/).filter(Boolean).map(Number) : [];
        if (parts.length >= 3 && (parts.length < 4 || parts[3] > 0.5)) {
          el.style.setProperty("color", bg, "important");
          el.style.setProperty("-webkit-text-fill-color", bg, "important");
          return;
        }
      }
    }
  },
  { name: "clipped", form: true, heading: true, run: (target) => { const el = document.querySelector(target); (el.closest("form") || el).style.clipPath = "inset(0 0 100% 0)"; } },
  {
    name: "under the top bar",
    form: true,
    heading: true,
    wide: true,
    run: (target) => {
      const el = document.querySelector(target);
      const bar = document.querySelector(".topbar").getBoundingClientRect();
      const r = el.getBoundingClientRect();
      el.style.transform = `translateY(${bar.top + bar.height / 2 - (r.top + r.height / 2)}px)`;
    }
  },
  {
    name: "under the tab bar",
    form: true,
    heading: true,
    run: (target) => {
      const el = document.querySelector(target);
      const bar = document.getElementById("app-tabbar").getBoundingClientRect();
      const r = el.getBoundingClientRect();
      el.style.transform = `translateY(${bar.top + bar.height / 2 - (r.top + r.height / 2)}px)`;
    }
  },
  {
    // The first slice's defect: the field stops below the bar, its label
    // behind it. Room below the page lets the field reach the top.
    name: "label under the top bar",
    form: true,
    wide: true,
    run: (target) => {
      const el = document.querySelector(target);
      const room = document.createElement("div");
      room.style.height = window.innerHeight * 2 + "px";
      document.querySelector("main, [data-phx-main]").appendChild(room);
      el.style.scrollMarginTop = "var(--topbar-height)";
      el.scrollIntoView({ block: "start" });
    }
  },
  { name: "unfocused", form: true, run: () => document.activeElement && document.activeElement.blur() }
];

async function walk(page) {
  const followed = {};
  const failures = [];
  const fonts = {};
  for (const size of WIDTHS) {
    await page.setViewportSize({ width: size.width, height: size.height });
    for (const font of FONTS) {
      const key = `${size.name}/${font.name}`;
      followed[key] = 0;
      await useFont(page, font);
      for (const link of args.links) {
        const answer = await followLink(page, link);
        if (answer.arrived !== null) followed[key] += 1;
        if (answer.font && answer.font !== font.name) {
          answer.problems.push(`the page was drawn in ${answer.font}, not in ${font.name}`);
        }
        fonts[key] = answer.font || fonts[key];
        if (answer.problems.length > 0) {
          failures.push({ link: link.name, kind: link.kind, width: size.name, font: font.name, arrived: answer.arrived, problems: answer.problems });
        }
      }
    }
  }
  await useFont(page, FONTS[0]);
  return { followed, failures, fonts };
}

async function attack(page) {
  const attacks = [];
  for (const size of WIDTHS) {
    await page.setViewportSize({ width: size.width, height: size.height });
    for (const link of args.links) {
      // At 1200 px only what the width changes: the bars. What hides an
      // element hides it at any width, so it is tried once, at 393 px.
      const mine = ATTACKS.filter(
        (one) =>
          (link.form ? one.form : one.heading) &&
          (size.width < 600 ? true : one.wide) &&
          (!link.attacks || link.attacks.includes(one.name))
      );
      if (mine.length === 0) continue;
      const baseline = await followLink(page, link);
      attacks.push({ attack: "none", link: link.name, width: size.name, problems: baseline.problems });
      if (baseline.problems.length > 0) continue;
      for (const one of mine) {
        // A fresh arrival at the same address for each attack.
        await visit(page, page.url());
        const fresh = await arrive(page, link);
        if (fresh.problems.length > 0) {
          attacks.push({ attack: one.name, link: link.name, width: size.name, problems: ["the reload did not arrive: " + fresh.problems.join("; ")] });
          continue;
        }
        await page.evaluate(one.run, link.target);
        await page.waitForTimeout(50);
        const read = await page.evaluate(measure, link);
        attacks.push({ attack: one.name, link: link.name, width: size.name, problems: read.problems });
      }
    }
    const stripped = await followLink(page, args.links[0], { strip: true });
    attacks.push({ attack: "stale", link: args.links[0].name, width: size.name, problems: stripped.problems });
  }
  return { attacks };
}

(async () => {
  const started = Date.now();
  const browser = await launchChromium();
  try {
    const context = await browser.newContext();
    await context.addInitScript(fontInit, FONT_KEY);
    const page = await context.newPage();
    await page.setViewportSize({ width: WIDTHS[0].width, height: WIDTHS[0].height });
    await open(page, args.links[0].dashboard);
    await checkFonts(page);
    const result = args.mode === "attack" ? await attack(page) : await walk(page);
    await leave(context);
    process.stdout.write(JSON.stringify({ ok: true, ms: Date.now() - started, ...result }) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
