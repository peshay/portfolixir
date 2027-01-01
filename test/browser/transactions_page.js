// The transactions page in a real Chromium, driven by
// test/browser/transactions_page_test.exs, which boots the endpoint, seeds a
// synthetic history and passes, as JSON in the only argument, the base URL,
// the cash account to narrow the history to, the bookings to open and to
// delete, and the sale to type in. The history is longer than two loads. LiveViewTest runs no client script and
// lays nothing out, so where the focus goes, what stays open while the
// operator types and what a table shows at its width is read here.
//
// One page, loaded once in German, whose headings are the longer ones.
// Prints one JSON object on stdout: per question what breaks it, [] each when
// all hold; the exit status is 0 either way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");

const args = JSON.parse(process.argv[2]);
const HEADING = "transaction-history-heading";
const RESULT = "#transactions-result .data-note";

function nextFrame(page) {
  return page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));
}

// Gives the page `linesOf(cell)`: how many lines its text stands on. Boxes on
// one line share its middle, so a figure's small currency, which starts a
// little lower, counts with its figure.
function countLines() {
  window.linesOf = (cell) => {
    const range = document.createRange();
    range.selectNodeContents(cell);
    const boxes = [...range.getClientRects()].filter((r) => r.width > 0 && r.height > 0);
    let lines = 0;
    let bottom = -Infinity;
    for (const r of boxes.sort((a, b) => a.top - b.top)) {
      if ((r.top + r.bottom) / 2 < bottom) continue;
      lines += 1;
      bottom = r.bottom;
    }
    return lines;
  };
}

// Closes a dialog with `close` and waits until it has left the page.
async function closed(page, dialog, close) {
  await close();
  await page.waitForSelector(dialog, { state: "detached" });
  await nextFrame(page);
}

// Empties the page's result slot: a dialog that closes scrolls to the result
// on the page, an earlier one as well.
async function dismissed(page) {
  if (!(await page.$(RESULT))) return;
  await page.click("#transactions-result .inline-result__dismiss");
  await page.waitForSelector(RESULT, { state: "detached" });
}

// The element that has the focus, by id: whether it is drawn, whether it
// stands below the sticky top bar and inside the window, and how far the
// page is scrolled.
function focused(page, selector = null) {
  return page.evaluate((selector) => {
    const element = selector ? document.querySelector(selector) : document.activeElement;
    if (!element) return { id: null };
    const box = element.getBoundingClientRect();
    const bar = document.querySelector(".topbar").getBoundingClientRect().bottom;
    return {
      id: element.id || element.tagName.toLowerCase(),
      drawn: box.width > 0 && box.height > 0,
      inView: box.top >= bar && box.bottom <= window.innerHeight,
      scroll: window.scrollY
    };
  }, selector);
}

// --- The history (issue 1084, issue 913) -----------------------------------

// The table at its width: how far it reaches past its wrapper, the cells of
// `figures`, `short` and `names` (each column's place, by its heading) that
// take more than one line, the figures that do not end where their column
// does, the names' cells under twelve characters wide, and the cells of the
// last column of figures that stand outside the wrapper. The first row's kind
// reads "Cash transfer" meanwhile: the German kinds have one word, no place
// to break, and some English ones have two.
function history(page, columns) {
  return page.evaluate((columns) => {
    const table = document.querySelector("#transaction-list");
    const wrapper = table.closest(".data-table-wrapper");
    const range = document.createRange();
    const drawn = (cell) => {
      range.selectNodeContents(cell);
      return [...range.getClientRects()].filter((r) => r.width > 0 && r.height > 0);
    };
    const heads = [...table.querySelectorAll("thead th")];
    const place = (name) => {
      const at = heads.findIndex((th) => th.textContent.trim().startsWith(name));
      if (at < 0) throw new Error("no column " + name);
      return at;
    };
    const rows = [...table.querySelectorAll("tbody tr[data-transaction]")];
    const cells = (names) => names.flatMap((name) => rows.map((row) => row.children[place(name)]));
    const text = (cell) => cell.textContent.trim().replace(/\s+/g, " ");
    const inset = (cell) => {
      const style = getComputedStyle(cell);
      return cell.getBoundingClientRect().right - parseFloat(style.paddingRight) - parseFloat(style.borderRightWidth);
    };
    const figures = [...columns.figures.map((name) => heads[place(name)]), ...cells(columns.figures)];
    const ruler = cells(columns.names)[0].appendChild(document.createElement("div"));
    ruler.style.width = "12ch";
    const twelve = ruler.getBoundingClientRect().width;
    ruler.remove();
    const last = columns.figures[columns.figures.length - 1];
    const edge = wrapper.getBoundingClientRect().right;
    const words = document.createTreeWalker(cells(["Typ"])[0], NodeFilter.SHOW_TEXT);
    while (words.nextNode().data.trim() === "");
    const kind = words.currentNode.data;
    words.currentNode.data = "Cash transfer";
    const found = {
      past: wrapper.scrollWidth - wrapper.clientWidth,
      broken: [...cells(columns.figures), ...cells(columns.short)].filter((c) => linesOf(c) > 1).map(text),
      wrapped: cells(columns.names).filter((c) => linesOf(c) > 1).length,
      ragged: figures
        .filter((c) => text(c) !== "")
        .filter((c) => Math.abs(Math.max(...drawn(c).map((r) => r.right)) - inset(c)) > 1)
        .map(text),
      squeezed: cells(columns.names).filter((c) => c.getBoundingClientRect().width < twelve - 0.5).length,
      outside: [heads[place(last)], ...cells([last])].filter((c) => c.getBoundingClientRect().right > edge + 0.5).map(text)
    };
    words.currentNode.data = kind;
    return found;
  }, columns);
}

// At 1200 px, over every account and narrowed to one, whose balance then
// stands in a column of its own.
async function historyFits(page) {
  const errors = [];
  const columns = {
    figures: ["Stückzahl", "Preis", "Betrag"],
    short: ["Datum", "Typ"],
    names: ["Wertpapier", "Konto"]
  };
  const read = (where, columns) =>
    eachFont(page, async (font) => {
      const m = await history(page, columns);
      const label = where + " in " + font.name + ": ";
      if (m.past > 0) errors.push(label + "the table reaches " + m.past + " px past its wrapper");
      if (m.broken.length > 0) errors.push(label + "broken over two lines: " + m.broken.join(" | "));
      if (m.wrapped === 0) errors.push(label + "no name wraps, so nothing is shown to make room");
      if (m.ragged.length > 0) errors.push(label + "not at its column's right edge: " + m.ragged.join(" | "));
    });
  await read("every account", columns);

  const chip = "#transaction-chips [phx-value-family='account'][phx-value-option='" + args.cash_account_id + "']";
  await page.click(chip);
  await page.waitForSelector("#transaction-list td[data-role='running-balance']");
  const withBalance = { ...columns, figures: [...columns.figures, "Saldo"] };
  await read("one account", withBalance);

  // In a box narrower than the table, which then scrolls, a figure, a date
  // and a kind still stand on one line, a name keeps twelve characters, and
  // the balance stays in view.
  const box = (width) =>
    page.evaluate((width) => {
      document.querySelector("#transaction-list").closest(".data-table-wrapper").style.width = width;
    }, width);
  await box("480px");
  await eachFont(page, async (font) => {
    const m = await history(page, withBalance);
    const label = "in a box of 480 px in " + font.name + ": ";
    if (m.past <= 0) errors.push(label + "the table fits, so nothing is shown to scroll");
    if (m.broken.length > 0) errors.push(label + "broken over two lines: " + m.broken.join(" | "));
    if (m.squeezed > 0) errors.push(label + m.squeezed + " names under twelve characters wide");
    if (m.outside.length > 0) errors.push(label + "the balance scrolls out of view: " + m.outside.join(" | "));
  });
  await box("");
  await page.click(chip);
  await page.waitForSelector("#transaction-list td[data-role='running-balance']", { state: "detached" });
  return errors;
}

// --- The booking drawer ----------------------------------------------------

async function type(page, field, value) {
  await page.fill("#transaction-form [name='transaction[" + field + "]']", value);
}

async function choose(page, field, value) {
  await page.selectOption("#transaction-form [name='transaction[" + field + "]']", value);
}

const costsOpen = (page) => page.evaluate(() => document.querySelector("#transaction-costs").open);

// Types a figure into `field` key by key and waits for the server's answer
// to it, the preview's lots, which the figure changes.
async function answered(page, action, lots) {
  await action();
  await page.waitForFunction(
    (lots) => document.querySelectorAll("#sell-lot-preview-table tbody tr").length === lots,
    lots
  );
  await nextFrame(page);
}

// Types a sale into the drawer: the costs, once opened by the operator or by
// a refused fee, stay open while the next figure is typed (issue 869).
async function costsStayOpen(page) {
  const errors = [];
  await page.click("#open-booking");
  await page.waitForSelector("#booking-drawer[open]");
  await choose(page, "type", "sell");
  await type(page, "date", args.sale.date);
  await choose(page, "securities_account_id", String(args.sale.depot_id));
  await choose(page, "security_id", String(args.sale.security_id));
  await answered(page, () => type(page, "quantity", args.sale.one_lot), 1);
  await answered(page, () => type(page, "price", args.sale.price), 1);
  if (await costsOpen(page)) errors.push("the costs stand open before anyone opened them");

  await page.click("#transaction-costs > summary");
  await answered(page, () => type(page, "quantity", args.sale.two_lots), 2);
  if (!(await costsOpen(page))) errors.push("opened by hand, the costs fold when the quantity is typed");

  await page.click("#transaction-costs > summary");
  await answered(page, () => type(page, "quantity", args.sale.one_lot), 1);
  if (await costsOpen(page)) errors.push("folded by hand, the costs open when the quantity is typed");

  // Typed, folded away and refused: the refusal opens the costs again.
  await page.click("#transaction-costs > summary");
  await type(page, "fees", "1.664");
  await page.click("#transaction-costs > summary");
  await page.click("#transaction-form button[type='submit']");
  await page.waitForSelector("#tx-error-fees", { state: "attached" });
  if (!(await costsOpen(page))) errors.push("a refused fee does not open the costs");
  await type(page, "fees", "1,66");
  await answered(page, () => type(page, "quantity", args.sale.two_lots), 2);
  if (!(await costsOpen(page))) errors.push("after a refused fee, the costs fold when the operator types on");
  return errors;
}

// The lots the sale closes, in the drawer beside the history (Sprint 22
// R10): the table fits its wrapper, so the gross gain is not cut off; a
// figure stands on one line with its currency, for which the headings wrap.
async function lotsFit(page) {
  const errors = [];
  await eachFont(page, async (font) => {
    const m = await page.evaluate(() => {
      const table = document.querySelector("#sell-lot-preview-table");
      const wrapper = table.closest(".data-table-wrapper");
      const right = wrapper.getBoundingClientRect().right;
      const text = (cell) => cell.textContent.trim().replace(/\s+/g, " ");
      const rows = [...table.querySelectorAll("tr")];
      return {
        past: wrapper.scrollWidth - wrapper.clientWidth,
        cut: rows.map((row) => row.lastElementChild).filter((c) => c.getBoundingClientRect().right > right + 0.5).map(text),
        broken: [...table.querySelectorAll("tbody td")].filter((c) => linesOf(c) > 1).map(text)
      };
    });
    const label = "in " + font.name + ": ";
    if (m.past > 0 || m.cut.length > 0) {
      errors.push(label + "the table reaches " + m.past + " px past its wrapper and cuts " + m.cut.join(" | "));
    }
    if (m.broken.length > 0) errors.push(label + "broken over two lines: " + m.broken.join(" | "));
  });
  return errors;
}

// --- The focus after a dialog (issue 912; WCAG 2.4.3, 2.4.11) --------------

// Opens the menu of the booking `id` on the row shown at this width and
// chooses `item` ("edit" or "delete"); answers when `dialog` stands open.
async function openFromRow(page, kebab, id, item, dialog) {
  await page.click("#" + kebab);
  await page.click("#tx-" + item + "-" + id);
  await page.waitForSelector(dialog + "[open]");
  await nextFrame(page);
}

async function focusReturns(page) {
  const errors = [];
  const expect = async (label, id) => {
    const now = await focused(page);
    if (now.id !== id || !now.drawn) errors.push(label + ": the focus is on " + JSON.stringify(now) + ", not on " + id);
    else if (!now.inView) errors.push(label + ": " + id + " is out of view or under the top bar");
    return now;
  };
  const deleteDialog = "#booking-delete-dialog";
  const drawer = "#booking-drawer";
  const escape = () => page.keyboard.press("Escape");

  for (const [width, prefix] of [[1200, "tx-kebab-"], [390, "tx-phone-kebab-"]]) {
    await page.setViewportSize({ width, height: 700 });
    await nextFrame(page);
    const kebab = prefix + args.kept_id;
    const at = "at " + width + " px, ";
    await dismissed(page);

    // The row in view: the focus comes back to it and the page stays put.
    await openFromRow(page, kebab, args.kept_id, "delete", deleteDialog);
    const before = await page.evaluate(() => window.scrollY);
    await closed(page, deleteDialog, escape);
    const after = await expect(at + "the delete dialog cancelled", kebab);
    if (after.scroll !== before) errors.push(at + "closing the dialog scrolls the page by " + (after.scroll - before) + " px");

    await openFromRow(page, kebab, args.kept_id, "edit", drawer);
    await closed(page, drawer, () => page.click("#booking-cancel"));
    await expect(at + "the drawer cancelled", kebab);

    // The page scrolled past the row meanwhile: it is brought back below the
    // sticky top bar.
    await openFromRow(page, kebab, args.kept_id, "delete", deleteDialog);
    await page.evaluate((id) => {
      const top = document.getElementById(id).getBoundingClientRect().top;
      window.scrollBy({ top: top + 40, behavior: "instant" });
    }, kebab);
    await closed(page, deleteDialog, escape);
    await expect(at + "the row scrolled away", kebab);

    // The deleted booking has no row left: the heading takes the focus, and
    // the result stands in view.
    const gone = args.deleted_ids.pop();
    await openFromRow(page, prefix + gone, gone, "delete", deleteDialog);
    await closed(page, deleteDialog, () => page.click("#booking-delete-confirm"));
    await expect(at + "the booking deleted", HEADING);
    const result = await focused(page, RESULT);
    if (!result.inView) errors.push(at + "the booking deleted: the result is out of view " + JSON.stringify(result));
  }

  // The focus moves only when it went with the dialog: beside the drawer the
  // operator may work on the page, and closing it does not take them away.
  await page.setViewportSize({ width: 1200, height: 700 });
  await openFromRow(page, "tx-kebab-" + args.kept_id, args.kept_id, "edit", drawer);
  await page.focus("#tx-column-toggle");
  await closed(page, drawer, () => page.evaluate(() => document.querySelector("#booking-cancel").click()));
  const kept = await focused(page);
  if (kept.id !== "tx-column-toggle") errors.push("closing the drawer takes the focus from the page to " + kept.id);
  return errors;
}

// --- The next bookings (issue 1517; WCAG 2.4.3) -----------------------------

// The button under the list, pressed with the keyboard, on the table and on
// the phone's rows: the focus goes to the first booking the load brought,
// which stands where the button stood, so the page does not move; the last
// load takes the button with it.
async function nextBookings(page) {
  const errors = [];
  const foot = "#transaction-history-more";
  for (const [width, prefix] of [[1200, "tx-kebab-"], [390, "tx-phone-kebab-"]]) {
    await page.setViewportSize({ width, height: 700 });
    await nextFrame(page);
    const at = "at " + width + " px: ";
    const kebabs = () =>
      page.evaluate((prefix) => [...document.querySelectorAll("[id^='" + prefix + "']")].map((e) => e.id), prefix);
    const before = await kebabs();
    const button = page.locator(foot + " button");
    await button.scrollIntoViewIfNeeded();
    await button.focus();
    const placed = await page.evaluate((foot) => {
      const parts = [...document.querySelectorAll(foot + " p, " + foot + " button")].map((e) => e.getBoundingClientRect());
      return {
        scroll: window.scrollY,
        outside: parts.filter((b) => b.left < 0 || b.right > document.documentElement.clientWidth).length
      };
    }, foot);
    if (placed.outside > 0) errors.push(at + "the count or the button reaches out of the page");

    await page.keyboard.press("Enter");
    await page.waitForFunction(
      ([prefix, count]) => document.querySelectorAll("[id^='" + prefix + "']").length > count,
      [prefix, before.length]
    );
    await nextFrame(page);
    await nextFrame(page);
    const after = await kebabs();
    const now = await focused(page);
    const first = after[before.length];
    if (now.id !== first || !now.drawn || !now.inView) {
      errors.push(at + "the focus is on " + JSON.stringify(now) + ", not in view on " + first);
    }
    if (now.scroll !== placed.scroll) errors.push(at + "the load scrolls the page by " + (now.scroll - placed.scroll) + " px");

    const line = (await page.textContent(foot + " [role='status']")).trim();
    if (!line.startsWith(after.length + " von ")) errors.push(at + after.length + " bookings stand over „" + line + "“");
    const left = (await button.count()) > 0;
    if (left !== (width === 1200)) errors.push(at + "the button " + (left ? "stays" : "is gone") + " under „" + line + "“");
  }
  return errors;
}

// --- Typing in a dialog (WCAG 3.2.2) ----------------------------------------

// A quantity typed key by key into the booking drawer, beside the history and
// as the phone's sheet: the server answers each key with a patch, which must
// leave the focus in the field and the field where it stands.
async function typingStays(page) {
  const errors = [];
  for (const width of [1200, 390]) {
    await page.setViewportSize({ width, height: 700 });
    await nextFrame(page);
    await page.click("#open-booking");
    await page.waitForSelector("#booking-drawer[open]");
    await choose(page, "type", "buy");
    const field = "#transaction-form [name='transaction[quantity]']";
    await page.click(field);
    const read = () =>
      page.evaluate((field) => {
        const input = document.querySelector(field);
        const has = document.activeElement;
        return {
          value: input.value,
          focus: has === input ? null : has.getAttribute("aria-label") || has.id || has.tagName,
          top: input.getBoundingClientRect().top
        };
      }, field);
    const before = await read();
    for (const key of "125") {
      await page.keyboard.type(key);
      await nextFrame(page);
      await page.waitForFunction(() => !document.querySelector("#transaction-form.phx-change-loading"));
      await nextFrame(page);
    }
    const after = await read();
    const at = "at " + width + " px: ";
    if (after.value !== "125") errors.push(at + "typed 125, the quantity holds „" + after.value + "“");
    if (after.focus) errors.push(at + "the focus leaves the quantity for „" + after.focus + "“");
    if (Math.abs(after.top - before.top) > 1) errors.push(at + "the quantity moves by " + (after.top - before.top) + " px");
    await closed(page, "#booking-drawer", () => page.click("#booking-cancel"));
  }
  return errors;
}

// --- „Weitere Filter“ (WCAG 3.2.2) -------------------------------------------

// The search typed letter by letter into the fold „Weitere Filter“, on the
// page and in the phone's sheet: each letter narrows the history, whose patch
// must neither fold the filters nor take the focus out of the field.
async function filtersStayOpen(page) {
  const errors = [];
  for (const [width, fold] of [[1200, "#transaction-more-filters"], [390, "#sheet-more-filters"]]) {
    await page.setViewportSize({ width, height: 700 });
    await nextFrame(page);
    const at = "at " + width + " px: ";
    if (width < 600) await page.click("#transaction-filter-sheet-toggle");
    await page.click(fold + " > summary");
    await page.click(fold + " [name='filters[query]']");
    await page.keyboard.type("K");
    await page.waitForSelector(fold + " [data-role='more-filters-count']", { state: "attached" });
    await nextFrame(page);
    const now = await page.evaluate((fold) => {
      const details = document.querySelector(fold);
      const field = details.querySelector("[name='filters[query]']");
      return { open: details.open, focused: document.activeElement === field };
    }, fold);
    if (!now.open) errors.push(at + "the first letter folds the filters shut");
    if (!now.focused) errors.push(at + "the first letter takes the focus out of the search");
    if (now.open && now.focused) {
      await page.keyboard.type("estrel");
      const narrowed = await page
        .waitForFunction(() => {
          const rows = [...document.querySelectorAll("#transaction-list tbody tr[data-transaction]")];
          return rows.length > 0 && rows.every((row) => row.textContent.includes("Kestrel NV"));
        }, null, { timeout: 5000 })
        .then(() => true, () => false);
      if (!narrowed) errors.push(at + "the word typed on does not narrow the history");
    }
    if (!now.open) await page.click(fold + " > summary");
    await page.fill(fold + " [name='filters[query]']", "");
    await page.waitForSelector(fold + " [data-role='more-filters-count']", { state: "detached" });
  }
  return errors;
}

(async () => {
  const browser = await launchChromium();
  const broken = {};
  try {
    const page = await browser.newPage({ viewport: { width: 1200, height: 700 } });
    await page.addInitScript(countLines);
    await visit(page, args.base_url + "/transactions?locale=de");
    await settle(page);
    const questions = {
      history: historyFits,
      costs: costsStayOpen,
      lots: lotsFit,
      focus: focusReturns,
      next: nextBookings,
      typing: typingStays,
      filters: filtersStayOpen
    };
    for (const [name, ask] of Object.entries(questions)) {
      broken[name] = await ask(page).catch((error) => [String(error && error.message)]);
      if (name === "lots") await closed(page, "#booking-drawer", () => page.click("#booking-cancel")).catch(() => {});
    }
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(broken) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
