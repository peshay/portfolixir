// The Imports page laid out and worked by keyboard at 1200 and 390 px in a
// real browser, driven by test/browser/imports_page_test.exs, which boots the
// endpoint and passes the base URL, the signed locale cookies, the three files
// to drop and the long account name as JSON in the only argument. Each finding
// is filed under the case it breaks:
//
// - `amounts`: the table „Was die Bestätigung bucht“, each account's „Saldo
//   bewegt sich um …“, the summary cards, the refused rows' note and the
//   mapping rows, in Inter and in DejaVu Sans (fonts.js);
// - `correction`: the bookings already imported with another amount, their
//   dialog, and the rows and notes of a file whose bookings are known, in
//   both fonts;
// - `picker`: the picker of a security worked by keyboard at 1200 px, and
//   the done page after it.
//
// Each file is dropped as the operator does (the file input) in a window of
// its own, and read once the dry run has answered and the page has settled.
//
// Prints one JSON object on stdout: a list of findings per case, all empty
// when everything holds.
"use strict";

const { launchChromium } = require("./launch");
const { settle, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { walk, token, drawn } = require("./walk");

const args = JSON.parse(process.argv[2]);
const found = { amounts: [], correction: [], picker: [] };
const { context, open, step } = walk(args, found);

async function drop(page, name) {
  await open(page, "/imports");
  await page.setInputFiles("#pp-import-form input[type=file]", {
    name: name + ".json",
    mimeType: "application/json",
    buffer: Buffer.from(args.files[name], "utf8")
  });
  await page.waitForSelector("form#pp-import-apply", { timeout: 30000 });
  await settled(page);
}

async function settled(page) {
  const answer = await settle(page);
  if (!answer.settled) throw new Error("the page did not settle (" + answer.pending.join(", ") + ")");
}

// --- what every preview shows ---------------------------------------------------

// Reports the sideways scroll of the page, and on a phone each of `notes`
// whose body does not take the note's full width and each mapping row in
// view whose parts do not stand one under the other.
async function phoneShape(page, report, notes) {
  const seen = await page.evaluate((notes) => {
    const phone = window.innerWidth < 600;
    const wrong = [];
    const beyond = document.documentElement.scrollWidth - window.innerWidth;
    if (beyond > 0) wrong.push("the page scrolls sideways by " + beyond);
    if (!phone) return wrong;
    for (const selector of notes) {
      const note = document.querySelector(selector);
      if (!note) {
        wrong.push("no " + selector);
        continue;
      }
      const s = getComputedStyle(note);
      const room = note.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight);
      const body = note.querySelector(".data-note__body").getBoundingClientRect().width;
      if (body < room - 1) wrong.push("the body of " + selector + " is " + body + " px wide in " + room);
    }
    const rows = Array.from(document.querySelectorAll(".mapping-row")).filter((row) => row.getClientRects().length > 0);
    if (rows.length === 0) wrong.push("no mapping row in view");
    for (const row of rows) {
      const parts = Array.from(row.children, (part) => part.getBoundingClientRect());
      if (parts.slice(1).some((part, i) => part.top < parts[i].bottom || part.left !== parts[0].left))
        wrong.push("the parts of a mapping row stand side by side: " + row.textContent.trim().replace(/\s+/g, " ").slice(0, 60));
    }
    return wrong;
  }, notes);
  seen.forEach(report);
}

// Reports a label "Verrechnungskonten" that leaves its summary card, and,
// in the grid's narrowest card, one that does not break at its joint.
async function cashCard(page, report, cards) {
  const seen = await page.evaluate((cards) => {
    const wrong = [];
    const labels = Array.from(document.querySelectorAll(cards + " .import-stat-card .label"));
    const label = labels.find((node) => node.textContent.replace(/\u00AD/g, "") === "Verrechnungskonten");
    if (!label) return ["no card „Verrechnungskonten“"];
    const card = label.closest(".import-stat-card");
    const range = document.createRange();
    const lines = () => {
      const text = label.firstChild;
      const read = [];
      let top = null;
      for (let i = 0; i < text.length; i++) {
        range.setStart(text, i);
        range.setEnd(text, i + 1);
        // The letter after a drawn soft hyphen answers the hyphen's box first.
        const box = Array.from(range.getClientRects()).pop();
        if (text.data[i] === "\u00AD" || !box) continue;
        if (top === null || Math.abs(box.top - top) > 2) read.push("");
        top = box.top;
        read[read.length - 1] += text.data[i];
        if (box.right > card.getBoundingClientRect().right) wrong.push("„" + text.data + "“ leaves its card");
      }
      return read.join("|");
    };
    lines();
    card.style.width = "180px";
    const narrow = lines();
    card.style.width = "";
    if (narrow !== "Verrechnungs|konten") wrong.push("in a narrow card the label reads " + narrow);
    return Array.from(new Set(wrong));
  }, cards);
  seen.forEach(report);
}

// --- what the confirm books -------------------------------------------------------

async function measure(page) {
  return page.evaluate((account) => {
    const round = (value) => Math.round(value * 10) / 10;
    const box = (node) => {
      const b = node.getBoundingClientRect();
      return { top: round(b.top), bottom: round(b.bottom), left: round(b.left), right: round(b.right) };
    };
    const wrapper = document.querySelector("[data-role=import-books]");
    const table = document.querySelector("#import-books");
    if (!wrapper || !table) return null;
    // The table in view, so the point the kind column is drawn at is on screen.
    wrapper.scrollIntoView({ block: "center" });

    const overflowing = Array.from(table.querySelectorAll("th, td"))
      .filter((cell) => cell.scrollWidth > cell.clientWidth + 1)
      .map((cell) => cell.textContent.trim());

    const section = wrapper.closest("section") || wrapper.parentElement;
    const seen = {
      viewport: window.innerWidth,
      wrapper: box(wrapper),
      section: box(section),
      scroll: { width: wrapper.scrollWidth, client: wrapper.clientWidth },
      overflowing
    };

    // Scrolled to its end: where the kind column and the last column stand.
    wrapper.scrollLeft = wrapper.scrollWidth;
    const kind = table.querySelector("tbody tr th[scope=row]");
    const kindBox = box(kind);
    const x = (kindBox.left + kindBox.right) / 2;
    const y = (kindBox.top + kindBox.bottom) / 2;
    const drawn = document.elementFromPoint(x, y);
    const lastCell = table.querySelector("tbody tr td:last-child");
    seen.scrolled = {
      left: wrapper.scrollLeft,
      kind: kindBox,
      kindDrawn: !!drawn && kind.contains(drawn),
      drawn: drawn && drawn.tagName + "." + drawn.className + ":" + drawn.textContent.trim().slice(0, 30),
      last: box(lastCell)
    };
    wrapper.scrollLeft = 0;

    // Each row's kind (a second currency's row says it to a screen reader
    // only) and what its cells are painted on: a cell without a background
    // of its own shows the next one behind it.
    const painted = (node) => {
      const background = getComputedStyle(node).backgroundColor;
      return background === "rgba(0, 0, 0, 0)" && node.parentElement ? painted(node.parentElement) : background;
    };
    seen.bands = Array.from(table.querySelectorAll("tbody tr")).map((row) => ({
      kind: row.querySelector("th").textContent.trim(),
      backgrounds: Array.from(new Set(Array.from(row.children, painted)))
    }));

    // The figures that keep their colour while a recount dims them. The page
    // sets the class on the body and on the account line; no transition runs.
    const figures = Array.from(document.querySelectorAll("#import-books tbody th, #import-books tbody td, [data-role=mapping-cash] b"));
    const dims = [table.tBodies[0], ...document.querySelectorAll("[data-role=mapping-cash] > span:first-child")];
    const colours = () => figures.map((figure) => getComputedStyle(figure).color);
    const fresh = colours();
    dims.forEach((node) => node.classList.add("stale-value"));
    const stale = colours();
    dims.forEach((node) => node.classList.remove("stale-value"));
    seen.undimmed = figures.filter((_figure, i) => fresh[i] === stale[i]).map((figure) => figure.textContent.trim());

    seen.lines = Array.from(document.querySelectorAll("[data-role=mapping-cash]")).map((line) => {
      const source = line.closest(".source");
      const figure = line.querySelector("b");
      return {
        text: line.textContent.trim(),
        line: box(line),
        figure: figure && box(figure),
        source: box(source),
        sourceOverflow: source.scrollWidth - source.clientWidth,
        row: box(line.closest(".mapping-row"))
      };
    });
    seen.longAccount = seen.lines.some((l) => l.text && document.body.textContent.includes(account));
    return seen;
  }, args.account);
}

function check(seen, width) {
  if (!seen) return ["no table „Was die Bestätigung bucht“"];
  const errors = [];
  if (seen.overflowing.length > 0) errors.push("cells overflow: " + seen.overflowing.join(" | "));
  if (seen.wrapper.right > seen.section.right + 0.5)
    errors.push("the table's frame leaves its section: " + seen.wrapper.right + " > " + seen.section.right);
  const kinds = Map.groupBy(seen.bands, (row) => row.kind);
  if (!Array.from(kinds.values()).some((rows) => rows.length > 1))
    errors.push("no kind has two rows, so the band is not measured");
  let above = null;
  for (const [kind, rows] of kinds) {
    const drawn = Array.from(new Set(rows.flatMap((row) => row.backgrounds)));
    if (drawn.length !== 1) errors.push("the rows of " + kind + " are not one band: " + drawn.join(" | "));
    if (drawn[0] === above) errors.push(kind + " has the band of the kind above it: " + above);
    above = drawn[0];
  }
  if (seen.undimmed.length > 0)
    errors.push("figures that do not dim while they are counted again: " + seen.undimmed.join(" | "));
  if (seen.lines.length < 2) errors.push("fewer than two account lines, so the case is not measured");
  if (!seen.longAccount) errors.push("the long account name is not on the page");

  for (const l of seen.lines) {
    if (l.line.right > l.source.right + 0.5 || (l.figure && l.figure.right > l.source.right + 0.5))
      errors.push("the line „" + l.text + "“ leaves its name cell: " + JSON.stringify(l));
    if (l.sourceOverflow > 1) errors.push("the name cell of „" + l.text + "“ overflows by " + l.sourceOverflow);
    if (l.row.right > seen.viewport) errors.push("the mapping row of „" + l.text + "“ leaves the page");
  }

  if (width >= 1000) {
    if (seen.scroll.width > seen.scroll.client + 1)
      errors.push("the table scrolls at the desk: " + seen.scroll.width + " > " + seen.scroll.client);
  } else {
    if (seen.scroll.width <= seen.scroll.client)
      errors.push("the table does not scroll inside its frame, so the case is not measured");
    if (seen.scrolled.left <= 0) errors.push("the frame did not scroll");
    if (Math.abs(seen.scrolled.kind.left - seen.wrapper.left) > 2)
      errors.push("scrolled, the kind column left the frame's edge: " + JSON.stringify(seen.scrolled.kind));
    if (!seen.scrolled.kindDrawn) errors.push("scrolled, the kind column is drawn under the figures: " + seen.scrolled.drawn + " at " + JSON.stringify(seen.scrolled.kind) + " in " + JSON.stringify(seen.wrapper));
    if (seen.scrolled.last.right > seen.wrapper.right + 1)
      errors.push("scrolled to its end, the last column ends outside the frame");
  }
  return errors;
}

// The refused rows, at the note's own size.
async function refusedRows(page, report) {
  const size = await page.$eval("[data-role='parser-warnings'] pre", (rows) => getComputedStyle(rows).fontSize);
  if (size !== "12px") report("the refused rows read at " + size);
}

// --- the bookings with another amount -----------------------------------------------

async function correction(page, report) {
  const colours = { muted: await token(page, "--color-text-muted"), text: await token(page, "--color-text") };
  const seen = await page.evaluate((colours) => {
    const wrong = [];
    const phone = window.innerWidth < 600;
    const box = (node) => node.getBoundingClientRect();
    const shown = (node) => node.getClientRects().length > 0;
    const table = document.querySelector("#import-correction-table");
    const frame = document.querySelector("#import-correction-table-wrapper");
    const rows = document.querySelector("#import-correction-phone-rows");
    if (shown(frame) === phone) wrong.push("the table is " + (phone ? "in view" : "hidden"));
    if (shown(rows) !== phone) wrong.push("the rows of two lines are " + (phone ? "hidden" : "in view"));

    if (!phone) {
      if (frame.scrollWidth > frame.clientWidth) wrong.push("the table scrolls: " + frame.scrollWidth + " in " + frame.clientWidth);
      if (box(table).width < frame.clientWidth - 1) wrong.push("the table does not fill its frame");
      // The rows of the accounts: a depot that asks for nothing stands in
      // the cash rows' columns.
      const accounts = Array.from(document.querySelectorAll("[id^='mapping-cash-'], [id^='mapping-depot-']"));
      const depot = document.querySelector(".mapping-row.depot");
      if (!depot || depot.querySelector("select")) wrong.push("no depot row that asks for nothing");
      const columns = new Set(accounts.map((row) => Math.round(box(row.children[1]).left)));
      if (accounts.length < 3 || columns.size !== 1) wrong.push("the accounts' choices start at " + Array.from(columns).join(", "));
    }

    const states = Array.from((phone ? rows : frame).querySelectorAll(".import-correction__state"));
    const kept = states.filter((state) => state.classList.contains("import-correction__state--kept"));
    if (kept.length !== 1 || states.length !== 2) wrong.push(states.length + " states, " + kept.length + " kept");
    for (const state of states) {
      const s = getComputedStyle(state);
      const name = kept.includes(state) ? "kept" : "found";
      if (s.fontSize !== "12px") wrong.push("the " + name + " line's state reads at " + s.fontSize);
      if (s.color !== (name === "kept" ? colours.text : colours.muted)) wrong.push("the " + name + " line's state is " + s.color);
      if (phone) {
        const row = state.closest(".phone-row");
        const r = getComputedStyle(row);
        const room = row.clientWidth - parseFloat(r.paddingLeft) - parseFloat(r.paddingRight);
        if (box(state).width < room - 1) wrong.push("the " + name + " line's state is " + box(state).width + " px wide in " + room);
      }
    }
    return wrong;
  }, colours);
  seen.forEach(report);
}

// The correction's dialog: a narrow modal, on a phone a sheet on the bottom
// edge with its confirm first.
async function correctionDialog(page, report) {
  const seen = await page.evaluate(() => {
    const wrong = [];
    const box = (selector) => document.querySelector("#import-correction-dialog" + selector).getBoundingClientRect();
    const dialog = box("");
    if (window.innerWidth >= 600) {
      if (dialog.width > 460) wrong.push("the dialog is " + dialog.width + " px wide");
      return wrong;
    }
    if (dialog.left !== 0 || dialog.width !== window.innerWidth || Math.abs(dialog.bottom - window.innerHeight) > 1)
      wrong.push("the dialog is no sheet on the bottom edge: " + JSON.stringify(dialog));
    const confirm = box(" #import-correction-confirm");
    const cancel = box(" [data-role='import-correction-cancel']");
    if (confirm.bottom > cancel.top) wrong.push("the confirm does not stand above „Abbrechen“");
    if (confirm.left !== cancel.left || confirm.width !== cancel.width) wrong.push("the dialog's buttons are not one width");
    return wrong;
  });
  seen.forEach(report);
}

// --- the picker by keyboard ----------------------------------------------------------

const STEP = "#import-security-mapping";
const LIST = "#import-plain-creates";
const REMAP = ".mapping-remap";

// Presses each key in the card group `group` and reports where the focus,
// or the choice, is not what it should be. The first card has the focus.
async function browse(page, report, group) {
  const read = () =>
    page.$$eval(group + " input[type=radio]", (cards) => ({
      focus: cards.indexOf(document.activeElement),
      checked: cards.findIndex((card) => card.checked),
      count: cards.length
    }));
  const start = await read();
  if (start.count !== 3 || start.focus !== 0) return report(group + " starts at " + JSON.stringify(start));
  for (const [key, focus] of [
    ["ArrowDown", 1],
    ["ArrowRight", 2],
    ["ArrowDown", 0],
    ["ArrowUp", 2],
    ["ArrowLeft", 1],
    ["Home", 0],
    ["End", 2],
    ["ArrowUp", 1]
  ]) {
    await page.keyboard.press(key);
    const now = await read();
    if (now.focus !== focus || now.checked !== start.checked)
      report(group + ", " + key + ": the focus on card " + now.focus + ", card " + now.checked + " chosen");
  }
}

// The room between the picker's search field and its cards, and the status
// region's own height.
function pickerGap(page) {
  return page.$eval(LIST + " " + REMAP, (remap) => {
    const field = remap.querySelector(".search-field").getBoundingClientRect();
    const cards = remap.querySelector(".merge-targets").getBoundingClientRect();
    const status = remap.querySelector("[data-role='remap-status']").getBoundingClientRect();
    return { gap: cards.top - field.bottom, rowGap: parseFloat(getComputedStyle(remap).rowGap), top: status.top - field.bottom, height: status.height };
  });
}

// Searches for `words`, sent once the typing rests, and waits for `arrived`,
// which the page must not show before the answer.
async function search(page, words, arrived) {
  await page.fill(LIST + " input[type=search]", words);
  await page.waitForSelector(LIST + " " + arrived, { state: "attached" });
  await settled(page);
}

async function picker(page, report) {
  const focused = () => page.evaluate(() => document.activeElement.outerHTML.slice(0, 120));
  const arrives = (selector) =>
    page.waitForFunction((selector) => document.activeElement.matches(selector), selector, { timeout: 3000 }).then(
      () => true,
      () => false
    );
  const listOpen = () => page.$eval(LIST, (list) => list.open);
  if (await page.evaluate((step) => document.activeElement.matches(step + " *"), STEP)) report("at rest the focus is on " + (await focused()));

  // The candidates of the security to decide on; the account first, so that
  // from here on nothing but the keyboard's own rule holds the confirm.
  const account = await page.$eval("[id^='mapping-cash-'] option[value^='existing:']", (option) => option.value);
  await page.selectOption("[id^='mapping-cash-'] select", account);
  await settled(page);
  const decision = STEP + " fieldset[id^='decision-cards']";
  await page.focus(decision + " input[type=radio]");
  await browse(page, report, decision);
  await page.keyboard.press("Enter");
  await page.waitForSelector(decision + " .merge-target.is-on");
  await page.waitForSelector("#pp-import-confirm:enabled");
  await settled(page);

  await page.click(LIST + " > summary");
  await page.focus(LIST + " .mapping-row button");
  await page.keyboard.press("Enter");
  await page.waitForSelector(LIST + " " + REMAP);
  if (!(await arrives(LIST + " " + REMAP + " input[type=search]"))) report("the picker opens with the focus on " + (await focused()));

  const rest = await pickerGap(page);
  if (Math.abs(rest.gap - rest.rowGap) > 0.5) report("at rest the picker's status takes room: " + JSON.stringify(rest));
  await search(page, "Water Works", "[data-role='remap-cut']");
  const cut = await pickerGap(page);
  if (cut.height < 10 || cut.gap < cut.height + 2 * cut.rowGap - 0.5) report("the line that says the list is cut takes no row: " + JSON.stringify(cut));
  await search(page, "Larkspur", REMAP + " .merge-target[data-id]:has-text('Larkspur Rail AG')");
  const counted = await pickerGap(page);
  if (Math.abs(counted.gap - counted.rowGap) > 0.5) report("the picker's count takes room: " + JSON.stringify(counted));
  if (!(await listOpen())) report("the list of new securities closed on a search");
  await page.keyboard.press("Enter");
  await settled(page);
  if (await page.$(".import-done")) return report("Enter in the search confirmed the import");
  if (!(await arrives(LIST + " " + REMAP + " input[type=search]"))) report("after Enter in the search the focus is on " + (await focused()));

  await page.keyboard.press("Tab");
  await browse(page, report, LIST + " fieldset.merge-targets");
  await page.keyboard.press("Enter");
  await page.waitForSelector(LIST + " " + REMAP, { state: "detached" });
  await settled(page);
  if (await page.$(".import-done")) return report("Enter on a card confirmed the import");
  if (!(await arrives(LIST + " .mapping-row button"))) report("after the pick the focus is on " + (await focused()));
  if (!(await listOpen())) report("the list of new securities closed on the pick");
}

// The confirm, and the done page's second action beside its first.
async function donePage(page, report) {
  await page.click("#pp-import-confirm");
  await page.waitForSelector(".import-done");
  await settled(page);
  const border = await token(page, "--color-border");
  const seen = await page.evaluate((border) => {
    const [first, second] = [".button-primary", "a.button-secondary"].map((kind) => document.querySelector(".import-done .actions " + kind));
    const s = getComputedStyle(second);
    const [a, b] = [first, second].map((node) => node.getBoundingClientRect());
    const wrong = [];
    if (s.backgroundColor !== "rgba(0, 0, 0, 0)") wrong.push("the second action is filled with " + s.backgroundColor);
    if (s.borderTopWidth !== "1px" || s.borderTopStyle !== "solid" || s.borderTopColor !== border)
      wrong.push("the second action's border is " + s.borderTop);
    if (b.height !== 34 || a.height !== b.height || a.top !== b.top)
      wrong.push("the second action is " + b.height + " px tall at " + b.top + " beside " + a.height + " at " + a.top);
    // In a row the primary stretches it; on its own it keeps its height.
    second.style.alignSelf = "start";
    const alone = second.getBoundingClientRect().height;
    second.style.alignSelf = "";
    if (alone < 34) wrong.push("on its own the second action is " + alone + " px tall");
    const range = document.createRange();
    range.selectNodeContents(second);
    const words = range.getBoundingClientRect();
    const off = Math.max(Math.abs(words.left + words.right - b.left - b.right), Math.abs(words.top + words.bottom - b.top - b.bottom)) / 2;
    if (off > 1) wrong.push("the second action's words stand " + off + " px off its middle");
    if (s.textDecorationLine !== "none") wrong.push("the second action is drawn as a link: " + s.textDecorationLine);
    // Tax's "Cancel" is the outline beside a `.button`, and keeps its size.
    const sizes = ["button", "button button-secondary"].map((kind) => {
      const probe = document.createElement("button");
      probe.className = kind;
      probe.textContent = "Abbrechen";
      document.body.appendChild(probe);
      const { width, height } = probe.getBoundingClientRect();
      const { backgroundColor } = getComputedStyle(probe);
      probe.remove();
      return { size: width + " x " + height, backgroundColor };
    });
    if (sizes[0].size !== sizes[1].size) wrong.push("an outline `.button` is " + sizes[1].size + " px beside one of " + sizes[0].size);
    if (sizes[1].backgroundColor !== "rgba(0, 0, 0, 0)") wrong.push("an outline `.button` is filled with " + sizes[1].backgroundColor);
    return wrong;
  }, border);
  seen.forEach(report);
  const second = ".import-done .actions a.button-secondary";
  await page.hover(second);
  await drawn(page);
  const hover = await token(page, "--color-hover");
  const under = await page.$eval(second, (node) => getComputedStyle(node).backgroundColor);
  if (under !== hover) report("under the pointer the second action is " + under + ", not " + hover);
  await cashCard(page, report, ".import-done");
}

// --- the walk ------------------------------------------------------------------------

// Drops `file` in a window of its own and runs `read` on the page.
async function visitWith(browser, width, file, read) {
  const window = await context(browser, width, "de");
  const page = await window.newPage();
  await step(file, width + " px", async (report) => {
    await drop(page, file);
    await read(page, report);
  });
  await leave(window);
}

(async () => {
  const browser = await launchChromium();
  try {
    for (const width of [1200, 390]) {
      await visitWith(browser, width, "amounts", async (page, report) => {
        await eachFont(page, async (font) => {
          const inFont = (finding) => report("in " + font.name + ": " + finding);
          check(await measure(page), width).forEach(inFont);
          await phoneShape(page, inFont, ["[data-role='parser-warnings']"]);
          await cashCard(page, inFont, ".import-stats");
        });
        await refusedRows(page, report);
      });
      await visitWith(browser, width, "correction", async (page, report) => {
        const notes = ["#import-correction .data-note", "[data-role='mapping-unseen-name']", "[data-role='unmatched-config']"];
        const both = (read) => eachFont(page, (font) => read((finding) => report("in " + font.name + ": " + finding)));
        await both(async (inFont) => {
          await phoneShape(page, inFont, notes);
          await correction(page, inFont);
        });
        await page.click("#import-correction-open");
        await page.waitForSelector("#import-correction-dialog[open]");
        await settled(page);
        await both((inFont) => correctionDialog(page, inFont));
      });
    }
    await visitWith(browser, 1200, "picker", async (page, report) => {
      const { height } = page.viewportSize();
      await page.setViewportSize({ width: 390, height });
      await phoneShape(page, (finding) => report("at 390 px: " + finding), ["[data-role='mapping-ambiguous']"]);
      await page.setViewportSize({ width: 1200, height });
      await picker(page, report);
      await donePage(page, report);
    });
    process.stdout.write(JSON.stringify(found) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
