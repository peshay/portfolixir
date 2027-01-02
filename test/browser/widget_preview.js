// A widget looked at before it is added, and the bar at the foot of the edit
// mode (ADR-0062's third amendment of 2027-01-01, points 4 and 5; board
// ux-design-2027-01-01-sprint46/02), driven in a real Chromium by
// test/browser/widget_preview_test.exs, which boots the endpoint, seeds a
// synthetic world and the dashboards and passes the base URL, the language
// cookies, the paths and the registry's kinds with their sizes as JSON in the
// only argument. LiveViewTest lays nothing out and runs no client script, so
// this is measured here, at 382, 951 and 1440 px:
//
// - `looks`: every kind in every size is drawn in the stage, as wide as the
//   strip of twelve fields says, whole, and with no error in the console; the
//   names in a plot and the crosshair of a chart stand where they belong.
// - `added`: from „Bearbeiten“ to two widgets on the dashboard without leaving
//   the dialog, once with a finger and once with the keys alone; the last one
//   is taken back, Escape closes, the focus is back on the button.
// - `all`: „Alle Widgets“ shows the same look and asks for the dashboard.
// - `foot`: the bar at the foot stands over the phone's navigation and covers
//   neither the last widget nor a control the keyboard reaches.
// - `access`: every control of the dialog has a name, a finger's 44 px and a
//   readable colour, light and dark; no id stands twice; nothing the page
//   names is missing.
//
// The walk is its own check (`attack`): each rule is broken on the page and
// seen named, then taken back.
//
// Another kind, another size and the closed dialog end the look in the stage,
// and with its process the read it still runs, which takes the tests' one
// database connection with it: nothing lands after that. So every press of this
// walk waits for what runs (`rest`), and a walk in which nothing lands any more,
// or whose time is up (`time_ms`), is given up at once and says how far it came
// (`giveUp`), instead of waiting in vain at every look that is left.
//
// With WIDGET_PREVIEW_SHOTS naming a directory, it saves what it sees there.
//
// Prints one JSON object on stdout: the findings by question, under `rows`
// how many each measured, and under `attack` the breaks nobody named.
"use strict";

const path = require("path");
const { launchChromium } = require("./launch");
const { settle, leave } = require("./settle");
const { walk, drawn, resize, sideBySide, undone } = require("./walk");

const args = JSON.parse(process.argv[2]);
const SHOTS = process.env.WIDGET_PREVIEW_SHOTS;
const QUESTIONS = ["looks", "added", "all", "foot", "access"];
const found = { rows: {}, attack: [] };
for (const name of QUESTIONS) {
  found[name] = [];
  found.rows[name] = 0;
}
const { context, open, ...own } = walk(args, found);

const WIDTHS = [382, 951, 1440];
const PLACE = "#widget-add-stage [data-phx-session]";

function check(condition, message) {
  if (!condition) throw new Error(message);
}

// What the page's console and its scripts report, each page's own.
function errors(page) {
  const heard = [];
  page.on("console", (message) => message.type() === "error" && heard.push(message.text()));
  page.on("pageerror", (error) => heard.push(String(error && error.message)));
  return heard;
}

// --- giving up ---------------------------------------------------------------

const LOOKS = args.kinds.flatMap((kind) => kind.sizes).length * WIDTHS.length;
const started = Date.now();
let inVain = 0;

function giveUp(why) {
  const came = QUESTIONS.map((name) => name + " " + found.rows[name] + (name === "looks" ? " of " + LOOKS : "")).join(", ");
  const wrong = QUESTIONS.flatMap((name) => found[name].map((finding) => "\n  " + name + ": " + finding)).slice(0, 12);
  console.error("the walk was given up after " + Math.round((Date.now() - started) / 1000) + " s: " + why + "\nIt came to: " + came + (wrong.length > 0 ? "\nFound until then:" + wrong.join("") : ""));
  process.exit(1);
}

// A step as `walk` has it. One wait that runs out is a finding of its step; the
// third says that nothing lands any more.
function step(name, label, run) {
  return own.step(name, label, async () => {
    try {
      await run();
    } catch (error) {
      if (error.name !== "TimeoutError" && !error.unsettled) throw error;
      found[name].push(label + ": " + error.message.split("\n")[0]);
      inVain += 1;
      if (inVain === 3) giveUp("three waits ran out, so nothing lands any more");
    }
  });
}

async function shot(page, name) {
  if (SHOTS) await page.screenshot({ path: path.join(SHOTS, name + ".png") });
}

// Nothing runs on the page: the look in the stage, where there is one, has
// joined its own process, and every read has landed. LiveView's client is asked
// for the first: it drops the class `phx-connected` from an embedded view when
// the page around that is drawn anew.
async function rest(page) {
  await page.waitForFunction((place) => {
    const look = document.querySelector(place);
    if (!look) return true;
    const view = window.liveSocket.getViewByEl(look);
    return Boolean(view) && !view.joinPending;
  }, PLACE);
  const state = await settle(page);
  if (!state.settled) throw Object.assign(new Error("the page still waits for " + state.pending.join(", ")), { unsettled: true });
}

// The look at `kind` in `size` stands, whole.
async function looked(page, kind, size) {
  await page.waitForSelector(`[id='widget-preview-${kind}-${size}'] section[data-widget-kind='${kind}'][data-size='${size}']`);
  await rest(page);
}

// How a hand presses a control: with a finger, or with the keys, which bring
// the focus there first. `click` is the mouse's press, `key` a key alone.
const HANDS = {
  finger: (page) => async (selector) => {
    await rest(page);
    await page.tap(selector);
  },
  keys: (page) => async (selector) => {
    await rest(page);
    await tabTo(page, selector);
    await page.keyboard.press("Enter");
  }
};

async function click(page, selector) {
  await rest(page);
  await page.click(selector);
}

async function key(page, name) {
  await rest(page);
  await page.keyboard.press(name);
}

// A topic's chip, and the kind at `row` of its list: a finger on both, or the
// keys, the arrows within the list, which look where the look stands beside it.
async function choose(page, hand, group, kind, row) {
  const narrow = (await page.evaluate(() => innerWidth)) < 900;
  await HANDS[hand](page)(`[data-role='add-group'][data-group='${group}']`);
  await page.waitForSelector(`[data-role='add-group'][data-group='${group}'][aria-pressed='true']`);
  if (hand === "finger") {
    await HANDS.finger(page)("#widget-add-kind-" + kind);
  } else {
    await tabTo(page, "[data-role='add-kind']");
    for (let i = 0; i < row; i++) await key(page, "ArrowDown");
    check((await focus(page)).at === "widget-add-kind-" + kind, "the arrow keys lead to " + JSON.stringify(await focus(page)) + ", not to " + kind);
    if (narrow) await key(page, "Enter");
  }
  await page.waitForSelector(`#widget-add-panes[data-kind='${kind}'][data-step='look']`);
  await looked(page, kind, args.opens[kind]);
}

// Tab until `selector` holds the focus: a person has no other way there.
async function tabTo(page, selector, key = "Tab") {
  for (let i = 0; i < 90; i++) {
    if (await page.evaluate((selector) => document.activeElement.matches(selector), selector)) return;
    await page.keyboard.press(key);
  }
  throw new Error("the Tab key does not reach " + selector);
}

const focus = (page) =>
  page.evaluate(() => {
    const at = document.activeElement;
    return { at: at.id || at.dataset.role || at.tagName, inside: at.closest("#widget-add") !== null };
  });

// --- looks ------------------------------------------------------------------

// Runs in the page: what is wrong with the widget in the stage.
function stage({ columns }) {
  const wrong = [];
  const box = document.querySelector("#widget-add-stage").getBoundingClientRect();
  const tile = document.querySelector("#widget-add-stage [data-widget-kind]");
  const grid = document.querySelector("#widget-add-stage .dashboard-grid").getBoundingClientRect();
  const at = tile.getBoundingClientRect();
  const px = Math.round;
  if (at.width < 40 || at.height < 30) wrong.push("is drawn " + px(at.width) + " x " + px(at.height) + " px");
  if (at.left < box.left - 1 || at.right > box.right + 1) {
    wrong.push("stands from " + px(at.left) + " to " + px(at.right) + " px, its stage from " + px(box.left) + " to " + px(box.right));
  }
  const pane = tile.closest(".widget-add__scroll");
  if (pane.scrollWidth > pane.clientWidth + 1) wrong.push("makes its pane " + (pane.scrollWidth - pane.clientWidth) + " px wider than it is");
  if (document.documentElement.scrollWidth > innerWidth) wrong.push("makes the page scroll sideways");
  // What is drawn past the tile on its right, and is not cut or scrolled there.
  for (const el of tile.querySelectorAll("*")) {
    const r = el.getBoundingClientRect();
    if (r.width === 0 || r.height === 0 || r.right <= at.right + 2 || getComputedStyle(el).visibility === "hidden") continue;
    let up = el.parentElement;
    while (up !== tile && getComputedStyle(up).overflowX === "visible") up = up.parentElement;
    if (up !== tile || getComputedStyle(tile).overflowX !== "visible") continue;
    wrong.push("„" + (el.dataset.role || el.className || el.tagName) + "“ stands " + px(r.right - at.right) + " px past its tile");
    break;
  }
  // The strip says what the tile takes of the dashboard's twelve columns; a
  // dashboard too narrow for them gives a widget that stands alone the whole.
  const taken = document.querySelectorAll("[data-role='add-columns'] .is-taken").length;
  if (taken !== columns) wrong.push("the strip says " + taken + " of 12 columns");
  const words = [...document.querySelectorAll(".widget-add__width")].find((node) => node.getClientRects().length > 0);
  if (!words || words.getBoundingClientRect().top > document.querySelector("[data-role='add-columns']").getBoundingClientRect().bottom) {
    wrong.push("the strip's words do not stand beside it");
  }
  const twelve = getComputedStyle(tile.parentElement).gridTemplateColumns.split(" ").length === 12;
  const share = twelve ? columns / 12 : 1;
  if (Math.abs(at.width / grid.width - share) > 0.03) {
    wrong.push("takes " + px((at.width / grid.width) * 100) + " % of its dashboard, not " + px(share * 100) + " %");
  }
  // A name in a plot stands beside what it names, and on no box. Its hook
  // measures the page, where the stage may draw the plot smaller than it is.
  for (const name of tile.querySelectorAll(".chart-plot__name[data-fits]")) {
    const r = name.getBoundingClientRect();
    const plot = name.parentElement.getBoundingClientRect();
    const [x0, y0, x1, y1] = name.dataset.box.split(" ").map((share) => parseFloat(share) / 100);
    const of = { left: plot.left + x0 * plot.width, right: plot.left + x1 * plot.width, top: plot.top + y0 * plot.height, bottom: plot.top + y1 * plot.height };
    const away = Math.max(of.left - r.right, r.left - of.right, of.top - r.bottom, r.top - of.bottom);
    const words = "the name „" + name.innerText.trim() + "“ ";
    if (away > 24) wrong.push(words + "stands " + px(away) + " px from what it names");
    for (const box of name.closest(".chart-plot").querySelectorAll(".chart-plot__box")) {
      const b = box.getBoundingClientRect();
      if (r.left < b.right - 1 && r.right > b.left + 1 && r.top < b.bottom - 1 && r.bottom > b.top + 1) wrong.push(words + "stands on a box");
    }
  }
  const failed = tile.querySelector("[data-role$='failed'], [data-severity='problem']");
  if (failed) wrong.push("says „" + failed.textContent.trim() + "“");
  if (!tile.querySelector(".widget__head h2")) wrong.push("has no title");
  return wrong;
}

// What is wrong with the crosshair of the chart in the stage, where there is one:
// it stands at the point nearest to the pointer.
async function pointed(page) {
  const chart = await page.$("#widget-add-stage svg.security-chart");
  if (!chart || !(await chart.isVisible())) return [];
  const { width, height } = await chart.boundingBox();
  await chart.hover({ position: { x: width * 0.75, y: height / 2 } });
  const away = await page.evaluate(() => {
    const line = document.querySelector("#widget-add-stage .chart-crosshair");
    const at = document.querySelector("#widget-add-stage svg.security-chart").getBoundingClientRect();
    return line.hidden ? null : Math.round(line.getBoundingClientRect().left - at.left - at.width * 0.75);
  });
  await page.mouse.move(0, 0);
  if (away === null) return ["shows no crosshair"];
  return Math.abs(away) > width * 0.03 ? ["the crosshair stands " + away + " px from the pointer"] : [];
}

// A few windows share the looks, each on a page with its dialog open; a look is
// one more press in it, and is read at each width. A kind is looked at in the
// size it opens in first, so none is opened for nothing. Nothing slides here:
// at two of the three widths the sidebar would take 180 ms to its place.
async function looks(browser) {
  const queue = [...args.kinds];
  await sideBySide(4, queue, async (each) => {
    const ctx = await context(browser, WIDTHS.at(-1), "de");
    const page = await ctx.newPage();
    const heard = errors(page);
    await step("looks", "the dialog", async () => {
      await open(page, args.edited);
      await page.addStyleTag({ content: "*, *::before, *::after { transition: none !important; }" });
      await click(page, "[data-role='edit-start']");
      await click(page, "[data-role='add-open']");
      await looked(page, args.kinds[0].key, args.opens[args.kinds[0].key]);
      await each(async (kind) => {
        const opens = args.opens[kind.key];
        const sizes = [...kind.sizes].sort((a, b) => (b.size === opens) - (a.size === opens));
        for (const { size, columns } of sizes) {
          await step("looks", kind.key + " " + size, async () => {
            await click(page, size === opens ? "#widget-add-kind-" + kind.key : `[data-role='add-size'][data-size='${size}']`);
            await looked(page, kind.key, size);
            for (const width of WIDTHS) {
              await resize(page, width);
              const wrong = [...(await page.evaluate(stage, { columns })), ...(await pointed(page))];
              wrong.forEach((what) => found.looks.push(kind.key + " " + size + ", " + width + " px: " + what));
              if (kind === args.kinds[0] && size === opens) await attackLook(page, width, columns);
              found.rows.looks += 1;
            }
            heard.splice(0).forEach((text) => found.looks.push(kind.key + " " + size + ": the console says " + text));
          });
        }
      });
    });
    await leave(ctx);
  });
}

async function attackLook(page, width, columns) {
  for (const [what, css] of [
    ["a tile past its stage", "#widget-add-stage [data-widget-kind] { position: relative; left: 100vw; }"],
    ["a tile of another width", "#widget-add-stage [data-widget-kind] { width: 55%; }"]
  ]) {
    await undone(page, async () => {
      await page.addStyleTag({ content: css });
      const wrong = await page.evaluate(stage, { columns });
      if (wrong.length === 0) found.attack.push(width + " px: nobody named " + what);
    });
  }
}

// --- added ------------------------------------------------------------------

const held = (page) =>
  page.evaluate(() => [...document.querySelectorAll("#dashboard-grid > [data-widget-kind]")].map((w) => w.dataset.widgetKind + " " + w.dataset.size));

// What the dialog says last, once it says it.
const says = (page, words) =>
  page.waitForFunction((words) => document.getElementById("widget-add-status").textContent.includes(words), words, { timeout: 10000 }).catch(() => {
    throw new Error("the dialog does not say „" + words + "“");
  });

async function added(browser, width, hand) {
  const label = width + " px, " + hand;
  const ctx = await context(browser, width, "en", { hasTouch: hand === "finger", isMobile: width < 600 });
  const page = await ctx.newPage();
  const heard = errors(page);
  await step("added", label, async () => {
    await open(page, args.edited);
    const press = HANDS[hand](page);
    await press("[data-role='edit-start']");
    await press("[data-role='add-open']");
    await page.waitForSelector("#widget-add[open]");
    // Beside an empty place the first kind is shown at once.
    const narrow = width < 900;
    if (!narrow) await looked(page, args.kinds[0].key, args.opens[args.kinds[0].key]);
    await rest(page);
    const before = await held(page);
    check((await focus(page)).inside, "the focus does not go into the dialog: " + JSON.stringify(await focus(page)));
    if (narrow && hand === "finger") {
      check(!(await page.isVisible("[data-role='add-widget']")), "the choice shows a button that adds nothing");
    }

    await choose(page, hand, "performance", "movers", 1);
    if (narrow) check((await focus(page)).at === "widget-add-look-title", "the focus is not on the widget's name: " + JSON.stringify(await focus(page)));
    await shot(page, "added-look-" + width + "-" + hand);

    await press("[data-role='add-size'][data-size='S']");
    await looked(page, "movers", "S");
    await press("[data-role='add-widget']");
    await says(page, "added");
    check((await focus(page)).inside, "the focus leaves the dialog once a widget is added");
    check((await held(page)).includes("movers S"), "„movers“ does not stand on the dashboard in S");
    await shot(page, "added-said-" + width + "-" + hand);

    // The next one without leaving the dialog.
    if (narrow) {
      await press("[data-role='add-back']");
      await page.waitForSelector("#widget-add-panes[data-step='choose']");
      check((await focus(page)).at === "widget-add-kind-movers", "back in the choice the focus is not on the kind left: " + JSON.stringify(await focus(page)));
    }
    await choose(page, hand, "overview", "data_quality", 1);
    await press("[data-role='add-widget']");
    await page.waitForSelector("#dashboard-grid > [data-widget-kind='data_quality']", { state: "attached" });
    await says(page, "added");
    check((await held(page)).length === before.length + 2, "two were added, and the dashboard has " + ((await held(page)).length - before.length) + " more");
    check(await page.isVisible("#widget-add[open]"), "the dialog closed by itself");

    // The last one is taken back, in the dialog too.
    await press("[data-role='add-undo']");
    await page.waitForSelector("#dashboard-grid > [data-widget-kind='data_quality']", { state: "detached" });
    check((await focus(page)).inside, "the focus leaves the dialog once a step is taken back");

    if (hand === "finger") await press("[data-role='add-close']");
    else await key(page, "Escape");
    await page.waitForSelector("#widget-add", { state: "detached" });
    await page.waitForFunction(() => document.activeElement.dataset.role === "add-open", null, { timeout: 5000 }).catch(async () => {
      throw new Error("the dialog closed, the focus is not back on its button: " + JSON.stringify(await focus(page)));
    });
    check((await page.evaluate(() => document.documentElement.style.overflow)) === "", "the page under the closed dialog does not scroll");

    // What was added is seen once the dialog is closed, its note over the bar.
    await press("[data-role='add-open']");
    await choose(page, hand, "overview", "data_quality", 1);
    await press("[data-role='add-widget']");
    await page.waitForSelector("#dashboard-grid > [data-widget-kind='data_quality'] .widget__note.is-shown", { state: "attached" });
    await rest(page);
    await key(page, "Escape");
    await page.waitForSelector("#widget-add", { state: "detached" });
    await rest(page);
    const note = await page.evaluate(() => {
      const n = document.querySelector("#dashboard-grid > [data-widget-kind='data_quality'] .widget__note").getBoundingClientRect();
      const foot = document.querySelector(".dashboard-footbar.is-editing").getBoundingClientRect();
      const head = document.getElementById("app-topbar-title").closest("header").getBoundingClientRect();
      return n.top >= head.bottom - 1 && n.bottom <= foot.top + 1 ? null : { note: [n.top, n.bottom], head: head.bottom, foot: foot.top };
    });
    check(note === null, "the added widget's note is not in sight: " + JSON.stringify(note));

    // Nothing is stored before „Fertig“, and the walk leaves it at that: the
    // next one finds the dashboard as this one did.
    await press("[data-role='edit-reset']");
    await rest(page);
    check(JSON.stringify(await held(page)) === JSON.stringify(before), "„Reset“ does not take the added widget away");
    found.rows.added += 1;
  });
  heard.forEach((text) => found.added.push(label + ": the console says " + text));
  await leave(ctx);
}

// --- all --------------------------------------------------------------------

async function all(browser, width, hand) {
  const label = width + " px, " + hand;
  const ctx = await context(browser, width, "en", { hasTouch: hand === "finger", isMobile: width < 600 });
  const page = await ctx.newPage();
  const heard = errors(page);
  await step("all", label, async () => {
    await open(page, "/widgets");
    const press = HANDS[hand](page);
    await press("[data-role='widget-card'][data-widget-kind='movers']");
    await looked(page, "movers", args.opens.movers);
    await press("[data-role='add-widget']");
    await page.waitForSelector("[data-role='add-where']");
    check((await focus(page)).at === "widget-add-look-title", "the question where it goes does not hold the focus: " + JSON.stringify(await focus(page)));
    const offered = await page.locator("[data-role='add-to']").count();
    check(offered > 0, "no dashboard is offered");
    await shot(page, "all-where-" + width + "-" + hand);
    await press("[data-role='add-back']");
    await looked(page, "movers", args.opens.movers);
    await key(page, "Escape");
    await page.waitForSelector("#widget-add", { state: "detached" });
    await page.waitForFunction(() => document.activeElement.dataset.widgetKind === "movers", null, { timeout: 5000 }).catch(async () => {
      throw new Error("the dialog closed, the focus is not back on the card: " + JSON.stringify(await focus(page)));
    });
    found.rows.all += 1;
  });
  heard.forEach((text) => found.all.push(label + ": the console says " + text));
  await leave(ctx);
}

// --- foot -------------------------------------------------------------------

// Runs in the page, scrolled to its end: what the bar at the foot covers.
function covered() {
  const wrong = [];
  const px = Math.round;
  const bar = document.getElementById("dashboard-footbar").getBoundingClientRect();
  const tabs = document.getElementById("app-tabbar");
  const under = tabs && tabs.getClientRects().length > 0 ? tabs.getBoundingClientRect().top : innerHeight;
  if (bar.bottom > under + 1) wrong.push("the bar ends at " + px(bar.bottom) + " px, the navigation starts at " + px(under));
  if (bar.bottom < under - 1) wrong.push("the bar ends at " + px(bar.bottom) + " px, " + px(under - bar.bottom) + " over the window's foot");
  const last = Math.max(...[...document.querySelectorAll("#dashboard-grid > [data-widget-kind]")].map((w) => w.getBoundingClientRect().bottom));
  if (last > bar.top + 1) wrong.push("the bar starts at " + px(bar.top) + " px, the last widget ends at " + px(last));
  for (const button of document.querySelectorAll("#dashboard-footbar > button")) {
    const r = button.getBoundingClientRect();
    if (r.left < 0 || r.right > innerWidth || r.top < bar.top - 1 || r.bottom > bar.bottom + 1) wrong.push("„" + button.textContent.trim() + "“ leaves the bar");
  }
  return wrong;
}

const END = () => window.scrollTo({ top: document.documentElement.scrollHeight, behavior: "instant" });

async function foot(browser, width) {
  const label = width + " px";
  const ctx = await context(browser, width, "de");
  const page = await ctx.newPage();
  await step("foot", label, async () => {
    await open(page, args.edited);
    await click(page, "[data-role='edit-start']");
    await rest(page);
    await page.evaluate(END);
    await drawn(page);
    (await page.evaluate(covered)).forEach((wrong) => found.foot.push(label + ": " + wrong));
    await shot(page, "foot-" + width);

    // Every control of the widgets, by the Tab key from the first: whole over
    // the bar when it holds the focus.
    await page.evaluate(() => {
      window.scrollTo({ top: 0, behavior: "instant" });
      [...document.querySelectorAll("#dashboard-grid button")].find((el) => el.getClientRects().length > 0).focus();
    });
    let steps = 0;
    for (; steps < 200; steps++) {
      await page.keyboard.press("Tab");
      const at = await page.evaluate(() => {
        const at = document.activeElement;
        if (!at.closest("#dashboard-grid")) return null;
        const bar = document.getElementById("dashboard-footbar").getBoundingClientRect();
        const r = at.getBoundingClientRect();
        const kind = at.closest("[data-widget-kind]").dataset.widgetKind;
        return { name: kind + " " + (at.dataset.role || at.tagName), under: r.bottom > bar.top + 1 && r.height < bar.top - 60 ? Math.round(r.bottom - bar.top) : 0 };
      });
      if (!at) break;
      if (at.under) found.foot.push(label + ": the bar covers " + at.under + " px of " + at.name + ", which holds the focus");
    }
    check(steps > 4, "the Tab key met " + steps + " controls of the widgets");
    found.rows.foot += 1;

    for (const [what, css] of [
      ["a bar over the last widget", "#dashboard-footbar { position: fixed !important; inset-inline: 0; height: 180px; }"],
      ["a bar that hangs", "#dashboard-footbar { transform: translateY(-40px); }"]
    ]) {
      await undone(page, async () => {
        await page.addStyleTag({ content: css });
        await page.evaluate(END);
        await drawn(page);
        if ((await page.evaluate(covered)).length === 0) found.attack.push(label + ": nobody named " + what);
      });
    }
  });
  await leave(ctx);
}

// --- access -----------------------------------------------------------------

// Runs in the page: what a screen reader, a finger or a weak eye misses in the
// dialog. The widget in the stage is asked for ids and names alone: its colours
// and its targets are its own walks'.
function missed({ finger }) {
  const wrong = [];
  const dialog = document.getElementById("widget-add");
  const shown = (el) => el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden";
  const words = (el) => el.textContent.replace(/\s+/g, " ").trim();
  const called = (el) => el.id || el.dataset.role || el.className || el.tagName;
  const named = (el) =>
    (el.getAttribute("aria-label") || "").trim() ||
    (el.getAttribute("aria-labelledby") || "").split(/\s+/).filter(Boolean).map((id) => document.getElementById(id)).filter(Boolean).map(words).join(" ") ||
    (el.labels && [...el.labels].map(words).join(" ")) ||
    words(el) ||
    el.getAttribute("title");

  const seen = new Set();
  for (const el of document.querySelectorAll("[id]")) {
    if (seen.has(el.id)) wrong.push("the id " + el.id + " stands twice");
    seen.add(el.id);
  }
  for (const el of dialog.querySelectorAll("[aria-labelledby], [aria-describedby], [aria-controls]")) {
    for (const name of ["aria-labelledby", "aria-describedby", "aria-controls"]) {
      for (const id of (el.getAttribute(name) || "").split(/\s+/).filter(Boolean)) {
        if (!document.getElementById(id)) wrong.push(called(el) + " names " + id + " (" + name + "), which is not there");
      }
    }
  }
  const controls = [...dialog.querySelectorAll("button, a[href], input, select, summary, [role='radio'], [tabindex='0']")].filter(shown);
  for (const el of controls) if (!named(el)) wrong.push(called(el) + " has no name");
  if (!named(dialog)) wrong.push("the dialog has no name");
  if (!dialog.matches(":modal")) wrong.push("the dialog is not modal");
  if (dialog.querySelectorAll("[role='radio'][tabindex='0']").length > 1) wrong.push("the choice is more than one stop of the Tab key");
  for (const el of dialog.querySelectorAll("svg")) {
    if (!el.closest("#widget-add-stage") && !el.closest("[aria-hidden='true']")) wrong.push("a drawing of " + called(el.parentElement) + " is read out");
  }

  const own = (el) => !el.closest("#widget-add-stage");
  if (finger) {
    for (const el of controls.filter(own)) {
      const r = el.getBoundingClientRect();
      if (r.height < 43.5 || r.width < 43.5) wrong.push(called(el) + " „" + named(el) + "“ is " + Math.round(r.width) + " x " + Math.round(r.height) + " px");
    }
  }

  // The colour of each text of the dialog's own over the ground it stands on.
  const canvas = document.createElement("canvas").getContext("2d", { willReadFrequently: true });
  canvas.canvas.width = canvas.canvas.height = 1;
  const over = (grounds, colour) => {
    canvas.clearRect(0, 0, 1, 1);
    for (const fill of [...grounds, colour]) {
      canvas.fillStyle = fill;
      canvas.fillRect(0, 0, 1, 1);
    }
    return [...canvas.getImageData(0, 0, 1, 1).data].slice(0, 3);
  };
  const light = (rgb) => {
    const [r, g, b] = rgb.map((v) => v / 255).map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  };
  let texts = 0;
  const walker = document.createTreeWalker(dialog, NodeFilter.SHOW_TEXT);
  while (walker.nextNode()) {
    const el = walker.currentNode.parentElement;
    if (walker.currentNode.data.trim() === "" || !own(el) || !shown(el) || el.closest(".visually-hidden")) continue;
    const grounds = [];
    for (let up = el; up; up = up.parentElement) {
      grounds.unshift(getComputedStyle(up).backgroundColor);
      if (up === dialog) break;
    }
    grounds.unshift("white");
    const [ground, ink] = [light(over(grounds, "transparent")), light(over(grounds, getComputedStyle(el).color))];
    const ratio = (Math.max(ground, ink) + 0.05) / (Math.min(ground, ink) + 0.05);
    texts += 1;
    if (ratio < 4.5) wrong.push("„" + words(el).slice(0, 40) + "“ has a contrast of " + ratio.toFixed(2));
  }
  if (texts < 5) wrong.push("only " + texts + " texts were read");
  return [...new Set(wrong)];
}

async function access(browser, width) {
  const finger = width < 1000;
  for (const colorScheme of ["light", "dark"]) {
    const ctx = await context(browser, width, "de", { hasTouch: finger, isMobile: width < 600, colorScheme });
    const page = await ctx.newPage();
    const label = width + " px, " + colorScheme;
    await step("access", label, async () => {
      await open(page, args.edited);
      await click(page, "[data-role='edit-start']");
      await click(page, "[data-role='add-open']");
      await page.waitForSelector("#widget-add[open]");
      if (width >= 900) await looked(page, args.kinds[0].key, args.opens[args.kinds[0].key]);
      await rest(page);
      const ask = async (at) => {
        await drawn(page);
        (await page.evaluate(missed, { finger })).forEach((wrong) => found.access.push(label + ", " + at + ": " + wrong));
        found.rows.access += 1;
      };
      await ask("the choice");
      // One the dashboard under the dialog holds already, so its ids would meet.
      await click(page, `#widget-add-kind-${args.held}`);
      await looked(page, args.held, args.opens[args.held]);
      await ask("the look");
      await click(page, "[data-role='add-widget']");
      await page.waitForSelector("#widget-add-status:not(:empty)");
      await ask("the answer");
      await shot(page, "access-" + width + "-" + colorScheme);

      for (const [what, break_] of [
        ["a control without a name", () => document.querySelector("[data-role='add-close']").removeAttribute("aria-label")],
        ["an id that stands twice", () => (document.querySelector("#widget-add-stage [data-widget-kind]").id = "dashboard-grid")],
        ["a pale text", () => (document.querySelector("[data-role='add-widget']").style.color = "rgb(150, 90, 240)")]
      ]) {
        await undone(page, async () => {
          await page.evaluate(break_);
          if ((await page.evaluate(missed, { finger })).length === 0) found.attack.push(label + ": nobody named " + what);
        });
      }
    });
    await leave(ctx);
  }
}

async function run() {
  setTimeout(() => giveUp("its time is up"), args.time_ms).unref();
  const browser = await launchChromium();
  try {
    await looks(browser);
    await Promise.all(
      WIDTHS.map(async (width) => {
        await foot(browser, width);
        await access(browser, width);
        for (const hand of Object.keys(HANDS)) await added(browser, width, hand);
      })
    );
    await Promise.all([all(browser, 382, "finger"), all(browser, 1440, "keys")]);
  } finally {
    await leave(browser);
  }
}

run()
  .then(() => console.log(JSON.stringify(found)))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
