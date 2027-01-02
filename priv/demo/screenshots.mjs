// Regenerates docs/screenshots/*.png from a review instance seeded with the
// synthetic demo dataset (#1034). Never point it at a live instance: it
// screenshots whatever the instance shows, and the screenshots are committed
// to a public repository (AGENTS.md -> Privacy And Disclosure).
//
// Recipe (priv/demo/README.md -> "Regenerating the screenshots"):
//
//   1. Seed a throwaway database with finding_surfaces_seed.exs and start the
//      server on it, offline and with a throwaway UI password:
//
//        DATABASE_NAME=portfolixir_review PORT=4003 PORTFOLIXIR_BACKGROUND_FETCH=off \
//          PORTFOLIXIR_UI_PASSWORD=demo-only-password mix phx.server
//
//   2. Start a second server on an empty, migrated database with the same
//      password: the guides' first steps (the first screen after the login,
//      the import's drop zone and its preview) show what a new instance
//      shows, not the seeded one:
//
//        DATABASE_NAME=portfolixir_fresh PORT=4004 mix ecto.create
//        DATABASE_NAME=portfolixir_fresh PORT=4004 mix ecto.migrate
//        DATABASE_NAME=portfolixir_fresh PORT=4004 PORTFOLIXIR_BACKGROUND_FETCH=off \
//          PORTFOLIXIR_UI_PASSWORD=demo-only-password mix phx.server
//
//   3. Run this script with Node 22 or newer and Playwright's Chromium, and
//      Python 3 with Pillow (or pngquant) for the palette step:
//
//        PORT=4003 FRESH_PORT=4004 PORTFOLIXIR_UI_PASSWORD=demo-only-password \
//          node priv/demo/screenshots.mjs
//
//      `PLAYWRIGHT_MODULE` names the Playwright entry point when the package
//      is not resolvable from this directory, for example a global install:
//      PLAYWRIGHT_MODULE=/usr/lib/node_modules/playwright/index.mjs.
//      `SCREENSHOTS_DIR` overrides the output directory (default
//      docs/screenshots). With no `PORTFOLIXIR_UI_PASSWORD` the instances are
//      expected to run without a UI password.
//
// It only ever talks to http://127.0.0.1:$PORT and :$FRESH_PORT: every
// request to another host or port, a logo provider included, is aborted in
// the browser, so a capture sends nothing out and does not vary with any
// provider.
//
// Every picture comes in four variants, `<name>.<lang>.<theme>.png`: the
// German and the English UI (`de`, `en`; the browser's language picks it, as
// it does for a reader without a stored choice) in the light and the dark
// theme (Sprint 36 F1, I37), so a docs page shows its pictures in its
// reader's language and theme. Every PNG is then reduced to a palette of 256
// colours (`quantize_screenshots.py`). The tour GIF (`tour.gif`) is not
// produced here.
//
// Conventions, so the set stays one set: 1440 px wide at device scale 1, the
// default violet accent; the phone shots (phone-*) are a 393 x 852 window,
// and 844 x 390 turned sideways. A page shot is the browser window: 1440 x
// 900, or the page's whole height where the docs describe the page top to
// bottom; a dialog or a tab is the 1440 x 900 window with it open. A section
// of a longer page (the contribution table, the merge list, the tree of a
// classification) is cropped to that section in the main column, sidebar and
// top bar left out. The pictures named `lookup-<page>` are the first picture
// of each handbook look-up page, the screen it describes; `guide-<step>` are
// the guides' steps. Dialogs are opened and photographed, never confirmed,
// and an import's preview is discarded: the script changes nothing on either
// instance.

import { execFileSync } from "node:child_process";
import { mkdir } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

function portFrom(name, fallback) {
  const value = process.env[name] ?? fallback;
  if (!/^\d{2,5}$/.test(value)) {
    throw new Error(`${name} must be a port number, got ${JSON.stringify(value)}`);
  }
  return value;
}

const port = portFrom("PORT", "4003");
const freshPort = portFrom("FRESH_PORT", "4004");
const PORTS = new Set([port, freshPort]);

const BASE = `http://127.0.0.1:${port}`;
const FRESH = `http://127.0.0.1:${freshPort}`;
const OUT =
  process.env.SCREENSHOTS_DIR ?? fileURLToPath(new URL("../../docs/screenshots/", import.meta.url));
const QUANTIZE = fileURLToPath(new URL("./quantize_screenshots.py", import.meta.url));
const DEMO_EXPORT = fileURLToPath(new URL("./portfolio_performance_demo.json", import.meta.url));
const PASSWORD = process.env.PORTFOLIXIR_UI_PASSWORD ?? "";
const WIDTH = 1440;
const HEIGHT = 900;

// The two languages, by the browser language that picks each (no stored
// choice: `PortfolixirWeb.Locale` reads Accept-Language), and the words a
// step looks for on the page.
const LANGUAGES = {
  de: { locale: "de-DE", holdings: "Bestände", allocation: "Allokation & Ziele", cashflow: "Cashflow", securityMerge: "Wertpapier" },
  en: { locale: "en-US", holdings: "Holdings", allocation: "Allocation & targets", cashflow: "Cash flow", securityMerge: "Security" },
};
const THEMES = ["light", "dark"];

const { chromium } = await import(process.env.PLAYWRIGHT_MODULE ?? "playwright");

// Only the instances under 127.0.0.1:$PORT and :$FRESH_PORT are reachable;
// data: URLs are inline.
function allowed(raw) {
  const url = new URL(raw);
  if (url.protocol === "data:" || url.protocol === "blob:") return true;
  return url.hostname === "127.0.0.1" && PORTS.has(url.port);
}

const written = [];

// A widget on a dashboard, by its kind.
const widget = (kind) => `[data-widget-kind="${kind}"]`;

async function settle(page) {
  await page.waitForSelector("[data-phx-main].phx-connected", { timeout: 15_000 });
  await page.waitForLoadState("networkidle");
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(400);
}

async function visit(page, address, base = BASE) {
  await page.setViewportSize({ width: WIDTH, height: HEIGHT });
  await page.goto(base + address);
  await settle(page);
}

async function save(page, file) {
  await page.mouse.move(0, 0);
  await page.waitForTimeout(200);
  const target = path.join(OUT, file);
  await page.screenshot({ path: target, animations: "disabled", caret: "hide" });
  written.push(target);
  const { width, height } = page.viewportSize();
  console.log(`${target}  ${width}x${height}`);
}

// The window at 1440 x 900, as it opens.
async function windowShot(page, file) {
  await page.setViewportSize({ width: WIDTH, height: HEIGHT });
  await page.evaluate(() => window.scrollTo(0, 0));
  await save(page, file);
}

// The window at 1440 x 900, scrolled so that `selector` stands just under
// the top bar.
async function windowShotAt(page, file, selector) {
  await page.setViewportSize({ width: WIDTH, height: HEIGHT });
  // A widget is drawn once its read is back.
  await page.waitForSelector(selector, { timeout: 30_000 });
  await page.evaluate((target) => {
    const element = document.querySelector(target);
    if (!element) throw new Error(`no ${target} on ${location.pathname}`);
    const bar = document.querySelector("header.topbar");
    const offset = bar ? bar.getBoundingClientRect().height + 16 : 72;
    window.scrollTo(0, element.getBoundingClientRect().top + window.scrollY - offset);
  }, selector);
  await page.waitForTimeout(300);
  await save(page, file);
}

// The window as tall as the page, so the fixed sidebar runs its full height
// (a full-page screenshot of a 900 px window cuts it off at 900 px).
async function pageShot(page, file) {
  await page.evaluate(() => window.scrollTo(0, 0));
  const height = await page.evaluate(() => document.documentElement.scrollHeight);
  await page.setViewportSize({ width: WIDTH, height: Math.max(height, HEIGHT) });
  await page.waitForTimeout(300);
  await save(page, file);
}

// One section of a longer page, cropped to the main column: from `margin` px
// above `from` to as many below `to` (default: the same element), at the
// page's own side margins. A dashboard's sections touch, so one of them is
// cropped with none. The window is as tall as the page, so nothing is
// scrolled and no sticky header or translucent top bar overlaps the section.
async function sectionShot(page, file, { from, to = from, margin = 24 }) {
  await page.evaluate(() => window.scrollTo(0, 0));
  const pageHeight = await page.evaluate(() => document.documentElement.scrollHeight);
  await page.setViewportSize({ width: WIDTH, height: pageHeight });
  await page.waitForTimeout(300);

  const clip = await page.evaluate(
    ({ start, end, margin }) => {
      const first = document.querySelector(start);
      const last = document.querySelector(end);
      if (!first || !last) throw new Error(`no ${start} or ${end} on ${location.pathname}`);
      const sidebar = document.querySelector(".app-sidebar");
      const left = sidebar ? Math.ceil(sidebar.getBoundingClientRect().right) : 0;
      const top = Math.max(0, Math.floor(first.getBoundingClientRect().top) - margin);
      const bottom = Math.ceil(last.getBoundingClientRect().bottom) + margin;
      return {
        x: left,
        y: top,
        width: document.documentElement.clientWidth - left,
        height: bottom - top,
      };
    },
    { start: from, end: to, margin },
  );

  await page.mouse.move(0, 0);
  await page.waitForTimeout(200);
  const target = path.join(OUT, file);
  await page.screenshot({ path: target, clip, animations: "disabled", caret: "hide" });
  written.push(target);
  console.log(`${target}  ${clip.width}x${clip.height}`);
}

// The id the link reading `name` under `prefix` carries, on the page open.
async function idOf(page, prefix, name) {
  const link = page.locator(`a[href^="${prefix}"]`, { hasText: name }).first();
  const href = await link.getAttribute("href");
  return href.slice(prefix.length).match(/^(\d+)/)[1];
}

// The security detail page of the security named `name`, on `tab`.
async function securityTab(page, name, tab) {
  await visit(page, `/securities?q=${encodeURIComponent(name)}`);
  const id = await idOf(page, "/securities/", name);
  await visit(page, `/securities/${id}?tab=${tab}`);
}

// A security's pane as tall as the splitter lets it be: where it opens, a
// window of 900 px ends above the tab's first row.
async function tallPane(page) {
  const splitter = page.locator("#securities-detail-splitter");
  await splitter.press("Home");
  await splitter.blur();
  await page.waitForTimeout(300);
}

async function login(page, base = BASE) {
  await page.goto(`${base}/login`);
  const field = page.locator('input[name="session[password]"]');
  if ((await field.count()) === 0) return;
  if (PASSWORD === "") {
    throw new Error("the instance asks for a UI password: set PORTFOLIXIR_UI_PASSWORD");
  }
  await field.fill(PASSWORD);
  await Promise.all([
    page.waitForURL((url) => url.pathname !== "/login"),
    page.locator('form.login-form button[type="submit"]').click(),
  ]);
}

// The demo export dropped into Imports, its preview photographed, then
// discarded: nothing is booked.
async function importPreview(page, base, file) {
  await visit(page, "/imports", base);
  await page.setInputFiles('input[name="pp_file"]', DEMO_EXPORT);
  await page.waitForSelector("#pp-import-discard", { state: "visible", timeout: 30_000 });
  await settle(page);
  await windowShot(page, file);
  await page.locator("#pp-import-discard").click();
  await page.waitForSelector("#pp-import-discard", { state: "detached" });
}

async function newContext(options, lang, theme) {
  const context = await browser.newContext({
    deviceScaleFactor: 1,
    locale: LANGUAGES[lang].locale,
    colorScheme: theme,
    reducedMotion: "reduce",
    ...options,
  });

  await context.route("**/*", (route) =>
    allowed(route.request().url()) ? route.continue() : route.abort(),
  );

  await context.addInitScript((mode) => {
    try {
      window.localStorage.setItem("portfolixir-theme", mode);
      window.localStorage.setItem("portfolixir-accent", "violet");
    } catch (_) {
      // A blocked storage leaves the system theme, which colorScheme sets.
    }
  }, theme);

  return context;
}

// Every picture of one language in one theme.
async function capture(lang, theme) {
  const words = LANGUAGES[lang];
  const name = (base) => `${base}.${lang}.${theme}.png`;

  const context = await newContext({ viewport: { width: WIDTH, height: HEIGHT } }, lang, theme);
  const page = await context.newPage();

  // The login the UI password shows (the guide "Install").
  await page.goto(`${BASE}/login`);
  await page.waitForSelector('input[name="session[password]"]');
  await page.evaluate(() => document.fonts.ready);
  await windowShot(page, name("guide-install-login"));

  await login(page);

  // Overview: the value card, the key figures, the closed trades card, the
  // off-target list, the due dates and the data-quality line; and its
  // window, the look-up page's first picture.
  await visit(page, "/");
  await pageShot(page, name("dashboard"));
  await windowShot(page, name("lookup-overview-and-dashboards"));

  // The starter dashboard „Bestände“: the window beside the menu; then its
  // contribution table (FR-41), once its asynchronous computation has
  // landed; and the data notes on missing exchange rates.
  const holdings = await idOf(page, "/dashboards/", words.holdings);
  await visit(page, `/dashboards/${holdings}`);
  await page.waitForSelector(`${widget("contribution")} table`, { timeout: 30_000 });
  await windowShot(page, name("lookup-wealth"));
  await sectionShot(page, name("contribution"), { from: widget("contribution"), margin: 0 });
  await visit(page, `/dashboards/${holdings}`);
  await windowShotAt(page, name("lookup-exchange-rates"), widget("data_notes"));

  // The starter dashboard „Cashflow“: its first section, a year open.
  const cashflow = await idOf(page, "/dashboards/", words.cashflow);
  await visit(page, `/dashboards/${cashflow}`);
  await page.locator('[data-widget-kind="income"] .years-table__toggle').first().click();
  await settle(page);
  await windowShot(page, name("cash-flow"));

  // The list with one security open under it.
  await securityTab(page, "Apple Inc.", "overview");
  await tallPane(page);
  await windowShot(page, name("lookup-securities"));

  // A security's own Trades tab: a closed trade held over a year.
  await securityTab(page, "Wrenfield Gardens AG", "trades");
  await tallPane(page);
  await windowShot(page, name("trades-tab"));

  // The Quotes tab's release dialog for manual quotes, opened, not confirmed.
  await securityTab(page, "Sable Point Energy ASA", "quotes");
  await page.locator('[data-role="release-manual-quotes"]').click();
  await page.waitForSelector("#quote-release-dialog", { state: "visible" });
  await settle(page);
  await windowShot(page, name("quote-release"));

  await visit(page, "/transactions");
  await windowShot(page, name("lookup-transactions"));

  // The booking delete dialog from a row's menu, opened, not confirmed.
  const row = page.locator("tr", { hasText: "Kestrel Industrial Group NV" }).first();
  await row.locator('[id^="tx-kebab-"]').click();
  await page.locator('[id^="tx-delete-"]').first().click();
  await page.waitForSelector('[role="dialog"], dialog[open]', { state: "visible" });
  await settle(page);
  await windowShot(page, name("booking-delete"));

  // Accounts & depots; then Merges, opened, with the security merge's result.
  await visit(page, "/portfolios");
  await windowShot(page, name("lookup-accounts-and-depots"));
  await page.locator('[data-role="merge-records-summary"]').click();
  const securityMerge = page
    .locator('[data-role="merge-records-table"] tr', { hasText: words.securityMerge })
    .first();
  await securityMerge.locator(".merge-manifest > summary").click();
  await page.waitForTimeout(300);
  await sectionShot(page, name("merges"), {
    from: "#merge-records-title",
    to: "#merge-records-disclosure",
  });

  // Classifications: the Strategies tree with its target plan, and its
  // categories, in the window and alone; then its allocation on the starter dashboard
  // „Allokation & Ziele“, as the positions worklist with each drift and its
  // indicative correction (ADR-0023).
  await visit(page, "/classifications");
  const strategies = await idOf(page, "/classifications/", "Strategies");
  await visit(page, `/classifications/${strategies}`);
  await windowShot(page, name("guide-targets-plan"));
  await windowShotAt(page, name("lookup-classifications-and-targets"), "#assignment-nudge");
  await sectionShot(page, name("guide-targets-tree"), {
    from: "#assignment-nudge",
    to: "#unsorted",
  });
  const allocation = await idOf(page, "/dashboards/", words.allocation);
  await visit(page, `/dashboards/${allocation}`);
  await page.locator('[data-role="allocation-mode-flat"]').click();
  await page.waitForSelector('[data-role="flat-positions"]');
  await settle(page);
  await windowShot(page, name("guide-targets-drift"));

  // The pages of the forms, the news and the audit journal.
  await visit(page, "/tax");
  await windowShot(page, name("lookup-tax"));
  await visit(page, "/risk");
  await windowShot(page, name("lookup-risk"));
  await visit(page, "/predictions");
  await windowShot(page, name("lookup-predictions"));
  await visit(page, "/news");
  await windowShot(page, name("lookup-news"));
  await visit(page, "/journal");
  await windowShot(page, name("lookup-audit-journal"));

  // The menu's two pages (Sprint 31 D7): „Alle Widgets“, top to bottom,
  // and „Neues Dashboard“.
  await visit(page, "/widgets");
  await pageShot(page, name("widgets"));

  // The gallery's first template picked and a name typed in its dialog, as
  // board ③ draws it; nothing is created.
  await visit(page, "/dashboards/new");
  await page.locator(".gallery-card").first().click();
  await page.waitForSelector("#new-dashboard-dialog", { state: "visible" });
  await page.locator('input[name="dashboard[name]"]').fill("Kurzfristig");
  await windowShot(page, name("new-dashboard"));

  await context.close();

  // The guides' first steps on the empty instance: the first screen after
  // the login, the drop zone, and the demo export's preview (discarded).
  const fresh = await newContext({ viewport: { width: WIDTH, height: HEIGHT } }, lang, theme);
  const newcomer = await fresh.newPage();
  await login(newcomer, FRESH);
  await visit(newcomer, "/", FRESH);
  await windowShot(newcomer, name("guide-install-first"));
  await visit(newcomer, "/imports", FRESH);
  await windowShot(newcomer, name("guide-import-drop"));
  await importPreview(newcomer, FRESH, name("guide-import-preview"));
  await fresh.close();

  // The menu on a phone (Sprint 31 D7, ADR-0062 §6): upright, the tab bar at
  // the foot and its „Mehr“ sheet opened (a popover; nothing is written);
  // turned sideways, the rail at the side. The window's size picks the
  // layout, so a phone's window is all it takes.
  const phone = await newContext(
    { viewport: { width: 393, height: 852 }, isMobile: true, hasTouch: true },
    lang,
    theme,
  );

  const handset = await phone.newPage();
  await login(handset);
  await handset.goto(`${BASE}/`);
  await settle(handset);
  await save(handset, name("phone-tabbar"));

  await handset.locator("#tab-more").tap();
  await handset.waitForFunction(() => document.getElementById("app-more").matches(":popover-open"));
  await handset.waitForTimeout(300);
  await save(handset, name("phone-more"));

  await handset.setViewportSize({ width: 844, height: 390 });
  await handset.goto(`${BASE}/`);
  await settle(handset);
  await save(handset, name("phone-rail"));

  await phone.close();
}

await mkdir(OUT, { recursive: true });

const browser = await chromium.launch();

try {
  for (const lang of Object.keys(LANGUAGES)) {
    for (const theme of THEMES) {
      await capture(lang, theme);
    }
  }
} finally {
  await browser.close();
}

// Every picture to a palette of 256 colours (Sprint 36 F1).
execFileSync("python3", [QUANTIZE, ...written], { stdio: "inherit" });
