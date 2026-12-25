// What the row form of a section and a full size are held to beyond "one
// content" (board ux-design-2026-12-13-sprint41/02 A, rule 1: a table in a
// section's tile under 440 px is rows; board 04, the full size), asked by
// dashboard_widths.js of every page of its two walks while it is open.
// Launches no browser and is no walk of its own.
//
// - colours: a cell of a row-form table that carries a sign class
//   (`.is-positive`, `.is-negative`, `.decimal-positive`,
//   `.decimal-negative`) has at 393 px the colour it has at 1200 px
//   (DESIGN.md → Colors: semantic colour wherever a sign exists).
// - words: at 393 px no word of a row's name (its first cell, or the cell
//   marked `data-name`) breaks across two lines (DESIGN.md's amendment of
//   2026-12-16); a break after a hyphen or a slash is one between parts.
// - seams: at 393 px no cell of a row-form table, and none of its strip of
//   controls, draws a shadow or sticks (the desk's pinned column,
//   `.col-subject`, draws its seam as an inset shadow; a row has no scroller
//   and no seam). Every head cell of the table is still read by assistive
//   technology, and one that holds a control is seen.
// - category: where the flat worklist of „Allokation & Ziele“ is a table, at
//   700 and 834 px, a category's swatch stands on its name's first line; on
//   the grid (834 px) a name of one or two words up to 16 characters lies on
//   one line (at 700 px the table's words fill the tile).
// - agent_mark: at 390 and 393 px the „·“ of an agent's mark after a rule's
//   name or words („· Agent“) stands on the line of the word before it.
// - lines: at 1200 and 393 px „Bitcoin-Zyklus“' link to its security is drawn
//   as the app's inline links are (`.link-button`: the accent, underlined)
//   and a lone taxpayer of „Steuern“ is not drawn as the pressed year is; at
//   393 px „Allokation“'s switch starts under its title (board 02, rule 4).
// - focus: a full size opened from its address has the focus on
//   „Verkleinern“ (EXPERIENCE.md's amendment of 2026-12-16).
//
// `rowForm(victims)` answers {read, inFont, focus, answers}: `read(page, label,
// size)` asks what a font does not change, `inFont(page, label, size, font)`
// the rest, `focus(page, label, key)` a full size just opened, `answers()`
// closes the comparisons and answers {errors, caught, measured} by question.
// `victims` ({label: [question]}) names the pages on which a question is asked
// a second time with its rule broken (`ATTACKS`); what it names then stands
// under `caught`.
"use strict";

require("./settle");

const SIGNS = [".is-positive", ".is-negative", ".decimal-positive", ".decimal-negative"];
const ROWS = "[data-role='dashboard-grid'] table[data-rows]";

// How each question's rule is broken on a page that holds it.
const ATTACKS = {
  // Every cell of a row in the text's colour.
  colours: ROWS + " > tbody > tr > * { color: var(--color-text) !important; }",
  // Every name squeezed to 48 px and broken anywhere.
  words:
    ROWS +
    " > tbody > tr > :is([data-name], :first-child) " +
    "{ flex: 0 0 48px !important; min-width: 0 !important; max-width: 48px !important; overflow-wrap: anywhere !important; }",
  // An inset line left of every lead, the first heads dropped and the strips
  // hidden from sight.
  seams:
    ROWS +
    " > tbody > tr > [data-lead] { box-shadow: inset 1px 0 0 red !important; } " +
    ROWS +
    " > thead > tr > th:first-child { display: none !important; } " +
    ROWS +
    " > thead[data-controls] { position: absolute !important; clip: rect(0, 0, 0, 0) !important; }",
  // A swatch on a line of its own, the column squeezed.
  category:
    "table[data-role='flat-positions'] :is(.cat-label, .cat-swatch) { display: block !important; } " +
    "table[data-role='flat-positions'] > tbody > tr > td:nth-child(2) { min-width: 0 !important; width: 1px !important; }",
  // Every mark on a line of its own.
  agent_mark: "[data-role='policy-rule-author'], [data-role='policy-rule-name-author'] { display: block !important; }",
  // The link without its underline, the switch at the right, a lone
  // taxpayer in the accent.
  lines:
    "a[data-role='cycle-security'] { text-decoration: none !important; } " +
    ".widget-allocation-switch { justify-content: flex-end !important; } " +
    ".tax-scope-switch .segmented-control .is-active { background: var(--color-accent) !important; }"
};

// Every signed cell of a `data-rows` table on the page, by its place
// (tile, table, row, cell), with its colour and whether its table is
// drawn as rows.
function signedCells(page) {
  return page.evaluate((signs) => {
    const out = {};
    for (const tile of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")) {
      [...tile.querySelectorAll("table[data-rows]")].forEach((table, t) => {
        if (table.getClientRects().length === 0) return;
        const rows = getComputedStyle(table).display === "block";
        [...table.querySelectorAll(":scope > tbody > tr")].forEach((tr, r) => {
          [...tr.children].forEach((cell, c) => {
            if (!cell.matches(signs.join(", ")) || cell.getClientRects().length === 0) return;
            out[tile.id + " table " + t + " row " + r + " cell " + c] = {
              colour: getComputedStyle(cell).color,
              text: cell.innerText.trim().split("\n")[0],
              rows
            };
          });
        });
      });
    }
    return out;
  }, SIGNS);
}

// Every word of a row's name that its lines break, in the row-form tables
// on the page: [{tile, word}], and how many names were read.
function brokenWords(page) {
  return page.evaluate(() => {
    const broken = [];
    let names = 0;
    for (const tile of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")) {
      for (const table of tile.querySelectorAll("table[data-rows]")) {
        if (table.getClientRects().length === 0 || getComputedStyle(table).display !== "block") continue;
        for (const tr of table.querySelectorAll(":scope > tbody > tr")) {
          const name = tr.querySelector(":scope > [data-name]") || tr.firstElementChild;
          if (!name || name.getClientRects().length === 0) continue;
          names += 1;
          const walker = document.createTreeWalker(name, NodeFilter.SHOW_TEXT);
          let node;
          while ((node = walker.nextNode())) {
            const el = node.parentElement;
            if (!el || el.getClientRects().length === 0 || el.closest(".sr-only, .visually-hidden")) continue;
            const re = /\S+/g;
            let m;
            while ((m = re.exec(node.data))) {
              // A hyphen or a slash ends a part: a line may break after it.
              let at = m.index;
              for (const part of m[0].split(/(?<=[-‐–—/])/)) {
                const range = document.createRange();
                range.setStart(node, at);
                range.setEnd(node, at + part.length);
                at += part.length;
                const tops = new Set([...range.getClientRects()].filter((r) => r.width > 0.5).map((r) => Math.round(r.top)));
                if (tops.size > 1) broken.push({ tile: tile.id, word: m[0], name: name.innerText.trim().split("\n")[0] });
              }
            }
          }
        }
      }
    }
    return { broken, names };
  });
}

// Every cell of a row-form table, and of its strip of controls, that
// draws a shadow or sticks: [{tile, cell, shadow, position}], and how
// many cells were read.
function seamCells(page) {
  return page.evaluate(() => {
    const found = [];
    let cells = 0;
    for (const tile of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")) {
      for (const table of tile.querySelectorAll("table[data-rows]")) {
        if (table.getClientRects().length === 0 || getComputedStyle(table).display !== "block") continue;
        const own = [...table.querySelectorAll(":scope > tbody > tr > *, :scope > thead[data-controls] > tr > th")];
        for (const cell of own) {
          if (cell.getClientRects().length === 0) continue;
          const style = getComputedStyle(cell);
          if (style.position === "absolute" && style.clip !== "auto") continue;
          cells += 1;
          if (style.boxShadow !== "none" || style.position === "sticky") {
            found.push({ tile: tile.id, cell: cell.innerText.trim().split("\n")[0], shadow: style.boxShadow, position: style.position });
          }
        }
      }
    }
    return { found, cells };
  });
}

// Every head cell of a row-form table: whether assistive technology still
// reads it, whether it holds a control, and whether that is seen.
function headCells(page) {
  return page.evaluate(() => {
    const heads = [];
    for (const table of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget table[data-rows]")) {
      if (table.getClientRects().length === 0 || getComputedStyle(table).display !== "block") continue;
      for (const th of table.querySelectorAll(":scope > thead > tr > th")) {
        const control = th.querySelector("button, a[href], summary, input, select");
        const box = control ? control.getBoundingClientRect() : null;
        const clipped = [th, th.closest("thead")].some((el) => getComputedStyle(el).clip !== "auto");
        heads.push({
          tile: table.closest(".dashboard-widget").id,
          rows: table.dataset.rows,
          text: th.textContent.trim().split("\n")[0],
          read: th.checkVisibility({ visibilityProperty: true }),
          control: control !== null,
          seen: control !== null && !clipped && box.width > 1 && box.height > 1
        });
      }
    }
    return heads;
  });
}

// The flat worklist's category cells (its second column), each with its
// name's lines and where its swatch stands against the first of them.
function categoryCells(page) {
  return page.evaluate(() => {
    const table = document.querySelector("[data-role='dashboard-grid'] table[data-role='flat-positions']");
    if (!table || table.getClientRects().length === 0) return { table: false, cells: [] };
    const cells = [];
    for (const tr of table.querySelectorAll(":scope > tbody > tr")) {
      const td = tr.children[1];
      if (!td || td.getClientRects().length === 0) continue;
      const texts = [];
      const walker = document.createTreeWalker(td, NodeFilter.SHOW_TEXT);
      let node;
      while ((node = walker.nextNode())) if (node.data.trim() !== "") texts.push(node);
      const rects = texts.flatMap((n) => {
        const range = document.createRange();
        range.selectNodeContents(n);
        return [...range.getClientRects()].filter((r) => r.width > 0.5);
      });
      if (rects.length === 0) continue;
      const lines = new Set(rects.map((r) => Math.round(r.top))).size;
      const swatch = td.querySelector(".cat-swatch");
      const s = swatch && swatch.getBoundingClientRect();
      cells.push({
        name: td.innerText.trim(),
        lines,
        width: Math.round(td.getBoundingClientRect().width),
        table: getComputedStyle(table).display === "table",
        swatch: Boolean(s),
        swatchOff: s ? !((s.top + s.bottom) / 2 >= rects[0].top && (s.top + s.bottom) / 2 <= rects[0].bottom && s.right <= rects[0].left + 0.5) : false
      });
    }
    return { table: true, cells };
  });
}

// Every agent mark whose „·“ starts a line: the „·“ and the visible
// character before the mark on different lines.
function loneMarks(page) {
  return page.evaluate(() => {
    const lone = [];
    let marks = 0;
    const visible = (n) => n.parentElement && n.parentElement.getClientRects().length > 0 && !n.parentElement.closest(".visually-hidden, .sr-only");
    const rectOf = (node, at) => {
      const range = document.createRange();
      range.setStart(node, at);
      range.setEnd(node, at + 1);
      return [...range.getClientRects()].find((r) => r.width > 0.5);
    };
    for (const mark of document.querySelectorAll("[data-role='dashboard-grid'] [data-role='policy-rule-author'], [data-role='dashboard-grid'] [data-role='policy-rule-name-author']")) {
      if (mark.getClientRects().length === 0) continue;
      const walker = document.createTreeWalker(mark, NodeFilter.SHOW_TEXT);
      let dot = null;
      let node;
      while ((node = walker.nextNode())) {
        const at = node.data.indexOf("·");
        if (at >= 0) {
          dot = rectOf(node, at);
          break;
        }
      }
      // The last visible character before the mark.
      const all = document.createTreeWalker(mark.closest("td, th, li, p") || mark.parentElement, NodeFilter.SHOW_TEXT);
      let before = null;
      while ((node = all.nextNode())) {
        if (mark.contains(node)) break;
        if (!visible(node)) continue;
        const text = node.data.replace(/\s+$/, "");
        if (text.length > 0) before = rectOf(node, text.length - 1);
      }
      if (!dot || !before) continue;
      marks += 1;
      // On the same line: the „·“'s middle within the character's box
      // (the mark is smaller type, on the same baseline).
      const middle = (dot.top + dot.bottom) / 2;
      if (middle < before.top || middle > before.bottom) lone.push({ tile: mark.closest(".dashboard-widget").id, text: mark.textContent.replace(/\s+/g, " ").trim() });
    }
    return { lone, marks };
  });
}

// „Bitcoin-Zyklus“' security links and „Allokation“'s switch, against
// the app's inline link and the title the switch stands under; and the
// lone taxpayer of „Steuern“'s sections, against the pressed year.
function lineParts(page) {
  return page.evaluate(() => {
    const probe = document.createElement("span");
    probe.style.color = "var(--color-accent)";
    document.body.appendChild(probe);
    const accent = getComputedStyle(probe).color;
    probe.remove();
    const links = [...document.querySelectorAll("[data-role='dashboard-grid'] a[data-role='cycle-security']")]
      .filter((a) => a.getClientRects().length > 0)
      .map((a) => {
        const style = getComputedStyle(a);
        return { text: a.innerText.trim(), underline: style.textDecorationLine.includes("underline"), accent: style.color === accent, colour: style.color };
      });
    const switches = [...document.querySelectorAll("[data-role='dashboard-grid'] .widget-allocation-switch")]
      .filter((s) => s.getClientRects().length > 0)
      .map((s) => {
        const first = [...s.children].find((c) => c.getClientRects().length > 0);
        const title = s.closest(".widget__head").querySelector("h2");
        return { tile: s.closest(".dashboard-widget").id, off: Math.round(first.getBoundingClientRect().left - title.getBoundingClientRect().left) };
      });
    const pressed = (group) => getComputedStyle(group.querySelector(".is-active")).backgroundColor;
    const lone = [...document.querySelectorAll("[data-role='dashboard-grid'] .segmented-control--single")]
      .filter((group) => group.getClientRects().length > 0)
      .map((group) => ({
        tile: group.closest(".dashboard-widget").id,
        muted: pressed(group) !== pressed(group.parentElement.querySelector("[data-role='tax-years']"))
      }));
    return { links, switches, lone };
  });
}

// Each question's findings on the page as it stands, and what it measured.
const ASK = {
  async words(page, { at }) {
    const { broken, names } = await brokenWords(page);
    return {
      findings: broken.map((b) => at + ": #" + b.tile + " breaks the word „" + b.word + "“ in the row named „" + b.name + "“"),
      measured: { names }
    };
  },

  async seams(page, { at }) {
    const heads = await headCells(page);
    const { found, cells } = await seamCells(page);
    const findings = heads.flatMap((h) => {
      const head = at + ": #" + h.tile + "'s head „" + h.text + "“";
      if (!h.read) return [head + ' (data-rows="' + h.rows + '") is gone for a screen reader'];
      return h.control && !h.seen ? [head + " holds a control nobody sees"] : [];
    });
    for (const f of found) findings.push(at + ": #" + f.tile + "'s cell „" + f.cell + "“ draws a seam (box-shadow " + f.shadow + ", position " + f.position + ")");
    return {
      findings,
      measured: { cells, heads: heads.length, controls: heads.filter((h) => h.control).length, rows: heads.map((h) => h.rows) }
    };
  },

  async category(page, { at, size }) {
    const { table, cells } = await categoryCells(page);
    const findings = cells.flatMap((c) => {
      if (!c.table) return [at + ": the flat worklist is not a table"];
      const short = c.name.length <= 16 && c.name.split(/\s+/).length <= 2;
      return [
        ...(c.swatchOff ? [at + ": the swatch of „" + c.name + "“ stands off its name's first line (" + c.width + " px)"] : []),
        ...(size.width >= 720 && short && c.lines > 1 ? [at + ": „" + c.name + "“ wraps to " + c.lines + " lines in its " + c.width + " px"] : [])
      ];
    });
    return { findings, measured: { tables: table ? 1 : 0, swatches: cells.filter((c) => c.swatch).length } };
  },

  async agent_mark(page, { at }) {
    const { lone, marks } = await loneMarks(page);
    return { findings: lone.map((m) => at + ": #" + m.tile + "'s mark „" + m.text + "“ starts a line of its own"), measured: { marks } };
  },

  async lines(page, { at, size }) {
    const { links, switches, lone } = await lineParts(page);
    const phone = size.width < 600;
    return {
      findings: [
        ...links.filter((l) => !l.underline || !l.accent).map((l) => at + ": „" + l.text + "“ (the cycle's security) is not drawn as an inline link (" + l.colour + ", underline " + l.underline + ")"),
        ...lone.filter((l) => !l.muted).map((l) => at + ": #" + l.tile + "'s lone taxpayer is drawn as the pressed year is"),
        ...switches.filter((s) => phone && Math.abs(s.off) > 1).map((s) => at + ": #" + s.tile + "'s switch starts " + s.off + " px right of its title")
      ],
      measured: { links: links.length, lone: lone.length, switches: phone ? switches.length : 0 }
    };
  }
};

function rowForm(victims = {}) {
  const asked = {};
  for (const question of [...Object.keys(ATTACKS), "focus"]) asked[question] = { errors: [], caught: [], measured: {} };
  const holds = (label, question) => (victims[label] || []).includes(question);

  function count(question, measured) {
    const all = asked[question].measured;
    for (const [name, n] of Object.entries(measured)) all[name] = Array.isArray(n) ? [...new Set([...(all[name] || []), ...n])].sort() : (all[name] || 0) + n;
  }

  // Runs `read` with the question's rule broken on the page.
  async function broken(page, question, read) {
    const style = await page.addStyleTag({ content: ATTACKS[question] });
    try {
      return await read();
    } finally {
      await style.evaluate((el) => el.remove());
    }
  }

  async function ask(page, question, label, size, font = null) {
    const at = label + " " + size.width + " px" + (font ? " (" + font.name + ")" : "");
    const { findings, measured } = await ASK[question](page, { at, size });
    asked[question].errors.push(...findings);
    count(question, measured);
    if (holds(label, question)) {
      asked[question].caught.push(...(await broken(page, question, async () => (await ASK[question](page, { at, size })).findings)));
    }
  }

  // Each signed cell at 1200 px, held against its place at 393 px once both
  // are read.
  const signed = {};
  async function colours(page, label, width) {
    signed[label] = signed[label] || {};
    signed[label][width] = await signedCells(page);
    if (width === 393 && holds(label, "colours")) signed[label].attacked = await broken(page, "colours", () => signedCells(page));
  }

  function paled(label, desk, phone) {
    const both = Object.entries(phone || {}).filter(([where, cell]) => cell.rows && desk && desk[where]);
    const findings = both
      .filter(([where, cell]) => cell.colour !== desk[where].colour)
      .map(([where, cell]) => label + " 393 px: #" + where + " („" + cell.text + "“) is drawn in " + cell.colour + ", at 1200 px in " + desk[where].colour);
    return { findings, cells: both.length };
  }

  return {
    async read(page, label, size, unasked = []) {
      if (size.width === 393 || size.width === 1200) {
        if (!unasked.includes("colours")) await colours(page, label, size.width);
        await ask(page, "lines", label, size);
      }
      if (size.width === 393) await ask(page, "seams", label, size);
    },

    async inFont(page, label, size, font, unasked = []) {
      if (size.width === 393 && !unasked.includes("words")) await ask(page, "words", label, size, font);
      if (size.width < 400) await ask(page, "agent_mark", label, size, font);
      if (size.width === 700 || size.width === 834) await ask(page, "category", label, size, font);
    },

    // The full size `key`, opened from its address and settled, before
    // anything on it is pressed.
    async focus(page, label, key) {
      const active = () => page.evaluate(() => (document.activeElement ? document.activeElement.localName + "#" + document.activeElement.id : "none"));
      const named = (at) => (at === "a#widget-full-close-" + key ? [] : [label + " " + page.viewportSize().width + " px: the focus is on " + at + ", not on „Verkleinern“ (#widget-full-close-" + key + ")"]);
      asked.focus.errors.push(...named(await active()));
      count("focus", { opened: 1 });
      if (asked.focus.caught.length === 0) {
        await page.evaluate(() => document.activeElement && document.activeElement.blur());
        asked.focus.caught.push(...named(await active()));
      }
    },

    answers() {
      for (const [label, reads] of Object.entries(signed)) {
        const { findings, cells } = paled(label, reads[1200], reads[393]);
        asked.colours.errors.push(...findings);
        count("colours", { cells });
        asked.colours.caught.push(...paled(label, reads[1200], reads.attacked).findings);
      }
      return asked;
    }
  };
}

module.exports = { rowForm };
