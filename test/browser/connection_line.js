// The line of a page without its live connection, in a real Chromium, driven
// by test/browser/connection_line_test.exs, which boots the endpoint, stores
// a dashboard and passes the base URL and its id.
//
// Both of LiveView's transports are the walk's to give: the WebSocket is
// refused, held or let through, and a long poll is refused like it. Every
// change of the line's words is noted from the page's first script on, with
// its time, so a line that came and went between two looks is seen. Three
// pages at each width:
//
// - one whose connection is refused, then let through;
// - one that loses its connection and gets it back;
// - one whose connection comes up after two seconds.
//
// Prints one JSON object on stdout: {errors, told, quiet}: what was wrong,
// how many pages said the line, how many never did.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const { base_url: base, id } = JSON.parse(process.argv[2]);
const WIDTHS = [1200, 393];
const HEIGHT = 852;

const found = { errors: [], told: 0, quiet: 0 };

// A page at `width` whose connection the walk holds: `line.open` says whether
// a socket reaches the server, `line.wait` after how long.
async function newPage(browser, width) {
  const context = await browser.newContext({ viewport: { width, height: HEIGHT }, locale: "de-DE" });
  const line = { open: true, wait: 0, refused: 0, sockets: new Set() };
  await context.routeWebSocket(/\/live\/websocket/, async (ws) => {
    if (!line.open) {
      line.refused += 1;
      return ws.close({ code: 1013 });
    }
    const early = [];
    let server = null;
    ws.onMessage((message) => (server ? server.send(message) : early.push(message)));
    if (line.wait) await new Promise((done) => setTimeout(done, line.wait));
    server = ws.connectToServer();
    early.splice(0).forEach((message) => server.send(message));
    line.sockets.add(ws);
  });
  await context.route(/\/live\/longpoll/, (route) => (line.open ? route.continue() : route.abort()));
  await context.addInitScript(() => {
    window.__said = [];
    let last = "";
    // Words written over the same words are said again, so they count too.
    new MutationObserver((records) => {
      const line = document.getElementById("connection-line");
      const words = line ? line.textContent.trim() : "";
      const written = records.some((record) => line && line.contains(record.target));
      if (words !== last || written) window.__said.push({ words, at: Math.round(performance.now()) });
      last = words;
    }).observe(document, { subtree: true, childList: true, characterData: true });
  });
  const page = await context.newPage();
  return { context, page, line };
}

const said = (page) => page.evaluate(() => window.__said);

// What is wrong with the line as it is drawn now: it has the page's words,
// stands whole under the top bar and nothing lies over it.
function drawn(page) {
  return page.evaluate(() => {
    const line = document.getElementById("connection-line");
    if (!line || line.textContent.trim() === "") return ["the page says nothing"];
    const wrong = [];
    if (line.textContent !== line.dataset.words) wrong.push("the line reads „" + line.textContent + "“");
    if (line.getAttribute("role") !== "status") wrong.push("the line is no status region");
    const bar = document.querySelector(".topbar").getBoundingClientRect();
    const range = document.createRange();
    range.selectNodeContents(line);
    const words = range.getBoundingClientRect();
    const box = line.getBoundingClientRect();
    if (Math.abs(box.top - bar.bottom) > 1) wrong.push("the line starts at " + box.top + ", the top bar ends at " + bar.bottom);
    if (words.left < 0 || words.right > innerWidth) wrong.push("the words leave the window");
    for (const x of [words.left + 4, words.right - 4]) {
      const hit = document.elementFromPoint(x, words.top + 4);
      if (hit !== line) wrong.push("at " + Math.round(x) + " px lies " + (hit && (hit.id || hit.className || hit.tagName)));
    }
    if (scrollY === 0) {
      const main = document.querySelector("main").getBoundingClientRect();
      if (main.top < box.bottom - 1) wrong.push("the line lies over the content");
    }
    return wrong;
  });
}

// Waits for the line, looks at it, scrolls, looks again and waits for a
// reason to say it twice; then lets the connection through and waits for it
// to go. `lost` is when the connection went, in the page's time.
async function tells(page, line, at, lost) {
  const wrong = (words) => found.errors.push(at + ": " + words);
  await page.waitForFunction(() => window.__said.length > 0, null, { timeout: 12000 }).catch(() => {});
  const first = (await said(page))[0];
  if (!first) return wrong("no line after twelve seconds without a connection");
  const after = first.at - lost;
  if (after < 4000) wrong("the line came after " + after + " ms");
  for (const words of await drawn(page)) wrong(words);
  // A page without its figures is short on a phone.
  await page.evaluate(() => {
    document.body.style.paddingBottom = "100vh";
    scrollTo(0, 400);
  });
  await page.waitForTimeout(3500);
  if (await page.evaluate(() => scrollY < 300)) wrong("the page did not scroll");
  for (const words of await drawn(page)) wrong("scrolled: " + words);
  const times = (await said(page)).length;
  if (times !== 1) wrong("the line was said or taken back " + times + " times while it waited");

  line.open = true;
  await page.waitForFunction(() => window.__said.length > 1, null, { timeout: 15000 }).catch(() => {});
  const { connected, pending } = await settle(page);
  if (!connected || pending.length) wrong("the page did not come back: " + pending.join(", "));
  const end = await page.evaluate(() => {
    const line = document.getElementById("connection-line");
    return { words: line && line.textContent, height: line && line.getBoundingClientRect().height, figure: document.querySelector("main").innerText };
  });
  if (end.words !== "" || end.height !== 0) wrong("the line stayed: " + JSON.stringify(end.words) + ", " + end.height + " px");
  if (!end.figure.includes("1.000,00")) wrong("the figures did not load");
  if ((await said(page)).length !== 2) wrong("the line came again");
  found.told += 1;
}

(async () => {
  const browser = await launchChromium();
  const url = base + "/dashboards/" + id + "?locale=de";

  async function refused(width) {
    const { context, page, line } = await newPage(browser, width);
    line.open = false;
    await visit(page, url);
    await tells(page, line, width + " px, refused", 0);
    if (line.refused === 0) found.errors.push(width + " px, refused: the page asked for no connection");
    await leave(context);
  }

  async function lost(width) {
    const { context, page, line } = await newPage(browser, width);
    await visit(page, url);
    await settle(page);
    if ((await said(page)).length) found.errors.push(width + " px, lost: the line came before the loss");
    line.open = false;
    const at = await page.evaluate(() => performance.now());
    for (const ws of line.sockets) await ws.close({ code: 1012 });
    await tells(page, line, width + " px, lost", at);
    await leave(context);
  }

  async function late(width) {
    const { context, page, line } = await newPage(browser, width);
    line.wait = 2000;
    await visit(page, url);
    await page.waitForTimeout(8000);
    const state = await page.evaluate(() => ({
      connected: document.querySelector("[data-phx-main].phx-connected") !== null,
      line: document.getElementById("connection-line") !== null,
      said: window.__said
    }));
    if (!state.connected) found.errors.push(width + " px, late: the page did not connect");
    if (!state.line) found.errors.push(width + " px, late: the page has no line to say");
    if (state.said.length) found.errors.push(width + " px, late: said " + JSON.stringify(state.said));
    else found.quiet += 1;
    await leave(context);
  }

  try {
    await Promise.all([refused, lost, late].flatMap((walk) => WIDTHS.map(walk)));
  } catch (error) {
    found.errors.push(String(error && error.stack));
  } finally {
    await browser.close();
  }
  process.stdout.write(JSON.stringify(found) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
