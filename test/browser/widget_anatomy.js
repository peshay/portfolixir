// The widget anatomy in a real browser (Sprint 32 L1; board
// ux-design-2026-11-25-sprint32/07 ② and 10 D; DESIGN.md → "The widget
// anatomy and the one surface"), driven by
// test/browser/widget_anatomy_test.exs, which boots the endpoint, seeds the
// review seed and stores dashboards that together hold every kind in every
// grid size it takes, and passes its base URL and the dashboards' ids.
//
// At 1200 px (the wide grid), 834 px (an upright tablet or an unfolded
// phone: the grid too since 2026-12-02, its dashboard wider than 660 px)
// and 393 px (a phone held upright, the compact forms), in the page's own
// Inter and in DejaVu Sans (fonts.js), every widget is measured for the
// anatomy's three rules (board 07 ②, 1, 2 and 6). Each dashboard is opened
// once, in a window of its own, narrow, and the window widened:
//
// - its head: in the wide grid at the desk's width (a grid 900 px wide or
//   more) one line — the title, its ⓘ, the period mark, the widget's
//   switch and ⋯ share the title's line, the title one line; on a
//   narrower grid (834 px) and in the compact forms (393 px) the title
//   never cut, the rest following under it where the line does not hold
//   it, as board 07's phone draws it; in every class no word of a title
//   broken across two lines („Gesamt|wert“, 2026-12-02);
// - no figure clipped: a headline figure or a list row's figure is never
//   cut sideways — it is as wide as its text, and inside the widget's
//   frame and every box between them;
// - its headline figure at its kind's size (HEADLINES), in the wide grid at
//   the desk's width: three sizes, never a size of a kind's own;
// - no warning box: a widget carries a warning as one line (the anatomy's
//   warning line, or a data note drawn as a line: its glyph, word and
//   colour), never a data note framed or filled as a box.
//
// And the one surface (board 10 D, D-14), in every class: the grid one
// frame (1 px border, radius 16 px), each widget without a card border, a
// corner radius or a shadow but the hairline it draws round itself, its
// content 16 px from it above and below and 18 px at its sides; in the wide
// grid two neighbours 1 px apart (the hairline), never a gap. The headline
// figures at the three sizes of their class of width, and the bar under
// comparable figures drawn wherever its row is. The edit mode (at 1200 px):
// each widget's handle, × and size switch inside its own cell, its dashed
// outline too.
//
// The attack checks the check: on the first dashboard, at 393 and at 1200 px,
// it breaks each rule once, asks the rules and puts the page back. It draws a
// head's title over several lines in the wide grid and cut in the compact forms,
// another head's period mark on a line of its own (wide), a fourth
// title too long for its tile and a list's body cut through a row (wide), a row's figure 400 px wide inside a 40 px box, a framed and filled
// data note into a widget, a card border on one widget, a kind's headline at
// 31 px and a 12 px gap in the grid (wide), and the handle above its cell; a
// widget without its hairline and with less room inside, a headline figure at
// 31 px, a bar and a bar's fill hidden; each must be named.
//
// Prints one JSON object on stdout: {"errors": [...], "measured": {...},
// "caught": {...}}: what breaks a rule, how much was measured at each width,
// and what the rules named under the attack at each width.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { resize, undone } = require("./walk");

const { base_url: base, ids } = JSON.parse(process.argv[2]);
// With WIDGET_ANATOMY_SHOTS naming a directory, a walk also saves each
// width's page, light and dark, and the edit mode at 1200 px.
const shots = process.env.WIDGET_ANATOMY_SHOTS || null;
const path = require("path");
const DESK = { width: 1200, height: 900 };
const TABLET = { width: 834, height: 1112 };
const PHONE = { width: 393, height: 852 };

// The size in px of the headline figure each kind draws at each size: at S
// 28, or 24 where a total or a date needs the room; from M up 34 where the
// figure stands over a picture or companions. A tile that draws a headline
// and has no row here is named, and a row whose tile draws none.
const HEADLINES = {
  "data_quality S": 28,
  "off_target S": 28,
  "performance S": 28,
  "movers S": 28,
  "snapshots S": 28,
  "concentration S": 28,
  "total_value S": 24,
  "due S": 24,
  "cash_accounts S": 24,
  "data_quality M": 28,
  "off_target M": 28,
  "total_value M": 24,
  "due M": 24,
  "snapshots M": 34,
  "key_figures M": 34,
  "total_value L": 34,
  "performance L": 34,
  "bitcoin_cycle L": 34,
  "contribution L": 34,
  "bitcoin_cycle XL": 34,
  "bitcoin_cycle row": 34
};

// Every widget's anatomy, measured on the page as it stands.
function measure(page) {
  return page.evaluate(() => {
    const shown = (el) => {
      if (!el) return false;
      const s = getComputedStyle(el);
      return s.display !== "none" && s.visibility !== "hidden" && el.getClientRects().length > 0;
    };
    const rect = (el) => el.getBoundingClientRect();
    // Hidden from sight on purpose, kept for a screen reader: an element
    // inside `.visually-hidden` or a box clipped to nothing (`clip:
    // rect(0, 0, 0, 0)`), as a section's table head is in its row form
    // (Sprint 41 closing act, group N finding 1). Not drawn, so neither
    // cut nor running past the widget.
    const unseen = (el) => {
      for (let a = el; a && a !== grid; a = a.parentElement) {
        if (a.classList && a.classList.contains("visually-hidden")) return true;
        const clip = getComputedStyle(a).clip;
        if (clip && clip !== "auto" && /rect\(0(px)?,? 0(px)?,? 0(px)?,? 0(px)?\)/.test(clip)) return true;
      }
      return false;
    };
    const grid = document.querySelector("#dashboard-grid");
    const gs = getComputedStyle(grid);
    const widgets = Array.from(grid.querySelectorAll(":scope > .dashboard-widget"));

    return {
      grid: {
        radius: gs.borderTopLeftRadius,
        border: gs.borderTopWidth + " " + gs.borderTopStyle,
        color: gs.borderTopColor,
        gap: gs.columnGap,
        width: grid.getBoundingClientRect().width,
        editing: grid.dataset.editing === "true"
      },
      widgets: widgets.map((w) => {
        const name = w.dataset.widgetKind + " " + w.dataset.size;
        const ws = getComputedStyle(w);
        const frame = rect(w);
        const head = w.querySelector(":scope > .widget__head");
        const title = head && head.querySelector("h2");
        // The head's parts that share the title's line: the switch only
        // where the wide form is drawn (the compact forms set it under the
        // head, board 07's phone).
        const wide = shown(w.querySelector(":scope > .widget__wide"));
        const parts = head
          ? Array.from(
              head.querySelectorAll(
                // Sprint 41 F2: „Vergrößern“ shares the line before ⋯.
                "[data-role='section-info'] > summary, [data-role='widget-period'], [data-role='widget-full'], .widget__menu > summary" +
                  (wide ? ", [data-anatomy='switch']" : "")
              )
            ).filter(shown)
          : [];
        const t = title && rect(title);
        const lineHeight = title ? parseFloat(getComputedStyle(title).lineHeight) || 0 : 0;
        // The wide grid at the desk's width holds the head on one line; a
        // narrower grid and the compact forms keep the title whole and let
        // the rest follow under it. The grid is the dashboard's 12 columns
        // (its own width decides, 2026-12-02), not the window's width.
        const wideGrid = getComputedStyle(grid).gridTemplateColumns.split(" ").length === 12;
        const roomy = wideGrid && grid.getBoundingClientRect().width >= 900;
        // A title's word on two lines (2026-12-02: „Gesamt|wert“). A word may
        // part at the soft hyphen its catalogue entry sets, and nowhere else
        // (Sprint 46 P4: „Verrechnungs-|konten“, one word wider than an S).
        const brokenWords = [];
        if (title) {
          const walker = document.createTreeWalker(title, NodeFilter.SHOW_TEXT);
          for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            const re = /[^\s\u00AD]+/g;
            let match;
            while ((match = re.exec(node.data))) {
              // Letter by letter: the hyphen drawn at a joint counts to the
              // letter after it, as a first box on the line above.
              const tops = new Set(
                [...match[0]].map((_, letter) => {
                  const range = document.createRange();
                  range.setStart(node, match.index + letter);
                  range.setEnd(node, match.index + letter + 1);
                  const boxes = range.getClientRects();
                  return boxes.length ? Math.round(boxes[boxes.length - 1].top) : null;
                })
              );
              tops.delete(null);
              if (tops.size > 1) brokenWords.push(match[0]);
            }
          }
        }
        // Such a word fills an S's line, so its ⓘ stands on the next.
        const oneJoined = title && /^[^\s\u00AD]+\u00AD\S+$/.test(title.textContent.trim());
        const offLine = t && roomy
          ? parts
              .filter((p) => !(oneJoined && p.closest("[data-role='section-info']")))
              .filter((p) => {
                const r = rect(p);
                const mid = (r.top + r.bottom) / 2;
                return mid < t.top - 1 || mid > t.bottom + 1;
              })
              .map((p) => p.dataset.role || p.dataset.anatomy || p.parentElement.className)
          : [];

        // A figure is cut where it is wider than its box, or where its
        // right or left edge passes the frame or a box between them that
        // cuts what overflows.
        // A table's figure cell is a figure too (the S32 closing act: the
        // walk missed „≈ zum Soll“ cut by the drift table's 437 px in a
        // 425 px body, and a crash window's lowest return behind its name's
        // ellipsis): a cell of figures (`td.num`) and a
        // figure inside a cell; a table that scrolls sideways keeps its
        // cells reachable, so only a box that clips cuts one.
        const figures = Array.from(
          w.querySelectorAll(".widget-figure__value, .widget-row__figure, td.num, td .num")
        ).filter(shown);
        const cut = [];
        for (const f of figures) {
          const r = rect(f);
          const cell = !f.matches(".widget-figure__value, .widget-row__figure");
          if (f.scrollWidth > f.clientWidth + 1) {
            cut.push(f.textContent.replace(/\s+/g, " ").trim() + " is " + f.scrollWidth + " px wide in " + f.clientWidth);
            continue;
          }
          for (let box = f.parentElement; box && box !== w.parentElement; box = box.parentElement) {
            const bs = getComputedStyle(box);
            if (box !== w && bs.overflowX === "visible") continue;
            if (cell && box !== w && (bs.overflowX === "auto" || bs.overflowX === "scroll")) break;
            const b = rect(box);
            if (r.right > b.right + 1 || r.left < b.left - 1) {
              cut.push(
                f.textContent.replace(/\s+/g, " ").trim() + " passes the edge of " + (box === w ? "its frame" : box.className || box.tagName)
              );
              break;
            }
          }
        }

        // A warning box: a data note drawn with a frame or a fill. Inside
        // a widget the note is a line (its glyph, word and colour), never
        // a box.
        const boxes = Array.from(w.querySelectorAll(".data-note, .data-note-group"))
          .filter(shown)
          .filter((n) => {
            const ns = getComputedStyle(n);
            const framed = ["Top", "Right", "Bottom", "Left"].some(
              (side) => parseFloat(ns["border" + side + "Width"]) > 0 && ns["border" + side + "Style"] !== "none"
            );
            const filled = ns.backgroundColor !== "rgba(0, 0, 0, 0)" && ns.backgroundColor !== "transparent";
            return framed || filled;
          })
          .map((n) => n.className);

        // A card inside the widget (the S32 closing act; board 10 D „Eine
        // Fläche“, board 07 ② 3 "no card inside the card, no colour
        // strip"): a part of the body that casts a shadow, carries a
        // colour strip (a ::before laid over its edge with a gradient) or
        // is framed on all four sides and filled or rounded. Controls,
        // badges, tracks, a table's cells (the pinned column's seam is an
        // inset shadow) and charts are not cards.
        const cards = [];
        for (const el of w.querySelectorAll("*")) {
          if (
            el.closest(
              ".widget__head, .widget__edit, .widget__sizes, .widget__note, button, a, input, select, textarea, summary, label, svg, td, th, .segmented-control, .badge, .drift-bar, .widget-bar, .risk-hhi__track, .key-figures__bar"
            ) ||
            !shown(el)
          ) {
            continue;
          }
          const r = rect(el);
          if (r.width < 60 || r.height < 24) continue;
          const cs = getComputedStyle(el);
          const before = getComputedStyle(el, "::before");
          const strip =
            before.content !== "none" &&
            before.content !== "normal" &&
            before.position === "absolute" &&
            before.backgroundImage !== "none";
          const framed = ["Top", "Right", "Bottom", "Left"].every(
            (side) => parseFloat(cs["border" + side + "Width"]) > 0 && cs["border" + side + "Style"] !== "none"
          );
          const filled = cs.backgroundColor !== "rgba(0, 0, 0, 0)" && cs.backgroundColor !== "transparent";
          const rounded = parseFloat(cs.borderTopLeftRadius) > 0;
          const why = cs.boxShadow !== "none" ? "a shadow" : strip ? "a colour strip" : framed && (filled || rounded) ? "a frame" : null;
          if (why) cards.push((el.className || el.tagName) + " with " + why);
        }

        // The headline figure's size (`HEADLINES`), 0 where the tile draws none.
        const headline = Array.from(w.querySelectorAll("[data-slot='figure'] .widget-figure__value")).find(shown);
        const headlineSize = headline ? parseFloat(getComputedStyle(headline).fontSize) : 0;

        // The figures of a card the tabs share (`.stat`) are set in the
        // anatomy's sizes inside a widget: 34, 28 or 24 px, 30 or 22 in a
        // compact form, at the figure's weight.
        const offSizes = [];
        for (const f of w.querySelectorAll(".stat strong")) {
          if (!shown(f) || f.classList.contains("stat-empty")) continue;
          const fs = getComputedStyle(f);
          const px = parseFloat(fs.fontSize);
          if (![34, 30, 28, 24, 22].includes(px) || parseInt(fs.fontWeight, 10) < 750) {
            offSizes.push(f.textContent.replace(/\s+/g, " ").trim() + " at " + px + " px/" + fs.fontWeight);
          }
        }

        // The headline figures (`Widget.figure/1`), each with its size's
        // name; and the bars under comparable figures (`Widget.bar/1`) whose
        // row is drawn, a bar without a figure left out: the track with its
        // height, and in it the fill as wide as its share of it.
        const headlines = Array.from(w.querySelectorAll(".widget-figure__value"))
          .filter(shown)
          .map((f) => ({
            text: f.textContent.replace(/\s+/g, " ").trim(),
            size: (/widget-figure--(\w+)/.exec(f.closest(".widget-figure").className) || [])[1],
            px: parseFloat(getComputedStyle(f).fontSize)
          }));
        const bars = Array.from(w.querySelectorAll(".widget-bar:not(.is-none)"))
          .filter((bar) => shown(bar.closest(".widget-row, tr, li") || bar.parentElement))
          .map((bar) => {
            const seen = (el, width) =>
              el.checkVisibility({ opacityProperty: true, visibilityProperty: true }) &&
              rect(el).height >= 4 &&
              rect(el).width >= width &&
              !/^(transparent|rgba\(.*, 0\))$/.test(getComputedStyle(el).backgroundColor);
            const fill = bar.querySelector(".widget-bar__fill");
            const row = bar.closest(".widget-row, tr, li");
            return {
              seen: seen(bar, 8) && (!fill || seen(fill, (0.9 * rect(bar).width * parseFloat(fill.style.width)) / 100)),
              row: row ? row.textContent.replace(/\s+/g, " ").trim().slice(0, 40) : ""
            };
          });

        // A chart's SVG in a widget (the S32 closing act: the cycle chart's
        // labels stood at 10.4 units, 9 CSS px, in „Krypto Lover“'s XL):
        // every text it draws at 12 CSS px or more, its size in the
        // viewBox's units times the units' CSS pixels. Any SVG, not the
        // cycle chart's alone: Sprint 38 K5 drew the cycle with the shared
        // plot, whose labels are HTML, and the check then measured nothing
        // (the closing act). In a „Zeile“ item only the language's own
        // plots, as the chart-language walk measures it: a row item's
        // other charts are the page sections' (the TTWROR lines, the
        // snapshot chart, 9 px), which Sprint 39 rebuilds (#1366).
        const smallText = [];
        const svgs =
          w.dataset.size === "row"
            ? [...w.querySelectorAll("[data-chart]")].flatMap((c) => [
                ...(c.matches("svg[viewBox]") ? [c] : []),
                ...c.querySelectorAll("svg[viewBox]")
              ])
            : [...w.querySelectorAll("svg[viewBox]")];
        for (const svg of svgs) {
          if (!shown(svg) || !svg.viewBox || !svg.viewBox.baseVal || !svg.viewBox.baseVal.width) continue;
          const px = rect(svg).width / svg.viewBox.baseVal.width;
          for (const t of svg.querySelectorAll("text, tspan")) {
            if (!shown(t) || !t.textContent.trim()) continue;
            const size = parseFloat(getComputedStyle(t).fontSize) * px;
            if (size < 11.95) smallText.push(t.textContent.replace(/\s+/g, " ").trim().slice(0, 30) + " at " + size.toFixed(1) + " px");
          }
        }

        // A table's head whole (the S32 closing act's coverage pass:
        // „BENCH…“ and „RECO…“ over a table of crash windows; board 09
        // draws them whole): a head cell's words wider than the cell are
        // named, whether the cell cuts them with an ellipsis or not.
        const headCut = [];
        for (const th of w.querySelectorAll("thead th")) {
          if (shown(th) && !unseen(th) && th.textContent.trim() && th.scrollWidth > th.clientWidth + 1) {
            headCut.push(th.textContent.replace(/\s+/g, " ").trim().slice(0, 30));
          }
        }

        // The S32 closing act's UAT (findings 3, 4, 6), in the compact
        // and medium classes: a warning line's sentence at the line's
        // whole width, not wrapped in a narrow column beside its link
        // (finding 3); no text under 12 px, HTML or a chart's SVG drawn to
        // its CSS pixels (finding 4); no table running past its widget
        // unless a box scrolls it (finding 6).
        const narrowWarning = [];
        const tinyText = [];
        const tableOver = [];
        if (!wideGrid) {
          for (const line of w.querySelectorAll(".widget-warning")) {
            const text = line.querySelector(".widget-warning__text");
            if (!shown(line) || !text || !shown(text)) continue;
            const lh = parseFloat(getComputedStyle(text).lineHeight) || 16;
            if (rect(text).height > lh * 1.5 && rect(text).width < rect(line).width * 0.8) {
              narrowWarning.push(text.textContent.replace(/\s+/g, " ").trim().slice(0, 30));
            }
          }
          const walker = document.createTreeWalker(w, NodeFilter.SHOW_TEXT);
          for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            if (!node.textContent.trim()) continue;
            const el = node.parentElement;
            if (!el || !shown(el) || el.closest(".visually-hidden, .widget__head .section-info, [hidden]")) continue;
            const r = el.getBoundingClientRect();
            if (r.width < 2 || r.height < 2) continue;
            let size = parseFloat(getComputedStyle(el).fontSize);
            const svg = el.closest("svg");
            if (svg) {
              const vb = svg.viewBox && svg.viewBox.baseVal;
              if (vb && vb.width) size = size * (rect(svg).width / vb.width);
            }
            if (size < 11.95) {
              const cls = typeof el.className === "string" ? el.className : el.getAttribute("class") || "";
              tinyText.push(
                node.textContent.replace(/\s+/g, " ").trim().slice(0, 24) + " at " + size.toFixed(1) + " px (" +
                  el.tagName.toLowerCase() + (cls ? "." + cls.trim().split(/\s+/).join(".") : "") +
                  (el.parentElement ? " in " + el.parentElement.tagName.toLowerCase() + "." + (typeof el.parentElement.className === "string" ? el.parentElement.className.trim().split(/\s+/).join(".") : "") : "") +
                  ")"
              );
            }
          }
          const frame = rect(w);
          for (const cell of w.querySelectorAll("th, td")) {
            if (!shown(cell) || unseen(cell)) continue;
            let scrolled = false;
            for (let box = cell.parentElement; box && box !== w; box = box.parentElement) {
              const ox = getComputedStyle(box).overflowX;
              if (ox === "auto" || ox === "scroll") {
                scrolled = true;
                break;
              }
            }
            if (!scrolled && rect(cell).right > frame.right + 1) {
              tableOver.push(cell.textContent.replace(/\s+/g, " ").trim().slice(0, 24));
              break;
            }
          }
          // A list of values against a line of their own, the Risk page's
          // tables of old, fits its widget and never scrolls sideways
          // (finding 6).
          for (const box of w.querySelectorAll(".measured")) {
            if (shown(box) && box.scrollWidth > box.clientWidth + 1) {
              tableOver.push(box.className + " scrolls by " + (box.scrollWidth - box.clientWidth) + " px");
            }
          }
        }

        // „Datenqualität“'s catalogue count, "(im Katalog 27)", wraps with
        // its finding and never inside itself (board
        // ux-design-2026-11-12-sprint29/04 ④): at 1200 px it stands at a
        // line's end in both fonts.
        const splitCounts = [];
        for (const count of w.querySelectorAll(".dq-catalog")) {
          if (!shown(count)) continue;
          const range = document.createRange();
          range.selectNodeContents(count);
          const middles = [...range.getClientRects()].filter((r) => r.width > 0.5).map((r) => (r.top + r.bottom) / 2);
          if (Math.max(...middles) - Math.min(...middles) > 8) splitCounts.push(count.textContent.trim());
        }

        // The footer whole or wrapped, never cut, in the compact forms
        // (the S32 closing act: „Ans…“ and „Nicht i…“ at 393 px).
        const footCut = [];
        if (!wideGrid) {
          for (const el of w.querySelectorAll(":scope > .widget__foot > span, :scope > .widget__foot .widget-warning__text")) {
            if (shown(el) && el.scrollWidth > el.clientWidth + 1) {
              footCut.push(el.textContent.replace(/\s+/g, " ").trim().slice(0, 40));
            }
          }
        }

        const edit = (sel) => {
          const el = w.querySelector(sel);
          return shown(el) ? rect(el).toJSON() : null;
        };

        // A fixed tile shows what fits (Sprint 32 E4, L3): a row the tile
        // cuts — part of it drawn, part of it under the edge of the box
        // that clips it — is named; a row wholly past the edge is not
        // drawn and not named.
        const rowsCut = [];
        if (wideGrid && !w.classList.contains("widget--row")) {
          const rows = w.querySelectorAll(
            ".widget__wide tr, .widget__wide li, .widget__wide .widget-row, .widget__wide .attention-item, .widget__foot > *"
          );
          for (const row of rows) {
            // A row inside a closed „+n weitere“ is not drawn, though this
            // Chromium gives it a box (`content-visibility` of a closed
            // details): it is not cut. Days with two or more dates behind
            // „Fällig“ S's disclosure named it (2026-12-02).
            if (!shown(row) || !row.checkVisibility()) continue;
            const r = rect(row);
            if (r.height < 2) continue;
            let edge = null;
            for (let box = row.parentElement; box && box !== w.parentElement; box = box.parentElement) {
              if (getComputedStyle(box).overflowY !== "visible") {
                const b = rect(box);
                edge = edge === null ? b.bottom : Math.min(edge, b.bottom);
              }
            }
            if (edge !== null && r.top < edge - 1 && r.bottom > edge + 1) {
              rowsCut.push((row.textContent || "").replace(/\s+/g, " ").trim().slice(0, 40) || row.tagName);
            }
          }
        }

        return {
          name,
          kind: w.dataset.widgetKind,
          size: w.dataset.size,
          frame: frame.toJSON(),
          titleLines: t && lineHeight ? Math.round(t.height / lineHeight) : null,
          // The wide head cuts a title too long for its tile with an
          // ellipsis, as board 07 ② draws it; the compact forms never.
          // Board 07 ② draws a too-long title cut with an ellipsis, but no
          // kind's title is cut on its own tile: a title too long for its
          // S is the kind's to shorten (L2), so every class is checked.
          titleCut: title ? title.scrollWidth - title.clientWidth : 0,
          rowsCut,
          wideGrid,
          roomy,
          brokenWords,
          offLine,
          cut,
          boxes,
          cards,
          offSizes,
          headlineSize,
          headlines,
          bars,
          padding: [ws.paddingTop, ws.paddingRight, ws.paddingBottom, ws.paddingLeft].join(" "),
          footCut,
          splitCounts,
          smallText,
          headCut,
          narrowWarning,
          tinyText,
          tableOver,
          border: ws.borderTopWidth,
          radius: ws.borderTopLeftRadius,
          shadow: ws.boxShadow,
          outline: ws.outlineStyle,
          handle: edit("[data-role='edit-handle']"),
          remove: edit("[data-role='edit-remove']"),
          sizes: edit(".widget__sizes")
        };
      })
    };
  });
}

const inside = (part, f) =>
  part.left >= f.left - 0.5 && part.right <= f.right + 0.5 && part.top >= f.top - 0.5 && part.bottom <= f.bottom + 0.5;

// A headline figure's size in each class of width: the wide grid, the grid
// between 660 and 900 px, where an S takes the secondary size, and the
// narrow form, whose „Zeile“ keeps the wide one's.
function figureSize(size, w) {
  const wide = { s: 28, m: 34, secondary: 24 };
  if (w.wideGrid) return !w.roomy && size === "s" && w.size === "S" ? wide.secondary : wide[size];
  return w.size === "row" ? wide[size] : { s: 28, m: 30, secondary: 22 }[size];
}

function check(tag, viewport, m, errors) {
  if (m.widgets.length === 0) return errors.push(tag + ": no widget on the grid");
  if (m.grid.radius !== "16px") errors.push(tag + ": the surface's corner is " + m.grid.radius + ", not 16px");
  if (m.grid.border !== "1px solid") errors.push(tag + ": the surface's frame is " + m.grid.border + ", not 1px solid");
  if (m.grid.gap !== "1px") errors.push(tag + ": the widgets stand " + m.grid.gap + " apart, not 1px");

  for (const w of m.widgets) {
    if (w.roomy && w.titleLines !== 1) errors.push(tag + ": " + w.name + "'s title wraps over " + w.titleLines + " lines");
    for (const word of w.brokenWords) errors.push(tag + ": " + w.name + "'s title breaks the word " + word);
    if (w.titleCut > 1) errors.push(tag + ": " + w.name + "'s title is cut by " + w.titleCut + " px");
    for (const row of w.rowsCut) errors.push(tag + ": " + w.name + "'s tile cuts a row: " + row);
    if (w.offLine.length > 0) errors.push(tag + ": " + w.name + "'s head wraps: " + w.offLine.join(", ") + " off the title's line");
    for (const c of w.cut) errors.push(tag + ": " + w.name + " clips a figure: " + c);
    if (w.boxes.length > 0) errors.push(tag + ": " + w.name + " carries a warning box (" + w.boxes[0] + ")");
    for (const c of w.cards) errors.push(tag + ": " + w.name + " carries a card: " + c);
    if (w.roomy && w.headlineSize !== (HEADLINES[w.name] || 0)) {
      errors.push(tag + ": " + w.name + " sets its headline at " + w.headlineSize + " px, not " + (HEADLINES[w.name] || 0));
    }
    for (const s of w.offSizes) errors.push(tag + ": " + w.name + " sets a figure off the anatomy's sizes: " + s);
    for (const f of w.footCut) errors.push(tag + ": " + w.name + "'s footer is cut: " + f);
    for (const c of w.splitCounts) errors.push(tag + ": " + w.name + " breaks a count across two lines: " + c);
    for (const n of w.narrowWarning) errors.push(tag + ": " + w.name + " wraps its warning in a narrow column: " + n);
    for (const t of w.tinyText) errors.push(tag + ": " + w.name + " draws text under 12 px: " + t);
    for (const c of w.tableOver) errors.push(tag + ": " + w.name + "'s table runs past the widget: " + c);
    for (const h of w.headCut) errors.push(tag + ": " + w.name + " cuts a table head: " + h);
    for (const t of w.smallText) errors.push(tag + ": " + w.name + " draws chart text under 12 px: " + t);
    for (const f of w.headlines) {
      const wanted = figureSize(f.size, w);
      if (f.px !== wanted) errors.push(tag + ": " + w.name + " sets its " + f.size + " figure at " + f.px + " px, not " + wanted + ": " + f.text);
    }
    for (const bar of w.bars) if (!bar.seen) errors.push(tag + ": " + w.name + " hides the bar under a figure: " + bar.row);
    if (w.padding !== "16px 18px 16px 18px") errors.push(tag + ": " + w.name + "'s content stands " + w.padding + " from its edge");
    if (w.border !== "0px") errors.push(tag + ": " + w.name + " draws a card border of " + w.border);
    if (w.radius !== "0px") errors.push(tag + ": " + w.name + " rounds its own corner, " + w.radius);
    if (w.shadow === "none") errors.push(tag + ": " + w.name + " draws no hairline");
    else if (w.shadow !== m.grid.color + " 0px 0px 0px 1px") errors.push(tag + ": " + w.name + " casts a shadow, " + w.shadow);
    if (m.grid.editing) {
      if (w.outline !== "dashed") errors.push(tag + ": " + w.name + " has no dashed outline in the edit mode");
      for (const [part, box] of [["handle", w.handle], ["×", w.remove], ["size switch", w.sizes]]) {
        if (box && !inside(box, w.frame)) errors.push(tag + ": " + w.name + "'s " + part + " stands outside its cell");
      }
    }
  }

  // The compact class: every widget the grid's full width, an S too (the
  // owner's word of 2026-12-02; two S side by side were squeezed).
  if (viewport.width < 600) {
    for (const a of m.widgets) {
      if (a.frame.width < m.grid.width - 4) errors.push(tag + ": " + a.name + " is not the full width (" + Math.round(a.frame.width) + " of " + Math.round(m.grid.width) + " px)");
    }
  }

  // The hairline: in the wide grid two widgets side by side or one under
  // the other stand 1 px apart, never more.
  if (viewport.width >= 1000) {
    for (const a of m.widgets) {
      for (const b of m.widgets) {
        if (a === b) continue;
        const overlapY = Math.min(a.frame.bottom, b.frame.bottom) - Math.max(a.frame.top, b.frame.top);
        const overlapX = Math.min(a.frame.right, b.frame.right) - Math.max(a.frame.left, b.frame.left);
        const gapX = b.frame.left - a.frame.right;
        const gapY = b.frame.top - a.frame.bottom;
        if (overlapY > 2 && gapX > 1.5 && gapX < 40) {
          errors.push(tag + ": " + a.name + " and " + b.name + " stand " + gapX.toFixed(1) + " px apart, not the hairline");
        }
        if (overlapX > 2 && gapY > 1.5 && gapY < 40) {
          errors.push(tag + ": " + a.name + " and " + b.name + " stand " + gapY.toFixed(1) + " px apart, not the hairline");
        }
      }
    }
  }
}

// The attack: each rule broken once on the walked page.
function breakEach(page, viewport) {
  return page.evaluate((wide) => {
    const widgets = Array.from(document.querySelectorAll("#dashboard-grid > .dashboard-widget"));
    const first = widgets[0];
    const second = widgets[1];
    const title = first.querySelector(".widget__head h2");
    title.textContent = "Ein Titel aus vielen Worten";
    title.style.width = "6ch";
    title.style.minWidth = "6ch";
    // The wide grid: over several lines; the compact forms: cut.
    title.style.whiteSpace = wide ? "normal" : "nowrap";
    title.style.overflow = "hidden";
    // The third widget's period mark set on a line of its own.
    const head = widgets[2].querySelector(".widget__head > .section-title");
    const mark = head.querySelector("[data-role='widget-period']");
    head.style.flexWrap = "wrap";
    mark.style.flexBasis = "100%";
    const figure = document.createElement("span");
    figure.className = "widget-row__figure num";
    figure.textContent = "1.234.567.890.123.456.789.012.345.678,90 EUR";
    figure.style.display = "block";
    figure.style.width = "40px";
    figure.style.overflow = "hidden";
    second.appendChild(figure);
    const note = document.createElement("div");
    note.className = "data-note data-note--attention";
    note.textContent = "ACHTUNG";
    note.style.border = "1px solid currentColor";
    note.style.background = "var(--color-warning-soft)";
    second.appendChild(note);
    // A table's figure cut by its cell (the S32 closing act), wider than
    // any widget, so a stylesheet that widens the table cannot hide it.
    const table = document.createElement("table");
    table.style.display = "table";
    table.style.tableLayout = "fixed";
    table.style.width = "60px";
    table.innerHTML =
      "<thead><tr><th style='width: 40px; overflow: hidden; white-space: nowrap; text-overflow: ellipsis'>Benchmark und noch mehr</th></tr></thead>" +
      "<tbody><tr><td style='width: 40px; overflow: hidden; white-space: nowrap'><span class='num'>Zelle −98,76 % · 1.234.567.890.123.456.789,01 EUR · 9.876.543.210,98 EUR</span></td></tr></tbody>";
    second.appendChild(table);
    // A card inside the widget, its figure off the anatomy's sizes.
    const card = document.createElement("article");
    card.className = "stat";
    card.style.cssText =
      "display: block; padding: 18px; border: 1px solid #ccc; border-radius: 12px; box-shadow: 0 2px 8px rgba(0, 0, 0, 0.2)";
    card.innerHTML = "<span>Karte</span> <strong style='font-size: 31px; font-weight: 700'>+1,0 %</strong>";
    second.appendChild(card);
    // A footer cut with an ellipsis (the compact forms, at 393 px).
    const foot = document.createElement("footer");
    foot.className = "widget__foot";
    foot.innerHTML =
      "<span style='display: block; flex: none; width: 50px; overflow: hidden; white-space: nowrap; text-overflow: ellipsis'>Ansicht Alles · ein langer Fuß</span>";
    second.appendChild(foot);
    // A chart in a widget whose label is drawn at 9 CSS px: a 960-unit
    // viewBox drawn 480 px wide, its text 18 units.
    const chart = document.createElement("div");
    // The compact classes (the S32 closing act's UAT, findings 3, 4, 6):
    // a warning wrapped in a 60 px column, an 11 px line, a table wider
    // than the widget; and an S at half the width (2026-12-02).
    if (!wide) {
      const warning = document.createElement("p");
      warning.className = "widget-warning";
      warning.innerHTML =
        "<span class='widget-warning__text' style='display: block; flex: none; width: 60px; white-space: normal'>Nicht in der Summe: drei Konten</span>";
      second.appendChild(warning);
      const tiny = document.createElement("span");
      tiny.textContent = "Elf Pixel";
      tiny.style.fontSize = "11px";
      second.appendChild(tiny);
      const over = document.createElement("table");
      over.style.cssText = "display: table; width: 900px";
      over.innerHTML = "<tbody><tr><td>Breite Tabelle</td></tr></tbody>";
      second.appendChild(over);
      const fit = document.createElement("div");
      fit.className = "measured";
      fit.style.cssText = "overflow-x: auto; width: 100px";
      fit.innerHTML =
        "<table style='display: table; width: 600px'><tbody><tr><td>Passt nicht</td></tr></tbody></table>";
      second.appendChild(fit);
      const small = widgets.filter((x) => x.dataset.size === "S").pop();
      if (small) small.style.width = "50%";
    }
    chart.innerHTML =
      "<svg viewBox='0 0 960 320' style='display: block; width: 480px; height: 160px'><text x='10' y='40' style='font-size: 18px'>Top-Band 4.500 USD</text></svg>";
    second.appendChild(chart);
    second.style.border = "1px solid red";
    // The third widget without its hairline and with less room inside, a
    // headline figure at 31 px, the first bar hidden and the last one's fill.
    widgets[2].style.boxShadow = "none";
    widgets[2].style.padding = "8px";
    const headline = document.createElement("div");
    headline.className = "widget-figure widget-figure--s";
    headline.innerHTML = "<span class='widget-figure__value num' style='font-size: 31px'>31,00 EUR</span>";
    widgets[2].appendChild(headline);
    document.querySelector("#dashboard-grid .widget-bar:not(.is-none)").style.display = "none";
    const lastFill = Array.from(document.querySelectorAll("#dashboard-grid .widget-row .widget-bar__fill")).filter((el) => el.checkVisibility()).pop();
    lastFill.style.opacity = "0";
    lastFill.closest(".widget-row").prepend("Balken ohne Füllung ");
    if (wide) {
      document.querySelector("#dashboard-grid").style.gap = "12px";
      // A fourth widget's title too long for its tile (it wraps), a
      // list's wide form cut mid-row.
      const cutTitle = widgets[3].querySelector(".widget__head h2");
      cutTitle.textContent = "Ein Titel, der in keine Kachel passt, auch nicht in die breiteste";
      // A word with a joint, broken beside it.
      const joined = widgets[4].querySelector(".widget__head h2");
      joined.textContent = "Ver\u00ADrechnungskonten";
      joined.style.cssText = "width: 6ch; min-width: 6ch; white-space: normal; overflow-wrap: anywhere";
      const listed = widgets.find((w) => w.querySelector(".widget__wide li"));
      const body = listed.querySelector(".widget__wide");
      const row = body.querySelector("li").getBoundingClientRect();
      body.style.flex = "none";
      body.style.height = row.top - body.getBoundingClientRect().top + row.height / 2 + "px";
      // The catalogue's counts free to break.
      for (const count of document.querySelectorAll(".dq-catalog")) count.style.whiteSpace = "normal";
      // A headline off its kind's size.
      document.querySelector("[data-slot='figure'] .widget-figure__value").style.fontSize = "31px";
    }
  }, viewport.width >= 1000);
}

// The page as it stands in both fonts: files what breaks a rule and answers
// how much was measured.
async function measured(page, viewport, errors) {
  const [counts] = await eachFont(page, async (font) => {
    const m = await measure(page);
    check(viewport.width + " px " + font.name, viewport, m, errors);
    return { widgets: m.widgets.length, bars: m.widgets.flatMap((w) => w.bars).length, headlines: m.widgets.flatMap((w) => w.headlines).length };
  });
  return counts;
}

async function shoot(page, id, viewport) {
  for (const theme of ["light", "dark"]) {
    await page.evaluate((t) => document.documentElement.setAttribute("data-theme", t), theme);
    await page.screenshot({ path: path.join(shots, "anatomy-" + id + "-" + viewport.width + "-" + theme + ".png"), fullPage: true });
  }
  await page.evaluate(() => document.documentElement.setAttribute("data-theme", "light"));
}

// The edit mode on the grid: the controls inside each cell.
async function edited(page, id, viewport, errors) {
  check(viewport.width + " px edit", viewport, await measure(page), errors);
  if (shots) await page.screenshot({ path: path.join(shots, "anatomy-" + id + "-" + viewport.width + "-edit.png"), fullPage: true });
}

// One dashboard at every width, its edit mode in the grid's; `attack` breaks
// the rules on it as well.
async function walk(browser, id, attack, answer) {
  const context = await browser.newContext({ viewport: PHONE, locale: "de-DE" });
  const page = await context.newPage();
  await visit(page, base + "/dashboards/" + id + "?locale=de");
  await settle(page);
  const counted = (answer.measured[id] = {});
  const broken = async (viewport, breaks) => {
    const caught = (answer.caught[viewport.width] ||= []);
    await undone(page, () => breaks(caught));
  };

  for (const viewport of [PHONE, TABLET, DESK]) {
    await resize(page, viewport);
    counted[viewport.width] = await measured(page, viewport, answer.errors);
    if (shots) await shoot(page, id, viewport);
    if (attack && viewport !== TABLET) {
      await broken(viewport, async (caught) => {
        await breakEach(page, viewport);
        await measured(page, viewport, caught);
      });
    }
  }

  await page.click("[data-role='edit-start']");
  await page.waitForSelector("[data-role='dashboard-grid'][data-editing='true'] [data-role='edit-handle']", {
    state: "attached",
    timeout: 10000
  });
  await settle(page);
  await edited(page, id, DESK, answer.errors);
  if (attack) {
    await broken(DESK, async (caught) => {
      await page.evaluate(() => {
        const handle = document.querySelector("[data-role='edit-handle']");
        handle.style.position = "absolute";
        handle.style.top = "-20px";
      });
      check(DESK.width + " px edit", DESK, await measure(page), caught);
    });
  }
  await resize(page, TABLET);
  await edited(page, id, TABLET, answer.errors);
  await leave(context);
}

(async () => {
  const browser = await launchChromium();
  const answer = { errors: [], measured: {}, caught: {} };
  try {
    await Promise.all(ids.map((id, i) => walk(browser, id, i === 0, answer)));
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
