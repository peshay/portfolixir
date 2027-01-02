// Measures the components every widget draws its figures with
// (`PortfolixirWeb.Dashboard.Figures`) on the page figure_parts_test.exs
// serves: a tile per width, each with one to six key figures, a list of three
// entries with a sum, a legend of four, and three bars. In Inter and in DejaVu
// Sans. Prints, per question, what is wrong, and how many things it asked.
//
// - grids: how many columns, equally wide, labels and figures at one height.
// - edges: the list's figures per column and per opened entry at one right
//   edge, whole, in the place; the name's ellipsis.
// - details: the list with a detail, a note and a tag, closed and open.
// - lines: a list with figures of no entry, one of them with a note, and a later
//   first width of its table.
// - legend: the list that is a table at every width: its columns, their edges,
//   its names' ellipsis; its lines under a finger.
// - opens: by key, by mouse on the name and on the figure, by finger, and
//   after the server drew the list anew.
// - read: the accessibility tree's roles, names and figures.
// - copied: an amount pressed twice and a whole list, as the clipboard has them.
// - bars: every bar and stroke inside its track.
// - measured: values against a line of their own, a band and one not read.
// - attacks: each rule broken on the page, which the questions must name.
"use strict";

const { launchChromium } = require("./launch");
const { eachFont } = require("./fonts");
const { leave, settle, visit } = require("./settle");
const { drawn, touch, undone } = require("./walk");

const { base_url: base, path, locale } = JSON.parse(process.argv[2]);
const [GRID, FOUR, TABLE, WIDE_TABLE] = [280, 480, 564, 820];
const QUESTIONS = ["grids", "edges", "details", "lines", "legend", "opens", "read", "copied", "bars", "measured", "attacks"];
const found = Object.fromEntries(QUESTIONS.map((question) => [question, []]));
found.rows = Object.fromEntries(QUESTIONS.map((question) => [question, 0]));

// What one look at the page finds: {question: [findings]}, and the rows asked.
function look(page) {
  return page.evaluate(
    ({ GRID, FOUR, TABLE, WIDE_TABLE }) => {
      const findings = { grids: [], edges: [], details: [], lines: [], legend: [], bars: [], measured: [] };
      const rows = { grids: 0, edges: 0, details: 0, lines: 0, legend: 0, bars: 0, measured: 0 };
      const near = (a, b, by = 0.5) => Math.abs(a - b) <= by;
      const spread = (values) => Math.max(...values) - Math.min(...values);
      const shown = (el) => el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden";
      const words = (el) => el.textContent.trim().replace(/\s+/g, " ");
      // The box of the text an element draws, without what is for a screen
      // reader alone.
      const ink = (el) => {
        const texts = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
        const rects = [];
        const range = document.createRange();
        while (texts.nextNode()) {
          const { parentElement } = texts.currentNode;
          const clip = parentElement.closest(".visually-hidden");
          if (!texts.currentNode.data.trim() || (clip && getComputedStyle(clip).position === "absolute")) continue;
          range.selectNodeContents(texts.currentNode);
          rects.push(...range.getClientRects());
        }
        if (rects.length === 0) return null;
        return {
          left: Math.min(...rects.map((r) => r.left)),
          right: Math.max(...rects.map((r) => r.right)),
          top: Math.min(...rects.map((r) => r.top)),
          bottom: Math.max(...rects.map((r) => r.bottom))
        };
      };

      for (const tile of document.querySelectorAll("[data-width]")) {
        const width = Number(tile.dataset.width);
        const style = getComputedStyle(tile);
        const box = tile.getBoundingClientRect();
        const place = { left: box.left + parseFloat(style.paddingLeft), right: box.right - parseFloat(style.paddingRight) };
        const name = (what) => (finding) => findings[what].push(width + " px: " + finding);

        const grids = name("grids");
        for (const grid of tile.querySelectorAll("[data-count]")) {
          const count = Number(grid.dataset.count);
          const cells = [...grid.querySelectorAll("dl > div")].map((cell) => {
            const parts = { label: cell.querySelector("dt"), figure: cell.querySelector("dd[data-figure]") };
            return { box: cell.getBoundingClientRect(), label: ink(parts.label), figure: ink(parts.figure) };
          });
          const lines = Object.values(Object.groupBy(cells, (cell) => Math.round(cell.box.top)));
          const columns = Math.max(...lines.map((line) => line.length));
          const wanted = width < GRID ? 1 : count === 4 ? (width < FOUR ? 2 : 4) : Math.min(count, 3);
          const of = count + " figures: ";
          rows.grids += 1;
          if (columns !== wanted) grids(of + columns + " columns for " + wanted);
          if (count > 1 && columns > 1 && lines.some((line) => line.length === 1)) grids(of + "one stands alone");
          if (!lines.every((line) => near(line[0].box.left, place.left))) grids(of + "a line does not start at the left edge");
          for (const cell of cells) if (cell.figure.right > cell.box.right + 0.5 || cell.figure.right > place.right + 0.5) grids(of + "a figure is wider than its place");
          if (width < GRID) {
            if (!cells.every((cell) => near(cell.figure.right, place.right))) grids(of + "a row's figure is not at the right edge");
            continue;
          }
          for (const line of lines) {
            if (spread(line.map((cell) => cell.box.width)) > 0.5) grids(of + "columns of " + line.map((cell) => cell.box.width.toFixed(1)).join(", ") + " px");
            if (spread(line.map((cell) => cell.figure.top)) > 0.5) grids(of + "figures at different heights");
            if (!line.every((cell) => near(cell.figure.left, cell.box.left, 2) && cell.label.bottom <= cell.figure.top + 2)) grids(of + "a figure is not under its label");
          }
        }

        const edges = name("edges");
        const list = tile.querySelector(".entries");
        // A list and a bar are for an M and up.
        if (!list) continue;
        const table = list.querySelector("table");
        const entries = [...table.querySelectorAll("tbody > tr, tfoot > tr")];
        if (list.scrollWidth > list.clientWidth || tile.scrollWidth > tile.clientWidth) edges("the list scrolls sideways");
        if (shown(table.tHead) !== width >= TABLE) edges((shown(table.tHead) ? "a table" : "no table") + " drawn");
        if (shown(list.querySelector("[data-role='entries-head']")) !== width < TABLE) edges("the phone's head is " + (width < TABLE ? "gone" : "drawn"));
        const column = (cells, what, edge) => {
          const rights = cells.map((cell) => ink(cell).right);
          if (rights.length > 0 && spread([...rights, ...(edge === undefined ? [] : [edge])]) > 0.5) edges(what + " ends at " + rights.map((right) => (right - place.left).toFixed(1)).join(", "));
        };
        for (const entry of entries) {
          rows.edges += 1;
          const title = entry.querySelector("th").title;
          const button = entry.querySelector("button");
          const open = shown(button) && button.getAttribute("aria-expanded") === "true";
          const cells = [...entry.querySelectorAll("td")].filter(shown);
          const figures = cells.filter((cell) => cell.hasAttribute("data-label"));
          const wanted = width >= TABLE || open ? 3 : 1;
          if (figures.length !== wanted) edges(title + " draws " + figures.length + " figures for " + wanted);
          for (const cell of figures) if (cell.scrollWidth > cell.clientWidth || ink(cell).right > place.right + 0.5 || ink(cell).left < place.left) edges(title + "'s " + cell.dataset.label + " is cut");
          const slots = [...entry.querySelectorAll("th [data-name-slot]")].filter(shown);
          if (slots.length !== 1) edges(title + " is named " + slots.length + " times");
          // Opened on a phone that is turned since: the table has nothing open.
          const link = entry.querySelector(".entries__link");
          if (width >= TABLE && link && shown(link)) edges(title + "'s link stands twice in the table");
          const slot = slots[0];
          if (slot && open && slot.scrollWidth > slot.clientWidth) edges(title + " is cut in the opened entry");
          const lead = figures.find((cell) => cell.hasAttribute("data-lead"));
          if (slot && lead && slot.getBoundingClientRect().right > ink(lead).left) edges(title + " runs into its figure");
          if (!open) continue;
          const others = figures.filter((cell) => cell !== lead);
          column(others, title + "'s opened figures");
          if (spread(others.map((cell) => ink(cell).right)) === 0 && others.some((cell, i) => i > 0 && ink(cell).top < ink(others[i - 1]).bottom)) edges(title + "'s opened figures share a line");
          for (const brief of entry.querySelectorAll(".whole-amount__brief")) if (shown(brief)) edges(title + " is open and says " + words(brief) + " without its cents");
        }
        if (width >= TABLE) {
          for (const [n, head] of [...table.tHead.rows[0].cells].entries()) if (n > 0) column([head, ...entries.map((entry) => entry.cells[n])], words(head), n === 3 ? place.right : undefined);
        } else {
          const head = list.querySelector("[data-role='entries-head'] span:last-child");
          column([head, ...entries.map((entry) => entry.querySelector("[data-lead]"))], words(head), place.right);
        }

        const legend = name("legend");
        const parts = tile.querySelector(".entries--table");
        const lines = [...parts.querySelectorAll("tr")];
        if (parts.scrollWidth > parts.clientWidth) legend("it scrolls sideways");
        if (lines.length !== 5 || !lines.every(shown)) legend(lines.filter(shown).length + " lines for a head and four");
        const drawnCells = lines.map((line) => [...line.cells].filter(shown));
        const wantedCells = width >= TABLE ? 5 : 4;
        if (!drawnCells.every((cells) => cells.length === wantedCells)) legend(drawnCells.map((cells) => cells.length).join(", ") + " cells for " + wantedCells);
        for (const n of drawnCells[0].keys()) {
          const column = drawnCells.map((cells) => cells[n]).filter(Boolean);
          rows.legend += 1;
          if (n === 0) {
            for (const cell of column.slice(1)) {
              const slot = cell.querySelector("[data-name-slot]");
              if (slot.getBoundingClientRect().right > ink(cell.closest("tr").querySelector("td[data-lead]")).left) legend(words(slot) + " runs into its figure");
            }
            continue;
          }
          const rights = column.map((cell) => ink(cell).right);
          if (spread([...rights, ...(n === drawnCells[0].length - 1 ? [place.right] : [])]) > 0.5) legend(words(column[0]) + " ends at " + rights.map((right) => (right - place.left).toFixed(1)).join(", "));
          const lefts = drawnCells.map((cells) => ink(cells[n - 1]).right);
          if (n > 1 && column.some((cell, line) => ink(cell).left < lefts[line] + 4)) legend(words(column[0]) + " touches the column before it");
        }

        const bars = name("bars");
        for (const bar of tile.querySelectorAll(".target-bar")) {
          rows.bars += 1;
          const track = bar.getBoundingClientRect();
          if (!near(track.left, place.left) || !near(track.right, place.right)) bars("the track does not fill its place");
          const [value, difference, target] = ["value", "difference", "target"].map((part) => bar.querySelector(".target-bar__" + part)?.getBoundingClientRect());
          for (const part of [value, difference, target]) if (part && (part.left < track.left - 0.5 || part.right > track.right + 0.5)) bars("a part stands outside the track");
          if (!value || value.width < 2) bars("the value has no bar");
          if (target && (target.top >= track.top || target.bottom <= track.bottom)) bars("the stroke does not cross the track");
          if (difference && !near(difference.left, value.right)) bars("the difference does not follow the value");
          if (difference && !near(Math.min(Math.abs(target.left + 1 - difference.left), Math.abs(target.left + 1 - difference.right)), 0)) bars("the stroke stands at neither end of the difference");
        }
      }

      for (const tile of document.querySelectorAll("[data-detailed-width]")) {
        const width = Number(tile.dataset.detailedWidth);
        const wide = width >= TABLE;
        const details = (finding) => findings.details.push(width + " px: " + finding);
        const list = tile.querySelector(".entries").getBoundingClientRect();
        if (tile.scrollWidth > tile.clientWidth) details("the list scrolls sideways");
        for (const [n, entry] of [...tile.querySelectorAll("tbody > tr")].entries()) {
          rows.details += 1;
          const title = entry.querySelector("th").title;
          const button = entry.querySelector("button");
          const open = button.getAttribute("aria-expanded") === "true";
          const [detail, link] = ["detail", "link"].map((part) => entry.querySelector(".entries__" + part));
          const note = entry.querySelector(".entries__note");
          if (!shown(button)) details(title + " has nothing to press");
          const names = [...entry.querySelectorAll("th [data-name-slot]")].filter(shown);
          if (names.length !== 1) details(title + " is named " + names.length + " times");
          if (names.length === 0) continue;
          if (shown(detail) !== open || shown(link) !== open) details(title + "'s detail is " + (shown(detail) ? "drawn" : "gone") + " and its link " + (shown(link) ? "drawn" : "gone"));
          if ((note !== null) !== (n === 1)) details(title + (note ? " has" : " has not") + " a note");
          if (note && (!shown(note) || ink(note).right > list.right + 0.5 || ink(note).top < ink(names[0]).bottom - 2)) details(title + "'s note is not under it");
          const figures = [...entry.querySelectorAll("td[data-label]")].filter(shown);
          if (figures.length !== (wide || open ? 2 : 1)) details(title + " draws " + figures.length + " figures");
          // The chevron stands after the tag.
          if (shown(button) && button.querySelector(".entries__chevron").getBoundingClientRect().right > ink(figures[0]).left) details(title + "'s name and tag run into its figure");
          if (!open) continue;
          for (const part of [detail, link].map((part) => part.getBoundingClientRect())) if (!near(part.left, list.left) || !near(part.right, list.right)) details(title + "'s detail is not as wide as the list");
          const rights = [...detail.querySelectorAll("dd")].map((dd) => ink(dd).right);
          if (!wide) rights.push(ink(figures[1]).right);
          if (spread(rights) > 0.5) details(title + "'s detail ends at " + rights.map((right) => right.toFixed(1)).join(", "));
          for (const brief of entry.querySelectorAll(".whole-amount__brief")) if (shown(brief)) details(title + " is open and says " + words(brief) + " without its cents");
        }
        const [, ...columns] = tile.querySelector("thead tr").cells;
        if (wide) for (const [n, head] of columns.entries()) {
          const rights = [head, ...[...tile.querySelectorAll("tbody > tr")].map((entry) => entry.cells[n + 1])].map((cell) => ink(cell).right);
          if (spread(rights) > 0.5) details(words(head) + " ends at " + rights.map((right) => right.toFixed(1)).join(", "));
        }
      }

      for (const tile of document.querySelectorAll("[data-lines-width]")) {
        const width = Number(tile.dataset.linesWidth);
        const wide = width >= WIDE_TABLE;
        const lines = (finding) => findings.lines.push(width + " px: " + finding);
        const list = tile.querySelector(".entries");
        const table = list.querySelector("table");
        rows.lines += 1;
        if (list.scrollWidth > list.clientWidth || tile.scrollWidth > tile.clientWidth) lines("the list scrolls sideways");
        if (shown(table.tHead) !== wide) lines((shown(table.tHead) ? "a table" : "no table") + " drawn");
        const edges = [...table.querySelectorAll("[data-lead]")].map((cell) => ink(cell).right);
        if (spread(edges) > 0.5) lines("the leading figures end at " + edges.map((edge) => edge.toFixed(1)).join(", "));
        const line = table.querySelector("[id$='-interest']");
        const [group, name, lead, note] = [table.querySelector(".entries__group th"), line.querySelector("[data-name-slot]"), line.querySelector("[data-lead]"), line.querySelector(".entries__note")].map(ink);
        if (!group || group.bottom > name.top) lines("no head over the figures of no entry");
        if (!note) { lines("the note is gone"); continue; }
        // Beside the figure in the table, under the name elsewhere, and whole.
        if (wide ? note.left < lead.right || note.top > lead.bottom : note.top < name.bottom - 2 || !near(note.left, name.left, 1)) lines("the note stands in no place of its own");
        const box = line.querySelector(".entries__note");
        if (box.scrollWidth > box.clientWidth || box.scrollHeight > box.clientHeight + 1) lines("the note is cut");
      }

      for (const tile of document.querySelectorAll("[data-measured-width]")) {
        const width = Number(tile.dataset.measuredWidth);
        const measured = (finding) => findings.measured.push(width + " px: " + finding);
        const place = tile.querySelector(".measured").getBoundingClientRect();
        const table = tile.querySelector("table");
        const lines = [...table.tBodies[0].rows].map((row) => {
          const [name, ...cells] = row.cells;
          const bar = cells.find((cell) => cell.matches(".measured__bar"));
          return { name, figures: cells.filter((cell) => cell.matches("td.num:not(.measured__tag)")), bar, tag: cells.at(-1) };
        });
        const one = (what, edges) => spread(edges) > 0.5 && measured(what + " at " + edges.map((edge) => (edge - place.left).toFixed(1)).join(", "));
        if (tile.scrollWidth > tile.clientWidth) measured("the list scrolls sideways");
        // A list that ends in a state has its figures under the name in a narrow
        // place; one that does not has its third figure under the others there.
        const tagged = tile.querySelector(".measured").hasAttribute("data-tagged");
        const heads = [...table.tHead.rows[0].cells].slice(1, 4).map(ink);
        for (const [n, head] of heads.entries()) one("the figures end", [head, ...lines.map((line) => ink(line.figures[n]))].map((box) => box.right));
        if (width < TABLE && !tagged ? heads[2].top < heads[1].bottom : heads[2].left < heads[1].right) measured("the third head does not stand where its figures do");
        one("the names start", lines.map((line) => ink(line.name).left));
        const tracks = lines.map((line) => line.bar.querySelector(".target-bar").getBoundingClientRect());
        one("the bars start", tracks.map((track) => track.left));
        one("the bars end", tracks.map((track) => track.right));
        for (const [n, { name, figures, bar, tag }] of lines.entries()) {
          rows.measured += 1;
          const [text, note] = [name.querySelector("[data-name-slot]"), name.querySelector(".measured__note")].map(ink);
          const track = tracks[n];
          const [first, last, under] = figures.map(ink);
          const state = tagged ? ink(tag) : last;
          const title = words(name.querySelector("[data-name-slot]"));
          for (const box of [text, note, first, last, under, state]) if (box.left < place.left - 0.5 || box.right > place.right + 0.5) measured(title + " leaves the place");
          // The two are rounded, each its own way.
          for (const cell of [name, ...figures, ...(tagged ? [tag] : [])]) if (cell.scrollWidth > cell.clientWidth + 1) measured(title + " is cut");
          const over = width < TABLE && tagged;
          if (over ? Math.max(text.bottom, note.bottom) > Math.min(first.top, state.top) || state.right > first.left || last.right > under.left : text.right > first.left) measured(title + "'s parts run into each other");
          if (first.right > last.left) measured(title + "'s figures run into each other");
          if (width < TABLE && note.top < Math.max(text.bottom, over ? 0 : under.bottom)) measured(title + "'s note does not stand across the row");
          if ([...bar.querySelectorAll(".target-bar__target")].filter(shown).length !== (n === 1 ? 2 : 1)) measured(title + " has too few strokes");
          if (width < TABLE) {
            if (track.top < Math.max(text.bottom, last.bottom, state.bottom) || !near(track.left, place.left) || !near(track.right, place.right)) measured(title + "'s bar does not stand below its words");
            if (!tagged && (under.top < last.bottom || !near(under.right, last.right))) measured(title + "'s third figure does not stand under the others");
            if (tagged && !near(state.left, place.left, 12)) measured(title + "'s state does not stand at the left of its figures");
          } else if (under.left < last.right) measured(title + "'s third figure has no column of its own");
          else if (track.left < under.right || (tagged && track.right > state.left) || track.width < 60) measured(title + "'s bar has no column of its own");
        }
      }
      return { findings, rows };
    },
    { GRID, FOUR, TABLE, WIDE_TABLE }
  );
}

// Files a look's findings under their questions.
async function file(page, label) {
  const { findings, rows } = await look(page);
  for (const [question, list] of Object.entries(findings)) {
    found[question].push(...list.map((finding) => label + ", " + finding));
    found.rows[question] += rows[question];
  }
}

const buttons = (page, width) => page.locator("#list-" + width + " .entries__toggle");
const states = (page, width) => buttons(page, width).evaluateAll((all) => all.map((button) => button.closest("th").title + "=" + button.getAttribute("aria-expanded")));
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const openAll = (page, open) =>
  page.evaluate((open) => document.querySelectorAll(".entries__toggle").forEach((button) => button.setAttribute("aria-expanded", String(open))), open);

async function opens(page, label) {
  const ask = async (what, width, wanted) => {
    const states_ = await states(page, width);
    found.rows.opens += 1;
    if (!same(states_.map((state) => state.split("=")[1] === "true"), wanted)) found.opens.push(label + ", " + width + " px: " + what + ": " + states_.join(", "));
  };
  const first = buttons(page, 312).first();
  await page.locator("#legend-305 .entries__press").last().focus();
  // Past the key figures, which are no stop.
  await page.keyboard.press("Tab");
  await page.keyboard.press("Enter");
  await ask("Enter on the first entry", 312, [true, false, false, false]);
  if (!(await first.evaluate((button) => getComputedStyle(button).outlineStyle !== "none"))) found.opens.push(label + ": no ring on the entry with the focus");
  await page.keyboard.press("Tab");
  await page.keyboard.press("Tab");
  await page.keyboard.press("Space");
  await ask("Space on the next one", 312, [true, true, false, false]);

  // A press where the leading figure stands, as a mouse makes it.
  const lead = await page.locator("#list-312 td[data-lead]").nth(2).boundingBox();
  await page.mouse.click(lead.x + lead.width - 4, lead.y + lead.height / 2);
  await ask("a press on the third entry's figure", 312, [true, true, true, false]);
  await buttons(page, 312).nth(1).click();
  await ask("a press on the second entry's name", 312, [true, false, true, false]);

  const before = await states(page, 312);
  const [amount] = await page.locator("#list-312 td[data-lead] .whole-amount__exact").allTextContents();
  await page.locator("#patch").click();
  await settle(page);
  const after = await states(page, 312);
  const order = (list) => list.map((state) => state.split("=")[0]);
  const entry = (list) => [...list].sort();
  found.rows.opens += 1;
  if (same(order(before), order(after))) found.opens.push(label + ": the server drew no new order");
  if (!same(entry(before), entry(after))) found.opens.push(label + ": after the server's patch " + after.join(", ") + " for " + before.join(", "));
  if ((await page.locator("#list-312 td[data-lead] .whole-amount__exact").allTextContents()).includes(amount)) found.opens.push(label + ": the server drew no new figure");

  // The table's only stops are its links.
  await page.locator("#list-647 a:visible").first().focus();
  await page.keyboard.press("Tab");
  found.rows.opens += 1;
  const next = await page.evaluate(() => document.activeElement.closest("#list-647 tr")?.rowIndex + " " + document.activeElement.tagName);
  if (next !== "2 A") found.opens.push(label + ": after a name's link in the table the focus is on " + next);
}

// The accessibility tree of one list, as {role, name} in order, the ignored
// parts left out.
async function tree(page, width) {
  const session = await page.context().newCDPSession(page);
  const { root } = await session.send("DOM.getDocument", { depth: 0 });
  const { nodeId } = await session.send("DOM.querySelector", { nodeId: root.nodeId, selector: "#list-" + width });
  const { node } = await session.send("DOM.describeNode", { nodeId });
  const { nodes } = await session.send("Accessibility.getFullAXTree");
  await session.detach();
  const byId = new Map(nodes.map((each) => [each.nodeId, each]));
  const flat = (id) => {
    const each = byId.get(id);
    const value = { role: each.role?.value, name: each.name?.value ?? "", expanded: each.properties?.find(({ name }) => name === "expanded")?.value.value };
    return [...(each.ignored ? [] : [value]), ...(each.childIds || []).filter((child) => byId.has(child)).flatMap(flat)];
  };
  return flat(nodes.find((each) => each.backendDOMNodeId === node.backendNodeId).nodeId);
}

async function read(page, label) {
  for (const width of [312, 647]) {
    const nodes = await tree(page, width);
    const wide = width >= TABLE;
    const ask = (right, finding) => {
      found.rows.read += 1;
      if (!right) found.read.push(label + ", " + width + " px: " + finding);
    };
    const count = (role) => nodes.filter((node) => node.role === role).length;
    const texts = nodes.filter((node) => node.role === "StaticText").map((node) => node.name.trim());
    ask(count("table") === 1 && nodes.some((node) => node.role === "table" && node.name === "Positionen"), "no table named „Positionen“");
    ask(count("row") === (wide ? 5 : 4), count("row") + " rows");
    ask(count("rowheader") === 4, count("rowheader") + " row heads");
    ask(count("columnheader") === (wide ? 4 : 0), count("columnheader") + " column heads");
    const toggles = nodes.filter((node) => node.role === "button");
    ask(same(toggles.map((node) => node.expanded), wide ? [] : [true, false, false, false]), "buttons " + JSON.stringify(toggles));
    ask(toggles.every((node) => node.name && !/\d/.test(node.name)), "a button is named " + toggles.map((node) => node.name).join(", "));
    // Two figures of each entry and one of the sum; on a phone the leading
    // figures and the opened entry's two others.
    const figures = texts.filter((text) => /^[+\-−]?[\d.]+,\d\d$/.test(text));
    ask(figures.length === (wide ? 8 : 6) && new Set(figures).size === figures.length, "figures read: " + figures.join(" | "));
    ask(!texts.some((text) => /^[+\-−]?\d+\.\d+(\.\d+)*$/.test(text) && text !== "2.410"), "a brief amount is read: " + texts.join(" | "));
    ask(texts.filter((text) => text === "Bitcoin").length === 1, "a name is read " + texts.filter((text) => text === "Bitcoin").length + " times");
    ask(texts.filter((text) => text === "Wert EUR").length === (wide ? 1 : 4), "„Wert EUR“ is read " + texts.filter((text) => text === "Wert EUR").length + " times");
  }
}

// What the clipboard holds of a list, and of an amount pressed twice: the
// amounts as they are drawn, each once.
async function copied(page, label, file = found.copied) {
  const held = async () => {
    await page.keyboard.press("ControlOrMeta+c");
    return (await page.evaluate(() => navigator.clipboard.readText())).split(/\s+/).filter(Boolean);
  };
  for (const width of [312, 647]) {
    const list = page.locator("#list-" + width);
    const amounts = await list.locator(".whole-amount").evaluateAll((all) =>
      all
        .filter((amount) => amount.getClientRects().length > 0)
        .map((amount) => [...amount.children].find((part) => getComputedStyle(part).display !== "none" && getComputedStyle(part).position !== "absolute")?.textContent)
        .filter(Boolean)
    );
    await list.evaluate((el) => getSelection().selectAllChildren(el));
    const all = await held();
    const missing = amounts.filter((amount) => !all.includes(amount));
    found.rows.copied += amounts.length;
    if (amounts.length === 0) file.push(label + ", " + width + " px: no amount is drawn");
    if (missing.length > 0) file.push(label + ", " + width + " px: the list copied has no " + missing.join(", ") + " but " + all.join(" "));
  }
  // In the table: on a phone a press opens the entry.
  const first = page.locator("#list-647 .whole-amount").first();
  const drawnText = await first.evaluate((amount) => [...amount.children].find((part) => getComputedStyle(part).display !== "none" && getComputedStyle(part).position !== "absolute").textContent);
  await first.dblclick();
  const twice = await held();
  found.rows.copied += 1;
  if (!same(twice, [drawnText])) file.push(label + ": an amount pressed twice copies " + twice.join(" ") + " for " + drawnText);
  await page.evaluate(() => getSelection().removeAllRanges());
}

// Each rule broken on the page: the question and the words that must name it,
// the style that breaks it, and "closed" where no entry is open.
const ATTACKS = [
  ["grids", "columns", ".figure-grid__cells { --figure-columns: 4 !important; }"],
  ["grids", "different heights", ".figure-grid__cell { grid-template-rows: auto auto auto !important; }"],
  ["grids", "px", ".figure-grid__cells { grid-template-columns: 2fr 1fr 1fr !important; }"],
  ["grids", "right edge", ".figure-grid dd[data-figure] { margin-left: 4px !important; }"],
  ["edges", "Wert EUR ends at", ".entries td[data-lead] { justify-self: start; text-align: left !important; }"],
  ["edges", "opened figures ends at", ".entries td:nth-of-type(3) { padding-right: 30px !important; }"],
  ["edges", "scrolls sideways", ".entries table { width: 120% !important; }"],
  ["edges", "without its cents", ".entries .whole-amount__brief { display: inline !important; }"],
  ["edges", "named 2 times", ".entries .entries__plain { display: flex !important; }"],
  ["edges", "stands twice in the table", ".entries table td.entries__link { display: block !important; }"],
  ["edges", "figures for 1", ".entries td { display: block !important; }", "closed"],
  ["edges", "cut in the opened entry", ".entries [data-name-slot] { white-space: nowrap !important; }"],
  ["edges", "is cut", ".entries td { overflow: hidden; max-width: 20px; }"],
  ["details", "drawn", ".entries table td.entries__detail { display: block !important; }", "closed"],
  ["details", "nothing to press", ".entries .entries__toggle { display: none !important; }"],
  ["details", "named 2 times", ".entries .entries__plain { display: flex !important; }"],
  ["details", "not under it", ".entries .entries__note { display: none !important; }"],
  ["details", "run into its figure", ".entries .entries__name { max-width: none !important; } .entries [data-name-slot] { overflow: visible; flex: none; white-space: nowrap !important; }", "closed"],
  ["details", "as wide as the list", ".entries td.entries__detail { margin-right: 9px; }"],
  ["details", "detail ends at", ".figure-facts dd { margin-right: 4px !important; } .figure-facts div:first-child dd { margin-right: 0 !important; }"],
  ["lines", "note is gone", ".entries__lines .entries__note { display: none !important; }"],
  ["lines", "no place of its own", ".entries__note--beside { grid-column: 1 / -1 !important; padding: 0 !important; margin-top: -4px; }"],
  ["lines", "note is cut", ".entries__lines .entries__note { overflow: hidden; white-space: nowrap !important; }"],
  ["lines", "no head over", ".entries__group { display: none !important; }"],
  ["lines", "leading figures end", ".entries tbody + tbody td[data-lead] { padding-right: 12px !important; }"],
  ["lines", "a table drawn", ".entries { font-size: 12px !important; }"],
  ["legend", "ends at", ".entries--table td { text-align: start !important; }"],
  ["legend", "cells for", ".entries--table [data-wide] { display: block !important; }"],
  ["legend", "runs into its figure", ".entries--table [data-name-slot] { overflow: visible; flex: none; }"],
  ["bars", "outside the track", ".target-bar__value { margin-left: -8px; }"],
  ["bars", "no bar", ".target-bar__value { display: none; }"],
  ["bars", "cross the track", ".target-bar__target { inset-block: 2px !important; }"],
  ["measured", "figures end", ".measured tbody tr:first-child td.num { padding-right: 20px !important; }"],
  ["measured", "leaves the place", ".measured [data-name-slot] { white-space: nowrap !important; }"],
  ["measured", "below its words", ".measured .measured__bar { grid-row: 1 !important; }"],
  ["measured", "left of its figures", ".measured .measured__tag { justify-self: end !important; }"],
  ["measured", "across the row", ".measured .measured__note { grid-row: 1 !important; }"],
  ["measured", "bar has no column", ".measured .measured__bar { grid-column: 3 !important; }"],
  ["measured", "under the others", ".measured .measured__under { grid-row: 1 !important; }"],
  ["measured", "third head", ".measured thead .measured__under { grid-row: 1 !important; }"],
  ["measured", "third figure has no column", ".measured .measured__under { grid-column: 3 !important; }"],
  ["measured", "too few strokes", ".measured .target-bar__target { display: none; }"]
];

async function attacks(page) {
  for (const [question, words, css, state] of ATTACKS) {
    await undone(page, async () => {
      await openAll(page, state !== "closed");
      await page.evaluate((css) => document.head.insertAdjacentHTML("beforeend", "<style>" + css + "</style>"), css);
      const { findings } = await look(page);
      found.rows.attacks += 1;
      if (!findings[question].some((finding) => finding.includes(words))) found.attacks.push("not named: " + css + " (" + findings[question].slice(0, 3).join("; ") + ")");
    });
  }
}

(async () => {
  const browser = await launchChromium();
  try {
    const context = await browser.newContext({ viewport: { width: 1280, height: 900 }, permissions: ["clipboard-read", "clipboard-write"] });
    await context.addCookies([{ name: "portfolixir_locale", value: locale, domain: new URL(base).hostname, path: "/" }]);
    const page = await context.newPage();
    await visit(page, base + path);
    await settle(page);
    await eachFont(page, async (font) => {
      await file(page, font.name + ", closed");
      await openAll(page, true);
      await drawn(page);
      await file(page, font.name + ", open");
      await openAll(page, false);
    });
    for (const open of [false, true]) {
      await openAll(page, open);
      await copied(page, open ? "open" : "closed");
    }
    await openAll(page, false);
    await undone(page, async () => {
      await page.evaluate(() => document.head.insertAdjacentHTML("beforeend", "<style>.whole-amount > * { user-select: text !important; }</style>"));
      const broken = [];
      await copied(page, "broken", broken);
      found.rows.attacks += 1;
      if (broken.length < 3) found.attacks.push("not named: amounts that are copied twice (" + broken.join("; ") + ")");
    });
    await attacks(page);
    await opens(page, "a mouse and keys");
    await openAll(page, false);
    await buttons(page, 312).first().click();
    await read(page, "the tree");

    await openAll(page, false);
    await touch(page);
    await drawn(page);
    const low = await buttons(page, 312).evaluateAll((all) => all.map((button) => button.getBoundingClientRect().height).filter((height) => height < 44));
    found.rows.opens += 1;
    if (low.length > 0) found.opens.push("under a finger an entry is " + low.join(", ") + " px high");
    const legend = page.locator("#legend-312 tbody tr");
    for (const [line, wanted] of [[0, ""], [1, "312-3"], [3, "312-1"]]) {
      const box = await legend.nth(line).boundingBox();
      found.rows.legend += 1;
      if (line > 0 && box.height < 44) found.legend.push("under a finger a line is " + box.height + " px high");
      await page.mouse.click(box.x + box.width - 4, box.y + box.height / 2);
      await settle(page);
      const pressed = (await page.locator("#pressed").textContent()).trim();
      if (pressed !== wanted) found.legend.push("a press at the end of line " + line + " says „" + pressed + "“ for „" + wanted + "“");
    }
    await openAll(page, true);
    const links = await page.locator("#list-312 .entries__link a").evaluateAll((all) => all.map((a) => a.getBoundingClientRect()).filter((box) => box.height < 44 || box.width < 44).map((box) => box.width + " x " + box.height));
    if (links.length > 0) found.opens.push("under a finger an entry's link is " + links.join(", ") + " px");
  } finally {
    await leave(browser);
  }
  console.log(JSON.stringify(found));
})().catch((error) => {
  console.error(error);
  process.exit(1);
});
