// The prediction widgets' chips pressed in a real browser (Sprint 42
// closing act, lens 2 F1), driven by test/browser/prediction_filters_test.exs,
// which seeds the review seed, stores the starters and passes the base URL
// and the starter „Prognosen“'s id.
//
// LiveView's client overwrites a `phx-value-value` with the button's own
// DOM value, the empty string, before it sends the event; LiveViewTest
// reads the markup and never sees it. So the walk presses each chip as the
// operator does and reads what the widget draws after the read it starts:
// in „Alle Prognosen“ a status chip and an author chip, in „Kalibrierung“
// an author chip. For each step it records whether the pressed chip says
// so (`aria-pressed="true"`), the rows „Alle Prognosen“ shows and the
// counts line of „Kalibrierung“.
//
// A row counts only where a reader sees it: it has a box, and neither its
// opacity nor its visibility hides it. The walk's own attack, after the
// steps: a copy of a row hidden by `display: none`, one by `opacity: 0`
// and one by `visibility: hidden`, appended to the table, change no count.
//
// Then the same page in a phone's window, where one button stands for the three
// rows of chips (Sprint 46 G7): as it opens, with the button pressed, with a
// chip pressed, and with the button pressed again, each time what the button
// says, how many of the chips are drawn and how many rows. The wide window's
// own chips say how many there are, and that no button stands there.
//
// Prints one JSON object on stdout: {"ok": true, "start": ..., "steps":
// [...], "attack": ..., "phone": [...]} or {"ok": false, "error": "..."}.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const { base_url: base, id } = JSON.parse(process.argv[2]);

const LIST = "[data-widget-kind='prediction_list']";
const CALIBRATION = "[data-widget-kind='prediction_calibration']";

// Each step: what it presses, in which widget, by its id's ending.
const STEPS = [
  { name: "list status resolved", widget: LIST, chip: "-prediction-chip-status-resolved" },
  { name: "list status all", widget: LIST, chip: "-prediction-chip-status-all" },
  { name: "list author agent", widget: LIST, chip: "-prediction-chip-author-agent" },
  { name: "calibration author agent", widget: CALIBRATION, chip: "-prediction-chip-author-agent" }
];

const read = (page) =>
  page.evaluate(
    ([list, calibration]) => {
      const shown = (el) =>
        el.getClientRects().length > 0 && el.checkVisibility({ opacityProperty: true, visibilityProperty: true });
      const rows = Array.from(document.querySelectorAll(list + " tr[data-role='entry']")).filter(shown).length;
      const summary = document.querySelector(calibration + " [data-role='prediction-calibration-summary']");
      return { rows, summary: summary ? summary.textContent.replace(/\s+/g, " ").trim() : null };
    },
    [LIST, CALIBRATION]
  );

// The filters of „Alle Prognosen“ as they are drawn: what the button over them
// says and whether it is open, how many chips stand there, and the rows.
const filters = async (page, name) => {
  const drawn = await page.evaluate((list) => {
    const shown = (el) => el.checkVisibility({ opacityProperty: true, visibilityProperty: true });
    const toggle = document.querySelector(list + " [id$='-filter-toggle']");
    const chips = Array.from(document.querySelectorAll(list + " .filter-chip"));
    return {
      toggle: toggle && shown(toggle) ? toggle.textContent.replace(/\s+/g, " ").trim() : null,
      expanded: toggle ? toggle.getAttribute("aria-expanded") : null,
      chips: chips.filter(shown).length,
      of: chips.length
    };
  }, LIST);
  return { name, ...drawn, rows: (await read(page)).rows };
};

const pressed = (page, selector) =>
  page.evaluate((sel) => {
    const chip = document.querySelector(sel);
    return chip ? chip.getAttribute("aria-pressed") : null;
  }, selector);

(async () => {
  const browser = await launchChromium();
  try {
    const context = await browser.newContext({
      viewport: { width: 1200, height: 900 },
      locale: "de-DE",
      reducedMotion: "reduce"
    });
    const page = await context.newPage();
    await visit(page, base + "/dashboards/" + id + "?locale=de");
    await settle(page);
    const start = await read(page);
    const phone = [await filters(page, "wide")];

    const steps = [];
    for (const step of STEPS) {
      const selector = `${step.widget} [id$='${step.chip}']`;
      await page.click(selector);
      // The chip says it is pressed once the event's answer lands; a chip
      // whose event arrived blank never does, and the step records that.
      await page
        .waitForFunction((sel) => document.querySelector(sel)?.getAttribute("aria-pressed") === "true", selector, {
          timeout: 5000,
          polling: 100
        })
        .catch(() => {});
      await settle(page);
      steps.push({ name: step.name, pressed: await pressed(page, selector), ...(await read(page)) });
    }

    // The attack: three hidden copies of a row change no count.
    const before = await read(page);
    const planted = await page.evaluate((list) => {
      const row = document.querySelector(list + " tr[data-role='entry']");
      if (!row) return 0;
      for (const style of ["display: none", "opacity: 0", "visibility: hidden"]) {
        const copy = row.cloneNode(true);
        copy.setAttribute("style", style);
        copy.removeAttribute("id");
        row.parentNode.appendChild(copy);
      }
      return 3;
    }, LIST);
    const after = await read(page);

    await leave(context);

    const narrow = await browser.newContext({
      viewport: { width: 390, height: 844 },
      locale: "de-DE",
      reducedMotion: "reduce",
      hasTouch: true
    });
    const held = await narrow.newPage();
    await visit(held, base + "/dashboards/" + id + "?locale=de");
    await settle(held);
    phone.push(await filters(held, "phone"));
    const toggle = LIST + " [id$='-filter-toggle']";
    await held.click(toggle);
    phone.push(await filters(held, "phone, pressed"));
    await held.click(LIST + " [id$='-prediction-chip-status-resolved']");
    await settle(held);
    phone.push(await filters(held, "phone, resolved"));
    await held.click(toggle);
    phone.push(await filters(held, "phone, folded"));
    await leave(narrow);

    process.stdout.write(
      JSON.stringify({ ok: true, start, steps, attack: { planted, before: before.rows, after: after.rows }, phone }) + "\n"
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
