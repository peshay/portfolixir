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
// - and what it reads reaches the screen (Sprint 42 closing act, lens 3
//   F2): hit-tested again with every element and pseudo-element hittable,
//   nothing the pointer passes through covers it, no `filter:
//   opacity(…)` near 0 fades it, and the ink check finds the field, its
//   label's text and the heading's text in the pixels: a screenshot of
//   each box differs from one with its own ink hidden (`inkProblems`), so
//   a filter, a mask, an overlay with `pointer-events: none` or a
//   pseudo-element over it is named;
// - the label's and the heading's text are read on the element that holds
//   their glyphs, at their glyphs' box (Sprint 42 closing act, lens 3 F3),
//   not on the label's or the heading's box: a span that hides them is
//   named; a text under 8 px high, or a field under 16 px, is drawn too
//   small; ink too faint to read is caught by the ink check;
// - and the walk trusts no name (Sprint 42 closing act, lens 3 F4): the
//   target's selector names one element, a form's target is its form's
//   first field (enabled, drawn, not hidden), the page stands at the
//   link's address (path and query, after any redirect), and a label that
//   matches more than one link in its widget is named;
// - a form that names its scope in a line of its own (`beside`, the
//   allowance-order form's „Für … · Steuerjahr …“; Sprint 42 closing act,
//   UAT F-1): that line holds the same, focus aside, so the operator reads
//   for whom and which year the form stores without scrolling;
// - a link to an editor or a list: the heading (or the first element) of
//   what its registered reason names holds the same, focus only where the
//   page gives it;
// - the note a built-in tree shows in the plan editor's place: its focus
//   ring (`ring`) is drawn, clear of the note's words and of what follows
//   it.
//
// A link not found on its dashboard fails too: a registered link nobody can
// follow is a stale excuse.
//
// The two widths are walked side by side, each in a window of its own.
//
// `victims` is the walk's own check (the story workflow's rules 5 and 13): on
// the page a victim's link arrived at it closes the disclosure again, removes the
// form, makes it transparent, draws it in its ground's colour, clips it
// away, pushes it under the top bar and under the tab bar, pushes the
// label under the top bar (scroll-margin-top back to the bar's height
// alone), takes the focus away, and strips a link from its dashboard, takes
// each back before the next, and answers what the walk named for each;
// since lens 3 F2 also a `filter: opacity(0)` and a transparent mask on
// the form or the heading, an opaque overlay with `pointer-events: none`
// over the page and over the field alone, an opaque `::after` over the
// heading and the label's own `::before` over its text; since lens 3 F3
// the label's text in a span that is hidden, transparent or clear, the
// heading's text in a hidden span or at 12 % black, the form at 11 %
// opacity and the field scaled to 5 %; since lens 3 F4 a labelled field
// put first in the form, a look-alike with the target's id first in the
// page, the address changed after the arrival, and the link twice in its
// widget.
//
// Prints one JSON object as its last line: {"ok": true, ...} or {"ok":
// false, "error": "..."}; the exit status is 0 either way unless the
// browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, follow, leave } = require("./settle");
const { FONTS, checkFonts } = require("./fonts");
const { undone } = require("./walk");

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
// text is the label, drawn; {href} or {problem}. `strip` (the attack)
// removes it first, `twin` (the attack „twin link“) puts it twice in its
// widget. A label that matches more than one link in a widget is named
// (Sprint 42 closing act, lens 3 F4): the walk would follow one of them
// on trust.
async function findLink(page, link, strip, twin = false) {
  return page.evaluate(
    ({ kind, name, strip, twin }) => {
      const matching = () =>
        [...document.querySelectorAll(`[data-widget-kind="${kind}"] a[href]`)].filter(
          (a) => a.textContent.replace(/\s+/g, " ").trim() === name && a.getClientRects().length > 0
        );
      let found = matching();
      if (strip) found.forEach((a) => a.remove());
      if (strip || found.length === 0) return { href: null };
      if (twin) {
        found[0].after(found[0].cloneNode(true));
        found = matching();
      }
      const widgets = new Map();
      for (const a of found) {
        const widget = a.closest("[data-widget-kind]");
        widgets.set(widget, (widgets.get(widget) || 0) + 1);
      }
      const most = Math.max(...widgets.values());
      if (most > 1) return { href: null, problem: `„${name}“ matches ${most} links in its widget` };
      document.querySelectorAll("[data-walk-link]").forEach((a) => a.removeAttribute("data-walk-link"));
      found[0].setAttribute("data-walk-link", "");
      // A link inside a disclosure is reached by opening it.
      for (let d = found[0].closest("details"); d; d = d.parentElement.closest("details")) d.open = true;
      return { href: found[0].getAttribute("href") };
    },
    { kind: link.kind, name: link.name, strip: !!strip, twin }
  );
}

// What the page shows of the link's target, as a list of named problems
// (none where it arrived). Runs in the page.
function measure({ target, form, focus, href, beside, ring }) {
  const problems = [];
  // What the ink check (`inkProblems`) screenshots: each drawn thing's box
  // in the window and the node whose ink it hides to compare.
  const inks = [];
  window.__walkInk = [];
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

  // One drawn thing: `rect` its box, `node` the element that draws it,
  // `least` the height under which nobody reads it (Sprint 42 closing act,
  // lens 3 F3: a field 16 px, a text 8 px).
  const check = (name, rect, node, least = 0) => {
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
      // Sprint 42 closing act, lens 3 F2: a filter that draws nothing.
      const faded = /opacity\(\s*([\d.]+)(%?)\s*\)/.exec(cs.filter || "");
      if (faded && Number(faded[1]) / (faded[2] ? 100 : 1) < 0.1) found.push(`${name} is transparent (filter: ${cs.filter}${at})`);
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
    if (rect.height < least) found.push(`${name} is drawn too small (${rect.height.toFixed(1)} px high, under ${least})`);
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
    if (!hit || !(hit === node || node.contains(hit))) {
      found.push(`${name} is covered by ${describe(hit)} at its centre`);
    } else {
      // Sprint 42 closing act, lens 3 F2: what the pointer passes through
      // covers too (`pointer-events: none`); hit-tested again with every
      // element and pseudo-element hittable.
      const through = document.createElement("style");
      through.textContent = "*, *::before, *::after { pointer-events: auto !important; }";
      document.head.appendChild(through);
      const under = document.elementFromPoint(x, y);
      through.remove();
      if (!under || !(under === node || node.contains(under))) found.push(`${name} is covered by ${describe(under)} at its centre (an element the pointer passes through)`);
    }
    return found;
  };
  // A thing for the ink check: `kind` "field" hides the element, "text"
  // the text node's glyphs; the box clipped to the window.
  const ink = (name, rect, node, kind) => {
    const left = Math.max(rect.left, 0);
    const topEdge = Math.max(rect.top, 0);
    const right = Math.min(rect.right, vw);
    const bottom = Math.min(rect.bottom, vh);
    if (right - left < 1 || bottom - topEdge < 1) return;
    window.__walkInk.push(node);
    inks.push({ name, kind, index: window.__walkInk.length - 1, clip: { x: Math.floor(left), y: Math.floor(topEdge), width: Math.ceil(right - Math.floor(left)), height: Math.ceil(bottom - Math.floor(topEdge)) } });
  };
  // The first text node with words inside `root` and outside `skip` that
  // the page lays out (a text with a box, in no `display: none`: a
  // toolbar's label for the phone alone is hidden at the desk, an icon's
  // SVG <title> never drawn), or null; `{any: true}` the first with words.
  const firstText = (root, skip, { any = false } = {}) => {
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
      acceptNode: (t) => (t.textContent.trim() && !(skip && skip.contains(t)) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT)
    });
    for (let t = walker.nextNode(); t; t = walker.nextNode()) {
      const range = document.createRange();
      range.selectNodeContents(t);
      if (any || (range.getClientRects().length > 0 && t.parentElement.checkVisibility())) return t;
    }
    return null;
  };
  const textRect = (text) => {
    const range = document.createRange();
    range.selectNodeContents(text);
    return range.getBoundingClientRect();
  };

  const el = document.querySelector(target);
  if (!el) return { problems: [`${target} is not on the page`], inks: [], font: null };
  // Sprint 42 closing act, lens 3 F4: the target is the one element its
  // selector names, the page stands at the link's address, and a form's
  // target is its form's first field.
  const all = document.querySelectorAll(target).length;
  if (all > 1) problems.push(`${target}: ${all} elements match it`);
  if (href) {
    const address = (u) => u.pathname + "?" + [...new URLSearchParams(u.search)].map(([k, v]) => k + "=" + v).sort().join("&");
    const want = new URL(href, location.href);
    if (address(want) !== address(location)) {
      problems.push(`the page is at ${location.pathname + location.search}, not at the link's address ${want.pathname + want.search}`);
    }
  }
  if (form) {
    const owner = el.form;
    const first = owner
      ? [...owner.elements].find(
          (e) => /^(INPUT|SELECT|TEXTAREA)$/.test(e.tagName) && e.type !== "hidden" && !e.disabled && e.getClientRects().length > 0 && e.checkVisibility({ visibilityProperty: true })
        )
      : null;
    if (!owner) problems.push(`${target} stands in no form`);
    else if (first !== el) problems.push(`${target} is not its form's first field (${describe(first)} is)`);
  }
  problems.push(...check(target, el.getBoundingClientRect(), el, form ? 16 : 0));
  if (form) {
    ink(target, el.getBoundingClientRect(), el, "field");
  } else {
    // The heading's text, not only its box (Sprint 42 closing act, lens 3
    // F3): read where its glyphs stand, on the element that holds them.
    const words = firstText(el);
    if (words) {
      problems.push(...check(`${target}'s text`, textRect(words), words.parentElement, 8));
      ink(`${target}'s text`, textRect(words), words, "text");
    } else {
      ink(target, el.getBoundingClientRect(), el, "field");
    }
  }
  if ((form || focus) && document.activeElement !== el) {
    problems.push(`${target} does not have the focus (it is on ${describe(document.activeElement)})`);
  }
  if (form) {
    const label = el.labels && el.labels[0];
    if (!label) {
      problems.push(`${target} has no label`);
    } else {
      const text = firstText(label, el);
      const words = firstText(label, el, { any: true });
      if (!words) {
        problems.push(`${target}'s label holds no text`);
      } else if (!text) {
        problems.push(...check(`its label „${words.textContent.trim()}“`, textRect(words), words.parentElement, 8));
      } else {
        const name = `its label „${text.textContent.trim()}“`;
        // The element that holds the text, not the label's box (Sprint 42
        // closing act, lens 3 F3).
        problems.push(...check(name, textRect(text), text.parentElement, 8));
        ink(name, textRect(text), text, "text");
      }
    }
  }
  if (ring) {
    const cs = getComputedStyle(el);
    const width = cs.outlineStyle === "none" ? 0 : parseFloat(cs.outlineWidth);
    if (width === 0) problems.push(`${target} draws no focus ring`);
    // The ring's inner and outer edge, as far outside the box.
    const inner = parseFloat(cs.outlineOffset);
    const outer = inner + width;
    const box = el.getBoundingClientRect();
    const range = document.createRange();
    range.selectNodeContents(el);
    const words = [...range.getClientRects()];
    const gaps = {
      left: Math.min(...words.map((r) => r.left)) - box.left,
      right: box.right - Math.max(...words.map((r) => r.right)),
      top: Math.min(...words.map((r) => r.top)) - box.top,
      bottom: box.bottom - Math.max(...words.map((r) => r.bottom))
    };
    for (const [side, gap] of Object.entries(gaps)) {
      if (gap + inner < ring) problems.push(`${target}'s focus ring stands ${(gap + inner).toFixed(1)} px from its words (${side}), under ${ring}`);
    }
    let next = el.nextElementSibling;
    while (next && next.getClientRects().length === 0) next = next.nextElementSibling;
    if (!next) {
      problems.push(`nothing is drawn after ${target}, so its ring is clear of nothing`);
    } else {
      const gap = next.getBoundingClientRect().top - box.bottom - outer;
      if (gap < 1) problems.push(`${target}'s focus ring stands ${gap.toFixed(1)} px from ${describe(next)} after it`);
    }
  }
  if (beside) {
    // The line the form names its scope by (UAT F-1): its whole box, which
    // may wrap, in the window and drawn, its first words in the pixels.
    const line = document.querySelector(beside);
    const words = line && firstText(line, null);
    if (!line) {
      problems.push(`${beside} is not on the page`);
    } else if (!words) {
      problems.push(`${beside} holds no drawn text`);
    } else {
      problems.push(...check(beside, line.getBoundingClientRect(), line, 8));
      ink(`${beside}'s text`, textRect(words), words, "text");
    }
  }
  return { problems, inks, font: getComputedStyle(document.body).fontFamily.split(",")[0].replace(/["']/g, "").trim() };
}

// The ink check (Sprint 42 closing act, lens 3 F2): each drawn thing's box
// screenshotted as the page draws it and again with its own ink hidden
// (the field's element, the text's glyphs); fewer than INK_MIN pixels
// that differ by INK_STEP or more (the sum of the three channels' steps)
// mean nothing of it reaches the screen: a filter, a mask, an overlay the
// pointer passes through, a pseudo-element over it, or ink too faint to
// read. The pixels are compared on a blank page (`scratch`), which no
// content-security policy binds.
const INK_STEP = 120;
const INK_MIN = 12;

async function inkProblems(page, scratch, inks) {
  const problems = [];
  for (const one of inks) {
    const shown = await page.screenshot({ clip: one.clip });
    await page.evaluate(({ index, kind }) => {
      const node = window.__walkInk[index];
      window.__walkInkFocus = document.activeElement;
      if (kind === "field") {
        node.setAttribute("data-walk-ink-visibility", node.style.getPropertyValue("visibility"));
        node.style.setProperty("visibility", "hidden", "important");
      } else {
        const wrap = document.createElement("span");
        wrap.setAttribute("data-walk-ink-wrap", "");
        wrap.style.cssText = "color: transparent !important; -webkit-text-fill-color: transparent !important; text-shadow: none !important;";
        node.parentNode.insertBefore(wrap, node);
        wrap.appendChild(node);
      }
    }, one);
    const hidden = await page.screenshot({ clip: one.clip });
    await page.evaluate(({ index, kind }) => {
      const node = window.__walkInk[index];
      if (kind === "field") {
        const before = node.getAttribute("data-walk-ink-visibility");
        node.removeAttribute("data-walk-ink-visibility");
        if (before) node.style.setProperty("visibility", before);
        else node.style.removeProperty("visibility");
      } else {
        const wrap = node.parentNode;
        wrap.parentNode.insertBefore(node, wrap);
        wrap.remove();
      }
      // A hidden field loses the focus: it goes back where it was.
      const had = window.__walkInkFocus;
      if (had && had !== document.activeElement && typeof had.focus === "function") had.focus({ preventScroll: true });
    }, one);
    const { strong, area } = await scratch.evaluate(
      async ({ a, b, step }) => {
        const pixels = async (b64) => {
          const bytes = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
          const bitmap = await createImageBitmap(new Blob([bytes], { type: "image/png" }));
          const canvas = new OffscreenCanvas(bitmap.width, bitmap.height);
          const context = canvas.getContext("2d");
          context.drawImage(bitmap, 0, 0);
          return context.getImageData(0, 0, bitmap.width, bitmap.height).data;
        };
        const [p, q] = await Promise.all([pixels(a), pixels(b)]);
        let strong = 0;
        for (let i = 0; i < p.length; i += 4) {
          if (Math.abs(p[i] - q[i]) + Math.abs(p[i + 1] - q[i + 1]) + Math.abs(p[i + 2] - q[i + 2]) >= step) strong += 1;
        }
        return { strong, area: p.length / 4 };
      },
      { a: shown.toString("base64"), b: hidden.toString("base64"), step: INK_STEP }
    );
    inkSeen.push({ name: one.name, strong, area });
    if (strong < INK_MIN) {
      const why = await page.evaluate(({ index }) => {
        const node = window.__walkInk[index];
        const hints = [];
        for (let n = node.nodeType === 1 ? node : node.parentElement; n && n.nodeType === 1; n = n.parentElement) {
          const cs = getComputedStyle(n);
          const tag = n.tagName.toLowerCase() + (n.id ? "#" + n.id : "");
          if (cs.filter && cs.filter !== "none") hints.push(`filter: ${cs.filter} at ${tag}`);
          const mask = cs.maskImage || cs.webkitMaskImage;
          if (mask && mask !== "none") hints.push(`mask at ${tag}`);
          if (Number(cs.opacity) < 1) hints.push(`opacity ${cs.opacity} at ${tag}`);
        }
        return hints;
      }, one);
      const hint = why.length > 0 ? why.join(", ") : "covered, or drawn in a colour too faint to read";
      problems.push(`${one.name} shows no ink (${strong} of ${area} px differ from what lies behind it; ${hint})`);
    }
  }
  return problems;
}

// The smallest ink each kind of thing showed on an arrival that passed,
// for the walk's report.
const inkSeen = [];

// The link on the dashboard the page shows: {href} and what the walk names of
// it.
async function onDashboard(page, link, { strip = false, twin = false } = {}) {
  const { href, problem } = await findLink(page, link, strip, twin);
  if (problem) return { href: null, problems: [problem] };
  return { href, problems: href === null ? [`„${link.name}“ is not found on its dashboard ${link.dashboard}`] : [] };
}

// Follows the link from its dashboard and answers what the walk names.
async function followLink(page, link) {
  await open(page, link.dashboard);
  const { href, problems } = await onDashboard(page, link);
  if (href === null) return { arrived: null, problems };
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
  // The page is held to the address the link names (Sprint 42 closing
  // act, lens 3 F4), after any redirect.
  return { href, ...(await arrive(page, { ...link, href })) };
}

// The arrived page once its loads have landed and its arrival has run (the
// layout's phx:focus-into-view does so in a timer of its own, set before the
// one waited for here, so it has run by then).
async function arrive(page, link) {
  const state = await settle(page);
  if (!state.connected || !state.settled) {
    return { arrived: page.url(), problems: [`${page.url()} did not settle (${state.pending.join(", ")})`] };
  }
  await page.evaluate(() => new Promise((done) => setTimeout(done, 0)));
  const read = await readPage(page, link);
  return { arrived: page.url(), problems: read.problems, font: read.font };
}

// The page's problems: what `measure` reads in it and the ink check.
async function readPage(page, link) {
  const read = await page.evaluate(measure, link);
  read.problems.push(...(await inkProblems(page, scratchPage, read.inks)));
  return read;
}
let scratchPage = null;

// Runs `attack` on the arrived page and answers what the walk names, and what
// it still names once the attack is taken back, so none leans on the one before.
async function attacked(page, link, attack) {
  const { problems } = await undone(page, async () => {
    await page.evaluate(attack.run, link.target);
    return readPage(page, link);
  });
  return { problems, left: (await page.evaluate(measure, link)).problems };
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
  { name: "unfocused", form: true, run: () => document.activeElement && document.activeElement.blur() },
  // Sprint 42 closing act, lens 3 F2: drawn invisibly, or covered by what
  // the hit test does not see (an element with `pointer-events: none`, or
  // the target's own pseudo-element, which hit-tests as its owner).
  { name: "filtered", form: true, heading: true, run: (target) => { const el = document.querySelector(target); (el.closest("form") || el).style.filter = "opacity(0)"; } },
  {
    name: "masked",
    form: true,
    heading: true,
    run: (target) => {
      const el = document.querySelector(target);
      const box = el.closest("form") || el;
      box.style.maskImage = "linear-gradient(transparent, transparent)";
      box.style.webkitMaskImage = "linear-gradient(transparent, transparent)";
    }
  },
  {
    name: "overlaid",
    form: true,
    heading: true,
    run: (target) => {
      // The target's ground, opaque: the nearest background more than
      // half opaque, or white.
      const ground = (el) => {
        for (let n = el; n; n = n.parentElement) {
          const m = getComputedStyle(n).backgroundColor.match(/rgba?\(([^)]+)\)/);
          const parts = m ? m[1].split(/[ ,/]+/).filter(Boolean).map(Number) : [];
          if (parts.length >= 3 && (parts.length < 4 || parts[3] > 0.5)) return getComputedStyle(n).backgroundColor;
        }
        return "rgb(255, 255, 255)";
      };
      const veil = document.createElement("div");
      veil.style.cssText = "position: fixed; inset: 0; pointer-events: none; z-index: 2147483647; background: " + ground(document.querySelector(target));
      document.body.appendChild(veil);
    }
  },
  {
    name: "field overlaid",
    form: true,
    run: (target) => {
      const ground = (el) => {
        for (let n = el; n; n = n.parentElement) {
          const m = getComputedStyle(n).backgroundColor.match(/rgba?\(([^)]+)\)/);
          const parts = m ? m[1].split(/[ ,/]+/).filter(Boolean).map(Number) : [];
          if (parts.length >= 3 && (parts.length < 4 || parts[3] > 0.5)) return getComputedStyle(n).backgroundColor;
        }
        return "rgb(255, 255, 255)";
      };
      const r = document.querySelector(target).getBoundingClientRect();
      const veil = document.createElement("div");
      veil.style.cssText = `position: fixed; left: ${r.left - 2}px; top: ${r.top - 2}px; width: ${r.width + 4}px; height: ${r.height + 4}px; pointer-events: none; z-index: 2147483647; background: ${ground(document.querySelector(target))}`;
      document.body.appendChild(veil);
    }
  },
  {
    name: "heading veiled",
    heading: true,
    run: (target) => {
      const ground = (el) => {
        for (let n = el; n; n = n.parentElement) {
          const m = getComputedStyle(n).backgroundColor.match(/rgba?\(([^)]+)\)/);
          const parts = m ? m[1].split(/[ ,/]+/).filter(Boolean).map(Number) : [];
          if (parts.length >= 3 && (parts.length < 4 || parts[3] > 0.5)) return getComputedStyle(n).backgroundColor;
        }
        return "rgb(255, 255, 255)";
      };
      const el = document.querySelector(target);
      el.setAttribute("data-walk-veil", "");
      const style = document.createElement("style");
      style.textContent = `[data-walk-veil] { position: relative !important; } [data-walk-veil]::after { content: ""; position: absolute; inset: 0; z-index: 1; background: ${ground(el)}; }`;
      document.head.appendChild(style);
    }
  },
  {
    name: "label veiled",
    form: true,
    run: (target) => {
      // An opaque `::before` of the label over its text alone (a label
      // may hold its field).
      const ground = (el) => {
        for (let n = el; n; n = n.parentElement) {
          const m = getComputedStyle(n).backgroundColor.match(/rgba?\(([^)]+)\)/);
          const parts = m ? m[1].split(/[ ,/]+/).filter(Boolean).map(Number) : [];
          if (parts.length >= 3 && (parts.length < 4 || parts[3] > 0.5)) return getComputedStyle(n).backgroundColor;
        }
        return "rgb(255, 255, 255)";
      };
      const el = document.querySelector(target);
      const label = el.labels[0];
      const walker = document.createTreeWalker(label, NodeFilter.SHOW_TEXT, { acceptNode: (t) => (t.textContent.trim() && !el.contains(t) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT) });
      const range = document.createRange();
      range.selectNodeContents(walker.nextNode());
      const t = range.getBoundingClientRect();
      const l = label.getBoundingClientRect();
      label.setAttribute("data-walk-veil", "");
      const style = document.createElement("style");
      style.textContent = `[data-walk-veil] { position: relative !important; } [data-walk-veil]::before { content: ""; position: absolute; left: ${t.left - l.left - 2}px; top: ${t.top - l.top - 2}px; width: ${t.width + 4}px; height: ${t.height + 4}px; z-index: 1; background: ${ground(label)}; }`;
      document.head.appendChild(style);
    }
  },
  // Sprint 42 closing act, lens 3 F3: the label's and the heading's text
  // hidden while their boxes stay, ink too faint to read, a field too
  // small to see.
  ...[
    ["label text in a hidden span", "visibility: hidden"],
    ["label text in a faded span", "opacity: 0"],
    ["label text in a clear span", "color: transparent"]
  ].map(([name, css]) => ({
    name,
    form: true,
    run: new Function(
      "target",
      `const el = document.querySelector(target);
      const label = el.labels[0];
      const walker = document.createTreeWalker(label, NodeFilter.SHOW_TEXT, { acceptNode: (t) => (t.textContent.trim() && !el.contains(t) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT) });
      const text = walker.nextNode();
      const span = document.createElement("span");
      span.style.cssText = "${css} !important";
      text.parentNode.insertBefore(span, text);
      span.appendChild(text);`
    )
  })),
  {
    name: "heading text hidden",
    heading: true,
    run: (target) => {
      const el = document.querySelector(target);
      const span = document.createElement("span");
      span.style.setProperty("visibility", "hidden", "important");
      while (el.firstChild) span.appendChild(el.firstChild);
      el.appendChild(span);
    }
  },
  { name: "heading faint", heading: true, run: (target) => document.querySelector(target).style.setProperty("color", "rgba(0, 0, 0, 0.12)", "important") },
  { name: "form at 11 %", form: true, run: (target) => { const el = document.querySelector(target); (el.closest("form") || el).style.opacity = "0.11"; } },
  // Sprint 42 closing act, lens 3 F4: another field first in the form, a
  // look-alike with the same id first in the page, the address changed
  // after the arrival.
  {
    name: "a field before it",
    form: true,
    run: (target) => {
      const label = document.createElement("label");
      label.textContent = "Weitere Angabe ";
      const input = document.createElement("input");
      input.name = "walk_extra";
      label.appendChild(input);
      document.querySelector(target).form.prepend(label);
    }
  },
  {
    name: "look-alike first",
    form: true,
    heading: true,
    run: (target) => {
      const el = document.querySelector(target);
      document.querySelector("main, [data-phx-main]").prepend(el.cloneNode(true));
    }
  },
  { name: "address changed", form: true, heading: true, run: () => history.replaceState(history.state, "", location.pathname) },
  {
    name: "field scaled to 5 %",
    form: true,
    run: (target) => {
      const el = document.querySelector(target);
      el.style.transformOrigin = "0 0";
      el.style.transform = "scale(0.05)";
    }
  }
];

// Every link at one width, in each font.
async function walk(page, size) {
  const followed = {};
  const failures = [];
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
      if (answer.problems.length > 0) {
        failures.push({ link: link.name, kind: link.kind, width: size.name, font: font.name, arrived: answer.arrived, problems: answer.problems });
      }
    }
  }
  await useFont(page, FONTS[0]);
  return { followed, failures };
}

// The victims at one width, each link followed once and attacked where it
// arrived.
async function attack(page, size) {
  const attacks = [];
  for (const link of args.victims) {
    // At 1200 px only what the width changes: the bars. What hides an
    // element hides it at any width, so it is tried once, at 393 px.
    const mine = ATTACKS.filter(
      (one) =>
        (link.form ? one.form : one.heading) &&
        (size.width < 600 ? true : one.wide) &&
        (!link.attacks || link.attacks.includes(one.name))
    );
    if (mine.length === 0) continue;
    const named = (attack, problems) => attacks.push({ attack, link: link.name, width: size.name, problems });
    const baseline = await followLink(page, link);
    named("none", baseline.problems);
    if (baseline.problems.length > 0) continue;
    for (const one of mine) {
      const { problems, left } = await attacked(page, { ...link, href: baseline.href }, one);
      named(one.name, problems);
      if (left.length > 0) {
        named("none", [`„${one.name}“ was not taken back: ` + left.join("; ")]);
        break;
      }
    }
  }
  const [link] = args.victims;
  await open(page, link.dashboard);
  if (size.width < 600) {
    attacks.push({ attack: "twin link", link: link.name, width: size.name, problems: (await onDashboard(page, link, { twin: true })).problems });
  }
  attacks.push({ attack: "stale", link: link.name, width: size.name, problems: (await onDashboard(page, link, { strip: true })).problems });
  return attacks;
}

// One width in a window of its own.
async function atWidth(browser, size) {
  const context = await browser.newContext({ viewport: { width: size.width, height: size.height } });
  await context.addInitScript(fontInit, FONT_KEY);
  const page = await context.newPage();
  await open(page, args.links[0].dashboard);
  await checkFonts(page);
  const walked = await walk(page, size);
  const attacks = args.victims ? await attack(page, size) : [];
  await leave(context);
  return { ...walked, attacks };
}

(async () => {
  const started = Date.now();
  const browser = await launchChromium();
  try {
    scratchPage = await (await browser.newContext()).newPage();
    const walked = await Promise.all(WIDTHS.map((size) => atWidth(browser, size)));
    // The faintest ink an arrival showed, by what it was (a field, a label,
    // a heading's text).
    const faintest = {};
    for (const one of inkSeen) {
      const kind = one.name.startsWith("its label") ? "label" : one.name.endsWith("'s text") ? "text" : "field";
      if (one.strong >= INK_MIN && (!faintest[kind] || one.strong < faintest[kind].strong)) faintest[kind] = one;
    }
    process.stdout.write(
      JSON.stringify({
        ok: true,
        ms: Date.now() - started,
        faintest,
        followed: Object.assign({}, ...walked.map((one) => one.followed)),
        failures: walked.flatMap((one) => one.failures),
        attacks: walked.flatMap((one) => one.attacks)
      }) + "\n"
    );
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
