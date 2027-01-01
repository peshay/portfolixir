// The benchmark picker of „Performance“ at 1200 and 390 px (Sprint 29, the closing act
// of #1416; board ux-design-2026-11-12-sprint29/02 ① and ⑥), driven in a
// real Chromium by test/browser/benchmark_picker_layout_test.exs, which
// boots the endpoint and passes the page's URL as one JSON argument. It
// opens „Benchmark…“ and measures the labelled groups: at 1200 px each
// label in one column, beside its options; at 390 px each label above its
// options, and a larger gap before every label after the first than
// between a label and its own options, so a label starts its group instead
// of reading as the last line of the group before it. The comparison card
// is on the same page: its costs line is squeezed to nothing, and each
// figure still stands on one line, the amount beside its currency; and its ⓘ
// stands beside the card's title and on no other part of the card.
//
// The picker is opened while the page's loads are still in flight, by a
// click on its summary that lands the moment the first load arrives, in
// the same task, just before LiveView applies it: the walk holds the
// LiveView's messages after its join at the socket, arms the click, then
// lets them land. LiveView removes every attribute the server did not
// render, `open` included. CI's browser job caught it on 651850e as a
// timeout, when the walk's own open raced the loads on a slow runner: a
// picker without a hook folded shut when they landed, and one whose hook
// learnt the open state only from the `toggle` event (dispatched later, in
// a task of its own) folded shut when a load landed between the click and
// that event. Holding the loads and placing the click makes the case
// happen on every run instead of on a slow one.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "...", "seen": {...}}; the exit status is 0 either way unless the browser
// itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);

async function measure(page) {
  return page.evaluate(() => {
    const round = (value) => Math.round(value * 10) / 10;
    const box = (node) => {
      if (!node) return null;
      const b = node.getBoundingClientRect();
      return { top: round(b.top), bottom: round(b.bottom), left: round(b.left), right: round(b.right) };
    };
    const groups = document.querySelector("[data-role=benchmark-groups]");
    if (!groups) return null;
    const labels = Array.from(groups.querySelectorAll(".bm-groups__label"));
    const costs = document.querySelector("[data-role=benchmark-costs]");
    if (costs) costs.style.width = "0";
    const figures = costs ? Array.from(costs.querySelectorAll(".benchmark-costs__fig")) : [];
    const costFigures = figures.map((node) => ({ text: node.textContent, lines: node.getClientRects().length }));
    if (costs) costs.style.width = "";
    const card = document.querySelector("#kpi-benchmark");
    const tip = card.querySelector(":scope > details");
    const parts = Array.from(card.children).filter((node) => node !== tip);
    return {
      costFigures,
      tip: box(tip.querySelector("summary")),
      parts: parts.map((node) => ({ name: node.dataset.role || "title", ...box(node) })),
      viewport: window.innerWidth,
      scrollWidth: document.documentElement.scrollWidth,
      groups: labels.map((label) => ({
        label: box(label),
        options: box(groups.querySelector(`[aria-labelledby="${label.id}"]`))
      }))
    };
  });
}

function check(seen, width) {
  const errors = [];
  if (!seen) return [width + " px: no labelled groups"];
  if (seen.scrollWidth > seen.viewport) errors.push(width + " px: the page scrolls sideways: " + seen.scrollWidth);
  if (seen.costFigures.length !== 2)
    errors.push(width + " px: " + seen.costFigures.length + " figures in the costs line, not the fees and the taxes");
  for (const figure of seen.costFigures)
    if (figure.lines !== 1) errors.push(width + " px: \"" + figure.text + "\" in the costs line breaks over " + figure.lines + " lines");
  const { tip, parts } = seen;
  for (const part of parts)
    if (tip.left < part.right - 0.5 && part.left < tip.right - 0.5 && tip.top < part.bottom - 0.5 && part.top < tip.bottom - 0.5)
      errors.push(width + " px: the comparison card's ⓘ covers its " + part.name);
  if (tip.top > parts[0].bottom) errors.push(width + " px: the comparison card's ⓘ stands below the title");
  if (seen.groups.length < 2) return errors.concat([width + " px: fewer than two groups, so the case is not measured"]);

  const lefts = seen.groups.map((g) => g.label.left);
  if (Math.max(...lefts) - Math.min(...lefts) > 1) errors.push(width + " px: the labels start on " + lefts.join(", "));

  for (const [index, g] of seen.groups.entries()) {
    if (width >= 1000) {
      if (g.options.left < g.label.right) errors.push("1200 px: group " + (index + 1) + "'s options are not beside its label");
      if (g.label.top < g.options.top - 4 || g.label.top > g.options.bottom)
        errors.push("1200 px: group " + (index + 1) + "'s label is not on its options' first line");
    } else {
      const within = g.options.top - g.label.bottom;
      if (within < 0) errors.push(width + " px: group " + (index + 1) + "'s options are not under its label");
      if (index > 0) {
        const before = g.label.top - seen.groups[index - 1].options.bottom;
        if (before < 12 || before < within + 6)
          errors.push(
            width + " px: the gap before group " + (index + 1) + "'s label is " + before +
              " px against " + within + " px to its own options"
          );
      }
    }
  }
  return errors;
}

// Holds every message the page's LiveView gets after its join reply until
// `release()`, in order, so the walk acts on a connected page whose loads
// have not landed. The Phoenix heartbeat ("phoenix" topic) passes; a load
// that reaches the socket after `release()` passes at once.
async function holdLoads(page) {
  const held = [];
  let joined = false;
  let holding = true;
  let toPage = null;
  await page.routeWebSocket(/\/live\/websocket/, (ws) => {
    toPage = ws;
    const server = ws.connectToServer();
    server.onMessage((message) => {
      let topic = null;
      let event = null;
      if (typeof message === "string") [, , topic, event] = JSON.parse(message);
      if (holding && joined && topic !== "phoenix") return held.push(message);
      if (event === "phx_reply" && typeof topic === "string" && topic.startsWith("lv:")) joined = true;
      ws.send(message);
    });
  });
  return {
    release() {
      holding = false;
      for (const message of held.splice(0)) toPage.send(message);
    }
  };
}

// Runs in the page: the next LiveView message that carries a load (a
// `diff`) first clicks the picker's summary, then reaches LiveView, so the
// picker opens and the load's patch lands in one task, before the click's
// `toggle` event. Phoenix's transport hands each message to
// `socket.onConnMessage`, looked up at each call.
function clickBeforeNextLoad(picker) {
  const socket = window.liveSocket.socket;
  const receive = socket.onConnMessage;
  socket.onConnMessage = function (event) {
    const [, , topic, kind] = typeof event.data === "string" ? JSON.parse(event.data) : [];
    if (typeof topic === "string" && topic.startsWith("lv:") && kind === "diff") {
      socket.onConnMessage = receive;
      document.querySelector(picker + " > summary").click();
      window.__pickerClicked = true;
    }
    return receive.call(this, event);
  };
}

const PICKER = "[data-role=benchmark-picker]";

// Opens the page at `width` with the picker clicked as the first load lands,
// waits until the page settles, and answers the page, its context and the
// errors so far; `open` says whether the picker is still open.
async function openWhileLoading(browser, width) {
  const phone = width < 600;
  const context = await browser.newContext({
    viewport: { width, height: phone ? 844 : 900 },
    hasTouch: phone,
    isMobile: phone,
    locale: "de-DE"
  });
  const page = await context.newPage();
  const loads = await holdLoads(page);
  await visit(page, args.url);
  await page.waitForSelector("[data-phx-main].phx-connected");
  await page.evaluate(clickBeforeNextLoad, PICKER);
  loads.release();
  const settled = await settle(page);
  const { open, clicked } = await page.$eval(PICKER, (picker) => ({
    open: picker.open,
    clicked: window.__pickerClicked === true
  }));
  const errors = [];
  if (!clicked) errors.push(width + " px: no load landed as the picker opened, so the case is not measured");
  if (!settled.settled) errors.push(width + " px: the page did not settle (" + settled.pending.join(", ") + ")");
  if (!open) errors.push(width + " px: the picker closed when the page's loads landed");
  return { context, page, open, errors };
}

async function run(browser) {
  const errors = [];
  const seenAll = {};
  for (const width of [1200, 390]) {
    const opened = await openWhileLoading(browser, width);
    errors.push(...opened.errors);
    if (opened.open) {
      const seen = await measure(opened.page);
      seenAll[width] = seen;
      errors.push(...check(seen, width));
    }
    await leave(opened.context);
  }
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
