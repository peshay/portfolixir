// A row's tiles share their lines (ADR-0062's amendment of 2026-12-03,
// point 2; board 03 A of the I63 set,
// `design-language/mockups/ux-design-2026-12-03-sprint33-i63/`; Sprint 34
// G1), driven in a real Chromium by test/browser/dashboard_lines_test.exs,
// which boots the endpoint on the review seed, stores a fresh copy of the
// template „Überblick“ and of the theme „Rücksetzer“ (and, since G2, a
// third with „Gesamtwert“ at M and L; since C3 a fourth with the new M's;
// since C4 a fifth with the M's that draw companions), and passes the base
// URL and the dashboards' ids as JSON in the only argument.
//
// On the grid (a dashboard 660 px wide or more) each 7rem unit row carries
// the tracks title, figure, line, companions, rest and foot, and a tile is
// a subgrid over the tracks of the rows it spans. So, measured on each
// dashboard at windows of 1200 x 900, 834 x 1112, 760 x 580, 951 x 537 (a
// dashboard of 683 px beside the sidebar) and 694 x 900 (660 px), in the
// page's own Inter and in DejaVu Sans (fonts.js):
//
// - the tiles that START on a row share the top of their title (the
//   head's `h2`), of their figure (`[data-slot='figure']`) and of the
//   figure's line (`[data-slot='line']`), each within 1 px — a slot is
//   compared only between tiles that both draw it;
// - the tiles that END on a row share the top of their footer (the box of
//   `.widget__foot`, whose top border is the footer's hairline), within
//   1 px, a warning line in a footer included;
// - at 1200 px every S and every M is its two units, 2 x 7rem (224 px),
//   within 1 px (the M since Sprint 34 C3: what it draws fits its tile);
// - every S draws its short form at every width (Sprint 34 C2; the
//   amendment's point 1): a figure, and no list (`ul`, `ol`,
//   `.widget-row`, `.attention-list`) outside its head and footer;
// - every link a tile draws takes its own clicks (Sprint 34 C3): at its
//   centre the browser hits the link, not a box over it (`covered`);
// - left out, never cut (Sprint 34 G2; the amendment's point 3): at the
//   five windows and on a phone's 393 x 852, no text inside a tile is cut
//   at its box's edge, by an ellipsis or by a line clamp, or ends in „…“,
//   unless it stands in a name slot (`cuts`, below).
//
// „Zeile“ items (`data-size='row'`) are no subgrid and are left out.
//
// - since the S34 closing act: a name in an S's or an M's line or
//   companions stands on one line (`nameLines`); the texts on one line of
//   a footer share their baseline within 1 px (`footBaselines`, at every
//   width); „Fällig“ M leaves none of its dates out (`dueRows`).
//
// Each dashboard is opened once, in one of three windows side by side. As it
// stands at 1200 px it first answers the walk's own check (`ATTACKS`): one
// rule broken on the page, the rules asked, the page put back. One tile's
// footer drawn 6 px lower and one tile's title too, a list in an S, an M's
// figure 200 px taller, an empty box laid over an M, „Kennzahlen“ M's last
// companion moved across the tile's bottom edge, an S's line cut at its edge
// and with an ellipsis, a name slot cut with an ellipsis, and those of the
// S34 closing act. Then it is measured at every width in both fonts.
//
// Prints one JSON object on stdout: {"errors": [...], "measured": {...},
// "caught": {...}}: what breaks a rule, what each dashboard drew, and what the
// rules named under each attack.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { resize, undone, sideBySide } = require("./walk");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;
const dashboards = args.dashboards;

// The wide grid's windows: the desk, and the narrower grid of an upright
// tablet and an unfolded phone (dashboard_widths.js's WIDE and UNFOLDED);
// then a phone's (Sprint 34 G2), where no grid is drawn and only the cut
// ends are measured.
const SIZES = [
  { width: 1200, height: 900, grid: true },
  { width: 834, height: 1112, grid: true },
  { width: 760, height: 580, grid: true },
  { width: 951, height: 537, grid: true },
  { width: 694, height: 900, grid: true },
  { width: 393, height: 852, grid: false }
];
// What a shared line may be off by.
const SLACK = 1;
// One unit row: 7rem.
const UNIT = 112;

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function open(page, path) {
  await visit(page, base + path + (path.includes("?") ? "&" : "?") + "locale=de");
  const state = await settle(page);
  check(state.connected && state.settled, path + " did not settle: " + JSON.stringify(state));
}

// Each grid tile: its kind, size, first and last unit row, its height, and
// the tops of its title, figure, line and footer (null where it draws none).
function measure(page) {
  return page.evaluate(() => {
    const grid = document.querySelector("[data-role='dashboard-grid']");
    const top = (el) => (el && el.getClientRects().length > 0 && el.checkVisibility() ? el.getBoundingClientRect().top : null);
    const first = (tile, selector) => [...tile.querySelectorAll(selector)].find((el) => el.closest(".dashboard-widget") === tile && el.getClientRects().length > 0 && el.checkVisibility()) || null;
    const display = getComputedStyle(grid).display;
    const tiles = [...grid.children]
      .filter((el) => el.classList.contains("dashboard-widget") && el.dataset.size !== "row")
      .map((el) => {
        const style = getComputedStyle(el);
        const row = Number(el.dataset.row);
        const h = Number(style.getPropertyValue("--widget-h"));
        const r = el.getBoundingClientRect();
        return {
          id: el.id,
          kind: el.dataset.widgetKind,
          size: el.dataset.size,
          row,
          end: row + h - 1,
          height: r.height,
          title: top(el.querySelector(":scope > .widget__head h2")),
          figure: top(first(el, "[data-slot='figure']")),
          line: top(first(el, "[data-slot='line']")),
          footer: top(el.querySelector(":scope > .widget__foot")),
          // The lists its body draws (Sprint 34 C2: none in an S).
          lists: [...el.querySelectorAll("ul, ol, .widget-row, .attention-list")].filter(
            (n) => !n.closest(".widget__head, .widget__foot") && n.getClientRects().length > 0 && n.checkVisibility()
          ).length
        };
      });
    return { display, tiles };
  });
}

const name = (t) => t.kind + " (" + t.size + ", " + t.id + ")";

// Left out, never cut (ADR-0062's amendment of 2026-12-03, point 3; board
// 05 of the I63 set; Sprint 34 G2): inside a dashboard tile, „Zeile“
// included, every drawn text stands whole or is gone. A text is cut where
// one of its lines stands partly inside and partly outside the box its
// clipping ancestors leave (the tile's own edge among them), or where some
// of its lines are shown and others hidden; where it is cut with an active
// `text-overflow: ellipsis` or held to fewer lines by a line clamp; or
// where it ends in „…“ or "...". A part that wrapped whole into a hidden
// line (wrap-and-clip, board 05 (a)) is gone, not cut. Exempt is a name
// slot (`[data-name-slot]`: a security's, a category's, a crash window's, a
// view's or a dashboard's name, the one text that may end in „…“). Text a
// screen reader alone reads (a 1 px box, `clip-path`, `.visually-hidden`)
// and a chart's SVG are not drawn text.
function cuts(page) {
  return page.evaluate(() => {
    const grid = document.querySelector("[data-role='dashboard-grid']");
    if (!grid) return [{ tile: "the page", what: "no dashboard grid" }];
    const drawn = (el) => el.getClientRects().length > 0 && el.checkVisibility({ visibilityProperty: true });
    const unseen = (el, tile) => {
      for (let n = el; n && n !== tile.parentElement; n = n.parentElement) {
        if (n.matches(".visually-hidden, .sr-only, svg, [hidden]")) return true;
        const r = n.getBoundingClientRect();
        if (r.width <= 1 || r.height <= 1) return true;
        const clip = getComputedStyle(n).clipPath;
        if (clip && clip !== "none") return true;
      }
      return false;
    };
    // The box the element's clipping ancestors, up to the tile, leave.
    const clipBox = (el, tile) => {
      const box = { l: -Infinity, t: -Infinity, r: Infinity, b: Infinity };
      for (let n = el; n && n !== tile.parentElement; n = n.parentElement) {
        const style = getComputedStyle(n);
        const x = style.overflowX !== "visible";
        const y = style.overflowY !== "visible";
        if (!x && !y) continue;
        const r = n.getBoundingClientRect();
        const left = r.left + n.clientLeft;
        const top = r.top + n.clientTop;
        if (x) {
          box.l = Math.max(box.l, left);
          box.r = Math.min(box.r, left + n.clientWidth);
        }
        if (y) {
          box.t = Math.max(box.t, top);
          box.b = Math.min(box.b, top + n.clientHeight);
        }
      }
      return box;
    };
    // A line's box is its font's content area, taller than its glyphs:
    // the top and bottom 15 % of an em hold no digit or letter's body, so
    // a clip there cuts nothing a reader sees (a 34 px figure's box stands
    // 2 px over its body's edge, its digits whole).
    const where = (r, box, em) => {
      const v = Math.max(1, 0.15 * em);
      if (r.left >= box.l - 1 && r.right <= box.r + 1 && r.top >= box.t - v && r.bottom <= box.b + v) return "in";
      if (r.right <= box.l + 1 || r.left >= box.r - 1 || r.bottom <= box.t + v || r.top >= box.b - v) return "out";
      return "part";
    };
    const say = (el) => {
      const cls = [...el.classList].slice(0, 2).join(".");
      return el.tagName.toLowerCase() + (cls ? "." + cls : "") + (el.dataset.slot ? "[data-slot=" + el.dataset.slot + "]" : "");
    };
    const quote = (text) => "„" + (text.length > 48 ? text.slice(0, 48) + "⁝" : text) + "“";
    const found = [];
    for (const tile of grid.querySelectorAll(".dashboard-widget")) {
      const named = tile.dataset.widgetKind + " (" + tile.dataset.size + ", " + tile.id + ")";
      const seen = new Set();
      const add = (el, why) => {
        if (seen.has(el)) return;
        seen.add(el);
        found.push({ tile: named, what: say(el) + " " + quote(el.textContent.replace(/\s+/g, " ").trim()) + " " + why });
      };
      const walker = document.createTreeWalker(tile, NodeFilter.SHOW_TEXT);
      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        const el = node.parentElement;
        const text = node.textContent.replace(/\s+/g, " ").trim();
        if (text === "" || el.closest("[data-name-slot]") || !drawn(el) || unseen(el, tile)) continue;
        const style = getComputedStyle(el);
        // The element that clips the text with an ellipsis or a clamp may
        // be the text's own or an ancestor's below the tile.
        let marked = null;
        for (let n = el; n && n !== tile.parentElement && !marked; n = n.parentElement) {
          const s = getComputedStyle(n);
          if (s.textOverflow === "ellipsis" && s.overflowX !== "visible" && n.scrollWidth > n.clientWidth + 1) marked = [n, "cut with an ellipsis"];
          else if (s.webkitLineClamp && s.webkitLineClamp !== "none" && n.scrollHeight > n.clientHeight + 1) marked = [n, "held to " + s.webkitLineClamp + " line(s) by a line clamp"];
        }
        if (marked) {
          add(marked[0], marked[1]);
          continue;
        }
        const range = document.createRange();
        range.selectNodeContents(node);
        const box = clipBox(el, tile);
        const places = [...range.getClientRects()].filter((r) => r.width > 0.5 && r.height > 0.5).map((r) => where(r, box, parseFloat(style.fontSize)));
        if (places.includes("part") || (places.includes("in") && places.includes("out"))) {
          add(el, "cut at its box's edge");
        } else if (places.includes("in") && /(…|\.\.\.)$/.test(text) && style.display !== "none") {
          add(el, "ends in „…“");
        }
      }
    }
    return found;
  });
}

// Every link a tile draws takes its own clicks (Sprint 34 C3): at the
// centre of each drawn link inside the window, the element the browser
// hits is the link or a part of it, never a box of the tile's drawn over
// it (an empty wide form spanned an S's and an M's parts and took their
// clicks).
function covered(page) {
  return page.evaluate(() => {
    const grid = document.querySelector("[data-role='dashboard-grid']");
    if (!grid) return [];
    const found = [];
    for (const tile of grid.querySelectorAll(".dashboard-widget")) {
      const named = tile.dataset.widgetKind + " (" + tile.dataset.size + ", " + tile.id + ")";
      for (const a of tile.querySelectorAll("a[href]")) {
        if (a.getClientRects().length === 0 || !a.checkVisibility({ visibilityProperty: true })) continue;
        if (a.closest(".visually-hidden, details:not([open]) > :not(summary)")) continue;
        // A link that wraps over two lines is measured on its first line's
        // box: its bounding box's centre may fall between its lines.
        const r = [...a.getClientRects()].find((b) => b.width >= 2 && b.height >= 2);
        if (!r) continue;
        const x = r.left + r.width / 2;
        const y = r.top + r.height / 2;
        if (x < 0 || y < 0 || x >= window.innerWidth || y >= window.innerHeight) continue;
        // A link the tile clips away (left out whole) is not drawn.
        let clipped = false;
        for (let n = a.parentElement; n && n !== grid; n = n.parentElement) {
          const st = getComputedStyle(n);
          if (st.overflowX === "visible" && st.overflowY === "visible") continue;
          const b = n.getBoundingClientRect();
          if (x < b.left || x > b.right || y < b.top || y > b.bottom) clipped = true;
        }
        if (clipped) continue;
        const hit = document.elementFromPoint(x, y);
        if (hit && (hit === a || a.contains(hit))) continue;
        // The page's own fixed bars (the phone's tab bar at the window's
        // foot) stand over every tile they pass; only a box of the tile's
        // own is named.
        if (!hit || hit.closest(".dashboard-widget") !== tile) continue;
        found.push({
          tile: named,
          what: "a link „" + a.textContent.replace(/\s+/g, " ").trim().slice(0, 40) + "“ is covered by " +
            (hit ? hit.tagName.toLowerCase() + (hit.className && typeof hit.className === "string" ? "." + hit.className.split(" ")[0] : "") : "nothing")
        });
      }
    }
    return found;
  });
}

// The S34 closing act (correctness lens, finding 2): a name in an S's or
// an M's line or companion is a one-line name slot, so a long name never
// raises the row's shared line track. Each drawn `[data-name-slot]` in a
// tile's line or companions' slot is measured: its text's lines (the
// distinct tops of its client rects) must be one.
function nameLines(page) {
  return page.evaluate(() => {
    const grid = document.querySelector("[data-role='dashboard-grid']");
    if (!grid) return [];
    const found = [];
    for (const tile of grid.querySelectorAll(".dashboard-widget:is([data-size='S'], [data-size='M'])")) {
      const named = tile.dataset.widgetKind + " (" + tile.dataset.size + ", " + tile.id + ")";
      for (const el of tile.querySelectorAll("[data-slot='line'] [data-name-slot], [data-slot='companions'] [data-name-slot]")) {
        if (el.getClientRects().length === 0 || !el.checkVisibility()) continue;
        const range = document.createRange();
        range.selectNodeContents(el);
        const tops = new Set([...range.getClientRects()].filter((r) => r.width > 0.5).map((r) => Math.round(r.top)));
        if (tops.size > 1) found.push({ tile: named, what: "a name slot „" + el.textContent.trim().slice(0, 40) + "“ wraps over " + tops.size + " lines" });
      }
    }
    return found;
  });
}

// The S34 closing act (design critic, finding 7): the texts that stand on
// one line of a footer (the scope, the brief words, the link) share their
// baseline, within 1 px: the bottoms of their first drawn lines, the
// footer's one font size. An empty first part of the scope gave its flex
// box a baseline at its bottom edge, 4 to 5 px under its text's.
function footBaselines(page) {
  return page.evaluate(() => {
    const grid = document.querySelector("[data-role='dashboard-grid']");
    if (!grid) return [];
    const found = [];
    for (const foot of grid.querySelectorAll(".dashboard-widget > .widget__foot")) {
      const tile = foot.parentElement;
      const named = tile.dataset.widgetKind + " (" + tile.dataset.size + ", " + tile.id + ")";
      const parts = [];
      for (const item of foot.children) {
        if (item.getClientRects().length === 0 || !item.checkVisibility()) continue;
        const box = item.getBoundingClientRect();
        const walker = document.createTreeWalker(item, NodeFilter.SHOW_TEXT);
        let line = null;
        for (let n = walker.nextNode(); n && !line; n = walker.nextNode()) {
          if (n.textContent.trim() === "" || n.parentElement.closest("[aria-hidden='true'], .visually-hidden")) continue;
          const range = document.createRange();
          range.selectNodeContents(n);
          line = [...range.getClientRects()].find((r) => r.width > 0.5 && r.top >= box.top - 1 && r.bottom <= box.bottom + 1) || null;
        }
        if (line) parts.push({ name: item.dataset.role || item.className || item.tagName.toLowerCase(), top: line.top, bottom: line.bottom });
      }
      for (let i = 0; i < parts.length; i++) {
        for (let j = i + 1; j < parts.length; j++) {
          const a = parts[i];
          const b = parts[j];
          const overlap = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
          if (overlap < 0.5 * Math.min(a.bottom - a.top, b.bottom - b.top)) continue;
          if (Math.abs(a.bottom - b.bottom) > 1) {
            found.push({ tile: named, what: "the footer's " + a.name + " and " + b.name + " stand " + Math.round(Math.abs(a.bottom - b.bottom) * 10) / 10 + " px apart on one line" });
          }
        }
      }
    }
    return found;
  });
}

// The S34 closing act (correctness lens, finding 2): „Fällig“ M's
// „+n weitere“ counts the dates after the ones it names, so it names
// every date its list holds: no row of its list is left out (wrapped past
// the list's edge, out of its box).
function dueRows(page) {
  return page.evaluate(() => {
    const grid = document.querySelector("[data-role='dashboard-grid']");
    if (!grid) return [];
    const found = [];
    for (const tile of grid.querySelectorAll(".dashboard-widget[data-widget-kind='due'][data-size='M']")) {
      const list = tile.querySelector("ul.widget-due");
      if (!list) continue;
      const box = list.getBoundingClientRect();
      const out = [...list.children].filter((li) => {
        const r = li.getBoundingClientRect();
        return r.left >= box.right - 1 || r.top >= box.bottom - 1 || r.bottom > box.bottom + 1;
      }).length;
      if (out > 0) {
        const more = tile.querySelector("[data-role='upcoming-more']");
        found.push({
          tile: "due (M, " + tile.id + ")",
          what: "leaves out " + out + " of its " + list.children.length + " dates while its footer says „" + (more ? more.textContent.trim() : "") + "“"
        });
      }
    }
    return found;
  });
}

function cutRules(found, at) {
  return found.map((f) => at + ": in " + f.tile + ", " + f.what);
}

// The rules: per row, the slots of the tiles that start on it and the
// footers of the tiles that end on it.
function rules(m, at, desk) {
  const errors = [];
  if (m.display !== "grid") return [at + ": the dashboard draws no grid (" + m.display + ")"];
  const groups = (key) => {
    const by = new Map();
    for (const t of m.tiles) by.set(t[key], [...(by.get(t[key]) || []), t]);
    return by;
  };
  const compare = (tiles, slot, row, what) => {
    const having = tiles.filter((t) => t[slot] !== null);
    if (having.length < 2) return;
    const tops = having.map((t) => t[slot]);
    const spread = Math.max(...tops) - Math.min(...tops);
    if (spread > SLACK) {
      errors.push(
        at + ": the " + slot + "s of the tiles that " + what + " row " + row + " stand " + Math.round(spread * 10) / 10 + " px apart: " +
          having.map((t) => name(t) + " at " + Math.round(t[slot] * 10) / 10).join(", ")
      );
    }
  };
  for (const [row, tiles] of groups("row")) {
    for (const slot of ["title", "figure", "line"]) compare(tiles, slot, row, "start on");
  }
  for (const [row, tiles] of groups("end")) compare(tiles, "footer", row, "end on");
  // Sprint 34 C2 (the amendment's point 1): an S draws its short form at
  // every width, the desk's included: a figure and no list.
  for (const t of m.tiles.filter((t) => t.size === "S")) {
    if (t.figure === null) errors.push(at + ": the S " + name(t) + " draws no figure");
    if (t.lists > 0) errors.push(at + ": the S " + name(t) + " draws a list");
  }
  if (desk) {
    for (const t of m.tiles.filter((t) => t.size === "S" || t.size === "M")) {
      const unit = 2 * UNIT;
      if (Math.abs(t.height - unit) > SLACK) errors.push(at + ": " + name(t) + " is " + Math.round(t.height * 10) / 10 + " px tall, not its two units' " + unit);
    }
  }
  return errors;
}

// One dashboard at every width in both fonts: what breaks a rule, and what was
// measured.
async function measured(page, key) {
  const errors = [];
  const rows = [];
  for (const size of SIZES) {
    await resize(page, size);
    const results = await eachFont(page, async (font) => {
      const m = await measure(page);
      const cut = await cuts(page);
      const cover = await covered(page);
      const at = key + " at " + size.width + " x " + size.height + " (" + font.name + ")";
      const lines = size.grid ? rules(m, at, size.width === SIZES[0].width) : [];
      const names = size.grid ? cutRules(await nameLines(page), at) : [];
      const feet = cutRules(await footBaselines(page), at);
      const due = size.grid ? cutRules(await dueRows(page), at) : [];
      return { at, m, errors: [...lines, ...cutRules(cut, at), ...cutRules(cover, at), ...names, ...feet, ...due] };
    });
    for (const r of results) {
      errors.push(...r.errors);
      rows.push({
        at: r.at,
        tiles: r.m.tiles.length,
        figures: r.m.tiles.filter((t) => t.figure !== null).length,
        lines: r.m.tiles.filter((t) => t.line !== null).length,
        footers: r.m.tiles.filter((t) => t.footer !== null).length
      });
    }
  }
  return { errors, rows };
}

// The walk's own check. By dashboard and name: `break` runs in the page on the
// tile `tile` selects there (with `css`), breaks one rule and answers the id
// of the tile it broke, null for none in particular; `ask` is the measure that
// has to name it.
const GRID = "[data-role='dashboard-grid'] > ";
const asked = {
  rules: async (page, at) => rules(await measure(page), at, true),
  cuts: async (page, at) => cutRules(await cuts(page), at),
  covered: async (page, at) => cutRules(await covered(page), at),
  nameLines: async (page, at) => cutRules(await nameLines(page), at),
  dueRows: async (page, at) => cutRules(await dueRows(page), at),
  footBaselines: async (page, at) => cutRules(await footBaselines(page), at)
};
// Puts a part of a tile that shares its row with another, so there is a line
// to break, 6 px lower.
function lower({ css }) {
  const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget:not([data-size='row'])")];
  const tile = tiles.find((t) => tiles.some((o) => o !== t && o.dataset.row === t.dataset.row && o.dataset.size === t.dataset.size));
  tile.querySelector(css).style.cssText += "position: relative !important; top: 6px !important;";
  return tile.id;
}
// Cuts an S's line: 3rem of it on one line, and what `css` adds.
function cutLine({ tile, css }) {
  const el = document.querySelector(tile);
  el.querySelector("[data-slot='line']").style.cssText += css;
  return el.id;
}
const CUT = "white-space: nowrap !important; overflow: hidden !important; width: 3rem !important; display: block !important;";
const ELLIPSIS = CUT + "text-overflow: ellipsis !important;";
const S = GRID + ".dashboard-widget[data-size='S']";
const M = GRID + ".dashboard-widget[data-size='M']";
const DUE = GRID + ".dashboard-widget[data-widget-kind='due'][data-size='M']";
const ATTACKS = {
  overview: {
    footer: { ask: "rules", css: ":scope > .widget__foot", break: lower },
    title: { ask: "rules", css: ":scope > .widget__head h2", break: lower },
    // A list put into an S's body.
    list: {
      ask: "rules",
      tile: S,
      break: ({ tile }) => {
        const el = document.querySelector(tile);
        const list = document.createElement("ul");
        list.innerHTML = "<li>one</li><li>two</li>";
        el.querySelector("[data-slot='figure']").after(list);
        return el.id;
      }
    },
    // Sprint 34 G2: a text cut outside a name slot, at its edge and with an
    // ellipsis, each named; a name slot cut with an ellipsis is left alone.
    cut: { ask: "cuts", tile: S, css: CUT, break: cutLine },
    ellipsis: { ask: "cuts", tile: S, css: ELLIPSIS, break: cutLine },
    name: {
      ask: "cuts",
      css: ELLIPSIS,
      break: ({ css }) => {
        // The first name longer than the 3rem it is held to.
        const el = [...document.querySelectorAll("[data-role='dashboard-grid'] [data-name-slot]")].find((n) => n.getBoundingClientRect().width > 64 && n.checkVisibility());
        el.style.cssText += css;
        return el.scrollWidth > el.clientWidth + 1 ? el.closest(".dashboard-widget").id : null;
      }
    }
  },
  medium: {
    // Sprint 34 C3: an empty box drawn over an M's body, as the empty wide
    // form was: the links under it are named as covered.
    covered: {
      ask: "covered",
      tile: M,
      break: ({ tile }) => {
        const el = document.querySelector(tile);
        const lid = document.createElement("div");
        lid.style.cssText = "position: absolute; inset: 0; z-index: 5;";
        el.style.position = "relative";
        el.appendChild(lid);
        return el.id;
      }
    },
    // Sprint 34 C3: an M's figure drawn 200 px taller, so its row grows.
    tall: {
      ask: "rules",
      tile: M,
      break: ({ tile }) => {
        const el = document.querySelector(tile);
        el.querySelector("[data-slot='figure']").style.paddingBottom = "200px";
        return el.id;
      }
    },
    // The S34 closing act: a name slot in „Fällig“ M's line let wrap, and its
    // rows made too tall for its list, which then leaves dates out.
    wrap: {
      ask: "nameLines",
      tile: DUE,
      break: ({ tile }) => {
        const el = document.querySelector(tile);
        const slot = el.querySelector("[data-slot='line'] [data-name-slot]");
        slot.style.cssText += "display: inline !important; white-space: normal !important; overflow: visible !important;";
        slot.textContent = "A very long security name that cannot stand on the line of its tile at all";
        return el.id;
      }
    },
    leftout: {
      ask: "dueRows",
      tile: DUE,
      break: ({ tile }) => {
        const el = document.querySelector(tile);
        for (const li of el.querySelectorAll(".widget-due > li")) li.style.cssText += "padding-block: 40px !important;";
        return el.id;
      }
    }
  },
  companions: {
    // Sprint 34 C4 (#1358: „Kennzahlen“ M cut its TTWROR and IRR at the tile's
    // bottom): its last companion's figure stands across the tile's bottom
    // edge, its layout unchanged.
    bottom: {
      ask: "cuts",
      tile: GRID + ".dashboard-widget[data-widget-kind='wealth_key_figures'][data-size='M']",
      break: ({ tile }) => {
        const el = document.querySelector(tile);
        const dd = [...el.querySelectorAll("[data-slot='companions'] dd")].pop();
        const r = dd.getBoundingClientRect();
        dd.style.position = "relative";
        dd.style.top = el.getBoundingClientRect().bottom - r.top - r.height / 2 + "px";
        return el.id;
      }
    }
  },
  total: {
    // The S34 closing act: the scope's first part emptied again. Sprint 41 F4:
    // „Gesamtwert“'s foot lost its „In Vermögen →“, so its scope stands alone;
    // a link to a form shares the line where a kind keeps one („Ziele
    // bearbeiten →“), and the attack draws one beside the scope it empties.
    baseline: {
      ask: "footBaselines",
      tile: GRID + ".dashboard-widget > .widget__foot",
      break: ({ tile }) => {
        const foot = document.querySelector(tile);
        const link = document.createElement("a");
        link.href = "#";
        link.textContent = "Ziele bearbeiten →";
        foot.appendChild(link);
        const style = document.createElement("style");
        style.textContent = '.widget__foot > [data-role="widget-scope"]::before { content: "" !important; }';
        document.head.appendChild(style);
        return foot.parentElement.id;
      }
    }
  }
};

// What the rules name of the tile each of the dashboard's attacks broke.
async function attacked(page, key) {
  const caught = {};
  for (const [name, { ask, break: broken, ...where }] of Object.entries(ATTACKS[key] || {})) {
    caught[name] = await undone(page, async () => {
      const shifted = await page.evaluate(broken, where);
      const errors = await asked[ask](page, "attack at 1200 x 900");
      return { shifted, errors: errors.filter((e) => e.includes(shifted)) };
    });
  }
  return caught;
}

(async () => {
  const browser = await launchChromium();
  const answer = { errors: [], measured: {}, caught: {} };
  try {
    await sideBySide(3, Object.keys(dashboards), async (each) => {
      const context = await browser.newContext({ viewport: SIZES[0] });
      const page = await context.newPage();
      await each(async (key) => {
        await resize(page, SIZES[0]);
        await open(page, "/dashboards/" + dashboards[key]);
        Object.assign(answer.caught, await attacked(page, key));
        const { errors, rows } = await measured(page, key);
        answer.errors.push(...errors);
        answer.measured[key] = rows;
      });
      await leave(context);
    });
  } catch (error) {
    answer.errors.push(String(error && error.message));
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(answer) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
