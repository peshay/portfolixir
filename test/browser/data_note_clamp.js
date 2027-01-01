// Data notes cut to a few lines (I1, #1351), driven in a real Chromium by
// test/browser/data_note_clamp_test.exs, which boots the endpoint on the review
// seed and passes the base URL, the signed locale cookies and the notes' pages
// as JSON in the only argument: each page's path and the note that is cut there
// at each width. In a widget a note is whole; on a page with a form it is cut
// to two lines, three on a phone, says "more" only where it is cut and stays as
// the operator left it. LiveViewTest applies no CSS and runs no client script,
// so the lines are counted here.
//
// Prints one JSON object on stdout: {"errors": [...]}, what breaks a rule.
"use strict";

const { launchChromium } = require("./launch");
const { settle, leave } = require("./settle");
const { walk, resize } = require("./walk");

const args = JSON.parse(process.argv[2]);
const { context, open } = walk(args);
const { snapshots, tax, classification } = args.paths;
const errors = [];

// The clamped notes in view: the lines each shows and holds, whether what it
// holds beyond them is drawn below its box, its "more" button, and whether
// what fixes it stands in view under the text.
function measureNotes(page) {
  return page.evaluate(() =>
    Array.from(document.querySelectorAll(".data-note--clamped"))
      .filter((note) => note.getClientRects().length > 0)
      .map((note) => {
        const text = note.querySelector(".data-note__text");
        const more = note.querySelector(".data-note__more");
        const actions = note.querySelector(".data-note__actions");
        const line = parseFloat(getComputedStyle(text).lineHeight);
        const shown = more.getClientRects().length > 0;
        return {
          id: note.id,
          lines: Math.round(text.clientHeight / line),
          whole: Math.round(text.scrollHeight / line),
          spills: text.scrollHeight > text.clientHeight && getComputedStyle(text).overflowY === "visible",
          more: shown && more.textContent.trim(),
          expanded: more.getAttribute("aria-expanded"),
          inks: [getComputedStyle(note).color, getComputedStyle(more).color],
          remedy:
            !actions ||
            (actions.getBoundingClientRect().top >= text.getBoundingClientRect().bottom &&
              actions.getBoundingClientRect().bottom <= note.getBoundingClientRect().bottom)
        };
      })
  );
}

// Each note against its limit: what is longer is cut there and says "more",
// what is not is whole and says nothing.
function expectNotes(label, notes, limit) {
  if (notes.length === 0) errors.push(label + "no clamped note in view");
  for (const note of notes) {
    const at = label + note.id + " ";
    const cut = note.whole > limit;
    if (note.lines !== Math.min(note.whole, limit)) errors.push(at + "shows " + note.lines + " of " + note.whole + " lines");
    if (note.spills) errors.push(at + "draws its other lines over what stands below");
    if (note.more !== (cut && "more")) errors.push(at + (cut ? "is cut and says " + note.more : "is whole and says " + note.more));
    if (cut && note.inks[0] !== note.inks[1]) errors.push(at + "says more in " + note.inks[1] + ", not in its ink " + note.inks[0]);
    if (!note.remedy) errors.push(at + "hides what fixes it");
  }
}

// Presses the "more" or "less" of the note `id` and reads the note again.
async function toggle(page, id) {
  await page.click("#" + id + " .data-note__more");
  await settle(page);
  return (await measureNotes(page)).find((note) => note.id === id);
}

async function notes(browser) {
  for (const [width, limit] of [
    [1200, 2],
    [390, 3]
  ]) {
    const ctx = await context(browser, width, "en");
    const page = await ctx.newPage();
    const seen = {};
    for (const path of [classification, tax, snapshots]) {
      await open(page, path);
      seen[path] = await measureNotes(page);
      console.error(width + " px " + path + ": " + JSON.stringify(seen[path]));
      expectNotes(width + " px: ", seen[path], limit);
    }

    // The comparison's note names more positions than two lines hold.
    const cut = seen[snapshots].find((note) => note.whole > limit);
    if (!cut) {
      errors.push(width + " px: no note is cut");
    } else {
      const shown = await toggle(page, cut.id);
      if (shown.lines <= limit || shown.lines !== shown.whole || shown.more !== "less" || shown.expanded !== "true")
        errors.push(width + " px: more shows " + JSON.stringify(shown));
      const shut = await toggle(page, cut.id);
      if (shut.lines !== limit || shut.more !== "more" || shut.expanded !== "false") errors.push(width + " px: less shows " + JSON.stringify(shut));

      // The server redraws an open note (the other snapshot's comparison names
      // other positions): it stays open.
      await toggle(page, cut.id);
      const words = () => page.$eval("#" + cut.id + " .data-note__text", (text) => text.textContent);
      const before = await words();
      await page.click(args.other);
      await page.waitForFunction(([id, old]) => document.querySelector("#" + id + " .data-note__text")?.textContent !== old, [cut.id, before], { timeout: 10000 });
      await settle(page);
      const after = (await measureNotes(page)).find((note) => note.id === cut.id);
      if (!after || after.more !== "less" || after.lines !== after.whole) errors.push(width + " px: the open note is redrawn as " + JSON.stringify(after));
    }

    if (width === 1200) {
      // The box narrows without a reload: what no longer fits says so.
      await open(page, tax);
      if (seen[tax].some((note) => note.more)) errors.push("1200 px: the tax statement's note is cut, so nothing is left to narrow");
      await resize(page, 570);
      await settle(page);
      const narrow = await measureNotes(page);
      console.error("570 px " + tax + ": " + JSON.stringify(narrow));
      expectNotes("narrowed to 570 px: ", narrow, limit);
      if (narrow.every((note) => !note.more)) errors.push("no note is cut at 570 px");
    }
    await leave(ctx);
  }
}

(async () => {
  const browser = await launchChromium();
  try {
    await notes(browser);
  } catch (error) {
    errors.push(String(error && error.message));
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify({ errors: errors.slice(0, 12) }) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
