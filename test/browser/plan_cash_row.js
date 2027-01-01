// The plan section's row „Cash-Ziel der Ansicht“ on Classifications at 1200,
// 901 and 390 px (Sprint 37 L1, issue 1531; board
// ux-design-2026-12-05-sprint37, 01 variant A), driven in a real Chromium by
// test/browser/plan_cash_row_test.exs, which boots the endpoint, seeds a
// view with a long name, and passes one JSON argument: the German locale
// cookie, the page with a plan (its archived version's id beside it) and
// the page without one.
//
// In each of the three states the board draws (with a plan, on an archived
// version, without a plan) and at each width the walk measures in Inter and
// in DejaVu Sans (fonts.js): the page never scrolls sideways; the row and
// the section's head, with the long view name, stay inside the section; no
// part of the row leaves it or overlaps another; above 720 px label, field
// and save stand on one line with the note under them, and at 390 px the
// label stands above the field and its save, which share a line; the note
// stands at most 10 px under the control line; at 390 px, under the
// phone's coarse pointer, the field is at least 44 px high and centred on
// its save; the
// plan's table fits its frame (the band around 901 px is the polish list's
// issue 1329, where a draft's cash hint pushed the weights out of view)
// and its rows reach the frame's right edge (at 390 px they ended short of
// it while the phone's rule drew the table as a block);
// on the archived version the plan's fields are disabled and the row's are
// not. Last, at 1200 px, it types a figure into the field and presses
// Enter, as the operator does: the answer names the figure, the table's
// row and the Σ follow, and the focus stays in the field; a blank field
// clears it.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "...", "seen": {...}}; the exit status is 0 either way unless the browser
// itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");

const args = JSON.parse(process.argv[2]);

function measure(page) {
  return page.evaluate(() => {
    const round = (value) => Math.round(value * 10) / 10;
    const box = (node) => {
      if (!node) return null;
      const b = node.getBoundingClientRect();
      return { top: round(b.top), bottom: round(b.bottom), left: round(b.left), right: round(b.right) };
    };
    const form = document.querySelector("#soll-view-cash-form");
    if (!form) return null;
    const section = form.closest("section");
    const input = form.querySelector("#soll-cash-target");
    const label = form.querySelector("label[for=soll-cash-target]");
    const button = form.querySelector("button[type=submit]");
    const wrapper = section.querySelector(".data-table-wrapper");
    const table = section.querySelector(".soll-table");
    const read = section.querySelector("[data-role=soll-cash-read]");
    const weights = Array.from(section.querySelectorAll("#soll-plan-form input[type=number]"));
    const planSave = section.querySelector("#soll-plan-form button[type=submit]");
    return {
      viewport: window.innerWidth,
      scrollWidth: document.documentElement.scrollWidth,
      section: box(section),
      head: box(section.querySelector(".soll-editor__head")),
      scope: box(section.querySelector("[data-role=soll-editor-scope]")),
      scopeText: section.querySelector("[data-role=soll-editor-scope]").textContent.trim(),
      form: box(form),
      formOverflow: form.scrollWidth - form.clientWidth,
      label: box(label),
      labelText: label ? label.textContent.trim() : null,
      labelUnit: label && label.querySelector(".visually-hidden") ? label.querySelector(".visually-hidden").textContent : null,
      labelUnitWidth:
        label && label.querySelector(".visually-hidden")
          ? label.querySelector(".visually-hidden").getBoundingClientRect().width
          : null,
      bar: box(form.querySelector("[data-role=soll-view-cash-bar]")),
      field: box(form.querySelector(".soll-view-cash__field")),
      input: box(input),
      inputDisabled: input.disabled,
      described: (input.getAttribute("aria-describedby") || "").split(" ")[0],
      note: box(form.querySelector("#soll-view-cash-note")),
      button: box(button),
      buttonText: button.textContent.trim(),
      buttonDisabled: button.disabled,
      planSaveText: planSave ? planSave.textContent.trim() : null,
      table: wrapper && { width: wrapper.scrollWidth, client: wrapper.clientWidth, box: box(wrapper) },
      // How far the shortest row of the plan's table ends before the
      // frame's inner right edge.
      rowsShort:
        wrapper && table
          ? round(
              wrapper.getBoundingClientRect().left + wrapper.clientLeft + wrapper.clientWidth -
                Math.min(...Array.from(table.querySelectorAll("tr")).map((row) => row.getBoundingClientRect().right))
            )
          : null,
      cells: table
        ? Array.from(table.querySelectorAll("th, td"))
            .filter((cell) => cell.scrollWidth > cell.clientWidth + 1)
            .map((cell) => cell.textContent.trim().slice(0, 40))
        : [],
      read: read && { text: read.textContent.replace(/\s+/g, " ").trim(), inputs: read.querySelectorAll("input").length },
      sumParts: (section.querySelector("[data-role=soll-sum-parts]") || {}).textContent || null,
      weights: weights.length,
      weightsDisabled: weights.filter((w) => w.disabled).length,
      archivedNote: !!section.querySelector("[data-role=soll-archived-note]"),
      steers: box(section.querySelector("[data-role=soll-empty-steers]")),
      empty: !!section.querySelector("[data-role=soll-empty]")
    };
  });
}

const inside = (inner, outer) => inner.left >= outer.left - 0.5 && inner.right <= outer.right + 0.5;
const sameLine = (a, b) => a.top < b.bottom && b.top < a.bottom;

function check(seen, state, width, font) {
  const at = state + " at " + width + " px in " + font + ": ";
  if (!seen) return [at + "no row „Cash-Ziel der Ansicht“"];
  const errors = [];
  const fail = (text, what) => errors.push(at + text + (what ? " " + JSON.stringify(what) : ""));

  if (seen.scrollWidth > seen.viewport) fail("the page scrolls sideways: " + seen.scrollWidth);
  if (!seen.scopeText.includes(args.view)) fail("the long view name is not in the section's head: " + seen.scopeText);
  if (!inside(seen.scope, seen.section)) fail("the view's name leaves the section", seen.scope);
  if (!inside(seen.form, seen.section)) fail("the row leaves the section", seen.form);
  if (seen.formOverflow > 1) fail("the row's content overflows it by " + seen.formOverflow);
  for (const part of ["label", "field", "input", "button", "note"])
    if (!inside(seen[part], seen.form)) fail("the row's " + part + " leaves the row", seen[part]);
  if (seen.field.right > seen.button.left + 0.5 && sameLine(seen.field, seen.button))
    fail("the field and its save overlap", { field: seen.field, button: seen.button });
  if (seen.note.top < Math.max(seen.button.bottom, seen.field.bottom) - 0.5) fail("the note is not under the controls");
  if (!sameLine(seen.field, seen.button)) fail("the field and its save are not on one line");
  // The note belongs to the line: no farther under it than the panel's own
  // padding (9 px with its border), where the form's grid gap once put 20 px.
  const noteGap = Math.round((seen.note.top - seen.bar.bottom) * 10) / 10;
  if (noteGap > 10) fail("the note stands " + noteGap + " px under the control line");
  // Under a coarse pointer the field is a touch target like its save, and
  // the two stay centred on one line.
  if (width < 600) {
    const height = Math.round((seen.input.bottom - seen.input.top) * 10) / 10;
    if (height < 44) fail("the field is " + height + " px high under a coarse pointer");
    const centre = (b) => (b.top + b.bottom) / 2;
    if (Math.abs(centre(seen.input) - centre(seen.button)) > 1)
      fail("the field and its save are not centred on one line", { input: seen.input, button: seen.button });
  }

  if (width > 720) {
    if (!sameLine(seen.label, seen.field)) fail("the label is not on the field's line", seen.label);
    if (seen.label.right > seen.field.left + 0.5) fail("the label runs into the field");
  } else {
    if (seen.label.bottom > seen.field.top + 0.5) fail("the label is not above the field", seen.label);
  }

  // The label's text with its unit, which only a screen reader is told.
  if (seen.labelText !== "Cash-Ziel der Ansicht in Prozent") fail("the label reads „" + seen.labelText + "“");
  if (seen.labelUnit !== " in Prozent" || seen.labelUnitWidth > 1)
    fail("the label's unit is not hidden from the eye", { unit: seen.labelUnit, width: seen.labelUnitWidth });
  if (seen.buttonText !== "Cash-Ziel speichern") fail("the save reads „" + seen.buttonText + "“");
  if (seen.described !== "soll-view-cash-note") fail("the field is not described by its note");
  if (seen.inputDisabled || seen.buttonDisabled) fail("the row is disabled");

  if (state === "without a plan") {
    if (!seen.empty) fail("not the empty state");
    if (!seen.steers) fail("the empty state does not say what still steers");
    else if (!inside(seen.steers, seen.section)) fail("the sentence leaves the section", seen.steers);
    return errors;
  }

  if (!seen.table) return errors.concat([at + "no plan table"]);
  if (seen.table.width > seen.table.client + 1)
    fail("the plan's table scrolls inside its frame: " + seen.table.width + " > " + seen.table.client);
  if (seen.cells.length > 0) fail("cells overflow: " + seen.cells.join(" | "));
  if (seen.rowsShort > 1) fail("the plan's rows end " + seen.rowsShort + " px short of the frame's right edge");
  if (!seen.read || seen.read.inputs !== 0) fail("no row without a field for the cash target", seen.read);
  else if (seen.read.text !== "Cash-Ziel der Ansicht oben geändert, zählt hier mit 5 %")
    fail("the cash row reads „" + seen.read.text + "“");
  if (seen.sumParts !== "Σ Kategorien 95\u00a0% + Cash-Ziel 5\u00a0%") fail("the Σ row reads „" + seen.sumParts + "“");

  if (state === "on an archived version") {
    if (!seen.archivedNote) fail("not on the archived version");
    if (seen.weights === 0 || seen.weightsDisabled !== seen.weights) fail("the plan's fields are not all disabled");
    if (seen.planSaveText !== null) fail("an archived version offers „" + seen.planSaveText + "“");
  } else {
    if (seen.weightsDisabled !== 0) fail("the active plan's fields are disabled");
    if (seen.planSaveText !== "Plan speichern") fail("the plan's save reads „" + seen.planSaveText + "“");
    if (seen.planSaveText === seen.buttonText) fail("the two saves carry one name");
  }
  return errors;
}

// The operator's own save: a figure and Enter; then a blank field and Enter.
async function saveWithEnter(page) {
  const errors = [];
  const result = () =>
    page.evaluate(() => ({
      note: (document.querySelector("#classifications-result") || {}).textContent.replace(/\s+/g, " ").trim(),
      focus: document.activeElement && document.activeElement.id,
      read: (document.querySelector("[data-role=soll-cash-read] td") || {}).textContent || null,
      sumParts: (document.querySelector("[data-role=soll-sum-parts]") || {}).textContent || null,
      value: document.querySelector("#soll-cash-target").value
    }));

  await page.click("label[for=soll-cash-target]");
  if ((await result()).focus !== "soll-cash-target") errors.push("a click on the label does not reach the field");

  await page.fill("#soll-cash-target", "7");
  await page.keyboard.press("Enter");
  await page.waitForFunction(() =>
    (document.querySelector("#classifications-result") || { textContent: "" }).textContent.includes("gespeichert: 7\u00a0%")
  );
  await settle(page);
  let seen = await result();
  if (seen.focus !== "soll-cash-target") errors.push("after the save the focus left the field for „" + seen.focus + "“");
  if ((seen.read || "").trim() !== "7\u00a0%") errors.push("after the save the table's cash row reads „" + seen.read + "“");
  if (seen.sumParts !== "Σ Kategorien 95\u00a0% + Cash-Ziel 7\u00a0%") errors.push("after the save the Σ row reads „" + seen.sumParts + "“");
  if (seen.value !== "7") errors.push("after the save the field holds „" + seen.value + "“");

  await page.fill("#soll-cash-target", "");
  await page.keyboard.press("Enter");
  await page.waitForFunction(() =>
    (document.querySelector("#classifications-result") || { textContent: "" }).textContent.includes("Cash-Ziel der Ansicht gelöscht")
  );
  await settle(page);
  seen = await result();
  if (seen.focus !== "soll-cash-target") errors.push("after the clear the focus left the field for „" + seen.focus + "“");
  if (seen.read !== null) errors.push("after the clear the table still carries a cash row");
  if (seen.sumParts !== "Σ Kategorien 95\u00a0%") errors.push("after the clear the Σ row reads „" + seen.sumParts + "“");
  return errors;
}

async function open(browser, width, url) {
  const phone = width < 600;
  const context = await browser.newContext({
    viewport: { width, height: phone ? 844 : 900 },
    hasTouch: phone,
    isMobile: phone,
    locale: "de-DE"
  });
  await context.addCookies([
    { name: "portfolixir_locale", value: args.locale, domain: new URL(url).hostname, path: "/" }
  ]);
  const page = await context.newPage();
  await visit(page, url);
  await page.waitForSelector("#soll-view-cash-form");
  // The socket first: a version picked before it joined is picked by nobody.
  await settle(page);
  return { context, page };
}

async function run(browser) {
  const errors = [];
  const seenAll = {};
  const states = [
    { name: "with a plan", url: args.planned },
    { name: "on an archived version", url: args.planned, pick: String(args.archived) },
    { name: "without a plan", url: args.unplanned }
  ];

  for (const width of [1200, 901, 390]) {
    for (const state of states) {
      const { context, page } = await open(browser, width, state.url);
      if (state.pick) {
        await page.selectOption("#soll-plan-select", state.pick);
        await page.waitForSelector("[data-role=soll-archived-note]");
      }
      const settled = await settle(page);
      if (!settled.settled)
        errors.push(state.name + " at " + width + " px: the page did not settle (" + settled.pending.join(", ") + ")");

      seenAll[state.name + " " + width] = await eachFont(page, async (font) => {
        const seen = await measure(page);
        errors.push(...check(seen, state.name, width, font.name));
        return seen;
      });
      await leave(context);
    }
  }

  const { context, page } = await open(browser, 1200, args.planned);
  await settle(page);
  errors.push(...(await saveWithEnter(page)));
  await leave(context);

  return { errors, seen: seenAll };
}

(async () => {
  const browser = await launchChromium();
  try {
    const { errors, seen } = await run(browser);
    process.stdout.write(
      JSON.stringify(errors.length === 0 ? { ok: true } : { ok: false, error: errors.join("; "), seen }) + "\n"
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
