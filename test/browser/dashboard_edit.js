// The dashboard's edit mode (ADR-0062 §7; idea board
// ux-design-2026-11-21-idea-i56 03; Sprint 31 D6), driven in a real
// Chromium by test/browser/dashboard_edit_test.exs, which boots the
// endpoint, seeds one stored dashboard and passes the base URL and its
// path as JSON in the only argument. LiveViewTest runs no client script,
// so this is where the DashboardEdit hook is read: the keyboard on a
// widget's handle (the arrow keys do not scroll the page, the focus stays
// on the handle as its widget moves), a drag of a handle on the wide grid,
// the live regions' sentences — each step's at the widget it acted on
// (Sprint 32 E2), the bar's for its own buttons —, the note of a click at
// the page's foot inside the window (board ux-design-2026-11-25-sprint32/01
// ①, ③), Ctrl+Z, „Fertig“, the compact and medium classes' reorder, and
// the grid on the unfolded phone (2026-12-02); since Sprint 39 W5 the
// size switch, ↑ and ↓ in the two narrow classes ("classes"). The Elixir
// test then reads the stored layout the save wrote.
//
// With DASHBOARD_EDIT_SHOTS naming a directory, it also saves the edit
// mode at 1200 and 393 px there, and the bar with a refused name at 1200
// and 834 px.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "..."}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const path = require("path");
const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;
const board = args.path;
// "walk" (the default) or "tiles": the S32 closing act's check that the
// edit controls lie over a tile, never in its flow (board 01 ③); "bar"
// and "bar-attack": the edit bar's name field and delete (Sprint 34 E);
// "delete" and "delete-attack": what the page a delete opens says and
// where its focus stands (the S34 closing act).
const mode = args.mode || "walk";
const shots = process.env.DASHBOARD_EDIT_SHOTS;
const DESKTOP = { width: 1200, height: 900 };
const PHONE = { width: 393, height: 852 };
// The unfolded phone: the dashboard is as wide as the desktop's at a 1000 px
// window, so it draws the grid and its edit mode places and sizes (the
// owner's word of 2026-12-02).
const UNFOLDED = { width: 820, height: 1000 };
// A window whose dashboard is under 720 px: two columns, no grid.
const NARROW = { width: 640, height: 900 };

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function open(page, at) {
  await visit(page, base + at);
  await settle(page);
}

// What the live regions say: the bar's status line and every widget's
// note, each trimmed, the empty left out.
function status(page) {
  return page.evaluate(() =>
    Array.from(document.querySelectorAll("#dashboard-edit-status, [data-role='edit-note']"))
      .map((el) => el.textContent.trim())
      .filter((text) => text !== "")
  );
}

// `text` said in the region `where` names: "bar" (the status line) or a
// widget's kind (its note).
async function said(page, text, where) {
  try {
    await page.waitForFunction(
      ([text, where]) => {
        const region =
          where === "bar"
            ? document.getElementById("dashboard-edit-status")
            : document.querySelector("[data-widget-kind='" + where + "'] [data-role='edit-note']");
        return region !== null && region.textContent.trim() === text;
      },
      [text, where],
      { timeout: 10000 }
    );
  } catch (_) {
    throw new Error("„" + where + "“ did not say „" + text + "“; the regions say " + JSON.stringify(await status(page)));
  }
}

function place(page, kind) {
  return page.evaluate((kind) => {
    const w = document.querySelector("[data-widget-kind='" + kind + "']");
    return w ? [Number(w.dataset.col), Number(w.dataset.row), w.dataset.size] : null;
  }, kind);
}

async function startEditing(page) {
  await page.click("[data-role='edit-start']");
  await page.waitForSelector("[data-role='dashboard-grid'][data-editing='true'] [data-role='edit-handle']", {
    state: "attached",
    timeout: 10000
  });
}

// Where a widget's content stands in its tile: the title's top below the
// frame's top, the footer's bottom above the frame's bottom, and the edit
// controls' boxes, each relative to the frame.
function tiles(page) {
  return page.evaluate(() => {
    const rel = (el, f) => {
      if (!el || el.getBoundingClientRect().height === 0) return null;
      const r = el.getBoundingClientRect();
      return { left: r.left - f.left, right: r.right - f.left, top: r.top - f.top, bottom: r.bottom - f.top };
    };
    return [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")].map((w) => {
      const f = w.getBoundingClientRect();
      const foot = w.querySelector(":scope > .widget__foot");
      return {
        kind: w.dataset.widgetKind,
        size: w.dataset.size,
        width: f.width,
        height: f.height,
        title: rel(w.querySelector(".widget__head h2"), f),
        info: rel(w.querySelector(".widget__head [data-role='section-info']"), f),
        foot: rel(foot, f),
        footParts: foot ? [...foot.children].filter((c) => c.textContent.trim() !== "").map((c) => rel(c, f)).filter(Boolean) : [],
        // A footer's words cut by the switch beside them (the S32 closing
        // act's UAT, finding 8: „A..“ for „Ansicht Alles“).
        footCut: foot
          ? [...foot.querySelectorAll(":scope > span, :scope > a")]
              .filter((c) => c.getBoundingClientRect().height > 0 && c.scrollWidth > c.clientWidth + 1)
              .map((c) => c.textContent.trim())
          : [],
        handle: rel(w.querySelector("[data-role='edit-handle']"), f),
        remove: rel(w.querySelector("[data-role='edit-remove']"), f),
        sizes: rel(w.querySelector(".widget__sizes"), f),
        // The tile's other parts, each with its class: where the rows grow
        // the switch has a line of its own and meets none of them.
        parts: [...w.children]
          .filter((c) => !c.matches(".widget__edit, .widget__sizes, .widget__note") && c.getBoundingClientRect().height > 0)
          .map((c) => ({ name: c.className.split(" ")[0] || c.tagName, box: rel(c, f) })),
        // The drawn words the size switch lies over, anywhere in the tile
        // (2026-12-02: by touch it covered „Details“ and a basis line in
        // an S, above the footer the walk read).
        under: (() => {
          const sw = w.querySelector(".widget__sizes");
          if (!sw || sw.getBoundingClientRect().height === 0) return [];
          const r = sw.getBoundingClientRect();
          const found = [];
          const walker = document.createTreeWalker(w, NodeFilter.SHOW_TEXT);
          for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            const host = node.parentElement;
            if (!node.data.trim() || !host || host.closest(".widget__sizes, .widget__edit, .widget__note, .visually-hidden")) continue;
            if (!host.checkVisibility({ visibilityProperty: true })) continue;
            const range = document.createRange();
            range.selectNodeContents(node);
            const hit = [...range.getClientRects()].some(
              (t) => t.width > 0.5 && t.left < r.right - 0.5 && r.left < t.right - 0.5 && t.top < r.bottom - 0.5 && r.top < t.bottom - 0.5
            );
            if (hit) found.push(node.data.trim().slice(0, 30));
          }
          return found;
        })()
      };
    });
  });
}

const meets = (a, b) => a && b && a.left < b.right - 0.5 && b.left < a.right - 0.5 && a.top < b.bottom - 0.5 && b.top < a.bottom - 0.5;

// Board 01 ③ (the S32 closing act): in the edit mode the handle, × and
// the size switch lie over the tile — the handle on its top edge, × where
// the ⋯ stood, the switch at the foot's right end — so every widget keeps
// its content where it stood: the title no lower, the footer at the same
// depth, the switch inside the frame and clear of the footer's
// words. Then „Gesamtwert“ is sized to M and its figure is in view.
// The tiles before and after the edit mode opens, compared; answers the
// breaks, each a sentence.
// `grows`: the narrower grid, whose rows grow with their content
// (2026-12-02), so a control that takes a line can make a tile shorter or
// taller: there the footer stays at the frame's foot, as deep from the
// bottom as before, rather than as deep from the top.
async function tileBreaks(page, grows = false) {
  await open(page, board + (board.includes("?") ? "&" : "?") + "locale=de");
  const before = await tiles(page);
  await startEditing(page);
  const after = await tiles(page);
  console.error("tiles: " + JSON.stringify(after));

  const broken = [];
  for (const a of after) {
    const b = before.find((x) => x.kind === a.kind && x.size === a.size);
    if (!b) continue;
    // Up is no loss: the edit mode's „ohne Zeitraum“ tag can make the
    // head taller, which centres the title higher.
    if (a.title && b.title && a.title.top - b.title.top > 1.5) {
      broken.push(a.kind + ": the title moved down by " + Math.round(a.title.top - b.title.top) + " px");
    }
    const depth = (t) => (grows ? t.height - t.foot.bottom : t.foot.bottom);
    if (a.foot && b.foot && Math.abs(depth(a) - depth(b)) > 1.5) {
      broken.push(a.kind + ": the footer moved by " + Math.round(depth(a) - depth(b)) + " px");
    }
    if (a.sizes && (a.sizes.left < -0.5 || a.sizes.top < -0.5 || a.sizes.right > a.width + 0.5 || a.sizes.bottom > a.height + 0.5)) {
      broken.push(a.kind + ": the size switch overhangs the tile " + JSON.stringify(a.sizes));
    }
    for (const part of a.footParts) {
      if (meets(a.sizes, part)) broken.push(a.kind + ": the size switch lies over the footer's words");
    }
    for (const cut of a.footCut) broken.push(a.kind + ": the footer cuts „" + cut + "“ beside the size switch");
    for (const word of a.under) broken.push(a.kind + ": the size switch lies over „" + word + "“");
    if (grows) {
      for (const part of a.parts) {
        if (meets(a.sizes, part.box)) broken.push(a.kind + ": the size switch lies over its " + part.name + ", not on a line of its own");
      }
    }
    for (const control of [a.handle, a.remove]) {
      if (meets(control, a.title) || meets(control, a.info)) broken.push(a.kind + ": an edit control lies over the title");
    }
  }
  return broken;
}

async function tileWalk(browser) {
  const errors = [];
  // The unfolded phone, by touch: the grid with a finger's 44 px targets
  // (the owner's report of 2026-12-02: the switch lay over an S tile's
  // footer, and a two-line title slid under the handle).
  const touch = await browser.newContext({ viewport: UNFOLDED, hasTouch: true });
  const finger = await touch.newPage();
  finger.on("pageerror", (error) => errors.push(String(error && error.message)));
  const fingerBroken = await tileBreaks(finger, true);
  if (shots) {
    await finger.screenshot({ path: path.join(shots, "edit-tiles-820.png") });
  }
  await leave(touch);
  check(fingerBroken.length === 0, "820 px by touch: the edit controls take the tiles' room: " + fingerBroken.join("; "));

  const ctx = await browser.newContext({ viewport: DESKTOP });
  const page = await ctx.newPage();
  page.on("pageerror", (error) => errors.push(String(error && error.message)));
  const broken = await tileBreaks(page);
  check(broken.length === 0, "the edit controls take the tiles' room: " + broken.join("; "));

  // The template holds „Gesamtwert“ at M since Sprint 34 C5: sized to S
  // first, so the walk still resizes it to M.
  await page.click("[data-widget-kind='total_value'] [data-role='edit-size'][data-size='S']");
  await page.waitForSelector("[data-widget-kind='total_value'][data-size='S']");
  await page.click("[data-widget-kind='total_value'] [data-role='edit-size'][data-size='M']");
  // Since Sprint 34 C4 the M's figures stand in its slots, the
  // companions under the total: the last companion's figure stays inside
  // the tile.
  await page.waitForSelector("[data-widget-kind='total_value'][data-size='M'] [data-slot='companions'] dd");
  const figure = await page.evaluate(() => {
    const w = document.querySelector("[data-widget-kind='total_value']");
    const tile = w.getBoundingClientRect();
    const dd = [...w.querySelectorAll("[data-slot='companions'] dd")].pop().getBoundingClientRect();
    return { wideTop: tile.top, wideBottom: tile.bottom, top: dd.top, bottom: dd.bottom, height: dd.height };
  });
  console.error("total value at M: " + JSON.stringify(figure));
  if (shots) {
    await page.screenshot({ path: path.join(shots, "edit-tiles-1200.png") });
  }
  check(
    figure.height > 0 && figure.top >= figure.wideTop - 0.5 && figure.bottom <= figure.wideBottom + 0.5,
    "after the resize to M the total's figure is cut out of its tile: " + JSON.stringify(figure)
  );

  // The S32 closing act's UAT, finding 8: „Kennzahlen“ added from the
  // drawer at S keeps its cash quote in its tile; its note's „Rückgängig“
  // lies clear of the open drawer; Ctrl+Z takes the add back and says so
  // where it can be read, in the drawer's status.
  await page.click("[data-role='edit-catalogue-toggle'], #dashboard-catalogue-toggle");
  await page.waitForSelector(".dashboard-catalogue.is-open", { timeout: 10000 });
  await page.click("[data-role='edit-add'][data-kind='wealth_key_figures']");
  await page.waitForSelector("[data-widget-kind='wealth_key_figures'] [data-role='kf-cash']", { timeout: 10000 });
  await settle(page);
  // The review seed's figures, as the UAT read them (88.307,02 EUR, of it
  // 69.128,26 in securities and 19.178,75 in cash, a quote of 21,7 %): the
  // tile holds figures of that length, whatever this walk's seed books.
  await page.evaluate(() => {
    const w = document.querySelector("[data-widget-kind='wealth_key_figures']");
    const set = (sel, text) => {
      const el = w.querySelector(sel);
      if (el) el.textContent = text;
    };
    set("[data-role='kf-securities'] b", "69.128,26");
    set("[data-role='kf-cash'] b", "19.178,75");
    set(".key-figures__quote", "Cashquote 21,7 %");
  });
  const added = await page.evaluate(() => {
    const rect = (el) => (el ? el.getBoundingClientRect().toJSON() : null);
    const w = document.querySelector("[data-widget-kind='wealth_key_figures']");
    // The tile: since Sprint 34 C2 an S's parts stand in its slots, and
    // since C3 its empty wide form is not drawn on the grid.
    const body = w;
    const quote = w.querySelector(".key-figures__quote");
    const undo = w.querySelector("[data-role='edit-undo']");
    const drawer = document.querySelector(".dashboard-catalogue.is-open");
    let covered = false;
    if (undo && drawer) {
      const u = undo.getBoundingClientRect();
      const top = document.elementFromPoint(u.left + u.width / 2, u.top + u.height / 2);
      covered = top !== null && !undo.contains(top);
    }
    return { body: rect(body), quote: rect(quote), undo: rect(undo), covered };
  });
  console.error("added at S: " + JSON.stringify(added));
  check(
    added.quote && added.quote.height > 0 && added.quote.bottom <= added.body.bottom + 0.5 && added.quote.right <= added.body.right + 0.5,
    "„Kennzahlen“ at S cuts its cash quote out of its tile: " + JSON.stringify(added)
  );
  check(added.undo && !added.covered, "the open drawer lies over the note's „Rückgängig“: " + JSON.stringify(added));
  await page.keyboard.press("Control+z");
  await page.waitForFunction(() => !document.querySelector("[data-widget-kind='wealth_key_figures']"), null, { timeout: 10000 });
  const undone = await page.evaluate(() => {
    const status = document.getElementById("dashboard-catalogue-status");
    const r = status.getBoundingClientRect();
    return { text: status.textContent.trim(), top: r.top, bottom: r.bottom, height: window.innerHeight };
  });
  check(
    undone.text === "Letzter Schritt rückgängig gemacht" && undone.top >= 0 && undone.bottom <= undone.height,
    "Ctrl+Z after the add is said nowhere in view: " + JSON.stringify(undone)
  );

  check(errors.length === 0, "the page raised a script error: " + errors.join(" | "));
  await leave(ctx);
}

// Sprint 34 E1, E2 (#1567; board ux-design-2026-12-03-sprint34/01 A):
// the edit bar's „Name“ field and „Dashboard löschen …“, and the delete
// dialog's focus. At 393 px the field takes the bar's line and every
// control of the bar is 44 px high or more, inside the window; at 1200 px
// the field stands on the line of „Fertig“ and the delete at the line's
// end. „Dashboard löschen …“ opens the dialog with the focus on
// „Abbrechen“, and Esc closes it with the focus back on the button. In
// the "bar-attack" mode the walk draws two breaks first — the field
// narrowed, the delete flattened under 44 px — and answers what it caught.
const BAR_ATTACK = `
  .dashboard-edit-name { width: 8rem !important; }
  .dashboard-edit-actions .button-danger { min-height: 0 !important; padding-block: 0 !important; }
`;

function bar(page) {
  return page.evaluate(() => {
    const box = (el) => (el ? el.getBoundingClientRect().toJSON() : null);
    const actions = document.querySelector(".dashboard-edit-actions--editing");
    const controls = [...actions.querySelectorAll("button, input")]
      .filter((el) => el.getBoundingClientRect().height > 0)
      .map((el) => ({ name: el.id || el.dataset.role || el.textContent.trim(), box: box(el) }));
    return {
      actions: box(actions),
      form: box(document.getElementById("dashboard-edit-name-form")),
      input: box(document.getElementById("dashboard-edit-name")),
      done: box(document.getElementById("dashboard-edit-done")),
      remove: box(document.getElementById("dashboard-delete")),
      last: [...actions.querySelectorAll("button")].pop().id,
      controls: controls,
      width: window.innerWidth,
      page: document.documentElement.scrollWidth - document.documentElement.clientWidth
    };
  });
}

async function dialogFocus(page, broken, at) {
  await page.click("#dashboard-delete");
  await page.waitForSelector("#delete-preview-dialog[open]", { timeout: 10000 });
  await page.waitForFunction(() => document.activeElement && document.activeElement.dataset.role === "delete-preview-cancel", null, { timeout: 5000 })
    .catch(() => broken.push(at + ": the dialog opened without the focus on „Abbrechen“"));
  await page.keyboard.press("Escape");
  await page.waitForSelector("#delete-preview-dialog", { state: "detached", timeout: 10000 });
  await page.waitForFunction(() => document.activeElement && document.activeElement.id === "dashboard-delete", null, { timeout: 5000 })
    .catch(async () => {
      const on = await page.evaluate(() => document.activeElement && (document.activeElement.id || document.activeElement.tagName));
      broken.push(at + ": Esc left the focus on " + on + ", not on „Dashboard löschen …“");
    });
}

// The S34 closing act (design critic, finding 8; the UAT persona's
// finding 1): a refused name is said under the field and moves nothing
// else in the bar. At 1200, 834, 760 and 393 px an empty name and a
// 61-character one with Enter: every control of the bar keeps its box
// (±1 px), on the field's line and on a later one — the error's line is
// kept under the field whether it speaks or not; the form keeps its
// width, the error starts under the field and stays inside the bar, on
// one line, and the bar's status line still speaks. The attack restores the
// first fix's rule, the error's line drawn only when it speaks, which
// moved „Dashboard löschen …“ 21 px down (38 px for a two-line sentence).
const REFUSED_ATTACK = `
  .dashboard-edit-name::after { display: none !important; }
  .dashboard-edit-name .field-error { white-space: normal !important; }
`;

async function refusedBreaks(browser, attack, viewport, broken) {
  for (const [what, name] of [["an empty name", ""], ["a 61-character name", "x".repeat(61)]]) {
    const at = viewport.width + " px, " + what;
    const ctx = await browser.newContext({ viewport: viewport });
    const page = await ctx.newPage();
    await open(page, board + (board.includes("?") ? "&" : "?") + "locale=de");
    await startEditing(page);
    if (attack) await page.addStyleTag({ content: REFUSED_ATTACK });
    const before = await bar(page);
    await page.fill("#dashboard-edit-name", name);
    await page.press("#dashboard-edit-name", "Enter");
    await page.waitForSelector("#dashboard-edit-name-error", { timeout: 10000 });
    await settle(page);
    const after = await bar(page);
    const said = await page.evaluate(() => {
      const el = document.getElementById("dashboard-edit-name-error");
      const range = document.createRange();
      range.selectNodeContents(el);
      return {
        error: el.getBoundingClientRect().toJSON(),
        lines: range.getClientRects().length,
        status: document.getElementById("dashboard-edit-status").textContent.trim()
      };
    });
    console.error("refused at " + at + ": " + JSON.stringify({ before: before, after: after, said: said }));
    if (shots && !attack) await page.screenshot({ path: path.join(shots, "edit-refused-name-" + viewport.width + (name === "" ? "-empty" : "") + ".png") });
    for (const c of after.controls) {
      const was = before.controls.find((b) => b.name === c.name);
      if (!was) continue;
      if (Math.abs(c.box.left - was.box.left) > 1 || Math.abs(c.box.top - was.box.top) > 1) {
        broken.push(at + ": a refused name moved " + c.name + " by " + Math.round(c.box.left - was.box.left) + ", " + Math.round(c.box.top - was.box.top) + " px");
      }
    }
    if (Math.abs(after.actions.height - before.actions.height) > 1) {
      broken.push(at + ": a refused name grew the bar " + Math.round(before.actions.height) + " → " + Math.round(after.actions.height) + " px");
    }
    if (Math.abs(after.form.width - before.form.width) > 1) {
      broken.push(at + ": a refused name widened the form " + Math.round(before.form.width) + " → " + Math.round(after.form.width) + " px");
    }
    if (said.error.top < after.input.bottom - 0.5 || Math.abs(said.error.left - after.input.left) > 1 || said.error.right > after.actions.right + 0.5) {
      broken.push(at + ": the error does not stand under the field, inside the bar");
    }
    if (said.lines !== 1) broken.push(at + ": the error takes " + said.lines + " lines");
    if (after.page > 0) broken.push(at + ": the page scrolls sideways by " + after.page + " px");
    if (said.status === "") broken.push(at + ": a refused name emptied the status line");
    await leave(ctx);
  }
}

// The S34 closing act (accessibility lens, finding 6): a dashboard deleted
// by keyboard. „Dashboard löschen …“ by Enter, the dialog's confirm by
// Enter; the page it opens says „Dashboard „‹name›“ gelöscht.“ in its
// status region and the focus stands on the top bar's dashboard name: the
// switcher at 393 px, the title at 1200 px, where no switcher is drawn.
// Each entry of `deletes` is [path, name, viewport width]. The attack
// hides the top bar's title and its switcher before the confirm, so the
// focus has nowhere to go and falls to the body.
async function deleteBreaks(browser, attack, deletes) {
  const broken = [];
  for (const [at, name, width] of deletes) {
    const viewport = width === PHONE.width ? PHONE : DESKTOP;
    const ctx = await browser.newContext({ viewport: viewport, hasTouch: width === PHONE.width });
    const page = await ctx.newPage();
    await open(page, at + "?locale=de");
    await startEditing(page);
    await page.focus("#dashboard-delete");
    await page.keyboard.press("Enter");
    await page.waitForSelector("#delete-preview-dialog[open]", { timeout: 10000 });
    if (attack) await page.addStyleTag({ content: "#app-topbar-title { display: none !important; }" });
    await page.focus("#delete-preview-confirm");
    await page.keyboard.press("Enter");
    await page.waitForFunction(() => document.getElementById("dashboard-edit-status").textContent.trim() !== "", null, { timeout: 10000 })
      .catch(() => {});
    await settle(page);
    const after = await page.evaluate(() => ({
      status: document.getElementById("dashboard-edit-status").textContent.trim(),
      focus: document.activeElement ? document.activeElement.id || document.activeElement.tagName : null,
      address: location.pathname
    }));
    console.error("after the delete at " + width + " px: " + JSON.stringify(after));
    const expected = "Dashboard „" + name + "“ gelöscht.";
    if (after.status !== expected) broken.push(width + " px: the status says " + JSON.stringify(after.status) + ", not " + expected);
    const target = width === PHONE.width ? "app-topbar-switcher" : "app-topbar-title";
    if (after.focus !== target) broken.push(width + " px: the focus is on " + after.focus + ", not on " + target);
    if (after.address === at) broken.push(width + " px: the page still shows the deleted dashboard");
    await leave(ctx);
  }
  return broken;
}

async function barBreaks(browser, attack) {
  const broken = [];
  const phone = await browser.newContext({ viewport: PHONE, hasTouch: true });
  const page = await phone.newPage();
  await open(page, board + (board.includes("?") ? "&" : "?") + "locale=de");
  await startEditing(page);
  if (attack) await page.addStyleTag({ content: BAR_ATTACK });
  const small = await bar(page);
  console.error("the bar at 393 px: " + JSON.stringify(small));
  if (small.form.width < small.actions.width - 1) {
    broken.push("393 px: the name field is " + Math.round(small.form.width) + " px of the bar's " + Math.round(small.actions.width));
  }
  for (const c of small.controls) {
    if (c.box.height < 44) broken.push("393 px: " + c.name + " is " + Math.round(c.box.height) + " px high");
    if (c.box.right > small.width + 0.5 || c.box.left < -0.5) broken.push("393 px: " + c.name + " stands outside the window");
  }
  if (small.page > 0) broken.push("393 px: the page scrolls sideways by " + small.page + " px");
  if (small.last !== "dashboard-delete") broken.push("393 px: the bar's last button is " + small.last);
  await dialogFocus(page, broken, "393 px");
  await leave(phone);

  const desk = await browser.newContext({ viewport: DESKTOP });
  const page2 = await desk.newPage();
  await open(page2, board + (board.includes("?") ? "&" : "?") + "locale=de");
  await startEditing(page2);
  const wide = await bar(page2);
  console.error("the bar at 1200 px: " + JSON.stringify(wide));
  const middle = (b) => b.top + b.height / 2;
  if (Math.abs(middle(wide.input) - middle(wide.done)) > 2) {
    broken.push("1200 px: the name field does not stand on the line of „Fertig“");
  }
  if (Math.abs(wide.remove.right - wide.actions.right) > 1) {
    broken.push("1200 px: „Dashboard löschen …“ does not end the bar's line");
  }
  if (wide.last !== "dashboard-delete") broken.push("1200 px: the bar's last button is " + wide.last);
  await dialogFocus(page2, broken, "1200 px");
  await leave(desk);
  await refusedBreaks(browser, attack, DESKTOP, broken);
  await refusedBreaks(browser, attack, { width: 834, height: 1000 }, broken);
  await refusedBreaks(browser, attack, { width: 760, height: 580 }, broken);
  await refusedBreaks(browser, attack, PHONE, broken);
  return broken;
}

// Sprint 39 W5 (ADR-0062 §7 as amended on 2026-12-08, point 3; plan D-1,
// exit criterion 6): the edit mode in the two narrow classes, by touch,
// at 700 px (the grid of two units) and at 393 px (one column). Every
// sized tile (S, M, L, XL) whose kind takes more than one size shows its
// size switch, inside its tile and the window, each size a target of
// 44 px each way; the grid's handle is not shown, since it drags on the
// 12-column grid only, and ↑ and ↓ are. „Total value“ set from S to L
// shows the L's slots — the figure, its line, the companions and the
// value's course as its body — in place, on the same page, without a
// reload; its note says so with „Undo“, inside the window, which takes
// the step back; a size focused and pressed with Enter sets it by the
// keyboard, the focus then on the new size. ↑ and ↓ move a tile by one
// in the reading order, said with its position. At 700 px the edit is
// reset; at 393 px „Done“ stores it, and at 1200 px the grid draws the
// tiles in the order the phone left them, „Total value“ at L. Answers
// {broken, measured, order}: each check names how many it measured.
//
// The S39 closing act (finding 1 of Lane W): first, „Total value“ S → M
// keeps the reading order of every tile, where the grid's making room
// would float „Data quality“ above „Top and flop“; „Undo“ takes it back.
//
// At 1200 px the walk counts the stored layout's empty cells above its
// lowest tile's foot (the S39 closing act, UAT: a size and a move off the
// grid left holes there); the Elixir test asserts the count.
//
// The attack ("classes-attack") restores the rule of 2026-12-02, which
// hid the switch under a 720 px dashboard, on every tile but „Data
// quality“, and holds that one's sizes at 30 px: the walk must name each
// tile without a switch, the target under 44 px, and „Total value“ with
// no size L to press. Before that it strips the size's `order` at the
// click, as the page sent it before the closing act: the walk must name
// the size M that reordered the tiles.
const CLASSES = [
  { width: 700, height: 900 },
  { width: 393, height: 852 }
];
const CLASSES_ATTACK = `
  @container dashboard (width < 720px) {
    .dashboard-widget:not([data-widget-kind='data_quality']) > .widget__sizes { display: none !important; }
    [data-widget-kind='data_quality'] .widget__size { min-width: 30px !important; min-height: 30px !important; width: 30px !important; height: 30px !important; }
  }
`;
const SIZED = ["S", "M", "L", "XL"];

// The tiles in the order the page draws them, which is the reading order.
function readingOrder(page) {
  return page.evaluate(() =>
    [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")].map((w) => w.dataset.widgetKind)
  );
}

// What the edit mode offers on each sized tile, by touch: the switch, its
// sizes' boxes, the handle, ↑ and ↓.
function editControls(page, sized) {
  return page.evaluate((sized) => {
    const shown = (el) => el !== null && getComputedStyle(el).display !== "none" && el.getBoundingClientRect().height > 0;
    const grid = document.querySelector("[data-role='dashboard-grid']");
    const tiles = [...grid.children].filter((w) => w.matches(".dashboard-widget") && sized.includes(w.dataset.size));
    return {
      columns: getComputedStyle(grid).gridTemplateColumns.split(" ").length,
      vw: document.documentElement.clientWidth,
      page: document.documentElement.scrollWidth - document.documentElement.clientWidth,
      tiles: tiles.map((w) => {
        const f = w.getBoundingClientRect();
        const sw = w.querySelector(":scope > .widget__sizes");
        const box = (el) => el.getBoundingClientRect().toJSON();
        return {
          kind: w.dataset.widgetKind,
          size: w.dataset.size,
          frame: f.toJSON(),
          offered: sw !== null,
          shown: shown(sw),
          box: sw && shown(sw) ? box(sw) : null,
          sizes: sw ? [...sw.querySelectorAll("[data-role='edit-size']")].filter(shown).map((b) => ({ size: b.dataset.size, box: box(b) })) : [],
          handle: shown(w.querySelector("[data-role='edit-handle']")),
          up: shown(w.querySelector("[data-role='edit-up']")),
          down: shown(w.querySelector("[data-role='edit-down']"))
        };
      })
    };
  }, sized);
}

async function shown(page, selector) {
  return page.evaluate((selector) => {
    const el = document.querySelector(selector);
    return el !== null && getComputedStyle(el).display !== "none" && el.getBoundingClientRect().height > 0;
  }, selector);
}

// A widget's note that starts with `start` (its column and row follow,
// for a screen reader).
async function saidStart(page, start, kind) {
  await page
    .waitForFunction(
      ([start, kind]) => {
        const region = document.querySelector("[data-widget-kind='" + kind + "'] [data-role='edit-note']");
        return region !== null && region.textContent.trim().startsWith(start);
      },
      [start, kind],
      { timeout: 10000 }
    )
    .catch(async () => {
      throw new Error("„" + kind + "“ did not say „" + start + " …“; the regions say " + JSON.stringify(await status(page)));
    });
}

// One reorder, ↑ or ↓, checked against the reading order it must give.
async function reorder(page, at, kind, direction, broken) {
  const before = await readingOrder(page);
  const i = before.indexOf(kind);
  const j = direction === "up" ? i - 1 : i + 1;
  const expected = before.slice();
  [expected[i], expected[j]] = [expected[j], expected[i]];
  await page.click("[data-widget-kind='" + kind + "'] [data-role='edit-" + direction + "']");
  const name = await page.evaluate((kind) => document.querySelector("[data-widget-kind='" + kind + "'] h2").textContent.trim(), kind);
  await said(page, name + " moved " + direction + ", position " + (j + 1) + " of " + before.length, kind);
  const after = await readingOrder(page);
  if (JSON.stringify(after) !== JSON.stringify(expected)) {
    broken.push(at + ": " + direction + " on " + kind + " gave the order " + after.join(", ") + ", not " + expected.join(", "));
  }
}

async function classBreaks(browser, attack) {
  const broken = [];
  const measured = {};
  let order = null;
  const errors = [];
  const total = "[data-widget-kind='total_value']";
  for (const viewport of CLASSES) {
    const at = viewport.width + " px";
    const ctx = await browser.newContext({ viewport: viewport, hasTouch: true });
    const page = await ctx.newPage();
    page.on("pageerror", (error) => errors.push(String(error && error.message)));
    await open(page, board);
    await startEditing(page);

    // A size off the grid keeps the reading order (the S39 closing act).
    if (attack) {
      await page.evaluate(() => {
        document.addEventListener("click", (event) => {
          const size = event.target.closest && event.target.closest("[data-role='edit-size']");
          if (size) size.removeAttribute("phx-value-order");
        });
      });
    }
    const toM = total + " [data-role='edit-size'][data-size='M']";
    const before = await readingOrder(page);
    if (!(await shown(page, toM))) {
      broken.push(at + ": „Total value“ has no size M to press");
    } else {
      await page.click(toM);
      await saidStart(page, "Total value is now M", "total_value");
      const after = await readingOrder(page);
      measured[viewport.width + "-order"] = after.length;
      if (JSON.stringify(after) !== JSON.stringify(before)) {
        broken.push(at + ": the size M on „Total value“ reordered the tiles " + before.join(", ") + " to " + after.join(", "));
      }
      await page.click(total + " [data-role='edit-undo']");
      await said(page, "Last step undone", "total_value");
    }
    if (attack) await page.addStyleTag({ content: CLASSES_ATTACK });

    const m = await editControls(page, SIZED);
    console.error("the edit mode at " + at + ": " + JSON.stringify(m));
    const offered = m.tiles.filter((t) => t.offered);
    measured[viewport.width] = {
      columns: m.columns,
      tiles: m.tiles.length,
      offered: offered.length,
      shown: offered.filter((t) => t.shown).length,
      targets: offered.reduce((n, t) => n + t.sizes.length, 0)
    };
    if (offered.length === 0) broken.push(at + ": no sized tile offers a size switch, so none was measured");
    for (const t of offered) {
      const name = at + ": " + t.kind + " " + t.size;
      if (!t.shown) {
        broken.push(name + " shows no size switch");
        continue;
      }
      if (t.box.left < t.frame.left - 0.5 || t.box.right > t.frame.right + 0.5 || t.box.top < t.frame.top - 0.5 || t.box.bottom > t.frame.bottom + 0.5) {
        broken.push(name + ": the size switch overhangs the tile");
      }
      if (t.box.left < -0.5 || t.box.right > m.vw + 0.5) broken.push(name + ": the size switch stands outside the window");
      for (const b of t.sizes) {
        if (b.box.width < 44 - 0.5 || b.box.height < 44 - 0.5) {
          broken.push(name + ": its size " + b.size + " is " + Math.round(b.box.width) + " × " + Math.round(b.box.height) + " px, under 44");
        }
      }
    }
    for (const t of m.tiles) {
      if (t.handle) broken.push(at + ": " + t.kind + " shows the grid's handle, which drags nothing here");
      if (!t.up || !t.down) broken.push(at + ": " + t.kind + " shows no ↑ or ↓");
    }
    if (m.page > 0) broken.push(at + ": the page scrolls sideways by " + m.page + " px");

    // „Total value“ from S to L, on the same page.
    await page.evaluate(() => {
      window.__sameDocument = true;
    });
    const toL = total + " [data-role='edit-size'][data-size='L']";
    if (!(await shown(page, toL))) {
      broken.push(at + ": „Total value“ has no size L to press");
    } else {
      await page.click(toL);
      await page.waitForSelector(total + "[data-size='L'] [data-role='total-course']", { timeout: 10000 });
      await saidStart(page, "Total value is now L", "total_value");
      await settle(page);
      const l = await page.evaluate((total) => {
        const w = document.querySelector(total);
        const f = w.getBoundingClientRect();
        const slots = {};
        for (const name of ["figure", "line", "companions", "body"]) {
          const el = w.querySelector("[data-slot='" + name + "']");
          const r = el && el.getBoundingClientRect();
          slots[name] = r && r.height > 0 && r.top >= f.top - 0.5 && r.bottom <= f.bottom + 0.5 && r.right <= f.right + 0.5 ? Math.round(r.height) : 0;
        }
        const note = w.querySelector(".widget__note");
        const n = note.getBoundingClientRect();
        const undo = note.querySelector("[data-role='edit-undo']");
        return {
          same: window.__sameDocument === true,
          size: w.dataset.size,
          companions: w.querySelectorAll("[data-slot='companions'] .widget-companions__cell").length,
          slots: slots,
          note: { top: n.top, bottom: n.bottom, height: window.innerHeight, tile: f.bottom, focus: document.activeElement && document.activeElement.id },
          undo: undo !== null && undo.getBoundingClientRect().height > 0
        };
      }, total);
      console.error("„Total value“ at L, " + at + ": " + JSON.stringify(l));
      if (!l.same) broken.push(at + ": the resize to L reloaded the page");
      for (const [slot, height] of Object.entries(l.slots)) {
        if (height === 0) broken.push(at + ": „Total value“ at L draws no " + slot + " inside its tile");
      }
      if (l.companions === 0) broken.push(at + ": „Total value“ at L draws no companion");
      if (!l.undo) broken.push(at + ": the resize's note shows no „Undo“");
      if (l.note.top < -0.5 || l.note.bottom > l.note.height + 0.5) broken.push(at + ": the resize's note stands outside the window " + JSON.stringify(l.note));
      // „Undo“ takes the size back.
      if (l.undo) {
        await page.click(total + " [data-role='edit-undo']");
        await said(page, "Last step undone", "total_value");
        if ((await place(page, "total_value"))[2] !== "S") broken.push(at + ": „Undo“ left „Total value“ at " + (await place(page, "total_value"))[2]);
      }
      // By the keyboard: the size L focused, Enter.
      await page.focus(toL);
      await page.keyboard.press("Enter");
      await page.waitForSelector(total + "[data-size='L']", { timeout: 10000 });
      await saidStart(page, "Total value is now L", "total_value");
      const focus = await page.evaluate(() => {
        const a = document.activeElement;
        return a && a.dataset.role === "edit-size" ? a.closest("[data-widget-kind]").dataset.widgetKind + "/" + a.dataset.size : a && (a.id || a.tagName);
      });
      if (focus !== "total_value/L") broken.push(at + ": after Enter on the size L the focus is on " + focus + ", not on the size L");
    }

    // ↑ and ↓, each by one in the reading order.
    await reorder(page, at, "crashes", "up", broken);
    await reorder(page, at, "total_value", "down", broken);

    if (viewport.width === PHONE.width) {
      order = await readingOrder(page);
      if (shots && !attack) await page.screenshot({ path: path.join(shots, "edit-classes-393.png"), fullPage: true });
      await page.click("[data-role='edit-done']");
      await said(page, "Dashboard saved.", "bar");
    } else {
      if (shots && !attack) await page.screenshot({ path: path.join(shots, "edit-classes-700.png"), fullPage: true });
      await page.click("[data-role='edit-reset']");
      await said(page, "Unsaved changes discarded.", "bar");
    }
    await leave(ctx);
  }

  // The stored layout on the grid: the order the phone left.
  const desk = await browser.newContext({ viewport: DESKTOP });
  const page = await desk.newPage();
  page.on("pageerror", (error) => errors.push(String(error && error.message)));
  await open(page, board);
  const wide = await readingOrder(page);
  const size = (await place(page, "total_value"))[2];
  // The empty cells of the 12 columns above the lowest tile's foot: the
  // holes the phone's steps left on the grid (the S39 closing act, UAT).
  const grid = await page.evaluate((cells) => {
    const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")].filter((w) => cells[w.dataset.size]);
    const rects = tiles.map((w) => [Number(w.dataset.col), Number(w.dataset.row), ...cells[w.dataset.size]]);
    const foot = Math.max(0, ...rects.map(([, row, , h]) => row + h - 1));
    return { tiles: rects.length, empty: 12 * foot - rects.reduce((n, [, , w, h]) => n + w * h, 0) };
  }, { S: [3, 2], M: [6, 2], L: [6, 4], XL: [12, 4] });
  measured["1200"] = grid;
  console.error("at 1200 px: " + JSON.stringify({ order: wide, total_value: size, grid: grid }));
  if (grid.tiles === 0) broken.push("1200 px: no sized tile on the grid, so no empty cell was measured");
  if (JSON.stringify(wide) !== JSON.stringify(order)) broken.push("1200 px: the grid draws " + wide.join(", ") + ", not the phone's " + (order || []).join(", "));
  if (!attack && size !== "L") broken.push("1200 px: „Total value“ is " + size + ", not the L the phone set");
  await leave(desk);
  for (const e of errors) broken.push("the page raised a script error: " + e);
  return { broken, measured, order };
}

(async () => {
  const browser = await launchChromium();
  if (mode === "delete" || mode === "delete-attack") {
    try {
      const broken = await deleteBreaks(browser, mode === "delete-attack", args.deletes);
      process.stdout.write(JSON.stringify({ ok: broken.length === 0, broken: broken }) + "\n");
    } catch (error) {
      process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
    } finally {
      await leave(browser);
    }
    return;
  }
  if (mode === "bar" || mode === "bar-attack") {
    try {
      const broken = await barBreaks(browser, mode === "bar-attack");
      process.stdout.write(JSON.stringify({ ok: broken.length === 0, broken: broken }) + "\n");
    } catch (error) {
      process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
    } finally {
      await leave(browser);
    }
    return;
  }
  if (mode === "classes" || mode === "classes-attack") {
    try {
      const result = await classBreaks(browser, mode === "classes-attack");
      process.stdout.write(JSON.stringify({ ok: result.broken.length === 0, broken: result.broken, measured: result.measured, order: result.order }) + "\n");
    } catch (error) {
      process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
    } finally {
      await leave(browser);
    }
    return;
  }
  if (mode === "tiles") {
    try {
      await tileWalk(browser);
      process.stdout.write(JSON.stringify({ ok: true }) + "\n");
    } catch (error) {
      process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
    } finally {
      await leave(browser);
    }
    return;
  }
  try {
    const errors = [];

    // The wide grid: keyboard first.
    const context = await browser.newContext({ viewport: DESKTOP });
    const page = await context.newPage();
    page.on("pageerror", (error) => errors.push(String(error && error.message)));
    await open(page, board);
    await startEditing(page);

    const live = await page.evaluate(() => {
      const region = document.getElementById("dashboard-edit-status");
      return region.getAttribute("role") + "/" + region.getAttribute("aria-live");
    });
    check(live === "status/polite", "the edit region is " + live + ", not a polite status");

    // Sprint 32 E4: Wertentwicklung and Tops und Flops side by side at L,
    // Crashes im Vergleich under the first.
    await page.focus("[data-widget-kind='crashes'] [data-role='edit-handle']");
    await page.keyboard.press("ArrowRight");
    await said(page, "Crashes compared moved right, column 2, row 5", "crashes");
    check(JSON.stringify(await place(page, "crashes")) === JSON.stringify([2, 5, "L"]),
      "the arrow key did not move Crashes compared to column 2: " + JSON.stringify(await place(page, "crashes")));

    const perfHandle = "[data-widget-kind='performance'] [data-role='edit-handle']";
    await page.focus(perfHandle);
    const scrollBefore = await page.evaluate(() => window.scrollY);
    // Down onto Crashes compared: it makes room (Sprint 32 E2).
    await page.keyboard.press("ArrowDown");
    await said(page, "Performance moved down, column 1, row 2 · 1 widget made room", "performance");
    check(JSON.stringify(await place(page, "crashes")) === JSON.stringify([7, 5, "L"]),
      "Crashes compared did not make room: " + JSON.stringify(await place(page, "crashes")));
    await page.keyboard.press("ArrowUp");
    await said(page, "Performance moved up, column 1, row 1", "performance");
    check((await status(page)).length === 1, "more than the widget's note speaks: " + JSON.stringify(await status(page)));
    const kept = await page.evaluate(() => {
      const a = document.activeElement;
      return a && a.dataset.role === "edit-handle" && a.closest("[data-widget-kind]").dataset.widgetKind;
    });
    check(kept === "performance", "the focus left Performance's handle: " + kept);
    const scrollAfter = await page.evaluate(() => window.scrollY);
    check(scrollAfter === scrollBefore, "the arrow keys scrolled the page by " + (scrollAfter - scrollBefore) + " px");

    // A drag of Tops und Flops' handle below the last row of the grid.
    const drop = await page.evaluate(() => {
      const grid = document.querySelector("[data-role='dashboard-grid']");
      const widget = document.querySelector("[data-widget-kind='movers']");
      const handle = widget.querySelector("[data-role='edit-handle']");
      const g = grid.getBoundingClientRect();
      const w = widget.getBoundingClientRect();
      const h = handle.getBoundingClientRect();
      // The grid's unit rows: each opens with the line name `[unit]`, and
      // the template closes with one more (Sprint 34 G1: a unit row is six
      // tracks, no longer one).
      const rows = getComputedStyle(grid).gridTemplateRows.split("[unit]").length - 2;
      return {
        x: h.left + h.width / 2,
        y: h.top + h.height / 2,
        dy: g.bottom + 40 - w.top,
        rows: rows
      };
    });
    await page.mouse.move(drop.x, drop.y);
    await page.mouse.down();
    await page.mouse.move(drop.x, drop.y + drop.dy / 2, { steps: 5 });
    await page.mouse.move(drop.x, drop.y + drop.dy, { steps: 5 });
    await page.mouse.up();
    // Crashes compared floats up into the place Tops und Flops left.
    await said(page, "Tops and flops placed at column 7, row " + (drop.rows + 1) + " · 1 widget made room", "movers");
    check(JSON.stringify(await place(page, "movers")) === JSON.stringify([7, drop.rows + 1, "L"]),
      "the drag placed Tops and flops at " + JSON.stringify(await place(page, "movers")));

    // Board 01 ①: a click at the page's foot. Scrolled to the end, the size
    // switch of the last widget; its note stands under it, inside the
    // window, with „Undo“; Ctrl+Z takes the step back.
    await page.evaluate(() => window.scrollTo(0, document.documentElement.scrollHeight));
    await page.click("[data-widget-kind='movers'] [data-role='edit-size'][data-size='S']");
    await said(page, "Tops and flops is now S · column 7, row " + (drop.rows + 1), "movers");
    const foot = await page.evaluate(() => {
      const note = document.querySelector("[data-widget-kind='movers'] .widget__note");
      const r = note.getBoundingClientRect();
      const undo = note.querySelector("[data-role='edit-undo']");
      return {
        top: r.top,
        bottom: r.bottom,
        left: r.left,
        right: r.right,
        height: window.innerHeight,
        width: window.innerWidth,
        undo: undo !== null && undo.getBoundingClientRect().height > 0,
        live: note.querySelector("[role='status'][aria-live='polite']") !== null
      };
    });
    console.error("the note at the foot: " + JSON.stringify(foot));
    check(foot.top >= 0 && foot.bottom <= foot.height && foot.left >= 0 && foot.right <= foot.width,
      "the note of a click at the page's foot is outside the window: " + JSON.stringify(foot));
    check(foot.undo, "the note shows no „Undo“");
    check(foot.live, "the note is no polite live region");
    await page.keyboard.press("Control+z");
    await said(page, "Last step undone", "movers");
    check(JSON.stringify(await place(page, "movers")) === JSON.stringify([7, drop.rows + 1, "L"]),
      "Ctrl+Z did not take the size back: " + JSON.stringify(await place(page, "movers")));

    if (shots) {
      await page.screenshot({ path: path.join(shots, "edit-mode-1200.png"), fullPage: true });
    }

    await page.click("[data-role='edit-done']");
    await said(page, "Dashboard saved.", "bar");
    check((await page.$("[data-role='edit-handle']")) === null, "the edit mode stayed open after „Done“");
    await leave(context);

    // The compact class: reorder, size and remove only.
    const phone = await browser.newContext({ viewport: PHONE, hasTouch: true });
    const page2 = await phone.newPage();
    page2.on("pageerror", (error) => errors.push(String(error && error.message)));
    await open(page2, board);
    await startEditing(page2);
    const compact = await page2.evaluate(() => {
      const shown = (el) => el !== null && getComputedStyle(el).display !== "none" && el.getBoundingClientRect().height > 0;
      const up = document.querySelector("[data-widget-kind='crashes'] [data-role='edit-up']");
      const remove = document.querySelector("[data-widget-kind='crashes'] [data-role='edit-remove']");
      return {
        handle: shown(document.querySelector("[data-role='edit-handle']")),
        sizes: shown(document.querySelector("[data-role='edit-size']")),
        catalogue: shown(document.querySelector("[data-role='edit-catalogue']")),
        up: shown(up),
        upHeight: up.getBoundingClientRect().height,
        removeHeight: remove.getBoundingClientRect().height,
        page: document.documentElement.scrollWidth - document.documentElement.clientWidth
      };
    });
    console.error("compact edit: " + JSON.stringify(compact));
    check(!compact.handle, "the compact class shows the grid handle");
    // Since Sprint 39 W1 a sized tile draws its size's one form there, so
    // a size changes what the phone shows, and W5 offers the switch; on
    // 2026-12-02 it changed nothing.
    check(compact.sizes, "the compact class shows no size switch");
    check(!compact.catalogue, "the compact class shows the catalogue");
    check(compact.up, "the compact class shows no reorder");
    check(compact.upHeight >= 44 && compact.removeHeight >= 44, "a compact edit control is under 44 px: " + JSON.stringify(compact));
    check(compact.page <= 0, "the page scrolls sideways by " + compact.page + " px at 393 px");

    if (shots) {
      await page2.screenshot({ path: path.join(shots, "edit-mode-393.png"), fullPage: true });
    }

    await page2.click("[data-widget-kind='crashes'] [data-role='edit-up']");
    await said(page2, "Crashes compared moved up, position 1 of 3", "crashes");
    await page2.click("[data-role='edit-reset']");
    await said(page2, "Unsaved changes discarded.", "bar");
    await leave(phone);

    // Under 720 px of dashboard (two units, no 12-column grid): reorder,
    // size and remove, no handle that drags nothing (the owner's report of
    // 2026-12-02 on the unfolded phone; the size since Sprint 39 W5).
    const narrow = await browser.newContext({ viewport: NARROW, hasTouch: true });
    const page3 = await narrow.newPage();
    page3.on("pageerror", (error) => errors.push(String(error && error.message)));
    await open(page3, board);
    await startEditing(page3);
    const medium = await page3.evaluate(() => {
      const shown = (el) => el !== null && getComputedStyle(el).display !== "none" && el.getBoundingClientRect().height > 0;
      return {
        handle: shown(document.querySelector("[data-role='edit-handle']")),
        sizes: shown(document.querySelector("[data-role='edit-size']")),
        up: shown(document.querySelector("[data-widget-kind='crashes'] [data-role='edit-up']"))
      };
    });
    console.error("medium edit: " + JSON.stringify(medium));
    check(!medium.handle, "two columns show the grid handle, which drags nothing there");
    check(medium.sizes, "two units show no size switch");
    check(medium.up, "two columns show no reorder");
    await page3.click("[data-widget-kind='crashes'] [data-role='edit-up']");
    await said(page3, "Crashes compared moved up, position 1 of 3", "crashes");
    await leave(narrow);

    // The unfolded phone: the grid, a size that changes the tile's width,
    // a drag that places, by touch as by mouse.
    const unfolded = await browser.newContext({ viewport: UNFOLDED, hasTouch: true });
    const page4 = await unfolded.newPage();
    page4.on("pageerror", (error) => errors.push(String(error && error.message)));
    await open(page4, board);
    await startEditing(page4);
    const grid = await page4.evaluate(() => {
      const g = document.querySelector("[data-role='dashboard-grid']");
      const shown = (el) => el !== null && getComputedStyle(el).display !== "none" && el.getBoundingClientRect().height > 0;
      return {
        columns: getComputedStyle(g).gridTemplateColumns.split(" ").length,
        handle: shown(document.querySelector("[data-role='edit-handle']")),
        up: shown(document.querySelector("[data-role='edit-up']"))
      };
    });
    console.error("unfolded edit: " + JSON.stringify(grid));
    check(grid.columns === 12, "the unfolded phone draws " + grid.columns + " columns, not the grid's 12");
    check(grid.handle, "the unfolded phone shows no handle");
    check(!grid.up, "the unfolded phone shows the two columns' reorder beside the grid's handle");
    const widthOf = (kind) => page4.evaluate((kind) => document.querySelector("[data-widget-kind='" + kind + "']").getBoundingClientRect().width, kind);
    const before = await widthOf("movers");
    await page4.click("[data-widget-kind='movers'] [data-role='edit-size'][data-size='S']");
    await page4.waitForFunction(() => document.querySelector("[data-widget-kind='movers']").dataset.size === "S", null, { timeout: 10000 });
    const after = await widthOf("movers");
    check(after < before - 50, "„S“ left Tops and flops " + Math.round(after) + " px wide (was " + Math.round(before) + ")");
    // Half the grid across, to the half Crashes compared does not stand in.
    await page4.locator("[data-widget-kind='crashes'] [data-role='edit-handle']").scrollIntoViewIfNeeded();
    const handle = await page4.evaluate(() => {
      const w = document.querySelector("[data-widget-kind='crashes']");
      const h = w.querySelector("[data-role='edit-handle']").getBoundingClientRect();
      const g = document.querySelector("[data-role='dashboard-grid']").getBoundingClientRect();
      const right = Number(w.dataset.col) < 7;
      return { x: h.left + h.width / 2, y: h.top + h.height / 2, dx: (right ? 1 : -1) * g.width / 2, col: right ? "7" : "1" };
    });
    await page4.mouse.move(handle.x, handle.y);
    await page4.mouse.down();
    await page4.mouse.move(handle.x + handle.dx / 2, handle.y, { steps: 5 });
    await page4.mouse.move(handle.x + handle.dx, handle.y, { steps: 5 });
    await page4.mouse.up();
    await page4.waitForFunction((col) => document.querySelector("[data-widget-kind='crashes']").dataset.col === col, handle.col, { timeout: 10000 })
      .catch(async () => {
        throw new Error("the drag on the unfolded phone left Crashes compared at " + JSON.stringify(await place(page4, "crashes")));
      });
    if (shots) {
      await page4.screenshot({ path: path.join(shots, "edit-mode-820.png"), fullPage: true });
    }
    await page4.click("[data-role='edit-reset']");
    await said(page4, "Unsaved changes discarded.", "bar");
    await leave(unfolded);

    check(errors.length === 0, "the page raised a script error: " + errors.join(" | "));
    process.stdout.write(JSON.stringify({ ok: true }) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
