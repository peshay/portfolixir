// The dashboard by the window's width (ADR-0062 §1, §4, §6, as amended on
// 2026-12-08, point 3, and on 2026-12-10; planning board
// ux-design-2026-12-10-sprint39/02; Sprint 39 W1, which rewrote the walk
// Sprint 31 D8 began), driven in a real Chromium by
// test/browser/dashboard_widths_test.exs, which boots the endpoint on the
// review seed, stores four size dashboards holding every registered kind in
// every grid size the registry allows it (S, M, L, XL), and passes the base
// URL, the dashboards' paths and the mode as JSON in the only argument.
// LiveViewTest applies no CSS, so this is where the three width classes are
// measured, on `/` („Überblick“, which the test stores as „Anpassen“ does:
// the one starter with sized tiles, the other four hold sections only) and
// on the four size dashboards:
//
// - one column (375, 393 and 440 px, a phone's window): each tile the full
//   width, as high as its content, under the one before, in the stored
//   reading order (row, then col); every sized tile (S, M, L, XL) shows the
//   grid's form and draws no compact form; nothing of a sized tile stands
//   outside its tile, and no plot of it draws two of its values across
//   each other (a plot with no height); the page never scrolls sideways;
//   every visible text
//   in the grid, the dashboard's bar and the tab bar at 12 px or more (an
//   SVG text at the size it is drawn); every target a thumb presses at
//   44 px each way.
// - two units (640 and 690 px, an unfolded phone held upright, 600 x 390
//   with the rail, and 910 px
//   beside the sidebar: a window from 600 px with a dashboard under
//   660 px): an M, an L, an XL and a section both units wide; two S that
//   follow one another in the reading order share a row, one unit each,
//   and an S with no S beside it takes both (`data-units`, which the walk
//   checks against the pairing of the stored sizes); the reading order; the
//   grid's form on every sized tile and nothing outside it; the text floor.
// - one content: every sized tile shows the same slots (`data-slot`), the
//   same figure's text and the same count of rows at 393, 690 and 1200 px,
//   in each font, and (Sprint 39 W4) the same cells per table column and
//   the same count of figures in its list rows: no column a size shows on
//   the grid is left out in another class; the walk says how many tiles it
//   compared and fails on none.
// - no row's text spills out of its box, its row or the tile's inside
//   (Sprint 39 W4; the S39 closing act), in the narrow classes, at
//   1200 px and on the narrower grids (834 x 1112, 1024 x 768 and
//   951 x 537 beside the sidebar, 694 x 900); at 1200 px a row of „Allokation und Drift“ holds an amount of
//   seven digits (the polish list's line on it), on each dashboard that
//   draws the widget. The levels it opens: dashboard_drift.js.
// - the 12-column grid (1200 px, and narrower at 760 x 580, 834 x 1112,
//   951 x 537 and 694 x 900: a dashboard 660 px wide or more), on `/`: as Sprint 31 to 34
//   left it, untouched by W1 — every widget at its col and row with its
//   size's span, one row's widgets share a top, no two overlap, each title
//   whole, each tile its rows' height; the edit mode at 1200 and 1440 px;
//   the short-wide window (844 x 390) with its rail.
//
// - the sections (Sprint 41 N1; ADR-0062's amendment of 2026-12-13, point
//   1; board ux-design-2026-12-13-sprint41/02 A), mode "sections": on the
//   five starters every section („Zeile“) shows the same slots, figures,
//   rows and cells per table column at 393, 690 and 1200 px; off the grid
//   nothing in its tile scrolls sideways or leaves it, the text floor and
//   the 44 px targets hold, and no head's word breaks; on the grid at
//   834 and 694 px nothing scrolls sideways. Mode "sections_attack" is its own
//   check. The walk says how many sections and cells it compared.
//
// Every class in the page's own Inter and in DejaVu Sans (fonts.js): the
// columns and the order do not depend on the font, but whether a tile
// holds its content does.
//
// Every check holds every tile: no sized tile is excused for a later
// story (Sprint 39 W6 removed the list the sprint's stories shrank, as
// the plan's D-4 wants no gate shipping with a baseline).
//
// mode "walk" measures the pages and fails naming every break; mode
// "attack" is the walk's own check: it breaks the page on purpose and
// answers which breaks the checks named, so the test can assert each one
// is caught.
//
// Prints one JSON object on stdout: {"ok": true, "measured": {...}} or
// {"ok": false, "error": "...", "measured": {...}}; the exit status is 0
// either way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { rowForm } = require("./section_rows");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;
const mode = args.mode || "walk";
// `/` first: „Überblick“, whose own checks (the grid, the edit mode, the
// short-wide window) are measured on it alone.
const DASHBOARDS = args.dashboards || ["/"];
// Pages that draw a tile's note in place of its body, measured for parts
// drawn over each other on the grid (the S39 closing act, finding 7 of
// Lane W): „Abseits des Ziels“ L with every target inside the band, and
// „Crash-Chart“ L and XL with too few closes in the period.
const STATES = args.states || [];
// The five starters, whose sections the walk holds (Sprint 41 N1).
const SECTIONS = args.sections || [];

// One column: a phone's window.
const NARROW = [
  { width: 375, height: 667 },
  { width: 393, height: 852 },
  { width: 440, height: 956 }
];
// Two units: a window from 600 px and a dashboard under 660 px. 640 and
// 690 px have no sidebar; 910 px has it, so its dashboard is under 660 px
// although the window is wider than the unfolded phone's.
const UNITS = [
  { width: 640, height: 900 },
  { width: 690, height: 900 }
];
const BESIDE = { width: 910, height: 900 };
// A short wide window of two units, its rail shown: the tile is about
// 480 px, its body over 404 px, so a row keeps its one line there (the
// S39 closing act, finding 4 of Lane W).
const SHORT_UNITS = { width: 600, height: 390 };
// The unfolded phone (board 06's 760 x 580) and an upright tablet: the
// dashboard is wider there than at a 1000 px window beside the sidebar. An
// unfolded phone held sideways beside the unfolded menu leaves the dashboard
// 683 px, and a window of 694 px the 660 px the grid begins at (ADR-0062's
// third amendment of 2027-01-01, point 1).
const FOLDING = { width: 951, height: 537 };
const EDGE = { width: 694, height: 900 };
const UNFOLDED = [{ width: 760, height: 580 }, { width: 834, height: 1112 }, FOLDING, EDGE];
const WIDE = { width: 1200, height: 900 };
// The narrower 12-column grids, where a row's text is checked for a spill
// too: the upright tablet (no sidebar), a laptop beside the sidebar, and the
// two narrowest.
const GRID_SPILL = [{ width: 834, height: 1112 }, { width: 1024, height: 768 }, FOLDING, EDGE];
const SHORT_WIDE = { width: 844, height: 390 };
// One content: the widths each sized tile is compared at.
const COMPARED = [393, 690, 1200];
// The sizes that decide a tile's content; a section („Zeile“, „Ganz“) is
// held by the sections' walk below (Sprint 41 N1).
const SIZED = ["S", "M", "L", "XL"];
// ADR-0062 §6: "nothing under 12 pt" (CSS px stand for the ADR's pt).
const FLOOR = 12;
// The grid's 12 columns (§4).
const COLUMNS = 12;
// What a measure may be off by: a subpixel layout, never a column.
const SLACK = 1.5;
// A target a thumb presses in the narrow classes: 44 px each way (ADR-0062
// §6; DESIGN.md's compact floor; Sprint 31 closing act, Y5). The controls
// the page draws on `/` and, on „Alle Widgets“, each widget's card.
const TAP = 44;
const SWITCH_TARGET = ".dashboard-widget :is(.widget__switch, .movers-switch, .chart-view) .segmented-control__option";
// A sized tile's links in its body: a list's rows („Tops und Flops“,
// „Fällig“, „Abseits des Ziels“, „Verkaufsrückblick“), „Datenqualität“'s
// findings, „Gesamtwert“'s total (the S39 closing act, the A11y lens's
// finding 1: ADR-0062 §6 asks tap rows of 44 pt, and the amendment of
// 2026-12-10, point 6, keeps them on a tile's one form). The head's and
// the footer's targets are named on their own.
const ROW_LINK = ":is(.widget--s, .widget--m, .widget--l, .widget--xl) > :not(.widget__head, .widget__foot) a[href]";
const TAP_TARGETS = [
  "[data-role='dashboard-scope'] > summary",
  "[data-role='dashboard-period'] button",
  // Sprint 32 T4: the period menu's button.
  "[data-role='period-menu-toggle']",
  "[data-role='customize']",
  "[data-role='edit-start']",
  "[data-role='edit-reset']",
  ".dashboard-widget [data-role='section-info'] > summary",
  ".dashboard-widget [data-role='widget-menu'] > summary",
  // Sprint 41 F2: „Vergrößern“ in the head, a 44 px target as ⋯ is.
  ".dashboard-widget [data-role='widget-full']",
  ".widget__foot a",
  // A widget's own switch in its head („Im Depot · Katalog“; the S39
  // closing act, finding 2 of Lane W): held in both narrow classes.
  SWITCH_TARGET,
  ROW_LINK
];
const WIDGETS_TAP_TARGETS = ["[data-role='widget-card']"];
// The phone's type of a list's or a table's body off the grid: a list
// row's text, a table's body cells (the S39 closing act, the design
// critic's finding 5: ADR-0062's amendment of 2026-12-10, point 6, and
// DESIGN.md's amendment of 2026-12-11, rule 6, keep text of 16 px in both
// narrow classes, a second line 15 px at least, never 13; the one form
// drew several lists and tables in the grid's 12 to 14 px). Each row's
// largest shown text is held at BODY_TYPE px or more, so a second line
// under it may stay smaller.
const BODY_TYPE = 15;
const BODY_TEXTS = [
  ".widget-row--signed .widget-row__label",
  ".widget-row--signed > .widget-row__figure",
  ".widget-mlist > li > *",
  ".widget-findings--full .widget-findings__text",
  "table tbody tr"
];
// A tile's own targets, held in the two units too: ADR-0062's amendment
// of 2026-12-10, point 6, keeps targets of 44 px in both narrow classes
// (the S39 closing act, the A11y lens's finding 2). The dashboard's bar
// is not a tile's.
const TILE_TARGETS = [
  ".dashboard-widget [data-role='section-info'] > summary",
  ".dashboard-widget [data-role='widget-menu'] > summary",
  ".dashboard-widget [data-role='widget-full']",
  ".widget__foot a",
  ".dashboard-widget [data-role='allocation-drift-open']",
  SWITCH_TARGET,
  ROW_LINK
];

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function open(page, path) {
  await visit(page, base + path + (path.includes("?") ? "&" : "?") + "locale=de");
  const state = await settle(page);
  check(state.connected && state.settled, path + " did not settle: " + JSON.stringify(state));
}

// A resize starts the shell's transitions (the frame's padding follows the
// sidebar in 180 ms): measure once they ran, not in their first frame.
async function resize(page, size) {
  await page.setViewportSize(size);
  await page.waitForFunction(
    () =>
      document
        .getAnimations()
        .every((a) => a.playState !== "running" || a.effect.getTiming().iterations === Infinity),
    null,
    { timeout: 5000, polling: 50 }
  );
}

// One read of everything a class's rules look at. `roots` are the
// selectors whose visible text the floor holds; `targets` those whose
// drawn controls the tap rule measures.
function measure(page, roots, targets = TAP_TARGETS) {
  return page.evaluate(
    ({ roots, floor, targets }) => {
      const box = (el) => {
        const r = el.getBoundingClientRect();
        return { left: r.left, top: r.top, right: r.right, bottom: r.bottom, width: r.width, height: r.height };
      };
      const shown = (el) => {
        if (!el) return false;
        const r = el.getBoundingClientRect();
        return getComputedStyle(el).display !== "none" && r.width > 0 && r.height > 0;
      };
      // A short path an error can name: the nearest id, then classes.
      const path = (el) => {
        const parts = [];
        for (let e = el; e && e.nodeType === 1 && parts.length < 4; e = e.parentElement) {
          const cls = typeof e.className === "string" && e.className.trim() ? "." + e.className.trim().split(/\s+/).join(".") : "";
          parts.unshift(e.localName + (e.id ? "#" + e.id : "") + cls);
          if (e.id) break;
        }
        return parts.join(" > ");
      };
      // A text is visible when its parent is rendered and not hidden, no
      // ancestor clips it to a screen reader's 1 px box, and it has a box
      // of its own on the page.
      const clipped = (el) => {
        for (let e = el; e && e.nodeType === 1; e = e.parentElement) {
          const cs = getComputedStyle(e);
          const r = e.getBoundingClientRect();
          if (cs.overflow !== "visible" && (r.width <= 1 || r.height <= 1)) return true;
          if (cs.clip && cs.clip !== "auto" && /rect\(\s*0(px)?[ ,]+0(px)?[ ,]+0(px)?[ ,]+0(px)?\s*\)/.test(cs.clip)) return true;
        }
        return false;
      };
      const texts = [];
      for (const selector of roots) {
        for (const root of document.querySelectorAll(selector)) {
          if (!shown(root)) continue;
          const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
          for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            const text = node.textContent.replace(/\s+/g, " ").trim();
            if (!text) continue;
            const el = node.parentElement;
            if (!el || !el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
            const range = document.createRange();
            range.selectNodeContents(node);
            const rects = [...range.getClientRects()].filter((r) => r.width > 0.5 && r.height > 0.5);
            if (rects.length === 0 || clipped(el)) continue;
            const computed = parseFloat(getComputedStyle(el).fontSize);
            // An SVG text is drawn at its font-size times the SVG's scale.
            let scale = 1;
            if (el instanceof SVGElement && el.getScreenCTM) {
              const m = el.getScreenCTM();
              if (m) scale = Math.sqrt(Math.abs(m.a * m.d - m.b * m.c));
            }
            texts.push({
              root: selector,
              path: path(el),
              text: text.slice(0, 40),
              size: Math.round(computed * scale * 100) / 100
            });
          }
        }
      }
      const grid = document.querySelector("[data-role='dashboard-grid']");
      const gs = grid ? getComputedStyle(grid) : null;
      const widgets = grid
        ? [...grid.children]
            .filter((el) => el.classList.contains("dashboard-widget"))
            .map((el) => {
              const style = getComputedStyle(el);
              const compact = el.querySelector(":scope > .widget__compact");
              const wide = el.querySelector(":scope > .widget__wide");
              return {
                id: el.id,
                kind: el.dataset.widgetKind,
                size: el.dataset.size,
                col: Number(el.dataset.col),
                row: Number(el.dataset.row),
                w: Number(style.getPropertyValue("--widget-w")),
                h: Number(style.getPropertyValue("--widget-h")),
                // A kind of one form (the cycle card) draws its body
                // outside both forms and leaves the wide one empty: it has
                // no form to show or hide (null).
                compact: compact && compact.children.length > 0 ? shown(compact) : null,
                wide: wide && wide.children.length > 0 ? shown(wide) : null,
                // The texts it cuts: a line ended with an ellipsis, or lines
                // a clamp leaves out (2026-12-02: a smaller tile shows less,
                // it does not cut what it shows).
                cut: [...el.querySelectorAll("*")]
                  .filter((e) => e.checkVisibility() && e.textContent.trim() !== "")
                  .filter((e) => {
                    const cs = getComputedStyle(e);
                    const ellipsis = cs.textOverflow === "ellipsis" && e.scrollWidth > e.clientWidth + 1;
                    const clamp = cs.webkitLineClamp && cs.webkitLineClamp !== "none" && e.scrollHeight > e.clientHeight + 1;
                    return ellipsis || clamp;
                  })
                  .map((e) => e.textContent.replace(/\s+/g, " ").trim().slice(0, 40)),
                // What the frame holds past its own width (the page clips
                // sideways overflow, so a line too wide shows nowhere else).
                overflow: el.scrollWidth - el.clientWidth,
                // How tall it would be on its own: its drawn parts one under
                // the other with the frame's gaps, padding and border, the
                // footer's auto margin left out (DS1's height budget).
                natural: (() => {
                  const parts = [...el.children].filter((c) => {
                    const cs = getComputedStyle(c);
                    return cs.display !== "none" && cs.position !== "absolute" && c.getBoundingClientRect().height > 0;
                  });
                  const gap = parseFloat(style.rowGap) || 0;
                  const sum = parts.reduce((t, c) => t + c.getBoundingClientRect().height, 0);
                  const edges = ["paddingTop", "paddingBottom", "borderTopWidth", "borderBottomWidth"].reduce((t, k) => t + parseFloat(style[k]), 0);
                  return Math.round(sum + Math.max(parts.length - 1, 0) * gap + edges);
                })(),
                // The footer's distance from the frame's foot (inside its
                // padding and border): the footer stands at the foot (DS1).
                footGap: (() => {
                  const foot = el.querySelector(":scope > .widget__foot");
                  if (!foot || !foot.getClientRects().length) return null;
                  const r = el.getBoundingClientRect();
                  const after = [...el.children].filter((c) => c !== foot && getComputedStyle(c).display !== "none" && c.getBoundingClientRect().top >= foot.getBoundingClientRect().bottom - 0.5);
                  const below = after.reduce((t, c) => t + c.getBoundingClientRect().height + (parseFloat(style.rowGap) || 0), 0);
                  return Math.round(r.bottom - parseFloat(style.paddingBottom) - parseFloat(style.borderBottomWidth) - below - foot.getBoundingClientRect().bottom);
                })(),
                // How tall its content is, apart from the row it stretches to.
                content: Math.round(
                  Math.max(...[...el.children].map((c) => c.getBoundingClientRect().bottom), el.getBoundingClientRect().top) -
                    el.getBoundingClientRect().top +
                    parseFloat(style.paddingBottom)
                ),
                // The head: the title's size and box, its ⓘ, its period tag.
                head: (() => {
                  const h2 = el.querySelector(":scope > .widget__head h2");
                  const info = el.querySelector(":scope > .widget__head [data-role='section-info'] > summary");
                  const tag = el.querySelector(":scope > .widget__head [data-role='widget-period']");
                  const b = (e) => (e && e.getClientRects().length ? box(e) : null);
                  return {
                    size: h2 ? parseFloat(getComputedStyle(h2).fontSize) : null,
                    title: b(h2),
                    info: b(info),
                    tag: b(tag),
                    tagText: tag ? tag.textContent.trim() : null,
                    // How far the title's text reaches past its own box.
                    clip: h2 ? h2.scrollWidth - h2.clientWidth : 0,
                    // The title's words broken across two lines
                    // („Gesamt|wert“ in an S on an unfolded phone,
                    // 2026-12-02): a word whose text stands on two lines.
                    brokenWords: (() => {
                      if (!h2) return [];
                      const broken = [];
                      const walker = document.createTreeWalker(h2, NodeFilter.SHOW_TEXT);
                      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
                        const re = /\S+/g;
                        let match;
                        while ((match = re.exec(node.data))) {
                          const range = document.createRange();
                          range.setStart(node, match.index);
                          range.setEnd(node, match.index + match[0].length);
                          const tops = new Set([...range.getClientRects()].filter((r) => r.width > 0.5).map((r) => Math.round(r.top)));
                          if (tops.size > 1) broken.push(match[0]);
                        }
                      }
                      return broken;
                    })()
                  };
                })(),
                // The innermost element that reaches past the frame, named.
                past: (() => {
                  if (el.scrollWidth - el.clientWidth <= 1) return null;
                  const edge = el.getBoundingClientRect().right - parseFloat(style.borderRightWidth);
                  let found = null;
                  for (const d of el.querySelectorAll("*")) {
                    const r = d.getBoundingClientRect();
                    if (r.width > 0 && r.right > edge + 1) found = { path: path(d), right: Math.round(r.right - edge), width: Math.round(r.width) };
                  }
                  return found;
                })(),
                ...box(el)
              };
            })
        : [];
      const bar = document.getElementById("app-tabbar");
      const taps = [];
      for (const selector of targets) {
        for (const el of document.querySelectorAll(selector)) {
          const r = el.getBoundingClientRect();
          if (r.width === 0 || r.height === 0 || !el.checkVisibility({ visibilityProperty: true })) continue;
          taps.push({
            selector,
            text: (el.getAttribute("aria-label") || el.textContent || "").replace(/\s+/g, " ").trim().slice(0, 30),
            width: Math.round(r.width * 10) / 10,
            height: Math.round(r.height * 10) / 10
          });
        }
      }
      // A figure drawn on more than one line (DS5: a crash percentage broke
      // as „−3,1“ over „%“): the distinct line tops of its text. In „Dips
      // im Vergleich“ a fall's return is its cell's own text, a rise the
      // span above its days.
      const figures = [
        ...document.querySelectorAll(".dips-cell[data-step]:not(:has(> span)), .dips-cell[data-step] > span")
      ].filter((el) => el.getClientRects().length > 0);
      const broken = figures
        .map((el) => {
          const range = document.createRange();
          range.selectNodeContents(el);
          const tops = new Set([...range.getClientRects()].filter((r) => r.width > 0.5).map((r) => Math.round(r.top)));
          return { text: el.textContent.replace(/\s+/g, " ").trim(), lines: tops.size };
        })
        .filter((f) => f.lines > 1);
      // Each tab's label against its tab: how close it comes to an edge.
      const tabLabels = [...document.querySelectorAll("#app-tabbar .app-tab")]
        .filter((t) => t.getClientRects().length > 0)
        .map((t) => {
          const tr = t.getBoundingClientRect();
          const range = document.createRange();
          range.selectNodeContents(t);
          const rects = [...range.getClientRects()].filter((r) => r.width > 0.5);
          const left = Math.min(...rects.map((r) => r.left));
          const right = Math.max(...rects.map((r) => r.right));
          return { text: t.textContent.replace(/\s+/g, " ").trim(), inset: Math.round(Math.min(left - tr.left, tr.right - right) * 10) / 10 };
        });
      const dashBar = document.getElementById("dashboard-bar");
      const lastInBar = dashBar
        ? [...dashBar.children].filter((c) => c.getBoundingClientRect().height > 0 && getComputedStyle(c).position !== "absolute").pop()
        : null;
      return {
        tabLabels,
        broken,
        unmeasured: document.querySelector("[data-widget-kind='dips']") !== null && figures.length === 0,
        // The space between the dashboard's bar and its grid: from the
        // bar's last drawn part to the grid's top.
        band: dashBar && grid && lastInBar ? Math.round(grid.getBoundingClientRect().top - lastInBar.getBoundingClientRect().bottom) : null,
        taps,
        vw: window.innerWidth,
        vh: window.innerHeight,
        scrollWidth: Math.max(document.documentElement.scrollWidth, document.body.scrollWidth),
        grid: grid
          ? {
              ...box(grid),
              // Since Sprint 32 L1 the grid is the one surface, framed by
              // a 1 px border: the widgets stand inside it.
              inner: { left: grid.getBoundingClientRect().left + grid.clientLeft, width: grid.clientWidth },
              columns: gs.gridTemplateColumns,
              gap: parseFloat(gs.columnGap) || 0,
              rowGap: parseFloat(gs.rowGap) || 0,
              templateRows: gs.gridTemplateRows,
              display: gs.display
            }
          : null,
        widgets,
        texts,
        small: texts.filter((t) => t.size < floor),
        minText: texts.length ? Math.min(...texts.map((t) => t.size)) : null,
        bar: bar ? { ...box(bar), shown: shown(bar) } : null,
        sidebar: (() => {
          const s = document.getElementById("app-sidebar");
          return s ? { ...box(s), shown: shown(s) } : null;
        })()
      };
    },
    { roots, floor: FLOOR, targets }
  );
}

const name = (w) => w.kind + " (" + w.size + " at col " + w.col + ", row " + w.row + ")";

// The rules every class holds: no sideways page scroll, every frame inside
// the window. Answers the breaks, each a sentence.
function pageRules(m, at) {
  const errors = [];
  if (m.scrollWidth > m.vw + 0.5) errors.push(at + ": the page scrolls sideways (" + m.scrollWidth + " > " + m.vw + ")");
  if (m.widgets.length === 0) errors.push(at + ": the dashboard draws no widget");
  for (const w of m.widgets) {
    if (w.left < -0.5 || w.right > m.vw + 0.5) {
      errors.push(at + ": #" + w.id + " leaves the window (" + Math.round(w.left) + " to " + Math.round(w.right) + " of " + m.vw + ")");
    }
    if (w.overflow > 1) {
      errors.push(
        at + ": #" + w.id + " holds a line " + w.overflow + " px wider than its frame" +
          (w.past ? " (" + w.past.path + ", " + w.past.width + " px wide, " + w.past.right + " px past the frame's edge)" : "")
      );
    }
  }
  return errors;
}

// Every drawn control the tap rule names is at least 44 px each way.
function tapRule(m, at) {
  return m.taps
    .filter((t) => t.width < TAP - 0.5 || t.height < TAP - 0.5)
    .map((t) => at + ": a target under " + TAP + " px, " + t.width + " x " + t.height + ": " + JSON.stringify(t.text) + " (" + t.selector + ")");
}

function floorRule(m, at) {
  return m.small
    .map((t) => at + ": a text under " + FLOOR + " px, " + t.size + " px: " + JSON.stringify(t.text) + " in " + t.path);
}

// The bar and the grid: no blank band between them, the space is the
// dashboard's own padding (Sprint 31 closing act, DS2: two empty status
// regions each took a gap, 44 px).
const BAND = 20;
// A rail label's least distance from its tab's edge.
const RAIL_INSET = 3;
// The space between the top bar and „Alle Widgets“' search field.
const SEARCH_GAP = 12;
// The wide form's title (DS3).
const TITLE = 15;
// Sprint 32 L2 (board ux-design-2026-11-25-sprint32/07 ② 1): an S tile's
// title is 14 px, so it stays whole beside its ⓘ, mark and ⋯.
const TITLE_S = 14;
// Sprint 32 E4 (ADR-0062's amendment of 2026-11-25, point 3; D-13): every
// row of the wide grid is a fixed 7rem (112 px), so every widget is exactly
// its tile — its rows' tracks and the gaps between them — whatever it
// holds; Sprint 31's height budget (DS1), which a row growing with its
// content needed, is the tile itself now.
const ROW = 112;

// Sprint 31 UAT, finding 9: no title under its ⓘ and none cut. The
// title's box overlaps the ⓘ's nowhere, and its text fits its box.
function headRules(m, at) {
  const errors = [];
  for (const w of m.widgets) {
    const h = w.head;
    if (h.clip > 1) errors.push(at + ": " + name(w) + "'s title is cut by " + h.clip + " px");
    for (const word of h.brokenWords || []) errors.push(at + ": " + name(w) + "'s title breaks the word " + JSON.stringify(word));
    if (h.title && h.info) {
      const a = h.title;
      const b = h.info;
      if (a.left < b.right - 0.5 && b.left < a.right - 0.5 && a.top < b.bottom - 0.5 && b.top < a.bottom - 0.5) {
        errors.push(at + ": " + name(w) + "'s title runs under its ⓘ by " + Math.round(a.right - b.left) + " px");
      }
    }
  }
  return errors;
}

// `grows`: the narrower grid (a dashboard 660 to 900 px wide, 2026-12-02),
// whose rows grow with their content from 7rem, so a tile is its rows'
// height at least, never cut; at the desk's width every row is fixed.
function wideRules(m, at, grows = false) {
  const errors = pageRules(m, at).concat(headRules(m, at));
  if (m.band !== null && m.band > BAND) errors.push(at + ": " + m.band + " px between the bar and the grid, more than " + BAND);
  for (const f of m.broken) errors.push(at + ": the figure " + JSON.stringify(f.text) + " breaks over " + f.lines + " lines");
  if (m.unmeasured) errors.push(at + ": no figure of „Dips im Vergleich“ was measured");
  if (!m.grid || m.grid.display !== "grid") return errors.concat([at + ": the dashboard is no grid"]);
  // Sprint 34 G1 (ADR-0062's amendment of 2026-12-03, point 2): the rows
  // are 7rem units of named tracks the tiles share (`[unit]` lines), no
  // longer plain 112 px rows (nor `minmax(112px, auto)` on the narrower
  // grid); the heights below hold the 7rem.
  if (!/\[unit\]/.test(m.grid.templateRows)) errors.push(at + ": the grid's rows are not the units of the shared lines: " + m.grid.templateRows);
  const tracks = m.grid.columns.split(/\s+/).map(parseFloat);
  if (tracks.length !== COLUMNS) errors.push(at + ": the grid has " + tracks.length + " columns, not " + COLUMNS);
  const col = tracks[0];
  const gap = m.grid.gap;
  const step = col + gap;
  for (const w of m.widgets) {
    const left = m.grid.inner.left + (w.col - 1) * step;
    const width = w.w * col + (w.w - 1) * gap;
    if (Math.abs(w.left - left) > SLACK) {
      errors.push(at + ": " + name(w) + " starts at " + Math.round(w.left - m.grid.left) + " px, its col at " + Math.round(left - m.grid.left));
    }
    if (Math.abs(w.width - width) > SLACK) {
      errors.push(at + ": " + name(w) + " is " + Math.round(w.width) + " px wide, its span of " + w.w + " columns " + Math.round(width));
    }
    // On the narrower grid an S is about as narrow as an S was beside
    // another on a phone, so it draws that short form: one figure and a
    // line (ADR-0062, amendment of 2026-12-02, point 5; the owner: „wenn
    // man widgets kleiner macht, dann muss man den inhalt auch
    // verringern“). Everywhere else on the grid the wide form.
    const short = grows && w.size === "S" && w.compact !== null;
    if (short && w.compact === false) errors.push(at + ": #" + w.id + " does not show its short form");
    if (short && w.wide === true) errors.push(at + ": #" + w.id + " shows its wide form");
    if (!short && w.wide === false) errors.push(at + ": #" + w.id + " does not show its wide form");
    if (!short && w.compact === true) errors.push(at + ": #" + w.id + " shows its compact form");
    if (grows && w.size === "S") {
      for (const text of w.cut) errors.push(at + ": " + name(w) + " cuts " + JSON.stringify(text));
    }
    // The head (DS3): the title at 15 px, its ⓘ on the title's line; since
    // Sprint 32 L1 (board ux-design-2026-11-25-sprint32/07 ②, 1) the
    // period mark on the title's line too, after it; no „ohne Zeitraum“.
    const h = w.head;
    const title = w.size === "S" ? TITLE_S : TITLE;
    if (h.size !== null && Math.abs(h.size - title) > 0.1) errors.push(at + ": " + name(w) + "'s title is " + h.size + " px, not " + title);
    // Where the two do not fit on one line, the ⓘ follows the title onto
    // the next, at its left (Sprint 31 UAT, finding 9): never under it.
    if (h.title && h.info) {
      const mid = (h.info.top + h.info.bottom) / 2;
      const onLine = !(mid < h.title.top - SLACK || mid > h.title.top + Math.min(h.title.height, 24) + SLACK);
      const follows = h.info.top >= h.title.bottom - SLACK && h.info.top <= h.title.bottom + 24 && Math.abs(h.info.left - h.title.left) <= 24;
      if (!onLine && !follows) errors.push(at + ": " + name(w) + "'s ⓘ is neither on its title's line nor right under it");
    }
    // The mark follows the title on its line, or, where the tile is too
    // narrow for both (an S on the unfolded phone; 2026-12-02), on the
    // next line with the ⓘ, never inside the title.
    if (h.title && h.tag) {
      const mid = (h.tag.top + h.tag.bottom) / 2;
      const onLine = !(mid < h.title.top - SLACK || mid > h.title.bottom + SLACK);
      const below = h.tag.top >= h.title.bottom - SLACK && h.tag.top <= h.title.bottom + 24;
      if (!onLine && !below) errors.push(at + ": " + name(w) + "'s period mark is not on its title's line nor right under it");
      if (onLine && h.tag.left < h.title.right - SLACK) errors.push(at + ": " + name(w) + "'s period mark does not follow its title");
    }
    if (h.tagText === "ohne Zeitraum") errors.push(at + ": " + name(w) + " says „ohne Zeitraum“ on the grid");
    // DS1: the footer at the frame's foot, inside the tile.
    if (w.footGap !== null && Math.abs(w.footGap) > SLACK) errors.push(at + ": " + name(w) + "'s footer stands " + w.footGap + " px above the frame's foot");
    // E4: the widget is its tile, never a row taller.
    const tile = w.h * ROW + (w.h - 1) * m.grid.rowGap;
    if (grows ? w.height < tile - SLACK : Math.abs(w.height - tile) > SLACK) {
      errors.push(at + ": " + name(w) + " is " + Math.round(w.height) + " px tall, not its tile's " + tile + " px (" + w.h + " rows)");
    }
  }
  for (let i = 0; i < m.widgets.length; i++) {
    for (let j = i + 1; j < m.widgets.length; j++) {
      const a = m.widgets[i];
      const b = m.widgets[j];
      if (a.row === b.row && Math.abs(a.top - b.top) > SLACK) {
        errors.push(at + ": " + name(a) + " and " + name(b) + " share a row and not a top (" + Math.round(a.top) + ", " + Math.round(b.top) + ")");
      }
      if (a.row === b.row && (a.col < b.col) !== (a.left < b.left)) {
        errors.push(at + ": " + name(a) + " and " + name(b) + " stand in the wrong order");
      }
      if (a.row < b.row && a.top >= b.top + SLACK) errors.push(at + ": " + name(b) + " stands above " + name(a));
      const overlap = a.left < b.right - SLACK && b.left < a.right - SLACK && a.top < b.bottom - SLACK && b.top < a.bottom - SLACK;
      if (overlap) errors.push(at + ": " + name(a) + " and " + name(b) + " overlap");
    }
  }
  return errors;
}

// The classes, each measured in both fonts. Answers {errors, measured}.
async function walkClass(page, sizes, rules, roots) {
  const errors = [];
  const measured = [];
  for (const size of sizes) {
    await resize(page, size);
    const results = await eachFont(page, async (font) => {
      const m = await measure(page, roots);
      const at = size.width + " x " + size.height + " (" + font.name + ")";
      return { at, m, errors: rules(m, at) };
    });
    for (const r of results) {
      errors.push(...r.errors);
      measured.push({
        at: r.at,
        widgets: r.m.widgets.length,
        lefts: [...new Set(r.m.widgets.map((w) => Math.round(w.left)))],
        minText: r.m.minText,
        below_floor: r.m.small.map((t) => ({ size: t.size, text: t.text, path: t.path })),
        overflowing: r.m.widgets
          .filter((w) => w.overflow > 1)
          .map((w) => ({ id: w.id, by: w.overflow, past: w.past })),
        texts: r.m.texts.length,
        taps: r.m.taps.length,
        scrollWidth: r.m.scrollWidth
      });
    }
  }
  return { errors, measured };
}

const COMPACT_ROOTS = ["[data-role='dashboard-grid']", ".dashboard-bar", "#app-tabbar"];

function shortWideRules(m, at) {
  const errors = pageRules(m, at).concat(floorRule(m, at));
  if (!(m.bar && m.bar.shown)) errors.push(at + ": no rail");
  else {
    if (!(m.bar.left === 0 && Math.abs(m.bar.height - m.vh) < 1 && m.bar.width < m.vw / 4)) {
      errors.push(at + ": the menu is no rail at the side: " + JSON.stringify(m.bar));
    }
    if (Math.abs(m.bar.bottom - m.vh) < 1 && Math.abs(m.bar.width - m.vw) < 1) errors.push(at + ": the tab bar sits at the foot");
  }
  for (const w of m.widgets) {
    if (m.bar && m.bar.shown && w.left < m.bar.right - 0.5) errors.push(at + ": #" + w.id + " is under the rail");
  }
  // The rail's labels keep a margin inside the rail (Sprint 31 closing
  // act: „Wertpapiere“ and „Nachrichten“ ran edge to edge).
  for (const t of m.tabLabels) {
    if (t.inset < RAIL_INSET) errors.push(at + ": the rail's label " + JSON.stringify(t.text) + " comes " + t.inset + " px from its tab's edge, under " + RAIL_INSET);
  }
  return errors;
}

// --- The narrow classes (Sprint 39 W1) ---

// The units each size takes on the grid of two units, the sizes in the
// reading order: two S that follow one another one each, the pair
// consumed; every other item two (ADR-0062's amendment of 2026-12-10,
// point 5). The page's own pairing is `Widget.units/1`; the walk holds the
// tiles' `data-units` to this.
function unitsOf(sizes) {
  const units = [];
  for (let i = 0; i < sizes.length; ) {
    if (sizes[i] === "S" && sizes[i + 1] === "S") {
      units.push(1, 1);
      i += 2;
    } else {
      units.push(2);
      i += 1;
    }
  }
  return units;
}

const tileName = (t) => "#" + t.id + " (" + t.kind + " " + t.size + ")";
const byReading = (tiles) => [...tiles].sort((a, b) => a.row - b.row || a.col - b.col);

// One read of a narrow class: the page, the grid and each tile. `light`
// reads each tile's content alone (the grid's width, for one content).
function measureNarrow(page, { light = false, roots = COMPACT_ROOTS, targets = TAP_TARGETS } = {}) {
  return page.evaluate(
    ({ light, roots, targets, floor, sized, bodyTexts }) => {
      // Asked once of an element: nothing is drawn anew while this reads.
      const once = (ask) => {
        const known = new Map();
        return (e) => known.get(e) ?? known.set(e, ask(e)).get(e);
      };
      const shown = once((e) => e.getClientRects().length > 0 && e.checkVisibility({ opacityProperty: true, visibilityProperty: true }));
      const path = (el) => {
        const parts = [];
        for (let e = el; e && e.nodeType === 1 && parts.length < 4; e = e.parentElement) {
          const cls = typeof e.className === "string" && e.className.trim() ? "." + e.className.trim().split(/\s+/).join(".") : "";
          parts.unshift(e.localName + (e.id ? "#" + e.id : "") + cls);
          if (e.id) break;
        }
        return parts.join(" > ");
      };
      // A screen reader's 1 px box (`.visually-hidden`) or a zero clip.
      const clipped = once((e) => {
        const cs = getComputedStyle(e);
        const r = e.getBoundingClientRect();
        if (cs.overflow !== "visible" && (r.width <= 1 || r.height <= 1)) return true;
        if (cs.clip && cs.clip !== "auto" && /rect\(\s*0(px)?[ ,]+0(px)?[ ,]+0(px)?[ ,]+0(px)?\s*\)/.test(cs.clip)) return true;
        return e.parentElement !== null && clipped(e.parentElement);
      });
      // The words a reader sees: an HTML element's rendered text, never
      // its markup's when nothing of it is drawn (the S41 closing act, gate
      // lens, finding 5); an SVG element has no rendered text, so its own.
      const words = (e) => ((e instanceof HTMLElement ? e.innerText : e.textContent) || "").replace(/\s+/g, " ").trim();
      const grid = document.querySelector("[data-role='dashboard-grid']");
      const els = grid ? [...grid.children].filter((el) => el.classList.contains("dashboard-widget")) : [];
      // How high each tile's content is: each drawn at its own height for
      // a moment (no stretch to its row, no minimum), then as it was.
      let content = [];
      if (!light) {
        for (const el of els) el.style.cssText += ";align-self:start !important;min-height:0 !important;height:auto !important";
        content = els.map((el) => el.getBoundingClientRect().height);
        for (const el of els) {
          el.style.removeProperty("align-self");
          el.style.removeProperty("min-height");
          el.style.removeProperty("height");
        }
      }
      const tiles = els.map((el, index) => {
        const r = el.getBoundingClientRect();
        const isSized = sized.includes(el.dataset.size);
        const compact = el.querySelector(":scope > .widget__compact");
        const wide = el.querySelector(":scope > .widget__wide");
        const tile = {
          id: el.id,
          index,
          kind: el.dataset.widgetKind,
          size: el.dataset.size,
          units: el.dataset.units,
          col: Number(el.dataset.col),
          row: Number(el.dataset.row),
          sized: isSized,
          left: r.left,
          top: r.top,
          right: r.right,
          bottom: r.bottom,
          width: r.width,
          height: r.height,
          content: light ? null : content[index],
          // A compact form in the markup, drawn or not: a sized tile has
          // none (the frame draws it only for a section).
          compact: compact ? (shown(compact) ? "drawn" : "hidden") : null,
          // A kind of one form (the cycle card) draws its body outside the
          // forms and leaves the wide one empty: it has no form to show
          // (null).
          wide: wide && wide.children.length > 0 ? shown(wide) && wide.getBoundingClientRect().height > 0 : null
        };
        if (!isSized) return tile;
        // One content: the slots it shows, its figure's words, its rows.
        tile.slots = [...new Set([...el.querySelectorAll("[data-slot]")].filter(shown).map((e) => e.dataset.slot))].sort();
        const figure = [...el.querySelectorAll("[data-slot='figure']")].find(shown);
        tile.figure = figure ? words(figure) : null;
        tile.rows = [...el.querySelectorAll("li, tbody > tr, .widget-row:not(li)")].filter(shown).length;
        // Every column it shows (ADR-0062's amendment of 2026-12-10,
        // point 3; Sprint 39 W4): a table's drawn cells with a text, per
        // column, and the figures of a list's rows. A column a narrow
        // class leaves out counts fewer here than on the grid.
        const said = (e) => shown(e) && words(e) !== "";
        tile.cells = [...el.querySelectorAll("table")]
          .filter(shown)
          .map((table) => {
            const counts = [];
            for (const tr of table.querySelectorAll("tbody > tr")) {
              if (!shown(tr)) continue;
              [...tr.children].forEach((cell, i) => {
                if (said(cell)) counts[i] = (counts[i] || 0) + 1;
              });
            }
            return [...counts].map((n) => n || 0).join(" ");
          })
          .join(" | ");
        tile.figures = [...el.querySelectorAll("li .num")].filter((e) => !e.parentElement.closest(".num") && said(e)).length;
        // A row's text that spills out of the box it stands in (a column
        // too narrow for its figure; the polish list's line on „Allokation
        // und Drift“): each text of a list's or a table's row against its nearest box that is not inline, unless a box
        // between them clips it on purpose (an ellipsis).
        tile.spill = [];
        // The tile's inner edges: a row as wide as its text, wider than
        // the tile, holds its text and is cut all the same (the S39
        // closing act, finding 6 of Lane W).
        const ts = getComputedStyle(el);
        const tr = el.getBoundingClientRect();
        const inner = { left: tr.left + parseFloat(ts.borderLeftWidth) + parseFloat(ts.paddingLeft), right: tr.right - parseFloat(ts.borderRightWidth) - parseFloat(ts.paddingRight) };
        for (const row of el.querySelectorAll("li, tbody > tr")) {
          if (!shown(row)) continue;
          // A row left out whole, moved past the tile's inside by a list
          // that wraps what it has no room for, is no spill.
          const rr = row.getBoundingClientRect();
          if (rr.left >= inner.right - 0.5 || rr.right <= inner.left + 0.5) continue;
          const walker = document.createTreeWalker(row, NodeFilter.SHOW_TEXT);
          for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            if (!node.textContent.trim() || !node.parentElement || node.parentElement.closest("svg")) continue;
            let holder = node.parentElement;
            let cut = false;
            while (holder !== row && ["inline", "contents"].includes(getComputedStyle(holder).display)) {
              if (getComputedStyle(holder).overflow !== "visible") cut = true;
              holder = holder.parentElement;
            }
            for (let a = holder; a && a !== row.parentElement && !cut; a = a.parentElement) {
              if (getComputedStyle(a).overflow !== "visible") cut = true;
            }
            if (cut || !shown(holder) || clipped(holder)) continue;
            // Its box, and no wider than its row or the tile's inside.
            const hb = holder.getBoundingClientRect();
            const rb = row.getBoundingClientRect();
            const right = Math.min(hb.right, rb.right, inner.right);
            const left = Math.max(hb.left, rb.left, inner.left);
            const range = document.createRange();
            range.selectNodeContents(node);
            const out = [...range.getClientRects()].filter((q) => q.width > 0.5).reduce((n, q) => Math.max(n, q.right - right, left - q.left), 0);
            if (out > 1) tile.spill.push("„" + node.textContent.replace(/\s+/g, " ").trim().slice(0, 30) + "“ " + Math.round(out) + " px past its box (" + path(holder) + ")");
          }
        }
        if (light) return tile;
        // What stands outside the tile: every drawn element whose box
        // reaches past the tile's (an SVG's inside is the SVG's).
        tile.outside = [];
        tile.outsideCount = 0;
        for (const d of el.querySelectorAll("*")) {
          if (d.ownerSVGElement) continue;
          const dr = d.getBoundingClientRect();
          if (dr.width < 0.5 || dr.height < 0.5) continue;
          const past = Math.max(r.left - dr.left, dr.right - r.right, r.top - dr.top, dr.bottom - r.bottom);
          if (past <= 1 || !shown(d) || clipped(d)) continue;
          tile.outsideCount += 1;
          if (tile.outside.length < 2) tile.outside.push(path(d) + " " + Math.round(past) + " px" + (words(d) ? " „" + words(d).slice(0, 30) + "“" : ""));
        }
        // A plot that keeps no height of its own draws its values on one
        // another and no course (board 01, cause one): two values of a
        // plot's gutter that cross each other.
        tile.crossed = [];
        for (const plot of el.querySelectorAll(".chart-plot")) {
          if (!shown(plot)) continue;
          const values = [...plot.querySelectorAll(".chart-plot__value")].filter(shown).map((v) => ({ text: words(v), r: v.getBoundingClientRect() }));
          values.sort((a, b) => a.r.top - b.r.top);
          for (let i = 1; i < values.length; i++) {
            if (values[i].r.top < values[i - 1].r.bottom - 1) {
              tile.crossed.push("„" + values[i - 1].text + "“ and „" + values[i].text + "“ in a plot " + Math.round(plot.getBoundingClientRect().height) + " px high");
              break;
            }
          }
        }
        return tile;
      });
      // The text floor: every visible text in the grid, the dashboard's
      // bar and the tab bar, with the tile it stands in.
      const small = [];
      let texts = 0;
      if (!light) {
        for (const selector of roots) {
          for (const root of document.querySelectorAll(selector)) {
            if (!shown(root)) continue;
            const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
            for (let node = walker.nextNode(); node; node = walker.nextNode()) {
              const text = node.textContent.replace(/\s+/g, " ").trim();
              const el = node.parentElement;
              if (!text || !el || !el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
              const range = document.createRange();
              range.selectNodeContents(node);
              if ([...range.getClientRects()].every((q) => q.width <= 0.5 || q.height <= 0.5) || clipped(el)) continue;
              texts += 1;
              let scale = 1;
              if (el instanceof SVGElement && el.getScreenCTM) {
                const m = el.getScreenCTM();
                if (m) scale = Math.sqrt(Math.abs(m.a * m.d - m.b * m.c));
              }
              const size = Math.round(parseFloat(getComputedStyle(el).fontSize) * scale * 100) / 100;
              if (size < floor) {
                const owner = el.closest(".dashboard-widget");
                small.push({ size, text: text.slice(0, 40), path: path(el), tile: owner ? owner.id : null });
              }
            }
          }
        }
      }
      const taps = [];
      if (!light) {
        for (const selector of targets) {
          for (const el of document.querySelectorAll(selector)) {
            const q = el.getBoundingClientRect();
            if (q.width === 0 || q.height === 0 || !el.checkVisibility({ visibilityProperty: true })) continue;
            // Its words' width and its own padding and border: what a
            // target sized by its content is wide.
            const cs = getComputedStyle(el);
            let left = Infinity;
            let right = -Infinity;
            const words = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
            for (let node = words.nextNode(); node; node = words.nextNode()) {
              if (!node.textContent.trim()) continue;
              const range = document.createRange();
              range.selectNodeContents(node);
              for (const w of range.getClientRects()) {
                left = Math.min(left, w.left);
                right = Math.max(right, w.right);
              }
            }
            const edges = ["paddingLeft", "paddingRight", "borderLeftWidth", "borderRightWidth"].reduce((n, k) => n + parseFloat(cs[k]), 0);
            taps.push({
              selector,
              text: (el.getAttribute("aria-label") || el.textContent || "").replace(/\s+/g, " ").trim().slice(0, 30),
              width: Math.round(q.width * 10) / 10,
              height: Math.round(q.height * 10) / 10,
              natural: right > left ? Math.round((right - left + edges) * 10) / 10 : null
            });
          }
        }
      }
      // A list's or a table's body text in a sized tile, by its own size.
      const bodies = [];
      if (!light) {
        for (const selector of bodyTexts) {
          for (const el of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget " + selector)) {
            const tile = el.closest(".dashboard-widget");
            if (!sized.includes(tile.dataset.size) || !shown(el) || clipped(el)) continue;
            // Its largest shown text: a row's first line and the second
            // line under it are read by the larger.
            let size = 0;
            const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
            for (let node = walker.nextNode(); node; node = walker.nextNode()) {
              const parent = node.parentElement;
              if (!node.textContent.trim() || !shown(parent) || clipped(parent)) continue;
              size = Math.max(size, parseFloat(getComputedStyle(parent).fontSize));
            }
            if (size === 0) continue;
            bodies.push({
              selector,
              size,
              text: el.textContent.replace(/\s+/g, " ").trim().slice(0, 30),
              tile: tile.id
            });
          }
        }
      }
      const gs = grid ? getComputedStyle(grid) : null;
      return {
        vw: window.innerWidth,
        scrollWidth: Math.max(document.documentElement.scrollWidth, document.body.scrollWidth),
        grid: grid
          ? {
              left: grid.getBoundingClientRect().left + grid.clientLeft,
              width: grid.clientWidth,
              gap: parseFloat(gs.columnGap) || 0
            }
          : null,
        tiles,
        texts,
        small,
        taps,
        bodies
      };
    },
    { light, roots, targets, floor: FLOOR, sized: SIZED, bodyTexts: BODY_TEXTS }
  );
}

// The rules of a narrow class (`cls`: "one column" or "two units").
// Answers the errors.
function narrowRules(m, at, cls) {
  const errors = [];
  const mine = (t, message) => errors.push(at + ": " + tileName(t) + " " + message);
  if (m.scrollWidth > m.vw + 0.5) errors.push(at + ": the page scrolls sideways (" + m.scrollWidth + " > " + m.vw + ")");
  if (m.tiles.length === 0 || !m.grid) return errors.concat([at + ": the dashboard draws no tile"]);
  // The stored reading order: the page draws the tiles in it, and each
  // stands after the one before it, under it or, paired, beside it.
  const order = byReading(m.tiles);
  order.forEach((t, i) => {
    if (t.index !== i) errors.push(at + ": the page draws " + tileName(t) + " " + (t.index + 1) + ". in its markup, the reading order " + (i + 1) + ".");
  });
  for (let i = 1; i < order.length; i++) {
    const a = order[i - 1];
    const b = order[i];
    const under = b.top >= a.bottom - SLACK;
    const beside = Math.abs(b.top - a.top) <= SLACK && b.left >= a.right - SLACK;
    if (!under && !beside) errors.push(at + ": " + tileName(b) + " stands before " + tileName(a) + ", out of the reading order");
  }
  // The units: the pairing of the stored sizes, written on each tile.
  const units = unitsOf(order.map((t) => t.size));
  const full = m.grid.width;
  const unit = (full - m.grid.gap) / 2;
  // The second S of each pair (the pairs follow one another in `units`).
  const seconds = new Set();
  for (let i = 0; i < units.length; i += units[i] === 1 ? 2 : 1) if (units[i] === 1) seconds.add(i + 1);
  order.forEach((t, i) => {
    if (t.units !== String(units[i])) errors.push(at + ": " + tileName(t) + " says data-units " + t.units + ", the reading order gives " + units[i]);
    const wide = cls === "one column" || units[i] === 2;
    const width = wide ? full : unit;
    if (Math.abs(t.width - width) > SLACK) {
      errors.push(at + ": " + tileName(t) + " is " + Math.round(t.width) + " px wide, not " + (wide ? "the grid's " : "one unit's ") + Math.round(width));
    }
    const second = cls === "two units" && seconds.has(i);
    const left = second ? m.grid.left + unit + m.grid.gap : m.grid.left;
    if (Math.abs(t.left - left) > SLACK) errors.push(at + ": " + tileName(t) + " starts at " + Math.round(t.left - m.grid.left) + " px, not " + Math.round(left - m.grid.left));
    if (second && Math.abs(t.top - order[i - 1].top) > SLACK) errors.push(at + ": " + tileName(t) + " does not share its row with " + tileName(order[i - 1]));
  });
  // Each tile as high as its content; a pair as high as the higher.
  order.forEach((t, i) => {
    if (t.content === null) return;
    let height = t.content;
    if (cls === "two units" && units[i] === 1) {
      const pair = order[seconds.has(i) ? i - 1 : i + 1];
      if (pair && pair.content !== null) height = Math.max(height, pair.content);
    }
    if (t.height - height > SLACK) mine(t, "is " + Math.round(t.height) + " px tall, its content " + Math.round(height) + " px");
  });
  for (const t of order) {
    if (!t.sized) continue;
    if (t.compact !== null) errors.push(at + ": " + tileName(t) + " draws a compact form (" + t.compact + ")");
    if (t.wide === false) errors.push(at + ": " + tileName(t) + " does not show the grid's form");
    if (t.outsideCount > 0) mine(t, "has " + t.outsideCount + " part(s) outside its tile: " + t.outside.join("; "));
    if (t.crossed && t.crossed.length > 0) mine(t, "draws its plot's values across each other: " + t.crossed.join("; "));
    if (t.spill && t.spill.length > 0) mine(t, "spills " + t.spill.length + " text(s) out of a row's box: " + t.spill.slice(0, 2).join("; "));
  }
  const keys = new Map(m.tiles.map((t) => [t.id, t]));
  for (const s of m.small) {
    const message = "a text under " + FLOOR + " px, " + s.size + " px: " + JSON.stringify(s.text) + " in " + s.path;
    const t = s.tile && keys.get(s.tile);
    if (t && t.sized) mine(t, "holds " + message);
    else errors.push(at + ": " + message);
  }
  // The phone's type in a list's and a table's body, in both classes.
  for (const b of m.bodies || []) {
    if (b.size < BODY_TYPE) {
      mine(keys.get(b.tile), "draws a body text at " + b.size + " px, under the phone's " + BODY_TYPE + ": " + JSON.stringify(b.text) + " (" + b.selector + ")");
    }
  }
  // A widget's switch's option as wide as its words and its padding (44 px
  // at least), so every switch is the head's small pill at the left, as
  // „Im Depot · Katalog“ is (board 02, rule 1; the S39 closing act, the
  // design critic's finding 6: W3 drew „Kursrendite · Beitrag“ as a bar
  // across the tile, each option half of it).
  for (const t of m.taps.filter((q) => q.selector === SWITCH_TARGET && q.natural !== null)) {
    if (t.width > Math.max(TAP, t.natural) + SLACK) {
      errors.push(at + ": a head switch's option is " + t.width + " px wide, its words and padding " + t.natural + " px: " + JSON.stringify(t.text));
    }
  }
  // Every target in the one column; a tile's own targets in the two
  // units too, as ADR-0062's amendment of 2026-12-10, point 6, asks of
  // the one form (the S39 closing act).
  for (const t of m.taps.filter((q) => cls === "one column" || TILE_TARGETS.includes(q.selector))) {
    if (t.width < TAP - 0.5 || t.height < TAP - 0.5) {
      errors.push(at + ": a target under " + TAP + " px, " + t.width + " x " + t.height + ": " + JSON.stringify(t.text) + " (" + t.selector + ")");
    }
  }
  return errors;
}

// A kind of AS_MANY_AS_FIT lists on the grid what its tile has room for, a fixed
// height, and off it three (ADR-0062's third amendment of 2027-01-01, point 7):
// dashboard_crash_chart.js holds that none more fits and that the rest is counted.
const AS_MANY_AS_FIT = ["crash_chart"];

// One content: each sized tile's slots, figure and rows, per font, at the
// three compared widths. `sigs`: path → tile id → font → width → read.
// Answers {errors, compared}: the breaks and how many tiles were compared
// at all three widths in every font.
function compareContent(sigs) {
  const errors = [];
  let compared = 0;
  for (const [where, tiles] of Object.entries(sigs)) {
    for (const [id, fonts] of Object.entries(tiles)) {
      let whole = true;
      for (const [font, widths] of Object.entries(fonts)) {
        const reads = COMPARED.map((w) => widths[w]);
        if (reads.some((r) => !r)) {
          whole = false;
          continue;
        }
        const [first] = reads;
        for (const [i, read] of reads.entries()) {
          if (i === 0) continue;
          const at = where + " " + COMPARED[i] + " px (" + font + "): #" + id + " (" + first.kind + " " + first.size + ")";
          const then = COMPARED[0] + " px";
          if (read.slots.join(" ") !== first.slots.join(" ")) {
            errors.push(at + " shows the slots [" + read.slots.join(", ") + "], at " + then + " [" + first.slots.join(", ") + "]");
          }
          if (read.figure !== first.figure) {
            errors.push(at + " shows the figure " + JSON.stringify(read.figure) + ", at " + then + " " + JSON.stringify(first.figure));
          }
          if (read.rows !== first.rows && !AS_MANY_AS_FIT.includes(first.kind)) {
            errors.push(at + " shows " + read.rows + " rows, at " + then + " " + first.rows);
          }
          if (read.cells !== first.cells) {
            errors.push(at + " shows the cells per column [" + read.cells + "], at " + then + " [" + first.cells + "]");
          }
          if (read.figures !== first.figures) {
            errors.push(at + " shows " + read.figures + " figures in its rows, at " + then + " " + first.figures);
          }
        }
      }
      if (whole && Object.keys(fonts).length > 0) compared += 1;
    }
  }
  return { errors, compared };
}

// A sized tile's read for one content, filed by where, font and width.
function file(sigs, where, font, width, m) {
  for (const t of m.tiles) {
    if (!t.sized) continue;
    sigs[where] = sigs[where] || {};
    sigs[where][t.id] = sigs[where][t.id] || {};
    sigs[where][t.id][font] = sigs[where][t.id][font] || {};
    sigs[where][t.id][font][width] = { kind: t.kind, size: t.size, slots: t.slots, figure: t.figure, rows: t.rows, cells: t.cells, figures: t.figures };
  }
}

// Every dashboard in the narrow classes, in both fonts, and each sized
// tile's content at the compared widths. Answers {errors, measured}.
// Two parts of a sized tile on the grid drawn over each other: each
// direct part's text lines (clipped to the tile and to a part that clips
// its content), against every other part's. Answers {tiles, parts,
// overlaps}: how many tiles and parts it measured and each overlap.
function partsOverlap(page) {
  return page.evaluate((sized) => {
    const shown = (el) => el.checkVisibility({ visibilityProperty: true }) && el.getClientRects().length > 0;
    const cut = (a, b) => ({ left: Math.max(a.left, b.left), right: Math.min(a.right, b.right), top: Math.max(a.top, b.top), bottom: Math.min(a.bottom, b.bottom) });
    const words = (el) => el.textContent.replace(/\s+/g, " ").trim().slice(0, 30);
    let parts = 0;
    const overlaps = [];
    const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")].filter((w) => sized.includes(w.dataset.size) && shown(w));
    for (const tile of tiles) {
      const frame = tile.getBoundingClientRect();
      const lines = [];
      for (const part of tile.children) {
        if (part.matches(".widget__edit, .widget__sizes, .widget__note") || !shown(part)) continue;
        const box = getComputedStyle(part).overflow !== "visible" ? cut(frame, part.getBoundingClientRect()) : frame;
        const rects = [];
        const walker = document.createTreeWalker(part, NodeFilter.SHOW_TEXT);
        for (let node = walker.nextNode(); node; node = walker.nextNode()) {
          if (!node.textContent.trim() || !node.parentElement || node.parentElement.closest("svg") || !shown(node.parentElement)) continue;
          const range = document.createRange();
          range.selectNodeContents(node);
          for (const q of range.getClientRects()) {
            const r = cut(q, box);
            if (r.right - r.left > 0.5 && r.bottom - r.top > 0.5) rects.push(r);
          }
        }
        if (rects.length === 0) continue;
        parts += 1;
        lines.push({ part, rects });
      }
      for (let i = 0; i < lines.length; i++) {
        for (let j = i + 1; j < lines.length; j++) {
          let w = 0;
          let h = 0;
          for (const a of lines[i].rects) {
            for (const b of lines[j].rects) {
              const o = cut(a, b);
              if (o.right - o.left > 1 && o.bottom - o.top > 1) {
                w = Math.max(w, o.right - o.left);
                h = Math.max(h, o.bottom - o.top);
              }
            }
          }
          if (w > 0) overlaps.push("#" + tile.id + " (" + tile.dataset.widgetKind + " " + tile.dataset.size + "): „" + words(lines[i].part) + "“ and „" + words(lines[j].part) + "“ overlap " + Math.round(w) + " x " + Math.round(h) + " px");
        }
      }
    }
    return { tiles: tiles.length, parts, overlaps };
  }, SIZED);
}

async function narrowWalk(browser, dashboards) {
  const errors = [];
  const sigs = {};
  const measured = { one_column: [], two_units: [], tiles: 0, spill_tiles: 0, probed: [], overlap_tiles: 0, states: [] };

  const onPhone = async () => {
    const phone = await browser.newContext({ viewport: NARROW[0], hasTouch: true, isMobile: true });
    const page = await phone.newPage();
    for (const where of dashboards) {
      await resize(page, NARROW[0]);
      await open(page, where);
      for (const size of [...NARROW, ...UNITS, SHORT_UNITS]) {
        await resize(page, size);
        const cls = size.width < 600 ? "one column" : "two units";
        await eachFont(page, async (font) => {
          const m = await measureNarrow(page);
          const at = where + " " + size.width + " x " + size.height + " (" + font.name + ")";
          errors.push(...narrowRules(m, at, cls));
          if (COMPARED.includes(size.width)) file(sigs, where, font.name, size.width, m);
          measured[cls === "one column" ? "one_column" : "two_units"].push({
            at,
            tiles: m.tiles.length,
            texts: m.texts,
            taps: m.taps.length,
            switch_taps: m.taps.filter((q) => q.selector === SWITCH_TARGET).length,
            row_links: m.taps.filter((q) => q.selector === ROW_LINK).length,
            tile_taps: m.taps.filter((q) => TILE_TARGETS.includes(q.selector)).length,
            bodies: m.bodies.length,
            units: m.tiles.map((t) => t.units).join("")
          });
        });
      }
    }
    await leave(phone);
  };

  const atDesk = async () => {
    const desk = await browser.newContext({ viewport: BESIDE });
    const wide = await desk.newPage();
    for (const where of dashboards) {
      await resize(wide, BESIDE);
      await open(wide, where);
      await eachFont(wide, async (font) => {
        const m = await measureNarrow(wide);
        const at = where + " " + BESIDE.width + " x " + BESIDE.height + " (" + font.name + ")";
        errors.push(...narrowRules(m, at, "two units"));
        measured.two_units.push({
          at,
          tiles: m.tiles.length,
          texts: m.texts,
          tile_taps: m.taps.filter((q) => TILE_TARGETS.includes(q.selector)).length,
          bodies: m.bodies.length,
          units: m.tiles.map((t) => t.units).join("")
        });
      });
      await resize(wide, WIDE);
      // „Allokation und Drift“ holds an amount of seven digits in either
      // font (the polish list's line on it: a large amount ran past its
      // column in DejaVu Sans): the first row's amount drawn as such, then
      // measured with the rest below.
      const probed = await wide.evaluate(() => {
        const amount = document.querySelector("[data-role='allocation-drift-row'] [data-role='drift-to-target'] .whole-amount__brief");
        if (!amount) return null;
        amount.textContent = "−1.234.567";
        return amount.closest(".dashboard-widget").id;
      });
      if (probed) measured.probed.push(where);
      await eachFont(wide, async (font) => {
        const m = await measureNarrow(wide, { light: true });
        file(sigs, where, font.name, WIDE.width, m);
        // No two parts of a tile drawn over each other (the S39 closing act).
        const o = await partsOverlap(wide);
        measured.overlap_tiles += o.tiles;
        for (const e of o.overlaps) errors.push(where + " " + WIDE.width + " px (" + font.name + "): " + e);
        // On the grid too, no row's text spills out of its box (Sprint 39
        // W4; the polish list's line on „Allokation und Drift“, seen in
        // DejaVu Sans at 1200 px).
        for (const t of m.tiles) {
          if (!t.sized) continue;
          measured.spill_tiles += 1;
          if (t.spill.length > 0) {
            errors.push(where + " " + WIDE.width + " px (" + font.name + "): " + tileName(t) + " spills " + t.spill.length + " text(s) out of a row's box: " + t.spill.slice(0, 2).join("; "));
          }
        }
      });
      // And on the narrowest grids (the S39 closing act, finding 6 of Lane
      // W): an upright tablet, a dashboard of about 800 px, and a laptop
      // beside the sidebar.
      for (const size of GRID_SPILL) {
        await resize(wide, size);
        await eachFont(wide, async (font) => {
          const m = await measureNarrow(wide, { light: true });
          for (const t of m.tiles) {
            if (!t.sized) continue;
            measured.spill_tiles += 1;
            if (t.spill.length > 0) {
              errors.push(where + " " + size.width + " x " + size.height + " (" + font.name + "): " + tileName(t) + " spills " + t.spill.length + " text(s) out of a row's box: " + t.spill.slice(0, 2).join("; "));
            }
          }
        });
      }
    }
    // The pages that draw a note in place of a body: on the grid at 1200
    // and 834 px, in both fonts, each note measured beside the tile's line.
    for (const where of STATES) {
      await resize(wide, WIDE);
      await open(wide, where);
      for (const size of [WIDE, GRID_SPILL[0]]) {
        await resize(wide, size);
        await eachFont(wide, async (font) => {
          const o = await partsOverlap(wide);
          const notes = await wide.evaluate(() =>
            [...document.querySelectorAll("[data-role='all-clear'], [data-role='off-target-missing'], [data-role='crash-chart-empty']")].filter((n) => n.getClientRects().length > 0).map((n) => n.closest(".dashboard-widget").dataset.widgetKind + " " + n.closest(".dashboard-widget").dataset.size)
          );
          measured.states.push({ at: where + " " + size.width + " (" + font.name + ")", tiles: o.tiles, parts: o.parts, notes });
          if (notes.length === 0) errors.push(where + " " + size.width + " px (" + font.name + "): no tile draws its note, so none was measured");
          for (const e of o.overlaps) errors.push(where + " " + size.width + " x " + size.height + " (" + font.name + "): " + e);
        });
      }
    }
    await leave(desk);
  };
  await Promise.all([onPhone(), atDesk()]);

  const content = compareContent(sigs);
  errors.push(...content.errors);
  if (content.compared === 0) errors.push("one content: the walk compared no tile");
  measured.compared = content.compared;
  measured.tiles = Object.values(sigs).reduce((n, tiles) => n + Object.keys(tiles).length, 0);
  return { errors, measured };
}

async function walk(browser) {
  const errors = [];
  const measured = {};
  // Side by side, each in windows of its own.
  const [narrow, edit, forced] = await Promise.all([
    narrowWalk(browser, DASHBOARDS),
    wideWalk(browser, errors, measured).then(() => editMode(browser)),
    forcedColours(browser, DASHBOARDS)
  ]);
  errors.push(...narrow.errors, ...edit.errors, ...forced.errors);
  Object.assign(measured, narrow.measured, edit.measured, { forced: forced.measured });
  return { errors, measured };
}

// The classes read on one page each: the phone turned sideways, „Alle Widgets“
// and the 12-column grid.
async function wideWalk(browser, errors, measured) {
  // The short-wide window (a phone turned sideways), and „Alle Widgets“,
  // whose cards are targets too (Y5; Sprint 46 V6).
  const phone = await browser.newContext({ viewport: NARROW[0], hasTouch: true, isMobile: true });
  const page = await phone.newPage();
  await open(page, "/");
  await resize(page, SHORT_WIDE);
  let r = await walkClass(page, [SHORT_WIDE], shortWideRules, COMPACT_ROOTS);
  errors.push(...r.errors);
  measured.short_wide = r.measured;

  await resize(page, NARROW[0]);
  await open(page, "/widgets");
  measured.widgets_taps = [];
  for (const size of NARROW) {
    await resize(page, size);
    const m = await measure(page, [], WIDGETS_TAP_TARGETS);
    errors.push(...tapRule(m, "/widgets " + size.width + " x " + size.height));
    const gap = await page.evaluate(() =>
      Math.round(document.querySelector(".widget-catalogue__search").getBoundingClientRect().top - document.querySelector(".topbar").getBoundingClientRect().bottom)
    );
    if (gap < SEARCH_GAP) errors.push("/widgets " + size.width + " x " + size.height + ": the search field stands " + gap + " px under the top bar, under " + SEARCH_GAP);
    measured.widgets_taps.push(m.taps.length);
  }
  await leave(phone);

  // The 12-column grid on `/`, as Sprint 31 to 34 left it.
  const desk = await browser.newContext({ viewport: WIDE });
  const wide = await desk.newPage();
  await open(wide, "/");
  r = await walkClass(wide, [WIDE], wideRules, []);
  errors.push(...r.errors);
  measured.wide = r.measured;

  // The unfolded phone: the grid, as wide as the desktop's (2026-12-02).
  r = await walkClass(wide, UNFOLDED, (mm, at) => wideRules(mm, at, true), []);
  errors.push(...r.errors);
  measured.unfolded = r.measured;
  // The titles in English too (finding 9 measured both languages).
  await visit(wide, base + "/?locale=en");
  await settle(wide);
  r = await walkClass(wide, [WIDE], (mm, at) => headRules(mm, at + " (en)"), []);
  errors.push(...r.errors);
  await open(wide, "/");
  const m = await measure(wide, []);
  measured.wide_items = m.widgets.map((w) => ({
    kind: w.kind,
    size: w.size,
    col: w.col,
    row: w.row,
    left: Math.round(w.left - m.grid.left),
    top: Math.round(w.top - m.grid.top),
    width: Math.round(w.width),
    height: Math.round(w.height),
    content: w.content,
    natural: w.natural
  }));
  await leave(desk);
}

// Under forced colours (`forcedColors: 'active'`, a contrast theme), at
// 393, 690 and 1200 px: on every dashboard each drift bar's fill differs
// from its track and from the tile behind it (the S39 closing act, the
// A11y lens's finding 4: \`.drift-bar\` and its fill took the canvas's
// colour, so „Abseits des Ziels“ L's bars vanished); in the edit mode on
// \`/\` the size switch's chosen size differs from the others by its
// border or its background (finding 3: \`.widget__size.is-active\` set
// only a background, which the system replaces, so the three sizes looked
// alike). Answers {errors, measured}: the fills and the switches measured.
async function forcedColours(browser, dashboards) {
  const errors = [];
  const measured = { fills: 0, sizes: 0 };
  const ctx = await browser.newContext({ viewport: NARROW[1], hasTouch: true, isMobile: true });
  const page = await ctx.newPage();
  await page.emulateMedia({ forcedColors: "active" });
  for (const where of dashboards) {
    await resize(page, NARROW[1]);
    await open(page, where);
    for (const size of [NARROW[1], UNITS[1], WIDE]) {
      await resize(page, size);
      const r = await driftFills(page);
      measured.fills += r.measured;
      for (const e of r.errors) errors.push("forced colours, " + where + " " + size.width + " px: " + e);
    }
  }
  if (measured.fills === 0) errors.push("forced colours: no drift bar was measured");
  await resize(page, NARROW[1]);
  await open(page, "/");
  await page.click("[data-role='edit-start']");
  await page.waitForSelector("[data-role='dashboard-grid'][data-editing='true']");
  for (const size of [NARROW[1], UNITS[1], WIDE]) {
    await resize(page, size);
    const r = await sizeSwitches(page);
    measured.sizes += r.measured;
    for (const e of r.errors) errors.push("forced colours, / " + size.width + " px: " + e);
  }
  await leave(ctx);
  if (measured.sizes === 0) errors.push("forced colours: no size switch was measured");
  return { errors, measured };
}

// Each shown drift bar's fill in a sized tile against its track and the
// tile behind the track, by the background each paints (or the first one
// behind it). Answers {measured, errors}.
function driftFills(page) {
  return page.evaluate(() => {
    const paint = (el) => {
      for (let e = el; e && e.nodeType === 1; e = e.parentElement) {
        const c = getComputedStyle(e).backgroundColor;
        if (c !== "transparent" && !/^rgba\(.*,\s*0\)$/.test(c)) return c;
      }
      return "";
    };
    const errors = [];
    let measured = 0;
    for (const fill of document.querySelectorAll(":is(.widget--s, .widget--m, .widget--l, .widget--xl) :is(.drift-bar__fill, .target-bar > i)")) {
      const box = fill.getBoundingClientRect();
      if (box.width < 1 || box.height < 1 || !fill.checkVisibility({ visibilityProperty: true })) continue;
      measured += 1;
      const track = fill.closest(".drift-bar, .target-bar");
      const [own, under, behind] = [paint(fill), paint(track), paint(track.parentElement)];
      if (own === under || own === behind) {
        const tile = fill.closest(".dashboard-widget");
        errors.push(
          "#" + tile.id + " (" + tile.dataset.widgetKind + " " + tile.dataset.size + "): a drift bar's fill paints " + own + " on its track's " + under + ", the tile's " + behind
        );
      }
    }
    return { measured, errors };
  });
}

// Each shown size switch: its chosen size against each other size, by
// what each paints under forced colours: its background where it draws
// one, else the first one behind it, its border and its outline.
// Answers {measured, errors}.
function sizeSwitches(page) {
  return page.evaluate(() => {
    const paint = (el) => {
      let bg = "";
      for (let e = el; e && e.nodeType === 1; e = e.parentElement) {
        const c = getComputedStyle(e).backgroundColor;
        if (c !== "transparent" && !/^rgba\(.*,\s*0\)$/.test(c)) {
          bg = c;
          break;
        }
      }
      const cs = getComputedStyle(el);
      const line = (style, width, color) => (style !== "none" && parseFloat(width) > 0 ? width + " " + color : "none");
      const border = ["Top", "Right", "Bottom", "Left"].map((side) => line(cs["border" + side + "Style"], cs["border" + side + "Width"], cs["border" + side + "Color"]));
      return { bg, border: border.join(" / "), outline: line(cs.outlineStyle, cs.outlineWidth, cs.outlineColor) };
    };
    const errors = [];
    let measured = 0;
    for (const group of document.querySelectorAll(".dashboard-widget .widget__sizes")) {
      if (group.getClientRects().length === 0) continue;
      const active = group.querySelector(".widget__size.is-active");
      const others = [...group.querySelectorAll(".widget__size:not(.is-active)")];
      if (!active || others.length === 0) continue;
      measured += 1;
      const a = paint(active);
      for (const o of others) {
        const b = paint(o);
        if (a.bg === b.bg && a.border === b.border && a.outline === b.outline) {
          const tile = group.closest(".dashboard-widget");
          errors.push(
            "#" + tile.id + " (" + tile.dataset.widgetKind + " " + tile.dataset.size + "): the chosen size „" + active.textContent.trim() + "“ looks as „" + o.textContent.trim() + "“ does: " + JSON.stringify(a)
          );
        }
      }
    }
    return { measured, errors };
  });
}

// The edit mode at 1200 px and at 1440 px (Sprint 31 closing act, DS4;
// board ux-design-2026-11-21-sprint31/02 ④): „Anpassen“ copies the
// template, „Bearbeiten“ opens the edit, and the grid keeps the width it has
// outside it, so no widget's content reaches past its frame.
async function editMode(browser) {
  const errors = [];
  const measured = {};
  const desk = await browser.newContext({ viewport: WIDE });
  const page = await desk.newPage();
  await open(page, "/");
  // A template is copied first („Anpassen“); the test stores „Überblick“
  // before the walk, as „Anpassen“ does, so `/` opens the copy.
  if (await page.$("[data-role='customize']")) {
    await page.click("[data-role='customize']");
    await page.waitForURL(/\/dashboards\/\d+/, { timeout: 15000 });
    const state = await settle(page);
    check(state.connected && state.settled, "the copy did not settle: " + JSON.stringify(state));
  }
  const gridWidth = () => page.evaluate(() => Math.round(document.querySelector("[data-role='dashboard-grid']").getBoundingClientRect().width));
  const reading = await gridWidth();
  await page.click("[data-role='edit-start']");
  await page.waitForSelector("[data-role='dashboard-grid'][data-editing='true']");
  await resize(page, WIDE);
  const at = WIDE.width + " x " + WIDE.height + " (edit)";
  let m = await measure(page, []);
  errors.push(...pageRules(m, at));
  for (const font of await eachFont(page, async (f) => headRules(await measure(page, []), at + " (" + f.name + ")"))) errors.push(...font);
  const editing = await gridWidth();
  if (Math.abs(editing - reading) > SLACK) errors.push(at + ": the grid is " + editing + " px wide in the edit, " + reading + " px outside it");
  measured.edit = { reading, editing };
  await resize(page, { width: 1440, height: 900 });
  m = await measure(page, []);
  errors.push(...pageRules(m, "1440 x 900 (edit)"));
  await leave(desk);
  return { errors, measured };
}

// Draws a style on the page for the attack, on the elements `mark` (a
// function run in the page with `arg`) marks with `data-walk-attack`.
// Answers what `mark` answers.
async function attackStyle(page, css, mark = null, arg = null) {
  await page.evaluate((css) => {
    const style = document.createElement("style");
    style.className = "walk-attack";
    style.textContent = css;
    document.head.appendChild(style);
  }, css);
  return mark ? page.evaluate(mark, arg) : null;
}

async function unattack(page) {
  await page.evaluate(() => {
    // The focus an attack took from a region, given back.
    document.querySelectorAll("[data-walk-attack='unreached']").forEach((region) => region.setAttribute("tabindex", "0"));
    // A wrapper an attack put around a node's children, taken away again.
    document.querySelectorAll("[data-walk-wrap]").forEach((w) => {
      while (w.firstChild) w.parentNode.insertBefore(w.firstChild, w);
      w.remove();
    });
    document.querySelectorAll("[data-walk-attack]").forEach((e) => e.removeAttribute("data-walk-attack"));
    document.querySelectorAll("[data-walk-stack]").forEach((e) => e.removeAttribute("data-walk-stack"));
    document.querySelectorAll(".walk-attack").forEach((e) => e.remove());
  });
}

// The rules of the class `at` falls in, on the page as it stands.
async function rulesNow(page, at, cls) {
  const m = await measureNarrow(page);
  return narrowRules(m, at, cls);
}

// The walk's own check: each break drawn on the page, then the checks run
// on it; answers, per break, the errors the checks named.
async function attack(browser) {
  const caught = {};
  const phone = await browser.newContext({ viewport: NARROW[1], hasTouch: true, isMobile: true });
  const page = await phone.newPage();
  await open(page, "/");
  await resize(page, NARROW[1]);
  const at = NARROW[1].width + " x " + NARROW[1].height;

  // One label in the grid and one tab's label at 11 px.
  for (const [key, selector] of [
    ["grid_label", "[data-role='dashboard-grid'] .widget__foot span"],
    ["tab_label", "#app-tabbar .app-tab"]
  ]) {
    const shrunk = await attackStyle(
      page,
      "[data-walk-attack] { font-size: 11px !important; }",
      (selector) => {
        const el = [...document.querySelectorAll(selector)].find(
          (e) => e.getClientRects().length > 0 && e.getBoundingClientRect().width > 1 && e.textContent.trim()
        );
        if (!el) return null;
        el.setAttribute("data-walk-attack", "");
        return el.textContent.replace(/\s+/g, " ").trim().slice(0, 40);
      },
      selector
    );
    check(shrunk, "attack " + key + ": nothing to shrink under " + selector);
    caught[key] = { shrunk, errors: (await rulesNow(page, at, "one column")).filter((e) => e.includes("under " + FLOOR + " px")) };
    await unattack(page);
  }

  // One target drawn 30 px tall.
  const target = await attackStyle(
    page,
    "[data-walk-attack] { display: inline-block !important; min-height: 0 !important; height: 30px !important; }",
    () => {
      const el = [...document.querySelectorAll(".widget__foot > a")].find((e) => e.getClientRects().length > 0);
      el.setAttribute("data-walk-attack", "");
      return el.textContent.replace(/\s+/g, " ").trim().slice(0, 30);
    }
  );
  caught.small_target = { shrunk: target, errors: (await rulesNow(page, at, "one column")).filter((e) => e.includes("a target under")) };
  await unattack(page);

  // „Kursrendite · Beitrag“ drawn across the tile, each option half of
  // it, as W3 drew it (the S39 closing act).
  await attackStyle(
    page,
    ".dashboard-widget .movers-switch { display: grid !important; grid-template-columns: repeat(2, minmax(0, 1fr)) !important; width: 100% !important; }"
  );
  caught.wide_switch = { errors: (await rulesNow(page, at, "one column")).filter((e) => e.includes("a head switch's option")) };
  await unattack(page);

  // The same in the two units, at 690 px (the S39 closing act, the A11y
  // lens's finding 2).
  await resize(page, UNITS[1]);
  const unitsTarget = await attackStyle(
    page,
    "[data-walk-attack] { display: inline-block !important; min-height: 0 !important; height: 30px !important; }",
    () => {
      const el = [...document.querySelectorAll(".widget__foot > a")].find((e) => e.getClientRects().length > 0);
      el.setAttribute("data-walk-attack", "");
      return el.textContent.replace(/\s+/g, " ").trim().slice(0, 30);
    }
  );
  caught.small_target_units = {
    shrunk: unitsTarget,
    errors: (await rulesNow(page, UNITS[1].width + " x " + UNITS[1].height, "two units")).filter((e) => e.includes("a target under"))
  };
  await unattack(page);
  await resize(page, NARROW[1]);

  // A line wider than the window inside a sized tile.
  const widened = await page.evaluate(() => {
    const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-size='M']");
    const line = document.createElement("div");
    line.setAttribute("data-walk-attack", "");
    line.className = "walk-attack";
    line.style.cssText = "width: 600px; height: 4px;";
    tile.querySelector(":scope > .widget__wide").appendChild(line);
    return tile.id;
  });
  caught.outside = { tile: widened, errors: (await rulesNow(page, at, "one column")).filter((e) => e.includes("outside its tile")) };
  await unattack(page);

  // A plot drawn 20 px high: its values on one another (board 01, cause
  // one, which nothing outside the tile shows).
  const flattened = await attackStyle(page, "[data-walk-attack] { height: 20px !important; }", () => {
    const plot = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget .chart-plot")].find(
      (e) => e.getClientRects().length > 0 && e.querySelectorAll(".chart-plot__value").length > 1
    );
    if (!plot) return null;
    plot.setAttribute("data-walk-attack", "");
    return plot.closest(".dashboard-widget").id;
  });
  check(flattened, "attack plot: no plot with values on /");
  caught.plot = { tile: flattened, errors: (await rulesNow(page, at, "one column")).filter((e) => e.includes("values across each other")) };
  await unattack(page);

  // A compact form drawn in a sized tile, and its grid form hidden.
  const forms = await page.evaluate(() => {
    const [first, second] = document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget[data-size='L']");
    const compact = document.createElement("div");
    compact.className = "widget__compact walk-attack";
    compact.setAttribute("data-form", "compact");
    compact.innerHTML = "<p>Kompakt</p>";
    first.appendChild(compact);
    second.querySelector(":scope > .widget__wide").setAttribute("data-walk-attack", "");
    return { compact: first.id, hidden: second.id };
  });
  await attackStyle(page, "[data-walk-attack] { display: none !important; }");
  caught.forms = { ...forms, errors: await rulesNow(page, at, "one column") };
  await unattack(page);

  // An S drawn at half the width, and a tile moved out of the reading
  // order (drawn before the one ahead of it).
  const moved = await attackStyle(
    page,
    "[data-walk-attack='half'] { width: 50% !important; } [data-walk-attack='moved'] { order: -1 !important; }",
    () => {
      const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")];
      const s = tiles.find((t) => t.dataset.size === "S");
      s.setAttribute("data-walk-attack", "half");
      tiles[4].setAttribute("data-walk-attack", "moved");
      return { half: s.id, moved: tiles[4].id };
    }
  );
  caught.order = { ...moved, errors: await rulesNow(page, at, "one column") };
  await unattack(page);

  // The grid of two units drawn as one column, and a paired S said whole.
  await resize(page, UNITS[1]);
  const two = UNITS[1].width + " x " + UNITS[1].height;
  await attackStyle(page, "[data-role='dashboard-grid'] { grid-template-columns: minmax(0, 1fr) !important; }");
  caught.one_column = { errors: (await rulesNow(page, two, "two units")).filter((e) => e.includes("one unit's")) };
  await unattack(page);
  const said = await page.evaluate(() => {
    const s = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-units='1']");
    s.dataset.units = "2";
    return s.id;
  });
  caught.units = { tile: said, errors: (await rulesNow(page, two, "two units")).filter((e) => e.includes("data-units")) };
  await page.evaluate((id) => (document.getElementById(id).dataset.units = "1"), said);

  // One content: a row dropped at 393 px, a slot hidden at 690 px, then
  // the same tiles read at 1200 px; each named, in both fonts.
  const sigs = {};
  const victims = await page.evaluate(() => {
    const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")];
    const rows = tiles.find((t) => t.querySelector("li, tbody > tr"));
    const slots = tiles.find((t) => t !== rows && t.querySelector("[data-slot='companions'], [data-slot='line']"));
    // Sprint 39 W4: a table's column, and a list row's figure.
    const sized = tiles.filter((t) => ["S", "M", "L", "XL"].includes(t.dataset.size) && t !== rows && t !== slots);
    const cells = sized.find((t) => t.querySelector("tbody > tr > :nth-child(2)"));
    const figures = sized.find((t) => t !== cells && t.querySelector("li .num"));
    return {
      rows: rows.id,
      slots: slots.id,
      slot: slots.querySelector("[data-slot='companions']") ? "companions" : "line",
      cells: cells.id,
      figures: figures.id
    };
  });
  await resize(page, NARROW[1]);
  await attackStyle(
    page,
    "[data-walk-attack] { display: none !important; }",
    (v) => {
      document.getElementById(v.rows).querySelector("li, tbody > tr").setAttribute("data-walk-attack", "");
      document.querySelectorAll("#" + v.cells + " tbody > tr > :nth-child(2)").forEach((e) => e.setAttribute("data-walk-attack", ""));
      document.querySelector("#" + v.figures + " li .num").setAttribute("data-walk-attack", "");
    },
    victims
  );
  await eachFont(page, async (font) => file(sigs, "/", font.name, 393, await measureNarrow(page, { light: true })));
  await unattack(page);
  await resize(page, UNITS[1]);
  await attackStyle(
    page,
    "[data-walk-attack] { display: none !important; }",
    ([id, slot]) => document.querySelectorAll("#" + id + " [data-slot='" + slot + "']").forEach((e) => e.setAttribute("data-walk-attack", "")),
    [victims.slots, victims.slot]
  );
  await eachFont(page, async (font) => file(sigs, "/", font.name, 690, await measureNarrow(page, { light: true })));
  await unattack(page);
  await leave(phone);

  const desk = await browser.newContext({ viewport: WIDE });
  const wide = await desk.newPage();
  await open(wide, "/");
  await eachFont(wide, async (font) => file(sigs, "/", font.name, 1200, await measureNarrow(wide, { light: true })));
  const content = compareContent(sigs);
  caught.content = { ...victims, compared: content.compared, errors: content.errors };

  // A row's figure drawn far wider than its row (Sprint 39 W4): the
  // first row of „Allokation und Drift“ given an amount of 120 digits,
  // which spills past the tile.
  const spilled = await wide.evaluate(() => {
    const amount = document.querySelector("[data-role='allocation-drift-row'] [data-role='drift-to-target'] .whole-amount__brief");
    if (!amount) return null;
    amount.textContent = "9".repeat(120);
    return amount.closest(".dashboard-widget").id;
  });
  check(spilled, "attack spill: no row of „Allokation und Drift“ on /");
  const spill = (await measureNarrow(wide, { light: true })).tiles.find((t) => t.id === spilled);
  caught.spill = { tile: spilled, errors: spill.spill };
  await open(wide, "/");

  // The 12-column grid: the second widget of the first row moved onto the
  // first's place; a widget a row taller than its tile.
  await wide.evaluate(() => {
    const [first, second] = document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget");
    second.style.setProperty("--widget-col", first.dataset.col);
  });
  let m = await measure(wide, []);
  caught.overlap = { errors: wideRules(m, WIDE.width + " x " + WIDE.height).filter((e) => e.includes("overlap") || e.includes("starts at")) };

  await open(wide, "/");
  await wide.evaluate(() => {
    const el = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget");
    const h = Number(getComputedStyle(el).getPropertyValue("--widget-h"));
    el.style.setProperty("grid-row", el.dataset.row + " / span " + (h + 1));
  });
  m = await measure(wide, []);
  caught.taller = { errors: wideRules(m, WIDE.width + " x " + WIDE.height).filter((e) => e.includes("not its tile's")) };
  await leave(desk);

  // Under forced colours in the edit mode, the chosen size drawn as the
  // others are (the S39 closing act).
  const contrast = await browser.newContext({ viewport: NARROW[1], hasTouch: true, isMobile: true });
  const forced = await contrast.newPage();
  await forced.emulateMedia({ forcedColors: "active" });
  await open(forced, "/");
  await forced.click("[data-role='edit-start']");
  await forced.waitForSelector("[data-role='dashboard-grid'][data-editing='true']");
  await attackStyle(
    forced,
    ".widget__size.is-active { border-width: 0 !important; outline: 0 !important; background: none !important; forced-color-adjust: auto !important; }"
  );
  caught.forced_size = await sizeSwitches(forced);
  await unattack(forced);
  // And a drift bar's fill in the canvas's colour, on the first dashboard
  // that draws one.
  await resize(forced, WIDE);
  caught.forced_fill = { measured: 0, errors: [] };
  for (const where of DASHBOARDS) {
    await open(forced, where);
    await attackStyle(forced, ".drift-bar, .drift-bar__fill, .target-bar, .target-bar > i { forced-color-adjust: auto !important; }");
    caught.forced_fill = await driftFills(forced);
    if (caught.forced_fill.measured > 0) break;
  }
  await leave(contrast);
  return caught;
}

// --- S41 N1 begin ---
// The sections (ADR-0062's amendment of 2026-12-13, point 1; board
// ux-design-2026-12-13-sprint41/02 A; Sprint 41 N1): a section („Zeile“)
// is one content in every width class, as a size is. On the five starters
// the walk reads every section tile at 393, 690 and 1200 px, in both
// fonts, and holds that each shows the same slots, the same figures (every
// decimal figure of its text outside a plot), the same rows and the same
// cells per table column at the three widths. Off the grid nothing in a
// section's tile scrolls sideways and nothing leaves it, every text is at
// the floor and every target a thumb presses is 44 px each way (in the
// one column every target in the tile, in the two units the tile's own);
// on the grid at 834 px and at 694 px, where it begins, nothing in a tile
// scrolls sideways either. A disclosure in a section's body („Daten
// als Tabelle“, the retired rules) is opened before each read, so what it
// holds is held too. Every control of a section's body the desk shows (a
// sort control, a column's ⓘ, a link, a disclosure) is shown and visible
// at 393 and 690 px too, not dropped with a table's head nor hidden from
// sight only (the S41 closing act, group N, finding 1). At 393 px a long
// name in a section's pairs stays in its tile (finding 3, `longNames`). Every section on the five starters is compared: none
// is excused, and the walk says how many sections and cells it compared.
const SECTION_SIZES = ["row", "full"];
const SECTION_WIDTHS = [
  { width: 393, height: 852 },
  { width: 690, height: 900 },
  { width: 1200, height: 900 }
];
const SECTION_GRIDS = [{ width: 834, height: 1112 }, EDGE];
// A phone 3 px narrower than the widths' own, for the agent's mark alone.
const SMALL_PHONE = { width: 390, height: 844 };
// A wide desk, where a stacked plot's figure is wider than 900 px and
// the section's figure sets its table beside its plot (Sprint 41 F3): read on
// the grid's rules and for the plot and its table.
const SECTION_DESK = { width: 1440, height: 900 };
// Every control a thumb presses inside a section's tile.
const SECTION_TARGETS = "a[href], button, summary, select, input:not([type='hidden']), [role='button'], [role='tab']";

// Opens every disclosure in a section's body (not the head's ⓘ and ⋯, and
// not a column's ⓘ, a tooltip that lies over the table), every entry of a
// list that opens (`Dashboard.Figures.entries`), the filters a phone folds
// behind their button, and the years a phone shows by their total alone until
// one is pressed (`YearsTable`).
function openSectionDetails(page, { full = false } = {}) {
  return page.evaluate(({ sizes, full }) => {
    let opened = 0;
    for (const tile of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")) {
      if (full ? tile.dataset.full !== "true" : !sizes.includes(tile.dataset.size)) continue;
      for (const d of tile.querySelectorAll("details")) {
        if (d.closest(".widget__head, [data-role='section-info'], [data-role='widget-menu'], .metric-tooltip")) continue;
        if (!d.open) {
          d.open = true;
          opened += 1;
        }
      }
      for (const toggle of tile.querySelectorAll(".entries__toggle[aria-expanded='false']")) {
        toggle.setAttribute("aria-expanded", "true");
        opened += 1;
      }
      for (const toggle of tile.querySelectorAll(".prediction-filter-toggle[aria-expanded='false']")) {
        toggle.setAttribute("aria-expanded", "true");
        opened += 1;
      }
      for (const years of tile.querySelectorAll(".years-block[data-brief]:not([data-open])")) {
        years.setAttribute("data-open", "");
        opened += 1;
      }
    }
    return opened;
  }, { sizes: SECTION_SIZES, full });
}

// One read of every section tile on the page; with `full`, of the tile
// at its full size (Sprint 41 F3), whatever its size, and what of it is
// cut: a part whose box leaves a box that clips it, the tile included,
// and a tile that holds more than its height.
//
// A full size may hold one thing that scrolls (Sprint 44 W2): the falls of
// „Dips im Vergleich“, up to twenty columns, which no phone holds and no rows
// would let compare, and every security under heads that stay (the closing
// act, lens 3). Only as `SCROLLER` states it: a named region the keyboard
// reaches, whose overflow scrolls in the direction it runs over. What stands
// in its scrolled width or height is then not cut and not outside the tile,
// and is read scrolled to; any other scroller, or this one without its name,
// its focus or its scroll, is named.
const SCROLLER = "[data-role='dips-scroll'][role='region'][tabindex='0'][aria-label]";
function measureSections(page, { off = true, full = false } = {}) {
  return page.evaluate(
    ({ sizes, off, floor, targets, full, SCROLLER }) => {
      // Asked once of an element: nothing is drawn anew while this reads.
      const once = (ask) => {
        const known = new Map();
        return (e) => known.get(e) ?? known.set(e, ask(e)).get(e);
      };
      const shown = once((e) => e.getClientRects().length > 0 && e.checkVisibility({ opacityProperty: true, visibilityProperty: true }));
      // The scroller `e` stands in, or null (`SCROLLER`, above).
      const scrollerOf = once((e) => {
        const s = full ? e.closest(SCROLLER) : null;
        return s && ["auto", "scroll"].includes(getComputedStyle(s).overflowX) ? s : null;
      });
      // Whether the scroller `s` scrolls down too.
      const scrollsDown = once((s) => ["auto", "scroll"].includes(getComputedStyle(s).overflowY));
      const clipped = once((e) => {
        const cs = getComputedStyle(e);
        const r = e.getBoundingClientRect();
        if (cs.overflow !== "visible" && (r.width <= 1 || r.height <= 1)) return true;
        if (cs.clip && cs.clip !== "auto" && /rect\(\s*0(px)?[ ,]+0(px)?[ ,]+0(px)?[ ,]+0(px)?\s*\)/.test(cs.clip)) return true;
        return e.parentElement !== null && clipped(e.parentElement);
      });
      const path = (el) => {
        const parts = [];
        for (let e = el; e && e.nodeType === 1 && parts.length < 3; e = e.parentElement) {
          const cls = typeof e.className === "string" && e.className.trim() ? "." + e.className.trim().split(/\s+/).slice(0, 2).join(".") : "";
          parts.unshift(e.localName + (e.id ? "#" + e.id : "") + cls);
          if (e.id) break;
        }
        return parts.join(" > ");
      };
      // The words a reader sees: an HTML element's rendered text, never
      // its markup's when nothing of it is drawn (the S41 closing act, gate
      // lens, finding 5); an SVG element has no rendered text, so its own.
      const words = (e) => ((e instanceof HTMLElement ? e.innerText : e.textContent) || "").replace(/\s+/g, " ").trim();
      // A cell that says something: a dash alone („—“, a column with no
      // value for the row, as the remainder lines of „Beitrag je
      // Position“; „–“ where the cash-flow sections have nothing booked)
      // says nothing, at any width, nor does one whose reason only a screen
      // reader hears („p. a.“ of a trade under a year).
      const unheard = (e) => [...e.querySelectorAll("*")].filter((c) => shown(c) && clipped(c) && !clipped(c.parentElement)).reduce((text, c) => text.replace(words(c), ""), words(e)).trim();
      const said = (e) => shown(e) && lit.has(e) && !["", "—", "–"].includes(unheard(e));
      // A figure: a decimal number as the DE locale writes it (a comma and
      // its decimals), with its sign; a plot's gutter and axis are left
      // out, since how many of their ticks a plot draws follows its size.
      const FIGURE = /[−+-]?(?:\d{1,3}(?:\.\d{3})+|\d+)(?:,\d+)?(?:\s?%)?/g;
      // A date or a time is no figure (a whole number of it would be
      // compared digit group by digit group), nor is a span's name („12M“),
      // which a column's head has as text and a row's pair as its
      // generated label.
      const DATE = /\b\d{1,2}\.\d{1,2}\.(?:\d{2,4})?|\b\d{1,2}:\d{2}\b|\b\d{1,2}[MJ]\b/g;
      const plotted = (el) => el.closest("svg, .chart-plot, .chart-frame, .chart-axis");
      const vw = window.innerWidth;
      const read = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")].filter(
        (el) => (full ? el.dataset.full === "true" : sizes.includes(el.dataset.size)) && shown(el)
      );
      // The text a reader sees (the S41 closing act, gate lens, finding
      // 3): a text node whose element is drawn, whose colour is not
      // transparent, whose element and ancestors leave it at least 10 %
      // opaque, whose words have a box of 1 x 1 px or more, and which is
      // what the window shows at its words' centre — the element there
      // (`elementFromPoint`, the page scrolled so the point stands in the
      // window's middle half, clear of the bars) is its element or inside
      // it, so a text clipped away, covered, moved off the window or drawn
      // under another is not seen. Every element is hit-tested while the
      // test runs (`pointer-events` set to auto), so a cover that lets
      // the pointer through still covers. An SVG text is seen when drawn.
      // `lit`: every element that holds a seen text.
      const seen = new Set();
      const lit = new Set();
      {
        const probe = document.createElement("style");
        probe.textContent = "*, *::before, *::after { pointer-events: auto !important; }";
        document.head.appendChild(probe);
        const x0 = window.scrollX;
        const y0 = window.scrollY;
        const alpha = (c) => {
          if (c === "transparent") return 0;
          const slash = c.match(/\/\s*([\d.]+)(%?)\s*\)$/);
          if (slash) return parseFloat(slash[1]) / (slash[2] ? 100 : 1);
          const rgba = c.match(/^rgba\([^,]+,[^,]+,[^,]+,\s*([\d.]+)\)$/);
          return rgba ? parseFloat(rgba[1]) : 1;
        };
        const opacities = new Map();
        const opacity = (e) => {
          if (!e || e.nodeType !== 1) return 1;
          if (!opacities.has(e)) opacities.set(e, parseFloat(getComputedStyle(e).opacity) * opacity(e.parentElement));
          return opacities.get(e);
        };
        const points = [];
        for (const el of read) {
          const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
          for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            const parent = node.parentElement;
            if (!parent || !node.textContent.trim() || !shown(parent)) continue;
            if (parent instanceof SVGElement) {
              seen.add(node);
              continue;
            }
            if (alpha(getComputedStyle(parent).color) === 0 || opacity(parent) < 0.1) continue;
            const range = document.createRange();
            range.selectNodeContents(node);
            // Of a name that ends after its second line the others are not drawn.
            const end = getComputedStyle(parent).webkitLineClamp === "none" ? Infinity : parent.getBoundingClientRect().bottom + 1;
            let q = [...range.getClientRects()].filter((b) => b.width >= 1 && b.height >= 1 && b.bottom <= end).sort((a, b) => b.width * b.height - a.width * a.height)[0];
            // A name that ends in an ellipsis is read at the middle of what
            // stands there: cut to less than half, it is a name all the same.
            const slot = q && parent.closest("[data-name-slot]");
            if (slot && getComputedStyle(slot).textOverflow === "ellipsis") {
              const box = slot.getBoundingClientRect();
              const right = Math.min(q.right, box.right);
              if (right - q.left >= 1) q = { left: q.left, top: q.top, width: right - q.left, height: q.height };
            }
            if (q) points.push({ node, parent, x: q.left + q.width / 2, y: q.top + q.height / 2 + window.scrollY, scroller: scrollerOf(parent) });
          }
        }
        points.sort((a, b) => a.y - b.y);
        const vh = window.innerHeight;
        for (let i = 0; i < points.length; ) {
          window.scrollTo({ left: x0, top: Math.max(0, points[i].y - vh / 4), behavior: "instant" });
          const off = window.scrollY;
          for (const start = i; i < points.length; i++) {
            const p = points[i];
            const y = p.y - off;
            if (i > start && y > vh * 0.75) break;
            const at = (x, y) => {
              const hit = y >= 0 && y < vh && x >= 0 && x < vw ? document.elementFromPoint(x, y) : null;
              return Boolean(hit) && (hit === p.parent || p.parent.contains(hit));
            };
            if (at(p.x, y)) seen.add(p.node);
            else if (p.scroller) {
              // Scrolled to the middle of its region, as a reader would.
              const s = p.scroller;
              const box = s.getBoundingClientRect();
              const from = { x: s.scrollLeft, y: s.scrollTop };
              s.scrollLeft = from.x + p.x - (box.left + box.width / 2);
              if (scrollsDown(s)) s.scrollTop = from.y + y - (box.top + box.height / 2);
              if (at(p.x - (s.scrollLeft - from.x), y - (s.scrollTop - from.y))) seen.add(p.node);
              s.scrollLeft = from.x;
              s.scrollTop = from.y;
            }
          }
        }
        window.scrollTo({ left: x0, top: y0, behavior: "instant" });
        probe.remove();
        for (const node of seen) {
          for (let e = node.parentElement; e && !lit.has(e); e = e.parentElement) lit.add(e);
        }
      }
      const tiles = [];
      for (const el of read) {
        const r = el.getBoundingClientRect();
        const tile = { id: el.id, kind: el.dataset.widgetKind, size: el.dataset.size, width: r.width };
        tile.slots = [...new Set([...el.querySelectorAll("[data-slot]")].filter(shown).map((e) => e.dataset.slot))].sort();
        // The figures, in the order of the text.
        const figures = [];
        const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
        for (let node = walker.nextNode(); node; node = walker.nextNode()) {
          const parent = node.parentElement;
          if (!parent || !seen.has(node) || plotted(parent) || clipped(parent)) continue;
          if (parent.closest(".widget__head, [data-role='widget-menu'], [data-role='section-info'], .widget__edit, .widget__sizes")) continue;
          // The digits of a name („4,00 % 2031“) are no figure of the list: a
          // table ends a long name in an ellipsis and has it in its tooltip.
          if (parent.closest(".entries [data-name-slot], .measured [data-name-slot]")) continue;
          // An amount in whole units has its exact one behind it, which a
          // phone's opened entry draws: the two are one figure.
          const text = parent.closest(".whole-amount")?.title || node.textContent;
          for (const f of text.replace(/\s+/g, " ").replace(DATE, " ").match(FIGURE) || []) figures.push(f.replace("−", "-").replace(/\s/g, ""));
        }
        tile.figures = figures.sort();
        // A row a reader sees: one that holds a seen text.
        tile.rows = [...el.querySelectorAll("li, tbody > tr, .widget-row:not(li)")].filter((e) => lit.has(e) && !e.closest(".widget__head")).length;
        // The controls of its body a reader sees (the S41 closing act,
        // group N, finding 1): each by its role, its name or its words, so
        // a sort control or a column's ⓘ the desk shows and the phone hides
        // (a head dropped, or hidden from sight only) is named.
        tile.controls = [...el.querySelectorAll(targets)]
          .filter((c) => {
            if (c.closest(".widget__head, .widget__foot, [data-role='widget-menu'], .widget__edit, .widget__sizes")) return false;
            const q = c.getBoundingClientRect();
            return shown(c) && !clipped(c) && q.width > 1 && q.height > 1;
          })
          // An entry's link is its name in the table and „Öffnen“ where it
          // is opened in place: one way to one page.
          .map((c) => c.localName + ":" + ((c.closest("[data-role='entry']") && c.getAttribute("href")) || c.dataset.role || c.getAttribute("aria-label") || words(c).slice(0, 40)))
          .sort();
        tile.cellCount = 0;
        tile.cells = [...el.querySelectorAll("table")]
          .filter(shown)
          .map((table) => {
            const counts = [];
            for (const tr of table.querySelectorAll("tbody > tr")) {
              if (!shown(tr)) continue;
              [...tr.children].forEach((cell, i) => {
                if (said(cell) && !cell.matches(".entries__link")) {
                  counts[i] = (counts[i] || 0) + 1;
                  tile.cellCount += 1;
                }
              });
            }
            return [...counts].map((n) => n || 0).join(" ");
          })
          .join(" | ");
        // What scrolls sideways inside the tile: an element that keeps a
        // sideways scroll and holds more than its width.
        tile.scrolls = [];
        for (const d of [el, ...el.querySelectorAll("*")]) {
          if (d.ownerSVGElement || !shown(d) || scrollerOf(d) === d) continue;
          const ox = getComputedStyle(d).overflowX;
          if ((ox === "auto" || ox === "scroll") && d.scrollWidth > d.clientWidth + 1) {
            tile.scrolls.push(path(d) + " " + d.scrollWidth + " > " + d.clientWidth + " (" + ox + ")");
          }
        }
        // A table head's word broken over two lines („GE-WICH-T“): a
        // head names its column whole, at every width.
        tile.broken = [];
        for (const th of el.querySelectorAll("th")) {
          if (!shown(th) || clipped(th)) continue;
          const walker = document.createTreeWalker(th, NodeFilter.SHOW_TEXT);
          for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            const text = node.textContent;
            // A hard hyphen ends a word („All-|World“ may break there).
            const re = /[^\s\-‐]+[-‐]?/g;
            for (let w = re.exec(text); w; w = re.exec(text)) {
              const range = document.createRange();
              range.setStart(node, w.index);
              range.setEnd(node, w.index + w[0].length);
              const lines = new Set([...range.getClientRects()].filter((q) => q.width > 0.5).map((q) => Math.round(q.top)));
              if (lines.size > 1) tile.broken.push(JSON.stringify(w[0]) + " in " + path(th));
            }
          }
        }
        // A text cut with an ellipsis (UAT finding F-4 of the S41
        // closing act): the full size shows a widget whole, so no text
        // of its body is shortened to „…“ there. Read for a full size
        // only; a tile keeps its ellipsis where its size has no room.
        tile.ellipsed = [];
        if (full) {
          for (const d of el.querySelectorAll("*")) {
            if (d.ownerSVGElement || !shown(d) || clipped(d) || d.closest(".widget__head")) continue;
            const cs = getComputedStyle(d);
            if (cs.textOverflow === "ellipsis" && d.scrollWidth > d.clientWidth + 1 && d.textContent.trim()) {
              tile.ellipsed.push(JSON.stringify(d.textContent.replace(/\s+/g, " ").trim().slice(0, 30)) + " in " + path(d));
            }
          }
        }
        if (off) {
          tile.outside = [];
          for (const d of el.querySelectorAll("*")) {
            if (d.ownerSVGElement) continue;
            const dr = d.getBoundingClientRect();
            if (dr.width < 0.5 || dr.height < 0.5) continue;
            const scrolled = scrollerOf(d) && scrollerOf(d) !== d;
            const past = Math.max(
              0,
              ...(scrolled ? [] : [r.left - dr.left, dr.right - r.right, dr.right - vw]),
              ...(scrolled && scrollsDown(scrollerOf(d)) ? [] : [r.top - dr.top, dr.bottom - r.bottom])
            );
            if (past <= 1 || !shown(d) || clipped(d)) continue;
            if (tile.outside.length < 3) tile.outside.push(path(d) + " " + Math.round(past) + " px" + (words(d) ? " „" + words(d).slice(0, 30) + "“" : ""));
            tile.outsideCount = (tile.outsideCount || 0) + 1;
          }
          // The size a text is drawn at (the S41 closing act, gate lens,
          // finding 4): its font size times how its element is scaled — an
          // SVG text by its screen matrix; an HTML element by its effective
          // `zoom` (`currentCSSZoom`, its ancestors' included) and the
          // `transform` and `scale` of it and every ancestor.
          const scales = new Map();
          const scaleOf = (e) => {
            if (!e || e.nodeType !== 1) return 1;
            if (e instanceof SVGElement) {
              const m = e.getScreenCTM && e.getScreenCTM();
              return m ? Math.sqrt(Math.abs(m.a * m.d - m.b * m.c)) : 1;
            }
            if (!scales.has(e)) {
              const cs = getComputedStyle(e);
              let k = 1;
              if (cs.transform && cs.transform !== "none") {
                const m = new DOMMatrixReadOnly(cs.transform);
                k *= Math.sqrt(Math.abs(m.a * m.d - m.b * m.c));
              }
              if (cs.scale && cs.scale !== "none") {
                const [x, y = x] = cs.scale.split(/\s+/).map(parseFloat);
                k *= Math.sqrt(Math.abs(x * y));
              }
              scales.set(e, k * (e.parentElement && !(e.parentElement instanceof SVGElement) ? scaleOf(e.parentElement) : 1));
            }
            return scales.get(e);
          };
          const drawnAt = (e, cs) => parseFloat(cs.fontSize) * (e instanceof SVGElement ? 1 : e.currentCSSZoom || 1) * scaleOf(e);
          tile.small = [];
          const texts = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
          for (let node = texts.nextNode(); node; node = texts.nextNode()) {
            const parent = node.parentElement;
            const text = node.textContent.replace(/\s+/g, " ").trim();
            if (!text || !parent || !shown(parent) || clipped(parent)) continue;
            const range = document.createRange();
            range.selectNodeContents(node);
            if ([...range.getClientRects()].every((q) => q.width <= 0.5 || q.height <= 0.5)) continue;
            const size = Math.round(drawnAt(parent, getComputedStyle(parent)) * 100) / 100;
            if (size < floor) tile.small.push(size + " px " + JSON.stringify(text.slice(0, 30)) + " in " + path(parent));
          }
          // A generated text (`::before`, `::after` whose content says
          // something: a string, an attribute's value, a counter).
          for (const e of [el, ...el.querySelectorAll("*")]) {
            if (e instanceof SVGElement || !shown(e) || clipped(e)) continue;
            for (const pseudo of ["::before", "::after"]) {
              const cs = getComputedStyle(e, pseudo);
              const content = cs.content;
              if (!content || content === "none" || content === "normal" || cs.display === "none" || cs.visibility === "hidden") continue;
              const text = (content.match(/"(?:[^"\\]|\\.)*"|attr\([^)]*\)|counters?\([^)]*\)/g) || [])
                .map((part) => (part.startsWith('"') ? part.slice(1, -1) : part.startsWith("attr(") ? e.getAttribute(part.slice(5, -1).trim()) || "" : "1"))
                .join("")
                .replace(/\s+/g, " ")
                .trim();
              if (!text) continue;
              const size = Math.round(drawnAt(e, cs) * 100) / 100;
              if (size < floor) tile.small.push(size + " px " + JSON.stringify(text.slice(0, 30)) + " in " + path(e) + pseudo);
            }
          }
          tile.taps = [];
          for (const control of el.querySelectorAll(targets)) {
            if (control.closest(".widget__edit, .widget__sizes") || !shown(control)) continue;
            // A control inside another (a link in a summary) is the outer's.
            if (control.parentElement.closest(targets) && el.contains(control.parentElement.closest(targets))) continue;
            // A box a label wraps is pressed through its label.
            const t = control.matches("input") && control.closest("label") ? control.closest("label") : control;
            // A link in a sentence (WCAG 2.5.8's inline exception): drawn
            // inline in a block whose text says more than the link.
            if (getComputedStyle(t).display === "inline") {
              let block = t.parentElement;
              while (block && getComputedStyle(block).display.startsWith("inline")) block = block.parentElement;
              if (block && words(block).length > words(t).length + 1) continue;
            }
            const q = t.getBoundingClientRect();
            if (q.width === 0 || q.height === 0) continue;
            tile.taps.push({
              own: !!t.closest(".widget__head, .widget__foot"),
              text: (t.getAttribute("aria-label") || words(t)).slice(0, 30),
              width: Math.round(q.width * 10) / 10,
              height: Math.round(q.height * 10) / 10,
              path: path(t)
            });
          }
        }
        // Cut: a part's box past a box that clips it, up to the tile; a
        // line its box cuts with an ellipsis on purpose (a name whole in its
        // tooltip) is drawn as the one column draws it. A box clips where
        // its overflow is not visible (on that axis), where it contains its
        // paint (`contain: paint`, `strict`, `content`) and where a
        // `clip-path` draws it (an `inset()` to its inset box, any other
        // shape to its box); the S41 closing act, gate lens, finding 1. A
        // section is held so too, and the tile holds no more than its
        // height.
        const clips = new Map();
        const clipOf = (a) => {
          if (clips.has(a)) return clips.get(a);
          const cs = getComputedStyle(a);
          const box = a.getBoundingClientRect();
          const paint = /\b(paint|strict|content)\b/.test(cs.contain || "");
          const shaped = cs.clipPath && cs.clipPath !== "none";
          const rect = { left: box.left, right: box.right, top: box.top, bottom: box.bottom };
          const inset = shaped && cs.clipPath.match(/^inset\(([^)]*?)(?:\s+round\b[^)]*)?\)/);
          if (inset) {
            const v = inset[1].trim().split(/\s+/);
            const [t, r2 = t, b = t, l = r2] = v;
            const len = (x, of) => (x.endsWith("%") ? (parseFloat(x) / 100) * of : parseFloat(x) || 0);
            rect.top += len(t, box.height);
            rect.right -= len(r2, box.width);
            rect.bottom -= len(b, box.height);
            rect.left += len(l, box.width);
          }
          const c = {
            ox: paint || shaped || cs.overflowX !== "visible",
            oy: paint || shaped || cs.overflowY !== "visible",
            ellipsis: cs.textOverflow === "ellipsis",
            rect
          };
          clips.set(a, c);
          return c;
        };
        tile.cut = [];
        tile.cutCount = 0;
        for (const d of el.querySelectorAll("*")) {
          if (d.ownerSVGElement || !shown(d) || clipped(d)) continue;
          const dr = d.getBoundingClientRect();
          if (dr.width < 0.5 || dr.height < 0.5) continue;
          for (let a = d.parentElement; a; a = a.parentElement) {
            const c = clipOf(a);
            if (c.ellipsis) break;
            if (c.ox || c.oy) {
              // The scroller's width is its scrolled one, and its height
              // where it scrolls down; the boxes around it hold the scroller
              // itself, so what it holds ends here.
              const own = scrollerOf(a) === a;
              const ar = { ...c.rect };
              if (own) Object.assign(ar, { left: ar.left - a.scrollLeft, right: ar.left - a.scrollLeft + a.scrollWidth });
              if (own && scrollsDown(a)) Object.assign(ar, { top: ar.top - a.scrollTop, bottom: ar.top - a.scrollTop + a.scrollHeight });
              const past = Math.max(c.ox ? Math.max(ar.left - dr.left, dr.right - ar.right) : 0, c.oy ? Math.max(ar.top - dr.top, dr.bottom - ar.bottom) : 0);
              if (past > 1) {
                tile.cutCount += 1;
                if (tile.cut.length < 3) tile.cut.push(path(d) + " " + Math.round(past) + " px past " + path(a) + (words(d) ? " „" + words(d).slice(0, 30) + "“" : ""));
                break;
              }
              if (own) break;
            }
            if (a === el) break;
          }
        }
        tile.scrollHeight = el.scrollHeight;
        tile.clientHeight = el.clientHeight;
        if (full) {
          // A plot (a course's `.chart-plot`) at the full size's height:
          // 35 % of the tile's width, at least the narrow rule's (56 %,
          // 160 to 280 px) and at most 480 px.
          tile.plots = [...el.querySelectorAll(".chart-plot")].filter(shown).map((q) => {
            const w = r.width;
            return { height: Math.round(q.getBoundingClientRect().height * 10) / 10, want: Math.round(Math.max(Math.min(Math.max(160, 0.56 * w), 280), Math.min(0.35 * w, 480)) * 10) / 10 };
          });
          // What the tile is higher than its content: its height here
          // against the one it takes out of the grid, its width kept.
          const kept = el.style.cssText;
          Object.assign(el.style, { position: "absolute", width: r.width + "px", height: "auto", alignSelf: "start" });
          tile.blank = Math.round(r.height - el.getBoundingClientRect().height);
          el.style.cssText = kept;
        }
        tile.seen = [...seen].filter((n) => el.contains(n)).length;
        tiles.push(tile);
      }
      return { vw, scrollWidth: Math.max(document.documentElement.scrollWidth, document.body.scrollWidth), tiles };
    },
    { sizes: SECTION_SIZES, off, floor: FLOOR, targets: SECTION_TARGETS, full, SCROLLER }
  );
}

const sectionName = (t) => "#" + t.id + " (" + t.kind + " " + t.size + ")";

// The rules off the grid (`cls`: "one column" or "two units") and on it.
function sectionRules(m, at, cls) {
  const errors = [];
  if (cls !== "grid" && m.scrollWidth > m.vw + 0.5) errors.push(at + ": the page scrolls sideways (" + m.scrollWidth + " > " + m.vw + ")");
  for (const t of m.tiles) {
    const mine = (message) => errors.push(at + ": " + sectionName(t) + " " + message);
    if (t.scrolls.length > 0) mine("scrolls sideways inside its tile: " + t.scrolls.slice(0, 2).join("; "));
    if (t.broken.length > 0) mine("breaks a head's word: " + t.broken.slice(0, 2).join("; "));
    // The S41 closing act, gate lens, finding 1: nothing cut, in every
    // class, and the tile holds no more than its height.
    if (t.cutCount > 0) mine("cuts " + t.cutCount + " part(s): " + t.cut.join("; "));
    if (t.scrollHeight > t.clientHeight + 1) mine("holds " + t.scrollHeight + " px in " + t.clientHeight + " px");
    if (cls === "grid") continue;
    if (t.outsideCount > 0) mine("has " + t.outsideCount + " part(s) outside its tile: " + t.outside.join("; "));
    for (const s of t.small.slice(0, 3)) mine("holds a text under " + FLOOR + " px, " + s);
    for (const q of t.taps) {
      if (cls === "two units" && !q.own) continue;
      if (q.width < TAP - 0.5 || q.height < TAP - 0.5) mine("has a target under " + TAP + " px, " + q.width + " x " + q.height + ": " + JSON.stringify(q.text) + " (" + q.path + ")");
    }
  }
  return errors;
}

// One content: each section's slots, figures, rows and cells, per font,
// at the three widths; the read at 1200 px is the desk's, which the
// others are held against. `sigs`: path → tile id → font → width → read.
function compareSections(sigs, widthsRead = SECTION_WIDTHS) {
  const errors = [];
  let compared = 0;
  let cells = 0;
  const desk = widthsRead[widthsRead.length - 1].width;
  for (const [where, tiles] of Object.entries(sigs)) {
    for (const [id, fonts] of Object.entries(tiles)) {
      let whole = true;
      for (const [font, widths] of Object.entries(fonts)) {
        const first = widths[desk];
        if (!first || widthsRead.some((s) => !widths[s.width])) {
          whole = false;
          continue;
        }
        cells += first.cellCount;
        for (const { width } of widthsRead) {
          if (width === desk) continue;
          const read = widths[width];
          const at = where + " " + width + " px (" + font + "): #" + id + " (" + first.kind + " " + first.size + ")";
          const then = desk + " px";
          if (read.slots.join(" ") !== first.slots.join(" ")) errors.push(at + " shows the slots [" + read.slots.join(", ") + "], at " + then + " [" + first.slots.join(", ") + "]");
          if (read.figures.join(" ") !== first.figures.join(" ")) {
            const missing = first.figures.filter((f, i, all) => all.slice(0, i + 1).filter((g) => g === f).length > read.figures.filter((g) => g === f).length);
            const extra = read.figures.filter((f, i, all) => all.slice(0, i + 1).filter((g) => g === f).length > first.figures.filter((g) => g === f).length);
            errors.push(at + " shows " + read.figures.length + " figures, at " + then + " " + first.figures.length + " (missing " + JSON.stringify(missing.slice(0, 4)) + ", more " + JSON.stringify(extra.slice(0, 4)) + ")");
          }
          if (read.rows !== first.rows) errors.push(at + " shows " + read.rows + " rows, at " + then + " " + first.rows);
          const hidden = first.controls.filter((c, i, all) => all.slice(0, i + 1).filter((d) => d === c).length > read.controls.filter((d) => d === c).length);
          if (hidden.length > 0) errors.push(at + " hides the control(s) " + JSON.stringify([...new Set(hidden)].slice(0, 4)) + ", shown at " + then);
          if (read.cells !== first.cells) errors.push(at + " shows the cells per column [" + read.cells + "], at " + then + " [" + first.cells + "]");
        }
      }
      if (whole && Object.keys(fonts).length > 0) compared += 1;
    }
  }
  return { errors, compared, cells };
}

function fileSections(sigs, where, font, width, m) {
  for (const t of m.tiles) {
    sigs[where] = sigs[where] || {};
    sigs[where][t.id] = sigs[where][t.id] || {};
    sigs[where][t.id][font] = sigs[where][t.id][font] || {};
    sigs[where][t.id][font][width] = { kind: t.kind, size: t.size, slots: t.slots, figures: t.figures, rows: t.rows, cells: t.cells, cellCount: t.cellCount, controls: t.controls };
  }
}

// A section's stacked plot and its table (Sprint 41 F3; ADR-0062's
// amendment of 2026-12-13, the addition of 2026-12-15, point 6; board 04
// A): the table stands under the plot, both across the figure's width, in
// every class; the plot is 35 % of its width high, at least the narrow
// rule's height (56 % of its width, 160 to 280 px) and at most 480 px.
// Answers {errors, measured}: the breaks and how many plots it measured.
function stackRules(page, at, { full = false } = {}) {
  return page.evaluate(
    ({ at, sizes, full }) => {
      const errors = [];
      let measured = 0;
      for (const tile of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")) {
        if (full ? tile.dataset.full !== "true" : !sizes.includes(tile.dataset.size)) continue;
        for (const body of tile.querySelectorAll(".stack-figure__body")) {
          const plot = body.querySelector(":scope > .stack-figure__chart.stack-parts");
          const table = body.querySelector("[data-role='entries']");
          if (!plot || !table || plot.getClientRects().length === 0) continue;
          measured += 1;
          const b = body.getBoundingClientRect();
          const p = plot.getBoundingClientRect();
          const t = table.getBoundingClientRect();
          const name = at + ": #" + tile.id + " (" + tile.dataset.widgetKind + " " + tile.dataset.size + ")";
          if (t.top < p.bottom - 1) errors.push(name + " sets its table beside its plot (the table's top " + Math.round(t.top - p.bottom) + " px from the plot's bottom)");
          for (const [what, r] of [["plot", p], ["table", t]]) {
            if (Math.abs(r.width - b.width) > 1.5) errors.push(name + "'s " + what + " is " + Math.round(r.width) + " px wide, the figure " + Math.round(b.width));
          }
          const w = p.width;
          const want = Math.max(Math.min(Math.max(160, 0.56 * w), 280), Math.min(0.35 * w, 480));
          if (Math.abs(p.height - want) > 2) errors.push(name + "'s plot is " + Math.round(p.height) + " px high, its rule " + Math.round(want));
        }
      }
      return { errors, measured };
    },
    { at, sizes: SECTION_SIZES, full }
  );
}

// The arrangement of a full size and of the section „Wertentwicklung“
// (the S41 closing act, gate lens, finding 2; ADR-0062's amendment of
// 2026-12-13, the addition of 2026-12-15, point 6: a full form is arranged
// as its size is in the one column, its parts one under another; a plot's
// table or list under the plot). Answers {errors, measured}.
//
// - Its blocks — every plot (`.chart-plot`, `.chart-frame`,
//   `.stack-figure__chart`, `.widget-cycle__plot`, `.sunburst-figure`),
//   table and list (`table`, `ul`, `ol`, `dl`) of its body, the outermost of each nest, a screen reader's 1 px box left out
//   — stand one under another: no two share a line (their vertical
//   extents overlap by more than SLACK). Every pair is held, so two lists
//   side by side („Höchste“ beside „Niedrigste“) are named as a plot beside
//   its table is.
// - At its full size (`full`), its parts: the tile's drawn children in
//   the flow and, where one is the wide form (`.widget__wide`), that
//   form's — the two levels a kind's full form puts its slots on (a figure
//   and its line straight in the tile, or in the wide form as „Gesamtwert“
//   does; „Allokation und Drift“'s rows and their note in it). Each spans
//   its parent's content width (± SLACK) and starts below the one before.
//   A slot nested deeper is a part's own business, held by the blocks.
function arrangeRules(page, at, { full = false } = {}) {
  return page.evaluate(
    ({ at, full, slack }) => {
      const errors = [];
      let measured = 0;
      const PLOTS = ".chart-plot, .chart-frame, .stack-figure__chart, .widget-cycle__plot, .sunburst-figure";
      const BLOCKS = PLOTS + ", table, ul, ol, dl";
      const drawn = (e) => {
        if (e.getClientRects().length === 0 || !e.checkVisibility({ visibilityProperty: true })) return false;
        const r = e.getBoundingClientRect();
        return r.width > 1 && r.height > 1;
      };
      const what = (e) => (e.matches(PLOTS) ? "plot" : e.matches("table") ? "table" : "list") + " " + e.localName + (e.classList[0] ? "." + e.classList[0] : "");
      const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")].filter((t) =>
        full ? t.dataset.full === "true" : t.dataset.widgetKind === "performance" && t.dataset.size === "row"
      );
      for (const tile of tiles) {
        if (!drawn(tile)) continue;
        measured += 1;
        const name = at + ": #" + tile.id + " (" + tile.dataset.widgetKind + " " + tile.dataset.size + (full ? ", full" : "") + ")";
        const blocks = [...tile.querySelectorAll(BLOCKS)].filter(
          (b) =>
            drawn(b) &&
            !b.closest(".widget__head, .widget__foot, [data-role='widget-menu'], details.metric-tooltip, .widget__edit, .widget__sizes") &&
            !(b.parentElement && b.parentElement.closest(BLOCKS) && tile.contains(b.parentElement.closest(BLOCKS)))
        );
        for (let i = 0; i < blocks.length; i++) {
          for (let j = i + 1; j < blocks.length; j++) {
            const a = blocks[i].getBoundingClientRect();
            const b = blocks[j].getBoundingClientRect();
            const shared = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
            if (shared > slack) {
              const [first, second] = blocks[i].matches(PLOTS) || !blocks[j].matches(PLOTS) ? [blocks[i], blocks[j]] : [blocks[j], blocks[i]];
              errors.push(name + " sets its " + what(second).split(" ")[0] + " beside its " + what(first).split(" ")[0] + " (" + what(second) + " and " + what(first) + " share " + Math.round(shared) + " px of their height)");
            }
          }
        }
        if (!full) continue;
        const partsOf = (parent) =>
          [...parent.children].filter((c) => {
            const cs = getComputedStyle(c);
            return cs.display !== "none" && cs.position !== "absolute" && cs.position !== "fixed" && c.getBoundingClientRect().height >= 0.5;
          });
        const level = (parent) => {
          const cs = getComputedStyle(parent);
          const pr = parent.getBoundingClientRect();
          const left = pr.left + parent.clientLeft + parseFloat(cs.paddingLeft);
          const width = parent.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight);
          let above = null;
          for (const part of partsOf(parent)) {
            const q = part.getBoundingClientRect();
            const label = part.localName + (part.classList[0] ? "." + part.classList[0] : "") + (part.dataset.slot ? "[" + part.dataset.slot + "]" : "");
            if (Math.abs(q.left - left) > slack || Math.abs(q.width - width) > slack) {
              errors.push(name + "'s part " + label + " spans " + Math.round(q.left - left) + " to " + Math.round(q.right - left) + " px of the " + Math.round(width) + " px it stands in, not its width");
            }
            if (above && q.top < above.bottom - slack) errors.push(name + "'s part " + label + " starts " + Math.round(above.bottom - q.top) + " px above the bottom of the part before it");
            above = q;
          }
          return partsOf(parent);
        };
        for (const part of level(tile)) if (part.classList.contains("widget__wide")) level(part);
      }
      return { errors, measured };
    },
    { at, full, slack: SLACK }
  );
}

// A name longer than the line in a section's pairs (the S41 closing act,
// group N, finding 3; plan D-5's „a name longer than the tile“): in every
// section table drawn as rows, the first named pair's label becomes a
// benchmark's full name and the first pair without a label gains a
// category's, both synthetic, so the walk holds a long user-entered name
// whatever the seed names. `undo` puts the page back. Answers how many
// pairs it lengthened.
const LONG_NAME = "Corvid Physical Test Exchange Traded Commodity Accumulating Share Class EUR Hedged";
function longNames(page, { undo = false } = {}) {
  return page.evaluate(
    ({ sizes, name, undo }) => {
      if (undo) {
        document.querySelectorAll("[data-walk-label]").forEach((c) => {
          c.setAttribute("data-label", c.getAttribute("data-walk-label"));
          c.removeAttribute("data-walk-label");
        });
        document.querySelectorAll(".walk-long").forEach((e) => e.remove());
        document.querySelectorAll("[data-walk-long]").forEach((e) => e.removeAttribute("data-walk-long"));
        return 0;
      }
      let n = 0;
      for (const tile of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")) {
        if (!sizes.includes(tile.dataset.size)) continue;
        for (const table of tile.querySelectorAll("table[data-rows]")) {
          if (table.getClientRects().length === 0 || getComputedStyle(table).display !== "block") continue;
          const named = [...table.querySelectorAll("tbody > tr > [data-label]")].find((c) => c.dataset.label !== "" && c.getClientRects().length > 0);
          if (named) {
            named.setAttribute("data-walk-label", named.dataset.label);
            named.setAttribute("data-label", name);
            n += 1;
          }
          const bare = [...table.querySelectorAll("tbody > tr > [data-label='']")].find((c) => c.getClientRects().length > 0);
          if (bare) {
            const span = document.createElement("span");
            span.className = "walk-long";
            span.textContent = " " + name;
            bare.appendChild(span);
            bare.setAttribute("data-walk-long", "");
            n += 1;
          }
        }
      }
      return n;
    },
    { sizes: SECTION_SIZES, name: LONG_NAME, undo }
  );
}

// A lengthened pair whose text runs past its own box (its label is a
// generated `::before`, no element the walk's „outside“ sees): the pair's
// content wider than the pair, or the pair past its tile.
function longOverflow(page, at) {
  return page.evaluate((at) => {
    const errors = [];
    for (const cell of document.querySelectorAll("[data-walk-label], [data-walk-long]")) {
      const tile = cell.closest(".dashboard-widget");
      const t = tile.getBoundingClientRect();
      const c = cell.getBoundingClientRect();
      const past = Math.max(cell.scrollWidth - cell.clientWidth, c.right - t.right, t.left - c.left);
      if (past > 1) errors.push(at + ": #" + tile.id + " (" + tile.dataset.widgetKind + " " + tile.dataset.size + ") has a pair whose long name runs " + Math.round(past) + " px past it or its tile");
    }
    return errors;
  }, at);
}

// Every starter at the three widths and on the grid at 834 and 694 px, in both
// fonts. Answers {errors, measured}.
// `widths` (the sections attack's meta case, Sprint 42 closing act, lens 3
// F1): the widths of SECTION_WIDTHS read instead of all of them and the
// grids' and the desk's, the widest the reference.
async function sectionWalk(browser, starters, { hook = null, widths = null } = {}) {
  const errors = [];
  const sigs = {};
  const measured = { sections: 0, reads: 0, grid_reads: 0, taps: 0, texts: 0 };
  // The attacks draw their own breaks: the row form is asked on the clean pages.
  const form = hook ? null : rowForm(args.row_victims);
  const ctx = await browser.newContext({ viewport: SECTION_WIDTHS[0], hasTouch: true, isMobile: true });
  const page = await ctx.newPage();
  let standing = null;
  for (const entry of starters) {
    // A starter's address, or a starter with clicks after it opened (a
    // level of „Wertentwicklung“, Sprint 41 F3), filed under its label.
    // A starter with a browser preference stored before it opens
    // („Positionen“ with „Kurs“ and „Marktwert“ picked; the S41 closing
    // act, group N, finding 2), taken away after it.
    // An entry's `off` names a 393 px attack the sections attack leaves
    // out on it (its meta case).
    // The same page asked again (the meta case) stands as its last read left it.
    const { path, clicks = [], label = path, storage = {}, off = null, unasked = [] } = typeof entry === "string" ? { path: entry } : entry;
    const where = label;
    await resize(page, SECTION_WIDTHS[0]);
    const asked = JSON.stringify([path, clicks, storage]);
    if (asked !== standing) {
      if (standing === null) await open(page, path);
      await page.evaluate((pairs) => {
        window.localStorage.clear();
        Object.entries(pairs).forEach(([k, v]) => window.localStorage.setItem(k, v));
      }, storage);
      if (standing !== null || Object.keys(storage).length > 0) await open(page, path);
      for (const selector of clicks) {
        await page.click(selector);
        const state = await settle(page);
        check(state.connected && state.settled, label + " did not settle after " + selector);
      }
      standing = asked;
    }
    // The wide desk for a level of „Wertentwicklung“ only: no other
    // section changes its arrangement past 1200 px.
    const sizes = widths || [...SECTION_WIDTHS, ...SECTION_GRIDS, ...(clicks.length > 0 ? [SECTION_DESK] : [])];
    for (const size of sizes) {
      await resize(page, size);
      await openSectionDetails(page);
      if (hook) await hook(page, size.width, label, off);
      if (form) await form.read(page, label, size, unasked);
      const cls = size.width < 600 ? "one column" : size.width < EDGE.width ? "two units" : "grid";
      await eachFont(page, async (font) => {
        if (form) await form.inFont(page, label, size, font, unasked);
        const m = await measureSections(page, { off: cls !== "grid" });
        const at = where + " " + size.width + " x " + size.height + " (" + font.name + ")";
        errors.push(...sectionRules(m, at, cls));
        const stacks = await stackRules(page, at);
        errors.push(...stacks.errors);
        measured.stacks = (measured.stacks || 0) + stacks.measured;
        const arranged = await arrangeRules(page, at);
        errors.push(...arranged.errors);
        measured.arranged = (measured.arranged || 0) + arranged.measured;
        if (SECTION_GRIDS.includes(size)) measured.grid_reads += m.tiles.length;
        else if (size === SECTION_DESK) measured.desk_reads = (measured.desk_reads || 0) + m.tiles.length;
        else {
          fileSections(sigs, where, font.name, size.width, m);
          measured.reads += m.tiles.length;
        }
        measured.seen = (measured.seen || 0) + m.tiles.reduce((n, t) => n + t.seen, 0);
        if (cls !== "grid") measured.taps += m.tiles.reduce((n, t) => n + t.taps.length, 0);
        // A long name in a pair stays in its tile at 393 px.
        if (size === SECTION_WIDTHS[0]) {
          const lengthened = await longNames(page);
          if (lengthened > 0) {
            const long = await measureSections(page);
            errors.push(...sectionRules(long, at + " with a long name in a pair", cls).filter((e) => e.includes("outside its tile")));
            errors.push(...(await longOverflow(page, at + " with a long name in a pair")));
            measured.long_names = (measured.long_names || 0) + lengthened;
          }
          await longNames(page, { undo: true });
        }
      });
      if (hook) await unattack(page);
    }
    if (form) {
      await resize(page, SMALL_PHONE);
      await eachFont(page, (font) => form.inFont(page, label, SMALL_PHONE, font));
    }
  }
  await leave(ctx);
  if (form) measured.rows = form.answers();
  const content = compareSections(sigs, widths || SECTION_WIDTHS);
  errors.push(...content.errors);
  if (content.compared === 0) errors.push("sections: the walk compared no section");
  measured.sections = content.compared;
  measured.cells = content.cells;
  return { errors, measured };
}

// The walk's own check for the sections: at 393 px a table's second column
// hidden, a row dropped, a table given `overflow-x: auto` (drawn wider
// than its tile) and a control of a section's body hidden (the S41
// closing act, group N, finding 1), each in a section of its own; each
// must be named.
// The S41 closing act, gate lens, finding 3: text drawn so no reader
// sees it, each in a section of its own at 690 px — a table's first
// column transparent, clipped to nothing (`clip-path`), at 0 px or its
// content skipped (`content-visibility`); a list's rows after the first
// at 1 % opacity or stacked on one place; a section's figures transparent
// with other figures drawn over them (`::after`).
const UNSEEN = {
  transparent: "[data-walk-attack='transparent'], [data-walk-attack='transparent'] * { color: transparent !important; }",
  clip: "[data-walk-attack='clip'] { clip-path: inset(50%) !important; }",
  fontzero: "[data-walk-attack='fontzero'], [data-walk-attack='fontzero'] * { font-size: 0 !important; }",
  skipped: "[data-walk-attack='skipped'] { content-visibility: hidden !important; }",
  faint: "[data-walk-attack='faint'] { opacity: 0.01 !important; }",
  stacked: "[data-walk-stack] { position: relative !important; } [data-walk-attack='stacked'] { position: absolute !important; top: 0 !important; left: 0 !important; right: 0 !important; }",
  veil: "[data-walk-attack='veil'], [data-walk-attack='veil'] * { color: transparent !important; } [data-walk-attack='veil'] { position: relative !important; } [data-walk-attack='veil']::after { content: '0,00'; position: absolute; left: 0; top: 0; color: #c00; }",
  // The S41 closing act, gate lens, the smaller finding: a figure with no
  // decimals (a count, a whole quantity, a percent) hidden.
  whole: "[data-walk-attack='whole'] { visibility: hidden !important; }"
};

// Marks, per kind of UNSEEN in `order`, a section of its own that can
// carry it; answers {kind: tile id}.
function markUnseen(page, order) {
  return page.evaluate(
    ({ order, sizes }) => {
      const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")].filter(
        (t) => sizes.includes(t.dataset.size) && t.getClientRects().length > 0
      );
      const drawn = (e) => e.getClientRects().length > 0 && e.innerText.trim() !== "";
      const column = (t) => {
        const cells = [...t.querySelectorAll("tbody > tr > td:first-child")].filter(drawn);
        return cells.length > 0 ? cells : null;
      };
      const rows = (t) => {
        const list = [...t.querySelectorAll("ul, ol, tbody")].find(
          (l) => !l.closest(".widget__head, [data-role='widget-menu'], details.metric-tooltip") && [...l.children].filter(drawn).length >= 3
        );
        return list ? [...list.children].filter(drawn).slice(1) : null;
      };
      const figures = (t) => {
        const nums = [...t.querySelectorAll(".num")].filter(
          (e) => drawn(e) && /\d,\d/.test(e.innerText) && !e.closest(".widget__head, svg, .chart-plot, .chart-frame, .chart-axis") && !e.querySelector(".num")
        );
        return nums.length > 0 ? nums : null;
      };
      const whole = (t) => {
        const e = [...t.querySelectorAll("span, strong, b, small, dd, td, a, button")].find(
          (e) => e.children.length === 0 && drawn(e) && /^[−+-]?\d+(\s?%)?$/.test(e.innerText.trim()) && !e.closest(".widget__head, svg, .chart-plot, .chart-frame, .chart-axis")
        );
        return e ? [e] : null;
      };
      const pick = { transparent: column, clip: column, fontzero: column, skipped: column, faint: rows, stacked: rows, veil: figures, whole };
      const used = new Set();
      const out = {};
      for (const kind of order) {
        for (const t of tiles) {
          if (used.has(t)) continue;
          const els = pick[kind](t);
          if (!els) continue;
          for (const e of els) e.setAttribute("data-walk-attack", kind);
          if (kind === "stacked") els[0].parentElement.setAttribute("data-walk-stack", "");
          used.add(t);
          out[kind] = t.id;
          break;
        }
      }
      return out;
    },
    { order, sizes: SECTION_SIZES }
  );
}

// The 393 px attacks of the sections attack, by key: those of a section's
// cells, rows and controls, and those of its parts' size and place. An
// entry's `off` leaves its key's rule out while its victim is still
// marked and named, so the attack test's assertions must fail for that
// key (the meta case, Sprint 42 closing act, lens 3 F1).
// The table that scrolls is as wide as its place, whatever it holds
// (`contain`): around a grid track of its content's width the section grew
// with it and scrolled nowhere.
const SECTION_ATTACKS_393 = {
  column: "[data-walk-attack='column'] { display: none !important; }",
  row: "[data-walk-attack='row'] { display: none !important; }",
  scroll: "[data-walk-attack='scroll'] { display: block !important; overflow-x: auto !important; contain: inline-size !important; } [data-walk-attack='scroll'] > * { min-width: 900px !important; }",
  control: "[data-walk-attack='control'] { display: none !important; }",
  inner: "[data-walk-attack='inner'] > * { display: none !important; }"
};
const SECTION_OWN_393 = {
  scaled: "[data-walk-attack='scaled'] { transform: scale(0.6) !important; transform-origin: 0 0 !important; }",
  zoomed: "[data-walk-attack='zoomed'] { zoom: 0.6 !important; }",
  tiny: "[data-walk-attack='tiny']::after { content: 'Stand 16.12.2026, 08:00'; font-size: 7px; }",
  capped: "[data-walk-attack='capped'] { max-height: 400px !important; overflow: hidden !important; }",
  narrowed:
    "[data-walk-attack='narrowed'] { overflow: hidden !important; width: 60% !important; max-width: 60% !important; }\n[data-walk-attack='narrowed'] > table { width: 166% !important; min-width: 166% !important; max-width: none !important; }",
  moved: "[data-walk-attack='moved'] { position: relative !important; top: 5000px !important; }"
};
const attackRules = (rules, off) =>
  Object.entries(rules)
    .filter(([key]) => key !== off)
    .map(([, css]) => css)
    .join("\n");

async function sectionAttack(browser, starters, widths = null) {
  const victims = {};
  // The labels read, in order.
  const reads = [];
  const hook = async (page, width, label, off) => {
    // The S41 closing act, gate lens, finding 3: at 690 px text no reader
    // sees, each kind first where it has fewest victims yet.
    if (width === 690) {
      await attackStyle(page, Object.values(UNSEEN).join("\n"));
      const order = Object.keys(UNSEEN).sort((a, b) => (victims[a] || []).length - (victims[b] || []).length);
      for (const [k, id] of Object.entries(await markUnseen(page, order))) (victims[k] = victims[k] || []).push(label + " #" + id);
      return;
    }
    // Sprint 41 F3: at 1200 px a stacked plot's table set beside it; the
    // S41 closing act, gate lens, finding 2: at the default level the
    // plot's table („Daten als Tabelle“) set beside it in a column of
    // 400 px, which leaves the plot wide enough to be as high as its table
    // starts, and at a level of the % series its lines' table beside them.
    if (width === 1200) {
      const beside = await attackStyle(
        page,
        "[data-walk-attack='beside'] { grid-template-columns: minmax(0, 1fr) 20rem !important; } [data-walk-attack='beside-figure'] { display: grid !important; grid-template-columns: minmax(0, 1fr) 400px !important; align-items: start !important; } [data-walk-attack='beside-figure'] > .perf-table-disclosure { grid-column: 2 !important; grid-row: 1 / span 3 !important; }",
        () => {
          const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-widget-kind='performance'].widget--row");
          if (!tile) return null;
          const body = tile.querySelector(".stack-figure__body");
          const figure = tile.querySelector(".perf-figure:not(.stack-figure)");
          if (body) body.setAttribute("data-walk-attack", "beside");
          else if (figure) figure.setAttribute("data-walk-attack", "beside-figure");
          else return null;
          return tile.id;
        }
      );
      if (beside) (victims.beside = victims.beside || []).push(label + " #" + beside);
      return;
    }
    if (width !== 393) return;
    // A read holds the attacks on a section's cells, rows and controls or
    // those on its parts' size and place, by turns (the first read the
    // former), never both: a cut, a cap or a moved row changes a section's
    // cells per column, its rows and its controls too, so in a shared
    // section a column shown again passed on the cuts' errors, and a row
    // put back on a moved row's (Sprint 42 closing act, lens 3 F1; its
    // meta case found the row's). An entry that leaves an attack out
    // holds that attack's kind.
    if (!reads.includes(label)) reads.push(label);
    const cells = off ? off in SECTION_ATTACKS_393 : reads.indexOf(label) % 2 === 0;
    if (cells) await cellAttacks(page, label, off);
    else await partAttacks(page, label, off);
  };
  const cellAttacks = async (page, label, off) => {
    const v = await attackStyle(
      page,
      attackRules(SECTION_ATTACKS_393, off),
      (sizes) => {
        const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")].filter((t) => sizes.includes(t.dataset.size));
        const out = {};
        const column = tiles.find((t) => [...t.querySelectorAll("tbody > tr > :nth-child(2)")].some((c) => c.textContent.trim()));
        if (column) {
          column.querySelectorAll("tbody > tr > :nth-child(2)").forEach((e) => e.setAttribute("data-walk-attack", "column"));
          out.column = column.id;
        }
        const row = tiles.find((t) => t !== column && t.querySelector("li, tbody > tr, .widget-row:not(li)"));
        if (row) {
          row.querySelector("li, tbody > tr, .widget-row:not(li)").setAttribute("data-walk-attack", "row");
          out.row = row.id;
        }
        const scroll = tiles.find((t) => t !== column && t !== row && t.querySelector("table"));
        if (scroll) {
          scroll.querySelector("table").setAttribute("data-walk-attack", "scroll");
          out.scroll = scroll.id;
        }
        // The S41 closing act, group N, finding 1: a control of a
        // section's body (a sort control, a column's ⓘ, a disclosure)
        // hidden at 393 px.
        const bodyControl = (t) =>
          [...t.querySelectorAll("button, summary")].find(
            (c) => !c.closest(".widget__head, .widget__foot, [data-role='widget-menu']") && c.getClientRects().length > 0
          );
        const control = tiles.find((t) => t !== column && t !== row && t !== scroll && bodyControl(t));
        if (control) {
          bodyControl(control).setAttribute("data-walk-attack", "control");
          out.control = control.id;
        }
        // The S41 closing act, gate lens, finding 5: a column's cells drawn
        // with nothing in them, their words kept in the markup (wrapped in
        // a hidden child), in a fifth section.
        const used = [column, row, scroll, control];
        const inner = tiles.find((t) => !used.includes(t) && [...t.querySelectorAll("tbody > tr > td:first-child")].some((c) => c.innerText.trim() !== ""));
        if (inner) {
          for (const cell of inner.querySelectorAll("tbody > tr > td:first-child")) {
            const wrap = document.createElement("span");
            wrap.setAttribute("data-walk-wrap", "");
            while (cell.firstChild) wrap.appendChild(cell.firstChild);
            cell.appendChild(wrap);
            cell.setAttribute("data-walk-attack", "inner");
          }
          out.inner = inner.id;
        }
        return out;
      },
      SECTION_SIZES
    );
    // Each victim filed under its read's label (Sprint 42 closing act,
    // lens 3 F1): by its id alone, another read's or another attack's
    // error on the same section named it, and a column shown again
    // passed.
    for (const [k, id] of Object.entries(v)) (victims[k] = victims[k] || []).push(label + " #" + id);
  };
  const partAttacks = async (page, label, off) => {
    // The S41 closing act, gate lens, finding 4: at 393 px a part of a
    // section's body drawn at 60 % by `transform`, another by `zoom`, and
    // a third given an `::after` of 7 px; finding 1: a section capped at
    // 400 px with its overflow hidden, a table's box cut to 60 % of its
    // width by its parent, and its last row moved 5000 px down out of its
    // tile.
    // Each in a section of its own, the kind with fewest victims first.
    // The key an entry leaves out goes first, so it has a section.
    const order = ["narrowed", "capped", "moved", "scaled", "zoomed", "tiny"]
      .sort((a, b) => (victims[a] || []).length - (victims[b] || []).length)
      .sort((a, b) => (b === off) - (a === off));
    const own = await attackStyle(
      page,
      attackRules(SECTION_OWN_393, off),
      ({ order, sizes }) => {
        const out = {};
        const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")].filter(
          (t) => sizes.includes(t.dataset.size) && t.getClientRects().length > 0
        );
        // A part with words drawn in it (not a screen reader's 1 px box).
        const drawnWords = (e) => {
          const walker = document.createTreeWalker(e, NodeFilter.SHOW_TEXT);
          for (let n = walker.nextNode(); n; n = walker.nextNode()) {
            if (!n.textContent.trim()) continue;
            const range = document.createRange();
            range.selectNodeContents(n);
            let hidden = false;
            for (let a = n.parentElement; a && a !== e.parentElement; a = a.parentElement) {
              const q = a.getBoundingClientRect();
              if (getComputedStyle(a).overflow !== "visible" && (q.width <= 1 || q.height <= 1)) hidden = true;
            }
            if (!hidden && [...range.getClientRects()].some((q) => q.width >= 4 && q.height >= 4)) return true;
          }
          return false;
        };
        const body = (e) => e.getClientRects().length > 0 && !e.closest(".widget__head, .widget__foot, [data-role='widget-menu'], details.metric-tooltip") && drawnWords(e);
        const part = (t) => [...t.querySelectorAll("ul, ol, dl, p")].find(body) || [...t.querySelectorAll("table")].find(body);
        const pick = {
          scaled: part,
          zoomed: part,
          tiny: part,
          capped: (t) => (t.getBoundingClientRect().height > 480 ? t : null),
          narrowed: (t) => {
            const table = [...t.querySelectorAll("table")].find((e) => e.parentElement !== t && [...e.querySelectorAll("tbody > tr")].some(body));
            return table ? table.parentElement : null;
          },
          moved: (t) => [...t.querySelectorAll("tbody > tr, li")].filter(body).pop()
        };
        for (const kind of order) {
          for (const t of tiles) {
            if (Object.values(out).includes(t.id)) continue;
            const e = pick[kind](t);
            if (!e) continue;
            e.setAttribute("data-walk-attack", kind);
            out[kind] = t.id;
            break;
          }
        }
        return out;
      },
      { order, sizes: SECTION_SIZES }
    );
    for (const [k, id] of Object.entries(own)) (victims[k] = victims[k] || []).push(label + " #" + id);
  };
  const result = await sectionWalk(browser, starters, { hook, widths });
  return { victims, errors: result.errors, measured: result.measured };
}
// --- S41 N1 end ---

// --- S41 F3 begin ---
// A widget's full size (Sprint 41 F2 and F3; ADR-0062's amendment of
// 2026-12-13, the addition of 2026-12-15, point 6; board
// ux-design-2026-12-13-sprint41/04 A), mode "full": every item on the five
// starters that offers „Vergrößern“ is opened at its full size
// (`?full=<key>`, the addresses its „Vergrößern“ links to). A full form
// that is a size's content (an L, an XL, an M: a kind with no section) is
// arranged as that size is in the one-column class: at 1200 px, and on
// the narrower grids at 834 and 694 px, it shows the same slots, figures and rows
// as at 393 px, nothing of it is cut (no
// part's box leaves a box that clips it, the tile included, and the tile
// holds no more than its height) and a plot is drawn at the full size's
// height (35 % of the tile's width, at least the narrow rule's 56 %, 160
// to 280 px, at most 480 px). In the page's Inter and in DejaVu Sans.
//
// The gate holds every full size (Sprint 41 F5; plan Lane F; board 04 A):
// each one, a section's too, at 393, 690, 694, 834 and 1200 px, with every
// disclosure of its body opened: the same slots, figures, rows and cells
// per table column as at 393 px; nothing leaves its tile, is cut or
// scrolls sideways, and the page does not; a stacked plot's table under
// it, both across its figure (the section's rule, `stackRules`); in the
// narrow classes every text 12 px or more; every target a thumb presses
// 44 px each way at 393 px, and the tile's own (its head, „Verkleinern“ included, and its
// foot) at 690 px; „Vergrößern“ on the starters 44 px each way at 393 and
// 690 px; no head's word broken. The walk says how many full sizes it
// opened. Mode "full_attack" is its own check.
const FULL_WIDTHS = [
  { width: 393, height: 852 },
  { width: 690, height: 900 },
  EDGE,
  { width: 834, height: 1112 },
  { width: 1200, height: 900 }
];
// The narrow classes, where „Vergrößern“ is a 44 px target.
const FULL_NARROW = [FULL_WIDTHS[0], FULL_WIDTHS[1]];

// The addresses of every full size the starters offer, as their
// „Vergrößern“ (the icon, or ⋯'s first entry where the icon yields) links
// to them.
// to them; and, in the narrow classes, each „Vergrößern“ icon's size
// (Sprint 41 F5): {found, errors, opens}.
async function fullSizes(page, starters) {
  const found = [];
  const errors = [];
  let opens = 0;
  for (const path of starters) {
    await resize(page, FULL_WIDTHS[FULL_WIDTHS.length - 1]);
    await open(page, path);
    const hrefs = await page.evaluate(() =>
      [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget :is([data-role='widget-full'][data-full-action='open'], [data-role='menu-full'])")].map((a) => a.getAttribute("href"))
    );
    for (const href of hrefs) {
      const key = new URL(href, base).searchParams.get("full");
      if (key && !found.some((f) => f.path === path && f.key === key)) found.push({ path, key });
    }
    for (const size of FULL_NARROW) {
      await resize(page, size);
      for (const q of await page.evaluate(() =>
        [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget [data-role='widget-full'][data-full-action='open']")]
          .filter((a) => a.getClientRects().length > 0)
          .map((a) => {
            const r = a.getBoundingClientRect();
            return { id: a.id, width: Math.round(r.width * 10) / 10, height: Math.round(r.height * 10) / 10 };
          })
      )) {
        opens += 1;
        if (q.width < TAP - 0.5 || q.height < TAP - 0.5) errors.push(path + " " + size.width + " x " + size.height + ": #" + q.id + " („Vergrößern“) is a target of " + q.width + " x " + q.height + ", under " + TAP + " px");
      }
    }
  }
  return { found, errors, opens };
}

const fullName = (t) => "#" + t.id + " (" + t.kind + " " + t.size + ", full)";

// What is cut, a tile higher than its content, the plot's height of a
// sized full form, and (Sprint 41 F5) the section's rules in the class
// `cls` ("one column", "two units" or "grid"): nothing outside the tile,
// nothing scrolling sideways (but `SCROLLER`), no broken head word, the text
// floor, the targets.
function fullRules(m, at, cls) {
  const errors = [];
  if (m.tiles.length !== 1) errors.push(at + ": the full size draws " + m.tiles.length + " widgets, not one");
  if (m.scrollWidth > m.vw + 0.5) errors.push(at + ": the page scrolls sideways (" + m.scrollWidth + " > " + m.vw + ")");
  for (const t of m.tiles) {
    const mine = (message) => errors.push(at + ": " + fullName(t) + " " + message);
    if (t.cutCount > 0) mine("cuts " + t.cutCount + " part(s): " + t.cut.join("; "));
    if (t.scrollHeight > t.clientHeight + 1) mine("holds " + t.scrollHeight + " px in " + t.clientHeight + " px");
    if (t.blank > 1) mine("is " + t.blank + " px higher than its content");
    if (SIZED.includes(t.size)) {
      for (const q of t.plots) {
        if (Math.abs(q.height - q.want) > 2) mine("draws its plot " + q.height + " px high, the full size's rule " + q.want);
      }
    }
    if (t.scrolls.length > 0) mine("scrolls sideways inside its tile: " + t.scrolls.slice(0, 2).join("; "));
    if (t.broken.length > 0) mine("breaks a head's word: " + t.broken.slice(0, 2).join("; "));
    if (t.outsideCount > 0) mine("has " + t.outsideCount + " part(s) outside its tile: " + t.outside.join("; "));
    if ((t.ellipsed || []).length > 0) mine("cuts a text with an ellipsis: " + t.ellipsed.slice(0, 3).join("; "));
    // The floor and the targets are the narrow classes' (ADR-0062 §6),
    // as the sections' walk asks them; the grid sets a table's head in
    // its desk type.
    if (cls === "grid") continue;
    for (const s of t.small.slice(0, 3)) mine("holds a text under " + FLOOR + " px, " + s);
    for (const q of t.taps) {
      if (cls === "two units" && !q.own) continue;
      if (q.width < TAP - 0.5 || q.height < TAP - 0.5) mine("has a target under " + TAP + " px, " + q.width + " x " + q.height + ": " + JSON.stringify(q.text) + " (" + q.path + ")");
    }
  }
  return errors;
}

// Every full size at the widths, in both fonts. Answers {errors,
// measured}.
// `only` (the attack): the full sizes opened, each with the widths it is read at.
async function fullWalk(browser, starters, { hook = null, only = null } = {}) {
  const errors = [];
  const sigs = {};
  const measured = { opened: 0, sized: 0, plots: 0, stacks: 0, reads: 0, taps: 0, closes: 0 };
  const form = hook ? null : rowForm(args.row_victims);
  const ctx = await browser.newContext({ viewport: FULL_WIDTHS[0], hasTouch: true, isMobile: true });
  const page = await ctx.newPage();
  const { found: sizes, errors: opens, opens: openCount } = await fullSizes(page, starters);
  errors.push(...opens);
  measured.offered = sizes.length;
  measured.opens = openCount;
  const opened = async (page, { path, key }) => {
    await open(page, path + (path.includes("?") ? "&" : "?") + "full=" + encodeURIComponent(key));
    if (form) await form.focus(page, path + " full=" + key, key);
  };
  // At the desk each is opened for its focus alone, in a window beside.
  const atDesk = async () => {
    const desk = await browser.newContext({ viewport: FULL_WIDTHS[FULL_WIDTHS.length - 1] });
    const wide = await desk.newPage();
    for (const full of sizes) await opened(wide, full);
    await leave(desk);
  };
  const onPhone = async () => {
    for (const { path, key } of sizes.filter(({ key }) => !only || only[key])) {
      const where = path + " full=" + key;
      await resize(page, FULL_WIDTHS[0]);
      await opened(page, { path, key });
      measured.opened += 1;
      let sized = false;
      for (const size of FULL_WIDTHS.filter(({ width }) => !only || only[key].includes(width))) {
        await resize(page, size);
        await openSectionDetails(page, { full: true });
        if (hook) await hook(page, size.width, where);
        if (form) await form.read(page, where, size);
        const cls = size.width < 600 ? "one column" : size.width < EDGE.width ? "two units" : "grid";
        await eachFont(page, async (font) => {
          const m = await measureSections(page, { off: true, full: true });
          const at = where + " " + size.width + " x " + size.height + " (" + font.name + ")";
          sized = m.tiles.some((t) => SIZED.includes(t.size));
          errors.push(...fullRules(m, at, cls));
          const stacks = await stackRules(page, at, { full: true });
          errors.push(...stacks.errors);
          measured.stacks += stacks.measured;
          const arranged = await arrangeRules(page, at, { full: true });
          errors.push(...arranged.errors);
          measured.arranged = (measured.arranged || 0) + arranged.measured;
          fileSections(sigs, where, font.name, size.width, m);
          measured.reads += m.tiles.length;
          measured.seen = (measured.seen || 0) + m.tiles.reduce((n, t) => n + t.seen, 0);
          if (sized) measured.plots += m.tiles.reduce((n, t) => n + t.plots.length, 0);
          if (cls !== "grid") {
            measured.taps += m.tiles.reduce((n, t) => n + t.taps.length, 0);
            measured.closes += m.tiles.reduce((n, t) => n + t.taps.filter((q) => /widget-full-close-/.test(q.path)).length, 0);
          }
        });
        if (hook) await unattack(page);
      }
      if (sized) measured.sized += 1;
      // „Wertentwicklung“ at each level of the value series, which a click opens.
      for (const level of form && key === "performance" ? [2, 3] : []) {
        const tile = "[data-role='dashboard-grid'] > .dashboard-widget[data-full='true']";
        // The ⋯ menu stays open over a choice made in it, and over the switch.
        await page.evaluate(() => document.querySelectorAll("details.widget__menu[open]").forEach((menu) => (menu.open = false)));
        for (const button of [
          "[data-role='chart-series'] button[phx-value-mode='value']",
          ".widget__menu > summary",
          "[data-role='performance-level'] button:nth-of-type(" + level + ")"
        ]) {
          await page.click(tile + " " + button);
          const state = await settle(page);
          check(state.connected && state.settled, where + " did not settle after " + button);
        }
        for (const size of [FULL_WIDTHS[FULL_WIDTHS.length - 1], FULL_WIDTHS[0]]) {
          await resize(page, size);
          await openSectionDetails(page, { full: true });
          await form.read(page, where + " level " + level, size);
        }
      }
    }
  };
  await Promise.all([onPhone(), ...(form ? [atDesk()] : [])]);
  await leave(ctx);
  if (form) measured.rows = form.answers();
  // Held against the one column's read: the full size at every width shows
  // what it shows at 393 px.
  const content = compareFull(sigs);
  errors.push(...content.errors);
  if (measured.opened === 0) errors.push("full: the walk opened no full size");
  if (measured.sized === 0) errors.push("full: the walk opened no sized full form");
  measured.compared = content.compared;
  measured.cells = content.cells;
  return { errors, measured };
}

// The walk's own check for the full size: at 1200 px one sized full form
// drawn no higher than 200 px, its overflow hidden, „Gesamtwert“'s plot
// drawn 100 px high, and „Tops und Flops“ on a row 60rem high; (Sprint 41
// F5) at 1200 px a stacked plot's table set beside it, and at 690 px a
// figure dropped from the first full size that prints one; each must be
// named.
const FULL_VICTIMS = {
  total_value: [393, 690, 834, 1200],
  snapshots: [393, 690],
  dips: [393, 690, 834, 1200],
  bitcoin_cycle: [393, 834],
  movers: [393, 834, 1200],
  allocation_drift: [393, 834, 1200],
  data_quality: [393, 1200],
  due: [393, 1200],
  sale_review: [393, 1200],
  performance: [393, 1200]
};
async function fullAttack(browser, starters) {
  const victims = {};
  const hook = async (page, width, where) => {
    // Sprint 44 W2: the one scroller a full size may hold, at 393 px out of
    // the keyboard's reach, at 1200 px wider than its region and not to be
    // scrolled, and at 690 px higher than it and not to be scrolled down.
    const scroller = {
      393: ["unreached", "[data-walk-attack='unreached'] > table { min-width: 900px !important; }"],
      690: ["sealed", "[data-walk-attack='sealed'] { max-height: 200px !important; overflow-y: hidden !important; }"],
      1200: ["locked", "[data-walk-attack='locked'] { overflow-x: hidden !important; } [data-walk-attack='locked'] > table { min-width: 1800px !important; }"]
    }[width];
    if (scroller) {
      const [key, css] = scroller;
      const id = await attackStyle(
        page,
        css,
        (key) => {
          const region = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-full='true'] [data-role='dips-scroll']");
          if (!region) return null;
          region.setAttribute("data-walk-attack", key);
          if (key === "unreached") region.removeAttribute("tabindex");
          return region.closest(".dashboard-widget").id;
        },
        key
      );
      if (id) (victims[key] = victims[key] || []).push(where + " #" + id);
    }
    // The S41 closing act, gate lens, finding 3: text no reader sees —
    // at 690 px „Snapshots“' companions transparent, at 834 px the
    // comparison's rows after the first at 2 % opacity, at 1200 px
    // „Datenqualität“'s findings after the second stacked on one place.
    // The S41 closing act, gate lens, finding 4: at 393 px „Gesamtwert“'s
    // companions drawn at 60 % by `transform`.
    if (width === 393 && !victims.scaled) {
      const scaled = await attackStyle(page, "[data-walk-attack='scaled'] { transform: scale(0.6) !important; transform-origin: 0 0 !important; }", () => {
        const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-full='true'][data-widget-kind='total_value']");
        const part = tile && tile.querySelector("[data-slot='companions'] .figure-grid");
        if (!part) return null;
        part.setAttribute("data-walk-attack", "scaled");
        return tile.id;
      });
      if (scaled) victims.scaled = [where + " #" + scaled];
    }
    // The S41 closing act, gate lens, finding 2: at 834 px „Tops und
    // Flops“' halves side by side, „Bitcoin-Zyklus“' parts beside its
    // picture, „Gesamtwert“'s parts in two columns, and „Allokation und
    // Drift“'s note beside its rows.
    if (width === 834) {
      const arranged = await attackStyle(
        page,
        [
          "[data-walk-attack='halves'] { display: grid !important; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr) !important; }",
          "[data-walk-attack='bands'] { display: grid !important; grid-template-columns: 16rem minmax(0, 1fr) !important; }",
          "[data-walk-attack='columns'] { display: grid !important; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr) !important; }",
          "[data-walk-attack='noted'] { display: grid !important; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr) !important; align-items: start !important; }"
        ].join("\n"),
        () => {
          const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-full='true']");
          if (!tile) return {};
          const mark = (key, e) => {
            if (!e) return {};
            e.setAttribute("data-walk-attack", key);
            return { [key]: tile.id };
          };
          switch (tile.dataset.widgetKind) {
            case "movers":
              return [...tile.querySelectorAll(".movers-halves")].reduce((out, e) => ({ ...out, ...mark("halves", e) }), {});
            case "bitcoin_cycle":
              return mark("bands", tile.querySelector(".cycle-parts"));
            case "total_value":
              return mark("columns", tile);
            case "allocation_drift":
              return mark("noted", tile.querySelector(":scope > .widget__wide"));
            default:
              return {};
          }
        }
      );
      for (const [k, id] of Object.entries(arranged)) (victims[k] = victims[k] || []).push(where + " #" + id);
    }
    // The S41 closing act, gate lens, finding 1: at 1200 px
    // „Verkaufsrückblick“ clipped to its left 70 % (`clip-path`), and
    // „Fällig“'s list cut to 20 px by its paint's containment.
    if (width === 1200) {
      const cut = await attackStyle(
        page,
        "[data-walk-attack='clipped'] { clip-path: inset(0 30% 0 0) !important; } [data-walk-attack='contained'] { display: block !important; max-height: 20px !important; contain: paint !important; overflow: visible !important; }",
        () => {
          const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-full='true']");
          if (!tile) return {};
          if (tile.dataset.widgetKind === "sale_review") {
            tile.setAttribute("data-walk-attack", "clipped");
            return { clipped: tile.id };
          }
          const list = tile.dataset.widgetKind === "due" && tile.querySelector(".widget-due");
          if (list) {
            list.setAttribute("data-walk-attack", "contained");
            return { contained: tile.id };
          }
          return {};
        }
      );
      for (const [k, id] of Object.entries(cut)) (victims[k] = victims[k] || []).push(where + " #" + id);
    }
    const unseen = { 690: ["snapshots", "transparent"], 834: ["dips", "faint"], 1200: ["data_quality", "stacked"] }[width];
    if (unseen) {
      const [kind, key] = unseen;
      await attackStyle(page, UNSEEN[key]);
      const id = await page.evaluate(
        ({ kind, key }) => {
          const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-full='true'][data-widget-kind='" + kind + "']");
          if (!tile) return null;
          const els =
            key === "transparent"
              ? [...tile.querySelectorAll("[data-slot='companions'] .figure-grid")]
              : key === "faint"
                ? [...tile.querySelectorAll(".dips-table tbody > tr")].slice(1)
                : [...tile.querySelectorAll(".widget-findings--full > li")].slice(2);
          if (els.length === 0) return null;
          els.forEach((e) => e.setAttribute("data-walk-attack", key));
          if (key === "stacked") els[0].parentElement.setAttribute("data-walk-stack", "");
          return tile.id;
        },
        { kind, key }
      );
      if (id) (victims[key] = victims[key] || []).push(where + " #" + id);
    }
    if (width === 690 && !victims.figure) {
      const dropped = await attackStyle(page, "[data-walk-attack='figure'] { display: none !important; }", () => {
        const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-full='true']");
        if (!tile) return null;
        const FIGURE = /\d,\d/;
        const leaf = [...tile.querySelectorAll("span, strong, td, dd, b")].find(
          (e) => e.children.length === 0 && FIGURE.test(e.textContent) && e.getClientRects().length > 0 && !e.closest(".widget__head, .visually-hidden, svg, .chart-plot, .chart-frame, .chart-axis")
        );
        if (!leaf) return null;
        leaf.setAttribute("data-walk-attack", "figure");
        return tile.id;
      });
      if (dropped) victims.figure = [where + " #" + dropped];
      return;
    }
    if (width !== 1200) return;
    // The S41 closing act, UAT finding F-4: at 1200 px a name of
    // „Datenqualität“'s first finding shortened with an ellipsis.
    const ellipsed = await attackStyle(page, "[data-walk-attack='ellipsis'] { display: block !important; max-width: 3em !important; overflow: hidden !important; white-space: nowrap !important; text-overflow: ellipsis !important; }", () => {
      const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-full='true'][data-widget-kind='data_quality']");
      const item = tile && tile.querySelector(".widget-findings--full > li");
      if (!item) return null;
      item.setAttribute("data-walk-attack", "ellipsis");
      return tile.id;
    });
    if (ellipsed) (victims.ellipsis = victims.ellipsis || []).push(where + " #" + ellipsed);
    const beside = await attackStyle(page, "[data-walk-attack='beside'] { grid-template-columns: minmax(0, 1fr) 20rem !important; }", () => {
      const body = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-full='true'] .stack-figure__body");
      if (!body) return null;
      body.setAttribute("data-walk-attack", "beside");
      return body.closest(".dashboard-widget").id;
    });
    if (beside) (victims.beside = victims.beside || []).push(where + " #" + beside);
    const v = await attackStyle(
      page,
      "[data-walk-attack='cut'] { max-height: 200px !important; overflow: hidden !important; } [data-walk-attack='plot'] { height: 100px !important; } [data-walk-attack='blank'] { --dashboard-rows: [unit] 60rem [unit] !important; }",
      () => {
        const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-full='true']");
        if (!tile) return {};
        const plot = tile.querySelector(".chart-plot");
        if (tile.dataset.widgetKind === "total_value" && plot) {
          plot.setAttribute("data-walk-attack", "plot");
          return { plot: tile.id };
        }
        if (tile.dataset.widgetKind === "allocation_drift") {
          tile.setAttribute("data-walk-attack", "cut");
          return { cut: tile.id };
        }
        if (tile.dataset.widgetKind === "movers") {
          tile.parentElement.setAttribute("data-walk-attack", "blank");
          return { blank: tile.id };
        }
        return {};
      }
    );
    for (const [k, id] of Object.entries(v)) (victims[k] = victims[k] || []).push(where + " #" + id);
  };
  const result = await fullWalk(browser, starters, { hook, only: FULL_VICTIMS });
  return { victims, errors: result.errors, measured: result.measured };
}

// The full size's read at each width against the one column's (393 px).
function compareFull(sigs) {
  const errors = [];
  let compared = 0;
  const phone = FULL_WIDTHS[0].width;
  let cells = 0;
  for (const [where, tiles] of Object.entries(sigs)) {
    for (const [id, fonts] of Object.entries(tiles)) {
      for (const [font, widths] of Object.entries(fonts)) {
        const first = widths[phone];
        const missing = FULL_WIDTHS.filter((s) => !widths[s.width]).map((s) => s.width);
        if (missing.length > 0) errors.push(where + " (" + font + "): #" + id + " is not drawn at " + missing.join(", ") + " px");
        if (!first) continue;
        cells += first.cellCount;
        for (const { width } of FULL_WIDTHS) {
          const read = widths[width];
          if (width === phone || !read) continue;
          const at = where + " " + width + " px (" + font + "): #" + id + " (" + first.kind + " " + first.size + ", full)";
          const then = phone + " px";
          if (read.slots.join(" ") !== first.slots.join(" ")) errors.push(at + " shows the slots [" + read.slots.join(", ") + "], at " + then + " [" + first.slots.join(", ") + "]");
          if (read.figures.join(" ") !== first.figures.join(" ")) errors.push(at + " shows the figures " + JSON.stringify(read.figures.slice(0, 8)) + ", at " + then + " " + JSON.stringify(first.figures.slice(0, 8)));
          if (read.rows !== first.rows) errors.push(at + " shows " + read.rows + " rows, at " + then + " " + first.rows);
          if (read.cells !== first.cells) errors.push(at + " shows the cells per column [" + read.cells + "], at " + then + " [" + first.cells + "]");
        }
      }
      compared += 1;
    }
  }
  return { errors, compared, cells };
}
// --- S41 F3 end ---

(async () => {
  const browser = await launchChromium();
  try {
    if (mode === "full_attack") {
      const caught = await fullAttack(browser, SECTIONS);
      process.stdout.write(JSON.stringify({ ok: true, caught }) + "\n");
    } else if (mode === "full") {
      const { errors, measured } = await fullWalk(browser, SECTIONS);
      process.stdout.write(JSON.stringify(errors.length > 0 ? { ok: false, error: errors.join("\n"), measured } : { ok: true, measured }) + "\n");
    } else if (mode === "sections") {
      const { errors, measured } = await sectionWalk(browser, SECTIONS);
      process.stdout.write(JSON.stringify(errors.length > 0 ? { ok: false, error: errors.join("\n"), measured } : { ok: true, measured }) + "\n");
    } else if (mode === "sections_attack") {
      // The attacks read only the widths they are drawn at.
      const widths = args.section_widths ? SECTION_WIDTHS.filter((s) => args.section_widths.includes(s.width)) : null;
      const caught = await sectionAttack(browser, SECTIONS, widths);
      process.stdout.write(JSON.stringify({ ok: true, caught }) + "\n");
    } else if (mode === "attack") {
      const caught = await attack(browser);
      process.stdout.write(JSON.stringify({ ok: true, caught }) + "\n");
    } else {
      const { errors, measured } = await walk(browser);
      if (errors.length > 0) {
        process.stdout.write(JSON.stringify({ ok: false, error: errors.join("\n"), measured }) + "\n");
      } else {
        process.stdout.write(JSON.stringify({ ok: true, measured }) + "\n");
      }
    }
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.stack) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
