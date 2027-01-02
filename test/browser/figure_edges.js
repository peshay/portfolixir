// Measures how every widget of a dashboard draws its figures (DESIGN.md,
// "Figures: one set of rules"; driven by figure_edges_test.exs, which seeds the
// review seed and passes dashboards that together hold every kind in every size).
// Each dashboard is opened once in German and drawn at three widths in Inter
// and in DejaVu Sans, as it loads and with its entries and disclosures open,
// then under a finger in the two windows of the folding phone; in English at one
// width. Of every tile it asks:
//
// - edges: the figures of one group end at one right edge (0.5 px). It finds the
//   groups itself: a column of a table (a row of one turned on its side, whose
//   rows stand beside each other), a part that the rows of a list repeat,
//   a cell that stands over others like it (there one left edge will do); and it
//   takes `data-figure-edge`, which groups what a component draws apart. It asks
//   again with every second figure a digit longer, so figures that happen to be
//   equally wide hide nothing. A heat map's stand in the middle of their cells.
// - level: a name and the figures beside it, in a row of a table or a list, stand
//   on one line (2 px): a figure's middle is that of the name's first line, of the
//   whole name as it is drawn or of the name with its note.
// - running: no two figures in one text with a „·“, a „/“ or a comma between.
// - outside: no text is cut but a name that ends in an ellipsis, nothing leaves
//   its tile, and nothing in it scrolls sideways.
// - names: an entry's name takes two lines at most, in the wider DejaVu Sans
//   three, unless it is opened; from an L on one that ends in an ellipsis still
//   shows 16 letters, in DejaVu Sans 12; one that shares its line with what tells it
//   from its twin is not asked for these.
// - rows: an L and an XL draw each row of a list whole, and none under their foot
//   without a word: what a list leaves out it counts.
// - height: beside the unfolded menu an L and an XL of the opened folding phone are
//   at most 1.3 times as high as without it, where an L is 415 px wide and not 341:
//   their neighbours are as high as they are.
// - minus: a figure below zero carries the minus (U+2212) and no hyphen.
// - drawn: the tile draws something under its head.
//
// A note's sentence (`.data-note`) may quote two figures, and
// `data-figures="words"` marks a text whose numbers are no values of the tile:
// what explains a scale, names with a coupon. It excuses no bare pair of figures.
//
// Prints {findings: [[tile, rule, where, what]], asked, seen, attacks, tried}:
// `attacks` names every rule that stayed silent when it was broken on the page,
// and `tried` how often each was broken.
"use strict";

const { launchChromium } = require("./launch");
const { eachFont } = require("./fonts");
const { leave, settle, visit } = require("./settle");
const { drawn, resize, touch, undone } = require("./walk");

const { base_url: base, ids, beside } = JSON.parse(process.argv[2]);
// A phone, a folding phone opened beside the unfolded menu and a desk: a
// dashboard of 348, 683 and 932 px.
const WINDOWS = [
  { width: 382, height: 844 },
  { width: 951, height: 900 },
  { width: 1200, height: 900 }
];
// The folding phone as it is held, closed and open, where a finger's targets of
// 44 px make the rows taller than a mouse's.
const HELD = [
  { width: 382, height: 580 },
  { width: 951, height: 537 }
];
const TALLER = 1.3;
// A desk's: from a dashboard of 900 px on a tile's height is fixed.
const DESKS = [
  { width: 1200, height: 900 },
  { width: 1470, height: 900 }
];
// The most lines a name takes, its rest in its tooltip or a tap away.
const LINES = { Inter: 2, "DejaVu Sans": 3 };
// The letters of a name by the font it is drawn in.
const LETTERS = { Inter: 16, "DejaVu Sans": 12 };

// What the rules name on the page as it stands, tile by tile; with `longer`,
// every second figure of a group is a digit longer first. Marks a figure of each
// kind of group that keeps its edge with `data-walk-kept`, for the attacks.
function look(page, { font = "Inter", longer = false, opened = false } = {}) {
  return page.evaluate(([least, longer, most, opened]) => {
    for (const el of document.querySelectorAll("[data-walk-kept]")) delete el.dataset.walkKept;
    const TOLERANCE = 0.5;
    const LEVEL = 2;
    const DIGITS = "(?:\\d{1,3}(?:[.,\u00a0\u202f’']\\d{3})+|\\d+)(?:[.,]\\d+)?";
    const UNIT = "(?:%|‰|Pp|pp|EUR|€|USD|\\$|CHF|BTC|x|×)(?![\\p{L}])";
    const SIGN = "[+\\-−±]";
    // A text that is one figure: a number with its sign and its unit, which may
    // be a word („14 Monate“). A year and a date are none.
    const FIGURE = new RegExp("^(?!(?:19|20)\\d\\d$)" + SIGN + "?\\s?" + DIGITS + "(?:\\s?(?:" + UNIT + "|[\\p{L}]{2,12}))?$", "u");
    // A figure within a text: with a sign, a unit, decimals or thousands. A bare
    // count, a year and a date's parts are none.
    const INSIDE = new RegExp(
      "(?<![\\d.,:\\-\\p{L}])(?:" + SIGN + "\\s?" + DIGITS + "|" + DIGITS + "\\s?" + UNIT + "|\\d{1,3}(?:[.,]\\d{3})+(?:[.,]\\d+)?(?![.,]?\\d)|\\d+[.,]\\d+(?![.,]?\\d))",
      "gu"
    );
    // A hyphen before a digit, and no range, no date and no part of a word.
    const HYPHEN = /(?<![\p{L}\d.,)])-\s?(?=\d)/u;
    const spread = (values) => Math.max(...values) - Math.min(...values);
    const named = (el) => el.tagName.toLowerCase() + (el.classList.length ? "." + el.classList[0] : "");
    const path = (el, root) => {
      const parts = [];
      for (let a = el; a && a !== root; a = a.parentElement) parts.unshift(named(a));
      return parts.join(">");
    };
    const place = (el, root) => path(el, root).split(">").slice(-2).join(">");
    const quote = (text) => "„" + (text.length > 70 ? text.slice(0, 69) + "…" : text) + "“";
    const around = (boxes) => ({
      left: Math.min(...boxes.map((box) => box.left)),
      right: Math.max(...boxes.map((box) => box.right)),
      top: Math.min(...boxes.map((box) => box.top)),
      bottom: Math.max(...boxes.map((box) => box.bottom))
    });

    const shown = (el) => el.checkVisibility({ opacityProperty: true, visibilityProperty: true });
    // For a screen reader alone.
    const unseen = (el, tile) => {
      for (let a = el; a && a !== tile.parentElement; a = a.parentElement) {
        const { clip, clipPath } = getComputedStyle(a);
        if (/rect\(0(px)?,? 0(px)?,? 0(px)?,? 0(px)?\)/.test(clip) || clipPath === "inset(50%)") return true;
      }
      return false;
    };
    // The boxes that cut what stands in an element, up to its tile.
    const cutters = (el, tile) => {
      const out = [];
      for (let a = el; a && a !== tile.parentElement; a = a.parentElement) {
        const style = getComputedStyle(a);
        if (style.overflowX !== "visible" && style.display !== "inline") out.push({ el: a, box: a.getBoundingClientRect(), style });
      }
      return out;
    };

    // Every text a tile draws: its words, its element, the box of its ink, and
    // `cut` where a box under the tile cuts its sides.
    const texts = (tile) => {
      const walker = document.createTreeWalker(tile, NodeFilter.SHOW_TEXT);
      const range = document.createRange();
      const all = [];
      while (walker.nextNode()) {
        const text = walker.currentNode.data.trim().replace(/[ \n\t]+/g, " ");
        const el = walker.currentNode.parentElement;
        if (!text || !shown(el) || unseen(el, tile)) continue;
        range.selectNodeContents(walker.currentNode);
        const rects = [...range.getClientRects()].filter((rect) => rect.width > 0);
        if (rects.length === 0) continue;
        const box = around(rects);
        const boxes = cutters(el, tile);
        // Above or below the box that cuts it, a text is not drawn: a row past a
        // tile's foot, a footer's part that had no room.
        if (boxes.some(({ box: by }) => Math.min(box.bottom, by.bottom) - Math.max(box.top, by.top) <= 1)) continue;
        const by = boxes.find((cutter) => cutter.el !== tile);
        const cut = by && (box.left < by.box.left - 1 || box.right > by.box.right + 1) ? by.style : null;
        // A name of two lines at most has its others under the box that ends it.
        const drawn = rects.filter((rect) => !by || rect.bottom <= by.box.bottom + 1);
        const first = around(drawn.filter((rect) => rect.top < rects[0].bottom - 1));
        Object.assign(box, { top: around(drawn).top, bottom: around(drawn).bottom });
        if (by) Object.assign(box, { left: Math.max(box.left, by.box.left), right: Math.min(box.right, by.box.right) });
        const figure = FIGURE.test(text) && !el.closest("button, select");
        const lines = new Set(drawn.map((rect) => Math.round(rect.bottom))).size;
        all.push({ text, el, node: walker.currentNode, box, first, lines, cut, svg: el.closest("svg") !== null, figure, inked: box.right > box.left });
      }
      return all;
    };

    // The letters of a name that are seen, and how many it has: on one line up to the
    // ellipsis, on more up to the last line its box holds.
    const letters = ({ node, el }) => {
      const slot = el.closest("[data-name-slot]");
      const by = slot.getBoundingClientRect();
      const style = getComputedStyle(slot);
      const range = document.createRange();
      const held = [];
      for (let at = 0; at < node.data.length; at += 1) {
        range.setStart(node, at);
        range.setEnd(node, at + 1);
        const box = range.getBoundingClientRect();
        if (box.width > 0 || held.length > 0) held.push(box);
      }
      const { length } = node.data.trim();
      if (held.slice(0, length).every((box) => box.right <= by.right + 1 && box.bottom <= by.bottom + 1)) return { seen: length, length };
      const end = by.right - (style.whiteSpace === "nowrap" ? 0.9 * parseFloat(style.fontSize) : -1);
      return { seen: held.findIndex((box) => box.right > end || box.bottom > by.bottom + 1), length };
    };

    // The runs of a part: its texts on one line until a gap of 8 px, each
    // „Wert 12 EUR“, „18,1“ or „18,1 / 20,0“. A run is asked about by the place
    // of its last figure.
    const runs = (leaves, root) => {
      const out = [];
      const level = (a, b) => Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 0.5 * Math.min(a.bottom - a.top, b.bottom - b.top);
      for (const leaf of [...leaves].sort((a, b) => a.box.left - b.box.left)) {
        const run = out.findLast((run) => run.some((other) => level(other.box, leaf.box)) && leaf.box.left - around(run.map((other) => other.box)).right < 8);
        if (run) run.push(leaf);
        else out.push([leaf]);
      }
      const nth = new Map();
      return out
        .filter((run) => run.some((leaf) => leaf.figure))
        .map((run) => {
          const last = run.findLast((leaf) => leaf.figure);
          const key = path(last.el, root);
          nth.set(key, (nth.get(key) || 0) + 1);
          return { key: key + "#" + nth.get(key), last, alone: run.length === 1, text: run.map((leaf) => leaf.text).join(" "), worded: !run[0].figure, ...around(run.map((leaf) => leaf.box)) };
        });
    };
    const gather = (groups, key, member) => groups.set(key, [...(groups.get(key) || []), member]);

    // The groups of a tile: each column of a table, each part that the rows of a
    // list repeat (side by side, each column of cells), and each
    // `data-figure-edge` a component sets.
    const groupsOf = (tile, leaves) => {
      const groups = [];
      const add = (what, stacked) => (members, key) => members.length > 1 && groups.push({ what: what + " " + key, stacked, members });
      for (const table of tile.querySelectorAll("table")) {
        const columns = new Map();
        const rows = [...table.querySelectorAll(":scope > :is(tbody, tfoot) > tr")];
        const [first, second] = rows.map((row) => row.cells[0].getBoundingClientRect());
        const turned = second !== undefined && second.left >= first.right - 1;
        for (const row of rows) {
          let column = 0;
          for (const cell of row.cells) {
            const { left, right } = cell.getBoundingClientRect();
            const shade = ![getComputedStyle(cell), getComputedStyle(cell.firstElementChild || cell)].every((style) => style.backgroundColor === "rgba(0, 0, 0, 0)" && style.backgroundImage === "none");
            for (const run of runs(leaves.filter((leaf) => cell.contains(leaf.el)), cell)) {
              const middle = Math.abs(run.left - left - (right - run.right)) <= 2;
              const place = turned ? "turned row " + (row.rowIndex + 1) : "column " + (column + 1) + (cell.colSpan > 1 ? " over " + cell.colSpan : "") + " " + run.key;
              gather(columns, place, { ...run, middle, shade });
            }
            column += cell.colSpan;
          }
        }
        // A heat map's figures stand in the middle of their cells, a shade behind
        // some of them.
        const cells = [...columns.values()].flat();
        const heat = cells.some(({ middle, shade }) => middle && shade);
        for (const [key, members] of columns) if (!heat || !members.every(({ middle }) => middle)) add(named(table), true)(members, key);
      }
      const loose = leaves.filter((leaf) => !leaf.el.closest("table"));
      for (const parent of [tile, ...tile.querySelectorAll("*")]) {
        if (parent.children.length < 2 || parent.closest("table, svg")) continue;
        for (const [kind, rows] of Map.groupBy([...parent.children].filter(shown), named)) {
          if (rows.length < 2) continue;
          const boxes = rows.map((row) => row.getBoundingClientRect());
          const beside = boxes.some((box, n) => n > 0 && box.top < boxes[n - 1].bottom - 1 && box.left >= boxes[n - 1].right - 1);
          const parts = new Map();
          rows.forEach((row, n) => {
            for (const run of runs(loose.filter((leaf) => row.contains(leaf.el)), row)) gather(parts, run.key + (beside ? " at " + Math.round(boxes[n].left - boxes[0].left) : ""), run);
          });
          parts.forEach(add(kind, !beside));
        }
      }
      const edges = new Map();
      for (const el of tile.querySelectorAll("[data-figure-edge]")) {
        const inside = leaves.filter((leaf) => el.contains(leaf.el));
        if (inside.length > 0) gather(edges, el.dataset.figureEdge, { text: inside.map((leaf) => leaf.text).join(" "), ...around(inside.map((leaf) => leaf.box)) });
      }
      edges.forEach(add("data-figure-edge", true));
      return groups;
    };

    // The rows of a tile with a name and figures beside it, each as the texts of
    // its name, the name first and its note after it, and the figures: a table's,
    // whose first cell has the name, and a list's.
    const rowsOf = (tile, leaves) => {
      const rows = [];
      const level = (a, b) => Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 0.5;
      const over = (a, b) => a.bottom <= b.top + 1 && a.left < b.right && b.left < a.right;
      const worded = (leaf) => /\p{L}{2}/u.test(leaf.text) && !leaf.figure;
      const add = (kind, name, figures) => figures.length > 0 && rows.push({ kind, name, figures });
      for (const row of tile.querySelectorAll("table > :is(tbody, tfoot) > tr")) {
        const [first, ...others] = [...row.cells].filter(shown).map((cell) => ({ cell, ...cell.getBoundingClientRect().toJSON() }));
        const inside = (cell) => leaves.filter((leaf) => cell.contains(leaf.el));
        const name = first ? inside(first.cell) : [];
        if (!name.some(worded) || name.some((leaf) => leaf.figure)) continue;
        // A figure under another one of its row stands beside no name.
        const beside = others.filter((cell) => level(cell, first) && !others.some((other) => over(other, cell)));
        add("column", name.slice(name.findIndex(worded)), beside.flatMap(({ cell }) => inside(cell).filter((leaf) => leaf.figure)));
      }
      const loose = leaves.filter((leaf) => !leaf.el.closest("table"));
      for (const parent of tile.querySelectorAll("*")) {
        if (parent.children.length < 2 || parent.closest("table, svg")) continue;
        for (const repeated of Map.groupBy([...parent.children].filter(shown), named).values()) {
          if (repeated.length < 2) continue;
          for (const row of repeated) {
            const inside = loose.filter((leaf) => row.contains(leaf.el));
            const name = inside.find(worded);
            if (!name) continue;
            const notes = inside.filter((leaf) => over(name.box, leaf.box) && leaf.box.left <= name.box.left + 1);
            add("list", [name, ...notes], inside.filter((leaf) => leaf.figure && leaf.box.left >= name.box.right - 1 && level(leaf.box, name.box)));
          }
        }
      }
      return rows;
    };

    const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")];
    if (longer) {
      for (const tile of tiles) {
        const second = groupsOf(tile, texts(tile).filter((leaf) => leaf.inked && !leaf.svg)).flatMap(({ members }) => members.filter((member, n) => n % 2 === 1 && member.last));
        for (const node of new Set(second.map((member) => member.last.node))) node.data = node.data.replace(/\d/, "$&8");
      }
    }
    return tiles.map((tile) => {
      const findings = { edges: [], level: [], names: [], rows: [], height: [], running: [], outside: [], minus: [], drawn: [] };
      const asked = { edges: 0, level: 0, names: 0, rows: 0, height: 0, running: 0, outside: 0, minus: 0, drawn: 1 };
      const all = texts(tile);
      const leaves = all.filter((leaf) => leaf.inked && !leaf.svg);
      const frame = tile.getBoundingClientRect();
      const head = tile.querySelector(":scope > .widget__head");

      if (!all.some((leaf) => leaf.inked && !head.contains(leaf.el))) findings.drawn.push("draws nothing under its head");

      // One right edge; for cells side by side the left one will do, and so it
      // does for a line that starts with its words („52W-Hoch 79,92“).
      for (const { what, stacked, members } of groupsOf(tile, leaves)) {
        asked.edges += members.length;
        if (spread(members.map((member) => member.right)) <= TOLERANCE) {
          const kind = what.startsWith("table") ? "column" : stacked ? "list" : "cell";
          if (members[1].alone) members[1].last.el.dataset.walkKept = kind;
          continue;
        }
        if ((!stacked || members.every((member) => member.worded)) && spread(members.map((member) => member.left)) <= TOLERANCE) continue;
        findings.edges.push(what + ": " + members.slice(0, 4).map((member) => quote(member.text) + " ends at " + (member.right - frame.left).toFixed(1)).join(", ") + (members.length > 4 ? ", …" : ""));
      }

      // A figure on its name's line: not above or below it.
      const middle = (box) => (box.top + box.bottom) / 2;
      for (const { kind, name, figures } of rowsOf(tile, leaves)) {
        const lines = [name[0].first, name[0].box, around(name.map((leaf) => leaf.box))].map(middle);
        for (const figure of figures) {
          asked.level += 1;
          const off = lines.map((line) => middle(figure.box) - line).sort((a, b) => Math.abs(a) - Math.abs(b))[0];
          if (Math.abs(off) <= LEVEL) figure.el.dataset.walkKept = (figure.el.dataset.walkKept || "") + " " + kind + "-level";
          else findings.level.push(quote(figure.text) + " stands " + Math.abs(off).toFixed(1) + " px " + (off > 0 ? "below" : "above") + " its name " + quote(name[0].text) + " in " + place(figure.el, tile));
        }
      }

      // Two figures in one text, or in one line of inline parts, with a „·“, a
      // „/“ or a comma between them.
      const lines = new Map();
      for (const leaf of leaves) {
        if (leaf.el.closest(".data-note")) continue;
        const words = leaf.text.replace(INSIDE, "").match(/\p{L}{2,}/gu) || [];
        if (words.length > 2 && leaf.el.closest("[data-figures='words']")) continue;
        gather(lines, leaf.el, { text: leaf.text, marks: /[·/,]/ });
        let block = leaf.el;
        while (/^inline$|contents/.test(getComputedStyle(block).display)) block = block.parentElement;
        if (block !== leaf.el) gather(lines, block, { text: leaf.text, marks: /[·,]/ });
      }
      for (const [el, parts] of lines) {
        asked.running += 1;
        const text = parts.map((part) => part.text).join(" ");
        const marks = parts.length > 1 ? /[·,]/ : parts[0].marks;
        const figures = [...text.matchAll(INSIDE)];
        const two = figures.some((figure, n) => n > 0 && marks.test(text.slice(figures[n - 1].index + figures[n - 1][0].length, figure.index)));
        if (two) findings.running.push(quote(text) + " in " + place(el, tile));
      }

      for (const leaf of leaves) {
        const slot = leaf.el.closest("[data-name-slot]");
        if (!slot || slot.closest("thead")) continue;
        // An opened entry and a name given whole say all of it.
        if (leaf.lines > most && !opened) findings.names.push(quote(leaf.text) + " stands on " + leaf.lines + " lines");
        if (/^[SM]$/.test(tile.dataset.size)) continue;
        if ([...slot.parentElement.children].some((other) => other !== slot && all.some(({ el }) => other.contains(el)))) continue;
        asked.names += 1;
        const { seen, length } = letters(leaf);
        if (seen < Math.min(length, least)) findings.names.push(quote(leaf.text) + " ends after " + seen + " letters");
        else if (length > 20) leaf.el.dataset.walkKept = (leaf.el.dataset.walkKept || "") + " named";
      }

      for (const row of /^X?L$/.test(tile.dataset.size) ? tile.querySelectorAll("tbody > tr, li") : []) {
        const box = row.getBoundingClientRect();
        const by = cutters(row.parentElement, tile).find((cutter) => cutter.el !== tile);
        if (!shown(row) || box.height === 0 || row.closest(".widget__head, details")) continue;
        asked.rows += 1;
        const under = by ? box.bottom - by.box.bottom : 0;
        if (under > 1) findings.rows.push(quote(row.textContent.trim().replace(/\s+/g, " ").slice(0, 30)) + " ends " + Math.round(under) + " px under the body");
        else if (by) row.dataset.walkKept = "row";
      }

      for (const leaf of all) {
        asked.outside += 1;
        if (/\d/.test(leaf.text)) asked.minus += 1;
        if (HYPHEN.test(leaf.text)) findings.minus.push(quote(leaf.text) + " has a hyphen for a minus in " + place(leaf.el, tile));
        const out = Math.max(frame.left - leaf.box.left, leaf.box.right - frame.right);
        if (leaf.inked && out > TOLERANCE) findings.outside.push(quote(leaf.text) + " leaves the tile by " + out.toFixed(1) + " px");
        if (!leaf.cut || /auto|scroll/.test(leaf.cut.overflowX)) continue;
        if (leaf.figure) findings.outside.push("the figure " + quote(leaf.text) + " is cut");
        else if (leaf.cut.textOverflow !== "ellipsis" && leaf.cut.webkitLineClamp === "none") findings.outside.push(quote(leaf.text) + " is cut");
      }
      for (const el of tile.querySelectorAll("*")) {
        if (el.closest("svg") !== null && el.tagName !== "svg") continue;
        if (!shown(el) || unseen(el, tile)) continue;
        const style = getComputedStyle(el);
        if (/auto|scroll/.test(style.overflowX) && el.scrollWidth > el.clientWidth + 1) findings.outside.push(place(el, tile) + " scrolls " + (el.scrollWidth - el.clientWidth) + " px sideways");
        if (el.textContent.trim() !== "" || cutters(el.parentElement, tile).some((cutter) => cutter.el !== tile)) continue;
        const box = el.getBoundingClientRect();
        if (box.width > 0 && (box.left < frame.left - TOLERANCE || box.right > frame.right + TOLERANCE)) findings.outside.push(place(el, tile) + " leaves the tile by " + Math.max(frame.left - box.left, box.right - frame.right).toFixed(1) + " px");
      }
      return { key: tile.dataset.widgetKind + " " + tile.dataset.size, findings, asked, height: frame.height };
    });
  }, [LETTERS[font], longer, LINES[font], opened]);
}

// What a tile holds behind a press: a list's entries and its disclosures, but
// not what its head, a tip and a menu say.
function openUp(page) {
  return page.evaluate(() => {
    for (const button of document.querySelectorAll(".entries__toggle")) button.setAttribute("aria-expanded", "true");
    for (const details of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget details")) {
      if (!details.closest(".widget__head, [data-role='section-info'], [data-role='widget-menu'], .metric-tooltip")) details.open = true;
    }
  });
}

// Each rule broken on the page: where (a figure that keeps its edge in a column,
// a list or a cell, or the body of its tile), the change, and the rule that must
// name its tile, or null where nothing may be named.
const ATTACKS = {
  "a column's figure 3 px off": ["column", "edges", (el) => (el.style.cssText += "; position: relative; left: -3px")],
  "a list's figure 3 px off": ["list", "edges", (el) => (el.style.cssText += "; position: relative; left: -3px")],
  "a cell's figure 3 px off both edges": ["cell", "edges", (el) => (el.style.cssText += "; position: relative; left: -3px")],
  "a figure 3 px over its name": ["column-level", "level", (el) => (el.style.cssText += "; position: relative; top: -3px")],
  "a list's figure 3 px under its name": ["list-level", "level", (el) => (el.style.cssText += "; position: relative; top: 3px")],
  "a figure 3 px off and hidden": ["column", null, (el) => (el.style.cssText += "; position: relative; left: -3px; visibility: hidden")],
  "a component's own group": ["column", "edges", (el) => {
    el.dataset.figureEdge = "own";
    el.closest(".dashboard-widget").querySelector(".widget__head h2").dataset.figureEdge = "own";
  }],
  "two figures with a dot": ["column", "running", (el) => (el.textContent = "12,4 % · 3,1 %")],
  "two figures with a slash": ["column", "running", (el) => (el.textContent = "−1.200 / 340,50")],
  "two figures in a comma phrase": ["column", "running", (el) => (el.textContent = "12,4 %, davon 3,1 %")],
  "two figures in parts of a line": ["column", "running", (el) => (el.innerHTML = "<b>12,4 %</b> · <b>3,1 %</b>")],
  "two figures called words": ["column", "running", (el) => {
    el.dataset.figures = "words";
    el.textContent = "12,4 % · 3,1 %";
  }],
  "two figures for a screen reader": ["column", null, (el) => el.insertAdjacentHTML("beforeend", "<span class='visually-hidden'>12,4 % · 3,1 %</span>")],
  "a name cut to a few letters": ["named", "names", (el) => (el.closest("[data-name-slot]").style.cssText += "; display: block; width: 60px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap")],
  "a name on four lines": ["named", "names", (el) => (el.closest("[data-name-slot]").style.cssText += "; display: block; width: 60px; white-space: normal; overflow: visible")],
  "a row under the foot": ["row", "rows", (el) => (el.style.cssText += "; position: relative; top: 1000px")],
  "a hyphen for a minus": ["column", "minus", (el) => (el.textContent = "-12,4")],
  "a hyphen for a minus in a sentence": ["column", "minus", (el) => (el.textContent = "von -12,4 an")],
  "a range with a hyphen": ["column", null, (el) => (el.textContent = "10-12")],
  "a figure out of its tile": ["column", "outside", (el) => (el.style.cssText += "; position: relative; left: 3000px")],
  "a figure that ends in an ellipsis": ["column", "outside", (el) => (el.innerHTML = "<span style='display:block; width:20px; overflow:hidden; text-overflow:ellipsis; white-space:nowrap'>1.234.567,89</span>")],
  "a list that scrolls sideways": ["column", "outside", (el) => (el.innerHTML = "<div style='width:30px; overflow-x:auto; white-space:nowrap'>ein langer Name</div>")],
  "a bar out of its tile": ["column", "outside", (el) => el.closest(".dashboard-widget").insertAdjacentHTML("beforeend", "<i style='display:block; width:40px; height:4px; transform:translateX(3000px)'></i>")],
  "a body hidden": ["column", "drawn", (el) => [...el.closest(".dashboard-widget").children].slice(1).forEach((part) => (part.style.visibility = "hidden"))],
  "a body without height": ["column", "drawn", (el) => [...el.closest(".dashboard-widget").children].slice(1).forEach((part) => (part.style.cssText += "; flex: none; height: 0; min-height: 0; padding: 0; overflow: hidden"))],
  "a body without its parts": ["column", "drawn", (el) => [...el.closest(".dashboard-widget").children].slice(1).forEach((part) => part.remove())]
};

async function attack(page, answer) {
  const before = Object.fromEntries((await look(page)).map((tile) => [tile.key, tile.findings]));
  for (const [name, [kept, rule, change]] of Object.entries(ATTACKS)) {
    if (answer.tried[name] > 0) continue;
    await undone(page, async () => {
      const key = await page.evaluate(
        ([kept, change]) => {
          const el = document.querySelector("[data-walk-kept~='" + kept + "']");
          if (!el) return null;
          const { widgetKind, size } = el.closest(".dashboard-widget").dataset;
          new Function("el", "return (" + change + ")(el)")(el);
          return widgetKind + " " + size;
        },
        [kept, String(change)]
      );
      if (!key) return;
      answer.tried[name] += 1;
      const { findings } = (await look(page)).find((tile) => tile.key === key);
      const count = (found) => Object.values(found).flat().length;
      if (rule ? findings[rule].length <= before[key][rule].length : count(findings) !== count(before[key])) {
        answer.attacks.push(name + " in " + key + ": " + (rule ? "not named" : "named: " + JSON.stringify(findings)));
      }
    });
  }
}

// The page `id` in `window`.
async function opened(browser, id, locale, window) {
  const context = await browser.newContext({ viewport: window });
  const page = await context.newPage();
  await visit(page, base + "/dashboards/" + id + "?locale=" + locale);
  await settle(page);
  return page;
}

// Each L beside an M whose figure, line and companions push its own down.
async function neighbours(browser, id, answer) {
  const page = await opened(browser, id, "de", DESKS[0]);
  for (const window of DESKS) {
    await resize(page, window);
    await eachFont(page, async (font) => {
      for (const { key, findings, asked } of await look(page, { font: font.name })) {
        answer.findings.push(...findings.rows.map((finding) => [key, "rows", window.width + " px, " + font.name + ", beside an M", finding]));
        answer.asked.rows += asked.rows;
      }
    });
  }
  await leave(page.context());
}

async function walk(browser, id, answer) {
  const file = async (page, font, where, options) => {
    const tiles = await look(page, { font, opened: where.endsWith(", open"), ...options });
    for (const { key, findings, asked } of tiles) {
      for (const [rule, list] of Object.entries(findings)) {
        // A longer figure asks about the edges alone: it may need more room.
        if (options && rule !== "edges") continue;
        answer.findings.push(...list.map((finding) => [key, rule, where, finding]));
        answer.asked[rule] += asked[rule];
      }
      (answer.seen[key] ||= new Set()).add(where);
    }
    return tiles;
  };
  // Without the menu and then beside it again.
  const unfold = (page) => page.locator(".sidebar-toggle-control").evaluate((control) => control.click());
  const open = (locale, window) => opened(browser, id, locale, window);

  const page = await open("de", WINDOWS[0]);
  for (const window of WINDOWS) {
    await resize(page, window);
    await eachFont(page, async (font) => {
      const where = window.width + " px, " + font.name;
      await file(page, font.name, where);
      if (font.name === "Inter") await undone(page, () => file(page, font.name, where + ", longer", { longer: true }));
      await undone(page, async () => {
        await openUp(page);
        await file(page, font.name, where + ", open");
      });
    });
    await attack(page, answer);
  }
  await touch(page);
  for (const window of HELD) {
    await resize(page, window);
    await eachFont(page, async (font) => {
      const where = window.width + " px, " + font.name + ", finger";
      const beside = await file(page, font.name, where);
      if (window.width > 900) {
        await unfold(page);
        await drawn(page);
        const wide = await file(page, font.name, where + ", no menu");
        beside.forEach(({ key, height }, n) => {
          if (!/ X?L$/.test(key)) return;
          answer.asked.height += 1;
          if (height > TALLER * wide[n].height) answer.findings.push([key, "height", where, "is " + Math.round(height) + " px high beside the menu and " + Math.round(wide[n].height) + " without it"]);
        });
        await unfold(page);
        await drawn(page);
      }
      await undone(page, async () => {
        await openUp(page);
        await file(page, font.name, where + ", open");
      });
    });
  }
  await leave(page.context());

  const english = await open("en", WINDOWS[1]);
  await eachFont(english, (font) => file(english, font.name, WINDOWS[1].width + " px, " + font.name + ", English"));
  await leave(english.context());
}

(async () => {
  const browser = await launchChromium();
  const answer = {
    findings: [],
    asked: { edges: 0, level: 0, names: 0, rows: 0, height: 0, running: 0, outside: 0, minus: 0, drawn: 0 },
    seen: {},
    attacks: [],
    tried: Object.fromEntries(Object.keys(ATTACKS).map((name) => [name, 0]))
  };
  try {
    await Promise.all([...ids.map((id) => walk(browser, id, answer)), neighbours(browser, beside, answer)]);
  } finally {
    await leave(browser);
  }
  answer.seen = Object.fromEntries(Object.entries(answer.seen).map(([key, set]) => [key, set.size]));
  process.stdout.write(JSON.stringify(answer) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
